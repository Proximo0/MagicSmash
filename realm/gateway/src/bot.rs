//! A bot that plays through the wire like a client: gateway login, a hero, the town, a field ticket, the
//! lockstep field (its own copy of the simulation), banking at a waystone, and out again. `realm-soak` and
//! the proof test drive it.

use crate::client::GatewayClient;
use crate::proto::*;
use realm_core::tables::WAYSTONE_PX;
use realm_core::{Field, IN_DIR, IN_INTERACT, SUB};
use realm_server::bots::{dir_toward, Bot};
use realm_server::client::LockstepClient;
use realm_server::lockstep::INPUT_QUEUE_MAX;
use std::net::UdpSocket;
use std::time::{Duration, Instant};

/// What a bot does in a field.
#[derive(Clone, Debug)]
pub struct PlayOpts {
    /// Ticks spent fighting before heading for a waystone.
    pub fight_ticks: u32,
    /// Give up (and just disconnect) after this many ticks.
    pub max_ticks: u32,
    /// Bank at the nearest waystone and leave by it. False: fight until `max_ticks`, then disconnect.
    pub bank: bool,
    /// After the first bank, stay and fight this many more ticks before leaving (0: leave at once).
    pub linger_ticks: u32,
    /// Disconnect abruptly (no BYE) once she has been banked, on the next tick.
    pub drop_after_bank: bool,
    pub seed: u64,
    /// When set, the bot disconnects as soon as it is true (the soak is ending).
    pub stop: Option<std::sync::Arc<std::sync::atomic::AtomicBool>>,
    /// When set, the bot makes it true once she carries both coin and class XP she has not banked (a test that
    /// must catch her with a haul waits on it instead of on the clock).
    pub carrying: Option<std::sync::Arc<std::sync::atomic::AtomicBool>>,
    /// Rules 2: spends of points from her sheet through the gateway, as the sheet over the field does: (ticks in the
    /// field, hero, attribute, points), each once, in order.
    pub spend: Vec<(u32, i64, u8, u16)>,
}

impl Default for PlayOpts {
    fn default() -> Self {
        PlayOpts { fight_ticks: 400, max_ticks: 20 * 240, bank: true, linger_ticks: 0, drop_after_bank: false, seed: 1, stop: None, carrying: None, spend: Vec::new() }
    }
}

/// What one outing came to, as the gateway told the bot (its Outing pushes, summed).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Outcome {
    pub coin: u64,
    pub xp: u64,
    pub levels: u16,
    pub potions: u32,
    /// Why the hero left (the Outing push's code), 255 if she was still there when the bot stopped.
    pub left: u8,
    pub ticks: u32,
    pub banked: bool,
    pub joined: bool,
    /// Times her copy closed and she was moved to another.
    pub moves: u32,
    /// Of those, the moves whose Moved push brought a key unlike the one she had (each admission has its own).
    pub fresh_keys: u32,
    /// Datagrams the client could not use and ticks whose state hash differed (summed over her copies).
    pub bad_datagrams: u64,
    pub hash_bad: u64,
    /// The gateway's answers to `PlayOpts::spend`, and the points her own copy of the field saw her spend.
    pub spend_resp: Vec<Resp>,
    pub spent_seen: u16,
}

fn nearest_waystone(f: &Field, x: i32, y: i32) -> (i32, i32) {
    let t = f.terrain();
    t.waystones.iter().copied().min_by_key(|&(wx, wy)| (wx as i64 - x as i64).pow(2) + (wy as i64 - y as i64).pow(2)).unwrap_or(t.gate)
}

