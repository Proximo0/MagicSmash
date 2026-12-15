//! The friends server's login (`realm_gateway::login`, docs/realm/ops.md "Friends server login"): a new account
//! with and without an invite code, a wrong password, the operator's reset, the limits on failed tries, TLS only,
//! dev login kept for this PC, and no password anywhere in the store's file.

use realm_gateway::client::GatewayClient;
use realm_gateway::gateway::{Config, Gateway, Session};
use realm_gateway::proto::*;
use realm_gateway::social::admin::Console;
use realm_gateway::tls::{self, ClientTls};
use realm_store::*;
use std::net::IpAddr;
use std::path::PathBuf;
use std::sync::Arc;

struct World {
    gw: Arc<Gateway>,
    store: Arc<SqliteStore>,
    invites: PathBuf,
    db: PathBuf,
}

impl Drop for World {
    fn drop(&mut self) {
        self.gw.shutdown();
        for s in ["", ".invites", "-wal", "-shm", ".ca.pem"] {
            let _ = std::fs::remove_file(format!("{}{s}", self.db.display()));
        }
    }
}

fn world(name: &str, invites: bool) -> World {
    let db = std::env::temp_dir().join(format!("realm-login-{}-{name}.db", std::process::id()));
    let _ = std::fs::remove_file(&db);
    let inv = PathBuf::from(format!("{}.invites", db.display()));
    std::fs::write(&inv, "# Curtis's friends\nFRIENDS-2026\n").unwrap();
    let store = Arc::new(SqliteStore::open(&db).unwrap());
    let cfg = Config { dev_login: true, secret: 9, invite_file: invites.then(|| inv.clone()), pass_iters: 1000, ..Config::default() };
    World { gw: Gateway::start(store.clone(), cfg), store, invites: inv, db }
}

/// A connection as the TCP side makes it: from `ip`, over TLS or not.
fn session(w: &World, ip: &str, tls: bool) -> Session {
    let (out, _rx) = std::sync::mpsc::channel();
    let mut s = Session::new(w.gw.conn_id(), out);
    s.peer = Some(ip.parse::<IpAddr>().unwrap());
    s.tls = tls;
    s
}

fn login(w: &World, ip: &str, name: &str, pass: &str, invite: &str) -> Resp {
    let mut s = session(w, ip, true);
    w.gw.handle(&mut s, Req::LoginPassword { name: name.into(), password: pass.into(), invite: invite.into() })
}

fn code_of(r: &Resp) -> u16 {
    match r {
        Resp::Err { code, .. } => *code,
        Resp::Login { .. } => 0,
        r => panic!("not a login answer: {r:?}"),
    }
}

fn account_of(r: &Resp) -> i64 {
    match r {
        Resp::Login { account } => *account,
        r => panic!("not logged in: {r:?}"),
    }
}

fn console(w: &World, line: &str) -> String {
    Console { store: &w.store, social: &w.gw.social, live: Some(&w.gw), op: "curtis".into() }.run(line)
}

