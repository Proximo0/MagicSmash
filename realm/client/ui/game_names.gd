class_name GameNames
extends RefCounted
## Names and numbers the screens print, mirrored from the rules and the Rust tables (realm/core tables, realm/loot
## tables and smith). The server judges everything; these only say what a thing is called and what it will cost.
## Where a number comes from is written beside it.

const CLASSES: Array[String] = ["NOVICE", "KNIGHT", "MAGE", "ARCHER", "PRIEST", "PALADIN", "HALBERDIER"]
const RACES: Array[String] = ["HUMAN", "ELF", "DWARF", "ORC", "HALFLING"]
const RACE_NOTES: Array[String] = ["+1 to every attribute, +5% class XP", "AGILITY +4, HASTE +3", "VITALITY +4, ARMOUR +3, pushed half as far", "POWER +5, VITALITY +2, +10% damage under 30% health", "LUCK +4, AGILITY +3"]
const CLASS_ROLES: Array[String] = ["none", "tank", "damage", "ranged", "healer", "tank and support", "line holder"]
const CLASS_WEAPONS: Array[String] = ["DIRK", "CLEAVE", "FIREBALL", "LONGBOW", "HOLY LIGHT", "SMITE", "HALBERD"]
const CLASS_NOTES: Array[String] = [
	"Everyone starts here",
	"Takes 15% less damage, pushed half as far. Cleaves wide",
	"Skills ready 15% sooner. Fireball bursts",
	"Walks 8% faster. Arrows pierce four",
	"Raises in half the time. Heals as she strikes",
	"Allies near her take 8% less damage. Smite drops from above",
	"+15% damage to elites and champions. The halberd slows"]
## Stat points a race gives (rules section 2), in the order of STATS.
const RACE_BONUS: Array = [[1, 1, 1, 1, 1, 1], [0, 3, 4, 0, 0, 0], [0, 0, 0, 4, 3, 0], [5, 0, 0, 2, 0, 0], [0, 0, 3, 0, 0, 4]]
## The six attributes (rules section 2; the core's `ATTRIBUTES`, which also holds what each does: `stat_note`).
## shell_test holds these names to the core's.
const STATS: Array[String] = ["POWER", "HASTE", "AGILITY", "VITALITY", "ARMOUR", "LUCK"]
## How many bonuses the gems add beyond the six attributes (the core's `BONUSES`), and the three that are gathering's.
const BONUSES: int = 11
const B_COOLDOWN: int = 3
const B_GATHER_SPEED: int = 8
const B_GATHER_YIELD: int = 9
const B_GATHER_LUCK: int = 10
const RARITIES: Array[String] = ["COMMON", "UNCOMMON", "RARE", "EPIC", "RELIC", "PRISMATIC"]
const PRISMATIC: int = 5
const SLOTS: Array[String] = ["WEAPON", "HEAD", "BODY", "HANDS", "FEET", "CHARM"]
const FIELDS: Array[String] = ["THE FOOL'S ROAD", "THE HANGED WOOD", "THE MOON MARSH", "THE HERMIT'S PEAKS", "THE TOWER", "THE WORLD'S EDGE"]
## Each field's level range (rules section 6).
const FIELD_LEVELS: Array[Vector2i] = [Vector2i(1, 10), Vector2i(10, 20), Vector2i(20, 30), Vector2i(30, 40), Vector2i(40, 50), Vector2i(50, 60)]
const FIELD_BOSSES: Array[String] = ["THE HARVESTER", "THE HANGING TREE", "MOTHER OF LEECHES", "THE GOAT PROPHET", "THE CHANDELIER AND THE GHOSTWRITER", "THE UNMADE KING"]
## The six fields' kinds have monster cards 0 to 41; the bosses' follow, then the later kinds'.
const FIELD_KIND_CARDS: int = 42
const BOSSES: Array[String] = ["THE HARVESTER", "THE HANGING TREE", "MOTHER OF LEECHES", "THE GOAT PROPHET", "THE CHANDELIER", "THE GHOSTWRITER", "THE UNMADE KING", "DEATH, THE PALE RIDER"]
const FIELD_MATERIALS: Array[String] = ["PLAGUE LINEN", "GALLOWS OAK", "BOG IRON", "RUNE SLATE", "STAINED GLASS", "ASH GLASS"]
const GEAR_VARIANTS: Array = [
	["DIRK", "CLEAVER", "STAFF", "LONGBOW", "CENSER", "MACE", "SWORD", "SPEAR", "CROSSBOW", "SCYTHE"],
	["COWL", "HELM", "CROWN", "HOOD", "GREAT HELM"],
	["ROBE", "MAIL", "COAT", "PLATE"],
	["GLOVES", "GAUNTLETS", "WRAPS"],
	["BOOTS", "GREAVES", "SANDALS"],
	["TALISMAN", "RING", "AMULET"]]
