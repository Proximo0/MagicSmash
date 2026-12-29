//! The realm follower inside Godot: a GDExtension with one class, `RealmLink`.
//!
//! `RealmLink` holds a worker thread (`worker.rs`) with the UDP socket and a protocol B lockstep player
//! (`realm_server::client`): the whole field, simulated from every player's inputs off the main thread, its
//! hash checked against the server's, and the player's own hero predicted. GDScript takes the newest finished
//! frame (`frame.rs`) once per game frame; nothing crosses the boundary per entity.
//!
//! Units: positions handed to GDScript are px (floats).

use godot::prelude::*;
use realm_core::tables::{
    attribute_now, bonus_now, capped, class_note, gather_note, gem_effect, gem_lines, gem_name, job_note, skill_note, skill_rank, stat_amount, weapon_note, Act, GemStat, ATTRIBUTES, BONUSES,
    BOSSES, B_COOLDOWN, B_GATHER_SPEED, DARK, GEM_ITEM_LEVEL, GEM_KINDS, GEM_TIERS, JOBS, KINDS, MIRE, NBONUS, QUIET, ROAD, SKILLS, TAME, WALL,
};
use realm_core::{input, CLASSES, FIELD_PX, SUB};
use realm_server::client::LockstepClient;
use realm_server::PROTO_BP;
use std::io::ErrorKind;
use std::net::{ToSocketAddrs, UdpSocket};

mod draw;
mod frame;
mod gear;
mod life;
mod looks;
mod show;
mod worker;

use frame::{Frame, HeroView};
use worker::{Num, Worker};

struct RealmExtension;

#[gdextension]
unsafe impl ExtensionLibrary for RealmExtension {}

/// Button bits of `send_input`'s `buttons`.
const BTN_SKILL1: i32 = 1;
const BTN_SKILL2: i32 = 2;
const BTN_ULT: i32 = 4;
const BTN_INTERACT: i32 = 8;
/// Bits 4, 5 and 6: potion slots 1 to 3.
const BTN_POTION_SHIFT: i32 = 4;
/// Bit 7: the BLOOD MARK's rite (`IN_MARK`, input byte 1 bit 6), held with interact at a waystone.
const BTN_MARK: i32 = 128;
/// Bits 8 to 11: an emote 1..8 (`emote::ask`), 0 for none.
const BTN_EMOTE_SHIFT: i32 = 8;
/// Bit 12: the ride button (`ride::ride_ask`): summon her mount or get down. An emote in the same word wins.
const BTN_RIDE: i32 = 1 << 12;

/// The core's two-byte input from the GDScript form: direction 0..8 and the button bits.
fn core_input(direction: i32, buttons: i32) -> u16 {
    let b0 = direction.clamp(0, 8) as u8
        | if buttons & BTN_SKILL1 != 0 { 0x10 } else { 0 }
        | if buttons & BTN_SKILL2 != 0 { 0x20 } else { 0 }
        | if buttons & BTN_ULT != 0 { 0x40 } else { 0 }
        | if buttons & BTN_INTERACT != 0 { 0x80 } else { 0 };
    let potions = ((buttons >> BTN_POTION_SHIFT) & 7) as u8;
    let mark = if buttons & BTN_MARK != 0 { (realm_core::IN_MARK >> 8) as u8 } else { 0 };
    let word = input(b0, potions << 3 | mark);
    // Bits 8 to 11: an emote 1..8 (town_emotes.gd's order), 0 for none.
    match (buttons >> BTN_EMOTE_SHIFT) & 15 {
        0 if buttons & BTN_RIDE != 0 => realm_core::ride::ride_ask(word),
        0 => word,
        e => realm_core::emote::ask(word, e.min(8) as u8),
    }
}

/// One lockstep player's connection to a realm server, for GDScript.
///
/// `connect_to_host` starts a worker thread that holds the socket and the whole field and simulates every
/// tick as it arrives. Every game frame call `poll`: it takes the newest finished frame (the number of ticks
/// it applied is the return value) and the reads below return that frame's parts. 20 times a second
/// `send_input`. Nothing here waits for the simulation.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub struct RealmLink {
    worker: Option<Worker>,
    frame: Frame,
    /// Worker threads for the follower's simulation (the result is the same for any count).
    #[var]
    #[init(val = 2)]
    threads: i32,
}

#[godot_api]
impl RealmLink {
    /// Opens a socket toward `host:port` and starts joining as a player of `class` (0..5) and `race`
    /// (0..4). False (and an error printed) when the address does not resolve or the socket cannot open.
    #[func]
    fn connect_to_host(&mut self, host: GString, port: i32, class: i32, race: i32) -> bool {
        let client = LockstepClient::new(PROTO_BP, class.clamp(0, CLASSES.len() as i32 - 2) as u8, race.clamp(0, realm_core::tables::RACES.len() as i32 - 1) as u8, self.threads.max(1) as usize);
        self.open_link(host, port, client)
    }

    /// As `connect_to_host`, for a field host behind a gateway: `ticket` is what the gateway's FIELD_TICKET
    /// returned (a 64-bit number, passed as its two halves `ticket_high` and `ticket_low`, each 0 to
    /// 4294967295) and `key` its 16-byte secret (the HELLO proves the ticket with it); the host takes the hero's
    /// sheet from the store. False when the key is not 16 bytes.
    #[func]
    fn connect_with_ticket(&mut self, host: GString, port: i32, ticket_high: i64, ticket_low: i64, key: PackedByteArray) -> bool {
        let ticket = ((ticket_high as u64 & 0xFFFF_FFFF) << 32) | (ticket_low as u64 & 0xFFFF_FFFF);
        let Ok(key) = <[u8; 16]>::try_from(key.to_vec().as_slice()).map(realm_server::TicketKey) else {
            godot_error!("RealmLink: a field ticket's key is 16 bytes");
            return false;
        };
        let client = LockstepClient::with_ticket(ticket, key, self.threads.max(1) as usize);
        self.open_link(host, port, client)
    }

