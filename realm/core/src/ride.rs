//! Riding (15 Dec 2026; the stable's mounts, `tables::beasts`): a hero with a mount chosen in her sheet summons it
//! with the ride input, standing still for `RIDE_SUMMON_TICKS`, and rides it at its speed. In the saddle her weapon
//! is still and her skills are shut: pressing one gets her down (the press casts nothing that tick). A blow throws
//! her and keeps the mount away for `RIDE_THROWN_TICKS`; so does a blow during the summon. Falling ends it. No
//! random draw: everything here is her input and the ticks.

use crate::hero::{Hero, IN_PICK, IN_PICK_SHIFT, IN_SKILL1, IN_SKILL2, IN_ULT};
use crate::tables::{RIDE_SUMMON_TICKS, RIDE_THROWN_TICKS, mount_row, mount_speed_pct};

/// Input byte 1: the pick bits read 1 with `emote::IN_EMOTE` clear: the ride button (summon, or get down).
pub const IN_RIDE: u16 = 1 << IN_PICK_SHIFT;

/// The ride word: the state in the top two bits, the ticks left of a summon or a throw in the rest.
const STATE_SHIFT: u16 = 14;
const TICKS: u16 = (1 << STATE_SHIFT) - 1;
pub const ON_FOOT: u16 = 0;
pub const SUMMONING: u16 = 1;
pub const RIDING: u16 = 2;

/// True when the word asks to ride (the pick bits are 1 and no emote is asked).
pub const fn ride_asked(w: u16) -> bool {
    w & crate::emote::IN_EMOTE == 0 && w & IN_PICK == IN_RIDE
}

/// The input word `w` with the ride button held.
pub const fn ride_ask(w: u16) -> u16 {
    (w & !(IN_PICK | crate::emote::IN_EMOTE)) | IN_RIDE
}

pub const fn ride_state(h: &Hero) -> u16 {
    h.ride >> STATE_SHIFT
}

/// Ticks left of her summon (SUMMONING) or of the wait after a throw (ON_FOOT).
pub const fn ride_ticks(h: &Hero) -> u16 {
    h.ride & TICKS
}

pub const fn riding(h: &Hero) -> bool {
    ride_state(h) == RIDING
}

const fn word(state: u16, ticks: u16) -> u16 {
    state << STATE_SHIFT | (ticks & TICKS)
}

/// The speed her mount adds this tick: its row's while she rides, else 0.
pub fn ride_speed_pct(h: &Hero) -> i32 {
    if riding(h) { mount_speed_pct(h.sheet.mount) } else { 0 }
}

/// The start of her input phase, before her skills: a newly pressed ride button summons, stops a summon, or gets
/// her down; a skill pressed in the saddle gets her down. Returns the input her skills may read this tick (the
/// skill bits cleared when the press only got her down).
pub(crate) fn ride_input(h: &mut Hero, inp: u16, prev: u16) -> u16 {
    if !h.alive() {
        h.ride = 0;
        return inp;
    }
    let skills = IN_SKILL1 | IN_SKILL2 | IN_ULT;
    let mut out = inp;
    if ride_asked(inp) && !ride_asked(prev) {
        h.ride = match ride_state(h) {
            RIDING | SUMMONING => word(ON_FOOT, 0),
            _ if ride_ticks(h) == 0 && mount_row(h.sheet.mount).is_some() => word(SUMMONING, RIDE_SUMMON_TICKS),
            _ => h.ride,
        };
    }
    if inp & skills != 0 {
        match ride_state(h) {
            RIDING => {
                h.ride = word(ON_FOOT, 0);
                out &= !skills;
            }
            SUMMONING => h.ride = word(ON_FOOT, 0),
            _ => {}
        }
    }
    out
}

/// The end of her input phase: a summon stops if she moved and ends in the saddle when its time is up; the wait
/// after a throw runs down.
pub(crate) fn ride_age(h: &mut Hero) {
    let t = ride_ticks(h).saturating_sub(1);
    h.ride = match ride_state(h) {
        SUMMONING if h.moving => word(ON_FOOT, 0),
        SUMMONING if t == 0 => word(RIDING, 0),
        SUMMONING => word(SUMMONING, t),
        RIDING => h.ride,
        _ => word(ON_FOOT, t),
    };
}

/// A blow landed on her: she is thrown, or her summon broken, and the mount stays away a while.
pub(crate) fn ride_thrown(h: &mut Hero) {
    if ride_state(h) != ON_FOOT {
        h.ride = word(ON_FOOT, RIDE_THROWN_TICKS);
    }
}
