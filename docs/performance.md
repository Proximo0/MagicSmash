# Performance: how to measure

The method that took Sandblood (a gore-heavy physics fighter) from 726 to about 250-340 draw calls and its worst-case
effects script time from 67 ms to 34 ms at high quality, without guessing. Numbers here are examples; each project
keeps its own table at the bottom of this file.

Target: 60 fps on a mid PC and on mid Android phones (Compatibility / GLES3).

## The harness: `tools/perf.sh` + `tests/perf/perf.tscn`

Build one per project once there is a level and a bot. Shape that worked:

`tools/perf.sh [--quality=0|1|2|all] [--seed=S] [--measure=FRAMES] [--heavy] [--hide=part1,part2,...]`

1. **A presented, deterministic scene.** One bot-vs-bot match (or a bot run of a level) with full presentation (level,
   crowd, effects, HUD) in a real window: xvfb on Linux, a tiny resolution (320x180) so the software rasteriser does
   not dominate. Fixed seed so runs compare.
2. **Fast-forward to a state, not a time.** Run at a high time scale until an observed condition holds (for example
   `decals >= 60 and tick >= 600`, or the match ends), with a tick fallback. Then measure N frames (300) at 1x.
3. **A scripted worst case (`--heavy`).** When the measured window starts, inject the most expensive events at once
   (every gore effect on both fighters, every particle burst). Budgets are set against this, not the average.
4. **Toggle parts off (`--hide=`).** Switch one part off during the measured window (crowd, HUD, shadows, effects,
   characters, props); whole scene minus that run is that part's cost in draw calls and triangles.
5. **One row per quality level** (`--quality=all`), printed in a quiet table.

## What to report, and what not to trust

| column | meaning |
| --- | --- |
| frame ms p50 / p95 / max | real frames: `Time.get_ticks_usec()` between frames in a lowest-priority node, after a warm-up |
| script ms per system | each heavy system's own script time, timed apart from the renderer (the number to trust for CPU) |
| phys ms | physics time per frame |
| draw calls | per frame, including shadow passes and the HUD |
| MultiMesh triangles | instances shown x mesh triangles, counted by the harness itself |
| peaks | the counts that grow with play: decals, particles, pooled objects |
| VRAM, nodes | `Performance` monitors, once at the end |

- **Software GL frame time says nothing about a phone or a GPU.** On the cloud box (llvmpipe) engine process time is
  the renderer. Read script ms, draw calls and triangles there; profile frame time on real hardware (the owner's PC
  via Remote Control).
- **Never average `Performance.TIME_PROCESS`.** It updates about once a second with the slowest frame; averaging it
  reported 36 ms for a real 5.2 ms.
- **Godot's primitive counter counts a MultiMesh's mesh once per draw, not once per instance.** Count MultiMesh
  triangles yourself.
- **Warm up.** The first run after `--import` was 4x slower (shader compiles). Rerun a gap twice before hunting it.
  With `--fixed-fps` and vsync off, game time runs faster than wall time: report both.
- **Per-script cost without the editor profiler:** in the measured window call `set_process(false)` on scripted nodes
  and call each `_process` from one timing node, summing by script path.
- CPU ms are noisy under a shared box: read ratios, run heavy jobs one at a time on one machine.

## Budgets

Write budgets per quality level from the worst-case table, and keep low Android-safe. Example shape (Sandblood,
software GL, so treat CPU ms as 3-5x a desktop):

| budget | low | medium | high |
| --- | --- | --- | --- |
| worst-case effects script ms per frame | <= 8 | <= 15 | <= 35 (desktop) |
| draw calls, whole scene | <= 250 | <= 320 | <= 400 |
| MultiMesh triangles incl. crowd | <= 100k | <= 300k | <= 1.6M |
| VRAM | <= 32 MB | <= 48 MB | <= 64 MB |

CI can gate draw calls, triangles and script ms (they are stable under xvfb); GPU frame time stays on real hardware.

## Quality setting

