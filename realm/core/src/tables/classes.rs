//! Classes, their weapons and skills, the ten jobs, and the hero effects (rules section 3).

use super::secs;

/// The attack shapes the core implements once.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Shape {
    /// A cone toward the nearest monster: width in degrees, radius px.
    Arc { deg: i32, px: i32 },
    /// A circle on the hero.
    Ring { px: i32 },
    /// Flies to the nearest monster in reach; hits `1 + pierce` along its line; may burst; stops at walls.
    Bolt { reach: i32, pierce: u8, burst: i32 },
    /// A circle at the nearest monster in reach, landing after `delay` ticks.
    Drop { reach: i32, px: i32, delay: u16 },
}

#[derive(Clone, Copy, Debug)]
pub struct Weapon {
    pub name: &'static str,
    pub shape: Shape,
    pub damage: u32,
    /// Ticks between attacks.
    pub every: u32,
    pub push_px: i32,
    /// Ticks a monster it strikes stays slowed (an arc or a ring; the HALBERD's hook).
    pub slow: u8,
}

#[derive(Clone, Copy, Debug)]
pub struct ClassRow {
    pub name: &'static str,
    pub health: u32,
    pub health_per_level: u32,
    pub weapon: Weapon,
    /// Tenths: 10 is a threat of one.
    pub threat: i32,
    pub skill1: u8,
    pub skill2: u8,
    /// The other skill she may pick for each slot at the trainer (`Sheet::picks` bit 0 and bit 1; job K1).
    pub alt1: u8,
    pub alt2: u8,
    pub jobs: [u8; 2],
    pub passive: Passive,
}

/// A class's or job's passive as numbers (zero means none). Implemented once in `hero.rs`/`attack.rs`.
#[derive(Clone, Copy, Debug, Default)]
pub struct Passive {
    /// Pushed this percent as far (knight, dwarf: 50).
    pub pushed_pct: u32,
    /// Takes this percent less damage from every blow (knight: 15). The class that draws the horde shrugs some of it
    /// (28 Dec 2026: party pilots showed the knight leading a party took twice anyone's damage).
    pub guard_pct: u32,
    /// Skill cooldowns this percent shorter (mage: 15).
    pub cdr_pct: u32,
    pub move_pct: i32,
    /// Raises this percent as fast (priest: 200).
    pub raise_pct: u32,
    /// Allies within `aura_px` take `aura_pct` less (paladin).
    pub aura_pct: u32,
    pub aura_px: i32,
    /// Weapon healing: the most hurt ally within `heal_px` regains `heal_pct` of her health per attack.
    pub heal_pct: u32,
    pub heal_px: i32,
    /// Overrides the class threat (tenths).
    pub threat: i32,
    /// PROVOKE also pulls monsters this far inward.
    pub provoke_pull_px: i32,
    /// +1% damage per this many % health missing (berserker: 2).
    pub dmg_per_missing: u32,
    /// The weapon bolt bursts a second time for this percent.
    pub second_burst_pct: u32,
    /// LONGBOW pierce override.
    pub pierce: u8,
    pub reach_pct: u32,
    /// Extra damage to ELITES, CHAMPIONS and bosses.
    pub elite_pct: u32,
    /// Heals also shield (unhurt) the ally under this % health.
    pub shield_under_pct: u32,
    /// Weapon damage x this percent and its healing x `heal_mul_pct`.
    pub weapon_dmg_mul_pct: u32,
    pub heal_mul_pct: u32,
    /// +`ally_dmg_pct` per ally within `ally_px`, at most `ally_dmg_max`.
    pub ally_dmg_pct: u32,
    pub ally_dmg_max: u32,
    pub ally_px: i32,
}

const NO: Passive = Passive {
    pushed_pct: 0,
    guard_pct: 0,
    cdr_pct: 0,
    move_pct: 0,
    raise_pct: 0,
    aura_pct: 0,
    aura_px: 0,
    heal_pct: 0,
    heal_px: 0,
    threat: 0,
    provoke_pull_px: 0,
    dmg_per_missing: 0,
    second_burst_pct: 0,
    pierce: 0,
    reach_pct: 0,
    elite_pct: 0,
    shield_under_pct: 0,
    weapon_dmg_mul_pct: 0,
    heal_mul_pct: 0,
    ally_dmg_pct: 0,
    ally_dmg_max: 0,
    ally_px: 0,
};

