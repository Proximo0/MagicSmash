//! Dev only: save the bare `realm-server`'s whole world to a file and load it back in a new process, so a Rust change
//! to the server or the core needs a restart of the server only, not of the world (docs/hot_reload.md,
//! `realm/dev/hot_loop.sh server`).
//!
//! Only the bare server's `--save=FILE` and `--resume=FILE` turn it on; the gateway's field hosts never do, and with
//! neither flag nothing here runs. The world is the core's own state codec (`Field::to_bytes`, `STATE_VERSION`) with
//! the lockstep inputs in force (`Lockstep::state_bytes`, the bytes a joining client downloads), plus what lives
//! outside the core: each bot's id, flags, input and RNG, the simulation's and the host's RNGs, and the heroes that
//! a client was playing at the save, so a client that comes back takes her again (`Orphan`). Whatever the core keeps
//! in its codec (the realm clock, the tides, the moon, the weather or the time of day if they are state) comes
//! back with it; nothing here names a game feature.
//!
//! A file from another build (a different `STATE_VERSION` or dev save version), another field or seed, or one that
//! does not read back to the same hash is refused with one line saying why, and the server starts a fresh world.

use crate::bots::Bot;
use crate::lockstep::Lockstep;
use crate::sim::{Sim, SimOpts};
use crate::{put_u16, put_u32, put_u64, Rd};
use realm_core::STATE_VERSION;
use std::path::{Path, PathBuf};
use std::time::Instant;

const MAGIC: &[u8; 8] = b"HHDEVSAV";
/// This file's own layout around the core's bytes; bump it when the header or the bot rows change.
pub const DEV_SAVE_VERSION: u32 = 1;
/// How long a hero a client was playing at the save waits for a client to take her again before she leaves.
pub const ORPHAN_WAIT_SECS: u64 = 30;

/// A hero a client was playing when the world was saved: the next bare HELLO takes her again (the same class and
/// race first) instead of joining a new hero.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Orphan {
    pub id: u16,
    /// Her core class (1.. with the second job bit) and race, to match a HELLO's.
    pub class: u8,
    pub race: u8,
}

/// The bytes of a save: the world of `sim`, the host's own RNG, and the heroes clients play (`played`).
pub fn save_bytes(sim: &Sim, host_rng: u64, played: &[u16]) -> Vec<u8> {
    let mut b = Vec::with_capacity(1 << 16);
    b.extend_from_slice(MAGIC);
    put_u32(&mut b, STATE_VERSION);
    put_u32(&mut b, DEV_SAVE_VERSION);
    let o = &sim.opts;
    b.push(o.field);
    put_u64(&mut b, o.seed);
    put_u32(&mut b, o.monsters);
    match o.vault {
        Some((v, s)) => b.extend_from_slice(&[1, v, s]),
        None => b.extend_from_slice(&[0, 0, 0]),
    }
    put_u64(&mut b, sim.field.hash());
    put_u64(&mut b, sim.rng);
    put_u64(&mut b, host_rng);
    put_u32(&mut b, sim.bots.len() as u32);
    for bot in &sim.bots {
        put_u16(&mut b, bot.id);
        b.push(bot.rally as u8 | (bot.rides as u8) << 1);
        put_u16(&mut b, bot.input);
        put_u64(&mut b, bot.rng);
    }
    let ps = sim.field.players();
    let orphans: Vec<Orphan> = played.iter().filter_map(|&id| ps.get(id as usize).filter(|h| h.present).map(|h| Orphan { id, class: h.class, race: h.race })).collect();
    put_u32(&mut b, orphans.len() as u32);
    for o in &orphans {
        put_u16(&mut b, o.id);
        b.push(o.class);
        b.push(o.race);
    }
    let st = sim.ls.state_bytes(&sim.field);
    put_u32(&mut b, st.len() as u32);
    b.extend_from_slice(&st);
    b
}

/// A world loaded back: the simulation, the host's RNG, the heroes waiting for their clients.
pub struct Resumed {
    pub sim: Sim,
    pub host_rng: u64,
    pub orphans: Vec<Orphan>,
}

