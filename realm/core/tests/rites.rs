//! Rites (rules 6, public events): posted a short walk from a hero after `RITE_FIRST`, begun by a hero stepping in, kills
//! inside the circle fill it, a win pays everyone up near it, time running out fails it, nobody coming fades it.
mod common;
use common::*;

fn rite_events(f: &Field) -> Vec<(u8, u32, u32)> {
    f.events().iter().filter_map(|e| if let Event::Rite { state, kills, goal } = *e { Some((state, kills, goal)) } else { None }).collect()
}

fn rite_paid(f: &Field) -> Vec<u16> {
    f.events()
        .iter()
        .filter_map(|e| if let Event::Reward { kind, first, count, .. } = *e { (kind == R_RITE).then(|| f.rewarded(first, count).iter().map(|r| r.0).collect::<Vec<_>>()) } else { None })
        .flatten()
        .collect()
}

/// A field with births off, a rite posted on open ground and a guarded level-40 knight at its middle.
fn posted() -> (Field, (i32, i32), u16) {
    let mut f = quiet(1);
    let at = spot(&f, 12);
    f.post_rite(at.0, at.1);
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 40), at.0, at.1);
    guard(&mut f, id);
    (f, at, id)
}

#[test]
fn a_field_posts_its_rite_in_a_heroes_ring_and_it_fades_when_nobody_comes() {
    let mut f = Field::open(1, 5, Config { monsters: 1_500, threads: 2 });
    let gate = f.terrain().gate;
    add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), gate.0, gate.1 - px(40));
    idle(&mut f, RITE_FIRST - 2);
    assert_eq!(f.rite().state, RITE_WAIT);
    let mut seen = Vec::new();
    for _ in 0..secs(2) {
        f.step::<u16>(&[]);
        seen.extend(rite_events(&f));
        if f.rite().state == RITE_POSTED {
            break;
        }
    }
    let r = f.rite();
    assert_eq!(r.state, RITE_POSTED, "posted after the first wait (a tick or two more if no spot was found)");
    assert_eq!(seen, vec![(RITE_POST_EV, 0, 0)]);
    let d = dist(r.x, r.y, gate.0, gate.1 - px(40)) / SUB as i64;
    assert!((RITE_SPOT_MIN_PX as i64..=RITE_SPOT_MAX_PX as i64 + 1).contains(&d), "a short walk from her: {d} px");
    assert!(!f.terrain().quiet(r.x, r.y) && !f.terrain().wall(r.x, r.y));
    println!("RITE posted {} px from the gate", dist(r.x, r.y, gate.0, gate.1) / SUB as i64);
    let back = Field::from_bytes(&f.to_bytes(), 1).expect("state reads back");
    assert_eq!(back.rite(), r);
    assert_eq!(back.hash(), f.hash());
    // She never walks over: it fades and the field waits again.
    let mut faded = false;
    for _ in 0..RITE_POST + 2 {
        f.step::<u16>(&[]);
        faded |= rite_events(&f).iter().any(|e| e.0 == RITE_FADED);
    }
    assert!(faded);
    assert_eq!(f.rite().state, RITE_WAIT);
}

#[test]
fn kills_inside_the_circle_win_the_rite_and_pay_everyone_near_it() {
    let (mut f, at, id) = posted();
    let far = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 40), at.0 + px(RITE_NEAR_PX + 200), at.1);
    guard(&mut f, far);
    idle(&mut f, 1);
    let r = f.rite();
    assert_eq!((r.state, r.goal), (RITE_RUNNING, RITE_GOAL), "begun by one hero: the base goal");
    let mut paid = Vec::new();
    let mut won = None;
    let kind = FIELDS[1].first_kind;
    for t in 0..RITE_SECS {
        if t % 2 == 0 && f.rite().state == RITE_RUNNING {
            for k in 0..3 {
                let s = mon(&mut f, kind, 1, at.0 + px(30 + 10 * k), at.1 + px(20));
                f.monsters_mut().hp[s as usize] = 1;
            }
        }
        f.step::<u16>(&[]);
        paid.extend(rite_paid(&f));
        if let Some(e) = rite_events(&f).into_iter().find(|e| e.0 == RITE_WON) {
            won = Some(e);
            break;
        }
    }
    let won = won.expect("won in time");
    assert_eq!((won.1, won.2), (RITE_GOAL, RITE_GOAL));
    assert_eq!(paid, vec![id], "the hero near it, not the one far off");
    assert_eq!(f.rite().state, RITE_WAIT);
    assert_eq!(f.rite().left, RITE_EVERY);
}

#[test]
fn a_rite_with_no_kills_fails_when_time_runs_out_and_pays_nobody() {
    let (mut f, at, _) = posted();
    // A kill outside the circle (by a hero out there) does not count.
    let out = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 40), at.0 + px(RITE_PX + 500), at.1);
    guard(&mut f, out);
    let s = mon(&mut f, FIELDS[1].first_kind, 1, at.0 + px(RITE_PX + 530), at.1);
    f.monsters_mut().hp[s as usize] = 1;
    let mut events = Vec::new();
    let mut paid = Vec::new();
    for _ in 0..RITE_SECS + 3 {
        f.step::<u16>(&[]);
        events.extend(rite_events(&f));
        paid.extend(rite_paid(&f));
    }
    assert_eq!(events.first().map(|e| e.0), Some(RITE_BEGAN));
    assert_eq!(events.last().copied(), Some((RITE_FAILED, 0, RITE_GOAL)));
    assert!(paid.is_empty());
}

#[test]
fn more_heroes_inside_ask_more_kills() {
    let (mut f, at, _) = posted();
    for k in 1..4 {
        add(&mut f, &Sheet::bench(PRIEST, HUMAN, 20), at.0 + px(40 * k), at.1);
    }
    idle(&mut f, 1);
    assert_eq!(f.rite().goal, RITE_GOAL + 3 * RITE_GOAL_PER_HERO);
}

#[test]
fn a_running_rite_draws_a_surge_round_its_circle() {
    let mut f = Field::open(1, 5, Config { monsters: 3_000, threads: 2 });
    let at = spot(&f, 12);
    f.post_rite(at.0, at.1);
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 40), at.0, at.1);
    guard(&mut f, id);
    let (mut round, mut all) = (0, 0);
    for _ in 0..secs(20) {
        f.step::<u16>(&[]);
        if f.rite().state != RITE_RUNNING {
            break;
        }
        for &s in f.born() {
            all += 1;
            let d = dist(f.monsters().x[s as usize], f.monsters().y[s as usize], at.0, at.1) / SUB as i64;
            round += (RITE_BIRTH_MIN_PX as i64 - 2..=RITE_BIRTH_MAX_PX as i64 + 2).contains(&d) as u32;
        }
    }
    println!("RITE surge: {round} of {all} births round the circle");
    assert!(all > 200 && round * 3 > all, "{round} of {all}");
}
