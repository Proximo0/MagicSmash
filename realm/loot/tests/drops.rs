//! The proof of rules section 9: a million kills across all six fields, every drop rate against the contract.

use realm_core::tables::{B_CRIT, B_GATHER_LUCK, B_GATHER_YIELD, B_THORNS, FIELDS, KINDS, NBONUS};
use realm_core::{CHAMPION, ELITE};
use realm_loot::cards::*;
use realm_loot::gear::*;
use realm_loot::rng::Rng;
use realm_loot::tables::*;
use realm_loot::*;
use realm_store::{ItemSpec, StackKind};

const SECRET: u64 = 0xfeed_beef;

fn key(i: u64) -> RollKey {
	RollKey { field_seed: 7, tick: i as u32, index: (i >> 20) as u32, slot: (i % 13) as u16 }
}

/// |count - n p| within 5 sigma (and a little slack for tiny expectations).
fn near(what: &str, count: u64, n: u64, p: f64) {
	let mean = n as f64 * p;
	let tol = 5.0 * (n as f64 * p * (1.0 - p)).sqrt() + 1.0;
	assert!((count as f64 - mean).abs() <= tol, "{what}: got {count}, expected {mean:.1} +- {tol:.1} (n={n}, p={p})");
}

fn pick_kind(rng: &mut Rng, field: usize) -> u8 {
	let f = &FIELDS[field];
	let total: u32 = (0..f.kind_count as usize).map(|i| KINDS[f.first_kind as usize + i].weight).sum();
	let mut p = rng.below(total as u64) as u32;
	for i in 0..f.kind_count as usize {
		let k = f.first_kind as usize + i;
		if p < KINDS[k].weight {
			return k as u8;
		}
		p -= KINDS[k].weight;
	}
	unreachable!()
}

fn check_item(spec: &realm_store::ItemSpec, field: u8, level: u8, min: u8) {
	assert!(spec.rarity >= min, "rarity {} below {}", spec.rarity, min);
	assert_eq!(spec.item_level, level as u16);
	assert_eq!(spec.lines.len(), RARITY_LINES[spec.rarity as usize]);
	let cap = socket_cap(spec.gear_slot, spec.item_level);
	assert!(spec.sockets <= cap && spec.sockets >= SOCKET_FLOOR[spec.rarity as usize].min(cap), "{} sockets, slot {} level {} rarity {}", spec.sockets, spec.gear_slot, spec.item_level, spec.rarity);
	assert_eq!(spec.plus, 0);
	let mut stats: Vec<u8> = spec.lines.iter().map(|l| l.0).collect();
	stats.sort();
	stats.dedup();
	assert_eq!(stats.len(), spec.lines.len(), "lines draw different stats");
	for (_, pts) in &spec.lines {
		assert_eq!(*pts, line_value(level as u16, spec.rarity));
	}
	assert_eq!(spec.gear_slot as u32, spec.base / 100);
	assert_eq!((spec.base / 10 % 10) as u8, field);
	assert!(spec.lines.iter().all(|l| l.1 >= 1));
}

#[derive(Default, Clone, Copy)]
struct Tier {
	kills: u64,
	items: u64,
	embers: u64,
	material: u64,
	gems: u64,
	keys: u64,
	cards: u64,
	kept_items: u64,
	haul_items: u64,
}

