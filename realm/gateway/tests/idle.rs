//! The idle timeout (`life::idle`; Curtis, 15 Dec 2026): a connection with no sign of a player is warned, then
//! logged out by the server; her client's HERE keeps it; a hero in a field is sent home banked (kicked, never fled:
//! no gravestone), and only then is the connection closed.

use realm_gateway::bot::{play_field, PlayOpts};
use realm_gateway::client::GatewayClient;
use realm_gateway::gateway::{Config, Gateway};
use realm_gateway::life::idle::{Idle, IDLE_MS, IDLE_WARN_MS};
use realm_gateway::life::wire::{LReq, LResp};
use realm_gateway::proto::*;
use realm_server::host::HostOpts;
use realm_server::sim::SimOpts;
use realm_store::*;
use std::sync::Arc;
use std::time::{Duration, Instant};

struct Realm {
    gw: Arc<Gateway>,
    addr: String,
    _l: realm_gateway::conn::Listener,
    db: std::path::PathBuf,
}

impl Drop for Realm {
    fn drop(&mut self) {
        self.gw.shutdown();
        let _ = std::fs::remove_file(&self.db);
    }
}

fn realm(name: &str, idle_ms: i64, warn_ms: i64, field: bool) -> Realm {
    let db = std::env::temp_dir().join(format!("realm-idle-{}-{name}.db", std::process::id()));
    let _ = std::fs::remove_file(&db);
    let store = Arc::new(SqliteStore::open(&db).unwrap());
    let gw = Gateway::start(store, Config { dev_login: true, secret: 19, idle_ms, idle_warn_ms: warn_ms, ..Config::default() });
    if field {
        let sim = SimOpts { field: 0, seed: 3, monsters: 200, threads: 1, bots: 0, rally_permille: 0, level: 0, vault: None };
        gw.add_host(HostOpts { sim, port: 0, ..HostOpts::default() }).unwrap();
    }
    let l = realm_gateway::conn::listen(gw.clone(), "127.0.0.1:0").unwrap();
    Realm { gw, addr: l.addr.to_string(), _l: l, db }
}

fn login(r: &Realm, name: &str) -> GatewayClient {
    let mut c = GatewayClient::connect_plain(&r.addr).unwrap();
    assert!(matches!(c.login(name).unwrap(), Resp::Login { .. }));
    c
}

fn idle_push(c: &mut GatewayClient, secs: u64) -> Option<u32> {
    c.wait_push(Duration::from_secs(secs), |p| if let Resp::LifePush(LResp::Idle { secs_left }) = p { Some(*secs_left) } else { None }).ok().flatten()
}

#[test]
fn the_watch_warns_once_then_logs_out_and_a_sign_of_her_starts_it_again() {
    let (tx, _rx) = std::sync::mpsc::channel();
    let w = Idle::default();
    assert_eq!((IDLE_MS, IDLE_WARN_MS), (30 * 60_000, 25 * 60_000), "Curtis: 30 minutes, warned at 25");
    w.touch(7, 70, &tx, 0);
    assert_eq!(w.due(IDLE_WARN_MS - 1, IDLE_MS, IDLE_WARN_MS), Default::default());
    let d = w.due(IDLE_WARN_MS, IDLE_MS, IDLE_WARN_MS);
    assert_eq!(d.warn, vec![(7, IDLE_MS - IDLE_WARN_MS)]);
    assert!(w.due(IDLE_WARN_MS + 60_000, IDLE_MS, IDLE_WARN_MS).warn.is_empty(), "warned once");
    // She moves the mouse: the clock starts again, and a later quiet spell is warned again.
    w.touch(7, 70, &tx, IDLE_WARN_MS + 90_000);
    assert_eq!(w.due(IDLE_MS + 60_000, IDLE_MS, IDLE_WARN_MS), Default::default());
    let t = IDLE_WARN_MS + 90_000 + IDLE_MS;
    let d = w.due(t, IDLE_MS, IDLE_WARN_MS);
    assert_eq!((d.warn.len(), d.out.clone()), (0, vec![(7, 70)]), "past the timeout at once: out (the warning was missed)");
    w.touch(7, 70, &tx, t + 1);
    assert_eq!(w.due(t + 1_000, IDLE_MS, IDLE_WARN_MS).closing, vec![(7, 1_000)], "once out, a late sign does not save her");
    assert_eq!(w.due(t, 0, 0), Default::default(), "0: no timeout");
}

#[test]
fn an_idle_player_in_town_is_warned_then_logged_out_and_one_at_her_keys_stays() {
    let r = realm("town", 2_500, 1_200, false);
    let mut idle = login(&r, "dozer");
    let mut here = login(&r, "awake");
    let t0 = Instant::now();
    // Her client's sign, as the shell sends it when it sees a key or the mouse.
    let mut ok = 0;
    let mut warned = None;
    while t0.elapsed() < Duration::from_millis(4_500) {
        assert!(matches!(here.call(Req::Life(LReq::Here)).unwrap(), Resp::Life(LResp::Idle { secs_left: 2 })));
        ok += 1;
        if warned.is_none() {
            warned = idle_push(&mut idle, 0);
        }
        std::thread::sleep(Duration::from_millis(250));
    }
    let left = warned.or_else(|| idle_push(&mut idle, 5)).expect("warned");
    assert!((1..=2).contains(&left), "{left} s left");
    assert_eq!(idle_push(&mut idle, 5), Some(0), "told she is logged out");
    // The connection is closed: the next request finds no one.
    assert!(idle.call(Req::Ping).is_err(), "closed");
    assert!(matches!(here.call(Req::Ping).unwrap(), Resp::Pong), "{ok} signs kept her");
    assert_eq!(r.gw.life.idle_outs.load(std::sync::atomic::Ordering::Relaxed), 1);
}

#[test]
fn an_idle_hero_in_a_field_is_sent_home_banked_and_raises_no_gravestone() {
    let r = realm("field", 4_000, 2_000, true);
    let mut c = login(&r, "stander");
    let h = match c.call(Req::CreateHero { name: "Stander".into(), race: 0, class: 1, look: 1, self_found: false }).unwrap() {
        Resp::HeroCreated(id) => id,
        x => panic!("{x:?}"),
    };
    let (host, port, ticket, key) = match c.call(Req::FieldTicket { hero: h, field: 0 }).unwrap() {
        Resp::Ticket { host, port, ticket, key, .. } => (host, port, ticket, key),
        x => panic!("{x:?}"),
    };
    // Her client plays on in the field but sends no sign of her (a bot fighting by itself): the server's clock runs.
    let play = PlayOpts { fight_ticks: 1_000_000, max_ticks: 40_000, bank: false, ..PlayOpts::default() };
    let out = play_field(&mut c, &host, port, ticket, key, &play).unwrap();
    assert_eq!(out.left, 3, "sent home by the server (kicked), not fled: {out:?}");
    assert_eq!(r.gw.world.stats().graves_raised, 0, "no gravestone for idling");
    let end = Instant::now() + Duration::from_secs(20);
    while r.gw.ticket_count() > 0 && Instant::now() < end {
        std::thread::sleep(Duration::from_millis(20));
    }
    assert_eq!(r.gw.ticket_count(), 0);
}
