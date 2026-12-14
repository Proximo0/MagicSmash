//! The night kinds (rules 4, the night kinds): their table against the contract, a pack on each hero's beat and
//! where it is born, the horde as large with them about, none for an idle hero, in a vault, or in a field that has
//! no night kind.
mod common;
use common::*;

fn contract() -> String {
    std::fs::read_to_string(concat!(env!("CARGO_MANIFEST_DIR"), "/../../docs/realm/rules.md")).expect("docs/realm/rules.md")
}

/// Four heroes too strong to fall, in slots 0 to 3, where the births test stands its heroes.
fn party(f: &mut Field) -> Vec<u16> {
    (0..4)
        .map(|i| {
            let id = add(f, &Sheet::bench(1 + i as u8, HUMAN, 60), FIELD / 2 + px(200 * (i - 2)), FIELD / 2 + px(5000));
            f.hero_mut(id).max_health = 100_000_000;
            f.hero_mut(id).health = 100_000_000;
            id
        })
        .collect()
}

/// A tick with every hero walking a small circle (so none is idle); `still` stands.
fn walk(f: &mut Field, still: Option<u16>) {
    let t = f.tick();
    let inputs: Vec<u16> = (0..4u32).map(|k| if still == Some(k as u16) { 0 } else { input(1 + ((t / 10 + k) % 8) as u8, 0) }).collect();
    f.step(&inputs);
}

/// The living monsters of the night kinds, as slots (the bands, which come the same way, are `bands.rs`'s).
fn night(f: &Field) -> Vec<usize> {
    let m = f.monsters();
    (0..m.len()).filter(|&i| m.hp[i] > 0 && m.kind[i] >= NIGHT_FIRST && m.kind[i] < BAND_FIRST).collect()
}

/// The first tick hero slot `q` is hunted by a kind that comes every `every` ticks.
fn first_beat(every: u32, q: u32) -> u32 {
    (1..=every).find(|t| (t + q * NIGHT_STAGGER) % every == 0).unwrap()
}

#[test]
fn the_night_table_matches_the_contract() {
    let doc = contract();
    let lines: Vec<&str> = doc.lines().collect();
    let at = lines.iter().position(|l| l.starts_with("| Field | Night kind | Behaviour")).expect("the night table");
    let rows: Vec<Vec<&str>> = lines[at + 2..].iter().take_while(|l| l.starts_with('|')).map(|l| l.trim_matches('|').split('|').map(str::trim).collect()).collect();
    assert_eq!(rows.len(), NIGHTS.len());
    assert_eq!(KINDS.len(), NIGHT_FIRST as usize + NIGHTS.len() + BAND_ROWS.len(), "every kind after the fields' own has a row");
    assert_eq!(BAND_FIRST as usize, NIGHT_FIRST as usize + NIGHTS.len(), "the bands follow the night kinds");
    assert_eq!(FIELDS.iter().map(|f| f.kind_count as usize).sum::<usize>(), NIGHT_FIRST as usize, "they come after every field's run");
    for (k, (r, n)) in rows.iter().zip(NIGHTS.iter()).enumerate() {
        assert_eq!(n.kind as usize, NIGHT_FIRST as usize + k);
        let kind = &KINDS[n.kind as usize];
        assert_eq!(r[1], kind.name);
        assert_eq!((r[7].parse::<u8>().unwrap(), secs(r[8].parse::<u32>().unwrap())), (n.pack, n.every), "{}", kind.name);
        assert!(n.pack >= 1 && n.pack <= 8, "a pack stands as a clutch does");
        assert_eq!(kind.split, NO_KIND);
        // No field's run of kinds holds it: the horde, a camp, a named rare and a boss's call draw from the runs.
        assert!(FIELDS.iter().chain(VAULTS.iter().map(|v| &FIELDS[v.field as usize])).all(|f| n.kind < f.first_kind || n.kind >= f.first_kind + f.kind_count));
        assert!(VAULTS.iter().all(|v| n.kind < v.first_kind || n.kind >= v.first_kind + v.kind_count));
    }
    let homes: Vec<u8> = NIGHTS.iter().map(|n| KINDS[n.kind as usize].field).collect();
    assert_eq!(homes, vec![1, 2, 4], "the wood, the marsh, the tower; the road a new hero learns on has none");
    let flat: String = doc.split_whitespace().collect::<Vec<_>>().join(" ");
    for words in [
        format!("`tick + {} s x q` is a multiple of the kind's \"every\"", NIGHT_STAGGER / TICK_HZ),
        format!("while {NIGHT_CAP_PACKS} packs of its kind for every living hero are still alive"),
        format!("{BIRTH_MIN_PX} to {BIRTH_MAX_PX} px from the hero it comes for ({DARK_BIRTH_MIN_PX} to {DARK_BIRTH_MAX_PX} px when she stands in the dark)"),
        format!("At most {NIGHT_TRIES} places are tried"),
        "stood idle a minute is not hunted, nor is one under half her health".to_string(),
        "as many of the horde standing out of every hero's sight give up their slots to the pack".to_string(),
        format!("({} werewolf, {} ghost, {} vampire)", kind("werewolf"), kind("ghost"), kind("vampire")),
    ] {
        assert!(flat.contains(&words), "the contract does not say: {words}");
    }
    assert_eq!(IDLE_PAY_TICKS as u32, secs(60));
}

