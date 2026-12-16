//! Monsters that cast (rules section 4, spells): one test per spell and per rule around them.
mod common;
use common::*;

const ACID: SpellRow = SPELLS[CAST_ACID as usize];
const BOLT: SpellRow = SPELLS[CAST_BOLT as usize];
const RUNE: SpellRow = SPELLS[CAST_RUNE as usize];

/// A quiet field with one hero of `level` on the widest open ground near the heart (the wood's paths and the
/// tower's rooms are narrower than the open fields), the flow built round her.
fn setup(field: u8, level: u8) -> (Field, u16, i32, i32) {
    let mut f = quiet(field);
    let (x, y) = [40, 30, 24, 18, 14, 12, 10].into_iter().find_map(|cells| try_spot(&f, cells)).expect("open ground");
    let id = add(&mut f, &bare(1, level), x, y);
    warm(&mut f);
    (f, id, x, y)
}

/// A caster of `name` placed `far` px east of (x, y) one tick before its beat (a caster casts when the tick plus
/// its slot is a multiple of its spell's `every`), so it casts from where it was put. Its slot.
fn caster(f: &mut Field, id: u16, name: &str, level: u8, flags: u8, x: i32, y: i32) -> u32 {
    let slot = f.monsters().hp.iter().filter(|&&hp| hp > 0).count() as u32;
    let every = SPELLS[KINDS[kind(name) as usize].cast as usize].every;
    while (f.tick() + 1 + slot) % every != 0 {
        tick(f, id, 0);
    }
    let got = f.place_monster(kind(name), level, flags, x, y).expect("room");
    assert_eq!(got, slot, "slots are handed out in order in a quiet field");
    got
}

/// A tick with her weapon held (she never fires) and this input.
fn tick(f: &mut Field, id: u16, input: u16) {
    f.hero_mut(id).charge = 0;
    f.step(&[input]);
}

/// Steps until a spell begins (at most `ticks`); the tick's new spell.
fn until_cast(f: &mut Field, id: u16, ticks: u32) -> Option<Spell> {
    for _ in 0..ticks {
        let n = f.spells().len();
        tick(f, id, 0);
        if f.spells().len() > n {
            return f.spells().last().copied();
        }
    }
    None
}

fn taken(f: &Field, id: u16, raw: u32) -> u32 {
    (raw as u64 * f.mods(id).unwrap().taken / POWER_ONE) as u32
}

fn health(f: &Field, id: u16) -> u32 {
    f.heroes()[id as usize].health
}

#[test]
fn acid_is_spat_in_an_arc_lands_where_she_stood_and_lies_as_a_pool() {
    let (mut f, id, x, y) = setup(0, 60);
    let m = caster(&mut f, id, "bloated pilgrim", 30, 0, x + px(150), y);
    let raw = f.monsters().damage(m as usize) * ACID.dmg_pct / 100;
    let s = until_cast(&mut f, id, 1).expect("a pilgrim in reach spits on its beat");
    assert_eq!((s.what, s.tx, s.ty, s.left, s.total, s.dmg), (S_GLOB, x, y, ACID.warn, ACID.warn, raw));
    assert_eq!((s.x, s.y), (f.monsters().x[m as usize], f.monsters().y[m as usize]), "from its mouth");
    assert_eq!((s.kind, s.who, s.hero), (kind("bloated pilgrim"), m, id));
    // The spitter is taken away so only its acid is counted; a glob in the air does not need it.
    f.remove_monster(m);
    let before = health(&f, id);
    for _ in 0..ACID.warn - 1 {
        tick(&mut f, id, 0);
    }
    assert_eq!(health(&f, id), before, "nothing until it lands");
    tick(&mut f, id, 0);
    let splash = taken(&f, id, raw);
    assert_eq!(health(&f, id), before - splash, "the splash, {} px round where she stood", ACID.px);
    let pool = f.spells()[0];
    assert_eq!((pool.what, pool.x, pool.y, pool.left), (S_POOL, x, y, ACID_POOL_TICKS));
    // She stands in it: a bite every ten ticks until it is gone (her own regen of each tick counted apart).
    let bite = taken(&f, id, (raw as i64 * ACID_POOL_PCT / 100) as u32);
    let mut bites = 0;
    for _ in 0..ACID_POOL_TICKS {
        let h = health(&f, id) + regen_over(&f, id, 1);
        tick(&mut f, id, 0);
        if health(&f, id) < h {
            assert_eq!(h - health(&f, id), bite);
            bites += 1;
        }
    }
    assert_eq!(bites, (ACID_POOL_TICKS / ACID_BITE_EVERY) as u32 - 1);
    assert!(f.spells().is_empty(), "the pool dries");
}

