//! The monster kinds (rules section 4: the 42 of the six fields, then the night kinds, then the bands), the numbers
//! of the 14 behaviours and of the spells (the bands' own numbers are in `bands.rs`).

use super::secs;

/// Behaviour bits: a kind may carry several ("brute, splitter").
pub type Beh = u16;
pub const WALKER: Beh = 1 << 0;
pub const SWARM: Beh = 1 << 1;
pub const RUNNER: Beh = 1 << 2;
pub const BRUTE: Beh = 1 << 3;
pub const SHIELDED: Beh = 1 << 4;
pub const BURSTER: Beh = 1 << 5;
pub const SPLITTER: Beh = 1 << 6;
pub const SPITTER: Beh = 1 << 7;
pub const LOBBER: Beh = 1 << 8;
pub const LEAPER: Beh = 1 << 9;
pub const HOWLER: Beh = 1 << 10;
pub const MENDER: Beh = 1 << 11;
pub const WAILER: Beh = 1 << 12;
pub const DRAINER: Beh = 1 << 13;
pub const BEHAVIOURS: usize = 14;

/// No kind (a splitter's child when it is not one).
pub const NO_KIND: u8 = u8::MAX;

#[derive(Clone, Copy, Debug)]
pub struct Kind {
    pub name: &'static str,
    /// Field id 0..5.
    pub field: u8,
    pub beh: Beh,
    /// px per second.
    pub speed: u32,
    pub health: u32,
    /// Contact damage per hit (every `CONTACT_EVERY` ticks).
    pub damage: u32,
    pub xp: u32,
    /// Born in clutches of this many.
    pub clutch: u8,
    /// Contact hits per cadence (2: "hits twice as often").
    pub hits: u8,
    /// A splitter's smaller kind.
    pub split: u8,
    /// Spawn weight within its field.
    pub weight: u32,
    /// The spell it casts (`CAST_NONE`, `CAST_ACID`, `CAST_BOLT`, `CAST_RUNE`, a band's), and whether only its elites,
    /// champions and named rares do.
    pub cast: u8,
    pub cast_elites: bool,
}

const fn k(name: &'static str, field: u8, beh: Beh, speed: u32, health: u32, damage: u32, xp: u32) -> Kind {
    let clutch = if beh & SWARM != 0 { SWARM_CLUTCH } else { 1 };
    let weight = if beh & BRUTE != 0 {
        WEIGHT_BRUTE
    } else if beh & SWARM != 0 {
        WEIGHT_SWARM
    } else {
        WEIGHT_BASE
    };
    Kind { name, field, beh, speed, health, damage, xp, clutch, hits: 1, split: NO_KIND, weight, cast: CAST_NONE, cast_elites: false }
}
/// A kind that casts `spell`: every one of it.
const fn casts(mut kd: Kind, spell: u8) -> Kind {
    kd.cast = spell;
    kd
}
/// A kind whose elites, champions and named rares cast `spell`.
const fn elites_cast(mut kd: Kind, spell: u8) -> Kind {
    kd.cast = spell;
    kd.cast_elites = true;
    kd
}
const fn clutch(mut kd: Kind, n: u8) -> Kind {
    kd.clutch = n;
    kd.weight = WEIGHT_CLUTCH;
    kd
}
const fn split(mut kd: Kind, into: u8) -> Kind {
    kd.split = into;
    kd
}
const fn twice(mut kd: Kind) -> Kind {
    kd.hits = 2;
    kd
}

pub const SWARM_CLUTCH: u8 = 8;
pub const WEIGHT_BASE: u32 = 4;
pub const WEIGHT_SWARM: u32 = 1;
pub const WEIGHT_CLUTCH: u32 = 2;
pub const WEIGHT_BRUTE: u32 = 1;

// Kind ids of the splitters' children.
pub const HANGED_MAN: u8 = 6;
pub const DROWNED: u8 = 13;
pub const CINDERLING: u8 = 28;
pub const ASH_LEGIONARY: u8 = 35;

