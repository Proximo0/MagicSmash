class_name Fx
extends Node2D
## Particles and effects. Normal-blended things (smoke, debris, death puffs, floating words) draw on this node;
## glowing ones (sparks, flashes, rings, lightning) draw on an additive child, so overlapping magic blooms
## brighter. Everything but the words and the rings is drawn from the Sprites atlas, so it batches.

const MAX_PARTICLES := 1200
## Floating words stay calm: at most this many at once, none longer than TEXT_LIFE, the same words near each
## other are written once, and only one- or two-letter marks ("!") may be drawn double size.
const MAX_TEXTS := 6
const TEXT_LIFE := 1.2
const TEXT_LIFE_SCALE := 0.8
const TEXT_MERGE := 64.0
const TEXT_RISE := 10.0
## Words that would land on other words or on a wizard stack above them, TEXT_GAP px clear, trying TEXT_STACK times;
## they are drawn on a child TEXT_Z above every sprite of the arena (the wizards, the shots), not under them.
const TEXT_GAP := 1.0
const TEXT_STACK := 8
const TEXT_Z := 1
## Words that pop (a card that changes how areas look: THE EMPRESS): for their first seconds a halo TEXT_POP_HALO px
## out in their colour, and a flash to white.
const TEXT_POP_HALO := 2.0
## The light budget (LightBudget): past this many live bolts, flashes or additive sparks each one keeps less of its
## light (never below the floor), so a crowded fight shows its foes and not a white screen.
const BOLT_KNEE := 3.0
const BOLT_FLOOR := 0.25
const FLASH_KNEE := 12.0
const FLASH_FLOOR := 0.3
const SPARK_KNEE := 160.0
const SPARK_FLOOR := 0.4
## How much of its white a crowded bolt's core keeps (1 = all of it at the floor's share).
const CORE_KEEP := 0.8
## How far a crowded bolt's core turns from white toward its own colour (0 none, 1 all the way) at the floor's share.
const CORE_TINT := 0.65
## A bold bolt (DIES IRAE) thins its two-px band to one when its share falls below this.
const BOLD_THIN := 0.6
## A lightning bolt jumps through this many jagged shapes while it lives.
const BOLT_SHAPES := 3
## Deaths pile up in `_dying` and drain at DEATH_DRAIN a second. Past DEATH_CALM a death is only its puff, so a
## horde dying all at once (a nova) is one soft wave and not a screen of confetti.
const DEATH_CALM := 5.0
const DEATH_DRAIN := 12.0

class P:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var life := 1.0
	var max_life := 1.0
	var size := 2.0
	var size_end := 0.0
	var c0 := Color.WHITE
	var c1 := Color.WHITE
	var drag := 0.0
	var grav := 0.0
	var add := false
	var glow := false

var parts: Array[P] = []
var rings: Array = []    # [pos, r0, r1, life, max, color, width]
var bolts: Array = []    # [shapes (each an Array of PackedVector2Array), life, max, color, nodes, bold (DIES IRAE, THE TOWER)]
var texts: Array = []    # [pos, text, color, life, max, scale, seconds it pops for]
var flashes: Array = []  # [pos, radius, life, max, color]
var anims: Array = []    # sprite effects that play once: [frames (atlas places), pos, vel, life, max, color, additive]
var marks: Array = []    # glowing marks on the floor, drawn by `draw_floor`: [atlas place, pos, life, max, color]
var pillars: Array = []  # columns of light: [pos, life, max, color, (width multiplier, 1 when absent)]
var swings: Array = []   # a CLEAVE's arc flash: [pos, radius, middle angle, half width, life, max, color]
## THE EMPRESS's bands, the reach she adds to a blast, a burst, a circle's laying or a sweep, blooming out past the old
## edge: [pos, edge without her, edge with her, life, max, middle angle, half width (PI or more: the whole ring),
## fill colour, edge colour].
var bands: Array = []
## THE STAR's glints at a staff: [pos, life, max, size px, bright]. `clock` counts the seconds the fx has run, and
## `star_pick` holds when each wizard (by slot) last took THE STAR: her glints are big and bright for STAR_FRESH s after.
var glints: Array = []
var clock := 0.0
var star_pick := {}
const STAR_FRESH := 4.0
const GLINT_LIFE := 0.22
const GLINT_SIZE := 8.0
const GLINT_SIZE_FRESH := 15.0
## A band's outer edge runs out from the old edge to the new one over this share of its life, then holds and fades.
const BAND_BLOOM := 0.45
## Points per radian of half width a swing's arcs are drawn with (at least 16).
const SWING_POINTS := 18.0
## A turning circle's tail: this many arcs, each this many radians, behind the blade.
const WHIRL_TAIL := 6
const WHIRL_STEP := 0.45
## JUDGEMENT's column starts this far above the rise point so it never hides her, px.
const JUDGE_GAP := 16.0
## Where spells were cast since the arena last looked (it raises the caster's arm and flares the staff):
## [pos, caster slot or -1].
var casts: Array = []
## Boxes new words stay out of: the arena keeps one over every wizard, so nobody is hidden behind their own
## "LEVEL UP!". A word that would start inside a box starts above it.
var keep_clear: Array[Rect2] = []
## The calm text rules (see the constants above) apply only when this is set: the arena sets it; the title and
## the sanctum keep their long, large words.
var calm := false
## The lowest share of light the budget left each kind last frame (LightBudget.share): 1 while the screen is calm.
var light_share := 1.0
## The light the normal-blended smoke, debris and puffs take (the arena sets it from the room's light, see
## ArenaLighting); glowing fx and the floating words keep their own colour.
var shade := Color.WHITE
var add_layer: Node2D
## The floating words' own layer: in the arena (calm) it sits TEXT_Z over every sprite, elsewhere just over the fx.
var words_layer: Node2D
var rng := RandomNumberGenerator.new()
var _dying := 0.0