/// The KNIGHT's guard: she takes this percent less from every blow (`Passive::guard_pct`).
pub const KNIGHT_GUARD_PCT: u32 = 15;
/// The most a class and job guard together take off a blow.
pub const GUARD_CAP_PCT: u32 = 50;

pub const NOVICE: u8 = 0;
pub const KNIGHT: u8 = 1;
pub const MAGE: u8 = 2;
pub const ARCHER: u8 = 3;
pub const PRIEST: u8 = 4;
pub const PALADIN: u8 = 5;
pub const HALBERDIER: u8 = 6;
/// No skill or job.
pub const NONE: u8 = u8::MAX;

pub const CLASSES: [ClassRow; 7] = [
    ClassRow {
        name: "NOVICE",
        health: 240,
        health_per_level: 24,
        weapon: Weapon { name: "DIRK", shape: Shape::Arc { deg: 90, px: 48 }, damage: 14, every: 12, push_px: 0, slow: 0 },
        threat: 10,
        skill1: S_WHIRL,
        skill2: S_SECOND_WIND,
        alt1: NONE,
        alt2: NONE,
        jobs: [NONE, NONE],
        passive: NO,
    },
    ClassRow {
        name: "KNIGHT",
        health: 432,
        health_per_level: 43,
        weapon: Weapon { name: "CLEAVE", shape: Shape::Arc { deg: 110, px: 72 }, damage: 30, every: 10, push_px: 12, slow: 0 },
        threat: 20,
        skill1: S_CHARGE,
        skill2: S_PROVOKE,
        alt1: S_SWEEP,
        alt2: S_RALLY,
        jobs: [J_WARDEN, J_BERSERKER],
        passive: Passive { pushed_pct: 50, guard_pct: KNIGHT_GUARD_PCT, ..NO },
    },
    ClassRow {
        name: "MAGE",
        health: 216,
        health_per_level: 22,
        weapon: Weapon { name: "FIREBALL", shape: Shape::Bolt { reach: 320, pierce: 0, burst: 60 }, damage: 40, every: 16, push_px: 0, slow: 0 },
        threat: 8,
        skill1: S_NOVA,
        skill2: S_METEOR,
        alt1: S_FIRESTORM,
        alt2: S_FROST_RING,
        jobs: [J_ARCHMAGE, J_HEXER],
        passive: Passive { cdr_pct: 15, ..NO },
    },
    ClassRow {
        name: "ARCHER",
        health: 240,
        health_per_level: 24,
        weapon: Weapon { name: "LONGBOW", shape: Shape::Bolt { reach: 400, pierce: 4, burst: 0 }, damage: 40, every: 10, push_px: 0, slow: 0 },
        threat: 8,
        skill1: S_VOLLEY,
        skill2: S_TUMBLE,
        alt1: S_PIN,
        alt2: S_SNARE,
        jobs: [J_RANGER, J_SHARPSHOOTER],
        passive: Passive { move_pct: 8, ..NO },
    },
    ClassRow {
        name: "PRIEST",
        health: 264,
        health_per_level: 26,
        weapon: Weapon { name: "HOLY LIGHT", shape: Shape::Ring { px: 96 }, damage: 28, every: 12, push_px: 0, slow: 0 },
        threat: 7,
        skill1: S_CONSECRATE,
        skill2: S_SANCTUARY,
        alt1: S_HOLY_BURST,
        alt2: S_PENANCE,
        jobs: [J_ORACLE, J_INQUISITOR],
        passive: Passive { raise_pct: 200, heal_pct: 3, heal_px: 160, ..NO },
    },
    ClassRow {
        name: "PALADIN",
        health: 360,
        health_per_level: 36,
        weapon: Weapon { name: "SMITE", shape: Shape::Drop { reach: 200, px: 60, delay: 6 }, damage: 36, every: 12, push_px: 0, slow: 0 },
        threat: 16,
        skill1: S_HAMMERFALL,
        skill2: S_AEGIS,
        alt1: S_JUDGMENT,
        alt2: S_HALLOWED,
        jobs: [J_TEMPLAR, J_CRUSADER],
        passive: Passive { aura_pct: 8, aura_px: 100, ..NO },
    },
    // The line holder (13 Dec 2026): a long narrow reach that shoves the horde back and hooks it slow, and skills
    // that drag monsters together for everyone else's blows.
    ClassRow {
        name: "HALBERDIER",
        health: 336,
        health_per_level: 34,
        weapon: Weapon { name: "HALBERD", shape: Shape::Arc { deg: 50, px: 110 }, damage: 34, every: 12, push_px: 20, slow: secs(1) as u8 },
        threat: 14,
        skill1: S_REAP,
        skill2: S_STAKES,
        alt1: S_IMPALE,
        alt2: S_STAND_FAST,
        jobs: [J_SENTINEL, J_HEADSMAN],
        passive: Passive { elite_pct: 15, ..NO },
    },
];

