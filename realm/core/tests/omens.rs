//! Omens (rules 6, omens): the Blood Moon the gateway raises (more and harder monsters, more luck, spared in the
//! vale) and the curse shrines a hero chooses to wake (a pack on her own beat, more luck, a timer), placed off safe
//! ground and its neutral ring.
mod common;
use common::*;

fn curse_events(f: &Field) -> Vec<(u8, u8, u16)> {
    f.events().iter().filter_map(|e| if let Event::Curse { index, state, hero } = *e { Some((index, state, hero)) } else { None }).collect()
}

fn moon_events(f: &Field) -> Vec<bool> {
    f.events().iter().filter_map(|e| if let Event::Moon { on, .. } = *e { Some(on) } else { None }).collect()
}

fn omens_up(f: &Field) -> usize {
    let m = f.monsters();
    m.hp.iter().zip(m.flags.iter()).filter(|&(&hp, &fl)| hp > 0 && fl & OMEN != 0).count()
}

fn shrine(f: &Field, k: usize) -> ((i32, i32), CurseShrine) {
    f.curse_shrines().nth(k).expect("a curse shrine")
}

#[test]
fn every_field_places_its_curse_shrines_off_safe_ground_its_ring_and_the_vale() {
    let apart = (CURSE_APART_PX * SUB) as i64;
    for field in 0..6u8 {
        let mut counts = Vec::new();
        for seed in 1..=6u64 {
            let f = Field::open(field, seed, Config { monsters: 64, threads: 1 });
            let t = f.terrain();
            assert_eq!(t.curse_shrines, Field::open(field, seed, Config { monsters: 64, threads: 1 }).terrain().curse_shrines, "the seed places them");
            counts.push(t.curse_shrines.len());
            assert!(!t.curse_shrines.is_empty(), "field {field} seed {seed}: no curse shrine");
            for (k, &(x, y)) in t.curse_shrines.iter().enumerate() {
                assert!(!t.wall(x, y), "field {field} seed {seed}: shrine {k} in a wall");
                // Not on safe ground nor its neutral ring, nor near it: a hero can take a curse only where fighting is.
                for r in [0, CURSE_PX, CURSE_PX * 4] {
                    for (dx, dy) in [(0, 0), (r, 0), (-r, 0), (0, r), (0, -r)] {
                        assert!(!f.neutral_at(x + px(dx), y + px(dy)), "field {field} seed {seed}: shrine {k} on neutral ground");
                    }
                }
                assert!(!t.in_vale(x, y), "field {field} seed {seed}: shrine {k} in the vale");
                for &(sx, sy) in t.chests.iter().chain(t.camps.iter()).chain(t.waystones.iter()).chain([t.gate, t.heart].iter()) {
                    assert!(dist(x, y, sx, sy) >= apart, "field {field} seed {seed}: shrine {k} by a site");
                }
            }
        }
        println!("CURSE SHRINES field {field}: {counts:?} over 6 seeds");
    }
}

#[test]
fn a_hero_takes_a_curse_by_pressing_interact_its_timer_runs_out_and_the_shrine_sleeps_then_rests() {
    let mut f = quiet(1);
    let ((x, y), c) = shrine(&f, 0);
    assert_eq!(c.state, CURSE_READY);
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), x, y);
    let other = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), x, y);
    // Standing on it does nothing: a curse is only ever chosen.
    idle(&mut f, 3);
    assert_eq!(shrine(&f, 0).1.state, CURSE_READY);
    let luck = f.luck(id);
    let mut inputs = [0u16; 2];
    inputs[id as usize] = IN_INTERACT;
    f.step(&inputs);
    assert_eq!(curse_events(&f), vec![(0, CURSE_TAKEN, id)]);
    assert_eq!(f.cursed(id), CURSE_TICKS - 1, "the timer runs from the tick she took it");
    assert_eq!(f.cursed(other), 0);
    // Held, it is not taken again; a press by another hero finds it taken.
    f.step(&inputs);
    inputs = [0, IN_INTERACT];
    f.step(&inputs);
    assert!(curse_events(&f).is_empty());
    assert_eq!(f.cursed(other), 0);
    idle(&mut f, 1);
    assert_eq!(f.luck(id), luck + CURSE_LUCK, "her luck is up while she bears it");
    assert_eq!(f.luck(other), luck);
    let mut ended = Vec::new();
    for _ in 0..CURSE_TICKS {
        f.step::<u16>(&[]);
        ended.extend(curse_events(&f));
    }
    assert_eq!(ended, vec![(0, CURSE_ENDED, id)]);
    assert_eq!(f.cursed(id), 0);
    assert_eq!(f.luck(id), luck);
    assert_eq!(shrine(&f, 0).1.state, CURSE_ASLEEP);
    // Asleep: a press does nothing until it rests again.
    inputs = [IN_INTERACT, 0];
    f.step(&inputs);
    assert!(curse_events(&f).is_empty());
    idle(&mut f, CURSE_REST);
    assert_eq!(shrine(&f, 0).1.state, CURSE_READY);
}

