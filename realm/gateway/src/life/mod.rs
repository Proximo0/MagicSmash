//! The life skills in town (rules 6, life skills, called HEARTHCRAFT in the game; `docs/realm/life.md`): fishing from the village jetty, cooking at the
//! hearth, smelting at the furnace, making gear at the anvil and binding runes at the binding stone. Every one is a
//! request the server checks (her hero, her skill's level against the row's gate, what her bag holds) and one
//! `Cmd::Craft` in the store: what she spends, what she makes and the XP, together or not at all. The tables are
//! the core's (`realm_core::tables::life`), the rolls the loot crate's (`realm_loot::life`).
//!
//! The field's half is the nodes (`gateway::gather_learn`): a fishing spot's catch pays its fish's XP, a cairn the
//! node's.

pub mod gate;
pub mod idle;
pub mod wire;

use crate::gateway::{now_ms, Gateway, Loc};
use crate::proto::{code, Resp};
use realm_core::tables::*;
use realm_loot::rng::{mix, Rng};
use realm_store::*;
use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Mutex;
use wire::*;

/// The most one request cooks, smelts or binds.
pub const MAKE_MAX: u16 = 500;
/// The clocks of her client and the server may differ by this much (ms): a strike this early still counts.
pub const CAST_SLACK_MS: i64 = 150;
/// A reel's report may come this much sooner (ms) than its steps take (her client's clock runs a little fast), and
/// this much later than they end (the way back over the wire).
pub const REEL_EARLY_MS: i64 = 400;
pub const REEL_LATE_MS: i64 = 8_000;

/// A line in the village river (rules 6, fishing): cast at `cast`, bitten at `bite`; struck, the fish on it, its
/// gate and the reel's seed and when it began. `misses`: bites in a row she let go (the client stops casting by
/// itself at `MISSES_STOP`).
#[derive(Clone, Copy, Debug)]
struct Line {
    bite: Millis,
    hooked: Option<(Millis, u8, u64, u64)>,
    misses: u8,
}

/// What the module keeps between requests (none of it is game state: a restart loses only lines in the water).
#[derive(Default)]
pub struct Life {
    lines: Mutex<HashMap<HeroId, Line>>,
    /// Counts the rolls, so two crafts of one hero in one millisecond roll apart.
    rolls: AtomicU64,
    /// The idle timeout's watch (`idle.rs`), and how many connections it has logged out.
    pub idle: idle::Idle,
    pub idle_outs: AtomicU64,
}

impl Life {
    fn rng(&self, secret: u64, hero: HeroId, now: Millis) -> Rng {
        Rng::new(mix(mix(secret, hero as u64), mix(now as u64, self.rolls.fetch_add(1, Ordering::Relaxed))))
    }
}

/// A hero's XP in a life skill (`LIFE_SKILLS` order): the three gathering skills are the store's `gather`, the
/// other four its `life`.
pub fn skill_xp(p: &Progress, skill: usize) -> u64 {
    match skill {
        0..=2 => p.gather[skill],
        3..=6 => p.life[skill - 3],
        _ => 0,
    }
}

/// Her level in a life skill (1 to 99).
pub fn skill_level(p: &Progress, skill: usize) -> u8 {
    gather_level(skill_xp(p, skill))
}

/// XP for the store's `Cmd::Craft` in one of the four later skills (`SK_FISHING` to `SK_SMITHING`).
pub fn life_xp(skill: usize, xp: u64) -> [u64; 4] {
    let mut l = [0u64; 4];
    l[skill - SK_FISHING] = xp;
    l
}

fn refused(msg: String) -> Result<Resp> {
    Ok(Resp::Err { code: code::INVALID, msg })
}

fn short(what: &str) -> Result<Resp> {
    Ok(Resp::Err { code: code::INSUFFICIENT, msg: format!("not enough {what}") })
}

fn bar(tier: u8) -> StackKind {
    StackKind::material(MAT_BAR + tier as u32)
}

const EMBERS: StackKind = StackKind(1000);
const ESSENCE: StackKind = StackKind(1000 + MAT_ESSENCE);

/// Serves one life request for `account`'s hero.
pub fn serve(gw: &Gateway, account: AccountId, q: &LReq) -> Result<Resp> {
    serve_at(gw, account, q, now_ms())
}

