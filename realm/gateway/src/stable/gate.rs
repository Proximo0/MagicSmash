//! The stable on the gateway wire (`proto::ranges::STABLE`): `Req::Stable` under `T_STABLE`, `Resp::Stable` under
//! `R_STABLE` and `Resp::StablePush` under `P_STABLE`.

use super::wire::*;
use crate::gateway::{Gateway, Session};
use crate::proto::{body, whole, Req, Resp, Served, WireModule};

pub static WIRE: WireModule = WireModule { module: "stable", encode_req, decode_req, encode_resp, decode_resp, serve, examples };

fn encode_req(q: &Req) -> Option<(u8, Vec<u8>)> {
    let Req::Stable(q) = q else { return None };
    Some((T_STABLE, body(|w| q.put(w))))
}

fn decode_req(t: u8, b: &[u8]) -> Option<Req> {
    (t == T_STABLE).then(|| whole(b, StReq::read).map(Req::Stable))?
}

fn encode_resp(p: &Resp) -> Option<(u8, Vec<u8>)> {
    match p {
        Resp::Stable(d) => Some((R_STABLE, body(|w| d.put(w)))),
        Resp::StablePush(d) => Some((P_STABLE, body(|w| d.put(w)))),
        _ => None,
    }
}

fn decode_resp(t: u8, b: &[u8]) -> Option<Resp> {
    match t {
        R_STABLE => whole(b, StResp::read).map(Resp::Stable),
        P_STABLE => whole(b, StResp::read).map(Resp::StablePush),
        _ => None,
    }
}

fn serve(gw: &Gateway, s: &mut Session, account: i64, req: Req) -> Served {
    let Req::Stable(q) = req else { return Err(req) };
    Ok(super::serve(gw, s, account, &q))
}

fn examples() -> (Vec<Req>, Vec<Resp>) {
    let reqs = vec![StReq::List { hero: 3 }, StReq::Buy { hero: 3, beast: 101 }, StReq::Choose { hero: 3, mount: 1, pet: 2 }, StReq::Ride { hero: 3 }];
    let resps = vec![
        Resp::Stable(StResp::Stable { hero: 3, owned: vec![1, 4, 101, 108], mount: 4, pet: 8, kills: 1_234 }),
        Resp::Stable(StResp::Stable { hero: 3, owned: vec![], mount: 0, pet: 0, kills: 0 }),
        Resp::StablePush(StResp::Found { hero: 3, beast: 6 }),
    ];
    (reqs.into_iter().map(Req::Stable).collect(), resps)
}
