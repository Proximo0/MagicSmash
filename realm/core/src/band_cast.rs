//! The bands' missiles (rules 4, the bands): arrows and the volley, thrown axes, bombs, wisps and the fire line.
//! Each warns first as the old spells do: an archer draws along a line, an axe and a bomb mark where they will
//! land, a lantern monk calls its wisps in a ring before they fly, and a fire line glows along the ground before it
//! runs. They are spells (`cast.rs`) with stages of their own, begun on the caster's beat by `spells_begin`, never
//! from the field's stream.
//!
//! Stages: DRAW then ARROW (one, or a fan of them) then THUD; AXE then STUCK; BOMB then FUSE then BOOM; CALL then
//! WISP (two) then SPARK; FLINE then FLAME; RAISE then SHARD (a fan) then SPARK; PAIM then PBOLT then SPARK, and
//! VENOM on the hero a poison bolt struck (it goes with her and bites until it runs out).

use crate::cast::{S_SPARK, Spell};
use crate::monster::{CHAMPION, ELITE, RARE};
use crate::tables::*;
use crate::util::{Q14, d2, grid_box, isqrt, pct, rotate, sin_q14};
use crate::{FIELD, Field, PCELL_SHIFT, PCELLS_W, SUB};

pub const S_DRAW: u8 = 8;
pub const S_ARROW: u8 = 9;
pub const S_THUD: u8 = 10;
pub const S_AXE: u8 = 11;
pub const S_STUCK: u8 = 12;
pub const S_BOMB: u8 = 13;
pub const S_FUSE: u8 = 14;
pub const S_BOOM: u8 = 15;
pub const S_CALL: u8 = 16;
pub const S_WISP: u8 = 17;
pub const S_FLINE: u8 = 18;
pub const S_FLAME: u8 = 19;
pub const S_RAISE: u8 = 20;
pub const S_SHARD: u8 = 21;
pub const S_PAIM: u8 = 22;
pub const S_PBOLT: u8 = 23;
pub const S_VENOM: u8 = 24;
/// The last stage a spell can be in.
pub const S_LAST: u8 = S_VENOM;

/// A step of `px_s` px a second along (dx, dy), in sub-pixels a tick.
fn step_along(dx: i64, dy: i64, px_s: i32) -> (i32, i32) {
    let len = isqrt(dx * dx + dy * dy).max(1);
    let v = (px_s * SUB / TICK_HZ as i32) as i64;
    ((dx * v / len) as i32, (dy * v / len) as i32)
}

/// The spell row of the caster's kind.
fn row_of(s: &Spell) -> &'static SpellRow {
    &SPELLS[KINDS[s.kind as usize].cast as usize]
}

/// A band spell's danger circle (centre, px) for the bots: where an axe or a bomb will land, a burning fuse.
pub(crate) fn band_danger(s: &Spell) -> Option<(i32, i32, i32)> {
    match s.what {
        S_AXE => Some((s.tx, s.ty, SPELLS[CAST_AXE as usize].px)),
        S_BOMB => Some((s.tx, s.ty, SPELLS[CAST_BOMB as usize].px)),
        S_FUSE => Some((s.x, s.y, SPELLS[CAST_BOMB as usize].px)),
        _ => None,
    }
}

/// Cast less than `CAST_GAP` ticks ago (see `Spell::fresh`).
pub(crate) fn band_fresh(s: &Spell) -> bool {
    let run = s.total.saturating_sub(s.left);
    match s.what {
        S_DRAW | S_AXE | S_BOMB | S_CALL | S_FLINE | S_RAISE | S_PAIM => run < CAST_GAP,
        S_ARROW | S_SHARD | S_PBOLT => run + row_of(s).warn < CAST_GAP,
        _ => false,
    }
}

/// Whether a caster stands still while this stage runs (an archer drawing, a monk calling, a colossus raising fire,
/// a wraith raising its shards, a plague doctor aiming).
pub(crate) fn band_holds(what: u8) -> bool {
    matches!(what, S_DRAW | S_CALL | S_FLINE | S_RAISE | S_PAIM)
}

