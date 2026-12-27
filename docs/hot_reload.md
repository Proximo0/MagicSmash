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
realm/dev/hot_loop.sh stop
```

Each command prints one line, for example:

```
HOT_RELOAD ok path=res://field/field_hud.gd ms=51 nodes=1
HOT_SHOT path=/tmp/hh_hot/shots/008_field_hud.png ms=568
```

Pictures go to `/tmp/hh_hot/shots/` (`HH_HOT_SHOTS` to change it), numbered, named after the file that changed.
With no `DISPLAY` the script runs the game under `xvfb-run` (how Claude's cloud box works); on a desktop it
opens a normal window you can play in while you edit.

Extra game flags go after `--`: `realm/dev/hot_loop.sh start field -- --zoom=2 --debug`.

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
| **Rust** (`realm/godot`, the RealmLink module) | **relaunch**: `realm/dev/hot_loop.sh rust` | See below |

### Why Rust cannot be swapped under a running game

- Godot 4.7.2 only allows GDExtension reloading inside the editor. A running game refuses it: calling
  `GDExtensionManager.reload_extension("res://realm.gdextension")` in the game prints
  `GDExtension reloading is disabled` (tried 27 Dec 2026, with `reloadable = true` set).
- Even in the editor it would not be safe for this module. On reload godot-rust keeps only `#[var]` properties
  and resets every other field. RealmLink's simulation, socket and `Worker` thread live in plain fields, and that
  thread would be running code from the old module after it is unloaded, which crashes. So `reloadable` stays
  `false` in `realm/client/realm.gdextension`. It was set that way in the first client commit (#97), with no
  recorded reason; this is the reason now.

`realm/dev/hot_loop.sh rust` does the relaunch for you. It runs `cargo build --release` in `realm/godot`, stops
the game, copies the module to a new file and renames it over `bin/librealm_godot.so`, starts the same mode again
and takes a picture. About 7.5 s plus the compile. On Linux, never `cp` straight over a `.so` a running game
has loaded (that can crash it); write a new file and `mv` it. On Windows the game holds `realm_godot.dll`
locked: close the game first, then copy.

## Measured (27 Dec 2026, 4-core cloud box, no GPU, llvmpipe)

| Way | Seconds from edit to picture |
|---|---|
| Relaunch: stop, start server and game, join the field, screenshot | 7.9 |
| Hot reload (`wait` after saving) | 0.7 to 0.9 (reload itself 50 ms) |
| Rust change (`hot_loop.sh rust`, no-op build) | 7.6 + compile |

## Windows

`hot_reload.gd` works the same on Windows (set `HH_HOT_RELOAD=1` and start
`godot --path realm/client` from the editor binary). `hot_loop.sh` uses `setsid` and `xvfb-run`, so on Windows
use Git Bash or WSL, or start the game by hand and watch `%APPDATA%\horde-and-hearth\hot_shots\`.
