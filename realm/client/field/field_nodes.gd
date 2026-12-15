class_name FieldNodes
extends RefCounted
## Gathering nodes (rules 6, gathering) from `RealmLink.world().nodes` (x, y px, kind 0 vein 1 seam 2 nightshade
## 3 fishing spot 4 cairn, state 0 ready 1 spent, work done 0..1, the hero working it or -1, then a fishing spot's
## line: phase 0 none 1 waiting 2 bitten 3 reeling, the reel's marker, zone centre and zone half width (0..1 of the
## track) and catch bar 0..1; eleven floats a node). A node is begun by a new press of interact, never a key held
## down (no gathering while she is away). A fishing spot: press to cast, wait for the bite (the float plunges,
## a splash, a sound), press to strike within the window, then hold to lift the reel's marker and keep it in the
## wandering zone until the catch bar fills (realm/core reel.rs).
## Drawn by FieldWorld; the HUD asks `prompt` for its line. An ember vein: a basalt boulder split by glowing cracks.
## A seam: the field's own material (linen on a gibbet frame, a felled gallows oak, rust lumps in a bog pool, slate
## slabs with a rune, coloured or black glass shards). Nightshade: a dark tuft with violet bells and black berries.
## A fishing spot (rules 6, life skills): a rod on a forked rest at the pond's shore and rings on the water where the
## fish rise; her float bobs there while she fishes. A cairn of the dead: piled stones and a skull, a pale wisp of
## essence rising. A spent node is dull and cut back; one being worked shows a gold ring filling.

## A hero works a node from this near (realm/core GATHER_PX).
const GATHER_PX: float = 40.0
const STRIDE: int = 11
## A fishing spot's line (`nodes[k + 6]`).
const LINE_WAIT: int = 1
const LINE_BITTEN: int = 2
const LINE_REEL: int = 3
const REEL_ZONE: Color = Color(0.4, 0.85, 0.55)
const REEL_MARK: Color = Color(1.0, 0.85, 0.35)
const BITE_COL: Color = Color(1.0, 0.95, 0.6)
## Nodes are drawn this much over their pixel size, to read beside the figures.
const SCALE: float = 1.5
const EMBER: Color = Color(1.0, 0.5, 0.15)
const BASALT: Color = Color(0.2, 0.19, 0.22)
const LEAF: Color = Color(0.16, 0.3, 0.2)
const BELL: Color = Color(0.62, 0.32, 0.85)
const RING: Color = Color(1.0, 0.8, 0.35)
## Each field's seam: its main colour and accent (PLAGUE LINEN, GALLOWS OAK, BOG IRON, RUNE SLATE, STAINED GLASS,
## ASH GLASS).
const SEAM_COLS: Array[Color] = [Color(0.78, 0.74, 0.62), Color(0.36, 0.26, 0.18), Color(0.52, 0.27, 0.15),
	Color(0.32, 0.36, 0.42), Color(0.35, 0.55, 0.8), Color(0.09, 0.08, 0.1)]
const SEAM_ACCENTS: Array[Color] = [Color(0.55, 0.6, 0.3), Color(0.2, 0.15, 0.1), Color(0.3, 0.32, 0.18),
	Color(0.45, 0.85, 1.0), Color(0.95, 0.35, 0.45), Color(0.8, 0.3, 0.2)]
const VERBS: Array[String] = ["MINE THE EMBER VEIN", "GATHER %s", "PICK THE NIGHTSHADE", "CAST YOUR LINE", "DRAW ESSENCE FROM THE CAIRN"]
const SPENT_WORDS: Array[String] = ["THE VEIN IS SPENT", "THE %s IS TAKEN", "THE NIGHTSHADE IS PICKED", "THE FISH HAVE GONE DOWN", "THE CAIRN IS EMPTY"]
const KIND_FISH: int = 3
const KIND_CAIRN: int = 4
const WATER_RING: Color = Color(0.72, 0.86, 0.88)
const WISP: Color = Color(0.72, 0.62, 0.95)
const BONE: Color = Color(0.82, 0.8, 0.72)
const WOOD: Color = Color(0.3, 0.21, 0.14)
## The rings and the float lie this far (px) out on the water from the shore's spot.
const CAST_PX: float = 58.0


