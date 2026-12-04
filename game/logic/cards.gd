class_name Cards
extends RefCounted
## Monster cards: one ultra-rare card per kind of monster, kept in the player's collection between runs (Profile)
## and socketed into the wizard's hat, robe or staff for a small lasting bonus. Earned only by play: about 1 run in
## 100 is a card run (card_run_chance) and drops exactly one card of a kind rolled at its start, from that kind's
## first kill at or after a seeded moment (WorldDrops.run_card);
## the Sanctum's pots and sealed decks and a first win at a Seal hand out the rest. Pure data plus lookups.

## Equipment sockets. A card fits only the socket its row names.
const HAT := 0
const ROBE := 1
const STAFF := 2
const SOCKETS := 3
const SOCKET_NAMES := ["HAT", "ROBE", "STAFF"]

## The stats only a card has, in a row's stat column after the Loot.ST_* ones (Loot's layout does not grow: the armour,
## the saves, the hero sheet and the snapshot never see them). socket_extras sums them; World.apply_hero hands them out.
const X_NOVA := Loot.STAT_COUNT # +1 nova charge each run, as BOTTLED STAR
const X_XP := Loot.STAT_COUNT + 1 # +8% XP, as FORBIDDEN LORE
const X_LUCK := Loot.STAT_COUNT + 2 # +1 chest luck, as FOUR-LEAF RUNE
const X_REDRAW := Loot.STAT_COUNT + 3 # +1 redraw each run, as THE SECOND GLANCE
const X_KEYS := ["novas", "xp", "luck", "redraws"]

