//! THE BESET LANTERN (rules 6, public events; `lantern.rs`): set down a short walk from a hero after `LANTERN_FIRST`,
//! lit by a hero coming to it, three waves from three sides (the last with BROTHER MOTH), monsters at the flame strike
//! it, held when the time is up pays everyone near, put out it pays nobody, Brother Moth slain mends it, unwatched it
//! goes dark, and a siege saved and read back runs on to the same hash.
mod common;
use common::*;

fn lantern_events(f: &Field) -> Vec<(u8, u32, u8)> {
    f.events().iter().filter_map(|e| if let Event::Lantern { state, hp, wave } = *e { Some((state, hp, wave)) } else { None }).collect()
}

fn lantern_paid(f: &Field) -> Vec<u16> {
    f.events()
        .iter()
        .filter_map(|e| if let Event::Reward { kind, first, count, .. } = *e { (kind == R_LANTERN).then(|| f.rewarded(first, count).iter().map(|r| r.0).collect::<Vec<_>>()) } else { None })
        .flatten()
        .collect()
}

/// A field with births off, a lantern set down on open ground and a guarded level-40 knight standing at it (she lights
/// it on the next tick).
fn lit(field: u8) -> (Field, (i32, i32), u16) {
    let mut f = quiet(field);
    let at = spot(&f, 30);
    f.post_lantern(at.0, at.1);
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 40), at.0, at.1);
    guard(&mut f, id);
    idle(&mut f, 1);
    assert_eq!(f.lantern().state, LANTERN_RUNNING, "lit by the hero at it");
    (f, at, id)
}

/// Degrees (0..360) of a point round the lantern.
fn deg_of(x: i32, y: i32, at: (i32, i32)) -> f64 {
    let d = ((y - at.1) as f64).atan2((x - at.0) as f64).to_degrees();
    (d + 360.0) % 360.0
}

#[test]
fn a_field_sets_its_lantern_down_near_a_hero_and_it_goes_dark_unwatched() {
    let mut f = Field::open(0, 9, Config { monsters: 1_500, threads: 2 });
    let gate = f.terrain().gate;
    let at = (gate.0, gate.1 - px(40));
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), at.0, at.1);
    idle(&mut f, LANTERN_FIRST - 2);
    assert_eq!(f.lantern().state, LANTERN_WAIT);
    let mut seen = Vec::new();
    for _ in 0..secs(2) {
        // She stays where she stood (the horde must not move her off the gate's ground).
        let h = f.hero_mut(id);
        (h.x, h.y) = at;
        f.step::<u16>(&[]);
        seen.extend(lantern_events(&f));
        if f.lantern().state == LANTERN_POSTED {
            break;
        }
    }
    let l = f.lantern();
    assert_eq!(l.state, LANTERN_POSTED, "set down after the first wait");
    assert_eq!(seen, vec![(LANTERN_POST_EV, 0, 0)]);
    let d = dist(l.x, l.y, at.0, at.1) / SUB as i64;
    assert!((LANTERN_SPOT_MIN_PX as i64..=LANTERN_SPOT_MAX_PX as i64 + 1).contains(&d), "a short walk from her: {d} px");
    assert!(!f.terrain().quiet(l.x, l.y) && !f.terrain().wall(l.x, l.y));
    assert!(!f.neutral_at(l.x, l.y), "open ground a fight can be held on, not a safe place's ring");
    let back = Field::from_bytes(&f.to_bytes(), 1).expect("state reads back");
    assert_eq!(back.lantern(), l);
    assert_eq!(back.hash(), f.hash());
    // Nobody comes: it goes dark and the field waits again.
    let mut dark = false;
    for _ in 0..LANTERN_POST + 2 {
        let h = f.hero_mut(id);
        (h.x, h.y) = at;
        f.step::<u16>(&[]);
        dark |= lantern_events(&f).iter().any(|e| e.0 == LANTERN_DARK);
    }
    assert!(dark);
    assert_eq!(f.lantern().state, LANTERN_WAIT);
    assert!(f.lantern().left > LANTERN_EVERY - 3, "the next one after LANTERN_EVERY");
}

