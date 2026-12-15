//! Neutral ground for both sides (rules 6, quiet zones; core ward.rs): every kind of safe ground (the entrance, the
//! intermissions and their shrines, the waystones' wards, the glades, and a story ward while a tale is read) has a
//! neutral ring past its edge; nobody on neutral ground strikes or is struck, hero or monster; bolts stop at the ring;
//! a monster with nobody to chase walks out of a ring instead of waiting in it.
mod common;
use common::*;

const CELL: i32 = 1 << CELL_SHIFT;

/// A spot on the ring of zone `z` (one cell inside its outer edge, east of the centre) and one past it.
fn ring_and_past(z: &QuietZone) -> ((i32, i32), (i32, i32)) {
    ((z.x + (z.r + NEUTRAL_RING - 1) * CELL, z.y), (z.x + (z.r + NEUTRAL_RING + 2) * CELL, z.y))
}

/// A monster held still and unhurtable at (x, y) for the next step.
fn hold(f: &mut Field, k: u32, x: i32, y: i32, stun: bool) {
    let m = f.monsters_mut();
    m.hp[k as usize] = 1_000_000;
    m.stun[k as usize] = if stun { 250 } else { 0 };
    m.x[k as usize] = x;
    m.y[k as usize] = y;
}

#[test]
fn every_kind_of_safe_ground_has_its_neutral_ring() {
    for field in 0..FIELDS.len() as u8 {
        let f = quiet(field);
        let t = f.terrain();
        assert!(t.quiet.iter().any(|z| z.shrine == 0), "field {field}: the entrance by the gate");
        assert!(t.quiet.iter().filter(|z| z.shrine != NO_SHRINE).count() >= 4, "field {field}: the intermissions' shrines");
        assert!(t.quiet.iter().filter(|z| z.shrine == NO_SHRINE).count() >= 7, "field {field}: the waystones' wards");
        for g in &t.glades {
            assert!(t.quiet.iter().any(|z| (z.x, z.y, z.r) == (g.x, g.y, g.r)), "field {field}: a glade is a quiet zone, so it has a ring");
        }
        for z in &t.quiet {
            for (ox, oy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let d = (z.r + NEUTRAL_RING) * CELL - CELL / 2;
                let (x, y) = (z.x + ox * d, z.y + oy * d);
                if !(0..FIELD).contains(&x) || !(0..FIELD).contains(&y) {
                    continue;
                }
                assert!(t.neutral(x, y) && f.neutral_at(x, y), "field {field}: the ring of the zone at {:?}", (z.x, z.y));
            }
        }
    }
}

#[test]
fn a_monster_in_the_ring_strikes_nothing_and_takes_no_blow() {
    let mut f = quiet(0);
    let z = f.terrain().quiet[2];
    let (ring, past) = ring_and_past(&z);
    assert!(!f.terrain().quiet(ring.0, ring.1) && f.neutral_at(ring.0, ring.1) && !f.neutral_at(past.0, past.1));
    // She stands past the ring, the monster in it beside her: neither strikes the other.
    let id = add(&mut f, &bare(KNIGHT, 10), past.0, past.1);
    let k = mon(&mut f, kind("scarecrow"), 30, ring.0, ring.1);
    warm(&mut f);
    let hp0 = f.heroes()[id as usize].health;
    let mut dealt = 0;
    for _ in 0..TICK_HZ * 2 {
        hold(&mut f, k, ring.0 + px(4), ring.1, false);
        f.hero_mut(id).x = ring.0 + px(16);
        f.hero_mut(id).y = ring.1;
        f.hero_mut(id).charge = 1_000_000;
        f.step::<u16>(&[]);
        dealt += 1_000_000 - f.monsters().hp[k as usize];
    }
    // She stands in the ring too at +16 px: check where she is, then that nothing passed either way.
    assert!(f.neutral_at(ring.0 + px(16), ring.1));
    assert_eq!(dealt, 0, "no blow reaches a monster on neutral ground");
    assert!(f.heroes()[id as usize].health >= hp0, "no blow from a monster on neutral ground");
    // Past the ring both sides fight: the same monster beside her there hurts her and is hurt.
    let (fx, fy) = (past.0 + 4 * CELL, past.1);
    let mut dealt = 0;
    for _ in 0..TICK_HZ * 2 {
        hold(&mut f, k, fx + px(12), fy, false);
        f.hero_mut(id).x = fx;
        f.hero_mut(id).y = fy;
        f.hero_mut(id).charge = 1_000_000;
        f.step::<u16>(&[]);
        dealt += 1_000_000 - f.monsters().hp[k as usize];
    }
    assert!(dealt > 0, "past the ring her blows land");
    assert!(f.heroes()[id as usize].health < f.heroes()[id as usize].max_health, "past the ring its blows land");
}

