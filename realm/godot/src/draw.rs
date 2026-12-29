//! Bulk reads of the field for drawing, with no Godot types so they test as plain Rust.
//!
//! `monsters_in` and `players_in` are the plain reads: ints, sorted by id. `DrawState` builds the drawing
//! fast path: a MultiMesh buffer per call, sorted by depth (feet lower on screen drawn later), where each
//! figure carries the offset back to where it stood at the previous call so the shader can blend between
//! the 20 ticks a second at any frame rate with no per-figure work in GDScript.

use realm_core::{Field, SUB};

/// A rectangle in 1/256 px, end exclusive.
#[derive(Clone, Copy, Debug)]
pub struct SubRect {
    pub x0: i32,
    pub y0: i32,
    pub x1: i32,
    pub y1: i32,
}

impl SubRect {
    pub fn contains(&self, x: i32, y: i32) -> bool {
        x >= self.x0 && x < self.x1 && y >= self.y0 && y < self.y1
    }
}

#[cfg(test)]
pub const MON_ELITE: i32 = 1;
#[cfg(test)]
pub const MON_HURT: i32 = 2;
#[cfg(test)]
pub const PLY_LEFT: i32 = 1;
#[cfg(test)]
pub const PLY_MOVING: i32 = 2;
#[cfg(test)]
pub const PLY_HURT: i32 = 4;
#[cfg(test)]
pub const PLY_DEAD: i32 = 8;
#[cfg(test)]
pub const PLY_ME: i32 = 16;

/// The atlas frames: one per monster kind (the core's 45), and one per class (NOVICE and the classes a hero takes)
/// by race, as many as the core's tables hold. The field client builds the atlases from art files by name, with
/// stand-ins for missing ones.
pub const MONSTER_FRAMES: usize = realm_core::KINDS.len();
pub const HERO_CLASSES: usize = realm_core::CLASSES.len();
pub const HERO_RACES: usize = realm_core::tables::RACES.len();

fn monster_frame(kind: u8) -> usize {
    usize::from(kind).min(MONSTER_FRAMES - 1)
}

/// The first field bosses have art slots of their own after the kinds (the client appends them to the atlas in
/// this order: `FieldArt.boss_entries`); the monster that is the running boss is drawn from its slot.
pub const BOSS_ART: usize = 12;

fn boss_frame(f: &Field, slot: usize) -> Option<usize> {
    f.boss().filter(|b| b.slot as usize == slot && usize::from(b.which) < BOSS_ART).map(|b| MONSTER_FRAMES + usize::from(b.which))
}

/// Kinds that stand off and throw (the core's SPITTER and LOBBER): their attack strip follows their throw timer.
fn ranged(kind: u8) -> bool {
    use realm_core::tables::kinds::{LOBBER, SPITTER};
    realm_core::KINDS.get(usize::from(kind)).is_some_and(|k| k.beh & (SPITTER | LOBBER) != 0)
}

fn hero_frame(class: u8, race: u8) -> usize {
    usize::from(class).min(HERO_CLASSES - 1) * HERO_RACES + usize::from(race).min(HERO_RACES - 1)
}

/// `id, x, y, picture, flags` for every live monster in `r`, by id.
#[cfg(test)]
pub fn monsters_in(f: &Field, r: SubRect) -> Vec<i32> {
    let m = f.monsters();
    let mut out = Vec::new();
    for i in 0..m.hp.len() {
        if m.hp[i] > 0 && r.contains(m.x[i], m.y[i]) {
            let flags = if m.is_elite(i) { MON_ELITE } else { 0 } | if m.hurt[i] != 0 { MON_HURT } else { 0 };
            out.extend_from_slice(&[i as i32, m.x[i], m.y[i], monster_frame(m.kind[i]) as i32, flags]);
        }
    }
    out
}

/// `id, x, y, class, race, flags` for every present player in `r`, by id.
#[cfg(test)]
pub fn players_in(f: &Field, r: SubRect, me: Option<u16>) -> Vec<i32> {
    let mut out = Vec::new();
    for (i, p) in f.players().iter().enumerate() {
        if p.present && r.contains(p.x, p.y) {
            let flags = [(p.facing_left, PLY_LEFT), (p.moving, PLY_MOVING), (p.hurt, PLY_HURT), (!p.alive(), PLY_DEAD), (me == Some(i as u16), PLY_ME)]
                .iter()
                .fold(0, |a, &(on, bit)| if on { a | bit } else { a });
            out.extend_from_slice(&[i as i32, p.x, p.y, (hero_frame(p.class, p.race) / 4) as i32, i32::from(p.race), flags]);
        }
    }
    out
}

/// Floats per figure in a draw buffer: a 2D transform (8), a colour (4), custom data (4: the offset back to
/// the previous position in px divided by the figure's scale, the atlas frame, a bob seed that is 0 for a
/// figure standing still).
pub const STRIDE: usize = 16;
// The tints, sizes and the blend limit are the look rules' (realm-show, hot in a dev run: src/show.rs).
#[cfg(test)]
use realm_show::{BLEND_MAX_PX, WHITE};
use crate::show;
/// Bob seeds run 1..=BOB_SEEDS so neighbours bob out of step.
const BOB_SEEDS: usize = 31;
/// Instance float 14 is `kind + STATE_STEP * state` (128 since 15 Dec 2026) and float 15 is `bob + BOB_STEP * age` (age in ticks since
/// the state began; heroes are always state 0, age 0). The shader (figures.gdshader) decodes both.
pub const STATE_STEP: usize = 128;
// Every entry (the kinds, then the bosses' art slots) must stay under STATE_STEP, or a boss's entry would read as
// another state's (15 Dec 2026: 53 kinds and 12 slots passed 64).
const _: () = assert!(MONSTER_FRAMES + BOSS_ART < STATE_STEP);
pub const BOB_STEP: usize = 32;
/// States: the walk strip (or a still), the attack, hit and die strips.
pub const ST_WALK: usize = 0;
pub const ST_ATK: usize = 1;
pub const ST_HIT: usize = 2;
pub const ST_DIE: usize = 3;
/// Emote 1..8 is state `ST_EMOTE + emote - 1`; its age is the strip's frame (`realm_core::emote::frame`).
pub const ST_EMOTE: usize = 4;
/// Ticks a hit strip plays (FieldAnim.HIT_S 0.15 s at 20 a second), an attack strip 6 (ATK_S 0.3), a die strip
/// (DIE_S 0.6): the shader spreads the strip's frames over them.
pub const HIT_TICKS: u32 = 3;
pub const DIE_TICKS: u32 = 12;
/// A corpse holds the die strip's last frame this many ticks more, fading out.
pub const FADE_TICKS: u32 = 8;
/// The core keeps no attack timer for monsters: one within this many px of a living hero is attacking (the
/// core's contact reach is 20 px), repeating its strip every ATK_PERIOD ticks (the core's contact cadence).
const ATTACK_PX: i32 = 24;
const ATK_PERIOD: u32 = 10;