## Draws every node in `view` on `ci` (inside its `_draw`).
static func draw(ci: CanvasItem, nodes: PackedFloat32Array, field: int, view: Rect2, w: float, wall: float) -> void:
	for k in range(0, nodes.size() - STRIDE + 1, STRIDE):
		var c := Vector2(nodes[k], nodes[k + 1])
		if not view.grow(60).has_point(c):
			continue
		var spent: bool = int(nodes[k + 3]) == 1
		var ph: float = float(k) * 1.7
		var work: float = nodes[k + 4]
		if int(nodes[k + 2]) == KIND_FISH:
			# Its own scale: the water's rings lie out on the pond, not at the spot.
			_fish_spot(ci, c, water_side(nodes, k), spent, int(nodes[k + 6]) if int(nodes[k + 5]) >= 0 else -1, nodes.slice(k + 7, k + 11), wall, ph)
			continue
		ci.draw_set_transform(c * (1.0 - SCALE), 0.0, Vector2(SCALE, SCALE))
		ci.draw_circle(c + Vector2(2, 1), 14.0, Color(0, 0, 0, 0.28))
		match int(nodes[k + 2]):
			0:
				_vein(ci, c, spent, wall, ph)
			1:
				_seam(ci, c, spent, clampi(field, 0, 5), wall, ph)
			KIND_CAIRN:
				_cairn(ci, c, spent, wall, ph)
			_:
				_herb(ci, c, spent, wall, ph)
		if not spent and int(nodes[k + 5]) >= 0:
			ci.draw_arc(c + Vector2(0, -8), 22.0, 0.0, TAU, 40, Color(0, 0, 0, 0.45), 4.0 * w, true)
			ci.draw_arc(c + Vector2(0, -8), 22.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(work, 0.0, 1.0), 40, RING, 2.5 * w, true)
		elif not spent:
			# A faint glint now and then so a ready node catches the eye in a crowd.
			var glint: float = maxf(0.0, sin(wall * 1.3 + ph))
			if glint > 0.9:
				ci.draw_circle(c + Vector2(-4, -14), 1.5 + (glint - 0.9) * 20.0, Color(1, 1, 0.9, (glint - 0.9) * 6.0))
		ci.draw_set_transform(Vector2.ZERO)


static func _vein(ci: CanvasItem, c: Vector2, spent: bool, wall: float, ph: float) -> void:
	var rock: Color = BASALT.lightened(0.15) if spent else BASALT
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-15, 0), c + Vector2(-13, -11), c + Vector2(-5, -19), c + Vector2(6, -18),
		c + Vector2(14, -9), c + Vector2(16, 0)]), rock)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -19), c + Vector2(6, -18), c + Vector2(14, -9), c + Vector2(3, -11)]), rock.lightened(0.18))
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(4, 0), c + Vector2(14, -9), c + Vector2(16, 0)]), rock.darkened(0.3))
	var heat: float = 0.0 if spent else 0.65 + 0.35 * sin(wall * 2.2 + ph)
	var crack: Color = Color(0.12, 0.11, 0.12) if spent else Color(EMBER.r, EMBER.g * (0.8 + 0.4 * heat), EMBER.b, 0.7 + 0.3 * heat)
	ci.draw_polyline(PackedVector2Array([c + Vector2(-10, -2), c + Vector2(-6, -8), c + Vector2(-7, -13), c + Vector2(-2, -17)]), crack, 1.5)
	ci.draw_polyline(PackedVector2Array([c + Vector2(-6, -8), c + Vector2(1, -7), c + Vector2(6, -12)]), crack, 1.2)
	ci.draw_polyline(PackedVector2Array([c + Vector2(2, -2), c + Vector2(8, -5), c + Vector2(11, -3)]), crack, 1.0)
	if heat > 0.0:
		ci.draw_circle(c + Vector2(-4, -9), 12.0, Color(EMBER.r, EMBER.g, EMBER.b, 0.08 * heat))
		var rise: float = fmod(wall * 14.0 + ph * 9.0, 22.0)
		ci.draw_rect(Rect2(c + Vector2(-3 + sin(wall * 3.0 + ph) * 2.0, -16 - rise), Vector2(1, 1)), Color(1.0, 0.75, 0.3, 1.0 - rise / 22.0))


