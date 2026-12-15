//! The life skills in a field (rules 6, life skills): fishing spots on the shores of every glade's pond (a FISHING level
//! before a field's ponds give anything, nothing woken, back in a moment), cairns of the dead that wake them more
//! often, cooked fish and bound runes carried on the belt, and the tables behind fishing, cooking and the forge.
mod common;
use common::*;

fn gather_events(f: &Field) -> Vec<(u8, u8, u16)> {
    f.events().iter().filter_map(|e| if let Event::Gather { index, state, hero } = *e { Some((index, state, hero)) } else { None }).collect()
}

fn gather_paid(f: &Field) -> Vec<(u8, u16)> {
    f.events()
        .iter()
        .filter_map(|e| if let Event::Reward { kind, seals, first, count, .. } = *e { (kind == R_GATHER).then(|| (seals, f.rewarded(first, count)[0].0)) } else { None })
        .collect()
}

fn fisher(level: u8) -> Sheet {
    let mut s = Sheet::bench(KNIGHT, HUMAN, 30);
    s.gather[SK_FISHING] = level;
    s
}

#[test]
fn every_glade_has_a_fishing_spot_on_each_dry_shore_of_its_pond() {
    for field in 0..6u8 {
        for seed in 1..=6u64 {
            let f = Field::open(field, seed, Config { monsters: 64, threads: 1 });
            let t = f.terrain();
            let spots: Vec<(i32, i32)> = t.nodes.iter().filter(|n| n.2 == NODE_FISH).map(|n| (n.0, n.1)).collect();
            assert_eq!(spots.len(), 2 * GLADES, "field {field} seed {seed}");
            assert_eq!(spots, t.glades.iter().flat_map(|g| g.shores()).collect::<Vec<_>>());
            for (k, &(x, y)) in spots.iter().enumerate() {
                assert!(!t.wall(x, y) && t.quiet(x, y) && t.at(x, y) & TAME != 0, "field {field} seed {seed}: spot {k} is dry, quiet ground");
                let cell = 1 << CELL_SHIFT;
                assert!([-cell, cell].iter().any(|d| t.at(x + d, y) & WATER == WATER), "field {field} seed {seed}: spot {k} is beside the water");
            }
        }
    }
}

/// One tick of an attentive angler at spot `k` (`Field::angler_input`); the input given.
fn angle(f: &mut Field, k: usize, me: u16, prev: &mut u16, n: usize) -> u16 {
    let mut inputs = vec![0u16; n];
    inputs[me as usize] = f.angler_input(k, me, *prev);
    *prev = inputs[me as usize];
    f.step(&inputs);
    *prev
}

#[test]
fn a_fishing_spot_asks_the_fields_level_bites_and_lands_only_a_struck_and_reeled_fish() {
    // THE HANGED WOOD's ponds ask FISHING 15.
    assert_eq!(fish_gate(1), 15);
    let mut f = quiet(1);
    let k = f.nodes().position(|n| n.1 == NODE_FISH).expect("a fishing spot");
    let (x, y) = f.nodes().nth(k).unwrap().0;
    let _low = add(&mut f, &fisher(14), x, y);
    for _ in 0..secs(4) {
        f.step(&[IN_INTERACT]);
        assert!(gather_events(&f).is_empty() && gather_paid(&f).is_empty(), "under the gate nothing bites");
    }
    let me = add(&mut f, &fisher(15), x, y);
    let mut prev = 0u16;
    angle(&mut f, k, me, &mut prev, 2);
    assert_eq!(gather_events(&f), vec![(k as u8, GATHER_BEGUN, me)]);
    // She waits for the bite (a few seconds from the spot's own stream), strikes it and reels.
    let mut ticks = 1;
    let mut seen = Vec::new();
    while gather_paid(&f).is_empty() {
        angle(&mut f, k, me, &mut prev, 2);
        seen.extend(gather_events(&f).into_iter().map(|e| e.1));
        ticks += 1;
        assert!(ticks <= secs(30), "no catch");
    }
    assert_eq!(seen, vec![GATHER_BITE, GATHER_DONE]);
    assert!(ticks > realm_core::reel::BITE_MIN_MS / 50, "{ticks} ticks: the bite never comes at once");
    assert_eq!(gather_paid(&f), vec![(NODE_FISH, me)]);
    // Back after its short time.
    angle(&mut f, k, me, &mut prev, 2);
    let mut again = 1;
    while gather_paid(&f).is_empty() {
        angle(&mut f, k, me, &mut prev, 2);
        again += 1;
        assert!(again <= NODE_REGROW[3] + secs(30), "no second catch");
    }
    assert!(again >= NODE_REGROW[3] && NODE_REGROW[3] <= secs(10), "{again} ticks to the second catch");
}

