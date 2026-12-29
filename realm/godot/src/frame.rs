//! One finished tick, ready to draw. The worker thread (`worker.rs`) builds a `Frame` from the follower's
//! field after every batch of ticks it applies; the main thread takes the newest one and hands its parts to
//! GDScript as packed arrays. No Godot types here, so it tests as plain Rust.
//!
//! What a frame holds: the two draw buffers (monsters and the other players), the own hero's numbers for the
//! HUD, effect rows (swings, rings, bolts, zones, drops, shots, statuses, raising), event rows, and the
//! world's state (tide, sites). Effect and event rows are flat floats and ints, `FX_STRIDE` and `EV_STRIDE`
//! to a row, so the boundary to GDScript costs one array each.

use crate::draw::{DrawState, SubRect};
use realm_core::tables::{Act, Shape, NFX, RAISE_NEED, SKILLS};
use realm_core::{cell_of, Event, Field, Hero, CAST1, CAST2, CAST_ULT, CELLS_W, CELL_SHIFT, DIRS, SUB};
use realm_server::client::LockstepClient;

pub const FX_STRIDE: usize = 8;
pub const EV_STRIDE: usize = 8;
/// Effect rows past this many are dropped (a crowd of a thousand heroes all casting).
pub const MAX_FX: usize = 6000;
/// Heroes past this many in one view get no aimed weapon effect (the nearest-monster search costs).
pub const MAX_AIMED: usize = 300;

/// Effect row types, the first float of a row: `[type, x, y, a, b, c, d, e]` in px.
pub mod fx {
    /// An arc toward `a` (rad) of `b` degrees, radius `c` px, class `d`.
    pub const SWING: f32 = 1.0;
    /// A circle on the hero: radius `a`, skill id `b` (-1 the weapon), class `c`.
    pub const RING: f32 = 2.0;
    /// A line to (`a`, `b`), class `c`, burst radius `d`, and `e` 0 for the weapon, 1 + the skill for a volley's.
    pub const BOLT: f32 = 3.0;
    /// A drop's circle: radius `a`, ticks left `b`, the class of the hero whose it is `c`.
    pub const DROP: f32 = 4.0;
    /// A zone: radius `a`, row `b`, ticks left `c`, age `d`.
    pub const ZONE: f32 = 5.0;
    /// A dash from here to (`a`, `b`), skill `c`.
    pub const DASH: f32 = 6.0;
    /// A monster bolt (radius 0) or a circle about to strike: radius `a`, ticks left `b`, velocity px/tick
    /// (`c`, `d`), and `e` 1 for a lobber's throw (it falls from above), 0 for a burster's death.
    pub const SHOT: f32 = 7.0;
    /// A hero with effects running: bit mask over the 16 effect rows in `a`.
    pub const STATUS: f32 = 8.0;
    /// A downed hero: raise progress 0..1 in `a`, seconds left `b`.
    pub const RAISE: f32 = 9.0;
    /// A monster's spell (the core's `Spell`): its stage plus 32 times the caster's kind in `a`, the ticks left of
    /// the stage `b` and the ticks it began with `c`, and in (`d`, `e`) a glob's landing point, an aim's far end,
    /// a bolt's step a tick, else the caster's spot. (x, y) is a glob's start, a bolt's place, else where it lies.
    pub const SPELL: f32 = 10.0;
    /// A boss's blow (`boss_fx`): (x, y) where it lands (a beam's, a lane's and a wall's middle: the boss), the
    /// attack's shape (`realm_core::tables::A_*`) plus 16 x a band's width px in `a`, ticks gone `b` of the warning's
    /// `c` (past it: striking), radius or length `d` px, and `e` the angle in degrees (a beam, a lane, a wall's door).
    pub const BOSS: f32 = 11.0;
}

/// The own hero, for the HUD. Everything an int or a bool; ticks are 20 a second.
#[derive(Clone, Debug, Default)]
pub struct HeroView {
    pub id: i32,
    /// The emote she is doing (1..8, 0 none) and its strip's frame now (`realm_core::emote::frame`).
    pub emote: i32,
    pub emote_frame: i32,
    /// On foot 0, summoning 1, riding 2 (`realm_core::ride`), the ticks left of a summon or a throw's wait, and
    /// her mount and pet from the stable.
    pub ride: i32,
    pub ride_ticks: i32,
    pub mount: i32,
    pub pet: i32,
    pub class: i32,
    pub job: i32,
    pub race: i32,
    pub class_level: i32,
    pub health: i32,
    pub max_health: i32,
    /// Her class level (the saved hero's XP plus what this outing credited), the XP into it and its next step
    /// (0 at 60). There is no field level.
    pub level: i32,
    pub xp: i32,
    pub xp_need: i32,
    pub alive: bool,
    /// Ticks left downed (0: up).
    pub downed: i32,
    /// Raise progress, percent.
    pub raise_pct: i32,
    pub coin: i32,
    /// Per slot (skill 1, skill 2, the ultimate): skill id or -1, ticks of cooldown left, its full length, rank percent.
    pub skills: [[i32; 4]; 3],
    /// Per belt slot: potion id or -1, charges, ticks of rest left.
    pub belt: [[i32; 3]; 3],
    pub fx_mask: i32,
    /// Ticks left of a shrine's blessing (0: none).
    pub blessed: i32,
    /// Ticks of interact held at a waystone, and the waystone she banked at (7 none).
    pub hold: i32,
    pub waystone: i32,
    pub banked: bool,
    pub phoenix_used: bool,
    pub x: f32,
    pub y: f32,
    pub facing_left: bool,
    pub moving: bool,
    /// She carries the BLOOD MARK (rules section 14).
    pub marked: bool,
    /// The class XP she carries and has not banked (rules 7): a fall leaves it at her gravestone.
    pub xp_carried: i32,
    /// Her gravestone (rules 7): ticks left (0: none stands), the field it stands in and where (px), the haul's
    /// coin and the class XP in it, and the ticks she has held interact at it.
    pub grave_left: i32,
    pub grave_field: i32,
    pub grave_x: f32,
    pub grave_y: f32,
    pub grave_coin: i32,
    pub grave_xp: i32,
    pub grave_hold: i32,
    /// Her look as drawn (`realm_core::looks::shown`): her own choices, or her race and class's when she has none.
    pub look: i64,
    /// Her levels in the skills that work nodes (MINING, HARVESTING, HERBLORE, FISHING, RUNECRAFT; rules 6, life
    /// skills): the HUD tells her when a pond asks more FISHING than she has.
    pub gather: [i32; 5],
    /// Rules 2: the stat points spent on her six attributes (her sheet, as the field has it), the points she may spend
    /// now (her banked levels') and the more she would have if she banked what she carries.
    pub points: [i32; 6],
    pub stats: [i32; 6],
    pub unspent: i32,
    pub unspent_carried: i32,
}

