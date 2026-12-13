//! Quiet zones and shrines (rules 6.1), the fuller fields (rules 6) and the delving bot: zones placed by the seed,
//! every walkable cell reachable, no births and no monsters inside, a monster found inside pushed out, a hero inside
//! out of reach, a shrine's draw once an outing, and a delving bot that does not wait by the entrance.
mod common;
use common::*;
use realm_core::bots::{Bot, Plan};

const SEEDS: u64 = 12;

fn cell(x: i32, y: i32) -> usize {
    cell_of(x, y)
}

fn shrine_zones(t: &Terrain) -> Vec<QuietZone> {
    let mut v: Vec<QuietZone> = t.quiet.iter().copied().filter(|z| z.shrine != NO_SHRINE).collect();
    v.sort_by_key(|z| z.shrine);
    v
}

#[test]
fn every_field_has_an_entrance_three_to_five_intermissions_and_a_ward_round_every_waystone() {
    for field in 0..6u8 {
        let mut counts = Vec::new();
        for seed in 1..=SEEDS {
            let f = Field::open(field, seed, Config { monsters: 64, threads: 1 });
            let t = f.terrain();
            check_terrain(t).unwrap_or_else(|e| panic!("field {field} seed {seed}: {e}"));
            let s = shrine_zones(t);
            let mids = s.len() - 1;
            assert!((3..=5).contains(&mids), "field {field} seed {seed}: {mids} intermissions");
            counts.push(mids);
            // The entrance: its shrine first, the gate inside it.
            assert_eq!(s[0].shrine, 0);
            assert!(t.quiet(t.gate.0, t.gate.1), "field {field} seed {seed}: the gate is in the entrance's quiet zone");
            // Intermissions deeper and deeper (nearer the heart), all beyond the heart's rim.
            let depth: Vec<i64> = s[1..].iter().map(|z| dist(z.x, z.y, FIELD / 2, FIELD / 2) / SUB as i64).collect();
            assert!(depth.windows(2).all(|w| w[0] > w[1]), "field {field} seed {seed}: {depth:?}");
            assert!(depth.iter().all(|&d| d >= HEART_PX as i64 && d <= MIDDLE_PX as i64 + 600), "field {field} seed {seed}: {depth:?}");
            // Every shrine and every waystone on quiet ground.
            for z in &t.quiet {
                assert!(t.quiet(z.x, z.y) && !t.wall(z.x, z.y), "field {field} seed {seed}: zone at {:?}", (z.x, z.y));
            }
            for &(x, y) in &t.waystones {
                assert!(t.quiet(x, y), "field {field} seed {seed}: a waystone outside a quiet zone");
            }
        }
        println!("QUIET field {field}: intermissions over {SEEDS} seeds {counts:?}, plus the entrance and 7 waystone wards");
    }
}

/// Open cells, and the biggest piece of them joined 4-ways.
fn components(map: &[u8]) -> (usize, usize) {
    let mut seen = vec![false; CELLS];
    let (mut open, mut best) = (0, 0);
    let mut q = Vec::new();
    for s in 0..CELLS {
        if map[s] & WALL != 0 {
            continue;
        }
        open += 1;
        if seen[s] {
            continue;
        }
        seen[s] = true;
        q.clear();
        q.push(s);
        let mut h = 0;
        while h < q.len() {
            let c = q[h];
            h += 1;
            let (x, y) = ((c % CELLS_W) as i32, (c / CELLS_W) as i32);
            for (ox, oy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let (nx, ny) = (x + ox, y + oy);
                if nx >= 0 && ny >= 0 && nx < CELLS_W as i32 && ny < CELLS_W as i32 {
                    let n = ny as usize * CELLS_W + nx as usize;
                    if !seen[n] && map[n] & WALL == 0 {
                        seen[n] = true;
                        q.push(n);
                    }
                }
            }
        }
        best = best.max(q.len());
    }
    (open, best)
}

