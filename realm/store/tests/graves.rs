//! Gravestones (rules section 7, `Cmd::Grave`): a fall puts her whole bag and her haul in the stone; she takes it
//! back, or its time ends it. Nothing is in two places or in none, and the ledger replays to the same state.
mod common;
use common::*;
use realm_store::*;
use rusqlite::{Connection, params};

const POTION: StackKind = StackKind(100);

fn pit(h: HeroId) -> Owner {
	Owner { kind: PlaceKind::Grave, id: h }
}

fn stone(expires: Millis) -> Gravestone {
	Gravestone { field: 2, x: 1_000, y: -7, expires, coin: 300, xp: 120, belt: [(0, 3), (0, 0), (1, 1)] }
}

/// A hero with three bag items, one worn, one in the bank, and coin, potions and a material in her bag.
fn hero(t: &mut T) -> (AccountId, HeroId, Vec<ItemId>, ItemId, ItemId) {
	let a = t.account(1);
	let h = t.hero(a, "Morwen");
	let worn = t.mint_bag(h, 1);
	let m = t.m();
	t.s.move_item(m, worn, Dest::any(PlaceKind::Worn, h)).unwrap();
	let banked = t.mint_bag(h, 1);
	let m = t.m();
	t.s.move_item(m, banked, Dest::bank(a, 0)).unwrap();
	let bag: Vec<ItemId> = (0..3).map(|_| t.mint_bag(h, 1)).collect();
	t.credit(Owner::bag(h), StackKind::COIN, 500);
	t.credit(Owner::bag(h), POTION, 3);
	t.credit(Owner::bag(h), StackKind::material(2), 6);
	t.credit(Owner::bank(a), StackKind::COIN, 77);
	(a, h, bag, worn, banked)
}

#[test]
fn a_fall_buries_the_whole_bag_and_the_haul_and_taking_it_back_returns_all() {
	let mut t = T::new("grave-bury");
	let (a, h, bag, worn, banked) = hero(&mut t);
	// Something kept in her house's strongbox, and a stack beside it.
	let kept = t.mint_bag(h, 1);
	let m = t.m();
	t.s.move_item(m, kept, Dest::at(PlaceKind::Chest, a, 2, 0)).unwrap();
	t.credit(Owner { kind: PlaceKind::Chest, id: a }, StackKind::material(3), 9);
	let st = stone(t.now + 900_000);
	let m = t.m();
	let n = t.s.grave_bury(m, h, st, vec![spec(1), spec(1)], vec![(StackKind::material(2), 4), (StackKind::material(5), 1)]).unwrap();
	assert_eq!(n, 5, "three from the bag, two of the haul");
	assert!(t.s.items_at(PlaceKind::Bag, h).unwrap().is_empty());
	assert!(t.s.stacks(Owner::bag(h)).unwrap().is_empty());
	let there = t.s.items_at(PlaceKind::Grave, h).unwrap();
	assert_eq!(there.len(), 5);
	assert!(bag.iter().all(|id| there.iter().any(|it| it.id == *id)), "the same items, not copies");
	assert!(there.iter().all(|it| it.origin_hero == Some(h) && it.origin_account == a));
	assert_eq!(t.s.stacks(pit(h)).unwrap(), vec![(StackKind::COIN, 500), (POTION, 3), (StackKind::material(2), 10), (StackKind::material(5), 1)]);
	// What she wears and what is in the bank never go.
	assert_eq!(t.s.item(worn).unwrap().unwrap().place.kind, PlaceKind::Worn);
	assert_eq!(t.s.item(banked).unwrap().unwrap().place.kind, PlaceKind::Bank);
	assert_eq!(t.s.stack(Owner::bank(a), StackKind::COIN).unwrap(), 77);
	// Nor what is in her strongbox (here on the page of her second chest).
	assert_eq!((t.s.item(kept).unwrap().unwrap().place.kind, t.s.item(kept).unwrap().unwrap().place.tab), (PlaceKind::Chest, 2));
	assert_eq!(t.s.stack(Owner { kind: PlaceKind::Chest, id: a }, StackKind::material(3)).unwrap(), 9);
	assert_eq!(t.s.grave(h).unwrap(), Some(st));
	t.ok();
	// The same request again changes nothing.
	let before = t.s.stats().unwrap().digest;
	assert_eq!(t.s.grave_bury(m, h, st, vec![spec(1), spec(1)], vec![(StackKind::material(2), 4), (StackKind::material(5), 1)]).unwrap(), 5);
	assert_eq!(t.s.stats().unwrap().digest, before);
	// She takes it back.
	let m = t.m();
	assert_eq!(t.s.grave_take(m, h).unwrap(), 5);
	assert_eq!(t.s.items_at(PlaceKind::Bag, h).unwrap().len(), 5);
	assert!(t.s.items_at(PlaceKind::Grave, h).unwrap().is_empty());
	assert!(t.s.stacks(pit(h)).unwrap().is_empty());
	assert_eq!(t.s.stacks(Owner::bag(h)).unwrap(), vec![(StackKind::COIN, 500), (POTION, 3), (StackKind::material(2), 10), (StackKind::material(5), 1)]);
	assert_eq!(t.s.grave(h).unwrap(), None);
	t.ok();
	let m = t.m();
	assert!(matches!(t.s.grave_take(m, h), Err(Error::Missing(_))), "no stone stands");
}

