//! Gravestones on the gateway (rules section 7). The field decides everything a stone does (`realm_core::Grave`:
//! where it stands, its clock, who takes it); the gateway keeps what the field cannot hold: a fall moves her whole
//! bag and her haul's items into the store's GRAVE place (`realm_store::Cmd::Grave`), taking the stone back returns
//! them to her bag, and a stone whose time is up destroys them. The stone's row in the store carries what the field
//! holds in it by number (the haul's coin, her unbanked class XP, her belt's charges) and the moment it ends, so a
//! hero who is out of the field, or a server that restarts, loses nothing she could still walk back to.
//!
//! Whose clock: while she is in a field, the field's (`Grave::left`, in ticks; it tells the flush when the stone is
//! lost). While she is not, the store's (`Gravestone::expires`): the world thread ends the stones that are due, and
//! a ticket issued after that moment ends hers first.

use super::wire::{WResp, GRAVE_ASKED, GRAVE_FELL, GRAVE_LOST, GRAVE_TAKEN};
use crate::gateway::{now_ms, Gateway, Loc};
use crate::proto::{resp_frame, Resp};
use realm_loot::Haul;
use realm_server::host::Flush;
use realm_store::{Error, Gravestone, Meta, Owner, PlaceKind, StackKind, Store};
use std::sync::atomic::Ordering;
use std::time::Duration;

/// Milliseconds a field tick lasts (20 a second).
const TICK_MS: i64 = 1_000 / realm_core::TICK_HZ as i64;
/// The world thread looks for stones that are due this often.
const SWEEP_MS: i64 = 1_000;
/// Stones ended in one sweep, at most.
const SWEEP_MOST: u32 = 200;

/// The steps of a flush that touch a stone, each with its own store request.
const STEP_END: u8 = 0;
const STEP_BURY: u8 = 1;
const STEP_TAKE: u8 = 2;

/// The store request id of a flush's gravestone step: the ticket, bit 62 (a flush id holds a seq and an attempt in
/// bits 0..43, a delivery or a gather id sets only bits under 32, a plunder id sets bit 63 and a bounty id bit 61
/// with nothing above bit 55 beside it), the step in bits 56..58, the attempt in bits 48..51 and the flush's number
/// in bits 16..47.
pub fn grave_id(ticket: u64, seq: u32, step: u8, attempt: u8) -> u128 {
    ((ticket as u128) << 64) | 1u128 << 62 | ((step as u128 & 0x7) << 56) | ((attempt as u128 & 0xF) << 48) | ((seq as u128) << 16)
}

impl Gateway {
    /// One store command of a stone, tried again while the database is busy. A repeat of a flush is refused by its
    /// request id and counts as done.
    fn grave_cmd(&self, what: &str, hero: i64, id: impl Fn(u8) -> u128, run: impl Fn(Meta) -> realm_store::Result<u64>) -> bool {
        let now = now_ms();
        for attempt in 0..8u8 {
            match run(Meta::new(id(attempt), 0, now)) {
                Ok(_) | Err(Error::RequestMismatch) => return true,
                Err(Error::Db(_)) => std::thread::sleep(Duration::from_millis(50)),
                Err(e) => {
                    eprintln!("realm-gateway: gravestone of hero {hero} not {what}: {e}");
                    return false;
                }
            }
        }
        false
    }

