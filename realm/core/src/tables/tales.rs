//! Story encounters in the fields (rules 6, things to find; `tale.rs`): rare, short, hand-written events that find a
//! hero. Each tale is a row: its name, three lines she reads when she reaches it, the two things she may do (press
//! interact for the first, walk away for the second) and what comes of each. Most of the time a choice ends the plain
//! way (its first outcome); one time in `TALE_TWIST_ONE_IN` it ends the other way (its twist). A tale that leads on
//! moves to a second place, and what is found there is the row's `found`.

use super::secs;

/// How often a field asks, for each hero, whether a tale finds her; and the odds each time (one in this many). With
/// 10 seconds and 1 in 60, a hero out in the field meets about one tale every ten minutes.
pub const TALE_EVERY: u32 = secs(10);
pub const TALE_ONE_IN: u64 = 60;
/// A field holds at most this many tales at once (each is one hero's).
pub const TALES: usize = 4;
/// The tale stands this far from her when it finds her (px): near enough to see, a short walk.
pub const TALE_SPOT_MIN_PX: i32 = 260;
pub const TALE_SPOT_MAX_PX: i32 = 480;
pub const TALE_TRIES: u32 = 48;
/// Kept this far from a chest, a gathering node or a camp, so its interact is never theirs (px).
pub const TALE_APART_PX: i32 = 220;
/// Unmet, a tale waits this long for her, then fades.
pub const TALE_WAIT: u32 = secs(90);
/// She has reached it within this (px).
pub const TALE_MEET_PX: i32 = 72;
/// Once met she reads for this long before interact counts (a held button is not a choice).
pub const TALE_READ: u32 = secs(2);
/// Met, she walks this far from it (px) and the second choice is made; or this long passes.
pub const TALE_LEAVE_PX: i32 = 300;
pub const TALE_CHOOSE: u32 = secs(45);
/// While she reads (met, before her choice) a story ward of this radius (px) stands round the tale: safe ground,
/// with its neutral ring past it (ward.rs).
pub const TALE_WARD_PX: i32 = 128;
/// A tale that leads on: the second place is this far from the first (px), and waits this long.
pub const TALE_LEAD_MIN_PX: i32 = 420;
pub const TALE_LEAD_MAX_PX: i32 = 700;
pub const TALE_LEAD_WAIT: u32 = secs(120);
/// A trial: the pack is loosed and she must still be up this long later, within `TALE_TRIAL_PX`, to be paid.
pub const TALE_TRIAL: u32 = secs(25);
pub const TALE_TRIAL_PX: i32 = 700;
/// An ambush or a trial's pack: how many, how far round her (px), how many levels over the ground's.
pub const TALE_PACK: usize = 7;
pub const TALE_PACK_MIN_PX: i32 = 160;
pub const TALE_PACK_MAX_PX: i32 = 300;
pub const TALE_PACK_LEVEL_UP: u8 = 1;
/// One in this many choices ends the other way.
pub const TALE_TWIST_ONE_IN: u64 = 3;
/// A tale's coin (at power level 1; it grows with the ground's level like every chest's), and its curse: the part of
/// her unbanked coin lost, in percent.
pub const COIN_TALE: u32 = 350;
pub const TALE_CURSE_PCT: u32 = 25;

/// A tale's states.
pub const TALE_NONE: u8 = 0;
pub const TALE_WAITS: u8 = 1;
pub const TALE_MET: u8 = 2;
pub const TALE_LEADS: u8 = 3;
pub const TALE_TRIES_HER: u8 = 4;

/// `Event::Tale` states: it found her (posted), she reached it, she chose the first or the second thing, what she
/// was led to was found, a trial ended (`outcome` `OUT_CHEST` she stood, `OUT_NOTHING` she fell), it faded unmet.
pub const TALE_FOUND: u8 = 1;
pub const TALE_SPOKE: u8 = 2;
pub const TALE_TOOK: u8 = 3;
pub const TALE_LEFT: u8 = 4;
pub const TALE_REACHED: u8 = 5;
pub const TALE_STOOD: u8 = 6;
pub const TALE_FADED: u8 = 7;

