class_name Achievements
extends RefCounted
## The Book of Deeds: the catalogue of achievements and which ones a finished run earns. Pure data plus a rule per
## deed, read from the run's Results record and a small `party` dictionary. The Platform autoload unlocks them on
## Steam (the host's account: with Remote Play Together only the host runs the game), and Profile keeps the earned
## ones (`deeds`), pays their crystals once and shows them in the Sanctum's Book of Deeds. The API names must match
## the Steamworks admin page for the Steam ones (the first 14); the rest live in the Book alone until added there.

## [api name, display name, description, crystals paid once, secret (shows as ??? until earned; optional)].
## Append new ones at the end: the Steam names and the save file's names never change.
const LIST: Array = [
	["ARCHLICH", "THE LAST LICH", "Slay the Archlich and win a run.", 50],
	["SOLO_WIN", "LONE WIZARD", "Win a run alone.", 30],
	["PARTY_WIN", "FULL TOWER", "Win a run with four wizards.", 25],
	["FLAWLESS", "UNTOUCHED", "Win a run without any wizard losing a life.", 40],
	["LICH", "LICH BANE", "Slay the Lich Lord.", 15],
	["TEN_MINUTES", "HOLD THE TOWER", "Survive for 10 minutes.", 10],
	["BLESSED", "BLESSED BE", "Draw The Sun for the whole party at the fate card.", 5],
	["CURSED", "WORTH IT", "Draw Death for the whole party at the fate card.", 5, true],
	["JACKPOT", "JACKPOT", "Hit the jackpot at a rune altar.", 10],
	["ULTRA", "ULTRA RARE", "Find ultra rare loot in a chest.", 50],
	["EVOLVE", "EVOLUTION", "Evolve a spell.", 10],
	["COMBO_200", "TOTAL SORCERY", "Chain a 200 kill combo.", 20],
	["SEAL", "THE KEY OF SOLOMON", "Evolve Rune Circle into the Seal of Solomon.", 25, true],
	["OMENS", "OMEN-PROOF", "Survive all three omens.", 20],
	["WIN_MAGE", "THE MAGICIAN", "Win a run with a Mage among the players.", 10],
	["WIN_KNIGHT", "THE CHARIOT", "Win a run with a Knight among the players.", 10],
	["WIN_ARCHER", "THE HERMIT'S AIM", "Win a run with an Archer among the players.", 10],
	["WIN_PRIEST", "THE HIEROPHANT", "Win a run with a Priest among the players.", 10],
	["WIN_PALADIN", "STRENGTH", "Win a run with a Paladin among the players.", 10],
	["WIN_HUMAN", "ALL TOO HUMAN", "Win a run with a Human among the players.", 10],
	["WIN_ELF", "LONG IN THE TOOTH", "Win a run with an Elf among the players.", 10],
	["WIN_DWARF", "DEEP AND STUBBORN", "Win a run with a Dwarf among the players.", 10],
	["WIN_ORC", "POLITE FURY", "Win a run with an Orc among the players.", 10],
	["TRINITY", "BALANCED READING", "Win a run with a tank, a healer and a ranged hero among the players.", 20],
	["EVO_ARCANE", "STRAIGHT AND NARROW", "Evolve Arcane Bolt into Astral Lance.", 15],
	["EVO_FIRE", "FIRE AND LIGHTNING", "Evolve Fireball into Thunderfire.", 15],
	["EVO_FROST", "WHITEOUT", "Evolve Frost Fan into Blizzard.", 15],
	["EVO_STORM", "THE PERFECT STORM", "Evolve Chain Lightning into Tempest.", 15],
	["EVO_STAR", "THE STARS ALIGN", "Evolve Starfall into Comet Rain.", 15],
	["EVO_BONE", "TO THE MARROW", "Evolve Bone Spear into Ossuary Lance.", 15],
	["EVO_CANDLE", "LET THERE BE MORE LIGHT", "Evolve Vigil Candle into Consecration.", 15],
	["BOSS_CHANDELIER", "BRING DOWN THE HOUSE", "Slay the Bone Chandelier.", 15],
	["BOSS_GHOSTWRITER", "THE LAST WORD", "Slay the Ghost Writer.", 15],
	["WIN_ARCHMAGE", "THE UPPER SHELF", "Win a run at Archmage.", 20],
	["WIN_SEAL_1", "FIRST SEAL BROKEN", "Win a run at Seal I.", 25],
	["WIN_SEAL_2", "SECOND SEAL BROKEN", "Win a run at Seal II.", 30],
	["WIN_SEAL_3", "THIRD SEAL BROKEN", "Win a run at Seal III.", 30],
	["WIN_SEAL_4", "FOURTH SEAL BROKEN", "Win a run at Seal IV.", 35],
	["WIN_SEAL_5", "FIFTH SEAL BROKEN", "Win a run at Seal V.", 40],
	["WIN_SEAL_6", "SIXTH SEAL BROKEN", "Win a run at Seal VI.", 45],
	["WIN_SEAL_7", "SEVENTH SEAL BROKEN", "Win a run at Seal VII.", 50],
	["WIN_SEAL_8", "THE LAST SEAL", "Win a run at Seal VIII.", 50, true],
	["REVIVE_3", "SECOND WIND", "Raise 3 fallen allies in one run.", 10],
	["REVIVE_25", "UNIONISED DEAD", "Raise 25 fallen allies over all your runs.", 20],
	["KILLS_1K", "BODY COUNT", "Slay 1,000 foes over all your runs.", 10],
	["KILLS_10K", "MASS GRAVE", "Slay 50,000 foes over all your runs.", 25],
	["KILLS_100K", "THE LONG HARVEST", "Slay 100,000 foes over all your runs.", 50],
	["HERO_10", "JOURNEYMAN", "Raise a hero to class level 10.", 15],
	["ALL_CARDS", "THE FULL DECK", "Collect every monster card.", 40],
	["ALL_SECRETS", "NOTHING LEFT UNSAID", "Find every secret in the game.", 30, true],
	["APPRENTICES", "THE MASTER'S HAND", "Win a run with only apprentices beside you.", 20, true],
	["FAST_WIN", "ON SCHEDULE", "Win a run with four heroes before 16:30.", 30],
	["EVO_CLEAVE", "WIDDERSHINS", "Evolve Cleave into Whirlwind.", 15],
	["FIRST_CARD", "THE QUERENT", "Find your first monster card.", 25],
	# docs/content_list.md § 50: eleven more, 65 in all.
	["LEVEL_5", "THE FIRST PAGE", "Reach party level 5 in a run.", 5],
	["FALLS_5", "THE TOWER REMEMBERS", "Fall in five runs.", 10],
	["EVO_LODESTAR", "TRUE NORTH", "Evolve Arcane Bolt into Lodestar.", 15],
	["EVO_GREEK", "IT BURNS ON WATER", "Evolve Fireball into Greek Fire.", 15],
	["EVO_VEIL", "COLD COMFORT", "Evolve Frost Fan into Winter Veil.", 15],
	["EVO_DIES", "DAY OF WRATH", "Evolve Chain Lightning into Dies Irae.", 15],
	["EVO_HEX", "THE LONG STARE", "Evolve Hex into Evil Eye.", 15],
	["EVO_BLADES", "SHALL WE DANCE", "Evolve Spirit Blades into Danse Macabre.", 15],
	["TWO_ROADS", "TWO ROADS", "Evolve one spell both ways.", 25],
	["OVERTIME", "AFTER HOURS", "Last the whole of Overtime.", 30],
	["DAILY", "CARD OF THE DAY", "Win a Daily Draw.", 20],
]

