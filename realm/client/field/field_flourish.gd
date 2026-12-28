class_name FieldFlourish
extends RefCounted
## Small touches that make the field feel alive (28 Dec 2026), drawn by FieldFx and FieldWorld: a soul that rises
## from a slain elite, champion or named rare; dust kicked up at her feet as she walks (rings on the water in THE
## MOON MARSH); the warm light the field's fires throw on the ground round them. None costs anything per monster:
## souls come only from those few deaths (and are rationed with the kill bursts), dust only from her own steps, light
## only from the fires in view.

## A rising soul: FieldFx's item kind, how long it lives (s) and how high it climbs (field px).
## (24 is FieldFx.IT_IMPACT.)
const IT_SOUL: int = 25
const SOUL_S: float = 1.6
const SOUL_RISE_PX: float = 56.0
## Dust: a puff each this many px she walks, each living this long (s); at most this many alive.
const DUST_STEP_PX: float = 9.0
const DUST_S: float = 0.55
const DUST_MAX: int = 24
## Each field's dust (0 THE FOOL'S ROAD .. 5 THE WORLD'S EDGE): a colour, and whether it is water (rings).
const DUST_COL: Array[Color] = [Color(0.62, 0.55, 0.42), Color(0.36, 0.32, 0.26), Color(0.55, 0.65, 0.6), Color(0.9, 0.92, 0.96),
	Color(0.45, 0.42, 0.5), Color(0.4, 0.36, 0.34)]
const DUST_WATER: Array[bool] = [false, false, true, false, false, false]
## The fires' light (field px radius, strength): a camp's bonfire, a shrine's flame, a waystone's lamp, a rite candle,
## a lit altar.
const LIGHT_FIRE: Vector2 = Vector2(120.0, 0.42)
const LIGHT_SHRINE: Vector2 = Vector2(46.0, 0.32)
const LIGHT_STONE: Vector2 = Vector2(40.0, 0.22)
const LIGHT_CANDLE: Vector2 = Vector2(22.0, 0.3)
const LIGHT_ALTAR: Vector2 = Vector2(70.0, 0.35)


## A soul's item for FieldFx (`flags` the kill's ranks: a named rare's is larger and violet).
static func soul_item(p: Vector2, flags: int, rare: bool, now: float) -> Dictionary:
	var col: Color = Color(0.78, 0.65, 1.0) if rare else (Color(0.85, 0.72, 1.0) if flags & 2 else Color(0.85, 0.92, 1.0))
	return {"k": IT_SOUL, "x": p.x, "y": p.y, "a": 1.6 if rare else 1.0, "b": fmod(p.x * 0.37 + p.y * 0.11, TAU), "c": col.to_html(false),
		"t": now, "life": SOUL_S * (1.4 if rare else 1.0)}


## A soul: a pale wisp that leaves the body, wavers up and thins out, a faint trail under it.
static func draw_soul(ci: CanvasItem, it: Dictionary, f: float, glow_to: Callable) -> void:
	var p := Vector2(it["x"], it["y"])
	var size: float = float(it["a"])
	var ph: float = float(it["b"])
	var col := Color.html(String(it["c"]))
	var ease_up: float = 1.0 - pow(1.0 - f, 2.0)
	var fade: float = clampf(minf(f * 6.0, 1.0) * (1.0 - f), 0.0, 1.0)
	for k in 5:
		var g: float = maxf(ease_up - k * 0.07, 0.0)
		var q: Vector2 = p + Vector2(sin(ph + g * 7.0) * 4.0 * size, -10.0 - g * SOUL_RISE_PX * size)
		var r: float = (3.4 - k * 0.55) * size
		ci.draw_circle(q, r, Color(col, fade * (0.75 - k * 0.13)))
	var head: Vector2 = p + Vector2(sin(ph + ease_up * 7.0) * 4.0 * size, -10.0 - ease_up * SOUL_RISE_PX * size)
	ci.draw_circle(head, 1.2 * size, Color(1, 1, 1, fade))
	glow_to.call(head, 16.0 * size, Color(col, 0.5 * fade))


## Her steps: where a puff goes now that she stands at `at`, having put the last at `last` (Vector2.INF: none goes;
## a jump of over 60 px, a fall or a ride through a portal, starts again without one).
static func dust_at(last: Vector2, at: Vector2) -> Vector2:
	if at == Vector2.INF or last == Vector2.INF or last.distance_to(at) > 60.0 or last.distance_to(at) < DUST_STEP_PX:
		return Vector2.INF
	return at + Vector2(randf_range(-2.0, 2.0), 1.0)


## The puffs (or rings on the water) still alive, oldest first; dead ones are dropped by the caller (`alive_dust`).
static func draw_dust(ci: CanvasItem, dust: PackedFloat32Array, now: float, field: int, w: float) -> void:
	var col: Color = DUST_COL[clampi(field, 0, DUST_COL.size() - 1)]
	var water: bool = DUST_WATER[clampi(field, 0, DUST_WATER.size() - 1)]
	for i in range(0, dust.size() - 2, 3):
		var age: float = now - dust[i + 2]
		if age < 0.0 or age > DUST_S:
			continue
		var f: float = age / DUST_S
		var p := Vector2(dust[i], dust[i + 1])
		if water:
			ci.draw_arc(p, 2.0 + 7.0 * f, 0.0, TAU, 16, Color(col, 0.55 * (1.0 - f)), 1.0 * w, true)
		else:
			var a: float = 0.6 * (1.0 - f)
			ci.draw_circle(p + Vector2(-2.0 - 3.0 * f, -1.0 - 3.0 * f), 1.8 + 2.0 * f, Color(col, a))
			ci.draw_circle(p + Vector2(2.0 + 3.0 * f, -1.5 - 2.5 * f), 1.5 + 1.6 * f, Color(col, a * 0.8))


## The puffs younger than DUST_S.
static func alive_dust(dust: PackedFloat32Array, now: float) -> PackedFloat32Array:
	var keep := PackedFloat32Array()
	for i in range(0, dust.size() - 2, 3):
		if now - dust[i + 2] <= DUST_S:
			keep.append_array(PackedFloat32Array([dust[i], dust[i + 1], dust[i + 2]]))
	return keep


## A fire's light on the ground: `kind` one of the LIGHT_* rows, breathing with `flick` (0..1).
static func light(glow: FieldGlow, p: Vector2, kind: Vector2, col: Color, flick: float) -> void:
	if glow == null:
		return
	glow.add(p, kind.x * (0.9 + 0.1 * flick), Color(col, kind.y * (0.75 + 0.25 * flick)))