/// What comes of a choice.
pub const OUT_NOTHING: u8 = 0;
/// A chest (a REWARD of `R_TALE`, rolled by the gateway as its field's tide cache) and the tale's coin.
pub const OUT_CHEST: u8 = 1;
/// The tale's coin, no chest.
pub const OUT_COIN: u8 = 2;
/// A pack is loosed round her.
pub const OUT_AMBUSH: u8 = 3;
/// Her health made whole.
pub const OUT_HEAL: u8 = 4;
/// `TALE_CURSE_PCT` of her unbanked coin is gone.
pub const OUT_CURSE: u8 = 5;
/// The tale moves on: a second place, and the row's `found` there.
pub const OUT_LEAD: u8 = 6;
/// A pack is loosed; still up `TALE_TRIAL` later, she is paid a chest.
pub const OUT_TRIAL: u8 = 7;
/// Half her health is taken, and she is paid a chest.
pub const OUT_BLOOD: u8 = 8;
pub const OUTCOMES: u8 = 9;

/// One end of a choice: what comes of it and the line she reads.
#[derive(Clone, Copy, Debug)]
pub struct TaleEnd {
    pub out: u8,
    pub line: &'static str,
}

const fn end(out: u8, line: &'static str) -> TaleEnd {
    TaleEnd { out, line }
}