const C_API := 0
const C_NAME := 1
const C_DESC := 2
const C_CRYSTALS := 3
const C_SECRET := 4

const TEN_MINUTES := 600.0
const COMBO_DEED := 200
## The runs that count as fast: a win in under this many seconds with FAST_PARTY heroes.
const FAST_SECONDS := 990.0
const FAST_PARTY := 4
const PARTY_SIZE := 4
## Allies raised in one run for REVIVE_3.
const REVIVES_RUN := 3
## A hero's class level for HERO_10.
const HERO_LEVEL := 10
## The party level THE FIRST PAGE asks for, the runs lost THE TOWER REMEMBERS counts (over all runs), and how far into
## Overtime AFTER HOURS is (its whole: Tuning's ot_minutes, ten, at which THE TOWER HOLDS), s.
const PARTY_LEVEL := 5
const RUNS_LOST := 5
const OVERTIME_SECONDS := 600.0

## Most lines the results screen gives the cards found and deeds earned in a run; a longer list ends in "+K MORE".
const RESULT_LINES := 3
## Most letters a results line holds (the 480 px screen less its margins), and what parts a deed's line from what it
## opens (the results screen draws that part in its own colour: opens_tail).
const RESULT_CHARS := 76
const OPENS_GAP := "   "
## The names of the unlock track's keys (Profile.OPENS) that are no catalog row, Reading card, class or race.
const OPEN_NAMES := {"reading": "THE READING", "overtime": "OVERTIME", "daily": "THE DAILY DRAW"}

