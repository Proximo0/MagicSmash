//! THE BESET LANTERN (rules 6, public events): pilgrims set a lantern down on open ground a short walk from a hero,
//! every `LANTERN_EVERY`, and the horde comes for its light. The first hero to come within `LANTERN_BEGIN_PX` lights
//! the siege: for `LANTERN_SECS` three waves are born from three sides (`LANTERN_WAVES`, `LANTERN_WAVE_GAP` apart,
//! bigger for each hero near when it began), the last led by BROTHER MOTH, a champion who hunts every lantern in the
//! realm. Monsters within `LANTERN_STRIKE_PX` strike the lantern on the contact cadence, as a tide's altar is
//! struck. Still burning when the time is up: every hero up near it is paid its chest (`R_LANTERN`). Its health at
//! nothing: it goes out. Brother Moth slain: he flees, his moths scatter and the flame steadies (`LANTERN_MOTH_MEND_PCT`
//! of its health back). A posted lantern nobody comes to goes dark by itself.
//!
//! Every draw of a siege (the waves' sides and places) is its own stream (`mix` of the field's seed, the tick and the
//! wave), never `Field::rng`, except the spot it is posted on, drawn as the rite's.

use crate::events::Event;
use crate::monster::CHAMPION;
use crate::state::{R, W};
use crate::tables::*;
use crate::terrain::level_at;
use crate::util::{at_angle, d2, grid_box, mix, rng_next};
use crate::{CELL_SHIFT, CELLS_W, FIELD, Field, GRID_MARGIN, SUB};

/// A field's lantern: its state (`LANTERN_WAIT`, `LANTERN_POSTED`, `LANTERN_RUNNING`), the ticks left in it, where it
/// stands (sub units), its health and the most it had, the waves born so far, the heroes near when it was lit,
/// Brother Moth's monster slot (`NO_MOTH` none up) and the side the first wave came from (degrees).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Lantern {
    pub state: u8,
    pub left: u32,
    pub x: i32,
    pub y: i32,
    pub hp: u32,
    pub max_hp: u32,
    pub waves: u8,
    pub heroes: u8,
    pub moth: u32,
    pub side: u16,
}

/// Brother Moth is not up.
pub const NO_MOTH: u32 = u32::MAX;
const SALT: u64 = 0x1A47_E2A0_5EE6_E000;

impl Lantern {
    pub fn new() -> Lantern {
        Lantern { state: LANTERN_WAIT, left: LANTERN_FIRST, moth: NO_MOTH, ..Lantern::default() }
    }
}

pub(crate) fn put(s: &crate::Realm, w: &mut W) {
    let l = &s.lantern;
    w.u8(l.state);
    [l.left, l.x as u32, l.y as u32, l.hp, l.max_hp].into_iter().for_each(|v| w.u32(v));
    w.u8(l.waves);
    w.u8(l.heroes);
    w.u32(l.moth);
    w.u16(l.side);
}

pub(crate) fn get(s: &mut crate::Realm, r: &mut R) -> Option<()> {
    let (state, left, x, y, hp, max_hp) = (r.u8()?, r.u32()?, r.u32()? as i32, r.u32()? as i32, r.u32()?, r.u32()?);
    let (waves, heroes, moth, side) = (r.u8()?, r.u8()?, r.u32()?, r.u16()?);
    if state > LANTERN_RUNNING || waves > LANTERN_WAVES {
        return None;
    }
    s.lantern = Lantern { state, left, x, y, hp, max_hp, waves, heroes, moth, side };
    Some(())
}

impl Field {
    /// The field's lantern.
    pub fn lantern(&self) -> Lantern {
        self.realm.lantern
    }

    /// Brother Moth's place and health, while he is up.
    pub fn lantern_moth(&self) -> Option<(i32, i32, u32, u32)> {
        let s = self.realm.lantern.moth as usize;
        (self.realm.lantern.moth != NO_MOTH && s < self.m.hp.len() && self.m.hp[s] > 0).then(|| (self.m.x[s], self.m.y[s], self.m.hp[s], self.m.max_hp(s)))
    }