#[test]
fn a_million_kills_match_the_contract() {
	let mut rng = Rng::new(99);
	let mut t = [Tier::default(); 3]; // monster, elite, champion
	let mut keys_by_field = [0u64; 6];
	let mut elites_by_field = [0u64; 6];
	let mut rarity_of_items = [0u64; 5];
	let mut slots = [0u64; 6];
	let mut gem_kinds = [0u64; GEM_KINDS];
	let mut prismatics = 0u64;
	let n = 1_000_000u64;
	for i in 0..n {
		let field = (i % 6) as usize;
		let f = &FIELDS[field];
		let kind = pick_kind(&mut rng, field);
		let level = f.bottom + rng.below((f.top - f.bottom + 1) as u64) as u8;
		let (tier, flags) = match rng.below(2000) {
			0 => (2, CHAMPION),
			x if x % 50 == 1 => (1, ELITE),
			_ => (0, 0),
		};
		t[tier].kills += 1;
		if tier == 1 {
			elites_by_field[field] += 1;
		}
		let min = if tier == 2 { UNCOMMON } else { COMMON };
		let drops = roll(SECRET, &key(i), &Credit::plain(), &Source::Kill { kind, level, flags }, &mut RollGate::new());
		for d in &drops {
			match &d.what {
				// the prismatic roll is its own: counted apart (`prismatic_items_drop_one_kill_in_a_hundred_thousand`)
				What::Item(s) if s.rarity == PRISMATIC => {
					check_item(s, field as u8, level, PRISMATIC);
					assert!(d.kept);
					prismatics += 1;
				}
				What::Item(s) => {
					check_item(s, field as u8, level, min);
					t[tier].items += 1;
					rarity_of_items[s.rarity as usize] += 1;
					slots[s.gear_slot as usize] += 1;
					assert_eq!(d.kept, s.rarity >= RARE, "RARE and better are kept, the rest ride in the haul");
					if d.kept { t[tier].kept_items += 1 } else { t[tier].haul_items += 1 }
				}
				What::Stack(k, c) => match k.class().unwrap() {
					realm_store::StackClass::Material if k.0 == 1000 => {
						t[tier].embers += 1;
						assert!(!d.kept && *c >= 1);
					}
					realm_store::StackClass::Material => {
						t[tier].material += 1;
						assert_eq!(k.0, 1000 + 1 + field as u32);
						assert!(!d.kept);
					}
					realm_store::StackClass::Gem => {
						t[tier].gems += 1;
						let (gem, quality) = k.gem_parts().unwrap();
						gem_kinds[gem as usize] += 1;
						assert_eq!(quality as u32, gem_tier(level, 0, GEM_DROP_MAX), "a gem of the quality its level drops");
						assert!(d.kept && *c == 1);
					}
					realm_store::StackClass::Key => {
						t[tier].keys += 1;
						keys_by_field[field] += 1;
						assert_eq!(k.0, 3000 + field as u32);
					}
					realm_store::StackClass::Card => {
						t[tier].cards += 1;
						assert_eq!(k.0, 5000 + kind as u32, "a kind's own card");
						assert!(d.kept);
					}
					c => panic!("a kill dropped {c:?}"),
				},
			}
		}
	}
	let (m, e, c) = (t[0], t[1], t[2]);
	assert!(m.kills > 900_000 && e.kills > 15_000 && c.kills > 300, "kills {} {} {}", m.kills, e.kills, c.kills);
	// the item roll: monster 1 in 400, ELITE 1 in 20, CHAMPION always
	near("monster item", m.items, m.kills, 1.0 / 400.0);
	near("elite item", e.items, e.kills, 1.0 / 20.0);
	assert_eq!(c.items, c.kills, "a champion always rolls an item");
	// keys and the field's material belong to elites only
	assert_eq!(m.keys + m.material, 0);
	assert_eq!(c.keys, 0);
	// gems: now and then from anything, 1 in 30 from an ELITE, 1 in 4 from a CHAMPION, every kind alike
	near("monster gem", m.gems, m.kills, 1.0 / GEM_MONSTER_ONE_IN as f64);
	near("elite gem", e.gems, e.kills, 1.0 / GEM_ELITE_ONE_IN as f64);
	near("champion gem", c.gems, c.kills, 1.0 / GEM_CHAMPION_ONE_IN as f64);
	let gems: u64 = gem_kinds.iter().sum();
	for (k, n) in gem_kinds.iter().enumerate() {
		near(&format!("gem kind {k}"), *n, gems, 1.0 / GEM_KINDS as f64);
	}
	// a million kills are ten prismatic rolls' worth: a handful, or none
	assert!(prismatics <= 30, "{prismatics} PRISMATIC items in a million kills");
	near("elite material", e.material, e.kills, 0.5);
	near("monster embers", m.embers, m.kills, 1.0 / 8.0);
	assert_eq!(e.embers, e.kills);
	// vault keys: 1 in 150 from an elite of a field whose top level is 20 or more
	assert_eq!(keys_by_field[0], 0, "THE FOOL'S ROAD tops at 10: no keys");
	for f in 1..6 {
		near(&format!("keys field {f}"), keys_by_field[f], elites_by_field[f], 1.0 / 150.0);
	}
	// cards (monster and elite share the 1 in 20,000)
	near("cards", m.cards + e.cards, m.kills + e.kills, 1.0 / 20_000.0);
	// RARE and better are kept, others ride in the haul
	assert_eq!(m.kept_items + e.kept_items + c.kept_items, rarity_of_items[2..].iter().sum::<u64>());
	// rarity: contract shares from the roll itself over many draws (the kills above give too few RELIC)
	let items: u64 = rarity_of_items.iter().sum();
	assert!(items > 3_000, "items {items}");
	for r in 0..2 {
		// champions start at UNCOMMON, so skew COMMON a little low: allow their 500 items
		let p = RARITY_PER_MILLE[r] as f64 / 1000.0;
		let tol = 5.0 * (items as f64 * p * (1.0 - p)).sqrt() + c.kills as f64;
		assert!((rarity_of_items[r] as f64 - items as f64 * p).abs() <= tol, "rarity {r}: {rarity_of_items:?}");
	}
	let mean_slot = items as f64 / 6.0;
	for s in 0..6 {
		assert!((slots[s] as f64 - mean_slot).abs() < 5.0 * (mean_slot).sqrt() + 5.0, "slot {s}: {slots:?}");
	}
}