#[test]
fn every_walkable_cell_of_every_field_is_reachable_from_the_gate_over_many_seeds() {
    for field in 0..6u8 {
        let (mut open_min, mut walls_max) = (usize::MAX, 0usize);
        for seed in 1..=SEEDS {
            let f = Field::open(field, seed, Config { monsters: 64, threads: 1 });
            let t = f.terrain();
            let g = ((t.gate.0 >> CELL_SHIFT), (t.gate.1 >> CELL_SHIFT));
            let reach = flood(&t.map, g);
            let open = t.map.iter().filter(|&&c| c & WALL == 0).count();
            let reached = reach.iter().filter(|&&r| r).count();
            assert_eq!(open, reached, "field {field} seed {seed}: {} walkable cells cut off", open - reached);
            // Monsters reach every walkable cell outside the quiet zones too (they walk round the zones).
            let mut closed = t.map.clone();
            for c in closed.iter_mut() {
                if *c & QUIET != 0 {
                    *c |= WALL;
                }
            }
            let (mopen, mreached) = components(&closed);
            assert!(mreached * 100 >= mopen * 98, "field {field} seed {seed}: monsters reach {mreached} of {mopen} cells in one piece");
            open_min = open_min.min(open);
            walls_max = walls_max.max(CELLS - open);
        }
        // Enough ground is left to fight on.
        // Enough ground is left to fight on (THE HANGED WOOD is tree walls with paths: a sixth).
        assert!(open_min > CELLS / 6, "field {field}: only {open_min} walkable cells");
        println!("FIELD {field}: walkable at least {open_min} of {CELLS} cells, walls at most {walls_max}, all reachable over {SEEDS} seeds");
    }
}

#[test]
fn nothing_is_born_in_a_quiet_zone_and_no_monster_walks_into_one() {
    for field in 0..6u8 {
        let mut f = Field::open(field, 3, Config { monsters: 3_000, threads: 2 });
        let z = shrine_zones(f.terrain())[1];
        // One hero in the zone, one just outside it: the horde comes for the one outside and gathers at the border.
        let inside = add(&mut f, &bare(KNIGHT, 10), z.x, z.y);
        let (ox, oy) = f.terrain().nearest_open(z.x + ((z.r + 3) << CELL_SHIFT), z.y);
        let out = add(&mut f, &bare(KNIGHT, 10), ox, oy);
        for _ in 0..400 {
            for id in [inside, out] {
                let h = f.hero_mut(id);
                h.max_health = 1_000_000;
                h.health = 1_000_000;
            }
            f.step(&[0u16, 0]);
            let m = f.monsters();
            let t = f.terrain();
            for i in 0..m.hp.len() {
                if m.hp[i] > 0 {
                    assert!(t.map[cell(m.x[i], m.y[i])] & QUIET == 0, "field {field}: a monster in a quiet zone at tick {}", f.tick());
                }
            }
        }
        assert!(f.monster_count() > 50, "field {field}: births go on outside ({})", f.monster_count());
        assert_eq!(f.heroes()[inside as usize].health, 1_000_000, "field {field}: the hero inside was hurt");
    }
}

#[test]
fn a_hero_inside_is_out_of_reach_and_a_monster_found_inside_is_pushed_out() {
    let mut f = quiet(0);
    let z = shrine_zones(f.terrain())[2];
    let id = add(&mut f, &bare(KNIGHT, 10), z.x + px(20), z.y);
    let hp0 = f.heroes()[id as usize].health;
    // Monsters placed on her and around: the ones inside leave, none strikes her.
    let mut ids = Vec::new();
    for k in 0..12 {
        let (dx, dy) = ((k % 4 - 2) * 12, (k / 4 - 1) * 12);
        ids.push(mon(&mut f, kind("scarecrow"), 1, z.x + px(dx), z.y + px(dy)));
    }
    let mut out_at = 0;
    for t in 1..=200u32 {
        f.hero_mut(id).charge = 0;
        step(&mut f, &[0]);
        let m = f.monsters();
        if out_at == 0 && ids.iter().all(|&i| m.hp[i as usize] == 0 || !f.terrain().quiet(m.x[i as usize], m.y[i as usize])) {
            out_at = t;
        }
    }
    assert!(out_at > 0 && out_at < 120, "pushed out by tick {out_at}");
    assert_eq!(f.heroes()[id as usize].health, hp0, "no blow lands inside");
}