#[test]
fn a_pack_comes_for_each_hero_on_her_beat_out_of_sight_and_over_the_horde() {
    let wolf = kind("werewolf");
    let row = NIGHTS.iter().find(|n| n.kind == wolf).unwrap();
    let mut f = Field::open(1, 7, Config { monsters: 4096, threads: 1 });
    let ids = party(&mut f);
    assert_eq!(ids, vec![0, 1, 2, 3]);
    // Slot 3 is hunted first, then 2, 1 and 0, 31 s apart.
    let beats: Vec<(u32, u16)> = (0..4u32).rev().map(|q| (first_beat(row.every, q), q as u16)).collect();
    assert_eq!(beats.iter().map(|b| b.0).collect::<Vec<_>>(), vec![1140, 1760, 2380, 3000]);
    let mut packs = 0;
    // The horde's own number and the night kinds alive, tick by tick (index 0 is before the first tick).
    let (mut hordes, mut nights) = (vec![0usize], vec![0usize]);
    for t in 1..=beats[3].0 + 60 {
        walk(&mut f, None);
        assert_eq!(f.tick(), t);
        let now = night(&f);
        let born: Vec<usize> = now.iter().copied().filter(|i| f.born().contains(&(*i as u32))).collect();
        let m = f.monsters();
        // The horde: every living monster but the night kinds and the bands (both over its target).
        let horde = f.monster_count() as usize - (0..m.len()).filter(|&i| m.hp[i] > 0 && m.kind[i] >= NIGHT_FIRST).count();
        let horde_before = *hordes.last().unwrap();
        hordes.push(horde);
        nights.push(now.len());
        if let Some(&(_, q)) = beats.iter().find(|b| b.0 == t) {
            assert!(born.len() <= row.pack as usize);
            packs += !born.is_empty() as u32;
            let h = &f.heroes()[q as usize];
            for &i in &born {
                assert_eq!((m.kind[i], m.flags[i]), (wolf, 0), "a werewolf, never ELITE or CHAMPION");
                assert!(m.level[i] >= FIELDS[1].bottom && m.level[i] <= FIELDS[1].top);
                assert_eq!(m.hp[i], max_hp(wolf, m.level[i], 0));
                let d = dist(m.x[i], m.y[i], h.x, h.y) / SUB as i64;
                assert!(d >= (BIRTH_MIN_PX - 2 * CLUTCH_PX) as i64 && d <= (BIRTH_MAX_PX + 2 * CLUTCH_PX) as i64, "{d} px from the hero it comes for");
                assert!(f.terrain().at(m.x[i], m.y[i]) & WALL == 0);
                for p in f.heroes().iter().filter(|p| p.present) {
                    assert!((p.x - m.x[i]).abs() >= VIEW_W / 2 * SUB || (p.y - m.y[i]).abs() >= VIEW_H / 2 * SUB, "born on a hero's screen");
                }
            }
            // The pack is on top of the horde, which is no smaller than it was a tick ago (it may be larger: the
            // heroes kill, and a horde short of its target fills on any tick, a beat's too).
            assert!(!born.is_empty() && horde >= horde_before, "tick {t}: horde {horde_before} then {horde} with {} born", born.len());
        } else {
            assert!(born.is_empty(), "tick {t}: a night kind born off the beat");
        }
        assert!(now.iter().all(|&i| m.kind[i] == wolf), "only the wood's own night kind");
    }
    assert_eq!(packs, 4, "one for each hero");
    // Over the horde: while the two of a pack live, the horde is kept as large as it was before they came (were
    // they counted in its target it would be two short). One short allows a birth that found no place.
    let mut watched = 0;
    for &(beat, _) in &beats {
        let beat = beat as usize;
        let before = *hordes[beat - 100..beat].iter().min().unwrap();
        let with: Vec<usize> = (beat + 10..=beat + 60).filter(|&t| nights[t] >= 2).map(|t| hordes[t]).collect();
        if with.len() >= 20 {
            watched += 1;
            let low = *with.iter().min().unwrap();
            assert!(low + 1 >= before, "the beat of tick {beat}: the horde fell from {before} to {low} with the pack about");
        }
    }
    assert!(watched >= 2, "{watched} packs lived long enough to watch");
}

