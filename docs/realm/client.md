# The field in the client (job C1)

What `realm/client` shows of rules sections 1 to 8, how it is built, every number chosen, and what waits for other
jobs. Checks: `realm/check_client.sh` (one line), `cargo test` in `realm/godot` (11 tests), `tests/field_test.gd`
(112 checks, no server).

## Build

```
server (UDP) -> worker thread (realm/godot/src/worker.rs)          main thread (realm_client.gd)
                 socket + LockstepClient: receive, apply every     RealmLink.poll(): take the newest frame
                 tick (the core's whole step), predict the hero,    fill the two MultiMeshes, effects, HUD
                 build a Frame (frame.rs) after each batch  ---->   send_input() 20 times a second
                 frame slot (newest wins), pose, counters  <----    set_view(rect), commands on a channel
```

- **Off the main thread.** `connect_to_host` starts the worker, which owns the socket and the whole follower field.
  A game frame never waits for a tick: `poll()` takes the newest finished frame and returns how many ticks it
  applied (0: keep drawing the last one). The worker sleeps 1 ms when idle, so a tick is applied within a millisecond
  of its datagram. Measured on the build machine (software rendering, 4 shared cores): the worker spends 4 to 12 ms a
  tick on the 300x8,000 to 1,500x30,000 fields; the main thread's `poll` takes 0.01 ms, its reads 0.2 to 0.8 ms and
  its whole script 0.3 to 0.6 ms a frame.
- **Prediction and smoothing for the own hero.** The worker calls `LockstepClient::input`, which predicts the hero
  at once, and publishes the shown and the predicted position with a version number. The main thread glides from the
  old target to the new one over one input tick (50 ms); a correction over 48 px (`SNAP_PX`, a fall or a respawn)
  snaps instead of gliding. The camera rounds to whole screen pixels. The horde glides between the 20 ticks a second
  in the shader (`blend`), as before.
- **The view.** The main thread tells the worker the rectangle to build draw buffers for (the screen at the current
  zoom plus 96 px, `READ_MARGIN_PX`), every frame, in four atomics. A zoom change reaches the next tick's frame.
- **Events.** `LockstepClient::apply` runs every waiting tick inside one call, so the frame carries the events of
  the last tick of a batch. The worker polls every millisecond, so a batch is normally one tick; after a stall a few
  bursts of specks and words are lost, never a state (zones, drops, statuses are drawn from state, not events).

## What is on screen

- **10,000 monsters.** One MultiMesh per family (monsters, other players), filled once a tick, 16 floats a figure,
  no GDScript per figure. Elites are 1.25x and gold, champions 1.6x and purple; hurt is red, stunned blue, slowed
  cyan, cursed violet. Measured drawn at once: 5,300 (1,000 bots, 20,000 monsters, zoom 8), 8,500 (the same, zoom
  16), 13,500 to 14,800 (1,200 to 1,500 bots, 25,000 to 30,000 monsters, rally 0.5, zoom 16, the `frames` job's setup).
- **The kinds, by name** (45: the six fields' 42 and the three night kinds). `FieldArt` loads `enemy_<kind>.png` (the core's name with underscores:
  `enemy_plague_rat.png`), `hero_<race>_<class>.png` (class: novice knight mage archer priest paladin) and
  `<name>_walk.png` (four frames side by side, drawn at 0.5, 2 texture px per world px) from `realm/client/art/`,
  strips first, then stills, then stand-ins. In this commit: the Tower's 8 monster stills; all 24 heroes are the char3d sprite sets (`tools/char3d/import_heroes.py`: 8 walk frames at 12 fps, `_atk` 8, `_hit` 4, `_die` 8, a still; scale 0.4667 in the sidecar, so a human is 28 world px tall as before; the frame is centred on the body and its bottom edge is the feet, as `RealmLayer._draw_hero` draws it). Ten monsters (scarecrow, bloated pilgrim, penitent, gravedigger, hanged man, wood witch, bark wight, lumberer, drowned, goat cultist) are the same kind of sets (`tools/char3d/import_sprites.py monsters`, scale 0.4667, frames 94 to 150 px wide; the monsters' atlas is pages, layers of one texture array (`RealmBatch.paged_layout`, since 28 Dec 2026): pages 4,096 px wide and at most 4,096 tall (a size every graphics chip the game runs on takes, the Celeron's UHD 600 too), each packed by its skyline (widest strip first, each at the lowest spot it fits); a strip wider than a page is laid out in rows of whole frames (a boss's 8 frames of 688 px go 4 and 4), and `best_paged_layout` picks the page height that takes the fewest texels in all. The strips' places (page, top left, frame size, frames a row) are in a float texture, a row a strip (`figures.gdshader` `table`), so their number is no longer held to a uniform array of 320 (`MAX_FRAMES` now only sizes the bars' and shadows' tables, which read the main entries). The 53 kinds and 12 bosses with their strips, 260 in all, take 5 pages of 4,094 x 3,199 px, 84% of it pictures (one 8,190 x 7,412 texture before, at its limit); more art adds pages, and the hard limit is the 128 main entries of `STATE_STEP` (65 used). `tests/field_test.gd` packs the real list and prints the pages and how many more typical kinds fit before another page, `RealmBatch` logs an error if a frame cannot fit a page, `tests/monster_card.gd` draws every kind and boss in its four states for a before/after look, and `realm/check_client.sh` and `realm/smoke_client.sh` fail on any `GL ERROR` line of a `--verbose` run; a moving monster steps its walk frames at the sidecar fps, out of step by its slot (`draw.rs`: bob seed `1 + id % 31` when it moved since the last call), a standing one shows frame 0, and monster stills never bob; monster atk, hit and die strips are packed after the main atlas entries (`RealmBatch` `strips`) and drawn: `draw.rs` encodes state and age in the instance floats (z = kind + 64 * state, w = bob + 32 * age ticks; hit for 3 ticks after the core's `hurt`, attack while within 24 px of a living hero, or for a spitter or lobber standing still in the last 9 ticks of its throw timer so the strip ends as it lets go, die as a ghost kept 20 ticks for a monster drawn last call and dead now; the core keeps no attack or death clock, so the draw buffer does; a sidecar's `hover` draws a floating kind that many px above its spot, swaying, and sinking as it dies). A batch with any hovering kind also draws a blob shadow (`figures_shadow.gdshader`: a soft black ellipse about 20 x 9 px, alpha 0.6 at the centre) at the figure's un-lifted feet, from a second MultiMeshInstance2D that shares each MultiMesh and sits one z layer lower, so it costs no GDScript per figure; it glides with `blend` and shrinks away as a ghost sinks, and a kind with no hover gets a zero-size quad there, and the shader plays the strip once and holds its last frame; a kind without a strip keeps the walk look, and without a die strip leaves no corpse). The sidecar `<name>_walk.json` may also say `atk_frames`, `hit_frames`, `die_frames` (defaults 3, 1, 3, so monsters are unchanged); 24 monster kinds are stand-ins. A monster stand-in is flat, drawn in code: its
  field's colour, its size from its health (14 to 34 px, `sqrt(health) * 1.2 + 14`), and a mark per behaviour
  (bursters orange belly, spitters and lobbers an open mouth, runners lean, brutes broad, shielded ones a grey plate,
  casters a pale crown). A hero with no picture borrows her race's knight. Dropping a
  file with the right name into `art/` is all a new picture needs. The shader takes a per-entry frame count and scale
  (`figures.gdshader`): a moving figure with a strip steps through four frames at 8 a second, a still one bobs. Every figure gets a one px edge: an opaque pixel with an empty one above is lit, with an empty one
  elsewhere is darkened, so dark figures read on dark ground (`--outline=0` turns it off to compare).
  Under every figure a blob (`figures_shadow.gdshader`, one layer lower): a floating kind's shadow, a smaller contact
  shadow under one on the ground. No rings or marks under anyone (Curtis, 12 Dec 2026: "no marks"): an elite or a
  champion is told by its size, its colour and its health bar, a hero by her look.