/// Rebuilds a simulation from `save_bytes`, for a run asked with `opts`. Err: one line saying why it cannot (the
/// caller starts a fresh world).
pub fn load_bytes(b: &[u8], opts: &SimOpts) -> Result<Resumed, String> {
    let mut r = Rd::new(b);
    if r.bytes(8) != Some(MAGIC.as_slice()) {
        return Err("not a dev world save".into());
    }
    let short = || "the file is cut short".to_string();
    let version = r.u32().ok_or_else(short)?;
    if version != STATE_VERSION {
        return Err(format!("it was saved with state version {version} and this build reads {STATE_VERSION} (the world's format changed)"));
    }
    let dev = r.u32().ok_or_else(short)?;
    if dev != DEV_SAVE_VERSION {
        return Err(format!("it is dev save version {dev} and this build reads {DEV_SAVE_VERSION}"));
    }
    let field = r.u8().ok_or_else(short)?;
    let seed = r.u64().ok_or_else(short)?;
    let monsters = r.u32().ok_or_else(short)?;
    let vb = r.bytes(3).ok_or_else(short)?;
    let vault = (vb[0] == 1).then_some((vb[1], vb[2]));
    if field != opts.field || seed != opts.seed || monsters != opts.monsters || vault != opts.vault {
        return Err(format!(
            "it is field {field} seed {seed} monsters {monsters} vault {vault:?} and this run asks for field {} seed {} monsters {} vault {:?}",
            opts.field, opts.seed, opts.monsters, opts.vault
        ));
    }
    let hash = r.u64().ok_or_else(short)?;
    let sim_rng = r.u64().ok_or_else(short)?;
    let host_rng = r.u64().ok_or_else(short)?;
    let nb = r.u32().ok_or_else(short)? as usize;
    if nb > r.left() / 13 {
        return Err(short());
    }
    let mut bots = Vec::with_capacity(nb);
    for _ in 0..nb {
        let id = r.u16().ok_or_else(short)?;
        let flags = r.u8().ok_or_else(short)?;
        let input = r.u16().ok_or_else(short)?;
        let rng = r.u64().ok_or_else(short)?;
        let mut bot = Bot::new(id, flags & 1 != 0, 0);
        bot.rides = flags & 2 != 0;
        bot.input = input;
        bot.rng = rng;
        bots.push(bot);
    }
    let no = r.u32().ok_or_else(short)? as usize;
    if no > r.left() / 4 {
        return Err(short());
    }
    let mut orphans = Vec::with_capacity(no);
    for _ in 0..no {
        orphans.push(Orphan { id: r.u16().ok_or_else(short)?, class: r.u8().ok_or_else(short)?, race: r.u8().ok_or_else(short)? });
    }
    let n = r.u32().ok_or_else(short)? as usize;
    let st = r.bytes(n).ok_or_else(short)?;
    let (f, ls): (realm_core::Field, Lockstep) = Lockstep::from_state(st, opts.threads).ok_or("the core could not read the world (its codec changed without a new STATE_VERSION?)")?;
    // Lockstep: the world must be the very one saved. The hash is over the codec's bytes, so this also catches state
    // the codec writes but does not read back.
    if f.hash() != hash {
        return Err(format!("it reads back to hash {:016x}, not the saved {hash:016x} (the codec does not round-trip)", f.hash()));
    }
    let mut sim = Sim::new_with(opts, f, ls);
    sim.bots = bots;
    sim.rng = sim_rng;
    Ok(Resumed { sim, host_rng, orphans })
}

/// The bare server's dev save: where it writes (`--save`), and the command file it watches (`FILE.cmd`: `save`
/// writes the world, `quit` writes it and stops the server).
pub struct DevSave {
    pub path: PathBuf,
    pub cmd: PathBuf,
}

/// What the command file asked for.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DevCmd {
    Save,
    Quit,
}

impl DevSave {
    pub fn new(path: &Path) -> DevSave {
        let mut cmd = path.as_os_str().to_owned();
        cmd.push(".cmd");
        DevSave { path: path.to_path_buf(), cmd: PathBuf::from(cmd) }
    }

