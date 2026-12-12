//! Named rares (rules 6, things to find): one born in each ring after `RARE_FIRST`, off every hero's screen, of the
//! field's kinds, dormant until a hero comes near, never recycled; its death pays its chest and the ring waits again.
mod common;
use common::*;

fn rare_kill_rewards(f: &Field) -> Vec<Vec<u16>> {
    f.events()
        .iter()
        .filter_map(|e| if let Event::Reward { kind, first, count, .. } = *e { (kind == R_NAMED_RARE).then(|| f.rewarded(first, count).iter().map(|r| r.0).collect()) } else { None })
        .collect()
}

#[test]
fn each_ring_gets_its_named_rare_after_the_first_wait_and_it_stands_dormant() {
    let mut f = Field::open(1, 5, Config { monsters: 1_500, threads: 2 });
    // In the entrance's quiet zone nothing reaches her.
    let gate = f.terrain().gate;
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), gate.0, gate.1 - px(40));
    idle(&mut f, RARE_FIRST - 2);
    assert_eq!(f.rares().count(), 0, "none before the first wait");
    idle(&mut f, 4);
    let rares: Vec<(u8, u32)> = f.rares().collect();
    assert_eq!(rares.iter().map(|r| r.0).collect::<Vec<_>>(), vec![0, 1, 2], "one a ring");
    let row = &FIELDS[1];
    let m = f.monsters();
    for &(ring, slot) in &rares {
        let s = slot as usize;
        assert_eq!(m.flags[s], RARE | CHAMPION);
        assert_eq!(ring_of(m.x[s], m.y[s]), ring);
        assert!((row.first_kind..row.first_kind + row.kind_count).contains(&m.kind[s]));
        assert_eq!(m.hp[s], m.max_hp(s));
        assert!(m.max_hp(s) >= max_hp(m.kind[s], m.level[s], 0) * RARE_HEALTH_MUL / 2);
        assert!(m.stun[s] > 0, "dormant while nobody is near");
        println!("RARE ring {ring}: {} level {} health {}", rare_name(m.kind[s], ring), m.level[s], m.hp[s]);
    }
    // Still there a minute on (never recycled, never moved), and the state keeps them.
    let at: Vec<(i32, i32)> = rares.iter().map(|&(_, s)| (f.monsters().x[s as usize], f.monsters().y[s as usize])).collect();
    idle(&mut f, secs(60));
    assert_eq!(f.rares().collect::<Vec<_>>(), rares);
    assert_eq!(rares.iter().map(|&(_, s)| (f.monsters().x[s as usize], f.monsters().y[s as usize])).collect::<Vec<_>>(), at);
    let back = Field::from_bytes(&f.to_bytes(), 1).expect("state reads back");
    assert_eq!(back.rares().collect::<Vec<_>>(), rares);
    assert_eq!(back.hash(), f.hash());
    let _ = id;
}

#[test]
fn a_rare_wakes_when_a_hero_comes_near_and_its_death_pays_its_chest_and_its_ring_waits_again() {
    let mut f = Field::open(1, 5, Config { monsters: 1_500, threads: 2 });
    let gate = f.terrain().gate;
    add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), gate.0, gate.1 - px(40));
    idle(&mut f, RARE_FIRST + 2);
    let (ring, slot) = f.rares().next().expect("a rare");
    let (x, y) = (f.monsters().x[slot as usize], f.monsters().y[slot as usize]);
    let near = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 60), x + px(60), y);
    idle(&mut f, 3);
    assert_eq!(f.monsters().stun[slot as usize], 0, "awake with a hero by it");
    // Nearly dead: the next blow kills it.
    f.monsters_mut().hp[slot as usize] = 1;
    let mut paid = Vec::new();
    for _ in 0..secs(5) {
        f.step::<u16>(&[]);
        paid.extend(rare_kill_rewards(&f));
        if f.rares().all(|r| r.0 != ring) {
            break;
        }
    }
    assert!(f.rares().all(|r| r.0 != ring), "the ring waits again");
    assert_eq!(paid.len(), 1);
    assert!(paid[0].contains(&near));
}

#[test]
fn no_rare_is_born_in_a_vault_or_with_births_off() {
    let mut f = quiet(1);
    add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), FIELD / 2, FIELD / 2);
    idle(&mut f, RARE_FIRST + 2);
    assert_eq!(f.rares().count(), 0);
}
