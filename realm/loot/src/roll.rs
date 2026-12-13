//! Rolls: what one credited hero gets from one kill, one cache or one chest. Each roll is seeded from the
//! server's secret and the position of the event in the field's output, so a replay gives the same drops.

use crate::cards::*;
use crate::gear::{make_item, roll_item};
use crate::rng::{mix, Rng};
use crate::tables::*;
use realm_core::tables::{capped, B_GATHER_LUCK, B_GATHER_YIELD, FIELDS, KINDS, NBONUS};
use realm_core::{CHAMPION, ELITE};
use realm_store::{ItemSpec, StackKind};

/// Where an event sits in a field's output, and who is credited. `slot` is the hero's slot in the field.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct RollKey {
	pub field_seed: u64,
	pub tick: u32,
	/// The index of the event in that tick's list.
	pub index: u32,
	pub slot: u16,
}

/// What a roll needs to know of the hero and her account.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Credit {
	/// FORTUNE points, GAMBLER'S COIN and the rest: each adds 1% to the chance of an item roll.
	pub luck: u32,
	/// 100, or the account's `drops_percent` while DROPS_REDUCED is set (`reduced_percent`).
	pub drops_percent: u8,
}

impl Credit {
	pub fn plain() -> Credit {
		Credit { luck: 0, drops_percent: 100 }
	}
}

/// The percent of normal drops an account gets (`Account.flags`, `Account.drops_percent`).
pub fn reduced_percent(flags: u64, drops_percent: u8) -> u8 {
	if flags & realm_store::flags::DROPS_REDUCED != 0 { drops_percent.min(100) } else { 100 }
}

/// What gives the roll.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Source {
	/// A `KILL` event: kind, level and flags (`ELITE`, `CHAMPION`).
	Kill { kind: u8, level: u8, flags: u8 },
	/// A tide's `REWARD`: the TIDE CACHE of a won tide in a field.
	TideCache { field: u8, level: u8 },
	/// A field boss's `REWARD`: the BOSS CHEST. `first_kill` is the hero's first kill of this boss.
	BossChest { boss: u8, level: u8, first_kill: bool },
	/// The world boss's `REWARD`: `top` is for the hundred highest contributions.
	WorldChest { level: u8, top: bool },
	/// A gathered node (rules 6, gathering): its field, level and kind (vein, seam, nightshade).
	/// `skill` is her level in the node's gathering skill (1..99): it grows the yield. `yield_pct` and `luck_pct`
	/// are her GATHER YIELD and GATHER LUCK (the gems in her charm; `Source::gather`).
	Gather { field: u8, level: u8, node: u8, skill: u8, yield_pct: u16, luck_pct: u16 },
}

impl Source {
	/// A gathered node for a hero whose worn gear adds `bonus` (`gear::gear_bonus`, each under its cap).
	pub fn gather(field: u8, level: u8, node: u8, skill: u8, bonus: &[u16; NBONUS]) -> Source {
		let cap = |b: usize| capped(b, bonus[b] as u32) as u16;
		Source::Gather { field, level, node, skill, yield_pct: cap(B_GATHER_YIELD), luck_pct: cap(B_GATHER_LUCK) }
	}
}

/// Why a drop exists: the store's mint reason and the ledger text of its stacks.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Reason {
	Drop,
	Cache,
	Chest,
}

impl Reason {
	pub fn mint(self) -> &'static str {
		match self {
			Reason::Drop => "drop",
			Reason::Cache => "cache",
			Reason::Chest => "chest",
		}
	}
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum What {
	Item(ItemSpec),
	/// A stack: coin, material, gem, key or monster card.
	Stack(StackKind, u64),
}

/// One thing a hero gets. `kept` ones are written to the store at once; the others go into the haul and
/// are banked (or lost to a fall) with it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Found {
	pub what: What,
	pub kept: bool,
	pub reason: Reason,
}

/// A hero's last twelve item-roll ticks (the cap of non-boss item rolls a minute).
#[derive(Clone, Debug, Default)]
pub struct RollGate {
	stamps: [u32; ITEM_ROLLS_PER_MINUTE],
	next: usize,
	used: usize,
}

impl RollGate {
	pub fn new() -> RollGate {
		RollGate::default()
	}
	/// Takes one roll at `tick` if fewer than the cap were taken in the minute before.
	pub fn take(&mut self, tick: u32) -> bool {
		if self.used == ITEM_ROLLS_PER_MINUTE && tick.saturating_sub(self.stamps[self.next]) < ITEM_ROLL_WINDOW_TICKS {
			return false;
		}
		self.stamps[self.next] = tick;
		self.next = (self.next + 1) % ITEM_ROLLS_PER_MINUTE;
		self.used = (self.used + 1).min(ITEM_ROLLS_PER_MINUTE);
		true
	}
}

