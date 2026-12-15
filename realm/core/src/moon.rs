//! The Blood Moon (rules 6, omens): the gateway counts the realm's kills and, at each `MOON_KILLS` more, raises a Blood
//! Moon over every field until a tick of the realm's clock; every copy and follower is told in the same tick record
//! (`Field::set_moon`). While it stands, in a field proper (never a vault or the yard): the horde is born
//! `MOON_LEVEL_UP` over the ground, a pack of the field's kinds comes for each hero on her own beat, and every hero's
//! luck is `MOON_LUCK` more. Ground in the vale (`TAME`) is spared: no pack comes for a hero standing on it and nothing
//! born on it is raised, so a new hero alone at the gate meets the field as it always was.
//!
//! The omen's packs (a moon's and a curse's, `cursed.rs`) are over the horde's target, as the night kinds are, and
//! drawn from a stream of their own (the field's seed, the map's hash, the tick, the hero), never `Field::rng`.
//!
//! Also here: the codec of the omens' state.

use crate::events::Event;
use crate::monster::{ELITE, clutch_offset};
use crate::state::{R, W};
use crate::tables::*;
use crate::terrain::level_at;
use crate::tide::Realm;
use crate::util::{at_angle, mix};
use crate::{CLUTCH_PX, Field, SUB};

/// Monster flag: born of an omen's pack. Such monsters are counted over the horde's target.
pub const OMEN: u8 = 32;

/// The stream of the omens' draws.
const STREAM_OMEN: u64 = 0x4F4D_454E_0000_0000;

impl Field {
    /// Raises the Blood Moon until the realm's clock reaches `until` (the gateway's word, in a tick record). An
    /// `until` no later than the one standing changes nothing, so the word may be said again.
    pub fn set_moon(&mut self, until: u64) {
        self.realm.moon_until = self.realm.moon_until.max(until);
    }

    /// Whether the Blood Moon stands over this field now.
    pub fn moon_on(&self) -> bool {
        self.realm.clock < self.realm.moon_until && self.realm.vault.is_none() && !self.pvp.yard
    }

    /// Ticks until the Blood Moon sets (0: none stands).
    pub fn moon_left(&self) -> u64 {
        if self.moon_on() { self.realm.moon_until - self.realm.clock } else { 0 }
    }

    /// Each tick: the MOON event when it rises over the field or sets.
    pub(crate) fn moon_step(&mut self) {
        let on = self.moon_on();
        if on != self.realm.moon_lit {
            self.realm.moon_lit = on;
            self.events.push(Event::Moon { on, left: self.moon_left().min(u32::MAX as u64) as u32 });
        }
    }

    /// Under the moon, a monster born at (x, y) off the vale is raised `MOON_LEVEL_UP`.
    pub(crate) fn moon_level(&self, level: u8, x: i32, y: i32) -> u8 {
        if self.moon_on() && !self.terrain.in_vale(x, y) { level.saturating_add(MOON_LEVEL_UP).min(CLASS_LEVEL_MAX) } else { level }
    }

    /// Hero `id`'s luck from the omens: the moon's and her curse's.
    pub(crate) fn omen_luck(&self, id: u16) -> i32 {
        (if self.moon_on() { MOON_LUCK } else { 0 }) + if self.cursed(id) > 0 { CURSE_LUCK } else { 0 }
    }

    /// The omens' monsters up now (they are over the horde's target).
    pub(crate) fn omen_alive(&self) -> u32 {
        self.m.hp.iter().zip(self.m.flags.iter()).filter(|&(&hp, &f)| hp > 0 && f & OMEN != 0).count() as u32
    }

