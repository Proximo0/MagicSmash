# char3d: heroes from rigged 3D bodies, rendered to game-size sprites

Route approved by Curtis on 23 Nov 2026. Motion and anatomy are right by construction: one skeleton, one set of
animations, every hero is the same body dressed differently.

1. **Body** (`make_body.py`, `mpfb_ext.py`): MPFB2 (code GPL, assets CC0) makes a body per race on a station PC:
   queue job `script=charbody race=<race>`, result `work/<id>/art/<machine>-<race>.glb` on `station-results`.
2. **Dress, animate, render** (`build_hero.py`, `retarget.py`): colours the body by region, cuts armour shells from the
   body by bone weights, hangs simple pieces (helm, pauldrons, boots, hood, cape) on bones, copies poses and weapons
   from the KayKit Adventurers pack (CC0, github.com/KayKit-Game-Assets), renders each frame plus a material-ID pass
   with Cycles on the CPU. A kit in `KITS` is a class; `RACE` sets skin colour and the race's head feature.
3. **Shrink** (`post.py`): 4x4 blocks take the majority material and one of its three flat tones, a dark pixel where
   two materials meet, a 1 px outline. Output: one strip per action (144 px frames, a human is about 56 px tall), a
   json and a 6x sheet.

`build_all.sh <bodies> <KayKit gltf dir> <out>` runs every line of `classes.txt` (kit, pack file, actions) for each
race. About 20 s a hero on a cloud CPU. Never name a script `inspect.py` next to bpy.

Before showing or importing: zoom in and count arms, hands, legs and feet in every strip.

**Import into the game**: `python3 tools/char3d/import_sprites.py heroes|monsters <source dir> realm/client/art`
(`import_heroes.py <dir> <art>` still works) crops every frame of a character with one shared box (symmetric about the
body centre, bottom edge 1 px under the feet, no resampling) and writes `<key>_walk|atk|hit|die.png`, a still and
`_walk.json` (frame counts, 12 fps, scale 0.4667). Heroes are `hero_<race>_<class>`; monsters `enemy_<name>` from
`enemy_<name>_<action>.png` (walk = any `walking_*`, death = any `death_*`, attack = the remaining action). Keys in
`art/locked.txt` are skipped. Godot makes the `.import` files the first time the editor opens the folder.

## Looks: heroes as bodies, heads and cloaks (`build_looks.sh`)

Since 13 Dec 2026 a hero is not one sprite set but parts the game puts together by her look (Curtis: "no marks, you
differentiate between classes/races of the same type with cosmetics"; `docs/realm/client.md`, "Heroes in their
looks"). The heroes' files in `realm/client/art` are made by this route only; `import_sprites.py heroes` is the old one.

1. `build_looks.sh bodies <bodies dir> <KayKit gltf dir> <raw root> [race ...]`: every race x class of
   `looks_classes.txt` (kit, pack, actions) through `build_hero.py` with `PARTS=body`: the outfit and the weapons
   with the head cut off and capped and no cloak, three passes a frame (colour, material ids, and which body pixels
   the head hides), and `anchors.json`: where the head and the chest are in every frame and how each is turned.
   About 50 s a hero on two cores.
1b. `build_looks.sh emotes ...` (13 Dec 2026): the town's eight emotes (`EMOTE_ACTS`: wave, bow, cheer, dance, laugh,
   kneel, salute, weep) for every race x class into `emote_<race>_<class>`, bodies as in 1; `build_hero.py`'s
   `EMOTES` bends bones and aims limbs frame by frame over the pack's Idle, Cheer, Jump and Sit clips. Their frame
   counts are the core's (`realm_core::emote::EMOTES`). Run `tiles` after it: the emotes turn heads the walk never did.
2. `build_looks.sh tiles ...`: `looks_post.py buckets` groups every frame's head turn and chest turn into a few
   buckets (13 and 15 degrees apart; `buckets.json` only ever grows), then `PARTS=heads` renders, per race, the bare
   head in each bucket with each hair, each face (`look_parts.py`) and each class's headgear as its own picture, and
   `PARTS=cloaks` each cloak in each chest bucket.
3. `build_looks.sh import <raw root> realm/client/art`: `looks_post.py import` shrinks 4x4 as `post.py` does but to
   index pictures (red a palette row, green a tone, blue a seam bit and a head-goes-over bit), crops every strip to
   its own box, writes `hero_<race>_<class>_<strip>.png`, the still, `_walk.json` (with `look`: six ints a frame),
   `hero_<race>_parts.png`, `hero_<race>_cloaks.png`, `hero_palette.png` and `hero_looks.json`.