- **Heroes in their looks** (`HeroLooks`, `HeroBatch`, `figures_hero.gdshader`, `realm/godot/src/looks.rs`; the
  look itself is `realm/core/src/looks.rs`). Two heroes of one race and class are told apart by what the player
  chose at creation and by nothing else: hair (8, one shaven) and its colour (12), skin (6 a race), face (7: bare,
  beards, a moustache, a scar, an eye patch, war paint), her class's headgear worn or off, a cloak (none, cape, cloak,
  ragged) and its colour (16 dyes), and the two colours of her clothes (16 dyes each). It is one u32 on her sheet
  (`Sheet.look`, bit 31 set; the gateway refuses a value outside the tables, `looks::checked`), so it travels
  wherever her sheet does and every client draws her the same.
  - **The pictures are index pictures**, not colours (`tools/char3d/looks_post.py`): a pixel is a palette row
    (red), a tone of it (green) and two bits (blue: a seam, the head goes over this pixel). `hero_<race>_<class>_<strip>.png`
    is her body in her class's outfit with no head and no cloak; `hero_<race>_parts.png` the race's head tiles (a
    column a turn of the head, a row the bare head, each hair, each face, each class's headgear);
    `hero_<race>_cloaks.png` its cloak tiles; `hero_palette.png` 8 tones a row (fixed materials, then skins by race,
    hair colours, dyes); the sidecar's `look` says where the head and the cloak go in every frame and how each is
    turned. A new hair or dye is a row, not 35 new sprite sets (five races, seven classes with the HALFLING and the
    HALBERDIER of 13 Dec 2026; each has the walk, the fight and eight emote strips).
  - **Composed two ways that must agree**: the bridge composes whole strips on the CPU (`RealmLooks.bake`, 5 to
    11 ms a hero, kept by `HeroLooks.entry`) for the town, the lists, the builder and the field's own hero; the
    field's other heroes are composed per pixel by `figures_hero.gdshader` out of one atlas, her look riding in the
    instance colour (`draw.rs` `look_tint`: ten bits in red, ten in green, eight and the hurt and dead flags in
    blue), the strips' places and each frame's head and cloak spots in a float texture. `tests/looks_check.gd`
    draws every race and class through the shader in six cases and compares it pixel by pixel with the composed
    picture (`LOOKS_CHECK ok figures=144`; `realm/check_client.sh` runs it).
  - **No ring under your own hero**: her name stands over her head on a dark plate (`RealmLayer._draw_name`), in
    town in gold (`TownScreen._hero_labels`, just over her own head whatever her race).
- **Skills and effects for every class** (`FieldFx`, from effect rows the worker builds, `frame.rs`): the weapon of
  each class (CLEAVE and DIRK arcs, FIREBALL and LONGBOW lines with a burst circle, HOLY LIGHT ring, SMITE's drop
  circle), every skill and ultimate by its act (rings for NOVA, HAMMERFALL, SANCTUARY and the group effects, fans of
  arrows for VOLLEY, dash streaks for CHARGE and TUMBLE, METEOR and CATACLYSM as drop circles that fill as they land,
  zones for TUMBLE, CONSECRATE, RAMPART, HAIL and PYRE), 16 status halos for the hero effects, monster bolts and lobbed
  circles (thin outlines at alpha 0.65, fills 0.05 to 0.12, set by the constants at the top of `field_fx.gd`), bursts when something dies, "LEVEL n", "DOWN", "RAISED", "FALLEN", "BANKED n" and the potion's name as
  floating words. One-tick swings and bolts are kept 0.22 s (`LIFE_S`) and fade. Aim is the nearest monster in the
  weapon's reach by the monster grid (`MAX_AIMED` 300 heroes a view get aimed effects; beyond that they use their
  facing). Effect rows are capped at 6,000 a frame, transient effects at 900 alive.
- **Type** (`UiKit.FACES` in `ui/ui_kit.gd`, files in `realm/client/ui/fonts/`). Two pixel families by The Soft Type
  Project, both under the SIL Open Font License 1.1 with no reserved name: Jacquard 24 and 12 (pixel blackletter)
  for titles, headers and names, Jersey 10, 15, 20 and 25 for every other word and number. A face is drawn only at
  the sizes that make one of its design pixels a whole number of screen pixels (the table at the top of
  `ui_kit.gd`), so a size a screen asks for picks the face. Each face's licence is beside it (`OFL-<Name>.txt`) and
  the export preset packs them with the game (`include_filter="ui/fonts/*.txt"`: a text file is not a resource and
  is left out otherwise). DejaVu Serif and IM Fell DW Pica stay as the fallbacks for a missing file.
- **HUD** (`FieldHud`, drawn in the 480 x 270 canvas, 3 screen px a canvas px at 1440 x 810; faces under "Type"):
  bottom left the vitals (the job, or the class, and "LV n"; health and XP bars with their numbers), the three skills
  (the name, "RANK n" or "SEALED" and "LEVEL n", a cooldown sweep and seconds, the key) and the three potions with
  their charges; top right the haul ("COIN n", then "SAFE AT STONE n" or "NOT YET BANKED"); BLESSED with its time
  left over the vitals while a shrine's blessing lasts (rules 6.1; the card offer left with the per-field deck,
  13 Dec 2026), the banking and blood-mark rite bars, a
  notice line (wrapped to two lines) for the shell's warnings. The numbers panel (frame, ticks, counts) is a
  developer's view and is off in normal play: F3 (or `--debug=1`) shows it together with the ground's 64 px grid
  (`RealmLayer.show_grid`); the field's edge line is always drawn.
- **Monster health bars** (27 Nov). Over a hurt monster, and over every elite, champion and boss, near the hero: a
  14 x 4 px bar (a 1 px dark rim round a 2 px red fill, the empty part dark red) just over the picture's head,
  gliding with it. No node and no GDScript per bar. `draw.rs` writes the bar into the tint's alpha (`with_bar`:
  exactly 1 for none, else 0.5 + b / 512 with b = ceil(health * 255 / max) in 1..255; an instance colour over 1 is
  not safe, so the bar is kept under it; `figures.gdshader` sets the figure's alpha back to 1) and copies the 16
  floats of each barred monster within 480 px (`BAR_RADIUS_PX`) of the view's centre, which is the hero, into a
  second buffer (`Frame.bar_buf`, `RealmLink.bar_buffer()`). `RealmBatch.fill_bars` puts it in the batch's own bar
  MultiMesh (double buffered like the figures), drawn after the figures by `figures_bar.gdshader`, which undoes the
  rank scale and the mirror so every bar is the same size and fills left to right, and hides it on a ghost. A boss
  keeps the big HUD bar as well. `--bars=0` hides the bars, `--bars=all` puts one on every drawn monster (the worst
  case, for benches). Why only near the hero: "Health bars" under "Proof and numbers".
- **Downed and raising.** A downed hero shows a red wash, "Struck down n" (seconds) over "An ally at your side can
  raise you" and the raise bar from the core's progress; every downed hero in view shows the 40 px raise circle with
  its seconds and progress (`FX_RAISE`), and the figure is faded.
- **The way in and the fall** (`FieldScreens`, drawn by the HUD). Until her hero arrives: a dark veil, a turning
  seven-pointed sigil, the field's name (the shell passes it as `entering_field`), a line of its lore and a tip that
  changes every 6 s with her own keys. When she falls (her own FALLEN event): "You have fallen", what she dropped
  ("312 COIN, 1,240 XP AND YOUR BAG"), where her gravestone lies ("620 PX NORTH-EAST OF HERE", or the field's name
  when she is elsewhere), how long she has to hold interact there, and whether she wakes at her waystone or the
  gate, for 8 s (`FALL_SHOW_S`), fading over the last one. `--fake=enter` and `--fake=fall` for screenshots.
