//! Gravestones (rules section 7, `Cmd::Grave`): what a fallen hero carried waits in the GRAVE place, owner the hero,
//! for her alone, until she takes it back or its time is up. One stone a hero: the `graves` row says where it stands,
//! when it ends, and what the field keeps in it by number (the haul's coin, her unbanked class XP, her belt's
//! charges: none of those was ever in the store). Every item and stack that goes in or out has its ledger row, so a
//! trace and a clawback follow a thing through a stone, and what a stone destroys at its end is on record.

use crate::ops::{Row, Tx, acct_of, i64_of, inv, join_nums, owner_cols, split_nums};
use crate::read;
use crate::types::limits::*;
use crate::types::*;
use rusqlite::{Connection, OptionalExtension, params};

fn pit(hero: HeroId) -> Owner {
	Owner { kind: PlaceKind::Grave, id: hero }
}

fn stone_of(r: &rusqlite::Row) -> rusqlite::Result<Gravestone> {
	let nums: Vec<u8> = split_nums(&r.get::<_, String>(6)?);
	let mut belt = [(0u8, 0u8); BELT];
	for (i, b) in belt.iter_mut().enumerate() {
		*b = (nums.get(i * 2).copied().unwrap_or(0), nums.get(i * 2 + 1).copied().unwrap_or(0));
	}
	Ok(Gravestone { field: r.get(0)?, x: r.get(1)?, y: r.get(2)?, expires: r.get(3)?, coin: r.get::<_, i64>(4)? as u64, xp: r.get::<_, i64>(5)? as u64, belt })
}

/// A hero's stone, if one stands.
pub fn grave(c: &Connection, hero: HeroId) -> Result<Option<Gravestone>> {
	Ok(c.prepare_cached("SELECT field, x, y, expires, coin, xp, belt FROM graves WHERE hero = ?1")?.query_row([hero], stone_of).optional()?)
}

/// Heroes whose stone's time has come, oldest first.
pub fn graves_due(c: &Connection, now: Millis, limit: u32) -> Result<Vec<HeroId>> {
	let mut st = c.prepare_cached("SELECT hero FROM graves WHERE expires <= ?1 ORDER BY expires, hero LIMIT ?2")?;
	let v = st.query_map(params![now, limit], |r| r.get(0))?.collect::<rusqlite::Result<Vec<_>>>()?;
	Ok(v)
}

/// What stones destroyed of one stack kind when their time ran out, by hero: the ledger's record, for an audit
/// that adds up what a hero was given and what she still has.
pub fn graves_ended(c: &Connection, kind: StackKind) -> Result<Vec<(HeroId, u64)>> {
	let mut st = c.prepare_cached(
		"SELECT from_owner, sum(count) FROM ledger WHERE op = 'DEBIT' AND reason = 'grave' AND from_kind = 9 AND stack_kind = ?1 GROUP BY from_owner ORDER BY from_owner",
	)?;
	let v = st.query_map([kind.0], |r| Ok((r.get(0)?, r.get::<_, i64>(1)? as u64)))?.collect::<rusqlite::Result<Vec<_>>>()?;
	Ok(v)
}

fn transfer_row(t: &mut Tx, from: &Owner, to: &Owner, account: AccountId, k: StackKind, n: u64) -> Result<()> {
	t.ledger(Row {
		op: "TRANSFER",
		stack: Some(k),
		from: Some(owner_cols(from)),
		from_acct: Some(account),
		to: Some(owner_cols(to)),
		to_acct: Some(account),
		count: n,
		reason: "grave",
		..Default::default()
	})?;
	Ok(())
}

