class_name FieldFx
extends Node2D
## Skills and effects drawn for every class, from the effect and event rows of RealmLink's frame (field px).
## Two instances share this script: `under_figures` draws what lies on the ground (zones, drop circles, the
## raise ring, acid pools, a rune's fill), the other draws what flies and flashes over the figures (swings, rings,
## bolts, dashes, monster shots and spells, statuses, bursts, floating words) and owns the light added over them
## (FieldGlow). Monster attacks are drawn by FieldCasts.
## Rows come once a tick (20 a second); a swing or a bolt lasts one tick in the core, so it is drawn for a
## little longer here (LIFE_S) and fades. Zones, drops, shots and statuses are state: drawn from the newest rows.

const FX_SWING: int = 1
const FX_RING: int = 2
const FX_BOLT: int = 3
const FX_DROP: int = 4
const FX_ZONE: int = 5
const FX_DASH: int = 6
const FX_SHOT: int = 7
const FX_STATUS: int = 8
const FX_RAISE: int = 9
## A monster's spell (FieldCasts draws it): its stage plus 8 times the caster's kind, ticks left, ticks at the
## stage's start, and a second point.
const FX_SPELL: int = 10
## A boss's strike winding up (realm/godot frame.rs `fx::BOSS`): `[11, x, y, shape, ticks gone, warning ticks, px, 0]`.
## Drawn as the ground it will strike: a ring at its real reach that fills toward the moment it lands.
const FX_BOSS: int = 11
## Boss attack shapes (realm/core tables A_*) and the colour of each one's warning: slam, candles, mire, pull.
const BOSS_SLAM: int = 0
const BOSS_CANDLES: int = 1
const BOSS_MIRE: int = 5
const BOSS_PULL: int = 6
const BOSS_SWEEP: int = 2
const BOSS_LANES: int = 3
const BOSS_WALL: int = 7
const BOSS_WARN_COL: Dictionary = {
	BOSS_SLAM: Color(1.0, 0.28, 0.18), BOSS_CANDLES: Color(1.0, 0.62, 0.22),
	BOSS_MIRE: Color(0.55, 0.85, 0.3), BOSS_PULL: Color(0.72, 0.4, 1.0),
	BOSS_SWEEP: Color(1.0, 0.42, 0.2), BOSS_LANES: Color(1.0, 0.22, 0.22), BOSS_WALL: Color(0.9, 0.16, 0.24),
}
## A wall's door: this many degrees either side of its angle (realm/core boss.rs WALL_GAP_DEG), and its colour.
const BOSS_DOOR_DEG: float = 35.0
const BOSS_DOOR_COL: Color = Color(0.75, 1.0, 0.8)
## Its fill's alpha at the moment it lands, and the share of the warning after which its edge flickers (go now).
const BOSS_FILL_MAX: float = 0.3
const BOSS_LATE: float = 0.7
## The dark plate under words that matter (a level, a point to spend).
const WORD_PLATE_ALPHA: float = 0.62
## Plated words keep below the top row of the HUD (the hour dial, the tide, the coin box): this many canvas px from the
## top of the screen. A stack that would climb past it is moved down whole (round 6: a level, its point and a kill
## streak together went under the tide box).
const WORD_TOP_PX: float = 26.0
## Plated words within this many s and px of one another stack WORD_STACK_STEP px apart (world px).
const WORD_STACK_S: float = 1.2
const WORD_STACK_PX: float = 120.0
const WORD_STACK_STEP: float = 12.0
const STRIDE: int = 8
const EV_STRIDE: int = 8
## A raise ring this near her own place (field px) is hers.
const MY_RING_PX: float = 8.0
## Event ranks (the contract's order).
## A shrine restored her health and blessed her (rules 6, quiet zones); `a` is the shrine. Ranks 1 and 2 were the
## deck's and are not used.
const EV_SHRINE: int = 0
const EV_SKILL: int = 3
const EV_POTION: int = 4
const EV_DOWN: int = 5
const EV_RAISE: int = 6
const EV_FALLEN: int = 7
const EV_BANK: int = 8
const EV_LEAVE: int = 9
const EV_KILL: int = 10
const EV_XP: int = 11
## A cursed chest (`a` index, `b` state: 0 woke, 1 opened, 2 lost) and the field's rite (`a` state: 0 posted,
## 1 began, 2 won, 3 failed, 4 faded; `b` kills, `c` goal), at the chest or the circle.
const EV_CHEST: int = 23
const EV_RITE: int = 24
## A camp (`a` index, `b` state: 0 stood, 1 woke, 2 broken), at the camp.
const EV_CAMP: int = 25
## A gathering node (`a` index, `b` state: 0 begun, 1 dropped, 2 gathered, 3 grown back, 4 woke a pack, `c` kind),
## at the node.
const EV_GATHER: int = 26
## The Blood Moon (`a` 1 rose, 0 set; `b` its seconds left) and a curse shrine (`a` index, `b` state: 0 taken,
## 1 ran out, 2 lifted), at the shrine (rules 6, omens).
const EV_MOON: int = 29
const EV_CURSE: int = 30
const GATHER_WORDS: Array[String] = ["EMBERS", "%s", "NIGHTSHADE", "A FISH ON THE LINE", "ESSENCE OF THE DEAD"]
const RITE_WORDS: Array[String] = ["A RITE IS POSTED", "THE RITE BEGINS", "THE RITE IS WON", "THE RITE FAILS", ""]
## How long a one-tick swing, ring or bolt stays on screen (s).
const LIFE_S: float = 0.22
## A tick of the core, in seconds.
const TICK_S: float = 0.05
## A transient item that is no row type: where a drop has landed.
const IT_IMPACT: int = 24
const TEXT_LIFE_S: float = 1.1
const LEVEL_LIFE_S: float = 1.6
const LEVEL_COL: Color = Color(1.0, 0.84, 0.36)
## How long a damage number floats (s), and its colour by the monster's rank: common, elite, champion, boss.
const DMG_LIFE_S: float = 0.6
const DMG_COL: Array[Color] = [Color(0.95, 0.92, 0.85), Color(1.0, 0.82, 0.3), Color(0.85, 0.55, 1.0), Color(1.0, 0.55, 0.2)]
## Her critical hit's number.
const DMG_CRIT_COL: Color = Color(1.0, 0.93, 0.25)
## Common monsters' numbers in one cell of this many px are summed; one landing on a live one this new adds to it.
const DMG_CELL_PX: float = 24.0
const DMG_MERGE_S: float = 0.18
## Damage numbers alive at most before plain common ones are left out.
const DMG_LIVE_MAX: int = 40
## Rows taken from one frame, transient effects alive at once and particles alive at once.
const MAX_ROWS: int = 500
const MAX_ITEMS: int = 900
const MAX_BURSTS_PER_FRAME: int = 60
const ELITE: int = 1
const CHAMPION: int = 2
## A hero stands within this many px of a downed ally to raise her.
const RAISE_PX: float = 40.0
# Look of the area telegraphs: thin crisp outlines, faint fills (never above FILL_ALPHA_MAX). Tune here.
const FILL_ALPHA: float = 0.08        # zone and lobbed-circle fills, under the figures
const FILL_ALPHA_MAX: float = 0.12    # a drop circle's fill when it lands
const OVER_FILL_ALPHA: float = 0.05   # fills of effects drawn over the figures (swings, rings, bursts)
const EDGE_ALPHA: float = 0.65        # the outline of every area
const EDGE_ALPHA_SOFT: float = 0.35   # inner, secondary arcs

