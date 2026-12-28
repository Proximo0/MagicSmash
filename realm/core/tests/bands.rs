//! The bands (rules 4, the bands): their table against the contract, a band on each hero's beat only where the
//! ground is of its level, the distance kept and the wait, and one test per missile (arrow, volley, axe, bomb,
//! wisp, fire line), each warned before it strikes.
mod common;
use common::*;

fn contract() -> String {
    std::fs::read_to_string(concat!(env!("CARGO_MANIFEST_DIR"), "/../../docs/realm/rules.md")).expect("docs/realm/rules.md")
}

/// A quiet field with one hero of `level` on open ground near the heart, the flow built round her.
fn setup(field: u8, level: u8) -> (Field, u16, i32, i32) {
    let mut f = quiet(field);
    let (x, y) = [40, 30, 24, 18, 14, 12, 10].into_iter().find_map(|cells| try_spot(&f, cells)).expect("open ground");
    let id = add(&mut f, &bare(1, level), x, y);
    warm(&mut f);
    (f, id, x, y)
}

/// A tick with her weapon held (she never fires).
fn tick(f: &mut Field, id: u16) {
    f.hero_mut(id).charge = 0;
    f.step(&[0u16]);
}

/// A caster of `name` placed at (x, y) one tick before its beat; its slot.
fn caster(f: &mut Field, id: u16, name: &str, flags: u8, x: i32, y: i32) -> u32 {
    let slot = f.monsters().hp.iter().filter(|&&hp| hp > 0).count() as u32;
    let every = SPELLS[KINDS[kind(name) as usize].cast as usize].every;
    while (f.tick() + 1 + slot) % every != 0 {
        tick(f, id);
    }
    let got = f.place_monster(kind(name), 30, flags, x, y).expect("room");
    assert_eq!(got, slot);
    got
}

/// Steps until a spell of stage `what` is about (at most `ticks`); it.
fn until(f: &mut Field, id: u16, what: u8, ticks: u32) -> Option<Spell> {
    for _ in 0..ticks {
        tick(f, id);
        if let Some(s) = f.spells().iter().find(|s| s.what == what) {
            return Some(*s);
        }
    }
    None
}

fn health(f: &Field, id: u16) -> u32 {
    f.heroes()[id as usize].health
}

