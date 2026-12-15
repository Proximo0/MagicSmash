//! The stable (15 Dec 2026, Curtis: "add mounts with different rarities, and companion pets with different
//! rarities"; the rows are the core's `realm_core::tables::beasts`). An account owns its beasts for good (the
//! store's `Cmd::Stable`), each hero rides one mount and walks one pet. Every beast is earned in play:
//!
//! - the stable master in the village sells the COMMON ones for coin (`FROM_STABLE`, the row's price);
//! - an elite's kill may drop an UNCOMMON one (`FROM_ELITE`, one in the row's number, each credited hero rolls);
//! - a boss's chest (a field boss, a vault's) may hold the finer ones (`FROM_BOSS`, the same);
//! - her bestiary gives the rest at so many kills in all (`FROM_BESTIARY`), checked at each flush.
//!
//! The drops roll from their own stream (`STABLE_SALT` over the kill's `RollKey` and the server's secret), so they
//! take no draw from the field, the loot or the prismatic roll: nothing else a kill gives changes.

pub mod gate;
pub mod wire;

use crate::gateway::{Gateway, Loc, Session};
use crate::proto::{code, Resp};
use realm_core::tables::{every_beast, mount_row, pet_row, FROM_BESTIARY, FROM_BOSS, FROM_ELITE, FROM_STABLE};
use realm_loot::rng::Rng;
use realm_loot::RollKey;
use realm_store::*;
use wire::*;

/// The salt of the stable's drops: a stream of its own.
pub const STABLE_SALT: u64 = 0x7374_6162_6c65_2121;

fn refused(msg: &str) -> Resp {
    Resp::Err { code: code::INVALID, msg: msg.into() }
}

/// Her stable as the wire says it.
pub fn stable_of(gw: &Gateway, hero: HeroId) -> Result<StResp> {
    let st = gw.store.stable(hero)?;
    let kills = gw.store.kills(hero)?.iter().map(|k| k.1).sum();
    Ok(StResp::Stable { hero, owned: st.owned, mount: st.mount, pet: st.pet, kills })
}

/// Her mount and pet for the field's sheet: a choice no longer in the core's tables reads as none.
pub fn chosen(gw: &Gateway, hero: HeroId) -> (u8, u8) {
    gw.store.stable(hero).map_or((0, 0), |s| (if mount_row(s.mount).is_some() { s.mount } else { 0 }, if pet_row(s.pet).is_some() { s.pet } else { 0 }))
}

/// Serves one stable request for `account`'s hero.
pub fn serve(gw: &Gateway, s: &mut Session, account: AccountId, q: &StReq) -> Result<Resp> {
    let hero = q.hero();
    gw.own_hero(account, hero)?;
    let town = s.town.filter(|t| t.2 == hero);
    if !matches!(q, StReq::List { .. }) && matches!(gw.locs.lock().unwrap().get(&hero), Some(Loc::Field { .. })) {
        return Ok(refused("she is out in a field"));
    }
    match *q {
        StReq::List { .. } => {}
        StReq::Buy { beast, .. } => {
            let Some((_, _, from, price)) = every_beast().find(|b| b.0 == beast) else { return Ok(refused("no such beast")) };
            if from != FROM_STABLE {
                return Ok(refused("the stable master does not sell that one"));
            }
            if gw.store.stable(hero)?.owned.contains(&beast) {
                return Ok(refused("it is already in your stable"));
            }
            gw.server(Cmd::Stable { hero, act: StableAct::Buy { beast, price: price as u64 } })?;
        }
        StReq::Choose { mount, pet, .. } => {
            if (mount != 0 && mount_row(mount).is_none()) || (pet != 0 && pet_row(pet).is_none()) {
                return Ok(refused("no such beast"));
            }
            gw.server(Cmd::Stable { hero, act: StableAct::Choose { mount, pet } })?;
            if let Some((room, me, _)) = town {
                gw.towns.set_beasts(room, me, mount, pet);
            }
        }
        StReq::Ride { .. } => {
            let Some((room, me, _)) = town else { return Ok(refused("not in a town")) };
            if !gw.towns.ride(room, me) {
                return Ok(refused("choose a mount at the stable first"));
            }
        }
    }
    stable_of(gw, hero).map(Resp::Stable)
}

