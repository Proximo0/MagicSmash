//! The life skills in town (rules 6, life skills): the river's fish a cast at a time, cooking, smelting, binding and the
//! anvil, each through the gateway's own checks and one store command; the merchant's prices for what they make;
//! the wire once through a real socket. The field's half (a fishing spot's and a cairn's XP) is in `world.rs`.

use realm_core::tables::*;
use realm_gateway::client::GatewayClient;
use realm_gateway::economy::prices::*;
use realm_gateway::economy::wire::*;
use realm_gateway::gateway::{Config, Gateway};
use realm_gateway::life::wire::*;
use realm_gateway::life::{serve, serve_at, MAKE_MAX};
use realm_core::reel::*;
use realm_gateway::proto::*;
use realm_store::*;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;

static N: AtomicU64 = AtomicU64::new(1);

struct W {
    gw: Arc<Gateway>,
    store: Arc<SqliteStore>,
    db: std::path::PathBuf,
}

impl Drop for W {
    fn drop(&mut self) {
        self.gw.shutdown();
        let _ = std::fs::remove_file(&self.db);
    }
}

fn world(name: &str) -> W {
    let db = std::env::temp_dir().join(format!("realm-life-{}-{name}.db", std::process::id()));
    let _ = std::fs::remove_file(&db);
    let store = Arc::new(SqliteStore::open(&db).unwrap());
    let gw = Gateway::start(store.clone(), Config { dev_login: true, secret: 77, ..Config::default() });
    W { gw, store, db }
}

fn sys() -> Meta {
    Meta::system(0x11FE << 100 | N.fetch_add(1, Ordering::SeqCst) as u128, 1)
}

impl W {
    /// An account and its hero (a KNIGHT, race 1) at `level`.
    fn hero(&self, name: &str, level: u16) -> (i64, i64) {
        let a = self.store.account_by_dev_name(sys(), name).unwrap();
        let h = self.store.hero_create(sys(), a, name, 1, 1, 0, false).unwrap();
        if level > 1 {
            self.store.apply_outing(sys(), h, OutingDelta { levels: level - 1, ..Default::default() }).unwrap();
        }
        (a, h)
    }
    fn give(&self, hero: i64, kind: StackKind, n: u64) {
        self.store.stack_credit(sys(), Owner::bag(hero), kind, n, true, "grant").unwrap();
    }
    fn has(&self, hero: i64, kind: StackKind) -> u64 {
        self.store.stack(Owner::bag(hero), kind).unwrap()
    }
    /// XP straight into one of FISHING, RUNECRAFT, COOKING, SMITHING.
    fn teach(&self, hero: i64, skill: usize, xp: u64) {
        self.store.craft(sys(), hero, vec![], vec![], None, realm_gateway::life::life_xp(skill, xp), "grant").unwrap();
    }
    fn life(&self, hero: i64) -> [u64; 4] {
        self.store.hero(hero).unwrap().unwrap().progress.life
    }
    fn ask(&self, account: i64, q: LReq) -> LResp {
        match serve(&self.gw, account, &q).unwrap() {
            Resp::Life(r) => r,
            r => panic!("{q:?}: {r:?}"),
        }
    }
    fn code(&self, account: i64, q: LReq) -> u16 {
        match serve(&self.gw, account, &q) {
            Ok(Resp::Err { code, .. }) => code,
            Err(e) => match realm_gateway::gateway::err(e) {
                Resp::Err { code, .. } => code,
                r => panic!("{r:?}"),
            },
            r => panic!("{q:?}: expected an error, got {r:?}"),
        }
    }
}

fn mat(m: u32) -> StackKind {
    StackKind::material(m)
}

impl W {
    fn at(&self, account: i64, q: LReq, now: i64) -> LResp {
        match serve_at(&self.gw, account, &q, now).unwrap() {
            Resp::Life(r) => r,
            r => panic!("{q:?}: {r:?}"),
        }
    }
}

/// A reel played by a steady hand (`reel_hand`): its steps and the button bits.
fn reel_played(seed: u64, level: u8, gate: u8) -> (u16, [u8; REEL_BYTES]) {
    let mut r = Reel::new(seed, level, gate);
    let mut bits = [0u8; REEL_BYTES];
    let mut s = 0;
    while r.end == REEL_GOING {
        let held = reel_hand(&r);
        if held {
            bits[s / 8] |= 1 << (s % 8);
        }
        r.step(held);
        s += 1;
    }
    assert_eq!(r.end, REEL_LANDED);
    (r.steps, bits)
}

