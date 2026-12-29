//! A saved hero turned into the `Sheet` the field needs (rules section 2), and class XP into class levels.

use realm_core::tables::{potion_row, BELT, CLASS_XP, CLASS_LEVEL_MAX, NBONUS, NODE_SKILLS, NONE, P_NONE, CLASSES, RACES};
use realm_core::Sheet;
use realm_store::{Hero, Owner, PlaceKind, Result, StackClass, StackKind, Store};

/// The sheet of a hero: class, job, race and level from her row, spent points as points, gear from what she
/// wears summed by the loot rules' own `realm_loot::gear::gear_stats` (item lines raised 3% a smith's plus, and
/// the gems and monster cards in her sockets; the one sum for every field, duel and home), the bonuses of those
/// gems by `realm_loot::gear::gear_bonus`, the weapon level from her best worn item, and her belt filled from her
/// bag (a slot is empty when the bag holds none).
pub fn sheet_of(store: &dyn Store, h: &Hero) -> Result<Sheet> {
    let p = &h.progress;
    let worn = store.items_at(PlaceKind::Worn, h.id)?;
    let gear_level = worn.iter().map(|it| it.spec.item_level).max().unwrap_or(0);
    let look = worn_look(h, &worn);
    let gear = gear_stats_of(&worn);
    let mut points = [0u16; 6];
    points.copy_from_slice(&p.stats);
    let bag = store.stacks(Owner::bag(h.id))?;
    let mut belt = [(P_NONE, 0u8); BELT];
    for (slot, &kind) in p.belt.iter().enumerate() {
        let k = StackKind(kind);
        if kind == 0 || k.class() != Some(StackClass::Potion) {
            continue;
        }
        let pid = (kind - 100) as usize;
        let Some(row) = potion_row(pid as u8) else { continue };
        let have = bag.iter().find(|(sk, _)| *sk == k).map_or(0, |(_, n)| *n);
        let charges = have.min(row.carried as u64) as u8;
        if charges > 0 {
            belt[slot] = (pid as u8, charges);
        }
    }
    let level = p.class_level.clamp(1, CLASS_LEVEL_MAX as u16) as u8;
    // Her mount and pet from the stable (a choice the core's tables no longer have reads as none).
    let mut stable = store.stable(h.id)?;
    if realm_core::tables::mount_row(stable.mount).is_none() {
        stable.mount = 0;
    }
    if realm_core::tables::pet_row(stable.pet).is_none() {
        stable.pet = 0;
    }
    Ok(Sheet {
        class: h.class.min(CLASSES.len() as u8 - 1),
        job: if (p.job as usize) < realm_core::tables::JOBS.len() { p.job } else { NONE },
        race: h.race % RACES.len() as u8,
        class_level: level,
        points,
        gear,
        gear_level: gear_level.clamp(1, CLASS_LEVEL_MAX as u16) as u8,
        bonus: gear_bonus_of(&worn),
        belt,
        look,
        class_xp: p.class_xp,
        picks: p.picks & (realm_core::tables::PICK_ALT1 | realm_core::tables::PICK_ALT2),
        gather: std::array::from_fn::<u8, NODE_SKILLS, _>(|s| crate::life::skill_level(p, s)),
        mount: stable.mount,
        pet: stable.pet,
        walk_pct: realm_core::tables::WALK_PCT_NORMAL,
        wears: wears_of(&worn),
    })
}

/// The gear slot whose item shows on her figure (realm_store `ItemSpec::gear_slot`: BODY).
const BODY_SLOT: u8 = realm_core::tables::SLOT_BODY;
const WEAPON_SLOT: u8 = realm_core::tables::SLOT_WEAPON;

/// Her look as others see her (rules 2, looks): her choices, and the armour she wears on her figure: the tier of her
/// body armour + 1 (`realm_core::looks::with_worn`; an item's base is slot x 100 + tier x 10 + variant), 0 without.
pub fn worn_look(h: &Hero, worn: &[realm_store::Item]) -> u32 {
    let tier = worn.iter().find(|it| it.spec.gear_slot == BODY_SLOT).map_or(0, |it| (it.spec.base / 10 % 10) as u8 + 1);
    realm_core::looks::with_worn(realm_core::looks::shown(h.race, h.class, h.look), tier)
}