func _ready() -> void:
	add_layer = Node2D.new()
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	add_layer.material = m
	add_child(add_layer)
	add_layer.draw.connect(func() -> void:
		var t0 := Time.get_ticks_usec()
		_draw_add()
		PerfMeter.since("fx_draw_add", t0))
	words_layer = Node2D.new()
	words_layer.z_index = TEXT_Z if calm else 0
	add_child(words_layer)
	words_layer.draw.connect(_draw_words)

func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_step(delta)
	PerfMeter.since("fx_process", t0)

func _step(delta: float) -> void:
	clock += delta
	for g in glints:
		g[1] -= delta
	glints = glints.filter(func(g: Array) -> bool: return g[1] > 0.0)
	for p in parts:
		p.life -= delta
		p.vel *= maxf(0.0, 1.0 - p.drag * delta)
		p.vel.y += p.grav * delta
		p.pos += p.vel * delta
	parts = parts.filter(func(p: P) -> bool: return p.life > 0.0)
	for r in rings:
		r[3] -= delta
	rings = rings.filter(func(r: Array) -> bool: return r[3] > 0.0)
	for b in bolts:
		b[1] -= delta
	bolts = bolts.filter(func(b: Array) -> bool: return b[1] > 0.0)
	for t in texts:
		t[3] -= delta
		t[0].y -= delta * TEXT_RISE * (t[3] / t[4])
	texts = texts.filter(func(t: Array) -> bool: return t[3] > 0.0)
	for f in flashes:
		f[2] -= delta
	flashes = flashes.filter(func(f: Array) -> bool: return f[2] > 0.0)
	for a in anims:
		a[3] -= delta
		a[1] += a[2] * delta
	anims = anims.filter(func(a: Array) -> bool: return a[3] > 0.0)
	for k in marks:
		k[2] -= delta
	marks = marks.filter(func(k: Array) -> bool: return k[2] > 0.0)
	for c in pillars:
		c[1] -= delta
	pillars = pillars.filter(func(c: Array) -> bool: return c[1] > 0.0)
	for w in swings:
		w[4] -= delta
	swings = swings.filter(func(w: Array) -> bool: return w[4] > 0.0)
	for b in bands:
		b[3] -= delta
	bands = bands.filter(func(b: Array) -> bool: return b[3] > 0.0)
	if casts.size() > 64:
		casts.clear()
	_dying = maxf(0.0, _dying - delta * DEATH_DRAIN)
	queue_redraw()
	add_layer.queue_redraw()
	if words_layer != null:
		words_layer.queue_redraw()

# ---------------------------------------------------------------- spawn --
func spawn(pos: Vector2, vel: Vector2, life: float, size: float, c0: Color, c1: Color,
		add := true, drag := 2.0, grav := 0.0, size_end := 0.0, glow := false) -> void:
	if parts.size() >= MAX_PARTICLES:
		parts.pop_front()
	var p := P.new()
	p.pos = pos
	p.vel = vel
	p.life = life
	p.max_life = life
	p.size = size
	p.size_end = size_end
	p.c0 = c0
	p.c1 = c1
	p.add = add
	p.drag = drag
	p.grav = grav
	p.glow = glow
	parts.append(p)