const GEAR_TIERS: Array[String] = ["PILGRIM'S", "HANGED", "BOG", "HERMIT'S", "GILDED", "ASHEN"]
const POTIONS: Array[String] = ["HEALING DRAUGHT", "VEIL OF ASH", "WHETSTONE OIL", "SCHOLAR'S INK", "GAMBLER'S COIN", "PHOENIX ASH"]
const POTION_NOTES: Array[String] = ["heals 35%", "unseen for a while", "sharper blows", "more class XP", "more coin", "rise again at 30%"]
## What a merchant asks per potion (gateway.rs `potion_price`).
const POTION_PRICES: Array[int] = [20, 60, 60, 120, 120, 400]
const NO_JOB: int = 15
const JOBS: Array[String] = ["WARDEN", "BERSERKER", "ARCHMAGE", "HEXER", "RANGER", "SHARPSHOOTER", "ORACLE", "INQUISITOR", "TEMPLAR", "CRUSADER", "SENTINEL", "HEADSMAN"]
## What a job is for; what it does, in numbers, is the core's sentence (`job_note`), as is its ultimate (`job_ultimate`).
const JOB_ROLES: Array[String] = ["tank", "damage", "damage", "support", "ranged", "damage", "healer", "damage", "tank", "damage", "tank", "damage"]
## Skill ids (the core's SKILLS table) of each class: skill 1, skill 2.
## Skill ids per class, skill 1 then skill 2 (the core's ClassRow); each skill's level is the core's (RealmLink.skill_info).
const CLASS_SKILLS: Array = [[21, 0], [2, 1], [3, 4], [5, 6], [8, 7], [10, 9], [32, 33]]
## Each class's second choice for slot 1 and slot 2 (core `ClassRow::alt1`, `alt2`); the trainer swaps them.
## `picks` on the hero: bit 1 = slot 1 takes its second choice, bit 2 = slot 2 does.
const CLASS_ALTS: Array = [[-1, -1], [22, 23], [24, 25], [26, 27], [28, 29], [30, 31], [34, 35]]
## Levels: skill 1 at 10 (the novice has both at 1), skill 2 at 15, job and ultimate at 40.
const SKILL1_LEVEL: int = 10
const SKILL2_LEVEL: int = 15
const JOB_LEVEL: int = 40
const MAX_LEVEL: int = 60
const SOCKET_PLACES: Array[String] = ["", "BAG", "WORN", "BANK", "MAIL"]
const PLACE_BAG: int = 1
const PLACE_WORN: int = 2
const PLACE_BANK: int = 3
const PLACE_MAIL: int = 4
## What lies at her gravestone (rules 7): hers, but out of reach until she takes the stone back in the field.
const PLACE_GRAVE: int = 9
## Her house's strongbox (account-owned, safe from a fall like the bank).
const PLACE_CHEST: int = 10
const BAG_SLOTS: int = 40
const BANK_SLOTS: int = 100
const KIND_COIN: int = 1
const KIND_EMBERS: int = 1000
## Gems (rules section 9; the core's gems table says what each adds: `gem_info`, `socket_text`): seven kinds in five
## qualities, stack kind 2000 + kind x 10 + quality.
const GEMS: Array[String] = ["RUBY", "TOPAZ", "EMERALD", "AMETHYST", "SAPPHIRE", "AMBER", "SKULL"]
const GEM_QUALITIES: Array[String] = ["CHIPPED", "FLAWED", "", "FLAWLESS", "PERFECT"]
const GEM_COLOURS: Array[Color] = [Color(0.86, 0.2, 0.22), Color(0.95, 0.78, 0.25), Color(0.3, 0.78, 0.42), Color(0.66, 0.42, 0.9), Color(0.32, 0.52, 0.95), Color(0.93, 0.56, 0.18), Color(0.86, 0.84, 0.78)]
## Three gems of a kind and quality combine into one of the next, for coin (loot tables `COMBINE_COIN`).
const COMBINE_COIN: Array[int] = [100, 400, 1500, 6000]
const COMBINE_COUNT: int = 3
## The most sockets an item can have (loot tables `MAX_SOCKETS`).
const MAX_SOCKETS: int = 4