#[test]
fn an_idle_hero_is_not_hunted_and_a_cap_holds_the_packs() {
    let wolf = kind("werewolf");
    let row = NIGHTS.iter().find(|n| n.kind == wolf).unwrap();
    let beat = first_beat(row.every, 3);
    // Slot 3 has stood idle a minute when her beat comes: no pack.
    let mut f = Field::open(1, 7, Config { monsters: 4096, threads: 1 });
    party(&mut f);
    for t in 1..=beat {
        if t == beat {
            f.hero_mut(3).idle = IDLE_PAY_TICKS;
        }
        walk(&mut f, Some(3));
    }
    assert!(night(&f).is_empty(), "an idle hero is left alone");
    // Nor is one under half her health; at half she is. (Her health is read after her own regen of the tick:
    // what she is set to before it is that much lower.)
    for (health, hunted) in [(49_999_999u32, false), (50_000_000, true)] {
        let mut f = Field::open(1, 7, Config { monsters: 4096, threads: 1 });
        party(&mut f);
        for t in 1..=beat {
            if t == beat {
                f.hero_mut(3).health = health;
                let own = regen_over(&f, 3, 1);
                assert_eq!(own, 100_000_000 / 1000 * HERO_REGEN_TENTHS / TICK_HZ);
                f.hero_mut(3).health = health - own;
            }
            walk(&mut f, None);
        }
        assert_eq!(f.heroes()[3].health, health, "nothing else touched her in the tick");
        assert_eq!(!night(&f).is_empty(), hunted, "at {health} of 100,000,000 health");
    }
    // The cap: with two packs for every living hero already about, none is born.
    let mut f = Field::open(1, 7, Config { monsters: 4096, threads: 1 });
    party(&mut f);
    for _ in 1..beat {
        walk(&mut f, None);
    }
    let (x, y) = (f.heroes()[0].x, f.heroes()[0].y - px(3000));
    let full = row.pack as u32 * NIGHT_CAP_PACKS * 4;
    for _ in 0..full {
        f.place_monster(wolf, 10, CAMP, x, y).expect("room");
    }
    walk(&mut f, None);
    assert_eq!(night(&f).len() as u32, full, "no pack over the cap");
    // One short of it, the pack comes.
    let mut g = Field::open(1, 7, Config { monsters: 4096, threads: 1 });
    party(&mut g);
    for _ in 1..beat {
        walk(&mut g, None);
    }
    for _ in 0..full - 1 {
        g.place_monster(wolf, 10, CAMP, x, y).expect("room");
    }
    walk(&mut g, None);
    assert!(night(&g).len() as u32 > full - 1, "under the cap it is born");
}

