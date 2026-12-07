# How each system works

How each system works: read only the section for the system you touch (`grep -n '^## ' docs/systems.md`).

## Port to Godot 4.7.2 (what changed, 19 Nov)

- Ported from Godot 4.3 to **4.7.2** with the starter kit's tooling (unit tests, lint, sims, play-bot, CI matrix,
  cloud session hook). The game plays the same as v0.2.0.
- `tools/check_all.sh` is green: 23 unit tests, 3 sims, 3 bot shards, lint 0.
- What changed in the port:
  - Scripts moved from `scripts/` + `scenes/` to `game/<system>/`.
  - `World` now takes a seed: `World.new(slots, seed)`, where 0 means random. The `--seed=N` flag reaches it.
  - `World` has a `state_hash()` for determinism checks.
  - The arena's demo bot became `game/logic/smash_bot.gd` (`SmashBot`). The arena, the sims and the bot scene
    all share it.
  - Cosmetic randomness (particles, shake, sound pitch) uses a local `_fx_rng`. Gameplay randomness is only
    `World.rng`.
  - The desktop renderer changed from Mobile to Compatibility, the kit standard. It looks the same: the
    xvfb screenshots match `docs/screenshots`.
  - High scores are not saved during bot, test or capture runs (`Flags.is_scripted_run()`).
- Measured: the 4-player sim peaks at about 60 enemies and costs about 130 µs per `World.step` on the cloud box.
  A survivors horde of several hundred enemies needs the spatial grid (`World._build_grid` / `_query`, already
  there) and batched drawing. Both are in now; see `docs/performance.md`, "This project's numbers".

## XP and level-ups (rework step 2)

- Every kill drops an XP shard (`World.PK_XP`, value from `World.XP_VALUES`). Shards near a wizard fly to them
  (`Tuning.xp_magnet_*`); the wizard who collects a shard gets its XP. Levels need `Tuning.xp_to_next(level)`.
- XP is shared: one party level (`World.party_level`, `party_xp`, `xp_needed()`); a level-up queues one draw for
  every wizard. The world never waits: a wizard's draws show as a tab under their HUD column and a marker over
  their head; E / LB / LT opens the tray, 1 2 3 / X Y B takes a card (input fields 6 and 7, [card, offer id]),
  and taking a card pushes nearby enemies back. The tray's buttons come from `PlayerInput.BINDINGS` (`cards`,
  `card1`..`card3`, `redraw`, `banish`); the tab and rows show the picture of the seat's own device family
  (`Glyphs.seat_family`): keycaps on a keyboard, the pad's own face buttons and bumper on a pad. After a Lich (not the Archlich) falls, a 20 s lull
  (`World.lull_left`, `EV_LULL`) stops spawns and opens the trays.
- One shared screen, every wizard in sight (`ArenaDrawWorld.wanted_camera`, `eased_camera`, `leash_room`;
  `ArenaHud.edge_arrows`; `ArenaTrayArt.tray_hides_wizard`, `hand_hides_wizard`): the camera frames every living human,
  standing or fallen (apprentices only when no human lives), centred, shifted just enough to keep each body
  (`WIZARD_BOX`) 2 px inside the play window, and held there while it eases, so a running party never outruns it. The
  leash (`leash_x/y`) may not exceed `leash_room()` (448 x 203). A living wizard not wholly in the window gets one
  steady edge arrow (`P<n>`, apprentice `A<n>`) that blinks after her call. The four trays and tabs (`TRAY_X`, 120
  apart) never share a pixel; a tray whose rect a living wizard's body touches fades to `TRAY_GLASS` over `TRAY_FADE` s
  (a layer of its own per seat, hidden while the game is paused or over); the painted hand under a tray is not drawn
  where it would cover any wizard.