#[test]
fn a_monster_with_nobody_to_chase_walks_out_of_the_ring_and_does_not_camp_it() {
    let mut f = quiet(0);
    let z = f.terrain().quiet[2];
    // She shelters in the zone; monsters left round her in the ring walk out of it and stay out.
    let id = add(&mut f, &bare(KNIGHT, 10), z.x, z.y);
    let mut ids = Vec::new();
    // Eight spots one cell into the ring round her zone (the diagonals at seven tenths of the way out on each axis).
    let d = (z.r + 1) * CELL;
    for (dx, dy) in [(10, 0), (-10, 0), (0, 10), (0, -10), (7, 7), (-7, 7), (7, -7), (-7, -7)] {
        let (x, y) = (z.x + dx * d / 10, z.y + dy * d / 10);
        if f.neutral_at(x, y) && !f.terrain().blocked(x, y) {
            ids.push(mon(&mut f, kind("scarecrow"), 1, x, y));
        }
    }
    assert!(ids.len() >= 4, "monsters placed in the ring");
    let hp0 = f.heroes()[id as usize].health;
    let mut out_at = 0;
    for t in 1..=400u32 {
        f.hero_mut(id).x = z.x;
        f.hero_mut(id).y = z.y;
        step(&mut f, &[0]);
        let m = f.monsters();
        let out = ids.iter().all(|&i| m.hp[i as usize] == 0 || !f.neutral_at(m.x[i as usize], m.y[i as usize]));
        if out && out_at == 0 {
            out_at = t;
        }
        if out_at > 0 {
            assert!(out, "tick {t}: a monster walked back into the ring");
        }
    }
    assert!(out_at > 0 && out_at < 300, "out of the ring by tick {out_at}");
    assert_eq!(f.heroes()[id as usize].health, hp0);
    // And a hero standing in the ring is not chased: none of them comes back for her.
    let (ring, _) = ring_and_past(&z);
    f.hero_mut(id).x = ring.0;
    f.hero_mut(id).y = ring.1;
    for _ in 0..200 {
        step(&mut f, &[0]);
    }
    let m = f.monsters();
    assert!(ids.iter().all(|&i| m.hp[i as usize] == 0 || !f.neutral_at(m.x[i as usize], m.y[i as usize])), "nobody camps her in the ring");
    assert_eq!(f.heroes()[id as usize].health, hp0, "nothing struck her in the ring");
}

#[test]
fn a_bolt_stops_where_it_meets_the_ring() {
    let mut f = quiet(0);
    let z = f.terrain().quiet[2];
    let (ring, past) = ring_and_past(&z);
    // A spitter throws at her past the ring; as the bolt flies she steps back into the ring: it stops at the edge.
    let id = add(&mut f, &bare(KNIGHT, 10), past.0, past.1);
    let sx = past.0 + 4 * CELL;
    let k = mon(&mut f, kind("penitent"), 30, sx, past.1);
    warm(&mut f);
    let mut thrown = false;
    for _ in 0..TICK_HZ * 4 {
        hold(&mut f, k, sx, past.1, false);
        f.hero_mut(id).y = past.1;
        f.hero_mut(id).x = if f.shots().is_empty() && !thrown { past.0 } else { ring.0 };
        thrown |= !f.shots().is_empty();
        if thrown {
            f.hero_mut(id).fx[FX_AEGIS as usize] = 0;
        }
        let hp = f.heroes()[id as usize].health;
        f.step::<u16>(&[]);
        if thrown {
            assert!(f.heroes()[id as usize].health >= hp, "a bolt reached her in the ring");
            for s in f.shots() {
                assert!(!f.neutral_at(s.x, s.y) || s.px != 0, "a bolt flies on neutral ground");
            }
        }
    }
    assert!(thrown, "the spitter threw");
}