/// The neutral ring (rules 6, quiet zones): inside a quiet zone or within NEUTRAL_RING cells of its edge a hero strikes
/// nothing and her HEALTH REGEN (her own 1% a second and her gear's) stops; a few cells further out both work again.
#[test]
fn in_the_neutral_ring_she_strikes_nothing_and_regains_nothing() {
    let mut f = quiet(0);
    let z = shrine_zones(f.terrain())[2];
    let cell = 1 << CELL_SHIFT;
    let near = (z.x + (z.r + NEUTRAL_RING - 1) * cell, z.y);
    let far = (z.x + (z.r + NEUTRAL_RING + 2) * cell, z.y);
    let t = f.terrain();
    assert!(!t.quiet(near.0, near.1) && t.neutral(near.0, near.1), "the near spot is in the ring, outside the zone");
    assert!(!t.neutral(far.0, far.1) && t.at(far.0, far.1) & WALL == 0, "the far spot is open ground past the ring");
    assert!(t.neutral(z.x, z.y), "the zone itself is neutral");
    let mut s = bare(KNIGHT, 10);
    s.bonus[B_REGEN] = 20;
    for (at, works) in [(near, false), (far, true)] {
        let id = add(&mut f, &s, at.0, at.1);
        f.hero_mut(id).fx[FX_AEGIS as usize] = 1_000;
        f.step::<u16>(&[]);
        let k = mon(&mut f, kind("scarecrow"), 1, at.0 + px(30), at.1);
        f.hero_mut(id).health = 1;
        let own = regen_over(&f, id, TICK_HZ);
        assert!(own > 0);
        let mut dealt = 0;
        for _ in 0..TICK_HZ {
            {
                let m = f.monsters_mut();
                m.hp[k as usize] = 1_000_000;
                m.stun[k as usize] = 250;
                m.x[k as usize] = at.0 + px(30);
                m.y[k as usize] = at.1;
            }
            f.hero_mut(id).x = at.0;
            f.hero_mut(id).y = at.1;
            f.hero_mut(id).charge = 1_000_000;
            f.step::<u16>(&[]);
            dealt += 1_000_000 - f.monsters().hp[k as usize];
        }
        let h = &f.heroes()[id as usize];
        if works {
            assert!(dealt > 0, "past the ring her blows land");
            assert!(h.health > 1, "past the ring she regains health");
        } else {
            assert_eq!(dealt, 0, "no blow from the ring");
            assert_eq!(h.health, 1, "no regen in the ring");
        }
        f.monsters_mut().hp[k as usize] = 0;
        f.hero_mut(id).x = far.0 + (40 << CELL_SHIFT);
    }
}

