//! Cursed chests (rules 6, things to find): placed by the seed on open ground of their ring, woken only by interact,
//! a surge of births round a waking one, opened for the heroes up near it when the curse ends, then resting.
mod common;
use common::*;

fn chest(f: &Field, k: usize) -> ((i32, i32), Chest) {
    f.chests().nth(k).expect("a chest")
}

fn chest_events(f: &Field) -> Vec<(u8, u8, u16)> {
    f.events().iter().filter_map(|e| if let Event::Chest { index, state, hero } = *e { Some((index, state, hero)) } else { None }).collect()
}

#[test]
fn every_field_places_its_chests_on_open_ground_in_their_rings_and_apart() {
    let apart = (CHEST_APART_PX * SUB) as i64;
    for field in 0..6u8 {
        let mut counts = Vec::new();
        for seed in 1..=8u64 {
            let f = Field::open(field, seed, Config { monsters: 64, threads: 1 });
            let t = f.terrain();
            let again = Field::open(field, seed, Config { monsters: 64, threads: 1 });
            assert_eq!(t.chests, again.terrain().chests, "the seed places them");
            counts.push(t.chests.len());
            assert!(t.chests.len() >= CHESTS - 1, "field {field} seed {seed}: {} chests", t.chests.len());
            for (k, &(x, y)) in t.chests.iter().enumerate() {
                assert!(!t.wall(x, y) && !t.quiet(x, y), "field {field} seed {seed}: chest {k} on closed ground");
                for &(sx, sy) in t.waystones.iter().chain(t.altars.iter()).chain([t.gate, t.heart].iter()) {
                    assert!(dist2(x, y, sx, sy) >= apart * apart, "field {field} seed {seed}: chest {k} by a site");
                }
                for (j, &(ox, oy)) in t.chests.iter().enumerate() {
                    assert!(j == k || dist2(x, y, ox, oy) >= apart * apart, "field {field} seed {seed}: chests {k} and {j}");
                }
            }
            // All in the edge ring first, the heart's last when it is there.
            assert_eq!(ring_of(t.chests[0].0, t.chests[0].1), RING_EDGE);
        }
        println!("CHESTS field {field}: {counts:?} over 8 seeds");
    }
}

#[test]
fn interact_wakes_a_chest_and_its_end_pays_the_heroes_up_near_it_then_it_rests() {
    let mut f = quiet(1);
    let ((x, y), c) = chest(&f, 0);
    assert_eq!(c.state, CHEST_SHUT);
    let near = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), x, y);
    let far = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), x + px(CHEST_NEAR_PX + 200), y);
    // Walking over it does nothing.
    idle(&mut f, 3);
    assert_eq!(chest(&f, 0).1.state, CHEST_SHUT);
    let mut inputs = [0u16; 2];
    inputs[near as usize] = IN_INTERACT;
    f.step(&inputs);
    assert_eq!(chest_events(&f), vec![(0, CHEST_WOKE, near)]);
    assert_eq!(chest(&f, 0).1, Chest { state: CHEST_WAKING, left: CHEST_SURGE - 1 }, "the curse runs from the tick it woke");
    // Interact again does not wake it twice.
    f.step(&inputs);
    assert!(chest_events(&f).is_empty());
    let coin = f.heroes()[near as usize].coin;
    let mut paid = Vec::new();
    for _ in 0..CHEST_SURGE {
        f.step::<u16>(&[]);
        for e in f.events() {
            if let Event::Reward { kind, first, count, .. } = *e {
                paid.push((kind, f.rewarded(first, count).iter().map(|r| r.0).collect::<Vec<u16>>()));
            }
        }
        if !chest_events(&f).is_empty() {
            assert_eq!(chest_events(&f), vec![(0, CHEST_OPENED, u16::MAX)]);
            break;
        }
    }
    assert_eq!(paid, vec![(R_CURSED_CHEST, vec![near])], "only the hero near it, not {far}");
    assert!(f.heroes()[near as usize].coin > coin);
    assert_eq!(chest(&f, 0).1, Chest { state: CHEST_SPENT, left: CHEST_REST });
    // Spent: interact does nothing until it has rested.
    f.step(&inputs);
    assert!(chest_events(&f).is_empty());
    idle(&mut f, CHEST_REST);
    assert_eq!(chest(&f, 0).1.state, CHEST_SHUT);
}

#[test]
fn a_chest_nobody_stays_by_is_lost_and_pays_nothing() {
    let mut f = quiet(1);
    let ((x, y), _) = chest(&f, 1);
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), x, y);
    let mut inputs = [0u16; 1];
    inputs[id as usize] = IN_INTERACT;
    f.step(&inputs);
    f.hero_mut(id).x = x + px(CHEST_NEAR_PX + 100);
    let mut events = Vec::new();
    for _ in 0..CHEST_SURGE {
        f.step::<u16>(&[]);
        events.extend(chest_events(&f));
        assert!(!f.events().iter().any(|e| matches!(e, Event::Reward { .. })));
    }
    assert_eq!(events, vec![(1, CHEST_LOST, u16::MAX)]);
}

#[test]
fn a_waking_chest_brings_a_surge_round_it_and_the_state_keeps_it() {
    let run = |wake: bool| {
        let mut f = Field::open(1, 3, Config { monsters: 6_000, threads: 1 });
        let ((x, y), _) = chest(&f, 0);
        let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 60), x, y);
        let mut inputs = [0u16; 1];
        if wake {
            inputs[id as usize] = IN_INTERACT;
        }
        f.step(&inputs);
        idle(&mut f, 60);
        // The state carries the chest.
        let back = Field::from_bytes(&f.to_bytes(), 1).expect("state reads back");
        assert_eq!(back.chests().map(|c| c.1).collect::<Vec<_>>(), f.chests().map(|c| c.1).collect::<Vec<_>>());
        assert_eq!(back.hash(), f.hash());
        f.monster_count()
    };
    let (calm, surge) = (run(false), run(true));
    println!("CHEST_SURGE monsters after 3 s: {calm} without, {surge} with");
    assert!(surge >= calm + CHEST_SURGE_EXTRA / 2, "{calm} -> {surge}");
}

fn dist2(ax: i32, ay: i32, bx: i32, by: i32) -> i64 {
    let (dx, dy) = ((ax - bx) as i64, (ay - by) as i64);
    dx * dx + dy * dy
}
