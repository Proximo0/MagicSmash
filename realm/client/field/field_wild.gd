class_name FieldWild
extends Node2D
## The field's wild life (28 Dec 2026, round 5), all on the client and none of it costing anything per monster:
## - by the brooks (FieldBrook) and the ponds: FROGS that sit on the bank, croak (the throat swells) and hop, and leap
##   into the water with a splash when a hero or a monster comes near; REEDS that sway with the wind; LILY PADS, a few
##   in flower; FISH that jump now and then, a ring where they leave the water and another where they fall back.
## - on open ground: RABBITS that nibble and bolt; DEER that graze at a distance and bound away; SPARROWS pecking in
##   small flocks that burst up and away.
## - over everything (the `over` copy, drawn above the figures): flocks crossing the sky with their shadows sliding
##   over the ground below, BATS fluttering at dusk and in the first of the night.
## Where each lives is a hash of its cell, so every client sees the same frog on the same bank. Each takes fright on
## its own, from a coarse grid of the heroes and monsters near it rebuilt a few times a second.

## Cells this many px across; each is looked at once and its animals kept (CACHE_MAX cells at most).
const CELL_PX: float = 64.0
const CACHE_MAX: int = 6000
## The fright grid's cells (px), how often it is rebuilt (s).
const THREAT_CELL_PX: float = 24.0
const THREAT_EVERY_S: float = 0.15
## Kinds.
const FROG: int = 0
const REEDS: int = 1
const PADS: int = 2
const FISH: int = 3
const RABBIT: int = 4
const DEER: int = 5
const SPARROWS: int = 6
## Which fields have which (0 THE FOOL'S ROAD .. 5 THE WORLD'S EDGE).
const FROG_FIELDS: Array[int] = [0, 1, 2, 4]
const RABBIT_FIELDS: Array[int] = [0, 1, 3, 4]
const DEER_FIELDS: Array[int] = [0, 1, 3, 4]
const SPARROW_FIELDS: Array[int] = [0, 1, 2, 3, 4]
## Fright: an animal takes fright at anyone this near (px); gone this long (s) before it comes back.
const SCARE_PX: Array[float] = [44.0, 0.0, 0.0, 0.0, 45.0, 90.0, 50.0]
const GONE_S: Array[float] = [16.0, 0.0, 0.0, 0.0, 12.0, 20.0, 16.0]
## How long the flight is drawn (s): the frog's leap and splash, the rabbit's bolt, the deer's bounds, the birds.
const FLEE_S: Array[float] = [1.0, 0.0, 0.0, 0.0, 1.6, 2.2, 2.0]
## Colours.
const FROG_COL := Color(0.36, 0.62, 0.2)
const FROG_DARK := Color(0.18, 0.34, 0.1)
const FROG_THROAT := Color(0.86, 0.9, 0.6)
const REED_COL := Color(0.42, 0.52, 0.22)
const REED_HEAD := Color(0.36, 0.22, 0.12)
const PAD_COL := Color(0.24, 0.5, 0.2)
const PAD_LIGHT := Color(0.38, 0.66, 0.3)
const FLOWER_COL := Color(0.98, 0.78, 0.86)
const FISH_COL := Color(0.78, 0.82, 0.86)
const SPLASH_COL := Color(0.85, 0.92, 1.0)
const RABBIT_COL := Color(0.55, 0.44, 0.32)
const HARE_COL := Color(0.9, 0.9, 0.92)
const DEER_COL := Color(0.62, 0.42, 0.24)
const DEER_DARK := Color(0.38, 0.25, 0.14)
const SPARROW_COL := Color(0.5, 0.38, 0.26)
const BIRD_COL := Color(0.1, 0.09, 0.11)
const BAT_COL := Color(0.08, 0.06, 0.09)
## A flock crosses the sky every this many s (by day), this many birds, at this pace (px a second); its shadow
## falls this far below it.
const FLOCK_EVERY_S: float = 14.0
const FLOCK_BIRDS: int = 7
const FLOCK_PX_S: float = 70.0
const SHADOW_DROP: float = 46.0
## Bats: this many over the view at dusk.
const BATS: int = 6
## The field map's colours (FieldMap.cells): deep water.
const MAP_WATER := Vector3i(22, 40, 62)

