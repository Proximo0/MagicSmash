# Horde & Hearth: the economy, part 1 (job L1: loot on the server)

Built in `realm/loot` (crate `realm-loot`, depends on `realm-core` for kinds and fields and on `realm-store` for every
write). Contract: rules.md sections 4, 5 and 9; store.md. Part 2 (merchants, trade, the market, mail; job E1) is
written by its job. Every number below is a constant in `realm/loot/src/tables.rs` (cards and bosses in
`cards.rs`). The tables in this file are printed by `cargo run --release -p realm-loot --example tables`; the
measured rates by `--example million`.

## How a drop happens

1. The field host reads a `KILL` event (or a `REWARD`) and, for each credited hero, calls
   `roll(secret, &RollKey, &Credit, &Source, &mut RollGate)`. `RollKey` = the field's seed, the tick, the event's
   index in that tick and the hero's slot; `secret` is a server-only number, so a client cannot predict a drop and a
   replay of the same field with the same secret gives the same drops. Each hero rolls alone (law 3).
2. The result is a list of `Found { what, kept, reason }`. `Haul::take` keeps the ones with `kept == false`
   (COMMON and UNCOMMON items, EMBERS and field materials, in the haul until banked, half lost to a fall with
   `Haul::fall`, banked with `Haul::into_delta` into `apply_outing` which mints them as `haul`). The rest
   (`kept == true`: RARE and better, cards, gems, keys, every cache and chest) go to `deliver`, which writes
   them to the store at once as the server: one transaction, a request id per part (`sub_id`), overflow into the
   hero's mail when the bag is full, and a repeated call repeats nothing.
3. The store gives every item an origin (account, hero) and a `MINT` ledger row; every stack credit is a `CREDIT`
   row with `minted = true`. This crate has no other way to make value. Tests: `tests/store.rs`
   (`nothing_mints_without_a_ledger_row_and_an_origin`).

## Rates (the contract, and a million kills)

