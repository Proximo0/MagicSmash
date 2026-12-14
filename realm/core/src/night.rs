//! The night kinds (rules 4, the night kinds): werewolves in THE HANGED WOOD, ghosts in THE MOON MARSH, the vampire
//! of THE TOWER. They are no part of a field's horde. A pack comes for each hero on her own beat, born as the
//! horde is (out of every hero's screen, off walls) and over the horde's target, as a camp's folk are. Where it
//! is born is a stateless draw from the field's seed, the tick and the hero, never `Field::rng`: a field with no
//! night kind runs as it did before them, and the horde of a field that has one is drawn from the same stream.

use crate::monster::{BOSS, RARE, clutch_offset};
use crate::tables::*;
use crate::terrain::level_at;
use crate::util::{at_angle, mix};
use crate::{CLUTCH_PX, DIRS, Field, SUB};

/// The stream of the night's draws.
const STREAM_NIGHT: u64 = 0x4E49_4748_5400_0000;

/// The night rows and band rows of a field.
fn night_rows(field: u8) -> impl Iterator<Item = &'static NightRow> {
    NIGHTS.iter().chain(BAND_ROWS.iter()).filter(move |n| KINDS[n.kind as usize].field == field)
}

impl Field {
    /// Whether the night kinds come here: a field proper, never a vault or a yard.
    fn night_on(&self) -> bool {
        self.realm.vault.is_none() && !self.pvp.yard && night_rows(self.field).next().is_some()
    }

    /// The night kinds alive (the horde's target is raised by them: they are over it).
    pub(crate) fn night_alive(&self) -> u32 {
        if !self.night_on() {
            return 0;
        }
        self.m.hp.iter().zip(self.m.kind.iter()).filter(|&(&hp, &kind)| hp > 0 && kind >= NIGHT_FIRST).count() as u32
    }

    /// The night phase, after the horde's births: a pack for each hero whose beat it is.
    pub(crate) fn phase_night(&mut self) {
        if self.live.is_empty() || !self.night_on() {
            return;
        }
        for row in night_rows(self.field) {
            for at in 0..self.live.len() {
                let q = self.live[at];
                let h = &self.heroes[q as usize];
                // Not one who stands idle, nor one already under half her health: the night hunts the strong.
                if (self.tick + q as u32 * NIGHT_STAGGER) % row.every != 0 || h.idle >= IDLE_PAY_TICKS || h.health * 2 < h.max_health {
                    continue;
                }
                let about = self.m.hp.iter().zip(self.m.kind.iter()).filter(|&(&hp, &kind)| hp > 0 && kind == row.kind).count() as u32;
                let pack = row.pack as u32 * KINDS[row.kind as usize].clutch as u32;
                if about >= pack * NIGHT_CAP_PACKS * self.live.len() as u32 {
                    continue;
                }
                if row.level_min > 0 && level_at(self.field, h.x, h.y) < row.level_min {
                    continue;
                }
                if let Some((x, y)) = self.night_place(q, row) {
                    self.night_room(pack, q);
                    self.night_pack(row, x, y);
                }
            }
        }
    }

    /// Where a pack for hero `q` is born: as far from her as the horde's births, out of every hero's screen.
    fn night_place(&self, q: u16, row: &NightRow) -> Option<(i32, i32)> {
        let p = &self.heroes[q as usize];
        let (lo, hi) = if self.terrain.at(p.x, p.y) & DARK != 0 { (DARK_BIRTH_MIN_PX, DARK_BIRTH_MAX_PX) } else { (BIRTH_MIN_PX, BIRTH_MAX_PX) };
        // One that lies in wait: ahead of her way (within a quarter turn of it), in the near half of the ring.
        let ahead = (row.wake_px > 0 && (p.dir as usize) < DIRS.len() && p.dir > 0).then(|| (p.dir as i32 - 1) * 45);
        for t in 0..NIGHT_TRIES {
            // Any way round her, any distance of the ring.
            let r = mix(self.seed ^ STREAM_NIGHT, self.tick as u64, q as u64, t);
            let (deg, far) = match ahead {
                Some(a) => (a + (r % 91) as i32 - 45, lo + ((r >> 32) % ((hi - lo) / 2 + 1) as u64) as i32),
                None => ((r % 360) as i32, lo + ((r >> 32) % (hi - lo + 1) as u64) as i32),
            };
            let (dx, dy) = at_angle(deg, far * SUB);
            if self.birth_ok(p.x + dx, p.y + dy) && (row.level_min == 0 || level_at(self.field, p.x + dx, p.y + dy) >= row.level_min) {
                return Some((p.x + dx, p.y + dy));
            }
        }
        None
    }

    /// Room for a pack of `need` on a field at its monster cap: that many of the horde standing out of every hero's
    /// sight give up their slots (as one left far behind does), from a slot drawn for hero `q`'s beat on.
    fn night_room(&mut self, need: u32, q: u16) {
        let mut short = need.saturating_sub(self.cfg.monsters.saturating_sub(self.alive).min(self.free.len() as u32));
        let slots = self.m.hp.len();
        let from = (mix(self.seed ^ STREAM_NIGHT, self.tick as u64, q as u64, NIGHT_TRIES) % slots.max(1) as u64) as usize;
        for k in 0..slots {
            if short == 0 {
                break;
            }
            let i = (from + k) % slots;
            let horde = self.m.hp[i] > 0 && self.m.kind[i] < NIGHT_FIRST && self.m.flags[i] & (BOSS | RARE | CAMP) == 0;
            if horde && self.birth_ok(self.m.x[i], self.m.y[i]) {
                self.m.hp[i] = 0;
                self.free.push(i as u32);
                self.alive -= 1;
                self.recycled_total += 1;
                short -= 1;
            }
        }
    }

    /// A pack of `row` round (`x`, `y`), at the ground's level; never ELITE or CHAMPION.
    fn night_pack(&mut self, row: &NightRow, x: i32, y: i32) {
        let level = level_at(self.field, x, y);
        for member in 0..row.pack as i32 * KINDS[row.kind as usize].clutch as i32 {
            let (ox, oy) = clutch_offset(member);
            let (mx, my) = (x + ox * CLUTCH_PX * SUB, y + oy * CLUTCH_PX * SUB);
            if (member > 0 && !self.birth_ok(mx, my)) || self.alive >= self.cfg.monsters {
                continue;
            }
            let Some(slot) = self.free.pop() else { break };
            self.birth(slot as usize, row.kind, level, 0, mx, my);
            self.spawned.push(slot);
        }
    }
}