- The shop (job P3, `game/ui/shop.gd` `Shop`, pictures `game/art/shop_art.gd` `ShopArt`) is a wooden shop over the dimmed room: three shelves (STATS: vigor, might, wisdom, fortune, novas, luck; RUN: redraw, banish, start_level, satchel, favour; DECKS: the three decks) and a counter (A CLEAN SLATE and the three provisions), `Shop.things()` in that order, each with its picture, level pips and price, a padlock and the Seal's numeral for a gated level, MAX, PACKED or FULL; the chosen thing's name, words (`META_WORDS`, `PROV_WORDS`), now and next level (`level_words`, from `Profile.EFFECTS`) and a BUY button saying the same thing in words (`why`, `refusal`). The Sanctum's shopkeeper opens it over the room (`SanctumView.shop`, `shop_open`; no jump to the title) and the title's UNLOCKS opens the same one. Logic `buy`/`price`/`why`/`move`, `press` adds the save, sounds (coin, powerup, hurt), the sparks, and a provision flying into the active hero's pocket; the crystals count down. `Profile.shelf()` is still the rows with levels (no A CLEAN SLATE). The old list (`TitleScreen._draw_unlocks` and its helpers) is no longer called.
- The satchel screen (job P3, `game/ui/satchel.gd` `Satchel`, the mirror's SATCHEL button `HeroRoster.A_SATCHEL`): her three sockets with their cards, her pockets (a kept piece at its tier with `Loot.armor_words`, a provision, an empty or locked one) and her keepsake with the keepsakes the profile holds; confirm takes a card out of a socket or wears or takes off a keepsake (a keepsake another hero wears is refused in words); the album stays the place to socket a card.
- The shop's run options reach every wizard on the run's first step (`World.apply_meta`, `WorldLevels._shop_start`):
  `Upgrades.REDRAWS` and `BANISHES` plus the bought THE SECOND GLANCE and THE BLACK RIBBON, and THE HEAD START's
  `start_level` N: the party starts at level 1 + N (no XP, no stats) and keeps that lead all run, because
  `World.xp_needed` never prices those N levels (`World.head_start_levels`); every wizard has N hands to draw, and a
  local seat's tray opens by itself as in a lull (`ArenaViewSync`). While one
  is undrawn the intro holds (`WorldLevels._intro_held`: no horde, no clock) for at most `Tuning.head_start_wait`
  seconds; a fallen, away or departed wizard holds nothing, and whoever has not drawn keeps her draws.
- Bots take their cards at once (`SmashBot.PICK_PRIORITY`); `--autotest` saves `levelup.png`, `tab.png`,
  `tray.png`, `lull.png`, `lull_end.png`.

## Spell weapons and evolutions (rework step 3)

- Every wizard starts with Arcane Bolt level 1. All owned spells cast on their own cooldowns, along the aim
  stick when it is held, otherwise at the nearest enemy within `Tuning.auto_aim_range`. The fire button no
  longer does anything; the nova button still does.
- Stats per level and the evolutions are data in `game/logic/spells.gd`. Weapon levels and evolutions are
  entries in the `Upgrades` catalogue (`weapon_entry`, `evo_entry`); an evolution is offered once its weapon is
  level 5 and she holds its arcana at level 1 (a PASSIVE row, never another spell; since stage 3, see "The
  catalog's stage 3 rows" below). `Tuning.spell_cd_mul` scales every cooldown.
- Tomes now grant or level their spell weapon (points once it is maxed) and weapons are kept through death.
  Snapshots carry the 5 weapon levels (6 = evolved) and shot kinds are +5 when evolved; the HUD shows a pip per
  weapon.
- Seen in a 2-player bot probe (seeds 11 and 12): first evolutions around minute 3 to 4, most weapons evolved by
  minute 8, and the bots never lost a life by wave 27. Tomes level weapons fast, so balance belongs to step 4,
  where the horde ramps.

## Continuous horde (rework step 4)

- No more wave clears. After a 2.5 s intro (held longer while THE HEAD START's hands are drawn:
  `WorldLevels._intro_held`, at most `Tuning.head_start_wait`) the run clock (`World.wave_time`) runs until game over, and
  `World.wave` is now the minute of the run (1 from 0:00). The HUD shows the clock; each new minute gets a
  short banner.
- The horde earns spawn budget every second, `(horde_rate_base + horde_rate_per_min x minutes) x party scale`,
  and spends it on groups rolled from `World.HORDE` (type, cost, unlock time, weight, group size). It holds at
  `Tuning.enemy_cap` (260) and slows to `horde_boss_mul` while the Lich is up.
- A foe's health grows with the party (`World.horde_hp_share`, read by `WorldWaves._hp_scale`, so elites and a
  relic's foe health follow): `enemy_hp_per_player` for each wizard past the first (an apprentice counts her share)
  and, the party rule (6 Dec, job "party"), `enemy_hp_past_two` more for each human wizard past the second
  (`World.humans_past_two`: an apprentice counts in the first step only; a boss's too, below): at 0.1 and 0.5 a foe
  has 1.1, 1.7 and 2.3 times a solo one's health with 2, 3 and 4 wizards. One or two wizards keep the straight line;
  a party of three or four is no shortcut past the climb. The numbers and why: `docs/handoff.md`, "Stage 5: the
  climb", Parties.
- A boss's health grows `boss_hp_per_player` (0, the boss fights of 6 Dec; 0.1 before) a wizard past the first and,
  the same party rule, `enemy_hp_past_two` more a human wizard past the second (`Bosses.party_hp_from`, `party_share`,
  `PARTY_HP` 1, 1.0, 1.5, 2.0), the Archlich's also x (1 + `final_hp_per_player` x (wizards - 1)) x (1 +
  `final_hp_past_two` 0.5 x humans past the second; the fours job of 7 Dec: x1.5 for three wizards, x2 for four; a
  solo hero's apprentices and a pair's never feel it, `Bosses.final_health_in`): a boss holds one room for the hits
  she did not cast whatever the party (the boss rule, § Relics), so a party's boss is not made
  longer by a step on top. A solo hero's table, her apprentices beside her (FOUR OF WANDS seats one), grows
  `apprentice_boss_step` (0.5) a wizard instead (6 Dec), so the parties' steps do not move her bosses.
- An elite every `elite_interval` s (a skeleton, then orcs and mages) has `elite_hp_mul` x HP, a gold aura and
  pays 5x score and XP plus gems and a tome. A boss arrives every `boss_every_min` minutes: THE BONE CHANDELIER
  at 5:00, THE GHOST WRITER at 10:00 (`Bosses.SCHEDULE`; any later visit is the Lich); killing one still clears
  the arena, starts the lull and resets the horde's budget. Each turns a phase at half health: the Chandelier's
  chain snaps (ALOFT to THE WHEEL), the Ghost Writer spells faster and adds GOODBYE (`docs/bestiary_design.md` 2, 6).
  Every boss comes at its minute whatever the party did: one still up when the next row falls due leaves
  (`Bosses._leave`: no bounty, no deed, no lull; `WorldWaves._tick_minute`), so a slow party meets the Ghost Writer
  at 10:02 and the run keeps its 15-minute shape. The Lich's summons stop at `World.enemy_cap()` like the priest's.
- Eight more kinds join from 1:30 (`docs/bestiary_design.md` 1, 6 "Job K as built"): the BLOAT, RESTLESS COFFIN
  and TOMB GUARD (act I), CINDERLING, THE CENSOR and ASH HOUND (act II), COMET SHARD and TEN OF SWORDS (act III).
  Their brains live in `game/logic/kinds_*.gd` (named by `Bestiary.BRAINS`), most of their danger is hazard rows,
  and three formations (POWDER TRAIN, SHIELD WALL, FIRE DRILL) come one roll in five once unlocked.
  `Tuning.new_kinds` scales their weights; 0 plays the old horde exactly.
- XP gems past `Tuning.xp_gem_cap` merge into the nearest gem, so the floor stays readable and cheap.
- Cost: `tests/sim/sim_horde.gd` fills the arena to the cap with 4 wizards and asserts `World.step` stays under
  4 ms. It times the peak in three windows and takes the cheapest (noise only adds); `tools/step_profile.gd`
  times each phase of the step for a loadout (`docs/performance.md`, pass 3). It measured about 2.2 ms on the cloud box (crowd separation now reads the grid directly and runs for
  half the crowd per tick). Drawing was the next cost; the perf pass on 19 Nov cut a 12:00 frame from about
  1000 draw calls to about 250 (see `docs/performance.md`).
- Balance pass 1 (after step 4), measured with bot teams on seed 21:
  - The XP curve is now 20 + 60 per level, x1.04 per level (`Tuning.xp_*`): about level 6 at 1:00, 15 at
    5:00 and 25 at 12:00, so pick screens come about every 20 to 30 s instead of every few seconds.
  - Before, 4 bots killed about 200 enemies a second as they filed through the doors. Now 60% of groups open a
    rift: a marker shows for `rift_warning` s at least `rift_min_dist` px from every wizard, then the group bursts
    out in a clump. Doors stay for the rest, and a door group walks in `World.DOOR_STAGGER` apart.
  - `spawn_party_scale` is 1.1. Bots: 1 player loses a first life around 8:00, 2 players around 9:30, and 4 bots
    in their tidy formation still lose none by 12:00. Bots dodge better than they play as a team, so set the
    final pressure from human playtests; `sim_horde` reports the bot numbers on every check.
  - Each player levels and picks on their own, so 4 players pause the world about 4 times as often as 1. Shared
    party XP (one pick screen for everyone at once) would cut that to the solo rate; it is Curtis's call.
- Balance pass 2 (wave 2 job P, 21 Nov; `tools/playtest.gd`, part 3 of `docs/wave2_brief.md`). Every number is a
  `Tuning` default unless named otherwise:
  - The early wall was the start budget (10) and rate (10/s); the late cakewalk was drops and power that scale
    with the kill count (2.5% of kills dropped a spell tome, so every spell was maxed by 3:00) and evolutions worth
    3 to 10 times level 5. Now: `horde_start_budget` 0, `horde_rate_base` 2, `horde_rate_per_min` 7,
    `enemy_speed_mul` 0.85 with `enemy_speed_per_min` 0.05 (slow at 0:00, faster than before after 3:00),
    enemy HP `enemy_hp_mul` 0.70 x (1 + `enemy_hp_per_min` 0 x (minute - 1)) x `enemy_hp_growth` 1.20 ^ (minute - 1).
  - Drops (`Tuning` Loot rows, read by `WorldDrops`): `tome_drop_chance` 0.005 (was 0.025), `big_tome_chance`
    0.15 (0.25), `coin_drop_chance` 0.1 (0.22), `potion_drop_chance` 0.05 (0.02).
  - XP: `xp_per_level` 90 (60), `xp_gem_life` 90 s (30), `xp_magnet_radius` 44 (24).
  - Enemy shots: `enemy_shot_cd_mul` 2 (skeleton arrows and mage volleys), `arrow_speed` 120 (150),
    `mage_orb_speed` 85 (95). The pass first tried 5, 75 and 80: the bots' win rate did not move, and arrows
    slower than a wizard (102 px/s) are no threat to a person.
  - Bosses: `boss_hp_mul` 3.5, `boss_hp_per_cycle` 2.0 (0.25), `final_hp_mul` 3.6 (10, now on a Lich 5x by its
    third visit), `boss_rest_mul` 1.8 (seconds between the Lich's attacks).
  - Party: `spawn_party_scale` 0.4 (1.1), `enemy_hp_per_player` 0.12, `xp_party_scale` 0.8 (1.0),
    `boss_hp_per_player` 0.3 (0.6), `final_hp_per_player` -0.15.
  - Shrines: `shrine_interval` 25 s (60), `shrine_life` 50 s (30), `shrine_min_dist` 30 (50),
    `shrine_cost_base` 60 (15), `shrine_cost_per_min` 25 (6).
  - `Spells`: arcane bolt damage 2.2-3.0 (1.0-1.6), fireball 1.8-3.0 and 1/1/2/2/2 balls (2.0-3.8, 1/1/2/2/3),
    frost fan 2.0-3.5 (1.6-2.6), chain lightning 2.6-5.0 (2.6-4.0), starfall 2.8-4.2 (2.6-4.0); Astral Lance
    cd 0.11 (0.09) dmg 3.0 (2.2), Thunderfire cd 0.9 (0.75) dmg 3.0 (4.4), Blizzard dmg 3.2 (2.8), Comet Rain
    dmg 3.0 (2.6) 5 stars (6) and `BURST_DMG` 0.3 (0.5), Seal of Solomon dmg 1.0 (1.2).

## Loot, gamble shrines, meta unlocks and saves (rework step 5)

- 5a, chests and run gold:
  - Rarity tiers, chest items, armor stats and gold values are data in `game/logic/loot.gd` (`Loot`).
  - A chest rolls common to legendary at 60 / 26 / 10 / 0.3 weight (`Loot.RARITY_WEIGHTS`; was 60 / 26 / 10 / 3.4
    / 0.6 with ULTRA): about 1 solo run in 6 opens a legendary. A chest's luck (elites 1, the Lich 3) moves common
    odds up the tiers.
  - A chest's item is `Loot.roll_item(rng, tier)`, one draw by weight. Items whose effect does not grow with the
    tier are marked flat in `Loot.ITEMS` (the ELIXIR, which heals to full at any tier) and have no weight at
    `Loot.LEGENDARY` or above, so a LEGENDARY or ULTRA RARE chest is never a dud; below LEGENDARY every seed rolls the
    item it always did.
  - ULTRA RARE and monster cards are a property of the run, not of each kill (job U): `Loot.run_rolls` draws once
    in `World._init` from the run's own stream (`Loot.run_stream`, the run's seed xor `Loot.RUN_SALT`; `w.rng` never
    feeds it). An ULTRA RARE run (`ultra_run_chance` 0.01, + `ultra_run_luck` per point of meta and Seal luck, at
    most `ultra_run_cap` 0.03; none under APPRENTICE) drops one prismatic chest (`PK_CHEST_ULTRA`, opens ULTRA RARE)
    from the first plain kill after its moment (`WorldDrops.ultra_due`); no other chest opens ULTRA RARE. A card run
    (`card_run_chance` 0.01 x `seal_cards`) drops exactly one card. Its kind is rolled at the start (`run_rolls`
    "card_kind", drawn last so every older key keeps its value): `WorldDrops.run_card` picks uniformly from
    `run_card_choices`, every monster card whose kind the run's horde spawns before the Archlich (a `Bestiary.HORDE`
    row unlocked by then, or a kind in `WorldDrops.SPAWNED_FROM`: the DROPLET with its slime) plus the final boss's
    card (the Seal's card under a Seal, THE LICH otherwise) and the two act bosses' cards (THE CHANDELIER, THE GHOST WRITER: `Cards.for_enemy` of each boss kind). It drops from the first kill of that kind at or after
    its moment (`Cards.run_card` maps a kill to the card it stands for; the Archlich's kill for its card), or, for
    `card_run_urn` 0.15 of card runs, waits in the first urn broken at or after it (the urn_card secret), with the
    same kind. `World.apply_meta`'s "urn_card" (bool) makes the run such an urn card run: `Profile.bonuses()` sends
    it while the lifetime urn count (`Profile.urns`, each run's `World.urns_broken`, `run_so_far` "urns", booked by
    `finish_run`) is at least `Profile.URN_CARD_AFTER` 120 and the urn_card secret is unfound, so ALL_SECRETS can be
    earned; a run that breaks no urn after the moment leaves the secret for the next run. Each kill still takes its
    one `w.rng` draw in `_roll_card`. Moments fall between `loot_moment_from` 0.1 and `loot_moment_to` 0.4 of the run
    up to the Archlich. Out of a card run no kill, urn or boss drops a card; a first win at a Seal still pays its
    card (`Profile.finish_run`). The Sanctum: a pot holds a card at `Sanctum.POT_CARD` 0.001, a sealed deck costs
    `Sanctum.DECK_COST` 1500 crystals and draws only monster cards the player lacks while any remain
    (`Sanctum.roll_card(r, Sanctum.owned_cards(prof))`; plain weights once she owns them all; pots never pass the
    list). THE LICH, THE CHANDELIER and THE GHOST WRITER weigh `Sanctum.LICH_WEIGHT` 5 (`Sanctum.RARE_CARDS`) against
    `CARD_WEIGHT` 10 for each other monster card. THE FULL
    DECK (ALL_CARDS) counts monster cards only (`Cards.monster_count`, 22; the party's "monster_cards").
  - An away human (her seat `ai` and `away`) keeps her loot: `WorldApprentices.may_take` and `payee` treat her seat
    as a human's (`is_human_seat`) and THE EMPEROR pays every human seat (`human_seats`); `World.humans()` still
    leaves her out, and her damage and XP shares stay an apprentice's.
  - A card found in a fight shows as a small notice under the HUD for `Arena.CARD_SHOW` s ("CARD FOUND: NAME" and
    the card's painting at 16x24 when it has one; no shake), then as a "CARD FOUND" line with the results' deeds.
    `--autotest --tune=card_run_chance:1,loot_moment_from:0,loot_moment_to:0.01` saves `card.png` with the notice.
  - Elites drop a chest. The Lich drops one per wizard.
  - Opening a chest is instant in the simulation. The arena plays a 1 s reel over the wizard, then shows the
    item in its tier colour, with sound and bursts that grow by tier.
  - Armor stacks for the run, up to `Loot.STAT_CAPS`: might, focus, swift, vigor (max hearts), ward (block
    chance), greed (more gold). Consumables work at once: elixir, nova flask, ancient tome, insight.
  - Coins and gems give run gold (`Player.gold`) as well as score. Gold is per wizard and only lives inside a
    run; shrines (5b) spend it.
  - `--autotest --tune=elite_interval:8` saves `chest.png` at the first reel.
- 5b, gamble shrines (tables in `game/logic/gamble.gd`, `Gamble`; timers and costs in `Tuning`, Shrines group):
  - A solo shrine appears every `shrine_interval` s, from 0:40, away from the wizards, and fades after
    `shrine_life`. Its price grows each minute.
  - To bet, a wizard who can pay stands on a shrine for `shrine_hold` s while a ring fills. The gold goes at
    once, a reel spins over the shrine, and the outcome lands when it stops: jackpot chest, chest, double gold
    back, nothing, or a curse (lose a heart, never the last).
  - The team shrine (the clip moment) appears every `team_shrine_interval` s, from 2:00, with a banner. It costs
    `team_cost_mul` x a solo shrine, and the table pays it into one pot (`WorldShrines._fill_pot`):
    - The pot fills only while two living wizards stand in the shrine (one, when only one is left); an
      apprentice neither pays nor counts. The altar says `2 WIZARDS`, then `1 MORE`, and the pot waits, never
      drains, while too few stand in it.
    - The whole price takes `team_pay_time` s, in equal parts from the wizards standing there who have gold. One
      who runs dry pays what she has and the others cover the rest; a wizard with no gold still counts as the
      second. The ring shows pot / price.
    - A full pot bets for everybody, and the wizard who paid the most is the one who drew (a tie: the lowest
      slot). `bets` are booked then, each wizard her own share. A shrine that fades before its pot is full gives
      every wizard back exactly what she paid.
    - A 3 s reel spins in the middle of the screen for everyone, with boss music, and a fate is turned from the
      fate deck (`docs/content_list.md` § 10). A solo run's team shrine keeps the coin flip: every wizard gains
      2 levels, or loses a heart (never the last) with an elite coming for each.
  - The snapshot's shrine row is `World.SHRINE_FLOATS` wide: kind, x, y, life, charge fraction (a team shrine:
    pot / price), cost, wizards still needed.
  - Bots walk to shrines they can pay (`SmashBot.shrine_goal`: a solo shrine from her own gold, a team shrine
    when she has gold and the living wizards' gold together covers what the pot lacks), step into the World's
    circle (`tune.shrine_radius`) and hold their spot while they pay: in the hold circle (`shrine_radius -
    SHRINE_EDGE`) every heading ends inside it and her move is cut short. She leaves before her part is paid only
    at `SHRINE_HOLD_HP` hearts or fewer, for harm past `SHRINE_BAIL` even at the safest spot inside, for a rescue,
    her patience, gold she no longer has, a human mate already in a solo shrine, or a move the World makes (leash,
    wall, VOLLEY's roll). In a team shrine she stays the second with no gold of her own while the table covers the
    pot, and a team shrine where a partner waits draws her from any distance (`SHRINE_PARTNER_VALUE`) unless she
    holds another. A bot that has stood in a team shrine for `SmashBot.SHRINE_PATIENCE` s without the pot growing
    gives it up, and takes it up again once a partner stands in it (`SmashBot.shrine_pick`). `sim_waves` checks
    they bet; `test_bot_shrines.gd`.
  - `--autotest --tune=team_shrine_first:12,shrine_cost_base:2,shrine_cost_per_min:0` saves `team_shrine.png`.
- 5c, meta unlocks and saves:
  - `game/logic/profile.gd` (`Profile`) holds the best score, crystals and the unlock catalogue (`META`, costs
    per level, `EFFECTS`).
  - A run pays for its time `Profile.time_crystals` (1 crystal per 30 s at the start, 1 more per 30 s for every
    `CRYSTAL_RAMP` 300 s lasted: 5, 10 and 15 minutes pay 15, 40 and 75; the climb's rule c, so a run that goes further
    pays clearly more), 1 per 250 kills and 10 per Lich; Overtime's time pays the flat 1 per 30 s. Crystals are earned
    in play and never sold.
  - A party's run books one wizard's share of its kills (`Profile.wizards_in`: the run's kills over the wizards who
    played it, `party.classes`, apprentices left out; the parties' second rule, 6 Dec): the kill total the kill deeds
    read (`kills_total`: BODY COUNT, MASS GRAVE, THE LONG HARVEST) and the kill crystals; Overtime after it books the
    same share (`Profile.last_wizards`). The run's record and the results screen keep the party's real count. A solo
    hero books every kill, as before. Why: `docs/handoff.md`, "Stage 5: the climb", Parties.
  - The title menu's UNLOCKS screen spends crystals on the rows of `Profile.shelf()` (the nine not on
    `Profile.UNBUILT`): hearts, damage, XP, gold, novas, chest luck, redraws, banishes, THE HEAD START.
  - In co-op the host's unlocks apply to every wizard (`World.apply_meta`), so Remote Play guests get the same
    head start.
  - `game/autoload/save.gd` (`Save`) is the only module that reads or writes player data (`user://profile.json`;
    the old `save.cfg` high score is carried over once). `Save.write()` refuses in scripted runs, and scripted
    runs start with no unlocks so bots and sims do not depend on the machine.
  - Socketed cards count once (job A1): `Profile.bonuses()` has no "armor"; a hero's sockets reach a run only
    through her own `World.apply_hero` (`Hero.stats`), so a +1 HEART card gives its hero +1 and other seats none.
    The career tool and the playtest's `--profile` seat the same way.
  - Four cards carry a stat no card had (CL § 48), kept out of `Loot`'s stat layout: `Cards.X_NOVA/X_XP/X_LUCK/X_REDRAW`
    sit in a row's stat column after `Loot.STAT_COUNT`, `Cards.socket_stats` skips them and `Cards.socket_extras`
    sums them. `World.apply_hero` hands them out: +1 nova (`p.bombs`), +1 redraw (`p.redraws`), +8% XP
    (`Player.card_xp`, read by `WorldDrops._collect` beside `meta_xp`); chest luck is `Hero.luck()`. The hero sheet's
    socket box shows them as a green tag (`Cards.extras_words`); the album, the satchel box and the info line use the
    card's `bonus_text`.
  - The album (`CardAlbum.layout`) lists the 22 monster cards first with no gap (two pages), then the 8 Seal cards on
    a page of their own, whatever their card index. A card face is the painting when `assets/art/cards/monsters/<key>.png`
    exists, else the frame round the monster's sprite (`MonsterCard.face_texture`: the code sprite of the first twelve
    kinds, the still picture `enemy_<key>`/`boss_<key>` of the other ten; a boss too big is drawn at half size).
  - Damaged saves (job A1): a file that parses but holds a wrong type (a list, map or null where a number is read,
    a non-bool where a bool is read: `Profile.profile_types_ok`, `Settings.settings_types_ok`) makes `from_dict`
    return null, and `Save.read_converted` treats that like text that does not parse: kept aside as .bad, the
    .bak tried, else a fresh profile or the default settings.
  - Newer saves (job A1): a profile whose "version" is above `Profile.VERSION` loads as well as it can and is
    marked `Profile.newer` (not saved); `Save.write_profile` (every profile write: `write`, `finish_run`,
    `add_card`) then returns false without touching the disk, and `Save.newer_save()` is true for the title.
  - The balance tools (career, playtest) cap runs at 25 minutes of run clock; a run that reaches the cap is
    counted UNFINISHED (its own count in the summary line), never a loss.
  - The game over screen shows the crystals earned.
- Step 5 is done.

## Run structure: Archlich, results, wizard select (rework step 6)

- 6a, the final boss (`Tuning` Run group):
  - At `run_minutes` (15:00) the Archlich comes: a Lich with `Bosses.FINAL_HP` (5) x `final_hp_mul` (3.6) x the
    HP and a bigger body. Three phases: LICH LORD (the calm set) to 75%; THE ASCENSION (3 s, the field clears,
    wizards heal 2) and ASCENDANT (the enraged set, an elite with every summon, COMETFALL every third attack) to
    35%; THE NINTH PAGE (2.5 s turn) adds a NAME every fourth attack and LAST CANDLE every 30 s (the pace rule, "The
    Archlich's pace" below, holds a turn that comes early and ends her fight at THE LAST PAGE). A boss of another
    kind still standing at 15:00 leaves; a Lich ascends. No boss comes after it; the horde keeps the boss rate.
    The Lich and the Archlich drift between waypoints taken from the party's middle (`BossLich.DRIFT_*`: 140 px
    to a side, 60 to 100 px above, below it at the top wall). They choose an attack only inside the screen the
    party sees and stride three times as fast while outside it (`SIGHT_INSET`, `SIGHT_HASTE`), so a party low in
    the room is not shot from the top door. The teleport lands 80 px from the party's middle, across it from the
    wizard followed (`TELE_KEEP`, `_lich_landing`).
  - Slaying it wins the run (`World.won`, `EV_VICTORY`; it drops only its gems and coins, no chest, potion or
    tome; a curse (team or solo) or THE EMPEROR landing in the countdown does nothing, other fates land; once the phase is game
    over nothing on the floor is picked up or broken): the clock and the horde stop, everyone is safe, and
    after `victory_delay` s the results screen says VICTORY. A win pays `Profile.CRYSTAL_WIN` (25) crystals
    and counts in `Profile.wins`. The Archlich pays 4x the Lich's score.
  - `tools/full_run.gd` plays a whole run with bots and prints a line per minute. Seed 11, final_hp_mul 12:
    1, 2 and 4 bots won at 16:43, 17:38 and 16:42 (fights of 100 to 156 s); 10 leaves room for human play.
  - `--autotest=15` saves `archlich.png` once the Archlich is up. A victory saves `victory.png`.
- 6b, the results screen (`game/logic/results.gd`, `Results`):
  - `World.record` notes each wizard's damage, kills, elites, best combo, chests and best tier, gold, gold bet
    and deaths, and the run's moments: Liches and the Archlich slain, legendary and ultra chests, team blessings
    and curses, jackpots, x100/x200/x400 combos and evolutions.
  - At the end, `EV_RESULTS` carries `record.to_dict()` to every client, just before `EV_GAMEOVER`.
  - The screen shows a column per wizard with an award, then the 4 best moments with their times. An award goes
    only to a wizard who really leads its stat (MVP, SLAYER, HIGH ROLLER, LUCKY, GOLD DIGGER, UNTOUCHABLE); in a
    party anyone left without one is a TEAM PLAYER.
  - `--autotest --end=45` ends the run at 45 s and saves `results.png`; `--end=45:win` shows it as a victory.
  - **Booking a run** has one path, `ArenaEvents.book_run_once` (once: `Arena.run_booked`): the `EV_GAMEOVER`
    handler, QUIT TO TITLE's YES and `NOTIFICATION_WM_CLOSE_REQUEST` (`Arena._book_run_now`, host/offline only:
    `World.run_so_far()` is the record and totals `_end_run` would report now, read-only). In the victory
    countdown it books the win. A LAN client's mid-run quit books nothing. Tests: `test_run_booking`.
  - **Pause** opens from the keyboard or a pad holding a seat, not in the victory countdown (the automatic
    pauses still do). Paused, it hears the keyboard, the pausing pad and P1's pad; B / Escape resumes. Heading
    PAUSED BY Pn in the seat's colour (plain PAUSED when automatic). QUIT TO TITLE asks END THE RUN? / WHAT YOU
    EARNED IS KEPT (NO first); only P1's pad or the keyboard may choose it, anyone else sees it dimmed and a
    short ONLY P1 CAN END THE RUN.
- 6c, wizard select (`game/logic/wizards.gd`, `Wizards`):
  - In the lobby each player steps left or right through the four wizards with their own keyboard or pad. Two
    players can't pick the same one. Each wizard is one robe colour and starts with its own spell: Violet
    Arcanist (arcane bolt), Crimson Pyromancer (fireball), Emerald Frostwarden (frost fan), Amber Stormcaller
    (chain lightning). Star is the spell nobody starts with.
  - The roster carries `wizard`; the host passes `Net.wizard_picks()` to `World.new`. Snapshots send the wizard
    at player index 10, and `G.wizard_of(slot)` colours everything a slot draws (robe, HUD, spell fx).
  - A slot with no pick (tests, sims, the bot) plays the wizard of its own colour, so 4-bot runs cover all four.
  - `--autotest --wizard=2` steps the first player two wizards right before the run.
- Step 6 is done.

## Steam (stage 7 of the release plan)

- See `docs/steam.md`: what the code does with Steam and the Steamworks checklist for Curtis.
- 7a: the achievements (`Achievements`) and the `Platform` autoload, a no-op until GodotSteam and an App ID are
  in. Nothing is due on Steam now: stage 7 of `docs/release_plan.md` starts when Curtis says the marketing starts.
- 7b: `tools/capsules.gd` draws draft store and library capsules (see `docs/steam.md`).
- Ask Curtis before any store action, payment or upload.

## Polish rounds: menus, tarot, story, acts, horde, sound (19 Nov)

Curtis set Steam aside and gave creative control: occult accents and menus, a ouija board for typed text, tarot,
runes and magic books, fantasy mixed with history and myth, and no placeholder text or UI. What went in (PRs
#16 to #24 and the spell PR):

- **Menus:** `Occult` (`game/ui/occult.gd`) draws the frames, runes, pentagrams, candles and the menu cursor.
  `OptionsPanel` + `Settings` (music, sound, window, screen shake; saved in `user://settings.json` by `Save`).
  Typed text (names, LAN addresses) goes through the ouija board (`Ouija` logic, drawn in `title.gd`). The lobby's
  empty seats show the wizard's shadow between candles.
- **Tarot level-ups:** `TarotArt` draws the cards (16x16 ASCII emblems); passives are Major Arcana
  (`Upgrades`), spells are grimoires.
- **Story:** `Lore` holds the prologue (THE TALE on the title, shown once before the first PLAY), the three acts
  (I The Ossuary, II The Burning Library from 5:00, III The Starless Sanctum from 10:00), a line per minute,
  Morvane's names, omens, elite epithets and the endings. World waves count from 1; Lore minutes from 0.
- **A minute's banner** (`ArenaFateView.minute_banner`, 4 Dec, Curtis did not like "MINUTE N"): from 1:00 each
  minute's omen (its Lore line, 2x, in the act's colour, `ACT_INK`), under it the foes that first come since the last
  minute banner (`Bestiary.new_kinds_between`: unlocked before the minute ends and weighing in its act; a boss's minute
  has no banner, so the next one names what came with him; TEN OF SWORDS's blades are no news at 12:00 under that
  Reading) standing after the words with a rim in the act's colour, and the next boss's `COMES AT m:ss` in his colour
  in the minute before him, or two minutes out when no foe is new (`minute_words`, `_near_boss`). It waits for a
  banner up (`_put_banner`). `omen_banner` is the same look for any omen (Overtime's minutes). A boss's minute keeps
  its act card (ACT II at 5:00, ACT III at 10:00; before 4 Dec a "MINUTE 6" banner replaced it at once). Tests:
  `tests/unit/test_minute_banner.gd`.
- **THE LAST PAGE on screen** (`DoomView`, `game/arena/doom_view.gd`; `ArenaFateView.doom_sync`, `ArenaDrawBoss.doom_clock`;
  7 Dec): from the snapshot's `boss_doom` alone (so a LAN client sees it): a boxed M:SS at the Archlich bar's right
  end, calm until the omen, its rim breathing in her pink from 60 s left, red and pulsing from 30 s, each flash on its
  tick in the last 10 (`page_turn`, the last 3 `bell_toll`); one omen banner at 60 s left (`Lore.DOOM_OMEN`); when the
  run ends with the doom last seen under `DoomView.FELL_SLACK` (0.5 s) from its end and her still standing, a
  `THE LAST PAGE` banner holds the results for `DoomView.HOLD` s (`Arena.doom_hold`) and the results' title reads
  `THE LAST PAGE IS READ`. While the clock runs a run minute's banner and its sound keep quiet
  (`DoomView.minutes_quiet`, `ArenaEvents` EV_WAVE): the clock tells the time, where the minute's line would repeat
  `Lore.MINUTES`' last one over the fight. Test: `tests/unit/test_doom_view.gd`.
- **The Archlich's turn on screen** (`ArchTurnView`, `game/arena/arch_turn_view.gd`; `ArenaDrawEnemies` LICH branch,
  `ArenaDrawBoss.bar`; 7 Dec): from the enemy row's `World.STATUS_TURN` alone (so a LAN client sees it): while she turns
  (nothing hurts her) her body fades toward its rim (alpha about 0.4, `body_tint`) with a pale silhouette pulsing over it (`PALE_ALPHA`, `PULSE_HZ` 0.4), a ring of
  `Occult` runes turns round her, and her bar's fill is pale bone breathing; her bar carries a bone notch at
  `Bosses.ARCH_ASCEND` and `ARCH_PAGE` always. Tests `tests/unit/test_arch_turn_view.gd`.
- **Acts:** `ArenaBg.build(act)` bakes each act's floor and walls (the painters are `game/art/arena_art_*.gd`) and
  `ArenaBg.scene(act)` lists what the arena draws live over it (flames, light pools, doors, the seal). The arena
  crossfades both and changes the music (`music_battle`, `music_library`, `music_sanctum`) and ambient particles.
  The Ossuary is finished art; the Library and the Sanctum share its base and get their full pass in wave 2.
- **Gambling dressed up:** solo shrines are rune altars (three rune stones), the team shrine is the fate card
  (The Sun or Death).
- **Horde:** wraith (phases out, spells pass through), cursed tome (circles, dashes), bone priest (raises
  skeletons), gargoyle (stone takes 25% damage, swoops). Omens (`World.OMENS`) at 3:00, 8:00 and 13:00.
- **Names:** mythic loot (Gauntlets of Tyr, Hermes' Sandals, Eye of Odin...) and unlocks; achievement texts
  match. Version 0.9.0.
- **Sound:** 58 SFX (`card_deal`, `rune_cast`, `bell_toll`, `ghost`...) from `tools/gen_audio.py`
  (`--only=name,name` writes just those). Mixing (28 Nov, `Sfx`): buses Music, SFX and UI under Master with a
  hard limiter at -1 dB; the options' two volumes set the buses. Twenty voices by priority (`Sfx.PRIORITY`,
  `pick_voice`): a free voice first, else the lowest priority that has played longest, never a higher one, so
  a crowd of hits cannot cut the boss's roar; a taken voice fades for 10 ms. `enemy_die` and `hit` play one of
  four files. Every co-op moment has a voice (`ArenaEvents`): down, revive, boss phase, fate, redraw, banish,
  level up, victory, the team shrine's result, one heart left; a hurt is pitched by seat.

## Economy retune (job E, 21 Nov): level-ups carry the power curve

`floor_tomes` is 0 by default: no spell tome falls from kills or powerups, and the party tome (pickup
`World.PK_TOME_PARTY`, one random owned spell level for every wizard) drops instead: every Lich, every elite
(`party_tome_elite` 1.0, a new Tuning row; was a 0.25 constant; the frozen list's 0.35 is applied by stage 5's first tune job) and 2% of urns (`party_tome_urn`). Floor tomes used to
evolve every spell by about 1:40; now the first evolution comes at about 4:00 to 5:00 from picks and party tomes.

- XP: `xp_per_level` 90 -> 55, so level 11 to 12 at 6:00 (was 8.7 without floor tomes).
- Spells: level 1 to 4 damage up about 20/15/8/3% in `Spells.STATS` (level 5 and evolutions unchanged), because a
  spell now sits at level 1 to 3 for the first minutes.
- Horde: `horde_rate_base` 2 -> 1.5, `horde_rate_per_min` 7 -> 5, `enemy_hp_per_min` 0.1 -> 0 and `enemy_hp_mul`
  1 -> 0.85 (compound `enemy_hp_growth` 1.14 kept). Job P: `enemy_hp_mul` 0.85 -> 0.70 and `enemy_hp_growth`
  1.14 -> 1.20 (a milder start, the same climb by minute 12; casual solo 5/6, veteran 4/6, four casuals 3/3). The bots' danger is a hump at minutes 3 to 4 (arrows, orbs,
  orcs before the first evolution); runs that pass the first Lich mostly win.
- Bosses: `boss_hp_mul` 3.5 -> 3.0 and `final_hp_mul` 3.6 -> 3.2, set with the act bosses and the eight enemies
  merged (solo casual bots: Bone Chandelier 1:16, Ghost Writer 1:36, Archlich 1:58; at the first try of 4.5 and 2.5
  they took 2:12, 2:57 and 2:10). A playtest's 18:00 cap is not a game rule: an Archlich fight past 2:57 counts as
  a loss in the bot tables only.
- Still open for the final balance job: solo bots that fall do so at 4:25 to 4:45, just before the first boss
  (2 of 6 veterans, 1 of 6 casuals). `horde_rate_per_min` 4.5 removes it but drops the pressure at minutes 3 to 5
  to about 2, under the target of 3 to 6.
- Party: `spawn_party_scale` 0.4 -> 1.0, `enemy_hp_per_player` 0.12 -> 0.3, `boss_hp_per_player` 0.3 -> 0.5
  (`Bosses.PARTY_HP` follows), `xp_party_scale` 0.8 -> 1.0 (party level within 1 of solo): four wizards' AoE overlaps, so without these
  a party saw almost no pressure and won every run.
- Bots value the party tome like a rare chest (`SmashBot.PICKUP_VALUE[15]` 4.0).
- Before and after bot tables: the job E hand-back (wave 2).

## Wave 3 spells and passives (BONE SPEAR, VIGIL CANDLE, JUSTICE, THE LOVERS)
- Rows: `World.SP_BONE` 6, `SP_CANDLE` 7, `SP_CLEAVE` 8 (`Spells.STATS`, `Spells.EVOS`); catalogue rows 24 to 31
  (`Upgrades.W_BONE`, `W_CANDLE`, `JUSTICE`, `LOVERS`, `E_BONE`, `E_CANDLE`, `W_CLEAVE`, `E_CLEAVE`). Their evolutions pair
  with a passive: the `Spells.EVOS` row names its key in `passive`, the catalogue's `requires` is the truth.
- BONE SPEAR: a "bolt" row with `pierce` `Spells.PIERCE_ALL` (a shot with pierce -1 never runs out), 220 px (speed x
  life). OSSUARY LANCE (with JUSTICE): each hit throws `splinter` splinters square to the spear (`SPLINTER_DMG` of
  its damage, `SPLINTER_LIFE` s, never the foe it came from, never splintering again).
- VIGIL CANDLE: cast kind "candle", a circle of kind `Spells.CIRCLE_CANDLE` (the snapshot's reserved `R_KIND`) of
  radius 32 (24 before job P; level 1 to 5 damage 0.8 to 1.0 a tick, was 0.8 to 1.6, so level 5 in a dense crowd
  stays under 60 dps; CONSECRATION's radius 28 -> 32) on the densest cluster within `CANDLE_RANGE` 60 px (else `CANDLE_AIM_DIST` along the aim); it burns on
  the rune circle's timer (`RUNE_TICK`). Every standing hero inside (the caster too) keeps `VIGIL_HASTE` cast speed
  for `VIGIL_AFTER` s (`Player.vigil`). CONSECRATION (with THE LOVERS): the light heals 1 heart every `heal_every` 10 s
  to the most hurt hero inside (`WorldCastCircles._light_heals`, a timer per caster that runs while her light burns).
- Cast speed: THE LOVERS (8/16/24% within `LOVERS_RANGE` 60 px of a standing ally, an apprentice counts; alone
  `LOVERS_ALONE` of it) and the candle add up (`WorldCasting._cast_speed`) and divide the cooldown multiplier, which
  still never goes below `Spells.CAST_FLOOR`. Without them the divisor is exactly 1, so old runs are unchanged.
- JUSTICE: a foe its holder slays (not a boss, not by a burst) bursts 6/12/18% of the time (`World.rng`, drawn only
  for a holder) for `JUSTICE_SHARE` of its max health within `JUSTICE_RADIUS` px. Bursts queue in `World.bursts`
  and go off after the runes (`WorldCasting._update_bursts`, `World.bursting` set), `EV_BURST`, source
  `Results.SRC_JUSTICE`. A boss takes a burst within the boss rule's room (below, § Relics; `uncast` on
  `WorldEnemies._damage_enemy`).
- Shot kinds: `Spells.shot_kind` (blocks of `SHOT_BLOCK` 6: the first six keep spell and spell + 6 evolved; BONE
  SPEAR is 12, evolved 18); clients decode with `shot_spell` / `shot_evolved`.
- Gate (`godot --headless --path . -s tools/tool.gd -- spell_dps --gate`): see the PR; `sim_horde` has a four-wizard
  row per new cast kind (`WAVE3_ROWS`: each wizard holds it evolved on top of the six at level 3).
- Card art: stand-in emblems `w_bone`, `w_candle`, `w_cleave`, `justice`, `lovers` in `TarotArt.EMBLEMS` (an
  evolution shows its spell's), `TarotArt.ARCANA` XI JUSTICE and VI THE LOVERS (paintings `cards/tarot/justice`,
  `cards/tarot/the_lovers` when they exist).

## Talk (hub and run chats)
- `game/logic/talk.gd` (`Talk`): the lines as data (`LINES`: speaker, condition, text) for the SHOPKEEPER, the CARD
  READER and MORVANE. `Talk.pick(speaker, context, rng)` returns `{id, name, portrait, text, rows}`; the context has
  `first`, `new_card`, `result` (loss or win), `act`, `seal`, `apprentice`, `lull`, `last`. `first` and `new_card`
  speak alone, a lull gets an act line, otherwise result, act, Seal and apprentice lines pool with `idle`. The line
  shown last (`last`) is skipped whenever another fits. Text is at most 2 rows of `Talk.TEXT_COLS` characters
  (`test_talk` measures them); portraits are the owner's `portraits/characters` keys (`_tall` in the box).
- `game/ui/dialogue_box.gd` (`DialogueBox`): portrait panel on the left, text box along the bottom, typed text,
  confirm completes then closes. A missing picture is a dark silhouette with the name.
- Sanctum: `Sanctum.SHOPKEEPER` (118,176) and `Sanctum.CARD_READER` (362,176) are things like the rest (walk up,
  confirm). The shopkeeper's box then opens the shop over the room (`SanctumView.shop`; back closes it). After
  a run (`G.last_run`, set by `G.finish_run`) Morvane speaks once on arrival. "First" and the apprentice line are
  remembered per session (`G.talk_seen`), a first visit is `Profile.runs == 0`.
- Run: `ArenaTalk.start` (called at EV_LULL; the World emits no EV_TALK) shows Morvane's line for the act in a small
  box at the top for 6 s. It takes no input. Shots: `--autotest --talk`, `--autotest --talk-lull`.

## Classes and races (job C1: logic, data, saves; design in `docs/classes_design.md`)
- Data: `Classes.ROWS` (key, name, role, hearts, weapon, skin, skill, threat, stat points, then the passive
  columns: walk, ritual, redraws, aura radius, aura WARD points) and `Classes.SKILLS` (the nova button's skills and
  their numbers); `Races.ROWS` (key, name, stat points, trait, build) and `Races.TRAITS`. Append only; saves store
  the keys, seats and the snapshot row carry the indices.
- Row 0 is HUMAN and MAGE, and nothing happens without a hero: a wizard gets a class only from
  `World.apply_hero(p, hero_dict)` (after `apply_meta`). Every Player field it sets (`threat`, `threat_k`, `skill`,
  `walk_mul`, `ritual_mul`, `aura_r`, `aura_ward`, `fury`, `reach_mul`, `safe_mul`, `luck`) is neutral by default,
  so a seat with no hero plays exactly as before (the pinned solo run and the golden sims are unchanged).
- `Hero` (`game/logic/hero.gd`): name, race, cls, school, look (skin + 4 x (hair + 6 x style)), level 1 to 20 (100 x
  level XP each), xp, points[6] (one per level past the first, at most 10 in a stat), sockets[3]. `stats()` is
  race + class + points at `Hero.POINT_VALUE` (MIGHT 2%, FOCUS 1%, SWIFT 1%, VIGOR 1/4 heart, WARD 1%, FORTUNE 3%
  gold) plus the socketed cards, capped by `Loot.STAT_CAPS`; `luck()` is FORTUNE x 0.2. `Hero.class_xp(seconds,
  bosses, won, mul)` = 10 per whole minute + 50 per boss + 150 for a win, x mul; `run_xp` adds the HUMAN's 5%. Not
  wired to the end of a run yet (comes with the screens).
- `Profile` version 2: `heroes` (1 to `MAX_HEROES` 8; a new profile has one) and `hero` (the active one). The socket
  calls (`socket_card`, `unsocket`, `socket_indices`, `sockets`) work on the active hero, and `bonuses().armor` is its
  cards, so the card album and a run play as before. A version 1 save becomes one HUMAN MAGE of school 0 (a v1 save
  never stored a school) holding the old sockets; top-level `sockets` is still written (a copy of the active hero's).
- Threat: enemies pick the wizard with the least distance / threat (`Player.threat_k` = 1 / threat^2 times the
  squared distance, exactly 1 at threat 1; both in `WorldEnemies._nearest_player` and inline in `_update_enemy`).
  `World.threat_spread` (largest / smallest threat) widens the contact test's reach so a threat pick never skips a
  nearer wizard in touch. A PROVOKE sets `Enemy.taunt` / `taunt_t`.
- Skills (`WorldPlayers._skill`, where the nova was; each spends a nova charge, emits `EV_SKILL` (slot, skill) and is
  sealed by THE HANGED MAN like the nova): NOVA as ever (mage, and every wizard with no hero); PROVOKE (enemies
  but bosses within 100 px taunted 5 s, knight unhurt 2 s); VOLLEY (50 px roll along her movement, unhurt 0.4 s, 12
  shots of her weapon fanned behind her); SANCTUARY (standing heroes +2 hearts, `EV_HEAL` (slot, hearts); the fallen
  within 80 px rise); AEGIS (heroes within 60 px unhurt 3 s, using `invuln`).
- Second effects (job B2, 28 Nov; CL § 47): from class level `Classes.SECOND_LEVEL` 5 (`Player.cls_level`) each skill
  adds its row's `second` (`Classes.SKILLS`, read by `Classes.second_value`; below 5 nothing changes). NOVA II: a
  mage's blast (`WorldPlayers._blast`: her nova, JUDGEMENT's) slows each foe it hits and leaves standing for `slow` s
  (`Enemy.slow`, FROST FAN's). PROVOKE II: a foe a level 5 knight holds takes `taken` more from every wizard while she
  stands (`WorldPlayers.provoke_taken` in `WorldEnemies._taken_mul`). VOLLEY II: its arrows pierce every foe
  (`Spells.PIERCE_ALL`, each foe once an arrow; `Shot.volley`, owner bit `World.SHOT_VOLLEY`). SANCTUARY II: the
  fallen rise within the second's `radius` (anywhere). AEGIS II: `Player.aegis_t` (in the state hash) runs the
  shield's seconds; at its end, if she stands, `_aegis_tick` bursts the nova's blast and push round her, free. Each
  calls `WorldPlayers._second`: the credit `Classes.second_key` (`nova_ii` ...) where it acts and `EV_SECOND` (63;
  slot, skill + `SECOND_FIRST` the first time this run). `EV_NOVA`'s b is its look (`NOVA_PLAIN`, `NOVA_FROST`,
  `NOVA_AEGIS`). Snapshot E_STATUS: `World.STATUS_TAUNT` (bit 23) while a PROVOKE holds a foe, `STATUS_EXPOSED` (bit
  19) while it takes more.
- Skill looks (`game/arena/draw_skills.gd`, `ArenaDrawSkills`, at every level): PROVOKE's crimson rings and an anger
  mark over each held foe; with PROVOKE II the mark is a red shield with a white down arrow and each hit on the foe
  throws a crimson spark. AEGIS's gold rim on each covered hero for its seconds (no fill; a level 5 paladin's swells
  white, then bursts as a small flash and two gold rings, the screen's wash capped at `AEGIS_WASH`). NOVA II: one
  frost ring, then a coat of ice (`draw_frost_coat`) and a snowflake on each slowed foe while its slow lasts. VOLLEY
  II's gold arrows and a gold slash through each foe one passes. SANCTUARY II's gold beam to each far fallen, a column
  of light on her and her DOWN word gone as she rises. A skill's unhurt seconds keep its heroes steady, not blinking
  (`skill_steady` in `ArenaDrawWorld._draw_player`). The first time in a run the effect's name replaces the cast's
  word over the hero, on a dark gold-rimmed plate with her seat's colour under it, drawn under the heroes; other words
  keep clear of the plate (`keep_banners_clear`, with the wizards' boxes in `Fx.keep_clear`). The results screen names
  each class level up as `P<n> <NAME> REACHES CLASS LEVEL <n>` and, crossing 5, the effect's words, on a gold plate
  with a II medallion (`ArenaResultsView.class_lines`); the hero sheet lists it under the skill's words and numbers,
  dim (FROM LV 5) before 5 and gold from it (`HeroSheet.second_words`).
- Bots: the arena's view-state `SmashBot.decide` reads the seat's class and level (`SmashBot.seat_class`, from
  `ArenaSeats._bot_input`), so films and the coverage robot play classes too. At level 5 a priest casts SANCTUARY for
  a fallen anywhere, a paladin AEGIS on `AEGIS_BURST_CROWD` foes within `AEGIS_BURST_R` (its burst), a knight PROVOKE
  on `PROVOKE_FOCUS_CROWD` in reach with a teammate within `PROVOKE_FOCUS_R` (someone must hit the foes that take
  more), an archer VOLLEY on `VOLLEY_PIERCE_CROWD` within `VOLLEY_PIERCE_R`, cornered or not. The mage learns nothing:
  the slow rides on the nova she casts to escape.
- Films: `--autotest --class=<cls> --class_level=5 --second[=SECONDS]` stages each effect as the coverage family
  `second` deals it (at SECONDS into the run, for its crowd) and shoots `second_<key>_a..e` after it acts, `_stage_a..c`
  after the staging, `_first_a/b` after the run's first and `_shield` for AEGIS's last moments, each on a frame drawn
  in the blink's shown phase; `--class_level=4` films the plain skill the same way. `--class2=<cls>` gives the second
  seat another class; `--class_up` books each seat's hero reaching the level, for the results (in memory only).
- Passives: mage +2 redraws; knight walks x0.94, archer x1.08 (`walk_mul`); a priest counts twice in a ritual
  (`ritual_mul`); a paladin's aura gives heroes within 50 px (her too) +8 WARD points (0.08, one aura, capped) in
  `hurt_player`. Traits: ORC +10% damage at 2 hearts or fewer (`_damage_enemy`); ELF magnet x1.25 (`reach_mul`: read
  by the spirit's magnet; the standing magnet in `WorldDrops._magnets` does not read it yet); DWARF
  STURDY "UNHURT 50% LONGER AFTER A HIT": `safe_mul` 1.5 multiplies the hurt safety a hit sets
  (`Classes.hurt_safe` in `WorldPlayers.hurt_player`; a WARD shrug keeps its own 0.5 s); FORTUNE's `luck` is not read by chests yet (`WorldDrops`).
- Weapons (job C2): a class weapon is a skinned entry of a spell row. `Classes.C_WEAPON` names the row and the hero
  holds that row's own Upgrades entry, so it levels and evolves like the row; `Classes.C_SKIN` names a
  `Classes.SKINS` entry: its name (cards via `Classes.card_name`, screens via `Classes.weapon_name`) and overrides
  (`range` px a bolt flies, `heal` hearts every `heal_every` s for a light, `dmg_mul` and `cd_mul` on the class
  weapon's damage and cooldown at every level, `knock_mul` on a sweep's knock-back; `WorldCasting._skin_mul` reads
  them for the class weapon only, so a BONE SPEAR or STARFALL from a card is the row as it is). `apply_hero` sets `Player.class_weapon`
  and `Player.skin` (-1 and "" without a hero, for a mage, and so for every spell picked up later); the logic reads
  them (`WorldCastBolts._cast_bolts`, `WorldCastCircles._light_heals`), the arena reads the snapshot's `P_CLASS` through
  `Classes.weapon_skin(cls, spell)` (`ArenaDrawFx._skin`), so no snapshot row changed. MAGE: the school's spell,
  unskinned. KNIGHT: CLEAVE, its own row (`SP_CLEAVE`, cast kind `sweep`: a `arc` 100 degree swing reaching `r`
  34 px along the aim when a foe stands in that arc, else toward the nearest foe it can reach, and it waits while
  it can reach none (`_sweep_dir` uses `_cast_sweep`'s reach test); every foe in it hit once, knock-back
  `SWEEP_KNOCK`, `EV_SWEEP` draws a steel arc); its catalogue row requires itself, so only a hero who starts with it is offered it. Its
  evolution WHIRLWIND (job K, `Upgrades.E_CLEAVE`: CLEAVE at level 5 and STRENGTH, the one passive no other
  evolution pairs with, so STRENGTH weighs `PARTNER_WEIGHT` only for a hero holding CLEAVE) swings a full circle
  (`arc` TAU) reaching 60 px, 10.2 damage every 0.7 s (24 every 0.55 s until stage 5's spread job, content list § 53), and strikes every foe in its reach (job C5, § DIES IRAE, WHIRLWIND, THE TOWER and JUDGEMENT).
  Before C5 it struck at most `most` 3 foes a swing, the nearest first, for 36: without the cap the full circle read
  900 dps in `spell_dps`' dense crowd, four times the other evolutions; with it and 48 damage 233, beside ASTRAL
  LANCE's 234. The damage had come down from 48 to 36 once the bot fought at WHIRLWIND's reach (`SmashBot._melee_r`
  reads the evolved reach) and a sweep reached wide bosses (its search is reach + `World.CELL`): solo knight, 12
  casual seeds and 6 veteran: 48 gave 12 and 5 wins, 36 gave 10 and 4 (0 wipes; the mage wins 6 and 5). `EV_SWEEP`'s
  b carries + 8 when evolved (as `EV_RUNE`); the arena draws WHIRLWIND's swing as a burst (`Fx._draw_whirl`). ARCHER: LONGBOW, the BONE SPEAR row as arrows,
  260 px (her VOLLEY's arrows too). PRIEST: HOLY LIGHT, the VIGIL CANDLE row, white with a cross; it heals the most hurt standing hero inside
  one of her lights (her too) 1 heart every 6 s of burning (`EV_HEAL`). PALADIN: SMITE, the STARFALL row as hammers
  of light. Job P's numbers (solo casual bots at WIZARD, 12 seeds: mage 9, priest 8, paladin 8, knight 7, archer 7 wins when
  tuned; mage 6, knight 6, archer 10, priest 5, paladin 8 after the audit fixes of #84 merged, so read a 12-seed
  table as plus or minus 2 to 3 wins; before, the four classes won 0 or 1 of 6):
  CLEAVE x0.7 damage (x1.2 since job K), x0.85 cooldown, x2.5 knock-back; LONGBOW x1.5, x0.5; HOLY LIGHT x1.3; SMITE x1.6, x0.55;
  hearts knight 9 (was 7), archer 5 (4), priest 6 (5); `Classes.C_HURT_SAFE`, the seconds a hit leaves a hero
  unhurt (`hurt_player`, was 1.1 for all): knight 2.0, archer 1.6, others 1.1; class stat points knight MIGHT 30
  FOCUS 10 (MIGHT 5 FOCUS 2 since job K, his damage moved into CLEAVE's skin and WHIRLWIND), priest MIGHT 25.
  CLEAVE's row (only a knight is offered it) grows to 10 damage every 0.7 s at level 5 (20 until stage 5's spread job, content list § 53; 12 every 0.8 s before job K). `spell_dps --clear` prints each class's weapon with its skin and its
  class stats (a HUMAN of class level 1): every one within 15% of the mage's ARCANE BOLT.
- Developer flag: `--hero=<race>,<class>[,<school>]` (keys, names or indices; school a Wizards index, name or title)
  gives every local seat that hero (`Arena._ready`, after `apply_meta`). Nothing happens without it.

## Apprentices and seats
- Roster (`game/autoload/net.gd`): a row is `{slot, peer, device, wizard, ai, away, ...}`. `Net.add_apprentice()`
  seats an apprentice (device `G.DEV_AI`) at the lowest free seat and returns it (-1 full, a client, or in a run);
  `Net.remove_apprentice(slot := -1)` removes that one or the highest. A joining human (local or LAN) takes the
  highest apprentice's seat, keeping its wizard. `Net.kept_apprentices` (their wizards) seats them again in every
  `start_offline` and `host_game` of the session. A human seat whose device is silent for `Tuning.seat_silence`
  (5 s: no input packet or once-a-second hello from a LAN seat, an unplugged local pad; never the keyboard, never in
  scripted runs) turns `away` (`Net.check_silence`): `seat_builds` and the arena make its `World.Player.ai` true and
  the host's `my_slots` leaves it out, so the World plays it, until its device speaks again.
- World (`game/logic/world/apprentices.gd`, `WorldApprentices`, numbers in Tuning's "Apprentices" rows):
  `with_inputs` gives every ai wizard with no input a `SmashBot` (see `docs/bots.md`); `WorldLevels` takes its
  card at once (`Upgrades.best_pick`); damage x `apprentice_damage`
  (`WorldEnemies._damage_enemy`), party weight `apprentice_scale` (the horde, `pscale`, and the XP a level
  needs, `xp_needed`); `may_take` keeps chests, tomes, cards
  and (unless at `apprentice_potion_hp` hearts or fewer with no standing human hurt) potions off it; `payee` sends
  its coins and gems to the nearest human; shrines take no bet from it (`WorldShrines._update_shrines`), so it never
  draws a fate; `gets_up` raises it free after `apprentice_up_time` down, never under DARKNESS
  (`seal_ritual > 1`). Enemy and boss health count an apprentice as `apprentice_scale` of a wizard too
  (`World.party_weight`, `Bosses.party_share`). The run ends when no human can return (apprentices play on alone only with no human seat);
  a human down on her last life with nobody standing ends it even when an apprentice would get up soon (kept on
  purpose: an apprentice is a helper, not a second life). A human seat gone silent (`Player.away`) is played like
  an apprentice but never gets up free and keeps her queued draws; when a seat changes hands `Arena` resets
  `last_bomb` so the bot's and the hand's Nova counts never mix.
  `World.remove_player(slot)` (a LAN leaver) keeps her score and kills in `total_score` and `total_kills`.
- Input: keyboard seat 2 (`G.DEV_KB2`): arrows move, right Ctrl fires the way it faces and confirms, Enter is its
  nova, I opens its tray (O redraws, 8, 9, 0 pick); while it is seated the arrows are its own (`PlayerInput.key_device`). Right Ctrl is told from the left by
  key events (`PlayerInput.note_key`, fed by `G._input`).
- Button pictures (`game/ui/glyphs.gd`, `Glyphs`, static; data in `PlayerInput.BINDINGS`, which every read goes
  through): every prompt is a hint line of `Glyphs` parts drawn as the device family's own picture (keyboard,
  keyboard seat 2, Xbox, PlayStation, Switch; touch draws the keyboard's and says TAP). The family is the device that
  pressed last (`Glyphs.table_family`) unless the screen is told whose it is (`Glyphs.seat_family`). Every lobby
  prompt is such a line: the footer, the leave question, invite, join, P1's add and remove hints
  (`LobbyRules.add_hint()` / `remove_hint()` return `[action, words]`, drawn with the family of P1's device), the
  join board, the tale and the name board. The results page prompt is `[confirm, DAMAGE]` or `[confirm, CONTINUE]`
  (touch keeps TAP FOR DAMAGE / TAP TO CONTINUE), the second page's line of presses under the roads
  `ArenaResultsView.ROAD_HINT` (a LAN guest's `GUEST_HINT`; "The table between runs"); the pause menu has its own foot
  line, and the Book of Deeds its key line. Under Steam Input and on a Steam Deck the engine reports `Steam Virtual Gamepad`, so the player gets Xbox
  pictures; only a `Platform` call can mend that.
- Lobby (`game/ui/title.gd`; what a press does is `LobbyRules.decide`, pure, tested in `test_lobby_rules`): player 1's
  (the first seat's) Y or + adds an apprentice, X or - removes one, START (or Enter) begins the run, A never starts it.
  An unseated device's A / fire / START joins ("A/ENTER: JOIN"); its back, X and Y do nothing. Back from player 1
  leaves the lobby at once when no other human holds a seat, else asks "LEAVE THE LOBBY?  ENTER/A: YES  ESC/B: NO"
  (only player 1's device answers; back or NO closes it). Back from another seated device frees only its seat
  (`Net.remove_local_device`: nobody shifts, the next device takes the free slot). SELECT or I calls
  `Platform.invite_friends()` (Steam's Remote Play Together invite; a no-op without Steam). An apprentice's seat says
  APPRENTICE over a dashed hem, an away seat AWAY. Player 1's two hints name the key of its own device
  (`LobbyRules.add_hint`, `remove_hint`): the lowest free seat, the one the next apprentice takes, shows
  `+: APPRENTICE` (a pad: `Y:`), and the last apprentice's seat swaps its name with `-: REMOVE` (a pad: `X:`) every
  `SEAT_HINT_SWAP` 2 s; a LAN client sees neither. Shots: `--autotest --seats`.
- Sanctum hub: the device that walks it (`G.local_devices[0]`, else the keyboard; with the table held, this machine's
  lowest seat's) alone leaves it with back; the portal seats the same device as player 1, or, with the table held,
  opens the lobby with every seat still in ("The table between runs").
- LAN fixes: run-ending and saved-data events (`Net.RELIABLE_EVENTS`) go by reliable RPC (`Net.send_events`,
  channel 3), the rest stay on the snapshot; a client that sees the host's game-over phase for 1.5 s without them
  ends the run itself. The ENet throttle is off on connect. The host answers every join (`_refused`: another join key
  (`Net.join_key`: the version and every row width of the snapshot), a run on, full), hides other keys from discovery
  and refuses connections during a run (between runs its door is open again: `Net.end_to_lobby`). A remote input
  packet must be 6 or 8 finite numbers (`Net.clean_input`), and `WorldPlayers._update_player` drops a non-finite one.
  A guest leaves the results' table with back and otherwise follows her host's road (`Net._wait_at_table`); a host
  leaving tells clients to go to the title and closes 0.25 s later, and a client closes its side quietly when the
  message comes.

## Heroes in a run
- Lobby: every human seat holds a hero. `Net.seat_heroes` (device -> index into `Save.profile.heroes`, -1 a guest that
  earns nothing) is this machine's; seat 1 starts on the active hero, the others on the first no local seat holds.
  Left/right step the free heroes (then the guest when heroes < local seats: `Net.step_seat_hero`), H or the right
  bumper opens `HeroRoster` for that seat's device (`Net.set_seat_hero` on a pick, `refresh_seat_heroes` after).
  The roster row gets `hero` (the cleaned `Hero.to_dict`, `{}` for an apprentice) and race, cls, look, cls_level
  from it; a LAN client sends its seat's hero by reliable RPC (`_submit_hero`) and the host cleans it with
  `Hero.from_dict`. The seat's `wizard` is only its colour (a mage prefers her school's).
- Guests differ by seat (`Net.GUEST_PRESETS`, `Net.guest_hero(slot)`, `Net.hero_at(idx, slot)`): slot 0 HUMAN MAGE, 1 ELF ARCHER, 2 DWARF KNIGHT,
  3 ORC PRIEST, level 1, no cards, named after the class; a guest is still stored nowhere and earns nothing (index -1).
  `--autotest --players=N --seat-heroes` seats heroes in a scripted run (`Net.force_heroes`); `--heroes` is the Sanctum's mirror shots.
- Seat rim: a hero drawn from her picture gets `Still.draw_rim` under it (1 px in `G.player_color(slot)` lightened 0.3, 1 px
  `Sprites.OUTLINE` outside, built once per picture from its alpha, `Still.rim_textures`); an apprentice's is `ArenaDrawWorld.RIM_AI_ALPHA`.
- Scripted runs (`Flags.is_scripted_run()`) seat no heroes (`Net.force_heroes` is the test seam), so autotest, bot and
  sims play as before; `Arena._ready` applies each row's `hero` after `apply_meta`, `--hero=` still overrides local seats.
- Class XP: `Net._start` sets `G.run_heroes` (`Net.played_heroes`: local human seats' saved heroes, once each);
  `G.finish_run` passes them as `run.heroes` (empty when scripted) and `Profile.finish_run` gives each
  `run_xp(seconds, liches, won, seal mul)`. Levels gained: `Profile.last_hero_levels` and `G.last_run.hero_levels`.

## Hero screens
The Sanctum's MIRROR (`Sanctum.MIRROR`, left of the portal) opens `HeroRoster` (`game/ui/hero_roster.gd`, over `Save.profile`; it takes all input and draws over the hub like the card album). The roster lists up to `Profile.MAX_HEROES` heroes and has four actions: PICK (makes the row the active hero, `picked` = its index, closes), SHEET (opens `HeroSheet`), NEW HERO (opens `HeroBuilder`; hidden when full) and DELETE (hold confirm `HOLD_TIME` s; never the last hero). `HeroBuilder` steps RACE, CLASS, SCHOOL (mage only: the four `Wizards` spells), NAME (Ouija board), confirm; it adds the hero, makes it active and saves. `HeroSheet` shows level and XP, hearts, the six stats by source (race, class, spent, cards), spends points (`Hero.spend_point`), weapon and skill numbers, the race trait, the three card sockets and runs and wins. All three save through `HeroSheet.save_now` (nothing in a scripted run). Portraits come from `assets/art/portraits/heroes/hero_<race>_<class>.png` through `Art`, with `DialogueBox.draw_stand_in` when a file is missing. Each screen has `active`, `open`, `handle(event) -> bool`, `update`, `draw(ci, t)`.
Autotest: `xvfb-run -a godot --path . -- --autotest --heroes --out=<dir>` shoots the Sanctum with the mirror, the roster, each builder step, and a sheet.

## Class play for bots and apprentices (21 Nov)
- `SmashBot` plays a hero's class when `Player.skill` is not NOVA (`_class_play`; details and numbers in
  `docs/bots.md` "Class play"): tanks guard the ally under the thickest crowd, the priest keeps the most hurt ally in
  her light, the archer keeps range, and the nova button's skill is used for what it does. No hero, or a MAGE: as
  before (pinned in `test_smash_bot`).
- Apprentices: `Net.add_apprentice` (via `_add_to_roster`) gives the new seat `Net.apprentice_class()` (first missing
  of tank, healer, ranged, damage; `Net.APPRENTICE_ROLES`), `race` 0, `cls_level` 1; `World.new` copies them from
  `seat_builds`, and `WorldApprentices.take_class` (the first `with_inputs`, once: `World.classes_taken`) applies
  the level 1 HUMAN hero. A human taking an apprentice's seat clears its class fields. Every roster change outside
  a run deals the apprentices' classes again, humans counted first (`Net._fill_apprentice_roles`, from
  `_push_roster`), so a human who picks another hero or joins never leaves two tanks and no healer.
- `tools/playtest.gd`: `--party=persona[:class[:race]],...` and `--hero=class[:race],...`; a `skills` line.

## The last of the 19 Nov bug audit (21 Nov)

All 35 verified findings are closed; 30 were fixed along the way by the wave 1 and 2 jobs. The last five:
- The Lich aims its volley from the muzzle (16 px up) at a wizard's hit centre (6 px up), so one standing beside
  it is hit (`BossLich.think`).
- Knockback an enemy carries adds up only to `Bestiary.KNOCK_MAX` (280 px/s, times its heft): one nova still
  pushes in full, a crowd of hits no longer throws an elite to the wall or pins the Lich (`_damage_enemy`).
- An orc's charge ends on its timer only; the wall test that ended it also ended every charge in the bottom 7 px.
- The Lich summons nothing once the run is lost.
- A card still on the floor when the Archlich dies is taken for the party (`Bosses._pay_floor_cards`: the slayer,
  else the nearest standing human, then a standing apprentice).

The golden run of seed 21 changes from 60 s on (the knockback cap and the orc's charge), as meant.

## The Book of Deeds (21 Nov)

Achievements you can see and are paid for, without Steam. Files: `game/logic/achievements.gd`, `game/ui/deeds_book.gd`,
the deeds parts of `profile.gd`, `Sanctum.DEEDS` and `sanctum_view.gd`, `results_view.gd`.
- **Catalogue.** `Achievements.LIST` rows are `[api, name, description, crystals, secret?]`: the first 14 are
  Steam's (order and names fixed), 51 more follow, 65 in all (win with each class and race, the tank/healer/ranged
  trinity, every other evolution (RUNE CIRCLE's is Steam's THE KEY OF SOLOMON), the two act bosses, ARCHMAGE and
  Seals I to VIII, revive, kill, hero level, card and secret totals, apprentices only, a fast four-hero win; CL § 50's
  eleven: party level 5, five runs lost, both evolutions of one spell, Overtime to +10:00, a won Daily Draw). Rewards
  5 to 50 crystals. A row past the 14 has its rule in `Achievements.RULES` (`api -> [kind, argument, evolution id?]`,
  checked by `_rule_met`; `evo` takes the spell and which of its two evolutions, 1 when left out); numbers are named
  constants there.
- **`Achievements.earned(record, won, seconds, party = {})`** returns every api name the run (and the profile's
  totals) earns. `party` keys, all optional (a missing fact earns nothing): `classes`, `races` (one per hero a person
  plays, apprentices left out, built by `Achievements.party_of` from the snapshot), `seal`, `daily` (the run was a
  Daily Draw, `Profile._book_deeds`), and the totals `Profile.deed_facts()` adds: `revives_total`, `kills_total`,
  `hero_level` (highest class level), `cards`, `secrets`, `runs_lost` (runs - wins), `evos` (every evolution the
  profile has taken). From the record: the party's level (its highest `level` stat) and Overtime's seconds
  (`record.overtime.secs`). Apprentices are `record.ai`. A win at a Seal counts for every step below it. Only the
  Lich Lord and the Archlich were already deeds (LICH, ARCHLICH needs a win); no new deed for the Archlich.
- **Saved.** `Profile.deeds` (api name -> true, in the order earned) is saved as a list; an old save has none,
  and a name this build does not know is kept (`deeds_earned()` counts the catalogue's only). `finish_run` books
  the new ones after the totals and hero XP, adds their crystals to `crystals` once (the return value stays the
  run's own pay) and sets `last_pay.deeds` (api names) and `last_pay.deeds_pay`. A run dictionary with no
  `results` earns no deeds. `Platform.finish_run(record, won, seconds, party)` still sends every earned name.
  `Profile.evos_taken` (evolution key -> true, saved as `evos`) grows with each run's evolutions (TWO ROADS).
  AFTER HOURS is booked at Overtime's end (`finish_overtime` -> `Achievements.overtime_deeds`, `_earn_late`: paid,
  first in `last_pay.deeds`), the win having been booked when Overtime began.
- **Old saves.** On load (`Profile._read_deed_record`) the evolution deeds a profile holds count as taken, and a save
  with no `evos` key (written before CL § 50) gets what its record proves, paid once (`Achievements.proven_deeds`):
  THE FIRST PAGE for any win, THE TOWER REMEMBERS for five runs lost or any win (so a profile that had won keeps THE
  STAR and JUDGEMENT open), AFTER HOURS for an Overtime best of 10:00, TWO ROADS for both roads of a spell. A save
  that never won and lost fewer than five runs has THE STAR and JUDGEMENT shut until earned.
- **Results screen.** Under the pay line, `Achievements.result_lines`: "DEED: NAME +N", three lines at most in all, the
  last "+K MORE DEEDS" when they do not fit; with deeds the ending line gives way (`ArenaResultsView.DEED_*`). A deed
  that opens something on the unlock track (`Profile.OPENS`) is named first and says so after it in green ("THE
  STAR OPENS", `Achievements.opens_words`, shortened to "A AND N MORE" in `RESULT_CHARS`; drawn by
  `DeedsBook.draw_result_line`). The lines ring once as they appear (`DeedsBook.deed_chime`: a coin, and a card
  turned when one opens something).
- **The station.** `Sanctum.DEEDS` (a lectern at 338,112; a plain rect stand-in, `_draw_lectern`) opens `DeedsBook`
  (`active`, `open(profile)`, `handle`, `update`, `draw`): 12 rows on view, up/down move, left/right a page, back closes,
  earned rows gold with a tick, locked dim, locked secrets `???`, the selected description at the bottom. A deed
  that opens something has a small card before its pay, and the panel's third line says what ("OPENS JUDGEMENT",
  "OPENED THE STAR": `DeedsBook.opens_text`, never for a hidden secret).
- Shots: `xvfb-run -a godot --path . -- --autotest --deeds --out=<dir>` (the first page, scrolled, and the last page
  on THE FIRST PAGE earned and THE TOWER REMEMBERS locked); `--deeds-video` walks down the last page for a film; the
  results lines show on `--autotest --players=2 --end=20:win`. `--deeds-held=all,-EVO_LODESTAR,LEVEL_5` sets the
  in-memory profile's deeds for any autotest run ("all", "-API" drops one).

## Results: damage by spell, first-visit lines, deleted heroes (21 Nov)
- **Damage page.** `Results.damage_rows(slot, limit)` -> `[source, damage, share]`, most damage first, ties to the lower
  source, shares in whole percent (rounded down, so at most 100 together), sources under `MIN_SHARE_PCT` dropped, at
  most `DAMAGE_ROWS`. `Results.source_name(src, cls)`: the class weapon's own name, a spell's name, NOVA / ORBIT / JUSTICE.
- The first page has no room (columns, moments, pay, deeds), so the fire press that used to leave goes to the DAMAGE page
  first (`Arena.results_page`, `ArenaResultsView.next_page`; the first page's hint reads PRESS FIRE FOR DAMAGE when any
  wizard has rows) and leaves from there. Shot: `--autotest --players=N --end=40:win` also writes `results_damage.png`.
- **Footer crystals** are `Profile.run_gain(earned)`: the run's pay plus the deeds' (`last_pay.deeds_pay`).
- **First visits** are saved: `Profile.talked` (`first_time(key)`, `first_key(speaker)`), written by the Sanctum when a
  greeting is told (nothing in a scripted run); old saves load with none.
- **Deleting a hero** shifts held indices: `Profile.index_after_removal` is the one rule; `Profile.remove_hero` applies it
  to the active hero, `Net.hero_removed(i)` to every local seat (a seat that held her takes the first free hero).

## Figures from still pictures, icons and scenes (21 Nov)
- **Groups.** `Art.GROUPS` gained `sprites`, `icons` and `scenes`; they are found like the others (`Art.find`), and
  `Art.wanted()` lists every name (`Still.names()`, `Still.icon_names()`, `Art.SCENES`). `Art.drop_root` (the
  autotest flag `--art=<dir>`) is a folder searched before all others, for art shots with test pictures.
- **`Still`** (`game/art/still.gd`) is the one place: `hero_name(cls, ai)` (apprentice picture, else the class's, else
  "" and the code sprite stays), `enemy_name(type, final)` (`enemy_<key>`, `boss_<key>`, `enemy_archlich`), `draw`
  (the figure, `motion` applied, hit flash as a white copy), `draw_static` (hub pieces), `icon`/`draw_icon`,
  `draw_scene`, `deed_icon` and `DEED_MARKS` (the Achievements.RULES kind -> win, slay, time or secret mark).
- **`Still.motion(t, moving, facing)`** is pure: `{off, lean, squash}`. Walking: a bob (`WALK_BOB` px at `WALK_RATE`) and
  a lean toward the facing (`LEAN_MOVE` plus `LEAN_SWAY`); standing: a breath (`BREATH`, share of height). Sizes are
  rounded to whole pixels, so the figure steps rather than blurs.
- **Callers.** Arena heroes `ArenaDrawWorld._draw_player` (seat ring and pip kept, no staff) and the spirit
  `ArenaDrawFallen._draw_spirit`; the hub walker `SanctumView._draw_wizard`; monsters and bosses through
  `EnemyView.draw_still` from `ArenaDrawEnemies._draw_enemy` (pose offsets and tints arrive in `feet` and `mod`); hub
  `_draw_lectern`, `_draw_mirror`, `_draw_npc`. Icons: `ArenaHud.build` slots, `TarotArt.emblem` (level-up cards,
  tray, results awards), the builder's class and race rows, the Book of Deeds marks. Scenes: builder, sheet, album,
  deeds (drawn again inside the frame, `Still.SCENE_INNER`) and the lobby (`Title._draw_front`).
- Tests: `tests/unit/test_still.gd`. Shots: any autotest mode with `--art=<dir>`.

## Release builds and debug flags (B4)
- `Flags.args` drops `--autotest`, `--capture`, `--scripted`, `--dev` and `--hero` (`Flags.DEBUG_ARGS`) unless the engine is the editor, a debug build or the export has the feature tag `playtest` (`Flags.debug_args_allowed`, `without_debug_args`). `--smoke` works in every build and counts as a scripted run (no player data written). `game/main.gd` starts the autotest and `game/debug/smoke.gd` from `Flags.args`, so a release ignores `--autotest`. The film's flags `--timeline`, `--draw=A-B[,..]|none` and `--quit-after-end=S` (`AutotestFilm`, `tools/film.sh`) ride on `--autotest` and are dropped with it.
- Desktop packs hold the game only (`exclude_filter` in all four desktop presets: tests, realm, docs, tools, .github, build, game/crowd, *.md/*.py/*.sh). `game/debug/` stays: Tuning and the autotest preload live there. Pack is beside the binary (`embed_pck=false`).
- Presets: "Windows Desktop", "Linux" (release) and "Windows Desktop Playtest", "Linux Playtest" (tag `playtest`). The Windows version fields are `G.VERSION + ".0"`; `test_flags` fails when they drift. How to build and read the smoke line: `docs/release_build.md`.

## Credits and licences
- `Credits` (`game/logic/credits.gd`, pure) turns facts into the roll: `roll(maker, pictures_by, has_sentry, version, components)` gives `[kind, text]` rows (`HEAD`, `LINE`, `GAP`). `MAKER` and `PICTURES_BY` are empty until the owner gives them; an empty one leaves its whole section out. Text is upper-cased and glyphs `PixelFont` lacks become spaces. `fit(text, px, scale, tail)` is the one rule for a long line: the text is cut with `..`, the tail (a component's `, LICENCE`) stays whole. `MAX_PX` 448 holds today's engine list uncut; `test_credits` fails when an engine update brings a longer name.
- The engine's third-party list is never typed: `CreditsView.open()` passes `Engine.get_copyright_info()` (one `NAME, LICENCE` line per component; the engine's own row is left out because BUILT WITH names it) and `Engine.has_singleton("SentrySDK")` (the test `Crash` uses) for the crash-report section.
- `CreditsView` (`game/ui/credits_view.gd`, the title's CREDITS board): scrolls by itself, stops at the end; up/down/wheel scroll by hand and stop the automatic scroll (`scroll_to`); B, ESC or a click leaves. The title leaves its version label off the two boards whose frame reaches that corner (CARDS, CREDITS). Shots: `--autotest --credits` saves `credits.png`, `credits_licences.png`, `credits_end.png`.
- The built game's full texts are `THIRD_PARTY_NOTICES.txt` (`tools/notices.gd`); the sentry-native and Crashpad texts come from `tools/notices/` (`SOURCES.md` lists URL, ref, date, sha256).

## The catalog's stage 3 rows (job A3: spell + arcana pairs, held arcana, shut rows)

- Pairs. Every evolution needs its spell at level 5 and one arcana (a PASSIVE row) at level 1, never another
  spell; the chart is `docs/content_list.md` § 37 and the truth in code is the catalogue's `requires`. Today's
  nine: ASTRAL LANCE with THE MAGICIAN (`quick`), THUNDERFIRE with THE TOWER (`nova`), BLIZZARD with TEMPERANCE
  (`regen`), TEMPEST with THE CHARIOT (`swift`), COMET RAIN with THE HERMIT (`wisdom`), SEAL OF SOLOMON with THE
  MOON (`magnet`), OSSUARY LANCE with JUSTICE, CONSECRATION with THE LOVERS, WHIRLWIND with STRENGTH.
  `Spells.passive_partner(spell, evo)` and `Upgrades.partner_row(spell, evo)` name the arcana of either
  evolution; `Spells.partner` and the `partner` key are gone.
- Twelve new rows at catalogue indices 32 to 43 (`Upgrades.PRIESTESS` .. `E_BLADES`): four arcana, HEX and SPIRIT
  BLADES (`World.SP_HEX` 9, `SP_BLADES` 10, `Spells.COUNT` 11), the four schools' second evolutions
  (`Spells.EVOS2`) and the two new spells' evolutions. Ten of the twelve are on `Upgrades.UNBUILT` (job A4 built
  THE STAR and THE EMPRESS, § The cast hooks): never available, never counted in a pair, never planned for by a bot;
  a spell with no caster casts nothing (`WorldCasting._cast`). `WorldGrants.give` is the one path past the list, and
  the job that builds a row takes it off. An arcana of two spells (STRENGTH: WHIRLWIND and GREEK FIRE) completes
  either pair.
- THE TOWER (`nova`, 3 levels) and JUDGEMENT (`life`, 2 levels) are PASSIVE rows that take an arcana slot; a pick
  still gives the charge or the life at once, and no row is INSTANT any more. Job C5 built THE TOWER's refill and
  JUDGEMENT's blast and gave the cards their words, NOVAS REFILL and +1 LIFE, BLAST (§ DIES IRAE, WHIRLWIND, THE TOWER and JUDGEMENT).
- Shut rows (`docs/stage3_brief.md` § 4.3). `World.locked` is the table's mask, from `apply_meta`'s `"locked"`
  (`Profile.locked_rows` through `Save.run_bonuses()`); it goes into every wizard's `banned`, and `apply_hero`
  takes a hero's own class weapon, that weapon's arcana and its evolution out again (`_open_own_rows`). The
  snapshot carries the mask as `"lk"`. A scripted run has no mask.
- `Upgrades.row_name(idx)` is the name a tray row writes: the full name, or without its leading `THE ` when
  wider than `TarotArt.ROW_TITLE_CHARS` (HIGH PRIESTESS). A class skin's own name still wins.
- Bots. A casual bot (damage first) takes the arcana that completes a pair ahead of everything but an evolution
  once the pair's spell is at level 3 (`SmashBot.PAIR_FROM_LEVEL`, `_pair_spell_level`); before that the arcana
  counts for what it does alone, because taken early it costs her the spell levels that carry the first minutes
  (two casual bots: 1 of 4 runs won when they took it at once, 4 of 4 with the rule, as before the pairs). A novice
  takes it as the shiniest card, and a veteran never plans for an unbuilt evolution or for the other road of a
  spell she has evolved (`SmashBot._plan_open`).
- `Sprites.SPELL_COLORS` and `SPELL_DARK` have one entry per spell (11).

## The cast hooks (stage 3, job A4: THE STAR, THE EMPRESS, the damage hooks, the use counters)
- Four hooks every cast and every hit reads (`docs/stage3_brief.md` § 4.5); a later card changes a hook, never a
  caster. `WorldCasting._missiles(p) -> int`: THE STAR's value at her level (1 / 2), 0 without her or with no wizard.
  `WorldCasting._area(p) -> float`: THE EMPRESS's (1.1 / 1.2 / 1.3), 1 without her. `WorldEnemies._dealt_mul(w,
  src) -> float`: STRENGTH and WANDS (`Upgrades.damage_mul`) x (1 + might + the shop's damage + an ORC's fury) x an
  apprentice's share, in the order of operations it always had, x THE DEVIL's (job C1); 1 with no wizard.
  `WorldEnemies._taken_mul(w, e) -> float`: a hex's (job C1, § HEX, EVIL EYE and THE DEVIL), 1 on a foe no hex holds
  (PROVOKE's second effect later). `_damage_enemy` multiplies a wizard's hit by both and by nothing else.
- Missiles. `WorldCasting._cast` hands every caster the spell's count plus `_missiles` (an evolution's count too):
  bolts (the fan's, the stars, the spears), the jumps of each chain (TEMPEST's two chains each), rune circles and
  candle lights (each on a cluster no circle of the cast covers). A sweep sends none: half its arc grows by
  `Tuning.star_sweep_arc` (0.5, group Casting) of itself per missile (`WorldCastSweep._sweep_half`). A caster
  returns how many it sent in the units of its count (a chain: the most foes one chain struck; circles: those
  placed; a sweep: its count), and a new caster must too.
- Areas, read through `_area` at the cast or at the hit, never in `Spells` data: a blast's radius and the reach its
  bonus fades over (FIREBALL, THUNDERFIRE; THUNDERFIRE's zap reach is not an area), COMET RAIN's frost burst, an
  OSSUARY LANCE splinter's flight (`SPLINTER_LIFE` x area), a rune circle's and a candle light's radius (never their
  life; the clusters they are placed on, the light's haste and heal and the Seal's pull follow the radius), a
  sweep's reach (`_sweep_reach`, where it waits too). JUSTICE's burst is not one of them.
- What is drawn follows the World: `EV_EXPLODE` carries the scaled radius (the arena's ring and flashes follow it,
  and the scorch is `ArenaEvents.BLAST_SCORCH` px times that radius over `Spells` FIREBALL's `blast`; the `fx_blast`
  ball is a fixed sprite), `EV_FROST` and `EV_RUNE` theirs, a circle's snapshot row its `r`, and `EV_SWEEP`'s `a` is
  `Vector3(angle, reach, half arc)` as swung. `test_the_arena_draws_the_sizes_the_world_used` feeds the arena those
  events and checks what it draws.
- Their looks (job C6). THE STAR's missiles on a bolt cast fly at foes of their own (`WorldCastBolts._star_aims`: one search a
  volley, the nearest foes outside the volley's own cone, within `Tuning.star_seek_range`; none left: they join the
  fan as before) and carry `Shot.star`: the snapshot's shot owner column is slot (`World.SHOT_SLOT_MASK`) + `SHOT_STAR` +
  `SHOT_WIDE` (a splinter on the stretch she added to its flight). `EV_CAST`'s b adds `CAST_STAR`, `EV_ZAP`'s `ZAP_STAR` x the
  jumps she added. THE EMPRESS: `EV_EXPLODE`, `EV_FROST`, `EV_RUNE`, `EV_SWEEP` carry the size without her as
  `World.AREA_PLAIN` x px in b (`WorldCasting._band_bits`), a circle row in its owner column; the arena draws the band
  from it (`Fx.band`, `ArenaDrawWorld._draw_rune_band`). She is dealt only with a row of `Upgrades.AREA_ROWS`
  (`Upgrades.held_needs`; `SmashBot._dealable`). Floating words sit on their own layer over every sprite and stack by
  `Fx.word_rect`; an empty seat draws nothing in the HUD (`ArenaHud.seat_tag`).
- THE STAR and THE EMPRESS are off `Upgrades.UNBUILT` and dealt like any arcana; their evolutions are LODESTAR
  (job C3) and DANSE MACABRE. Bots: `SmashBot.PASSIVE_TASTE` star 32, empress 22, by what each
  adds in a crowd of 40 (the A4 balance review: THE STAR I adds ARCANE BOLT +34%, FIREBALL +49%, RUNE CIRCLE +28%;
  THE EMPRESS I adds FIREBALL +16%, RUNE CIRCLE +13% and nothing to the bolts, chains and stars). Both under THE
  MAGICIAN, since a slot filled early is one STRENGTH or a pair's arcana cannot have. Measured (two casual bots, 100
  runs each on GitHub, seeds 1-100): main won 82; with both dealt and tastes star 36 / empress 40, 56; with both
  dealt and never taken, 69. A card that completes no pair thins the hands, and the deck grows all through stage 3:
  the balance pass tunes for it with the numbers in hand. Not built yet: their D rows, and THE STAR's S row on the
  bone loadout (`sim_horde` with four wizards holding THE STAR II went over the step budget on the bone and vigil
  loadouts in the A4 cost review; job C4 made `_place_circles` count once a cast and built the vigil row,
  `horde_vigil_star2_4p`). Unlocks
  (content list § 39): THE STAR opens with the deed LEVEL_5 (THE FIRST PAGE)
  and JUDGEMENT with FALLS_5 (THE TOWER REMEMBERS), shut on a new profile; THE EMPRESS opens only with THE DUELLIST'S DECK (`Profile.OPENS` `deck_blades`, on
  sale since #321), so a profile locks her (`locked_rows`, `World.apply_meta`) until it buys the deck. Scripted runs, bots and tools have no mask (brief § 4.3) and deal both.
- Use counters (`Results.use`, § 4.4), at the event, never at a hit or once an enemy in a step's loop: `quick` a
  cast whose cooldown THE MAGICIAN shortened (not one the cast floor holds; `_auto_cast`), `lovers` a cast with an
  ally near (`_lovers_near`), `star` a cast that sent more than the spell's own count, `empress` a cast of a spell
  with an area (`_has_area`), `justice` a burst (`_update_bursts`), `power` a kill by her (`_kill_enemy`), `swift`
  each game second in which she moved, credited at its turn (`WorldPlayers._update_player`; `Player.swift_moved`
  holds it), `regen` a heart TEMPERANCE gives back, `magnet` a gem THE MOON starts to pull from beyond
  the reach she would have without it (`_update_pickups`: a gem not yet flying at the magnet's speed; never in a lull
  or a gem rush, when every reach is the floor; marked at the pull's start in `Pickup.moon`, credited when she takes
  it in `_collect`, never when another wizard does), `wisdom` a gem whose rounded XP THE HERMIT raised (`_collect`; at x1.15 no gem under 4 XP is raised), `nova`
  a charge THE TOWER gives back (`WorldPlayers._tower`), `life` a rise JUDGEMENT blasts with (`WorldPlayers._judgement`)
  and `e_dies` a foe DIES IRAE slays (`WorldCastChain._slay`); until job C5 `nova` and `life` were credited at the pick
  (`WorldLevels._pick` and its twin `WorldGrants._grant_effect`), which credits neither now. Each
  credit goes to the seat whose card acted (`test_each_credit_goes_to_the_seat_whose_card_acted`).
- Two credits sit on paths that run every step (Contract 6's cost clause). `swift`: for every wizard, `p.moving`;
  for a moving one who has not moved yet this second (every moving step for one without the card) also
  `Upgrades.level_of` (a call and a dictionary get), and two `floori` a step once `swift_moved` is set, about 0.27 us
  at most (the A4 cost review), about 1 us a step for four. `magnet`: for a gem in someone's reach only (after
  `best >= 0`), one `vel.length()`, about 0.06-0.09 us a pulled gem, and `Upgrades.magnet_mul` only when a pull starts
  (once a gem), then one comparison when a gem is taken; about 11 us a step at worst (120 gems pulled at once in a lull), under 0.3% of the 4000 us budget. Both cost more
  than a comparison because each must ask something the step does not keep for it: swift whether she holds the card
  and whether a second turned, magnet whether this gem's pull is just starting. `length_squared` would save only the
  square root, and `_magnets` works once a wizard, not once a gem, so the start test cannot move there.
  `sim_horde`'s five rows run both lines every step and hold their budget, within noise of main (the cost review
  found no row 8% slower).
- The coverage robot credits all twelve (`tests/bot/bot_cover.gd` has no `PENDING` row); `tests/bot/cover/catalog.gd`
  stages two: TEMPERANCE's wizard lacks a heart more than a potion gives back (the card as dealt), THE HERMIT's
  holds it at its top. Tests: `tests/unit/test_cast_hooks.gd`.

## HEX, EVIL EYE and THE DEVIL (stage 3, job C1: the hex caster, the HEXED bit, the missing-hearts bonus)
- The caster `"hex"` (`WorldCastHex._cast_hex`, `game/logic/world/cast_hex.gd`) throws at the toughest foe within
  the row's `range` (160 px) of her feet (`WorldCasting._toughest_enemy`: the most health, a tie to the nearest;
  dead, entering and faded foes passed over). The aim stick never steers it, THE EMPRESS does not widen the range,
  and with no foe in range the hex waits, ready (`_auto_cast`). The throw lays the hex first and then deals `dmg`
  with no shove, so its own hex raises it; a throw that slays its foe makes the hex act at once.
- A hex lives on its foe: `Enemy.hex_t`, `hex_mul`, `hex_slot`, `hex_jumps`, `hex_evo`, with `World.ST_HEXED`
  (bit 0 of `status`, the snapshot row's `E_STATUS`; the row is no wider) set exactly while `hex_t` runs
  (`_update_enemy` counts it down, `_lift_hex` clears every field on the step it ends). Shares never add
  (`_lay_hex`): a hex with a larger share keeps the foe and only its time starts again.
- `_taken_mul`: 1 + the share (`taken` 0.25 to 0.45 by level, EVIL EYE 0.5), only `big_share` (0.5) of it on an
  elite or a boss (`Bestiary.F_BOSS`), exactly 1 on a foe no hex holds. `_damage_enemy` applies `_dealt_mul` and
  `_taken_mul` to a wizard's hit (an apprentice's too) and neither to a hit no wizard made (slot -1, a seat that
  left): a hex raises what every wizard deals.
- Its foe's death (`_kill_enemy`, after the card roll, before an elite's or a boss's own death acts: `_hex_died`):
  the hex is lifted, EVIL EYE's burst goes off (an evolution with a `burst_share`: every other living foe whose body
  is within `burst_r` 26 px x area takes 0.5 of the slain foe's full health, at most `burst_max` 40, as the owner's
  hit and HEX's damage; `World.stat_src` is put back after it), then the hex jumps to the nearest living unhexed foe
  strictly within `jump` 70 px x area, with one jump fewer, the row's full time and the same share, owner and
  evolution; a jump deals no damage. A burst chains only through foes EVIL EYE hexed, each once. A foe that leaves
  the field another way (a pop, a hatching, a boss's exit, THE ASCENSION) takes its hex with it.
- `n` (2 to 6, EVIL EYE 6) is the hex's jumps, THE STAR's added; the caster returns `n` when its hex took the foe
  (THE STAR is credited for jumps added to a hex that holds) and 0 when a larger share kept it or no foe is in
  range. THE EMPRESS (the owner's; a seat that left: none) widens the jump and the burst (`_has_area` names "hex").
- THE DEVIL (`devil`, 3 levels): `_dealt_mul` x `_devil_mul`, 1 + her level's value (0.12 / 0.18 / 0.24) for each
  heart she is missing, at most `Tuning.devil_hearts` 4 counted, read at the hit as an ORC's fury is; exactly 1
  without the card or at full hearts. Its look (`ArenaDrawFx.devil_hearts_burning`, the hearts it counts now): the
  floor round her glows red on the shot layer (`_draw_devil_glow`, wider than her dark backing, which the wizards'
  layer draws over it); on the wizards' layer a red halo behind her after the backing (`draw_devil_halo`), and after
  her sprite tongues of flame licking up in an arc before her feet (four, and two more for each heart counted, taller
  with each) and embers rising off her, four for each heart counted (`draw_devil_fire`). In her panel the lost hearts
  it counts smoulder (`ArenaHud._heart`). Nothing at full hearts. Her red staff is job V1's.
- Credits (§ 4.4): `w_hex` or `e_hex` at each throw and each jump, `devil` at each cast she makes while THE DEVIL
  raises her damage (`_cast`), the throw's and the burst's damage to source HEX. Bots: `PICK_PRIORITY` (E_HEX after
  E_CANDLE, W_HEX after W_CANDLE), `PASSIVE_TASTE` devil 20 (alone about THE MOON: a casual drinks a potion as soon
  as she is hurt); the veteran plans for EVIL EYE (`_plan_open`); no bot seeks to lose hearts.
- The damage table (`tools/spell_dps.gd`, `SUPPORTS`) measures HEX beside ARCANE BOLT 3: added +11.0 at level 1 on
  one target, +10.3 sparse, +13.5 at level 5 in the dense crowd, +17.7 on one target; EVIL EYE +148.8 dense, +55.6
  on one target (damage 33 since stage 5's spread job, content list § 53; it was +17.7 / +21.5 at 8). It cannot see
  THE DEVIL (its wizard has every heart), and its orcs (6x health) seldom die to HEX, so the jumps and bursts it
  counts are few; EVIL EYE's throw kills enough of them that its bursts set one another off in some seeds (61 to 500
  a seed in the crowd).
- The arena: `World.EV_HEX` (54), `a` = (from x, from y, radius), `b` = slot + `Spells.evo_bits` +
  `WorldCastHex.HEX_KIND_STEP` x the kind (`HEX_THROW`, `HEX_JUMP`, `HEX_BURST`). A throw is a bow of pale motes from
  the staff's tip that closes on the foe in a shrinking ring and a spark ("whisper"); a jump hops up from the slain
  foe ("orbit"); a burst is a flash, two rings the size of its reach, the lids flung open round a white slit and
  shards ("banish", a shake). A hexed foe wears HEX's card eye over its head (EVIL EYE's open hot eye with rays, for
  a hex the arena saw EVIL EYE lay: `ArenaDrawEnemies._note_hex`), a ring of motes turning round its feet (the far
  half under the sprite and the room's dark, the near half over both) and a pulse of violet; the eye blinks, and
  flickers out in its last 0.8 s.
- Unlocks: THE WITCH'S DECK (`deck_hex`) is on sale in the shop (#321; off `Profile.UNBUILT`): bought, it opens HEX
  and THE DEVIL (`locked_rows`), and EVIL EYE with them; scripted runs, bots and tools deal them regardless. Tests:
  `tests/unit/test_cast_hex.gd`, `tests/unit/test_unlocks.gd`.

## GREEK FIRE and WINTER VEIL (stage 3, job C4: the circle kinds FIRE and VEIL)
- Rows. GREEK FIRE (`Upgrades.E_GREEK` 39, `e_greek`) is FIREBALL's second evolution, with STRENGTH; WINTER VEIL
  (`E_VEIL` 40, `e_veil`) is FROST FAN's, with THE HIGH PRIESTESS. Both are off `Upgrades.UNBUILT`. GREEK FIRE is
  dealt in play; WINTER VEIL is dealt once a wizard holds THE HIGH PRIESTESS (built, job C3). Either road of a spell shuts the
  other (`Upgrades.evo_shut`). Numbers: `Spells.EVOS2`, content list § 2.
- Circle kinds. `World.Rune.kind` (the snapshot rune row's `R_KIND` column, which it already had) adds
  `Spells.CIRCLE_FIRE` 2 and `CIRCLE_VEIL` 3 to the rune circle (0) and the light (1). `Rune.tick_every` is a
  circle's beat (`Spells.RUNE_TICK` for a rune and a light, `patch_tick`, `veil_tick`): every circle ticks first at
  `Spells.RUNE_ARM` and then each `tick_every`. A tick is credited to the spell (`_circle_source`: FIRE to FIREBALL,
  VEIL to FROST FAN), as all of an evolution's damage is. `EV_RUNE`'s `b` is `slot + Spells.evo_bits(evo) + 16 x
  kind`; the arena reads the kind as `b >> 4`.
- GREEK FIRE's patch. `WorldCastBolts._explode` calls `WorldCastCircles._lay_patch` once a blast, after the blast
  hits: a FIRE circle where the ball burst (kept `CIRCLE_EDGE` px inside the arena, like every circle) of `patch_r`
  x THE EMPRESS read at the blast (her card taken later widens no patch), `patch_dmg` each `patch_tick` for
  `patch_life`. It burns what stands in it (a rune's test: within r plus half the foe), never pulls, is never merged
  or capped, and burns on for a seat that left. A row without `patch_r` (a plain FIREBALL, THUNDERFIRE) lays none.
  THE EMPRESS is credited once a cast by `_cast` (`_has_area` sees FIREBALL's blast), never by a patch.
- WINTER VEIL's mist. The fan keeps FROST FAN's level-5 numbers. `_update_runes` keeps one VEIL circle on each
  wizard who stands (alive, not down) and wears the veil, in the pass every circle already takes: its place is hers
  and its radius `veil_r` x THE EMPRESS, both read each step, and its life is INF. When she falls, dies alone, leaves
  or no longer wears it, its life is set to its age (the step's filter takes it); one is laid again, ticking from the
  next step, when she stands with the veil and has none. Each `veil_tick` every foe in it is hit as by a shard
  (`WorldCastBolts._frost_hit`: FROST FAN's own slow, 1.8 s, which overwrites a longer one, as the fan's does) for
  `veil_dmg`; THE EMPRESS is credited once a tick while she widens it. A step with nobody wearing it pays a lookup a
  wizard and a kind test a circle.
- `_place_circles`' cost (§ The cast hooks: THE STAR II on the vigil loadout went over the step budget). Each
  candidate's cluster is counted once a cast and the counts reused for every circle of the cast; the circles placed
  are the same (`test_a_cast_places_the_circles_it_always_did` checks their places against the old search over eight
  seeds, counts 1 to 6, THE EMPRESS, entering and faded foes). `sim_horde` has the row `horde_vigil_star2_4p` (four
  wizards holding THE STAR II on the vigil loadout) inside the budget. THE STAR II on the bone loadout is still no row.
- Looks (`ArenaDrawWorld._draw_fire`, `_draw_veil`; `_circle_tick` gives each its own flare beat). A patch: burnt
  floor under a glow of embers, tongues of flame on a sunflower spiral (lower as it burns down), sparks rising and
  embers flickering round its edge. A mist, drawn at her place as the view eases it: pale rime under her, a cold
  glow, wisps turning, snow falling, a frost ring with rime growing in from it and ice crystals turning on it. Their
  `EV_RUNE` (`ArenaEvents`): a ring of flame, a burst of embers and the candle's sound pitched low; a ring of frost,
  a burst of snow and the fan's sound pitched low. The motes a circle sheds (`ArenaDrawFx._emit_trails`) start gold
  and fade to its colour; a mist's rise round her as she is drawn, white fading to ice.
- Bots. `SmashBot.PICK_PRIORITY` puts each second road after its spell's first (`E_FIRE`, `E_GREEK`, `E_FROST`,
  `E_VEIL`); a veteran's `_plan_target` follows the road she is nearest, the first on a tie. No stance rule: the
  patch lies where her fireballs burst and the mist goes with her. Tests: `tests/unit/test_cast_greek_veil.gd`;
  `test_spells.gd` reads both evolution ids of every spell.

## LODESTAR and THE HIGH PRIESTESS (stage 3, job C3: hunting bolts, the echo queue)
- LODESTAR (`Upgrades.E_LODESTAR` 38, `Spells.EVOS2[0]`; `hunt` 160, `big_mul` 2, `turn` 9) is ARCANE BOLT's second
  evolution with THE STAR. `WorldCastBolts._cast_bolts` finds the toughest foe in `hunt` px of the staff once a cast
  (`WorldCasting._toughest_enemy`, passing a TOMB GUARD over: `pass_guards`, default false for HEX) and every bolt of
  it hunts that foe (`Shot.tgt`), THE STAR's too once they leave for the foes of their own `_star_aims` gave them;
  `_hunt` turns the bolt after it at `turn` a second (as STARFALL's stars), keeps it until it dies, fades or is `hunt`
  px away, then looks round the bolt itself, and when it finds none waits `Spells.HUNT_LOOK` s (`Shot.look`).
  `_shot_hit`: `big_mul` times the damage on an elite or a boss (`EV_LODE`). The hunted foe carries
  `World.STATUS_LOCK` in `E_STATUS` (`Enemy.lock_tick`: this step or the last). Credited to ARCANE BOLT's damage, as
  every evolution.
- THE HIGH PRIESTESS (`priestess`, values 4 / 3 / 2) is `WorldCastEcho` (`world/cast_echo.gd`): `_after_cast` (from
  `WorldCasting._auto_cast`) counts casts per spell in `Player.echo_n` and queues an `EchoJob` in `World.echoes` due
  `Spells.ECHO_DELAY` 0.15 s later; `_update_echoes` (in `World.step`, before the shots) makes it with
  `WorldCasting._cast(.., missiles)` from where she stands then, at the first cast's aim, level, evolution and
  THE STAR's missiles; an echo is never counted, and one is dropped when she falls, leaves or the run ends. Her blades:
  `WorldCastBlades` calls `_after_cut` after each cut, every 4th / 3rd / 2nd queues the second cut of that foe. The queue
  and the counts are in `state_hash` (only while not empty). `use("priestess")` at each echo and each second cut.
  An echo has no `EV_CAST` (its own flash is `EV_ECHO`); THE STAR's split of an echoed volley is read from her level
  then, its count from the cast it repeats.
- On the wire (no width changes): a shot an echo sent adds `World.SHOT_ECHO` (16) to its owner column, beside
  `SHOT_STAR` and `SHOT_WIDE` (`WorldCastBolts._owner_column`; `ArenaViewSync` row `vs[8]`, `ArenaDrawFx._shot_echoed`);
  a circle an echo laid adds `Spells.ECHO_MARK` (8) to its kind column, above every kind (`& ECHO_MASK` gives the kind
  in `vr[6]`, `>> ECHO_SHIFT` the flag in `vr[9]`, `ArenaDrawWorld._circle_echoed`; `vr[8]` stays THE EMPRESS's band).
  `EV_RUNE` carries the kind as laid, never the mark. `EV_ECHO` brackets an echoed cast's events (a >= 0 begin at the
  staff, a = -1 end) and marks a second cut (b >= ECHO_MARK); chain and sweep events carry no mark of their own, the
  arena tints them between the brackets (`ArenaEvents._echoing`; DIES IRAE keeps its own light).
- Unlocks: THE HIGH PRIESTESS opens with THE VEILED DECK (`deck_priestess`, 200 crystals, off `Profile.UNBUILT` since
  this job): a profile locks her and WINTER VEIL (`locked_rows`) until it buys it; scripted runs, bots and tools deal
  both. WINTER VEIL's mist is an area THE EMPRESS widens, so `E_VEIL` is on `Upgrades.AREA_ROWS` and `_has_area` reads
  `veil_r`. `Upgrades.UNBUILT` is empty. Tests: `test_unlocks.gd` (`test_the_veiled_deck_deals_the_high_priestess_to_the_next_run`).
- The look: `ArenaDrawFx._draw_lodestar` (a heavy comet, a trail of motes shed each frame so it bends with the bolt),
  `ArenaDrawEnemies._draw_lock_marks` (pale gold corner brackets), `ArenaEvents._lode_event` (flash, ring, deep thud, rate
  limited), `ArenaDrawFx._draw_echo_shot` and `ArenaDrawWorld` (`ECHO_SILVER`) for pale echoes, `ArenaEvents._echo_event`
  (ring, chime; her words at the pick, the first echo after it brighter). Test: `test_cast_lodestar_echo.gd`.

## SPIRIT BLADES, DANSE MACABRE, the ORBIT pickup and spell objects (stage 3, job C2)
- The rule (`WorldCastBlades`, `game/logic/world/cast_blades.gd`). The blades are never cast: the kind `"blades"` is
  on `WorldCasting.ALWAYS_OUT` (no caster in `CASTS`, no cooldown spent, `_auto_cast` skips it), and every step she
  stands `WorldPlayers._update_player` calls `_update_blades` after her casts and her nova. Her first ring holds the
  spell's `n` (2/2/3/3/4), then THE STAR's missiles, then an ORBIT's lent blades, evenly spaced at `r` (30) x THE
  EMPRESS's area round a centre `lift` (6) px above her feet; DANSE MACABRE (evolution 1) adds a second ring of `n2`
  (4) plus THE STAR's at `r2` (52) x area, turning the other way. Both turn once each `spin` (1.6) s times what her
  cooldowns are multiplied by (`_turn_mul`: haste, focus, the cast-speed bonuses, THE MAGICIAN, the cast floor,
  `tune.spell_cd_mul`, as `_auto_cast` makes it; a test holds the two equal) times the class skin's `cd_mul`.
- A cut. A blade touches a foe within its body plus `edge` (6) px. A touched foe that is not dead, entering or faded
  is cut for the spell's damage (x the skin's `dmg_mul`) and pushed `knock` (80) px/s away from the ring's centre
  (x the skin's `knock_mul`; `_damage_enemy` caps it by heft), unless that seat's blades cut it less than `cd` (0.5) s
  ago: `Enemy.blade_next` holds one `World.time` a seat (`G.MAX_PLAYERS` long once a seat first cuts the foe; not in
  the snapshot or the hash), for both rings and the lend. The timer starts at the touch even when the foe's brain lets
  nothing through. Cost: the grid's cells round her rings are walked in place (no copy of the crowd a step), a foe
  still resting from her blades is passed over first, the hole inside the first ring is skipped (a body is at most
  half a cell), and only the blade of each ring nearest the foe's angle is tested: about 90 us a wizard at a 260-foe
  crowd, DANSE MACABRE with THE STAR II and THE EMPRESS III (`sim_horde`'s budget is 4000 us a step). Nothing is cut at
  the game over. `cd` in `test_spells::test_evolution_beats_max_level` reads as the rest a foe gets, `n` as the
  first ring's blades: level 5 is 2.6 x 4 / 0.5 = 20.8, DANSE MACABRE 3 x 4 / 0.5 = 24 before its second ring.
- Credit: every cut is SPIRIT BLADES' damage (`stat_src` `SP_BLADES`, a lent blade's too), so the damage page and the
  coverage robot (`w_blades`, then `e_blades` once evolved) read it as any spell's. `star` by the cuts of blades THE
  STAR added, `empress` by the cuts on a ring she widened, `quick` by the cuts while THE MAGICIAN turns the ring
  faster than it would turn without him (the floor aside), `lovers` by the cuts with an ally near: once a step, at the
  step's cuts, never in a loop over every foe.
- The ORBIT pickup lends `tune.orbit_blades` (3) blades while `p.orbit` runs (`tune.orbit_time`, 12 s;
  `_lend_orbit`): in her first ring at her own numbers, or without the spell a ring of its own at the spell's level 1
  numbers (THE STAR adds none to a lend; THE EMPRESS widens it). Another ORBIT starts the time again and lends no
  more. The rune shield's orbs, their loop, their literals and `Results.SRC_ORBIT`'s damage are gone; the constant
  stays, retired, while `test_results.gd` and `tools/playtest_lib.gd` name it.
- Spell objects (`docs/stage3_brief.md` § 4.7): `World.objects` of `WorldEntities.SpellObject`, kind `World.O_BLADE`
  (0). A wizard's blades are the same objects as her run of `World.objects` (`Player.blades`, first ring then second),
  made anew when a ring's count changes. A fall, a death, or a lend's end without the spell takes them out
  (`_drop_blades`); a seat that leaves shows none in the snapshot and its objects go at the next step (`_drop_left`,
  one sum a step). `snapshot()["o"]`: `World.O_FLOATS` (8) floats an object, in `World.objects`' order: kind, owner,
  x, y, a (its angle round the ring's centre, rad), b (its ring's radius, px), t (s since it last cut, -1 none since
  made), evolved (its ring's evolution id). The hash hashes the snapshot, so the objects are in it; the World has no
  copy or restore. The wizard row keeps its width: `P_ORBIT` is the lend's seconds left and `P_ORBIT_ANG` the first
  ring's phase (it turns only while she holds blades).
- The look (`ArenaDrawObjects`, `game/arena/draw_objects.gd`, on the wizards' layer under the wizards, over the
  room's dark): each blade a small spectral sword, point first along its ring, its outer edge white, guard and pommel
  in her seat's colour, a glow that breathes, a fading wake along the ring and a faint dotted path for each ring;
  DANSE MACABRE's blades are longer, its outer ring paler. A lent blade blinks in the lend's last 2 s. A cut (a row's
  `t` starts again; `ArenaDrawObjects.sync`, from `ArenaViewSync`) shines the blade and its wake white, throws sparks
  along its path and plays `orbit` high and quiet (one each 0.08 s at most) over the spark and the hit of the World's
  `EV_HIT`. A client draws the rings turning between snapshots at the rate measured from them, centred on her
  smoothed position. The view's `orbit` stays 0, so the rune shield's orbs and the tags raised over them stay off.
- Bots: `SmashBot.PICK_PRIORITY` holds DANSE MACABRE after WHIRLWIND and SPIRIT BLADES after HEX; the pair
  rules and the veteran's plan (`_plan_open`) work for SPIRIT BLADES + THE EMPRESS as built. No movement rule: the
  ring is a close defence, and a kiting bot meets every chaser at the ring's edge, where the blades cut it.
- A profile locks SPIRIT BLADES and THE EMPRESS until it buys THE DUELLIST'S DECK (`deck_blades`, on sale since
  #321); scripted runs, bots and tools deal them. Tests: `tests/unit/test_cast_blades.gd`.

## DIES IRAE, WHIRLWIND, THE TOWER and JUDGEMENT (stage 3, job C5: the slay, the full circle, the refill, the blast)
- Rows. DIES IRAE (`Upgrades.E_DIES` 41, `e_dies`) is CHAIN LIGHTNING's second evolution, with JUDGEMENT, and is off
  `Upgrades.UNBUILT` (none is left on it since job C3); either road of the spell shuts the other
  (`Upgrades.evo_shut`). Numbers: `Spells.EVOS2`, content list § 2. Its jumps keep their damage (`falloff` 1; every
  other chain keeps `Spells.CHAIN_FALLOFF` a jump), and a plain foe a jump leaves under `slay` 0.2 of its full health
  dies at once (`WorldCastChain._slay`: never an elite, a boss or the Archlich; the blow is `SLAY_OVERKILL` x the
  health it has left, so no multiplier leaves it standing, and the credit is the health it had). `_cast_chain` reads
  both from the row and passes them and the evolution id after THE STAR's `own` (`_chain_lightning`, `_zap_chain`:
  trailing defaults, so THUNDERFIRE's fork in `WorldCastBolts` calls as before). `spell_dps` dense crowd / one foe:
  59.5 / 9.6, CHAIN LIGHTNING 5 38.5 / 8.1 (stage 5's spread job: damage 10, 119.6 / 17.8, CHAIN LIGHTNING 5
  51.6 / 10.9).
- WHIRLWIND (`e_cleave`): 24 damage (was 36; stage 5's spread job: 10.2 every 0.7 s, `spell_dps` 401.3 / 8.2 beside
  CLEAVE 5's 105.0 / 5.3, content list § 53) and no `most`, so it strikes every foe in its reach (`WorldCastSweep`
  keeps the cap's code for a row that has one; none does). `spell_dps`: 799.7 / 21.8 (it was 168.5 / 25.1; CLEAVE 5
  197.2 / 11.6). `sim_horde`'s `horde_cleave_4p` (WHIRLWIND at the cap) stays inside its budget: 2900 to 3300 us a
  step on a shared box, where main measured 2900 to 2950.
- THE TOWER (`nova`). `WorldPlayers._tower`, each step of a standing wizard: with the card and fewer than
  `Tuning.tower_cap` 3 charges, `Player.tower_t` counts to the card's seconds for her level (75 / 60 / 45) and a
  charge comes back (`EV_TOWER`, `nova` used). The clock starts again at each charge, holds while she is down (she is
  not updated then) and waits at 0 while she is full. The pick still gives +1 at once.
- JUDGEMENT (`life`). `WorldPlayers._judgement`: a wizard who holds the card and spends a life to rise (the respawn in
  `_update_player`, getting up by herself in `_get_up`) rises with a nova's blast from where she stands that costs
  no charge (`EV_JUDGE`, then `EV_NOVA`; `life` used). An ally's ritual spends no life and gives no blast. `_nova` is a
  spent charge and `_blast`, the blast both share. The pick still gives +1 life at once.
- Credits. The pick no longer credits `nova` or `life` (§ The cast hooks, the use counters). The coverage robot stages
  both (`tests/bot/cover/catalog.gd`): THE TOWER with no charge and her clock a second short, JUDGEMENT with the whole
  party fallen, so the last stand raises her.
- Events. `EV_SLAY` 60 (at the slain foe, a = slot), `EV_TOWER` 61 (at the wizard, a = slot, b = the charges she holds
  now), `EV_JUDGE` 62 (at her feet, a = slot; `EV_NOVA` follows in the same step). `EV_ZAP`'s b adds `World.ZAP_EVO`
  (1024) x the chain's evolution id above THE STAR's `ZAP_STAR` x her jumps, so each reads back as itself
  (`test_the_zap_event_keeps_the_evolution_apart_from_the_star_s_jumps`). No snapshot column changed.
- Looks (`ArenaDrawArcana`, `game/arena/draw_arcana.gd`). DIES IRAE: a thick gold band with a white core, as bright at
  its last foe as at its first (`Fx.bolt`'s trailing `bold`), a spark at each foe; THE STAR's jumps at its end are
  still drawn in her gold over it. A slay: a gold column (a `pillars` entry's optional fifth value is its width, 1
  when absent, as a level-up's), a ring, gold shards, a toll and a rumble. WHIRLWIND (`Fx._draw_whirl`): a bright ring
  that opens fast from the knight to her full reach, a second ring inside it and a thick blade that turns once round
  her (its flash lasts 0.26 s). THE TOWER: a gold bolt over her, a flash, "+NOVA" and her newest HUD pip lit in a
  closing gold frame (`ArenaHud.vitals` reads `pip_flash`); nothing shows a refill coming. JUDGEMENT: a wide gold
  column behind her (it starts `Fx.JUDGE_GAP` above her head), rings at her feet, rising sparks and a bell; the nova's
  screen wash in that step is a faint gold (`nova_wash`).
- Bots. `SmashBot.PICK_PRIORITY` puts `E_DIES` after `E_STORM`; `PASSIVE_TASTE` `nova` 22 (was 14) and `life` 31 (was
  30). A wizard holding THE TOWER spends a charge `TOWER_HEARTS` 1 heart sooner, and at the cap whatever her hearts
  (`_decide_nova`, `_decide_skill`). Tests: `tests/unit/test_cast_dies_tower.gd`; `test_spells.gd`'s worth sums a
  chain's jumps through its falloff (DIES IRAE would otherwise tie level 5).

## The Reading (stage 3, job R1: the rows and the values path)
- `Readings` (`game/logic/readings.gd`, pure, the data file for the Reading's numbers): `ROWS` is the sixteen Minor Arcana of `docs/content_list.md` § 42 as `[key, name, words, party only, values]`. `deal(rng, open, seats, n)` draws n different open rows with its own rng (a PARTY card only for two seats or more, never a row of `UNBUILT`); `vote(votes, seats)` gives the hand index a table keeps (most votes, seat 1 breaks a tie, -1 abstains, nobody keeps 0).
- `World.apply_reading(key)` runs once after `apply_seal` (`arena.gd` passes `Net.reading`, the host's; tools take `--reading=<key>`). A value named in `Readings.MERGE_MUL` (`hp`, `horde`, `boss`, `speed`, `potions`) multiplies the Seal's `seal_<key>`, `hearts` is added to every wizard, and any other value sets `World.read_<key>` for the row's rule (job R2). `World.reading` holds the key and the snapshot header carries its index (`W_READING`, -1 for none), so every seat can show the card.
- A boss is a foe: a row whose words say FOES names `hp` and `boss`. EIGHT OF WANDS is one number, `read_pace`, the run's clock (R2 makes `step` play that many seconds for each second given); no other number moves with it.
- Credit (`Results.use(key)`): a Reading that is only merged numbers is credited when applied; one with a rule is credited where its rule fires. `Readings.UNBUILT` lists the rows whose rule is not built: they are never dealt, and the coverage robot's family `tests/bot/cover/readings.gd` plans them as unbuilt.
- The Wands and Cups (job R2a). Each rule reads its `World.read_<value>`, credits `Results.use(key)` where it fires and emits `World.EV_READING` (57) with a `Readings.SHOW_*` kind (0-9, under `Readings.SHOW_ROW`) for the arena. ACE OF WANDS: `WorldLevels._reading_start` (first step, after the classes) gives every wizard a second open spell at level 1 from `w.rng` (`_second_spell`). FOUR OF WANDS: `WorldApprentices.join_for_reading` (first step, before the classes) seats one apprentice in the lowest free seat as `Net.add_apprentice` seats the lobby's (first free robe, `role_class` = the lobby's missing-role class, the meta, the Seal's share, redraws, banishes, the party's lives); `World.reading_seat` keeps it through roster changes (`Arena._on_roster_changed`); it joins in its bower (the room's middle + `BOWER_AT`, clear of every seat by more than `BOWER_CLEAR`) and stands there for the run's first `read_bower` seconds, casting as ever (`in_bower`, in `with_inputs`); a full table gets `read_full_hearts` each instead. EIGHT OF WANDS: `WorldWaves.paced`, `World.step` plays `dt * read_pace`. TEN OF WANDS: `WorldLevels._update_slots` sets `read_slots` (5, 2) from the first step to the last; `_burden_spell` shows each spell past the usual cap. TWO OF CUPS: `WorldPlayers._bond` (in `hurt_player`) takes each heart of a hit from the standing wizard who holds the most (a tie: the one hit). FIVE OF CUPS: `WorldDrops._drop` turns every potion into `_dry`; `WorldPlayers.boss_heal` at `World.phase_turn` and `raise_fallen` heals every standing wizard to full. NINE OF CUPS: the first `arcana_hands` hands (`hand_number`, `wish_hand`) are `_wish_roll` (arcana only, Upgrades' weights) and redraw free (`_redraw`); `WorldLevels.free_redraw(reading, party_level, draws)` is the same rule read from the snapshot, for the tray. SmashBot: `_wish_pick` redraws a wish hand up to `WISH_TRIES` times for its pair's arcana; under TEN OF WANDS a new spell scores `WIDE_NEW_SPELL`. Tests: `tests/unit/test_world_readings.gd`.
- Their looks: `ArenaReadingFx` (`game/arena/reading_fx.gd`, attached in `arena.gd`; `events.gd` passes an `EV_READING` under `Readings.SHOW_ROW` to `reading_event`, the rest to `ArenaReadingMarks.on_event`; its pictures in `ArenaReadingGlyphs`, `reading_glyphs.gd`): a layer over the room under the Fx words, one under the wizards (`under`, the flight) and one on the HUD under the trays (`over`). The first shows wait for `START_AT`, the act card and R3's reveal after it (`_reveal_up`, from `ArenaHud.reveal_t`; at most `START_LATEST`), one wizard after the next (`STAGGER`). Words are `RfTag`s: over her head (aside, or under her feet when another stands there), over the table's highest head (`TABLE`) or at a `SPOT`; they follow her, keep off other wizards' bodies, other tags, the Fx words and the table's looks (lifted at once, `_settle` lets them back down, `_duck_under` when they can climb no more), stay off the HUD and the level-and-clock pill, and the Fx words keep off them (`fx.keep_clear`). SPELL: the spell's icon in a slot box and `+NAME!` over each one's own head (a spear's icon tilted, `ICON_TILTED`); JOIN: four wands and a garland spring up round the apprentice in its bower, `AN APPRENTICE JOINS!` over her, her HUD panel blooms gold for `PANEL_LIFE`; HEART (a full table): a heart over each, a wand by each and the garland strung round the four (`wand_base`, a ring round a huddle), one `+1 HEART EACH!`, each HUD's new heart lit; SLOTS: a rack over each (five spell boxes over two arcana and the third crossed out), `5 SPELLS, 2 ARCANA!`, the HUD's pips past the usual cap glow; later `SPELL n OF 5!`; BOND: `SHARED!` over the giver (at the screen's edge toward her when she is off it, with a heart there), a burst in her colour, her lost HUD heart flashing, and the heart on a thread in her colour to the one hit; HEAL: waits out the banners (a boss's fall and those queued behind it, `HEAL_WAIT` at most), then `THE CUPS HEAL ALL!` large, a wave from the boss with five cups riding it out, each wizard's hearts filling over her one by one and on her HUD; DRY: a potion rises where one would have fallen and bursts (the first says `NO POTIONS!`); WISH `ARCANA ONLY!`; FREE `FREE REDRAW!`, and the tray's footer reads `REDRAW FREE` apart from the banish count and lets a redraw through with none left (`footer_redraw_word`, `redraw_count_word`, `free_hand_redraw`). From the header alone: EIGHT OF WANDS flies eight wands in the card's echelon with gold trails through the room at the start, in frame and off every wizard (`_plan_flight`), says `ALL A FIFTH FASTER!`, keeps a `PACE x1.2` plate with two chevrons left of the clock (`pace_rect`), draws speed lines behind each moving wizard and plays the music at its pace (the music player's pitch, put back on exit); TWO OF CUPS passes hearts round the table at the start, `HEARTS SHARED!`; FIVE OF CUPS stands five cups over the table, three spill (`NO POTIONS!`) and two stay lit (`BOSSES HEAL ALL!`). Only `assets/audio` sounds through Sfx. Tests: `tests/unit/test_reading_fx.gd`. The coverage family deals each by `apply_reading`; TWO OF CUPS is staged (one heart down, no start shield, a goblin at her) so the first touch proves the bond. Autotest `--reading=<key>` plays a run under a Reading.
- Their moments (job R4): the first time each act of the run's Reading comes (`ArenaReadingFx.tell`, `ArenaReadingMarks._say*`; `told` keeps the acts) it is a moment, an `RfTag` with `moment`: a plate over the place it acts (the suit's mark from `ArenaReadingGlyphs.suit_mark`, or the act's picture, the card's name over the words at 2x; wizards standing together are set apart by seat, `_seat_side`), or a band across the screen when it acts on the whole table (`TABLE`, `_band_h`). It rises `MOMENT_IN`, holds `MOMENT_HOLD` (1.5 s) with a card flip and its suit's note, goes over `MOMENT_OUT`. It waits (`_moment_blocked`) for a banner and the ones queued, a boss's picture and name box, and the run's reveal; never covers a wizard's body (`_moment_hit`, lifted, aside or under her feet); a banner that comes over one ends it at once. After the first time the small words stay with the suit's mark beside them. Big flies for novas, hearts and coins into the HUD strip are `ArenaReadingHud.fly(..., big)`. Tests: `tests/unit/test_reading_moments.gd`.

## The Reading's table, reveal and HUD card (stage 3, job R3)
- `ReadingTable` (`game/logic/reading_table.gd`, pure): the hand (`Readings.deal` from its own seed, 3 cards), one final vote per seat (`vote`; an apprentice `abstain`s), `VOTE_SECONDS` 15 then the silent abstain, `Readings.vote` keeps one (seat 1 breaks a tie), `TURN_SECONDS` of turn, then `DONE`. `favour()` deals again once: 3 cards at THE READER'S FAVOUR level 1, 4 at level 2, votes cleared. `to_dict`/`from_dict` carry it to guests, who run `glide` between sends.
- Flow: `Title._begin` (not in a scripted run) deals when `Profile.opened()` holds Reading rows; `Net.table_open` shows it, `Net.table_tick` runs it on the host and sends it (`_table_sync`) on a change and once a second; a guest votes with `_table_vote` (the host checks the seat is the sender's). When it is `DONE` the host sets `Net.reading` and starts the run. Nothing dealt: `Net.reading = ""` and the run starts as before. `--reading=<key>` and every scripted run skip the table.
- Pictures: `ReadingCard` (`game/ui/reading_card.gd`) draws the face (114 x 140: name, the suit's painted card cropped in a window by its number, number and a hand-pixelled suit pip, up to 3 lines of 18 letters) and the 13 x 21 HUD card; `ReadingTableView` (`game/ui/reading_table.gd`) draws the table (an opaque cloth, an arrow and vote mark in each seat's colour, one yellow focus frame, each seat's own buttons with VOTE, count-down bar, the kept card's turn with halo, rays and sparks) and reads input (`left`/`right`, `confirm`, Y or + for the favour, a tap on a card).
- HUD: `ArenaHud.reading_card` keeps the small card (suit pip and number) in the strip's middle column, read from the header's `W_READING`, its two-line label beside it (the block centred at x 234) only while the second seat's panel is empty (`reading_card_labelled`; otherwise the card stands alone at x 234, clear of that panel); `reading_reveal` waits for the act banner to leave, shows the kept card at the left (clear of the spawn) with YOUR READING and its words at 2x for 2.2 s, then flies it to the strip.
- The Daily Draw's one card, dealt and not voted: § The Daily Draw. Not yet: a guest that joins while the table is up sees no table (it joins the next run).

## The Reading: Swords, Pentacles and the ladder (stage 3, job R2b)
- The eight rows' rules (values in `Readings.ROWS`, numbers in `Tuning` "Readings"). Each is credited with
  `Results.use` where it fires and told to the arena by `World.EV_READING` (57): at the place it acts, a =
  `Readings.SHOW_ROW` (10, past the Wands' and Cups' kinds) + the row's index, b = Vector3i(seat or -1, a number,
  `READ_START` given at the start / `READ_ACTS` it acted / `READ_IDLE` it passed). `WorldDrops.reading_start` runs at the end of `apply_reading` for the rules given at the start.
  - ACE OF SWORDS (`read_novas` 2, `read_nova_refill`): +2 charges each, her start kept in `read_nova_start`; every
    boss's arrival (`WorldWaves._boss_comes`, the Archlich's too) fills her back to it and never takes one away
    (READ_ACTS with the charges given; READ_IDLE when she was full).
  - THREE OF SWORDS (`read_heart_cap` 3, `read_damage` 1.6): hearts and max hearts cut to 3 after the heroes and the
    Seal (APPRENTICE's four more too); a heart's armour (`WorldDrops._chest_item`) stops at the cap. The x1.6 is on
    every hit a wizard deals (`WorldEnemies._dealt_mul`); a hit no wizard made is not raised. Credited at the start
    and at each kill only the x1.6 made (READ_ACTS at the foe).
  - SEVEN OF SWORDS (`read_elite_rate` 2, `read_elite_tome`): the timed elite's clock runs twice as fast (credited at
    each); every elite's death drops a PARTY TOME `WorldDrops.ELITE_TOME_ASIDE` from its loot (`WorldDrops.elite_tome`,
    credited, EV_READING at the tome).
  - TEN OF SWORDS (`read_swords_from` 60, `horde` 1.2, `read_xp` 1.3): from 1:00 a horde roll is the swords' group
    (`WorldWaves._swords_group`) with chance `reading_swords_share` 0.25, its size from the bestiary row, under its
    cap and `Bestiary.fits` (never with a boss up); the first group is announced. XP x1.3 keeps the fractions
    (`read_xp_carry`), so a gem of 1 pays 1.3 on average; credited for each point it adds.
  - ACE OF PENTACLES (`read_gold` 150, `read_door_shrine`): the gold, and a SOLO shrine (`WorldShrines.door_shrine`)
    `reading_door_shrine` 100 px east of the party (toward the east door, off the ring it starts in) at the first
    minute's price, standing `shrine_life`.
  - FOUR OF PENTACLES (`read_no_shrines`, `read_gold_heal` 100): `_place_shrine` places none (credited each time one
    was due; EV_READING READ_IDLE at its place); each time her gold reaches its next 100 from a coin or a gem (`WorldDrops._gold_heal`, marks in
    `read_gold_mark`; with no shrine she spends none) she heals a heart, credited only for a heart healed (READ_IDLE
    when she is full).
  - NINE OF PENTACLES (`read_chest_items` 2, `hp` 1.2, `boss` 1.2): a chest's first item rolls as before (the same
    draws in the same order), the second at the same tier (`WorldDrops._chest_item`), EV_CHEST's a + `CHEST_MORE` 8
    for it; the arena stacks its reel over the first.
  - TEN OF PENTACLES (`read_next_step`, `crystals` 2): `World._play_next_step` plays `Seals.next_values(seal)` (the
    next step; from SEAL VIII, SEAL VIII with `PER_SEAL` once more) and sets `seal_played`; `seal`, the header, the
    Seal card, a win's unlock and its prize stay the table's step. `Profile.finish_run` multiplies the run's crystals
    by the row's `crystals` before the prize (`last_pay.reading`, `Seals.pay_line` adds CRYSTALS X2).
- The ladder (`Seals`, docs/content_list.md § 43): `START_UNLOCKED` 0 (the WIZARD win opens ARCHMAGE; a saved
  `seal_unlocked` is kept, so a profile from before keeps ARCHMAGE), ARCHMAGE x1.20 health and x1.25 boss, each Seal
  +0.08 health, +0.05 horde, +0.10 boss. AMBUSH's `omen` 0.5 halves `World.OMEN_WARN` (EV_OMEN's b = Vector2(ring
  radius, warning s)); MISFORTUNE's `boss_fate` draws a cruel fate as each act boss arrives, solo too
  (`WorldShrines.boss_fate`, dealt `seal_fate_wait` 5.5 s later, after the boss's banner and picture; EV_SHRINE's
  a + `WorldShrines.SEAL_DEALT` names it).
  Credited `seal_2`, `seal_6`. `Seals.rim(seal_best)`: a SEAL VIII win puts a gold rim on her HUD panel and name.
- The look: `ArenaReadingMarks` (`game/arena/reading_marks.gd`: the moments, the floor and the foes) and
  `ArenaReadingHud` (`game/arena/reading_hud.gd`: the panels and the plates), hooked in `events.gd`, `draw_world.gd`,
  `fate_view.gd`. Words in the pick font with a sound at each EV_READING; the start's moments wait for the act card
  and R3's reveal (`AFTER_REVEAL` 3.1 s after the banners clear, at most `START_WAIT`). ACE OF SWORDS: stars fly from
  her to each charge given and the charges flash (white, then steel) as they land, full ones flash. THREE OF SWORDS:
  a sword after her three hearts, a crimson slash and flash on every wizard hit, a ring, an X and X1.6! over a kill
  the bite made. SEVEN OF SWORDS: a magenta book over each elite (it drops a tome), the tome falls in a column of its
  light, glows magenta with seven blades turning round it. TEN OF SWORDS: SWORDS IN m:ss by the clock (crimson its
  last 5 s), its banner at 1:00 on a dark band, a steel ring and a sword over each of its foes, then XP X1.3 by the
  clock. ACE OF PENTACLES: coins fly to her gold; chevrons and STAND HERE TO BET at the door shrine its first 30 s.
  FOUR OF PENTACLES: NO SHRINES - GOLD BUYS HEARTS once; a gold heart after her hearts fills toward the next 100 and
  the heal says +1 HEART AT n GOLD. NINE OF PENTACLES: the second reel stacked over the first, chained to it, ONE
  CHEST - TWO ITEMS over them, X2 on the chest. TEN OF PENTACLES: its banner names the step and its rule, a plate by
  the clock (SEAL II - CRYSTALS X2). AMBUSH: a white fast ring and !! on each rift, AMBUSH! on the omens. MISFORTUNE:
  SEAL n - MISFORTUNE DRAWS FOR ALL over the fate. SEAL VIII's rim: a gold frame with studs and a glint, a crown
  after the name. The Reading's card on the HUD is job R3's.
- Bots: `SmashBot._sense_from` reads the rules: a tome x`READ_TOME` 2, a chest x`READ_CHEST` 1.5, coins and gems +`READ_GOLD_HURT`
  per missing heart, caution x`READ_CAREFUL` 1.35 and +`READ_MARGIN` under a heart cap, novas spent freely before a
  boss under ACE OF SWORDS, and under ACE OF PENTACLES a bot leaves a solo shrine to a nearer mate who can pay
  (`_door_shrine_mate` / `solo_shrine_mate`: two on it reset each other's hold) and slows as it nears a stand goal
  (`READ_ARRIVE`, so it stops in the shrine). The arena's own bots (`ArenaSeats._bot_input`, autotest) are fed from
  the view and learn the door shrine's (ctx `door_shrine`, `_door_mate_of_view`) and, for `shrine_pick`, the other
  living humans' positions (`humans`). Tests: `test_world_readings_b.gd`, `test_seals.gd`, `test_world_seals.gd`.

## First-run lessons (stage 3, job U5)
- `Lessons` (`game/logic/lessons.gd`, pure) is the rule: which lesson a seat is shown now, from her book and the view's rows. Ids `revive call redraw banish pair evolve shrine fate cards move` and one per nova-button skill (`nova provoke volley sanctuary aegis`, learned apart); `DATA` gives each `[wait, life, rest, shows a run]`. A show is one seat's lesson about one subject (the fallen slot, an altar's `altar_key`, a hand's `offer`, else 0): it starts once its trigger has held `wait` s and `rest` s have passed since that subject's last show (rest 0: never again for it), its life runs only on frames its mark is drawn, it ends when the trigger lets go, the life is spent or she learns it, and it counts (cap, runs shown) after `COUNTED_AFTER` drawn.
- Books. A saved hero's seat reads `Lessons.profile_book(talked, runs, revives_total, deeds)` (one book, key `"profile"`); every other seat a launch-only guest book per device (`ArenaLessonView._guest_books`, never on disk). Learned is `Profile.talked["lesson/<id>"]`, a run shown is `"lesson/<id>@<n>"`; a lesson retires after `RUNS_SHOWN` runs shown; a profile past `VETERAN_RUNS`, a played run (cards, move), a raise (revive), an evolution deed (pair, evolve) and the altar deeds spare the rest. Scripted runs and bots show none and write none.
- `ArenaLessonView` (`game/arena/lesson_view.gd`) keeps the state in the Arena's metadata (`META`), steps once per `a.time` from the view rows (`a.vp`, `a.ve`, `a.vsh`) and the seat's own presses, and is called from five hooks: `draw_world` (`ArenaDrawWorld._draw_wizards`, under every wizard: revive, call, move marks and the taught altars' labels), `draw_hud` (`ArenaDrawWorld._draw_hint`: the charges' glow and each seat's skill plate, on a layer of its own that turns to glass over a wizard), `draw_footer`/`draw_row_marks`/`draw_pip_frames` (`ArenaTray._draw_tray`), `shrine_taught` (`ArenaFateView._draw_shrines`) and `draw_cards_hint` (`ArenaTray._draw_draw_marker`); `on_pick` and `on_tray_opened` hear the tray.
- World marks (revive, call, the altars, move) are placed in `Lessons.ORDER` then by slot, at most `WORLD_MAX` with words; each has its places (UNDER then OVER, an altar's one) and `Lessons.place_mark` keeps last frame's while it stays free. A place must lie in the play window less 6 px and meet no wizard body, open tray or its hand, tab, draw marker or cards button, plate, banner band, reel band, Morvane's box, card notice, boss arrival, the foot (pill or the boss bar's whole width) or, on touch, the stick corners. A mark with no free place is not drawn; an untaught altar draws today's label.
- The tray forms take the footer while the hand is readable: R (redraw: the redraw button and its count, on a pad `+N` first), B (hold to banish, a ghost bar growing on the held row; alternates with R), P (pair, `MAKES A PAIR` / `EVOLVES AT 5/5`) and E (evolve, `PAIR COMPLETE` / `SPELL EVOLVES`), the last two framing the held partners' HUD pips. A form that does not fit its footer falls back to today's.
- Every run, every tray row that completes a pair carries the infinity mark at the row's top right (`ArenaLessonView.draw_infinity`; gold for a pair, white-gold for an evolution), from `Lessons.levels_of` and `Lessons.pair_partners` (`Upgrades._can_evolve`). The view has no banished rows, so a spell banished below its top level still marks its arcana.
- A click or a tap on the footer's redraw (`ArenaTray._redraw_rect`) redraws, like the key; `seen_tutorial`, `Arena.HINT_LINES` and the old hint panel are gone (an old settings file with the key still loads).

## The satchel: pockets, keepsakes, provisions and KEEP (stage 3, job P2; `docs/content_list.md` § 45, § 46)
- Data. `Hero.pockets` (each `{"kind": "armor" or "prov", "key", "tier"}`, `Hero.clean_pocket` refuses anything else) and `Hero.keepsake` (an armour key, "" none) ride in the hero dict; `Profile.keepsakes` holds every ULTRA RARE piece ever found (a key per find; a hero wears an entry no other hero wears, `wear_keepsake`). Pockets: `BASE_POCKETS` 1 + THE SATCHEL's level (`pocket_count`; `max_pockets` caps what a save may hold). Save version 3 (`Profile.VERSION`): a version 2 save reads as it was with empty satchels; the fixture `tests/unit/fixtures/profile_v2_main.json` is a file main's code wrote.
- Provisions are `Profile.PROVISIONS` (key, counter words, price, amount). The counter's calls (job P3's screen): `provision_price`, `provision_words`, `provision_why(hero, key)` (the refusal in words: NOT YET, PACKED, NO POCKET; "" when she can), `buy_provision` (pays and packs, never writes); `give_pocket` puts any pocket in for a test, a tool or a film.
- In the run. `World.apply_hero` ends with `WorldSatchel.pack` (`game/logic/world/satchel.gd`): the keepsake worn at `Loot.KEEPSAKE_TIER` (EPIC, twice the base; `World.keeps`, sent as `P_KEEP` after `P_CLASS_LEVEL`, so the LAN join check's width grew by one), each kept piece worn at its tier (`WorldDrops.wear_armor`), the NOVA FLASK's charges added, the SIBYLLINE BOOK raising the one weapon she starts with to its level, an ELIXIR set to wait (`World.elixirs`); `WorldPlayers.hurt_player` asks `drink_elixir` when a hit would take her last heart: full hearts, the hit's short safety kept, no fall. Credits (`Results.use`): `keepsake`, `pocket`, `prov_<key>`, each where it acts. Each act sends `EV_SATCHEL` (64, reliable to LAN guests: `Net.RELIABLE_EVENTS`).
- Finds and KEEP. `WorldDrops._open_chest` notes each armour piece as its opener's find (`Results.finds`, in the record that reaches every machine). `Save.finish_run` books this machine's seats (`Profile.satchel_seats`: a guest seat and an apprentice book none): every ULTRA RARE find joins the keepsakes (worn by its finder if she is a saved hero without one, else the first such seat); each saved hero with a free pocket keeps her best other find at once (`keep_list`: highest tier first), and `last_keep` says what else she could take. The results screen (`ArenaResultsView.keep_*`) puts a box under each such seat's column: WORN NEXT RUN on its top edge, the piece in her pocket now (its picture in a slot, `SatchelArt`; its tier word in the tier's colour; what it gives, `Loot.armor_words`: "+24% DAMAGE"), its name between two arrows in her seat's colour, and the press that marks it. Her own sideways press (keys, pad, stick), or a click or a tap on the box's outer thirds, steps it round her list and NOTHING (EMPTY POCKET FOR THE SHOP; `Profile.keep_pick`), saved at once, so nobody waits; her confirm (a tap in the middle) marks it KEPT (a tick, a doubled border, a sound) and her back takes the mark off; once her box is KEPT her confirm turns the page as before, and the damage page ends the choice. Under the boxes one line: the keepsake the run won (`keepsakes_won`: on a dark band in a running rainbow, its finder's seat tag when the page has two columns or more, `Profile.last_keepsake_seats`), else its best moment (it gives way to class level-up rows that fit under the boxes, as the ending line does to rows that reach below it: `ArenaResultsView.first_page`; rows the page cannot hold show under the damage page's cards); with no box a keepsake leads the moments in the room of two. A run empties the pockets of the heroes it seats as it starts (`Save.begin_run` on `Net.game_started`), so a quit or a crash has used them too. A worn piece is no find: it cannot be kept twice.
- Scripted runs: the profile's satchels are emptied in memory (`Save._ready`, `Profile.clear_satchel`), `Save.satchel_seats` and `Save.begin_run` do nothing, so golden runs read none.
- On screen (`ArenaDrawSatchel`, `game/arena/draw_satchel.gd`, state in the Arena's meta; pictures `SatchelArt`, `game/art/satchel_art.gd`: an icon per armour row drawn in a tier's colour, the ELIXIR's and the NOVA FLASK's flasks, the HUD's shield and gem): as her run starts a box over her for each thing she brought, her seat's tag first (P1 KEEPSAKE in prismatic letters, KEPT <TIER> and the piece, ELIXIR SAVES HER ONCE, NOVA FLASK +2 NOVAS, SIBYLLINE BOOK <her weapon> AT LEVEL n: `SHOW_BOOK`'s detail carries the weapon's row and level), one at a time once the act banner has gone, stacked where two seats' would meet, each with its burst and sound and its HUD mark lit. A worn keepsake: a soft aura in the prism's colours behind her and a 2 px rainbow ring turning round her feet (`under`, before her sprite), three twinkles taking turns on her (`glints`, after every wizard is drawn). The ELIXIR's drink: the flask breaks over her, she is held solid `STAND_SOLID` s (the hurt's blink does not hide her: `holds_solid`, asked by `ArenaDrawWorld`) in a green flash of her own picture, rings run out on her feet, green motes and the hearts it gave back rise on her, and her seat's FULL HEARTS over ELIXIR! at twice the size go up above the chest reel's place. On her HUD panel (`ArenaHud.satchel_marks`): the keepsake's gem with a twinkle, a kept piece's shield in its tier's colour, a waiting ELIXIR's flask; the FLASK's new pips, the BOOK's weapon and the refilled hearts framed for a moment.
- Tools: `--autotest --satchel=keepsake:ward,focus@3,elixir/keepsake:might,novas,tome` (each human seat holds a hero with those pockets, `/` between seats, the last list for the seats after; `satchel_<kind>.png` a box up, `satchel_<kind>_p<n>.png` a later seat's of the same kind, `keepsake_glint.png` a twinkle at its brightest), `--hurt=SECONDS` (slot 0 takes a hit worth all her hearts: `elixir.png`, `elixir_after.png`), `--keep=ward@4,might@3/swift@2` (finds booked as the run ends, in memory; the other seats mark theirs KEPT) with `--keep-steps=R,L,K,U` (seat 0's presses, `results_keep_<n>.png` after each), `--shop` (the shop and the satchel page: `shop_stats`, `shop_max`, `shop_gated`, `shop_bought`, `shop_refused`, `shop_slate`, `shop_satchel`.png; `--shop-video` the same spaced out for a film). The coverage family `satchel` (`tests/bot/cover/satchel.gd`) deals each provision, a kept piece and a keepsake and proves its credit in a real run.

## Boss phase rewards (stage 3, job B1: a gift at each new phase turn)
- Rows (`docs/content_list.md` § 49, the first table). `Bosses.give_gifts(w, e, kind, moment)` from three phase
  hooks: THE BONE CHANDELIER's `_snap` (THE WHEEL: `GIFT_POTION`, `AT_WHEEL`), THE GHOST WRITER's `_turn` (her page:
  `GIFT_NOVA`, `AT_PAGE`) and THE ARCHLICH's `_arch_turn` to phase 2 (THE NINTH PAGE: `WorldPlayers.raise_fallen` first,
  then `GIFT_NOVA`, `AT_NINTH`). The other moments are as built. A potion goes to each standing wizard and heals as a
  potion does (`World.seal_potion_heal`, FAMINE's 1); none at all while THE HIEROPHANT holds (`no_potions`) or under
  FIVE OF CUPS (`read_no_potions`). A nova charge goes to every wizard, the fallen and the just risen too.
- Flight. Each gift is a `World.gifts` row `[seconds left, slot, kind, moment]` (hashed while any flies):
  `Tuning.gift_flight` 0.7 s after it leaves the boss it lands (`Bosses._update_gifts`, every step) and acts: the heal
  (not on a wizard who fell meanwhile) or `bombs + 1`, credited `gift_wheel` / `gift_page` / `gift_ninth`
  (`Bosses.GIFT_KEYS`) by her slot. Nothing lands after the run is over.
- Events. `EV_GIFT` 67: at the boss as a gift leaves, at the wizard as it lands; a = slot, b = kind +
  `GIFT_MOMENT` (16) x moment, + `GIFT_LANDS` (8) as it lands. No snapshot column.
- Looks (`ArenaGifts`, `game/arena/gift_view.gd`): the moment's line on a dark plate low on the screen (over the
  clock and the boss bar: THE WHEEL TURNS / THE PAGE TURNS / THE NINTH PAGE and what each wizard gets, the gift's own
  picture at both ends) for 2.8 s, a flash, a ring and a page or card sound as they leave; each gift (the potion
  sprite at 2x in a red glow, or a 7 x 7 gold star at 2x with twinkling tips) flies a high arc to her, sparks trailing;
  the landing: a flash, a ring, a burst, a light column, `+POTION` or `+NOVA` over her and the heal or charge sound; a
  charge lights her newest HUD pip as THE TOWER's refill does. THE BONE CHANDELIER's fall now says THE FOURTH SLOTS
  OPEN / A FOURTH SPELL SLOT AND A FOURTH ARCANA SLOT (`EV_SLOTS`, as the cap rises).
- Bots learn nothing: a gift lands by itself. Tests `tests/unit/test_boss_gifts.gd`; the coverage robot's family
  `tests/bot/cover/boss_rewards.gd` stages the boss in view 30 points above its line, so the play-bots' hits turn it.
  Autotest `--boss=chandelier,1` / `ghostwriter,1` / `lich,2` stages the moment, `--hearts=N` starts every wizard with
  N hearts (so a potion's heal shows); shots `gift_<moment>_fly.png`, `gift_<moment>_land.png`.

## Overtime (stage 3, job B1: `overtime`, after the win)
- Rule (`WorldOvertime`, `game/logic/world/overtime.gd`; numbers `Tuning` `ot_*`). Open when the host's profile
  holds THE LAST LICH (`Profile.bonuses()["overtime"]`, read by `World.apply_meta` into `ot_open`). When the Archlich's
  victory countdown has run, the end waits: the offer stands `ot_offer` 12 s (`OT_OFFER`, `ot_left`), seat 1 answers
  (`World.choose_overtime`; no, or the clock running out, ends the run as before, `OT_DECLINED`). Yes books the win
  first: `EV_RESULTS` (the record so far) and `EV_BOOKED` 66 (a game over's numbers), so a fall in Overtime loses
  nothing; then `won` is false again and `OT_ON`: `World._fight` runs `WorldOvertime._tick` in place of the run's
  minutes and horde (the clock runs on, the minute, act, omens and boss schedule stand). `WorldWaves._overtime_horde`:
  the mix and group sizes of the Archlich's minute (`ot_from`, act III), its budget rate times `horde_mul`, an elite
  every `ot_elite_every` 20 s, no boss. Each minute is one step (`ot_step` from 1): enemy health x (1 + `ot_hp_step`
  0.08 x step) in `WorldWaves._hp_scale`, the budget x (1 + `ot_horde_step` 0.05 x step). At `ot_minutes` 10:
  THE TOWER HOLDS (`OT_HELD`): the field clears, the fallen rise, everyone is safe, the results follow `ot_hold` 5 s
  later. `Results.overtime` keeps `{secs, step, kills, held}`.
- Credit `overtime` where it acts: each group its horde sends and each step it climbs (never at the yes).
- Events and snapshot. `EV_OVERTIME` 65 at the party's middle, a = `OTE_OFFER` (b its seconds), `OTE_NO` (b 1 when it
  ran out), `OTE_BEGIN` (b its step: 1, a staged one's own), `OTE_MINUTE` (b the step), `OTE_HOLDS`. `EV_BOOKED` and `EV_OVERTIME` are in
  `Net.RELIABLE_EVENTS`. The snapshot gains the key `"ot"` (`WorldOvertime.F_*`: state, offer seconds left, Overtime's
  seconds, step), sent only once Overtime has been offered: a run without it sends what it always sent.
- Arena (`ArenaOvertime`, `game/arena/overtime_view.gd`; `Arena.vot` the row, `Arena.ot` the bookkeeping). The offer:
  a framed panel drops in (OVERTIME?, what it is, YOUR WIN IS ALREADY BOOKED, FIGHT ON / END THE RUN in seat 1's own
  `Glyphs` for `confirm` and `back`, a draining bar, P1 DECIDES and the seconds; a press by another seat or a guest
  shows ONLY P1 DECIDES); seat 1's press reaches the World on the host (`handle_input`; a tap on a button works too);
  the bombs are muted while it is up. Yes: the OVERTIME card (THE WIN IS BOOKED, EVERY MINUTE, ONE STEP HARDER), a
  gong, a pink flash, the act's music, then step 1's omen. Each step's banner says its omen, never the minute's number
  (Curtis, 4 Dec): `ArenaFateView.omen_banner` (the run minutes' look) with `Lore.overtime_line(step)` (`Lore.OVERTIME_LINES`:
  THE HORDE RETURNS ... HOLD UNTIL DAWN) at 2x in ember over `ArenaOvertime.ot_omen_line`: FOES +x% HEALTH  -  HORDE
  +y% in the omen's ink and HOLD n MORE MINUTES in gold (THE LAST MINUTE at step 10). A plate right of the clock: OVERTIME m:ss,
  a pip a step (the current one blinks) and the minute's progress. THE TOWER HOLDS: a framed gold card high on the
  screen (the wizards stay in view under it), turning gold rays, fireworks round the party, the victory sound. The
  results' title is THE TOWER HOLDS when it held; under it WON AT the win's time + OVERTIME its time.
- Booking. `EV_BOOKED` books the win through `ArenaEvents.book_run_once` (once a run, as a game over would). At the
  end `on_gameover` keeps the screen a victory and books Overtime's own part from the record (`book_overtime` ->
  `Profile.finish_overtime`: its seconds and kills pay crystals as a run's do, `ot_best[str(step)]` keeps the best
  time at the step, the run's score can raise the best scores; no new run is counted); a quit books it as it stands
  (`book_now`). The pay line adds OVERTIME +n. The lobby's step row shows the step's best (`Title._draw_ot_best`:
  OVERTIME m:ss, OT m:ss when the row is tight, an hourglass and m:ss on SEAL II's long rule; `ot_best_form` keeps
  8 px each side of the rule). A scripted run writes nothing (`Save.write`).
- Bots: a party in Overtime plays as in act III; nothing new to learn (the offer is seat 1's, a human's). Autotest
  `--overtime[=SECONDS]` (staged into Overtime after a booked win, `WorldOvertime.stage`) and `--overtime=offer` (staged
  as just won, the offer opens and seat 1 says yes 4 s in); shots `ot_offer`, `ot_card`, `ot_omen_<step>`, `ot_plate`,
  `ot_holds`, `ot_results`. Tests `tests/unit/test_overtime.gd`; `sim_horde` row `horde_overtime_4p` (four wizards at
  the last step); coverage row `overtime` (`tests/bot/cover/boss_rewards.gd`).

## The Daily Draw (stage 3, job B1: `daily`)
- `Daily` (`game/logic/daily.gd`, pure, no clock): a day is a key `yyyy-mm-dd` (`is_key` checks the calendar);
  `seed_of(key)` is FNV-1a of a salt and the key (31 bits, never 0), the same on every machine; `reading_of(key)` deals
  one card for one seat from every built Reading (`Readings.deal` past any profile's locks) with the day's dice;
  `SEAL` WIZARD (0); `FIRST_PAY` 1.5.
- The menu reads the date (UTC: `Title._today`, `Time.get_date_dict_from_system(true)`; a scripted run may name it
  with `--daily=yyyy-mm-dd`). On the lobby's step row the Daily Draw stands left of APPRENTICE (`Title.DAILY_VIEW`):
  once THE LAST LICH opened it (`Profile.opened()["daily"]`) stepping onto it sets `Net.set_daily(today)` (the step
  becomes WIZARD); the row shows a card mark, DAILY DRAW, the date, TODAY and BEST (the profile's) and the crystals'
  multiplier, or THE LAST LICH OPENS IT. `Net.daily` travels with the roster (`_sync_roster`'s third value) and is
  cleared at `Net.shutdown`.
- START deals the day's card, not voted: the Reading table opens with that one card face down, turns it and holds it
  face up (`DAILY_WAIT`, `DAILY_HOLD`), THE DAILY DRAW and the date under it; then the run starts. `World.apply_daily`
  (after `apply_reading`) seeds the run with the day (`rng` and the loot stream, as `_init` does) and applies the day's
  Reading when the table kept none; the hero plays as she is. Credited `daily` as the doors open.
- Booking. The run's dict carries `"daily"` (`ArenaEvents.book_run_once`); `Profile._book_daily` keeps `daily_day`,
  `daily_day_best` and `daily_best` and pays the day's first finish x1.5 (`last_pay["daily"]`, the pay line's DAILY
  X1.5). No leaderboard. Tests `tests/unit/test_daily.gd`; coverage row `daily`.

## Relics (`docs/content_list.md` § 55)
- Rows. Eight `Loot.ITEMS` rows of `Loot.KIND_RELIC` (appended, indices 10 to 17: they travel in events), `RELIC_*` 0 to 7 in their effect column (`Loot.relic_of`, `relic_index`), weight 6 each: 48 of 123, so a solo run's ~20 chests hold about 8. `Loot.worn` (armour or relic) is what the satchel, the finds and the prismatic chest read: a relic is kept, booked and made a keepsake as armour is (`Profile.keep_list`, `_book_satchel`, `Hero.clean_pocket`/`from_dict` through `Loot.is_worn_key`), and ULTRA RARE rolls only worn rows (`Loot._item_weight`), so a v3 save reads unchanged. `Loot.relic_words` is the KEEP box's stat line ("2 BOLTS", "STONE 3S", "20% IGNITE"...).
- Strength. `Player.relics` (a PackedFloat32Array by `RELIC_*`) holds each relic's strength: her first copy's RARITY_MUL, whole, and each later copy's joined by the copies rule (6 Dec, job "late"; `WorldRelics.stacked`): a later copy adds its RARITY_MUL x (1 - the strength she holds / `relic_strength_cap` 4), so copies stack toward 4 and none adds past it (a COMMON then a RARE: 1 + 1.5 x 0.75 = 2.125; a cap of 0 adds them up, as before) (`WorldRelics.give`; `wear` takes a chest's piece or a satchel's, armour or relic). The rules multiply their base by it (bolts `Loot.relic_bolts`, stone seconds, ignite chance, raven damage, kills per heart `Loot.relic_kills_per_heart`, gold per charge, burst chance, gilded-chest chance). The snapshot's `P_RELICS` (`P_GOLD` + 16, so `P_FLOATS` = `P_GOLD` + 17 and the LAN join check's width grew by one) packs 3 bits a relic: the highest tier one copy of that strength reaches, + 1 (`relic_bits`, `bits_level`).
- Rules (`game/logic/world/relics.gd`, `WorldRelics`; numbers in Tuning's "Relics" group; damage in her relic's foe health, `WorldRelics.unit`: the horde's (`WorldWaves._hp_scale`) of the minute she found her first copy (`Player.relic_wave`), each later copy bringing it `relic_copy_minutes` (1) nearer this minute (the copies rule, `WorldRelics.give`; it was the latest copy's minute until 6 Dec), grown `relic_hp_growth` a minute since, never faster than the horde's (the climb's rule b); on a boss `WorldRelics.per_foe_health` makes each foe health a hit is worth `relic_boss_share` of the boss's full health, whatever the minute (rule a); through `_damage_enemy` as hers, credited to `Results.SRC_RELIC` + the relic, so the damage page names the relic). One-line hooks: `_kill_enemy` → `relic_kill` (MJOLNIR's kill count and waiting strikes, ANUBIS' heart bank, HYDRA's burst (at most `relic_hydra_cap` fangs in flight over every wizard: a chain of kills cannot grow without end), the FLEECE's gilded chest `World.PK_CHEST_GILT` beside an elite's, opening RARE or better); `_damage_enemy` → `relic_hit` (the COAL; a killing hit's spark leaps to the nearest foe within `relic_coal_leap`); `_update_enemy` → `stone_hold` (MEDUSA's stone: held still, touching nothing, `World.ST_STONE`; a boss only slowed); `hurt_player` → `relic_hurt` (MEDUSA's gaze); `_update_pickups` → `obol_pull` (coins and gems from `relic_obol_reach` times her reach; one brought from beyond it is marked hers, `Pickup.moon`), `_collect` → `relic_gold` (each `relic_obol_gold` / strength buys a nova charge); `World.step` → `relics_step` (only once anyone holds one: `World.relics_on`): the strikes, the ravens (`raven_t`, `raven_dive`), the fangs (`World.fangs`, `WorldRelics.Fang`), the burns (`World.burning`, `World.ST_BURNING`). `World.state_hash` adds the relics' hidden state (`hash_into`) only once anyone holds one, so a run without relics hashes as before. Credits (`Results.use`): `relic_<key>` where each effect lands.
- The boss rule (6 Dec, job "bossfight"; `WorldEnemies.uncast_room`, called from `_damage_enemy` for a hit marked
  `uncast`): a hit on a boss she did not cast, every relic's (`WorldRelics._hit`: MJOLNIR SHARD's bolts, HYDRA'S
  TOOTH's fangs, the raven's dives, PROMETHEUS' COAL's burns) and JUSTICE's bursts (`WorldCasting._update_bursts`),
  takes at most `boss_room_share` of the boss's full health a second. Each boss has one room for them all
  (`Enemy.uncast_left`, `uncast_t`): full when first met, it holds `boss_room_secs` seconds' worth and fills again at
  `boss_room_share` a second on `World.time`; a hit takes what it can of the room, after her multipliers. Such hits
  came as fast as the party killed and found relics, not as the boss was tough, so no health number could lengthen a
  fight they carried; with the room no one of them can take half a boss in a fight under two minutes
  (`boss_room_share` x (120 + `boss_room_secs`) < 0.5, the test's first check). The hit still lands, flashes
  (`EV_HIT`) and is credited; her spells (HEX's and EVIL EYE's bursts too) are not held. `World.state_hash` adds the
  room of the boss on the field (`World.boss`) once a hit has met it. `test_relics.gd`:
  `test_boss_rule_a_hit_she_did_not_cast_takes_at_most_a_share_of_a_boss_a_second`,
  `test_boss_rule_the_raven_and_a_burn_share_the_room`.
- Events. `World.EV_RELIC` (68): a = her seat (+ `WorldRelics.FIRST` 8 the first time this relic of hers acts this run), b = `Vector3i(RELIC_*, ACT or END, detail)`; the table in `relics.gd`'s header. HYDRA's detail carries the burst's turn (`fang_angle`), so the arena flies the same fangs.
- On screen (`ArenaRelicView`, `game/arena/relic_view.gd`, attached in `Arena._ready`; pictures `RelicArt`, `game/art/relic_art.gd`: a 16 px icon per relic, the raven's two flaps, the ankh). MJOLNIR: a bold bolt from the screen's top under the HUD to the foe (`bolt_path`: down beside her, never through her body), a flash, a ring, sparks, a scorch, thunder (`explode` low, `zap`) and a shake. MEDUSA: red eyes over her, a ring out to the gaze's reach, a hiss (`whisper`, `rune_bad`); a stone foe puffs grey dust, is tinted grey with a grey coat and cracks and holds its frame (`foe_tint`, `draw_coat`, asked by `ArenaDrawEnemies`); it cracks off in shards as it wakes (`hit_4`). COAL: a spark (`shoot_fire`); a burning foe flickers orange and sheds embers. RAVEN: circles over every wizard who holds it (from `P_RELICS`), dives (`arrow`) leaving dark feathers, strikes in feathers (`hit_2`) and flies back. ANUBIS: a gold ankh rises over her, her HUD hearts ringed in gold (`heal`, a soft `bell_toll`). OBOL: a coin pops off her in a gold flash (`coin`) and flips on an arc, a trail of sparks behind it, to her HUD's newest nova pip, which lights as it lands (`ArenaDrawArcana.tower_flash`, `charge`). HYDRA: a venom burst (`slime`) and the fangs flying out, glowing; a strike sparks (`hit_3`). FLEECE: a gold column, ring and sparkle and GILDED CHEST where the gilded chest drops (`star`, `powerup`); the chest is its own gold sprite (`chest_gilt`) with the rare chests' pillar of light and NINE OF PENTACLES' X2. The first act of each of her relics puts a plate over her (`RvPlate`: its icon in a frame of her tier's colour, its name at 2x, 1.5 s, PLATE_HEAD px above her body so her raven, eyes and ankh show under it), placed clear of every wizard's body, of a banner and of a chest's reel over her (`plate_rect`, `reel_box`), kept off by the floating words (`Fx.keep_clear`; words already up are lifted over it, `_lift_words`); two at once take turns. The reel lands on a relic's own icon (`RelicArt.reel_icon`); the KEEP box, the keepsake line and the satchel's box over her draw it through `SatchelArt.draw_piece`. Holdings: the HUD panels have no room for eight icons, so the pause screen lists each wizard's relics in tier frames (`draw_pause`).
- Bots (`SmashBot`): with the OBOL a coin or gem is worth `RELIC_GOLD` times more (it is nova charges); with the FLEECE she aims at the nearest elite in range first (its kill is a second chest); a gilded chest is worth more than a rare one. MEDUSA and the rest change no best play (they act by themselves).
- Tools: `--autotest --relic=mjolnir@2,raven` puts the relics (key[@tier]) on every wizard at the start (films, the coverage robot); with it `relic_<key>.png` is shot as each relic's look is at its height (`look_up`), `relic_plate.png` and `relic_reel.png`. The coverage family `relics` (`tests/bot/cover/relics.gd`) deals each and proves its credit in a real run. `sim_horde`'s `horde_relics_4p` holds the step's cost at the cap with all eight on every wizard at ULTRA RARE (their damage off so the foes stay: the ravens, the coal's sparks and burns); the nearest-foe search (`_nearest`) asks the World's grid.

## A rise in a boss fight (6 Dec, job "late": the pair rule)
- `WorldPlayers._rise` (an ally's ritual, SANCTUARY's raise, THE NINTH PAGE's `raise_fallen`, an apprentice's free
  get-up): while a boss stands (`World.boss`) and the party holds two or more human wizards (`World.humans`), the
  fallen wizard stands with `boss_ritual_hearts` (1.0, Tuning's "Fallen" rows) of her hearts, rounded up; any other
  rise gives half, as before. A solo hero (her apprentices are not humans) is not moved. Why: in 21 pair Archlich
  fights on main (19 lost) a wizard raised with half her hearts fell again within 15 s in 43 of 76 rituals (a median
  12 s; getting up by herself, whole, 30 s), the horde dealing 70% of the hearts lost (`docs/handoff.md`, "The late
  game"). Test: `test_world_fallen.gd`, `test_pair_rule_in_a_boss_fight_a_ritual_raises_her_whole`.

## The Archlich's pace (7 Dec, job "pace")
- The floor (`Bosses.pace_hold`, asked by `BossLich._arch_turn`): she turns to ASCENDANT no sooner than (1 - 0.75) x
  `arch_pace_secs` (100: 25 s) into her fight and to THE NINTH PAGE no sooner than (1 - 0.35) x it (65 s); a party
  that brings her to a line sooner sees her turn at once and hold it, untouchable as in any turn, till then, so no
  won fight lasts under a minute. Her fight's clock: `Bosses.fight_secs`, her age since `Bosses._make_final`
  (`Enemy.final_t`). Test `test_bosses.gd`, `test_pace_rule_she_cannot_be_hurried_past_a_phase`.
- The doom, THE LAST PAGE (`Bosses.last_page`, asked first by `Bosses.think`, so no turn delays it): `arch_doom_secs`
  (240) into her fight, while she stands and the run is undecided, she turns a last time (`Bosses.phase_turn`: her
  turn and `EV_PHASE`'s sound; her turns made `BossLich.LAST_PAGE`) and every wizard standing or fallen is out (lives
  0, a death booked, `EV_PDIE`'s "IS OUT!"), a solo wizard waiting to return from a death too (lives 0, her respawn
  dropped, her death already booked), so `World.step`'s end check loses the run, booked and paid as any loss at that
  minute. `World.snapshot()["boss_doom"]` (`Bosses.doom_left`) is the seconds left to it while she stands, counting
  down from `arch_doom_secs`, -1 with none pending (no Archlich, the doom off at 0, the run decided); the arena draws
  it (THE LAST PAGE on screen, `DoomView`). Not a card's rule: `SmashBot` needs nothing. Tests `test_bosses.gd`,
  `test_pace_rule_the_last_page_at_her_doom_the_party_falls`,
  `test_pace_rule_the_last_page_takes_a_solo_wizard_waiting_to_return`.
- A blast no spell made is credited to no spell (`WorldHazards._fire`'s ON_BLAST, `Bosses.crush`): `World.stat_src`
  is -1 while it lands and put back after. A cast leaves its spell in `stat_src` and nothing put it back, so the
  results credited a boss's or a bloat's blast on the horde, and the chandelier's crush, to the last spell cast (0.8
  to 15.2% of a first-win run). Test `test_hazards.gd`, `test_a_blast_no_spell_made_is_credited_to_no_spell`.

## The table between runs (stage 3, job U2: a party that stays seated)
- Rules: `TableRules` (`game/logic/table_rules.gd`, pure; `tests/unit/test_table_rules.gd`), carried out by
  `Arena._results_input` / `_results_act` / `_take_road` / `_results_tick`, `ArenaResultsView._draw_roads`,
  `Title._open_held_lobby`, `SanctumView` and `Net` (`hold`, `hold_table`, `end_to_lobby`, `_wait_at_table`). Tests
  `test_table_rules`, `test_results_flow`, `test_net_roster`; the bot's again shard plays it.
- The first page: any seat's confirm (a fresh arrow key, a tap, as before; a pad with no seat does nothing) turns it.
  While another seat's KEEP box shows unmarked (`ArenaResultsView.keep_choosing`) the turn waits `TableRules.WAIT` 3 s
  at most (`Arena.turn_wait`) and the prompt says UNMARKED BOXES KEEP WHAT THEY SHOW and the seconds left (each step is
  saved at once, so her box holds what it shows); it goes at once when she marks it or on a second press, and back
  stays on the page.
- The second page (the damage cards) ends in three roads at `ArenaResultsView.ROAD_Y` 222, 232, 242, in the pause
  menu's idiom: PLAY AGAIN (where the cursor starts), THE SANCTUM, QUIT TO TITLE. Only the leader (`Arena._may_end_run`:
  the keyboard, mouse or touch, or this machine's lowest seat's device) moves the cursor, takes a road and goes back to
  the first page (the boxes can be changed again); another seat's confirm shows P1 CHOOSES WHERE THE TABLE GOES for a
  moment. Each seat's own `cards` (E, I for the second keyboard, LB; a click or tap on the mouse seat's card) turns her
  card to her reading (the first page's card) and back. A tap on a road takes it; on the title above the cards it
  takes the page back. The cards give up damage rows (the smallest shares) only when the class rows the first page had
  no room for would reach the roads (`damage_rows_shown`).
- PLAY AGAIN holds the table (`Net.hold` `HOLD_AGAIN`) and goes to the title, which opens the lobby with every seat in
  and presses its START at once (`Title._open_held_lobby`, `_begin`, R3's own path): the Reading is dealt as before
  every run once it is open, else the run starts; the same Seal (`_clamp_lobby_seal`), a new seed, each seat's hero
  read again from the profile (`Net.refresh_seat_heroes` once the run is booked and again in the lobby, so the class XP
  the run gave plays). The Daily Draw is chosen again in each lobby, as `Net.shutdown` always made it: after one, PLAY
  AGAIN starts a plain run at the Seal the day set (`Daily.SEAL`), the Reading dealt when it is open.
- THE SANCTUM holds it (`HOLD_HUB`): the leader's seat walks, drawn as her seat's hero (`SanctumView._walker_row`);
  every other roster row stands still at `TableRules.WAITING_SPOTS` with its P<n> (A<n> an apprentice) tag
  (`waiting_rows`; not in the room's logic: no pots, no blocking). Once Morvane's word is over the room says THE TABLE
  WAITS AT THE PORTAL; a waiting local seat's back frees her seat (P3 LEAVES THE TABLE); a hero picked in the mirror is
  the walker's seat hero. The portal opens the lobby with every seat still in (`TableRules.title_opens`: `OPEN_HELD`);
  the walker's own back goes to the title and breaks the table up, as QUIT TO TITLE and every other way to the title do.
- LAN. At the game over (once booked) the host takes heroes and joins again (`Net.end_to_lobby`: `in_game` false, the
  door open, discovery on), so a guest's KEEP pick (re-sent at each step, `keep_step`) and class XP reach it and a
  dropped or new guest can join for the next run; `begin_game` shuts the door again. When the host takes PLAY AGAIN or
  THE SANCTUM, `Net._wait_at_table(road)` sends each guest to her own LAN LOBBY with her seats (`HOLD_GUEST`); while her
  host walks the Sanctum its foot says THE HOST IS IN THE SANCTUM: YOUR SEAT IS KEPT, and the host's held lobby tells
  them it is back (`tell_guests_lobby`). The host's START then brings them into the run with no address typed. On a
  guest's results the roads' place says P<n> CHOOSES WHERE THE TABLE GOES; her back leaves the table.
  `_wait_at_table` is the file's last rpc and its name sorts after every older one: Godot numbers a node's rpcs by
  their sorted names, so an older build still reaches `_request_join` and gets its refusal (`test_net_roster` pins it).
- The join check: `Net.join_key()` = `TableRules.join_key_of(G.VERSION, World.row_widths())`, the version and every fixed
  row width of the snapshot by its row's key ("0.9.0/e=10,es=5,f=4,hz=10,k=4,o=8,ot=4,p=70,r=8,s=6,sh=7,u=2,w=20"). A
  guest sends it with each join and the discovery packet carries it (`Net.listed_game`); any difference is refused with
  HOST HAS VERSION and the host's version. `World.row_widths()` lists the rows; a test builds a real snapshot and checks
  each row against it, and changes each width in turn.
- Scripted runs keep their flow: no Reading, no press waited for (the turn's wait is bounded), nothing written.

## The arena's draw order and light budget (5 Dec 2026)
- Back to front: floor and decals, `env_layer`, `env_add` (the rune circles and marks: under every foe), `ent_layer` (pickups, then the crowd with its dark edge), the room's light (`ArenaLighting`), `Fx` (particles, bolts, flashes: additive), `shot_layer` (the shots: over the foes on purpose), the wizards, the enemy shots, the HUD.
- `LightBudget` (`game/arena/light_budget.gd`) caps overlapping additive light: past a knee each bolt, flash, spark, shot and floor circle keeps `knee / count` of its light, never below its floor (`Fx.BOLT_KNEE`, `FLASH_KNEE`, `SPARK_KNEE`, `ArenaDrawFx.SHOT_KNEE`, `ArenaDrawWorld.RUNE_KNEE`). A calm screen is untouched. `Fx.light_share` (the lowest share) and the shots' share make `ArenaDrawEnemies._edge`: on a busy screen every boss and elite, and up to `EDGE_MAX` plain foes, get a 1 px dark edge (`EnemyView.draw_edge`) and their hit flash is not pure white. Test: `tests/unit/test_light_budget.gd`.

Hit flash (foes, `ArenaDrawEnemies`): a struck foe is drawn as itself with its white silhouette laid over it, `FLASH_CALM` (0.6) clear on a calm screen down to `FLASH_BUSY` (0.3) on the busiest (`LightBudget.mix` on the light budget's `busy`), so it keeps its colours and shape; the boss is drawn once more at `BOSS_AGAIN` alpha on the wizards' layer, over the additive magic.