## Class colours: novice, knight, mage, archer, priest, paladin.
const CLASS_COL: Array[Color] = [
	Color(0.8, 0.8, 0.8), Color(0.85, 0.9, 1.0), Color(1.0, 0.55, 0.15),
	Color(0.65, 0.95, 0.4), Color(1.0, 0.95, 0.6), Color(0.75, 0.88, 1.0), Color(0.85, 0.35, 0.3)]
## Zone rows: tumble, consecrate, rampart, hail, pyre, stakes.
const ZONE_COL: Array[Color] = [
	Color(0.4, 0.85, 0.8), Color(1.0, 0.92, 0.5), Color(0.45, 0.6, 1.0), Color(0.8, 0.92, 1.0), Color(1.0, 0.45, 0.15),
	Color(0.62, 0.42, 0.26)]
## Hero effect rows (the core's FX_ order): provoke, aegis, rampart, blood rage, benediction, martyr, crusade,
## deadeye, raised, veil, whetstone, ink, gambler, knight of wands, shield, dash, stand fast.
const STATUS_COL: Array[Color] = [
	Color(0.95, 0.3, 0.25), Color(0.75, 0.9, 1.0), Color(0.45, 0.6, 1.0), Color(0.75, 0.1, 0.15),
	Color(1.0, 0.9, 0.4), Color(1.0, 0.97, 0.8), Color(1.0, 0.8, 0.2), Color(0.5, 1.0, 0.45),
	Color(0.6, 1.0, 0.7), Color(0.7, 0.7, 0.8), Color(1.0, 0.6, 0.2), Color(0.5, 0.6, 1.0),
	Color(0.5, 0.9, 0.4), Color(0.9, 0.9, 0.5), Color(0.85, 0.95, 1.0), Color(1, 1, 1, 0), Color(0.8, 0.55, 0.4)]
const ACT_COL: Dictionary = {
	"heal": Color(0.5, 1.0, 0.55), "self": Color(1.0, 0.6, 0.3), "group": Color(1.0, 0.9, 0.45),
	"groupheal": Color(1.0, 1.0, 0.75), "ring": Color(1.0, 0.7, 0.35), "curse": Color(0.7, 0.4, 0.95),
	"volley": Color(0.65, 0.95, 0.4), "dash": Color(0.8, 0.9, 1.0), "zone": Color(1.0, 0.9, 0.5), "drop": Color(1.0, 0.5, 0.2),
	"pull": Color(0.85, 0.35, 0.3)}

var under_figures: bool = false
## Screen px per field px (the width of a one-pixel line is its inverse).
var px_scale: float = 1.0
## The newest effect rows (state: zones, drops, shots, statuses, raising).
var rows: PackedFloat32Array = PackedFloat32Array()
var frame_time: float = 0.0
var my_id: int = -1
## Where her own hero stands (INF when not known): her own raise ring has no seconds over it, the HUD's big words
## count them (28 Dec: "Struck down 11" with an "11s" under it).
var my_at: Vector2 = Vector2.INF
## The field (0..5), for the name of its own material.
var field: int = 0
## The field's sites (`world().sites`: px pairs, gate, heart, waystones 0..6): where banked coin flies home to.
var sites: PackedFloat32Array = PackedFloat32Array()
## Effects alive, by kind, and their count for the HUD.
var drawn_items: int = 0
var _items: Array[Dictionary] = []
## How far down this frame's plated words are moved to stay under the HUD's top row (world px, 0 most frames).
var _plate_drop: float = 0.0
## Circles already filled this draw (x, y, radius): fills that overlap most of one are skipped so alpha never piles up.
var _filled: PackedVector3Array = PackedVector3Array()
var _skill_col: Dictionary = {}
## The light added over the effects (the instance over the figures makes one when it enters the tree).
var _glow: FieldGlow = null
## Her steps' dust (FieldFlourish: x, y, time a puff), on the instance under the figures; where the last went.
var _dust: PackedFloat32Array = PackedFloat32Array()
var _dust_last: Vector2 = Vector2.INF


func _ready() -> void:
	if not under_figures:
		_glow = FieldGlow.new()
		add_child(_glow)


## A soft light at `p` (field px), added to what is drawn there; nothing on the instance under the figures.
func glow(p: Vector2, radius: float, col: Color) -> void:
	if _glow != null:
		_glow.add(p, radius, col)