pub(crate) fn apply(t: &mut Tx, hero: HeroId, act: &GraveAct) -> Result<Reply> {
	// A deleted hero's stone still ends; only a live one falls or takes hers back.
	let h = t.hero_row(hero)?;
	let party = Party::Account(h.account);
	let (bag, pit) = (Owner::bag(hero), pit(hero));
	let stands = grave(t.c, hero)?.is_some();
	let mut moved = 0u64;
	match act {
		GraveAct::Bury { stone, items, stacks } => {
			t.live_hero(hero)?;
			if stone.field as usize >= FIELDS || stone.belt.iter().any(|b| b.1 > 0 && StackKind::potion(b.0 as u32).class() != Some(StackClass::Potion)) {
				return Err(inv("gravestone"));
			}
			for sp in items {
				Tx::check_spec(sp)?;
			}
			for (k, n) in stacks {
				Tx::check_kind(*k, *n)?;
			}
			let mut slot: u32 =
				t.one("SELECT coalesce(max(place_slot) + 1, 0) FROM items WHERE place_kind = 9 AND place_owner = ?1", [hero], |r| r.get(0))?.unwrap_or(0);
			// Everything in her bag.
			for it in read::items_at(t.c, PlaceKind::Bag, hero)? {
				let to = Place { kind: PlaceKind::Grave, owner: hero, tab: 0, slot };
				t.set_place(it.id, &to)?;
				t.move_row("MOVE", &it, party, &to, party)?;
				slot += 1;
				moved += 1;
			}
			for (k, n) in read::stacks(t.c, &bag)?.into_iter().filter(|s| s.1 > 0) {
				t.stack_set(&bag, k, 0)?;
				let have = t.stack_get(&pit, k)?;
				t.stack_set(&pit, k, have.checked_add(n).ok_or_else(|| inv("stack overflow"))?)?;
				transfer_row(t, &bag, &pit, h.account, k, n)?;
			}
			// The haul she carried: it was never in the store, so it is minted for her here.
			for sp in items {
				t.mint_at(&Place { kind: PlaceKind::Grave, owner: hero, tab: 0, slot }, party, sp, "haul")?;
				slot += 1;
				moved += 1;
			}
			for (k, n) in stacks {
				let have = t.stack_get(&pit, *k)?;
				t.stack_set(&pit, *k, have.checked_add(*n).ok_or_else(|| inv("stack overflow"))?)?;
				t.credit_row(&pit, party, *k, *n, true, "haul")?;
			}
			let belt: Vec<u8> = stone.belt.iter().flat_map(|b| [b.0, b.1]).collect();
			t.exec(
				"INSERT INTO graves (hero, field, x, y, expires, coin, xp, belt) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8) \
				ON CONFLICT (hero) DO UPDATE SET field = excluded.field, x = excluded.x, y = excluded.y, expires = excluded.expires, \
				coin = excluded.coin, xp = excluded.xp, belt = excluded.belt",
				params![hero, stone.field, stone.x, stone.y, stone.expires, i64_of(stone.coin, "coin")?, i64_of(stone.xp, "xp")?, join_nums(&belt)],
			)?;
			t.ledger(Row {
				op: "GRAVE",
				to_acct: Some(h.account),
				count: moved,
				reason: if stands { "joined" } else { "raised" },
				data: format!("hero {hero} field {} at {} {} until {} coin {} xp {}", stone.field, stone.x, stone.y, stone.expires, stone.coin, stone.xp),
				..Default::default()
			})?;
		}
		GraveAct::Take => {
			if !stands {
				return Err(Error::Missing(format!("gravestone of hero {hero}")));
			}
			t.live_hero(hero)?;
			let mail = Owner { kind: PlaceKind::Mail, id: hero };
			// The stacks first: her potions keep their bag slots, so the belt she fills again in the field is paid for.
			for (k, n) in read::stacks(t.c, &pit)?.into_iter().filter(|s| s.1 > 0) {
				t.stack_set(&pit, k, 0)?;
				let to = match t.stack_add(&bag, k, n) {
					Ok(_) => bag,
					Err(Error::Full(_)) => {
						t.stack_add(&mail, k, n)?;
						mail
					}
					Err(e) => return Err(e),
				};
				transfer_row(t, &pit, &to, h.account, k, n)?;
			}
			for it in read::items_at(t.c, PlaceKind::Grave, hero)? {
				let (to, _) = match t.resolve(&Dest::bag(hero), &it.spec, false) {
					Ok(x) => x,
					Err(Error::Full(_)) => t.resolve(&Dest::any(PlaceKind::Mail, hero), &it.spec, false)?,
					Err(e) => return Err(e),
				};
				t.set_place(it.id, &to)?;
				t.move_row("MOVE", &it, party, &to, party)?;
				moved += 1;
			}
			t.exec("DELETE FROM graves WHERE hero = ?1", [hero])?;
			t.ledger(Row { op: "GRAVE", to_acct: Some(h.account), count: moved, reason: "taken", data: format!("hero {hero}"), ..Default::default() })?;
		}
		GraveAct::End => {
			if !stands {
				return Err(Error::Missing(format!("gravestone of hero {hero}")));
			}
			for it in read::items_at(t.c, PlaceKind::Grave, hero)? {
				t.destroy(&it, party, "DESTROY", "grave")?;
				moved += 1;
			}
			for (k, n) in read::stacks(t.c, &pit)?.into_iter().filter(|s| s.1 > 0) {
				t.stack_set(&pit, k, 0)?;
				t.debit_row("DEBIT", &pit, party, k, n, "grave")?;
			}
			t.exec("DELETE FROM graves WHERE hero = ?1", [hero])?;
			t.ledger(Row { op: "GRAVE", from_acct: acct_of(party), count: moved, reason: "ended", data: format!("hero {hero}"), ..Default::default() })?;
		}
	}
	Ok(Reply::Count(moved))
}

/// `verify`'s part: nothing lies in a GRAVE place without its stone, and every stone is a hero's.
pub fn check(c: &Connection, problems: &mut Vec<String>) -> Result<()> {
	let q = |sql: &str| -> Result<i64> { Ok(c.query_row(sql, [], |r| r.get(0))?) };
	for (what, sql) in [
		("an item at a gravestone that does not stand", "SELECT count(*) FROM items WHERE place_kind = 9 AND place_owner NOT IN (SELECT hero FROM graves)"),
		("a stack at a gravestone that does not stand", "SELECT count(*) FROM stacks WHERE owner_kind = 9 AND count > 0 AND owner NOT IN (SELECT hero FROM graves)"),
		("a gravestone of a hero that does not exist", "SELECT count(*) FROM graves WHERE hero NOT IN (SELECT id FROM heroes)"),
		("an item at a gravestone in a tab", "SELECT count(*) FROM items WHERE place_kind = 9 AND place_tab <> 0"),
	] {
		let n = q(sql)?;
		if n > 0 && problems.len() < 100 {
			problems.push(format!("{what}: {n}"));
		}
	}
	Ok(())
}