func burst(pos: Vector2, n: int, speed: float, life: float, size: float, c0: Color,
		c1: Color, add := true, grav := 0.0, glow := false) -> void:
	for i in n:
		var a := rng.randf() * TAU
		var s := speed * rng.randf_range(0.3, 1.0)
		spawn(pos, Vector2(cos(a), sin(a)) * s, life * rng.randf_range(0.6, 1.0), size,
			c0, c1, add, 3.0, grav, 0.0, glow)

func ring(pos: Vector2, r0: float, r1: float, life: float, color: Color, width := 2.0) -> void:
	rings.append([pos, r0, r1, life, life, color, width])

## A sweep's flash: an arc `half` radians either side of `ang`, `radius` px from `pos`, that thins as it fades.
func swing(pos: Vector2, radius: float, ang: float, half: float, color: Color, life := 0.25) -> void:
	swings.append([pos, radius, ang, half, life, life, color])

## THE EMPRESS's band: the reach she added to an area, from `r0` (its edge without her) out to `r1` (with her), a
## glow `fill` between them and a bright `edge` that runs out past the old edge (BAND_BLOOM) and fades; `half`
## radians either side of `ang` (PI or more: the whole ring).
func band(pos: Vector2, r0: float, r1: float, life: float, fill: Color, edge: Color, ang := 0.0, half := PI) -> void:
	bands.append([pos, r0, r1, life, life, ang, half, fill, edge])

## THE STAR's glint at a staff `pos` as a volley with her missiles leaves: a small four-point star that flashes and
## fades; bigger and brighter for STAR_FRESH s after `slot` took her.
func star_glint(pos: Vector2, slot: int) -> void:
	var fresh := clock - float(star_pick.get(slot, -99.0)) < STAR_FRESH
	glints.append([pos, GLINT_LIFE * (1.6 if fresh else 1.0), GLINT_LIFE * (1.6 if fresh else 1.0),
		GLINT_SIZE_FRESH if fresh else GLINT_SIZE, fresh])
	flash(pos, GLINT_SIZE_FRESH if fresh else GLINT_SIZE, Color("ffd94d"), 0.1)

## Lightning through `points`: it keeps BOLT_SHAPES jagged shapes and jumps between them while it lives.
func bolt(points: PackedVector2Array, color: Color, life := 0.14, bold := false) -> void:
	var shapes: Array = []
	for v in BOLT_SHAPES:
		var lines: Array = []
		for i in points.size() - 1:
			var seg := jag(points[i], points[i + 1], rng, 4.0)
			lines.append(seg)
			# A short fork off the middle of a long stretch.
			if seg.size() > 4 and rng.randf() < 0.6:
				var at := rng.randi_range(1, seg.size() - 2)
				var out := (seg[at + 1] - seg[at - 1]).normalized().rotated(rng.randf_range(0.5, 1.0) * (1.0 if rng.randf() < 0.5 else -1.0))
				lines.append(PackedVector2Array([seg[at], seg[at] + out * rng.randf_range(4.0, 8.0)]))
		shapes.append(lines)
	bolts.append([shapes, life, life, color, points, bold])

## Floating words. Callers ask for a life and a scale; with `calm` set, `text` keeps them calm (see the constants
## above). `pop`: seconds the words pop for as they come (a halo and a flash, _draw_words), 0 for none.
func text(pos: Vector2, s: String, color: Color, life := 0.9, scale := 1, pop := 0.0) -> void:
	if calm:
		life = minf(life * TEXT_LIFE_SCALE, TEXT_LIFE)
		if s.length() > 2:
			scale = 1
		# The same words close by are written once: the one already up starts over.
		for t in texts:
			if t[1] == s and (t[0] as Vector2).distance_squared_to(pos) < TEXT_MERGE * TEXT_MERGE:
				t[3] = maxf(t[3], life)
				t[4] = maxf(t[4], life)
				t[2] = color
				t[6] = maxf(float(t[6]), pop)
				return
	pos.y = _clear_spot(pos, s, scale)
	# Past the cap, the words with the least time left make room.
	while calm and texts.size() >= MAX_TEXTS:
		var gone := 0
		for i in texts.size():
			if texts[i][3] < texts[gone][3]:
				gone = i
		texts.remove_at(gone)
	texts.append([pos, s, color, life, life, scale, pop])


## Where words `s` at `scale` meant for `pos` go up to (their top's y): above every box of keep_clear (a wizard) and
## every word already up that they would overlap by their real boxes (word_rect), TEXT_GAP px clear of the words.
func _clear_spot(pos: Vector2, s: String, scale: int) -> float:
	for i in TEXT_STACK:
		var mine := word_rect(pos, s, scale)
		var top := INF
		for box: Rect2 in keep_clear:
			if mine.intersects(box):
				top = minf(top, box.position.y)
		for t in texts:
			var theirs := word_rect(t[0], t[1], t[5]).grow(TEXT_GAP)
			if mine.intersects(theirs):
				top = minf(top, theirs.position.y)
		if top == INF:
			break
		pos.y -= ceilf(mine.end.y - top)
	return pos.y


