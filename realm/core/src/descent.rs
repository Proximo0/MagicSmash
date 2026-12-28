//! THE DESCENT (rules 10, the descent): a crypt stair in every field (beside its middle waystone) leads down into a
//! vault of floors under the realm. A hero steps down by pressing interact on the stair: she banks and leaves the
//! field as at the gate, and her client opens the descent's vault (`VAULT_DESCENT`; a party-mate already below is
//! joined). Each floor is a fight (`DESCENT_FIGHT` of births of a deeper field's kinds, two levels deeper a floor),
//! then its WARDEN (a boss, `DESCENT_WARDENS`) rises at the heart. Slay it: the floor is cleared, its share of coin goes
//! into the party's HOARD, the rest of the floor's horde crumbles and for `DESCENT_REST` there is a choice. Three
//! blessing stones stand by the heart (each hero may take one each rest: a gift that lasts the descent), and THE WAY
//! UP opens south of it: interact there and she climbs out with the hoard (a vault chest, more rolls the deeper she
//! went). Stay, and when the rest is over the party goes down to the next floor. Every hero down at once: the run is
//! lost and the dark keeps all but `DESCENT_LOSS_PCT` of the hoard. The tenth floor's warden is THE ARCHLICH; slaying
//! it wins the descent and pays everyone below.
//!
//! Every draw (the blessings offered) is a stateless `mix` of the field's seed and the floor, never `Field::rng`.

use crate::events::Event;
use crate::hero::Hero;
use crate::monster::{BOSS, level_scale};
use crate::state::{R, W};
use crate::tables::*;
use crate::tide::coin_at;
use crate::util::{d2, mix};
use crate::{Field, RUN_WON, SUB};

/// The descent's state in its vault: the floor (1..), its phase, ticks left in it, the base level (the deepest hero's
/// at the start), the hoard (coin for each hero), the three blessings offered this rest and who took one (hero ids
/// as bits), and the floors cleared.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Descent {
    pub floor: u8,
    pub phase: u8,
    pub left: u32,
    pub level: u8,
    pub hoard: u32,
    pub boons: [u8; 3],
    pub taken: u64,
    pub cleared: u8,
    /// A field's stair set down elsewhere (`Field::post_stair`, a dev placement; sub units, (0, 0): beside the waystone).
    pub stair: (i32, i32),
    /// THE LAST CANDLE's flares spent (`DESCENT_CANDLES`).
    pub candles: u8,
}

const SALT: u64 = 0xDE5C_E117_0000_0000;

pub(crate) fn put(s: &crate::tide::Realm, w: &mut W) {
    let d = &s.descent;
    [d.floor, d.phase, d.level, d.cleared, d.candles].into_iter().chain(d.boons).for_each(|v| w.u8(v));
    w.u32(d.left);
    w.u32(d.hoard);
    w.u64(d.taken);
    w.i32(d.stair.0);
    w.i32(d.stair.1);
}

pub(crate) fn get(s: &mut crate::tide::Realm, r: &mut R) -> Option<()> {
    let (floor, phase, level, cleared, candles) = (r.u8()?, r.u8()?, r.u8()?, r.u8()?, r.u8()?);
    let boons = [r.u8()?, r.u8()?, r.u8()?];
    let (left, hoard, taken) = (r.u32()?, r.u32()?, r.u64()?);
    let stair = (r.i32()?, r.i32()?);
    if phase > DESCENT_OVER || floor > DESCENT_FLOORS || boons.iter().any(|&b| b as usize >= BOONS.len()) {
        return None;
    }
    s.descent = Descent { floor, phase, left, level, hoard, boons, taken, cleared, stair, candles };
    Some(())
}

/// A floor's monster level: the base, `DESCENT_LEVEL_PER_FLOOR` deeper a floor.
pub fn descent_level(base: u8, floor: u8) -> u8 {
    base.max(1).saturating_add(DESCENT_LEVEL_PER_FLOOR * floor.saturating_sub(1)).min(CLASS_LEVEL_MAX)
}

/// The field whose kinds walk a floor: the one of its level, one field deeper every two floors.
pub fn descent_field(base: u8, floor: u8) -> u8 {
    let home = (base.max(1) / 10).min(FIELDS.len() as u8 - 1);
    (home + floor.saturating_sub(1) / 2).min(FIELDS.len() as u8 - 1)
}

/// The hoard a floor adds for each hero (coin at the floor's level).
pub fn descent_floor_coin(base: u8, floor: u8) -> u32 {
    coin_at(DESCENT_FLOOR_COIN * floor as u32, descent_level(base, floor))
}

impl Field {
    /// The descent's state (a field that is not THE DESCENT's vault: all zero).
    pub fn descent(&self) -> Descent {
        self.realm.descent
    }

