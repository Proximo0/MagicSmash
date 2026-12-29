//! Every number of the loot rules (rules section 9) and of the smith. Nothing here is a literal in logic.
//! `docs/realm/economy.md` part 1 says why each number was chosen.

// ---- rarity (tier 1 to 6 = rarity 0 to 5)
pub const COMMON: u8 = 0;
pub const UNCOMMON: u8 = 1;
pub const RARE: u8 = 2;
pub const EPIC: u8 = 3;
pub const RELIC: u8 = 4;
/// Above RELIC and never rolled with the others: only the prismatic roll of a kill makes one (`PRISMATIC_ONE_IN`).
pub const PRISMATIC: u8 = 5;
pub const RARITIES: usize = 6;
pub const RARITY_NAMES: [&str; RARITIES] = ["COMMON", "UNCOMMON", "RARE", "EPIC", "RELIC", "PRISMATIC"];
/// Chance of each rarity of one roll, COMMON to RELIC, in thousandths (60%, 30%, 8.5%, 1.4%, 0.1%).
pub const RARITY_PER_MILLE: [u32; 5] = [600, 300, 85, 14, 1];
/// A line's points are `1 + item level / 4` times this percent.
pub const RARITY_STEP_PCT: [u32; RARITIES] = [100, 120, 150, 190, 240, 300];
/// Lines drawn (COMMON 1 ... EPIC and RELIC 4; a PRISMATIC item has all six attributes).
pub const RARITY_LINES: [usize; RARITIES] = [1, 2, 3, 4, 4, 6];
/// RARE and better are kept the moment they drop; COMMON and UNCOMMON ride in the haul.
pub const FIRST_KEPT_RARITY: u8 = RARE;
pub const MAX_ITEM_LEVEL: u8 = 60;

// ---- sockets (an item rolls 0 to N of them by its slot, its item level and its rarity)
/// The most sockets a piece of each slot can have: a weapon and a body piece four, the rest two.
pub const SLOT_SOCKETS: [u8; 6] = [4, 2, 4, 2, 2, 2];
/// The item levels at which a second, a third and a fourth socket can open (below the first: one at most).
pub const SOCKET_LEVELS: [u8; 3] = [10, 25, 40];
/// Each socket the item can have is open with this chance in percent, by rarity.
pub const SOCKET_OPEN_PCT: [u32; RARITIES] = [10, 20, 35, 50, 65, 100];
/// The fewest sockets of a rarity (never more than the item can have): RARE and EPIC one, RELIC two, PRISMATIC all.
pub const SOCKET_FLOOR: [u8; RARITIES] = [0, 0, 1, 1, 2, 4];
/// No item has more (the store's own limit).
pub const MAX_SOCKETS: u8 = 4;

// ---- the prismatic roll
/// A PRISMATIC item: one kill in this many, for each hero the kill credits. Luck does not move it, the item-roll
/// cap does not hold it back, and nothing counts toward one: a hero may never see hers.
pub const PRISMATIC_ONE_IN: u32 = 100_000;

// ---- gear
pub const WEAPON: u8 = 0;
pub const HEAD: u8 = 1;
pub const BODY: u8 = 2;
pub const HANDS: u8 = 3;
pub const FEET: u8 = 4;
pub const CHARM: u8 = 5;
pub const SLOT_NAMES: [&str; 6] = ["WEAPON", "HEAD", "BODY", "HANDS", "FEET", "CHARM"];
/// Weight of each slot in a roll.
pub const SLOT_WEIGHT: [u32; 6] = [1, 1, 1, 1, 1, 1];
/// The kinds of base of each slot, by variant: `realm_core::tables::GEAR_KINDS`' names (a test holds them alike). The
/// first six weapons are the classes' own (dirk, cleaver, staff, longbow, censer, mace); sword, spear, crossbow and
/// scythe, the plate, the hood and the great helm came on 29 Dec 2026. Each kind adds a small line of its own
/// (`realm_core::tables::kind_hundredths`) and its armour weight shows on her (`realm_core::wears`).
pub const BASE_VARIANTS: [&[&str]; 6] = [
	&["DIRK", "CLEAVER", "STAFF", "LONGBOW", "CENSER", "MACE", "SWORD", "SPEAR", "CROSSBOW", "SCYTHE"],
	&["COWL", "HELM", "CROWN", "HOOD", "GREAT HELM"],
	&["ROBE", "MAIL", "COAT", "PLATE"],
	&["GLOVES", "GAUNTLETS", "WRAPS"],
	&["BOOTS", "GREAVES", "SANDALS"],
	&["TALISMAN", "RING", "AMULET"],
];
/// The base's name prefix by the field it drops in (its tier of base).
pub const BASE_TIER_NAMES: [&str; 6] = ["PILGRIM'S", "HANGED", "BOG", "HERMIT'S", "GILDED", "ASHEN"];
/// The six attributes a line, a gem or a monster card adds points to (the core's names: POWER, HASTE, AGILITY, VITALITY,
/// ARMOUR, LUCK).
pub use realm_core::tables::STAT_NAMES;