## The box words `s` at `scale` take when drawn centred on `pos.x` from `pos.y` down (PixelFont.draw_centered), their
## outline included.
static func word_rect(pos: Vector2, s: String, scale: int) -> Rect2:
	var w := PixelFont.text_width(s, scale)
	var at := Vector2(pos.x - w / 2.0, pos.y).floor()
	return Rect2(at.x - scale, at.y - scale, w + 2 * scale, (PixelFont.H + 2) * scale)

func flash(pos: Vector2, radius: float, color: Color, life := 0.12) -> void:
	flashes.append([pos, radius, life, life, color])

## Plays the sprite frames `<prefix>_0` .. `<prefix>_<n - 1>` once at `pos`, tinted `color`.
func anim(prefix: String, n: int, pos: Vector2, life: float, color: Color, add := true, vel := Vector2.ZERO) -> void:
	anims.append([Sprites.strip(prefix, n), pos, vel, life, life, color, add])

## A mark that glows on the floor and fades (the arena draws it under the actors, see `draw_floor`).
func mark(key: String, pos: Vector2, life: float, color: Color) -> void:
	if marks.size() >= 48:
		marks.pop_front()
	marks.append([Sprites.region(key), pos, life, life, color])

# --------------------------------------------------------------- presets --
## A spell hits: a small star of sparks in the caster's colour.
func hit_spark(pos: Vector2, color: Color) -> void:
	anim("fx_spark", 3, pos, 0.13, color.lerp(Color.WHITE, 0.45))
	for i in 2:
		var a := rng.randf() * TAU
		spawn(pos, Vector2(cos(a), sin(a)) * rng.randf_range(40.0, 90.0), rng.randf_range(0.12, 0.22), 1.0, Color.WHITE, color, true, 3.0)

## A spell leaves a staff: remembered for the arena (the caster's pose, the staff's flare), and a blink.
func cast_flash(pos: Vector2, color: Color, slot := -1) -> void:
	casts.append([pos, slot])
	flash(pos, 4.0, color, 0.06)

## A fireball bursts: a flash the size of the blast, a ring, flames, and embers that arc out and fall.
func explosion(pos: Vector2, radius: float) -> void:
	flash(pos, radius * 0.9, Color("ff9a3c"), 0.16)
	flash(pos, radius * 0.5, Color("fff6c0"), 0.1)
	ring(pos, 4.0, radius + 4.0, 0.28, Color("ffcf5a"), 2.0)
	# The blast itself (a white-hot ball that opens into a ring of flame), and five tongues of the fireball's
	# own flame thrown out past it, tumbling as they go.
	anim("fx_blast", 4, pos, 0.26, Color.WHITE)
	for i in 5:
		var a := i * TAU / 5.0 + rng.randf() * 0.8
		var d := Vector2(cos(a), sin(a))
		anim("fx_fire", 4, pos + d * radius * 0.35, rng.randf_range(0.26, 0.4), Color.WHITE, true,
			d * radius * rng.randf_range(1.2, 2.0) + Vector2(0, -10))
	for i in 10:
		var a := rng.randf() * TAU
		spawn(pos, Vector2(cos(a), sin(a)) * rng.randf_range(60.0, 170.0) + Vector2(0, -40), rng.randf_range(0.45, 0.8), 1.0,
			Color("ffcf5a"), Color("c0263a"), true, 1.5, 230.0)
	for i in 4:
		var a := rng.randf() * TAU
		spawn(pos + Vector2(cos(a), sin(a)) * 6.0, Vector2(cos(a), sin(a)) * 26.0 + Vector2(0, -18),
			rng.randf_range(0.6, 1.0), rng.randf_range(3.0, 5.0), Color(0.23, 0.19, 0.31, 0.75),
			Color(0.1, 0.06, 0.14, 0.0), false, 2.0, -15.0, 6.0)

func nova(pos: Vector2, color: Color) -> void:
	flash(pos, 160.0, color.lerp(Color.WHITE, 0.5), 0.25)
	ring(pos, 6.0, 155.0, 0.45, Color.WHITE, 3.0)
	ring(pos, 2.0, 140.0, 0.6, color, 5.0)
	ring(pos, 0.0, 90.0, 0.7, color.darkened(0.2), 2.0)
	for i in 36:
		var a := i * TAU / 36.0 + rng.randf() * 0.1
		var s := rng.randf_range(160.0, 300.0)
		spawn(pos, Vector2(cos(a), sin(a)) * s, rng.randf_range(0.35, 0.7), rng.randf_range(1.0, 2.0),
			Color.WHITE, color, true, 4.0, 0.0, 0.0, true)
	for i in 10:
		var a := rng.randf() * TAU
		spawn(pos, Vector2(cos(a), sin(a)) * rng.randf_range(10, 60) + Vector2(0, -40),
			rng.randf_range(0.8, 1.4), 1.0, color.lightened(0.5), color, true, 1.0, -20.0)