#[test]
fn a_line_left_alone_or_struck_too_soon_catches_nothing() {
    let mut f = quiet(0);
    let k = f.nodes().position(|n| n.1 == NODE_FISH).expect("a fishing spot");
    let (x, y) = f.nodes().nth(k).unwrap().0;
    let me = add(&mut f, &fisher(50), x, y);
    // Interact held down for ten minutes (a weight on the key): one cast, one bite nobody strikes, and no more.
    let mut states = Vec::new();
    for _ in 0..secs(600) {
        f.step(&[IN_INTERACT]);
        states.extend(gather_events(&f).into_iter().map(|e| e.1));
        assert!(gather_paid(&f).is_empty(), "a held key catches nothing");
    }
    assert_eq!(states, vec![GATHER_BEGUN, GATHER_BITE, GATHER_MISSED]);
    // A press every second, whatever happens: struck too soon each time, or a reel let sink.
    let (mut paid, mut missed) = (0, 0);
    for t in 0..secs(600) {
        f.step(&[if t % 20 == 0 { IN_INTERACT } else { 0 }]);
        paid += gather_paid(&f).len();
        missed += gather_events(&f).iter().filter(|e| e.1 == GATHER_MISSED).count();
    }
    assert_eq!(paid, 0, "{missed} missed");
    assert!(missed > 100);
    // Walking off the shore drops the line.
    let mut prev = 0;
    angle(&mut f, k, me, &mut prev, 1);
    f.hero_mut(me).x += 200 * SUB;
    f.step(&[0u16]);
    assert_eq!(gather_events(&f), vec![(k as u8, GATHER_DROPPED, me)]);
}

#[test]
fn fishing_wakes_nothing_and_a_cairn_wakes_its_dead_more_often_than_a_vein() {
    let (mut fished, mut cairns, mut woke) = (0u32, 0u32, 0u32);
    for seed in 1..=16u64 {
        let mut f = Field::open(0, seed, Config { monsters: 4096, threads: 1 });
        let spots: Vec<((i32, i32), u8)> = f.nodes().map(|n| (n.0, n.1)).filter(|n| n.1 == NODE_FISH || n.1 == NODE_CAIRN).collect();
        let index: Vec<usize> = f.nodes().enumerate().filter(|(_, n)| n.1 == NODE_FISH || n.1 == NODE_CAIRN).map(|(k, _)| k).collect();
        let ids: Vec<u16> = spots.iter().map(|&((x, y), _)| add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 60), x, y)).collect();
        for &id in &ids {
            guard(&mut f, id);
        }
        let mut inputs = vec![IN_INTERACT; ids.len()];
        for _ in 0..secs(30) {
            for (j, &id) in ids.iter().enumerate() {
                if spots[j].1 == NODE_FISH {
                    inputs[j] = f.angler_input(index[j], id, inputs[j]);
                }
            }
            f.step(&inputs);
            for (i, state, _) in gather_events(&f) {
                let kind = spots[index.iter().position(|&k| k == i as usize).expect("one of ours")].1;
                match (kind, state) {
                    (NODE_FISH, GATHER_DONE) => fished += 1,
                    (NODE_CAIRN, GATHER_DONE) => cairns += 1,
                    (NODE_CAIRN, GATHER_WOKE) => woke += 1,
                    (NODE_FISH, GATHER_WOKE) => panic!("seed {seed}: a fishing spot woke a pack"),
                    _ => {}
                }
            }
        }
    }
    println!("LIFE_NODES fished {fished}, cairns {cairns}, woke {woke}");
    assert!(fished >= 16 * 6, "{fished} fish");
    assert!(cairns >= 16 * 2, "{cairns} cairns");
    let p = 1.0 / CAIRN_WAKE_ONE_IN as f64;
    let sd = (cairns as f64 * p * (1.0 - p)).sqrt();
    assert!((woke as f64 - cairns as f64 * p).abs() <= 4.0 * sd + 1.0, "{woke} woke of {cairns}");
    assert!(CAIRN_WAKE_ONE_IN < NODE_WAKE_ONE_IN);
}

