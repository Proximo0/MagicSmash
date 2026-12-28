//! THE DESCENT (rules 10, `descent.rs`): a field's crypt stair takes a hero out (banked, as at the gate) with a
//! DESCENT_STAIR event; in the descent's vault a floor is fought, its warden rises and falls, the hoard grows, three
//! different blessings are offered and one taken, THE WAY UP pays the hoard as a vault chest and lets her out, a rest
//! that runs out goes a floor deeper (deeper kinds, higher level), all down loses all but a share, and a descent saved
//! mid-rest reads back to the same hash.
mod common;
use common::*;

fn descent_events(f: &Field) -> Vec<(u8, u8, u8, u16)> {
    f.events().iter().filter_map(|e| if let Event::Descent { state, floor, n, hero } = *e { Some((state, floor, n, hero)) } else { None }).collect()
}

fn paid(f: &Field, kind: u8) -> Vec<(u16, u8)> {
    f.events()
        .iter()
        .filter_map(|e| if let Event::Reward { kind: k, first, count, seals, .. } = *e { (k == kind).then(|| f.rewarded(first, count).iter().map(|r| (r.0, seals)).collect::<Vec<_>>()) } else { None })
        .flatten()
        .collect()
}

/// The descent's vault with a guarded hero of `level` at the heart, run until floor 1 has begun.
fn below(level: u8) -> (Field, u16) {
    let mut f = Field::open_vault(VAULT_DESCENT, 0, 5, Config { monsters: 2_000, threads: 1 });
    let (hx, hy) = f.terrain().heart;
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, level), hx, hy + px(40));
    guard(&mut f, id);
    let mut began = false;
    for _ in 0..secs(2) {
        f.step::<u16>(&[0]);
        began |= descent_events(&f).iter().any(|e| e.0 == DESCENT_FLOOR_EV && e.1 == 1);
    }
    assert!(began, "floor 1 begins when she arrives");
    (f, id)
}

/// Fights on (guarded) until the warden is up, then lets her kill it; returns once the floor is cleared.
fn clear_floor(f: &mut Field, id: u16) {
    let mut seen = Vec::new();
    for _ in 0..DESCENT_FIGHT_TICKS + secs(60) {
        guard(f, id);
        if let Some(b) = f.boss() {
            let s = b.slot as usize;
            let (x, y) = (f.monsters().x[s], f.monsters().y[s]);
            f.monsters_mut().hp[s] = f.monsters().hp[s].min(1);
            let h = f.hero_mut(id);
            (h.x, h.y) = (x + px(10), y);
        }
        f.step::<u16>(&[0]);
        seen.extend(descent_events(f));
        if f.descent().phase == DESCENT_REST || f.descent().phase == DESCENT_OVER {
            break;
        }
    }
    assert!(seen.iter().any(|e| e.0 == DESCENT_WARDEN_EV), "the warden rose: {seen:?}");
    assert!(seen.iter().any(|e| e.0 == DESCENT_CLEARED_EV || e.0 == DESCENT_WON_EV), "the floor was cleared: {seen:?}");
}

#[test]
fn a_fields_crypt_stair_takes_her_out_banked_and_says_so() {
    let mut f = quiet(1);
    let stair = f.descent_stair().expect("every field has a stair");
    assert!(!f.terrain().wall(stair.0, stair.1));
    // Interact away from the stair does nothing of the kind.
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 15), stair.0 + px(120), stair.1);
    step(&mut f, &[IN_INTERACT]);
    step(&mut f, &[0]);
    assert!(f.heroes()[id as usize].present);
    let h = f.hero_mut(id);
    (h.x, h.y) = stair;
    h.coin = 77;
    step(&mut f, &[IN_INTERACT]);
    let ev = descent_events(&f);
    assert_eq!(ev, vec![(DESCENT_STAIR_EV, 0, 0, id)]);
    assert!(f.events().iter().any(|e| matches!(*e, Event::Bank { hero, coin: 77, .. } if hero == id)), "banked as at the gate");
    assert!(f.events().iter().any(|e| matches!(*e, Event::Leave { hero } if hero == id)));
    assert!(!f.heroes()[id as usize].present);
    // A vault has no stair.
    assert!(Field::open_vault(VAULT_DESCENT, 0, 1, Config { monsters: 500, threads: 1 }).descent_stair().is_none());
}

