//! The world (job W2): the compressed week of bot play, and each part of it on its own: a player moved over the
//! wire when her copy closes, the queue, vaults and their keys, chests, the board, and heroes playing their own
//! class, level, job and gear in the field.

use realm_core::tables::{CLASSES, NOVICE, PRIEST, R_BOSS_CHEST, R_VAULT_CHEST, VAULTS};
use realm_gateway::bot::{play_field, PlayOpts};
use realm_gateway::client::GatewayClient;
use realm_gateway::gateway::{Config, Gateway};
use realm_gateway::proto::*;
use realm_gateway::world::copies::CopyRules;
use realm_gateway::world::week::{run_week, WeekOpts};
use realm_gateway::world::wire::{WReq, WResp};
use realm_gateway::world::WorldConfig;
use realm_server::client::LockstepClient;
use realm_server::host::{Credited, HostOpts, RewardBatch};
use realm_server::realm_clock::RealmClock;
use realm_server::sim::SimOpts;
use realm_store::*;
use std::net::UdpSocket;
use std::sync::Arc;
use std::time::{Duration, Instant};

struct Realm {
    gw: Arc<Gateway>,
    store: Arc<SqliteStore>,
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

fn realm(name: &str, world: WorldConfig, copies_of_field0: u32) -> Realm {
    let db = std::env::temp_dir().join(format!("realm-world-{}-{name}.db", std::process::id()));
    let _ = std::fs::remove_file(&db);
    let store = Arc::new(SqliteStore::open(&db).unwrap());
    let gw = Gateway::start(store.clone(), Config { dev_login: true, secret: 91, world, ..Config::default() });
    for _ in 0..copies_of_field0 {
        let sim = SimOpts { field: 0, seed: 3, monsters: 200, threads: 1, bots: 0, rally_permille: 0, level: 0, vault: None };
        gw.add_host(HostOpts { sim, port: 0, ..HostOpts::default() }).unwrap();
    }
    let l = realm_gateway::conn::listen(gw.clone(), "127.0.0.1:0").unwrap();
    Realm { gw, store, addr: l.addr.to_string(), _l: l, db }
}

fn quick(copies: CopyRules) -> WorldConfig {
    WorldConfig { copies, clock: Some(RealmClock::manual(100)), tick_us: 5_000, vault_tick_us: 1_000, dev_bots: true, monsters: 200, vault_monsters: 300, ..WorldConfig::default() }
}

fn login(r: &Realm, name: &str) -> GatewayClient {
    // A login went unanswered for 30 s once on the Windows check (23 Nov 2026) and nothing said where it was lost:
    // a failure here now says how long each step took and whether the gateway counted the login (it answered, and
    // the reply was lost on the way) or never saw it.
    let (t0, before) = (Instant::now(), r.gw.logins.load(std::sync::atomic::Ordering::Relaxed));
    let mut c = GatewayClient::connect_plain(&r.addr).unwrap_or_else(|e| panic!("login {name}: connect failed after {:?}: {e}", t0.elapsed()));
    let connected = t0.elapsed();
    match c.login(name) {
        Ok(Resp::Login { .. }) => c,
        other => panic!(
            "login {name}: {other:?} after {:?} (connected in {connected:?}); the gateway counted {} login(s) meanwhile",
            t0.elapsed(),
            r.gw.logins.load(std::sync::atomic::Ordering::Relaxed) - before
        ),
    }
}

fn hero(c: &mut GatewayClient, name: &str, class: u8) -> i64 {
    match c.call(Req::CreateHero { name: name.into(), race: 0, class, look: 1, self_found: false }).unwrap() {
        Resp::HeroCreated(id) => id,
        r => panic!("{r:?}"),
    }
}

fn level_up(r: &Realm, h: i64, level: u16) {
    let d = OutingDelta { xp: realm_gateway::sheet::xp_to_reach(level), levels: level - 1, waystone: Some((0, 0)), ..OutingDelta::default() };
    r.store.apply_outing(Meta::system(0x1E7E1 << 64 | h as u128, 1), h, d).unwrap();
}

/// What the waits below allow before calling it a stall. Each waits on something the hosts do in their own ticks
/// (a vault nobody entered closes after `VAULT_EMPTY_TICKS`, a closed copy's thread ends), which a loaded box runs
/// at a fraction of their pace: the bound is a hang guard, not a pace, and a passing wait returns at once.
const STALL_SECS: u64 = 120;

fn wait_until(secs: u64, mut ok: impl FnMut() -> bool) -> bool {
    let end = Instant::now() + Duration::from_secs(secs);
    while Instant::now() < end {
        if ok() {
            return true;
        }
        std::thread::sleep(Duration::from_millis(20));
    }
    ok()
}

fn coin(r: &Realm, h: i64) -> u64 {
    r.store.stacks(Owner::bag(h)).unwrap().iter().find(|s| s.0 == StackKind(1)).map_or(0, |s| s.1)
}

#[test]
fn a_compressed_week_of_bot_play_loses_and_doubles_nothing() {
    // Hosts at 250 Hz and a vault every sixth session of a leader keep the run near a minute and a half of CPU.
    // Outings ask for 0.8 s to 2.4 s of host ticks; a bot recalls hers after 1.5 s and follows her to the end, so some
    // outings end by a recall and the coin they bank on leaving must still be what was reported (the station's
    // `hero 126: store 1349722, reported 32019`: a bot that gave up instead left that coin unreported).
    let o = WeekOpts { bots: 32, secs: 30.0, realm_cap: 24, tick_us: 4_000, vault_every: 6, recall_secs: 1.5, ..WeekOpts::default() };
    let r = run_week(&o).unwrap();
    for e in r.errors.iter().take(5) {
        eprintln!("{e}");
    }
    for m in r.coin_mismatches.iter().take(5) {
        eprintln!("{m}");
    }
    println!("{}", r.line());
    assert!(r.ok(), "{}", r.line());
    // A tide of five minutes passes in a few host ticks at this speed, and a host the box starves misses some.
    assert!(r.counts.tides as f64 >= 7.0 * 48.0 * 6.0 / 4.0, "a week of tides in the fields: {}", r.counts.tides);
    assert!(r.counts.bosses as f64 >= 7.0 * 12.0 * 6.0 / 4.0, "field bosses: {}", r.counts.bosses);
    // About 130 outings on an idle box; a loaded one (other builds on its cores) has done under 90.
    assert!(r.outings >= 60 && r.vault_runs >= 1, "outings {} vault runs {}", r.outings, r.vault_runs);
    assert!(r.recalled >= 1, "some outings outlast the recall: {}", r.line());
}

#[test]
fn a_bot_that_dies_with_coin_in_flight_is_the_reason_its_heros_coin_mismatches() {
    // The station's Windows runs: `bot 95: cannot decrypt peer's message` then `hero 178: store 1442486, reported
    // 1432765`. A bot whose connection fails mid-outing never hears of the coin the gateway banked for her (in flight,
    // and her haul when the connection's end recalls her). Bot 2's first session drops its connection 0.7 s into its
    // outing: the error is the failure, and her mismatch names it instead of looking like a ledger bug.
    let o = WeekOpts { bots: 8, secs: 12.0, realm_cap: 8, tick_us: 4_000, recall_secs: 1.5, kill: false, fail_bot: Some(2), ..WeekOpts::default() };
    // Its own store: run_week names the default file by process and seed, which the compressed week (same seed) shares.
    let o = WeekOpts { db: Some(std::env::temp_dir().join(format!("realm-week-{}-fail-bot.db", std::process::id()))), ..o };
    let r = run_week(&o).unwrap();
    for e in &r.errors {
        eprintln!("{e}");
    }
    for m in &r.coin_mismatches {
        eprintln!("{m}");
    }
    println!("{}", r.line());
    assert!(!r.ok());
    assert_eq!(r.errors.len(), 1, "{:?}", r.errors);
    assert!(r.errors[0].starts_with("bot 2: test: dropped the connection mid-outing"), "{:?}", r.errors);
    // Coin banked before the drop and never reported shows as her mismatch, labelled with bot 2's error, and no other.
    // Whether any coin was in flight at the drop depends on how far the host got (a loaded box may be at 0), so the
    // label is held whenever the mismatch shows.
    assert!(r.coin_mismatches.len() <= 1, "{:?}", r.coin_mismatches);
    for m in &r.coin_mismatches {
        assert!(m.contains("(after bot 2: test: dropped the connection mid-outing"), "{:?}", r.coin_mismatches);
    }
    assert!(r.verify_error.is_none(), "{}", r.line());
}

#[test]
fn a_player_in_a_closing_copy_is_moved_over_the_wire_with_her_haul() {
    // The grace runs on the wall clock from the realm's start: 3 s of it ran out during the logins below on a starved
    // Windows CI box, copy 1 was already closing and the player was placed in copy 0. 12 s leaves the set-up room.
    let rules = CopyRules { cap: 50, open_at: 40, merge_under: 10, max_copies: 2, merge_grace_ms: 12_000 };
    let r = realm("move", quick(rules), 2);
    let mut a = login(&r, "drover");
    let ha = hero(&mut a, "Drover", 1);
    level_up(&r, ha, 12);
    let mut p = login(&r, "player");
    let hp = hero(&mut p, "Player", 1);
    level_up(&r, hp, 12);
    let mut b = login(&r, "drover2");
    let hb = hero(&mut b, "Drovertwo", 1);
    level_up(&r, hb, 12);
    // A host-played hero in copy 0, the player in copy 1 (the emptier), another in copy 0: copy 1 is the emptier
    // and closes into copy 0.
    assert!(matches!(a.call(Req::World(WReq::BotTicket { hero: ha, field: 0, ticks: 1_000_000 })).unwrap(), Resp::Ticket { copy: 0, .. }));
    let (host, port, ticket, key) = match p.call(Req::FieldTicket { hero: hp, field: 0 }).unwrap() {
        Resp::Ticket { host, port, ticket, copy: 1, key, .. } => (host, port, ticket, key),
        r => panic!("{r:?}"),
    };
    assert!(matches!(b.call(Req::World(WReq::BotTicket { hero: hb, field: 0, ticks: 1_000_000 })).unwrap(), Resp::Ticket { copy: 0, .. }));
    // She fights well past the merge (12 s of grace is 2,400 ticks here), then banks and leaves from the new copy.
    // The walk to a waystone is slow in host ticks when the box starves the bot (its inputs come every 50 ms).
    let play = PlayOpts { fight_ticks: 3_600, max_ticks: 30_000, ..PlayOpts::default() };
    let out = play_field(&mut p, &host, port, ticket, key, &play).unwrap_or_else(|e| panic!("{e}: {:?} {:?}", r.gw.host_loads(), r.gw.world.stats()));
    assert_eq!(out.moves, 1, "{out:?}");
    assert_eq!(out.fresh_keys, 1, "the new copy admitted her with a fresh key, sent over TLS: {out:?}");
    assert!(out.left == 0 || out.left == 1, "she left by the gate or a waystone after the move: {out:?}");
    assert_eq!(coin(&r, hp), out.coin, "what was reported banked is in her bag");
    let s = r.gw.world.stats();
    assert!(s.merges >= 1 && s.moved >= 1, "{s:?}");
    assert!(wait_until(STALL_SECS, || r.gw.host_loads().len() == 1), "the closed copy is gone: {:?}", r.gw.host_loads());
    let _ = a.call(Req::World(WReq::Recall { hero: ha }));
    let _ = b.call(Req::World(WReq::Recall { hero: hb }));
    assert!(wait_until(STALL_SECS, || r.gw.ticket_count() == 0));
}

#[test]
fn a_full_realm_queues_tells_places_and_lets_heroes_in_in_order() {
    let mut w = quick(CopyRules::default());
    w.realm_cap = 1;
    let r = realm("queue", w, 1);
    let mut cs: Vec<(GatewayClient, i64)> = (0..4)
        .map(|i| {
            let mut c = login(&r, &format!("q{i}"));
            let h = hero(&mut c, &format!("Queuer{i}"), 1);
            level_up(&r, h, 12);
            (c, h)
        })
        .collect();
    let first = cs[0].1;
    assert!(matches!(cs[0].0.call(Req::World(WReq::BotTicket { hero: first, field: 0, ticks: 1_000_000 })).unwrap(), Resp::Ticket { .. }));
    for (i, (c, h)) in cs.iter_mut().enumerate().skip(1) {
        match c.call(Req::World(WReq::BotTicket { hero: *h, field: 0, ticks: 1_000_000 })).unwrap() {
            Resp::World(WResp::Queued { place, of, .. }) => assert_eq!((place, of), (i as u32, i as u32)),
            r => panic!("{r:?}"),
        }
    }
    // Asking again while waiting is refused; leaving the queue moves the others up.
    let h2 = cs[2].1;
    assert!(matches!(cs[2].0.call(Req::FieldTicket { hero: h2, field: 0 }).unwrap(), Resp::Err { code: code::BUSY, .. }));
    let h1 = cs[1].1;
    assert_eq!(cs[1].0.call(Req::World(WReq::LeaveQueue { hero: h1 })).unwrap(), Resp::Ok);
    let place = cs[3].0.wait_push(Duration::from_secs(STALL_SECS), |r| match r {
        Resp::WorldPush(WResp::Queued { place, .. }) => Some(*place),
        _ => None,
    });
    assert_eq!(place.unwrap(), Some(2), "the last one moves up");
    // The first comes home: the head of the queue goes in with a pushed ticket.
    assert_eq!(cs[0].0.call(Req::World(WReq::Recall { hero: first })).unwrap(), Resp::Ok);
    let t = cs[2].0.wait_push(Duration::from_secs(STALL_SECS), |r| matches!(r, Resp::Ticket { .. }).then_some(()));
    assert_eq!(t.unwrap(), Some(()), "tickets {} first at {} h2 at {} queue {} {:?} {:?}", r.gw.ticket_count(), r.gw.where_is(first), r.gw.where_is(h2), r.gw.world.queue_len(), r.gw.host_loads(), r.gw.world.stats());
    assert_eq!(r.gw.where_is(h2), 2);
    // A waiter who disconnects is out of the queue.
    let h3 = cs[3].1;
    let (c3, _) = cs.pop().unwrap();
    drop(c3);
    assert!(wait_until(STALL_SECS, || r.gw.where_is(h3) == 0));
    assert_eq!(r.gw.world.queue_len(), 0);
    let s = r.gw.world.stats();
    assert_eq!((s.queued, s.admitted_from_queue), (3, 1));
}

#[test]
fn vaults_take_a_key_a_party_by_code_and_close_cleanly() {
    let mut w = quick(CopyRules::default());
    w.ticket_ttl = Duration::from_millis(300);
    let r = realm("vault", w, 1);
    let mut lead = login(&r, "leader");
    let hl = hero(&mut lead, "Leader", 1);
    level_up(&r, hl, 20);
    let key = StackKind::key(VAULTS[0].field as u32);
    // No key: refused, nothing opened.
    assert!(matches!(lead.call(Req::World(WReq::VaultOpen { hero: hl, vault: 0, seals: 2, drive_ticks: 0 })).unwrap(), Resp::Err { code: code::INSUFFICIENT, .. }));
    let grant = |n: u128| r.store.run(Meta::system(0x6E7 << 64 | n, 1), Cmd::StackCredit { to: Owner::bag(hl), kind: key, count: 1, minted: true, reason: "grant".into() }).unwrap();
    grant(1);
    // Opened and nobody comes (the ticket expires): the vault closes and the key comes back.
    match lead.call(Req::World(WReq::VaultOpen { hero: hl, vault: 0, seals: 2, drive_ticks: 0 })).unwrap() {
        Resp::World(WResp::Vault { vault: 0, seals: 2, .. }) => {}
        r => panic!("{r:?}"),
    }
    let keys = |r: &Realm| r.store.stacks(Owner::bag(hl)).unwrap().iter().find(|s| s.0 == key).map_or(0, |s| s.1);
    assert_eq!(keys(&r), 0);
    assert!(wait_until(STALL_SECS, || r.gw.world.stats().keys_refunded == 1), "{:?}", r.gw.world.stats());
    assert_eq!(keys(&r), 1);
    assert_eq!(r.gw.where_is(hl), 0, "she is free again");
    let unused = lead.wait_push(Duration::from_secs(STALL_SECS), |p| match p {
        Resp::Outing { left, .. } => Some(*left),
        _ => None,
    });
    assert_eq!(unused.unwrap(), Some(realm_gateway::gateway::LEFT_UNUSED), "her client is told the ticket went unused");
    // A party: the leader (played by the host) and a friend by the code; a stranger with a wrong code is refused.
    // The friend is made first: the leader's run starts as the vault opens and can end in a few hundred of its
    // ticks (a second at this pace), so nothing slow (a login, the store's writes) stands between the two.
    let mut fr = login(&r, "friend");
    let hf = hero(&mut fr, "Friend", 2);
    level_up(&r, hf, 20);
    let code = match lead.call(Req::World(WReq::VaultOpen { hero: hl, vault: 0, seals: 0, drive_ticks: 1 })).unwrap() {
        Resp::World(WResp::Vault { code, .. }) => code,
        r => panic!("{r:?}"),
    };
    assert!(matches!(fr.call(Req::World(WReq::VaultJoin { hero: hf, code: code ^ 2, drive_ticks: 1 })).unwrap(), Resp::Err { code: code::MISSING, .. }));
    match fr.call(Req::World(WReq::VaultJoin { hero: hf, code, drive_ticks: 1 })).unwrap() {
        Resp::World(WResp::Vault { .. }) => {}
        r => panic!("the friend's join by code: {r:?}"),
    }
    // The run ends (won or lost) and the vault banks them and closes: both pushed `left` 5.
    for (c, h) in [(&mut lead, hl), (&mut fr, hf)] {
        let left = c.wait_push(Duration::from_secs(STALL_SECS), |p| match p {
            Resp::Outing { hero, left, .. } if *hero == h && *left != 255 => Some(*left),
            _ => None,
        });
        assert_eq!(left.unwrap(), Some(5), "hero {h} left when her vault closed");
    }
    assert!(wait_until(STALL_SECS, || r.gw.world.stats().vaults_closed == 2));
    assert_eq!(r.gw.ticket_count(), 0);
    assert_eq!(r.gw.world.stats().keys_spent, 2);
    let v = r.store.verify().unwrap();
    assert!(v.problems.is_empty(), "{:?}", v.problems);
}

/// THE CLASS TRIAL (rules section 3, vault row 5): a hero of class level 10 enters it alone with no key; her win is
/// kept as a feat (no chest: it is free to enter), she cannot enter it again, and from level 40 the trainer gives her
/// a job for coin (`job_change_cost`, a traced DEBIT), refusing in words before the trial and when she is short.
#[test]
fn the_class_trial_is_entered_alone_and_its_win_lets_the_trainer_sell_a_job() {
    use realm_gateway::world::TRIAL_VAULT;
    let mut w = quick(CopyRules::default());
    w.ticket_ttl = Duration::from_secs(2);
    let r = realm("trial", w, 1);
    let mut c = login(&r, "trier");
    let h = hero(&mut c, "Trier", 1);
    let msg_of = |resp: Resp| match resp {
        Resp::Err { msg, .. } => msg,
        r => panic!("expected a refusal: {r:?}"),
    };
    let trial = |c: &mut GatewayClient| match c.call(Req::World(WReq::Trial { hero: h })).unwrap() {
        Resp::World(WResp::Trial { level, passed, job, job_level, job_price, .. }) => (level, passed, job, job_level, job_price),
        r => panic!("{r:?}"),
    };
    assert_eq!(trial(&mut c), (10, false, realm_gateway::gateway::NO_JOB, 40, realm_loot::sinks::job_change_cost(40)));
    let open = Req::World(WReq::VaultOpen { hero: h, vault: TRIAL_VAULT, seals: 0, drive_ticks: 0 });
    let m = msg_of(c.call(open.clone()).unwrap());
    assert!(m.contains("from class level 10"), "{m}");
    level_up(&r, h, 40);
    let job = CLASSES[1].jobs[0];
    let m = msg_of(c.call(Req::ChooseJob { hero: h, job }).unwrap());
    assert!(m.contains("CLASS TRIAL"), "{m}");
    // She enters alone, with no key in her bag.
    let ticket = match c.call(open.clone()).unwrap() {
        Resp::World(WResp::Vault { vault, ticket, .. }) => {
            assert_eq!(vault, TRIAL_VAULT);
            ticket
        }
        r => panic!("{r:?}"),
    };
    // The trial's last boss falls: the host's VAULT CHEST reward for her ticket.
    let items = |r: &Realm| r.store.items_at(PlaceKind::Bag, h).unwrap().len();
    let before = items(&r);
    let cr = Credited { hero: h as u64, ticket, slot: 0, luck: 0 };
    r.gw.on_reward(RewardBatch { host: 1, field_seed: 5, tick: 900, index: 1, kind: R_VAULT_CHEST, source: 0, level: 10, seals: 0, boss: 0, vault: TRIAL_VAULT, heroes: vec![(cr, 0)] });
    assert_eq!(items(&r), before, "the trial pays no chest");
    assert_eq!(r.gw.world.stats().trials_passed, 1);
    let pushed = c.wait_push(Duration::from_secs(STALL_SECS), |p| match p {
        Resp::WorldPush(WResp::Trial { passed, .. }) => Some(*passed),
        _ => None,
    });
    assert_eq!(pushed.unwrap(), Some(true), "her client is told she passed");
    assert!(trial(&mut c).1);
    // Short of coin: told the price in words; then she pays and is a job.
    let price = realm_loot::sinks::job_change_cost(40);
    let m = msg_of(c.call(Req::ChooseJob { hero: h, job }).unwrap());
    assert!(m.contains("trainer asks") && m.contains("carries"), "{m}");
    r.store.stack_credit(Meta::system(0x7E1A3 << 64, 1), Owner::bag(h), StackKind::COIN, price + 7, true, "grant").unwrap();
    assert!(matches!(c.call(Req::ChooseJob { hero: h, job }).unwrap(), Resp::Smith { amount, .. } if amount == price));
    assert_eq!(r.store.hero(h).unwrap().unwrap().progress.job, job);
    assert_eq!(r.store.stack(Owner::bag(h), StackKind::COIN).unwrap(), 7);
    let m = msg_of(c.call(Req::ChooseJob { hero: h, job }).unwrap());
    assert!(m.contains("already"), "{m}");
    let flows = r.store.coin_flows().unwrap();
    assert!(flows.iter().any(|f| f.0 == "DEBIT" && f.1 == "job" && f.4 as u64 == price), "{flows:?}");
    // Once passed, the trial is not entered again (it is free: no farming it).
    let _ = c.wait_push(Duration::from_secs(STALL_SECS), |p| match p {
        Resp::Outing { hero, left, .. } if *hero == h && *left != 255 => Some(*left),
        _ => None,
    });
    assert!(wait_until(STALL_SECS, || r.gw.where_is(h) == 0), "she is back in town once the empty trial closes");
    let m = msg_of(c.call(open).unwrap());
    assert!(m.contains("passed THE CLASS TRIAL already"), "{m}");
    assert!(r.store.verify().unwrap().problems.is_empty());
}

#[test]
fn a_reward_rolls_a_chest_for_each_hero_with_a_ticket() {
    let r = realm("chest", quick(CopyRules::default()), 1);
    let mut c = login(&r, "chester");
    let h = hero(&mut c, "Chester", 3);
    level_up(&r, h, 30);
    let ticket = match c.call(Req::World(WReq::BotTicket { hero: h, field: 0, ticks: 1_000_000 })).unwrap() {
        Resp::Ticket { ticket, .. } => ticket,
        r => panic!("{r:?}"),
    };
    let items = |r: &Realm| r.store.items_at(PlaceKind::Bag, h).unwrap().len();
    let before = items(&r);
    let cr = Credited { hero: h as u64, ticket, slot: 0, luck: 0 };
    let batch = |kind: u8, index: u32| RewardBatch { host: 1, field_seed: 5, tick: 900, index, kind, source: 0, level: 10, seals: 3, boss: 0, vault: 0, heroes: vec![(cr, 5_000)] };
    r.gw.on_reward(batch(R_BOSS_CHEST, 1));
    let after_boss = items(&r);
    assert!(after_boss >= before + 2, "a boss chest holds two item rolls from RARE: {before} -> {after_boss}");
    r.gw.on_reward(batch(R_VAULT_CHEST, 2));
    assert!(items(&r) >= after_boss + 2 * 3, "a vault chest of three seals is three rounds: {after_boss} -> {}", items(&r));
    // No ticket, no chest.
    let mut stranger = batch(R_BOSS_CHEST, 3);
    stranger.heroes[0].0.ticket ^= 1;
    let n = items(&r);
    r.gw.on_reward(stranger);
    assert_eq!(items(&r), n);
    assert_eq!(r.gw.world.stats().chests, 2);
    let _ = c.call(Req::World(WReq::Recall { hero: h }));
}

#[test]
fn a_chests_coin_is_in_the_coin_her_outing_push_reports() {
    // The station's 2-hour world proof: `hero 126: store 210708, reported 210087` with no bot error. A tide's cache,
    // a boss's, the world's or a vault's chest mints coin straight into her bag (`Gateway::reward`), outside her
    // outing's flushes, so the Outing push (the coin banked for the ticket, which a bot reports and the client shows)
    // never held it. It is banked for the ticket, so it is told in her pushes now: at once (left 255) and in the last.
    let r = realm("chest-coin", quick(CopyRules::default()), 1);
    let mut c = login(&r, "coiner");
    let h = hero(&mut c, "Coiner", 3);
    level_up(&r, h, 30);
    let ticket = match c.call(Req::World(WReq::BotTicket { hero: h, field: 0, ticks: 1_000_000 })).unwrap() {
        Resp::Ticket { ticket, .. } => ticket,
        r => panic!("{r:?}"),
    };
    // In the field (her host plays her), so her outing's own flushes bank coin too and the last push is a recall's.
    assert!(wait_until(STALL_SECS, || r.gw.world_members().iter().any(|m| m.4.contains(&(h as u64)))), "she never entered the field");
    let cr = Credited { hero: h as u64, ticket, slot: 0, luck: 0 };
    let batch = |kind: u8, index: u32| RewardBatch { host: 1, field_seed: 5, tick: 900, index, kind, source: 0, level: 10, seals: 3, boss: 0, vault: 0, heroes: vec![(cr, 5_000)] };
    for (i, kind) in [realm_core::tables::R_TIDE_CACHE, R_BOSS_CHEST, realm_core::tables::R_WORLD_EPIC, R_VAULT_CHEST].into_iter().enumerate() {
        let before = coin(&r, h);
        r.gw.on_reward(batch(kind, 10 + i as u32));
        let got = coin(&r, h) - before;
        assert!(got > 0, "reward kind {kind} pays coin");
        // Told at once: a push of the ticket's banked coin, the chest's included.
        let told = c.wait_push(Duration::from_secs(5), |p| match p {
            Resp::Outing { hero, coin, left: 255, .. } if *hero == h => Some(*coin),
            _ => None,
        });
        assert!(told.unwrap().is_some_and(|t| t >= got), "reward kind {kind}: {got} coin and no push telling it");
    }
    assert_eq!(r.gw.world.stats().chests, 4);
    let _ = c.call(Req::World(WReq::Recall { hero: h })).unwrap();
    let end = Instant::now() + Duration::from_secs(STALL_SECS);
    let mut last = None;
    while last.is_none() && Instant::now() < end {
        last = c
            .wait_push(Duration::from_millis(200), |p| match p {
                Resp::Outing { hero, coin, left, .. } if *hero == h && *left != 255 => Some((*coin, *left)),
                _ => None,
            })
            .unwrap();
    }
    let (reported, left) = last.expect("her outing ended");
    assert_ne!(left, realm_gateway::gateway::LEFT_UNUSED, "she was in the field");
    assert_eq!(coin(&r, h), reported, "the coin in her bag is the coin her outing reported (chests included)");
}

#[test]
fn the_board_counts_down_every_field_and_the_world_boss() {
    let r = realm("board", quick(CopyRules::default()), 1);
    let mut c = login(&r, "reader");
    match c.call(Req::World(WReq::Board)).unwrap() {
        Resp::World(WResp::Board { clock, fields, world_field, world_in, copies, .. }) => {
            assert!((100..200).contains(&clock));
            assert_eq!(fields.len(), 6);
            for f in &fields {
                assert_eq!(f.tide_in as u64, realm_core::tide_start(f.field, 0) - clock);
            }
            assert_eq!(world_field, 0);
            assert_eq!(world_in as u64, realm_core::world_ride(0).1 - clock);
            assert_eq!(copies, vec![(0, 0, 0)]);
        }
        r => panic!("{r:?}"),
    }
}

/// A hero in the field is her saved self: class, class level, job and gear come from her sheet (THE TOWER, top
/// level 50, so her 45 is under the field's ceiling of top + 2). Below class level 10 every class plays as a
/// NOVICE (rules section 3, the core's rule: the class comes with level 10).
#[test]
fn heroes_play_their_own_class_level_job_and_gear() {
    let r = realm("sheet", quick(CopyRules::default()), 0);
    let sim = SimOpts { field: 4, seed: 3, monsters: 200, threads: 1, bots: 0, rally_permille: 0, level: 0, vault: None };
    r.gw.add_host(HostOpts { sim, port: 0, ..HostOpts::default() }).unwrap();
    let mut c = login(&r, "priestess");
    let h = hero(&mut c, "Priestess", PRIEST);
    level_up(&r, h, 45);
    let job = CLASSES[PRIEST as usize].jobs[1];
    r.store.hero_feat(Meta::system(0x7E1A1 << 64, 1), h, feats::CLASS_TRIAL).unwrap();
    let price = realm_loot::sinks::job_change_cost(45);
    r.store.stack_credit(Meta::system(0x7E1A2 << 64, 1), Owner::bag(h), StackKind::COIN, price, true, "grant").unwrap();
    assert!(matches!(c.call(Req::ChooseJob { hero: h, job }).unwrap(), Resp::Smith { amount, .. } if amount == price));
    let spec = ItemSpec { base: 1, gear_slot: 2, item_level: 40, rarity: 2, lines: vec![(3, 9), (1, 4)], sockets: 0, plus: 0, bound: false };
    let item = match r.store.run(Meta::system(0x17E << 64, 1), Cmd::Mint { to: Dest::bag(h), spec, reason: "grant".into() }).unwrap() {
        Reply::Item(id, _) => id,
        r => panic!("{r:?}"),
    };
    assert_eq!(c.call(Req::Equip { hero: h, item }).unwrap(), Resp::Ok);
    let mut n = login(&r, "newcomer");
    let hn = hero(&mut n, "Newcomer", PRIEST);
    for (cl, id, want_class, want_level) in [(&mut c, h, PRIEST, 45u8), (&mut n, hn, NOVICE, 1u8)] {
        let (port, ticket, key) = match cl.call(Req::FieldTicket { hero: id, field: 4 }).unwrap() {
            Resp::Ticket { port, ticket, key, .. } => (port, ticket, key),
            r => panic!("{r:?}"),
        };
        let sock = UdpSocket::bind("127.0.0.1:0").unwrap();
        sock.connect(("127.0.0.1", port)).unwrap();
        sock.set_nonblocking(true).unwrap();
        let mut lc = LockstepClient::with_ticket(ticket, key, 1);
        let mut buf = [0u8; 2048];
        let end = Instant::now() + Duration::from_secs(STALL_SECS);
        let mut seen = None;
        while Instant::now() < end && seen.is_none() {
            if !lc.welcomed() {
                let _ = sock.send(&lc.hello());
            }
            while let Ok(k) = sock.recv(&mut buf) {
                lc.receive(&buf[..k]);
            }
            lc.apply();
            if lc.welcomed() {
                let _ = sock.send(&lc.input_word(0));
            }
            if let Some(p) = lc.hero_player() {
                assert_eq!(p.sheet.class_level as u8, want_level.max(1));
                seen = Some((p.class, p.class_level, p.job, p.sheet.gear));
            }
            std::thread::sleep(Duration::from_millis(10));
        }
        let (class, level, j, gear) = seen.expect("she is in the field");
        assert_eq!((class, level), (want_class, want_level), "hero {id}");
        if want_class == PRIEST {
            assert_eq!(j, job, "her job");
            assert_eq!((gear[3], gear[1]), (9, 4), "her gear's lines");
        }
        let _ = sock.send(&lc.bye());
    }
}

/// Heroes the stop test puts in the field at once (measured: see `a_stop_banks_every_hero_in_the_fields_in_time`).
const STOP_HEROES: usize = 1000;

/// A stop with a crowd in the field: every hero the host plays is in when the realm is stopped (`Gateway::shutdown`,
/// what `realm-gateway` runs on `gateway.stop`). Each is banked with her whole haul (the coin she is told is the coin
/// in her bag), nobody holds a ticket after, and the stop is well inside `realm_ops::supervise::STOP_GRACE`.
#[test]
fn a_stop_banks_every_hero_in_the_fields_in_time() {
    stop_a_crowd("stop-crowd", STOP_HEROES, Duration::from_secs(3));
}

fn stop_a_crowd(name: &str, heroes: usize, fight: Duration) {
    let r = realm(name, quick(CopyRules { cap: 2_000, open_at: 2_000, ..CopyRules::default() }), 1);
    let t0 = Instant::now();
    let mut crowd: Vec<(GatewayClient, i64)> = Vec::with_capacity(heroes);
    for i in 0..heroes {
        let mut c = login(&r, &format!("crowd{i}"));
        let h = hero(&mut c, &format!("Crowd{i}"), 1 + (i % 4) as u8);
        level_up(&r, h, 12);
        match c.call(Req::World(WReq::BotTicket { hero: h, field: 0, ticks: 1_000_000 })).unwrap() {
            Resp::Ticket { .. } => {}
            x => panic!("hero {i}: {x:?}"),
        }
        crowd.push((c, h));
    }
    let in_fields = || r.gw.host_loads().iter().map(|l| l.2).sum::<u32>() as usize;
    assert!(wait_until(STALL_SECS, || in_fields() == heroes), "all in: {} of {heroes}", in_fields());
    let ready = t0.elapsed();
    // They fight, so there are hauls to lose.
    std::thread::sleep(fight);
    let asked = Instant::now();
    r.gw.shutdown();
    let took = asked.elapsed();
    eprintln!("stop: {heroes} heroes after {fight:?} of fighting, in the field (in after {ready:?}) banked and stopped in {took:?}");
    assert!(took < realm_ops::supervise::STOP_GRACE / 2, "the stop took {took:?}");
    assert_eq!(r.gw.ticket_count(), 0, "nobody is left in a field");
    let (mut total, mut banked_on_the_way) = (0u64, 0usize);
    for (c, h) in crowd.iter_mut() {
        // Every Outing push she got, up to the one that ends her outing. Each carries her outing's total so far (a
        // flush on the way is one, `left` 255), so the last is what she banked in all, never the sum of them.
        let mut coin_told = 0u64;
        let mut on_the_way = false;
        let left = loop {
            let told = c.wait_push(Duration::from_secs(10), |p| match p {
                Resp::Outing { hero, coin, left, .. } if *hero == *h => Some((*coin, *left)),
                _ => None,
            });
            let (coin, left) = told.unwrap().unwrap_or_else(|| panic!("hero {h} was not told her outing ended"));
            assert!(coin >= coin_told, "hero {h}: a total never goes down ({coin_told} then {coin})");
            on_the_way |= left == 255 && coin > 0;
            coin_told = coin;
            if left != 255 {
                break left;
            }
        };
        assert_eq!(left, 4, "hero {h} left by the shutdown");
        assert_eq!(coin(&r, *h), coin_told, "hero {h}: her whole haul is in her bag");
        total += coin_told;
        banked_on_the_way += on_the_way as usize;
    }
    eprintln!("stop: {banked_on_the_way} of {heroes} heroes had banked coin before the stop");
    assert!(total > 0, "the crowd had hauls to bank");
}

#[test]
fn gathering_keeps_its_xp_on_the_hero_and_tells_her_a_new_level() {
    // Rules 6, gathering: each R_GATHER pays its goods and GATHER_XP_BASE + the node's level of XP in the node's
    // skill, saved at once; reaching a level is pushed to her alone.
    use realm_core::tables::{GATHER_XP_BASE, R_GATHER, gather_level};
    let r = realm("gather-xp", quick(CopyRules::default()), 1);
    let mut c = login(&r, "miner");
    let h = hero(&mut c, "Miner", 3);
    let ticket = match c.call(Req::World(WReq::BotTicket { hero: h, field: 0, ticks: 1_000_000 })).unwrap() {
        Resp::Ticket { ticket, .. } => ticket,
        r => panic!("{r:?}"),
    };
    assert!(wait_until(STALL_SECS, || r.gw.world_members().iter().any(|m| m.4.contains(&(h as u64)))), "she never entered the field");
    let cr = Credited { hero: h as u64, ticket, slot: 0, luck: 0 };
    let level = 10u8;
    for i in 0..6u32 {
        r.gw.on_reward(RewardBatch { host: 1, field_seed: 5, tick: 900 + i, index: i, kind: R_GATHER, source: 0, level, seals: 0, boss: 0, vault: 0, heroes: vec![(cr, 1)] });
    }
    let xp = 6 * (GATHER_XP_BASE + level as u64);
    assert_eq!(r.store.hero(h).unwrap().unwrap().progress.gather, [xp, 0, 0], "MINING XP kept");
    assert!(r.store.stack(Owner::bag(h), StackKind::material(0)).unwrap() > 0, "embers paid");
    let told = c.wait_push(Duration::from_secs(5), |p| match p {
        Resp::WorldPush(WResp::Skill { skill, level }) => Some((*skill, *level)),
        _ => None,
    });
    assert_eq!(told.unwrap(), Some((0, gather_level(xp))), "the new level is told");
    assert!(gather_level(xp) >= 2);
    // Her outing's tally counts the nodes (the return panel's NODES GATHERED).
    let tally = c.wait_push(Duration::from_secs(5), |p| match p {
        Resp::Outing { hero, gathered, .. } if *hero == h && *gathered == 6 => Some(*gathered),
        _ => None,
    });
    assert_eq!(tally.unwrap(), Some(6), "six nodes are told on her outing");
    let _ = c.call(Req::World(WReq::Recall { hero: h }));
    assert!(r.store.verify().unwrap().problems.is_empty());
}

#[test]
fn a_bounty_counts_the_rewards_that_fit_it_and_pays_once_when_done() {
    // The bounty board (world.md, bounties): today's first job, done by rewards of its kind, pays coin and XP once.
    use realm_gateway::world::bounty::{ANY, JOBS, day_of, jobs_of, pay_of};
    let r = realm("bounty", quick(CopyRules::default()), 1);
    let mut c = login(&r, "hunter");
    let h = hero(&mut c, "Hunter", 3);
    let ticket = match c.call(Req::World(WReq::BotTicket { hero: h, field: 0, ticks: 1_000_000 })).unwrap() {
        Resp::Ticket { ticket, .. } => ticket,
        r => panic!("{r:?}"),
    };
    assert!(wait_until(STALL_SECS, || r.gw.world_members().iter().any(|m| m.4.contains(&(h as u64)))), "she never entered the field");
    let day = day_of(std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_millis() as i64);
    let job = jobs_of(h, day)[0];
    let (kind, node, need) = JOBS[job as usize];
    let seals = if node == ANY { 0 } else { node };
    let before = r.store.stack(Owner::bag(h), StackKind::COIN).unwrap();
    let cr = Credited { hero: h as u64, ticket, slot: 0, luck: 0 };
    // Twice what it asks: the extra ones count for nothing more.
    for i in 0..(2 * need as u32) {
        r.gw.on_reward(RewardBatch { host: 1, field_seed: 5, tick: 700 + i, index: i, kind, source: 0, level: 5, seals, boss: 0, vault: 0, heroes: vec![(cr, 1)] });
    }
    let hero_now = r.store.hero(h).unwrap().unwrap();
    assert_eq!(hero_now.progress.bounty[0], day, "today's board is kept");
    assert_eq!(hero_now.progress.bounty[1], need as u32, "the first row is full and no more");
    let (coin, _) = pay_of(hero_now.progress.class_level);
    let after = r.store.stack(Owner::bag(h), StackKind::COIN).unwrap();
    assert!(after >= before + coin, "the bounty paid its coin: {before} -> {after}");
    let told = c.wait_push(Duration::from_secs(5), |p| match p {
        Resp::WorldPush(WResp::Bounties { rows, changed: 0, .. }) if rows[0].1 == need => Some(rows[0]),
        _ => None,
    });
    assert_eq!(told.unwrap(), Some((job, need, need)), "her field is told the row is done");
    match c.call(Req::World(WReq::Bounties { hero: h })).unwrap() {
        Resp::World(WResp::Bounties { day: d, rows, .. }) => {
            assert_eq!(d, day);
            assert_eq!(rows.len(), 3);
            assert_eq!(rows[0], (job, need, need));
        }
        r => panic!("{r:?}"),
    }
    let _ = c.call(Req::World(WReq::Recall { hero: h }));
    assert!(r.store.verify().unwrap().problems.is_empty());
}