#[test]
fn cooked_fish_and_bound_runes_ride_the_belt_like_potions() {
    // Every belt good has a row under POTION_IDS, and no id means two things.
    let rows: Vec<u8> = (0..=u8::MAX).filter(|&p| potion_row(p).is_some()).collect();
    assert_eq!(rows.len(), POTIONS.len() + FISH_KINDS + BOUND_KINDS);
    assert!(rows.iter().all(|&p| (p as usize) < POTION_IDS));
    assert!(potion_row(P_NONE).is_none());
    let mut names: Vec<&str> = rows.iter().map(|&p| potion_row(p).unwrap().name).collect();
    names.sort_unstable();
    names.dedup();
    assert_eq!(names.len(), rows.len(), "every belt good has its own name");

    // A cooked PILGRIM TROUT gives back its share of her health, then rests.
    let trout = FOOD_BASE + 3;
    let mut s = bare(KNIGHT, 30);
    s.belt = [(trout, 9), (BOUND_BASE + 2, 9), (BOUND_BASE, 9)];
    let mut f = quiet(0);
    let (x, y) = spot(&f, 5);
    let me = add(&mut f, &s, x, y);
    assert_eq!(f.players()[me as usize].belt, [(trout, FOOD_CARRIED), (BOUND_BASE + 2, BOUND[2].carried), (BOUND_BASE, BOUND[0].carried)], "the belt carries each good's own count");
    let max = f.players()[me as usize].max_health;
    f.hero_mut(me).health = 1;
    f.step(&[IN_POTION1]);
    let h = &f.players()[me as usize];
    assert_eq!(h.health, 1 + max * FISH[3].heal as u32 / 100, "the dish heals its percent");
    assert_eq!(h.belt[0].1, FOOD_CARRIED - 1);
    f.step(&[IN_POTION1]);
    assert_eq!(f.players()[me as usize].belt[0].1, FOOD_CARRIED - 1, "not again before the rest is over");

    // RUNE OF ECHOES: her two skills are ready again, the ultimate is not.
    f.hero_mut(me).cooldowns = [500, 600, 700];
    f.step(&[IN_POTION1 << 1]);
    assert_eq!(f.players()[me as usize].cooldowns[..2], [0, 0]);
    assert!(f.players()[me as usize].cooldowns[2] > 0);
    // RUNE OF FLIGHT: its effect runs its time, and the state keeps it.
    f.step(&[IN_POTION1 << 2]);
    let h = &f.players()[me as usize];
    assert!(h.fx[FX_FLIGHT as usize] > 0 && h.fx[FX_FLIGHT as usize] <= EFFECTS[FX_FLIGHT as usize].ticks);
    let back = Field::from_bytes(&f.to_bytes(), 1).expect("state reads back");
    assert_eq!(back.hash(), f.hash());
    assert_eq!(back.players()[me as usize].fx, f.players()[me as usize].fx);
    assert_eq!(back.players()[me as usize].sheet.gather, [1; NODE_SKILLS]);
}

