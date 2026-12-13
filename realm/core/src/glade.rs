//! Glades (rules 6, peaceful places): pockets of sheltered ground in every field, each a quiet zone of its own (no
//! births, closed to monsters) round a pond of deep water. They are placed by the map generator from the field's
//! seed on a stream of their own, so the rest of the map is laid as it was before them; then they are cleared, their
//! ponds dug, and joined to the gate like every site.

use crate::quiet::{NO_SHRINE, QuietZone};
use crate::tables::*;
use crate::terrain::{Gen, W, cell_xy, idx, inside};
use crate::util::{at_angle, isqrt, rng_next};
use crate::{CELL_SHIFT, FIELD, SUB};

/// A glade: its middle (sub units) and radius (cells), its pond's middle (sub units) and radius (cells).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Glade {
    pub x: i32,
    pub y: i32,
    pub r: i32,
    pub pond: (i32, i32),
    pub pond_r: i32,
}

impl Glade {
    /// Its ground as a quiet zone with no shrine.
    pub(crate) fn zone(&self) -> QuietZone {
        QuietZone { x: self.x, y: self.y, r: self.r, shrine: NO_SHRINE }
    }
    /// The two spots on its pond's west and east shores (sub units): where a hero stands to fish.
    pub fn shores(&self) -> [(i32, i32); 2] {
        let off = (self.pond_r + 1) << CELL_SHIFT;
        [(self.pond.0 - off, self.pond.1), (self.pond.0 + off, self.pond.1)]
    }
    /// The pond's bay: its middle (sub units) and radius (cells). It lies on the pond's north side and leans west
    /// or east by the pond's place.
    pub fn bay(&self) -> ((i32, i32), i32) {
        let (px, py) = cell_xy(self.pond);
        let lean = if (px + py) & 1 == 0 { -1 } else { 1 };
        ((self.pond.0 + (lean << CELL_SHIFT), self.pond.1 - (1 << CELL_SHIFT)), POND_BAY_R)
    }
}

/// The stream of the glades' draws (the generator's own is left as it was).
const STREAM_GLADE: u64 = 0x61AD_E5EE_D000_0000;

fn glade_at(cx: i32, cy: i32) -> Glade {
    let half = 1 << (CELL_SHIFT - 1);
    let at = |x: i32, y: i32| ((x << CELL_SHIFT) + half, (y << CELL_SHIFT) + half);
    let (x, y) = at(cx, cy);
    Glade { x, y, r: GLADE_R, pond: at(cx, cy - POND_OFF), pond_r: POND_R }
}