## True for the copy over the figures (flocks, bats).
var over: bool = false
var field: int = 0
var view: Rect2 = Rect2()
var hero: Vector2 = Vector2.ZERO
var ground_rgb: PackedByteArray = PackedByteArray()
## The figure rows of the frame (RealmBatch / HeroBatch, 16 floats each, x at 3 and y at 7).
var mons: PackedFloat32Array = PackedFloat32Array()
var heroes: PackedFloat32Array = PackedFloat32Array()
## The weather's wind (0..1), the dark (0..1) and where in the day it is (FieldSky).
var wind: float = 0.0
var dark: float = 0.0
var day_u: float = 0.5
## Animals drawn in the last frame (tests, the debug line).
var drawn: int = 0
## For the sounds (FieldNature, round 6): frogs that began a croak on screen, and animals that went into the water
## (a frog's leap, a fish falling back), since the caller last took them (`take_sounds`).
var croaks: PackedVector2Array = PackedVector2Array()
var plops: PackedVector2Array = PackedVector2Array()
## When the last frame was drawn (a croak or a fish's fall that came between two frames is heard once).
var _drawn_at: float = -1.0

var _cells: Dictionary = {}
var _cells_field: int = -1
var _threat: Dictionary = {}
var _threat_t: float = -100.0
## Each animal that took fright: id -> [when (s), the way it fled].
var _fled: Dictionary = {}


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## The animals of one cell: [kind, x, y, seed, extra] rows (extra: for a frog the way to the water, else zero).
func _cell(cx: int, cy: int) -> Array:
	var key: int = cx * 100003 + cy
	if _cells.has(key):
		return _cells[key]
	var out: Array = []
	var h: int = FieldLife.cell_hash(cx, cy, field * 31 + 5)
	var p := Vector2((cx + 0.15 + 0.7 * float((h >> 4) & 255) / 255.0) * CELL_PX, (cy + 0.15 + 0.7 * float((h >> 12) & 255) / 255.0) * CELL_PX)
	var pr: Vector3 = FieldBrook.probe(field, p)
	var r: int = (h >> 20) & 1023
	if pr.x < pr.y + 40.0:
		# A brook runs through the cell: its middle and its bank on this side, found along the slope from `p`.
		var fl: Vector2 = FieldBrook.flow(field, p)
		var to_water: Vector2 = Vector2(fl.y, -fl.x) * -pr.z
		var mid: Vector2 = p + to_water * pr.x
		var bank: Vector2 = p + to_water * (pr.x - pr.y - 3.0)
		if pr.y >= 9.0 and r % 3 == 0 and field != 3:
			var pad: Vector2 = mid + Vector2(-to_water.y, to_water.x) * (float(r % 9) - 4.0) - to_water * (pr.y - 6.0) * 0.6
			out.append([PADS, pad.x, pad.y, h, Vector2.ZERO])
		if r % 4 == 1:
			out.append([FISH, mid.x, mid.y, h, Vector2.ZERO])
		if r % 2 == 0:
			out.append([REEDS, bank.x - to_water.x * 3.0, bank.y - to_water.y * 3.0, h, Vector2.ZERO])
		if r % 3 != 2 and FROG_FIELDS.has(field):
			out.append([FROG, bank.x + fl.x * 10.0, bank.y + fl.y * 10.0, h ^ 77, to_water])
	elif _map_is(p, MAP_WATER):
		if r % 3 == 0:
			out.append([PADS, p.x, p.y, h, Vector2.ZERO])
		if r % 5 == 1:
			out.append([FISH, p.x, p.y, h, Vector2.ZERO])
	else:
		var shore: Vector2 = _pond_dir(p)
		if shore != Vector2.ZERO:
			if FROG_FIELDS.has(field) and r % 2 == 0:
				out.append([FROG, p.x, p.y, h ^ 91, shore])
			out.append([REEDS, p.x + shore.x * 6.0, p.y + shore.y * 6.0, h, Vector2.ZERO])
		elif FieldLife.open_ground(ground_rgb, p):
			if RABBIT_FIELDS.has(field) and r % 6 == 0:
				out.append([RABBIT, p.x, p.y, h, Vector2.ZERO])
			elif DEER_FIELDS.has(field) and r % 17 == 3:
				out.append([DEER, p.x, p.y, h, Vector2.ZERO])
			elif SPARROW_FIELDS.has(field) and r % 9 == 4:
				out.append([SPARROWS, p.x, p.y, h, Vector2.ZERO])
	if _cells.size() > CACHE_MAX:
		_cells.clear()
	_cells[key] = out
	return out