## An enemy dies: a puff in its colour that opens and is gone, a few bits that fall, a wisp or two rising.
func death(pos: Vector2, type: int) -> void:
	var cols := [
		[Color("6fd23c"), Color("2f7a2a")],  # goblin
		[Color("e8dcc0"), Color("7d705c")],  # skeleton
		[Color("32e0c4"), Color("158f86")],  # slime
		[Color("32e0c4"), Color("158f86")],  # mini slime
		[Color("b07bff"), Color("4b3a78")],  # bat
		[Color("b7a98e"), Color("4a4063")],  # orc
		[Color("b07bff"), Color("3a2a5e")],  # mage
		[Color("d8fff6"), Color("3a2a5e")],  # lich
		[Color("d8fff6"), Color("158f86")],  # wraith
		[Color("e8dcc0"), Color("7a1226")],  # cursed tome
		[Color("b7a98e"), Color("4a4063")],  # gargoyle
		[Color("e8dcc0"), Color("2f7a2a")],  # bone priest
	]
	var c: Array = cols[clampi(type, 0, cols.size() - 1)]
	var big := type == 5 or type == 7 or type == 10
	var mid := pos + Vector2(0, -5)
	anim("fx_puff", 5, mid, 0.42 if big else 0.32, Color(c[0], 0.9), false, Vector2(0, -8))
	_dying += 1.0
	if _dying > DEATH_CALM and not big:
		return
	flash(mid, 9.0 if big else 6.0, c[0], 0.08)
	if big:
		anim("fx_puff", 5, mid + Vector2(5, -5), 0.5, (c[0] as Color).lerp(c[1], 0.5), false, Vector2(6, -10))
		ring(pos, 2.0, 18.0, 0.22, c[0], 1.0)
	for i in (9 if big else 4):
		var a := rng.randf_range(-PI, 0.0)
		var s := rng.randf_range(40.0, 110.0)
		spawn(mid, Vector2(cos(a), sin(a)) * s, rng.randf_range(0.35, 0.7), rng.randf_range(1.0, 2.0),
			c[0], c[1], false, 1.5, 260.0, 1.0)
	for i in (6 if big else 2):
		spawn(mid + Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4)),
			Vector2(rng.randf_range(-12, 12), rng.randf_range(-55, -20)), rng.randf_range(0.4, 0.8),
			1.0, Color.WHITE, c[0], true, 1.0, -10.0)

func teleport(pos: Vector2, color: Color) -> void:
	ring(pos, 14.0, 1.0, 0.3, color, 1.0)
	for i in 10:
		spawn(pos + Vector2(rng.randf_range(-6, 6), rng.randf_range(-2, 10)),
			Vector2(0, rng.randf_range(-90, -30)), rng.randf_range(0.3, 0.6), 1.0,
			Color.WHITE, color, true, 1.0)

## A blink for a pickup, a combo, a shrine: a small star and a few motes (a ring too when `n` is 12 or more).
func sparkle(pos: Vector2, color: Color, n := 10) -> void:
	anim("fx_spark", 3, pos, 0.2, color.lerp(Color.WHITE, 0.4))
	for i in mini(n, 16) / 2:
		var a := rng.randf() * TAU
		spawn(pos, Vector2(cos(a), sin(a)) * rng.randf_range(20, 60), rng.randf_range(0.3, 0.6), 1.0,
			Color.WHITE, color, true, 3.0, -20.0)
	if n >= 12:
		ring(pos, 2.0, 14.0, 0.25, color, 1.0)

## A wizard gains a level: a column of light in their colour, a ring on the floor, a star over the hat. Returns
## the column (an entry of `pillars`), so the caller can keep its place [0] on the wizard while it lasts.
func level_up(pos: Vector2, color: Color) -> Array:
	var pillar: Array = [pos, 0.6, 0.6, color]
	pillars.append(pillar)
	flash(pos + Vector2(0, -6), 16.0, color, 0.22)
	ring(pos, 2.0, 24.0, 0.45, color, 2.0)
	anim("fx_burst", 4, pos + Vector2(0, -26), 0.35, color.lerp(Color.WHITE, 0.5))
	for i in 12:
		spawn(pos + Vector2(rng.randf_range(-8, 8), rng.randf_range(-3, 2)), Vector2(0, rng.randf_range(-80, -30)),
			rng.randf_range(0.4, 0.8), 1.0, Color.WHITE, color, true, 1.0)
	return pillar