/// A band spell begun at a hero at (hx, hy) by a caster at (x, y), `far` apart (sub-pixels), from the shared
/// start `s`; None when it cannot be cast from here (a wall in the way of an arrow).
pub(crate) fn band_begin(f: &Field, spell: u8, s: Spell, hx: i32, hy: i32, far: i64, high: bool) -> Option<Spell> {
    let (x, y) = (s.x, s.y);
    let (dx, dy) = ((hx - x) as i64, (hy - y) as i64);
    let len = far.max(1);
    let line = |reach: i32| (x + (dx * (reach * SUB) as i64 / len) as i32, y + (dy * (reach * SUB) as i64 / len) as i32);
    match spell {
        CAST_ARROW | CAST_VOLLEY | CAST_SHARDS | CAST_POISON => {
            if !high && (1..8).any(|k| f.terrain.wall(x + (dx * k / 8) as i32, y + (dy * k / 8) as i32)) {
                return None;
            }
            let (what, reach) = match spell {
                CAST_SHARDS => (S_RAISE, SHARD_REACH_PX),
                CAST_POISON => (S_PAIM, POISON_REACH_PX),
                _ => (S_DRAW, ARROW_REACH_PX),
            };
            let (tx, ty) = line(reach);
            Some(Spell { what, tx, ty, ..s })
        }
        CAST_AXE => Some(Spell { what: S_AXE, tx: hx, ty: hy, ..s }),
        CAST_BOMB => Some(Spell { what: S_BOMB, tx: hx, ty: hy, ..s }),
        CAST_WISP => Some(Spell { what: S_CALL, tx: hx, ty: hy, ..s }),
        CAST_FIRE => {
            let (tx, ty) = line(FIRE_LINE_PX);
            Some(Spell { what: S_FLINE, tx: tx.clamp(0, FIELD - 1), ty: ty.clamp(0, FIELD - 1), ..s })
        }
        _ => None,
    }
}