pub const KINDS: [Kind; 53] = [
    // 0 THE FOOL'S ROAD
    k("plague rat", 0, SWARM, 55, 18, 3, 1),
    k("carrion crow", 0, RUNNER, 70, 22, 4, 1),
    k("scarecrow", 0, WALKER, 40, 45, 6, 2),
    casts(k("bloated pilgrim", 0, BURSTER, 30, 60, 6, 3), CAST_ACID),
    elites_cast(k("penitent", 0, SPITTER, 40, 35, 5, 2), CAST_BOLT),
    k("gravedigger", 0, BRUTE, 25, 140, 10, 5),
    // 6 THE HANGED WOOD
    k("hanged man", 1, WALKER, 40, 50, 7, 2),
    k("noose spider", 1, LEAPER, 60, 30, 6, 2),
    clutch(k("wood wolf", 1, RUNNER, 75, 30, 6, 2), 4),
    k("wisp", 1, BURSTER, 65, 15, 8, 1),
    elites_cast(k("wood witch", 1, LOBBER, 35, 40, 9, 3), CAST_RUNE),
    casts(k("bark wight", 1, SHIELDED, 35, 90, 8, 4), CAST_ACID),
    split(k("lumberer", 1, BRUTE | SPLITTER, 22, 180, 12, 6), HANGED_MAN),
    // 13 THE MOON MARSH
    k("drowned", 2, WALKER, 45, 55, 7, 2),
    k("leech", 2, SWARM | DRAINER, 60, 16, 3, 1),
    k("eel knight", 2, RUNNER, 80, 45, 8, 3),
    elites_cast(k("marsh light", 2, WAILER, 50, 30, 4, 2), CAST_BOLT),
    k("toadstone", 2, LOBBER, 30, 60, 10, 3),
    elites_cast(k("bog hag", 2, MENDER, 35, 70, 6, 4), CAST_RUNE),
    casts(split(k("corpse barge", 2, BRUTE | SPLITTER, 20, 220, 12, 7), DROWNED), CAST_ACID),
    // 20 THE HERMIT'S PEAKS
    k("goat cultist", 3, WALKER, 45, 55, 8, 2),
    k("flagellant", 3, RUNNER, 85, 25, 11, 2),
    casts(k("rune carver", 3, SPITTER, 40, 45, 8, 3), CAST_RUNE),
    k("cliff harpy", 3, LEAPER, 70, 35, 8, 3),
    k("bone piper", 3, HOWLER, 40, 60, 5, 4),
    elites_cast(k("frost revenant", 3, WAILER, 40, 80, 8, 4), CAST_BOLT),
    k("stone anchorite", 3, BRUTE | SHIELDED, 20, 240, 13, 7),
    // 27 THE TOWER
    k("shard", 4, WALKER, 50, 25, 4, 1),
    k("cinderling", 4, SWARM, 55, 20, 4, 1),
    k("hound", 4, RUNNER, 70, 30, 6, 2),
    casts(k("bloat", 4, BURSTER, 30, 60, 6, 3), CAST_ACID),
    casts(k("censor", 4, SPITTER, 40, 40, 5, 2), CAST_BOLT),
    k("guard", 4, SHIELDED, 35, 80, 8, 4),
    twice(k("swords", 4, WALKER, 45, 50, 7, 3)),
    split(k("coffin", 4, BRUTE | SPLITTER, 20, 120, 10, 5), CINDERLING),
    // 35 THE WORLD'S EDGE
    k("ash legionary", 5, SHIELDED, 45, 90, 9, 4),
    clutch(k("pit hound", 5, RUNNER, 90, 35, 8, 2), 4),
    k("hollow angel", 5, LEAPER, 70, 50, 10, 4),
    casts(k("void eye", 5, SPITTER, 40, 45, 10, 3), CAST_BOLT),
    casts(k("blood priest", 5, HOWLER | MENDER, 40, 70, 6, 5), CAST_RUNE),
    elites_cast(k("flesh choir", 5, WAILER | DRAINER, 35, 110, 8, 5), CAST_ACID),
    split(k("the unmade", 5, BRUTE | SPLITTER, 22, 260, 14, 8), ASH_LEGIONARY),
    // 42 the night kinds: after every field's own run, so no kind's number moves (a kind's card is its number)
    twice(k("werewolf", 1, RUNNER, 80, 120, 7, 7)),
    k("ghost", 2, WAILER, 55, 40, 5, 3),
    casts(k("vampire", 4, DRAINER, 50, 150, 11, 9), CAST_BOLT),
    // 45 the bands (14 Dec 2026, `bands.rs`): no part of the horde either, after the night kinds for the same reason
    casts(k("skeleton archer", 0, WALKER, 40, 40, 6, 3), CAST_ARROW),
    casts(k("brigand", 1, RUNNER, 55, 50, 7, 4), CAST_VOLLEY),
    casts(k("bog reaver", 2, RUNNER, 60, 80, 9, 5), CAST_AXE),
    casts(clutch(k("goblin sapper", 3, SWARM, 55, 26, 5, 2), 4), CAST_BOMB),
    casts(k("lantern monk", 4, WALKER, 35, 80, 6, 6), CAST_WISP),
    casts(k("ash colossus", 5, BRUTE | SHIELDED, 22, 360, 15, 12), CAST_FIRE),
    // 51 two more bands (15 Dec 2026, Curtis: more enemy projectile variety): bone shards and poison bolts
    casts(k("bone wraith", 3, WAILER, 50, 60, 8, 5), CAST_SHARDS),
    casts(k("plague doctor", 2, WALKER, 40, 70, 8, 5), CAST_POISON),
];