    /// Posts a lantern at (x, y) now (tests, the bare server, the debug menu).
    pub fn post_lantern(&mut self, x: i32, y: i32) {
        self.realm.lantern = Lantern { state: LANTERN_POSTED, left: LANTERN_POST, x, y, moth: NO_MOTH, ..Lantern::default() };
        self.events.push(Event::Lantern { state: LANTERN_POST_EV, hp: 0, wave: 0 });
    }

    /// Each tick (a field, not a vault or the yard): wait, post, light, send the waves, then hold or go out.
    pub(crate) fn lantern_step(&mut self) {
        if self.realm.vault.is_some() || self.pvp.yard {
            return;
        }
        let mut l = self.realm.lantern;
        l.left = l.left.saturating_sub(1);
        match l.state {
            LANTERN_WAIT if l.left == 0 && self.births => match self.event_spot(LANTERN_SPOT_MIN_PX, LANTERN_SPOT_MAX_PX, LANTERN_PX) {
                Some((x, y)) => return self.post_lantern(x, y),
                None => l.left = 1,
            },
            LANTERN_POSTED => {
                if !self.heroes_round(l.x, l.y, LANTERN_BEGIN_PX).is_empty() {
                    let near = self.heroes_round(l.x, l.y, LANTERN_NEAR_PX).len().min(u8::MAX as usize) as u8;
                    let max_hp = lantern_health(level_at(self.field, l.x, l.y), near);
                    let side = (mix(self.seed ^ SALT, self.tick as u64, 0, 0) % 360) as u16;
                    l = Lantern { state: LANTERN_RUNNING, left: LANTERN_SECS, hp: max_hp, max_hp, waves: 0, heroes: near, moth: NO_MOTH, side, ..l };
                    self.events.push(Event::Lantern { state: LANTERN_BEGAN, hp: max_hp, wave: 0 });
                } else if l.left == 0 {
                    self.events.push(Event::Lantern { state: LANTERN_DARK, hp: 0, wave: 0 });
                    l = Lantern { left: LANTERN_EVERY, x: l.x, y: l.y, ..Lantern::new() };
                }
            }
            LANTERN_RUNNING => {
                // His slot taken back by the field (recycled far from every hero) or born again as another: he is gone
                // without a word (his death is `lantern_dead`, in the same tick as his last blow).
                let s = l.moth as usize;
                if l.moth != NO_MOTH && (s >= self.m.hp.len() || self.m.hp[s] == 0 || self.m.kind[s] != LANTERN_MOTH_KIND || self.m.flags[s] & CHAMPION == 0) {
                    l.moth = NO_MOTH;
                }
                // The waves, the first at once, then every `LANTERN_WAVE_GAP`; the last brings Brother Moth.
                let ran = LANTERN_SECS - l.left;
                if l.waves < LANTERN_WAVES && ran >= l.waves as u32 * LANTERN_WAVE_GAP {
                    let last = l.waves + 1 == LANTERN_WAVES;
                    let moth = self.lantern_wave(&l, l.waves, last);
                    if let Some(s) = moth {
                        l.moth = s;
                    }
                    l.waves += 1;
                    self.events.push(Event::Lantern { state: if moth.is_some() { LANTERN_MOTH } else { LANTERN_WAVE_EV }, hp: l.hp, wave: l.waves });
                }
                // Monsters at the flame strike it on the contact cadence.
                if self.tick % CONTACT_EVERY == 0 {
                    l.hp = l.hp.saturating_sub(self.lantern_blows(l.x, l.y));
                }
                if l.hp == 0 || l.left == 0 {
                    let held = l.hp > 0;
                    if held {
                        let list: Vec<(u16, u32)> = self.heroes_round(l.x, l.y, LANTERN_NEAR_PX).into_iter().map(|q| (q, 1)).collect();
                        if !list.is_empty() {
                            let level = level_at(self.field, l.x, l.y);
                            self.pay(R_LANTERN, self.field, level, 0, list, crate::tide::coin_at(COIN_LANTERN, level), usize::MAX);
                        }
                    }
                    self.events.push(Event::Lantern { state: if held { LANTERN_HELD } else { LANTERN_LOST }, hp: l.hp, wave: l.waves });
                    l = Lantern { left: LANTERN_EVERY, x: l.x, y: l.y, ..Lantern::new() };
                }
            }
            _ => {}
        }
        self.realm.lantern = l;
    }

