class_name FieldLife
extends RefCounted
## Small signs of life in the field (28 Dec 2026, round 4), drawn by FieldWorld, FieldFx and RealmLayer, all on the
## client and none costing anything per monster:
## - CROWS on open ground in the fields that have them, a few pecking together: they scatter, flapping up and away,
##   when she comes near, and come back a while after (where they sit is a hash of the ground, so every client sees
##   the same flock).
## - A PENNANT on every waystone that streams and snaps in the wind.
## - BREATHING: standing still, her chest rises and falls (a slow stretch of her picture from her feet).
## - COINS THAT FLY HOME: banking at a waystone, her coin leaps from her in an arc into the stone.
## - ECHOES OF THE FALLEN: over a gravestone a pale shape of the hero who fell there kneels, fades and comes back.

## Crows: the ground is cut in cells this many field px across; one cell in CROW_ONE_IN holds a flock of 2 to 4.
const CROW_CELL_PX: float = 200.0
const CROW_ONE_IN: int = 2
## The fields with crows (0 THE FOOL'S ROAD .. 5 THE WORLD'S EDGE): the road, the wood, the edge.
const CROW_FIELDS: Array[int] = [0, 1, 5]
## She scatters a flock coming this near (px); it is gone this long (s), flying this many s of it.
const CROW_SCARE_PX: float = 70.0
const CROW_GONE_S: float = 24.0
const CROW_FLY_S: float = 2.2
const CROW_COL := Color(0.07, 0.06, 0.08)
const CROW_EYE := Color(0.75, 0.7, 0.55)
## The sheen on a crow's folded wing, so a black bird still reads on dark ground.
const CROW_SHEEN := Color(0.3, 0.32, 0.42)
## Breathing: a breath this many s, her picture stretched up to this share (6%: about a pixel on her 15 px, round 5;
## the first 2.2% was too small to see at the game's zoom).
const BREATH_S: float = 3.2
const BREATH_K: float = 0.06
## Coins home: one coin for each COIN_PER coin banked, at least COIN_MIN and at most COIN_MAX; each flies this long
## (s), the last leaving COIN_SPREAD_S after the first.
const COIN_PER: int = 40
const COIN_MIN: int = 3
const COIN_MAX: int = 20
const COIN_FLY_S: float = 0.9
const COIN_SPREAD_S: float = 0.45
const COIN_COL := Color(1.0, 0.82, 0.3)
## FieldFx's item kind for a coin flying home (25 is FieldFlourish.IT_SOUL).
const IT_COIN_HOME: int = 26
## Echoes: one fades in and out over ECHO_S, resting ECHO_REST_S between; this pale.
const ECHO_S: float = 4.5
const ECHO_REST_S: float = 3.0
const ECHO_COL := Color(0.72, 0.82, 1.0)
## The pennant: its pole's height and the cloth's length (px), and its colour.
const PENNANT_POLE: float = 62.0
const PENNANT_LEN: float = 30.0
const PENNANT_COL := Color(0.55, 0.1, 0.1)
## The pole stands this far right of the stone's foot (beside its plinth).
const PENNANT_DX: float = 44.0


## A whole-number hash of a cell, the same on every client.
static func cell_hash(cx: int, cy: int, salt: int) -> int:
	var h: int = (cx * 73856093) ^ (cy * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16))


## Open ground for a bird at `p` (field px): the field map's picture (`FieldMap.cells`, 512 x 512 RGB8) says it is
## not rock, water nor the quiet ground. No picture: nowhere.
static func open_ground(rgb: PackedByteArray, p: Vector2) -> bool:
	if rgb.size() != 512 * 512 * 3:
		return false
	var cx: int = clampi(int(p.x / FieldMap.FIELD_PX * 512.0), 0, 511)
	var cy: int = clampi(int(p.y / FieldMap.FIELD_PX * 512.0), 0, 511)
	var o: int = (cy * 512 + cx) * 3
	var c := Vector3i(rgb[o], rgb[o + 1], rgb[o + 2])
	return c != Vector3i(26, 24, 30) and c != Vector3i(22, 40, 62) and c != Vector3i(120, 140, 118) and c != Vector3i(74, 118, 80)


