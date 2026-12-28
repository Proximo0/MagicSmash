# Horde & Hearth: the rules of the fields (contract)

Curtis, 21 Nov 2026: "an mmo with a survivor feel and mob style", "hundred or thousands of players and thousands or
tens of thousands of enemies on the same screen", "horde and hearth, because we arent focused entirely on magic
anymore", "we still want dark and occult themes, diablo is a great example", "our game should eclipse diablos
numbers", "no demos ... edit the plan for a full build". The build plan is
https://claude.ai/artifact/9vWAXVd1ktk8Lo1cneN8d1; `build_plan.md` says who builds what.

This file is the contract for everything that happens in a field or a vault: the whole game's, not a sample's.
Every number is a starting value in a table (`realm/core/src/tables.rs` or a file beside it), never a literal in
logic; a job may change a number if it reports the old value, the new one and the measurement that moved it. Words
in CAPITALS are on-screen names. The town, the bank, trade, the market, guilds and houses are in `economy.md` and
`social.md` (written with their jobs).

## 0. Laws

1. **The horde comes first.** 1,000 heroes and 20,000 monsters in one field stay inside the tick budget (section
   13), and 10,000 monsters on one screen is the drawing target. A rule that cannot be afforded at that size is
   changed, not the size.
2. **One simulation.** `realm/core` is whole numbers only: no clock, no floats, no containers with random order, no
   thread-dependent result. The server, the client, the bots and the tests run the same code; a field's hash after
   tick N is the same everywhere.
3. **What is public is simulated; what is secret is not.** Movement, fights, health, class XP, shrine
   blessings, coin, tides and bosses are in the simulation, so every client computes them. Item drops are rolled by the
   server from a stream no client holds and are sent only to their owner.
4. **Nothing kept is decided by a client.** The saved hero, the bag and the bank change only on the server, from
   simulation events and its own rolls, each change written to the ledger.
5. The world never pauses for anyone: no level-up, bag or chat stops the field.
6. Content is data. A field, a monster, a boss, a class, a skill, a gem and an item are table rows over a small
   set of behaviours the core implements once. Adding a seventh field must need no new logic.

## 1. Time, space, input

- 20 ticks a second. Positions are 1/256 px. A field is 16,384 px square, 512 x 512 cells of 32 px; a vault is
  2,048 px square. The screen shows 480 x 270.
- Input is two bytes a tick per hero. Byte 0: direction 0..8 in bits 0..3, bit 4 skill 1, bit 5 skill 2, bit 6 the
  job's ultimate, bit 7 interact (hold). Byte 1: bits 0..2 zero unless bit 7 is set (they were the card pick until
  the per-field deck was removed, 13 Dec 2026), bit 3 potion slot 1, bit 4 potion slot 2, bit 5 potion slot 3, bit 6
  the BLOOD MARK's rite (section 14); bit 7 an **emote**: while it is set, bits 0..2 name one (0..7: WAVE, BOW,
  CHEER, DANCE, LAUGH, KNEEL, SALUTE, WEEP, the town's order). An emote starts when it is newly asked for and ends
  when she moves, falls or its time is up (3, 2.5, 3, 8, 3, 8, 2.5 and 5 s; `realm_core::emote`). It is state (a
  joining copy sees it) but only a look: nothing reads it but the drawing (13 Dec 2026).
- The simulation returns a list of **events** each tick (section 12). Events are output, not state.

## 2. The saved hero and the field hero

The server keeps a hero's sheet and turns it into the numbers the field needs when she enters (`Sheet`, passed to
`Field::join`; built by the gateway's `sheet_of` for every field, vault, duel and home, its gear the loot crate's
`gear_stats`: item lines raised 3% a smith step, plus the gems and monster cards in their sockets): class, job, race, class level, the six attributes after race, points and gear, the
bonuses of the gems in her gear (below), the belt (three potion ids with counts), the look, her three gathering
levels, and her class XP in all (for the HUD's bar). The
field keeps what lasts one outing: health, the haul's coin and the class XP she has not
banked, her gravestone (section 7), cooldowns, effects. `join` also takes that outing state, so a hero moved
between two copies of a field (section 11) arrives as she left.

**Six attributes** (12 Dec 2026, Curtis: "different and clearer stats with descriptions of what each skill and stat
does"). A hero spends her points on them and her gear's lines add to them. The names changed with that note: MIGHT,
FOCUS, SWIFT, VIGOR, WARD and FORTUNE are now the six below (the code keeps the old words as index names). The stat
sheet prints each row's sentence as it stands here, and `tests/tables.rs` holds both to it.

| Attribute | What a point does |
|---|---|
| POWER | Each point adds 2% to all damage she deals. |
| HASTE | Each point makes her weapon attack 1% faster. |
| AGILITY | Each point makes her walk 1% faster, up to 40%. |
| VITALITY | Each point adds 2% to her health. |
| ARMOUR | Each point takes 1% off the damage she takes, up to 60%. |
| LUCK | Each point adds 3% to coin from kills and 1% to her chance of an item drop. |

**Bonuses.** The gems in her gear's sockets (section 9) add to the six attributes or to one of these, each a
number of its own with a cap. A bonus is a whole percent, but LIFE STEAL and HEALTH REGEN, which are kept in tenths
of a percent. In a field below her gear's level they count as her gear's lines do (the level ceiling, section 6).

| Bonus | What it does |
|---|---|
| CRIT CHANCE | That share of her hits strike for double damage. At most 50%. |
| LIFE STEAL | She heals that share of the damage she deals, at most 2% of her health a second. At most 5%. |
| AREA | Her attacks and the ground her skills cover are that much larger. At most 100%. |
| COOLDOWN | Her skills are ready that much sooner. At most 50%. |
| ELITE DAMAGE | She deals that much more to ELITES, CHAMPIONS and bosses. At most 200%. |
| THORNS | A monster that strikes her takes that share of its blow back. At most 300%. |
| HEALTH REGEN | She regains that share of her health every second, on top of the 1% every hero regains. At most 3%. |
| XP GAIN | Kills pay her that much more class XP. At most 50%. |
| GATHER SPEED | She works a vein, a seam or a herb patch that much faster. At most 75%. |
| GATHER YIELD | A node gives her that much more embers or material. At most 200%. |
| GATHER LUCK | A node's rare find (a vein's gem, a second draught) is that much likelier. At most 100%. |

**The stat sheet** (12 Dec 2026). One sheet says what every number does, in numbers, and the client writes none
of it: the sentences are the core's (`tables/stats.rs` the rows above, `tables/notes.rs` the rest), read through
the bridge (`RealmLink.stat_rows`, `attribute_now`, `bonus_now`, `skill_note`, `weapon_note`, `class_note`,
`job_note`, `gather_note`), and `tests/sheet_words.rs` holds each to the row it describes. The sheet has four
pages. ATTRIBUTES: each of the six with the points she spent, her race's gift, what her gear adds, the total and
what it comes to ("+68% damage", "takes 45% less damage"). BONUSES: the eleven, each with its value under its cap.
SKILLS: her weapon ("CLEAVE: an arc of 110 degrees, 72 px long, 30 damage every 0.5 s, pushing back 12 px."), her
class's and her job's passives, and each skill at her class level with its rank and its cooldown as her COOLDOWN
leaves it ("Strikes every monster within 90 px for 104 damage. Ready every 6.8 s."). GATHERING: the three skills
(section 6, gathering) with what a node takes and gives at her level and with her gear. The trainer shows the same
sentence when the mouse rests on an attribute, a skill, the other choice of a slot or a job; an item's tooltip says
what each gem adds in that piece; a gem's says what it adds in a weapon, in armour and in a charm. The gear and
bonus totals on the sheet are the gateway's own (`Inventory.gear`, `Inventory.bonus`: what `sheet_of` gives a
field), not a sum made by the client.

**Races.** HUMAN +1 to all six, +5% class XP. ELF AGILITY +4, HASTE +3. DWARF VITALITY +4, ARMOUR +3, pushed half
as far. ORC POWER +5, VITALITY +2, +10% damage under 30% health. HALFLING LUCK +4, AGILITY +3 (13 Dec 2026: the
small folk, lucky and quick; the only race that favours LUCK).

**Class level** (kept for good): 1 to 60, the only level a hero has: Horde & Hearth is an MMO first, with the
survivor horde as its survival element. There is no field level and no field XP (removed 27 Nov 2026) and no
per-field deck (removed 13 Dec 2026, section 5). XP to the next level is a table; targets to tune with bots: level 10 after about 25 minutes of field play,
20 after 4 hours, 40 after 25 hours, 60 after 80 hours. Each level pays one stat point, and each class level the
field counts (its ceiling, the field's top level + 2) adds 2% damage (+118% at 60).

**Stat points in the field** (Curtis, 15 Dec 2026: spent any time she levels up, not only at a station). The hero
sheet (H) opens over the field as in town. A level's point is hers once the XP that reached it is banked (a waystone
or the gate: the same XP a fall would leave at her gravestone is not hers yet); the sheet says how many more a bank
would give. The gateway hands a spend to her copy of the field (`HostCmd::Spend`), which puts it in the next tick's
record; every copy and follower applies it before that tick's step (`Field::spend_points`: refused, the same way
everywhere, past `earned level - 1 - points spent`, where the earned level is the one her banked class XP reaches or
the one she entered with), so her stats and health follow at once and the next step tells it (`POINTS {hero, stat,
n}`, rank 31). The points go home in her flush (`Flush::points`, `OutingDelta::points`: moved from her unspent points
to her stats, never past them). Below the ceiling a point spent there counts whole; above it, the points share the
counted level's worth as before.

**Class XP from kills.** A kill pays its XP (by kind and level, x `FIELD_KILL_XP_PCT` of its field: THE TOWER 800%,
the rest 100%) x the hero's class XP percent (XP GAIN, SCHOLAR'S INK, a shrine's blessing) x her race's (HUMAN 105%) as class XP,
counted by the server as it is earned (event XP) and never lost. It is shared in full by every living hero within
200 px who is **active** (dealt damage or healed in the last 10 seconds; being hit does not count). The level gap
slopes it: a monster up to 2 levels below her class level pays in full, each level lower pays less on a straight
line, and one 8 or more below pays nothing; a monster above her pays 5% more a level, to +25%. A hero who has not
moved for a minute earns no class XP and no coin from kills: standing at an entrance while the weapon fires by
itself is not play (job F2).

## 3. Classes, skills and jobs

Everyone starts a NOVICE. At class level 10 the trainer in town offers the six classes after a short trial (a
solo vault of three minutes). Skill 1 comes with the class, skill 2 at 15. At 40 she chooses one of the class's two
**jobs**, which changes a passive and gives an ultimate. A skill's rank is `1 + (class level - its level) / 10`
(at most 5); each rank adds 15% to its damage, healing or length.