    fn open_link(&mut self, host: GString, port: i32, client: LockstepClient) -> bool {
        self.worker = None;
        self.frame = Frame::default();
        let addr = format!("{host}:{port}");
        let opened = (|| -> std::io::Result<UdpSocket> {
            let target = addr.to_socket_addrs()?.next().ok_or_else(|| std::io::Error::new(ErrorKind::NotFound, "no address"))?;
            let sock = UdpSocket::bind(if target.is_ipv4() { "0.0.0.0:0" } else { "[::]:0" })?;
            sock.connect(target)?;
            sock.set_nonblocking(true)?;
            Ok(sock)
        })();
        match opened {
            Ok(sock) => {
                self.worker = Some(Worker::start(sock, client));
                true
            }
            Err(e) => {
                godot_error!("RealmLink: cannot open {addr}: {e}");
                false
            }
        }
    }

    /// Leaves the field (a BYE) and closes the socket.
    #[func]
    fn close(&mut self) {
        self.worker = None;
    }

    /// Takes the newest finished frame from the worker, if there is a new one; returns how many ticks it
    /// applied since the last take (0: nothing new, keep drawing the last frame).
    #[func]
    fn poll(&mut self) -> i32 {
        let Some((f, n)) = self.worker.as_ref().and_then(Worker::take) else { return 0 };
        self.frame = f;
        n as i32
    }

    /// Sends this tick's input: `direction` 0 none, 1 E, 2 SE, 3 S, 4 SW, 5 W, 6 NW, 7 N, 8 NE; `buttons`
    /// bit 0 skill 1, 1 skill 2, 2 the ultimate, 3 interact, 4 to 6 potion slots 1 to 3, 7 the BLOOD MARK's rite
    /// (with interact, at a waystone), 8 to 11 an emote 1..8 (town_emotes.gd's order; 0 none), 12 the ride button
    /// (summon her mount, or get down). Call it 20 times a
    /// second; the worker predicts the hero at once.
    #[func]
    fn send_input(&mut self, direction: i32, buttons: i32) {
        if let Some(w) = self.worker.as_ref() {
            w.send(core_input(direction, buttons));
        }
    }

    /// The rectangle (px) the draw buffers should cover, from the next finished frame on.
    #[func]
    fn set_view(&mut self, rect: Rect2i) {
        if let Some(w) = self.worker.as_ref() {
            w.set_view(sub_rect(rect));
        }
    }

    /// True once the server has answered the HELLO (the field may still be downloading).
    #[func]
    fn is_welcomed(&self) -> bool {
        self.worker.as_ref().is_some_and(Worker::welcomed)
    }

    /// True once the server answered and the whole field has downloaded.
    #[func]
    fn is_joined(&self) -> bool {
        self.frame.joined
    }

    /// This player's id in the field, or -1.
    #[func]
    fn hero_id(&self) -> i32 {
        if self.frame.joined {
            self.frame.hero_id
        } else {
            -1
        }
    }

    /// The last tick in the frame (0 before joining).
    #[func]
    fn confirmed_tick(&self) -> i64 {
        i64::from(self.frame.tick)
    }

    /// The state hash at the frame's tick (its 64 bits as an int).
    #[func]
    fn confirmed_hash(&self) -> i64 {
        self.frame.hash as i64
    }

    /// The predicted hero (px): the confirmed hero with every input the server has not used replayed.
    #[func]
    fn predicted_position(&self) -> Vector2 {
        self.worker.as_ref().map_or(Vector2::ZERO, |w| {
            let p = w.pose().predicted;
            Vector2::new(p.0, p.1)
        })
    }

    /// The prediction with what it was made from, all from one moment of the worker (the frame, `hero_view`
    /// and `counters` are published at other moments: after a stall they can be ticks apart). Keys: `tick`
    /// (the confirmed tick), `confirmed` (the hero there, px), `alive`, `predicted` (px, as
    /// `predicted_position`) and `unconfirmed` (the inputs replayed on top). Empty before the first input or tick.
    #[func]
    fn prediction(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(p) = self.worker.as_ref().map(Worker::pose).filter(|p| p.version > 0) else { return d };
        d.set("tick", i64::from(p.tick));
        d.set("confirmed", Vector2::new(p.confirmed.0, p.confirmed.1));
        d.set("alive", p.alive);
        d.set("predicted", Vector2::new(p.predicted.0, p.predicted.1));
        d.set("unconfirmed", i64::from(p.unconfirmed));
        d
    }

    /// Where to draw the hero after the latest input (px): the prediction with corrections smoothed out.
    #[func]
    fn shown_position(&self) -> Vector2 {
        self.worker.as_ref().map_or(Vector2::ZERO, |w| {
            let p = w.pose().shown;
            Vector2::new(p.0, p.1)
        })
    }

    /// Changes whenever the shown position does (an input, or a correction from a confirmed tick).
    #[func]
    fn shown_version(&self) -> i32 {
        self.worker.as_ref().map_or(0, |w| w.pose().version as i32)
    }

    /// The hero at the frame's tick, for the HUD; empty before joining. Keys: `id class job race
    /// class_level health max_health level xp xp_need alive downed raise_pct coin x y facing_left moving
    /// fx_mask blessed hold waystone banked phoenix_used xp_carried` (`blessed`: ticks left of a shrine's
    /// blessing; `xp_carried`: the class XP she has not banked); her gravestone
    /// (rules 7) `grave_left` (ticks, 0: none) `grave_field grave_x grave_y` (px) `grave_coin grave_xp grave_hold`
    /// (ticks of interact held at it); `skills` (3 x `[id, cooldown left, cooldown, rank %]`,
    /// id -1 for none) and `belt` (3 x `[potion, charges, rest left]`); rules 2, her stat points: `points` (6, spent),
    /// `field_stats` (6, her attributes as the field counts them), `unspent` (hers to spend now) and `unspent_carried`
    /// (more once she banks what she carries). Ticks are 20 a second.
    #[func]
    fn hero_view(&self) -> VarDictionary {
        self.frame.hero.as_ref().map_or_else(VarDictionary::new, hero_dict)
    }

