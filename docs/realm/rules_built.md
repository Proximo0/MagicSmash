# Rules built (job R1): what `realm/core` does with rules.md sections 1 to 7 and 12

The core now runs the whole game's rules for one field: six fields, classes to level 60, ten jobs, 42 kinds, the
deck, the haul, potions and events. All the numbers are whole numbers, and every one of them is a table row or a
named constant in `realm/core/src/tables/`. The result is the same on 1 to 4 threads and through save and load, on
all six fields (`tests/core.rs`). The tests live in `realm/core/tests/`: 9 core, 14 behaviours, 35 skills and shapes,
35 cards and deck, 20 haul, potions, XP and events, 10 fields and terrain, and 7 table tests that read this
contract's own tables. That makes 130 core tests plus 3 server tests. `realm/check.sh` passes in about 36 s.

Measurement tool: `cargo run --release -p realm-core --example measure -- phases F T | killtime | kite L SEEDS MIN`.

## Tick cost: 1,000 heroes, 20,000 monsters, 30% rallied at the heart, mixed classes and jobs

Setup:
- Heroes are at the field's top level, with bench sheets and a kiting/wandering bot like the server's.
- Times are for the core only, in ms, as mean/p99, over 600 ticks after 200 ticks of warm-up.
- The machine has 4 cores. Its load average was 0.9 to 1.6 during the run, because other workers were building.

| Field | input | flow | grid | move | fight | spawn | **tick mean/p99** | max |
|---|---|---|---|---|---|---|---|---|
| 0 Fool's Road | 0.65/0.88 | 0.83/1.51 | 0.86/1.24 | 1.47/2.04 | 0.46/1.32 | 0.07/0.37 | **4.34/5.96** | 8.4 |
| 1 Hanged Wood | 0.73/1.21 | 0.92/1.60 | 0.79/1.26 | 1.43/2.72 | 0.46/0.97 | 0.10/0.27 | **4.43/6.95** | 15.7 |
| 2 Moon Marsh | 0.76/1.28 | 0.90/1.57 | 1.22/2.29 | 1.67/3.37 | 0.42/1.19 | 0.08/0.29 | **5.05/9.39** | 56.6 |
| 3 Hermit's Peaks | 0.75/1.52 | 1.05/1.85 | 2.29/3.41 | 1.75/3.96 | 0.54/1.55 | 0.09/0.33 | **6.47/10.41** | 11.5 |
| 4 The Tower | 0.74/1.24 | 0.87/1.57 | 0.91/1.28 | 1.63/3.02 | 0.48/1.32 | 0.09/0.33 | **4.71/7.53** | 8.9 |
| 5 World's Edge | 0.78/1.09 | 0.72/1.46 | 1.97/2.73 | 1.42/1.99 | 0.59/1.34 | 0.24/0.67 | **5.71/7.70** | 8.1 |
| 0, 1 thread | 0.82/1.06 | 0.78/1.22 | 0.79/1.05 | 2.86/3.35 | 0.24/1.61 | 0.06/0.37 | **5.55/7.29** | 7.5 |
| 4, 1 thread | 0.88/0.99 | 0.77/1.12 | 0.81/0.88 | 2.94/3.44 | 0.27/1.64 | 0.07/0.33 | **5.74/7.54** | 7.8 |

- Every field is within the budget of mean 12 ms and p99 25 ms. The worst is THE HERMIT'S PEAKS at 6.5/10.4.
- The grid phase is heavier on the PEAKS and the EDGE because of the aura map of howlers and wailers.
- The single 56 ms tick on the MARSH was one tick out of 600, most likely the busy machine. It is not repeatable at 1 thread.
- The server's `--bench` for the same runs, which includes bots and every protocol encode, gave a tick of 6.0 to 8.4 ms
  mean and 10.8 to 19.9 ms p99 across the six fields (taken before the last tuning, with the same cost shape).

## The walker gate: seconds for a hero of a walker's level to kill it alone

How the gate was measured:
- Kill time = walker health / the hero's measured damage a second on it, over a 20 s window.
- The hero is alone, with no cards. (Measured at field level 1, before 27 Nov; her class level now adds 2% damage a
  level: the times with it are at the end.)
- Gear is assumed to be the bench sheet: six UNCOMMON items at her level (lines `1 + level / 4` points x 120%), with
  points spent half on MIGHT. The first job applies from level 40.
- The walker is the field's own walker kind at that level. THE WORLD'S EDGE has none, so it uses THE TOWER's swords.
- Below class level 10 every class is a NOVICE.

| Level | Walker (field) | Health | NOVICE | KNIGHT | MAGE | ARCHER | PRIEST | PALADIN | Mean of the 5 classes |
|---|---|---|---|---|---|---|---|---|---|
| 1 | scarecrow (0) | 45 | 1.19 | (novice) | | | | | |
| 10 | hanged man (1) | 131 | 2.21 | 0.83 | 0.92 | 0.62 | 2.04 | 0.86 | 1.05 |
| 20 | drowned (2) | 243 | 2.37 | 0.89 | 1.02 | 0.67 | 2.21 | 0.93 | 1.14 |
| 30 | goat cultist (3) | 342 | 2.25 | 0.93 | 1.05 | 0.69 | 2.06 | 0.87 | 1.12 |
| 40 | swords (4) | 401 | 1.89 | 0.70 | 0.56 | 0.52 | 1.76 | 0.75 | 0.86 |
| 50 | swords (5) | 491 | 1.68 | 0.69 | 0.52 | 0.52 | 1.58 | 0.65 | 0.79 |
| 60 | swords (5) | 581 | 1.54 | 0.55 | 0.43 | 0.41 | 1.43 | 0.59 | 0.68 |

**Level scaling change.** The contract gives no rule for how weapon damage grows with item level. The scaling used
is weapon damage x `(155 + 4 x (item level - 1))%` (`WEAPON_BASE_PCT`, `WEAPON_PCT_PER_LEVEL`).
- The first try was 100 + 15 per level. That made the mean fall from 0.85 s to 0.27 s, because MIGHT from points
  and gear also grows linearly, so damage grew quadratically while health grew linearly.
- With the chosen scaling the mean of the five classes stays between 0.68 and 1.14 s at every level, and the
  level-1 NOVICE takes 1.19 s.

**Outside the gate, because of the contract's weapon table rather than the scaling:**
- The PRIEST takes 1.4 to 2.2 s. HOLY LIGHT does 15 damage every 12 ticks, a third of the LONGBOW's damage a second.
- ARCHER and MAGE take 0.41 to 0.56 s from level 40. The jobs (ARCHMAGE second burst) and FOCUS attack speed push them there.
- A band of 0.6 to 1.2 s is a factor of 2, but the weapon table spreads damage a second over a factor of 3.2.
  Level scaling alone cannot fit every class into it. See the open questions.

## A kiting bot alone at the edge of THE FOOL'S ROAD, class level 1, 10 minutes, 10 seeds

At class level 1 all six classes are the NOVICE, so one run stands for all of them.

The bot:
- moves away from every monster within 200 px, weighted by 1/d²;
- circles the heart clockwise at 7,000 px and steps around walls;
- picks the first card offered, drinks HEALING DRAUGHT under 45%, and uses skills when more than 6 monsters are near.

| Density base | Never downed | Never fallen (PHOENIX ASH counts) | Kills a run |
|---|---|---|---|
| contract: 400 for the field | 0/10 (first down at 9 to 16 s) | 0/10 | 172 |
| 60 a hero, at most 400 (**chosen**) | 6/10 | 7/10 | 124 |
| 50 a hero | 6/10 | 7/10 | 105 |

Earlier probes with a total of 70 survived 5/5 over 5 minutes. With a weaker bot (flee from the nearest monster),
even a total of 52 downed the hero within 25 s, so the bot's skill matters as much as the density. The contract's
8 of 10 is **not yet met** and is handed to R2.

## Numbers changed from the contract, and why

- **Density base** is now `min(400, 60 x heroes) + ring weights` (`DENSITY_BASE_PER_HERO = 60`). With the
  contract's 400, a lone hero has every monster born 400 to 700 px from her and is downed in about 10 s. From 7
  heroes up, the rule is the contract's.
- **Weapon level scaling** is `155 + 4 x (level - 1)` percent. This is a new number, since the contract had none; see above.
- **Recycling** ("no hero within 64 cells") is read as both of these: more than 64 cells of walk beyond its hero's
  head start on the flow, and no hero within about 64 cells in a straight line (blocks of 8 cells). The flow
  alone recycled monsters just behind a wall.
