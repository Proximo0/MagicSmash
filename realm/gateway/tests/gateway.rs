//! The gateway through real sockets: login, characters, towns and chat, field tickets, the bank, mail, spends and
//! the smith, each through the store's own rules. Every connection here is TLS (an in-memory dev certificate the
//! clients trust), as a launch gateway's are.

use realm_gateway::client::GatewayClient;
use realm_gateway::gateway::{Config, Gateway};
use realm_gateway::proto::*;
use realm_server::host::HostOpts;
use realm_server::sim::SimOpts;
use realm_store::*;
use std::sync::Arc;
use std::time::Duration;

struct World {
    gw: Arc<Gateway>,
    store: Arc<SqliteStore>,
    addr: String,
    _l: realm_gateway::conn::Listener,
    db: std::path::PathBuf,
    tls: Arc<realm_gateway::tls::rustls::ClientConfig>,
}

impl World {
    fn connect(&self) -> GatewayClient {
        GatewayClient::connect_with(&self.addr, Some(&self.tls)).unwrap()
    }
}

impl Drop for World {
    fn drop(&mut self) {
        self.gw.shutdown();
        let _ = std::fs::remove_file(&self.db);
    }
}

fn world(name: &str, dev_login: bool) -> World {
    world_with(name, Config { dev_login, secret: 77, ..Config::default() })
}

fn world_with(name: &str, cfg: Config) -> World {
    let db = std::env::temp_dir().join(format!("realm-gw-{}-{name}.db", std::process::id()));
    let _ = std::fs::remove_file(&db);
    let store = Arc::new(SqliteStore::open(&db).unwrap());
    let gw = Gateway::start(store.clone(), cfg);
    let sim = SimOpts { field: 0, seed: 3, monsters: 100, threads: 1, bots: 0, rally_permille: 0, level: 0, vault: None };
    gw.add_host(HostOpts { sim, port: 0, ..HostOpts::default() }).unwrap();
    let (server_tls, tls) = realm_gateway::tls::loopback_pair().unwrap();
    let l = realm_gateway::conn::listen_tls(gw.clone(), "127.0.0.1:0", Some(server_tls)).unwrap();
    World { gw, store, addr: l.addr.to_string(), _l: l, db, tls }
}

fn login(w: &World, name: &str) -> GatewayClient {
    let mut c = w.connect();
    assert!(matches!(c.login(name).unwrap(), Resp::Login { .. }));
    c
}

fn make_hero(c: &mut GatewayClient, name: &str, class: u8) -> i64 {
    match c.call(Req::CreateHero { name: name.into(), race: 1, class, look: 4, self_found: false }).unwrap() {
        Resp::HeroCreated(id) => id,
        r => panic!("{r:?}"),
    }
}

fn code_of(r: Resp) -> u16 {
    match r {
        Resp::Err { code, .. } => code,
        r => panic!("expected an error, got {r:?}"),
    }
}

fn sys(_w: &World, n: u128) -> Meta {
    Meta::system(0xE57 << 100 | n, 1)
}

fn spec(slot: u8) -> ItemSpec {
    ItemSpec { base: 1, gear_slot: slot, item_level: 3, rarity: 1, lines: vec![(0, 2)], sockets: 1, plus: 0, bound: false }
}

#[test]
fn login_characters_and_the_rules_of_a_name() {
    let off = world("off", false);
    let mut c = off.connect();
    assert_eq!(code_of(c.login("x").unwrap()), code::DISABLED, "dev login is behind its flag");
    assert_eq!(code_of(c.call(Req::LoginSteam { ticket: vec![1] }).unwrap()), code::DISABLED);
    assert_eq!(code_of(c.call(Req::ListHeroes).unwrap()), code::NOT_LOGGED_IN);

    let w = world("chars", true);
    let mut ann = login(&w, "ann");
    assert_eq!(ann.heroes().unwrap(), vec![]);
    assert_eq!(code_of(ann.call(Req::CreateHero { name: "Nov".into(), race: 0, class: 0, look: 0, self_found: false }).unwrap()), code::BAD_REQUEST, "a hero picks one of the five classes");
    let h = make_hero(&mut ann, "Annabel", 3);
    assert_eq!(code_of(ann.call(Req::CreateHero { name: "annabel".into(), race: 0, class: 1, look: 0, self_found: false }).unwrap()), code::NAME_TAKEN);
    assert_eq!(code_of(ann.call(Req::CreateHero { name: "a b".into(), race: 0, class: 1, look: 0, self_found: false }).unwrap()), code::BAD_NAME);
    let list = ann.heroes().unwrap();
    assert_eq!((list.len(), list[0].id, list[0].class, list[0].race, list[0].class_level, list[0].job), (1, h, 3, 1, 1, realm_core::tables::NONE));
    // Another account cannot touch her.
    let mut bo = login(&w, "bobby");
    assert_eq!(code_of(bo.call(Req::DeleteHero { hero: h }).unwrap()), code::NOT_YOURS);
    assert_eq!(code_of(bo.call(Req::EnterTown { hero: h }).unwrap()), code::NOT_YOURS);
    // Delete and bring back.
    assert_eq!(ann.call(Req::DeleteHero { hero: h }).unwrap(), Resp::Ok);
    assert!(ann.heroes().unwrap()[0].deleted);
    assert_eq!(ann.call(Req::UndeleteHero { hero: h }).unwrap(), Resp::Ok);
    assert!(!ann.heroes().unwrap()[0].deleted);
    // The same account logs in again to the same heroes.
    let mut again = login(&w, "ann");
    assert_eq!(again.heroes().unwrap().len(), 1);
}

