//! The life skills' tables for the client's panels (rules 6, life skills): the core's rows as dictionaries, so no number
//! of them is written a second time in GDScript.

use godot::prelude::*;
use realm_core::tables::*;

fn names(v: &[&str]) -> Variant {
    v.iter().map(|s| GString::from(*s)).collect::<PackedStringArray>().to_variant()
}

fn nums(v: impl IntoIterator<Item = i64>) -> Variant {
    v.into_iter().collect::<PackedInt64Array>().to_variant()
}

fn secs_of(ticks: u32) -> f64 {
    f64::from(ticks) / f64::from(TICK_HZ)
}

/// A reel's numbers for GDScript (`Reel::to_array`: mark, vel, zone, goal, half, speed, bar, turn, steps, end, rng).
pub fn reel_words(r: &realm_core::reel::Reel) -> PackedInt64Array {
    r.to_array().into_iter().collect()
}

/// What a belt good does, in the words its panel prints.
pub fn potion_note(p: &Potion) -> String {
    match p.fx {
        PotionFx::Heal(pc) => format!("heals {pc}% of her health"),
        PotionFx::Phoenix(pc) => format!("rise again at {pc}%"),
        PotionFx::Ready(mask) if mask == READY_ALL => "every skill is ready again, the ultimate too".into(),
        PotionFx::Ready(_) => "her two skills are ready again".into(),
        PotionFx::Effect(fx) => {
            let e = &EFFECTS[fx as usize % NFX];
            let mut parts: Vec<String> = Vec::new();
            for (pct, what) in [(e.dmg_pct, "damage"), (e.as_pct, "attack speed"), (e.move_pct, "move speed"), (e.xp_pct, "class XP")] {
                if pct != 0 {
                    parts.push(format!("{pct:+}% {what}"));
                }
            }
            if e.taken_pct != 0 {
                parts.push(format!("{}% less damage taken", -e.taken_pct));
            }
            if e.luck != 0 {
                parts.push(format!("{:+} luck", e.luck));
            }
            if e.unhurt {
                parts.push("unhurt".into());
            }
            format!("{} for {} s", parts.join(", "), secs_of(u32::from(e.ticks)))
        }
    }
}

/// One belt good (a potion, a cooked fish, a bound rune): `name`, `note`, `carried`, `rest_s`; empty for no such id.
pub fn potion_info(id: i32) -> VarDictionary {
    let mut d = VarDictionary::new();
    if let Some(p) = u8::try_from(id).ok().and_then(potion_row) {
        d.set("name", &GString::from(p.name).to_variant());
        d.set("note", &GString::from(potion_note(&p).as_str()).to_variant());
        d.set("carried", i32::from(p.carried));
        d.set("rest_s", secs_of(u32::from(p.rest)));
    }
    d
}