/// The field's own state that is not a figure.
#[derive(Clone, Debug, Default)]
pub struct World {
    pub field: i32,
    pub tick: u32,
    /// A tide is running.
    pub tide: bool,
    /// The realm's clock, the tide's and bosses' countdowns and the boss up now (`realm_server::world`).
    pub view: realm_server::world::WorldView,
    /// The gate, the heart, seven waystones and six altars in px: pairs.
    pub sites: Vec<f32>,
    /// The quiet zones (rules 6.1): `x px, y px, radius px, shrine` (shrine -1: a waystone's ward), four a zone.
    pub quiet: Vec<f32>,
    /// The glades (rules 6, peaceful places): `x px, y px, radius px, pond x px, pond y px, pond radius px, bay x px, bay y px, bay radius px`, nine a
    /// glade. Each is one of the quiet zones too.
    pub glades: Vec<f32>,
    /// The vale (rules 6, the vale), the first field's only: `gate x px, gate y px, radius px`, then its teaching
    /// stones, `x px, y px, lesson` three a stone; empty in any other field.
    pub vale: Vec<f32>,
    /// The terrain's cells (`realm_core::tables` WALL, MIRE, ROAD, DARK, QUIET, TAME bits; 512 x 512, row by row) and
    /// their hash: shared, not copied, from frame to frame.
    pub cells: std::sync::Arc<Vec<u8>>,
    pub terrain_hash: u64,
    /// The named rares up now: `x px, y px, ring, health, max health, kind, level`, seven a rare; and their names.
    pub rares: Vec<f32>,
    pub rare_names: Vec<String>,
    /// The cursed chests (rules 6, things to find): `x px, y px, state, seconds left in it`, four a chest.
    pub chests: Vec<f32>,
    /// The curse shrines (rules 6, omens): `x px, y px, state, seconds left in it, hero (-1 none)`, five a shrine.
    pub curses: Vec<f32>,
    /// Seconds this hero's curse has left (0: she bears none), and the Blood Moon's (0: none stands).
    pub curse_left: f32,
    pub moon: f32,
    /// A vault's run (empty in a field): `vault (VAULTS index; 5 the class trial), seconds of the run so far, its
    /// minutes in seconds, the overtime after them in seconds, seconds until its next boss rises (-1 none to come)`.
    pub vault: Vec<f32>,
    /// The field's rite (rules 6, public events): `x px, y px, state, seconds left, kills, goal`, empty while it
    /// waits to be posted.
    pub rite: Vec<f32>,
    /// THE BESET LANTERN (rules 6, public events): `x px, y px, state (1 set down, 2 lit), seconds left, health, max
    /// health, waves come, Brother Moth's x px, y px, health, max health` (his four 0 while he is not up), empty while
    /// none is set down.
    pub lantern: Vec<f32>,
    /// THE DESCENT (rules 10): in a field `0, stair x px, y px`; in the descent's vault `1, floor, phase, seconds
    /// left, hoard, floors cleared, the three blessings offered, who took one (hero ids as bits, the first 24), the
    /// three stones' x, y px, THE WAY UP's x, y px, the floor's level`; empty elsewhere.
    pub descent: Vec<f32>,
    /// The camps (rules 6, things to find): `x px, y px, state, captain x px, captain y px, health, max health,
    /// level`, eight a camp (the captain's four are 0 while it waits).
    pub camps: Vec<f32>,
    /// The gravestones other heroes have standing in this field (rules 7; only its hero takes one back): `x px,
    /// y px, seconds left`, three a stone.
    pub graves: Vec<f32>,
    /// Gravestones are raised and taken back here (a field; never a vault or a duel yard).
    pub graves_here: bool,
    /// The gathering nodes (rules 6, gathering): `x px, y px, kind, state, work done 0..1, the hero working it or -1,
    /// a fishing spot's line (phase 0 none 1 waiting 2 bitten 3 reeling), the reel's marker, zone centre and zone
    /// half width (0..1 of the track) and catch bar (0..1)`, eleven a node.
    pub nodes: Vec<f32>,
    /// The story encounters standing (rules 6, things to find): `x px, y px, kind, state (1 waits, 2 met, 3 leads on,
    /// 4 a trial), hero, seconds left`, six a tale.
    pub tales: Vec<f32>,
    /// Zones, drops and shots in the field (all of them, not just in view).
    pub zones: i32,
    pub drops: i32,
    pub shots: i32,
}

#[derive(Clone, Debug, Default)]
pub struct Frame {
    pub tick: u32,
    pub hash: u64,
    pub joined: bool,
    pub hero_id: i32,
    pub players: i32,
    pub monsters: i32,
    pub monster_buf: Vec<f32>,
    /// The monsters whose health bars are drawn (DrawState::bars), the same format as `monster_buf`.
    pub bar_buf: Vec<f32>,
    /// Damage numbers of this frame (DrawState::damage): `[x px, y px, amount, rank]` rows.
    pub damage: Vec<i32>,
    pub player_buf: Vec<f32>,
    /// The stable's beasts in view (`draw::beasts`).
    pub beasts: Vec<f32>,
    pub hero: Option<HeroView>,
    pub fx: Vec<f32>,
    pub events: Vec<i32>,
    pub world: World,
}

fn px(v: i32) -> f32 {
    v as f32 / SUB as f32
}

fn hero_view(h: &Hero, id: u16) -> HeroView {
    let (level, into, need) = realm_core::class_progress(h.sheet.class_xp + u64::from(h.class_xp));
    let level = level.max(h.sheet.class_level);
    let mut v = HeroView {
        id: i32::from(id),
        emote: i32::from(h.emote),
        emote_frame: if h.emote == 0 { 0 } else { realm_core::emote::frame(h.emote, h.emote_age) as i32 },
        ride: i32::from(realm_core::ride::ride_state(h)),
        ride_ticks: i32::from(realm_core::ride::ride_ticks(h)),
        mount: i32::from(h.sheet.mount),
        pet: i32::from(h.sheet.pet),
        class: i32::from(h.class),
        job: if h.job == u8::MAX { -1 } else { i32::from(h.job) },
        race: i32::from(h.race),
        class_level: i32::from(h.class_level),
        health: h.health.min(i32::MAX as u32) as i32,
        max_health: h.max_health.min(i32::MAX as u32) as i32,
        level: i32::from(level),
        xp: into.min(i32::MAX as u64) as i32,
        xp_need: need.min(i32::MAX as u64) as i32,
        alive: h.alive(),
        downed: i32::from(h.downed),
        raise_pct: (h.raise.saturating_mul(100) / RAISE_NEED.max(1)).min(100) as i32,
        coin: h.coin.min(i32::MAX as u32) as i32,
        fx_mask: fx_mask(h),
        blessed: i32::from(h.fx[realm_core::tables::FX_BLESSED as usize]),
        hold: i32::from(h.hold),
        waystone: i32::from(h.waystone),
        banked: h.banked,
        phoenix_used: h.phoenix_used,
        x: px(h.x),
        y: px(h.y),
        facing_left: h.facing_left,
        moving: h.moving,
        marked: h.marked,
        xp_carried: h.class_xp.min(i32::MAX as u32) as i32,
        grave_left: h.grave.left.min(i32::MAX as u32) as i32,
        grave_field: i32::from(h.grave.field),
        grave_x: px(h.grave.x),
        grave_y: px(h.grave.y),
        grave_coin: h.grave.coin.min(i32::MAX as u32) as i32,
        grave_xp: h.grave.xp.min(i32::MAX as u32) as i32,
        grave_hold: i32::from(h.grave.hold),
        look: crate::looks::carried(realm_core::looks::shown(h.race, h.class, h.sheet.look), h.sheet.wears),
        gather: h.sheet.gather.map(|l| i32::from(l.max(1))),
        points: h.sheet.points.map(i32::from),
        stats: h.stats.map(i32::from),
        unspent: i32::from(realm_core::points::unspent_of(&h.sheet)),
        unspent_carried: {
            let mut s = h.sheet.clone();
            s.class_xp += u64::from(h.class_xp);
            i32::from(realm_core::points::unspent_of(&s).saturating_sub(realm_core::points::unspent_of(&h.sheet)))
        },
        ..HeroView::default()
    };
    for slot in 0..3 {
        v.skills[slot] = match h.skill(slot) {
            Some(id) => [i32::from(id), h.cooldowns[slot].min(i32::MAX as u32) as i32, SKILLS[id as usize].cooldown as i32, h.rank_pct(id) as i32],
            None => [-1, 0, 0, 0],
        };
    }
    for (slot, &(potion, n)) in h.belt.iter().enumerate() {
        v.belt[slot] = [if potion == u8::MAX { -1 } else { i32::from(potion) }, i32::from(n), i32::from(h.belt_rest[slot])];
    }
    v
}