/// Where a skill or ultimate acts.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Act {
    /// Heals the caster `pct` of her health.
    HealSelf { pct: u32 },
    /// A timed hero effect on the caster.
    SelfEffect { fx: u8 },
    /// A timed hero effect on every ally within `px` (the caster too).
    GroupEffect { px: i32, fx: u8 },
    /// Allies within `px` heal `pct`, and the downed among them rise.
    GroupHeal { px: i32, pct: u32 },
    /// A circle on the hero: damage and stun ticks.
    Ring { px: i32, dmg: u32, stun: u8 },
    /// `count` drops on the thickest cells within `reach`, `every` ticks apart.
    Thick { reach: i32, px: i32, dmg: u32, delay: u16, count: u8, every: u16 },
    /// `n` weapon bolts in a fan of `deg`.
    Volley { n: u8, deg: i32 },
    /// Dash `len` px (toward the nearest monster, or along her movement), damaging and stunning along it,
    /// then leaving a zone row (or `NONE`).
    Dash { len: i32, dmg: u32, stun: u8, along_move: bool, zone: u8 },
    /// A zone row on the hero, or at the thickest cell within `reach` when `reach > 0`.
    Zone { zone: u8, reach: i32 },
    /// Curses monsters within `px` for `ticks`.
    Curse { px: i32, ticks: u8 },
    /// A circle on the hero: damage and stun ticks, and every monster in it is dragged `pull` px toward her.
    Pull { px: i32, pull: i32, dmg: u32, stun: u8 },
}

#[derive(Clone, Copy, Debug)]
pub struct Skill {
    pub name: &'static str,
    /// Class level it comes at (ranks count from here).
    pub level: u8,
    pub cooldown: u32,
    pub act: Act,
}

pub const S_SECOND_WIND: u8 = 0;
pub const S_PROVOKE: u8 = 1;
pub const S_CHARGE: u8 = 2;
pub const S_NOVA: u8 = 3;
pub const S_METEOR: u8 = 4;
pub const S_VOLLEY: u8 = 5;
pub const S_TUMBLE: u8 = 6;
pub const S_SANCTUARY: u8 = 7;
pub const S_CONSECRATE: u8 = 8;
pub const S_AEGIS: u8 = 9;
pub const S_HAMMERFALL: u8 = 10;
pub const U_RAMPART: u8 = 11;
pub const U_BLOOD_RAGE: u8 = 12;
pub const U_CATACLYSM: u8 = 13;
pub const U_PLAGUE: u8 = 14;
pub const U_HAIL: u8 = 15;
pub const U_DEADEYE: u8 = 16;
pub const U_BENEDICTION: u8 = 17;
pub const U_PYRE: u8 = 18;
pub const U_MARTYR: u8 = 19;
pub const U_CRUSADE: u8 = 20;
pub const S_WHIRL: u8 = 21;
pub const S_SWEEP: u8 = 22;
pub const S_RALLY: u8 = 23;
pub const S_FIRESTORM: u8 = 24;
pub const S_FROST_RING: u8 = 25;
pub const S_PIN: u8 = 26;
pub const S_SNARE: u8 = 27;
pub const S_HOLY_BURST: u8 = 28;
pub const S_PENANCE: u8 = 29;
pub const S_JUDGMENT: u8 = 30;
pub const S_HALLOWED: u8 = 31;
pub const S_REAP: u8 = 32;
pub const S_STAKES: u8 = 33;
pub const S_IMPALE: u8 = 34;
pub const S_STAND_FAST: u8 = 35;
pub const U_HARVEST: u8 = 36;
pub const U_BEHEAD: u8 = 37;
/// `Sheet::picks`: the second choice for skill 1, for skill 2.
pub const PICK_ALT1: u8 = 1;
pub const PICK_ALT2: u8 = 2;