static func _seam(ci: CanvasItem, c: Vector2, spent: bool, field: int, wall: float, ph: float) -> void:
	var col: Color = SEAM_COLS[field].darkened(0.35) if spent else SEAM_COLS[field]
	var acc: Color = SEAM_ACCENTS[field].darkened(0.4) if spent else SEAM_ACCENTS[field]
	match field:
		0:
			# Linen hung on a gibbet frame.
			var wood: Color = Color(0.28, 0.2, 0.14)
			ci.draw_line(c + Vector2(-12, 0), c + Vector2(-12, -26), wood, 2.5)
			ci.draw_line(c + Vector2(12, 0), c + Vector2(12, -26), wood, 2.5)
			ci.draw_line(c + Vector2(-14, -25), c + Vector2(14, -25), wood, 2.5)
			if not spent:
				var sway: float = sin(wall * 1.6 + ph) * 1.5
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-9, -24), c + Vector2(-1, -24), c + Vector2(-2 + sway, -8), c + Vector2(-6 + sway, -5),
					c + Vector2(-9 + sway, -9)]), col)
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(1, -24), c + Vector2(9, -24), c + Vector2(8 + sway, -12), c + Vector2(2 + sway, -10)]), col.darkened(0.15))
				ci.draw_line(c + Vector2(-7 + sway, -12), c + Vector2(-3 + sway, -11), acc, 1.0)
			ci.draw_rect(Rect2(c + Vector2(-6, -3), Vector2(12, 3)), col.darkened(0.25))
		1:
			# A felled oak: the log with its rings, a snapped branch.
			ci.draw_rect(Rect2(c + Vector2(-16, -9), Vector2(26, 9)), col)
			ci.draw_rect(Rect2(c + Vector2(-16, -9), Vector2(26, 2)), col.lightened(0.15))
			ci.draw_circle(c + Vector2(11, -4.5), 5.0, col.lightened(0.35) if not spent else col)
			ci.draw_arc(c + Vector2(11, -4.5), 2.5, 0.0, TAU, 12, acc, 1.0)
			ci.draw_line(c + Vector2(-8, -9), c + Vector2(-13, -17), col, 2.0)
			if spent:
				ci.draw_rect(Rect2(c + Vector2(-16, -9), Vector2(10, 9)), Color(0.12, 0.1, 0.08))
		2:
			# Rust lumps in a bog pool.
			ci.draw_circle(c + Vector2(0, -3), 13.0, Color(0.1, 0.14, 0.1, 0.9))
			ci.draw_arc(c + Vector2(0, -3), 13.0, PI * 1.1, PI * 1.9, 12, Color(0.35, 0.45, 0.35, 0.6), 1.0)
			if not spent:
				for p in [Vector2(-5, -5), Vector2(4, -7), Vector2(1, -1), Vector2(7, -2)]:
					ci.draw_circle(c + p, 3.5, col)
					ci.draw_circle(c + p + Vector2(-1, -1), 1.3, col.lightened(0.3))
				var bubble: float = fmod(wall * 0.8 + ph, 3.0)
				if bubble < 0.4:
					ci.draw_arc(c + Vector2(-7, 0), 1.0 + bubble * 5.0, 0.0, TAU, 10, Color(0.5, 0.6, 0.4, 0.6 - bubble), 1.0)
		3:
			# Leaning slate slabs, one cut with a glowing rune.
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-14, 0), c + Vector2(-12, -18), c + Vector2(-4, -20), c + Vector2(-3, 0)]), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-2, 0), c + Vector2(1, -24), c + Vector2(10, -22), c + Vector2(12, 0)]), col.lightened(0.12))
			ci.draw_line(c + Vector2(-12, -18), c + Vector2(-4, -20), col.lightened(0.3), 1.0)
			if not spent:
				var glow: float = 0.6 + 0.4 * sin(wall * 2.0 + ph)
				var rc: Color = Color(acc.r, acc.g, acc.b, glow)
				ci.draw_line(c + Vector2(6, -18), c + Vector2(6, -5), rc, 1.2)
				ci.draw_line(c + Vector2(6, -14), c + Vector2(9, -11), rc, 1.2)
				ci.draw_line(c + Vector2(6, -11), c + Vector2(3, -8), rc, 1.2)
				ci.draw_circle(c + Vector2(6, -12), 7.0, Color(acc.r, acc.g, acc.b, 0.1 * glow))
		_:
			# Glass shards standing out of the ground, glinting.
			var shards: Array = [[Vector2(-9, 0), 4.0, 16.0], [Vector2(-1, 0), 5.0, 23.0], [Vector2(8, 0), 4.0, 13.0], [Vector2(3, 1), 3.0, 9.0]]
			var n: int = 2 if spent else shards.size()
			for j in n:
				var b: Vector2 = c + (shards[j][0] as Vector2)
				var hw: float = shards[j][1]
				var h: float = (shards[j][2] as float) * (0.4 if spent else 1.0)
				var sc: Color = col.lerp(acc, float(j % 2) * 0.6)
				ci.draw_colored_polygon(PackedVector2Array([b + Vector2(-hw, 0), b + Vector2(-hw * 0.3, -h), b + Vector2(hw * 0.4, -h * 0.85), b + Vector2(hw, 0)]), sc)
				ci.draw_line(b + Vector2(-hw * 0.3, -h), b + Vector2(-hw * 0.6, -2), sc.lightened(0.45), 1.0)
			if not spent:
				var t: float = fmod(wall * 0.9 + ph, 2.5)
				if t < 0.25:
					ci.draw_circle(c + Vector2(-1, -20 + t * 40.0), 1.5, Color(1, 1, 1, 0.9))