/// Grants a beast her account has not got, and tells her client. Returns whether it was new.
pub fn grant(gw: &Gateway, hero: HeroId, beast: u8) -> bool {
    if gw.store.stable(hero).map_or(true, |s| s.owned.contains(&beast)) {
        return false;
    }
    if let Err(e) = gw.server(Cmd::Stable { hero, act: StableAct::Grant { beast } }) {
        eprintln!("realm-gateway: beast {beast} for hero {hero} not kept: {e}");
        return false;
    }
    let out = match gw.locs.lock().unwrap().get(&hero) {
        Some(Loc::Field { out, .. }) => Some(out.clone()),
        _ => None,
    };
    if let Some(out) = out {
        let _ = out.send(crate::proto::resp_frame(0, &Resp::StablePush(StResp::Found { hero, beast })));
    }
    true
}

/// The beasts a kill or a chest gives one credited hero: each row of `from` rolls its own one-in from the stable's
/// stream (the row's index keeps the rolls apart). An account on reduced drops has that share of it.
pub fn drops(secret: u64, key: &RollKey, drops_percent: u8, from: u8) -> Vec<u8> {
    let mut rng = Rng::new(realm_loot::roll::roll_seed(secret, key, STABLE_SALT));
    let mut out = Vec::new();
    for (beast, _, f, n) in every_beast() {
        if f != from {
            continue;
        }
        let hit = rng.below(n.max(1) as u64) == 0;
        let kept = drops_percent >= 100 || rng.below(100) < drops_percent as u64;
        if hit && kept {
            out.push(beast);
        }
    }
    out
}

/// An elite's kill for a credited hero (`Gateway::roll_kills`).
pub fn elite_kill(gw: &Gateway, hero: HeroId, key: &RollKey, drops_percent: u8) {
    for b in drops(gw.cfg.secret, key, drops_percent, FROM_ELITE) {
        grant(gw, hero, b);
    }
}

/// A boss's chest for her (`Gateway::reward`).
pub fn boss_chest(gw: &Gateway, hero: HeroId, key: &RollKey, drops_percent: u8) {
    for b in drops(gw.cfg.secret, key, drops_percent, FROM_BOSS) {
        grant(gw, hero, b);
    }
}

/// The bestiary's milestones, after her kills are written: every beast whose count she has reached.
pub fn milestones(gw: &Gateway, hero: HeroId) {
    let Ok(kills) = gw.store.kills(hero) else { return };
    let total: u64 = kills.iter().map(|k| k.1).sum();
    for (beast, _, from, n) in every_beast() {
        if from == FROM_BESTIARY && total >= n as u64 {
            grant(gw, hero, beast);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use realm_core::tables::PET_BEAST;

    #[test]
    fn the_store_numbers_pets_as_the_core_does() {
        assert_eq!(PET_BEAST, realm_store::beasts::PET);
        assert!(every_beast().all(|b| realm_store::beasts::valid(b.0)));
    }

    #[test]
    fn drops_are_rare_finer_ones_rarer_and_a_key_always_rolls_the_same() {
        let key = |i: u32| RollKey { field_seed: 7, tick: 1000 + i, index: i, slot: 0 };
        let n = 200_000u32;
        let mut got = std::collections::BTreeMap::new();
        for i in 0..n {
            for b in drops(42, &key(i), 100, FROM_BOSS) {
                *got.entry(b).or_insert(0u32) += 1;
            }
        }
        for (beast, _, from, one_in) in every_beast().filter(|b| b.2 == FROM_BOSS) {
            let c = *got.get(&beast).unwrap_or(&0) as f64;
            let want = n as f64 / one_in as f64;
            assert!((c - want).abs() < want * 0.2 + 10.0, "beast {beast} ({from}): {c} in {n}, about {want}");
        }
        assert_eq!(drops(42, &key(5), 100, FROM_ELITE), drops(42, &key(5), 100, FROM_ELITE));
        let reduced: usize = (0..n).map(|i| drops(42, &key(i), 0, FROM_BOSS).len()).sum();
        assert_eq!(reduced, 0, "an account on no drops finds none");
    }
}