fn fx_mask(h: &Hero) -> i32 {
    (0..NFX).fold(0, |m, i| if h.fx[i] > 0 { m | 1 << i } else { m })
}

/// The nearest live monster to (x, y) within `reach` px, by the monster grid (32 px cells), as (x, y) in 1/256 px.
fn nearest(f: &Field, x: i32, y: i32, reach: i32) -> Option<(i32, i32)> {
    let g = f.grid();
    if g.start.len() <= CELLS_W * CELLS_W {
        return None;
    }
    let m = f.monsters();
    let r = reach * SUB;
    let max = CELLS_W as i32 - 1;
    let (x0, x1) = (((x - r) >> CELL_SHIFT).clamp(0, max), ((x + r) >> CELL_SHIFT).clamp(0, max));
    let (y0, y1) = (((y - r) >> CELL_SHIFT).clamp(0, max), ((y + r) >> CELL_SHIFT).clamp(0, max));
    let mut best: Option<(i64, i32, i32)> = None;
    for cy in y0..=y1 {
        for cx in x0..=x1 {
            for &i in g.cell(cell_of(cx << CELL_SHIFT, cy << CELL_SHIFT)) {
                let i = i as usize;
                if i >= m.hp.len() || m.hp[i] == 0 {
                    continue;
                }
                let (dx, dy) = (i64::from(m.x[i] - x), i64::from(m.y[i] - y));
                let d = dx * dx + dy * dy;
                if d <= i64::from(r) * i64::from(r) && best.is_none_or(|b| d < b.0) {
                    best = Some((d, m.x[i], m.y[i]));
                }
            }
        }
    }
    best.map(|b| (b.1, b.2))
}

fn weapon_reach(h: &Hero) -> i32 {
    match h.class_row().weapon.shape {
        Shape::Arc { px, .. } | Shape::Ring { px } => px,
        Shape::Bolt { reach, .. } | Shape::Drop { reach, .. } => reach,
    }
}

/// The skill's radius for a ring or pulse drawn on the caster.
fn pulse_px(act: &Act) -> i32 {
    match *act {
        Act::Ring { px, .. } | Act::GroupEffect { px, .. } | Act::GroupHeal { px, .. } | Act::Curse { px, .. } | Act::Pull { px, .. } => px,
        _ => 40,
    }
}

struct Rows {
    out: Vec<f32>,
}

impl Rows {
    fn push(&mut self, row: [f32; FX_STRIDE]) {
        if self.out.len() < MAX_FX * FX_STRIDE {
            self.out.extend_from_slice(&row);
        }
    }
}

/// Effects of one hero this tick: her weapon, her casts, her dash, her statuses, her raising.
fn hero_fx(f: &Field, h: &Hero, aimed: bool, rows: &mut Rows) {
    let (hx, hy) = (px(h.x), px(h.y));
    let class = f32::from(h.class);
    if h.downed > 0 {
        let secs = h.downed as f32 / 20.0;
        rows.push([fx::RAISE, hx, hy, (h.raise as f32 / RAISE_NEED.max(1) as f32).min(1.0), secs, 0.0, 0.0, class]);
        return;
    }
    if !h.present || !h.alive() {
        return;
    }
    let mask = fx_mask(h);
    if mask != 0 {
        rows.push([fx::STATUS, hx, hy, mask as f32, 0.0, 0.0, 0.0, class]);
    }
    if let Some((fx0, fy0)) = h.dash_from {
        rows.push([fx::DASH, px(fx0), px(fy0), hx, hy, 0.0, 0.0, class]);
    }
    let reach = weapon_reach(h);
    let aim = if (h.fired || h.cast & (CAST1 | CAST2 | CAST_ULT) != 0) && aimed { nearest(f, h.x, h.y, reach) } else { None };
    let angle = match aim {
        Some((ax, ay)) => ((ay - h.y) as f32).atan2((ax - h.x) as f32),
        None => {
            let (dx, dy) = DIRS[usize::from(h.dir).min(8)];
            if dx == 0 && dy == 0 {
                0.0
            } else {
                (dy as f32).atan2(dx as f32)
            }
        }
    };
    if h.fired {
        match h.class_row().weapon.shape {
            Shape::Arc { deg, px: r } => rows.push([fx::SWING, hx, hy, angle, deg as f32, r as f32, class, 0.0]),
            Shape::Ring { px: r } => rows.push([fx::RING, hx, hy, r as f32, -1.0, class, 0.0, 0.0]),
            Shape::Bolt { reach, burst, .. } => {
                let end = match aim {
                    Some((ax, ay)) => (px(ax), px(ay)),
                    None => (hx + angle.cos() * reach as f32, hy + angle.sin() * reach as f32),
                };
                rows.push([fx::BOLT, hx, hy, end.0, end.1, class, burst as f32, 0.0]);
            }
            Shape::Drop { .. } => {}
        }
    }
    for (bit, slot) in [(CAST1, 0), (CAST2, 1), (CAST_ULT, 2)] {
        if h.cast & bit == 0 {
            continue;
        }
        let Some(id) = h.skill(slot) else { continue };
        match SKILLS[id as usize].act {
            Act::Volley { n, deg } => {
                for k in 0..n {
                    let t = if n > 1 { k as f32 / (n - 1) as f32 - 0.5 } else { 0.0 };
                    let a = angle + t * (deg as f32).to_radians();
                    rows.push([fx::BOLT, hx, hy, hx + a.cos() * reach as f32, hy + a.sin() * reach as f32, class, 0.0, f32::from(id) + 1.0]);
                }
            }
            // A dash is drawn from `dash_from`; zones and drops are state, drawn while they last.
            Act::Dash { .. } | Act::Zone { .. } | Act::Thick { .. } => {}
            ref act => rows.push([fx::RING, hx, hy, pulse_px(act) as f32, f32::from(id), class, 0.0, 0.0]),
        }
    }
}

