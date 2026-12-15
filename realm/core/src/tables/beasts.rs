//! The stable (15 Dec 2026, Curtis: "increased walking for players by mount. add mounts with different rarities, and
//! companion pets with different rarities"): mounts a hero rides for speed, and pets that walk at her heel for the
//! look of it. Each has a rarity on the items' tiers (COMMON, UNCOMMON, RARE, EPIC, RELIC, PRISMATIC: realm_loot's
//! `RARITY_NAMES`), and every one is earned in play or bought for coin earned in play: nothing here is sold for money.
//!
//! A mount is speed and nothing else, and only while she rides: summoning it takes `RIDE_SUMMON_TICKS` standing
//! still, she cannot use her weapon or skills in the saddle (pressing a skill gets her down), and a blow throws
//! her off and keeps the mount away for `RIDE_THROWN_TICKS`. So a mount crosses the roads and the cleared ground
//! faster and is worth nothing in a fight: the fields stay fair whatever rarity she rides. A pet does nothing.

/// The rarities, as the items have them (realm_loot `RARITY_NAMES`).
pub const R_COMMON: u8 = 0;
pub const R_UNCOMMON: u8 = 1;
pub const R_RARE: u8 = 2;
pub const R_EPIC: u8 = 3;
pub const R_RELIC: u8 = 4;
pub const R_PRISMATIC: u8 = 5;

/// How a hero comes to own one (the gateway's `stable` module keeps the numbers of each way).
pub const FROM_STABLE: u8 = 0;
/// From an elite's kill (a small chance each).
pub const FROM_ELITE: u8 = 1;
/// From a boss's chest (a field boss, a vault's Archlich).
pub const FROM_BOSS: u8 = 2;
/// From her bestiary: so many monsters slain in all.
pub const FROM_BESTIARY: u8 = 3;

#[derive(Clone, Copy, Debug)]
pub struct MountRow {
    pub name: &'static str,
    pub rarity: u8,
    /// Percent more walking speed while she rides (added to her AGILITY, the road's and the rest).
    pub speed_pct: i32,
    pub from: u8,
    /// By `from`: the stable's price in coin, a drop's one in so many, or the bestiary's count of kills.
    pub n: u32,
    /// The client's picture: `art/mount_<art>_walk.png`.
    pub art: &'static str,
    pub about: &'static str,
}

#[derive(Clone, Copy, Debug)]
pub struct PetRow {
    pub name: &'static str,
    pub rarity: u8,
    pub from: u8,
    pub n: u32,
    /// The client's picture: `art/pet_<art>_walk.png`.
    pub art: &'static str,
    pub about: &'static str,
}

const fn mount(name: &'static str, rarity: u8, speed_pct: i32, from: u8, n: u32, art: &'static str, about: &'static str) -> MountRow {
    MountRow { name, rarity, speed_pct, from, n, art, about }
}

const fn pet(name: &'static str, rarity: u8, from: u8, n: u32, art: &'static str, about: &'static str) -> PetRow {
    PetRow { name, rarity, from, n, art, about }
}

/// Mount 1..=MOUNTS.len() is row 0..; 0 is none. Steps of 4 percent from COMMON to PRISMATIC: the finest is a
/// fifth faster than the plainest, never a different game.
pub const MOUNTS: [MountRow; 6] = [
    mount("PIT PONY", R_COMMON, 20, FROM_STABLE, 5_000, "pony", "A shaggy pony from the mine carts. Slow to start, never tired."),
    mount("BAY PALFREY", R_UNCOMMON, 24, FROM_ELITE, 800, "palfrey", "A riding horse with an easy gait. Now and then an elite's kill leaves one behind."),
    mount("MARSH ELK", R_RARE, 28, FROM_BESTIARY, 2_000, "elk", "Broad hooves for the mire. The marsh folk give one to a hunter of two thousand beasts."),
    mount("GREY WARG", R_EPIC, 32, FROM_BOSS, 30, "warg", "A wolf as big as a horse, taken from a boss's kennel. It will not bark."),
    mount("BLACK DESTRIER", R_RELIC, 36, FROM_BOSS, 80, "destrier", "A barded warhorse from a boss's stables. Its iron has not rusted."),
    mount("PALE STEED", R_PRISMATIC, 40, FROM_BOSS, 500, "pale", "A horse of mist and old light. Few have seen one leave a boss's chest."),
];

/// Pet 1..=PETS.len() is row 0..; 0 is none.
pub const PETS: [PetRow; 8] = [
    pet("BARN CAT", R_COMMON, FROM_STABLE, 1_500, "cat", "Keeps the granary clear. Follows you because you have pockets."),
    pet("MONGREL", R_COMMON, FROM_STABLE, 1_500, "dog", "A village dog of no breed at all. Loyal past sense."),
    pet("RAVEN", R_UNCOMMON, FROM_ELITE, 600, "raven", "Hops after the fighting. Now and then an elite drops one's cage."),
    pet("MIRE TOAD", R_UNCOMMON, FROM_ELITE, 600, "toad", "Fat, warty and fond of you. Found in the packs of elites."),
    pet("FERRET", R_RARE, FROM_BESTIARY, 500, "ferret", "Given by the rat-catchers to a hero of five hundred kills."),
    pet("BARN OWL", R_EPIC, FROM_BOSS, 25, "owl", "Silent wings. Sometimes found roosting in a boss's chest."),
    pet("BONE HOUND", R_RELIC, FROM_BESTIARY, 5_000, "bonehound", "A hound's bones that still come when called. For a slayer of five thousand."),
    pet("MARSH LIGHT", R_PRISMATIC, FROM_BOSS, 600, "wisp", "A wandering light from the mire. Rarely, a boss's chest holds one."),
];

/// Ticks of standing still to summon a mount (a second and a half): moving, a blow or a skill stops it.
pub const RIDE_SUMMON_TICKS: u16 = 30;
/// Ticks a thrown rider waits before the mount comes again (5 s).
pub const RIDE_THROWN_TICKS: u16 = 100;
/// The town's summon, in its steps of a tenth of a second (gateway `town`): the field's second and a half.
pub const TOWN_SUMMON_STEPS: u16 = 15;

/// Mount `m` (1..), if there is one.
pub fn mount_row(m: u8) -> Option<&'static MountRow> {
    MOUNTS.get((m as usize).wrapping_sub(1))
}

/// Pet `p` (1..), if there is one.
pub fn pet_row(p: u8) -> Option<&'static PetRow> {
    PETS.get((p as usize).wrapping_sub(1))
}

/// The speed a mount adds while she rides (0 without one).
pub fn mount_speed_pct(m: u8) -> i32 {
    mount_row(m).map_or(0, |r| r.speed_pct)
}

/// The store numbers a beast as one byte (realm_store `beasts`): mount m is m, pet p is `PET_BEAST + p`.
pub const PET_BEAST: u8 = 100;

/// Every mount and pet as the store numbers it: (beast, rarity, how it is earned, its number for that way).
pub fn every_beast() -> impl Iterator<Item = (u8, u8, u8, u32)> {
    let m = MOUNTS.iter().enumerate().map(|(i, r)| (i as u8 + 1, r.rarity, r.from, r.n));
    m.chain(PETS.iter().enumerate().map(|(i, r)| (PET_BEAST + i as u8 + 1, r.rarity, r.from, r.n)))
}

/// A beast's name as the store numbers it ("" for none).
pub fn beast_name(b: u8) -> &'static str {
    if b > PET_BEAST { pet_row(b - PET_BEAST).map_or("", |r| r.name) } else { mount_row(b).map_or("", |r| r.name) }
}