#[test]
fn towns_hold_heroes_once_and_carry_chat_and_snapshots() {
    let w = world("town", true);
    let (mut ann, mut bo) = (login(&w, "ann"), login(&w, "bobby"));
    let (ha, hb) = (make_hero(&mut ann, "Annie", 1), make_hero(&mut bo, "Bobby", 2));
    let Resp::Town { room, me: ma, members, .. } = ann.call(Req::EnterTown { hero: ha }).unwrap() else { panic!() };
    assert_eq!((room, members.len()), (1, 1));
    // A hero is in one place.
    let mut ann2 = login(&w, "ann");
    assert_eq!(code_of(ann2.call(Req::EnterTown { hero: ha }).unwrap()), code::BUSY);
    let Resp::Town { room: rb, me: mb, members, .. } = bo.call(Req::EnterTown { hero: hb }).unwrap() else { panic!() };
    assert_eq!((rb, members.len()), (1, 2));
    // Ann is told of Bo's arrival, and Bo's chat reaches her.
    assert!(ann.wait_push(Duration::from_secs(2), |r| matches!(r, Resp::Arrive(m) if m.name == "Bobby" && m.id == mb).then_some(())).unwrap().is_some());
    assert_eq!(bo.call(Req::Chat { text: "hello Ann".into() }).unwrap(), Resp::Ok);
    let got = ann.wait_push(Duration::from_secs(2), |r| if let Resp::Chat { from, name, text } = r { Some((*from, name.clone(), text.clone())) } else { None }).unwrap();
    assert_eq!(got, Some((mb, "Bobby".to_string(), "hello Ann".to_string())));
    // Snapshots: Ann walks and the snapshot moves her.
    assert_eq!(ann.call(Req::TownInput { dir: 1 }).unwrap(), Resp::Ok);
    let pos = |c: &mut GatewayClient, who: u16| -> (u16, u16) {
        c.wait_push(Duration::from_secs(2), |r| if let Resp::Snapshot(s) = r { s.at.iter().find(|a| a.0 == who).map(|a| (a.1, a.2)) } else { None }).unwrap().expect("a snapshot")
    };
    let first = pos(&mut bo, ma);
    // Snapshots queue on the socket, so read on until she has walked.
    let mut later = first;
    for _ in 0..60 {
        later = pos(&mut bo, ma);
        if later.0 > first.0 + 30 {
            break;
        }
    }
    assert!(later.0 > first.0 + 30, "{first:?} -> {later:?}");
    // Leaving frees her: another connection of hers may go in, and Bo is told.
    assert_eq!(ann.call(Req::LeaveTown).unwrap(), Resp::Ok);
    assert!(bo.wait_push(Duration::from_secs(2), |r| matches!(r, Resp::Depart(i) if *i == ma).then_some(())).unwrap().is_some());
    assert!(matches!(ann2.call(Req::EnterTown { hero: ha }).unwrap(), Resp::Town { .. }));
    // A connection that closes frees its hero too.
    drop(ann2);
    std::thread::sleep(Duration::from_millis(300));
    assert!(matches!(ann.call(Req::EnterTown { hero: ha }).unwrap(), Resp::Town { .. }));
}

#[test]
fn a_field_ticket_hands_the_hero_to_a_host_and_she_is_in_one_place() {
    let w = world("ticket", true);
    let mut ann = login(&w, "ann");
    let h = make_hero(&mut ann, "Annie", 1);
    assert_eq!(code_of(ann.call(Req::FieldTicket { hero: h, field: 6 }).unwrap()), code::BAD_REQUEST);
    assert_eq!(code_of(ann.call(Req::FieldTicket { hero: h, field: 3 }).unwrap()), code::NO_FIELD, "only field 0 is open here");
    assert!(matches!(ann.call(Req::EnterTown { hero: h }).unwrap(), Resp::Town { .. }));
    let Resp::Ticket { port, ticket, field, copy, .. } = ann.call(Req::FieldTicket { hero: h, field: 0 }).unwrap() else { panic!() };
    assert_eq!((field, copy), (0, 0));
    assert!(port > 0 && ticket != 0);
    assert!(w.gw.is_placed(h));
    assert_eq!(code_of(ann.call(Req::FieldTicket { hero: h, field: 0 }).unwrap()), code::BUSY);
    assert_eq!(code_of(ann.call(Req::EnterTown { hero: h }).unwrap()), code::BUSY, "she left the town for the field");
}

#[test]
fn a_hero_left_in_the_field_by_a_dropped_connection_is_released_in_bounded_time() {
    // The soak's "she is already somewhere": a session ends with her ticket unused (a timeout), and the next login's
    // town entry is told 11 until the host hands the ticket back; then it succeeds.
    let mut wc = realm_gateway::world::WorldConfig::default();
    wc.ticket_ttl = Duration::from_millis(500);
    let w = world_with("dropped", Config { dev_login: true, secret: 77, world: wc, ..Config::default() });
    let mut a = login(&w, "ann");
    let h = make_hero(&mut a, "Annie", 1);
    assert!(matches!(a.call(Req::EnterTown { hero: h }).unwrap(), Resp::Town { .. }));
    assert!(matches!(a.call(Req::FieldTicket { hero: h, field: 0 }).unwrap(), Resp::Ticket { .. }));
    drop(a);
    let mut b = login(&w, "ann");
    let from = std::time::Instant::now();
    let mut waited = 0;
    loop {
        match b.call(Req::EnterTown { hero: h }).unwrap() {
            Resp::Town { .. } => break,
            Resp::Err { code: code::BUSY, .. } if from.elapsed() < Duration::from_secs(20) => {
                waited += 1;
                std::thread::sleep(Duration::from_millis(100));
            }
            r => panic!("never released: {r:?}"),
        }
    }
    eprintln!("released after {waited} busy answers");
}