#[test]
fn rarity_shares_match_the_contract() {
	let mut rng = Rng::new(5);
	let n = 4_000_000u64;
	let mut got = [0u64; 5];
	let mut above = [0u64; 5];
	for _ in 0..n {
		got[roll_rarity(&mut rng, COMMON) as usize] += 1;
	}
	for _ in 0..n {
		above[roll_rarity(&mut rng, UNCOMMON) as usize] += 1;
	}
	for r in 0..5 {
		near(&format!("rarity {r}"), got[r], n, RARITY_PER_MILLE[r] as f64 / 1000.0);
	}
	assert_eq!(above[0], 0, "a champion's roll never gives COMMON");
	for r in 1..5 {
		near(&format!("rarity {r} from UNCOMMON"), above[r], n, RARITY_PER_MILLE[r] as f64 / 400.0);
	}
}

#[test]
fn every_kind_drops_its_own_card_one_in_twenty_thousand() {
	let mut rng = Rng::new(3);
	let per = 300_000u64;
	let mut total = 0;
	for kind in 0..KINDS.len() as u8 {
		let f = &FIELDS[KINDS[kind as usize].field as usize];
		let mut hits = 0;
		for i in 0..per {
			let level = f.bottom + rng.below((f.top - f.bottom + 1) as u64) as u8;
			let d = roll(SECRET, &key(i + kind as u64 * per), &Credit::plain(), &Source::Kill { kind, level, flags: 0 }, &mut RollGate::new());
			hits += d.iter().filter(|x| matches!(x.what, What::Stack(k, _) if k == StackKind::card(kind_card(kind)))).count() as u64;
			// Never another card: a night kind's number is a boss's card's, and its own card comes after them.
			assert!(d.iter().all(|x| !matches!(x.what, What::Stack(k, _) if k.class() == Some(realm_store::StackClass::Card) && k != StackKind::card(kind_card(kind)))));
		}
		near(&format!("card of kind {kind}"), hits, per, 1.0 / 20_000.0);
		total += hits;
	}
	near("all kind cards", total, KINDS.len() as u64 * per, 1.0 / 20_000.0);
}

/// Card numbers never move: the six fields' 42 kinds, the 8 bosses, then the kinds added since.
#[test]
fn a_night_kinds_card_comes_after_the_bosses_cards() {
	assert_eq!((KIND_CARDS, LATER_CARDS, CARD_COUNT), (42, 50, 50 + KINDS.len() as u32 - 42));
	for kind in 0..KINDS.len() as u8 {
		let card = kind_card(kind);
		assert_eq!(card_kind(card), Some(kind as usize));
		assert_eq!(card < KIND_CARDS, kind < 42, "{}", KINDS[kind as usize].name);
		assert_eq!(card_name(card), format!("CARD OF {}", KINDS[kind as usize].name.to_uppercase().trim_start_matches("THE ")));
		let rule = card_rule(card).unwrap();
		assert_eq!((rule.points, rule.own_pct), (KIND_CARD_BASE_POINTS + KIND_CARD_POINTS_PER_FIELD * KINDS[kind as usize].field as u16, KIND_CARD_OWN_PCT));
	}
	assert_eq!((kind_card(41), kind_card(42), kind_card(44)), (41, 50, 52));
	for boss in 0..BOSS_COUNT as u32 {
		assert_eq!(card_kind(KIND_CARDS + boss), None);
		assert_eq!(card_name(KIND_CARDS + boss), format!("CARD OF {}", BOSSES[boss as usize].name));
		assert_eq!(card_rule(KIND_CARDS + boss).unwrap().own_pct, BOSS_CARD_OWN_PCT);
	}
	assert!(card_rule(CARD_COUNT).is_none() && card_kind(CARD_COUNT).is_none());
	// The werewolf's is swift (a runner), the ghost's ward (a wailer), the vampire's vigor (a drainer).
	let stat = |name: &str| card_rule(kind_card(KINDS.iter().position(|k| k.name == name).unwrap() as u8)).unwrap().stat;
	assert_eq!((stat("werewolf"), stat("ghost"), stat("vampire")), (2, 4, 3));
}

#[test]
fn champions_and_bosses_drop_cards_at_their_rates() {
	let n = 400_000u64;
	let (mut champ, mut boss) = (0, 0);
	for i in 0..n {
		let d = roll(SECRET, &key(i), &Credit::plain(), &Source::Kill { kind: 5, level: 8, flags: CHAMPION }, &mut RollGate::new());
		champ += d.iter().filter(|x| matches!(x.what, What::Stack(k, _) if k == StackKind::card(5))).count() as u64;
		let d = roll(SECRET, &key(i), &Credit::plain(), &Source::BossChest { boss: 3, level: 38, first_kill: false }, &mut RollGate::new());
		boss += d.iter().filter(|x| matches!(x.what, What::Stack(k, _) if k == StackKind::card(42 + 3))).count() as u64;
	}
	near("champion card 1 in 200", champ, n, 1.0 / 200.0);
	near("boss card 1 in 100", boss, n, 1.0 / 100.0);
}