    /// What a flush says of her stone, in the store: its time ran out, then this flush's fall (her bag and what the
    /// fall left of her haul, `buried`), then she took it back. Each change is counted and pushed to her when the
    /// flush is `fresh`: one applied again runs the same store requests, which change nothing, and says nothing.
    pub(crate) fn grave_apply(&self, hero: i64, f: &Flush, buried: Haul, fresh: bool) {
        if f.grave.lost {
            let was = gone(self.grave_view(hero, GRAVE_LOST));
            if self.grave_cmd("ended", hero, |a| grave_id(f.ticket, f.seq, STEP_END, a), |m| self.store.grave_end(m, hero)) && fresh {
                self.world.count(|s| s.graves_lost += 1);
                self.grave_tell(hero, was);
            }
        }
        if let Some(g) = f.grave.mark.filter(|_| f.fell > 0) {
            let stone = Gravestone { field: g.field, x: g.x, y: g.y, expires: now_ms() + g.left as i64 * TICK_MS, coin: g.coin as u64, xp: g.xp as u64, belt: g.belt };
            let stacks: Vec<(StackKind, u64)> = buried.stacks.iter().map(|(k, v)| (StackKind(*k), *v)).collect();
            if self.grave_cmd("raised", hero, |a| grave_id(f.ticket, f.seq, STEP_BURY, a), |m| self.store.grave_bury(m, hero, stone, buried.items.clone(), stacks.clone())) && fresh {
                self.world.count(|s| s.graves_raised += 1);
                self.grave_tell(hero, self.grave_view(hero, GRAVE_FELL));
            }
        }
        if f.grave.taken {
            let was = gone(self.grave_view(hero, GRAVE_TAKEN));
            if self.grave_cmd("taken", hero, |a| grave_id(f.ticket, f.seq, STEP_TAKE, a), |m| self.store.grave_take(m, hero)) && fresh {
                self.world.count(|s| s.graves_taken += 1);
                self.grave_tell(hero, was);
            }
        }
    }

    /// Her stone as her next outing carries it: none when its time is up (it is ended here, before she goes).
    pub(crate) fn grave_outing(&self, hero: i64) -> realm_core::Grave {
        let Ok(Some(st)) = self.store.grave(hero) else { return realm_core::Grave::default() };
        let now = now_ms();
        if st.expires <= now {
            self.grave_end(hero, now);
            return realm_core::Grave::default();
        }
        let left = ((st.expires - now) / TICK_MS).clamp(1, u32::MAX as i64) as u32;
        let cap = |v: u64| v.min(u32::MAX as u64) as u32;
        realm_core::Grave { field: st.field, x: st.x, y: st.y, left, coin: cap(st.coin), xp: cap(st.xp), belt: st.belt, hold: 0 }
    }

    /// Ends a stone whose time is up while its hero is in no field, and tells her if she is connected.
    fn grave_end(&self, hero: i64, now: i64) {
        let was = gone(self.grave_view(hero, GRAVE_LOST));
        match self.store.grave_end(Meta::new(self.request_id(), 0, now), hero) {
            Ok(_) => {
                self.world.count(|s| s.graves_lost += 1);
                self.grave_tell(hero, was);
            }
            Err(Error::Missing(_)) => {}
            Err(e) => eprintln!("realm-gateway: gravestone of hero {hero} not ended: {e}"),
        }
    }

    /// The world thread's part: the stones that are due, of heroes who are in no field (a field ends its own).
    pub(crate) fn grave_sweep(&self) {
        // The time of the last sweep, not of the last call: the world thread calls four times a second, and a clock
        // that every call wound back let only the first sweep through.
        let now = now_ms();
        if now - self.world.graves_swept.load(Ordering::Relaxed) < SWEEP_MS {
            return;
        }
        self.world.graves_swept.store(now, Ordering::Relaxed);
        let Ok(due) = self.store.graves_due(now, SWEEP_MOST) else { return };
        for hero in due {
            let out = matches!(self.locs.lock().unwrap().get(&hero), Some(Loc::Field { .. }));
            if !out {
                self.grave_end(hero, now);
            }
        }
    }

