//! The kill test: a real `realm-gateway` process is killed (SIGKILL) in the middle of an outing; everything
//! banked before is still in the store, the store verifies, and the hero logs back in to a restarted server.
//! The process runs with `--dev-cert` and every client trusts that certificate (`--ca`): the binary's TLS path.

use realm_gateway::bot::{play_field, PlayOpts};
use realm_gateway::client::GatewayClient;
use realm_gateway::harness::{bot_hero_name, cycle, fast_prep_one, BotStats};
use realm_gateway::proto::*;
use realm_gateway::tls::ClientTls;
use realm_store::*;
use std::io::{BufRead, BufReader};
use std::process::{Child, Command, Stdio};
use std::sync::Arc;
use std::time::Duration;

fn spawn(db: &std::path::Path) -> (Child, String) {
    let mut child = Command::new(env!("CARGO_BIN_EXE_realm-gateway"))
        .args([&format!("--db={}", db.display()), "--dev-login", "--dev-cert", "--bind=127.0.0.1", "--public-host=127.0.0.1", "--port=0", "--field-port=0", "--fields=0", "--monsters=1500", "--seed=5"])
        .stdout(Stdio::piped())
        .spawn()
        .expect("spawn realm-gateway");
    let mut line = String::new();
    BufReader::new(child.stdout.take().unwrap()).read_line(&mut line).unwrap();
    let tcp = line.split_whitespace().find_map(|w| w.strip_prefix("tcp=")).expect("a LISTEN line").to_string();
    (child, tcp)
}

/// A client configuration that trusts the gateway's dev certificate (made beside the store at its first start).
fn tls(db: &std::path::Path) -> Arc<realm_gateway::tls::rustls::ClientConfig> {
    let mut t = ClientTls::default();
    assert!(t.flag("--ca", &format!("{}.dev-cert.pem", db.display())));
    t.config().unwrap().unwrap()
}

/// The coin that is hers in the store and her class XP. Her coin is in her bag, her bank, and at her gravestone: a
/// connection that drops in the field leaves her whole bag at a stone where she stood (rules 7).
fn held(store: &SqliteStore, hero: i64) -> (u64, u64) {
    let h = store.hero(hero).unwrap().unwrap();
    let coin = |o: Owner| store.stack(o, StackKind(1)).unwrap();
    (coin(Owner::bag(hero)) + coin(Owner::bank(h.account)) + coin(Owner { kind: PlaceKind::Grave, id: hero }), h.progress.class_xp)
}

/// Bot 1's hero, made through a gateway that is then killed, and prepared (class level 12, a waystone in every
/// field: she is in at a waystone and strong enough to fight her way back to it) while no gateway runs. The store
/// has one writer, so a second process must never write a live store (`docs/realm/ops.md`): the gateway keeps the
/// ledger's next number in memory, and a write from here is refused once the gateway has written a row (a hero
/// "prepared" from a second handle on the running store stayed class level 1 and nobody was told). Returns the hero.
fn prepared_hero(db: &std::path::Path) -> i64 {
    let (mut child, addr) = spawn(db);
    let tls = tls(db);
    let mut gw = GatewayClient::connect_with(&addr, Some(&tls)).unwrap();
    assert!(matches!(gw.login("soak-bot-1").unwrap(), Resp::Login { .. }));
    // The hero `cycle` would make for bot 1.
    let made = gw.call(Req::CreateHero { name: bot_hero_name(1), race: 1, class: 2, look: 1, self_found: false }).unwrap();
    assert!(matches!(made, Resp::HeroCreated(_)), "{made:?}");
    let info = gw.heroes().unwrap().into_iter().find(|h| !h.deleted).expect("her hero");
    drop(gw);
    child.kill().unwrap();
    child.wait().unwrap();
    let store = SqliteStore::open(db).unwrap();
    fast_prep_one(&store, &info);
    let p = store.hero(info.id).unwrap().unwrap().progress;
    assert!(p.class_level == 12 && p.class_xp > 0, "the hero was prepared: {p:?}");
    info.id
}