/// Plays one outing with a ticket the gateway gave. `gw` is the same connection that asked for the ticket (its
/// Outing pushes are read here).
pub fn play_field(gw: &mut GatewayClient, host: &str, port: u16, ticket: u64, key: realm_server::TicketKey, opts: &PlayOpts) -> Result<Outcome, String> {
    let host = if host.is_empty() { gw.peer_ip.clone() } else { host.to_string() };
    let open = |port: u16| -> Result<UdpSocket, String> {
        let sock = UdpSocket::bind("0.0.0.0:0").map_err(|e| e.to_string())?;
        sock.connect((host.as_str(), port)).map_err(|e| e.to_string())?;
        sock.set_nonblocking(true).map_err(|e| e.to_string())?;
        Ok(sock)
    };
    let mut sock = open(port)?;
    let mut c = LockstepClient::with_ticket(ticket, key, 1);
    let (mut moves, mut fresh_keys, mut key_now) = (0u32, 0u32, key);
    let mut out = Outcome { left: 255, ..Outcome::default() };
    let mut bot: Option<Bot> = None;
    let start = Instant::now();
    let period = Duration::from_millis(50);
    let mut next = start;
    let mut buf = [0u8; 2048];
    let (mut joined_at, mut banked_at, mut last_pos, mut still, mut wiggle) = (0u32, None::<u32>, (0, 0), 0u32, 0u32);
    let mut round = 0u64;
    let mut held_since: Option<u32> = None;
    // Her points as she joined (the spend's effect is read against them).
    let mut spend_base: Option<u16> = None;
    // Host ticks between two of her rounds (the most seen): how far one input can carry her (see `approach`).
    let (mut round_tick, mut gap) = (None::<u32>, 1u32);
    // A host that stops sending ticks (gone without a word) ends the outing instead of hanging here.
    let (mut seen_tick, mut seen_at) = (u32::MAX, Instant::now());
    let result = loop {
        let now = Instant::now();
        if now < next {
            std::thread::sleep((next - now).min(Duration::from_millis(5)));
            continue;
        }
        next += period;
        round += 1;
        if !c.welcomed() && round % 20 == 1 {
            let _ = sock.send(&c.hello());
        }
        drain(&sock, &mut buf, period, |b| c.receive(b));
        c.apply();
        let mut word = 0u16;
        // Some(n): walk `word` for n ticks, then stand (a bounded walk near the stone).
        let mut steps: Option<u32> = None;
        let mut go: Option<(u16, realm_server::TicketKey)> = None;
        if let (Some(f), Some(id)) = (c.field(), c.hero()) {
            let tick = f.tick();
            if let Some(t0) = round_tick {
                gap = gap.max(tick.saturating_sub(t0)).min(GAP_MAX);
            }
            round_tick = Some(tick);
            if tick != seen_tick {
                (seen_tick, seen_at) = (tick, Instant::now());
            } else if gw.pushes.iter().any(|r| matches!(r, Resp::Outing { left, .. } if *left != 255)) {
                // The gateway ended her outing (the host dropped her, or her copy died): what she has is told below.
                break Ok(());
            } else if seen_at.elapsed() > STALL && !gw.pushes.iter().any(|r| moved_port(r, ticket).is_some()) {
                break Err(format!("the field stopped at tick {tick} (moves {moves}, joined {}, port {}, {:?})", out.joined, sock.peer_addr().map_or(0, |a| a.port()), c.stats));
            }
            if !out.joined && c.hero_player().is_some() {
                out.joined = true;
                joined_at = tick;
                bot = Some(Bot::new(id, false, opts.seed));
            }
            match c.hero_player() {
                Some(p) => {
                    if let Some(flag) = opts.carrying.as_ref() {
                        flag.store(p.coin > 0 && p.class_xp > 0 && p.downed == 0, std::sync::atomic::Ordering::Relaxed);
                    }
                    let age = tick - joined_at;
                    out.ticks = age;
                    let points: u16 = p.sheet.points.iter().sum();
                    let first_points = *spend_base.get_or_insert(points);
                    out.spent_seen = points.saturating_sub(first_points);
                    if let Some(&(_, hero, stat, n)) = opts.spend.get(out.spend_resp.len()).filter(|s| age >= s.0) {
                        out.spend_resp.push(gw.call(Req::SpendPoint { hero, stat, n }).map_err(|e| e.to_string())?);
                    }
                    let go_bank = opts.bank && (age >= opts.fight_ticks || banked_at.is_some());
                    if go_bank {
                        let (wx, wy) = nearest_waystone(f, p.x, p.y);
                        let (dx, dy) = (wx - p.x, wy - p.y);
                        let near = (dx as i64).pow(2) + (dy as i64).pow(2) <= ((WAYSTONE_PX - 12) as i64 * SUB as i64).pow(2);
                        if let Some(b) = banked_at {
                            // Lingering after the bank: fight on, then hold interact again to leave.
                            if tick - b < opts.linger_ticks {
                                if let Some(bt) = bot.as_mut() {
                                    bt.decide(f);
                                    word = bt.input;
                                }
                            } else {
                                (word, steps) = if near { (hold(&mut bot, f), None) } else { approach(f, id, (p.x, p.y), (wx, wy), gap) };
                            }
                        } else if near {
                            word = hold(&mut bot, f);
                            held_since.get_or_insert(tick);
                        } else {
                            (word, steps) = approach(f, id, (p.x, p.y), (wx, wy), gap);
                            if (p.x, p.y) == last_pos {
                                still += 1;
                            } else {
                                still = 0;
                            }
                            if still > 30 {
                                wiggle = 20;
                                still = 0;
                            }
                            if wiggle > 0 {
                                wiggle -= 1;
                                (word, steps) = (((tick / 5) % 8 + 1) as u16, None);
                            }
                        }
                        last_pos = (p.x, p.y);
                        if banked_at.is_none() && p.banked {
                            banked_at = Some(tick);
                        }
                    } else if f.terrain().neutral(p.x, p.y) {
                        // Nothing is struck from a quiet zone or its neutral ring: walk out of it first, away from
                        // the gate (away from the zone's centre would walk the entrance's out through the gate),
                        // a wall in the way met by the wiggle below.
                        let g = f.terrain().gate;
                        let (dx, dy) = (p.x - g.0, p.y - g.1);
                        word = dir_toward(if (dx, dy) == (0, 0) { 0 } else { dx }, if (dx, dy) == (0, 0) { -1 } else { dy }) as u16;
                        if (p.x, p.y) == last_pos {
                            still += 1;
                        } else {
                            still = 0;
                        }
                        if still > 30 {
                            wiggle = 20;
                            still = 0;
                        }
                        if wiggle > 0 {
                            wiggle -= 1;
                            word = ((tick / 5) % 8 + 1) as u16;
                        }
                        last_pos = (p.x, p.y);
                    } else if let Some(bt) = bot.as_mut() {
                        bt.decide(f);
                        word = bt.input;
                    }
                    if opts.drop_after_bank && p.banked {
                        break Ok(());
                    }
                }
                None if out.joined => {
                    // She is gone from the field: through the gate or a waystone, or her copy is closing and she
                    // is moved to another (the gateway says where: HELLO there with the same ticket).
                    match wait_moved(gw, ticket)? {
                        Some(p) => go = Some(p),
                        None => break Ok(()),
                    }
                }
                None => {}
            }
            if age_over(tick, joined_at, out.joined, opts.max_ticks) {
                break Ok(());
            }
        }
        if c.welcomed() {
            for _ in 0..steps.unwrap_or(0) {
                let _ = sock.send(&c.input_word(word));
            }
            let last = if steps.is_some() { word & !IN_DIR } else { word };
            let _ = sock.send(&c.input_word(last));
        }
        if opts.stop.as_ref().is_some_and(|s| s.load(std::sync::atomic::Ordering::Relaxed)) {
            break Ok(());
        }
        if round > 20 * 60 && !out.joined {
            break Err("never joined the field".to_string());
        }
        let _ = gw.poll(Duration::from_millis(0));
        // The Moved push can come before the last ticks of the old copy do (or instead of them, when it closes at
        // once): she is out of it either way.
        if go.is_none() {
            if let Some(i) = gw.pushes.iter().position(|r| moved_port(r, ticket).is_some()) {
                go = gw.pushes.remove(i).and_then(|r| moved_port(&r, ticket));
            }
        }
        if let Some((p, new_key)) = go {
            let _ = sock.send(&c.bye());
            out.bad_datagrams += c.stats.bad_datagrams;
            out.hash_bad += c.stats.hash_bad;
            sock = open(p)?;
            // The new copy admits her with a fresh key (from the Moved push, over TLS).
            fresh_keys += (new_key != key_now) as u32;
            key_now = new_key;
            c = LockstepClient::with_ticket(ticket, new_key, 1);
            seen_at = Instant::now();
            out.joined = false;
            bot = None;
            moves += 1;
            round = 0;
            round_tick = None;
        }
    };
    let abrupt = opts.drop_after_bank && out.joined;
    if !abrupt {
        let _ = sock.send(&c.bye());
    }
    drop(sock);
    out.bad_datagrams += c.stats.bad_datagrams;
    out.hash_bad += c.stats.hash_bad;
    out.moves = moves;
    out.fresh_keys = fresh_keys;
    result?;
    // The result of the outing arrives from the gateway once the store has it.
    let wait = if abrupt { Duration::from_secs(12) } else { Duration::from_secs(8) };
    let end = Instant::now() + wait;
    loop {
        let mut done = false;
        while let Some(i) = gw.pushes.iter().position(|r| matches!(r, Resp::Outing { .. })) {
            if let Some(Resp::Outing { coin, xp, levels, potions, left, .. }) = gw.pushes.remove(i) {
                out.coin = coin;
                out.xp = xp;
                out.levels = levels;
                out.potions = potions;
                out.left = left;
                out.banked |= coin > 0 || banked_at.is_some();
                done |= left != 255;
            }
        }
        if done || Instant::now() > end {
            break;
        }
        gw.poll(Duration::from_millis(100)).map_err(|e| e.to_string())?;
    }
    Ok(out)
}