/// Every table of the life skills. `skills` (seven names), `fish` (rows: name, cooked, water, gate, xp, heal, sell),
/// `fish_gates` (the FISHING level each field's ponds ask), `metals` (rows: name, ore_gate, bar_gate, embers, xp,
/// forge_xp, ore_sell, bar_sell), `forge_bars` and `forge_slot_gate` (by gear slot), `bound` (rows: name, note, gate,
/// essence, embers, xp, carried, rest_s) and the lone numbers by their core names in lower case.
pub fn life_tables() -> VarDictionary {
    let mut d = VarDictionary::new();
    d.set("skills", &names(&LIFE_SKILLS));
    let mut fish = VarArray::new();
    for (i, f) in FISH.iter().enumerate() {
        let mut r = VarDictionary::new();
        r.set("name", &GString::from(f.name).to_variant());
        r.set("cooked", &GString::from(f.cooked).to_variant());
        r.set("water", i32::from(f.water));
        r.set("gate", i32::from(f.gate));
        r.set("xp", i32::from(f.xp));
        r.set("heal", i32::from(f.heal));
        r.set("sell", life_sell(MAT_FISH + i as u32).unwrap_or(0) as i64);
        fish.push(&r.to_variant());
    }
    d.set("fish", &fish.to_variant());
    d.set("fish_gates", &nums((0..6u8).map(|f| i64::from(fish_gate(f)))));
    let mut metals = VarArray::new();
    for (t, name) in METALS.iter().enumerate() {
        let mut r = VarDictionary::new();
        r.set("name", &GString::from(*name).to_variant());
        r.set("ore_gate", i32::from(ORE_GATE[t]));
        r.set("bar_gate", i32::from(BAR_GATE[t]));
        r.set("embers", SMELT_EMBERS[t] as i64);
        r.set("xp", i32::from(SMELT_XP[t]));
        r.set("forge_xp", i32::from(FORGE_XP[t]));
        r.set("ore_sell", ORE_SELL[t] as i64);
        r.set("bar_sell", BAR_SELL[t] as i64);
        metals.push(&r.to_variant());
    }
    d.set("metals", &metals.to_variant());
    d.set("forge_bars", &nums(FORGE_BARS.iter().map(|&b| b as i64)));
    d.set("forge_slot_gate", &nums(FORGE_SLOT_GATE.iter().map(|&g| i64::from(g))));
    let mut bound = VarArray::new();
    for (i, b) in BOUND.iter().enumerate() {
        let mut r = VarDictionary::new();
        let row = potion_row(BOUND_BASE + i as u8).expect("a bound rune's row");
        r.set("name", &GString::from(b.name).to_variant());
        r.set("note", &GString::from(potion_note(&row).as_str()).to_variant());
        r.set("gate", i32::from(b.gate));
        r.set("essence", i32::from(b.essence));
        r.set("embers", i32::from(b.embers));
        r.set("xp", i32::from(b.xp));
        r.set("carried", i32::from(b.carried));
        r.set("rest_s", secs_of(u32::from(b.rest)));
        bound.push(&r.to_variant());
    }
    d.set("bound", &bound.to_variant());
    for (k, v) in [
        ("food_base", i64::from(FOOD_BASE)),
        ("bound_base", i64::from(BOUND_BASE)),
        ("food_carried", i64::from(FOOD_CARRIED)),
        ("mat_fish", i64::from(MAT_FISH)),
        ("mat_ore", i64::from(MAT_ORE)),
        ("mat_bar", i64::from(MAT_BAR)),
        ("mat_essence", i64::from(MAT_ESSENCE)),
        ("essence_sell", ESSENCE_SELL as i64),
        ("smelt_ore", SMELT_ORE as i64),
        ("cook_ok_pct", i64::from(COOK_OK_PCT)),
        ("cook_ok_step_halves", i64::from(COOK_OK_STEP_HALVES)),
        ("fish_second_pct", i64::from(FISH_SECOND_PCT)),
        ("bite_min_ms", i64::from(realm_core::reel::BITE_MIN_MS)),
        ("hook_ms", i64::from(realm_core::reel::HOOK_MS)),
        ("hook_ticks", i64::from(realm_core::reel::HOOK_TICKS)),
        ("misses_stop", i64::from(realm_core::reel::MISSES_STOP)),
        ("reel_step_ms", i64::from(realm_core::reel::REEL_STEP_MS)),
        ("reel_track", i64::from(realm_core::reel::REEL_TRACK)),
        ("reel_full", i64::from(realm_core::reel::REEL_FULL)),
        ("reel_max_steps", i64::from(realm_core::reel::REEL_MAX_STEPS)),
        ("reel_going", i64::from(realm_core::reel::REEL_GOING)),
        ("reel_landed", i64::from(realm_core::reel::REEL_LANDED)),
        ("forge_coin_base", FORGE_COIN_BASE as i64),
        ("forge_coin_per_level", FORGE_COIN_PER_LEVEL as i64),
        ("forge_rare_pct", i64::from(FORGE_RARE_PCT)),
        ("forge_rare_step", i64::from(FORGE_RARE_STEP)),
        ("forge_rare_max", i64::from(FORGE_RARE_MAX)),
        ("forge_epic_from", i64::from(FORGE_EPIC_FROM)),
        ("forge_epic_every", i64::from(FORGE_EPIC_EVERY)),
        ("forge_epic_max", i64::from(FORGE_EPIC_MAX)),
        ("level_max", i64::from(GATHER_LEVEL_MAX)),
        ("node_fish", i64::from(NODE_FISH)),
        ("node_cairn", i64::from(NODE_CAIRN)),
    ] {
        d.set(k, v);
    }
    d.set("food_rest_s", secs_of(u32::from(FOOD_REST)));
    d.set("node_work_s", &NODE_WORK.iter().map(|&t| secs_of(t) as f32).collect::<PackedFloat32Array>().to_variant());
    d
}