## The flocks in `view` of `field`: [centre, how many, its cell's key] each.
static func flocks(field: int, view: Rect2, rgb: PackedByteArray) -> Array:
	var out: Array = []
	if not CROW_FIELDS.has(field):
		return out
	var x0: int = floori(view.position.x / CROW_CELL_PX) - 1
	var y0: int = floori(view.position.y / CROW_CELL_PX) - 1
	var x1: int = floori(view.end.x / CROW_CELL_PX) + 1
	var y1: int = floori(view.end.y / CROW_CELL_PX) + 1
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var h: int = cell_hash(cx, cy, field)
			if h % CROW_ONE_IN != 0:
				continue
			var p := Vector2((cx + 0.2 + 0.6 * float((h >> 4) & 255) / 255.0) * CROW_CELL_PX, (cy + 0.2 + 0.6 * float((h >> 12) & 255) / 255.0) * CROW_CELL_PX)
			if not open_ground(rgb, p):
				continue
			out.append([p, 3 + (h >> 20) % 4, cx * 100003 + cy])
	return out


## The flocks she comes near take flight now (`gone[key]` = now); one back from its time away forgets it.
static func scare(here: Array, her: Vector2, gone: Dictionary, now: float) -> void:
	for f in here:
		var key: int = f[2]
		var t0: float = float(gone.get(key, -1000.0))
		if now - t0 <= CROW_GONE_S:
			continue
		if (f[0] as Vector2).distance_to(her) < CROW_SCARE_PX:
			gone[key] = now
		else:
			gone.erase(key)


## Crows: each flock pecks round its spot; one she comes near (`gone` keeps when each was scattered, s) flies up
## and away from her and is gone a while. Returns nothing; `gone` is updated.
static func draw_crows(ci: CanvasItem, field: int, view: Rect2, rgb: PackedByteArray, her: Vector2, gone: Dictionary, now: float, w: float) -> void:
	var here: Array = flocks(field, view, rgb)
	scare(here, her, gone, now)
	for f in here:
		var c: Vector2 = f[0]
		var key: int = f[2]
		var t0: float = float(gone.get(key, -1000.0))
		for k in int(f[1]):
			var seed: int = cell_hash(key, k, 7)
			var home: Vector2 = c + Vector2(float(seed % 37) - 18.0, float((seed >> 5) % 21) - 10.0)
			var flip: bool = (seed >> 9) & 1 == 1
			var since: float = now - t0
			if since <= CROW_GONE_S:
				if since > CROW_FLY_S:
					continue
				# Away from her, climbing, each its own way; the wings beat fast.
				var away: Vector2 = (home - her).normalized().rotated((float((seed >> 3) % 7) - 3.0) * 0.12)
				var k2: float = since / CROW_FLY_S
				var p: Vector2 = home + away * (k2 * 160.0 + k2 * k2 * 120.0) + Vector2(0, -k2 * 70.0)
				var beat: float = sin(now * 26.0 + seed) * 3.0
				var a: float = 1.0 - maxf(k2 - 0.7, 0.0) / 0.3
				var col := Color(CROW_COL, a)
				ci.draw_polyline(PackedVector2Array([p + Vector2(-7, beat * 1.6), p + Vector2(-3, beat * 0.3), p + Vector2(-1, 0), p + Vector2(1, 0), p + Vector2(3, beat * 0.3), p + Vector2(7, beat * 1.6)]), col, 1.6 * w + 0.8)
				ci.draw_rect(Rect2(p + Vector2(-1.5, -1.5), Vector2(3, 3)), col)
				continue
			# Pecking: the head dips now and then, and a crow hops a step.
			var bob: float = 1.0 if fmod(now * 1.3 + float(seed % 97) * 0.1, 1.0) < 0.18 else 0.0
			var hop: float = -1.0 if fmod(now * 0.4 + float(seed % 53) * 0.1, 1.0) < 0.05 else 0.0
			var p2: Vector2 = (home + Vector2(0, hop)).round()
			var dir: float = -1.0 if flip else 1.0
			# A body, a folded wing's sheen, the tail behind, legs; the head in front dips as it pecks, its beak past it.
			ci.draw_rect(Rect2(p2 + Vector2(-3, -5), Vector2(7, 4)), CROW_COL)
			ci.draw_rect(Rect2(p2 + Vector2(-2 - dir, -5), Vector2(4, 1)), CROW_SHEEN)
			ci.draw_rect(Rect2(p2 + Vector2(-4.0 * dir - 1.0, -4), Vector2(2, 2)), CROW_COL)
			var head: Vector2 = p2 + Vector2(3.0 * dir - 1.5, -7 + bob * 2.0)
			ci.draw_rect(Rect2(head, Vector2(3, 3)), CROW_COL)
			ci.draw_rect(Rect2(head + Vector2(3.0 if dir > 0 else -1.0, 1 + bob), Vector2(1, 1)), Color(0.2, 0.18, 0.15))
			ci.draw_rect(Rect2(head + Vector2(1.0 + 0.5 * dir, 0), Vector2(1, 1)), CROW_EYE.darkened(0.3))
			ci.draw_rect(Rect2(p2 + Vector2(-1, -1), Vector2(1, 1)), CROW_COL)
			ci.draw_rect(Rect2(p2 + Vector2(1, -1), Vector2(1, 1)), CROW_COL)


