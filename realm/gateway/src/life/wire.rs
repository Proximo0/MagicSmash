//! The life skills on the gateway wire (`proto::ranges::LIFE`): one request tag `T_LIFE` with a kind byte, one reply
//! tag `R_LIFE` with a kind byte. The push tag `P_LIFE` is the row's own and carries nothing yet. The Godot
//! client's half is `realm/client/ui/life_wire.gd`.

use realm_server::{put_u16, put_u32, put_u64, Rd};

pub const T_LIFE: u8 = 0x77;
pub const R_LIFE: u8 = 0x92;
pub const P_LIFE: u8 = 0xAD;

/// Request and reply kinds (the byte after the tag).
pub const K_SKILLS: u8 = 1;
pub const K_CAST: u8 = 2;
pub const K_COOK: u8 = 3;
pub const K_SMELT: u8 = 4;
pub const K_FORGE: u8 = 5;
pub const K_BIND: u8 = 6;
/// The jetty's strike and reel (requests) and a miss (a reply).
pub const K_HOOK: u8 = 7;
pub const K_REEL: u8 = 8;
pub const K_MISS: u8 = 9;
/// The idle timeout (`idle.rs`): her client's sign that she is here (a request), and how long she has left (its
/// answer, and the push `P_LIFE` carries: 0 when she has been logged out).
pub const K_IDLE: u8 = 10;
/// No fish (kept for the client's words).
pub const NO_FISH: u8 = u8::MAX;
/// `LResp::Missed::why`: struck before the bite, struck after the window, lost on the reel (or a report that did
/// not add up).
pub const MISS_EARLY: u8 = 1;
pub const MISS_LATE: u8 = 2;
pub const MISS_LOST: u8 = 3;
/// A reel's report carries one bit a step: this many bytes (`REEL_MAX_STEPS` steps).
pub const REEL_BYTES: usize = (realm_core::reel::REEL_MAX_STEPS as usize).div_ceil(8);

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum LReq {
    /// Her XP in the seven life skills.
    Skills { hero: i64 },
    /// The village jetty: casts her line (`LResp::Line` says when the fish bites).
    Cast { hero: i64 },
    /// She is at her keys (the idle timeout's clock starts again; `LResp::Idle`).
    Here,
    /// Strikes the bite (`LResp::Hooked` or `Missed`).
    Hook { hero: i64 },
    /// The reel she played: `steps` steps, the button held on step s in bit s (`LResp::Caught` or `Missed`).
    Reel { hero: i64, steps: u16, bits: [u8; REEL_BYTES] },
    /// The hearth: cooks `count` raw fish of kind `fish`.
    Cook { hero: i64, fish: u8, count: u16 },
    /// The furnace: smelts `count` bars of metal `tier`.
    Smelt { hero: i64, tier: u8, count: u16 },
    /// The anvil: makes one piece of metal `tier` for gear slot `slot`.
    Forge { hero: i64, tier: u8, slot: u8 },
    /// The binding stone: binds `count` runes of row `rune`.
    Bind { hero: i64, rune: u8, count: u16 },
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum LResp {
    /// XP in MINING, HARVESTING, HERBLORE, FISHING, RUNECRAFT, COOKING and SMITHING.
    Skills { hero: i64, xp: [u64; 7] },
    /// Her line is in: the fish bites in `bite_ms`, and must be struck within `hook_ms` of it; `misses` in a row
    /// so far.
    Line { bite_ms: u32, hook_ms: u32, misses: u8 },
    /// Struck: fish `fish` is on, the reel's seed, her FISHING level and the fish's gate (`realm_core::reel`).
    Hooked { fish: u8, seed: u64, level: u8, gate: u8 },
    /// Landed: the fish and how many, the FISHING XP it paid and her total now.
    Caught { fish: u8, count: u16, xp: u32, total: u64 },
    /// Nothing landed (`why`: `MISS_*`), and the misses in a row.
    Missed { why: u8, misses: u8 },
    /// The idle timeout: seconds left before she is logged out (as a reply, the whole span; pushed, the warning,
    /// and 0 when she has been logged out).
    Idle { secs_left: u32 },
    /// Cooked, smelted or bound (`craft` is the request's kind): the row, how many were made and how many were
    /// lost (burnt fish), the XP paid, the skill it went to and her total in it now.
    Made { craft: u8, row: u8, made: u16, lost: u16, xp: u32, skill: u8, total: u64 },
    /// Forged: the new item, its base, level and rarity, whether it went to her mail (a full bag), the coin it
    /// cost, the SMITHING XP paid and her total now.
    Forged { item: i64, base: u32, level: u16, rarity: u8, mailed: bool, coin: u64, xp: u32, total: u64 },
}

impl LReq {
    pub fn hero(&self) -> i64 {
        match *self {
            LReq::Here => 0,
            LReq::Skills { hero } | LReq::Cast { hero } | LReq::Hook { hero } | LReq::Reel { hero, .. } | LReq::Cook { hero, .. } | LReq::Smelt { hero, .. } | LReq::Forge { hero, .. } | LReq::Bind { hero, .. } => hero,
        }
    }
    pub fn put(&self, w: &mut Vec<u8>) {
        let (kind, a, n) = match *self {
            LReq::Skills { .. } => (K_SKILLS, 0, 0),
            LReq::Cast { .. } => (K_CAST, 0, 0),
            LReq::Hook { .. } => (K_HOOK, 0, 0),
            LReq::Here => (K_IDLE, 0, 0),
            LReq::Reel { steps, .. } => (K_REEL, 0, steps),
            LReq::Cook { fish, count, .. } => (K_COOK, fish, count),
            LReq::Smelt { tier, count, .. } => (K_SMELT, tier, count),
            LReq::Forge { tier, slot, .. } => (K_FORGE, tier, slot as u16),
            LReq::Bind { rune, count, .. } => (K_BIND, rune, count),
        };
        w.push(kind);
        put_u64(w, self.hero() as u64);
        w.push(a);
        put_u16(w, n);
        if let LReq::Reel { bits, .. } = self {
            w.extend_from_slice(bits);
        }
    }
    pub fn read(r: &mut Rd) -> Option<LReq> {
        let (kind, hero, a, n) = (r.u8()?, r.u64()? as i64, r.u8()?, r.u16()?);
        Some(match kind {
            K_SKILLS if a == 0 && n == 0 => LReq::Skills { hero },
            K_CAST if a == 0 && n == 0 => LReq::Cast { hero },
            K_HOOK if a == 0 && n == 0 => LReq::Hook { hero },
            K_IDLE if hero == 0 && a == 0 && n == 0 => LReq::Here,
            K_REEL if a == 0 && n > 0 && n <= realm_core::reel::REEL_MAX_STEPS => {
                let mut bits = [0u8; REEL_BYTES];
                for b in bits.iter_mut() {
                    *b = r.u8()?;
                }
                LReq::Reel { hero, steps: n, bits }
            }
            K_COOK => LReq::Cook { hero, fish: a, count: n },
            K_SMELT => LReq::Smelt { hero, tier: a, count: n },
            K_FORGE if n <= u8::MAX as u16 => LReq::Forge { hero, tier: a, slot: n as u8 },
            K_BIND => LReq::Bind { hero, rune: a, count: n },
            _ => return None,
        })
    }
}

impl LResp {
    pub fn put(&self, w: &mut Vec<u8>) {
        match *self {
            LResp::Skills { hero, xp } => {
                w.push(K_SKILLS);
                put_u64(w, hero as u64);
                xp.iter().for_each(|&x| put_u64(w, x));
            }
            LResp::Line { bite_ms, hook_ms, misses } => {
                w.extend_from_slice(&[K_CAST, misses]);
                put_u32(w, bite_ms);
                put_u32(w, hook_ms);
            }
            LResp::Hooked { fish, seed, level, gate } => {
                w.extend_from_slice(&[K_HOOK, fish, level, gate]);
                put_u64(w, seed);
            }
            LResp::Caught { fish, count, xp, total } => {
                w.extend_from_slice(&[K_REEL, fish]);
                put_u16(w, count);
                put_u32(w, xp);
                put_u64(w, total);
            }
            LResp::Missed { why, misses } => w.extend_from_slice(&[K_MISS, why, misses]),
            LResp::Idle { secs_left } => {
                w.push(K_IDLE);
                put_u32(w, secs_left);
            }
            LResp::Made { craft, row, made, lost, xp, skill, total } => {
                w.extend_from_slice(&[K_COOK, craft, row, skill]);
                put_u16(w, made);
                put_u16(w, lost);
                put_u32(w, xp);
                put_u64(w, total);
            }
            LResp::Forged { item, base, level, rarity, mailed, coin, xp, total } => {
                w.extend_from_slice(&[K_FORGE, rarity, mailed as u8]);
                put_u64(w, item as u64);
                put_u32(w, base);
                put_u16(w, level);
                put_u64(w, coin);
                put_u32(w, xp);
                put_u64(w, total);
            }
        }
    }
    pub fn read(r: &mut Rd) -> Option<LResp> {
        Some(match r.u8()? {
            K_SKILLS => {
                let hero = r.u64()? as i64;
                let mut xp = [0u64; 7];
                for x in xp.iter_mut() {
                    *x = r.u64()?;
                }
                LResp::Skills { hero, xp }
            }
            K_CAST => LResp::Line { misses: r.u8()?, bite_ms: r.u32()?, hook_ms: r.u32()? },
            K_HOOK => LResp::Hooked { fish: r.u8()?, level: r.u8()?, gate: r.u8()?, seed: r.u64()? },
            K_REEL => LResp::Caught { fish: r.u8()?, count: r.u16()?, xp: r.u32()?, total: r.u64()? },
            K_IDLE => LResp::Idle { secs_left: r.u32()? },
            K_MISS => {
                let (why, misses) = (r.u8()?, r.u8()?);
                if !(MISS_EARLY..=MISS_LOST).contains(&why) {
                    return None;
                }
                LResp::Missed { why, misses }
            }
            K_COOK => {
                let (craft, row, skill) = (r.u8()?, r.u8()?, r.u8()?);
                if !matches!(craft, K_COOK | K_SMELT | K_BIND) {
                    return None;
                }
                LResp::Made { craft, row, skill, made: r.u16()?, lost: r.u16()?, xp: r.u32()?, total: r.u64()? }
            }
            K_FORGE => {
                let (rarity, mailed) = (r.u8()?, r.u8()?);
                if mailed > 1 {
                    return None;
                }
                LResp::Forged { rarity, mailed: mailed == 1, item: r.u64()? as i64, base: r.u32()?, level: r.u16()?, coin: r.u64()?, xp: r.u32()?, total: r.u64()? }
            }
            _ => return None,
        })
    }
}
