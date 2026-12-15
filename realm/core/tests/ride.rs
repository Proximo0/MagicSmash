//! Riding (tables::beasts, ride.rs): a summon standing still, the mount's speed only in the saddle, no weapon or
//! skills there, thrown by a blow, and the state keeps all of it.
mod common;
use common::*;
use realm_core::ride::{IN_RIDE, ON_FOOT, RIDING, SUMMONING, ride_ask, ride_asked, ride_state, ride_ticks};

fn rider(f: &mut Field, mount: u8) -> u16 {
    let (x, y) = spot(f, 16);
    let mut s = bare(HALBERDIER, 10);
    s.mount = mount;
    let id = add(f, &s, x, y);
    guard(f, id);
    warm(f);
    id
}

fn summon(f: &mut Field, id: u16) {
    step(f, &[ride_ask(0)]);
    for _ in 0..RIDE_SUMMON_TICKS {
        step(f, &[0]);
    }
    assert_eq!(ride_state(&f.heroes()[id as usize]), RIDING, "in the saddle after {RIDE_SUMMON_TICKS} ticks");
}

#[test]
fn the_ride_button_is_the_pick_bits_at_one_without_an_emote() {
    let w = ride_ask(3 | IN_SKILL1);
    assert!(ride_asked(w) && w & IN_DIR == 3 && w & IN_SKILL1 != 0);
    assert_eq!(w & IN_PICK, IN_RIDE);
    assert!(!ride_asked(realm_core::emote::ask(0, 2)), "emote 2 has the same pick bits, with bit 7");
    assert_eq!(realm_core::emote::asked(w), 0, "and the ride button is no emote");
}

#[test]
fn a_summon_takes_its_time_standing_still_and_walking_stops_it() {
    let mut f = quiet(0);
    let id = rider(&mut f, 1);
    step(&mut f, &[ride_ask(0)]);
    assert_eq!(ride_state(&f.heroes()[id as usize]), SUMMONING);
    step(&mut f, &[1]);
    assert_eq!(ride_state(&f.heroes()[id as usize]), ON_FOOT, "a step stops the summon");
    summon(&mut f, id);
    step(&mut f, &[ride_ask(0)]);
    assert_eq!(ride_state(&f.heroes()[id as usize]), ON_FOOT, "the button again gets her down");
}

#[test]
fn without_a_mount_the_button_does_nothing() {
    let mut f = quiet(0);
    let id = rider(&mut f, 0);
    step(&mut f, &[ride_ask(0)]);
    assert_eq!(f.heroes()[id as usize].ride, 0);
}

#[test]
fn she_rides_at_her_mounts_speed_and_every_rarity_is_a_little_faster() {
    for w in MOUNTS.windows(2) {
        assert!(w[1].rarity > w[0].rarity && w[1].speed_pct > w[0].speed_pct && w[1].speed_pct - w[0].speed_pct <= 5, "modest steps");
    }
    let walked = |mount: u8, ride: bool| {
        let mut f = quiet(0);
        let id = rider(&mut f, mount);
        if ride {
            summon(&mut f, id);
        }
        let x0 = f.heroes()[id as usize].x;
        for _ in 0..20 {
            step(&mut f, &[1]);
        }
        let h = &f.heroes()[id as usize];
        (h.x - x0, f.mods(id).unwrap().move_pct)
    };
    let (foot, pct0) = walked(1, false);
    for m in 1..=MOUNTS.len() as u8 {
        let (rode, pct) = walked(m, true);
        assert_eq!(pct - pct0, MOUNTS[m as usize - 1].speed_pct, "mount {m}'s speed is added");
        assert_eq!((foot, rode), (20 * (HERO_STEP * (100 + pct0) / 100), 20 * (HERO_STEP * (100 + pct) / 100)), "mount {m} walks that much farther");
    }
}

#[test]
fn in_the_saddle_no_weapon_fires_and_a_skill_only_gets_her_down() {
    let mut f = quiet(0);
    let id = rider(&mut f, 3);
    summon(&mut f, id);
    for _ in 0..60 {
        step(&mut f, &[0]);
        assert!(!f.heroes()[id as usize].fired, "the weapon is still");
    }
    step(&mut f, &[IN_SKILL1]);
    assert_eq!(count(&f, SKILL), 0, "the press casts nothing");
    assert_eq!(ride_state(&f.heroes()[id as usize]), ON_FOOT);
    step(&mut f, &[IN_SKILL1]);
    assert_eq!(count(&f, SKILL), 1, "on foot it casts");
}

#[test]
fn a_blow_throws_her_and_the_mount_waits_before_it_comes_again() {
    let mut f = quiet(0);
    let id = rider(&mut f, 2);
    summon(&mut f, id);
    f.hero_mut(id).fx[FX_AEGIS as usize] = 0;
    let (x, y) = (f.heroes()[id as usize].x, f.heroes()[id as usize].y);
    mon(&mut f, 0, 1, x + px(12), y);
    let mut thrown = false;
    for _ in 0..200 {
        step(&mut f, &[0]);
        if f.heroes()[id as usize].hurt {
            thrown = true;
            break;
        }
    }
    assert!(thrown, "the monster reached her");
    let h = &f.heroes()[id as usize];
    assert_eq!((ride_state(h), ride_ticks(h)), (ON_FOOT, RIDE_THROWN_TICKS));
    guard(&mut f, id);
    step(&mut f, &[ride_ask(0)]);
    assert_eq!(ride_state(&f.heroes()[id as usize]), ON_FOOT, "the mount does not come yet");
    let copy = Field::from_bytes(&f.to_bytes(), 1).expect("loads");
    assert_eq!((copy.heroes()[id as usize].ride, copy.hash()), (f.heroes()[id as usize].ride, f.hash()), "the state keeps the wait");
}

#[test]
fn the_state_keeps_her_in_the_saddle() {
    let mut f = quiet(0);
    let id = rider(&mut f, 6);
    summon(&mut f, id);
    let copy = Field::from_bytes(&f.to_bytes(), 1).expect("loads");
    assert_eq!(ride_state(&copy.heroes()[id as usize]), RIDING);
    assert_eq!((copy.heroes()[id as usize].sheet.mount, copy.hash()), (6, f.hash()));
}
