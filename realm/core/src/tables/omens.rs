//! Omens (rules 6, omens): the Blood Moon the realm's kills raise over the fields, and the curse shrines a hero may
//! choose to wake. Both bring more and harder monsters and better finds; neither is ever forced on a new hero alone.

use super::secs;

// ---- the Blood Moon
/// The gateway raises a Blood Moon each time the realm's heroes have slain this many more monsters (every field and
/// copy together), unless one is up or the last set less than `MOON_REST` ago (the count waits for it).
pub const MOON_KILLS: u64 = 25_000;
/// It stands this long on the realm's clock, then sets.
pub const MOON_TICKS: u32 = secs(4 * 60);
/// The least time between one setting and the next rising.
pub const MOON_REST: u32 = secs(20 * 60);
/// Under it the horde and its packs are born this many levels over the ground (at most `CLASS_LEVEL_MAX`).
pub const MOON_LEVEL_UP: u8 = 2;
/// Under it a pack comes for each hero every `MOON_EVERY` (staggered by her slot), while fewer than
/// `MOON_CAP_PER_HERO` of the omen's monsters a hero are up; one member in `MOON_ELITE_ONE_IN` is born ELITE.
pub const MOON_EVERY: u32 = secs(5);
pub const MOON_CAP_PER_HERO: u32 = 36;
pub const MOON_ELITE_ONE_IN: u64 = 4;
/// Luck under it: this many points more for every hero (each a percent on the server's item rolls).
pub const MOON_LUCK: i32 = 50;

// ---- curse shrines
/// Curse shrines a field: one in the edge ring and one in the middle, placed from the seed on the finished map,
/// never on or near safe ground (`CURSE_CLEAR_CELLS` past every quiet zone's neutral ring), `CURSE_APART_PX` from
/// every site, quiet zone, chest and camp. One with no room in `CURSE_TRIES` tries is left out.
pub const CURSE_SHRINES: usize = 2;
pub const CURSE_RINGS: [u8; CURSE_SHRINES] = [super::RING_EDGE, super::RING_MIDDLE];
pub const CURSE_TRIES: u32 = 256;
pub const CURSE_APART_PX: i32 = 700;
pub const CURSE_CLEAR_CELLS: i32 = 6;
/// A hero on her feet pressing interact within this (px) of a resting shrine takes its curse.
pub const CURSE_PX: i32 = 36;
/// The curse lasts this long; the shrine then sleeps `CURSE_REST` before another may take it.
pub const CURSE_TICKS: u32 = secs(2 * 60);
pub const CURSE_REST: u32 = secs(6 * 60);
/// While she is cursed a pack comes for her every `CURSE_EVERY`, while fewer than `CURSE_CAP` of the omen's monsters
/// are up for her; they are born `CURSE_LEVEL_UP` over the ground. Her luck is `CURSE_LUCK` points more.
pub const CURSE_EVERY: u32 = secs(3);
pub const CURSE_CAP: u32 = 48;
pub const CURSE_LEVEL_UP: u8 = 1;
pub const CURSE_LUCK: i32 = 100;
/// `CurseShrine::state`: resting (may be taken), cursing (its hero is cursed), asleep (`left` until it rests).
pub const CURSE_READY: u8 = 0;
pub const CURSE_ON: u8 = 1;
pub const CURSE_ASLEEP: u8 = 2;
/// The CURSE event's states: taken by `hero`, run out, lifted (she fell or left).
pub const CURSE_TAKEN: u8 = 0;
pub const CURSE_ENDED: u8 = 1;
pub const CURSE_LIFTED: u8 = 2;

// ---- the omen's packs
/// Tries to find a place for a pack, and the slot stagger of the heroes' beats.
pub const OMEN_TRIES: u64 = 12;
pub const OMEN_STAGGER: u32 = 7;
/// Clutches in a pack.
pub const OMEN_PACK: u32 = 2;