#[test]
fn the_river_pays_only_a_bite_struck_in_time_and_a_reel_played_out() {
    let w = world("river");
    let (a, h) = w.hero("Fisher", 1);
    let (_, other) = w.hero("Other", 1);
    assert_eq!(w.code(a, LReq::Cast { hero: other }), code::NOT_YOURS);
    assert_eq!(w.code(a, LReq::Hook { hero: h }), code::INVALID, "no line in the water");
    let t0 = 1_000_000i64;
    // The cast says when the fish will bite: a few seconds, never at once.
    let LResp::Line { bite_ms, hook_ms, misses: 0 } = w.at(a, LReq::Cast { hero: h }, t0) else { panic!() };
    assert!((BITE_MIN_MS..BITE_MIN_MS + BITE_SPAN_MS).contains(&bite_ms) && hook_ms == HOOK_MS);
    // Struck too soon: scared off, a miss, nothing paid.
    assert_eq!(w.at(a, LReq::Hook { hero: h }, t0 + bite_ms as i64 - 500), LResp::Missed { why: MISS_EARLY, misses: 1 });
    // Left alone past the window: a miss (counted at the next cast, or by a late strike).
    let t1 = t0 + 20_000;
    let LResp::Line { bite_ms, misses: 1, .. } = w.at(a, LReq::Cast { hero: h }, t1) else { panic!() };
    let late = t1 + bite_ms as i64 + (HOOK_MS + HOOK_SLACK_MS) as i64 + 1;
    assert_eq!(w.at(a, LReq::Hook { hero: h }, late), LResp::Missed { why: MISS_LATE, misses: 2 });
    let t2 = t1 + 40_000;
    let LResp::Line { bite_ms, .. } = w.at(a, LReq::Cast { hero: h }, t2) else { panic!() };
    let LResp::Line { misses, .. } = w.at(a, LReq::Cast { hero: h }, t2 + 30_000) else { panic!() };
    assert_eq!(misses, 3, "a line let lie past its bite is a miss");
    assert!(misses >= realm_core::reel::MISSES_STOP);
    let _ = bite_ms;
    assert_eq!((w.life(h), w.has(h, mat(MAT_FISH))), ([0; 4], 0));
    // Struck in time: a MUD LOACH (all a beginner's line brings up) is on, with the reel's seed.
    // (the line cast at t2 + 30 s lay past its bite too: the next cast counts it.)
    let t3 = t2 + 60_000;
    let LResp::Line { bite_ms, .. } = w.at(a, LReq::Cast { hero: h }, t3) else { panic!() };
    let hook = t3 + bite_ms as i64 + 300;
    let LResp::Hooked { fish: 0, seed, level: 1, gate } = w.at(a, LReq::Hook { hero: h }, hook) else { panic!() };
    assert_eq!(gate, FISH[0].gate);
    let (steps, bits) = reel_played(seed, 1, gate);
    let took = steps as i64 * REEL_STEP_MS as i64;
    // A report sooner than the reel can be played is not believed; nor one that does not land.
    assert_eq!(w.at(a, LReq::Reel { hero: h, steps, bits }, hook + took / 2), LResp::Missed { why: MISS_LOST, misses: 5 });
    assert_eq!(w.code(a, LReq::Reel { hero: h, steps, bits }), code::INVALID, "the fish is gone with the miss");
    let t4 = hook + 60_000;
    let LResp::Line { bite_ms, .. } = w.at(a, LReq::Cast { hero: h }, t4) else { panic!() };
    let hook = t4 + bite_ms as i64 + 100;
    let LResp::Hooked { fish: 0, seed, gate, .. } = w.at(a, LReq::Hook { hero: h }, hook) else { panic!() };
    let (steps, bits) = reel_played(seed, 1, gate);
    let mut wrong = bits;
    wrong.iter_mut().for_each(|b| *b = !*b);
    let took = steps as i64 * REEL_STEP_MS as i64;
    assert_eq!(w.at(a, LReq::Reel { hero: h, steps, bits: wrong }, hook + took + 200), LResp::Missed { why: MISS_LOST, misses: 6 });
    // At last a fish played out right: paid, with its XP, and the misses start again.
    let t5 = hook + 60_000;
    let LResp::Line { bite_ms, .. } = w.at(a, LReq::Cast { hero: h }, t5) else { panic!() };
    let hook = t5 + bite_ms as i64 + HOOK_MS as i64;
    let LResp::Hooked { fish: 0, seed, gate, .. } = w.at(a, LReq::Hook { hero: h }, hook) else { panic!() };
    let (steps, bits) = reel_played(seed, 1, gate);
    let took = steps as i64 * REEL_STEP_MS as i64;
    let (count, xp) = match w.at(a, LReq::Reel { hero: h, steps, bits }, hook + took + 250) {
        LResp::Caught { fish: 0, count, xp, total } => {
            assert!(count == 1 || count == 2);
            assert_eq!((xp, total), (FISH[0].xp as u32 * count as u32, xp as u64));
            (count as u64, xp as u64)
        }
        r => panic!("{r:?}"),
    };
    assert_eq!((w.has(h, mat(MAT_FISH)), w.life(h)), (count, [xp, 0, 0, 0]));
    assert_eq!(w.code(a, LReq::Reel { hero: h, steps, bits }), code::INVALID, "a report is paid once");
    assert!(matches!(w.at(a, LReq::Cast { hero: h }, hook + 30_000), LResp::Line { misses: 0, .. }));
    assert_eq!(w.ask(a, LReq::Skills { hero: h }), LResp::Skills { hero: h, xp: [0, 0, 0, xp, 0, 0, 0] });
}

