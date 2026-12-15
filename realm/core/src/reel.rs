//! Reeling a fish in (rules 6, fishing; Curtis, 15 Dec 2026: "a little fishing game ... you wont catch anything
//! unless you pay attention to the bites"). A cast waits for a bite; the bite must be struck within a short window;
//! then the reel: a marker she lifts by holding a button (it sinks when she lets go) must be kept inside a zone that
//! wanders up and down a track. Inside, the catch bar fills; outside, it drains. Full: the fish is landed. Empty, or
//! too long: it got away. A higher FISHING level over the fish's gate gives a wider zone; a fish of a higher gate
//! moves its zone faster.
//!
//! One simulation for every place that reels: the field's fishing spots step it each tick with her interact
//! (`gather.rs`), the gateway replays the jetty's reel from the button the client says she held each step (so no
//! client can say it landed a fish it did not), and the Godot client draws its own copy through the bridge. Whole
//! numbers only; its numbers come only from its seed (never the field's generator).

use crate::util::rng_next;

/// One step of the reel is one tick of the realm (50 ms).
pub const REEL_STEP_MS: u32 = 50;
/// The track runs 0 (bottom) to `REEL_TRACK` (top); the marker and the zone's centre move on it.
pub const REEL_TRACK: i32 = 1000;
/// The zone's half width: `REEL_HALF_BASE` at the fish's gate, `REEL_HALF_STEP_TENTHS` tenths more a FISHING level
/// past it, at most `REEL_HALF_MAX`.
pub const REEL_HALF_BASE: i32 = 80;
pub const REEL_HALF_STEP_TENTHS: i32 = 20;
pub const REEL_HALF_MAX: i32 = 170;
/// The zone moves `REEL_SPEED_BASE` + gate / `REEL_SPEED_GATE_DIV` a step towards its goal, and picks a new goal
/// every `REEL_TURN_MIN` to `REEL_TURN_MIN + REEL_TURN_SPAN` steps (or on reaching it).
pub const REEL_SPEED_BASE: i32 = 10;
pub const REEL_SPEED_GATE_DIV: i32 = 20;
pub const REEL_TURN_MIN: u32 = 8;
pub const REEL_TURN_SPAN: u32 = 24;
/// The marker: held, its speed grows `REEL_LIFT` a step; let go, it falls `REEL_FALL`; never faster than
/// `REEL_VMAX` either way. It starts at `REEL_START`, still, in the zone.
pub const REEL_LIFT: i32 = 4;
pub const REEL_FALL: i32 = 3;
pub const REEL_VMAX: i32 = 32;
pub const REEL_START: i32 = 300;
/// The catch bar (0 to `REEL_FULL`) starts at `REEL_BAR_START`, gains `REEL_GAIN` a step in the zone and loses
/// `REEL_LOSS` out of it. A reel longer than `REEL_MAX_STEPS` (20 s) is lost.
pub const REEL_FULL: i32 = 1000;
pub const REEL_BAR_START: i32 = 300;
pub const REEL_GAIN: i32 = 8;
pub const REEL_LOSS: i32 = 10;
pub const REEL_MAX_STEPS: u16 = 400;

/// `Reel::end`.
pub const REEL_GOING: u8 = 0;
pub const REEL_LANDED: u8 = 1;
pub const REEL_LOST: u8 = 2;

/// The bite: a cast waits `BITE_MIN_MS` to `BITE_MIN_MS + BITE_SPAN_MS`; the strike must come within `HOOK_MS` of
/// the bite (the gateway allows `HOOK_SLACK_MS` more for the way her press travels; a field allows `HOOK_TICKS`).
/// A strike before the bite scares the fish off. After `MISSES_STOP` missed bites in a row the line goes slack and
/// the jetty stops casting by itself.
pub const BITE_MIN_MS: u32 = 2_500;
pub const BITE_SPAN_MS: u32 = 6_500;
pub const HOOK_MS: u32 = 1_000;
pub const HOOK_SLACK_MS: u32 = 450;
pub const HOOK_TICKS: u32 = (HOOK_MS + HOOK_SLACK_MS) / REEL_STEP_MS;
pub const MISSES_STOP: u8 = 2;

/// The reel of one fish.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Reel {
    pub mark: i32,
    pub vel: i32,
    pub zone: i32,
    pub goal: i32,
    pub half: i32,
    pub speed: i32,
    pub bar: i32,
    pub turn: u32,
    pub steps: u16,
    pub end: u8,
    pub rng: u64,
}

/// How many numbers `Reel::to_array` gives.
pub const REEL_WORDS: usize = 11;

impl Reel {
    /// No reel (a node not being reeled).
    pub const NONE: Reel = Reel { mark: 0, vel: 0, zone: 0, goal: 0, half: 0, speed: 0, bar: 0, turn: 0, steps: 0, end: REEL_GOING, rng: 0 };

