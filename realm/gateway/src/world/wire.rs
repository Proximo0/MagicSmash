//! The world's part of the gateway wire: one request type (`T_WORLD`, a sub-byte after it), one reply type
//! (`R_WORLD`), and pushes under `P_WORLD` with tag 0. Layouts are in `docs/realm/world.md`.

use crate::proto::{put_str, read_str, WireRead};
use realm_server::{put_u16, put_u32, put_u64, Rd};

/// Its tags (`proto::ranges::WORLD`).
pub const T_WORLD: u8 = 0x60;
pub const R_WORLD: u8 = 0x91;
pub const P_WORLD: u8 = 0xB1;

const W_BOARD: u8 = 1;
const W_LEAVE_QUEUE: u8 = 2;
const W_BOT_TICKET: u8 = 3;
const W_RECALL: u8 = 4;
const W_VAULT_OPEN: u8 = 5;
const W_VAULT_JOIN: u8 = 6;
const W_TRIAL: u8 = 7;
const W_BOUNTIES: u8 = 8;
const W_GRAVE: u8 = 9;
const W_KILLS: u8 = 10;

const WR_BOARD: u8 = 1;
const WR_QUEUED: u8 = 2;
const WR_VAULT: u8 = 3;
const WR_MOVED: u8 = 4;
const WR_NEWS: u8 = 5;
const WR_TRIAL: u8 = 6;
const WR_FEAT: u8 = 7;
const WR_SKILL: u8 = 8;
const WR_BOUNTIES: u8 = 9;
const WR_GRAVE: u8 = 10;
const WR_KILLS: u8 = 11;
const WR_FOUND: u8 = 12;

/// `WResp::Grave::why`: asked for, she fell (or fled), she took it back, its time ran out.
pub const GRAVE_ASKED: u8 = 0;
pub const GRAVE_FELL: u8 = 1;
pub const GRAVE_TAKEN: u8 = 2;
pub const GRAVE_LOST: u8 = 3;

/// `WResp::Feat::kind` for a PRISMATIC item found (the other kinds are the REWARD that paid the feat).
pub const FEAT_PRISMATIC: u8 = 100;
/// `WResp::Feat::kind` for a Blood Moon risen over the fields (rules 6, omens): `field`, `heroes` and `name` are empty.
pub const FEAT_BLOOD_MOON: u8 = 101;

/// `WResp::News` kinds.
pub const NEWS_FIELD_BOSS: u8 = 1;
pub const NEWS_WORLD_BOSS: u8 = 2;

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum WReq {
    /// Every field's countdowns, the world boss's next ride, the copies and the queue.
    Board,
    /// Stop waiting for a place.
    LeaveQueue { hero: i64 },
    /// Dev bots only (`--dev-bots`): a field ticket for a hero the host plays itself for `ticks`.
    BotTicket { hero: i64, field: u8, ticks: u32 },
    /// Takes a hero the host plays out of her field (banked, as a kick).
    Recall { hero: i64 },
    /// Opens a vault (row 0..4, 5 the class trial) with seals for this hero, the party's leader: costs her a VAULT
    /// KEY of the vault's field. `drive_ticks` > 0 (dev bots only): the host plays her.
    VaultOpen { hero: i64, vault: u8, seals: u8, drive_ticks: u32 },
    /// Enters an open vault by the code its leader was given (her party).
    VaultJoin { hero: i64, code: u64, drive_ticks: u32 },
    /// THE CLASS TRIAL as the trainer tells it to this hero (`WResp::Trial`). She enters it with `VaultOpen`
    /// (vault 5, no seals, no key).
    Trial { hero: i64 },
    /// Her bounty board for today (`WResp::Bounties`).
    Bounties { hero: i64 },
    /// Her gravestone, if one stands (`WResp::Grave`).
    Grave { hero: i64 },
    /// Her bestiary (`WResp::Kills`).
    Kills { hero: i64 },
}