## The rules of the deeds past the first 14: api name -> [kind, argument] (evo: [kind, spell, evolution id]). Kinds
## (what `earned` checks):
## win_class: won with this Classes index in the party. win_race: the same for a Races index. trinity: won with a
## tank, a healer and a ranged hero. evo: the Spells index whose evolution was taken, the first (id 1) unless the row
## names the second (2: LODESTAR, GREEK FIRE, WINTER VEIL, DIES IRAE). boss: a Bestiary type slain
## (an act boss moment). seal: won at this Seals step or above. revives_run, revives_all, kills_all, hero_level:
## at least the argument of that count. cards: every monster card found (party's monster_cards, the Seal cards left
## out; argument unused). secrets: every one found (argument unused). some_cards: at least the
## argument of monster cards found. apprentices: won with
## one human and only apprentices beside them. fast: won with at least FAST_PARTY heroes in under the argument seconds.
## level: the party reached this level in the run (the record's best "level"). falls_all: at least the argument of runs
## lost over all runs (party's runs_lost). two_roads: both evolutions of one spell taken, this run's and the earlier
## runs' together (party's evos). overtime: the run's Overtime lasted the argument seconds (the record's). daily: won
## a Daily Draw (party's daily).
const RULES := {
	"WIN_MAGE": ["win_class", Classes.MAGE],
	"WIN_KNIGHT": ["win_class", Classes.KNIGHT],
	"WIN_ARCHER": ["win_class", Classes.ARCHER],
	"WIN_PRIEST": ["win_class", Classes.PRIEST],
	"WIN_PALADIN": ["win_class", Classes.PALADIN],
	"WIN_HUMAN": ["win_race", Races.HUMAN],
	"WIN_ELF": ["win_race", Races.ELF],
	"WIN_DWARF": ["win_race", Races.DWARF],
	"WIN_ORC": ["win_race", Races.ORC],
	"TRINITY": ["trinity", 0],
	"EVO_ARCANE": ["evo", World.SP_ARCANE],
	"EVO_FIRE": ["evo", World.SP_FIRE],
	"EVO_FROST": ["evo", World.SP_FROST],
	"EVO_STORM": ["evo", World.SP_STORM],
	"EVO_STAR": ["evo", World.SP_STAR],
	"EVO_BONE": ["evo", World.SP_BONE],
	"EVO_CANDLE": ["evo", World.SP_CANDLE],
	"EVO_CLEAVE": ["evo", World.SP_CLEAVE],
	"BOSS_CHANDELIER": ["boss", Bestiary.CHANDELIER],
	"BOSS_GHOSTWRITER": ["boss", Bestiary.GHOSTWRITER],
	"WIN_ARCHMAGE": ["seal", 1],
	"WIN_SEAL_1": ["seal", 2],
	"WIN_SEAL_2": ["seal", 3],
	"WIN_SEAL_3": ["seal", 4],
	"WIN_SEAL_4": ["seal", 5],
	"WIN_SEAL_5": ["seal", 6],
	"WIN_SEAL_6": ["seal", 7],
	"WIN_SEAL_7": ["seal", 8],
	"WIN_SEAL_8": ["seal", 9],
	"REVIVE_3": ["revives_run", REVIVES_RUN],
	"REVIVE_25": ["revives_all", 25],
	"KILLS_1K": ["kills_all", 1000],
	"KILLS_10K": ["kills_all", 50000],
	"KILLS_100K": ["kills_all", 100000],
	"HERO_10": ["hero_level", HERO_LEVEL],
	"ALL_CARDS": ["cards", 0],
	"FIRST_CARD": ["some_cards", 1],
	"ALL_SECRETS": ["secrets", 0],
	"APPRENTICES": ["apprentices", 0],
	"FAST_WIN": ["fast", FAST_SECONDS],
	"LEVEL_5": ["level", PARTY_LEVEL],
	"FALLS_5": ["falls_all", RUNS_LOST],
	"EVO_LODESTAR": ["evo", World.SP_ARCANE, 2],
	"EVO_GREEK": ["evo", World.SP_FIRE, 2],
	"EVO_VEIL": ["evo", World.SP_FROST, 2],
	"EVO_DIES": ["evo", World.SP_STORM, 2],
	"EVO_HEX": ["evo", World.SP_HEX],
	"EVO_BLADES": ["evo", World.SP_BLADES],
	"TWO_ROADS": ["two_roads", 0],
	"OVERTIME": ["overtime", OVERTIME_SECONDS],
	"DAILY": ["daily", 0],
}


