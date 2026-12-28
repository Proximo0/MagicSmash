//! The six fields (rules section 6): level ranges, kinds, terrain rules and the sites table.

/// The terrain rules, one generator each (`terrain.rs`).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Rule {
    /// Open; hedges and ruins; a plague road (heroes walk 10% faster on it).
    Road,
    /// Tree walls with paths 6 to 10 cells wide.
    Wood,
    /// Mire slows heroes 30%; dark fog.
    Marsh,
    /// Ridges with passes 6 cells wide; spitters hold the high side.
    Peaks,
    /// Rooms and corridors, doors 6 cells wide.
    Tower,
    /// Islands joined by bridges 8 cells wide; all rules at once.
    Edge,
}

/// A site: angle in degrees clockwise from east (y down) and distance from the heart in px.
pub type Site = (i32, i32);

#[derive(Clone, Copy, Debug)]
pub struct FieldRow {
    pub name: &'static str,
    pub bottom: u8,
    pub top: u8,
    pub rule: Rule,
    /// Its kinds are `KINDS[first..first + count]`.
    pub first_kind: u8,
    pub kind_count: u8,
    /// Seven WAYSTONES: three in the edge ring, three in the middle, one on the heart's rim.
    pub waystones: [Site; 7],
    /// Six WAR ALTAR sites in the middle ring.
    pub altars: [Site; 6],
    /// Spitter bolts fly over walls (they hold the high side).
    pub high_ground: bool,
}

const EDGE_R: i32 = 7_000;
const MID_R: i32 = 4_200;
const RIM_R: i32 = 2_400;
const ALTAR_R: i32 = 4_600;

pub const FIELDS: [FieldRow; 6] = [
    FieldRow {
        name: "THE FOOL'S ROAD",
        bottom: 1,
        top: 10,
        rule: Rule::Road,
        first_kind: 0,
        kind_count: 6,
        waystones: [(115, EDGE_R), (215, EDGE_R), (340, EDGE_R), (60, MID_R), (180, MID_R), (300, MID_R), (100, RIM_R)],
        altars: [(30, ALTAR_R), (90, ALTAR_R), (150, ALTAR_R), (210, ALTAR_R), (270, ALTAR_R), (330, ALTAR_R)],
        high_ground: false,
    },
    FieldRow {
        name: "THE HANGED WOOD",
        bottom: 10,
        top: 20,
        rule: Rule::Wood,
        first_kind: 6,
        kind_count: 7,
        waystones: [(120, EDGE_R), (230, EDGE_R), (350, EDGE_R), (45, MID_R), (165, MID_R), (285, MID_R), (80, RIM_R)],
        altars: [(15, ALTAR_R), (75, ALTAR_R), (135, ALTAR_R), (195, ALTAR_R), (255, ALTAR_R), (315, ALTAR_R)],
        high_ground: false,
    },
    FieldRow {
        name: "THE MOON MARSH",
        bottom: 20,
        top: 30,
        rule: Rule::Marsh,
        first_kind: 13,
        kind_count: 7,
        waystones: [(110, EDGE_R), (200, EDGE_R), (320, EDGE_R), (70, MID_R), (190, MID_R), (310, MID_R), (120, RIM_R)],
        altars: [(40, ALTAR_R), (100, ALTAR_R), (160, ALTAR_R), (220, ALTAR_R), (280, ALTAR_R), (340, ALTAR_R)],
        high_ground: false,
    },
    FieldRow {
        name: "THE HERMIT'S PEAKS",
        bottom: 30,
        top: 40,
        rule: Rule::Peaks,
        first_kind: 20,
        kind_count: 7,
        waystones: [(125, EDGE_R), (225, EDGE_R), (330, EDGE_R), (50, MID_R), (170, MID_R), (290, MID_R), (90, RIM_R)],
        altars: [(20, ALTAR_R), (80, ALTAR_R), (140, ALTAR_R), (200, ALTAR_R), (260, ALTAR_R), (320, ALTAR_R)],
        high_ground: true,
    },
    FieldRow {
        name: "THE TOWER",
        bottom: 40,
        top: 50,
        rule: Rule::Tower,
        first_kind: 27,
        kind_count: 8,
        waystones: [(135, EDGE_R), (225, EDGE_R), (315, EDGE_R), (45, MID_R), (135, MID_R), (270, MID_R), (90, RIM_R)],
        altars: [(0, ALTAR_R), (60, ALTAR_R), (120, ALTAR_R), (180, ALTAR_R), (240, ALTAR_R), (300, ALTAR_R)],
        high_ground: false,
    },
    FieldRow {
        name: "THE WORLD'S EDGE",
        bottom: 50,
        top: 60,
        rule: Rule::Edge,
        first_kind: 35,
        kind_count: 7,
        waystones: [(105, EDGE_R), (210, EDGE_R), (335, EDGE_R), (65, MID_R), (185, MID_R), (305, MID_R), (110, RIM_R)],
        altars: [(25, ALTAR_R), (85, ALTAR_R), (145, ALTAR_R), (205, ALTAR_R), (265, ALTAR_R), (325, ALTAR_R)],
        high_ground: true,
    },
];