/// A drop as an effect row (`fx::DROP`), with the class of the hero whose it is (a meteor and a smite look apart).
fn drop_row(f: &Field, d: &realm_core::Drop) -> [f32; FX_STRIDE] {
    let class = f.heroes().get(d.hero as usize).map_or(0.0, |h| f32::from(h.class));
    [fx::DROP, px(d.x), px(d.y), d.px as f32, f32::from(d.left), class, 0.0, 0.0]
}

/// A boss's blows as the ground they will strike (rules 8), so a hero sees them coming and can step out: the slam,
/// pull, candles and mire while they wind up; the sweep's beams, the lane of a charge and the closing wall while
/// they wind up and, for the beams and the wall, while they strike (28 Dec 2026: none of them were drawn).
/// `a` is the shape plus 16 x the band's width in px (beams, lanes, walls); see `fx::BOSS`.
fn boss_fx(f: &Field, rows: &mut Rows) {
    use realm_core::tables::{A_CANDLES, A_LANES, A_MIRE, A_PULL, A_SLAM, A_SWEEP, A_WALL, BOSSES};
    use realm_core::{SWEEP_HALF_W_PX, SWEEP_TURN16, WALL_END_PX};
    let Some(b) = f.boss() else { return };
    let atks = BOSSES.get(usize::from(b.which)).map_or(&[][..], |r| r.attacks);
    for c in &b.casts {
        let Some(a) = atks.get(usize::from(c.atk)) else { continue };
        let (age, warn) = (i32::from(c.age), i32::from(a.warn));
        let striking = age - warn;
        let row = |x: i32, y: i32, width: i32, reach: f32, e: f32| {
            [fx::BOSS, px(x), px(y), f32::from(a.shape) + 16.0 * width as f32, age as f32, warn as f32, reach, e]
        };
        match a.shape {
            A_SLAM | A_PULL if striking < 0 => rows.push(row(c.x, c.y, 0, a.px as f32, 0.0)),
            A_CANDLES | A_MIRE if striking < 0 => {
                for &(x, y) in &c.pts {
                    rows.push(row(x, y, 0, a.px as f32, 0.0));
                }
            }
            A_SWEEP if striking < i32::from(a.dur) => {
                let beams = i32::from(a.count.max(1));
                for k in 0..beams {
                    let dir = if k % 2 == 0 { 1 } else { -1 };
                    let ang = c.angle + k * 360 * 16 / beams + dir * SWEEP_TURN16 * striking.max(0);
                    rows.push(row(c.x, c.y, SWEEP_HALF_W_PX * 2, a.px as f32, ang as f32 / 16.0));
                }
            }
            A_LANES if striking < 0 && !c.pts.is_empty() => {
                let (dx, dy) = (px(c.pts[0].0) - px(c.x), px(c.pts[0].1) - px(c.y));
                rows.push(row(c.x, c.y, a.px * 2, dx.hypot(dy), dy.atan2(dx).to_degrees()));
            }
            A_WALL if striking < i32::from(a.dur) => {
                let r = if striking < 0 { a.px } else { a.px - (a.px - WALL_END_PX) * striking / i32::from(a.dur).max(1) };
                rows.push(row(c.x, c.y, a.reach, r as f32, (c.angle >> 4).rem_euclid(360) as f32));
            }
            _ => {}
        }
    }
}

/// A vault's run for the HUD's clock (`World::vault`); empty in a field.
fn vault_row(f: &Field) -> Vec<f32> {
    use realm_core::tables::{NO_MINUTE, VAULT_OVERTIME, VAULTS};
    let Some(v) = f.vault() else { return Vec::new() };
    let Some(row) = VAULTS.get(usize::from(v.vault)) else { return Vec::new() };
    let hz = realm_core::TICK_HZ as f32;
    let secs = f.vault_ticks() as f32 / hz;
    let boss_in = match row.bosses.get(usize::from(v.next_boss)) {
        Some(&(at, _)) if at != NO_MINUTE && f.boss().is_none() => (f32::from(at) * 60.0 - secs).max(0.0),
        _ => -1.0,
    };
    vec![f32::from(v.vault), secs, f32::from(row.minutes) * 60.0, VAULT_OVERTIME as f32 / hz, boss_in]
}

/// A spell row's stage and kind share one float: stage + this x kind (stages 1 to 31).
pub const SPELL_KIND_STEP: u16 = 32;

/// A spell as an effect row (`fx::SPELL`).
fn spell_row(s: &realm_core::Spell) -> [f32; FX_STRIDE] {
    let what = f32::from(u16::from(s.what) + SPELL_KIND_STEP * u16::from(s.kind));
    [fx::SPELL, px(s.x), px(s.y), what, f32::from(s.left), f32::from(s.total), px(s.tx), px(s.ty)]
}

