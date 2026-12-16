# The shell: everything outside the field (job C2)

Code: `realm/client/ui/` (the shell, the screens, the codec) and `realm/client/town/` (the town and its stations).
Entry: `realm/client/main.gd` (`main.tscn`). Check: `realm/check_client.sh` runs `tests/shell_test.gd` against a real
`realm-gateway` (66 checks, 27 screenshots; the last run's pictures are in `/home/claude/c2_shots`).

## How a player goes through it

title (ENTER) -> login (a name spelled on a ouija board) -> hero list (tarot cards; a card back makes a new hero)
-> hero builder (race, class, her look, name on the board) -> hero list -> ENTER TOWN -> the town (walk, talk,
stations) -> a field gate -> the field client -> out of the gate (south) -> the town again with her outing shown.
No screen needs a help text: every button says what it does, the town names a station when you stand at it
("[F] THE BANK") and shows what it is for.

### The first ten minutes (onboarding, `tests/onboard_test.gd`)

New account path, no help text: title (ENTER, lit) -> login (a themed name like ASHWICK4821 already spelled; ENTER
knocks) -> builder (a new account has no hero, so it opens at once: a human knight and a themed name like GRIMWEN are
chosen, BEGIN is lit, ENTER makes her) -> straight into the town (the hero list is skipped for a first hero) -> the
field gates pulse and a gold arrow at the screen edge names them; one click on it (or on the gate) walks her there and
opens them (a click on any far station walks to it now) -> the gates: the field her level suits has the lit ENTER, and
ENTER key takes it -> the field. ESC goes back on every screen (builder to the hero list, panels close, hero list to the
title; the town's ESC opens its menu). The test presses only these, counts inputs per screen, and adds 1.5 s of reading
per input to the real seconds the waits took.

Before (counted from the old screens, not run): about 30 inputs (a name spelled letter by letter twice, the NEW
card, ENTER TOWN, a walk steered by hand to within 130 px of an unmarked gate, F, ENTER), 7 screens, the gate found
by hunting. After, measured: `ONBOARD clicks=5 screens=6 secs_to_field=26 secs_to_first_kill=30` (in the village of
13 Dec `secs_to_field` is 15 to 17 over five runs: the gatehouse is 240 px north of where she arrives, and the walk
goes round the great hall) (5 inputs: ENTER,
ENTER, ENTER, one click on the gate arrow, ENTER; 0 decisions; 1 more input in the field to the first kill). Limits
the test asserts: at most 6 inputs and 6 screens to the field, 0 choices asked, 60 s to the field, 150 s to the first
kill. `check_client.sh` runs it and prints the numbers in its summary.

`godot --path realm/client -- [--gateway=127.0.0.1:7700]` is the shell. The old flags (`--server`, `--shots`,
`--bot`, `--fake`, `--zooms`) still start the bare field client, so the lockstep checks and the frame-rate station are
untouched (`Main` decides).

## Build

- **Canvas.** The shell draws in 960 x 540 (the project's 480 x 270 doubled) with fractional scaling; handing over to
  the field switches the window's content scale to 480 x 270 with integer scaling, and back (`Shell.use_*_canvas`).
  Why: text at 12 to 26 px reads, the field's pixel art stays whole pixels.
- **Immediate-mode screens.** `UiScreen` is a Control whose `paint()` runs each frame and registers clickable
  rectangles (`button`, `hit`); a click is `on_press(id)`. The tests press the same ids (`press(id)`), so a test click
  is a mouse click. `PanelBase` is a framed panel over the town (a dim backdrop, a title, a close button, an item
  grid, a stack list, an item tooltip). Right-click is `on_alt_press` (the bank moves at once).
- **Look** (`UiKit`): black ground, bone text, dried-blood red for what is chosen, tallow gold for frames and
  numbers; thin double frames with notched corners; a gold flourish (a lozenge and a tapering bar) each side of a
  panel's title; buttons may wear a 16 px mark before their label (`button(..., icon)`, the town's HUD and the
  settings tabs); tooltips have a lit header band and a rule under it, an item's lines in a cold blue
  (`GameNames.STAT_LINE`). Nothing occult (Curtis, 14 Dec 2026: a dark fantasy MMO, RuneScape x Diablo 2): no
  runes by titles, no tarot cards for heroes (portrait panels), no ouija board for names (`OuijaBoard` keeps its
  name and ids but draws a name field over three rows of key caps). Candles; drifting motes. Text is a serif from the system (`SystemFont`: Georgia, Palatino, DejaVu Serif, Liberation Serif ...) with
  the engine's font as the fall-back.
- **Icons** (`UiArt`, 14 Dec 2026): one set on one grid, lit from the top left with a 1 px dark outline, in the item
  icons' palette (`tools/char3d/build_icons.py`): items and stacks (`build_icons.py`, `life_icons.py`), and the
  shell's own from `tools/char3d/ui_glyphs.py` (no outside art): `ui_slot_<slot>` (an empty gear or belt slot's
  shape), `ui_stat_<attribute>`, `ui_life_<skill>`, `ui_skill_<skill>` (an action tile per skill, its kind's colour:
  fire, frost, holy, blood, steel, nature; `ui_skill16_<skill>` the same drawn again at 16 for the field's skill
  bar) and `ui_glyph_<name>` (16 px marks for buttons and tabs). An icon is never resampled between pixel grids:
  `UiArt._icon` gives the 32 px picture for a box of 28 px or more and a 16 px half under it, and
  `UiArt.draw_icon` draws it at a whole multiple of its size, centred (a 32 px picture Lanczos-shrunk to 22 or
  30 px smeared). An `ItemList`'s `fixed_icon_size` is 32 or 16 to match.
- **Words**: distances in the core's sentences are px (the unit of its rules); the screens show yards
  (`GameNames.plain`, `PX_PER_YARD` 16: a hero is about two yards tall), the threat rule in plain words, the
  grave's and the rite's bearings in yards too.
- **Pictures** (`UiArt`): every picture is loaded by file name from `realm/client/art/` and has a flat stand-in drawn
  in code: `ui_card_<class>.png`, `ui_town_board.png` and `ui_town_brazier.png` (the street's board, a fire to sit at),
  `ui_item_<slot>.png`, `ui_stack_<coin|embers|potion|rune|page|card|key|material>.png`. Heroes in town and on the
  cards use the field's hero pictures composed in her look (`FieldArt.hero_entry(class, race, look)`, `HeroLooks`;
  `client.md`, "Heroes in their looks"). Stand-ins: a rune on a plate, its
  colour from the name (items: by rarity). Lesson kept in `UiArt.hero_picture`: a texture loaded and dropped inside
  one frame draws white, so the shell holds the entries. The first town's pictures are `ui_village_<id>.png` with a
  `.json` beside each (size, the pixel of its ground point, its lights): see **The first town** below.
- **Title** (`TitleScreen`, `res://ui/title/`): the first town at night from across its river, in layers that slide
  past each other as the view drifts 30 px either way over 52 s and leans 12 px after the mouse: the sky
  (`sky.gdshader`: stars, a moon, cloud banks, the low sky red), the far hills with 64 of the horde walking their
  top as black shapes (the monsters' own walk strips, `FieldArt.entry_for`), a wood with eyes that open and shut,
  the back row of houses behind the wall, the front row with the great hall and its fire in the middle, then the
  river (the same layers drawn again upside down through `water.gdshader`, the fires' and the moon's paths on it,
  mist). Smoke, sparks from the hall's louvre, crows. The fires flicker by a cross-fade between two pictures of the
  village (lit low and lit high), so the walls round the hall brighten and dim with the flames. The name is drawn
  over it: HORDE cold, HEARTH warm and breathing with the fire. Buttons and keys are unchanged (ENTER, SETTINGS,
  QUIT, CREDITS AND LICENCES). The layers are composed by `tools/town/title.py` from the village's own pictures
  rendered smaller (`SCALE=0.7` front row, `SCALE=0.55` back row, see its first lines); without the files the
  screen falls back to the plain dark backdrop. The shell test asks for the scene, the horde, the drift and the
  flicker.
- **The gateway** (`GwWire`, `GwLink`): the TCP protocol of `docs/realm/wire.md` in GDScript (`StreamPeerTCP`, frames
  `u32 len, u8 type, u32 tag, body`), replies paired by tag and awaited (`await link.call_req(...)`), pushes as a
  signal. `Shell.act` runs a request and shows an error in words. A reply that never comes answers `R_LOST` after 30 s.
- **Town** (`TownScreen`, `TownMap`): the room's snapshots (10 a second: id, x, y, direction) become each hero's
  glide from where she was shown to the new place over 0.1 s (`SNAP_S`), so the picture is always one snapshot
  behind the server, with no prediction. The own hero is followed by a camera that eases (`exp(-12 dt)`). Zoom is
  2 (a screen shows 480 x 270 of the 4,096 px square); a hero is drawn 40 px tall. The direction goes to the
  gateway only when it changes (`TOWN_INPUT`), held keys through `ShellSettings`. Chat: Enter opens the line, Enter
  sends (200 characters, the gateway's burst of five and one a second answers "SLOW DOWN"), the last seven lines show
  for 25 s and a bubble over the speaker for 6 s. A minimap shows the village, its river, the stations and the room.
- **The first town** (place 0, the code's `PLAZA`; shown as THE VILLAGE) is a tight medieval village at night, and
  its plan is the client's (the server has no stations and no walls). One plan, `tools/town/plan.py`, in world px:
  a palisade and a gatehouse (THE FIELD GATES) in the north wall with the doors to the tavern, the houses, the
  market square and the guild hall as arches beside it; a row of the post, the bank, the great hall (open at the
  front, the hearth burning inside it; arrivals stand on the cobbled green before it: the first into a room at
  (2048, 2068), the rest spread over 140 x 68 px round it, no two of a full room on one spot), the market
  and the jeweller (the card reader's house until 13 Dec 2026); the world board and a well on the green; the trade table, the merchants' wagon, the smith,
  the trainer and the yard's gate along a cobbled quay; a river with a bridge, a jetty, reeds, ducks and fish; on
  the far bank a meadow with a campfire to sit at, a sheepfold, a stable and the old tower of THE CLASS TRIAL.
  Dirt lanes with ruts and puddles, 40 to 52 px wide, run between them; the whole village is about two screens
  across (a hero is 40 px tall).
  `tools/town/bake.py` turns the plan and the pictures (`tools/char3d/village_models.py`, 57 of them, built face-on
  by `build_town.py` with `VILLAGE=1`) into `realm/client/town/`: `village_ground.png` (the painted ground, 2 texels a
  world px), `village_mask.png` (where the river runs), `village_light.png` (the light on everything: R the fires'
  share, G the lamps', B the windows', A the moon's), the flames' and smoke's strips, and `village.json` (where each
  picture stands, the stations with their `reach`, the lights, a walk grid of 8 px cells, the townsfolk's lanes).
  The bake fails when a station cannot be reached from the arrival or a lane crosses a wall.
  `Village` reads it; `VillageView` draws it on four sheets under the town screen: the ground (its shader runs the
  river), the scene (pictures, heroes and creatures sorted by their feet), the night (`village_night.gdshader`
  multiplies the picture by the light map, the fires' share flickering), and added light (halos, embers that climb
  from the hall's roof, fireflies, moths). `VillageLife` keeps each client's own sheep, hens, ducks, fish, a cat by
  the fire and small birds that fly when a hero comes near. Names over heads stand on dark plates, darker where
  firelight is strong behind them (`VillageView.light_at` reads the light map), and keep clear of the HUD's boxes.
  **Walls**: `Village.steer` turns a heading that would walk her into a house or the river into one that slides
  along it (she is never trapped: outside the grid or inside a wall every step is allowed), `Village.route` finds
  the way round (`AStarGrid2D`). A click on a station, on the gate arrow or on open ground walks her there. A
  station is offered within its own `reach` (36 to 50 px from its door: F, the Interact key, or the prompt). The
  gateway knows two things of the plan, and a gateway test holds them to `village.json`: where arrivals stand
  (`town.rs` `PLAZA_ARRIVE`) and the two fires to sit at (`homes/place.rs` `PLAZA_FIRES`: the hall's hearth and
  the campfire across the bridge). Rebuild: `python3 -I tools/town/bake.py realm/client/art realm/client/town
  [preview.png]` (numpy and Pillow; about 25 s), after the pictures: `VILLAGE=1 python3 -I
  tools/char3d/build_town.py -- <scratch> realm/client/art [id ...]` (bpy as a python module).
  The other places (tavern, guild hall, yard, houses, and out of doors the market square and the streets) are
  rooms baked the same way (`tools/town/rooms.py`, docs/realm/homes.md "The rooms"). A build without a room's files
  falls back to a flat floor with stand-in doors (`TownScreen._ground`, `_world`); there a hero within 130 px
  (`TownMap.USE_PX`) of a station is offered it and a click works within 240 px (`CLICK_PX`), else "WALK CLOSER".
- **Hand-off to the field** (`Shell.go_field`, `_open_field`): FIELD_TICKET, then `RealmClient` is added as a child
  with `embedded = true`, the ticket and the host (the gateway's address when the ticket names none; the port is the
  ticket's) and `RealmLink.connect_with_ticket`. Embedded, the field client does not size the window and Esc opens
  the same `SettingsPanel` as the town's (hosted by the field client on a layer at half size; its FLEE is alive
  there and LEAVE TOWN and LOG OUT are grey); FLEE says what it costs, asks twice, emits `fled` and the shell closes
  the link (the host flushes a flee: she died where she stood, nothing is banked, a gravestone there holds all she
  carried; rules 7; QUIT GAME in a field is the same death and asks twice too), walking out of the gate banks it all
  (the gate asks first: `docs/realm/client.md`, Controls). One way in at a time: `Shell.field_busy()` is true while a
  ticket is asked for, a field is open or the town loads after one, and `go_field` / `go_trial` do nothing then. The
  way back is the
  gateway's `P_OUTING` push whose `left` is not 255 (255 is a flush while she is still out; ignoring it was a bug the
  test caught under a slow renderer): the shell closes the field, reads the hero again, enters the town again and shows
  `OutingPanel` (coin, XP, levels, potions, how she left). A lost gateway connection returns to the title.
- **Her gravestone in town** (`Shell.refresh_grave`, `WorldWire.grave`, the `K_GRAVE` reply and pushes). Entering
  the town asks the gateway for her stone. While one stands: the outing panel adds three lines (YOUR GRAVESTONE
  STANDS IN the field, what it holds, HOLD F AT IT WITHIN m:ss, OR IT IS GONE), the gate panel shows "YOUR
  GRAVESTONE  m:ss" on that field's row, and a stone whose time runs out while she is in town says so and reads
  her inventory again (its things were hers until then, listed in place 9). The panel's line for a flee is "FLED THE
  FIELD: YOU DIED WHERE YOU STOOD".
- **Townsfolk** (`TownFolk`): six figures keep to the village's lanes (a sellsword, an old scribe, a fisher, a
  pilgrim, the lamplighter, the shepherd), each on a round of its own from stop to stop (the plan's `FOLK`, `NODES`
  and `LINKS`), stopping at each, drawn from the clock by each client alone. Hero pictures dimmed, a grey name and
  no level, so none is taken for a player; every leg of every round runs over open ground, and they cross the green
  but none stops within 40 px (`FOLK_CLEAR`) of the middle of the arrival place, before the hall's fire (the bake
  and the shell test check both).
- **Emotes** (`TownEmotes`): /wave /bow /cheer /dance /laugh /kneel /salute /weep typed in the town's say box. The
  line goes to the room unchanged, so every client reads it as an emote with no new message: the log shows
  "* MIRA DANCES", the hero plays her emote strip for its time (every race and class has the eight, rendered by
  `tools/char3d/build_looks.sh emotes`; `TownEmotes.frame` steps it as the core does) and her name has the emote
  over it. A hero without the strip falls back to a pose (`TownEmotes.pose`). In the field the same emotes are
  F5 to F12, or the chat's /wave .. /weep: they go through the core (rules 1, input byte 1 bit 7), so everyone near
  sees them; the field's heroes draw the strip in the hero shader (states 4 to 11, `draw.rs` `ST_EMOTE`).
  A scripted field run proves it: `--shots=DIR --emote=dance` walks her out of the waystone's ring, emotes, saves
  `emote1..4.png` a quarter second apart and prints `CLIENT_EMOTE dance frames=...` (the core's strip frames).
- **Settings** (`ShellSettings`, `user://settings.cfg`): the rebindable keys (move x4, skill 1, skill 2, ultimate,
  interact, potions 4 5 6, sheet H, bag I and the rest; the card picks Z X C V left with the per-field deck; the arrows always walk), volume (0 to 1 in steps of
  0.05, the master bus), window size (960x540 to 1920x1080) or fullscreen. A key given to a second action swaps, so two
  never share. `realm_client.gd` reads its keys from here (the potions too) and the town does.
  One panel everywhere (`SettingsPanel`: the title, the hero list, the town and the field): tabs GAME (damage
  numbers, weather, screen shake, the field's zoom), SOUND (four volumes), KEYS and DISPLAY (window, fullscreen,
  v-sync), and under every tab RESUME, LEAVE TOWN, LOG OUT, FLEE and QUIT GAME; a button that means nothing where
  she stands is grey (`applies`) and a line says why (`grey_line`). It opens on the tab last looked at. FLEE, and
  QUIT GAME in a field (a closed game is a flee, the same death: rules 7), say what they cost in red over the
  buttons while the pointer or the keys are on them and ask twice (`asks_twice`, `cost_of`; the button says PRESS
  AGAIN, and moving off it or pressing anything else takes the question back).
- **Portraits** (`UiArt.draw_hero`, `hero_rect`, `hero_span`): every hero is drawn at one scale (the box over the
  longest side of any hero's figure), centred across her box, her feet on its bottom edge, in her look (a cloak or
  a crest may reach past the box; there are no marks).
- **The builder's look** (`HeroBuilderScreen`): nine rows between the hero and the classes, an arrow each way:
  HAIR, HAIR COLOUR, SKIN, FACE, HEADGEAR (worn or off, for a class that has some), CLOAK, CLOAK COLOUR, CLOTH and
  TRIM, each with its value's name and a swatch of its colour; a row that means nothing now is grey (hair under a
  hood, a cloak's colour with no cloak). A choice she has not touched follows her race and class as she changes
  those; RANDOM rolls a whole look. BEGIN sends the packed look (`RealmLooks.pack`); the gateway answers "that look
  is not one a hero can wear" to anything outside the tables.
- **F12 and F11** (`Shell._input`, in town and in the field): F12 saves the screen to `user://screenshots/hh_<date>_<time>.png`
  and says where (the field shows the file's name only); F11 toggles fullscreen and saves it.
- **Credits and licences** (`CreditsPanel`, the title's bottom-right button): who made the game, Godot's licence and
  its third-party parts read from the running engine (`Engine.get_license_text`, `get_copyright_info`,
  `get_license_info`), the two sample libraries the music is played from (`MUSIC_PARTS`; every track's sources are
  in `audio/music/LICENCES.md`), the Rust crates in the native module (`RUST_PARTS`; update it when `realm/godot`'s
  dependencies change: `cargo tree -e normal`), and each font's licence file from `ui/fonts/*.txt` in full.

## The stations (what each calls)

| Station | What it shows | Gateway calls |
|---|---|---|
| Bank | her bag (40 slots), the account's bank (100 slots a tab; the strip shows owned tabs and the locked rest), stacks; deposit, withdraw, 1/10/all; BUY the next tab (its price on the button) | `BANK_DEPOSIT`, `BANK_WITHDRAW` (with the tab), `ECON` BankTabs, BankTabBuy |
| Market | BROWSE (filter slot, rarity, price; BUY), SELL (item or stack, price, 12/24/48 h), MINE (cancel) | `ECON` market search, buy, list, mine, cancel (`ui/econ_wire.gd`) |
| Post | INBOX (take, pay cash on delivery, refuse), WRITE (text, 1 to 8 things, coin, a price), SENT (recall), SHELF (what came back) | `ECON` letters, `MAIL_TAKE` |
| Trade table | invite by name, accept, lay items and coin, confirm the seen version, cancel; the invitation opens the table by itself | `ECON` trade, pushes `P_ECON` |
| World board | six fields' tide and boss countdowns, the world boss's ride, heroes in copies, queue, vaults (read every 5 s) | `WORLD` board (`ui/world_wire.gd`) |
| Smith | SALVAGE, UPGRADE, REROLL; the price before the click | `SALVAGE`, `UPGRADE`, `REROLL` |
| Merchants | BUY potions, embers and gear (daily stock), SELL items and embers or materials by the piece, BUY BACK, the BELT | `ECON` merchant list, buy, sell, buyback; `SET_BELT` |
| Jeweller (`JewellerPanel`; the card reader until the per-field deck left, 13 Dec 2026) | SOCKETS (set a rune or a monster card in, take it out), FUSE (three of a grade into the next); the price before the click | `SOCKET`, `UNSOCKET`, `FUSE` |
| Trainer | skills with ranks, stat points (+1, +5; the sheet spends them too), the job at level 40 (after THE CLASS TRIAL, its price shown) | `SPEND_POINT`, `CHOOSE_JOB`, `WORLD` Trial |
| The class trial | what it asks (level 10, alone, no key), passed or not, the job's price; ENTER; back from it, how it went | `WORLD` Trial, VaultOpen (vault 5) |
| The duel ring (yard) | a challenge waiting (ACCEPT, REFUSE), challenge by name or from the heroes near her, the last result | `SOCIAL` Duel 0x5F, pushes 12 to 15 |
| Gates | six fields with levels and bosses | `FIELD_TICKET` |
| Sheet (H) | portrait, stats (spent, race, gear, total), skills, belt, gathering; her points spent in town or over the field (H there too, over the fight): + sets one aside (- takes it back), the totals show what they come to, CONFIRM spends them, UNDO drops them; the town's "N POINTS TO SPEND" plate opens it; in the field a level says its point comes once banked, a bank says how many are there to spend, and the sheet's strip says how many more a bank would give | `SPEND_POINT` (one per attribute, the server checks each) |
| Debug menu (F10, test builds; refused unless the gateway runs `--dev-login --dev-grant`) | class levels, coin, gear, gems, PRISMATIC items, the life kit and levels, WALK FAST (on, off), MAX HERO | `CHEAT` (kinds in `wire.md`) |
| Bag (I) | bag, stacks, six worn slots; wear (the worn one goes to the bag first) and take off | `EQUIP`, `UNEQUIP` |

The smith's prices are the loot crate's (`GameNames` mirrors `realm/loot` tables and `smith.rs`; the test checks
three of them against `economy.md`'s table). Salvage embers = `(1 + level/10) x (1,2,4,8,16)[rarity] x (100 + 10 plus)%`,
upgrade `+s` costs `(2 + level/3) x s` embers and `4 x level x s^2` coin with chances `100 x5, 80, 65, 50, 40, 30`,
reroll `(6 + level/2) x (rarity+1) x (10+plus)/10` embers and `30 x level x (rarity+1)` coin, a socket `10 x level` and
taking out `25 x level`, fusing 100 (II) or 400 (III) coin. The server charges; a stale number here is only a wrong
label.

## What I added to the gateway (small, additive; E1 and W1 files)

- `ItemInfo` carries `plus` and `socketed` (a stack kind per socket, 0 empty): the smith screen needs them. Appended to
  the item's encoding (after its lines).
- `Req::Cards{hero}` (0x30) -> `Resp::Cards` (0x8A) listed the deck cards she might use. Retired with the per-field
  deck (13 Dec 2026), with `SET_DECK` (0x12) and `LEARN_PAGE` (0x14): the tags are never used again.
- `Req::Buy{hero,kind,n}` (0x31), `Req::Sell{hero,item}` (0x32), both answered `Resp::Smith { amount }`. Buy: a potion
  (stack kind 100 to 105) at 20, 60, 60, 120, 120, 400 coin, 1 to 99 at a time: coin debited then the potion credited,
  the coin given back if the credit fails. Sell: an item in her bag pays `2 x (1 + level/4) x (1, 2, 5, 12, 40)[rarity]`
  (`SellItem`, minted coin), far under what a salvage plus a smith's work costs, so selling is a way to be rid of
  gear. Why these numbers: potions priced to the coin a kill pays (about 10 at level 30) against the draught's 35%;
  items so low that coin stays the smith's binding cost (`economy.md`, sinks). E1 owns merchants: replace these two
  calls and the client's `GwWire.buy`/`T_SELL` follow.
- `--dev-grant` (with `--dev-login`): a new hero gets 500 coin (and 3,000 for the homes and 3,000 for a bank tab), 30 embers, 4 runes of MIGHT I, 2 healing draughts and a
  rare, an uncommon and a common item of level 1, so a day-one player can try every station. Test:
  `gateway/tests/gateway.rs::the_shells_calls_cards_merchants_and_the_dev_kit`.

## Proof

`realm/check_client.sh` prints `REALM_CLIENT ok field_test_checks=112 shell_test_checks=66 shell_shots=27 shots: ...`.
`tests/shell_test.gd` (with a display or `xvfb-run`; headless it runs the same checks and takes no pictures): unit
checks (wire frames, names, prices against `economy.md`, the ouija board, key swapping) then the whole walk: title,
settings and a rebound key, the login on the board, the empty list, the builder (a name is required), the made hero
(elf knight MIRA, her look kept), the town (snapshots arrive, walking east moves her, her chat line comes back), the
bank (10 coin in, an item in and out), the smith (salvage gives the table's embers, an upgrade makes +1, a reroll), the merchants (5 draughts for 100, a
sale, the belt), the jeweller (a rune set in a socket, three runes fused to grade II), the trainer, the sheet, the bag (an item worn), the settings,
a field gate (the ticket, the field client joins and runs 40 ticks with no hash failure), walking out of the gate (the
outing's `left` is 0) and back in town with the outing panel. Screenshots (1440 x 810, software rendering):
`/home/claude/c2_shots/` (01 title, 02 settings, 03 login, 04 empty list, 05 builder, 06 list, 07 town (and 07_town_*
plaza, bank, trainer, smith, gates, river, meadow), 08 bank, 09 and 10 smith, 11 and 15 jeweller, 12 to 14 merchants, 16 trainer, 17 sheet, 18
bag, 19 settings in town, 20 gates, 21 the field, 22 back in town; `zoom*.png` are the field client's).

## Open questions

1. **Classes at creation.** The gateway makes heroes of classes 1 to 5 (rules section 3 says everyone starts a NOVICE and
   chooses a class at level 10 after a trial). The builder offers the five; no call changes a class later and the
   trial vault is not built. The field shows her as a NOVICE (the sheet's class below some level, W1's), the shell as
   the class she was made.
2. (Closed: the per-field deck is gone, 13 Dec 2026.)
3. **Walls of the town.** The gateway's rooms are flat: no collision or zones. The village's walls are each client's
   own (`Village.steer`), so a changed client could walk through a house and others would see her do it (nothing is
   gained by it: stations answer by distance to their doors). Walls on the gateway need the walk grid there too.
   H1's houses and the plaza belong to the town room.
4. **Stand-ins everywhere** (the art list above). The portraits are the field's tiny sprites scaled; a real card face
   per class (`ui_card_<class>.png`) is the first picture to ask for.
5. **Not built here**: Steam login (the gateway answers DISABLED), hero rename. Built by job trial-sinks: the class
   trial (station, ticket, result), duels, the BLOOD MARK's key and HUD, bank tabs owned and bought, the economy's
   merchant. Not reached by any screen: the keyed vaults 0 to 4 and joining one by code (needs the party to carry the
   code, world.md open question 4), and the shell's older `T_BUY`/`T_SELL`.

**Node-built screens.** Bank, market, post, trade table and world board are `NodePanel`s (`ui/node_panel.gd`): real
`Button`, `ItemList`, `Tree`, `TabBar`, `LineEdit`, `SpinBox`, `OptionButton` under one shared `UiTheme` (`ui/ui_theme.gd`:
dark ground, bone text, a gold focus frame), all focusable, so the arrows, the D-pad and accept work, and Esc or the
controller's B (`ui_cancel`) closes. `press(id)` clicks the control registered under an id, so tests drive the nodes.
The dev gateway's `--dev-grant` kit carries 3,000 more coin, the second bank tab's price, so the bank's BUY is tried.
6. **Sound.** The shell has no sounds yet (`FieldSound` has the hooks for the field only); volume and mute are wired
   to the master bus.
