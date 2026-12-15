//! The friends server's login (`docs/realm/ops.md` "Friends server login"): a name and a password, and for a new
//! account an invite code from the gateway's `--invite-file`. Only with `--invite-file`, and only over TLS.
//!
//! - Passwords are kept only as a salted slow hash: PBKDF2-HMAC-SHA256 (ring, already the TLS provider), a random
//!   16-byte salt each, `pbkdf2-sha256$ITERS$SALT$HASH` (hex) in `accounts.pass` (store schema 15). The check is
//!   ring's `pbkdf2::verify`, which compares in constant time. A password is never logged or stored.
//! - Invite codes: one a line in the invite file (blank lines and `#` comments skipped), read again at every login
//!   that needs one, so a code added or removed counts at once. A code may be used by more than one friend; take
//!   it out of the file to retire it. Compared in constant time.
//! - Failed tries (a wrong password, a wrong invite code) are counted per IP and per login name in a fixed window:
//!   past `ACCOUNT_FAILS` or `IP_FAILS` the name or the IP is refused (SLOW_DOWN) until the window ends.
//! - An operator's reset (`realm-gateway admin reset-password NAME`) empties the hash: the next login with that
//!   name sets a new password, with no invite code.
//! - Dev login stays for local play: with `--invite-file` it is served only to this PC (a loopback address).

use crate::gateway::{now_ms, Gateway, Session};
use crate::proto::{code, Resp};
use realm_store::{Result, Store};
use ring::rand::SecureRandom;
use std::collections::HashMap;
use std::num::NonZeroU32;
use std::path::Path;
use std::sync::Mutex;
use std::sync::atomic::Ordering;

pub const HASH_TAG: &str = "pbkdf2-sha256";
/// PBKDF2 rounds for a new hash (OWASP's figure for PBKDF2-HMAC-SHA256). A hash keeps its own count, so a later
/// change applies to passwords set from then on; tests set fewer (`Config::pass_iters`).
pub const ITERS: u32 = 600_000;
const SALT_LEN: usize = 16;
const HASH_LEN: usize = 32;
pub const PASS_MIN: usize = 8;
pub const PASS_MAX: usize = 128;
pub const NAME_MIN: usize = 3;
pub const NAME_MAX: usize = 16;
pub const CODE_MAX: usize = 128;
/// Failed tries a login name may have in a window, and an IP.
pub const ACCOUNT_FAILS: u32 = 5;
pub const IP_FAILS: u32 = 20;
pub const WINDOW_MS: i64 = 15 * 60 * 1000;

fn hex(b: &[u8]) -> String {
    b.iter().map(|x| format!("{x:02x}")).collect()
}

fn unhex(s: &str) -> Option<Vec<u8>> {
    if s.len() % 2 != 0 {
        return None;
    }
    (0..s.len()).step_by(2).map(|i| u8::from_str_radix(s.get(i..i + 2)?, 16).ok()).collect()
}

/// A new hash of `pass` with a fresh random salt.
pub fn hash_password(pass: &str, iters: u32) -> String {
    let mut salt = [0u8; SALT_LEN];
    ring::rand::SystemRandom::new().fill(&mut salt).expect("the OS's secure random source");
    let n = NonZeroU32::new(iters.max(1)).unwrap();
    let mut out = [0u8; HASH_LEN];
    ring::pbkdf2::derive(ring::pbkdf2::PBKDF2_HMAC_SHA256, n, &salt, pass.as_bytes(), &mut out);
    format!("{HASH_TAG}${}${}${}", n, hex(&salt), hex(&out))
}

/// Whether `pass` matches a stored hash (constant time; false for anything that is not a hash of ours).
pub fn check_password(stored: &str, pass: &str) -> bool {
    let p: Vec<&str> = stored.split('$').collect();
    let [tag, n, salt, hash] = p[..] else { return false };
    let (Some(n), Some(salt), Some(hash)) = (n.parse::<u32>().ok().and_then(NonZeroU32::new), unhex(salt), unhex(hash)) else { return false };
    tag == HASH_TAG && !hash.is_empty() && ring::pbkdf2::verify(ring::pbkdf2::PBKDF2_HMAC_SHA256, n, &salt, pass.as_bytes(), &hash).is_ok()
}

/// Equal bytes, in a time that depends only on the lengths.
fn same(a: &[u8], b: &[u8]) -> bool {
    let mut d = (a.len() ^ b.len()) as u8 | u8::from(a.len() != b.len());
    for i in 0..a.len().max(b.len()) {
        d |= a.get(i).copied().unwrap_or(0) ^ b.get(i).copied().unwrap_or(0);
    }
    d == 0
}