/// A shrine restores a hero's health and blesses her (rules 6, quiet zones); while the blessing lasts no shrine
/// gives her another, and it goes with her to another copy of the field.
#[test]
fn a_shrine_restores_her_health_and_blesses_her_until_the_blessing_runs_out() {
    let mut f = quiet(0);
    let s = shrine_zones(f.terrain());
    let z = s[1];
    let sheet = Sheet::bench(KNIGHT, HUMAN, 10);
    let id = add(&mut f, &sheet, z.x + px(100), z.y);
    step(&mut f, &[0]);
    assert_eq!(count(&f, SHRINE), 0, "not within reach of the stone");
    let plain = *f.mods(id).unwrap();
    // Walk onto it hurt: full health, the blessing, one SHRINE event.
    f.hero_mut(id).health = 10;
    f.hero_mut(id).x = z.x;
    f.hero_mut(id).y = z.y;
    step(&mut f, &[0]);
    assert_eq!(f.events().iter().filter(|e| e.rank() == SHRINE).copied().collect::<Vec<_>>(), vec![Event::Shrine { hero: id, index: z.shrine }]);
    let h = &f.heroes()[id as usize];
    assert_eq!(h.health, h.max_health);
    assert_eq!(h.fx[FX_BLESSED as usize], EFFECTS[FX_BLESSED as usize].ticks);
    // The blessing is the effect row's numbers: more damage, less taken, more class XP.
    step(&mut f, &[0]);
    let e = &EFFECTS[FX_BLESSED as usize];
    let blessed = *f.mods(id).unwrap();
    assert_eq!(blessed.power, plain.power * (100 + e.dmg_pct) as u64 / 100);
    assert_eq!(blessed.taken, plain.taken * (100 + e.taken_pct) as u64 / 100);
    assert_eq!(blessed.xp_pct as i32, plain.xp_pct as i32 + e.xp_pct);
    assert!(e.dmg_pct > 0 && e.taken_pct < 0 && e.xp_pct > 0 && e.ticks >= secs(60) as u16);
    // Blessed, another shrine does nothing: hurt again, she stays hurt.
    let z2 = s[2];
    f.hero_mut(id).health = 10;
    f.hero_mut(id).x = z2.x;
    f.hero_mut(id).y = z2.y;
    step(&mut f, &[0]);
    assert_eq!(count(&f, SHRINE), 0, "one blessing at a time");
    assert_eq!(f.heroes()[id as usize].health, 10);
    // The blessing goes with her to another copy, which gives no second one.
    let o = f.outing(id).unwrap();
    let mut g = quiet(0);
    let id2 = g.join(&sheet, &o, z.x, z.y);
    step(&mut g, &[0]);
    assert_eq!(count(&g, SHRINE), 0);
    assert!(g.heroes()[id2 as usize].has_fx(FX_BLESSED));
    // The tick it runs out, the shrine she stands on blesses her again.
    f.hero_mut(id).fx[FX_BLESSED as usize] = 1;
    step(&mut f, &[0]);
    assert_eq!(count(&f, SHRINE), 1, "blessed again");
    assert_eq!(f.heroes()[id as usize].fx[FX_BLESSED as usize], EFFECTS[FX_BLESSED as usize].ticks);
    assert_eq!(f.heroes()[id as usize].health, f.heroes()[id as usize].max_health);
    // A waystone's ward has no shrine, and the downed are not blessed.
    let ward = f.terrain().quiet.iter().find(|q| q.shrine == NO_SHRINE).copied().expect("a ward");
    let other = add(&mut f, &sheet, ward.x, ward.y);
    step(&mut f, &[0, 0]);
    assert!(!f.heroes()[other as usize].has_fx(FX_BLESSED));
}

#[test]
fn a_delving_bot_leaves_the_entrance_and_walks_deep_from_zone_to_zone() {
    for field in [0u8, 1, 4] {
        let mut f = Field::open(field, 21, Config { monsters: 2_000, threads: 2 });
        let (gx, gy) = f.terrain().gate;
        let id = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, (FIELDS[field as usize].bottom + 2).min(60)), gx, gy);
        let mut bot = Bot::new(id, 9, Plan::delve());
        let s = shrine_zones(f.terrain());
        let mut deepest = 0usize;
        let mut near_gate = 0u32;
        let ticks = 20 * 60 * 4;
        for _ in 0..ticks {
            let inp = bot.act(&f);
            f.step(&[inp]);
            let h = &f.heroes()[id as usize];
            if !h.present {
                break;
            }
            if dist(h.x, h.y, gx, gy) < px(600) as i64 {
                near_gate += 1;
            }
            for (k, z) in s.iter().enumerate() {
                if dist(h.x, h.y, z.x, z.y) < ((z.r as i64) << CELL_SHIFT) {
                    deepest = deepest.max(k);
                }
            }
        }
        println!("DELVE field {field}: deepest shrine zone {deepest} of {}, {near_gate} of {ticks} ticks within 600 px of the gate", s.len() - 1);
        assert!(deepest >= 2, "field {field}: reached only zone {deepest}");
        assert!(near_gate < ticks / 6, "field {field}: waited by the entrance {near_gate} ticks");
    }
}