## A falling star lands: a starburst, and a mark that glows on the floor for a moment.
func star_land(pos: Vector2, color: Color, big: bool) -> void:
	anim("fx_burst", 4, pos, 0.34 if big else 0.26, color.lerp(Color.WHITE, 0.35))
	flash(pos, 11.0 if big else 7.0, color, 0.12)
	mark("fx_mark", pos + Vector2(0, 2), 1.1 if big else 0.8, Color.WHITE)
	for i in (6 if big else 3):
		var a := rng.randf() * TAU
		spawn(pos, Vector2(cos(a), sin(a)) * rng.randf_range(25.0, 70.0), rng.randf_range(0.25, 0.5), 1.0, Color.WHITE, color,
			true, 3.0, 40.0)

## Lightning between points with random midpoint jitter.
static func jag(a: Vector2, b: Vector2, rng: RandomNumberGenerator, amp := 5.0) -> PackedVector2Array:
	var out := PackedVector2Array([a])
	var n := maxi(2, int(a.distance_to(b) / 7.0))
	var perp := (b - a).normalized().orthogonal()
	for i in range(1, n):
		var t := float(i) / n
		out.append(a.lerp(b, t) + perp * rng.randf_range(-amp, amp))
	out.append(b)
	return out

# ------------------------------------------------------------------ draw --
func _draw() -> void:
	var t0 := Time.get_ticks_usec()
	_draw_main()
	PerfMeter.since("fx_draw", t0)

func _draw_main() -> void:
	for p in parts:
		if p.add:
			continue
		_draw_p(self, p)
	_draw_anims(self, false)


## The floating words, on their own layer over every sprite (words_layer). Words that pop (text's `pop`) flash
## from white to their colour inside a halo of it, TEXT_POP_HALO px out, for their first seconds.
func _draw_words() -> void:
	var ci := words_layer
	for t in texts:
		var k: float = t[3] / t[4]
		var col: Color = t[2]
		if k < 0.3:
			col.a = k / 0.3
		var at: Vector2 = t[0]
		var age: float = float(t[4]) - float(t[3])
		if float(t[6]) > age:
			var f := 1.0 - age / float(t[6])
			var halo := Color(col, 0.45 * f)
			for d: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
				PixelFont.draw_centered(ci, t[1], at.x + d.x * TEXT_POP_HALO, at.y + d.y * TEXT_POP_HALO, t[5], halo)
			col = col.lerp(Color(1, 1, 1, col.a), f)
		PixelFont.draw_centered(ci, t[1], at.x, at.y, t[5], col, Color(0.05, 0.02, 0.1, col.a))

func _draw_p(ci: CanvasItem, p: P, light := 1.0) -> void:
	var k := p.life / p.max_life
	var col := p.c1.lerp(p.c0, k)
	if not p.add:
		col *= shade
	else:
		col.a *= light
	var s := lerpf(p.size_end, p.size, k)
	if s < 0.5:
		return
	var side := ceilf(s)
	var at := (p.pos - Vector2(s, s) * 0.5).floor()
	if p.glow:
		var g := col
		g.a *= 0.25
		Sprites.rect(ci, Rect2(at - Vector2(1, 1), Vector2(side + 2.0, side + 2.0)), g)
	Sprites.rect(ci, Rect2(at, Vector2(side, side)), col)

func _draw_anims(ci: CanvasItem, add: bool) -> void:
	for a in anims:
		if a[6] != add:
			continue
		var frames: Array = a[0]
		var k: float = 1.0 - a[3] / a[4]
		var col: Color = a[5]
		if k > 0.75:
			col.a *= (1.0 - k) * 4.0
		if not add:
			col *= shade
		Sprites.draw_mid_r(ci, frames[mini(int(k * frames.size()), frames.size() - 1)], a[1], col)

## The marks on the floor. The arena calls this from its additive floor layer, under the actors.
func draw_floor(ci: CanvasItem) -> void:
	for k in marks:
		var c: Color = k[4]
		c.a *= minf(1.0, float(k[2]) / (float(k[3]) * 0.6))
		Sprites.draw_mid_r(ci, k[0], k[1], c)