#[test]
fn its_time_up_everything_in_it_is_destroyed_and_the_ledger_says_so() {
	let mut t = T::new("grave-end");
	let (_, h, bag, worn, _) = hero(&mut t);
	let st = stone(t.now + 900_000);
	let m = t.m();
	t.s.grave_bury(m, h, st, vec![spec(1)], vec![]).unwrap();
	assert!(t.s.graves_due(st.expires - 1, 10).unwrap().is_empty());
	assert_eq!(t.s.graves_due(st.expires, 10).unwrap(), vec![h]);
	let m = t.m();
	assert_eq!(t.s.grave_end(m, h).unwrap(), 4);
	assert!(bag.iter().all(|id| t.s.item(*id).unwrap().is_none()));
	assert!(t.s.items_at(PlaceKind::Grave, h).unwrap().is_empty() && t.s.stacks(pit(h)).unwrap().is_empty());
	assert!(t.s.items_at(PlaceKind::Bag, h).unwrap().is_empty() && t.s.stacks(Owner::bag(h)).unwrap().is_empty());
	assert!(t.s.item(worn).unwrap().is_some());
	assert_eq!(t.s.grave(h).unwrap(), None);
	assert!(t.s.graves_due(i64::MAX, 10).unwrap().is_empty());
	t.ok();
	let flows = t.s.coin_flows().unwrap();
	assert!(flows.iter().any(|f| f.0 == "DEBIT" && f.1 == "grave" && f.4 == 500), "the coin's end is on record: {flows:?}");
	assert_eq!(t.s.graves_ended(StackKind::COIN).unwrap(), vec![(h, 500)], "and whose stone took it");
	let m = t.m();
	assert!(matches!(t.s.grave_end(m, h), Err(Error::Missing(_))));
}

#[test]
fn a_second_fall_joins_the_stone_that_stands() {
	let mut t = T::new("grave-join");
	let (_, h, _, _, _) = hero(&mut t);
	let st = stone(t.now + 900_000);
	let m = t.m();
	t.s.grave_bury(m, h, st, vec![], vec![]).unwrap();
	let again = t.mint_bag(h, 1);
	t.credit(Owner::bag(h), StackKind::COIN, 40);
	let joined = Gravestone { coin: 350, xp: 127, ..st };
	let m = t.m();
	assert_eq!(t.s.grave_bury(m, h, joined, vec![spec(1)], vec![(POTION, 1)]).unwrap(), 2);
	let there = t.s.items_at(PlaceKind::Grave, h).unwrap();
	assert_eq!(there.len(), 5);
	assert!(there.iter().any(|it| it.id == again));
	assert_eq!(t.s.stack(pit(h), StackKind::COIN).unwrap(), 540);
	assert_eq!(t.s.stack(pit(h), POTION).unwrap(), 4);
	assert_eq!(t.s.grave(h).unwrap(), Some(joined));
	t.ok();
}

#[test]
fn nothing_reaches_or_leaves_a_gravestone_but_by_its_command() {
	let mut t = T::new("grave-closed");
	let (a, h, bag, _, banked) = hero(&mut t);
	let m = t.m();
	t.s.grave_bury(m, h, stone(t.now + 900_000), vec![], vec![]).unwrap();
	let before = t.s.stats().unwrap().digest;
	for actor in [0, a] {
		let m = t.by(actor);
		assert!(matches!(t.s.move_item(m, bag[0], Dest::bag(h)), Err(Error::Invalid(_))), "out by a move");
		let m = t.by(actor);
		assert!(matches!(t.s.move_item(m, banked, Dest::any(PlaceKind::Grave, h)), Err(Error::Invalid(_))), "in by a move");
		let m = t.by(actor);
		assert!(matches!(t.s.stack_transfer(m, pit(h), Owner::bag(h), StackKind::COIN, 1), Err(Error::Invalid(_))), "coin out");
		let m = t.by(actor);
		assert!(matches!(t.s.stack_transfer(m, Owner::bank(a), pit(h), StackKind::COIN, 1), Err(Error::Invalid(_))), "coin in");
		let m = t.by(actor);
		assert!(t.s.sell_item(m, h, bag[0], 5).is_err(), "sold from the stone");
	}
	let m = t.m();
	assert!(matches!(t.s.mint(m, Dest::any(PlaceKind::Grave, h), spec(1), "drop"), Err(Error::Invalid(_))));
	let m = t.m();
	assert!(matches!(t.s.stack_credit(m, pit(h), StackKind::COIN, 5, true, "drop"), Err(Error::Invalid(_))));
	let m = t.by(a);
	assert!(matches!(t.s.grave_take(m, h), Err(Error::NotYours(_))), "the server's, when the field says she took it");
	assert_eq!(t.s.stats().unwrap().digest, before);
	t.ok();
}