One `GfxQuality.level` (0 low, 1 medium, 2 high) chosen before the scene is built (low on `OS.has_feature("mobile")`,
high on desktop), one Options picker for it, and a `--quality=N` run argument that overrides it. Every expensive
system reads it: crowd density and mesh LOD, shadow splits and distance, MSAA, effect caps, simulation rates and
texture resolution, mesh detail of instanced particles.

## Rules for new effects (each one came from a measured defect)

- Pool and cap everything per quality; never let a count grow with match length.
- A MultiMesh draws its first `visible_instance_count` instances: sort and cut instead of hiding in a shader. Do not
  hide geometry by scaling to zero in the vertex shader; the vertices are still processed.
- Gate repeated work on a changed input (a pool repainting unchanged texels cost 25 ms); hoist per-texel trig into a
  table; budget per-frame work by cost (area, bytes), not by count.
- Only big shapes cast shadows; thin decorative and small limb parts do not, at least on low.
- Many small `draw_*` calls in a HUD add up: cache segment lists and draw them with one `draw_multiline`; hide idle
  banners with `visible = false`.
- Visibility ranges (HLOD) work on `MultiMeshInstance3D`; use decimated meshes or impostors at distance (a MultiMesh
  cannot use engine mesh LOD).
- Pre-warm every effect, material and pool once off-screen during the intro: Godot 4.4+ ubershaders precompile only
  what is loaded, so first use hitches (one was 596 ms).
- Re-run `tools/perf.sh --quality=all` after adding an effect and put the new row in this file.

## Soak

Before a release, run 50+ back-to-back bot matches on real hardware and track the worst frame per match. It finds
per-match hitches (a slow match start, a first-use shader compile) that a single run never shows.

## This project's numbers
<!-- One table per pass: before/after per quality level, the scripted worst case, and what was changed. -->

### Pass 1, 19 Nov 2026: the horde at 12:00

`xvfb-run -a godot --path . -- --autotest=12 --seed=5 --perf` waits for 180+ enemies, then times 300 frames per
system (`PerfMeter`) and counts draw calls. `--perf-hide=decal_layer` (or `ent_layer`, `hud`, `fx`...) hides one
layer to read its share. Cloud box, llvmpipe, so read draw calls and script ms, not frame ms.

| | before | after |
| --- | --- | --- |
| enemies at peak (cap 260) | 392 | 267 to 275 |
| draw calls per frame | 1005 | 235 to 274 |
| frame ms p50 / p95 (software GL) | 38.5 / 68.6 | 18.7 / 33.5 |
| world step ms | 5.9 | 2.0 to 2.4 |
| entities draw ms | 2.2 | 1.5 to 1.6 |
| decals draw ms | 1.8 | 0.1 |

What changed:
- The enemy cap counts queued enemies too, so the field stops near the cap instead of 1.5x it.
- Every sprite is packed in one atlas (`Sprites._pack`), and flips use a negative width rather than a transform,
  so the whole horde is one texture and batches.
- Blood decals are rect blobs, not circles (each circle was its own draw call).
- Elite glows and health bars are drawn in their own passes before and after the sprites.


### Pass 2, 21 Nov 2026: the world step at the enemy cap

`tools/run_sims.sh sim_horde` (4 bots, the cap of 260 enemies; the mixed row adds the eight new kinds, 48 hazard
rows and a floor of gems). The mixed row went over its 4000 us budget on slow CI runners once the eight kinds
were merged. Cloud box, µs of CPU per step:

| | before | after |
| --- | --- | --- |
| `horde_peak_cost_4p` | 3100 | 2550 to 2750 |
| `horde_mixed_cost_4p` | 3650 to 3900 (4450 to 4570 on CI) | 3100 to 3350 |
| enemy update, per enemy | 6.8 | 5.1 |
| separation, per call (55 neighbours) | 8.0 | 4.4 |
| a new kind's brain, per call | 4.5 to 10.4 | 1.3 to 3.5 |
| 156 gems on the floor, per step | 350 | 90 |