    /// The command waiting in the command file, if any (the file is removed).
    pub fn take_cmd(&self) -> Option<DevCmd> {
        let text = std::fs::read_to_string(&self.cmd).ok()?;
        let _ = std::fs::remove_file(&self.cmd);
        Some(if text.trim() == "quit" { DevCmd::Quit } else { DevCmd::Save })
    }

    /// Writes the world (a new file, then a rename, so a reader never sees half a save) and prints one line.
    pub fn write(&self, sim: &Sim, host_rng: u64, played: &[u16]) {
        let t0 = Instant::now();
        let b = save_bytes(sim, host_rng, played);
        let mut tmp = self.path.as_os_str().to_owned();
        tmp.push(".tmp");
        let tmp = PathBuf::from(tmp);
        match std::fs::write(&tmp, &b).and_then(|_| std::fs::rename(&tmp, &self.path)) {
            Ok(()) => eprintln!(
                "HOT_SAVE path={} tick={} hash={:016x} heroes={} bytes={} ms={:.1}",
                self.path.display(),
                sim.field.tick(),
                sim.field.hash(),
                played.len(),
                b.len(),
                t0.elapsed().as_secs_f64() * 1000.0
            ),
            Err(e) => eprintln!("HOT_SAVE failed path={}: {e}", self.path.display()),
        }
    }
}

/// `--resume=FILE`: the world in it, or None (with one line saying why) for a fresh world. A missing file is a fresh
/// world too (the first run of a dev loop).
pub fn resume_from(path: &Path, opts: &SimOpts) -> Option<Resumed> {
    let t0 = Instant::now();
    let b = match std::fs::read(path) {
        Ok(b) => b,
        Err(_) => {
            eprintln!("HOT_RESUME fresh: no saved world at {}", path.display());
            return None;
        }
    };
    match load_bytes(&b, opts) {
        Ok(r) => {
            eprintln!("HOT_RESUME ok path={} tick={} hash={:016x} heroes={} ms={:.1}", path.display(), r.sim.field.tick(), r.sim.field.hash(), r.orphans.len(), t0.elapsed().as_secs_f64() * 1000.0);
            Some(r)
        }
        Err(why) => {
            eprintln!("HOT_RESUME fresh: cannot use the saved world at {}: {why}; starting a fresh world", path.display());
            None
        }
    }
}