impl Field {
    /// One tick of a band spell `s` (its `left` already counted down); new spells it sends (the rest of a volley,
    /// the wisps) go to `born`, heroes struck to `out`.
    pub(crate) fn band_step(&mut self, mut s: Spell, high: bool, born: &mut Vec<Spell>, out: &mut Vec<(u16, u32)>) -> Spell {
        match s.what {
            S_DRAW | S_RAISE | S_PAIM if s.left == 0 => {
                let picked = self.m.flags[s.who as usize] & (ELITE | CHAMPION | RARE) != 0;
                // (what flies, how many, degrees apart, px/s, px far)
                let (what, n, spread, speed, reach) = match (s.what, KINDS[s.kind as usize].cast) {
                    (S_RAISE, _) => (S_SHARD, if picked { SHARDS_ELITE } else { SHARDS }, SHARD_SPREAD_DEG, SHARD_SPEED_PX_S, SHARD_REACH_PX),
                    (S_PAIM, _) => (S_PBOLT, 1, 0, POISON_SPEED_PX_S, POISON_REACH_PX),
                    (_, CAST_VOLLEY) => (S_ARROW, if picked { VOLLEY_ELITE_ARROWS } else { VOLLEY_ARROWS }, VOLLEY_SPREAD_DEG, ARROW_SPEED_PX_S, ARROW_REACH_PX),
                    _ => (S_ARROW, 1, 0, ARROW_SPEED_PX_S, ARROW_REACH_PX),
                };
                let (dx, dy) = ((s.tx - s.x) as i64, (s.ty - s.y) as i64);
                let life = (reach * TICK_HZ as i32 / speed).max(1) as u16;
                let mut first = None;
                // The middle one first, then the pairs outward.
                for k in 0..n {
                    let side = if k % 2 == 1 { 1 } else { -1 };
                    let deg = ((k + 1) / 2) * spread * side;
                    let (rx, ry) = rotate(dx as i32 / SUB, dy as i32 / SUB, deg);
                    let (sx, sy) = step_along(rx as i64, ry as i64, speed);
                    let a = Spell { what, tx: sx, ty: sy, left: life, total: life, ..s };
                    if first.is_none() {
                        first = Some(a);
                    } else {
                        born.push(a);
                    }
                }
                s = first.unwrap_or(s);
            }
            S_ARROW | S_WISP | S_SHARD | S_PBOLT => {
                if s.what == S_WISP {
                    // Turns toward its hero, a few degrees a tick at most: a hero who keeps moving across its way
                    // outruns it.
                    if let Some(h) = self.heroes.get(s.hero as usize).filter(|h| h.alive()) {
                        let (want_x, want_y) = step_along((h.x - s.x) as i64, (h.y - s.y) as i64, WISP_SPEED_PX_S);
                        let cross = s.tx as i64 * want_y as i64 - s.ty as i64 * want_x as i64;
                        let dot = s.tx as i64 * want_x as i64 + s.ty as i64 * want_y as i64;
                        // Within a turn of her way: straight at her (no swaying either side of it).
                        let norm = isqrt(s.tx as i64 * s.tx as i64 + s.ty as i64 * s.ty as i64) * isqrt(want_x as i64 * want_x as i64 + want_y as i64 * want_y as i64);
                        if dot > 0 && cross.abs() * Q14 <= sin_q14(WISP_TURN_DEG) * norm {
                            (s.tx, s.ty) = (want_x, want_y);
                        } else if cross != 0 || dot < 0 {
                            let (rx, ry) = rotate(s.tx, s.ty, if cross >= 0 { WISP_TURN_DEG } else { -WISP_TURN_DEG });
                            (s.tx, s.ty) = step_along(rx as i64, ry as i64, WISP_SPEED_PX_S);
                        }
                    }
                }
                let (nx, ny) = (s.x + s.tx, s.y + s.ty);
                let off = nx < 0 || ny < 0 || nx >= FIELD || ny >= FIELD;
                // Wisps drift through walls; arrows, shards and poison bolts stop at them (but on high ground).
                let wall = s.what != S_WISP && !high && !off && self.terrain.wall(nx, ny);
                let mut end = off || wall || self.neutral_at(nx, ny);
                let mut struck = false;
                if !end {
                    (s.x, s.y) = (nx, ny);
                    let r = row_of(&s).px * SUB;
                    let mut hit: Option<u32> = None;
                    grid_box(&self.hgrid, PCELLS_W, PCELL_SHIFT, nx - r, ny - r, nx + r, ny + r, |q| {
                        let qh = &self.heroes[q as usize];
                        if qh.alive() && d2(qh.x, qh.y, nx, ny) <= r as i64 * r as i64 && !self.neutral_at(qh.x, qh.y) && hit.is_none_or(|b| q < b) {
                            hit = Some(q);
                        }
                    });
                    if let Some(q) = hit {
                        out.push((q as u16, s.dmg));
                        (end, struck) = (true, true);
                        if s.what == S_PBOLT {
                            self.poison(s, q as u16, born);
                        }
                    }
                }
                if end || s.left == 0 {
                    // An arrow that missed sticks in the ground (or the wall) where it stopped.
                    s = if s.what == S_ARROW && !off && !struck {
                        Spell { what: S_THUD, left: THUD_TICKS, total: THUD_TICKS, ..s }
                    } else {
                        Spell { what: S_SPARK, tx: 0, ty: 0, left: SPARK_TICKS, total: SPARK_TICKS, ..s }
                    };
                }
            }
            S_AXE if s.left == 0 => {
                self.circle_on_heroes(s.tx, s.ty, SPELLS[CAST_AXE as usize].px, s.dmg, out);
                s = Spell { what: S_STUCK, x: s.tx, y: s.ty, tx: s.x, ty: s.y, left: AXE_STUCK_TICKS, total: AXE_STUCK_TICKS, ..s };
            }
            S_BOMB if s.left == 0 => {
                s = Spell { what: S_FUSE, x: s.tx, y: s.ty, tx: s.x, ty: s.y, left: FUSE_TICKS, total: FUSE_TICKS, ..s };
            }
            S_FUSE if s.left == 0 => {
                self.circle_on_heroes(s.x, s.y, SPELLS[CAST_BOMB as usize].px, s.dmg, out);
                s = Spell { what: S_BOOM, left: BOOM_TICKS, total: BOOM_TICKS, ..s };
            }
            S_CALL if s.left == 0 => {
                let (dx, dy) = ((s.tx - s.x) / SUB, (s.ty - s.y) / SUB);
                let mut first = None;
                for k in 0..WISPS {
                    // Out to either side of the line to her, then they turn in.
                    let (rx, ry) = rotate(dx, dy, if k % 2 == 0 { 50 } else { -50 });
                    let (sx, sy) = step_along(rx as i64, ry as i64, WISP_SPEED_PX_S);
                    let w = Spell { what: S_WISP, tx: sx, ty: sy, left: WISP_LIFE, total: WISP_LIFE, ..s };
                    if first.is_none() {
                        first = Some(w);
                    } else {
                        born.push(w);
                    }
                }
                s = first.unwrap_or(s);
            }
            S_FLINE if s.left == 0 => {
                let points = FIRE_LINE_PX / FIRE_GAP_PX;
                let total = points as u16 * FIRE_STEP_TICKS + FIRE_TAIL_TICKS;
                s = Spell { what: S_FLAME, left: total, total, ..s };
            }
            S_FLAME => {
                let run = s.total - s.left;
                if run.is_multiple_of(FIRE_STEP_TICKS) {
                    let (dx, dy) = ((s.tx - s.x) as i64, (s.ty - s.y) as i64);
                    let len = isqrt(dx * dx + dy * dy).max(1);
                    let k = (run / FIRE_STEP_TICKS) as i64 + 1;
                    let at = k * (FIRE_GAP_PX * SUB) as i64;
                    if at <= len {
                        let (px, py) = (s.x + (dx * at / len) as i32, s.y + (dy * at / len) as i32);
                        if !high && self.terrain.wall(px, py) {
                            // The fire stops at a wall: the line ends at the last point it reached.
                            let back = at - (FIRE_GAP_PX * SUB) as i64;
                            (s.tx, s.ty) = (s.x + (dx * back / len) as i32, s.y + (dy * back / len) as i32);
                        } else {
                            self.circle_on_heroes(px, py, SPELLS[CAST_FIRE as usize].px, s.dmg, out);
                        }
                    }
                }
            }
            S_VENOM => {
                // It goes with her; it ends when she falls or leaves.
                match self.heroes.get(s.hero as usize).filter(|h| h.alive()) {
                    Some(h) => {
                        (s.x, s.y) = (h.x.clamp(0, FIELD - 1), h.y.clamp(0, FIELD - 1));
                        if s.left % POISON_BITE_EVERY == 0 && !self.neutral_at(h.x, h.y) {
                            out.push((s.hero, s.dmg));
                        }
                    }
                    None => s.left = 0,
                }
            }
            _ => {}
        }
        s
    }

    /// A poison bolt `s` struck hero `q`: she is poisoned, or her poison starts over (one at a time on a hero).
    fn poison(&mut self, s: Spell, q: u16, born: &mut Vec<Spell>) {
        let dmg = pct(s.dmg, POISON_BITE_PCT).max(1);
        let (x, y) = (s.x.clamp(0, FIELD - 1), s.y.clamp(0, FIELD - 1));
        let fresh = Spell { what: S_VENOM, x, y, tx: 0, ty: 0, left: POISON_TICKS, total: POISON_TICKS, dmg, hero: q, ..s };
        match self.spells.iter_mut().chain(born.iter_mut()).find(|v| v.what == S_VENOM && v.hero == q) {
            Some(v) => *v = Spell { left: POISON_TICKS, total: POISON_TICKS, dmg: v.dmg.max(dmg), ..*v },
            None => born.push(fresh),
        }
    }
}