- **Story encounters** (rules 6, section 6.7; `field/field_tale.gd`, `FieldTale`: the card is a Control on the HUD's
  layer, its statics are drawn by FieldWorld, FieldMini and FieldMap). The tales come from `RealmLink.world().tales`
  (six floats a tale), the words from `RealmLink.tale_words(row)` (the core's `TALE_ROWS`), the turns from the event
  rows (rank 28). Her tale is a candle on a stone ringed in its 72 px reach, a flame on both maps (held at the corner
  map's edge); met, a card at the foot of the screen shows its name, three lines, `[F] <first choice>` (dim for the
  2 s she reads) and `WALK AWAY: <second>`, with a bar that fills as she walks off; a trial shows STAND and its
  seconds; what came of it stays 7 s. `--fake=tale` stands her own met tale and another's beside her (screenshots).
- **THE BESET LANTERN** (rules 6, section 6.4; `field/field_lantern.gd`, `FieldLantern`, drawn by FieldWorld, the
  HUD's line by FieldHud, marks by FieldMini and FieldMap). The lantern is `RealmLink.world().lantern` (11 floats:
  x, y, state, seconds, health, its top, waves, Brother Moth's x, y, health and top), its turns the event rows (rank
  32). Within 2,000 px of it: a banner at each turn with Brother Moth's words in this field under it (`banner_sub`,
  broken into rows clear of the corner map, shown 5.5 s; the HUD's lantern line waits under it) and its sound. When
  it ends, `FieldWorld.lantern_after` keeps it on the ground 6 s (`FieldLantern.draw_after`). Every tick's events
  reach the game: the worker reads each applied tick's (`LockstepClient::apply_each`, `frame::event_rows`) and a
  frame the game never took hands its rows to the next, so a batch of late ticks loses no banner, sound or burst.
- **THE DESCENT** (rules 10, THE DESCENT; `field/field_descent.gd`, `FieldDescent`, drawn by FieldWorld, the HUD's
  line and floor clock by FieldHud). `RealmLink.world().descent`: in a field 3 floats (0, the stair's x, y); in its
  vault 19 (1, floor, phase, seconds, hoard, floors cleared, the three stones' boons, the heroes who took one as bits,
  the stones' x, y, THE WAY UP's x, y, the floor's level). Its turns are event rows (rank 33): a banner with the
  floor's name and a line of its story, a sound, and a word to her when she takes a boon. Interact on the stair sends
  her down (`Shell.go_descent`: `vault_open` row 6); a party-mate who steps down joins the same run.
- **The gravestone** (rules 7; `field/field_grave.gd`, `FieldGrave`, pure statics drawn by the others). Her own
  stone comes from `hero_view()` (`grave_left` ticks, 0 none; `grave_field`, `grave_x`, `grave_y` px; `grave_coin`,
  `grave_xp`; `grave_hold` ticks of interact held at it; `xp_carried` is the class XP she has not banked), other
  heroes' stones in view from `world().graves` (x, y px, seconds left; three floats a stone) and
  `world().graves_here` (false in a vault or a duel, where none can stand). `FieldWorld` draws them last, over the
  heart and the waystones: a pixel-art slab with a cross, a mound and moss, drawn at twice its pixels; her own has
  a candle, the 40 px ring of its reach, a gold arc while she holds interact, and her name and the countdown over
  it (two screen px a pixel at least; red under two minutes); another hero's is darker and bare. `FieldHud` has
  its box left of the corner map (the stone, the countdown, "620 NE" or the other field's name; it gives way to a
  notice, the gate's question, the fall's words and being struck down) and the prompt "HOLD F  TAKE BACK ALL YOU
  LEFT HERE" with the hold as a bar (it stands in the gate's question's place when both would show: Controls);
  `FieldMini` and `FieldMap` mark it (a pale headstone, held at the corner map's edge when it is farther; the field
  map, at any zoom, writes the countdown beside it, on its left where the square's edge would cut it, and has the
  key row YOUR GRAVE). Taking it back or losing it (her own GRAVE event) is a notice and a sound. `--fake=grave`
  puts a stone beside her for screenshots (`--fake=grave,map` with the field map open, `--fake=grave,gate` the
  gate's question with a stone standing off, `--fake=menu` the settings with FLEE picked).
- **Fishing and gathering** (15 Dec 2026, life.md): `FieldNodes` reads eleven numbers a node (the last five a
  fishing spot's line: phase, the reel's marker, zone, half width, catch bar). The HUD's line says PRESS AND HOLD
  at a vein, seam, nightshade or cairn, and at a fishing spot cast, wait, A BITE! (flashing, with `fish_bite` and
  spray round the plunged float) and HOLD TO LIFT with the reel's gauge beside the line; IT GOT AWAY and
  `line_slack` on a miss. `--fake=fish` (reeling) and `--fake=bite` put a fishing spot under her for screenshots.
- **The idle timeout:** `IdleWatch` (a layer over everything, the shell's child) sends HERE on her input, at most
  every 15 s, shows the gateway's 25-minute warning with its countdown until any input, and names the reason on the
  title when the connection is closed for idling.
- **The field:** the gate, the heart and its two rings (2,500 and 6,000 px), seven waystones with their 48 px banking
  circle, six war altars (`FieldWorld`, from the terrain).
- **The terrain on screen** (12 Dec 2026; until then the walls the core blocks on were not drawn at all): the ground
  shader reads two 512 x 512 textures of the terrain's cells (`RealmLink.terrain_textures`, rebuilt only when
  `world().terrain_hash` changes) smoothed and ragged by noise: rock with a lit top lip, deep water with a slow
  ripple, mire tinted green, roads in the field's second tile, the dark shaded. No extra draw call.
- **Floor stains** (13 Dec 2026; `FieldSplats`, `field/field_splats.gd`): a monster that dies in view leaves a splat
  on the ground, blood, ichor or ash by its kind (`ICHOR_KINDS`, `ASH_KINDS`; anything else bleeds), wider for a
  bigger monster and for an elite, a champion or a boss, with drops flung one way from it. It is stamped ONCE into
  one texture that is kept and never redrawn: a `SubViewport` that is never cleared (`CLEAR_MODE_NEVER`) and drawn
  into only on the frames with something new (`UPDATE_ONCE`), the frame's stamps as one batch of small quads added
  to what is there. Each colour channel is how much of one stuff lies on a spot (r blood, g ichor, b ash) and the
  ground's shader (`ground.gdshader`, `stained`) turns the amounts into pools: an edge that wanders with the tile's
  own grain and has a dark rim, the ground soaked where the stain is thin, a wet pool with a few glints where it is
  deep, drawn under the dark's shade, the water and the rock. So a battlefield painted by ten thousand deaths costs
  no draw call and no script per stain per frame. Memory is fixed: 2,048 x 2,048 texels (16 MB), 2 field px a texel,
  holding the 4,096 px square round the hero, more than a screen at the furthest zoom (8); the texture wraps (a
  spot's texel is its position modulo the span) and as she walks the strips that come into the square are wiped
  (`strips_between`), so nothing is copied or scrolled. Stains dry and fade: the texture is 4 x 4 squares and every
  0.1 s one of them, in turn, loses one step of 255, so the deepest pool is gone in 6.8 minutes and an ordinary one
  in about 3, from its rim inward. At most 256 stamps a frame (`MAX_QUADS`; a kill is 4 to 13): past it a death
  leaves its pool only, then nothing. The settings' STAINS switch (GAME tab) and `--splats=0` turn them off;
  `--fake=splats` stamps a fight's worth round her for screenshots. Cost: "Floor stains" under "Proof and numbers".
- **Monster attacks** (13 Dec 2026; `FieldCasts`, `field/field_casts.gd`, called by `FieldFx` for each row): the
  three spells of the casters (rules 4) are drawn from the core's state, one effect row a spell (`fx::SPELL`: stage
  plus 8 times the caster's kind, ticks left, ticks at the stage's start, a second point), so every stage shows
  whenever a client first sees it and nothing is kept on the client. **Acid**: a glob with drops strung behind it on
  an arc from the caster's mouth, its shadow on the ground, a ring where it will land with a second ring closing in;
  then a splash (a burst ring, drops thrown up) and a pool of lobes with bubbles that swell and pop, drying in its
  last second. **Bolt**: a dashed line from the caster with the band the bolt will sweep and a light gathering over
  the caster; the dashes close up and flash white just before it looses; the bolt is a bright head on a tail that
  thins to nothing with sparks behind; where it ends, a ring and six rays. **Rune**: a circle with twelve marks on
  its rim that light one by one (the clock of its charge), a triangle turning in it and a second one once it is half
  full, motes rising, a flicker in its last fifth; then spikes shoot up, a ring bursts out and the ground is left
  scorched a moment. Each caster kind has its own colour (`KIND_TINT`: bile for the pilgrim, sap for the bark wight,
  ember for the censor, violet for the void eye, blood for the priest...). The older attacks got the same care: a
  spitter's bolt is a drop with a tail in its field's colour, a lobber's throw comes down onto its circle from above
  while a ring closes in, a burster's circle swells and quickens (`fx::SHOT` now says which circle is a throw).
  **Boss warnings** (28 Dec 2026; before then a boss's blows were drawn nowhere): while a boss's slam or pull winds
  up round it, or its candles or mire over their marked heroes, `frame.rs` `boss_fx` sends an `fx::BOSS` row (shape,
  ticks gone of the warning, its real reach) and `FieldFx` draws the struck ground darkening, a disc filling to the
  reach, and the edge brightening and flickering in the last 30% (slam red, candles amber, mire green, pull violet with
  arrows in). A sweep's beams, a charge's lane and a closing wall (its door left open in pale green) are shown the
  same way while they wind up, and the beams and the wall also while they strike, turning and closing as they do
  (`a` carries the shape plus 16 x the band's width). `--fake=bosses` draws every one round her for screenshots.
  Warnings stay thin lines over the figures so a crowd never hides them; what lies on the ground (a pool's body, a
  rune's fill, a scorch) is drawn under them. Light is `FieldGlow` (`field/field_glow.gd`): soft dots listed while
  `FieldFx` draws and painted by a child with an additive blend, at most 600 a frame. A caster in its wind-up shows
  its attack strip (`draw.rs` `cast_pose`). A pool leaves an acid mark and an eruption a scorch on the floor
  (`FieldSplats.spells`). `--fake=casts` shows every attack at fixed moments round the hero (`FieldCasts.card`).
- **Hero attacks** (13 Dec 2026; `FieldArms`, `field/field_arms.gd`, called by `FieldFx`): each weapon and skill has
  its own look, so a glance says whose blow it was. In the core a hero's strike lands the tick it is made, so a
  flight is short and only for show: it never says when a blow lands. **Mage**: a fireball with a pale core and a
  tail of flame that cools to red, then a burst of fire the size of its blast (a flash, a ring that opens, embers).
  **Archer**: a slim shaft with a pale streak and green feathers that goes on a little through what it hits, with a
  small white star there. **VOLLEY**: its twelve arrows leave in a ripple, not as one. **PIN**: five heavy violet
  bolts, each ending in a ring that closes. **Knight**: a wide steel crescent sweeps the arc, over a faint fan that
  shows its reach. **Novice**: a quick thin slash, gone in under a fifth of a second. **Priest**: holy light opens as a
  ring with rays across its rim and motes rising in it (HOLY BURST the same, whiter and with more rays). The skills
  that are rings: NOVA a ragged ring of flame with a hotter one inside it, WHIRL two blades going round and SWEEP
  three, HAMMERFALL a heavy gold ring with cracks running out through the ground, FROST RING a ring set with spikes
  of ice. What falls from the sky (a drop): a mage's is a burning rock that comes down on a slant over its last twelve ticks onto a fire-coloured
  circle, any other a shaft of gold with a white blade sliding down it onto a gold circle; each bursts where it
  lands, a tick after its last row (the tick the core's strike lands). The bridge says which is which: a volley's
  bolt rows end in 1 + the skill's number (0 for a weapon's) and a drop's row carries the class of the hero whose it
  is. Each look lasts its own time (`FieldFx.life_of`: an arrow 0.3 s, a fireball 0.46 s, a dirk 0.17 s, a cleave
  0.3 s); a ring with no look of its own keeps the plain ring. Thin shapes are drawn with `draw_primitive`, never
  as a polygon (Godot's triangulation fails on a thin triangle far from the origin and prints an error).
  `--fake=arms` shows every look in turn round the hero (`FieldArms.card`).
- **The night kinds** (13 Dec 2026; rules 4): werewolf, ghost and vampire are full sprite sets from the 3D-to-sprite
  route (`tools/char3d` `build_monsters.sh`, kits `werewolf`, `vampire`, `ghost`; 8 walk, 8 attack, 4 hit and 8 death
  frames at the heroes' scale; frames 154 x 96, 106 x 79 and 92 x 58 px). The werewolf runs upright with a wolf's
  head, a mane down its back, a tail and claws; the vampire is pale in a black coat with a red-lined cloak and a high
  collar; the ghost is a hooded shroud with a dark face, reaching sleeves and a wisp for legs, and its death strip
  dissolves. **Seen through**: a sidecar's `"veil": 0.62` has `FieldArt` mark the entry and `RealmBatch.veils_of`
  tell the shader (`figures.gdshader` `veils`, at most 4 kinds): the figure is drawn at that alpha, shimmers, and
  about an eighth of the time nearly goes out for a ninth of a second, each figure in its own time (its bob seed and
  instance number). The ghost also hovers 7 px (its blob shadow under it). **Calls**: `RealmLink.night_seen()` counts
  each night kind drawn alive; `FieldSound.from_night` plays a howl, a moan or a hiss when a kind that was out of
  view comes into it (rests of 12, 10 and 8 s; `tools/sfx/sfx.py` `wolf_howl`, `ghost_moan`, `vampire_hiss`). The
  werewolf leaves blood on the floor, the ghost and the vampire ash; the vampire's bolt is blood red.
  `--fake=night` stands a pair of werewolves, three ghosts and a vampire by the hero (`FieldArt.night_card`).
- **Omens** (15 Dec 2026; `FieldCurses`, `field/field_curses.gd`). Curse shrines (`RealmLink.world().curses`, five
  floats a shrine) are black horned monoliths on a cracked red disc with a breathing red glow and their name over
  them; while a curse runs a pillar of red light stands on the shrine and its label counts down; asleep, dark. Beside a
  resting one the HUD says what pressing interact does. Top left, the HUD shows the Blood Moon's banner (`moon`,
  seconds left) and her own curse's countdown (`curse_left`), each with a bar. Under the moon `FieldAir` turns the
  sky crimson, the motes blood red and the rim dark red (`moon` uniform, eased in and out; the air is the WEATHER
  setting). Sounds: `blood_moon` (`tools/sfx/sfx.py`, a heartbeat under a low choir and a far bell) when it rises in
  her field or is told in town, `curse_wake` when she takes a curse. The realm's line is `Shell.MOON_LINE`
  (`WResp::Feat` kind 101). `--fake=moon`, `--fake=curse` and `--fake=shrine` for screenshots.
- **The bands and their missiles** (14 Dec 2026; `FieldVolleys`, `field/field_volleys.gd`, handed every spell row of
  stage 8 and up by `FieldCasts`; a row's fourth float is now stage + 32 x kind). Six kinds with full sprite sets
  from `tools/char3d` (`monsters.txt`, kits in `build_hero.py`, parts in `band_extras.py`: a skeleton's ribs and lit
  sockets, a brigand's mask, a reaver's weeds and spare axes, a sapper's goggles and bombs, a monk's wisps, a
  colossus's cracks of fire). Each missile warns and has its own shape, trail, colour (the caster's, `KIND_TINT`)
  and sound: an archer's draw is a taut dashed line with the arrow nocked at the string (`bow_draw`), arrows are
  shafts with steel heads, fletching and a streak (`arrow_loose`), one that misses sticks quivering in the ground
  (`arrow_thud`); a thrown axe spins on its arc to a marked spot with a cross on it (`axe_throw`) and stays bitten
  into the ground (`axe_land`); a bomb trails fuse smoke to a marked circle, lies with its ring quickening
  (`bomb_fuse`) and bursts in fire, smoke and thrown earth (`bomb_boom`, an ash mark on the floor); a monk's call is
  a ring of lights and two orbs gathering (`wisp_call`), its wisps pale lights with wavering tails and a dark eye;
  a fire line glows as a dashed strip with embers rising (`bomb_fuse`'s hiss) and then flames leap point by point
  (`fire_roar`). `--fake=volleys` shows every stage round the hero (`FieldVolleys.card`), `--fake=bands` stands the
  six kinds by her (`FieldVolleys.band_card`).
- **Bone shards and poison bolts** (15 Dec 2026; `FieldShards`, `field/field_shards.gd`, handed stages 20 and up by
  `FieldVolleys`). The bone wraith (a hooded wraith of bones, the peaks) and the plague doctor (beaked mask, wide
  hat, the marsh), sprites from `tools/char3d` as the other bands. A wraith's raise: shards rise off the ground and
  circle over its head, turning to face the fan while the fan's three ways are dashed lines and faint wedges on the
  ground (`shard_raise`); the shards spin end over end with a trail of bone dust (`shard_fling`) and break into
  splinters (the wraith's spark). A doctor's aim: a dripping dashed green line, beads sliding down it and a glob
  gathering at its hand (`poison_aim`); the bolt is a wobbling green glob with a dark heart, dripping (`poison_spit`);
  a hero it struck wears the venom: a green splash, then bubbles rising off her and a ring at her feet that swells
  on each bite (`poison_hiss` as it takes, again when a second bolt starts it over). `--fake=shards` shows both
  kinds and every stage round the hero (`FieldShards.band_card`, `FieldShards.card`).
- **Cursed chests** (`FieldWorld`, `world().chests`): shut, waking (its 420 px reach ring), spent; the HUD says how to
  wake one and counts the curse down.
- **The field map** (`FieldMap`, M, rebindable): the terrain a cell a pixel (`RealmLink.terrain_map`), the heart's
  rings, gate, waystones (hers bright), altars, shrines, chests by state and where she stands, with a key. The field
  goes on under it. `--map` opens it from the start (screenshots).
- **Tides and bosses.** "THE TIDE m:ss" top centre with a red border round the screen, the altars lit and their
  150 px rings while `Field::tide()` is on; "TIDE IN m:ss" otherwise; under it the boss box (its name in Jacquard12
  and its bar) from `world().boss`. See "Waiting for R2". In a vault or THE CLASS TRIAL (no tide there) the box is the
  run's own clock from `world().vault` ("THE TRIAL 2:41", the vault's time left; "LAST m:ss" in red through the
  overtime) with "THE WARDEN IN 0:19" (a vault's "A BOSS IN") under it until it rises, lit in its last 10 s.
  When a boss rises, big words open out across the top for 3 s ("The Trial Warden rises", red), and when it is
  slain, "... is slain" in gold (`FieldHud.show_banner`; the small face for a name too long to clear the corner map).
- **Low health** (28 Dec 2026): under 30% health the screen's edge reddens, deeper as it falls, pulsing like a
  heartbeat, faster under 15% (`FieldHud._draw_low_health`, `LOW_HP`, `LOW_HP_DIRE`).
- **Words that matter** (a level's number, "+1 POINT ONCE BANKED", a kill streak; `FieldFx.say(..., long)`) are drawn
  after the damage numbers on a dark plate, and when they come together they stack a line apart (`WORD_STACK_*`).
- **Sound hooks** (`FieldSound`): hit (own health fell), kill, skill, level, down, raise, potion, bank, bless (a shrine), tide, bad,
  each rate limited per hook (0.07 to 1 s), plus boss roar and death and the field portal. They play WAVs from
  `realm/client/audio/sfx/` (made by our own seeded generators `tools/sfx/sfx.py`, numpy only, and
  `tools/sfx/bfxr_sfx.mjs`, bfxr2; rerun them to change them; `audio/sfx/SOURCES.md` says which is which) through the `SfxBus` autoload (`audio/sfx.gd`): 24 voices, 1 to 3 plays per group per 100 ms, random
  variant and +-6% pitch; important sounds take the oldest voice. UI: click, panel open, bank chest, town bell. The casters' spells near her (within 420 px) each have a sound as a stage begins, read from the
  spell rows: a retch and a wet glob as acid is spat, a slap and a hiss as it lands, a whine that climbs while a bolt
  is aimed and a crack as it is loosed, a drone that swells while a rune fills and a deep blow as it erupts. Rites toll when posted, chant when begun and ring a
  choir chord when won; a cursed chest creaks and whispers when woken; a named rare's brass stab plays the first time
  it comes within 520 px. Each field plays its own piece (`Music.field_track`): the soundtrack is ten pieces written
  for the game and played from recordings of real instruments (violin, bass viol, bowed and plucked psaltery, folk
  harp, harpsichord, recorders, organ, hand drums), see `audio/music/src/README.md` and `audio/music/LICENCES.md`. Under
  it, each field and the town has its own 24 s ambience bed (`audio/ambience/amb_*.ogg`, made by
  `tools/sfx/ambience.py`: wind and creaking branches with crows in THE HANGED WOOD, drips and frogs in THE MOON MARSH,
  gusts on THE HERMIT'S PEAKS, a low hum and chains in THE TOWER, ash wind and a few faint embers at THE WORLD'S EDGE,
  crickets and one faint far bell on THE FOOL'S ROAD, the hearth's low glow with a soft pop now and then and the smith
  in town; the town's bed sits 4 dB under the others), looped by `Music.ambience`. The settings screen has
  four volumes: master, MUSIC, EFFECTS (the SfxBus) and AMBIENCE. Gathering: a pick's strike or a rustle as she
  begins a node, the item sound when it is gathered.
- **Feel** (`FieldFeel`, 14 Dec 2026). *Hit-stop*: a boss slain, an elite or a champion that credits her, her crit
  that kills, a blow on her of more than an eighth of her health, or twenty of her kills in one tick hold the
  figures still for 45 to 140 ms (they keep the place they were last shown at, she and the camera hers; the effects
  and the HUD run on; the game itself never stops). Rationed so a horde never freezes the screen: none within 0.5 s
  of the last, and a budget refilling at 0.05 s a second (0.2 s banked at most) pays for each; the settings' HIT
  PAUSE turns it off. *Damage numbers*: her own critical hits (the core lists each tick's crits, not state; the
  bridge adds 8 to the rank) are half as large again, hot yellow with a "!", flash white and hop higher; common
  monsters' plain numbers in one 24 px cell of a frame are summed, one landing within 0.18 s on a live number of
  its cell adds to it, and past 40 live numbers plain ones are left out (crits, kills, elites, champions and
  bosses always show). *Runs of sound*: kill_tick (kills near her), melee (her blows) and pickup (coin into her
  haul) climb a minor pentatonic a step each time they are heard within 0.8 to 1.2 s of the last, holding two
  octaves up, and start at the root after a pause. *Kill streak*: her credited kills with no gap over 2.5 s; at 25,
  50, 100, 250 ... a drum-and-brass call and "N KILL STREAK" over her. *Finds*: the gateway pushes `Found` (the best
  rarity of a tick's item drops for her, its slot, how many) and she hears it by rarity (UNCOMMON and RARE two
  chimes, EPIC and RELIC a gong under bells, PRISMATIC its own fanfare with a hit-stop) and reads it over her head.
  A boss rising shakes the screen. Tests: `tests/field_test.gd` `_feel`.
- **Horde sounds** (15 Dec 2026, `tools/sfx/bfxr_sfx.mjs`, `audio/sfx/SOURCES.md`). The bands' and casters' attacks,
  her crits and the level up are bfxr2 layers run through a low-pass, a soft saturation and a small stone room, dark
  and organic under the music: a bowstring thrum and a wooden knock for arrows, a turning blade and a damped chop for
  axes, a heave, a spitting fuse and a rolling blast for bombs, a breathy rise and a passing sigh for wisps, a
  whoomph along the ground and a low roar for fire lines, a hawk and a hissing slap for acid, a crunch for her crit
  (any damage row of the frame with rank +8, at most every 0.12 s), and a rising fifth on low reeds over a drum for a
  level. Every volley stage has its own sound now (the bomb toss, the wisp in flight and the fire line had none of
  their own). So a horde never stacks into noise: the monsters' attack groups (`Sfx.HORDE`) share at most 6 of the
  24 voices, take +-12% pitch instead of +-6%, keep their per-group window and per-hook rests, and an attack at the
  edge of its 420 px reach is 9 dB under one at her feet (`FieldSound.attack_gain`). Tests: `field_test` `_horde_sound`.
- **The bestiary** (`Bestiary`, `BestiaryPanel`; B in town and in the field, BEASTS under SHEET in town). Every kind
  she has slain, from the core's table (`RealmLink.kind_count`, `kind_info`: a kind added to the table is listed
  when she first slays one), with its picture (its art's first frame), how many she has slain, and pages that open
  at 1 (its home), 10 (its ways, from its behaviour bits and spell), 100 (its numbers) and 1000 (the old word on it:
  a line of its own in `Bestiary.LORE`, else its field's). Kept by the gateway (store schema 14, `Store::kills`):
  it counts every kill a `KillBatch` credits to her and writes them at each flush; the shell asks for them in town
  (`WorldWire.kills`) and the field client adds the kills that credit her (the event row's last int) on top.
  Tests: `tests/field_test.gd` `_bestiary`, `store/tests/ops.rs`, the gateway's `her_kills_are_kept_at_the_flush`.

## Controls

Arrows or WASD move; Space skill 1, E skill 2, R the ultimate (held); F interact (hold 3 s at a waystone); 4 5 6
potions; X calls her mount or gets her down (rules 6.10); 1 2 3 zoom 1 2 4, the mouse wheel and + - step through 1 2 3 4 6 8 (`ShellSettings.ZOOMS`; the zoom is kept for
the next outing); F3 the numbers; Esc opens the settings (the shell's own `SettingsPanel`, on a layer at half size:
tabs GAME, SOUND, KEYS, DISPLAY, and FLEE; the field does not wait). FLEE is dying where she stands (rules 7): its
button says "FLEE: DIE HERE, DROP ALL", two red lines over the buttons say the rest while the pointer or the keys are
on it ("FLEEING IS DYING WHERE YOU STAND: ALL YOU CARRY STAYS AT YOUR GRAVESTONE HERE." and "TAKE IT BACK WITHIN 15
MINUTES, OR IT IS GONE. THE GATE AND A WAYSTONE KEEP IT ALL."), and it asks twice ("PRESS AGAIN TO FLEE"; moving off
the button or pressing anything else takes the question back); in a vault or a duel it says what is lost there
instead ("FLEE: LOSE THIS RUN'S HAUL"). QUIT GAME in a field is fleeing too (a lost connection is a flee): there it
says so and asks twice as well ("PRESS AGAIN: QUIT"). M opens the field map: the
wheel and + - zoom it 1 2 4 8 (toward the pointer), a drag or Shift and the move keys slide it, a right click shows
the whole field again. The gate asks: a step south within 96 px of the gate (`GATE_GUARD_PX`; the core ends the
outing at 48) is not sent until she answers the HUD's "LEAVE THE FIELD BY THE GATE?" with the interact key, which is
taken only after she has stood outside that ring and 2 s have passed since she appeared (`RealmClient._gate_guard`:
the town's gates were on the plaza's south rim then, so "down" was often still held on the way in; the village's
gatehouse is in its north wall, so she now comes in holding "up", away from the field's gate, and the guard stays). The gate keeps all she
carries ("PRESS F  LEAVE, THE WHOLE HAUL KEPT"), but a gravestone of hers in the field stays behind on its clock: a
third line says so ("YOUR GRAVESTONE STAYS HERE: 14:05 LEFT", `FieldHud.gate_lines`), and within reach of her own
stone the gate neither asks nor takes a yes, because there the interact key takes back what she left
(`RealmClient.by_grave`). Flags: `--server`,
`--class=0..4`, `--race=0..3`, `--zoom=N` (to 32), `--bot`, `--window=WxH`, `--debug=0|1`, `--mute`, `--fake=tide,boss` (also `bosses`: every boss blow round her; `ride`: the bot stands, calls her mount and wanders in the saddle, for a server run with `--beasts`; `grave`, `fall`, `enter`, `menu`, `map`, `gate`, `bounty`, `splats`, `casts`, `arms`, `night`),
`--splats=0` (no floor stains), `--shots=DIR --secs=N [--zooms=1,2,4]`. The bot wanders, holds all three skills and drinks
HEALING DRAUGHT under half health. A corner map under the coin box (`FieldMini`, `--mini=0` hides it) shows the
terrain 4,800 px round her with the big map's marks near her; it hides while the big map (M) is open. Today's bounties
show under it (`FieldHud._draw_bounties`, short names in `BOUNTY_SHORT`; the shell asks for them at the gate and passes
every push on; `--fake=bounty` for shots); they fade to 30% for 3 s after a blow on her (`FieldHud.fighting`), so a
fight shows through, and are not shown in a vault. `--air=0` hides the field's air.

The stable (rules 6.10): `BeastArt` reads the core's rows (`RealmLink.stable_rows`) and the pictures
(`art/mount_*`, `art/pet_*`, made by `tools/char3d/beasts2d.py`: an eight-frame walk, a still, a pet's idle, and a
sidecar with the saddle's place a frame; the grey warg has a wolf's own body, `warg`: a deep ruffed chest, tucked waist,
long hocks, broad paws, a brush of a tail, a snarl, and it trots). Her own mount is drawn by `RealmLayer` over her lifted figure; the other
heroes' mounts and every pet by `FieldBeasts` from `RealmLink.beast_rows` (the bridge lifts a rider by
`set_ride_lifts`, the saddle less the race's hip). A pet follows on the client alone. `StablePanel` (the village's
stable, or the bag's STABLE button) lists every beast in its rarity's colour; the stable master sells the COMMON ones.

On foot, standing, her hero is drawn from her still (the idle pose the town uses), never the walk's first frame. Every
hero strip is cut with clear rows under the feet and its feet off its middle: her own figure (`RealmLayer`, HeroLooks'
`foot_pad`, `still_pad`, `walk_dx`, `still_dx`) and the other heroes (`HeroBatch.feet_of`, read by `figures_hero.gdshader`
from each strip's row) are moved by both, so feet stand on the shadow; a rider (the bridge marks her a walk of age 1) is
placed by the saddle alone. The field's ground (`FieldGround`) reaches `BEYOND_PX` past each edge: there `ground.gdshader`
draws rock, the same cliff top, face and shadow as the field's own walls, its line wandering in bays, fading into the dark
(no void at the map's edge).

The field's air (`FieldAir`, `field/field_air.gdshader`): one full-screen quad over the world and under the HUD, on
the game's 480 x 270 grid and tied to world positions. Each field has its own mist and motes (`FieldAir.FIELDS`): dust
on the road, fireflies in the wood, thick mist and spores in the marsh, snow on the peaks, violet sparks at the tower,
smoke and ash at the world's edge. The tide reddens it and deepens the vignette. No cost per monster; the WEATHER
setting turns it off.
Weather (`FieldAir.WEATHER`, 28 Dec 2026): rain falls in THE HANGED WOOD and, heavier, THE MOON MARSH (slanted one-pixel
streaks on the same grid); lightning flashes the whole sky pale every 22 to 80 s there and a dry red at THE WORLD'S
EDGE, its thunder (`thunder_1..2`) heard 0.5 to 2 s later. `--fake=storm` flashes every 4 s for screenshots.

Small touches (`FieldFlourish`, 28 Dec 2026), none with a cost per monster: an elite's, a champion's or a named rare's
soul leaves its body and rises (rationed with the kill bursts; `--fake=souls`); dust puffs at her feet each 9 px she
walks (rings on the water in THE MOON MARSH); the field's fires light the ground round them (bonfires, shrines,
waystones, rite candles, the altars during a tide; FieldWorld's own glow layer, added light); her heartbeat is heard
with the low-health edge's beat; a bell tolls far off every two to four minutes on the road, in the wood and on the
peaks.

Signs of life (`FieldLife`, 28 Dec 2026, round 4), none with a cost per monster:
- CROWS peck in flocks of 3 to 6 on open ground on THE FOOL'S ROAD, in THE HANGED WOOD and at THE WORLD'S EDGE (one
  200 px cell in 2 holds a flock; where is a hash of the cell, the same for everyone; never on rock, water, quiet or
  glade ground, read from the field map's picture, `FieldMap.cells`). She scatters a flock coming within 70 px: it
  flaps up and away from her for 2.2 s and is back 24 s later.
- A red PENNANT streams from a pole beside every waystone, rippling and snapping in gusts.
- BREATHING: standing on foot she breathes, her picture stretched up to 6% from her feet over 3.2 s (RealmLayer;
  2.2% until round 5, too little to see on her 15 px at the game's zoom).
- COINS FLY HOME: when she banks at a waystone, a coin for each 40 banked (3 to 20, 4 px) leaps from her in an arc into the
  stone and glints (FieldFx item 26, from her BANK event and `world().sites`; none at the gate).
- ECHOES OF THE FALLEN: over every gravestone in view a pale shape kneels, head bowed, fading in and out (4.5 s shown,
  3 s gone), motes rising from it.

Round 5, the world alive at the game's own zoom (28 Dec 2026; Curtis did not see round 4's touches in the shots, so
everything here was judged on 480 x 270 screenshots, not close up). All on the client: nothing on the wire, nothing
in the simulation, no cost per monster.
- THE HOUR (`FieldSky`): a shared clock from real UTC seconds, a day every 24 minutes, so every hero anywhere sees the
  same hour. Night (about 8 of the 24 minutes darker than half) lays a deep blue dark over the field (`FieldAir`, at
  most 54%; 62% until round 6), opened in warm stepped pools of light round every hero (140 px for her, 70 px for others), every fire,
  waystone, shrine, candle, lantern and bright spell (`FieldGlow.lit`, up to 24 a frame); fireflies drift and blink
  in the dark (none on the peaks or at the edge); stars lie in the brooks and ponds. Dawn is rose-gold, dusk an
  ember red. The town (`village_night.gdshader`) follows the same clock: its baked night by night, the picture as
  painted by day, its glow layer faded to a trace. The hour changes no rule (the night kinds keep their own beat).
  The dial in the field's top left corner (`FieldClock`) shows the sun or moon on its arc and "DUSK · RAIN".
- THE WEATHER (`FieldSky.weather`): each field's weather changes every 3.5 minutes (a hash of the field and the
  clock's slot, so everyone shares it), the next spell blowing in over 30 s: clear, rain (streaks, splash rings on
  the ground, pocked brooks), storm (heavier rain, wind, lightning and thunder: lightning now comes only in storms),
  fog banks, wind (leaves and air streaks blowing past, meadow grass combed in waves, reeds bent), snow (the peaks;
  also wind-driven), ash with glowing embers (THE WORLD'S EDGE). Odds by field in `FieldSky.ODDS`.
- BROOKS (`FieldBrook`, ground.gdshader `brook`): shallow streams wind across every field but THE WORLD'S EDGE along
  the middle line of a two-scale value noise, 7 to 15 px either side, deep in the middle, with a current that slides
  downstream (a two-phase flow map), glints riding it, broken foam on the banks, a wet ragged bank (ice on the
  peaks), and a shallow ford where one crosses a road. Drawn only: heroes and monsters wade through. The noise is a
  32-bit hash both GDScript and the shader compute, so animals sit on the drawn banks. Ponds lap at their shores.
- WILD LIFE (`FieldWild`, two copies: under the figures and over them): frogs on the banks that croak (the throat
  swells) and hop, and leap into the water with a splash when anyone comes within 44 px (back 16 s later); reed clumps swaying with
  the wind (straw on the peaks); lily pads, some in flower; fish that jump with a ring at each end; rabbits (white
  hares on the peaks) that nibble and bolt from anyone within 45 px; deer that graze and bound away from anyone
  within 90 px; sparrow flocks that burst up; a flock crossing the sky every 14 s with its shadow on the ground; bats at dusk. Where each lives is
  a hash of its 64 px cell (looked at once and kept); fright reads a 24 px grid of heroes and monsters rebuilt every
  0.15 s.
- Dev and filming: `--hour=H`, `--day-s=N` (a day N s long), `--weather=rain|storm|fog|wind|snow|ash|clear`,
  `--look=dx,dy` (the camera this far from her); the town reads `--hour` too, and HH_HOUR / HH_DAY_S from the
  environment. Tests: `tests/field_test.gd` `_round5`.

Round 6, the world you can hear (28-29 Dec 2026; checked on a 70 s film with the game's own sound, recorded by the
movie writer with server and client slowed together by libfaketime):
- NATURE SOUNDS (`FieldNature`, files `audio/nature/*.ogg`, all made by `tools/sfx/nature.py` from noise and
  oscillators: no outside recordings, so no licence to check). Loops faded in over about 2 s by the hour, the weather
  and where she stands: light rain, a downpour in a storm (thunder stays `FieldSound`'s and comes only with a storm's
  lightning), wind, a babbling brook placed at the nearest brook point (looked for on rings round her every 0.25 s, so
  it swells and pans as she walks to the water, partly drowned by a downpour), and crickets from dusk (not in rain,
  snow or ash). Calls from a place on the ground, so they pan: a frog croaks when one on screen swells its throat (a
  share by the hour: some by day, most at dusk and night, all in rain; at most 1.6 a second; 15% the big frog's low
  croak), a plop when a frog leaps or a fish falls back, songbirds by day (a dawn chorus 3.5 times as busy, hushed by
  rain and gales, fewer in the marsh and peaks, none at the edge), an owl at night. Everything drops to 45% while she
  fights; five voices for calls, a call with no free voice is dropped. Levels (`FieldNature.LOOPS`, `CALLS`) sit
  under the AMBIENCE volume: a night storm alone measured about 11 dB under the whole mix. The hearth's and the
  edge's ember crackle are half as loud, rarer and duller (`tools/sfx/ambience.py`).
- BROOKS ON THE MAPS (`FieldMap.brook_mask`, `paint_brooks`): the brook lines are found once per field on a worker
  thread (the noise on a 256 x 256 grid, about half a second on a slow CPU) and painted into the terrain picture in
  each field's water colour (never over walls), so the big map and the corner map show the streams.
- DEER ON THE CORNER MAP (`FieldWild.deer_near`, `FieldMini.deer`): fawn dots for the deer grazing within 1 500 px,
  looked for four times a second, a deer gone while it runs from someone; new cells worked out 40 at most a time.
- NIGHT READS BETTER: the night dark at most 54% (was 62%) and her own lamp 140 px (was 110), so monsters coming
  out of the dark show before they reach her.
- WORDS UNDER THE HUD: plated words (a level, its point, a kill streak) stacking up over her are moved down together
  so the top one never goes under the hour dial or the tide box (`FieldFx.plate_drop`, `WORD_TOP_PX`).
- A bot run's `stats.json` now lists `nature_played` and `nature_gains`. Tests: `tests/field_test.gd` `_nature`.

## The API between the module and GDScript

`RealmLink`: `connect_to_host`, `close`, `poll`, `send_input(direction, buttons)` (buttons: 1 skill 1, 2 skill 2, 4
ultimate, 8 interact, 16 32 64 potion slots 1 to 3), `set_view(rect)`, `hero_view()` (a Dictionary), `monster_buffer`,
`player_buffer`, `fx_rows`, `event_rows`, `world()`, counters, and static lookups (`kind_info`, `skill_info`,
`potion_name`, `class_name`). The old `monsters_in` and `players_in` plain reads are gone from the module
(they remain as test helpers in `draw.rs`). All of it reads the server's `client.rs` through `LockstepClient`'s public
functions only (`hello`, `receive`, `apply`, `input`, `field`, `hero`, `hero_player`, `predictor`, `stats`).

### For the merge with W1 (the two-byte input)

The only place that knows the wire is `worker::wire_byte(input: u16) -> u8`, used once in `worker.rs`. Today it keeps
the direction and skill 1 (bit 7) and drops skill 2, the ultimate, interact and the potions, so those keys are
sent and predicted by nothing yet. When `LockstepClient::input` takes the two bytes, `wire_byte` is replaced by passing
`realm_core::input(b0, b1)`'s bytes through; `core_input` in `lib.rs` already builds exactly the core's two-byte
input from the GDScript form, with a test.

### Waiting for R2 (tides and bosses)

The core today has `Field::tide() -> bool` and no boss. The client draws the tide from it, with a clock counted from
the field's tick by the contract's numbers (a tide every 30 minutes, lasting 5: `TIDE_EVERY_TICKS`, `TIDE_LEN_TICKS` in
`field_hud.gd`), and the six altars always, lit during a tide. When R2 adds its events or state: add the variants to
`event_row` in `frame.rs` (it has a wildcard arm so a new variant compiles), put the tide clock, the lit altars and the
boss (`name`, `health`, `max_health`, position) into `World` and the dictionary in `lib.rs`, and delete the two clock
constants. `FieldHud` already draws a boss bar from `world["boss"]` and the altars from `FieldWorld.tide`;
`--fake=tide,boss` shows them for screenshots.

## Proof and numbers

Health bars (`tests/bars_bench.gd`, 11 Dec 2026, the software renderer llvmpipe under Xvfb on a shared 4-core
machine, 20,000 monsters in a zoom-16 view, 30% of them hurt), two runs, the whole process's CPU a frame:

| mode | bars drawn | run 1 (30 frames a turn) | run 2 (10 frames a turn) |
|---|---|---|---|
| off | 0 | 112.2 ms | 112.7 ms |
| near (the game) | 139 | 123.1 ms, +9.7% | 113.7 ms, +0.9% |
| pass (the bar pass over all 20,000, bars on the hurt) | the hurt 30% | 129.9 ms, +15.7% | 121.0 ms, +7.4% |
| every (the worst case) | 20,000 | 142.9 ms, +27.3% | 123.3 ms, +9.5% |

The machine was busy with other jobs (load 15 to 19 on 4 cores), which is the spread between the runs; no graphics
card has measured it yet. All 20,000 monsters are drawn in every mode.
The bar pass holds only the barred monsters within 480 px of the hero, so its cost follows that handful and not the
horde: the monster count stays as it was.

Floor stains (`tests/splat_bench.gd`, 13 Dec 2026, the software renderer llvmpipe under Xvfb on the shared 4-core
machine, 1440 x 810): the field's real ground and shader, 20,000 monsters drawn in one zoom-8 screen, three modes
taking turns (medians): `off` the ground reads no stain texture, `idle` it reads one holding 600 old deaths, `kills`
100 monsters die every tick (2,000 a second) and each is stamped. The whole process's CPU a frame, three runs:

| run | off | idle | kills |
|---|---|---|---|
| 1 | 395.6 ms | 418.8 ms, +5.9% | 417.8 ms, +5.6% |
| 2 | 387.3 ms | 408.3 ms, +5.4% | 414.1 ms, +6.9% |
| 3 (machine busy, load 7) | 382.3 ms | 410.8 ms, +7.5% | 412.5 ms, +7.9% |

All 20,000 monsters are drawn in every mode. The cost is the ground shader's one more texture read a screen pixel
(about 5 to 8% of a software-rendered frame, the same whether or not anything dies); stamping 2,000 deaths a second
is within the noise of the runs (at these 7 frames a second a frame holds 250 deaths, four times the 256-stamp cap,
so `dropped` counts most of them: at 60 frames a second none would be). No graphics card has measured it; there the
read is one sample of a 16 MB texture a pixel. `tests/splat_bench.gd -- --check` proves the texture on the renderer
it runs on (a stamp is kept, the next adds to it, a fade turn takes one step, a strip that comes into the square is
wiped and nothing else is) and `realm/check_client.sh` runs it: `stains=ok` in its line.

The ground (`field/field_ground.gd`, `field/ground.gdshader`): each field has two seamless 512 px tiles in
`realm/client/ground/`, two texture px to a field px: `a` its common ground and `b` the ground that shows in
patches (road: earth with pebbles, cobbles; wood: leaf litter, moss; marsh: mud with reeds, standing water; peaks:
snow, bare rock; tower: flagstones, broken paving; edge: ash plates, plates with embers in the cracks). The
shader repeats both and picks between them with a soft map sampled at periods of 1291 and 433 px, shades all of it
with another of 1777 px, so no repeat shows, and gives the patches a ragged, dark-rimmed border; zoomed out
past one screen px per field px the tiles fade toward their mean colours so they do not shimmer. The pictures are
made by `tools/ground/ground.py OUT_DIR` from seeded noise alone (numpy and Pillow; no model and no outside art,
so nothing to license): the same seeds give the same files. Walls have height: the wall cells lifted north make a lit
top with a 6 px lip, the 18 px under it a darker face with vertical grain, and the ground south of a wall takes a
12 px cast shadow. The field number comes from `RealmLink.world().field`.

`realm/check_client.sh` prints `REALM_CLIENT ok field_test_checks=112 shots: zoom 1/2/4 ... | server 300x8000
direct: hashes passed=20 failed=0 ... | relay 5% loss 80+-20 ms: hashes passed=20 failed=0 ...`. Screenshots at zoom
1, 2 and 4 (software rendering, Mesa llvmpipe in xvfb, 1440 x 810): `/home/claude/c1_shots` (an archer, `--fake=tide,boss`).
Frames, software rendering on the 4-core build machine at a load of about 3.5 (other jobs running), 1440 x 810:

| setup | zoom | monsters drawn | frame mean / p99 ms | worker ms a tick |
|---|---|---|---|---|
| 300 bots, 8,000 monsters | 1, 2, 4 | 80 to 980 | 55 / 104 to 118 | 4 to 11 |
| 1,000 bots, 20,000 monsters, rally 0.3 | 8 | 5,300 | 102 / 145 | 8 |
| the same | 16 | 8,500 | 104 / 145 | 8 |
| 1,200 bots, 25,000 monsters, rally 0.5 (the `frames` job) | 16 | 13,500 | 132 / 150 | 9 |

Zooms 6 and 8 (12 Dec 2026, the same software renderer, 1,000 bots, 20,000 monsters, rally 0.3, 5 s a zoom, other
jobs running): zoom 4 2,624 monsters drawn, 132 ms mean, 427 ms of CPU a frame; zoom 6 4,003, 133 ms, 436 ms; zoom 8
5,607, 133 ms, 455 ms (p99 150 ms at every zoom, zoom 2 included). Zoom 8 costs about 7% more CPU a frame than zoom 4
here; no graphics card has measured it.

Almost all of the frame is the software rasteriser filling figures (the script is under 1 ms); on a card the frame
is the card's. Curtis's number comes from the Windows export and the stations' `frames` job.

## Stations, export and CI

- `tools/station/station.sh frames` builds the server and the module, starts a server (1,200 bots, 25,000 monsters,
  rally 0.5), runs the client as the bot at zoom 16 for 60 s (`STATION_FRAMES_SECS`, `STATION_FRAMES_ZOOM`) and prints
  one line: `JOB frames INFO zooms=16 mean_ms=.. p99_ms=.. monsters_drawn=.. renderer=".."`. It uses `xvfb-run` when
  there is no display. INFO unless a limit is set (`--p95=<ms>` in `roles.txt` or `STATION_FRAME_P99_MS`, applied to
  the 99th percentile). It runs when a merge touched `realm/`. This replaces the old `frames` job, which tested Four of
  Wands (stopped). `roles.txt`: `msi: realm frames deep`, `laptop: realm frames deep`, `heatherspc: realm frames deep`
  (record only); `deep` and `--watch` are untouched.
- `realm/client/export_presets.cfg` is a "Windows Desktop" preset (x86_64, pck embedded, `tests/*` left out). The
  `client-windows` job in `.github/workflows/realm.yml` takes the `realm-godot-windows` artifact (the module's dll),
  downloads Godot 4.7.2 and its Windows templates, imports, exports and uploads `realm-client-windows`
  (`HordeAndHearth.exe`, the console wrapper, and `realm_godot.dll`). Run `HordeAndHearth.exe --server=<host>:7777
  --zoom=16` for the frame rate with a full screen; add `--shots=DIR --secs=60 --zooms=16` for the numbers.
  Verified here up to the export packing the game (the Windows dll cannot be built on this machine, so the full export
  is first exercised by CI).
- The "Linux" preset is the same for Linux (no console wrapper). The `client-linux` job takes the module the `linux`
  job built (`realm-godot-linux-<ver>`), exports with the Linux templates, starts each export headless (the module's
  `Initialize godot-rust` line must be there) and uploads `realm-client-linux-<ver>` and `realm-playtest-linux-<ver>`,
  one `.tar.gz` each (`realm/README.md`, "Linux builds").

## Open questions

1. Wire: until W1's two-byte input lands, skill 2, the ultimate, interact (banking) and potions are not
   sent. The HUD shows them and the keys are mapped.
2. Tide and boss: the clock and the lit altars are placeholders (above).
3. Events lost in a catch-up batch (above): if a stall must still show every kill, `LockstepClient::apply` would need
   a per-tick callback; that is W1's file.
4. Frame numbers on real cards are not measured yet (the Windows export and the stations do that).
5. Draw order: figures are sorted by y per batch; monsters (layer 1) are always under players (layer 2), so a hero
   walking "behind" a monster is still drawn over it.
6. Stand-ins are flat; the 34 kinds' pictures and the 2 hero slots arrive as files named as above.