/// An event as a row: `[rank, hero (-1 none), a, b, c, x, y, 0]`.
fn event_row(f: &Field, e: &Event) -> [i32; EV_STRIDE] {
    let at = |hero: u16| f.players().get(usize::from(hero)).map_or((0, 0), |p| (p.x / SUB, p.y / SUB));
    let rank = i32::from(e.rank());
    let (hero, a, b, c, (x, y)) = match *e {
        // A shrine's blessing (rules 6, quiet zones): `a` the shrine.
        Event::Shrine { hero, index } => (i32::from(hero), i32::from(index), 0, 0, at(hero)),
        Event::Skill { hero, which } => {
            let id = f.players().get(usize::from(hero)).and_then(|p| p.skill(usize::from(which).saturating_sub(1))).map_or(-1, i32::from);
            (i32::from(hero), i32::from(which), id, 0, at(hero))
        }
        Event::Potion { hero, slot, left } => {
            let id = f.players().get(usize::from(hero)).and_then(|p| p.belt.get(usize::from(slot))).map_or(-1, |b| if b.0 == u8::MAX { -1 } else { i32::from(b.0) });
            (i32::from(hero), i32::from(slot), i32::from(left), id, at(hero))
        }
        Event::Down { hero } | Event::Leave { hero } => (i32::from(hero), 0, 0, 0, at(hero)),
        Event::Raise { hero, by } => (i32::from(hero), i32::from(by), 0, 0, at(hero)),
        // A fall: `a` the coin her haul lost, `b` the class XP she had not banked (both at her gravestone now).
        Event::Fallen { hero, coin, xp } => (i32::from(hero), coin.min(i32::MAX as u32) as i32, xp.min(i32::MAX as u32) as i32, 0, at(hero)),
        // A bank: `a` the coin, `b` the waystone, `c` the class XP made hers for good.
        Event::Bank { hero, coin, xp, waystone } => (i32::from(hero), coin.min(i32::MAX as u32) as i32, i32::from(waystone), xp.min(i32::MAX as u32) as i32, at(hero)),
        // Her gravestone: `a` the state (`GRAVE_TAKEN` 1, `GRAVE_LOST` 2), `b` the coin and `c` the class XP it held.
        Event::Grave { hero, state, coin, xp } => (i32::from(hero), i32::from(state), coin.min(i32::MAX as u32) as i32, xp.min(i32::MAX as u32) as i32, at(hero)),
        Event::Kill { kind, level, flags, x, y, .. } => (-1, i32::from(kind), i32::from(level), i32::from(flags), (x / SUB, y / SUB)),
        Event::Xp { hero, amount } => (i32::from(hero), amount.min(i32::MAX as u32) as i32, 0, 0, at(hero)),
        // The BLOOD MARK's rite at a waystone: `a` is the outcome (`realm_core::pvp::MARK_*`).
        Event::Mark { hero, state } => (i32::from(hero), i32::from(state), 0, 0, at(hero)),
        // A cursed chest: `a` its index, `b` the state (`CHEST_WOKE`, `CHEST_OPENED`, `CHEST_LOST`), at the chest.
        Event::Chest { index, state, hero } => {
            let p = f.terrain().chests.get(usize::from(index)).map_or((0, 0), |&(x, y)| (x / SUB, y / SUB));
            (if hero == u16::MAX { -1 } else { i32::from(hero) }, i32::from(index), i32::from(state), 0, p)
        }
        // The field's rite: `a` the state (`RITE_POST_EV` .. `RITE_FADED`), `b` kills, `c` the goal, at its circle.
        Event::Rite { state, kills, goal } => {
            let r = f.rite();
            (-1, i32::from(state), kills as i32, goal as i32, (r.x / SUB, r.y / SUB))
        }
        // The field's lantern: `a` the state (`LANTERN_POST_EV` .. `LANTERN_MOTH_FLED`), `b` its health, `c` the waves so
        // far, at the lantern; `hero` is the field (Brother Moth's words are the field's).
        Event::Lantern { state, hp, wave } => {
            let l = f.lantern();
            (i32::from(f.field_id()), i32::from(state), hp.min(i32::MAX as u32) as i32, i32::from(wave), (l.x / SUB, l.y / SUB))
        }
        // A camp: `a` its index, `b` the state (`CAMP_STOOD`, `CAMP_WOKE`, `CAMP_BROKEN`), at the camp.
        // THE DESCENT: `a` the state (`DESCENT_FLOOR_EV` .. `DESCENT_LOST_EV`), `b` the floor, `c` its warden, blessing
        // or floors cleared; `hero` the hero it is hers (a blessing, the way up, a field's stair) or -1, at her.
        Event::Descent { state, floor, n, hero } => {
            let who = if hero == u16::MAX { -1 } else { i32::from(hero) };
            (who, i32::from(state), i32::from(floor), i32::from(n), if hero == u16::MAX { (0, 0) } else { at(hero) })
        }
        Event::Camp { index, state } => {
            let p = f.terrain().camps.get(usize::from(index)).map_or((0, 0), |&(x, y)| (x / SUB, y / SUB));
            (-1, i32::from(index), i32::from(state), 0, p)
        }
        // A gathering node: `a` its index, `b` the state (`GATHER_BEGUN` .. `GATHER_GROWN`), `c` its kind, at the node.
        Event::Gather { index, state, hero } => {
            let (x, y, k) = f.terrain().nodes.get(usize::from(index)).copied().unwrap_or((0, 0, 0));
            (if hero == u16::MAX { -1 } else { i32::from(hero) }, i32::from(index), i32::from(state), i32::from(k), (x / SUB, y / SUB))
        }
        // A story encounter: `a` its row, `b` the state (`TALE_FOUND` .. `TALE_FADED`), `c` what came of it (`OUT_*`),
        // at the tale (for a lead, the place it leads to).
        Event::Tale { hero, kind, state, outcome, x, y } => (i32::from(hero), i32::from(kind), i32::from(state), i32::from(outcome), (x / SUB, y / SUB)),
        // The Blood Moon (rules 6, omens): `a` 1 it rose 0 it set, `b` its seconds left.
        Event::Moon { on, left } => (-1, i32::from(on), left.div_ceil(realm_core::TICK_HZ) as i32, 0, (0, 0)),
        // A curse shrine: `a` its index, `b` the state (`CURSE_TAKEN`, `CURSE_ENDED`, `CURSE_LIFTED`), at the shrine.
        Event::Curse { index, state, hero } => {
            let p = f.terrain().curse_shrines.get(usize::from(index)).map_or((0, 0), |&(x, y)| (x / SUB, y / SUB));
            (i32::from(hero), i32::from(index), i32::from(state), 0, p)
        }
        // Events the tide and boss jobs add: the rank alone, for the client to learn about.
        #[allow(unreachable_patterns)]
        _ => (-1, 0, 0, 0, (0, 0)),
    };
    [rank, hero, a, b, c, x, y, 0]
}