/// Where each id stood at the last call, and in which call.
#[derive(Default)]
struct Seen {
    x: Vec<i32>,
    y: Vec<i32>,
    call: Vec<u32>,
    /// Which way each id last moved sideways: -1 left, 1 right (a monster is drawn mirrored by it).
    face: Vec<f32>,
    /// The call at which each id was last hurt (monsters only).
    hit_at: Vec<u32>,
    /// Each id's health at the last call (monsters only): the damage numbers are the drop since.
    hp: Vec<u32>,
    now: u32,
}

/// A caster's pose from its spell (slot, ticks into its attack strip): an aiming caster holds the strip's first
/// frame and ends it as the bolt is loosed; one that spat acid or laid a rune plays it once from the cast.
fn cast_pose(s: &realm_core::Spell) -> Option<(u32, u32)> {
    let age = u32::from(s.total.saturating_sub(s.left));
    match s.what {
        realm_core::S_AIM | realm_core::S_DRAW | realm_core::S_CALL | realm_core::S_FLINE | realm_core::S_RAISE | realm_core::S_PAIM => {
            Some((s.who, ATK_PERIOD.saturating_sub(u32::from(s.left))))
        }
        realm_core::S_GLOB | realm_core::S_RUNE | realm_core::S_AXE | realm_core::S_BOMB if age < ATK_PERIOD => Some((s.who, age)),
        _ => None,
    }
}

/// A monster that died in view: drawn playing its die strip where it fell, until it has faded.
struct Ghost {
    x: i32,
    y: i32,
    frame: usize,
    scale: f32,
    face: f32,
    born: u32,
}

impl Seen {
    fn begin(&mut self, ids: usize) {
        self.now += 1;
        if self.call.len() < ids {
            self.x.resize(ids, 0);
            self.y.resize(ids, 0);
            self.call.resize(ids, 0);
            self.face.resize(ids, 1.0);
            self.hit_at.resize(ids, 0);
            self.hp.resize(ids, 0);
        }
    }

    /// The offset (px) from `x, y` back to where `id` stood at the previous call, or zero.
    fn back(&mut self, id: usize, x: i32, y: i32) -> (f32, f32) {
        let [bx, by] = show::back_offset(self.x[id] - x, self.y[id] - y, SUB, self.call[id] + 1 == self.now);
        let back = (bx, by);
        (self.x[id], self.y[id], self.call[id]) = (x, y, self.now);
        if back.0 > 0.0 {
            self.face[id] = -1.0;
        } else if back.0 < 0.0 {
            self.face[id] = 1.0;
        }
        back
    }
}

/// The previous positions behind the draw buffers.
#[derive(Default)]
pub struct DrawState {
    monsters: Seen,
    players: Seen,
    order: Vec<(i32, u32)>,
    ghosts: Vec<Ghost>,
    /// The running boss's slot and art frame, kept so its ghost is drawn with its own art after it dies.
    boss_at: Option<(usize, usize)>,
    /// The last `monsters` call's barred monsters within BAR_RADIUS_PX of the view's centre: the same 16 floats
    /// a figure as the monster buffer (figures_bar.gdshader reads them), in the same order.
    pub bars: Vec<f32>,
    /// The last `monsters` call's damage numbers: 4 ints a row, `[x px, y px, amount, rank]` (rank 0 common,
    /// 1 elite, 2 champion, 3 boss; +4 when the blow killed; +8 when a blow of `me` on it was a critical hit
    /// this tick), at most `DAMAGE_ROWS_MAX`, nearest the view's centre first kept. The client floats them up and
    /// fades them (field_fx.gd).
    pub damage: Vec<i32>,
    /// This client's hero (her own critical hits mark the damage numbers), set before each `monsters` call.
    pub me: Option<u16>,
    /// The field's terrain cells, shared by every frame until the terrain changes (its hash and its bytes).
    pub terrain: (u64, std::sync::Arc<Vec<u8>>),
}

/// Damage numbers drawn a call at most (the rest of a horde's hits are left out, nearest kept).
pub const DAMAGE_ROWS_MAX: usize = 48;

/// Health bars are drawn only for monsters within this many px of the view's centre (the camera follows the
/// hero): the bars' MultiMesh holds just those, so a full horde on screen costs the bar pass a few hundred
/// instances instead of every drawn monster (measured 27 Nov: a bar pass over 20,000 drawn monsters added 30 % to
/// their render on the build machine; docs/realm/client.md "Health bars").
pub const BAR_RADIUS_PX: i64 = 480;

/// A health bar rides in the tint's alpha (`realm_show::with_bar`).
pub fn with_bar(tint: [f32; 4], hp: u32, max: u32, always: bool) -> [f32; 4] {
    show::with_bar(tint, hp, max, always)
}

/// One figure into a draw buffer. The shader moves vertices before the instance's transform scales them, so
/// the offset back to the previous position goes in divided by the scale (a figure facing left has -1).
/// A monster's state as the look rules read it (`realm_show::status`).
fn look_status(m: &realm_core::Monsters, i: usize) -> u32 {
    use realm_show::status as st;
    let on = |b: bool, bit: u32| if b { bit } else { 0 };
    on(m.hurt[i] != 0, st::HURT)
        | on(m.curse[i] != 0, st::CURSED)
        | on(m.stun[i] != 0 && m.flags[i] & (realm_core::RARE | realm_core::tables::CAMP) == 0, st::STUNNED)
        | on(m.slow[i] != 0, st::SLOWED)
        | on(m.is_elite(i), st::ELITE)
        | on(m.is_champion(i), st::CHAMP)
}

/// A monster's rank for its damage number: 0 common, 1 elite, 2 champion, 3 boss.
fn rank_of(m: &realm_core::Monsters, i: usize) -> i32 {
    if m.is_boss(i) {
        3
    } else if m.is_champion(i) {
        2
    } else if m.is_elite(i) {
        1
    } else {
        0
    }
}

/// A hero's colour in the players' buffer: not a tint but her look for figures_hero.gdshader. The renderer keeps
/// a colour as half floats, which hold eleven bits exactly, so the look's first 28 bits go ten, ten and eight to
/// red, green and blue as n / 1024, blue's bits 8 and 9 say she is hurt or dead, and alpha is 1 - n / 1024 for n her
/// worn armour tier (bits 28..30) in bits 0..2 and her gear layers (`gear_layers`) from bit 3.
pub const LOOK_HURT: u32 = 1 << 8;
pub const LOOK_DEAD: u32 = 1 << 9;