#[test]
fn the_bank_and_mail_go_through_the_stores_rules() {
    let w = world("bank", true);
    let (mut ann, mut bo) = (login(&w, "ann"), login(&w, "bobby"));
    let (ha, hb) = (make_hero(&mut ann, "Annie", 1), make_hero(&mut bo, "Bobby", 2));
    let ha2 = make_hero(&mut ann, "AnnTwo", 4);
    let item = w.store.mint(sys(&w, 1), Dest::bag(ha), spec(0), "grant").unwrap().0;
    let other = w.store.mint(sys(&w, 2), Dest::bag(hb), spec(1), "grant").unwrap().0;
    w.store.stack_credit(sys(&w, 3), Owner::bag(ha), StackKind::COIN, 500, true, "grant").unwrap();
    w.store.stack_credit(sys(&w, 4), Owner::bag(ha), StackKind::potion(0), 3, true, "grant").unwrap();

    // Bank: an item and some coin in, and the rules of whose it is.
    assert_eq!(ann.call(Req::BankDeposit { hero: ha, what: Thing::Item(item), tab: 0 }).unwrap(), Resp::Ok);
    assert_eq!(ann.call(Req::BankDeposit { hero: ha, what: Thing::Stack(1, 200), tab: 0 }).unwrap(), Resp::Ok);
    let inv = ann.inventory(ha).unwrap();
    assert_eq!((inv.stack(1, 1), inv.stack(3, 1)), (300, 200));
    assert!(inv.items.iter().any(|i| i.id == item && i.kind == PlaceKind::Bank as u8));
    assert_eq!(code_of(ann.call(Req::BankDeposit { hero: ha, what: Thing::Stack(1, 9999), tab: 0 }).unwrap()), code::INSUFFICIENT);
    assert_eq!(code_of(ann.call(Req::BankDeposit { hero: ha, what: Thing::Item(other), tab: 0 }).unwrap()), code::NOT_YOURS, "Bo's item");
    assert_eq!(code_of(bo.call(Req::BankWithdraw { hero: hb, what: Thing::Item(item), tab: 0 }).unwrap()), code::NOT_YOURS, "Ann's bank");
    assert_eq!(ann.call(Req::BankWithdraw { hero: ha, what: Thing::Item(item), tab: 0 }).unwrap(), Resp::Ok);
    assert_eq!(ann.call(Req::BankWithdraw { hero: ha, what: Thing::Stack(1, 50), tab: 0 }).unwrap(), Resp::Ok);
    assert_eq!(ann.inventory(ha).unwrap().stack(1, 1), 350);

    // Mail to another player's hero is the server's move, after the gateway checked the item is in her bag: the
    // store itself refuses the player doing it.
    let direct = w.store.move_item(Meta::new(0xAB1, w.store.heroes(1, false).unwrap()[0].account, 1), item, Dest::any(PlaceKind::Mail, hb));
    assert!(matches!(direct, Err(Error::NotYours(_)) | Err(Error::Refused)), "{direct:?}");
    assert_eq!(ann.call(Req::MailSend { hero: ha, to_name: "bobby".into(), what: Thing::Item(item) }).unwrap(), Resp::Ok);
    assert_eq!(ann.call(Req::MailSend { hero: ha, to_name: "Bobby".into(), what: Thing::Stack(100, 2) }).unwrap(), Resp::Ok);
    assert_eq!(code_of(ann.call(Req::MailSend { hero: ha, to_name: "Bobby".into(), what: Thing::Item(other) }).unwrap()), code::NOT_YOURS, "not hers to send");
    assert_eq!(code_of(ann.call(Req::MailSend { hero: ha, to_name: "Nobody".into(), what: Thing::Item(item) }).unwrap()), code::MISSING);
    assert_eq!(code_of(ann.call(Req::MailSend { hero: ha, to_name: "Annie".into(), what: Thing::Item(item) }).unwrap()), code::BAD_REQUEST, "to herself");
    assert_eq!(code_of(ann.call(Req::MailSend { hero: ha, to_name: "Bobby".into(), what: Thing::Stack(100, 99) }).unwrap()), code::INSUFFICIENT);
    let mail = bo.inventory(hb).unwrap();
    assert!(mail.items.iter().any(|i| i.id == item && i.kind == PlaceKind::Mail as u8));
    assert_eq!(mail.stack(4, 100), 2);
    assert_eq!(code_of(ann.call(Req::MailTake { hero: ha, what: Thing::Item(item) }).unwrap()), code::NOT_YOURS, "it is in Bo's mail");
    assert_eq!(bo.call(Req::MailTake { hero: hb, what: Thing::Item(item) }).unwrap(), Resp::Ok);
    assert_eq!(bo.call(Req::MailTake { hero: hb, what: Thing::Stack(100, 2) }).unwrap(), Resp::Ok);
    let bag = bo.inventory(hb).unwrap();
    assert!(bag.items.iter().any(|i| i.id == item && i.kind == PlaceKind::Bag as u8));
    assert_eq!(bag.stack(1, 100), 2);
    // Her own other hero is the player's own move.
    let mine = w.store.mint(sys(&w, 5), Dest::bag(ha), spec(2), "grant").unwrap().0;
    assert_eq!(ann.call(Req::MailSend { hero: ha, to_name: "AnnTwo".into(), what: Thing::Item(mine) }).unwrap(), Resp::Ok);
    assert!(ann.inventory(ha2).unwrap().items.iter().any(|i| i.id == mine && i.kind == PlaceKind::Mail as u8));
    // A TRADE_LOCKED account cannot send value to another.
    let acct = w.store.heroes(1, false).unwrap()[0].account;
    w.store.apply_flags(sys(&w, 6), vec![FlagChange { account: acct, flags: flags::TRADE_LOCKED, drops_percent: 100, banned_until: None }], "test").unwrap();
    let lock = w.store.mint(sys(&w, 7), Dest::bag(ha), spec(3), "grant").unwrap().0;
    assert_eq!(code_of(ann.call(Req::MailSend { hero: ha, to_name: "Bobby".into(), what: Thing::Item(lock) }).unwrap()), code::REFUSED);
}

