//! Monsters that cast (rules 4, spells): acid spat in a slow arc that lies as a pool, a bolt loosed after an aim,
//! and a rune on the ground that erupts after a delay. Each warns first (the glob's landing spot, the aim's line,
//! the rune's circle), so a hero who looks can step out.
//!
//! A spell is state and goes through stages: GLOB then POOL; AIM then BOLT then SPARK; RUNE then BLAST. Who casts
//! is the kind's row (`cast`, `cast_elites`); when is a beat from the tick and the monster's slot, never a draw
//! from the field's stream, so a field without casters keeps its hash. Spells run in the fight phase, in order.
//! The bands' missiles (arrows, axes, bombs, wisps, fire lines, bone shards, poison bolts) are spells too, with
//! stages of their own (`band_cast.rs`).

use crate::band_cast::{S_LAST, band_begin, band_danger, band_fresh, band_holds};
use crate::monster::{BOSS, CHAMPION, ELITE, RARE};
use crate::state::{R, W};
use crate::tables::*;
use crate::util::{d2, grid_box, isqrt, pct};
use crate::{FIELD, Field, PCELL_SHIFT, PCELLS_W, SUB, cell_of};

/// A spell's stage (`Spell::what`).
pub const S_GLOB: u8 = 1;
pub const S_POOL: u8 = 2;
pub const S_AIM: u8 = 3;
pub const S_BOLT: u8 = 4;
pub const S_RUNE: u8 = 5;
pub const S_BLAST: u8 = 6;
pub const S_SPARK: u8 = 7;

/// One spell on its way.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Spell {
    pub what: u8,
    /// The caster's kind (the client colours by it).
    pub kind: u8,
    /// A glob: where it was spat from. An aim: where the caster stands. A bolt: where it is. Else where it lies.
    pub x: i32,
    pub y: i32,
    /// A glob: where it lands. An aim: the far end of its line. A bolt: its step a tick. Else the caster's spot.
    pub tx: i32,
    pub ty: i32,
    /// Ticks left of this stage, and how many it began with.
    pub left: u16,
    pub total: u16,
    /// The strike's damage, set when it was cast.
    pub dmg: u32,
    /// The caster's slot (an aim breaks with its caster) and the hero it was cast at.
    pub who: u32,
    pub hero: u16,
}

impl Spell {
    /// The circle a hero should be out of when it strikes (centre, px): a glob's landing, a pool, a rune.
    pub fn danger(&self) -> Option<(i32, i32, i32)> {
        match self.what {
            S_GLOB => Some((self.tx, self.ty, SPELLS[CAST_ACID as usize].px)),
            S_POOL => Some((self.x, self.y, SPELLS[CAST_ACID as usize].px)),
            S_RUNE => Some((self.x, self.y, SPELLS[CAST_RUNE as usize].px)),
            _ => band_danger(self),
        }
    }
    /// Cast less than `CAST_GAP` ticks ago. Every warning is at least as long as the gap but an aim's, and a bolt
    /// knows how long ago it was loosed, so the list of spells tells it without a clock of its own.
    pub fn fresh(&self) -> bool {
        let run = self.total.saturating_sub(self.left);
        match self.what {
            S_GLOB | S_RUNE | S_AIM => run < CAST_GAP,
            S_BOLT => run + SPELLS[CAST_BOLT as usize].warn < CAST_GAP,
            _ => band_fresh(self),
        }
    }
}

pub(crate) fn put_spells(list: &[Spell], w: &mut W) {
    w.u32(list.len() as u32);
    for s in list {
        w.u8(s.what);
        w.u8(s.kind);
        [s.x, s.y, s.tx, s.ty].into_iter().for_each(|v| w.i32(v));
        w.u16(s.left);
        w.u16(s.total);
        w.u32(s.dmg);
        w.u32(s.who);
        w.u16(s.hero);
    }
}