#[test]
fn a_floor_is_fought_its_warden_falls_and_the_rest_offers_three_blessings() {
    let (mut f, id) = below(30);
    let d = f.descent();
    assert_eq!((d.floor, d.phase, d.level), (1, DESCENT_FIGHT, 30));
    // The floor's horde is of its field's kinds and level.
    for _ in 0..secs(5) {
        guard(&mut f, id);
        f.step::<u16>(&[0]);
    }
    let m = f.monsters();
    let row = &FIELDS[descent_field(30, 1) as usize];
    let up: Vec<usize> = (0..m.hp.len()).filter(|&s| m.hp[s] > 0).collect();
    assert!(up.len() > 20, "a horde: {}", up.len());
    assert!(up.iter().all(|&s| (row.first_kind..row.first_kind + row.kind_count).contains(&m.kind[s])));
    clear_floor(&mut f, id);
    let d = f.descent();
    assert_eq!((d.phase, d.cleared), (DESCENT_REST, 1));
    assert_eq!(d.hoard, descent_floor_coin(30, 1));
    assert!(d.boons[0] != d.boons[1] && d.boons[1] != d.boons[2] && d.boons[0] != d.boons[2], "three different: {:?}", d.boons);
    let m = f.monsters();
    assert_eq!((0..m.hp.len()).filter(|&s| m.hp[s] > 0).count(), 0, "the floor's horde crumbles");
    // A blessing taken once a rest.
    let stones = f.descent_stones();
    let before = f.heroes()[id as usize].bonus;
    let h = f.hero_mut(id);
    (h.x, h.y) = stones[1];
    step(&mut f, &[0]);
    let ev = descent_events(&f);
    assert_eq!(ev, vec![(DESCENT_BOON_EV, 1, d.boons[1], id)]);
    let b = &BOONS[d.boons[1] as usize];
    if b.bonus < NBONUS {
        assert_eq!(f.heroes()[id as usize].bonus[b.bonus], before[b.bonus] + b.amount);
    }
    let h = f.hero_mut(id);
    (h.x, h.y) = stones[0];
    step(&mut f, &[0]);
    assert!(descent_events(&f).is_empty(), "only one a rest");
}

#[test]
fn the_way_up_pays_the_hoard_and_lets_her_out() {
    let (mut f, id) = below(20);
    clear_floor(&mut f, id);
    let hoard = f.descent().hoard;
    let up = f.descent_way_up();
    let h = f.hero_mut(id);
    (h.x, h.y) = up;
    let coin0 = h.coin;
    step(&mut f, &[IN_INTERACT]);
    assert_eq!(descent_events(&f), vec![(DESCENT_UP_EV, 1, 1, id)]);
    assert_eq!(paid(&f, R_VAULT_CHEST), vec![(id, 0)]);
    let banked = f.events().iter().find_map(|e| if let Event::Bank { hero, coin, .. } = *e { (hero == id).then_some(coin) } else { None });
    assert_eq!(banked, Some(coin0 + hoard), "the hoard comes out with her");
    assert!(!f.heroes()[id as usize].present);
}

#[test]
fn a_rest_that_runs_out_goes_deeper_and_all_down_twice_loses_all_but_a_share() {
    let (mut f, id) = below(20);
    clear_floor(&mut f, id);
    let hoard = f.descent().hoard;
    let mut deeper = false;
    for _ in 0..DESCENT_REST_TICKS + 2 {
        guard(&mut f, id);
        f.step::<u16>(&[0]);
        deeper |= descent_events(&f).iter().any(|e| e.0 == DESCENT_FLOOR_EV && e.1 == 2);
    }
    assert!(deeper);
    let d = f.descent();
    assert_eq!((d.floor, d.phase, d.taken), (2, DESCENT_FIGHT, 0));
    assert_eq!(descent_level(20, 2), 20 + DESCENT_LEVEL_PER_FLOOR);
    assert!(descent_field(20, 3) > descent_field(20, 1), "deeper floors walk deeper fields' kinds");
    // Her guard off and her health gone: struck down, all down. THE LAST CANDLE raises her the first time (the
    // monsters round her burn away); the next time the run is lost.
    let (mut lost, mut candle) = (None, None);
    for _ in 0..secs(240) {
        let h = f.hero_mut(id);
        h.fx[FX_AEGIS as usize] = 0;
        h.health = h.health.min(1);
        f.step::<u16>(&[0]);
        if candle.is_none() && descent_events(&f).iter().any(|e| e.0 == DESCENT_CANDLE_EV && e.2 == DESCENT_CANDLES - 1) {
            let h = &f.heroes()[id as usize];
            let r = (DESCENT_CANDLE_PX * SUB) as i64;
            let m = f.monsters();
            let near = (0..m.hp.len()).filter(|&s| m.hp[s] > 0 && (m.x[s] - h.x) as i64 * (m.x[s] - h.x) as i64 + (m.y[s] - h.y) as i64 * (m.y[s] - h.y) as i64 <= r * r).count();
            candle = Some((h.alive(), h.health * 100 / h.max_health, near <= 2, f.descent().candles));
        }
        if descent_events(&f).iter().any(|e| e.0 == DESCENT_LOST_EV) {
            lost = Some(paid(&f, R_VAULT_LOSS));
            break;
        }
    }
    // (a birth of the same tick may stand inside the ring)
    assert_eq!(candle, Some((true, DESCENT_CANDLE_HEALTH_PCT, true, 1)), "the candle raised her once, the dark round her gone");
    let lost = lost.expect("all down again loses the descent");
    assert_eq!(lost, vec![(id, 0)]);
    assert_eq!(f.vault().unwrap().state, RUN_LOST);
    assert!(hoard * DESCENT_LOSS_PCT / 100 > 0);
}

