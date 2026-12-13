//! Story encounters (rules 6, things to find; the rows are `tables/tales.rs`): rare, short, hand-written events that
//! find one hero. Every `TALE_EVERY`, each hero out in a field (not quiet ground, not a vault or the duel yard) is
//! found by a tale one time in `TALE_ONE_IN`, if the field has a free one of its `TALES`: it stands a short walk
//! from her (`TALE_FOUND`). She walks to it (`TALE_SPOKE`) and reads; then interact is the first choice
//! (`TALE_TOOK`) and walking away the second (`TALE_LEFT`). What comes of it is the row's plain end, or one time in
//! `TALE_TWIST_ONE_IN` its twist: a chest (`R_TALE`), coin, a pack loosed, a trial (stand `TALE_TRIAL` against a
//! pack and be paid), health, a curse on her coin, a lead to a second place, or blood for a chest.
//!
//! Every draw is the tale's own stream (`mix` of the field's seed, the tick and the hero; the roll kept in the tale):
//! the field's generator is never touched. Its packs are born after the spawn phase's target, as a gathering node's.

use crate::events::Event;
use crate::monster::ELITE;
use crate::tables::*;
use crate::terrain::level_at;
use crate::util::{d2, isqrt, mix, rng_next};
use crate::{FIELD, Field, IN_INTERACT, SUB};

/// One tale: its state (`TALE_*`), row, hero, where it stands (sub units), the ticks left in its state, its roll
/// (the twist and every later draw) and the ticks she has been reading.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Tale {
    pub state: u8,
    pub kind: u8,
    pub hero: u16,
    pub x: i32,
    pub y: i32,
    pub left: u32,
    pub roll: u32,
    pub read: u32,
}

const SALT: u64 = 0x7A1E_5EED;

pub(crate) fn put(s: &crate::Realm, w: &mut crate::state::W) {
    for t in &s.tales {
        w.u8(t.state);
        w.u8(t.kind);
        w.u16(t.hero);
        [t.x as u32, t.y as u32, t.left, t.roll, t.read].into_iter().for_each(|v| w.u32(v));
    }
}

pub(crate) fn get(s: &mut crate::Realm, r: &mut crate::state::R) -> Option<()> {
    for t in s.tales.iter_mut() {
        *t = Tale { state: r.u8()?, kind: r.u8()?, hero: r.u16()?, x: r.u32()? as i32, y: r.u32()? as i32, left: r.u32()?, roll: r.u32()?, read: r.u32()? };
        if t.state > TALE_TRIES_HER || t.kind as usize >= TALE_ROWS.len() {
            return None;
        }
    }
    Some(())
}