Attack shapes the core implements once: `arc` (a cone toward the nearest monster), `ring` (a circle on the hero),
`bolt` (flies to the nearest monster in reach, may pierce or burst, stops at walls), `drop` (a circle at a point in
reach, after a delay), `zone` (a circle on the ground that lasts and acts every 10 ticks; one pool of 2,048),
`dash` (the hero moves along a line, unhurt), `pull` (a circle on the hero whose monsters are struck and dragged
toward her, stopping 20 px short; a brute or a boss is only struck). Hero effects are timed rows: damage, attack
speed, move speed and damage taken in percent, unhurt, cannot fall. Monster effects are three small timers: stunned,
slowed, cursed. A weapon may slow what it strikes (the HALBERD).

| Class | Role | Health (level 1, +per level) | Weapon | Threat | Passive |
|---|---|---|---|---|---|
| NOVICE | none | 240, +24 | DIRK: arc 90 deg, 48 px, 14 damage, 12 ticks | 1.0 | none |
| KNIGHT | tank | 432, +43 | CLEAVE: arc 110 deg, 72 px, 30 damage, 10 ticks, pushes back 12 px | 2.0 | pushed half as far; takes 15% less damage from every blow (28 Dec 2026: the knight drawing a party's horde took twice anyone's damage) |
| MAGE | damage | 216, +22 | FIREBALL: bolt, reach 320 px, bursts 60 px for 40 damage, 16 ticks | 0.8 | skills ready 15% sooner |
| ARCHER | ranged | 240, +24 | LONGBOW: bolt, reach 400 px, 40 damage, pierces 4, 10 ticks | 0.8 | walks 8% faster |
| PRIEST | healer | 264, +26 | HOLY LIGHT: ring 96 px, 15 damage, 12 ticks; each attack also heals the most hurt ally within 160 px for 3% of her health | 0.7 | raises in half the time |
| PALADIN | tank and support | 360, +36 | SMITE: drop, reach 200 px, 60 px circle, 36 damage, 12 ticks, lands after 6 ticks | 1.6 | allies within 100 px take 8% less |
| HALBERDIER | line holder | 336, +34 | HALBERD: arc 50 deg, 110 px, 34 damage, 12 ticks, pushes back 20 px and slows what it strikes for 1 s | 1.4 | +15% damage to ELITES and CHAMPIONS |

Every class's first button does damage (job K1, 11 Dec 2026): the novice's WHIRL and SECOND WIND both at level 1; a
class's damage skill comes with it at 10 and its second skill at 15 (was 25, and a knight, priest or paladin had no
damage button until then).

| Class | Skill 1, with the class (cooldown) | Skill 2, level 15 (cooldown) |
|---|---|---|
| NOVICE | WHIRL, level 1: ring 90 px, 80 damage (8 s) | SECOND WIND, level 1: heals 40% (20 s) |
| KNIGHT | CHARGE: dash 200 px, 80 damage and 1 s stun along it (14 s) | PROVOKE: for 5 s monsters within 200 px come for him and he takes half damage (20 s) |
| MAGE | NOVA: ring 200 px, 160 damage (25 s) | METEOR: drop on the thickest cell within 400 px, 140 px, 400 damage, lands after 30 ticks (30 s) |
| ARCHER | VOLLEY: 12 arrows in a 120 degree fan, each as LONGBOW (15 s) | TUMBLE: dash 120 px along her movement, 60 damage along it, leaves a zone 60 px that slows 50% for 4 s (10 s) |
| PRIEST | CONSECRATE: zone 140 px for 8 s, allies in it regain 4% a second, monsters take 20 a second (25 s) | SANCTUARY: allies within 200 px heal 40%, the downed among them rise (40 s) |
| PALADIN | HAMMERFALL: ring 100 px, 120 damage, 1.5 s stun (18 s) | AEGIS: allies within 120 px take no damage for 3 s (45 s) |
| HALBERDIER | REAP: pull 130 px, 90 damage, drags every monster in it 60 px toward her (14 s) | STAKES: zone 110 px for 6 s, monsters in it are slowed and take 30 a second (22 s) |

Each class skill has a **second choice** (job K1 part two, 12 Dec 2026), at the same level. The trainer's SWAP
button trades a slot for it, free and back and forth; the hero takes it into her next field (`Progress::picks`,
bit 1 = slot 1, bit 2 = slot 2; gateway request CHOOSE SKILL 0x20). The novice has none.

| Class | Second choice for skill 1 (cooldown) | Second choice for skill 2 (cooldown) |
|---|---|---|
| KNIGHT | SWEEP: ring 110 px, 110 damage, short stun (12 s) | RALLY: allies within 140 px heal 20% (35 s) |
| MAGE | FIRESTORM: three drops on the thickest cell within 400 px, 100 px, 140 damage each (20 s) | FROST RING: ring 160 px, 40 damage, 0.7 s stun (20 s) |
| ARCHER | PIN: 5 arrows in a 30 degree fan, each as LONGBOW (6 s) | SNARE: the slowing zone of TUMBLE thrown up to 300 px (14 s) |
| PRIEST | HOLY BURST: ring 160 px, 90 damage (15 s) | PENANCE: curses monsters within 250 px for 8 s (30 s) |
| PALADIN | JUDGMENT: drop on the thickest cell within 260 px, 80 px, 200 damage (14 s) | HALLOWED GROUND: the zone of CONSECRATE (30 s) |
| HALBERDIER | IMPALE: drop on the thickest cell within 130 px, 44 px, 240 damage, lands after 5 ticks (10 s) | STAND FAST: allies within 140 px take 25% less for 6 s (30 s) |

| Job (class) | Role | Passive | Ultimate (cooldown) |
|---|---|---|---|
| WARDEN (knight) | tank | threat 2.6; PROVOKE also pulls monsters 40 px inward | RAMPART: zone 160 px for 8 s, allies in it take 40% less (90 s) |
| BERSERKER (knight) | damage | +1% damage per 2% health missing; threat 1.4 | BLOOD RAGE: 10 s of +60% attack speed, each kill heals 1% (90 s) |
| ARCHMAGE (mage) | damage | FIREBALL bursts a second time for half | CATACLYSM: five METEORS over 5 s on the five thickest cells within 500 px (120 s) |
| HEXER (mage) | support | cursed monsters take 15% more from everyone | PLAGUE: curses monsters within 300 px for 10 s; a cursed monster that dies curses those within 60 px (90 s) |
| RANGER (archer) | ranged | LONGBOW pierces 8; +10% move speed | HAIL: zone 300 px at the thickest cell within 400 px, 8 s, 60 a second (100 s) |
| SHARPSHOOTER (archer) | damage | reach +25%; +30% damage to ELITES, CHAMPIONS and bosses | DEADEYE: 8 s in which arrows pierce everything and deal double (90 s) |
| ORACLE (priest) | healer | her heals also shield for 2 s (unhurt) the ally under 30% health | BENEDICTION: allies within 300 px deal 25% more and attack 25% faster for 10 s (120 s) |
| INQUISITOR (priest) | damage | HOLY LIGHT damage x2, its healing halved | PYRE: zone 180 px for 10 s, 90 a second (90 s) |
| TEMPLAR (paladin) | tank | his aura's 8% becomes 14% and reaches 140 px | MARTYR: for 8 s allies within 200 px cannot fall below 1 health (120 s) |
| CRUSADER (paladin) | damage | +2% damage per ally within 100 px, at most 20% | CRUSADE: 10 s in which SMITE strikes three targets and he moves 30% faster (90 s) |
| SENTINEL (halberdier) | tank and control | threat 2.0; allies within 100 px take 6% less | HARVEST: pull 260 px, 200 damage and 1.5 s stun, drags every monster in it 200 px toward her (100 s) |
| HEADSMAN (halberdier) | damage | HALBERD damage x1.25; +25% more damage to ELITES and CHAMPIONS (40% in all) | BEHEAD: drop on the thickest cell within 140 px, 60 px, 1,200 damage, lands after 10 ticks (90 s) |

Damage dealt = weapon damage x (100 + 2 x POWER)% x (100 + 2 x (class level - 1))% x effects, doubled on a CRIT
CHANCE roll and raised by ELITE DAMAGE against an ELITE, CHAMPION or boss. Group effects (auras, BENEDICTION) do
not stack with themselves: the strongest counts.

**Threat.** Monsters follow one flow field toward the heroes (as in the crowd test). A hero's cell is seeded with a
head start of `(2.6 - threat) x 2` cells, so with a KNIGHT and a MAGE equally near, the horde bends to the knight.
Inside two cells a monster walks straight at the hero with the highest `threat / distance`.

## 4. Monsters

A monster is a row: kind, field, behaviour, and four numbers at level 1. Its `level` comes from the ring it is
born in (section 6): health x (100 + 18 x (level - 1))%; damage, XP and coin x (100 + 12 x (level - 1))%. The
tuning gate that keeps 60 levels honest: a hero of the monster's level, in gear of that level, kills a walker in
0.6 to 1.2 seconds, alone.

**Behaviours** (each implemented once):

| Behaviour | Rule |
|---|---|
| walker | follows the flow field; hits on contact |
| swarm | a walker born in clutches of 8 |
| runner | sprints at double speed for 1 s when within 160 px, then rests 2 s |
| brute | cannot be pushed, stunned or slowed |
| shielded | takes 30% less from the front |
| burster | on death bursts 40 px for double its damage, after 10 ticks |
| splitter | on death opens into 4 of a smaller kind (named in its row) |
| spitter | stops at 150 px and throws a slow bolt (90 px/s, lives 3 s) every 2 s |
| lobber | stops at 250 px and lobs a 50 px circle that lands after 1 s, every 3 s |
| leaper | when within 200 px, jumps over the front rank onto the hero with the lowest threat there, every 5 s |
| howler | monsters within 100 px move 20% faster (does not stack) |
| mender | every 2 s heals monsters within 100 px for 4% (does not stack; never bosses) |
| wailer | heroes within 80 px move 20% slower (does not stack) |
| drainer | heals itself for the damage it deals |

- Contact: a monster within 20 px of its hero hits every 10 ticks. Monster bolts and lobbed circles live in one
  pool of 4,096; when it is full a spitter or lobber walks instead.
- ELITE, 1 in 50: health x4, XP and coin x3, drawn larger. CHAMPION, 1 in 2,000 (heart ring 1 in 800): health x25,
  damage x2, XP x20, always an item roll for every credited hero, announced to heroes within 600 px. The death of an
  ELITE or a CHAMPION heals every hero who shares in the kill (section 2) for 10% of her health.
- Density. A field's target count = `min(cap, 400 + sum over heroes of ring weight)`, ring weight 12 at the edge,
  20 in the middle, 32 at the heart; cap 20,000 (50,000 proven). Monsters are born 400 to 700 px from a hero
  (250 to 450 in the dark), never on a wall or in a QUIET zone (6.1), and one that has had no hero within 64 cells
  is recycled. Births go round the heroes who are playing (12 Dec 2026): a hero who has not moved for a minute
  draws none while another hero in the field is active (the field's target is the same, so they come round the
  others); when every hero is idle they come round all of them.
