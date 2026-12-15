//! The debug menu's cheats (job D1): test builds only. Every cheat is a request the server checks; a server
//! that is not a test server (`--dev-login` and `--dev-grant`, `Gateway::cheats_on`) refuses every one of them,
//! whatever the client sends. The client's panel is `realm/client/ui/debug_panel.gd`.
//!
//! What the gateway does itself (stored heroes, out of a field): class levels, coin, gear, the dev
//! kit, gems, a PRISMATIC item, the life stations' goods and levels, WALK FAST (a multiplier of her walk of its own,
//! `Sheet::walk_pct`, apart from SWIFT and mounts) and MAX HERO (`max_hero`). The field cheats (heal, cannot die, spawn, teleport, the tide's clock, bots) are kinds 32 and up and go to
//! the field's host with the next tick's record, as a guild war does; until that change they are refused as not
//! built, so the wire and the panel do not change when they come.

pub mod gate;
pub mod max_hero;
pub mod wire;

use crate::gateway::{Gateway, Session};
use crate::proto::{code, Resp};
use realm_core::tables::{CLASS_LEVEL_MAX, FIELDS};
use realm_store::*;
use wire::*;

/// The most a single LEVELS, COIN or GEAR cheat gives, so one mistyped number cannot fill the store.
pub const LEVELS_MAX: u32 = CLASS_LEVEL_MAX as u32;
pub const COIN_MAX: u32 = 100_000_000;
pub const GEAR_MAX: u32 = 12;
/// Gear rarities 0 common .. 4 (RELIC, the top a roll gives; a PRISMATIC item has its own cheat).
pub const RARITY_MAX: u32 = 4;
/// The LIFE_KIT cheat's goods, (material, count): embers, two fish of the river and one of the first glades,
/// the first two ores, essence of the dead.
pub const LIFE_KIT_GOODS: [(u32, u64); 7] = {
    use realm_core::tables::{MAT_ESSENCE, MAT_FISH, MAT_ORE};
    [(0, 60), (MAT_FISH, 8), (MAT_FISH + 1, 3), (MAT_FISH + 2, 5), (MAT_ORE, 24), (MAT_ORE + 1, 8), (MAT_ESSENCE, 16)]
};
/// The most gems of each kind one GEMS cheat gives.
pub const GEMS_MAX: u32 = 9;
/// How many rolls the PRISMATIC cheat makes for the gear slot it was asked for before it takes what it has.
const PRISMATIC_TRIES: u32 = 400;

fn refused(msg: &str) -> Resp {
    Resp::Err { code: code::REFUSED, msg: msg.into() }
}

/// Serves one cheat for `account`'s `hero`.
pub fn cheat(gw: &Gateway, s: &Session, account: AccountId, q: &DReq) -> Result<Resp> {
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
        KIT => {
            gw.dev_kit(hero);
            done("the test kit is in the bag".into())
        }
        GEMS => {
            let quality = (arg >> 8).clamp(1, realm_core::tables::GEM_TIERS as u32);
            let n = (arg & 0xFF).clamp(1, GEMS_MAX) as u64;
            for gem in 0..realm_core::tables::GEM_KINDS as u32 {
                gw.server(Cmd::StackCredit { to: Owner::bag(hero), kind: StackKind::gem(gem, quality), count: n, minted: true, reason: "grant".into() })?;
            }
            done(format!("{n} of every gem of quality {quality} in the bag"))
        }
        PRISMATIC => {
            let level = h.progress.class_level.clamp(1, u8::MAX as u16) as u8;
            let field = ((level as usize) / 10).min(FIELDS.len() - 1) as u8;
            let mut rng = realm_loot::rng::Rng::new(hero as u64 ^ crate::gateway::now_ms() as u64 ^ 0xD3F_0006);
            // `arg` 1 to 6 asks for a gear slot (1 the weapon, 6 the charm); anything else takes what the roll gives.
            let want = (1..=6).contains(&arg).then(|| arg as u8 - 1);
            let mut spec = realm_loot::gear::make_item(&mut rng, field, level, realm_loot::tables::PRISMATIC);
            for _ in 0..PRISMATIC_TRIES {
                if want.is_none_or(|slot| slot == spec.gear_slot) {
                    break;
                }
                spec = realm_loot::gear::make_item(&mut rng, field, level, realm_loot::tables::PRISMATIC);
            }
            gw.server(Cmd::Mint { to: Dest::bag(hero), spec: spec.clone(), reason: "grant".into() })?;
            gw.prismatic_found(hero, &spec);
            done(format!("a PRISMATIC {} of level {level} in the bag", realm_loot::gear::base_name(spec.base)))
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
        WALK_FAST => {
            let on = arg != 0;
            gw.set_walk_fast(hero, on);
            if let Some((room, me, _)) = s.town.filter(|t| t.2 == hero) {
                gw.towns.set_walk(room, me, gw.walk_pct(hero));
            }
            done(if on { format!("{} walks four times as fast, here and in her next field", h.name) } else { format!("{} walks at her own pace again", h.name) })
        }
        MAX_HERO => done(max_hero::max_hero(gw, &h)?),
        FIELD_FIRST..=BOTS => Ok(refused("field cheats are not built yet")),
        _ => Ok(Resp::Err { code: code::BAD_REQUEST, msg: format!("no cheat {kind}") }),
    }
}