/// Builds the frame for what the follower has applied, for the rectangle `view` (1/256 px).
pub fn build(c: &LockstepClient, view: SubRect, draw: &mut DrawState) -> Frame {
    let Some(f) = c.field() else {
        return Frame { hero_id: c.hero().map_or(-1, i32::from), ..Frame::default() };
    };
    let me = c.hero();
    let mut frame = Frame {
        tick: f.tick(),
        hash: f.hash(),
        joined: true,
        hero_id: me.map_or(-1, i32::from),
        players: f.player_count() as i32,
        monsters: f.monster_count() as i32,
        monster_buf: {
            draw.me = me;
            draw.monsters(f, view)
        },
        bar_buf: std::mem::take(&mut draw.bars),
        damage: std::mem::take(&mut draw.damage),
        player_buf: draw.players(f, view, me),
        beasts: crate::draw::beasts(f, view),
        hero: c.hero_player().zip(me).map(|(h, id)| hero_view(h, id)),
        ..Frame::default()
    };
    let t = f.terrain();
    if draw.terrain.0 != t.hash || draw.terrain.1.is_empty() {
        draw.terrain = (t.hash, std::sync::Arc::new(t.map.clone()));
    }
    let mut sites = vec![px(t.gate.0), px(t.gate.1), px(t.heart.0), px(t.heart.1)];
    for &(x, y) in t.waystones.iter().chain(t.altars.iter()) {
        sites.extend_from_slice(&[px(x), px(y)]);
    }
    let quiet: Vec<f32> = t
        .quiet
        .iter()
        .flat_map(|z| [px(z.x), px(z.y), (z.r * 32) as f32, if z.shrine == realm_core::NO_SHRINE { -1.0 } else { f32::from(z.shrine) }])
        .collect();
    frame.world = World {
        field: i32::from(f.field_id()),
        tick: f.tick(),
        tide: f.tide(),
        view: realm_server::world::world_view(f),
        sites,
        quiet,
        glades: t.glades.iter().flat_map(|g| { let (bay, br) = g.bay(); [px(g.x), px(g.y), (g.r * 32) as f32, px(g.pond.0), px(g.pond.1), (g.pond_r * 32) as f32, px(bay.0), px(bay.1), (br * 32) as f32] }).collect(),
        vale: if t.vale_stones().is_empty() {
            Vec::new()
        } else {
            [px(t.gate.0), px(t.gate.1), realm_core::tables::VALE_PX as f32].into_iter().chain(t.vale_stones().iter().flat_map(|s| [px(s.0), px(s.1), f32::from(s.2)])).collect()
        },
        rares: f
            .rares()
            .flat_map(|(ring, s)| {
                let (m, s) = (f.monsters(), s as usize);
                [px(m.x[s]), px(m.y[s]), f32::from(ring), m.hp[s] as f32, m.max_hp(s) as f32, f32::from(m.kind[s]), f32::from(m.level[s])]
            })
            .collect(),
        rare_names: f.rares().map(|(ring, s)| realm_core::rare_name(f.monsters().kind[s as usize], ring)).collect(),
        graves: f
            .players()
            .iter()
            .enumerate()
            .filter(|(i, h)| h.present && me != Some(*i as u16) && h.grave.stands() && h.grave.field == f.field_id() && f.graves_here())
            .flat_map(|(_, h)| [px(h.grave.x), px(h.grave.y), (h.grave.left / realm_core::TICK_HZ) as f32])
            .collect(),
        graves_here: f.graves_here(),
        cells: draw.terrain.1.clone(),
        terrain_hash: draw.terrain.0,
        chests: f.chests().flat_map(|((x, y), c)| [px(x), px(y), f32::from(c.state), (c.left / realm_core::TICK_HZ) as f32]).collect(),
        curses: f
            .curse_shrines()
            .flat_map(|((x, y), c)| {
                let hero = if c.state == realm_core::tables::CURSE_ON { f32::from(c.hero) } else { -1.0 };
                [px(x), px(y), f32::from(c.state), (c.left / realm_core::TICK_HZ) as f32, hero]
            })
            .collect(),
        curse_left: me.map_or(0, |m| f.cursed(m).div_ceil(realm_core::TICK_HZ)) as f32,
        moon: f.moon_left().div_ceil(realm_core::TICK_HZ as u64) as f32,
        vault: vault_row(f),
        rite: {
            let r = f.rite();
            if r.state == realm_core::tables::RITE_WAIT {
                Vec::new()
            } else {
                vec![px(r.x), px(r.y), f32::from(r.state), (r.left / realm_core::TICK_HZ) as f32, r.kills as f32, r.goal as f32]
            }
        },
        lantern: {
            let l = f.lantern();
            if l.state == realm_core::tables::LANTERN_WAIT {
                Vec::new()
            } else {
                let m = f.lantern_moth().map_or([0.0; 4], |(x, y, hp, max)| [px(x), px(y), hp as f32, max as f32]);
                vec![px(l.x), px(l.y), f32::from(l.state), (l.left / realm_core::TICK_HZ) as f32, l.hp as f32, l.max_hp as f32, f32::from(l.waves), m[0], m[1], m[2], m[3]]
            }
        },
        descent: if let Some((x, y)) = f.descent_stair() {
            vec![0.0, px(x), px(y)]
        } else if f.descent_on() {
            let d = f.descent();
            let s = f.descent_stones();
            let u = f.descent_way_up();
            let mut v = vec![1.0, f32::from(d.floor), f32::from(d.phase), (d.left / realm_core::TICK_HZ) as f32, d.hoard as f32, f32::from(d.cleared)];
            v.extend(d.boons.iter().map(|&b| f32::from(b)));
            v.push((d.taken & 0xFF_FFFF) as f32);
            v.extend(s.iter().flat_map(|&(x, y)| [px(x), px(y)]));
            v.extend([px(u.0), px(u.1), f32::from(realm_core::descent_level(d.level, d.floor.max(1)))]);
            v
        } else {
            Vec::new()
        },
        camps: f
            .camps()
            .flat_map(|((x, y), c)| {
                let (m, s) = (f.monsters(), c.captain as usize);
                let up = c.state != realm_core::tables::CAMP_WAITING && s < m.hp.len() && m.hp[s] > 0;
                let cap = if up { [px(m.x[s]), px(m.y[s]), m.hp[s] as f32, m.max_hp(s) as f32, f32::from(m.level[s])] } else { [0.0; 5] };
                [px(x), px(y), f32::from(c.state), cap[0], cap[1], cap[2], cap[3], cap[4]]
            })
            .collect(),
        nodes: f
            .nodes()
            .flat_map(|((x, y), kind, n)| {
                let need = f.node_need(kind, n.by) as f32;
                let t = realm_core::reel::REEL_TRACK as f32;
                let r = n.reel;
                [
                    px(x),
                    px(y),
                    f32::from(kind),
                    f32::from(n.state),
                    n.work as f32 / need,
                    if n.by == u16::MAX { -1.0 } else { f32::from(n.by) },
                    f32::from(n.phase),
                    r.mark as f32 / t,
                    r.zone as f32 / t,
                    r.half as f32 / t,
                    r.bar as f32 / realm_core::reel::REEL_FULL as f32,
                ]
            })
            .collect(),
        tales: f
            .tales()
            .flat_map(|t| [px(t.x), px(t.y), f32::from(t.kind), f32::from(t.state), f32::from(t.hero), (t.left / realm_core::TICK_HZ) as f32])
            .collect(),
        zones: f.zones().len() as i32,
        drops: f.drops().len() as i32,
        shots: f.shots().len() as i32,
    };
    let mut rows = Rows { out: Vec::new() };
    for z in f.zones() {
        let r = z.px * SUB;
        if z.x + r >= view.x0 && z.x - r < view.x1 && z.y + r >= view.y0 && z.y - r < view.y1 {
            rows.push([fx::ZONE, px(z.x), px(z.y), z.px as f32, f32::from(z.kind), f32::from(z.left), f32::from(z.age), 0.0]);
        }
    }
    for d in f.drops() {
        rows.push(drop_row(f, d));
    }
    for s in f.shots() {
        if view.contains(s.x, s.y) {
            let lob = if s.px == realm_core::tables::LOB_PX { 1.0 } else { 0.0 };
            rows.push([fx::SHOT, px(s.x), px(s.y), s.px as f32, f32::from(s.left), px(s.vx), px(s.vy), lob]);
        }
    }
    for s in f.spells() {
        // A glob and an aim are in view when either end is.
        let two_ends = matches!(
            s.what,
            realm_core::S_GLOB
                | realm_core::S_AIM
                | realm_core::S_DRAW
                | realm_core::S_AXE
                | realm_core::S_BOMB
                | realm_core::S_CALL
                | realm_core::S_FLINE
                | realm_core::S_FLAME
                | realm_core::S_RAISE
                | realm_core::S_PAIM
        );
        if view.contains(s.x, s.y) || (two_ends && view.contains(s.tx, s.ty)) {
            rows.push(spell_row(s));
        }
    }
    boss_fx(f, &mut rows);
    let mut aimed = 0;
    for (i, h) in f.players().iter().enumerate() {
        if !h.present || !(view.contains(h.x, h.y) || me == Some(i as u16)) {
            continue;
        }
        aimed += 1;
        hero_fx(f, h, aimed <= MAX_AIMED, &mut rows);
    }
    frame.fx = rows.out;
    event_rows(f, view, me, &mut frame.events);
    frame
}