#[test]
fn three_waves_come_from_three_sides_and_the_last_brings_brother_moth() {
    let (mut f, at, _) = lit(0);
    // Each wave's slots and where each was born.
    let mut waves: Vec<Vec<(u32, i32, i32)>> = Vec::new();
    let mut events = Vec::new();
    for _ in 0..LANTERN_WAVE_GAP * LANTERN_WAVES as u32 {
        guard(&mut f, 0);
        f.step::<u16>(&[]);
        let ev = lantern_events(&f);
        if ev.iter().any(|e| e.0 == LANTERN_WAVE_EV || e.0 == LANTERN_MOTH) {
            let m = f.monsters();
            waves.push(f.born().iter().map(|&s| (s, m.x[s as usize], m.y[s as usize])).collect());
        }
        // Born monsters are kept from the knight (she would kill them before their places are read).
        events.extend(ev);
    }
    // The first the tick after she lit it, then one each `LANTERN_WAVE_GAP`, the last with him.
    let states: Vec<u8> = events.iter().map(|e| e.0).collect();
    assert_eq!(states.iter().filter(|&&s| s == LANTERN_WAVE_EV).count(), 2, "{states:?}");
    assert_eq!(states.iter().filter(|&&s| s == LANTERN_MOTH).count(), 1, "{states:?}");
    assert_eq!(f.lantern().waves, LANTERN_WAVES);
    let m = f.monsters();
    let mut sides = Vec::new();
    for w in &waves {
        assert_eq!(w.len() as u32, lantern_wave_size(realm_core::level_at(0, at.0, at.1), 1), "one hero near: the base wave");
        for &(_, x, y) in w {
            let d = dist(x, y, at.0, at.1) / SUB as i64;
            assert!((LANTERN_BIRTH_MIN_PX as i64 - 1..=LANTERN_BIRTH_MAX_PX as i64 + 1).contains(&d), "born {d} px out");
        }
        let (sx, sy) = w.iter().fold((0f64, 0f64), |(a, b), &(_, x, y)| {
            let r = deg_of(x, y, at).to_radians();
            (a + r.cos(), b + r.sin())
        });
        sides.push((sy.atan2(sx).to_degrees() + 360.0) % 360.0);
    }
    // Each wave a third of the way round from the one before.
    assert_eq!(sides.len(), 3);
    for k in 1..3 {
        let apart = (sides[k] - sides[k - 1] + 360.0) % 360.0;
        assert!((apart - 120.0).abs() < 30.0, "sides {sides:?}");
    }
    let moth = f.lantern().moth;
    assert_ne!(moth, NO_MOTH, "Brother Moth is up");
    let s = moth as usize;
    assert_eq!(m.kind[s], LANTERN_MOTH_KIND);
    assert!(m.flags[s] & 2 != 0, "a champion");
    assert!(waves[2].iter().any(|w| w.0 == moth), "at the head of the last wave");
    let (mx, my, hp, max) = f.lantern_moth().expect("his place for the client");
    assert_eq!((mx, my), (m.x[s], m.y[s]));
    assert!(hp > 0 && hp <= max);
}

#[test]
fn a_lantern_kept_clear_holds_and_pays_everyone_near_and_not_the_far() {
    let (mut f, at, id) = lit(1);
    let far = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 40), at.0 + px(LANTERN_NEAR_PX + 300), at.1);
    guard(&mut f, far);
    let mut paid = Vec::new();
    let mut held = None;
    for _ in 0..LANTERN_SECS + 2 {
        // Every monster of the siege is a breath from death: the knight cuts each down as it comes.
        for &s in f.born().to_vec().iter() {
            f.monsters_mut().hp[s as usize] = 1;
        }
        // The guard (`FX_AEGIS`) runs out in 50 s; she keeps it all siege.
        guard(&mut f, id);
        guard(&mut f, far);
        f.step::<u16>(&[]);
        paid.extend(lantern_paid(&f));
        if let Some(e) = lantern_events(&f).into_iter().find(|e| e.0 == LANTERN_HELD) {
            held = Some(e);
            break;
        }
    }
    let held = held.expect("held when the time is up");
    assert!(held.1 > 0, "still burning");
    assert_eq!(paid, vec![id], "the hero near it, not the one far off");
    assert_eq!(f.lantern().state, LANTERN_WAIT);
    assert_eq!(f.lantern().left, LANTERN_EVERY);
    // The spot is kept: the client reads where the event was from it (the banner is for heroes near).
    assert_eq!((f.lantern().x, f.lantern().y), at);
}

