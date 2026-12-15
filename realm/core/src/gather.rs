//! Gathering (rules 6, gathering): ember veins, seams of the field's own material, patches of nightshade and cairns of the
//! dead, placed from the seed on the finished map in every field, and a fishing spot on each dry shore of every
//! glade's pond. An up hero holding interact within `GATHER_PX` of a ready node works it;
//! after the node's time she gathers it (a REWARD of `R_GATHER`, `seals` = the node's kind, for her alone) and it
//! runs out, growing back after its own time. Letting go, walking off or falling loses the work done. Now and then
//! a gathered node wakes a pack round it (`NODE_WAKE_*`; a cairn more often), so a node is never a safe place to
//! stand and wait. A fishing spot is: it lies in a glade, wakes nothing and is back in a moment, but a field's
//! ponds ask a FISHING level (`fish_gate`) before a line may be cast there.
//!
//! The nodes draw nothing from the field's rng: placing uses the seed's own stream, so a field's fight is the same
//! with them or without.

use crate::events::Event;
use crate::tables::*;
use crate::terrain::{Terrain, level_at, ring_of};
use crate::monster::ELITE;
use crate::reel::{HOOK_TICKS, REEL_GOING, REEL_LANDED, REEL_STEP_MS, Reel, bite_ms, reel_hand};
use crate::util::{d2, isqrt, rng_next};
use crate::{CELL_SHIFT, FIELD, Field, IN_INTERACT, SUB};

/// A node's state (`NODE_READY`, `NODE_SPENT`), ticks left to grow back, the work done on it and by whom
/// (`u16::MAX` none). A fishing spot's line: its `phase` (`FISH_*`), `wait` (ticks to the bite while waiting, ticks
/// since it while bitten) and the `reel`. `held` and `pressed` are only true inside a tick (set by the hero's input:
/// interact held, interact newly pressed; cleared by the step).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Node {
    pub state: u8,
    pub left: u32,
    pub work: u32,
    pub by: u16,
    pub held: bool,
    pub pressed: bool,
    pub phase: u8,
    pub wait: u32,
    pub reel: Reel,
}

impl Node {
    pub const fn ready() -> Node {
        Node { state: NODE_READY, left: 0, work: 0, by: u16::MAX, held: false, pressed: false, phase: FISH_NONE, wait: 0, reel: Reel::NONE }
    }
}

/// Where the nodes lie: `NODE_RINGS[k]` with kind `NODE_KINDS[k]`, a random open cell of its ring (its eight
/// neighbours open, not quiet) `NODE_APART_PX` from the sites, the quiet zones, the chests, the camps and the nodes
/// before it. One with no room in `NODE_TRIES` tries is left out. After them the fishing spots, on the two dry
/// shores of each glade's pond.
pub(crate) fn place_nodes(t: &Terrain, seed: u64) -> Vec<(i32, i32, u8)> {
    let mut rng = seed ^ 0x6A7E_0000_0000_0000 ^ ((t.field as u64) << 40);
    let mut taken: Vec<(i32, i32)> = vec![t.gate, t.heart];
    taken.extend_from_slice(&t.waystones);
    taken.extend_from_slice(&t.altars);
    taken.extend(t.quiet.iter().map(|z| (z.x, z.y)));
    taken.extend_from_slice(&t.chests);
    taken.extend_from_slice(&t.camps);
    let apart = (NODE_APART_PX * SUB) as i64;
    let mut out = Vec::new();
    for (k, &ring) in NODE_RINGS.iter().enumerate() {
        let (lo, hi) = match ring {
            RING_HEART => (500, HEART_PX - 150),
            RING_MIDDLE => (HEART_PX + 200, MIDDLE_PX - 200),
            _ => (MIDDLE_PX + 200, LEVEL_RIM_PX - 400),
        };
        for _ in 0..NODE_TRIES {
            let r = rng_next(&mut rng);
            let span = (hi * 2 + 1) as u64;
            let (dx, dy) = ((r % span) as i32 - hi, ((r >> 24) % span) as i32 - hi);
            let d = isqrt((dx as i64).pow(2) + (dy as i64).pow(2));
            if d < lo as i64 || d > hi as i64 {
                continue;
            }
            let (x, y) = (FIELD / 2 + dx * SUB, FIELD / 2 + dy * SUB);
            let cell = 1 << CELL_SHIFT;
            let open = (-1..=1).all(|oy| (-1..=1).all(|ox| t.at(x + ox * cell, y + oy * cell) & MONSTER_BLOCK == 0));
            if open && ring_of(x, y) == ring && !t.quiet(x, y) && taken.iter().all(|&(sx, sy)| d2(x, y, sx, sy) >= apart * apart) {
                taken.push((x, y));
                out.push((x, y, NODE_KINDS[k]));
                break;
            }
        }
    }
    out.extend(t.glades.iter().flat_map(|g| g.shores()).map(|(x, y)| (x, y, NODE_FISH)));
    out
}