/// One field's line on the board.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct BoardField {
    pub field: u8,
    pub tide_in: u32,
    pub tide_left: u32,
    pub boss: u8,
    pub boss_in: u32,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum WResp {
    Board { clock: u64, fields: Vec<BoardField>, world_field: u8, world_in: u32, queue: u32, copies: Vec<(u8, u8, u32)>, vaults: u32 },
    /// The realm (or the field) is full: her place in the queue, of how many. Pushed again as it changes; the
    /// ticket comes as a `Resp::Ticket` push.
    Queued { hero: i64, field: u8, place: u32, of: u32 },
    /// A vault ticket: the vault's code (for the party), where its host is, the ticket and its secret key.
    Vault { code: u64, vault: u8, seals: u8, host: String, port: u16, ticket: u64, key: realm_server::TicketKey },
    /// Her copy was closed into another: send HELLO with the same ticket and this new key to this port (rules
    /// section 11).
    Moved { hero: i64, field: u8, copy: u8, host: String, port: u16, ticket: u64, key: realm_server::TicketKey },
    /// Announced to the realm: a field boss rises (`NEWS_FIELD_BOSS`, ten minutes before) or the world boss rides
    /// (`NEWS_WORLD_BOSS`, thirty minutes before) in a field, in this many ticks.
    News { kind: u8, field: u8, boss: u8, in_ticks: u32 },
    /// THE CLASS TRIAL for a hero: the class level it asks (`level`), whether she has passed it, her job (15 none),
    /// the class level of a job and what the trainer asks for one at her level now. Also pushed when she passes.
    Trial { hero: i64, level: u16, passed: bool, job: u8, job_level: u16, job_price: u64 },
    /// Told to the realm: a feat in a field (`kind` the REWARD that paid it: `R_NAMED_RARE`, `R_RITE`, `R_CAMP`, `R_LANTERN`),
    /// led by the hero `name`, with `heroes` sharing it in all. `FEAT_PRISMATIC`: `name` found a PRISMATIC item
    /// (one kill in a hundred thousand) in `field`, and `heroes` is the item's base (its name).
    Feat { kind: u8, field: u8, heroes: u16, name: String },
    /// Her gathering skill (0 MINING, 1 HARVESTING, 2 HERBLORE) reached `level` (to her alone).
    Skill { skill: u8, level: u8 },
    /// Her bounty board: the day, each of the three rows (job, count, number asked), what one pays her now, and the
    /// row that just moved (255 none). Also pushed to her field when a reward counts.
    Bounties { day: u32, rows: Vec<(u8, u8, u8)>, coin: u32, xp: u32, changed: u8 },
    /// Her gravestone (rules section 7): the field it stands in and where (px), the seconds it has left (0: no stone
    /// stands), and what lies in it: the haul's coin, her unbanked class XP, the coin of her bag and how many items
    /// and stacks of it. `why` is `GRAVE_*`: the answer to `WReq::Grave`, or pushed to her when she falls or flees,
    /// takes it back, or its time runs out (then the numbers say what was taken or lost).
    Grave { hero: i64, why: u8, field: u8, x: u16, y: u16, left: u32, coin: u64, xp: u64, bag_coin: u64, items: u16, stacks: u16 },
    /// Her bestiary: `(monster kind, how many she has slain)` for every kind she has slain, by kind (what the store
    /// holds: the outing she is on is added at its flushes).
    Kills { hero: i64, rows: Vec<(u8, u64)> },
    /// Pushed to her field when a kill drops an item for her: the best `rarity` of that tick's finds (0 COMMON ..
    /// 5 PRISMATIC), its `gear_slot`, and how many items she found in all that tick.
    Found { rarity: u8, gear_slot: u8, count: u8 },
}