/// The class (and its first skill, a damage skill for every class) comes at 10; its second skill at 15.
pub const SKILL1_LEVEL: u8 = 10;
pub const SKILL2_LEVEL: u8 = 15;
pub const JOB_LEVEL: u8 = 40;
/// The novice has both skills from level 1: WHIRL (damage) and SECOND WIND (a heal: with SECOND WIND from level 5,
/// a lone level 1 novice survived the ten-minute kiting gate in 7 seeds of 10, not 8).
pub const NOVICE_SKILL_LEVEL: u8 = 1;
pub const NOVICE_SKILL2_LEVEL: u8 = 1;
/// A rank is `1 + (class level - skill level) / 10`, at most 5; each adds 15%.
pub const RANK_LEVELS: u8 = 10;
pub const RANK_MAX: u8 = 5;
pub const RANK_PCT: u32 = 15;

pub const SKILLS: [Skill; 38] = [
    Skill { name: "SECOND WIND", level: NOVICE_SKILL2_LEVEL, cooldown: secs(20), act: Act::HealSelf { pct: 40 } },
    Skill { name: "PROVOKE", level: SKILL2_LEVEL, cooldown: secs(20), act: Act::SelfEffect { fx: FX_PROVOKE } },
    Skill { name: "CHARGE", level: SKILL1_LEVEL, cooldown: secs(14), act: Act::Dash { len: 200, dmg: 80, stun: secs(1) as u8, along_move: false, zone: NONE } },
    Skill { name: "NOVA", level: SKILL1_LEVEL, cooldown: secs(25), act: Act::Ring { px: 200, dmg: 160, stun: 0 } },
    Skill { name: "METEOR", level: SKILL2_LEVEL, cooldown: secs(30), act: Act::Thick { reach: 400, px: 140, dmg: 400, delay: 30, count: 1, every: 0 } },
    Skill { name: "VOLLEY", level: SKILL1_LEVEL, cooldown: secs(15), act: Act::Volley { n: 12, deg: 120 } },
    Skill { name: "TUMBLE", level: SKILL2_LEVEL, cooldown: secs(10), act: Act::Dash { len: 120, dmg: 60, stun: 0, along_move: true, zone: Z_TUMBLE } },
    Skill { name: "SANCTUARY", level: SKILL2_LEVEL, cooldown: secs(40), act: Act::GroupHeal { px: 200, pct: 40 } },
    Skill { name: "CONSECRATE", level: SKILL1_LEVEL, cooldown: secs(25), act: Act::Zone { zone: Z_CONSECRATE, reach: 0 } },
    Skill { name: "AEGIS", level: SKILL2_LEVEL, cooldown: secs(45), act: Act::GroupEffect { px: 120, fx: FX_AEGIS } },
    Skill { name: "HAMMERFALL", level: SKILL1_LEVEL, cooldown: secs(18), act: Act::Ring { px: 100, dmg: 120, stun: 30 } },
    Skill { name: "RAMPART", level: JOB_LEVEL, cooldown: secs(90), act: Act::Zone { zone: Z_RAMPART, reach: 0 } },
    Skill { name: "BLOOD RAGE", level: JOB_LEVEL, cooldown: secs(90), act: Act::SelfEffect { fx: FX_BLOOD_RAGE } },
    Skill {
        name: "CATACLYSM",
        level: JOB_LEVEL,
        cooldown: secs(120),
        act: Act::Thick { reach: 500, px: 140, dmg: 400, delay: 30, count: 5, every: secs(1) as u16 },
    },
    Skill { name: "PLAGUE", level: JOB_LEVEL, cooldown: secs(90), act: Act::Curse { px: 300, ticks: secs(10) as u8 } },
    Skill { name: "HAIL", level: JOB_LEVEL, cooldown: secs(100), act: Act::Zone { zone: Z_HAIL, reach: 400 } },
    Skill { name: "DEADEYE", level: JOB_LEVEL, cooldown: secs(90), act: Act::SelfEffect { fx: FX_DEADEYE } },
    Skill { name: "BENEDICTION", level: JOB_LEVEL, cooldown: secs(120), act: Act::GroupEffect { px: 300, fx: FX_BENEDICTION } },
    Skill { name: "PYRE", level: JOB_LEVEL, cooldown: secs(90), act: Act::Zone { zone: Z_PYRE, reach: 0 } },
    Skill { name: "MARTYR", level: JOB_LEVEL, cooldown: secs(120), act: Act::GroupEffect { px: 200, fx: FX_MARTYR } },
    Skill { name: "CRUSADE", level: JOB_LEVEL, cooldown: secs(90), act: Act::SelfEffect { fx: FX_CRUSADE } },
    Skill { name: "WHIRL", level: NOVICE_SKILL_LEVEL, cooldown: secs(8), act: Act::Ring { px: 90, dmg: 80, stun: 0 } },
    // The second choice for each slot (job K1): picked at the trainer, the same level as the skill it stands for.
    Skill { name: "SWEEP", level: SKILL1_LEVEL, cooldown: secs(12), act: Act::Ring { px: 110, dmg: 110, stun: 10 } },
    Skill { name: "RALLY", level: SKILL2_LEVEL, cooldown: secs(35), act: Act::GroupHeal { px: 140, pct: 20 } },
    Skill {
        name: "FIRESTORM",
        level: SKILL1_LEVEL,
        cooldown: secs(20),
        act: Act::Thick { reach: 400, px: 100, dmg: 140, delay: 20, count: 3, every: 15 },
    },
    Skill { name: "FROST RING", level: SKILL2_LEVEL, cooldown: secs(20), act: Act::Ring { px: 160, dmg: 40, stun: 40 } },
    Skill { name: "PIN", level: SKILL1_LEVEL, cooldown: secs(6), act: Act::Volley { n: 5, deg: 30 } },
    Skill { name: "SNARE", level: SKILL2_LEVEL, cooldown: secs(14), act: Act::Zone { zone: Z_TUMBLE, reach: 300 } },
    Skill { name: "HOLY BURST", level: SKILL1_LEVEL, cooldown: secs(15), act: Act::Ring { px: 160, dmg: 90, stun: 0 } },
    Skill { name: "PENANCE", level: SKILL2_LEVEL, cooldown: secs(30), act: Act::Curse { px: 250, ticks: secs(8) as u8 } },
    Skill {
        name: "JUDGMENT",
        level: SKILL1_LEVEL,
        cooldown: secs(14),
        act: Act::Thick { reach: 260, px: 80, dmg: 200, delay: 12, count: 1, every: 0 },
    },
    Skill { name: "HALLOWED GROUND", level: SKILL2_LEVEL, cooldown: secs(30), act: Act::Zone { zone: Z_CONSECRATE, reach: 0 } },
    // The HALBERDIER's (13 Dec 2026): two skills, their second choices and the two ultimates.
    Skill { name: "REAP", level: SKILL1_LEVEL, cooldown: secs(14), act: Act::Pull { px: 130, pull: 60, dmg: 90, stun: 0 } },
    Skill { name: "STAKES", level: SKILL2_LEVEL, cooldown: secs(22), act: Act::Zone { zone: Z_STAKES, reach: 0 } },
    Skill { name: "IMPALE", level: SKILL1_LEVEL, cooldown: secs(10), act: Act::Thick { reach: 130, px: 44, dmg: 240, delay: 5, count: 1, every: 0 } },
    Skill { name: "STAND FAST", level: SKILL2_LEVEL, cooldown: secs(30), act: Act::GroupEffect { px: 140, fx: FX_STAND_FAST } },
    Skill { name: "HARVEST", level: JOB_LEVEL, cooldown: secs(100), act: Act::Pull { px: 260, pull: 200, dmg: 200, stun: 30 } },
    Skill { name: "BEHEAD", level: JOB_LEVEL, cooldown: secs(90), act: Act::Thick { reach: 140, px: 60, dmg: 1200, delay: 10, count: 1, every: 0 } },
];