#[test]
fn luck_and_reduced_drops_scale_the_item_chance() {
	let n = 1_500_000u64;
	let count = |c: Credit| {
		let mut items = 0;
		for i in 0..n {
			let d = roll(SECRET, &key(i), &c, &Source::Kill { kind: 2, level: 5, flags: 0 }, &mut RollGate::new());
			items += d.iter().filter(|x| matches!(x.what, What::Item(_))).count() as u64;
		}
		items
	};
	near("luck 0", count(Credit { luck: 0, drops_percent: 100 }), n, 1.0 / 400.0);
	near("luck 100 doubles", count(Credit { luck: 100, drops_percent: 100 }), n, 2.0 / 400.0);
	near("luck 25", count(Credit { luck: 25, drops_percent: 100 }), n, 1.25 / 400.0);
	near("reduced to 40%", count(Credit { luck: 0, drops_percent: 40 }), n, 0.4 / 400.0);
}

#[test]
fn the_cap_is_twelve_item_rolls_a_minute() {
	let mut g = RollGate::new();
	let ok = (0..30).filter(|_| g.take(0)).count();
	assert_eq!(ok, 12);
	assert!(!g.take(1_199));
	assert!(g.take(1_200), "the minute has passed since the first of the twelve");
	// a champion every tick gets 12 items in a minute and no more
	let mut gate = RollGate::new();
	let mut items = 0;
	for tick in 0..2_400u32 {
		let k = RollKey { field_seed: 1, tick, index: 0, slot: 0 };
		let d = roll(SECRET, &k, &Credit::plain(), &Source::Kill { kind: 0, level: 3, flags: CHAMPION }, &mut gate);
		items += d.iter().filter(|x| matches!(x.what, What::Item(_))).count();
	}
	assert_eq!(items, 24);
}

#[test]
fn a_replay_gives_the_same_drops() {
	let src = Source::Kill { kind: 9, level: 12, flags: ELITE };
	let mut a = Vec::new();
	let mut b = Vec::new();
	for i in 0..20_000u64 {
		a.push(roll(SECRET, &key(i), &Credit::plain(), &src, &mut RollGate::new()));
		b.push(roll(SECRET, &key(i), &Credit::plain(), &src, &mut RollGate::new()));
	}
	assert_eq!(a, b);
	let other: Vec<_> = (0..20_000u64).map(|i| roll(SECRET + 1, &key(i), &Credit::plain(), &src, &mut RollGate::new())).collect();
	assert_ne!(a, other, "another secret rolls differently");
	// two heroes credited with the same kill roll for themselves
	let mut k1 = key(5);
	let mut k2 = key(5);
	k1.slot = 1;
	k2.slot = 2;
	let many = |k: &RollKey| (0..2000).map(|j| roll(SECRET, &RollKey { tick: j, ..*k }, &Credit::plain(), &src, &mut RollGate::new())).collect::<Vec<_>>();
	assert_ne!(many(&k1), many(&k2));
}

#[test]
fn chests_hold_what_the_contract_says() {
	for boss in 0..BOSS_COUNT as u8 - 1 {
		let b = &BOSSES[boss as usize];
		let level = FIELDS[b.field as usize].top;
		for i in 0..200 {
			let d = roll(SECRET, &key(i), &Credit::plain(), &Source::BossChest { boss, level, first_kill: i == 0 }, &mut RollGate::new());
			let items: Vec<_> = d.iter().filter_map(|x| if let What::Item(s) = &x.what { Some(s) } else { None }).collect();
			assert_eq!(items.len(), 2, "two item rolls");
			for s in &items {
				check_item(s, b.field, level, RARE);
			}
			assert!(d.iter().all(|x| x.kept), "a chest is kept at once");
			let stacks: Vec<_> = d.iter().filter_map(|x| if let What::Stack(k, n) = &x.what { Some((*k, *n)) } else { None }).collect();
			// a gem one quality better than its level drops (a plain gem at most), and with a hero's first kill a
			// second, two better (FLAWLESS at most): never the same quality, never PERFECT
			let gems: Vec<u32> = stacks.iter().filter_map(|(k, _)| k.gem_parts().map(|(_, q)| q as u32)).collect();
			let (chest, first) = (gem_tier(level, GEM_BOSS_BETTER, GEM_BOSS_MAX), gem_tier(level, GEM_FIRST_KILL_BETTER, GEM_FIRST_KILL_MAX));
			assert!(first > chest && first < GEM_TIERS as u32, "level {level}: {chest} and {first}");
			assert_eq!(gems, if i == 0 { vec![chest, first] } else { vec![chest] }, "boss {boss} chest {i}");
			assert!(GEM_ITEM_LEVEL[first as usize - 1] <= level, "the first kill's gem fits gear of the boss's level");
			assert!(stacks.iter().any(|(k, n)| *k == StackKind::COIN && *n >= power_coin(BOSS_COIN, level)));
			assert!(stacks.iter().any(|(k, _)| k.0 == 1000));
		}
	}
	for i in 0..200 {
		let d = roll(SECRET, &key(i), &Credit::plain(), &Source::WorldChest { level: 60, top: true }, &mut RollGate::new());
		let s = d.iter().find_map(|x| if let What::Item(s) = &x.what { Some(s) } else { None }).unwrap();
		assert_eq!(s.rarity, RELIC);
		assert!(s.sockets >= 2.min(socket_cap(s.gear_slot, 60)), "a RELIC has two sockets or more");
		let d = roll(SECRET, &key(i), &Credit::plain(), &Source::WorldChest { level: 60, top: false }, &mut RollGate::new());
		let s = d.iter().find_map(|x| if let What::Item(s) = &x.what { Some(s) } else { None }).unwrap();
		assert!(s.rarity >= EPIC);
	}
	for i in 0..200 {
		let d = roll(SECRET, &key(i), &Credit::plain(), &Source::TideCache { field: 2, level: 25 }, &mut RollGate::new());
		let n = d.iter().filter(|x| matches!(x.what, What::Item(_))).count();
		assert_eq!(n, 3);
		assert!(d.iter().all(|x| x.kept));
		for x in &d {
			if let What::Item(s) = &x.what {
				check_item(s, 2, 25, UNCOMMON);
			}
		}
	}
}

