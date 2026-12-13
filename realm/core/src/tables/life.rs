//! Peaceful places and the life skills (rules 6, peaceful places and life skills): glades, their ponds and what a
//! hero does there besides fighting. Every number of them is here.

use super::potions::{POTIONS, Potion, PotionFx};
use super::classes::{FX_FLIGHT, FX_STONE};
use super::fields::{RING_EDGE, RING_MIDDLE};

// ---- sheltered ground
/// A cell of sheltered ground: a glade, or the vale by the first gate. The client draws it green. A glade's cells are
/// `QUIET` too (nothing of the horde is born there); the vale's are not (its horde is slow and plain).
pub const TAME: u8 = 32;

// ---- glades (rules 6, peaceful places)
/// Glades a field: the first a short walk from the gate, then one in each of `GLADE_RINGS`.
pub const GLADES: usize = 3;
pub const GLADE_RINGS: [u8; GLADES - 1] = [RING_EDGE, RING_MIDDLE];
/// A glade's quiet ground: radius in cells. Its pond lies `POND_OFF` cells north of its middle, `POND_R` cells wide
/// each way, with a smaller bay beside it.
pub const GLADE_R: i32 = 10;
pub const POND_OFF: i32 = 4;
pub const POND_R: i32 = 3;
pub const POND_BAY_R: i32 = 2;
/// The first glade lies this far from the gate (px), north of it; the others anywhere in their ring.
pub const GLADE_GATE_MIN_PX: i32 = 1_150;
pub const GLADE_GATE_MAX_PX: i32 = 1_800;
/// It lies within this many degrees either side of north of the gate.
pub const GLADE_GATE_SPREAD_DEG: i32 = 65;
/// A glade's middle is at least this far (cells) from every site, quiet zone and other glade, and this far from
/// the field's rim.
pub const GLADE_APART: i32 = 30;
pub const GLADE_RIM: i32 = 24;
/// Tries a glade: the first `GLADE_OPEN_TRIES` only take ground of which `GLADE_OPEN_PCT` percent can be walked
/// already, the next `GLADE_REACH_TRIES` ground whose middle can, the rest any ground.
pub const GLADE_TRIES: u32 = 900;
pub const GLADE_OPEN_TRIES: u32 = 600;
pub const GLADE_REACH_TRIES: u32 = 200;
pub const GLADE_OPEN_PCT: i32 = 70;

// ---- the vale (rules 6, the vale)
/// The vale: the first field's ground within `VALE_PX` of its gate, where a new hero learns to move, fight, gather
/// and keep her gravestone. Its open ground is sheltered (no mire, no dark), the horde in it walks at
/// `VALE_SPEED_PCT` of its pace and none of it is born an elite or a champion.
pub const VALE_FIELD: u8 = 0;
pub const VALE_PX: i32 = 2_200;
pub const VALE_SPEED_PCT: i64 = 60;
/// Its teaching stones: one this many cells east of the entrance's shrine, two this far (percent) along the way
/// from there to the first glade, one this many cells south of the glade's west shore; each on the nearest open
/// cell within `VALE_STONE_SEEK` cells.
pub const VALE_STONES: usize = 4;
pub const VALE_STONE_SIDE: i32 = 3;
pub const VALE_STONE_ALONG: [i64; 2] = [35, 68];
pub const VALE_STONE_SEEK: i32 = 8;

// ---- life skills (rules 6, life skills)
/// The seven life skills, by index. The first three are the gathering skills (saved in the store's `gather`), the
/// other four came with fishing (saved in its `life`). A node's kind is the skill that works it (0 to 4); cooking
/// and smithing are done in town. Levels and XP are the gathering skills' (`gather_level`, 1 to 99).
pub const LIFE_SKILLS: [&str; 7] = ["MINING", "HARVESTING", "HERBLORE", "FISHING", "RUNECRAFT", "COOKING", "SMITHING"];
pub const SK_MINING: usize = 0;
pub const SK_FISHING: usize = 3;
pub const SK_RUNECRAFT: usize = 4;
pub const SK_COOKING: usize = 5;
pub const SK_SMITHING: usize = 6;
/// The skills that work a node in a field: a hero's sheet carries their levels.
pub const NODE_SKILLS: usize = 5;
/// A fishing spot (on the two dry shores of every glade's pond) and a cairn of the dead (essence, one a ring).
pub const NODE_FISH: u8 = 3;
pub const NODE_CAIRN: u8 = 4;
/// A cairn wakes its dead more often than a vein wakes a pack (one time in this many); a fishing spot never does.
pub const CAIRN_WAKE_ONE_IN: u64 = 3;

