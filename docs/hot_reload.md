# Live edit loop for Horde & Hearth (hot reload + a screenshot per change)

Save a script, see the change in the game that is already running, get a picture of it. No relaunch.
For Claude or a person, on Linux (and Windows with Git Bash for the game part; see the end).

## Start, edit, see

```
realm/dev/hot_loop.sh start field     # a local realm-server (40 bots) + the field client on it; or: start shell (title)
# ... edit and save realm/client/field/field_hud.gd (or any .gd / .gdshader under realm/client) ...
realm/dev/hot_loop.sh wait            # blocks until the game reloaded it, prints the screenshot path
realm/dev/hot_loop.sh shot before     # a picture now, with no change (name it)
realm/dev/hot_loop.sh log             # the game's last 30 lines (script errors land here)
# ... edit and save realm/godot/show/src/lib.rs (the field's Rust look rules) ...
realm/dev/hot_loop.sh rust            # builds just that small library, swaps it into the running game, prints the picture
# ... edit and save realm/server/src/bots.rs (or host.rs, or anything server-side) ...
realm/dev/hot_loop.sh server          # rebuilds realm-server, saves the world, restarts the server on it; the game rejoins
realm/dev/hot_loop.sh stop            # the server saves its world first (HOT_KEEP_WORLD=1 ... start picks it up again)
```

Each command prints one line, for example:

```
HOT_RELOAD ok path=res://field/field_hud.gd ms=51 nodes=1
HOT_SHOT path=/tmp/hh_hot/shots/008_field_hud.png ms=568
```