## Seconds into a run when the last omen's minute ends (World.OMENS lists them by wave).
static func omens_survived() -> float:
	var last := 0
	for o: Array in World.OMENS:
		last = maxi(last, int(o[0]))
	return last * 60.0


static func api_names() -> Array:
	var out: Array = []
	for row: Array in LIST:
		out.append(row[C_API])
	return out


static func count() -> int:
	return LIST.size()


## The row of an api name, [] when unknown.
static func row_of(api: String) -> Array:
	for row: Array in LIST:
		if row[C_API] == api:
			return row
	return []


static func crystals_of(api: String) -> int:
	var row := row_of(api)
	return 0 if row.is_empty() else int(row[C_CRYSTALS])


static func is_secret(api: String) -> bool:
	var row := row_of(api)
	return not row.is_empty() and row.size() > C_SECRET and bool(row[C_SECRET])


## The results screen's lines for the cards found in the run (Cards indices, "CARD FOUND: NAME" each, first) and
## the deeds it earned (Profile.last_pay.deeds, "DEED: NAME +CRYSTALS" each, then OPENS_GAP and what it opens when it
## opens something: "THE STAR OPENS"; those deeds first, shown_order): at most RESULT_LINES lines in all,
## the last one "+K MORE" when they do not all fit ("+K MORE DEEDS" when only deeds are left out).
static func result_lines(api_names_earned: Array, cards: Array = []) -> Array[String]:
	var out: Array[String] = []
	for c: Variant in cards:
		out.append("CARD FOUND: %s" % Cards.card_name(int(c)))
	for api: Variant in shown_order(api_names_earned):
		var row := row_of(str(api))
		var line := "DEED: %s +%d" % [str(api) if row.is_empty() else str(row[C_NAME]), crystals_of(str(api))]
		var opens := _opens_said(str(api), RESULT_CHARS - line.length() - OPENS_GAP.length())
		out.append(line if opens.is_empty() else line + OPENS_GAP + opens)
	if out.size() <= RESULT_LINES:
		return out
	var left := out.size() - (RESULT_LINES - 1)
	var only_deeds := cards.size() <= RESULT_LINES - 1
	out.resize(RESULT_LINES - 1)
	out.append("+%d MORE DEEDS" % left if only_deeds else "+%d MORE" % left)
	return out


## The deeds in the order the results screen names them: those that open something (Profile.OPENS) first, each part
## in the order earned.
static func shown_order(apis: Array) -> Array:
	var opening: Array = []
	var rest: Array = []
	for api: Variant in apis:
		(rest if opens_of(str(api)).is_empty() else opening).append(api)
	return opening + rest


## The part of a results line in the colour of what opens ("THE STAR OPENS"), "" for a line that opens nothing.
static func opens_tail(line: String) -> String:
	var i := line.find(OPENS_GAP)
	return "" if i < 0 else line.substr(i + OPENS_GAP.length())