#[test]
fn a_bag_filled_meanwhile_spills_what_she_takes_back_to_her_mail() {
	let mut t = T::new("grave-spill");
	let (_, h, bag, _, _) = hero(&mut t);
	let m = t.m();
	t.s.grave_bury(m, h, stone(t.now + 900_000), vec![], vec![]).unwrap();
	for _ in 0..39 {
		t.mint_bag(h, 1);
	}
	let m = t.m();
	assert_eq!(t.s.grave_take(m, h).unwrap(), 3);
	// The potions took the last bag slot; the three items had none left.
	assert_eq!(t.s.stack(Owner::bag(h), POTION).unwrap(), 3);
	assert_eq!(t.s.items_at(PlaceKind::Bag, h).unwrap().len(), 39);
	let mail = t.s.items_at(PlaceKind::Mail, h).unwrap();
	assert_eq!(mail.len(), 3);
	assert!(bag.iter().all(|id| mail.iter().any(|it| it.id == *id)));
	t.ok();
}

#[test]
fn a_trace_and_a_clawback_reach_into_a_gravestone() {
	let mut t = T::new("grave-claw");
	let (a, h, bag, _, _) = hero(&mut t);
	let m = t.m();
	t.s.grave_bury(m, h, stone(t.now + 900_000), vec![], vec![]).unwrap();
	let plan = t.s.clawback_plan(a, 0).unwrap();
	assert!(bag.iter().all(|id| plan.items.contains(id)));
	assert!(plan.stacks.iter().any(|(o, k, n)| *o == pit(h) && *k == StackKind::COIN && *n == 500), "{:?}", plan.stacks);
	let m = t.m();
	let (removed, _, short) = t.s.clawback(m, plan, "dupe").unwrap();
	assert!(bag.iter().all(|id| removed.contains(id)) && short.is_empty());
	assert!(t.s.items_at(PlaceKind::Grave, h).unwrap().is_empty() && t.s.stacks(pit(h)).unwrap().is_empty());
	t.ok();
}

#[test]
fn migrating_a_version_7_store_keeps_every_item_and_never_reuses_an_id() {
	let path = fresh("v7");
	{
		let c = Connection::open(&path).unwrap();
		c.execute_batch("PRAGMA journal_mode = WAL").unwrap();
		assert_eq!(schema::migrate_to(&c, 7).unwrap(), vec![1, 2, 3, 4, 5, 6, 7]);
		// A version 7 store: a hero with one item in her bag, and a second item minted and sold since.
		let req = 7u128.to_be_bytes();
		let sp = ops::spec_data(&spec(1));
		c.execute_batch("BEGIN").unwrap();
		c.execute("INSERT INTO accounts (id, steam_id, created) VALUES (1, 55, 0)", []).unwrap();
		c.execute(
			"INSERT INTO heroes (id, account, name, name_key, race, class, look, stats, deck, belt, waystones, created) \
			VALUES (1, 1, 'Old', 'old', 0, 0, 0, '0,0,0,0,0,0', '0,1,2', '0,0,0', '-1,-1,-1,-1,-1,-1', 0)",
			[],
		)
		.unwrap();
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
		c.execute("INSERT INTO requests VALUES (?1, 0, 'x', 'ok done', 1, 3, 0)", params![&req[..]]).unwrap();
		c.execute_batch("COMMIT").unwrap();
	}
	let s = SqliteStore::open(&path).unwrap();
	assert_eq!(s.stats().unwrap().schema_version, schema::LATEST);
	let it = s.item(1).unwrap().unwrap();
	assert_eq!((it.place, it.origin_account, it.origin_hero, it.mint_seq), (Place { kind: PlaceKind::Bag, owner: 1, tab: 0, slot: 0 }, 1, Some(1), 1));
	let r = s.verify().unwrap();
	assert!(r.ok(), "{:?}", r.problems);
	// The sold item's id is not given again, and the ninth place is open.
	let (id, _) = s.mint(Meta::system(99, 5), Dest::bag(1), spec(1), "drop").unwrap();
	assert_eq!(id, 3);
	assert_eq!(s.grave_bury(Meta::system(100, 6), 1, stone(900_000), vec![spec(1)], vec![]).unwrap(), 3);
	assert_eq!(s.items_at(PlaceKind::Grave, 1).unwrap().len(), 3);
	let r = s.verify().unwrap();
	assert!(r.ok(), "{:?}", r.problems);
	s.close();
	let c = Connection::open(&path).unwrap();
	assert_eq!(schema::migrate(&c).unwrap(), Vec::<i64>::new());
	let indexed: i64 = c.query_row("SELECT count(*) FROM sqlite_master WHERE type = 'index' AND name = 'items_origin' AND tbl_name = 'items'", [], |r| r.get(0)).unwrap();
	assert_eq!(indexed, 1, "the rebuilt table keeps its index");
}