#[test]
fn monsters_crowding_the_flame_put_it_out_and_nobody_is_paid() {
    let mut f = quiet(0);
    let at = spot(&f, 30);
    f.post_lantern(at.0, at.1);
    // A weak hero lights it and stands in the crowd; she cannot cut them down fast enough.
    let id = add(&mut f, &bare(PRIEST, 1), at.0, at.1);
    guard(&mut f, id);
    idle(&mut f, 1);
    let kind = FIELDS[0].first_kind + 2;
    for k in 0..30 {
        let (dx, dy) = (k % 6 * 6 - 15, k / 6 * 6 - 15);
        mon(&mut f, kind, 30, at.0 + px(dx), at.1 + px(dy));
    }
    let (mut lost, mut paid, mut last_hp) = (None, Vec::new(), f.lantern().max_hp);
    for _ in 0..LANTERN_SECS + 2 {
        f.step::<u16>(&[]);
        paid.extend(lantern_paid(&f));
        if f.lantern().state == LANTERN_RUNNING {
            assert!(f.lantern().hp <= last_hp, "the flame only falls while they strike");
            last_hp = f.lantern().hp;
        }
        if let Some(e) = lantern_events(&f).into_iter().find(|e| e.0 == LANTERN_LOST) {
            lost = Some(e);
            break;
        }
    }
    assert_eq!(lost.expect("it goes out").1, 0);
    assert!(paid.is_empty());
    assert_eq!(f.lantern().state, LANTERN_WAIT);
    assert_eq!((f.lantern().x, f.lantern().y), at);
}

#[test]
fn brother_moth_slain_flees_and_the_flame_steadies() {
    let (mut f, at, _) = lit(0);
    while f.lantern().moth == NO_MOTH {
        guard(&mut f, 0);
        f.step::<u16>(&[]);
        assert_eq!(f.lantern().state, LANTERN_RUNNING);
    }
    // The flame half spent; Brother Moth a breath from death at the knight's feet.
    let s = f.lantern().moth as usize;
    let mut fled = None;
    for _ in 0..secs(10) {
        let m = f.monsters_mut();
        m.hp[s] = 1;
        (m.x[s], m.y[s]) = (at.0 + px(12), at.1);
        guard(&mut f, 0);
        f.step::<u16>(&[]);
        if let Some(e) = lantern_events(&f).into_iter().find(|e| e.0 == LANTERN_MOTH_FLED) {
            fled = Some(e);
            break;
        }
    }
    let (_, hp, _) = fled.expect("slain, he flees");
    assert_eq!(f.lantern().moth, NO_MOTH);
    assert!(f.lantern_moth().is_none());
    assert_eq!(hp, f.lantern().hp);
    assert!(hp >= f.lantern().max_hp * LANTERN_MOTH_MEND_PCT / 100, "the flame steadies: {hp} of {}", f.lantern().max_hp);
}

#[test]
fn more_heroes_near_bring_bigger_waves_and_a_flame_shared_out_or_grown_on_novice_ground() {
    let mut f = quiet(2);
    let at = spot(&f, 30);
    f.post_lantern(at.0, at.1);
    for k in 0..4 {
        let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 40), at.0 + px(30 * k), at.1);
        guard(&mut f, id);
    }
    idle(&mut f, 2);
    let l = f.lantern();
    assert_eq!(l.heroes, 4);
    assert_eq!(l.max_hp, lantern_health(realm_core::level_at(2, at.0, at.1), 4));
    assert_eq!(f.born().len() as u32, (LANTERN_WAVE + 3 * LANTERN_WAVE_PER_HERO).min(LANTERN_WAVE_MAX));
    // Skilled heroes: a pair keeps the whole flame, a third and fourth share it out (they clear waves before the flame).
    assert_eq!(lantern_health(20, 2), lantern_health(20, 1));
    assert!(lantern_health(20, 4) < lantern_health(20, 3) && lantern_health(20, 3) < lantern_health(20, 2));
    // Novices (no skill that strikes a crowd): smaller waves that grow less, and a flame that grows with the party.
    assert!(lantern_health(5, 4) > lantern_health(5, 2) && lantern_health(5, 2) > lantern_health(5, 1));
    assert!(lantern_health(5, 1) > lantern_health(SKILL1_LEVEL, 1) / 2);
    assert!(lantern_wave_size(5, 4) < lantern_wave_size(20, 4) && lantern_wave_size(5, 1) < lantern_wave_size(20, 1));
    assert_eq!(lantern_wave_size(20, 30), LANTERN_WAVE_MAX);
    // The flame's health grows with the ground's level as a monster's blows do.
    assert!(lantern_health(40, 1) > 2 * lantern_health(SKILL1_LEVEL, 1));
}

#[test]
fn a_siege_saved_and_read_back_runs_on_to_the_same_hash() {
    let (mut f, _, _) = lit(0);
    for _ in 0..LANTERN_WAVE_GAP * 2 + secs(3) {
        guard(&mut f, 0);
        f.step::<u16>(&[]);
    }
    assert_ne!(f.lantern().moth, NO_MOTH);
    let mut g = Field::from_bytes(&f.to_bytes(), 1).expect("reads back");
    assert_eq!(g.lantern(), f.lantern());
    for _ in 0..secs(20) {
        f.step::<u16>(&[]);
        g.step::<u16>(&[]);
    }
    assert_eq!(f.hash(), g.hash());
    assert_eq!(f.lantern(), g.lantern());
}