pub fn look_tint(look: u32, gear: u32, hurt: bool, dead: bool) -> [f32; 4] {
    let l = look & ((1 << realm_core::looks::BITS) - 1);
    let flags = if dead { LOOK_DEAD } else if hurt { LOOK_HURT } else { 0 };
    // The armour tier she wears (bits 28..30) and her gear layers ride in alpha.
    let worn = (l >> 28) & 7;
    let a = worn | (gear & 63) << 3;
    [(l & 1023) as f32 / 1024.0, (l >> 10 & 1023) as f32 / 1024.0, ((l >> 20 & 255) | flags) as f32 / 1024.0, 1.0 - a as f32 / 1024.0]
}

/// The gear layers the hero shader lays on her (`realm_core::wears`): her armour set's (0 her class's own outfit, 1..4
/// CLOTH to PLATE) in bits 0..2, her weapon's place in her class's grip list in bits 3..5.
pub fn gear_layers(class: u8, wears: u32) -> u32 {
    u32::from(realm_core::wears::set_layer(wears)) | u32::from(realm_core::wears::weapon_layer(class, wears)) << 3
}

fn put(out: &mut Vec<f32>, x: i32, y: i32, sx: f32, sy: f32, tint: [f32; 4], back: (f32, f32), frame: usize, bob: usize) {
    put_state(out, x, y, sx, sy, tint, back, frame, ST_WALK, bob, 0);
}

/// How many of each night kind (`NIGHTS`, kinds 42 to 44, in that order; never the bands after them) a monster buffer draws alive (not on its
/// death strip): the client sounds a pack as it comes into view.
pub fn night_seen(buf: &[f32]) -> Vec<i32> {
    let first = usize::from(realm_core::tables::NIGHT_FIRST);
    let mut out = vec![0; realm_core::tables::NIGHTS.len()];
    for c in buf.chunks_exact(STRIDE) {
        let (state, entry) = (c[14] as usize / STATE_STEP, c[14] as usize % STATE_STEP);
        if state != ST_DIE && (first..first + out.len()).contains(&entry) {
            out[entry - first] += 1;
        }
    }
    out
}

#[allow(clippy::too_many_arguments)]
fn put_state(out: &mut Vec<f32>, x: i32, y: i32, sx: f32, sy: f32, tint: [f32; 4], back: (f32, f32), frame: usize, state: usize, bob: usize, age: u32) {
    let (fx, fy) = (x as f32 / SUB as f32, y as f32 / SUB as f32);
    out.extend_from_slice(&[sx, 0.0, 0.0, fx, 0.0, sy, 0.0, fy]);
    out.extend_from_slice(&tint);
    out.extend_from_slice(&[back.0 / sx, back.1 / sy, (frame + STATE_STEP * state) as f32, (bob + BOB_STEP * age as usize) as f32]);
}

impl DrawState {
    /// Every live monster in `r`, deepest first: frame = kind, elites larger and gold, hurt ones red. A monster
    /// hurt in the last HIT_TICKS calls shows its hit strip, one within reach of a living hero its attack strip,
    /// and one that was drawn at the previous call but is dead now stays as a ghost on its die strip (all read
    /// from the field; the field keeps no clock for them, so this buffer does).
    pub fn monsters(&mut self, f: &Field, r: SubRect) -> Vec<f32> {
        let m = f.monsters();
        self.monsters.begin(m.hp.len());
        let now = self.monsters.now;
        let n = m.hp.len();
        if let Some(b) = f.boss() {
            self.boss_at = boss_frame(f, b.slot as usize).map(|fr| (b.slot as usize, fr));
        } else if self.boss_at.is_some_and(|(slot, _)| slot < n && m.hp[slot] > 0 && !m.is_boss(slot)) {
            self.boss_at = None; // the slot was taken by an ordinary monster
        }
        let mut dmg: Vec<(i32, i32, u32, i32)> = Vec::new();
        // Her own critical hits of the last tick (the field's list is short: crits are a share of her blows).
        let mut crits: Vec<u32> = f.crits().iter().filter(|c| Some(c.1) == self.me).map(|c| c.0).collect();
        crits.sort_unstable();
        let crit = |i: usize| if crits.binary_search(&(i as u32)).is_ok() { 8 } else { 0 };
        // Deaths since the last call, from where they stood.
        for i in 0..n {
            if m.hp[i] == 0 && self.monsters.call[i] != 0 && self.monsters.call[i] + 1 == now {
                let (x, y) = (self.monsters.x[i], self.monsters.y[i]);
                let s = show::monster_scale(look_status(m, i));
                let frame = match self.boss_at {
                    Some((slot, fr)) if slot == i => fr,
                    _ => monster_frame(m.kind[i]),
                };
                self.ghosts.push(Ghost { x, y, frame, scale: s, face: self.monsters.face[i], born: now });
                let last = self.monsters.hp[i];
                if last > 0 && r.contains(x, y) {
                    dmg.push((x, y, last, rank_of(m, i) + 4 + crit(i)));
                }
            }
        }
        self.ghosts.retain(|g| now - g.born < DIE_TICKS + FADE_TICKS);
        let heroes: Vec<(i32, i32)> = f.players().iter().filter(|p| p.present && p.alive()).map(|p| (p.x, p.y)).collect();
        let mut casting: Vec<(u32, u32)> = f.spells().iter().filter_map(cast_pose).collect();
        casting.sort_unstable();
        let reach = ATTACK_PX as i64 * SUB as i64;
        self.bars.clear();
        let (cx, cy) = ((r.x0 as i64 + r.x1 as i64) / 2, (r.y0 as i64 + r.y1 as i64) / 2);
        let bar_r = BAR_RADIUS_PX * SUB as i64;
        self.order.clear();
        for i in 0..n {
            if m.hp[i] > 0 && r.contains(m.x[i], m.y[i]) {
                self.order.push((m.y[i], i as u32));
            }
        }
        for (k, g) in self.ghosts.iter().enumerate() {
            if r.contains(g.x, g.y) {
                self.order.push((g.y, (n + k) as u32));
            }
        }
        self.order.sort_unstable();
        let mut out = Vec::with_capacity(self.order.len() * STRIDE);
        for &(_, id) in &self.order {
            let i = id as usize;
            if i >= n {
                let g = &self.ghosts[i - n];
                let age = now - g.born;
                let fade = age.saturating_sub(DIE_TICKS) as f32 / FADE_TICKS as f32;
                let tint = show::ghost_tint(fade);
                put_state(&mut out, g.x, g.y, g.scale * g.face, g.scale, tint, (0.0, 0.0), g.frame, ST_DIE, 0, age);
                continue;
            }
            let st = look_status(m, i);
            let s = show::monster_scale(st);
            let tint = show::monster_tint(st);
            let (elite, champ) = (st & realm_show::status::ELITE != 0, st & realm_show::status::CHAMP != 0);
            let tint = with_bar(tint, m.hp[i], m.max_hp(i), elite || champ || m.is_boss(i));
            let seen_last = self.monsters.call[i] != 0 && self.monsters.call[i] + 1 == now;
            if seen_last && m.hp[i] < self.monsters.hp[i] {
                dmg.push((m.x[i], m.y[i], self.monsters.hp[i] - m.hp[i], rank_of(m, i) + crit(i)));
            }
            self.monsters.hp[i] = m.hp[i];
            let back = self.monsters.back(i, m.x[i], m.y[i]);
            if m.hurt[i] != 0 {
                self.monsters.hit_at[i] = now;
            }
            // A monster that moved since the last call steps through its walk frames, out of step with its
            // neighbours by its slot; one standing still shows frame 0.
            let bob = if back != (0.0, 0.0) { 1 + i % BOB_SEEDS } else { 0 };
            let since_hit = now - self.monsters.hit_at[i];
            let (state, age) = if self.monsters.hit_at[i] != 0 && since_hit < HIT_TICKS {
                (ST_HIT, since_hit)
            } else if let Ok(k) = casting.binary_search_by_key(&(i as u32), |c| c.0) {
                // A caster in its spell's wind-up.
                (ST_ATK, casting[k].1)
            } else if m.stun[i] == 0 && ranged(m.kind[i]) && back == (0.0, 0.0) && (1..ATK_PERIOD as u8).contains(&m.timer[i]) {
                // A spitter or lobber standing to throw: its strip ends on the tick it lets go (its timer at 0).
                (ST_ATK, ATK_PERIOD - m.timer[i] as u32)
            } else if m.stun[i] == 0 && heroes.iter().any(|&(hx, hy)| {
                let (dx, dy) = ((hx - m.x[i]) as i64, (hy - m.y[i]) as i64);
                dx * dx + dy * dy <= reach * reach
            }) {
                (ST_ATK, (now + i as u32) % ATK_PERIOD)
            } else {
                (ST_WALK, 0)
            };
            put_state(&mut out, m.x[i], m.y[i], s * self.monsters.face[i], s, tint, back, boss_frame(f, i).unwrap_or_else(|| monster_frame(m.kind[i])), state, bob, age);
            let (dx, dy) = (m.x[i] as i64 - cx, m.y[i] as i64 - cy);
            if tint[3] < 1.0 && dx * dx + dy * dy <= bar_r * bar_r {
                self.bars.extend_from_slice(&out[out.len() - STRIDE..]);
            }
        }
        // Nearest the view's centre first, then by position so the cut is the same on every client.
        dmg.sort_unstable_by_key(|&(x, y, _, _)| {
            let (dx, dy) = (x as i64 - cx, y as i64 - cy);
            (dx * dx + dy * dy, y, x)
        });
        dmg.truncate(DAMAGE_ROWS_MAX);
        self.damage.clear();
        for (x, y, amount, rank) in dmg {
            self.damage.extend_from_slice(&show::damage_row(x / SUB, y / SUB, amount, rank));
        }
        out
    }