/// The seed of a roll. `salt` separates the kinds of source at the same event.
pub fn roll_seed(secret: u64, key: &RollKey, salt: u64) -> u64 {
	let a = mix(secret, key.field_seed);
	let b = mix(a, key.tick as u64 | (key.index as u64) << 32);
	mix(mix(b, key.slot as u64), salt)
}

struct Roller {
	rng: Rng,
	pct: u8,
	luck: u32,
	out: Vec<Found>,
}

impl Roller {
	/// A chance of one in `n`; the account's reduced percent thins it further.
	fn one_in(&mut self, n: u32) -> bool {
		self.pass() && self.rng.below(n as u64) == 0
	}
	fn pass(&mut self) -> bool {
		self.pct >= 100 || self.rng.below(100) < self.pct as u64
	}
	/// One in `n`, with luck.
	fn lucky(&mut self, n: u32) -> bool {
		self.luckier(n, 0)
	}
	/// One in `n`, with luck and `more` percent on top (GATHER LUCK).
	fn luckier(&mut self, n: u32, more: u32) -> bool {
		self.pass() && self.rng.below(n as u64 * 100) < (100 + self.luck as u64 * LUCK_PCT_PER_POINT as u64 + more as u64)
	}
	fn stack(&mut self, kind: StackKind, n: u64, kept: bool, reason: Reason) {
		if n > 0 {
			self.out.push(Found { what: What::Stack(kind, n), kept, reason });
		}
	}
	fn item(&mut self, field: u8, level: u8, min: u8, reason: Reason, haul_ok: bool) {
		let spec = roll_item(&mut self.rng, field, level, min);
		let kept = !haul_ok || spec.rarity >= FIRST_KEPT_RARITY;
		self.out.push(Found { what: What::Item(spec), kept, reason });
	}
	/// A gem of any kind, of the quality its level drops, `better` qualities up and `max` at most.
	fn gem(&mut self, level: u8, better: u32, max: u32, reason: Reason) {
		let kind = self.rng.below(GEM_KINDS as u64) as u32;
		self.stack(StackKind::gem(kind, gem_tier(level, better, max)), 1, true, reason);
	}
	fn embers(&mut self, range: (u64, u64), level: u8, kept: bool, reason: Reason) {
		let n = self.rng.between(range.0, range.1);
		self.stack(StackKind::material(EMBERS), scaled(n, level), kept, reason);
	}
}

/// Embers and field materials: `n x (100 + 6 x (level - 1))%`, at least one.
pub fn scaled(n: u64, level: u8) -> u64 {
	(n * (100 + EMBER_PCT_PER_LEVEL as u64 * (level.max(1) as u64 - 1)) / 100).max(1)
}

/// A gathered stack grown by her skill: `n x (100 + GATHER_SKILL_PCT x (skill - 1))%`.
pub fn skilled(n: u64, skill: u8) -> u64 {
	n * (100 + GATHER_SKILL_PCT as u64 * (skill.max(1) as u64 - 1)) / 100
}

/// A gathered stack grown by her skill and then by her GATHER YIELD percent.
pub fn gathered(n: u64, skill: u8, yield_pct: u16) -> u64 {
	skilled(n, skill) * (100 + yield_pct as u64) / 100
}

/// A small life-skill stack (ore, fish, essence) grown by GATHER YIELD: the whole part, and the rest as a chance
/// of one more (two ore with 50% yield are three; one is one or two, evenly). Draws nothing when the percent
/// leaves no rest, so a hero with no yield rolls as before.
pub fn yielded(rng: &mut crate::rng::Rng, n: u64, yield_pct: u16) -> u64 {
	let t = n * (100 + yield_pct as u64);
	t / 100 + (t % 100 != 0 && rng.below(100) < t % 100) as u64
}

/// The quality (1 CHIPPED to 5 PERFECT) of a gem dropped at a level, `better` qualities up and `max` at most.
pub fn gem_tier(level: u8, better: u32, max: u32) -> u32 {
	(1 + GEM_DROP_LEVELS.iter().filter(|l| level >= **l).count() as u32 + better).min(max).clamp(1, GEM_TIERS as u32)
}

/// The salt of the prismatic roll: its own stream, so it shares no draw with anything else a kill rolls.
pub const PRISMATIC_SALT: u64 = 0x7072_6973_6d61_7469;

