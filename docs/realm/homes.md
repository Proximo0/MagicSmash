# Horde & Hearth: homes and the shared places (job H1)

Code: `realm/gateway/src/homes/` (`place.rs` places and numbers, `plots.rs` who holds what, `catalogue.rs` the carpenter, `chest.rs` the strongbox and coin pieces,
`yard.rs`, `rest.rs`, `wire.rs`, `mod.rs` the calls), `realm/client/homes/` (the screens), small hooks named at the end.
Proof: `realm/gateway/tests/homes.rs` (24 houses, 200 bots, store verify) and the shell test's walk into a house.

## What a hero can do

She walks between **places**; each is a town room (`Towns::enter_at`, rooms are tagged with the place). The plaza is
where she arrives (the room every hero already had). From the plaza: the tavern, the market square, the training yard,
her guild's hall, and the street of houses. A house is entered from its street.

| place | kind | rooms | cap | what is there |
|---|---|---|---|---|
| plaza (shown as THE VILLAGE) | 0 | opens another when full | 100 | the stations (bank, smith ...), 2 fires (the great hall's hearth, the campfire across the river), the doors to the other places |
| tavern | 1 | opens another | 60 | a hearth (a campfire), talk |
| market square | 2 | opens another | 100 | the stalls: every hero with something listed, how many, the cheapest (E1's market) |
| guild hall | 3 | one per guild | 100 | members only; the guild board (T1's guild panel); a campfire |
| training yard | 4 | opens another | 40 | the dummy; a campfire |
| street n | 5 | one per street | 100 | 24 doors, the street board |
| house (plot) | 6 | one per house | 16 | the owner's furniture |

Why those caps: the plaza and the guild hall are the town's existing 100 and the guild's 100 accounts; 60 for a pub is
a crowd; 40 in the yard keeps the dummy readable; 16 in a house (owner included) is a party plus guests.

## Streets and plots

- A street holds **24 plots** (`PLOTS_PER_STREET`). Plot ids count from 0: street 1 is 0..23. Street n+1 **opens when street n
  has 18 plots taken** (`STREET_OPENS_AT`, three in four) so a new account finds a free door on a living street.
- One house to an account (the gateway's registry is by account, like the store's HOUSE place).
- **Price** in coin, by the plot's place on the street (`tier_pct`): doors 1 to 6 (the plaza end) 200%, 7 to 18 100%, 19 to 24
  (the back lane) 70%. **Buy 60,000** at 100% (`BUY_BASE`): a third of what a hero has hauled by day 60 (economy.md: 180k), once;
  it is the house sink economy.md's open question asked for. **Rent 400 a week** at 100% (`RENT_WEEK`), one to four weeks
  ahead (`RENT_WEEKS_MAX`): 150 weeks of rent equal a purchase, so renting is how a new hero starts and buying is for the
  one who stays. Rent opens only the downstairs room; a bought house has both.
- The coin is `StackDebit` from the hero's bag by the server (reasons "house plot", "house rent"): a ledger row, coin
  destroyed. If the registry then refuses (a race), the coin is credited back ("refund", not minted).
- Rent ends: the holder has **14 days of grace** (`GRACE_MS`) to renew; the door is shut to visitors meanwhile. After that the plot
  is free to anyone; **her things stay in the store's HOUSE place** and she can pick them up from anywhere in town (the pick-up
  never needs a plot); she gets them back on the grid when she holds a house again. Giving up a house refunds nothing.
- Upgrading a rented house to bought: buy the same plot, full price (the rent already paid is not credited).
- The registry (plots, rules, names, guestbooks) is the gateway's own small file `<db>.homes` (tab-separated lines, replayed at
  start; in memory when no file; a last line cut mid-append, by a crash or a backup copy, is dropped from the file at
  start so the next write begins a whole line). It is backed up with the store (`realm_ops::sides::HOMES`). The **items
  and coin are the store's**; the registry owns no value.

## Furniture, trophies and the grid

- A house is **two 10 x 10 rooms** (downstairs cells 0..99, upstairs 100..199): `cell = room * 100 + y * 10 + x`. The cell is the
  item's **slot in the store's HOUSE place** (200 slots: the store's own limit). One thing to a cell; a piece fills one cell.
  Drawn in the 4096 px room with 48 px cells, the grid centred (origin 1808), so a room is one screen; the room's own floor
  and back wall are baked (`tools/town/rooms.py`, `house`), its floor exactly the grid (a gateway test holds it).
- Furniture and plaques are **items**: a CHARM-slot item, level 1, one line of zero points (wearing it changes nothing), base
  9000 + kind (26 pieces) or 9100 + boss (8 plaques). **Placing is `MoveItem` bag to house, picking up is `MoveItem` house to
  bag**, by the account as actor so the store judges ownership; nothing is minted or destroyed. The house takes only these
  (the gateway checks `is_house_thing`).
- **The carpenter** (`Craft`) makes them from the field materials and trophies that drops already give: each field's own
  material (1 to 6) makes four pieces for 4, 6, 8, 10 pieces of it and `60 x field x piece` coin; a boss trophy (material 10 to 17)
  and 500 coin make that boss's plaque. Materials and coin are debited, the item minted into the bag (reason "merchant"); if the
  mint fails both are credited back. A full bag refuses first.
- Pieces: 0 CHAIR, 1 STRAW BED, 2 LINEN RUG, 3 PLAGUE CURTAIN | 4 TABLE, 5 BOOKSHELF, 6 CHEST, 7 GALLOWS CLOCK | 8 HEARTH, 9 CANDELABRA,
  10 BRAZIER, 11 IRON BED | 12 SIGIL RUG, 13 ALTAR, 14 SCRYING BOWL, 15 RUNE LAMP | 16 WINDOW, 17 MIRROR, 18 LANTERN, 19 SAINT'S SCREEN |
  20 URN, 21 SKULL SHELF, 22 BLACK MIRROR, 23 ASH THRONE | 24 WORKBENCH (10 linen), 25 TROPHY WALL (10 of field 3's).
  A HEARTH placed in a house is a campfire in its cell.
- **Turns**: a placed piece may face four ways (`Turn{item, turn 0..3}`, `homes/furnish.rs`), kept by the gateway beside the
  plot (a `turn` line in the plots file, replayed on restart) and sent in `House.turns`; a piece picked up forgets its turn.
  The client draws turns 1 and 3 from the piece's side picture (`ui_home_<name>_side.png`), 2 and 3 mirrored.
- **Building** (the town screen's BUILD button, her own house only, `homes/home_build.gd`): a tray of the furniture in her bag;
  pick one, a ghost follows the mouse on the grid, a click sets it down (`Place`), R or TURN turns it, a click on a placed
  piece takes it in hand to move (`Move`), turn or PICK UP (`Pickup`); DONE or Esc leaves. The house screen's FURNISH page
  still places by cell and has TURN.
- **WORKBENCH**: standing within 72 px of her own placed workbench (`BENCH_REACH_PX`) the carpenter's recipes cost their
  materials and **no coin**. **TROPHY WALL**: the house's boss plaques hang on it (drawn on the wall's picture); the house
  screen's TROPHIES page lists them, for visitors too.

## The strongbox (schema 13) and its chests

Every account has a **strongbox**: the store's tenth place, `CHEST` (10), owned by the account, **48 slots** (`CHEST_SLOTS`),
any item and any stack. A fall buries her bag; what is in the strongbox stays, as with the bank (`store/tests/graves.rs`).
She **stows** (`Stow`, `StowStack`) and **takes** (`Take`, `TakeStack`) standing in her own house with its rent paid; when she holds no
house any more she may still read and take from it anywhere in town (nothing is locked away for good), but not stow.
Every move is the store's `MoveItem` or `StackTransfer` by the account as actor; nothing is minted or destroyed
(`gateway/src/homes/chest.rs`). The house screen's STRONGBOX page: a click on a thing in her bag stows it, a click on a
thing in the box takes it back; stacks other than coin move all at once (coin lives in the bag and the bank).

**Chests**: the strongbox has **five pages** (store tabs 0..4 of `CHEST`, `CHEST_TABS`; no schema change, the store took tab 0
only before). Page 0 is always open; each CHEST placed in her house opens one more (`furnish::chest_tabs`); `StowTo{item, tab}`
puts a thing on a page, `Chest` answers with `tabs`. A chest whose page (or a later one) holds something is refused on
`Pickup` until the page is empty, so nothing is ever out of reach; with no house at all every page may be read and taken from.

## Beds

A STRAW BED or IRON BED placed in a house (`catalogue::BEDS`) is a place to **sleep**: within 72 px of one (`BED_REACH_PX`, a cell and a half) the
town screen's SIT button reads SLEEP, and `Sit` there is a sleep (`Rest` reply `bed`). Each minute asleep is **an hour** of RESTED
(`BED_REST_MS`), up to **two hours** (`BED_CAP_MS`), against a fire's half hour a minute up to an hour; a fire never takes away
what a bed gave. Any house she may enter has beds she may sleep in.

## Coin pieces

The carpenter also sells ten plain pieces for **coin alone** (`catalogue::SHOP`, `Shop` and `BuyPiece`): CHAIR 300, STRAW BED 900,
LINEN RUG 750, TABLE 700, CHEST 1,500, HEARTH 2,500, CANDELABRA 1,500, LANTERN 3,600, WORKBENCH 2,400, TROPHY WALL 4,800. Each costs at least four times the coin of
having it made (a test holds it), so the fields' materials still pay; a bought piece is COMMON. A new hero with a week's rent can
furnish a bed and a chair on her first day; the HEARTH is the dearest, as a fire of one's own should be.

## Visiting

The owner sets the door (`Rule`): **0 open, 1 friends** (she is in the owner's friends list), **2 guild** (same guild as the owner),
**3 locked**. The owner always enters. Whatever the rule, an owner who **ignores** the visitor shuts the door on her. A house with
lapsed rent is shut. The house holds 16 at once; the 17th is refused "full". A visit pushes a notice to the owner if she is on
(`Notice` kind 0). Visitors see the house's items and guestbook (`House`).

**Guestbook**: the last 50 lines (`BOOK_MAX`), at most 80 characters, control characters stripped, through the chat's word filter
and flood limit (`Social::gate`); one account signs one book once every 10 minutes (`SIGN_GAP_MS`) so a book is not one visitor's
wall. The owner cannot sign her own, and can wipe any line. The owner is pushed a notice (kind 1).

## The training yard

`Strike` in the yard hits the dummy. Damage a blow = `weapon damage x weapon level % x (100 + MIGHT% x MIGHT points) / 10,000`,
the same factors as the field's `power()` (the core's `CLASSES[..].weapon`, `weapon_pct`, `MIGHT_PCT`; MIGHT points are her
spent points plus her gear's). No cards or effects, no crit: it is the weapon the sheet shows. The gateway keeps the pace: a blow
sooner than 90% of the weapon's interval (`every` ticks at 20 Hz) is refused (slow down). **Damage per second** = damage in the
last 10 seconds over (round age plus one swing), at least 1 and at most 10 seconds. A round ends after 5 idle seconds. The best
round of **5 seconds or more** goes on the board (top 20, one row a hero; one lucky blow is no record). Held in memory.

## The rooms: tavern, guild hall, training yard, house, market square, street

Each is a baked room like the plaza's village (`tools/town/rooms.py` writes `realm/client/town/<room>.json`, `_ground`, `_light`,
`_mask`; pictures from `tools/char3d/room_models.py`): a back wall with its door south, a floor she walks on round the furniture,
lights for the night shader, and stations. **Tavern**: the bar (barkeep: FOOD), the storyteller by the fireplace (TALES), long
tables. **Guild hall**: the guild board (opens the guild), tables, braziers. **Training yard** (palisade, dummy, target, weapon rack,
duel ring): the trainer, the dummy, the ring. **House**: the grid's floor and back wall. Each has a door back out (to the plaza,
or the street). Where she arrives (`place::arrive_of`) and its fires are the plan's, held by `town.rs`'s test
`the_rooms_are_their_plans`. The village's door to the yard is a roofed gateway in a palisade.
Out of doors (15 Dec 2026), on cobbles worn to earth with puddles and weeds at the walls' feet (`rooms.py` kind `cobble`):
**Market square**: a terrace of town houses on the north, THE STALLS (the big stall at its head) and eight more stalls in two
rows round a well, lamps, a brazier, a cart; she arrives inside its south gate. **A street**: two terraces of twelve houses,
each facing south onto its own cobbled lane so every door is seen (doors 0 to 11 on the north lane from the plaza end, 12 to
23 on the back lane, an alley halfway), the street board and the gate back to the village at the west end, where she
arrives. Each house is a picture tied to its door's station (`door:N`); the plan writes the 24 doors into `street.json`
(`doors`) and `HomeMap.door_at` reads them. The stalls and the town houses are `room_models.py`'s `stall_a..c` and
`terrace_a..d`, modelled from primitives like the village (no outside art).

## The tavern

`Tavern` answers the barkeep's three dishes (`tavern::DISHES`: BREAD AND DRIPPING 60 coin for 15 min RESTED, MUTTON STEW 200 for
30, THE HEARTH ROAST 600 for 60) and the day's talk: rumours of the town from what the gateway knows (the yard's best, how many
houses are lived in) and, last, the storyteller's **two tales of the day** (of 16, turned by the day so two days running share
none). `Eat{dish}` in the tavern pays (reason "tavern") and adds RESTED up to the hour's cap, never shortening a bed's
(`Rest::feed`). The client's `TavernPanel` has FOOD, TALK and TALES pages.