#[test]
fn a_hero_who_walks_on_is_out_of_the_acid_and_of_the_rune() {
    for (field, name, row) in [(0u8, "bloated pilgrim", ACID), (2, "bog hag", RUNE)] {
        let (mut f, id, x, y) = setup(field, 60);
        let m = caster(&mut f, id, name, 30, ELITE, x + px(150), y);
        until_cast(&mut f, id, 1).unwrap_or_else(|| panic!("{name} casts"));
        f.remove_monster(m);
        let before = health(&f, id);
        // West, away from where it will strike, for the whole warning and the pool's life.
        for _ in 0..row.warn + ACID_POOL_TICKS {
            tick(&mut f, id, input(5, 0));
        }
        assert_eq!(health(&f, id), before, "{name}: she walked out in the {} ticks of warning", row.warn);
        assert!(dist(f.heroes()[id as usize].x, f.heroes()[id as usize].y, x, y) > px(row.px) as i64);
    }
}

#[test]
fn a_bolt_is_aimed_from_a_standing_caster_then_flies_its_line() {
    let (mut f, id, x, y) = setup(4, 60);
    // Beyond the spitter's own reach, inside the bolt's.
    let m = caster(&mut f, id, "censor", 45, 0, x + px(BOLT.near_px - 10), y) as usize;
    let raw = f.monsters().damage(m) * BOLT.dmg_pct / 100;
    let s = until_cast(&mut f, id, 1).expect("a censor in reach aims on its beat");
    let (mx, my) = (f.monsters().x[m], f.monsters().y[m]);
    assert_eq!((s.what, s.x, s.y, s.left, s.dmg, s.who), (S_AIM, mx, my, BOLT.warn, raw, m as u32));
    // The line runs from the caster through her and on to the bolt's reach.
    assert!((s.ty - y).abs() < px(2) && (mx - s.tx - px(BOLT_REACH_PX)).abs() < px(2), "{s:?}");
    let before = health(&f, id);
    for _ in 0..BOLT.warn - 1 {
        tick(&mut f, id, 0);
        assert_eq!((f.monsters().x[m], f.monsters().y[m]), (mx, my), "an aiming caster stands");
        assert_eq!(f.spells()[0].what, S_AIM);
    }
    tick(&mut f, id, 0);
    let b = f.spells()[0];
    let speed = BOLT_SPEED_PX_S * SUB / TICK_HZ as i32;
    assert_eq!((b.what, b.x, b.y), (S_BOLT, mx, my), "loosed from the caster");
    assert!((b.tx + speed).abs() <= 2 && b.ty.abs() <= speed / 50, "along the line at {BOLT_SPEED_PX_S} px a second: {b:?}");
    let mut flew = 0;
    while f.spells().first().is_some_and(|s| s.what == S_BOLT) {
        tick(&mut f, id, 0);
        flew += 1;
        assert!(flew < 60);
    }
    assert_eq!(health(&f, id), before - taken(&f, id, raw), "it hits her once");
    let far = (mx - x) / speed;
    assert!((flew - far).abs() <= 2, "after flying to her: {flew} ticks for {far}");
    let end = f.spells()[0];
    assert_eq!((end.what, end.left), (S_SPARK, SPARK_TICKS), "its end is shown where it struck");
    assert!(dist(end.x, end.y, x, y) <= px(BOLT.px) as i64);
    for _ in 0..SPARK_TICKS {
        tick(&mut f, id, 0);
    }
    assert!(f.spells().iter().all(|s| s.what != S_SPARK));
}

