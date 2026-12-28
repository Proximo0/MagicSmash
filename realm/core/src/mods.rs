//! The numbers derived from a hero's state at the start of every tick: damage, speed, damage taken, the auras
//! round her and what the gems in her gear add (not state: rebuilt every tick from state).

use crate::hero::Hero;
use crate::tables::*;
use crate::util::{d2, grid_box};
use crate::{Field, PCELL_SHIFT, PCELLS_W, SUB};

/// Numbers derived from a hero's state at the start of a tick (not state: rebuilt every tick).
#[derive(Clone, Copy, Debug, Default)]
pub struct Mods {
    /// Damage multiplier, parts per `POWER_ONE` (POWER x class level x effects).
    pub power: u64,
    pub as_pct: i32,
    pub move_pct: i32,
    /// Damage taken, parts per `POWER_ONE`.
    pub taken: u64,
    pub unhurt: bool,
    pub nofall: bool,
    /// Attack and zone size, percent (100 + AREA).
    pub size_pct: u32,
    pub reach_pct: u32,
    /// Skill cooldowns this percent shorter (the class's passive and COOLDOWN).
    pub cdr_pct: u32,
    pub coin_pct: u32,
    /// Class XP of a kill, percent (XP GAIN, SCHOLAR'S INK, a shrine's blessing).
    pub xp_pct: u32,
    pub luck: i32,
    /// More damage to ELITES, CHAMPIONS and bosses, percent (ELITE DAMAGE and the job's).
    pub elite_pct: u32,
    /// CRIT CHANCE, percent.
    pub crit_chance: u32,
    /// THORNS, percent of a contact blow.
    pub reflect_pct: u32,
    /// LIFE STEAL, tenths of a percent of the damage dealt.
    pub leech_tenths: u32,
    pub raise_pct: u32,
    /// Health regained, tenths of a percent of her health a second: every hero's own and her HEALTH REGEN.
    pub regen_tenths: u32,
}

/// Damage and taken multipliers are in parts per this.
pub const POWER_ONE: u64 = 100_000_000;
/// The lowest attack speed a hero can have (percent of base).
pub const MIN_SPEED_PCT: i32 = 10;
/// Skill cooldowns are never cut by more than this.
pub const MAX_CDR_PCT: u32 = 60;