impl Field {
    /// The nodes: (centre in sub units, kind, state).
    pub fn nodes(&self) -> impl Iterator<Item = ((i32, i32), u8, Node)> + '_ {
        self.terrain.nodes.iter().zip(self.realm.nodes.iter()).map(|(&(x, y, k), &n)| ((x, y), k, n))
    }

    /// An up hero holding interact within `GATHER_PX` of a ready node works it (the first such node; one hero a
    /// node, the first to start keeps it). Work begins only on a new press of interact (Curtis, 15 Dec 2026: no
    /// gathering with a key held down while she is away): a node done, the next needs her to let go and press
    /// again. A fishing spot is begun by a press (the cast), then her presses strike and her holding reels
    /// (`fish_step`).
    pub(crate) fn touch_node(&mut self, i: usize, inp: u16, prev: u16) {
        if inp & IN_INTERACT == 0 || !self.heroes[i].alive() {
            return;
        }
        let fresh = prev & IN_INTERACT == 0;
        let (x, y) = (self.heroes[i].x, self.heroes[i].y);
        let r = (GATHER_PX * SUB) as i64;
        let hit = self.terrain.nodes.iter().position(|&(nx, ny, _)| d2(x, y, nx, ny) <= r * r);
        if let Some(k) = hit
            && k < NODES
        {
            let fish = self.terrain.nodes[k].2 == NODE_FISH;
            let h = &self.heroes[i].sheet;
            if fish && h.gather[SK_FISHING].max(1) < fish_gate(self.field) {
                return;
            }
            let n = self.realm.nodes[k];
            if n.state != NODE_READY || (n.by != u16::MAX && n.by != i as u16) || (n.by == u16::MAX && !fresh) {
                return;
            }
            let mut n = Node { held: true, ..n };
            if n.by == u16::MAX {
                self.events.push(Event::Gather { index: k as u8, state: GATHER_BEGUN, hero: i as u16 });
                n.by = i as u16;
                if fish {
                    // The cast: the bite comes after a wait from the node's own stream (never the field's).
                    let mut rng = (self.tick as u64).wrapping_mul(0x9E6C_63D0_876A_9A47) ^ ((k as u64) << 48) ^ self.terrain.hash ^ 0xF15B;
                    n.phase = FISH_WAIT;
                    n.wait = (bite_ms(rng_next(&mut rng)) / REEL_STEP_MS).max(1);
                }
            } else {
                n.pressed = fresh;
            }
            self.realm.nodes[k] = n;
        }
    }

    /// The interact an attentive angler gives at fishing spot `k` this tick, her last tick's input being `prev`:
    /// a press to cast, nothing while she waits, a press on the bite, then `reel_hand` (tests and bots).
    pub fn angler_input(&self, k: usize, me: u16, prev: u16) -> u16 {
        let n = self.realm.nodes.get(k).copied().unwrap_or_default();
        let press = if prev & IN_INTERACT == 0 { IN_INTERACT } else { 0 };
        match n.phase {
            _ if n.by != me => press,
            FISH_WAIT => 0,
            FISH_BITTEN => press,
            _ if reel_hand(&n.reel) => IN_INTERACT,
            _ => 0,
        }
    }

    /// Ticks of work a node of `kind` asks of hero `by` (her gathering skill's level and her gems' GATHER SPEED;
    /// the base time for nobody).
    pub fn node_need(&self, kind: u8, by: u16) -> u32 {
        let (level, speed) = self.heroes.get(by as usize).map_or((1, 0), |h| (h.sheet.gather[kind as usize % NODE_SKILLS], h.bonus[B_GATHER_SPEED] as u32));
        node_work_at(kind, level, speed)
    }

    /// Each tick: worked nodes gain a tick of work (and pay when done), dropped work is lost, spent nodes grow back.
    pub(crate) fn nodes_step(&mut self) {
        for k in 0..self.terrain.nodes.len().min(NODES) {
            let kind = self.terrain.nodes[k].2;
            let n = self.realm.nodes[k];
            if n.state == NODE_SPENT {
                if n.left > 1 {
                    self.realm.nodes[k].left -= 1;
                } else {
                    self.realm.nodes[k] = Node::ready();
                    self.events.push(Event::Gather { index: k as u8, state: GATHER_GROWN, hero: u16::MAX });
                }
                continue;
            }
            if n.by == u16::MAX {
                continue;
            }
            if kind == NODE_FISH {
                self.fish_step(k, n);
                continue;
            }
            if !n.held {
                self.realm.nodes[k] = Node::ready();
                self.events.push(Event::Gather { index: k as u8, state: GATHER_DROPPED, hero: n.by });
                continue;
            }
            let work = n.work + 1;
            if work < self.node_need(kind, n.by) {
                self.realm.nodes[k] = Node { work, held: false, pressed: false, ..n };
                continue;
            }
            let (x, y) = self.node_done(k, kind, n.by);
            self.node_wake(k, x, y, n.by, if kind == NODE_CAIRN { CAIRN_WAKE_ONE_IN } else { NODE_WAKE_ONE_IN });
        }
    }

    /// Node `k` is gathered by `by`: it is spent and pays her (a REWARD of `R_GATHER` and the DONE event).
    fn node_done(&mut self, k: usize, kind: u8, by: u16) -> (i32, i32) {
        self.realm.nodes[k] = Node { state: NODE_SPENT, left: NODE_REGROW[kind as usize], ..Node::ready() };
        let (x, y, _) = self.terrain.nodes[k];
        let level = level_at(self.field, x, y);
        self.pay(R_GATHER, self.field, level, kind, vec![(by, 1)], 0, 1);
        self.events.push(Event::Gather { index: k as u8, state: GATHER_DONE, hero: by });
        (x, y)
    }

    /// A fishing spot's line, each tick (rules 6, fishing): she must stay up and at the water. Waiting, the bite
    /// comes when `wait` runs out (`GATHER_BITE`; a press before it scares the fish off); bitten, a press within
    /// `HOOK_TICKS` strikes and the reel begins, none and the fish is gone; reeling, interact held lifts the
    /// marker (`reel.rs`). Landed, the spot is gathered as any node; a fish lost or missed leaves the spot ready
    /// (`GATHER_MISSED`). A fishing spot never wakes a pack.
    fn fish_step(&mut self, k: usize, n: Node) {
        let by = n.by;
        let (x, y, _) = self.terrain.nodes[k];
        let r = (GATHER_PX * SUB) as i64;
        let there = self.heroes.get(by as usize).is_some_and(|h| h.present && h.alive() && d2(h.x, h.y, x, y) <= r * r);
        if !there {
            self.realm.nodes[k] = Node::ready();
            self.events.push(Event::Gather { index: k as u8, state: GATHER_DROPPED, hero: by });
            return;
        }
        let mut m = Node { held: false, pressed: false, ..n };
        let missed = match n.phase {
            FISH_WAIT if n.pressed => true,
            FISH_WAIT => {
                m.wait = n.wait.saturating_sub(1);
                if m.wait == 0 {
                    m.phase = FISH_BITTEN;
                    self.events.push(Event::Gather { index: k as u8, state: GATHER_BITE, hero: by });
                }
                false
            }
            FISH_BITTEN if n.pressed => {
                let level = self.heroes[by as usize].sheet.gather[SK_FISHING].max(1);
                let seed = (self.tick as u64).wrapping_mul(0xA24B_AED4_963E_E407) ^ ((k as u64) << 40) ^ self.terrain.hash ^ 0x2EE1;
                m.phase = FISH_REEL;
                m.reel = Reel::new(seed, level, fish_gate(self.field));
                false
            }
            FISH_BITTEN => {
                m.wait = n.wait + 1;
                m.wait > HOOK_TICKS
            }
            _ => match m.reel.step(n.held) {
                REEL_GOING => false,
                REEL_LANDED => {
                    self.node_done(k, NODE_FISH, by);
                    return;
                }
                _ => true,
            },
        };
        if missed {
            self.realm.nodes[k] = Node::ready();
            self.events.push(Event::Gather { index: k as u8, state: GATHER_MISSED, hero: by });
        } else {
            self.realm.nodes[k] = m;
        }
    }

    /// One time in `one_in` (`NODE_WAKE_ONE_IN`; a cairn's `CAIRN_WAKE_ONE_IN`) a gathered node wakes a pack round
    /// it. Its own stream from the tick, the node and the map: the field's generator is left as it was.
    fn node_wake(&mut self, k: usize, x: i32, y: i32, by: u16, one_in: u64) {
        if self.realm.vault.is_some() || self.pvp.yard || !self.births {
            return;
        }
        let mut rng = (self.tick as u64).wrapping_mul(0xD1B5_4A32_D192_ED03) ^ ((k as u64) << 52) ^ self.terrain.hash ^ 0x6A7E;
        if rng_next(&mut rng) % one_in != 0 {
            return;
        }
        let row = &FIELDS[self.field as usize];
        let level = level_at(self.field, x, y).saturating_add(NODE_WAKE_LEVEL_UP).min(CLASS_LEVEL_MAX);
        let (lo, hi) = (NODE_WAKE_MIN_PX, NODE_WAKE_MAX_PX);
        let mut made = 0;
        for _ in 0..NODE_WAKE_PACK * 4 {
            if made == NODE_WAKE_PACK {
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
        if made > 0 {
            self.events.push(Event::Gather { index: k as u8, state: GATHER_WOKE, hero: by });
        }
    }
}