#[test]
fn a_server_killed_mid_outing_loses_nothing_banked() {
    let db = std::env::temp_dir().join(format!("realm-kill-{}.db", std::process::id()));
    let files = |db: &std::path::Path| {
        ["", ".secret", ".bosskills", ".homes", ".epoch", ".social", "-wal", "-shm", ".dev-cert.pem", ".dev-key.pem", ".dev-cert.names"].map(|e| format!("{}{e}", db.display()))
    };
    for f in files(&db) {
        let _ = std::fs::remove_file(f);
    }
    let t0 = std::time::Instant::now();
    let hero = prepared_hero(&db);
    let (mut child, addr) = spawn(&db);
    eprintln!("{:?} spawned", t0.elapsed());
    // A full outing that banks, so there is something to lose: twelve seconds of fighting from her waystone, then
    // the bank there. The connection is dropped right after it. The host plays her last input on (interact, held):
    // she leaves by the waystone, or, when the host gives her up first, she dies where she stands and her bag, with
    // the coin she banked, lies at her gravestone (rules 7). It is hers either way.
    let helper = SqliteStore::open(&db).unwrap();
    let mut st = BotStats::default();
    let tls = tls(&db);
    cycle(&addr, Some(&tls), 1, 0, &PlayOpts { fight_ticks: 240, drop_after_bank: true, ..PlayOpts::default() }, &|_| {}, &mut st).expect("a banked cycle");
    eprintln!("{:?} cycle {st:?}", t0.elapsed());
    assert!(st.banked_outings >= 1 && st.mismatches == 0 && st.errors.is_empty(), "{st:?}");
    let before = held(&helper, hero);
    assert!(before.0 > 0 && before.1 > 0, "coin and class XP are banked: {before:?}");
    let stone = helper.grave(hero).unwrap();
    // A second outing: she fights and is not yet banked when the process is killed.
    let mut gw = GatewayClient::connect_with(&addr, Some(&tls)).unwrap();
    assert!(matches!(gw.login("soak-bot-1").unwrap(), Resp::Login { .. }));
    let ticket = loop {
        match gw.call(Req::FieldTicket { hero, field: 0 }).unwrap() {
            Resp::Err { .. } => std::thread::sleep(Duration::from_millis(200)),
            r => break r,
        }
    };
    let Resp::Ticket { host, port, ticket, key, .. } = ticket else { panic!("no ticket") };
    eprintln!("{:?} ticket", t0.elapsed());
    let killer = std::thread::spawn(move || {
        std::thread::sleep(Duration::from_secs(12));
        child.kill().unwrap();
        child.wait().unwrap();
    });
    let play = PlayOpts { bank: false, max_ticks: 20 * 60, ..PlayOpts::default() };
    // The bot's lockstep clock stops with the server, so it is left to the process's end.
    std::thread::spawn(move || {
        let _ = play_field(&mut gw, &host, port, ticket, key, &play);
    });
    killer.join().unwrap();
    // The store, reopened cold: nothing banked is gone, and it verifies.
    eprintln!("{:?} killed", t0.elapsed());
    drop(helper);
    let store = SqliteStore::open(&db).unwrap();
    let after = held(&store, hero);
    assert!(after.0 >= before.0 && after.1 >= before.1, "{before:?} -> {after:?}");
    assert_eq!(store.grave(hero).unwrap(), stone, "a gravestone of hers stands as it did");
    let rep = store.verify().unwrap();
    assert!(rep.problems.is_empty(), "{:?}", rep.problems);
    drop(store);
    // A restarted server takes her back.
    let (mut again, addr) = spawn(&db);
    // The dev certificate was kept: the same trust still works after the restart.
    let mut gw = GatewayClient::connect_with(&addr, Some(&tls)).unwrap();
    assert!(matches!(gw.login("soak-bot-1").unwrap(), Resp::Login { .. }));
    let heroes = gw.heroes().unwrap();
    assert!(heroes.iter().any(|h| h.id == hero && h.class_xp >= before.1));
    assert!(matches!(gw.call(Req::EnterTown { hero }).unwrap(), Resp::Town { .. }));
    again.kill().unwrap();
    again.wait().unwrap();
    for f in files(&db) {
        let _ = std::fs::remove_file(f);
    }
}

