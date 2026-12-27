# Free AI game tools for Claude Code

Tools that let Claude run the game, read the Rust code, make sound effects, and follow two game-dev guides.
All are free and allow commercial use. Each was read before it was added (licence, network use, what it runs).

## Set up a PC (Linux)

From your clone: `bash tools/ai/install_ai_tools.sh` (add `--with-godot-ai` for the optional editor tool).
Safe to run again: it skips what is already there. It asks for sudo only to install git or Node.js with your
package manager (apt, dnf or pacman). It prints one line per step and ends with `AI_TOOLS ok` or `AI_TOOLS FAIL`.
It does not install rustup, uv or Godot itself; when one is missing it says so.

Then start `claude` in the repo. The first time, Claude Code asks you to approve the project's MCP servers
(`.mcp.json`): approve them. `/mcp` inside Claude shows which ones are connected.

Windows: not covered. `.mcp.json` launches `npx` and uses `${HOME}`, which need changes on native Windows
(`cmd /c npx`, a `HOME` variable). Use these tools from a Linux PC or WSL.

## The tools

| Tool | Licence | What it does | Where it lives | Ask Claude, for example |
|---|---|---|---|---|
| `godot` MCP: [godot-mcp-runtime](https://github.com/Erodenn/godot-mcp-runtime) 4.0.1 | MIT | Runs the Godot project, takes screenshots, sends input, reads the scene tree and UI, runs a GDScript snippet in the running game, edits scenes headless | `.mcp.json` (npx, pinned) | "Use the godot tool to run the game and take a screenshot of the title screen." · "Start a run with the godot tool, press the fire key for 3 seconds, and tell me what the debug output says." · "List the UI elements on the lobby screen." |
| `rust-analyzer` MCP: [rust-analyzer-mcp](https://github.com/zeenix/rust-analyzer-mcp) 0.4.0 | MIT | Go-to-definition, references, hover types, diagnostics and rename for the Rust crates in `realm/` (Horde & Hearth) | `.mcp.json`, binary from `cargo install` | "With rust-analyzer, find every caller of this function in realm/core." · "Show rust-analyzer's diagnostics for realm/server." |
| `bfxr` MCP: [bfxr2-mcp](https://github.com/avi892nash/bfxr2-mcp) at `aee6536` | MIT (synth: [bfxr2](https://github.com/increpare/bfxr2), MIT) | Makes retro sound effects (jump, hit, pickup, explosion, laser), changes their settings, exports WAV | clone in `~/.local/share/claude-tools/bfxr2-mcp`, never in the repo | "Make three short, punchy hit sounds with bfxr and save them as WAV in /tmp/sfx so I can listen." |
| Skill `game-feel` ([awesome-gamedev-agent-skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills)) | Apache-2.0 | A guide to juice: screen shake, hit-stop, tweens, squash and stretch, knockback, a reduce-shake option | `.claude/skills/game-feel/` | "Use the game-feel skill: the Fireball hit feels weak, suggest changes." |
| Skill `godogen-godot` ([godogen](https://github.com/htdt/godogen)) | MIT | Godot GDScript traps that fail silently: building scenes from scripts, typing, headless build gates, movie-writer capture | `.claude/skills/godogen-godot/` | "Following godogen-godot, write a script that builds this scene and checks no nodes were dropped." |
| Optional: `godot-ai` MCP: [godot-ai](https://github.com/hi-godot/godot-ai) 4.6.1 | MIT | Drives the open Godot editor: nodes, scenes, inspector, running the game from the editor | per PC only: `--with-godot-ai` | "With godot-ai, open the arena scene in the editor and select the HUD node." |
| Optional: LibreSprite MCP ([LibreSprite](https://github.com/LibreSprite/LibreSprite)) | GPL-2.0 (the editor; your art is yours) | Reads and edits pixels, palette and layers of the sprite open in LibreSprite | not installed by the script | "Using libresprite, read the palette of the open sprite." |

### Notes per tool

- **godot**: screenshots, input and `run_script` need a display. On a desktop that is already true; on a headless
  box start Claude under `xvfb-run -a -s '-screen 0 1280x720x24' claude`. Set `GODOT_PATH` to the Godot binary
  if `godot` is not on PATH. While a game runs it adds an `McpBridge` autoload to the project's `project.godot`
  and takes it out on stop, and on first use it adds a `.mcp/` line to `.gitignore` and writes into `.mcp/`.
  Never commit the autoload line; the `.gitignore` line is fine to commit. `run_script` runs any GDScript Claude
  writes, with your user's rights: keep tool approval on. No telemetry, loopback only.
- **rust-analyzer**: needs rustup (`rustup component add rust-analyzer` is done by the script). It points at
  `realm/` and starts rust-analyzer only when first asked, so it costs nothing while Horde & Hearth is shelved.
  `realm/godot` and `realm/store` are separate workspaces; ask it to switch (`rust_analyzer_set_workspace`).
- **bfxr**: if the clone is missing (script not run on this PC), the `bfxr` server fails to start and `/mcp`
  shows it as failed; nothing else breaks. It returns WAV data; ask Claude to save it. The script pins
  bfxr2-mcp and its `bfxr2` git dependency to fixed commits (upstream leaves `bfxr2` floating, and bfxr2-mcp
  `eval`s its files) and installs with `npm ci --ignore-scripts`.
  The same clone also serves `tools/sfx/bfxr_sfx.mjs`, which makes Horde & Hearth's bfxr sounds from a fixed table
  without the MCP (`node tools/sfx/bfxr_sfx.mjs`; `realm/client/audio/sfx/SOURCES.md`).
- **godot-ai** (optional): copies the addon into `addons/godot_ai/` of your clone, adds that path to
  `.git/info/exclude` (local, never committed), and adds a local-scope MCP entry (`claude mcp add --scope local`)
  with telemetry off (`GODOT_AI_DISABLE_TELEMETRY=true`, `DISABLE_TELEMETRY=true`, `--disable-telemetry`).
  It needs [uv](https://docs.astral.sh/uv/) 0.9.25 or newer and the Godot editor open with the plugin enabled.
  Enabling the plugin writes an `[editor_plugins]` line into `project.godot`: do not commit it. In its dock, turn
  off telemetry and "Keep this project's clients up to date", and do not press Update (the version is pinned
  here). Another project: `--godot-ai-project realm/client`. Take it away: `--remove-godot-ai`.
  It lives inside the game folder, so Godot sees its scripts on that PC; remove it before a release build there.
- **LibreSprite** (optional): a free editor with a built-in MCP server script, `data/scripts/mcp-server.js`
  (check your release ships it). Run `libresprite --batch --script data/scripts/mcp-server.js`, note the port it
  prints (9000-9099), then `claude mcp add --scope local --transport http libresprite http://127.0.0.1:<port>/mcp`.
  Loopback only, no login; use its READ_ONLY setting unless you want edits. 11 tools only.
- **game-feel** mentions sibling skills (`camera-systems`, `audio-design`, `platformer`) that are not installed.

## Live edit loop (Horde & Hearth)

`realm/dev/hot_loop.sh start field`, then save a `.gd` and run `realm/dev/hot_loop.sh wait`: the running game
reloads the script and saves a screenshot. No relaunch, under a second per change. Rust changes still need a
relaunch (`hot_loop.sh rust`). How it works and what reloads live: [hot_reload.md](hot_reload.md).

## Skipped, and why

- **rust-skills** (actionbook): no LICENSE file in the repo, so no permission to use it. It also runs
  `npx @actionbookdev/mcp@latest` (new remote code on every start) and a hook that pushes text into most prompts.
  rust-analyzer-mcp does the useful part.
- **bfxr-mcp** (zaynabed): the wrapper has no licence file (only the bundled synth does). bfxr2-mcp is used instead.
- **aseprite-mcp**: the wrapper is MIT, but it needs Aseprite, which is paid (a self-build is under Aseprite's EULA,
  not an open licence). LibreSprite cannot run it: aseprite-mcp drives Aseprite's Lua scripting, and LibreSprite
  scripts in JavaScript.
- **gd-agentic-skills** (LGPL-3.0): commercial use is allowed, but its template `.gd` scripts are LGPL code;
  copied into the game they would bring LGPL terms into a closed-source game. Held back for Curtis to decide.
  If wanted, add one or two skills at a time, never all 184.
- **godogen's paid-API parts**: `asset-gen` (OpenAI, xAI, Google, Tripo, all paid, with API keys) and `setup.md`
  (tells the agent to install the newest Godot, .NET and other toolchains on its own). Left out of
  `godogen-godot`; see its `NOTICE`.

## Updating a pin

Each version or commit is pinned in `.mcp.json` (godot-mcp-runtime) or at the top of
`tools/ai/install_ai_tools.sh`. To move one: read the new version's changes and licence, change the pin, run the
script, and check `/mcp` in Claude. Never switch a pin to "latest".