#[test]
fn spends_and_the_smith_are_the_players_own() {
    let w = world("spend", true);
    let mut ann = login(&w, "ann");
    let h = make_hero(&mut ann, "Annie", 1);
    // Two levels earned on a field: the store pays one point each.
    let d = OutingDelta { xp: 1100, levels: 2, ..OutingDelta::default() };
    w.store.apply_outing(sys(&w, 1), h, d).unwrap();
    assert_eq!(ann.heroes().unwrap()[0].unspent, 2);
    assert_eq!(code_of(ann.call(Req::SpendPoint { hero: h, stat: 0, n: 3 }).unwrap()), code::BAD_REQUEST);
    assert_eq!(code_of(ann.call(Req::SpendPoint { hero: h, stat: 6, n: 1 }).unwrap()), code::BAD_REQUEST);
    assert_eq!(ann.call(Req::SpendPoint { hero: h, stat: 0, n: 2 }).unwrap(), Resp::Ok);
    let info = &ann.heroes().unwrap()[0];
    assert_eq!((info.stats[0], info.unspent, info.class_level), (2, 0, 3));
    assert_eq!(code_of(ann.call(Req::ChooseJob { hero: h, job: 0 }).unwrap()), code::BAD_REQUEST, "a job comes at class level 40");
    // The belt: potions only.
    w.store.stack_credit(sys(&w, 2), Owner::bag(h), StackKind::potion(0), 3, true, "grant").unwrap();
    assert_eq!(ann.call(Req::SetBelt { hero: h, kinds: [100, 0, 0] }).unwrap(), Resp::Ok);
    assert_eq!(code_of(ann.call(Req::SetBelt { hero: h, kinds: [1, 0, 0] }).unwrap()), code::INVALID);
    // Worn gear and the sheet the field will get.
    let sword = w.store.mint(sys(&w, 3), Dest::bag(h), ItemSpec { item_level: 2, ..spec(0) }, "grant").unwrap().0;
    assert_eq!(ann.call(Req::Equip { hero: h, item: sword }).unwrap(), Resp::Ok);
    let hero = w.store.hero(h).unwrap().unwrap();
    let sheet = realm_gateway::sheet::sheet_of(&*w.store, &hero).unwrap();
    // Its 2 POWER and a CLEAVER's own half line of POWER (half a point at level 2): 3.
    assert_eq!((sheet.class, sheet.race, sheet.class_level, sheet.points[0], sheet.gear[0], sheet.gear_level), (1, 1, 3, 2, 3, 2));
    assert_eq!(realm_core::wears::weapon(sheet.wears), Some(realm_core::tables::CLEAVER), "her figure shows the cleaver she wears");
    assert_eq!(sheet.belt[0], (0, 3));
    assert_eq!(ann.call(Req::Unequip { hero: h, item: sword }).unwrap(), Resp::Ok);
    // The smith: a salvage gives embers and removes the item.
    let junk = w.store.mint(sys(&w, 4), Dest::bag(h), spec(4), "grant").unwrap().0;
    let Resp::Smith { amount, success, .. } = ann.call(Req::Salvage { hero: h, item: junk }).unwrap() else { panic!() };
    assert!(success && amount > 0);
    assert!(w.store.item(junk).unwrap().is_none());
    assert_eq!(w.store.verify().unwrap().problems, Vec::<String>::new());
}

/// The smith's +, a socketed monster card and socketed gems count in the field: the sheet a field host fights with
/// is the loot rules' own sum of what she wears (`realm_loot::gear::gear_stats` and `gear_bonus`), the same hero
/// without them is weaker, and her inventory carries the same sums for the stat sheet.
#[test]
fn the_field_sheet_counts_the_smiths_plus_and_socketed_cards() {
    let w = world("sheet-plus", true);
    let mut ann = login(&w, "ann");
    let h = make_hero(&mut ann, "Annie", 1);
    let plain = |slot: u8| ItemSpec { base: 1, gear_slot: slot, item_level: 1, rarity: 2, lines: vec![(0, 40), (3, 20)], sockets: 2, plus: 0, bound: false };
    let card = StackKind::card(0);
    let topaz = StackKind::gem(1, 3);
    w.store.stack_credit(sys(&w, 1), Owner::bag(h), card, 1, true, "grant").unwrap();
    w.store.stack_credit(sys(&w, 2), Owner::bag(h), topaz, 3, true, "grant").unwrap();
    let smithed = w.store.mint(sys(&w, 3), Dest::bag(h), ItemSpec { plus: 5, ..plain(0) }, "grant").unwrap().0;
    assert_eq!(ann.call(Req::Equip { hero: h, item: smithed }).unwrap(), Resp::Ok);
    w.store.socket(sys(&w, 4), h, smithed, 0, card).unwrap();
    w.store.socket(sys(&w, 5), h, smithed, 1, topaz).unwrap();
    let hero = w.store.hero(h).unwrap().unwrap();
    let sheet = realm_gateway::sheet::sheet_of(&*w.store, &hero).unwrap();
    let worn: Vec<_> = w.store.items_at(PlaceKind::Worn, h).unwrap().into_iter().map(|i| (i.spec, i.socketed)).collect();
    assert_eq!(sheet.gear, realm_loot::gear::gear_stats(&worn), "the field's gear is the loot rules' sum");
    let rule = realm_loot::cards::card_rule(0).unwrap();
    // 40 x 1.15 = 46 POWER and a CLEAVER's own half line (half a point at level 1), 20 x 1.15 = 23 VITALITY, a plain
    // TOPAZ in a weapon is 7 HASTE, and the card's points.
    let mut want = [0u16; 6];
    want[0] = 47;
    want[3] = 23;
    want[1] += 7;
    want[rule.stat as usize] += rule.points;
    assert_eq!(sheet.gear, want);
    assert_eq!(sheet.bonus, [0; realm_core::tables::NBONUS], "a TOPAZ in a weapon is an attribute, no bonus");
    // The same TOPAZ in a helm and in a charm is no attribute: her skills are ready sooner, and she gathers faster.
    for (n, slot) in [(0u128, 1u8), (1, 5)] {
        let piece = w.store.mint(sys(&w, 10 + n), Dest::bag(h), ItemSpec { lines: vec![(4, 1)], ..plain(slot) }, "grant").unwrap().0;
        w.store.socket(sys(&w, 20 + n), h, piece, 0, topaz).unwrap();
        assert_eq!(ann.call(Req::Equip { hero: h, item: piece }).unwrap(), Resp::Ok);
    }
    let gemmed = realm_gateway::sheet::sheet_of(&*w.store, &w.store.hero(h).unwrap().unwrap()).unwrap();
    want[4] += 2;
    assert_eq!(gemmed.gear, want, "nothing but the two pieces' own lines");
    use realm_core::tables::{gem_effect, GemStat, B_COOLDOWN, B_GATHER_SPEED};
    let mut bonus = [0u16; realm_core::tables::NBONUS];
    bonus[B_COOLDOWN] = 3;
    bonus[B_GATHER_SPEED] = 10;
    assert_eq!(gemmed.bonus, bonus);
    assert_eq!((gem_effect(1, 3, 1), gem_effect(1, 3, 5)), (Some((GemStat::Bonus(B_COOLDOWN), 3)), Some((GemStat::Bonus(B_GATHER_SPEED), 10))));
    // Her inventory carries the same two sums, for the stat sheet.
    let inv = ann.inventory(h).unwrap();
    assert_eq!((inv.gear, inv.bonus.clone()), (gemmed.gear, gemmed.bonus.to_vec()));
    for piece in w.store.items_at(PlaceKind::Worn, h).unwrap() {
        if piece.id != smithed {
            assert_eq!(ann.call(Req::Unequip { hero: h, item: piece.id }).unwrap(), Resp::Ok);
        }
    }
    // The same hero in the same item with no plus and empty sockets.
    assert_eq!(ann.call(Req::Unequip { hero: h, item: smithed }).unwrap(), Resp::Ok);
    let bare = w.store.mint(sys(&w, 6), Dest::bag(h), plain(0), "grant").unwrap().0;
    assert_eq!(ann.call(Req::Equip { hero: h, item: bare }).unwrap(), Resp::Ok);
    let bare_sheet = realm_gateway::sheet::sheet_of(&*w.store, &w.store.hero(h).unwrap().unwrap()).unwrap();
    // 40 POWER and the CLEAVER's own half line (rounded up to a point), 20 VITALITY.
    assert_eq!(bare_sheet.gear, [41, 0, 0, 20, 0, 0]);
    assert_ne!(bare_sheet.gear, sheet.gear);
}

