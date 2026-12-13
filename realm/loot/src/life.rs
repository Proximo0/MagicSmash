//! The life skills' rolls (rules 6, life skills; `realm_core::tables::life` holds the fish, the metals and the gates):
//! what a cast brings up, the ore in a vein, the essence in a cairn, whether a fish burns on the fire, and the piece
//! a hero makes at the anvil. Every number of these rolls is here.

use crate::gear::{base_id, line_value, roll_lines, roll_sockets};
use crate::rng::Rng;
use crate::roll::{scaled, skilled};
use crate::tables::{BASE_VARIANTS, EPIC, MAX_ITEM_LEVEL, RARE, RARITY_LINES, UNCOMMON};
use realm_core::tables::{cook_ok_pct, fish_bite, forge_chances, forge_level, FISH, MAT_ESSENCE, MAT_FISH, MAT_ORE, ORE_GATE};
use realm_store::{ItemSpec, StackKind};

/// Pieces of ore in a vein for a hero at the ore's MINING gate (grown by her skill like every gathered stack).
pub const ORE_VEIN: (u64, u64) = (1, 2);
/// Essence in a cairn (grown by the ground's level and her RUNECRAFT).
pub const ESSENCE_CAIRN: (u64, u64) = (2, 4);
/// A cast brings up a second fish `skill` times in this many (about one cast in three at FISHING 99).
pub const FISH_PAIR_IN: u64 = 300;

/// What a cast brings up in `water` (0 the village river, 1 + field a field's ponds) for a hero of FISHING `skill`:
/// the fish (an index of `FISH`) and how many, or nothing under the water's gate.
pub fn catch(rng: &mut Rng, water: u8, skill: u8) -> Option<(usize, u64)> {
	let roll = rng.below(100) as u32;
	let pair = rng.below(FISH_PAIR_IN) < skill.max(1) as u64;
	fish_bite(water, skill.max(1), roll).map(|f| (f, 1 + pair as u64))
}

/// The store's stack of a raw fish.
pub fn raw_fish(fish: usize) -> StackKind {
	StackKind::material(MAT_FISH + (fish % FISH.len()) as u32)
}

/// The ore a vein of `field` gives a hero of MINING `skill`: none under the ore's gate.
pub fn ore(rng: &mut Rng, field: u8, skill: u8) -> Option<(StackKind, u64)> {
	let f = field as usize % ORE_GATE.len();
	(skill.max(1) >= ORE_GATE[f]).then(|| (StackKind::material(MAT_ORE + f as u32), skilled(rng.between(ORE_VEIN.0, ORE_VEIN.1), skill)))
}

/// The essence a cairn on ground of `level` gives a hero of RUNECRAFT `skill`.
pub fn essence(rng: &mut Rng, level: u8, skill: u8) -> (StackKind, u64) {
	(StackKind::material(MAT_ESSENCE), skilled(scaled(rng.between(ESSENCE_CAIRN.0, ESSENCE_CAIRN.1), level), skill))
}

/// How many of `count` fish with gate `gate` come off the fire cooked for a hero of COOKING `skill` (the rest
/// burn to nothing).
pub fn cook(rng: &mut Rng, count: u64, skill: u8, gate: u8) -> u64 {
	let ok = cook_ok_pct(skill, gate) as u64;
	(0..count).filter(|_| rng.below(100) < ok).count() as u64
}

/// The piece a hero of `class_level` makes at the anvil: `slot` and `tier` as she chose, `variant` of the slot's
/// bases, her own level kept inside the tier, UNCOMMON or (by the SMITHING levels she is `over` the gate) RARE or
/// EPIC, with the lines a drop of that rarity has and its sockets rolled as a drop's are (`gear::roll_sockets`:
/// her slot's and level's most, each open by the rarity's chance, never under its floor).
pub fn forge(rng: &mut Rng, tier: u8, slot: u8, variant: u8, class_level: u8, over: u8) -> ItemSpec {
	let slot = slot % 6;
	let tier = tier % 6;
	let level = forge_level(tier, class_level).clamp(1, MAX_ITEM_LEVEL) as u16;
	let (rare, epic) = forge_chances(over);
	let roll = rng.below(100) as u32;
	let rarity = if roll < epic { EPIC } else if roll < epic + rare { RARE } else { UNCOMMON };
	let variant = variant % BASE_VARIANTS[slot as usize].len() as u8;
	let lines = roll_lines(rng, RARITY_LINES[rarity as usize], line_value(level, rarity));
	let sockets = roll_sockets(rng, slot, level, rarity);
	ItemSpec {
		base: base_id(slot, tier, variant),
		gear_slot: slot,
		item_level: level,
		rarity,
		lines,
		sockets,
		plus: 0,
		bound: false,
	}
}