#[test]
fn a_hero_who_steps_off_the_line_is_missed_and_the_bolt_ends_at_its_reach() {
    let (mut f, id, x, _) = setup(4, 60);
    let y = f.heroes()[id as usize].y;
    let m = caster(&mut f, id, "censor", 45, 0, x + px(BOLT.near_px - 10), y);
    until_cast(&mut f, id, 1).expect("aims");
    let mx = f.monsters().x[m as usize];
    let before = health(&f, id);
    let mut seen_bolt = false;
    for _ in 0..BOLT.warn + 40 {
        // South, across the line.
        tick(&mut f, id, input(3, 0));
        seen_bolt |= f.spells().iter().any(|s| s.what == S_BOLT);
        if f.spells().iter().any(|s| s.what == S_SPARK) {
            break;
        }
    }
    assert!(seen_bolt);
    assert_eq!(health(&f, id), before, "the bolt passed where she had stood");
    let end = f.spells().iter().find(|s| s.what == S_SPARK).expect("it ends");
    assert!((mx - end.x - px(BOLT_REACH_PX)).abs() <= px(BOLT_SPEED_PX_S / TICK_HZ as i32 + 1), "at its reach: {end:?} from {mx} (her x {x})");
}

#[test]
fn an_aim_breaks_when_its_caster_dies_is_stunned_or_is_moved() {
    for how in 0..3 {
        let (mut f, id, x, y) = setup(4, 60);
        let m = caster(&mut f, id, "censor", 45, 0, x + px(BOLT.near_px - 10), y);
        until_cast(&mut f, id, 1).expect("aims");
        tick(&mut f, id, 0);
        assert_eq!(f.spells().len(), 1);
        match how {
            0 => f.remove_monster(m),
            1 => f.monsters_mut().stun[m as usize] = 10,
            _ => f.monsters_mut().x[m as usize] += px(AIM_SLIP_PX + 8),
        }
        tick(&mut f, id, 0);
        assert!(f.spells().is_empty(), "way {how}: the aim is gone");
        let before = health(&f, id);
        for _ in 0..BOLT.warn + 30 {
            tick(&mut f, id, 0);
            if !f.spells().is_empty() {
                break;
            }
        }
        assert_eq!(health(&f, id), before, "way {how}: no bolt came of it");
    }
}

#[test]
fn a_rune_is_laid_under_her_and_erupts_after_its_delay() {
    let (mut f, id, x, y) = setup(2, 60);
    let m = caster(&mut f, id, "bog hag", 30, ELITE, x + px(200), y);
    let raw = f.monsters().damage(m as usize) * RUNE.dmg_pct / 100;
    let s = until_cast(&mut f, id, 1).expect("a hag in reach lays a rune on her beat");
    assert_eq!((s.what, s.x, s.y, s.left, s.dmg), (S_RUNE, x, y, RUNE.warn, raw));
    f.remove_monster(m);
    // A second hero just outside the circle.
    let other = add(&mut f, &bare(1, 60), x + px(RUNE.px + 6), y);
    let (before, before2) = (health(&f, id), health(&f, other));
    for _ in 0..RUNE.warn - 1 {
        tick(&mut f, id, 0);
    }
    assert_eq!(health(&f, id), before, "nothing until it erupts");
    tick(&mut f, id, 0);
    assert_eq!(health(&f, id), before - taken(&f, id, raw), "everyone within {} px", RUNE.px);
    assert_eq!(health(&f, other), before2, "and no one outside");
    assert_eq!((f.spells()[0].what, f.spells()[0].left), (S_BLAST, BLAST_TICKS));
    let own = regen_over(&f, id, BLAST_TICKS as u32);
    for _ in 0..BLAST_TICKS {
        tick(&mut f, id, 0);
    }
    assert!(f.spells().is_empty());
    assert_eq!(health(&f, id), before - taken(&f, id, raw) + own, "the eruption strikes once (and she regains a little by herself)");
}