static func _herb(ci: CanvasItem, c: Vector2, spent: bool, wall: float, ph: float) -> void:
	if spent:
		for j in 5:
			var x: float = -6.0 + float(j) * 3.0
			ci.draw_line(c + Vector2(x, 0), c + Vector2(x + 0.5, -3), LEAF.darkened(0.3), 1.5)
		return
	var sway: float = sin(wall * 1.8 + ph) * 1.2
	for j in 7:
		var a: float = -PI / 2.0 + (float(j) - 3.0) * 0.38
		var tip: Vector2 = c + Vector2(cos(a) * 15.0 + sway, sin(a) * 15.0)
		var side: Vector2 = Vector2(-sin(a), cos(a)) * 3.0
		var mid: Vector2 = c.lerp(tip, 0.5)
		var lc: Color = LEAF.lightened(0.12 * float(j % 3))
		ci.draw_colored_polygon(PackedVector2Array([c, mid + side, tip, mid - side]), lc)
		ci.draw_line(c, tip, lc.lightened(0.2), 0.8)
	for p in [Vector2(-7, -13), Vector2(5, -16), Vector2(9, -9), Vector2(-2, -19)]:
		var b: Vector2 = c + p + Vector2(sway, 0)
		ci.draw_line(b + Vector2(0, -3), b, LEAF.lightened(0.3), 0.8)
		ci.draw_colored_polygon(PackedVector2Array([b + Vector2(-2.5, 0), b + Vector2(0, -3), b + Vector2(2.5, 0), b + Vector2(0, 2)]), BELL)
		ci.draw_circle(b + Vector2(0, 1.5), 0.8, Color(1.0, 0.85, 0.4))
	for p in [Vector2(-3, -6), Vector2(2, -8)]:
		ci.draw_circle(c + p, 2.0, Color(0.06, 0.05, 0.08))
		ci.draw_circle(c + p + Vector2(-0.6, -0.6), 0.6, Color(0.7, 0.7, 0.8))


## Which way the water lies from the fishing spot at offset `k`: the two spots of a pond follow each other in the
## list (west shore, then east), so the pond is toward the other one.
static func water_side(nodes: PackedFloat32Array, k: int) -> Vector2:
	var fish_before: int = 0
	for j in range(0, k, STRIDE):
		if int(nodes[j + 2]) == KIND_FISH:
			fish_before += 1
	var other: int = k + STRIDE if fish_before % 2 == 0 else k - STRIDE
	if other < 0 or other + STRIDE > nodes.size() or int(nodes[other + 2]) != KIND_FISH:
		return Vector2.UP
	var to: Vector2 = Vector2(nodes[other], nodes[other + 1]) - Vector2(nodes[k], nodes[k + 1])
	return to.normalized() if to.length() > 1.0 else Vector2.UP


