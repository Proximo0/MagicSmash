//! Prints the loot tables as markdown for `docs/realm/economy.md`: `cargo run --release -p realm-loot --example tables`.
use realm_core::tables::FIELDS;
use realm_loot::cards::*;
use realm_loot::gear::*;
use realm_loot::smith::*;
use realm_loot::tables::*;
use realm_loot::{power_coin, scaled};
use realm_store::ItemSpec;

fn spec(level: u16, rarity: u8, plus: u8) -> ItemSpec {
	ItemSpec { base: 0, gear_slot: 0, item_level: level, rarity, lines: vec![(0, 1)], sockets: 0, plus, bound: false }
}

fn main() {
	println!("| card | name | stat | points | own kind % |\n|---|---|---|---|---|");
	for c in 0..CARD_COUNT {
		let r = card_rule(c).unwrap();
		println!("| {c} | {} | {} | {} | {} |", card_name(c), STAT_NAMES[r.stat as usize], r.points, r.own_pct);
	}
	println!();
	println!("| level | COMMON line | UNCOMMON | RARE | EPIC | RELIC | PRISMATIC |\n|---|---|---|---|---|---|---|");
	for l in [1u16, 10, 20, 30, 40, 50, 60] {
		println!("| {l} | {} | {} | {} | {} | {} | {} |", line_value(l, 0), line_value(l, 1), line_value(l, 2), line_value(l, 3), line_value(l, 4), line_value(l, 5));
	}
	println!();
	println!("| item level | WEAPON, BODY | HEAD, HANDS, FEET, CHARM |\n|---|---|---|");
	for l in [1u16, 10, 25, 40] {
		println!("| {l}+ | {} | {} |", socket_cap(WEAPON, l), socket_cap(HEAD, l));
	}
	println!();
	println!("| rarity | each socket open | at least | mean on a level 40 weapon |\n|---|---|---|---|");
	let mut rng = realm_loot::rng::Rng::new(5);
	for r in 0..RARITIES as u8 {
		let mean = (0..100_000).map(|_| roll_sockets(&mut rng, WEAPON, 40, r) as u64).sum::<u64>() as f64 / 100_000.0;
		println!("| {} | {}% | {} | {mean:.2} |", RARITY_NAMES[r as usize], SOCKET_OPEN_PCT[r as usize], SOCKET_FLOOR[r as usize]);
	}
	println!();
	println!("| gem | in a weapon | in armour | in a charm |\n|---|---|---|---|");
	for k in 0..GEM_KINDS as u8 {
		let cell = |slot: u8| {
			let all: Vec<String> = (1..=GEM_TIERS as u8).map(|q| realm_core::tables::gem_effect(k, q, slot).map(|e| e.1.to_string()).unwrap_or_default()).collect();
			let (stat, _) = realm_core::tables::gem_effect(k, 1, slot).unwrap();
			let name = realm_core::tables::stat_amount(stat, 0);
			format!("{} {}", name.split_once(' ').map(|x| x.1).unwrap_or(""), all.join(" / "))
		};
		println!("| {} | {} | {} | {} |", realm_core::tables::GEM_NAMES[k as usize], cell(0), cell(1), cell(5));
	}
	println!();
	println!("| quality | fits item level | combine three of the one below |\n|---|---|---|");
	for q in 1..=GEM_TIERS {
		let name = realm_core::tables::GEM_TIER_NAMES[q - 1];
		let cost = if q == 1 { "-".to_string() } else { format!("{} coin", combine_coin(q as u32 - 1)) };
		println!("| {} | {}+ | {cost} |", if name.is_empty() { "(plain)" } else { name }, GEM_ITEM_LEVEL[q - 1]);
	}
	println!();
	println!("| item level | salvage COMMON | RARE | RELIC | PRISMATIC | step +1 | step +5 | step +10 | all ten steps | reroll COMMON | reroll RELIC |\n|---|---|---|---|---|---|---|---|---|---|---|");
	for l in [1u16, 10, 20, 30, 40, 50, 60] {
		let (mut e, mut c) = (0, 0);
		for p in 0..10 {
			let k = upgrade_cost(&spec(l, 0, p)).unwrap();
			e += k.embers;
			c += k.coin;
		}
		let s = |p| upgrade_cost(&spec(l, 0, p)).unwrap();
		let (r0, r4) = (reroll_cost(&spec(l, 0, 0)), reroll_cost(&spec(l, 4, 0)));
		println!(
			"| {l} | {} | {} | {} | {} | {}e {}c | {}e {}c | {}e {}c | {e}e {c}c | {}e {}c | {}e {}c |",
			salvage_embers(&spec(l, 0, 0)),
			salvage_embers(&spec(l, 2, 0)),
			salvage_embers(&spec(l, 4, 0)),
			salvage_embers(&spec(l, 5, 0)),
			s(0).embers,
			s(0).coin,
			s(4).embers,
			s(4).coin,
			s(9).embers,
			s(9).coin,
			r0.embers,
			r0.coin,
			r4.embers,
			r4.coin
		);
	}
	println!();
	println!("| field | top level | embers per 1,000 kills | coin of a boss chest |\n|---|---|---|---|");
	for f in FIELDS.iter() {
		let one = (scaled(1, f.top) as f64) / EMBER_MONSTER_ONE_IN as f64 * 0.97 + scaled(3, f.top) as f64 * 0.02 + scaled(10, f.top) as f64 * 0.0005;
		println!("| {} | {} | {:.0} | {} |", f.name, f.top, one * 1000.0, power_coin(BOSS_COIN, f.top));
	}
	println!();
	println!("| boss | field | card stat |\n|---|---|---|");
	for (i, b) in BOSSES.iter().enumerate() {
		println!("| {} | {} | {} |", b.name, FIELDS[b.field as usize].name, STAT_NAMES[BOSS_CARD_STAT[i] as usize]);
	}
}
