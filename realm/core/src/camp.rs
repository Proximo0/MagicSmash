//! Camps (rules 6, things to find): four a field, placed from the seed on the finished map. A camp stands
//! `CAMP_FIRST` after the field opens: a captain (`ELITE | CHAMPION`) and `CAMP_GUARDS` guards of the field's kinds,
//! `CAMP_LEVEL_UP` over the ground, all flagged `CAMP` (never recycled) and held still where they stand while the
//! camp sleeps. A hero within `CAMP_WAKE_PX` wakes it: the guards lose the flag and fight like any monster; the
//! captain fights while a hero is near him. His death breaks the camp and pays the heroes who shared in it a chest
//! (`R_CAMP`). It stands again `CAMP_EVERY` later, once no hero is within `CAMP_CLEAR_PX`.
//!
//! Also here: the codec of the realm's sites state (the rite, the camps and the gathering nodes), so `state.rs` stays under its cap.

use crate::events::Event;
use crate::state::{R, W};
use crate::tables::*;
use crate::terrain::{Terrain, level_at, ring_of};
use crate::tide::Realm;
use crate::util::{d2, isqrt, rng_next};
use crate::monster::{CHAMPION, ELITE};
use crate::{CELL_SHIFT, FIELD, Field, SUB};

/// A camp's state (`CAMP_WAITING`, `CAMP_ASLEEP`, `CAMP_AWAKE`), the ticks left to wait, and its captain's slot.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Camp {
    pub state: u8,
    pub left: u32,
    pub captain: u32,
}

pub(crate) fn put_sites(s: &Realm, w: &mut W) {
    let t = s.rite;
    w.u8(t.state);
    [t.left, t.x as u32, t.y as u32, t.kills, t.goal].into_iter().for_each(|v| w.u32(v));
    for c in &s.camps {
        w.u8(c.state);
        w.u32(c.left);
        w.u32(c.captain);
    }
    for n in &s.nodes {
        w.u8(n.state);
        [n.left, n.work, n.by as u32].into_iter().for_each(|v| w.u32(v));
        w.u8(n.phase);
        w.u32(n.wait);
        n.reel.to_array().into_iter().for_each(|v| w.u64(v as u64));
    }
    crate::tale::put(s, w);
    crate::moon::put(s, w);
    crate::lantern::put(s, w);
    crate::descent::put(s, w);
}

pub(crate) fn get_sites(s: &mut Realm, r: &mut R) -> Option<()> {
    s.rite = crate::Rite { state: r.u8()?, left: r.u32()?, x: r.u32()? as i32, y: r.u32()? as i32, kills: r.u32()?, goal: r.u32()? };
    if s.rite.state > RITE_RUNNING {
        return None;
    }
    for c in s.camps.iter_mut() {
        *c = Camp { state: r.u8()?, left: r.u32()?, captain: r.u32()? };
        if c.state > CAMP_AWAKE {
            return None;
        }
    }
    for n in s.nodes.iter_mut() {
        let (state, left, work, by) = (r.u8()?, r.u32()?, r.u32()?, r.u32()?.min(u16::MAX as u32) as u16);
        let (phase, wait) = (r.u8()?, r.u32()?);
        let mut a = [0i64; crate::reel::REEL_WORDS];
        for v in a.iter_mut() {
            *v = r.u64()? as i64;
        }
        *n = crate::Node { state, left, work, by, phase, wait, reel: crate::reel::Reel::from_array(&a)?, ..crate::Node::ready() };
        if n.state > NODE_SPENT || n.phase > FISH_REEL {
            return None;
        }
    }
    crate::tale::get(s, r)?;
    crate::moon::get(s, r)?;
    crate::lantern::get(s, r)?;
    crate::descent::get(s, r)
}

/// Where the camps stand: for each of `CAMP_RINGS`, a random open 5 x 5 cells of that ring `CAMP_APART_PX` from the
/// sites, quiet zones, chests and camps before it. One with no room in `CAMP_TRIES` tries is left out.
pub(crate) fn place_camps(t: &Terrain, seed: u64) -> Vec<(i32, i32)> {
    let mut rng = seed ^ 0xCA3B_0000_0000_0000 ^ ((t.field as u64) << 40);
    let mut taken: Vec<(i32, i32)> = vec![t.gate, t.heart];
    taken.extend_from_slice(&t.waystones);
    taken.extend_from_slice(&t.altars);
    taken.extend(t.quiet.iter().map(|z| (z.x, z.y)));
    taken.extend_from_slice(&t.chests);
    let apart = (CAMP_APART_PX * SUB) as i64;
    let mut out = Vec::new();
    for &ring in &CAMP_RINGS {
        let (lo, hi) = match ring {
            RING_HEART => (700, HEART_PX - 300),
            RING_MIDDLE => (HEART_PX + 400, MIDDLE_PX - 400),
            _ => (MIDDLE_PX + 400, LEVEL_RIM_PX - 500),
        };
        for _ in 0..CAMP_TRIES {
            let r = rng_next(&mut rng);
            let span = (hi * 2 + 1) as u64;
            let (dx, dy) = ((r % span) as i32 - hi, ((r >> 24) % span) as i32 - hi);
            let d = isqrt((dx as i64).pow(2) + (dy as i64).pow(2));
            if d < lo as i64 || d > hi as i64 {
                continue;
            }
            let (x, y) = (FIELD / 2 + dx * SUB, FIELD / 2 + dy * SUB);
            let cell = 1 << CELL_SHIFT;
            let open = (-2..=2).all(|oy| (-2..=2).all(|ox| t.at(x + ox * cell, y + oy * cell) & MONSTER_BLOCK == 0));
            if open && ring_of(x, y) == ring && !t.quiet(x, y) && taken.iter().all(|&(sx, sy)| d2(x, y, sx, sy) >= apart * apart) {
                taken.push((x, y));
                out.push((x, y));
                break;
            }
        }
    }
    out
}

