//! Rules 2, stat points spent in the field (Curtis, 15 Dec 2026: "adding stat points should be able to be done any
//! time you level up"): the sheet over the field sends SPEND POINT as in town; the gateway hands it to her copy of
//! the field, which checks it against the points her banked levels earned and puts it in a tick's record, so her
//! own client applies it at the same tick (no hash differs); her flush banks it in the store.

use realm_gateway::bot::{play_field, PlayOpts};
use realm_gateway::client::GatewayClient;
use realm_gateway::gateway::{Config, Gateway};
use realm_gateway::proto::*;
use realm_server::host::HostOpts;
use realm_server::sim::SimOpts;
use realm_store::*;
use std::sync::Arc;
use std::time::{Duration, Instant};

#[test]
fn points_spent_in_the_field_apply_at_once_on_her_copy_and_are_banked_and_a_spend_past_them_is_refused() {
    let db = std::env::temp_dir().join(format!("realm-field-points-{}.db", std::process::id()));
    let _ = std::fs::remove_file(&db);
    let store = Arc::new(SqliteStore::open(&db).unwrap());
    let gw = Gateway::start(store.clone(), Config { dev_login: true, secret: 23, ..Config::default() });
    let sim = SimOpts { field: 0, seed: 3, monsters: 200, threads: 1, bots: 0, rally_permille: 0, level: 0, vault: None };
    gw.add_host(HostOpts { sim, port: 0, ..HostOpts::default() }).unwrap();
    let l = realm_gateway::conn::listen(gw.clone(), "127.0.0.1:0").unwrap();
    let mut c = GatewayClient::connect_plain(&l.addr.to_string()).unwrap();
    assert!(matches!(c.login("spender").unwrap(), Resp::Login { .. }));
    let h = match c.call(Req::CreateHero { name: "Spender".into(), race: 0, class: 1, look: 1, self_found: false }).unwrap() {
        Resp::HeroCreated(id) => id,
        x => panic!("{x:?}"),
    };
    // Three levels banked on an earlier outing: three points, none spent.
    let d = OutingDelta { xp: realm_gateway::sheet::xp_to_reach(4), levels: 3, ..OutingDelta::default() };
    store.apply_outing(Meta::system(9_000_001, 1), h, d).unwrap();
    let (host, port, ticket, key) = match c.call(Req::FieldTicket { hero: h, field: 0 }).unwrap() {
        Resp::Ticket { host, port, ticket, key, .. } => (host, port, ticket, key),
        x => panic!("{x:?}"),
    };
    // Two points on MIGHT, then five on VIGOR (she has one left: refused by the field), then one on VIGOR.
    let spend = vec![(40, h, 0u8, 2u16), (60, h, 1, 5), (80, h, 1, 1)];
    let play = PlayOpts { fight_ticks: 120, spend, ..PlayOpts::default() };
    let out = play_field(&mut c, &host, port, ticket, key, &play).unwrap();
    assert_eq!(out.spend_resp, vec![Resp::Ok, Resp::Ok, Resp::Ok], "handed to her copy: {out:?}");
    assert_eq!(out.spent_seen, 3, "her own copy applied the two that fit: {out:?}");
    assert_eq!(out.hash_bad, 0, "and stayed in step with the server's");
    assert!(out.banked, "{out:?}");
    // Her flushes are applied on the gateway's thread: wait for the outing to settle.
    let end = Instant::now() + Duration::from_secs(20);
    while gw.ticket_count() > 0 && Instant::now() < end {
        std::thread::sleep(Duration::from_millis(20));
    }
    let p = store.hero(h).unwrap().unwrap().progress;
    assert_eq!((p.stats[0], p.stats[1]), (2, 1), "banked: {p:?}");
    let spent: u32 = p.stats.iter().map(|&s| s as u32).sum();
    assert_eq!(spent + p.unspent as u32, p.class_level as u32 - 1, "her points still add up");
    assert!(store.verify().unwrap().ok());
    // Back in town, the same request spends in the store again (and still refuses more than she has).
    if p.unspent == 0 {
        assert_ne!(c.call(Req::SpendPoint { hero: h, stat: 2, n: 1 }).unwrap(), Resp::Ok);
    }
    gw.shutdown();
    drop(l);
    let _ = std::fs::remove_file(&db);
}