#[test]
fn a_descent_saved_mid_rest_runs_on_to_the_same_hash() {
    let (mut f, id) = below(25);
    clear_floor(&mut f, id);
    let mut back = Field::from_bytes(&f.to_bytes(), 1).expect("reads back");
    assert_eq!(back.descent(), f.descent());
    assert_eq!(back.hash(), f.hash());
    for _ in 0..DESCENT_REST_TICKS + secs(3) {
        guard(&mut f, id);
        guard(&mut back, id);
        f.step::<u16>(&[0]);
        back.step::<u16>(&[0]);
    }
    assert_eq!(back.hash(), f.hash());
    assert_eq!(f.descent().floor, 2);
}

#[test]
fn a_warden_left_standing_withers_and_crumbles_and_says_so() {
    let (mut f, id) = below(20);
    let (mut withered, mut rose_at, mut cleared_at) = (false, None, None);
    for t in 0..DESCENT_FIGHT_TICKS + DESCENT_WARDEN_TICKS + DESCENT_WITHER_TICKS + secs(5) {
        guard(&mut f, id);
        f.step::<u16>(&[0]);
        withered |= descent_events(&f).iter().any(|e| e.0 == DESCENT_WITHER_EV);
        if descent_events(&f).iter().any(|e| e.0 == DESCENT_CLEARED_EV) {
            cleared_at.get_or_insert(t);
        }
        if let Some(b) = f.boss() {
            rose_at.get_or_insert(t);
            // Her blows do not count here: until its time is up it is kept whole.
            if t < rose_at.unwrap() + DESCENT_WARDEN_TICKS - 1 {
                let (slot, max) = (b.slot as usize, b.max_hp);
                f.monsters_mut().hp[slot] = max;
            }
        }
    }
    let (rose, cleared) = (rose_at.expect("the warden rose"), cleared_at.expect("the floor was cleared"));
    assert!(withered, "the wither is told");
    assert!(cleared >= rose + DESCENT_WARDEN_TICKS - 1 && cleared <= rose + DESCENT_WARDEN_TICKS + DESCENT_WITHER_TICKS + 1, "cleared within the wither: {}", cleared - rose);
    assert_eq!(f.descent().cleared, 1);
}

#[test]
fn a_cleared_floor_lifts_the_heroes_struck_down_on_it() {
    let mut f = Field::open_vault(VAULT_DESCENT, 0, 5, Config { monsters: 2_000, threads: 1 });
    let (hx, hy) = f.terrain().heart;
    let a = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 20), hx, hy + px(40));
    let b = add(&mut f, &Sheet::bench(PRIEST, HUMAN, 20), hx + px(30), hy + px(40));
    for _ in 0..secs(2) {
        guard(&mut f, a);
        guard(&mut f, b);
        f.step::<u16>(&[0, 0]);
    }
    // The priest is struck down (kept down, never raised by her friend), the knight clears the floor.
    let mut seen = Vec::new();
    for _ in 0..DESCENT_FIGHT_TICKS + secs(60) {
        guard(&mut f, a);
        let h = f.hero_mut(b);
        if h.alive() {
            h.fx[FX_AEGIS as usize] = 0;
            h.health = 0;
            h.downed = 1_000;
        }
        if let Some(bo) = f.boss().filter(|_| !f.heroes()[b as usize].alive()) {
            let s = bo.slot as usize;
            let (x, y) = (f.monsters().x[s], f.monsters().y[s]);
            f.monsters_mut().hp[s] = f.monsters().hp[s].min(1);
            let k = f.hero_mut(a);
            (k.x, k.y) = (x + px(10), y);
        }
        let down_before = !f.heroes()[b as usize].alive();
        f.step::<u16>(&[0, 0]);
        seen.extend(descent_events(&f));
        if f.descent().phase == DESCENT_REST {
            assert!(down_before, "she was down when the warden fell");
            break;
        }
    }
    assert!(seen.iter().any(|e| e.0 == DESCENT_CLEARED_EV), "the floor was cleared");
    let p = &f.heroes()[b as usize];
    assert!(p.alive() && p.health * 100 / p.max_health >= DESCENT_CLEARED_RISE_PCT - 1, "the priest rose for the rest");
}