/// Class XP (and coin) of a kill by the kind's field, in percent (job B1, `balance.md`). THE TOWER's rooms and
/// corridors let a hero kill about a tenth of what the open fields give an hour, so a kill there pays more;
/// without it the curve fell eightfold at level 40 and a hero of 40 to 50 was better off in THE HERMIT'S PEAKS.
pub const FIELD_KILL_XP_PCT: [u32; 6] = [100, 100, 100, 100, 800, 100];

// ---- rings
pub const HEART_PX: i32 = 2_500;
pub const MIDDLE_PX: i32 = 6_000;
/// Levels spread from the rim (this far from the heart) to the centre.
pub const LEVEL_RIM_PX: i32 = 8_192;
pub const RING_EDGE: u8 = 0;
pub const RING_MIDDLE: u8 = 1;
pub const RING_HEART: u8 = 2;
/// Density: target = min(cap, 400 + ring weight per hero).
pub const DENSITY_BASE: u32 = 400;
/// The base is at most this much a hero, so a hero alone (or a small party) is not met by the whole 400:
/// a change from the contract, from the lone kiting bot (rules_built.md).
pub const DENSITY_BASE_PER_HERO: u32 = 60;
pub const RING_WEIGHT: [u32; 3] = [12, 20, 32];
/// The gate from town sits this far in from the south edge (px).
pub const GATE_INSET_PX: i32 = 96;

// ---- terrain
pub const WALL: u8 = 1;
pub const MIRE: u8 = 2;
pub const ROAD: u8 = 4;
pub const DARK: u8 = 8;
/// A cell of a QUIET zone (rules 6, quiet zones): no births, and closed to monsters (their walking and the flow field).
pub const QUIET: u8 = 16;
/// Deep water and other blocking ground drawn apart from rock: a wall cell with the mire bit (it blocks like any wall).
pub const WATER: u8 = WALL | MIRE;
/// What a monster may not stand on or walk through.
pub const MONSTER_BLOCK: u8 = WALL | QUIET;
// ---- quiet zones and shrines (rules 6, quiet zones)
/// The entrance's quiet zone round the gate, an intermission's, and a waystone's ward: radius in cells.
pub const QUIET_GATE_R: i32 = 10;
pub const QUIET_MID_R: i32 = 8;
pub const QUIET_WARD_R: i32 = 4;
/// The neutral ring round every quiet zone, in cells past its radius: no hero strikes and no HEALTH REGEN (her own 1%
/// a second, gear and skills) within it or inside the zone, so the zone's edge cannot be worked from safety.
pub const NEUTRAL_RING: i32 = 3;
/// Open ground cleared round a quiet zone beyond its radius (cells), so monsters can walk round it.
pub const QUIET_RING: i32 = 6;
/// Intermissions: 3 to 5 a field, from this far from the heart (px) to that far, spread evenly in depth.
pub const QUIET_MID_MIN: i32 = 3;
pub const QUIET_MID_MAX: i32 = 5;
pub const QUIET_DEPTH_OUT_PX: i32 = 6_400;
pub const QUIET_DEPTH_IN_PX: i32 = 2_900;
/// An intermission stands within this many degrees either side of the line from the gate to the heart, and at
/// least this far (cells) from every site and from other zones.
pub const QUIET_SPREAD_DEG: i32 = 70;
/// Each intermission's angle from the heart is within this many degrees of the one before it (the first's of the
/// gate's), so the way from zone to zone winds inward instead of crossing the field.
pub const QUIET_STEP_DEG: i32 = 30;
pub const QUIET_APART: i32 = 30;
/// A hero within this of a shrine's centre touches it (px).
pub const SHRINE_PX: i32 = 28;
/// A monster found inside a quiet zone is pushed out at least this fast (px a tick).
pub const QUIET_PUSH_PX: i32 = 6;
/// No passage narrower than this many cells.
pub const MIN_PASSAGE: i32 = 6;
/// Open ground kept around every site (cells).
pub const SITE_CLEAR: i32 = 6;
pub const ROAD_MOVE_PCT: i32 = 10;
pub const MIRE_MOVE_PCT: i32 = -30;
/// Births 400 to 700 px from a hero, 250 to 450 when she stands in the dark.
pub const BIRTH_MIN_PX: i32 = 400;
pub const BIRTH_MAX_PX: i32 = 700;
pub const DARK_BIRTH_MIN_PX: i32 = 250;
pub const DARK_BIRTH_MAX_PX: i32 = 450;
pub const WOOD_PATH_MIN: i32 = 6;
pub const WOOD_PATH_MAX: i32 = 10;
pub const PEAKS_PASS: i32 = 6;
pub const TOWER_DOOR: i32 = 6;
pub const EDGE_BRIDGE: i32 = 8;

