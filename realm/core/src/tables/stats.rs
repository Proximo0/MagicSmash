//! The stat sheet (rules section 2): the six attributes a hero spends points on, the bonuses the gems in her gear
//! add (`Sheet::bonus`), and what each one does, in numbers. The core, the gateway and the client read this one
//! table; `tests/tables.rs` checks every note against the constant it quotes.

use super::*;

/// One line of the stat sheet: the name on screen and a short plain note of what a point (or a percent) does.
#[derive(Clone, Copy, Debug)]
pub struct StatRow {
    pub name: &'static str,
    pub note: &'static str,
    /// The number is kept in tenths (LIFE STEAL, HEALTH REGEN): 5 reads as half a percent.
    pub tenths: bool,
    /// The most that counts, in the number's own unit (0: no cap).
    pub cap: u16,
}

/// The six attributes, in the order of `Sheet::points` (`MIGHT` .. `FORTUNE` are the indexes).
pub const ATTRIBUTES: [StatRow; 6] = [
    StatRow { name: "POWER", note: "Each point adds 2% to all damage she deals.", tenths: false, cap: 0 },
    StatRow { name: "HASTE", note: "Each point makes her weapon attack 1% faster.", tenths: false, cap: 0 },
    StatRow { name: "AGILITY", note: "Each point makes her walk 1% faster, up to 40%.", tenths: false, cap: SWIFT_CAP_PCT as u16 },
    StatRow { name: "VITALITY", note: "Each point adds 2% to her health.", tenths: false, cap: 0 },
    StatRow { name: "ARMOUR", note: "Each point takes 1% off the damage she takes, up to 60%.", tenths: false, cap: WARD_CAP_PCT as u16 },
    StatRow { name: "LUCK", note: "Each point adds 3% to coin from kills and 1% to her chance of an item drop.", tenths: false, cap: 0 },
];

/// The attributes' names on screen.
pub const STAT_NAMES: [&str; 6] = [ATTRIBUTES[0].name, ATTRIBUTES[1].name, ATTRIBUTES[2].name, ATTRIBUTES[3].name, ATTRIBUTES[4].name, ATTRIBUTES[5].name];

// ---- bonuses: what gems add beyond the six attributes (`Sheet::bonus`)
/// Percent of her hits that strike for double.
pub const B_CRIT: usize = 0;
/// Tenths of a percent of the damage she deals, healed.
pub const B_LEECH: usize = 1;
/// Percent added to the size of her attacks and zones.
pub const B_AREA: usize = 2;
/// Percent taken off her skills' cooldowns.
pub const B_COOLDOWN: usize = 3;
/// Percent more damage to ELITES, CHAMPIONS and bosses.
pub const B_SLAYER: usize = 4;
/// Percent of contact damage returned to the monster that struck her.
pub const B_THORNS: usize = 5;
/// Tenths of a percent of her health regained a second.
pub const B_REGEN: usize = 6;
/// Percent more class XP from kills.
pub const B_XP: usize = 7;
/// Percent faster work at a vein, a seam or a herb patch.
pub const B_GATHER_SPEED: usize = 8;
/// Percent more embers and materials from a node.
pub const B_GATHER_YIELD: usize = 9;
/// Percent added to the chance of a node's rare find (a vein's gem, a second draught).
pub const B_GATHER_LUCK: usize = 10;
pub const NBONUS: usize = 11;

/// A second of LIFE STEAL heals at most this percent of her health.
pub const LEECH_CAP_PCT: u32 = 2;
/// Every hero regains this of her health a second, in tenths of a percent, whatever she wears; HEALTH REGEN adds to
/// it. With the per-field deck gone (13 Dec 2026) this is where its TEMPERANCE went: without it a party of a
/// field's bottom level no longer held the Moon Marsh's middle ring (rules_built.md).
pub const HERO_REGEN_TENTHS: u32 = 10;

pub const BONUSES: [StatRow; NBONUS] = [
    StatRow { name: "CRIT CHANCE", note: "That share of her hits strike for double damage. At most 50%.", tenths: false, cap: 50 },
    StatRow { name: "LIFE STEAL", note: "She heals that share of the damage she deals, at most 2% of her health a second. At most 5%.", tenths: true, cap: 50 },
    StatRow { name: "AREA", note: "Her attacks and the ground her skills cover are that much larger. At most 100%.", tenths: false, cap: 100 },
    StatRow { name: "COOLDOWN", note: "Her skills are ready that much sooner. At most 50%.", tenths: false, cap: 50 },
    StatRow { name: "ELITE DAMAGE", note: "She deals that much more to ELITES, CHAMPIONS and bosses. At most 200%.", tenths: false, cap: 200 },
    StatRow { name: "THORNS", note: "A monster that strikes her takes that share of its blow back. At most 300%.", tenths: false, cap: 300 },
    StatRow { name: "HEALTH REGEN", note: "She regains that share of her health every second, on top of the 1% every hero regains. At most 3%.", tenths: true, cap: 30 },
    StatRow { name: "XP GAIN", note: "Kills pay her that much more class XP. At most 50%.", tenths: false, cap: 50 },
    StatRow { name: "GATHER SPEED", note: "She works a vein, a seam or a herb patch that much faster. At most 75%.", tenths: false, cap: 75 },
    StatRow { name: "GATHER YIELD", note: "A node gives her that much more embers or material. At most 200%.", tenths: false, cap: 200 },
    StatRow { name: "GATHER LUCK", note: "A node's rare find (a vein's gem, a second draught) is that much likelier. At most 100%.", tenths: false, cap: 100 },
];

/// A bonus under its cap.
pub fn capped(bonus: usize, value: u32) -> u32 {
    value.min(BONUSES[bonus].cap as u32)
}