## The part of a tick (0..1) since the newest rows came, for what moves between two of them.
func sub_tick() -> float:
	return clampf((Time.get_ticks_usec() / 1000000.0 - frame_time) * 20.0, 0.0, 1.0)


func ingest(new_rows: PackedFloat32Array) -> void:
	var now: float = Time.get_ticks_usec() / 1000000.0
	rows = new_rows
	frame_time = now
	if under_figures:
		return
	var n: int = mini(new_rows.size() / STRIDE, MAX_ROWS * 4)
	var taken: int = 0
	for i in n:
		var o: int = i * STRIDE
		var t: int = int(new_rows[o])
		if t == FX_DROP and new_rows[o + 4] <= 1.0:
			# A drop on its last tick: its burst begins a tick on, when the core's strike lands.
			_add({"k": IT_IMPACT, "x": new_rows[o + 1], "y": new_rows[o + 2], "a": new_rows[o + 3], "c": new_rows[o + 5],
				"t": now + TICK_S, "life": FieldArms.IMPACT_LIFE_S})
		if t != FX_SWING and t != FX_RING and t != FX_BOLT and t != FX_DASH:
			continue
		taken += 1
		if taken > MAX_ROWS:
			break
		_add({"k": t, "x": new_rows[o + 1], "y": new_rows[o + 2], "a": new_rows[o + 3], "b": new_rows[o + 4],
			"c": new_rows[o + 5], "d": new_rows[o + 6], "e": new_rows[o + 7], "t": now, "life": life_of(new_rows, o)})


## How long a hero's attack row is shown (s): each weapon and skill has its own (FieldArms), the rest LIFE_S.
static func life_of(r: PackedFloat32Array, o: int) -> float:
	match int(r[o]):
		FX_BOLT:
			return FieldArms.bolt_life(int(r[o + 5]), int(r[o + 7]) - 1)
		FX_SWING:
			return FieldArms.swing_life(int(r[o + 6]))
		FX_RING:
			var own: float = FieldArms.ring_life(int(r[o + 4]))
			return own if own > 0.0 else LIFE_S
	return LIFE_S


## Event rows into bursts and floating words (the sound hooks read the same rows).
func events(ev: PackedInt32Array) -> void:
	if under_figures:
		return
	var now: float = Time.get_ticks_usec() / 1000000.0
	var bursts: int = 0
	for i in ev.size() / EV_STRIDE:
		var o: int = i * EV_STRIDE
		var rank: int = ev[o]
		var p := Vector2(ev[o + 5], ev[o + 6])
		var mine: bool = ev[o + 1] == my_id
		match rank:
			EV_KILL:
				bursts += 1
				if bursts <= MAX_BURSTS_PER_FRAME:
					var flags: int = ev[o + 4]
					var n: int = 9 if flags & (ELITE | CHAMPION) else 4
					var col: Color = Color(0.85, 0.45, 1.0) if flags & CHAMPION else (Color(1.0, 0.82, 0.3) if flags & ELITE else Color(0.9, 0.35, 0.3))
					_add({"k": 20, "x": p.x, "y": p.y, "a": n, "b": float(ev[o + 2]), "c": col.to_html(false), "t": now, "life": 0.45})
					# An elite's, a champion's or a named rare's soul leaves it and rises.
					if flags & (ELITE | CHAMPION):
						_add(FieldFlourish.soul_item(p, flags, flags & 8 != 0, now))
			EV_SHRINE:
				if mine:
					_add({"k": 21, "x": p.x, "y": p.y - 14.0, "a": 0.0, "b": 0.0, "c": "THE SHRINE BLESSES YOU", "d": Color(1.0, 0.95, 0.5), "t": now, "life": TEXT_LIFE_S * 2.0})
				_add({"k": FX_RING, "x": p.x, "y": p.y, "a": 60.0, "b": -2.0, "c": 0.0, "d": 0.0, "t": now, "life": 0.5})
			EV_RITE:
				var st: int = clampi(ev[o + 2], 0, 4)
				if st >= 1 and st <= 3:
					var won: bool = st == 2
					var col: Color = Color(1.0, 0.72, 0.28) if won else Color(0.95, 0.2, 0.22)
					_add({"k": 21, "x": p.x, "y": p.y - 40.0, "a": 0.0, "b": 0.0, "c": RITE_WORDS[st], "d": col, "t": now, "life": TEXT_LIFE_S * 2.5})
					_add({"k": FX_RING, "x": p.x, "y": p.y, "a": 460.0 if won else 300.0, "b": -4.0, "c": 0.0, "d": 0.0, "t": now, "life": 0.9})
			EV_CAMP:
				if ev[o + 3] >= 1:
					var broken: bool = ev[o + 3] == 2
					_add({"k": 21, "x": p.x, "y": p.y - 60.0, "a": 0.0, "b": 0.0, "c": "THE CAMP IS BROKEN" if broken else "THE CAMP WAKES",
						"d": Color(1.0, 0.72, 0.28) if broken else Color(1.0, 0.45, 0.2), "t": now, "life": TEXT_LIFE_S * 2.0})
			EV_CURSE:
				if ev[o + 3] == 0:
					_add({"k": 21, "x": p.x, "y": p.y - 44.0, "a": 0.0, "b": 0.0, "c": "THE CURSE IS TAKEN" if not mine else "YOU TAKE THE CURSE",
						"d": FieldCurses.GLOW, "t": now, "life": TEXT_LIFE_S * 2.5})
					_add({"k": FX_RING, "x": p.x, "y": p.y, "a": 160.0, "b": -3.0, "c": 0.0, "d": 0.0, "t": now, "life": 0.8})
			EV_GATHER:
				if ev[o + 3] == 4:
					_add({"k": 21, "x": p.x, "y": p.y - 48.0, "a": 0.0, "b": 0.0, "c": "SOMETHING WAKES", "d": Color(0.95, 0.3, 0.25), "t": now, "life": TEXT_LIFE_S * 2.0})
					_add({"k": FX_RING, "x": p.x, "y": p.y, "a": 220.0, "b": -3.0, "c": 0.0, "d": 0.0, "t": now, "life": 0.6})
				if mine and ev[o + 3] == 5:
					_add({"k": 21, "x": p.x, "y": p.y - 40.0, "a": 0.0, "b": 0.0, "c": "A BITE!", "d": FieldNodes.BITE_COL, "t": now, "life": TEXT_LIFE_S})
				elif mine and ev[o + 3] == 6:
					_add({"k": 21, "x": p.x, "y": p.y - 34.0, "a": 0.0, "b": 0.0, "c": "IT GOT AWAY", "d": Color(0.7, 0.75, 0.8), "t": now, "life": TEXT_LIFE_S})
				if mine and ev[o + 3] == 2:
					var what: String = GATHER_WORDS[clampi(ev[o + 4], 0, GATHER_WORDS.size() - 1)]
					if ev[o + 4] == 1:
						what = what % GameNames.FIELD_MATERIALS[clampi(field, 0, 5)]
					_add({"k": 21, "x": p.x, "y": p.y - 34.0, "a": 0.0, "b": 0.0, "c": "+ " + what, "d": Color(1.0, 0.8, 0.35), "t": now, "life": TEXT_LIFE_S * 1.5})
					_add({"k": FX_RING, "x": p.x, "y": p.y - 8.0, "a": 40.0, "b": -2.0, "c": 0.0, "d": 0.0, "t": now, "life": 0.4})
			EV_DOWN:
				# Her own fall is said by the HUD's big words; a red DOWN on her too only cluttered them (28 Dec).
				if not mine:
					_add({"k": 21, "x": p.x, "y": p.y - 14.0, "a": 0.0, "b": 0.0, "c": "DOWN", "d": Color(1.0, 0.35, 0.3), "t": now, "life": TEXT_LIFE_S})
			EV_RAISE:
				_add({"k": 21, "x": p.x, "y": p.y - 14.0, "a": 0.0, "b": 0.0, "c": "RAISED", "d": Color(0.6, 1.0, 0.7), "t": now, "life": TEXT_LIFE_S})
				_add({"k": FX_RING, "x": p.x, "y": p.y, "a": RAISE_PX * 1.5, "b": -3.0, "c": 0.0, "d": 0.0, "t": now, "life": 0.5})
			EV_FALLEN:
				_add({"k": 21, "x": p.x, "y": p.y - 14.0, "a": 0.0, "b": 0.0, "c": "FALLEN -%d" % ev[o + 2], "d": Color(0.75, 0.75, 0.8), "t": now, "life": TEXT_LIFE_S * 1.5})
			EV_BANK:
				if mine:
					_add({"k": 21, "x": p.x, "y": p.y - 16.0, "a": 0.0, "b": 0.0, "c": "BANKED %d" % ev[o + 2], "d": Color(1.0, 0.85, 0.3), "t": now, "life": TEXT_LIFE_S * 1.5})
					_add({"k": FX_RING, "x": p.x, "y": p.y, "a": 48.0, "b": -4.0, "c": 0.0, "d": 0.0, "t": now, "life": 0.6})
					# Her coin leaps from her into the stone she banked at (FieldLife); none at the gate.
					var ws: int = ev[o + 3]
					if ev[o + 2] > 0 and ws >= 0 and ws < 7 and sites.size() >= 2 * (3 + ws):
						for c in FieldLife.coin_items(p, Vector2(sites[4 + 2 * ws], sites[5 + 2 * ws]), ev[o + 2], now):
							_add(c)
			EV_POTION:
				if mine:
					_add({"k": 21, "x": p.x, "y": p.y - 14.0, "a": 0.0, "b": 0.0, "c": RealmLink.potion_name(ev[o + 4]), "d": Color(0.9, 0.95, 1.0), "t": now, "life": TEXT_LIFE_S})