// ---- cursed chests (rules 6, things to find)
/// Cursed chests a field: two in the edge ring, two in the middle, one in the heart (`CHEST_RINGS`).
pub const CHESTS: usize = 5;
pub const CHEST_RINGS: [u8; CHESTS] = [RING_EDGE, RING_EDGE, RING_MIDDLE, RING_MIDDLE, RING_HEART];
/// A hero within this of a chest (px) who presses interact wakes it.
pub const CHEST_PX: i32 = 32;
/// The curse: this long a surge of extra monsters round the chest; the heroes still up within `CHEST_NEAR_PX` when
/// it ends open it. Then it lies spent this long before it can be woken again.
pub const CHEST_SURGE: u32 = super::secs(45);
pub const CHEST_REST: u32 = super::secs(8 * 60);
pub const CHEST_NEAR_PX: i32 = 420;
/// The surge: this many more monsters in the density target while a chest wakes, half the births round it (px).
pub const CHEST_SURGE_EXTRA: u32 = 700;
pub const CHEST_BIRTH_MIN_PX: i32 = 300;
pub const CHEST_BIRTH_MAX_PX: i32 = 520;
/// A chest stands this far (px) from every site, quiet zone and other chest, on open ground.
pub const CHEST_APART_PX: i32 = 900;
pub const CHEST_TRIES: u32 = 200;
/// A chest's state (`Chest::state`): shut (wake it), waking (the surge), spent (resting).
pub const CHEST_SHUT: u8 = 0;
pub const CHEST_WAKING: u8 = 1;
pub const CHEST_SPENT: u8 = 2;
/// The CHEST event's states: woken, opened (paid), lost (nobody near when the curse ended).
pub const CHEST_WOKE: u8 = 0;
pub const CHEST_OPENED: u8 = 1;
pub const CHEST_LOST: u8 = 2;

// ---- rites (rules 6, public events)
/// A field posts its first rite this long after it opens, the next this long after one ends (won, failed or faded).
pub const RITE_FIRST: u32 = super::secs(4 * 60);
pub const RITE_EVERY: u32 = super::secs(8 * 60);
/// A posted rite waits this long for a hero to step into its circle, then fades.
pub const RITE_POST: u32 = super::secs(3 * 60);
/// Once begun, the heroes have this long to make its kills inside the circle.
pub const RITE_SECS: u32 = super::secs(90);
/// The circle (px): a hero inside it begins the rite, a monster dying inside it counts.
pub const RITE_PX: i32 = 300;
/// Heroes up within this (px) when the last kill falls are paid its chest (`R_RITE`).
pub const RITE_NEAR_PX: i32 = 460;
/// Kills asked: the base, more for each other hero inside when it begins, and the most.
pub const RITE_GOAL: u32 = 150;
pub const RITE_GOAL_PER_HERO: u32 = 75;
pub const RITE_GOAL_MAX: u32 = 600;
/// While a rite runs, this many more monsters in the density target, and every other birth comes round it (px).
pub const RITE_SURGE_EXTRA: u32 = 900;
pub const RITE_BIRTH_MIN_PX: i32 = 340;
pub const RITE_BIRTH_MAX_PX: i32 = 560;
pub const RITE_TRIES: u32 = 64;
/// A rite is posted this far (px) from a random hero: off her screen, a short walk.
pub const RITE_SPOT_MIN_PX: i32 = 600;
pub const RITE_SPOT_MAX_PX: i32 = 1_300;
/// `Rite::state`: waiting to post, posted (step in), running.
pub const RITE_WAIT: u8 = 0;
pub const RITE_POSTED: u8 = 1;
pub const RITE_RUNNING: u8 = 2;
/// The RITE event's states.
pub const RITE_POST_EV: u8 = 0;
pub const RITE_BEGAN: u8 = 1;
pub const RITE_WON: u8 = 2;
pub const RITE_FAILED: u8 = 3;
pub const RITE_FADED: u8 = 4;