    /// The monsters in view as a MultiMesh buffer (2D transform, colour, custom data: 16 floats a figure)
    /// sorted by depth. The custom data holds the offset back to where the monster was in the previous
    /// frame (blend it out in the shader), its kind (the atlas frame) and a bob seed.
    #[func]
    fn monster_buffer(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.frame.monster_buf.as_slice())
    }

    /// How many of each night kind (the werewolf, the ghost, the vampire: the core's `KINDS[NIGHT_FIRST..]`, in
    /// that order) this frame draws alive. The client sounds a pack as it comes into view.
    #[func]
    fn night_seen(&self) -> PackedInt32Array {
        PackedInt32Array::from(draw::night_seen(&self.frame.monster_buf).as_slice())
    }

    /// The monsters whose health bars are drawn: hurt, or an elite, a champion or a boss, within
    /// `draw::BAR_RADIUS_PX` of the view's centre; the same 16 floats a figure as `monster_buffer`.
    #[func]
    fn bar_buffer(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.frame.bar_buf.as_slice())
    }

    /// Damage numbers of this frame, 4 ints a row: `[x px, y px, amount, rank]`, rank 0 common, 1 elite,
    /// 2 champion, 3 boss, +4 when the blow killed, +8 when her own blow on it was a critical hit; at most
    /// `draw::DAMAGE_ROWS_MAX`, nearest the view's centre.
    #[func]
    fn damage_rows(&self) -> PackedInt32Array {
        PackedInt32Array::from(self.frame.damage.as_slice())
    }

    /// As `monster_buffer` for players other than this one (frame `class * 4 + race`, class 0 the NOVICE), for
    /// HeroBatch: a figure's colour is not a tint but her look and the hurt and dead flags (`draw::look_tint`).
    #[func]
    fn player_buffer(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.frame.player_buf.as_slice())
    }

    /// The stable's beasts in view, `draw::BEAST_ROW` floats a hero (her own too): `[hero id, x px, y px, mount
    /// (0 on foot; + 128 while it comes), pet (0 none), faces left, moving, alive]`, by hero id.
    #[func]
    fn beast_rows(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.frame.beasts.as_slice())
    }

    /// Where a rider sits, for the other heroes' figures (`player_buffer`): two floats (x, y px, y up) per mount
    /// 1.. and race, mount-major, from the mount pictures' saddles and the races' hips (`FieldBeasts.lifts`).
    #[func]
    fn set_ride_lifts(&mut self, lifts: PackedFloat32Array) {
        draw::set_ride_lifts(lifts.as_slice());
    }

    /// Effect rows of this tick, 8 floats each: `[type, x, y, a, b, c, d, e]` in px (see `frame::fx`):
    /// 1 swing, 2 ring, 3 bolt, 4 drop, 5 zone, 6 dash, 7 monster shot, 8 status, 9 raising.
    #[func]
    fn fx_rows(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.frame.fx.as_slice())
    }

    /// Event rows of this tick, 8 ints each: `[rank, hero or -1, a, b, c, x px, y px, mine]` (`mine` 1 for a kill
    /// that credits this hero, which comes wherever it fell; else 0); rank is the
    /// contract's order: 0 a shrine's blessing (a the shrine), 3 skill, 4 potion, 5 down, 6 raise, 7 fallen (a coin, b class
    /// XP left at her gravestone), 8 bank (a coin, b waystone, c class XP), 9 leave, 10 kill, 11 xp, 27 her
    /// gravestone (a 1 taken back or 2 lost, b coin, c class XP).
    #[func]
    fn event_rows(&self) -> PackedInt32Array {
        PackedInt32Array::from(self.frame.events.as_slice())
    }

    /// The field's own state: `field`, `tick`, `tide` (a tide is running), `sites` (px pairs: the gate, the
    /// heart, seven waystones, six altars), `quiet` (4 floats a quiet zone: x, y, radius px, shrine or -1), `glades`
    /// (9 floats a glade: x, y, radius px, its pond: x, y, radius px, the pond's bay: x, y, radius px), `vale` (the
    /// first field's: its gate x, y and radius px, then 3 floats a teaching stone: x, y px, lesson), `chests`
    /// (4 floats a cursed chest: x, y px, state 0 shut 1 waking 2 spent, seconds left), `curses` (5 floats a curse
    /// shrine: x, y px, state 0 resting 1 cursing 2 asleep, seconds left, hero or -1), `curse_left` (this hero's curse,
    /// seconds), `moon` (the Blood Moon's seconds left, 0 none), `rite` (x, y px, state 1
    /// posted 2 running, seconds left, kills, goal; empty while none is posted), `lantern` (x, y px, state 1 set down 2
    /// lit, seconds left, health, max health, waves come, Brother Moth's x, y px, health, max health; empty while none
    /// is set down), `descent` (THE DESCENT: in a field 0, its stair's x, y px; in its vault 1, floor, phase, seconds
    /// left, hoard, floors cleared, three blessings, who took one as bits, three stones' x, y px, the way up's x, y px,
    /// the floor's level), `camps` (8 floats a camp: x, y px,
    /// state 0 waiting 1 asleep 2 awake, the captain's x, y px, health, max health and level), `nodes` (6 floats a
    /// gathering node: x, y px, kind 0 vein 1 seam 2 nightshade, state 0 ready 1 spent, work done 0..1, hero or -1),
    /// `tales` (6 floats a story encounter: x, y px, row, state 1 waits 2 met 3 leads on 4 a trial, hero, seconds left),
    /// `graves` (3 floats a gravestone of another hero standing here: x, y px, seconds left), `graves_here`
    /// (gravestones are raised here: a field, not a vault or a duel yard),
    /// `zones`, `drops`, `shots`; the realm clock's `clock`, `tide_in` and
    /// `tide_left` (ticks), `altars` (state, held, health per altar), `next_boss` and `next_boss_in`, `world_field`
    /// and `world_in`, `vault` (in a vault: which, seconds in, its length and overtime in seconds, seconds to its next
    /// boss or -1), and `boss` (`name`, `health`, `max_health`, `x`, `y` px, `world`, `leaves_in`) while one is up.
    #[func]
    fn world(&self) -> VarDictionary {
        let w = &self.frame.world;
        let mut d = VarDictionary::new();
        d.set("field", w.field);
        d.set("tick", i64::from(w.tick));
        d.set("tide", w.tide);
        d.set("sites", &(PackedFloat32Array::from(w.sites.as_slice())).to_variant());
        d.set("quiet", &(PackedFloat32Array::from(w.quiet.as_slice())).to_variant());
        d.set("glades", &(PackedFloat32Array::from(w.glades.as_slice())).to_variant());
        d.set("vale", &(PackedFloat32Array::from(w.vale.as_slice())).to_variant());
        d.set("terrain_hash", w.terrain_hash as i64);
        d.set("rares", &(PackedFloat32Array::from(w.rares.as_slice())).to_variant());
        let names: Vec<GString> = w.rare_names.iter().map(GString::from).collect();
        d.set("rare_names", &PackedStringArray::from(names.as_slice()).to_variant());
        d.set("chests", &(PackedFloat32Array::from(w.chests.as_slice())).to_variant());
        d.set("curses", &(PackedFloat32Array::from(w.curses.as_slice())).to_variant());
        d.set("curse_left", w.curse_left);
        d.set("moon", w.moon);
        d.set("vault", &(PackedFloat32Array::from(w.vault.as_slice())).to_variant());
        d.set("rite", &(PackedFloat32Array::from(w.rite.as_slice())).to_variant());
        d.set("lantern", &(PackedFloat32Array::from(w.lantern.as_slice())).to_variant());
        d.set("descent", &(PackedFloat32Array::from(w.descent.as_slice())).to_variant());
        d.set("camps", &(PackedFloat32Array::from(w.camps.as_slice())).to_variant());
        d.set("nodes", &(PackedFloat32Array::from(w.nodes.as_slice())).to_variant());
        d.set("graves", &(PackedFloat32Array::from(w.graves.as_slice())).to_variant());
        d.set("graves_here", w.graves_here);
        d.set("tales", &(PackedFloat32Array::from(w.tales.as_slice())).to_variant());
        d.set("zones", w.zones);
        d.set("drops", w.drops);
        d.set("shots", w.shots);
        let v = &w.view;
        let t = |x: u64| x.min(i64::MAX as u64) as i64;
        d.set("clock", t(v.clock));
        d.set("tide_in", t(v.tide_in));
        d.set("tide_left", t(v.tide_left));
        d.set("quick", v.quick);
        let altars: Vec<i64> = v.altars.iter().flat_map(|a| [i64::from(a.0), i64::from(a.1), i64::from(a.2)]).collect();
        d.set("altars", &PackedInt64Array::from(altars.as_slice()).to_variant());
        d.set("next_boss", i64::from(v.next_boss.0));
        d.set("next_boss_in", t(v.next_boss.1));
        d.set("world_field", i64::from(v.world_field));
        d.set("world_in", t(v.world_in));
        if let Some(b) = &v.boss {
            let mut bd = VarDictionary::new();
            bd.set("which", i64::from(b.which));
            bd.set("name", b.name);
            bd.set("health", i64::from(b.health));
            bd.set("max_health", i64::from(b.max_health));
            bd.set("x", b.x);
            bd.set("y", b.y);
            bd.set("world", b.world);
            bd.set("leaves_in", t(b.leaves_in));
            d.set("boss", &bd.to_variant());
        }
        d
    }

    /// The field's terrain for the ground shader, 512 x 512 cells row by row: `[rgba, rg]`, `rgba` 4 bytes a cell
    /// (rock, deep water, mire, and 255 less the sheltered ground of a glade: 0 there) and `rg` 2 (road, the dark),
    /// each 0 or 255; both empty before a field. Read
    /// them again when `world().terrain_hash` changes.
    #[func]
    fn terrain_textures(&self) -> VarArray {
        let cells = &self.frame.world.cells;
        let mut rgba = Vec::with_capacity(cells.len() * 4);
        let mut rg = Vec::with_capacity(cells.len() * 2);
        let on = |b: bool| if b { 255u8 } else { 0 };
        for &c in cells.iter() {
            let (wall, mire) = (c & WALL != 0, c & MIRE != 0);
            rgba.extend_from_slice(&[on(wall && !mire), on(wall && mire), on(mire && !wall), on(c & TAME == 0)]);
            rg.extend_from_slice(&[on(c & ROAD != 0), on(c & DARK != 0)]);
        }
        let mut out = VarArray::new();
        out.push(&PackedByteArray::from(rgba.as_slice()).to_variant());
        out.push(&PackedByteArray::from(rg.as_slice()).to_variant());
        out
    }

    /// The field map's picture: 512 x 512 RGB8, a cell a pixel: rock, deep water, quiet ground, mire, road, the
    /// dark and open ground each a flat colour. Empty before a field.
    #[func]
    fn terrain_map(&self) -> PackedByteArray {
        let mut out = Vec::with_capacity(self.frame.world.cells.len() * 3);
        for &c in self.frame.world.cells.iter() {
            let rgb: [u8; 3] = if c & WALL != 0 && c & MIRE != 0 {
                [22, 40, 62]
            } else if c & WALL != 0 {
                [26, 24, 30]
            } else if c & TAME != 0 {
                [74, 118, 80]
            } else if c & QUIET != 0 {
                [120, 140, 118]
            } else if c & MIRE != 0 {
                [62, 78, 52]
            } else if c & ROAD != 0 {
                [128, 112, 86]
            } else if c & DARK != 0 {
                [58, 50, 46]
            } else {
                [92, 78, 62]
            };
            out.extend_from_slice(&rgb);
        }
        PackedByteArray::from(out.as_slice())
    }

    #[func]
    fn player_count(&self) -> i32 {
        self.frame.players
    }

    #[func]
    fn monster_count(&self) -> i32 {
        self.frame.monsters
    }

    /// The counters: `bytes_in_per_sec`, `bytes_out_per_sec`, `sim_ms_per_tick` and `frame_build_ms` over
    /// the last whole second; `ticks_applied`, `hash_checks_passed`, `hash_checks_failed`, `sim_ms_last`,
    /// `stall_ms_max` (the longest wait between two applied ticks), `join_bytes`, `join_tick`, `mispredicts`,
    /// `predictions_checked`, `unconfirmed_inputs` and `bad_datagrams` since connecting.
    #[func]
    fn counters(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(w) = self.worker.as_ref() else { return d };
        for (k, v) in w.counters() {
            match v {
                Num::Int(i) => d.set(k, i),
                Num::Float(x) => d.set(k, x),
            }
        }
        d
    }

    /// Dev only: true when this module was built with the `hot-reload` feature, so `hot_swap_rust` can swap the
    /// field's look rules (realm/godot/show) while the game runs. False in every release and export.
    #[func]
    fn hot_rust_enabled() -> bool {
        cfg!(feature = "hot-reload")
    }

    /// Dev only (dev/hot_reload.gd, docs/hot_reload.md): loads the realm-show library at `path` (absolute) and draws
    /// with its rules from the next frame the worker builds. Returns "" when it is in, else why not (the old rules
    /// keep running). A module built without `hot-reload` always answers that it cannot.
    #[func]
    fn hot_swap_rust(path: GString) -> GString {
        #[cfg(feature = "hot-reload")]
        let r = show::swap(std::path::Path::new(&path.to_string())).map(|_| ());
        #[cfg(not(feature = "hot-reload"))]
        let r: Result<(), String> = Err(format!("this module was built without the hot-reload feature ({path})"));
        GString::from(r.err().unwrap_or_default().as_str())
    }

    /// Dev only: how many hot libraries `hot_swap_rust` has swapped in (0 without `hot-reload`).
    #[func]
    fn hot_rust_swaps() -> i32 {
        #[cfg(feature = "hot-reload")]
        return show::swaps() as i32;
        #[cfg(not(feature = "hot-reload"))]
        0
    }

    /// The field's side in px.
    #[func]
    fn field_size() -> i32 {
        FIELD_PX
    }

    /// The core's two-byte input word `send_input` sends for these arguments (for the client's checks).
    #[func]
    fn input_word(direction: i32, buttons: i32) -> i32 {
        i32::from(core_input(direction, buttons))
    }

    /// Monster kinds the core has (51: the six fields' 42, then the three night kinds, then the six bands).
    #[func]
    fn kind_count() -> i32 {
        KINDS.len() as i32
    }

    /// One kind's `name`, `field`, `beh` (behaviour bits), `health`, `speed`, `cast`, `cast_elites`, `damage` (contact),
    /// `xp`, `clutch` (how many are born at once) and `night` (one of the night kinds).
    #[func]
    fn kind_info(kind: i32) -> VarDictionary {
        let mut d = VarDictionary::new();
        if let Some(k) = KINDS.get(kind.max(0) as usize) {
            d.set("name", &(GString::from(k.name)).to_variant());
            d.set("field", i32::from(k.field));
            d.set("beh", i32::from(k.beh));
            d.set("health", k.health as i32);
            d.set("speed", k.speed as i32);
            d.set("cast", i32::from(k.cast));
            d.set("cast_elites", k.cast_elites);
            d.set("damage", k.damage as i32);
            d.set("xp", k.xp as i32);
            d.set("clutch", i32::from(k.clutch));
            d.set("night", realm_core::tables::NIGHTS.iter().any(|n| i32::from(n.kind) == kind));
        }
        d
    }

    /// A spell row's numbers (1 acid, 2 bolt, 3 rune, then the bands' 4 arrow to 11 poison): `name`, `px` (the strike's radius), `warn` (ticks
    /// of warning), `near_px`, and the shared `pool_ticks`, `reach_px` (a bolt's), `bolt_px_s`, the fire line's, the shards' and the poison's.
    #[func]
    fn spell_info(spell: i32) -> VarDictionary {
        let mut d = VarDictionary::new();
        if let Some(r) = realm_core::tables::SPELLS.get(spell.max(0) as usize) {
            d.set("name", &(GString::from(r.name)).to_variant());
            d.set("px", r.px);
            d.set("warn", i32::from(r.warn));
            d.set("near_px", r.near_px);
            d.set("pool_ticks", i32::from(realm_core::tables::ACID_POOL_TICKS));
            d.set("reach_px", realm_core::tables::BOLT_REACH_PX);
            d.set("bolt_px_s", realm_core::tables::BOLT_SPEED_PX_S);
            d.set("fire_gap_px", realm_core::tables::FIRE_GAP_PX);
            d.set("fire_step_ticks", i32::from(realm_core::tables::FIRE_STEP_TICKS));
            d.set("fire_tail_ticks", i32::from(realm_core::tables::FIRE_TAIL_TICKS));
            d.set("shards", realm_core::tables::SHARDS);
            d.set("shard_spread_deg", realm_core::tables::SHARD_SPREAD_DEG);
            d.set("poison_bite_every", i32::from(realm_core::tables::POISON_BITE_EVERY));
        }
        d
    }

    /// A boss row's `name` and `carrier` (the monster kind it is born from and drawn as when it has no art of its own).
    #[func]
    fn boss_info(which: i32) -> VarDictionary {
        let mut d = VarDictionary::new();
        if let Some(b) = BOSSES.get(which.max(0) as usize) {
            d.set("name", &(GString::from(b.name)).to_variant());
            d.set("carrier", i32::from(b.carrier));
        }
        d
    }

    /// A skill's `name`, `level`, `cooldown` (ticks) and `act` (the kind of effect, for its colour).
    #[func]
    fn skill_info(id: i32) -> VarDictionary {
        let mut d = VarDictionary::new();
        if let Some(s) = SKILLS.get(id.max(0) as usize) {
            d.set("name", &(GString::from(s.name)).to_variant());
            d.set("level", i32::from(s.level));
            d.set("cooldown", s.cooldown as i32);
            d.set("act", &(GString::from(act_name(&s.act))).to_variant());
        }
        d
    }

    /// A belt good's name: a potion (0 to 5), a cooked fish or a bound rune (`tables::life::potion_row`).
    #[func]
    fn potion_name(id: i32) -> GString {
        GString::from(u8::try_from(id).ok().and_then(realm_core::tables::potion_row).map_or("", |p| p.name))
    }

    /// A belt good's `name`, `note` (what it does), `carried` and `rest_s`; empty for no such id.
    #[func]
    fn potion_info(id: i32) -> VarDictionary {
        life::potion_info(id)
    }

    /// The life skills' tables (`life::life_tables`): fish, metals, the forge, bound runes and their numbers.
    #[func]
    fn life_tables() -> VarDictionary {
        life::life_tables()
    }

    /// A new reel (`realm_core::reel`) from the seed the jetty's strike answered: its numbers (`reel_step` steps
    /// them). The gateway replays the same reel from the button bits, so what the client draws is what it judges.
    #[func]
    fn reel_new(seed: i64, level: i32, gate: i32) -> PackedInt64Array {
        life::reel_words(&realm_core::reel::Reel::new(seed as u64, level.clamp(1, 99) as u8, gate.clamp(1, 99) as u8))
    }

    /// The reel one step on, the button `held` or not (empty for numbers that are not a reel).
    #[func]
    fn reel_step(words: PackedInt64Array, held: bool) -> PackedInt64Array {
        match realm_core::reel::Reel::from_array(words.as_slice()) {
            Some(mut r) => {
                r.step(held);
                life::reel_words(&r)
            }
            None => PackedInt64Array::new(),
        }
    }

    /// A steady hand's choice for this reel (the client's autotest plays the jetty with it).
    #[func]
    fn reel_hand(words: PackedInt64Array) -> bool {
        realm_core::reel::Reel::from_array(words.as_slice()).is_some_and(|r| realm_core::reel::reel_hand(&r))
    }

    /// XP a life skill needs to reach `level`, and the level `xp` is worth (1 to 99): the core's own curve.
    #[func]
    fn life_xp_to_reach(level: i32) -> i64 {
        realm_core::tables::gather_xp_to_reach(level.clamp(1, 99) as u8) as i64
    }

    #[func]
    fn life_level(xp: i64) -> i32 {
        i32::from(realm_core::tables::gather_level(xp.max(0) as u64))
    }

    /// A class's name (0 NOVICE, 1 KNIGHT, 2 MAGE, 3 ARCHER, 4 PRIEST, 5 PALADIN, 6 HALBERDIER).
    #[func]
    fn class_name(id: i32) -> GString {
        GString::from(CLASSES.get(id.max(0) as usize).map_or("", |c| c.name))
    }

    // ---- the story encounters: the core's own words (rules 6, things to find), so the client writes none

    /// Tale `kind`'s words: `name`, `lines` (three), `take` (interact), `leave` (walking away), and the line of each
    /// end: `took`, `left`, `found` (two each: the plain end and the twist), with `took_out`, `left_out`, `found_out` (the
    /// `OUT_*` of each). Empty for no such tale.
    #[func]
    fn tale_words(kind: i32) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(t) = realm_core::tables::TALE_ROWS.get(kind.max(0) as usize) else { return d };
        let strs = |v: &[&str]| PackedStringArray::from(v.iter().map(|s| GString::from(*s)).collect::<Vec<_>>().as_slice()).to_variant();
        d.set("name", &GString::from(t.name).to_variant());
        d.set("lines", &strs(&t.lines));
        d.set("take", &GString::from(t.take).to_variant());
        d.set("leave", &GString::from(t.leave).to_variant());
        for (key, out, ends) in [("took", "took_out", &t.took), ("left", "left_out", &t.left), ("found", "found_out", &t.found)] {
            d.set(key, &strs(&[ends[0].line, ends[1].line]));
            d.set(out, &PackedInt32Array::from([i32::from(ends[0].out), i32::from(ends[1].out)].as_slice()).to_variant());
        }
        d
    }

    /// How many tales there are.
    #[func]
    fn tale_count() -> i32 {
        realm_core::tables::TALE_ROWS.len() as i32
    }

    // ---- the stat sheet: the core's own rows and sentences (rules section 2), so the client writes none

    /// The stat sheet's rows: the six attributes, then the eleven bonuses. Each is a dictionary with `name`,
    /// `note` (what a point or a percent does, in numbers), `tenths` (kept in tenths of a percent) and `cap` (the
    /// most that counts, 0 for none).
    #[func]
    fn stat_rows() -> VarArray {
        let mut out = VarArray::new();
        for r in ATTRIBUTES.iter().chain(BONUSES.iter()) {
            let mut d = VarDictionary::new();
            d.set("name", &GString::from(r.name).to_variant());
            d.set("note", &GString::from(r.note).to_variant());
            d.set("tenths", r.tenths);
            d.set("cap", i32::from(r.cap));
            out.push(&d.to_variant());
        }
        out
    }

    /// The stable's beasts (`realm_core::tables::beasts`), mounts then pets, each a dictionary: `beast` (the store's
    /// number: mount m is m, pet p is 100 + p), `id` (1.. within mounts or pets), `pet`, `name`, `rarity` (0 COMMON ..
    /// 5 PRISMATIC), `speed` (percent; 0 for a pet), `from` (0 the stable master, 1 elites, 2 a boss's chest, 3 the
    /// bestiary), `n` (the price, one in so many, or the kills), `art` and `about`.
    #[func]
    fn stable_rows() -> VarArray {
        use realm_core::tables::{MOUNTS, PETS, PET_BEAST};
        let mut out = VarArray::new();
        let mut row = |beast: u8, id: usize, pet: bool, name: &str, rarity: u8, speed: i32, from: u8, n: u32, art: &str, about: &str| {
            let mut d = VarDictionary::new();
            d.set("beast", i32::from(beast));
            d.set("id", id as i32);
            d.set("pet", pet);
            d.set("name", &GString::from(name).to_variant());
            d.set("rarity", i32::from(rarity));
            d.set("speed", speed);
            d.set("from", i32::from(from));
            d.set("n", n as i64);
            d.set("art", &GString::from(art).to_variant());
            d.set("about", &GString::from(about).to_variant());
            out.push(&d.to_variant());
        };
        for (i, m) in MOUNTS.iter().enumerate() {
            row(i as u8 + 1, i + 1, false, m.name, m.rarity, m.speed_pct, m.from, m.n, m.art, m.about);
        }
        for (i, p) in PETS.iter().enumerate() {
            row(PET_BEAST + i as u8 + 1, i + 1, true, p.name, p.rarity, 0, p.from, p.n, p.art, p.about);
        }
        out
    }

    /// What an attribute's total comes to: "+68% damage" (0 POWER to 5 LUCK).
    #[func]
    fn attribute_now(attribute: i32, total: i32) -> GString {
        GString::from(attribute_now(attribute.clamp(0, 5) as usize, total.max(0) as u32).as_str())
    }

    /// A bonus as the sheet writes it, under its cap: "12%", "1.5%" (0 CRIT CHANCE to 10 GATHER LUCK).
    #[func]
    fn bonus_now(bonus: i32, value: i32) -> GString {
        GString::from(bonus_now(bonus.clamp(0, NBONUS as i32 - 1) as usize, value.max(0) as u32).as_str())
    }

    /// The percent a hero's skills are ready sooner: her class's own and her COOLDOWN bonus, under both caps.
    #[func]
    fn cooldown_cut(class: i32, cooldown_bonus: i32) -> i32 {
        let own = CLASSES.get(class.max(0) as usize).map_or(0, |c| c.passive.cdr_pct);
        (own + capped(B_COOLDOWN, cooldown_bonus.max(0) as u32)).min(realm_core::MAX_CDR_PCT) as i32
    }

    /// What a skill does at a class level, in numbers, its cooldown cut by `cdr_pct`: one or two sentences.
    #[func]
    fn skill_note(id: i32, class_level: i32, cdr_pct: i32) -> GString {
        GString::from(skill_note(id.clamp(0, 255) as u8, class_level.clamp(1, 255) as u8, cdr_pct.max(0) as u32).as_str())
    }

    /// A skill's rank at a class level (0: not hers yet).
    #[func]
    fn skill_rank(id: i32, class_level: i32) -> i32 {
        i32::from(skill_rank(id.clamp(0, 255) as u8, class_level.clamp(0, 255) as u8))
    }

    /// A class's weapon attack, in numbers.
    #[func]
    fn weapon_note(class: i32) -> GString {
        GString::from(weapon_note(class.clamp(0, 255) as u8).as_str())
    }

    /// A class's passive, in numbers (empty for a class with none).
    #[func]
    fn class_note(class: i32) -> GString {
        GString::from(class_note(class.clamp(0, 255) as u8).as_str())
    }

    /// A job's passive, in numbers (empty for no job).
    #[func]
    fn job_note(job: i32) -> GString {
        GString::from(job_note(job.clamp(0, 255) as u8).as_str())
    }

    /// A job's `name`, its `ultimate` (a skill id) and its `note` (the passive, in numbers); empty for no job.
    #[func]
    fn job_info(job: i32) -> VarDictionary {
        let mut d = VarDictionary::new();
        if let Some(j) = JOBS.get(job.max(0) as usize).filter(|_| job >= 0) {
            d.set("name", &GString::from(j.name).to_variant());
            d.set("ultimate", i32::from(j.ultimate));
            d.set("note", &GString::from(job_note(job as u8).as_str()).to_variant());
        }
        d
    }

    /// A gathering skill (0 MINING, 1 HARVESTING, 2 HERBLORE) at a level: what it works, how long a node takes
    /// and how much more each gives.
    #[func]
    fn gather_note(skill: i32, level: i32) -> GString {
        GString::from(gather_note(skill.clamp(0, 2) as usize, level.clamp(1, 99) as u8).as_str())
    }

    /// Seconds (in tenths) a hero of a gathering level with a GATHER SPEED bonus works a node of a kind.
    #[func]
    fn gather_tenths(skill: i32, level: i32, speed_bonus: i32) -> i32 {
        let ticks = realm_core::tables::node_work_at(skill.clamp(0, 2) as u8, level.clamp(1, 99) as u8, capped(B_GATHER_SPEED, speed_bonus.max(0) as u32));
        (ticks * 10 / realm_core::TICK_HZ) as i32
    }

    /// A gem by its stack kind (2000 + kind x 10 + quality): `name`, `gem` (0 RUBY to 6 SKULL), `quality` (1 CHIPPED
    /// to 5 PERFECT), `level` (the lowest item level it fits) and `lines` (what it adds in a weapon, in armour and
    /// in a charm, a line each). Empty for anything that is no gem.
    #[func]
    fn gem_info(stack_kind: i32) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some((gem, quality)) = gem_parts(stack_kind) else { return d };
        d.set("name", &GString::from(gem_name(gem, quality).as_str()).to_variant());
        d.set("gem", i32::from(gem));
        d.set("quality", i32::from(quality));
        d.set("level", i32::from(GEM_ITEM_LEVEL[quality as usize - 1]));
        let lines: Vec<GString> = gem_lines(gem, quality).iter().map(|l| GString::from(l.as_str())).collect();
        d.set("lines", &PackedStringArray::from(lines.as_slice()).to_variant());
        d
    }

    /// What a piece's kind is and adds of its own (`realm_core::tables::GEAR_KINDS`) at an item level: `name`,
    /// `weight` (its armour weight's name, "" for a weapon or charm) and `lines` ("+3 POWER", whole points). Empty for a
    /// base that is no gear.
    #[func]
    fn gear_kind_info(base: i32, item_level: i32) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(g) = u32::try_from(base).ok().and_then(realm_core::tables::gear_kind) else { return d };
        d.set("name", &GString::from(g.name).to_variant());
        let weight = realm_core::tables::WEIGHT_NAMES.get(g.weight as usize).copied().unwrap_or("");
        d.set("weight", &GString::from(weight).to_variant());
        let h = realm_core::tables::kind_hundredths(base as u32, item_level.clamp(1, 255) as u16);
        let lines: Vec<GString> = (0..6)
            .filter(|&s| h[s] >= 50)
            .map(|s| GString::from(format!("+{} {}", (h[s] + 50) / 100, realm_core::tables::STAT_NAMES[s]).as_str()))
            .collect();
        d.set("lines", &PackedStringArray::from(lines.as_slice()).to_variant());
        d
    }

    /// What a gem adds in a piece worn in a gear slot (0 the weapon, 1 to 4 armour, 5 the charm): "+7 POWER",
    /// "+3% CRIT CHANCE". Empty for anything that is no gem.
    #[func]
    fn gem_in(stack_kind: i32, gear_slot: i32) -> GString {
        let text = gem_parts(stack_kind).and_then(|(gem, quality)| gem_effect(gem, quality, gear_slot.clamp(0, 5) as u8)).map(|(stat, n)| stat_amount(stat, n));
        GString::from(text.unwrap_or_default().as_str())
    }

    /// What a gem adds in a gear slot as numbers: `[0, attribute, points]` or `[1, bonus, amount]`; empty for no gem.
    #[func]
    fn gem_adds(stack_kind: i32, gear_slot: i32) -> PackedInt32Array {
        let v = match gem_parts(stack_kind).and_then(|(gem, quality)| gem_effect(gem, quality, gear_slot.clamp(0, 5) as u8)) {
            Some((GemStat::Attribute(a), n)) => vec![0, a as i32, i32::from(n)],
            Some((GemStat::Bonus(b), n)) => vec![1, b as i32, i32::from(n)],
            None => Vec::new(),
        };
        PackedInt32Array::from(v.as_slice())
    }
}