## Damage numbers (RealmLink.damage_rows: `[x px, y px, amount, rank]`, rank 0 common, 1 elite, 2 champion,
## 3 boss, +4 for the killing blow, +8 when it was her own critical hit): each floats up from the struck monster and
## fades. A killing blow is drawn brighter and lasts a little longer; a boss's numbers are orange, an elite's gold, a
## champion's violet; her crit is larger, hot yellow with a "!", and pops before it rises. A horde must not bury the
## screen: common monsters' numbers in one DMG_CELL_PX cell of a frame are summed into one, and a number landing on
## a live one of the same cell within DMG_MERGE_S adds to it; past DMG_LIVE_MAX numbers alive, plain common ones are
## left out (crits, kills and the big monsters' always show).
func damage(rows: PackedInt32Array) -> void:
	if under_figures:
		return
	var now: float = Time.get_ticks_usec() / 1000000.0
	var live: int = 0
	var recent: Dictionary = {}
	for it in _items:
		if int(it["k"]) == 22 and now - float(it["t"]) < float(it["life"]):
			live += 1
			if now - float(it["t"]) < DMG_MERGE_S and it.has("cell"):
				recent[it["cell"]] = it
	for row in group_damage(rows):
		var rank: int = row[3]
		var kill: bool = rank & 4 != 0
		var crit: bool = rank & 8 != 0
		var plain: bool = rank % 4 == 0 and not kill and not crit
		var cell: Vector2i = Vector2i(floori(row[0] / DMG_CELL_PX), floori(row[1] / DMG_CELL_PX))
		if plain and recent.has(cell):
			var it: Dictionary = recent[cell]
			it["n"] = int(it["n"]) + row[2]
			it["c"] = str(it["n"])
			continue
		if plain and live >= DMG_LIVE_MAX:
			continue
		var col: Color = DMG_COL[rank % 4]
		if crit:
			col = DMG_CRIT_COL
		elif kill:
			col = col.lightened(0.35)
		# A small sideways drift from the position, so numbers on one monster do not stack exactly.
		var drift: float = float((row[0] * 7 + row[1] * 13) % 9 - 4)
		var it: Dictionary = {"k": 22, "x": float(row[0]), "y": float(row[1]), "a": drift, "b": 1.0 if crit else 0.0,
			"c": str(row[2]) + ("!" if crit else ""), "d": col, "t": now, "n": row[2],
			"life": DMG_LIFE_S * (1.6 if crit else (1.3 if kill else 1.0))}
		if plain:
			it["cell"] = cell
			recent[cell] = it
		_add(it)
		live += 1