/// The prismatic roll of one kill for one credited hero: a PRISMATIC item one time in `PRISMATIC_ONE_IN`, of the
/// monster's level and its field's bases. It reads the roll's place and nothing else of her: not her luck, not the
/// item-roll cap, not what she has found or how long she has gone without. An account on reduced drops has that
/// share of it, like every other drop.
pub fn prismatic(secret: u64, key: &RollKey, credit: &Credit, kind: u8, level: u8) -> Option<ItemSpec> {
	let mut rng = Rng::new(roll_seed(secret, key, PRISMATIC_SALT));
	if rng.below(PRISMATIC_ONE_IN as u64) != 0 {
		return None;
	}
	if credit.drops_percent < 100 && rng.below(100) >= credit.drops_percent as u64 {
		return None;
	}
	let field = KINDS[kind as usize % KINDS.len()].field;
	Some(make_item(&mut rng, field, level, PRISMATIC))
}

/// Coin of a cache or chest: `base x (100 + 12 x (level - 1))%`.
pub fn power_coin(base: u64, level: u8) -> u64 {
	base * (100 + POWER_PCT_PER_LEVEL as u64 * (level.max(1) as u64 - 1)) / 100
}

/// What one credited hero gets from `src`. `gate` is her item-roll cap; it is used by the non-boss item
/// rolls of kills only. Drops come out in a fixed order.
pub fn roll(secret: u64, key: &RollKey, credit: &Credit, src: &Source, gate: &mut RollGate) -> Vec<Found> {
	let salt = match src {
		Source::Kill { kind, .. } => *kind as u64,
		Source::TideCache { field, .. } => 100 + *field as u64,
		Source::BossChest { boss, .. } => 200 + *boss as u64,
		Source::WorldChest { .. } => 300,
		Source::Gather { node, .. } => 400 + *node as u64,
	};
	let mut r = Roller { rng: Rng::new(roll_seed(secret, key, salt)), pct: credit.drops_percent, luck: credit.luck, out: Vec::new() };
	match *src {
		Source::Kill { kind, level, flags } => {
			kill(&mut r, key, gate, kind, level, flags);
			if let Some(spec) = prismatic(secret, key, credit, kind, level) {
				r.out.push(Found { what: What::Item(spec), kept: true, reason: Reason::Drop });
			}
		}
		Source::TideCache { field, level } => {
			for _ in 0..TIDE_ITEM_ROLLS {
				if r.pass() {
					r.item(field, level, TIDE_MIN_RARITY, Reason::Cache, false);
				}
			}
			r.embers(EMBER_TIDE, level, true, Reason::Cache);
			r.stack(StackKind::material(FIELD_MATERIAL_BASE + field as u32), scaled(TIDE_FIELD_MATERIAL, level), true, Reason::Cache);
			r.stack(StackKind::COIN, power_coin(TIDE_COIN, level), true, Reason::Cache);
		}
		Source::BossChest { boss, level, first_kill } => {
			let b = &BOSSES[boss as usize % BOSS_COUNT];
			for _ in 0..BOSS_ITEM_ROLLS {
				if r.pass() {
					r.item(b.field, level, BOSS_MIN_RARITY, Reason::Chest, false);
				}
			}
			if r.one_in(CARD_BOSS_ONE_IN) {
				r.stack(StackKind::card(KIND_CARDS + boss as u32), 1, true, Reason::Chest);
			}
			if r.pass() {
				r.gem(level, GEM_BOSS_BETTER, GEM_BOSS_MAX, Reason::Chest);
			}
			if r.one_in(TROPHY_ONE_IN) {
				r.stack(StackKind::material(TROPHY_BASE + boss as u32), 1, true, Reason::Chest);
			}
			if first_kill {
				r.gem(level, GEM_FIRST_KILL_BETTER, GEM_FIRST_KILL_MAX, Reason::Chest);
			}
			r.embers(EMBER_BOSS, level, true, Reason::Chest);
			r.stack(StackKind::material(FIELD_MATERIAL_BASE + b.field as u32), scaled(BOSS_FIELD_MATERIAL, level), true, Reason::Chest);
			r.stack(StackKind::COIN, power_coin(BOSS_COIN, level), true, Reason::Chest);
		}
		Source::WorldChest { level, top } => {
			let min = if top { WORLD_TOP_MIN_RARITY } else { WORLD_MIN_RARITY };
			if r.pass() {
				r.item(5, level, min, Reason::Chest, false);
			}
			if r.one_in(CARD_BOSS_ONE_IN) {
				r.stack(StackKind::card(KIND_CARDS + WORLD_BOSS as u32), 1, true, Reason::Chest);
			}
			if r.one_in(TROPHY_ONE_IN) {
				r.stack(StackKind::material(TROPHY_BASE + WORLD_BOSS as u32), 1, true, Reason::Chest);
			}
			r.embers(EMBER_WORLD, level, true, Reason::Chest);
			r.stack(StackKind::COIN, power_coin(WORLD_COIN, level), true, Reason::Chest);
		}
		// A vein gives embers, now and then a gem, and the field's ore to a miner at its gate; a seam the field's
		// own material; nightshade a potion and now and then a second; a fishing spot a fish; a cairn essence.
		// Her skill grows the yield, `GATHER_SKILL_PCT` more a level past the first, and her GATHER YIELD grows it
		// again (the ore, the fish and the essence too); her GATHER LUCK makes the vein's gem and the second draught likelier.
		Source::Gather { field, level, node, skill, yield_pct, luck_pct } => match node {
			0 => {
				let n = r.rng.between(EMBER_VEIN.0, EMBER_VEIN.1);
				r.stack(StackKind::material(EMBERS), gathered(scaled(n, level), skill, yield_pct), true, Reason::Cache);
				if r.luckier(GEM_VEIN_ONE_IN, luck_pct as u32) {
					r.gem(level, 0, GEM_DROP_MAX, Reason::Cache);
				}
				// The field's ore, for a hero at its MINING gate (rules 6, life skills). Drawn last: the embers and
				// the gem roll as they did before there was ore.
				if let Some((ore, n)) = crate::life::ore(&mut r.rng, field, skill) {
					let n = yielded(&mut r.rng, n, yield_pct);
					r.stack(ore, n, true, Reason::Cache);
				}
			}
			1 => r.stack(StackKind::material(FIELD_MATERIAL_BASE + field as u32), gathered(scaled(SEAM_FIELD_MATERIAL, level), skill, yield_pct), true, Reason::Cache),
			// A fishing spot: the pond's fish by her FISHING; a cairn: essence (rules 6, life skills).
			realm_core::tables::NODE_FISH => {
				if let Some((fish, n)) = crate::life::catch(&mut r.rng, field + 1, skill) {
					let n = yielded(&mut r.rng, n, yield_pct);
					r.stack(crate::life::raw_fish(fish), n, true, Reason::Cache);
				}
			}
			realm_core::tables::NODE_CAIRN => {
				let (essence, n) = crate::life::essence(&mut r.rng, level, skill);
				let n = yielded(&mut r.rng, n, yield_pct);
				r.stack(essence, n, true, Reason::Cache);
			}
			_ => {
				// A second draught one in four, and about half the rest at level 99.
				let extra = (r.luckier(HERB_SECOND_ONE_IN, luck_pct as u32) || r.rng.below(HERB_SKILL_IN as u64) < skill.saturating_sub(1) as u64) as u64;
				r.stack(StackKind::potion(HERB_POTION), 1 + extra, true, Reason::Cache);
			}
		},
	}
	r.out
}

