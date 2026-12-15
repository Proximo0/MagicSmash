//! Furnishing a house (docs/realm/homes.md, "Furnishing"): a placed piece is turned to face another way (the turn
//! is the registry's, kept with the item), each CHEST on her floor opens one more page of her strongbox (the store's
//! CHEST tabs 1..4), a chest whose page still holds something cannot be picked up, and at her own WORKBENCH she makes
//! furniture herself: the carpenter's coin is not paid (the materials are).

use super::*;

/// She works at a workbench standing this near it (a cell and a half).
pub const BENCH_REACH_PX: i32 = 72;

impl Homes {
    /// The strongbox's pages open to her: with a house, the box and one page a placed chest (at most four); with no
    /// house (she may only take), every page, so nothing is ever out of reach.
    pub(super) fn chest_tabs(&self, gw: &Gateway, account: i64, now: i64) -> R<u8> {
        if self.st.lock().unwrap().reg.plot_of(account, now).is_none() {
            return Ok(limits::CHEST_TABS as u8);
        }
        let n = self.count_kind(gw, account, catalogue::CHEST)?;
        Ok(1 + n.min(limits::CHEST_TABS as usize - 1) as u8)
    }

    fn count_kind(&self, gw: &Gateway, account: i64, kind: u16) -> R<usize> {
        Ok(gw.store.items_at(PlaceKind::House, account).map_err(serr)?.iter().filter(|i| catalogue::is_kind(i.spec.base, kind)).count())
    }

    /// May this piece leave her floor? A chest whose page (or a later one) still holds something stays.
    pub(super) fn may_lift(&self, gw: &Gateway, account: i64, it: &Item) -> R<()> {
        if !catalogue::is_kind(it.spec.base, catalogue::CHEST) {
            return Ok(());
        }
        let after = 1 + (self.count_kind(gw, account, catalogue::CHEST)?.saturating_sub(1)).min(limits::CHEST_TABS as usize - 1) as u32;
        let kept = gw.store.items_at(PlaceKind::Chest, account).map_err(serr)?;
        if kept.iter().any(|i| i.place.tab >= after) {
            return Err(fail(code::REFUSED, "empty that chest's page of the strongbox first"));
        }
        Ok(())
    }

    pub(super) fn turn(&self, gw: &Gateway, account: i64, here: (u8, u32), item: i64, turn: u8, now: i64) -> R {
        self.my_house(account, here, now)?;
        self.house_item(gw, account, item)?;
        if turn > 3 {
            return Err(bad("a piece turns 0 to 3 quarter turns"));
        }
        self.st.lock().unwrap().reg.set_turn(item, turn);
        ok(HResp::Turned { item, turn })
    }

    /// The turned pieces among a house's items.
    pub(super) fn turns_of(&self, items: &[Item]) -> Vec<(i64, u8)> {
        let st = self.st.lock().unwrap();
        items.iter().filter_map(|i| Some((i.id, st.reg.turn(i.id))).filter(|(_, t)| *t != 0)).collect()
    }

    /// True when she stands at a WORKBENCH in her own paid house.
    pub(super) fn at_workbench(&self, gw: &Gateway, s: &Session, account: i64, here: (u8, u32), now: i64) -> bool {
        if self.my_house(account, here, now).is_err() {
            return false;
        }
        let Some(at) = self.position(gw, s) else { return false };
        gw.store.items_at(PlaceKind::House, account).is_ok_and(|v| v.iter().any(|i| catalogue::is_kind(i.spec.base, catalogue::WORKBENCH) && near(at, cell_px(i.place.slot), BENCH_REACH_PX)))
    }
}