/// A gem's kind and quality from its stack kind (the store's `2000 + kind x 10 + quality`), or None.
fn gem_parts(stack_kind: i32) -> Option<(u8, u8)> {
    let v = stack_kind.checked_sub(2000).filter(|v| (0..1000).contains(v))?;
    let (gem, quality) = ((v / 10) as usize, (v % 10) as usize);
    (gem < GEM_KINDS && (1..=GEM_TIERS).contains(&quality)).then_some((gem as u8, quality as u8))
}

fn act_name(a: &Act) -> &'static str {
    match a {
        Act::HealSelf { .. } => "heal",
        Act::SelfEffect { .. } => "self",
        Act::GroupEffect { .. } => "group",
        Act::GroupHeal { .. } => "groupheal",
        Act::Ring { .. } => "ring",
        Act::Thick { .. } => "drop",
        Act::Volley { .. } => "volley",
        Act::Dash { .. } => "dash",
        Act::Zone { .. } => "zone",
        Act::Curse { .. } => "curse",
        Act::Pull { .. } => "pull",
    }
}

fn hero_dict(h: &HeroView) -> VarDictionary {
    let mut d = VarDictionary::new();
    let ints = [
        ("id", h.id),
        ("emote", h.emote),
        ("emote_frame", h.emote_frame),
        ("class", h.class),
        ("job", h.job),
        ("race", h.race),
        ("class_level", h.class_level),
        ("health", h.health),
        ("max_health", h.max_health),
        ("level", h.level),
        ("xp", h.xp),
        ("xp_need", h.xp_need),
        ("downed", h.downed),
        ("raise_pct", h.raise_pct),
        ("coin", h.coin),
        ("fx_mask", h.fx_mask),
        ("blessed", h.blessed),
        ("hold", h.hold),
        ("waystone", h.waystone),
        ("xp_carried", h.xp_carried),
        ("grave_left", h.grave_left),
        ("grave_field", h.grave_field),
        ("grave_coin", h.grave_coin),
        ("grave_xp", h.grave_xp),
        ("grave_hold", h.grave_hold),
        ("ride", h.ride),
        ("ride_ticks", h.ride_ticks),
        ("mount", h.mount),
        ("pet", h.pet),
    ];
    for (k, v) in ints {
        d.set(k, v);
    }
    for (k, v) in [("alive", h.alive), ("banked", h.banked), ("phoenix_used", h.phoenix_used), ("facing_left", h.facing_left), ("moving", h.moving), ("marked", h.marked)] {
        d.set(k, v);
    }
    d.set("x", h.x);
    d.set("y", h.y);
    d.set("look", h.look);
    d.set("grave_x", h.grave_x);
    d.set("grave_y", h.grave_y);
    let skills: Vec<i32> = h.skills.iter().flatten().copied().collect();
    let belt: Vec<i32> = h.belt.iter().flatten().copied().collect();
    d.set("skills", &(PackedInt32Array::from(skills.as_slice())).to_variant());
    d.set("belt", &(PackedInt32Array::from(belt.as_slice())).to_variant());
    d.set("gather", &(PackedInt32Array::from(&h.gather[..])).to_variant());
    d.set("points", &(PackedInt32Array::from(&h.points[..])).to_variant());
    d.set("field_stats", &(PackedInt32Array::from(&h.stats[..])).to_variant());
    d.set("unspent", h.unspent);
    d.set("unspent_carried", h.unspent_carried);
    d
}