What changed (all of it exact: the pinned solo run is unchanged):
- `Brains.think` calls the stock kinds' brains directly; before, each enemy fell through the old kinds' `match`
  and was then looked up and called by name.
- Separation reads a packed copy of the horde (`World._sep_cells`, `_sep_pos`, `_sep_r`), not two fields of every
  neighbour object, and tests the distance before anything else.
- `_update_enemy` finds the nearest wizard in place, leaves stopped timers alone and reads each field once.
- `_update_pickups` works out the living wizards, their magnet reach and the room's edges once a tick, not once
  a gem.
- `World.party_center` uses the cached wizard list.

How to find the next one: time the phases of `World.step` separately, then the pieces of the slowest phase. Take
the lowest of several runs; the box is noisy. Since pass 3 that is a tool:
`godot --headless --path . -s tools/tool.gd -- step_profile [--sets=4/1,2,3,4]` (one line per loadout, every phase
in us, and the state hash, which an exact change leaves alone).

### Pass 3, 21 Nov 2026: homing stars, and a steadier horde row

The wave 3 spell rows of `sim_horde` went over the budget on a slow CI runner (bone spear 4133, vigil candle 4200,
with the old rows at 3533 and 3967). `step_profile` showed the cost was not in the new spells: a STARFALL star
looked for its target with one `World._query` of its whole 160 px reach every step, about 200 enemies a star at
the cap, 230 us a star a step. `WorldCasting._homing_target` now looks within 48 px first and widens only when
nobody is near (the same answer: the state hashes of five loadouts are unchanged, and a unit test compares it
with the wide search). Cloud box, us per step without the bots, every wizard holding the loadout evolved:

| loadout | before | after |
| --- | --- | --- |
| STARFALL alone | 2480 to 2640 | 2180 to 2370 |
| FIREBALL, FROST FAN, STARFALL | 3790 to 3820 | 2540 to 3100 |
| the four above with CHAIN LIGHTNING | 4700 to 5130 | 3540 to 3860 |
| VIGIL CANDLE, FIREBALL, FROST FAN, STARFALL | 5020 to 5400 | 2930 to 3530 |

The peak rows of `sim_horde` hold six unevolved spells a wizard, which no run can (four spell slots) and which
costs less than four evolved ones: the table above is the truer late game. Known and left: four wizards all
holding the SEAL OF SOLOMON cost 4600 to 5100 (28 circles each pulling about 35 enemies a step, and the packed
crowd costs more to separate); a shot in flight costs about 35 us a step (its `_query` and the checks on what it
returns).

`sim_horde` now times its peak in three windows and takes the cheapest (`PEAK_WINDOWS`): the same code measured
2483 to 3217 us on one idle machine with one 600-tick average, and 2500 both times with the windows.

### Pass 4, 27 Nov 2026: real frame times on the two slow PCs (measured; nothing changed yet)

Station job `wandsframes` (`tools/station/jobs/wandsframes.sh`): the real game in a window on the PC's own graphics,
`--autotest=<wave> --players=<n> --perf`, 300 frames. Frame time in ms, p50 / p95.

| scene | Celeron N4100, UHD 600 (Heatherspc) | Ryzen laptop, Radeon 610M |
| --- | --- | --- |
| Archlich (wave 15), 4 players | 133.6 / 217.5 | 18.4 / 28.1 |
| Archlich, 2 players | 115.0 / 211.3 | 17.8 / 27.2 |
| Archlich, 1 player | 72.4 / 170.8 | 16.6 / 18.6 |
| wave 10, 4 players | 126.4 / 186.8 | 17.5 / 23.4 |
| wave 5, 4 players | 67.2 / 152.3 | not run yet |

Script time a frame at the Archlich with 4 players, in ms (`PERF` lines; about 280 enemies, about 100 draw calls):

| section | Celeron | Ryzen laptop |
| --- | --- | --- |
| world_step | 66.86 | 3.55 |
| snapshot | 22.82 | 1.37 |
| draw_entities | 15.38 | 4.64 |
| draw_hud | 4.49 | 1.54 |
| total_script | 119.00 | 14.19 |