## Campfires

A fire is at a fixed point of the plaza (two: the great hall's hearth and the campfire across the river, `PLAZA_FIRES`, held to the village's plan by a gateway test), tavern, yard, guild hall, and in each house at a HEARTH. She may **sit** within 160 px
of one. Seated and still (within 40 px) for **60 seconds** she is **RESTED**: +10% class XP on what the gateway banks from a field
flush while it lasts (`RESTED_XP_PCT`; the outing's xp is raised before levels are counted); each further minute adds 30 minutes,
at most 60 minutes at once. Walking off or leaving ends the sit but keeps what was earned. Rest is in memory (a restart ends it).
The sit is settled when she asks (`Status`, `Sit`, `Stand`) and when she leaves, from her last position.

## Wire (tag 0x70 requests, 0x8C replies, 0xA9 pushes; sub-byte first, then the hero u64)

Requests (sub): 0 Streets, 1 Street{street u32}, 2 Buy{street u32, plot u8}, 3 Rent{street, plot, weeks u8}, 4 Renew{weeks}, 5 Release,
6 Rule{u8}, 7 Name{str}, 8 Go{kind u8, arg u32}, 9 House, 10 Place{item u64, cell u16}, 11 Move{item, cell}, 12 Pickup{item},
13 Sign{str}, 14 Wipe{entry u64}, 15 Craft{kind u16: 0..23 furniture, 100..107 plaque}, 16 Catalogue, 17 Strike, 18 YardBoard, 19 Sit,
20 Stand, 21 Status, 22 Stalls{offset u32}, 23 Where, 24 Chest, 25 Stow{item u64}, 26 Take{item u64}, 27 StowStack{kind u32, count u64},
28 TakeStack{kind, count}, 29 Shop, 30 BuyPiece{kind u16}, 31 Turn{item u64, turn u8}, 32 StowTo{item u64, tab u8}, 33 Tavern,
34 Eat{dish u8}. `Go` answers with the ordinary `Town` reply of the new room.
Replies (first byte): 0 Ok, 1 Streets{open, taken[u8], mine}, 2 Street{plots: index, status, rule, owner, name, buy, rent, until},
3 House{plot, owner, name, rule, status, mine, until, items (ItemInfo, slot = cell), book, turns[item u64, turn u8]}, 4 Moved, 5 Crafted, 6 Paid, 7 Strike, 8 Board,
9 Rest{sitting, secs, rested_ms, pct, bed}, 10 Stalls, 11 Where, 12 Catalogue, 13 Book, 14 Notice (push), 15 Chest{items, stacks[kind u32,
count u64], tabs u8}, 16 Shop{[kind u16, coin u64]}, 17 Tavern{dishes[dish u8, coin u64, mins u32], rumours[str]}, 18 Turned{item, turn}; a bought piece answers 5 Crafted. Home requests need the hero to be in the town on this connection;
a hero may make 40 in a burst and 8 a second after (`LIMIT_*`).

## The client (`realm/client/homes`)

`HomeWire` (codec, hooked into `GwWire.decode`), `HomeMap` (places, doors, fires, grid, names: mirrors `place.rs` and
`catalogue.rs`), `HomeDraw` (floors, fires, furniture), panels `PlacesPanel`, `StreetPanel`, `HousePanel`, `YardPanel`,
`StallsPanel`, `TavernPanel`, `TrainerPanel`, and `HomeBuild` (build mode). The town screen draws the place she is in
(`TownScreen.stations`); doors are stations with a `go`. The tavern, hall, yard and house are baked rooms (`Village.use(name)`,
`Village.map_of(kind)`), drawn by `VillageView` like the plaza; their stations come from the bake (`HomeMap.ROOM_USE` says which
panel each opens). Furniture pictures are `art/ui_home_<name>.png` and `_side.png` (`HomeMap.art_names()`).

## Hooks outside the module (small)

`town.rs`: rooms carry a place (`enter_at`, `position`, `members_of`, `broadcast`); the old `enter` is the plaza. `gateway.rs`: a `homes`
field, `Req::Home` dispatch, `homes.depart` when she leaves the town, the dev kit's 8 linen (`homes::DEV_KIT`), and the rested bonus on
a flush's xp. `proto.rs`: `Req::Home`, `Resp::Home`, `Resp::HomePush`. `main.rs`: `gw.homes.persist("<db>.homes")`. Client: `gw_wire.gd` (one
match arm), `shell.gd` (place, house, rest, `go_place`, home pushes), `town_screen.gd`, `town_map.gd` (station lists as a parameter), `game_names.gd` (names of
furniture), `shell_test.gd`.

