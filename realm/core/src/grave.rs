//! The gravestone (rules 7). A hero who falls leaves everything she carries where she fell, for `GRAVE_TICKS`:
//! the haul's coin, the class XP she had not banked and her belt's charges (her bag is the server's: it moves it
//! into the stone and back on the same events). Only she can take it back: interact held `GRAVE_HOLD` ticks within
//! `GRAVE_PX` of it. One stone a hero: while it stands, whatever she loses next joins it, where it is and on the
//! clock it has, so a second fall neither moves it nearer nor buys it time. Its time up, what it held is gone.
//! No stone is raised in a vault or a duel yard (nobody falls there).

use crate::events::Event;
use crate::hero::{Hero, IN_INTERACT};
use crate::state::{R, W};
use crate::tables::*;
use crate::util::d2;
use crate::{Field, SUB};

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Grave {
    /// The field it stands in: she carries its clock wherever she goes, and takes it back only there.
    pub field: u8,
    pub x: i32,
    pub y: i32,
    /// Ticks left; 0: no stone.
    pub left: u32,
    /// The haul's coin and the unbanked class XP in it.
    pub coin: u32,
    pub xp: u32,
    /// The belt's charges in it, slot by slot.
    pub belt: [(u8, u8); BELT],
    /// Ticks she has held interact at it (not carried from one copy of a field to another).
    pub hold: u8,
}

impl Grave {
    pub fn stands(&self) -> bool {
        self.left > 0
    }
}

/// Puts one belt's charges on top of another's, slot by slot: the same potion adds up (to `cap` of it when given),
/// an empty slot takes it, another potion's slot leaves it.
fn pour(into: &mut [(u8, u8); BELT], from: &[(u8, u8); BELT], capped: bool) {
    for (to, &(p, n)) in into.iter_mut().zip(from) {
        if n == 0 || !(to.0 == p || to.1 == 0) {
            continue;
        }
        let cap = if capped { POTIONS.get(p as usize).map_or(0, |row| row.carried) } else { u8::MAX };
        *to = (p, to.1.saturating_add(n).min(cap));
    }
}

impl Hero {
    /// A BANK: the haul's coin and the class XP she carries are hers for good; returns both.
    pub(crate) fn bank(&mut self) -> (u32, u32) {
        let (coin, xp) = (std::mem::take(&mut self.coin), std::mem::take(&mut self.class_xp));
        self.sheet.class_xp += u64::from(xp);
        (coin, xp)
    }

    /// Leaves `coin` of her haul, the class XP she has not banked and her belt's charges at her gravestone: the
    /// one standing takes them in, else one is raised where she is, in `field`. The caller has taken `coin` out
    /// of her haul. Returns the XP left there.
    pub fn bury(&mut self, field: u8, coin: u32) -> u32 {
        let xp = std::mem::take(&mut self.class_xp);
        if !self.grave.stands() {
            self.grave = Grave { field, x: self.x, y: self.y, left: GRAVE_TICKS, ..Grave::default() };
        }
        let g = &mut self.grave;
        g.coin = g.coin.saturating_add(coin);
        g.xp = g.xp.saturating_add(xp);
        pour(&mut g.belt, &self.belt, false);
        for slot in self.belt.iter_mut() {
            slot.1 = 0;
        }
        xp
    }

    /// Her gravestone as it stands once she has died where she is with all she carries (a hero who flees a
    /// field, or whose connection is lost: the host buries her as she leaves), and the coin and XP that went in.
    pub fn fled(&self, field: u8) -> (Grave, u32, u32) {
        let mut h = self.clone();
        let coin = std::mem::take(&mut h.coin);
        let xp = h.bury(field, coin);
        (Grave { hold: 0, ..h.grave }, coin, xp)
    }
}

impl Field {
    /// Stones are raised and taken back in a field, never in a vault or a duel yard.
    pub fn graves_here(&self) -> bool {
        self.realm.vault.is_none() && !self.pvp.yard
    }

    /// Every stone's clock, wherever its hero is; one whose time is up is gone with what it held.
    pub(crate) fn graves_tick(&mut self) {
        for (i, h) in self.heroes.iter_mut().enumerate() {
            if !h.present || !h.grave.stands() {
                continue;
            }
            h.grave.left -= 1;
            if h.grave.left == 0 {
                let g = std::mem::take(&mut h.grave);
                self.events.push(Event::Grave { hero: i as u16, state: GRAVE_LOST, coin: g.coin, xp: g.xp });
            }
        }
    }

    /// A hero on her feet by her own stone, holding interact (not the BLOOD MARK's rite): after `GRAVE_HOLD`
    /// ticks the coin, the XP and the belt's charges are hers again, as unbanked as when she fell.
    pub(crate) fn touch_grave(&mut self, i: usize, inp: u16) {
        let here = self.graves_here();
        let field = self.field;
        let h = &mut self.heroes[i];
        let g = h.grave;
        if !g.stands() {
            return;
        }
        let r = (GRAVE_PX * SUB) as i64;
        let at = here && g.field == field && d2(h.x, h.y, g.x, g.y) <= r * r;
        if !at || inp & IN_INTERACT == 0 || inp & crate::pvp::IN_MARK != 0 {
            h.grave.hold = 0;
            return;
        }
        h.grave.hold += 1;
        if h.grave.hold < GRAVE_HOLD {
            return;
        }
        h.coin = h.coin.saturating_add(g.coin);
        h.class_xp = h.class_xp.saturating_add(g.xp);
        pour(&mut h.belt, &g.belt, true);
        h.grave = Grave::default();
        self.events.push(Event::Grave { hero: i as u16, state: GRAVE_TAKEN, coin: g.coin, xp: g.xp });
    }

    /// The stone a hero who left this tick by the gate or a waystone has standing (the host keeps it for her).
    pub fn grave_left(&self, id: u16) -> Option<Grave> {
        self.left_graves.iter().find(|g| g.0 == id).map(|g| g.1)
    }
}

/// A hero's stone in the saved state.
pub(crate) fn put(h: &Hero, w: &mut W) {
    let g = &h.grave;
    for v in [g.left, g.x as u32, g.y as u32, g.coin, g.xp] {
        w.u32(v);
    }
    for b in [g.field, g.hold].into_iter().chain(g.belt.iter().flat_map(|s| [s.0, s.1])) {
        w.u8(b);
    }
}

pub(crate) fn get(h: &mut Hero, r: &mut R) -> Option<()> {
    let g = &mut h.grave;
    (g.left, g.x, g.y, g.coin, g.xp) = (r.u32()?, r.u32()? as i32, r.u32()? as i32, r.u32()?, r.u32()?);
    (g.field, g.hold) = (r.u8()?, r.u8()?);
    for s in g.belt.iter_mut() {
        *s = (r.u8()?, r.u8()?);
    }
    Some(())
}