/// What shows of her gear on her figure (`realm_core::wears`): the kind of her weapon, the weight of her body armour
/// (`realm_core::tables::GEAR_KINDS` by the base's variant), and whether either is PRISMATIC.
pub fn wears_of(worn: &[realm_store::Item]) -> u32 {
    let kind = |slot: u8| worn.iter().find(|it| it.spec.gear_slot == slot && it.spec.base / 100 == slot as u32);
    let weapon = kind(WEAPON_SLOT).and_then(|it| realm_core::tables::gear_kind(it.spec.base).map(|_| (it.spec.base % 10) as u8));
    let body = kind(BODY_SLOT).and_then(|it| realm_core::tables::gear_kind(it.spec.base)).map(|g| g.weight);
    let prismatic = [WEAPON_SLOT, BODY_SLOT].iter().any(|s| kind(*s).is_some_and(|it| it.spec.rarity == realm_loot::tables::PRISMATIC));
    realm_core::wears::pack(weapon, body, prismatic)
}

/// `wears_of` with her worn items read from the store.
pub fn seen_wears(store: &dyn Store, h: &Hero) -> Result<u32> {
    Ok(wears_of(&store.items_at(PlaceKind::Worn, h.id)?))
}

/// `worn_look` with her worn items read from the store.
pub fn seen_look(store: &dyn Store, h: &Hero) -> Result<u32> {
    Ok(worn_look(h, &store.items_at(PlaceKind::Worn, h.id)?))
}

/// The six gear stats of what a hero wears: `realm_loot::gear::gear_stats` over her worn items and their sockets.
pub fn gear_stats_of(worn: &[realm_store::Item]) -> [u16; 6] {
    let pairs: Vec<_> = worn.iter().map(|it| (it.spec.clone(), it.socketed.clone())).collect();
    realm_loot::gear::gear_stats(&pairs)
}

/// What the gems in what she wears add beyond the six attributes (`realm_core::tables::BONUSES`), before the caps
/// the core puts on each: `realm_loot::gear::gear_bonus` over her worn items and their sockets.
pub fn gear_bonus_of(worn: &[realm_store::Item]) -> [u16; NBONUS] {
    let pairs: Vec<_> = worn.iter().map(|it| (it.spec.clone(), it.socketed.clone())).collect();
    realm_loot::gear::gear_bonus(&pairs)
}

/// Total class XP needed to reach `level` (1 needs none). `CLASS_XP[L - 1]` is the step from L to L + 1.
pub fn xp_to_reach(level: u16) -> u64 {
    CLASS_XP.iter().take(level.saturating_sub(1) as usize).map(|&x| x as u64).sum()
}

/// The class level a total of class XP is worth (at most 60).
pub fn level_for_xp(total: u64) -> u16 {
    let mut level = 1u16;
    let mut need = 0u64;
    while (level as usize) <= CLASS_XP.len() && level < CLASS_LEVEL_MAX as u16 {
        need += CLASS_XP[level as usize - 1] as u64;
        if total < need {
            break;
        }
        level += 1;
    }
    level
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn class_levels_follow_the_xp_table() {
        assert_eq!(level_for_xp(0), 1);
        assert_eq!(level_for_xp(CLASS_XP[0] as u64 - 1), 1);
        assert_eq!(level_for_xp(CLASS_XP[0] as u64), 2);
        for l in 1..=60u16 {
            assert_eq!(level_for_xp(xp_to_reach(l)), l, "level {l}");
            if l > 1 {
                assert_eq!(level_for_xp(xp_to_reach(l) - 1), l - 1);
            }
        }
        assert_eq!(level_for_xp(u64::MAX / 2), 60, "level 60 is the top");
    }
}