- Routing. Monsters walk the flow field, which treats walls and quiet zones as closed and never cuts a corner. A
  monster steps only to a neighbouring cell that is no farther along the flow (a crowd in a corridor waits its turn
  instead of swaying back), it goes straight at a hero within two cells only when no wall stands on the line, and
  its centre keeps 8 px (its body) from every closed cell beside it, so a horde streams through a passage one cell
  wide and round its corners without rubbing into the walls. A monster that finds itself in a quiet zone walks
  straight out from its centre (at least 6 px a tick); hero pushes and pulls and splitters' children never put one
  in.

**Spells** (13 Dec 2026). Some kinds cast, on top of their behaviour; the kinds table names the spell, and "elites
cast" means only that kind's elites, champions and named rares do. Every spell warns before it strikes, so a
hero who looks can step out of it.

| Spell | Cast every | At a hero within | Warning | Strikes | Damage |
|---|---|---|---|---|---|
| acid | 5 s | 40 to 190 px | 24 ticks | within 26 px | 100% |
| bolt | 4 s | 50 to 210 px | 16 ticks | within 10 px | 160% |
| rune | 6 s | 260 px | 30 ticks | within 44 px | 220% |
| arrow | 3 s | 40 to 250 px | 14 ticks | within 9 px | 130% |
| volley | 4 s | 40 to 220 px | 18 ticks | within 9 px | 90% |
| axe | 3 s | 60 to 220 px | 22 ticks | within 16 px | 150% |
| bomb | 5 s | 50 to 200 px | 20 ticks | within 38 px | 200% |
| wisp | 6 s | 280 px | 20 ticks | within 9 px | 110% |
| fire | 5 s | 240 px | 22 ticks | within 13 px | 140% |
| shards | 4 s | 30 to 210 px | 20 ticks | within 8 px | 70% |
| poison | 4 s | 50 to 220 px | 18 ticks | within 9 px | 70% |

Damage is a share of the caster's contact damage, fixed when it casts. **Acid** is spat in an arc at where the
hero stands; where it lands it splashes, then lies 4 s as a pool that bites every 10 ticks for 35% of the splash.
**Bolt**: the caster stands still and aims a line through the hero for the warning, then looses a bolt along it
(220 px/s, 260 px far; it hits the first hero it meets and stops at a wall unless the field has high ground). No
wall may stand between them when it aims. The aim breaks if the caster dies, is stunned, or is pushed or pulled
more than 12 px off its spot: a blow can stop the cast. **Rune**: a circle is laid under the hero and erupts when
it has filled. A caster casts on its beat (when the tick plus its slot is a multiple of the spell's "every")
at the hero it is coming for, never from the field's random stream. No spell is begun at a hero within 20 ticks
of the last one cast at her, so at most one a second is thrown at her however large the horde; a field holds
2,048 spells at most; a caster with no room walks on. Nothing below level 4 casts (the outer ring
of THE FOOL'S ROAD, where a new hero learns to walk and strike), nor a boss, a monster held still (a sleeping
camp, a dormant rare) or one in a quiet zone. The class bots step out of a glob's landing spot, a pool and a
charging rune as they do out of a lobbed circle. The spells on their way are field state (`STATE_VERSION` 19):
the client draws every stage from it, and after a rune erupts or a bolt ends the spell stays a few ticks more
(8 and 5, no damage) so its end can be shown.

**The kinds** (speed px/s, health, damage, XP at level 1). THE TOWER's eight are drawn with the pictures Curtis has
made; every other kind has a flat stand-in until its picture arrives.

| Field | Kind | Behaviour | Speed | Health | Damage | XP |
|---|---|---|---|---|---|---|
| Fool's Road | plague rat | swarm | 55 | 18 | 3 | 1 |
| Fool's Road | carrion crow | runner | 70 | 22 | 4 | 1 |
| Fool's Road | scarecrow | walker | 40 | 45 | 6 | 2 |
| Fool's Road | bloated pilgrim | burster, casts acid | 30 | 60 | 6 | 3 |
| Fool's Road | penitent | spitter, elites cast bolt | 40 | 35 | 5 | 2 |
| Fool's Road | gravedigger | brute | 25 | 140 | 10 | 5 |
| Hanged Wood | hanged man | walker | 40 | 50 | 7 | 2 |
| Hanged Wood | noose spider | leaper | 60 | 30 | 6 | 2 |
| Hanged Wood | wood wolf | runner, clutches of 4 | 75 | 30 | 6 | 2 |
| Hanged Wood | wisp | burster | 65 | 15 | 8 | 1 |
| Hanged Wood | wood witch | lobber, elites cast rune | 35 | 40 | 9 | 3 |
| Hanged Wood | bark wight | shielded, casts acid | 35 | 90 | 8 | 4 |
| Hanged Wood | lumberer | brute, splitter into hanged men | 22 | 180 | 12 | 6 |
| Moon Marsh | drowned | walker | 45 | 55 | 7 | 2 |
| Moon Marsh | leech | swarm, drainer | 60 | 16 | 3 | 1 |
| Moon Marsh | eel knight | runner | 80 | 45 | 8 | 3 |
| Moon Marsh | marsh light | wailer, elites cast bolt | 50 | 30 | 4 | 2 |
| Moon Marsh | toadstone | lobber | 30 | 60 | 10 | 3 |
| Moon Marsh | bog hag | mender, elites cast rune | 35 | 70 | 6 | 4 |
| Moon Marsh | corpse barge | brute, splitter into drowned, casts acid | 20 | 220 | 12 | 7 |
| Hermit's Peaks | goat cultist | walker | 45 | 55 | 8 | 2 |
| Hermit's Peaks | flagellant | runner | 85 | 25 | 11 | 2 |
| Hermit's Peaks | rune carver | spitter, casts rune | 40 | 45 | 8 | 3 |
| Hermit's Peaks | cliff harpy | leaper | 70 | 35 | 8 | 3 |
| Hermit's Peaks | bone piper | howler | 40 | 60 | 5 | 4 |
| Hermit's Peaks | frost revenant | wailer, elites cast bolt | 40 | 80 | 8 | 4 |
| Hermit's Peaks | stone anchorite | brute, shielded | 20 | 240 | 13 | 7 |
| The Tower | shard | walker | 50 | 25 | 4 | 1 |
| The Tower | cinderling | swarm | 55 | 20 | 4 | 1 |
| The Tower | hound | runner | 70 | 30 | 6 | 2 |
| The Tower | bloat | burster, casts acid | 30 | 60 | 6 | 3 |
| The Tower | censor | spitter, casts bolt | 40 | 40 | 5 | 2 |
| The Tower | guard | shielded | 35 | 80 | 8 | 4 |
| The Tower | swords | walker, hits twice as often | 45 | 50 | 7 | 3 |
| The Tower | coffin | brute, splitter into cinderlings | 20 | 120 | 10 | 5 |
| World's Edge | ash legionary | shielded | 45 | 90 | 9 | 4 |
| World's Edge | pit hound | runner, clutches of 4 | 90 | 35 | 8 | 2 |
| World's Edge | hollow angel | leaper | 70 | 50 | 10 | 4 |
| World's Edge | void eye | spitter, casts bolt | 40 | 45 | 10 | 3 |
| World's Edge | blood priest | howler, mender, casts rune | 40 | 70 | 6 | 5 |
| World's Edge | flesh choir | wailer, drainer, elites cast acid | 35 | 110 | 8 | 5 |
| World's Edge | the unmade | brute, splitter into ash legionaries | 22 | 260 | 14 | 8 |

**The night kinds** are no part of a field's horde. Every so often a pack of them comes for each hero of their
field: werewolves hunt THE HANGED WOOD in pairs, ghosts haunt THE MOON MARSH three at a time, and one vampire at a
time stalks THE TOWER. THE FOOL'S ROAD, THE HERMIT'S PEAKS and THE WORLD'S EDGE have none.

| Field | Night kind | Behaviour | Speed | Health | Damage | XP | Pack | Every (s) |
|---|---|---|---|---|---|---|---|---|
| Hanged Wood | werewolf | runner, hits twice as often | 80 | 120 | 7 | 7 | 2 | 150 |
| Moon Marsh | ghost | wailer | 55 | 40 | 5 | 3 | 3 | 120 |
| The Tower | vampire | drainer, casts bolt | 50 | 150 | 11 | 9 | 1 | 150 |

- **Her beat.** Hero slot `q` is hunted on the ticks where `tick + 31 s x q` is a multiple of the kind's "every",
  so each hero is hunted once in that time and a party's packs do not all come at once. A hero who has stood idle
  a minute is not hunted, nor is one under half her health: the night hunts the strong. No pack is born while 2
  packs of its kind for every living hero are still alive.
- **Where.** As the horde is born: 400 to 700 px from the hero it comes for (250 to 450 px when she stands in the
  dark), out of every hero's screen, off walls; the pack stands as a clutch does. At most 40 places are tried (any
  way round her, any distance of that ring); with none found, no pack comes on that beat.
- **What they are.** Monsters like any other from then on: the level of the ground they were born on, their
  behaviours and the vampire's bolt as the table says, the flow to walk, recycled when left far behind, XP, coin
  and drops when they die. Never ELITE or CHAMPION, never a named rare, never called by a boss, never in a camp,
  a vault or a yard.
- **Over the horde.** They stand over the horde's target, as a camp's folk do: the horde is as large with them
  about. On a field already at its monster cap, as many of the horde standing out of every hero's sight give up
  their slots to the pack (as one left far behind does), so the night comes on a crowded field too and the field
  never holds more than its cap.
- **Their own draws.** Where a pack is born is a stateless draw from the field's seed, the tick and the hero's
  slot, never the field's stream, so a field with no night kind runs exactly as it did before them.
- **Their numbers.** They follow the 42 kinds of the table above (42 werewolf, 43 ghost, 44 vampire), so no kind's
  number has moved. A kind's monster card is its number for the 42; the night kinds' cards come after the eight
  bosses' (50, 51, 52), so no card has moved either (`economy.md`).

