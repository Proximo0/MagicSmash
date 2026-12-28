//! The stat sheet's words (rules section 2): what every attribute, bonus, skill, weapon, passive and gathering
//! skill does, in numbers, written from the table rows themselves so the text cannot drift from the rules. The
//! client shows these on the hero sheet and in its tooltips and writes none of its own.

use super::*;
use crate::MAX_CDR_PCT;

/// Ticks as seconds: "8 s", and tenths with a point when it is not a whole second.
pub fn secs_text(ticks: u32) -> String {
    let tenths = ticks * 10 / TICK_HZ;
    if tenths % 10 == 0 { format!("{} s", tenths / 10) } else { format!("{}.{} s", tenths / 10, tenths % 10) }
}

/// A skill's rank at a class level: `1 + (class level - its level) / 10`, at most `RANK_MAX`; 0 before she has it.
pub fn skill_rank(skill: u8, class_level: u8) -> u8 {
    match SKILLS.get(skill as usize) {
        Some(s) if class_level >= s.level => (1 + (class_level - s.level) / RANK_LEVELS).min(RANK_MAX),
        _ => 0,
    }
}

/// What her attributes come to now, as the sheet says under each total: "+68% damage".
pub fn attribute_now(attribute: usize, total: u32) -> String {
    match attribute {
        MIGHT => format!("+{}% damage", MIGHT_PCT as u32 * total),
        FOCUS => format!("attacks {}% faster", FOCUS_PCT as u32 * total),
        SWIFT => format!("walks {}% faster", (SWIFT_PCT as u32 * total).min(SWIFT_CAP_PCT as u32)),
        VIGOR => format!("+{}% health", VIGOR_PCT * total),
        WARD => format!("takes {}% less damage", (WARD_PCT as u32 * total).min(WARD_CAP_PCT as u32)),
        _ => format!("+{}% coin, +{}% item drops", FORTUNE_COIN_PCT * total, FORTUNE_LUCK as u32 * total),
    }
}

/// A bonus as the sheet writes it, under its cap: "12%", and tenths with a point for LIFE STEAL and HEALTH REGEN.
pub fn bonus_now(bonus: usize, value: u32) -> String {
    let row = &BONUSES[bonus % NBONUS];
    let v = capped(bonus % NBONUS, value);
    if row.tenths { format!("{}.{}%", v / 10, v % 10) } else { format!("{v}%") }
}

/// What a timed effect does while it lasts, said of her ("deals 25% more damage and attacks 25% faster") or of
/// several (`many`: "deal 25% more damage and attack 25% faster").
pub fn effect_words(fx: u8, many: bool) -> String {
    let Some(e) = EFFECTS.get(fx as usize) else { return String::new() };
    let v = |one: &'static str, more: &'static str| if many { more } else { one };
    let mut parts: Vec<String> = Vec::new();
    if e.dmg_pct != 0 {
        parts.push(format!("{} {}% more damage", v("deals", "deal"), e.dmg_pct));
    }
    if e.as_pct != 0 {
        parts.push(format!("{} {}% faster", v("attacks", "attack"), e.as_pct));
    }
    if e.move_pct != 0 {
        parts.push(format!("{} {}% faster", v("walks", "walk"), e.move_pct));
    }
    if e.taken_pct != 0 {
        parts.push(format!("{} {}% less damage", v("takes", "take"), -e.taken_pct));
    }
    if e.unhurt {
        parts.push("cannot be hurt".into());
    }
    if e.nofall {
        parts.push("cannot fall below 1 health".into());
    }
    if e.xp_pct != 0 {
        parts.push(format!("{} {}% more class XP", v("earns", "earn"), e.xp_pct));
    }
    if e.luck != 0 {
        parts.push(format!("{} {} more luck", v("has", "have"), e.luck));
    }
    match parts.len() {
        0 | 1 => parts.concat(),
        n => format!("{} and {}", parts[..n - 1].join(", "), parts[n - 1]),
    }
}

fn zone_words(zone: u8, rank_pct: u32) -> String {
    let Some(z) = ZONES.get(zone as usize) else { return String::new() };
    let mut s = format!("a circle of {} px for {}", z.px, secs_text(z.ticks as u32));
    if z.dmg_s > 0 {
        s += &format!(" that deals {} damage a second", z.dmg_s * rank_pct / 100);
    }
    if z.heal_s > 0 {
        s += &format!(" and heals allies in it {}% of their health a second", z.heal_s);
    }
    if z.slow {
        s += " that slows the monsters in it";
    }
    if z.fx != NONE {
        s += &format!(" in which allies {}", effect_words(z.fx, true));
    }
    s
}