/// What the shell (job C2) added to the gateway: the item list carries `+` and what the sockets hold, a merchant's
/// buy and sell, and the dev kit a new hero gets under `--dev-grant`.
#[test]
fn the_shells_calls_merchants_and_the_dev_kit() {
    let w = world_with("shell", Config { dev_login: true, dev_grant: true, secret: 77, ..Config::default() });
    let mut ann = login(&w, "ann");
    let h = make_hero(&mut ann, "Annie", 1);
    // The kit: coin, embers, four CHIPPED RUBIES, two draughts and three items of level 1.
    let inv = ann.inventory(h).unwrap();
    assert_eq!((inv.stack(1, 1), inv.stack(1, 1000), inv.stack(1, 2001), inv.stack(1, 100)), (6500, 30, 4, 2));
    assert_eq!(inv.items.len(), 3);
    assert!(inv.items.iter().all(|i| i.level == 1 && (i.kind == PlaceKind::Bag as u8 || i.kind == PlaceKind::Worn as u8) && i.plus == 0));
    // She starts in it (the MCP playtest, 15 Dec 2026): each piece in its own slot, one whose slot is taken in the bag.
    let worn: Vec<&ItemInfo> = inv.items.iter().filter(|i| i.kind == PlaceKind::Worn as u8).collect();
    assert!(!worn.is_empty() && inv.gear != [0; 6], "she wears the kit: {:?}", inv.items);
    let mut slots: Vec<u32> = worn.iter().map(|i| i.slot).collect();
    slots.sort_unstable();
    slots.dedup();
    assert_eq!(slots.len(), worn.len(), "one piece a slot");
    assert_eq!(inv.bonus.len(), realm_core::tables::NBONUS);
    // Taken off, the kit is in her bag for the merchants below.
    for i in &worn {
        assert_eq!(ann.call(Req::Unequip { hero: h, item: i.id }).unwrap(), Resp::Ok);
    }
    let inv = ann.inventory(h).unwrap();
    assert!(inv.items.iter().all(|i| i.kind == PlaceKind::Bag as u8) && inv.gear == [0; 6], "she wears nothing now");
    // No kit without the flag.
    let plain = world("shell-plain", true);
    let mut bo = login(&plain, "bo");
    let hb = make_hero(&mut bo, "Bobby", 2);
    assert!(bo.inventory(hb).unwrap().items.is_empty());

    // A socketed gem and a plus show in the list. A gem of a quality fits only gear of its item level: a plain
    // RUBY (level 10) is refused in the kit's level 1 rare, and nothing is paid.
    let rare = inv.items.iter().find(|i| i.rarity == 2).unwrap();
    assert_eq!(rare.sockets, 1, "a RARE of level 1 has its one socket");
    let rare = rare.id;
    w.store.stack_credit(sys(&w, 50), Owner::bag(h), StackKind::gem(0, 3), 1, true, "grant").unwrap();
    assert_eq!(code_of(ann.call(Req::Socket { hero: h, item: rare, socket: 0, kind: 2003 }).unwrap()), code::INVALID);
    assert_eq!(ann.inventory(h).unwrap().stack(1, 1), 6500);
    // Three CHIPPED RUBIES combine into a FLAWED one for the jeweller's coin; the fourth goes into the socket.
    assert_eq!(ann.call(Req::Combine { hero: h, gem: 0, quality: 1 }).unwrap(), Resp::Smith { item: 0, plus: 0, success: true, amount: 2002 });
    let inv = ann.inventory(h).unwrap();
    assert_eq!((inv.stack(1, 1), inv.stack(1, 2001), inv.stack(1, 2002)), (6400, 1, 1));
    assert_eq!(code_of(ann.call(Req::Combine { hero: h, gem: 0, quality: 5 }).unwrap()), code::INVALID, "PERFECT is the top");
    assert_eq!(code_of(ann.call(Req::Combine { hero: h, gem: 0, quality: 1 }).unwrap()), code::INSUFFICIENT, "one is not three");
    assert_eq!(ann.call(Req::Socket { hero: h, item: rare, socket: 0, kind: 2001 }).unwrap().clone(), Resp::Smith { item: rare, plus: 0, success: true, amount: 10 });
    let Resp::Smith { item: up, plus, .. } = ann.call(Req::Upgrade { hero: h, item: rare }).unwrap() else { panic!() };
    assert_eq!(plus, 1);
    let it = ann.inventory(h).unwrap().items.into_iter().find(|i| i.id == up).unwrap();
    assert_eq!((it.plus, it.socketed.clone()), (1, vec![2001]));

    // Buy: a draught is 20 coin; the price list is the merchant's; coin and bag judge the rest.
    let coin0 = ann.inventory(h).unwrap().stack(1, 1);
    let Resp::Smith { amount, .. } = ann.call(Req::Buy { hero: h, kind: 100, n: 3 }).unwrap() else { panic!() };
    assert_eq!(amount, 60);
    let inv = ann.inventory(h).unwrap();
    assert_eq!((inv.stack(1, 1), inv.stack(1, 100)), (coin0 - 60, 5));
    assert_eq!(code_of(ann.call(Req::Buy { hero: h, kind: 1, n: 1 }).unwrap()), code::BAD_REQUEST, "coin is not for sale");
    assert_eq!(code_of(ann.call(Req::Buy { hero: h, kind: 100, n: 0 }).unwrap()), code::BAD_REQUEST);
    assert_eq!(code_of(ann.call(Req::Buy { hero: h, kind: 105, n: 99 }).unwrap()), code::INSUFFICIENT, "400 coin each");
    assert_eq!(ann.inventory(h).unwrap().stack(1, 1), coin0 - 60, "a refused purchase takes nothing");
    // Sell: a common item level 1 pays 2 coin; an item that is not in her bag is refused.
    let common = inv.items.iter().find(|i| i.rarity == 0).unwrap().id;
    let before = ann.inventory(h).unwrap().stack(1, 1);
    assert_eq!(ann.call(Req::Sell { hero: h, item: common }).unwrap(), Resp::Smith { item: 0, plus: 0, success: true, amount: 2 });
    assert_eq!(ann.inventory(h).unwrap().stack(1, 1), before + 2);
    assert_eq!(code_of(ann.call(Req::Sell { hero: h, item: common }).unwrap()), code::MISSING, "it is gone");
    assert_eq!(w.store.verify().unwrap().problems, Vec::<String>::new());
}


