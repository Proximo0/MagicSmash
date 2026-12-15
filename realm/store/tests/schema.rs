//! Migrations from version 1 up, and verify catching tampering.
mod common;
use common::*;
use realm_store::*;
use rusqlite::{Connection, params};

#[test]
fn migrate_v1_with_data() {
	let path = fresh("v1");
	{
		let c = Connection::open(&path).unwrap();
		c.execute_batch("PRAGMA journal_mode = WAL").unwrap();
		assert_eq!(schema::migrate_to(&c, 1).unwrap(), vec![1]);
		// a version 1 store: an account, a hero, an item minted into its bag, coin, a move to the bank
		let req = 7u128.to_be_bytes();
		c.execute_batch("BEGIN").unwrap();
		c.execute("INSERT INTO accounts (id, steam_id, created) VALUES (1, 55, 0)", []).unwrap();
		c.execute(
			"INSERT INTO heroes (id, account, name, name_key, race, class, look, stats, deck, belt, waystones, created) \
			VALUES (1, 1, 'Old', 'old', 0, 0, 0, '0,0,0,0,0,0', '0,1,2', '0,0,0', '-1,-1,-1,-1,-1,-1', 0)",
			[],
		)
		.unwrap();
		let sp = ops::spec_data(&spec(1));
		c.execute(
			"INSERT INTO items (id, base, gear_slot, item_level, rarity, lines, sockets, place_kind, place_owner, place_tab, place_slot, minted) \
			VALUES (1, 7, 0, 1, 2, '0:3,3:2', 2, 3, 1, 0, 4, 0)",
			[],
		)
		.unwrap();
		c.execute("INSERT INTO stacks VALUES (1, 1, 1, 30)", []).unwrap();
		c.execute(
			"INSERT INTO ledger (seq, time, request, actor, op, item, to_kind, to_owner, to_tab, to_slot, count, reason, data) \
			VALUES (1, 0, ?1, 0, 'MINT', 1, 1, 1, 0, 0, 1, 'drop', ?2)",
			params![&req[..], sp],
		)
		.unwrap();
		c.execute(
			"INSERT INTO ledger (seq, time, request, actor, op, item, from_kind, from_owner, from_tab, from_slot, to_kind, to_owner, to_tab, to_slot, count) \
			VALUES (2, 0, ?1, 0, 'MOVE', 1, 1, 1, 0, 0, 3, 1, 0, 4, 1)",
			params![&req[..]],
		)
		.unwrap();
		c.execute(
			"INSERT INTO ledger (seq, time, request, actor, op, stack_kind, to_kind, to_owner, count, reason) VALUES (3, 0, ?1, 0, 'CREDIT', 1, 1, 1, 30, 'drop')",
			params![&req[..]],
		)
		.unwrap();
		c.execute("INSERT INTO requests VALUES (?1, 0, 'x', 'ok done', 1, 3, 0)", params![&req[..]]).unwrap();
		c.execute_batch("COMMIT").unwrap();
	}
	let s = SqliteStore::open(&path).unwrap();
	let st = s.stats().unwrap();
	assert_eq!(st.schema_version, schema::LATEST);
	let it = s.item(1).unwrap().unwrap();
	assert_eq!((it.origin_account, it.origin_hero, it.mint_seq), (1, Some(1), 1));
	let r = s.verify().unwrap();
	assert!(r.ok(), "{:?}", r.problems);
	let tr = s.trace(1).unwrap();
	assert_eq!(tr.items.len(), 1);
	assert_eq!(tr.stacks[0].minted, 30);
	// the store works on after migrating
	s.mint(Meta::system(99, 5), Dest::bag(1), spec(1), "drop").unwrap();
	assert!(s.verify().unwrap().ok());
	s.close();
	// reopening applies nothing
	let c = Connection::open(&path).unwrap();
	assert_eq!(schema::migrate(&c).unwrap(), Vec::<i64>::new());
}