#[derive(Clone, Copy, Debug)]
pub struct Job {
    pub name: &'static str,
    pub class: u8,
    pub ultimate: u8,
    pub passive: Passive,
}

pub const J_WARDEN: u8 = 0;
pub const J_BERSERKER: u8 = 1;
pub const J_ARCHMAGE: u8 = 2;
pub const J_HEXER: u8 = 3;
pub const J_RANGER: u8 = 4;
pub const J_SHARPSHOOTER: u8 = 5;
pub const J_ORACLE: u8 = 6;
pub const J_INQUISITOR: u8 = 7;
pub const J_TEMPLAR: u8 = 8;
pub const J_CRUSADER: u8 = 9;
pub const J_SENTINEL: u8 = 10;
pub const J_HEADSMAN: u8 = 11;

pub const JOBS: [Job; 12] = [
    Job { name: "WARDEN", class: KNIGHT, ultimate: U_RAMPART, passive: Passive { threat: 26, provoke_pull_px: 40, weapon_dmg_mul_pct: 200, ..NO } },
    Job { name: "BERSERKER", class: KNIGHT, ultimate: U_BLOOD_RAGE, passive: Passive { threat: 14, dmg_per_missing: 3, ..NO } },
    Job { name: "ARCHMAGE", class: MAGE, ultimate: U_CATACLYSM, passive: Passive { second_burst_pct: 100, ..NO } },
    // The HEXER's "cursed monsters take 15% more" is `CURSE_TAKEN_PCT`: only PLAGUE curses.
    Job { name: "HEXER", class: MAGE, ultimate: U_PLAGUE, passive: NO },
    Job { name: "RANGER", class: ARCHER, ultimate: U_HAIL, passive: Passive { pierce: 8, move_pct: 10, ..NO } },
    Job { name: "SHARPSHOOTER", class: ARCHER, ultimate: U_DEADEYE, passive: Passive { reach_pct: 25, elite_pct: 30, ..NO } },
    Job { name: "ORACLE", class: PRIEST, ultimate: U_BENEDICTION, passive: Passive { shield_under_pct: 30, ..NO } },
    Job { name: "INQUISITOR", class: PRIEST, ultimate: U_PYRE, passive: Passive { weapon_dmg_mul_pct: 200, heal_mul_pct: 50, ..NO } },
    Job { name: "TEMPLAR", class: PALADIN, ultimate: U_MARTYR, passive: Passive { aura_pct: 14, aura_px: 140, weapon_dmg_mul_pct: 135, ..NO } },
    Job { name: "CRUSADER", class: PALADIN, ultimate: U_CRUSADE, passive: Passive { ally_dmg_pct: 2, ally_dmg_max: 20, ally_px: 100, ..NO } },
    Job { name: "SENTINEL", class: HALBERDIER, ultimate: U_HARVEST, passive: Passive { threat: 20, aura_pct: 6, aura_px: 100, ..NO } },
    Job { name: "HEADSMAN", class: HALBERDIER, ultimate: U_BEHEAD, passive: Passive { elite_pct: 25, weapon_dmg_mul_pct: 125, ..NO } },
];