#[test]
fn the_band_table_matches_the_contract() {
    let doc = contract();
    let lines: Vec<&str> = doc.lines().collect();
    let at = lines.iter().position(|l| l.starts_with("| Field | Band kind | Behaviour")).expect("the band table");
    let rows: Vec<Vec<&str>> = lines[at + 2..].iter().take_while(|l| l.starts_with('|')).map(|l| l.trim_matches('|').split('|').map(str::trim).collect()).collect();
    assert_eq!(rows.len(), BAND_ROWS.len());
    assert_eq!(KINDS.len(), BAND_FIRST as usize + BAND_ROWS.len());
    let mut fields = Vec::new();
    for (k, (r, b)) in rows.iter().zip(BAND_ROWS.iter()).enumerate() {
        assert_eq!(b.kind as usize, BAND_FIRST as usize + k);
        let kind = &KINDS[b.kind as usize];
        assert_eq!(r[1], kind.name);
        let n: Vec<i64> = r[7..12].iter().map(|c| c.parse().unwrap()).collect();
        assert_eq!(n, vec![b.pack as i64, (b.every / TICK_HZ) as i64, b.level_min as i64, b.stand_px as i64, b.wake_px as i64], "{}", kind.name);
        assert!(kind.cast >= CAST_ARROW && !kind.cast_elites, "{}: every one of a band casts a missile of its own", kind.name);
        assert!(FIELDS.iter().all(|f| b.kind < f.first_kind || b.kind >= f.first_kind + f.kind_count), "no field's run holds it");
        assert!(VAULTS.iter().all(|v| b.kind < v.first_kind || b.kind >= v.first_kind + v.kind_count));
        fields.push(kind.field);
    }
    assert_eq!(fields, vec![0, 1, 2, 3, 4, 5, 3, 2], "a band to a field, then a second for the peaks and the marsh");
    let casts: Vec<u8> = BAND_ROWS.iter().map(|b| KINDS[b.kind as usize].cast).collect();
    assert_eq!(casts, vec![CAST_ARROW, CAST_VOLLEY, CAST_AXE, CAST_BOMB, CAST_WISP, CAST_FIRE, CAST_SHARDS, CAST_POISON]);
    let flat: String = doc.split_whitespace().collect::<Vec<_>>().join(" ");
    for words in [
        format!("({ARROW_SPEED_PX_S} px/s, {ARROW_REACH_PX} px far)"),
        format!("looses {VOLLEY_ARROWS} arrows {VOLLEY_SPREAD_DEG} degrees apart ({VOLLEY_ELITE_ARROWS} for an elite"),
        format!("where it lies {FUSE_TICKS} ticks with its fuse burning"),
        format!("each flies {WISP_SPEED_PX_S} px/s, turns at most {WISP_TURN_DEG} degrees a tick"),
        format!("fades after {} s", WISP_LIFE as u32 / TICK_HZ),
        format!("{FIRE_LINE_PX} px long"),
        format!("{FIRE_GAP_PX} px apart, a point every {FIRE_STEP_TICKS} ticks"),
        format!("flings {SHARDS} shards {SHARD_SPREAD_DEG} degrees apart ({SHARDS_ELITE} for an elite"),
        format!("each {SHARD_SPEED_PX_S} px/s, {SHARD_REACH_PX} px far"),
        format!("({POISON_SPEED_PX_S} px/s, {POISON_REACH_PX} px far)"),
        format!("for {}% of the doctor's blow", SPELLS[CAST_POISON as usize].dmg_pct),
        format!("poisoned {} s: bitten every {POISON_BITE_EVERY} ticks for {POISON_BITE_PCT}% of the bolt's blow", POISON_TICKS as u32 / TICK_HZ),
    ] {
        assert!(flat.contains(&words), "the contract does not say: {words}");
    }
}

#[test]
fn an_archer_draws_along_a_line_then_its_arrow_flies_and_strikes_the_first_hero() {
    let (mut f, id, x, y) = setup(0, 60);
    let m = caster(&mut f, id, "skeleton archer", 0, x + px(160), y);
    let row = SPELLS[CAST_ARROW as usize];
    let draw = until(&mut f, id, S_DRAW, 2).expect("an archer in reach draws on its beat");
    assert_eq!((draw.left, draw.who, draw.hero), (row.warn, m, id));
    assert!(draw.tx < x, "the line runs on past her");
    let mx = f.monsters().x[m as usize];
    let before = health(&f, id);
    let arrow = until(&mut f, id, S_ARROW, row.warn as u32 + 1).expect("loosed when the draw ends");
    assert_eq!(f.monsters().x[m as usize], mx, "it stood still while it drew");
    assert!(arrow.tx < 0 && arrow.ty == 0, "down the line, toward her");
    for _ in 0..20 {
        tick(&mut f, id);
    }
    assert!(health(&f, id) < before, "the arrow struck her");
    assert!(f.spells().iter().all(|s| s.what != S_ARROW && s.what != S_THUD), "one that strikes ends there");
}

#[test]
fn a_blow_that_moves_a_drawing_archer_breaks_the_draw() {
    let (mut f, id, x, y) = setup(0, 60);
    let m = caster(&mut f, id, "skeleton archer", 0, x + px(160), y);
    until(&mut f, id, S_DRAW, 2).expect("a draw");
    f.monsters_mut().stun[m as usize] = 5;
    tick(&mut f, id);
    assert!(f.spells().iter().all(|s| s.what != S_DRAW), "stunned, the draw is lost");
    for _ in 0..30 {
        tick(&mut f, id);
        assert!(f.spells().iter().all(|s| s.what != S_ARROW), "and no arrow follows it");
    }
}