#[test]
fn cooking_smelting_and_binding_ask_their_level_take_their_goods_and_teach() {
    let w = world("make");
    let (a, h) = w.hero("Maker", 1);
    // Cooking: a level, raw fish in, cooked fish (a belt good) and XP out; some burn at the gate.
    w.give(h, mat(MAT_FISH), 40);
    w.give(h, mat(MAT_FISH + 1), 5);
    assert_eq!(w.code(a, LReq::Cook { hero: h, fish: 1, count: 5 }), code::INVALID, "RIVER PERCH asks COOKING 5");
    assert_eq!(w.code(a, LReq::Cook { hero: h, fish: 99, count: 1 }), code::INVALID);
    assert_eq!(w.code(a, LReq::Cook { hero: h, fish: 2, count: 1 }), code::INSUFFICIENT, "no DITCH CARP in her bag");
    let cooked = StackKind::potion(FOOD_BASE as u32);
    let (made, lost) = match w.ask(a, LReq::Cook { hero: h, fish: 0, count: 30 }) {
        LResp::Made { craft: K_COOK, row: 0, made, lost, xp, skill: 5, total } => {
            assert_eq!((made + lost, xp, total), (30, FISH[0].xp as u32 * made as u32, xp as u64));
            (made as u64, lost as u64)
        }
        r => panic!("{r:?}"),
    };
    assert!(made >= 8 && lost >= 4, "{made} cooked and {lost} burnt of 30 at the gate");
    assert_eq!((w.has(h, mat(MAT_FISH)), w.has(h, cooked), w.life(h)[2]), (10, made, FISH[0].xp as u64 * made));
    // Asking for more than she holds cooks what she holds.
    assert!(matches!(w.ask(a, LReq::Cook { hero: h, fish: 0, count: MAKE_MAX }), LResp::Made { made, lost, .. } if made + lost == 10));
    assert_eq!(w.has(h, mat(MAT_FISH)), 0);
    // A cooked fish rides her belt into a field like a potion.
    let mut p = w.store.hero(h).unwrap().unwrap().progress;
    p.belt = [cooked.0, 0, 0];
    w.store.hero_save(sys(), h, p).unwrap();
    let sheet = realm_gateway::sheet::sheet_of(&*w.store, &w.store.hero(h).unwrap().unwrap()).unwrap();
    assert_eq!(sheet.belt[0], (FOOD_BASE, FOOD_CARRIED.min(w.has(h, cooked) as u8)));
    assert_eq!(sheet.gather, [1, 1, 1, 1, 1]);

    // Smelting: two ore and the tier's embers a bar, as many as both allow.
    w.give(h, mat(MAT_ORE), 11);
    w.give(h, mat(MAT_ORE + 1), 4);
    w.give(h, mat(0), 3);
    assert_eq!(w.code(a, LReq::Smelt { hero: h, tier: 1, count: 1 }), code::INVALID, "HANGMAN'S TIN asks SMITHING 10");
    assert_eq!(w.code(a, LReq::Smelt { hero: h, tier: 6, count: 1 }), code::INVALID);
    assert_eq!(w.ask(a, LReq::Smelt { hero: h, tier: 0, count: 5 }), LResp::Made { craft: K_SMELT, row: 0, made: 3, lost: 0, xp: 3 * SMELT_XP[0] as u32, skill: 6, total: 3 * SMELT_XP[0] as u64 });
    assert_eq!((w.has(h, mat(MAT_ORE)), w.has(h, mat(0)), w.has(h, mat(MAT_BAR))), (5, 0, 3));
    assert_eq!(w.code(a, LReq::Smelt { hero: h, tier: 0, count: 1 }), code::INSUFFICIENT, "no embers left");

    // Binding: essence and embers a rune, a belt good too.
    w.give(h, mat(MAT_ESSENCE), 9);
    w.give(h, mat(0), 10);
    assert_eq!(w.code(a, LReq::Bind { hero: h, rune: 1, count: 1 }), code::INVALID, "RUNE OF STONE asks RUNECRAFT 20");
    assert_eq!(w.ask(a, LReq::Bind { hero: h, rune: 0, count: 5 }), LResp::Made { craft: K_BIND, row: 0, made: 2, lost: 0, xp: 2 * BOUND[0].xp as u32, skill: 4, total: 2 * BOUND[0].xp as u64 });
    let rune = StackKind::potion(BOUND_BASE as u32);
    assert_eq!((w.has(h, rune), w.has(h, mat(MAT_ESSENCE)), w.has(h, mat(0))), (2, 1, 6));
    w.teach(h, SK_RUNECRAFT, gather_xp_to_reach(20));
    assert_eq!(w.code(a, LReq::Bind { hero: h, rune: 1, count: 1 }), code::INSUFFICIENT, "at her level now, but one essence binds nothing");
    assert_eq!(realm_gateway::gateway::belt_potion(rune.0), BOUND_BASE);
    let r = w.store.verify().unwrap();
    assert!(r.ok(), "{:?}", r.problems);
}