impl WReq {
    pub fn put(&self, w: &mut Vec<u8>) {
        match self {
            WReq::Board => w.push(W_BOARD),
            WReq::LeaveQueue { hero } => {
                w.push(W_LEAVE_QUEUE);
                put_u64(w, *hero as u64);
            }
            WReq::BotTicket { hero, field, ticks } => {
                w.push(W_BOT_TICKET);
                put_u64(w, *hero as u64);
                w.push(*field);
                put_u32(w, *ticks);
            }
            WReq::Recall { hero } => {
                w.push(W_RECALL);
                put_u64(w, *hero as u64);
            }
            WReq::VaultOpen { hero, vault, seals, drive_ticks } => {
                w.push(W_VAULT_OPEN);
                put_u64(w, *hero as u64);
                w.extend_from_slice(&[*vault, *seals]);
                put_u32(w, *drive_ticks);
            }
            WReq::VaultJoin { hero, code, drive_ticks } => {
                w.push(W_VAULT_JOIN);
                put_u64(w, *hero as u64);
                put_u64(w, *code);
                put_u32(w, *drive_ticks);
            }
            WReq::Trial { hero } => {
                w.push(W_TRIAL);
                put_u64(w, *hero as u64);
            }
            WReq::Bounties { hero } => {
                w.push(W_BOUNTIES);
                put_u64(w, *hero as u64);
            }
            WReq::Grave { hero } => {
                w.push(W_GRAVE);
                put_u64(w, *hero as u64);
            }
            WReq::Kills { hero } => {
                w.push(W_KILLS);
                put_u64(w, *hero as u64);
            }
        }
    }

    pub fn read(r: &mut Rd) -> Option<WReq> {
        let hero = |r: &mut Rd| r.u64().map(|v| v as i64);
        Some(match r.u8()? {
            W_BOARD => WReq::Board,
            W_LEAVE_QUEUE => WReq::LeaveQueue { hero: hero(r)? },
            W_BOT_TICKET => WReq::BotTicket { hero: hero(r)?, field: r.u8()?, ticks: r.u32()? },
            W_RECALL => WReq::Recall { hero: hero(r)? },
            W_VAULT_OPEN => WReq::VaultOpen { hero: hero(r)?, vault: r.u8()?, seals: r.u8()?, drive_ticks: r.u32()? },
            W_VAULT_JOIN => WReq::VaultJoin { hero: hero(r)?, code: r.u64()?, drive_ticks: r.u32()? },
            W_TRIAL => WReq::Trial { hero: hero(r)? },
            W_BOUNTIES => WReq::Bounties { hero: hero(r)? },
            W_GRAVE => WReq::Grave { hero: hero(r)? },
            W_KILLS => WReq::Kills { hero: hero(r)? },
            _ => return None,
        })
    }
}

impl WResp {
    pub fn put(&self, w: &mut Vec<u8>) {
        match self {
            WResp::Board { clock, fields, world_field, world_in, queue, copies, vaults } => {
                w.push(WR_BOARD);
                put_u64(w, *clock);
                w.push(fields.len() as u8);
                for f in fields {
                    w.push(f.field);
                    put_u32(w, f.tide_in);
                    put_u32(w, f.tide_left);
                    w.push(f.boss);
                    put_u32(w, f.boss_in);
                }
                w.push(*world_field);
                put_u32(w, *world_in);
                put_u32(w, *queue);
                put_u16(w, copies.len() as u16);
                for &(f, c, n) in copies {
                    w.extend_from_slice(&[f, c]);
                    put_u32(w, n);
                }
                put_u32(w, *vaults);
            }
            WResp::Queued { hero, field, place, of } => {
                w.push(WR_QUEUED);
                put_u64(w, *hero as u64);
                w.push(*field);
                put_u32(w, *place);
                put_u32(w, *of);
            }
            WResp::Vault { code, vault, seals, host, port, ticket, key } => {
                w.push(WR_VAULT);
                put_u64(w, *code);
                w.extend_from_slice(&[*vault, *seals]);
                put_str(w, host);
                put_u16(w, *port);
                put_u64(w, *ticket);
                w.extend_from_slice(&key.0);
            }
            WResp::Moved { hero, field, copy, host, port, ticket, key } => {
                w.push(WR_MOVED);
                put_u64(w, *hero as u64);
                w.extend_from_slice(&[*field, *copy]);
                put_str(w, host);
                put_u16(w, *port);
                put_u64(w, *ticket);
                w.extend_from_slice(&key.0);
            }
            WResp::News { kind, field, boss, in_ticks } => {
                w.push(WR_NEWS);
                w.extend_from_slice(&[*kind, *field, *boss]);
                put_u32(w, *in_ticks);
            }
            WResp::Trial { hero, level, passed, job, job_level, job_price } => {
                w.push(WR_TRIAL);
                put_u64(w, *hero as u64);
                put_u16(w, *level);
                w.extend_from_slice(&[*passed as u8, *job]);
                put_u16(w, *job_level);
                put_u64(w, *job_price);
            }
            WResp::Feat { kind, field, heroes, name } => {
                w.push(WR_FEAT);
                w.extend_from_slice(&[*kind, *field]);
                put_u16(w, *heroes);
                put_str(w, name);
            }
            WResp::Skill { skill, level } => {
                w.push(WR_SKILL);
                w.extend_from_slice(&[*skill, *level]);
            }
            WResp::Bounties { day, rows, coin, xp, changed } => {
                w.push(WR_BOUNTIES);
                put_u32(w, *day);
                w.push(rows.len() as u8);
                for &(j, have, need) in rows {
                    w.extend_from_slice(&[j, have, need]);
                }
                put_u32(w, *coin);
                put_u32(w, *xp);
                w.push(*changed);
            }
            WResp::Grave { hero, why, field, x, y, left, coin, xp, bag_coin, items, stacks } => {
                w.push(WR_GRAVE);
                put_u64(w, *hero as u64);
                w.extend_from_slice(&[*why, *field]);
                put_u16(w, *x);
                put_u16(w, *y);
                put_u32(w, *left);
                put_u64(w, *coin);
                put_u64(w, *xp);
                put_u64(w, *bag_coin);
                put_u16(w, *items);
                put_u16(w, *stacks);
            }
            WResp::Kills { hero, rows } => {
                w.push(WR_KILLS);
                put_u64(w, *hero as u64);
                put_u16(w, rows.len().min(u16::MAX as usize) as u16);
                for &(kind, n) in rows.iter().take(u16::MAX as usize) {
                    w.push(kind);
                    put_u64(w, n);
                }
            }
            WResp::Found { rarity, gear_slot, count } => {
                w.push(WR_FOUND);
                w.extend_from_slice(&[*rarity, *gear_slot, *count]);
            }
        }
    }