## A frame's damage rows with the common monsters' plain numbers in one DMG_CELL_PX cell summed into one row (at the
## first's place); every other row as it came. Rows of 4 ints in, an Array of PackedInt32Array(4) out.
static func group_damage(rows: PackedInt32Array) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	var cells: Dictionary = {}
	for i in rows.size() / 4:
		var o: int = i * 4
		var row := PackedInt32Array([rows[o], rows[o + 1], rows[o + 2], rows[o + 3]])
		if row[3] != 0:
			out.append(row)
			continue
		var cell: Vector2i = Vector2i(floori(row[0] / DMG_CELL_PX), floori(row[1] / DMG_CELL_PX))
		if cells.has(cell):
			var k: int = int(cells[cell])
			var sum: PackedInt32Array = out[k]
			sum[2] += row[2]
			out[k] = sum
		else:
			cells[cell] = out.size()
			out.append(row)
	return out


## Her class level went up: a pillar of gold light over her, sparks rising round it, a wide ring and the new level
## in words (drawn by kind 23 and the word kind 21). The client calls it when her level grows (realm_client).
func level_up(p: Vector2, level: int) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	_add({"k": 23, "x": p.x, "y": p.y, "a": 0.0, "b": 0.0, "c": 0.0, "d": 0.0, "t": now, "life": LEVEL_LIFE_S})
	_add({"k": FX_RING, "x": p.x, "y": p.y, "a": 140.0, "b": -4.0, "c": 0.0, "d": 0.0, "t": now, "life": 0.8})
	_add({"k": 21, "x": p.x, "y": p.y - 34.0, "a": 0.0, "b": 0.0, "c": "LEVEL %d" % level, "d": Color(1.0, 0.86, 0.36), "t": now, "life": TEXT_LIFE_S * 2.2, "plate": true})


## Words that rise over `p` and fade (a glade's greeting, what a life skill made): `long` holds them twice as long.
## Long words are drawn last on a dark plate (as a level's).
func say(p: Vector2, words: String, col: Color, long: bool = false) -> void:
	var d: Dictionary = {"k": 21, "x": p.x, "y": p.y, "a": 0.0, "b": 0.0, "c": words, "d": col, "t": Time.get_ticks_msec() / 1000.0, "life": TEXT_LIFE_S * (2.0 if long else 1.0)}
	if long:
		d["plate"] = true
	_add(d)


func _add(d: Dictionary) -> void:
	if d.has("plate"):
		# Plated words that come together (a level, its point, a streak) stack a line apart instead of on each other.
		var y: float = float(d["y"])
		var top: float = INF
		var touches: bool = false
		for it in _items:
			if it.has("plate") and float(d["t"]) - float(it["t"]) < WORD_STACK_S and absf(float(it["x"]) - float(d["x"])) < WORD_STACK_PX:
				top = minf(top, float(it["y"]))
				touches = touches or absf(float(it["y"]) - y) < WORD_STACK_STEP
		if touches:
			d["y"] = minf(y, top - WORD_STACK_STEP)
	if _items.size() >= MAX_ITEMS:
		_items.pop_front()
	_items.append(d)


func _col_of_skill(id: int) -> Color:
	if id < 0:
		return Color(1.0, 0.95, 0.7)
	if not _skill_col.has(id):
		var act: String = String(RealmLink.skill_info(id).get("act", "ring"))
		_skill_col[id] = ACT_COL.get(act, Color(1, 1, 1))
	return _skill_col[id]


## Floating words in Jersey10 with as many screen px a design px as the HUD's at every zoom: the zoom's whole
## multiple of its crisp size (UiKit.crisp), so no zoom smears it.
func _fk() -> int:
	return clampi(roundi(get_viewport().get_final_transform().x.x / px_scale), 1, 8)


func _fs() -> int:
	return UiKit.crisp("jersey10", _fk())


func _process(_delta: float) -> void:
	queue_redraw()
	# After its owner, in the same frame: the owner lists the lights while it draws.
	if _glow != null:
		_glow.queue_redraw()


func _draw() -> void:
	var now: float = Time.get_ticks_usec() / 1000000.0
	var w: float = 1.0 / px_scale
	var wall: float = float(Time.get_ticks_msec()) / 1000.0
	_filled.clear()
	if under_figures:
		_draw_ground(wall, w)
		_draw_dust(now, w)
		return
	_draw_state(wall, w)
	# Transient effects: drop those past their life, draw the rest.
	var keep: Array[Dictionary] = []
	var plated: Array[Dictionary] = []
	for it in _items:
		var age: float = now - float(it["t"])
		if age > float(it["life"]):
			continue
		keep.append(it)
		if age >= 0.0:
			if it.has("plate"):
				plated.append(it)
			else:
				_draw_item(it, age / float(it["life"]), w)
	# Words that matter (a level, a point to spend) last, on a dark plate, so a crowd's numbers never cover them; kept
	# under the HUD's top row, the stack moved down together.
	_plate_drop = 0.0
	if not plated.is_empty() and is_inside_tree():
		var top_y: float = (get_canvas_transform().affine_inverse() * Vector2(0.0, WORD_TOP_PX)).y
		var hh0: float = UiKit.font().get_height(_fs()) * 0.8 + float(_fk())
		for it in plated:
			var f0: float = (now - float(it["t"])) / float(it["life"])
			_plate_drop = maxf(_plate_drop, plate_drop(float(it["y"]) - 26.0 - 18.0 * f0 - hh0, top_y))
	for it in plated:
		_draw_item(it, (now - float(it["t"])) / float(it["life"]), w)
	_items = keep
	drawn_items = _items.size()


