//! The debug menu on the gateway wire (job D1, `proto::ranges::DEBUG`): one request tag `T_CHEAT` (the hero, the
//! cheat's kind, one argument) and one reply tag `R_CHEAT` (the kind and a line for the panel). Requests 0x7D..=0x7F
//! and push 0xAC stay with the row for the field cheats' answers.

use crate::proto::{put_str, read_str};
use realm_server::{put_u32, put_u64, Rd};

pub const T_CHEAT: u8 = 0x7C;
pub const R_CHEAT: u8 = 0x8F;

/// Kinds the gateway serves itself (arguments in `debug::cheat`).
pub const LEVELS: u8 = 0;
pub const COIN: u8 = 1;
/// `arg` = rarity << 8 | how many.
pub const GEAR: u8 = 2;
pub const PAGES: u8 = 3;
pub const KIT: u8 = 4;
/// What the life stations work on: raw fish, ore, essence and embers in the bag.
pub const LIFE_KIT: u8 = 5;
/// `arg` levels more in FISHING, RUNECRAFT, COOKING and SMITHING.
pub const LIFE_LEVELS: u8 = 6;
/// Kinds from here on are the field's (heal, cannot die, spawn, teleport, the tide, bots): not built yet.
pub const FIELD_FIRST: u8 = 32;
pub const HEAL: u8 = 32;
pub const GOD: u8 = 33;
pub const SPAWN: u8 = 34;
pub const TELEPORT: u8 = 35;
pub const TIDE: u8 = 36;
pub const BOTS: u8 = 37;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DReq {
    Cheat { hero: i64, kind: u8, arg: u32 },
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum DResp {
    Done { kind: u8, text: String },
}

impl DReq {
    pub fn put(&self, w: &mut Vec<u8>) {
        let DReq::Cheat { hero, kind, arg } = *self;
        put_u64(w, hero as u64);
        w.push(kind);
        put_u32(w, arg);
    }
    pub fn read(r: &mut Rd) -> Option<DReq> {
        Some(DReq::Cheat { hero: r.u64()? as i64, kind: r.u8()?, arg: r.u32()? })
    }
}

impl DResp {
    pub fn put(&self, w: &mut Vec<u8>) {
        let DResp::Done { kind, text } = self;
        w.push(*kind);
        put_str(w, text);
    }
    pub fn read(r: &mut Rd) -> Option<DResp> {
        Some(DResp::Done { kind: r.u8()?, text: read_str(r)? })
    }
}