// ---- fishing and cooking
/// A fish: the water it swims in (`water` 0 the village river, 1 + field a field's ponds), the FISHING level that
/// catches it and the COOKING level that cooks it (`gate`), the XP a catch or a cooked dish pays, and the percent
/// of her health the cooked dish gives back.
#[derive(Clone, Copy, Debug)]
pub struct Fish {
    pub name: &'static str,
    pub cooked: &'static str,
    pub water: u8,
    pub gate: u8,
    pub xp: u16,
    pub heal: u8,
}

pub const FISH_KINDS: usize = 14;
/// Two fish a water: the second bites one cast in `FISH_SECOND_PCT` hundredths for a hero at its gate.
pub const FISH: [Fish; FISH_KINDS] = [
    Fish { name: "MUD LOACH", cooked: "COOKED MUD LOACH", water: 0, gate: 1, xp: 17, heal: 10 },
    Fish { name: "RIVER PERCH", cooked: "COOKED RIVER PERCH", water: 0, gate: 5, xp: 25, heal: 12 },
    Fish { name: "DITCH CARP", cooked: "COOKED DITCH CARP", water: 1, gate: 1, xp: 17, heal: 12 },
    Fish { name: "PILGRIM TROUT", cooked: "COOKED PILGRIM TROUT", water: 1, gate: 10, xp: 35, heal: 16 },
    Fish { name: "ROOT EEL", cooked: "COOKED ROOT EEL", water: 2, gate: 15, xp: 45, heal: 19 },
    Fish { name: "GALLOWS PIKE", cooked: "COOKED GALLOWS PIKE", water: 2, gate: 25, xp: 65, heal: 23 },
    Fish { name: "MOON TENCH", cooked: "COOKED MOON TENCH", water: 3, gate: 30, xp: 75, heal: 26 },
    Fish { name: "LEECH LAMPREY", cooked: "COOKED LEECH LAMPREY", water: 3, gate: 40, xp: 95, heal: 30 },
    Fish { name: "TARN CHAR", cooked: "COOKED TARN CHAR", water: 4, gate: 45, xp: 105, heal: 33 },
    Fish { name: "HERMIT SALMON", cooked: "COOKED HERMIT SALMON", water: 4, gate: 55, xp: 125, heal: 37 },
    Fish { name: "MOAT GAR", cooked: "COOKED MOAT GAR", water: 5, gate: 60, xp: 135, heal: 40 },
    Fish { name: "GILDED KOI", cooked: "COOKED GILDED KOI", water: 5, gate: 70, xp: 155, heal: 44 },
    Fish { name: "ASH STURGEON", cooked: "COOKED ASH STURGEON", water: 6, gate: 75, xp: 165, heal: 47 },
    Fish { name: "PALE RAY", cooked: "COOKED PALE RAY", water: 6, gate: 85, xp: 185, heal: 52 },
];
pub const WATER_RIVER: u8 = 0;
pub const FISH_SECOND_PCT: u32 = 35;

/// The two fish of a water: `(first, second)` as indexes of `FISH`.
pub const fn fish_of(water: u8) -> (usize, usize) {
    let w = if water as usize * 2 + 1 < FISH_KINDS { water as usize } else { 0 };
    (w * 2, w * 2 + 1)
}

/// The FISHING level a field's ponds ask before a line may be cast there (its first fish's gate).
pub const fn fish_gate(field: u8) -> u8 {
    FISH[fish_of(field + 1).0].gate
}

/// The fish a cast brings up in `water` for a hero of FISHING `level`, from a roll of 0 to 99: none under the
/// water's first gate, the second fish `FISH_SECOND_PCT` casts in a hundred from its gate on.
pub const fn fish_bite(water: u8, level: u8, roll: u32) -> Option<usize> {
    let (a, b) = fish_of(water);
    if level < FISH[a].gate {
        None
    } else if level >= FISH[b].gate && roll < FISH_SECOND_PCT {
        Some(b)
    } else {
        Some(a)
    }
}

/// A cast in the village river takes this long (ticks of the realm's clock; the gateway keeps the time between two
/// catches of one hero).
pub const RIVER_CAST: u32 = super::secs(4);
/// Cooking: the chance (percent) a fish comes off the fire cooked, not burnt: `COOK_OK_PCT` at its gate and
/// `COOK_OK_STEP_HALVES` half percents more a COOKING level past it.
pub const COOK_OK_PCT: u32 = 55;
pub const COOK_OK_STEP_HALVES: u32 = 3;