/// Version 12: a look from before looks (a palette and a mark) is cleared; one already packed by the core is kept.
#[test]
fn migrate_v8_clears_the_old_looks() {
	let path = fresh("v8looks");
	{
		let c = Connection::open(&path).unwrap();
		c.execute_batch("PRAGMA journal_mode = WAL").unwrap();
		assert_eq!(schema::migrate_to(&c, 8).unwrap(), (1..=8).collect::<Vec<i64>>());
		c.execute("INSERT INTO accounts (id, steam_id, created) VALUES (1, 55, 0)", []).unwrap();
		for (id, look) in [(1i64, 0x0203i64), (2, (1 << 31) | 0x0123_4567), (3, 0)] {
			c.execute(
				"INSERT INTO heroes (id, account, name, name_key, race, class, look, stats, deck, belt, waystones, created) \
				VALUES (?1, 1, ?2, ?3, 0, 1, ?4, '0,0,0,0,0,0', '0,1,2', '0,0,0', '-1,-1,-1,-1,-1,-1', 0)",
				params![id, format!("Old{id}"), format!("old{id}"), look],
			)
			.unwrap();
		}
	}
	let s = SqliteStore::open(&path).unwrap();
	assert_eq!(s.stats().unwrap().schema_version, schema::LATEST);
	let looks: Vec<u32> = (1..=3).map(|id| s.hero(id).unwrap().unwrap().look).collect();
	assert_eq!(looks, vec![0, (1 << 31) | 0x0123_4567, 0]);
	assert!(s.verify().unwrap().ok());
}

#[test]
fn fresh_database_is_latest() {
	let path = fresh("v0");
	let s = SqliteStore::open(&path).unwrap();
	assert_eq!(s.stats().unwrap().schema_version, schema::LATEST);
	assert!(s.verify().unwrap().ok());
}

#[test]
fn verify_catches_tampering() {
	let mut t = T::new("tamper");
	let a = t.account(1);
	let h = t.hero(a, "Morwen");
	let i = t.mint_bag(h, 1);
	t.credit(Owner::bag(h), StackKind::COIN, 10);
	t.ok();
	t.s.close();
	let c = Connection::open(&t.path).unwrap();
	// a coin from nowhere
	c.execute("UPDATE stacks SET count = 11 WHERE kind = 1", []).unwrap();
	let r = read::verify(&c).unwrap();
	assert!(r.problems.iter().any(|p| p.contains("stack")), "{:?}", r.problems);
	c.execute("UPDATE stacks SET count = 10 WHERE kind = 1", []).unwrap();
	assert!(read::verify(&c).unwrap().ok());
	// an item moved with no ledger row
	c.execute("UPDATE items SET place_slot = 9 WHERE id = ?1", [i]).unwrap();
	assert!(!read::verify(&c).unwrap().ok());
	c.execute("UPDATE items SET place_slot = 0 WHERE id = ?1", [i]).unwrap();
	// a request applied twice: its ledger rows repeated after the range
	c.execute(
		"INSERT INTO ledger (seq, time, request, actor, op, stack_kind, to_kind, to_owner, count, reason, minted) \
		SELECT (SELECT max(seq) + 1 FROM ledger), time, request, actor, op, stack_kind, to_kind, to_owner, count, reason, minted FROM ledger WHERE op = 'CREDIT'",
		[],
	)
	.unwrap();
	c.execute("UPDATE stacks SET count = 20 WHERE kind = 1", []).unwrap();
	let r = read::verify(&c).unwrap();
	assert!(r.problems.iter().any(|p| p.contains("request")), "{:?}", r.problems);
	// a bag over 40
	let c2 = Connection::open(&t.path).unwrap();
	drop(c2);
}

