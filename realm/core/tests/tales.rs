//! Story encounters (rules 6, things to find): a tale finds a hero out in a field on its own stream, waits a short walk
//! away, is met and read; interact is the first choice and walking away the second; what comes of it is its row's
//! plain end or its twist: a chest, coin, a pack, a trial, health, a curse, a lead to a second place, blood.
mod common;
use common::*;

fn tale_events(f: &Field) -> Vec<(u16, u8, u8, u8)> {
    f.events().iter().filter_map(|e| if let Event::Tale { hero, kind, state, outcome, .. } = *e { Some((hero, kind, state, outcome)) } else { None }).collect()
}

fn tale_paid(f: &Field) -> Vec<u16> {
    f.events()
        .iter()
        .filter_map(|e| if let Event::Reward { kind, first, count, .. } = *e { (kind == R_TALE).then(|| f.rewarded(first, count).iter().map(|r| r.0).collect::<Vec<_>>()) } else { None })
        .flatten()
        .collect()
}

/// A guarded level-30 knight on open ground with tale `kind` posted on her (roll `roll`: 1 is the plain end, 0 the twist).
fn met(kind: u8, roll: u32) -> (Field, u16, (i32, i32)) {
    let mut f = quiet(1);
    let at = spot(&f, 12);
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), at.0, at.1);
    guard(&mut f, id);
    assert!(f.post_tale(id, kind, at.0, at.1, roll));
    step(&mut f, &[]);
    assert!(tale_events(&f).contains(&(id, kind, TALE_SPOKE, 0)), "she stands on it: met at once");
    (f, id, at)
}

/// Reads out the tale, then presses interact once.
fn take(f: &mut Field) -> Vec<(u16, u8, u8, u8)> {
    idle(f, TALE_READ);
    step(f, &[IN_INTERACT]);
    tale_events(f)
}

#[test]
fn every_tale_is_written_whole_and_walking_away_never_looses_a_pack() {
    assert!(TALE_ROWS.len() >= 8);
    for t in &TALE_ROWS {
        assert!(!t.name.is_empty() && !t.take.is_empty() && !t.leave.is_empty(), "{}", t.name);
        assert!(t.lines.iter().all(|l| !l.is_empty() && l.len() <= 72), "{}: three short lines", t.name);
        for e in t.took.iter().chain(t.left.iter()) {
            assert!(e.out < OUTCOMES && !e.line.is_empty(), "{}", t.name);
        }
        assert!(t.left.iter().all(|e| matches!(e.out, OUT_NOTHING | OUT_COIN | OUT_HEAL | OUT_CURSE)), "{}: walking away is never a fight", t.name);
        let leads = t.took.iter().any(|e| e.out == OUT_LEAD);
        assert_eq!(leads, t.found.iter().all(|e| !e.line.is_empty() && e.out != OUT_LEAD), "{}: a lead finds something", t.name);
    }
}

#[test]
fn a_tale_finds_a_hero_a_short_walk_away_on_its_own_stream_and_fades_unmet() {
    let mut f = Field::open(1, 5, Config { monsters: 1_500, threads: 2 });
    let at = try_spot(&f, 6).expect("open ground");
    assert!(!f.terrain().quiet(at.0, at.1));
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), at.0, at.1);
    guard(&mut f, id);
    let mut found = None;
    for t in 0..secs(40 * 60) {
        guard(&mut f, id);
        f.step::<u16>(&[]);
        if let Some(e) = tale_events(&f).first() {
            found = Some((t, *e));
            break;
        }
    }
    let (ticks, e) = found.expect("a tale found her within forty minutes");
    assert_eq!((e.0, e.2), (id, TALE_FOUND));
    let t = f.tales().next().unwrap();
    let h = &f.heroes()[id as usize];
    let d = dist(t.x, t.y, h.x, h.y) / SUB as i64;
    assert!((TALE_SPOT_MIN_PX as i64 - 2..=TALE_SPOT_MAX_PX as i64 + 2).contains(&d), "a short walk: {d} px");
    assert!(!f.terrain().quiet(t.x, t.y) && !f.terrain().wall(t.x, t.y));
    println!("TALE {} found her after {} s, {d} px away", TALE_ROWS[t.kind as usize].name, ticks / TICK_HZ);
    let back = Field::from_bytes(&f.to_bytes(), 1).expect("state reads back");
    assert_eq!(back.tales().collect::<Vec<_>>(), f.tales().collect::<Vec<_>>());
    assert_eq!(back.hash(), f.hash());
    // She never walks to it (she stands far off): it fades.
    f.hero_mut(id).x = t.x + px(TALE_LEAVE_PX * 3);
    let mut faded = false;
    for _ in 0..TALE_WAIT + 2 {
        guard(&mut f, id);
        f.step::<u16>(&[]);
        faded |= tale_events(&f).iter().any(|e| e.2 == TALE_FADED);
    }
    assert!(faded);
}

