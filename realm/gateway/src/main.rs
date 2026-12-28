//! realm-gateway: the realm's one program: the gateway (accounts, heroes, towns, tickets, the store) and a field
//! host for each field copy, in one process, on one store file.
//!
//! `realm-gateway --db=realm.db --dev-login --port=7700 --fields=0,1,2,3,4,5 --field-port=7800`
//! `realm-gateway --db=realm.db --tls-cert=fullchain.pem --tls-key=privkey.pem` (launch) or `--dev-cert` (a
//! self-signed pair beside the store, for local play): the TCP side speaks TLS only. With neither, the gateway
//! starts only with `--dev-login` or `--plain`, and says loudly that it is unencrypted (`docs/realm/wire.md`).
//! prints `LISTEN tcp=ADDR udp=PORT tls=on|off [public=HOST public_tcp=PORT public_udp=PORT]` when it is ready: every
//! field host, copy, vault and trial shares the one UDP port (with `--port=0` and `--field-port=0` the system picks
//! free ports). It runs until it is stopped. The graceful stop is a file (the standard library has no signal
//! handling): `--stop-file=PATH`, or with `--ops-conf` the host folder's `gateway.stop` (`realm-ops stop` and
//! `restart` drop it through the supervisor). When it appears the gateway takes it, banks every hero in a field
//! (her whole haul, as `Gateway::shutdown` does), ends its hosts and exits 0; `--secs=N` does the same after N
//! seconds. SIGINT, SIGTERM or SIGKILL are still a kill, which is the point of the kill test: everything banked
//! is already in the store, and only the haul of heroes in a field is lost.

use realm_gateway::conn::listen_tls;
use realm_gateway::gateway::{load_secret, Config, Gateway};
use realm_gateway::world::WorldConfig;
use realm_server::host::HostOpts;
use realm_server::sim::SimOpts;
use realm_store::SqliteStore;
use std::sync::Arc;
use std::time::Duration;
use realm_ops::sides::{self, side};

fn die(msg: &str) -> ! {
    eprintln!("realm-gateway: {msg}");
    std::process::exit(2);
}