/// Whether `code` is one of the invite file's codes (read now; a missing file holds none).
pub fn invite_ok(file: &Path, code: &str) -> bool {
    let code = code.trim();
    if code.is_empty() || code.len() > CODE_MAX {
        return false;
    }
    let Ok(text) = std::fs::read_to_string(file) else {
        realm_ops::log::warn("invite_file_unreadable", &[("path", file.display().to_string())]);
        return false;
    };
    // Every line is compared (no early out), so the time says nothing about which line matched.
    text.lines().map(str::trim).filter(|l| !l.is_empty() && !l.starts_with('#')).fold(false, |hit, l| hit | same(l.as_bytes(), code.as_bytes()))
}

/// A login name: 3 to 16 letters, digits, ' and -, the characters the sign-in board types.
pub fn name_ok(name: &str) -> bool {
    let n = name.chars().count();
    (NAME_MIN..=NAME_MAX).contains(&n) && name.chars().all(|c| c.is_ascii_alphanumeric() || c == '\'' || c == '-')
}

/// Failed tries by key ("ip:..." or "name:..."), each a fixed window from its first failure.
#[derive(Default)]
pub struct Limiter {
    fails: Mutex<HashMap<String, (i64, u32)>>,
}

impl Limiter {
    fn cap(key: &str) -> u32 {
        if key.starts_with("ip:") { IP_FAILS } else { ACCOUNT_FAILS }
    }
    /// Milliseconds until the first of `keys` that is over its limit may try again, if any is.
    pub fn blocked(&self, keys: &[String], now: i64) -> Option<i64> {
        let f = self.fails.lock().unwrap();
        keys.iter().filter_map(|k| f.get(k).filter(|(at, n)| *n >= Self::cap(k) && now - at < WINDOW_MS).map(|(at, _)| at + WINDOW_MS - now)).max()
    }
    pub fn failed(&self, keys: &[String], now: i64) {
        let mut f = self.fails.lock().unwrap();
        if f.len() > 100_000 {
            f.retain(|_, (at, _)| now - *at < WINDOW_MS);
        }
        for k in keys {
            let e = f.entry(k.clone()).or_insert((now, 0));
            if now - e.0 >= WINDOW_MS {
                *e = (now, 0);
            }
            e.1 += 1;
        }
    }
    pub fn clear(&self, key: &str) {
        self.fails.lock().unwrap().remove(key);
    }
}

/// The gateway's login state: the failed tries, and one lock so two first logins to a name cannot both set it.
#[derive(Default)]
pub struct Guard {
    pub limiter: Limiter,
    pub(crate) setting: Mutex<()>,
}

fn refuse(code: u16, msg: &str) -> Result<Resp> {
    Ok(Resp::Err { code, msg: msg.into() })
}

impl Gateway {
    /// Dev login is for this PC only once the realm takes friends (`--invite-file`): a remote address is refused.
    pub(crate) fn dev_login_allowed(&self, s: &Session) -> bool {
        self.cfg.invite_file.is_none() || s.peer.is_none_or(|ip| ip.is_loopback())
    }