/// Reads what has arrived, for at most `budget`; the rest waits in the socket for the next round. Unbounded, the
/// read never ends while datagrams come faster than a starved bot takes them: a host that has heard no
/// acknowledgement sends her whole state again, `STATE_PARTS_PER_TICK` parts a tick until she acknowledges, and her
/// acknowledgement rides on the input she would send after this read. The host heard nothing for `host::TIMEOUT`
/// and dropped her as a disconnect (the station's `left: 2` after a move). Returns the datagrams read.
fn drain(sock: &UdpSocket, buf: &mut [u8], budget: Duration, mut take: impl FnMut(&[u8])) -> usize {
    let end = Instant::now() + budget;
    let mut n = 0;
    while let Ok(len) = sock.recv(buf) {
        take(&buf[..len]);
        n += 1;
        if Instant::now() >= end {
            break;
        }
    }
    n
}

/// Standing at a waystone holding interact: any hit breaks the hold, so she fights where she stands (skills and
/// potions from the bot's own choice, no walking).
fn hold(bot: &mut Option<Bot>, f: &Field) -> u16 {
    match bot.as_mut() {
        Some(b) => {
            b.decide(f);
            // Her skills fire while she holds, but not one that dashes her off the stone (a knight's CHARGE is her
            // first skill from level 10): moving breaks the hold.
            let h = &f.heroes()[b.id as usize];
            let mut w = (b.input & !(realm_core::IN_DIR | realm_core::IN_SKILL1 | realm_core::IN_SKILL2)) | IN_INTERACT;
            for (slot, bit) in [(0, realm_core::IN_SKILL1), (1, realm_core::IN_SKILL2)] {
                if h.skill(slot).is_some_and(|s| !matches!(realm_core::tables::SKILLS[s as usize].act, realm_core::tables::Act::Dash { .. })) {
                    w |= bit;
                }
            }
            w
        }
        None => IN_INTERACT,
    }
}