/// What a skill does at a class level (its rank's numbers), with how often it is ready when her skills are
/// `cdr_pct` percent sooner. Damage is the skill's own, before her POWER and class level.
pub fn skill_note(skill: u8, class_level: u8, cdr_pct: u32) -> String {
    let Some(s) = SKILLS.get(skill as usize) else { return String::new() };
    let rank = skill_rank(skill, class_level).max(1) as u32;
    let rp = 100 + RANK_PCT * (rank - 1);
    let stun = |t: u8| if t > 0 { format!(" and stuns for {}", secs_text(t as u32)) } else { String::new() };
    let what = match s.act {
        Act::HealSelf { pct } => format!("Heals her for {}% of her health", pct * rp / 100),
        Act::SelfEffect { fx } => {
            let t = secs_text(EFFECTS[fx as usize].ticks as u32 * rp / 100);
            match fx {
                FX_PROVOKE => format!("Every monster near turns on her. For {t} she {}", effect_words(fx, false)),
                FX_DEADEYE => format!("For {t} her arrows pass through everything and deal double damage"),
                FX_CRUSADE => format!("For {t} SMITE strikes {CRUSADE_TARGETS} targets and she {}", effect_words(fx, false)),
                _ => format!("For {t} she {}", effect_words(fx, false)),
            }
        }
        Act::GroupEffect { px, fx } => {
            format!("For {} she and every ally within {px} px {}", secs_text(EFFECTS[fx as usize].ticks as u32 * rp / 100), effect_words(fx, true))
        }
        Act::GroupHeal { px, pct } => format!("Heals every ally within {px} px for {}% of their health and raises the downed among them", pct * rp / 100),
        Act::Ring { px, dmg, stun: t } => format!("Strikes every monster within {px} px for {} damage{}", dmg * rp / 100, stun(t)),
        Act::Thick { reach, px, dmg, delay, count, .. } if count > 1 => {
            format!("{count} blasts of {px} px on the thickest crowds within {reach} px, {} damage each, the first landing after {}", dmg * rp / 100, secs_text(delay as u32))
        }
        Act::Thick { reach, px, dmg, delay, .. } => {
            format!("A blast of {px} px on the thickest crowd within {reach} px for {} damage, landing after {}", dmg * rp / 100, secs_text(delay as u32))
        }
        Act::Volley { n, deg } => format!("Looses {n} shots of her weapon in a fan of {deg} degrees"),
        Act::Dash { len, dmg, stun: t, along_move, zone } => {
            let way = if along_move { "the way she walks" } else { "at the nearest monster" };
            let left = if zone != NONE { format!(", leaving {}", zone_words(zone, rp)) } else { String::new() };
            format!("Dashes {len} px {way}, unhurt, striking what she passes for {} damage{}{left}", dmg * rp / 100, stun(t))
        }
        Act::Zone { zone, reach } => {
            let at = if reach > 0 { format!("On the thickest crowd within {reach} px") } else { "Round her".to_string() };
            format!("{at}: {}", zone_words(zone, rp))
        }
        Act::Pull { px, pull, dmg, stun: t } => {
            format!("Strikes every monster within {px} px for {} damage{} and drags each {pull} px toward her", dmg * rp / 100, stun(t))
        }
        Act::Curse { px, ticks } => {
            format!("Curses every monster within {px} px for {}: it takes {}% more damage from everyone", secs_text(ticks as u32 * rp / 100), CURSE_TAKEN_PCT - 100)
        }
    };
    let ready = (s.cooldown * (100 - cdr_pct.min(MAX_CDR_PCT)) / 100).max(1);
    format!("{what}. Ready every {}.", secs_text(ready))
}

/// A class's weapon in numbers: its name, its shape, its damage and how often it strikes.
pub fn weapon_note(class: u8) -> String {
    let Some(c) = CLASSES.get(class as usize) else { return String::new() };
    let w = &c.weapon;
    let shape = match w.shape {
        Shape::Arc { deg, px } => format!("an arc of {deg} degrees, {px} px long"),
        Shape::Ring { px } => format!("a ring of {px} px round her"),
        Shape::Bolt { reach, pierce, burst } => {
            let mut s = format!("a bolt that flies {reach} px");
            if pierce > 0 {
                s += &format!(" and strikes up to {} monsters in its line", pierce as u32 + 1);
            }
            if burst > 0 {
                s += &format!(" and bursts {burst} px");
            }
            s
        }
        Shape::Drop { reach, px, delay } => format!("a blast of {px} px on the nearest monster within {reach} px, landing after {}", secs_text(delay as u32)),
    };
    let push = if w.push_px > 0 { format!(", pushing back {} px", w.push_px) } else { String::new() };
    let slow = if w.slow > 0 { format!(" and slowing what it strikes for {}", secs_text(w.slow as u32)) } else { String::new() };
    format!("{}: {shape}, {} damage every {}{push}{slow}.", w.name, w.damage, secs_text(w.every))
}

