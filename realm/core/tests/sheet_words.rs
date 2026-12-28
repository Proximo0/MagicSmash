//! The stat sheet's words and the gem table (rules sections 2 and 9): every skill, weapon, passive, gathering
//! skill and gem has its line, and each line quotes the row it describes.

use realm_core::tables::*;

#[test]
fn every_skill_has_a_note_with_its_own_numbers() {
    for (id, s) in SKILLS.iter().enumerate() {
        let note = skill_note(id as u8, s.level, 0);
        assert!(note.len() > 20 && note.ends_with('.'), "{}: {note}", s.name);
        assert!(note.contains(&format!("Ready every {}.", secs_text(s.cooldown))), "{}: {note}", s.name);
        assert!(!note.contains("  ") && !note.contains(".."), "{}: {note}", s.name);
    }
    // The numbers are the row's, grown by the rank.
    assert_eq!(skill_note(S_WHIRL, 1, 0), "Strikes every monster within 90 px for 80 damage. Ready every 8 s.");
    assert_eq!(skill_note(S_WHIRL, 21, 0), "Strikes every monster within 90 px for 104 damage. Ready every 8 s.", "rank 3 adds 30%");
    assert_eq!(skill_note(S_SECOND_WIND, 1, 0), "Heals her for 40% of her health. Ready every 20 s.");
    assert_eq!(skill_note(S_SECOND_WIND, 1, 50), "Heals her for 40% of her health. Ready every 10 s.", "COOLDOWN shortens it");
    assert!(skill_note(S_CHARGE, 10, 0).starts_with("Dashes 200 px at the nearest monster, unhurt, striking what she passes for 80 damage and stuns for 1 s."));
    assert!(skill_note(S_PROVOKE, 15, 0).contains("takes 50% less damage"));
    assert!(skill_note(U_BENEDICTION, 40, 0).contains("within 300 px deal 25% more damage and attack 25% faster"));
    assert_eq!(skill_note(U_DEADEYE, 40, 0), "For 8 s her arrows pass through everything and deal double damage. Ready every 90 s.");
    assert_eq!(skill_note(U_CRUSADE, 40, 0), "For 10 s SMITE strikes 3 targets and she walks 30% faster. Ready every 90 s.");
    assert_eq!(skill_note(S_AEGIS, 15, 0), "For 3 s she and every ally within 120 px cannot be hurt. Ready every 45 s.");
    assert!(skill_note(S_METEOR, 15, 0).starts_with("A blast of 140 px on the thickest crowd within 400 px for 400 damage, landing after 1.5 s."));
    assert!(skill_note(U_CATACLYSM, 40, 0).starts_with("5 blasts of 140 px on the thickest crowds within 500 px, 400 damage each"));
    assert!(skill_note(S_CONSECRATE, 10, 0).contains("a circle of 140 px for 8 s that deals 20 damage a second and heals allies in it 4% of their health a second"));
    assert!(skill_note(U_RAMPART, 40, 0).contains("in which allies take 40% less damage"));
    assert!(skill_note(S_PENANCE, 15, 0).contains("takes 15% more damage from everyone"));
    assert_eq!(skill_rank(S_WHIRL, 1), 1);
    assert_eq!(skill_rank(S_CHARGE, 9), 0, "not hers yet");
    assert_eq!(skill_rank(S_CHARGE, 60), RANK_MAX);
}