    /// Every present player in `r` but `me`, deepest first: frame = class * `HERO_RACES` + race, flipped when
    /// facing left; the colour is her look with the hurt and dead flags (`look_tint`), which the hero shader
    /// draws her by (red when hurt, faded while dead).
    pub fn players(&mut self, f: &Field, r: SubRect, me: Option<u16>) -> Vec<f32> {
        let ps = f.players();
        self.players.begin(ps.len());
        self.order.clear();
        for (i, p) in ps.iter().enumerate() {
            if p.present && me != Some(i as u16) && r.contains(p.x, p.y) {
                self.order.push((p.y, i as u32));
            }
        }
        self.order.sort_unstable();
        let mut out = Vec::with_capacity(self.order.len() * STRIDE);
        for &(_, id) in &self.order {
            let i = id as usize;
            let p = &ps[i];
            let tint = look_tint(realm_core::looks::shown(p.race, p.class, p.sheet.look), gear_layers(p.class, p.sheet.wears), p.hurt, !p.alive());
            let back = self.players.back(i, p.x, p.y);
            let sx = if p.facing_left { -1.0 } else { 1.0 };
            let bob = if p.moving && p.alive() { 1 + i % BOB_SEEDS } else { 0 };
            if p.emote != 0 && p.alive() {
                let age = realm_core::emote::frame(p.emote, p.emote_age);
                put_state(&mut out, p.x, p.y, sx, 1.0, tint, back, hero_frame(p.class, p.race), ST_EMOTE + usize::from(p.emote) - 1, 0, age);
                continue;
            }
            // In the saddle (`realm_core::ride`): still, where the mount's saddle is, and the mount drawn over her
            // by FieldBeasts.
            if realm_core::ride::riding(p) {
                let (dx, dy) = ride_lift(p.sheet.mount, p.race);
                let (x, y) = (p.x + (dx * sx * SUB as f32) as i32, p.y - (dy * SUB as f32) as i32);
                // Age 1 on the walk tells figures_hero.gdshader she sits: no drop for her feet.
                put_state(&mut out, x, y, sx, 1.0, tint, back, hero_frame(p.class, p.race), ST_WALK, 0, 1);
                continue;
            }
            put(&mut out, p.x, p.y, sx, 1.0, tint, back, hero_frame(p.class, p.race), bob);
        }
        out
    }
}

/// Floats a row of `beasts`.
pub const BEAST_ROW: usize = 8;
/// Set in a beast row's mount while the mount is coming.
pub const SUMMONING: f32 = 128.0;

/// The stable's beasts of the heroes in view (her own too), by hero id: `[id, x px, y px, mount (+ SUMMONING while
/// it comes; 0 on foot), pet, faces left, moving, alive]`. A hero with neither shows no row.
pub fn beasts(f: &Field, r: SubRect) -> Vec<f32> {
    let mut out = Vec::with_capacity(BEAST_ROW * 8);
    for (i, p) in f.players().iter().enumerate() {
        if !p.present || !r.contains(p.x, p.y) {
            continue;
        }
        let mount = match realm_core::ride::ride_state(p) {
            realm_core::ride::RIDING => f32::from(p.sheet.mount),
            realm_core::ride::SUMMONING => f32::from(p.sheet.mount) + SUMMONING,
            _ => 0.0,
        };
        if mount == 0.0 && p.sheet.pet == 0 {
            continue;
        }
        let b = |v: bool| if v { 1.0 } else { 0.0 };
        out.extend_from_slice(&[i as f32, p.x as f32 / SUB as f32, p.y as f32 / SUB as f32, mount, f32::from(p.sheet.pet), b(p.facing_left), b(p.moving), b(p.alive())]);
    }
    out
}