    /// Her stone as her client is told it (`left` 0: none stands).
    pub(crate) fn grave_view(&self, hero: i64, why: u8) -> WResp {
        let none = WResp::Grave { hero, why, field: 0, x: 0, y: 0, left: 0, coin: 0, xp: 0, bag_coin: 0, items: 0, stacks: 0 };
        let Ok(Some(st)) = self.store.grave(hero) else { return none };
        let pit = Owner { kind: PlaceKind::Grave, id: hero };
        let items = self.store.items_at(PlaceKind::Grave, hero).map_or(0, |v| v.len());
        let stacks = self.store.stacks(pit).unwrap_or_default();
        let bag_coin = stacks.iter().find(|s| s.0 == StackKind::COIN).map_or(0, |s| s.1);
        let px = |v: i32| (v / realm_core::SUB).clamp(0, u16::MAX as i32) as u16;
        WResp::Grave {
            hero,
            why,
            field: st.field,
            x: px(st.x),
            y: px(st.y),
            left: ((st.expires - now_ms()).max(0) / 1_000) as u32,
            coin: st.coin,
            xp: st.xp,
            bag_coin,
            items: items.min(u16::MAX as usize) as u16,
            stacks: stacks.iter().filter(|s| s.0 != StackKind::COIN && s.1 > 0).count().min(u16::MAX as usize) as u16,
        }
    }

    /// Pushes her stone's news to her connection, in a field or in town.
    fn grave_tell(&self, hero: i64, news: WResp) {
        let tx = match self.locs.lock().unwrap().get(&hero) {
            Some(Loc::Field { out, .. }) => Some(out.clone()),
            Some(Loc::Town { conn }) | Some(Loc::Queue { conn }) => self.world.sessions.lock().unwrap().get(conn).cloned(),
            None => None,
        };
        if let Some(tx) = tx {
            let _ = tx.send(resp_frame(0, &Resp::WorldPush(news)));
        }
    }

    /// `WReq::Grave`: her stone now.
    pub(crate) fn grave_asked(&self, hero: i64) -> WResp {
        self.grave_view(hero, GRAVE_ASKED)
    }
}

