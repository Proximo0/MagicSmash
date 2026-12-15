//! How a boss walks (rules section 8): straight at the nearest hero while no wall stands between them, else down
//! the horde's flow field (`flow`) round the wall or pillar in the way. Before, a boss only ever went straight and
//! slid along what it met, so a pillar between it and the hero held it where it stood.

use crate::flow::{NEIGHBOURS, UNREACHED};
use crate::tables::*;
use crate::util::{d2, isqrt};
use crate::{CELL_SHIFT, CELLS_W, Field, SUB};

/// Points along the line from a boss to its hero tested for a wall (every eighth of the way).
const LINE_SAMPLES: i32 = 8;

impl Field {
    /// One tick of a boss in monster slot `slot` walking at `speed` px a second toward the nearest hero, stopping
    /// `BOSS_STOP_PX` short of her.
    pub(crate) fn boss_walk(&mut self, slot: usize, speed: u32) {
        let (x, y) = (self.m.x[slot], self.m.y[slot]);
        let mut best: Option<(i64, u16)> = None;
        for &q in &self.live {
            let h = &self.heroes[q as usize];
            let dd = d2(h.x, h.y, x, y);
            if best.is_none_or(|(bd, _)| dd < bd) {
                best = Some((dd, q));
            }
        }
        let Some((dd, q)) = best else { return };
        let len = isqrt(dd);
        let stop = BOSS_STOP_PX as i64 * SUB as i64;
        if len <= stop {
            return;
        }
        let (hx, hy) = (self.heroes[q as usize].x, self.heroes[q as usize].y);
        let step = speed as i64 * SUB as i64 / TICK_HZ as i64;
        let open = (1..LINE_SAMPLES).all(|k| !self.terrain.wall(x + (hx - x) / LINE_SAMPLES * k, y + (hy - y) / LINE_SAMPLES * k));
        let (nx, ny) = match self.boss_flow_cell(x, y) {
            Some((tx, ty)) if !open => {
                let tl = isqrt(d2(tx, ty, x, y)).max(1);
                let step = step.min(tl);
                (x + ((tx - x) as i64 * step / tl) as i32, y + ((ty - y) as i64 * step / tl) as i32)
            }
            _ => {
                let step = step.min(len - stop);
                (x + ((hx - x) as i64 * step / len) as i32, y + ((hy - y) as i64 * step / len) as i32)
            }
        };
        let (nx, ny) = self.terrain.slide(x, y, nx, ny);
        self.m.x[slot] = nx;
        self.m.y[slot] = ny;
    }

    /// The centre of the neighbouring cell nearest a hero down the flow field from a point, without cutting a
    /// corner; None where the flow does not reach (no hero it leads to).
    fn boss_flow_cell(&self, x: i32, y: i32) -> Option<(i32, i32)> {
        let (cx, cy) = (x >> CELL_SHIFT, y >> CELL_SHIFT);
        let here = self.flow.dist.get(cy as usize * CELLS_W + cx as usize).copied().unwrap_or(UNREACHED);
        let mut best: Option<(u16, i32, i32)> = None;
        for (ox, oy) in NEIGHBOURS {
            let (nx, ny) = (cx + ox, cy + oy);
            if nx < 0 || ny < 0 || nx >= CELLS_W as i32 || ny >= CELLS_W as i32 {
                continue;
            }
            let nd = self.flow.dist[ny as usize * CELLS_W + nx as usize];
            if nd == UNREACHED || (here != UNREACHED && nd >= here) || best.is_some_and(|b| nd >= b.0) {
                continue;
            }
            let side_a = self.terrain.at_cell(cy as usize * CELLS_W + nx as usize);
            let side_b = self.terrain.at_cell(ny as usize * CELLS_W + cx as usize);
            if ox != 0 && oy != 0 && (side_a | side_b) & MONSTER_BLOCK != 0 {
                continue;
            }
            best = Some((nd, nx, ny));
        }
        let half = 1 << (CELL_SHIFT - 1);
        best.map(|(_, nx, ny)| ((nx << CELL_SHIFT) + half, (ny << CELL_SHIFT) + half))
    }
}