#[test]
fn a_brigand_looses_a_fan_and_an_elite_brigand_a_wider_one() {
    for (flags, n) in [(0u8, VOLLEY_ARROWS), (ELITE, VOLLEY_ELITE_ARROWS)] {
        let (mut f, id, x, y) = setup(1, 60);
        caster(&mut f, id, "brigand", flags, x + px(140), y);
        let warn = SPELLS[CAST_VOLLEY as usize].warn as u32;
        until(&mut f, id, S_DRAW, 2).expect("a brigand draws");
        until(&mut f, id, S_ARROW, warn + 1).expect("then looses");
        let arrows: Vec<Spell> = f.spells().iter().filter(|s| s.what == S_ARROW).copied().collect();
        assert_eq!(arrows.len() as i32, n);
        let mut ys: Vec<i32> = arrows.iter().map(|a| a.ty).collect();
        ys.sort_unstable();
        ys.dedup();
        assert_eq!(ys.len() as i32, n, "each its own way: {ys:?}");
    }
}

#[test]
fn an_axe_and_a_bomb_mark_where_they_land_and_strike_only_there() {
    for (name, what, warn) in [("bog reaver", S_AXE, SPELLS[CAST_AXE as usize].warn as u32), ("goblin sapper", S_BOMB, (SPELLS[CAST_BOMB as usize].warn + FUSE_TICKS) as u32)] {
        let (mut f, id, x, y) = setup(if what == S_AXE { 2 } else { 3 }, 60);
        let m = caster(&mut f, id, name, 0, x + px(150), y);
        let s = until(&mut f, id, what, 2).expect("thrown on its beat");
        assert_eq!((s.tx, s.ty), (x, y), "{name}: at where she stood");
        assert_eq!(s.danger().map(|d| (d.0, d.1)), Some((x, y)), "{name}: the bots see the mark");
        f.remove_monster(m);
        // She steps out of the mark: it lands on nothing.
        let away = (x - px(120), y);
        f.hero_mut(id).x = away.0;
        f.hero_mut(id).y = away.1;
        let before = health(&f, id);
        for _ in 0..warn + 2 {
            tick(&mut f, id);
        }
        assert!(health(&f, id) >= before, "{name}: out of the mark, unhurt");
        // Thrown again with her standing in it: struck.
        let (mut g, id2, x2, y2) = setup(if what == S_AXE { 2 } else { 3 }, 60);
        let m2 = caster(&mut g, id2, name, 0, x2 + px(150), y2);
        until(&mut g, id2, what, 2).expect("thrown");
        g.remove_monster(m2);
        let before = health(&g, id2);
        for _ in 0..warn + 2 {
            tick(&mut g, id2);
        }
        assert!(health(&g, id2) < before, "{name}: in the mark, struck");
    }
}

#[test]
fn a_lantern_monk_calls_wisps_that_turn_after_her() {
    let (mut f, id, x, y) = setup(4, 60);
    caster(&mut f, id, "lantern monk", 0, x + px(150), y);
    until(&mut f, id, S_CALL, 2).expect("a monk calls on its beat");
    until(&mut f, id, S_WISP, SPELLS[CAST_WISP as usize].warn as u32 + 1).expect("then sends");
    let wisps: Vec<Spell> = f.spells().iter().filter(|s| s.what == S_WISP).copied().collect();
    assert_eq!(wisps.len() as i32, WISPS);
    assert!(wisps[0].ty.signum() == -wisps[1].ty.signum() && wisps[0].ty != 0, "out to either side");
    let before = health(&f, id);
    let mut low = before;
    for _ in 0..WISP_LIFE as u32 {
        tick(&mut f, id);
        low = low.min(health(&f, id));
    }
    assert!(low < before, "a wisp turned in and found her");
}

