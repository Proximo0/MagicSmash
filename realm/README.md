# realm: the crowd test's server side

**Shelved on 27 Nov 2026 (the owner's decision; saved for later in the year). Nothing here is in work and no PC
runs it: see `docs/realm/SHELVED.md`.**

The contract is `docs/realm/crowd_test.md`. Rust, std only (no crates, so cargo never needs the network),
except `godot/`, the Godot native module, which is its own cargo workspace with one crates.io dependency.

- `core/`: the simulation. Whole numbers only (positions `i32` in 1/256 px, time in ticks); struct-of-arrays
  monsters; a counting-sort grid; a flow field refreshed in slices; bulk fighting; spawning out of every view.
  `Field::new(seed, Config { monsters, threads })`, `join`, `leave`, `step(&inputs)`, `hash()`,
  `to_bytes()` / `from_bytes()`. The result is the same for any thread count.
- `server/`: the 20 Hz UDP server (protocol A v0 and v1, protocol B), bots, and `--bench`.
- `gateway/`: `realm-gateway` (accounts, heroes, towns, field tickets and a field host per copy, on one store file) and `realm-soak` (bots through all of it, one `SOAK ok` line). Wire and numbers: `docs/realm/wire.md`.
  The world (the realm clock, copies that open and merge, the queue, vaults, boss news) and `realm-world` (a
  compressed week of bot play, one `WORLD ok` line): `docs/realm/world.md`.
- `loadtest/`: real UDP clients, protocol B followers and lockstep players, and a lossy UDP relay.
- `godot/`: the native module (a GDExtension `cdylib`, gdext `godot` 0.5.5, Godot API 4.7): the class
  `RealmLink`, a lockstep player inside Godot. Its own workspace and `Cargo.lock`.
- `store/`: the store (accounts, heroes, items, stacks, entitlements and the ledger), its own cargo workspace with
  `rusqlite` (bundled SQLite); `store/check.sh`; see `docs/realm/store.md`.
- `client/`: HORDE & HEARTH's realm client, a separate Godot 4.7 project that plays through `RealmLink` (the
  simulation on a worker thread inside the module). The field's scripts are in `client/field/`; see
  `docs/realm/client.md`.