# The smith's price list (realm/loot tables.rs and smith.rs).
const SALVAGE_RARITY_MUL: Array[int] = [1, 2, 4, 8, 16, 64]
const SALVAGE_LEVEL_DIV: int = 10
const SALVAGE_PLUS_PCT: int = 10
const UPGRADE_EMBER_BASE: int = 2
const UPGRADE_EMBER_LEVEL_DIV: int = 3
const UPGRADE_COIN_PER_LEVEL: int = 4
const UPGRADE_SUCCESS_PCT: Array[int] = [100, 100, 100, 100, 100, 80, 65, 50, 40, 30]
const PLUS_MAX: int = 10
const REROLL_EMBER_BASE: int = 6
const REROLL_EMBER_LEVEL_DIV: int = 2
const REROLL_COIN_PER_LEVEL: int = 30
const SOCKET_COIN_PER_LEVEL: int = 10
const UNSOCKET_COIN_PER_LEVEL: int = 25
## What a merchant pays (gateway.rs `sell_price`).
const SELL_BY_RARITY: Array[int] = [1, 2, 5, 12, 40, 800]


static func class_name_of(c: int) -> String:
	return CLASSES[clampi(c, 0, CLASSES.size() - 1)]


static func race_name_of(r: int) -> String:
	return RACES[clampi(r, 0, RACES.size() - 1)]


static func job_name_of(j: int) -> String:
	return JOBS[j] if j >= 0 and j < JOBS.size() else "NONE"


static func base_name(base: int) -> String:
	if HomeMap.is_thing(base):
		return HomeMap.thing_name(base)
	var slot: int = base / 100
	var tier: int = (base / 10) % 10
	var variant: int = base % 10
	if slot < GEAR_VARIANTS.size() and tier < GEAR_TIERS.size() and variant < (GEAR_VARIANTS[slot] as Array).size():
		return "%s %s" % [GEAR_TIERS[tier], GEAR_VARIANTS[slot][variant]]
	return "BASE %d" % base


## A monster card's name. Card numbers never move (loot `cards.rs`): the six fields' 42 kinds, the 8 bosses, then
## the kinds added since (the night kinds: card 50 is kind 42).
static func monster_card_name(n: int) -> String:
	var b: int = n - FIELD_KIND_CARDS
	if b >= 0 and b < BOSSES.size():
		return "CARD OF " + BOSSES[b]
	var kind: int = card_kind(n)
	if kind >= 0:
		return "CARD OF " + String(RealmLink.kind_info(kind).get("name", "?")).to_upper().trim_prefix("THE ")
	return "CARD OF " + str(n)


## The monster kind whose card is number `n` (loot `card_kind`), or -1 for a boss's card or no card.
static func card_kind(n: int) -> int:
	if n < 0 or (n >= FIELD_KIND_CARDS and n < FIELD_KIND_CARDS + BOSSES.size()):
		return -1
	var kind: int = n if n < FIELD_KIND_CARDS else n - BOSSES.size()
	return kind if kind < RealmLink.kind_count() else -1


## What a stack kind is called (store.md: coin 1, potion 100+p, material 1000+m, gem 2000+kind*10+quality,
## key 3000+field, an old page 4000+card (the deck is gone: the merchant buys it), monster card 5000+card).
static func stack_name(kind: int) -> String:
	# What the life skills make: fish raw and cooked, ore, bars, essence, bound runes (LifeNames, from the core).
	var life: String = LifeNames.stack_name(kind)
	if life != "":
		return life
	if kind == KIND_COIN:
		return "COIN"
	if kind >= 100 and kind < 200:
		var p: int = kind - 100
		return POTIONS[p] if p < POTIONS.size() else "POTION %d" % p
	if kind >= 1000 and kind < 2000:
		var m: int = kind - 1000
		if m == 0:
			return "EMBERS"
		if m >= 1 and m <= 6:
			return FIELD_MATERIALS[m - 1]
		if m >= 10 and m < 18:
			return "TROPHY OF " + BOSSES[m - 10]
		return "MATERIAL %d" % m
	if kind >= 2000 and kind < 3000:
		var gem: int = (kind - 2000) / 10
		var quality: int = (kind - 2000) % 10
		if gem >= GEMS.size() or quality < 1 or quality > GEM_QUALITIES.size():
			return "GEM %d" % kind
		var word: String = GEM_QUALITIES[quality - 1]
		return GEMS[gem] if word.is_empty() else "%s %s" % [word, GEMS[gem]]
	if kind >= 3000 and kind < 3100:
		var f: int = kind - 3000
		return "VAULT KEY (%s)" % (FIELDS[f] if f < FIELDS.size() else str(f))
	if kind >= 4000 and kind < 4100:
		return "OLD PAGE"
	if kind >= 5000 and kind < 10000:
		return monster_card_name(kind - 5000)
	return "STACK %d" % kind