## Her steps' dust: a puff each few px she walks, drawn under the figures (FieldFlourish).
func _draw_dust(now: float, w: float) -> void:
	var puff: Vector2 = FieldFlourish.dust_at(_dust_last, my_at)
	if puff != Vector2.INF:
		_dust.append_array(PackedFloat32Array([puff.x, puff.y, now]))
		if _dust.size() > FieldFlourish.DUST_MAX * 3:
			_dust = _dust.slice(_dust.size() - FieldFlourish.DUST_MAX * 3)
	if puff != Vector2.INF or _dust_last == Vector2.INF or _dust_last.distance_to(my_at) > 60.0:
		_dust_last = my_at
	_dust = FieldFlourish.alive_dust(_dust, now)
	FieldFlourish.draw_dust(self, _dust, now, field, w)


## Fills a telegraph circle unless one of about the same place and size was filled this draw: ten shots at one spot
## must not add up to a solid disc.
func _fill_once(p: Vector2, r: float, col: Color) -> void:
	for f in _filled:
		if Vector2(f.x, f.y).distance_to(p) < 0.5 * maxf(r, f.z):
			return
	_filled.append(Vector3(p.x, p.y, r))
	draw_circle(p, r, col)


func _draw_ground(wall: float, w: float) -> void:
	var sub: float = sub_tick()
	for i in rows.size() / STRIDE:
		var o: int = i * STRIDE
		var t: int = int(rows[o])
		var p := Vector2(rows[o + 1], rows[o + 2])
		match t:
			FX_SPELL:
				FieldCasts.ground(self, rows, o, sub, wall)
			FX_BOSS:
				_boss_warn_ground(p, rows, o, sub)
			FX_ZONE:
				var r: float = rows[o + 3]
				var col: Color = ZONE_COL[clampi(int(rows[o + 4]), 0, ZONE_COL.size() - 1)]
				var left: float = rows[o + 5]
				var fade: float = clampf(left / 20.0, 0.0, 1.0)
				_fill_once(p, r, Color(col.r, col.g, col.b, FILL_ALPHA * fade))
				draw_arc(p, r, wall * 0.6, wall * 0.6 + TAU, 40, Color(col.r, col.g, col.b, EDGE_ALPHA * fade), 1.5 * w, true)
				draw_arc(p, r * 0.6, -wall * 0.9, -wall * 0.9 + TAU * 0.75, 28, Color(col.r, col.g, col.b, EDGE_ALPHA_SOFT * fade), 1.0 * w, true)
			FX_DROP:
				var r2: float = rows[o + 3]
				var left2: float = rows[o + 4]
				var k: float = clampf(1.0 - left2 / 30.0, 0.0, 1.0)
				var dc: Color = FieldArms.drop_tint(int(rows[o + 5]))
				_fill_once(p, r2, Color(dc.r, dc.g * 0.6, dc.b * 0.6, lerpf(0.05, FILL_ALPHA_MAX, k)))
				draw_arc(p, r2, 0.0, TAU, 36, Color(dc.r, dc.g, dc.b, EDGE_ALPHA), 1.5 * w, true)
				draw_arc(p, r2 * k, 0.0, TAU, 28, Color(dc.r, dc.g, dc.b, EDGE_ALPHA).lightened(0.4), 1.0 * w, true)
			FX_RAISE:
				var prog: float = rows[o + 3]
				draw_arc(p, RAISE_PX, 0.0, TAU, 28, Color(0.5, 1.0, 0.65, 0.25), 1.0 * w, true)
				if prog > 0.0:
					draw_arc(p, RAISE_PX, -PI / 2.0, -PI / 2.0 + TAU * prog, 28, Color(0.5, 1.0, 0.65, 0.95), 2.0 * w, true)
				if p.distance_to(my_at) > MY_RING_PX:
					_word(p + Vector2(0, -20), "%ds" % ceili(rows[o + 4]), Color(1.0, 0.5, 0.45))


func _draw_state(wall: float, w: float) -> void:
	var sub: float = sub_tick()
	for i in rows.size() / STRIDE:
		var o: int = i * STRIDE
		var t: int = int(rows[o])
		var p := Vector2(rows[o + 1], rows[o + 2])
		if t == FX_SHOT:
			FieldCasts.shot(self, rows, o, sub, wall, w)
		elif t == FX_SPELL:
			FieldCasts.over(self, rows, o, sub, wall, w)
		elif t == FX_BOSS:
			_boss_warn_edge(p, rows, o, sub, wall, w)
		elif t == FX_DROP:
			FieldArms.falling(self, rows, o, sub, w)
		elif t == FX_STATUS:
			var mask: int = int(rows[o + 3])
			var k: int = 0
			for b in STATUS_COL.size():
				if mask & (1 << b) and STATUS_COL[b].a > 0.0:
					var col: Color = STATUS_COL[b]
					var rad: float = 11.0 + 2.5 * k
					draw_arc(p + Vector2(0, -6), rad, wall * 1.5 + b, wall * 1.5 + b + TAU * 0.8, 24, Color(col.r, col.g, col.b, 0.85), 1.3 * w, true)
					k += 1