## A fishing spot: the rod on its rest at `c`, and out on the water (toward `side`) the rings of rising fish, or
## her float and line while she fishes (`line` the phase, -1 nobody is): bobbing while she waits, plunged under
## with a splash on the bite, pulled side to side on the reel (`reel`: marker, zone, half width, catch bar).
static func _fish_spot(ci: CanvasItem, c: Vector2, side: Vector2, spent: bool, line: int, reel: PackedFloat32Array, wall: float, ph: float) -> void:
	var water: Vector2 = c + side * CAST_PX
	# The forked rest and the rod leaning out over the water.
	ci.draw_circle(c + Vector2(1, 1), 7.0, Color(0, 0, 0, 0.22))
	ci.draw_line(c + Vector2(0, 0), c + Vector2(0, -11), WOOD, 2.0)
	ci.draw_line(c + Vector2(0, -11), c + Vector2(-3, -15), WOOD, 1.5)
	ci.draw_line(c + Vector2(0, -11), c + Vector2(3, -15), WOOD, 1.5)
	var butt: Vector2 = c + Vector2(-side.x * 9.0, 1.0)
	var tip: Vector2 = c + Vector2(side.x * 26.0, -30.0)
	var bent: bool = line == LINE_REEL
	if bent:
		tip += Vector2(side.x * 4.0, 8.0 + sin(wall * 9.0) * 2.0)
	ci.draw_line(butt, tip, WOOD.lightened(0.25), 1.5)
	ci.draw_line(butt, butt.lerp(tip, 0.25), WOOD.darkened(0.2), 2.5)
	if line >= 0:
		var bob: Vector2 = water + Vector2(sin(wall * 1.3 + ph) * 2.0, sin(wall * 5.0 + ph) * 1.2)
		if line == LINE_BITTEN:
			bob = water + Vector2(sin(wall * 40.0) * 1.5, 4.0)
		elif bent and reel.size() >= 4:
			bob = water + Vector2((reel[1] - 0.5) * 30.0, 2.0)
		ci.draw_polyline(PackedVector2Array([tip, tip.lerp(bob, 0.5) + Vector2(0, 1.0 if bent else 7.0), bob + Vector2(0, -4)]),
			Color(0.9, 0.9, 0.85, 0.9 if bent else 0.7), 1.0)
		for j in 2:
			var grow: float = fmod(wall * (2.6 if line == LINE_BITTEN else 0.9) + float(j) * 0.5 + ph, 1.0)
			ci.draw_arc(bob + Vector2(0, 1), 3.0 + grow * (22.0 if line == LINE_BITTEN else 11.0), 0.0, TAU, 20,
				Color(WATER_RING.r, WATER_RING.g, WATER_RING.b, (0.9 if line == LINE_BITTEN else 0.55) * (1.0 - grow)), 1.5 if line == LINE_BITTEN else 1.0)
		if line == LINE_BITTEN:
			# The bite: the float is under, spray leaps up round it.
			for j in 6:
				var a: float = float(j) * TAU / 6.0 + wall * 3.0
				var up: float = absf(sin(wall * 12.0 + float(j)))
				ci.draw_rect(Rect2(bob + Vector2(cos(a) * 6.0, -3.0 - up * 7.0), Vector2(1.5, 1.5)), Color(0.85, 0.93, 1.0, 0.9))
			ci.draw_circle(bob, 9.0, Color(BITE_COL.r, BITE_COL.g, BITE_COL.b, 0.18 + 0.12 * sin(wall * 20.0)))
		else:
			ci.draw_rect(Rect2(bob + Vector2(-1.5, -4), Vector2(3, 3)), Color(0.9, 0.2, 0.18))
			ci.draw_rect(Rect2(bob + Vector2(-1.5, -1), Vector2(3, 2)), Color(0.95, 0.95, 0.9))
		return
	if spent:
		# The fish have gone down: one slow ring, nothing more.
		var slow: float = fmod(wall * 0.25 + ph, 1.0)
		ci.draw_arc(water, 4.0 + slow * 10.0, 0.0, TAU, 20, Color(WATER_RING.r, WATER_RING.g, WATER_RING.b, 0.14 * (1.0 - slow)), 1.0)
		return
	# Rising fish: three rings opening one after another, and a dark back turning under them.
	for j in 3:
		var t: float = fmod(wall * 0.55 + float(j) / 3.0 + ph, 1.0)
		var at: Vector2 = water + Vector2(cos(float(j) * 2.1 + ph) * 9.0, sin(float(j) * 2.1 + ph) * 5.0)
		ci.draw_arc(at, 2.0 + t * 13.0, 0.0, TAU, 22, Color(WATER_RING.r, WATER_RING.g, WATER_RING.b, 0.6 * (1.0 - t)), 1.2)
	var turn: float = wall * 0.9 + ph
	var back: Vector2 = water + Vector2(cos(turn) * 8.0, sin(turn) * 4.5)
	var along: Vector2 = Vector2(-sin(turn) * 8.0, cos(turn) * 4.5).normalized()
	ci.draw_line(back - along * 5.0, back + along * 5.0, Color(0.04, 0.08, 0.1, 0.5), 3.0)
	ci.draw_line(back - along * 5.0, back - along * 8.0 + Vector2(0, 1.5), Color(0.04, 0.08, 0.1, 0.4), 1.5)
	var leap: float = fmod(wall * 0.21 + ph * 0.37, 1.0)
	if leap < 0.06:
		ci.draw_rect(Rect2(water + Vector2(-1, -3 - sin(leap / 0.06 * PI) * 7.0), Vector2(3, 2)), Color(0.8, 0.86, 0.9, 0.9))