/// Computes a hero's mods from her own state and the heroes around her (auras, allies).
pub fn mods_of(f: &Field, id: usize) -> Mods {
    let h = &f.heroes[id];
    let mut m = Mods::default();
    if !h.present {
        return m;
    }
    let pc = h.class_row().passive;
    let pj = h.job_row().map(|j| j.passive).unwrap_or_default();
    let bonus = &h.bonus;

    // Allies around her: how many stand near, and the strongest paladin aura.
    let (mut near100, mut aura) = (0i32, 0u32);
    let r = AURA_REACH_PX * SUB;
    let heroes = &f.heroes;
    let mut seen = |q: &Hero, me: bool| {
        let dd = d2(q.x, q.y, h.x, h.y);
        if !me && dd <= (ALLY_NEAR_PX * SUB) as i64 * (ALLY_NEAR_PX * SUB) as i64 {
            near100 += 1;
        }
        let qp = q.job_row().map(|j| j.passive).filter(|p| p.aura_pct > 0).unwrap_or(q.class_row().passive);
        if qp.aura_pct > 0 && dd <= (qp.aura_px * SUB) as i64 * (qp.aura_px * SUB) as i64 {
            aura = aura.max(qp.aura_pct);
        }
    };
    grid_box(&f.hgrid, PCELLS_W, PCELL_SHIFT, h.x - r, h.y - r, h.x + r, h.y + r, |q| {
        let qh = &heroes[q as usize];
        if qh.alive() && q as usize != id {
            seen(qh, false);
        }
    });
    seen(h, true);

    let mut fxs = (0i32, 0i32, 0i32, 0i32, 0i32);
    let mut taken_fx: u64 = POWER_ONE;
    for (k, e) in EFFECTS.iter().enumerate() {
        if h.fx[k] == 0 {
            continue;
        }
        fxs.0 += e.dmg_pct;
        fxs.1 += e.as_pct;
        fxs.2 += e.move_pct;
        fxs.3 += e.xp_pct;
        fxs.4 += e.luck;
        if e.taken_pct != 0 {
            taken_fx = taken_fx * (100 + e.taken_pct).max(0) as u64 / 100;
        }
        m.unhurt |= e.unhurt;
        m.nofall |= e.nofall;
    }
    // Effects group: timed effects, the CRUSADER's allies, the BERSERKER's missing health, ORC.
    let mut eff = fxs.0;
    if pj.ally_dmg_pct > 0 {
        eff += (pj.ally_dmg_pct as i32 * near100).min(pj.ally_dmg_max as i32);
    }
    if pj.dmg_per_missing > 0 && h.max_health > 0 {
        let missing = 100 - (h.health as i64 * 100 / h.max_health as i64) as i32;
        eff += missing / pj.dmg_per_missing as i32;
    }
    let race = &RACES[h.race as usize];
    if race.low_dmg_pct > 0 && (h.health as u64 * 100) < (h.max_health as u64 * race.low_under as u64) {
        eff += race.low_dmg_pct;
    }
    let might = 100 + MIGHT_PCT as u64 * h.stats[MIGHT] as u64;
    // The class level the field counts (rules 2).
    let cl = 100 + CLASS_LEVEL_DMG_PCT as u64 * (h.class_level.max(1) as u64 - 1);
    m.power = might * cl * 100 * (100 + eff.max(-90)) as u64;

    m.as_pct = (FOCUS_PCT * h.stats[FOCUS] as i32 + fxs.1).max(MIN_SPEED_PCT - 100);
    let swift = (SWIFT_PCT * h.stats[SWIFT] as i32).min(SWIFT_CAP_PCT);
    let ground = f.terrain.at(h.x, h.y);
    let mut terrain = 0;
    if ground & ROAD != 0 {
        terrain += ROAD_MOVE_PCT;
    }
    if ground & MIRE != 0 {
        terrain += MIRE_MOVE_PCT;
    }
    if h.wailed {
        terrain += WAIL_MOVE_PCT;
    }
    if let Some(b) = &f.realm.boss {
        if b.mires.iter().any(|mi| d2(h.x, h.y, mi.x, mi.y) <= (mi.px * SUB) as i64 * (mi.px * SUB) as i64) {
            terrain += crate::boss::MIRE_SLOW_PCT;
        }
    }
    m.move_pct = swift + pc.move_pct + pj.move_pct + fxs.2 + terrain + crate::ride::ride_speed_pct(h);
    // A test server's WALK FAST (`Sheet::walk_pct`) multiplies what all the rest come to.
    let walk = h.sheet.walk_pct.clamp(WALK_PCT_NORMAL, WALK_PCT_MAX) as i32;
    if walk > WALK_PCT_NORMAL as i32 {
        m.move_pct = (100 + m.move_pct).max(MIN_SPEED_PCT) * walk / 100 - 100;
    }

    let ward = (WARD_PCT * h.stats[WARD] as i32).min(WARD_CAP_PCT);
    let guard = (pc.guard_pct + pj.guard_pct).min(GUARD_CAP_PCT) as u64;
    m.taken = (100 - ward) as u64 * 100 * (100 - aura) as u64 * taken_fx / POWER_ONE * (100 - guard);
    m.size_pct = 100 + bonus[B_AREA] as u32;
    m.reach_pct = 100 + pj.reach_pct;
    m.cdr_pct = (pc.cdr_pct + bonus[B_COOLDOWN] as u32).min(MAX_CDR_PCT);
    m.coin_pct = 100 + FORTUNE_COIN_PCT * h.stats[FORTUNE] as u32;
    m.xp_pct = (100 + bonus[B_XP] as i32 + fxs.3).max(0) as u32;
    m.luck = FORTUNE_LUCK * h.stats[FORTUNE] as i32 + fxs.4;
    // The BLOOD MARK's reward (section 14): coin from kills and luck while she carries it.
    if h.marked {
        m.coin_pct += crate::pvp::MARK_COIN_PCT;
        m.luck += crate::pvp::MARK_LUCK;
    }
    m.elite_pct = bonus[B_SLAYER] as u32 + pc.elite_pct + pj.elite_pct;
    m.crit_chance = bonus[B_CRIT] as u32;
    m.reflect_pct = bonus[B_THORNS] as u32;
    m.leech_tenths = bonus[B_LEECH] as u32;
    m.raise_pct = if pc.raise_pct > 0 { pc.raise_pct } else { 100 };
    m.regen_tenths = HERO_REGEN_TENTHS + bonus[B_REGEN] as u32;
    m
}

/// A paladin's aura reaches at most this far, and an ally within `ALLY_NEAR_PX` counts as near (the CRUSADER).
pub const AURA_REACH_PX: i32 = 150;
pub const ALLY_NEAR_PX: i32 = 100;
/// HEALTH REGEN is tenths of a percent a second, so per tick out of `REGEN_DEN`.
pub const REGEN_DEN: u32 = 1_000 * TICK_HZ;
/// LIFE STEAL's budget of a second starts over every this many ticks.
pub const LEECH_EVERY: u32 = TICK_HZ;
/// LIFE STEAL is tenths of a percent: a point dealt heals `leech_tenths` parts of this.
pub const LEECH_DEN: u64 = 1_000;