/// Schema 9: the per-field deck is gone. A hero's deck column and the learned cards leave; her other progress and
/// a page she still holds stay as they were, and the ledger still adds up.
#[test]
fn migrating_a_version_8_store_drops_the_deck_and_keeps_its_pages() {
	let path = fresh("v8");
	{
		let c = Connection::open(&path).unwrap();
		c.execute_batch("PRAGMA journal_mode = WAL").unwrap();
		assert_eq!(schema::migrate_to(&c, 8).unwrap(), vec![1, 2, 3, 4, 5, 6, 7, 8]);
		let req = 7u128.to_be_bytes();
		c.execute_batch("BEGIN").unwrap();
		c.execute("INSERT INTO accounts (id, steam_id, created) VALUES (1, 55, 0)", []).unwrap();
		c.execute(
			"INSERT INTO heroes (id, account, name, name_key, race, class, look, class_level, class_xp, stats, unspent, deck, belt, \
			waystones, created, picks, gather, bounty) VALUES (1, 1, 'Old', 'old', 2, 3, 9, 7, 1234, '1,2,0,0,3,0', 0, \
			'0,1,2,14,25', '101,0,103', '2,-1,-1,-1,-1,-1', 0, 3, '10,20,30', '4,1,2,3')",
			[],
		)
		.unwrap();
		c.execute("INSERT INTO owned_cards VALUES (1, 25)", []).unwrap();
		// an old page in her bag, from a drop
		c.execute("INSERT INTO stacks VALUES (1, 1, 4020, 2)", []).unwrap();
		c.execute(
			"INSERT INTO ledger (seq, time, request, actor, op, stack_kind, to_kind, to_owner, count, reason, to_acct, minted) \
			VALUES (1, 0, ?1, 0, 'CREDIT', 4020, 1, 1, 2, 'drop', 1, 1)",
			params![&req[..]],
		)
		.unwrap();
		// a kept reply of that time: a hero with her deck written in it stays readable
		c.execute("INSERT INTO requests VALUES (?1, 0, 'x', 'ok done', 1, 1, 0)", params![&req[..]]).unwrap();
		c.execute_batch("COMMIT").unwrap();
	}
	let s = SqliteStore::open(&path).unwrap();
	assert_eq!(s.stats().unwrap().schema_version, schema::LATEST);
	let h = s.hero(1).unwrap().unwrap();
	// her old palette look (9) is cleared by version 12 (looks): she wears her race and class's own
	assert_eq!((h.race, h.class, h.look), (2, 3, 0));
	let p = h.progress;
	assert_eq!((p.class_level, p.class_xp, p.stats, p.unspent), (7, 1234, [1, 2, 0, 0, 3, 0], 0));
	assert_eq!((p.belt, p.waystones, p.picks), ([101, 0, 103], [2, -1, -1, -1, -1, -1], 3));
	assert_eq!((p.gather, p.bounty), ([10, 20, 30], [4, 1, 2, 3]));
	assert_eq!(s.stack(Owner::bag(1), StackKind(4020)).unwrap(), 2, "her old pages are still hers");
	let r = s.verify().unwrap();
	assert!(r.ok(), "{:?}", r.problems);
	// she saves and plays on
	s.hero_save(Meta::system(99, 5), 1, p.clone()).unwrap();
	assert_eq!(s.hero(1).unwrap().unwrap().progress, p);
	s.close();
	let c = Connection::open(&path).unwrap();
	let cols: Vec<String> = c.prepare("SELECT name FROM pragma_table_info('heroes')").unwrap().query_map([], |r| r.get(0)).unwrap().map(|x| x.unwrap()).collect();
	assert!(!cols.iter().any(|n| n == "deck"), "{cols:?}");
	let gone: i64 = c.query_row("SELECT count(*) FROM sqlite_master WHERE name = 'owned_cards'", [], |r| r.get(0)).unwrap();
	assert_eq!(gone, 0);
}

