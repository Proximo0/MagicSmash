//! Gems (rules section 9): seven kinds in five qualities. A gem sits in a socket of a piece of gear and what it
//! adds depends on the piece: a weapon, a piece of armour (head, body, hands, feet) or a charm. The loot crate
//! drops them and sums them into a `Sheet` (`gear` for the six attributes, `bonus` for the rest); the client reads
//! the names and the notes from here, so the tooltip says what the server counts.

use super::*;

pub const GEM_KINDS: usize = 7;
pub const GEM_TIERS: usize = 5;
pub const RUBY: u8 = 0;
pub const TOPAZ: u8 = 1;
pub const EMERALD: u8 = 2;
pub const AMETHYST: u8 = 3;
pub const SAPPHIRE: u8 = 4;
pub const AMBER: u8 = 5;
pub const SKULL: u8 = 6;
pub const GEM_NAMES: [&str; GEM_KINDS] = ["RUBY", "TOPAZ", "EMERALD", "AMETHYST", "SAPPHIRE", "AMBER", "SKULL"];
/// Qualities 1 to 5. The third has no word of its own: a RUBY.
pub const GEM_TIER_NAMES: [&str; GEM_TIERS] = ["CHIPPED", "FLAWED", "", "FLAWLESS", "PERFECT"];

/// Where a gem sits.
pub const IN_WEAPON: usize = 0;
pub const IN_ARMOUR: usize = 1;
pub const IN_CHARM: usize = 2;
pub const GEM_PLACES: [&str; 3] = ["IN A WEAPON", "IN ARMOUR", "IN A CHARM"];
/// Gear slots as the loot crate numbers them: 0 the weapon, 1 to 4 armour, 5 the charm.
pub const fn gem_place(gear_slot: u8) -> usize {
    match gear_slot {
        0 => IN_WEAPON,
        5 => IN_CHARM,
        _ => IN_ARMOUR,
    }
}

/// What a gem adds to: one of the six attributes (`MIGHT` .. `FORTUNE`) or one of the bonuses (`B_CRIT` ..).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum GemStat {
    Attribute(usize),
    Bonus(usize),
}
use GemStat::{Attribute as A, Bonus as B};

/// Each kind in a weapon, in armour, in a charm.
pub const GEMS: [[GemStat; 3]; GEM_KINDS] = [
    [A(MIGHT), B(B_THORNS), B(B_SLAYER)],
    [A(FOCUS), B(B_COOLDOWN), B(B_GATHER_SPEED)],
    [B(B_CRIT), A(SWIFT), B(B_GATHER_YIELD)],
    [B(B_AREA), A(VIGOR), B(B_XP)],
    [B(B_COOLDOWN), A(WARD), B(B_REGEN)],
    [B(B_SLAYER), A(FORTUNE), B(B_GATHER_LUCK)],
    [B(B_LEECH), B(B_REGEN), B(B_THORNS)],
];

/// Attribute points of a gem by quality (the first three are what runes of grade I to III gave).
pub const GEM_POINTS: [u16; GEM_TIERS] = [2, 4, 7, 10, 14];
/// What a gem adds to each bonus by quality, in the bonus's own unit (LIFE STEAL and HEALTH REGEN in tenths).
pub const GEM_BONUS: [[u16; GEM_TIERS]; NBONUS] = [
    [1, 2, 3, 4, 6],
    [2, 3, 5, 7, 10],
    [2, 4, 6, 9, 12],
    [1, 2, 3, 4, 6],
    [3, 6, 10, 15, 20],
    [5, 10, 15, 25, 40],
    [1, 2, 3, 4, 6],
    [2, 3, 5, 7, 10],
    [3, 6, 10, 15, 25],
    [5, 10, 15, 25, 40],
    [5, 10, 15, 25, 40],
];
/// A gem of a quality fits only gear of at least this item level (a gem always fits gear of the level it dropped at).
pub const GEM_ITEM_LEVEL: [u8; GEM_TIERS] = [1, 5, 10, 20, 40];

/// What a gem of `kind` and `tier` (1 to 5) adds in a piece worn in `gear_slot`, or None for no such gem.
pub fn gem_effect(kind: u8, tier: u8, gear_slot: u8) -> Option<(GemStat, u16)> {
    let row = GEMS.get(kind as usize)?;
    let t = (tier as usize).checked_sub(1).filter(|t| *t < GEM_TIERS)?;
    let stat = row[gem_place(gear_slot)];
    Some((
        stat,
        match stat {
            GemStat::Attribute(_) => GEM_POINTS[t],
            GemStat::Bonus(b) => GEM_BONUS[b][t],
        },
    ))
}

/// "CHIPPED RUBY", "RUBY", "PERFECT SKULL".
pub fn gem_name(kind: u8, tier: u8) -> String {
    let name = GEM_NAMES.get(kind as usize).copied().unwrap_or("GEM");
    match (tier as usize).checked_sub(1).and_then(|t| GEM_TIER_NAMES.get(t)) {
        Some(q) if !q.is_empty() => format!("{q} {name}"),
        _ => name.to_string(),
    }
}

/// "+7 POWER", "+3% CRIT CHANCE": a number as the stat sheet writes it (LIFE STEAL and HEALTH REGEN, kept in
/// tenths, with a point: five tenths reads as half a percent).
pub fn stat_amount(stat: GemStat, amount: u16) -> String {
    match stat {
        GemStat::Attribute(a) => format!("+{amount} {}", ATTRIBUTES[a % 6].name),
        GemStat::Bonus(b) => {
            let row = &BONUSES[b % NBONUS];
            if row.tenths {
                format!("+{}.{}% {}", amount / 10, amount % 10, row.name)
            } else {
                format!("+{amount}% {}", row.name)
            }
        }
    }
}

/// What a gem does in each place, one line a place: "IN A WEAPON: +7 POWER".
pub fn gem_lines(kind: u8, tier: u8) -> [String; 3] {
    [0u8, 1, 5].map(|slot| match gem_effect(kind, tier, slot) {
        Some((stat, n)) => format!("{}: {}", GEM_PLACES[gem_place(slot)], stat_amount(stat, n)),
        None => String::new(),
    })
}
