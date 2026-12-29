//! The world (job W2): the compressed week of bot play, and each part of it on its own: a player moved over the
//! wire when her copy closes, the queue, vaults and their keys, chests, the board, and heroes playing their own
//! class, level, job and gear in the field.

use realm_core::tables::{VAULT_DESCENT, CLASSES, GRAVE_PX, GRAVE_TICKS, NOVICE, PRIEST, R_BOSS_CHEST, R_VAULT_CHEST, VAULTS, WAYSTONE_PX};
use realm_core::{IN_DIR, IN_INTERACT, SUB};
use realm_gateway::bot::{play_field, PlayOpts};
use realm_gateway::client::GatewayClient;
use realm_gateway::gateway::{Config, Gateway};
use realm_gateway::proto::*;
use realm_gateway::world::copies::CopyRules;
use realm_gateway::world::week::{run_week, WeekOpts};
use realm_gateway::social::wire::SReq;
use realm_gateway::world::wire::{WReq, WResp, GRAVE_ASKED, GRAVE_FELL, GRAVE_LOST, GRAVE_TAKEN};
use realm_gateway::world::WorldConfig;
use realm_server::bots::dir_toward;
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

/// Her coin wherever a store change can have put it: her bag, her gravestone (a fall moves the whole bag there) and
/// her mail (a full bag spills there when she takes the stone back).
fn held_coin(r: &Realm, h: i64) -> u64 {
    [PlaceKind::Bag, PlaceKind::Grave, PlaceKind::Mail].into_iter().map(|kind| r.store.stack(Owner { kind, id: h }, StackKind::COIN).unwrap()).sum()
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
    let s = r.gw.world.stats();
    // What she banked is hers: in her bag, or at her gravestone if she fell after a bank (a fall moves her whole bag
    // there, rules 7). The bag alone was 0 on CI (27 Dec 2026) for a bot the starved box let die after banking. Only
    // a stone whose time ran out (15 minutes of host ticks, 90 s here) destroys coin.
    let pushes: Vec<u8> = p.pushes.iter().filter_map(|r| match r { Resp::WorldPush(WResp::Grave { why, .. }) => Some(*why), _ => None }).collect();
    let held = held_coin(&r, hp);
    let why = format!("banked {} held {held} (bag {}): {out:?} {s:?} grave pushes {pushes:?}", out.coin, coin(&r, hp));
    println!("{why}");
    if pushes.contains(&GRAVE_LOST) {
        assert!(held <= out.coin, "{why}");
    } else {
        assert_eq!(held, out.coin, "what was reported banked is in her bag or at her stone: {why}");
    }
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
fn the_descent_takes_no_key_and_a_party_mate_who_steps_down_joins_the_same_one() {
    let r = realm("descent", quick(CopyRules::default()), 1);
    let mut lead = login(&r, "leader");
    let hl = hero(&mut lead, "Leader", 1);
    let mut fr = login(&r, "friend");
    let hf = hero(&mut fr, "Friend", 2);
    let mut lone = login(&r, "lone");
    let ho = hero(&mut lone, "Lone", 3);
    for (c, h) in [(&mut lead, hl), (&mut fr, hf), (&mut lone, ho)] {
        assert!(matches!(c.call(Req::EnterTown { hero: h }).unwrap(), Resp::Town { .. }));
    }
    assert_eq!(lead.call(Req::Social(SReq::PartyInvite { hero: hl, name: "Friend".into() })).unwrap(), Resp::Ok);
    assert!(matches!(fr.call(Req::Social(SReq::PartyAnswer { hero: hf, inviter: hl, accept: true })).unwrap(), Resp::Social(_)));
    let open = |c: &mut GatewayClient, h: i64| match c.call(Req::World(WReq::VaultOpen { hero: h, vault: VAULT_DESCENT, seals: 0, drive_ticks: 0 })).unwrap() {
        Resp::World(WResp::Vault { code, vault, .. }) => {
            assert_eq!(vault, VAULT_DESCENT);
            code
        }
        r => panic!("{r:?}"),
    };
    // No key asked, at level 1; the friend is sent to the leader's descent, a stranger to her own.
    let code = open(&mut lead, hl);
    assert_eq!(open(&mut fr, hf), code, "the party goes down together");
    assert_ne!(open(&mut lone, ho), code);
    assert_eq!(r.gw.world.stats().keys_spent, 0);
}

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
    for (i, kind) in [realm_core::tables::R_TIDE_CACHE, R_BOSS_CHEST, realm_core::tables::R_WORLD_EPIC, R_VAULT_CHEST, realm_core::tables::R_TALE].into_iter().enumerate() {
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
    assert_eq!(r.gw.world.stats().chests, 5, "a story encounter's chest is rolled like a tide cache");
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
        // Hers in her bag, or at her gravestone for a hero who fell after banking on the way (the same accounting as
        // the closing copy's test above); a stone whose time ran out during a slow set-up destroyed what it held.
        let lost = c.pushes.iter().any(|p| matches!(p, Resp::WorldPush(WResp::Grave { why: GRAVE_LOST, .. })));
        let held = held_coin(&r, *h);
        assert!(held == coin_told || (lost && held < coin_told), "hero {h}: her whole haul is hers: banked {coin_told} held {held} (bag {}) stone lost {lost}", coin(&r, *h));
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
fn a_fishing_spot_and_a_cairn_pay_their_own_skills_and_a_hero_in_a_field_makes_nothing() {
    // Rules 6, life skills: a fishing spot's R_GATHER (seals 3) pays the pond's fish and each fish's XP in FISHING, a
    // cairn's (seals 4) essence and the node's XP in RUNECRAFT; both are the store's `life`. A vein gives ore too.
    use realm_core::tables::{gather_level, FISH, GATHER_XP_BASE, MAT_ESSENCE, MAT_FISH, MAT_ORE, NODE_CAIRN, NODE_FISH, R_GATHER};
    use realm_gateway::life::wire::{LReq, LResp};
    let r = realm("life-nodes", quick(CopyRules::default()), 1);
    let mut c = login(&r, "angler");
    let h = hero(&mut c, "Angler", 3);
    let ticket = match c.call(Req::World(WReq::BotTicket { hero: h, field: 0, ticks: 1_000_000 })).unwrap() {
        Resp::Ticket { ticket, .. } => ticket,
        r => panic!("{r:?}"),
    };
    assert!(wait_until(STALL_SECS, || r.gw.world_members().iter().any(|m| m.4.contains(&(h as u64)))), "she never entered the field");
    let cr = Credited { hero: h as u64, ticket, slot: 0, luck: 0 };
    let reward = |i: u32, seals: u8, level: u8| r.gw.on_reward(RewardBatch { host: 1, field_seed: 5, tick: 900 + i, index: i, kind: R_GATHER, source: 0, level, seals, boss: 0, vault: 0, heroes: vec![(cr, 1)] });
    for i in 0..8u32 {
        reward(i, NODE_FISH, 3);
    }
    // THE FOOL'S ROAD's ponds: DITCH CARP for a beginner (PILGRIM TROUT asks FISHING 10).
    let bag = Owner::bag(h);
    let carp = r.store.stack(bag, StackKind::material(MAT_FISH + 2)).unwrap();
    assert!((8..=16).contains(&carp), "{carp} carp from 8 casts");
    assert_eq!(r.store.stack(bag, StackKind::material(MAT_FISH + 3)).unwrap(), 0);
    let p = r.store.hero(h).unwrap().unwrap().progress;
    assert_eq!((p.life, p.gather), ([carp * FISH[2].xp as u64, 0, 0, 0], [0, 0, 0]), "each fish pays its XP in FISHING");
    let told = c.wait_push(Duration::from_secs(5), |p| match p {
        Resp::WorldPush(WResp::Skill { skill: 3, level }) => Some(*level),
        _ => None,
    });
    let told = told.unwrap();
    assert!(told.is_some_and(|l| l >= 2 && l <= gather_level(p.life[0])), "a FISHING level is told: {told:?}");
    for i in 0..3u32 {
        reward(20 + i, NODE_CAIRN, 7);
    }
    assert!(r.store.stack(bag, StackKind::material(MAT_ESSENCE)).unwrap() >= 6, "essence from three cairns");
    assert_eq!(r.store.hero(h).unwrap().unwrap().progress.life[1], 3 * (GATHER_XP_BASE + 7), "RUNECRAFT XP");
    // A vein: embers as ever, and the field's ore (DULL COPPER asks MINING 1).
    reward(40, 0, 5);
    assert!(r.store.stack(bag, StackKind::material(MAT_ORE)).unwrap() >= 1, "ore from the vein");
    assert!(r.store.stack(bag, StackKind::material(0)).unwrap() > 0, "and its embers");
    // Out in a field she makes nothing; her skills can still be read.
    match c.call(Req::Life(LReq::Cook { hero: h, fish: 2, count: 1 })).unwrap() {
        Resp::Err { code, .. } => assert_eq!(code, code::INVALID),
        r => panic!("{r:?}"),
    }
    assert!(matches!(c.call(Req::Life(LReq::Skills { hero: h })).unwrap(), Resp::Life(LResp::Skills { xp, .. }) if xp[3] == p.life[0] && xp[0] > 0));
    assert_eq!(r.store.stack(bag, StackKind::material(MAT_FISH + 2)).unwrap(), carp, "the refused cook took nothing");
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

/// A hero played by hand over the field's wire, as a client plays her: what the gravestone needs of one.
struct Walker {
    sock: UdpSocket,
    c: LockstepClient,
}

impl Walker {
    fn join(host: &str, port: u16, ticket: u64, key: realm_server::TicketKey) -> Walker {
        let sock = UdpSocket::bind("0.0.0.0:0").unwrap();
        sock.connect((host, port)).unwrap();
        sock.set_nonblocking(true).unwrap();
        let mut w = Walker { sock, c: LockstepClient::with_ticket(ticket, key, 1) };
        assert!(w.play(STALL_SECS, |_| 0, |me| me.is_some()), "she never joined the field: {:?}", w.c.stats);
        w
    }

    /// Rounds of play until `done` says so of her hero as she is now (None: she is not in the field), or `secs`
    /// pass (false). Each round takes what the host sent, steps her copy of the field and answers with `word`'s
    /// choice: two ticks of it and then the same without its direction, so she walks six px a round however many
    /// ticks the host runs between two rounds, and never past what she walks to.
    fn play(&mut self, secs: u64, mut word: impl FnMut(&realm_core::Player) -> u16, mut done: impl FnMut(Option<&realm_core::Player>) -> bool) -> bool {
        let end = Instant::now() + Duration::from_secs(secs);
        let mut buf = [0u8; 2048];
        let mut round = 0u32;
        while Instant::now() < end {
            if !self.c.welcomed() && round % 20 == 0 {
                let _ = self.sock.send(&self.c.hello());
            }
            round += 1;
            // Bounded, as the bots' read is: a host that sends faster than she reads must not keep her from answering.
            for _ in 0..64 {
                match self.sock.recv(&mut buf) {
                    Ok(n) => self.c.receive(&buf[..n]),
                    Err(_) => break,
                }
            }
            self.c.apply();
            let (over, w) = {
                let me = self.c.hero_player();
                (done(me), me.map_or(0, &mut word))
            };
            if over {
                return true;
            }
            if self.c.welcomed() {
                for step in [w, w, w & !IN_DIR] {
                    let _ = self.sock.send(&self.c.input_word(step));
                }
            }
            std::thread::sleep(Duration::from_millis(10));
        }
        false
    }

    fn at(&self) -> (i32, i32) {
        self.c.hero_player().map_or((0, 0), |p| (p.x, p.y))
    }
}

fn px_apart(a: (i32, i32), b: (i32, i32)) -> i64 {
    (((a.0 - b.0) as i64).pow(2) + ((a.1 - b.1) as i64).pow(2)).isqrt() / SUB as i64
}

#[test]
fn a_hero_who_flees_leaves_all_she_carries_at_a_gravestone_and_takes_it_back_by_walking_to_it() {
    // Rules 7, from the client's side of both wires. Fleeing a field is dying where she stood: her whole bag and
    // what she had not banked lie at a gravestone there for fifteen minutes, her bank is safe, and she is told. Back
    // in that field she walks to the stone and holds interact: everything is hers again.
    // Her field has no monsters: nothing can kill her on the way, however slowly a loaded box plays her. (What a
    // stone holds of a haul's coin and XP is tested in the core and in `world/grave.rs`.)
    let r = realm("grave", quick(CopyRules::default()), 0);
    let sim = SimOpts { field: 0, seed: 3, monsters: 0, threads: 1, bots: 0, rally_permille: 0, level: 0, vault: None };
    r.gw.add_host(HostOpts { sim, port: 0, ..HostOpts::default() }).unwrap();
    let mut c = login(&r, "mourner");
    let h = hero(&mut c, "Mourner", 1);
    let account = r.store.hero(h).unwrap().unwrap().account;
    level_up(&r, h, 12);
    let sys = |n: u128| Meta::system(0x6AE5 << 64 | n, 1);
    let spec = ItemSpec { base: 3, gear_slot: 1, item_level: 1, rarity: 1, lines: vec![(0, 2)], sockets: 0, plus: 0, bound: false };
    let carried = r.store.mint(sys(1), Dest::bag(h), spec.clone(), "drop").unwrap().0;
    let banked = r.store.mint(sys(2), Dest::bank(account, 0), spec, "drop").unwrap().0;
    r.store.stack_credit(sys(3), Owner::bag(h), StackKind::COIN, 75, true, "drop").unwrap();
    r.store.stack_credit(sys(4), Owner::bank(account), StackKind::COIN, 40, true, "drop").unwrap();
    let pit = Owner { kind: PlaceKind::Grave, id: h };
    let ids = |kind: PlaceKind, owner: i64| -> Vec<i64> { r.store.items_at(kind, owner).unwrap().iter().map(|i| i.id).collect() };
    // (No host in a ticket: the field is where the gateway is.)
    let ticket = |c: &mut GatewayClient| match c.call(Req::FieldTicket { hero: h, field: 0 }).unwrap() {
        Resp::Ticket { host, port, ticket, key, .. } => (if host.is_empty() { c.peer_ip.clone() } else { host }, port, ticket, key),
        other => panic!("{other:?}"),
    };
    let ended = |c: &mut GatewayClient| {
        let told = c.wait_push(Duration::from_secs(STALL_SECS), |p| match p {
            Resp::Outing { hero, coin, xp, left, .. } if *hero == h && *left != 255 => Some((*left, *coin, *xp)),
            _ => None,
        });
        told.unwrap().expect("her outing never ended")
    };

    // The first outing: north from the waystone she wakes at (`level_up` claimed it), well out of a stone's reach
    // of it, and FLEE (her client's BYE).
    let (host, port, t1, key) = ticket(&mut c);
    let mut w = Walker::join(&host, port, t1, key);
    let (way, north) = (w.c.field().unwrap().terrain().waystones[0], dir_toward(0, -1) as u16);
    let spawn = w.at();
    assert!(px_apart(spawn, way) < WAYSTONE_PX as i64, "she wakes at her waystone: {spawn:?}, {way:?}");
    // What she gathers on the way is in her bag at once, and is carried like the rest of it.
    // Three: no gathering bounty asks fewer than four, so none of today's (the board is the day's and the hero's)
    // is finished and paid into the outing (six did, on 14 Dec 2026).
    let cr = Credited { hero: h as u64, ticket: t1, slot: 0, luck: 0 };
    for i in 0..3u32 {
        r.gw.on_reward(RewardBatch { host: 1, field_seed: 5, tick: 900 + i, index: i, kind: realm_core::tables::R_GATHER, source: 0, level: 10, seals: 0, boss: 0, vault: 0, heroes: vec![(cr, 1)] });
    }
    let embers = r.store.stack(Owner::bag(h), StackKind::material(0)).unwrap();
    assert!(embers > 0, "embers paid into her bag");
    assert!(w.play(STALL_SECS, |_| north, |me| me.is_some_and(|p| px_apart((p.x, p.y), spawn) >= 200)), "she walks north from {spawn:?}: {:?}", w.at());
    // Standing still (the host may still run a step she sent that her client has not seen yet).
    // Still means unchanged over many snapshots in a row: one repeat can come while steps she sent are still queued
    // on the host (CI saw the stone 24 px past the spot one repeat had reported).
    let (mut last, mut same) = ((0, 0), 0);
    assert!(w.play(STALL_SECS, |_| 0, |me| me.is_some_and(|p| {
        same = if std::mem::replace(&mut last, (p.x, p.y)) == (p.x, p.y) { same + 1 } else { 0 };
        same >= 20
    })));
    let fled_at = w.at();
    let t_flee = realm_gateway::gateway::now_ms();
    let _ = w.sock.send(&w.c.bye());
    drop(w);
    assert_eq!(ended(&mut c), (2, 0, 0), "a flee banks nothing (left 2: she fled)");
    let st = r.store.grave(h).unwrap().expect("her stone stands in the store");
    assert!(st.field == 0 && px_apart((st.x, st.y), fled_at) <= 12, "where she fled from: {:?}, she stood at {fled_at:?}", (st.x, st.y));
    assert!(px_apart((st.x, st.y), spawn) > 2 * GRAVE_PX as i64, "out of reach of where she wakes");
    let life = GRAVE_TICKS as i64 * 50;
    assert!((t_flee + life - 5_000..=realm_gateway::gateway::now_ms() + life).contains(&st.expires), "fifteen minutes from the flee: {}", st.expires - t_flee);
    assert!(ids(PlaceKind::Bag, h).is_empty() && coin(&r, h) == 0, "her bag is empty");
    assert!(ids(PlaceKind::Grave, h).contains(&carried) && r.store.stack(pit, StackKind::COIN).unwrap() == 75, "it lies at the stone");
    assert_eq!((r.store.stack(pit, StackKind::material(0)).unwrap(), r.store.stack(Owner::bag(h), StackKind::material(0)).unwrap()), (embers, 0), "with what she gathered");
    assert!(ids(PlaceKind::Bank, account) == vec![banked] && r.store.stack(Owner::bank(account), StackKind::COIN).unwrap() == 40, "her bank is safe");
    let fell = c.wait_push(Duration::from_secs(5), |p| match p {
        Resp::WorldPush(WResp::Grave { why: GRAVE_FELL, field: 0, x, y, left, bag_coin: 75, .. }) => Some((*x, *y, *left)),
        _ => None,
    });
    let (x, y) = ((st.x / SUB) as u16, (st.y / SUB) as u16);
    assert!(matches!(fell.unwrap(), Some((fx, fy, 880..=900)) if (fx, fy) == (x, y)), "she is told where it stands and for how long");
    match c.call(Req::World(WReq::Grave { hero: h })).unwrap() {
        Resp::World(WResp::Grave { hero, why: GRAVE_ASKED, field: 0, x: gx, y: gy, left: 780..=900, coin, xp, bag_coin: 75, items, stacks }) => {
            assert_eq!((hero, gx, gy, coin, xp), (h, x, y, st.coin, st.xp));
            let others = r.store.stacks(pit).unwrap().iter().filter(|s| s.0 != StackKind::COIN && s.1 > 0).count();
            assert_eq!((items as usize, stacks as usize), (ids(PlaceKind::Grave, h).len(), others));
            assert!(items >= 1 && stacks >= 1, "her item and her embers");
        }
        other => panic!("{other:?}"),
    }
    // Her inventory shows what lies there, in the stone's own place (9), not in her bag (1).
    match c.call(Req::Inventory { hero: h }).unwrap() {
        Resp::Inventory(inv) => {
            assert!(inv.stacks.contains(&(PlaceKind::Grave as u8, 1, 75)) && !inv.stacks.iter().any(|s| s.0 == PlaceKind::Bag as u8 && s.2 > 0), "{:?}", inv.stacks);
        }
        other => panic!("{other:?}"),
    }

    // The second outing, in the same field: the stone goes with her ticket, where it stood, with the time it has.
    let (host, port, t2, key) = ticket(&mut c);
    let mut w = Walker::join(&host, port, t2, key);
    let g = w.c.hero_player().unwrap().grave;
    assert_eq!((g.field, g.x, g.y, g.coin as u64, g.xp as u64), (0, st.x, st.y, st.coin, st.xp));
    assert!(g.left <= GRAVE_TICKS && g.left > GRAVE_TICKS - 20 * 120, "{} ticks left", g.left);
    assert!(px_apart(w.at(), (g.x, g.y)) > 2 * GRAVE_PX as i64, "she wakes at her waystone, out of its reach: {:?}", w.at());
    // She walks to it and holds interact beside it for a second.
    let near = |p: &realm_core::Player| px_apart((p.x, p.y), (g.x, g.y)) <= GRAVE_PX as i64 / 2;
    let back = |p: &realm_core::Player| if near(p) { IN_INTERACT } else { dir_toward(g.x - p.x, g.y - p.y) as u16 };
    assert!(w.play(STALL_SECS, back, |me| me.is_some_and(|p| !p.grave.stands())), "she never took it back: at {:?}, stone at {:?}", w.at(), (g.x, g.y));
    let took = c.wait_push(Duration::from_secs(STALL_SECS), |p| match p {
        Resp::WorldPush(WResp::Grave { why: GRAVE_TAKEN, left: 0, coin, bag_coin: 75, .. }) => Some(*coin),
        _ => None,
    });
    assert_eq!(took.unwrap(), Some(st.coin), "she is told what she took back");
    assert!(ids(PlaceKind::Bag, h).contains(&carried) && coin(&r, h) == 75, "her bag is hers again");
    assert_eq!(r.store.stack(Owner::bag(h), StackKind::material(0)).unwrap(), embers);
    assert!(r.store.grave(h).unwrap().is_none() && ids(PlaceKind::Grave, h).is_empty() && r.store.stack(pit, StackKind::COIN).unwrap() == 0);
    // Home by her waystone (interact held there banks, held on it leaves): the coin the stone gave back to her haul
    // is banked with the rest.
    let home = |p: &realm_core::Player| if px_apart((p.x, p.y), way) <= WAYSTONE_PX as i64 / 2 { IN_INTERACT } else { dir_toward(way.0 - p.x, way.1 - p.y) as u16 };
    assert!(w.play(STALL_SECS, home, |me| me.is_none()), "she never left by her waystone: {:?} (it stands at {way:?})", w.at());
    let (left, banked_coin, _) = ended(&mut c);
    assert_eq!(left, 1, "she left by a waystone");
    assert!(banked_coin >= st.coin, "{banked_coin} banked, {} came from the stone", st.coin);
    assert_eq!(coin(&r, h), 75 + banked_coin);
    assert!(wait_until(STALL_SECS, || r.gw.ticket_count() == 0));
    let s = r.gw.world.stats();
    assert_eq!((s.graves_raised, s.graves_taken, s.graves_lost), (1, 1, 0), "{s:?}");
    assert!(r.store.verify().unwrap().ok(), "{:?}", r.store.verify().unwrap().problems);
}
