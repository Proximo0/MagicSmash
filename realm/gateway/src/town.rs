//! Town rooms. A room holds at most `ROOM_MAX` heroes; the next arrival opens another. Heroes walk with the
//! field's directions at the field's speed; the server sends every member a snapshot 10 times a second
//! (`TownSnapshot`: id, x, y in whole px, direction) and each arrival, departure and chat line as it happens.
//! Houses, stations and the plaza (H1, C2) build on this: a room is a flat square of `TOWN_PX` px for now.

use crate::proto::{resp_frame, Member, Resp, TownSnapshot};
use realm_core::{DIAG_DEN, DIAG_NUM, DIRS, HERO_STEP, SUB};
use std::collections::BTreeMap;
use std::sync::mpsc::Sender;
use std::sync::Mutex;

/// Heroes in one room.
pub const ROOM_MAX: usize = 100;
/// A room's side in px.
pub const TOWN_PX: u16 = 4096;
/// Snapshots a second; a room step moves a hero this many field ticks' worth.
pub const STEP_HZ: u32 = 10;
pub const TICKS_PER_STEP: i32 = realm_core::TICK_HZ as i32 / STEP_HZ as i32;
/// A chat line is at most this many characters.
pub const CHAT_MAX: usize = 200;
/// A member may send this many lines in a burst, and earns one back every `CHAT_REFILL_STEPS` steps (1 s).
pub const CHAT_BURST: u32 = 5;
pub const CHAT_REFILL_STEPS: u32 = STEP_HZ;
/// Who stands in the middle of the square when they arrive: a scatter of this many px each way.
pub const ARRIVE_SCATTER_PX: i32 = 200;
/// The plaza is the first town's village, and its arrivals stand on the green before the great hall: (x, y, the
/// scatter each way along x, along y), in px. The village's plan is the client's (tools/town/plan.py `ARRIVE`):
/// change both together. The two spans (141 and 69 px) share no period under 3,243 ids, so a full room's
/// arrivals all stand on spots of their own.
pub const PLAZA_ARRIVE: (i32, i32, i32, i32) = (2048, 2068, 70, 34);

/// Where member `id` of a room of `place` arrives, in px: scattered by her id round the place's arrival point.
/// In the plaza the first into a room (id 0: a lone new player) stands in the middle of the patch, before the
/// great hall's fire; the other places scatter as they always did.
pub fn arrival(place: u64, id: u16) -> (i32, i32) {
    let i = id as i32;
    if place == 0 {
        let (cx, cy, sx, sy) = PLAZA_ARRIVE;
        return (cx + (i * 7919 + sx) % (2 * sx + 1) - sx, cy + (i * 104729 + sy) % (2 * sy + 1) - sy);
    }
    if let Some((cx, cy, sx, sy)) = crate::homes::place::arrive_of((place >> 32) as u8) {
        return (cx + (i * 7919 + sx) % (2 * sx + 1) - sx, cy + (i * 104729 + sy) % (2 * sy + 1) - sy);
    }
    let (mid, sc) = (TOWN_PX as i32 / 2, ARRIVE_SCATTER_PX);
    (mid + i * 7919 % (2 * sc + 1) - sc, mid + i * 104729 % (2 * sc + 1) - sc)
}

#[derive(Debug, PartialEq, Eq)]
pub enum ChatError {
    SlowDown,
    Empty,
}

struct Mem {
    info: Member,
    x: i32,
    y: i32,
    dir: u8,
    out: Sender<Vec<u8>>,
    tokens: u32,
    /// Her mount and pet from the stable (0 none), and whether she rides: on foot, summoning (with the steps
    /// left) or in the saddle, the core's ride states (`realm_core::ride`).
    mount: u8,
    pet: u8,
    ride: u16,
    wait: u16,
    /// Percent of the field's walk (`Sheet::walk_pct`): 100, more with a test server's WALK FAST.
    walk_pct: u16,
}

/// Set in a snapshot's mount byte while her mount is coming.
pub const SUMMONING_BIT: u16 = 0x80;