    pub(crate) fn login_password(&self, s: &mut Session, name: &str, pass: &str, invite: &str) -> Result<Resp> {
        let Some(file) = self.cfg.invite_file.clone() else {
            return refuse(code::DISABLED, "this realm has no password login");
        };
        if !s.tls {
            return refuse(code::DISABLED, "password login needs a secure (TLS) connection");
        }
        let name = name.trim();
        if !name_ok(name) {
            return refuse(code::BAD_NAME, "a name is 3 to 16 letters, digits, ' and -");
        }
        if pass.chars().count() < PASS_MIN || pass.len() > PASS_MAX {
            return refuse(code::BAD_PASSWORD, "a password is 8 to 128 characters");
        }
        let now = now_ms();
        let name_key = format!("name:{}", name.to_ascii_lowercase());
        let mut keys = vec![name_key.clone()];
        if let Some(ip) = s.peer {
            keys.push(format!("ip:{ip}"));
        }
        let ip = s.peer.map_or_else(|| "local".to_string(), |ip| ip.to_string());
        if let Some(ms) = self.login_guard.limiter.blocked(&keys, now) {
            realm_ops::log::warn("login_slowed", &[("name", name.into()), ("ip", ip)]);
            return refuse(code::SLOW_DOWN, &format!("too many tries; wait {} min", (ms + 59_999) / 60_000));
        }
        let account = {
            let _one = self.login_guard.setting.lock().unwrap();
            match self.store.login_by_name(name)? {
                Some((id, Some(h))) if !h.is_empty() => {
                    if !check_password(&h, pass) {
                        self.login_guard.limiter.failed(&keys, now);
                        realm_ops::log::warn("login_failed", &[("name", name.into()), ("ip", ip), ("why", "password".into())]);
                        return refuse(code::WRONG_PASSWORD, "wrong password");
                    }
                    id
                }
                Some((id, Some(_))) => {
                    // Reset by an operator: this login sets the new password.
                    self.store.set_password(self.meta(0), id, &hash_password(pass, self.cfg.pass_iters()))?;
                    realm_ops::log::info("login_password_set", &[("name", name.into()), ("ip", ip.clone()), ("why", "reset".into())]);
                    id
                }
                found => {
                    if invite.trim().is_empty() {
                        return refuse(code::INVITE_NEEDED, "a new account needs an invite code");
                    }
                    if !invite_ok(&file, invite) {
                        self.login_guard.limiter.failed(&keys, now);
                        realm_ops::log::warn("login_failed", &[("name", name.into()), ("ip", ip), ("why", "invite".into())]);
                        return refuse(code::INVITE_NEEDED, "that invite code is not valid");
                    }
                    let id = match found {
                        Some((id, _)) => id,
                        None => self.store.account_by_dev_name(self.meta(0), name)?,
                    };
                    self.store.set_password(self.meta(0), id, &hash_password(pass, self.cfg.pass_iters()))?;
                    realm_ops::log::info("login_password_set", &[("name", name.into()), ("ip", ip.clone()), ("why", "invite".into())]);
                    id
                }
            }
        };
        self.login_guard.limiter.clear(&name_key);
        if let Some(a) = self.store.account(account)? {
            if a.banned_until.is_some_and(|u| u > now) {
                return refuse(code::BANNED, "banned");
            }
        }
        s.account = Some(account);
        self.world.sessions.lock().unwrap().insert(s.conn, s.out.clone());
        self.logins.fetch_add(1, Ordering::Relaxed);
        Ok(Resp::Login { account })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_hash_checks_its_own_password_only() {
        let h = hash_password("open sesame", 1000);
        assert!(h.starts_with("pbkdf2-sha256$1000$") && !h.contains("sesame"));
        assert!(check_password(&h, "open sesame"));
        assert!(!check_password(&h, "open sesamE") && !check_password(&h, ""));
        assert_ne!(h, hash_password("open sesame", 1000), "a fresh salt each time");
        for bad in ["", "x", "pbkdf2-sha256$0$00$00", "pbkdf2-sha256$5$zz$00", "md5$5$00$00", "pbkdf2-sha256$5$00$"] {
            assert!(!check_password(bad, "open sesame"), "{bad}");
        }
    }

    #[test]
    fn same_is_byte_equality() {
        assert!(same(b"abc", b"abc") && same(b"", b""));
        assert!(!same(b"abc", b"abd") && !same(b"abc", b"ab") && !same(b"", b"a") && !same(b"ab\0", b"ab"));
    }

    #[test]
    fn the_limiter_counts_in_a_window() {
        let l = Limiter::default();
        let keys = vec!["name:ann".to_string(), "ip:1.2.3.4".to_string()];
        for i in 0..ACCOUNT_FAILS as i64 {
            assert_eq!(l.blocked(&keys, 1000 + i), None);
            l.failed(&keys, 1000 + i);
        }
        assert_eq!(l.blocked(&keys, 2000), Some(1000 + WINDOW_MS - 2000), "the name is over its limit");
        assert_eq!(l.blocked(&["name:bo".to_string(), "ip:1.2.3.4".to_string()], 2000), None, "the IP is not yet");
        assert_eq!(l.blocked(&keys, 1000 + WINDOW_MS), None, "the window ends");
        l.failed(&keys, 1000 + WINDOW_MS);
        assert_eq!(l.blocked(&keys, 1000 + WINDOW_MS), None, "and counts again from one");
        l.clear("name:ann");
        let ip = vec!["ip:9.9.9.9".to_string()];
        for _ in 0..IP_FAILS {
            l.failed(&ip, 5);
        }
        assert!(l.blocked(&ip, 6).is_some(), "an IP has its own, larger limit");
    }

    #[test]
    fn invite_codes_are_read_from_the_file_each_time() {
        let d = std::env::temp_dir().join(format!("realm-invite-{}", std::process::id()));
        let _ = std::fs::write(&d, "# friends\n  FRIENDS-2026 \n\nmum-and-dad\n");
        assert!(invite_ok(&d, "FRIENDS-2026") && invite_ok(&d, " mum-and-dad "));
        assert!(!invite_ok(&d, "friends-2026") && !invite_ok(&d, "# friends") && !invite_ok(&d, "") && !invite_ok(&d, "FRIENDS"));
        let _ = std::fs::write(&d, "NEW-CODE\n");
        assert!(invite_ok(&d, "NEW-CODE") && !invite_ok(&d, "FRIENDS-2026"), "a changed file counts at once");
        let _ = std::fs::remove_file(&d);
        assert!(!invite_ok(&d, "NEW-CODE"), "no file, no codes");
        assert!(name_ok("Ann") && name_ok("O'NEIL-2") && !name_ok("an") && !name_ok("a b c") && !name_ok("seventeen-letters"));
    }
}