/// Where a rider sits on each mount, per race: (x, y up) in field px (`set_ride_lifts`).
static RIDE_LIFTS: std::sync::Mutex<Vec<f32>> = std::sync::Mutex::new(Vec::new());

pub fn set_ride_lifts(v: &[f32]) {
    *RIDE_LIFTS.lock().unwrap() = v.to_vec();
}

/// A rider's place over her feet on mount `m` (1..), race `race`; (0, 0) when the client has not said.
pub fn ride_lift(m: u8, race: u8) -> (f32, f32) {
    let v = RIDE_LIFTS.lock().unwrap();
    let i = ((m as usize).saturating_sub(1) * HERO_RACES + race as usize) * 2;
    v.get(i..i + 2).map_or((0.0, 0.0), |s| (s[0], s[1]))
}

#[cfg(test)]
mod tests {
    use super::*;
    use realm_core::{Config, Outing, Sheet, FIELD};

    /// Frames in the hero atlas (class x race).
    const HERO_FRAMES: usize = HERO_CLASSES * HERO_RACES;

    fn join(f: &mut Field, class: u8, race: u8, x: i32, y: i32) -> u16 {
        f.join(&Sheet::bench(1 + class, race, 1), &Outing::new(), x, y)
    }

    const ALL: SubRect = SubRect { x0: 0, y0: 0, x1: FIELD, y1: FIELD };

    fn busy_field() -> Field {
        let mut f = Field::new(9, Config { monsters: 3000, threads: 1 });
        for k in 0..6 {
            join(&mut f, k as u8 % 5, k as u8 % 4, FIELD / 2 + k * 40 * SUB, FIELD / 2);
        }
        for t in 0..60u32 {
            f.step(&[1, 2, 3, 4, 5, (t % 9) as u8]);
        }
        f
    }

    #[test]
    fn the_night_kinds_in_a_buffer_are_counted_alive_only() {
        let first = usize::from(realm_core::tables::NIGHT_FIRST);
        let mut buf = Vec::new();
        let white = [1.0; 4];
        put(&mut buf, 0, 0, 1.0, 1.0, white, (0.0, 0.0), 3, 0);
        put(&mut buf, 0, 0, 1.0, 1.0, white, (0.0, 0.0), first, 4);
        put_state(&mut buf, 0, 0, 1.0, 1.0, white, (0.0, 0.0), first, ST_ATK, 2, 5);
        put_state(&mut buf, 0, 0, 1.0, 1.0, white, (0.0, 0.0), first + 1, ST_DIE, 0, 3);
        put_state(&mut buf, 0, 0, 1.0, 1.0, white, (0.0, 0.0), first + 2, ST_HIT, 0, 1);
        // A boss's frame comes after the kinds' and is none of them.
        put(&mut buf, 0, 0, 1.0, 1.0, white, (0.0, 0.0), MONSTER_FRAMES, 0);
        assert_eq!(night_seen(&buf), vec![2, 0, 1], "two werewolves, a dying ghost that no longer counts, a vampire");
        assert_eq!(night_seen(&[]), vec![0; realm_core::tables::NIGHTS.len()]);
        // The bands come after the night kinds and are none of them.
        let mut bands = Vec::new();
        put(&mut bands, 0, 0, 1.0, 1.0, white, (0.0, 0.0), usize::from(realm_core::tables::BAND_FIRST), 0);
        assert_eq!(night_seen(&bands), vec![0, 0, 0]);
        assert_eq!(realm_core::KINDS[first].name, "werewolf");
    }

    #[test]
    fn the_reads_are_sorted_by_id_and_inside_the_rect() {
        let f = busy_field();
        let half = SubRect { x0: FIELD / 2 - 600 * SUB, y0: FIELD / 2 - 600 * SUB, x1: FIELD / 2, y1: FIELD / 2 + 600 * SUB };
        let ms = monsters_in(&f, half);
        assert!(ms.len() > 5 * 50, "only {} monsters in view", ms.len() / 5);
        assert!(ms.chunks(5).zip(ms.chunks(5).skip(1)).all(|(a, b)| a[0] < b[0]));
        assert!(ms.chunks(5).all(|m| half.contains(m[1], m[2]) && (0..MONSTER_FRAMES as i32).contains(&m[3])));
        // No cap: every live monster comes back for the whole field.
        assert_eq!(monsters_in(&f, ALL).len() / 5, f.monster_count() as usize);
        let ps = players_in(&f, ALL, Some(2));
        assert_eq!(ps.len() / 6, 6);
        assert!(ps.chunks(6).zip(ps.chunks(6).skip(1)).all(|(a, b)| a[0] < b[0]));
        assert_eq!(ps.chunks(6).filter(|p| p[5] & PLY_ME != 0).map(|p| p[0]).collect::<Vec<_>>(), vec![2]);
    }

    #[test]
    fn an_emoting_hero_is_drawn_in_her_emote_strip_at_its_frame() {
        let mut f = busy_field();
        let wave = realm_core::emote::ask(0, 1);
        f.step(&[wave, 0, 0, 0, 0, 0]);
        f.step(&[wave, 0, 0, 0, 0, 0]);
        let mut d = DrawState::default();
        let buf = d.players(&f, ALL, Some(5));
        let first = &buf[..STRIDE];
        assert_eq!(first[14] as usize / STATE_STEP, ST_EMOTE, "WAVE is the first emote strip");
        assert_eq!(first[14] as usize % STATE_STEP, hero_frame(f.players()[0].class, f.players()[0].race));
        assert_eq!(first[15] as u32 / BOB_STEP as u32, realm_core::emote::frame(1, f.players()[0].emote_age));
        assert!(buf.chunks(STRIDE).skip(1).all(|c| (c[14] as usize) < STATE_STEP), "the others stand as ever");
    }