## A gem's stack kind: `gem` 0 RUBY to 6 SKULL, `quality` 1 CHIPPED to 5 PERFECT.
static func gem_kind(gem: int, quality: int) -> int:
	return 2000 + gem * 10 + quality


static func is_gem(kind: int) -> bool:
	return kind >= 2000 and kind < 3000


static func is_socketable(kind: int) -> bool:
	return is_gem(kind) or (kind >= 5000 and kind < 10000)


## A gem's colour (its kind's), lighter with its quality; a monster card's is bone.
static func socket_colour(kind: int) -> Color:
	if not is_gem(kind):
		return Color(0.8, 0.74, 0.6)
	var c: Color = GEM_COLOURS[clampi((kind - 2000) / 10, 0, GEM_COLOURS.size() - 1)]
	return c.darkened(0.25).lerp(c.lightened(0.35), clampf(((kind - 2000) % 10 - 1) / 4.0, 0.0, 1.0))


## What a row of the stat sheet says it does (the core's sentence): 0 to 5 the attributes, then the bonuses.
static func stat_note(row: int) -> String:
	var rows: Array = RealmLink.stat_rows()
	return String((rows[row] as Dictionary).get("note", "")) if row >= 0 and row < rows.size() else ""


## A bonus's name (0 CRIT CHANCE to 10 GATHER LUCK), from the core.
static func bonus_name(bonus: int) -> String:
	var rows: Array = RealmLink.stat_rows()
	return String((rows[6 + bonus] as Dictionary).get("name", "")) if bonus >= 0 and 6 + bonus < rows.size() else ""


## What a gem or a monster card adds in a socket of a piece worn in `gear_slot`: [0, attribute, points] or
## [1, bonus, amount]. A gem adds by the piece it sits in (the core's table); a card its attribute's points anywhere.
static func socket_adds(kind: int, gear_slot: int) -> Array:
	if is_gem(kind):
		var v: PackedInt32Array = RealmLink.gem_adds(kind, gear_slot)
		return [int(v[0]), int(v[1]), int(v[2])] if v.size() == 3 else [0, 0, 0]
	var sp: Array = card_points(kind)
	return [0, int(sp[0]), int(sp[1])]


## The same as words: "+7 POWER", "+3% CRIT CHANCE".
static func socket_text(kind: int, gear_slot: int) -> String:
	if is_gem(kind):
		return String(RealmLink.gem_in(kind, gear_slot))
	var sp: Array = card_points(kind)
	return "+%d %s" % [int(sp[1]), STATS[clampi(int(sp[0]), 0, 5)]]


## The lowest item level a gem or card fits (a gem's quality asks for one; a card fits anything).
static func socket_level(kind: int) -> int:
	return int(RealmLink.gem_info(kind).get("level", 1)) if is_gem(kind) else 1


## The most sockets a piece of a gear slot and item level can have (loot `socket_cap`): a weapon and a body piece
## four, the rest two; a second from item level 10, a third from 25, a fourth from 40.
static func socket_cap(gear_slot: int, level: int) -> int:
	const BY_SLOT: Array[int] = [4, 2, 4, 2, 2, 2]
	var by_level: int = 1 + int(level >= 10) + int(level >= 25) + int(level >= 40)
	return mini(BY_SLOT[clampi(gear_slot, 0, 5)], by_level)


## A monster card's effect: [attribute, points] (the rules' formula).
static func card_points(kind: int) -> Array:
	if kind >= 5000 and kind < 10000:
		# Monster cards (loot cards.rs): a kind's card 3 + 2 x field points, a boss's 16 + 4 x field.
		var n: int = kind - 5000
		var of_kind: int = card_kind(n)
		if of_kind >= 0:
			var info: Dictionary = RealmLink.kind_info(of_kind)
			return [_card_stat(int(info.get("beh", 0))), 3 + 2 * int(info.get("field", 0))]
		var b: int = n - FIELD_KIND_CARDS
		const BOSS_STAT: Array[int] = [0, 3, 3, 4, 1, 2, 0, 5]
		const BOSS_FIELD: Array[int] = [0, 1, 2, 3, 4, 4, 5, 5]
		if b >= 0 and b < 8:
			return [BOSS_STAT[b], 16 + 4 * BOSS_FIELD[b]]
	return [0, 0]


