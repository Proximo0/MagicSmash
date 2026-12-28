//! The input phase: every present hero in id order: timers, HEALTH REGEN, potions, skills that need no
//! monster, movement, the weapon's charge, the gate, banking, and the DOWNED, raised and FALLEN.

use crate::events::Event;
use crate::hero::*;
use crate::mods::*;
use crate::tables::*;
use crate::util::{d2, grid_box, pct};
use crate::{FIELD, Field, PCELL_SHIFT, PCELLS_W, SUB, Zone};

/// One tick of walking in direction `dir` (0 none, 1..8) at `move_pct` percent more speed, sliding along
/// walls. The simulation and the client's prediction both move a hero with this and nothing else.
pub fn walk_step(terrain: &crate::Terrain, move_pct: i32, x: i32, y: i32, dir: usize) -> (i32, i32) {
    let (ux, uy) = DIRS[dir.min(8)];
    if (ux, uy) == (0, 0) {
        return (x, y);
    }
    let step = (HERO_STEP as i64 * (100 + move_pct).max(MIN_SPEED_PCT) as i64 / 100) as i32;
    let s = if ux != 0 && uy != 0 { step * DIAG_NUM / DIAG_DEN } else { step };
    terrain.slide(x, y, x + ux * s, y + uy * s)
}

