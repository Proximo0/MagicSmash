//! The stable on the gateway wire (`proto::ranges::STABLE`): one request tag `T_STABLE` with a kind byte, one reply
//! tag `R_STABLE`, and the push `P_STABLE` when a drop or a milestone puts a beast in her stable. The Godot
//! client's half is `realm/client/ui/stable_wire.gd`.

use realm_server::{put_u64, Rd};

pub const T_STABLE: u8 = 0x76;
pub const R_STABLE: u8 = 0x93;
pub const P_STABLE: u8 = 0xAE;

/// Request kinds (the byte after the tag).
pub const K_LIST: u8 = 1;
pub const K_BUY: u8 = 2;
pub const K_CHOOSE: u8 = 3;
pub const K_RIDE: u8 = 4;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum StReq {
    /// What her account owns, what she rides and walks, and her bestiary's count of kills.
    List { hero: i64 },
    /// Buys a beast the stable master sells (`realm_core::tables::FROM_STABLE`), numbered as the store numbers it.
    Buy { hero: i64, beast: u8 },
    /// Her mount and pet (0 none); each must be in her account's stable.
    Choose { hero: i64, mount: u8, pet: u8 },
    /// In town: summon her mount (standing still a moment), or get down.
    Ride { hero: i64 },
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum StResp {
    /// Her stable: the beasts her account owns (ascending), her mount and pet, and her kills in all (for the
    /// bestiary's milestones).
    Stable { hero: i64, owned: Vec<u8>, mount: u8, pet: u8, kills: u64 },
    /// A push: a beast came to her stable (a drop, a milestone).
    Found { hero: i64, beast: u8 },
}

impl StReq {
    pub fn hero(&self) -> i64 {
        match *self {
            StReq::List { hero } | StReq::Buy { hero, .. } | StReq::Choose { hero, .. } | StReq::Ride { hero } => hero,
        }
    }
    pub fn put(&self, w: &mut Vec<u8>) {
        let (kind, a, b) = match *self {
            StReq::List { .. } => (K_LIST, 0, 0),
            StReq::Buy { beast, .. } => (K_BUY, beast, 0),
            StReq::Choose { mount, pet, .. } => (K_CHOOSE, mount, pet),
            StReq::Ride { .. } => (K_RIDE, 0, 0),
        };
        w.push(kind);
        put_u64(w, self.hero() as u64);
        w.extend_from_slice(&[a, b]);
    }
    pub fn read(r: &mut Rd) -> Option<StReq> {
        let (kind, hero, a, b) = (r.u8()?, r.u64()? as i64, r.u8()?, r.u8()?);
        Some(match kind {
            K_LIST if a == 0 && b == 0 => StReq::List { hero },
            K_BUY if b == 0 => StReq::Buy { hero, beast: a },
            K_CHOOSE => StReq::Choose { hero, mount: a, pet: b },
            K_RIDE if a == 0 && b == 0 => StReq::Ride { hero },
            _ => return None,
        })
    }
}

/// The most beasts a stable answer lists (the store's numbers run to 199).
pub const OWNED_MAX: usize = 200;

impl StResp {
    pub fn put(&self, w: &mut Vec<u8>) {
        match self {
            StResp::Stable { hero, owned, mount, pet, kills } => {
                w.push(K_LIST);
                put_u64(w, *hero as u64);
                w.extend_from_slice(&[*mount, *pet, owned.len() as u8]);
                w.extend_from_slice(owned);
                put_u64(w, *kills);
            }
            StResp::Found { hero, beast } => {
                w.push(K_BUY);
                put_u64(w, *hero as u64);
                w.push(*beast);
            }
        }
    }
    pub fn read(r: &mut Rd) -> Option<StResp> {
        Some(match r.u8()? {
            K_LIST => {
                let (hero, mount, pet, n) = (r.u64()? as i64, r.u8()?, r.u8()?, r.u8()? as usize);
                let owned = (0..n).map(|_| r.u8()).collect::<Option<Vec<u8>>>()?;
                StResp::Stable { hero, owned, mount, pet, kills: r.u64()? }
            }
            K_BUY => StResp::Found { hero: r.u64()? as i64, beast: r.u8()? },
            _ => return None,
        })
    }
}