## The stat a kind's card gives: the first behaviour it has, in the loot crate's order (cards.rs STAT_BY_BEHAVIOUR).
static func _card_stat(beh: int) -> int:
	const ORDER: Array[Array] = [[1 << 10, 5], [1 << 11, 3], [1 << 13, 3], [1 << 3, 3], [1 << 4, 4], [1 << 12, 4], [1 << 7, 1], [1 << 8, 1], [1 << 9, 2], [1 << 2, 2], [1 << 1, 2], [1 << 5, 0], [1 << 0, 0]]
	for row in ORDER:
		if beh & int(row[0]) != 0:
			return int(row[1])
	return 0


## A rarity's colour. PRISMATIC has no one colour: it turns through the whole wheel with `t` (seconds), and stands
## pale where nothing moves.
static func rarity_colour(r: int, t: float = -1.0) -> Color:
	const C: Array[Color] = [Color(0.75, 0.72, 0.66), Color(0.5, 0.78, 0.5), Color(0.4, 0.62, 0.95), Color(0.72, 0.45, 0.92), Color(0.95, 0.55, 0.2), Color(0.94, 0.9, 0.98)]
	if r >= PRISMATIC and t >= 0.0:
		return prismatic_colour(t)
	return C[clampi(r, 0, C.size() - 1)]


## The prismatic colour at a time: the wheel once every four seconds, `shift` (0 to 1) further round it.
static func prismatic_colour(t: float, shift: float = 0.0) -> Color:
	return Color.from_hsv(fposmod(t * 0.25 + shift, 1.0), 0.55, 1.0)


static func item_name(it: Dictionary) -> String:
	var s: String = base_name(int(it["base"]))
	if int(it.get("plus", 0)) > 0:
		s += " +%d" % int(it["plus"])
	return s


# ---- what a thing says about itself (the tooltips): rows of [text, size, colour, LINE_*]

const LINE_PLAIN: int = 0
## The row is drawn in the prismatic colours (a PRISMATIC item's name).
const LINE_PRISMATIC: int = 1
## The row is a filled socket: a small stone in the row's colour stands before it.
const LINE_SOCKET: int = 2
## The row is an empty socket.
const LINE_EMPTY: int = 3
## What an item adds, in its tooltip: a cold blue, apart from the bone of the words around it.
const STAT_LINE: Color = Color(0.62, 0.76, 1.0)
## What a piece's kind adds of its own and its armour weight: a dimmer blue, under the item level.
const KIND_LINE: Color = Color(0.5, 0.6, 0.78)
## The widest a tooltip's sentence runs before it wraps (canvas px).
const TIP_WIDTH: float = 250.0


## An item: its name; its level, rarity and slot; its lines as the smith's plus raises them (3% a step); and each
## socket with what the gem or card in it adds in this piece.
static func item_lines(it: Dictionary) -> Array[Array]:
	var rarity: int = clampi(int(it["rarity"]), 0, RARITIES.size() - 1)
	var gear_slot: int = clampi(int(it["gear_slot"]), 0, 5)
	var out: Array[Array] = [
		[item_name(it), 15, rarity_colour(rarity), LINE_PRISMATIC if rarity >= PRISMATIC else LINE_PLAIN],
		["ITEM LEVEL %d  %s  %s" % [int(it["level"]), RARITIES[rarity], SLOTS[gear_slot]], 11, UiKit.BONE_DIM, LINE_PLAIN]]
	# What its kind adds of its own (a SWORD's POWER and HASTE, a PLATE's ARMOUR), and its armour weight.
	var kind: Dictionary = RealmLink.gear_kind_info(int(it["base"]), int(it["level"])) if int(it["base"]) / 100 == gear_slot else {}
	if not kind.is_empty():
		var w: String = String(kind["weight"])
		var own: String = "  ".join(kind["lines"] as PackedStringArray)
		if w != "" or own != "":
			out.append([("%s  " % w if w != "" else "") + own, 11, KIND_LINE, LINE_PLAIN])
	var plus: int = int(it.get("plus", 0))
	for l in it["lines"]:
		out.append(["+%d %s" % [int(l[1]) * (100 + 3 * plus) / 100, STATS[clampi(int(l[0]), 0, 5)]], 13, STAT_LINE, LINE_PLAIN])
	var socketed: Array = it.get("socketed", [])
	for i in int(it.get("sockets", 0)):
		var k: int = int(socketed[i]) if i < socketed.size() else 0
		if k == 0:
			out.append(["EMPTY SOCKET", 12, UiKit.BONE_DIM, LINE_EMPTY])
		else:
			out.append(["%s  %s" % [stack_name(k), socket_text(k, gear_slot)], 12, socket_colour(k), LINE_SOCKET])
	return out