/// A tale: its name, what she reads, the two choices (interact, walk away) and their ends (plain, twist), and what is
/// found where a tale leads.
#[derive(Clone, Copy, Debug)]
pub struct TaleRow {
    pub name: &'static str,
    pub lines: [&'static str; 3],
    pub take: &'static str,
    pub leave: &'static str,
    pub took: [TaleEnd; 2],
    pub left: [TaleEnd; 2],
    pub found: [TaleEnd; 2],
}

const NONE: [TaleEnd; 2] = [end(OUT_NOTHING, ""), end(OUT_NOTHING, "")];

/// The tales. Walking away never looses a pack on her (a hero who only wanders by is never punished by one): the
/// second choice ends in nothing, coin, rest or a curse.
pub const TALE_ROWS: [TaleRow; 9] = [
    TaleRow {
        name: "THE DYING PILGRIM",
        lines: ["A pilgrim lies in the mud, his lips gone blue.", "He grips your sleeve. \"Nightshade. The herb. I beg you.\"", "His eyes keep going to the dark behind you."],
        take: "GIVE HIM YOUR HERBS",
        leave: "LEAVE HIM",
        took: [end(OUT_CHEST, "He chews, shudders and lives. He presses a purse and a bundle into your hands."), end(OUT_AMBUSH, "He chews, and laughs, and is no pilgrim. His friends were waiting.")],
        left: [end(OUT_NOTHING, "Behind you, the begging stops."), end(OUT_CURSE, "His last breath is a curse on your name. Your purse feels lighter.")],
        found: NONE,
    },
    TaleRow {
        name: "THE CURSED KNIGHT",
        lines: ["A knight in black plate bars the way. His visor is rusted shut.", "\"Strike me down,\" he says, \"or kneel and pass.\"", "Things move in the grass around his feet."],
        take: "ACCEPT HIS CHALLENGE",
        leave: "KNEEL AND PASS",
        took: [end(OUT_TRIAL, "He raises his sword, and his dead rise with him. Stand until they are done."), end(OUT_TRIAL, "He laughs. \"Not me. Them.\" Stand, if you can.")],
        left: [end(OUT_NOTHING, "He lets you pass. You feel smaller."), end(OUT_COIN, "\"Manners,\" he says, and flicks you a coin from another age.")],
        found: NONE,
    },
    TaleRow {
        name: "THE LOST CHILD'S LANTERN",
        lines: ["A child's lantern burns on the ground. There is no child.", "Its flame leans one way, against the wind.", "Somewhere, very far off, someone is crying."],
        take: "FOLLOW THE FLAME",
        leave: "BLOW IT OUT",
        took: [end(OUT_LEAD, "The flame leans harder. Follow it."), end(OUT_LEAD, "The lantern lifts from the ground by itself and drifts ahead.")],
        left: [end(OUT_NOTHING, "Dark. The crying stops."), end(OUT_CURSE, "Dark. Small cold fingers close round your purse, and are gone.")],
        found: [end(OUT_CHEST, "Under a cairn of small stones: a cache, and one small shoe."), end(OUT_AMBUSH, "The flame goes out. Something was waiting where it led.")],
    },
    TaleRow {
        name: "THE MERCHANT'S CART",
        lines: ["A cart lies on its side. The merchant hides under it.", "\"They took my guards,\" he whispers. \"They will be back for me.\"", "You can hear them coming."],
        take: "DEFEND HIM",
        leave: "TAKE WHAT FELL",
        took: [end(OUT_TRIAL, "Here they come. Hold them off."), end(OUT_TRIAL, "More than he said. Hold them off anyway.")],
        left: [end(OUT_COIN, "You fill your pockets from the road. He watches, and says nothing."), end(OUT_CURSE, "His goods are cursed. So, now, is your coin.")],
        found: NONE,
    },
    TaleRow {
        name: "THE WELL OF WHISPERS",
        lines: ["An old well, its rope still wet.", "Voices below promise you something if you lean in and listen.", "They know your name."],
        take: "LEAN IN",
        leave: "WALK ON",
        took: [end(OUT_CHEST, "A cold hand pushes something heavy into yours, and lets go."), end(OUT_CURSE, "The voices laugh. Your purse is lighter, and the well is dry.")],
        left: [end(OUT_NOTHING, "The voices call after you, then forget you."), end(OUT_HEAL, "A breath of clean air follows you from the well. Your wounds close.")],
        found: NONE,
    },
    TaleRow {
        name: "THE HANGED MAN",
        lines: ["A man hangs from a dead oak. He is still breathing.", "The rope is new. The knot is a good one.", "Crows sit along the branch, waiting."],
        take: "CUT HIM DOWN",
        leave: "LEAVE HIM HANGING",
        took: [end(OUT_LEAD, "He coughs out where his coin is buried, then runs the other way."), end(OUT_AMBUSH, "He was bait. The rope was a bell.")],
        left: [end(OUT_NOTHING, "The crows thank you."), end(OUT_COIN, "His purse falls from his belt as you pass. He has no more use for it.")],
        found: [end(OUT_CHEST, "Under a flat stone, his coin, and a name scratched in it."), end(OUT_CHEST, "His coin, as he said. He was an honest thief.")],
    },
    TaleRow {
        name: "THE GRAVEDIGGER",
        lines: ["An old woman digs a grave too small for a man.", "\"Help me finish,\" she says. \"It is for you.\"", "Her spade rings on something under the earth."],
        take: "TAKE THE SPADE",
        leave: "REFUSE HER",
        took: [end(OUT_CHEST, "You dig. In the earth, someone else's treasure."), end(OUT_AMBUSH, "The earth moves before the spade strikes it.")],
        left: [end(OUT_HEAL, "She shrugs. \"Another day.\" You feel strangely rested."), end(OUT_NOTHING, "She goes on digging. She does not look up again.")],
        found: NONE,
    },
    TaleRow {
        name: "THE SHRINE OF ASH",
        lines: ["A shrine of ash and bone, still warm.", "A bowl waits for an offering. There is a knife beside it.", "The ash stirs as you come near."],
        take: "BLEED INTO THE BOWL",
        leave: "KICK IT OVER",
        took: [end(OUT_BLOOD, "It drinks deep. The bones give up what they kept."), end(OUT_BLOOD, "It drinks too deep, and pays you for it.")],
        left: [end(OUT_COIN, "Coins roll out of the ash."), end(OUT_CURSE, "The ash settles on you. Your coin turns to ash with it.")],
        found: NONE,
    },
    TaleRow {
        name: "THE DESERTER",
        lines: ["A soldier in a torn tabard crouches in the brush.", "\"Don't tell them,\" he begs. \"I know where the pay chest is.\"", "His company's banner lies trampled behind him."],
        take: "HEAR HIM OUT",
        leave: "WALK AWAY",
        took: [end(OUT_LEAD, "He points the way and is gone before you look back."), end(OUT_LEAD, "\"There,\" he says. \"Go. They'll be looking for it too.\"")],
        left: [end(OUT_NOTHING, "He watches you go, and breathes again."), end(OUT_HEAL, "He throws you his water skin. \"For keeping quiet.\"")],
        found: [end(OUT_CHEST, "The company's pay chest, its lock already broken."), end(OUT_TRIAL, "The pay chest, and the company come back for it. Hold them off.")],
    },
];