## Whether the field map shows `col` at `p`.
func _map_is(p: Vector2, col: Vector3i) -> bool:
	if ground_rgb.size() != 512 * 512 * 3:
		return false
	var cx: int = clampi(int(p.x / FieldMap.FIELD_PX * 512.0), 0, 511)
	var cy: int = clampi(int(p.y / FieldMap.FIELD_PX * 512.0), 0, 511)
	var o: int = (cy * 512 + cx) * 3
	return Vector3i(ground_rgb[o], ground_rgb[o + 1], ground_rgb[o + 2]) == col


## The way to a pond's water from a dry `p` beside it (zero if none is near).
func _pond_dir(p: Vector2) -> Vector2:
	for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		if _map_is(p + d * 24.0, MAP_WATER):
			return d
	return Vector2.ZERO


## The fright grid: every hero and monster near the view, by cell.
func _build_threats(now: float) -> void:
	if now - _threat_t < THREAT_EVERY_S:
		return
	_threat_t = now
	_threat.clear()
	var grown: Rect2 = view.grow(160.0)
	for rows: PackedFloat32Array in [mons, heroes]:
		var n: int = rows.size() / 16
		for i in n:
			var q := Vector2(rows[i * 16 + 3], rows[i * 16 + 7])
			if grown.has_point(q):
				_threat[Vector2i(floori(q.x / THREAT_CELL_PX), floori(q.y / THREAT_CELL_PX))] = q
	_threat[Vector2i(floori(hero.x / THREAT_CELL_PX), floori(hero.y / THREAT_CELL_PX))] = hero


## The nearest threat within `r` of `p` (or INF far: Vector2.INF).
func _threat_near(p: Vector2, r: float) -> Vector2:
	var c := Vector2i(floori(p.x / THREAT_CELL_PX), floori(p.y / THREAT_CELL_PX))
	var k: int = ceili(r / THREAT_CELL_PX)
	var best := Vector2.INF
	var bd: float = r
	for dy in range(-k, k + 1):
		for dx in range(-k, k + 1):
			var q: Variant = _threat.get(c + Vector2i(dx, dy))
			if q == null:
				continue
			var d: float = (q as Vector2).distance_to(p)
			if d < bd:
				bd = d
				best = q
	return best


## When this animal fled and which way (or null), forgetting one that has come back; frightens it now if a threat
## is near.
func _fright(id: int, kind: int, p: Vector2, now: float, away_hint: Vector2) -> Array:
	var f: Variant = _fled.get(id)
	if f != null:
		if now - float((f as Array)[0]) <= GONE_S[kind]:
			return f
		_fled.erase(id)
	var q: Vector2 = _threat_near(p, SCARE_PX[kind])
	if q == Vector2.INF:
		return []
	var away: Vector2 = away_hint if away_hint != Vector2.ZERO else (p - q).normalized()
	if away == Vector2.ZERO:
		away = Vector2.RIGHT
	var rec: Array = [now, away]
	_fled[id] = rec
	return rec


func _draw() -> void:
	drawn = 0
	var now: float = _now()
	if field != _cells_field:
		_cells.clear()
		_fled.clear()
		_cells_field = field
	if over:
		_draw_sky(now)
		return
	_build_threats(now)
	if _drawn_at < 0.0 or now - _drawn_at > 0.5:
		_drawn_at = now
	var x0: int = floori((view.position.x - 24.0) / CELL_PX)
	var y0: int = floori((view.position.y - 24.0) / CELL_PX)
	var x1: int = floori((view.end.x + 24.0) / CELL_PX)
	var y1: int = floori((view.end.y + 24.0) / CELL_PX)
	if (x1 - x0) * (y1 - y0) > 900:
		return
	# Water and reeds first, then what stands on the ground, deepest first (rows run north to south).
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			for a: Array in _cell(cx, cy):
				var kind: int = a[0]
				var p := Vector2(a[1], a[2])
				var s: int = a[3]
				match kind:
					PADS:
						_pads(p, s, now)
					FISH:
						_fish(p, s, now)
					REEDS:
						_reeds(p, s, now)
					FROG:
						_frog(p, s, now, a[4])
					RABBIT:
						_rabbit(p, s, now)
					DEER:
						_deer(p, s, now)
					SPARROWS:
						_sparrows(p, s, now)
				drawn += 1
	_drawn_at = now
	# A frame's sounds stay at most a few (a field of frogs on screen is a chorus, not a wall).
	if croaks.size() > 24:
		croaks = croaks.slice(croaks.size() - 24)