#[test]
fn a_new_account_needs_an_invite_and_then_its_password() {
    let w = world("new", true);
    let ip = "203.0.113.7";
    let r = login(&w, ip, "Ann", "open sesame", "");
    assert_eq!(code_of(&r), code::INVITE_NEEDED, "no code: {r:?}");
    let r = login(&w, ip, "Ann", "open sesame", "GUESS");
    assert_eq!(code_of(&r), code::INVITE_NEEDED, "a wrong code: {r:?}");
    assert_eq!(w.store.login_by_name("ann").unwrap(), None, "no account was made");
    let ann = account_of(&login(&w, ip, "Ann", "open sesame", "FRIENDS-2026"));
    // Her name in any case, her password, no code.
    assert_eq!(account_of(&login(&w, "198.51.100.2", "ANN", "open sesame", "")), ann);
    assert_eq!(code_of(&login(&w, ip, "Ann", "open sesamE", "")), code::WRONG_PASSWORD, "passwords keep their case");
    assert_eq!(code_of(&login(&w, ip, "Ann", "wrong one", "FRIENDS-2026")), code::WRONG_PASSWORD, "a code does not take over an account");
    assert_eq!(code_of(&login(&w, ip, "Ann", "short", "")), code::BAD_PASSWORD);
    assert_eq!(code_of(&login(&w, ip, "a b", "open sesame", "FRIENDS-2026")), code::BAD_NAME);
    // A code added to the file counts at once; one taken out no longer does.
    std::fs::write(&w.invites, "MUM-AND-DAD\n").unwrap();
    assert_eq!(code_of(&login(&w, ip, "Bob", "bo's password", "FRIENDS-2026")), code::INVITE_NEEDED);
    let bo = account_of(&login(&w, ip, "Bob", "bo's password", "MUM-AND-DAD"));
    assert_ne!(bo, ann);
    // The store holds a salted hash, never the password.
    let (_, h) = w.store.login_by_name("Bob").unwrap().unwrap();
    assert!(h.unwrap().starts_with("pbkdf2-sha256$1000$"));
    w.store.close();
    for f in [w.db.clone(), PathBuf::from(format!("{}-wal", w.db.display()))] {
        let bytes = std::fs::read(&f).unwrap_or_default();
        for p in ["open sesame", "bo's password"] {
            assert!(!bytes.windows(p.len()).any(|x| x == p.as_bytes()), "{p} is in {}", f.display());
        }
    }
}

#[test]
fn an_existing_dev_account_is_claimed_only_with_an_invite() {
    let w = world("claim", true);
    // Curtis's own account from local play (a loopback dev login): dev login still works from this PC.
    let mut local = session(&w, "127.0.0.1", false);
    let me = account_of(&w.gw.handle(&mut local, Req::LoginDev { name: "Curtis".into() }));
    // From the internet dev login is refused, and so is a password with no code on that name.
    let mut far = session(&w, "203.0.113.9", true);
    assert_eq!(code_of(&w.gw.handle(&mut far, Req::LoginDev { name: "Curtis".into() })), code::DISABLED);
    assert_eq!(code_of(&login(&w, "203.0.113.9", "Curtis", "my password", "")), code::INVITE_NEEDED);
    assert_eq!(account_of(&login(&w, "127.0.0.1", "curtis", "my password", "FRIENDS-2026")), me, "he keeps his account and heroes");
    assert_eq!(account_of(&login(&w, "203.0.113.9", "Curtis", "my password", "")), me);
}

#[test]
fn a_reset_lets_the_next_login_set_a_new_password() {
    let w = world("reset", true);
    let ip = "203.0.113.20";
    let ann = account_of(&login(&w, ip, "Ann", "first password", "FRIENDS-2026"));
    let out = console(&w, "reset-password ANN");
    assert!(out.contains("password cleared") && out.contains(&format!("#{ann}")), "{out}");
    // The next login sets it, with no code; then the new one is her password and the old one is not.
    assert_eq!(account_of(&login(&w, ip, "Ann", "second password", "")), ann);
    assert_eq!(code_of(&login(&w, ip, "Ann", "first password", "")), code::WRONG_PASSWORD);
    assert_eq!(account_of(&login(&w, ip, "Ann", "second password", "")), ann);
    // By account number too; a dev account with no password has nothing to reset (that would let anyone claim it).
    assert!(console(&w, &format!("reset-password #{ann}")).contains("password cleared"));
    let mut local = session(&w, "127.0.0.1", false);
    account_of(&w.gw.handle(&mut local, Req::LoginDev { name: "Solo".into() }));
    let out = console(&w, "reset-password Solo");
    assert!(out.starts_with("error:") && out.contains("no password"), "{out}");
    assert!(console(&w, "reset-password Nobody").starts_with("error:"));
    assert!(console(&w, "log").contains("reset-password"), "the reset is in the operators' log");
}