## A waystone's pennant: a thin pole beside the stone at `base` (its foot), the cloth streaming from its top and
## rippling, snapping now and then in a gust. `k` the stone (each its own beat).
static func draw_pennant(ci: CanvasItem, base: Vector2, wall: float, k: int, w: float) -> void:
	var foot: Vector2 = base + Vector2(PENNANT_DX, -2)
	var top: Vector2 = foot + Vector2(0, -PENNANT_POLE)
	ci.draw_line(foot, top, Color(0.24, 0.2, 0.16), 1.4 * w + 0.4)
	var gust: float = 0.6 + 0.4 * sin(wall * 0.7 + k * 1.7) + 0.25 * maxf(sin(wall * 2.3 + k), 0.0)
	var top_row := PackedVector2Array()
	var low_row := PackedVector2Array()
	var n: int = 6
	for i in n + 1:
		var u: float = float(i) / float(n)
		var wave: float = sin(wall * 6.0 + k - u * 5.0) * 3.2 * u * gust
		var x: float = u * PENNANT_LEN * (0.75 + 0.25 * gust)
		var h: float = 10.0 * (1.0 - u * 0.7)
		top_row.append(top + Vector2(x, wave))
		low_row.append(top + Vector2(x, wave + h))
	# Two halves the colour of the cloth, the far one darker where it turns (a quad strip: never a bad polygon).
	for i in n:
		var quad := PackedVector2Array([top_row[i], top_row[i + 1], low_row[i + 1], low_row[i]])
		var shade: float = 0.75 + 0.25 * cos(wall * 6.0 + k - float(i) / float(n) * 5.0)
		ci.draw_primitive(PackedVector2Array([quad[0], quad[1], quad[2]]), PackedColorArray([PENNANT_COL * shade, PENNANT_COL * shade, PENNANT_COL * shade]), PackedVector2Array())
		ci.draw_primitive(PackedVector2Array([quad[0], quad[2], quad[3]]), PackedColorArray([PENNANT_COL * shade, PENNANT_COL * shade, PENNANT_COL * shade]), PackedVector2Array())
	ci.draw_circle(top, 1.2, Color(0.75, 0.62, 0.3))


## Her breath: the stretch of her picture up from her feet (1 while she moves or fights).
static func breath(now: float, phase: float) -> float:
	return 1.0 + BREATH_K * (0.5 + 0.5 * sin((now + phase) * TAU / BREATH_S))