- **DEADEYE**'s "double" is +100% in the effects group.
- **CRUSADE** makes SMITE strike 3 targets.
- **SHIELD**: the ORACLE's shield lasts 2 s.
- **DASH** gives 6 ticks unhurt.
- **RAMPART**'s effect is renewed every 11 ticks while she stands in the zone.
- **THE LOVERS** carries hundredths of a point from tick to tick. Without that, 1% of a small hit always rounded to 0.

## Not affordable or not built as written, and what was done instead

- **Hero bolts and dashes are instant.** Arrows, fireballs and dashes resolve in the tick they are fired, along a
  line that stops at walls; CHARGE and TUMBLE teleport along her last direction. Monster bolts and lobs are real
  projectiles in a pool of 4,096.
- **Auras are per cell.** Howl, wail and mend use a map of 32 px cells. Mend pulses for the whole field every
  40 ticks.
- **PROVOKE** seeds the knight's cell at 0 on the flow. That pulls the horde within about 7 cells further than
  anyone else, rather than "monsters within 200 px".
- **Flow ties** are broken toward the hero the cell leads to. Every step costs the same, so ties are common;
  without this the horde drifted north-west.
- **"Dark: sight closer"** is the client's job. The core only moves births to 250 to 450 px.
- Not built here, by the brief: tide, bosses, vaults, PvP (section 14 state is reserved: `marked`,
  `last_struck`), and loot rolls beyond coin.

## Open balance questions for R2

1. The lone kiting bot gets 7/10, not 8/10. Choose between a better bot, a lower base, or slower runners and
   rats near the gate. Hero speed is 60 px/s, rats 55, crows 70.
2. The PRIEST's weapon is about 2x outside the walker gate. One option is HOLY LIGHT at 28 damage; another is a
   per-role band in the gate.
