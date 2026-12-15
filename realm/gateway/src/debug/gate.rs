//! The debug menu on the gateway wire (job D1, `proto::ranges::DEBUG`): `Req::Debug` under `T_CHEAT`,
//! `Resp::Debug` under `R_CHEAT`.

use super::wire::*;
use crate::gateway::{Gateway, Session};
use crate::proto::{body, whole, Req, Resp, Served, WireModule};

pub static WIRE: WireModule = WireModule { module: "debug", encode_req, decode_req, encode_resp, decode_resp, serve, examples };

fn encode_req(q: &Req) -> Option<(u8, Vec<u8>)> {
    let Req::Debug(q) = q else { return None };
    Some((T_CHEAT, body(|w| q.put(w))))
}

fn decode_req(t: u8, b: &[u8]) -> Option<Req> {
    (t == T_CHEAT).then(|| whole(b, DReq::read).map(Req::Debug))?
}

fn encode_resp(p: &Resp) -> Option<(u8, Vec<u8>)> {
    let Resp::Debug(d) = p else { return None };
    Some((R_CHEAT, body(|w| d.put(w))))
}

fn decode_resp(t: u8, b: &[u8]) -> Option<Resp> {
    (t == R_CHEAT).then(|| whole(b, DResp::read).map(Resp::Debug))?
}

fn serve(gw: &Gateway, s: &mut Session, account: i64, req: Req) -> Served {
    let Req::Debug(q) = req else { return Err(req) };
    Ok(super::cheat(gw, s, account, &q))
}

fn examples() -> (Vec<Req>, Vec<Resp>) {
    let reqs = [LEVELS, COIN, GEAR, KIT, LIFE_KIT, LIFE_LEVELS, WALK_FAST, MAX_HERO, HEAL, BOTS].iter().map(|&kind| Req::Debug(DReq::Cheat { hero: 3, kind, arg: 0x0205 })).collect();
    (reqs, vec![Resp::Debug(DResp::Done { kind: COIN, text: "500 coin in the bag".into() })])
}
