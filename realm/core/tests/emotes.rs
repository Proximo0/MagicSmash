//! Emotes in the field: asked for in the input word, kept in the state, ended by moving, falling or time.
mod common;
use common::*;
use realm_core::emote::{EMOTES, IN_EMOTE, ask, asked, frame};

#[test]
fn an_emote_is_asked_for_in_the_pick_bits_and_is_no_card_pick() {
    for e in 1..=EMOTES.len() as u8 {
        let w = ask(3 | IN_SKILL1, e);
        assert_eq!(asked(w), e);
        assert_eq!(w & IN_DIR, 3, "the direction and buttons stay");
        assert_ne!(w & IN_EMOTE, 0);
    }
    assert_eq!(asked(input(0, 2)), 0, "a plain pick is no emote");
}

#[test]
fn she_waves_until_its_time_is_up_or_she_moves_and_the_state_keeps_it() {
    let mut f = quiet(0);
    let (x, y) = spot(&f, 16);
    let id = add(&mut f, &bare(HALBERDIER, 10), x, y);
    warm(&mut f);
    let offers = f.heroes()[id as usize].offers.len();
    step(&mut f, &[ask(0, 1)]);
    let h = &f.heroes()[id as usize];
    assert_eq!((h.emote, h.offers.len()), (1, offers), "WAVE starts and no card is picked");
    for _ in 0..10 {
        step(&mut f, &[ask(0, 1)]);
    }
    assert_eq!(f.heroes()[id as usize].emote_age, 11, "held, it does not start over");
    // Saved and loaded mid-wave, the copy waves on with the same hash.
    let copy = Field::from_bytes(&f.to_bytes(), 1).expect("loads");
    assert_eq!((copy.heroes()[id as usize].emote, copy.hash()), (1, f.hash()));
    for _ in 0..EMOTES[0].ticks {
        step(&mut f, &[0]);
    }
    assert_eq!(f.heroes()[id as usize].emote, 0, "WAVE lasts its {} ticks", EMOTES[0].ticks);
    step(&mut f, &[ask(0, 4)]);
    assert_eq!(f.heroes()[id as usize].emote, 4, "DANCE");
    step(&mut f, &[ask(1, 4)]);
    assert_eq!(f.heroes()[id as usize].emote, 0, "walking ends it");
}

#[test]
fn a_looped_emote_goes_round_and_a_once_one_holds_its_last_frame() {
    assert_eq!(frame(1, 0), 0);
    assert!((0..EMOTES[0].ticks).all(|a| frame(1, a) < 8));
    assert_eq!(frame(1, 40), 40 * 12 / 20 % 8, "WAVE loops at 12 a second");
    let kneel = EMOTES[5].ticks;
    assert_eq!(frame(6, kneel - 1), 5, "KNEEL ends on its last frame");
    assert!(frame(2, 1) <= frame(2, 20) && frame(2, EMOTES[1].ticks - 1) == 7, "BOW plays once, to its end");
}