- **Colours** live in `looks_palette.py` (skins by race, hair colours, dyes) and `hero_palette.json` (the fixed
  materials' rows, kept so a row never moves once the game has it). A kit's `dye=dict(a=[...], b=[...])` names the
  materials that take the player's first and second colour; skin and hair materials are found by name.
- **A new hair, face or cloak**: a prim in `look_parts.py`, its name in the list there and one more in the core's
  table (`realm/core/src/looks.rs` `HAIRS`, `FACES`, `CLOAKS`), then remove the `heads_*` (or `cloaks_*`) folders
  and run `tiles` and `import`. A new dye or hair colour is a row in `looks_palette.py` and the core's count.
- **A new class or race**: a kit in `build_hero.py` and a line in `looks_classes.txt` (a body `<race>.glb` for a
  race), `bodies` for the new folders, then `tiles` (after removing the tile folders if `buckets.json` grew) and
  `import`. `GEAR_HIDES` in the core says whether its headgear hides the hair (1), the face (2) or both.
- Read the pictures back after importing: `looks_post.py sheet realm/client/art <out.png> human:knight:all
  orc:mage:atk:hair=3,face=2,cloak=1` composes the named heroes' strips as the game does. Count arms, hands, legs
  and feet, and check that no head floats.

## Gear layers: what she wears shows on her (`gear_build.sh`, 29 Dec 2026)

Curtis asked for "better weapons, armor types that show on the character". A hero with gear layers is drawn as her body
alone (her race's body in her class's base colours and her shield; no outfit, no weapon), then the layer of the armour
set she wears, then the layer of her weapon, each rendered with the same poses and frames as the body and the body as a
holdout (`gear_layers.py`), so they fit her in every frame. Sets (`gear_sets.py`): 0 her class's own outfit, then
CLOTH (hooded robe, mantle, cuffs), LEATHER (jerkin, bracers, collar, hood), MAIL (hauberk, surcoat and skirt in her
first colour, kettle hat), PLATE (plate, big pauldrons, knee cops, great helm). The helm is the head tile of a class that
has it (`realm_core::wears::SET_HELM_CLASS`). Weapons: each class's grip list (`gear_sets.py ARMS`, the core's
`CLASS_ARMS`), the first its kit's own.

1. `PY=<python with bpy> gear_build.sh render <bodies dir> <KayKit Characters/gltf dir> <raw root> [race ...]`: per race x
   class, `gbase_*` (LAYER=base), `gset_*_<k>` (LAYER=set, SET=...), `gwpn_*_<j>` (LAYER=weapon, WEAPON=...). About 10
   minutes a hero on two busy cloud cores at SAMPLES=8 (the 4 x 4 shrink averages the noise away). Bodies: the
   `station-results` glbs (`render.sh` getbody), the halfling's from `reshape_body.py`.
2. `gear_build.sh import <raw root> realm/client/art`: `gear_post.py` shrinks them, finds where her strips already in the
   game sit by laying her own look (base + set 0 + weapon 0) on them (it must agree with 90% of the strip's pixels;
   0.997 and up when the bodies are the ones the strips were made from), writes her body alone over the strips and
   `hero_<race>_<class>_gear.png` + `.json`. Head and cloak marks, frame sizes and feet stay as they were.
3. Look: `looks_post.py sheet <art> out.png human:knight:walk:set=4,arm=2,worn=3` (set 0..4, arm the weapon layer, worn
   the armour tier's finish). Count arms, hands, legs and feet.
- Run the import on the strips as they were made (git's): it writes her body alone over them, so a second run on its
  own output no longer fits (or fits wrongly). Copy them out of git first when redoing a hero.
- Her strips are cut to her own weapon's reach and keep their size, so a longer kind would be cut off at the frame:
  the import prints `clipped <hero> <strip> <frame> <layer>: <n> px past the frame`; hold that kind smaller for that
  class in `gear_sets.py ARM_FIT` and render the layer again (delete its `gwpn_*` dir). Nothing may be printed.
- The emote strips keep her class's outfit and weapon baked in until they are rendered with layers (`EMOTES=1`).
- A hero without a gear picture is drawn as before; the game decides per hero.

## Monsters (monsters.txt)

`build_monsters.sh <human body glb> <KayKit Characters/gltf dir> <out dir> <name> [name ...]` renders the named rows
of `monsters.txt` (name, KayKit pack, actions, env) at the heroes' size and shrinks them (`post.py`, flipped to face
right), then `python3 tools/char3d/import_sprites.py monsters <out dir>/strips realm/client/art`. `PY=<python>`
names the interpreter that has bpy. About a minute a monster on two cloud CPU cores.
- An action `Walking_R=Running_A:8` renders the pack's clip `Running_A` and writes it out as `Walking_R` (the importer
  takes any `walking_*` as the walk and any `death_*` as the death), so a kit can run, or float on an idle.
