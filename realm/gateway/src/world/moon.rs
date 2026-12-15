//! The Blood Moon on the gateway (rules 6, omens; the field's side is `realm_core`'s `moon.rs`).
//!
//! - The gateway counts every kill its field hosts send for rolling (`roll_kills`: kills that credit a ticketed hero,
//!   in every field and copy).
//! - Each `WorldConfig::moon_kills` more (0: never), when no moon stands and the last set `MOON_REST` ago or more, it
//!   raises one: it stands until `MOON_TICKS` on the realm's clock, and the whole realm is told (`WResp::Feat`,
//!   `FEAT_BLOOD_MOON`). Kills made while one stands or rests count toward the next.
//! - Every open field copy (never a vault) is told once (`HostCmd::Moon`), and a copy opened while it stands is told
//!   when it opens; the host puts it in its next tick record, so every follower raises it at the same tick.

use std::collections::HashSet;
use std::sync::atomic::Ordering;

use realm_core::tables::{MOON_REST, MOON_TICKS};
use realm_server::host::HostCmd;

use super::wire::{FEAT_BLOOD_MOON, WResp};
use crate::gateway::Gateway;

/// The realm's moon: kills counted, the count the next rises at, when the one up sets and when the next may rise
/// (realm clock ticks), the copies told, and how many have risen.
#[derive(Debug, Default)]
pub struct Moon {
    pub kills: u64,
    pub next: u64,
    pub until: u64,
    pub rest_until: u64,
    pub told: HashSet<u32>,
    pub risen: u64,
}

impl Gateway {
    /// `n` more kills toward the next Blood Moon.
    pub(crate) fn moon_count(&self, n: u64) {
        self.world.moon.lock().unwrap().kills += n;
    }

    /// The realm clock tick the Blood Moon stands until (0 or past: none stands).
    pub fn moon_until(&self) -> u64 {
        self.world.moon.lock().unwrap().until
    }

    /// The world's step: raise a moon when its kills are in, then tell every open copy that has not heard of it.
    pub(crate) fn moon_step(&self) {
        let every = self.world.cfg.moon_kills;
        if every == 0 {
            return;
        }
        let now = self.world.clock.now();
        let (rose, until, mut told) = {
            let mut m = self.world.moon.lock().unwrap();
            if m.next == 0 {
                m.next = every;
            }
            let rose = now >= m.until && now >= m.rest_until && m.kills >= m.next;
            if rose {
                m.until = now + MOON_TICKS as u64;
                m.rest_until = m.until + MOON_REST as u64;
                m.next = m.kills + every;
                m.told.clear();
                m.risen += 1;
            }
            (rose, m.until, std::mem::take(&mut m.told))
        };
        if rose {
            self.tell_realm(WResp::Feat { kind: FEAT_BLOOD_MOON, field: 0, heroes: 0, name: String::new() });
        }
        if now < until {
            for h in self.hosts.lock().unwrap().iter().filter(|h| h.vault.is_none() && !h.stopping && !h.handle.status.ended.load(Ordering::Relaxed)) {
                if told.insert(h.id) {
                    let _ = h.handle.cmds.send(HostCmd::Moon(until));
                }
            }
        }
        let mut m = self.world.moon.lock().unwrap();
        if m.until == until {
            m.told.extend(told);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::gateway::Config;
    use crate::world::WorldConfig;
    use realm_server::realm_clock::RealmClock;
    use realm_store::SqliteStore;
    use std::sync::Arc;
    use std::sync::mpsc::channel;

    #[test]
    fn the_realms_kills_raise_a_blood_moon_told_once_then_it_rests() {
        let db = std::env::temp_dir().join(format!("moon_{}.db", std::process::id()));
        let _ = std::fs::remove_file(&db);
        let store = Arc::new(SqliteStore::open(&db).unwrap());
        let clock = RealmClock::manual(1_000);
        let world = WorldConfig { clock: Some(clock.clone()), moon_kills: 10, ..WorldConfig::default() };
        let gw = Gateway::start(store, Config { dev_login: true, world, ..Config::default() });
        let (news, heard) = channel();
        gw.world.sessions.lock().unwrap().insert(99, news);
        let said = |heard: &std::sync::mpsc::Receiver<Vec<u8>>| heard.try_iter().count();
        gw.moon_count(9);
        gw.moon_step();
        assert_eq!((gw.moon_until(), said(&heard)), (0, 0), "not yet");
        gw.moon_count(1);
        gw.moon_step();
        assert_eq!(gw.moon_until(), 1_000 + MOON_TICKS as u64);
        assert_eq!(said(&heard), 1, "the realm is told");
        // Kills while it stands count toward the next; it does not rise again while up or resting.
        gw.moon_count(25);
        gw.moon_step();
        assert_eq!(said(&heard), 0);
        clock.set(1_000 + MOON_TICKS as u64 + MOON_REST as u64 - 1);
        gw.moon_step();
        assert_eq!((gw.world.moon.lock().unwrap().risen, said(&heard)), (1, 0), "resting");
        clock.set(1_000 + MOON_TICKS as u64 + MOON_REST as u64);
        gw.moon_step();
        assert_eq!((gw.world.moon.lock().unwrap().risen, said(&heard)), (2, 1));
        let _ = std::fs::remove_file(&db);
    }
}