fn kill(r: &mut Roller, key: &RollKey, gate: &mut RollGate, kind: u8, level: u8, flags: u8) {
	let k = &KINDS[kind as usize % KINDS.len()];
	let field = k.field;
	let champion = flags & CHAMPION != 0;
	let elite = flags & ELITE != 0 && !champion;
	// the item roll
	let hit = if champion {
		r.pass()
	} else if elite {
		r.lucky(ELITE_ITEM_ONE_IN)
	} else {
		r.lucky(MONSTER_ITEM_ONE_IN)
	};
	if hit && gate.take(key.tick) {
		let min = if champion { CHAMPION_MIN_RARITY } else { COMMON };
		r.item(field, level, min, Reason::Drop, true);
	}
	// the monster card of its kind
	if r.one_in(if champion { CARD_CHAMPION_ONE_IN } else { CARD_KIND_ONE_IN }) {
		r.stack(StackKind::card(kind_card(kind)), 1, true, Reason::Drop);
	}
	// a gem: now and then from anything, more often from an ELITE and a CHAMPION
	if r.one_in(if champion { GEM_CHAMPION_ONE_IN } else if elite { GEM_ELITE_ONE_IN } else { GEM_MONSTER_ONE_IN }) {
		r.gem(level, 0, GEM_DROP_MAX, Reason::Drop);
	}
	if elite {
		if FIELDS[field as usize].top >= KEY_MIN_FIELD_TOP && r.one_in(KEY_ELITE_ONE_IN) {
			r.stack(StackKind::key(field as u32), 1, true, Reason::Drop);
		}
		if r.one_in(FIELD_MATERIAL_ELITE_ONE_IN) {
			r.stack(StackKind::material(FIELD_MATERIAL_BASE + field as u32), scaled(1, level), false, Reason::Drop);
		}
		if r.pass() {
			r.embers(EMBER_ELITE, level, false, Reason::Drop);
		}
	} else if champion {
		if r.pass() {
			r.embers(EMBER_CHAMPION, level, false, Reason::Drop);
			r.stack(StackKind::material(FIELD_MATERIAL_BASE + field as u32), scaled(FIELD_MATERIAL_CHAMPION, level), false, Reason::Drop);
		}
	} else if r.one_in(EMBER_MONSTER_ONE_IN) {
		r.stack(StackKind::material(EMBERS), scaled(1, level), false, Reason::Drop);
	}
}
