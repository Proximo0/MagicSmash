//! The vale (rules 6, the vale): the first field's ground round its gate is sheltered, its horde slow and plain, and
//! four teaching stones stand on the way from the entrance's shrine to the first glade.
mod common;
use common::*;

const SEEDS: u64 = 10;

#[test]
fn the_first_field_has_a_sheltered_vale_with_four_teaching_stones_and_no_other_field_does() {
    for field in 0..6u8 {
        for seed in 1..=SEEDS {
            let f = Field::open(field, seed, Config { monsters: 64, threads: 1 });
            let t = f.terrain();
            let why = format!("field {field} seed {seed}");
            check_terrain(t).unwrap_or_else(|e| panic!("{why}: {e}"));
            let stones = t.vale_stones();
            if field != VALE_FIELD {
                assert!(stones.is_empty() && !t.in_vale(t.gate.0, t.gate.1), "{why}: a vale");
                continue;
            }
            assert_eq!(stones.len(), VALE_STONES, "{why}");
            let lessons: Vec<u8> = stones.iter().map(|s| s.2).collect();
            assert_eq!(lessons, vec![LESSON_MOVE, LESSON_FIGHT, LESSON_GRAVE, LESSON_GATHER], "{why}");
            for &(x, y, l) in &stones {
                assert_eq!(t.at(x, y) & WALL, 0, "{why}: stone {l} on a wall or water");
                assert!(t.in_vale(x, y), "{why}: stone {l} outside the vale");
            }
            // They lead away from the gate: each further than the one before (the last stands in the first glade).
            let far: Vec<i64> = stones.iter().map(|s| dist(s.0, s.1, t.gate.0, t.gate.1)).collect();
            assert!(far.windows(2).all(|w| w[0] < w[1]), "{why}: {far:?}");
            let g = t.glades[0];
            assert!(dist(stones[3].0, stones[3].1, g.x, g.y) <= (g.r as i64 + 2) << CELL_SHIFT, "{why}: the gathering stone");
            // Its open ground is sheltered, with no mire and no dark; beyond it the field is as it was.
            let cell = 1 << CELL_SHIFT;
            for y in 0..CELLS_W as i32 {
                for x in 0..CELLS_W as i32 {
                    let c = t.map[(y * CELLS_W as i32 + x) as usize];
                    let (sx, sy) = ((x * cell) + cell / 2, (y * cell) + cell / 2);
                    if t.in_vale(sx, sy) && c & WALL == 0 {
                        assert_eq!(c & (TAME | MIRE | DARK), TAME, "{why}: cell {x},{y}");
                    }
                }
            }
        }
    }
}

/// Somewhere `px` px from `at` a monster may stand.
fn beside(f: &Field, at: (i32, i32), far: i32) -> (i32, i32) {
    for a in 0..16 {
        let ang = a as f64 * std::f64::consts::TAU / 16.0;
        let p = (at.0 + (ang.cos() * (far * SUB) as f64) as i32, at.1 + (ang.sin() * (far * SUB) as f64) as i32);
        if !f.terrain().blocked(p.0, p.1) {
            return p;
        }
    }
    panic!("no room beside {at:?}");
}

#[test]
fn the_vales_horde_walks_slowly_and_is_born_plain() {
    let mut f = quiet(VALE_FIELD);
    let t = f.terrain().clone();
    let stone = t.vale_stones()[LESSON_FIGHT as usize];
    let here = (stone.0, stone.1);
    let there = spot(&f, 12);
    assert!(t.in_vale(here.0, here.1) && !t.in_vale(there.0, there.1));
    let a = add(&mut f, &bare(0, 1), here.0, here.1);
    let b = add(&mut f, &bare(0, 1), there.0, there.1);
    guard(&mut f, a);
    guard(&mut f, b);
    warm(&mut f);
    let k = FIELDS[VALE_FIELD as usize].first_kind;
    let (p, q) = (beside(&f, here, 160), beside(&f, there, 160));
    // An elite asked for in the vale is born plain; beyond it, an elite.
    let e_in = f.place_monster(k, 1, ELITE | CHAMPION, p.0, p.1).unwrap() as usize;
    let e_out = f.place_monster(k, 1, ELITE, q.0, q.1).unwrap() as usize;
    assert_eq!((f.monsters().flags[e_in] & (ELITE | CHAMPION), f.monsters().flags[e_out] & ELITE), (0, ELITE));
    let m_in = f.place_monster(k, 1, 0, p.0, p.1).unwrap() as usize;
    let m_out = f.place_monster(k, 1, 0, q.0, q.1).unwrap() as usize;
    idle(&mut f, 10);
    let m = f.monsters();
    let gone_in = dist(m.x[m_in], m.y[m_in], p.0, p.1);
    let gone_out = dist(m.x[m_out], m.y[m_out], q.0, q.1);
    assert!(gone_out > 0 && gone_in > 0, "{gone_in} {gone_out}");
    // The vale's walks at VALE_SPEED_PCT of the pace (give or take a step's rounding and the crowd).
    let pct = gone_in * 100 / gone_out;
    assert!(pct <= VALE_SPEED_PCT + 10 && pct >= VALE_SPEED_PCT - 25, "the vale's monster walked {pct}% as far");
}
