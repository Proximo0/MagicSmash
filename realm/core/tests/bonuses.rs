//! The bonuses the gems in a hero's gear add (rules section 2, `Sheet::bonus`), one test each: what the number
//! does in the field, its cap, and how gear above a field's ceiling scales it down. Until 12 Dec 2026 these effects
//! came from the deck's cards; a hero now brings them in her gear.
mod common;
use common::*;

const DROWNED_K: u8 = 13;

/// A KNIGHT of class level `level` alone on a quiet field with `value` of `bonus`; her mods without and with it.
fn with(level: u8, bonus: usize, value: u16) -> (Field, u16, Mods, Mods) {
    let mut f = quiet(2);
    let (x, y) = spot(&f, 24);
    let plain = add(&mut f, &bare(KNIGHT, level), x + px(400), y);
    let mut s = bare(KNIGHT, level);
    s.bonus[bonus] = value;
    let id = add(&mut f, &s, x, y);
    idle(&mut f, 1);
    let (base, m) = (*f.mods(plain).unwrap(), *f.mods(id).unwrap());
    f.leave(plain);
    (f, id, base, m)
}

/// Puts a monster back in place, stunned, with plenty of health (the knight's CLEAVE pushes).
fn pin(f: &mut Field, k: u32, x: i32, y: i32) {
    let m = f.monsters_mut();
    m.hp[k as usize] = 1_000_000;
    m.stun[k as usize] = 250;
    m.x[k as usize] = x;
    m.y[k as usize] = y;
}

fn at(f: &Field, id: u16) -> (i32, i32) {
    (f.heroes()[id as usize].x, f.heroes()[id as usize].y)
}

#[test]
fn crit_chance_doubles_that_share_of_hits() {
    let (mut f, id, b, m) = with(10, B_CRIT, 10);
    assert_eq!((b.crit_chance, m.crit_chance), (0, 10));
    let (x, y) = at(&f, id);
    let k = mon(&mut f, DROWNED_K, 60, x + px(30), y);
    let mut lost = Vec::new();
    let mut crits = Vec::new();
    for _ in 0..1000 {
        pin(&mut f, k, x + px(30), y);
        f.hero_mut(id).charge = 1_000_000;
        f.step::<u16>(&[]);
        lost.push(1_000_000 - f.monsters().hp[k as usize]);
        crits.push(f.crits().to_vec());
    }
    let base = *lost.iter().min().unwrap();
    let doubles = lost.iter().filter(|&&l| l == base * 2).count();
    assert!(lost.iter().all(|&l| l == base || l == base * 2), "a hit is plain or double");
    assert!((60..=140).contains(&doubles), "{doubles} doubles of 1000 at 10%");
    // The clients are told which blows were doubled (their damage numbers), and by whom.
    for (l, c) in lost.iter().zip(&crits) {
        let told = if *l == base * 2 { vec![(k, id)] } else { Vec::new() };
        assert_eq!(*c, told, "a doubled blow is listed as a crit, a plain one is not");
    }
}

#[test]
fn life_steal_heals_a_share_of_damage_dealt_at_most_2_percent_of_health_a_second() {
    // 15 tenths: one and a half percent of the damage she deals.
    let (mut f, id, b, m) = with(10, B_LEECH, 15);
    assert_eq!((b.leech_tenths, m.leech_tenths), (0, 15));
    let (x, y) = at(&f, id);
    let k = mon(&mut f, DROWNED_K, 60, x + px(30), y);
    let max = f.heroes()[id as usize].max_health;
    guard(&mut f, id);
    // One blow: the share of what it dealt, to the point (the fraction is carried, not lost).
    // (Her own 1% a second is counted apart in both halves: `regen_over`.)
    f.hero_mut(id).health = 1;
    pin(&mut f, k, x + px(30), y);
    f.hero_mut(id).charge = 1_000_000;
    let own = regen_over(&f, id, 1);
    f.step::<u16>(&[]);
    let dealt = 1_000_000 - f.monsters().hp[k as usize];
    let h = &f.heroes()[id as usize];
    assert!(dealt > 0);
    assert_eq!((h.health - 1 - own, h.leech_carry), (dealt * 15 / 1000, dealt * 15 % 1000));
    // A second of blows as fast as she can strike: never more than the cap.
    f.hero_mut(id).health = 1;
    f.hero_mut(id).sheet.bonus[B_LEECH] = 50;
    f.hero_mut(id).bonus[B_LEECH] = 50;
    // The budget starts over in the step whose tick is a whole second: begin with that step.
    while (f.tick() + 1) % LEECH_EVERY != 0 {
        idle(&mut f, 1);
    }
    f.hero_mut(id).health = 1;
    let h0 = f.heroes()[id as usize].health;
    let own = regen_over(&f, id, TICK_HZ);
    assert_eq!(own, max * HERO_REGEN_TENTHS / 1000);
    for _ in 0..TICK_HZ {
        pin(&mut f, k, x + px(30), y);
        f.hero_mut(id).charge = 1_000_000;
        f.step::<u16>(&[]);
    }
    let healed = f.heroes()[id as usize].health - h0 - own;
    assert_eq!(healed, max * LEECH_CAP_PCT / 100, "the cap of a second, of {max}");
}

