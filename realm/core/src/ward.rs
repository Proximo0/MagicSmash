//! Safe ground and its neutral ring, for heroes and monsters alike (rules 6, quiet zones). Safe ground is every quiet
//! zone (the entrance at the gate, the intermissions and their shrines, the waystones' wards, the glades) and, while
//! a story encounter is read (`TALE_MET`), a story ward of `TALE_WARD_PX` round the tale. Each has a neutral ring
//! `NEUTRAL_RING` cells wide past its edge. On neutral ground (safe ground or its ring) nobody strikes and nobody is
//! struck: a hero there strikes nothing and no monster's blow, bolt or spell reaches her; a monster there strikes,
//! throws, leaps and casts nothing and no hero's blow reaches it. Bolts stop where they meet the ring. Monsters never
//! walk onto safe ground (a ward pushes out any it finds), chase nobody standing on neutral ground, and one with
//! nobody to chase walks out of a ring rather than wait in it. Nothing here draws a number.

use crate::tables::*;
use crate::util::{d2, isqrt};
use crate::{CELL_SHIFT, Field, SUB};

/// The neutral ring's width in sub units.
const RING: i32 = NEUTRAL_RING << CELL_SHIFT;

impl Field {
    /// The story wards standing now: the spot of every tale being read.
    pub fn wards(&self) -> impl Iterator<Item = (i32, i32)> + '_ {
        self.realm.tales.iter().filter(|t| t.state == TALE_MET).map(|t| (t.x, t.y))
    }

    /// The story ward within `r` (sub units) of a point, if any.
    fn ward_within(&self, x: i32, y: i32, r: i32) -> Option<(i32, i32)> {
        let r = r as i64;
        self.wards().find(|&(wx, wy)| d2(x, y, wx, wy) <= r * r)
    }

    /// Inside a story ward (not its ring).
    pub fn warded(&self, x: i32, y: i32) -> bool {
        self.ward_within(x, y, TALE_WARD_PX * SUB).is_some()
    }

    /// Safe ground: a quiet zone or a story ward.
    pub fn safe_at(&self, x: i32, y: i32) -> bool {
        self.terrain.quiet(x, y) || self.warded(x, y)
    }

    /// Neutral ground: safe ground or its ring. Nobody strikes or is struck there and HEALTH REGEN stops.
    pub fn neutral_at(&self, x: i32, y: i32) -> bool {
        self.terrain.neutral(x, y) || self.ward_within(x, y, TALE_WARD_PX * SUB + RING).is_some()
    }

    /// A monster's step from (x, y) to (nx, ny) that would enter a story ward slides along its edge or stops.
    pub(crate) fn ward_slide(&self, x: i32, y: i32, nx: i32, ny: i32) -> (i32, i32) {
        if !self.warded(nx, ny) || self.warded(x, y) {
            (nx, ny)
        } else if !self.warded(nx, y) {
            (nx, y)
        } else if !self.warded(x, ny) {
            (x, ny)
        } else {
            (x, y)
        }
    }

    /// A monster at (x, y) on neutral ground that is not to stay there: inside a story ward it is pushed out; with
    /// nobody to chase (`idle`) in a ring it walks out, away from the nearest centre. None: it moves as it would.
    pub(crate) fn calm_move(&self, x: i32, y: i32, speed_px_s: i32, idle: bool) -> Option<(i32, i32)> {
        if let Some((wx, wy)) = self.ward_within(x, y, TALE_WARD_PX * SUB + if idle { RING } else { 0 }) {
            return Some(self.push_from(wx, wy, x, y, speed_px_s));
        }
        if !idle || !self.terrain.neutral(x, y) {
            return None;
        }
        let z = self.terrain.quiet.iter().min_by_key(|z| d2(x, y, z.x, z.y) - (((z.r + NEUTRAL_RING) << CELL_SHIFT) as i64).pow(2))?;
        Some(self.push_from(z.x, z.y, x, y, speed_px_s))
    }

    /// One tick away from (cx, cy) at a monster's speed (at least `QUIET_PUSH_PX`), sliding along walls, quiet
    /// zones and wards.
    fn push_from(&self, cx: i32, cy: i32, x: i32, y: i32, speed_px_s: i32) -> (i32, i32) {
        let (dx, mut dy) = ((x - cx) as i64, (y - cy) as i64);
        if dx == 0 && dy == 0 {
            dy = 1;
        }
        let len = isqrt(dx * dx + dy * dy).max(1);
        let go = ((speed_px_s * SUB / TICK_HZ as i32).max(QUIET_PUSH_PX * SUB)) as i64;
        let (nx, ny) = self.terrain.mslide(x, y, x + (dx * go / len) as i32, y + (dy * go / len) as i32);
        self.off_walls(nx, ny)
    }

    /// One tick of a monster leaving a quiet zone: away from the zone's centre at its speed (at least
    /// `QUIET_PUSH_PX`), sliding along walls; when walls hold it, to the nearest open ground outside.
    pub(crate) fn quiet_push(&self, x: i32, y: i32, speed_px_s: i32) -> (i32, i32) {
        let Some(z) = self.terrain.zone_at(x, y) else { return (x, y) };
        let (mut dx, mut dy) = ((x - z.x) as i64, (y - z.y) as i64);
        if dx == 0 && dy == 0 {
            dy = 1;
        }
        let len = isqrt(dx * dx + dy * dy).max(1);
        let go = ((speed_px_s * SUB / TICK_HZ as i32).max(QUIET_PUSH_PX * SUB)) as i64;
        dx = dx * go / len;
        dy = dy * go / len;
        let (nx, ny) = self.terrain.slide(x, y, x + dx as i32, y + dy as i32);
        if (nx, ny) != (x, y) {
            return (nx, ny);
        }
        // Held by walls: the nearest open cell beyond the zone's edge along the way out, else stay.
        let r = ((z.r + 1) << CELL_SHIFT) as i64;
        let (ox, oy) = ((z.x as i64 + (x - z.x) as i64 * r / len.max(1)) as i32, (z.y as i64 + (y - z.y) as i64 * r / len.max(1)) as i32);
        let (px, py) = self.terrain.nearest_open(ox, oy);
        if self.terrain.blocked(px, py) { (x, y) } else { (px, py) }
    }

    /// Damage to every up hero within px of a point (none on neutral ground).
    pub(crate) fn circle_on_heroes(&self, x: i32, y: i32, px: i32, dmg: u32, out: &mut Vec<(u16, u32)>) {
        let r = px * SUB;
        let mut v = Vec::new();
        crate::util::grid_box(&self.hgrid, crate::PCELLS_W, crate::PCELL_SHIFT, x - r, y - r, x + r, y + r, |q| {
            let qh = &self.heroes[q as usize];
            if qh.alive() && d2(qh.x, qh.y, x, y) <= r as i64 * r as i64 && !self.neutral_at(qh.x, qh.y) {
                v.push(q as u16);
            }
        });
        v.sort_unstable();
        out.extend(v.into_iter().map(|q| (q, dmg)));
    }
}
