//! The bands (rules 4, the bands; 14 Dec 2026, Curtis: "More monster, more enemy projectile variety lets get some
//! arrows in there"): six kinds that come for a hero as the night kinds do, one to a field, each with a role and a
//! missile of its own. Their rows, and the numbers of the six missiles (`band_cast.rs`).

use super::kinds::NightRow;
use super::secs;

/// `KINDS[BAND_FIRST..]`: after the night kinds, so no kind's number moves.
pub const BAND_FIRST: u8 = 45;

const fn band(kind: u8, pack: u8, every: u32, level_min: u8, stand_px: i32, wake_px: i32) -> NightRow {
    NightRow { kind, pack, every, level_min, stand_px, wake_px }
}
/// Skeleton archers (ranged), brigands (ambushers), bog reavers (chargers), goblin sappers (a swarm, a pack of 2
/// clutches of 4), lantern monks (summoners of wisps), the ash colossus (a tank); then bone wraiths (a fan of bone
/// shards) and plague doctors (poison bolts), a second band for the peaks and the marsh.
pub const BAND_ROWS: [NightRow; 8] = [
    band(45, 3, secs(75), 5, 170, 0),
    band(46, 3, secs(90), 0, 150, 230),
    band(47, 2, secs(80), 0, 0, 0),
    band(48, 2, secs(85), 0, 0, 0),
    band(49, 1, secs(90), 0, 200, 0),
    band(50, 1, secs(120), 0, 0, 0),
    band(51, 2, secs(95), 0, 180, 0),
    band(52, 2, secs(85), 0, 170, 0),
];

// ---- arrows and the volley
/// An arrow flies this fast and this far, and stays stuck in the ground this long where it stopped (no damage).
pub const ARROW_SPEED_PX_S: i32 = 330;
pub const ARROW_REACH_PX: i32 = 320;
pub const THUD_TICKS: u16 = 12;
/// A volley is this many arrows, this many degrees apart (elites, champions and rares loose two more).
pub const VOLLEY_ARROWS: i32 = 3;
pub const VOLLEY_ELITE_ARROWS: i32 = 5;
pub const VOLLEY_SPREAD_DEG: i32 = 14;

// ---- thrown axes and bombs (a mark on the ground where they land)
/// A bomb lies this long with its fuse burning after it lands, then bursts within the spell's px.
pub const FUSE_TICKS: u16 = 14;
/// An axe that lands stays this long in the ground (no damage); a burst is shown this long.
pub const AXE_STUCK_TICKS: u16 = 16;
pub const BOOM_TICKS: u16 = 10;

// ---- wisps
/// A lantern monk calls this many wisps; each flies this fast, turns at most this many degrees a tick toward the
/// hero it was sent at, and fades after this long.
pub const WISPS: i32 = 2;
pub const WISP_SPEED_PX_S: i32 = 80;
pub const WISP_TURN_DEG: i32 = 4;
pub const WISP_LIFE: u16 = secs(6) as u16;

// ---- the fire line
/// A fire line runs this far from the caster through the hero, bursting at points this far apart, the front
/// moving on one point every `FIRE_STEP_TICKS`; each burst is shown this long.
pub const FIRE_LINE_PX: i32 = 300;
pub const FIRE_GAP_PX: i32 = 26;
pub const FIRE_STEP_TICKS: u16 = 2;
pub const FIRE_TAIL_TICKS: u16 = 10;

// ---- bone shards (the bone wraith)
/// A wraith raises its shards over its head, then flings them in a fan, this many this many degrees apart (elites,
/// champions and rares two more); each flies this fast and this far and breaks on a wall or the first hero.
pub const SHARDS: i32 = 3;
pub const SHARDS_ELITE: i32 = 5;
pub const SHARD_SPREAD_DEG: i32 = 18;
pub const SHARD_SPEED_PX_S: i32 = 260;
pub const SHARD_REACH_PX: i32 = 240;

// ---- poison bolts (the plague doctor)
/// A poison bolt flies this fast and this far after its aim. One that strikes a hero leaves her poisoned this long,
/// bitten every `POISON_BITE_EVERY` ticks for this percent of the bolt's blow; a second bolt starts it over (it
/// never stacks).
pub const POISON_SPEED_PX_S: i32 = 160;
pub const POISON_REACH_PX: i32 = 260;
pub const POISON_TICKS: u16 = secs(3) as u16;
pub const POISON_BITE_EVERY: u16 = 10;
pub const POISON_BITE_PCT: i64 = 30;