impl Field {
    /// The input phase: every present hero in id order.
    pub(crate) fn phase_heroes(&mut self, inputs: &[u16]) {
        let tick = self.tick;
        // Timers run down for everyone first, so an effect cast on a later hero this tick is not cut short.
        for h in self.heroes.iter_mut().filter(|h| h.present) {
            for t in h.fx.iter_mut() {
                *t = t.saturating_sub(1);
            }
            for t in h.cooldowns.iter_mut() {
                *t = t.saturating_sub(1);
            }
            for t in h.belt_rest.iter_mut() {
                *t = t.saturating_sub(1);
            }
        }
        self.graves_tick();
        for i in 0..self.heroes.len() {
            if !self.heroes[i].present {
                continue;
            }
            let inp = inputs.get(i).copied().unwrap_or(0);
            let m = self.mods[i];
            let calm = self.neutral_at(self.heroes[i].x, self.heroes[i].y);
            let h = &mut self.heroes[i];
            let prev = h.input;
            h.input = inp;
            crate::emote::start(h, inp, prev);
            h.fired = false;
            h.cast = 0;
            h.dash_from = None;
            if tick % LEECH_EVERY == 0 {
                h.leech = 0;
            }
            if h.downed > 0 {
                h.moving = false;
                h.hold = 0;
                self.downed_tick(i);
                continue;
            }
            // Her mount (`ride`): a skill pressed in the saddle only gets her down.
            let inp = crate::ride::ride_input(h, inp, prev);
            let id = i as u16;
            // HEALTH REGEN: every hero's own and her gear's, but not on neutral ground (ward.rs).
            if m.regen_tenths > 0 && h.health < h.max_health && !calm {
                h.regen += h.max_health * m.regen_tenths;
                let add = h.regen / REGEN_DEN;
                h.regen %= REGEN_DEN;
                h.health = (h.health + add).min(h.max_health);
            }
            // Potions: a slot bit newly pressed.
            for slot in 0..BELT {
                let bit = IN_POTION1 << slot;
                if inp & bit != 0 && prev & bit == 0 {
                    self.drink(i, slot);
                }
            }
            // Skills: held bits fire when ready.
            for (slot, bit) in [IN_SKILL1, IN_SKILL2, IN_ULT].into_iter().enumerate() {
                if inp & bit != 0 {
                    self.cast(i, slot, &m);
                }
            }
            let h = &mut self.heroes[i];
            // Movement, sliding along walls.
            let dir = (inp & IN_DIR).min(8) as usize;
            let (ux, uy) = DIRS[dir];
            h.moving = dir != 0;
            h.idle = if dir != 0 { 0 } else { h.idle.saturating_add(1) };
            if dir != 0 {
                h.dir = dir as u8;
                if ux < 0 {
                    h.facing_left = true;
                } else if ux > 0 {
                    h.facing_left = false;
                }
                (h.x, h.y) = walk_step(&self.terrain, m.move_pct, h.x, h.y, dir);
            }
            crate::emote::age(h);
            crate::ride::ride_age(h);
            // A shrine of a quiet zone (rules 6, quiet zones).
            self.touch_shrines(i);
            self.touch_chest(i, inp);
            self.touch_tale(i, inp);
            self.touch_node(i, inp, prev);
            self.touch_curse(i, inp, prev);
            self.touch_grave(i, inp);
            // THE DESCENT: a field's crypt stair (down), and in its vault the blessing stones and THE WAY UP.
            if self.touch_descent(i, inp, prev) {
                continue;
            }
            let h = &mut self.heroes[i];
            // The weapon (still in the saddle).
            let every = h.class_row().weapon.every * 100;
            if !crate::ride::riding(h) {
                h.charge = (h.charge + (100 + m.as_pct).max(MIN_SPEED_PCT) as u32).min(every);
            }
            if h.charge >= every && !crate::ride::riding(h) {
                h.charge -= every;
                h.fired = true;
            }
            // Walking out of the gate banks and leaves.
            let (gx, gy) = self.terrain.gate;
            if uy > 0 && d2(h.x, h.y, gx, gy) <= (GATE_PX * SUB) as i64 * (GATE_PX * SUB) as i64 {
                let (coin, xp) = h.bank();
                if h.grave.stands() {
                    self.left_graves.push((id, h.grave));
                }
                // The slot is emptied as `leave` does: the save holds nothing of a hero who is gone, so the
                // running field must not either.
                *h = Hero::default();
                self.forget_slot(id);
                self.events.push(Event::Bank { hero: id, coin, xp, waystone: NO_WAYSTONE });
                self.events.push(Event::Leave { hero: id });
                continue;
            }
            // Banking: interact held within 48 px of a waystone for 3 s, unhurt.
            let near = self.terrain.waystones.iter().position(|&(wx, wy)| d2(h.x, h.y, wx, wy) <= (WAYSTONE_PX * SUB) as i64 * (WAYSTONE_PX * SUB) as i64);
            // The BLOOD MARK's rite (section 14): interact with the mark bit held, 5 s; it never banks. Changing
            // between the rite and banking starts the hold over.
            if (inp ^ prev) & crate::pvp::IN_MARK != 0 {
                h.hold = 0;
            }
            match near {
                None => {
                    h.hold = 0;
                    h.banked = false;
                }
                Some(_) if inp & IN_INTERACT != 0 && inp & crate::pvp::IN_MARK != 0 => {
                    if !h.hurt {
                        h.hold += 1;
                    }
                    if h.hold >= crate::pvp::MARK_HOLD {
                        h.hold = 0;
                        self.mark_rite(i);
                    }
                }
                Some(w) if inp & IN_INTERACT != 0 => {
                    // A hit pauses the hold for that tick; it does not start it over.
                    if !h.hurt {
                        h.hold += 1;
                    }
                    if h.hold >= BANK_HOLD {
                        h.hold = 0;
                        if h.banked && h.waystone == w as u8 {
                            // What she carries since the last bank goes in as she leaves.
                            let (coin, xp) = h.bank();
                            if coin > 0 || xp > 0 {
                                self.events.push(Event::Bank { hero: id, coin, xp, waystone: w as u8 });
                            }
                            if h.grave.stands() {
                                self.left_graves.push((id, h.grave));
                            }
                            *h = Hero::default();
                            self.forget_slot(id);
                            self.events.push(Event::Leave { hero: id });
                            continue;
                        } else {
                            let (coin, xp) = h.bank();
                            h.waystone = w as u8;
                            h.banked = true;
                            self.events.push(Event::Bank { hero: id, coin, xp, waystone: w as u8 });
                        }
                    }
                }
                Some(_) => h.hold = 0,
            }
        }
    }

