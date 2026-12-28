//! Events (rules section 12): the output of a tick, not state, in the contract's order. Within a kind
//! they keep the order they happened in (heroes by id, kills in the order they died).

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Event {
    /// Shrine `index` restored her health and blessed her (rules 6, quiet zones). Rank 0; ranks 1 and 2 were the
    /// deck's DRAW and PICK and are not used again.
    Shrine {
        hero: u16,
        index: u8,
    },
    /// `which`: 1 skill 1, 2 skill 2, 3 the ultimate.
    Skill {
        hero: u16,
        which: u8,
    },
    Potion {
        hero: u16,
        slot: u8,
        left: u8,
    },
    Down {
        hero: u16,
    },
    Raise {
        hero: u16,
        by: u16,
    },
    /// She fell: `coin` left her haul and `xp` her unbanked class XP, for her gravestone (the coin for the hero
    /// who downed her, when a `Plunder` of the same tick says so).
    Fallen {
        hero: u16,
        coin: u32,
        xp: u32,
    },
    /// `waystone` 0..6, or `NO_WAYSTONE` for the gate. `coin` and `xp` are the haul's, hers for good now.
    Bank {
        hero: u16,
        coin: u32,
        xp: u32,
        waystone: u8,
    },
    Leave {
        hero: u16,
    },
    /// The credited heroes are `Field::credited(first, count)`. `flags`: `ELITE`, `CHAMPION`.
    Kill {
        kind: u8,
        level: u8,
        flags: u8,
        x: i32,
        y: i32,
        first: u32,
        count: u16,
    },
    /// Class XP earned this tick (summed).
    Xp {
        hero: u16,
        amount: u32,
    },
    /// A tide of the field began, was WON or LOST (`TIDE_BEGIN`, `TIDE_WON`, `TIDE_LOST`); `index` counts its tides.
    Tide {
        state: u8,
        index: u32,
    },
    /// An altar of the six lit, was HELD, was RUINED, or went dark (`ALTAR_*`).
    Altar {
        index: u8,
        state: u8,
    },
    /// A boss (`which` is a `BOSSES` row) rose, entered a phase (`health` is its health then), was killed or left.
    Boss {
        which: u8,
        state: u8,
        health: u32,
    },
    /// A chest is paid (`R_*`): the heroes past the floor are `Field::rewarded(first, count)`, best first, each with
    /// her contribution (a lost vault: her coin). `source` is the field, `level` the field's top or the vault's
    /// level, `seals` a vault's seals.
    Reward {
        kind: u8,
        source: u8,
        level: u8,
        seals: u8,
        first: u32,
        count: u16,
    },
    /// A vault run started, a boss rose (`n` of them), was WON (`n` seals) or LOST (`n` minutes survived).
    Vault {
        state: u8,
        n: u8,
    },
    /// Section 14 (job R3), appended after the contract's list. The BLOOD MARK was taken, put down, or refused
    /// (`MARK_*` in `pvp.rs`), or a marked realm marked her.
    Mark {
        hero: u16,
        state: u8,
    },
    /// A hero's blow struck a hero: `raw` before her reductions, `amount` taken.
    Struck {
        hero: u16,
        by: u16,
        raw: u32,
        amount: u32,
    },
    /// A hero's blow downed her (a `Down` event of the same tick says so too).
    Slain {
        hero: u16,
        by: u16,
    },
    /// She FELL after a hero downed her: the coin her haul lost went to `by` (0 if `by` had left). The server moves
    /// the haul's lost items to `by` likewise.
    Plunder {
        hero: u16,
        by: u16,
        coin: u32,
    },
    /// A guild war began or ended with its tide; `winner` 0 or 1 (`guilds[winner]`) or `WAR_DRAW`; held altar ticks.
    War {
        war: u64,
        state: u8,
        winner: u8,
        held: [u32; 2],
    },
    /// A duel began, was won or was drawn.
    Duel {
        state: u8,
        winner: u16,
        loser: u16,
    },
    /// Rules 6, things to find: a cursed chest `index` was woken by `hero` (`CHEST_WOKE`), or its curse ended and
    /// it opened (`CHEST_OPENED`, a REWARD of the same tick pays it) or was lost (`CHEST_LOST`; `hero` is `u16::MAX`).
    Chest {
        index: u8,
        state: u8,
        hero: u16,
    },
    /// Rules 6, public events: the field's rite was posted, began (`goal` kills asked), was won (a REWARD of the
    /// same tick pays it), failed or faded (`RITE_*`).
    Rite {
        state: u8,
        kills: u32,
        goal: u32,
    },
    /// Rules 6, public events: the field's lantern was set down, lit (`hp` its health), a wave came (`wave` the waves
    /// so far; `LANTERN_MOTH` the last, with BROTHER MOTH), it was held (a REWARD of the same tick pays it), went out,
    /// went dark unwatched, or Brother Moth was slain and fled (`LANTERN_*`).
    Lantern {
        state: u8,
        hp: u32,
        wave: u8,
    },
    /// Rules 10, THE DESCENT: a floor begun, its warden risen, cleared (its hoard added), a blessing taken, a hero
    /// climbed out with the hoard (a REWARD of the same tick pays it), a hero stepped down a field's stair, the descent
    /// won or lost (`DESCENT_*`; `hero` u16::MAX when it is the party's).
    Descent {
        state: u8,
        floor: u8,
        n: u8,
        hero: u16,
    },
    /// Rules 6, things to find: camp `index` stood, woke (its guards loosed) or was broken (its captain slain; a
    /// REWARD of the same tick pays it) (`CAMP_STOOD`, `CAMP_WOKE`, `CAMP_BROKEN`).
    Camp {
        index: u8,
        state: u8,
    },
    /// Rules 6, gathering: node `index` was begun, dropped or gathered by `hero` (`GATHER_BEGUN`, `GATHER_DROPPED`,
    /// `GATHER_DONE`; a REWARD of the same tick pays it), woke a pack round it (`GATHER_WOKE`, `hero` the gatherer),
    /// or grew back (`GATHER_GROWN`, `hero` is `u16::MAX`).
    Gather {
        index: u8,
        state: u8,
        hero: u16,
    },
    /// Rules 7, the gravestone: `hero` took back what hers held (`GRAVE_TAKEN`: `coin` and `xp` are in her haul
    /// again), or its time ran out and it is gone (`GRAVE_LOST`).
    Grave {
        hero: u16,
        state: u8,
        coin: u32,
        xp: u32,
    },
    /// Rules 6, things to find: `hero`'s story encounter (row `kind`) found her or led her on (`TALE_FOUND`, at its
    /// place; `outcome` `OUT_LEAD` for a lead), she reached it (`TALE_SPOKE`), chose (`TALE_TOOK`, `TALE_LEFT`),
    /// found where it led (`TALE_REACHED`), stood its trial or fell (`TALE_STOOD`), or it faded (`TALE_FADED`);
    /// `outcome` is what came of it (`OUT_*`; a chest is a REWARD of the same tick).
    Tale {
        hero: u16,
        kind: u8,
        state: u8,
        outcome: u8,
        x: i32,
        y: i32,
    },
    /// Rules 6, omens: the Blood Moon rose over the field (`on`, `left` ticks until it sets) or set.
    Moon {
        on: bool,
        left: u32,
    },
    /// Rules 6, omens: curse shrine `index`'s curse was taken by `hero` (`CURSE_TAKEN`), ran out (`CURSE_ENDED`) or
    /// was lifted (`CURSE_LIFTED`: she fell or left).
    Curse {
        index: u8,
        state: u8,
        hero: u16,
    },
    /// Rules 2, stat points: `hero` spent `n` points on attribute `stat` (`Field::spend_points`, before this tick).
    Points {
        hero: u16,
        stat: u8,
        n: u16,
    },
}