// ---- THE BESET LANTERN (rules 6, public events; `lantern.rs`)
/// The first lantern is set down this long after a field opens, the next this long after one ends.
pub const LANTERN_FIRST: u32 = super::secs(7 * 60);
pub const LANTERN_EVERY: u32 = super::secs(13 * 60);
/// A lantern waits this long for a hero to come to it, then goes dark by itself.
pub const LANTERN_POST: u32 = super::secs(3 * 60);
/// A hero this near (px) lights the siege; heroes this near when it is lit make it bigger, and when it ends are paid.
pub const LANTERN_BEGIN_PX: i32 = 120;
pub const LANTERN_NEAR_PX: i32 = 460;
/// The siege lasts this long once lit; three waves come `LANTERN_WAVE_GAP` apart, each from its own side.
pub const LANTERN_SECS: u32 = super::secs(100);
pub const LANTERN_WAVES: u8 = 3;
pub const LANTERN_WAVE_GAP: u32 = super::secs(30);
/// A wave's monsters: the base, more for each other hero near when it was lit, and the most (over the horde's own:
/// three waves of a party of five are 3 x 200 = 600 more monsters round the lantern for a minute or two). On ground
/// below the first class skill's level (THE FOOL'S ROAD: novices have no skill that strikes a crowd, so a party of them
/// kills little faster than one) a wave is smaller and grows less with the party.
pub const LANTERN_WAVE: u32 = 32;
pub const LANTERN_WAVE_PER_HERO: u32 = 44;
pub const LANTERN_NOVICE_WAVE: u32 = 27;
pub const LANTERN_NOVICE_WAVE_PER_HERO: u32 = 14;
pub const LANTERN_WAVE_MAX: u32 = 200;
/// Where a wave is born: this far (px) from the lantern, within this many degrees of its side.
pub const LANTERN_BIRTH_MIN_PX: i32 = 380;
pub const LANTERN_BIRTH_MAX_PX: i32 = 540;
pub const LANTERN_SPREAD_DEG: i32 = 25;
/// A siege's monsters are this many levels over the ground's.
pub const LANTERN_LEVEL_UP: u8 = 1;
/// The lantern's health at level 1. A party of skilled heroes clears a wave before it reaches the flame, so the flame
/// burns faster the more were near when it was lit: `100 / (100 + LANTERN_HEALTH_SHARE_PCT x n)` of it, n the heroes
/// past the second (a pair keeps it whole), up to `LANTERN_HEROES_COUNTED`. On a novice's ground it is stronger and grows with the party instead: there the
/// flame is worn by the field's own horde following the heroes to it (more heroes, more horde), not by the waves.
pub const LANTERN_HEALTH: u32 = 8_000;
pub const LANTERN_HEALTH_SHARE_PCT: u32 = 40;
pub const LANTERN_NOVICE_HEALTH: u32 = 13_600;
pub const LANTERN_NOVICE_HEALTH_PER_HERO: u32 = 9_000;
pub const LANTERN_HEROES_COUNTED: u32 = 12;
/// Monsters this near the flame (px) strike it on the contact cadence.
pub const LANTERN_STRIKE_PX: i32 = 48;
/// Its ground: clear of the field's border by this much (px), set down this far from a random hero.
pub const LANTERN_PX: i32 = 300;
pub const LANTERN_SPOT_MIN_PX: i32 = 600;
pub const LANTERN_SPOT_MAX_PX: i32 = 1_300;
/// A rite or a lantern is set down with no safe place or its neutral ring this near (px): the fight round it is open.
pub const EVENT_CLEAR_PX: i32 = 96;
/// BROTHER MOTH: a penitent (`KINDS` 4), a CHAMPION two levels over his wave; slain, the flame mends this share.
pub const LANTERN_MOTH_KIND: u8 = 4;
pub const LANTERN_MOTH_LEVEL_UP: u8 = 2;
pub const LANTERN_MOTH_MEND_PCT: u32 = 25;
/// `Lantern::state`: waiting to be set down, set down (come to it), lit (the siege).
pub const LANTERN_WAIT: u8 = 0;
pub const LANTERN_POSTED: u8 = 1;
pub const LANTERN_RUNNING: u8 = 2;
/// The LANTERN event's states.
pub const LANTERN_POST_EV: u8 = 0;
pub const LANTERN_BEGAN: u8 = 1;
pub const LANTERN_WAVE_EV: u8 = 2;
pub const LANTERN_MOTH: u8 = 3;
pub const LANTERN_HELD: u8 = 4;
pub const LANTERN_LOST: u8 = 5;
pub const LANTERN_DARK: u8 = 6;
pub const LANTERN_MOTH_FLED: u8 = 7;