## The content keys a deed opens on the unlock track (Profile.OPENS "deed" rows), in its order; [] for none.
static func opens_of(api: String) -> Array[String]:
	var out: Array[String] = []
	for row: Array in Profile.OPENS:
		if str(row[0]) == "deed" and str(row[1]) == api:
			for k: Variant in row[2]:
				out.append(str(k))
	return out


## A content key of the unlock track by name: a catalog row's (THE STAR), a Reading card's (ACE OF WANDS), OPEN_NAMES',
## or a class or race (THE KNIGHT, THE DWARF).
static func open_name(key: String) -> String:
	for i: int in range(Upgrades.count()):
		if Upgrades.key(i) == key:
			return Upgrades.display_name(i)
	var r := Readings.index_of(key)
	if r >= 0:
		return str(Readings.ROWS[r][Readings.NAME])
	if OPEN_NAMES.has(key):
		return str(OPEN_NAMES[key])
	for c: int in range(Classes.count()):
		if Classes.class_name_of(c) == key:
			return "THE " + key
	for c: int in range(Races.count()):
		if Races.race_name(c) == key:
			return "THE " + key
	return key


## What a deed opens, in words of at most `room` letters: "THE STAR", "THE KNIGHT, CLEAVE AND THE DWARF", the Reading
## with the cards it opens beside it as "THE READING AND 5 OF ITS CARDS"; when they do not fit, the first and a count
## ("THE PALADIN AND 3 MORE"). "" for a deed that opens nothing.
static func opens_words(api: String, room: int) -> String:
	var keys := opens_of(api)
	var names: Array[String] = []
	var cards := 0
	for k: String in keys:
		if keys.has("reading") and Readings.index_of(k) >= 0:
			cards += 1
		else:
			names.append(open_name(k))
	if cards > 0:
		var at := names.find(str(OPEN_NAMES["reading"]))
		names[at] = "%s AND %d OF ITS CARDS" % [names[at], cards]
	if names.is_empty():
		return ""
	var all := names[0]
	for i: int in range(1, names.size()):
		all += (" AND " if i == names.size() - 1 else ", ") + names[i]
	if all.length() <= room or names.size() == 1:
		return all
	return "%s AND %d MORE" % [names[0], names.size() - 1]


## A results line's words for what a deed opens, verb and all ("THE STAR OPENS", "... AND THE DWARF OPEN"), in at
## most `room` letters; "" for a deed that opens nothing.
static func _opens_said(api: String, room: int) -> String:
	var keys := opens_of(api)
	if keys.is_empty():
		return ""
	var verb := " OPEN" if keys.size() > 1 else " OPENS"
	return opens_words(api, room - verb.length()) + verb


# ---- the record the deeds of § 50 read (Profile keeps it) ----

## The catalog keys of the evolutions a run's record took (its evolve moments), in the order taken.
static func evolutions_in(record: Results) -> Array[String]:
	var out: Array[String] = []
	for m: Array in record.moments:
		if int(m[1]) != Results.M_EVOLVE or int(m[3]) < 0 or int(m[3]) >= Upgrades.count():
			continue
		var k := Upgrades.key(int(m[3]))
		if is_evolution_key(k) and not out.has(k):
			out.append(k)
	return out


## Whether `key` is an evolution's catalog key.
static func is_evolution_key(key: String) -> bool:
	for i: int in range(Upgrades.count()):
		if Upgrades.key(i) == key:
			return Upgrades.kind(i) == Upgrades.EVOLUTION
	return false


