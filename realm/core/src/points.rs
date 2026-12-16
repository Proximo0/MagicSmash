//! Rules 2, stat points spent in the field (15 Dec 2026): the hero sheet opens over the field too, and a point
//! earned there is spent at once. A point comes with every class level her banked class XP reaches (a BANK at a
//! waystone or the gate makes XP hers: `Hero::bank`), so a level she carries and has not banked waits for the bank.
//! The server puts a spend in a tick's record; every copy of the field and every follower applies it the same way
//! before that tick's step, so the state stays equal, and the next step tells it (`Event::Points`). Its points go
//! home in her flush. Nothing here draws from `Field::rng`.

use crate::sheet::{class_progress, Sheet};
use crate::Event;
use crate::Field;

/// The six attributes a point can go on.
pub const STATS: u8 = 6;

/// The class level her sheet is worth now: the level she entered with, or the one her banked class XP has reached.
pub fn earned_level(s: &Sheet) -> u8 {
    class_progress(s.class_xp).0.max(s.class_level)
}

/// Points she may spend: one per class level after the first, less those spent.
pub fn unspent_of(s: &Sheet) -> u16 {
    let spent: u32 = s.points.iter().map(|&p| u32::from(p)).sum();
    (u32::from(earned_level(s)).saturating_sub(1).saturating_sub(spent)).min(u32::from(u16::MAX)) as u16
}

impl Field {
    /// Points hero `id` may spend now (0 for a slot nobody holds).
    pub fn unspent(&self, id: u16) -> u16 {
        self.heroes.get(id as usize).filter(|h| h.present).map_or(0, |h| unspent_of(&h.sheet))
    }

    /// Spends `n` of hero `id`'s points on attribute `stat` (`MIGHT` ..): her stats and health follow at once (health
    /// rises by what its top rose), and the next step tells it. Refused (false, nothing changes) for a slot nobody
    /// holds, an attribute past the six, no points, or more than she has.
    pub fn spend_points(&mut self, id: u16, stat: u8, n: u16) -> bool {
        let top = self.top_level();
        let Some(h) = self.heroes.get_mut(id as usize).filter(|h| h.present) else { return false };
        if stat >= STATS || n == 0 || n > unspent_of(&h.sheet) {
            return false;
        }
        h.sheet.points[stat as usize] += n;
        h.stats = h.sheet.stats_top(top);
        let was = h.max_health;
        h.max_health = h.compute_max_health();
        if h.health > 0 {
            h.health = h.health.saturating_add(h.max_health.saturating_sub(was)).min(h.max_health);
        }
        self.points_told.push(Event::Points { hero: id, stat, n });
        true
    }
}