#[test]
fn gear_numbers_follow_the_contract() {
	// 1 + item level / 4 points x the step
	assert_eq!(line_value(1, COMMON), 1);
	assert_eq!(line_value(40, COMMON), 11);
	assert_eq!(line_value(40, UNCOMMON), 13);
	assert_eq!(line_value(40, RARE), 16);
	assert_eq!(line_value(40, EPIC), 20);
	assert_eq!(line_value(60, RELIC), 38);
	// the core's bench sheet assumes the same points
	for l in 1..=60u16 {
		assert_eq!(line_points(l), realm_core::line_points(l as u8));
	}
	// +3% a plus, summed in hundredths (on a charm's base, which has no line of its own: `tests/kinds.rs`)
	let mut rng = Rng::new(1);
	let mut s = make_item(&mut rng, 4, 40, RELIC);
	s.base = base_id(CHARM, 4, 0);
	let base = item_hundredths(&s, &[]);
	s.plus = 10;
	let up = item_hundredths(&s, &[]);
	for i in 0..6 {
		assert_eq!(up[i], base[i] / 100 * 130);
	}
	// a gem adds by the piece it sits in; a monster card adds its attribute's points anywhere
	let card = card_rule(42).unwrap();
	let emerald = StackKind::gem(2, 3);
	s.gear_slot = HEAD;
	let with = item_hundredths(&s, &[Some(emerald), Some(StackKind::card(42))]);
	assert_eq!(with[2], up[2] + 700 + if card.stat == 2 { card.points as u32 * 100 } else { 0 }, "an EMERALD in armour is AGILITY");
	assert_eq!(item_bonus(&s, &[Some(emerald), Some(StackKind::card(42))]), [0; NBONUS]);
	s.gear_slot = WEAPON;
	let with = item_hundredths(&s, &[Some(emerald), Some(StackKind::card(42))]);
	assert_eq!(with[2], up[2] + if card.stat == 2 { card.points as u32 * 100 } else { 0 }, "in a weapon it is no attribute");
	let bonus = item_bonus(&s, &[Some(emerald), Some(emerald)]);
	assert_eq!(bonus[B_CRIT], 6, "but CRIT CHANCE, 3% a plain EMERALD");
	s.gear_slot = CHARM;
	assert_eq!(item_bonus(&s, &[Some(emerald)])[B_GATHER_YIELD], 15);
	// the old runes are gems of the first six kinds and the first three qualities: a rune of MIGHT in a weapon
	// still adds its 2, 4 or 7 points; in armour it now turns blows back instead
	for (quality, points) in [(1u32, 2u32), (2, 4), (3, 7)] {
		s.gear_slot = WEAPON;
		assert_eq!(item_hundredths(&s, &[Some(StackKind::gem(0, quality))])[0], up[0] + points * 100);
		s.gear_slot = BODY;
		assert_eq!(item_hundredths(&s, &[Some(StackKind::gem(0, quality))])[0], up[0]);
		assert!(item_bonus(&s, &[Some(StackKind::gem(0, quality))])[B_THORNS] > 0);
	}
	// everything worn sums into the sheet's two arrays
	let worn = vec![(ItemSpec { gear_slot: WEAPON, ..s.clone() }, vec![Some(emerald)]), (ItemSpec { gear_slot: FEET, ..s.clone() }, vec![Some(emerald), None])];
	assert_eq!(gear_bonus(&worn)[B_CRIT], 3);
	assert_eq!(gear_stats(&worn)[2] as u32, (2 * up[2] + 700 + 50) / 100);
}

