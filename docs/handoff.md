# Handoff: the plan and the decisions

For whoever plans the next step. The plan and its gates: `docs/release_plan.md`. How each system works:
`docs/systems.md` (one section per system).

**The game:** FOUR OF WANDS (working title Magic Smash), a tarot-dealt co-op survivors-like. One to four wizards
hold their tower, level up together, and bet the whole party's fate on a card. Pillars: co-op first (shared party
XP, one pick screen, revives, a readable shared screen, AI apprentices for empty seats); fate (tarot draws, gamble
shrines, the party's fate card); a tower worth exploring (the Sanctum, secrets, monster cards).

## Where things stand (28 Nov 2026)

- Four of Wands is the only game in work (owner, 27 Nov). Horde & Hearth in `realm/` is saved for later in the year:
  leave it buildable, do not work on it.
- There is no date (owner, 27 Nov): "just focus on the project keep nextfest in mind as marketing later". The
  February 2027 Next Fest is not ours, and the older launch date of 18 Dec 2026 is gone. The work is the finished,
  professional, full game, built in seven stages that close on gates (`docs/release_plan.md`).
- The wave plans (`docs/push_brief.md`, `docs/wave2_brief.md`, `docs/wave3_plan.md`) and the eight rework steps
  that stood here are history: every step is built except Steam, which is stage 7. Read the wave briefs for how a
  system was specified, never for dates or scope.
- The audit of 27 Nov walked every system, measured it and had every finding read a second time. Its document:
  https://claude.ai/artifact/BkrNpGpjuPZYjWeb5V7x7o. Its confirmed bugs are stage 1; the list with PR numbers is in
  the release plan.
- Stages 1 and 2 are closed (14 fixes, `docs/release_plan.md`; the frozen content list, part 2 of
  `docs/content_list.md`, § 36 to 54). Stage 3 is running: its contract, the order of its jobs, who owns which
  file and what is done are in `docs/stage3_brief.md` (§ 3 holds the Done line). Part 1 of the content list is the
  snapshot of 28 Nov and is written again from the code at stage 3's gate; until then the tables in the code
  (`Spells`, `Upgrades`, `Readings`, `Profile`, `Cards`, `Achievements`, `Tuning`) say what is built, and their
  `UNBUILT` shelves say what is not. A row of part 2 is added, dropped or re-paired only with a line under "The
  frozen list" below.

## Decisions already made by the owner

- **Genre (19 Nov):** a co-op survivors-like (auto-ish fighting, level-up picks, growing hordes, short runs) built
  on Magic Smash's wizards, spells, enemies, Lich boss, art and music.
- **Who decides (19 and 27 Nov):** the lead makes the design calls and has full creative control over scope and
  vision; no decision cards for design forks. Green PRs merge without asking.
- **Never a cut-down slice (21 to 22 Nov):** every build the owner or the public gets is the whole game as it
  stands. How that meets a fest's rules is a stage 7 question.
- **Price:** cheap and paid, $4.99 to $6.99.
- **Friends:** Steam Remote Play Together, so friends without the game join free. Online play with Steam invites
  is in stage 6.
- **Platform:** desktop, Steam first. No web build.
- **Four seats on one screen (27 Nov):** they exist and stay; they are not the focus.
- **Art (19 and 20 Nov):** no half-finished art. Plain placeholders first, then finished art that holds up on a
  store page beside shipped games. The lead judges it from screenshots at 2x.
- **Tools (22 Nov):** free first, never a paid service; research the best option and confirm a commercial-use
  licence before adopting any tool or model. The 27 Nov orders add: use, and look for, every skill, connector,
  MCP server and tool that helps.
- **Collectibles and gambling are wanted:** gacha-style collection, ultra-rare armors, consumables, loot boxes and
  gambling moments, under the rules below. Paid cosmetic boxes are not in the seven stages (the lead's call).
- **Title:** FOUR OF WANDS is the tarot card of four staffs raised before a castle: four wizards, their home, a
  celebration. A web search found no game of that name; the check on Steam itself is the owner's.
- **Steam:** only the owner acts there. Ask before any store action, payment or upload.

## The frozen list: the lead's decisions (28 Nov)

The list is `docs/content_list.md` part 2. Why it is shaped the way it is:

- **One tarot deck, every card with a job** (§ 37). The 22 Major Arcana are the 14 arcana a wizard holds and the 8
  fates of the team shrine; 16 Minor Arcana are the Reading; a reversed arcana is a Seal. Tarot is the game's one
  idea, so every system is dealt from it and nothing needs a second vocabulary.
- **Spell + arcana, never spell + spell** (§ 37, 40). Six evolutions asked for a second spell, which cost a spell
  slot and made two pairs fight for the same slots. Every arcana now has a pair, so no card is a dead pick, and the
  six spells and six arcana of a new profile pair one to one.
- **Two roads for the four mage schools** (§ 40): a crowd road and a second road each. A build is a choice, and a
  mage is not solved after one win.
- **Fewer free spell levels** (§ 41): an elite's tome 0.35 of the time, where every elite dropped one and up to
  twenty free levels a run chose the build for the player.
- **Locks teach the game** (§ 44). A new profile holds six spells, six arcana, one class and two races; the rest
  opens by deeds a player earns by playing further, about one every second run until the first win. Guest seats
  play preset heroes of four classes, so a first night of co-op is not poorer for it.
- **Crystals buy options** (§ 45): redraws, banishes, a head start, the Reading dealt again, three decks, satchel
  pockets, provisions. The stat shelf stays and costs more.
- **The satchel is built** (§ 46). The 27 Nov scope draft left the owner's inventory bag out ("nothing in the loop
  needs it yet"). It is in: one pocket carries a piece of armour or a provision into the next run, and an ULTRA
  RARE piece is a keepsake for good, so the rarest find is always worth having.
- **Seals with teeth** (§ 43): each Seal adds about twice what it added (nearly three times the enemy health), and
  two rules gain a second half. Stage 5 tunes them until each step's win rate sits between its neighbours'.
- **Morvane's two visits are not built** (§ 51): `Bosses.VISITS` goes. Three bosses, three acts.
- **Numbers are not frozen.** Stage 5 tunes them against the gates of § 53, which are written before the rows are
  built so that every row is built to be measured.
- **Card words shortened (28 Nov, before anything was built).** A row of the level-up tray holds a name of 15
  letters and 14 letters of words. Five new evolutions' words were longer (LODESTAR now says HUNTS BIG PREY, GREEK
  FIRE BURNING GROUND, WINTER VEIL CLOAK OF FROST, DIES IRAE SLAYS THE WEAK, EVIL EYE HEXED BURST), and the tray
  writes THE HIGH PRIESTESS without her THE. No row, pair or effect changed. Three shop names are wider than
  today's shop row (THE SECOND GLANCE, THE READER'S FAVOUR, THE DUELLIST'S DECK): the new shop screen is built to
  hold 19 letters, the names stay.

## Stage 3: what the lead decided while building (28 Nov)

- **The tome cut waits for stage 5.** The list cuts an elite's party tome to 0.35 of the time (§ 41). With the cut
  in, bots that know the new pairs won 2 of 6 runs where they win 4 of 6 without it, and every loss came before the
  first boss: the free levels are the early game's power today, and what replaces them is built later in stage 3.
  `party_tome_elite` stays 1.0 until stage 5's first tune job applies the cut with the numbers that go with it.
- **A build is harder to bring together, and that is the point.** Since every evolution asks for an arcana, a
  wizard's three arcana slots (four after the first boss) choose her evolutions. Two casual bots evolved in every
  run before; a group of four runs now tells how many do (`tools/playtest.gd`). The lead's coarse pass before the
  stage's gate build moves one knob until groups reach the Archlich again; stage 5 does the real tuning.
- **Bots are taught every rule a card adds.** They lost every run with the new pairs until `SmashBot` knew them,
  and lost again when the casual took a pair's arcana too early. Every job that changes how a build comes together
  owns the bots' side and measures a group before and after (brief § 2.10).
- **A card's words wait for its effect.** THE TOWER and JUDGEMENT take an arcana slot and keep the words `+1 NOVA
  NOW` and `+1 LIFE NOW` until job C5 builds the refill and the blast.
- **Locks are on.** Since the catalog job every real run is dealt from the host's profile (§ 44): a new profile
  holds six spells and six arcana, and a deed opens each further row. A wizard's own class weapon is always open
  with its first road. Until GREEK FIRE is built, a profile without THE TOWER has no road for FIREBALL.
- **One screen, no compact tray.** The plan asked for compact trays. Built in their place: a tray keeps its rows
  and turns see-through while it covers a wizard; the painted hand under it is not drawn over one; the camera
  holds every living human's body in the window, and the leash is 440 x 200 so that it can; every wizard out of
  view has an arrow at the edge in her seat's colour.
- **The team shrine is one pot.** Every wizard standing in it pays her share while she stands, so the table bets
  together and nobody pays for the rest. Bots wait a few seconds alone, leave, and come back for a partner.
- **A boss is a foe, and EIGHT OF WANDS is the clock.** A Reading that says FOES changes bosses too; EIGHT OF
  WANDS speeds the run's one clock, so XP, spawns and bosses all come a fifth sooner (built in job R2).

## Stage 5: the spread job's numbers (5 Dec)

Gates 1 to 3 of `docs/content_list.md` § 53, measured with `spell_dps --gate`: the table, how the middle is counted
and the three rows still failing, and why, are there. Numbers moved, rules did not; level 1 stayed wherever it held
gate 1. `x` is a row's level 5 or evolved dense number over the middle spell's (ARCANE BOLT 75.1) or the middle
evolution's (DANSE MACABRE 166.6).

- FIREBALL damage 2.2/2.4/2.6/2.8/3 to 2.2/2.3/2.4/2.45/2.5 and cooldown 1.2/1.1/1/0.9/0.8 to 1.2/1.1/1.05/1/0.95 s:
  2.0x to 1.45x (149.7 to 108.8); damage alone stops at 116.7, as the blast's bonus stays.
- FROST FAN damage 2.4/2.65/2.8/3.1/3.5 to 2.4/3.2/4/4.85/5.7: 0.42x to 0.69x (31.9 to 51.5).
- WINTER VEIL damage 3.5 to 5.7: its fan is FROST FAN's level 5 (the row's rule); 0.66x to 0.77x.
- BLIZZARD damage 3.2 to 5.2: 0.51x to 0.83x (85.6 to 137.6), and no longer under FROST FAN 5 on one target (21.9
  against 19.9).
- CHAIN LIGHTNING damage 3.1/3.45/3.8/4.3/5 to 3.1/3.9/4.7/5.6/6.7: 0.51x to 0.69x (38.5 to 51.6).
- TEMPEST damage 4.4 to 6.3: 0.54x to 0.77x (90.2 to 129.1).
- DIES IRAE damage 5 to 10: 0.36x to 0.72x (59.5 to 119.6).
- STARFALL damage 3.4/3.55/3.7/3.9/4.2 to 3.4/4.7/6/7.3/8.6: 0.34x to 0.68x (25.2 to 51.4); on one target 23.1 to
  43.8. The paladin's SMITE is this row.
- COMET RAIN damage 3 to 9 and `Spells.BURST_DMG` 0.3 to 0.06: on one target, its job (STARFALL's), it dealt 0.99x
  STARFALL 5 and now 1.39x (60.8); the burst's share falls so its crowd number stays (154.0 to 150.6; a burst deals
  0.54 a foe, was 0.9).
- BONE SPEAR damage 3/3.5/4/4.5/5 to 3/3.65/4.3/4.95/5.6: 0.61x, on the band's edge, to 0.69x (46.0 to 51.5). The
  archer's LONGBOW is this row.
- LODESTAR damage 3 to 4.5: 0.45x to 0.68x (75.3 to 113.1); on one target 59.7 to 84.4, still double on elites and
  bosses.
- GREEK FIRE cooldown 0.8 to 0.95 s, damage 3 to 2.5 and patch damage 1.2 to 0.9 a tick: 1.87x to 1.43x (312.0 to
  238.6). Its blasts stay FIREBALL 5's, as they were; its burning ground keeps three quarters.
- CLEAVE damage 9/11/13.5/16.5/20 to 9/9.25/9.5/9.75/10: 2.63x to 1.40x (197.2 to 105.0). Level 1 is the class check
  (`spell_dps --clear`) and already deals 73.5 in the crowd, so the band leaves the levels little to add.
- WHIRLWIND damage 24 to 10.2 and cooldown 0.55 to 0.7 s: 4.80x to 2.41x (799.7 to 401.3), as low as the rule that an
  evolution out-deals its level 5 on paper lets it go (14.6 a second against CLEAVE 5's 14.3); still over the band
  (§ 53).
- EVIL EYE damage 8 to 33: 0.11x to 0.89x (it added 17.7, now 148.8), and on one target, its job, from 1.21x what
  HEX 5 adds to 3.1x (55.6 against 17.7). Its crowd number is its bursts setting one another off, so a seed reads
  61 or 500 (§ 53); twelve seeds' mean is 1.09x.
- SPIRIT BLADES damage 1.2/1.45/1.7/1.95/2.2 to 2/2.15/2.3/2.45/2.6: level 1 failed gate 1 (0.3 / 3.2) and deals
  0.5 / 5.3; level 5 1.12x to 1.33x, each level still adding 0.15. An ORBIT's lent blades cut at the spell's level 1,
  so for 2.0 where they cut for 1.2.
- Not moved (§ 53 says why): RUNE CIRCLE's level 1, WHIRLWIND's band, HEX's level 5 in the crowd. The knight
  (CLEAVE, WHIRLWIND) and FIREBALL, the bots' first pick, lose the most; STARFALL and EVIL EYE gain the most.

## Loot and gambling rules (from the CursedPawn gacha / lawsuit research)

Research doc: https://claude.ai/artifact/HeWHGkv8j31YYkXppPvAsR

1. **Everything that changes a run is earned in play, never bought.** Stat armor, consumables and run gold drop or
   come from in-run chests and shrines.
2. **Paid boxes are cosmetic only** (robes, staff skins, spell colours, nova effects): account-locked, with no
   trading, no Steam Market and no cash-out; real-money prices with the odds shown and tested; off in Belgium;
   gated for under-16s; every purchase confirmed; accounts never locked over refunds.
3. **In-run gambling uses run currency only.** Chests open with a slot-style reveal. Shrines take run gold.
   **Team gamble shrine:** one player bets for the whole party (double the party's level-up or curse everyone) and
   everybody watches the reel. That is the clip moment.
4. **Rarity tiers** (common, rare, epic, legendary, ultra-rare) show by colour and sound, readable in 3 seconds
   with the sound off.

## How the work runs

- One lead at a time. Workers get a brief with owned files and never use git; the lead reviews each diff and its
  pictures, then lands it with `tools/land.sh` (guard, tests, lint, golden on request, commit by file name, pull
  request, auto-merge; `docs/agent/land.md`; `CLAUDE.md`, skill `agent-fanout-playbook`). A fix lands with a test
  that was red before it.
- The owner's four PCs run every merge and take queue jobs between merges (`tools/station/README.md`). Robot runs,
  robot careers and frame timing are queue jobs `wandsrun`, `wandscareer` and `wandsframes`. Never `fill-week`:
  that loads Horde & Hearth's work.
- Numbers come from robots before opinions: `docs/bots.md` for the personas, `docs/performance.md` for frame
  times (pass 4 holds the slow PCs' numbers). Balance is read from groups: `tools/playtest.gd -- --runs=4
  --wizards=2 --persona=casual --seed=7 --minutes=17` before and after a change, and the stations' forever jobs.
  One `FULL_RUN` line is not a measurement: a single seed flips between a loss at 4:00 and a win at 17:00.
- A picture review checks every figure's feet against her ring, facing both ways: painted figures facing left
  stood a body width beside their feet for five days and no review saw it (`docs/lessons_learned.md`).

## Checks and tools

- `tools/check_all.sh`: unit, sims, lint, three bot shards and the four saved-heroes shards (heroes, boss, win,
  again). CI (`.github/workflows/checks.yml`) runs them as separate rows on every push and PR, and the whole script
  once more on Windows (row `checks-windows`), the way the three Windows stations run it. `tools/map.sh` maps every
  script; `tools/outline.sh <file>` maps one.
- After every merge read `tools/station/read.sh`: a station's `checks` can fail where CI passed (28 Nov: the
  Windows PCs failed for a day and nobody read it).
- Watch it play: `xvfb-run -a godot --path . -- --autotest --out=/tmp/shots` (`--autotest=5` starts at the Lich,
  `--autotest=15` at the Archlich; `--players=N`, `--perf`).
- Music: `tools/music`; SFX: `tools/gen_audio.py`. A whole bot run:
  `godot --headless --path . -s tools/full_run.gd -- --wizards=4 --seed=7` (add `--tune=f:v`).

## Known gaps (beyond the stage 1 list)

- Ending the process with SIGTERM skips Godot 4.7's window-close request, so a run ended that way is not booked.
  What the Steam Deck's "Exit game" sends is not checked.
- A LAN guest's run is not booked when the host quits (goes with online play, stage 6).
- Slow hardware: the game is script-bound. A Celeron N4100 runs four players at 7 to 15 frames a second; the Ryzen
  laptop holds 60 alone and slips to about 54 with four at the Archlich (`docs/performance.md`, pass 4). The speed
  pass (pass 5, 5 Dec) took 27% of the script time off at the Archlich with four players and caps the World at 3 steps
  a drawn frame, so a slow PC slows the game down instead of falling behind; neither PC has been measured since.
- Seven CI rows are not in the repository's required checks (the owner's setting, asked of him on 28 Nov):
  `bot-heroes`, `bot-boss`, `bot-win`, `bot-again`, `bot-cover`, `tools` and `checks-windows`. Read their result
  before a merge.
- The tool and licence behind the owner's 103 uploaded pictures are on no record (`docs/asset_sources.md`, open
  questions 1 to 3; asked of the owner on 28 Nov). The credits roll leaves its A GAME BY and PICTURES sections out
  until he answers (`Credits.MAKER`, `Credits.PICTURES_BY`); the exe's company and copyright fields and the store
  forms wait for the same answer.
- The notices file carries Sentry for Godot, sentry-native and Crashpad. What those two carry inside them in turn
  (Crashpad builds on mini_chromium, for one) has not been walked: walk it before the public release (stage 7).
- The kit's frame stamp and render toggles are sized for a 1080p 3D game, so they are not in the 480x270 main
  scene. Scale them down before use.
- Bots hold their spot at a shrine while they pay and hurry to a partner's team shrine (U8, 5 Dec): a casual pair
  pays 32.5 of 36 solo shrines and 5.8 of 6 team pots a run, four casuals 34.0 and 6.0 (seed 7, 4 runs; before
  16.5 and 2.2, 14.8 and 4.5).
- A party stays seated between runs (U2, 5 Dec): the results' PLAY AGAIN, THE SANCTUM with the table waiting, LAN
  guests kept in their lobbies, a join check over the version and every fixed row width. Played by the bots and a
  two-process LAN test; not played: a LAN guest's lobby with the Reading open, PLAY AGAIN after a Daily Draw, and a
  guest's KEEP step within one round trip of her host's PLAY AGAIN (it can miss the next run).
- The Archlich's fight is long for bots since the pairs (about two minutes for one or two wizards); stage 5.
- `docs/bots.md` has no section on careers (`tools/career.gd`, the station job `wandscareer`).
- The name HIGH PRIESTESS is 4 px wider than the plate of a 68 px painted card; job V1 of the brief. The exe's icon
  is a stand-in (`docs/release_build.md`), and part 1 of `docs/content_list.md` marks every card that has no
  painted card yet (`(!) no painted card`); both are stage 4's.
- On 20 Nov most of `arena.gd`, `title.gd` and `net.gd` were untyped (only `game/logic` is strict in spirit);
  lint passes because its rules are narrow. Type things as you touch them.
