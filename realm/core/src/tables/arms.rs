//! What a piece of gear is, beyond its rolled lines (29 Dec 2026, Curtis: "better weapons, armor types that show on
//! the character"): every base kind (`realm_loot` base id: slot x 100 + tier x 10 + variant) has a name, an armour
//! weight (CLOTH, LEATHER, MAIL, PLATE) and a small line of its own (its kind's line), the same at every rarity.
//! Weapons and body armour also show on her figure (`crate::wears`).
//!
//! A kind's line is a share of one rolled line of the item's level (`line_points`, in percent): weapons and body
//! armour half a line, the other armour a quarter, charms none. It is not raised by the smith's plus or the rarity:
//! the kind is the base, the lines are the roll.

use super::{FOCUS, FORTUNE, MIGHT, SWIFT, VIGOR, WARD};

/// The gear slots (realm_store `ItemSpec::gear_slot`).
pub const SLOT_WEAPON: u8 = 0;
pub const SLOT_HEAD: u8 = 1;
pub const SLOT_BODY: u8 = 2;
pub const SLOT_HANDS: u8 = 3;
pub const SLOT_FEET: u8 = 4;
pub const SLOT_CHARM: u8 = 5;

/// Armour weights. `NO_WEIGHT` is a weapon or a charm.
pub const CLOTH: u8 = 0;
pub const LEATHER: u8 = 1;
pub const MAIL: u8 = 2;
pub const PLATE: u8 = 3;
pub const WEIGHTS: usize = 4;
pub const NO_WEIGHT: u8 = 255;
pub const WEIGHT_NAMES: [&str; WEIGHTS] = ["CLOTH", "LEATHER", "MAIL", "PLATE"];

/// One base kind: its name, its armour weight and its own line, up to two attributes in percent of a line.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct GearKind {
    pub name: &'static str,
    pub weight: u8,
    pub line: [(usize, u32); 2],
}

const fn k(name: &'static str, weight: u8, a: (usize, u32), b: (usize, u32)) -> GearKind {
    GearKind { name, weight, line: [a, b] }
}
const NONE_LINE: (usize, u32) = (0, 0);

/// Weapon kinds, by variant. The first six are the classes' own and keep their places (stored items name them).
pub const DIRK: u8 = 0;
pub const CLEAVER: u8 = 1;
pub const STAFF: u8 = 2;
pub const LONGBOW: u8 = 3;
pub const CENSER: u8 = 4;
pub const MACE: u8 = 5;
pub const SWORD: u8 = 6;
pub const SPEAR: u8 = 7;
pub const CROSSBOW: u8 = 8;
pub const SCYTHE: u8 = 9;
pub const WEAPON_KINDS: [GearKind; 10] = [
    k("DIRK", NO_WEIGHT, (FOCUS, 30), (FORTUNE, 20)),
    k("CLEAVER", NO_WEIGHT, (MIGHT, 50), NONE_LINE),
    k("STAFF", NO_WEIGHT, (MIGHT, 30), (VIGOR, 20)),
    k("LONGBOW", NO_WEIGHT, (SWIFT, 30), (MIGHT, 20)),
    k("CENSER", NO_WEIGHT, (VIGOR, 30), (FORTUNE, 20)),
    k("MACE", NO_WEIGHT, (MIGHT, 30), (WARD, 20)),
    k("SWORD", NO_WEIGHT, (MIGHT, 25), (FOCUS, 25)),
    k("SPEAR", NO_WEIGHT, (MIGHT, 30), (SWIFT, 20)),
    k("CROSSBOW", NO_WEIGHT, (MIGHT, 40), (FORTUNE, 10)),
    k("SCYTHE", NO_WEIGHT, (MIGHT, 35), (FORTUNE, 15)),
];
/// Helms and hoods, by variant.
pub const HEAD_KINDS: [GearKind; 5] = [
    k("COWL", CLOTH, (FOCUS, 25), NONE_LINE),
    k("HELM", MAIL, (VIGOR, 25), NONE_LINE),
    k("CROWN", CLOTH, (FORTUNE, 25), NONE_LINE),
    k("HOOD", LEATHER, (SWIFT, 25), NONE_LINE),
    k("GREAT HELM", PLATE, (WARD, 25), NONE_LINE),
];
/// Body armour, by variant: one of each weight.
pub const BODY_KINDS: [GearKind; 4] = [
    k("ROBE", CLOTH, (FOCUS, 30), (FORTUNE, 20)),
    k("MAIL", MAIL, (WARD, 30), (VIGOR, 20)),
    k("COAT", LEATHER, (SWIFT, 30), (FOCUS, 20)),
    k("PLATE", PLATE, (WARD, 40), (VIGOR, 10)),
];
pub const HANDS_KINDS: [GearKind; 3] = [
    k("GLOVES", LEATHER, (SWIFT, 25), NONE_LINE),
    k("GAUNTLETS", PLATE, (WARD, 25), NONE_LINE),
    k("WRAPS", CLOTH, (FOCUS, 25), NONE_LINE),
];
pub const FEET_KINDS: [GearKind; 3] = [
    k("BOOTS", LEATHER, (SWIFT, 25), NONE_LINE),
    k("GREAVES", PLATE, (WARD, 25), NONE_LINE),
    k("SANDALS", CLOTH, (FOCUS, 25), NONE_LINE),
];
pub const CHARM_KINDS: [GearKind; 3] = [
    k("TALISMAN", NO_WEIGHT, NONE_LINE, NONE_LINE),
    k("RING", NO_WEIGHT, NONE_LINE, NONE_LINE),
    k("AMULET", NO_WEIGHT, NONE_LINE, NONE_LINE),
];
/// Every slot's kinds, by slot.
pub const GEAR_KINDS: [&[GearKind]; 6] = [&WEAPON_KINDS, &HEAD_KINDS, &BODY_KINDS, &HANDS_KINDS, &FEET_KINDS, &CHARM_KINDS];