/// A snapshot's beasts word: the mount she shows (0 on foot; `SUMMONING_BIT` while it comes) and her pet.
pub fn beasts_word(mount: u8, pet: u8, ride: u16) -> u16 {
    use realm_core::ride::{RIDING, SUMMONING};
    let shown = match ride {
        RIDING => mount as u16,
        SUMMONING => mount as u16 | SUMMONING_BIT,
        _ => 0,
    };
    shown | (pet as u16) << 8
}

struct Room {
    id: u32,
    /// Which place this room is (`homes::place::key`); 0 is the plaza, where every hero arrives.
    place: u64,
    next: u16,
    members: BTreeMap<u16, Mem>,
}

#[derive(Default)]
struct Inner {
    rooms: Vec<Room>,
    next_room: u32,
    tick: u32,
}

#[derive(Default)]
pub struct Towns {
    inner: Mutex<Inner>,
}

/// A line cleaned for the room: control characters dropped, at most `CHAT_MAX` characters.
pub fn clean_chat(text: &str) -> String {
    text.chars().filter(|c| !c.is_control()).take(CHAT_MAX).collect::<String>().trim().to_string()
}

impl Towns {
    /// Puts a hero in the first room with space. Returns (room id, her member id, the members now, including her).
    pub fn enter(&self, info: Member, out: Sender<Vec<u8>>) -> (u32, u16, Vec<Member>) {
        self.enter_at(0, ROOM_MAX, true, info, out).expect("the plaza overflows into new rooms")
    }

    /// Puts a hero in a room of the place `place` with fewer than `cap` heroes; with `overflow` a new room opens when
    /// all are full (else None: the place is full). Rooms of different places never mix.
    pub fn enter_at(&self, place: u64, cap: usize, overflow: bool, mut info: Member, out: Sender<Vec<u8>>) -> Option<(u32, u16, Vec<Member>)> {
        let mut g = self.inner.lock().unwrap();
        let at = match g.rooms.iter().position(|r| r.place == place && r.members.len() < cap) {
            Some(i) => i,
            None => {
                if !overflow && g.rooms.iter().any(|r| r.place == place) {
                    return None;
                }
                g.next_room += 1;
                let id = g.next_room;
                g.rooms.push(Room { id, place, next: 0, members: BTreeMap::new() });
                g.rooms.len() - 1
            }
        };
        let room = &mut g.rooms[at];
        // The lowest id not in use, so ids stay small.
        let id = (0..=u16::MAX).find(|i| !room.members.contains_key(i)).unwrap_or(0);
        room.next = room.next.max(id + 1);
        info.id = id;
        let (ax, ay) = arrival(place, id);
        let (x, y) = (ax * SUB, ay * SUB);
        let arrive = resp_frame(0, &Resp::Arrive(info.clone()));
        for m in room.members.values() {
            let _ = m.out.send(arrive.clone());
        }
        room.members.insert(id, Mem { info, x, y, dir: 0, out, tokens: CHAT_BURST, mount: 0, pet: 0, ride: 0, wait: 0, walk_pct: realm_core::tables::WALK_PCT_NORMAL });
        let members = room.members.values().map(|m| m.info.clone()).collect();
        Some((room.id, id, members))
    }

    /// Where a member stands, in whole px, and which place her room is.
    pub fn position(&self, room: u32, id: u16) -> Option<(u16, u16, u64)> {
        let g = self.inner.lock().unwrap();
        let r = g.rooms.iter().find(|r| r.id == room)?;
        let m = r.members.get(&id)?;
        Some(((m.x / SUB) as u16, (m.y / SUB) as u16, r.place))
    }

    /// Members of a room (for a place's own pushes).
    pub fn members_of(&self, room: u32) -> Vec<Member> {
        let g = self.inner.lock().unwrap();
        g.rooms.iter().find(|r| r.id == room).map(|r| r.members.values().map(|m| m.info.clone()).collect()).unwrap_or_default()
    }

    /// Sends a frame to everyone in a room.
    pub fn broadcast(&self, room: u32, frame: &[u8]) {
        let g = self.inner.lock().unwrap();
        if let Some(r) = g.rooms.iter().find(|r| r.id == room) {
            for m in r.members.values() {
                let _ = m.out.send(frame.to_vec());
            }
        }
    }