/// A guarded hero far out in a field with tale `kind` posted on her and met at once (roll 1: the plain end).
fn met_tale(kind: u8) -> (Field, u16, (i32, i32)) {
    let mut f = quiet(1);
    let at = spot(&f, 12);
    let id = add(&mut f, &bare(KNIGHT, 10), at.0, at.1);
    assert!(f.post_tale(id, kind, at.0, at.1, 1));
    step(&mut f, &[0]);
    assert_eq!(f.tales().next().map(|t| t.state), Some(TALE_MET));
    (f, id, at)
}

#[test]
fn while_she_reads_a_tale_a_story_ward_keeps_the_horde_off_and_ends_with_her_choice() {
    let (mut f, id, at) = met_tale(0);
    assert_eq!(f.wards().collect::<Vec<_>>(), vec![at]);
    assert!(f.safe_at(at.0, at.1) && f.warded(at.0, at.1));
    let edge = (TALE_WARD_PX + NEUTRAL_RING * 32) * SUB;
    assert!(f.neutral_at(at.0 + edge - px(4), at.1) && !f.neutral_at(at.0 + edge + px(4), at.1), "the ward's ring");
    // A crowd round her (on her, in the ward and its ring, and just past): pushed out, held at the edge, no blow.
    let mut ids = Vec::new();
    for (k, (dx, dy)) in [(1, 0), (0, 1), (-1, 0), (0, -1), (2, 1), (-1, 2), (-2, -1), (1, -2)].into_iter().enumerate() {
        for d in [20, 90, 160, 280] {
            let (x, y) = (at.0 + px(dx * d) * 10 / 22 + px(k as i32), at.1 + px(dy * d) * 10 / 22);
            if !f.terrain().blocked(x, y) {
                ids.push(mon(&mut f, kind("scarecrow"), 20, x, y));
            }
        }
    }
    let hp0 = f.heroes()[id as usize].health;
    for t in 0..TICK_HZ * 6 {
        step(&mut f, &[0]);
        if t > TICK_HZ * 2 {
            let m = f.monsters();
            for &i in &ids {
                assert!(m.hp[i as usize] == 0 || !f.warded(m.x[i as usize], m.y[i as usize]), "a monster stays in the ward");
            }
        }
    }
    assert_eq!(f.heroes()[id as usize].health, hp0, "nothing struck her while she read");
    // Her choice ends it at once: the ward and its ring are gone.
    step(&mut f, &[IN_INTERACT]);
    assert!(f.tales().all(|t| t.state != TALE_MET));
    assert_eq!(f.wards().count(), 0);
    assert!(!f.neutral_at(at.0, at.1) && !f.safe_at(at.0, at.1));
}

#[test]
fn walking_away_from_a_tale_ends_its_ward_too() {
    let (mut f, id, at) = met_tale(1);
    // She walks east, past `TALE_LEAVE_PX`: the second choice, and the ward goes with the tale.
    for _ in 0..TICK_HZ * 12 {
        if f.wards().count() == 0 {
            break;
        }
        step(&mut f, &[1]);
    }
    let h = &f.heroes()[id as usize];
    assert!(dist(h.x, h.y, at.0, at.1) > px(TALE_LEAVE_PX) as i64, "she walked away");
    assert_eq!(f.wards().count(), 0, "the tale ended and its ward with it");
    assert!(!f.neutral_at(at.0, at.1));
}
