//! The vale (rules 6, the vale): the first field's ground round its gate, where a new hero learns the game at an
//! easy pace. Its open ground is sheltered (`TAME`: no mire, no dark, drawn as a meadow), the horde in it walks
//! slowly and none of it is born an elite or a champion, and four teaching stones stand on the way from the
//! entrance's shrine to the first glade: moving, fighting, the gravestone, gathering. Nothing here draws a number.

use crate::monster::{CHAMPION, ELITE};
use crate::tables::*;
use crate::terrain::{Terrain, W, cell_xy, idx, inside};
use crate::util::d2;
use crate::{CELL_SHIFT, Field, SUB};

/// The teaching stones' lessons, in the order a hero meets them.
pub const LESSON_MOVE: u8 = 0;
pub const LESSON_FIGHT: u8 = 1;
pub const LESSON_GRAVE: u8 = 2;
pub const LESSON_GATHER: u8 = 3;

fn vale_r2() -> i64 {
    let r = VALE_PX as i64 * SUB as i64;
    r * r
}

/// Lays the vale on a finished first field: its open cells within `VALE_PX` of the gate lose their mire and their
/// dark and are sheltered ground. Other fields are left as they are.
pub(crate) fn lay_vale(map: &mut [u8], field: u8, gate: (i32, i32)) {
    if field != VALE_FIELD {
        return;
    }
    let (cx, cy) = cell_xy(gate);
    let rc = VALE_PX / (1 << (CELL_SHIFT - 8)) + 1;
    let half = 1 << (CELL_SHIFT - 1);
    for y in (cy - rc).max(0)..=(cy + rc).min(W - 1) {
        for x in (cx - rc).max(0)..=(cx + rc).min(W - 1) {
            // The same test as `Terrain::in_vale`, at the cell's middle.
            if d2((x << CELL_SHIFT) + half, (y << CELL_SHIFT) + half, gate.0, gate.1) > vale_r2() {
                continue;
            }
            let c = &mut map[idx(x, y)];
            if *c & WALL == 0 {
                *c = (*c & !(MIRE | DARK)) | TAME;
            }
        }
    }
}

impl Terrain {
    /// Is `(x, y)` (sub units) in the vale? Only the first field has one (not its vaults, nor the duel yard).
    #[inline]
    pub fn in_vale(&self, x: i32, y: i32) -> bool {
        self.field == VALE_FIELD && !self.glades.is_empty() && d2(x, y, self.gate.0, self.gate.1) <= vale_r2()
    }

    /// The vale's teaching stones (sub units, and the lesson): beside the entrance's shrine (moving), along the way
    /// to the first glade (fighting, then the gravestone), and on the glade's pond shore (gathering). Each stands
    /// on the nearest open cell to its place. None outside the first field.
    pub fn vale_stones(&self) -> Vec<(i32, i32, u8)> {
        let (Some(g), Some(z)) = (self.glades.first(), self.quiet.first()) else { return Vec::new() };
        if self.field != VALE_FIELD {
            return Vec::new();
        }
        let cell = 1 << CELL_SHIFT;
        let entry = (z.x + VALE_STONE_SIDE * cell, z.y);
        let along = |pct: i64| {
            let mx = entry.0 as i64 + (g.x - entry.0) as i64 * pct / 100;
            let my = entry.1 as i64 + (g.y - entry.1) as i64 * pct / 100;
            (mx as i32, my as i32)
        };
        let shore = g.shores()[0];
        let places = [
            (entry, LESSON_MOVE),
            (along(VALE_STONE_ALONG[0]), LESSON_FIGHT),
            (along(VALE_STONE_ALONG[1]), LESSON_GRAVE),
            ((shore.0, shore.1 + VALE_STONE_SIDE * cell), LESSON_GATHER),
        ];
        places.iter().filter_map(|&(p, lesson)| self.open_near(p).map(|(x, y)| (x, y, lesson))).collect()
    }

    /// The middle of the nearest open cell (no wall, no water) to `p`, within `VALE_STONE_SEEK` cells.
    fn open_near(&self, p: (i32, i32)) -> Option<(i32, i32)> {
        let (cx, cy) = cell_xy(p);
        let half = 1 << (CELL_SHIFT - 1);
        for r in 0..=VALE_STONE_SEEK {
            for dy in -r..=r {
                for dx in -r..=r {
                    if dx.abs().max(dy.abs()) != r {
                        continue;
                    }
                    let (x, y) = (cx + dx, cy + dy);
                    if inside(x, y) && self.map[idx(x, y)] & WALL == 0 {
                        return Some(((x << CELL_SHIFT) + half, (y << CELL_SHIFT) + half));
                    }
                }
            }
        }
        None
    }
}

impl Field {
    /// A monster's pace for one tick (sub units) from its row's px a second: `VALE_SPEED_PCT` of it in the vale.
    #[inline]
    pub(crate) fn pace(&self, speed: u32, x: i32, y: i32) -> i64 {
        let s = speed as i64 * SUB as i64 / TICK_HZ as i64;
        if self.terrain.in_vale(x, y) { s * VALE_SPEED_PCT / 100 } else { s }
    }

    /// A birth's ranks: none in the vale (it keeps the others, a rare's or a boss's).
    #[inline]
    pub(crate) fn vale_ranks(&self, flags: u8, x: i32, y: i32) -> u8 {
        if self.terrain.in_vale(x, y) { flags & !(ELITE | CHAMPION) } else { flags }
    }
}
