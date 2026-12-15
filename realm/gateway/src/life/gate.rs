//! The life skills (HEARTHCRAFT) on the gateway wire (`proto::ranges::LIFE`): `Req::Life` under `T_LIFE`, `Resp::Life` under
//! `R_LIFE`.

use super::wire::*;
use crate::gateway::{Gateway, Session};
use crate::proto::{body, whole, Req, Resp, Served, WireModule};

pub static WIRE: WireModule = WireModule { module: "life", encode_req, decode_req, encode_resp, decode_resp, serve, examples };

fn encode_req(q: &Req) -> Option<(u8, Vec<u8>)> {
    let Req::Life(q) = q else { return None };
    Some((T_LIFE, body(|w| q.put(w))))
}

fn decode_req(t: u8, b: &[u8]) -> Option<Req> {
    (t == T_LIFE).then(|| whole(b, LReq::read).map(Req::Life))?
}

fn encode_resp(p: &Resp) -> Option<(u8, Vec<u8>)> {
    match p {
        Resp::Life(d) => Some((R_LIFE, body(|w| d.put(w)))),
        Resp::LifePush(d) => Some((P_LIFE, body(|w| d.put(w)))),
        _ => None,
    }
}

fn decode_resp(t: u8, b: &[u8]) -> Option<Resp> {
    match t {
        R_LIFE => whole(b, LResp::read).map(Resp::Life),
        P_LIFE => whole(b, LResp::read).map(Resp::LifePush),
        _ => None,
    }
}

fn serve(gw: &Gateway, s: &mut Session, account: i64, req: Req) -> Served {
    let Req::Life(q) = req else { return Err(req) };
    let now = crate::gateway::now_ms();
    // A sign of a player (`idle.rs`): her client's HERE, and every act at a station.
    if !matches!(q, LReq::Skills { .. }) {
        gw.life.idle.touch(s.conn, account, &s.out, now);
    }
    if let LReq::Here = q {
        return Ok(Ok(Resp::Life(LResp::Idle { secs_left: (gw.cfg.idle_ms / 1_000) as u32 })));
    }
    Ok(super::serve_at(gw, account, &q, now))
}

fn examples() -> (Vec<Req>, Vec<Resp>) {
    let reqs = vec![
        LReq::Skills { hero: 3 },
        LReq::Cast { hero: 3 },
        LReq::Hook { hero: 3 },
        LReq::Here,
        LReq::Reel { hero: 3, steps: 120, bits: [0x5A; REEL_BYTES] },
        LReq::Cook { hero: 3, fish: 4, count: 12 },
        LReq::Smelt { hero: 3, tier: 2, count: 300 },
        LReq::Forge { hero: 3, tier: 5, slot: 2 },
        LReq::Bind { hero: 3, rune: 1, count: 2 },
    ];
    let resps = vec![
        LResp::Skills { hero: 3, xp: [1, 20, 300, 4_000, 50_000, 6, 70] },
        LResp::Line { bite_ms: 4_200, hook_ms: 1_000, misses: 1 },
        LResp::Hooked { fish: 1, seed: 0xDEAD_BEEF_0123, level: 12, gate: 5 },
        LResp::Caught { fish: 1, count: 2, xp: 50, total: 140 },
        LResp::Missed { why: MISS_LATE, misses: 2 },
        LResp::Idle { secs_left: 300 },
        LResp::Made { craft: K_COOK, row: 4, made: 9, lost: 3, xp: 405, skill: 5, total: 9_000 },
        LResp::Made { craft: K_SMELT, row: 2, made: 300, lost: 0, xp: 9_600, skill: 6, total: 19_000 },
        LResp::Made { craft: K_BIND, row: 1, made: 2, lost: 0, xp: 140, skill: 4, total: 700 },
        LResp::Forged { item: 77, base: 251, level: 60, rarity: 3, mailed: true, coin: 247, xp: 625, total: 123_456 },
    ];
    (reqs.into_iter().map(Req::Life).collect(), resps.into_iter().map(Resp::Life).collect())
}
