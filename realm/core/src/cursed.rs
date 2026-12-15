//! Curse shrines (rules 6, omens): `CURSE_SHRINES` a field, placed from the seed on the finished map (the map and its
//! hash do not change), never on or near safe ground nor in the vale. A hero on her feet who presses interact beside
//! a resting one takes its curse, by her own choice: for `CURSE_TICKS` a pack of the field's kinds comes for her on
//! her own beat (`moon.rs`, the omen's packs) and her luck is `CURSE_LUCK` more, so what she slays drops better. The
//! curse ends when its time runs out, or is lifted when she falls or leaves; then the shrine sleeps `CURSE_REST`.
//! Nothing here draws a number but the placing, on a stream of its own.

use crate::events::Event;
use crate::tables::*;
use crate::terrain::{Terrain, ring_of};
use crate::util::{d2, isqrt, rng_next};
use crate::{CELL_SHIFT, FIELD, Field, IN_INTERACT, SUB};

/// A curse shrine's state (`CURSE_READY`, `CURSE_ON`, `CURSE_ASLEEP`), the ticks left in it, and its cursed hero.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct CurseShrine {
    pub state: u8,
    pub left: u32,
    pub hero: u16,
}

/// Where the curse shrines stand: for each of `CURSE_RINGS`, a random open cell of that ring (its eight neighbours
/// open too), off the vale, `CURSE_CLEAR_CELLS` past every quiet zone's neutral ring and `CURSE_APART_PX` from the
/// sites, chests, camps and shrines before it.
pub(crate) fn place_curse_shrines(t: &Terrain, seed: u64) -> Vec<(i32, i32)> {
    let mut rng = seed ^ t.hash ^ 0xC425_E000_0000_0000 ^ ((t.field as u64) << 40);
    let mut taken: Vec<(i32, i32)> = vec![t.gate, t.heart];
    taken.extend_from_slice(&t.waystones);
    taken.extend_from_slice(&t.altars);
    taken.extend_from_slice(&t.chests);
    taken.extend_from_slice(&t.camps);
    taken.extend(t.nodes.iter().map(|&(x, y, _)| (x, y)));
    let apart = (CURSE_APART_PX * SUB) as i64;
    let cell = 1 << CELL_SHIFT;
    let rim = LEVEL_RIM_PX - 400;
    let mut out = Vec::new();
    for &ring in &CURSE_RINGS {
        let (lo, hi) = match ring {
            RING_HEART => (600, HEART_PX - 200),
            RING_MIDDLE => (HEART_PX + 300, MIDDLE_PX - 300),
            _ => (MIDDLE_PX + 300, rim),
        };
        for _ in 0..CURSE_TRIES {
            let r = rng_next(&mut rng);
            let span = (hi * 2 + 1) as u64;
            let (dx, dy) = ((r % span) as i32 - hi, ((r >> 24) % span) as i32 - hi);
            let d = isqrt((dx as i64).pow(2) + (dy as i64).pow(2));
            if d < lo as i64 || d > hi as i64 {
                continue;
            }
            let (x, y) = (FIELD / 2 + dx * SUB, FIELD / 2 + dy * SUB);
            let open = (-1..=1).all(|oy| (-1..=1).all(|ox| t.at(x + ox * cell, y + oy * cell) & MONSTER_BLOCK == 0));
            let clear = t.quiet.iter().all(|z| {
                let far = ((z.r + NEUTRAL_RING + CURSE_CLEAR_CELLS) * cell) as i64;
                d2(x, y, z.x, z.y) > far * far
            });
            if open && clear && !t.in_vale(x, y) && ring_of(x, y) == ring && taken.iter().all(|&(sx, sy)| d2(x, y, sx, sy) >= apart * apart) {
                taken.push((x, y));
                out.push((x, y));
                break;
            }
        }
    }
    out
}

impl Field {
    /// The curse shrines: (centre in sub units, state).
    pub fn curse_shrines(&self) -> impl Iterator<Item = ((i32, i32), CurseShrine)> + '_ {
        self.terrain.curse_shrines.iter().zip(self.realm.curses.iter()).map(|(&p, &c)| (p, c))
    }

    /// Ticks left of hero `id`'s curse (0: she bears none).
    pub fn cursed(&self, id: u16) -> u32 {
        self.realm.curses.iter().filter(|c| c.state == CURSE_ON && c.hero == id).map(|c| c.left).max().unwrap_or(0)
    }

    /// An up hero, not cursed already, pressing interact (this tick, not held from the last) within `CURSE_PX` of a
    /// resting shrine takes its curse.
    pub(crate) fn touch_curse(&mut self, i: usize, inp: u16, prev: u16) {
        if inp & IN_INTERACT == 0 || prev & IN_INTERACT != 0 || !self.heroes[i].alive() || self.cursed(i as u16) > 0 {
            return;
        }
        let (x, y) = (self.heroes[i].x, self.heroes[i].y);
        let r = (CURSE_PX * SUB) as i64;
        let hit = self.terrain.curse_shrines.iter().position(|&(cx, cy)| d2(x, y, cx, cy) <= r * r);
        if let Some(k) = hit
            && self.realm.curses[k].state == CURSE_READY
        {
            self.realm.curses[k] = CurseShrine { state: CURSE_ON, left: CURSE_TICKS, hero: i as u16 };
            self.events.push(Event::Curse { index: k as u8, state: CURSE_TAKEN, hero: i as u16 });
        }
    }

    /// Each tick: a curse runs down (or is lifted if its hero fell or is gone), a sleeping shrine wakes to rest.
    pub(crate) fn curses_step(&mut self) {
        for k in 0..self.terrain.curse_shrines.len().min(CURSE_SHRINES) {
            let c = self.realm.curses[k];
            match c.state {
                CURSE_ON => {
                    let h = self.heroes.get(c.hero as usize);
                    let gone = h.is_none_or(|h| !h.present || (h.downed == 0 && h.health == 0));
                    let left = c.left.saturating_sub(1);
                    if gone || left == 0 {
                        self.realm.curses[k] = CurseShrine { state: CURSE_ASLEEP, left: CURSE_REST, hero: 0 };
                        self.events.push(Event::Curse { index: k as u8, state: if gone { CURSE_LIFTED } else { CURSE_ENDED }, hero: c.hero });
                    } else {
                        self.realm.curses[k].left = left;
                    }
                }
                CURSE_ASLEEP => {
                    let left = c.left.saturating_sub(1);
                    self.realm.curses[k] = if left == 0 { CurseShrine::default() } else { CurseShrine { left, ..c } };
                }
                _ => {}
            }
        }
    }

    /// Hero slot `id` is emptied: a curse she bore is lifted (the next hero in the slot bears none).
    pub(crate) fn curse_forget(&mut self, id: u16) {
        for c in self.realm.curses.iter_mut().filter(|c| c.state == CURSE_ON && c.hero == id) {
            *c = CurseShrine { state: CURSE_ASLEEP, left: CURSE_REST, hero: 0 };
        }
    }
}
