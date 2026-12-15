# Wire and gateway (job W1)

What goes between a player and the realm, every number chosen and why. Code: `realm/server` (field wire, hosts) and
`realm/gateway` (accounts, towns, tickets, the bridge to the store and the loot rules).

## Field wire (UDP, lockstep protocol B)

- INPUT is `0x02, u32 ack, u8 b0, u8 zoom, u8 b1, [u32 seq, u8 n, n x u16]`. The word is `b0 | b1<<8`: the core's two input
  bytes (`IN_DIR`, `IN_SKILL1/2`, `IN_ULT`, `IN_INTERACT` in byte 0; potions and the BLOOD MARK's rite in byte 1, whose low three bits were the card pick until
  the per-field deck left and are now cleared by the host, `wire::clean_input`). The core edge-detects
  potions, so a held word is safe to repeat. Why two bytes: the old one-byte shortcut lost skill 2, the ult and
  interact, which a hero needs to bank and leave. Cost: one byte a datagram.
- HELLO appends `u64 ticket, u64 nonce, u64 mac`. A ticket is how a hero reaches a field: no ticket and proof of its
  key, no join (Transport security, below). To a ticketed player WELCOME ends with a `u64 mac`; her INPUT and BYE are
  sealed (`0x04, u32 counter, <INPUT body>, u64 tag`, `0x05, u32 counter, u64 tag`). The `Join` record carries the whole
  `Sheet` (class, level, attributes, the eleven gem bonuses, belt, job) and `Outing` (what the hero carries in), so every client builds the same
  hero; `wire::put_sheet/read_sheet` are the only codec.
- Repeating a tick (from Job G): inputs are repeated `INPUT_REPEAT` = 3 times; server records are sent at once when new and
  resent only after `rtt + 1` ticks (`RESEND_SLACK` = 1) without an ack. The RTT is learned from acks as a smoothed value in
  quarter ticks (`srtt4`; whole ticks rounded to a standstill); it starts at `RTT_START` = 4. Measured on a lossy link in the
  `lockstep.rs` tests: 57,776 B against 330,456 B, worst stall 4 ticks against 13.
- The tick record's flags byte (bit 0 hash, bit 1 realm clock) has bit 2 for the **PvP block** (job R3b): `u16 n`,
  then n entries, each tagged with a byte from the PvP span of `gateway/src/proto/ranges.rs`:
  - `0x74 GUILD u16 id, u64 guild`: the guild of this record's join `id` (`Join.guild`, never 0, once per join);
  - `0x75 WAR u64 war, u64 guild a, u64 guild b, u32 tide`: a war to arm (`WarArm`).
  `Lockstep::apply` tags each join's guild (`Field::set_guild`), then arms the wars (`Field::declare_war`), then
  applies the inputs, the clock and the step, on the host and every follower alike. A record with no guilded join
  and no war has no block, so its bytes are those of before R3b. The decoder refuses unknown tags, an empty block, a
  GUILD for no join of the record or a second one for the same join, and a guild of 0. It is in the field wire fuzz
  (`server/src/wirefuzz.rs`).
- Flags bit 3 (15 Dec 2026, rules 6, omens): `u64 moon`, the realm clock tick a Blood Moon stands until, applied
  before the step (`Field::set_moon`). The gateway sends it once to each open copy (`HostCmd::Moon`); a record without
  it has the bytes it had before. In the wire fuzz. `STATE_VERSION` 23 carries the moon and the curse shrines.
- Bit 4 is the **spend block** (rules 2, stat points spent in the field; bit 3 is the omens' moon): `u16 n` (1 to
  `SPENDS_MAX` = 64), then n `u16 id, u8 stat, u16 points`. `Lockstep::apply` applies them after the wars
  (`Field::spend_points`), on the host and every follower; one the field refuses (an attribute past the six, an empty
  slot, more than she has) is refused everywhere, so the hashes stay equal. The host resolves the gateway's
  `HostCmd::Spend { hero, stat, n }` to her slot after the tick's leaves (a hero leaving that tick spends nothing).
  `SPEND_POINT` from a hero in a field goes this way; in town it is a store call as before. `STATE_VERSION` 24.