/// An item's `plus` adds this percent to each line a step.
pub const PLUS_PCT: u32 = 3;
pub const PLUS_MAX: u8 = 10;

// ---- chances of the rolls of a kill (one in N, N x 100 with luck)
pub const MONSTER_ITEM_ONE_IN: u32 = 400;
pub const ELITE_ITEM_ONE_IN: u32 = 20;
/// Each point of luck adds this percent, relative, to the chance of an item roll.
pub const LUCK_PCT_PER_POINT: u32 = 1;
/// At most this many non-boss item rolls a minute (1,200 ticks) a hero.
pub const ITEM_ROLLS_PER_MINUTE: usize = 12;
pub const ITEM_ROLL_WINDOW_TICKS: u32 = 60 * realm_core::TICK_HZ;
/// A CHAMPION's item roll starts here.
pub const CHAMPION_MIN_RARITY: u8 = UNCOMMON;

pub const CARD_KIND_ONE_IN: u32 = 20_000;
pub const CARD_CHAMPION_ONE_IN: u32 = 200;
pub const CARD_BOSS_ONE_IN: u32 = 100;
/// A gem from an ELITE, from a CHAMPION and from any other monster (one in N).
pub const GEM_ELITE_ONE_IN: u32 = 30;
pub const GEM_CHAMPION_ONE_IN: u32 = 4;
pub const GEM_MONSTER_ONE_IN: u32 = 2_500;
pub const KEY_ELITE_ONE_IN: u32 = 150;
/// Vault keys drop in fields whose top level is at least this.
pub const KEY_MIN_FIELD_TOP: u8 = 20;
/// An ELITE leaves its field's own material this often (one in N), one piece.
pub const FIELD_MATERIAL_ELITE_ONE_IN: u32 = 2;
pub const FIELD_MATERIAL_CHAMPION: u64 = 3;

// ---- gems (`realm_core::tables::gems`: seven kinds in five qualities, 1 CHIPPED to 5 PERFECT)
pub use realm_core::tables::{GEM_ITEM_LEVEL, GEM_KINDS, GEM_TIERS};
/// A dropped gem's quality by the level of what dropped it: CHIPPED, FLAWED from the first level here, a plain gem
/// from the second.
pub const GEM_DROP_LEVELS: [u8; 2] = [15, 30];
/// A boss's chest holds a gem one quality better than its level drops, a plain gem at most.
pub const GEM_BOSS_BETTER: u32 = 1;
pub const GEM_BOSS_MAX: u32 = 3;
/// A hero's first kill of a boss adds a gem two qualities better, FLAWLESS at most.
pub const GEM_FIRST_KILL_BETTER: u32 = 2;
pub const GEM_FIRST_KILL_MAX: u32 = 4;
/// A kill or a vein drops a plain gem at most. Nothing drops a PERFECT gem: it is only made by combining.
pub const GEM_DROP_MAX: u32 = 3;
/// Three gems of a kind and quality combine into one of the next quality.
pub const COMBINE_COUNT: u64 = 3;
/// Coin to combine into FLAWED, a plain gem, FLAWLESS and PERFECT.
pub const COMBINE_COIN: [u64; 4] = [100, 400, 1_500, 6_000];

