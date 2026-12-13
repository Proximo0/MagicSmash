//! The six potions of the belt (rules section 7) and what a fall takes.

use super::secs;

// ---- potions
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PotionFx {
    Heal(u32),
    Effect(u8),
    /// Not drunk: when she would be FALLEN she rises instead with this % health.
    Phoenix(u32),
    /// A bound rune (runecrafting): the skill slots of this mask are ready again at once (`READY_*`).
    Ready(u8),
}

#[derive(Clone, Copy, Debug)]
pub struct Potion {
    pub name: &'static str,
    pub fx: PotionFx,
    pub carried: u8,
    /// Ticks between uses.
    pub rest: u16,
}

pub const P_HEALING: u8 = 0;
pub const P_VEIL: u8 = 1;
pub const P_WHETSTONE: u8 = 2;
pub const P_INK: u8 = 3;
pub const P_GAMBLER: u8 = 4;
pub const P_PHOENIX: u8 = 5;
/// An empty belt slot.
pub const P_NONE: u8 = u8::MAX;

pub const POTIONS: [Potion; 6] = [
    Potion { name: "HEALING DRAUGHT", fx: PotionFx::Heal(35), carried: 3, rest: secs(10) as u16 },
    Potion { name: "VEIL OF ASH", fx: PotionFx::Effect(super::classes::FX_VEIL), carried: 2, rest: secs(30) as u16 },
    Potion { name: "WHETSTONE OIL", fx: PotionFx::Effect(super::classes::FX_WHETSTONE), carried: 2, rest: secs(30) as u16 },
    Potion { name: "SCHOLAR'S INK", fx: PotionFx::Effect(super::classes::FX_INK), carried: 1, rest: 0 },
    Potion { name: "GAMBLER'S COIN", fx: PotionFx::Effect(super::classes::FX_GAMBLER), carried: 1, rest: 0 },
    Potion { name: "PHOENIX ASH", fx: PotionFx::Phoenix(30), carried: 1, rest: 0 },
];
pub const BELT: usize = 3;