| Roll | Contract (rules 9) | Built |
|---|---|---|
| item roll, monster | 1 in 400 | 1 in 400 |
| item roll, ELITE | 1 in 20 | 1 in 20 |
| item roll, CHAMPION | always, from UNCOMMON | always, from UNCOMMON |
| luck | each point +1%, relative | chance x (100 + luck)%; luck is given by the caller (FORTUNE points, GAMBLER'S COIN +20) |
| cap | 12 non-boss item rolls a minute | `RollGate`: the 12th-last roll must be 1,200 ticks old; only a roll that hit uses a place |
| rarity | 60 / 30 / 8.5 / 1.4 / 0.1 % | the same, in thousandths; a floor cuts the lower tiers and renormalises. PRISMATIC is never drawn here |
| lines | 1, 2, 3, 4, 4; PRISMATIC all six | the same, different attributes; each `1 + level / 4` points x 100/120/150/190/240/300% |
| sockets | 0 to 4 by slot, item level and rarity | `roll_sockets`, below |
| monster card | 1 in 20,000 of its kind; CHAMPION 1 in 200; boss 1 in 100 | the same, no luck |
| gem | ELITE 1 in 30; CHAMPION 1 in 4; any other monster 1 in 2,500; an ember vein 1 in 25 | the same, of a random kind out of seven; CHIPPED under level 15, FLAWED from 15, plain from 30; no luck (a vein's reads GATHER LUCK) |
| prismatic item | 1 in 100,000 kills, no guarantee | `roll::prismatic`: a stream of its own, per kill per credited hero; no luck, no cap, no memory |
| page | none since 13 Dec 2026 (the per-field deck is gone, rules section 5) | no roll; a boss's first kill adds a gem two qualities better instead |
| vault key | ELITE 1 in 150, field top level 20+ | the same (fields 2 to 6 of the table: HANGED WOOD to WORLD'S EDGE) |
| EMBERS | "from every field" | below |
| field material | ELITES | ELITE 1 in 2, one piece (x level scale) |

Measured over 1,000,000 kills (`tests/drops.rs::a_million_kills_match_the_contract`, every rate within 5 sigma;
one run of `--example million` with a seed of its own):

| tier | kills | items | embers | gems | keys | cards | field material |
|---|---|---|---|---|---|---|---|
| monster | 979,562 | 2,442 (1 in 401) | 122,822 (1 in 8) | 377 (1 in 2,598) | 0 | 47 (1 in 20,842) | 0 |
| ELITE | 19,954 | 964 (1 in 21) | 19,954 (every one) | 662 (1 in 30) | 112 (1 in 178 over all fields; 1 in 150 where they drop) | 1 | 9,909 (1 in 2) |
| CHAMPION | 484 | 484 (every one) | 484 | 128 (1 in 4) | 0 | 3 (1 in 161) | 484 |

Items by rarity in that run: 2,080 / 1,337 / 398 / 66 / 1 (COMMON to RELIC) and 8 PRISMATIC (counted in the items
above; 10 were due). Sockets on those items, mean by rarity over every slot and level: 0.22, 0.39, 1.15, 1.48,
2.00 and 2.12 (a PRISMATIC item has every socket its slot and level allow). The 1,167 gems by kind, CHIPPED /
FLAWED / plain: RUBY 46 / 27 / 91, TOPAZ 39 / 31 / 81, EMERALD 40 / 43 / 90, AMETHYST 43 / 41 / 100, SAPPHIRE
38 / 49 / 77, AMBER 34 / 39 / 82, SKULL 33 / 41 / 102; no kill gave a FLAWLESS or a PERFECT one. Half are plain
because half the fields' levels are 30 and over. The prismatic roll alone, over 100 million kills: 1,051 (1 in
95,147), and the longest wait between two was 503,433 kills.

Other tests: 4,000,000 rarity draws (each share within 5 sigma, and from UNCOMMON up for a champion); every one of
the 45 kinds gets its own card at 1 in 20,000 over 300,000 kills each and never another's, and the 13.5 million
together are within 5 sigma; a champion's card 1 in 200 and a boss's 1 in 100 over 400,000 rolls each; luck 25, luck 100 and a 40%
account all scale an item roll as specified; the cap gives 24 items in two minutes of a champion a tick; a replay
gives equal drops and another secret does not; gems of every kind at each tier's rate and of the quality their
level gives; sockets within each slot's, level's and rarity's bounds; the prismatic roll over 30 million kills
(one in 100,000, the same kills with 500 luck and with the cap full, a 40% account sees 40% of them, a third of the
waits longer than 100,000 kills).

**Cards "about one in a hundred outings".** A kill gives its kind's card 1 in 20,000, so a hero who gets K credited
kills in an outing meets a card in about K / 20,000 of outings: 1% at K = 200. R1's lone kiting bot makes 124 to 172
kills in 10 minutes, so a solo outing is 0.6% to 0.9%, and a rally of 100 heroes (each credited on the same kills)
more. Ultra-rare, as Curtis asked; the number to move is `CARD_KIND_ONE_IN`.

## Gear

- Six slots; a base id is `slot x 100 + tier x 10 + variant`: the tier is the field the monster lives in (six
  tiers of name: PILGRIM'S, HANGED, BOG, HERMIT'S, GILDED, ASHEN) and the variants are weapon (DIRK, CLEAVER,
  STAFF, LONGBOW, CENSER, MACE: the six classes' own), cowl/helm/crown, robe/mail/coat, gloves/gauntlets/wraps,
  boots/greaves/sandals, talisman/ring/amulet. Slots and variants are drawn evenly. Item level is the monster's
  level (the store allows 1 to 60). The contract's "tiers 1 to 5" are read as the five rarities a roll can draw;
  PRISMATIC (rarity 5) is the sixth and has a roll of its own (below).
- Line points of a fresh item by level and rarity: COMMON 1+L/4 (1, 3, 6, 8, 11, 13, 16 at levels 1, 10, 20 ... 60),
  UNCOMMON 1, 3, 7, 9, 13, 15, 19; RARE 1, 4, 9, 12, 16, 19, 24; EPIC 1, 5, 11, 15, 20, 24, 30; RELIC 2, 7, 14, 19,
  26, 31, 38; PRISMATIC 3, 9, 18, 24, 33, 39, 48 on each of its six lines. This is the same `1 + level / 4` the
  core's bench sheet assumes (a test pins them equal); R1's open question 5 (bench = six UNCOMMON items of the
  hero's level) therefore reads: UNCOMMON is 30% of rolls, so the bench is better than the average dropped item; B1
  should weigh that.
- `plus` (+1 to +10, from the smith) adds 3% to each line a step. The stored lines never change; `item_hundredths`
  and `gear_stats` (the `Sheet.gear` array) multiply by `(100 + 3 x plus)%` and sum in hundredths over the worn items,
  and rounding is done once at the end, so +3% on a 1-point line is not lost.
- **Sockets** (`roll_sockets`, drawn after the lines so an item's lines are what they were before sockets grew). A
  slot and an item level give the most a piece can have; each of those is open with a chance by rarity, and a
  rarity has a floor (never above what the piece can have):

  | item level | WEAPON, BODY | HEAD, HANDS, FEET, CHARM |
  |---|---|---|
  | 1+ | 1 | 1 |
  | 10+ | 2 | 2 |
  | 25+ | 3 | 2 |
  | 40+ | 4 | 2 |

  | rarity | each socket open | at least | mean on a level 40 weapon |
  |---|---|---|---|
  | COMMON | 10% | 0 | 0.40 |
  | UNCOMMON | 20% | 0 | 0.80 |
  | RARE | 35% | 1 | 1.58 |
  | EPIC | 50% | 1 | 2.06 |
  | RELIC | 65% | 2 | 2.74 |
  | PRISMATIC | 100% | 4 | 4.00 |

  A socket holds a gem or a monster card (below). An item made before schema 10 keeps the sockets it had (none,
  one or two).

## Gems (7 kinds x 5 qualities)

Stack kind `gem(kind, quality)` = `2000 + kind x 10 + quality`, kinds 0 to 6 and qualities 1 to 5. The table is the
core's (`realm/core/src/tables/gems.rs`), so the sheet, the gateway and the client read one set of numbers. A gem
adds by the piece it sits in: a weapon, armour (head, body, hands, feet) and a charm each take something else from
it. CHIPPED / FLAWED / plain / FLAWLESS / PERFECT:

| gem | in a weapon | in armour | in a charm |
|---|---|---|---|
| RUBY | POWER 2 / 4 / 7 / 10 / 14 | THORNS 5 / 10 / 15 / 25 / 40 | ELITE DAMAGE 3 / 6 / 10 / 15 / 20 |
| TOPAZ | HASTE 2 / 4 / 7 / 10 / 14 | COOLDOWN 1 / 2 / 3 / 4 / 6 | GATHER SPEED 3 / 6 / 10 / 15 / 25 |
| EMERALD | CRIT CHANCE 1 / 2 / 3 / 4 / 6 | AGILITY 2 / 4 / 7 / 10 / 14 | GATHER YIELD 5 / 10 / 15 / 25 / 40 |
| AMETHYST | AREA 2 / 4 / 6 / 9 / 12 | VITALITY 2 / 4 / 7 / 10 / 14 | XP GAIN 2 / 3 / 5 / 7 / 10 |
| SAPPHIRE | COOLDOWN 1 / 2 / 3 / 4 / 6 | ARMOUR 2 / 4 / 7 / 10 / 14 | HEALTH REGEN 1 / 2 / 3 / 4 / 6 |
| AMBER | ELITE DAMAGE 3 / 6 / 10 / 15 / 20 | LUCK 2 / 4 / 7 / 10 / 14 | GATHER LUCK 5 / 10 / 15 / 25 / 40 |
| SKULL | LIFE STEAL 2 / 3 / 5 / 7 / 10 | HEALTH REGEN 1 / 2 / 3 / 4 / 6 | THORNS 5 / 10 / 15 / 25 / 40 |

Attributes are points; the rest are percent, LIFE STEAL and HEALTH REGEN in tenths of a percent (a PERFECT SKULL
in a weapon is 1% LIFE STEAL). Every bonus has a cap on the sheet (rules section 2), so four PERFECT gems of one
kind do not run away: four PERFECT EMERALDS in a weapon are 24% CRIT CHANCE of a cap of 50.

| quality | fits item level | combine three of the one below | a merchant pays |
|---|---|---|---|
| CHIPPED | 1+ | | 20 |
| FLAWED | 5+ | 100 coin | 80 |
| (plain) | 10+ | 400 coin | 300 |
| FLAWLESS | 20+ | 1,500 coin | 1,200 |
| PERFECT | 40+ | 6,000 coin | 5,000 |

- A gem fits gear of the level it dropped at: CHIPPED drops under level 15 and fits anything, FLAWED from 15
  (fits 5), plain from 30 (fits 10). `GEM_ITEM_LEVEL` is there so a PERFECT gem cannot be handed down to a new
  hero's first dirk.
- Nothing drops a FLAWLESS gem but a hero's first kill of a boss of level 30 or more, and nothing drops a PERFECT
  one: three of a kind and quality **combine** into one of the next at the jeweller. A PERFECT gem is 81 CHIPPED
  ones (or 9 plain) and 16,800 coin in all (27 x 100 + 9 x 400 + 3 x 1,500 + 6,000). At 1 gem in 30 ELITES and
  1 in 2,500 monsters, with a seventh of them her kind, a PERFECT gem of one kind out of her own drops alone is
  months of play; the market and the merchant's price are what move gems between heroes.
- A merchant's price is under a third of the next combine's inputs, so buying low and combining never makes coin.
- The first six kinds were the six runes (store schema 10 turns a rune of grade I, II or III into its attribute's
  gem, CHIPPED, FLAWED or plain; a rune in a weapon gave the attribute the gem gives there).

## Monster cards (42 kinds, 8 bosses, the 3 night kinds and the 8 bands)

One card per kind and per boss; stack kind `card(id)` with id 0 to 41 for the kinds in the order of the monster
table, 42 to 49 for the bosses, 50 to 52 for the night kinds (werewolf, ghost, vampire) and 53 to 60 for the bands
(14 Dec 2026: skeleton archer, brigand, bog reaver, goblin sapper, lantern monk, ash colossus; 15 Dec 2026: bone
wraith, plague doctor; `kind_card` in loot `cards.rs`). A card's number never moves: the night kinds follow the 42 in the kinds table (kinds 42 to 44), and
their cards follow the bosses', so no card a hero holds changed when they came. A socketed card gives points of one stat, like one more line, and has a percent
against its own kind that the core does not read yet (R2/B1: damage to it, damage from it).
- Kind: the stat is the kind's first behaviour in this order: HOWLER fortune; MENDER, DRAINER, BRUTE vigor; SHIELDED,
  WAILER ward; SPITTER, LOBBER focus; LEAPER, RUNNER, SWARM swift; BURSTER, WALKER might. Points `3 + 2 x field`
  (3 to 13, a level-30 line is 8 to 15); own-kind percent 10.
- Boss: points `16 + 4 x field` (16 to 36), own-kind percent 15; stats might, vigor, vigor, ward, focus, swift, might,
  fortune for the eight in table order.

| card | name | stat | points |
|---|---|---|---|
| 0 to 5 | FOOL'S ROAD kinds | swift, swift, might, might, focus, vigor | 3 |
| 6 to 12 | HANGED WOOD kinds | might, swift, swift, might, focus, ward, vigor | 5 |
| 13 to 19 | MOON MARSH kinds | might, vigor, swift, ward, focus, vigor, vigor | 7 |
| 20 to 26 | HERMIT'S PEAKS kinds | might, swift, focus, swift, fortune, ward, vigor | 9 |
| 27 to 34 | TOWER kinds | might, swift, swift, might, focus, ward, might, vigor | 11 |
| 35 to 41 | WORLD'S EDGE kinds | ward, swift, swift, focus, fortune, vigor, vigor | 13 |
| 50 | WEREWOLF (Hanged Wood) | swift | 5 |
| 51 | GHOST (Moon Marsh) | ward | 7 |
| 52 | VAMPIRE (Tower) | vigor | 11 |
| 53 | SKELETON ARCHER (Fool's Road) | might | 3 |
| 54 | BRIGAND (Hanged Wood) | swift | 5 |
| 55 | BOG REAVER (Moon Marsh) | swift | 7 |
| 56 | GOBLIN SAPPER (Hermit's Peaks) | swift | 9 |
| 57 | LANTERN MONK (Tower) | might | 11 |
| 58 | ASH COLOSSUS (World's Edge) | vigor | 13 |
| 59 | BONE WRAITH (Hermit's Peaks) | ward | 9 |
| 60 | PLAGUE DOCTOR (Moon Marsh) | might | 7 |
| 42 THE HARVESTER | might | | 16 |
| 43 THE HANGING TREE | vigor | | 20 |
| 44 MOTHER OF LEECHES | vigor | | 24 |
| 45 THE GOAT PROPHET | ward | | 28 |
| 46 THE CHANDELIER | focus | | 32 |
| 47 THE GHOSTWRITER | swift | | 32 |
| 48 THE UNMADE KING | might | | 36 |
| 49 DEATH, THE PALE RIDER | fortune | | 36 |

(The full per-card list, with names, is the first table of `--example tables`.) A card's points are about one
extra line from its own field and a good part of a second from a boss, so a card is a sidegrade at its field's level
and strong below it; a boss's is a line and a half at the field's top.

## Bosses, caches and chests

The core has no boss table yet (R2). This crate holds the tier list in `cards.rs` (`BOSSES`, 0 to 7 in the contract's
order, 7 the world boss) ; when R2's table exists, the index must be the same.

| Source | Contents |
|---|---|
| TIDE CACHE | 3 item rolls from UNCOMMON; 10 to 20 EMBERS; 3 field material; coin `60 x power%` (`100 + 12 x (level - 1)`) |
| BOSS CHEST | 2 item rolls from RARE; the boss's card 1 in 100; one gem a quality better than the level drops (a plain gem at most); the trophy (`material(10 + boss)`) 1 in 4; a second gem two qualities better (FLAWLESS at most) on the hero's first kill of that boss; 30 to 50 EMBERS; 10 field material; coin `400 x power%` |
| WORLD CHEST | one RELIC item (top 100 contributions) or one EPIC or better (everyone past the floor); DEATH's card 1 in 100; trophy 1 in 4; 100 to 150 EMBERS; coin `4,000 x power%` |

Until 13 Dec 2026 each boss's first kill gave a page of the per-field deck. The deck is gone; an old page (stack
kinds 4000 to 4099) left in a bag is bought by any merchant for 40 coin (`PAGE_SELL`).
Chest and cache items are kept at once (they are not in the haul), at the level given by the caller. EMBERS and field
materials from a chest or cache scale with level like a kill's. No chest, cache, vault or node ever holds a
PRISMATIC item: only a kill rolls one.

## Prismatic items (rarity 5; Curtis, 12 Dec 2026: ".001 percent prismatic drops with no guarantee of collection")

- **The roll** (`roll::prismatic`): every kill, for each hero it credits, one chance in `PRISMATIC_ONE_IN` =
  100,000, from a stream of its own (`roll_seed(secret, key, PRISMATIC_SALT)`), so adding it moved no other drop
  and a replay gives the same finds. It does not read her luck, the 12-rolls-a-minute cap (`RollGate`), her
  level against the monster's or anything she has found before: there is no pity timer, no rising chance and no
  guarantee. Only an account on reduced drops sees fewer (its percent of them, like every other drop).
- **What a wait looks like**: the chance that a hero has seen none after N kills is `(1 - 1/100,000)^N`: 90% after
  10,000 kills, 37% after 100,000, 5% after 300,000, under 1% after 500,000. At 150 to 1,500 kills an hour that
  is 70 to 700 hours of play for an even chance (69,300 kills). Some heroes will never see one; that is the
  design.
- **The item**: of the monster's level and its field's bases, a random slot; all six attributes, each at 300% of a
  COMMON line (3, 9, 18, 24, 33, 39, 48 points at levels 1, 10, 20 ... 60, so 288 points at level 60 against a
  RELIC's 152); every socket its slot and level allow (a weapon or body piece of item level 40: four). It is kept
  at once (never in the haul, so a fall cannot lose a fresh one) and can be traded, sold, upgraded, socketed
  and salvaged like any item. The smith will not reroll it (there is nothing to draw again; `Error::Invalid`).
- **The telling**: `deliver` reports each PRISMATIC item it wrote (`Delivered::prismatic`); the gateway gives the
  hero the feat PRISMATIC (`feats::PRISMATIC`, kept for good, once) and tells the whole realm, every town and
  every field, who found what and where (`WResp::Feat`, kind `FEAT_PRISMATIC`; wire.md). The client shows the
  line, the item's name and its cell's edge turning through the colour wheel.
- **In the economy**: a PRISMATIC item is worth `RARITY_VALUE_MUL` 1,000 at the merchant's reference (a RELIC is
  250) and he pays 800 times the COMMON price for one (a level 60 piece: 46,250 coin); salvage gives 64 times a
  COMMON's embers (448 at level 60). With about one find per 100,000 kills in the whole realm, they are too few to
  move the coin supply: 1,000 heroes at 500 kills an hour make 5 an hour between them.

## Materials

`material(0)` EMBERS (smith), `material(1 to 6)` a field's own (PLAGUE LINEN, GALLOWS OAK, BOG IRON, RUNE SLATE,
STAINED GLASS, ASH GLASS; furniture and trophies for houses), `material(10 to 17)` boss trophies. EMBERS: a monster
1 in 8, one piece; an ELITE 2 to 4; a CHAMPION 8 to 12 and 3 field material. All scaled by `100 + 6 x (level - 1)`%
(half the monsters' own 12 a level, so the smith gets cheaper in kills as a hero climbs only slowly). Embers per
1,000 kills at each field's top level: 209, 373, 416, 580, 603, 768.

## The smith (`Smith::new(store, secret)`)

Every cost is checked, debited in one transaction and refunded if a later part fails. Items must be in the bag
(not worn). Prices (e = EMBERS, c = coin), `L` the item level:

| Operation | Cost | Result |
|---|---|---|
| salvage | none | destroys the item; what its sockets held comes back to the bag; `(1 + L/10) x (1, 2, 4, 8, 16, 64)` embers by rarity, x `(100 + 10 x plus)%` |
| upgrade to +s | `(2 + L/3) x s` e and coin: the larger of `4 x L x s^2` and 1.5% of an hour's income at the item's level x `s^2` (job B1, balance.md) | +1..+5 never fail; +6 80%, +7 65%, +8 50%, +9 40%, +10 30%; a failure costs the embers only, never the item or the coin |
| reroll | `(6 + L/2) x (rarity+1) x (10+plus)/10` e, `30 x L x (rarity+1)` c | draws the lines again (rarity, level, base, plus and sockets kept; what the sockets hold stays in them). Refused for a PRISMATIC item |
| socket | `10 x L` c | a gem or card from the bag into an empty socket; a gem's quality must fit the item level (the gems table above) |
| unsocket | `25 x L` c | the gem or card goes back to the bag (the store never destroys it) |
| combine | 3 gems of a kind and quality and 100 / 400 / 1,500 / 6,000 c (from CHIPPED, FLAWED, plain, FLAWLESS) | one gem of that kind of the next quality; the three are destroyed (value is lost, never gained) |

The socket, unsocket and combine rows are the jeweller's in the client; the smith keeps salvage, upgrade and
reroll. All six are `Smith` calls on the server.

| item level | salvage COMMON / RARE / RELIC / PRISMATIC | step +1 | step +5 | step +10 | all ten steps | reroll COMMON / RELIC |
|---|---|---|---|---|---|---|
| 10 | 2 / 8 / 32 / 128 | 5e 1,047c | 25e 26,193c | 50e 104,775c | 275e 403,380c | 11e 300c / 55e 1,500c |
| 30 | 4 / 16 / 64 / 256 | 12e 18,519c | 60e 462,991c | 120e 1,851,967c | 660e 7,130,070c | 21e 900c / 105e 4,500c |
| 60 | 7 / 28 / 112 / 448 | 22e 74,534c | 110e 1,863,368c | 220e 7,453,474c | 1,210e 28,695,870c | 36e 1,800c / 180e 9,000c |

(The coin of a step follows `sinks::income_per_hour` since job B1; until then this table read 40c, 120c and 240c
for step +1. The numbers here are `--example tables` of 13 Dec 2026.) A hero at level 30 earns about 416 embers
per 1,000 kills, so +10 on one item is about 1,600 kills of embers; the coin is the binding cost, by design
(balance.md: +1 to +5 together are 0.8 hours of income). Expected embers to reach +10 on a level-30 item
including failures: a step costs `12 x s` embers and is tried
`1 / chance` times on average, so steps 6 to 10 cost 72 x 1.25 + 84 x 1.54 + 96 x 2 + 108 x 2.5 + 120 x 3.33 = 1,081,
plus 180 for steps 1 to 5: about 1,260 embers, 1.9 times the sure price of 660.

**Conserve or destroy, never copy** (`tests/store.rs::smith_operations_conserve_or_destroy_never_copy` runs 400
seeded operations and checks after each that items, cards and gems never grow, that three gems make one, and that
the store's ledger replay holds). Upgrade and reroll are by necessity "destroy the old item, mint the new one in the
same slot" in one transaction (a new item id), because the store cannot rewrite an item; see open questions.

## Sinks and faucets

| Faucet (value in) | Sink (value out) |
|---|---|
| kills: items, EMBERS, materials, gems, cards, keys (the roll tables above) | salvage destroys items; upgrade, reroll and combine destroy embers, coin and gems (two of every three) |
| caches and chests (tide, boss, world) | a failed upgrade destroys embers |
| coin: kills pay their XP in coin (the core); chests pay coin | socket, unsocket and combine coin (16,800 a PERFECT gem); the smith's coin |
| the account's drop percent (DROPS_REDUCED) cuts every roll | a gravestone nobody came back to destroys all it held: the haul and the whole bag of a fall or a flee (rules 7) |

Gold sinks at the smith are the main coin sink (46k to 92k a fully upgraded item at the top). The faucet that can run
away is the item roll rate: capped at 12 non-boss rolls a minute a hero, so at most 720 an hour; E1's 90-day bot
simulation must measure what the markets do with 4 to 20 an hour typical (1 in 400 of 150 to 1,500 kills an hour).

## What is not here, and open questions

- **Store call missing**: `ItemRewrite { hero, item, spec }` that changes an item's `plus` or `lines` in place keeping
  `origin_account`, `origin_hero` and `mint_seq`, with a ledger row `REWRITE`. Without it the smith destroys and mints
  (a `MINT` row with reason `grant`, a new id) and refuses upgrade and reroll for items whose origin account is not
  the hero's own (else upgrading would rewrite a traded item's origin and defeat clawback by origin). So a bought item
  can be salvaged, socketed and unsocketed but not upgraded or rerolled until the call exists.
- **First kill of a boss** needs a kept record per account or hero (`boss_kills`). `Source::BossChest.first_kill`
  is passed by the caller; W1 or the store must remember it, or heroes get the first kill's gem every time they ask.
- **Boss tiers**: this crate defines them (above); R2 should keep the order or give a table to replace `BOSSES`.
- **A CHAMPION** gets embers, field material and a gem 1 in 4, but none of an ELITE's key rolls (the contract
  lists them for ELITES only).
- **Gear slot weights** are even and line stats uniform; slot or class bias (a weapon leaning to MIGHT) is a table
  change, as is a base's own numbers. The core does not yet scale the weapon by a base, only by item level.
- **Fall**: the whole haul, items and materials (`Haul::fall`), to her gravestone with her bag (`Cmd::Grave`), or to
  the hero who downed her (bound items stay hers). It is destroyed only when the stone's 15 minutes run out; taken
  back, nothing left the economy. The ledger has each thing's way in, back or out (reason `grave`), so a trace and a
  clawback follow it, and `Store::graves_ended` adds up what stones destroyed.
- **Replays**: the seed uses the hero's field slot. Slots are reused after a leave, which is harmless (the tick and
  event index differ), but a gateway that replays a field must replay joins in the same order.
- **Coin of a kill** is the core's (the haul); this crate only gives the coin of caches and chests.
- Not built: potions as drops (merchants, E1), vault rewards (section 10 is another job), houses' use of materials.


---

# Horde & Hearth: the economy, part 2 (job E1: trade between players)

Code: `realm/gateway/src/economy/` (`prices.rs` holds every number; `merchant.rs`, `trade.rs`, `market.rs`, `letters.rs`,
`wire.rs`, `sim.rs`), the store's `parcels` (schema v3), the `realm-economy` binary and `gateway/tests/economy*.rs`.
Nothing in the logic is a literal: change a number in `prices.rs`, run the sim.

## The door

`Req::Econ(EReq)` (tag 0x30) answers `Resp::Econ(EResp)` (0x8A); the server also pushes `Resp::EconPush` (0xA8, request
tag 0) to a hero in town: a trade changed, a listing sold, a letter came. Every request carries the hero; the account must own
her. A hero may make `LIMIT_BURST = 30` requests in a burst and earns `LIMIT_REFILL_PER_S = 3` per second back (a bot
cannot sweep the market faster than a person could, and the store's single writer is not starved). Over the limit: a `SLOW`
error, nothing done.

## Merchants

- Value of an item: `(5 + 3 x level) x RARITY_VALUE_MUL[rarity] x (100 + 25 x plus) / 100`. A COMMON is about nine kills of
  coin at any level (a kill pays about `3 + L/3`), so the bottom rung is always minutes of play. The rarity multiples
  `1 2 5 14 50` are shorter than the drop odds (60 / 30 / 8.5 / 1.4 / 0.1 percent): the market, not the table, makes
  rare things dear. Each `+` adds 25% (the smith charges more, so upgrading is for oneself, not for resale).
- A merchant pays 25% of value (`NPC_BUY_PCT`): the floor of every price, nobody sells below it. He sells gear at 12 x
  value (`NPC_GEAR_MUL`): dear, so the market beats him for anyone who can wait. Potions `(8 + top level of her field) x
  [1 3 3 5 8 20]`; embers `4 + top / 2`. He buys embers (2), field material (3) and boss trophies (150).
- Daily caps per hero (restock at dawn): 20 potions, 100 embers, 2 gear pieces. Caps are in memory and reset on a server
  restart (open question).
- Buyback: a sold item can be bought back at 110% of what he paid for 30 minutes, the last 12 sales. It is in memory and
  re-mints the item with a new id (open question); a sold item with filled sockets is refused (the gem would be lost).
- Buying is a store DEBIT then a MINT/CREDIT, refunded if the second step fails.

## Trade (hand to hand)

Invite (60 s unanswered), accept, each side offers items, stacks and coin, then both confirm. A confirm names the version
of both offers, so a change after you looked cannot be confirmed by mistake; a confirm is accepted only 1.5 s after the last
change of either offer (`CONFIRM_DELAY_MS`: no swap at the last click); an open trade idles out after 10 minutes. When both
have confirmed the same version the store does it in one transaction (`Store::trade`); nothing moves on a half confirm, and
a failure (a full bag, an item gone) cancels with a reason and leaves everything where it was. Origin is kept through the move.

## Bank tabs for coin (job trial-sinks)

- The account's bank has one free tab; tabs 2 to 8 are bought at the bank for coin from the hero's bag
  (`economy/tabs.rs`): ECON `BankTabs` says how many it owns, the most and the next one's price; `BankTabBuy{owned}`
  buys the next. Prices rise (`realm_loot::sinks::BANK_TAB_PRICE`, balance.md: 3,000 to 12,000,000). The store debits
  and opens the tab in one transaction (`Cmd::BuyEntitlement`: a DEBIT row "bank tab", an ENTITLE row) and refuses a
  count already passed, so a doubled click buys one tab. The coin is destroyed (`Totals::tabs`). A Steam purchase (P1)
  grants the same entitlement, so a tab bought either way counts once.
- The merchant screen (shell) now calls these merchant subs: list, buy (potions, embers, gear), sell (items and stacks
  by the piece), buy back. The shell's older `T_BUY`/`T_SELL` (fixed prices) are still served but no screen sends them;
  two merchants with different prices is a question for E1: remove them or make them the same.

## The market

- List: item or stack, a price, 12 / 24 / 48 hours. The item leaves her bag into escrow (a `parcels` row, items in place
  Market). Fee `1%` of the price per 12 hours, rounded up, at least 1, destroyed at once and not refunded: churn costs, and a
  listing nobody wants for 48 hours costs 4%. At most 25 open listings per hero.
- Price cap: at most `PRICE_CAP_MUL = 10` x the item's value (stacks: `stack_ref` x count x 10). It is the guard against
  two ways to abuse a market: it cannot run away upward, and an account cannot move a large sum to another by listing a
  trash item at a huge price for an accomplice to buy. The cap is a few hundred coin for gear a newcomer meets.
- Buy: the price goes buyer to seller; the tax (`6%`, rounded up) is destroyed with the sale and is the market's main coin
  sink; the item goes to the buyer's bag (`Full` if no room, nothing moves). You cannot buy your own account's listing.
- Cancel (seller only) and expiry both return the thing to the seller's mail, by the sweeper (`Economy::sweep`).
- Search: filters on slot, rarity, level range, stack kind, price ceiling; cheapest first, pages of 40. The row keeps the
  entry's slot, level, rarity and stack kind as columns with partial indexes, so a search is an index walk (it was a scan
  of every open listing and made the 2,000-bot run superlinear).

## Letters and mail

A letter carries a text (200), up to 8 things and coin, to a hero of any account; postage 2 coin plus 1 per thing, destroyed.
Cash on delivery: the sender names a price, the addressee pays it to take the attachments (refuse sends them back, so does
30 days, `LETTER_DAYS`; the sender may recall). 50 letters waiting per addressee. The sender's own letters block her hero's
deletion while they are out. The older `mail_send` of the store bypasses consent and is left for the town's use (open question).

## Self-found heroes and botter guards

A self-found hero (the hero flag from creation) may not give or receive an item or stack by trade, market, letter or
`MoveItem` / `StackTransfer` across heroes; the store refuses it (`Error::Refused`) in `ops.rs` through one gate, so no door
can forget it. Trade-locked accounts (the botter farms of store.md) are refused the same way. Origin (`origin_account`,
`origin_hero`, `mint_seq`) is kept through every move, so a stolen drop is traceable to the account that found it. The sim
proves the refusals (the `refused_ok` counter) and that no item hopped onward from a locked farm.

## Store additions (all additive, `realm/store/check.sh` is green)

Schema v3: `parcels` (escrow for a listing or a letter; indexes by sender, addressee, expiry, search). Commands
`ParcelPut`, `ParcelTake`, `ParcelReturn` (Server only; rows in `who_may`, `tests/auth.rs`, the codec). Reads `parcel`,
`parcels_from`, `parcels_to`, `parcels_due`, `listings`, `coin_flows`. `verify` now checks that every parcel holds
something and every market-place item has a parcel. `Options.durable` (default true; false is `synchronous=OFF` for the
sim only). A 64 MB page cache on both connections (the request-id table is keyed by random ids and a 2 MB cache turned
each insert into a file read once the store was big).

## The proof: `realm-economy` and `gateway/tests/economy_sim.rs`

`realm-economy --bots=2000 --days=90 [--seed --farms --db --quiet]`; the test runs seed 1 (about 6 minutes in release on
one core: the store writer is two thirds of the time). Bots play outings (the real loot generator, the smith, the merchant)
in batches, then visit town twice a day: sell junk to the merchant, list what is worth 60 coin or more, search and buy upgrades
at the right price, send letters (some cash on delivery), trade, upgrade at the smith. 5% are self-found, 10% flippers, 20 are
trade-locked farm accounts. Rounds are whole numbers and a seeded RNG; day is a 24 h game clock moved by the sim.

Judged by `failures()`: (1) store `verify` clean (no item copied, every stack and the origin equal the ledger replay);
(2) the coin the ledger says exists equals the coin held; (3) per item class (rarity x 10-level band), the median sale
price as a percent of item value per 30-day window stays inside `30..=400` (`BAND_LO_PCT`, `BAND_HI_PCT`) for a window of at
least `MIN_SALES = 30` sales (fewer is noise), and a window median is at most 2x the one before (upward only); (4) the guards.
Why this band: the floor of any sale is the merchant's 25%, the cap's ceiling is 1000%; a median below 30% means the
market is worse than selling to the merchant, above 400% means a few buyers are bidding up past any sane need. Inside it the
price may find its own level.

Seed 1, 2,000 bots, 90 days: 137,619 listings, 28,931 sold for 10,422,565 coin, 108,688 expired; tax 639,587, fees
4,419,005; 803 trades; 1,148 letters; 97,510 items live; 2,295,758 ledger rows; verify clean. Medians run 40 to 190% of value
in the classes with 30 or more sales (rarer classes at the top, `UNCOMMON` L11-20 settling at 39 to 62%), none above 400.

Coin supply (every 5 days): day 5 13k per bot; 30: 84k; 60: 180k; 90: 283k per bot. **It grows without bound, about
linearly**: hauls (kill coin) mint 732M over the 90 days against 195M sunk, of which 179M is the smith, 11M merchant
purchases, 4.4M listing fees, 0.64M sale tax. See the open questions.

## Open questions

- **Coin glut.** The faucet is about 3.8x the sinks; the market's tax (0.6M) and fees (4.4M) are small beside the smith.
  Prices are flat (they drift down to the merchant's floor on common stuff, since gear is oversupplied) while coin piles
  up: the market does not run away because the cap bounds it, not because coin is scarce. Needed: a bigger sink (rising
  smith cost, repair, house, listing fees that grow with the number of open listings), or less haul coin at high levels. The
  sim's bots do not hoard for a purpose a player has, so the real glut may be smaller; measure on the station (`economy` job).
- Prices fall to the 40 to 60% band on oversupplied classes; 79% of listings expire unsold. Is a larger fee on a relist wanted?
- `stack_ref` (the cap reference of potions, gems, keys, cards) is a guess: the merchant has a price for only some
  (gems: he pays 20, 80, 300, 1,200 and 5,000 by quality, `GEM_SELL`; their reference `GEM_REF` is twice that).
- Self-found heroes and the shared bank: a self-found hero may still reach the account's bank by a path other than trade
  (store.md); settle with the bank's rules.
- Buyback and the daily caps are in memory (lost on restart; buyback re-mints under a new id). Move them to the store when
  a restart matters.
- Letter and COD flows are one-way spam for a rich account: postage is cheap on purpose (2 coin) and the 50-letter cap
  per addressee is the only brake; add a block list in the client job.
- Bots do not trade or write letters like people; `trades` (803) and the pair-guard (no pair 5+ times) are proof that the
  guard fires, not of the real rate.