## Numbers of the proof

`cargo test -p realm-gateway --test homes`: 24 owners (12 rent, 12 buy) each craft a chair, a table and a plaque, place them,
pick one up and place it again; then 200 bots (own accounts, own connections, in threads) walk to street 1, knock at house `k % 24`,
read it, sign its book and leave. Doors: houses 0..15 open (the 136 bots that knocked there got in), 16..19 friends only and 20..23 locked
(64 refused). Every guestbook holds exactly its visitors' lines; the 72 things are in 72 distinct places, each exactly where it was
put; `store.verify()` has no problems.

## Open questions

- A plot registry in the gateway's file is not in the store: a second gateway or a lost file loses who owns a house (the items stay). Move
  it into the store (a table and ledger rows for plots) when the store's owner can.
- Furniture is a CHARM item with zero points: it can be worn, salvaged, sold to a merchant for a coin or two, and listed on the market
  (which is wanted: furniture trades). The cost of making one is always above its sale price.
- Only the owner may place; no co-decorators, no gifts into another's house. One cell a piece (no wide beds).
- The tavern has no function beyond being a warm room and a fire (a bar for buffs would be a new coin sink); the guild hall is the guild
  panel in a room; no guild-wide house.
- Rested XP applies to the xp of any flush while it lasts, including a flush that ends an outing that began before the rest.
- Rent is not pushed as a warning when it nears its end (the street board shows the date); a sweeper could push it.