// ---- camps (rules 6, things to find)
/// Camps a field: one in the edge ring, two in the middle, one in the heart (`CAMP_RINGS`).
pub const CAMPS: usize = 4;
pub const CAMP_RINGS: [u8; CAMPS] = [RING_EDGE, RING_MIDDLE, RING_MIDDLE, RING_HEART];
/// A camp stands this far (px) from every site, quiet zone, chest and other camp, on open ground.
pub const CAMP_APART_PX: i32 = 900;
pub const CAMP_TRIES: u32 = 400;
/// Its guards (`CAMP_ELITES` of them elite) round its captain (`ELITE | CHAMPION`), `CAMP_LEVEL_UP` over the ground,
/// born `CAMP_GUARD_MIN_PX` to `CAMP_GUARD_MAX_PX` from its middle.
pub const CAMP_GUARDS: u32 = 24;
pub const CAMP_ELITES: u32 = 4;
pub const CAMP_LEVEL_UP: u8 = 2;
pub const CAMP_GUARD_MIN_PX: i32 = 40;
pub const CAMP_GUARD_MAX_PX: i32 = 170;
/// The camp sleeps (its folk held still where they stand) until a hero comes this near (px); then its guards are
/// loosed for good and the captain fights while a hero is near him.
pub const CAMP_WAKE_PX: i32 = 480;
/// A camp first stands this long after the field opens; it stands again this long after its captain dies, once no
/// hero is within `CAMP_CLEAR_PX` (it never rises in sight).
pub const CAMP_FIRST: u32 = super::secs(60);
pub const CAMP_EVERY: u32 = super::secs(7 * 60);
pub const CAMP_CLEAR_PX: i32 = 900;
/// `Camp::state`: waiting to stand, standing asleep, awake (its guards loosed).
pub const CAMP_WAITING: u8 = 0;
pub const CAMP_ASLEEP: u8 = 1;
pub const CAMP_AWAKE: u8 = 2;
/// The CAMP event's states: stood, woke, broken (its captain slain; a REWARD of the same tick pays it).
pub const CAMP_STOOD: u8 = 0;
pub const CAMP_WOKE: u8 = 1;
pub const CAMP_BROKEN: u8 = 2;

// ---- gathering (rules 6, gathering)
/// Nodes a field. `NODE_RING` of them are spread over the rings: four ember veins (embers, for the smith, and the
/// field's ore), four seams of the field's own material (for the home's crafts), four patches of nightshade
/// (potions) and three cairns of the dead (essence, `tables::life`). After them come the fishing spots: two on
/// the shores of every glade's pond. `NODES` is the most a field holds.
pub const NODES: usize = NODE_RING + 2 * super::life::GLADES;
pub const NODE_RING: usize = 15;
pub const NODE_VEIN: u8 = 0;
pub const NODE_SEAM: u8 = 1;
pub const NODE_HERB: u8 = 2;
pub const NODE_KINDS: [u8; NODE_RING] = [0, 1, 2, 0, 1, 2, 0, 1, 2, 0, 1, 2, 4, 4, 4];
pub const NODE_RINGS: [u8; NODE_RING] = [
    RING_EDGE, RING_EDGE, RING_EDGE, RING_EDGE, RING_MIDDLE, RING_MIDDLE, RING_MIDDLE, RING_MIDDLE, RING_HEART, RING_HEART, RING_MIDDLE, RING_EDGE,
    RING_EDGE, RING_MIDDLE, RING_HEART,
];
/// A node lies this far (px) from every site, quiet zone, chest, camp and other node, on open ground.
pub const NODE_APART_PX: i32 = 450;
pub const NODE_TRIES: u32 = 300;
/// A hero works a node from this near (px), holding interact.
pub const GATHER_PX: i32 = 40;
/// Ticks of work a node of each kind asks, and ticks it takes to grow back once gathered (vein, seam, nightshade,
/// fishing spot, cairn): the fish are back in a moment, so a hero may fish on and on.
pub const NODE_WORK: [u32; 5] = [super::secs(3), super::secs(3), super::secs(2), super::secs(4), super::secs(4)];
pub const NODE_REGROW: [u32; 5] = [super::secs(150), super::secs(180), super::secs(120), super::secs(8), super::secs(150)];
/// Each gathering skill level past 1 works a node this much faster (%): level 99 in about half the time.
pub const GATHER_SPEED_PCT: u32 = 1;

