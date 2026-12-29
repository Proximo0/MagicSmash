//! Gear kinds (29 Dec 2026): every base kind is named as the core names it, drops at its share, and adds its own
//! small line to what the item gives a sheet.

use realm_core::tables::{gear_kind, GEAR_KINDS, MIGHT, FOCUS, WARD, VIGOR};
use realm_loot::gear::*;
use realm_loot::rng::Rng;
use realm_loot::tables::*;
use realm_store::ItemSpec;

#[test]
fn the_loots_names_are_the_cores_kinds() {
	for (slot, names) in BASE_VARIANTS.iter().enumerate() {
		let kinds = GEAR_KINDS[slot];
		assert_eq!(names.len(), kinds.len(), "slot {slot}");
		for (v, n) in names.iter().enumerate() {
			assert_eq!(*n, kinds[v].name);
			assert_eq!(gear_kind(base_id(slot as u8, 3, v as u8)).map(|g| g.name), Some(*n));
		}
	}
	assert_eq!(base_name(base_id(WEAPON, 5, 9)), "ASHEN SCYTHE");
	assert_eq!(base_name(base_id(BODY, 0, 3)), "PILGRIM'S PLATE");
	assert_eq!(base_name(base_id(HEAD, 2, 4)), "BOG GREAT HELM");
}

#[test]
fn every_kind_drops_at_its_share() {
	let mut rng = Rng::new(42);
	let mut seen = vec![vec![0u32; 10]; 6];
	let n = 120_000;
	for _ in 0..n {
		let it = make_item(&mut rng, 2, 30, RARE);
		seen[it.gear_slot as usize][(it.base % 10) as usize] += 1;
	}
	for (slot, names) in BASE_VARIANTS.iter().enumerate() {
		let want = n as f64 / 6.0 / names.len() as f64;
		for (v, c) in seen[slot].iter().enumerate().take(names.len()) {
			assert!((*c as f64 - want).abs() < want * 0.1, "{} {}: {c} of about {want:.0}", SLOT_NAMES[slot], names[v]);
		}
	}
}

#[test]
fn a_kinds_line_adds_to_the_items_points() {
	let spec = |slot: u8, variant: u8| ItemSpec { base: base_id(slot, 1, variant), gear_slot: slot, item_level: 40, rarity: COMMON, lines: vec![(MIGHT as u8, 11)], sockets: 0, plus: 0, bound: false };
	// A level 40 SWORD: its POWER line, and its kind's quarter line of POWER and of HASTE (11 points a line).
	let sword = item_hundredths(&spec(WEAPON, 6), &[]);
	assert_eq!((sword[MIGHT], sword[FOCUS]), (1_100 + 275, 275));
	// PLATE is ARMOUR first; MAIL ARMOUR and VITALITY; a ROBE has none of either.
	let plate = item_hundredths(&spec(BODY, 3), &[]);
	let mail = item_hundredths(&spec(BODY, 1), &[]);
	let robe = item_hundredths(&spec(BODY, 0), &[]);
	assert!(plate[WARD] > mail[WARD] && mail[VIGOR] > plate[VIGOR], "{plate:?} {mail:?}");
	assert_eq!((robe[WARD], robe[VIGOR]), (0, 0));
	// The smith's plus raises the rolled lines, not the kind's.
	let plussed = item_hundredths(&ItemSpec { plus: 10, ..spec(WEAPON, 6) }, &[]);
	assert_eq!(plussed[FOCUS], 275);
	// A charm has no line of its own, and gear stats round the sum.
	assert_eq!(item_hundredths(&spec(CHARM, 1), &[])[MIGHT], 1_100);
	assert_eq!(gear_stats(&[(spec(WEAPON, 6), vec![])])[MIGHT], 14);
	// A kind's line is modest: half a line at most, against a COMMON item's one.
	for (slot, kinds) in GEAR_KINDS.iter().enumerate() {
		for (v, _) in kinds.iter().enumerate() {
			let extra: u32 = item_hundredths(&ItemSpec { lines: vec![], ..spec(slot as u8, v as u8) }, &[]).iter().sum();
			assert!(extra <= 550, "{} {extra}", base_name(base_id(slot as u8, 0, v as u8)));
		}
	}
}