What the numbers say, for the speed pass (stage 3 of `docs/release_plan.md`, skill `measure-fix-loop`):

- The game is script-bound on both PCs.
- `Arena._physics_process` runs `world.step`, `world.snapshot` and `_apply_snapshot` once a physics tick, 60 a
  second. A frame slower than 16.7 ms runs several ticks (the engine's cap of 8 a frame is not changed in
  `project.godot`), so the Celeron pays for about 8 steps and 8 snapshots a frame: about 8.4 ms a step and 2.9 ms a
  snapshot, against about 3.2 and 1.2 on the laptop. Only the last snapshot of a frame is drawn. Read a section's
  cost per tick (section / ticks a frame) before comparing two machines.
- Candidates, in the order to measure them: apply the snapshot once a drawn frame when offline (the network keeps
  its own rate); a lower cap on ticks a frame, so a slow PC slows down instead of spiralling; the step at the enemy
  cap; `draw_entities`; `draw_hud` (4 to 5 ms on the Celeron for a mostly still picture).
- The gate (stage 5): the worst moment of a four-player run holds 60 frames a second on the Ryzen laptop. Today its
  script cost alone is 14.2 ms of the 16.7.

### Pass 5, 5 Dec 2026: the speed pass (a snapshot a drawn frame, the crowd, the HUD)

Measured on the 4-core dev box (Xvfb, software GL), quiet, the lowest of three runs; before is 4401a120f. `xvfb-run -a
godot --path . --resolution 480x270 -- --autotest=<wave> --players=<n> --perf`, ms of script a frame (`PERF`). Ticks a
frame (physics ticks / drawn frames in the measured window) were counted by a temporary counter: a section a tick
pays (`world_step`, and `snapshot` before) costs that many times its tick cost a frame.

| at the Archlich (wave 15) | 4 players before | 4 players after | 1 player before | 1 player after |
| --- | --- | --- | --- | --- |
| frame ms p50 / p95 (software GL) | 21.2 / 30.1 | 17.2 / 23.8 | 14.5 / 20.3 | 11.6 / 14.8 |
| ticks a frame | 1.34 to 1.52 | 1.07 to 1.29 | 0.92 to 1.04 | 0.72 to 0.84 |
| draw calls | 95 to 101 | 104 to 111 | 61 to 66 | 59 to 68 |
| `world_step` | 3.29 | 2.65 | 1.42 | 1.14 |
| `snapshot` (build and apply) | 1.18 | 0.73 | 0.56 | 0.38 |
| `events` | 0.15 | 0.10 | 0.05 | 0.03 |
| `draw_entities` | 3.72 | 2.25 | 2.43 | 1.69 |
| `draw_hud` | 0.92 | 0.63 | 0.51 | 0.39 |
| `draw_wizards` | 0.59 | 0.46 | 0.35 | 0.27 |
| `draw_light` | 0.35 | 0.34 | 0.27 | 0.26 |
| `fx_process` + `fx_draw` + `fx_draw_add` | 0.57 | 0.49 | 0.26 | 0.24 |
| `arena_process` | 0.27 | 0.25 | 0.21 | 0.20 |
| `total_script` | 11.64 | 8.47 (-27%) | 6.64 | 4.99 (-25%) |

Wave 10, four players: `total_script` 11.19 to 7.65 (-32%; `world_step` 3.19 to 2.17, `snapshot` 1.16 to 0.67,
`draw_entities` 3.23 to 2.07, `draw_hud` 1.08 to 0.76), frames 21.4 / 36.2 to 16.2 / 20.5 ms.