/// Schema 10: four sockets and the PRISMATIC tier. An item of a version 9 store keeps its two sockets and the rune
/// in one of them (now a CHIPPED gem of the same number), ids are never given again, and the store then takes what
/// version 9 refused: six lines, four sockets, rarity 5, a PERFECT gem, a SKULL.
#[test]
fn migrating_a_version_9_store_keeps_sockets_and_opens_four() {
	let path = fresh("v9");
	{
		let c = Connection::open(&path).unwrap();
		c.execute_batch("PRAGMA journal_mode = WAL").unwrap();
		assert_eq!(schema::migrate_to(&c, 9).unwrap(), vec![1, 2, 3, 4, 5, 6, 7, 8, 9]);
		let req = 7u128.to_be_bytes();
		let sp = ops::spec_data(&spec(1));
		c.execute_batch("BEGIN").unwrap();
		c.execute("INSERT INTO accounts (id, steam_id, created) VALUES (1, 55, 0)", []).unwrap();
		c.execute(
			"INSERT INTO heroes (id, account, name, name_key, race, class, look, class_level, class_xp, stats, unspent, belt, \
			waystones, created, picks, gather, bounty) VALUES (1, 1, 'Old', 'old', 2, 3, 9, 7, 1234, '1,2,0,0,3,0', 0, \
			'101,0,103', '2,-1,-1,-1,-1,-1', 0, 3, '10,20,30', '4,1,2,3')",
			[],
		)
		.unwrap();
		// two items minted into her bag; the second was sold since, so the id counter stands at 2
		for (id, slot) in [(1, 0), (2, 1)] {
			c.execute(
				"INSERT INTO items (id, base, gear_slot, item_level, rarity, lines, sockets, place_kind, place_owner, place_tab, place_slot, minted, \
				origin_account, origin_hero, mint_seq) VALUES (?1, 7, 0, 1, 2, '0:3,3:2', 2, 1, 1, 0, ?2, 0, 1, 1, ?1)",
				params![id, slot],
			)
			.unwrap();
			c.execute(
				"INSERT INTO ledger (seq, time, request, actor, op, item, to_kind, to_owner, to_tab, to_slot, count, reason, data, to_acct, minted) \
				VALUES (?1, 0, ?2, 0, 'MINT', ?1, 1, 1, 0, ?3, 1, 'drop', ?4, 1, 1)",
				params![id, &req[..], slot, sp],
			)
			.unwrap();
		}
		c.execute("DELETE FROM items WHERE id = 2", []).unwrap();
		c.execute(
			"INSERT INTO ledger (seq, time, request, actor, op, item, from_kind, from_owner, from_tab, from_slot, count, reason, from_acct) \
			VALUES (3, 0, ?1, 0, 'DESTROY', 2, 1, 1, 0, 1, 1, 'sell', 1)",
			params![&req[..]],
		)
		.unwrap();
		// two grade I runes of MIGHT (kind 2001) dropped; one went into the first socket of item 1
		c.execute("INSERT INTO stacks VALUES (1, 1, 2001, 1)", []).unwrap();
		c.execute(
			"INSERT INTO ledger (seq, time, request, actor, op, stack_kind, to_kind, to_owner, count, reason, to_acct, minted) \
			VALUES (4, 0, ?1, 0, 'CREDIT', 2001, 1, 1, 2, 'drop', 1, 1)",
			params![&req[..]],
		)
		.unwrap();
		c.execute(
			"INSERT INTO ledger (seq, time, request, actor, op, stack_kind, from_kind, from_owner, count, reason, from_acct) \
			VALUES (5, 0, ?1, 0, 'DEBIT', 2001, 1, 1, 1, 'socket', 1)",
			params![&req[..]],
		)
		.unwrap();
		c.execute("UPDATE items SET sock0 = 2001 WHERE id = 1", []).unwrap();
		c.execute(
			"INSERT INTO ledger (seq, time, request, actor, op, item, stack_kind, from_kind, from_owner, from_tab, from_slot, count, data, from_acct) \
			VALUES (6, 0, ?1, 0, 'SOCKET', 1, 2001, 1, 1, 0, 0, 1, '0', 1)",
			params![&req[..]],
		)
		.unwrap();
		c.execute("INSERT INTO requests VALUES (?1, 0, 'x', 'ok done', 1, 6, 0)", params![&req[..]]).unwrap();
		c.execute_batch("COMMIT").unwrap();
		// version 9 refuses what version 10 is for
		for bad in ["sockets = 3", "rarity = 5"] {
			assert!(c.execute(&format!("UPDATE items SET {bad} WHERE id = 1"), []).is_err(), "{bad}");
		}
	}
	let s = SqliteStore::open(&path).unwrap();
	assert_eq!(s.stats().unwrap().schema_version, schema::LATEST);
	let it = s.item(1).unwrap().unwrap();
	assert_eq!((it.spec.sockets, it.spec.rarity, it.spec.lines.clone()), (2, 2, vec![(0, 3), (3, 2)]));
	assert_eq!(it.socketed, vec![Some(StackKind::gem(0, 1)), None], "the rune in its socket is a CHIPPED RUBY now");
	assert_eq!((it.place, it.origin_account, it.mint_seq), (Place { kind: PlaceKind::Bag, owner: 1, tab: 0, slot: 0 }, 1, 1));
	assert_eq!(s.stack(Owner::bag(1), StackKind::gem(0, 1)).unwrap(), 1);
	let r = s.verify().unwrap();
	assert!(r.ok(), "{:?}", r.problems);
	// the old item takes the second rune, and gives the first back
	s.socket(Meta::system(90, 5), 1, 1, 1, StackKind::gem(0, 1)).unwrap();
	s.unsocket(Meta::system(91, 5), 1, 1, 0).unwrap();
	assert_eq!(s.item(1).unwrap().unwrap().socketed, vec![None, Some(StackKind::gem(0, 1))]);
	// a PRISMATIC item: every attribute on it, four sockets; the sold item's id is not given again
	let prismatic = ItemSpec { base: 9, gear_slot: 0, item_level: 50, rarity: 5, lines: (0..6).map(|a| (a, 20)).collect(), sockets: 4, plus: 0, bound: false };
	let (id, _) = s.mint(Meta::system(92, 5), Dest::bag(1), prismatic.clone(), "drop").unwrap();
	assert_eq!(id, 3);
	// a seventh line, a fifth socket and a seventh rarity are still refused
	for bad in [
		ItemSpec { lines: (0..7).map(|a| (a % 6, 20)).collect(), ..prismatic.clone() },
		ItemSpec { sockets: 5, ..prismatic.clone() },
		ItemSpec { rarity: 6, ..prismatic.clone() },
	] {
		assert!(s.mint(Meta::system(93, 5), Dest::bag(1), bad, "drop").is_err());
	}
	// gems of the new kinds and qualities fill all four of its sockets
	let gems = [StackKind::gem(6, 5), StackKind::gem(3, 4), StackKind::gem(0, 1), StackKind::gem(5, 3)];
	for (n, g) in gems.iter().enumerate() {
		if s.stack(Owner::bag(1), *g).unwrap() == 0 {
			s.stack_credit(Meta::system(100 + n as u128, 5), Owner::bag(1), *g, 1, true, "drop").unwrap();
		}
		s.socket(Meta::system(110 + n as u128, 5), 1, id, n as u8, *g).unwrap();
	}
	assert_eq!(s.item(id).unwrap().unwrap().socketed, gems.iter().map(|g| Some(*g)).collect::<Vec<_>>());
	assert!(s.socket(Meta::system(120, 5), 1, id, 4, StackKind::gem(0, 1)).is_err(), "there is no fifth socket");
	s.unsocket(Meta::system(121, 5), 1, id, 3).unwrap();
	assert_eq!(s.stack(Owner::bag(1), StackKind::gem(5, 3)).unwrap(), 1);
	// the feat a prismatic drop earns is kept
	s.hero_feat(Meta::system(122, 5), 1, feats::PRISMATIC).unwrap();
	assert_eq!(s.feats(1).unwrap(), vec![feats::PRISMATIC]);
	let r = s.verify().unwrap();
	assert!(r.ok(), "{:?}", r.problems);
	s.close();
	let c = Connection::open(&path).unwrap();
	assert_eq!(schema::migrate(&c).unwrap(), Vec::<i64>::new());
	let indexed: i64 = c.query_row("SELECT count(*) FROM sqlite_master WHERE type = 'index' AND name = 'items_origin' AND tbl_name = 'items'", [], |r| r.get(0)).unwrap();
	assert_eq!(indexed, 1, "the rebuilt table keeps its index");
	// what does not go in a socket still does not
	assert_eq!(StackKind(2071).class(), None, "there is no eighth gem");
	assert_eq!(StackKind(2006).class(), None, "nor a sixth quality");
	assert_eq!(StackKind::gem(6, 5).gem_parts(), Some((6, 5)));
	assert_eq!(StackKind::COIN.gem_parts(), None);
}