## The catalog keys of the evolutions the deeds held prove taken (each evo rule's, and THE KEY OF SOLOMON's SEAL OF
## SOLOMON), in the order the deeds were earned: an old save's roads for TWO ROADS.
static func evolutions_of_deeds(held: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for v: Variant in held:
		var api := str(v)
		var rule: Array = RULES.get(api, [])
		var row := -1
		if not rule.is_empty() and str(rule[0]) == "evo":
			row = Upgrades.evo_entry(int(rule[1]), int(rule[2]) if rule.size() > 2 else 1)
		elif api == "SEAL":
			row = Upgrades.evo_entry(World.SP_RUNE)
		if row >= 0 and not out.has(Upgrades.key(row)):
			out.append(Upgrades.key(row))
	return out


## TWO ROADS: whether `keys` (catalog keys) hold both evolutions of one spell (the four schools have two).
static func both_roads(keys: Array) -> bool:
	for sp: int in range(Spells.COUNT):
		var rows := Upgrades.evo_rows(sp)
		if rows.size() < 2:
			continue
		var all := true
		for r: int in rows:
			all = all and keys.has(Upgrades.key(r))
		if all:
			return true
	return false


## The deeds of § 50 a profile's record proves (Profile.from_dict earns and pays them on load: CL § 44's rule): a win
## passed party level 5 (THE FIRST PAGE); RUNS_LOST runs lost of `runs` (THE TOWER REMEMBERS), or, in a save written
## before these deeds (`old`), any win, so a won save keeps JUDGEMENT open as it had; an Overtime best (`ot_best`,
## step -> s) of OVERTIME_SECONDS (AFTER HOURS); both evolutions of a spell among `evos` (TWO ROADS).
static func proven_deeds(runs: int, wins: int, ot_best: Dictionary, evos: Array, old: bool) -> Array[String]:
	var out: Array[String] = []
	if wins >= 1:
		out.append("LEVEL_5")
	if runs - wins >= RUNS_LOST or (old and wins >= 1):
		out.append("FALLS_5")
	var best := 0.0
	for v: Variant in ot_best.values():
		best = maxf(best, float(v))
	if best >= OVERTIME_SECONDS:
		out.append("OVERTIME")
	if both_roads(evos):
		out.append("TWO_ROADS")
	return out


## The deeds an Overtime of `secs` earns as it ends (Profile.finish_overtime): AFTER HOURS for the whole of it.
static func overtime_deeds(secs: float) -> Array[String]:
	var out: Array[String] = []
	for api: String in RULES:
		if str(RULES[api][0]) == "overtime" and secs >= float(RULES[api][1]):
			out.append(api)
	return out


## API names of the achievements a finished run earned: from its record, whether it was won, and how long it
## lasted. `party` says who played and what the profile holds; every key is optional and a deed whose fact is
## missing is not earned: classes and races (Array of ints, one per hero a person plays: an apprentice earns no class or race deed), seal (the run's
## step), and the totals after this run: revives_total, kills_total, hero_level (the highest class level), cards
## (cards found), monster_cards (monster cards found, no Seal card: ALL_CARDS), secrets (secrets found), runs_lost
## (runs not won), evos (the catalog keys of the evolutions earlier runs took); and daily (the run was a Daily Draw).
## Who is an apprentice comes from the record (`ai`); the party's level and how far Overtime went too.
static func earned(record: Results, won: bool, seconds: float, party: Dictionary = {}) -> Array:
	var out: Array = []
	var size: int = record.stats.size()
	var deaths: float = 0.0
	for s: int in record.stats:
		deaths += record.stat(s, "deaths") + record.stat(s, "downs") # a fall that was raised still breaks FLAWLESS
	var kinds := {}
	var best_combo: int = 0
	var best_tier: int = 0
	var evolved := {}
	var bosses := {}
	for m: Array in record.moments:
		kinds[int(m[1])] = true
		if int(m[1]) == Results.M_EVOLVE:
			evolved[int(m[3])] = true
		if int(m[1]) == Results.M_COMBO:
			best_combo = maxi(best_combo, int(m[3]))
		if int(m[1]) == Results.M_CHEST:
			best_tier = maxi(best_tier, int(m[3]))
		if int(m[1]) == Results.M_ACT_BOSS:
			bosses[int(m[3])] = true
	if won:
		out.append("ARCHLICH")
		if size == 1:
			out.append("SOLO_WIN")
		if size >= PARTY_SIZE:
			out.append("PARTY_WIN")
		if deaths <= 0.0:
			out.append("FLAWLESS")
	if kinds.has(Results.M_LICH) or kinds.has(Results.M_ARCHLICH):
		out.append("LICH")
	if seconds >= TEN_MINUTES:
		out.append("TEN_MINUTES")
	if kinds.has(Results.M_BLESSING):
		out.append("BLESSED")
	if kinds.has(Results.M_CURSE):
		out.append("CURSED")
	if kinds.has(Results.M_JACKPOT):
		out.append("JACKPOT")
	if best_tier >= Loot.ULTRA:
		out.append("ULTRA")
	if kinds.has(Results.M_EVOLVE):
		out.append("EVOLVE")
	if best_combo >= COMBO_DEED:
		out.append("COMBO_200")
	if evolved.has(Upgrades.evo_entry(World.SP_RUNE)):
		out.append("SEAL")
	if seconds >= omens_survived():
		out.append("OMENS")
	var revives := 0
	var level := 0.0
	for s: int in record.stats:
		revives += record.revives(s)
		level = maxf(level, record.stat(s, "level"))
	var facts := {"won": won, "seconds": seconds, "size": size, "apprentices": record.ai.size(), "evolved": evolved,
		"bosses": bosses, "revives": revives, "party": party, "level": level,
		"ot_secs": float(record.overtime.get("secs", 0.0))}
	for api: String in RULES:
		var rule: Array = RULES[api]
		if _rule_met(String(rule[0]), int(rule[1]), facts, int(rule[2]) if rule.size() > 2 else 1):
			out.append(api)
	return out


## Who played, for `earned`: the classes and races of the heroes people play, from the snapshot's player rows
## (`cls`, `race`, `ai`), and the run's Seal step. An apprentice earns no class, race or party deed.
static func party_of(players: Array, seal: int) -> Dictionary:
	var classes: Array = []
	var races: Array = []
	for v: Variant in players:
		var p: Dictionary = v
		if bool(p.get("ai", false)):
			continue
		classes.append(int(p.get("cls", 0)))
		races.append(int(p.get("race", 0)))
	return {"classes": classes, "races": races, "seal": seal}


## Whether one rule of RULES holds for the run's facts (see `earned`); `sub` is an evo rule's evolution id.
static func _rule_met(kind: String, arg: int, f: Dictionary, sub: int = 1) -> bool:
	var party: Dictionary = f.party
	var won: bool = f.won
	match kind:
		"win_class":
			return won and (party.get("classes", []) as Array).has(arg)
		"win_race":
			return won and (party.get("races", []) as Array).has(arg)
		"trinity":
			return won and _has_trinity(party.get("classes", []))
		"evo":
			return (f.evolved as Dictionary).has(Upgrades.evo_entry(arg, sub))
		"level":
			return float(f.level) >= float(arg)
		"falls_all":
			return int(party.get("runs_lost", 0)) >= arg
		"two_roads":
			var keys: Array = (party.get("evos", []) as Array).duplicate()
			for r: Variant in f.evolved:
				if int(r) >= 0 and int(r) < Upgrades.count():
					keys.append(Upgrades.key(int(r)))
			return both_roads(keys)
		"overtime":
			return float(f.ot_secs) >= float(arg)
		"daily":
			return won and bool(party.get("daily", false))
		"boss":
			return (f.bosses as Dictionary).has(arg)
		"seal":
			return won and party.has("seal") and int(party.seal) >= arg
		"revives_run":
			return int(f.revives) >= arg
		"revives_all":
			return int(party.get("revives_total", 0)) >= arg
		"kills_all":
			return int(party.get("kills_total", 0)) >= arg
		"hero_level":
			return int(party.get("hero_level", 0)) >= arg
		"cards": # monster cards only (Profile's "monster_cards"; the Seal cards are paid by wins, not collected)
			return int(party.get("monster_cards", 0)) >= Cards.monster_count()
		"some_cards":
			return int(party.get("cards", 0)) >= arg
		"secrets":
			return int(party.get("secrets", 0)) >= Secrets.count()
		"apprentices":
			return won and int(f.size) >= 2 and int(f.apprentices) == int(f.size) - 1
		"fast":
			return won and int(f.size) >= FAST_PARTY and float(f.seconds) < float(arg)
	return false


## True when the classes cover a tank (a PALADIN's support counts as one), a healer and a ranged hero.
static func _has_trinity(classes: Array) -> bool:
	var tank := false
	var healer := false
	var ranged := false
	for c: Variant in classes:
		var role := Classes.role(int(c))
		tank = tank or role == Classes.ROLE_TANK or role == Classes.ROLE_SUPPORT
		healer = healer or role == Classes.ROLE_HEALER
		ranged = ranged or role == Classes.ROLE_RANGED
	return tank and healer and ranged
