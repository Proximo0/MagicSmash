class_name Loot
extends RefCounted
## In-run loot: rarity tiers, the chest item table and run gold values. Pure data plus seeded rolls; World opens
## chests and applies what they give. Everything here is earned in play (see docs/handoff.md, loot rules):
## nothing is bought, and run gold only exists inside a run.

const COMMON := 0
const RARE := 1
const EPIC := 2
const LEGENDARY := 3
const ULTRA := 4

const RARITY_NAMES := ["COMMON", "RARE", "EPIC", "LEGENDARY", "ULTRA RARE"]
## Chance weights per tier. A chest's luck (elites, the Lich) shifts weight up the tiers. LEGENDARY is the tier a
## lucky run sees (about 1 run in 6, solo); ULTRA RARE has no weight: it is never rolled in a chest, only given by
## the one prismatic chest of an ULTRA RARE run (run_rolls, World.ultra_run).
const RARITY_WEIGHTS := [60.0, 26.0, 10.0, 0.3, 0.0]
## How much stronger an item of each tier is than a common one.
const RARITY_MUL := [1.0, 1.5, 2.0, 3.0, 5.0]

const KIND_ARMOR := 0
const KIND_CONSUMABLE := 1
## A relic (docs/content_list.md § 55): a find that changes how she plays, each seen in the room as it acts
## (WorldRelics). Its effect column is its RELIC_* id, its base value 1: a copy's strength is RARITY_MUL[tier], and a
## second copy adds to the first (WorldRelics.give). The satchel treats a relic as armour (worn, kept, a keepsake).
const KIND_RELIC := 2

## Armor stats a wizard collects for the rest of the run (World adds them up per player).
const ST_MIGHT := 0 # damage, fraction added
const ST_FOCUS := 1 # spell cooldown, fraction removed
const ST_SWIFT := 2 # move speed, fraction added
const ST_VIGOR := 3 # max hearts added
const ST_WARD := 4 # chance to shrug off a hit
const ST_GREED := 5 # run gold, fraction added
const STAT_COUNT := 6

## The relics, by the effect column of their rows (WorldRelics reads each one's strength by this id).
const RELIC_MJOLNIR := 0 # every so many kills she makes, lightning strikes the nearest foes
const RELIC_MEDUSA := 1 # when she loses a heart, the foes near her turn to stone (a boss is only slowed)
const RELIC_COAL := 2 # her hits may set a foe burning
const RELIC_RAVEN := 3 # a raven circles her and dives at the nearest foe
const RELIC_ANUBIS := 4 # every so many kills she makes, she heals a heart
const RELIC_OBOL := 5 # coins and gems fly to her from further off; her gold buys nova charges
const RELIC_HYDRA := 6 # a foe she kills may burst into fangs
const RELIC_FLEECE := 7 # an elite she slays may drop a second chest, gilded
const RELIC_COUNT := 8

## Consumable effects, used the moment the chest opens.
const FX_ELIXIR := 0 # heal to full
const FX_NOVAS := 1 # + novas
const FX_TOME := 2 # levels a random owned spell weapon that is not maxed
const FX_INSIGHT := 3 # XP worth this fraction of the current level

