# The world (job W2)

The realm's one clock, copies of every field that open and merge, the queue, vault instances, boss news and the
chests the hosts' REWARD events pay (rules sections 8, 10 and 11). Code: `realm/server` (`realm_clock.rs`,
`world.rs`, `driver.rs`, `host.rs`, `lockstep.rs`) and `realm/gateway/src/world/` (`mod.rs`, `copies.rs`, `wire.rs`,
`week.rs`), the binary `realm-world`. Tests: `gateway/tests/world.rs`, unit tests in each file.

## The realm clock

- One clock in ticks (`RealmClock`), owned by the gateway. A live realm runs it from an epoch kept beside the store
  (`realm.db.epoch`, unix ms written the first time), so a restart does not move a tide. `--clock-speed=N` (dev) runs
  it N times faster; tests use a manual clock or a fast one.
- Every field host reads it each tick. When its field's clock is more than `CLOCK_SLACK` = **10 ticks** (0.5 s) off,
  the host puts the realm's value into that tick's record (`TickRec::clock`, flag bit 1 of the record's last byte),
  so the host and every lockstep follower set it at the same tick and the hash stays equal (tested: a follower
  through a clock jump into a tide and to a boss). Why 10: a host that sleeps a little long catches up by itself,
  and most records carry no clock. A vault keeps its own clock (its timeline is its own).
- Tides, altars, the eight field bosses and DEATH run in the core from the clock (R2), so every copy of a field
  surges together and the world boss rides in every copy of its field.

## What a player sees

- `realm_server::world::world_view(&Field)`: clock, tide running, ticks to the next tide and left of this one, the
  six altars (state, held, health), quick, the boss up now (row, name, health, max health, place in px, world,
  ticks until it leaves), the next field boss and when it rises, the world boss's next field and when. The game
  window's `world` dictionary has them all (`world["boss"]` with `name`, `health`, `max_health`, `x`, `y`, `world`,
  `leaves_in`; `tide_in`, `tide_left`, `altars`, `next_boss`, `next_boss_in`, `world_field`, `world_in`, `clock`),
  read from the follower's own field (`realm/godot`, a small addition). The HUD's tide countdown now reads
  `tide_in`/`tide_left` (it counted `tick % 30 min`, which is not the realm's schedule).
- `realm_board(clock)` and `WReq::Board`: every field's tide and boss countdowns, the world boss's next ride, the
  copies with their heroes, the queue's length and vaults open (for town).
- News to every logged-in connection (`WResp::News`): a field boss **10 minutes** before it rises
  (`BOSS_ANNOUNCE`), the world boss **30 minutes** before it rides (`WORLD_ANNOUNCE`), once each.
- Feats told to every logged-in connection (`WResp::Feat`, world push 7: kind, field, heroes u16, name): a named
  rare slain (`R_NAMED_RARE`), a rite won (`R_RITE`), a camp broken (`R_CAMP`), by the name of the best-paid hero
  and the count who shared it. The client shows it as one line (`Shell.feat_line`): on the field HUD, else in town.

## Copies of a field (rules section 11)

`copies.rs` is a pure planner the world thread asks every `WORLD_STEP_MS` = **250 ms** (a queue moves and a copy
opens within a quarter second).

| Number | Value | Why |
|---|---|---|
| `cap` | 1,000 | rules |
| `open_at` | 800 | rules: a new copy opens when **every** open copy has passed it |
| `merge_under` | 500 | rules: the two emptiest copies together |
| `max_copies` | 4 a field | one box carries about 4,000 heroes (`realm_cap`); a fifth copy would only queue |
| `merge_grace_ms` | 60 s | a dip that refills does not close a copy |

- Load is counted in **tickets** (heroes in the copy and on their way), not the host's last count, so a burst of
  arrivals cannot overfill a copy. Arrivals and parties go to the emptiest open copy with room for all of them.
- A merge closes the emptier copy (ties: the newer) into the other, only while no tide runs and no boss is up in
  either ("at the end of its tide": altars and a boss fight are not cut off). One merge at a time per field.
- Moving a hero: `HostCmd::MoveOut` takes her out through the tick record's leave (followers do the same); her
  flush so far goes to the store; `HostMsg::Moved` carries her `Transfer` (sheet, outing state with the haul's coin,
  ring) and her ticket's last flush number. The gateway admits her to the other copy with the **same ticket**
  (her haul and roll gate stay keyed to it) and the flush numbers going on (so the store's request ids never
  repeat), arriving at `Field::ring_point` of the same ring. `transfer_of` + a join at `ring_point` are tested to
  equal the core's `transfer_out` / `transfer_in` (same outing, same hash).
- Her client gets `WResp::Moved` (field, copy, port, ticket) and sends HELLO there with the same ticket
  (`bot.rs` does; tested over UDP with a lockstep follower). If she never arrives (30 s, the ticket's life), she is
  banked whole, as a hero the server sends home is (Outing `left` 3): the server took her out of her copy, and she
  stood nowhere a gravestone could be raised. A closing copy whose heroes are all gone is stopped cleanly.
- Every copy of a field shares the field's seed (the same map: waystones and the gate where players know them);
  the loot rolls mix the host's id into the roll key so two copies never roll alike.

## The queue

- `realm_cap` = **4,000** tickets (fields and vaults) for one box (the gate of rules 13 is 1,000 heroes a field on
  4 cores; four busy fields is what one box carries). When the realm is full, or every copy of her field is full and
  the field has its `max_copies`, a ticket request answers `WResp::Queued { place, of }` and she leaves town for the
  queue. Places are pushed as they change; the ticket comes as a `Resp::Ticket` push. First come, first served; a
  waiter for a full field lets the next one by. `WReq::LeaveQueue`, or closing the connection, leaves it.

## Vaults (rules section 10)

- `WReq::VaultOpen { hero, vault, seals }`: the leader pays one VAULT KEY of the vault's field (row `field`: keys of
  THE MOON MARSH open THE MIRE CRYPT, and so on), debited by the server with a ledger row. The class trial (row 5)
  needs no key and is from class level 10 (job trial-sinks, below). A vault host opens (its own seed, `vault_monsters` = **4,000**, one
  thread) and she gets `WResp::Vault { code, ticket, port }`. The party joins with `WReq::VaultJoin { code }` while
  the run goes on and there is room (`party_max`, 8); the code is the invitation (T1's parties will send it).
- At most `vault_max` = **64** open at once (64 x 8 = 512 heroes, about an eighth of the box).
- Time limit and clean close: the core runs the timeline (15 minutes, 3 of overtime). The host closes **30 s**
  (`VAULT_LINGER_TICKS` 600: the chest is shown) after the run is WON or LOST, at once when every hero has left,
  after **60 s** (`VAULT_EMPTY_TICKS`) when nobody came, and **2 minutes** past timeline and overtime as a guard
  (`VAULT_GUARD_TICKS`). Closing banks everyone (`Leave::Vault`, Outing `left` 5) and stops the host; the gateway
  removes it. A vault nobody entered refunds its key.
- The chest (`R_VAULT_CHEST`): the loot crate has no vault source, so a vault chest is THE ARCHLICH's boss chest
  (rolls from RARE, the card and trophy rolls) once for each two of `chest_rolls(seals)` (2 and one a seal): 1 to 5
  rounds. The first round carries the Archlich's first kill. A lost vault pays its coin in the field (the haul).

## THE CLASS TRIAL (job trial-sinks)

- Rules section 3 makes the trial a solo vault of the trainer's at level 10; rules 10 says it is a vault row for one
  hero; neither names a key, so it takes none. A hero of class level 10 enters it alone from the town's CLASS TRIAL
  station (`VaultOpen{vault 5, seals 0}`); being in a party does not stop her (the party waits: `party_max` 1).
- Her win (the host's VAULT CHEST reward for row 5) is kept for good as a feat (`feats::CLASS_TRIAL`, store version 4)
  and pushed to her (`WResp::Trial`). It pays **no chest**: the trial costs nothing to enter, so a chest would be a
  free faucet every five minutes. Once passed she cannot enter it again. A loss pays the core's coin for the minutes.
- Since heroes are made as a class (open question 1), the trial's win cannot be "the class": it is what the trainer
  asks before he gives a job at 40, for coin (`job_change_cost`, balance.md). `WReq::Trial{hero}` tells the station
  and the trainer: the level asked, passed, her job, the job's level and price.
- Test: `gateway/tests/world.rs::the_class_trial_is_entered_alone_and_its_win_lets_the_trainer_sell_a_job`.

## Chests

The host turns each REWARD event into `HostMsg::Reward` with the ticketed heroes past the floor (and the boss
killed that tick, for a boss chest's first kill); the gateway rolls each one's chest (`Gateway::reward`): TIDE
CACHE, BOSS CHEST, the world boss's RELIC (best hundred) and EPIC, the vault chest. Everything is written at once
(chests are not part of the haul); the coin part was paid in the field and is banked with the haul.

## Heroes the host plays (dev bots)

`WReq::BotTicket { hero, field, ticks }` (only with `--dev-login --dev-bots`): a real hero from the store with a real
ticket, played by the core's class bot on the host (`driver.rs`): she fights for `ticks`, walks to the nearest
waystone and holds interact until she banks and leaves; if she is not out `DRIVE_HOME_TICKS` = **1,200** (60 s)
later she is recalled (banked, as a kick). She patrols the middle ring (`DRIVE_RING_PX` 4,200) with objectives
on. A vault's `drive_ticks` does the same in a vault. Her inputs go into the tick record like a player's. Why: a
realm of hundreds of bots then costs no follower simulations, which is what lets a week be lived in a test.
`WReq::Recall` takes such a hero out; a connection that ends recalls its own.

## Outing codes (the Outing push's `left`)

0 gate, 1 waystone, 2 disconnect (she fled: in a field she died where she stood and a gravestone holds all she
carried, nothing was banked), 3 kicked or recalled, 4 shutdown, **5 her vault closed**, **6 her field's host died**
(what was banked is kept, the haul is lost, she is free at once), **7 the ticket was never used**, 255 still there.

## Gravestones (rules section 7, `gateway/src/world/grave.rs`, 12 Dec 2026)

The field decides everything a stone does (`realm_core::Grave`: where it stands, its clock, who takes it back). The
gateway keeps what the field cannot hold. A flush with a fall and `grave.mark` moves her whole bag and what the
fall left of her haul into the store's GRAVE place (`Cmd::Grave` `Bury`) and writes the stone's row: field, place,
the moment it ends (now + its ticks left at 50 ms a tick), and the coin, class XP and belt charges the field holds
in it. `grave.taken` returns everything to her bag (`Take`); `grave.lost` destroys it (`End`). A flush applied twice
changes nothing (each step has its request id) and tells her once.

Whose clock: while she is in a field, the field's (`Grave::left`). While she is in none, the store's
(`Gravestone::expires`): the world thread ends the stones that are due once a second (`grave_sweep`), and a ticket
issued for a field or a vault first ends a stone that is due, else puts it into her outing with the ticks it has
left (`grave_outing`), so it stands in her next field as it stood, whatever happened to the server in between.

Wire: WORLD sub 9 `Grave{hero}` -> kind 10 `Grave{u64 hero, u8 why, u8 field, u16 x, u16 y (px), u32 seconds left
(0: none stands), u64 coin, u64 xp (what the field holds in it), u64 bag_coin, u16 items, u16 stacks (what lies in
the store's GRAVE place)}`. `why`: 0 the answer to a request, and pushed to her (in her field or in town) 1 when she
fell or fled, 2 when she took it back, 3 when its time ran out; in 2 and 3 the numbers say what was taken or lost.
`WorldStats` counts `graves_raised`, `graves_taken`, `graves_lost`. The inventory reply lists place 9.

Not a way round it: a player whose gateway connection drops is not sent home by the server (her field goes on until
its own timeout makes it a flee); `Recall` and `BotTicket` are for heroes the host plays (`dev_bots`); a stop, a
kick and a closing vault bank everything, as before.

## A host that dies

A host whose thread ends without `Closed` (a crash; `HostCmd::Abort` in tests) is taken for dead in message order,
never by wall time: a host sends everything (`Closed` last) before it is marked ended, and the world's question
(`HostMsg::Reap`) queues behind those messages, so the applier answers it only after the host's last flush and its
`Closed`, if any, however far behind the store is (a 1 s wall-clock grace once counted clean merges on a slow Windows
runner as dead hosts and dropped their tickets; `world::tests::a_clean_close_behind_a_slow_applier_is_not_a_lost_host`).
A dead copy lists nobody from the moment it is given up, before its heroes are free to take a new ticket
(`a_dead_copy_lists_nobody_once_its_heroes_are_freed`), and the gateway logs which host ended without closing, with the
panic message when its thread panicked. Its tickets are dropped: banked coin, XP and kept
drops are already in the store; the haul is lost, as when the whole server is killed (W1's rule). The planner opens
a new copy at once when the field has none. A ticket still held to a host when its slot is removed was issued after
the host's last read of its orders (a vault closes itself without the gateway's `stopping`): it goes unused (7, a moved
hero's haul and unbanked XP banked whole), never lost (`a_ticket_to_a_host_that_closed_by_itself_goes_unused_not_lost`).

## Bounties

Three jobs a day for each hero (12 Dec 2026, `gateway/src/world/bounty.rs`). The day is days since 1970 in UTC; the
three are different rows of `JOBS`, drawn from the day and the hero's id alone: BREAK A CAMP, SLAY A NAMED RARE, WIN A
RITE, OPEN TWO CURSED CHESTS, MINE FOUR EMBER VEINS, CUT FOUR SEAMS, PICK FOUR NIGHTSHADE, GATHER EIGHT NODES. They
count the rewards the gateway already rolls (`on_reward`: `R_CAMP`, `R_NAMED_RARE`, `R_RITE`, `R_CURSED_CHEST`,
`R_GATHER` with `seals` the node kind), so a party's camp counts for each hero paid. One that reaches its number pays
at once: 150 + 30 x class level coin and a tenth of her class level's XP step (at least 10), banked with the counts in one
outing delta (`OutingDelta::bounty`, store schema 7 `heroes.bounty` = day and three counts) under an id from the
event, so a repeat pays nothing; the coin and XP join her outing's tally. Wire: WORLD sub 8 `Bounties{hero}` ->
kind 9 `Bounties{u32 day, u8 n, n x (u8 job, u8 count, u8 asked), u32 coin, u32 xp, u8 changed}`, also pushed to her
field when a row moves (`changed` the row, 255 none). The world board shows TODAY'S BOUNTIES; the field says
"BOUNTY: ... 2/4" and "BOUNTY DONE: ... +COIN +XP".

## Wire

`T_WORLD` 0x60 (a sub-byte after it), `R_WORLD` 0x91, push `P_WORLD` 0xB1 (T1's social has 0x40..0x5F, 0x90, 0xB0) (tag 0). Requests: 1 Board, 2 LeaveQueue
(u64 hero), 3 BotTicket (u64 hero, u8 field, u32 ticks), 4 Recall (u64 hero), 5 VaultOpen (u64 hero, u8 vault, u8
seals, u32 drive_ticks), 6 VaultJoin (u64 hero, u64 code, u32 drive_ticks). Replies and pushes: 1 Board (u64 clock,
u8 n, n x (u8 field, u32 tide_in, u32 tide_left, u8 boss, u32 boss_in), u8 world_field, u32 world_in, u32 queue,
u16 m, m x (u8 field, u8 copy, u32 heroes), u32 vaults), 2 Queued (u64 hero, u8 field, u32 place, u32 of), 3 Vault
(u64 code, u8 vault, u8 seals, str host, u16 port, u64 ticket), 4 Moved (u64 hero, u8 field, u8 copy, str host, u16
port, u64 ticket), 5 News (u8 kind 1 field boss 2 world boss, u8 field, u8 boss, u32 in_ticks). A tick record's
last byte is now flags (bit 0 hash, bit 1 clock) followed by the hash and the clock.
The bestiary (14 Dec 2026): request 10 Kills (u64 hero) answers 11 Kills (u64 hero, u16 n, n x (u8 kind, u64
count)); push 12 Found (u8 rarity, u8 gear slot, u8 count) goes to a hero's field when a tick's kills drop items
for her.

`realm-gateway` flags: `--realm-cap --copy-cap --open-at --merge-under --max-copies --vault-max --vault-monsters
--dev-bots --clock-speed`. New copies the world opens take free ports (the client is told the port).

## Heroes play as their class (the NOVICE question)

The gateway already carried the whole `Sheet` (class, class level, job, gear, belt; the deck until it was removed, 13 Dec 2026) into the field (W1).
What a player sees as "made a class, plays a NOVICE" is the core's rule of rules section 3: below class level 10
every class is a NOVICE (`core/src/hero.rs`, `Hero::enter`), and a new hero is level 1. Tested end to end
(`heroes_play_their_own_class_level_job_and_gear`): a PRIEST of class level 45 with a job and worn gear is a PRIEST
of level 45 with that job and those gear points in a lockstep follower's field; a new PRIEST is a NOVICE of level 1.
A field also caps a hero at its top level + 2 (rules section 6), so a level 45 hero on THE FOOL'S ROAD plays at 12.
Changing either is a rules decision (open question 1).

## The proof

`a_compressed_week_of_bot_play_loses_and_doubles_nothing` (`gateway/tests/world.rs`, `run_week`): six fields and
vaults, 32 bots through the gateway's TCP wire (log in, make a hero, town, queue, a host-played outing or a vault
by key and code, bank the coin, log out, a pause longer in the realm's night), the realm clock at a week in 30 s
but never more than 4.5 realm minutes ahead of the slowest field copy (`CLOCK_LEAD`, under a tide's length: every
copy steps inside every tide, field boss and world boss window however loaded the box, so their counts follow the
clock, not the box; an idle box keeps the 30 s), field hosts at 250 Hz and vaults at 4 kHz, copy rules scaled (cap 8, open 6, merge under 4, three copies, grace
0.5 s), realm cap 24, and the busiest field copy killed halfway. A watcher samples every 20 ms that no hero is in
two hosts. At the end: every hero is nowhere and no ticket is left; each hero's coin in the store (bag and bank)
equals the coin the gateway reported banked for her outings, the killed host included; nobody's coin went down
across the kill; the store verifies; copies opened and at least one merge finished, the queue held and admitted
heroes, a vault closed, and the world boss rode about every six hours. (Heroes moved by a merge are counted,
not required: a merge often closes a copy its heroes have already left; the move itself is proven over the wire
by `a_player_in_a_closing_copy_is_moved_over_the_wire_with_her_haul`.) One run:

```
WORLD ok days=7.00 secs=36 heroes=32 cycles=182 outings=182 vault_runs=5 vault_joins=4 queued=161 queue_max=15
admitted=154 copies_opened=8 merges=7 moved=3 peak_copies=10 peak_heroes=25 tides=894 bosses=434 world_bosses=39
news=82 keys=5 vaults_closed=5 host_killed=1 tickets_lost=6 lost_outings=6 doubled=0/1471 coin_mismatch=0
kill_losses=0 left_placed=0 errors=0 verify=ok items=215 stacks=204 ledger_rows=2472
```

At this speed a five-minute tide lasts a few host ticks, so no tide is won and no field boss is killed in the
week; the chests are proven on their own (`a_reward_rolls_a_chest_for_each_hero_with_a_ticket`, and the host's
`a_reward_event_names_its_ticketed_heroes...` with a lost vault). The long version is the station word `world`
(Ubuntu, after each realm merge): `realm-world --bots=200 --days=7 --secs=7200` with hosts at 20 Hz, 2,000
monsters a field, copy rules cap 60 / open 45 / merge 30 / grace 60 s, realm cap 150, eight vaults, five-minute
outings, where tides last 3.5 s of real time. A three-minute smoke of those settings (100 bots, cap 30) gave
`WORLD days=7.00 outings=236 vault_runs=3 queue_max=34 copies_opened=2 merges=1 moved=0 tides=3793 bosses=997
world_bosses=53 host_killed=1 tickets_lost=18 doubled=0/8904 coin_mismatch=0 kill_losses=0 verify=ok`.

## Open questions

1. **NOVICE below level 10.** Heroes are made as a class (the shell's builder) but rules section 3 makes them NOVICEs
   until 10. The class trial's win is now the feat the trainer asks before a job (job trial-sinks, above), not the
   class. Either the core drops the NOVICE rule for heroes made as a class, or the builder makes NOVICEs and the
   trial's win also sets the class. Not changed here (the core is not this job's).
2. **The Godot client and `WResp::Moved`.** The realm client (C1/C2) does not yet follow a move: until it does, a
   player whose copy closes is banked whole after 30 s. `bot.rs` shows the handling (HELLO the new port with
   the same ticket).
3. A tide is never won in the compressed week; the station's week at 20 Hz is where won tides and killed bosses with
   real chests show. The world boss rides in every copy of its field (each copy's own DEATH and chest): intended by
   "every copy surges together", but it multiplies RELIC rolls by the copies.
4. A vault's party is anyone with the code until T1's parties send it. Seals are chosen by the leader with no
   unlock rule.
5. `realm_cap` 4,000 and `vault_max` 64 are guesses for one 4-core box; the load test should set them.

## Soak population (realm-world)
The soak sends every bot to THE FOOL'S ROAD for realm hours 0-12 of each day (copies open), then the wave leaves for the other fields and the road's copies merge; `worldlong.sh` uses short outings (600 ticks) and a 5 s merge grace so one realm day (86 s at 600 s) can show both. Pass needs merges >= 1 (and moved >= 1 in the station line).
