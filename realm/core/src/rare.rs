//! Named rares (rules 6, things to find): one roams each ring of a field at a time. The first is born
//! `RARE_FIRST` after the field opens, the next `RARE_EVERY` after one dies, off every hero's screen on open ground of
//! its ring: a monster of the field's kinds, `RARE | CHAMPION`, `RARE_HEALTH_MUL` health, never recycled. Its death
//! pays the heroes who shared in it a sure chest (`R_NAMED_RARE`) as well as a champion's draw and loot.
//!
//! It stands dormant on its ground until a hero comes within `RARE_WAKE_PX`, then fights like any monster.
//!
//! State: `Realm::rares[ring]` reuses `Chest`: `state` 1 while one is up (`left` is its slot), 0 while waiting
//! (`left` is the ticks until the next).

use crate::chest::Chest;
use crate::monster::{CHAMPION, RARE};
use crate::tables::*;
use crate::terrain::{level_at, ring_of};
use crate::util::{isqrt, rng_next};
use crate::{FIELD, Field, SUB};

pub const RARE_UP: u8 = 1;

/// A named rare's name: from its kind and ring.
pub fn rare_name(kind: u8, ring: u8) -> String {
    let first = RARE_NAMES[(kind as usize * 5 + ring as usize) % RARE_NAMES.len()];
    format!("{first} THE {}", KINDS[kind as usize].name.to_uppercase())
}

impl Field {
    /// The rares up now: (ring, slot).
    pub fn rares(&self) -> impl Iterator<Item = (u8, u32)> + '_ {
        self.realm.rares.iter().enumerate().filter(|(_, r)| r.state == RARE_UP).map(|(k, r)| (k as u8, r.left))
    }

    /// Each tick (a field, not a vault or the yard): a ring whose wait is over gets its rare; a rare whose slot was
    /// emptied some other way is forgotten and waited for again.
    pub(crate) fn rares_step(&mut self) {
        if self.realm.vault.is_some() || self.pvp.yard || !self.births {
            return;
        }
        for k in 0..3 {
            let r = self.realm.rares[k];
            if r.state == RARE_UP {
                let s = r.left as usize;
                if s >= self.m.hp.len() || self.m.hp[s] == 0 || self.m.flags[s] & RARE == 0 {
                    self.realm.rares[k] = Chest { state: 0, left: RARE_EVERY };
                } else if !self.hero_within(self.m.x[s], self.m.y[s], RARE_WAKE_PX) {
                    // Dormant (held still) until a hero comes near: it keeps its ground, it does not hunt.
                    self.m.stun[s] = self.m.stun[s].max(2);
                }
                continue;
            }
            if r.left > 0 {
                self.realm.rares[k].left -= 1;
                continue;
            }
            if let Some(slot) = self.rare_birth(k as u8) {
                self.realm.rares[k] = Chest { state: RARE_UP, left: slot };
            }
        }
    }

    /// A rare's birth in ring `ring`, or None (no room this tick, no free slot, nobody here).
    fn rare_birth(&mut self, ring: u8) -> Option<u32> {
        if self.live.is_empty() || self.free.is_empty() {
            return None;
        }
        let (lo, hi) = match ring {
            RING_HEART => (600, HEART_PX - 200),
            RING_MIDDLE => (HEART_PX + 300, MIDDLE_PX - 300),
            _ => (MIDDLE_PX + 300, LEVEL_RIM_PX - 400),
        };
        for _ in 0..RARE_TRIES {
            let r = rng_next(&mut self.rng);
            let span = (hi * 2 + 1) as u64;
            let (dx, dy) = ((r % span) as i32 - hi, ((r >> 24) % span) as i32 - hi);
            let d = isqrt((dx as i64).pow(2) + (dy as i64).pow(2));
            let (x, y) = (FIELD / 2 + dx * SUB, FIELD / 2 + dy * SUB);
            if d < lo as i64 || d > hi as i64 || ring_of(x, y) != ring || self.terrain.quiet(x, y) || !self.birth_ok(x, y) {
                continue;
            }
            let row = &FIELDS[self.field as usize];
            let kind = row.first_kind + ((r >> 48) % row.kind_count as u64) as u8;
            let level = level_at(self.field, x, y).saturating_add(RARE_LEVEL_UP).min(CLASS_LEVEL_MAX);
            let slot = self.free.pop()?;
            self.birth(slot as usize, kind, level, RARE | CHAMPION, x, y);
            // Dormant from its first tick (it is born off every screen: nobody is near).
            self.m.stun[slot as usize] = 2;
            self.spawned.push(slot);
            return Some(slot);
        }
        None
    }

    fn hero_within(&self, x: i32, y: i32, px: i32) -> bool {
        let r = (px * SUB) as i64;
        self.live.iter().any(|&q| crate::util::d2(self.heroes[q as usize].x, self.heroes[q as usize].y, x, y) <= r * r)
    }

    /// A rare died in slot `slot`: its ring waits again, and the heroes who shared in it are paid its chest.
    pub(crate) fn rare_dead(&mut self, slot: u32, level: u8, credited: &[u16]) {
        if let Some(k) = self.realm.rares.iter().position(|r| r.state == RARE_UP && r.left == slot) {
            self.realm.rares[k] = Chest { state: 0, left: RARE_EVERY };
        }
        let list: Vec<(u16, u32)> = credited.iter().map(|&q| (q, 1)).collect();
        if !list.is_empty() {
            self.pay(R_NAMED_RARE, self.field, level, 0, list, crate::tide::coin_at(COIN_NAMED_RARE, level), usize::MAX);
        }
    }
}