## A cairn of the dead: stones piled round a skull, a wisp of essence rising while there is some to draw.
static func _cairn(ci: CanvasItem, c: Vector2, spent: bool, wall: float, ph: float) -> void:
	var stone: Color = Color(0.3, 0.3, 0.33) if not spent else Color(0.22, 0.22, 0.24)
	var rows: Array = [[Vector2(-12, -1), 6.0], [Vector2(-3, 0), 7.0], [Vector2(8, -1), 6.5], [Vector2(-8, -8), 5.5], [Vector2(3, -9), 6.0], [Vector2(-2, -16), 5.0]]
	for j in rows.size():
		var at: Vector2 = c + (rows[j][0] as Vector2)
		var r: float = rows[j][1]
		ci.draw_circle(at, r, stone.darkened(0.25))
		ci.draw_circle(at + Vector2(-0.8, -1.0), r - 1.2, stone.lightened(0.06 * float(j % 3)))
		ci.draw_line(at + Vector2(-r * 0.5, -r * 0.6), at + Vector2(r * 0.3, -r * 0.8), stone.lightened(0.3), 1.0)
	# The skull set in the pile.
	var sk: Vector2 = c + Vector2(1, -6)
	ci.draw_circle(sk, 4.0, BONE if not spent else BONE.darkened(0.35))
	ci.draw_rect(Rect2(sk + Vector2(-2.5, 2), Vector2(5, 3)), BONE.darkened(0.1) if not spent else BONE.darkened(0.4))
	ci.draw_rect(Rect2(sk + Vector2(-2.5, -1), Vector2(2, 2)), Color(0.05, 0.04, 0.07))
	ci.draw_rect(Rect2(sk + Vector2(0.8, -1), Vector2(2, 2)), Color(0.05, 0.04, 0.07))
	if spent:
		return
	var glow: float = 0.6 + 0.4 * sin(wall * 1.7 + ph)
	ci.draw_circle(sk, 10.0, Color(WISP.r, WISP.g, WISP.b, 0.1 * glow))
	ci.draw_rect(Rect2(sk + Vector2(-2.2, -0.7), Vector2(1.4, 1.4)), Color(WISP.r, WISP.g, WISP.b, glow))
	ci.draw_rect(Rect2(sk + Vector2(1.1, -0.7), Vector2(1.4, 1.4)), Color(WISP.r, WISP.g, WISP.b, glow))
	for j in 3:
		var rise: float = fmod(wall * 0.45 + float(j) / 3.0 + ph, 1.0)
		var at: Vector2 = c + Vector2(sin(wall * 1.4 + float(j) * 2.0 + ph) * 4.0 * rise, -18.0 - rise * 20.0)
		ci.draw_circle(at, 2.2 * (1.0 - rise) + 0.6, Color(WISP.r, WISP.g, WISP.b, 0.55 * (1.0 - rise)))