/// The most host ticks between two rounds `approach` plans for (a stall longer than this is a stall).
const GAP_MAX: u32 = 400;

/// Walking to the stone at `(wx, wy)` from `(x, y)`: the direction word, and None to walk on, or Some(n) to walk n
/// ticks and then stand. The host repeats her last input until her next arrives, up to `gap` host ticks later; a
/// host that runs many ticks for each of her inputs (a fast test host, or a bot the box starves) would carry her
/// through the stone's ring and out again, round after round. Within two rounds' walk of the ring she sends a
/// bounded walk instead (the host queues `INPUT_QUEUE_MAX` inputs: two steps, then a stand), so she arrives
/// however few inputs reach the host.
fn approach(f: &Field, id: u16, (x, y): (i32, i32), (wx, wy): (i32, i32), gap: u32) -> (u16, Option<u32>) {
    let dir = dir_toward(wx - x, wy - y) as u16;
    let (nx, ny) = f.walk(id, x, y, dir);
    let len = |dx: i32, dy: i32| ((dx as i64).pow(2) + (dy as i64).pow(2)).isqrt();
    let step = len(nx - x, ny - y).max(1);
    let left = len(wx - x, wy - y) - (WAYSTONE_PX - 12) as i64 * SUB as i64;
    if left > step * 2 * gap as i64 {
        return (dir, None);
    }
    let most = INPUT_QUEUE_MAX as i64 - 1;
    (dir, Some(((left + step - 1) / step).clamp(1, most) as u32))
}