    #[test]
    fn the_draw_buffer_blends_from_the_previous_call() {
        let mut f = busy_field();
        let mut d = DrawState::default();
        let first = d.monsters(&f, ALL);
        assert_eq!(first.len(), f.monster_count() as usize * STRIDE);
        assert!(first.chunks(STRIDE).all(|c| c[12] == 0.0 && c[13] == 0.0), "nothing to blend from on the first call");
        let before: std::collections::HashMap<u32, (f32, f32)> =
            monsters_in(&f, ALL).chunks(5).map(|m| (m[0] as u32, (m[1] as f32 / SUB as f32, m[2] as f32 / SUB as f32))).collect();
        f.step(&[1u16, 2, 3, 4, 5, 6]);
        let next = d.monsters(&f, ALL);
        let now = monsters_in(&f, ALL);
        let mut blended = 0;
        // A monster steps its walk frames (a bob seed) exactly when it has an offset back to blend from.
        let walking = |c: &[f32]| c[14] < STATE_STEP as f32;
        assert!(next.chunks(STRIDE).filter(|c| walking(c)).all(|c| (c[15] > 0.0) == (c[12] != 0.0 || c[13] != 0.0) && c[15] <= BOB_SEEDS as f32));
        assert!(first.chunks(STRIDE).filter(|c| walking(c)).all(|c| c[15] == 0.0), "standing monsters show frame 0");
        // Depth order: feet lower on screen come later.
        assert!(next.chunks(STRIDE).zip(next.chunks(STRIDE).skip(1)).all(|(a, b)| a[7] <= b[7]));
        for m in now.chunks(5) {
            let (x, y) = (m[1] as f32 / SUB as f32, m[2] as f32 / SUB as f32);
            let c = next.chunks(STRIDE).find(|c| (c[3] - x).abs() < 1e-3 && (c[7] - y).abs() < 1e-3).expect("drawn");
            match before.get(&(m[0] as u32)) {
                Some(&(px, py)) if (px - x).abs().max((py - y).abs()) <= BLEND_MAX_PX as f32 => {
                    // Scaled back by the transform, the offset lands on the previous position.
                    assert!((c[12] * c[0] - (px - x)).abs() < 1e-3 && (c[13] * c[5] - (py - y)).abs() < 1e-3);
                    blended += 1;
                }
                _ => assert!(c[12] == 0.0 && c[13] == 0.0),
            }
        }
        // Nearly every monster was there a tick ago and moved a step: all of those blend.
        assert!(blended > 300 && blended * 10 >= now.len() / 5 * 9, "{blended} of {} blended", now.len() / 5);
    }

    #[test]
    fn a_flipped_figure_blends_the_right_way() {
        let mut f = Field::new(9, Config { monsters: 0, threads: 1 });
        join(&mut f, 0, 0, FIELD / 2, FIELD / 2);
        let other = join(&mut f, 1, 1, FIELD / 2 + 100 * SUB, FIELD / 2);
        let mut d = DrawState::default();
        d.players(&f, ALL, Some(0));
        // West: the player faces left (scale -1) and was one step to the right of where it is now.
        let was = f.players()[other as usize].x;
        f.step(&[0u16, 5]);
        let walked = (was - f.players()[other as usize].x) as f32 / SUB as f32;
        assert!(walked > 2.0, "{walked}");
        let b = d.players(&f, ALL, Some(0));
        assert_eq!(b[0], -1.0);
        assert!((b[12] * b[0] - walked).abs() < 1e-3, "{}", b[12]);
    }

    #[test]
    fn a_hero_with_a_pet_has_a_beast_row_and_her_mount_shows_while_it_comes_and_carries_her() {
        let mut f = Field::new(9, Config { monsters: 0, threads: 1 });
        join(&mut f, 0, 0, FIELD / 2, FIELD / 2);
        let mut s = Sheet::bench(2, 0, 1);
        (s.mount, s.pet) = (2, 3);
        let rider = f.join(&s, &Outing::new(), FIELD / 2 + 100 * SUB, FIELD / 2);
        let rows = beasts(&f, ALL);
        assert_eq!(rows.len(), BEAST_ROW, "one row: the hero with no beast has none");
        assert_eq!((rows[0], rows[3], rows[4]), (f32::from(rider), 0.0, 3.0), "on foot: her pet only");
        f.step(&[0u16, realm_core::ride::ride_ask(0)]);
        assert_eq!(beasts(&f, ALL)[3], 2.0 + SUMMONING, "her mount is coming");
        for _ in 0..realm_core::tables::RIDE_SUMMON_TICKS {
            f.step(&[0u16, 0]);
        }
        assert_eq!(beasts(&f, ALL)[3], 2.0, "she rides");
        let seen = DrawState::default().players(&f, ALL, Some(0));
        assert_eq!(seen[15] as usize, BOB_STEP, "a rider is a still walk of age 1 (the shader drops no feet)");
        let foot = DrawState::default().players(&f, ALL, Some(rider));
        assert_eq!(foot[15] as usize, 0, "on foot and standing: age 0");
        set_ride_lifts(&[0.0; 2 * 2 * HERO_RACES].iter().enumerate().map(|(i, _)| if i == 2 * HERO_RACES { 1.0 } else { 7.0 }).collect::<Vec<f32>>());
        assert_eq!(ride_lift(2, 0), (1.0, 7.0), "the lift of mount 2, race 0");
        set_ride_lifts(&[]);
        assert_eq!(ride_lift(2, 0), (0.0, 0.0), "none said: no lift");
    }

    fn lone(hero_at: Option<i32>) -> (Field, usize) {
        let mut f = Field::new(9, Config { monsters: 1, threads: 1 });
        join(&mut f, 1, 0, hero_at.unwrap_or(100) * SUB, 100 * SUB);
        let m = f.monsters_mut();
        (m.x[0], m.y[0], m.hp[0]) = (2000 * SUB, 2000 * SUB, 50);
        (f, 0)
    }

    fn states(b: &[f32]) -> Vec<(usize, usize, u32)> {
        b.chunks(STRIDE).map(|c| (c[14] as usize / STATE_STEP, c[14] as usize % STATE_STEP, c[15] as u32 / BOB_STEP as u32)).collect()
    }

    #[test]
    fn a_monster_far_from_heroes_walks_and_one_in_reach_attacks() {
        let (mut f, _) = lone(None);
        let mut d = DrawState::default();
        assert_eq!(states(&d.monsters(&f, ALL)), vec![(ST_WALK, 0, 0)], "no strips needed for the old look");
        let m = f.monsters_mut();
        (m.x[0], m.y[0]) = (110 * SUB, 100 * SUB);
        let a = states(&d.monsters(&f, ALL));
        assert_eq!((a[0].0, a[0].1), (ST_ATK, 0));
        assert!(a[0].2 < ATK_PERIOD);
    }