/// A class's or a job's passive in sentences ("" when it has none).
pub fn passive_note(p: &Passive) -> String {
    let mut parts: Vec<String> = Vec::new();
    if p.pushed_pct > 0 {
        parts.push(format!("Monsters push her {}% as far.", p.pushed_pct));
    }
    if p.guard_pct > 0 {
        parts.push(format!("She takes {}% less damage from every blow.", p.guard_pct));
    }
    if p.cdr_pct > 0 {
        parts.push(format!("Her skills are ready {}% sooner.", p.cdr_pct));
    }
    if p.move_pct != 0 {
        parts.push(format!("She walks {}% faster.", p.move_pct));
    }
    if p.raise_pct > 0 {
        parts.push(format!("She raises a downed ally in {}% of the time.", 10_000 / p.raise_pct));
    }
    if p.aura_pct > 0 {
        parts.push(format!("Allies within {} px take {}% less damage.", p.aura_px, p.aura_pct));
    }
    if p.heal_pct > 0 {
        parts.push(format!("Each attack heals the most hurt ally within {} px for {}% of her health.", p.heal_px, p.heal_pct));
    }
    if p.threat > 0 {
        parts.push(format!("Threat {}.{}: monsters choose her {}.", p.threat / 10, p.threat % 10, if p.threat >= 20 { "first" } else { "less" }));
    }
    if p.provoke_pull_px > 0 {
        parts.push(format!("PROVOKE also pulls monsters {} px toward her.", p.provoke_pull_px));
    }
    if p.dmg_per_missing > 0 {
        parts.push(format!("+1% damage for every {}% of her health that is missing.", p.dmg_per_missing));
    }
    if p.second_burst_pct > 0 {
        parts.push(format!("Her bolt bursts a second time for {}% of its damage.", p.second_burst_pct));
    }
    if p.pierce > 0 {
        parts.push(format!("Her arrows strike up to {} monsters in their line.", p.pierce as u32 + 1));
    }
    if p.reach_pct > 0 {
        parts.push(format!("Her weapon reaches {}% farther.", p.reach_pct));
    }
    if p.elite_pct > 0 {
        parts.push(format!("+{}% damage to ELITES, CHAMPIONS and bosses.", p.elite_pct));
    }
    if p.shield_under_pct > 0 {
        parts.push(format!("Her heals also shield an ally under {}% health for {}.", p.shield_under_pct, secs_text(EFFECTS[FX_SHIELD as usize].ticks as u32)));
    }
    if p.weapon_dmg_mul_pct > 0 {
        parts.push(format!("Her weapon deals {}% of its damage.", p.weapon_dmg_mul_pct));
    }
    if p.heal_mul_pct > 0 {
        parts.push(format!("Her weapon heals {}% as much.", p.heal_mul_pct));
    }
    if p.ally_dmg_pct > 0 {
        parts.push(format!("+{}% damage for each ally within {} px, at most {}%.", p.ally_dmg_pct, p.ally_px, p.ally_dmg_max));
    }
    parts.join(" ")
}

/// A class's passive ("" for the NOVICE, who has none).
pub fn class_note(class: u8) -> String {
    CLASSES.get(class as usize).map(|c| passive_note(&c.passive)).unwrap_or_default()
}

/// A job's passive. The HEXER's is the curse rule, which is no number of her own.
pub fn job_note(job: u8) -> String {
    let Some(j) = JOBS.get(job as usize) else { return String::new() };
    if job == J_HEXER {
        return format!("Monsters she has cursed take {}% more damage from everyone.", CURSE_TAKEN_PCT - 100);
    }
    passive_note(&j.passive)
}

/// What a node of each kind gives, for the gathering skills' lines.
pub const GATHER_WORKS: [&str; 3] = ["ember veins, for EMBERS and now and then a gem", "seams, for the field's own material", "nightshade, for HEALING DRAUGHTS"];
/// Each gathering skill level past the first grows what a node gives by this percent (the loot crate's roll).
pub const GATHER_YIELD_PCT: u32 = 2;
/// Nightshade gives a second draught one time in this (the loot crate's roll; LUCK and GATHER LUCK raise it), and
/// each herblore level past the first gives one in a further one in `HERB_SKILL_IN` of the rest.
pub const HERB_SECOND_ONE_IN: u32 = 4;
pub const HERB_SKILL_IN: u32 = 200;

/// A gathering skill at a level, in numbers: what it works, how long a node takes and how much more it gives.
pub fn gather_note(skill: usize, level: u8) -> String {
    let k = skill % 3;
    let l = level.clamp(1, GATHER_LEVEL_MAX) as u32 - 1;
    let work = secs_text(node_work(k as u8, level.max(1)));
    let more = if k == NODE_HERB as usize {
        match l * 100 / HERB_SKILL_IN {
            0 => format!("a second draught 1 time in {HERB_SECOND_ONE_IN}"),
            rest => format!("a second draught 1 time in {HERB_SECOND_ONE_IN} and, by her level, in {rest}% of the rest"),
        }
    } else if l == 0 {
        format!("and each level adds {GATHER_YIELD_PCT}% to what a node gives")
    } else {
        format!("{}% more from each", GATHER_YIELD_PCT * l)
    };
    format!("Works {}. At level {}: {work} a node, {more}.", GATHER_WORKS[k], l + 1)
}