/// A timed hero effect row. Percents add within the effects group; `unhurt` takes no damage; `nofall`
/// cannot drop below 1 health.
#[derive(Clone, Copy, Debug)]
pub struct Effect {
    pub name: &'static str,
    pub ticks: u16,
    pub dmg_pct: i32,
    pub as_pct: i32,
    pub move_pct: i32,
    pub taken_pct: i32,
    pub unhurt: bool,
    pub nofall: bool,
    pub xp_pct: i32,
    pub luck: i32,
}

const E: Effect = Effect { name: "", ticks: 0, dmg_pct: 0, as_pct: 0, move_pct: 0, taken_pct: 0, unhurt: false, nofall: false, xp_pct: 0, luck: 0 };

pub const FX_PROVOKE: u8 = 0;
pub const FX_AEGIS: u8 = 1;
pub const FX_RAMPART: u8 = 2;
pub const FX_BLOOD_RAGE: u8 = 3;
pub const FX_BENEDICTION: u8 = 4;
pub const FX_MARTYR: u8 = 5;
pub const FX_CRUSADE: u8 = 6;
pub const FX_DEADEYE: u8 = 7;
pub const FX_RAISED: u8 = 8;
pub const FX_VEIL: u8 = 9;
pub const FX_WHETSTONE: u8 = 10;
pub const FX_INK: u8 = 11;
pub const FX_GAMBLER: u8 = 12;
pub const FX_BLESSED: u8 = 13;
pub const FX_SHIELD: u8 = 14;
pub const FX_DASH: u8 = 15;
/// Bound runes (runecrafting, `tables::life::BOUND`).
pub const FX_FLIGHT: u8 = 16;
pub const FX_STONE: u8 = 17;
pub const FX_STAND_FAST: u8 = 18;
pub const NFX: usize = 19;