#[test]
fn on_a_field_at_its_cap_a_pack_takes_the_place_of_the_horde_out_of_sight() {
    let wolf = kind("werewolf");
    let row = NIGHTS.iter().find(|n| n.kind == wolf).unwrap();
    let beat = first_beat(row.every, 3);
    // 200 monsters are fewer than four heroes' horde: the field is full from the first ticks on.
    let mut f = Field::open(1, 7, Config { monsters: 200, threads: 1 });
    party(&mut f);
    for _ in 1..beat {
        walk(&mut f, None);
    }
    assert_eq!((f.monster_count(), night(&f).len()), (200, 0), "full, and none of the night yet");
    // Who stands on a hero's screen before the beat (the heroes move a step, so a little inside it).
    let on_screen = |f: &Field, i: usize, slack: i32| {
        let m = f.monsters();
        f.heroes().iter().filter(|p| p.present).any(|p| (p.x - m.x[i]).abs() < (VIEW_W / 2 - slack) * SUB && (p.y - m.y[i]).abs() < (VIEW_H / 2 - slack) * SUB)
    };
    let seen: Vec<(usize, i32, i32)> = (0..f.monsters().len()).filter(|&i| f.monsters().hp[i] > 0 && on_screen(&f, i, 8)).map(|i| (i, f.monsters().x[i], f.monsters().y[i])).collect();
    let recycled = f.recycled();
    walk(&mut f, None);
    let pack = night(&f);
    assert!(!pack.is_empty() && pack.len() <= row.pack as usize, "the pack is born all the same: {}", pack.len());
    assert_eq!(f.monster_count(), 200, "and the field holds no more than its cap");
    assert!(f.recycled() - recycled >= pack.len() as u64, "as many of the horde made room");
    // None of those in a hero's sight was taken for it: each is still there, or was struck this tick, or died.
    let m = f.monsters();
    for &(i, x, y) in &seen {
        let moved = dist(m.x[i], m.y[i], x, y) / SUB as i64;
        assert!(m.hp[i] == 0 || m.kind[i] != wolf || moved < 16, "slot {i}, on a hero's screen, was given to the pack");
    }
    // A field with room is left as it is: nothing is recycled for a pack there.
    let mut g = Field::open(1, 7, Config { monsters: 4096, threads: 1 });
    party(&mut g);
    for _ in 1..beat {
        walk(&mut g, None);
    }
    let before = g.recycled();
    walk(&mut g, None);
    assert!(!night(&g).is_empty() && g.recycled() == before);
}

#[test]
fn every_night_kind_comes_in_its_own_field_and_none_elsewhere() {
    for field in 0..6u8 {
        let mut f = Field::open(field, 3, Config { monsters: 4096, threads: 1 });
        party(&mut f);
        let rows: Vec<&NightRow> = NIGHTS.iter().filter(|n| KINDS[n.kind as usize].field == field).collect();
        let until = rows.iter().map(|n| first_beat(n.every, 3)).max().unwrap_or(800);
        let mut most = 0;
        for _ in 0..until {
            walk(&mut f, None);
            let now = night(&f);
            most = most.max(now.len());
            assert!(now.iter().all(|&i| KINDS[f.monsters().kind[i] as usize].field == field));
        }
        match rows.first() {
            Some(n) => assert!(most >= 1 && most <= n.pack as usize, "field {field}: {most} of a pack of {}", n.pack),
            None => assert_eq!(most, 0, "field {field} has no night kind"),
        }
    }
    // A vault in the marsh's ground has the vault's kinds only.
    let mut v = Field::open_vault(0, 0, 5, Config { monsters: 2_048, threads: 1 });
    assert_eq!(VAULTS[0].field, 2);
    for i in 0..4 {
        let id = v.join(&Sheet::bench(1 + i as u8, HUMAN, 60), &Outing::new(), FIELD / 2 + px(i * 24 - 90), FIELD / 2 + px(-150));
        v.hero_mut(id).max_health = 100_000_000;
        v.hero_mut(id).health = 100_000_000;
    }
    for _ in 0..first_beat(NIGHTS[1].every, 2) {
        walk(&mut v, None);
        assert!(night(&v).is_empty(), "no night kind in a vault");
    }
}

#[test]
fn the_night_is_the_same_on_every_machine_and_after_a_save() {
    // Two fields from one seed agree tick by tick across a beat; one saved a tick before the beat and loaded
    // again bears the same pack (nothing of the night is kept outside the field's state).
    let beat = first_beat(NIGHTS[0].every, 3);
    let (mut a, mut b) = (Field::open(1, 9, Config { monsters: 4096, threads: 1 }), Field::open(1, 9, Config { monsters: 4096, threads: 2 }));
    party(&mut a);
    party(&mut b);
    for _ in 1..beat {
        walk(&mut a, None);
        walk(&mut b, None);
    }
    assert_eq!(a.hash(), b.hash());
    let mut c = Field::from_bytes(&a.to_bytes(), 1).expect("its own bytes");
    for _ in 0..40 {
        walk(&mut a, None);
        walk(&mut b, None);
        walk(&mut c, None);
        assert_eq!((a.hash(), a.hash()), (b.hash(), c.hash()), "tick {}", a.tick());
    }
    assert!(!night(&a).is_empty() && night(&a) == night(&c));
}
