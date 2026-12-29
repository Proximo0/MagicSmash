//! What a hero wears, as it shows on her figure (29 Dec 2026): the kind of her weapon and the weight of her body
//! armour, packed in `Sheet::wears` by the gateway from her worn items. Nothing in the field's rules reads it: it is
//! only drawn, so it cannot move a field's result, but it is in the sheet (and the field's hash) like her look.
//!
//! The client draws her body, then her armour set's layer (`set_layer`: 0 her class's own outfit, 1..4 CLOTH to
//! PLATE), then her weapon's layer (`weapon_layer`: its place in `CLASS_ARMS` of her class); the finish of her metal
//! is her look's worn tier (`looks::Look::worn`). A PRISMATIC weapon or body armour shimmers.

use crate::tables::{CLASS_ARMS, WEAPON_KINDS, WEIGHTS};

const WEAPON_AT: u32 = 0;
const BODY_AT: u32 = 4;
/// Her weapon or body armour is PRISMATIC.
pub const PRISMATIC: u32 = 1 << 7;
/// The bits `wears` uses.
pub const BITS: u32 = 8;

/// The word: her weapon's kind (`tables::WEAPON_KINDS`, None without one), her body armour's weight (None without).
pub const fn pack(weapon: Option<u8>, body: Option<u8>, prismatic: bool) -> u32 {
    let w = match weapon {
        Some(k) if (k as usize) < WEAPON_KINDS.len() => k as u32 + 1,
        _ => 0,
    };
    let b = match body {
        Some(k) if (k as usize) < WEIGHTS => k as u32 + 1,
        _ => 0,
    };
    w << WEAPON_AT | b << BODY_AT | if prismatic { PRISMATIC } else { 0 }
}

/// Her weapon's kind, if she has one.
pub const fn weapon(wears: u32) -> Option<u8> {
    let w = (wears >> WEAPON_AT) & 15;
    if w == 0 || w as usize > WEAPON_KINDS.len() { None } else { Some(w as u8 - 1) }
}

/// Her body armour's weight, if she wears any.
pub const fn body(wears: u32) -> Option<u8> {
    let b = (wears >> BODY_AT) & 7;
    if b == 0 || b as usize > WEIGHTS { None } else { Some(b as u8 - 1) }
}

/// The weapon layer her figure draws: her weapon's place in her class's `CLASS_ARMS`, 0 (the class's own) when she
/// has none or her class's grip does not take it.
pub fn weapon_layer(class: u8, wears: u32) -> u8 {
    let arms = CLASS_ARMS[class as usize % CLASS_ARMS.len()];
    match weapon(wears) {
        Some(k) => arms.iter().position(|a| *a == k).unwrap_or(0) as u8,
        None => 0,
    }
}

/// The armour layer her figure draws: 0 her class's own outfit, else her body armour's weight + 1.
pub const fn set_layer(wears: u32) -> u8 {
    match body(wears) {
        Some(w) => w + 1,
        None => 0,
    }
}

/// The class whose headgear shows for each armour set (the head tiles each race has: a mage's hood for CLOTH, an
/// archer's hood for LEATHER, a halberdier's kettle hat for MAIL, a knight's great helm for PLATE).
pub const SET_HELM_CLASS: [u8; WEIGHTS] = [2, 3, 6, 1];

/// The class whose headgear her head shows: her own in her class's outfit, else her set's (`SET_HELM_CLASS`).
pub const fn helm_class(class: u8, wears: u32) -> u8 {
    match body(wears) {
        Some(w) => SET_HELM_CLASS[w as usize],
        None => class,
    }
}

/// A `wears` the gateway can have sent: only its bits, each a kind the tables hold.
pub const fn checked(wears: u32) -> u32 {
    pack(weapon(wears), body(wears), wears & PRISMATIC != 0)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::tables::{CLASSES, CROSSBOW, LONGBOW, MAIL, PLATE, SCYTHE, SPEAR, SWORD};

    #[test]
    fn a_word_packs_and_unpacks() {
        assert_eq!(pack(None, None, false), 0, "nothing worn: the class's own");
        for w in 0..WEAPON_KINDS.len() as u8 {
            for b in 0..WEIGHTS as u8 {
                let v = pack(Some(w), Some(b), b == 2);
                assert!(v < 1 << BITS);
                assert_eq!((weapon(v), body(v), v & PRISMATIC != 0), (Some(w), Some(b), b == 2));
                assert_eq!(checked(v), v);
            }
        }
        assert_eq!(pack(Some(99), Some(9), false), 0, "a kind the tables have not is none");
        assert_eq!(checked(0xFFFF_FFFF), PRISMATIC, "bits past the tables are dropped");
    }

    #[test]
    fn the_figure_shows_a_weapon_her_grip_takes() {
        let archer = 3;
        assert_eq!(weapon_layer(archer, pack(Some(LONGBOW), None, false)), 1);
        assert_eq!(weapon_layer(archer, pack(Some(CROSSBOW), None, false)), 0, "her own is the crossbow");
        assert_eq!(weapon_layer(archer, pack(Some(SWORD), None, false)), 0, "a bow's grip takes no sword: she shows her own");
        let halberdier = 6;
        assert_eq!(weapon_layer(halberdier, pack(Some(SPEAR), None, false)), 1);
        assert_eq!(weapon_layer(halberdier, pack(Some(SCYTHE), None, false)), 2);
        assert_eq!(weapon_layer(halberdier, 0), 0, "her halberd");
        for c in 0..CLASSES.len() as u8 {
            for w in 0..WEAPON_KINDS.len() as u8 {
                assert!((weapon_layer(c, pack(Some(w), None, false)) as usize) < CLASS_ARMS[c as usize].len());
            }
        }
        assert_eq!((helm_class(4, 0), helm_class(4, pack(None, Some(PLATE), false))), (4, 1), "a priest in plate wears the great helm");
        assert_eq!((set_layer(0), set_layer(pack(None, Some(MAIL), false)), set_layer(pack(None, Some(PLATE), false))), (0, 3, 4));
    }
}