/// Rules section 9, sockets: an item rolls 0 to N by its slot, its item level and its rarity.
#[test]
fn sockets_follow_the_slot_the_level_and_the_rarity() {
	// the most a piece can have
	assert_eq!(socket_cap(WEAPON, 1), 1);
	assert_eq!(socket_cap(WEAPON, 10), 2);
	assert_eq!(socket_cap(WEAPON, 25), 3);
	assert_eq!(socket_cap(WEAPON, 40), 4);
	assert_eq!(socket_cap(BODY, 60), 4);
	for slot in [HEAD, HANDS, FEET, CHARM] {
		assert_eq!((socket_cap(slot, 9), socket_cap(slot, 60)), (1, 2));
	}
	assert!(SLOT_SOCKETS.iter().all(|n| *n <= MAX_SOCKETS && *n <= realm_store::types::limits::MAX_SOCKETS));
	// each one it can have is open with its rarity's chance, never under the floor
	let mut rng = Rng::new(11);
	let n = 60_000u64;
	for rarity in COMMON..=PRISMATIC {
		for (slot, level) in [(WEAPON, 60u16), (HEAD, 30), (BODY, 12), (CHARM, 5)] {
			let cap = socket_cap(slot, level);
			let floor = SOCKET_FLOOR[rarity as usize].min(cap);
			let mut seen = [0u64; 5];
			for _ in 0..n {
				let k = roll_sockets(&mut rng, slot, level, rarity);
				assert!(k <= cap && k >= floor);
				seen[k as usize] += 1;
			}
			// all open: the chance to the power of the cap
			let p = SOCKET_OPEN_PCT[rarity as usize] as f64 / 100.0;
			let all = p.powi(cap as i32);
			if cap > floor {
				near(&format!("rarity {rarity} slot {slot} level {level}: all {cap} open"), seen[cap as usize], n, all);
			} else {
				assert_eq!(seen[cap as usize], n);
			}
		}
	}
	// a better rarity has more on average, and a PRISMATIC item every one
	let mean = |rarity: u8, rng: &mut Rng| (0..20_000).map(|_| roll_sockets(rng, WEAPON, 60, rarity) as u64).sum::<u64>();
	let means: Vec<u64> = (COMMON..=PRISMATIC).map(|r| mean(r, &mut rng)).collect();
	assert!(means.windows(2).all(|w| w[1] > w[0]), "{means:?}");
	assert_eq!(means[PRISMATIC as usize], 4 * 20_000);
	// a made item carries its roll
	for i in 0..2_000u16 {
		let it = make_item(&mut rng, 3, (i % 60) as u8 + 1, (i % 5) as u8);
		check_item(&it, 3, (i % 60) as u8 + 1, (i % 5) as u8);
	}
}

/// Rules section 9, the prismatic roll: one kill in a hundred thousand for each hero credited, whatever her luck
/// and whatever she has found before; every attribute and every socket its piece can have.
#[test]
fn prismatic_items_drop_one_kill_in_a_hundred_thousand() {
	assert_eq!(PRISMATIC_ONE_IN, 100_000);
	let n = 30_000_000u64;
	let plain = Credit::plain();
	let mut hits = Vec::new();
	for i in 0..n {
		if let Some(spec) = prismatic(SECRET, &key(i), &plain, 30, 44) {
			hits.push((i, spec));
		}
	}
	near("prismatic", hits.len() as u64, n, 1.0 / PRISMATIC_ONE_IN as f64);
	let field = KINDS[30].field;
	let mut slots = [0u32; 6];
	for (i, spec) in &hits {
		check_item(spec, field, 44, PRISMATIC);
		assert_eq!(spec.rarity, PRISMATIC);
		assert_eq!(spec.lines, (0..6).map(|a| (a, line_value(44, PRISMATIC))).collect::<Vec<_>>(), "all six attributes");
		assert_eq!(spec.sockets, socket_cap(spec.gear_slot, 44), "every socket its piece can have");
		assert!(!spec.bound);
		slots[spec.gear_slot as usize] += 1;
		// the kill's roll carries it, kept at once, whatever else that kill dropped
		let d = roll(SECRET, &key(*i), &plain, &Source::Kill { kind: 30, level: 44, flags: 0 }, &mut RollGate::new());
		assert!(d.iter().any(|x| x.kept && x.what == What::Item(spec.clone())), "kill {i}");
		// luck does not move it and the item-roll cap does not hold it back
		let mut full = RollGate::new();
		while full.take(key(*i).tick) {}
		let lucky = Credit { luck: 500, drops_percent: 100 };
		let d = roll(SECRET, &key(*i), &lucky, &Source::Kill { kind: 30, level: 44, flags: ELITE }, &mut full);
		assert!(d.iter().any(|x| x.what == What::Item(spec.clone())), "kill {i} with luck and a full gate");
	}
	assert!(slots.iter().all(|s| *s > 0), "every slot can be PRISMATIC: {slots:?}");
	// luck makes none: the same kills with 500 luck hit the same places
	let lucky = Credit { luck: 500, drops_percent: 100 };
	let again: Vec<u64> = (0..3_000_000u64).filter(|i| prismatic(SECRET, &key(*i), &lucky, 30, 44).is_some()).collect();
	assert_eq!(again, hits.iter().map(|h| h.0).filter(|i| *i < 3_000_000).collect::<Vec<_>>());
	// no pity: the gaps between one and the next are as a fixed chance gives them (about a third are longer than
	// the mean, and some far longer), and a kill's roll never reads the kills before it
	let gaps: Vec<u64> = hits.windows(2).map(|w| w[1].0 - w[0].0).collect();
	let long = gaps.iter().filter(|g| **g > PRISMATIC_ONE_IN as u64).count();
	assert!(long * 5 > gaps.len() && long * 2 < gaps.len(), "{long} of {} gaps are longer than the mean", gaps.len());
	assert!(gaps.iter().any(|g| *g > 3 * PRISMATIC_ONE_IN as u64), "no roll is owed");
	// an account on reduced drops has its share of these too
	let reduced = Credit { luck: 0, drops_percent: 40 };
	let fewer = hits.iter().filter(|(i, _)| prismatic(SECRET, &key(*i), &reduced, 30, 44).is_some()).count() as u64;
	near("reduced to 40%", fewer, hits.len() as u64, 0.4);
	// chests, caches and nodes never roll it
	for i in hits.iter().map(|h| h.0).take(50) {
		for src in [Source::BossChest { boss: 3, level: 44, first_kill: true }, Source::TideCache { field: 4, level: 44 }, Source::WorldChest { level: 60, top: true }] {
			let d = roll(SECRET, &key(i), &plain, &src, &mut RollGate::new());
			assert!(d.iter().all(|x| !matches!(&x.what, What::Item(s) if s.rarity == PRISMATIC)));
		}
	}
}

