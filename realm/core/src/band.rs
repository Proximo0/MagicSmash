//! The bands (rules 4, the bands): six kinds that come for a hero as the night kinds do (`night.rs` births them from
//! `BAND_ROWS` as from `NIGHTS`), each with a missile (`band_cast.rs`). Here what they do in the move phase: an archer,
//! a brigand and a lantern monk keep their distance and shoot from it, and a brigand lies in wait until a hero
//! comes near. Every rule reads the band's row and the heroes; nothing draws from the field's stream.

use crate::tables::*;
use crate::util::{d2, isqrt};
use crate::{Field, SUB, cell_of, flow::UNREACHED};

/// The band row of a kind, if it is a band's.
pub fn band_row(kind: u8) -> Option<&'static NightRow> {
    BAND_ROWS.get(kind.checked_sub(BAND_FIRST)? as usize)
}

impl Field {
    /// Before the move phase: where every living band monster that keeps a distance or lies in wait stands.
    pub(crate) fn bands_before(&self) -> Vec<(u32, i32, i32)> {
        let m = &self.m;
        let mut out = Vec::new();
        for i in 0..m.hp.len() {
            if m.hp[i] > 0 && m.kind[i] >= BAND_FIRST && band_row(m.kind[i]).is_some_and(|r| r.stand_px > 0 || r.wake_px > 0) {
                out.push((i as u32, m.x[i], m.y[i]));
            }
        }
        out
    }

    /// After the move phase: one whose hero is inside its distance, or one lying in wait with no hero near, is put
    /// back where it stood (it turns and shoots, or waits, instead of walking).
    pub(crate) fn bands_hold(&mut self, before: Vec<(u32, i32, i32)>) {
        for (i, x, y) in before {
            let i = i as usize;
            let Some(row) = band_row(self.m.kind[i]) else { continue };
            if self.m.hp[i] == 0 {
                continue;
            }
            let c = cell_of(x, y);
            if self.terrain.at_cell(c) & QUIET != 0 || self.flow.dist[c] == UNREACHED {
                continue;
            }
            let near = self.heroes.get(self.flow.src[c] as usize).filter(|h| h.alive()).map(|h| isqrt(d2(h.x, h.y, x, y)) / SUB as i64);
            let hold = match near {
                Some(d) => (row.stand_px > 0 && d <= row.stand_px as i64) || (row.wake_px > 0 && d > row.wake_px as i64),
                None => row.wake_px > 0,
            };
            if hold {
                self.m.x[i] = x;
                self.m.y[i] = y;
            }
        }
    }
}