    pub fn read(r: &mut Rd) -> Option<WResp> {
        Some(match r.u8()? {
            WR_BOARD => {
                let clock = r.u64()?;
                let n = r.count8()?;
                let fields = (0..n)
                    .map(|_| Some(BoardField { field: r.u8()?, tide_in: r.u32()?, tide_left: r.u32()?, boss: r.u8()?, boss_in: r.u32()? }))
                    .collect::<Option<Vec<_>>>()?;
                let (world_field, world_in, queue) = (r.u8()?, r.u32()?, r.u32()?);
                let m = r.count16()?;
                let copies = (0..m).map(|_| Some((r.u8()?, r.u8()?, r.u32()?))).collect::<Option<Vec<_>>>()?;
                WResp::Board { clock, fields, world_field, world_in, queue, copies, vaults: r.u32()? }
            }
            WR_QUEUED => WResp::Queued { hero: r.u64()? as i64, field: r.u8()?, place: r.u32()?, of: r.u32()? },
            WR_VAULT => WResp::Vault { code: r.u64()?, vault: r.u8()?, seals: r.u8()?, host: read_str(r)?, port: r.u16()?, ticket: r.u64()?, key: realm_server::TicketKey(r.bytes(16)?.try_into().ok()?) },
            WR_MOVED => WResp::Moved { hero: r.u64()? as i64, field: r.u8()?, copy: r.u8()?, host: read_str(r)?, port: r.u16()?, ticket: r.u64()?, key: realm_server::TicketKey(r.bytes(16)?.try_into().ok()?) },
            WR_NEWS => WResp::News { kind: r.u8()?, field: r.u8()?, boss: r.u8()?, in_ticks: r.u32()? },
            WR_TRIAL => WResp::Trial { hero: r.u64()? as i64, level: r.u16()?, passed: r.flag()?, job: r.u8()?, job_level: r.u16()?, job_price: r.u64()? },
            WR_FEAT => WResp::Feat { kind: r.u8()?, field: r.u8()?, heroes: r.u16()?, name: read_str(r)? },
            WR_SKILL => WResp::Skill { skill: r.u8()?, level: r.u8()? },
            WR_BOUNTIES => {
                let day = r.u32()?;
                let n = r.count8()?;
                let rows = (0..n).map(|_| Some((r.u8()?, r.u8()?, r.u8()?))).collect::<Option<Vec<_>>>()?;
                WResp::Bounties { day, rows, coin: r.u32()?, xp: r.u32()?, changed: r.u8()? }
            }
            WR_GRAVE => WResp::Grave {
                hero: r.u64()? as i64,
                why: r.u8()?,
                field: r.u8()?,
                x: r.u16()?,
                y: r.u16()?,
                left: r.u32()?,
                coin: r.u64()?,
                xp: r.u64()?,
                bag_coin: r.u64()?,
                items: r.u16()?,
                stacks: r.u16()?,
            },
            WR_KILLS => {
                let hero = r.u64()? as i64;
                let n = r.count16()?;
                let rows = (0..n).map(|_| Some((r.u8()?, r.u64()?))).collect::<Option<Vec<_>>>()?;
                WResp::Kills { hero, rows }
            }
            WR_FOUND => WResp::Found { rarity: r.u8()?, gear_slot: r.u8()?, count: r.u8()? },
            _ => return None,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_world_message_reads_back_as_written() {
        let reqs = [
            WReq::Board,
            WReq::LeaveQueue { hero: 5 },
            WReq::BotTicket { hero: 6, field: 3, ticks: 900 },
            WReq::Recall { hero: 7 },
            WReq::VaultOpen { hero: 8, vault: 2, seals: 4, drive_ticks: 0 },
            WReq::VaultJoin { hero: 9, code: u64::MAX - 3, drive_ticks: 12 },
            WReq::Trial { hero: 10 },
            WReq::Bounties { hero: 11 },
            WReq::Grave { hero: 12 },
            WReq::Kills { hero: 13 },
        ];
        for q in reqs {
            let mut w = Vec::new();
            q.put(&mut w);
            let mut r = Rd::new(&w);
            assert_eq!(WReq::read(&mut r), Some(q));
            assert_eq!(r.left(), 0);
        }
        let resps = [
            WResp::Board {
                clock: 123_456_789,
                fields: vec![BoardField { field: 2, tide_in: 30, tide_left: 0, boss: 2, boss_in: 9_000 }],
                world_field: 4,
                world_in: 77,
                queue: 12,
                copies: vec![(0, 0, 801), (0, 1, 20)],
                vaults: 3,
            },
            WResp::Queued { hero: 3, field: 1, place: 4, of: 9 },
            WResp::Vault { code: 99, vault: 1, seals: 8, host: "h".into(), port: 7801, ticket: 5, key: realm_server::TicketKey([3; 16]) },
            WResp::Moved { hero: 3, field: 0, copy: 1, host: String::new(), port: 7802, ticket: 6, key: realm_server::TicketKey([4; 16]) },
            WResp::News { kind: NEWS_WORLD_BOSS, field: 5, boss: 7, in_ticks: 36_000 },
            WResp::Trial { hero: 3, level: 10, passed: true, job: 15, job_level: 40, job_price: 1_447_133 },
            WResp::Feat { kind: 8, field: 2, heroes: 3, name: "Vesper".into() },
            WResp::Skill { skill: 2, level: 14 },
            WResp::Bounties { day: 20_434, rows: vec![(0, 1, 1), (4, 2, 4), (7, 0, 8)], coin: 450, xp: 1_200, changed: 1 },
            WResp::Grave { hero: 3, why: GRAVE_FELL, field: 2, x: 4_100, y: 7_950, left: 900, coin: 300, xp: 120, bag_coin: 5_000, items: 12, stacks: 4 },
            WResp::Kills { hero: 3, rows: vec![(0, 12), (7, 1_000_001), (44, 3)] },
            WResp::Kills { hero: 4, rows: vec![] },
            WResp::Found { rarity: 5, gear_slot: 2, count: 3 },
        ];
        for p in resps {
            let mut w = Vec::new();
            p.put(&mut w);
            let mut r = Rd::new(&w);
            assert_eq!(WResp::read(&mut r), Some(p));
            assert_eq!(r.left(), 0);
        }
    }
}