#[test]
fn area_makes_her_attacks_and_zones_larger() {
    let (mut f, id, b, m) = with(10, B_AREA, 25);
    assert_eq!((b.size_pct, m.size_pct), (100, 125));
    // CLEAVE reaches 72 px: a monster at 85 px is struck only with the larger arc (90 px).
    let (x, y) = at(&f, id);
    let k = mon(&mut f, DROWNED_K, 60, x + px(85), y);
    pin(&mut f, k, x + px(85), y);
    f.hero_mut(id).charge = 1_000_000;
    f.step::<u16>(&[]);
    assert!(f.monsters().hp[k as usize] < 1_000_000, "struck at 85 px");
    let (mut g, plain, _, _) = with(10, B_AREA, 0);
    let (x, y) = at(&g, plain);
    let k = mon(&mut g, DROWNED_K, 60, x + px(85), y);
    pin(&mut g, k, x + px(85), y);
    g.hero_mut(plain).charge = 1_000_000;
    g.step::<u16>(&[]);
    assert_eq!(g.monsters().hp[k as usize], 1_000_000, "out of a plain CLEAVE's reach");
}

#[test]
fn cooldown_makes_her_skills_ready_sooner() {
    let (mut f, id, b, m) = with(10, B_COOLDOWN, 20);
    assert_eq!((b.cdr_pct, m.cdr_pct), (0, 20));
    let mut inputs = vec![0u16; f.heroes().len()];
    inputs[id as usize] = IN_SKILL1;
    f.step(&inputs);
    assert_eq!(f.heroes()[id as usize].cooldowns[0], SKILLS[S_CHARGE as usize].cooldown * 80 / 100);
    // The MAGE's own 15% and her gems' add up, and all of it stops at `MAX_CDR_PCT`.
    let mut g = quiet(2);
    let (x, y) = spot(&g, 24);
    let mut s = bare(MAGE, 10);
    s.bonus[B_COOLDOWN] = 50;
    let mage = add(&mut g, &s, x, y);
    idle(&mut g, 1);
    assert_eq!(g.mods(mage).unwrap().cdr_pct, MAX_CDR_PCT.min(15 + 50));
}

#[test]
fn elite_damage_adds_to_blows_on_elites_and_champions_only() {
    let (mut f, id, _, m) = with(10, B_SLAYER, 15);
    assert_eq!(m.elite_pct, 15);
    let (x, y) = at(&f, id);
    let a = f.place_monster(DROWNED_K, 60, ELITE, x + px(30), y).unwrap();
    let c = f.place_monster(DROWNED_K, 60, CHAMPION, x + px(30), y - px(2)).unwrap();
    let b = mon(&mut f, DROWNED_K, 60, x + px(30), y + px(2));
    for k in [a, b, c] {
        pin(&mut f, k, x + px(30), y);
    }
    f.hero_mut(id).charge = 1_000_000;
    f.step::<u16>(&[]);
    let lost = |k: u32| 1_000_000 - f.monsters().hp[k as usize];
    assert_eq!((lost(a), lost(c)), (lost(b) * 115 / 100, lost(b) * 115 / 100));
}

#[test]
fn thorns_return_a_share_of_a_contact_blow() {
    let (mut f, id, b, m) = with(10, B_THORNS, 20);
    assert_eq!((b.reflect_pct, m.reflect_pct), (0, 20));
    let (x, y) = at(&f, id);
    let k = mon(&mut f, DROWNED_K, 60, x + px(10), y);
    let raw = f.monsters().damage(k as usize);
    for _ in 0..CONTACT_EVERY {
        f.hero_mut(id).charge = 0;
        let before = f.monsters().hp[k as usize];
        f.step::<u16>(&[]);
        if f.heroes()[id as usize].hurt {
            assert_eq!(before - f.monsters().hp[k as usize], raw * 20 / 100);
            return;
        }
    }
    panic!("no contact");
}

#[test]
fn health_regen_regains_tenths_of_a_percent_a_second() {
    let (mut f, id, b, m) = with(10, B_REGEN, 5);
    assert_eq!(m.regen_tenths - b.regen_tenths, 5);
    assert_eq!(b.regen_tenths, HERO_REGEN_TENTHS, "what every hero regains by herself; her gear adds to it");
    let max = f.heroes()[id as usize].max_health;
    f.hero_mut(id).health = max / 2;
    f.hero_mut(id).regen = 0;
    idle(&mut f, TICK_HZ);
    assert_eq!(f.heroes()[id as usize].health, max / 2 + max * (HERO_REGEN_TENTHS + 5) / 1000);
    // Never past full health.
    f.hero_mut(id).health = max;
    idle(&mut f, TICK_HZ);
    assert_eq!(f.heroes()[id as usize].health, max);
}