#[cfg(test)]
mod tests {
	use super::*;
	use crate::gear::socket_cap;
	use crate::tables::SOCKET_FLOOR;
	use realm_core::tables::{fish_gate, FORGE_EPIC_MAX, FORGE_RARE_MAX, FORGE_RARE_PCT};

	#[test]
	fn a_cast_brings_up_the_waters_fish_by_her_level() {
		let mut rng = Rng::new(7);
		assert_eq!(catch(&mut rng, 2, fish_gate(1) - 1), None, "under the gate nothing bites");
		let (mut first, mut second, mut pairs) = (0u32, 0u32, 0u32);
		for _ in 0..4_000 {
			let (f, n) = catch(&mut rng, 2, 99).expect("a fish");
			assert!(f == 4 || f == 5, "THE HANGED WOOD's fish, not {f}");
			assert!(n == 1 || n == 2);
			first += (f == 4) as u32;
			second += (f == 5) as u32;
			pairs += (n == 2) as u32;
		}
		assert!(second > 1_200 && second < 1_600 && first > second, "{first} and {second}");
		assert!(pairs > 1_150 && pairs < 1_500, "{pairs} pairs of 4000 at level 99");
		for _ in 0..500 {
			assert_eq!(catch(&mut rng, 2, 20).map(|c| c.0), Some(4), "under the second fish's gate only the first bites");
		}
		assert_eq!(raw_fish(5), StackKind::material(MAT_FISH + 5));
	}

	#[test]
	fn ore_asks_its_gate_and_essence_grows_with_the_ground_and_the_skill() {
		let mut rng = Rng::new(3);
		assert_eq!(ore(&mut rng, 2, 19), None);
		let (k, n) = ore(&mut rng, 2, 20).expect("ore at the gate");
		assert_eq!(k, StackKind::material(MAT_ORE + 2));
		assert!((1..=3).contains(&n), "{n} ore");
		let low: u64 = (0..200).map(|_| essence(&mut rng, 1, 1).1).sum();
		let high: u64 = (0..200).map(|_| essence(&mut rng, 55, 65).1).sum();
		assert!((400..=800).contains(&low), "{low}");
		assert!(high > low * 6, "{high} against {low}");
	}

	#[test]
	fn cooking_burns_fewer_with_skill() {
		let mut rng = Rng::new(11);
		let at = cook(&mut rng, 2_000, 10, 10);
		let past = cook(&mut rng, 2_000, 30, 10);
		assert!(at > 950 && at < 1_250, "{at} of 2000 cooked at the gate");
		assert!(past > at + 400, "{past} cooked twenty levels on");
		assert_eq!(cook(&mut rng, 500, 40, 10), 500, "nothing burns thirty levels past the gate");
	}

	#[test]
	fn a_made_piece_is_the_slot_tier_and_level_she_chose_and_better_with_skill() {
		let mut rng = Rng::new(5);
		let (mut rare0, mut rare_top, mut epic_top) = (0u32, 0u32, 0u32);
		for i in 0..3_000u32 {
			let (tier, slot) = ((i % 6) as u8, (i / 6 % 6) as u8);
			let it = forge(&mut rng, tier, slot, (i % 7) as u8, 25, 0);
			assert_eq!((it.gear_slot, it.base / 100, it.base / 10 % 10), (slot, slot as u32, tier as u32));
			assert_eq!(it.item_level as u8, forge_level(tier, 25));
			assert!(it.rarity == UNCOMMON || it.rarity == RARE, "no EPIC at the gate");
			assert_eq!(it.lines.len(), RARITY_LINES[it.rarity as usize]);
			let cap = socket_cap(slot, it.item_level);
			assert!(it.sockets <= cap && it.sockets >= SOCKET_FLOOR[it.rarity as usize].min(cap), "sockets as a drop's: {} of {cap}", it.sockets);
			assert!((it.base % 10) < BASE_VARIANTS[slot as usize].len() as u32);
			rare0 += (it.rarity == RARE) as u32;
			let top = forge(&mut rng, tier, slot, 0, 60, 98);
			rare_top += (top.rarity == RARE) as u32;
			epic_top += (top.rarity == EPIC) as u32;
		}
		let near = |got: u32, pct: u32| (got as i64 - 30 * pct as i64).abs() < 150;
		assert!(near(rare0, FORGE_RARE_PCT), "{rare0} RARE of 3000 at the gate");
		assert!(near(rare_top, FORGE_RARE_MAX) && near(epic_top, FORGE_EPIC_MAX), "{rare_top} RARE and {epic_top} EPIC of 3000 at the top");
	}
}
