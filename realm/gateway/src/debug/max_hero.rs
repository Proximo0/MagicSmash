//! The debug menu's MAX HERO (Curtis: "max level max geared character that is final class"): in one press, on a
//! test server only (`debug::cheat` checks), her class level 60 with its XP, the points spent as the bench hero
//! spends them, THE CLASS TRIAL passed and her class's first job taken (the top of her class), and six PRISMATIC
//! pieces of item level 60 at the smith's last plus, every socket they can have open and holding a PERFECT gem.
//! Skills come with the level, so every one of hers is learned. What she wore goes to her bag (her mail when the bag
//! is full).

use crate::gateway::Gateway;
use realm_core::tables::{CLASSES, CLASS_LEVEL_MAX, GEM_KINDS, GEM_TIERS, NONE, RACES};
use realm_loot::gear::{base_id, line_value, socket_cap, socket_effect};
use realm_loot::tables::{BASE_TIER_NAMES, BASE_VARIANTS, MAX_ITEM_LEVEL, PLUS_MAX, PRISMATIC};
use realm_store::*;

/// The six pieces MAX HERO puts on her, in slot order: the top tier of base, her class's weapon.
pub fn best_gear(class: u8) -> Vec<ItemSpec> {
    let level = MAX_ITEM_LEVEL as u16;
    let tier = BASE_TIER_NAMES.len() as u8 - 1;
    (0..6u8)
        .map(|slot| {
            let variant = if slot == 0 { class.min(BASE_VARIANTS[0].len() as u8 - 1) } else { 0 };
            let points = line_value(level, PRISMATIC);
            ItemSpec {
                base: base_id(slot, tier, variant),
                gear_slot: slot,
                item_level: level,
                rarity: PRISMATIC,
                lines: (0..6).map(|a| (a, points)).collect(),
                sockets: socket_cap(slot, level),
                plus: PLUS_MAX,
                bound: false,
            }
        })
        .collect()
}

/// The PERFECT gem for socket `k` of a piece worn in `slot`: the kinds that do something there, in turn.
pub fn gem_for(slot: u8, k: u8) -> StackKind {
    let fits: Vec<u32> = (0..GEM_KINDS as u32).filter(|&g| socket_effect(StackKind::gem(g, GEM_TIERS as u32), slot).is_some()).collect();
    let g = fits.get(k as usize % fits.len().max(1)).copied().unwrap_or(0);
    StackKind::gem(g, GEM_TIERS as u32)
}

/// Makes `h` the most a hero of her class can be; returns the panel's line.
pub fn max_hero(gw: &Gateway, h: &Hero) -> Result<String> {
    let hero = h.id;
    let class = h.class.min(CLASSES.len() as u8 - 1);
    // The level, its XP and the points: spent as the bench hero spends hers (`Sheet::bench`).
    let top = CLASS_LEVEL_MAX as u16;
    let mut p = h.progress.clone();
    p.class_level = p.class_level.max(top);
    p.class_xp = p.class_xp.max(crate::sheet::xp_to_reach(top));
    p.stats = realm_core::Sheet::bench(class, h.race % RACES.len() as u8, CLASS_LEVEL_MAX).points;
    p.unspent = 0;
    gw.server(Cmd::HeroSave { hero, progress: p })?;
    // The final class: the trial passed and the class's first job, unless she has one of hers already.
    if !gw.store.feats(hero)?.contains(&feats::CLASS_TRIAL) {
        gw.server(Cmd::HeroFeat { hero, feat: feats::CLASS_TRIAL })?;
    }
    let row = &CLASSES[class as usize];
    let job = if row.jobs.contains(&h.progress.job) { h.progress.job } else { row.jobs[0] };
    if job != NONE && job != h.progress.job {
        gw.server(Cmd::TakeJob { hero, job, price: 0 })?;
    }
    // The gear: what she wore goes to the bag (or her mail), the best goes on, and every socket gets its gem.
    for it in gw.store.items_at(PlaceKind::Worn, hero)? {
        if gw.server(Cmd::MoveItem { item: it.id, to: Dest::bag(hero) }).is_err() {
            gw.server(Cmd::MoveItem { item: it.id, to: Dest::any(PlaceKind::Mail, hero) })?;
        }
    }
    let mut gems = 0;
    for spec in best_gear(class) {
        let (slot, sockets) = (spec.gear_slot, spec.sockets);
        let Reply::Item(item, _) = gw.server(Cmd::Mint { to: Dest::at(PlaceKind::Worn, hero, 0, slot as u32), spec, reason: "grant".into() })? else {
            continue;
        };
        for k in 0..sockets {
            let kind = gem_for(slot, k);
            gw.server(Cmd::StackCredit { to: Owner::bag(hero), kind, count: 1, minted: true, reason: "grant".into() })?;
            gw.server(Cmd::Socket { hero, item, socket: k, kind })?;
            gems += 1;
        }
    }
    let job_name = realm_core::tables::JOBS.get(job as usize).map_or("", |j| j.name);
    Ok(format!("{} is a level {top} {job_name} in six PRISMATIC pieces with {gems} PERFECT gems", h.name))
}
