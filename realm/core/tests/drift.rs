//! Pacing (plan item 1e): births go round the heroes who are playing. A hero idle a minute draws no births while
//! another is active; the field's total does not change.
mod common;
use common::*;

/// Two guarded heroes far apart on open ground; the second walks to and fro. Returns the births within 900 px
/// of the first in the minute after her first idle minute, and all births then.
fn run(first_idle: bool) -> (usize, usize) {
    let mut f = Field::open(0, 9, Config { monsters: 3_000, threads: 2 });
    // Two cursed chests' places: open ground, far apart.
    let (pa, pb) = (f.terrain().chests[0], f.terrain().chests[2]);
    let a = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 10), pa.0, pa.1);
    let b = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 10), pb.0, pb.1);
    let mut inputs = [0u16; 2];
    let (mut near, mut all) = (0, 0);
    let r = (900 * SUB) as i64;
    for tick in 0..secs(130) {
        let dir = if (tick / 10) % 2 == 0 { 3 } else { 7 };
        inputs[b as usize] = dir;
        inputs[a as usize] = if first_idle { 0 } else { dir };
        guard(&mut f, a);
        guard(&mut f, b);
        f.step(&inputs);
        if tick >= secs(65) {
            let (ax, ay) = (f.heroes()[a as usize].x, f.heroes()[a as usize].y);
            let m = f.monsters();
            all += f.born().len();
            near += f.born().iter().filter(|&&s| dist(m.x[s as usize], m.y[s as usize], ax, ay).pow(2) <= r * r).count();
        }
    }
    assert!(f.heroes()[a as usize].alive() && f.heroes()[b as usize].alive());
    (near, all)
}

#[test]
fn an_idle_hero_draws_no_births_while_another_plays_and_the_total_holds() {
    let (busy_near, busy_all) = run(false);
    let (idle_near, idle_all) = run(true);
    println!("DRIFT births by the first hero in a minute: {busy_near} of {busy_all} when she moves, {idle_near} of {idle_all} when she stands");
    assert!(busy_near > 20, "the control draws births: {busy_near}");
    assert_eq!(idle_near, 0, "none round her while the other plays");
    assert!(idle_all * 10 >= busy_all * 7, "the births go on round the other: {idle_all} vs {busy_all}");
}