// ---- the night kinds (rules 4, the night kinds)
/// `KINDS[NIGHT_FIRST..]`: no part of a field's horde. `night.rs` sends a pack of `pack` for each hero of the
/// kind's field every `every` ticks.
pub const NIGHT_FIRST: u8 = 42;
/// A band (`bands.rs`) is a night row with a level floor, a distance it keeps and a distance it waits for.
#[derive(Clone, Copy, Debug)]
pub struct NightRow {
    pub kind: u8,
    pub pack: u8,
    pub every: u32,
    /// Born only where the ground and the hero's ground are at least this level (0: anywhere).
    pub level_min: u8,
    /// It stands still when its hero is this near (px; 0 never): it shoots from there.
    pub stand_px: i32,
    /// It lies in wait, born ahead of her way and still until a hero is this near (px; 0 never).
    pub wake_px: i32,
}
const fn night(kind: u8, pack: u8, every: u32) -> NightRow {
    NightRow { kind, pack, every, level_min: 0, stand_px: 0, wake_px: 0 }
}
pub const NIGHTS: [NightRow; 3] = [night(42, 2, secs(150)), night(43, 3, secs(120)), night(44, 1, secs(150))];
/// Heroes in neighbouring slots are hunted this far apart, so a party's packs do not all come at once; no pack is
/// born while this many packs of its kind for every living hero are still about; a place for one is tried this
/// many times.
pub const NIGHT_STAGGER: u32 = secs(31);
pub const NIGHT_CAP_PACKS: u32 = 2;
pub const NIGHT_TRIES: u64 = 40;