## One row per card: [key, name, socket, Loot.ST_* stat, amount, bonus text, line of lore, the Bestiary kind whose
## kills drop it (-1: none, a Seal card)]. A card's index is its place here, never an enemy type: Cards.for_enemy
## maps a kind to its card. Keys are what the save file stores, so keep them when renaming.
const CARDS: Array = [
	["goblin", "THE CUTPURSE", ROBE, Loot.ST_GREED, 0.15, "+15% GOLD", "IT ALWAYS KNOWS WHICH POCKET.", Bestiary.GOBLIN],
	["skeleton", "THE SENTINEL", ROBE, Loot.ST_WARD, 0.06, "6% WARD", "IT STILL GUARDS A GATE LONG GONE.", Bestiary.SKELETON],
	["slime", "THE OOZE", ROBE, Loot.ST_VIGOR, 1.0, "+1 HEART", "WHAT IT SWALLOWS, IT KEEPS.", Bestiary.SLIME],
	["mslime", "THE DROPLET", HAT, Loot.ST_SWIFT, 0.06, "+6% SPEED", "SMALL, QUICK AND EVERYWHERE.", Bestiary.MSLIME],
	["bat", "THE NIGHT WING", HAT, Loot.ST_SWIFT, 0.10, "+10% SPEED", "IT HAS NEVER SEEN THE SUN.", Bestiary.BAT],
	["orc", "THE WARCHIEF", STAFF, Loot.ST_MIGHT, 0.10, "+10% DAMAGE", "HE COUNTS HIS VICTORIES IN TEETH.", Bestiary.ORC],
	["mage", "THE HEXER", STAFF, Loot.ST_FOCUS, 0.06, "-6% COOLDOWN", "A CURSE FOR EVERY OCCASION.", Bestiary.MAGE],
	["lich", "THE LICH", STAFF, Loot.ST_MIGHT, 0.20, "+20% DAMAGE", "DEATH WAS ONLY A DOORWAY.", Bestiary.LICH],
	["wraith", "THE WRAITH", ROBE, Loot.ST_WARD, 0.10, "10% WARD", "HALF HERE. HALF ELSEWHERE.", Bestiary.WRAITH],
	["tome", "THE GRIMOIRE", HAT, Loot.ST_FOCUS, 0.08, "-8% COOLDOWN", "IT READS YOU BACK.", Bestiary.TOME],
	["gargoyle", "THE GARGOYLE", ROBE, Loot.ST_VIGOR, 2.0, "+2 HEARTS", "STONE BY DAY. HUNGRY BY NIGHT.", Bestiary.GARGOYLE],
	["priest", "THE BONE PRIEST", HAT, Loot.ST_MIGHT, 0.08, "+8% DAMAGE", "HIS SERMONS RAISE THE DEAD.", Bestiary.PRIEST],
	# The Seal cards (Seals.card): one per Seal, paid on its first win (and dropped by its Archlich in a card run).
	["seal_1", "THE HUNGER", ROBE, Loot.ST_VIGOR, 2.0, "+2 HEARTS", "IT ATE ITS FILL AND WAS STILL EMPTY.", -1],
	["seal_2", "THE AMBUSH", HAT, Loot.ST_SWIFT, 0.12, "+12% SPEED", "THE DOOR WAS NEVER WHERE YOU LOOKED.", -1],
	["seal_3", "THE FAMINE", ROBE, Loot.ST_GREED, 0.40, "+40% GOLD", "THE TOWER'S GRANARIES ARE DUST.", -1],
	["seal_4", "THE LEGION", STAFF, Loot.ST_MIGHT, 0.25, "+25% DAMAGE", "WE ARE MANY. WE ARE ONE.", -1],
	["seal_5", "THE CHAMPION", ROBE, Loot.ST_WARD, 0.15, "15% WARD", "IT NEVER WALKS ALONE.", -1],
	["seal_6", "MISFORTUNE", HAT, Loot.ST_FOCUS, 0.12, "-12% COOLDOWN", "THE DECK WAS MARKED BEFORE YOU SAT.", -1],
	["seal_7", "THE SILENCE", STAFF, Loot.ST_FOCUS, 0.15, "-15% COOLDOWN", "NO SPELL IS SPOKEN HERE TWICE.", -1],
	["seal_8", "THE DARKNESS", STAFF, Loot.ST_MIGHT, 0.35, "+35% DAMAGE", "BEYOND THE LAST SEAL, NOTHING.", -1],
	# CL § 48: the ten monsters that had none. Appended after the Seal cards: the keys are what saves store.
	["bloat", "THE POWDER KEG", STAFF, X_NOVA, 1.0, "+1 NOVA", "DO NOT STAND SO CLOSE.", Bestiary.BLOAT],
	["coffin", "THE LIGHT SLEEPER", HAT, X_XP, 0.08, "+8% XP", "KNOCK ONCE. IT WAS NEVER ASLEEP.", Bestiary.COFFIN],
	["guard", "THE SHIELD-BEARER", ROBE, Loot.ST_WARD, 0.08, "8% WARD", "IT ONLY EVER FACED ONE WAY.", Bestiary.GUARD],
	["cinderling", "THE FIRESTARTER", HAT, Loot.ST_SWIFT, 0.08, "+8% SPEED", "IT RUNS BECAUSE IT BURNS.", Bestiary.CINDERLING],
	["censor", "THE CENSOR", HAT, Loot.ST_FOCUS, 0.10, "-10% COOLDOWN", "WHAT IT CANNOT READ, IT BURNS.", Bestiary.CENSOR],
	["hound", "THE PACK", STAFF, Loot.ST_MIGHT, 0.12, "+12% DAMAGE", "ONE HOWLS. THE REST ARE ALREADY BEHIND YOU.", Bestiary.HOUND],
	["shard", "THE FALLEN STAR", STAFF, X_LUCK, 1.0, "+1 LUCK", "IT REMEMBERS THE SKY AND HOLDS A GRUDGE.", Bestiary.SHARD],
	["ten_of_swords", "THE TENTH BLADE", STAFF, Loot.ST_MIGHT, 0.15, "+15% DAMAGE", "NINE WERE ENOUGH. IT CAME ANYWAY.", Bestiary.SWORDS],
	["chandelier", "THE CHANDELIER", ROBE, Loot.ST_VIGOR, 3.0, "+3 HEARTS", "A THOUSAND CANDLES, NONE OF THEM KIND.", Bestiary.CHANDELIER],
	["ghostwriter", "THE GHOST WRITER", HAT, X_REDRAW, 1.0, "+1 REDRAW", "EVERY WORD OF THIS WAS ITS IDEA.", Bestiary.GHOSTWRITER],
]

