//! Every number of the rules, as table rows and named constants. Content is data: a field, kind, class,
//! skill, job, stat or potion is a row over the shapes and behaviours the core implements once.

pub mod arms;
pub mod bands;
pub mod beasts;
pub mod classes;
pub mod fields;
pub mod gems;
pub mod kinds;
pub mod life;
pub mod notes;
pub mod omens;
pub mod potions;
pub mod realm;
pub mod stats;
pub mod tales;

pub use arms::*;
pub use bands::*;
pub use beasts::*;
pub use classes::*;
pub use fields::*;
pub use gems::*;
pub use kinds::*;
pub use life::*;
pub use notes::*;
pub use omens::*;
pub use potions::*;
pub use realm::*;
pub use stats::*;
pub use tales::*;

pub const TICK_HZ: u32 = 20;

/// Seconds to ticks.
pub const fn secs(s: u32) -> u32 {
    s * TICK_HZ
}

// ---- the six attributes (`stats.rs` has the names on screen and what each does)
/// The indexes keep their first names in the code; on screen they are POWER, HASTE, AGILITY, VITALITY, ARMOUR and
/// LUCK (12 Dec 2026, Curtis: "different and clearer stats").
pub const MIGHT: usize = 0;
pub const FOCUS: usize = 1;
pub const SWIFT: usize = 2;
pub const VIGOR: usize = 3;
pub const WARD: usize = 4;
pub const FORTUNE: usize = 5;
/// Per point: POWER +2% damage, HASTE +1% attack speed, AGILITY +1% move, VITALITY +2% health, ARMOUR 1% less
/// damage taken, LUCK +3% coin and +1 luck.
pub const MIGHT_PCT: i32 = 2;
pub const FOCUS_PCT: i32 = 1;
pub const SWIFT_PCT: i32 = 1;
pub const VIGOR_PCT: u32 = 2;
pub const WARD_PCT: i32 = 1;
pub const FORTUNE_COIN_PCT: u32 = 3;
pub const FORTUNE_LUCK: i32 = 1;

#[derive(Clone, Copy, Debug)]
pub struct Race {
    pub name: &'static str,
    pub stats: [u16; 6],
    pub class_xp_pct: u32,
    pub pushed_pct: u32,
    /// +`low_dmg_pct` damage under `low_under`% health.
    pub low_dmg_pct: i32,
    pub low_under: u32,
}

pub const HUMAN: u8 = 0;
pub const ELF: u8 = 1;
pub const DWARF: u8 = 2;
pub const ORC: u8 = 3;
pub const HALFLING: u8 = 4;
pub const RACES: [Race; 5] = [
    Race { name: "HUMAN", stats: [1, 1, 1, 1, 1, 1], class_xp_pct: 105, pushed_pct: 100, low_dmg_pct: 0, low_under: 0 },
    Race { name: "ELF", stats: [0, 3, 4, 0, 0, 0], class_xp_pct: 100, pushed_pct: 100, low_dmg_pct: 0, low_under: 0 },
    Race { name: "DWARF", stats: [0, 0, 0, 4, 3, 0], class_xp_pct: 100, pushed_pct: 50, low_dmg_pct: 0, low_under: 0 },
    Race { name: "ORC", stats: [5, 0, 0, 2, 0, 0], class_xp_pct: 100, pushed_pct: 100, low_dmg_pct: 10, low_under: 30 },
    Race { name: "HALFLING", stats: [0, 0, 3, 0, 0, 4], class_xp_pct: 100, pushed_pct: 100, low_dmg_pct: 0, low_under: 0 },
];