/// The orphan a bare HELLO of `class` (0..5, KNIGHT..HALBERDIER) and `race` takes: the same class and race first,
/// else the first waiting. Removed from `orphans`.
pub fn claim(orphans: &mut Vec<Orphan>, class: u8, race: u8) -> Option<u16> {
    let want = 1 + class;
    let k = orphans.iter().position(|o| o.class & 7 == want && o.race == race).or(if orphans.is_empty() { None } else { Some(0) })?;
    Some(orphans.remove(k).id)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::sim::NCOL;
    use realm_core::{Outing, Sheet};

    fn opts() -> SimOpts {
        SimOpts { field: 0, seed: 7, monsters: 3000, threads: 1, bots: 24, rally_permille: 300, level: 0, vault: None }
    }

    fn run(sim: &mut Sim, ticks: u32, me: Option<u16>) {
        for t in 0..ticks {
            let mut row = [0f64; NCOL];
            // A client hero walking a square, so a played hero's input is in the world too.
            let inputs: Vec<(u16, u16)> = me.map(|id| (id, 1 + ((sim.field.tick() + t) / 40 % 8) as u16)).into_iter().collect();
            sim.tick(&[], &[], &inputs, &mut row);
        }
    }

    fn join_me(sim: &mut Sim) -> u16 {
        let mut row = [0f64; NCOL];
        sim.tick(&[], &[], &[], &mut row);
        sim.tick(&[crate::sim::JoinReq { sheet: Sheet::bench(2, 1, 10), outing: Outing::new(), x: realm_core::FIELD / 2, y: realm_core::FIELD / 2, guild: 0 }], &[], &[], &mut row)[0]
    }

    /// Save, load in a "new process", and the world is the same: same tick, same hash, same bytes, and it goes on the
    /// same tick for tick (the lockstep promise: a resumed server's records are the ones the old one would have sent).
    #[test]
    fn a_saved_world_loads_back_the_same_and_goes_on_the_same() {
        let o = SimOpts { bots: 0, ..opts() };
        let mut a = Sim::new(&o);
        let me = join_me(&mut a);
        run(&mut a, 400, Some(me));
        let bytes = save_bytes(&a, 0xABCD, &[me]);
        let r = load_bytes(&bytes, &o).expect("loads");
        let mut b = r.sim;
        assert_eq!(r.host_rng, 0xABCD);
        assert_eq!(r.orphans, vec![Orphan { id: me, class: a.field.players()[me as usize].class, race: 1 }]);
        assert_eq!(b.field.tick(), a.field.tick());
        assert_eq!(b.field.hash(), a.field.hash());
        assert_eq!(b.field.to_bytes(), a.field.to_bytes());
        assert_eq!(b.ls.inputs, a.ls.inputs);
        for k in 0..300 {
            run(&mut a, 1, Some(me));
            run(&mut b, 1, Some(me));
            assert_eq!(a.field.hash(), b.field.hash(), "diverged {k} ticks after the resume");
        }
        // Saved again from the resumed world: the same bytes as from the one that never stopped.
        assert_eq!(save_bytes(&b, 1, &[me]), save_bytes(&a, 1, &[me]));
    }

    /// With bots: the world and every bot's row come back exactly. (Their next moves can differ from a server that
    /// never stopped: a bot looks at the monster grid, which every step rebuilds and the world does not keep. Their
    /// inputs travel in the tick records like a player's, so every client still agrees with the server.)
    #[test]
    fn bots_come_back_with_their_rng_and_input() {
        let o = opts();
        let mut a = Sim::new(&o);
        let me = join_me(&mut a);
        run(&mut a, 300, Some(me));
        let r = load_bytes(&save_bytes(&a, 0, &[me]), &o).expect("loads");
        assert_eq!(r.sim.field.hash(), a.field.hash());
        assert_eq!(r.sim.rng, a.rng);
        let row = |b: &Bot| (b.id, b.rally, b.rides, b.input, b.rng);
        assert_eq!(r.sim.bots.iter().map(row).collect::<Vec<_>>(), a.bots.iter().map(row).collect::<Vec<_>>());
        assert_eq!(a.bots.len(), 24);
        // The resumed server keeps going and joins no second crowd of bots (they join at tick 0 only).
        let mut b = r.sim;
        run(&mut b, 40, Some(me));
        assert_eq!(b.field.player_count(), a.field.player_count());
    }

    #[test]
    fn another_build_field_or_a_broken_file_starts_fresh_with_a_reason() {
        let o = opts();
        let mut a = Sim::new(&o);
        run(&mut a, 5, None);
        let good = save_bytes(&a, 0, &[]);
        let mut old = good.clone();
        old[8..12].copy_from_slice(&(STATE_VERSION - 1).to_le_bytes());
        let why = load_bytes(&old, &o).err().expect("old version refused");
        assert!(why.contains("state version"), "{why}");
        let why = load_bytes(&good, &SimOpts { field: 1, ..o.clone() }).err().expect("other field refused");
        assert!(why.contains("field 0"), "{why}");
        assert!(load_bytes(&good[..good.len() - 9], &o).is_err());
        assert!(load_bytes(b"junk", &o).is_err());
        // A flipped byte in a monster's row reads back but hashes differently: refused, never a silent other world.
        let mut flipped = good.clone();
        let at = good.len() - 40;
        flipped[at] ^= 0x5A;
        assert!(load_bytes(&flipped, &o).is_err());
    }

    #[test]
    fn a_hello_takes_back_the_hero_of_its_class_and_race_first() {
        let mut w = vec![Orphan { id: 3, class: 2, race: 0 }, Orphan { id: 5, class: 4 | 8, race: 2 }];
        assert_eq!(claim(&mut w, 3, 2), Some(5));
        assert_eq!(claim(&mut w, 0, 4), Some(3));
        assert_eq!(claim(&mut w, 0, 0), None);
    }
}