    /// A DOWNED hero's tick: raised by allies standing near, or FALLEN when time runs out.
    fn downed_tick(&mut self, i: usize) {
        let tick = self.tick;
        let (x, y) = (self.heroes[i].x, self.heroes[i].y);
        let r = RAISE_PX * SUB;
        let mut best: Option<(u32, u16)> = None;
        let heroes = &self.heroes;
        let mods = &self.mods;
        grid_box(&self.hgrid, PCELLS_W, PCELL_SHIFT, x - r, y - r, x + r, y + r, |q| {
            let qh = &heroes[q as usize];
            if q as usize != i && qh.alive() && d2(qh.x, qh.y, x, y) <= r as i64 * r as i64 && self.may_help(q as usize, i) {
                let rate = mods[q as usize].raise_pct;
                if best.is_none_or(|(b, bq)| rate > b || (rate == b && (q as u16) < bq)) {
                    best = Some((rate, q as u16));
                }
            }
        });
        let vault = self.realm.vault.is_some();
        let h = &mut self.heroes[i];
        // In a vault there is no waystone to wake at: the downed wait to be raised until the run ends.
        if !(vault && h.downed == 1) {
            h.downed -= 1;
        }
        match best {
            Some((rate, by)) => {
                h.raise += rate;
                if h.raise >= RAISE_NEED {
                    rise_up(h, RISE_HEALTH_PCT);
                    h.active = tick;
                    self.events.push(Event::Raise { hero: i as u16, by });
                    return;
                }
            }
            None => h.raise = h.raise.saturating_sub(RAISE_DRAIN),
        }
        if h.downed > 0 {
            return;
        }
        // Not raised in time: PHOENIX ASH, or FALLEN.
        if !h.phoenix_used {
            if let Some(slot) = h.belt.iter().position(|&(p, n)| p == P_PHOENIX && n > 0) {
                h.phoenix_used = true;
                h.belt[slot].1 -= 1;
                let PotionFx::Phoenix(p) = POTIONS[P_PHOENIX as usize].fx else { unreachable!() };
                rise_up(h, p);
                let left = h.belt[slot].1;
                self.events.push(Event::Potion { hero: i as u16, slot: slot as u8, left });
                return;
            }
        }
        // FALLEN (rules 7): all she carries stays at her gravestone where she fell, but what the hero who downed
        // her takes; she wakes at her waystone.
        let lost = h.coin;
        h.coin = 0;
        let got = self.plunder(i, lost);
        let (field, graves) = (self.field, self.graves_here());
        let h = &mut self.heroes[i];
        let xp = if graves { h.bury(field, lost - got) } else { 0 };
        let (wx, wy) = self.terrain.waystones.get(h.waystone as usize).copied().unwrap_or(self.terrain.gate);
        h.x = wx;
        h.y = wy;
        h.raise = 0;
        h.health = h.max_health;
        self.events.push(Event::Fallen { hero: i as u16, coin: lost, xp });
    }

    fn drink(&mut self, i: usize, slot: usize) {
        let h = &mut self.heroes[i];
        let (p, n) = h.belt[slot];
        let Some(row) = potion_row(p) else {
            return;
        };
        if n == 0 || h.belt_rest[slot] > 0 {
            return;
        }
        match row.fx {
            PotionFx::Heal(pc) => {
                let amount = pct(h.max_health, pc as i64);
                h.heal(amount, self.tick);
            }
            PotionFx::Effect(fx) => h.fx[fx as usize] = EFFECTS[fx as usize].ticks,
            PotionFx::Ready(mask) => (0..3).filter(|s| mask & 1 << s != 0).for_each(|s| h.cooldowns[s] = 0),
            PotionFx::Phoenix(_) => return,
        }
        h.belt[slot].1 -= 1;
        h.belt_rest[slot] = row.rest;
        let left = h.belt[slot].1;
        self.events.push(Event::Potion { hero: i as u16, slot: slot as u8, left });
    }