/// A `Moved` push for this ticket, waiting a little for it: the new copy's port and key.
fn wait_moved(gw: &mut GatewayClient, ticket: u64) -> Result<Option<(u16, realm_server::TicketKey)>, String> {
    gw.wait_push(Duration::from_millis(1_500), |r| moved_port(r, ticket)).map_err(|e| e.to_string())
}

fn moved_port(r: &Resp, ticket: u64) -> Option<(u16, realm_server::TicketKey)> {
    match r {
        Resp::WorldPush(crate::world::wire::WResp::Moved { ticket: t, port, key, .. }) if *t == ticket => Some((*port, *key)),
        _ => None,
    }
}

/// How long a field may go without a tick before the bot gives up on it.
const STALL: Duration = Duration::from_secs(15);

fn age_over(tick: u32, joined_at: u32, joined: bool, max: u32) -> bool {
    joined && tick - joined_at > max
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicBool, Ordering};
    use std::sync::Arc;

    #[test]
    fn a_bot_flooded_faster_than_it_reads_still_gets_to_send_its_input() {
        // A host sending her state over and over (no acknowledgement yet) to a bot that takes a millisecond a
        // datagram: the read must give the round back, so the input that acknowledges goes out.
        let bot = UdpSocket::bind("127.0.0.1:0").unwrap();
        bot.set_nonblocking(true).unwrap();
        let to = bot.local_addr().unwrap();
        let stop = Arc::new(AtomicBool::new(false));
        let s = stop.clone();
        let flood = std::thread::spawn(move || {
            let host = UdpSocket::bind("127.0.0.1:0").unwrap();
            let end = Instant::now() + Duration::from_secs(20);
            while !s.load(Ordering::Relaxed) && Instant::now() < end {
                let _ = host.send_to(&[7u8; 600], to);
            }
        });
        // A whole-datagram buffer: on Windows a peek into a smaller one is an error (WSAEMSGSIZE) for ever.
        let mut buf = [0u8; 2048];
        while bot.peek(&mut buf).is_err() {
            std::thread::sleep(Duration::from_millis(1));
        }
        let t0 = Instant::now();
        let n = drain(&bot, &mut buf, Duration::from_millis(50), |_| std::thread::sleep(Duration::from_millis(1)));
        let took = t0.elapsed();
        stop.store(true, Ordering::Relaxed);
        flood.join().unwrap();
        assert!(n >= 1, "she read what came");
        assert!(took < Duration::from_secs(3), "the read gave the round back after {took:?} ({n} datagrams)");
    }
}
