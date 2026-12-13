//! Rolls a million kills over the six fields and prints each rate beside the contract's:
//! `cargo run --release -p realm-loot --example million`.
use realm_core::tables::{FIELDS, KINDS};
use realm_core::{CHAMPION, ELITE};
use realm_loot::rng::Rng;
use realm_loot::*;
use realm_store::StackClass;

fn main() {
	let mut rng = Rng::new(2026);
	let n = 1_000_000u64;
	// kills, items, embers, gems, keys, cards, field material, kept items
	let mut t = [[0u64; 8]; 3];
	let mut rar = [0u64; 6];
	// sockets of the items dropped, by rarity: how many items, how many sockets in all
	let mut socks = [[0u64; 2]; 6];
	let mut gems = [[0u64; 5]; 7];
	for i in 0..n {
		let f = &FIELDS[(i % 6) as usize];
		let kind = f.first_kind + rng.below(f.kind_count as u64) as u8;
		let _ = &KINDS[kind as usize];
		let level = f.bottom + rng.below((f.top - f.bottom + 1) as u64) as u8;
		let (tier, flags) = match rng.below(2000) {
			0 => (2, CHAMPION),
			x if x % 50 == 1 => (1, ELITE),
			_ => (0, 0),
		};
		t[tier][0] += 1;
		let key = RollKey { field_seed: 1, tick: i as u32, index: 0, slot: 0 };
		for d in roll(7, &key, &Credit::plain(), &Source::Kill { kind, level, flags }, &mut RollGate::new()) {
			match d.what {
				What::Item(s) => {
					t[tier][1] += 1;
					t[tier][7] += d.kept as u64;
					rar[s.rarity as usize] += 1;
					socks[s.rarity as usize][0] += 1;
					socks[s.rarity as usize][1] += s.sockets as u64;
				}
				What::Stack(k, _) => match k.class().unwrap() {
					StackClass::Material if k.0 == 1000 => t[tier][2] += 1,
					StackClass::Material => t[tier][6] += 1,
					StackClass::Gem => {
						t[tier][3] += 1;
						let (kind, quality) = k.gem_parts().unwrap();
						gems[kind as usize][quality as usize - 1] += 1;
					}
					StackClass::Key => t[tier][4] += 1,
					StackClass::Card => t[tier][5] += 1,
					_ => {}
				},
			}
		}
	}
	let names = ["monster", "ELITE", "CHAMPION"];
	let cols = ["items", "embers", "gems", "keys", "cards", "field material", "kept items"];
	println!("| tier | kills | {} |\n|---|---|{}", cols.join(" | "), "---|".repeat(cols.len()));
	for (i, row) in t.iter().enumerate() {
		let cells: Vec<String> = (1..8).map(|c| format!("{} (1 in {:.0})", row[c], row[0] as f64 / row[c].max(1) as f64)).collect();
		println!("| {} | {} | {} |", names[i], row[0], cells.join(" | "));
	}
	println!("items by rarity (COMMON to PRISMATIC): {rar:?}");
	let mean: Vec<String> = socks.iter().map(|s| if s[0] == 0 { "-".to_string() } else { format!("{:.2}", s[1] as f64 / s[0] as f64) }).collect();
	println!("mean sockets by rarity: {}", mean.join(" "));
	println!();
	println!("| gem | {} |\n|---|---|---|---|---|---|", ["CHIPPED", "FLAWED", "plain", "FLAWLESS", "PERFECT"].join(" | "));
	for (k, row) in gems.iter().enumerate() {
		println!("| {} | {} |", realm_core::tables::GEM_NAMES[k], row.iter().map(|n| n.to_string()).collect::<Vec<_>>().join(" | "));
	}
	// The prismatic roll over a hundred million kills (its own stream: nothing else is rolled here).
	let big = 100_000_000u64;
	let mut hits = 0u64;
	let mut longest = 0u64;
	let mut last = 0u64;
	for i in 0..big {
		let key = RollKey { field_seed: 1, tick: i as u32, index: (i >> 32) as u32, slot: 0 };
		if prismatic(7, &key, &Credit::plain(), 30, 44).is_some() {
			hits += 1;
			longest = longest.max(i - last);
			last = i;
		}
	}
	println!();
	println!("prismatic: {hits} in {big} kills (1 in {:.0}); the longest wait between two was {longest} kills", big as f64 / hits.max(1) as f64);
}
