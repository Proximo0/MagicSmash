# Running the realm (job O1)

What exists: `realm/ops/` (crate `realm-ops`: the hooks the gateway and hosts call, the watchers, and the `realm-ops`
program), `realm/ops/host/` (scripts and the systemd unit that go in the host package), small hooks in
`realm/gateway` and `realm/server`, the station word `ops`, and a Windows CI step. Every setting is in
`realm/ops/src/config.rs` (`SETTINGS`, with its default and its explanation); `realm-ops config-template` prints the file,
and the package ships it as `ops.conf`. This page is the why and the how.

## The host package (one folder)

```
ops.conf              every setting, documented       start.cmd/.ps1 stop.cmd/.ps1 restart.cmd ops.cmd/.ps1 install-task.ps1
releases/V/           realm-gateway realm-server realm-ops realm-store release.txt (version=, schema=)
current  previous     text files naming a release     realm.service (systemd)  start.sh ops.sh drill.sh/.ps1  README.txt
data/ backups/ logs/  the store and its side files; backups; realm.log (rotated), supervisor.log, console.log
```
`realm-ops package --bins=DIR --out=DIR --version=V --host=realm/ops/host` makes it (CI's Windows and Linux jobs do, as artifacts);
without `--host` it makes just a release folder to `install` on a running host. The programs are the same on both
systems; only the scripts differ. The supervisor (`realm-ops run`, started by `start.cmd`, `start.ps1`, `start.sh` or
systemd) reads `ops.conf`, starts `releases/<current>/realm-gateway` with the matching flags and `--ops-conf`, restarts
it when it dies (1 s, doubling to 30 s, reset after a minute of life) and raises `host-death`. `running` holds its pid;
`stop` and `restart` are files the CLI drops, so every launcher works the same way. On either, the supervisor asks the
gateway to stop by dropping `gateway.stop` in the host folder (std has no graceful signal; the gateway watches the file
beside its `--ops-conf`, or `--stop-file=PATH`, and with neither watches nothing; a request left from before is cleared
when it starts): it banks every hero in a field with her whole haul and her class XP
(`Leave::Shutdown`, as `Gateway::shutdown`), ends its hosts and exits 0, logging `realm_stopping` and `realm_stopped`.
A gateway still running after 20 s (`supervise::STOP_GRACE`) is killed (`gateway_stop_forced`). `realm-ops stop` returns
once the supervisor has ended (at most 25 s; realm.service's `TimeoutStopSec` is 40), and exits non-zero saying so when
the gateway had to be killed (the supervisor leaves `stopped` = `clean` or `forced` in the host folder). Measured: 1,000
host-played heroes in a field are banked and stopped in about 0.5 s (`gateway/tests/world.rs`
`a_stop_banks_every_hero_in_the_fields_in_time`), so the grace is a constant, not a setting. A kill (SIGKILL, a crash, a forced
stop) still loses only the unbanked hauls: everything banked is already in the store (`gateway/tests/kill.rs`, both tests).
`install-task.ps1` registers a logon task so Curtis's PC brings the realm back after a reboot.

## Logs, metrics, alarms

- Logs: `TIMESTAMP LEVEL event key=value ...` (`log.rs`), to `logs/realm.log`, rotated at `log_max_mb` (10) keeping
  `log_keep` (10) files: 110 MB at most. The supervisor has its own file so two processes never rotate one.
- Metrics on `127.0.0.1:metrics_port` (7790), loopback only (the server also refuses non-loopback peers):
  `/metrics` (Prometheus-style lines), `/status` (the page: uptime, players, per field copy heroes and tick p50/p99,
  store write p50/p99 and in flight, errors, refusals, backups, kill switches), `/health`. `realm-ops status` prints it.
  Tick time is the field host's whole tick (simulate + encode + send), per field kind; store write latency is timed
  around every gateway command through the writer thread (`metrics::store_call`); queue is the store requests in flight.
  Series are the last 2 048 samples (102 s of ticks), so p50/p99 describe now, not the whole uptime. "Players" counts
  heroes in fields (town rooms are the gateway's).
- Alarms (`alarm.rs`, once a second): `tick-budget` when the p99 of a field's last 200 ticks is over `tick_budget_ms`
  (50 = the 20 Hz period; needs 100 samples), `host-stall` when a field host has not finished a tick for `stall_secs`
  (10), `store-errors` at `store_error_limit` (5) failed store commands in a minute, `backup-failed`, and the supervisor's
  `host-death`. Each is a log line (`ERROR ALARM kind=... msg=...`) every time and a run of `alarm_hook` (arguments
  kind, message; `ALARM_KIND`, `ALARM_MSG`; `.ps1`, `.cmd` and executables) at most once per kind per
  `alarm_cooldown_secs` (300). Samples of both hooks are in `host/`.

## Backups and the restore drill

`backup_every_mins` (60) backs up with SQLite's online backup (play goes on), to `realm-YYYYMMDD-HHMMSS.part`, then
opens the copy fresh and runs the store's full `verify` (every invariant, the ledger replayed) before renaming it; a copy that does not verify
is deleted and is an alarm, never kept. Every side file in `realm_ops::sides::SIDES` is copied beside it: `.secret`,
`.admin`, `.social`, `.bosskills`, `.switches`, `.homes` (who owns every house), `.epoch` (the realm clock's start: every
tide) and `.social.words`; restore copies them back. The writers name these files through `sides::side`, and
`ops/tests/sides.rs` fails on a `<db>.x` path built anywhere else, so a new kept file cannot miss the backup.
Kept: the newest `backup_keep` (48 = two days hourly) plus the first backup of each of the last `backup_daily_keep` (14) days.
The first backup after a start is due by the clock's own schedule (a restart does not skip an interval), at least a minute in.
`realm-ops restore [file]` (realm stopped: refused while `running` exists) verifies the backup, moves the live store and
its WAL aside as `realm.db.before-restore-STAMP` (never deleted: undoing a restore is a rename), copies the backup in and
verifies the digest of items and stacks equals the backup's. The side files end exactly as the backup has them: each
live one is moved aside as `realm.db.before-restore-STAMP.<ext>`, then the backup's is copied in; one the backup lacks
is not left live and the restore says so (`NOTE the backup has no .homes ...`: a backup made before houses were backed
up restores with every house unowned, the old registry kept aside). `realm-ops drill` restores the newest backup to a scratch
file and verifies it while the realm runs; `drill.sh`/`drill.ps1` are for cron or Task Scheduler (weekly).
A store one schema behind this build (a pre-switch backup) cannot use the newest-tables verify: it gets SQLite's
`quick_check`, and the older release's own `realm-store verify` is the full check (`backup::check`).

## Kill switches

From the admin console (`kill WHAT`, `revive WHAT`, `switches`; WHAT = `login`, `trade`, `market`, `field N`, `all`), or
`realm-ops kill login` from the host (it talks to the loopback admin port with the token in `data/realm.db.admin`).
Login closed: new logins get `DISABLED`; players already in stay. Trade frozen: invite, accept, offer and confirm are
refused (cancel and view still work, so an open trade can be undone). Market frozen: listing and buying are refused (cancel
and browse still work). Field N stopped: no new tickets (`NO_FIELD`); heroes inside finish and bank. `all` throws every
switch and all six fields. They are atomics (`switches.rs`) saved to `<db>.switches`, so a restart in an incident does not
quietly reopen what was closed, and every change is in the moderators' admin log.

## Pulling the rug (bot and farm accounts, by hand only)

Curtis's tool for farms: trace, lock, shadow, claw back, ban waves. Nothing in the realm runs these on its own; there
are no automatic bans. `realm-ops` (code `realm/ops/src/rug.rs`) uses the store's own operations as the server
(`trace`, `trace_forward`, `clawback_plan`, `clawback`, `apply_flags`), so every change leaves its ledger rows (CLAWBACK
rows with `clawback #A by OP: REASON`, one FLAGS row per account with `rug ACTION by OP: REASON`). Every change is a
dry run that prints what it would do until you add `--yes`.

How it reaches the store. The store has one writer, the running gateway (it keeps the ledger's next seq in memory),
so another process must never write a live store. While the realm runs, `realm-ops` sends the line to the gateway's
admin console over the loopback admin port (`admin_port` in ops.conf, token in `data/realm.db.admin`, as `kill` does);
the console runs it as `rug ...`, writes it to the moderators' admin log, and throws a banned account's heroes out.
Files (a plan file, a wave file) are read by `realm-ops` and sent inline. With `--db=FILE` it opens that store itself:
a stopped realm, or a backup copy to look at in peace (`realm-ops` refuses `--db` on the live store while `running`
exists). From the console itself: `rug trace 12`, `rug plan 12 --since=7d`, and so on (`--key=value` form, reason last).

```
realm-ops trace 12                     # account 12 (or #12): items it minted and who holds them, per stack kind
                                       # minted/spent/held, received from and sent to whom, items it holds that
                                       # were minted for others, onward moves (--depth 3); --json for a tool
realm-ops trace hero:Farmer            # the hero's account;  trace item:5  one item's owner and path
realm-ops plan 12 --since 7d           # what a clawback would take (items, stacks, totals); changes nothing
realm-ops plan 40 --origin 12          # only the part of farm 12's plan that buyer 40 holds now
realm-ops plan 12 > farm12.plan        # the output is a plan file: edit out lines you do not want taken
realm-ops clawback 12 --plan-file farm12.plan --reason "gold farm, ticket 88"          # dry run
realm-ops clawback 12 --plan-file farm12.plan --reason "gold farm, ticket 88" --yes    # removed, missing, shortfall
realm-ops flag 12 lock --reason "gold farm" --yes      # lock | shadow | ban (forever) | clear (flags and ban)
realm-ops wave ring.txt ban --reason "farm ring" --yes # one account per line (12, #12 or a hero name); one line
                                                       # per account, bad lines named, a total; one transaction
```

`--since` takes `seq:N`, a UTC date (`2026-11-20`, `2026-11-20T18:00`), unix ms, or a span back from now (`7d`,
`12h`, `30m`); it becomes the last ledger seq before that time (`read::seq_before`). The order that works: `trace`
the farm, `wave FILE lock` the farm and its buyers (value stops moving), `plan` and keep the file, `clawback` it,
then `wave FILE ban` or `clear` on review. A plan reaches one hop for coin (see store.md); widen it by hand from
`trace --depth`. `realm-gateway admin --db=...` has the older moderator words (`flag NAME FLAGS`, `banwave FLAG SPAN`).
Proof: `realm/ops/tests/rug.rs` (a farm mints and trades to a buyer who banks some: trace, plan, dry run digest
unchanged, clawback with ledger rows, flags set and cleared, a wave of three with one bad line) and the console test
`rug_through_the_console` in `realm/gateway/src/social/admin.rs`.

## Release and rollback

`install DIR` copies a release folder to `releases/V` (a version is never overwritten). `switch V` writes the two pointer
files and nothing else: the store is never touched. It refuses a release whose `schema` is older than the store's
(the newer program may have migrated it; an old program cannot read it), and takes a verified pre-switch backup of the store into
`backups/pre-switch/` first (nothing switches if that fails). Then `restart` runs it. `rollback` is `switch previous`.
When the store has moved to a newer schema, a plain rollback is refused with the way out: stop the realm and
`rollback --restore-pre-switch`, which restores the backup taken before the switch that migrated it (play since is lost, which is the
price; the message says so). `release.txt` is written by `package` from the store crate's `schema::STEPS`.

## Friends server login

For a realm on the home PC that friends and family reach from the internet. Without it the only login is
`--dev-login` (any name, no password): anyone who finds the port could play as anyone. Code: `realm/gateway/src/login.rs`;
tests: `gateway/tests/login.rs`, `store/tests/schema.rs` (schema 15), the shell test's friends sign-in.

**Turn it on.** Make a text file of invite codes, one a line (blank lines and `# notes` are skipped), e.g.
`data/invites.txt` holding `FAMILY-7Q4K`. Use capitals, digits and `-` so a code can be typed on the sign-in board.
Then start the gateway with TLS and the file:
```
realm-gateway --db=data/realm.db --tls-cert=fullchain.pem --tls-key=privkey.pem --invite-file=data/invites.txt --admin-port=7701
realm-gateway --db=data/realm.db --dev-cert --invite-file=data/invites.txt --admin-port=7701      (a self-signed certificate)
```
or in `ops.conf`: `invite_file = data/invites.txt` (with `tls_cert`/`tls_key` or `tls_dev_cert = yes`). The gateway
refuses `--invite-file` without TLS (`--plain`), so a password never crosses the network in clear text. The file is
read again at every sign-in that needs a code: add a code or take one out (to retire it) without a restart. A code
may be shared by several people (one for the family); a code only makes a new account, it never opens an existing one.

**What a player does.** On the sign-in screen: NAME, PASSWORD (drawn as stars), and the first time the INVITE CODE.
A new name with a password and a valid code makes the account; after that the name and password are enough (the name in
any case; the password exactly as typed, 8 to 128 characters). The client remembers the name, never the password. The
errors say WRONG PASSWORD, A NEW ACCOUNT NEEDS AN INVITE CODE, THAT INVITE CODE IS NOT VALID, or TOO MANY TRIES: WAIT N MIN.

**Reset a friend's password** (she forgot it): with the realm running,
```
realm-gateway admin --connect=127.0.0.1:7701 --token-file=data/realm.db.admin reset-password ANN
```
(or `admin --db=data/realm.db reset-password ANN` while the realm is stopped). ANN is her login name, one of her heroes'
names or `#ACCOUNT`. The next sign-in as ANN sets a new password, with no code needed, so tell her to sign in soon. An
account that never had a password (a dev login of local play) has nothing to reset and is refused. The reset is in the
operators' log (`admin log`).

**Safety.**
- Passwords are kept only as PBKDF2-HMAC-SHA256 hashes, 600,000 rounds, a random 16-byte salt each (ring, the TLS
  library already in the gateway; no new crate), in `accounts.pass` (store schema 15). They are never logged; the
  checks compare in constant time (the hash with ring's `pbkdf2::verify`, invite codes byte by byte with no early out).
- Failed tries (a wrong password or a wrong code) are counted per login name (5) and per IP (20) in a 15-minute window;
  past either the name or the IP is refused until the window ends (`login_failed`, `login_slowed` log lines). A right
  password clears the name's count. The flood limits above still apply to the connections themselves; turn them on too.
- `--dev-login` may stay on for local play: with `--invite-file` it is served only to this PC (a loopback address). An
  old dev account (e.g. Curtis's own) is claimed from elsewhere only with a code: sign in once with its name, a new
  password and a code, and its heroes are kept.
- Steam login is still a stub; this is the login until it comes.

## Flood protection

`flood.rs`, fixed windows of `flood_window_secs` (10): gateway TCP per IP, `flood_conn_per_ip` simultaneous connections,
`flood_conn_rate` new connections a window, `flood_pkt_rate` requests a second (averaged over the window, so a burst of one
window passes); field UDP per session (IP and port: one client socket), `flood_udp_rate` datagrams a second. Over a limit
the IP (or session) is refused entirely for `flood_ban_secs` (60) and the line `flood_ban` is logged. All are 0 (off) by
default, so the soak and tests are untouched. `flood_exempt` (127.0.0.1, ::1) applies to TCP only: behind a playit.gg
tunnel every player arrives from the agent on 127.0.0.1, so the TCP limits cannot tell them apart (TLS, the password and
the invite codes guard the login there), while UDP still limits each session on its own. Suggested public values (in each setting's text): 20, 10, 100, 400.
Why 400 UDP/s: a client sends 20 a second per hero, so a household of a few passes; a flood does not.

## Playtest on the home PCs

Curtis plays against the same LAN host (`lanhost` on ubuntu). Code: `realm/playtest/` (`play.ps1`, `play.sh`,
`README.txt`, `Play.cmd`) and the station job `tools/station/jobs/playkit.sh`.
- The launcher reads `lan/host.txt` from `station-results` (public raw URL), waits for `state=live` with 10+ minutes
  left, saves the published certificate and starts the client with `--gateway=IP:7700 --dev-cert=PEM`. Only a debug
  build honours `--dev-cert` (`gw_link.gd`), so the release export cannot be used for this.
- **On a station PC:** `queue.sh add kind=shell args=script=playkit needs=<machine> priority=9` builds the native module,
  copies the client to `~/HordeAndHearthPlay/client`, imports it and puts "Play Horde and Hearth" on the desktop (a
  `.cmd` on Windows, a `.desktop` on Linux) that runs the station's own Godot editor binary. Re-run it to update.
- **Anywhere else:** the CI artifact `realm-playtest-windows-<ver>` (a debug export plus `Play.cmd`), or on Linux
  `realm-playtest-linux-<ver>` (a debug export plus `play.sh`).
- **The server:** `queue.sh add kind=shell args=script=playhost needs=ubuntu priority=9` (`jobs/playhost.sh`) runs the
  gateway detached from the queue under `realm/playtest/serve.sh`, on a KEPT store `~/HordeAndHearthServer/realm.db`
  (heroes stay), restarts it if it exits, and publishes `lan/host.txt` every 300 s with `end_epoch` a day ahead (same
  format as lanhost, so the lanplay bots use it too). Re-run playhost to update the server to a new commit (it stops the
  old one cleanly first). `touch ~/HordeAndHearthServer/stop` stops it for good. It replaced the forever lanhost job on
  ubuntu (same ports); a lanhost rehearsal must not run on that PC while playhost serves.

## Friends server and downloads (internet play)

Curtis's home Linux PC runs the realm for friends on the internet; friends install the normal release game. Code:
`realm/playtest/server/` (the kit; its `README.md` is Curtis's step-by-step), `realm/packaging/` (`server_cfg.sh`,
`linux/`, `windows/horde_and_hearth.iss`, `server_pack.sh`, `release_notes.md`), the `friends-*` jobs of realm.yml.
- **Name and certificate:** a free DuckDNS name (`HH_DOMAIN` in `/etc/hordehearth/kit.conf`; the token is a file Curtis
  makes, `/etc/hordehearth/duckdns.token`, never in git) updated every 5 min (`hordehearth-duckdns.timer`), and a Let's
  Encrypt certificate for it by acme.sh's DNS-01 through the DuckDNS API (no port 80), pinned version, renewed daily when
  30 days are left (`hordehearth-cert.timer`); the server restarts on a renewed one when nobody is connected (at most
  6 h later; `hordehearth-cert-apply.timer`). The gateway runs with `tls_cert`/`tls_key`, so the release client checks
  it against the public roots like any website: no `--dev-cert`.
- **Address in the game:** `server.cfg` beside the program (`host = ...`, `port = 7700`, optional `connect = HOST:PORT`;
  `ServerCfg`, `realm/client/ui/server_cfg.gd`). `host` is the server's name: the certificate is checked against it, and
  the game dials it unless `connect` names a tunnel to dial instead (playit.gg; the TLS name stays `host`, so the tunnel
  sees only ciphertext). `--gateway=` beats it (and is its own TLS name); with no file a release build uses
  `ServerCfg.FRIENDS_HOST` and a dev build 127.0.0.1:7700. `HordeAndHearth -- --check-server` connects as the login does and prints
  `CHECK_SERVER ok|failed addr= release= error=`.
- **Ports:** TCP 7700 and UDP 7800, the one port every field, copy, vault and trial shares (wire.md, One UDP port;
  `spare_ports` is no longer used and the gateway ignores `--spare-ports`). `install.sh` adds exactly these ufw rules.
- **Friends behind CGNAT: playit.gg** (`HH_REACH=playit`, `install.sh --reach=playit`; T-Mobile Home Internet lets
  nothing in and has no UPnP). The official playit agent (free account; from playit's own apt repository,
  `playit.service`) keeps an outgoing link to playit.gg; two tunnels lead to this PC: UDP to 127.0.0.1:7800 and TCP to
  127.0.0.1:7700 (the free plan's own TCP type may be Premium: a TCP game type carries the bytes the same). Their
  addresses (`NAME.gl.at.ply.gg:PORT`, given by playit) go into kit.conf `HH_TUNNEL_TCP`/`HH_TUNNEL_UDP` by
  `kit/set-public.sh --tcp= --udp=`, which also sets ops.conf `public_host`/`public_udp_port`/`public_tcp_port` and
  restarts the realm. TLS: the friends' game dials the TCP tunnel (`server.cfg` `connect =`, from the repository variable
  `HH_SERVER_CONNECT` or realm.yml's `server_connect`) and checks the certificate against `host` =
  hordeandhearth.duckdns.org, so the Let's Encrypt certificate (DNS-01, independent of where the name points) stays
  valid and friends set up nothing. The other way, pointing the DuckDNS name at a playit IP, was not taken: free tunnels
  are on shared anycast addresses with ports playit picks (not 7700), a dedicated IP is paid, and the name would then not
  lead home for the LAN. DuckDNS instead names this PC's home address (192.168.x.y), so PCs at home reach it directly
  (`install_pc.sh --direct` drops the `connect` line; where a router drops private DNS answers, an /etc/hosts line).
  The gateway tells home-network connections the shared port and the address they dialed (wire.md). The firewall lets
  7700/7800 in from private ranges only (the tunnels arrive on loopback). `status.sh`: agent up/down/missing, the claim
  link while unclaimed, both tunnels, and whether the running realm tells games the UDP tunnel.
- **Router ports (no forwarding by hand):** `realm-ops portmap run --tcp=7700 --udp=7800 --status=FILE`
  (`realm/ops/src/portmap*`, std only) in `hordehearth-portmap.service` (bound to the realm service; `HH_PORTMAP=no`
  turns it off). UPnP IGD first (SSDP search, the WANIPConnection or WANPPPConnection service, SOAP AddPortMapping with
  a one-hour lease renewed at half; error 725 falls back to permanent; a port another PC holds is left alone and named),
  NAT-PMP second (the default gateway's 5351). `ExecStopPost` runs `portmap remove`. The status file (`/opt/realm/
  portmap.status`: state mapped|partial|refused|none, method, local and external address, whether that address is a
  private one, i.e. a second router or CGNAT) is what `status.sh` reads; when the ports are not open it prints the
  one-time router steps. Errors are named in plain words (606: UPnP may read but not change).
- **Service:** `hordehearth.service` (system, user `realm`, `/opt/realm` = the host package): `Restart=always`, on boot,
  stop through `realm-ops stop` (heroes banked), a stale `running` file after a power cut cleared by `prestart.sh`.
  Public flood limits (20/10/100/400). Invite codes: `invite_file = data/invites.txt` when the release's gateway
  knows `--invite-file` (`configure_ops` asks its `--help`); `install.sh` writes a first random code (8 of
  `A-Z2-9` without look-alikes, `ABCD-EFGH`) when the file has none and prints it; `kit/invite.sh` lists, adds, removes
  codes and resets a password (`reset-password` through the admin port).
- **Backups:** the realm's own hourly verified backups (above) plus `hordehearth-nightly.timer`: the restore drill and a
  copy to `HH_BACKUP_COPY_DIR`, keeping `HH_BACKUP_COPY_KEEP` nights. `status.sh`: up/down, players, certificate days,
  last backup, DuckDNS against the public address, ports; `STATUS ok|problems=N`.
- **One-go scripts:** `realm/packaging/install_server.sh` (root; asks for the DuckDNS name and token on a terminal the
  first time, downloads the server from release `hh-friends`, checks SHA256SUMS.txt, runs its `install.sh`, prints
  `status.sh`; idempotent, it is also the update) and `install_pc.sh` (a user, no root: `~/HordeAndHearth` swapped in
  whole, menu entry and desktop shortcut, `--server=HOST[:PORT]`; refuses `~/HordeAndHearthPlaytest` and leaves a menu
  entry that starts it alone). Both are release assets and take `--release=TAG`, `--from=FILE`, `--dry-run`.
- **Downloads:** a `hh-v*` tag (or realm.yml by hand: `friends` for artifacts only, `release=hh-vX` to publish; from a
  branch other than main that is a pre-release and `hh-friends` stays) builds `HordeAndHearth-Setup.exe`
  (Inno Setup: per-user install, Start menu and desktop shortcut, uninstaller, unsigned), `HordeAndHearth-linux.tar.gz`
  (launcher, `install-desktop.sh` menu entry) and `HordeAndHearth-server-linux.tar.gz` (the kit and the host package),
  each with `server.cfg` naming `inputs.server_host`, else the repository variable `HH_SERVER_HOST`, else
  hordeandhearth.duckdns.org. Published as release `hh-vX` and the moving release `hh-friends` (fixed links
  `releases/download/hh-friends/<file>`). The pack scripts refuse a key, store or token file.
- **Proof:** `realm/playtest/server/test.sh` (in client-linux on every realm change): shellcheck, the units verify, the
  dry-run install plan, DuckDNS against a stand-in, a real realm from the host package with a test CA's certificate
  (TLS verifies, status, nightly drill and rotation, clean stop, stale `running`), `portmap` with no router and
  `status.sh`'s hand steps, `invite.sh`, `install_server.sh --dry-run` on the server download, `install_pc.sh` (update,
  `--server`, the playtest folder left alone), the Linux download installed by `install_pc.sh` whose release game
  connecting with the CA trusted (`override.cfg`) and refused without it, and the pinned acme.sh's flags. friends-windows
  installs the installer silently, checks files and shortcuts, starts the game and uninstalls.
  `realm/ops/tests/portmap.rs`: the mapper against stand-in routers on 127.0.0.1 (a UPnP IGD with a chunked
  description, renewal, removal, a port another PC holds, permanent-only, a refusing router; a NAT-PMP router; none).
- **Not covered:** a real Let's Encrypt issue (needs the real token), a real router, NAT loopback (README: hosts file).

## Player-like bots (playbot)

Bots that play the REAL client the way Curtis does, for realistic data (frame times, stutters, errors, screens, flows).
Code: `realm/client/tests/playbot.gd`, station job `tools/station/jobs/playbot.sh`.
- **Input path:** the shell is built as `main.gd` builds it, and every input is an event through
  `Input.parse_input_event`: keys (keycode and physical keycode, pressed then released, the keys `ShellSettings` binds,
  so a station's own key settings are used) and the mouse moved over and clicked on the buttons the screens draw, at
  window coordinates. It never calls `press()`, `on_press`, `_unhandled_input` or the field client's `script_move`. It
  READS state (the screens' `_hits`, the town, the field client's `_info`, monsters in view, sites) to decide.
- **The flow:** title, login (Backspace the offered name, type `PB<name>`, Enter or KNOCK), the first hero or the builder
  (random race and class by clicks), town (walks with the move keys to a station and clicks it or presses F; the bag or
  sheet by key or button; closes by Esc, a right click on nothing or the X), the gates (clicks a field it fits, or
  Enter), the field, back, again until `--secs`. A 0.3 to 1.5 s pause before each menu input; seeded RNG (`--seed`).
- **The field brain (keys only):** out from the gate, then hunts the nearest pack (the nearest monster alone when hurt),
  explores 600 to 1 800 px off when nothing is in view, kites away under 50 % health and taps a potion under 45 %,
  holds skill 1 while anything is within 150 px and skill 2 / the ultimate when ready, picks an offered card with its
  key after a moment, roams off after being downed. After 90 to 200 s (or four downs) it walks to the nearest waystone,
  clears it, holds F 3 s to bank, then leaves by holding F again, by the gate (south through it) or by Esc. When `--secs`
  is up it leaves by the nearer of gate and waystone; 90 s later by Esc. Unstick: no headway for 3 s with a move key
  held, a random heading for 1.5 s. Never steps south near the gate unless leaving (that ends the outing).
- **Data** (`--out`): `summary.json` (per-screen secs, inputs, visits, frames and hitches; FPS and frame ms p50/p99/max;
  frames over 50 and 100 ms with the screen and time; engine and script errors counted by an `OS.add_logger` Logger,
  the first 20 kept; the field client's net and sim counters per outing with the field's sites; a 16 x 16 heat grid per
  field; potions, banks, downs, outings as the gateway reported them, km walked at 32 px a metre; buttons
  another button covers and panels that did not close by the way tried) and PNGs (each screen change, each of the first
  three downs, one a minute, at most 40). One stdout line:
  `PLAYBOT ok|FAILED secs= screens= fields= outings= kills= deaths= coin= fps_p50= frame_ms_p99= hitches_50ms= errors= km_walked=`.
  FAILED only when it never reached a field or the gateway link was lost. Kills are counted from the frame's kill rows
  near her in frames that gave her XP (a kill row names no killer): a lower bound.
- **On a station:** `queue.sh add kind=shell args="script=playbot secs=900 bots=2" needs=<machine> timeout_s=2400`
  (needs `playkit` run there first: it uses `~/HordeAndHearthPlay/client`, copying the checkout's `playbot.gd` in).
  It waits (`wait=`, 300 s) for the live host `play.sh` finds (fresh: rewritten in the last 15 minutes), runs K windows
  a few seconds apart with their own names and seeds, on Linux on the real DISPLAY when set (Curtis watches) else under
  `xvfb-run`; the window is 960 x 540 and asks not to take focus. Art: `botN/summary.json`, `botN/*.png`, `botN.log`.
  Last line `PASS playbot ...`, `INFO playbot: no live host` or `FAIL playbot ...`.
- **Locally:** a gateway with `--dev-cert --dev-login --dev-grant --fields=0`, then
  `xvfb-run -a godot --path realm/client -s res://tests/playbot.gd -- --gateway=127.0.0.1:PORT --dev-cert=PEM --secs=240 --out=DIR`.

## Party pilots (filmed parties)

Four heroes played as a party through four real clients, each by its own inputs, for films and for data on how a
party fares (Curtis, 16 Dec 2026: "the bots should be smart enough to play like a player and work in teams like
players would and support each other, and they should be using my inputs and a full display"). Code:
`realm/client/tests/pilot.gd` (extends the playbot), `realm/film_party.sh`, `realm/pilot_report.py`.
- **Input path:** the playbot's: every key and click through `Input.parse_input_event`. It reads only what a player
  sees: her HUD (health, skills, belt), the heroes in view (`player_buffer`: where, class, the red flash of a hit,
  the faded look of the downed), the monsters in view, the warnings monsters draw before they strike (`fx_rows`
  spell rows: where it lands, ticks left), and the map's marks (quiet zones, curse shrines, cursed chests, rares).
  It walks round walls by the map's picture (`terrain_textures`, rock and deep water closed, `AStarGrid2D`).
- **Town:** the builder (class by click, her name typed), the debug menu (F10, a dev gateway only: `--levels` x
  CLASS LEVEL +10, `--gear` the RARE row twice, then WEAR IT for each piece from the bag), draughts from the
  merchant, then THE PARTY: the leader types each friend's name and Enter, friends click JOIN, the leader clicks a
  field under CALL THE PARTY TO and friends click FOLLOW. `--mode=trial`: THE CLASS TRIAL alone; `--mode=solo`: the
  gate.
- **Roles by class:** KNIGHT, PALADIN, HALBERDIER the tank (the leader); MAGE, ARCHER damage; PRIEST the healer.
  The leader walks the delve (quiet zones in turn) or `--plan=shrine` (the nearest curse shrine first), stands a
  thick pack 5 s then pushes on, waits (and waves an emote: the regroup call) at most 6 s in 18 when a friend is far
  or out of view, backs to the party under 45%, detours to a cursed chest or a rare when all are well, and takes the
  curse shrine once the party is close (or after 40 s). Damage stands behind him at its reach from what he fights;
  the healer keeps behind the ally hit last (the red flash) and casts CONSECRATE / SANCTUARY (SANCTUARY from 150 px
  when a downed friend lies in a crowd). Anyone raises a downed friend with at most 12 monsters near her. Fighting
  spots are pushed out of every neutral ring (no one strikes there, rules 6.1). Everyone dodges a drawn warning
  sideways (one in eight missed), kites under 40%, drinks under 40%. A decision reaches the hands 150 to 250 ms
  later; headings are the 8 move keys with a slip now and then.
- **Alone** (`--mode=solo`, or `film_party.sh --heroes=1`; 29 Dec 2026, for deep runs on film): nobody raises
  her, so she drinks under 55%, kites when hurt even as a tank, and with no draught left under 30% walks into the
  nearest quiet zone (monsters stay out) until she is back over 85%. With 1,200 coin carried she banks at the
  nearest waystone (interact held until the BANK, then let go); with `--climb=F` and her level at the next field's
  first, she holds on (the second hold walks her home) and takes the gate to the next field, up to F. After a fall
  she walks back to her gravestone and holds interact to take it back. Between legs of the delve she goes to the
  field's rite (inside its circle, on the thickest knot), to a camp (a captain at most 3 levels over hers) and to a
  gathering node in a calm spot (interact held). Her defensive skills come early (PROVOKE, RALLY at 60%), her
  strikes on packs of two and on a boss. Monster bolts (fx SHOT) flying at her and circles about to land are dodged
  like drawn warnings. Home again (a fall in a vault, the way up), she restocks and takes the gate again.
- **Director** (`--director`, on for the filmed hero in `film_party.sh`, `--director=0` turns it off): the shot's
  framing by the zoom keys a player has: zoom 1 (close) after 5 s of calm, zoom 2 (wide) for 14 or more monsters
  within 200 px, a boss, or a rite or lantern being fought within 500 px; at most one change in 8 s (a `frame` row
  each). The sky and the weather are the client's own flags, passed by `film_party.sh --hour=H --weather=NAME`
  (3.6 dawn, 12 noon, 19 dusk, 22 night; clear, rain, storm, fog, wind, snow, ash).
- **How far a lone pilot gets:** `realm/pilot_bench.sh [--seeds=1,2,3,4,5] [--secs=240] [--mode=solo|descent]
  [--field=1] [--fields=1,2] [--levels=2] [--extra="--climb=2"]`: a fresh dev gateway per seed and the pilot
  headless; one `PILOT_BENCH_ROW` a seed (kills, downs, falls, share of field time on her feet, coin carried and
  banked, level, nearest to the heart, hardest field, crypt floors cleared, dodges, shots dodged, havens, rites,
  camps, nodes) and `PILOT_BENCH runs= ...` (means). `CLIENT=DIR` runs another copy of the client (an old
  `pilot.gd` to compare with). The pilot's clock is the wall's: on a busy box she thinks slower, so compare runs
  made under the same load.
- **Data:** `pilot.json` per hero: damage taken and by what (the warning that landed, else the nearest monster),
  healing received, potions, downs (where, what stood near), raises given and taken, skills pressed, dodges, legs
  of the delve with their times, the shrine, chests, frames a second in the field; a row per event with wall time.
  `python3 realm/pilot_report.py DIR...` sums runs by role and finds wipes. The client shows no hero's damage dealt
  and kills credit the whole party, so damage dealt is only "damage numbers in view".
- **Films:** `./film_party.sh --scene=field|moon|trial [--plan=shrine] [--seed=11] [--secs=240] [--view=1..6]
  [--slow=0.25]` (Xvfb 1920x1080, a fresh dev gateway; the view hero fullscreen with its sound recorded from the
  Master bus by `AudioEffectRecord`, the others headless at nice 10; ffmpeg x11grab from field entry; H.264 + AAC).
  `--scene=moon` gives the gateway `--moon-kills` (400 by default) so a Blood Moon rises within a minute. On a box
  that draws 6 frames a second at 1920x1080 (4 cores, llvmpipe) `--slow=0.25` runs the gateway and every client
  under libfaketime at a quarter of the wall's pace, grabs 6 frames a second and plays them at 24: nothing in the
  game changes, and the recorded sound is in game time already. The bare realm-server is no place for a party:
  its bare clients are not shown each other. Seed 11 puts THE HANGED WOOD's edge shrine 1 686 px from the gate.

## LAN rehearsal

Proof that the game works between the home PCs over a real network with TLS: one PC hosts, the others play. Code:
`tools/station/jobs/lanhost.sh`, `jobs/lanplay.sh`, `lan_lib.sh`, `lan_test.sh`, the bot `realm-lanplay`
(`gateway/src/lanplay_bin.rs`).

- **Queue it** (host first; players wait up to `wait=180` s for a live host, so the order is forgiving):
  `queue.sh add kind=shell args="script=lanhost secs=1800" needs=ubuntu timeout_s=3600`, then on the others
  `queue.sh add kind=shell args="script=lanplay secs=600 bots=4" needs=msi timeout_s=1800` (and `needs=laptop`,
  `needs=heatherspc`). Each player machine uses its own bot numbers, so heroes do not collide.
- **Host:** builds the release binaries, starts `realm-gateway --dev-login --dev-cert --public-host=<LAN IP>` on a fresh
  temp store (fields 0 and 1, one copy each), and publishes `lan/host.txt` on `station-results` at once (the queue
  publishes a job's art only when the job ends, too late for players); `lanhost.txt` is also the art. The file holds
  the LAN IP, TCP port (7700), UDP port (7800; one for every field since 15 Dec 2026), start and end time, and the PUBLIC dev certificate (never a key).
  At the end it stops the gateway (heroes banked), marks the file `state=ended`, and reports logins, field tickets,
  peak heroes in fields, errors. Words: `secs`, `port`, `fieldport`.
- **LAN IP:** `lan_ip` in `lan_lib.sh`: on Linux the source address of the route to the internet (`ip route get`, else
  `hostname -I`); on Windows (Git Bash) PowerShell's adapter with a default gateway, else the first private address in
  `ipconfig`. `STATION_LAN_IP=` overrides.
- **Certificate:** `--dev-cert` makes a self-signed certificate whose names are localhost, 127.0.0.1, ::1 and the
  `--public-host`, so the LAN IP is a subjectAltName IP entry (the host passes it; it is made again when it changes).
  The player runs `realm-lanplay --addr=IP:7700 --ca=<published PEM>`: it trusts exactly that file and checks the IP
  against it. No `--insecure-dev`. The field ticket names the same IP, and its UDP admission key travels over that TLS.
- **Player:** `lanplay.sh secs=N bots=K` finds the live host (else last line `INFO lanplay: no live host`), runs K
  bots: login, hero, town, field ticket, field play over UDP, bank, again and again for N s. **PASS** = no handshake
  or auth failure, no state mismatch, at least one login and outing; the line has logins_ok, cycles_failed,
  outings, banked, rtt_mean_ms and rtt_p99_ms (gateway calls over TLS), refused_datagrams (client side), hash_bad.
  **FAIL lanplay: host unreachable (firewall?) IP:PORT** when the TCP port does not answer in 8 s.
  The tools change no firewall setting: the host PC must let TCP 7700 and UDP 7800 in (Windows asks the first time
  a program listens; answer yes for private networks), and a router must not isolate Wi-Fi clients.
- **Whole rehearsal passes** when the host ends `PASS lanhost` with logins and tickets from each player machine and
  every player job ends `PASS lanplay`. `tools/station/lan_test.sh` (`LAN ok`, about 45 s; also run by `queue_test.sh`
  when the release binaries exist) proves the pair on one machine, on this machine's real LAN address when it has one.
- **Not covered:** real Windows hosting, a firewall that drops UDP only, packet loss on Wi-Fi; the clock of the PCs
  decides when a host file counts as live (a few seconds of skew is fine); vault copies use random UDP ports.

## Proof

`ops/tests/e2e.rs` runs the real `realm-ops` on a temp folder: package, backup, install, switch, play, rollback, the
downgrade refusal, a newer schema allowed, a wrecked store restored (refused while running), the drill, the migrated-store rollback with
`--restore-pre-switch` (a store built at the older schema by hand), and on Unix the supervisor restarting a dying gateway and
calling the hook. `gateway/tests/ops.rs`: kill switches through real sockets, flood limits, the metrics endpoint, and a real
`realm-gateway --ops-conf` logging, serving metrics and keeping a switch across a restart. Unit tests cover the rules (rotation,
percentiles, the window and ban arithmetic with a fake clock, retention, the config template). CI: Linux runs all of it in
`cargo test`; the Windows job runs it too and parses every `.ps1` with PowerShell's parser; both run `realm-ops rehearse` and
upload the host package. Station word `ops` (Ubuntu): `realm-ops rehearse` per realm merge and nightly inside `deep`. The rehearsal
also writes a house to `.homes` and an epoch to `.epoch` before the backup, loses both with the wrecked disk and checks the
restore brings them back (`gateway/tests/ops.rs` does the same with the real plot registry and clock).
`gateway/tests/kill.rs` stops a realm run with `--ops-conf` through `gateway.stop` while a hero fights unbanked: it exits 0
within the bound, her whole haul is banked, and the restarted realm loads it. On Unix the e2e supervisor's stop asks its
stand-in gateway to stop rather than killing it.

## Open questions

- Windows has not been run by me: the `.cmd`/`.ps1` are checked for syntax by CI only; the first real try is Curtis's PC.
- `realm-store` binary: the package takes it from `realm/store/target/release` when present (the Windows and Linux jobs copy it).
- UDP limits are per IP, not per ticket; two clients behind one NAT share a budget.
- Alarms have no clear message ("recovered"); the hook sees only the raising.