- `HASH_EVERY` 20 ticks (1 s) keeps desyncs visible. `MAX_DATAGRAM` 1200 stays under any common MTU. `TIMEOUT` 5 s of silence
  drops a client (a disconnect, below).

## Field hosts

- One host per field copy: its own thread group (`--copies`, `--fields`), on the realm's one UDP port (below). It runs the
  20 Hz loop.
  Joining needs a ticket the gateway issued (`HostCmd::Admit`); a ticket lives `TICKET_TTL` 30 s unused, and an unused one is
  handed back (`HostMsg::Unused`) so the hero is free again.
- A hero enters at the gate (`GATE_ENTRY_PX` 120 from it) or at her waystone for that field, with a scatter of
  `ENTRY_SCATTER_PX` 30. Each hero has tallies fed from core events (coin, xp, potions, kills).
- Job R3b: `Entry.guild` (her guild at admit), `HostCmd::War(WarArm)` (arm a war with the next record),
  `HostMsg::War{host, war, held, over}` (a copy's held altar ticks at the war's end, or when it stops during the
  war), `Flush.plunders` (which falls of the flush were plunders, and by whom) and `Flush.plunder_coin` (the part of
  her banked coin that was plundered, as (victim, coin), not in `coin`). See `pvp.md`.
- Result flush: when a hero banks, drinks, falls, takes her gravestone back or loses it, leaves (gate, waystone), is
  kicked, disconnects or the host stops, the host sends a `Flush{ticket, seq, coin, xp, potions, banked, fell, left,
  grave}` to the gateway. The applier applies it with request id `ticket<<64 | seq | attempt<<40`, so a retry is
  idempotent. Class XP is flushed when a BANK makes it hers (rules 7; until 12 Dec 2026 it was flushed every 10 s as
  it was earned): a killed server loses what its heroes carried and nothing banked. `grave` (`GraveNews`) says what
  became of her stone in this flush: `lost` (its time ran out), `mark` (she fell or fled: the stone as it stands,
  with what the field holds in it and the ticks it has left) and `taken` (she took it back); the gateway applies them
  in that order with request ids of their own (`world/grave.rs` `grave_id`: the ticket, bit 62, a step and the
  flush's number).
- The join record (`HostCmd::Admit`, and a move to another copy) carries her outing state with the class XP she has
  not banked (`Outing::xp`) and her gravestone (`Outing::grave`: field, x, y, ticks left, coin, XP, the belt's
  charges), so a stone goes with her from copy to copy and from one outing to the next.

### One UDP port

Every field host of a `realm-gateway` (each copy, vault and trial) shares one UDP socket, `--field-port` (7800), so a router
or a tunnel (playit.gg) forwards one port, not a range (`server/src/mux.rs`, 15 Dec 2026; before it one port per copy
from 7800 plus `--spare-ports`). One thread reads it and hands each datagram to its host's channel: a HELLO carrying a
ticket goes to the host that ticket was admitted to (the host claims it on `HostCmd::Admit`, drops it when used, handed back
or expired); everything else goes by the sender's address, which the host binds when her HELLO proved the ticket's key and
unbinds on BYE or timeout (a client opens a new socket for every field link, so an address is one session). A datagram
nobody claims is dropped before any host sees it (`MuxStats::unknown`). A lone host (`realm-server`, a test on port 0)
has a socket of its own the same way, as the open route that takes strangers. Hosts send from the shared socket, so
replies come from the port the client sent to. Nothing on the wire changed (no version bump): the HELLO already named
its ticket, and the gateway's ticket already named a port.
- **Public address:** the ticket's host and port are `--public-host` and `--public-udp-port` (what a tunnel maps to the
  shared port; 0: the shared port itself). A connection from the home network (a private, link-local or unique-local
  peer address; not loopback, where a tunnel's agent delivers from) is told "" (the address it dialed the gateway at) and
  the shared port instead, so LAN play never goes out through the tunnel (`Gateway::field_addr`). `--public-tcp-port`
  (the tunnel's TCP port) only shows in the LISTEN line: `LISTEN tcp=ADDR udp=PORT tls=on [public=HOST public_tcp=P
  public_udp=P]`.
- **Flood limit:** `flood_udp_rate` counts per session (the sender's IP and port), after routing, and is never exempt:
  behind a tunnel everyone is 127.0.0.1, so one flooding session is cut off and the rest play on, and junk from unbound
  addresses never grows the limiter's table.

## Gateway (TCP)

- Frame: `u32 len, u8 type, u32 tag, body`, `FRAME_MAX` 1 MiB. `tag` pairs a reply with its request; pushes have tag 0. Thread
  per connection (reader and writer), no async runtime; TLS through rustls (Transport security, below).
- Login: dev (name only, `--dev-login`); the friends server's `T_LOGIN_PASSWORD` 0x21 (`str name, str password, str
  invite`, only with `--invite-file` and over TLS; errors 18 WRONG_PASSWORD, 19 INVITE_NEEDED, 20 BAD_PASSWORD; ops.md
  "Friends server login"); Steam answers DISABLED until the Steam job. Character list, create, rename, delete and
  undelete heroes (the store's rules: name 3 to 16 letters, digits, `'` `-`, first a letter).
- Town: rooms of `ROOM_MAX` 100 heroes, `STEP_HZ` 10 steps a second with a snapshot to every member (id, x, y in whole px,
  direction). Town is `TOWN_PX` 4096 square, walking at the field speed. Chat: `CHAT_MAX` 200 chars, a burst of
  `CHAT_BURST` 5 lines, one back a second. A hero is in exactly one place, Town or Field, tracked by the gateway.
- Field ticket: only for a hero who is in no field; a ticket locks the hero (BUSY until her result is applied).
- Store calls (bank, mail, spends, smith) all go through `ops::who_may` as the account (`Who::Owner`). Mail to another
  player's hero is sent as the server after checking the sender owns the sending hero.
- Loot: kills roll in the applier thread with a server secret (kept in `DB.secret`) and `RollKey{field_seed, tick, index,
  slot}`, so the client cannot influence a roll. Kept drops go through `deliver`; common items and materials wait in the
  ticket's `Haul`, banked with the coin at a bank flush, taken whole by a fall (to her gravestone, or to the hero who
  downed her). First boss kills are remembered per hero in
  `DB.bosskills` (one `hero boss` line, fsync'd), because the store has no such record.
- Disconnect (FLEE, a closed window, a lost connection; the host hears nothing for `TIMEOUT` 5 s): in a field she dies
  where she stood (rules 7): nothing is banked, and her bag and all she carried are left at her gravestone there. In a
  vault or a duel, which have no stones, the run's haul and XP are gone and her bag is not touched. Gate, waystone,
  kick and stop bank everything.

- Type bytes are owned per module in one table, `gateway/src/proto/ranges.rs` (core W1, economy E1, social T1, world W2,
  homes H1, reserved pvp R3 and steam P1, debug D1; a test fails on an overlap or a tag outside its module's span). The core's
  messages are `proto/base.rs`; each other module's `Req`/`Resp` variants are thin wrappers coded and served by its own
  `gate.rs` (`proto::WireModule`), registered with one line in `proto::MODULES`. Decoders refuse what they cannot read
  whole, cap every count at the bytes left, accept flags only as 0 or 1, and re-encode to the same bytes:
  `proto/fuzz.rs` checks it with 200 000 seeded cases a test run (`REALM_FUZZ_CASES`, `REALM_FUZZ_SEED` for more).
- The debug menu (job D1): request `T_CHEAT` 0x7C `u64 hero, u8 kind, u32 arg`, reply `R_CHEAT` 0x8F `u8 kind, str text`
  (`gateway/src/debug/`). Kinds 0 class levels, 1 coin, 2 gear (`arg` rarity << 8 | count), 4 the dev
  kit (3 was every page of the per-field deck: retired, refused), 5 gems, 6 a PRISMATIC item, 7 the life kit, 8 life
  levels, 9 WALK FAST (`arg` 1 on, 0 off: four times her walk in town at once and in her next field, the sheet's own
  `walk_pct`, `STATE_VERSION` 20, apart from SWIFT and mounts), 10 MAX HERO (level 60, her class's first job and the trial's feat, six
  PRISMATIC pieces of level 60 at +10 with a PERFECT gem in every socket, the points spent; `debug/max_hero.rs`); 32..37 the field's (heal, cannot die, spawn, teleport, the tide, bots), refused until built. Served only when
  the gateway runs `--dev-login` and `--dev-grant`; any other server answers `REFUSED` to every kind.
- The stable (rules 6.10, `gateway/src/stable/`): request `T_STABLE` 0x76 `u8 kind, u64 hero, u8 a, u8 b` (kind 1
  list, 2 buy beast `a`, 3 choose mount `a` and pet `b`, 4 ride in town), reply `R_STABLE` 0x93 (`u8 1, u64 hero, u8
  mount, u8 pet, u8 n, n x u8 beast, u64 kills`), push `P_STABLE` 0xAE (`u8 2, u64 hero, u8 beast`: a drop or a
  milestone put it in her stable). Buy only at the stable master's (only COMMON rows, at the row's price); choose and
  ride only in town. The town snapshot's rows are `(id, x, y, dir, u16 beasts)`: the mount shown (| 0x80
  while it comes) and the pet << 8. In a field the ride button is the INPUT word's pick bits at 1 (`ride::IN_RIDE`),
  kept by `wire::clean_input`.