/// Where the glades lie: the first `GLADE_GATE_MIN_PX` to `GLADE_GATE_MAX_PX` north of the gate, the others one in
/// each ring of `GLADE_RINGS`; each `GLADE_APART` cells from every site, quiet zone and glade before it,
/// `GLADE_RIM` cells inside the field, its pond off the road. `reach` is the ground a hero can walk from the gate:
/// a glade takes ground that is `GLADE_OPEN_PCT` open already for its first `GLADE_OPEN_TRIES` tries, then any
/// whose middle can be walked to for `GLADE_REACH_TRIES` more, then any at all (the map is carved to it). One with
/// no room in `GLADE_TRIES` tries is left out.
pub(crate) fn place_glades(g: &Gen, reach: &[bool], field: u8, seed: u64, gate: (i32, i32), sites: &[(i32, i32)], quiet: &[QuietZone]) -> Vec<Glade> {
    let mut rng = seed ^ STREAM_GLADE ^ ((field as u64) << 40);
    let mut taken: Vec<(i32, i32)> = sites.to_vec();
    taken.extend(quiet.iter().map(|z| cell_xy((z.x, z.y))));
    let edge = GLADE_RIM + GLADE_R;
    // The share (percent) of a glade's disc at a cell that a hero can walk already.
    let open_pct = |cx: i32, cy: i32| -> i32 {
        let (mut open, mut all) = (0, 0);
        for y in cy - GLADE_R..=cy + GLADE_R {
            for x in cx - GLADE_R..=cx + GLADE_R {
                if (x - cx).pow(2) + (y - cy).pow(2) <= GLADE_R * GLADE_R + GLADE_R {
                    all += 1;
                    open += reach[idx(x, y)] as i32;
                }
            }
        }
        open * 100 / all
    };
    let mut out = Vec::new();
    for k in 0..GLADES {
        for tries in 0..GLADE_TRIES {
            let r = rng_next(&mut rng);
            let p = if k == 0 {
                let deg = 270 - GLADE_GATE_SPREAD_DEG + (r % (2 * GLADE_GATE_SPREAD_DEG as u64 + 1)) as i32;
                let far = GLADE_GATE_MIN_PX + ((r >> 16) % (GLADE_GATE_MAX_PX - GLADE_GATE_MIN_PX + 1) as u64) as i32;
                let (dx, dy) = at_angle(deg, far * SUB);
                (gate.0 + dx, gate.1 + dy)
            } else {
                let (lo, hi) = match GLADE_RINGS[k - 1] {
                    RING_MIDDLE => (HEART_PX + 500, MIDDLE_PX - 500),
                    _ => (MIDDLE_PX + 400, LEVEL_RIM_PX - 1_100),
                };
                let span = (hi * 2 + 1) as u64;
                let (dx, dy) = ((r % span) as i32 - hi, ((r >> 24) % span) as i32 - hi);
                let d = isqrt((dx as i64).pow(2) + (dy as i64).pow(2));
                if d < lo as i64 || d > hi as i64 {
                    continue;
                }
                (FIELD / 2 + dx * SUB, FIELD / 2 + dy * SUB)
            };
            let (cx, cy) = cell_xy(p);
            if cx < edge || cy < edge || cx >= W - edge || cy >= W - edge {
                continue;
            }
            if taken.iter().any(|&(x, y)| (x - cx).pow(2) + (y - cy).pow(2) < GLADE_APART * GLADE_APART) {
                continue;
            }
            if (tries < GLADE_OPEN_TRIES && open_pct(cx, cy) < GLADE_OPEN_PCT) || (tries < GLADE_OPEN_TRIES + GLADE_REACH_TRIES && !reach[idx(cx, cy)]) {
                continue;
            }
            // The pond never drowns the road.
            let (px, py) = (cx, cy - POND_OFF);
            let reach = POND_R + 2;
            let road = (-reach..=reach).any(|oy| (-reach..=reach).any(|ox| inside(px + ox, py + oy) && g.map[idx(px + ox, py + oy)] & ROAD != 0));
            if road {
                continue;
            }
            taken.push((cx, cy));
            out.push(glade_at(cx, cy));
            break;
        }
    }
    out
}

/// Digs a glade's pond: deep water `pond_r` cells round its middle and a smaller bay on its north side, leaning
/// west or east by the glade's place. The glade's middle and the pond's two shores stay dry.
pub(crate) fn dig_pond(g: &mut Gen, gl: &Glade) {
    let (px, py) = cell_xy(gl.pond);
    g.disc(px, py, gl.pond_r, WATER, ROAD | DARK);
    let ((bx, by), br) = gl.bay();
    let (bx, by) = cell_xy((bx, by));
    g.disc(bx, by, br, WATER, ROAD | DARK);
}

/// Marks a glade `TAME`: its open cells (they are `QUIET` already: its zone is among the quiet zones), which lose
/// their mire and their dark, and its water, so the client draws the whole of it as one sheltered place.
pub(crate) fn tame_glade(map: &mut [u8], gl: &Glade) {
    let (cx, cy) = cell_xy((gl.x, gl.y));
    for y in (cy - gl.r).max(0)..=(cy + gl.r).min(W - 1) {
        for x in (cx - gl.r).max(0)..=(cx + gl.r).min(W - 1) {
            let (dx, dy) = (x - cx, y - cy);
            if dx * dx + dy * dy > gl.r * gl.r + gl.r {
                continue;
            }
            let c = &mut map[idx(x, y)];
            if *c & WALL == 0 {
                *c = (*c & !(MIRE | DARK)) | TAME;
            } else if *c & WATER == WATER {
                *c |= TAME;
            }
        }
    }
}
