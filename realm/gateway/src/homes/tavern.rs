//! The tavern (docs/realm/homes.md, "The tavern"): a warm room with a fire, a barkeep's fare and the talk of the
//! town. A meal is coin for RESTED (a sink: the coin is debited and destroyed, like rent); the talk is what the
//! gateway knows today (the yard's best, how full the streets are) and the day's tales from a fixed list, the same
//! for everyone on the same day.

use super::*;

/// The barkeep's fare: (name, coin, minutes of RESTED). A meal never takes away rest she already has, and it stops at
/// the fire's cap (an hour): a bed is still the long rest.
pub const DISHES: [(&str, u64, u32); 3] = [("BREAD AND DRIPPING", 60, 15), ("MUTTON STEW", 200, 30), ("THE HEARTH ROAST", 600, 60)];
/// Tales told by the fire: two a day, the same two for everyone that day.
pub const TALES_A_DAY: usize = 2;
pub const TALES: [&str; 16] = [
    "A drover swears the Fool's Road moved in the night: the milestones count the wrong way now.",
    "They hanged a thief in the Hanged Wood and the rope came back empty. The tree keeps what it takes.",
    "A fisher saw the Mother of Leeches rise in the Moon Marsh. She had a lantern in her mouth.",
    "Up in the Hermit's Peaks a goat stood on two legs and preached. The shepherds have stopped going.",
    "In the Tower the candles light themselves at dusk. Someone is still writing in the library.",
    "Past the World's Edge the King that was unmade keeps a court of empty chairs.",
    "The Pale Rider was seen on the far bank, watering his horse. The river ran cold for a week.",
    "Old Brannoc says the great hall's fire has not gone out in two hundred years. Keep it so.",
    "A pedlar paid in coins nobody can read. The smith melted one down; it would not cool.",
    "The bell in the gatehouse rang by itself at midnight. Three heroes went out; two came back.",
    "Somebody is buying every scrap of bog iron in the market. Nobody knows who, or why.",
    "The jeweller found a gem that hums. She keeps it wrapped in wool, under the counter.",
    "A girl from the streets planted a rose by her door and it bloomed black. She is very proud.",
    "They say a hero who falls and is not fetched walks the fields at night, looking for her bag.",
    "The heron on the jetty is older than the village. The ferryman feeds it fish and does not say why.",
    "The guilds are arguing again about whose banner hangs nearest the fire in the hall.",
];

impl Homes {
    pub(super) fn tavern(&self, here: (u8, u32), now: i64) -> R {
        if here.0 != TAVERN {
            return Err(bad("that is the tavern's talk"));
        }
        let st = self.st.lock().unwrap();
        let mut rumours = Vec::new();
        if let Some((name, _, dps)) = st.board.top().first() {
            rumours.push(format!("{name} hit the yard's dummy for {dps} a second, and nobody has bettered it."));
        }
        let open = st.reg.streets_open(now);
        let taken: u32 = (1..=open).map(|k| st.reg.taken_on(k, now)).sum();
        rumours.push(match taken {
            0 => "Not a house on the streets is lived in yet. A cheap week's rent for anyone who asks.".to_string(),
            1 => "One house on the streets has a fire in it. The rest stand empty and waiting.".to_string(),
            n => format!("{n} houses are lived in on the streets now, and street {open} is the newest."),
        });
        drop(st);
        let day = (now.max(0) / plots::MS_DAY) as usize;
        for k in 0..TALES_A_DAY {
            rumours.push(TALES[(day * 7 + k * 5) % TALES.len()].to_string());
        }
        ok(HResp::Tavern { dishes: DISHES.iter().enumerate().map(|(i, (_, c, m))| (i as u8, *c, *m)).collect(), rumours })
    }

    pub(super) fn eat(&self, gw: &Gateway, h: &Hero, here: (u8, u32), dish: u8, now: i64) -> R {
        if here.0 != TAVERN {
            return Err(bad("meals are served in the tavern"));
        }
        let (_, coin, mins) = *DISHES.get(dish as usize).ok_or_else(|| bad("no such dish"))?;
        self.pay(gw, h.id, coin, "tavern", now)?;
        let mut st = self.st.lock().unwrap();
        let r = st.rest.entry(h.id).or_default();
        r.feed(now, mins as i64 * 60_000);
        let v = r.view(now);
        ok(HResp::Rest { sitting: v.sitting, secs: v.secs, rested_ms: v.rested_ms, pct: v.pct, bed: v.bed })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_tales_turn_each_day_and_two_days_running_share_none() {
        let day = |d: usize| (0..TALES_A_DAY).map(|k| (d * 7 + k * 5) % TALES.len()).collect::<Vec<_>>();
        for d in 0..64 {
            let (a, b) = (day(d), day(d + 1));
            assert!(a.iter().all(|t| !b.contains(t)), "day {d}: {a:?} then {b:?}");
            assert_ne!(a[0], a[1]);
        }
        assert!(TALES.iter().all(|t| t.len() <= 120 && !t.contains("demo")));
        assert!(DISHES.windows(2).all(|w| w[0].1 < w[1].1 && w[0].2 < w[1].2), "a dearer dish rests longer");
    }
}