/// A px rectangle as (x0, y0, x1, y1) in 1/256 px, end exclusive.
fn sub_rect(r: Rect2i) -> draw::SubRect {
    let clamp = |v: i32| v.clamp(-FIELD_PX, 2 * FIELD_PX) * SUB;
    draw::SubRect {
        x0: clamp(r.position.x),
        y0: clamp(r.position.y),
        x1: clamp(r.position.x.saturating_add(r.size.x)),
        y1: clamp(r.position.y.saturating_add(r.size.y)),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_gdscript_buttons_become_the_cores_two_bytes() {
        assert_eq!(core_input(3, 0), input(3, 0));
        assert_eq!(core_input(8, BTN_SKILL1 | BTN_SKILL2 | BTN_ULT | BTN_INTERACT), input(8 | 0xF0, 0));
        assert_eq!(core_input(0, 2 << BTN_POTION_SHIFT), input(0, 2 << 3));
        assert_eq!(core_input(99, 0), input(8, 0));
        // The BLOOD MARK's rite: interact and IN_MARK together, nothing else changed.
        let rite = core_input(0, BTN_INTERACT | BTN_MARK);
        assert_eq!(rite, input(0x80, 0) | realm_core::IN_MARK);
        assert_eq!(rite & realm_core::IN_INTERACT, realm_core::IN_INTERACT);
    }

    #[test]
    fn a_gems_stack_kind_reads_as_its_kind_and_quality() {
        assert_eq!(gem_parts(2001), Some((0, 1)));
        assert_eq!(gem_parts(2065), Some((6, 5)));
        for no in [0, 1, 105, 1999, 2000, 2006, 2070, 2071, 3000, 5003, -4] {
            assert_eq!(gem_parts(no), None, "{no}");
        }
    }
}
