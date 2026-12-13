//! The gravestone (rules section 7): a fall leaves all a hero carries where she fell, for 15 minutes, for her alone.
mod common;
use common::*;

const GRAVE: u8 = 27;

fn one(field: u8) -> (Field, u16) {
    let mut f = quiet(field);
    let (x, y) = spot(&f, 24);
    let mut s = bare(KNIGHT, 10);
    s.belt = [(P_HEALING, 3), (P_NONE, 0), (P_VEIL, 1)];
    let id = add(&mut f, &s, x, y);
    idle(&mut f, 1);
    (f, id)
}

fn at(f: &Field, id: u16) -> (i32, i32) {
    (f.heroes()[id as usize].x, f.heroes()[id as usize].y)
}

/// She falls this tick where she stands, with this coin and unbanked XP.
fn fall(f: &mut Field, id: u16, coin: u32, xp: u32) {
    let h = f.hero_mut(id);
    (h.coin, h.class_xp, h.health, h.downed, h.raise) = (coin, xp, 0, 1, 0);
    f.step::<u16>(&[]);
    assert_eq!(count(f, FALLEN), 1);
}

fn input_for(f: &Field, id: u16, v: u16) -> Vec<u16> {
    let mut i = vec![0u16; f.heroes().len()];
    i[id as usize] = v;
    i
}

fn stand(f: &mut Field, id: u16, x: i32, y: i32) {
    let h = f.hero_mut(id);
    (h.x, h.y) = (x, y);
}

fn grave_events(f: &Field) -> Vec<Event> {
    f.events().iter().copied().filter(|e| e.rank() == GRAVE).collect()
}

#[test]
fn a_fall_leaves_the_coin_the_unbanked_xp_and_the_belt_at_a_stone_where_she_fell() {
    let (mut f, id) = one(2);
    let fell = at(&f, id);
    fall(&mut f, id, 300, 120);
    assert!(f.events().contains(&Event::Fallen { hero: id, coin: 300, xp: 120 }));
    let h = &f.heroes()[id as usize];
    assert_eq!((h.coin, h.class_xp), (0, 0), "nothing she carried is still on her");
    assert_eq!(h.belt, [(P_HEALING, 0), (P_NONE, 0), (P_VEIL, 0)], "the belt is empty, its slots still hers");
    let want = Grave { field: 2, x: fell.0, y: fell.1, left: GRAVE_TICKS, coin: 300, xp: 120, belt: [(P_HEALING, 3), (0, 0), (P_VEIL, 1)], hold: 0 };
    assert_eq!(h.grave, want);
    assert_ne!((h.x, h.y), fell, "she woke at the gate");
}

#[test]
fn the_stone_lasts_15_minutes() {
    assert_eq!(GRAVE_TICKS, 15 * 60 * TICK_HZ);
}

#[test]
fn holding_interact_a_second_at_her_stone_takes_it_all_back_once() {
    let (mut f, id) = one(2);
    let fell = at(&f, id);
    fall(&mut f, id, 300, 120);
    stand(&mut f, id, fell.0 + px(GRAVE_PX), fell.1);
    let inp = input_for(&f, id, IN_INTERACT);
    for _ in 0..GRAVE_HOLD - 1 {
        f.step(&inp);
        assert!(grave_events(&f).is_empty());
    }
    f.step(&inp);
    assert_eq!(grave_events(&f), [Event::Grave { hero: id, state: GRAVE_TAKEN, coin: 300, xp: 120 }]);
    let h = &f.heroes()[id as usize];
    assert_eq!((h.coin, h.class_xp, h.belt), (300, 120, [(P_HEALING, 3), (P_NONE, 0), (P_VEIL, 1)]));
    assert_eq!(h.grave, Grave::default(), "the stone is gone");
    for _ in 0..GRAVE_HOLD + 2 {
        f.step(&inp);
        assert!(grave_events(&f).is_empty(), "once");
    }
}