## [key, name, kind, stat or effect, base value, weight, flat]. Indices are sent in events, so append new items at
## the end. An armor's value is base x RARITY_MUL[tier]; vigor rounds to whole hearts. `flat`: the item does the
## same at every tier (the ELIXIR heals to full), so a LEGENDARY or ULTRA RARE chest never rolls it (roll_item).
const ITEMS: Array = [
	["might", "GAUNTLETS OF TYR", KIND_ARMOR, ST_MIGHT, 0.08, 10.0, false],
	["focus", "CIRCLET OF THOTH", KIND_ARMOR, ST_FOCUS, 0.05, 10.0, false],
	["swift", "HERMES' SANDALS", KIND_ARMOR, ST_SWIFT, 0.05, 8.0, false],
	["vigor", "TROLL HIDE", KIND_ARMOR, ST_VIGOR, 1.0, 6.0, false],
	["ward", "AEGIS CLOAK", KIND_ARMOR, ST_WARD, 0.06, 7.0, false],
	["greed", "MISER'S RING", KIND_ARMOR, ST_GREED, 0.15, 6.0, false],
	["elixir", "ELIXIR", KIND_CONSUMABLE, FX_ELIXIR, 1.0, 8.0, true],
	["novas", "NOVA FLASK", KIND_CONSUMABLE, FX_NOVAS, 1.0, 7.0, false],
	["tome", "SIBYLLINE BOOK", KIND_CONSUMABLE, FX_TOME, 1.0, 7.0, false],
	["insight", "EYE OF ODIN", KIND_CONSUMABLE, FX_INSIGHT, 0.5, 6.0, false],
	# The relics (CL § 55): eight rows of weight 6 (48 of 123), so about two chests in five hold one.
	["mjolnir", "MJOLNIR SHARD", KIND_RELIC, RELIC_MJOLNIR, 1.0, 6.0, false],
	["medusa", "MEDUSA'S GAZE", KIND_RELIC, RELIC_MEDUSA, 1.0, 6.0, false],
	["coal", "PROMETHEUS' COAL", KIND_RELIC, RELIC_COAL, 1.0, 6.0, false],
	["raven", "HUGINN'S FEATHER", KIND_RELIC, RELIC_RAVEN, 1.0, 6.0, false],
	["anubis", "ANUBIS' SCALES", KIND_RELIC, RELIC_ANUBIS, 1.0, 6.0, false],
	["obol", "CHARON'S OBOL", KIND_RELIC, RELIC_OBOL, 1.0, 6.0, false],
	["hydra", "HYDRA'S TOOTH", KIND_RELIC, RELIC_HYDRA, 1.0, 6.0, false],
	["fleece", "GOLDEN FLEECE", KIND_RELIC, RELIC_FLEECE, 1.0, 6.0, false],
]
const I_WEIGHT := 5
const I_FLAT := 6

## Caps so stacked armor stays sane: [might, focus, swift, vigor, ward, greed].
const STAT_CAPS := [2.0, 0.5, 0.6, 5.0, 0.5, 3.0]

## Run gold per pickup kind.
const GOLD_COIN := 1
const GOLD_GEM := 5


## A keepsake (an ULTRA RARE piece kept for good: Profile.keepsakes) counts in later runs at this tier's value, twice
## the base (RARITY_MUL; docs/content_list.md § 46).
const KEEPSAKE_TIER := EPIC

## How an armour stat reads on the screen (armor_words), by ST_*: [its sign, its word, true when the amount is a share
## shown as %]. A WARD piece's shrug is the BLOCKED the arena shows when it turns a hit.
const STAT_WORDS: Array = [["+", "DAMAGE", true], ["-", "COOLDOWN", true], ["+", "SPEED", true], ["+", "HEART", false],
	["+", "BLOCK", true], ["+", "GOLD", true]]


static func count() -> int:
	return ITEMS.size()


## What armour row `idx` gives at `tier`, in words: "+24% DAMAGE", "-7.5% COOLDOWN", "+2 HEARTS" (the KEEP box and the
## keepsake's line, docs/content_list.md § 46); a relic row's rule at that tier (relic_words: "3 BOLTS"); "" for any
## other index.
static func armor_words(idx: int, tier: int) -> String:
	if idx >= 0 and idx < ITEMS.size() and kind(idx) == KIND_RELIC:
		return relic_words(effect(idx), value(idx, clampi(tier, COMMON, ULTRA)))
	if idx < 0 or idx >= ITEMS.size() or kind(idx) != KIND_ARMOR:
		return ""
	var w: Array = STAT_WORDS[effect(idx)]
	var v := value(idx, clampi(tier, COMMON, ULTRA))
	if not bool(w[2]):
		var n := int(v)
		return "%s%d %s%s" % [w[0], n, w[1], "" if n == 1 else "S"]
	var pct := v * 100.0
	var amount := ("%d" % roundi(pct)) if absf(pct - roundf(pct)) < 0.01 else ("%.1f" % pct)
	return "%s%s%% %s" % [w[0], amount, w[1]]


## The index of the item whose key is `key` (ITEMS' key column, what a save stores), -1 for none.
static func index_of(key: String) -> int:
	for i: int in range(ITEMS.size()):
		if ITEMS[i][0] == key:
			return i
	return -1


## The key of item `idx`, "" for none.
static func item_key(idx: int) -> String:
	return String(ITEMS[idx][0]) if idx >= 0 and idx < ITEMS.size() else ""


