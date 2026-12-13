//! Peaceful places and the life skills (rules 6, peaceful places and life skills): glades, their ponds and what a
//! hero does there besides fighting. Every number of them is here.

use super::fields::{RING_EDGE, RING_MIDDLE};

// ---- sheltered ground
/// A cell of sheltered ground: a glade, the vale by the first gate, its paddock. Nothing of the horde is born on it
/// (births, night packs, a woken node's pack), and the client draws it green. A glade's cells are `QUIET` too.
pub const TAME: u8 = 32;

// ---- glades (rules 6, peaceful places)
/// Glades a field: the first a short walk from the gate, then one in each of `GLADE_RINGS`.
pub const GLADES: usize = 3;
pub const GLADE_RINGS: [u8; GLADES - 1] = [RING_EDGE, RING_MIDDLE];
/// A glade's quiet ground: radius in cells. Its pond lies `POND_OFF` cells north of its middle, `POND_R` cells wide
/// each way, with a smaller bay beside it.
pub const GLADE_R: i32 = 10;
pub const POND_OFF: i32 = 4;
pub const POND_R: i32 = 3;
pub const POND_BAY_R: i32 = 2;
/// The first glade lies this far from the gate (px), north of it; the others anywhere in their ring.
pub const GLADE_GATE_MIN_PX: i32 = 1_150;
pub const GLADE_GATE_MAX_PX: i32 = 1_800;
/// It lies within this many degrees either side of north of the gate.
pub const GLADE_GATE_SPREAD_DEG: i32 = 65;
/// A glade's middle is at least this far (cells) from every site, quiet zone and other glade, and this far from
/// the field's rim.
pub const GLADE_APART: i32 = 30;
pub const GLADE_RIM: i32 = 24;
/// Tries a glade: the first `GLADE_OPEN_TRIES` only take ground of which `GLADE_OPEN_PCT` percent can be walked
/// already, the next `GLADE_REACH_TRIES` ground whose middle can, the rest any ground.
pub const GLADE_TRIES: u32 = 900;
pub const GLADE_OPEN_TRIES: u32 = 600;
pub const GLADE_REACH_TRIES: u32 = 200;
pub const GLADE_OPEN_PCT: i32 = 70;