    #[test]
    fn a_spitter_standing_to_throw_winds_up_to_the_tick_it_lets_go() {
        let (mut f, _) = lone(None);
        let mut d = DrawState::default();
        let spitter = realm_core::KINDS.iter().position(|k| k.beh & realm_core::tables::kinds::SPITTER != 0).unwrap() as u8;
        let m = f.monsters_mut();
        (m.kind[0], m.timer[0]) = (spitter, 30);
        d.monsters(&f, ALL);
        assert_eq!(states(&d.monsters(&f, ALL))[0].0, ST_WALK, "far from its next throw it only stands");
        f.monsters_mut().timer[0] = 3;
        assert_eq!(states(&d.monsters(&f, ALL))[0], (ST_ATK, usize::from(spitter), ATK_PERIOD - 3));
        f.monsters_mut().timer[0] = 1;
        assert_eq!(states(&d.monsters(&f, ALL))[0], (ST_ATK, usize::from(spitter), ATK_PERIOD - 1));
        f.monsters_mut().kind[0] = 0;
        assert_eq!(realm_core::KINDS[0].beh & realm_core::tables::kinds::SPITTER, 0);
        assert_eq!(states(&d.monsters(&f, ALL))[0].0, ST_WALK, "a kind that does not throw ignores the timer");
    }

    #[test]
    fn a_blow_shows_its_damage_once_and_a_kill_shows_the_last_blow() {
        let (mut f, _) = lone(None);
        let mut d = DrawState::default();
        d.monsters(&f, ALL);
        assert!(d.damage.is_empty(), "the first call has nothing to compare with");
        let hp = f.monsters().hp[0];
        f.monsters_mut().hp[0] = hp - 7;
        d.monsters(&f, ALL);
        assert_eq!((d.damage.len(), d.damage[2], d.damage[3]), (4, 7, 0), "one row: 7 damage, a common monster");
        d.monsters(&f, ALL);
        assert!(d.damage.is_empty(), "no new blow, no number");
        f.monsters_mut().hp[0] = 0;
        d.monsters(&f, ALL);
        assert_eq!((d.damage[2], d.damage[3]), (hp as i32 - 7, 4), "the killing blow: what was left, marked a kill");
    }

    #[test]
    fn a_hit_plays_for_a_few_calls() {
        let (mut f, _) = lone(None);
        let mut d = DrawState::default();
        d.monsters(&f, ALL);
        f.monsters_mut().hurt[0] = 1;
        assert_eq!(states(&d.monsters(&f, ALL))[0], (ST_HIT, 0, 0));
        f.monsters_mut().hurt[0] = 0;
        assert_eq!(states(&d.monsters(&f, ALL))[0], (ST_HIT, 0, 1));
        assert_eq!(states(&d.monsters(&f, ALL))[0], (ST_HIT, 0, 2));
        assert_eq!(states(&d.monsters(&f, ALL))[0].0, ST_WALK, "back to walking after HIT_TICKS");
    }

    #[test]
    fn a_death_leaves_one_ghost_that_fades_and_expires() {
        let (mut f, _) = lone(None);
        let mut d = DrawState::default();
        assert_eq!(d.monsters(&f, ALL).len(), STRIDE);
        f.monsters_mut().hp[0] = 0;
        let b = d.monsters(&f, ALL);
        assert_eq!(b.len(), STRIDE, "the corpse stays");
        assert_eq!(states(&b)[0], (ST_DIE, 0, 0));
        assert_eq!((b[3], b[7]), (2000.0, 2000.0));
        assert_eq!(b[11], 1.0);
        let mut calls = 1;
        let mut last = b;
        loop {
            let b = d.monsters(&f, ALL);
            if b.is_empty() {
                break;
            }
            assert_eq!(b.len(), STRIDE, "once, not again");
            assert_eq!(states(&b)[0].2, calls);
            last = b;
            calls += 1;
            assert!(calls < 100);
        }
        assert_eq!(calls, DIE_TICKS + FADE_TICKS);
        assert!(last[11] < 0.2, "faded by the end: {}", last[11]);
        assert!(d.monsters(&f, ALL).is_empty(), "never again");
    }

    #[test]
    fn a_monster_that_left_the_view_alive_leaves_no_ghost() {
        let (f, _) = lone(None);
        let mut d = DrawState::default();
        d.monsters(&f, ALL);
        let away = SubRect { x0: 0, y0: 0, x1: 500 * SUB, y1: 500 * SUB };
        assert!(d.monsters(&f, away).is_empty());
    }

    #[test]
    fn a_bar_rides_in_the_alpha_only_for_the_hurt_and_the_ranked() {
        assert_eq!(with_bar(WHITE, 50, 50, false)[3], 1.0, "a whole common monster has no bar");
        assert_eq!(with_bar(WHITE, 50, 50, true)[3], 0.5 + 255.0 / 512.0, "an elite's bar is full");
        assert_eq!(with_bar(WHITE, 25, 50, false)[3], 0.5 + 128.0 / 512.0);
        assert_eq!(with_bar(WHITE, 1, 100_000, false)[3], 0.5 + 1.0 / 512.0, "a living monster's bar is never empty");
        let (mut f, _) = lone(None);
        f.monsters_mut().flags[0] = 0;
        let mx = f.monsters().max_hp(0);
        f.monsters_mut().hp[0] = mx;
        let b = DrawState::default().monsters(&f, ALL);
        assert!(b.chunks(STRIDE).all(|c| c[11] == 1.0), "a fresh monster shows no bar");
        f.monsters_mut().hp[0] /= 2;
        let mut d = DrawState::default();
        let b = d.monsters(&f, ALL);
        assert!(b.chunks(STRIDE).any(|c| c[11] > 0.5 && c[11] < 1.0), "a hurt one does");
        let near = SubRect { x0: 1500 * SUB, y0: 1500 * SUB, x1: 2500 * SUB, y1: 2500 * SUB };
        assert_eq!(d.monsters(&f, near).len(), STRIDE);
        assert_eq!(d.bars.len(), STRIDE, "a hurt one near the view's centre is in the bars' buffer");
        let far = SubRect { x0: 1900 * SUB, y0: 1900 * SUB, x1: 4000 * SUB, y1: 4000 * SUB };
        assert_eq!(d.monsters(&f, far).len(), STRIDE, "drawn");
        assert!(d.bars.is_empty(), "but not its bar: it is over BAR_RADIUS_PX from the centre");
    }

    #[test]
    fn the_player_buffer_leaves_out_this_player() {
        let f = busy_field();
        let mut d = DrawState::default();
        let b = d.players(&f, ALL, Some(0));
        assert_eq!(b.len(), 5 * STRIDE);
        assert!(b.chunks(STRIDE).all(|c| (c[14] as usize) < HERO_FRAMES));
    }