/// Rules 6, gathering: a vein gives embers (now and then a gem of its level's quality), a seam its field's material,
/// nightshade one potion and one in four a second; never an item, all kept at once.
#[test]
fn gathered_nodes_give_their_own_goods() {
	let n = 20_000u64;
	let (mut gems, mut seconds) = (0u64, 0u64);
	for i in 0..n {
		for node in 0..3u8 {
			let d = roll(SECRET, &key(i), &Credit::plain(), &Source::Gather { field: 3, level: 20, node, skill: 1, yield_pct: 0, luck_pct: 0 }, &mut RollGate::new());
			assert!(d.iter().all(|x| x.kept && !matches!(x.what, What::Item(_))));
			let stacks: Vec<(StackKind, u64)> = d.iter().filter_map(|x| if let What::Stack(k, n) = &x.what { Some((*k, *n)) } else { None }).collect();
			match node {
				0 => {
					let e = stacks.iter().find(|s| s.0 == StackKind::material(EMBERS)).expect("embers").1;
					assert!((scaled(EMBER_VEIN.0, 20)..=scaled(EMBER_VEIN.1, 20)).contains(&e), "{e} embers");
					let found: Vec<_> = stacks.iter().filter_map(|s| s.0.gem_parts()).collect();
					assert!(found.iter().all(|(_, q)| *q == 2), "a vein of level 20 gives FLAWED gems: {found:?}");
					gems += found.len() as u64;
				}
				1 => assert_eq!(stacks, vec![(StackKind::material(FIELD_MATERIAL_BASE + 3), scaled(SEAM_FIELD_MATERIAL, 20))]),
				_ => {
					assert_eq!(stacks.len(), 1);
					assert_eq!(stacks[0].0, StackKind::potion(HERB_POTION));
					seconds += (stacks[0].1 == 2) as u64;
				}
			}
		}
	}
	near("vein gems", gems, n, 1.0 / GEM_VEIN_ONE_IN as f64);
	near("second potions", seconds, n, 1.0 / HERB_SECOND_ONE_IN as f64);
}

/// Her gathering skill grows the yield: level 99 gives three times a vein's embers and a seam's material.
#[test]
fn a_gathering_skill_grows_the_yield() {
	assert_eq!(skilled(10, 1), 10);
	assert_eq!(skilled(10, 99), 29);
	let total = |node: u8, skill: u8| -> u64 {
		(0..2000u64)
			.map(|i| {
				roll(SECRET, &key(i), &Credit::plain(), &Source::Gather { field: 1, level: 10, node, skill, yield_pct: 0, luck_pct: 0 }, &mut RollGate::new())
					.iter()
					.map(|x| if let What::Stack(_, n) = &x.what { *n } else { 0 })
					.sum::<u64>()
			})
			.sum()
	};
	for node in 0..3u8 {
		let (lo, hi) = (total(node, 1), total(node, 99));
		assert!(hi > lo * 5 / 4, "node {node}: {lo} at level 1, {hi} at 99");
	}
}