/// The kind of a base id (slot x 100 + tier x 10 + variant), or None for a base that is no gear.
pub fn gear_kind(base: u32) -> Option<&'static GearKind> {
    GEAR_KINDS.get((base / 100) as usize)?.get((base % 10) as usize)
}

/// What a kind's own line adds, in hundredths of a point per attribute, to a piece of an item level.
pub fn kind_hundredths(base: u32, item_level: u16) -> [u32; 6] {
    let mut out = [0u32; 6];
    if let Some(g) = gear_kind(base) {
        let points = 1 + item_level as u32 / 4;
        for (stat, pct) in g.line {
            if let Some(o) = out.get_mut(stat) {
                *o += points * pct;
            }
        }
    }
    out
}

/// The weapon kinds each class holds as it fights (its attack's grip: one hand and a shield, a staff, a bow, a pole),
/// by class; the first is what she holds with no weapon or one her grip does not take (the halberdier's halberd is
/// her own and no item's: `OWN_HALBERD`). A kind's place in its class's list is the layer her figure draws
/// (`crate::wears`).
pub const OWN_HALBERD: u8 = 255;
pub const CLASS_ARMS: [&[u8]; 7] = [
    &[DIRK, SWORD, CLEAVER, MACE],
    &[SWORD, CLEAVER, MACE, DIRK],
    &[STAFF, SCYTHE, CENSER],
    &[CROSSBOW, LONGBOW],
    &[CENSER, STAFF, SCYTHE],
    &[MACE, SWORD, CLEAVER],
    &[OWN_HALBERD, SPEAR, SCYTHE],
];
/// The most weapon layers any class has.
pub const MAX_ARMS: usize = 4;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_kind_has_a_name_and_a_fair_line() {
        for (slot, kinds) in GEAR_KINDS.iter().enumerate() {
            assert!(kinds.len() <= 10, "a variant is one digit of the base id");
            for g in kinds.iter() {
                let total: u32 = g.line.iter().map(|l| l.1).sum();
                let want = match slot as u8 {
                    SLOT_WEAPON | SLOT_BODY => 50,
                    SLOT_CHARM => 0,
                    _ => 25,
                };
                assert_eq!(total, want, "{}", g.name);
                assert!(g.line.iter().all(|l| l.0 < 6));
                assert_eq!(g.weight == NO_WEIGHT, slot as u8 == SLOT_WEAPON || slot as u8 == SLOT_CHARM, "{}", g.name);
            }
        }
        let weights: Vec<u8> = BODY_KINDS.iter().map(|g| g.weight).collect();
        assert_eq!(weights.len(), WEIGHTS);
        for w in 0..WEIGHTS as u8 {
            assert!(weights.contains(&w), "a body armour of every weight");
        }
    }

    #[test]
    fn a_kinds_line_grows_with_the_item_level() {
        // A level 40 SWORD: 11 points a line, a quarter of it POWER and a quarter HASTE.
        let sword = 6;
        assert_eq!(gear_kind(sword).map(|g| g.name), Some("SWORD"));
        assert_eq!(kind_hundredths(sword, 40), [275, 275, 0, 0, 0, 0]);
        assert_eq!(kind_hundredths(203, 1), [0, 0, 0, 10, 40, 0], "a level 1 PLATE");
        assert_eq!(kind_hundredths(500, 60), [0; 6], "a charm has no line of its own");
        assert_eq!(kind_hundredths(9_999, 60), [0; 6], "no such base");
        assert_eq!(gear_kind(215).map(|g| g.name), None, "no sixth body armour");
    }

    #[test]
    fn every_class_holds_its_own_first_and_each_kind_once() {
        for arms in CLASS_ARMS {
            assert!(!arms.is_empty() && arms.len() <= MAX_ARMS);
            for (i, a) in arms.iter().enumerate() {
                assert!(*a == OWN_HALBERD || (*a as usize) < WEAPON_KINDS.len());
                assert!(!arms[..i].contains(a));
            }
        }
        // Every weapon kind is held by some class.
        for w in 0..WEAPON_KINDS.len() as u8 {
            assert!(CLASS_ARMS.iter().any(|a| a.contains(&w)), "{}", WEAPON_KINDS[w as usize].name);
        }
    }
}
