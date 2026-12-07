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

## Stage 5: the climb (5 Dec, job "climb", rounds 1 to 3)

Rounds 1 and 2 moved numbers only and could not make a climb: a run either died in minutes 4 to 11 or passed minute
8 and won, because past minute 8 relics (whose hits counted in the minute's foe health) and chest items outgrew the
horde, so the first win was a dice roll near run 5. Round 3 changed three rules (a to c below; d was not needed) and
then the numbers. Measured with `tools/career.gd` (casual, `--until=win`, WIZARD; `docs/bots.md` § Careers).

- **The proof.** Six solo careers (seeds 1, 1001 ... 5001) won first in run 21, 16, 10, 11, 15 and 12, at 205, 154,
  116, 102, 115 and 115 minutes: median run 13.5, 115 minutes (round 2: run 5, 40 minutes; main: run 1). Four pair
  careers (seeds 1, 1001, 2001, 3001) won in run 17, 10, 10 and 6, at 199, 110, 133 and 67 minutes (median run 10, 122
  minutes; round 2: run 1 to 4). Two four-wizard careers (seeds 1, 1001) won in run 1 at 21 minutes and in run 8 at
  133 minutes (round 2: run 3 and 7). Of the 85 solo runs 70 met the chandelier (42 slew it), 35 the ghost writer (11
  slew it), 12 the Archlich and 6 won; the wins' Archlich fights took 0.9, 1.6, 2.2, 3.2, 3.3 and 5.3 minutes, 6 of
  the 12 heroes who met it fell to it, and no run reached the 25-minute cap (the longest ended at 20:16). A lost solo
  run lasts 8.9 minutes (15 of 79 ended before 5:00). Pairs: 15 of 43 runs met the Archlich and 4 won (fights 1.1,
  1.8, 3.9 and 6.0 minutes); fours: 6 of 9 met it and 2 won (5.6 and 3.5 minutes; the four losses fell 0.6 to 6.9
  minutes in).
- **The shape.** A fresh hero's first run ends at 3:52 to 8:36 (median 6:25; 4 of the 6 met the chandelier, 1 slew
  it). Pooled by career time, the median run ends at 6.3 minutes in the first half hour, 9.4 in the second, 10.8 in
  the third and 14.2 in the fourth, and 0, 0, 5 and 30% of runs win. The ghost writer first falls at 48, 55, 64, 70,
  101 and 154 minutes; the Archlich is first met at 55 to 118 minutes (5 of 6 in the second hour); no career won
  before run 10 or minute 100. Something opens after 5 to 9 runs of 10 to 21 (about every second run), and the shop
  sells after 8 to 13 (most runs). The median career (seed 5001, won in run 12 at 115 minutes), run by run: 3:52 (no
  boss; EIGHT OF WANDS and THE STAR open; bought MIDAS' PURSE and FORBIDDEN LORE), 6:23 (the chandelier met), 4:46
  (FOUR OF PENTACLES; a purse level), 10:34 (the chandelier slain, the ghost writer met; THE KNIGHT, CLEAVE AND THE
  DWARF, THREE OF SWORDS, THE TOWER, THE READING and 5 of its cards; THE SECOND GLANCE and THE BLACK RIBBON), 7:28
  (JUDGEMENT; a lore level), 10:40 (NINE OF CUPS; FOUR-LEAF RUNE), 4:18 (BOTTLED STAR), 16:05 (the ghost writer slain,
  the Archlich met; THE PRIEST, THE ORC, VIGIL CANDLE, THE LOVERS, THE ARCHER, BONE SPEAR and JUSTICE; WARDED ROBES),
  13:37 (RUNED STAFF), 10:24 (SEVEN OF SWORDS), 10:23 (a purse level), won at 16:38 (class level 6, 1,415 crystals
  earned in the career).
- **Not reached.** The solo median is 115 minutes, five under the two hours, and its run 13.5 is past run 12: runs
  last 9.6 minutes on average, not the 15 the gate's run numbers assume, so 2 to 3 hours is run 12 to 19 here. Pairs
  won in run 10 at the median (the gate asks 5 to 8): they meet the Archlich as early as a solo hero (run 5 to 9) and
  lose 11 of 15 fights to it, where solo heroes lose 6 of 12. One four-wizard career won its first run, at 21 minutes
  (the gate: never under 90); four wizards pass minute 15 in their first run. Every party number multiplies by 1 + x a
  wizard over one, so a step that holds four back holds two back a third as much, and pairs are already behind their
  mark: the four line needs a rule that sets a party of four apart from a pair, not a number. The Archlich's winning
  fights ran over 4 minutes once in 6 solo wins (5.3), once in 4 pair wins (6.0) and once in 2 four wins (5.6);
  `final_hp_per_player` -0.25 should bring the parties' fights inside 4 minutes (a pair's Archlich at 1.125 of a solo
  one's health, a four's at 0.625; not measured) and make both win sooner, fours most. The ghost writer first falls
  within the first hour in 2 of 6 solo careers (at 48 and 55 minutes; the rest at 64, 70, 101 and 154).
- **APPRENTICE and the Seals.** A fresh casual hero at APPRENTICE wins 17 of 24 runs (seeds 201 to 224: 8 of 12 and 9
  of 12), the Archlich falling in 0.3 to 4.4 minutes, at level 23 to 27; 22 of the 24 met it. Tried on seeds 201 to
  212: round 2's 0.35, 0.35 and +2 hearts won 3 (4 of the 7 who met the Archlich fell to it); 0.2, 0.2 and +2 won 3
  (and with +4 hearts 6 of 24, seeds 201 to 224); 0.2, 0.1 and +2 won 6. The Archlich's rest (`boss_rest_mul` 0.5) is
  what an apprentice dies to, so its health and her hearts are the levers a Seal has. The Seals' order holds: only
  APPRENTICE's own values moved, and every step above WIZARD still multiplies WIZARD's numbers (`Seals.BASE`,
  `ARCHMAGE`, `PER_SEAL`, the cumulative rules).
- **Relics in a late run** (the owner's line: each felt when it acts; no number below half of main's). Twelve solo
  runs (seeds 201 to 212) from seed 1's profile at 180 minutes, the hour before its first win: 2 won, at level 27 and
  26 (main: 25 to 28), the rest ended at 5:06 to 17:48. MJOLNIR SHARD strikes 20 to 40 times a minute late (one in 24
  kills): held at strength 5.5 and 7 its bolts dealt 27 and 36% of the run's damage, at 1.5 and 3 found by minute 10
  only 1 and 2%, since a bolt fells a foe of its own minute and wounds the later horde: a late copy is the one that
  counts. MEDUSA'S GAZE turned the foes around her to stone 30 to 310 times a run (once for each heart she lost), a
  gap in the crowd each time; it deals no damage. PROMETHEUS' COAL is the strongest late: 130 to 22,000 burns a run
  and 3 to 69% of the damage (61 and 69% where she held strength 2 and 7 found at minute 11 and 13). HUGINN'S FEATHER
  dives 16 to 22 times a minute but dealt 0 to 1% of the damage: its dive, 3 foe health a point of strength of the
  minute she found it (1 to 10 here), wounds a late foe rather than felling it, the weakest relic late (a copy found
  late brings it back to the minute). ANUBIS' SCALES healed 16 to 370 hearts a run (17 a minute at strength 6): late
  it is what keeps her standing. CHARON'S OBOL brought 300 to 3,000 coins and gems from afar and nova charges a run.
  HYDRA'S TOOTH burst 300 to 4,500 times a run, 4 to 29% of the damage. GOLDEN FLEECE: 0 to 11 gilded chests a run in
  the 4 runs that held it. All are visible when they act as on main (no drawing changed).

The rules (round 3; each has a unit test that names it):

- **Rule a, a relic on a boss** (`WorldRelics.per_foe_health`, `game/logic/world/relics.gd`): each foe health a relic's
  hit is worth takes `relic_boss_share` 0.0006 of the boss's own full health, whatever the minute (a MJOLNIR bolt,
  6, takes 0.36% of the Archlich). Before, it was the minute's horde foe health, so a boss fight's length rode on
  the horde's growth and the Archlich needed `final_hp_mul` 30 at growth 1.5. Now the bosses' health and the horde's
  growth are set apart. `test_relics.gd`: `test_rule_a_a_relic_hit_on_a_boss_is_a_share_of_its_own_health` (one bolt
  takes the same share at minutes 2 and 14), `test_rule_a_the_raven_a_fang_and_a_burn_on_a_boss`.
