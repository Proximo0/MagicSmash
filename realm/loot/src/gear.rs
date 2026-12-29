//! Gear: bases, rarity, lines, sockets (rules section 9) and what an item is worth to a sheet.

use crate::cards::card_rule;
use crate::rng::Rng;
use crate::tables::*;
use realm_core::tables::{gem_effect, kind_hundredths, GemStat, NBONUS};
use realm_store::{ItemSpec, StackClass, StackKind};

/// A base id: `slot x 100 + tier x 10 + variant`.
pub fn base_id(slot: u8, tier: u8, variant: u8) -> u32 {
	slot as u32 * 100 + tier as u32 * 10 + variant as u32
}

/// "ASHEN LONGBOW".
pub fn base_name(base: u32) -> String {
	let (slot, tier, variant) = ((base / 100) as usize, ((base / 10) % 10) as usize, (base % 10) as usize);
	match (BASE_TIER_NAMES.get(tier), BASE_VARIANTS.get(slot).and_then(|v| v.get(variant))) {
		(Some(t), Some(v)) => format!("{t} {v}"),
		_ => format!("BASE {base}"),
	}
}

/// Points of one line at an item level before the rarity step: `1 + level / 4`.
pub fn line_points(item_level: u16) -> u32 {
	1 + item_level as u32 / 4
}

/// Points of one line of a fresh item.
pub fn line_value(item_level: u16, rarity: u8) -> u16 {
	(line_points(item_level) * RARITY_STEP_PCT[rarity as usize] / 100) as u16
}

/// Rolls a rarity of at least `min`, COMMON to RELIC (the tiers below are cut and the rest renormalised). A
/// PRISMATIC item is never rolled here.
pub fn roll_rarity(rng: &mut Rng, min: u8) -> u8 {
	let min = min.min(RELIC);
	let total: u32 = RARITY_PER_MILLE[min as usize..].iter().sum();
	let mut pick = rng.below(total as u64) as u32;
	for r in min as usize..RARITY_PER_MILLE.len() {
		if pick < RARITY_PER_MILLE[r] {
			return r as u8;
		}
		pick -= RARITY_PER_MILLE[r];
	}
	RELIC
}

/// The most sockets a piece of a slot and an item level can have: its slot's most, and one more for each of
/// `SOCKET_LEVELS` its level has reached.
pub fn socket_cap(slot: u8, item_level: u16) -> u8 {
	let by_level = 1 + SOCKET_LEVELS.iter().filter(|l| item_level >= **l as u16).count() as u8;
	SLOT_SOCKETS[slot as usize % 6].min(by_level).min(MAX_SOCKETS)
}

/// Rolls an item's sockets: each one it can have is open with its rarity's chance, and it never has fewer than
/// its rarity's floor.
pub fn roll_sockets(rng: &mut Rng, slot: u8, item_level: u16, rarity: u8) -> u8 {
	let cap = socket_cap(slot, item_level);
	let r = (rarity as usize).min(RARITIES - 1);
	let mut open = 0;
	for _ in 0..cap {
		if rng.below(100) < SOCKET_OPEN_PCT[r] as u64 {
			open += 1;
		}
	}
	open.max(SOCKET_FLOOR[r].min(cap))
}

/// `n` different stats out of the six.
pub fn roll_lines(rng: &mut Rng, n: usize, points: u16) -> Vec<(u8, u16)> {
	let mut pool: Vec<u8> = (0..6).collect();
	let mut out = Vec::with_capacity(n);
	for _ in 0..n.min(6) {
		let i = rng.below(pool.len() as u64) as usize;
		out.push((pool.remove(i), points));
	}
	out
}

/// A new item of a field's tier of base at an item level and rarity.
pub fn make_item(rng: &mut Rng, field: u8, item_level: u8, rarity: u8) -> ItemSpec {
	let level = item_level.clamp(1, MAX_ITEM_LEVEL) as u16;
	let total: u32 = SLOT_WEIGHT.iter().sum();
	let mut pick = rng.below(total as u64) as u32;
	let mut slot = 0u8;
	for (s, w) in SLOT_WEIGHT.iter().enumerate() {
		if pick < *w {
			slot = s as u8;
			break;
		}
		pick -= *w;
	}
	let variants = BASE_VARIANTS[slot as usize].len() as u64;
	let variant = rng.below(variants) as u8;
	let points = line_value(level, rarity);
	// A PRISMATIC item has every attribute, in the stat sheet's order; the others draw theirs.
	let lines = if rarity == PRISMATIC { (0..6).map(|a| (a, points)).collect() } else { roll_lines(rng, RARITY_LINES[rarity as usize], points) };
	let sockets = roll_sockets(rng, slot, level, rarity);
	ItemSpec { base: base_id(slot, field.min(5), variant), gear_slot: slot, item_level: level, rarity, lines, sockets, plus: 0, bound: false }
}