#[test]
fn interact_after_reading_is_the_first_choice_and_a_chest_is_paid() {
    let (mut f, id, _) = met(0, 1);
    // A held button before she has read is not a choice.
    step(&mut f, &[IN_INTERACT]);
    assert!(tale_events(&f).is_empty());
    let coin = f.heroes()[id as usize].coin;
    let ev = take(&mut f);
    assert_eq!(ev, vec![(id, 0, TALE_TOOK, OUT_CHEST)]);
    assert_eq!(tale_paid(&f), vec![id]);
    assert!(f.heroes()[id as usize].coin > coin);
    assert_eq!(f.tales().count(), 0, "told, it is gone");
}

#[test]
fn walking_away_is_the_second_choice_and_its_twist_can_curse_her_coin() {
    let (mut f, id, at) = met(0, 0);
    f.hero_mut(id).coin = 1_000;
    f.hero_mut(id).x = at.0 + px(TALE_LEAVE_PX + 20);
    step(&mut f, &[]);
    assert_eq!(tale_events(&f), vec![(id, 0, TALE_LEFT, OUT_CURSE)]);
    assert_eq!(f.heroes()[id as usize].coin, 750);
    assert!(tale_paid(&f).is_empty());
}

#[test]
fn the_lantern_leads_to_a_second_place_and_what_is_found_there_is_paid() {
    let (mut f, id, at) = met(2, 1 | 1 << 8);
    let ev = take(&mut f);
    assert_eq!(ev[0], (id, 2, TALE_TOOK, OUT_LEAD));
    assert_eq!(ev[1], (id, 2, TALE_FOUND, OUT_LEAD));
    let t = f.tales().next().unwrap();
    assert_eq!(t.state, TALE_LEADS);
    let d = dist(t.x, t.y, at.0, at.1) / SUB as i64;
    assert!(d == 0 || (TALE_LEAD_MIN_PX as i64 - 2..=TALE_LEAD_MAX_PX as i64 + 2).contains(&d), "{d} px on");
    f.hero_mut(id).x = t.x;
    f.hero_mut(id).y = t.y;
    step(&mut f, &[]);
    assert_eq!(tale_events(&f), vec![(id, 2, TALE_REACHED, OUT_CHEST)]);
    assert_eq!(tale_paid(&f), vec![id]);
}

#[test]
fn defending_the_merchant_looses_a_pack_and_standing_through_it_pays() {
    let (mut f, id, _) = met(3, 1);
    let before = f.monsters().hp.iter().filter(|&&h| h > 0).count();
    let ev = take(&mut f);
    assert_eq!(ev, vec![(id, 3, TALE_TOOK, OUT_TRIAL)]);
    let after = f.monsters().hp.iter().filter(|&&h| h > 0).count();
    assert!(after > before, "a pack: {before} -> {after}");
    let mut stood = Vec::new();
    for _ in 0..TALE_TRIAL + 2 {
        guard(&mut f, id);
        f.step::<u16>(&[]);
        stood.extend(tale_events(&f));
        if !tale_paid(&f).is_empty() {
            assert_eq!(tale_paid(&f), vec![id]);
        }
    }
    assert_eq!(stood, vec![(id, 3, TALE_STOOD, OUT_CHEST)]);
}

#[test]
fn blood_halves_her_health_and_pays_and_a_tale_leaves_with_its_hero() {
    let (mut f, id, _) = met(7, 1);
    f.hero_mut(id).fx[FX_AEGIS as usize] = 0;
    let full = f.heroes()[id as usize].max_health;
    f.hero_mut(id).health = full;
    let ev = take(&mut f);
    assert_eq!(ev, vec![(id, 7, TALE_TOOK, OUT_BLOOD)]);
    assert!(f.heroes()[id as usize].health <= full / 2 + full / 50, "half her health is taken");
    assert_eq!(tale_paid(&f), vec![id]);
    // A tale whose hero leaves the field goes with her.
    let (mut g, gid, _) = met(5, 1);
    g.hero_mut(gid).present = false;
    step(&mut g, &[]);
    assert_eq!(g.tales().count(), 0);
}