- **Rule b, a relic on the horde** (`WorldRelics.unit`; `Player.relic_wave` in `game/logic/world/entities.gd`): a hit
  counts in the foe health of the minute she found her latest copy of that relic, grown `relic_hp_growth` 1.0 a
  minute since (it stays), while the horde's grows `enemy_hp_growth` a minute. It fells a plain foe of its minute (a
  goblin has 2 foe health; the weakest hit, a burn, deals 2.4) and falls behind after; a new copy brings it to the
  minute again. So minutes 10 to 15 are a wall a fresh hero does not pass. `test_relics.gd`:
  `test_rule_b_a_relic_strikes_in_the_foe_health_of_the_minute_she_found_it`.
- **Rule c, crystals** (`Profile.time_crystals`, `CRYSTAL_RAMP` 300 in `game/logic/profile.gd`): a run's seconds pay
  1 crystal per 30 s at the start and 1 more per 30 s for every 300 s lasted: 5, 10 and 15 minutes pay 15, 40 and 75
  (were 10, 20, 30), so a run that goes further pays clearly more. Overtime keeps the flat 1 per 30 s.
  `test_profile.gd`: `test_rule_c_later_minutes_pay_more`.
- **Rule d** (a ceiling on one chest-item stat) was not used: item stats already stop at `Loot.STAT_CAPS`, and the
  runs that win early do it with relics and early evolutions, not one stat.
- The career tool reads each boss from the run's moments (`Career.fallen`): a boss that gave way to the next one is
  met, not slain (it printed slain before). `test_career.gd`: `test_a_boss_that_left_is_met_not_slain`.

Every number the climb moved from main (main, then the value now; round 1 or 2's in parentheses where it differed):

`game/debug/tuning.gd`:
- `enemy_hp_growth` 1.20 to 1.65 (round 1 1.5, round 2 1.35; its range now reaches 2.0): with rule b a relic no
  longer rides it, so each minute after 8 asks two thirds more of the hero's own spells and items; the late minutes
  are the wall, and how far a run gets follows the meta.
- `enemy_hp_mul` 0.70 to 0.46 (0.45, 0.6): with the growth a foe has two thirds of main's health at minute 1, about
  main's at minute 2, 2.3 times it at minute 5, 11 at minute 10 and 56 at minute 15.
- `horde_boss_mul` 0.35 to 1.0 (round 1's; 0.8 in round 2): the horde keeps coming at full strength through a boss
  fight, so a long fight costs.
- `horde_rate_base` 1.5 to 1.0 and `horde_rate_per_min` 5 to 4 (rounds 1 and 2, kept): gentler first minutes (the
  first foe in 4 to 6 s).
- `party_tome_elite` 1.0 to 0.35 (kept): fewer free spell levels, the release plan's.
- `elite_interval` 45, `potion_drop_chance` 0.05: main's (round 1 moved them; put back in round 2), chest drops as
  on main.
- `xp_first_level` 20, `xp_per_level` 55, `xp_growth` 1.04: main's again (round 2: 10, 15, 1.5, which ended a won
  run at level 12 to 15 and halved its picks and evolutions).
- `boss_hp_mul` 3.0 to 4.0 (9, 7): the chandelier (3,600 solo) and the ghost writer (15,200) fall in a minute or two
  to a hero ready for them and outlast one who is not.
- `final_hp_mul` 3.2 to 20 (30, 2.5): with `boss_hp_mul` 4 the Archlich has 152,000 health solo (main 18,240); a
  relic takes its share of it whatever it is (rule a), so the hero's spells must bring the rest: the Archlich is
  the wall of the second hour.
- `boss_rest_mul` 1.8 to 0.5 (round 2: 1.2; only the Archlich reads it, `boss_lich.gd`): it rests 0.7 to 1.25 s
  between attacks (2.5 to 4.5 on main), so a hero too weak for it falls in the fight rather than wearing it down
  for ten minutes.
- `enemy_hp_per_player` 0.3 to 0.1: a pair's foe has 1.1 times a solo one's health (twice the foes, as on main), so
  a pair is ahead of a solo hero: at main's 0.3 the first pair career tried (seed 1, with an earlier set of these
  numbers) won in run 13 at 164 minutes. At 0.15 seeds 1 and 1001 won in run 9 and 9 (92, 94 minutes), at 0.1 in
  run 17 and 10: between the two the pairs' line moves inside the careers' noise.
- `final_hp_per_player` -0.15, main's: at 0 the seed 1 pair met the Archlich in runs 6, 8 and 9 and fell each time
  (no win in 12 runs), and at +0.1 a four's winning fight took 7.5 minutes; at -0.15 a pair's Archlich has 1.275
  times a solo one's health and a four's 1.375 (0.935 and 1.265 since the Parties part below).
- `relic_mjolnir_kills` 12 to 24 (80, 24): MJOLNIR SHARD strikes every 24th kill; `relic_mjolnir_dmg` 6 and
  `relic_mjolnir_bolts` 2, main's (round 2: 3 and 2).
- `relic_medusa_secs` 3, main's (1, 1.5).
- `relic_coal_chance` 0.2 to 0.1 (0.05, 0.1): PROMETHEUS' COAL lights one hit in ten; `relic_coal_dps` 0.8, main's
  (round 2: 0.4).
- `relic_raven_every` 1.2 to 2.4 s (2, 2.4); `relic_raven_dmg` 3, main's (1, 1.5).
- `relic_anubis_kills` 40 to 80 (90, 80).
- `relic_hydra_chance` 0.15 to 0.075 (0.03, 0.075); `relic_hydra_dmg` 3, main's (round 2: 1.5); `relic_hydra_cap` 32
  to 16 (new): with main's fang damage back, at most 16 fangs in flight over every wizard so a long chain of kills
  cannot clear a late screen by itself.
  Each relic fires half as often as on main (round 2's rates, kept) and hits as hard as on main (rounds 1 and 2 cut
  the hits too): with rules a and b a hit fells a foe of its minute and takes a fixed share of a boss, so how often
  it fires is what a relic is worth, and at these rates relics still dealt 53 and 74% of the two late wins'
  damage (above). Main's rates were not measured with rules a and b.
- `relic_hp_growth` 1.0 (new, rule b) and `relic_boss_share` 0.0006 (new, rule a).

`game/logic/profile.gd` (the shop and crystals):
- `CRYSTAL_RAMP` 300 (new, rule c).
- WARDED ROBES (`vigor`) 40, 160 to 150, 350 (round 2: 120, 300); BOTTLED STAR (`novas`) 40, 140 to 100, 300 (100,
  250); THE HEAD START (`start_level`) 120, 400 to 300, 700 (250, 600): a heart, a nova and a level are goals of
  the climb, not the first buys; the cheap rows (MIDAS' PURSE, FORBIDDEN LORE, the provisions) keep a buy after most
  runs.
- RUNED STAFF (`might`) +4% a level at 30, 70, 150, 300, 600 to +20% a level at 150, 200, 250, 700, 1,100 (levels 4
  and 5 still open at the SEAL IV win): +4% was not felt; each level is now a step of a third of a minute of the
  horde's growth, bought in the second hour (the median career's first in run 9 at 78 minutes; seed 1's career
  owned one level at 120 minutes and two at 180). An old profile's three levels are worth 60%. The whole shelf
  costs 8,420 (6,170).

