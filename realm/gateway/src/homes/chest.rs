//! A house's strongbox and the carpenter's coin pieces (docs/realm/homes.md, "The strongbox" and "Coin pieces").
//!
//! The strongbox is the store's CHEST place of the account (48 slots, any item, and stacks): a fall buries her bag,
//! never what is in it, as with the bank. She stows and takes standing in her own house with its rent paid; when she
//! holds no house any more (the rent ran out, she gave it up) she may still take from it anywhere in town, so nothing
//! is locked away for good. Every move is the store's `MoveItem` or `StackTransfer` by the account as actor: the
//! store judges ownership, nothing is minted or destroyed.

use super::*;

impl Homes {
    /// May she reach her strongbox here? Her own paid house, or anywhere when she holds no house.
    fn chest_reach(&self, account: i64, here: (u8, u32), now: i64, stowing: bool) -> R<()> {
        if self.my_house(account, here, now).is_ok() {
            return Ok(());
        }
        let holds = self.st.lock().unwrap().reg.plot_of(account, now).is_some();
        if stowing || holds {
            return Err(fail(code::NOT_YOURS, "the strongbox is in your own house"));
        }
        Ok(())
    }

    pub(super) fn chest(&self, gw: &Gateway, account: i64, here: (u8, u32), now: i64) -> R {
        self.chest_reach(account, here, now, false)?;
        self.chest_view(gw, account, now)
    }

    fn chest_view(&self, gw: &Gateway, account: i64, now: i64) -> R {
        let items = gw.store.items_at(PlaceKind::Chest, account).map_err(serr)?;
        let stacks = gw.store.stacks(Owner { kind: PlaceKind::Chest, id: account }).map_err(serr)?;
        let tabs = self.chest_tabs(gw, account, now)?;
        ok(HResp::Chest { items: items.iter().map(|i| crate::economy::wire::EItem::of(i).info).collect(), stacks: stacks.into_iter().map(|(k, n)| (k.0, n)).collect(), tabs })
    }

    /// An item from her bag onto a page of the strongbox (`stow` names the page: 0 the box, 1..4 a placed chest) or
    /// back (None); the reply is the strongbox as it is now.
    #[allow(clippy::too_many_arguments)]
    pub(super) fn chest_item(&self, gw: &Gateway, account: i64, h: &Hero, here: (u8, u32), item: i64, stow: Option<u8>, now: i64) -> R {
        self.chest_reach(account, here, now, stow.is_some())?;
        if let Some(tab) = stow {
            if tab >= self.chest_tabs(gw, account, now)? {
                return Err(fail(code::REFUSED, "that page is a chest you have not placed in your house"));
            }
        }
        let it = gw.store.item(item).map_err(serr)?.ok_or_else(|| fail(code::MISSING, "no such item"))?;
        let (from, to) = match stow {
            Some(tab) => ((PlaceKind::Bag, h.id), Dest { tab: tab as u32, ..Dest::any(PlaceKind::Chest, account) }),
            None => ((PlaceKind::Chest, account), Dest::bag(h.id)),
        };
        if (it.place.kind, it.place.owner) != from {
            return Err(fail(code::NOT_YOURS, if stow.is_some() { "that is not in her bag" } else { "that is not in your strongbox" }));
        }
        gw.store.move_item(self.meta(account, now), item, to).map_err(serr)?;
        self.chest_view(gw, account, now)
    }

    /// A stack from her bag into the strongbox or back.
    #[allow(clippy::too_many_arguments)]
    pub(super) fn chest_stack(&self, gw: &Gateway, account: i64, h: &Hero, here: (u8, u32), kind: u32, count: u64, stow: bool, now: i64) -> R {
        self.chest_reach(account, here, now, stow)?;
        if count == 0 {
            return Err(bad("how many?"));
        }
        let (bag, chest) = (Owner::bag(h.id), Owner { kind: PlaceKind::Chest, id: account });
        let (from, to) = if stow { (bag, chest) } else { (chest, bag) };
        gw.store.stack_transfer(self.meta(account, now), from, to, StackKind(kind), count).map_err(serr)?;
        self.chest_view(gw, account, now)
    }

    /// A piece bought from the carpenter for coin alone (`catalogue::SHOP`), minted into her bag.
    pub(super) fn buy_piece(&self, gw: &Gateway, h: &Hero, kind: u16, now: i64) -> R {
        let coin = catalogue::shop_price(kind).ok_or_else(|| bad("the carpenter does not sell that for coin"))?;
        let bag = gw.store.items_at(PlaceKind::Bag, h.id).map_err(serr)?;
        if bag.len() as u32 >= limits::BAG_SLOTS {
            return Err(serr(Error::Full("her bag is full".into())));
        }
        self.pay(gw, h.id, coin, "furniture", now)?;
        match gw.store.mint(self.meta(0, now), Dest::bag(h.id), catalogue::shop_spec(kind), "merchant") {
            Ok((id, _)) => {
                let it = gw.store.item(id).map_err(serr)?.ok_or_else(|| fail(code::INTERNAL, "lost"))?;
                ok(HResp::Crafted(crate::economy::wire::EItem::of(&it).info))
            }
            Err(e) => {
                self.refund(gw, h.id, StackKind::COIN, coin, now);
                Err(serr(e))
            }
        }
    }

    /// The beds of the house she stands in (cells' points), for a sleep.
    pub(super) fn beds(&self, gw: &Gateway, here: (u8, u32)) -> Vec<(u16, u16)> {
        if here.0 != HOUSE {
            return Vec::new();
        }
        let owner = self.st.lock().unwrap().reg.plot(here.1).map(|p| p.owner);
        owner.and_then(|o| gw.store.items_at(PlaceKind::House, o).ok()).map_or_else(Vec::new, |items| items.iter().filter(|i| catalogue::is_bed(i.spec.base)).map(|i| cell_px(i.place.slot)).collect())
    }
}
