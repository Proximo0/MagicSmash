//! Glades (rules 6, peaceful places): three in every field from the seed, each a quiet zone round a pond of deep
//! water, sheltered ground (`TAME`) nothing is born on and no monster walks into; the fields' water stays water.
mod common;
use common::*;

const SEEDS: u64 = 12;

fn at(t: &Terrain, p: (i32, i32)) -> u8 {
    t.at(p.0, p.1)
}

#[test]
fn every_field_has_its_glades_each_round_a_pond_with_two_dry_shores() {
    for field in 0..6u8 {
        for seed in 1..=SEEDS {
            let f = Field::open(field, seed, Config { monsters: 64, threads: 1 });
            let t = f.terrain();
            check_terrain(t).unwrap_or_else(|e| panic!("field {field} seed {seed}: {e}"));
            assert_eq!(t.glades.len(), GLADES, "field {field} seed {seed}");
            for (k, g) in t.glades.iter().enumerate() {
                let why = format!("field {field} seed {seed} glade {k}");
                // Its middle is sheltered quiet ground and one of the field's quiet zones (no shrine).
                assert_eq!(at(t, (g.x, g.y)) & (QUIET | TAME | WALL), QUIET | TAME, "{why}: the middle");
                assert!(t.quiet.iter().any(|z| (z.x, z.y, z.r, z.shrine) == (g.x, g.y, g.r, NO_SHRINE)), "{why}: not a quiet zone");
                // The pond and its bay are deep water; its two shores are dry, sheltered and beside the water.
                assert_eq!(at(t, g.pond) & WATER, WATER, "{why}: the pond");
                assert_eq!(at(t, g.bay().0) & (WATER | TAME), WATER | TAME, "{why}: the bay");
                for s in g.shores() {
                    assert_eq!(at(t, s) & (QUIET | TAME | WALL), QUIET | TAME, "{why}: a shore");
                    let cell = 1 << CELL_SHIFT;
                    let wet = [(-cell, 0), (cell, 0)].iter().any(|&(ox, oy)| at(t, (s.0 + ox, s.1 + oy)) & WATER == WATER);
                    assert!(wet, "{why}: a shore away from the water");
                }
                // Apart from every site and from the zones that were there before it.
                let apart = (GLADE_APART as i64 - 1) * (SUB as i64) * 32;
                for s in t.sites() {
                    assert!(dist(g.x, g.y, s.0, s.1) >= apart, "{why}: on a site");
                }
                for z in t.quiet.iter().filter(|z| (z.x, z.y) != (g.x, g.y)) {
                    assert!(dist(g.x, g.y, z.x, z.y) >= apart, "{why}: on another zone");
                }
            }
            // The first lies a short walk north of the gate; the others in the edge and the middle ring.
            let g0 = t.glades[0];
            let d0 = dist(g0.x, g0.y, t.gate.0, t.gate.1) / SUB as i64;
            assert!(g0.y < t.gate.1 && d0 >= GLADE_GATE_MIN_PX as i64 - 32 && d0 <= GLADE_GATE_MAX_PX as i64 + 32, "field {field} seed {seed}: the first is {d0} px from the gate");
            assert_eq!(ring_of(t.glades[1].x, t.glades[1].y), RING_EDGE, "field {field} seed {seed}");
            assert_eq!(ring_of(t.glades[2].x, t.glades[2].y), RING_MIDDLE, "field {field} seed {seed}");
            // Sheltered ground is only the glades' (nothing else is `TAME` in a field without a vale): their quiet
            // ground, with no mire and no dark on it, and their water.
            if field != 0 {
                let tame = t.map.iter().filter(|&&c| c & TAME != 0).count();
                let fits = |c: u8| c & TAME == 0 || c & WATER == WATER || c & (QUIET | WALL | MIRE | DARK) == QUIET;
                assert!(tame > 0 && t.map.iter().all(|&c| fits(c)), "field {field} seed {seed}: {tame} sheltered cells");
            }
        }
    }
}

#[test]
fn the_fields_water_stays_water() {
    // The road's ponds, the wood's pools, the marsh's meres and the peaks' tarns are deep water on the finished
    // map (a wall with the mire bit), not rock: more of it than the glades' own ponds.
    let ponds = |t: &Terrain| t.glades.len() * 60;
    for field in [0u8, 1, 2, 3] {
        let f = Field::open(field, 4, Config { monsters: 64, threads: 1 });
        let t = f.terrain();
        let water = t.map.iter().filter(|&&c| c & WATER == WATER).count();
        assert!(water > ponds(t), "field {field}: {water} cells of water");
        // Nobody stands in it.
        assert!(t.map.iter().all(|&c| c & WATER != WATER || c & WALL != 0));
    }
    // A vault and the yard have no glade.
    assert!(Field::open_vault(0, 0, 4, Config { monsters: 64, threads: 1 }).terrain().glades.is_empty());
    assert!(Field::open_duel(4, Config { monsters: 64, threads: 1 }).terrain().glades.is_empty());
}

#[test]
fn nothing_is_born_in_a_glade_no_monster_walks_into_one_and_a_hero_there_is_not_hurt() {
    for field in 0..6u8 {
        let mut f = Field::open(field, 3, Config { monsters: 3_000, threads: 2 });
        let g = f.terrain().glades[1];
        // One hero on the pond's shore, one just outside the glade: the horde comes for the one outside.
        let shore = g.shores()[0];
        let inside = add(&mut f, &bare(KNIGHT, 10), shore.0, shore.1);
        let (ox, oy) = f.terrain().nearest_open(g.x + ((g.r + 3) << CELL_SHIFT), g.y);
        let out = add(&mut f, &bare(KNIGHT, 10), ox, oy);
        let hp = f.heroes()[inside as usize].health;
        for _ in 0..400 {
            let h = f.hero_mut(out);
            h.max_health = 1_000_000;
            h.health = 1_000_000;
            f.step(&[0u16, 0]);
            let m = f.monsters();
            let t = f.terrain();
            for i in 0..m.hp.len() {
                if m.hp[i] > 0 {
                    assert!(t.at(m.x[i], m.y[i]) & (QUIET | TAME) == 0, "field {field}: a monster in a glade at tick {}", f.tick());
                }
            }
        }
        assert!(f.monster_count() > 50, "field {field}: births go on outside ({})", f.monster_count());
        assert_eq!(f.heroes()[inside as usize].health, hp, "field {field}: the hero in the glade was hurt");
    }
}

#[test]
fn the_glades_are_the_same_for_a_seed_and_differ_between_seeds() {
    let of = |seed: u64| Field::open(1, seed, Config { monsters: 64, threads: 1 }).terrain().glades.clone();
    assert_eq!(of(7), of(7));
    assert_ne!(of(7), of(8));
}