#[test]
fn the_life_tables_rise_with_their_gates() {
    // Fish: two a water, gates and XP and healing rising, the river and the first road open to a beginner.
    for w in 0..7u8 {
        let (a, b) = fish_of(w);
        assert_eq!((FISH[a].water, FISH[b].water), (w, w));
        assert!(FISH[a].gate < FISH[b].gate);
    }
    assert_eq!((fish_gate(0), FISH[fish_of(WATER_RIVER).0].gate), (1, 1));
    for a in &FISH {
        for b in FISH.iter().filter(|b| b.gate > a.gate) {
            assert!(a.xp < b.xp && a.heal <= b.heal, "{} and {}", a.name, b.name);
        }
    }
    for f in 0..5u8 {
        assert!(fish_gate(f) < fish_gate(f + 1));
    }
    assert!(FISH.iter().all(|f| f.gate >= 1 && f.gate <= GATHER_LEVEL_MAX && f.cooked == format!("COOKED {}", f.name)));
    assert_eq!(fish_bite(2, 14, 0), None);
    assert_eq!(fish_bite(2, 15, 0), Some(4), "under the second fish's gate only the first bites");
    assert_eq!(fish_bite(2, 25, FISH_SECOND_PCT - 1), Some(5));
    assert_eq!(fish_bite(2, 25, FISH_SECOND_PCT), Some(4));
    // Cooking burns less with every level and never at thirty past the gate.
    assert_eq!(cook_ok_pct(10, 10), COOK_OK_PCT);
    assert!(cook_ok_pct(20, 10) > cook_ok_pct(11, 10));
    assert_eq!(cook_ok_pct(40, 10), 100);
    assert_eq!(cook_ok_pct(3, 10), COOK_OK_PCT, "under the gate reads as at it (the gateway refuses it first)");
    // Bound runes: gates rise, each costs more.
    for p in BOUND.windows(2) {
        assert!(p[0].gate < p[1].gate && p[0].essence < p[1].essence && p[0].xp < p[1].xp);
    }
    // The forge: each tier's gate is past the one before, a piece's level stays in its tier, chances are capped.
    for t in 0..6u8 {
        assert!(ORE_GATE[t as usize] <= BAR_GATE[t as usize] + 0);
        assert_eq!(forge_gate(t, 0), BAR_GATE[t as usize]);
        assert_eq!((forge_level(t, 1), forge_level(t, 60)), (t * 10 + 1, t * 10 + 10));
        assert_eq!(forge_level(t, t * 10 + 4), t * 10 + 4);
        if t > 0 {
            assert!(BAR_GATE[t as usize] > BAR_GATE[t as usize - 1] + *FORGE_SLOT_GATE.iter().max().unwrap() - 1, "tier {t} opens after the tier before is learnt");
            assert!(BAR_SELL[t as usize] > BAR_SELL[t as usize - 1]);
        }
        // A bar sells for less than the ore and embers in it (embers sell at 2).
        assert!(BAR_SELL[t as usize] < SMELT_ORE * ORE_SELL[t as usize] + SMELT_EMBERS[t as usize] * 2 + 1);
    }
    assert_eq!(forge_chances(0), (FORGE_RARE_PCT, 0));
    assert_eq!(forge_chances(98), (FORGE_RARE_MAX, FORGE_EPIC_MAX));
    assert!(forge_coin(60) > forge_coin(1));
    assert_eq!(life_sell(MAT_FISH), Some(1));
    assert_eq!(life_sell(MAT_FISH + 13), Some(1 + 85 / FISH_SELL_DIV));
    assert_eq!((life_sell(MAT_ORE + 5), life_sell(MAT_BAR), life_sell(MAT_ESSENCE), life_sell(MAT_ESSENCE + 1), life_sell(1)), (Some(6), Some(3), Some(ESSENCE_SELL), None, None));
    assert_eq!(LIFE_SKILLS.len(), NODE_SKILLS + 2);
    assert_eq!((LIFE_SKILLS[SK_FISHING], LIFE_SKILLS[SK_RUNECRAFT], LIFE_SKILLS[SK_COOKING], LIFE_SKILLS[SK_SMITHING]), ("FISHING", "RUNECRAFT", "COOKING", "SMITHING"));
    assert_eq!(&LIFE_SKILLS[..3], &GATHER_SKILLS[..]);
}