#[test]
fn a_fire_line_glows_then_bursts_along_the_ground_point_by_point() {
    let (mut f, id, x, y) = setup(5, 60);
    caster(&mut f, id, "ash colossus", 0, x + px(150), y);
    let line = until(&mut f, id, S_FLINE, 2).expect("a colossus raises fire on its beat");
    let len = dist(line.x, line.y, line.tx, line.ty) / SUB as i64;
    assert!(len <= FIRE_LINE_PX as i64 && line.tx < x, "through her and past her ({len} px)");
    // The colossus stands while it raises the fire (taken away, the fire would break with it).
    let before = health(&f, id);
    for _ in 0..SPELLS[CAST_FIRE as usize].warn {
        tick(&mut f, id);
    }
    assert!(health(&f, id) >= before - regen_over(&f, id, 0), "nothing while it glows");
    let flame = until(&mut f, id, S_FLAME, 2).expect("then it runs");
    assert!(flame.left > FIRE_TAIL_TICKS);
    for _ in 0..flame.left {
        tick(&mut f, id);
    }
    assert!(health(&f, id) < before, "the fire reached where she stood");
}

#[test]
fn a_band_comes_on_her_beat_only_where_the_ground_is_of_its_level() {
    // THE FOOL'S ROAD's archers: never round a hero on the outer ring, where a new hero learns.
    let row = BAND_ROWS[0];
    let beat = (1..=row.every).find(|t| t % row.every == 0).unwrap();
    for (ring_px, comes) in [(7_800, false), (3_000, true)] {
        let mut f = Field::open(0, 11, Config { monsters: 2_048, threads: 1 });
        let id = add(&mut f, &Sheet::bench(1, HUMAN, 60), FIELD / 2 + px(ring_px), FIELD / 2);
        f.hero_mut(id).max_health = 100_000_000;
        f.hero_mut(id).health = 100_000_000;
        let mut seen = 0;
        for t in 0..beat + 2 {
            f.step(&[input(1 + (t / 10 % 8) as u8, 0)]);
            let m = f.monsters();
            seen = seen.max((0..m.len()).filter(|&i| m.hp[i] > 0 && m.kind[i] == row.kind).count());
        }
        assert_eq!(seen > 0, comes, "{ring_px} px out: level {}", f.monsters().level.iter().max().unwrap());
    }
}

#[test]
fn a_brigand_waits_until_a_hero_is_near_and_an_archer_keeps_its_distance() {
    let (mut f, id, x, y) = setup(1, 60);
    let far = f.place_monster(kind("brigand"), 30, 0, x + px(400), y).unwrap() as usize;
    for _ in 0..40 {
        tick(&mut f, id);
    }
    assert_eq!(f.monsters().x[far], x + px(400), "lying in wait");
    f.hero_mut(id).x = x + px(400 - BAND_ROWS[1].wake_px + 30);
    warm(&mut f);
    for _ in 0..10 {
        tick(&mut f, id);
    }
    assert_ne!(f.monsters().x[far], x + px(400), "she came near: it moves");
    let (mut g, id2, x2, y2) = setup(0, 60);
    let a = g.place_monster(kind("skeleton archer"), 30, 0, x2 + px(400), y2).unwrap() as usize;
    for _ in 0..400 {
        tick(&mut g, id2);
    }
    let d = dist(g.monsters().x[a], g.monsters().y[a], x2, y2) / SUB as i64;
    assert!(d >= (BAND_ROWS[0].stand_px - 2) as i64 && d <= BAND_ROWS[0].stand_px as i64 + 20, "it stops near {} px: {d}", BAND_ROWS[0].stand_px);
}