    /// A monster died in slot `i`: Brother Moth slain, he flees, and the flame steadies.
    pub(crate) fn lantern_dead(&mut self, i: u32) {
        let l = &mut self.realm.lantern;
        if l.state == LANTERN_RUNNING && l.moth == i {
            l.moth = NO_MOTH;
            l.hp = (l.hp + l.max_hp * LANTERN_MOTH_MEND_PCT / 100).min(l.max_hp);
            let (hp, wave) = (l.hp, l.waves);
            self.events.push(Event::Lantern { state: LANTERN_MOTH_FLED, hp, wave });
        }
    }

    fn heroes_round(&self, x: i32, y: i32, px: i32) -> Vec<u16> {
        let r = (px * SUB) as i64;
        self.live.iter().copied().filter(|&q| self.heroes[q as usize].alive() && d2(self.heroes[q as usize].x, self.heroes[q as usize].y, x, y) <= r * r).collect()
    }

    /// The contact damage of every monster within `LANTERN_STRIKE_PX` of the flame (a boss strikes it not).
    fn lantern_blows(&self, x: i32, y: i32) -> u32 {
        let sr = LANTERN_STRIKE_PX * SUB;
        let lim = sr + GRID_MARGIN;
        let mut dmg = 0u32;
        grid_box(&self.grid, CELLS_W, CELL_SHIFT, x - lim, y - lim, x + lim, y + lim, |i| {
            let i = i as usize;
            let m = &self.m;
            if m.hp[i] > 0 && m.stun[i] == 0 && m.flags[i] & crate::monster::BOSS == 0 && d2(m.x[i], m.y[i], x, y) <= sr as i64 * sr as i64 {
                dmg = dmg.saturating_add(m.damage(i) * m.row(i).hits as u32);
            }
        });
        dmg
    }

    /// Wave `k` of the siege from its side, `LANTERN_BIRTH_MIN_PX` to `LANTERN_BIRTH_MAX_PX` out, of the field's kinds,
    /// its first an ELITE; the last wave also brings Brother Moth (his slot), at its head.
    fn lantern_wave(&mut self, l: &Lantern, k: u8, moth: bool) -> Option<u32> {
        let row = &FIELDS[self.field as usize];
        let level = level_at(self.field, l.x, l.y).saturating_add(LANTERN_LEVEL_UP).min(CLASS_LEVEL_MAX);
        let n = lantern_wave_size(level_at(self.field, l.x, l.y), l.heroes);
        let mut rng = mix(self.seed ^ SALT, self.tick as u64, k as u64 + 1, 7);
        let side = l.side as i32 + k as i32 * 360 / LANTERN_WAVES as i32;
        let (mut made, mut head) = (0u32, None);
        for _ in 0..n * 4 {
            if made == n {
                break;
            }
            let r = rng_next(&mut rng);
            let deg = side + (r % (LANTERN_SPREAD_DEG as u64 * 2 + 1)) as i32 - LANTERN_SPREAD_DEG;
            let len = LANTERN_BIRTH_MIN_PX + ((r >> 16) % (LANTERN_BIRTH_MAX_PX - LANTERN_BIRTH_MIN_PX + 1) as u64) as i32;
            let (dx, dy) = at_angle(deg, len * SUB);
            let (gx, gy) = (l.x + dx, l.y + dy);
            if gx < 0 || gy < 0 || gx >= FIELD || gy >= FIELD || self.terrain.blocked(gx, gy) {
                continue;
            }
            let Some(slot) = self.free.pop() else { break };
            if moth && head.is_none() {
                self.birth(slot as usize, LANTERN_MOTH_KIND, level.saturating_add(LANTERN_MOTH_LEVEL_UP).min(CLASS_LEVEL_MAX), CHAMPION, gx, gy);
                head = Some(slot);
            } else {
                let kind = row.first_kind + ((r >> 40) % row.kind_count as u64) as u8;
                self.birth(slot as usize, kind, level, if made == 0 { crate::monster::ELITE } else { 0 }, gx, gy);
            }
            self.spawned.push(slot);
            made += 1;
        }
        head
    }