/// Schema 13: a house's strongbox (place 10, CHEST). An item of a version 10 store keeps its four sockets, ids are
/// never given again, and the store then takes an item into the strongbox, 48 slots, never a 49th.
#[test]
fn migrating_a_version_10_store_keeps_items_and_opens_the_strongbox() {
	let path = fresh("v10");
	{
		let c = Connection::open(&path).unwrap();
		c.execute_batch("PRAGMA journal_mode = WAL").unwrap();
		assert_eq!(schema::migrate_to(&c, 10).unwrap(), (1..=10).collect::<Vec<i64>>());
		let req = 7u128.to_be_bytes();
		let four = ItemSpec { base: 7, gear_slot: 0, item_level: 1, rarity: 5, lines: vec![(0, 3), (3, 2)], sockets: 4, plus: 0, bound: false };
		let sp = ops::spec_data(&four);
		c.execute_batch("BEGIN").unwrap();
		c.execute("INSERT INTO accounts (id, steam_id, created) VALUES (1, 55, 0)", []).unwrap();
		c.execute(
			"INSERT INTO heroes (id, account, name, name_key, race, class, look, class_level, class_xp, stats, unspent, belt, \
			waystones, created, picks, gather, bounty) VALUES (1, 1, 'Old', 'old', 2, 3, 9, 7, 1234, '1,2,0,0,3,0', 0, \
			'101,0,103', '2,-1,-1,-1,-1,-1', 0, 3, '10,20,30', '4,1,2,3')",
			[],
		)
		.unwrap();
		c.execute(
			"INSERT INTO items (id, base, gear_slot, item_level, rarity, lines, sockets, place_kind, place_owner, place_tab, \
			place_slot, minted, origin_account, origin_hero, mint_seq) VALUES (4, 7, 0, 1, 5, '0:3,3:2', 4, 1, 1, 0, 0, 0, 1, 1, 1)",
			[],
		)
		.unwrap();
		c.execute(
			"INSERT INTO ledger (seq, time, request, actor, op, item, to_kind, to_owner, to_tab, to_slot, count, reason, data, to_acct, minted) \
			VALUES (1, 0, ?1, 0, 'MINT', 4, 1, 1, 0, 0, 1, 'drop', ?2, 1, 1)",
			params![&req[..], sp],
		)
		.unwrap();
		c.execute("INSERT INTO requests VALUES (?1, 0, 'x', 'ok done', 1, 1, 0)", params![&req[..]]).unwrap();
		c.execute("INSERT INTO sqlite_sequence (name, seq) VALUES ('items', 4)", []).ok();
		c.execute("UPDATE sqlite_sequence SET seq = 4 WHERE name = 'items'", []).unwrap();
		c.execute_batch("COMMIT").unwrap();
		assert!(c.execute("UPDATE items SET place_kind = 10 WHERE id = 4", []).is_err(), "version 10 has no strongbox");
	}
	let s = SqliteStore::open(&path).unwrap();
	assert_eq!(s.stats().unwrap().schema_version, schema::LATEST);
	let it = s.item(4).unwrap().unwrap();
	assert_eq!((it.spec.sockets, it.spec.rarity), (4, 5));
	assert_eq!(it.socketed, vec![None; 4], "four open sockets");
	let p = s.move_item(Meta::system(20, 5), 4, Dest::any(PlaceKind::Chest, 1)).unwrap();
	assert_eq!((p.kind, p.owner, p.slot), (PlaceKind::Chest, 1, 0));
	assert!(s.move_item(Meta::system(21, 5), 4, Dest::at(PlaceKind::Chest, 1, 0, limits::CHEST_SLOTS)).is_err(), "no 49th slot");
	let (id, _) = s.mint(Meta::system(22, 5), Dest::any(PlaceKind::Chest, 1), spec(2), "drop").unwrap();
	assert_eq!(id, 5, "the id counter is carried over");
	// The strongbox's pages (a chest placed in her house opens one): tabs 1..4 hold 48 each, there is no tab 5.
	let p = s.move_item(Meta::system(23, 5), 5, Dest::at(PlaceKind::Chest, 1, limits::CHEST_TABS - 1, limits::CHEST_SLOTS - 1)).unwrap();
	assert_eq!((p.tab, p.slot), (limits::CHEST_TABS - 1, limits::CHEST_SLOTS - 1), "the last page's last slot");
	assert!(s.move_item(Meta::system(24, 5), 5, Dest::at(PlaceKind::Chest, 1, limits::CHEST_TABS, 0)).is_err(), "no sixth page");
	let r = s.verify().unwrap();
	assert!(r.ok(), "{:?}", r.problems);
	assert_eq!(s.items_at(PlaceKind::Chest, 1).unwrap().len(), 2);
}