pub const EFFECTS: [Effect; NFX] = [
    Effect { name: "PROVOKE", ticks: secs(5) as u16, taken_pct: -50, ..E },
    Effect { name: "AEGIS", ticks: secs(3) as u16, unhurt: true, ..E },
    // RAMPART is renewed by its zone while she stands in it.
    Effect { name: "RAMPART", ticks: ZONE_EVERY as u16 + 1, taken_pct: -40, ..E },
    Effect { name: "BLOOD RAGE", ticks: secs(10) as u16, as_pct: 60, ..E },
    Effect { name: "BENEDICTION", ticks: secs(10) as u16, dmg_pct: 25, as_pct: 25, ..E },
    Effect { name: "MARTYR", ticks: secs(8) as u16, nofall: true, ..E },
    Effect { name: "CRUSADE", ticks: secs(10) as u16, move_pct: 30, ..E },
    // DEADEYE: arrows pierce everything and deal double (+100% in the effects group).
    Effect { name: "DEADEYE", ticks: secs(8) as u16, dmg_pct: 100, ..E },
    Effect { name: "RAISED", ticks: secs(2) as u16, unhurt: true, ..E },
    Effect { name: "VEIL OF ASH", ticks: secs(3) as u16, unhurt: true, ..E },
    Effect { name: "WHETSTONE OIL", ticks: secs(30) as u16, dmg_pct: 20, ..E },
    Effect { name: "SCHOLAR'S INK", ticks: secs(120) as u16, xp_pct: 50, ..E },
    Effect { name: "GAMBLER'S COIN", ticks: secs(120) as u16, luck: 20, ..E },
    // A shrine's blessing (rules 6, quiet zones): a shrine gives it, with full health, to a hero who has none.
    Effect { name: "SHRINE'S BLESSING", ticks: secs(120) as u16, dmg_pct: 10, taken_pct: -10, xp_pct: 10, ..E },
    Effect { name: "SHIELD", ticks: secs(2) as u16, unhurt: true, ..E },
    Effect { name: "DASH", ticks: DASH_TICKS, unhurt: true, ..E },
    Effect { name: "RUNE OF FLIGHT", ticks: secs(12) as u16, move_pct: 25, ..E },
    Effect { name: "RUNE OF STONE", ticks: secs(12) as u16, taken_pct: -30, ..E },
    Effect { name: "STAND FAST", ticks: secs(6) as u16, taken_pct: -25, ..E },
];

/// A dash takes no time; she is unhurt for this many ticks after it.
pub const DASH_TICKS: u16 = 6;
/// A dragged monster (REAP, HARVEST) stops this far from the hero who hooked it.
pub const PULL_STOP_PX: i32 = 20;
/// CRUSADE: SMITE strikes this many targets.
pub const CRUSADE_TARGETS: u8 = 3;

