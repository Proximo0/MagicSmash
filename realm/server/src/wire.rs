//! The hero on the wire: her `Sheet` and her `Outing` as the join record of protocol B carries them, and the
//! two-byte input (rules section 1).
//!
//! Sheet: `u8 class, job, race, class level, gear level`, `6 x u16 points`, `6 x u16 gear`, `NBONUS x u16 bonus`
//! (what her gems add, `realm_core::tables::BONUSES`), `3 x (u8 potion, u8 charges)`, `u32 look`. Outing: `u8 0` (a fresh entry) or `u8 1` and every field in the
//! order of the struct (see `put_outing`).

use crate::{put_u16, put_u32, put_u64, Rd};
use realm_core::tables::{BELT, CLASSES, NBONUS, NFX, RACES};
use realm_core::{Outing, Sheet};

/// Input byte 0 is the direction, skill 1, skill 2, the ultimate and interact; byte 1 the potions.
/// The word is `byte0 | byte1 << 8`, the core's `input`.
pub const fn word_of(byte0: u8, byte1: u8) -> u16 {
    realm_core::input(byte0, byte1)
}

/// The bits of the word a field reads: byte 0, the three potion bits of byte 1, and an emote (bit 7 with its
/// number in bits 0 to 2).
pub const INPUT_BITS: u16 = 0x38FF;

/// Clears the bits rules section 1 says are zero: byte 1 bit 6, and bits 0 to 2 unless bit 7 says they name an
/// emote (they were the card pick until the deck left) or read 1 with bit 7 clear, the ride button
/// (`realm_core::ride::IN_RIDE`).
pub fn clean_input(w: u16) -> u16 {
    if w & realm_core::emote::IN_EMOTE != 0 {
        w & (INPUT_BITS | realm_core::emote::IN_EMOTE | realm_core::IN_PICK)
    } else if realm_core::ride::ride_asked(w) {
        w & (INPUT_BITS | realm_core::IN_PICK)
    } else {
        w & INPUT_BITS
    }
}

pub fn put_sheet(w: &mut Vec<u8>, s: &Sheet) {
    w.extend_from_slice(&[s.class, s.job, s.race, s.class_level, s.gear_level]);
    for v in s.points.iter().chain(s.gear.iter()) {
        put_u16(w, *v);
    }
    for v in s.bonus {
        put_u16(w, v);
    }
    for (p, n) in s.belt {
        w.push(p);
        w.push(n);
    }
    put_u32(w, s.look);
    put_u64(w, s.class_xp);
    w.push(s.picks);
    w.extend_from_slice(&s.gather);
    w.extend_from_slice(&[s.mount, s.pet]);
    put_u16(w, s.walk_pct);
    put_u32(w, s.wears);
}

pub fn read_sheet(r: &mut Rd) -> Option<Sheet> {
    let (class, job, race, class_level, gear_level) = (r.u8()?, r.u8()?, r.u8()?, r.u8()?, r.u8()?);
    if class as usize >= CLASSES.len() || race as usize >= RACES.len() {
        return None;
    }
    let mut points = [0u16; 6];
    let mut gear = [0u16; 6];
    for v in points.iter_mut().chain(gear.iter_mut()) {
        *v = r.u16()?;
    }
    let mut bonus = [0u16; NBONUS];
    for v in bonus.iter_mut() {
        *v = r.u16()?;
    }
    let mut belt = [(0u8, 0u8); BELT];
    for s in belt.iter_mut() {
        *s = (r.u8()?, r.u8()?);
    }
    let look = r.u32()?;
    let class_xp = r.u64()?;
    let picks = r.u8()?;
    if picks > realm_core::tables::PICK_ALT1 | realm_core::tables::PICK_ALT2 {
        return None;
    }
    let gather = [r.u8()?, r.u8()?, r.u8()?, r.u8()?, r.u8()?];
    let (mount, pet) = (r.u8()?, r.u8()?);
    if mount as usize > realm_core::tables::MOUNTS.len() || pet as usize > realm_core::tables::PETS.len() {
        return None;
    }
    let walk_pct = r.u16()?;
    if !(realm_core::tables::WALK_PCT_NORMAL..=realm_core::tables::WALK_PCT_MAX).contains(&walk_pct) {
        return None;
    }
    Some(Sheet { class, job, race, class_level, points, gear, gear_level, bonus, belt, look, class_xp, picks, gather, mount, pet, walk_pct, wears: realm_core::wears::checked(r.u32()?) })
}