`step_profile` (four bot wizards among 260 foes that cannot die, us a step without the bots, the lowest of three; the
loadout's spells at the top level, `spell:evolution`, the new `--sets` form). Every state hash is unchanged.

| loadout | before | after | enemies | sep | grid | players | shots | circles | relics |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `0:1` | 2247 | 2233 | 1458 | 46 | 185 | 118 | 273 | 9 | 0 |
| `1:1` | 2098 | 1983 | 1414 | 45 | 180 | 88 | 121 | 9 | 0 |
| `2:1` | 1929 | 1890 | 1337 | 44 | 183 | 94 | 89 | 10 | 0 |
| `3:1` | 2199 | 2165 | 1456 | 44 | 174 | 353 | 1 | 9 | 0 |
| `4:1` | 2202 | 2202 | 1397 | 44 | 175 | 92 | 343 | 9 | 0 |
| `5:1` (four SEALs OF SOLOMON) | 4439 | 3781 | 2022 | 45 | 170 | 279 | 1 | 1114 | 0 |
| `6:1` | 2168 | 2229 | 1496 | 45 | 182 | 90 | 271 | 9 | 0 |
| `7:1` | 2112 | 2053 | 1414 | 43 | 176 | 154 | 1 | 143 | 0 |
| `8:1` | 1950 | 1944 | 1412 | 45 | 176 | 166 | 1 | 9 | 0 |
| `1:1, 2:1, 3:1, 4:1` | 2993 | 3032 | 1324 | 45 | 184 | 384 | 923 | 11 | 0 |
| `6:1, 1:1, 2:1, 4:1` | 3039 | 3047 | 1326 | 45 | 183 | 114 | 1215 | 10 | 0 |
| `7:1, 1:1, 2:1, 4:1` | 3195 | 3250 | 1357 | 47 | 186 | 128 | 1267 | 100 | 0 |
| `4:1, 5:1, 0:1, 2:1` | 6249 | 5719 | 1909 | 47 | 179 | 326 | 2057 | 1021 | 1 |
| `0:2` | 2185 | 2104 | 1435 | 45 | 182 | 197 | 110 | 9 | 0 |
| `1:2` | 2078 | 1947 | 1347 | 45 | 178 | 87 | 37 | 127 | 0 |
| `2:2` | 2083 | 1859 | 1340 | 44 | 176 | 92 | 44 | 43 | 0 |
| `3:2` | 2074 | 1932 | 1407 | 43 | 175 | 180 | 1 | 8 | 0 |
| `0:2, 1:2, 2:2, 3:2` | 2512 | 2396 | 1322 | 45 | 182 | 316 | 218 | 161 | 0 |
| `1:1, 2:1, 3:1, 4:1 --relics` | 3247 | 3238 | 1324 | 46 | 188 | 414 | 941 | 11 | 162 |

`tools/run_sims.sh sim_horde`, us of CPU a step, the lowest of three (budget 4000):

| row | before | after |
| --- | --- | --- |
| `horde_peak_cost_4p` | 2350 | 2400 |
| `horde_mixed_cost_4p` | 2700 | 2700 |
| `horde_bone_spear_4p` | 2700 | 2650 |
| `horde_vigil_candle_4p` | 2550 | 2650 |
| `horde_cleave_4p` | 2450 | 2500 |
| `horde_vigil_star2_4p` | 3100 | 3100 |
| `horde_lodestar_echo_4p` | 2700 | 2800 |
| `horde_second_evo_4p` | new | 2450 |
| `horde_overtime_4p` | 2300 | 2250 |
| `horde_relics_4p` | 2500 | 2450 |

Its rows hold six spells at level 3 (no seal), so they moved within the noise. `horde_second_evo_4p` is new: each
wizard holds a different spell's second evolution at the top level (ARCANE BOLT, FIREBALL, FROST FAN and STORM: every
one built); `_peak` and `step_profile` take an evolution id (0 none, 1 the first, 2 the second).

What each fix changed:

- (a) The host draws the World once a drawn frame. `Arena._physics_process` built `World.snapshot()`, applied it and
  handled its events every physics tick, and a frame that ran several ticks drew only the last snapshot (1.3 to 1.5
  ticks a frame here, about 8 on the Celeron: 22.8 of its 119 ms of script). Now each tick `Arena._host_step` steps
  the World and holds the tick's events; each frame `Arena._show_world` applies one snapshot, the last tick's (a LAN
  host reuses the one it sent on that tick), then hands over every held event in order, each once. A LAN host still
  sends every `SNAP_EVERY` ticks with the events since its last send; a client is unchanged. The snapshot itself is
  cheaper too: `World.snapshot` writes the horde's and the shots' rows in place into arrays sized once (about 330 to
  280 us at the cap), and `ArenaViewSync._apply_snapshot` looks each enemy up once and looks for gone ones only when
  the view holds more than the snapshot (about 330 to 280 us). `snapshot` 1.18 to 0.73 ms a frame, `events` 0.15 to
  0.10. `tests/unit/test_arena_ticks.gd` proves it: four ticks then a frame apply one snapshot, the last tick's, and
  deliver every tick's events once and in order; a frame with no new tick applies nothing.
- (b) The cap on ticks a frame: see the table below. The setting is the lead's (`project.godot`).
- (c) The step at the enemy cap. The SEAL OF SOLOMON's pull walks the grid cells round each circle in place
  (`WorldCastCircles._pull_in`) instead of building a `World._query` list a circle a step: the circles phase 1760 to
  1114 us with four seals, the loadout with the seal 6249 to 5719. `World._query` looks each cell up once. Everything
  else moved within the noise (about 3%): the enemies phase (each foe's brain, move and separation) is half to three
  quarters of a step and lives mostly in `Brains`, outside this pass's files; the relics' phase (fangs, ravens,
  burns) is 160 us.
- (d) `draw_entities` 3.72 to 2.25 ms. `ArenaDrawEnemies._draw_crowd` walks the crowd once for the shadows, the halos
  and the hex rings and builds the sort keys, a `Vector2(y, index)` a body sorted by y alone (the same comparator as
  before, so the same order, ties on a wall included; Godot's own Vector2 sort reorders those ties). Each foe faced
  the nearest wizard by walking the view's wizard dictionaries: a list of the living wizards' positions is now made
  once a frame. The still picture's name of each kind (string joins and lookups) is looked up once a run, not once a
  foe a frame. The tint and coat calls (hex, PROVOKE II, stone, coal, NOVA II's frost) run only for a foe that has a
  status bit. `draw_wizards` 0.59 to 0.46: the crowd's health bars, hex marks and lock marks come from one walk.
  Culling off screen was measured and left out: 94% of the crowd is on screen at the Archlich.
- (e) `draw_hud` 0.92 to 0.63 ms. `ArenaHud.hud_text` draws the panels' names, scores, combo and gold and the party
  bar's level and clock as two pictures a character (its outline, then its pixels) cut from one texture, instead of
  PixelFont's rect a lit pixel plus a 3x3 rect a lit pixel for the outline (about 900 rects a frame with four
  panels). The same pixels: the arena's shots at the Archlich compare equal, pixel for pixel. One texture keeps a line
  of text in one batch: a texture a glyph had cost 60 more draw calls a frame. Not done: redrawing only what changed.

The pictures: with `--fixed-fps 60` (one tick a frame) and the cosmetic random numbers seeded, all 17 arena shots
of `--autotest=15 --players=4` are identical before and after, pixel for pixel.

The cap on physics ticks a frame (b). An emulated slow PC (this box, each tick 6 ms and each frame 20 ms longer: the
Celeron's step of about 8.4 ms and its frame of about 40 ms without the ticks, as this pass leaves them), then this box
as it is; the Archlich with four players, one run each:

| `max_physics_steps_per_frame` | slow PC: frame ms p50 / p95 | ticks a frame | game speed | this box: frame ms p50 / p95 | game speed |
| --- | --- | --- | --- | --- | --- |
| 8 (Godot's default, today) | 87.0 / 126.2 | 5.68 | 1.00 | 16.7 / 22.1 | 1.00 |
| 4 | 77.2 / 93.7 | 4.00 | 0.84 | | |
| 3 | 68.6 / 87.1 | 3.00 | 0.70 | 16.0 / 20.5 | 1.00 |
| 2 | 54.8 / 63.3 | 2.00 | 0.60 | 17.4 / 25.8 | 0.99 |

Three ticks a frame: a PC that draws 20 frames a second or more never meets the cap (a 50 ms frame needs three), so
the laptop plays as before, while a PC that cannot keep up slows the game down (70% here) and draws a frame every 69
ms instead of 87 (p95 87 instead of 126). Two already slows this box's slow frames (0.99). The line, under
`[physics]` in `project.godot`: `common/max_physics_steps_per_frame=3`.

What is still slow, and why:
- `World.step` at the cap, 2 to 3 ms a tick here: the enemies phase is 1.3 to 1.5 ms of it (about 5 us a foe: its
  brain, `Brains.think`, then its move and separation); then the hits (each runs `_damage_enemy`: the brain's damage
  filter, three record adds, an event). The SEAL OF SOLOMON still costs 3.8 ms a step: its pull packs the crowd, and
  a packed crowd costs more to separate.
- `draw_entities`, 2.2 ms: a sprite draw and some dictionary reads a foe, and the crowd is on screen.
- `snapshot`, 0.7 ms a frame: the horde copied into packed rows and back into some 260 view dictionaries. A host
  could draw from the World itself, a bigger change: the view code is the clients' too.
- The Celeron: its step at the cap is half a tick, so even with one snapshot a frame it runs four to six ticks a frame
  at full speed (87 ms frames in the emulation); with the cap it slows down instead.

To measure on the PCs (station job `wandsframes`, once Curtis turns them on): the five scenes of Pass 4 (the Archlich
with 4, 2 and 1 players, wave 10 and wave 5 with 4) on the Celeron and the Ryzen laptop, with the cap line in
`project.godot`; compare frame p50 / p95 and the `PERF` sections with Pass 4, each section read a tick.

### 5 Dec 2026: the light budget (draw only)

`--autotest=15 --players=4 --seed=7 --perf` (the Archlich, software GL, lowest of three, ms a frame), before / after: `draw_entities` 2.22 / 2.07, `draw_wizards` 0.52 / 0.38, `draw_shots` 0.11 / 0.10, `fx_draw_add` 0.17 / 0.25 (it counts its additive sparks and thins them), `draw_light` 0.33 / 0.31. The dark edge on every foe cost +0.6 ms in `draw_entities` (260 foes x 4 draws), so it stops at `EDGE_MAX` plain foes (bosses and elites always); with the cap the section is level with before.

Hit flash that keeps the foe's face (6 Dec 2026): a struck foe is its picture plus its white silhouette at 0.6 to 0.3 alpha (two draws, not one), and the boss is drawn again over the magic. `--autotest=15 --players=4 --seed=7 --perf`, software GL, lowest of three, ms a frame, before / after: `draw_entities` 2.19 / 1.95, `draw_wizards` 0.41 / 0.37 (noise on a shared box; no worse).

### 7 Dec 2026: the CI horde row on a slow runner (a second look, no game change)

GitHub's runners differ in speed. `sims-horde` over 43 runs, 4 to 7 Dec, us of CPU a step for `horde_peak_cost_4p` /
`horde_vigil_star2_4p`: 27 runs read 1550-2600 / 2050-3400, 16 read 2800-3250 / 3650-4200 with no code change, and 6
of those failed the 4000 budget, main's own push runs twice (a614743d4, the parties change, read 4200). So the row now
runs `tools/sims_horde_ci.sh`: a row over budget is measured again with the budget lifted, and, still over, main
(the pull request's base, or main before a push) runs on the same runner. The row passes if main is over the budget
there too and this commit costs at most 10% more (the cheaper of its two runs; `tools/sims_ab.py`, self-test
`tools/sims_ab_test.py`). Where main fits the budget the budget alone decides, so it never fails a row the budget
passes, and a change cannot creep past the line 10% at a time. On this box, with the budget halved to stand in for a
slow runner (`SIM_BUDGET_SCALE=0.5`), 8 rows failed, were measured again, then against main, and all 8 passed; with the
tolerance at -50% 9 failed. Beside three busy engine processes the same code read up to 16% apart here (CI's
runner is its own: #351's two runs, 1 to 5%).