#[test]
fn failed_tries_are_limited_per_name_and_per_ip() {
    let w = world("limit", true);
    account_of(&login(&w, "203.0.113.30", "Ann", "right password", "FRIENDS-2026"));
    for i in 0..realm_gateway::login::ACCOUNT_FAILS {
        assert_eq!(code_of(&login(&w, &format!("198.51.100.{i}"), "Ann", "guess guess", "")), code::WRONG_PASSWORD);
    }
    // Five wrong from anywhere: the name waits, even with the right password; another name does not.
    let r = login(&w, "203.0.113.30", "Ann", "right password", "");
    assert_eq!(code_of(&r), code::SLOW_DOWN, "{r:?}");
    assert!(matches!(&r, Resp::Err { msg, .. } if msg.contains("too many tries")));
    account_of(&login(&w, "203.0.113.30", "Bob", "bo password", "FRIENDS-2026"));
    // One IP guessing codes for many names is stopped by its own limit.
    let ip = "192.0.2.66";
    for i in 0..realm_gateway::login::IP_FAILS {
        assert_eq!(code_of(&login(&w, ip, &format!("Spam{i}"), "whatever1", "GUESS")), code::INVITE_NEEDED);
    }
    assert_eq!(code_of(&login(&w, ip, "Fresh", "whatever1", "FRIENDS-2026")), code::SLOW_DOWN, "the IP waits");
    account_of(&login(&w, "192.0.2.67", "Fresh", "whatever1", "FRIENDS-2026"));
}

#[test]
fn password_login_is_tls_only_and_off_without_an_invite_file() {
    let w = world("plain", true);
    let mut s = session(&w, "203.0.113.40", false);
    let r = w.gw.handle(&mut s, Req::LoginPassword { name: "Ann".into(), password: "open sesame".into(), invite: "FRIENDS-2026".into() });
    assert_eq!(code_of(&r), code::DISABLED, "plain text: {r:?}");
    let off = world("off", false);
    assert_eq!(code_of(&login(&off, "203.0.113.40", "Ann", "open sesame", "FRIENDS-2026")), code::DISABLED);
    let mut s = session(&off, "203.0.113.40", false);
    account_of(&off.gw.handle(&mut s, Req::LoginDev { name: "Ann".into() }));
}

/// The whole way, as a friend's client does it: TLS to the listener, a new account, then again with only the password.
#[test]
fn a_friend_signs_in_over_tls() {
    let w = world("tls", true);
    let d = tls::make_cert(&tls::dev_names(""), (2026, 1, 1), (2036, 1, 1)).unwrap();
    let server = tls::server_config_pem(d.cert_pem.as_bytes(), d.key_pem.as_bytes()).unwrap();
    let l = realm_gateway::conn::listen_tls(w.gw.clone(), "127.0.0.1:0", Some(server)).unwrap();
    let pem = PathBuf::from(format!("{}.ca.pem", w.db.display()));
    std::fs::write(&pem, &d.cert_pem).unwrap();
    let mut ca = ClientTls::default();
    assert!(ca.flag("--ca", pem.to_str().unwrap()));
    let addr = l.addr.to_string();
    let mut c = GatewayClient::connect_with(&addr, ca.config().unwrap().as_ref()).unwrap();
    let r = c.call(Req::LoginPassword { name: "Mira".into(), password: "a long secret".into(), invite: String::new() }).unwrap();
    assert_eq!(code_of(&r), code::INVITE_NEEDED);
    let mira = account_of(&c.call(Req::LoginPassword { name: "Mira".into(), password: "a long secret".into(), invite: "FRIENDS-2026".into() }).unwrap());
    assert_eq!(c.heroes().unwrap(), vec![]);
    let mut c = GatewayClient::connect_with(&addr, ca.config().unwrap().as_ref()).unwrap();
    assert_eq!(account_of(&c.call(Req::LoginPassword { name: "mira".into(), password: "a long secret".into(), invite: String::new() }).unwrap()), mira);
}