    /// Open, not quiet ground `lo` to `hi` px from a random hero (near enough to see on the map and walk to), clear of
    /// walls for two cells round it and `edge` px from the field's border: where a rite or a lantern is set down.
    pub(crate) fn event_spot(&mut self, lo: i32, hi: i32, edge: i32) -> Option<(i32, i32)> {
        if self.live.is_empty() {
            return None;
        }
        for _ in 0..RITE_TRIES {
            let r = rng_next(&mut self.rng);
            let h = &self.heroes[self.live[(r % self.live.len() as u64) as usize] as usize];
            let span = (hi * 2 + 1) as u64;
            let (dx, dy) = (((r >> 8) % span) as i32 - hi, ((r >> 32) % span) as i32 - hi);
            let d = crate::util::isqrt((dx as i64).pow(2) + (dy as i64).pow(2));
            let (x, y) = (h.x + dx * SUB, h.y + dy * SUB);
            let edge = edge * SUB;
            if d < lo as i64 || d > hi as i64 || x < edge || y < edge || x > FIELD - edge || y > FIELD - edge || !self.event_ground(x, y) {
                continue;
            }
            return Some((x, y));
        }
        None
    }

    /// Ground a fight can be held on: clear of walls for two cells round it, and no safe place or its neutral ring
    /// within `EVENT_CLEAR_PX` (nobody strikes there, and the horde does not go in).
    fn event_ground(&self, x: i32, y: i32) -> bool {
        let (cell, c) = (1 << CELL_SHIFT, EVENT_CLEAR_PX * SUB);
        (-2..=2).all(|oy| (-2..=2).all(|ox| self.terrain.at(x + ox * cell, y + oy * cell) & MONSTER_BLOCK == 0))
            && [(0, 0), (c, 0), (-c, 0), (0, c), (0, -c)].iter().all(|&(ox, oy)| !self.neutral_at(x + ox, y + oy))
    }

    /// The nearest ground to (x, y) an event can be held on (`event_ground`), walking out a cell at a time (the bare
    /// server's and the dev gateway's `--lantern`, set down by a hero who may stand on safe ground); (x, y) if none.
    pub fn event_ground_near(&self, x: i32, y: i32) -> (i32, i32) {
        let cell = 1 << CELL_SHIFT;
        for r in 0..CELLS_W as i32 {
            for oy in -r..=r {
                for ox in -r..=r {
                    let (nx, ny) = (x + ox * cell, y + oy * cell);
                    if (ox.abs() == r || oy.abs() == r) && nx > cell * 3 && ny > cell * 3 && nx < FIELD - cell * 3 && ny < FIELD - cell * 3 && self.event_ground(nx, ny) {
                        return (nx, ny);
                    }
                }
            }
        }
        (x, y)
    }
}

/// The lantern's health when it is lit for the heroes near (`lantern_health` doc on the table), scaled by the ground's
/// level as a monster's blows are (so a siege is as hard at level 50 as at level 5).
pub fn lantern_health(level: u8, heroes: u8) -> u32 {
    let others = (heroes.max(1) as u32 - 1).min(LANTERN_HEROES_COUNTED);
    let base = if level < SKILL1_LEVEL { LANTERN_NOVICE_HEALTH + LANTERN_NOVICE_HEALTH_PER_HERO * others } else { LANTERN_HEALTH * 100 / (100 + LANTERN_HEALTH_SHARE_PCT * others.saturating_sub(1)) };
    crate::monster::level_scale(base, level, POWER_PCT_PER_LEVEL)
}

/// A wave's monsters for the heroes near when it was lit, on ground of `level` (smaller where no hero has a class skill).
pub fn lantern_wave_size(level: u8, heroes: u8) -> u32 {
    let others = heroes.max(1) as u32 - 1;
    let n = if level < SKILL1_LEVEL { LANTERN_NOVICE_WAVE + LANTERN_NOVICE_WAVE_PER_HERO * others } else { LANTERN_WAVE + LANTERN_WAVE_PER_HERO * others };
    n.min(LANTERN_WAVE_MAX)
}