/// Reads the spells; None when one could not be a field's (a stage, a kind, a place or a slot out of range).
pub(crate) fn get_spells(r: &mut R, slots: usize) -> Option<Vec<Spell>> {
    let n = r.u32()? as usize;
    if n > SPELL_POOL {
        return None;
    }
    let mut out = Vec::with_capacity(n);
    for _ in 0..n {
        let s = Spell {
            what: r.u8()?,
            kind: r.u8()?,
            x: r.i32()?,
            y: r.i32()?,
            tx: r.i32()?,
            ty: r.i32()?,
            left: r.u16()?,
            total: r.u16()?,
            dmg: r.u32()?,
            who: r.u32()?,
            hero: r.u16()?,
        };
        let inside = |v: i32| (0..FIELD).contains(&v);
        let ok = (S_GLOB..=S_LAST).contains(&s.what) && (s.kind as usize) < KINDS.len() && inside(s.x) && inside(s.y);
        if !ok || s.tx.abs() > 2 * FIELD || s.ty.abs() > 2 * FIELD || s.who as usize >= slots || s.left == 0 {
            return None;
        }
        out.push(s);
    }
    Some(out)
}

impl Field {
    /// The spells on their way, in the order they were cast.
    pub fn spells(&self) -> &[Spell] {
        &self.spells
    }

    /// After the move phase: an aiming caster is put back where it began its aim. One that died, was stunned, or was
    /// pushed or pulled off its spot loses the aim (a hero's blow can break a cast).
    pub(crate) fn spells_hold(&mut self) {
        let slip = (AIM_SLIP_PX * SUB) as i64;
        let m = &mut self.m;
        self.spells.retain(|s| {
            if s.what != S_AIM && !band_holds(s.what) {
                return true;
            }
            let i = s.who as usize;
            if m.hp[i] == 0 || m.stun[i] > 0 || m.kind[i] != s.kind || d2(m.x[i], m.y[i], s.x, s.y) > slip * slip {
                return false;
            }
            m.x[i] = s.x;
            m.y[i] = s.y;
            true
        });
    }

    /// The fight phase's part: every spell goes a tick on, then the casters on their beat begin theirs. Returns the
    /// heroes struck (hero, raw damage), in spell order.
    pub(crate) fn spells_step(&mut self) -> Vec<(u16, u32)> {
        let mut out = Vec::new();
        let mut born = Vec::new();
        let high = FIELDS[self.field as usize].high_ground;
        let (acid, bolt, rune) = (&SPELLS[CAST_ACID as usize], &SPELLS[CAST_BOLT as usize], &SPELLS[CAST_RUNE as usize]);
        for k in 0..self.spells.len() {
            let mut s = self.spells[k];
            s.left = s.left.saturating_sub(1);
            match s.what {
                S_GLOB if s.left == 0 => {
                    self.circle_on_heroes(s.tx, s.ty, acid.px, s.dmg, &mut out);
                    s = Spell { what: S_POOL, x: s.tx, y: s.ty, tx: s.x, ty: s.y, left: ACID_POOL_TICKS, total: ACID_POOL_TICKS, ..s };
                }
                S_POOL if s.left > 0 && s.left % ACID_BITE_EVERY == 0 => {
                    self.circle_on_heroes(s.x, s.y, acid.px, pct(s.dmg, ACID_POOL_PCT).max(1), &mut out);
                }
                S_AIM if s.left == 0 => {
                    let (dx, dy) = ((s.tx - s.x) as i64, (s.ty - s.y) as i64);
                    let len = isqrt(dx * dx + dy * dy).max(1);
                    let v = (BOLT_SPEED_PX_S * SUB / TICK_HZ as i32) as i64;
                    let life = (len / v).clamp(1, u16::MAX as i64) as u16;
                    s = Spell { what: S_BOLT, tx: (dx * v / len) as i32, ty: (dy * v / len) as i32, left: life, total: life, ..s };
                }
                S_BOLT => {
                    let (nx, ny) = (s.x + s.tx, s.y + s.ty);
                    let off = nx < 0 || ny < 0 || nx >= FIELD || ny >= FIELD;
                    let mut end = off || (!high && self.terrain.wall(nx, ny)) || self.neutral_at(nx, ny);
                    if !end {
                        (s.x, s.y) = (nx, ny);
                        let r = bolt.px * SUB;
                        let mut hit: Option<u32> = None;
                        grid_box(&self.hgrid, PCELLS_W, PCELL_SHIFT, nx - r, ny - r, nx + r, ny + r, |q| {
                            let qh = &self.heroes[q as usize];
                            if qh.alive() && d2(qh.x, qh.y, nx, ny) <= r as i64 * r as i64 && !self.neutral_at(qh.x, qh.y) && hit.is_none_or(|b| q < b) {
                                hit = Some(q);
                            }
                        });
                        if let Some(q) = hit {
                            out.push((q as u16, s.dmg));
                            end = true;
                        }
                    }
                    if end || s.left == 0 {
                        s = Spell { what: S_SPARK, tx: 0, ty: 0, left: SPARK_TICKS, total: SPARK_TICKS, ..s };
                    }
                }
                S_RUNE if s.left == 0 => {
                    self.circle_on_heroes(s.x, s.y, rune.px, s.dmg, &mut out);
                    s = Spell { what: S_BLAST, left: BLAST_TICKS, total: BLAST_TICKS, ..s };
                }
                _ if s.what > S_SPARK => s = self.band_step(s, high, &mut born, &mut out),
                _ => {}
            }
            self.spells[k] = s;
        }
        // The rest of a volley and the second wisp, after the spells that were on their way, while there is room.
        let room = SPELL_POOL.saturating_sub(self.spells.len());
        self.spells.extend(born.into_iter().take(room));
        self.spells.retain(|s| s.left > 0);
        self.spells_begin(high);
        out
    }