/// Schema 15 (the friends server's login): a version 14 account keeps its name and has no password; the server
/// sets a hash, an operator's reset empties it, a player may not set one, and the name is found in any case.
#[test]
fn migrating_a_version_14_store_adds_the_password_column() {
	let path = fresh("v14");
	{
		let c = Connection::open(&path).unwrap();
		c.execute_batch("PRAGMA journal_mode = WAL").unwrap();
		assert_eq!(schema::migrate_to(&c, 14).unwrap(), (1..=14).collect::<Vec<i64>>());
		c.execute("INSERT INTO accounts (id, dev_name, created) VALUES (1, 'Ann', 0)", []).unwrap();
		assert!(c.execute("UPDATE accounts SET pass = 'x' WHERE id = 1", []).is_err(), "version 14 has no password");
	}
	let s = SqliteStore::open(&path).unwrap();
	assert_eq!(s.stats().unwrap().schema_version, schema::LATEST);
	assert_eq!(s.login_by_name("Ann").unwrap(), Some((1, None)), "an old account has never set a password");
	assert_eq!(s.login_by_name("ANN").unwrap(), Some((1, None)), "a login name is found in any case");
	assert_eq!(s.login_by_name("Bo").unwrap(), None);
	s.set_password(Meta::system(10, 5), 1, "pbkdf2-sha256$1$00$00").unwrap();
	assert_eq!(s.login_by_name("ann").unwrap(), Some((1, Some("pbkdf2-sha256$1$00$00".into()))));
	let mut player = Meta::system(11, 6);
	player.actor = 1;
	assert!(matches!(s.set_password(player, 1, ""), Err(Error::NotYours(_))), "only the server sets a password");
	s.set_password(Meta::system(12, 7), 1, "").unwrap();
	assert_eq!(s.login_by_name("ann").unwrap(), Some((1, Some(String::new()))), "a reset leaves an empty hash");
	assert!(matches!(s.set_password(Meta::system(13, 8), 99, "x"), Err(Error::Missing(_))));
	let r = s.verify().unwrap();
	assert!(r.ok(), "{:?}", r.problems);
}