- env `DISSOLVE=<action>`: `dissolve.py` rewrites that strip so each frame loses more of its pixels in small clumps
  and drifts up, the last frame empty (a ghost has no body to fall).
- The night kinds (13 Dec 2026) are kits of `build_hero.py` with the parts of `night_extras.py` (exec'd inside it as
  `boss_extras.py` is): `werewolf` (fur skin, `wolfhead`, `mane`, `wolftail`, `tufts`, `claws`; runs on `Running_A`),
  `vampire` (pale skin, `hair`, `vampface`, a high `collar` and a `cloak` lined red, `claws`), `ghost` (`ghosthood`,
  `shroud`, `sleeves`, `ghosttail`, no legs, its cloth a little lit from within (`glow`); floats on `Unarmed_Idle`
  and dissolves). The importer's `HOVER` lifts the ghost off the ground and `VEIL` has the client draw it seen
  through and flickering (`figures.gdshader` `veils`).
- The human body is `work/<id>/art/<machine>-human.glb` on the `station-results` branch; the pack is the KayKit
  Adventurers `Characters/gltf` folder (CC0).

## Field and act bosses (bosses.txt)

`build_bosses.sh <human body glb> <KayKit adventurers gltf dir> <out dir> [name ...]` renders every line of `bosses.txt`
(name, pack, actions, env) at 2.2x the monsters' pixels (RES = 276 x ORTHO, a multiple of 4), then
`python3 tools/char3d/import_sprites.py monsters <out dir>/strips realm/client/art`. Three ways to build one:
- pack `-`: a plan of `build_beast.py` (`tree`, `chandelier`, `ghost`, `rider`), all shapes moved by code;
- a KayKit adventurers pack name: the human body in a `build_hero.py` kit (`boss_*`), re-posed from the pack's clips;
- `skel:Skeleton_Warrior` (set `SKELS` to the KayKit Skeletons `Characters/gltf` dir): `build_skel.py`, the skeleton's own rig and
  clips. It is a big-skulled chibi and reads cute: no boss uses it any more.
- Robed tall figures (`boss_bone_regent`, `boss_archlich`): the human body in a `build_hero.py` kit with the parts of
  `boss_extras.py` (exec'd inside build_hero: `skull`, `ribs`, `mantle`, `mitre`, `phylactery`, held `sceptre` and `lichstaff`
  meshes). Kit keys `nolegs` (no legs under the robe), `float` (m, lifted, not in Death), `bulk` values may be a per-axis tuple.
  View: bone regent YAW=-15 (the skull face shows; at -70 the head is a tube in profile).
The rider plan's horse is built by `build_beast.py` itself (no downloaded model; Quaternius's licence also bars their files from a public repo):
four legs of three bones each (upper, lower, pastern+hoof) joined end to end, angles solved per frame by two-bone IK from where the hoof must be,
diagonal-pair trot (fl+br, fr+bl, 58% stance) so a planted hoof is exactly on the ground; ribs, skull face, teeth, barding scraps, rider seated on the body.
`boss_death_the_pale_rider` is not in `bosses.txt` yet (add `boss_death_the_pale_rider - Idle:4,Walking_A:8,Attack:8,Hit_A:4,Death_A:8 ...` once its framing is chosen).
A rooted boss lists `Idle` and `Walking_A` (a sway) and no legs move; its walk strip is the sway. `review_bosses.py` makes the contact sheets.

