//! Rites (rules 6, public events): a field posts a ritual circle on open ground a short walk from a hero, every
//! `RITE_EVERY`. The first hero to step inside begins it: for `RITE_SECS` a surge is born round it, and every monster
//! that dies inside the circle counts. Reach the goal (more for each hero inside when it began) and every hero up
//! near it is paid its chest (`R_RITE`); run out of time and it fails. A posted rite nobody begins fades.
//! Everyone near shares one count and one chest each, so strangers gain by fighting together.

use crate::events::Event;
use crate::tables::*;
use crate::terrain::level_at;
use crate::util::{d2, isqrt, rng_next};
use crate::{CELL_SHIFT, FIELD, Field, SUB};

/// A field's rite: its state (`RITE_WAIT`, `RITE_POSTED`, `RITE_RUNNING`), the ticks left in it, its centre (sub
/// units), the kills made and the kills asked.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Rite {
    pub state: u8,
    pub left: u32,
    pub x: i32,
    pub y: i32,
    pub kills: u32,
    pub goal: u32,
}

impl Rite {
    pub fn new() -> Rite {
        Rite { state: RITE_WAIT, left: RITE_FIRST, ..Rite::default() }
    }

}

impl Field {
    /// The field's rite.
    pub fn rite(&self) -> Rite {
        self.realm.rite
    }

    /// Posts a rite at (x, y) now (tests, the debug menu).
    pub fn post_rite(&mut self, x: i32, y: i32) {
        self.realm.rite = Rite { state: RITE_POSTED, left: RITE_POST, x, y, kills: 0, goal: 0 };
        self.events.push(Event::Rite { state: RITE_POST_EV, kills: 0, goal: 0 });
    }

    fn heroes_within(&self, x: i32, y: i32, px: i32) -> Vec<u16> {
        let r = (px * SUB) as i64;
        self.live.iter().copied().filter(|&q| self.heroes[q as usize].alive() && d2(self.heroes[q as usize].x, self.heroes[q as usize].y, x, y) <= r * r).collect()
    }

    /// Each tick (a field with births, not a vault or the yard): wait, post, begin, then win or fail.
    pub(crate) fn rite_step(&mut self) {
        if self.realm.vault.is_some() || self.pvp.yard {
            return;
        }
        let mut r = self.realm.rite;
        r.left = r.left.saturating_sub(1);
        match r.state {
            RITE_WAIT if r.left == 0 && self.births => match self.rite_spot() {
                Some((x, y)) => return self.post_rite(x, y),
                None => r.left = 1,
            },
            RITE_POSTED => {
                let inside = self.heroes_within(r.x, r.y, RITE_PX).len() as u32;
                if inside > 0 {
                    let goal = (RITE_GOAL + RITE_GOAL_PER_HERO * (inside - 1)).min(RITE_GOAL_MAX);
                    r = Rite { state: RITE_RUNNING, left: RITE_SECS, kills: 0, goal, ..r };
                    self.events.push(Event::Rite { state: RITE_BEGAN, kills: 0, goal });
                } else if r.left == 0 {
                    self.events.push(Event::Rite { state: RITE_FADED, kills: 0, goal: 0 });
                    r = Rite { state: RITE_WAIT, left: RITE_EVERY, ..Rite::default() };
                }
            }
            RITE_RUNNING if r.kills >= r.goal || r.left == 0 => {
                let won = r.kills >= r.goal;
                if won {
                    let list: Vec<(u16, u32)> = self.heroes_within(r.x, r.y, RITE_NEAR_PX).into_iter().map(|q| (q, 1)).collect();
                    if !list.is_empty() {
                        let level = level_at(self.field, r.x, r.y);
                        self.pay(R_RITE, self.field, level, 0, list, crate::tide::coin_at(COIN_RITE, level), usize::MAX);
                    }
                }
                self.events.push(Event::Rite { state: if won { RITE_WON } else { RITE_FAILED }, kills: r.kills, goal: r.goal });
                r = Rite { state: RITE_WAIT, left: RITE_EVERY, ..Rite::default() };
            }
            _ => {}
        }
        self.realm.rite = r;
    }

    /// A monster died at (x, y): inside a running rite's circle it counts.
    pub(crate) fn rite_kill(&mut self, x: i32, y: i32) {
        let r = &mut self.realm.rite;
        let px = (RITE_PX * SUB) as i64;
        if r.state == RITE_RUNNING && r.kills < r.goal && d2(x, y, r.x, r.y) <= px * px {
            r.kills += 1;
        }
    }

    /// The running rite's centre, for the surge.
    pub(crate) fn rite_running(&self) -> Option<(i32, i32)> {
        let r = &self.realm.rite;
        (r.state == RITE_RUNNING).then_some((r.x, r.y))
    }

    /// Open, not quiet ground `RITE_SPOT_MIN_PX` to `RITE_SPOT_MAX_PX` from a random hero (near enough to see on
    /// the map and walk to), the circle's middle clear of walls.
    fn rite_spot(&mut self) -> Option<(i32, i32)> {
        if self.live.is_empty() {
            return None;
        }
        for _ in 0..RITE_TRIES {
            let r = rng_next(&mut self.rng);
            let h = &self.heroes[self.live[(r % self.live.len() as u64) as usize] as usize];
            let hi = RITE_SPOT_MAX_PX;
            let span = (hi * 2 + 1) as u64;
            let (dx, dy) = (((r >> 8) % span) as i32 - hi, ((r >> 32) % span) as i32 - hi);
            let d = isqrt((dx as i64).pow(2) + (dy as i64).pow(2));
            let (x, y) = (h.x + dx * SUB, h.y + dy * SUB);
            let edge = RITE_PX * SUB;
            if d < RITE_SPOT_MIN_PX as i64 || d > hi as i64 || x < edge || y < edge || x > FIELD - edge || y > FIELD - edge || self.terrain.quiet(x, y) {
                continue;
            }
            let cell = 1 << CELL_SHIFT;
            if (-2..=2).all(|oy| (-2..=2).all(|ox| self.terrain.at(x + ox * cell, y + oy * cell) & MONSTER_BLOCK == 0)) {
                return Some((x, y));
            }
        }
        None
    }
}