    /// The casters whose beat this tick is begin their spells, lowest slot first, while there is room.
    fn spells_begin(&mut self, high: bool) {
        if self.live.is_empty() {
            return;
        }
        // The heroes a spell was cast at a moment ago: they are left alone for the gap.
        let mut busy = vec![false; self.heroes.len()];
        for s in self.spells.iter().filter(|s| s.fresh()) {
            if let Some(b) = busy.get_mut(s.hero as usize) {
                *b = true;
            }
        }
        let n = self.m.hp.len();
        for spell in [CAST_ACID, CAST_BOLT, CAST_RUNE, CAST_ARROW, CAST_VOLLEY, CAST_AXE, CAST_BOMB, CAST_WISP, CAST_FIRE, CAST_SHARDS, CAST_POISON] {
            let row = &SPELLS[spell as usize];
            let first = ((row.every - self.tick % row.every) % row.every) as usize;
            for i in (first..n).step_by(row.every as usize) {
                if self.spells.len() >= SPELL_POOL {
                    return;
                }
                let m = &self.m;
                if m.hp[i] == 0 || m.stun[i] > 0 || m.flags[i] & BOSS != 0 || m.level[i] < CAST_LEVEL_MIN {
                    continue;
                }
                let kind = &KINDS[m.kind[i] as usize];
                if kind.cast != spell || (kind.cast_elites && m.flags[i] & (ELITE | CHAMPION | RARE) == 0) {
                    continue;
                }
                let (x, y) = (m.x[i], m.y[i]);
                let c = cell_of(x, y);
                if self.flow.dist[c] == crate::flow::UNREACHED || self.neutral_at(x, y) {
                    continue;
                }
                let q = self.flow.src[c] as usize;
                let Some(h) = self.heroes.get(q).filter(|h| h.alive() && !self.neutral_at(h.x, h.y)) else { continue };
                let (dx, dy) = ((h.x - x) as i64, (h.y - y) as i64);
                let far = isqrt(dx * dx + dy * dy);
                if far > (row.near_px * SUB) as i64 || far < (row.min_px * SUB) as i64 || busy[q] {
                    continue;
                }
                let s = Spell { what: 0, kind: m.kind[i], x, y, tx: h.x, ty: h.y, left: row.warn, total: row.warn, dmg: pct(m.damage(i), row.dmg_pct as i64).max(1), who: i as u32, hero: q as u16 };
                let s = match spell {
                    CAST_ACID => Spell { what: S_GLOB, ..s },
                    CAST_BOLT => {
                        // No wall on the way to her (on high ground bolts fly over them); the line runs on past her.
                        if !high && (1..8).any(|k| self.terrain.wall(x + (dx * k / 8) as i32, y + (dy * k / 8) as i32)) {
                            continue;
                        }
                        let reach = (BOLT_REACH_PX * SUB) as i64;
                        let len = far.max(1);
                        Spell { what: S_AIM, tx: x + (dx * reach / len) as i32, ty: y + (dy * reach / len) as i32, ..s }
                    }
                    CAST_RUNE => Spell { what: S_RUNE, x: h.x, y: h.y, tx: x, ty: y, ..s },
                    _ => match band_begin(self, spell, s, h.x, h.y, far, high) {
                        Some(b) => b,
                        None => continue,
                    },
                };
                busy[q] = true;
                self.spells.push(s);
            }
        }
    }
}