    /// Casts the skill in a slot if she has it and it is ready. Acts that need no monster happen now;
    /// the rest (rings, drops, dashes' damage, volleys, curses) in the fight phase from `cast`.
    fn cast(&mut self, i: usize, slot: usize, m: &Mods) {
        let tick = self.tick;
        let h = &self.heroes[i];
        let Some(sk) = h.skill(slot) else { return };
        if h.cooldowns[slot] > 0 {
            return;
        }
        let row = &SKILLS[sk as usize];
        let cdr = m.cdr_pct;
        let rank = h.rank_pct(sk);
        let (hx, hy, dir) = (h.x, h.y, h.dir);
        self.heroes[i].cooldowns[slot] = pct(row.cooldown, (100 - cdr) as i64).max(1);
        self.heroes[i].cast |= 1 << slot;
        self.events.push(Event::Skill { hero: i as u16, which: slot as u8 + 1 });
        match row.act {
            Act::HealSelf { pct: p } => {
                let h = &mut self.heroes[i];
                let amount = pct(pct(h.max_health, p as i64), rank as i64);
                h.heal(amount, tick);
            }
            Act::SelfEffect { fx } => {
                self.heroes[i].fx[fx as usize] = pct(EFFECTS[fx as usize].ticks as u32, rank as i64).min(u16::MAX as u32) as u16;
            }
            Act::GroupEffect { px, fx } => {
                let ticks = pct(EFFECTS[fx as usize].ticks as u32, rank as i64).min(u16::MAX as u32) as u16;
                for q in self.allies_within(hx, hy, px, true) {
                    if !self.may_help(i, q) {
                        continue;
                    }
                    let qh = &mut self.heroes[q];
                    qh.fx[fx as usize] = qh.fx[fx as usize].max(ticks);
                }
            }
            Act::GroupHeal { px, pct: p } => {
                for q in self.allies_within(hx, hy, px, false) {
                    if !self.may_help(i, q) {
                        continue;
                    }
                    let qh = &mut self.heroes[q];
                    if qh.downed > 0 {
                        rise_up(qh, RISE_HEALTH_PCT);
                        self.events.push(Event::Raise { hero: q as u16, by: i as u16 });
                    } else {
                        let amount = pct(pct(qh.max_health, p as i64), rank as i64);
                        let healed = qh.heal(amount, tick);
                        if q != i {
                            self.credit(i, healed);
                        }
                    }
                }
                self.heroes[i].active = tick;
            }
            Act::Dash { len, zone, along_move, .. } => {
                let _ = along_move;
                let (ux, uy) = DIRS[dir as usize];
                let l = len * SUB;
                let (lx, ly) = if ux != 0 && uy != 0 { (l * DIAG_NUM / DIAG_DEN, l * DIAG_NUM / DIAG_DEN) } else { (l, l) };
                let (ex, ey, _) = self.terrain.line_end(hx, hy, hx + ux * lx, hy + uy * ly);
                let h = &mut self.heroes[i];
                h.dash_from = Some((hx, hy));
                h.x = ex.clamp(0, FIELD - 1);
                h.y = ey.clamp(0, FIELD - 1);
                h.fx[FX_DASH as usize] = EFFECTS[FX_DASH as usize].ticks;
                if zone != NONE {
                    self.add_zone(i, zone, hx, hy, rank, m);
                }
            }
            Act::Zone { zone, reach: 0 } => self.add_zone(i, zone, hx, hy, rank, m),
            _ => {}
        }
    }

    /// Present, up heroes within `px` of a point, by id (the downed too when `with_downed` is false and
    /// they are present: SANCTUARY raises them).
    pub(crate) fn allies_within(&self, x: i32, y: i32, px: i32, only_up: bool) -> Vec<usize> {
        let r = px * SUB;
        let mut v = Vec::new();
        // The hero grid holds only the living; the downed are found by a scan (few).
        grid_box(&self.hgrid, PCELLS_W, PCELL_SHIFT, x - r, y - r, x + r, y + r, |q| {
            let qh = &self.heroes[q as usize];
            if qh.alive() && d2(qh.x, qh.y, x, y) <= r as i64 * r as i64 {
                v.push(q as usize);
            }
        });
        if !only_up {
            for (q, qh) in self.heroes.iter().enumerate() {
                if qh.present && qh.downed > 0 && d2(qh.x, qh.y, x, y) <= r as i64 * r as i64 {
                    v.push(q);
                }
            }
        }
        v.sort_unstable();
        v.dedup();
        v
    }

    pub(crate) fn add_zone(&mut self, owner: usize, zone: u8, x: i32, y: i32, rank: u32, m: &Mods) {
        if self.zones.len() >= ZONE_POOL {
            return;
        }
        let row = &ZONES[zone as usize];
        let per_act = row.dmg_s * ZONE_EVERY / TICK_HZ;
        // Like every hero damage: the weapon's item level, then the power product.
        let lvl = weapon_pct(self.heroes[owner].sheet.weapon_level_top(self.top_level()));
        let dmg = (per_act as u64 * lvl / 100 * m.power / POWER_ONE * rank as u64 / 100) as u32;
        let heal_tenths = row.heal_s * 10 * ZONE_EVERY / TICK_HZ * rank / 100;
        let px = row.px * m.size_pct as i32 / 100;
        let ticks = pct(row.ticks as u32, rank as i64).min(u16::MAX as u32) as u16;
        self.zones.push(Zone { x, y, px, kind: zone, owner: owner as u16, left: ticks, age: 0, dmg, heal_tenths });
    }
}