## The coins of a bank of `coin` at `from` going into the stone at `to`: FieldFx items, each its own arc.
static func coin_items(from: Vector2, to: Vector2, coin: int, now: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n: int = clampi(coin / COIN_PER, COIN_MIN, COIN_MAX)
	for i in n:
		var u: float = float(i) / float(maxi(n - 1, 1))
		var side: float = (u - 0.5) * 2.0
		out.append({"k": IT_COIN_HOME, "x": from.x, "y": from.y, "a": to.x, "b": to.y, "c": side, "d": 0.0,
			"t": now + u * COIN_SPREAD_S, "life": COIN_FLY_S})
	return out


## A coin on its way: up out of her pouch, over in an arc and down into the stone's light, spinning (its width
## beats), a bright glint where it lands.
static func draw_coin(ci: CanvasItem, it: Dictionary, f: float, glow_to: Callable) -> void:
	if f < 0.0:
		return
	var from := Vector2(it["x"], it["y"]) + Vector2(0, -10)
	var to := Vector2(float(it["a"]), float(it["b"])) + Vector2(0, -22)
	var side: float = float(it["c"])
	var e: float = f * f * (3.0 - 2.0 * f)
	var lift: float = 26.0 + 10.0 * absf(side)
	var p: Vector2 = from.lerp(to, e) + Vector2(side * 14.0 * sin(f * PI), -lift * sin(f * PI))
	var spin: float = absf(cos(f * 18.0 + side * 3.0))
	ci.draw_rect(Rect2(p + Vector2(-2.0 * spin - 0.5, -2.0), Vector2(4.0 * spin + 1.0, 4.0)), COIN_COL)
	ci.draw_rect(Rect2(p + Vector2(-0.5, -1.5), Vector2(1, 1)), Color(1, 1, 0.85))
	glow_to.call(p, 9.0, Color(COIN_COL, 0.6))
	if f > 0.88:
		var g: float = (f - 0.88) / 0.12
		ci.draw_line(to + Vector2(-3 * g, 0), to + Vector2(3 * g, 0), Color(1, 1, 0.8, 1.0 - g), 1.0)
		ci.draw_line(to + Vector2(0, -3 * g), to + Vector2(0, 3 * g), Color(1, 1, 0.8, 1.0 - g), 1.0)


## How strong an echo shows over a stone now (0 resting): it fades in, kneels a while and fades out; `k` the stone.
static func echo_alpha(now: float, k: float) -> float:
	var u: float = fmod(now + k * 1.37, ECHO_S + ECHO_REST_S)
	if u > ECHO_S:
		return 0.0
	return sin(u / ECHO_S * PI) * 0.62


## An echo of the fallen kneeling by a gravestone at `stone` (the stone's foot): a pale shape, head bowed, that
## wavers a little as it fades in and out.
static func draw_echo(ci: CanvasItem, stone: Vector2, now: float, k: float, glow_to: Callable) -> void:
	var a: float = echo_alpha(now, k)
	if a <= 0.01:
		return
	var p: Vector2 = stone + Vector2(-12, 0)
	var sway: float = sin(now * 1.9 + k) * 0.6
	var col := Color(ECHO_COL, a)
	# Knees on the ground, back bent over them, the head bowed toward the stone.
	ci.draw_rect(Rect2(p + Vector2(-4, -3), Vector2(7, 3)), col)
	ci.draw_rect(Rect2(p + Vector2(-3 + sway, -9), Vector2(5, 6)), col)
	ci.draw_rect(Rect2(p + Vector2(1 + sway, -12), Vector2(4, 4)), col)
	ci.draw_rect(Rect2(p + Vector2(3 + sway, -6), Vector2(4, 2)), Color(ECHO_COL, a * 0.8))
	for i in 3:
		var y: float = fmod(now * 9.0 + i * 5.0 + k * 3.0, 14.0)
		ci.draw_rect(Rect2(p + Vector2(-2 + i * 2 + sway, -12 - y), Vector2(1, 1)), Color(ECHO_COL, a * (1.0 - y / 14.0)))
	glow_to.call(p + Vector2(0, -7), 14.0, Color(ECHO_COL, a * 0.6))