    pub fn leave(&self, room: u32, id: u16) {
        let mut g = self.inner.lock().unwrap();
        if let Some(r) = g.rooms.iter_mut().find(|r| r.id == room) {
            if r.members.remove(&id).is_some() {
                let f = resp_frame(0, &Resp::Depart(id));
                for m in r.members.values() {
                    let _ = m.out.send(f.clone());
                }
            }
        }
        // A room nobody is in goes, unless it is the only one.
        if g.rooms.len() > 1 {
            g.rooms.retain(|r| !r.members.is_empty());
        }
    }

    pub fn input(&self, room: u32, id: u16, dir: u8) {
        let mut g = self.inner.lock().unwrap();
        if let Some(m) = g.rooms.iter_mut().find(|r| r.id == room).and_then(|r| r.members.get_mut(&id)) {
            m.dir = dir.min(8);
        }
    }

    /// Her mount and pet from the stable (at each entry, and when she chooses again): a changed mount gets her down.
    pub fn set_beasts(&self, room: u32, id: u16, mount: u8, pet: u8) {
        let mut g = self.inner.lock().unwrap();
        if let Some(m) = g.rooms.iter_mut().find(|r| r.id == room).and_then(|r| r.members.get_mut(&id)) {
            if m.mount != mount {
                m.ride = realm_core::ride::ON_FOOT;
            }
            (m.mount, m.pet) = (mount, pet);
        }
    }

    /// The ride button in town: summon her mount (`TOWN_SUMMON_STEPS` standing still) or get down. False when she
    /// has no mount.
    pub fn ride(&self, room: u32, id: u16) -> bool {
        use realm_core::ride::{ON_FOOT, SUMMONING};
        let mut g = self.inner.lock().unwrap();
        let Some(m) = g.rooms.iter_mut().find(|r| r.id == room).and_then(|r| r.members.get_mut(&id)) else { return false };
        if realm_core::tables::mount_row(m.mount).is_none() {
            return false;
        }
        if m.ride == ON_FOOT {
            (m.ride, m.wait) = (SUMMONING, realm_core::tables::TOWN_SUMMON_STEPS);
        } else {
            m.ride = ON_FOOT;
        }
        true
    }

    /// A member's walk in percent (WALK FAST; `Gateway::walk_pct`), held to `WALK_PCT_NORMAL..=WALK_PCT_MAX`.
    pub fn set_walk(&self, room: u32, id: u16, pct: u16) {
        use realm_core::tables::{WALK_PCT_MAX, WALK_PCT_NORMAL};
        let mut g = self.inner.lock().unwrap();
        if let Some(m) = g.rooms.iter_mut().find(|r| r.id == room).and_then(|r| r.members.get_mut(&id)) {
            m.walk_pct = pct.clamp(WALK_PCT_NORMAL, WALK_PCT_MAX);
        }
    }

    pub fn chat(&self, room: u32, id: u16, text: &str) -> Result<(), ChatError> {
        let text = clean_chat(text);
        if text.is_empty() {
            return Err(ChatError::Empty);
        }
        let mut g = self.inner.lock().unwrap();
        let Some(r) = g.rooms.iter_mut().find(|r| r.id == room) else { return Err(ChatError::Empty) };
        let Some(m) = r.members.get_mut(&id) else { return Err(ChatError::Empty) };
        if m.tokens == 0 {
            return Err(ChatError::SlowDown);
        }
        m.tokens -= 1;
        let f = resp_frame(0, &Resp::Chat { from: id, name: m.info.name.clone(), text });
        for m in r.members.values() {
            let _ = m.out.send(f.clone());
        }
        Ok(())
    }