/// The debug menu (job D1): every cheat is the server's to allow. A server without `--dev-login` and
/// `--dev-grant` refuses each kind, whatever the client sends; a test server gives levels (with their points),
/// coin, gear and the kit, each only to the account's own hero.
#[test]
fn a_release_server_refuses_every_cheat_and_a_test_server_serves_them() {
    use realm_gateway::debug::wire::*;
    let cheat = |hero: i64, kind: u8, arg: u32| Req::Debug(DReq::Cheat { hero, kind, arg });
    let kinds = [LEVELS, COIN, GEAR, KIT, GEMS, PRISMATIC, LIFE_KIT, LIFE_LEVELS, WALK_FAST, MAX_HERO, HEAL, GOD, SPAWN, TELEPORT, TIDE, BOTS, 200];
    // Dev login alone (a closed test with no grant) is not a test server for cheats, nor is the dev grant alone.
    for (name, dev_login, dev_grant) in [("cheat-login", true, false), ("cheat-grant", false, true), ("cheat-none", false, false)] {
        let w = world_with(name, Config { dev_login, dev_grant, secret: 77, ..Config::default() });
        if !dev_login {
            // No way in without dev login on these: the refusal must hold before login too.
            let mut c = w.connect();
            for k in kinds {
                assert_eq!(code_of(c.call(cheat(1, k, 5)).unwrap()), code::NOT_LOGGED_IN);
            }
            continue;
        }
        let mut ann = login(&w, "ann");
        let h = make_hero(&mut ann, "Annie", 1);
        let before = (w.store.hero(h).unwrap().unwrap().progress, ann.inventory(h).unwrap());
        for k in kinds {
            assert_eq!(code_of(ann.call(cheat(h, k, 5)).unwrap()), code::REFUSED, "{name} kind {k}");
        }
        assert_eq!((w.store.hero(h).unwrap().unwrap().progress, ann.inventory(h).unwrap()), before, "{name}: nothing changed");
    }

    let w = world_with("cheat-test", Config { dev_login: true, dev_grant: true, secret: 77, ..Config::default() });
    let mut ann = login(&w, "ann");
    let h = make_hero(&mut ann, "Annie", 1);
    let done = |r: Resp| match r {
        Resp::Debug(DResp::Done { text, .. }) => text,
        r => panic!("{r:?}"),
    };
    // Levels: 9 more is level 10 with nine points to spend; the cap is 60.
    done(ann.call(cheat(h, LEVELS, 9)).unwrap());
    let p = w.store.hero(h).unwrap().unwrap().progress;
    assert_eq!((p.class_level, p.unspent), (10, 9));
    assert_eq!(ann.call(Req::SpendPoint { hero: h, stat: 0, n: 9 }).unwrap(), Resp::Ok, "the points are real");
    done(ann.call(cheat(h, LEVELS, 500)).unwrap());
    assert_eq!(w.store.hero(h).unwrap().unwrap().progress.class_level, 60);
    // Coin and gear.
    let coin0 = ann.inventory(h).unwrap().stack(1, 1);
    done(ann.call(cheat(h, COIN, 12_345)).unwrap());
    assert_eq!(ann.inventory(h).unwrap().stack(1, 1), coin0 + 12_345);
    let items0 = ann.inventory(h).unwrap().items.len();
    done(ann.call(cheat(h, GEAR, 3 << 8 | 4)).unwrap());
    let inv = ann.inventory(h).unwrap();
    assert_eq!(inv.items.len(), items0 + 4);
    assert_eq!(inv.items.iter().filter(|i| i.rarity == 3 && i.level == 60).count(), 4);
    // Gems: two of each of the seven kinds, plain ones (quality 3).
    done(ann.call(cheat(h, GEMS, 3 << 8 | 2)).unwrap());
    let inv = ann.inventory(h).unwrap();
    for gem in 0..7u32 {
        assert_eq!(inv.stack(1, 2000 + gem * 10 + 3), 2, "gem {gem}");
    }
    // A PRISMATIC item, as if it had dropped: every attribute, every socket its piece can have at her level, the
    // feat kept for good, and the whole realm told who found what (bo, in town, hears it too).
    let mut bo = login(&w, "bo");
    let hb = make_hero(&mut bo, "Bobby", 2);
    assert!(w.store.feats(h).unwrap().is_empty());
    assert!(done(ann.call(cheat(h, PRISMATIC, 0)).unwrap()).contains("PRISMATIC"));
    let inv = ann.inventory(h).unwrap();
    let p = inv.items.iter().find(|i| i.rarity == 5).expect("a PRISMATIC item in her bag");
    assert_eq!(p.lines, (0..6).map(|a| (a, realm_loot::gear::line_value(60, 5))).collect::<Vec<_>>());
    assert_eq!((p.level, p.sockets), (60, realm_loot::gear::socket_cap(p.gear_slot, 60)));
    assert_eq!(w.store.feats(h).unwrap(), vec![realm_store::feats::PRISMATIC]);
    let told = bo
        .wait_push(Duration::from_secs(5), |r| match r {
            Resp::WorldPush(realm_gateway::world::wire::WResp::Feat { kind, field, heroes, name }) if *kind == realm_gateway::world::wire::FEAT_PRISMATIC => Some((*field, *heroes as u32, name.clone())),
            _ => None,
        })
        .unwrap();
    assert_eq!(told, Some((5, p.base, "Annie".to_string())));
    // Asked for a gear slot (1 the weapon to 6 the charm), the cheat gives that piece: a weapon of level 60 has
    // four sockets, a charm two.
    for (arg, slot, sockets) in [(1u32, 0u8, 4u8), (6, 5, 2)] {
        ann.call(cheat(h, PRISMATIC, arg)).unwrap();
        let inv = ann.inventory(h).unwrap();
        let got = inv.items.iter().filter(|i| i.rarity == 5).max_by_key(|i| i.id).unwrap();
        assert_eq!((got.gear_slot, got.sockets), (slot, sockets), "arg {arg}");
    }
    // Kind 3 gave every page of the deck until the deck left: it is no cheat now.
    assert_eq!(code_of(ann.call(cheat(h, 3, 0)).unwrap()), code::BAD_REQUEST);
    // The life kit: what the jetty, the hearth, the furnace and the stone work on; and levels in their four skills.
    done(ann.call(cheat(h, LIFE_KIT, 0)).unwrap());
    let inv = ann.inventory(h).unwrap();
    for (m, n) in realm_gateway::debug::LIFE_KIT_GOODS {
        assert!(inv.stack(1, 1000 + m) >= n, "material {m}");
    }
    assert!(done(ann.call(cheat(h, LIFE_LEVELS, 10)).unwrap()).contains("10 levels"));
    let p = w.store.hero(h).unwrap().unwrap().progress;
    assert_eq!(p.life.map(realm_core::tables::gather_level), [11; 4]);
    done(ann.call(cheat(h, LIFE_LEVELS, 500)).unwrap());
    let p = w.store.hero(h).unwrap().unwrap().progress;
    assert_eq!(p.life.map(realm_core::tables::gather_level), [99; 4], "the top is 99");
    // Field cheats are refused until they are built; a kind nobody knows is a bad request.
    assert_eq!(code_of(ann.call(cheat(h, HEAL, 0)).unwrap()), code::REFUSED);
    assert_eq!(code_of(ann.call(cheat(h, 200, 0)).unwrap()), code::BAD_REQUEST);
    // Not her hero.
    assert_eq!(code_of(ann.call(cheat(hb, COIN, 5)).unwrap()), code::NOT_YOURS);
    assert_eq!(code_of(ann.call(cheat(hb, PRISMATIC, 0)).unwrap()), code::NOT_YOURS);
    assert_eq!(w.store.verify().unwrap().problems, Vec::<String>::new());
}

