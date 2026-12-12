//! Camps (rules 6, things to find): placed by the seed in their rings, standing after `CAMP_FIRST` out of every
//! hero's reach, held asleep and never recycled, woken by a hero near, broken by their captain's death (a chest for
//! those who shared it), standing again later.
mod common;
use common::*;

fn camp_events(f: &Field) -> Vec<(u8, u8)> {
    f.events().iter().filter_map(|e| if let Event::Camp { index, state } = *e { Some((index, state)) } else { None }).collect()
}

fn camp_paid(f: &Field) -> Vec<u16> {
    f.events()
        .iter()
        .filter_map(|e| if let Event::Reward { kind, first, count, .. } = *e { (kind == R_CAMP).then(|| f.rewarded(first, count).iter().map(|r| r.0).collect::<Vec<_>>()) } else { None })
        .flatten()
        .collect()
}

/// Members of camp `k`: CAMP-flagged monsters within its reach.
fn folk(f: &Field, at: (i32, i32)) -> Vec<usize> {
    let m = f.monsters();
    (0..m.hp.len()).filter(|&i| m.hp[i] > 0 && m.flags[i] & CAMP != 0 && dist(m.x[i], m.y[i], at.0, at.1) <= px(CAMP_GUARD_MAX_PX + 80) as i64).collect()
}

#[test]
fn every_field_places_its_camps_in_their_rings_on_open_ground_and_apart() {
    for field in 0..6u8 {
        for seed in 1..=6u64 {
            let f = Field::open(field, seed, Config { monsters: 64, threads: 1 });
            let t = f.terrain();
            assert_eq!(t.camps, Field::open(field, seed, Config { monsters: 64, threads: 1 }).terrain().camps);
            assert!(t.camps.len() >= CAMPS - 1, "field {field} seed {seed}: {} camps", t.camps.len());
            for (k, &(x, y)) in t.camps.iter().enumerate() {
                assert!(!t.wall(x, y) && !t.quiet(x, y), "field {field} seed {seed}: camp {k} on closed ground");
                for &(cx, cy) in t.chests.iter().chain([t.gate, t.heart].iter()) {
                    assert!(dist(x, y, cx, cy) >= px(CAMP_APART_PX) as i64, "field {field} seed {seed}: camp {k} by a site");
                }
            }
        }
    }
}

#[test]
fn a_camp_stands_asleep_wakes_for_a_hero_and_its_captains_death_pays_and_breaks_it() {
    let mut f = Field::open(1, 5, Config { monsters: 3_000, threads: 2 });
    let gate = f.terrain().gate;
    add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), gate.0, gate.1 - px(40));
    idle(&mut f, CAMP_FIRST + 2);
    let camps: Vec<((i32, i32), Camp)> = f.camps().collect();
    assert!(camps.iter().all(|c| c.1.state == CAMP_ASLEEP), "all stand: {camps:?}");
    let (at, c) = camps[0];
    let members = folk(&f, at);
    assert_eq!(members.len() as u32, CAMP_GUARDS + 1, "the captain and his guards");
    let m = f.monsters();
    let cap = c.captain as usize;
    assert_eq!(m.flags[cap], ELITE | CHAMPION | CAMP);
    assert_eq!(m.level[cap], (level_at(1, at.0, at.1) + CAMP_LEVEL_UP).min(CLASS_LEVEL_MAX));
    assert_eq!(members.iter().filter(|&&i| i != cap && m.flags[i] & ELITE != 0).count() as u32, CAMP_ELITES);
    // Asleep for a minute: held where they stand, not recycled.
    let before: Vec<(i32, i32)> = members.iter().map(|&i| (f.monsters().x[i], f.monsters().y[i])).collect();
    idle(&mut f, secs(60));
    assert_eq!(members.iter().map(|&i| (f.monsters().x[i], f.monsters().y[i])).collect::<Vec<_>>(), before, "still asleep");
    let back = Field::from_bytes(&f.to_bytes(), 1).expect("state reads back");
    assert_eq!(back.camps().collect::<Vec<_>>(), f.camps().collect::<Vec<_>>());
    assert_eq!(back.hash(), f.hash());
    // A guarded knight walks up: it wakes, the guards lose the flag, the captain keeps it.
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 60), at.0 + px(CAMP_WAKE_PX - 60), at.1);
    guard(&mut f, id);
    let mut woke = false;
    for _ in 0..3 {
        f.step::<u16>(&[]);
        woke |= camp_events(&f).contains(&(0, CAMP_WOKE));
    }
    assert!(woke);
    assert_eq!(f.camps().next().unwrap().1.state, CAMP_AWAKE);
    assert_eq!(folk(&f, at), vec![cap], "only the captain keeps the flag");
    // The captain at one health: the knight's next blows kill him.
    f.monsters_mut().hp[cap] = 1;
    let (cx, cy) = (f.monsters().x[cap], f.monsters().y[cap]);
    f.hero_mut(id).x = cx - px(20);
    f.hero_mut(id).y = cy;
    let (mut paid, mut broken) = (Vec::new(), false);
    for _ in 0..secs(10) {
        f.step::<u16>(&[]);
        paid.extend(camp_paid(&f));
        broken |= camp_events(&f).contains(&(0, CAMP_BROKEN));
        if broken {
            break;
        }
    }
    assert!(broken, "the captain fell");
    assert!(paid.contains(&id));
    let c = f.camps().next().unwrap().1;
    assert_eq!((c.state, c.left), (CAMP_WAITING, CAMP_EVERY - 1), "waits again (one tick gone)");
}

#[test]
fn no_camp_stands_with_births_off_or_near_a_hero() {
    let mut f = quiet(1);
    add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), FIELD / 2, FIELD / 2);
    idle(&mut f, CAMP_FIRST + 2);
    assert!(f.camps().all(|c| c.1.state == CAMP_WAITING));
    let mut f = Field::open(1, 5, Config { monsters: 3_000, threads: 2 });
    let at = f.terrain().camps[0];
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 60), at.0 + px(200), at.1);
    guard(&mut f, id);
    idle(&mut f, CAMP_FIRST + 2);
    assert_eq!(f.camps().next().unwrap().1.state, CAMP_WAITING, "never rises in sight");
}