## True for the key of an armour row.
static func is_armor_key(key: String) -> bool:
	var i := index_of(key)
	return i >= 0 and kind(i) == KIND_ARMOR


## True for a row she wears: armour or a relic (a find KEEP offers, a pocket's piece, a keepsake: CL § 46, § 55).
static func worn(idx: int) -> bool:
	return idx >= 0 and idx < ITEMS.size() and (kind(idx) == KIND_ARMOR or kind(idx) == KIND_RELIC)


## True for the key of a row she wears (worn).
static func is_worn_key(key: String) -> bool:
	return worn(index_of(key))


## The RELIC_* id of row `idx`, -1 for a row that is no relic.
static func relic_of(idx: int) -> int:
	return effect(idx) if idx >= 0 and idx < ITEMS.size() and kind(idx) == KIND_RELIC else -1


## The ITEMS index of relic `r` (a RELIC_* id), -1 for none.
static func relic_index(r: int) -> int:
	for i: int in range(ITEMS.size()):
		if kind(i) == KIND_RELIC and effect(i) == r:
			return i
	return -1


## Relic `r`'s rule at strength `power` (its copies' RARITY_MUL added up), in the KEEP box's words (13 letters at most,
## beside its picture; a chance in whole percent): the numbers WorldRelics plays with, from `tune` (Tuning.shared()
## when null).
static func relic_words(r: int, power: float, tune: Tuning = null) -> String:
	var t := tune if tune != null else Tuning.shared()
	match r:
		RELIC_MJOLNIR:
			return "%d BOLTS" % relic_bolts(power, t)
		RELIC_MEDUSA:
			return "STONE %sS" % _amount(t.relic_medusa_secs * power)
		RELIC_COAL:
			return "%d%% IGNITE" % roundi(100.0 * minf(1.0, t.relic_coal_chance * power))
		RELIC_RAVEN:
			return "RAVEN X%s" % _amount(power)
		RELIC_ANUBIS:
			return "HEAL EVERY %d" % relic_kills_per_heart(power, t)
		RELIC_OBOL:
			return "NOVA/%d GOLD" % roundi(t.relic_obol_gold / maxf(power, 0.01))
		RELIC_HYDRA:
			return "%d%% FANGS" % roundi(100.0 * minf(1.0, t.relic_hydra_chance * power))
		RELIC_FLEECE:
			return "%d%% 2ND CHEST" % roundi(100.0 * minf(1.0, t.relic_fleece_chance * power))
	return ""


## MJOLNIR SHARD: the bolts one strike sends at strength `power` (at least one).
static func relic_bolts(power: float, t: Tuning) -> int:
	return maxi(1, roundi(t.relic_mjolnir_bolts * power))


## ANUBIS' SCALES: the kills each heart takes at strength `power` (at least one).
static func relic_kills_per_heart(power: float, t: Tuning) -> int:
	return maxi(1, roundi(t.relic_anubis_kills / maxf(power, 0.01)))


## A number as the words show it: whole when it is whole, else to one place ("4.5").
static func _amount(v: float) -> String:
	return ("%d" % roundi(v)) if absf(v - roundf(v)) < 0.01 else ("%.1f" % v)


static func item_name(idx: int) -> String:
	return ITEMS[idx][1]


static func kind(idx: int) -> int:
	return int(ITEMS[idx][2])


static func effect(idx: int) -> int:
	return int(ITEMS[idx][3])


## True for an item that does the same at every tier (ITEMS' flat column).
static func flat(idx: int) -> bool:
	return bool(ITEMS[idx][I_FLAT])


## The tier of a new chest, COMMON to LEGENDARY (never ULTRA). `luck` 0 is a plain chest; each point of luck
## moves a fifth of the common weight onto the tiers above it, so luck 5 never rolls common.
static func roll_rarity(rng: RandomNumberGenerator, luck: float) -> int:
	var w: Array = RARITY_WEIGHTS.slice(0, LEGENDARY + 1)
	var moved: float = float(w[COMMON]) * clampf(luck / 5.0, 0.0, 1.0)
	w[COMMON] = float(w[COMMON]) - moved
	var up: float = 0.0
	for t: int in range(RARE, LEGENDARY + 1):
		up += float(RARITY_WEIGHTS[t])
	for t: int in range(RARE, LEGENDARY + 1):
		w[t] = float(w[t]) + moved * float(RARITY_WEIGHTS[t]) / up
	var total: float = 0.0
	for v: float in w:
		total += v
	var r: float = rng.randf() * total
	for t: int in range(w.size()):
		r -= float(w[t])
		if r < 0.0:
			return t
	return LEGENDARY