/// A stone that stands no more (taken, or lost): the numbers say what it held, `left` that none stands.
fn gone(mut v: WResp) -> WResp {
    if let WResp::Grave { left, .. } = &mut v {
        *left = 0;
    }
    v
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::gateway::{Config, Ticket};
    use crate::proto::read_frame;
    use realm_core::tables::{BELT, GRAVE_TICKS};
    use realm_core::SUB;
    use realm_server::host::{GraveNews, Leave};
    use realm_store::{Dest, ItemSpec, SqliteStore};
    use std::sync::mpsc::{channel, Receiver};
    use std::sync::Arc;
    use std::time::Instant;

    const T1: u64 = 0x1111;

    /// A gateway on its own store and one hero in a field with the ticket `T1`. In her bag: an item, 75 coin and 3
    /// potions. Safe whatever happens to her: the item she wears, and an item and 40 coin in her bank.
    struct Yard {
        gw: Arc<Gateway>,
        store: Arc<SqliteStore>,
        db: std::path::PathBuf,
        account: i64,
        hero: i64,
        /// The item in her bag, the one she wears and the one in her bank.
        things: [i64; 3],
        rx: Receiver<Vec<u8>>,
    }

    impl Drop for Yard {
        fn drop(&mut self) {
            self.gw.shutdown();
            for s in ["", "-wal", "-shm"] {
                let _ = std::fs::remove_file(format!("{}{s}", self.db.display()));
            }
        }
    }

    fn spec(level: u16) -> ItemSpec {
        ItemSpec { base: 3, gear_slot: 1, item_level: level, rarity: 1, lines: vec![(0, 2)], sockets: 0, plus: 0, bound: false }
    }

    fn yard(name: &str) -> Yard {
        let db = std::env::temp_dir().join(format!("realm-grave-{}-{name}.db", std::process::id()));
        for s in ["", "-wal", "-shm"] {
            let _ = std::fs::remove_file(format!("{}{s}", db.display()));
        }
        let store = Arc::new(SqliteStore::open(&db).unwrap());
        let gw = Gateway::start(store.clone(), Config { dev_login: true, secret: 5, ..Config::default() });
        let sys = || Meta::system(gw.request_id(), 1);
        let account = store.account_by_dev_name(sys(), name).unwrap();
        let hero = store.hero_create(sys(), account, "Mourner", 0, 1, 0, false).unwrap();
        let worn = store.mint(sys(), Dest::bag(hero), spec(1), "drop").unwrap().0;
        store.move_item(sys(), worn, Dest::at(PlaceKind::Worn, hero, 0, 1)).unwrap();
        let carried = store.mint(sys(), Dest::bag(hero), spec(1), "drop").unwrap().0;
        let banked = store.mint(sys(), Dest::bank(account, 0), spec(2), "drop").unwrap().0;
        store.stack_credit(sys(), Owner::bag(hero), StackKind::COIN, 75, true, "drop").unwrap();
        store.stack_credit(sys(), Owner::bag(hero), StackKind::potion(0), 3, true, "drop").unwrap();
        store.stack_credit(sys(), Owner::bank(account), StackKind::COIN, 40, true, "drop").unwrap();
        let (tx, rx) = channel();
        gw.tickets.lock().unwrap().insert(
            T1,
            Ticket { hero, account, field: 0, coin: 0, xp: 0, levels: 0, potions: 0, found: 0, gathered: 0, host: 1, conn: 0, driven: false, moved: None, key: Default::default(), kicked: false, stone_seq: 0 },
        );
        gw.locs.lock().unwrap().insert(hero, Loc::Field { ticket: T1, out: tx });
        Yard { gw, store, db, account, hero, things: [carried, worn, banked], rx }
    }

    impl Yard {
        /// The haul she carries and has not banked: two items and ten of a material.
        fn haul(&self) {
            let mut loot = self.gw.loot.lock().unwrap();
            let tl = loot.entry(T1).or_default();
            tl.haul.add_item(spec(4));
            tl.haul.add_item(spec(5));
            tl.haul.add_stack(StackKind::material(1), 10);
        }

        /// A flush of her ticket that says nothing yet.
        fn flush(&self, seq: u32) -> Flush {
            Flush { hero: self.hero as u64, ticket: T1, seq, coin: 0, lost_coin: 0, xp: 0, potions: [0; realm_core::tables::POTION_IDS], waystone: None, fell: 0, banked: false, left: None, mark: None, plunders: Vec::new(), plunder_coin: Vec::new(), grave: GraveNews::default(), points: [0; 6] }
        }

        /// The flush of a fall that left `stone` standing.
        fn fall(&self, seq: u32, stone: realm_core::Grave) -> Flush {
            Flush { fell: 1, lost_coin: stone.coin as u64, grave: GraveNews { mark: Some(stone), ..GraveNews::default() }, ..self.flush(seq) }
        }

        fn ids(&self, kind: PlaceKind, owner: i64) -> Vec<i64> {
            self.store.items_at(kind, owner).unwrap().iter().map(|i| i.id).collect()
        }

        /// The stacks of a place that hold anything, in kind order.
        fn held(&self, owner: Owner) -> Vec<(StackKind, u64)> {
            let mut v: Vec<(StackKind, u64)> = self.store.stacks(owner).unwrap().into_iter().filter(|s| s.1 > 0).collect();
            v.sort();
            v
        }

        fn pit(&self) -> Owner {
            Owner { kind: PlaceKind::Grave, id: self.hero }
        }

        /// What no fall, flee or lost stone may touch: the item she wears, and her bank's item and coin.
        fn safe(&self) -> bool {
            self.ids(PlaceKind::Worn, self.hero) == vec![self.things[1]]
                && self.ids(PlaceKind::Bank, self.account) == vec![self.things[2]]
                && self.held(Owner::bank(self.account)) == vec![(StackKind::COIN, 40)]
        }
    }

    /// A stone 900 px east and 700 px south of the field's corner with 30 coin of her haul, 12 class XP and two
    /// charges of her belt in it, and `left` ticks to stand.
    fn stone(left: u32) -> realm_core::Grave {
        let mut belt = [(0u8, 0u8); BELT];
        belt[0] = (0, 2);
        realm_core::Grave { field: 0, x: 900 * SUB, y: 700 * SUB, left, coin: 30, xp: 12, belt, hold: 0 }
    }

    /// What was pushed to a connection since the last look.
    fn pushed(rx: &Receiver<Vec<u8>>) -> Vec<Resp> {
        rx.try_iter().filter_map(|b| read_frame(&mut &b[..]).ok().flatten().and_then(|(t, _, body)| Resp::decode(t, &body))).collect()
    }

    /// The stone's news among `v` that was pushed for `why`.
    fn news(v: &[Resp], why: u8) -> Option<WResp> {
        v.iter().find_map(|r| match r {
            Resp::WorldPush(w @ WResp::Grave { why: y, .. }) if *y == why => Some(w.clone()),
            _ => None,
        })
    }

    const BAG_STACKS: [(StackKind, u64); 2] = [(StackKind::COIN, 75), (StackKind(100), 3)];
    const PIT_STACKS: [(StackKind, u64); 3] = [(StackKind::COIN, 75), (StackKind(100), 3), (StackKind(1001), 10)];

    /// Rules 7: a fall takes everything she carries (her whole bag and the haul she had not banked) to her stone,
    /// tells her, and leaves what she wears and her bank alone; taking the stone back returns all of it, once.
    #[test]
    fn a_fall_leaves_her_bag_and_her_haul_at_her_stone_until_she_takes_it_back() {
        let y = yard("fall");
        assert_eq!((StackKind::potion(0), StackKind::material(1)), (StackKind(100), StackKind(1001)));
        assert_eq!(y.held(Owner::bag(y.hero)), BAG_STACKS);
        y.haul();
        let f = y.fall(1, stone(GRAVE_TICKS));
        let t0 = now_ms();
        y.gw.apply(f.clone());
        assert!(y.ids(PlaceKind::Bag, y.hero).is_empty() && y.held(Owner::bag(y.hero)).is_empty(), "nothing is left in her bag");
        let lying = y.store.items_at(PlaceKind::Grave, y.hero).unwrap();
        assert_eq!(lying.len(), 3, "her bag's item and her haul's two: {lying:?}");
        assert!(lying.iter().any(|i| i.id == y.things[0]) && lying.iter().all(|i| i.origin_hero == Some(y.hero)));
        assert_eq!(y.held(y.pit()), PIT_STACKS, "her bag's coin and potions and her haul's material");
        assert!(y.gw.loot.lock().unwrap()[&T1].haul.is_empty(), "a fall leaves her no haul");
        assert!(y.safe(), "what she wears and her bank are never touched");
        let st = y.store.grave(y.hero).unwrap().expect("a stone stands");
        assert_eq!((st.field, st.x, st.y, st.coin, st.xp, st.belt), (0, 900 * SUB, 700 * SUB, 30, 12, stone(1).belt));
        let life = GRAVE_TICKS as i64 * TICK_MS;
        assert_eq!(life, 15 * 60 * 1_000, "a stone stands fifteen minutes");
        assert!((t0 + life..=now_ms() + life).contains(&st.expires), "it ends fifteen minutes from the fall: {}", st.expires - t0);
        // She is told at once: where it stands, how long, and what lies in it; nothing was banked.
        let told = pushed(&y.rx);
        let Some(WResp::Grave { hero, field: 0, x: 900, y: 700, left, coin: 30, xp: 12, bag_coin: 75, items: 3, stacks: 2, .. }) = news(&told, GRAVE_FELL) else {
            panic!("no news of the stone: {told:?}")
        };
        assert!(hero == y.hero && (840..=900).contains(&left), "{left} s left");
        assert!(told.iter().any(|r| matches!(r, Resp::Outing { coin: 0, xp: 0, left: 255, .. })), "{told:?}");
        // Asked a moment later (a second may have passed on a loaded box): the same stone.
        let asked = y.gw.grave_asked(y.hero);
        let WResp::Grave { left: now_left, .. } = asked else { panic!() };
        assert!((left.saturating_sub(60)..=left).contains(&now_left), "{now_left} s after {left} s");
        assert_eq!(asked, WResp::Grave { hero: y.hero, why: GRAVE_ASKED, field: 0, x: 900, y: 700, left: now_left, coin: 30, xp: 12, bag_coin: 75, items: 3, stacks: 2 });
        // The same flush again (the host sends it until it is acknowledged) buries nothing twice.
        y.gw.apply(f);
        assert_eq!((y.ids(PlaceKind::Grave, y.hero).len(), y.held(y.pit())), (3, PIT_STACKS.to_vec()));
        assert_eq!(y.store.grave(y.hero).unwrap(), Some(st));
        // She holds interact at it: the field says so, and all of it is in her bag again.
        let take = Flush { grave: GraveNews { taken: true, ..GraveNews::default() }, ..y.flush(2) };
        y.gw.apply(take.clone());
        let back = y.ids(PlaceKind::Bag, y.hero);
        assert!(back.len() == 3 && back.contains(&y.things[0]), "{back:?}");
        assert_eq!(y.held(Owner::bag(y.hero)), PIT_STACKS);
        assert!(y.ids(PlaceKind::Grave, y.hero).is_empty() && y.held(y.pit()).is_empty() && y.store.grave(y.hero).unwrap().is_none());
        let told = pushed(&y.rx);
        assert_eq!(news(&told, GRAVE_TAKEN), Some(WResp::Grave { hero: y.hero, why: GRAVE_TAKEN, field: 0, x: 900, y: 700, left: 0, coin: 30, xp: 12, bag_coin: 75, items: 3, stacks: 2 }));
        y.gw.apply(take);
        assert_eq!((y.ids(PlaceKind::Bag, y.hero).len(), y.held(Owner::bag(y.hero))), (3, PIT_STACKS.to_vec()), "taken once");
        assert_eq!(y.gw.grave_asked(y.hero), WResp::Grave { hero: y.hero, why: GRAVE_ASKED, field: 0, x: 0, y: 0, left: 0, coin: 0, xp: 0, bag_coin: 0, items: 0, stacks: 0 });
        let s = y.gw.world.stats();
        assert_eq!((s.graves_raised, s.graves_taken, s.graves_lost), (1, 1, 0));
        assert!(y.safe() && y.store.verify().unwrap().ok(), "{:?}", y.store.verify().unwrap().problems);
    }

    /// Rules 7: fleeing a field is dying where she stood. Her outing ends with nothing banked, her bag and haul lie
    /// at the stone, and her next outing carries it (the field it stands in, its place and the time it has left).
    /// A hero who drops out of a vault, where no stone can stand, loses her haul and keeps her bag.
    #[test]
    fn a_hero_who_flees_a_field_dies_where_she_stood_and_one_who_flees_a_vault_keeps_her_bag() {
        let y = yard("flee");
        y.haul();
        y.gw.apply(Flush { left: Some(Leave::Disconnect), ..y.fall(1, stone(GRAVE_TICKS)) });
        assert!(y.ids(PlaceKind::Bag, y.hero).is_empty() && y.held(Owner::bag(y.hero)).is_empty());
        assert_eq!((y.ids(PlaceKind::Grave, y.hero).len(), y.held(y.pit())), (3, PIT_STACKS.to_vec()));
        let told = pushed(&y.rx);
        assert!(news(&told, GRAVE_FELL).is_some(), "{told:?}");
        assert!(told.iter().any(|r| matches!(r, Resp::Outing { coin: 0, xp: 0, left: 2, found: 0, .. })), "she fled with nothing: {told:?}");
        assert!(!y.gw.tickets.lock().unwrap().contains_key(&T1) && !y.gw.locs.lock().unwrap().contains_key(&y.hero), "her outing is over");
        let next = y.gw.grave_outing(y.hero);
        assert_eq!(realm_core::Grave { left: 0, ..next }, realm_core::Grave { left: 0, ..stone(0) });
        assert!((GRAVE_TICKS - 1_200..=GRAVE_TICKS).contains(&next.left), "the time it has left goes with her: {}", next.left);
        assert!(y.safe() && y.store.verify().unwrap().ok());

        let v = yard("flee-vault");
        v.haul();
        v.gw.apply(Flush { left: Some(Leave::Disconnect), lost_coin: 30, ..v.flush(1) });
        assert_eq!((v.ids(PlaceKind::Bag, v.hero), v.held(Owner::bag(v.hero))), (vec![v.things[0]], BAG_STACKS.to_vec()), "her bag is hers");
        assert!(v.store.grave(v.hero).unwrap().is_none() && v.ids(PlaceKind::Grave, v.hero).is_empty() && v.held(v.pit()).is_empty());
        assert!(!v.gw.loot.lock().unwrap().contains_key(&T1), "the haul she fled with is gone");
        assert_eq!(v.gw.grave_outing(v.hero), realm_core::Grave::default());
        assert!(news(&pushed(&v.rx), GRAVE_FELL).is_none());
        assert!(v.safe() && v.store.verify().unwrap().ok());
    }

    /// Rules 7: one stone a hero. What she loses while it stands joins it where it is, on the clock it has.
    #[test]
    fn a_second_fall_joins_the_stone_where_it_stands_on_the_clock_it_has() {
        let y = yard("join");
        y.gw.apply(y.fall(1, stone(GRAVE_TICKS)));
        let first = y.store.grave(y.hero).unwrap().unwrap();
        // She wakes, finds an item and 20 coin (a chest pays into her bag), and falls again a hundred seconds on:
        // the field's stone has not moved, holds more, and has that much less time.
        let sys = || Meta::system(y.gw.request_id(), 1);
        let found = y.store.mint(sys(), Dest::bag(y.hero), spec(6), "chest").unwrap().0;
        y.store.stack_credit(sys(), Owner::bag(y.hero), StackKind::COIN, 20, true, "chest").unwrap();
        let later = realm_core::Grave { coin: 35, xp: 20, ..stone(GRAVE_TICKS - 2_000) };
        y.gw.apply(y.fall(2, later));
        let st = y.store.grave(y.hero).unwrap().unwrap();
        assert_eq!((st.field, st.x, st.y, st.coin, st.xp), (0, first.x, first.y, 35, 20));
        assert!(st.expires < first.expires && first.expires - st.expires > 40_000, "a second fall buys no time: {}", first.expires - st.expires);
        let lying = y.ids(PlaceKind::Grave, y.hero);
        assert!(lying.len() == 2 && lying.contains(&y.things[0]) && lying.contains(&found), "{lying:?}");
        assert_eq!(y.held(y.pit()), vec![(StackKind::COIN, 95), (StackKind(100), 3)]);
        assert!(y.ids(PlaceKind::Bag, y.hero).is_empty() && y.held(Owner::bag(y.hero)).is_empty());
        assert!(y.safe() && y.store.verify().unwrap().ok());
    }

    /// Rules 7: a stone whose time is up is gone with all it held. In the field the field says so (its clock); out of
    /// it the store's clock does, and the world thread ends the stone and tells her in town.
    #[test]
    fn a_stone_whose_time_is_up_is_gone_with_all_it_held() {
        let y = yard("lost");
        y.haul();
        y.gw.apply(y.fall(1, stone(GRAVE_TICKS)));
        pushed(&y.rx);
        let lost = Flush { grave: GraveNews { lost: true, ..GraveNews::default() }, ..y.flush(2) };
        y.gw.apply(lost.clone());
        y.gw.apply(lost);
        assert!(y.store.grave(y.hero).unwrap().is_none() && y.ids(PlaceKind::Grave, y.hero).is_empty() && y.held(y.pit()).is_empty());
        assert!(y.ids(PlaceKind::Bag, y.hero).is_empty() && y.held(Owner::bag(y.hero)).is_empty(), "nothing comes back");
        assert_eq!(y.store.graves_ended(StackKind::COIN).unwrap(), vec![(y.hero, 75)], "the ledger says what it destroyed");
        assert_eq!(news(&pushed(&y.rx), GRAVE_LOST), Some(WResp::Grave { hero: y.hero, why: GRAVE_LOST, field: 0, x: 900, y: 700, left: 0, coin: 30, xp: 12, bag_coin: 75, items: 3, stacks: 2 }));
        assert_eq!(y.gw.world.stats().graves_lost, 1);
        assert!(y.safe() && y.store.verify().unwrap().ok(), "{:?}", y.store.verify().unwrap().problems);

        // She flees with a tick left on her stone and waits in town: nobody has to enter a field for it to end.
        // The world thread has stepped (and swept) before she falls: the sweep that ends her stone is a later one,
        // not the first (a sweep that only ever ran once passed here on a fast box and failed on a slow one).
        let t = yard("lost-in-town");
        let wait = |ok: &dyn Fn() -> bool| {
            let end = Instant::now() + Duration::from_secs(30);
            while !ok() && Instant::now() < end {
                std::thread::sleep(Duration::from_millis(20));
            }
            ok()
        };
        assert!(wait(&|| t.gw.world.graves_swept.load(Ordering::Relaxed) > 0), "the world thread sweeps from its first step");
        t.gw.apply(Flush { left: Some(Leave::Disconnect), ..t.fall(1, stone(1)) });
        let (tx, town) = channel();
        t.gw.world.sessions.lock().unwrap().insert(7, tx);
        t.gw.locs.lock().unwrap().insert(t.hero, Loc::Town { conn: 7 });
        wait(&|| t.store.grave(t.hero).unwrap().is_none());
        assert!(t.store.grave(t.hero).unwrap().is_none(), "the world thread ends a stone that is due");
        assert!(t.ids(PlaceKind::Grave, t.hero).is_empty() && t.held(t.pit()).is_empty() && t.ids(PlaceKind::Bag, t.hero).is_empty());
        assert_eq!(t.store.graves_ended(StackKind::COIN).unwrap(), vec![(t.hero, 75)]);
        // The world thread tells her after the store has it: wait for its word.
        let mut told = pushed(&town);
        let end = Instant::now() + Duration::from_secs(30);
        while news(&told, GRAVE_LOST).is_none() && Instant::now() < end {
            std::thread::sleep(Duration::from_millis(20));
            told.extend(pushed(&town));
        }
        assert!(matches!(news(&told, GRAVE_LOST), Some(WResp::Grave { left: 0, coin: 30, xp: 12, bag_coin: 75, items: 1, stacks: 1, .. })), "{told:?}");
        assert_eq!(t.gw.grave_outing(t.hero), realm_core::Grave::default(), "her next outing carries no stone");
        assert!(t.safe() && t.store.verify().unwrap().ok());
    }

    #[test]
    fn grave_ids_share_no_request_id_with_flushes_deliveries_plunders_or_bounties() {
        let t = 0xABCD_EF01_2345u64;
        for seq in [0u32, 1, 77, u32::MAX] {
            for step in [STEP_END, STEP_BURY, STEP_TAKE] {
                for attempt in 0..8u8 {
                    let g = grave_id(t, seq, step, attempt);
                    assert_eq!(g >> 64, t as u128);
                    assert!(g & (1 << 62) != 0 && g & (1 << 63) == 0 && g & (1 << 61) == 0);
                    for a in 0..8u128 {
                        assert_ne!(g, ((t as u128) << 64) | seq as u128 | (a << 40));
                    }
                    assert_ne!(g, crate::loot::delivery_id(t, seq));
                    for fall in [0u32, 9] {
                        assert_ne!(g, crate::gateway::plunder_id(t, seq, fall, attempt & 7));
                    }
                }
            }
        }
        assert_ne!(grave_id(t, 1, STEP_END, 0), grave_id(t, 1, STEP_BURY, 0));
        assert_ne!(grave_id(t, 1, STEP_BURY, 0), grave_id(t, 2, STEP_BURY, 0));
        assert_ne!(grave_id(t, 1, STEP_BURY, 0), grave_id(t, 1, STEP_BURY, 1));
    }
}