/// The debug menu's WALK FAST and MAX HERO (Curtis, December): on a test server WALK FAST puts four times her walk
/// on the sheet she takes into a field (a multiplier of its own: a release server never gives it, and off takes it
/// back), and MAX HERO makes her a level 60 of her class's job in six PRISMATIC pieces of level 60 at the last plus
/// with a PERFECT gem in every socket, her points all spent; what she wore is in her bag.
#[test]
fn walk_fast_and_max_hero_on_a_test_server() {
    use realm_core::tables::{CLASSES, KNIGHT, WALK_FAST_PCT, WALK_PCT_NORMAL};
    use realm_gateway::debug::wire::*;
    let w = world_with("maxhero", Config { dev_login: true, dev_grant: true, secret: 77, ..Config::default() });
    let mut ann = login(&w, "ann");
    let h = make_hero(&mut ann, "Annie", KNIGHT);
    let cheat = |c: &mut GatewayClient, kind: u8, arg: u32| match c.call(Req::Debug(DReq::Cheat { hero: h, kind, arg })).unwrap() {
        Resp::Debug(DResp::Done { text, .. }) => text,
        r => panic!("{r:?}"),
    };
    assert_eq!(w.gw.field_sheet(&w.store.hero(h).unwrap().unwrap()).unwrap().walk_pct, WALK_PCT_NORMAL);
    assert!(cheat(&mut ann, WALK_FAST, 1).contains("four times"));
    assert_eq!(w.gw.field_sheet(&w.store.hero(h).unwrap().unwrap()).unwrap().walk_pct, WALK_FAST_PCT);
    cheat(&mut ann, WALK_FAST, 0);
    assert_eq!(w.gw.field_sheet(&w.store.hero(h).unwrap().unwrap()).unwrap().walk_pct, WALK_PCT_NORMAL);
    // Something worn before: it ends in her bag. (The dev kit she starts in is taken off first, so the piece below
    // finds its slot free.)
    for it in ann.inventory(h).unwrap().items.iter().filter(|i| i.kind == PlaceKind::Worn as u8) {
        assert_eq!(ann.call(Req::Unequip { hero: h, item: it.id }).unwrap(), Resp::Ok);
    }
    cheat(&mut ann, GEAR, 4);
    let old = ann.inventory(h).unwrap().items[0].clone();
    assert_eq!(ann.call(Req::Equip { hero: h, item: old.id }).unwrap(), Resp::Ok);
    assert!(cheat(&mut ann, MAX_HERO, 0).contains("PRISMATIC"));
    let hero = w.store.hero(h).unwrap().unwrap();
    let p = &hero.progress;
    assert_eq!((p.class_level, p.unspent, p.stats.iter().sum::<u16>()), (60, 0, 59), "every point spent");
    assert_eq!(p.job, CLASSES[KNIGHT as usize].jobs[0], "the top of her class");
    assert!(w.store.feats(h).unwrap().contains(&realm_store::feats::CLASS_TRIAL));
    let worn = w.store.items_at(realm_store::PlaceKind::Worn, h).unwrap();
    assert_eq!(worn.len(), 6);
    for it in &worn {
        assert_eq!((it.spec.rarity, it.spec.item_level, it.spec.plus), (realm_loot::tables::PRISMATIC, 60, realm_loot::tables::PLUS_MAX));
        assert_eq!(it.spec.sockets, realm_loot::gear::socket_cap(it.spec.gear_slot, 60));
        assert!(it.socketed.iter().all(|s| s.is_some_and(|k| k.gem_parts().is_some_and(|(_, q)| q == 5))), "{:?}", it.socketed);
    }
    assert!(w.store.items_at(realm_store::PlaceKind::Bag, h).unwrap().iter().any(|it| it.id == old.id), "what she wore is in the bag");
    // Again: it stays the most she can be, and nothing breaks.
    cheat(&mut ann, MAX_HERO, 0);
    assert_eq!(w.store.items_at(realm_store::PlaceKind::Worn, h).unwrap().len(), 6);
    assert_eq!(w.store.verify().unwrap().problems, Vec::<String>::new());
}