- Social calls (job T1): requests 0x40..0x5B, reply 0x90, push 0xB0, error `MUTED` 17; see `social.md`. A connection's writer
  ends on an empty frame (the moderators' "end this session").

- Job trial-sinks (no new type byte; new sub-bytes inside each module's own tag):
  - ECON `0x33` subs `0x40 BankTabs{hero}` and `0x41 BankTabBuy{hero, u32 owned}` -> ECON reply kind `10 BankTabs{u32
    owned, u32 max, u64 price}` (price 0: every tab owned). The merchant subs `0x01..0x05` are now what the shell's
    merchant screen calls (core `T_BUY`/`T_SELL` 0x31/0x32 stay served, no screen sends them).
  - WORLD `0x60` sub `7 Trial{hero}` -> WORLD kind `6 Trial{u64 hero, u16 level, u8 passed, u8 job, u16 job_level, u64
    job_price}`, also pushed (`0xB1`) the moment she wins it. Sub `5 VaultOpen` with vault 5 enters THE CLASS TRIAL.
  - `CHOOSE_JOB` (0x19) now answers `SMITH{amount}` (the coin the trainer took) instead of `OK`.
  - `CHOOSE_SKILL` (0x20) `{u64 hero, u8 slot 0|1, u8 second 0|1}` -> `OK`: the slot takes its second choice or goes
    back; refused for slot > 1, a class with none, or a class level below it. `HeroInfo` ends with `u8 picks`.
  - Gathering skills: `HeroInfo` ends with `u64 gather[3]` (MINING, HARVESTING, HERBLORE XP) after `picks`; WORLD
    push kind `8 Skill{u8 skill, u8 level}` (`WR_SKILL`) when a gathering skill gains a level. Store schema 6.
  - `Resp::Outing` (`P_OUTING`) ends with `u32 found` (items into her bag this outing, the haul's and the rewards')
    and `u16 gathered` (nodes worked); the return panel shows both. Every reward now pushes the running tally.
  - SOCIAL `0x5F` Duel and pushes `0xB0` kinds 12 to 15 are read by the shell (`GwWire.soc_duel`, `_social_push`).
  - Field input: the BLOOD MARK's rite is `IN_MARK` (0x4000) with interact; `RealmLink.send_input` bit 7 (128) sends
    it, and `RealmLink.input_word` shows the word for a check.

## Transport security

Code: `gateway/src/tls.rs`, `gateway/src/conn.rs`, the field checks in `server/src/host.rs`; tests `gateway/tests/tls.rs`.

- **Gateway TCP is TLS** (rustls 0.23 on the ring provider, TLS 1.2 and 1.3, no OpenSSL, no cmake or NASM on Windows).
  `realm-gateway --tls-cert=fullchain.pem --tls-key=privkey.pem` for a real pair, `--dev-cert` for a self-signed pair
  made once beside the store (`DB.dev-cert.pem`, `DB.dev-key.pem`, key mode 0600; never commit them). With neither,
  the gateway refuses to start unless `--plain` or `--dev-login` is given, and then prints one `WARNING: UNENCRYPTED`
  line. `ops.conf`: `tls_cert`, `tls_key`, `tls_dev_cert`, `plain`. The LISTEN line ends `tls=on|off`.
- **What a TLS gateway refuses:** a plain-text client gets one plain error frame (`REFUSED`, "this gateway speaks TLS
  only") and is closed; a handshake that fails or is not done within `HANDSHAKE_TIMEOUT` 10 s *in total* is closed
  (each read waits only for what is left, so dripping bytes does not hold a thread). A plain gateway closes a client
  whose first bytes are a TLS ClientHello, so a TLS client fails at once instead of hanging. Either way the first
  bytes must come within 10 s. **Plain mode is for dev only:** to tell a ClientHello from a frame it peeks 11 bytes
  (record 0x16 0x03 0x01..03, handshake type 0x01 at byte 5, 0x03 at byte 9); a plain frame of exactly 66 326 or
  197 398 bytes, tagged 1, whose body starts 0x03 would be mistaken for one.
- **Large frames:** rustls keeps at most 64 KiB unsent, so `Duplex::write_all` encrypts 16 KiB at a time and writes
  each piece to the socket before the next; a frame up to `FRAME_MAX` crosses TLS as it does plain TCP.
- **Clients:** TLS by default. `GatewayClient::connect(addr)` checks the certificate against the public roots
  (`webpki-roots`) and the host part of `addr`; `connect_plain` and `connect_with(addr, None)` are the explicit plain
  ones (in-process tests of a plain gateway). `tls::ClientTls` parses `--ca=PEM` (trust exactly that file, e.g. a dev
  certificate) and `--plain`; `--insecure-dev` (any certificate, handshake signature still checked, a loud warning)
  exists only in a build with the `dev-insecure` cargo feature (and in the crate's own unit tests), which no release
  build enables. `realm-soak` and `realm-world` run their in-process gateway and bots over TLS (an in-memory dev pair)
  unless given `--plain`; the kill test runs the real binary with `--dev-cert` and trusts the file. No tool connects to a remote
  gateway's TCP today: `realm-gateway admin` and the ops metrics speak to loopback-only ports (left plain), and the
  load test speaks only field UDP.
- **Godot (`client/ui/gw_link.gd`):** `StreamPeerTLS` over the `StreamPeerTCP`, `TLSOptions.client()`: Godot's
  trusted roots (the engine's CA bundle unless the project overrides it) and the gateway's name. Only a debug build honours `--dev-cert=PEM` (trust that file) or `--plain`; a
  release build ignores both. A failed handshake ends `open` with `last_error`, which the login screen shows; there is
  no retry in clear text. `check_client.sh` runs the shell test against a `--dev-cert` gateway with `--dev-cert=`;
  **not yet run anywhere** (no Godot where it was written): its header lists what a station must see to count it proven.
- **Secrets on disk:** `DB.secret` (the loot secret) is 32 bytes from the OS's secure random source, 64 hex digits,
  mode 0600 (an older 16-digit file is still read; the rolls use the first 8 bytes, as `Config::secret` is a u64).
  `tls::write_private` makes a file 0600 also when it was there before. The `--dev-cert` pair is made again when its
  names change (a new `--public-host`; kept in `DB.dev-cert.names`). `*.pem` and the dev files are git-ignored.
  `TicketKey`'s Debug prints no bytes, so a logged `Entry` or `Resp` shows no key.
- **One connection, two threads (why a lock and a peek):** a rustls session is one state machine for both directions,
  so the reader and writer threads cannot each own half. `tls::Duplex` keeps the session under one mutex; the reader
  waits for bytes with `TcpStream::peek` on a clone of the socket *without* the lock, then takes it only to pull in
  and decrypt what arrived; the writer takes it to encrypt and send a frame. Chosen over one I/O thread with a write
  queue because that thread would need a read timeout to look at its queue (latency or idle wake-ups on every
  connection); the peek costs neither, and plain connections take the same path. Cost: a peer that stops reading
  stalls its own connection's writer while it holds the lock (as a full socket did before), nobody else's.
- **Field UDP: authenticated, not encrypted.** Lockstep input is not secret, so it stays clear; it must not be
  forgeable by anyone who never held the ticket.
  - *Before:* a ticketed host admitted any HELLO naming a pending ticket number, and took INPUT and BYE from any
    datagram whose source address matched a joined client. Ticket numbers were a splitmix of a counter seeded from the
    boot nonce, and splitmix is invertible: from her own ticket a player could compute the counter and every later
    ticket, then HELLO a victim's ticket in its 30 s window and play her hero. Any source-spoofing stranger could send
    INPUT or BYE for a joined address. A follower HELLO (proto 3) was taken by every host, so any address could be
    sent the full state stream (an amplifier).
  - *Now (MAC):* each admission has a fresh 128-bit `key` from the OS's secure random source (ring's
    `SecureRandom`), sent to the client only over TLS: in `Resp::Ticket`, `WResp::Vault`, and, when her copy closes
    into another, a new one in `WResp::Moved` (so nothing captured on the old copy's wire works on the new one). The
    key never crosses UDP; it keys SipHash-2-4 (`server/src/mac.rs`, 64-bit tags; tested against the reference
    vectors and the standard library's SipHasher). SipHash rather than HMAC-SHA256: `realm-server` and the Godot
    module stay std only (no ring), and the same function runs on both sides; a 64-bit tag gives a blind forger one
    chance in 2^64 per datagram.
    - HELLO: `ticket, nonce, mac = SipHash(key, "H", proto, ticket, nonce)`. A wrong or missing proof is dropped and
      leaves the ticket waiting (a stranger cannot burn it). A right one spends the ticket and binds the session to
      that source address and nonce; a repeated HELLO from there must prove the key with the same nonce (it only
      repeats the WELCOME).
    - WELCOME to her: ends with `SipHash(key, "W", nonce, id, tick)`; her client ignores a WELCOME without it, so a
      blind spoofed WELCOME cannot set her id or mark her joined.
    - INPUT and BYE: `type, u32 counter, body, u64 tag = SipHash(key, type, counter, body)`. The host takes them only
      from the bound address, with a right tag and a counter above the last it took; a bare `0x02`/`0x03` is dropped
      on a ticketed host. A ticketed host takes no followers. Dropped datagrams count in `HostStatus::refused` and the
      host's `net ... refused=` line. The crowd-test server (no tickets) is unchanged.
  - *What a field host checks before it takes inputs from an address:* HELLO: proto is not a follower; the ticket is
    pending; its key is non-zero and the HELLO's MAC is that key's. INPUT/BYE: the address has a joined client; the
    tag is her key's over the counter and body; the counter is higher than her last.
  - *What an on-path observer can still do:* read the inputs (they are not secret) and drop or delay datagrams. It
    cannot forge an INPUT, BYE or WELCOME, replay one (counters, the spent ticket), or take a session over: replaying
    her HELLO from its own address is dropped once the ticket is spent; if it races her first HELLO there, it holds a
    session it cannot send a single input on, and she cannot join that copy until the ticket runs out (a denial of
    service, not a takeover).
- **What P1 (Steam tickets) may rely on:** everything on the gateway TCP (login names, Steam session tickets, chat,
  trades, field ticket keys) is encrypted and the server is authenticated by its certificate when the client checks
  it (release Godot builds always do; Rust clients by default). The client is not authenticated by TLS: the Steam
  ticket is the client's proof. A Steam ticket must still be checked once with Steam (replay inside TLS is not
  possible, but a stolen ticket from a compromised client is). Do not put secrets in field UDP.
- **A real certificate for launch (no cost):** on the rented server, give the gateway a DNS name (an A record), then
  Let's Encrypt with certbot in standalone mode (`certbot certonly --standalone -d realm.example.com`; port 80 open
  for the challenge), or `--webroot` if a web server already runs. Point `tls_cert` at `/etc/letsencrypt/live/NAME/
  fullchain.pem` and `tls_key` at `privkey.pem` (readable by the realm's user). Rotation: certbot renews by itself
  (a timer) 30 days before the 90-day end; the gateway reads the files at start, so add a deploy hook that restarts
  it (`--deploy-hook "systemctl restart realm"`), at a quiet hour. Clients connect by that name (`--gateway=NAME:7700`),
  never by IP, or the name check fails. Field UDP needs no certificate.
- **New crates and licences** (all allow commercial use; none GPL; none needs a system library; ring builds its own
  C and assembly with the platform's C compiler): `rustls` 0.23 (Apache-2.0 OR ISC OR MIT), `ring` 0.17 (Apache-2.0
  AND ISC), `rustls-webpki` (ISC), `rustls-pki-types` (MIT OR Apache-2.0; also reads PEM, so no `rustls-pemfile`),
  `webpki-roots` 1 (CDLA-Permissive-2.0, Mozilla's root list as data), `rcgen` 0.14 for the dev certificate
  (MIT OR Apache-2.0) with `pem` (MIT), `yasna`, `time`, `base64` (MIT OR Apache-2.0); smaller ones under them:
  `untrusted` (ISC), `subtle` (BSD-3-Clause), `zeroize`, `getrandom`, `libc`, `cc` (MIT OR Apache-2.0). The gateway
  crate is no longer std only (core, server and loadtest still are).

## Proof

- `gateway/tests/gateway.rs`: login, names, towns, chat, snapshots, tickets, bank, mail, spends, smith; all over TLS.
- `gateway/tests/tls.rs`: the right certificate, a wrong, an expired and a wrong-name one, plain text at a TLS gateway
  and TLS at a plain one, TLS by default; a 900 KiB frame both ways; a dripping handshake cut at 10 s; a plain
  gateway's lone 0x16 and a frame that starts 0x16 0x03; `DB.secret`, `write_private` and the dev pair's names;
  login, town, chat and a field over TLS; a HELLO without proof, a replayed HELLO from another address, and bare,
  wrongly tagged or replayed-counter INPUT and BYE (from her address and another) are all dropped.
- `server/src/client.rs` and `mac.rs` tests: SipHash vectors; the HELLO holds no key; a blind WELCOME changes nothing;
  a changed byte or another key fails to unseal. `gateway/tests/world.rs`: a moved hero gets a fresh key.
- `gateway/tests/kill.rs`: the real binary; a hero banks; a second outing is running; SIGKILL; reopen the store: nothing
  banked is gone, `verify` is clean, a restarted server logs her in. About 90 s.
- `realm-soak --bots=40 --secs=7200 --fast`: bots through the whole stack, one `SOAK ok ...` line. The station word is `soak`
  (role in `tools/station/roles.txt`, `ubuntu`).

## Open questions

- Leaving by waystone in the core discards the coin carried (no Bank event). That is a core (R2) question.
- Bots with a crowd of monsters on a waystone cannot hold interact to leave (every hit breaks the hold); they bank and then
  disconnect. Is that the intended pressure on a waystone?
- Town speed equals field speed; no town collision or zones yet.
- `FRAME_MAX` and the chat limits are guesses; no crowd has played them.
