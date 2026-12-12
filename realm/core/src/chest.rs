//! Cursed chests (rules 6, things to find): five a field, placed from the seed on the finished map (the map and its
//! hash do not change). Interact beside a shut one and it wakes: for `CHEST_SURGE` a surge of extra monsters is born
//! round it; the heroes still up near it when the curse ends open it (a REWARD of `R_CURSED_CHEST`). Then it rests.

use crate::events::Event;
use crate::tables::*;
use crate::terrain::{Terrain, level_at, ring_of};
use crate::util::{d2, isqrt, rng_next};
use crate::{CELL_SHIFT, FIELD, Field, IN_INTERACT, SUB};

/// A chest's state (`CHEST_SHUT`, `CHEST_WAKING`, `CHEST_SPENT`) and the ticks left in it.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Chest {
    pub state: u8,
    pub left: u32,
}

/// Where the chests stand: for each of `CHEST_RINGS`, a random open cell of that ring (its eight neighbours open too,
/// not quiet) `CHEST_APART_PX` from the sites, the quiet zones and the chests before it. A chest with no room in
/// `CHEST_TRIES` tries is left out.
pub(crate) fn place_chests(t: &Terrain, seed: u64) -> Vec<(i32, i32)> {
    let mut rng = seed ^ 0xC4E5_7000_0000_0000 ^ ((t.field as u64) << 40);
    let mut taken: Vec<(i32, i32)> = vec![t.gate, t.heart];
    taken.extend_from_slice(&t.waystones);
    taken.extend_from_slice(&t.altars);
    taken.extend(t.quiet.iter().map(|z| (z.x, z.y)));
    let apart = (CHEST_APART_PX * SUB) as i64;
    let rim = LEVEL_RIM_PX - 400;
    let mut out = Vec::new();
    for &ring in &CHEST_RINGS {
        let (lo, hi) = match ring {
            RING_HEART => (600, HEART_PX - 200),
            RING_MIDDLE => (HEART_PX + 300, MIDDLE_PX - 300),
            _ => (MIDDLE_PX + 300, rim),
        };
        for _ in 0..CHEST_TRIES {
            let r = rng_next(&mut rng);
            let span = (hi * 2 + 1) as u64;
            let (dx, dy) = ((r % span) as i32 - hi, ((r >> 24) % span) as i32 - hi);
            let d = isqrt((dx as i64).pow(2) + (dy as i64).pow(2));
            if d < lo as i64 || d > hi as i64 {
                continue;
            }
            let (x, y) = (FIELD / 2 + dx * SUB, FIELD / 2 + dy * SUB);
            let cell = 1 << CELL_SHIFT;
            let open = (-1..=1).all(|oy| (-1..=1).all(|ox| t.at(x + ox * cell, y + oy * cell) & MONSTER_BLOCK == 0));
            if open && ring_of(x, y) == ring && taken.iter().all(|&(sx, sy)| d2(x, y, sx, sy) >= apart * apart) {
                taken.push((x, y));
                out.push((x, y));
                break;
            }
        }
    }
    out
}

impl Field {
    /// The chests: (centre in sub units, state, ticks left in it).
    pub fn chests(&self) -> impl Iterator<Item = ((i32, i32), Chest)> + '_ {
        self.terrain.chests.iter().zip(self.realm.chests.iter()).map(|(&p, &c)| (p, c))
    }

    /// An up hero pressing interact within `CHEST_PX` of a shut chest wakes it.
    pub(crate) fn touch_chest(&mut self, i: usize, inp: u16) {
        if inp & IN_INTERACT == 0 || !self.heroes[i].alive() {
            return;
        }
        let (x, y) = (self.heroes[i].x, self.heroes[i].y);
        let r = (CHEST_PX * SUB) as i64;
        let hit = self.terrain.chests.iter().position(|&(cx, cy)| d2(x, y, cx, cy) <= r * r);
        if let Some(k) = hit
            && self.realm.chests[k].state == CHEST_SHUT
        {
            self.realm.chests[k] = Chest { state: CHEST_WAKING, left: CHEST_SURGE };
            self.events.push(Event::Chest { index: k as u8, state: CHEST_WOKE, hero: i as u16 });
        }
    }

    /// Each tick: a waking chest's curse runs down and, at its end, opens for the heroes up near it (or is lost);
    /// a spent one rests until it is shut again.
    pub(crate) fn chests_step(&mut self) {
        for k in 0..self.terrain.chests.len().min(CHESTS) {
            let c = &mut self.realm.chests[k];
            if c.state == CHEST_SHUT {
                continue;
            }
            c.left = c.left.saturating_sub(1);
            if c.left > 0 {
                continue;
            }
            if c.state == CHEST_SPENT {
                c.state = CHEST_SHUT;
                continue;
            }
            *c = Chest { state: CHEST_SPENT, left: CHEST_REST };
            let (x, y) = self.terrain.chests[k];
            let r = (CHEST_NEAR_PX * SUB) as i64;
            let list: Vec<(u16, u32)> =
                self.heroes.iter().enumerate().filter(|(_, h)| h.alive() && d2(h.x, h.y, x, y) <= r * r).map(|(q, _)| (q as u16, 1)).collect();
            let opened = !list.is_empty();
            if opened {
                let level = level_at(self.field, x, y);
                self.pay(R_CURSED_CHEST, self.field, level, 0, list, crate::tide::coin_at(COIN_CURSED_CHEST, level), usize::MAX);
            }
            self.events.push(Event::Chest { index: k as u8, state: if opened { CHEST_OPENED } else { CHEST_LOST }, hero: u16::MAX });
        }
    }

    /// The waking chest births go round (the first), if any.
    pub(crate) fn chest_waking(&self) -> Option<(i32, i32)> {
        self.chests().find(|(_, c)| c.state == CHEST_WAKING).map(|(p, _)| p)
    }

    /// How many chests are waking (each adds `CHEST_SURGE_EXTRA` to the density target).
    pub(crate) fn chests_waking(&self) -> u32 {
        self.chests().filter(|(_, c)| c.state == CHEST_WAKING).count() as u32
    }
}