impl Event {
    /// Position in the contract's list.
    pub fn rank(&self) -> u8 {
        match self {
            Event::Shrine { .. } => 0,
            Event::Skill { .. } => 3,
            Event::Potion { .. } => 4,
            Event::Down { .. } => 5,
            Event::Raise { .. } => 6,
            Event::Fallen { .. } => 7,
            Event::Bank { .. } => 8,
            Event::Leave { .. } => 9,
            Event::Kill { .. } => 10,
            Event::Xp { .. } => 11,
            Event::Tide { .. } => 12,
            Event::Altar { .. } => 13,
            Event::Boss { .. } => 14,
            Event::Reward { .. } => 15,
            Event::Vault { .. } => 16,
            Event::Mark { .. } => 17,
            Event::Struck { .. } => 18,
            Event::Slain { .. } => 19,
            Event::Plunder { .. } => 20,
            Event::War { .. } => 21,
            Event::Duel { .. } => 22,
            Event::Chest { .. } => 23,
            Event::Rite { .. } => 24,
            Event::Camp { .. } => 25,
            Event::Gather { .. } => 26,
            Event::Grave { .. } => 27,
            Event::Tale { .. } => 28,
            Event::Moon { .. } => 29,
            Event::Curse { .. } => 30,
            Event::Points { .. } => 31,
            Event::Lantern { .. } => 32,
            Event::Descent { .. } => 33,
        }
    }
}
