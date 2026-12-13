# Horde & Hearth: life skills

Seven life skills, RuneScape style: levels 1 to 99 on one XP curve (`gather_level`, `gather_xp_to_reach`), every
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
At THE JETTY she casts into the village river: a cast is ripe after 4 s and the next request lands what bit and casts
again (the gateway keeps the time). The river holds MUD LOACH (FISHING 1) and RIVER PERCH (5); each field's ponds
hold two fish of their own, asking more FISHING field by field (DITCH CARP 1 ... PALE RAY 85). A water's second
fish bites 35 casts in 100 from its level on. In a field a fishing spot is a node like a vein (hold interact at the
water's edge); it never wakes a pack.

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
The town's SKILLS button (on the plaza) opens all seven: level, the bar to the next, what each is for and where it is
trained. Each station's panel has its skill's strip at the top, the rows of what it makes (dimmed, with the level
asked, while she is short of it), what one takes and what she has, and the last work's line; a level gained is
sounded and said. Sounds: cast, catch, sizzle, smelt, bind, cairn, skill up (`tools/sfx/sfx.py`). The merchants
buy raw fish, ore, bars and essence by the piece; the belt takes cooked fish and runes. Test servers have two
cheats: LIFE KIT (fish, ore, essence and embers) and LIFE LEVELS.