    /// This field is THE DESCENT's vault.
    pub fn descent_on(&self) -> bool {
        self.realm.vault.is_some_and(|v| v.vault == VAULT_DESCENT)
    }

    /// The crypt stair down of a field proper (beside its middle waystone, on open ground), sub units.
    pub fn descent_stair(&self) -> Option<(i32, i32)> {
        if self.realm.vault.is_some() || self.pvp.yard {
            return None;
        }
        if self.realm.descent.stair != (0, 0) {
            return Some(self.realm.descent.stair);
        }
        let (wx, wy) = *self.terrain.waystones.get(DESCENT_STAIR_WAYSTONE)?;
        Some(self.terrain.nearest_open(wx + DESCENT_STAIR_DX * SUB, wy + DESCENT_STAIR_DY * SUB))
    }

    /// Set the field's stair down at (x, y) instead (sub units; a dev placement, `--stair`).
    pub fn post_stair(&mut self, x: i32, y: i32) {
        self.realm.descent.stair = self.terrain.nearest_open(x, y);
    }

    /// The three blessing stones' places and THE WAY UP's, in the descent's vault (sub units).
    pub fn descent_stones(&self) -> [(i32, i32); 3] {
        let (hx, hy) = self.terrain.heart;
        BOON_STONES.map(|(dx, dy)| self.terrain.nearest_open(hx + dx * SUB, hy + dy * SUB))
    }
    pub fn descent_way_up(&self) -> (i32, i32) {
        let (hx, hy) = self.terrain.heart;
        self.terrain.nearest_open(hx, hy + WAY_UP_DY * SUB)
    }

    /// The births of a descent's floor: (target, kinds' first and count, level). Births only while it is fought.
    pub(crate) fn descent_births(&self) -> Option<(u32, u8, u8, u8)> {
        let d = &self.realm.descent;
        if !self.descent_on() || !(d.phase == DESCENT_FIGHT || d.phase == DESCENT_WARDEN) {
            return None;
        }
        let n = self.heroes.iter().filter(|h| h.present).count() as u32;
        let mut target = DESCENT_TARGET + DESCENT_TARGET_PER_HERO * n.saturating_sub(1) + DESCENT_TARGET_PER_FLOOR * (d.floor as u32 - 1);
        if d.phase == DESCENT_WARDEN {
            target = target * DESCENT_WARDEN_HORDE_PCT / 100;
        }
        let row = &FIELDS[descent_field(d.level, d.floor) as usize];
        Some((target, row.first_kind, row.kind_count, descent_level(d.level, d.floor)))
    }

    /// A warden's call finds the floor full: its horde's target and `DESCENT_CALL_ROOM` more are alive (never
    /// outside THE DESCENT).
    pub(crate) fn descent_full(&self) -> bool {
        self.descent_births().is_some_and(|(target, ..)| self.alive >= target + DESCENT_CALL_ROOM)
    }

    /// Each tick of the descent's vault (from `vault_begin`, the run going): the floor's fight, its warden, the rest.
    pub(crate) fn descent_step(&mut self, started_now: bool) {
        let mut d = self.realm.descent;
        if started_now {
            let level = self.heroes.iter().filter(|h| h.present).map(|h| h.class_level).max().unwrap_or(1);
            d = Descent { floor: 1, phase: DESCENT_FIGHT, left: DESCENT_FIGHT_TICKS, level, ..Descent::default() };
            self.realm.descent = d;
            self.events.push(Event::Descent { state: DESCENT_FLOOR_EV, floor: 1, n: 0, hero: u16::MAX });
            return;
        }
        d.left = d.left.saturating_sub(1);
        match d.phase {
            DESCENT_FIGHT if d.left == 0 => {
                d.phase = DESCENT_WARDEN;
                d.left = DESCENT_WARDEN_TICKS;
                self.realm.descent = d;
                self.descent_warden();
                self.events.push(Event::Descent { state: DESCENT_WARDEN_EV, floor: d.floor, n: DESCENT_WARDENS[d.floor as usize - 1], hero: u16::MAX });
                return;
            }
            // A warden that will not fall withers (no floor is fought for ever) and crumbles at the end of it, a kill
            // like any other (the party shares it as its contributions say).
            DESCENT_WARDEN if d.left == 0 => {
                if let Some((slot, max)) = self.boss().map(|b| (b.slot as usize, b.max_hp)) {
                    let step = (max / DESCENT_WITHER_TICKS).max(1);
                    let hp = &mut self.m.hp[slot];
                    if *hp > 0 {
                        *hp = hp.saturating_sub(step);
                        if *hp == 0 {
                            self.realm.descent = d;
                            self.process_kills(vec![(slot as u32, u16::MAX)]);
                            return;
                        }
                    }
                }
            }
            DESCENT_WARDEN if d.left == 1 => {
                self.events.push(Event::Descent { state: DESCENT_WITHER_EV, floor: d.floor, n: 0, hero: u16::MAX });
            }
            DESCENT_REST if d.left == 0 => {
                d = Descent { floor: d.floor + 1, phase: DESCENT_FIGHT, left: DESCENT_FIGHT_TICKS, taken: 0, ..d };
                self.events.push(Event::Descent { state: DESCENT_FLOOR_EV, floor: d.floor, n: 0, hero: u16::MAX });
            }
            _ => {}
        }
        self.realm.descent = d;
    }

