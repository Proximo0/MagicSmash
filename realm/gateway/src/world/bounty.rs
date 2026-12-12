//! The bounty board (docs/realm/world.md, bounties): three jobs a day for each hero, chosen from the day (UTC) and
//! the hero, counted by the rewards the gateway already rolls (a camp broken, a named rare slain, a rite won, a
//! cursed chest opened, a node gathered) and paid in coin and class XP the moment one is done. The day and the
//! three counts are kept on the hero (`Progress::bounty`, store schema 7); a new day starts three new jobs.

use crate::gateway::{now_ms, Gateway, Loc};
use crate::proto::Resp;
use crate::sheet::level_for_xp;
use crate::world::wire::WResp;
use realm_core::tables::{R_CAMP, R_CURSED_CHEST, R_GATHER, R_NAMED_RARE, R_RITE};
use realm_store::{Meta, OutingDelta, Store};

/// Any node kind (a gathering job that takes every kind).
pub const ANY: u8 = u8::MAX;
pub const BOUNTIES: usize = 3;
pub const DAY_MS: i64 = 86_400_000;
/// The jobs: the reward kind that counts, the node kind (gathering) or `ANY`, how many. Names are the client's
/// (`WorldWire.BOUNTY_JOBS`), in this order.
pub const JOBS: [(u8, u8, u8); 8] = [
    (R_CAMP, ANY, 1),
    (R_NAMED_RARE, ANY, 1),
    (R_RITE, ANY, 1),
    (R_CURSED_CHEST, ANY, 2),
    (R_GATHER, 0, 4),
    (R_GATHER, 1, 4),
    (R_GATHER, 2, 4),
    (R_GATHER, ANY, 8),
];
/// A bounty pays `COIN_BASE + COIN_PER_LEVEL x class level` coin and `1 / XP_PART` of the XP her class level's
/// step asks (a tenth, at least `XP_LEAST`: three a day are about a third of a level past the first few).
pub const COIN_BASE: u64 = 150;
pub const COIN_PER_LEVEL: u64 = 30;
pub const XP_PART: u64 = 10;
pub const XP_LEAST: u64 = 10;
/// Request ids of bounty payments: bit 61 set, which no flush, delivery or gathering id has.
const ID_BIT: u64 = 1 << 61;

/// Days since 1970 (UTC) at `ms`.
pub fn day_of(ms: i64) -> u32 {
    (ms.max(0) / DAY_MS) as u32
}

/// The day's three jobs for a hero: three different rows of `JOBS`, from the day and the hero alone.
pub fn jobs_of(hero: i64, day: u32) -> [u8; BOUNTIES] {
    let mut x = (hero as u64).wrapping_mul(0x9E37_79B9_7F4A_7C15) ^ (day as u64).wrapping_mul(0xD1B5_4A32_D192_ED03);
    let mut out = [u8::MAX; BOUNTIES];
    let mut k = 0;
    while k < BOUNTIES {
        x ^= x >> 29;
        x = x.wrapping_mul(0xBF58_476D_1CE4_E5B9);
        x ^= x >> 32;
        let j = (x % JOBS.len() as u64) as u8;
        if !out[..k].contains(&j) {
            out[k] = j;
            k += 1;
        }
    }
    out
}

/// What one bounty pays a hero of `class_level`: (coin, class XP).
pub fn pay_of(class_level: u16) -> (u64, u64) {
    let l = class_level.clamp(1, realm_core::tables::CLASS_LEVEL_MAX as u16) as u8;
    let step = realm_core::class_xp_to_reach(l.saturating_add(1)).saturating_sub(realm_core::class_xp_to_reach(l));
    (COIN_BASE + COIN_PER_LEVEL * class_level as u64, (step / XP_PART).max(XP_LEAST))
}

/// Her board on `day`: the kept counts if they are that day's, else a fresh day.
pub fn board_of(kept: [u32; 4], day: u32) -> [u32; 4] {
    if kept[0] == day { kept } else { [day, 0, 0, 0] }
}