impl Field {
    /// The tales standing now (not `TALE_NONE`).
    pub fn tales(&self) -> impl Iterator<Item = Tale> + '_ {
        self.realm.tales.iter().copied().filter(|t| t.state != TALE_NONE)
    }

    /// Posts tale `kind` for hero `q` at (x, y) now (tests, the debug menu); false when the field has no free tale.
    pub fn post_tale(&mut self, q: u16, kind: u8, x: i32, y: i32, roll: u32) -> bool {
        let Some(k) = self.realm.tales.iter().position(|t| t.state == TALE_NONE) else { return false };
        let kind = kind % TALE_ROWS.len() as u8;
        self.realm.tales[k] = Tale { state: TALE_WAITS, kind, hero: q, x, y, left: TALE_WAIT, roll, read: 0 };
        self.events.push(Event::Tale { hero: q, kind, state: TALE_FOUND, outcome: 0, x, y });
        true
    }

    /// Each tick (a field, not a vault or the duel yard): tales find heroes (where monsters are born), wait, are
    /// met, chosen, followed and tried.
    pub(crate) fn tales_step(&mut self) {
        if self.realm.vault.is_some() || self.pvp.yard {
            return;
        }
        if self.births && self.tick % TALE_EVERY == 0 {
            self.tales_find();
        }
        for k in 0..TALES {
            self.tale_step(k);
        }
    }

    fn tales_find(&mut self) {
        for q in 0..self.heroes.len() {
            if self.realm.tales.iter().all(|t| t.state != TALE_NONE) {
                return;
            }
            let h = &self.heroes[q];
            if !h.present || !h.alive() || self.terrain.quiet(h.x, h.y) || self.realm.tales.iter().any(|t| t.state != TALE_NONE && t.hero == q as u16) {
                continue;
            }
            let r = mix(self.seed ^ SALT, self.tick as u64, q as u64, 1);
            if r % TALE_ONE_IN != 0 {
                continue;
            }
            let kind = ((r >> 20) % TALE_ROWS.len() as u64) as u8;
            if let Some((x, y)) = self.tale_spot(self.heroes[q].x, self.heroes[q].y, TALE_SPOT_MIN_PX, TALE_SPOT_MAX_PX, r) {
                self.post_tale(q as u16, kind, x, y, (r >> 32) as u32);
            }
        }
    }

    /// Open ground `lo` to `hi` px from (x, y), not quiet, clear of walls round it and `TALE_APART_PX` from the
    /// chests, nodes and camps (their interact is theirs) and the other tales.
    fn tale_spot(&self, x: i32, y: i32, lo: i32, hi: i32, seed: u64) -> Option<(i32, i32)> {
        let mut rng = seed ^ 0x51A7;
        let apart = (TALE_APART_PX * SUB) as i64;
        let cell = 1 << crate::CELL_SHIFT;
        let edge = TALE_PACK_MAX_PX * SUB;
        for _ in 0..TALE_TRIES {
            let r = rng_next(&mut rng);
            let span = (hi * 2 + 1) as u64;
            let (dx, dy) = ((r % span) as i32 - hi, ((r >> 24) % span) as i32 - hi);
            let d = isqrt((dx as i64).pow(2) + (dy as i64).pow(2));
            let (tx, ty) = (x + dx * SUB, y + dy * SUB);
            if d < lo as i64 || d > hi as i64 || tx < edge || ty < edge || tx > FIELD - edge || ty > FIELD - edge || self.terrain.quiet(tx, ty) {
                continue;
            }
            let t = &self.terrain;
            let far = t.chests.iter().chain(t.camps.iter()).copied().chain(t.nodes.iter().map(|n| (n.0, n.1))).chain(self.tales().map(|s| (s.x, s.y)));
            if far.into_iter().any(|(sx, sy)| d2(tx, ty, sx, sy) < apart * apart) {
                continue;
            }
            if (-1..=1).all(|oy| (-1..=1).all(|ox| t.at(tx + ox * cell, ty + oy * cell) & MONSTER_BLOCK == 0)) {
                return Some((tx, ty));
            }
        }
        None
    }

    /// An up hero pressing interact beside her own tale, met and read, makes the first choice.
    pub(crate) fn touch_tale(&mut self, i: usize, inp: u16) {
        if inp & IN_INTERACT == 0 || !self.heroes[i].alive() {
            return;
        }
        let (x, y) = (self.heroes[i].x, self.heroes[i].y);
        let r = (TALE_MEET_PX * SUB) as i64;
        let hit = self.realm.tales.iter().position(|t| t.state == TALE_MET && t.hero == i as u16 && t.read >= TALE_READ && d2(x, y, t.x, t.y) <= r * r);
        if let Some(k) = hit {
            let t = self.realm.tales[k];
            let end = TALE_ROWS[t.kind as usize].took[self.tale_twist(&t)];
            self.tale_end(k, TALE_TOOK, end.out);
        }
    }

    fn tale_twist(&self, t: &Tale) -> usize {
        (t.roll as u64 % TALE_TWIST_ONE_IN == 0) as usize
    }

    fn tale_step(&mut self, k: usize) {
        let mut t = self.realm.tales[k];
        if t.state == TALE_NONE {
            return;
        }
        let q = t.hero as usize;
        let here = self.heroes.get(q).filter(|h| h.present).map(|h| (h.x, h.y, h.alive()));
        let Some((hx, hy, up)) = here else {
            // She left the field: the tale goes with her, untold.
            self.realm.tales[k] = Tale::default();
            return;
        };
        t.left = t.left.saturating_sub(1);
        let d = d2(hx, hy, t.x, t.y);
        let meet = (TALE_MEET_PX * SUB) as i64;
        match t.state {
            TALE_WAITS | TALE_LEADS if up && d <= meet * meet => {
                if t.state == TALE_LEADS {
                    let end = TALE_ROWS[t.kind as usize].found[((t.roll >> 8) as u64 % TALE_TWIST_ONE_IN == 0) as usize];
                    return self.tale_end(k, TALE_REACHED, end.out);
                }
                t = Tale { state: TALE_MET, left: TALE_CHOOSE, read: 0, ..t };
                self.events.push(Event::Tale { hero: t.hero, kind: t.kind, state: TALE_SPOKE, outcome: 0, x: t.x, y: t.y });
            }
            TALE_WAITS | TALE_LEADS if t.left == 0 => {
                self.events.push(Event::Tale { hero: t.hero, kind: t.kind, state: TALE_FADED, outcome: 0, x: t.x, y: t.y });
                t = Tale::default();
            }
            TALE_MET => {
                t.read = t.read.saturating_add(1);
                let leave = (TALE_LEAVE_PX * SUB) as i64;
                if d > leave * leave || t.left == 0 || !up {
                    self.realm.tales[k] = t;
                    let end = TALE_ROWS[t.kind as usize].left[self.tale_twist(&t)];
                    return self.tale_end(k, TALE_LEFT, end.out);
                }
            }
            TALE_TRIES_HER if t.left == 0 || !up => {
                let reach = (TALE_TRIAL_PX * SUB) as i64;
                let stood = up && d <= reach * reach;
                if stood {
                    self.tale_pay(t.hero, t.x, t.y, true);
                }
                let outcome = if stood { OUT_CHEST } else { OUT_NOTHING };
                self.events.push(Event::Tale { hero: t.hero, kind: t.kind, state: TALE_STOOD, outcome, x: t.x, y: t.y });
                t = Tale::default();
            }
            _ => {}
        }
        self.realm.tales[k] = t;
    }

    /// A choice made (or a lead reached): tell it, then do what comes of it.
    fn tale_end(&mut self, k: usize, state: u8, out: u8) {
        let t = self.realm.tales[k];
        self.events.push(Event::Tale { hero: t.hero, kind: t.kind, state, outcome: out, x: t.x, y: t.y });
        let q = t.hero as usize;
        let mut next = Tale::default();
        match out {
            OUT_CHEST => self.tale_pay(t.hero, t.x, t.y, true),
            OUT_COIN => self.tale_pay(t.hero, t.x, t.y, false),
            OUT_AMBUSH => self.tale_pack(t.x, t.y, t.roll),
            OUT_HEAL => {
                let h = &mut self.heroes[q];
                h.health = h.max_health;
            }
            OUT_CURSE => {
                let h = &mut self.heroes[q];
                h.coin -= h.coin / 100 * TALE_CURSE_PCT + h.coin % 100 * TALE_CURSE_PCT / 100;
            }
            OUT_LEAD => {
                let seed = mix(self.seed ^ SALT, t.roll as u64, k as u64, 2);
                // No room for the second place: it is found where she stands.
                let (x, y) = self.tale_spot(t.x, t.y, TALE_LEAD_MIN_PX, TALE_LEAD_MAX_PX, seed).unwrap_or((t.x, t.y));
                next = Tale { state: TALE_LEADS, x, y, left: TALE_LEAD_WAIT, read: 0, ..t };
                self.events.push(Event::Tale { hero: t.hero, kind: t.kind, state: TALE_FOUND, outcome: OUT_LEAD, x, y });
            }
            OUT_TRIAL => {
                self.tale_pack(t.x, t.y, t.roll);
                next = Tale { state: TALE_TRIES_HER, left: TALE_TRIAL, read: 0, ..t };
            }
            OUT_BLOOD => {
                let h = &mut self.heroes[q];
                h.health = (h.health / 2).max(1);
                self.tale_pay(t.hero, t.x, t.y, true);
            }
            _ => {}
        }
        self.realm.tales[k] = next;
    }

    /// The tale's coin to her (and with `chest`, a REWARD of `R_TALE` the gateway rolls as its field's tide cache).
    fn tale_pay(&mut self, q: u16, x: i32, y: i32, chest: bool) {
        let level = level_at(self.field, x, y);
        let coin = crate::tide::coin_at(COIN_TALE, level);
        if chest {
            self.pay(R_TALE, self.field, level, 0, vec![(q, 1)], coin, usize::MAX);
        } else if let Some(h) = self.heroes.get_mut(q as usize) {
            h.coin = h.coin.saturating_add(coin);
        }
    }

    /// A pack of the field's kinds round (x, y), its first an ELITE, a level over the ground's.
    fn tale_pack(&mut self, x: i32, y: i32, roll: u32) {
        let row = &FIELDS[self.field as usize];
        let level = level_at(self.field, x, y).saturating_add(TALE_PACK_LEVEL_UP).min(CLASS_LEVEL_MAX);
        let mut rng = mix(self.seed ^ SALT, self.tick as u64, roll as u64, 3);
        let (lo, hi) = (TALE_PACK_MIN_PX, TALE_PACK_MAX_PX);
        let mut made = 0;
        for _ in 0..TALE_PACK * 4 {
            if made == TALE_PACK {
                break;
            }
            let r = rng_next(&mut rng);
            let span = (hi * 2 + 1) as u64;
            let (dx, dy) = ((r % span) as i32 - hi, ((r >> 20) % span) as i32 - hi);
            let dd = (dx * dx + dy * dy) as i64;
            let (gx, gy) = (x + dx * SUB, y + dy * SUB);
            if dd < (lo * lo) as i64 || dd > (hi * hi) as i64 || gx < 0 || gy < 0 || gx >= FIELD || gy >= FIELD || self.terrain.blocked(gx, gy) {
                continue;
            }
            let Some(slot) = self.free.pop() else { break };
            let kind = row.first_kind + ((r >> 40) % row.kind_count as u64) as u8;
            self.birth(slot as usize, kind, level, if made == 0 { ELITE } else { 0 }, gx, gy);
            self.spawned.push(slot);
            made += 1;
        }
    }
}