pub const fn cook_ok_pct(level: u8, gate: u8) -> u32 {
    let over = if level > gate { (level - gate) as u32 } else { 0 };
    let p = COOK_OK_PCT + over * COOK_OK_STEP_HALVES / 2;
    if p > 100 { 100 } else { p }
}

// ---- the belt's other goods: cooked fish and bound runes are carried and used like potions
/// Potion ids: the six potions are 0 to 5, cooked fish `FOOD_BASE` + its fish, a bound rune `BOUND_BASE` + its row.
/// Every id is under `POTION_IDS`.
pub const FOOD_BASE: u8 = 8;
pub const BOUND_BASE: u8 = 24;
pub const POTION_IDS: usize = 32;
/// A cooked fish: this many carried in a belt slot, this long (ticks) between two bites.
pub const FOOD_CARRIED: u8 = 4;
pub const FOOD_REST: u16 = super::secs(6) as u16;

/// A bound rune (runecrafting): the RUNECRAFT level that binds it, the essence and embers one takes, the XP it pays,
/// what it does when broken, how many a belt slot carries and the rest (ticks) between two.
#[derive(Clone, Copy, Debug)]
pub struct Bound {
    pub name: &'static str,
    pub gate: u8,
    pub essence: u16,
    pub embers: u16,
    pub xp: u16,
    pub fx: PotionFx,
    pub carried: u8,
    pub rest: u16,
}

pub const BOUND_KINDS: usize = 4;
pub const BOUND: [Bound; BOUND_KINDS] = [
    Bound { name: "RUNE OF FLIGHT", gate: 1, essence: 4, embers: 2, xp: 30, fx: PotionFx::Effect(FX_FLIGHT), carried: 3, rest: super::secs(30) as u16 },
    Bound { name: "RUNE OF STONE", gate: 20, essence: 8, embers: 4, xp: 70, fx: PotionFx::Effect(FX_STONE), carried: 2, rest: super::secs(45) as u16 },
    Bound { name: "RUNE OF ECHOES", gate: 40, essence: 14, embers: 8, xp: 130, fx: PotionFx::Ready(READY_SKILLS), carried: 2, rest: super::secs(60) as u16 },
    Bound { name: "RUNE OF THE PALE HOUR", gate: 65, essence: 30, embers: 20, xp: 300, fx: PotionFx::Ready(READY_ALL), carried: 1, rest: 0 },
];
/// `PotionFx::Ready`: which skill slots are ready again (bit 0 the first skill, bit 1 the second, bit 2 the
/// ultimate).
pub const READY_SKILLS: u8 = 0b011;
pub const READY_ALL: u8 = 0b111;

/// The row of a belt good: a potion, a cooked fish or a bound rune (`None` for an id that is none of them).
pub const fn potion_row(p: u8) -> Option<Potion> {
    if (p as usize) < POTIONS.len() {
        Some(POTIONS[p as usize])
    } else if p >= FOOD_BASE && ((p - FOOD_BASE) as usize) < FISH_KINDS {
        let f = &FISH[(p - FOOD_BASE) as usize];
        Some(Potion { name: f.cooked, fx: PotionFx::Heal(f.heal as u32), carried: FOOD_CARRIED, rest: FOOD_REST })
    } else if p >= BOUND_BASE && ((p - BOUND_BASE) as usize) < BOUND_KINDS {
        let b = &BOUND[(p - BOUND_BASE) as usize];
        Some(Potion { name: b.name, fx: b.fx, carried: b.carried, rest: b.rest })
    } else {
        None
    }
}