#[test]
fn not_from_further_than_40_px_not_downed_and_letting_go_starts_the_hold_over() {
    let (mut f, id) = one(2);
    let fell = at(&f, id);
    fall(&mut f, id, 50, 0);
    let inp = input_for(&f, id, IN_INTERACT);
    stand(&mut f, id, fell.0 + px(GRAVE_PX + 1), fell.1);
    for _ in 0..GRAVE_HOLD * 2 {
        f.step(&inp);
    }
    assert!(f.heroes()[id as usize].grave.stands(), "41 px is too far");
    stand(&mut f, id, fell.0, fell.1 - px(GRAVE_PX));
    for _ in 0..GRAVE_HOLD - 1 {
        f.step(&inp);
    }
    f.step::<u16>(&[]);
    for _ in 0..GRAVE_HOLD - 1 {
        f.step(&inp);
        assert!(grave_events(&f).is_empty(), "the hold started over");
    }
    // Downed at her stone, she takes nothing.
    {
        let h = f.hero_mut(id);
        (h.health, h.downed) = (0, DOWNED_TICKS);
    }
    for _ in 0..GRAVE_HOLD * 2 {
        f.step(&inp);
    }
    assert_eq!(f.heroes()[id as usize].grave.coin, 50);
    // The BLOOD MARK's rite is another hold: it takes nothing either.
    {
        let h = f.hero_mut(id);
        (h.health, h.downed) = (h.max_health, 0);
    }
    let rite = input_for(&f, id, IN_INTERACT | IN_MARK);
    for _ in 0..GRAVE_HOLD * 2 {
        f.step(&rite);
    }
    assert_eq!(f.heroes()[id as usize].grave.coin, 50);
    for _ in 0..GRAVE_HOLD {
        f.step(&inp);
    }
    assert_eq!((f.heroes()[id as usize].coin, f.heroes()[id as usize].grave.stands()), (50, false));
}

#[test]
fn only_the_hero_who_fell_can_take_her_stone() {
    let (mut f, a) = one(2);
    let fell = at(&f, a);
    let b = add(&mut f, &bare(MAGE, 10), fell.0 + px(60), fell.1);
    fall(&mut f, a, 400, 9);
    stand(&mut f, b, fell.0, fell.1);
    let inp = input_for(&f, b, IN_INTERACT);
    for _ in 0..GRAVE_HOLD * 3 {
        f.step(&inp);
        assert!(grave_events(&f).is_empty());
    }
    assert_eq!((f.heroes()[b as usize].coin, f.heroes()[b as usize].class_xp), (0, 0));
    assert_eq!((f.heroes()[a as usize].grave.coin, f.heroes()[a as usize].grave.xp), (400, 9));
}

#[test]
fn after_15_minutes_the_stone_is_gone_with_what_it_held() {
    let (mut f, id) = one(2);
    fall(&mut f, id, 77, 5);
    for _ in 0..GRAVE_TICKS - 1 {
        f.step::<u16>(&[]);
        assert!(grave_events(&f).is_empty());
    }
    assert_eq!(f.heroes()[id as usize].grave.left, 1);
    f.step::<u16>(&[]);
    assert_eq!(grave_events(&f), [Event::Grave { hero: id, state: GRAVE_LOST, coin: 77, xp: 5 }]);
    let h = &f.heroes()[id as usize];
    assert_eq!((h.grave, h.coin, h.class_xp), (Grave::default(), 0, 0));
    f.step::<u16>(&[]);
    assert!(grave_events(&f).is_empty(), "once");
}

#[test]
fn a_second_fall_joins_the_stone_that_stands_and_neither_moves_it_nor_buys_time() {
    let (mut f, id) = one(2);
    let first = at(&f, id);
    fall(&mut f, id, 100, 10);
    idle(&mut f, 200);
    stand(&mut f, id, first.0 + px(500), first.1);
    f.hero_mut(id).belt[0].1 = 2;
    fall(&mut f, id, 40, 7);
    assert!(f.events().contains(&Event::Fallen { hero: id, coin: 40, xp: 7 }));
    let g = f.heroes()[id as usize].grave;
    assert_eq!(((g.x, g.y), g.left), (first, GRAVE_TICKS - 201), "where it was, on the clock it had");
    assert_eq!((g.coin, g.xp, g.belt[0]), (140, 17, (P_HEALING, 5)));
    // Taking it back fills the belt to what a hero carries, no more.
    stand(&mut f, id, first.0, first.1);
    let inp = input_for(&f, id, IN_INTERACT);
    for _ in 0..GRAVE_HOLD {
        f.step(&inp);
    }
    let h = &f.heroes()[id as usize];
    assert_eq!((h.coin, h.class_xp, h.belt[0]), (140, 17, (P_HEALING, POTIONS[P_HEALING as usize].carried)));
}