/// The gathering stats (rules section 2): GATHER YIELD grows a vein's embers and a seam's material by its percent,
/// GATHER LUCK the chance of a vein's gem and of a second draught; `Source::gather` reads both from her gear, capped.
#[test]
fn gather_yield_and_gather_luck_do_what_the_sheet_says() {
	assert_eq!(gathered(10, 1, 0), 10);
	assert_eq!(gathered(10, 1, 40), 14);
	assert_eq!(gathered(10, 99, 100), 2 * skilled(10, 99));
	let n = 40_000u64;
	let run = |node: u8, yield_pct: u16, luck_pct: u16| -> (u64, u64) {
		let (mut pieces, mut rare) = (0u64, 0u64);
		for i in 0..n {
			let d = roll(SECRET, &key(i), &Credit::plain(), &Source::Gather { field: 2, level: 24, node, skill: 30, yield_pct, luck_pct }, &mut RollGate::new());
			for x in &d {
				match &x.what {
					What::Stack(k, c) if k.gem_parts().is_some() => rare += c,
					// the field's ore (rules 6, life skills) is counted on its own below
					What::Stack(k, _) if *k == StackKind::material(realm_core::tables::MAT_ORE + 2) => {}
					What::Stack(k, c) if *k == StackKind::potion(HERB_POTION) => rare += c - 1,
					What::Stack(_, c) => pieces += c,
					What::Item(_) => panic!("a node gave an item"),
				}
			}
		}
		(pieces, rare)
	};
	for node in 0..2u8 {
		let (plain, with) = (run(node, 0, 0).0, run(node, 50, 0).0);
		assert!(with * 100 >= plain * 145 && with * 100 <= plain * 150, "node {node}: {plain} then {with} with 50% yield");
	}
	// the ore a vein gives a miner at its gate grows with GATHER YIELD too
	let ore = |yield_pct: u16| -> u64 {
		(0..n).map(|i| roll(SECRET, &key(i), &Credit::plain(), &Source::Gather { field: 2, level: 24, node: 0, skill: 30, yield_pct, luck_pct: 0 }, &mut RollGate::new()))
			.flat_map(|d| d.into_iter())
			.map(|x| match x.what { What::Stack(k, c) if k == StackKind::material(realm_core::tables::MAT_ORE + 2) => c, _ => 0 })
			.sum()
	};
	let (ore0, ore50) = (ore(0), ore(50));
	assert!(ore0 > 0 && ore50 * 100 >= ore0 * 140 && ore50 * 100 <= ore0 * 150, "ore: {ore0} then {ore50} with 50% yield");
	// a vein's gem: 1 in 25, and half again as often with 50% GATHER LUCK
	near("vein gem", run(0, 0, 0).1, n, 1.0 / GEM_VEIN_ONE_IN as f64);
	near("vein gem with luck", run(0, 0, 50).1, n, 1.5 / GEM_VEIN_ONE_IN as f64);
	// nightshade's second draught: 1 in 4 with luck, or her skill's share of the rest (29 in 200 at level 30)
	let second = |luck: f64| luck / HERB_SECOND_ONE_IN as f64 + (1.0 - luck / HERB_SECOND_ONE_IN as f64) * 29.0 / 200.0;
	near("second draught", run(2, 0, 0).1, n, second(1.0));
	near("second draught with luck", run(2, 0, 100).1, n, second(2.0));
	assert_eq!(run(2, 80, 0).0, 0, "GATHER YIELD is embers and material, not draughts");
	// her gear's bonuses, each under its cap
	let mut bonus = [0u16; NBONUS];
	bonus[B_GATHER_YIELD] = 40;
	bonus[B_GATHER_LUCK] = 900;
	assert_eq!(Source::gather(2, 24, 0, 30, &bonus), Source::Gather { field: 2, level: 24, node: 0, skill: 30, yield_pct: 40, luck_pct: 100 });
}

/// A dropped gem's quality follows the level of what dropped it; nothing drops a PERFECT one.
#[test]
fn a_gems_quality_follows_the_level() {
	assert_eq!((gem_tier(1, 0, GEM_DROP_MAX), gem_tier(14, 0, GEM_DROP_MAX)), (1, 1));
	assert_eq!((gem_tier(15, 0, GEM_DROP_MAX), gem_tier(29, 0, GEM_DROP_MAX)), (2, 2));
	assert_eq!((gem_tier(30, 0, GEM_DROP_MAX), gem_tier(60, 0, GEM_DROP_MAX)), (3, 3));
	assert_eq!(gem_tier(60, GEM_FIRST_KILL_BETTER, GEM_FIRST_KILL_MAX), 4);
	for level in 1..=60u8 {
		for (better, max) in [(0, GEM_DROP_MAX), (GEM_BOSS_BETTER, GEM_BOSS_MAX), (GEM_FIRST_KILL_BETTER, GEM_FIRST_KILL_MAX)] {
			let q = gem_tier(level, better, max);
			assert!((1..GEM_TIERS as u32).contains(&q), "level {level}: quality {q}");
			if better == 0 {
				assert!(GEM_ITEM_LEVEL[q as usize - 1] <= level, "a gem fits gear of the level it dropped at");
			}
		}
	}
}
