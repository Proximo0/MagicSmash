//! The debug menu's cheats (job D1): test builds only. Every cheat is a request the server checks; a server
//! that is not a test server (`--dev-login` and `--dev-grant`, `Gateway::cheats_on`) refuses every one of them,
//! whatever the client sends. The client's panel is `realm/client/ui/debug_panel.gd`.
//!
//! What the gateway does itself (stored heroes, out of a field): class levels, coin, gear, every page, the dev
//! kit. The field cheats (heal, cannot die, spawn, teleport, the tide's clock, bots) are kinds 32 and up and go to
//! the field's host with the next tick's record, as a guild war does; until that change they are refused as not
//! built, so the wire and the panel do not change when they come.

pub mod gate;
pub mod wire;

use crate::gateway::Gateway;
use crate::proto::{code, Resp};
use realm_core::tables::{CLASS_LEVEL_MAX, FIELDS};
use realm_store::limits::{DECK_CARDS, NOVICE_CARDS};
use realm_store::*;
use wire::*;

/// The most a single LEVELS, COIN or GEAR cheat gives, so one mistyped number cannot fill the store.
pub const LEVELS_MAX: u32 = CLASS_LEVEL_MAX as u32;
pub const COIN_MAX: u32 = 100_000_000;
pub const GEAR_MAX: u32 = 12;
/// Gear rarities 0 common .. 4 (the loot crate's top).
pub const RARITY_MAX: u32 = 4;
/// The LIFE_KIT cheat's goods, (material, count): embers, two fish of the river and one of the first glades,
/// the first two ores, essence of the dead.
pub const LIFE_KIT_GOODS: [(u32, u64); 7] = {
    use realm_core::tables::{MAT_ESSENCE, MAT_FISH, MAT_ORE};
    [(0, 60), (MAT_FISH, 8), (MAT_FISH + 1, 3), (MAT_FISH + 2, 5), (MAT_ORE, 24), (MAT_ORE + 1, 8), (MAT_ESSENCE, 16)]
};

fn refused(msg: &str) -> Resp {
    Resp::Err { code: code::REFUSED, msg: msg.into() }
}

/// Serves one cheat for `account`'s `hero`.
pub fn cheat(gw: &Gateway, account: AccountId, q: &DReq) -> Result<Resp> {
    if !gw.cheats_on() {
        return Ok(refused("cheats are for test servers"));
    }
    let DReq::Cheat { hero, kind, arg } = *q;
    let h = gw.own_hero(account, hero)?;
    let done = |text: String| Ok(Resp::Debug(DResp::Done { kind, text }));
    match kind {
        LEVELS => {
            let n = arg.clamp(1, LEVELS_MAX);
            let mut p = h.progress.clone();
            let to = (p.class_level as u32 + n).min(CLASS_LEVEL_MAX as u32) as u16;
            let gained = to - p.class_level;
            p.class_level = to;
            p.class_xp = p.class_xp.max(crate::sheet::xp_to_reach(to));
            p.unspent += gained;
            gw.server(Cmd::HeroSave { hero, progress: p })?;
            done(format!("{} is class level {to}", h.name))
        }
        COIN => {
            let n = arg.clamp(1, COIN_MAX) as u64;
            gw.server(Cmd::StackCredit { to: Owner::bag(hero), kind: StackKind::COIN, count: n, minted: true, reason: "grant".into() })?;
            done(format!("{n} coin in the bag"))
        }
        GEAR => {
            let rarity = (arg >> 8).min(RARITY_MAX) as u8;
            let n = (arg & 0xFF).clamp(1, GEAR_MAX);
            let level = h.progress.class_level.clamp(1, u8::MAX as u16) as u8;
            let field = ((level as usize) / 10).min(FIELDS.len() - 1) as u8;
            let mut rng = realm_loot::rng::Rng::new(hero as u64 ^ crate::gateway::now_ms() as u64 ^ 0xD3F_0002);
            for _ in 0..n {
                let spec = realm_loot::gear::make_item(&mut rng, field, level, rarity);
                gw.server(Cmd::Mint { to: Dest::bag(hero), spec, reason: "grant".into() })?;
            }
            done(format!("{n} items of level {level} in the bag"))
        }
        PAGES => {
            // A page of every card, learned at once; a card she already owns leaves its page in the bag.
            let mut learned = 0;
            for c in NOVICE_CARDS..DECK_CARDS {
                gw.server(Cmd::StackCredit { to: Owner::bag(hero), kind: StackKind::page(c as u32), count: 1, minted: true, reason: "grant".into() })?;
                if gw.player_cmd(account, Cmd::LearnPage { hero, card: c }).is_ok() {
                    learned += 1;
                }
            }
            done(format!("{learned} pages learned"))
        }
        KIT => {
            gw.dev_kit(hero);
            done("the test kit is in the bag".into())
        }
        LIFE_KIT => {
            let gives = LIFE_KIT_GOODS.iter().map(|&(m, n)| (StackKind::material(m), n)).collect();
            gw.server(Cmd::Craft { hero, takes: vec![], gives, item: None, life: [0; 4], reason: "grant".into() })?;
            done("raw fish, ore, essence and embers are in the bag".into())
        }
        LIFE_LEVELS => {
            use realm_core::tables::{gather_level, gather_xp_to_reach, GATHER_LEVEL_MAX};
            let n = arg.clamp(1, GATHER_LEVEL_MAX as u32) as u8;
            let up = |xp: u64| gather_xp_to_reach(gather_level(xp).saturating_add(n).min(GATHER_LEVEL_MAX)).max(xp);
            // The four skills of the stations (the three gathering skills are the outing's to teach).
            let more = h.progress.life.map(|xp| up(xp) - xp);
            if more.iter().any(|&x| x > 0) {
                gw.server(Cmd::Craft { hero, takes: vec![], gives: vec![], item: None, life: more, reason: "grant".into() })?;
            }
            done(format!("her FISHING, RUNECRAFT, COOKING and SMITHING are {n} levels higher"))
        }
        FIELD_FIRST..=BOTS => Ok(refused("field cheats are not built yet")),
        _ => Ok(Resp::Err { code: code::BAD_REQUEST, msg: format!("no cheat {kind}") }),
    }
}