// ---- monster levels, ranks and contact
/// Health x (100 + 18 x (level - 1))%; damage, XP and coin x (100 + 12 x (level - 1))%.
pub const HEALTH_PCT_PER_LEVEL: u32 = 18;
pub const POWER_PCT_PER_LEVEL: u32 = 12;
pub const ELITE_ONE_IN: u64 = 50;
pub const ELITE_HEALTH_MUL: u32 = 4;
pub const ELITE_XP_MUL: u32 = 3;
/// The death of an ELITE or a CHAMPION heals every hero who shares in the kill this percent of her health (13 Dec
/// 2026: with the deck, such a kill dealt a card, and the card most often taken healed a tenth).
pub const ELITE_HEAL_PCT: u32 = 10;
pub const CHAMPION_ONE_IN: u64 = 2_000;
pub const CHAMPION_HEART_ONE_IN: u64 = 800;
pub const CHAMPION_HEALTH_MUL: u32 = 25;
// ---- named rares (rules 6, things to find)
/// One named rare a ring (edge, middle, heart) roams at a time: the first this long after the field opens, the next
/// this long after one dies; health this many times its kind's, its level this much over the ground's (at most 60).
pub const RARE_HEALTH_MUL: u32 = 60;
pub const RARE_FIRST: u32 = super::secs(3 * 60);
pub const RARE_EVERY: u32 = super::secs(10 * 60);
pub const RARE_LEVEL_UP: u8 = 3;
/// A camp's folk (rules 6, things to find): held asleep, never recycled; the guards lose it when the camp wakes.
pub const CAMP: u8 = 16;
pub const RARE_TRIES: u32 = 32;
/// A rare stands still until a hero is this near (px).
pub const RARE_WAKE_PX: i32 = 450;
/// Their names: `RARE_NAMES[(kind * 5 + ring) % len]` then THE and the kind's name.
pub const RARE_NAMES: [&str; 16] = [
    "GRAVEMAW", "OLD HOLLOW", "MOTHER ASH", "WIDOW GRAY", "SEXTON", "BLACK AGNES", "RUSTJAW", "PALE TOM", "CINDERWICK",
    "MOURNSONG", "GALLOWS JACK", "HUSH", "ABBOT CROWE", "KNELL", "SOUR MARY", "BONEWARDEN",
];
pub const CHAMPION_DAMAGE_MUL: u32 = 2;
pub const CHAMPION_XP_MUL: u32 = 20;
/// Contact: within 20 px, every 10 ticks.
pub const CONTACT_PX: i32 = 20;
pub const CONTACT_EVERY: u32 = 10;
/// A monster this close to its target stops.
pub const STOP_PX: i32 = 14;
/// Inside two cells a monster walks straight at the hero with the highest threat / distance.
pub const CLOSE_CELLS: u32 = 2;

// ---- behaviours
pub const RUNNER_NEAR_PX: i32 = 160;
pub const RUNNER_SPRINT_TICKS: u8 = secs(1) as u8;
pub const RUNNER_REST_TICKS: u8 = secs(2) as u8;
pub const RUNNER_SPEED_PCT: u32 = 200;
pub const SHIELD_FRONT_TAKEN_PCT: u32 = 70;
pub const BURST_PX: i32 = 40;
pub const BURST_DAMAGE_MUL: u32 = 2;
pub const BURST_DELAY: u16 = 10;
pub const SPLIT_INTO: u32 = 4;
pub const SPITTER_STOP_PX: i32 = 150;
pub const SPIT_SPEED_PX_S: i32 = 90;
pub const SPIT_LIFE: u16 = secs(3) as u16;
pub const SPIT_EVERY: u8 = secs(2) as u8;
/// A monster bolt hits a hero this close to it.
pub const SPIT_HIT_PX: i32 = 12;
pub const LOBBER_STOP_PX: i32 = 250;
pub const LOB_PX: i32 = 50;
pub const LOB_DELAY: u16 = secs(1) as u16;
pub const LOB_EVERY: u8 = secs(3) as u8;
pub const LEAP_NEAR_PX: i32 = 200;
pub const LEAP_EVERY: u8 = secs(5) as u8;
pub const HOWL_PX: i32 = 100;
pub const HOWL_SPEED_PCT: u32 = 120;
pub const MEND_PX: i32 = 100;
pub const MEND_EVERY: u32 = secs(2);
pub const MEND_PCT: u32 = 4;
pub const WAIL_PX: i32 = 80;
pub const WAIL_MOVE_PCT: i32 = -20;
/// Monster bolts and lobbed circles share one pool.
pub const SHOT_POOL: usize = 4_096;

