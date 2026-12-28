//! THE BESET LANTERN's feel, measured (not a gate: `cargo test --release -p realm-core --test lantern_feel -- --ignored
//! --nocapture`). Class bots of a field's own level band, 1 to 4 of them, start a short walk from a posted lantern on
//! open ground of their level in a living field (births on), walk to it, light it and hold it. Per party: held or lost
//! out of the seeds, the flame's lowest health (percent), the heroes' downs, and the most monsters within 300 px.
mod common;
use common::*;
use realm_core::bots::{Bot, Plan};

const PARTY: [u8; 4] = [KNIGHT, PRIEST, MAGE, ARCHER];

/// Open ground of level `level` in `field` (not quiet, not a wall, two cells clear): a point found by walking rings.
fn ground_of(f: &Field, level: u8, salt: i32) -> Option<(i32, i32)> {
    let t = f.terrain();
    for d in (400..7_400).step_by(40) {
        for k in 0..36 {
            let (dx, dy) = at_angle_px((k * 10 + salt * 37) % 360, d);
            let (x, y) = (FIELD / 2 + dx * SUB, FIELD / 2 + dy * SUB);
            if x < px(400) || y < px(400) || x > FIELD - px(400) || y > FIELD - px(400) || level_at(f.field_id(), x, y) != level {
                continue;
            }
            let clear = (-3..=3).all(|oy| (-3..=3).all(|ox| !t.blocked(x + ox * px(16), y + oy * px(16)) && !t.quiet(x + ox * px(16), y + oy * px(16))));
            if clear {
                return Some((x, y));
            }
        }
    }
    None
}

/// Whole-number angle step (degrees to a px offset), as the core's own `at_angle`.
fn at_angle_px(deg: i32, len: i32) -> (i32, i32) {
    let r = (deg as f64).to_radians();
    ((r.cos() * len as f64) as i32, (r.sin() * len as f64) as i32)
}

struct Run {
    held: bool,
    low_pct: u32,
    downs: u32,
    peak: u32,
    moth_slain: bool,
}

fn one(field: u8, ground: u8, level: u8, n: usize, seed: u64) -> Option<Run> {
    let mut f = Field::open(field, seed, Config { monsters: 3_000, threads: 2 });
    let Some(at) = ground_of(&f, ground, seed as i32) else {
        println!("NOGROUND field={field} seed={seed}");
        return None;
    };
    let mut bots = Vec::new();
    for (i, &c) in PARTY.iter().take(n).enumerate() {
        let id = add(&mut f, &Sheet::bench(c, HUMAN, level), at.0 - px(220) + px(i as i32 * 24), at.1);
        let ring = (isqrt_px(at) / SUB as i64) as i32;
        bots.push(Bot::new(id, seed * 10 + i as u64, Plan { bank_coin: u32::MAX, ..Plan::party(ring) }));
    }
    // The horde fills in round them first (a few seconds), then the pilgrims set it down.
    let mut inputs = vec![0u16; n];
    for _ in 0..secs(5) {
        for (i, b) in bots.iter_mut().enumerate() {
            inputs[i] = b.act(&f);
        }
        f.step(&inputs);
    }
    if std::env::var("FEEL_DEBUG").is_ok() {
        let d: Vec<(i64, bool, bool)> = f.heroes().iter().map(|h| ((dist2(h.x, h.y, at.0, at.1) as f64).sqrt() as i64 / SUB as i64, h.alive(), h.present)).collect();
        println!("WARM seed={seed} {d:?}");
    }
    f.post_lantern(at.0, at.1);
    let (mut low, mut downs, mut peak, mut moth_slain) = (100u32, 0u32, 0u32, false);
    let mut was_down = vec![false; n];
    for _ in 0..LANTERN_POST + LANTERN_SECS + secs(2) {
        for (i, b) in bots.iter_mut().enumerate() {
            inputs[i] = b.act(&f);
        }
        f.step(&inputs);
        for (i, w) in was_down.iter_mut().enumerate() {
            let down = !f.heroes()[i].alive();
            downs += (down && !*w) as u32;
            *w = down;
        }
        let l = f.lantern();
        if l.state == LANTERN_RUNNING && l.max_hp > 0 {
            low = low.min(l.hp * 100 / l.max_hp);
            let m = f.monsters();
            let r = px(300) as i64;
            let near = (0..m.hp.len()).filter(|&s| m.hp[s] > 0 && dist2(m.x[s], m.y[s], l.x, l.y) <= r * r).count() as u32;
            peak = peak.max(near);
        }
        for e in f.events() {
            if let Event::Lantern { state, .. } = *e {
                if state == LANTERN_MOTH_FLED {
                    moth_slain = true;
                }
                if state == LANTERN_HELD || state == LANTERN_LOST {
                    return Some(Run { held: state == LANTERN_HELD, low_pct: if state == LANTERN_LOST { 0 } else { low }, downs, peak, moth_slain });
                }
            }
        }
    }
    let l = f.lantern();
    let d: Vec<i64> = f.heroes().iter().map(|h| (dist2(h.x, h.y, l.x, l.y) as f64).sqrt() as i64 / SUB as i64).collect();
    println!("UNRESOLVED field={field} seed={seed} n={n} state={} hero_px={d:?}", l.state);
    None
}

fn isqrt_px(at: (i32, i32)) -> i64 {
    let (dx, dy) = ((at.0 - FIELD / 2) as f64, (at.1 - FIELD / 2) as f64);
    (dx * dx + dy * dy).sqrt() as i64
}

fn dist2(ax: i32, ay: i32, bx: i32, by: i32) -> i64 {
    let (dx, dy) = ((ax - bx) as i64, (ay - by) as i64);
    dx * dx + dy * dy
}

#[test]
#[ignore]
fn lantern_feel() {
    let seeds: u64 = std::env::var("FEEL_SEEDS").ok().and_then(|s| s.parse().ok()).unwrap_or(4);
    // (field, the ground's level, the heroes' level)
    let cases: Vec<(u8, u8, u8)> = match std::env::var("FEEL_CASES") {
        Ok(s) => s.split(',').map(|c| c.split(':').map(|v| v.parse().unwrap()).collect::<Vec<u8>>()).map(|v| (v[0], v[1], v[2])).collect(),
        Err(_) => vec![(0, 4, 5), (1, 13, 14), (2, 24, 25)],
    };
    let sizes: Vec<usize> = std::env::var("FEEL_SIZES").ok().map(|s| s.split(',').map(|v| v.parse().unwrap()).collect()).unwrap_or(vec![1, 2, 4]);
    for &(field, ground, level) in &cases {
        for &n in &sizes {
            let runs: Vec<Run> = (1..=seeds).filter_map(|s| one(field, ground, level, n, s)).collect();
            let held = runs.iter().filter(|r| r.held).count();
            let lows: Vec<u32> = runs.iter().map(|r| r.low_pct).collect();
            let downs: Vec<u32> = runs.iter().map(|r| r.downs).collect();
            let peaks: Vec<u32> = runs.iter().map(|r| r.peak).collect();
            let moths = runs.iter().filter(|r| r.moth_slain).count();
            println!("FEEL field={field} ground={ground} level={level} heroes={n} held={held}/{} low%={lows:?} downs={downs:?} peak={peaks:?} moth_slain={moths}", runs.len());
        }
    }
}