#[test]
fn bands_are_the_same_on_every_machine_and_after_a_save() {
    let row = BAND_ROWS[3];
    let (mut a, mut b) = (Field::open(3, 5, Config { monsters: 4096, threads: 1 }), Field::open(3, 5, Config { monsters: 4096, threads: 3 }));
    for f in [&mut a, &mut b] {
        let id = add(f, &Sheet::bench(1, HUMAN, 60), FIELD / 2 + px(2_000), FIELD / 2);
        f.hero_mut(id).max_health = 100_000_000;
        f.hero_mut(id).health = 100_000_000;
    }
    let walk = |f: &mut Field| {
        let t = f.tick();
        f.step(&[input(1 + (t / 10 % 8) as u8, 0)]);
    };
    for _ in 0..row.every - 3 {
        walk(&mut a);
        walk(&mut b);
    }
    assert_eq!(a.hash(), b.hash());
    let mut c = Field::from_bytes(&a.to_bytes(), 1).expect("its own bytes");
    for _ in 0..200 {
        walk(&mut a);
        walk(&mut b);
        walk(&mut c);
        assert_eq!(a.hash(), b.hash());
        assert_eq!(a.hash(), c.hash());
    }
    let m = a.monsters();
    assert!((0..m.len()).any(|i| m.hp[i] > 0 && m.kind[i] == row.kind), "the sappers came");
}

#[test]
fn every_field_has_its_band_and_it_comes_for_a_walking_hero() {
    for (k, row) in BAND_ROWS.iter().enumerate() {
        let field = KINDS[row.kind as usize].field;
        assert_eq!(field, [0, 1, 2, 3, 4, 5, 3, 2][k]);
        let own = |kd: u8| kd < BAND_FIRST || BAND_ROWS.iter().any(|b| b.kind == kd && KINDS[kd as usize].field == field);
        let mut f = Field::open(field, 21, Config { monsters: 2_048, threads: 1 });
        // The middle of the field: level enough everywhere for every band.
        let id = add(&mut f, &Sheet::bench(1, HUMAN, 60), FIELD / 2 + px(2_500), FIELD / 2);
        f.hero_mut(id).max_health = 100_000_000;
        f.hero_mut(id).health = 100_000_000;
        let mut seen = 0;
        for t in 0..row.every + 2 {
            f.step(&[input(1 + (t / 10 % 8) as u8, 0)]);
            let m = f.monsters();
            seen = seen.max((0..m.len()).filter(|&i| m.hp[i] > 0 && m.kind[i] == row.kind).count());
            assert!((0..m.len()).all(|i| m.hp[i] == 0 || own(m.kind[i])), "only the field's own bands");
        }
        let want = row.pack as usize * KINDS[row.kind as usize].clutch as usize;
        assert!(seen >= 1 && seen <= want, "{}: {seen} of a pack of {want}", KINDS[row.kind as usize].name);
    }
}

#[test]
fn a_wraith_raises_its_shards_then_flings_a_fan_that_breaks_on_the_first_hero() {
    let (mut f, id, x, y) = setup(3, 60);
    let m = caster(&mut f, id, "bone wraith", 0, x + px(150), y);
    let row = SPELLS[CAST_SHARDS as usize];
    let raise = until(&mut f, id, S_RAISE, 2).expect("a wraith in reach raises its shards on its beat");
    assert_eq!((raise.left, raise.who, raise.hero), (row.warn, m, id));
    assert!(raise.tx < x, "the fan runs on past her");
    let mx = f.monsters().x[m as usize];
    let before = health(&f, id);
    until(&mut f, id, S_SHARD, row.warn as u32 + 1).expect("flung when the raise ends");
    assert_eq!(f.monsters().x[m as usize], mx, "it stood still while it raised them");
    let fan: Vec<Spell> = f.spells().iter().filter(|s| s.what == S_SHARD).copied().collect();
    assert_eq!(fan.len(), SHARDS as usize, "a fan of {SHARDS}");
    assert!(fan.iter().all(|s| s.tx < 0), "all of them toward her");
    assert!(fan.iter().any(|s| s.ty > 0) && fan.iter().any(|s| s.ty < 0), "spread either side of the middle");
    // The lowest she fell to (a KNIGHT's guard and her regeneration can win the blow back within the 30 ticks).
    let mut low = before;
    for _ in 0..30 {
        tick(&mut f, id);
        low = low.min(health(&f, id));
    }
    assert!(low < before, "the middle shard struck her");
}