    /// A reel for a hero of FISHING `level` and a fish of gate `gate`, from `seed`.
    pub fn new(seed: u64, level: u8, gate: u8) -> Reel {
        let over = level.saturating_sub(gate) as i32;
        let half = (REEL_HALF_BASE + over * REEL_HALF_STEP_TENTHS / 10).min(REEL_HALF_MAX);
        let speed = REEL_SPEED_BASE + gate as i32 / REEL_SPEED_GATE_DIV;
        let mut r = Reel { mark: REEL_START, vel: 0, zone: REEL_START, goal: REEL_START, half, speed, bar: REEL_BAR_START, turn: 0, steps: 0, end: REEL_GOING, rng: seed };
        r.new_goal();
        r
    }

    fn new_goal(&mut self) {
        let v = rng_next(&mut self.rng);
        let room = (REEL_TRACK - 2 * self.half).max(1) as u64;
        self.goal = self.half + (v % room) as i32;
        self.turn = REEL_TURN_MIN + ((v >> 32) % REEL_TURN_SPAN as u64) as u32;
    }

    /// Is the marker inside the zone?
    pub fn inside(&self) -> bool {
        (self.mark - self.zone).abs() <= self.half
    }

    /// One step with the button `held` or not; returns `end` (`REEL_GOING`, `REEL_LANDED`, `REEL_LOST`). A reel
    /// that has ended stays as it is.
    pub fn step(&mut self, held: bool) -> u8 {
        if self.end != REEL_GOING {
            return self.end;
        }
        self.vel = (self.vel + if held { REEL_LIFT } else { -REEL_FALL }).clamp(-REEL_VMAX, REEL_VMAX);
        self.mark += self.vel;
        if self.mark <= 0 || self.mark >= REEL_TRACK {
            self.mark = self.mark.clamp(0, REEL_TRACK);
            self.vel = 0;
        }
        let d = self.goal - self.zone;
        self.zone += d.clamp(-self.speed, self.speed);
        self.turn = self.turn.saturating_sub(1);
        if self.turn == 0 || d.abs() <= self.speed {
            self.new_goal();
        }
        self.bar += if self.inside() { REEL_GAIN } else { -REEL_LOSS };
        self.steps += 1;
        self.end = if self.bar >= REEL_FULL {
            REEL_LANDED
        } else if self.bar <= 0 || self.steps >= REEL_MAX_STEPS {
            REEL_LOST
        } else {
            REEL_GOING
        };
        self.end
    }

    /// The reel as whole numbers (for the bridge and the field's save): see `from_array`.
    pub fn to_array(&self) -> [i64; REEL_WORDS] {
        [
            self.mark as i64,
            self.vel as i64,
            self.zone as i64,
            self.goal as i64,
            self.half as i64,
            self.speed as i64,
            self.bar as i64,
            self.turn as i64,
            self.steps as i64,
            self.end as i64,
            self.rng as i64,
        ]
    }

    pub fn from_array(a: &[i64]) -> Option<Reel> {
        if a.len() < REEL_WORDS || a[9] > REEL_LOST as i64 || !(0..=REEL_MAX_STEPS as i64).contains(&a[8]) {
            return None;
        }
        Some(Reel {
            mark: a[0] as i32,
            vel: a[1] as i32,
            zone: a[2] as i32,
            goal: a[3] as i32,
            half: a[4] as i32,
            speed: a[5] as i32,
            bar: a[6] as i32,
            turn: a[7] as u32,
            steps: a[8] as u16,
            end: a[9] as u8,
            rng: a[10] as u64,
        })
    }
}

/// The steps a client says she held the button on, one bit a step from the first (bit `s % 8` of byte `s / 8`).
pub fn held_at(bits: &[u8], s: usize) -> bool {
    bits.get(s / 8).is_some_and(|b| b >> (s % 8) & 1 == 1)
}

/// Replays a reel of `steps` steps from `seed` with the button as `bits` says: true only if the fish is landed on
/// exactly the last step (a client that says more or fewer steps than its own presses land in has not landed it).
pub fn reel_replay(seed: u64, level: u8, gate: u8, bits: &[u8], steps: u16) -> bool {
    if steps == 0 || steps > REEL_MAX_STEPS || bits.len() < (steps as usize).div_ceil(8) {
        return false;
    }
    let mut r = Reel::new(seed, level, gate);
    for s in 0..steps as usize {
        let end = r.step(held_at(bits, s));
        if end != REEL_GOING {
            return end == REEL_LANDED && s + 1 == steps as usize;
        }
    }
    false
}

/// A steady hand (tests, bots and the client's own trial): hold while the marker, run on a few steps, is under
/// the zone's centre.
pub fn reel_hand(r: &Reel) -> bool {
    r.mark + r.vel * 4 < r.zone
}

/// A bite's delay (ms) from a roll.
pub const fn bite_ms(roll: u64) -> u32 {
    BITE_MIN_MS + (roll % BITE_SPAN_MS as u64) as u32
}
