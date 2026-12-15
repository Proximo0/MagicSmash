//! The fishing reel (rules 6, fishing; `realm_core::reel`): a steady hand lands every fish at every level, a button
//! held or left alone loses it, the replay the gateway runs agrees with the steps, and a wider zone comes with level.
use realm_core::reel::*;

fn play(seed: u64, level: u8, gate: u8, hand: impl Fn(&Reel, usize) -> bool) -> (u8, u16, Vec<u8>) {
    let mut r = Reel::new(seed, level, gate);
    let mut bits = vec![0u8; (REEL_MAX_STEPS as usize).div_ceil(8)];
    let mut s = 0;
    loop {
        let held = hand(&r, s);
        if held {
            bits[s / 8] |= 1 << (s % 8);
        }
        let end = r.step(held);
        s += 1;
        if end != REEL_GOING {
            return (end, r.steps, bits);
        }
    }
}

#[test]
fn a_steady_hand_lands_every_fish_and_a_held_or_idle_button_never_does() {
    let mut steps = Vec::new();
    for (level, gate) in [(1u8, 1u8), (15, 15), (40, 30), (85, 85), (99, 85), (99, 1)] {
        for seed in 1..=200u64 {
            let (end, n, _) = play(seed, level, gate, |r, _| reel_hand(r));
            assert_eq!(end, REEL_LANDED, "level {level} gate {gate} seed {seed}");
            steps.push(n);
            assert_eq!(play(seed, level, gate, |_, _| true).0, REEL_LOST);
            assert_eq!(play(seed, level, gate, |_, _| false).0, REEL_LOST);
        }
    }
    let (lo, hi) = (*steps.iter().min().unwrap(), *steps.iter().max().unwrap());
    println!("REEL steps {lo}..{hi}");
    assert!(lo as u32 * REEL_STEP_MS >= 2_500, "a reel takes a few seconds");
    assert!(hi < REEL_MAX_STEPS);
}

#[test]
fn the_replay_lands_only_what_the_steps_land() {
    let mut crossed = 0;
    for seed in 1..=50u64 {
        let (end, n, bits) = play(seed, 30, 25, |r, _| reel_hand(r));
        assert_eq!(end, REEL_LANDED);
        assert!(reel_replay(seed, 30, 25, &bits, n));
        assert!(!reel_replay(seed, 30, 25, &bits, n - 1), "too few steps");
        assert!(!reel_replay(seed, 30, 25, &bits, n + 1), "more steps than it took");
        crossed += reel_replay(seed + 1_000, 30, 25, &bits, n) as u32;
        assert!(!reel_replay(seed, 30, 25, &vec![0xFF; bits.len()], n));
        assert!(!reel_replay(seed, 30, 25, &bits[..1], n), "the bits run short");
    }
    // One fish's presses do not land another: the zone wanders its own way.
    assert!(crossed <= 3, "{crossed} of 50 landed with another fish's presses");
}

#[test]
fn level_widens_the_zone_and_a_higher_fish_moves_it_faster_and_the_reel_round_trips() {
    assert!(Reel::new(1, 60, 1).half > Reel::new(1, 1, 1).half);
    assert_eq!(Reel::new(1, 99, 1).half, REEL_HALF_MAX);
    assert!(Reel::new(1, 85, 85).speed > Reel::new(1, 1, 1).speed);
    let mut r = Reel::new(7, 20, 10);
    for _ in 0..30 {
        r.step(reel_hand(&r));
    }
    assert_eq!(Reel::from_array(&r.to_array()), Some(r));
    assert!(Reel::from_array(&[0; 3]).is_none());
    assert!(BITE_MIN_MS >= 2_000 && bite_ms(u64::MAX) < BITE_MIN_MS + BITE_SPAN_MS);
    assert!(HOOK_TICKS > 0 && MISSES_STOP >= 1);
}