#[test]
fn an_elite_wraith_flings_more_shards() {
    let (mut f, id, x, y) = setup(3, 60);
    caster(&mut f, id, "bone wraith", ELITE, x - px(150), y);
    until(&mut f, id, S_SHARD, 40).expect("flung");
    assert_eq!(f.spells().iter().filter(|s| s.what == S_SHARD).count(), SHARDS_ELITE as usize);
}

#[test]
fn a_poison_bolt_strikes_then_its_venom_goes_with_her_and_bites_until_it_runs_out() {
    let (mut f, id, x, y) = setup(2, 60);
    let m = caster(&mut f, id, "plague doctor", 0, x + px(150), y);
    let row = SPELLS[CAST_POISON as usize];
    let aim = until(&mut f, id, S_PAIM, 2).expect("a plague doctor in reach aims on its beat");
    assert_eq!((aim.left, aim.who, aim.hero), (row.warn, m, id));
    let mx = f.monsters().x[m as usize];
    let bolt = until(&mut f, id, S_PBOLT, row.warn as u32 + 1).expect("loosed when the aim ends");
    assert_eq!(f.monsters().x[m as usize], mx, "it stood still while it aimed");
    assert!(bolt.tx < 0 && bolt.ty == 0, "toward her");
    let before = health(&f, id);
    let venom = until(&mut f, id, S_VENOM, 40).expect("the bolt struck and poisoned her");
    let struck = health(&f, id);
    assert!(struck < before, "the bolt's blow");
    assert_eq!((venom.hero, venom.left, venom.dmg), (id, POISON_TICKS, (bolt.dmg as i64 * POISON_BITE_PCT / 100).max(1) as u32));
    assert!(f.spells().iter().all(|s| s.what != S_PBOLT), "the bolt ends where it struck");
    // She walks away: it goes with her and keeps biting.
    let mut bites = 0;
    let mut last = struck;
    for t in 0..POISON_TICKS as u32 + 2 {
        f.hero_mut(id).charge = 0;
        f.step(&[input(5, 0)]);
        let h = health(&f, id);
        if h < last {
            bites += 1;
        }
        last = h;
        if let Some(v) = f.spells().iter().find(|s| s.what == S_VENOM) {
            let hh = &f.heroes()[id as usize];
            assert_eq!((v.x, v.y), (hh.x, hh.y), "tick {t}: it goes with her");
        }
        // Keep the doctor from loosing another while the poison runs.
        f.monsters_mut().stun[m as usize] = 5;
    }
    assert_eq!(bites, (POISON_TICKS / POISON_BITE_EVERY) as i32, "a bite every {POISON_BITE_EVERY} ticks");
    assert!(f.spells().iter().all(|s| s.what != S_VENOM), "it ran out");
}

#[test]
fn a_second_poison_bolt_starts_her_poison_over_and_never_stacks() {
    let (mut f, id, x, y) = setup(2, 60);
    caster(&mut f, id, "plague doctor", 0, x + px(150), y);
    caster(&mut f, id, "plague doctor", 0, x - px(150), y);
    let mut most = 0;
    for _ in 0..secs(10) {
        tick(&mut f, id);
        f.hero_mut(id).health = f.heroes()[id as usize].max_health;
        most = most.max(f.spells().iter().filter(|s| s.what == S_VENOM && s.hero == id).count());
    }
    assert_eq!(most, 1, "one poison on a hero at a time");
}