- The lockstep client logic is `server/src/client.rs` (socket-free: the load test and the module both drive
  it) and `server/src/predict.rs` (the hero's prediction and smoothing).

## Build and check

```sh
cd realm
cargo build --release -j3
./check.sh          # cargo test --release, then a 10 s bench with a follower; one summary line
./check_client.sh   # the native module, then the Godot client test against a server, direct and through
                    # a lossy relay (needs godot 4.7 on PATH or GODOT=...); one summary line
```

The native module: `cd godot && cargo build --release`, then copy `godot/target/release/librealm_godot.so`
(Windows: `realm_godot.dll`) into `client/bin/`, where `client/realm.gdextension` points. `check_client.sh`
does both. Godot finds the module through `client/.godot/extension_list.cfg`, which the editor or
`godot --headless --path client --import` writes on the first import.

## Checks on the PC (the MSI)

Every push that touches `realm/` also runs `./check_all.sh` on the MSI (`.github/workflows/runner.yml`, job `msi`):
24 cores, a build folder kept between runs, and the client check with Godot. `realm.yml` on GitHub's machines is still
the check a pull request must pass.

- **Read a result**: on the pull request, the check `runner / msi`; open it and then **Summary** for the three check
  lines, the last line `REALM_CHECK_ALL PASS|FAIL` and the time taken. Its `build cache` step shows sccache's hits.
- **Set up, once**, in a terminal on the MSI (safe to run again; no clone needed):
  `curl -fsSL https://raw.githubusercontent.com/Proximo0/MagicSmash/main/realm/dev/setup_msi_runner.sh | bash`
- **The PC is off or busy**: the run waits in line (GitHub drops it after 24 hours). A newer push to the same branch
  replaces the older run.
- **Who can run code there**: anyone who can push to this repository, so never add a `pull_request` trigger to
  `runner.yml` (the repo is public). Keep *Require approval for all external contributors* on in the repository's
  Actions settings: a fork's pull request can bring its own workflow file, and this is what stops it. The runner also
  refuses any job that is not a push or a manual run.
- **Blender and Godot**: the setup script finds or downloads Godot 4.7.2, looks for Blender (the `blender` program, or a
  python with the `bpy` module) and prints a `MISSING:` line for anything it lacks. Run it again after installing.
- **The speed-ups** (`dev/fast_env.sh`, used by the three check scripts wherever the tools are installed): sccache
  (Apache-2.0), mold (MIT) and, for the tests, cargo-nextest (Apache-2.0 OR MIT), which runs all test files at once
  (`HH_NEXTEST=0` turns that off). Measured 28 Dec 2026 on a busy 4-core cloud box, `CARGO_BUILD_JOBS=2`:

  | what | without | with |
  |---|---|---|
  | run the 674 workspace tests (already built) | 1065 s (`cargo test`) | 607 s (nextest) |
  | build the tests from nothing | 174 s | 136-154 s (sccache, warm); 320 s the first time, filling it |
  | link all 94 programs | 9.0 s (lld) | 8.2 s (mold) |

## Long jobs on the MSI

The same runner takes long jobs (renders, big builds, soak runs): push a branch named `msi-job/<job>` that has a file
`msi-job.txt` at its root (`.github/workflows/msi-job.yml`). The file holds one line, a committed `.sh` or `.py` under
`tools/` or `realm/dev/` and its arguments, and optionally `timeout=<minutes>` (default 60, most 350). The script writes
what should come back into `$HH_JOB_OUT`.

**Start** (the job name is up to you; here `heroes-1`):

```sh
git fetch origin main && git switch -c msi-job/heroes-1 origin/main
printf 'realm/dev/msi_jobs/render_heroes.sh human elf dwarf\ntimeout=60\n' > msi-job.txt
git add msi-job.txt && git commit -m "MSI job: hero sprites" && git push -u origin msi-job/heroes-1
```

**Watch**: `gh api 'repos/Proximo0/MagicSmash/actions/runs?branch=msi-job/heroes-1' --jq '.workflow_runs[0] | [.status, .conclusion]'`

**Read** the results from the branch `msi-results/heroes-1` (`status.txt`, `log.txt`, `out/`):

```sh
git fetch origin msi-results/heroes-1
git show FETCH_HEAD:status.txt          # first line: ok, failed, timeout, cancelled or refused
mkdir -p /tmp/heroes-1 && git archive FETCH_HEAD | tar -x -C /tmp/heroes-1
```

- Push again to the same job branch to run it again; a run still going is stopped. Each run adds a commit of its own
  files to the results branch. Delete both branches once the results are read: they are not to be merged.
- One runner does one job at a time, so a long job makes the checks of other pushes wait.
- **The results are public**, like the repository. A file over 50 MB, or past 300 MB in all, is left out.
- A job is code that runs on the MSI as Curtis's user, with the same rule as the checks: only people who can push can
  start one. The folder rule keeps jobs to reviewed kinds of script; it does not limit what a pusher can put in one.

## Run

```sh
# A server with 1 000 bots and 20 000 monsters; the Godot viewer (or any client) joins beside them.
./target/release/realm-server --bots=1000 --monsters=20000 --rally=0.3 --threads=2

# Real clients: 200 protocol A v0 players, and 50 v1 players plus a protocol B follower.
./target/release/realm-loadtest --clients=200 --proto=a0 --secs=15
./target/release/realm-loadtest --clients=50 --proto=a1 --follow --secs=15

# Lockstep players (they join, their inputs enter the stream, they follow the whole field and predict
# their hero) and a follower, through a relay that drops 5% and delays 80 +- 20 ms each way.
./target/release/realm-loadtest --relay=7778 --to=127.0.0.1:7777 --loss=0.05 --delay-ms=80 --jitter-ms=20 &
./target/release/realm-loadtest --server=127.0.0.1:7778 --players=4 --follow --secs=20

# The game window: arrows or WASD move, Space/E/R the skills, F banks, 4/5/6 potions, Z X C V pick a card,
# 1/2/3 zoom 1/2/4, F3 the numbers (docs/realm/client.md).
godot --path client -- --server=127.0.0.1:7777
# Scripted: a screenshot and numbers per zoom, then stats.json; --zoom=8 shows a whole rally's horde.
godot --path client -- --server=127.0.0.1:7777 --bot --shots=/tmp/shots --secs=5
godot --path client -- --server=127.0.0.1:7777 --shots=/tmp/horde --secs=5 --zooms=8

# No sockets: simulate and encode A v0, A v1 and B for every bot as if each were connected.
./target/release/realm-server --bench --bots=1000 --monsters=20000 --rally=0.3 --threads=1 --ticks=300 --follow
```

### Server flags

| flag | default | meaning |
|---|---|---|
| `--port=P` | 7777 | UDP port |
| `--seed=S` | 1 | field and bot seed |
| `--bots=N` | 0 | bot players, joined at tick 1 |
| `--monsters=M` | 20000 | the monster count spawning keeps |
| `--rally=0.3` | 0.3 | share of bots that join near and stay around the centre (the dense fight) |
| `--threads=T` | 1 | worker threads for move, fight and the bench encoders (never changes the hash) |
| `--report=secs` | 5 | a table row every this many seconds of game time |
| `--ticks=N` | bench 600, server forever | stop after N ticks |
| `--bench` | | no sockets: as fast as possible, every bot measured as a client |
| `--follow` | | bench only: an in-process protocol B follower joins after warmup and checks hashes |
| `--zoom=Z` | 1 | bench only: the zoom every bot asks for (1, 2 or 4) |
| `--warmup=N` | 100 | bench only: ticks left out of the numbers (the first spawn burst) |

### Load test flags

`--server=127.0.0.1:7777`, `--clients=N`, `--proto=a0|a1`, `--follow`, `--players=N` (lockstep players,
HELLO proto 4), `--secs=10`, `--threads=1` (each follower's), `--zoom=1`. It exits 1 if a snapshot fails to
decode or check, or a protocol B client saw a hash differ, no hash at all, or a datagram that did not parse.
Each B client prints one line: bytes a second in (whole seconds after the join download) and out, CPU a
tick, `stall_ms max` (the longest wait between two applied ticks) and, for a player, `mispredicts` (confirmed
ticks where the hero was not where it had been predicted, out of those checked).

Relay mode: `--relay=PORT --to=HOST:PORT [--loss=0.05] [--delay-ms=80] [--jitter-ms=20] [--seed=1]
[--secs=N]`. Each client gets its own upstream socket; every datagram either way is dropped with chance
`loss` or delivered after `delay-ms` plus or minus up to `jitter-ms` (one way). It runs until stopped (or
`--secs`) and prints what it forwarded and dropped every 10 s.

## Reading the table

One row per report window. Times are milliseconds per tick, `mean/p99`:

- `tick`: the whole server tick (bots + simulation + every encoder). The budget at 20 Hz is 50 ms.
- `flow move grid fight spawn input`: the core's phases. `bots`: deciding the bots' inputs.
- `encA0`: building every client's view and coding it as A v0 (on snapshot ticks only, 10 a second, so the
  mean is half the snapshot-tick cost). `encA1`: coding the same views as v1. `encB`: the B record and packing.
- `A0 A1 B B/s`: payload bytes per second per client (`mean/p99` over clients and seconds; add 28 bytes of IP
  and UDP header per datagram for the wire). The bench codes v1 against the snapshot before last (a client
  acknowledging about 200 ms late) and sends each B tick twice (an ack one tick behind).
- `mon view`, `ply view`: monsters and players (near + crowd) in a client's view.
- `join B`: bytes a protocol B client downloads to join. `follow ms`: the follower's CPU per tick (1 thread).
  `hash`: `ok n` when the follower matched the server on all n hashes (one every 20 ticks).

The last line, `BENCH ...`, carries the final hash: the same command with a different `--threads` must
print the same hash.

## Choices the contract left open

All numbers are in `core/src/tables.rs` and the constants at the top of `core/src/lib.rs`.

- Monsters: speed 20 to 70 px/s, health 20 to 120 (elite one in 50, health x4, XP x3); contact radius
  20 px, damage every 10 ticks; a hit staggers 2 ticks. A monster more than 64 flow cells (2 048 px) from
  every player is recycled so spawning puts it back near someone.
- Classes: area radius 48 to 120 px, cooldown 10 to 16 ticks, bolt reach 160 to 400 px. Level adds 5 %
  damage up to x3. The skill bit: a double-radius, triple-damage area hit, 5 s cooldown.
- Movement: an 8-neighbour breadth-first search, 32 768 cells a tick (a full refresh every 8 ticks); within
  2 cells of its player a monster steers straight at it; a cell holding more than 6 counts against a
  neighbour like half a step uphill per extra monster.
- Spawning: 16 tries per monster, at most 1 024 failures a tick; the view kept clear is 480 x 270 (zoom 1).
- Joins: a joining player gives its position (bots spread over the field, rally bots near the centre,
  network players within 200 px of it). The respawn point is the centre.
- HELLO `proto`: 1 is A v0 (the contract), 2 is A v1, 3 is a B follower (no player), 4 is a B lockstep
  player. Packing of v1 and B: see the top of `server/src/snap.rs` and `server/src/lockstep.rs`.
- Lockstep players: each INPUT carries a seq and repeats the 3 moves before it; the server queues them (at
  most 3 waiting) and uses one a tick, so jitter does not make it skip or double an input. Every B send to a
  player starts with the seqs in force at the unacknowledged ticks (`0x92`), which is what the prediction
  replays from. The shown hero closes a prediction error at 1 px a tick beyond its own step and jumps only
  for an error over 64 px (a respawn).
- Loss: nothing extra. Every B datagram already repeats every tick the client has not acknowledged, so a
  lost one costs one tick (50 ms) of waiting: the next datagram brings it.
- The module draws through two bulk buffers (`monster_buffer`, `player_buffer`: a MultiMesh's floats with
  the offset back to the previous call per figure) so the shader glides every figure between ticks with no
  GDScript per figure; `monsters_in` and `players_in` are the plain sorted reads. No cap on either.

## Hosting on a Windows PC

The CI (`.github/workflows/realm.yml`) builds `realm-server.exe` and `realm-loadtest.exe` for Windows and
uploads them with `run_server.bat` as the artifact `realm-server-windows`. Unzip it anywhere and double-click
`run_server.bat`: a server on UDP port 7777 with 200 bots and 8 000 monsters, a report line every 10 seconds,
and the window stays open when it stops. Extra flags pass through (`run_server.bat --bots=500 --threads=4`).

- **Firewall**: the first start asks Windows Defender Firewall about `realm-server.exe`; allow it on private
  networks. Without the prompt, add an inbound rule for **UDP port 7777** (Windows Security, Firewall,
  Advanced settings, Inbound Rules, New Rule, Port, UDP, 7777).
- **Players on the same network** (the same router) connect to this PC's local address, shown by
  `ipconfig` as the IPv4 address (for example `192.168.1.20`): `--server=192.168.1.20:7777`.
- **Friends outside the house** connect to the router's public address (any "what is my IP" page), and the
  router must forward **UDP port 7777** to this PC's local address (the router's settings page, "port
  forwarding" or "virtual server"). Give the PC a fixed local address (a DHCP reservation in the router) so
  the forward keeps pointing at it. A connection through a carrier-grade NAT (some mobile and fibre
  providers) cannot be forwarded; then a rented server is the way.
- Only UDP 7777 is used; nothing else needs opening. Change it with `--port=P` (and forward that instead).

## Linux builds

The same CI run builds Horde & Hearth for Linux (x86_64): four artifacts beside the Windows ones. Each holds one
`.tar.gz`, because an artifact is a zip and that zip drops the run permission. Unzip it, then `tar -xzf` the file inside.

| artifact | inside |
|---|---|
| `realm-client-linux-<ver>` | the release client: `HordeAndHearth.x86_64` (the game's files are inside it) and the native module `librealm_godot.so`, which stays beside it |
| `realm-playtest-linux-<ver>` | the debug client with `play.sh` and `README.txt` (`realm/playtest`): `./play.sh` finds the home server and starts the game, as `Play.cmd` does on Windows |
| `realm-server-linux-<ver>` | `realm-server`, `realm-loadtest`, `realm-gateway`, `realm-store` and `run_server.sh`, which is `run_server.bat` for Linux (`./run_server.sh --bots=500 --threads=4`) |
| `realm-host-linux-<ver>` | the host folder `realm-ops package` makes (`docs/realm/ops.md`): `start.sh`, `ops.sh`, `realm.service`, `ops.conf`, `releases/<ver>/` |

- **Where they run**: on glibc 2.31 and newer (Debian 11, Ubuntu 20.04 and anything later) and inside the Steam Linux
  Runtime 3 ("sniper"), the container a native Linux game on Steam runs in when it asks for it. The `linux` job builds
  and tests inside that runtime's SDK image (`registry.gitlab.steamos.cloud/steamrt/sniper/sdk`, Debian 11). Built on
  the runner itself (Ubuntu 24.04) the gateway, the store and `realm-ops` ask for glibc 2.39 and the server and the
  module for 2.34, and a program does not start on an older glibc than it asks for.
- **`./glibc_check.sh 2.31 FILE...`** names each program that asks for a newer glibc than the limit, and fails if there
  is one. CI holds every file it ships to 2.31 (Godot's own export template asks for 2.28).
- **Without the container** (`./build_old_glibc.sh [2.31] [OUT_DIR]`): the same floor on any Linux PC, and CI's
  fallback. cargo-zigbuild (MIT) links with zig (MIT), which carries every glibc's symbol versions and links against
  the one asked for (`--target x86_64-unknown-linux-gnu.2.31`). Both come pinned by SHA-256:
  `python3 -m venv ~/zig && ~/zig/bin/pip install --require-hashes --only-binary :all: -r zigbuild.requirements.txt`,
  then `PATH=~/zig/bin:$PATH ./build_old_glibc.sh`. It builds the three workspaces, copies the module and every
  program to OUT_DIR (default `../build/realm-linux-glibc2.31`), holds each to the floor and prints one
  `REALM_OLD_GLIBC ok ...` line. CI's `linux-zig` job runs it when `linux` fails (Valve's registry not answering, or
  anything else) and when a run by hand ticks `zig`; it uploads the same artifact names, so `client-linux` and
  `same-hash` go on. Measured 11 Dec 2026 on Ubuntu 24.04: every file asks for glibc 2.30 at most (the plain build:
  2.34 to 2.39), the zig-linked server ends the bench on the plain build's hash, `realm-ops rehearse` passes, and the
  release client drew a field with the zig-linked module and server (`smoke_client.sh`).
- **Proof in CI** (`client-linux`): each client kit is unpacked as a player gets it and started with
  `--headless --quit-after 300`. The job fails unless the module's line `Initialize godot-rust` is printed and no
  engine error is. Then the release kit draws: `./smoke_client.sh CLIENT_DIR SERVER [SHOTS_DIR]` plays three seconds
  of a field against a `realm-server` on OpenGL (under `xvfb-run` when there is no display) with `--verbose`, and
  fails on any `GL ERROR` line (a texture the graphics driver refused: the monster atlas that drew black boxes),
  shader error or script error. One `REALM_SMOKE ok ...` line; the screenshots are the artifact
  `realm-client-linux-smoke-shots`.
- **By hand**: with the module in `client/bin/`, the project imported (`./check_client.sh` does both) and Godot's Linux
  export templates installed, `mkdir -p ../build/realm-client-linux`, then
  `godot --headless --path client --export-release "Linux" ../../build/realm-client-linux/HordeAndHearth.x86_64`
  (the "Linux" preset in `client/export_presets.cfg`; `--export-debug` makes the playtest build, the only one that
  honours `--dev-cert`). Godot copies the module beside the program.
- **As an app for the owner's own store** (a signed Flatpak repository; asked for on 11 Dec 2026): `packaging/flatpak/`.
  `build_repo.sh` turns the client kit into a signed repository and the one-click install files; its `README.md`
  says how a store build reaches the server and what is still unchecked.
- **Hosting on a Linux PC**: the Windows notes above hold (players' addresses, UDP 7777 forwarded on the router).
  `hostname -I` shows this PC's local address; where `ufw` is on, `sudo ufw allow 7777/udp`.