## Home furniture and plaques (`home_models.py`)
One 3D model per piece in the town_models style, rendered by `build_town.py` (same camera and pixel density as the town
pictures; each model is shrunk by `SCALE` so it stands right beside a hero). Files: `realm/client/art/ui_home_<name>.png`,
`<name>` = the furniture's name lower-cased, spaces to `_`, no `'` (`home_chair`, `home_saints_screen` ...), and
`home_plaque_0..7` by boss. Rebuild: `HOME=1 python3 -I build_town.py -- <scratch dir> realm/client/art [home_chair ...]`
(bpy as a python module; about 3 s a picture). Contact sheet at 2x on the house floor with a hero: `home_sheet.py <art> <png>`.
The client (`HomeDraw.draw_thing` / `thing_picture`, `HomeMap.thing_art`) uses a file when it exists and the flat stand-in
when it does not; pictured things are drawn in the town's depth order (rugs under everything).
Each piece also has a side picture, `ui_home_<name>_side.png` (the model turned a quarter; id `home_<name>_side`), which the
client uses for turns 1 and 3 (mirrored for 3). `WORKBENCH` and `TROPHY WALL` are pieces 24 and 25.

## Field ground props (`prop_models.py`)
Twelve dead-gothic ground props (3 dead trees, 2 rocks, gravestone, grave cross, broken pillar, broken wall, bone pile, thorn bush,
stump) in the field sites' style and pixel scale: ids `field_prop_<kind>`, written as `art/field_prop_<kind>.png`. Render on a
station with `script=render set=props` (or `PROPS=1 python3 -I build_town.py -- <scratch> <art dir> [id ...]`). The client
(`field/field_props.gd`) scatters them by a field-and-cell hash, off the sites and rings, and draws nothing for a kind without a file.

## The first town's village (`village_models.py`) and the title screen
Fifty-seven pictures of a tight medieval village (the great hall with its open front and hearth, gatehouse, palisade,
bank, post, market, smithy, merchants' wagon, trade table, trainer's shed, jeweller's cottage, old tower, the doors
to the other places as roofed arches, cottages, a stable, a well, lamps, carts, barrels, a boat, trees, sheep, hens, a
duck, a cat): one model each, face-on (turn 0), standing on the game's own ground (no slab), fieldstone, dark oak,
plaster, thatch and shingle, nothing occult. Files: `realm/client/art/ui_village_<id>.png` and, beside each,
`ui_village_<id>.json` (the picture's size, the pixel its ground point falls on, and its anchors: lit windows, lanterns,
fires, chimney tops, the door), which `tools/town/bake.py` reads to place the picture and to light the night.
Rebuild: `VILLAGE=1 python3 -I build_town.py -- <scratch dir> realm/client/art [id ...]` (bpy as a python module; env
`SAMPLES` 48, `THREADS`), then bake the town again: `python3 -I tools/town/bake.py realm/client/art realm/client/town`.
`board` is two pictures: without `VILLAGE` it is the street's board (`town_models.py`, `ui_town_board.png`).
The title screen's village is the same models built smaller into scratch folders (`SCALE=0.7` and `SCALE=0.55`; every
line is still one px wide) and composed into layers by `tools/town/title.py` (its first lines give the two commands).
`tools/town/plan.py` is the village's plan (the one place a building, lane, light or creature is moved); the bake's
optional third argument is a picture of the whole village as the client lights it at night.

## The rooms (`room_models.py`)
The tavern, guild hall, training yard and house interiors: back walls (`tavern_back`, `hall_back`, `house_back`, about 4 min
each), the bar and its shelves, tables and benches, the storyteller's chair, the guild board, braziers, the yard's dummy,
target, weapon rack and duel-ring post, rendered with `VILLAGE=1` like the village (`ui_village_<id>.png` + `.json`). The rooms'
plans and bake are `tools/town/rooms.py` (`python3 -I tools/town/rooms.py realm/client/art realm/client/town [preview dir]`),
which reuses `bake.py`'s light bake.

## The shell's icons (no Blender)

`build_icons.py` (items and stacks, `icons.txt`), `life_icons.py` (what the life skills make) and `ui_glyphs.py`
(empty slots, attributes, life skills, skill tiles, the 16 px marks of buttons and tabs) draw every icon with
Pillow and numpy in one palette and one light: `python3 tools/char3d/ui_glyphs.py realm/client/art [sheet.png]`.
`realm/client/ui/ui_art.gd` says which file each screen asks for. Only `build_icons.py` reads outside art: three
weapons from the KayKit Adventurers pack (CC0); the rest is drawn here.

## The stable's mounts and pets (`beasts2d.py`, no Blender)

`python3 tools/char3d/beasts2d.py realm/client/art [sheet.png]` draws the six mounts and eight pets of
`realm/core/src/tables/beasts.rs` with numpy and Pillow, the way `post.py` shrinks a render: drawn at 4x in shaded
ellipses and capsules, three flat tones a material, a seam between parts and the heroes' 1 px outline. A mount is
planned at pony scale and drawn 1.4x (`MK`) so its saddle sits at a rider's hip; legs walk on a four-beat cycle with
two-bone legs. Each writes `<key>_walk.png` (8 frames), `<key>.png` (standing), a pet's `<key>_idle.png` (4 frames)
and `<key>_walk.json` (frames, fps, the heroes' scale 0.4667, a mount's saddle place each frame and standing, the
PALE STEED's veil, the MARSH LIGHT's glow). Nothing outside is read: all drawn here.

## Parts that move (`moving_extras.py`, 29 Dec 2026)
Rebuilt on every frame once the pose is set, so they cannot drift from the body:
- a robe (any kit with `skirt_to` of 0.35 or less, and legs): rings from the waist to the hem, each drawn round both
  legs; such a kit also strides at 0.65 of the clip's swing;
- `wings`: an arm, coverts and flight feathers that beat over the walk, rise for an attack and fold at death;
- `longbow`: a stave in the left hand, string and arrow drawn by the right one in a `Shoot` clip.
