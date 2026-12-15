class_name FieldSplats
extends SubViewport
## The stains the dead leave on the floor. A monster that dies in view stamps a splat (blood, ichor or ash, by its
## kind) ONCE into one texture that is kept and never redrawn; the ground's shader (field/ground.gdshader) reads
## it, so a battlefield painted by ten thousand deaths costs no draw call and no script per stain per frame.
##
## The texture is this viewport's own picture, never cleared (CLEAR_MODE_NEVER) and drawn into only on the frames
## that have something new (UPDATE_ONCE): the frame's stamps as one batch of small quads, added to what is there.
## Each colour channel is how much of one stuff lies on a spot (r blood, g ichor, b ash); the ground's shader turns
## the amounts into pools with a ragged rim, wet where they are deep and dried where they are thin.
##
## Memory is fixed: TEX x TEX texels (16 MB at 2,048), PX_PER_TEXEL field px a texel, so it holds the square SPAN_PX
## (4,096 px) wide round the hero: more than a whole screen at the furthest zoom. The texture wraps (a spot's texel is
## its field position modulo the span), and as she walks the strips that come into the square are wiped, so nothing
## is ever copied or scrolled. Stains fade: the texture is FADE_TILES x FADE_TILES squares and every FADE_EVERY_S one
## of them, in turn, loses one step of 255, so a pool dries from its rim inward over minutes (FADE_MINUTES for the
## deepest) and no frame fades more than a sixteenth of the texture.

const TEX: int = 2048
const PX_PER_TEXEL: float = 2.0
const SPAN_PX: float = TEX * PX_PER_TEXEL
## The square's middle follows the camera in steps of this many px (a whole number of texels).
const STEP_PX: float = 256.0
const BLOOD: int = 0
const ICHOR: int = 1
const ASH: int = 2
const CHANNEL: Array[Color] = [Color(1, 0, 0), Color(0, 1, 0), Color(0, 0, 1)]
## The stamp shapes: SHAPES soft blobs side by side, SHAPE_PX texels each, made once from a fixed seed.
const SHAPES: int = 8
const SHAPE_PX: int = 32
const SHAPE_SEED: int = 4711
## Stamps drawn in one frame at most (a kill is 1 to 6 of them); a frame's kills past it leave their pool only, then
## nothing: a rally's hundred deaths a tick never cost more than this.
const MAX_QUADS: int = 256
## Floats a stamp: x, y (texels), half its size, its turn, shape, type, strength, how long it is for its width.
const QUAD: int = 8
const FADE_TILES: int = 4
const FADE_EVERY_S: float = 0.1
## One step of 255 a turn. (The viewport's picture has ten bits a channel where the driver gives them, else eight.)
const FADE_STEP: float = 1.0 / 255.0
## How long the deepest pool lasts: 255 steps, one each time its square's turn comes round.
const FADE_MINUTES: float = 255.0 * FADE_EVERY_S * FADE_TILES * FADE_TILES / 60.0
## A kill's pool by the monster's health (px radius): sqrt(health) * SIZE_PER_ROOT + SIZE_BASE, within SIZE_MIN..SIZE_MAX.
const SIZE_PER_ROOT: float = 0.9
const SIZE_BASE: float = 2.5
const SIZE_MIN: float = 5.0
const SIZE_MAX: float = 18.0
## The core's rank bits in a kill's flags, and how much wider each one's pool is.
const ELITE: int = 1
const CHAMPION: int = 2
const BOSS: int = 4
const RANK_SIZE: Array[float] = [1.0, 1.5, 2.1, 4.0]
## The shape's blob fills about this much of its cell, so a stamp's quad is that much wider than its pool.
const SHAPE_FILL: float = 0.6
## A spell's mark on the floor, as a share of its strike's radius: where acid lay, where a rune erupted.
const ACID_MARK: float = 0.5
const RUNE_MARK: float = 0.45
## What each kind leaves. Anything not named bleeds.
const ICHOR_KINDS: PackedStringArray = ["bloated pilgrim", "noose spider", "leech", "toadstone", "drowned", "corpse barge", "bog hag", "bloat",
	"void eye", "flesh choir", "marsh light"]
const ASH_KINDS: PackedStringArray = ["scarecrow", "hanged man", "wisp", "bark wight", "frost revenant", "stone anchorite", "bone piper", "shard",
	"cinderling", "censor", "guard", "swords", "coffin", "ash legionary", "hollow angel", "the unmade", "ghost", "vampire", "bone wraith"]