#[test]
fn the_anvil_makes_a_piece_of_her_level_for_bars_and_coin() {
    let w = world("forge");
    let (a, h) = w.hero("Smith", 14);
    w.give(h, mat(MAT_BAR), 9);
    assert_eq!(w.code(a, LReq::Forge { hero: h, tier: 0, slot: 0 }), code::INSUFFICIENT, "no coin");
    w.give(h, StackKind::COIN, 1_000);
    assert_eq!(w.code(a, LReq::Forge { hero: h, tier: 0, slot: 2 }), code::INVALID, "a body piece asks SMITHING 9");
    assert_eq!(w.code(a, LReq::Forge { hero: h, tier: 1, slot: 0 }), code::INVALID, "the next metal asks SMITHING 10");
    assert_eq!(w.code(a, LReq::Forge { hero: h, tier: 0, slot: 6 }), code::INVALID);
    // A level 14 hero's DULL COPPER piece is the tier's top level, 10.
    let cost = forge_coin(10);
    let item = match w.ask(a, LReq::Forge { hero: h, tier: 0, slot: 0 }) {
        LResp::Forged { item, base, level: 10, rarity, mailed: false, coin, xp, total } => {
            assert_eq!((base, coin, xp as u64, total), (1, cost, FORGE_XP[0] as u64 * FORGE_BARS[0], xp as u64), "her class's weapon (a KNIGHT's CLEAVER) of the first tier");
            assert!(rarity == 1 || rarity == 2, "UNCOMMON or RARE at the gate, not {rarity}");
            item
        }
        r => panic!("{r:?}"),
    };
    let it = w.store.item(item).unwrap().unwrap();
    assert_eq!((it.place.kind, it.spec.gear_slot, it.spec.item_level, it.origin_hero), (PlaceKind::Bag, 0, 10, Some(h)));
    assert_eq!((w.has(h, mat(MAT_BAR)), w.has(h, StackKind::COIN), w.life(h)[3]), (5, 1_000 - cost, 100));
    // 100 XP is SMITHING 2: a head piece asks 3.
    assert_eq!(w.code(a, LReq::Forge { hero: h, tier: 0, slot: 1 }), code::INVALID);
    assert!(matches!(w.ask(a, LReq::Forge { hero: h, tier: 0, slot: 0 }), LResp::Forged { .. }));
    w.teach(h, SK_SMITHING, gather_xp_to_reach(3) - w.life(h)[3]);
    assert_eq!(gather_level(w.life(h)[3]), 3);
    assert_eq!(w.code(a, LReq::Forge { hero: h, tier: 0, slot: 1 }), code::INSUFFICIENT, "one bar left, a head piece takes two");
    let r = w.store.verify().unwrap();
    assert!(r.ok(), "{:?}", r.problems);
}