// ---- smelting and smithing
/// The six metals, one a field: its veins give the ore to a hero of `ORE_GATE` MINING, and a hero of `BAR_GATE`
/// SMITHING smelts `SMELT_ORE` ore and `SMELT_EMBERS` embers into one bar at the furnace (`SMELT_XP` each).
pub const METALS: [&str; 6] = ["DULL COPPER", "HANGMAN'S TIN", "MOONSILVER", "COLD IRON", "TOWER GOLD", "ASHSTEEL"];
pub const ORE_GATE: [u8; 6] = [1, 10, 20, 30, 40, 50];
pub const BAR_GATE: [u8; 6] = [1, 10, 20, 30, 40, 50];
pub const SMELT_ORE: u64 = 2;
pub const SMELT_EMBERS: [u64; 6] = [1, 2, 3, 4, 5, 6];
pub const SMELT_XP: [u16; 6] = [12, 22, 32, 42, 52, 62];
/// At the anvil a piece of gear of a metal's tier takes `FORGE_BARS` bars by its slot (weapon, head, body, hands,
/// feet, charm) and `forge_coin` coin, asks `BAR_GATE` + `FORGE_SLOT_GATE` SMITHING and pays `FORGE_XP` a bar.
pub const FORGE_BARS: [u64; 6] = [4, 2, 5, 2, 2, 3];
pub const FORGE_SLOT_GATE: [u8; 6] = [0, 2, 8, 3, 4, 6];
pub const FORGE_XP: [u16; 6] = [25, 45, 65, 85, 105, 125];
pub const FORGE_COIN_BASE: u64 = 7;
pub const FORGE_COIN_PER_LEVEL: u64 = 4;
/// The made piece is UNCOMMON; RARE `FORGE_RARE_PCT` times in a hundred and `FORGE_RARE_STEP` more a SMITHING level
/// past the gate (to `FORGE_RARE_MAX`); EPIC one time in a hundred for every `FORGE_EPIC_EVERY` levels past
/// `FORGE_EPIC_FROM` over the gate (to `FORGE_EPIC_MAX`).
pub const FORGE_RARE_PCT: u32 = 10;
pub const FORGE_RARE_STEP: u32 = 2;
pub const FORGE_RARE_MAX: u32 = 60;
pub const FORGE_EPIC_FROM: u32 = 20;
pub const FORGE_EPIC_EVERY: u32 = 2;
pub const FORGE_EPIC_MAX: u32 = 10;

/// The SMITHING level a piece of `tier` for `slot` asks.
pub const fn forge_gate(tier: u8, slot: u8) -> u8 {
    BAR_GATE[tier as usize % 6] + FORGE_SLOT_GATE[slot as usize % 6]
}

/// The item level of a piece of `tier` made by a hero of `class_level`: her own level, kept inside the tier's ten
/// levels (tier 0 makes levels 1 to 10, tier 5 levels 51 to 60).
pub const fn forge_level(tier: u8, class_level: u8) -> u8 {
    let (lo, hi) = (tier % 6 * 10 + 1, tier % 6 * 10 + 10);
    if class_level < lo { lo } else if class_level > hi { hi } else { class_level }
}

/// The coin a piece of item level `level` costs to make.
pub const fn forge_coin(level: u8) -> u64 {
    FORGE_COIN_BASE + FORGE_COIN_PER_LEVEL * level as u64
}

/// The chances (percent) that a piece made `over` SMITHING levels past its gate is RARE, and EPIC.
pub const fn forge_chances(over: u8) -> (u32, u32) {
    let rare = FORGE_RARE_PCT + FORGE_RARE_STEP * over as u32;
    let epic = if over as u32 > FORGE_EPIC_FROM { (over as u32 - FORGE_EPIC_FROM) / FORGE_EPIC_EVERY } else { 0 };
    (if rare > FORGE_RARE_MAX { FORGE_RARE_MAX } else { rare }, if epic > FORGE_EPIC_MAX { FORGE_EPIC_MAX } else { epic })
}

// ---- what the life skills make, as the store's materials (`1000 + m`)
/// Raw fish are material `MAT_FISH` + its fish, ore `MAT_ORE` + its field, bars `MAT_BAR` + its tier, and the
/// essence of the dead is `MAT_ESSENCE`.
pub const MAT_FISH: u32 = 100;
pub const MAT_ORE: u32 = 120;
pub const MAT_BAR: u32 = 130;
pub const MAT_ESSENCE: u32 = 140;
/// What a merchant pays for one: a raw fish `1 + gate / FISH_SELL_DIV` coin, an ore, a bar, an essence.
pub const FISH_SELL_DIV: u64 = 10;
pub const ORE_SELL: [u64; 6] = [1, 2, 3, 4, 5, 6];
pub const BAR_SELL: [u64; 6] = [3, 6, 9, 12, 15, 18];
pub const ESSENCE_SELL: u64 = 2;

/// What a merchant pays for one piece of life material `m` (`None`: not one of them).
pub const fn life_sell(m: u32) -> Option<u64> {
    if m >= MAT_FISH && ((m - MAT_FISH) as usize) < FISH_KINDS {
        Some(1 + FISH[(m - MAT_FISH) as usize].gate as u64 / FISH_SELL_DIV)
    } else if m >= MAT_ORE && m < MAT_ORE + 6 {
        Some(ORE_SELL[(m - MAT_ORE) as usize])
    } else if m >= MAT_BAR && m < MAT_BAR + 6 {
        Some(BAR_SELL[(m - MAT_BAR) as usize])
    } else if m == MAT_ESSENCE {
        Some(ESSENCE_SELL)
    } else {
        None
    }
}