/// A rolled item of `min` or better.
pub fn roll_item(rng: &mut Rng, field: u8, item_level: u8, min: u8) -> ItemSpec {
	let r = roll_rarity(rng, min);
	make_item(rng, field, item_level, r)
}

/// What a gem or a monster card adds in a socket of a piece worn in `gear_slot`: a gem by its kind, its quality
/// and the piece (a weapon, armour, a charm: `realm_core::tables::GEMS`), a card points of its attribute anywhere.
pub fn socket_effect(kind: StackKind, gear_slot: u8) -> Option<(GemStat, u16)> {
	match kind.class()? {
		StackClass::Gem => {
			let (gem, tier) = kind.gem_parts()?;
			gem_effect(gem, tier, gear_slot)
		}
		StackClass::Card => card_rule(kind.0 - 5000).map(|r| (GemStat::Attribute(r.stat as usize), r.points)),
		_ => None,
	}
}

/// An item's points per attribute in hundredths: its kind's own line (`realm_core::tables::kind_hundredths`), its
/// lines raised 3% a plus, and what sits in its sockets. Total
/// over anything a stored row may hold: a line or socket on an attribute past the six adds nothing, a plus counts
/// at most `PLUS_MAX`, a socketed kind that is no gem or known card adds nothing (`socket_effect`).
pub fn item_hundredths(spec: &ItemSpec, socketed: &[Option<StackKind>]) -> [u32; 6] {
	let mut out = if spec.base / 100 == spec.gear_slot as u32 { kind_hundredths(spec.base, spec.item_level) } else { [0u32; 6] };
	let plus = spec.plus.min(PLUS_MAX) as u32;
	for (stat, pts) in &spec.lines {
		if let Some(o) = out.get_mut(*stat as usize) {
			*o = o.saturating_add(*pts as u32 * (100 + PLUS_PCT * plus));
		}
	}
	for k in socketed.iter().flatten() {
		if let Some((GemStat::Attribute(stat), pts)) = socket_effect(*k, spec.gear_slot) {
			if let Some(o) = out.get_mut(stat) {
				*o = o.saturating_add(pts as u32 * 100);
			}
		}
	}
	out
}

/// What the gems in an item's sockets add beyond the six attributes (`realm_core::tables::BONUSES`), each in
/// its own unit.
pub fn item_bonus(spec: &ItemSpec, socketed: &[Option<StackKind>]) -> [u32; NBONUS] {
	let mut out = [0u32; NBONUS];
	for k in socketed.iter().flatten() {
		if let Some((GemStat::Bonus(b), n)) = socket_effect(*k, spec.gear_slot) {
			if let Some(o) = out.get_mut(b) {
				*o = o.saturating_add(n as u32);
			}
		}
	}
	out
}

/// The `gear` array of a `Sheet`: the worn items summed in hundredths, then rounded to whole points.
pub fn gear_stats(worn: &[(ItemSpec, Vec<Option<StackKind>>)]) -> [u16; 6] {
	let mut h = [0u32; 6];
	for (spec, soc) in worn {
		let one = item_hundredths(spec, soc);
		for s in 0..6 {
			h[s] = h[s].saturating_add(one[s]);
		}
	}
	h.map(|v| (v.saturating_add(50) / 100).min(u16::MAX as u32) as u16)
}

/// The `bonus` array of a `Sheet`: what the gems in everything worn add, summed (the core caps each one).
pub fn gear_bonus(worn: &[(ItemSpec, Vec<Option<StackKind>>)]) -> [u16; NBONUS] {
	let mut b = [0u32; NBONUS];
	for (spec, soc) in worn {
		let one = item_bonus(spec, soc);
		for s in 0..NBONUS {
			b[s] = b[s].saturating_add(one[s]);
		}
	}
	b.map(|v| v.min(u16::MAX as u32) as u16)
}