Pictures go to `/tmp/hh_hot/shots/` (`HH_HOT_SHOTS` to change it), numbered, named after the file that changed.
With no `DISPLAY` the script runs the game under `xvfb-run` (how Claude's cloud box works); on a desktop it
opens a normal window you can play in while you edit.

Extra game flags go after `--`: `realm/dev/hot_loop.sh start field -- --zoom=2 --debug`. The bare field client
takes `--class=0..5` (KNIGHT..HALBERDIER) and `--name=BRAND` (her name plate). Extra flags for the local
realm-server go in `HOT_SERVER_ARGS`, for example a level 4 hero (still a NOVICE by the rules) in THE MOON MARSH:
`HOT_SERVER_ARGS="--level=4 --field=2" realm/dev/hot_loop.sh start field -- --class=3 --name=Wren`.

## How it works

`realm/client/dev/hot_reload.gd` is a dev-only node. `main.gd` adds it only when the game runs as a debug
build (the Godot editor binary, or a debug export) **and** `HH_HOT_RELOAD=1` is set. Release exports
never have it: `OS.is_debug_build()` is false there, and both export presets leave `dev/*` out of the pack.

Three times a second it checks the file times of the project's `.gd` and `.gdshader` files:

- **A changed `.gd`**: reloaded in place, keeping state (`GDScript.reload(true)`). Live nodes keep their values
  (the coin and XP kept counting through every edit), new member variables start at their default. Every node
  running the script is redrawn, and if it has a `_hot_reloaded()` method that is called, for code that only runs
  in `_ready` (see below).
- **A changed `.gdshader`**: its new code goes in; everything drawn with it changes on the next frame.
- **A typo**: Godot prints the parse error, the watcher prints `HOT_RELOAD failed`, and the old code keeps running.
  Fix the file and save again.

Then it waits two frames and saves the window as a PNG. `shot` asks for a picture by writing a file named
`shoot` in the shots folder. The game polls for that file, so it works from any shell or tool.

The Godot MCP (`docs/ai_tools.md`) can still attach to this game (`run_project {attach:true}`) for input,
the scene tree or `run_script`. The watcher does not need it.

## What reloads live, and what needs a relaunch

| Change | Live? | Why / what to do |
|---|---|---|
| Code inside functions that run every frame or on events (`_draw`, `_process`, input, HUD text and colours) | yes | Seen at once (field HUD: about 0.7 s from save to picture) |
| Constants, new functions, new member variables | yes | New members start at their default value on live nodes |
| Code that only runs in `_ready` or a constructor (nodes built once: panels, layers) | no, by itself | Add a `_hot_reloaded()` that rebuilds it, or reopen that screen or panel, or relaunch |
| Shaders (`.gdshader`) | yes | |
| `class_name` added or renamed, a new file other scripts name by class | relaunch | The global class list is read at start |
| Autoloads (`project.godot` `[autoload]`), `project.godot` settings | relaunch | Read once at start (the scripts of the existing autoloads do reload like any other) |
| `.tscn` scenes and imported pictures or sounds | relaunch | Not watched (this client builds almost everything in code) |
| **Rust look rules** (`realm/godot/show`: monster tints and sizes, the dead's fade, health bar alpha, how far figures blend back, damage number rows) | **yes**: `realm/dev/hot_loop.sh rust` | About 1 s from save to picture (compile 0.1 to 0.2 s). See below |
| **Server-side Rust** (`realm/server`: the host, bots, records, joins, the bare server's flags) | **server restart, world kept**: `realm/dev/hot_loop.sh server` (or `rust`, which notices) | About 11 to 15 s, almost all of it the compile; the game rejoins by itself as the same hero in the same world. See "Server-side Rust" below |
| **The core** (`realm/core`: the simulation both sides run) and the protocol files of `realm/server` the client shares | **server restart and game relaunch, world kept**: `realm/dev/hot_loop.sh server` | The client runs the same simulation in lockstep, so it must get the new code too: the game is relaunched, joins the kept world and takes back its hero. About 72 s here, 61 s of it compiling the core twice (server and module) |
| **The module's own code** (`realm/godot/src`: RealmLink, the worker, frames) | **game relaunch**: `realm/dev/hot_loop.sh rust` notices and relaunches | About 11 s. Server and world keep running. See below |

### Rust: what is hot and what needs a relaunch

The Rust side is split in two:

- **The fixed layer**, `realm/godot/src` (the RealmLink class Godot loads, `bin/librealm_godot.so`). It owns all
  the state: the socket, the worker thread, the lockstep simulation (`realm/core`, `realm/server`), the draw buffers.
  Changing it still needs a relaunch (why: next section).
- **The look rules**, `realm/godot/show` (the `realm-show` crate). Small, plain functions with no state that the draw
  code asks once per figure: a monster's tint (hurt, cursed, stunned, slowed, elite, champion), its size, a dead
  monster's grey fade, the health bar riding in the tint's alpha, the offset a figure blends back from between two
  ticks, and each damage number's row. These are hot.

How the swap works. `hot_loop.sh start` builds the module with `cargo build --release --features hot-reload` and
installs it. With that feature the draw code calls the look rules through a table of plain C functions
(`realm/godot/src/show.rs`); until the first swap the table is the copy built into the module, so the game draws
exactly as a release build does. `hot_loop.sh rust` then:

1. checks what is newer than what is running. A change in `realm/server` or `realm/core` goes to the server-side
   restart (`hot_loop.sh server`, see "Server-side Rust" below), which keeps the world; a change in the module's own code (`realm/godot/src`)
   does the old relaunch of the game (below). Either way it stops there.
2. builds only `realm-show` as its own library (`cargo build -p realm-show --features export`, its own target dir
   `realm/godot/target/hot`), about 0.1 to 0.2 s;
3. puts it at `/tmp/hh_hot/rust/librealm_show.so` and writes its path into the file `swap_rust` in the shots folder;
4. the watcher (`dev/hot_reload.gd`) sees that file and calls `RealmLink.hot_swap_rust(path)`. The module copies the
   library to a fresh name (`.hot/<pid>-<n>-librealm_show.so`; the loader would hand back the old code for a path it
   already loaded, and Windows locks a loaded DLL), loads it, checks its table version and size, and switches the
   table pointer. The worker thread draws its next frame with the new rules;
5. 0.15 s later (so the worker has built a frame with them) the watcher saves the picture as usual.

The game keeps running through all of it: the hero, the monsters, coin and XP carry on. A compile error stops at
step 2 (`hot_loop.sh` prints the error, the game keeps the old rules). Old libraries are never unloaded (the worker
may be inside a call into one at the moment of a swap); a dev run leaks a few hundred kB per swap, which is fine.

Rules for code in `realm/godot/show`: plain numbers in, plain numbers out. No `static` that matters (it starts again
at every swap), no `realm_core` types (the library is built alone and only plain data crosses). If you change the
shape of the table (`realm_show::abi::Api`: a new function or a new argument), bump `realm_show::ABI`; the running
game then refuses the library ("relaunch") and `hot_loop.sh rust-relaunch` brings in the new module.

Shipped builds are unchanged. Release builds, CI and the Windows and Linux exports build the module without
`hot-reload`: the look rules are linked in and inlined as plain code, nothing is loaded at run time, and
`RealmLink.hot_swap_rust` only answers that it cannot. `export_presets.cfg` also leaves `dev/` (the watcher) out.
`realm/check_client.sh` tests the swap itself (it builds `realm-show` as a library, swaps it in and calls it).

Commands: `hot_loop.sh rust` (hot when it can be, relaunch when it must), `hot_loop.sh rust-relaunch` (always the
relaunch).

### Why the fixed layer cannot be swapped under a running game

- Godot 4.7.2 only allows GDExtension reloading inside the editor. A running game refuses it: calling
  `GDExtensionManager.reload_extension("res://realm.gdextension")` in the game prints
  `GDExtension reloading is disabled` (tried 27 Dec 2026, with `reloadable = true` set).
- Even in the editor it would not be safe for this module. On reload godot-rust keeps only `#[var]` properties
  and resets every other field. RealmLink's simulation, socket and `Worker` thread live in plain fields, and that
  thread would be running code from the old module after it is unloaded, which crashes. So `reloadable` stays
  `false` in `realm/client/realm.gdextension`. It was set that way in the first client commit (#97), with no
  recorded reason; this is the reason now. The look rules get around both: they are a separate plain library the
  module loads itself, not a GDExtension, and they hold no state to lose.

The relaunch (`hot_loop.sh rust` after a fixed-layer change, or `rust-relaunch`) runs
`cargo build --release --features hot-reload` in `realm/godot`, stops the game, copies the module to a new file and
renames it over `bin/librealm_godot.so`, starts the same mode again and takes a picture. On Linux, never `cp`
straight over a `.so` a running game has loaded (that can crash it); write a new file and `mv` it. On Windows the
game holds `realm_godot.dll` locked: close the game first, then copy.

## Server-side Rust: keep the world (`hot_loop.sh server`)

The local `realm-server` that `hot_loop.sh start field` runs can save its whole world and load it back in a new
process, so a change on the server side no longer throws away the field, the monsters, the bots and your hero.

```
# ... edit realm/server/src/... (or realm/core/src/...) ...
realm/dev/hot_loop.sh server
HOT_SAVE path=/tmp/hh_hot/world.sav tick=494 hash=3098fceaec5340f7 heroes=1 bytes=49360 ms=0.2
HOT_RESUME ok path=/tmp/hh_hot/world.sav tick=494 hash=3098fceaec5340f7 heroes=1 ms=94.1
HOT_SHOT path=/tmp/hh_hot/shots/005_server.png ms=583
HOT_LOOP server restarted compile_secs=7.9 save_resume_secs=1.7 rejoin_secs=0.8 secs=11.6 game_relaunched=0
```

What happens:

1. `cargo build --release --bin realm-server` while the old server and the game keep running. A compile error stops
   here, and both keep the old code. If the core, the module (`realm/godot/src`) or a server file the client shares
   (`client.rs`, `lockstep.rs`, `predict.rs`, `wire.rs`, `mac.rs`, `lib.rs`, `world.rs`) changed, the module is
   built too.
2. The loop writes `quit` into `world.sav.cmd`. The server notices at its next tick, writes its world to `world.sav`
   (a new file, then a rename) and prints `HOT_SAVE` with the tick and the state hash. The loop then stops it.
3. The new server starts with `--resume=world.sav`: the same world, the same tick, the same hash (`HOT_RESUME ok`).
4. Server-side change only: the loop writes `relink` into the shots folder and the running game
   (`realm/client/dev/relink.gd`) closes its link and opens it again. The resumed server hands that client the hero it
   was playing, and the field downloads (about 0.3 to 0.5 s). Coin not yet banked, health, the place, the horde
   around her: all as they were. Three seconds later the game prints
   `HOT_RELINK checks passed=3 failed=0`: the lockstep hash checks after the rejoin.
5. If the client's own simulation changed too (step 1), the game is relaunched instead (its native module cannot be
   swapped, see below), on the kept world: it joins, and takes back its hero.

What is saved: everything the core's own state codec holds (`realm/core/src/state.rs`, `Field::to_bytes`, the bytes a
joining client downloads), the lockstep inputs in force, every bot (id, flags, input, RNG), the server's RNGs, and
which heroes clients were playing. Nothing names a game feature: whatever the core keeps in its codec (the realm
clock, tides, Blood Moons, and the weather and time of day if they are state there) comes back by itself.
Not saved: tick records older than the save (a rejoining client downloads the whole field anyway), a Blood Moon
asked for but not yet in a record, and the monster grid bots look at (rebuilt every step; so the bots' first moves
after a resume may differ from a server that never stopped, while every client still agrees with the server).

When the world cannot come back, the server says why in one line and starts a fresh world:
`HOT_RESUME fresh: cannot use the saved world at ...: it was saved with state version 27 and this build reads 28
(the world's format changed); starting a fresh world`. The same for another `--field`, `--seed` or `--monsters`
(`HOT_SERVER_ARGS` changed), a cut-short file, or one that does not read back to the saved hash (state the codec writes
but does not read back). A hero nobody comes back for within 30 s leaves the field.

The server flags behind it (bare `realm-server` only; dev only, off by default; the gateway never sets them, so
shipped and hosted fields are unchanged): `--save=FILE` (write the world to FILE when `FILE.cmd` says `save` or
`quit`, and when the server stops at `--ticks`) and `--resume=FILE` (start from it; no file: a fresh world).
`hot_loop.sh start` starts fresh (it deletes the old save) unless `HOT_KEEP_WORLD=1`. `hot_loop.sh stop` saves first.
A gateway realm (the shell, `realm-gateway`) is not covered: its heroes live in the store already, and its field
copies are rebuilt from it.

Tests: `realm/server/src/resume.rs` (save, load, same bytes and hash, then 300 more ticks in step with a server that
never stopped; bots' rows; refusals) and `realm/dev/resume_test.sh` (the real binary: save, quit, resume to the same
tick and hash, refusals with their reasons), which `realm/check.sh` runs.

## Measured (27 Dec 2026, 4-core cloud box, no GPU, llvmpipe)

| Way | Seconds from edit to picture |
|---|---|
| Relaunch: stop, start server and game, join the field, screenshot | 7.9 |
| Hot reload (`wait` after saving) | 0.7 to 0.9 (reload itself 50 ms) |
| Rust look rule, hot (`hot_loop.sh rust`): compile + swap and picture | 0.13 + 0.9 = 1.0 to 1.7 (swap itself under 1 ms) |
| Rust look rule, the old way (`hot_loop.sh rust-relaunch`): module rebuild + relaunch | 11.6 |
| Rust fixed-layer change (`hot_loop.sh rust`, relaunches) | 11.3 |

Server-side Rust (28 Dec 2026, same box, 2 build jobs), seconds from saving the edit to a picture of the game playing
again:

| Change | Before: stop, rebuild, start fresh | After: `hot_loop.sh server` | World and hero |
|---|---|---|---|
| A server-only line (`realm/server/src/bots.rs`) | 29.0 (9.0 compiling the server, 20.0 starting: the module rebuilt too, because the old loop counted every server file as the client's) | 11.6 and 14.9 (compile 7.9 and 11.5, save and restart 1.5 to 1.7, rejoin and picture 0.8) | before: gone (tick 0, a new hero); after: kept, same hero |
| Nothing to compile (restart only) | 8.9 (a fresh start) | 4.4 (compile 0.35, save and restart 1.8, rejoin and picture 0.9) | after: kept, hash checks 3 passed 0 failed |
| A core line (`realm/core`) | not timed: the same two compiles (about 61) plus a fresh start | 72.5 (compile 61.3, save and restart 1.9, game relaunch and join 8.1) | before: gone; after: kept, the relaunched game took back the same hero |

Most of what is left is the compile. Inside "save and restart": the save itself is under 1 ms, loading it back 0.1 s;
the new server rebuilding the field's terrain from its seed takes most of the rest.

Rust tries, 27 Dec 2026 (pictures in the project files, `hh-hot-reload/rust/`): common monsters tinted green
(compile 0.13 s, total 1.24 s), drawn 1.8x larger (0.13 s, 1.03 s), damage numbers x100 (0.18 s, 0.96 s), then all
three undone with one more swap (1.26 s). The same x100 change by relaunch: 11.6 s. Most of the 0.9 s after the
compile is the picture itself on this software renderer (a plain `shot` takes 0.5 to 0.8 s).

## Screenshot checks: what went missing (`realm/dev/shots.sh`)

```
realm/dev/shots.sh                        # build, film every scene into /tmp/hh_shots (about 30 s once built)
realm/dev/shots.sh --base=origin/main     # the same, plus origin/main beside it and what changed (about 1 minute)
realm/dev/shots.sh --only=peaks_snow_icy_brook,town_day --no-build
```

Look at `sheet.png` (every scene, labelled) and `compare.png` (before and after, changed scenes first). The scenes:
a brook with frogs and reeds by day, night with fireflies, a night storm and dawn fog in THE MOON MARSH; rain, and
monsters round the hero, on THE FOOL'S ROAD; dusk in THE HANGED WOOD; snow and an icy brook on THE HERMIT'S PEAKS;
ash at THE WORLD'S EDGE; the town by day. Add one with a row in `realm/client/tests/scene_shots.gd`.

It runs next to the hot loop (its own game and servers), so nothing needs stopping. Every pull request that touches
`realm/` runs it (the `shots` job in `.github/workflows/realm.yml`): the table is in the job summary and the pictures
in the `realm-shots` artifact.

A scene is listed as changed when more than 2% of its pixels differ, its number of colours moved by more than a
quarter, or the game drew 30% fewer animals, monsters or town pictures. Two runs of one build differ by less than 1%.
Turning the brooks off shows as 5 to 7%, a night that stays light as 12%. It fails only for a missing, blank or black
picture, a crash, or a script, shader or GL error. What it cannot see: something smaller than 2% of the picture that
the game does not count (one frog among thirty, a few raindrops). Lightning is held off in the pictures, and the sky's
clock is pinned to the same moment every run.

The hours: the game's day has dawn from about hour 2.6 to 4.6, day to 18, dusk to 20, then night, so `--hour=6` is
already full day.

## Windows

`hot_reload.gd` works the same on Windows (set `HH_HOT_RELOAD=1` and start
`godot --path realm/client` from the editor binary). A Rust swap on Windows: build the module with
`--features hot-reload`, build `realm-show` with `--features export`, and write the full path of `realm_show.dll` into
`swap_rust` in the shots folder. `hot_loop.sh` uses `setsid` and `xvfb-run`, so on Windows
use Git Bash or WSL, or start the game by hand and watch `%APPDATA%\horde-and-hearth\hot_shots\`.