/// A skill slot's second choice (job K1): free at any time once the slot's skill has come, saved with the hero,
/// carried into the field by her sheet, and refused below the slot's level (a novice, under 10, has none) or for a
/// slot that does not exist.
#[test]
fn a_hero_picks_the_second_choice_for_a_slot_and_takes_it_into_the_field() {
    use realm_core::tables::{CLASSES, KNIGHT, PICK_ALT1, PICK_ALT2};
    use realm_gateway::debug::wire::{DReq, LEVELS};
    let w = world_with("picks", Config { dev_login: true, dev_grant: true, secret: 77, ..Config::default() });
    let mut ann = login(&w, "ann");
    let h = make_hero(&mut ann, "Annie", KNIGHT);
    let pick = |c: &mut GatewayClient, slot: u8, second: bool| c.call(Req::ChooseSkill { hero: h, slot, second }).unwrap();
    // Level 1, a novice still: nothing to choose.
    assert_eq!(code_of(pick(&mut ann, 0, true)), code::BAD_REQUEST);
    ann.call(Req::Debug(DReq::Cheat { hero: h, kind: LEVELS, arg: 9 })).unwrap();
    // Level 10: the first slot's choice, not yet the second's (15).
    assert_eq!(pick(&mut ann, 0, true), Resp::Ok);
    assert_eq!(code_of(pick(&mut ann, 1, true)), code::BAD_REQUEST);
    assert_eq!(code_of(pick(&mut ann, 2, true)), code::BAD_REQUEST);
    ann.call(Req::Debug(DReq::Cheat { hero: h, kind: LEVELS, arg: 5 })).unwrap();
    assert_eq!(pick(&mut ann, 1, true), Resp::Ok);
    let hero = w.store.hero(h).unwrap().unwrap();
    assert_eq!(hero.progress.picks, PICK_ALT1 | PICK_ALT2);
    // The list shows it, and the sheet takes it into the field: SWEEP and RALLY in place of CHARGE and PROVOKE.
    let Resp::Heroes(list) = ann.call(Req::ListHeroes).unwrap() else { panic!() };
    assert_eq!(list.iter().find(|i| i.id == h).unwrap().picks, 3);
    let sheet = realm_gateway::sheet::sheet_of(&*w.store, &hero).unwrap();
    // Field 1, where class level 15 counts whole (the first field counts levels above its ceiling down).
    let mut f = realm_core::Field::open(1, 9, realm_core::Config { monsters: 100, threads: 1 });
    let id = f.join(&sheet, &realm_core::Outing::new(), realm_core::FIELD / 2, realm_core::FIELD / 2);
    let fh = &f.heroes()[id as usize];
    assert_eq!((fh.skill(0), fh.skill(1)), (Some(CLASSES[KNIGHT as usize].alt1), Some(CLASSES[KNIGHT as usize].alt2)));
    // Back to the class's own: free, as often as she likes.
    assert_eq!(pick(&mut ann, 0, false), Resp::Ok);
    assert_eq!(w.store.hero(h).unwrap().unwrap().progress.picks, PICK_ALT2);
    assert_eq!(w.store.verify().unwrap().problems, Vec::<String>::new());
}