#[test]
fn making_gear_is_never_coin_from_nothing_and_the_merchant_buys_what_the_skills_make() {
    // The anvil's coin against what a merchant pays for the piece, at the best SMITHING there is.
    let (rare, epic) = forge_chances(98);
    for level in 1..=60u8 {
        let pays = |rarity: u8| npc_pays(&ItemSpec { base: 0, gear_slot: 0, item_level: level as u16, rarity, lines: vec![], sockets: 0, plus: 0, bound: false });
        let back = (100 - rare - epic) as u64 * pays(1) + rare as u64 * pays(2) + epic as u64 * pays(3);
        assert!(back <= forge_coin(level) * 100, "level {level}: {back} hundredths back for {} coin", forge_coin(level));
    }
    // What he pays for a fish raw and cooked, an ore, a bar, an essence; a bound rune he does not buy.
    assert_eq!((life_sell_of(1000 + MAT_FISH), life_sell_of(100 + FOOD_BASE as u32)), (Some(1), Some(COOKED_SELL_MUL)));
    assert_eq!((life_sell_of(1000 + MAT_ORE + 5), life_sell_of(1000 + MAT_BAR + 5), life_sell_of(1000 + MAT_ESSENCE)), (Some(ORE_SELL[5]), Some(BAR_SELL[5]), Some(ESSENCE_SELL)));
    assert_eq!((life_sell_of(100 + BOUND_BASE as u32), life_sell_of(100), life_sell_of(1000), life_sell_of(1001)), (None, None, None, None));
    assert!(stack_ref(1000 + MAT_FISH + 13).unwrap() > stack_ref(1000 + MAT_FISH).unwrap());
    assert!(stack_ref(100 + BOUND_BASE as u32 + 3).unwrap() > stack_ref(100 + BOUND_BASE as u32).unwrap(), "the market lists bound runes");
    assert_eq!(stack_ref(100).unwrap(), potion_price(0, 60), "the six potions' prices are as they were");

    let w = world("sell");
    let (a, h) = w.hero("Seller", 1);
    w.give(h, mat(MAT_FISH + 5), 7);
    w.give(h, StackKind::potion(BOUND_BASE as u32), 1);
    let now = realm_gateway::gateway::now_ms();
    let sold = w.gw.economy.handle(a, EReq::MerchantSell { hero: h, what: Thing::Stack(1000 + MAT_FISH + 5, 7) }, now);
    let each = 1 + FISH[5].gate as u64 / FISH_SELL_DIV;
    assert_eq!(sold, Resp::Econ(EResp::Coin(7 * each)));
    assert_eq!((w.has(h, mat(MAT_FISH + 5)), w.has(h, StackKind::COIN)), (0, 7 * each));
    assert!(matches!(w.gw.economy.handle(a, EReq::MerchantSell { hero: h, what: Thing::Stack(100 + BOUND_BASE as u32, 1) }, now), Resp::Err { .. }));
}

#[test]
fn the_life_wire_goes_through_a_real_socket() {
    let w = world("wire");
    let (server_tls, tls) = realm_gateway::tls::loopback_pair().unwrap();
    let l = realm_gateway::conn::listen_tls(w.gw.clone(), "127.0.0.1:0", Some(server_tls)).unwrap();
    let mut c = GatewayClient::connect_with(&l.addr.to_string(), Some(&tls)).unwrap();
    assert!(matches!(c.login("angler").unwrap(), Resp::Login { .. }));
    let h = match c.call(Req::CreateHero { name: "Angler".into(), race: 1, class: 3, look: 4, self_found: false }).unwrap() {
        Resp::HeroCreated(id) => id,
        r => panic!("{r:?}"),
    };
    assert_eq!(c.call(Req::Life(LReq::Skills { hero: h })).unwrap(), Resp::Life(LResp::Skills { hero: h, xp: [0; 7] }));
    assert!(matches!(c.call(Req::Life(LReq::Cast { hero: h })).unwrap(), Resp::Life(LResp::Line { misses: 0, .. })));
    w.give(h, mat(MAT_FISH), 3);
    assert!(matches!(c.call(Req::Life(LReq::Cook { hero: h, fish: 0, count: 3 })).unwrap(), Resp::Life(LResp::Made { craft: K_COOK, row: 0, .. })));
    assert!(matches!(c.call(Req::Life(LReq::Forge { hero: h, tier: 0, slot: 0 })).unwrap(), Resp::Err { code: code::INSUFFICIENT, .. }));
}