func _draw_item(it: Dictionary, f: float, w: float) -> void:
	var p := Vector2(it["x"], it["y"])
	var k: int = int(it["k"])
	var fade: float = 1.0 - f
	match k:
		FX_SWING:
			FieldArms.swing(self, it, f, w)
		FX_RING:
			if FieldArms.ring(self, it, f, w):
				return
			var sk: int = int(float(it["b"]))
			var rr: float = float(it["a"]) * (0.25 + 0.75 * minf(f * 2.5, 1.0))
			var c2: Color
			if sk == -2:
				c2 = Color(1.0, 0.95, 0.5)
			elif sk == -3:
				c2 = Color(0.5, 1.0, 0.65)
			elif sk == -4:
				c2 = Color(1.0, 0.85, 0.3)
			elif sk == -1:
				c2 = CLASS_COL[clampi(int(float(it["c"])), 0, CLASS_COL.size() - 1)]
			else:
				c2 = _col_of_skill(sk)
			draw_circle(p, rr, Color(c2.r, c2.g, c2.b, OVER_FILL_ALPHA * fade))
			draw_arc(p, rr, 0.0, TAU, 36, Color(c2.r, c2.g, c2.b, EDGE_ALPHA * fade), (2.5 if sk >= 0 else 1.5) * w, true)
		FX_BOLT:
			FieldArms.bolt(self, it, f, w)
		IT_IMPACT:
			FieldArms.impact(self, it, f, w)
		FX_DASH:
			var to2 := Vector2(float(it["a"]), float(it["b"]))
			draw_line(p, to2, Color(0.85, 0.92, 1.0, 0.7 * fade), 6.0 * fade * w + 1.0 * w)
			draw_line(p, to2, Color(1, 1, 1, 0.8 * fade), 1.5 * w)
		20:
			# A burst of specks, flying out and falling a little.
			var col3 := Color.html(String(it["c"]))
			var n: int = int(float(it["a"]))
			var seed_v: float = float(it["b"]) * 1.7 + p.x * 0.13
			for s in n:
				var a2: float = seed_v + TAU * s / float(n)
				var d: float = (6.0 + 8.0 * fmod(seed_v + s * 3.1, 3.0)) * (1.0 - fade * fade)
				var q: Vector2 = p + Vector2(cos(a2) * d, sin(a2) * d * 0.7 + 10.0 * f * f - 6.0)
				draw_rect(Rect2(q - Vector2.ONE, Vector2(2, 2)), Color(col3.r, col3.g, col3.b, fade))
		FieldFlourish.IT_SOUL:
			FieldFlourish.draw_soul(self, it, f, glow)
		FieldLife.IT_COIN_HOME:
			FieldLife.draw_coin(self, it, f, glow)
		23:
			# The level's pillar: a column of light that flares and narrows, sparks spiralling up it.
			var wcol: float = 22.0 * (1.0 - f) + 4.0
			var hcol: float = 90.0 * minf(f * 4.0, 1.0)
			draw_rect(Rect2(p + Vector2(-wcol / 2.0, -hcol), Vector2(wcol, hcol)), Color(LEVEL_COL.r, LEVEL_COL.g, LEVEL_COL.b, 0.32 * fade))
			draw_rect(Rect2(p + Vector2(-wcol / 6.0, -hcol), Vector2(wcol / 3.0, hcol)), Color(1.0, 0.97, 0.8, 0.6 * fade))
			for s in 10:
				var a3: float = float(s) * 0.628 + f * 9.0
				var up: float = fmod(f * 1.6 + float(s) * 0.1, 1.0)
				var q2: Vector2 = p + Vector2(cos(a3) * (10.0 + 4.0 * sin(float(s))), -up * 80.0 + sin(a3) * 3.0)
				draw_rect(Rect2(q2.round(), Vector2(2, 2)), Color(LEVEL_COL.r, LEVEL_COL.g, LEVEL_COL.b, fade * (1.0 - up)))
		21:
			var rise: float = 18.0 * f
			var col4: Color = it["d"]
			var word: String = String(it["c"])
			var at4: Vector2 = p + Vector2(0, -26.0 - rise)
			if it.has("plate"):
				at4.y += _plate_drop
				var f4: Font = UiKit.font()
				var one4: float = float(_fk())
				var ww: float = f4.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs()).x
				var hh: float = f4.get_height(_fs())
				draw_rect(Rect2(at4.x - ww / 2.0 - 3.0 * one4, at4.y - hh * 0.8 - one4, ww + 6.0 * one4, hh + one4), Color(0.03, 0.02, 0.05, WORD_PLATE_ALPHA * minf(fade * 2.0, 1.0)))
			_word(at4, word, Color(col4.r, col4.g, col4.b, minf(fade * 2.0, 1.0)), 0.6 * fade)
		22:
			# A damage number: a quick hop up, then a slow rise while it fades. Her crit is drawn larger, flashes
			# white for its first moment and hops higher.
			var crit: bool = float(it["b"]) > 0.0
			var hop: float = (14.0 if crit else 10.0) * minf(f * 4.0, 1.0) + 6.0 * f
			var col5: Color = it["d"]
			if crit and f < 0.08:
				col5 = Color(1, 1, 1)
			_word(p + Vector2(float(it["a"]) * f, -14.0 - hop), String(it["c"]), Color(col5.r, col5.g, col5.b, minf(fade * 2.5, 1.0)), 0.7 * fade, crit)


## A word centred on `at` (its baseline), in the body face with a one-design-pixel shadow (no outline: a pixel
## face's outline would be smoothed).
## How far (world px) a plate whose top is at `plate_top` must move down to stay under `limit` (0 when it is under).
static func plate_drop(plate_top: float, limit: float) -> float:
	return maxf(limit - plate_top, 0.0)