## The HUD's line for a hero standing at `at` (empty when no node is within reach): what pressing interact does, or
## that the node is spent. `me` is her hero id; `work` is set to her work done 0..1 (-1 when she works none).
## `fishing` is her FISHING level and `fish_gate` what this field's ponds ask (rules 6, life skills). At her own
## fishing line: `line` (its phase), `bite` true while the fish is on the hook to strike, and `reel` (marker, zone,
## half width, catch bar) while she reels.
static func prompt(nodes: PackedFloat32Array, field: int, at: Vector2, key: String, me: int, fishing: int = 99, fish_gate: int = 1) -> Dictionary:
	for k in range(0, nodes.size() - STRIDE + 1, STRIDE):
		if at.distance_to(Vector2(nodes[k], nodes[k + 1])) > GATHER_PX:
			continue
		var kind: int = clampi(int(nodes[k + 2]), 0, 4)
		var what: String = GameNames.FIELD_MATERIALS[clampi(field, 0, 5)]
		if kind == KIND_FISH and fishing < fish_gate:
			return {"line": "THESE WATERS ASK FISHING %d  YOURS IS %d" % [fish_gate, fishing], "work": -1.0}
		if int(nodes[k + 3]) == 1:
			var s: String = SPENT_WORDS[kind] % what if kind == 1 else SPENT_WORDS[kind]
			if kind == KIND_FISH:
				return {"line": s + "  THEY ARE BACK IN A MOMENT", "work": -1.0}
			return {"line": s + "  IT GROWS BACK", "work": -1.0}
		var verb: String = VERBS[kind] % what if kind == 1 else VERBS[kind]
		var mine: bool = int(nodes[k + 5]) == me
		if kind == KIND_FISH:
			return fish_prompt(nodes, k, key, verb, mine)
		return {"line": "PRESS AND HOLD %s  %s" % [key, verb], "work": nodes[k + 4] if mine else -1.0}
	return {}


## The line at a fishing spot (offset `k`): cast, wait, strike, reel.
static func fish_prompt(nodes: PackedFloat32Array, k: int, key: String, verb: String, mine: bool) -> Dictionary:
	var line: int = int(nodes[k + 6]) if mine else 0
	match line:
		LINE_WAIT:
			return {"line": "WAIT FOR THE BITE  DO NOT PRESS YET", "work": -1.0, "line_phase": line}
		LINE_BITTEN:
			return {"line": "A BITE!  PRESS %s NOW" % key, "work": -1.0, "line_phase": line, "bite": true}
		LINE_REEL:
			return {"line": "HOLD %s TO LIFT  KEEP IT IN THE GREEN" % key, "work": nodes[k + 10], "line_phase": line,
				"reel": nodes.slice(k + 7, k + 11)}
	return {"line": "PRESS %s  %s" % [key, verb], "work": -1.0}


## The reel's gauge (rules 6, fishing) in `r` on `ci`: the track upright, the zone in green, her marker in gold
## (bright while it is inside), the catch bar beside it. `reel`: marker, zone, half width, catch bar (0..1).
static func draw_reel(ci: CanvasItem, r: Rect2, reel: PackedFloat32Array) -> void:
	if reel.size() < 4:
		return
	var track := Rect2(r.position, Vector2(r.size.x * 0.55, r.size.y))
	ci.draw_rect(track.grow(1.0), Color(0, 0, 0, 0.8))
	ci.draw_rect(track, Color(0.08, 0.12, 0.16))
	var y_of := func(v: float) -> float: return track.end.y - clampf(v, 0.0, 1.0) * track.size.y
	var z0: float = y_of.call(reel[1] + reel[2])
	var z1: float = y_of.call(reel[1] - reel[2])
	var inside: bool = absf(reel[0] - reel[1]) <= reel[2]
	ci.draw_rect(Rect2(track.position.x, z0, track.size.x, z1 - z0), Color(REEL_ZONE.r, REEL_ZONE.g, REEL_ZONE.b, 0.75 if inside else 0.5))
	var my: float = y_of.call(reel[0])
	ci.draw_rect(Rect2(track.position.x - 2.0, my - 1.5, track.size.x + 4.0, 3.0), REEL_MARK if inside else REEL_MARK.darkened(0.35))
	var bar := Rect2(Vector2(track.end.x + 3.0, r.position.y), Vector2(r.size.x - track.size.x - 3.0, r.size.y))
	ci.draw_rect(bar.grow(1.0), Color(0, 0, 0, 0.8))
	var h: float = bar.size.y * clampf(reel[3], 0.0, 1.0)
	ci.draw_rect(Rect2(bar.position.x, bar.end.y - h, bar.size.x, h), RING)