/// Version 16 (the stable): a version 15 hero keeps everything, rides nothing and walks no pet, and her account's
/// stable starts empty.
#[test]
fn migrating_a_version_15_store_opens_an_empty_stable() {
	let path = fresh("v15");
	{
		let c = Connection::open(&path).unwrap();
		c.execute_batch("PRAGMA journal_mode = WAL").unwrap();
		assert_eq!(schema::migrate_to(&c, 15).unwrap(), (1..=15).collect::<Vec<i64>>());
		c.execute("INSERT INTO accounts (id, steam_id, created) VALUES (1, 55, 0)", []).unwrap();
		c.execute(
			"INSERT INTO heroes (id, account, name, name_key, race, class, look, class_level, class_xp, stats, unspent, belt, \
			waystones, created, picks, gather, bounty) VALUES (1, 1, 'Old', 'old', 2, 3, 9, 7, 1234, '1,2,0,0,3,0', 0, \
			'101,0,103', '2,-1,-1,-1,-1,-1', 0, 3, '10,20,30', '4,1,2,3')",
			[],
		)
		.unwrap();
		assert!(c.execute("SELECT mount FROM heroes", []).is_err(), "version 15 has no stable");
	}
	let s = SqliteStore::open(&path).unwrap();
	assert_eq!(s.stats().unwrap().schema_version, schema::LATEST);
	assert_eq!(s.stable(1).unwrap(), Stable::default());
	assert_eq!(s.hero(1).unwrap().unwrap().progress.class_xp, 1234);
	s.stable_act(Meta::system(30, 5), 1, StableAct::Grant { beast: 3 }).unwrap();
	s.stable_act(Meta::system(31, 5), 1, StableAct::Choose { mount: 3, pet: 0 }).unwrap();
	assert_eq!(s.stable(1).unwrap(), Stable { owned: vec![3], mount: 3, pet: 0 });
	let r = s.verify().unwrap();
	assert!(r.ok(), "{:?}", r.problems);
}