#[test]
fn weapons_passives_and_gathering_read_from_their_rows() {
    assert_eq!(weapon_note(NOVICE), "DIRK: an arc of 90 degrees, 48 px long, 14 damage every 0.6 s.");
    assert_eq!(weapon_note(KNIGHT), "CLEAVE: an arc of 110 degrees, 72 px long, 30 damage every 0.5 s, pushing back 12 px.");
    assert!(weapon_note(ARCHER).contains("a bolt that flies 400 px and strikes up to 5 monsters in its line"));
    assert!(job_note(J_RANGER).contains("Her arrows strike up to 9 monsters in their line."));
    assert!(weapon_note(MAGE).contains("bursts 60 px"));
    assert_eq!(class_note(NOVICE), "");
    assert_eq!(class_note(MAGE), "Her skills are ready 15% sooner.");
    assert_eq!(class_note(KNIGHT), "Monsters push her 50% as far. She takes 15% less damage from every blow.");
    assert_eq!(class_note(PRIEST), "She raises a downed ally in 50% of the time. Each attack heals the most hurt ally within 160 px for 3% of her health.");
    for j in 0..JOBS.len() as u8 {
        assert!(job_note(j).ends_with('.'), "{}", JOBS[j as usize].name);
    }
    assert!(job_note(J_HEXER).contains("15% more damage"));
    assert_eq!(gather_note(0, 1), "Works ember veins, for EMBERS and now and then a gem. At level 1: 3 s a node, and each level adds 2% to what a node gives.");
    assert_eq!(gather_note(1, 51), "Works seams, for the field's own material. At level 51: 2 s a node, 100% more from each.");
    assert!(gather_note(2, 1).ends_with("a second draught 1 time in 4."));
    assert!(gather_note(2, 99).ends_with("a second draught 1 time in 4 and, by her level, in 49% of the rest."));
    assert_eq!(attribute_now(MIGHT, 34), "+68% damage");
    assert_eq!(attribute_now(SWIFT, 90), "walks 40% faster", "the cap shows");
    assert_eq!(attribute_now(WARD, 75), "takes 60% less damage");
    assert_eq!(attribute_now(FORTUNE, 10), "+30% coin, +10% item drops");
    assert_eq!(bonus_now(B_CRIT, 12), "12%");
    assert_eq!(bonus_now(B_CRIT, 80), "50%", "over the cap reads as the cap");
    assert_eq!(bonus_now(B_LEECH, 15), "1.5%");
    assert_eq!(bonus_now(B_REGEN, 4), "0.4%");
}

#[test]
fn every_gem_adds_something_in_every_place_and_more_with_each_quality() {
    let mut attributes = [false; 6];
    let mut bonuses = [false; NBONUS];
    for kind in 0..GEM_KINDS as u8 {
        for slot in 0..6u8 {
            let mut last = 0;
            for tier in 1..=GEM_TIERS as u8 {
                let (stat, n) = gem_effect(kind, tier, slot).unwrap();
                assert!(n > last, "{} {tier} in slot {slot}", GEM_NAMES[kind as usize]);
                last = n;
                match stat {
                    GemStat::Attribute(a) => attributes[a] = true,
                    GemStat::Bonus(b) => {
                        bonuses[b] = true;
                        assert!(n <= BONUSES[b].cap, "one gem is under the cap");
                    }
                }
            }
        }
        assert!(gem_effect(kind, 0, 0).is_none() && gem_effect(kind, 6, 0).is_none());
    }
    assert!(gem_effect(GEM_KINDS as u8, 1, 0).is_none());
    assert!(attributes.iter().all(|a| *a), "every attribute has its gem: {attributes:?}");
    assert!(bonuses.iter().all(|b| *b), "every bonus has its gem: {bonuses:?}");
    // The first six kinds are the old runes of the six attributes, quality for grade: each still adds its
    // attribute's points in the weapon or the armour.
    for kind in 0..6u8 {
        for (tier, points) in [(1u8, 2u16), (2, 4), (3, 7)] {
            let found = [0u8, 1].iter().any(|slot| gem_effect(kind, tier, *slot) == Some((GemStat::Attribute(kind as usize), points)));
            assert!(found, "{} {tier}", GEM_NAMES[kind as usize]);
        }
    }
    assert_eq!(gem_name(RUBY, 1), "CHIPPED RUBY");
    assert_eq!(gem_name(RUBY, 3), "RUBY");
    assert_eq!(gem_name(SKULL, 5), "PERFECT SKULL");
    assert_eq!(gem_lines(RUBY, 3), ["IN A WEAPON: +7 POWER".to_string(), "IN ARMOUR: +15% THORNS".to_string(), "IN A CHARM: +10% ELITE DAMAGE".to_string()]);
    assert_eq!(gem_lines(SKULL, 5)[0], "IN A WEAPON: +1.0% LIFE STEAL");
    assert_eq!(gem_place(0), IN_WEAPON);
    assert_eq!((gem_place(1), gem_place(4)), (IN_ARMOUR, IN_ARMOUR));
    assert_eq!(gem_place(5), IN_CHARM);
    assert!(GEM_ITEM_LEVEL.windows(2).all(|w| w[0] < w[1]));
}