/// A zone row: a circle on the ground that acts every `ZONE_EVERY` ticks.
#[derive(Clone, Copy, Debug)]
pub struct ZoneRow {
    pub name: &'static str,
    pub px: i32,
    pub ticks: u16,
    /// Monster damage per second (halved per act at two acts a second).
    pub dmg_s: u32,
    /// Ally healing, percent of her health per second.
    pub heal_s: u32,
    /// Slows monsters in it.
    pub slow: bool,
    /// A hero effect renewed on allies in it.
    pub fx: u8,
}

pub const ZONE_EVERY: u32 = 10;
pub const ZONE_POOL: usize = 2_048;
pub const Z_TUMBLE: u8 = 0;
pub const Z_CONSECRATE: u8 = 1;
pub const Z_RAMPART: u8 = 2;
pub const Z_HAIL: u8 = 3;
pub const Z_PYRE: u8 = 4;
pub const Z_STAKES: u8 = 5;

pub const ZONES: [ZoneRow; 6] = [
    ZoneRow { name: "TUMBLE", px: 60, ticks: secs(4) as u16, dmg_s: 0, heal_s: 0, slow: true, fx: NONE },
    ZoneRow { name: "CONSECRATE", px: 140, ticks: secs(8) as u16, dmg_s: 20, heal_s: 4, slow: false, fx: NONE },
    ZoneRow { name: "RAMPART", px: 160, ticks: secs(8) as u16, dmg_s: 0, heal_s: 0, slow: false, fx: FX_RAMPART },
    ZoneRow { name: "HAIL", px: 300, ticks: secs(8) as u16, dmg_s: 60, heal_s: 0, slow: false, fx: NONE },
    ZoneRow { name: "PYRE", px: 180, ticks: secs(10) as u16, dmg_s: 90, heal_s: 0, slow: false, fx: NONE },
    ZoneRow { name: "STAKES", px: 110, ticks: secs(6) as u16, dmg_s: 30, heal_s: 0, slow: true, fx: NONE },
];
/// A slowing zone keeps monsters in it slowed this long.
pub const ZONE_SLOW_TICKS: u8 = ZONE_EVERY as u8 + 1;

/// Hero base speed 60 px/s.
pub const HERO_SPEED_PX_S: i32 = 60;
/// `Sheet::walk_pct`: every hero walks at 100; a test server's WALK FAST cheat gives `WALK_FAST_PCT` (four times
/// her walk, under a wall's cell a tick), and a sheet never says more than `WALK_PCT_MAX`.
pub const WALK_PCT_NORMAL: u16 = 100;
pub const WALK_FAST_PCT: u16 = 400;
pub const WALK_PCT_MAX: u16 = 500;
/// SWIFT's move bonus caps at +40%.
pub const SWIFT_CAP_PCT: i32 = 40;
/// WARD's damage reduction caps at 60%.
pub const WARD_CAP_PCT: i32 = 60;
/// Each class level the field counts adds 2% damage (+118% at 60). It replaced the per-outing field level (4% a
/// field level, at most +160%) on 27 Nov 2026; 2 matches what that gave a lone hero over a 5-minute outing
/// (rules_built.md, `measure pace`).
pub const CLASS_LEVEL_DMG_PCT: u32 = 2;
/// A bolt hits monsters this close to its line.
pub const BOLT_HALF_WIDTH_PX: i32 = 10;
/// A weapon's damage grows with its item level (the gear the bench sheet wears): `155 + 4 x (level - 1)`
/// percent of the table's number. The level scaling that keeps the walker gate (600 to 1200 ms) at every
/// level; tuned in rules_built.md.
pub const WEAPON_BASE_PCT: u32 = 155;
pub const WEAPON_PCT_PER_LEVEL: u32 = 4;

/// The weapon's percent at an item level.
pub const fn weapon_pct(item_level: u8) -> u64 {
    let l = if item_level == 0 { 1 } else { item_level };
    (WEAPON_BASE_PCT + WEAPON_PCT_PER_LEVEL * (l as u32 - 1)) as u64
}