    /// One step (a tenth of a second): walks every member and sends each room's snapshot.
    pub fn step(&self) {
        let mut g = self.inner.lock().unwrap();
        g.tick += 1;
        let tick = g.tick;
        let lim = TOWN_PX as i32 * SUB - 1;
        for r in g.rooms.iter_mut() {
            let mut snap = TownSnapshot { tick, at: Vec::with_capacity(r.members.len()) };
            for (&id, m) in r.members.iter_mut() {
                use realm_core::ride::{ON_FOOT, RIDING, SUMMONING};
                // Her mount: a summon stops if she walks and ends in the saddle when its steps are done.
                if m.ride == SUMMONING {
                    m.wait = m.wait.saturating_sub(1);
                    m.ride = if m.dir != 0 { ON_FOOT } else if m.wait == 0 { RIDING } else { SUMMONING };
                }
                let (ux, uy) = DIRS[m.dir as usize];
                let ride_pct = if m.ride == RIDING { realm_core::tables::mount_speed_pct(m.mount) } else { 0 };
                let s = HERO_STEP * TICKS_PER_STEP * (100 + ride_pct) / 100 * m.walk_pct as i32 / 100;
                let s = if ux != 0 && uy != 0 { s * DIAG_NUM / DIAG_DEN } else { s };
                m.x = (m.x + ux * s).clamp(0, lim);
                m.y = (m.y + uy * s).clamp(0, lim);
                if tick % CHAT_REFILL_STEPS == 0 && m.tokens < CHAT_BURST {
                    m.tokens += 1;
                }
                snap.at.push((id, (m.x / SUB) as u16, (m.y / SUB) as u16, m.dir, beasts_word(m.mount, m.pet, m.ride)));
            }
            if r.members.is_empty() {
                continue;
            }
            let f = resp_frame(0, &Resp::Snapshot(snap));
            for m in r.members.values() {
                let _ = m.out.send(f.clone());
            }
        }
    }

    /// Heroes in all rooms.
    pub fn population(&self) -> usize {
        self.inner.lock().unwrap().rooms.iter().map(|r| r.members.len()).sum()
    }