impl Field {
    /// The camps: (centre in sub units, state).
    pub fn camps(&self) -> impl Iterator<Item = ((i32, i32), Camp)> + '_ {
        self.terrain.camps.iter().zip(self.realm.camps.iter()).map(|(&p, &c)| (p, c))
    }

    fn hero_in(&self, x: i32, y: i32, px: i32) -> bool {
        let r = (px * SUB) as i64;
        self.live.iter().any(|&q| self.heroes[q as usize].alive() && d2(self.heroes[q as usize].x, self.heroes[q as usize].y, x, y) <= r * r)
    }

    /// Each tick (a field with births, not a vault or the yard): stand, hold asleep, wake, and forget a lost captain.
    pub(crate) fn camps_step(&mut self) {
        if self.realm.vault.is_some() || self.pvp.yard || !self.births {
            return;
        }
        for k in 0..self.terrain.camps.len().min(CAMPS) {
            let (x, y) = self.terrain.camps[k];
            let c = self.realm.camps[k];
            match c.state {
                CAMP_WAITING if c.left > 0 => self.realm.camps[k].left -= 1,
                CAMP_WAITING => {
                    if !self.live.is_empty() && !self.hero_in(x, y, CAMP_CLEAR_PX) && self.free.len() > CAMP_GUARDS as usize + 1 {
                        self.camp_stand(k, x, y);
                    }
                }
                _ => {
                    let s = c.captain as usize;
                    if s >= self.m.hp.len() || self.m.hp[s] == 0 || self.m.flags[s] & CAMP == 0 {
                        self.realm.camps[k] = Camp { state: CAMP_WAITING, left: CAMP_EVERY, captain: 0 };
                    } else if c.state == CAMP_ASLEEP && self.hero_in(x, y, CAMP_WAKE_PX) {
                        let mut folk = Vec::new();
                        self.in_circle(x, y, (CAMP_GUARD_MAX_PX + 80) * SUB, |i| folk.push(i));
                        for i in folk {
                            if i != s {
                                self.m.flags[i] &= !CAMP;
                            }
                        }
                        self.realm.camps[k].state = CAMP_AWAKE;
                        self.events.push(Event::Camp { index: k as u8, state: CAMP_WOKE });
                    } else if c.state == CAMP_ASLEEP {
                        let mut folk = Vec::new();
                        self.in_circle(x, y, (CAMP_GUARD_MAX_PX + 80) * SUB, |i| folk.push(i));
                        for i in folk {
                            if self.m.flags[i] & CAMP != 0 {
                                self.m.stun[i] = self.m.stun[i].max(2);
                            }
                        }
                        self.m.stun[s] = self.m.stun[s].max(2);
                    } else if !self.hero_in(self.m.x[s], self.m.y[s], CAMP_WAKE_PX) {
                        self.m.stun[s] = self.m.stun[s].max(2);
                    }
                }
            }
        }
    }

    /// Camp `k` stands at (x, y): its captain in the middle, its guards round him.
    fn camp_stand(&mut self, k: usize, x: i32, y: i32) {
        let row = &FIELDS[self.field as usize];
        let level = level_at(self.field, x, y).saturating_add(CAMP_LEVEL_UP).min(CLASS_LEVEL_MAX);
        // Its own stream from the tick, the camp and the map: the field's generator is left as it was.
        let mut rng = (self.tick as u64).wrapping_mul(0x9E37_79B9_7F4A_7C15) ^ ((k as u64) << 56) ^ self.terrain.hash;
        let r = rng_next(&mut rng);
        let lead = row.first_kind + (r % row.kind_count as u64) as u8;
        let Some(captain) = self.free.pop() else { return };
        self.birth(captain as usize, lead, level, ELITE | CHAMPION | CAMP, x, y);
        self.spawned.push(captain);
        let (lo, hi) = (CAMP_GUARD_MIN_PX, CAMP_GUARD_MAX_PX);
        let mut made = 0;
        for _ in 0..CAMP_GUARDS * 4 {
            if made == CAMP_GUARDS {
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
            let flags = if made < CAMP_ELITES { ELITE | CAMP } else { CAMP };
            self.birth(slot as usize, kind, level, flags, gx, gy);
            self.spawned.push(slot);
            made += 1;
        }
        self.realm.camps[k] = Camp { state: CAMP_ASLEEP, left: 0, captain };
        self.events.push(Event::Camp { index: k as u8, state: CAMP_STOOD });
    }

    /// A `CAMP` monster died in slot `slot`: if it led a camp, the camp is broken and its sharers paid.
    pub(crate) fn camp_dead(&mut self, slot: u32, level: u8, credited: &[u16]) {
        let Some(k) = self.realm.camps.iter().position(|c| c.state != CAMP_WAITING && c.captain == slot) else { return };
        self.realm.camps[k] = Camp { state: CAMP_WAITING, left: CAMP_EVERY, captain: 0 };
        self.events.push(Event::Camp { index: k as u8, state: CAMP_BROKEN });
        let list: Vec<(u16, u32)> = credited.iter().map(|&q| (q, 1)).collect();
        if !list.is_empty() {
            self.pay(R_CAMP, self.field, level, 0, list, crate::tide::coin_at(COIN_CAMP, level), usize::MAX);
        }
    }
}