#[test]
fn nothing_below_level_4_casts_and_some_kinds_only_when_elite() {
    let cast_in = |field: u8, name: &str, level: u8, flags: u8, far: i32| -> bool {
        let (mut f, id, x, y) = setup(field, 60);
        guard(&mut f, id);
        caster(&mut f, id, name, level, flags, x + px(far), y);
        until_cast(&mut f, id, 1).is_some()
    };
    assert!(!cast_in(0, "bloated pilgrim", CAST_LEVEL_MIN - 1, 0, 150), "the outer ring of the first field is free of spells");
    assert!(cast_in(0, "bloated pilgrim", CAST_LEVEL_MIN, 0, 150));
    assert!(!cast_in(0, "penitent", 30, 0, 200), "a common penitent only spits");
    assert!(cast_in(0, "penitent", 30, ELITE, 200));
    assert!(cast_in(0, "penitent", 30, CHAMPION, 200));
    assert!(cast_in(0, "penitent", 30, RARE, 200));
    assert!(!cast_in(0, "bloated pilgrim", 30, 0, ACID.near_px + 6), "too far");
    assert!(!cast_in(0, "bloated pilgrim", 30, 0, ACID.min_px - 6), "too near to spit");
    // Every caster of the table casts its own spell, and a kind without one never does.
    for (k, row) in KINDS.iter().enumerate() {
        let (mut f, id, x, y) = setup(row.field, 60);
        guard(&mut f, id);
        if row.cast == CAST_NONE {
            f.place_monster(k as u8, 60, ELITE | CHAMPION, x + px(140), y).unwrap();
            assert!(until_cast(&mut f, id, 130).is_none(), "{} has no spell", row.name);
            continue;
        }
        caster(&mut f, id, row.name, 60, ELITE, x + px(140), y);
        let s = until_cast(&mut f, id, 1).unwrap_or_else(|| panic!("{} never cast", row.name));
        assert_eq!(s.what, [0, S_GLOB, S_AIM, S_RUNE, S_DRAW, S_DRAW, S_AXE, S_BOMB, S_CALL, S_FLINE, S_RAISE, S_PAIM][row.cast as usize], "{}", row.name);
    }
}

#[test]
fn a_hero_is_cast_at_once_a_second_at_most_however_many_casters() {
    let (mut f, id, x, y) = setup(0, 60);
    guard(&mut f, id);
    // Sixty spitters held in reach (put back every tick): the beat of one or another comes on most ticks.
    let spots: Vec<(u32, i32, i32)> = (0..60)
        .map(|k| {
            let (sx, sy) = (x + px(110 + 6 * (k % 10)), y + px(12 * (k / 10) - 30));
            (f.place_monster(kind("bloated pilgrim"), 30, 0, sx, sy).unwrap(), sx, sy)
        })
        .collect();
    let mut cast_at: Vec<u32> = Vec::new();
    for _ in 0..ACID.every * 2 {
        for &(m, sx, sy) in &spots {
            (f.monsters_mut().x[m as usize], f.monsters_mut().y[m as usize]) = (sx, sy);
        }
        tick(&mut f, id, 0);
        if f.spells().iter().any(|s| s.what == S_GLOB && s.left == s.total) {
            cast_at.push(f.tick());
        }
        assert!(f.spells().iter().filter(|s| s.what == S_GLOB && s.left == s.total).count() <= 1, "one at a time");
    }
    assert!(cast_at.windows(2).all(|w| w[1] - w[0] >= CAST_GAP as u32), "never two within the gap: {cast_at:?}");
    assert!(cast_at.len() >= 5, "and with sixty in reach the next comes as the gap ends: {cast_at:?}");
    assert!(cast_at.windows(2).any(|w| w[1] - w[0] == CAST_GAP as u32), "{cast_at:?}");
    // A second hero has her own gap: the spitters cast at both.
    let other = add(&mut f, &bare(1, 60), x + px(170), y);
    guard(&mut f, other);
    let mut at = [0u32; 2];
    for _ in 0..ACID.every {
        for &(m, sx, sy) in &spots {
            (f.monsters_mut().x[m as usize], f.monsters_mut().y[m as usize]) = (sx, sy);
        }
        f.hero_mut(other).charge = 0;
        tick(&mut f, id, 0);
        for s in f.spells().iter().filter(|s| s.what == S_GLOB && s.left == s.total) {
            at[(s.hero == other) as usize] += 1;
        }
    }
    assert!(at[0] + at[1] >= 3, "{at:?}");
}