pub fn put_outing(w: &mut Vec<u8>, o: &Outing) {
    if *o == Outing::new() {
        w.push(0);
        return;
    }
    w.push(1);
    put_u32(w, o.health.map_or(u32::MAX, |h| h.min(u32::MAX - 1)));
    put_u32(w, o.coin);
    for c in o.cooldowns {
        put_u32(w, c);
    }
    match o.belt {
        Some(b) => {
            w.push(1);
            for (p, n) in b {
                w.push(p);
                w.push(n);
            }
        }
        None => w.push(0),
    }
    for t in o.belt_rest {
        put_u16(w, t);
    }
    w.push(o.phoenix_used as u8);
    for t in o.fx {
        put_u16(w, t);
    }
    w.push(o.waystone);
    w.push(o.marked as u8);
    put_u32(w, o.struck_ago);
    // Rules 7: the class XP she carries, and her gravestone when one stands (its ticks left first; 0: none).
    put_u32(w, o.xp);
    let g = &o.grave;
    put_u32(w, g.left);
    if g.stands() {
        w.push(g.field);
        for v in [g.x as u32, g.y as u32, g.coin, g.xp] {
            put_u32(w, v);
        }
        for (p, n) in g.belt {
            w.push(p);
            w.push(n);
        }
    }
}

pub fn read_outing(r: &mut Rd) -> Option<Outing> {
    if r.u8()? == 0 {
        return Some(Outing::new());
    }
    let mut o = Outing::new();
    let h = r.u32()?;
    o.health = (h != u32::MAX).then_some(h);
    o.coin = r.u32()?;
    for c in o.cooldowns.iter_mut() {
        *c = r.u32()?;
    }
    if r.u8()? == 1 {
        let mut b = [(0u8, 0u8); BELT];
        for s in b.iter_mut() {
            *s = (r.u8()?, r.u8()?);
        }
        o.belt = Some(b);
    }
    for t in o.belt_rest.iter_mut() {
        *t = r.u16()?;
    }
    o.phoenix_used = r.u8()? != 0;
    for t in o.fx.iter_mut() {
        *t = r.u16()?;
    }
    let _ = NFX;
    o.waystone = r.u8()?;
    o.marked = r.u8()? != 0;
    o.struck_ago = r.u32()?;
    o.xp = r.u32()?;
    let left = r.u32()?;
    if left > 0 {
        let g = &mut o.grave;
        g.left = left;
        g.field = r.u8()?;
        (g.x, g.y, g.coin, g.xp) = (r.u32()? as i32, r.u32()? as i32, r.u32()?, r.u32()?);
        for s in g.belt.iter_mut() {
            *s = (r.u8()?, r.u8()?);
        }
    }
    Some(o)
}

#[cfg(test)]
mod tests {
    use super::*;
    use realm_core::tables::*;

    #[test]
    fn a_sheet_and_an_outing_survive_the_wire() {
        for class in 0..8u8 {
            let mut s = Sheet::bench(class, class % 4, 1 + class * 8);
            s.bonus[class as usize % NBONUS] = 7 + class as u16;
            let mut w = Vec::new();
            put_sheet(&mut w, &s);
            let mut r = Rd::new(&w);
            assert_eq!(read_sheet(&mut r), Some(s));
            assert_eq!(r.left(), 0);
        }
        let mut o = Outing::new();
        let mut w = Vec::new();
        put_outing(&mut w, &o);
        assert_eq!(w, [0], "a fresh entry is one byte");
        o.health = Some(77);
        o.coin = 500;
        o.cooldowns = [5, 6, 7];
        o.belt = Some([(P_HEALING, 2), (P_NONE, 0), (P_PHOENIX, 1)]);
        o.fx[2] = 40;
        o.waystone = 3;
        o.struck_ago = 12;
        o.xp = 4_321;
        w.clear();
        put_outing(&mut w, &o);
        let mut r = Rd::new(&w);
        assert_eq!(read_outing(&mut r), Some(o.clone()));
        assert_eq!(r.left(), 0);
        // With her gravestone standing (rules 7).
        o.grave = realm_core::Grave { field: 4, x: -3, y: 1_234_567, left: 17_000, coin: 90, xp: 30, belt: [(P_HEALING, 3), (0, 0), (P_VEIL, 1)], hold: 0 };
        w.clear();
        put_outing(&mut w, &o);
        let mut r = Rd::new(&w);
        assert_eq!(read_outing(&mut r), Some(o));
        assert_eq!(r.left(), 0);
        // Cut short, it fails soft.
        assert!(read_outing(&mut Rd::new(&w[..w.len() - 1])).is_none());
    }

    #[test]
    fn the_input_word_keeps_both_bytes_and_drops_the_spare_bits() {
        let w = word_of(realm_core::IN_SKILL2 as u8 | 3, 0x18);
        assert_eq!(w & realm_core::IN_DIR, 3);
        assert_ne!(w & realm_core::IN_SKILL2, 0);
        assert_eq!(clean_input(w), w);
        assert_eq!(clean_input(0x4000 | 5), 5);
        assert_eq!(clean_input(0xC000 | 0x0700 | 5), 0x8000 | 0x0700 | 5, "an emote keeps its number");
        assert_eq!(clean_input(0x0700), 0, "the bits a card pick had name nothing without an emote");
        assert_eq!(clean_input(0x0100 | 3), 0x0100 | 3, "pick bits of 1 without an emote are the ride button");
        assert_eq!(clean_input(0x3800), 0x3800, "the three potions");
    }
}