    /// The floor's warden rises at the heart.
    fn descent_warden(&mut self) {
        let d = self.realm.descent;
        let which = DESCENT_WARDENS[d.floor as usize - 1];
        let level = descent_level(d.level, d.floor);
        let party = self.heroes.iter().filter(|h| h.present).count().max(1) as u64;
        let base = DESCENT_WARDEN_HP as u64 + DESCENT_WARDEN_HP_PER_HERO as u64 * (party - 1);
        let hp = level_scale(base as u32, level, HEALTH_PCT_PER_LEVEL) as u64 * BOSSES[which as usize].health_pct as u64 / 100;
        let (x, y) = self.terrain.nearest_open(self.terrain.heart.0, self.terrain.heart.1);
        self.spawn_boss(which, hp.clamp(1, u32::MAX as u64) as u32, level, x, y, 100, u64::MAX, false, d.floor as u32);
    }

    /// The warden died (from `boss_dead`): the floor is cleared, the hoard grows, the floor's horde crumbles, the rest
    /// begins with three blessings; the tenth floor's wins the descent.
    pub(crate) fn descent_cleared(&mut self) {
        let mut d = self.realm.descent;
        d.cleared = d.floor;
        d.hoard = d.hoard.saturating_add(descent_floor_coin(d.level, d.floor));
        // The floor's end lifts those struck down on it: the rest is for all of them.
        for h in self.heroes.iter_mut().filter(|h| h.present && !h.alive()) {
            crate::hero::rise_up(h, DESCENT_CLEARED_RISE_PCT);
        }
        for i in 0..self.m.hp.len() as u32 {
            if self.m.hp[i as usize] > 0 && self.m.flags[i as usize] & BOSS == 0 {
                self.remove_monster(i);
            }
        }
        if d.floor >= DESCENT_FLOORS {
            d.phase = DESCENT_OVER;
            self.realm.descent = d;
            self.events.push(Event::Descent { state: DESCENT_WON_EV, floor: d.floor, n: 0, hero: u16::MAX });
            let list: Vec<(u16, u32)> = self.heroes.iter().enumerate().filter(|(_, h)| h.present).map(|(i, _)| (i as u16, 1)).collect();
            self.descent_pay(list, d.hoard);
            if let Some(mut run) = self.realm.vault {
                run.state = RUN_WON;
                run.ended = self.tick;
                self.realm.vault = Some(run);
            }
            self.births = false;
            return;
        }
        let draw = mix(self.seed ^ SALT, d.floor as u64, d.cleared as u64, 3);
        let n = BOONS.len() as u64;
        let a = (draw % n) as u8;
        let b = ((a as u64 + 1 + (draw >> 16) % (n - 1)) % n) as u8;
        let mut c = ((draw >> 32) % n) as u8;
        while c == a || c == b {
            c = (c + 1) % n as u8;
        }
        d = Descent { phase: DESCENT_REST, left: DESCENT_REST_TICKS, boons: [a, b, c], taken: 0, ..d };
        self.realm.descent = d;
        self.events.push(Event::Descent { state: DESCENT_CLEARED_EV, floor: d.floor, n: 0, hero: u16::MAX });
    }

    /// The hoard for those in `list`: a vault chest with a roll more for each floor cleared (as seals), its coin.
    fn descent_pay(&mut self, list: Vec<(u16, u32)>, coin: u32) {
        let d = self.realm.descent;
        let seals = d.cleared.saturating_sub(1).min(VAULTS[VAULT_DESCENT as usize].seals_max);
        self.pay(R_VAULT_CHEST, descent_field(d.level, d.floor.max(1)), descent_level(d.level, d.floor.max(1)), seals, list, coin, usize::MAX);
    }