func _draw_add() -> void:
	var ci := add_layer
	var flash_share := LightBudget.share(float(flashes.size()), FLASH_KNEE, FLASH_FLOOR)
	var bolt_share := LightBudget.share(float(bolts.size()), BOLT_KNEE, BOLT_FLOOR)
	var n_add := 0
	for p in parts:
		if p.add:
			n_add += 1
	var spark_share := LightBudget.share(float(n_add), SPARK_KNEE, SPARK_FLOOR)
	light_share = minf(flash_share, minf(bolt_share, spark_share))
	for f in flashes:
		var k: float = f[2] / f[3]
		var c: Color = f[4]
		c.a = 0.85 * k * flash_share
		var r: float = f[1]
		if r > 44.0:
			# The few screen-wide flashes (a nova) are wider than the biggest glow sprite. They stay thin: the
			# wizards and the horde must show through, the rings carry the blast.
			c.a = 0.22 * k * flash_share
			ci.draw_circle(f[0], r * (1.2 - 0.2 * k), c)
			c.a = 0.3 * k * flash_share
			ci.draw_circle(f[0], r * 0.45, c)
		else:
			Sprites.glow(ci, f[0], r, c)
	for c in pillars:
		var k: float = c[1] / c[2]
		var at: Vector2 = (c[0] as Vector2).floor()
		var col: Color = c[3]
		var wide: float = c[4] if c.size() > 4 else 1.0 # JUDGEMENT's column is wider and taller than a level-up's
		var tall := 54.0 * (1.0 - k * 0.4) * (1.0 + (wide - 1.0) * 0.5)
		if wide >= 2.0:
			at.y -= JUDGE_GAP # the wide column stands behind her: it starts above her head
		var hw := floorf(5.0 * wide)
		Sprites.rect(ci, Rect2(at.x - hw, at.y - tall, hw * 2.0 + 1.0, tall), Color(col, 0.16 * minf(wide, 2.0) * k))
		Sprites.rect(ci, Rect2(at.x - floorf(hw * 0.6), at.y - tall - 3, floorf(hw * 0.6) * 2.0 + 1.0, tall + 3), Color(col, minf(0.3 * wide, 0.65) * k))
		Sprites.rect(ci, Rect2(at.x - floorf(wide), at.y - tall - 6, floorf(wide) * 2.0 + 1.0, tall + 6), Color(1, 1, 1, 0.75 * k * flash_share))
	for p in parts:
		if p.add:
			_draw_p(ci, p, spark_share)
	_draw_anims(ci, true)
	for b in bolts:
		var k: float = b[1] / b[2]
		var shapes: Array = b[0]
		var lines: Array = shapes[mini(int((1.0 - k) * shapes.size()), shapes.size() - 1)]
		var fringe: Color = b[3]
		var bold: bool = b[5]
		fringe.a = (0.85 if bold else 0.4) * k * bolt_share # DIES IRAE's bolt is a thick gold band with a white core, seen over a flashing foe
		# A crowd of bolts: the band thins to one px and the white core keeps part of its light (the budget).
		var thick := 2 if bold and bolt_share >= BOLD_THIN else 1
		var core := Color(Color.WHITE.lerp(b[3], CORE_TINT * LightBudget.busy(bolt_share, BOLT_FLOOR)),
			minf(1.0, 0.4 + k) * lerpf(1.0, bolt_share, CORE_KEEP))
		var core_w := 1 if bold and bolt_share >= BOLD_THIN else 0
		for seg: PackedVector2Array in lines:
			for i in seg.size() - 1:
				Sprites.line(ci, seg[i], seg[i + 1], fringe, thick)
		for seg: PackedVector2Array in lines:
			for i in seg.size() - 1:
				Sprites.line(ci, seg[i], seg[i + 1], core, core_w)
		var nodes: PackedVector2Array = b[4]
		var node_c: Color = b[3]
		node_c.a = 0.7 * k * bolt_share
		for i in range(1, nodes.size()):
			Sprites.glow(ci, nodes[i], 5.0, node_c)
			Sprites.draw_mid(ci, "fx_core_1", nodes[i], core)
	for w in swings:
		var k: float = w[4] / w[5]
		var c: Color = w[6]
		var from: float = w[2] - w[3]
		var to: float = w[2] + w[3]
		# A wider arc (WHIRLWIND's full circle) takes more points so it stays round: 16 for CLEAVE's 100 degrees.
		var pts: int = maxi(16, int(w[3] * SWING_POINTS))
		if w[3] >= PI:
			_draw_whirl(ci, w, k)
			continue
		ci.draw_arc(w[0], w[1], from, to, pts, Color(c, 0.9 * k), 1.0 + 2.0 * k)
		ci.draw_arc(w[0], w[1] - 5.0, from, to, pts - 2, Color(c, 0.45 * k), 1.0)
		ci.draw_arc(w[0], w[1] - 10.0, from + w[3] * 0.3, to - w[3] * 0.3, pts - 6, Color(Color.WHITE, 0.3 * k), 1.0)
	for b in bands:
		_draw_band(ci, b)
	for g in glints:
		_draw_glint(ci, g)
	for r in rings:
		var k: float = 1.0 - r[3] / r[4]
		var rad: float = lerpf(r[1], r[2], 1.0 - pow(1.0 - k, 2.0))
		var c: Color = r[5]
		c.a = 1.0 - k
		if rad > 0.5:
			ci.draw_arc(r[0], rad, 0, TAU, maxi(12, int(rad)), c, r[6])