/// The rows of the events of the field's last tick that this hero sees (hers, or in the view), onto `out`. The
/// worker calls it after every tick it applies, so a batch of ticks loses none (`build` alone sees only the last).
pub fn event_rows(f: &Field, view: SubRect, me: Option<u16>, out: &mut Vec<i32>) {
    for e in f.events() {
        let mut row = event_row(f, e);
        // A kill that credits this hero says so in its last int (the bestiary counts it, wherever it fell).
        let credited = matches!(*e, Event::Kill { first, count, .. } if me.is_some_and(|m| f.credited(first, count).contains(&m)));
        row[7] = i32::from(credited);
        // THE DESCENT's turns that are the party's (a floor, its warden, cleared, won, lost) reach everyone below.
        let party = matches!(*e, Event::Descent { hero: u16::MAX, .. });
        let mine = credited || party || me.is_some_and(|m| row[1] == i32::from(m));
        if mine || view.contains(row[5] * SUB, row[6] * SUB) {
            out.extend_from_slice(&row);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use realm_core::{Config, Outing, Sheet, FIELD};

    fn hero_field() -> Field {
        let mut f = Field::new(3, Config { monsters: 2000, threads: 1 });
        for k in 0..5u8 {
            f.join(&Sheet::bench(1 + k, k % 4, 20), &Outing::new(), FIELD / 2 + i32::from(k) * 30 * SUB, FIELD / 2);
        }
        f
    }

    #[test]
    fn the_descents_floor_banner_reaches_a_hero_wherever_she_looks() {
        let mut f = Field::open_vault(realm_core::tables::VAULT_DESCENT, 0, 3, Config { monsters: 500, threads: 1 });
        let (hx, hy) = f.terrain().heart;
        f.join(&Sheet::bench(1, 0, 20), &Outing::new(), hx, hy);
        let view = SubRect { x0: hx - 200 * SUB, y0: hy - 200 * SUB, x1: hx + 200 * SUB, y1: hy + 200 * SUB };
        let mut rows = Vec::new();
        for _ in 0..40 {
            f.step::<u16>(&[0]);
            event_rows(&f, view, Some(0), &mut rows);
        }
        let floor = rows.chunks(8).any(|r| r[0] == 33 && r[1] == -1 && r[2] == i32::from(realm_core::tables::DESCENT_FLOOR_EV));
        assert!(floor, "floor 1's banner is in her rows: {rows:?}");
    }

    #[test]
    fn every_class_shows_its_weapon_and_casts_as_effect_rows() {
        let mut f = hero_field();
        let mut kinds = std::collections::BTreeSet::new();
        for t in 0..400u32 {
            let inputs: Vec<u16> = (0..5).map(|k| realm_core::input(1 + ((t / 40 + k) % 8) as u8 | 0x10 | 0x20, 0)).collect();
            f.step(&inputs);
            let mut rows = Rows { out: Vec::new() };
            for h in f.players() {
                hero_fx(&f, h, true, &mut rows);
            }
            for r in rows.out.chunks(FX_STRIDE) {
                assert!(r.iter().all(|v| v.is_finite()));
                kinds.insert(r[0] as i32);
            }
        }
        // Arcs (knight), rings (priest), bolts (mage and archer) and statuses all appeared.
        for k in [fx::SWING, fx::RING, fx::BOLT] {
            assert!(kinds.contains(&(k as i32)), "no row of type {k}: {kinds:?}");
        }
    }

    #[test]
    fn a_volleys_bolts_name_their_skill_and_a_drop_its_heros_class() {
        use realm_core::tables::{ARCHER, PALADIN, S_VOLLEY};
        let mut f = hero_field();
        let (mut volley, mut weapon) = (0, 0);
        for t in 0..600u32 {
            let inputs: Vec<u16> = (0..5).map(|k| realm_core::input(1 + ((t / 40 + k) % 8) as u8 | 0x10 | 0x20, 0)).collect();
            f.step(&inputs);
            let mut rows = Rows { out: Vec::new() };
            for h in f.players() {
                hero_fx(&f, h, true, &mut rows);
            }
            for r in rows.out.chunks(FX_STRIDE).filter(|r| r[0] == fx::BOLT) {
                if r[7] > 0.0 {
                    assert_eq!((r[7], r[5]), (f32::from(S_VOLLEY) + 1.0, f32::from(ARCHER)), "only the archer's volley is a skill of bolts here");
                    volley += 1;
                } else {
                    weapon += 1;
                }
            }
        }
        assert!(volley >= 12 && weapon > 0, "{volley} volley bolts, {weapon} weapon bolts");
        let paladin = f.heroes().iter().position(|h| h.present && h.class == PALADIN).expect("a paladin");
        let d = realm_core::Drop { x: FIELD / 2, y: FIELD / 2, px: 60, left: 3, dmg: 1, hero: paladin as u16, stun: 0 };
        let r = drop_row(&f, &d);
        assert_eq!((r[0], r[3], r[4], r[5]), (fx::DROP, 60.0, 3.0, f32::from(PALADIN)));
    }

    #[test]
    fn a_downed_hero_is_a_raise_row_and_the_view_reads_the_hud_numbers() {
        let mut f = hero_field();
        f.hero_mut(0).health = 0;
        f.hero_mut(0).downed = 200;
        let mut rows = Rows { out: Vec::new() };
        hero_fx(&f, &f.players()[0], true, &mut rows);
        assert_eq!(rows.out[0], fx::RAISE);
        assert!((rows.out[4] - 10.0).abs() < 1e-3);
        let v = hero_view(&f.players()[1], 1);
        assert_eq!(v.class, 2);
        assert!(v.skills[0][0] >= 0 && v.skills[0][2] > 0, "a level 20 mage has skill 1");
        assert_eq!(v.skills[2][0], -1, "no job below 40");
        assert_eq!((v.level, v.xp, v.xp_need), (20, 0, realm_core::tables::CLASS_XP[19] as i32), "class level, XP into it, its step");
        assert_eq!(v.belt.len(), 3);
    }

    #[test]
    fn nearest_finds_the_closest_monster_and_nothing_beyond_reach() {
        let mut f = Field::new(3, Config { monsters: 100, threads: 1 });
        f.set_births(false);
        let id = f.join(&Sheet::bench(1, 0, 1), &Outing::new(), FIELD / 2, FIELD / 2);
        let near = f.place_monster(0, 1, 0, FIELD / 2 + 50 * SUB, FIELD / 2).unwrap();
        f.place_monster(0, 1, 0, FIELD / 2 + 300 * SUB, FIELD / 2);
        f.step(&[0u16]);
        let h = &f.players()[usize::from(id)];
        let m = f.monsters();
        let got = nearest(&f, h.x, h.y, 100).expect("one in reach");
        assert!((got.0 - m.x[near as usize]).abs() < 8 * SUB && (got.1 - m.y[near as usize]).abs() < 8 * SUB);
        assert!(nearest(&f, h.x, h.y, 10).is_none());
    }

    #[test]
    fn a_spell_is_a_row_with_its_stage_its_casters_kind_and_both_ends() {
        let s = realm_core::Spell { what: realm_core::S_GLOB, kind: 3, x: 10 * SUB, y: 20 * SUB, tx: 30 * SUB, ty: 40 * SUB, left: 7, total: 24, dmg: 5, who: 9, hero: 0 };
        let r = spell_row(&s);
        assert_eq!(r, [fx::SPELL, 10.0, 20.0, f32::from(realm_core::S_GLOB) + 96.0, 7.0, 24.0, 30.0, 40.0]);
        assert_eq!((r[3] as i32 & 31, r[3] as i32 >> 5), (i32::from(realm_core::S_GLOB), 3), "as the client reads it");
        // The bands' stages and kinds fit the same float.
        let b = realm_core::Spell { what: realm_core::S_LAST, kind: (realm_core::KINDS.len() - 1) as u8, ..s };
        let r = spell_row(&b);
        assert_eq!((r[3] as i32 & 31, r[3] as i32 >> 5), (i32::from(realm_core::S_LAST), realm_core::KINDS.len() as i32 - 1));
        assert!(realm_core::S_LAST < 32);
    }

    #[test]
    fn events_become_rows_of_eight() {
        let f = hero_field();
        let r = event_row(&f, &Event::Shrine { hero: 2, index: 1 });
        assert_eq!((r[0], r[1], r[2]), (0, 2, 1));
        let r = event_row(&f, &Event::Kill { kind: 3, level: 2, flags: 1, x: 5 * SUB, y: 6 * SUB, first: 0, count: 0 });
        assert_eq!((r[1], r[2], r[5], r[6]), (-1, 3, 5, 6));
    }

    /// THE CLASS TRIAL's warden slams round itself: while the slam winds up a boss row shows where, how far
    /// (its real reach) and how far through the warning it is; once it lands the row is gone.
    #[test]
    fn a_bosss_slam_shows_its_ring_while_it_winds_up() {
        use realm_core::tables::{A_SLAM, BOSSES, B_TRIAL, TRIAL_SLAM_PX, VAULT_CLASS_TRIAL};
        let mut f = Field::open_vault(VAULT_CLASS_TRIAL, 0, 5, Config { monsters: 2048, threads: 1 });
        let id = f.join(&Sheet::bench(1, 0, 12), &Outing::new(), FIELD / 2, FIELD / 2);
        let (mut seen, mut ages) = (0, Vec::new());
        for _ in 0..realm_core::TICK_HZ * (3 * 60 + 40) {
            let h = f.hero_mut(id);
            (h.max_health, h.health, h.downed) = (100_000_000, 100_000_000, 0);
            f.step::<u16>(&[]);
            let mut rows = Rows { out: Vec::new() };
            boss_fx(&f, &mut rows);
            for r in rows.out.chunks(FX_STRIDE).filter(|r| r[0] == fx::BOSS) {
                if r[3] == f32::from(A_SLAM) {
                    seen += 1;
                    ages.push(r[4]);
                    assert_eq!(r[6], TRIAL_SLAM_PX as f32);
                    assert!(r[4] < r[5], "only before it lands");
                    let (bx, by) = f.boss_pos().unwrap();
                    assert_eq!((r[1], r[2]), (px(bx), px(by)), "round the warden");
                }
            }
        }
        assert!(seen > 10, "the slam was shown winding up ({seen} rows)");
        assert!(ages.windows(2).any(|w| w[1] > w[0]), "it fills as it winds up");
        assert!(BOSSES[B_TRIAL as usize].attacks.iter().any(|a| a.shape == A_SLAM));
    }

    /// THE CLASS TRIAL's clock for the HUD: which vault, seconds in, its five minutes, the overtime, and the
    /// warden's coming; once it is up there is no boss to come.
    #[test]
    fn the_trial_tells_the_hud_its_clock_and_the_wardens_coming() {
        use realm_core::tables::VAULT_CLASS_TRIAL;
        let mut f = Field::open_vault(VAULT_CLASS_TRIAL, 0, 5, Config { monsters: 2048, threads: 1 });
        assert!(vault_row(&Field::new(3, Config { monsters: 100, threads: 1 })).is_empty(), "a field has none");
        let id = f.join(&Sheet::bench(1, 0, 12), &Outing::new(), FIELD / 2, FIELD / 2);
        let hz = realm_core::TICK_HZ;
        for _ in 0..hz * 60 {
            f.step::<u16>(&[]);
        }
        let v = vault_row(&f);
        assert_eq!(v.len(), 5);
        assert_eq!((v[0], v[2], v[3]), (f32::from(VAULT_CLASS_TRIAL), 300.0, 180.0));
        assert!((v[1] - 60.0).abs() < 0.2, "a minute in: {}", v[1]);
        assert!((v[4] - 120.0).abs() < 0.2, "the warden in two minutes: {}", v[4]);
        for _ in 0..hz * 125 {
            let h = f.hero_mut(id);
            (h.max_health, h.health, h.downed) = (100_000_000, 100_000_000, 0);
            f.step::<u16>(&[]);
        }
        assert!(f.boss().is_some());
        assert_eq!(vault_row(&f)[4], -1.0, "it is up: nothing to come");
    }

    /// THE BONE REGENT (a vault's second act) sweeps beams, slams, pulls and closes a wall: every one is shown, the
    /// beams and the wall also while they strike, each with its band's width and the beams turning.
    #[test]
    fn a_bosss_sweep_and_wall_show_while_they_wind_up_and_strike() {
        use realm_core::tables::{A_PULL, A_SLAM, A_SWEEP, A_WALL, B_REGENT};
        use realm_core::{SWEEP_HALF_W_PX, WALL_END_PX};
        let mut f = Field::open_vault(0, 0, 5, Config { monsters: 2048, threads: 1 });
        let id = f.join(&Sheet::bench(1, 0, 30), &Outing::new(), FIELD / 2, FIELD / 2);
        let mut seen = std::collections::BTreeMap::<u32, (u32, u32)>::new();
        let mut beam_angles = Vec::new();
        let mut wall_r = Vec::new();
        for _ in 0..realm_core::TICK_HZ * (11 * 60 + 30) {
            let h = f.hero_mut(id);
            (h.max_health, h.health, h.downed) = (100_000_000, 100_000_000, 0);
            if let Some(b) = f.boss() {
                let slot = b.slot as usize;
                f.monsters_mut().hp[slot] = if b.which == B_REGENT { b.max_hp } else { 1 };
            }
            f.step::<u16>(&[]);
            let mut rows = Rows { out: Vec::new() };
            boss_fx(&f, &mut rows);
            for r in rows.out.chunks(FX_STRIDE).filter(|r| r[0] == fx::BOSS) {
                let (shape, band) = (r[3] as u32 % 16, r[3] as u32 / 16);
                let e = seen.entry(shape).or_default();
                if r[4] >= r[5] { e.1 += 1 } else { e.0 += 1 }
                if shape == u32::from(A_SWEEP) {
                    assert_eq!(band, (SWEEP_HALF_W_PX * 2) as u32);
                    if r[4] >= r[5] {
                        beam_angles.push(r[7]);
                    }
                }
                if shape == u32::from(A_WALL) {
                    wall_r.push(r[6]);
                    assert!(r[6] >= WALL_END_PX as f32);
                }
            }
        }
        for s in [A_SLAM, A_PULL, A_SWEEP, A_WALL] {
            assert!(seen.get(&u32::from(s)).is_some_and(|e| e.0 > 0), "shape {s} warned: {seen:?}");
        }
        assert!(seen[&u32::from(A_SWEEP)].1 > 0 && seen[&u32::from(A_WALL)].1 > 0, "beams and walls shown striking: {seen:?}");
        assert_eq!(seen.get(&u32::from(A_SLAM)).map_or(0, |e| e.1), 0, "a slam is shown only before it lands");
        assert!(beam_angles.windows(2).any(|w| w[0] != w[1]), "the beams turn");
        assert!(wall_r.windows(2).any(|w| w[1] < w[0]), "the wall closes in");
    }
}