    /// The omens' phase, after the horde's births: a pack for each hero whose moon's or curse's beat it is.
    pub(crate) fn phase_omen(&mut self) {
        let moon = self.moon_on();
        let cursed: u32 = self.live.iter().filter(|&&q| self.cursed(q) > 0).count() as u32;
        if self.live.is_empty() || (!moon && cursed == 0) {
            return;
        }
        let cap = if moon { MOON_CAP_PER_HERO * self.live.len() as u32 } else { 0 } + CURSE_CAP * cursed;
        let mut up = self.omen_alive();
        for at in 0..self.live.len() {
            let q = self.live[at];
            let beat = |every: u32| (self.tick + q as u32 * OMEN_STAGGER).is_multiple_of(every);
            let h = &self.heroes[q as usize];
            let by_moon = moon && beat(MOON_EVERY) && !self.terrain.in_vale(h.x, h.y);
            let by_curse = self.cursed(q) > 0 && beat(CURSE_EVERY);
            if !(by_moon || by_curse) || up >= cap {
                continue;
            }
            let (up_by, elite) = if by_curse { (CURSE_LEVEL_UP, 0) } else { (MOON_LEVEL_UP, MOON_ELITE_ONE_IN) };
            up += self.omen_pack(q, up_by, elite);
        }
    }

    /// A pack for hero `q` of the field's kinds, born as the horde is (out of every hero's screen, off walls), `up_by`
    /// over the ground, one member in `elite` ELITE (0: none). How many were born.
    fn omen_pack(&mut self, q: u16, up_by: u8, elite: u64) -> u32 {
        let stream = self.seed ^ self.terrain.hash ^ STREAM_OMEN;
        let (tick, p) = (self.tick as u64, &self.heroes[q as usize]);
        let (hx, hy) = (p.x, p.y);
        let (lo, hi) = if self.terrain.at(hx, hy) & DARK != 0 { (DARK_BIRTH_MIN_PX, DARK_BIRTH_MAX_PX) } else { (BIRTH_MIN_PX, BIRTH_MAX_PX) };
        let spot = (0..OMEN_TRIES).find_map(|t| {
            let r = mix(stream, tick, q as u64, t);
            let (dx, dy) = at_angle((r % 360) as i32, (lo + ((r >> 32) % (hi - lo + 1) as u64) as i32) * SUB);
            self.birth_ok(hx + dx, hy + dy).then_some((hx + dx, hy + dy))
        });
        let Some((x, y)) = spot else { return 0 };
        let row = &FIELDS[self.field as usize];
        let r = mix(stream, tick, q as u64, OMEN_TRIES);
        let kinds = row.first_kind as usize..(row.first_kind + row.kind_count) as usize;
        let total: u32 = KINDS[kinds.clone()].iter().map(|k| k.weight).sum::<u32>().max(1);
        let mut pick = (r % total as u64) as u32;
        let mut kind = kinds.start;
        for k in kinds {
            if pick < KINDS[k].weight {
                kind = k;
                break;
            }
            pick -= KINDS[k].weight;
        }
        let level = level_at(self.field, x, y).saturating_add(up_by).min(CLASS_LEVEL_MAX);
        let mut born = 0;
        for member in 0..(OMEN_PACK * KINDS[kind].clutch as u32) as i32 {
            let (ox, oy) = clutch_offset(member);
            let (mx, my) = (x + ox * CLUTCH_PX * SUB, y + oy * CLUTCH_PX * SUB);
            if (member > 0 && !self.birth_ok(mx, my)) || self.alive >= self.cfg.monsters {
                continue;
            }
            let Some(slot) = self.free.pop() else { break };
            let ranked = elite > 0 && mix(stream, tick, q as u64, OMEN_TRIES + 1 + member as u64).is_multiple_of(elite);
            self.birth(slot as usize, kind as u8, level, OMEN | if ranked { ELITE } else { 0 }, mx, my);
            self.spawned.push(slot);
            born += 1;
        }
        born
    }
}

/// The omens' state: the moon's end and whether it was up, then each curse shrine.
pub(crate) fn put(s: &Realm, w: &mut W) {
    w.u64(s.moon_until);
    w.u8(s.moon_lit as u8);
    for c in &s.curses {
        w.u8(c.state);
        w.u32(c.left);
        w.u16(c.hero);
    }
}

pub(crate) fn get(s: &mut Realm, r: &mut R) -> Option<()> {
    s.moon_until = r.u64()?;
    s.moon_lit = match r.u8()? {
        0 => false,
        1 => true,
        _ => return None,
    };
    for c in s.curses.iter_mut() {
        *c = crate::CurseShrine { state: r.u8()?, left: r.u32()?, hero: r.u16()? };
        if c.state > CURSE_ASLEEP {
            return None;
        }
    }
    Some(())
}