## A node inside the viewport that draws what it was handed, once.
class Painter extends Node2D:
	var rects: Array[Rect2] = []
	var tint: Color = Color.WHITE
	var quads: PackedFloat32Array = PackedFloat32Array()
	var shapes: Texture2D = null

	func _draw() -> void:
		for r in rects:
			draw_rect(r, tint)
		rects.clear()
		var s: float = float(FieldSplats.SHAPE_PX)
		for i in quads.size() / FieldSplats.QUAD:
			var o: int = i * FieldSplats.QUAD
			var half: float = quads[o + 2]
			draw_set_transform(Vector2(quads[o], quads[o + 1]), quads[o + 3], Vector2(quads[o + 7], 1.0))
			var col: Color = FieldSplats.CHANNEL[int(quads[o + 5])]
			col.a = quads[o + 6]
			draw_texture_rect_region(shapes, Rect2(-half, -half, half * 2.0, half * 2.0), Rect2(s * quads[o + 4], 0.0, s, s), col)
		quads.clear()


## The middle of the square the texture holds (field px), INF before the first `follow`.
var centre: Vector2 = Vector2.INF
## Off: nothing is stamped and the ground shows none (the settings' STAINS switch, --splats=0).
var enabled: bool = true
## Stamps and wiped strips since the start, and stamps left out because a frame was full (for the numbers and tests).
var stamped: int = 0
var wiped: int = 0
var dropped: int = 0
## Seconds between two fade turns; a test or a film may hurry it.
var fade_every_s: float = FADE_EVERY_S
var _wiper: Painter = Painter.new()
var _fader: Painter = Painter.new()
var _stamper: Painter = Painter.new()
var _quads: PackedFloat32Array = PackedFloat32Array()
var _wipes: Array[Rect2] = []
var _fades: Array[Rect2] = []
var _fade_acc: float = 0.0
var _fade_turn: int = 0
var _kind_type: PackedInt32Array = PackedInt32Array()
var _kind_size: PackedFloat32Array = PackedFloat32Array()
var _n: int = 0
## The tick of the effect rows last read for spells.
var _spell_tick: int = -1


func _init() -> void:
	size = Vector2i(TEX, TEX)
	disable_3d = true
	transparent_bg = false
	gui_disable_input = true
	render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	# Wiping writes zero whatever was there; fading takes away; stamping adds.
	var wipe := ShaderMaterial.new()
	wipe.shader = Shader.new()
	wipe.shader.code = "shader_type canvas_item;\nrender_mode blend_disabled;\nvoid fragment() {\n\tCOLOR = vec4(0.0, 0.0, 0.0, 1.0);\n}\n"
	_wiper.material = wipe
	var sub := CanvasItemMaterial.new()
	sub.blend_mode = CanvasItemMaterial.BLEND_MODE_SUB
	_fader.material = sub
	_fader.tint = Color(1, 1, 1, FADE_STEP)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_stamper.material = add
	# Smoothed with mipmaps: a drop is a few texels wide, far smaller than its shape's cell.
	_stamper.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var sheet: Image = shape_sheet()
	sheet.generate_mipmaps()
	_stamper.shapes = ImageTexture.create_from_image(sheet)
	add_child(_wiper)
	add_child(_fader)
	add_child(_stamper)
	for k in RealmLink.kind_count():
		var info: Dictionary = RealmLink.kind_info(k)
		_kind_type.append(type_of(String(info.get("name", ""))))
		_kind_size.append(size_of(int(info.get("health", 40))))


## What a kind leaves on the floor: BLOOD, ICHOR or ASH.
static func type_of(kind_name: String) -> int:
	if ICHOR_KINDS.has(kind_name):
		return ICHOR
	if ASH_KINDS.has(kind_name):
		return ASH
	return BLOOD


## The radius (px) of the pool a common monster of this health leaves.
static func size_of(health: int) -> float:
	return clampf(sqrt(float(maxi(health, 1))) * SIZE_PER_ROOT + SIZE_BASE, SIZE_MIN, SIZE_MAX)