// ---- materials (stack kind `material(n)`)
pub const EMBERS: u32 = 0;
/// A field's own material is `FIELD_MATERIAL_BASE + field`.
pub const FIELD_MATERIAL_BASE: u32 = 1;
pub const FIELD_MATERIAL_NAMES: [&str; 6] = ["PLAGUE LINEN", "GALLOWS OAK", "BOG IRON", "RUNE SLATE", "STAINED GLASS", "ASH GLASS"];
/// A boss's trophy is `TROPHY_BASE + boss`.
pub const TROPHY_BASE: u32 = 10;
pub const TROPHY_ONE_IN: u32 = 4;
/// Embers from a monster: one in N, one piece, scaled by level.
pub const EMBER_MONSTER_ONE_IN: u32 = 8;
pub const EMBER_ELITE: (u64, u64) = (2, 4);
pub const EMBER_CHAMPION: (u64, u64) = (8, 12);
pub const EMBER_TIDE: (u64, u64) = (10, 20);
pub const EMBER_BOSS: (u64, u64) = (30, 50);
pub const EMBER_WORLD: (u64, u64) = (100, 150);
/// Gathering (rules 6, gathering): an ember vein's embers (scaled by level) and its gem chance (one in N, with luck
/// and GATHER LUCK); a seam's pieces of the field's material (scaled); nightshade's potion (the first potion) and
/// its second (one in N, with luck and GATHER LUCK).
pub const EMBER_VEIN: (u64, u64) = (4, 8);
pub const GEM_VEIN_ONE_IN: u32 = 25;
pub const SEAM_FIELD_MATERIAL: u64 = 2;
pub const HERB_POTION: u32 = 0;
pub const HERB_SECOND_ONE_IN: u32 = realm_core::tables::HERB_SECOND_ONE_IN;
/// Each herblore level past the first gives a second draught in one more of this many of the rest.
pub const HERB_SKILL_IN: u32 = realm_core::tables::HERB_SKILL_IN;
/// A gathering skill grows its yield by this percent a level (level 99: three times). The stat sheet quotes it.
pub const GATHER_SKILL_PCT: u32 = realm_core::tables::GATHER_YIELD_PCT;
/// Embers and field materials grow with the monster's level by this percent a level.
pub const EMBER_PCT_PER_LEVEL: u32 = 6;

// ---- chests
pub const TIDE_ITEM_ROLLS: usize = 3;
pub const TIDE_MIN_RARITY: u8 = UNCOMMON;
pub const TIDE_FIELD_MATERIAL: u64 = 3;
pub const BOSS_ITEM_ROLLS: usize = 2;
pub const BOSS_MIN_RARITY: u8 = RARE;
pub const BOSS_FIELD_MATERIAL: u64 = 10;
pub const WORLD_TOP_COUNT: usize = 100;
pub const WORLD_TOP_MIN_RARITY: u8 = RELIC;
pub const WORLD_MIN_RARITY: u8 = EPIC;
/// Coin of a cache or chest at level 1, times the monster power percent (`100 + 12 x (level - 1)`).
pub const TIDE_COIN: u64 = 60;
pub const BOSS_COIN: u64 = 400;
pub const WORLD_COIN: u64 = 4_000;
pub const POWER_PCT_PER_LEVEL: u32 = 12;

// ---- the smith
/// Salvage: embers = (1 + item level / 10) x this by rarity, x (100 + 10 x plus)%.
pub const SALVAGE_RARITY_MUL: [u64; RARITIES] = [1, 2, 4, 8, 16, 64];
pub const SALVAGE_LEVEL_DIV: u64 = 10;
pub const SALVAGE_PLUS_PCT: u64 = 10;
/// Upgrade to +s: embers `(2 + item level / 3) x s`, coin `4 x item level x s x s`.
pub const UPGRADE_EMBER_BASE: u64 = 2;
pub const UPGRADE_EMBER_LEVEL_DIV: u64 = 3;
pub const UPGRADE_COIN_PER_LEVEL: u64 = 4;
/// Chance in percent of reaching +s (index s - 1). Steps 1 to 5 never fail; a failed step above +5 costs
/// the embers (not the coin) and never the item.
pub const UPGRADE_SUCCESS_PCT: [u32; 10] = [100, 100, 100, 100, 100, 80, 65, 50, 40, 30];
pub const UPGRADE_SAFE_STEPS: u8 = 5;
/// Reroll lines: embers `(6 + item level / 2) x (rarity + 1) x (10 + plus) / 10`, coin `30 x item level x (rarity + 1)`.
pub const REROLL_EMBER_BASE: u64 = 6;
pub const REROLL_EMBER_LEVEL_DIV: u64 = 2;
pub const REROLL_COIN_PER_LEVEL: u64 = 30;
/// Coin per item level to put a gem or a monster card into a socket, and to take it out.
pub const SOCKET_COIN_PER_LEVEL: u64 = 10;
pub const UNSOCKET_COIN_PER_LEVEL: u64 = 25;