const C_ENEMY := 7


static func count() -> int:
	return CARDS.size()


## The number of monster cards: the cards a kind of monster drops (enemy >= 0), the Seal cards left out.
static func monster_count() -> int:
	var n := 0
	for i: int in range(CARDS.size()):
		n += 1 if enemy(i) >= 0 else 0
	return n


static func key(idx: int) -> String:
	return CARDS[idx][0]


## The Bestiary kind whose kills drop card `idx`, or -1 (a Seal card: its first win, or its Archlich in a card run).
static func enemy(idx: int) -> int:
	return int(CARDS[idx][C_ENEMY]) if idx >= 0 and idx < CARDS.size() else -1


## The card a kill of Bestiary kind `type` can drop, or -1 when the kind has none.
static func for_enemy(type: int) -> int:
	if type < 0:
		return -1
	for i: int in range(CARDS.size()):
		if int(CARDS[i][C_ENEMY]) == type:
			return i
	return -1


static func card_name(idx: int) -> String:
	return CARDS[idx][1]


static func socket(idx: int) -> int:
	return CARDS[idx][2]


static func bonus_text(idx: int) -> String:
	return CARDS[idx][5]


static func lore(idx: int) -> String:
	return CARDS[idx][6]


## The card index for a save-file key, or -1.
static func index_of(k: String) -> int:
	for i: int in range(CARDS.size()):
		if CARDS[i][0] == k:
			return i
	return -1


## The chance a run is a card run: `base` (Tuning.card_run_chance) times the Seal's card odds (World.seal_cards).
static func card_run_chance(base: float, seal_cards: float) -> float:
	return clampf(base * seal_cards, 0.0, 1.0)


## The card a kill stands for in a card run: a Seal's Archlich (`final`) `seal_card` when there is one (-1: none),
## any other kill its kind's card (for_enemy); -1 when the kill has no card. The run's card drops from the first
## kill that stands for it (WorldDrops._roll_card).
static func run_card(enemy_type: int, final: bool, seal_card: int) -> int:
	if final and seal_card >= 0:
		return seal_card
	return for_enemy(enemy_type)


## Armor stats (Loot.empty_stats layout) that the socketed cards add. `sockets` holds one card index per
## socket, -1 for empty; a card in the wrong socket counts for nothing.
static func socket_stats(sockets: Array) -> Array:
	var stats := Loot.empty_stats()
	for s: int in range(mini(sockets.size(), SOCKETS)):
		var idx := int(sockets[s])
		if idx < 0 or idx >= CARDS.size() or socket(idx) != s:
			continue
		if int(CARDS[idx][3]) < Loot.STAT_COUNT:
			stats[CARDS[idx][3]] = float(stats[CARDS[idx][3]]) + float(CARDS[idx][4])
	return stats


## What the socketed cards add that Loot's armour layout has no place for: {"novas", "xp", "luck", "redraws"} (the
## keys of X_KEYS; xp a fraction, the rest whole counts). A card in the wrong socket counts for nothing.
static func socket_extras(sockets: Array) -> Dictionary:
	var out := {"novas": 0, "xp": 0.0, "luck": 0, "redraws": 0}
	for s: int in range(mini(sockets.size(), SOCKETS)):
		var idx := int(sockets[s])
		if idx < 0 or idx >= CARDS.size() or socket(idx) != s or int(CARDS[idx][3]) < Loot.STAT_COUNT:
			continue
		var k: String = X_KEYS[int(CARDS[idx][3]) - Loot.STAT_COUNT]
		out[k] = out[k] + (float(CARDS[idx][4]) if k == "xp" else int(CARDS[idx][4]))
	return out


## Card `idx`'s bonus in short words when it is one of the card-only stats, "" for an armour stat (the hero sheet
## shows those in its stat table; the extras have no row there, so its small socket box adds this tag).
static func extras_words(idx: int) -> String:
	return bonus_text(idx) if idx >= 0 and idx < CARDS.size() and int(CARDS[idx][3]) >= Loot.STAT_COUNT else ""