## The same as plain text (the list screens: the bank, the market, the post).
static func item_text(it: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	for l in item_lines(it):
		out.append(String(l[0]) if int(l[3]) != LINE_EMPTY else "( empty socket )")
	return out


## A stack that has something to say: a gem (what it adds in a weapon, in armour and in a charm, and the item level
## it asks for), a monster card, a potion. Empty for the rest.
static func stack_lines(kind: int) -> Array[Array]:
	var out: Array[Array] = []
	if is_gem(kind):
		var info: Dictionary = RealmLink.gem_info(kind)
		if info.is_empty():
			return out
		out.append([stack_name(kind), 15, socket_colour(kind).lightened(0.2), LINE_PLAIN])
		out.append(["GEM  FOR GEAR OF ITEM LEVEL %d AND UP" % int(info["level"]), 11, UiKit.BONE_DIM, LINE_PLAIN])
		for l in info["lines"] as PackedStringArray:
			out.append([l, 12, UiKit.BONE, LINE_PLAIN])
		var quality: int = int(info["quality"])
		if quality < GEM_QUALITIES.size():
			out.append(["Three combine into one %s at the jeweller." % stack_name(kind + 1), 11, UiKit.BONE_DIM, LINE_PLAIN])
	elif kind >= 5000 and kind < 10000:
		var sp: Array = card_points(kind)
		out.append([stack_name(kind), 15, socket_colour(kind), LINE_PLAIN])
		out.append(["MONSTER CARD  FOR ANY SOCKET", 11, UiKit.BONE_DIM, LINE_PLAIN])
		out.append(["+%d %s" % [int(sp[1]), STATS[clampi(int(sp[0]), 0, 5)]], 12, UiKit.BONE, LINE_PLAIN])
	elif kind >= 100 and kind < 200:
		# A belt good: a potion, a cooked fish or a bound rune, and what it does in the core's own words.
		var p: int = kind - 100
		var note: String = LifeNames.belt_note(p)
		if p >= POTIONS.size() and note.is_empty():
			return out
		var what: String = "POTION  FOR THE BELT"
		if p >= int(LifeNames.tables().get("food_base", 8)):
			what = "COOKED FISH  FOR THE BELT" if p < int(LifeNames.tables().get("bound_base", 24)) else "BOUND RUNE  FOR THE BELT"
		out.append([stack_name(kind), 15, UiKit.BONE, LINE_PLAIN])
		out.append([what, 11, UiKit.BONE_DIM, LINE_PLAIN])
		var says: String = plain(note) if not note.is_empty() else POTION_NOTES[p].capitalize()
		for l in UiKit.fit_lines(says, 12, TIP_WIDTH):
			out.append([l, 12, UiKit.BONE, LINE_PLAIN])
	return out


## A name and what it does, the sentence wrapped: a stat, a skill, a passive. `more` is a last line in gold
## (what it comes to for her now).
static func note_lines(name: String, note: String, more: String = "") -> Array[Array]:
	var out: Array[Array] = [[name, 14, UiKit.GOLD, LINE_PLAIN]]
	for l in UiKit.fit_lines(note, 12, TIP_WIDTH):
		out.append([l, 12, UiKit.BONE, LINE_PLAIN])
	if not more.is_empty():
		for l in UiKit.fit_lines(more, 12, TIP_WIDTH):
			out.append([l, 12, UiKit.GOLD, LINE_PLAIN])
	return out


# ---- the smith's prices

static func salvage_embers(it: Dictionary) -> int:
	var base: int = (1 + int(it["level"]) / SALVAGE_LEVEL_DIV) * SALVAGE_RARITY_MUL[clampi(int(it["rarity"]), 0, SALVAGE_RARITY_MUL.size() - 1)]
	return base * (100 + SALVAGE_PLUS_PCT * int(it.get("plus", 0))) / 100


## [embers, coin] of the next step, or [] at +10.
static func upgrade_cost(it: Dictionary) -> Array:
	var plus: int = int(it.get("plus", 0))
	if plus >= PLUS_MAX:
		return []
	var s: int = plus + 1
	var l: int = int(it["level"])
	return [(UPGRADE_EMBER_BASE + l / UPGRADE_EMBER_LEVEL_DIV) * s, UPGRADE_COIN_PER_LEVEL * l * s * s]


static func upgrade_chance(it: Dictionary) -> int:
	return UPGRADE_SUCCESS_PCT[mini(int(it.get("plus", 0)), PLUS_MAX - 1)]


static func reroll_cost(it: Dictionary) -> Array:
	var l: int = int(it["level"])
	var r: int = int(it["rarity"]) + 1
	return [(REROLL_EMBER_BASE + l / REROLL_EMBER_LEVEL_DIV) * r * (10 + int(it.get("plus", 0))) / 10, REROLL_COIN_PER_LEVEL * l * r]


static func sell_price(it: Dictionary) -> int:
	return 2 * (1 + int(it["level"]) / 4) * SELL_BY_RARITY[clampi(int(it["rarity"]), 0, SELL_BY_RARITY.size() - 1)]


# ---- the hero

## XP to reach the next class level is a table in the core; the shell only shows the XP total.
static func skill_rank(class_level: int, skill_level: int) -> int:
	return mini(1 + (class_level - skill_level) / 10, 5)


static func skill_name(id: int) -> String:
	return String(RealmLink.skill_info(id).get("name", "?"))


## A job's ultimate (a skill id), -1 for no job.
static func job_ultimate(job: int) -> int:
	return int(RealmLink.job_info(job).get("ultimate", -1)) if job >= 0 and job < JOBS.size() else -1


## What a job does, in numbers (the core's sentence); "" for no job.
static func job_note(job: int) -> String:
	return plain(String(RealmLink.job_note(job))) if job >= 0 and job < JOBS.size() else ""


## What the hero has at her class level: [name, level needed, rank (0 = locked), note, slot (-1 = ultimate),
## the other choice's name ("" = none), the skill's id (-1: no ultimate yet), the other choice's id (-1 = none)].
## `picks` says which slots take their second choice.
static func class_skills(cls: int, job: int, level: int, picks: int = 0) -> Array:
	var out: Array = []
	var ids: Array = CLASS_SKILLS[clampi(cls, 0, 5)]
	var alts: Array = CLASS_ALTS[clampi(cls, 0, 5)]
	for slot in 2:
		var id: int = int(ids[slot])
		var alt: int = int(alts[slot])
		if id < 0:
			continue
		if alt >= 0 and picks & (1 << slot) != 0:
			var first: int = id
			id = alt
			alt = first
		var at: int = int(RealmLink.skill_info(id).get("level", SKILL1_LEVEL if slot == 0 else SKILL2_LEVEL))
		out.append([skill_name(id), at, 0 if level < at else skill_rank(level, at), "Skill %d" % (slot + 1), slot, "" if alt < 0 else skill_name(alt), id, alt])
	var ultimate: int = job_ultimate(job)
	if ultimate >= 0:
		out.append([skill_name(ultimate), JOB_LEVEL, 0 if level < JOB_LEVEL else skill_rank(level, JOB_LEVEL), "Ultimate of the " + JOBS[job], -1, "", ultimate, -1])
	elif cls != 0:
		out.append(["ULTIMATE", JOB_LEVEL, 0, "Choose a job at %d" % JOB_LEVEL, -1, "", -1, -1])
	return out


## What a skill does for a hero of a class level, in numbers (the core's sentence). A skill she has not reached
## reads as it will at the level that gives it. `cooldown` is her COOLDOWN bonus (her class's own cut is added).
static func skill_words(id: int, cls: int, level: int, cooldown: int = 0) -> String:
	if id < 0:
		return ""
	var at: int = int(RealmLink.skill_info(id).get("level", 1))
	return plain(String(RealmLink.skill_note(id, maxi(level, at), RealmLink.cooldown_cut(cls, cooldown))))


## The two jobs of a class (indexes into JOBS): knights 0 1, mages 2 3, archers 4 5, priests 6 7, paladins 8 9, halberdiers 10 11.
static func class_jobs(cls: int) -> Array[int]:
	if cls < 1 or cls >= CLASSES.size():
		return []
	return [(cls - 1) * 2, (cls - 1) * 2 + 1]


## Gathering skills, as core tables/fields.rs names them (mining veins, harvesting seams, herblore herbs).
const GATHER_SKILLS: Array[String] = ["MINING", "HARVESTING", "HERBLORE"]
const GATHER_LEVEL_MAX := 99
## Each gathering level past the first adds this percent to what a vein or a seam gives (the core's
## `GATHER_YIELD_PCT`; shell_test holds it to the core's sentence).
const GATHER_YIELD_PCT: int = 2


## The percent more a vein or a seam gives a hero of a gathering level whose gear adds `yield_bonus` percent
## (the loot crate's `gathered`: her level's share, then her GATHER YIELD on top of it).
static func gather_more(level: int, yield_bonus: int) -> int:
	return (100 + GATHER_YIELD_PCT * (level - 1)) * (100 + yield_bonus) / 100 - 100


## XP a gathering skill needs to reach `level`: 30 (L-1)^2 + 70 (L-1), as in core.
static func gather_xp_to_reach(level: int) -> int:
	var l: int = maxi(level - 1, 0)
	return 30 * l * l + 70 * l


## The level of a gathering skill holding `xp` (1 to 99).
static func gather_level(xp: int) -> int:
	var l: int = 1
	while l < GATHER_LEVEL_MAX and gather_xp_to_reach(l + 1) <= xp:
		l += 1
	return l


## The line told when a gathering skill reaches a new level.
static func skill_line(skill: int, level: int) -> String:
	if skill >= GATHER_SKILLS.size():
		# FISHING, RUNECRAFT and the rest (LifeNames): a level opens new waters and runes.
		return "%s LEVEL %d" % [LifeNames.skill_name(skill), level]
	var sname: String = GATHER_SKILLS[skill] if skill >= 0 and skill < GATHER_SKILLS.size() else "GATHERING"
	return "%s LEVEL %d: MORE FROM EVERY NODE" % [sname, level]


static func commas(n: int) -> String:
	var s: String = str(absi(n))
	var out: String = ""
	var i: int = s.length()
	while i > 3:
		out = "," + s.substr(i - 3, 3) + out
		i -= 3
	return ("-" if n < 0 else "") + s.substr(0, i) + out


const NAME_HEADS: Array[String] = ["MOR", "GRIM", "ASH", "VEX", "KORR", "SABLE", "THORN", "NYX", "BRAN", "CRYPT", "HOLLOW", "RAVEN", "WYRD", "DUSK", "ELDR", "MALA"]
const NAME_TAILS: Array[String] = ["WEN", "HILD", "MORE", "IC", "OTH", "ANE", "WICK", "GAR", "LITH", "VEN", "MIR", "UND"]


## A themed starting name that the builder accepts (3 to 16 letters, the first a letter): "GRIMWEN". Not part of
## the sim, so any RNG will do; the caller passes its own so a test can seed it.
static func themed_name(rng: RandomNumberGenerator) -> String:
	return NAME_HEADS[rng.randi() % NAME_HEADS.size()] + NAME_TAILS[rng.randi() % NAME_TAILS.size()]


## A themed account name for the dev login: a head, a tail and four digits ("ASHWICK4821"), at most 16 characters.
static func themed_account(rng: RandomNumberGenerator) -> String:
	return themed_name(rng) + str(1000 + rng.randi() % 9000)


## World distances in yards, as a player reads them (a yard is `PX_PER_YARD` world px: a hero is about two yards
## tall), and the threat rule in plain words. The core's sentences count in px, the unit of its rules; the screens
## show them through here (14 Dec 2026, Curtis asked for polished text; "40 px" read as a programmer's note).
const PX_PER_YARD: int = 16


static func plain(s: String) -> String:
	var re := RegEx.create_from_string("(\\d+) px")
	var out: String = s
	for m in re.search_all(s):
		var px: int = int(m.get_string(1))
		var yd: int = maxi(1, roundi(float(px) / float(PX_PER_YARD)))
		out = out.replace(m.get_string(0), "%d %s" % [yd, "yard" if yd == 1 else "yards"])
	var threat := RegEx.create_from_string("Threat (\\d+\\.\\d+): monsters choose her (first|less)\\.")
	var t: RegExMatch = threat.search(out)
	if t != null:
		var says: String = "Monsters go for her first" if t.get_string(2) == "first" else "Monsters go for her less"
		out = out.replace(t.get_string(0), "%s (threat x%s)." % [says, t.get_string(1)])
	return out