#[test]
fn a_bank_makes_the_xp_hers_for_good_and_a_fall_takes_only_what_came_after() {
    let (mut f, id) = one(2);
    let (wx, wy) = f.terrain().waystones[1];
    stand(&mut f, id, wx, wy);
    {
        let h = f.hero_mut(id);
        (h.coin, h.class_xp) = (10, 40);
    }
    let before = f.heroes()[id as usize].sheet.class_xp;
    let inp = input_for(&f, id, IN_INTERACT);
    for _ in 0..BANK_HOLD {
        f.step(&inp);
    }
    assert!(f.events().contains(&Event::Bank { hero: id, coin: 10, xp: 40, waystone: 1 }));
    let h = &f.heroes()[id as usize];
    assert_eq!((h.class_xp, h.sheet.class_xp), (0, before + 40), "the bar keeps it: it is in her saved XP now");
    fall(&mut f, id, 0, 5);
    assert!(f.events().contains(&Event::Fallen { hero: id, coin: 0, xp: 5 }));
    assert_eq!(f.heroes()[id as usize].sheet.class_xp, before + 40);
}

#[test]
fn leaving_by_the_gate_banks_the_xp_and_tells_the_host_her_stone() {
    let (mut f, id) = one(2);
    fall(&mut f, id, 60, 3);
    let g = f.heroes()[id as usize].grave;
    idle(&mut f, 10);
    let (gx, gy) = f.terrain().gate;
    stand(&mut f, id, gx, gy - px(GATE_PX / 2));
    {
        let h = f.hero_mut(id);
        (h.coin, h.class_xp) = (8, 2);
    }
    let south = (1..16u16)
        .find(|&d| {
            let mut t = quiet(2);
            let (x, y) = spot(&t, 24);
            let i = add(&mut t, &bare(KNIGHT, 10), x, y);
            t.step(&[d]);
            let h = &t.heroes()[i as usize];
            h.y > y && h.x == x
        })
        .expect("a south input");
    let inp = input_for(&f, id, south);
    f.step(&inp);
    assert!(f.events().contains(&Event::Bank { hero: id, coin: 8, xp: 2, waystone: NO_WAYSTONE }));
    assert!(f.events().contains(&Event::Leave { hero: id }));
    assert_eq!(f.grave_left(id), Some(Grave { left: g.left - 11, ..g }), "the stone stands on while she is away");
    f.step::<u16>(&[]);
    assert_eq!(f.grave_left(id), None, "that tick only");
}

#[test]
fn the_stone_goes_with_her_to_another_copy_and_its_clock_runs_in_another_field() {
    let (mut a, id) = one(2);
    let fell = at(&a, id);
    fall(&mut a, id, 90, 30);
    a.hero_mut(id).class_xp = 4;
    let t = a.transfer_out(id).expect("she is there");
    assert_eq!((t.outing.xp, t.outing.grave.coin, t.outing.grave.left), (4, 90, GRAVE_TICKS));
    // Another field: the clock runs, the stone is not there to take.
    let mut c = quiet(3);
    let cid = c.transfer_in(&t, 7);
    stand(&mut c, cid, fell.0, fell.1);
    let inp = input_for(&c, cid, IN_INTERACT);
    for _ in 0..GRAVE_HOLD * 2 {
        c.step(&inp);
    }
    let g = c.heroes()[cid as usize].grave;
    assert_eq!((g.field, g.coin, g.left), (2, 90, GRAVE_TICKS - GRAVE_HOLD as u32 * 2));
    // Another copy of her field: there it is.
    let t = c.transfer_out(cid).expect("she is there");
    let mut b = quiet(2);
    let bid = b.transfer_in(&t, 7);
    assert_eq!(b.heroes()[bid as usize].class_xp, 4, "the XP she carries came too");
    stand(&mut b, bid, fell.0, fell.1);
    let inp = input_for(&b, bid, IN_INTERACT);
    for _ in 0..GRAVE_HOLD {
        b.step(&inp);
    }
    assert_eq!(grave_events(&b), [Event::Grave { hero: bid, state: GRAVE_TAKEN, coin: 90, xp: 30 }]);
    assert_eq!((b.heroes()[bid as usize].coin, b.heroes()[bid as usize].class_xp), (90, 34));
}