// ---- spells (rules 4, monsters that cast)
pub const CAST_NONE: u8 = 0;
pub const CAST_ACID: u8 = 1;
pub const CAST_BOLT: u8 = 2;
pub const CAST_RUNE: u8 = 3;
/// The bands' spells (rules 4, the bands; their own numbers are in `bands.rs`).
pub const CAST_ARROW: u8 = 4;
pub const CAST_VOLLEY: u8 = 5;
pub const CAST_AXE: u8 = 6;
pub const CAST_BOMB: u8 = 7;
pub const CAST_WISP: u8 = 8;
pub const CAST_FIRE: u8 = 9;
pub const CAST_SHARDS: u8 = 10;
pub const CAST_POISON: u8 = 11;
/// A spell's numbers. A caster casts on its beat (every `every` ticks, by its slot) at the hero it is coming for,
/// when she is `min_px` to `near_px` away; `warn` ticks later it strikes within `px` for `dmg_pct` of the caster's
/// contact damage. The warning is the glob's flight, the aim, the rune's charge.
#[derive(Clone, Copy, Debug)]
pub struct SpellRow {
    pub name: &'static str,
    pub every: u32,
    pub near_px: i32,
    pub min_px: i32,
    pub warn: u16,
    pub px: i32,
    pub dmg_pct: u32,
}
pub const SPELLS: [SpellRow; 12] = [
    SpellRow { name: "none", every: 1, near_px: 0, min_px: 0, warn: 0, px: 0, dmg_pct: 0 },
    SpellRow { name: "acid", every: secs(5), near_px: 190, min_px: 40, warn: 24, px: 26, dmg_pct: 100 },
    SpellRow { name: "bolt", every: secs(4), near_px: 210, min_px: 50, warn: 16, px: 10, dmg_pct: 160 },
    SpellRow { name: "rune", every: secs(6), near_px: 260, min_px: 0, warn: 30, px: 44, dmg_pct: 220 },
    SpellRow { name: "arrow", every: secs(3), near_px: 250, min_px: 40, warn: 14, px: 9, dmg_pct: 130 },
    SpellRow { name: "volley", every: secs(4), near_px: 220, min_px: 40, warn: 18, px: 9, dmg_pct: 90 },
    SpellRow { name: "axe", every: secs(3), near_px: 220, min_px: 60, warn: 22, px: 16, dmg_pct: 150 },
    SpellRow { name: "bomb", every: secs(5), near_px: 200, min_px: 50, warn: 20, px: 38, dmg_pct: 200 },
    SpellRow { name: "wisp", every: secs(6), near_px: 280, min_px: 0, warn: 20, px: 9, dmg_pct: 110 },
    SpellRow { name: "fire", every: secs(5), near_px: 240, min_px: 0, warn: 22, px: 13, dmg_pct: 140 },
    SpellRow { name: "shards", every: secs(4), near_px: 210, min_px: 30, warn: 20, px: 8, dmg_pct: 70 },
    SpellRow { name: "poison", every: secs(4), near_px: 220, min_px: 50, warn: 18, px: 9, dmg_pct: 70 },
];
/// Acid lies as a pool this long and bites every `ACID_BITE_EVERY` ticks for this percent of its splash.
pub const ACID_POOL_TICKS: u16 = secs(4) as u16;
pub const ACID_BITE_EVERY: u16 = 10;
pub const ACID_POOL_PCT: i64 = 35;
/// A bolt flies this fast and this far; no wall may stand between the caster and its hero (but on high ground).
pub const BOLT_SPEED_PX_S: i32 = 220;
pub const BOLT_REACH_PX: i32 = 260;
/// An aiming caster stands still; pushed, pulled or stunned more than this far (px) off its spot, the aim breaks.
pub const AIM_SLIP_PX: i32 = 12;
/// A rune's eruption and a bolt's end are shown this many ticks (no damage: the client draws them from state).
pub const BLAST_TICKS: u16 = 8;
pub const SPARK_TICKS: u16 = 5;
/// No spell is begun at a hero within this many ticks of the last one cast at her, however many casters are in
/// reach (shorter than every warning but an aim's, so the spells on their way tell it), and a field holds this
/// many spells of every stage; a caster with no room walks on.
pub const CAST_GAP: u16 = 20;
/// Nothing below this level casts: the outer ring of THE FOOL'S ROAD, where a new hero learns to walk and strike.
pub const CAST_LEVEL_MIN: u8 = 4;
pub const SPELL_POOL: usize = 2_048;

// ---- monster effects (three small timers)
pub const SLOW_SPEED_PCT: u32 = 50;
/// Cursed monsters take 15% more from everyone (the HEXER's passive).
pub const CURSE_TAKEN_PCT: u32 = 115;
pub const CURSE_SPREAD_PX: i32 = 60;