#[test]
fn a_caster_in_a_quiet_zone_or_asleep_or_out_of_reach_does_not_cast() {
    let (mut f, id, x, y) = setup(0, 60);
    guard(&mut f, id);
    let far = mon(&mut f, kind("bloated pilgrim"), 30, x + px(ACID.near_px + 400), y);
    let held = mon(&mut f, kind("bloated pilgrim"), 30, x + px(120), y);
    for _ in 0..ACID.every {
        // Held as a sleeping camp's folk and a dormant rare are.
        f.monsters_mut().stun[held as usize] = 2;
        tick(&mut f, id, 0);
        assert!(f.spells().is_empty(), "tick {}", f.tick());
        if dist(f.monsters().x[far as usize], f.monsters().y[far as usize], x, y) <= px(ACID.near_px) as i64 {
            break;
        }
    }
}

#[test]
fn spells_are_saved_loaded_and_hashed() {
    let (mut f, id, x, y) = setup(4, 60);
    guard(&mut f, id);
    for k in 0..6 {
        f.place_monster(kind("censor"), 45, 0, x + px(176 + 4 * k), y + px(20 * k - 50)).unwrap();
        f.place_monster(kind("bloat"), 45, 0, x - px(150 + 4 * k), y + px(20 * k - 50)).unwrap();
    }
    let mut seen = std::collections::BTreeSet::new();
    for t in 0..130 {
        tick(&mut f, id, 0);
        seen.extend(f.spells().iter().map(|s| s.what));
        if t % 20 == 7 {
            let bytes = f.to_bytes();
            let mut g = Field::from_bytes(&bytes, 2).expect("a field with spells reads back");
            assert_eq!(g.spells(), f.spells());
            assert_eq!(g.hash(), f.hash());
            let mut h = Field::from_bytes(&bytes, 1).unwrap();
            for _ in 0..30 {
                g.step::<u16>(&[]);
                h.step::<u16>(&[]);
            }
            assert_eq!(g.hash(), h.hash(), "the same on one thread and two");
        }
    }
    for what in [S_GLOB, S_POOL, S_AIM, S_BOLT, S_SPARK] {
        assert!(seen.contains(&what), "stage {what} never seen: {seen:?}");
    }
}

#[test]
fn a_class_bot_is_pushed_out_of_a_rune_a_landing_glob_and_a_pool() {
    use realm_core::bots::nav::dodge;
    for (field, name, row) in [(2u8, "bog hag", RUNE), (0, "bloated pilgrim", ACID)] {
        let (mut f, id, x, y) = setup(field, 60);
        guard(&mut f, id);
        assert_eq!(dodge(&f, &f.heroes()[id as usize]), (0, 0), "{name}: nothing to leave yet");
        let m = caster(&mut f, id, name, 30, ELITE, x + px(150), y);
        until_cast(&mut f, id, 1).unwrap_or_else(|| panic!("{name} casts"));
        f.remove_monster(m);
        // It is aimed at where she stands; a step west of its centre she is pushed west, out of it.
        f.hero_mut(id).x = x - px(10);
        let (ax, ay) = dodge(&f, &f.heroes()[id as usize]);
        assert!(ax < 0 && ay == 0, "{name}: pushed {ax}, {ay}");
        // Outside the circle and the bots' margin she is left alone.
        f.hero_mut(id).x = x - px(row.px + 20);
        assert_eq!(dodge(&f, &f.heroes()[id as usize]), (0, 0), "{name}: outside");
        if row.name == "acid" {
            // And the pool it leaves is kept out of the same way.
            for _ in 0..row.warn + 1 {
                tick(&mut f, id, 0);
            }
            assert_eq!(f.spells()[0].what, S_POOL);
            f.hero_mut(id).x = x + px(12);
            let (ax, _) = dodge(&f, &f.heroes()[id as usize]);
            assert!(ax > 0, "pushed east out of the pool: {ax}");
        }
    }
}