`game/logic/seals.gd`, `game/logic/achievements.gd`:
- `Seals.APPRENTICE` `hp` 0.75 to 0.2, `boss` 0.7 to 0.1 and `hearts` 2 to 4 (round 1: 0.2, 0.1, 2; round 2: 0.35,
  0.35, 2): with this round's numbers an apprentice's Archlich (resting half as long as main's) felled most who met
  it, so a new player who picks APPRENTICE won 3 of 12 at round 2's values; at these she wins 17 of 24 (above).
- MASS GRAVE (`KILLS_10K`) 10,000 to 50,000 kills over all runs (round 1, kept): it opens SEVEN OF SWORDS (a tome
  from every elite, elites twice as often), which the climb puts near the first win (the median career opened it in
  run 10 of 12).

### Parties (6 Dec, job "party")

Round 3 left pairs short of their mark (median run 10, 122 minutes; the gate: run 5 to 8) and fours a shortcut (a fresh
four won its first run, at 21 minutes; the gate: never under 90). Every party number grew one step a wizard past the
first, and a party's kills all counted toward the kill deeds, so what held fours back held pairs back too. Two rules now
set party sizes apart, and the boss step moved for pairs. Measured as round 3 (`tools/career.gd`, casual, WIZARD,
`--until=win`; probes through `--tune`, on a copy of the branch that also logs who dealt the Archlich's health). A solo
hero does not move, FOUR OF WANDS's apprentice included: GOLDEN same at 1 player, and seed 1001's solo career runs as
main's, line for line.

- **Round 3's solo line is not main's.** Its six careers (the proof above) ran with `enemy_hp_per_player` 0.3, before
  #348 set it to 0.1 (the tune they ran with did not carry the pairs' number), and that number also sets a solo hero's
  horde in a FOUR OF WANDS run (her apprentice is 0.7 of a wizard). Main and this branch give seed 1001 its first win in
  run 16 at 132 minutes (154 in the proof; the two careers part at run 7, its first FOUR OF WANDS run). Seeds 1, 2001
  and 4001 also met FOUR OF WANDS before their win and were not rerun; 3001 and 5001 did not and stand.
- **The first rule, a party past two** (`World.humans_past_two`; `World.horde_hp_share`, read by `WorldWaves._hp_scale`,
  so an elite and a relic's foe health follow; `Bosses.party_share` and `party_hp_from` for the bosses): each human
  wizard past the second adds `enemy_hp_past_two` to a foe's health on top of `enemy_hp_per_player`'s step a wizard, and
  to a boss's on top of `boss_hp_per_player`'s. Foes have 1.1, 1.7 and 2.3 times a solo foe's health with 2, 3 and 4
  wizards (1.1, 1.2 and 1.3 before), bosses 1.1, 1.7 and 2.3 (1.5, 2 and 2.5), so a four's Archlich has 1.265 times a
  solo one's health (1.375) and a pair's 0.935 (1.275). One wizard and a pair keep the straight lines. The rule is for a
  table of three or four players: an apprentice counts in the first step only, so a pair's FOUR OF WANDS run meets 1.17
  times a solo horde and bosses, as without the rule (counting her share too, at 0.4 on both, the seed 1001 pair first
  won in run 13 at 116 minutes; run 7 at 61 without). `test_world.gd`:
  `test_party_rule_past_two_wizards_the_horde_grows_tougher`; `test_bosses.gd`:
  `test_party_rule_past_two_wizards_the_bosses_grow_tougher`.
- `enemy_hp_past_two` 0 (new) to 0.5, the lowest in steps of 0.1 that held the four line: with the bosses on
  `boss_hp_per_player` alone (0.3), at 0.2 a fresh four (seed 3001) won its second run, at 27 minutes; at 0.3 seeds 3001
  and 1 first won at 111 and 180 minutes, at 0.5 at 119 and 227. With the pairs' 0.1 and the bosses on it alone (a
  four's Archlich at 0.715) seed 5001 won at 72 minutes at 0.3 and seed 1001 at 52 at 0.4. With the rule on the bosses
  too, at 0.3 seed 5001 won at 74 minutes, and at 0.4 the six won at 67, 105, 110, 160, 195 and 256: seed 4001's four
  won run 7, its first Archlich, in 1.1 minutes, 39% of it by MJOLNIR SHARD. At 0.5, the proof's six (below). Round 1
  needed 0.85 while a four's kills all counted.
- **The second rule, one wizard's share of the kills** (`Profile.wizards_in`, read by `Profile.finish_run` and
  `finish_overtime`): a run books its kills over the wizards who played it (the party's `classes`, apprentices left out)
  toward the kill total the kill deeds read (BODY COUNT, MASS GRAVE, THE LONG HARVEST) and the kill crystals (1 a 250);
  the record, the results screen and the score keep the real count, and a solo hero books every kill. Steam has no kill
  count: its achievements follow the deeds. In round 1 four wizards opened MASS GRAVE's SEVEN OF SWORDS (a tome from
  every elite, elites twice as often) at 37 to 44 minutes and pairs at 41 to 58 (a solo career at about 88), and three
  of four four-wizard wins were SEVEN OF SWORDS runs, one by a four that had never met the ghost writer. Now pairs open
  it at 91 to 105 minutes (two of six won first) and fours at 136 to 149 (five of six; seed 2001 won first), and one
  first win in six was a SEVEN OF SWORDS run for each (the seed 2001 pair, the seed 4001 four). `test_profile.gd`:
  `test_a_party_books_one_wizards_share_of_its_kills`.
- `boss_hp_per_player` 0.5 to 0.1 (`Bosses.PARTY_HP` 1, 1.1, 1.7, 2.3 with the rule): with the second rule pairs needed
  it: at 0.3 seeds 1, 1001 and 2001 won in run 6, 16 and 14, at 0.2 seeds 1001 and 2001 in run 15 and 2, at 0.1 the six
  in a median run of 7 while the rule still counted an apprentice's share (foes only, at 0.3) and of 10 on this branch.
  At 0 the median was 9.5 (seeds 1, 2001, 3001, 4001 and 5001 in run 17, 8, 9, 8 and 10, seed 1001 not by run 12): no
  nearer, inside six careers' noise (the shape, below).
- `apprentice_boss_step` 0.5 (new): a solo hero's table (one human, apprentices beside her) grows by it alone rather
  than by the parties' steps, so with FOUR OF WANDS's apprentice her bosses keep 1.35 times a solo one's health and her
  Archlich 1.21, bit for bit (round 1 moved them to 1.21 and 1.04). `final_hp_per_player` stays -0.15 (round 1's -0.2
  moved her Archlich too). `test_world_apprentice.gd`: `test_a_solo_heros_apprentice_keeps_her_bosses`.
- **The playtest's boss rows** (`PlaytestLib.track_boss`, `tools/playtest_lib.gd`): a row closes when its boss is gone
  or the run ends, and the boss is slain only when the record saw it fall (`Results` moments, the reading of
  `Career.fallen`), so an act boss still up when the next one is due (it gives way, `Bosses._leave`) is met, not slain.
  Only the `slain k/n` of a `boss n` line (and the JSON row's `slain`) changes; fights, downs and the Archlich's numbers
  in the PLAYTEST line do not. Seen in a group with the bosses at 3 times their health (seeds 201 to 204 from seed 1's
  profile at 120 minutes): the chandelier that gave way at 10:00 (seed 204) is met, so boss 1 reads slain 2/4 where it
  read 3/4. `test_playtest_lib.gd`: `test_a_boss_that_gave_way_is_met_not_slain`.
- **The proof.** Pairs (seeds 1, 1001, 2001, 3001, 4001, 5001) first won in run 11, 7, 14, 5, 9 and 11, at 107, 61, 130,
  49, 105 and 96 minutes: median run 10, 100.5 minutes (round 3: 10, 122); the gate (run 5 to 8) is not held. Fours (the
  same seeds) first won in run 21, 22, 11, 17, 18 and 21, at 201, 206, 103, 163, 166 and 166 minutes: every one over 90,
  median run 19.5, 166 minutes (round 3: seeds 1 and 1001 in run 1 and 8, at 21 and 133). Solo: GOLDEN same at 1 player
  against main (seeds 7 and 21, every second to 5:30), and seed 1001 (a FOUR OF WANDS career) runs as main's line for
  line; APPRENTICE and the solo feel lines (items, relics, a won run's level 25 to 28, Seals in order) are main's. A won
  run's level: pairs 22 to 28 (median 26), fours 19 to 28 (median 21).
- **The Archlich's fights.** Won: pairs 0.8, 1.3, 1.7, 1.7, 2.2 and 9.6 minutes, fours 0.5, 0.9, 1.3, 3.7, 4.1 and 5.7;
  none ran to the cap (the 9.6 ended at 24:43 of 25). Pairs lost 5 of 11 fights, at 0.4 to 2.7 minutes with 2 to 49% of
  its health dealt, fours 6 of 12, at 0.4 to 4.1 minutes with 3 to 56%. The wins under a minute (a pair's 0.8, fours'
  0.5 and 0.9; all nine of the 42 wins this job logged; round 1's three were not logged) have one thing in common: most
  of the Archlich's health went to damage set off by kills, JUSTICE's bursts, MJOLNIR SHARD and HYDRA'S TOOTH (54 to
  81%; 70% of the pair's, 54 and 71% of the fours'). A relic's hit takes a fixed share of a boss's health
  (`relic_boss_share`, rule a) and a JUSTICE burst 0.6 of the slain foe's, so they grow with how fast a party kills, not
  with the Archlich's health: no health number, the pairs' `boss_hp_per_player` included, lengthens them. The three over
  4 minutes leaned on PROMETHEUS' COAL, 31 to 40% of each (the pairs' 9.6: COAL 40%, ARCANE BOLT 27%).
- **The shape.** A fresh pair's first three runs end at 4:12 to 13:49 (median 7:41), a fresh four's at 4:37 to 10:03
  (median 5:41). Runs grow with the meta, slowly: the median end of a four's runs before its first win rises from 5:32
  to 8:30 over the first half of its career to 7:11 to 10:33 over the second (a pair's from 5:32 to 9:30 to 6:50 to
  12:25). Four of six fours lost an Archlich fight before their first win; seed 5001's met the chandelier and did not
  fell it in its first 17 runs, felled it in run 18 and won in run 21. Every pair felled the chandelier in a run before
  its first win (the first by run 6) and met the ghost writer (by run 6): none won straight after runs that never felled
  it, as seeds 1 and 3001 did in round 1. A pair's first win moved up to 11 runs between numbers that differ only in its
  FOUR OF WANDS runs (seed 1001: run 5, 7 and 13; seed 2001: 3 and 14; seed 1: 17 and 11), and the same six seeds read a
  median of 7 and of 10: six careers read the pairs' median to 2 or 3 runs.
- **A four's first win is progression.** Partly. Groups of four runs (seeds 201 to 204) from the seed 4001, 2001 and
  3001 fours' profiles: from just before the first win none of 12 won (one met the Archlich and fell; the rest ended at
  6:57 to 13:34, level 11 to 19), from just after it 2 of 12 did (at level 22 and 21, fights 5.4 and 2.0 minutes). The
  playtest deals no Reading, where a career plays the table's card each run, so a group is a little weaker than a
  career's run. A four's first win is a good run on a meta that wins about one in six (round 1: 0 of 4 from the seed
  2001 four's profile at its first win).
- **Not reached.** (1) The pairs' gate: median run 10 (5 to 8). `boss_hp_per_player` is the pairs' only number
  (`enemy_hp_per_player` and `final_hp_per_player` also set a solo hero's FOUR OF WANDS runs, kept), and at 0 the median
  was 9.5. The second rule slowed them: a pair books half its kills (half the kill crystals, MASS GRAVE at 91 to 105
  minutes where round 1's pairs had it at 41 to 58). Reading the gate needs more careers (12 or more); moving it needs a
  rule, not built. (2) The fights under a minute need a rule too, not built: a relic's boss share and a JUSTICE burst on
  a boss counted against the party (for example over `World.party_weight`); the three over 4 minutes would need the
  Archlich's own numbers, which move solo, not moved. (3) A four's won run ends at level 19 to 28 (median 21), under
  main's 25 to 28 (pairs 22 to 28); the party's XP numbers (`xp_party_scale`) were not moved.

### Boss fights and relics (6 Dec, job "bossfight")

The owner's feel line for the Archlich (round 3's brief, point 4): "a winning party kills it in 1 to 4 minutes; no fight
runs to the cap". #349's careers won it in 0.5 to 9.6 minutes, and in all nine of its wins under a minute damage set off
by kills (JUSTICE's bursts, MJOLNIR SHARD's bolts, HYDRA'S TOOTH's fangs) dealt 54 to 81% of its health: that damage
came as fast as the party killed, so no health number could lengthen those fights. Late runs leaned on PROMETHEUS'
COAL (up to 83% of a run's damage) and barely felt HUGINN'S FEATHER (about 1%). One rule (two new numbers) and four
numbers moved. Measured as before (`tools/career.gd`, casual, WIZARD, `--until=win`; late runs `tools/playtest.gd
--profile`), on copies of the branch that also log who dealt the Archlich's health and each relic's share of a run
(scratch only; such a copy plays a career line for line as the branch, checked on seed 1's first four solo runs and
first three pair runs). A source below is summed over a party's wizards (a pair's two ARCANE BOLTs are one).

- **Main's solo line, the before.** Six solo careers on main (a614743d4; seeds 1, 1001, 2001, 3001, 4001, 5001) first
  won in run 23, 16, 10, 11, 15 and 12, at 236, 132, 107, 102, 114 and 115 minutes: median run 13.5, 114.5 minutes, one
  of six inside gate 8's 2 to 3 hours. A won run ended at level 24 to 29. Their winning Archlich fights took 0.5 to 3.2
  minutes, and JUSTICE dealt 72.5% of a 1.6-minute one; they lost 5 Archlich fights. Two pair careers on main (seeds
  6001, 7001) first won in run 6 at 58 minutes and run 16 at 186.
- **The boss rule** (`WorldEnemies.uncast_room`, `_damage_enemy`'s `uncast`; `Enemy.uncast_left`, `uncast_t`; in
  `World.state_hash` once a hit has met the boss on the field): a hit on a boss she did not cast, every relic's
  (`WorldRelics._hit`: MJOLNIR SHARD's bolts, HYDRA'S TOOTH's fangs, the raven's dives, PROMETHEUS' COAL's burns) and
  JUSTICE's bursts, takes at most `boss_room_share` of the boss's full health a second. A boss holds one room for them
  all: full when first met, `boss_room_secs` seconds' worth, filling again at that rate; a hit takes what it can of the
  room. The hit still lands, flashes and is credited; her spells are not held. Built first for the kill-set only with a
  one-second room (0.4% a second): kills come in lumps, so a pair's winning fight (seed 1) got 10 of the 111% of the
  Archlich its kill-set offered and ran 5.8 minutes; a room of 10 seconds, then 20, lets a lump through. Widened to
  every relic (the lead's call) so the raven and the burns count against the same room. `test_relics.gd`:
  `test_boss_rule_a_hit_she_did_not_cast_takes_at_most_a_share_of_a_boss_a_second` (a burst of 5,000 on a Lich of
  20,000 takes the room, 1,400; half a second later 35; a bolt and a fang land whole; a minute of bursts takes 5,530,
  not 300,000; a spell is not held; the hash holds the room), `test_boss_rule_the_raven_and_a_burn_share_the_room`
  (with the room spent, a dive worth 1,200 and a burn of 600 a second take only what came back). Both seen red first.
  No number did it: `relic_boss_share` and JUSTICE's burst scale what a kill does, not how fast kills come.
- `boss_room_share` 0.0035 (new) and `boss_room_secs` 20 (new): the most the room may hold so that no source it holds
  can take half a boss in a fight under 2 minutes: 0.35% x (120 + 20) seconds = 49% (the test's first check). More
  would break that line; less makes the fights of heroes who lean on relics and JUSTICE longer than 4 minutes (the room
  alone deals 21% a minute).
- `relic_coal_dps` 0.8 to 0.2 and `relic_coal_secs` 3 to 1.5: the one relic number below half of its value before the
  climb (00bfc703a, 5 Dec: 0.8 and 3 s; the floor 0.4 and 1.5), the lead's call, on this measure: late runs from seed
  1's main profiles (at 120 minutes and at its first win), 24 seeds each: on main COAL dealt over 40% of the damage in 6
  of the 24 runs that held it (up to 83%); at the floor, 4 of 26 (up to 63%); at 0.2, at most 39% over 48 runs (held
  from before minute 8, a median 5.3%). With the proof's numbers (the raven's too) it dealt 44% of one run of the 28
  that held it, 40% or less in the rest. Its chance (10% a strength) and leap (28 px) stay: the leaping spark is what a
  player sees.
- `relic_raven_every` 2.4 to 1.2, its number before the climb (damage 3 kept): held from before minute 8 the raven dealt
  a median 1.25% of a late run on main, 1.5% now (48 runs). Four times main (1.2 s, 6 damage) reached 3.5% (top
  17.5%) but made the raven the largest source of a pair's winning Archlich fight (seed 3001, run 3: 35.8% of 3.7
  minutes, ARCANE BOLT 28.1%), which the lead's condition for it ruled out; three times (4.5), 2.0%. In the proof the
  raven was the largest source of 6 lost Archlich fights and of no win.
- `boss_hp_per_player` 0.1 to 0 (`Bosses.PARTY_HP` 1, 1.0, 1.5, 2.0; a pair's Archlich 0.85 of a solo one's, a four's
  1.1, were 0.935 and 1.265): a boss holds one room whatever the party, so a party's relics and JUSTICE take a boss no
  faster than a solo hero's. At 0.1 two four careers won in 4.5 and 4.2 minutes (seeds 2001, 1001) and seed 1's had not
  won by run 31 (340 minutes). A solo hero's bosses do not move (her apprentice reads `apprentice_boss_step`).
- **The proof** (the branch's own numbers, no `--tune`; each log with its command line in the job's `final/`):
  - Solo: seeds 1 to 5001 first won in run 27, 19, 18, 11, 14 and 22, at 250, 146, 152, 108, 124 and 222 minutes:
    median run 18.5, 149 minutes. Three of six inside 2 to 3 hours (1001, 2001, 4001), 3001 under, 1 and 5001 over.
  - Pairs: seeds 1 to 7001 first won in run 22, 25, 14, 3, 13, 23, 9 and 19 (33 to 334 minutes): median run 16.5,
    175.5 minutes (#349 on seeds 1 to 5001: 11, 7, 14, 5, 9 and 11, median 10).
  - Fours: seeds 1 to 5001 first won in run 31, 20, 19, 20, 20 and 30, at 308, 201, 189, 174, 196 and 285 minutes:
    every one over 90, median 198.5 (#349: 166).
  - The Archlich fell in 1.4 to 3.1 minutes solo, 1.9 to 3.8 for pairs, 58 seconds to 2.2 minutes for fours; no fight
    ran to the cap (the longest, lost, 6.5 minutes). The most a source the rule holds took of a won fight under 2
    minutes: HYDRA'S TOOTH 22.8% solo and 23.5% for pairs, JUSTICE 25.8% for fours; of any won fight, HYDRA'S TOOTH
    44.9% (3.1 minutes, solo). A spell took more: ARCANE BOLT 56.9% of a 1.4-minute solo win, 63.4% of a pair's 2.9,
    57.3% of the one win under a minute (seed 1's four, 58 seconds, her spells 74%: not tuned, the lead's call). Lost
    Archlich fights: 10 solo, 30 pairs, 10 fours (main's solo careers: 5).
  - A won run ended at level 24 to 30 solo (three of six inside 25 to 28), 22 to 30 for pairs (two of eight), 23 to 32
    for fours. APPRENTICE, a fresh casual hero: 11 of 24 won (seeds 201 to 224: 5 of 12 and 6 of 12; main 17 of 24, 8
    and 9), 20 met the Archlich and 11 felled her (main 22 and 17). The Seals above WIZARD were not measured: the rule
    is a share of each boss's own health and every step above WIZARD still multiplies WIZARD's numbers.
- **Relics in a late run** (48 runs from seed 1's main profiles at 120 minutes and at its first win; main's 48 in
  brackets): the largest share of a run's damage was MJOLNIR SHARD's 26% (30), COAL's 44% (83), the raven's 13% (8) and
  HYDRA'S TOOTH's 41% (49), one run each over 40% for COAL (seed 218, strength 12) and HYDRA (seed 206); held from
  before minute 8 the median shares were 5.8% (6.4), 4.8% (11.2), 1.5% (1.25) and 7.6% (9.2), and each fell under 3%
  in some runs (the lowest 0.0 to 0.4%). How each reads, as drawn: MJOLNIR SHARD, a bolt from the screen's top, flash,
  scorch and thunder every 24th kill; COAL, a spark and an orange flicker on the foe and a killing spark leaping on,
  the burn now over in 1.5 s; the raven, a bird circling her and diving twice as often, small hits; HYDRA'S TOOTH,
  fangs bursting from the slain in a crowd. On a boss each still lands and flashes; the room holds only its damage.
- **Why the climb is slower: COAL.** Three pair careers at the branch's numbers but COAL's 0.8 and 3 s (`--tune`, seeds
  1, 1001, 5001) first won in run 16, 10 and 12 (the proof: 22, 25 and 23; #349: 11, 7 and 11) and lost one Archlich
  fight among them (the proof: 23). Pairs lose her fights by falling in them: 16 of the proof's 30 losses ended within 2
  minutes having dealt at most 27% of her health. The room held damage in 7 of the 30 (seed 1001 run 20: 199% of her
  health of JUSTICE held back; the pair fell at 4.2 minutes having dealt 59%).
- **Pair levers tried, not kept.** `spawn_party_scale` 0.7 and `enemy_hp_per_player` 0 (three pair careers, seeds 1,
  1001, 2001, at `boss_hp_per_player` 0.1): first wins in run 10, 18 and 14 (the proof: 22, 25 and 14), at level 22, 19
  and 24, the won fights 4.1 to 5.0 minutes: past the fight line and under the level line. Fewer foes also meant fewer
  levels (a level costs `xp_party_scale` more a wizard).
- **Not reached.** (1) The pairs' gate: median run 16.5 (5 to 8; #349 10). What would: COAL nearer its old burn, which
  breaks the relic line (no relic over 40%), or a rule that keeps a pair standing in the Archlich's fight (not a listed
  lever): the lead's choice. (2) One win under a minute (above). (3) The relic lines: the raven's early median 1.5%
  (3% asked), COAL and HYDRA over 40% in one late run each, every damage relic under 3% in some early-held runs. (4)
  APPRENTICE 11 of 24 (main 17); its Seal values were not this job's levers. (5) The Seals' order, not measured. (6)
  Levels: half the solo wins and six of eight pair wins end outside 25 to 28.

### The late game (6 Dec, job "late")

Round 3's brief for the late game: her build carries a winning run (in every first win her spells, the nova and her
arcana's bursts deal at least half the run's damage and no relic over 35%; each damage relic, held from before minute 8,
a median share of at least 2%), a pair's first win at a median run 5 to 8 (none before run 4, none past 4 hours),
APPRENTICE's fresh solo hero wins 15 to 18 of 24, and gate 8, the fight line and the level line held. In #350's solo
first wins relics dealt 75 to 91% of the run's damage, one relic over 40% in each; its pairs first won at a median run
16.5; APPRENTICE won 11 of 24. Two rules (three new numbers) and four numbers moved. Measured as before (casual careers
at WIZARD, `--until=win`; late runs `tools/playtest.gd --profile`), on copies of the branch that also log each Archlich
fight (hearts lost by cause, downs and raises), who dealt her health and each relic's share of a run (scratch only; such
a copy of main played #350's careers line for line: solo seeds 1 and 5001 first won in run 27 and 22, pairs 1001 and
5001 in run 25 and 23, as #350's proof).

- **Why relics carried a run.** A relic's strength was the sum of its copies (a won run finds a copy about every minute;
  COAL reached 7), each copy brought its hits back to that minute's foe health (`WorldRelics.unit`), and the horde grows
  `enemy_hp_growth` a minute: in the last minutes, which hold most of a run's damage, the relics kept pace with the
  horde and her spells did not.
- **The copies rule** (`WorldRelics.give`, `WorldRelics.stacked`): a first copy is whole, its strength and this minute's
  foe health, as before; a later copy adds its RARITY_MUL x (1 - the strength she holds / `relic_strength_cap`), so
  copies stack toward the cap and none adds past it (a COMMON then a RARE: 2.125, was 2.5; an ULTRA RARE first copy
  keeps its 5), and brings the relic's hits on the horde `relic_copy_minutes` nearer this minute's foe health (was: to
  this minute). Tests (`test_relics.gd`, both seen red first):
  `test_copies_rule_a_later_copy_adds_less_toward_the_ceiling`,
  `test_copies_rule_a_later_copy_brings_its_hits_a_minute_nearer` (MJOLNIR SHARD found at minute 3 and again at 9
  strikes in minute 4's foe health, a ninth of minute 9's). No card adds it: SmashBot needs nothing.
- `relic_strength_cap` 4 (new; 0 adds copies up) and `relic_copy_minutes` 1 (new; 99 brings a copy to the minute): in 24
  late runs from #350's first-win profiles the largest share of a run fell from MJOLNIR SHARD's 27%, COAL's 35% and
  HYDRA'S TOOTH's 25% to 17, 23 and 30% with the cap alone, and to 12, 12 and 12% with both. 4 is a LEGENDARY first
  copy's 3 and a little more.
- `enemy_hp_growth` 1.65 to 1.55: the horde's health at minute 15 is 0.42 of what it was ((1.55 / 1.65)^14), so her
  spells keep pace late. With the copies rule at 1.65 the late runs from those profiles met the Archlich in 2 of 24 (17
  of 24 at 1.55 with a cap of 3) and two solo careers (`final_hp_mul` 10) first won at 180 and 276 minutes; at 1.6 six
  (`final_hp_mul` 6 and 8, `horde_boss_mul` 0.5) at 170 to 269.
- `final_hp_mul` 20 to 7.5 (her health solo 57,000, was 152,000): with the copies rule the relics take far less of her,
  so her spells must. At 8 eleven careers (six solo, five pairs; `--tune`) won fights of 1.2 to 4.1 minutes; 7.5 to
  bring the longest under 4.
- `relic_raven_dmg` 3 to 12 (4 x its 5 Dec value): under the copies rule the raven, held from before minute 8, dealt a
  median 0.5 to 1.2% of a late run at 3 (24 runs each); at 12, 2.8% (48 runs, `final_hp_mul` 8), its top 6.6%. On a boss
  a dive goes through the boss rule's room as before, so it takes no more of a boss a second.
- **The pair diagnosis** (on main, the instrumented copy: two pair careers, seeds 1001 and 5001, 21 Archlich fights, 19
  lost; two solo careers, 10 fights, 8 lost; four profiles of #350's fours, 10 fights, 6 lost). A pair loses her fight
  to the horde: 70% of the hearts lost in the lost fights (her radial 10%, volley 9, spiral 6, body 2), 15 of the 19
  last downs; 7 of the 19 ended within a minute of her coming, 9 within two. In those 21 fights a wizard raised by a
  ritual (half her hearts) fell again within 15 s in 43 of 76 rituals (a median 12 s; getting up by herself, with all
  her hearts and a life, 30 s), and 36 downs in lost fights were never stood up. Solo: the horde 73% (her attacks 25%).
  Fours: 146 rituals in 10 fights (38% fell again within 15 s, a median 18 s), the horde 58%, her attacks 40% (volley
  15%); they won 4 of 10 (pairs 2 of 21).
- **The pair rule** (`WorldPlayers._rise`; `boss_ritual_hearts` 1.0, new): while a boss stands, a fallen wizard of a
  party of two or more human wizards rises (an ally's ritual, SANCTUARY, THE NINTH PAGE, an apprentice's free get-up)
  with that share of her hearts, rounded up; any other rise, half, as before. A solo hero (her apprentices are not
  humans) does not move: GOLDEN at 1 player moves only by the numbers above. Test (`test_world_fallen.gd`, seen red
  first): `test_pair_rule_in_a_boss_fight_a_ritual_raises_her_whole` (a pair with a Lich standing: all 5 hearts; with
  none: 3; a solo hero raised by her apprentice in a boss fight: 3). In the proof's pair fights a raised wizard fell
  again within 15 s in 9 of 66 rituals (a median 28 s), and pairs won 8 of 20 fights. With the numbers above and without
  the rule (`final_hp_mul` 8) five pair careers first won in run 4, 8, 9, 10 and 15 (median 9).
- **APPRENTICE** (`Seals.APPRENTICE` hp 0.2 to 0.45; boss 0.1, +4 hearts, potions x2 kept): with the numbers above a
  fresh solo hero won 22 of 24 at 0.2 (the late horde is 0.42 of what it was); 18 at 0.30, 19 at 0.35, 16 at 0.45, 10 at
  0.55 (seeds 201 to 224, `final_hp_mul` 8 for 0.2, 0.30 and 0.35). At 0.45, 5 of its 8 losses came in her fight, the horde
  dealing 88% of the hearts lost there. The Seals above WIZARD keep their numbers.
- **The playtest's damage table** (`tools/playtest_lib.gd`, `damage_table`, `_source_name`): every relic was "other" and
  each source's damage replaced the last; each relic now has its row (its item key) and a name two sources share adds
  their hits. Test `test_playtest_lib.gd`: `test_the_damage_table_names_each_relic_and_adds_its_hits`.
- **The proof** (the branch's numbers, no `--tune`; each log with its command line in the job's `final/`):
  - Solo: seeds 1 to 5001 first won in run 15, 5, 10, 15, 14 and 9, at 205, 54, 139, 164, 188 and 95 minutes: median run
    12, 151.5 minutes. Two of six inside 2 to 3 hours (2001, 3001), 1001 and 5001 under, 1 and 4001 over (#350: three,
    median 149).
  - Pairs: seeds 1 to 7001 first won in run 10, 7, 5, 8, 6, 6, 7 and 7, at 124, 97, 69, 121, 67, 89, 66 and 77 minutes:
    median run 7, 83 minutes, none before run 5 or past 124 minutes (#350: median run 16.5, 33 to 334 minutes).
  - Fours: seeds 1 to 5001 first won in run 15, 12, 8, 9, 10 and 18, at 207, 110, 91, 134, 115 and 198 minutes: every
    one at 90 or more, median 124.5 (#350: 174 to 308).
  - The Archlich fell in 1.0 to 7.0 minutes solo, 1.3 to 5.5 for pairs, 0.9 to 4.9 for fours; no fight ran to the cap.
    Outside 1 to 4 minutes: seed 1's solo win, 7.0 (a JUSTICE build: the room let 45% of the 219% its bursts offered
    through, her spells dealt 39%), seed 4001's pair, 5.5 (two wizards and an apprentice at level 22, her spells 73%,
    raised whole again and again), seed 3001's four, 4.9, and seed 2001's four, 0.9 (ARCANE BOLT 72%). The most a source
    the room holds took of a won fight under 2 minutes: the raven's 15.0% solo, 17.3% pairs, 13.7% fours; of any won
    fight, JUSTICE 45.2% (seed 1's 7.0 minutes). A spell took more: ARCANE BOLT 84.1% of a 1.9-minute solo win. Lost
    Archlich fights: 17 solo, 12 pairs, 16 fours (#350: 10, 30 and 10).
  - Relics dealt 13.2 to 45.5% of each first win's damage (#350: 75 to 91%). Counted by seat (her spells, the nova and
    her arcana; not an apprentice's spells, not the bosses' and bloats' blasts that the results credit to the last spell
    cast), her own damage was under half in at least 4 of the 20 first wins: 38.6% in seed 3001's solo win and 43.6% in
    seed 1's (her relics 45.5 and 45.4%, more than her spells), 48.0% in seed 4001's solo win and 46.7% for seed 4001's
    pair; 53.1 to 84.9% in the five others the independent check counted by seat. The largest relic: COAL's 43.0% in seed 1's solo win (found at 20:24, in the sixth minute of the 7-minute
    fight), then COAL's 31.9% (seed 2001's pair); per relic, lowest to highest: MJOLNIR SHARD 0.1 to 8.6%, COAL 0.9 to
    43.0, the raven 1.0 to 11.1, HYDRA'S TOOTH 1.2 to 18.5.
  - Relics in a late run (48 runs from seed 1's main profiles at 120 minutes and at its first win, as #350; #350's in
    brackets): the largest share of a run's damage was MJOLNIR SHARD's 11.2% (26.0), COAL's 29.1% (44.1), the raven's
    7.3% (13.1) and HYDRA'S TOOTH's 13.2% (41.1); held from before minute 8 the median shares were 3.2% (5.8), 2.1%
    (4.8), 2.6% (1.5) and 2.6% (7.6), each at least 2%. Each relic still shows when it acts (no event or look changed).
  - A won run ended at level 23 to 25 solo (25 in three of six: seeds 1, 2001, 3001), 21 to 24 for pairs (none of eight
    at 25 to 28; #350 two), 18 to 25 for fours. APPRENTICE, a fresh casual hero: 16 of 24 won (seeds 201 to 224: 8 and
    8), 21 met the Archlich and 16 felled her (#350: 11 of 24, 20 and 11).
- **Tried, not kept.** A thinner horde in her fight (`horde_boss_mul` 0.1 to 0.75 with `final_hp_mul` 5 to 18): fewer
  kills feed fewer bursts into the room, so the fights grew longer (at 0.25 and 10: wins of 4.2 to 4.8 minutes; at 0.5
  and 5: 4.2 to 4.5) and the won runs' levels fell (21 to 25). `boss_rest_mul` 1.0 (with growth 1.6, `horde_boss_mul`
  0.4, `final_hp_mul` 6): two solo careers had not won by run 18 and 19.
- **Not reached.** (1) Gate 8's solo half: two of six inside 2 to 3 hours (median 151.5 minutes, 54 to 205); the careers
  spread wider than the window (#350: three of six, 108 to 250). (2) The fight line: four of the 20 won fights outside 1
  to 4 minutes (0.9 to 7.0). A fight's length is her health over the party's damage on her, and that damage spreads more
  than four times between builds: a JUSTICE build's bursts pass the room a little at a time (7.0), a weak pair kept
  standing by the rule wins slowly (5.5), a strong four fast (0.9). Her health moves both ends together and the room is
  not a lever; holding every win inside 1 to 4 minutes needs a rule on her fight's pace (not built). (3) The relic line
  in one first win: COAL's 43% of seed 1's 22-minute run, a first copy (whole, as the brief keeps it) found in that
  7-minute fight, the run's last minutes holding most of its damage; every other first win 31.9% or less. (4) The pairs'
  level line: none of eight won runs at 25 to 28 (21 to 24; #350 two of eight, its pairs winning in run 9 to 25). Pairs
  now win in their first or second fight with her, at 16 to 19 minutes, with fewer runs behind them; the XP curve is not
  a lever, and longer pair fights would move the pairs' run line the other way. (5) Her own damage at least half of every
  first win: under half in at least 4 of 20 counted by seat (38.6, 43.6, 46.7 and 48.0%); in two solo wins her relics
  out-dealt her spells.

### Pace (7 Dec, job "pace")

The brief: every won Archlich fight 1 to 4 minutes at every party size and build, none to the run cap; half of twelve
solo careers first winning between 2 and 3 hours and none under 1.5; every four career at 1.5 hours or more; the pairs'
median first win in run 5 to 8; won runs ending at level 25 to 28, solo and pairs, as on main before the climb; her own
damage, counted by seat, at least half of every first win and no relic over 35% of one; held: each damage relic's median
share of a late run at least 2%, APPRENTICE's fresh solo hero 15 to 18 of 24. After the late game: 4 of 20 won fights
outside 1 to 4 minutes (0.9 to 7.0), two of six solo first wins inside 2 to 3 hours (54 to 205 minutes), won runs at
level 23 to 25 solo and 21 to 24 for pairs, her own share under half in 4 of 20 first wins. One rule with two ends (two
new numbers), a crediting fix and six numbers moved (RUNED STAFF's effect and prices, two decks' price, the XP curve's
growth and party step, APPRENTICE's foe health). Measured as the late game was (casual careers at WIZARD,
`--until=win`, at most 40 runs; late runs `tools/playtest.gd --profile`), on copies of the branch with the independent
check's seat lines (`J/out/late/verify/instrument_seats.diff`: ARCH, RELICS, AFIGHT and SEATS lines; scratch only).

- **The pace rule, its floor** (`Bosses.pace_hold`, asked by `BossLich._arch_turn`; `arch_pace_secs` 100, new): she
  turns to ASCENDANT no sooner than 25 s into her fight and to THE NINTH PAGE no sooner than 65 s; a party that brings
  her to a line sooner sees her turn at once and hold it, untouchable as in any turn, so no won fight lasts under a
  minute (at 80 an APPRENTICE win took 0.9 minutes). It reads as her phase change already does. Test (seen red first):
  `test_bosses.gd`, `test_pace_rule_she_cannot_be_hurried_past_a_phase`.
- **The pace rule, its doom: THE LAST PAGE** (`Bosses.last_page`; `arch_doom_secs` 240, new): 4:00 into her fight, if
  she still stands, she turns a last time (her turn and its sound) and every wizard is out ("IS OUT!"), a solo wizard
  waiting to return from a death too; the run is lost, booked and paid as any loss at that minute.
  `World.snapshot()["boss_doom"]` (`Bosses.doom_left`) counts the seconds down while she stands, -1 with none pending;
  the arena shows it as THE LAST PAGE's clock beside her bar, an omen at 60 s, a banner at the doom and the results'
  title (`DoomView`, docs/systems.md). No card adds it: `SmashBot` needs nothing. Tests (seen red first):
  `test_bosses.gd`, `test_pace_rule_the_last_page_at_her_doom_the_party_falls`,
  `test_pace_rule_the_last_page_takes_a_solo_wizard_waiting_to_return`.
- **Why a doom and not a weakening.** The brief's example was built first (from `arch_weak_secs` 120 a wizard's hit on
  her doubled every `arch_weak_double` 20 s; both rows and their code are gone): any run that lived about 3 minutes in
  her fight won, with the shop or without. 24 late runs (seeds 201 to 224) from the late proof's seed 1 profile at 60
  minutes won 4 (from its 150-minute profile also 4; with the shop's damage, hearts and novas taken away 1; with 3 more
  hearts 6; with +100% damage 14), almost all after 2:00 as she weakened, the slowest needing about 12 minutes without
  it. Solo careers first won at 39 minutes (run 3, no damage bought), 96 and 140; with RUNED STAFF at +35% a level, a
  20% harder horde and the weakening from 2:50, at 54 (run 5, a FOUR OF WANDS apprentice) and 220; COAL dealt 36.8 and
  41.0% of two of the first three wins. Ending her fight at 4:00 instead (`final_hp_mul` 9, two careers): first wins at
  187 and 189 minutes, in fights of 2.3 and 2.5 minutes, her own share 77 and 84%.
- **RUNED STAFF** +20% to +35% a level, its first three prices 150, 200, 250 to 160, 180, 200 (levels 4 and 5 kept at
  700 and 1100); THE WITCH'S DECK and THE DUELLIST'S DECK 150 to 200, so the staff's first three levels come before them
  (the career bot buys the cheapest level first). With the doom a run wins only when the party deals her health inside
  4 minutes, so the climb's damage must come from the shop: in the proof seven of twelve solo first wins came on three
  staff levels (+105%), three on one and two on none; pairs won on 0 to 3 levels, fours on 0 to 3 (four of six on none).
  At +50% (three solo and two pair careers) won runs ended at level 29 to 31 and a solo career first won at 108 minutes
  on one staff level, her own share 48.6%.
- **XP:** `xp_growth` 1.04 to 1.03 and `xp_party_scale` 1.0 to 0.7. No level costs more than on main for 1, 2 or 4
  wizards; the XP of main's solo level 23 to 25 reaches 24 to 26, a pair's 21 to 24 reaches 23 to 27 (curve alone).
  Test: `test_tuning.gd`, `test_xp_curve_more_levels_late_never_fewer_early`. At 1.025 (solo, pairs 1.0) won runs ended
  at 23 to 30. In the proof a first win ended at level 25 to 30 solo (25 to 28 in ten of twelve), 24 to 28 for pairs
  (25 to 28 in seven of eight), 19 to 27 for fours; APPRENTICE's wins at 23 to 28, the late runs' at 25 to 27.
- **APPRENTICE** (`Seals.APPRENTICE` hp 0.45 to 0.30; boss 0.1, +4 hearts and potions x2 kept): with the doom
  (`final_hp_mul` 8) a fresh solo hero won 14 of 24 at 0.45 and at 0.40, 14 at 0.40 with +5 hearts, 13 at 0.40 with a
  horde of 0.85, 15 at 0.35 with +5 hearts and 17 at 0.30; the horde dealt over 80% of the hearts lost in her fight.
  Test: `test_seals.gd`, `test_apprentice_foes_have_less_health`.
- **The crediting fix** (`WorldHazards._fire`'s blast, `Bosses.crush`): `World.stat_src` is -1 while a blast no spell
  made lands, and put back after. A cast leaves its spell there and nothing put it back, so the results credited a
  boss's or a bloat's blast on the horde, and the chandelier's crush, to the last spell cast. No foe moves (the blasts
  spare bosses, COAL lights from neither): in the proof's first wins the seatless blasts were 0.1 to 9.5% of a run,
  now no spell's (OTHER on the results card), and the bloats a wizard popped 0.0 to 11.1%, now out of her own share
  (counted by seat it was 46.1, 51.3, 52.5 and 52.7% in seeds 6001, 9001, 10001 and 3001's solo wins with them, 40.1,
  43.6, 45.7 and 50.02% without). Test (seen red first): `test_hazards.gd`,
  `test_a_blast_no_spell_made_is_credited_to_no_spell`.
- **The proof** (the branch's numbers, no `--tune`; each log with both command lines in `J/out/pace/final/`):
  - Solo: seeds 1 to 11001 first won in run 12, 9, 11, 15, 12, 5, 8, 10, 14, 13, 13 and 12, at 145, 108, 162, 160,
    152, 66, 100, 112, 150, 111, 166 and 157 minutes: median run 12, 147.5 minutes; seven of twelve inside 2 to 3 hours,
    one under 1.5 (seed 5001, run 5, on no staff level: a level-26 ARCANE BOLT build felled her in 2.6 minutes).
  - Pairs: seeds 1 to 7001 first won in run 8, 10, 4, 3, 7, 2, 6 and 8, at 121, 135, 46, 35, 100, 33, 98 and 116
    minutes: median run 6.5 (the late game: 7). The three before run 5 were FOUR OF WANDS runs (an apprentice beside
    them).
  - Fours: seeds 1 to 5001 first won in run 7, 8, 10, 3, 13 and 9, at 92, 100, 136, 38, 163 and 89 minutes: two under
    90 (below, Not reached).
  - The Archlich: every won fight lasted 1 to 4 minutes: solo 1.6 (ARCANE BOLT 71%) to 3.5 (ARCANE BOLT 62%), pairs
    1.4 (ARCANE BOLT 75%) to 2.9 (ARCANE BOLT 24%), fours 1.4 (ARCANE BOLT 49%) to 3.9 (ARCANE BOLT 20%); none ran to
    the run cap. The most a relic or a burst took of her in a won fight under 2 minutes: JUSTICE 26.3% solo, HUGINN'S
    FEATHER 11.6% pairs and 18.9% fours. Lost fights: 27 solo, 18 pairs, 10 fours; at the doom 4, 4 and 3 of them, her health
    left under 10% in one (solo, 7%) and under 25% in 2 solo, 3 pairs' and 1 four's.
  - Her own damage by seat in each first win: solo 40.1 to 90.0% (under half in seeds 6001, 9001 and 10001: 40.1, 43.6
    and 45.7%; seed 3001's 50.02%, at the line), pairs 52.4 to 83.3%, fours 65.6 to 81.0%. The largest relic: COAL's
    43.8% of seed 6001's solo run (5.2% of her fight), then COAL's 31.5% (seed 9001); pairs 9.6% at most, fours 18.9%.
  - Relics in a late run (48 runs from seed 1's main profiles at 120 minutes and at its first win, as before): held from
    before minute 8 the median shares were MJOLNIR SHARD 4.0%, COAL 2.8%, the raven 2.2% and HYDRA'S TOOTH 2.5%, each at
    least 2% (the largest 14.5, 17.7, 10.3 and 15.7%); 5 of the 48 won, her own share 77 to 90%.
  - APPRENTICE, a fresh casual hero: 17 of 24 won (seeds 201 to 224: 8 and 9), in fights of 1.1 to 2.6 minutes.
  - GOLDEN against df4e4f189: the state hash parts by 1 s at 1, 2 and 4 players (seeds 7 and 21), as the snapshot row
    gained `boss_doom`; the game's own fields (`GOLDEN_FIELDS=1`, every second) part at 83 and 84 s solo (the XP curve
    from level 3), 18 and 19 s for pairs and 19 and 18 s for fours (a pair's level 2 costs 34 XP, was 40; a four's 62,
    was 80). `tools/run_sims.sh sim_horde`: SIMS passed=10 failed=0 total=10.
- **Tried, not kept.** The weakening (above). With the doom, RUNED STAFF +35% and `final_hp_mul` 8 (rounds 1 and 2,
  `--tune`): solo first wins at 143, 174, 188 and 194 minutes, pairs in run 8 and 10; 7.5, main's, brings both earlier.
  RUNED STAFF at 200, 200 and 200 (round 1): a row's prices must rise (`test_profile.gd`), so 160, 180, 200. At +50% a
  level (round 3): won runs at level 29 to 31, a solo first win at 108 minutes on one staff level with her own share
  48.6%, a pair in run 4. `xp_growth` 1.025 with pairs at 1.0: won runs at 23 to 30. A horde 20% harder late
  (`enemy_hp_growth` 1.57, under the weakening): APPRENTICE 16 of 24, and with the +35% staff the first wins at 54 and
  220 minutes above.
- **Not reached.** (1) No solo first win under 1.5 hours: seed 5001 first won in run 5 at 66 minutes, on no staff
  level (the doom bounds a fight, not a lucky build: 365 a second deals her 57,000 in 2.6 minutes). (2) Her own damage
  at least half of every first win and no relic over 35%: three solo wins under half (40.1, 43.6 and 45.7%), seed
  3001's at 50.02%, and COAL's 43.8% of seed 6001's run (5.2% of her fight); the bloats she popped counted in her share
  before the crediting fix (46.1, 51.3 and 52.5% with them). Every pair and four held it. (3) The four line: two of six
  four careers first won under 90 minutes, seed 3001 in run 3 at 38 and seed 5001 in run 9 at 89 (main: 91 to 207,
  the late proof). What lets a four win so soon is the party XP above: a four's level costs 3.1 times a solo's on a
  curve growing 1.03 a level (main 4 times, 1.04), so the XP of main's level 17 is level 19 here. On seed 3001's run
  3 (FOUR OF WANDS: a heart each at a full table) four wizards met her at level 19 and dealt her 62,700 (1.1 times a
  solo's health: party share 2.0 x 0.55) in 2.3 minutes, 457 a second, ARCANE BOLT 67%.
  Main's same career (run again, line for line the late proof's) fell at 10:07 in run 3 and first won in run 9 at 134
  minutes, also at level 19, in a 4.9-minute fight the doom now ends. The party-only number, `enemy_hp_past_two` 1.0
  (fours only; a pair's career runs line for line), did not hold it: seed 3001's four first won in run 8 at 80 minutes,
  its lost runs ending sooner (5 to 10 minutes), so it stays 0.5. `xp_party_scale` also prices a solo hero's FOUR OF
  WANDS runs (her apprentice counts), so it is not a party-only number.

### Fours (7 Dec, job "fours")

The brief (gate 8): four wizards never first win in under 1.5 hours, parties of three measured; solo and pairs held.
After the pace job two of six four careers first won under 90 minutes (seed 3001 in run 3 at 38, 5001 in run 9 at 89;
median 96). One new Tuning row, one rule in `Bosses.final_health_in`, nothing a solo hero or a pair feels.

- **The rule.** `final_hp_past_two` 0.0 to 0.5 (new row beside `final_hp_per_player`, range 0 to 3): the Archlich's
  health x (1 + 0.5 x human wizards past the second, `World.humans_past_two`): x1.5 for three wizards, x2 for four,
  x1 for one or two (a solo hero's apprentices and a pair's FOUR OF WANDS apprentice never count). A four's Archlich is
  125,400 (was 62,700, 1.1 times a solo's), a three's 89,775 (76,309 with an apprentice seat; was 59,850 and 50,873).
  Why this lever: a four's level costs 3.1 times a solo's, yet four wizards met the Archlich at level 19 to 27 in run
  3 to 13 and killed her in 1.4 to 3.9 minutes with 62,700 to go; the horde's past-two share (`enemy_hp_past_two` 1.0, the
  pace job) moves the lost runs too and did not hold it. Her health asks only that fight to take longer: a four's
  early, weak meeting now ends at THE LAST PAGE (4:00) instead of a quick win. Tests: `test_bosses.gd`
  `test_the_archlich_grows_tougher_for_each_human_past_two` (x1, x1, x1.5, x2 and a pair's apprentice at 0 past two),
  `test_the_final_health_is_written_out` (now with the factor), `test_tuning.gd` `test_final_hp_past_two_row`. All
  three were written after the code; the independent check and the repair saw them red on main's rules.
- **Fours, six careers** (casual mages, `--until=win`; seeds 1, 1001 ... 5001): first wins in run 10, 10, 10, 7, 13 and
  12, at 147, 135, 137, 112, 163 and 145 minutes (before:
  92, 100, 136, 38, 163, 89): all inside 90 to 240, median 141 (before 96). Won runs end at level 32, 24, 24, 26, 27 and 24.
- **Threes, four careers** (seeds 1, 1001, 2001, 3001; three casual mages, a seat of FOUR OF WANDS fills the fourth in
  some runs): first wins at 121, 29, 97 and 136 minutes (run 11, 2, 6, 11): three of four hold 90 minutes, seed 1001
  does not. Her health at 0.5 is x1.5 and at 1.0 (x2, tried on seed 1001 alone) it still first won in run 2 at 29
  minutes at level 28 in a 2.7-minute fight (2.1 at 0.5): that career met her in its second run at level 27 (a
  three's level costs less XP than a four's: `xp_party_scale` 0.7 a wizard), so a bigger step on her health only
  lengthens the fight, it does not make it lose before the doom. Not held for that seed; a bigger step would also push
  the fours' later wins over four hours.
- **Her fights.** Fours: 6 won, shortest 1.58 minutes (seed 4001, ARCANE BOLT 35%), longest 3.78 (seed 2001, HUGINN'S
  FEATHER 42%; ARCANE BOLT led four of six wins, 27.5 to 69.7%); 22 lost, 11 ended at the doom, the closest 0.4% of her
  health left (500 of 125,400, fallen at 3:38; at the doom 3.7% left). Threes: 4 won, 1.57 to 2.58 minutes (seed 3001
  ARCANE BOLT 56%; seed 1 ARCANE BOLT 45%), 8 lost, 4 at the doom, the closest 0.9% left (800 of 89,775).
- **Won runs** end at level 24 to 32 (fours, median 25) and 25 to 27 (threes).
- **Solo and pairs do not move:** solo seeds 1 and 5001 and pair seeds 1 and 3001 on the branch, `--detail` lines
  against the pace proof's: matched line for line, every run line, ARCH line and the career line (a
  `diff` of the whole logs leaves only the pace logs' trailing `EXIT 0`): solo seed 5001 first won in run 5 at 66
  minutes and seed 1 in run 12 at 145; pair seed 3001 in run 3 at 35 and seed 1 in run 8 at 121 (the doom's change
  for a waiting solo wizard, `Bosses.last_page`, moved none of them). Logs `J/out/fours/final/fS_*`, `fP_*`.
- **Not proved.** Threes' 90-minute line (seed 1001, above); only 4 three careers and 6 four careers; a four's
  career now loses 6 to 12 runs before its first win (first wins in run 7 to 13), with 3 to 4 lost Archlich fights
  each, so it is a slower career than a pair's; not measured with other personas or a win rate (100-run arms). The
  four and three careers ran on an instrumented copy under `--tune=final_hp_past_two:0.5`; the independent check
  re-ran four 3001 and three 1001 on the plain branch, line for line the same.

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
- The name HIGH PRIESTESS is 4 px wider than the plate of a 68 px painted card; job V1 of the brief. The exe's icon
  is a stand-in (`docs/release_build.md`), and part 1 of `docs/content_list.md` marks every card that has no
  painted card yet (`(!) no painted card`); both are stage 4's.
- On 20 Nov most of `arena.gd`, `title.gd` and `net.gd` were untyped (only `game/logic` is strict in spirit);
  lint passes because its rules are narrow. Type things as you touch them.