    /// The look a figure's colour carries, read back as the hero shader reads it.
    fn look_in(c: &[f32]) -> (u32, u32) {
        let (r, g, b) = ((c[8] * 1024.0 + 0.5) as u32, (c[9] * 1024.0 + 0.5) as u32, (c[10] * 1024.0 + 0.5) as u32);
        let worn = ((1.0 - c[11]) * 1024.0 + 0.5) as u32 & 7;
        (r | g << 10 | (b & 255) << 20 | worn << 28, b >> 8)
    }

    #[test]
    fn what_she_wears_rides_in_her_colours_alpha() {
        use realm_core::tables::{CLOTH, SCYTHE, SPEAR};
        let w = realm_core::wears::pack(Some(SPEAR), Some(CLOTH), false);
        assert_eq!(gear_layers(6, w), 1 | 1 << 3, "a halberdier in a robe with a spear");
        assert_eq!(gear_layers(6, realm_core::wears::pack(Some(SCYTHE), None, false)), 2 << 3);
        let look = realm_core::looks::with_worn(realm_core::looks::default_look(0, 6).pack(), 5);
        let t = look_tint(look, gear_layers(6, w), false, false);
        let n = ((1.0 - t[3]) * 1024.0 + 0.5) as u32;
        assert_eq!((n & 7, n >> 3), (5, 9));
        assert!((t[3] * 1024.0).fract() == 0.0 && t[3] > 0.0);
    }

    #[test]
    fn a_heros_colour_is_her_look_for_the_hero_shader() {
        use realm_core::looks::{default_look, varied, BITS, SET};
        // Every look survives the half floats a colour is kept in: each part is n / 1024 with n under 1024.
        for seed in 0..300 {
            let look = realm_core::looks::with_worn(varied((seed % 5) as u8, (seed % 7) as u8, seed), (seed % 7) as u8);
            for (hurt, dead, flags) in [(false, false, 0), (true, false, 1), (false, true, 2), (true, true, 2)] {
                let t = look_tint(look, 0, hurt, dead);
                assert!(t[..3].iter().all(|&v| (0.0..1.0).contains(&v) && (v * 1024.0).fract() == 0.0), "{t:?}");
                assert_eq!(look_in(&[[0.0; 8].as_slice(), t.as_slice()].concat()), (look & ((1 << BITS) - 1), flags));
            }
        }
        // In the buffer: a hero who joined with a look of her own is drawn in it, one from before looks in her
        // race and class's own.
        let mut f = Field::new(9, Config { monsters: 0, threads: 1 });
        join(&mut f, 0, 0, FIELD / 2, FIELD / 2);
        let mine = varied(1, 2, 77);
        let mut sheet = Sheet::bench(2, 1, 30);
        sheet.look = mine;
        f.join(&sheet, &Outing::new(), FIELD / 2 + 60 * SUB, FIELD / 2);
        let mut old = Sheet::bench(3, 2, 30);
        old.look = 0x0203;
        f.join(&old, &Outing::new(), FIELD / 2 + 120 * SUB, FIELD / 2 + SUB);
        let mut d = DrawState::default();
        let b = d.players(&f, ALL, Some(0));
        assert_eq!(b.len(), 2 * STRIDE);
        assert_eq!(look_in(&b[..STRIDE]), (mine & !SET, 0));
        assert_eq!(look_in(&b[STRIDE..]), (default_look(2, 3).pack() & !SET, 0));
    }

    /// The entry the shader draws an instance from: its frame without the state (draw.rs `put_state`).
    fn entry_at(buf: &[f32], x: i32, y: i32) -> Option<usize> {
        let (fx, fy) = (x as f32 / SUB as f32, y as f32 / SUB as f32);
        buf.chunks(STRIDE).find(|c| (c[3] - fx).abs() < 1e-3 && (c[7] - fy).abs() < 1e-3).map(|c| c[14] as usize % STATE_STEP)
    }

    /// The running boss is drawn from its art slot after the kinds, the same for a boss the realm clock raised in the
    /// step (how every peer gets one), for a hero who joined from the state while it is up, and for a summoned one.
    #[test]
    fn the_running_boss_is_drawn_from_its_own_art_slot() {
        use realm_core::{field_boss_window, tables::field_boss_of, tables::BOSSES};
        let view = |x: i32, y: i32| SubRect { x0: x - 900 * SUB, y0: y - 600 * SUB, x1: x + 900 * SUB, y1: y + 600 * SUB };
        for field in 0..realm_core::tables::FIELDS.len() as u8 {
            // A field's own boss rising on the clock (rules 8: at the heart, in the step).
            let mut f = Field::open(field, 9, Config { monsters: 400, threads: 1 });
            let (hx, hy) = f.terrain().heart;
            join(&mut f, 1, 0, hx, hy);
            f.set_clock(field_boss_window(field, 3).0 - 2);
            for _ in 0..5 {
                f.step(&[0u16]);
            }
            let which = f.boss().map(|b| b.which).expect("the clock raised the boss");
            assert_eq!(which, field_boss_of(field, 0));
            let (bx, by) = f.boss_pos().unwrap();
            let mut d = DrawState::default();
            let buf = d.monsters(&f, view(hx, hy));
            assert_eq!(entry_at(&buf, bx, by), Some(MONSTER_FRAMES + which as usize), "{} from its slot", BOSSES[which as usize].name);
            // A hero who joins now gets the field's bytes: the boss is in them and drawn the same.
            let g = Field::from_bytes(&f.to_bytes(), 1).expect("state");
            assert_eq!(g.boss(), f.boss());
            let buf = DrawState::default().monsters(&g, view(hx, hy));
            assert_eq!(entry_at(&buf, bx, by), Some(MONSTER_FRAMES + which as usize));
        }
        // A summoned boss (tools) the same, for every boss; one past the art slots would be drawn as its carrier kind.
        for which in 0..BOSSES.len() as u8 {
            let mut f = Field::new(9, Config { monsters: 400, threads: 1 });
            join(&mut f, 1, 0, FIELD / 2, FIELD / 2);
            f.summon_boss(which, 2_000_000, FIELD / 2 + 90 * SUB, FIELD / 2);
            f.step(&[0u16]);
            let (bx, by) = f.boss_pos().unwrap();
            let buf = DrawState::default().monsters(&f, view(FIELD / 2, FIELD / 2));
            let want = if usize::from(which) < BOSS_ART { MONSTER_FRAMES + usize::from(which) } else { usize::from(BOSSES[which as usize].carrier) };
            assert_eq!(entry_at(&buf, bx, by), Some(want));
        }
    }
}