**The bands** (14 Dec 2026, Curtis: "More monster, more enemy projectile variety lets get some arrows in there")
come as the night kinds do, a band to a field (and since 15 Dec 2026 a second for the peaks and the marsh), each
with a role and a missile of its own. They follow the same
rules as the night kinds (her beat, where they are born, over the horde, their own draws, never ELITE or CHAMPION
by birth), with three more: a band is born only where the ground she stands on and the ground it is born on are of
its level or over it (so the outer ring of THE FOOL'S ROAD never sees one); one that keeps a distance stands still
while its hero is that near and shoots from there; and one that lies in wait is born ahead of the way she is going,
in the near half of the ring, and stands still until a hero is that near.

| Field | Band kind | Behaviour | Speed | Health | Damage | XP | Pack | Every (s) | Level | Keeps (px) | Waits (px) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Fool's Road | skeleton archer | walker, casts arrow | 40 | 40 | 6 | 3 | 3 | 75 | 5 | 170 | 0 |
| Hanged Wood | brigand | runner, casts volley | 55 | 50 | 7 | 4 | 3 | 90 | 0 | 150 | 230 |
| Moon Marsh | bog reaver | runner, casts axe | 60 | 80 | 9 | 5 | 2 | 80 | 0 | 0 | 0 |
| Hermit's Peaks | goblin sapper | swarm, clutches of 4, casts bomb | 55 | 26 | 5 | 2 | 2 | 85 | 0 | 0 | 0 |
| The Tower | lantern monk | walker, casts wisp | 35 | 80 | 6 | 6 | 1 | 90 | 0 | 200 | 0 |
| World's Edge | ash colossus | brute, shielded, casts fire | 22 | 360 | 15 | 12 | 1 | 120 | 0 | 0 | 0 |
| Hermit's Peaks | bone wraith | wailer, casts shards | 50 | 60 | 8 | 5 | 2 | 95 | 0 | 180 | 0 |
| Moon Marsh | plague doctor | walker, casts poison | 40 | 70 | 8 | 5 | 2 | 85 | 0 | 170 | 0 |

A pack of goblin sappers is two clutches of four. The missiles, each warned before it strikes:
- **Arrow**: the archer stands and draws along a line through the hero, then looses an arrow down it (330 px/s,
  320 px far); it hits the first hero it meets, and one that misses sticks in the ground (or a wall) a moment.
- **Volley**: a brigand draws the same way and looses 3 arrows 14 degrees apart (5 for an elite, champion or rare).
- **Axe**: thrown in an arc at where the hero stood, marked on the ground; it strikes within 16 px as it lands.
- **Bomb**: lobbed in an arc at a marked spot, where it lies 14 ticks with its fuse burning, then bursts within
  38 px.
- **Wisp**: a lantern monk calls two wisps in a ring, then sends them out to either side; each flies 80 px/s,
  turns at most 4 degrees a tick toward the hero it was sent at, passes through walls and fades after 6 s.
- **Fire**: an ash colossus raises a line of fire along the ground from itself through the hero, 300 px long,
  glowing for the warning; then it bursts point by point, 26 px apart, a point every 2 ticks, and stops at a
  wall.
- **Bone shards** (15 Dec 2026): a bone wraith raises shards of bone over its head, the fan they will fly marked on
  the ground, then flings 3 shards 18 degrees apart (5 for an elite, champion or rare), each 260 px/s, 240 px far;
  each breaks on a wall or on the first hero it meets.
- **Poison bolt** (15 Dec 2026): a plague doctor aims along a dripping line, then looses a slow green bolt (160 px/s,
  260 px far) that strikes the first hero it meets for 70% of the doctor's blow, and leaves her poisoned 3 s: bitten every
  10 ticks for 30% of the bolt's blow. A second bolt starts her poison over; it never stacks.
An archer, a brigand, a lantern monk, an ash colossus, a bone wraith and a plague doctor stand still while they
draw, call, raise the fire or the shards, or aim, and a blow that stuns them or moves them breaks it as it breaks an
aim. Their numbers are 45 to 52, after the night kinds; their monster cards come after the night kinds' (53 to 60).

## 5. No deck: where an outing's power comes from

Until 13 Dec 2026 a hero drew tarot cards during an outing (an opening draw, one for every ELITE, CHAMPION or boss
kill she shared in, one a shrine) and picked one of three; thirty cards, five copies each, gone when she left.
Curtis, 12 Dec 2026: "i think we should remove the per field card system as we are gravitating toward more full on
mmo with some survival aspects." It is removed whole: no deck on the saved hero, no draws, no picks, no pages to
learn, no input bits, no events, nothing on the HUD. What she is in a field is what she is in town:

- **Class levels** (section 2): 2% damage a level, a stat point a level, skill ranks.
- **Skills** (section 3). The MAGE's passive, which was "draws show four cards", is now "skills ready 15% sooner";
  the novice's SECOND WIND heals 40% every 20 seconds (was 30% every 30).
- **Gear** (section 9): its lines, and the gems in its sockets. What the cards did that the six attributes do not
  (double hits, life steal, larger attacks, shorter cooldowns, damage to ELITES, thorns, health regained, class XP)
  is now a gem's bonus (section 2), each with a cap.
- **A shrine's blessing** (section 6.1) for the two minutes after she touches one.
- **Staying alive.** The cards the bots took first were the ones that kept a hero on her feet (THE EMPRESS,
  TEMPERANCE, JUSTICE), and without them a party of a field's bottom level no longer held the Moon Marsh's middle
  ring (`rules_built.md`). Three plain rules stand in for them: every class has a fifth more health than it had
  (section 3), every hero regains 1% of her health a second whatever she wears (HEALTH REGEN adds to it), and the
  death of an ELITE or a CHAMPION heals every hero who shares in the kill for 10% of her health (section 4).

Stack kinds 4000 to 4099 were the deck's pages. Any still in a bag or a bank are OLD PAGES: they teach nothing and a
merchant buys them for 40 coin each.

## 6. The six fields

Each field is one map of 512 x 512 cells with three rings by distance from its heart (the centre): EDGE beyond
6,000 px, MIDDLE 2,500 to 6,000 px, HEART inside 2,500 px. A field's level range is spread evenly from its rim to
its centre. The gate from town is at the south edge. Seven WAYSTONES: three in the edge ring, three in the middle,
one on the heart's rim. Six WAR ALTAR sites in the middle ring. Sites are a table per field.

| Field | Levels | Ground | Terrain rule | Boss |
|---|---|---|---|---|
| THE FOOL'S ROAD | 1 to 10 | blighted farms, a plague road, a burnt chapel | open; hedges and ruins; heroes walk 10% faster on the road | THE HARVESTER |
| THE HANGED WOOD | 10 to 20 | black forest, gibbets | tree walls with paths 6 to 10 cells wide that funnel the horde | THE HANGING TREE |
| THE MOON MARSH | 20 to 30 | fog, drowned villages | mire slows heroes 30%, not monsters; dark: sight and births closer | MOTHER OF LEECHES |
| THE HERMIT'S PEAKS | 30 to 40 | snow, cliff monasteries | ridges with passes 6 cells wide; spitters hold the high side | THE GOAT PROPHET |
| THE TOWER | 40 to 50 | ruined halls, libraries | rooms and corridors, doors 6 cells wide | THE CHANDELIER and THE GHOSTWRITER, in turn |
| THE WORLD'S EDGE | 50 to 60 | ash, broken ground over a void | islands joined by bridges 8 cells wide; all terrain rules at once | THE UNMADE KING |

**Terrain** is one byte a cell: WALL (nobody passes, bolts stop), MIRE, ROAD, DARK, QUIET (6.1), TAME (6.7). Deep
WATER is a wall with the mire bit (it blocks like rock and is drawn as water). A field's map is made from its seed by a
generator per terrain rule, then checked: every site and quiet zone reachable from the gate, no passage under 6
cells, and ground nobody can reach from the gate is made wall, so every walkable cell is reachable. Every generator
lays blocking ground as well as its own rule, keeping 14 cells from the sites, in the field's own character: THE
FOOL'S ROAD field walls with gates between the farms, rock outcrops, copses and ponds (no mire); THE HANGED WOOD
thickets, black pools and fallen trunks that pinch its paths; THE MOON MARSH deep pools ringed with mire, with
causeways between, and reed thickets; THE HERMIT'S PEAKS crags and spurs off the ridges that make corridors; THE
TOWER pillars and rows of library shelves in its rooms; THE WORLD'S EDGE rock spires on its islands. Every wall run
has gaps of 6 to 9 cells: the tight passages between open ground. The flow field treats walls and quiet zones as
closed. The map is part of the field's state hash.

### 6.1 Quiet zones and shrines

Every field has QUIET zones, placed by its map generator from the seed (so every client agrees) and drawn on the map:
- the ENTRANCE, 10 cells round a point 6 cells north of the gate (the gate is inside it);
- 3 to 5 INTERMISSIONS, 8 cells in radius, spread evenly in depth from 6,400 px to 2,900 px from the heart; the
  first within 30 degrees of the line from the gate to the heart, each next within 30 degrees of the one before and
  within 70 of that line, at least 30 cells from the sites and from each other: a winding way from the gate inward;
- a WARD of 4 cells round every waystone, so banking is done on quiet ground.
Each zone is cleared of walls 6 cells beyond its edge, so monsters walk round it. Inside a zone nothing is born, no
monster walks in (its edge is a wall to monsters and to the flow field; a hero inside is not chased), no monster
strikes a hero inside it (contact, bolts, lobbed and bursting circles), and a monster found inside walks out.
The NEUTRAL RING is the zone and 3 cells past its edge (`NEUTRAL_RING`, `Terrain::neutral`; with the story wards
below, `Field::neutral_at` in the core's `ward.rs`). It holds for heroes and monsters alike (15 Dec 2026, Curtis:
"the neutral zones should be for monsters and players, and the neutral zones should go around all safe zones"):
- a hero there strikes nothing (weapon and skills) and regains no health of her own (the 1% a second every hero has,
  HEALTH REGEN from gear and gems); shrines, potions and SECOND WIND still heal there;
- a monster there strikes nothing: no contact, no bolt thrown, no leap, no spell begun;
- nobody there is struck: no hero's blow lands on a monster in it, no monster's blow, bolt, lobbed or bursting circle
  or spell lands on a hero in it, and a monster's bolt or arrow stops where it meets the ring;
- a hero there is not chased (the flow does not lead to her), and a monster in a ring with nobody to chase walks out
  of it, away from the zone, so a crowd never camps the ring waiting for her to step out. A monster chasing a hero
  past the ring may cross it on the way; it cannot strike while in it.
So the zone's edge cannot be worked from either side. Every kind of safe ground has the ring: the entrance (the
town's field gate), the intermissions and their shrines, the waystones' wards, the glades (each a quiet zone) and
the story wards (rules 6, story encounters). The client draws the ring's outer edge as a faint dashed circle. The
class bots walk out of neutral ground to fight (the delve goes in and out of the zones on its own).
The entrance and each intermission have a SHRINE at their centre. A hero up who comes within 28 px of one is
BLESSED (`touch_shrines` in the core's `quiet.rs`, event SHRINE): her health is made whole and for two minutes she
deals 10% more damage, takes 10% less and earns 10% more class XP (the effect SHRINE'S BLESSING; it does not stack
with itself). A shrine blesses again whenever the blessing has run out, so a rest in a quiet zone is always worth
the walk; standing on one keeps her blessed. Waystone wards have no shrine.

**Level ceiling.** In a field, a hero counts as at most its top level + 2: class level for stat points and skill
ranks, and gear above the ceiling scales down likewise, so a veteran helps without erasing the field.

### 6.2 Cursed chests

Five a field (12 Dec 2026, things to find): two in the edge ring, two in the middle, one in the heart, placed from
the seed on open ground 900 px from every site, quiet zone and other chest (the map and its hash are unchanged; a
chest with no room is left out). Press interact within 32 px of a shut chest to wake it: for 45 s a surge of
700 more monsters is in the density target and every other birth comes 300 to 520 px from the chest. When the curse
ends, every hero still up within 420 px opens it: coin (400 at level 1, grown like the tide's cache) and the
gateway rolls it as a tide cache of the field at the chest's level (`R_CURSED_CHEST`). Nobody near: it is lost.
Either way it rests 8 minutes, then can be woken again. Walking over a chest does nothing, so bots never wake one.
Events: `CHEST {index, state, hero}` (woke, opened, lost). The chests' states are field state (`STATE_VERSION` 7).

### 6.3 Named rares

One named rare a ring (edge, middle, heart) at a time (12 Dec 2026, things to find): the first 3 minutes after the
field opens, the next 10 minutes after one dies, born off every hero's screen on open ground of its ring. A monster
of the field's kinds, `RARE | CHAMPION`, 60 times its kind's health, 3 levels over the ground (at most 60), never
recycled, named from its kind and ring (`rare_name`, e.g. CINDERWICK THE WOOD WOLF). It stands dormant on its ground
until a hero comes within 450 px, then fights like any monster. Its death pays the heroes who shared in it a sure
chest (`R_NAMED_RARE`: coin 600 at level 1, grown like the tide's cache, and a tide-cache roll at its level) on top
of a champion's loot. None in a vault, the yard, or with births off. State: `Realm::rares`
(`STATE_VERSION` 8). The client writes its name, level and health over it and marks it on the field map.

### 6.4 Rites (public events)

A field's rite (12 Dec 2026, MMO public events): 4 minutes after the field opens, and 8 minutes after each one
ends, a circle of 300 px is posted on open, not quiet ground 600 to 1,300 px from a random hero (never in a vault
or the yard; posting needs births on). The first hero up inside it begins it, and the goal is set then: 150 kills,
75 more for each other hero inside, at most 600. For 90 s a surge of 900 more monsters is in the density target
and every other birth comes 340 to 560 px from the circle; every monster that dies inside the circle counts. At the
goal, every hero up within 460 px is paid its chest (`R_RITE`: coin 700 at level 1, grown like the tide's cache,
and a tide-cache roll at the circle's level). Out of time: it fails. Posted and nobody comes in 3 minutes: it
fades. Strangers near it share one count and each gets the chest, so fighting together pays. Events:
`RITE {state, kills, goal}` (posted, began, won, failed, faded). State: `Realm::rite` (`STATE_VERSION` 9). The
client draws thirteen candles round a seven-pointed sigil, fills the rim in gold as the kills come, shows the
count and time on the HUD inside its reach, points to a posted one within 2,000 px, and marks it on the map.

THE BESET LANTERN (28 Dec 2026, a public event to defend): 7 minutes after the field opens, and 13 minutes after
each one ends, pilgrims' lantern is set down on open ground 600 to 1,300 px from a random hero (the rite's spot
rules: no safe place or its neutral ring within 96 px, where nobody could fight). The first hero up within 120 px
lights it. Its health is set then from the heroes within 460 px (at most 12 counted), grown with the spot's level
like a monster's: 8,000 for one or two, then 100 / (100 + 40 x each hero past the second) of it (a skilled party
clears the waves before they reach the flame, so its flame burns faster); on ground below level 10 (novices, no skill
that strikes a crowd) 13,600 and 9,000 more for each other hero (there the field's own horde following them wears the
flame, and grows with the party). For 100 s three waves come 30 s apart, each from its own side (25 degrees of
spread, 380 to 540 px out, one level over the spot; its first an ELITE): 32 monsters and 44 more for each other hero,
at most 200 (below level 10: 27 and 14 more). Tuned 28 Dec with class bots at each field's band (`core/tests/
lantern_feel.rs`, run by hand): alone and in parties of 2 to 4 they hold most sieges with the flame brought to a
third to two thirds; two levels over their own, a party of four loses most. The last wave brings BROTHER MOTH, a penitent
CHAMPION two levels over the spot. Every monster up within 48 px of the flame (not a boss, not stunned) strikes it
on the contact cadence for its own blow. Brother Moth slain: he flees and the flame mends by a quarter of its
health. Burning at the end: it holds, and every hero up within 460 px is paid (`R_LANTERN`: coin 800 at level 1,
grown like the tide's cache, and a tide-cache roll), a feat told to the realm. Out at 0: lost, nobody is paid.
Never lit in 3 minutes: it goes dark. Events: `LANTERN {state, hp, wave}` (set down, lit, wave, Brother Moth,
held, lost, dark, Brother Moth fled). State: `Realm::lantern` (`STATE_VERSION` 26; the spot is kept after it ends,
for the event's place). The client draws an iron crook with prayer rags, the caged flame sized by its health and
guttering below a third, moths that gather as it fails, the strike ring going red, a health arc; Brother Moth's
cloud of moths, name and bar; his words in each field when he comes, when it holds and when it goes out (read
field after field they tell who he was: the abbey's lamp keeper, hanged for his light, who now puts lanterns out
for THE ARCHLICH); the lantern's health, wave and time on the HUD; a map mark; for 6 s after it ends, the flame
blazing out (held) or a cold cage smoking (lost). Dev: the bare server's and the dev gateway's `--lantern[=PX]`
set one down by the first hero (west below 0; walked out to the nearest ground a fight can be held on); pilots go
to a lantern within 2,500 px, light it and hold it, and class bots with objectives go to one within 1,400 px.

### 6.5 Camps

Four a field (12 Dec 2026, things to find): one in the edge ring, two in the middle, one in the heart, placed from
the seed after the chests, on open ground 900 px from every site, quiet zone, chest and other camp (not in the map's
hash). A camp stands 1 minute after the field opens, and 7 minutes after it is broken, but only while no hero is
within 900 px (it never rises in sight), and only with births on, never in a vault or the yard. It is a captain
(`ELITE | CHAMPION`) and 24 guards (4 of them elite) of the field's kinds, 2 levels over the ground, born 40 to 170
px round it, all flagged `CAMP` (never recycled; a sleeping camp's folk are added to the density target, so they
do not take the horde's place). Asleep, its folk are held still where they stand. A hero within 480 px wakes it:
the guards lose the flag and fight like any monster, and the captain fights while a hero is within 480 px of him.
The captain's death breaks the camp and pays the heroes who shared in it a chest (`R_CAMP`: coin 500 at level 1,
grown like the tide's cache, and a tide-cache roll at his level). Class bots keep 60 px outside a sleeping camp's
reach, as they leave chests shut. A camp draws from its own stream of numbers (tick, index, map), not the field's.
Events: `CAMP {index, state}` (stood, woke, broken). State: `Realm::camps` (`STATE_VERSION` 10). The client draws
hide tents, a bonfire, a war banner and a ring of stakes (cold ashes while it waits), CAPTAIN with his level and
health over the captain, an orange tent on the map, words when it wakes or breaks, and war drums when it wakes.

### 6.6 Gathering

Twelve nodes a field (12 Dec 2026, the first part of gathering): four ember veins, four seams of the field's own
material (PLAGUE LINEN, GALLOWS OAK, BOG IRON, RUNE SLATE, STAINED GLASS, ASH GLASS) and four patches of
nightshade, spread over the edge, middle and heart rings. They are placed from the seed after the camps, on open
ground 450 px from every site, quiet zone, chest, camp and other node (not in the map's hash), and draw nothing from
the field's numbers. An up hero holding interact within 40 px of a ready node works it: 3 s for a vein or a seam, 2 s
for nightshade. One hero a node; the first to start keeps it. Letting go, walking off or falling loses the work. When
the work is done she alone is paid (`R_GATHER`, `seals` = the node's kind) and the node is spent: a vein grows back in
2.5 minutes, a seam in 3, nightshade in 2. The gateway rolls it (`Source::Gather`): a vein gives 4 to 8 embers grown by
level like the tide's (and 1 in 25, with luck and GATHER LUCK, a gem of the quality its level drops, section 9); a
seam gives 2 of the field's material grown by level; nightshade gives a HEALING DRAUGHT (and 1 in 4, with luck and
GATHER LUCK, a second). All are kept at once. Embers feed the smith,
field materials the home's crafts. One gather in 5 (a field with births, not a vault or the yard) wakes a pack round
the node: 8 of the field's kinds, the first an elite, a level over the ground, born 110 to 220 px away, from the
node's own stream of numbers. Events: `GATHER {index, state, hero}` (begun, dropped, done, grown back, woke). State:
`Realm::nodes` (`STATE_VERSION` 11). The client draws a basalt boulder with glowing cracks, the field's own seam and
a nightshade tuft (dull or cut back while spent), a gold ring filling while one is worked, the HOLD F line with her
work under it, small squares on the map, the goods' name when gathered, and a pick's strike or a rustle as she
begins; SOMETHING WAKES and the curse's whisper when a pack wakes.

Gathering skills (12 Dec 2026): MINING (veins), HARVESTING (seams) and HERBLORE (nightshade), levels 1 to 99, kept on
the hero (store schema 6, `heroes.gather`), never per outing. Each node gathered gives its skill 20 XP plus the
node's level; level L needs 30 (L-1)^2 + 70 (L-1) XP (level 2 at 100, 10 at 3,060, 50 at 75,460, 99 at 294,980).
Each level past 1 adds 2% to the embers or material a node gives (level 99: three times as much), and herblore adds
a 1 in 200 a level chance of the second draught (of the times the 1 in 4 did not give one). The gateway rolls with the level she held before the work and
pushes `WResp::Skill{skill, level}` when one rises; the shell tells it in the field or in town and the sheet shows the
three levels. Each level past 1 also works a node 1% faster (`node_work`: a vein at level 50 in 2 s, at 99 in 1.5 s);
the gateway puts the three levels on the field sheet (`Sheet::gather`, `STATE_VERSION` 12). Still to come: tools.

Gathering stats (12 Dec 2026, "more non-combat skills with stats that support them"): three bonuses of section 2
are gathering's own, and gems in a charm give them (TOPAZ, EMERALD and AMBER, section 9). GATHER SPEED shortens the
work on any node (on top of her level's 1% a level; the core's `node_work_at`, the bonus on `Sheet::bonus`); GATHER
YIELD grows the embers or material after her level has grown them (and the life skills' ore, fish and essence, a
rest of a piece as the chance of one more) (level 51 with +50% yield: three times a node's
base); GATHER LUCK makes a vein's gem and nightshade's second draught likelier (+100% doubles the chance). Each has
its cap on the stat sheet, and the sheet's GATHERING page says what a node takes and gives with her gear on.
### 6.7 Peaceful places

Glades (13 Dec 2026, "more peaceful areas in nature, animals, water, fish, birds"): three a field. The first lies
1,150 to 1,800 px north of the gate (within 65 degrees of north), so a new hero meets one on her first walk; one
more lies in the edge ring and one in the middle ring; each 30 cells from every site, quiet zone and other glade and
24 from the rim. A glade is a QUIET zone of 10 cells with no shrine (all of 6.1 holds: nothing is born there, no
monster walks in or strikes a hero there) round a POND: deep water 3 cells round a point 4 cells north of its
middle, with a bay of 2 cells on the pond's north side, leaning west or east. Its ground and its water carry the
TAME bit (32, sheltered ground: the client draws it as a meadow and its water clear); its ground has no mire and no
dark. The pond's west and east shores are dry: a hero fishes there (6.9, docs/realm/life.md).

Glades are placed from the seed on a stream of their own (`glade.rs`), after the map is joined: a glade takes
ground of which 70% can be walked already (its first 600 tries), then ground whose middle can (200 more), then any
(100 more), and is joined to the gate in a repair round of its own. So the map round them is as its generator laid
it (as sites of the first round they drew its corridors to themselves and cut whole valleys of THE HANGED WOOD
off). The last pass, which walls off ground nobody can reach, now keeps deep water as water: it made every pool
rock, so no field had any water to draw. `Terrain::glades`; the map's hash changes (`STATE_VERSION` 16). A named
rare is dormant from the tick it is born (it was awake for its first tick).

The client (`field/field_glade.gd`, `field/glade_life.gd`) plants each glade from its place alone, the same on
every client: the field's own trees round the rim (open to the south), willows over the north bank, reeds, rocks,
bushes, a log and a stump, flowers and grass, lily pads. Fish show as shadows and leave rings where they rise; two
ducks drift; a heron stands in the bay; dragonflies dart over the water; butterflies and fireflies keep to the
meadow. Two hinds and a fawn graze and bolt from a hero within 104 px, rabbits from one within 62 px, and a flock
of small birds on the grass takes to a tree when she comes within 74 px and comes down when she has gone. The
creatures are each client's own (like the village's) and touch nothing. In a glade its own bed of sound plays
(leaves, lapping water, birdsong) in place of the field's; a glade greets her once an outing (A QUIET GLADE). The
dark ground props keep out of glades. The bare server's `--entry=glade[:K]` sets a bench hero down in one, and the
client's `--fake=still` keeps the scripted hero standing there, for screenshots.

### 6.8 The vale

The vale (13 Dec 2026, "a slow, easy beginner area near the first town"): THE FOOL'S ROAD's ground within 2,200 px
of its gate (not its vaults, not the duel yard). Its open cells are sheltered (TAME, no mire, no dark: drawn as a
meadow); monsters in it walk at 60% of their pace, and none is born there an ELITE or a CHAMPION (a camp's guards
and a woken node's pack too; a rare or a boss keeps its rank). It is laid on the finished map, so the map's hash
changes for the first field (`STATE_VERSION` 16). Four teaching stones stand from the entrance's shrine to the first glade
(`Terrain::vale_stones`, each on the nearest open cell): MOVING 3 cells east of the shrine, FIGHTING and THE
GRAVESTONE 35% and 68% of the way to the glade, GATHERING 3 cells south of its pond's west shore. Nothing in it
draws from the field's numbers. The bridge gives `world().vale` (gate, radius, then the stones); the client
(`field/field_vale.gd`) draws standing stones with a carved sign, says THE VALE when she walks in, and while she
stands within 70 px of a stone the HUD shows its lesson with her own keys.

### 6.9 Hearthcraft (the life skills)

Fishing, cooking, smelting, smithing and runecraft: docs/realm/life.md. Nothing is gained by leaving the game
running (Curtis, 15 Dec 2026): a gathering node is begun only by a new press of interact (a key held down works one
node and no more), a fish is landed only by striking its bite in time and playing its reel (life.md, Fishing), and a
player with no input for 30 minutes is logged out (section 7, Idle).

### 6.10 The stable: mounts and pets

Curtis, 15 Dec 2026: "increased walking for players by mount. add mounts with different rarities, and companion
pets with different rarities". The rows are `core/src/tables/beasts.rs` (MOUNTS, PETS); the riding is
`core/src/ride.rs`. Rarity comes from play only: nothing here is sold for money, and a mount is never more than speed.

| Mount | Rarity | Speed ridden | How it comes |
|---|---|---|---|
| PIT PONY | COMMON | +20% | the stable master, 5,000 coin |
| BAY PALFREY | UNCOMMON | +24% | an elite's or champion's kill, 1 in 800 |
| MARSH ELK | RARE | +28% | the bestiary: 2,000 kills in all |
| GREY WARG | EPIC | +32% | a boss's chest, 1 in 30 |
| BLACK DESTRIER | RELIC | +36% | a boss's chest, 1 in 80 |
| PALE STEED | PRISMATIC | +40% | a boss's chest (or a vault's), 1 in 500 |

Pets, cosmetic only (no perk, no pickup radius: a perk would make a rarer pet power): BARN CAT and MONGREL (COMMON,
the stable master, 1,500 coin each), RAVEN and MIRE TOAD (UNCOMMON, elites 1 in 600), FERRET (RARE, the bestiary at
500 kills), BARN OWL (EPIC, a boss's chest 1 in 25), BONE HOUND (RELIC, the bestiary at 5,000 kills), MARSH LIGHT
(PRISMATIC, a boss's chest 1 in 600).

Riding, the same in a field and in town, so that a mount speeds travel and not a fight:
- The ride button (X; input pick bits at 1 with the emote bit clear, `ride::IN_RIDE`) calls her chosen mount. It
  comes in `RIDE_SUMMON_TICKS` = 30 ticks (a second and a half) while she stands still; moving, a skill or a blow
  calls it off. In town the summon is `TOWN_SUMMON_STEPS` = 15 steps (the same time).
- In the saddle her walking speed has the mount's percent added (`mods`, a term of `move_pct` of its own; a
  separate debug walk multiplier stacks on it without either knowing). Her weapon neither charges nor fires.
- A skill pressed in the saddle gets her down and casts nothing that tick; X again gets her down.
- Any blow (`combat::hurt_hero`) throws her: on foot at once, and the mount stays away `RIDE_THROWN_TICKS` = 100
  ticks (5 s). So she rides between fights and fights on foot.
- The hero's `ride` word (state in the top two bits, ticks in the low 14) is in the state (STATE_VERSION 22); the
  sheet's `mount` and `pet` travel in the Join (`wire::put_sheet`).

Drops do not draw from `Field::rng`: the gateway rolls them on a stream of its own (`gateway/src/stable/mod.rs`
`STABLE_SALT` over the kill's `RollKey` and the server secret), elites' kills in `roll_kills`, boss and vault chests
in `reward`; bestiary milestones are checked after each kills flush. A beast is the account's (every hero of it may
choose it); each hero has her own choice of mount and pet (store schema 16).

### 6.7 Story encounters

Rare, short, written events that find one hero (13 Dec 2026, Curtis's playtest: "random story encounters"). Every
10 s each hero up out in a field (not on quiet ground, never in a vault or the yard, with births on) is found by a
tale one time in 60 (about one every ten minutes), if the field has a free one of its 4: it stands on open, not
quiet ground 260 to 480 px from her, 220 px from every chest, node, camp and other tale, and is marked for her on
the corner map and the big map (a flame). Unmet in 90 s it fades. She walks within 72 px and reads its three lines;
after 2 s, interact is the first choice; walking 300 px away (or 45 s passing, or falling) is the second. Each choice
ends its plain way, or one time in 3 its twist: a chest (`R_TALE`: coin 350 at level 1, grown like the tide's
cache, and a tide-cache roll at the tale's level), coin alone, a pack of 7 (an ELITE first, a level over the ground)
loosed round her, health made whole, a curse that takes a quarter of her unbanked coin, a lead to a second place
420 to 700 px on (found there: a chest, a pack or a trial, within 120 s), a trial (a pack loosed; still up within
700 px 25 s later, she is paid a chest), or blood (half her health for a chest). Walking away never looses a pack:
a hero who only wanders past is never punished by a fight. Nine tales (`core/src/tables/tales.rs`, the words the
client shows come from there): THE DYING PILGRIM, THE CURSED KNIGHT, THE LOST CHILD'S LANTERN, THE MERCHANT'S CART,
THE WELL OF WHISPERS, THE HANGED MAN, THE GRAVEDIGGER, THE SHRINE OF ASH, THE DESERTER. A tale draws from its own
stream (the field's seed, the tick, the hero; its roll is kept in the tale), never the field's, and its packs are
born after the spawn phase's target like a gathering node's. The chest is the gateway's to roll, as every chest:
the client only shows. Events: `TALE {hero, kind, state, outcome, x, y}` (found or led on, spoke, took, left,
reached, stood, faded). State: `Realm::tales` (`STATE_VERSION` 18, after the looks' 17). The client draws a candle on a stone (hers ringed,
others' dim), a card at the foot of the screen with the tale's name, lines and the two choices (the interact key's
name, and a bar that fills as she walks away), a STAND count in a trial, and what came of it for 7 s.

While she reads a tale (met, until her choice or her walking away) a STORY WARD stands round it: `TALE_WARD_PX`
(128 px) of safe ground with its neutral ring past it (15 Dec 2026, Curtis: "the story encounter got me killed").
No monster walks into the ward (one found inside is pushed out; one with nobody to chase leaves the ring too), and
the neutral ring's rules hold in it. It is no state of its own: it stands while the tale's state is met, so it ends
the tick she chooses, walks off or the tale times out; an ambush or a trial's pack comes after it is gone. The
client draws it as a warm disc and ring round the tale's candle, with the dashed neutral edge past it.

## 7. The haul, falling and rising

- **The haul** is what a hero carries and has not banked: coin and class XP (in the simulation) and common and
  uncommon items and materials (on the server). RARE and better items, gems, monster cards and keys go into her bag the
  moment they drop.
- **Banking.** Standing within 48 px of a waystone and holding interact for 3 seconds, unhurt, banks the whole
  haul (event BANK) and marks that waystone as hers: its class XP is hers for good, its coin, items and materials
  are in her bag. A second hold of 3 seconds returns her to town. Walking out of the gate also banks.
- **Downed.** At 0 health a hero is DOWNED for 15 seconds: she cannot act and monsters ignore her. An ally standing
  within 40 px for 2 seconds (a PRIEST 1 second), or SANCTUARY, raises her with 30% health and 2 seconds unhurt.
  With no ally in reach the raise built so far drains at twice the pace it was made (`RAISE_DRAIN`), so a raiser knocked
  out of reach for a moment keeps most of it (28 Dec 2026; it used to start again from nothing).
- **Fallen.** Not raised in time, she loses everything she carries (Curtis, 12 Dec 2026: "when you die you should
  lose all xp items and have it left at a timed gravestone"): the whole haul (coin, class XP, items, materials),
  the charges on her belt and everything in her bag, which holds what she banked at a waystone on this outing too.
  It lies at her GRAVESTONE where she fell. She wakes at her waystone, or the gate, with full health.
  What she wears, her bank, her house and her mail are never touched.
- **The gravestone** stands 15 minutes (`GRAVE_TICKS`) and is hers alone. Standing within 40 px of it and holding
  interact for 1 second (`GRAVE_PX`, `GRAVE_HOLD`; on her feet, without the BLOOD MARK's key) gives back all of it:
  the coin and the XP as unbanked as when she fell, the belt's charges, and the bag's things into her bag (her mail
  when the bag is full). When its time is up, what it held is gone for good. A hero has one stone: what she loses
  while it stands joins it where it stands, on the clock it has, so a second fall neither moves it nearer nor buys
  time. Its clock runs wherever she is (in town, in another field, offline); she takes it back only in the field
  it stands in, in any copy of it. No stone is raised in a vault or a duel.
- **Idle** (Curtis, 15 Dec 2026: "a 30 minute timeout for idle players"): a connection with no sign of a player
  for 30 minutes is logged out by the server (`gateway/src/life/idle.rs`), warned at 25 with a countdown. In town
  nothing is lost. In a field she is sent home by the server first, everything banked (a kick, Outing code 3), never
  the flee rule's gravestone: idling is not running from a fight, and one who stood half an hour in a field has
  already had every chance to fall there.
- **Fleeing** ("fleeing should make you lose all items/xp and die"). Leaving a field any way but the gate or a
  waystone (FLEE in the settings, QUIT GAME, a closed window, a lost connection) is dying where she stood: a gravestone there
  with all she carried, and nothing banked. A hero the server itself sends home (a stop, a kick, a closing vault) is
  banked whole. A hero who leaves a vault or a duel before its end loses what that run gave her (its haul and XP)
  and keeps her bag: no stone can stand there.
- **Potions** (belt of three slots, filled from the bag when entering; charges leave the bag as they are drunk):

| Potion | Effect | Charges carried | Rest between uses |
|---|---|---|---|
| HEALING DRAUGHT | restores 35% | 3 | 10 s |
| VEIL OF ASH | unhurt for 3 s | 2 | 30 s |
| WHETSTONE OIL | +20% damage for 30 s | 2 | 30 s |
| SCHOLAR'S INK | +50% class XP for 2 minutes | 1 | none |
| GAMBLER'S COIN | +20 luck for 2 minutes | 1 | none |
| PHOENIX ASH | not drunk: when she would be FALLEN she rises instead with 30% health | 1 | once an outing |

## 8. Tides, bosses and the world boss

- **The clock.** A tide begins every 30 minutes of a field's time and lasts 5. Everyone in the field and in town
  sees every field's countdown.
- **During a tide** the target count doubles (to the cap), monsters move 20% faster, and three WAR ALTARS light
  (three of the six sites, by the field's seed). An altar is HELD by hero-seconds within 150 px:
  `60 x max(1, heroes in the field / 20)` of them; monsters within 60 px strike it (health `8,000 x` the same
  factor x the field's level scale). The tide is WON when two altars are held before it ends and LOST otherwise.
- **Won:** every hero whose tide contribution passes the floor gets a TIDE CACHE (three item rolls starting at
  UNCOMMON, coin). **Lost:** the horde stays quick for 2 minutes.
- **The field boss** rises at the heart 30 seconds after every fourth tide (every two hours), announced in town
  ten minutes before. If that tide was won it rises with 20% less health; if lost it deals 20% more. Health
  `(40,000 + 6,000 x heroes within the heart when it rises, at most 600 counted) x` the field's level scale, fixed
  at that moment. After 8 minutes it leaves. Killed: every hero past the floor gets a BOSS CHEST (two item rolls
  starting at RARE, the card roll, a trophy roll, coin).
- **Boss attacks** are rows over shapes the core implements once, each drawn on the ground before it lands:
  `slam` (a ring round the boss, 130 to 135 px, drawn 2 s while the boss stands still, landing where it was cast:
  a hero at its feet who walks away within a moment gets out; 28 Dec 2026, they were 150 to 200 px in 1 to 1.5 s with
  the boss walking after her, and none could), `candles` (circles on random heroes in reach), `sweep` (a beam that turns), `lanes`
  (the boss rides a line across its ground), `call` (a clutch of a named kind), `mire` (zones that slow), `pull`
  (heroes within reach dragged inward), `wall` (a ring of fire that closes).
- **A boss that walks** goes straight at the nearest hero while no wall stands between them, else down the horde's
  flow field round the wall or pillar in the way (`core/src/boss_walk.rs`), and stops 40 px short of her.

| Boss | Field | Moves | Attacks |
|---|---|---|---|
| THE HARVESTER | Fool's Road | walks slowly | sweep 220 px; call 30 carrion crows; slam |
| THE HANGING TREE | Hanged Wood | rooted | pull 300 px then slam; candles (roots); call 20 hanged men |
| MOTHER OF LEECHES | Moon Marsh | walks slowly | mire; call 60 leeches; slam; she is a drainer |
| THE GOAT PROPHET | Hermit's Peaks | rooted | two sweeps turning opposite ways; candles (falling rock); call 12 goat cultists and a bone piper |
| THE CHANDELIER | The Tower | rooted | slam 135 px; candles 12 x 60 px; call 40 cinderlings |
| THE GHOSTWRITER | The Tower | lanes | lanes; candles (ink); wall |
| THE UNMADE KING | World's Edge | walks, lanes at half health | every attack above, two at a time under half health |
| DEATH, THE PALE RIDER (world boss) | any | lanes across the whole middle ring | lanes; call a tide's worth of the field's kinds; wall |

- **The world boss** rides every six hours in one field, chosen in turn and announced to the whole realm thirty
  minutes before. Its level is the field's top level; health ten times a field boss's; it stays 15 minutes. Its
  chest holds a RELIC roll for the hundred highest contributions and an EPIC roll for everyone past the floor.
- **Contribution** = damage dealt + healing done + half the damage taken, counted per hero per tide and per boss.
  The floor is 0.2% of a boss's health (for a tide: 40 x the heroes-in-field factor). Standing still earns nothing.

## 9. Loot (server only)

- **Credit.** For every kill the simulation names the credited heroes (the same set that shares the XP). The
  server gives each of them her own roll; nobody sees or takes another's drop.
- **Chance of an item roll** per credited kill: monster 1 in 400, ELITE 1 in 20, CHAMPION and bosses always; each
  point of luck adds 1%, relative. A hero gets at most 12 non-boss item rolls a minute.
- **Rarity** of a roll: COMMON 60%, UNCOMMON 30%, RARE 8.5%, EPIC 1.4%, RELIC 0.1%; a CHAMPION starts at UNCOMMON,
  a boss at RARE. PRISMATIC, the sixth, is never rolled here (below).
- **Gear**: six slots (WEAPON, HEAD, BODY, HANDS, FEET, CHARM). An item is a base, an item level (the monster's),
  a rarity and 1 to 4 lines (COMMON 1 ... EPIC and RELIC 4) drawn from the six attributes, each `1 + item level / 4`
  points x (rarity step 100%, 120%, 150%, 190%, 240%; PRISMATIC 300%). A hero wears
  gear up to her class level. The smith raises an item from +1 to +10 for EMBERS and coin, +3% to its lines a
  step; a failed step above +5 costs the materials, never the item.
- **Sockets** (12 Dec 2026, Curtis: "socket and gem system"; as Diablo 2 has them): an item drops with 0 to 4,
  rolled once and kept for good, by its slot, its item level and its rarity. A weapon and a body piece can have up
  to four, a helm, gloves, boots and a charm two; under item level 10 at most one, from 10 two, from 25 three, from
  40 four. Each socket the piece can have is open with a chance by rarity (COMMON 10%, UNCOMMON 20%, RARE 35%, EPIC
  50%, RELIC 65%), and a RARE or EPIC item has at least one, a RELIC at least two (where the piece can have that
  many). A socket holds a gem or a monster card. The jeweller sets one in for `10 x item level` coin and takes it
  out for `25 x item level` (it goes back to the bag; the store never destroys it).
- **Gems**: seven kinds in five qualities (CHIPPED, FLAWED, the plain gem, FLAWLESS, PERFECT). A gem adds by the
  piece it sits in, and a weapon, armour (helm, body, gloves, boots) and a charm each take something different
  from it (`core/src/tables/gems.rs`; the stat sheet of section 2 says what each number does):

  | Gem | In a weapon | In armour | In a charm |
  |---|---|---|---|
  | RUBY | POWER | THORNS | ELITE DAMAGE |
  | TOPAZ | HASTE | COOLDOWN | GATHER SPEED |
  | EMERALD | CRIT CHANCE | AGILITY | GATHER YIELD |
  | AMETHYST | AREA | VITALITY | XP GAIN |
  | SAPPHIRE | COOLDOWN | ARMOUR | HEALTH REGEN |
  | AMBER | ELITE DAMAGE | LUCK | GATHER LUCK |
  | SKULL | LIFE STEAL | HEALTH REGEN | THORNS |

  By quality, CHIPPED to PERFECT: an attribute 2, 4, 7, 10, 14 points; CRIT CHANCE and COOLDOWN 1, 2, 3, 4, 6%;
  LIFE STEAL 0.2, 0.3, 0.5, 0.7, 1.0%; AREA 2, 4, 6, 9, 12%; ELITE DAMAGE 3, 6, 10, 15, 20%; THORNS, GATHER YIELD
  and GATHER LUCK 5, 10, 15, 25, 40%; HEALTH REGEN 0.1, 0.2, 0.3, 0.4, 0.6%; XP GAIN 2, 3, 5, 7, 10%; GATHER
  SPEED 3, 6, 10, 15, 25%. A gem's quality asks for an item level: CHIPPED fits any piece, FLAWED item level 5,
  a plain gem 10, FLAWLESS 20, PERFECT 40 (a gem always fits gear of the level it dropped at). Gems drop from an
  ELITE 1 in 30, a CHAMPION 1 in 4, any other monster 1 in 2,500 and an ember vein 1 in 25, of a random kind:
  CHIPPED under level 15, FLAWED from 15, a plain gem from 30. A boss's chest holds one a quality better (a plain
  gem at most) and a hero's first kill of a boss adds one two qualities better (FLAWLESS at most). Nothing drops a
  PERFECT gem. Three gems of a kind and quality **combine** at the jeweller into one of the next, for 100, 400,
  1,500 and 6,000 coin: a PERFECT gem is 81 CHIPPED ones and 16,800 coin. The first six kinds are the old runes of
  the six attributes (store schema 10 keeps every rune a hero held as the gem of its attribute, grade for
  quality).
- **Monster cards**: one per kind (42, and the 3 night kinds) and one per boss, socketed in gear, each a small
  rule of its own (a table in `economy.md`). A card drops 1 in 20,000 kills of its kind, 1 in 200 from a CHAMPION and one roll in 100 from
  its boss: about one card in a hundred outings, as Curtis asked. A card adds the same in any piece.
- **Prismatic items** (12 Dec 2026, Curtis: ".001 percent prismatic drops with no guarantee of collection"): a
  rarity above RELIC. Every kill rolls one chance in 100,000 for each hero it credits, from a stream of its own
  (the kill's key and a salt; no other roll moves). Luck does not raise it, the 12-rolls-a-minute cap does not hold
  it back, and **nothing counts toward one**: no pity timer, no rising chance, no guarantee; a hero may play for
  years and never see hers (`loot/tests/drops.rs` rolls 30 million kills: one in 100,000, the same kills with 500
  luck and with the cap full, about a third of the waits between two longer than 100,000 kills and some over
  300,000). Only an account on reduced drops (a flagged account's share) sees fewer. Chests, caches,
  vaults and nodes never hold one. A PRISMATIC item is of the monster's level, of a random slot, has all six
  attributes at 300% of a COMMON line and every socket its slot and level allow (a weapon of item level 40: four).
  It is kept at once; the smith upgrades it like any item but will not reroll it (there is nothing to draw again).
  The hero gets the feat PRISMATIC for good (`feats`), and the whole realm is told in every town and field, in the
  prismatic colours: "VESPER FOUND A PRISMATIC GILDED STAFF IN THE TOWER". The client draws its name and its
  cell's edge turning through the whole colour wheel.
- **Old pages** (stack kinds 4000 to 4099) no longer drop: the per-field deck is gone (section 5). A boss's first
  kill now adds a gem to her chest instead.
- **Materials**: EMBERS from every field (the smith), a field's own material from its ELITES (furniture and
  trophies for houses), VAULT KEYS 1 in 150 from an ELITE of a field whose top level is 20 or more.
- **Coin**: a kill pays its XP in coin to each credited hero, x LUCK (3% a point).
- Every item has an id minted by the server; minting, moving, selling and destroying are ledger rows.

## 10. Vaults

A vault is the Four of Wands run for a party of up to eight, on the same core with a `Vault` row instead of a
field's: an arena of 2,048 px, 15 minutes, a timeline of what is born each minute, an act boss at minutes 5 and 10
and THE ARCHLICH at 15. Entering costs the party leader a VAULT KEY. Five vaults by level (20, 30, 40, 50, 60), each
with SEALS I to VIII: every seal adds 25% monster health and damage and one more reward roll. There are no waystones: the downed are raised or the party fails when all eight are
down. A win pays each hero a VAULT CHEST (rolls starting at RARE, the Archlich's card roll, a trophy roll); a loss
pays coin for the minutes survived. The class trial is a vault row for one hero: THE TRIAL WARDEN rises at minute 3 at the arena's heart, where she
arrived, with 3,000 health x the level 10 scale (7,860; 6,000 until 28 Dec 2026, which a KNIGHT could not wear down
before the run's end), and walks to her at 30 px a second (half her walk), slamming 110 px round it (`TRIAL_SLAM_PX`; 150 until 28 Dec 2026, more than its 2 s warning let a hero at its feet walk out of) and calling four swords (`TRIAL_SWORDS`; six until 28 Dec 2026, when the piled-up swords
dealt a quarter to a third of a trial's damage). It once
stood rooted on that first ground, so a hero who stepped away shot it down from out of its reach (fixed December 2026,
`core/tests/vaults.rs` `the_trial_warden_walks_from_the_heart_to_the_hero_and_fights_her`). A hero who leaves a vault before
its end (FLEE, a lost connection) loses what the run gave her so far; her bag is not touched and no gravestone is
raised (section 7).

### THE DESCENT (28 Dec 2026)

A roguelike vault reached from a field, with no key. In each field a crypt stair stands 130 px below the third
waystone (`DESCENT_STAIR_*`, `Field::descent_stair`); a hero who presses interact on it goes down into THE DESCENT,
vault row 6, and a party-mate who steps down after her joins the same one (the gateway keeps one per party). Ten
floors (`DESCENT_FLOORS`), each two levels deeper than the one above (`descent_level`: the hero's field level plus
2 per floor) and a deeper ground every second floor (`descent_field`):

- FIGHT, 45 s: the floor fills to 50 monsters + 32 per extra hero + 12 per floor deeper (`DESCENT_TARGET*`; 70 + 35
  until bots showed a lone hero could not clear floor 1).
- WARDEN: while it is up the floor's horde falls back to half its number (`DESCENT_WARDEN_HORDE_PCT`). A warden
  still standing after 2 minutes withers: it loses all its health over the next minute and crumbles, a kill shared as
  the heroes' contributions say (`DESCENT_WARDEN_TICKS`, `DESCENT_WITHER_TICKS`; a floor is never fought for ever:
  bots stood a whole night before THE REGENT on floor 8). A warden's calls stop
  once the floor holds its target and 60 more (`DESCENT_CALL_ROOM`; THE MOTHER OF LEECHES once filled a floor with
  1,500).
- The warden: it rises (THE HARVESTER on floor 1 ... THE ARCHLICH on floor 10, `DESCENT_WARDENS`) with
  1,500 health + 1,100 per extra hero at the floor's level scale (2,400 + 1,400 until bots at level 11 could not
  wear THE HARVESTER down in 2 minutes). Its death clears the floor: the rest of the floor's
  monsters crumble, every hero struck down on it rises with 40% health (`DESCENT_CLEARED_RISE_PCT`) and 220 coin
  x the floor number (at the floor's level) goes into the party's HOARD.
- REST, 30 s: three blessing stones stand north of the heart, each a different BOON (8 kinds: a crit, leech, area,
  cooldown, slayer, thorns, regeneration bonus, or a full mend); each hero takes one per rest by walking onto it.
  THE WAY UP stands 330 px south of the heart: interact there and she climbs out with the hoard plus a VAULT CHEST
  (rolls for the floors cleared). When the rest ends, the party goes one floor deeper.
- Floor 10's warden slain wins the run and pays like THE WAY UP.
- THE LAST CANDLE: the first time every hero is down at once, all rise with 60% health and every monster but the
  warden within 200 px of each is burned away (`DESCENT_CANDLE*`, once a descent). The next time, the run is lost:
  each is paid a quarter of the hoard (`DESCENT_LOSS_PCT`) and nothing else.

Cost to monster count: one floor's horde is at most 50 + 32 x (heroes - 1) + 12 x (floor - 1) monsters, 158 at floor
10 for a party of one, 254 for four, and a warden's calls add at most 60 more; the field the party left loses nothing. The run is saved with the realm
(`STATE_VERSION` 27): a restart mid-rest comes back to the same floor and stones.

## 11. Copies of a field

A field copy holds at most 1,000 heroes. The server opens a second copy when one passes 800, sends new arrivals
and whole parties to the emptier one, and when two copies of a field together hold under 500 it closes one at the
end of its tide: its heroes are moved, with their outing state, to the same ring of the other. Tide and boss clocks
are per field, not per copy, so every copy surges together.

## 12. Events (output of a tick, in order)

`SHRINE(hero, which)` (a shrine blessed her; ranks 1 and 2 were the deck's DRAW and PICK and are not used again),
`SKILL(hero, which)`, `POTION(hero, slot, left)`, `DOWN(hero)`, `RAISE(hero, by)`, `FALLEN(hero, coin lost, XP lost)`, `BANK(hero, coin, XP, waystone)`,
`LEAVE(hero)`, `KILL(kind, level, flags, x, y, credited heroes)`, `XP(hero, amount)` summed per tick, `TIDE(state)`,
`ALTAR(index, state)`, `BOSS(which, state, health)`, `REWARD(kind, heroes past the floor, their contributions)`,
`VAULT(state)`, `GRAVE(hero, taken back or lost, coin, XP)`. The server turns `KILL`, `BANK`, `FALLEN`, `GRAVE`,
`POTION` and `REWARD` into saved changes (class XP is saved when a BANK makes it hers, not as it is earned); clients
turn events into sound, text and effects.

## 13. Gates

- `realm/check.sh` green; a field's hash equal on 1, 2, 3 and 4 threads and on a lockstep follower for 2,000 ticks
  of 1,000 bot heroes of mixed classes and jobs using skills, potions and waystones, through a tide and a
  boss, in each of the six fields.
- State save and load mid-tide and mid-boss gives the same hash 200 ticks later.
- Budget on the 4-core box, 4 threads, 1,000 heroes and 20,000 monsters, rallied (`--rally=0.3`): mean tick at most
  12 ms, p99 at most 25 ms (the bare crowd test was 4.4 and 8.2); in a tide at the cap: mean at most 20 ms. Worst
  field (walls, spitters, zones) reported separately.
- Every table row has a unit test of its rule; every behaviour, attack shape and boss attack has a test; every
  event has a test that it fires once and only once.
- Bots: each class alone at the edge of The Fool's Road at class level 1 survives 10 minutes in 8 of 10 seeds; a
  party of knight, priest, archer, mage at a field's bottom level, in gear of that level, holds its middle ring in
  8 of 10, for all six fields; every job within 15% of its class's other job in a crowd of 100.

## 14. Players against players (built after the rest works)

Curtis, 21 Nov: "yes to pvp, but it is a second thought ... special servers, events, or ... a pvp mode that you
switch on for extra risks and rewards but cant switch off if youve attacked someone".

- **THE BLOOD MARK.** A hero of class level 20 or more takes the mark by holding interact at a waystone for 5
  seconds; it is part of her outing state (`marked`) and shows on her to everyone. Marked heroes' attacks and
  skills also strike other marked heroes, for 40% of their damage to monsters; group effects, heals and raises
  between marked and unmarked heroes work as usual, except that an unmarked hero cannot heal, shield or raise a
  marked hero who struck a hero in the last 60 seconds.
- **Reward:** +25% coin and +15 luck while marked. **Risk:** a marked hero downed by a hero's blow and not raised
  is FALLEN as usual, and her haul's coin, items and materials go to the hero who downed her instead of her
  gravestone (bound items never). Her class XP, her belt's charges and her bag lie at her gravestone as in any fall.
- **No way back at once:** after striking a hero she cannot put the mark down (interact at a waystone) until ten
  minutes have passed without striking one. Leaving the field does not clear the wait.
- **Safe ground:** within 300 px of a waystone or the gate, and in town, no hero can be struck by a hero.
- The level ceiling of section 6 applies, so a field's fights are near its level.
- **Events:** during a tide two guilds that declared for a field fight for its altars (held time counts per
  guild; their members are marked against each other only, for the tide); duels in the town's training yard.
- **Marked realms:** a realm flag marks everyone past level 20 for good. Same rules.
- State from the first day: `marked` and the last-struck tick are in the outing state and the hash, so adding the
  fights later changes no saved format.