#[test]
fn a_vault_has_no_stones_a_stone_of_its_field_is_not_taken_there() {
    let mut v = Field::open_vault(0, 0, 4, Config { monsters: 400, threads: 1 });
    v.set_births(false);
    let (x, y) = v.terrain().heart;
    let grave = Grave { field: v.field_id(), x, y, left: 500, coin: 5, ..Grave::default() };
    let id = v.join(&bare(KNIGHT, 20), &Outing { grave, ..Outing::new() }, x, y);
    let (hx, hy) = at(&v, id);
    v.hero_mut(id).grave.x = hx;
    v.hero_mut(id).grave.y = hy;
    let inp = input_for(&v, id, IN_INTERACT);
    for _ in 0..GRAVE_HOLD * 2 {
        v.step(&inp);
    }
    let h = &v.heroes()[id as usize];
    assert_eq!((h.coin, h.grave.coin, h.grave.left), (0, 5, 500 - GRAVE_HOLD as u32 * 2));
}

#[test]
fn fled_is_the_stone_of_a_hero_who_dies_where_she_stands_with_all_she_carries() {
    let (mut f, id) = one(2);
    let here = at(&f, id);
    {
        let h = f.hero_mut(id);
        (h.coin, h.class_xp) = (250, 60);
    }
    let (g, coin, xp) = f.heroes()[id as usize].fled(2);
    assert_eq!((coin, xp), (250, 60));
    assert_eq!(g, Grave { field: 2, x: here.0, y: here.1, left: GRAVE_TICKS, coin: 250, xp: 60, belt: [(P_HEALING, 3), (0, 0), (P_VEIL, 1)], hold: 0 });
    assert_eq!((f.heroes()[id as usize].coin, f.heroes()[id as usize].class_xp), (250, 60), "the field's hero is not touched");
    // With a stone standing, what she flees with joins it.
    fall(&mut f, id, 250, 60);
    idle(&mut f, 5);
    f.hero_mut(id).coin = 9;
    let (g, coin, xp) = f.heroes()[id as usize].fled(2);
    assert_eq!((coin, xp, g.coin, g.xp, (g.x, g.y), g.left), (9, 0, 259, 60, here, GRAVE_TICKS - 5));
}

#[test]
fn the_stone_is_in_the_saved_state_and_the_hash() {
    let (mut f, id) = one(2);
    let plain = f.hash();
    fall(&mut f, id, 12, 3);
    let fell = f.hash();
    assert_ne!(plain, fell);
    let mut g = Field::from_bytes(&f.to_bytes(), 1).expect("loads");
    assert_eq!(g.heroes()[id as usize].grave, f.heroes()[id as usize].grave);
    assert_eq!(g.hash(), fell);
    // The loaded field and the first go on the same.
    let (x, y) = (f.heroes()[id as usize].grave.x, f.heroes()[id as usize].grave.y);
    for fld in [&mut f, &mut g] {
        stand(fld, id, x, y);
        let inp = input_for(fld, id, IN_INTERACT);
        for _ in 0..GRAVE_HOLD {
            fld.step(&inp);
        }
        assert_eq!(fld.heroes()[id as usize].coin, 12);
    }
    assert_eq!(f.hash(), g.hash());
}