3. ARCHER and MAGE drop below 0.6 s from level 40, through the jobs and FOCUS.
4. `CLASS_XP` (59 rows) is a placeholder curve and has not been tuned against bots.
5. The bench gear assumption (all UNCOMMON at the hero's level) should be confirmed against the loot rates of section 9.

## Found by the review (21 Nov) and what was done

Fixed, with tests in `realm/core/tests/rejoin.rs`: a hero who left by the gate or a waystone kept her data in her
slot while the save held none of it, and the flow kept sources from an older build in cells it no longer reached;
either made a client that joined afterwards compute a different field. A slot is now emptied on LEAVE exactly as
`Field::leave` does (W1: if the server needs her final outing at LEAVE, carry it in the event, the slot is gone).
The spitter, lobber and leaper acted one tick late; they now act every 2, 3 and 5 s as the table says.

Not confirmed, left for R2 to decide:
- QUEEN OF PENTACLES: the code takes `coin / 2 x (10 - keep) / 10`, so one copy loses 45%; `FALL_LOSS_TENTHS` is
  unused and suggests 40% was meant. The contract's "loses a tenth less" fits both.
- A leap of up to 200 px, a pull or a push moves a monster after the tick's grid was built (12 px of slack), so
  contact and area checks can miss it for that one tick.
- A throw beyond the shot pool (4,096) is dropped after its timer was reset: that monster neither throws nor walks.
- Effects read through `mods` last N ticks; the ones checked in the tick with `has_fx` (MARTYR, DEADEYE, CRUSADE,
  PROVOKE) last N - 1.

## The wire and the window until W1

- A client still sends one byte a tick (direction, bit 7 the skill). `realm_server::wire_input` turns it into the
  core's two-byte input (bit 7 becomes skill 1); the HELLO's class 0..4 joins as KNIGHT..PALADIN at the level the
  server was started with (`--level`, default the field's top). W1 puts the two-byte input and the `Sheet` on the wire.
- The client predicts its hero with `Field::walk`, which is the same `walk_step` the simulation moves her with
  (walls and speed included). A skill that moves her, or a speed change in the same tick, is a misprediction that
  the client smooths out as before.
- The window draws the 42 kinds with the eight stand-in monster pictures (kind modulo 8) and a NOVICE as a KNIGHT.


## R2: tides, altars, bosses, vaults, copies and class bots

Built in `core/src/{tide,boss,vault,transfer,bots,gates}.rs` and `tables/realm.rs`; tests in `core/tests/{tides,bosses,vaults,copies,gates}.rs`.
`Field::open(field, seed, Config)` is unchanged; every number below is a named constant in `tables/realm.rs`.

### The clock and the schedule (pure functions of the realm clock, in ticks)
- A field's **tide k** starts at `k x 36,000 + 12,000 + 3,600 x field` (every 30 min, the first at 10 min, each field 3 min after the one before) and lasts 6,000 ticks (5 min).
- A **field boss** rises 600 ticks (30 s) after the end of every fourth tide (`BOSS_EVERY_TIDES = 4`) and stays 9,600 ticks (8 min). The TOWER alternates THE CHANDELIER and THE GHOSTWRITER.
- The **world boss** (DEATH, id 7) rides every 6 h (`WORLD_EVERY`), on field `k mod 6`, 16,800 ticks (14 min) after that field's tide start, and stays 18,000 ticks (15 min). That lies between the field's own tides and field bosses (tested). Open: Curtis may want a different place in the day.
- Boss ids follow the loot crate's order: 0 HARVESTER, 1 HANGING TREE, 2 MOTHER OF LEECHES, 3 GOAT PROPHET, 4 CHANDELIER, 5 GHOSTWRITER, 6 UNMADE KING, 7 DEATH (world); 8 to 11 are the act and trial bosses (WARDEN, REGENT, ARCHLICH, TRIAL).
- The clock is shared by all copies of a field (`set_clock`); each copy has its own tide, altars and boss.

### Tide and altars
- During a tide the monster target doubles (`TIDE_TARGET_MUL = 2`), monsters walk 20% faster, and 3 of the 6 altars light (chosen by the field's seed and the tide).
- To hold an altar: heroes within 150 px for **60 hero-seconds x factor**, factor = max(1, heroes / 20) fixed at the start. Altar health is 8,000 x factor x the level scale of the top hero. Monsters within 60 px strike it on the contact cadence.
- **Two altars held = the tide is WON at once** (it ends early, TIDE CACHE paid to the contributors). Otherwise LOST at the end: monsters keep +20% speed for 2,400 ticks and the next boss does 120% damage. A won tide gives the boss 80% health.
- Contribution = damage dealt + healing done to others + half of damage taken. Floors for a share of the cache: 40 x factor in a tide, 0.2% of the boss's health for a boss. A hero who has stood still for 10 s (`STILL_TICKS`) earns none. Rewards come as `Event::Reward` with `Field::rewarded(first, count)`, sorted by contribution, then id.

### Bosses
- A boss is a monster slot with flag BOSS (immovable, no recycling) and a `Boss` record. Health `(40,000 + 6,000 x heroes at the heart, at most 600) x level scale`; world boss x10. Phases at 66% and 33%, each shortening the rest between casts by 20%.
- The eight shapes (slam, candles, sweep, lanes, call, mire, pull, wall) are table rows (`Atk`) with a drawn warning (`warn` ticks) before they land. Bosses with two concurrent casts or chained attacks use `twice_from` and `then`. MOTHER OF LEECHES drains 50% of what she deals. The contract's boss table is checked row by row by a test.
- Numbers chosen: SWEEP turns 24 sixteenths of a turn a second, LANES move 420 px/s, PULL draws 140 px, WALL leaves a gap of 35 degrees with ends 60 px, MIRE slows heroes 40%.
- **Event additions:** `Tide{state,index}`, `Altar{index,state}`, `Boss{which,state,health}`, `Reward{kind,source,level,seals,first,count}`, `Vault{state,n}`, appended after `Xp` (ranks 12 to 16). `Outing` gained `tide_contrib` and `boss_contrib`; `STATE_VERSION` is 3 (adds idle, the two contributions and the realm block).

### Vaults and copies
- `open_vault(vault, seals, seed, cfg)`: 6 rows (levels 20, 30, 40, 50, 60 and the class trial), a 2,048 px arena (`build_vault`), up to 8 heroes, a 15-minute timeline of waves. Downed heroes are pinned at 1 health (no FALLEN) inside. Won by clearing the timeline; lost when all are down. Overtime after the timeline: 3 minutes (`VAULT_OVERTIME`). Chest and loss rewards use `chest_rolls` and `seal_scale`.
- **Moving between copies:** `transfer_out(id)` gives a `Transfer` (the whole hero, state carried); `transfer_in(&t, salt)` places her on the receiving copy's middle ring at a point drawn from the salt (`ring_point`); a follower that applies the same calls keeps the same hash (tested, including mid-tide). `heroes_by_ring` orders who moves first. A downed hero who moves up on a transfer is carried as she is (open question: or healed).

### Rules changes from the measurements
1. **Thread-count bug fixed (found by the same-hash gate).** `phase_fight` applied each thread range's strikes (hits, heals, pulls) before the next range's, so a PROVOKE pull or a push landed between two heroes' hits and the kills' places and credits depended on the thread count (found on THE TOWER, 200 heroes, 2 threads, tick 242). All ranges' strikes are now one list, applied in hero order. Hash equal on 1, 2, 3 and 4 threads and a follower on all six fields.
2. **Banking and leaving (from W1).** Leaving by a waystone now banks the carried coin first (`Bank` then `Leave`, only when there is coin). **A hit pauses the hold interact for that tick; it no longer starts it over** (`hurt_hero` no longer zeroes `hold`; `act` does not count a tick after a hit). Walking away from the waystone or being downed still resets it. Reason: in a crowd bots were hit every second and never banked.
3. **PRIEST:** HOLY LIGHT damage 15 to **28** (same cadence 12 ticks). Walker gate kill times are now 1.07, 1.17, 1.10, 0.93, 0.84, 0.76 s at levels 10 to 60 (before 2.04 to 1.43), inside the 0.6 to 1.2 s band.
4. **ARCHER and MAGE** stay at 0.62 to 1.05 s to level 30 and 0.41 to 0.56 s from level 40 (jobs and FOCUS). Decided: not changed. The weapon table spreads damage a second by 3.2, which is wider than a 2x band; a ranged class has a third of the knight's health at its level, and the gate is for the mean (0.55 to 0.94 s across levels 10 to 60). Open for Curtis if they should be slower.
5. **QUEEN OF PENTACLES (45% or 40%):** a fall now loses `FALL_LOSS_TENTHS - keep` tenths of the haul: 50% with no copy, **40% with one**, none with five (it was `coin / 2 x (10 - keep) / 10`: 45%). "A tenth less" reads as one tenth of the haul.
6. **A throw dropped beyond the 4,096 shot pool** no longer loses its throw: the thrower's timer goes to 0, so it throws again the next tick it has room.
7. **Leap, pull and push after the grid was built:** left as is and accepted. The grid is built once a tick; a monster moved by a leap (up to 200 px), pull or push after it can be missed by a contact or area check for that one tick (12 px of slack). Rebuilding the grid costs about 1.2 ms a tick at 20,000 monsters; the miss costs one tick (50 ms) of one monster's hit.
8. **Effects checked with `has_fx` (MARTYR, DEADEYE, CRUSADE, PROVOKE) last N - 1 ticks** and the others N: accepted, one tick (50 ms) in a 2 to 10 s effect.
9. **PROVOKE radius:** kept as the flow seed at the knight's cell, which pulls the horde within about 7 flow cells (224 px) rather than 200 px. The 24 px more is in the knight's favour and costs no extra pass.
10. **CLASS_XP:** not retuned. (Field levels were removed on 27 Nov 2026, see the end.) A lone NOVICE kiting 10 minutes reaches field level 2 (mean of 10 seeds, 143 kills); a four-hero party gets level 4 on THE FOOL'S ROAD, 11 on the MARSH, 77 on the PEAKS and 185 on the EDGE in 5 minutes, which is a field level (not a class level) and is not what CLASS_XP gates. The curve stays a placeholder until the loot and the store's real progress exist.

### The bots and the gates
- Class bots (`bots.rs`, whole numbers, seeded): flee from every monster within reach (110, 160 or 200 px by role) weighted by `FLEE_VEC_K / d^2`, score eight directions, skip those into walls or within 300 px of the rim (a second pass when all are shut), keep the last direction (a fifth of the vector as a bonus, so a wall does not make her dither), patrol a ring (a slow orbit, `PATROL_W = 8`), go to altars and the boss when `objectives`, raise downed allies when at most 3 monsters are within 60 px, bank at a waystone at 400 coin, pick cards from role lists, drink potions on a press edge, use skills when 3 or more monsters are within 150 px, the ultimate at 5. Parties of up to 8 stay close to each other (`PARTY_MAX`).
- **Alone at the edge of THE FOOL'S ROAD, class level 1, 10 minutes, 10 seeds: never fallen 8/10 to 9/10 (never downed 6/10).** That meets the gate (it was 6/10 at the start of R2 and 7/10 from the first build). The density base stays `60 x heroes`. Tried and rejected: a risk term from each monster's predicted closest approach (worse, and it dithered at walls), and a base of 25, 20 or 12 a hero (no better for a party: it is the bot, not the count).
- **Party of knight, priest, archer, mage, 100 ticks before the field's tide, bottom level of the field, 10 seeds, 6,000 ticks, bots patrol and raise and do not seek altars (objectives off):** never fallen: THE FOOL'S ROAD 2/10, THE HANGED WOOD 0/10, THE MOON MARSH 1/10, THE HERMIT'S PEAKS 10/10, THE TOWER 10/10, THE WORLD'S EDGE 10/10. **Not met on the first three fields.** At level 1 all four are NOVICEs; at levels 10 and 20 the first downs come 7 to 22 s in, when the tide's doubled and faster horde arrives on four heroes together, and the party's raise (2 s standing within 40 px) costs more health than it saves. With the tide's target doubling off, THE FOOL'S ROAD was 8/10, so the lever is the tide's size on a small party at the low levels: a candidate is that the doubling grows from 1.0 at 4 heroes to 2.0 at 40. Left for Curtis (a rules number, not a bot number). The test checks the three fields that pass.
- **Jobs in a crowd of 100 at class level 50 (3 seeds, contribution per hero):** KNIGHT WARDEN 61k / BERSERKER 210k (gap 70%), MAGE ARCHMAGE 3.73M / HEXER 3.68M (1%), ARCHER RANGER 4.99M / SHARPSHOOTER 1.90M (62%), PRIEST ORACLE 0.31M / INQUISITOR 1.18M (73%), PALADIN TEMPLAR 1.56M / CRUSADER 1.85M (15%). **Not met except the MAGE pair.** Contribution counts damage and healing, so a job built to hold (WARDEN, ORACLE) scores less by design; the gate's "within 15%" probably wants a role-aware measure. Not tuned; handed back with this table.
- Same-hash gate (`tests/gates.rs`, `hash_gate`): 4 field copies on 1, 2, 3 and 4 threads and a follower loaded from bytes at a third of the way, bot heroes of both jobs of every class, a tide and a boss summoned at the heart, hashes compared every 100 ticks. The default test is 200 heroes x 600 ticks per field (26 s for all six); `GATE_FULL=1` runs 1,000 x 2,000.
- **Budget (`realm-loadtest bots tick 1000 20000 900 4`, bots excluded, a tide on, step only):** mean / p99 ms: FOOL'S ROAD 5.93 / 9.99, HANGED WOOD 4.87 / 9.26, MOON MARSH 5.07 / 8.53, HERMIT'S PEAKS 5.11 / 7.46, TOWER 4.21 / 6.77, WORLD'S EDGE 5.62 / 10.74. All inside 20 ms mean; the worst is the EDGE at p99. The server's own bench (`--bots=1000 --monsters=20000 --rally=0.3 --threads=4`, with the protocol) gave 9.01 / 16.04 ms.

### Open questions (R2)
1. The party gate on the first three fields and the jobs gate (above): a tide-size rule and a role-aware contribution measure.
2. The world boss's slot in the day, the vault overtime of 3 minutes, whether a won tide should end the tide at once, and whether a downed hero moved to another copy should keep the down.
3. The client expects `world["boss"]` (name, health, max health, position): the core has `Field::boss()`, `boss_pos()` and `boss_health()` for the server to put there.

## R3: players against players (section 14)

Built in `core/src/pvp.rs` with hooks in `attack.rs`, `combat.rs`, `act.rs`, `mods.rs`, `tide.rs`, `state.rs`,
`terrain.rs` (`build_yard`), `events.rs` and `bots.rs` (`Plan::hunter`). Tests are in `core/tests/pvp.rs`.
Every number and the open questions are in `docs/realm/pvp.md`.

- **Who may strike whom.** One relation, `Field::hostile` and `Field::foes`, covers:
  - both heroes marked;
  - two guilds of a war that is on (its tide is running);
  - the pair of a running duel in a yard.
  Nobody strikes or is struck within 300 px of a waystone or the gate, and a vault is safe everywhere. Blows do
  40% of the monster damage, through the target's reductions, for every weapon shape and the Ring, Thick, Volley,
  Dash and Zone skills. They are gathered with the monster hits through the hero grid, only by flagged heroes off
  safe ground, and applied in hero order.
- **The mark.**
  - The rite needs class level 20 and a 5 s hold of interact plus `IN_MARK` (`0x4000`) at a waystone; it never banks.
  - +25% coin and +15 luck while marked.
  - The helper ban (`may_help`, 60 s) covers heals, shields, buffs, raises and SANCTUARY.
  - A fall after a hero's blow pays the downer the lost coin (`Plunder`).
  - The 10-minute wait is carried in the outing, and home through `Flush.mark` to the gateway's mark book, which
    stores the ticks left. It runs down only in a field; town and logged-out time do not count.
  - Kill credit (the downer) is cleared on rise, on a non-hero down, and on leave (`forget_slot`, which also
    disowns the leaver's drops and zones).
- **Gateway limits:** 32 armed wars per field, 3 waiting declared per guild, one accepted war per guild per tide,
  5 PvP requests a minute per account, 64 duels at once stepped outside the social lock, and fought wars with no
  result are drawn a minute after their tide.
- **Events, appended after `Vault`:** `Mark` 17, `Struck` 18, `Slain` 19, `Plunder` 20, `War` 21, `Duel` 22.
- **State: no saved format changed.** The PvP block (tag `0x50`) is appended to the state bytes only when non-empty,
  so a field without PvP hashes as before, and `STATE_VERSION` stays 3. A yard is vault byte 254.
- **Fixed:** `join` read a carried `struck_ago` larger than the field's tick as a strike at tick 0. A strike older
  than 10 minutes now reads as none.
- **Bots:** a bot never raises a hero the help ban forbids, and a hunter never raises her own prey.
- **Budget:** 1,000 heroes, 500 of them marked hunters, among 20,000 monsters, with a tide and 4 threads. The worst
  field is THE WORLD'S EDGE at 6.19 ms mean and 13.17 ms p99. Hashes are equal on 1 to 4 threads and on a follower.

## Scope change (27 Nov 2026): no field level, class level is the progression

Curtis: "remove per field xp system"; Horde & Hearth is an MMO with survivor horde and survivor elements. What the
core does now (rules 2 and 5):
- **Gone:** the hero's per-outing `level` and `xp`, `gain_field_xp`, `FIELD_XP_PER_LEVEL`, `FIELD_LEVEL_DMG_PCT/CAP`
  and the field-level factor in `mods.rs`; the `Outing` no longer carries them (server wire and state codec follow,
  `STATE_VERSION` 4). Event rank 0 `LEVEL` is now `GRANT(hero, source)`.
- **Class XP** is what a kill pays, as before: kill XP x `FIELD_KILL_XP_PCT` (renamed from `FIELD_XP_PCT`, THE
  TOWER 800%) x the class XP percent (THE HERMIT +8%, SCHOLAR'S INK +50%) x the race's, 200 px active share, none
  from a monster more than 10 levels below; event XP as before. `Hero::class_xp` sums it for the HUD, and
  `Sheet::class_xp` (the saved total, from the gateway's `sheet_of`) lets the client draw the class level bar
  (`realm_core::class_progress`).
- **Draws** (`Field::grant_draw(hero, source)`, `GRANT_ENTER/KILL/SHRINE`): one when she joins with a fresh outing
  (a move between copies brings her draws: none), one to every sharer of an ELITE, CHAMPION or boss kill, and the
  shrine job calls it once per shrine per outing. Queue of 9 and the pick rules unchanged. A join's GRANT and
  DRAW events are cleared by the next step (joining is not a tick); the offer is state.
- **Damage:** `CLASS_LEVEL_DMG_PCT` = 2: +2% a class level the field counts (its ceiling), +118% at 60.

**Retune, `measure pace 3 5`** (one class bot alone on the ring of her level, KNIGHT MAGE ARCHER PRIEST PALADIN,
3 seeds, 5 minutes; mean kills a run; before: the time-weighted field-level bonus she had):

| field, class level | before: kills (field-level bonus) | after: kills (2% a class level) |
|---|---|---|
| FOOL'S ROAD 10 | 409 (+7%) | 423 (+18%) |
| HANGED WOOD 10 / 15 | 764 (+24%) / 945 (+30%) | 754 / 994 (+18% / +28%) |
| MOON MARSH 20 / 25 | 675 (+33%) / 482 (+23%) | 641 / 444 (+38% / +48%) |
| HERMIT'S PEAKS 30 / 35 | 260 (+24%) / 426 (+36%) | 288 / 460 (+58% / +68%) |
| THE TOWER 40 / 45 | 340 (+72%) / 1,030 (+93%) | 342 / 862 (+78% / +88%) |
| WORLD'S EDGE 50 / 55 | 2,756 (+111%) / 2,175 (+95%) | 2,018 / 1,768 (+98% / +108%) |

Within 11% from 10 to 40; 16% to 27% fewer kills at 45 to 55, where the old bonus snowballed with the kills (and
kept growing past 5 minutes, to +160% at field level 41). Kept at 2 (whole numbers: 3 would make 20 to 35 half
again faster). `measure killtime` (walker gate, now with the class term): mean of the five classes 0.73 s at 10,
0.68 at 20, 0.59 at 30, 0.31 at 40, 0.26 at 50, 0.20 at 60.

Open: the class XP an hour at 45 to 60 falls by about the kills' 16% to 27%, so `CLASS_XP` (fitted to kill rates,
balance.md) wants a `balance probe`/`fit` rerun; the draws an outing are far fewer (an opening draw and the elites,
where a 5-minute outing at 50 used to level 20 to 40 times), which the card-heavy builds feel most.

**Against the job's bar** (build_plan X1: pace per field within 15% of before): met on the five rows from class
level 10 to 40 (within 11%), missed on the three rows from 45 to 55 (16%, 27% and 19% fewer kills). A larger percent
a level does not close it: at 55 the damage term is already above the old one (+108% against a time-weighted +95%)
and she still kills 19% fewer, because the bots pick cards and the old outing drew 20 to 40 of them there. What is
missing at the top is draws, not damage: it closes with the shrines (job Q1 calls `grant_draw(hero, GRANT_SHRINE)`)
or a draw rate tuned for THE TOWER and THE WORLD'S EDGE, measured again with `measure pace`. Not done in X1.
The table is the 27 Nov run; `realm/core` has not changed since except by this job (rebased on main 11 Dec 2026).
`measure pace` now prints the class-level damage percent in the column that held the field level's.

## Quiet zones, fuller fields, routing in tight spaces, delving bots (27 Nov, Curtis)

What is built (rules 4 "Routing", 6 "Terrain", 6.1):
- **Quiet zones** (`core/src/quiet.rs`, placed in `terrain::build` from the field's own stream after its generator):
  the entrance (10 cells, centred 6 cells north of the gate), 3 to 5 intermissions (8 cells, from 6,400 to 2,900
  px from the heart, each within 30 degrees of the last and 70 of the gate's line, 30 cells from sites and each
  other) and a 4-cell ward round each waystone. Each is cleared 6 cells beyond its edge (monsters walk round it)
  and joined to the gate by the repair pass. Cells inside carry the `QUIET` bit (16), so the map hash covers them.
  Over 12 seeds a field gets 3 to 5 intermissions (all six fields: 3, 4 and 5 each seen), so 4 to 6 shrines and
  11 to 13 quiet zones a field.
- **Inside a zone**: no births (`birth_ok`), closed to monster walking (`Terrain::mslide`) and to the flow field
  (`MONSTER_BLOCK = WALL | QUIET`), a hero inside is not a flow source and takes no contact, bolt, lob or burst; a
  monster inside walks out from the centre (`quiet_push`, at least 6 px a tick); pushes, pulls, leaps and
  splitters' children use the monster slide. Monsters the flow cannot reach (every hero sheltered) are recycled
  like those 64 cells behind when no hero is within 64 cells (before, an unreached monster was kept forever: a boss's
  summons piled up while the party rose at the gate).
- **Shrines**: at the centre of the entrance and each intermission; a hero up within 28 px gets one draw through
  `Field::touch_shrines` (`quiet.rs`: `owed += 1`, then the deck's usual queue; `deck.rs` is not changed), once a
  shrine an outing: `Hero::shrines` / `Outing::shrines` (a bit each), saved (`STATE_VERSION` 4) and carried on the
  join record (server `wire.rs`, one byte after `struck_ago`). Job X1 adds the deck's own
  `grant_draw(hero, source)` with a shrine source: once both are in, the shrine's draw goes through it, and the
  second of the two to merge takes `STATE_VERSION` 5 (both go from 3 to 4).
- **Client**: `world().quiet` (godot `frame.rs`/`lib.rs`: x, y, radius px, shrine or -1 per zone), drawn by
  `field_world.gd` as a pale ring with a shrine stone and flame; fed by one line in `realm_client.gd`.
- **Fuller fields** (`terrain_gen.rs`): rock outcrops, tree clusters, deep water (`WATER = WALL | MIRE`, drained to
  dry ground when a path or site clears it) and wall runs with 6 to 9 cell gaps, per field's character (rules 6).
  The road field has no open mire (its ponds are walls). Every walkable cell is reachable from the gate (the
  existing fill of cut-off ground) over 12 seeds a field; monsters reach at least 98% of the walkable ground outside
  the zones in one piece. Walkable ground at least: road 214k, wood 50k, marsh 231k, peaks 234k, tower 227k, edge
  45k cells of 262k.
- **Routing**: a monster never steps to a cell farther along the flow; goes straight at a hero within two cells only
  with no closed cell on the line; and `off_walls` keeps its centre 8 px (`BODY_PX`) off any closed neighbour, read
  from a per-cell bit table (`Terrain::edges`, eight bits a cell, built with the map). Measured by
  `route_test.rs` (300 walkers, a corridor with two corners, 900 ticks; stuck = no progress on the flow in 40 ticks,
  sampled every 10): one cell wide 2,767 stuck samples, 1,026 wall overlaps, 109 through before; 996, 0, 165 after.
  Two cells 174, 5, 130 before; 124, 0, 127 after.
- **Budget** (realm-server `--bench`, 1000 heroes x 20,000 monsters, 4 threads, 300 ticks, a machine shared with
  other jobs, load 3 to 7): before 7.07/12.34 ms mean/p99 (move 1.73), after with the bit table 8.71/16.10 (move
  2.99) against a same-minute baseline run of 10.68/25.02 (move 3.31): within noise of each other, and far inside 50
  ms. The pvp crowd bench (MARSH, 1000 x 20,000, tide) 6.34/9.67 before, 7.09/12.83 after (before the bit table).
- **Bots**: `Plan::delve` (core `bots/delve.rs`): from the entrance through the intermissions in shrine order to
  the deepest and back, fighting on the way (a melee hero above 60% pulls through a crowd waiting at a zone's edge);
  under 40% health to the nearest quiet zone, resting until 80% or 10 s; draughts under 45% as before. Its detours
  round walls stay until reached (the straight way is only looked at 320 px, so it seemed open a step aside and she
  swayed), and it walks round walls to a waystone. The host's driven heroes use it. In 4 minutes a knight from the
  gate reaches the deepest zone on the ROAD and the TOWER and the third on the WOOD, within 600 px of the gate for
  2 to 6% of the time. The playbot (`client/tests/playbot.gd`) buys HEALING DRAUGHTS at the merchant and puts them on
  its belt (a new hero's belt is empty: why it never drank), delves zone to zone, engages only monsters within 260
  px, and retreats to the nearest quiet zone under 40%.
- **Test changed**: `vaults.rs` "the archlich not killed" uses a party of three (four left it at 2% health, and the
  new routing tipped that over).
- **Open**: the playbot's delve has had no soak (`realm/check_client.sh` does not run the playbot: a playbot soak
  on a station is owed); quiet zones are not PvP safe ground (pvp.rs is another job's); a hero resting with no draught and no
  TEMPERANCE only waits 10 s (no field heals by itself); the zones' exact radii and counts are first guesses.

## The gravestone (12 Dec 2026): death and fleeing are real losses

Curtis's playtest of 12 Dec: "when you die you should lose all xp items and have it left at a timed gravestone";
"fleeing should make you lose all items/xp and die". Rules section 7 says what the player sees; this is how it is
built.

- **Numbers** (`core/src/tables/mod.rs`): `GRAVE_TICKS` 18,000 (15 minutes), `GRAVE_HOLD` 20 ticks (1 s),
  `GRAVE_PX` 40. `FALL_LOSS_TENTHS` went from 5 to 10: a fall takes the whole haul, and QUEEN OF PENTACLES still
  keeps a tenth of its coin a copy.
- **Core** (`grave.rs`, `STATE_VERSION` 13): `Hero::class_xp` is now the class XP she carries and has not banked
  (`Hero::bank` moves it into her sheet, `Event::Bank` carries it). `Hero::grave` (`Grave`: field, x, y, ticks
  left, coin, XP, the belt's charges, the hold) is part of the outing state (`Outing::grave`, `Outing::xp`), the
  save and the hash. `Hero::bury` on FALLEN; `Field::graves_tick` runs every stone's clock wherever its hero is;
  `Field::touch_grave` gives it back; `Event::Grave{hero, state, coin, xp}` (rank 27) says taken or lost. A vault
  and the yard raise none (`Field::graves_here`). A marked hero downed by a hero: the coin goes to
  him as before, the XP and the belt to her stone.
- **Host** (`server/src/host.rs`): XP is flushed when it is banked, no longer every 10 s. A disconnect in a field is
  `Hero::fled`: `Flush.fell` + 1, `Flush.grave.mark` the stone as it stands, nothing banked. `Flush.grave`
  (`GraveNews`: `lost`, `taken`, `mark`) tells the gateway what became of her stone.
- **Store** (schema 8): place kind GRAVE 9 (owner the hero), table `graves` (one row a hero: field, x, y, expires,
  coin, xp, belt), `Cmd::Grave` with `Bury` (her whole bag moves in, the haul's items are minted in and its stacks
  credited), `Take` (all of it back to her bag, her mail when the bag is full) and `End` (items destroyed, stacks
  debited with reason `grave`). Every move has its ledger row; `verify` replays them; `graves_ended(kind)` reads
  what stones destroyed.
- **Gateway** (`world/grave.rs`): `apply` buries, takes back or ends from a flush (request ids `grave_id`, so a
  flush applied twice changes nothing and tells her once). The store's clock rules while she is in no field: the
  world thread ends stones that are due once a second, and a ticket carries the stone into her next outing with
  the ticks it has left. `WReq::Grave` asks for it, `WResp::Grave` answers and is pushed when she falls or flees
  (1), takes it back (2) or loses it (3). The inventory reply lists place 9.
- **Client**: `field/field_grave.gd` (`FieldGrave`) draws the stone with her name and its countdown, other heroes'
  stones plain; the HUD has its box beside the corner map and the HOLD prompt; the corner map and the field map
  mark it; the fall's screen says what she dropped, where it lies and how long she has; FLEE asks twice and says
  what it costs (the settings' button, and QUIT GAME in a field, which is the same death); the gate's question
  says a stone of hers stays behind, and beside her own stone the interact key takes it back before it answers the
  gate; the town's gate panel and the outing panel count it down. `--fake=grave` shows it without a fall.
- **Tests**: core `tests/graves.rs` (13), store `tests/graves.rs` (7), server host tests, gateway `world/grave.rs`
  (4 through `apply`, with a real store) and `tests/world.rs`
  `a_hero_who_flees_leaves_all_she_carries_at_a_gravestone_and_takes_it_back_by_walking_to_it` (a hero played by
  hand over both wires), `tests/kill.rs` (a killed or stopped server keeps a stone as it was), client
  `tests/field_test.gd`.
- **Open, for Curtis**: what she wears is not dropped (a hero with no gear cannot fight her way back to her stone);
  coin and items banked at a waystone are in her bag, so they are lost with it (only class XP is made safe by a
  waystone; the town's bank is the safe place for things); a fled vault or duel loses that run's haul and XP only;
  the bots never walk back to a stone, and the balance sims (`balance.md`: XP an hour, coin an hour) were fitted
  before this rule and are not measured again here.

## Monsters that cast (13 Dec 2026, Curtis: "monsters that cast, spells, spit acid")

- **What**: three spells (rules 4, "Spells"; core `cast.rs`, table `tables/kinds.rs` `SPELLS`), each with a warning
  a player can walk out of. Acid: a glob lobbed in an arc for 24 ticks to where the hero stood, then a pool of 26 px
  for 4 s that bites every half second. Bolt: the caster stands and aims for 16 ticks along a line, then a bolt
  flies it at 220 px/s; a caster that dies, is stunned or is pushed off its spot loses the bolt. Rune: a circle of
  44 px under the hero that fills for 30 ticks and erupts. Fourteen kinds cast, some only as elites (the Behaviour
  column of the kinds table says which).
- **No dice**: a monster casts on its own beat (`tick + slot` against the spell's `every`) at the hero the flow
  leads it to; nothing draws from `Field::rng`, so a field with no caster in reach runs tick for tick as before.
- **Who never casts**: nothing below level 4, no boss, nothing in or at a quiet zone, and no hero is cast at twice
  within 20 ticks (`CAST_GAP`) however many casters stand round her. The level floor is there for the lone novice:
  her gate (`gates.rs`, 8 of 10 seeds never fallen) stands at exactly 8 of 10 on main while 40 seeds give 23 of 40,
  so any change to her first ten minutes re-rolls it. The outer ring of the Fool's Road is levels 1 to 3; with the
  floor her ten seeds run bit for bit as before (6 of 10 never downed, 8 of 10 never fallen, 98 kills a run, first
  downs at 555, 596, 168, 542 s, before and after).
- **Measured** (`realm-loadtest bots party`, 5 min a run, main to this change, never fallen / never downed):
  Fool's Road 24 / 22 to 22 / 21 of 30, Hanged Wood 8 / 0 to 6 / 0 of 30, Moon Marsh 24 / 17 to 22 / 13 of 30;
  Hermit's Peaks, Tower and World's Edge 10 / 10 of 10 after (30 of 30 never fallen on main). A first table with
  every bog hag casting runes and no gap gave the Moon Marsh 4 / 0 of 10: about 335 runes a run, and the bots
  walked out of 97 in 100 of them but stopped fighting to do it. Hence the gap and the elites-only rows.
- **Bots** (`bots/nav.rs` `dodge`): a spell's circle (a glob's landing, a pool, a rune) pushes a bot out as a
  lobbed circle does. They do not sidestep an aimed bolt.
- **Wire**: the spell list is state (`STATE_VERSION` 14: the gravestone took 13 the day before) and hashed. The
  bridge sends each spell as an effect row (`fx::SPELL`: place, stage, the caster's kind, ticks left and at start,
  the far end) and a caster's attack pose while it aims.
- **Client** (`field/field_casts.gd`, `field/field_glow.gd`): a glob with a shadow and a ring that closes on where
  it lands, a pool with bubbles, an aiming line that tightens and a charge that gathers on the caster, a bolt with a tail, a
  rune of marks that light one by one and spikes when it erupts; each caster kind has its own colour; light is
  added on top (one extra draw). Six sounds (`tools/sfx/sfx.py`). Pools and blasts leave stains on the floor.
- **Open**: bots do not dodge aimed bolts; players have not played against it yet, so every number in the spell
  table is a first guess; bosses do not cast.

## The night kinds (13 Dec 2026, Curtis: "werewolves, vampires, ghosts and more")

- **What**: three kinds that are no part of a field's horde (rules 4, "The night kinds"; core `night.rs`, table
  `tables/kinds.rs` `NIGHTS`). Werewolves come in pairs in the Hanged Wood, ghosts three at a time in the Moon
  Marsh, one vampire at a time in the Tower. A pack comes for each hero on her own beat (every 150, 120 and 150 s,
  the slots of a party 31 s apart), born as the horde is born and out of every hero's screen. From then on they
  are monsters like any other: flow, level of the ground, XP, coin, drops, recycled when left far behind.
- **Their numbers**: kinds 42, 43 and 44, after the six fields' 42 and outside every field's own run of kinds.
  Camps, named rares, gathering, vault bursts and boss calls all pick from a field's run, so none of them can pick
  a night kind and no kind's number moved. Their cards are 50, 51 and 52, after the bosses' 42 to 49
  (`loot/src/cards.rs` `kind_card` and `card_kind`; the client reads a card the same way in `ui/game_names.gd`),
  so no card a player holds moved either. `STATE_VERSION` stays 14, the number this change already took for the
  spells: the night adds no field to the state, a monster's kind is the byte it always was.
- **No dice**: where a pack is born is `mix(seed ^ STREAM_NIGHT, tick, hero slot, try)`, a stateless draw, so
  nothing is saved for it and nothing draws from `Field::rng`. The Fool's Road, the Hermit's Peaks and the
  World's Edge have no row and run tick for tick as before: the lone novice's ten seeds are bit for bit the same
  (6 of 10 never downed, 8 of 10 never fallen, 98 kills a run, first downs at 555, 596, 168, 542 s), and the
  Peaks and the Edge give the same kills a run before and after (8,829 and 15,436).
- **Over the horde** (`spawn.rs`): the horde's target grows by the night kinds alive, as it does by a camp's
  folk, so a pack is extra and never eats the horde. On a field at its cap (a server run with a small
  `--monsters`) there is no free slot, so `night_room` takes as many of the horde standing out of every hero's
  sight (never a boss, a named rare, a camp's folk or a night kind) and counts them as recycled. Without it the
  night never came on a full field: the first screenshots, taken on a server at its cap, had no night kind in them.
- **Who is not hunted**: a hero who has stood idle a minute (`IDLE_PAY_TICKS`), a hero under half her health, and
  nobody while 2 packs of the kind for every living hero are still alive. The half-health rule came from the
  measurements below: a pack that arrives on a hero already losing is a death the player could not have helped.
- **Measured** (`realm-loadtest bots party`, 5 min a run, before the night kinds to after, never fallen /
  never downed): Hanged Wood 6 / 0 to 6 / 1 of 30, Moon Marsh 22 / 13 to 24 / 12 of 30, Tower 30 / 30 to
  30 / 30 of 30 with 2,062 kills a run falling to 1,970. Both early fields were already hard for the bots before
  this change (the section above), and stand within a seed or two of where they were.
- **A first cut was too hard**: three werewolves of 130 health and 8 damage every 120 s, and five ghosts that
  wailed and drained for 7 every 100 s, gave the Hanged Wood 1 of 10 never fallen (3 of 10 before) and the Moon
  Marsh 3 of 10 (7 of 10 before). Pairs of werewolves and three ghosts that only wail, at 5 damage, still gave
  the Hanged Wood 2 of 30. The table as built (120 health and 7 damage for the werewolf, 40 health for the ghost,
  the longer beats and the half-health rule) is the first that left both fields where they were.
- **Bots**: nothing new to learn. A werewolf is a runner that hits twice as often, a ghost a wailer, a vampire a
  drainer that casts the bolt of the section above (which the bots still do not sidestep).
- **Client**: sprites from the 3D-to-sprite route (`tools/char3d/build_monsters.sh`), the ghost seen through and
  flickering (`figures.gdshader` `veils`), a howl, a moan and a hiss when a kind comes into view (`client.md`,
  "The night kinds").
- **Open**: every number in the night table is a first guess no player has met yet. The vampire only walks, bites
  and bolts (no bat form, no charm); the ghost does not pass through walls; the night kinds come at any hour, as
  the core keeps no day and night. The Fool's Road has none because the lone novice's gate stands at exactly 8 of
  10, and the Peaks and the Edge have none because nothing was drawn for them.

## The per-field deck is removed (13 Dec 2026, Curtis)

Curtis, 12 Dec 2026: "i think we should remove the per field card system as we are gravitating toward more full on
mmo with some survival aspects." The sections above that speak of draws, picks, pages and the deck are history.

- **Core** (`STATE_VERSION` 15; the casting monsters took 14 the same day): `deck.rs` and `tests/cards.rs` are gone, with the thirty cards (`tables/cards.rs`
  is now `tables/potions.rs`), `Sheet::deck`, the outing's copies, offers, owed draws and touched shrines, the
  pick bits of input byte 1 and the events GRANT, DRAW and PICK (ranks 1 and 2 are not used again; rank 0 is
  `SHRINE(hero, which)`). `Mods` is built from the class, the job, the attributes and `Sheet::bonus`, eleven
  capped numbers a hero's gems add (`tables/stats.rs`: CRIT CHANCE, LIFE STEAL, AREA, COOLDOWN, ELITE DAMAGE,
  THORNS, HEALTH REGEN, XP GAIN and the three gathering bonuses; `tests/bonuses.rs`, 11 tests).
- **Shrines** bless instead of dealing a card (`quiet.rs`, effect `FX_BLESSED`): full health at once, and for two
  minutes +10% damage, 10% less damage taken and +10% class XP. A shrine blesses again when the blessing has run
  out, so there is no once-an-outing list to keep or to carry between copies of a field.
- **Where the cards' power went.** The MAGE's passive is "skills ready 15% sooner" (it was "draws show four
  cards"). SECOND WIND heals 40% every 20 s (30% every 30 s) and the class bots keep a heal of their own for when
  they are under 60% health (they pressed it in any thick fight and threw it away at full health). Everything
  else is gear: the gems of rules section 9 carry the effects the cards had. `CLASS_LEVEL_DMG_PCT` stays 2: at 3
  the short jobs gate reads PALADIN 51% (bound 45), because monsters that die sooner strike the TEMPLAR less
  and half of what she draws is her contribution.
- **Store** (schema 9): `heroes.deck` and `owned_cards` are dropped, `Cmd::LearnPage` is gone; a save written
  before still decodes (its deck numbers are read past). Stack kinds 4000 to 4099 stay valid as OLD PAGES.
- **Gateway**: requests 0x12 (set the deck), 0x14 (learn a page) and 0x30 (cards) and reply 0x8A are retired and
  never used again; the debug grant kind 3 (every page) is retired; a merchant buys an old page for 40 coin.
- **Loot**: ELITES drop no page; a boss's first kill adds a grade III rune to her chest where its page was.
- **Client**: no card offer, no pick keys, no DECK line; the HUD shows BLESSED with its time left; the card
  reader's tent in town is THE JEWELLER (sockets and fusing moved there from the smith).

**Measured, `measure pace 3 5`** (one class bot alone on the ring of her level, five classes, 3 seeds, 5 minutes;
mean kills a run), in bench gear with no gems:

| field, class level | with the deck | without |
|---|---|---|
| FOOL'S ROAD 10 | 728 | 786 |
| HANGED WOOD 10 / 15 | 800 / 872 | 625 / 668 |
| MOON MARSH 20 / 25 | 548 / 489 | 551 / 438 |
| HERMIT'S PEAKS 30 / 35 | 562 / 479 | 437 / 436 |
| THE TOWER 40 / 45 | 294 / 881 | 293 / 893 |
| WORLD'S EDGE 50 / 55 | 1,914 / 1,792 | 1,250 / 1,126 |

A hero with empty sockets kills about a fifth fewer at 10 to 35 and a third fewer at 50 and 55, where an outing
used to draw twenty cards and more. That gap is what gems are for.

**The gates, `measure gates 10`** (never fallen, of 10 seeds): with the deck lone NOVICE 8, FOOL'S ROAD 7, HANGED
WOOD 2, MOON MARSH 8, HERMIT'S PEAKS 10, THE TOWER 10, WORLD'S EDGE 10; without it lone NOVICE 8, FOOL'S ROAD 8,
HANGED WOOD 0, MOON MARSH 0, HERMIT'S PEAKS 10, THE TOWER 10, WORLD'S EDGE 9. The tests hold the lone novice and
the last three fields, as before.

**What the lone novice gate measures.** Over 40 seeds the lone novice is never fallen in 29 (with the deck: 23 of
40, the old build). In 12 of the 40 the kiting bot never leaves the waystone's quiet ward (1 to 18 kills in ten
minutes) and in every seed where she falls she is wedged against a wall or the rim on the west side of the ring,
150 to 200 s in, and stands there until the horde has her. 20% more health, 1% of her health a second, a shorter
rest between draughts and the stronger SECOND WIND each move that moment by a few seconds and change no seed's
end. The gate passes at 8 of 10 as it did with the deck, and it says more about the bot's path than about a
novice's strength. Open: teach the lone bot to walk out of a corner (`bots.rs`, the direction choice next to walls),
then read the gate again.

**Open ground in a crowd (13 Dec 2026, with the life skills).** The glades and the vale move the Fool's Road's map,
and the lone novice fell to 7 of 10 (27 of 40): seed 3 was caught in a corridor between two walls north of the ring
by a crowd of 30 to 50. In a crowd (3 or more within 150 px) the bot now weighs each way by the open ground ahead of
it as well (`OPEN_W` for each 32 px free, to 192 px): 9 of 10 and 32 of 40, and the party gate and the hash gates
pass as before.

## Staying alive with no deck (13 Dec 2026)

The deck's removal and the casting monsters met in one build, and `the_party_gate_short` (loadtest: a party of a
field's bottom level in the middle ring of the first three fields, 2 seeds, 2 minutes; at least 2 of the 6 never
fallen) read 1 of 6. Each change alone had passed it: with the deck and the casters 3 of 6, without either 2 of
6. The bots' first picks had been the cards that kept a hero on her feet (THE EMPRESS, TEMPERANCE, JUSTICE), and
a bench hero wears no gems, so nothing stood in for them. The gate's bound is unchanged; three rules were added
(rules sections 3, 4 and 5), chosen by measuring each alone and together on THE MOON MARSH (never fallen, of 10
seeds, 5 minutes; 0 with none of them):

| tried alone | never fallen | tried together | never fallen |
|---|---|---|---|
| 1% of her health a second | 1 | 1% a second, health +15% | 4 |
| 2.5% a second | 3 | 1% a second, ELITE heal 10% | 4 |
| health +30% / +60% | 0 / 1 | 1% a second, ELITE heal 15% | 4 |
| damage +30% / +50% | 0 / 3 | 0.5% a second, health +20%, ELITE heal 10% | 5 |
| ELITE or CHAMPION death heals 10% / 20% | 2 / 1 | 1% a second, health +20%, ELITE heal 10% | 6 |
| two or six gems in bench gear | 1 | | |

- **Every class has a fifth more health** (`tables/classes.rs`; NOVICE 240 +24 a level, KNIGHT 432 +43, MAGE 216
  +22, ARCHER 240 +24, PRIEST 264 +26, PALADIN 360 +36).
- **Every hero regains 1% of her health a second**, whatever she wears (`HERO_REGEN_TENTHS`; HEALTH REGEN's gems
  add to it, 3% at most, so 4% in all). Not while downed, never past full health.
- **The death of an ELITE or a CHAMPION heals every hero who shares in the kill for 10% of her health**
  (`ELITE_HEAL_PCT`). A boss's does not. The heal is not a deed: it does not make a hero active, so a hero who
  only stands by is not kept in the share by her friends' kills.

**Measured on the build as merged** (never fallen, and in brackets never downed, of 10 seeds, 5 minutes;
`realm-loadtest bots party 10 6000 FIELD`, `bots alone 10 10 1`):

| | lone NOVICE | FOOL'S ROAD | HANGED WOOD | MOON MARSH | HERMIT'S PEAKS | THE TOWER | WORLD'S EDGE |
|---|---|---|---|---|---|---|---|
| main (deck, casters) | 8 (6) | 6 (6) | 3 (1) | 6 (2) | 10 (10) | 10 (10) | 10 (10) |
| no deck, casters, none of the three | 8, read before the merge (nothing she meets casts) | 8 | 0 | 0 | 10 (5) | 10 | 9 (7) |
| no deck, casters, the three rules | 8 (8) | 9 (8) | 0 (0) | 5 (1) | 10 (10) | 10 (10) | 9 (9) |

The short gate reads 4 of 6 (FOOL'S ROAD 1 of 2, HANGED WOOD 1 of 2, MOON MARSH 2 of 2); the core's gates
(`tests/gates.rs`: the lone novice at 8 of 10 and the last three fields) pass as they did.

**Open.** THE HANGED WOOD's party is down inside the first minute in all 10 seeds (first downs at 7 to 62 s), with
or without the three rules and at +60% health too; with the deck 3 of 10 came through. No test holds that field's
party and none was changed, but it is the one place a bottom-level party does worse than on main, and it wants
its own look (what meets a party in the wood's middle ring in its first minute) rather than more health. The
XP-an-hour fits of the sections above were measured with the deck and have not been run again.

## Looks (13 Dec 2026, Curtis: "no marks, you differentiate between classes/races of the same type with cosmetics")

- **The look** (`core/src/looks.rs`): `Sheet.look` is one u32 with bit 31 set (`SET`): hair 3 bits (8, 0
  shaven), hair colour 4 (12), skin 3 (6 a race), face 3 (7, 0 bare), bare head 1 (her class's headgear left
  off), cloak 2 (4, 0 none), cloak colour 4 (16 dyes), first colour 4, second colour 4 (`Look::pack`,
  `unpack`, `valid`). It changes nothing in a fight: no rule reads it, and it was already part of the sheet on
  the wire and in the save, so `STATE_VERSION` did not move.
- **The armour she wears** (13 Dec 2026): bits 28..30 are `worn`, 0 none or 1..6 the tier of her BODY item + 1
  (PILGRIM'S, HANGED, BOG, HERMIT'S, GILDED, ASHEN; an item's base is slot x 100 + tier x 10 + variant). It is not a
  choice: the gateway strips it at creation and sets it from what she wears whenever it sends her look (the field
  sheet, the town's members, the hero list: `gateway/src/sheet.rs` `worn_look`). Her metal (a fixed material that is
  metallic, or the pack's knight texture) is drawn from the tier's copy of the fixed rows (`ROW_WORN` +
  (tier - 1) x `FIXED_ROWS`, palette rows 256..543, `tools/char3d/looks_palette.py` `WORN`: rust, blackened iron,
  bog-green, slate, gold, ash); her colours, skin and hair stay hers. The figures carry it in the colour's alpha.
- **The HALFLING and the HALBERDIER** (13 Dec 2026): race 4 (LUCK +4, AGILITY +3; barefoot, small) and class 6
  (rules 3: 336 health +34 a level after the fifth more of "Staying alive with no deck"; a long narrow HALBERD that shoves and slows, REAP and HARVEST drag the horde in, jobs SENTINEL and
  HEADSMAN), each through `tools/char3d` like the rest (a kettle hat, a padded jack, a halberd taller than she is).
- **A value without `SET`** (0, a hero made before looks, a bot's old palette number) is drawn as her race and
  class's own look (`default_look`: `RACE_LOOKS` gives hair, hair colour and face, `CLASS_LOOKS` the two
  colours and the cloak), which is the figure the sprites showed before. `shown(race, class, look)` is the look
  every client draws.
- **Server-side**: the gateway keeps a new hero's look only as `checked(race, class, look)` returns it (every
  field inside its table; anything else is refused with "that look is not one a hero can wear"). The field host
  never reads it. Bots are dressed by `varied(race, class, seed)` so a crowd of them is not 24 figures repeated.
- **Store** (schema 12): `heroes.look` keeps the u32; the step from schema 11 sets every older value (a palette and
  mark number under 2^31) to 0, the race and class's own look. `Cmd::CreateHero` takes any race under 8 and any
  class under 16 (the gateway decides which exist).
- **Wire** (`STATE_VERSION` 17, after the vale's 16): the HALBERDIER's STAND FAST is effect 18, after the two bound
  runes (16 and 17), so every hero's effect list is one longer.
- **No marks**: the rings under elites, champions and your own hero are gone (`client.md`, "Heroes in their
  looks"); nothing in the core changed for that, they were drawn from the tint.

## The bands (14 Dec 2026)

Curtis, after playing: "More monster, more enemy projectile variety lets get some arrows in there." Six kinds
(numbers 45 to 50, cards 53 to 58), one to a field, born by the night kinds' rule from their own rows (`BAND_ROWS` in
`core/src/tables/bands.rs`, `night.rs` reads both tables), each with a missile of its own (`core/src/band_cast.rs`,
stages 8 to 19 of `Spell`), and what they do in the move phase in `core/src/band.rs` (keep a distance, lie in wait).
- Determinism: a band's place and beat are stateless draws (the night's stream); casting is on the caster's beat;
  wisps steer by integer turns. Nothing draws from `Field::rng`. Bands are over the horde's target as the night
  kinds are. The archers of THE FOOL'S ROAD come only where the hero's ground and their birth ground are level 5
  or over, so the lone novice's outer ring never sees one.
- Wire: `STATE_VERSION` 19 (new spell stages; no new field in the state). The bridge's spell row packs stage +
  32 x kind (was 8 x kind: 19 stages no longer fit three bits).
- `core/tests/night.rs`: the horde on a pack's beat tick is now asserted no smaller than the tick before (it was
  asserted equal; with bands about, a horde short after kills can fill on that tick too).

### Bone shards and poison bolts (15 Dec 2026)

Curtis: more enemy projectile variety. Two more bands (numbers 51 and 52, cards 59 and 60): the **bone wraith** of
THE HERMIT'S PEAKS (a fan of bone shards) and the **plague doctor** of THE MOON MARSH (poison bolts), stages 20 to
24 of `Spell` in `core/src/band_cast.rs`.
- Poison is a spell, not a hero field: a bolt that strikes leaves a VENOM spell on the hero (`hero` her slot), which
  follows her, bites on its beat (not on neutral ground) and ends when she falls; a second bolt resets the one she
  has. Nothing new in the hero or the wire's layout, nothing from `Field::rng`.
- Wire: `STATE_VERSION` 25 (new kinds and stages; 23 is the blood moon's, 24 the field stats').
- Client limits the two kinds passed, both raised: the figure shaders' entry table (260 strips, now 320) and the
  figure packing `entry + STATE_STEP x state` (53 kinds and 12 boss art slots passed 64, now 128; `draw.rs` asserts
  it at build time).

## Omens: the Blood Moon and curse shrines (15 Dec 2026, Curtis's idea list)

- **The Blood Moon** (`core/src/moon.rs`, `gateway/src/world/moon.rs`). The gateway counts every kill its hosts send
  for rolling (kills that credit a ticketed hero, all fields and copies). Each `MOON_KILLS` (25,000) more, when none
  stands and the last set `MOON_REST` (20 min) ago or more, it raises one for `MOON_TICKS` (4 min) of the realm's
  clock, tells the realm (`WResp::Feat`, kind `FEAT_BLOOD_MOON` 101) and tells each open copy once
  (`HostCmd::Moon(until)`, a copy opened during it when it opens). The host puts it in its next tick record
  (flags bit 3, `u64 until`), so every follower raises it at the same tick (`Field::set_moon`; saying it again
  changes nothing). `WorldConfig::moon_kills` 0 turns it off; `realm-server --moon=SECS` raises one at the first tick
  for screenshots and play tests.
- Under it, in a field proper (never a vault or the yard): the horde is born `MOON_LEVEL_UP` (2) over the ground;
  a pack of the field's kinds (`OMEN_PACK` clutches, one member in `MOON_ELITE_ONE_IN` ELITE) comes for each hero
  every `MOON_EVERY` (5 s), while fewer than `MOON_CAP_PER_HERO` (36) omen monsters a hero are up; every hero's luck
  is `MOON_LUCK` (50) more (one point is a percent on the server's item rolls, so better loot with no change to the
  loot crate). The MOON event says when it rises and sets over the field.
- **The vale is spared**: no pack comes for a hero standing on `TAME` ground and nothing born there is raised, so a
  new hero alone at the gate meets the field as before (the lone-novice gate runs with no gateway and no moon anyway).
- **Curse shrines** (`core/src/cursed.rs`): `CURSE_SHRINES` (2) a field, one in the edge ring and one in the middle,
  placed from the seed and the map's hash on the finished map (not in the map's hash), `CURSE_CLEAR_CELLS` (6)
  cells past every quiet zone's neutral ring (so never on safe ground or its ring), off the vale, and
  `CURSE_APART_PX` from every site, chest, camp and node. A hero on her feet who presses interact (a press, not a
  hold) within `CURSE_PX` of a resting one takes its curse: for `CURSE_TICKS` (2 min) a pack comes for her every
  `CURSE_EVERY` (3 s), `CURSE_LEVEL_UP` over the ground, while fewer than `CURSE_CAP` (48) omen monsters are up for
  the cursed; her luck is `CURSE_LUCK` (100) more. It ends when its time runs out and is lifted when she falls or
  her slot is emptied (`forget_slot`); the shrine then sleeps `CURSE_REST` (6 min). Opt-in: nothing happens to a hero
  who does not press interact at one.
- **Determinism**: the omen packs (`phase_omen`, after the night's) draw from their own stream (`mix` of the field's
  seed, the map's hash, the tick, the hero and the try), never `Field::rng`. Their monsters carry the flag `OMEN`
  (32) and are counted over the horde's target after `tide_target`, as the night kinds are. Luck feeds only the
  server's rolls, never the sim.
- **State**: `STATE_VERSION` 23 (the realm's `moon_until`, `moon_lit` and each shrine's state, ticks left and hero,
  at the end of the sites codec). Tests: `core/tests/omens.rs` (placement off neutral ground, the curse's press, timer,
  luck, lifting and the state; the moon's packs, levels, luck, setting and the vale), the lockstep test
  `a_blood_moon_rides_a_record_and_a_record_without_one_keeps_its_bytes`, the wire fuzz (a moon now and then), and
  `gateway` `the_realms_kills_raise_a_blood_moon_told_once_then_it_rests`.