    pub fn rooms(&self) -> usize {
        self.inner.lock().unwrap().rooms.len()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::proto::read_frame;
    use std::sync::mpsc::{channel, Receiver};

    fn member(name: &str) -> Member {
        Member { id: 0, name: name.into(), class: 1, race: 0, level: 5, look: 0, wears: 0 }
    }

    fn drain(rx: &Receiver<Vec<u8>>) -> Vec<Resp> {
        rx.try_iter()
            .map(|f| {
                let (t, _, b) = read_frame(&mut &f[..]).unwrap().unwrap();
                Resp::decode(t, &b).unwrap()
            })
            .collect()
    }

    #[test]
    fn a_room_fills_then_another_opens_and_chat_stays_in_the_room() {
        let towns = Towns::default();
        let mut rxs = Vec::new();
        let mut seats = Vec::new();
        for k in 0..ROOM_MAX + 3 {
            let (tx, rx) = channel();
            let (room, id, _) = towns.enter(member(&format!("h{k}")), tx);
            seats.push((room, id));
            rxs.push(rx);
        }
        assert_eq!(towns.rooms(), 2);
        assert_eq!(seats[0].0, 1);
        assert_eq!(seats[ROOM_MAX].0, 2);
        assert_eq!(towns.population(), ROOM_MAX + 3);
        for rx in &rxs {
            drain(rx);
        }
        towns.chat(seats[0].0, seats[0].1, "  hello\u{7} town ").unwrap();
        let first = drain(&rxs[0]);
        assert_eq!(first, vec![Resp::Chat { from: seats[0].1, name: "h0".into(), text: "hello town".into() }]);
        assert_eq!(drain(&rxs[ROOM_MAX]), vec![], "another room hears nothing");
        // A burst of five, then slow down, then a second later one more.
        for _ in 0..CHAT_BURST - 1 {
            towns.chat(seats[0].0, seats[0].1, "x").unwrap();
        }
        assert_eq!(towns.chat(seats[0].0, seats[0].1, "x"), Err(ChatError::SlowDown));
        for _ in 0..CHAT_REFILL_STEPS {
            towns.step();
        }
        towns.chat(seats[0].0, seats[0].1, "x").unwrap();
        assert_eq!(towns.chat(seats[0].0, seats[0].1, "   "), Err(ChatError::Empty));
    }

    #[test]
    fn heroes_walk_at_the_fields_speed_and_the_snapshot_says_where() {
        let towns = Towns::default();
        let (tx, rx) = channel();
        let (room, me, members) = towns.enter(member("walker"), tx);
        assert_eq!(members.len(), 1);
        drain(&rx);
        towns.step();
        let at = |rx: &Receiver<Vec<u8>>| match drain(rx).pop() {
            Some(Resp::Snapshot(s)) => s.at[0],
            other => panic!("{other:?}"),
        };
        let (_, x0, y0, _, _) = at(&rx);
        towns.input(room, me, 1);
        for _ in 0..STEP_HZ {
            towns.step();
        }
        let (_, x1, y1, d, _) = at(&rx);
        // One second east is the hero's 60 px.
        assert_eq!((x1 as i32 - x0 as i32, y1, d), (60, y0, 1));
        // A test server's WALK FAST: four times as far a second; a wild number is held to the most a sheet says.
        towns.set_walk(room, me, realm_core::tables::WALK_FAST_PCT);
        for _ in 0..STEP_HZ {
            towns.step();
        }
        let (_, xf, _, _, _) = at(&rx);
        assert_eq!(xf as i32 - x1 as i32, 240);
        towns.set_walk(room, me, u16::MAX);
        for _ in 0..STEP_HZ {
            towns.step();
        }
        let (_, xm, _, _, _) = at(&rx);
        assert_eq!(xm as i32 - xf as i32, 60 * realm_core::tables::WALK_PCT_MAX as i32 / 100);
        // Walls: a long walk stops at the edge.
        for _ in 0..STEP_HZ * 120 {
            towns.step();
        }
        let (_, x2, _, _, _) = at(&rx);
        assert_eq!(x2, TOWN_PX - 1);
        towns.leave(room, me);
        assert_eq!(towns.population(), 0);
    }

    #[test]
    fn a_mount_comes_standing_still_and_carries_her_faster_and_the_snapshot_shows_it() {
        use realm_core::tables::{mount_speed_pct, TOWN_SUMMON_STEPS};
        let towns = Towns::default();
        let (tx, rx) = channel();
        let (room, me, _) = towns.enter(member("rider"), tx);
        assert!(!towns.ride(room, me), "no mount, no ride");
        towns.set_beasts(room, me, 4, 2);
        let at = |rx: &Receiver<Vec<u8>>| match drain(rx).pop() {
            Some(Resp::Snapshot(s)) => s.at[0],
            other => panic!("{other:?}"),
        };
        towns.step();
        assert_eq!(at(&rx).4, 2 << 8, "on foot: only her pet shows");
        assert!(towns.ride(room, me));
        towns.step();
        assert_eq!(at(&rx).4, 2 << 8 | 4 | SUMMONING_BIT, "the mount is coming");
        towns.input(room, me, 1);
        towns.step();
        assert_eq!(at(&rx).4, 2 << 8, "walking stops the summon");
        towns.input(room, me, 0);
        assert!(towns.ride(room, me));
        for _ in 0..TOWN_SUMMON_STEPS {
            towns.step();
        }
        let (_, x0, _, _, b) = at(&rx);
        assert_eq!(b, 2 << 8 | 4, "in the saddle");
        towns.input(room, me, 1);
        for _ in 0..STEP_HZ {
            towns.step();
        }
        let (_, x1, _, _, _) = at(&rx);
        assert!((x1 as i32 - x0 as i32 - 60 * (100 + mount_speed_pct(4)) / 100).abs() <= 1, "a second east at the mount's speed");
        towns.set_beasts(room, me, 1, 2);
        towns.step();
        assert_eq!(at(&rx).4, 2 << 8, "another mount chosen: she is down");
    }

    #[test]
    fn arrivals_stand_on_the_plazas_green_and_inside_the_other_places_doors() {
        let mut spots = std::collections::HashSet::new();
        for id in 0..ROOM_MAX as u16 {
            let (x, y) = arrival(0, id);
            assert!((x - PLAZA_ARRIVE.0).abs() <= PLAZA_ARRIVE.2 && (y - PLAZA_ARRIVE.1).abs() <= PLAZA_ARRIVE.3, "the plaza: {x},{y}");
            assert!(spots.insert((x, y)), "two of a full room arrive on one spot: {x},{y}");
            let (x, y) = arrival(2 << 32, id);
            assert!((x - 2048).abs() <= 40 && (y - 2170).abs() <= 12, "the market square, inside its gate: {x},{y}");
            let (x, y) = arrival(5 << 32 | 3, id);
            assert!((x - 1440).abs() <= 24 && (y - 2170).abs() <= 10, "a street, inside its gate at the plaza end: {x},{y}");
            let (x, y) = arrival(1 << 32, id);
            assert!((x - 2048).abs() <= 40 && (y - 2150).abs() <= 16, "the tavern, inside its door: {x},{y}");
        }
        assert_eq!(arrival(0, 0), (PLAZA_ARRIVE.0, PLAZA_ARRIVE.1), "the first into the village stands before the hall's fire");
    }

    /// The village's plan is baked into the client (realm/client/town/village.json, by tools/town/bake.py): where
    /// the gateway stands arrivals and the fires it lets a hero sit at must be that plan's, or she arrives in a wall.
    /// The rooms are baked the same way (tools/town/rooms.py into realm/client/town/<room>.json): the gateway's
    /// arrivals and fires in each must be its plan's, or she arrives in a wall or sits at a fire that is not drawn.
    #[test]
    fn the_rooms_are_their_plans() {
        use crate::homes::place::{arrive_of, fires, GUILD_HALL, HOUSE, MARKET, STREET, TAVERN, YARD};
        let plans = [
            (TAVERN, include_str!("../../client/town/tavern.json")),
            (GUILD_HALL, include_str!("../../client/town/hall.json")),
            (YARD, include_str!("../../client/town/yard.json")),
            (HOUSE, include_str!("../../client/town/house.json")),
            (MARKET, include_str!("../../client/town/market.json")),
            (STREET, include_str!("../../client/town/street.json")),
        ];
        for (kind, plan) in plans {
            let (x, y, sx, sy) = arrive_of(kind).unwrap();
            assert!(plan.contains(&format!("\"arrive\":[{x},{y},{sx},{sy}]")), "place {kind}: arrive_of is not the plan's ARRIVE");
            let f: Vec<String> = fires(kind).iter().map(|(fx, fy)| format!("[{fx},{fy}]")).collect();
            assert!(plan.contains(&format!("\"sit_fires\":[{}]", f.join(","))), "place {kind}: its fires are not the plan's SIT_FIRES");
        }
        let house = include_str!("../../client/town/house.json");
        let (o, w) = (crate::homes::place::GRID_ORIGIN_PX, crate::homes::place::GRID_W * crate::homes::place::CELL_PX);
        assert!(house.contains(&format!("\"floor\":[{o},{o},{},{}]", o + w, o + w)), "a house's floor is its grid");
    }

    #[test]
    fn the_plaza_is_the_villages_plan() {
        let plan = include_str!("../../client/town/village.json");
        let (x, y, sx, sy) = PLAZA_ARRIVE;
        assert!(plan.contains(&format!("\"arrive\":[{x},{y},{sx},{sy}]")), "PLAZA_ARRIVE is not the plan's ARRIVE");
        let fires: Vec<String> = crate::homes::place::fires(crate::homes::place::PLAZA).iter().map(|(fx, fy)| format!("[{fx},{fy}]")).collect();
        assert!(plan.contains(&format!("\"sit_fires\":[{}]", fires.join(","))), "PLAZA_FIRES are not the plan's SIT_FIRES");
    }

    #[test]
    fn rooms_of_different_places_never_mix_and_a_place_without_overflow_says_full() {
        let towns = Towns::default();
        let mut rx = Vec::new();
        let mut enter = |place: u64, cap: usize, overflow: bool| {
            let (tx, r) = channel();
            rx.push(r);
            towns.enter_at(place, cap, overflow, member("x"), tx)
        };
        let (plaza, ..) = enter(0, 2, true).unwrap();
        let (house, ..) = enter(7, 2, false).unwrap();
        assert_ne!(plaza, house);
        assert_eq!(enter(7, 2, false).unwrap().0, house);
        assert!(enter(7, 2, false).is_none(), "a full house opens no second room");
        assert_eq!(enter(0, 2, true).unwrap().0, plaza);
        let (plaza2, ..) = enter(0, 2, true).unwrap();
        assert_ne!(plaza2, plaza, "a public place opens another room");
        assert_eq!(towns.rooms(), 3);
        assert_eq!(towns.position(house, 0).map(|p| p.2), Some(7));
        assert_eq!(towns.members_of(house).len(), 2);
    }
}
