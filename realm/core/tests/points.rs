//! Rules 2, stat points spent in the field: only points her banked class XP has earned, applied at once, the same
//! on every copy.
mod common;
use common::*;
use realm_core::points::{earned_level, unspent_of};

const POINTS: u8 = 31;

/// A field with one knight of level 10 who has spent all nine of her points (a bench sheet).
fn one() -> (Field, u16) {
    let mut f = quiet(0);
    let (x, y) = spot(&f, 24);
    let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 10), x, y);
    idle(&mut f, 1);
    (f, id)
}

/// What a BANK of enough class XP to reach `level` does to her sheet.
fn bank_to(f: &mut Field, id: u16, level: u8) {
    f.hero_mut(id).sheet.class_xp = class_xp_to_reach(level);
}

fn told(f: &Field) -> Vec<Event> {
    f.events().iter().copied().filter(|e| e.rank() == POINTS).collect()
}

#[test]
fn points_come_only_from_banked_levels_never_from_carried_xp() {
    let mut f = quiet(0);
    let (x, y) = spot(&f, 24);
    // Ten levels of class XP carried and not banked: no point yet.
    let o = Outing { xp: class_xp_to_reach(20) as u32, ..Outing::new() };
    let id = f.join(&Sheet::bench(KNIGHT, HUMAN, 10), &o, x, y);
    assert_eq!(f.unspent(id), 0);
    assert!(!f.spend_points(id, MIGHT as u8, 1), "a carried level is not hers yet");
    bank_to(&mut f, id, 12);
    assert_eq!(f.unspent(id), 2);
    // A sheet with points left over from town keeps them too.
    let mut s = Sheet::bench(KNIGHT, HUMAN, 10);
    s.points = [0; 6];
    assert_eq!((earned_level(&s), unspent_of(&s)), (10, 9));
}

#[test]
fn a_spend_raises_her_stats_and_health_at_once_and_the_next_step_tells_it() {
    let (mut f, id) = one();
    bank_to(&mut f, id, 13);
    let before = f.heroes()[id as usize].clone();
    assert!(f.spend_points(id, VIGOR as u8, 2));
    assert!(f.spend_points(id, MIGHT as u8, 1));
    let h = &f.heroes()[id as usize];
    assert_eq!(h.sheet.points[VIGOR], before.sheet.points[VIGOR] + 2);
    assert_eq!(h.stats[VIGOR], before.stats[VIGOR] + 2, "below the ceiling a point counts whole");
    assert_eq!(h.stats[MIGHT], before.stats[MIGHT] + 1);
    assert!(h.max_health > before.max_health);
    assert_eq!(h.health - before.health, h.max_health - before.max_health, "her health rises with its top");
    assert_eq!(f.unspent(id), 0);
    idle(&mut f, 1);
    assert_eq!(told(&f), vec![Event::Points { hero: id, stat: VIGOR as u8, n: 2 }, Event::Points { hero: id, stat: MIGHT as u8, n: 1 }]);
    idle(&mut f, 1);
    assert!(told(&f).is_empty(), "told once");
}

#[test]
fn forged_spends_are_refused_and_change_nothing() {
    let (mut f, id) = one();
    bank_to(&mut f, id, 12);
    let h = f.hash();
    for (who, stat, n) in [(id, 6u8, 1u16), (id, 0, 0), (id, 0, 3), (id, 0, u16::MAX), (id + 1, 0, 1), (u16::MAX, 0, 1)] {
        assert!(!f.spend_points(who, stat, n), "{who} {stat} {n}");
    }
    assert_eq!(f.hash(), h);
    // Two that fit, then one past what is left.
    assert!(f.spend_points(id, 0, 1));
    assert!(f.spend_points(id, 0, 1));
    assert!(!f.spend_points(id, 0, 1));
    idle(&mut f, 1);
    assert_eq!(told(&f).len(), 2);
}

#[test]
fn copies_that_apply_the_same_spends_keep_the_same_hash_through_save_and_load() {
    let (mut a, id) = one();
    bank_to(&mut a, id, 15);
    idle(&mut a, 1);
    let mut b = Field::from_bytes(&a.to_bytes(), 2).expect("load");
    for t in 0..120u32 {
        if t % 30 == 5 {
            let stat = (t / 30) as u8 % 6;
            assert_eq!(a.spend_points(id, stat, 1), b.spend_points(id, stat, 1));
        }
        idle(&mut a, 1);
        idle(&mut b, 1);
        assert_eq!(a.hash(), b.hash(), "tick {t}");
    }
    assert_eq!(a.unspent(id), 1);
    let c = Field::from_bytes(&a.to_bytes(), 1).expect("load");
    assert_eq!((c.hash(), c.unspent(id)), (a.hash(), 1));
}

#[test]
fn above_the_fields_ceiling_points_spent_there_share_the_counted_level() {
    // Level 30 on the first field (its ceiling is far below): 29 points plus 6 banked there.
    let mut s = Sheet::bench(KNIGHT, HUMAN, 30);
    let top = FIELDS[0].top;
    let was: u32 = s.stats_top(top).iter().map(|&v| v as u32).sum();
    s.points[MIGHT] += 6;
    let now: u32 = s.stats_top(top).iter().map(|&v| v as u32).sum();
    assert!(now >= was && now <= was + 2, "{was} -> {now}: the ceiling still holds");
    // At her own level every point counts.
    let mut t = Sheet::bench(KNIGHT, HUMAN, 10);
    let m = t.stats_top(60)[MIGHT];
    t.points[MIGHT] += 3;
    assert_eq!(t.stats_top(60)[MIGHT], m + 3);
}