fn main() {
    if std::env::args().nth(1).as_deref() == Some("admin") {
        let args: Vec<String> = std::env::args().skip(2).collect();
        std::process::exit(realm_gateway::social::admin::cli(&args));
    }
    let (mut db, mut port, mut fields, mut field_port) = ("realm.db".to_string(), 7700u16, vec![0u8, 1, 2, 3, 4, 5], 7800u16);
    let (mut monsters, mut threads, mut seed, mut dev, mut public_host, mut bind, mut secs) = (20_000u32, 1usize, 1u64, false, String::new(), "0.0.0.0".to_string(), 0u64);
    let mut copies = 1u32;
    // What players dial when a tunnel or router maps other ports (docs/realm/ops.md, Friends behind CGNAT): 0 = the same.
    let (mut public_udp_port, mut public_tcp_port) = (0u16, 0u16);
    let mut dev_grant = false;
    // The idle timeout (`life::idle`): minutes; 0 turns it off (load tests and soaks).
    let mut idle_min = (realm_gateway::life::idle::IDLE_MS / 60_000) as u64;
    let mut admin_port: Option<u16> = None;
    let mut secret: Option<u64> = None;
    let mut world = WorldConfig::default();
    let mut speed = 1u32;
    let mut ops_conf: Option<String> = None;
    let mut stop_file: Option<std::path::PathBuf> = None;
    let (mut tls_cert, mut tls_key, mut dev_cert, mut plain) = (None::<String>, None::<String>, false, false);
    let mut invite_file: Option<std::path::PathBuf> = None;
    for arg in std::env::args().skip(1) {
        let (k, v) = arg.split_once('=').unwrap_or((arg.as_str(), ""));
        let num = |v: &str| v.parse::<u64>().unwrap_or_else(|_| die(&format!("bad value in {arg}")));
        match k {
            "--db" => db = v.to_string(),
            "--port" => port = num(v) as u16,
            "--fields" => fields = v.split(',').filter(|f| !f.is_empty()).map(|f| num(f) as u8).collect(),
            "--field-port" => field_port = num(v) as u16,
            "--copies" => copies = num(v).max(1) as u32,
            "--monsters" => monsters = num(v) as u32,
            "--threads" => threads = num(v).max(1) as usize,
            "--seed" => seed = num(v),
            "--dev-login" => dev = true,
            "--dev-grant" => dev_grant = true,
            "--idle-minutes" => idle_min = num(v),
            "--public-host" => public_host = v.to_string(),
            "--bind" => bind = v.to_string(),
            "--secs" => secs = num(v),
            "--secret" => secret = Some(num(v)),
            "--admin-port" => admin_port = Some(num(v) as u16),
            "--realm-cap" => world.realm_cap = num(v) as u32,
            "--copy-cap" => world.copies.cap = num(v) as u32,
            "--open-at" => world.copies.open_at = num(v) as u32,
            "--merge-under" => world.copies.merge_under = num(v) as u32,
            "--max-copies" => world.copies.max_copies = num(v).max(1) as u32,
            "--vault-max" => world.vault_max = num(v) as u32,
            "--vault-monsters" => world.vault_monsters = num(v) as u32,
            "--dev-bots" => world.dev_bots = true,
            // A Blood Moon after this many realm kills instead of MOON_KILLS (tests and filming: film_party.sh).
            "--moon-kills" => world.moon_kills = num(v).max(1),
            // A lantern set down by the first hero into each field (filming and pilots: film_party.sh --lantern).
            "--stair" => world.stair = Some(v.parse::<i32>().unwrap_or_else(|_| die(&format!("bad value in {arg}")))),
            "--lantern" => world.lantern = Some(if v.is_empty() { 90 } else { v.parse::<i32>().unwrap_or_else(|_| die(&format!("bad value in {arg}"))) }),
            // Every host shares --field-port now; an older command line still starts.
            "--spare-ports" => eprintln!("realm-gateway: --spare-ports is not used any more (every field host shares --field-port)"),
            "--public-udp-port" => public_udp_port = num(v) as u16,
            "--public-tcp-port" => public_tcp_port = num(v) as u16,
            "--clock-speed" => speed = num(v).max(1) as u32,
            "--ops-conf" => ops_conf = Some(v.to_string()),
            "--stop-file" => stop_file = Some(std::path::PathBuf::from(v)),
            "--tls-cert" => tls_cert = Some(v.to_string()),
            "--tls-key" => tls_key = Some(v.to_string()),
            "--dev-cert" => dev_cert = true,
            "--plain" => plain = true,
            "--invite-file" if !v.is_empty() => invite_file = Some(std::path::PathBuf::from(v)),
            "--help" | "-h" => {
                println!("realm-gateway [--db=realm.db] [--dev-login] [--dev-grant] [--idle-minutes=30 (0: never)] [--bind=0.0.0.0] [--port=7700] [--fields=0,1,2,3,4,5] [--copies=1] [--field-port=7800] [--monsters=20000] [--threads=1] [--seed=1] [--public-host=ADDR (field UDP host players are told)] [--public-udp-port=N (the tunnel's UDP port; 0: --field-port)] [--public-tcp-port=N (the tunnel's TCP port, shown; 0: --port)] [--secret=N (default: kept in DB.secret)] [--admin-port=N (loopback console, token in DB.admin)] [--ops-conf=FILE (logs, metrics, alarms, backup clock, flood limits: docs/realm/ops.md)] [--stop-file=PATH (default with --ops-conf: gateway.stop beside it)] [--secs=N] [--realm-cap=4000] [--copy-cap=1000] [--open-at=800] [--merge-under=500] [--max-copies=4] [--vault-max=64] [--vault-monsters=4000] [--dev-bots] [--moon-kills=25000] [--lantern=PX (dev: a lantern PX east of each field's first hero)] [--stair=PX (dev: THE DESCENT's stair PX east of each field's first hero)] [--clock-speed=1] [--tls-cert=PEM --tls-key=PEM | --dev-cert | --plain] [--invite-file=PATH (friends login: name + password, a new account needs a code from PATH; docs/realm/ops.md)]\n       realm-gateway admin (--db=FILE | --connect=ADDR --token-file=FILE) [--op=NAME] COMMAND... (try: help)");
                return;
            }
            _ => die(&format!("unknown flag {arg}")),
        }
    }
    if fields.iter().any(|&f| f > 5) {
        die("--fields are 0..5");
    }
    // The TCP side: TLS from a real pair, or a dev pair made beside the store; plain text only when asked.
    let tls = match (&tls_cert, &tls_key, dev_cert) {
        (Some(c), Some(k), false) => Some(realm_gateway::tls::server_config(std::path::Path::new(c), std::path::Path::new(k)).unwrap_or_else(|e| die(&format!("TLS: {e}")))),
        (None, None, true) => {
            let (c, k) = realm_gateway::tls::dev_cert_files(&db, &public_host).unwrap_or_else(|e| die(&format!("--dev-cert: {e}")));
            eprintln!("realm-gateway: TLS with the dev certificate {} (clients trust it with --ca={})", c.display(), c.display());
            Some(realm_gateway::tls::server_config(&c, &k).unwrap_or_else(|e| die(&format!("TLS: {e}"))))
        }
        (None, None, false) if dev || plain => {
            eprintln!("realm-gateway: WARNING: UNENCRYPTED: the gateway speaks plain TCP; logins, chat and field tickets cross the network in clear text (dev only; use --tls-cert/--tls-key or --dev-cert)");
            None
        }
        (None, None, false) => die("no TLS certificate: give --tls-cert=PEM --tls-key=PEM, or --dev-cert for local play, or --plain (or --dev-login) to run unencrypted"),
        _ => die("give --tls-cert and --tls-key together, or --dev-cert alone"),
    };
    // The friends server's login: passwords only ever cross TLS.
    if let Some(f) = &invite_file {
        if tls.is_none() {
            die("--invite-file needs TLS (--tls-cert/--tls-key or --dev-cert): passwords never cross plain text");
        }
        if !f.exists() {
            eprintln!("realm-gateway: WARNING: the invite file {} does not exist yet: no new account can join until it does", f.display());
        }
        eprintln!("realm-gateway: friends login on: name + password, new accounts need an invite code from {}{}", f.display(), if dev { "; dev login only from this PC" } else { "" });
    }
    // The stop request: `--stop-file`, or `gateway.stop` beside the ops.conf. One left from before this start (a
    // gateway killed mid-stop, then started again) is cleared now, first of all, so only a new request stops us.
    if stop_file.is_none() {
        if let Some(p) = &ops_conf {
            let p = std::path::Path::new(p);
            let root = p.parent().filter(|d| !d.as_os_str().is_empty()).map_or_else(|| std::path::PathBuf::from("."), |d| d.to_path_buf());
            stop_file = Some(root.join(realm_ops::runtime::GATEWAY_STOP));
        }
    }
    if let Some(f) = &stop_file {
        let _ = std::fs::remove_file(f);
    }
    let store = Arc::new(SqliteStore::open(&db).unwrap_or_else(|e| die(&format!("open {db}: {e}"))));
    let secret = secret.unwrap_or_else(|| load_secret(&side(std::path::Path::new(&db), sides::SECRET)));
    let first_kills = Some(side(std::path::Path::new(&db), sides::BOSSKILLS));
    world.monsters = monsters;
    world.threads = threads;
    world.seed = seed;
    // The realm's clock runs from an epoch kept beside the store, so a restart does not move a tide.
    world.clock = Some(realm_server::realm_clock::clock_from_epoch(&side(std::path::Path::new(&db), sides::EPOCH), speed));
    let idle_ms = idle_min as i64 * 60_000;
    let idle_warn_ms = idle_ms - (realm_gateway::life::idle::IDLE_MS - realm_gateway::life::idle::IDLE_WARN_MS).min(idle_ms / 2);
    let gw = Gateway::start(store, Config { dev_login: dev, public_host: public_host.clone(), public_udp_port, public_tcp_port, secret, first_kills, dev_grant, world, idle_ms, idle_warn_ms, invite_file, pass_iters: 0 });
    if let Err(e) = gw.social.persist(&side(std::path::Path::new(&db), sides::SOCIAL)) {
        die(&format!("social log {db}.social: {e}"));
    }
    if let Err(e) = gw.homes.persist(&side(std::path::Path::new(&db), sides::HOMES)) {
        die(&format!("homes file {db}.homes: {e}"));
    }
    if let Some(p) = admin_port {
        let token = realm_gateway::social::admin::load_token(&side(std::path::Path::new(&db), sides::ADMIN));
        let a = realm_gateway::social::admin::serve(gw.clone(), p, token).unwrap_or_else(|e| die(&format!("admin port {p}: {e}")));
        println!("ADMIN {a}");
    }
    if let Some(p) = ops_conf {
        let p = std::path::PathBuf::from(p);
        let conf = realm_ops::config::Conf::load(&p).unwrap_or_else(|e| die(&e));
        let root = p.parent().filter(|d| !d.as_os_str().is_empty()).map_or_else(|| std::path::PathBuf::from("."), |d| d.to_path_buf());
        let g = gw.clone();
        let probe: realm_ops::runtime::ProbeFn = Arc::new(move || {
            let fields = g.host_loads();
            realm_ops::metrics::Probe { players: fields.iter().map(|f| f.2 as u64).sum(), fields }
        });
        match realm_ops::runtime::start(&conf, &root, probe) {
            Ok(r) => println!("OPS metrics={}", r.metrics.map_or("off".to_string(), |a| a.to_string())),
            Err(e) => die(&format!("ops: {e}")),
        }
    }
    // One UDP port for every field host, copy, vault and trial (`realm_server::mux`): a tunnel or router forwards it.
    let udp = gw.open_udp(field_port).unwrap_or_else(|e| die(&format!("field UDP port {field_port}: {e}"))).addr().map_or(0, |a| a.port());
    for _ in 0..copies {
        for &f in &fields {
            // Every copy of a field shares its seed (the same map).
            let sim = SimOpts { field: f, seed: seed + f as u64, monsters, threads, bots: 0, rally_permille: 0, level: 0, vault: None };
            gw.add_host(HostOpts { sim, port: udp, ..HostOpts::default() }).unwrap_or_else(|e| die(&format!("field {f}: {e}")));
        }
    }
    let listener = listen_tls(gw.clone(), &format!("{bind}:{port}"), tls.clone()).unwrap_or_else(|e| die(&format!("listen {bind}:{port}: {e}")));
    // Where players come from when it differs (a tunnel): public=HOST tcp=PORT udp=PORT.
    let public = if public_udp_port > 0 || public_tcp_port > 0 {
        format!(" public={} public_tcp={} public_udp={}", if public_host.is_empty() { "-" } else { &public_host }, if public_tcp_port > 0 { public_tcp_port } else { listener.addr.port() }, if public_udp_port > 0 { public_udp_port } else { udp })
    } else {
        String::new()
    };
    println!("LISTEN tcp={} udp={udp} tls={}{public}", listener.addr, if tls.is_some() { "on" } else { "off" });
    use std::io::Write;
    let _ = std::io::stdout().flush();
    // A request made while the fields were being built is honoured at once.
    // Sample the heroes in fields while waiting, so the end line can say the peak (the LAN rehearsal reads it).
    let end = (secs > 0).then(|| std::time::Instant::now() + Duration::from_secs(secs));
    let mut peak = 0u32;
    let why = loop {
        if end.is_some_and(|e| std::time::Instant::now() >= e) {
            break "secs";
        }
        if stop_file.as_ref().is_some_and(|f| f.exists()) {
            break "stop";
        }
        let left = end.map_or(Duration::from_millis(250), |e| e.saturating_duration_since(std::time::Instant::now()));
        std::thread::sleep(Duration::from_millis(250).min(left));
        peak = peak.max(gw.host_loads().iter().map(|l| l.2).sum());
    };
    let t = std::time::Instant::now();
    let in_fields: u32 = gw.host_loads().iter().map(|l| l.2).sum();
    realm_ops::log::info("realm_stopping", &[("why", why.into()), ("in_fields", in_fields.to_string())]);
    drop(listener);
    // Every field host banks the heroes in it (their whole haul, `Leave::Shutdown`) and the applier writes them.
    gw.shutdown();
    if let Some(f) = &stop_file {
        let _ = std::fs::remove_file(f);
    }
    realm_ops::log::info("realm_stopped", &[("in_fields", in_fields.to_string()), ("ms", t.elapsed().as_millis().to_string())]);
    use std::sync::atomic::Ordering::Relaxed;
    println!("STATS logins={} tickets={} peak_in_fields={peak}", gw.logins.load(Relaxed), gw.tickets_issued.load(Relaxed));
    let _ = std::io::stdout().flush();
}