// ---- class levels
pub const CLASS_LEVEL_MAX: u8 = 60;
/// A field counts a hero at most its top level + 2.
pub const CEILING_ABOVE_TOP: u8 = 2;
/// Class XP by level gap (rules 2, job F2): a monster up to `CLASS_XP_FULL_BELOW` levels below a hero's class level
/// pays her in full, each level lower pays less on a straight slope, and one `CLASS_XP_LEVELS_BELOW` or more below pays
/// nothing. A monster above her pays `CLASS_XP_ABOVE_PCT` more a level, up to `CLASS_XP_ABOVE_MAX` levels.
pub const CLASS_XP_FULL_BELOW: u8 = 2;
pub const CLASS_XP_LEVELS_BELOW: u8 = 8;
pub const CLASS_XP_ABOVE_PCT: u32 = 5;
pub const CLASS_XP_ABOVE_MAX: u8 = 5;
/// A hero who has not moved for this long earns no class XP and no coin from kills (rules 2, job F2): standing at
/// an entrance while the weapon fires by itself is not play.
pub const IDLE_PAY_TICKS: u16 = secs(60) as u16;
/// The class XP percent a kill of a level-`monster` monster pays a hero of class level `hero` (100 = full).
pub const fn class_xp_gap_pct(monster: u8, hero: u8) -> u32 {
    if monster >= hero {
        let up = monster - hero;
        let up = if up > CLASS_XP_ABOVE_MAX { CLASS_XP_ABOVE_MAX } else { up };
        return 100 + CLASS_XP_ABOVE_PCT * up as u32;
    }
    let below = hero - monster;
    if below <= CLASS_XP_FULL_BELOW {
        100
    } else if below >= CLASS_XP_LEVELS_BELOW {
        0
    } else {
        100 * (CLASS_XP_LEVELS_BELOW - below) as u32 / (CLASS_XP_LEVELS_BELOW - CLASS_XP_FULL_BELOW) as u32
    }
}
/// Class XP from level L to L + 1 (index L - 1). Fitted by job B1 (`docs/realm/balance.md`, `realm-loadtest
/// balance fit`) to the class XP an hour bot careers earn at each level, so that the median career reaches level 10
/// after 25 minutes of field play, 20 after 4 hours, 40 after 25 and 60 after 80 (rules 2). The steps follow the
/// fields: a field that pays more an hour (THE HERMIT'S PEAKS, THE WORLD'S EDGE) asks more a level.
pub const CLASS_XP: [u32; 59] = [
    14, 26, 36, 44, 52, 76, 110, 156, 219, // 1..9
    10_300, 12_600, 15_200, 18_100, 21_300, 24_800, 26_600, 28_500, 36_100, 45_400, // 10..19
    69_200, 79_100, 90_100, 102_000, 116_000, 131_000, 139_000, 148_000, 157_000, 166_000, // 20..29
    322_000, 339_000, 357_000, 375_000, 394_000, 413_000, 484_000, 571_000, 673_000, 791_000, // 30..39
    897_000, 939_000, 982_000, 1_030_000, 1_070_000, 1_200_000, 1_290_000, 1_390_000, 1_500_000, 1_610_000, // 40..49
    2_440_000, 2_600_000, 2_760_000, 2_920_000, 3_100_000, 3_280_000, 4_160_000, 5_280_000, 6_690_000, 8_470_000, // 50..59
];

// ---- the haul, falling, rising
pub const WAYSTONE_PX: i32 = 48;
pub const BANK_HOLD: u16 = secs(3) as u16;
/// The gate banks and leaves when she walks into it.
pub const GATE_PX: i32 = 48;
pub const DOWNED_TICKS: u16 = secs(15) as u16;
pub const RAISE_PX: i32 = 40;
/// Raise progress needed: 2 s at 100% speed.
pub const RAISE_NEED: u32 = secs(2) * 100;
/// With no ally in reach, a downed hero's raise progress drains this much a tick (twice the pace a plain ally builds
/// it): a raiser knocked or jostled out of reach for a moment keeps most of it (28 Dec 2026; it used to reset).
pub const RAISE_DRAIN: u32 = 200;
pub const RISE_HEALTH_PCT: u32 = 30;
/// Active: dealt damage or healed in the last 10 seconds (being hit no longer counts, job F2).
pub const ACTIVE_TICKS: u32 = secs(10);
pub const XP_SHARE_PX: i32 = 200;
/// No waystone yet.
pub const NO_WAYSTONE: u8 = u8::MAX;
// ---- the gravestone (rules 7): everything a fallen hero carried waits at it, for her alone
/// A gravestone stands 15 minutes.
pub const GRAVE_TICKS: u32 = secs(15 * 60);
/// She takes her things back by holding interact this long, within this many px of it.
pub const GRAVE_HOLD: u8 = secs(1) as u8;
pub const GRAVE_PX: i32 = 40;
/// `Event::Grave` states: she took it all back, or its time ran out and what it held is gone.
pub const GRAVE_TAKEN: u8 = 1;
pub const GRAVE_LOST: u8 = 2;
/// The last-struck tick when she never struck a hero (section 14).
pub const NEVER: u32 = u32::MAX;
