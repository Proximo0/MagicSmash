# Horde & Hearth: Hearthcraft

HEARTHCRAFT is the game's name for its seven life skills (Curtis, 15 Dec 2026: "i dont like the name 'life
skills'"; code keeps `life` in its names). Seven crafts, RuneScape style: levels 1 to 99 on one XP curve (`gather_level`, `gather_xp_to_reach`), every
number in `realm/core/src/tables/life.rs`. The gateway judges and rolls every request (`realm/gateway/src/life/`);
the client only shows what it will say (`realm/client/life/`).

| Skill | Trained at | Makes |
|---|---|---|
| MINING | ember veins in every field | embers; a field's ore from its veins (DULL COPPER in the first field ... ASHSTEEL in the sixth) |
| HARVESTING | seams in every field | the field's material |
| HERBLORE | nightshade in every field | HEALING DRAUGHTS |
| FISHING | THE JETTY in the village (the river), the two shores of every glade's pond | raw fish, two kinds a water |
| RUNECRAFT | bone cairns in the fields (essence of the dead), THE BINDING STONE in the village | bound runes |
| COOKING | THE HEARTH in the village | cooked fish (heal from the belt) |
| SMITHING | THE FORGE in the village: the furnace and its anvil | bars; gear of the bars' metal |

## Fishing
Fishing asks for attention (Curtis, 15 Dec 2026: "you wont catch anything unless you pay attention to the bites"):
a cast waits for a bite, the bite must be struck in time, and the fish must be reeled in.

- **The cast and the bite.** The bite comes 2.5 to 9 s after the cast (`BITE_MIN_MS`, `BITE_SPAN_MS`; from the
  server's own rolls in town, the spot's own stream in a field, never the field's generator), with a cue: the
  float plunges, the water splashes and rings race out, and the bite sounds (`fish_bite`); the line flashes
  A BITE! A strike (interact, the STRIKE button, SPACE) must come within 1 s of it (`HOOK_MS`; the gateway allows
  0.45 s more for the wire, a field 29 ticks in all). A strike before the bite scares the fish off; a bite let go
  is lost (`line_slack`). Either is a miss.
- **The reel** (`realm/core/src/reel.rs`, whole numbers): a marker on a track rises while she holds the button
  (interact in a field; SPACE or the mouse at the jetty) and sinks when she lets go; a zone wanders up and down the
  track. In the zone the catch bar fills (8 a step), out of it it drains (6 a step); full lands the fish (about 4 to 10 s), empty or 20 s
  loses it. The zone is wider the higher her FISHING over the fish's gate (80 at the gate, 2 more a level, at
  most 170 of 1,000) and moves faster for a fish of a higher gate. A button held down or left alone never lands a
  fish; one fish's presses do not land another's.
- **Who judges.** In town the gateway: the cast answers the bite's moment; the strike is checked against it and
  answers the fish and the reel's seed; the client plays the reel through the bridge (`RealmLink.reel_new`,
  `reel_step`) and sends the button of each step; the gateway replays it (`reel_replay`) and pays only a fish
  landed on exactly the steps sent, no sooner than they take. In a field the core runs it all in the tick.
- **Paid only on a catch.** XP and the fish only for a fish landed. At the jetty she casts again by herself after
  a catch; after 2 missed bites in a row (`MISSES_STOP`) the line goes slack and she waits for you.
- **The waters.** THE JETTY's river holds MUD LOACH (FISHING 1) and RIVER PERCH (5); each field's ponds hold two
  fish of their own, asking more FISHING field by field (DITCH CARP 1 ... PALE RAY 85). A water's second fish bites
  35 casts in 100 from its level on. A field's spot never wakes a pack.
- **Wire** (`life::wire`): `Cast` -> `Line {bite_ms, hook_ms, misses}`; `Hook` -> `Hooked {fish, seed, level,
  gate}` or `Missed {why: 1 too soon, 2 too late, 3 lost}`; `Reel {steps, bits (50 bytes)}` -> `Caught {fish,
  count, xp, total}` or `Missed`. Field events: `GATHER` states 5 (a bite) and 6 (missed); the node's line
  (`FISH_*` phase, the ticks to the bite or since it, the reel) is field state (`STATE_VERSION` 20).

## Gathering in a field
A vein, a seam, nightshade and a cairn are worked by holding interact by them, as before, but the work begins only
on a new press: a key held down (a weight on it while she is away) works one node and then nothing, however long
the nodes take to grow back.

## The idle timeout
A connection with no sign of a player for 30 minutes is logged out (`gateway/src/life/idle.rs`; rules section 7,
Idle): her client sends HERE (`LReq::Here`) on a key, a button or the mouse moving, at most every 15 s, and every
station's request counts; at 25 minutes the gateway pushes a warning (`P_LIFE`, `Idle {secs_left}`) that the client
shows over everything with a countdown (`ui/idle_watch.gd`), cleared by any input. In a field she is sent home
banked before the connection closes; the title then says why. `realm-gateway --idle-minutes=N` (0 never; tests and
tools run without it).

## Cooking
Raw fish over THE HEARTH's fire. A fish asks its COOKING level; at that level 55 in 100 come off cooked, and 3 half
percents more each level past it, to 100; the rest burn. A cooked fish is a belt good (keys 4 5 6): it gives back a
share of her health (10% for a loach, 52% for a PALE RAY), four carried a slot, 6 s between two.

## Smelting and smithing
At the furnace two ore and some embers make a bar (the metal's SMITHING level: 1, 10, 20 ... 50). At the anvil bars
and coin make a piece of gear of her class for a slot (weapon, head, body, hands, feet, charm), of her level inside
the metal's ten levels; a slot asks a few SMITHING levels over the metal's. The piece is UNCOMMON, RARE more often
as SMITHING passes the gate, and now and then EPIC. Its sockets are rolled as a drop's are (rules section 9: the
slot's and the level's most, each open by the rarity's chance, never under its floor), so the jeweller can set gems
in it. GATHER YIELD (a charm's gems) grows the ore, fish and essence a hero gathers as it grows embers.

## Runecraft
A bone cairn in a field gives essence of the dead to a hero holding interact (it wakes its dead one time in 3). At
THE BINDING STONE essence and embers bind a rune, a belt good: RUNE OF FLIGHT (1), RUNE OF STONE (20), RUNE OF
ECHOES (40, the two skills ready again), RUNE OF THE PALE HOUR (65, every skill ready again).

## In the client
The town's HEARTHCRAFT button (on the plaza) opens all seven: level, the bar to the next, what each is for and where it is
trained. Each station's panel has its skill's strip at the top, the rows of what it makes (dimmed, with the level
asked, while she is short of it), what one takes and what she has, and the last work's line; a level gained is
sounded and said. Sounds: cast, bite, slack line, catch, sizzle, smelt, bind, cairn, skill up (`tools/sfx/sfx.py`).
THE JETTY shows the line, the bite (a flashing A BITE! and a draining bar for the window) and the reel (the track,
the green zone, her marker, the catch bar); in a field the HUD's line says cast, wait, strike, reel, and the reel's
gauge stands beside it. The merchants
buy raw fish, ore, bars and essence by the piece; the belt takes cooked fish and runes. Test servers have two
cheats: LIFE KIT (fish, ore, essence and embers) and LIFE LEVELS.
