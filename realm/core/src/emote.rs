//! Emotes in the field (13 Dec 2026; rules 1, input): a hero waves, bows, cheers, dances, laughs, kneels, salutes
//! or weeps as she does in town (realm/client/town/town_emotes.gd, in the same order). Only a look: nothing in the
//! field reads it but the drawing, and moving, falling or its time running out ends it.

use crate::hero::{Hero, IN_PICK, IN_PICK_SHIFT};
use crate::tables::TICK_HZ;

/// Input byte 1 bit 7: the pick bits name an emote (0..7 is emote 1..8) and are not a card pick.
pub const IN_EMOTE: u16 = 0x8000;

/// An emote: its name, how long it lasts, how its strip plays (loops, or once and then holds its last frame) and
/// the frames its strip has (tools/char3d/build_looks.sh `EMOTE_ACTS`).
#[derive(Clone, Copy, Debug)]
pub struct EmoteRow {
    pub name: &'static str,
    pub ticks: u16,
    pub loops: bool,
    pub frames: u8,
}

const fn row(name: &'static str, tenths: u32, loops: bool, frames: u8) -> EmoteRow {
    EmoteRow { name, ticks: (tenths * TICK_HZ / 10) as u16, loops, frames }
}

/// Emote 1..8 is row 0..7 (the town's seconds).
pub const EMOTES: [EmoteRow; 8] = [
    row("WAVE", 30, true, 8),
    row("BOW", 25, false, 8),
    row("CHEER", 30, true, 8),
    row("DANCE", 80, true, 8),
    row("LAUGH", 30, true, 8),
    row("KNEEL", 80, false, 6),
    row("SALUTE", 25, false, 6),
    row("WEEP", 50, true, 8),
];
/// An emote strip steps this many frames a second (the hero strips' 12).
pub const EMOTE_FPS: u32 = 12;

/// The emote an input word asks for: 1..8, or 0.
pub const fn asked(w: u16) -> u8 {
    if w & IN_EMOTE != 0 { ((w & IN_PICK) >> IN_PICK_SHIFT) as u8 + 1 } else { 0 }
}

/// The input word that asks for emote `e` (1..8) over the direction and buttons of `w`.
pub const fn ask(w: u16, e: u8) -> u16 {
    (w & !IN_PICK) | IN_EMOTE | (((e.saturating_sub(1) & 7) as u16) << IN_PICK_SHIFT)
}

/// The input phase: a newly asked emote starts.
pub(crate) fn start(h: &mut Hero, inp: u16, prev: u16) {
    let e = asked(inp);
    if e != 0 && e != asked(prev) && h.alive() {
        h.emote = e;
        h.emote_age = 0;
    }
}

/// The end of her input phase: the emote grows a tick older, and ends when she moves, falls or its time is up.
pub(crate) fn age(h: &mut Hero) {
    if h.emote == 0 {
        return;
    }
    h.emote_age = h.emote_age.saturating_add(1);
    let r = &EMOTES[(h.emote as usize - 1).min(EMOTES.len() - 1)];
    if h.moving || !h.alive() || h.emote_age >= r.ticks {
        h.emote = 0;
        h.emote_age = 0;
    }
}

/// The frame of emote `e` (1..8) to draw `age` ticks in: a looped one round and round, a once one at most at the
/// strips' pace and spread over its time, then held.
pub fn frame(e: u8, age: u16) -> u32 {
    let r = &EMOTES[(e.max(1) as usize - 1).min(EMOTES.len() - 1)];
    let n = u32::from(r.frames.max(1));
    let step = u32::from(age) * EMOTE_FPS / TICK_HZ;
    if r.loops { step % n } else { (u32::from(age) * n / u32::from(r.ticks.max(1))).min(step).min(n - 1) }
}

/// Her emote and its age as one word (the state's): the emote in the top four bits.
pub(crate) fn word(h: &Hero) -> u16 {
    u16::from(h.emote) << 12 | h.emote_age.min(0x0FFF)
}

pub(crate) fn set_word(h: &mut Hero, w: u16) {
    h.emote = (w >> 12) as u8;
    h.emote_age = w & 0x0FFF;
}