/// `serve` at the moment `now` (ms; tests step the jetty's clock).
pub fn serve_at(gw: &Gateway, account: AccountId, q: &LReq, now: Millis) -> Result<Resp> {
    if let LReq::Here = q {
        return Ok(Resp::Life(LResp::Idle { secs_left: (gw.cfg.idle_ms / 1_000) as u32 }));
    }
    let hero = q.hero();
    let h = gw.own_hero(account, hero)?;
    let p = &h.progress;
    if let LReq::Skills { .. } = q {
        let mut xp = [0u64; 7];
        for (s, x) in xp.iter_mut().enumerate() {
            *x = skill_xp(p, s);
        }
        return Ok(Resp::Life(LResp::Skills { hero, xp }));
    }
    // The stations are in the village: a hero out in a field makes nothing.
    if matches!(gw.locs.lock().unwrap().get(&hero), Some(Loc::Field { .. })) {
        return refused("she is out in a field".into());
    }
    let mut rng = gw.life.rng(gw.cfg.secret, hero, now);
    let bag = Owner::bag(hero);
    let have = |k: StackKind| gw.store.stack(bag, k);
    let craft = |takes: Vec<(StackKind, u64)>, gives: Vec<(StackKind, u64)>, item: Option<ItemSpec>, skill: usize, xp: u64, reason: &str| {
        gw.server(Cmd::Craft { hero, takes, gives, item, life: life_xp(skill, xp), reason: reason.into() })
    };
    match *q {
        LReq::Skills { .. } => unreachable!("answered above"),
        LReq::Here => unreachable!("answered above"),
        LReq::Cast { .. } | LReq::Hook { .. } | LReq::Reel { .. } => jetty(gw, hero, p, q, now, &mut rng),
        LReq::Cook { fish, count, .. } => {
            let Some(f) = FISH.get(fish as usize) else { return refused(format!("no fish {fish}")) };
            let level = skill_level(p, SK_COOKING);
            if level < f.gate {
                return refused(format!("{} asks COOKING {}", f.name, f.gate));
            }
            let raw = realm_loot::life::raw_fish(fish as usize);
            let n = (count.clamp(1, MAKE_MAX) as u64).min(have(raw)?);
            if n == 0 {
                return short(&format!("RAW {}", f.name));
            }
            let ok = realm_loot::life::cook(&mut rng, n, level, f.gate);
            let xp = f.xp as u64 * ok;
            let gives = if ok > 0 { vec![(StackKind::potion((FOOD_BASE + fish) as u32), ok)] } else { vec![] };
            craft(vec![(raw, n)], gives, None, SK_COOKING, xp, "cook")?;
            Ok(Resp::Life(LResp::Made { craft: K_COOK, row: fish, made: ok as u16, lost: (n - ok) as u16, xp: xp as u32, skill: SK_COOKING as u8, total: skill_xp(p, SK_COOKING) + xp }))
        }
        LReq::Smelt { tier, count, .. } => {
            if tier as usize >= METALS.len() {
                return refused(format!("no metal {tier}"));
            }
            let t = tier as usize;
            if skill_level(p, SK_SMITHING) < BAR_GATE[t] {
                return refused(format!("{} asks SMITHING {}", METALS[t], BAR_GATE[t]));
            }
            let ore = StackKind::material(MAT_ORE + tier as u32);
            let n = (count.clamp(1, MAKE_MAX) as u64).min(have(ore)? / SMELT_ORE).min(have(EMBERS)? / SMELT_EMBERS[t]);
            if n == 0 {
                return short(&format!("{} ORE or embers", METALS[t]));
            }
            let xp = SMELT_XP[t] as u64 * n;
            craft(vec![(ore, SMELT_ORE * n), (EMBERS, SMELT_EMBERS[t] * n)], vec![(bar(tier), n)], None, SK_SMITHING, xp, "smelt")?;
            Ok(Resp::Life(LResp::Made { craft: K_SMELT, row: tier, made: n as u16, lost: 0, xp: xp as u32, skill: SK_SMITHING as u8, total: skill_xp(p, SK_SMITHING) + xp }))
        }
        LReq::Bind { rune, count, .. } => {
            let Some(b) = BOUND.get(rune as usize) else { return refused(format!("no rune {rune}")) };
            if skill_level(p, SK_RUNECRAFT) < b.gate {
                return refused(format!("{} asks RUNECRAFT {}", b.name, b.gate));
            }
            let n = (count.clamp(1, MAKE_MAX) as u64).min(have(ESSENCE)? / b.essence as u64).min(have(EMBERS)? / b.embers as u64);
            if n == 0 {
                return short("essence or embers");
            }
            let xp = b.xp as u64 * n;
            craft(vec![(ESSENCE, b.essence as u64 * n), (EMBERS, b.embers as u64 * n)], vec![(StackKind::potion((BOUND_BASE + rune) as u32), n)], None, SK_RUNECRAFT, xp, "bind")?;
            Ok(Resp::Life(LResp::Made { craft: K_BIND, row: rune, made: n as u16, lost: 0, xp: xp as u32, skill: SK_RUNECRAFT as u8, total: skill_xp(p, SK_RUNECRAFT) + xp }))
        }
        LReq::Forge { tier, slot, .. } => {
            if tier as usize >= METALS.len() || slot as usize >= FORGE_BARS.len() {
                return refused(format!("no piece {tier} {slot}"));
            }
            let (level, gate) = (skill_level(p, SK_SMITHING), forge_gate(tier, slot));
            if level < gate {
                return refused(format!("that piece asks SMITHING {gate}"));
            }
            let class_level = p.class_level.clamp(1, CLASS_LEVEL_MAX as u16) as u8;
            let (bars, coin) = (FORGE_BARS[slot as usize], forge_coin(forge_level(tier, class_level)));
            if have(bar(tier))? < bars {
                return short(&format!("{} BARS", METALS[tier as usize]));
            }
            if have(StackKind::COIN)? < coin {
                return short("coin");
            }
            // The weapon of her class, the cut of her race (the merchant's own rule for what he sells her).
            let variant = if slot == 0 { h.class % 6 } else { h.race % 3 };
            let spec = realm_loot::life::forge(&mut rng, tier, slot, variant, class_level, level - gate);
            let xp = FORGE_XP[tier as usize] as u64 * bars;
            let (base, item_level, rarity) = (spec.base, spec.item_level, spec.rarity);
            let made = match craft(vec![(bar(tier), bars), (StackKind::COIN, coin)], vec![], Some(spec), SK_SMITHING, xp, "forge")? {
                Reply::Items(v) => v,
                _ => Vec::new(),
            };
            let Some(&(item, place)) = made.first() else { return Ok(Resp::Err { code: code::INTERNAL, msg: "internal error".into() }) };
            Ok(Resp::Life(LResp::Forged { item, base, level: item_level, rarity, mailed: place.kind == PlaceKind::Mail, coin, xp: xp as u32, total: skill_xp(p, SK_SMITHING) + xp }))
        }
    }
}

