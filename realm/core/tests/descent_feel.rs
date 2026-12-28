//! THE DESCENT's feel, measured (not a gate: `cargo test --release -p realm-core --test descent_feel -- --ignored
//! --nocapture`). Class bots of one level, 1 to 4 of them, go down together and fight each floor round the heart until
//! the run is won or lost (they take no blessings and never climb out, so this is the hard case). Per party: floors
//! cleared in each seed, the heroes' downs, and the most monsters alive at once.
mod common;
use common::*;
use realm_core::bots::{Bot, Plan};

const PARTY: [u8; 4] = [KNIGHT, PRIEST, MAGE, ARCHER];

struct Run {
    cleared: u8,
    downs: u32,
    peak: u32,
    won: bool,
}

fn one(level: u8, n: usize, seed: u64) -> Run {
    let mut f = Field::open_vault(VAULT_DESCENT, 0, seed, Config { monsters: 3_000, threads: 2 });
    let (hx, hy) = f.terrain().heart;
    let mut bots = Vec::new();
    for (i, &c) in PARTY.iter().take(n).enumerate() {
        let id = add(&mut f, &Sheet::bench(c, HUMAN, level), hx + px(i as i32 * 24), hy + px(40));
        bots.push(Bot::new(id, seed * 10 + i as u64, Plan { bank_coin: u32::MAX, ..Plan::party(300) }));
    }
    let mut inputs = vec![0u16; n];
    let (mut downs, mut peak) = (0u32, 0u32);
    let mut was_down = vec![false; n];
    let most = (DESCENT_FIGHT_TICKS + DESCENT_WARDEN_TICKS + DESCENT_WITHER_TICKS + DESCENT_REST_TICKS + secs(10)) * DESCENT_FLOORS as u32;
    for _ in 0..most {
        for (i, b) in bots.iter_mut().enumerate() {
            inputs[i] = b.act(&f);
        }
        f.step(&inputs);
        for (i, w) in was_down.iter_mut().enumerate() {
            let down = !f.heroes()[i].alive();
            if down && !*w && std::env::var("FEEL_DEBUG").is_ok() {
                let d = f.descent();
                let boss = f.boss().map(|b| (b.which, f.monsters().hp[b.slot as usize], b.max_hp));
                let alive = f.monsters().hp.iter().filter(|&&hp| hp > 0).count();
                println!("DOWN level={level} n={n} seed={seed} hero={i} t={}s floor={} phase={} boss={boss:?} alive={alive}", f.tick() / 20, d.floor, d.phase);
            }
            downs += (down && !*w) as u32;
            *w = down;
        }
        let m = f.monsters();
        peak = peak.max((0..m.hp.len()).filter(|&s| m.hp[s] > 0).count() as u32);
        if let Some(v) = f.vault() {
            if v.state == RUN_WON || v.state == RUN_LOST {
                return Run { cleared: f.descent().cleared, downs, peak, won: v.state == RUN_WON };
            }
        }
    }
    let d = f.descent();
    let boss = f.boss().map(|b| (b.which, f.monsters().hp[b.slot as usize], b.max_hp));
    let alive = f.monsters().hp.iter().filter(|&&hp| hp > 0).count();
    println!("UNRESOLVED level={level} n={n} seed={seed} floor={} phase={} left={} boss={boss:?} alive={alive}", d.floor, d.phase, d.left);
    Run { cleared: d.cleared, downs, peak, won: false }
}

#[test]
#[ignore]
fn descent_feel() {
    let seeds: u64 = std::env::var("FEEL_SEEDS").ok().and_then(|s| s.parse().ok()).unwrap_or(3);
    let levels: Vec<u8> = std::env::var("FEEL_LEVELS").ok().map(|s| s.split(',').map(|v| v.parse().unwrap()).collect()).unwrap_or(vec![11, 21, 31]);
    let sizes: Vec<usize> = std::env::var("FEEL_SIZES").ok().map(|s| s.split(',').map(|v| v.parse().unwrap()).collect()).unwrap_or(vec![1, 2, 4]);
    for &level in &levels {
        for &n in &sizes {
            let runs: Vec<Run> = (1..=seeds).map(|s| one(level, n, s)).collect();
            let cleared: Vec<u8> = runs.iter().map(|r| r.cleared).collect();
            let downs: Vec<u32> = runs.iter().map(|r| r.downs).collect();
            let peaks: Vec<u32> = runs.iter().map(|r| r.peak).collect();
            let won = runs.iter().filter(|r| r.won).count();
            println!("DESCENT level={level} heroes={n} cleared={cleared:?} won={won}/{} downs={downs:?} peak={peaks:?}", runs.len());
        }
    }
}