#[test]
fn a_curse_is_lifted_when_she_leaves_and_the_next_hero_in_her_slot_bears_none() {
    let mut f = quiet(2);
    let ((x, y), _) = shrine(&f, 0);
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), x, y);
    f.step(&[IN_INTERACT]);
    assert!(f.cursed(id) > 0);
    f.leave(id);
    let again = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), x, y);
    assert_eq!(again, id, "the slot is reused");
    assert_eq!(f.cursed(again), 0);
    assert_eq!(shrine(&f, 0).1.state, CURSE_ASLEEP);
}

#[test]
fn a_curse_brings_packs_round_her_over_the_horde_and_the_state_keeps_it() {
    let run = |take: bool| {
        let mut f = Field::open(1, 3, Config { monsters: 6_000, threads: 1 });
        let ((x, y), _) = shrine(&f, 0);
        let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 60), x, y);
        f.step(&[if take { IN_INTERACT } else { 0 }]);
        idle(&mut f, CURSE_EVERY * 6);
        let back = Field::from_bytes(&f.to_bytes(), 1).expect("state reads back");
        assert_eq!(back.hash(), f.hash());
        assert_eq!(back.cursed(id), f.cursed(id));
        assert_eq!(back.curse_shrines().map(|c| c.1).collect::<Vec<_>>(), f.curse_shrines().map(|c| c.1).collect::<Vec<_>>());
        (f.monster_count(), omens_up(&f))
    };
    let (calm, calm_omens) = (run(false), run(true));
    assert_eq!(calm.1, 0, "no omen without a curse");
    assert!(calm_omens.1 > 0, "a curse brings its packs");
    assert!(calm_omens.0 > calm.0, "over the horde: {} against {}", calm_omens.0, calm.0);
}

#[test]
fn the_blood_moon_rises_raises_the_horde_and_luck_brings_packs_and_sets() {
    let open = || {
        let mut f = Field::open(2, 7, Config { monsters: 6_000, threads: 1 });
        f.set_clock(1_000);
        let (x, y) = spot(&f, 6);
        let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 60), x, y);
        (f, id)
    };
    let (mut calm, _) = open();
    let (mut f, id) = open();
    idle(&mut f, 1);
    let luck = f.luck(id);
    f.set_moon(f.clock() + MOON_TICKS as u64);
    f.step::<u16>(&[]);
    assert_eq!(moon_events(&f), vec![true]);
    assert!(f.moon_on());
    assert_eq!(f.luck(id), luck + MOON_LUCK);
    // Said again (a copy armed twice), nothing changes.
    let left = f.moon_left();
    f.set_moon(f.clock() + 1);
    assert_eq!(f.moon_left(), left);
    idle(&mut f, MOON_EVERY * 6);
    idle(&mut calm, MOON_EVERY * 6 + 1);
    assert!(omens_up(&f) > 0, "the moon brings its packs");
    assert_eq!(omens_up(&calm), 0);
    assert!(f.monster_count() > calm.monster_count(), "{} against {}", f.monster_count(), calm.monster_count());
    // Harder: the horde born under it stands over the ground (its mean level is over the calm field's).
    let mean = |f: &Field| {
        let m = f.monsters();
        let lv: Vec<u64> = (0..m.hp.len()).filter(|&i| m.hp[i] > 0 && m.flags[i] & OMEN == 0).map(|i| m.level[i] as u64).collect();
        lv.iter().sum::<u64>() * 100 / lv.len().max(1) as u64
    };
    assert!(mean(&f) > mean(&calm), "{} against {}", mean(&f), mean(&calm));
    let back = Field::from_bytes(&f.to_bytes(), 1).expect("state reads back");
    assert_eq!((back.moon_left(), back.hash()), (f.moon_left(), f.hash()));
    let mut set = Vec::new();
    for _ in 0..MOON_TICKS {
        f.step::<u16>(&[]);
        set.extend(moon_events(&f));
    }
    assert_eq!(set, vec![false]);
    assert!(!f.moon_on());
    assert_eq!(f.luck(id), luck);
}

#[test]
fn no_moon_pack_comes_for_a_hero_in_the_vale() {
    let mut f = Field::open(0, 1, Config { monsters: 6_000, threads: 1 });
    let (gx, gy) = f.terrain().gate;
    let (x, y) = (gx, gy - px(GATE_ENTRY_PX_CORE));
    assert!(f.terrain().in_vale(x, y), "the gate's ground is the vale");
    add(&mut f, &Sheet::bench(NOVICE, HUMAN, 1), x, y);
    f.set_moon(f.clock() + MOON_TICKS as u64);
    idle(&mut f, MOON_EVERY * 4);
    assert!(f.moon_on());
    assert_eq!(omens_up(&f), 0);
}

/// Just in front of the gate (px), on the vale's ground.
const GATE_ENTRY_PX_CORE: i32 = 120;