#[test]
fn xp_gain_adds_to_the_class_xp_of_a_kill() {
    let (mut f, id, b, m) = with(10, B_XP, 8);
    assert_eq!(m.xp_pct - b.xp_pct, 8);
    let (x, y) = at(&f, id);
    // Her own level: full class XP (the level-gap slope is its own test).
    let k = mon(&mut f, DROWNED_K, 10, x + px(20), y);
    let xp = f.monsters().xp(k as usize);
    f.monsters_mut().hp[k as usize] = 1;
    f.hero_mut(id).active = f.tick();
    let c0 = f.heroes()[id as usize].class_xp;
    f.hero_mut(id).charge = 1_000_000;
    f.step::<u16>(&[]);
    let race = RACES[f.heroes()[id as usize].race as usize].class_xp_pct;
    assert_eq!(f.heroes()[id as usize].class_xp - c0, xp * m.xp_pct / 100 * race / 100);
}

#[test]
fn gather_speed_adds_to_her_skills_percent_at_a_node() {
    assert_eq!(node_work_at(NODE_VEIN, 1, 0), NODE_WORK[0]);
    assert_eq!(node_work_at(NODE_VEIN, 1, 50), NODE_WORK[0] * 100 / 150);
    assert_eq!(node_work_at(NODE_VEIN, 51, 50), NODE_WORK[0] / 2, "50 levels and 50% of gems: twice as fast");
    let mut f = quiet(2);
    let k = f.nodes().position(|n| n.1 == NODE_VEIN).expect("a vein");
    let (x, y) = f.nodes().nth(k).unwrap().0;
    let mut s = bare(KNIGHT, 30);
    s.bonus[B_GATHER_SPEED] = 50;
    let me = add(&mut f, &s, x, y);
    guard(&mut f, me);
    assert_eq!(f.node_need(NODE_VEIN, me), NODE_WORK[0] * 100 / 150);
    let mut ticks = 0;
    while !f.events().iter().any(|e| matches!(e, Event::Gather { state: GATHER_DONE, .. })) && ticks < NODE_WORK[0] + 5 {
        let mut inputs = vec![0u16; f.heroes().len()];
        inputs[me as usize] = IN_INTERACT;
        f.step(&inputs);
        ticks += 1;
    }
    assert_eq!(ticks, NODE_WORK[0] * 100 / 150, "the vein took two thirds of its time");
}

#[test]
fn every_bonus_stops_at_its_cap_and_scales_down_with_gear_above_the_ceiling() {
    // Far past every cap: the field counts the cap.
    let mut s = bare(KNIGHT, 30);
    s.bonus = [u16::MAX; NBONUS];
    let top = FIELDS[2].top;
    let got = s.bonus_top(top);
    for b in 0..NBONUS {
        assert_eq!(got[b], BONUSES[b].cap, "{}", BONUSES[b].name);
        assert_eq!(capped(b, 1), 1);
    }
    let mut f = quiet(2);
    let (x, y) = spot(&f, 24);
    let id = add(&mut f, &s, x, y);
    idle(&mut f, 1);
    let m = f.mods(id).unwrap();
    assert_eq!((m.crit_chance, m.leech_tenths, m.size_pct, m.reflect_pct), (50, 50, 200, 300));
    assert_eq!(m.regen_tenths, HERO_REGEN_TENTHS + 30, "her gems' 3% on top of every hero's own");
    assert_eq!(m.cdr_pct, 50u32.min(MAX_CDR_PCT));
    // A level-60 hero in level-60 gear on THE FOOL'S ROAD (ceiling 12): her gems count as her gear's lines do,
    // `1 + 12 / 4` of `1 + 60 / 4`.
    let mut v = bare(KNIGHT, 60);
    v.gear_level = 60;
    v.gear = [32; 6];
    v.bonus[B_CRIT] = 32;
    v.bonus[B_THORNS] = 160;
    let road_top = FIELDS[0].top;
    assert_eq!(v.counted_level_top(road_top), road_top + CEILING_ABOVE_TOP);
    let (num, den) = (line_points(road_top + CEILING_ABOVE_TOP), line_points(60));
    assert_eq!((num, den), (4, 16));
    let b = v.bonus_top(road_top);
    assert_eq!((b[B_CRIT], b[B_THORNS]), (8, 40));
    assert_eq!(v.stats_top(road_top)[MIGHT] - RACES[HUMAN as usize].stats[MIGHT], 8, "the same scale as her gear's points");
    // In a field of her level nothing is scaled.
    assert_eq!(v.bonus_top(FIELDS[5].top)[B_CRIT], 32);
}

/// A bench hero (the gates' and the bots' sheet) wears no gems: what the tests measure is a hero without them.
#[test]
fn the_bench_sheet_has_no_gems() {
    for class in 0..6u8 {
        for level in [1u8, 10, 30, 60] {
            assert_eq!(Sheet::bench(class, HUMAN, level).bonus, [0; NBONUS]);
        }
    }
}