## One of THE EMPRESS's bands (see `band`): the glow between the old edge and the new, its bright outer edge running
## out over the first BAND_BLOOM of its life, a faint line on the old edge, all fading as it goes.
func _draw_band(ci: CanvasItem, b: Array) -> void:
	var k: float = 1.0 - float(b[3]) / float(b[4])
	var fade := 1.0 - k
	var r0: float = b[1]
	var out := lerpf(r0, float(b[2]), 1.0 - pow(1.0 - minf(1.0, k / BAND_BLOOM), 2.0))
	var half: float = b[6]
	var from := 0.0 if half >= PI else float(b[5]) - half
	var to := TAU if half >= PI else float(b[5]) + half
	var pts := maxi(16, int((to - from) * out * 0.5))
	var fill: Color = b[7]
	var edge: Color = b[8]
	if out - r0 >= 1.0:
		ci.draw_arc(b[0], (r0 + out) * 0.5, from, to, pts, Color(fill, 0.5 * fade), out - r0)
	ci.draw_arc(b[0], r0, from, to, pts, Color(edge, 0.7 * fade), 1.0)
	ci.draw_arc(b[0], out + 1.0, from, to, pts, Color(ArenaDrawFx.EMPRESS_SHADE, 0.7 * fade), 3.0)
	ci.draw_arc(b[0], out, from, to, pts, Color(edge, 1.0 * fade), 1.0 + fade)


## A glint (see `star_glint`): a long four-point star, gold with a cream heart, shrinking as it fades, and a short
## cross on the diagonals when bright.
func _draw_glint(ci: CanvasItem, g: Array) -> void:
	var k: float = float(g[1]) / float(g[2])
	var size: float = float(g[3]) * (0.5 + 0.5 * k)
	var at: Vector2 = (g[0] as Vector2).floor()
	var gold := Color("ffd94d", k)
	var cream := Color("fff6e0", k)
	for sgn: float in [-1.0, 1.0]:
		for ax: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
			var tip := at + ax * sgn * size
			ci.draw_line(at, tip, Color(0.12, 0.05, 0.0, 0.7 * k), 3.0)
	for sgn: float in [-1.0, 1.0]:
		for ax: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
			var tip := at + ax * sgn * size
			ci.draw_line(at, tip, gold, 2.0)
			ci.draw_line(at, at + ax * sgn * size * 0.5, cream, 1.0)
	if g[4]:
		var d := size * 0.45
		for dd: Vector2 in [Vector2(1, 1), Vector2(-1, 1)]:
			ci.draw_line(at - dd * d, at + dd * d, Color(gold, 0.7 * k), 1.0)
	ci.draw_circle(at, 2.5, cream)


## A full circle (WHIRLWIND): a faint ring and a bright blade that turns once round the wizard while it lasts, trailing
## a fading tail of arcs.
func _draw_whirl(ci: CanvasItem, w: Array, k: float) -> void:
	var c: Color = w[6]
	var born := 1.0 - k
	# A burst: the ring opens fast from the knight to her full reach (so it meets the foes as they flash), a second ring
	# follows inside it, and the blade turns once round her at the ring's edge, close behind the first hits.
	var r: float = w[1] * (0.45 + 0.55 * sqrt(minf(born * 3.0, 1.0)))
	var head: float = w[2] + born * TAU * 1.5
	ci.draw_arc(w[0], r, 0.0, TAU, maxi(24, int(r)), Color(c.lerp(Color.WHITE, 0.4), 0.85 * k), 2.0)
	ci.draw_arc(w[0], r * 0.6, 0.0, TAU, maxi(24, int(r * 0.6)), Color(c, 0.4 * k), 1.0)
	for i in WHIRL_TAIL:
		var f := 1.0 - float(i) / WHIRL_TAIL
		var to := head - i * WHIRL_STEP
		ci.draw_arc(w[0], r - 2.0 * i, to - WHIRL_STEP, to, 6, Color(c.lerp(Color.WHITE, f * 0.6), 0.95 * f * k + 0.05), 2.0 + 3.0 * f)