    /// Every hero down: THE LAST CANDLE flares if one is left (all rise, the dark round each burns away, and the
    /// floor goes on). True when it did; false: the run is lost (`descent_lost`).
    pub(crate) fn descent_candle(&mut self) -> bool {
        let mut d = self.realm.descent;
        if d.candles >= DESCENT_CANDLES || d.phase == DESCENT_OVER {
            return false;
        }
        d.candles += 1;
        self.realm.descent = d;
        let r = (DESCENT_CANDLE_PX * SUB) as i64;
        let mut spots = Vec::new();
        for h in self.heroes.iter_mut().filter(|h| h.present) {
            crate::hero::rise_up(h, DESCENT_CANDLE_HEALTH_PCT);
            spots.push((h.x, h.y));
        }
        for i in 0..self.m.hp.len() as u32 {
            let s = i as usize;
            if self.m.hp[s] > 0 && self.m.flags[s] & BOSS == 0 && spots.iter().any(|&(x, y)| d2(x, y, self.m.x[s], self.m.y[s]) <= r * r) {
                self.remove_monster(i);
            }
        }
        self.events.push(Event::Descent { state: DESCENT_CANDLE_EV, floor: d.floor, n: DESCENT_CANDLES - d.candles, hero: u16::MAX });
        true
    }

    /// Every hero down: the run is lost, the dark keeps all but a share of the hoard.
    pub(crate) fn descent_lost(&mut self) {
        let mut d = self.realm.descent;
        d.phase = DESCENT_OVER;
        self.realm.descent = d;
        self.events.push(Event::Descent { state: DESCENT_LOST_EV, floor: d.floor, n: 0, hero: u16::MAX });
        let coin = d.hoard * DESCENT_LOSS_PCT / 100;
        let list: Vec<(u16, u32)> = self.heroes.iter().enumerate().filter(|(_, h)| h.present).map(|(i, _)| (i as u16, 1)).collect();
        if coin > 0 && !list.is_empty() {
            self.pay(R_VAULT_LOSS, descent_field(d.level, d.floor.max(1)), descent_level(d.level, d.floor.max(1)), 0, list, coin, usize::MAX);
        }
    }

    /// Hero `i` (up, her input this tick `inp`, last tick's `prev`) at the stair, a blessing stone or THE WAY UP.
    /// True when she has left the field (the caller goes on to the next hero).
    pub(crate) fn touch_descent(&mut self, i: usize, inp: u16, prev: u16) -> bool {
        let pressed = inp & crate::hero::IN_INTERACT != 0 && prev & crate::hero::IN_INTERACT == 0;
        let (hx, hy) = (self.heroes[i].x, self.heroes[i].y);
        let near = |p: (i32, i32), px: i32| d2(hx, hy, p.0, p.1) <= (px * SUB) as i64 * (px * SUB) as i64;
        if let Some(stair) = self.descent_stair() {
            if pressed && near(stair, DESCENT_STAIR_PX) {
                self.events.push(Event::Descent { state: DESCENT_STAIR_EV, floor: 0, n: 0, hero: i as u16 });
                self.leave_by(i);
                return true;
            }
            return false;
        }
        if !self.descent_on() || self.realm.descent.phase != DESCENT_REST {
            return false;
        }
        let d = self.realm.descent;
        let bit = 1u64 << (i as u64 % 64);
        if d.taken & bit == 0 {
            let stones = self.descent_stones();
            if let Some(k) = (0..3).find(|&k| near(stones[k], BOON_PX)) {
                let boon = d.boons[k];
                self.realm.descent.taken |= bit;
                boon_give(&mut self.heroes[i], boon);
                self.events.push(Event::Descent { state: DESCENT_BOON_EV, floor: d.floor, n: boon, hero: i as u16 });
            }
        }
        if pressed && near(self.descent_way_up(), WAY_UP_PX) {
            self.events.push(Event::Descent { state: DESCENT_UP_EV, floor: d.floor, n: d.cleared, hero: i as u16 });
            self.descent_pay(vec![(i as u16, 1)], d.hoard);
            self.leave_by(i);
            return true;
        }
        false
    }

    /// She leaves as at the gate: banks what she carries, her stone kept for the realm, her slot emptied.
    fn leave_by(&mut self, i: usize) {
        let id = i as u16;
        let h = &mut self.heroes[i];
        let (coin, xp) = h.bank();
        if h.grave.stands() {
            self.left_graves.push((id, h.grave));
        }
        *h = Hero::default();
        self.forget_slot(id);
        self.events.push(Event::Bank { hero: id, coin, xp, waystone: NO_WAYSTONE });
        self.events.push(Event::Leave { hero: id });
    }
}

/// A blessing taken: its gift to her for the rest of the descent (a bonus, or her health whole).
pub fn boon_give(h: &mut Hero, boon: u8) {
    let b = &BOONS[boon as usize % BOONS.len()];
    if b.bonus < NBONUS {
        h.bonus[b.bonus] = h.bonus[b.bonus].saturating_add(b.amount);
    } else {
        h.health = h.max_health;
    }
}