## The stamp shapes: white, the alpha a soft blob of several lobes (full in the middle, falling to nothing at its
## rim) with a few flung drops beside it. Always the same picture (a fixed seed).
static func shape_sheet() -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = SHAPE_SEED
	var img := Image.create(SHAPES * SHAPE_PX, SHAPE_PX, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var mid := Vector2(SHAPE_PX, SHAPE_PX) / 2.0
	for s in SHAPES:
		# Lobes: (x, y, radius), in texels of the cell. The first is the body; drops are small and further out.
		var lobes: Array[Vector3] = [Vector3(mid.x, mid.y, rng.randf_range(6.5, 8.5))]
		for k in rng.randi_range(3, 5):
			var a: float = rng.randf() * TAU
			var d: float = rng.randf_range(3.0, 6.5)
			lobes.append(Vector3(mid.x + cos(a) * d, mid.y + sin(a) * d, rng.randf_range(3.5, 6.0)))
		for k in rng.randi_range(2, 4):
			var a2: float = rng.randf() * TAU
			var d2: float = rng.randf_range(10.5, 13.5)
			lobes.append(Vector3(mid.x + cos(a2) * d2, mid.y + sin(a2) * d2, rng.randf_range(1.2, 2.2)))
		for y in SHAPE_PX:
			for x in SHAPE_PX:
				var v: float = 0.0
				for l in lobes:
					var dist: float = Vector2(x + 0.5 - l.x, y + 0.5 - l.y).length()
					v = maxf(v, clampf((1.0 - dist / l.z) * 2.2, 0.0, 1.0))
				if v > 0.0:
					img.set_pixel(s * SHAPE_PX + x, y, Color(1, 1, 1, v))
	return img


## The square's middle for a camera at `p`: the nearest step.
static func centre_for(p: Vector2) -> Vector2:
	return (p / STEP_PX).round() * STEP_PX


## The texel of a field position (the texture wraps).
static func texel_of(p: Vector2) -> Vector2:
	return Vector2(fposmod(p.x / PX_PER_TEXEL, float(TEX)), fposmod(p.y / PX_PER_TEXEL, float(TEX)))


## A field position is inside the square round `mid`.
static func holds(mid: Vector2, p: Vector2) -> bool:
	return absf(p.x - mid.x) < SPAN_PX / 2.0 and absf(p.y - mid.y) < SPAN_PX / 2.0


## The texel strips that come into the square when its middle moves from `a` to `b` (both on the step): whole
## columns for the move across, whole rows for the move down, each cut in two where it passes the texture's edge.
## A move of the whole span or more is the whole texture.
static func strips_between(a: Vector2, b: Vector2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var t: float = float(TEX)
	var d: Vector2 = (b - a) / PX_PER_TEXEL
	if absf(d.x) >= t or absf(d.y) >= t:
		out.append(Rect2(0, 0, t, t))
		return out
	for axis in 2:
		var n: float = d[axis]
		if n == 0.0:
			continue
		# The first new texel line: just past the old far edge when moving on, the new near edge when moving back.
		var first: float = (a[axis] + SPAN_PX / 2.0) / PX_PER_TEXEL if n > 0.0 else (b[axis] - SPAN_PX / 2.0) / PX_PER_TEXEL
		var at: float = fposmod(first, t)
		var len: float = absf(n)
		var parts: Array[Vector2] = [Vector2(at, minf(len, t - at))]
		if at + len > t:
			parts.append(Vector2(0.0, at + len - t))
		for part in parts:
			out.append(Rect2(part.x, 0.0, part.y, t) if axis == 0 else Rect2(0.0, part.x, t, part.y))
	return out


## Call every frame with the camera's place: the square follows it, wiping what comes in.
func follow(camera: Vector2) -> void:
	var to: Vector2 = centre_for(camera)
	if to == centre:
		return
	if centre == Vector2.INF:
		_wipes.append(Rect2(0, 0, TEX, TEX))
	else:
		_wipes.append_array(strips_between(centre, to))
	centre = to


## The kills among a frame's event rows (FieldFx.EV_KILL: kind, level, flags at the monster's place) leave their stains.
func kills(ev: PackedInt32Array) -> void:
	if not enabled:
		return
	for i in ev.size() / FieldFx.EV_STRIDE:
		var o: int = i * FieldFx.EV_STRIDE
		if ev[o] == FieldFx.EV_KILL:
			kill(Vector2(ev[o + 5], ev[o + 6]), ev[o + 2], ev[o + 4])


## What the casters' spells leave (the effect rows of tick `tick`): a pool of acid marks the floor where it
## landed, a rune's eruption scorches it. Each spell once, when its stage is first seen.
func spells(rows: PackedFloat32Array, tick: int) -> void:
	var last: int = _spell_tick
	_spell_tick = tick
	if not enabled or tick == last:
		return
	for o in range(0, rows.size() - FieldFx.STRIDE + 1, FieldFx.STRIDE):
		if int(rows[o]) != FieldFx.FX_SPELL or not FieldSound.spell_began(rows, o, tick, last):
			continue
		var p := Vector2(rows[o + 1], rows[o + 2])
		match FieldCasts.stage_of(rows, o):
			FieldCasts.POOL:
				splat(p, ICHOR, FieldCasts.spell_px(FieldCasts.ACID) * ACID_MARK, 4)
			FieldCasts.BLAST:
				splat(p, ASH, FieldCasts.spell_px(FieldCasts.SIGIL) * RUNE_MARK, 6)
			FieldVolleys.BOOM:
				splat(p, ASH, FieldCasts.spell_px(FieldVolleys.S_BOMB) * RUNE_MARK, 6)
			FieldShards.VENOM:
				# Where a poison bolt struck her: a spatter of it on the floor.
				splat(p, ICHOR, FieldCasts.spell_px(FieldShards.S_POISON) * 0.8, 3)


## One death at `p`: its pool, and drops flung one way from it; wider for an elite, a champion, a boss.
func kill(p: Vector2, kind: int, flags: int) -> void:
	var known: bool = kind >= 0 and kind < _kind_type.size()
	var rank: int = 3 if flags & BOSS else (2 if flags & CHAMPION else (1 if flags & ELITE else 0))
	splat(p, _kind_type[kind] if known else BLOOD, (_kind_size[kind] if known else 9.0) * RANK_SIZE[rank], 3 + rank * 3)


## A pool of `type` about `radius` px wide at `p` with `drops` drops flung one way from it (a blow has a
## direction): streaks, longer and thinner the further they land. Outside the square, or past the frame's stamps,
## it leaves less or nothing.
func splat(p: Vector2, type: int, radius: float, drops: int) -> void:
	if not enabled or centre == Vector2.INF or not holds(centre, p):
		return
	_n += 1
	var h: int = hash(Vector3i(int(p.x), int(p.y), _n))
	var r: float = radius * (0.8 + 0.35 * _unit(h, 0))
	var way: float = _unit(h, 3) * TAU
	if not _quad(p, r, way, h & 7, type, 0.6 + 0.2 * _unit(h, 2), 1.0 + 0.45 * _unit(h, 1)):
		dropped += 1
		return
	for k in drops:
		var hk: int = hash(Vector2i(h, k))
		var a: float = way + (_unit(hk, 0) - 0.5) * 1.5
		var t: float = _unit(hk, 1)
		var far: float = r * (0.9 + 2.4 * t)
		var at: Vector2 = p + Vector2(cos(a), sin(a) * 0.8) * far
		if not _quad(at, maxf(r * (0.42 - 0.2 * t) * (0.7 + 0.6 * _unit(hk, 2)), 1.6), a, (hk >> 3) & 7, type, 0.45 + 0.25 * _unit(hk, 4), 1.3 + 1.5 * t):
			break


## A number in 0..1 from a hash: its `k`-th ten bits.
static func _unit(h: int, k: int) -> float:
	return float((h >> (k * 10)) & 1023) / 1023.0


## One stamp `radius` px wide and `long` times that along its `turn`, with its copies across the texture's edges.
## False when the frame is full.
func _quad(p: Vector2, radius: float, turn: float, shape: int, type: int, strength: float, long: float) -> bool:
	if _quads.size() >= MAX_QUADS * QUAD:
		return false
	var half: float = radius / PX_PER_TEXEL / SHAPE_FILL
	var reach: float = half * long
	var t: Vector2 = texel_of(p)
	var w: float = float(TEX)
	for oy in [0.0, -w, w]:
		if (oy < 0.0 and t.y + reach <= w) or (oy > 0.0 and t.y - reach >= 0.0):
			continue
		for ox in [0.0, -w, w]:
			if (ox < 0.0 and t.x + reach <= w) or (ox > 0.0 and t.x - reach >= 0.0):
				continue
			_quads.append_array(PackedFloat32Array([t.x + ox, t.y + oy, half, turn, float(shape), float(type), strength, long]))
	stamped += 1
	return true


## Every stain gone (a new field, or the switch turned off).
func wipe_all() -> void:
	_quads.clear()
	_wipes.clear()
	_fades.clear()
	_wipes.append(Rect2(0, 0, TEX, TEX))


func _process(delta: float) -> void:
	_fade_acc += delta
	if _fade_acc >= fade_every_s and centre != Vector2.INF:
		_fade_acc = minf(_fade_acc - fade_every_s, fade_every_s)
		var side: float = float(TEX) / FADE_TILES
		_fades.append(Rect2((_fade_turn % FADE_TILES) * side, (_fade_turn / FADE_TILES) * side, side, side))
		_fade_turn = (_fade_turn + 1) % (FADE_TILES * FADE_TILES)
	if _quads.is_empty() and _wipes.is_empty() and _fades.is_empty():
		return
	# One pass: wipe, fade, stamp. Every painter redraws, so none repeats what it drew the last time.
	wiped += _wipes.size()
	_wiper.rects = _wipes.duplicate()
	_fader.rects = _fades.duplicate()
	_stamper.quads = _quads.duplicate()
	_wipes.clear()
	_fades.clear()
	_quads.clear()
	_wiper.queue_redraw()
	_fader.queue_redraw()
	_stamper.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE


## Stamps waiting for this frame's pass (for the tests).
func pending() -> int:
	return _quads.size() / QUAD