impl Gateway {
    /// Her bounty board as the world board shows it (`changed`: the row that just moved, 255 none).
    pub(crate) fn bounty_view(&self, h: &realm_store::Hero, changed: u8) -> WResp {
        let day = day_of(now_ms());
        let board = board_of(h.progress.bounty, day);
        let (coin, xp) = pay_of(h.progress.class_level);
        let jobs = jobs_of(h.id, day);
        WResp::Bounties {
            day,
            rows: (0..BOUNTIES).map(|i| (jobs[i], board[1 + i].min(255) as u8, JOBS[jobs[i] as usize].2)).collect(),
            coin: coin as u32,
            xp: xp as u32,
            changed,
        }
    }

    /// A reward of `kind` (node kind `seals` for gathering) paid to her: each of today's bounties it fits counts
    /// once; one that reaches its number pays at once. Kept on the hero with the payment, under an id from the
    /// event (`tick`, `index`) so a repeat changes nothing. Her field session is told.
    pub(crate) fn bounty_step(&self, ticket: u64, hero: i64, kind: u8, seals: u8, tick: u32, index: u32) {
        if !JOBS.iter().any(|j| j.0 == kind) {
            return;
        }
        let Ok(Some(h)) = self.store.hero(hero) else { return };
        let day = day_of(now_ms());
        let mut board = board_of(h.progress.bounty, day);
        let jobs = jobs_of(hero, day);
        let (mut done, mut changed) = (0u64, u8::MAX);
        for (i, &j) in jobs.iter().enumerate() {
            let (k, node, need) = JOBS[j as usize];
            if k == kind && (node == ANY || node == seals) && board[1 + i] < need as u32 {
                board[1 + i] += 1;
                changed = i as u8;
                if board[1 + i] == need as u32 {
                    done += 1;
                }
            }
        }
        if changed == u8::MAX {
            return;
        }
        let (coin, xp) = pay_of(h.progress.class_level);
        let (coin, xp) = (coin * done, xp * done);
        let levels = level_for_xp(h.progress.class_xp + xp).max(h.progress.class_level).saturating_sub(h.progress.class_level);
        let id = ((ticket as u128) << 64) | (ID_BIT | ((tick as u64) << 24) | (index as u64 & 0xFF_FFFF)) as u128;
        let delta = OutingDelta { coin, xp, levels, bounty: Some(board), ..OutingDelta::default() };
        if let Err(e) = self.store.apply_outing(Meta::new(id, 0, now_ms()), hero, delta) {
            eprintln!("realm-gateway: bounty of hero {hero} not kept: {e}");
            return;
        }
        // Paid coin and XP count in her outing's tally, as a chest's coin does.
        let tally = self.tickets.lock().unwrap().get_mut(&ticket).map(|t| {
            t.coin += coin;
            t.xp += xp;
            t.levels += levels;
            t.outing(hero)
        });
        let tx = match self.locs.lock().unwrap().get(&hero) {
            Some(Loc::Field { ticket: t, out }) if *t == ticket => Some(out.clone()),
            _ => None,
        };
        let Some(tx) = tx else { return };
        if done > 0
            && let Some(o) = tally
        {
            let _ = tx.send(crate::proto::resp_frame(0, &o));
        }
        if let Ok(Some(h)) = self.store.hero(hero) {
            let _ = tx.send(crate::proto::resp_frame(0, &Resp::WorldPush(self.bounty_view(&h, changed))));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_day_gives_three_different_jobs_and_the_days_differ() {
        let mut seen = std::collections::HashSet::new();
        for hero in 1..40i64 {
            for day in 20_000..20_010u32 {
                let j = jobs_of(hero, day);
                assert!(j[0] != j[1] && j[1] != j[2] && j[0] != j[2] && j.iter().all(|&x| (x as usize) < JOBS.len()));
                assert_eq!(j, jobs_of(hero, day), "the same day gives the same jobs");
                seen.insert(j);
            }
        }
        assert!(seen.len() > 100, "boards vary: {}", seen.len());
        assert_eq!(board_of([5, 1, 2, 3], 5), [5, 1, 2, 3]);
        assert_eq!(board_of([5, 1, 2, 3], 6), [6, 0, 0, 0], "a new day starts fresh");
        let (c1, x1) = pay_of(1);
        let (c40, x40) = pay_of(40);
        assert!(c40 > c1 && x40 > x1 && x1 >= 1);
    }
}