## Mixed into the run's seed for its own loot stream (run_stream), so that stream never repeats the main one.
const RUN_SALT := 0x51DE_C0DE


## The run's own loot stream, seeded by the run's seed: the main stream (World.rng) never feeds it, so drawing
## from it leaves the rest of the run as it was.
static func run_stream(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value ^ RUN_SALT
	return r


## The run's loot draws, decided once when the run starts from its own stream (run_stream): "ultra" and "card"
## are uniform draws that make the run an ULTRA RARE run or a card run when below that chance (ultra_run_chance,
## Cards.card_run_chance); "ultra_at" and "card_at" are uniform draws for each one's moment (moment); "card_urn" a
## uniform draw for whether a card run's card waits in an urn (Tuning.card_run_urn); "card_kind" a uniform draw for
## which card a card run gives (WorldDrops.run_card), drawn last so every other key keeps its value for every seed.
## The same seed always gives the same draws.
static func run_rolls(r: RandomNumberGenerator) -> Dictionary:
	var ultra := r.randf()
	var ultra_at := r.randf()
	var card := r.randf()
	var card_at := r.randf()
	var card_urn := r.randf()
	return {"ultra": ultra, "ultra_at": ultra_at, "card": card, "card_at": card_at, "card_urn": card_urn,
		"card_kind": r.randf()}


## The chance a run is an ULTRA RARE run: `base`, plus `per_luck` for each point of the run's chest luck (meta
## unlocks and the Seal), never above `cap` (nor below base). Numbers from Tuning.
static func ultra_run_chance(base: float, luck: float, per_luck: float, cap: float) -> float:
	return clampf(base + per_luck * maxf(luck, 0.0), 0.0, maxf(cap, base))


## Seconds into a run of a seeded moment: the draw `u` (0..1) placed between the shares `from` and `to` of a run
## that lasts `run_seconds` up to the Archlich.
static func moment(u: float, from: float, to: float, run_seconds: float) -> float:
	return lerpf(from, to, clampf(u, 0.0, 1.0)) * run_seconds


## A chest item index for a chest of `tier`, drawn by weight with one draw. At LEGENDARY and above a flat item (the
## same at every tier) has no weight, and at ULTRA RARE a consumable has none (_item_weight); below LEGENDARY every item
## keeps its weight, so every seed rolls what it always did.
static func roll_item(rng: RandomNumberGenerator, tier: int = COMMON) -> int:
	var total: float = 0.0
	for i: int in range(ITEMS.size()):
		total += _item_weight(i, tier)
	var r: float = rng.randf() * total
	var last := ITEMS.size() - 1
	for i: int in range(ITEMS.size()):
		var wt := _item_weight(i, tier)
		if wt <= 0.0:
			continue
		last = i
		r -= wt
		if r < 0.0:
			return i
	return last


## Item `idx`'s weight in a chest of `tier` (roll_item). At ULTRA RARE only what she wears has weight (armour and the
## relics): the prismatic chest always holds a piece to wear, so every ULTRA RARE find is a keepsake
## (docs/content_list.md § 46, § 55).
static func _item_weight(idx: int, tier: int) -> float:
	if tier >= LEGENDARY and flat(idx):
		return 0.0
	if tier >= ULTRA and not worn(idx):
		return 0.0
	return float(ITEMS[idx][I_WEIGHT])


## The item's value at `tier`: an armor stat amount, or a consumable's strength.
static func value(idx: int, tier: int) -> float:
	var v: float = float(ITEMS[idx][4]) * float(RARITY_MUL[tier])
	if kind(idx) == KIND_ARMOR and effect(idx) == ST_VIGOR:
		return maxf(1.0, floorf(v))
	return v


## Adds an armor item to a wizard's stat totals (an Array of STAT_COUNT floats), respecting STAT_CAPS.
static func add_armor(stats: Array, idx: int, tier: int) -> void:
	var st: int = effect(idx)
	stats[st] = minf(float(STAT_CAPS[st]), float(stats[st]) + value(idx, tier))


static func empty_stats() -> Array:
	var out: Array = []
	out.resize(STAT_COUNT)
	out.fill(0.0)
	return out