/// Ticks of work a node of `kind` asks of a hero at gathering skill `level` (at least 1).
pub const fn node_work(kind: u8, level: u8) -> u32 {
    node_work_at(kind, level, 0)
}
/// The same for a hero whose gems add `speed_pct` of GATHER SPEED: her skill's percent and the gems' add up.
pub const fn node_work_at(kind: u8, level: u8, speed_pct: u32) -> u32 {
    let l = if level == 0 { 0 } else { level as u32 - 1 };
    let t = NODE_WORK[kind as usize % NODE_WORK.len()] * 100 / (100 + GATHER_SPEED_PCT * l + speed_pct);
    if t == 0 { 1 } else { t }
}
/// `Node::state`.
pub const NODE_READY: u8 = 0;
pub const NODE_SPENT: u8 = 1;
/// The GATHER event's states: work begun, dropped (let go, walked off, fallen), done (a REWARD of the same tick
/// pays it), grown back.
pub const GATHER_BEGUN: u8 = 0;
pub const GATHER_DROPPED: u8 = 1;
pub const GATHER_DONE: u8 = 2;
pub const GATHER_GROWN: u8 = 3;
/// Gathering skills (saved on the hero by the gateway): MINING works ember veins, HARVESTING seams, HERBLORE
/// nightshade (the node's kind is the skill; FISHING and RUNECRAFT, kinds 3 and 4, are in `tables::life`). Levels 1
/// to `GATHER_LEVEL_MAX`; a gather pays `GATHER_XP_BASE` + the node's ground level of XP in its skill (a fish its
/// own XP).
pub const GATHER_SKILLS: [&str; 3] = ["MINING", "HARVESTING", "HERBLORE"];
pub const GATHER_LEVEL_MAX: u8 = 99;
pub const GATHER_XP_BASE: u64 = 20;

/// XP a gathering skill needs to reach `level` (1 needs none): 30 (L-1)^2 + 70 (L-1).
pub const fn gather_xp_to_reach(level: u8) -> u64 {
    let l = if level == 0 { 0 } else { level as u64 - 1 };
    30 * l * l + 70 * l
}

/// The level of a gathering skill holding `xp` (1 to `GATHER_LEVEL_MAX`).
pub const fn gather_level(xp: u64) -> u8 {
    let mut l = 1u8;
    while l < GATHER_LEVEL_MAX && gather_xp_to_reach(l + 1) <= xp {
        l += 1;
    }
    l
}
/// A gathered node wakes something one time in `NODE_WAKE_ONE_IN` (a field with births, not a vault or the yard):
/// `NODE_WAKE_PACK` monsters of the field's kinds (the first an elite), `NODE_WAKE_LEVEL_UP` over the ground, born
/// `NODE_WAKE_MIN_PX` to `NODE_WAKE_MAX_PX` from the node (event state `GATHER_WOKE`, after `GATHER_DONE`).
pub const NODE_WAKE_ONE_IN: u64 = 5;
pub const NODE_WAKE_PACK: u32 = 8;
pub const NODE_WAKE_LEVEL_UP: u8 = 1;
pub const NODE_WAKE_MIN_PX: i32 = 110;
pub const NODE_WAKE_MAX_PX: i32 = 220;
pub const GATHER_WOKE: u8 = 4;
/// A fishing spot's line (`gather.rs`, `fish_step`): a fish bit (strike now), and a fish missed (struck too soon,
/// too late, or lost on the reel: the spot is ready again).
pub const GATHER_BITE: u8 = 5;
pub const GATHER_MISSED: u8 = 6;
/// `Node::phase`: no line (every node but a fishing spot being fished), waiting for the bite, bitten, reeling.
pub const FISH_NONE: u8 = 0;
pub const FISH_WAIT: u8 = 1;
pub const FISH_BITTEN: u8 = 2;
pub const FISH_REEL: u8 = 3;