/// The stop: a realm run as the supervisor runs it (`--ops-conf`) is asked to stop by the file
/// `realm_ops::runtime::GATEWAY_STOP` beside its ops.conf (what `realm-ops stop` and `restart` drop). It banks
/// every hero still in a field (her whole haul, as a gate would) and exits by itself within a bounded time; what
/// she held at the stop is what a restarted realm loads. A kill (the test above) would have lost that haul.
#[test]
fn a_server_asked_to_stop_banks_every_haul_and_exits() {
    let dir = std::env::temp_dir().join(format!("realm-stop-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let db = dir.join("realm.db");
    let mut conf = realm_ops::config::template();
    conf.push_str(&format!("\nmetrics_port = 0\nadmin_port = 0\nbackup_every_mins = 0\nlog_dir = {0}/logs\ndb = {0}/realm.db\nbackup_dir = {0}/backups\n", dir.display()));
    std::fs::write(dir.join("ops.conf"), conf).unwrap();
    let spawn_conf = || {
        let mut child = Command::new(env!("CARGO_BIN_EXE_realm-gateway"))
            .args([&format!("--db={}", db.display()), "--dev-login", "--dev-cert", "--bind=127.0.0.1", "--public-host=127.0.0.1", "--port=0", "--field-port=0", "--fields=0", "--monsters=1500", "--seed=5", &format!("--ops-conf={}/ops.conf", dir.display())])
            .stdout(Stdio::piped())
            .spawn()
            .expect("spawn realm-gateway");
        let mut out = BufReader::new(child.stdout.take().unwrap());
        let mut line = String::new();
        while !line.starts_with("LISTEN") {
            line.clear();
            assert!(out.read_line(&mut line).unwrap() > 0, "the gateway ended before LISTEN");
        }
        let tcp = line.split_whitespace().find_map(|w| w.strip_prefix("tcp=")).expect("a LISTEN line").to_string();
        // Keep reading its output so it never blocks on a full pipe.
        std::thread::spawn(move || for _ in out.lines() {});
        (child, tcp)
    };
    let (mut child, addr) = spawn_conf();
    // Reads only: the store has one writer, the running gateway (`prepared_hero`).
    let helper = SqliteStore::open(&db).unwrap();
    let mut st = BotStats::default();
    let tls = tls(&db);
    // A first outing by the hero a new player gets (class level 1, in by the gate), not `prepared_hero`: at class
    // level 12 the road's first monsters pay no class XP, and the stop below must bank some. The road is hard on
    // her: she may well fall here and leave a gravestone, which the stop must not touch.
    cycle(&addr, Some(&tls), 1, 0, &PlayOpts { fight_ticks: 100, drop_after_bank: true, ..PlayOpts::default() }, &|_| {}, &mut st).expect("a first cycle");
    assert!(st.mismatches == 0 && st.errors.is_empty(), "{st:?}");
    // A second outing that never banks by itself: she fights until the realm stops.
    let mut gw = GatewayClient::connect_with(&addr, Some(&tls)).unwrap();
    assert!(matches!(gw.login("soak-bot-1").unwrap(), Resp::Login { .. }));
    let hero = gw.heroes().unwrap().into_iter().find(|h| !h.deleted).expect("her hero").id;
    let ticket = loop {
        match gw.call(Req::FieldTicket { hero, field: 0 }).unwrap() {
            Resp::Err { .. } => std::thread::sleep(Duration::from_millis(200)),
            r => break r,
        }
    };
    // Read once the ticket is given: her first outing is over and settled in the store by then.
    let before = held(&helper, hero);
    let stone = helper.grave(hero).unwrap();
    let Resp::Ticket { host, port, ticket, key, .. } = ticket else { panic!("no ticket") };
    // The stop is asked once she carries coin and class XP, not after a fixed time: a slow join or a quiet road
    // left her with nothing at twelve seconds on CI, and a stop with nothing to bank proves nothing.
    let carrying = Arc::new(std::sync::atomic::AtomicBool::new(false));
    let play = PlayOpts { bank: false, max_ticks: 20 * 120, carrying: Some(carrying.clone()), ..PlayOpts::default() };
    let bot = std::thread::spawn(move || play_field(&mut gw, &host, port, ticket, key, &play));
    let out_since = std::time::Instant::now();
    while !carrying.load(std::sync::atomic::Ordering::Relaxed) {
        if bot.is_finished() || out_since.elapsed() > Duration::from_secs(90) {
            let _ = child.kill();
            let _ = child.wait();
            let o = bot.join().unwrap();
            panic!("she never carried coin and class XP to bank in 90 s of her outing: {o:?}");
        }
        std::thread::sleep(Duration::from_millis(20));
    }
    std::fs::write(dir.join(realm_ops::runtime::GATEWAY_STOP), "").unwrap();
    let asked = std::time::Instant::now();
    let status = loop {
        if let Some(s) = child.try_wait().unwrap() {
            break s;
        }
        if asked.elapsed() > Duration::from_secs(30) {
            child.kill().unwrap();
            child.wait().unwrap();
            panic!("the gateway did not stop within 30 s of being asked (a stop is a kill)");
        }
        std::thread::sleep(Duration::from_millis(100));
    };
    assert!(status.success(), "a requested stop ends cleanly: {status}");
    assert!(!dir.join(realm_ops::runtime::GATEWAY_STOP).exists(), "the request is taken");
    let outcome = bot.join().unwrap();
    // The store, reopened cold: her haul was banked at the stop.
    drop(helper);
    let store = SqliteStore::open(&db).unwrap();
    let after = held(&store, hero);
    assert!(after.0 > before.0 && after.1 > before.1, "the haul and class XP of the stopped outing are banked: {before:?} -> {after:?} ({outcome:?})");
    // Her client must have been told how the outing ended: a session that broke instead is a failure too.
    let o = outcome.unwrap_or_else(|e| panic!("her session did not see the outing end: {e}"));
    assert_eq!(o.left, 4, "she left by the shutdown: {o:?}");
    assert_eq!(after.0, before.0 + o.coin, "all of her haul's coin, none lost: {o:?}");
    assert_eq!(store.grave(hero).unwrap(), stone, "a gravestone of hers stands as it did");
    assert!(store.verify().unwrap().problems.is_empty());
    drop(store);
    // A restarted realm loads what she had at the stop.
    let (mut again, addr) = spawn_conf();
    let mut gw = GatewayClient::connect_with(&addr, Some(&tls)).unwrap();
    assert!(matches!(gw.login("soak-bot-1").unwrap(), Resp::Login { .. }));
    let info = gw.heroes().unwrap().into_iter().find(|h| h.id == hero).expect("her hero");
    assert_eq!(info.class_xp, after.1);
    assert!(matches!(gw.call(Req::EnterTown { hero }).unwrap(), Resp::Town { .. }));
    std::fs::write(dir.join(realm_ops::runtime::GATEWAY_STOP), "").unwrap();
    let t = std::time::Instant::now();
    while again.try_wait().unwrap().is_none() && t.elapsed() < Duration::from_secs(30) {
        std::thread::sleep(Duration::from_millis(100));
    }
    let _ = again.kill();
    let _ = again.wait();
    let _ = std::fs::remove_dir_all(&dir);
}

/// A stop request left from before (a gateway killed mid-stop, then started by hand) does not stop the next start:
/// the gateway clears it when it starts, and only a new one stops it.
#[test]
fn a_leftover_stop_request_does_not_stop_a_fresh_start() {
    let dir = std::env::temp_dir().join(format!("realm-stale-stop-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let mut conf = realm_ops::config::template();
    conf.push_str(&format!("\nmetrics_port = 0\nadmin_port = 0\nbackup_every_mins = 0\nlog_dir = {0}/logs\ndb = {0}/realm.db\nbackup_dir = {0}/backups\n", dir.display()));
    std::fs::write(dir.join("ops.conf"), conf).unwrap();
    let ask = dir.join(realm_ops::runtime::GATEWAY_STOP);
    std::fs::write(&ask, "").unwrap();
    let mut child = Command::new(env!("CARGO_BIN_EXE_realm-gateway"))
        .args([&format!("--db={}/realm.db", dir.display()), "--dev-login", "--bind=127.0.0.1", "--port=0", "--field-port=0", "--fields=0", "--monsters=100", &format!("--ops-conf={}/ops.conf", dir.display())])
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let mut out = BufReader::new(child.stdout.take().unwrap());
    let mut line = String::new();
    while !line.starts_with("LISTEN") {
        line.clear();
        if out.read_line(&mut line).unwrap() == 0 {
            break;
        }
    }
    std::thread::spawn(move || for _ in out.lines() {});
    std::thread::sleep(Duration::from_secs(1));
    let alive = child.try_wait().unwrap().is_none();
    if alive {
        std::fs::write(&ask, "").unwrap();
    }
    let t = std::time::Instant::now();
    while child.try_wait().unwrap().is_none() && t.elapsed() < Duration::from_secs(20) {
        std::thread::sleep(Duration::from_millis(100));
    }
    let stopped = child.try_wait().unwrap().is_some_and(|s| s.success());
    let _ = child.kill();
    let _ = child.wait();
    let _ = std::fs::remove_dir_all(&dir);
    assert!(alive, "a stale stop request stopped the fresh gateway at once");
    assert!(stopped, "a new request stops it");
}