func _word(at: Vector2, word: String, col: Color, shadow: float = 0.8, big: bool = false) -> void:
	var f: Font = UiKit.font()
	# Big: half as large again, in whole steps of the face's crisp size (twice at the smallest step).
	var fs: int = UiKit.crisp("jersey10", _fk() + maxi(_fk() / 2, 1)) if big else _fs()
	var one: float = float(_fk())
	var x: float = roundf((at.x - f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / 2.0) / one) * one
	var y: float = roundf(at.y / one) * one
	draw_string(f, Vector2(x + one, y + one), word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, shadow))
	draw_string(f, Vector2(x, y), word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## How far through its warning a boss strike is (0 just begun, 1 it lands or strikes).
static func boss_warn_t(rows: PackedFloat32Array, o: int, sub: float) -> float:
	return clampf((rows[o + 4] + sub) / maxf(rows[o + 5], 1.0), 0.0, 1.0)


## A boss row's shape (realm/core A_*) and its band's width px (beams, lanes, walls).
static func boss_shape(rows: PackedFloat32Array, o: int) -> int:
	return int(rows[o + 3]) % 16


static func boss_band(rows: PackedFloat32Array, o: int) -> float:
	return float(int(rows[o + 3]) / 16)


## A beam's or a lane's four corners: from `p` along `deg` for `length`, `width` wide.
static func boss_strip(p: Vector2, deg: float, length: float, width: float) -> PackedVector2Array:
	var d := Vector2.from_angle(deg_to_rad(deg))
	var n := Vector2(-d.y, d.x) * width * 0.5
	return PackedVector2Array([p + n, p + d * length + n, p + d * length - n, p - n])


func _boss_col(shape: int) -> Color:
	return BOSS_WARN_COL.get(shape, BOSS_WARN_COL[BOSS_SLAM])


## Under the figures: the ground it will strike darkens and fills toward the moment it lands; a beam or a wall
## striking is a hot band.
func _boss_warn_ground(p: Vector2, rs: PackedFloat32Array, o: int, sub: float) -> void:
	var shape: int = boss_shape(rs, o)
	var col: Color = _boss_col(shape)
	var r: float = rs[o + 6]
	var t: float = boss_warn_t(rs, o, sub)
	var on: bool = rs[o + 4] >= rs[o + 5]
	match shape:
		BOSS_SWEEP, BOSS_LANES:
			var strip: PackedVector2Array = boss_strip(p, rs[o + 7], r, boss_band(rs, o))
			draw_colored_polygon(strip, Color(0.05, 0.0, 0.0, 0.25) if not on else Color(col, 0.45))
			if not on:
				draw_colored_polygon(boss_strip(p, rs[o + 7], r * t, boss_band(rs, o)), Color(col, BOSS_FILL_MAX * t))
		BOSS_WALL:
			var band: float = boss_band(rs, o)
			draw_arc(p, r, 0.0, TAU, 72, Color(col, 0.4) if on else Color(0.05, 0.0, 0.0, 0.25), band, true)
		_:
			draw_circle(p, r, Color(0.05, 0.0, 0.0, 0.18 + 0.12 * t))
			draw_circle(p, r * t, Color(col.r, col.g, col.b, BOSS_FILL_MAX * t))


## Over the figures (a crowd never hides it): the edge, brighter and flickering near the end; a pull's arrows in; a
## wall's door left open in pale green.
func _boss_warn_edge(p: Vector2, rs: PackedFloat32Array, o: int, sub: float, wall: float, w: float) -> void:
	var shape: int = boss_shape(rs, o)
	var col: Color = _boss_col(shape)
	var r: float = rs[o + 6]
	var t: float = boss_warn_t(rs, o, sub)
	var on: bool = rs[o + 4] >= rs[o + 5]
	var a: float = 1.0 if on else lerpf(0.55, 0.95, t)
	if not on and t > BOSS_LATE and fposmod(wall * 10.0, 1.0) < 0.35:
		a = 1.0
		col = col.lightened(0.45)
	match shape:
		BOSS_SWEEP, BOSS_LANES:
			var strip: PackedVector2Array = boss_strip(p, rs[o + 7], r, boss_band(rs, o))
			strip.append(strip[0])
			draw_polyline(strip, Color(col.lightened(0.3) if on else col, a), (2.0 if on else 1.5) * w, true)
		BOSS_WALL:
			var band: float = boss_band(rs, o)
			var door: float = deg_to_rad(rs[o + 7])
			var gap: float = deg_to_rad(BOSS_DOOR_DEG)
			# The wall's ring with its door: the band's two edges round all but the door.
			for edge in [r - band * 0.5, r + band * 0.5]:
				draw_arc(p, edge, door + gap, door + TAU - gap, 64, Color(col.lightened(0.3) if on else col, a), (2.0 if on else 1.5) * w, true)
			draw_arc(p, r, door - gap, door + gap, 12, Color(BOSS_DOOR_COL, 0.85), 1.5 * w, true)
		_:
			draw_arc(p, r, 0.0, TAU, 56, Color(col.r, col.g, col.b, a), 2.0 * w, true)
			draw_arc(p, r * t, 0.0, TAU, 44, Color(col.r, col.g, col.b, 0.5 * a), 1.0 * w, true)
			if shape == BOSS_PULL:
				for k in 8:
					var d := Vector2.from_angle(TAU * float(k) / 8.0 + wall * 0.8)
					var tip: Vector2 = p + d * r * lerpf(0.9, 0.55, fposmod(wall * 1.5, 1.0))
					draw_line(tip + d.rotated(0.5) * 6.0, tip, Color(col.r, col.g, col.b, a), 1.2 * w, true)
					draw_line(tip + d.rotated(-0.5) * 6.0, tip, Color(col.r, col.g, col.b, a), 1.2 * w, true)


## Screenshots (`--fake=bosses`): every boss blow round `at` at once, cycling through its warning and its strike.
static func boss_card(at: Vector2, now: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var cyc: float = fposmod(now * 20.0, 80.0)
	var age: float = cyc
	var spin: float = maxf(cyc - 40.0, 0.0) * 1.5
	var rows: Array = [
		[at + Vector2(-150, -40), BOSS_SLAM, 0.0, 110.0, 0.0],
		[at + Vector2(150, -60), BOSS_PULL, 0.0, 90.0, 0.0],
		[at + Vector2(-60, 90), BOSS_CANDLES, 0.0, 60.0, 0.0],
		[at, BOSS_SWEEP, 40.0, 240.0, 20.0 + spin],
		[at, BOSS_SWEEP, 40.0, 240.0, 200.0 - spin],
		[at + Vector2(-250, 120), BOSS_LANES, 88.0, 260.0, -20.0],
		[at, BOSS_WALL, 28.0, 300.0 - maxf(cyc - 40.0, 0.0) * 4.0, 300.0],
	]
	for r in rows:
		var p: Vector2 = r[0]
		out.append_array(PackedFloat32Array([FX_BOSS, p.x, p.y, float(r[1]) + 16.0 * float(r[2]), age, 40.0, r[3], r[4]]))
	return out