/// THE JETTY (rules 6, fishing; Curtis, 15 Dec 2026): a cast is answered with the moment the fish will bite; a
/// strike within `HOOK_MS` of it (and `HOOK_SLACK_MS` for the wire) hooks a fish rolled by her FISHING level and
/// answers the reel's seed; the reel's report (the button each step) is replayed here (`reel_replay`) and only a
/// landed fish is paid, with its XP. A strike too soon or too late, a reel lost or a report that does not add up
/// lands nothing and counts a miss.
fn jetty(gw: &Gateway, hero: HeroId, p: &Progress, q: &LReq, now: Millis, rng: &mut Rng) -> Result<Resp> {
    use realm_core::reel::*;
    let total = skill_xp(p, SK_FISHING);
    let level = skill_level(p, SK_FISHING);
    let mut lines = gw.life.lines.lock().unwrap();
    let old = lines.get(&hero).copied();
    let missed = |lines: &mut HashMap<HeroId, Line>, why: u8| {
        let misses = old.map_or(0, |l| l.misses).saturating_add(1);
        lines.insert(hero, Line { bite: Millis::MAX, hooked: None, misses });
        Ok(Resp::Life(LResp::Missed { why, misses }))
    };
    match *q {
        LReq::Cast { .. } => {
            // A line left in the water past its bite was a miss.
            let mut misses = old.map_or(0, |l| l.misses);
            if old.is_some_and(|l| l.bite != Millis::MAX && l.hooked.is_none() && now > l.bite + (HOOK_MS + HOOK_SLACK_MS) as i64) {
                misses = misses.saturating_add(1);
            }
            let wait = bite_ms(rng.next());
            lines.insert(hero, Line { bite: now + wait as i64, hooked: None, misses });
            Ok(Resp::Life(LResp::Line { bite_ms: wait, hook_ms: HOOK_MS, misses }))
        }
        LReq::Hook { .. } => {
            let Some(l) = old.filter(|l| l.bite != Millis::MAX && l.hooked.is_none()) else { return refused("her line is not in the water".into()) };
            if now < l.bite - CAST_SLACK_MS {
                return missed(&mut lines, MISS_EARLY);
            }
            if now > l.bite + (HOOK_MS + HOOK_SLACK_MS) as i64 {
                return missed(&mut lines, MISS_LATE);
            }
            let Some((fish, n)) = realm_loot::life::catch(rng, WATER_RIVER, level) else { return missed(&mut lines, MISS_LOST) };
            let seed = rng.next();
            lines.insert(hero, Line { hooked: Some((now, fish as u8, n, seed)), ..l });
            Ok(Resp::Life(LResp::Hooked { fish: fish as u8, seed, level, gate: FISH[fish].gate }))
        }
        LReq::Reel { steps, bits, .. } => {
            let Some((at, fish, n, seed)) = old.and_then(|l| l.hooked) else { return refused("no fish is on her line".into()) };
            let took = steps as i64 * REEL_STEP_MS as i64;
            let fair = (took - REEL_EARLY_MS..=took + REEL_LATE_MS).contains(&(now - at));
            if !fair || !reel_replay(seed, level, FISH[fish as usize].gate, &bits, steps) {
                return missed(&mut lines, MISS_LOST);
            }
            lines.insert(hero, Line { bite: Millis::MAX, hooked: None, misses: 0 });
            drop(lines);
            let xp = FISH[fish as usize].xp as u64 * n;
            gw.server(Cmd::Craft { hero, takes: vec![], gives: vec![(realm_loot::life::raw_fish(fish as usize), n)], item: None, life: life_xp(SK_FISHING, xp), reason: "fish".into() })?;
            Ok(Resp::Life(LResp::Caught { fish, count: n as u16, xp: xp as u32, total: total + xp }))
        }
        _ => unreachable!("the jetty's requests only"),
    }
}