## The deer within `r` px of `at` that are not running from someone (the corner map's dots, round 6). Cells not
## looked at yet are worked out at most `budget` a call, so walking into new ground costs no hitch; nothing before the
## terrain came (a cell read without it would never hold deer).
func deer_near(at: Vector2, r: float, budget: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if ground_rgb.size() != 512 * 512 * 3 or not DEER_FIELDS.has(field) or field != _cells_field:
		return out
	var now: float = _now()
	var x0: int = floori((at.x - r) / CELL_PX)
	var x1: int = floori((at.x + r) / CELL_PX)
	var y0: int = floori((at.y - r) / CELL_PX)
	var y1: int = floori((at.y + r) / CELL_PX)
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			if not _cells.has(cx * 100003 + cy):
				if budget <= 0:
					continue
				budget -= 1
			for a: Array in _cell(cx, cy):
				if int(a[0]) != DEER:
					continue
				var p := Vector2(a[1], a[2])
				var f: Variant = _fled.get(int(a[3]) * 7 + DEER)
				if p.distance_to(at) <= r and (f == null or now - float((f as Array)[0]) > GONE_S[DEER]):
					out.append(p)
	return out


## Hands the sounds since the last call to the caller and forgets them: [croaks, plops].
func take_sounds() -> Array:
	var out: Array = [croaks, plops]
	croaks = PackedVector2Array()
	plops = PackedVector2Array()
	return out


## True when the repeating clock `u` (fmod of now) passed `mark` since the last frame drawn.
func _crossed(u: float, mark: float, now: float) -> bool:
	var gap: float = now - _drawn_at
	return gap > 0.0 and u >= mark and u - mark < gap


## A ring on the water that opens and fades over 0.6 s from `t0` (nothing before or after).
func _splash(p: Vector2, age: float, big: float) -> void:
	if age < 0.0 or age > 0.6:
		return
	var k: float = age / 0.6
	var col := Color(SPLASH_COL, 0.9 * (1.0 - k))
	var r: float = (2.0 + k * 7.0) * big
	draw_arc(p, r, 0.0, TAU, 14, col, 1.0)
	if k < 0.4:
		for i in 4:
			var a: float = i * TAU / 4.0 + 0.6
			draw_rect(Rect2(p + Vector2(cos(a), sin(a) * 0.6) * r * 0.6 + Vector2(0, -k * 8.0), Vector2(1, 1)), col)


func _pads(p: Vector2, s: int, now: float) -> void:
	var n: int = 2 + s % 3
	for i in n:
		var hs: int = FieldLife.cell_hash(s, i, 3)
		var q: Vector2 = (p + Vector2(float(hs % 15) - 7.0, float((hs >> 4) % 9) - 4.0) + Vector2(0, sin(now * 1.1 + i) * 0.5)).round()
		draw_rect(Rect2(q + Vector2(-3, -1), Vector2(6, 3)), PAD_COL)
		draw_rect(Rect2(q + Vector2(-2, -2), Vector2(4, 1)), PAD_COL)
		draw_rect(Rect2(q + Vector2(-2, -1), Vector2(2, 1)), PAD_LIGHT)
		# The notch.
		draw_rect(Rect2(q + Vector2(1, -1), Vector2(1, 1)), Color(PAD_COL.darkened(0.5)))
		if (hs >> 9) % 4 == 0:
			draw_rect(Rect2(q + Vector2(-1, -3), Vector2(2, 2)), FLOWER_COL)
			draw_rect(Rect2(q + Vector2(0, -3), Vector2(1, 1)), Color(1, 0.95, 0.5))


func _fish(p: Vector2, s: int, now: float) -> void:
	var every: float = 6.0 + float(s % 5)
	var u: float = fmod(now + float(s % 97) * 0.37, every)
	var dir: float = 1.0 if (s >> 3) & 1 == 0 else -1.0
	var jump: float = 0.7
	if u < jump:
		var k: float = u / jump
		var q: Vector2 = p + Vector2(dir * (k - 0.5) * 14.0, -sin(k * PI) * 10.0)
		var tilt: float = cos(k * PI)
		draw_rect(Rect2(q + Vector2(-2, -1 - tilt), Vector2(4, 2)), FISH_COL)
		draw_rect(Rect2(q + Vector2(-2.0 - 2.0 * dir, -1 - tilt * 2.0), Vector2(2, 2)), FISH_COL.darkened(0.3))
		draw_rect(Rect2(q + Vector2(1.0 * dir, -1 - tilt), Vector2(1, 1)), Color(1, 1, 1))
	_splash(p + Vector2(-dir * 7.0, 0), u, 0.8)
	_splash(p + Vector2(dir * 7.0, 0), u - jump, 1.0)
	if _crossed(u, jump, now):
		plops.append(p + Vector2(dir * 7.0, 0))


func _reeds(p: Vector2, s: int, now: float) -> void:
	var n: int = 4 + s % 4
	var gust: float = 0.4 + wind * 1.6
	# Dry straw in the peaks' snow, green elsewhere.
	var stem: Color = Color(0.7, 0.62, 0.42) if field == 3 else REED_COL
	for i in n:
		var hs: int = FieldLife.cell_hash(s, i, 11)
		var base: Vector2 = (p + Vector2(float(hs % 11) - 5.0, float((hs >> 4) % 5) - 2.0)).round()
		var tall: float = 7.0 + float((hs >> 8) % 6)
		var lean: float = sin(now * (1.6 + wind) + base.x * 0.2) * gust + wind * 1.5
		var top: Vector2 = base + Vector2(lean, -tall)
		draw_line(base, top, stem, 1.0)
		draw_line(base, base + Vector2(lean * 0.5 + (1.5 if i % 2 == 0 else -1.5), -tall * 0.55), stem.darkened(0.2), 1.0)
		if (hs >> 12) % 2 == 0:
			draw_rect(Rect2(top + Vector2(-0.5, 0), Vector2(2, 3)), REED_HEAD)


func _frog(p: Vector2, s: int, now: float, to_water: Vector2) -> void:
	var id: int = s * 7 + FROG
	var f: Array = _fright(id, FROG, p, now, to_water)
	var q: Vector2 = p.round()
	if not f.is_empty():
		var age: float = now - float(f[0])
		var leap: float = 0.4
		var dest: Vector2 = p + (f[1] as Vector2) * 14.0
		if _crossed(age, leap, now):
			plops.append(dest)
		if age < leap:
			var k: float = age / leap
			q = (p.lerp(dest, k) + Vector2(0, -sin(k * PI) * 8.0)).round()
			_frog_body(q, (f[1] as Vector2).x < 0.0, 0.0, true)
		_splash(dest, age - leap, 1.0)
		return
	# Sits; every few s the throat swells twice (a croak); now and then a small hop and back.
	var croak_every: float = 4.0 + float(s % 4)
	var cu: float = fmod(now + float(s % 61) * 0.21, croak_every)
	var sac: float = maxf(sin(cu / 0.5 * PI), 0.0) if cu < 1.0 else 0.0
	if _crossed(cu, 0.0, now):
		croaks.append(q)
	var hop_every: float = 9.0 + float(s % 5)
	var hu: float = fmod(now + float(s % 43) * 0.3, hop_every)
	if hu < 0.3:
		q += Vector2(0, -roundf(sin(hu / 0.3 * PI) * 4.0))
	_frog_body(q, to_water.x < 0.0, sac, false)


## A frog at `q` (its feet), facing left or right; `sac` how swollen its throat is (0..1); `leaping` legs out.
func _frog_body(q: Vector2, left: bool, sac: float, leaping: bool) -> void:
	var d: float = -1.0 if left else 1.0
	# Haunches, body, head with two eyes on top; the throat under the chin swells pale when it croaks.
	draw_rect(Rect2(q + Vector2(-3, -3), Vector2(6, 3)), FROG_COL)
	draw_rect(Rect2(q + Vector2(-3, -4), Vector2(4, 1)), FROG_COL)
	draw_rect(Rect2(q + Vector2(-1, -3), Vector2(2, 1)), FROG_DARK)
	var head: Vector2 = q + Vector2(2.0 * d - 1.0, -5)
	draw_rect(Rect2(head + Vector2(-1, 1), Vector2(4, 2)), FROG_COL)
	draw_rect(Rect2(head + Vector2(-1, 0), Vector2(1, 1)), Color(0.95, 0.9, 0.4))
	draw_rect(Rect2(head + Vector2(2, 0), Vector2(1, 1)), Color(0.95, 0.9, 0.4))
	if sac > 0.05:
		var w: float = 2.0 + roundf(sac * 2.0)
		draw_rect(Rect2(head + Vector2(1.0 - w * 0.5 + d, 3), Vector2(w, 1.0 + roundf(sac))), FROG_THROAT)
	if leaping:
		draw_line(q + Vector2(-3.0 * d, -2), q + Vector2(-7.0 * d, 0), FROG_DARK, 1.0)
	else:
		draw_rect(Rect2(q + Vector2(-4, -1), Vector2(2, 1)), FROG_DARK)
		draw_rect(Rect2(q + Vector2(2, -1), Vector2(2, 1)), FROG_DARK)


func _rabbit(p: Vector2, s: int, now: float) -> void:
	var id: int = s * 7 + RABBIT
	var f: Array = _fright(id, RABBIT, p, now, Vector2.ZERO)
	var col: Color = HARE_COL if field == 3 else RABBIT_COL
	var q: Vector2 = p
	var left: bool = (s >> 5) & 1 == 1
	var hop: float = 0.0
	var alpha: float = 1.0
	if not f.is_empty():
		var age: float = now - float(f[0])
		if age > FLEE_S[RABBIT]:
			return
		var away: Vector2 = f[1]
		# Bolting: quick bounds away, zigzagging a little, gone over the last of it.
		q = p + away * age * 75.0 + Vector2(-away.y, away.x) * sin(age * 9.0) * 4.0
		hop = absf(sin(age * 14.0)) * 4.0
		left = away.x < 0.0
		alpha = clampf((FLEE_S[RABBIT] - age) / 0.4, 0.0, 1.0)
	else:
		var hu: float = fmod(now + float(s % 71) * 0.27, 7.0 + float(s % 4))
		if hu < 0.5:
			q += Vector2((-1.0 if left else 1.0) * hu * 8.0, 0)
			hop = sin(hu / 0.5 * PI) * 3.0
	q = q.round()
	var d: float = -1.0 if left else 1.0
	var c := Color(col, alpha)
	draw_rect(Rect2(q + Vector2(-3, -4 - hop), Vector2(6, 4)), c)
	draw_rect(Rect2(q + Vector2(2.0 * d - 1.0, -6 - hop), Vector2(3, 3)), c)
	# Ears up (twitching), a white tail behind, a dark eye.
	var twitch: float = 1.0 if fmod(now * 1.7 + s, 3.0) < 0.15 else 0.0
	draw_rect(Rect2(q + Vector2(2.0 * d - 0.5, -9 - hop + twitch), Vector2(1, 3)), c)
	draw_rect(Rect2(q + Vector2(2.0 * d + 0.5 + d, -9 - hop), Vector2(1, 3)), c.darkened(0.15))
	draw_rect(Rect2(q + Vector2(-4.0 * d - 0.5 * (1.0 + d), -4 - hop), Vector2(2, 2)), Color(1, 1, 1, alpha))
	draw_rect(Rect2(q + Vector2(2.0 * d + (1.0 if d > 0 else -1.0), -5 - hop), Vector2(1, 1)), Color(0.05, 0.04, 0.04, alpha))


func _deer(p: Vector2, s: int, now: float) -> void:
	var id: int = s * 7 + DEER
	var f: Array = _fright(id, DEER, p, now, Vector2.ZERO)
	var q: Vector2 = p
	var left: bool = (s >> 6) & 1 == 1
	var lift: float = 0.0
	var alpha: float = 1.0
	var running: bool = false
	var head_down: bool = fmod(now + float(s % 37), 9.0) < 5.5
	if not f.is_empty():
		var age: float = now - float(f[0])
		if age > FLEE_S[DEER]:
			return
		var away: Vector2 = f[1]
		q = p + away * age * 95.0
		lift = absf(sin(age * 7.0)) * 6.0
		left = away.x < 0.0
		alpha = clampf((FLEE_S[DEER] - age) / 0.5, 0.0, 1.0)
		running = true
		head_down = false
	q = q.round()
	var d: float = -1.0 if left else 1.0
	var c := Color(DEER_COL, alpha)
	var dk := Color(DEER_DARK, alpha)
	# Legs (stretched out when it bounds), body with a pale belly and rump, neck and head up or grazing.
	var legs: float = 5.0
	for lx: float in [-5.0, -3.0, 3.0, 5.0]:
		var spread: float = (lx * 0.4 * d) if running else 0.0
		draw_line(q + Vector2(lx, -legs - lift), q + Vector2(lx + spread, -lift), dk, 1.0)
	draw_rect(Rect2(q + Vector2(-7, -10 - lift), Vector2(14, 5)), c)
	draw_rect(Rect2(q + Vector2(-6, -6 - lift), Vector2(11, 1)), Color(0.85, 0.75, 0.6, alpha))
	draw_rect(Rect2(q + Vector2(-7.0 * d - (1.0 if d > 0 else 0.0), -10 - lift), Vector2(2, 3)), Color(0.95, 0.92, 0.85, alpha))
	var neck: Vector2 = q + Vector2(6.0 * d, -10 - lift)
	if head_down:
		draw_line(neck, neck + Vector2(3.0 * d, 7), c, 2.0)
		draw_rect(Rect2(neck + Vector2(3.0 * d - 1.5, 6), Vector2(3, 3)), c)
	else:
		draw_line(neck, neck + Vector2(2.0 * d, -6), c, 2.0)
		draw_rect(Rect2(neck + Vector2(2.0 * d - 1.0, -9), Vector2(4, 3)), c)
		draw_rect(Rect2(neck + Vector2(2.0 * d + 1.5 * d, -8), Vector2(1, 1)), Color(0.05, 0.04, 0.04, alpha))
		if (s >> 8) % 2 == 0:
			draw_line(neck + Vector2(2.0 * d, -9), neck + Vector2(0.0, -14), dk, 1.0)
			draw_line(neck + Vector2(2.0 * d, -9), neck + Vector2(4.0 * d, -14), dk, 1.0)
			draw_line(neck + Vector2(1.0 * d, -12), neck + Vector2(-1.0 * d, -13), dk, 1.0)


func _sparrows(p: Vector2, s: int, now: float) -> void:
	var id: int = s * 7 + SPARROWS
	var f: Array = _fright(id, SPARROWS, p, now, Vector2.ZERO)
	var n: int = 4 + s % 4
	for k in n:
		var hs: int = FieldLife.cell_hash(s, k, 19)
		var home: Vector2 = p + Vector2(float(hs % 25) - 12.0, float((hs >> 5) % 13) - 6.0)
		if not f.is_empty():
			var age: float = now - float(f[0])
			if age > FLEE_S[SPARROWS]:
				continue
			var away: Vector2 = ((f[1] as Vector2) + Vector2(float((hs >> 3) % 7) - 3.0, float((hs >> 7) % 7) - 3.0) * 0.08).normalized()
			var k2: float = age / FLEE_S[SPARROWS]
			var fp: Vector2 = home + away * (k2 * 130.0 + k2 * k2 * 90.0) + Vector2(0, -k2 * 60.0)
			var beat: float = sin(now * 30.0 + hs) * 2.0
			var a: float = 1.0 - maxf(k2 - 0.7, 0.0) / 0.3
			var col := Color(SPARROW_COL, a)
			draw_line(fp + Vector2(-4, beat), fp, col, 1.0)
			draw_line(fp, fp + Vector2(4, beat), col, 1.0)
			draw_rect(Rect2(fp + Vector2(-1, -1), Vector2(2, 2)), col)
			continue
		var bob: float = 1.0 if fmod(now * 2.1 + float(hs % 97) * 0.1, 1.0) < 0.2 else 0.0
		var hop: float = -1.0 if fmod(now * 0.6 + float(hs % 53) * 0.1, 1.0) < 0.06 else 0.0
		var q: Vector2 = (home + Vector2(0, hop)).round()
		var d: float = -1.0 if (hs >> 9) & 1 == 1 else 1.0
		draw_rect(Rect2(q + Vector2(-2, -3), Vector2(4, 3)), SPARROW_COL)
		draw_rect(Rect2(q + Vector2(-1, -3), Vector2(2, 1)), SPARROW_COL.lightened(0.25))
		draw_rect(Rect2(q + Vector2(2.0 * d - 0.5 * (1.0 - d) , -4 + bob), Vector2(2, 2)), SPARROW_COL.darkened(0.2))
		draw_rect(Rect2(q + Vector2(-3.0 * d - (0.0 if d > 0 else 1.0), -3), Vector2(1, 1)), SPARROW_COL.darkened(0.4))


## The sky over the figures: a flock crossing by day with its shadow on the ground, bats at dusk.
func _draw_sky(now: float) -> void:
	if dark < 0.6 and field != 5:
		var n: int = floori(now / FLOCK_EVERY_S)
		var into: float = now - float(n) * FLOCK_EVERY_S
		var h: int = FieldLife.cell_hash(n, field, 29)
		# The flock flies across the view along a line through it, from one side to the other.
		var ang: float = float(h % 628) / 100.0
		var dir := Vector2(cos(ang), sin(ang) * 0.6).normalized()
		var span: float = view.size.length() + 200.0
		var travel: float = into * FLOCK_PX_S
		if travel < span:
			var mid: Vector2 = view.get_center() + Vector2(-dir.y, dir.x) * (float((h >> 10) % 160) - 80.0)
			var lead: Vector2 = mid - dir * span * 0.5 + dir * travel
			for b in FLOCK_BIRDS:
				# A loose V behind the leader.
				var side: float = -1.0 if b % 2 == 0 else 1.0
				var rank: float = float((b + 1) / 2)
				var bp: Vector2 = lead - dir * rank * 9.0 + Vector2(-dir.y, dir.x) * side * rank * 7.0
				bp += Vector2(0, sin(now * 2.0 + b) * 1.5)
				var beat: float = sin(now * 12.0 + b * 1.3) * 2.5
				draw_line(bp + Vector2(0, SHADOW_DROP) + Vector2(-4, 0), bp + Vector2(0, SHADOW_DROP) + Vector2(4, 0), Color(0, 0, 0, 0.22), 2.0)
				draw_line(bp + Vector2(-5, beat), bp, BIRD_COL, 1.0)
				draw_line(bp, bp + Vector2(5, beat), BIRD_COL, 1.0)
				draw_rect(Rect2(bp + Vector2(-1, -1), Vector2(2, 2)), BIRD_COL)
				drawn += 1
	# Bats from dusk into the first of the night.
	var bat_k: float = clampf(1.0 - absf(day_u - FieldSky.NIGHT_FROM) / 0.07, 0.0, 1.0)
	if bat_k > 0.0:
		var c: Vector2 = view.get_center()
		var nb: int = ceili(BATS * bat_k)
		for i in nb:
			var hs: int = FieldLife.cell_hash(i, field, 31)
			var r: float = 60.0 + float(hs % 90)
			var sp: float = 0.6 + float((hs >> 6) % 50) / 50.0
			var bp: Vector2 = c + Vector2(cos(now * sp + hs) * r, sin(now * sp * 1.7 + hs) * r * 0.5)
			bp += Vector2(sin(now * 9.0 + i) * 4.0, cos(now * 11.0 + i * 2.0) * 3.0)
			bp = bp.round()
			var flap: float = 2.0 if fmod(now * 14.0 + i, 1.0) < 0.5 else -1.0
			draw_line(bp + Vector2(-4, flap), bp + Vector2(-1, 0), BAT_COL, 1.0)
			draw_line(bp + Vector2(1, 0), bp + Vector2(4, flap), BAT_COL, 1.0)
			draw_rect(Rect2(bp + Vector2(-1, -1), Vector2(2, 2)), BAT_COL)
			drawn += 1


## The live edit loop (dev/hot_reload.gd): new rules, so every cell is looked at again.
func _hot_reloaded() -> void:
	_cells.clear()
	_fled.clear()
