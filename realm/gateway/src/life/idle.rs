//! The idle timeout (Curtis, 15 Dec 2026: "a 30 minute timeout for idle players"): a logged-in connection with no
//! sign of a player for `IDLE_MS` is logged out by the server; at `IDLE_WARN_MS` it is told how long it has left.
//!
//! What counts as a player: her client sends `LReq::Here` when it sees a key, a button or the mouse move (at most
//! once every `HERE_EVERY_MS`, so a quiet client sends nothing), and every jetty and workshop request counts too.
//! The login starts the clock. Polls the client makes by itself never touch it.
//!
//! How she leaves: in town (or the queue) the connection is closed, as a closed window is, and nothing is lost.
//! In a field the server sends her home first (`Gateway::kick`: everything banked, `Leave::Kicked`), as it does a
//! hero it stops or moves, never the flee rule's gravestone: idling is not running from a fight, and a hero left
//! standing in a field for half an hour has already had her chance to fall. The world thread sweeps once a step.

use super::wire::LResp;
use crate::gateway::Gateway;
use crate::proto::{resp_frame, Resp};
use std::collections::HashMap;
use std::sync::mpsc::Sender;
use std::sync::Mutex;

/// Logged out after this long with no sign of a player (ms), told so this long before.
pub const IDLE_MS: i64 = 30 * 60_000;
pub const IDLE_WARN_MS: i64 = 25 * 60_000;
/// Her client says she is here at most this often (ms).
pub const HERE_EVERY_MS: i64 = 15_000;
/// A hero sent home from a field is waited for this long (ms) before the connection closes, so her client hears
/// her outing's end (what was banked) first.
pub const HOME_WAIT_MS: i64 = 10_000;

struct Watch {
    account: i64,
    last: i64,
    warned: bool,
    /// Logged out at this moment: the connection closes once her heroes are home.
    closing: Option<i64>,
    out: Sender<Vec<u8>>,
}

/// The connections being watched, by connection id.
#[derive(Default)]
pub struct Idle {
    conns: Mutex<HashMap<u64, Watch>>,
}

/// What the sweep found: connections to warn (with ms left), to log out (with their account), and logged out
/// ones still closing (with the ms since).
#[derive(Debug, Default, PartialEq, Eq)]
pub struct Due {
    pub warn: Vec<(u64, i64)>,
    pub out: Vec<(u64, i64)>,
    pub closing: Vec<(u64, i64)>,
}

impl Idle {
    /// A sign of a player on `conn` at `now`.
    pub fn touch(&self, conn: u64, account: i64, out: &Sender<Vec<u8>>, now: i64) {
        let mut c = self.conns.lock().unwrap();
        let w = c.entry(conn).or_insert_with(|| Watch { account, last: now, warned: false, closing: None, out: out.clone() });
        if w.closing.is_some() {
            return;
        }
        w.account = account;
        w.last = w.last.max(now);
        w.warned = false;
    }

    pub fn forget(&self, conn: u64) {
        self.conns.lock().unwrap().remove(&conn);
    }

    /// Who is due a warning or the door at `now` (`idle_ms` 0: nobody). A warning is given once a quiet spell.
    pub fn due(&self, now: i64, idle_ms: i64, warn_ms: i64) -> Due {
        let mut d = Due::default();
        if idle_ms <= 0 {
            return d;
        }
        let mut c = self.conns.lock().unwrap();
        for (&conn, w) in c.iter_mut() {
            let quiet = now - w.last;
            if let Some(at) = w.closing {
                d.closing.push((conn, now - at));
            } else if quiet >= idle_ms {
                w.closing = Some(now);
                d.out.push((conn, w.account));
            } else if quiet >= warn_ms && !w.warned {
                w.warned = true;
                d.warn.push((conn, idle_ms - quiet));
            }
        }
        d.warn.sort_unstable();
        d.out.sort_unstable();
        d.closing.sort_unstable();
        d
    }

    fn account_of(&self, conn: u64) -> Option<i64> {
        self.conns.lock().unwrap().get(&conn).map(|w| w.account)
    }

    fn send(&self, conn: u64, frame: Vec<u8>) {
        if let Some(w) = self.conns.lock().unwrap().get(&conn) {
            let _ = w.out.send(frame);
        }
    }
}

fn idle_push(secs_left: u32) -> Vec<u8> {
    resp_frame(0, &Resp::LifePush(LResp::Idle { secs_left }))
}

impl Gateway {
    /// The world step's look at the idle: a warning pushed once, then her heroes in fields sent home (banked) and
    /// the connection closed. Returns the connections logged out.
    pub fn idle_sweep(&self, now: i64) -> Vec<u64> {
        let d = self.life.idle.due(now, self.cfg.idle_ms, self.cfg.idle_warn_ms);
        for &(conn, left) in &d.warn {
            self.life.idle.send(conn, idle_push((left / 1_000).max(1) as u32));
        }
        for &(conn, account) in &d.out {
            for h in self.idle_heroes(conn, account) {
                self.kick(h);
            }
            self.life.idle.send(conn, idle_push(0));
            self.life.idle_outs.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
        }
        // Closed once her heroes are home (their outings' ends told), or after `HOME_WAIT_MS` whatever: the empty
        // frame ends the connection, and its reader closes the session.
        let mut gone = Vec::new();
        for &(conn, since) in &d.closing {
            let account = self.life.idle.account_of(conn);
            if since >= HOME_WAIT_MS || account.is_none_or(|a| self.idle_heroes(conn, a).is_empty()) {
                self.life.idle.send(conn, Vec::new());
                self.life.idle.forget(conn);
                gone.push(conn);
            }
        }
        gone
    }

    /// Her heroes in fields (or on the way) by this connection.
    fn idle_heroes(&self, conn: u64, account: i64) -> Vec<i64> {
        self.tickets.lock().unwrap().values().filter(|t| t.account == account && t.conn == conn).map(|t| t.hero).collect()
    }
}
