class_name FieldGlade
extends Node2D
## A field's glades (rules 6, peaceful places): sheltered meadows round a pond, where nothing is born and no monster
## walks. The meadow and the clear water are the ground shader's (field/ground.gdshader greens sheltered ground from
## the terrain); this draws what stands and lives there, from `RealmLink.world().glades` (nine floats a glade: x, y,
## radius px, its pond's x, y, radius px, the pond's bay's x, y, radius px).
## Two of these are in the tree. The one under the figures draws the grass and flowers, the lily pads, the fish as
## shadows and the rings they leave, ducks, a heron, reeds, rocks, bushes, the deer and rabbits (GladeLife) and the
## trees she stands in front of. The one over them (`over`, with `under` the first) draws the trees she stands
## behind, thinned while they hide her, the birds on the wing, butterflies and fireflies.
## Where everything stands is a pure function of the field and the glade's place, the same on every client. The
## pictures are the village's (art/ui_village_<id>.png, tools/char3d village_models.py) at the heroes' scale.

const STRIDE: int = 9
## Field px per px of a village picture (the heroes' walk-strip scale), and the px of a picture under its ground point.
const K: float = 0.4667
const FOOT: float = 7.0
## The trees of each field's glades (0 THE FOOL'S ROAD .. 5 THE WORLD'S EDGE), commonest first.
const TREES: Array = [
	["tree_birch", "tree_oak_b", "tree_oak"], ["tree_oak", "tree_pine", "tree_oak_b"], ["tree_willow", "tree_birch", "tree_willow"],
	["tree_pine", "tree_pine_b", "tree_pine"], ["tree_oak_b", "tree_birch", "tree_pine_b"], ["tree_pine_b", "tree_birch", "tree_oak_b"]]
const RIM_TREES: int = 18
const BLOOMS: int = 110
const TUFTS: int = 150
const PADS: int = 10
const BUTTERFLIES: int = 4
const FIREFLIES: int = 12
## The flowers: bone white, pale gold, violet, blood red.
const BLOOM_COLS: Array[Color] = [Color(0.9, 0.88, 0.78), Color(0.86, 0.72, 0.3), Color(0.62, 0.44, 0.78), Color(0.72, 0.16, 0.2)]
const BLADE_DARK: Color = Color(0.09, 0.2, 0.1)
const BLADE_LIGHT: Color = Color(0.3, 0.46, 0.2)
const PAD_COL: Color = Color(0.13, 0.3, 0.17)
const FISH_COL: Color = Color(0.02, 0.06, 0.09, 0.55)
const RING_COL: Color = Color(0.72, 0.86, 0.9)
const BIRD_COL: Color = Color(0.26, 0.21, 0.2)
const GLOW_COL: Color = Color(0.82, 1.0, 0.5)
## Everything is a little dimmer than in the village: the fields are darker country.
const TINT: Color = Color(0.86, 0.9, 0.86)
## A tree that hides her is drawn this thin.
const HIDING_ALPHA: float = 0.45
## The life of a glade is stepped while the hero is within this of its middle (px), and its sounds heard.
const NEAR_PX: float = 760.0

var glades: PackedFloat32Array = PackedFloat32Array()
var field: int = 0
var view: Rect2 = Rect2()
var hero_at: Vector2 = Vector2.ZERO
var over: bool = false
## The layer under the figures, for the one over them: it owns the plans and the life.
var under: FieldGlade = null
## Each glade's fixed things (`plan_of`) and its creatures, made when the glades change.
var plans: Array[Dictionary] = []
var lives: Array[GladeLife] = []
var _planned: PackedFloat32Array = PackedFloat32Array()
var _planned_field: int = -1
var _tex: Dictionary = {}


## The glade `p` is in (its index), or -1.
static func glade_at(g: PackedFloat32Array, p: Vector2) -> int:
	for i in range(0, g.size() - STRIDE + 1, STRIDE):
		if p.distance_to(Vector2(g[i], g[i + 1])) <= g[i + 2]:
			@warning_ignore("integer_division")
			return i / STRIDE
	return -1


## One glade's fixed things, from its place alone. `stand`: what stands, north to south, as [id, place, mirrored,
## is a tree]; `blooms`: [place, colour, phase]; `tufts`: places; `pads`: [place, size, in flower]; `flutter`: where
## the butterflies keep; `glow`: where the fireflies keep.
static func plan_of(f: int, g: PackedFloat32Array, i: int) -> Dictionary:
	var life := GladeLife.new()
	life.setup(g, i, 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = FieldProps.hash3(f, int(life.centre.x) >> 5, int(life.centre.y) >> 5, 77)
	var kinds: Array = TREES[clampi(f, 0, TREES.size() - 1)]
	var stand: Array = []
	for t in RIM_TREES:
		var turn: float = (float(t) + rng.randf_range(-0.3, 0.3)) * TAU / float(RIM_TREES)
		var p: Vector2 = life.centre + Vector2.from_angle(turn) * life.radius * rng.randf_range(0.86, 1.0)
		var pick: float = rng.randf()
		var id: String = kinds[0] if pick < 0.5 else (kinds[1] if pick < 0.82 else kinds[2])
		# The south side is left open: every other tree there is missing, so the meadow is seen past them.
		var south: bool = sin(turn) > 0.45
		if life.wet(p, 30.0) or (south and t % 2 == 0):
			continue
		stand.append([id, p, rng.randf() < 0.5, true])
	# Willows lean over the water on the north bank.
	var lean: float = signf(life.bay.x - life.pond.x)
	for p in [life.pond + Vector2(-lean * (life.pond_r + 20.0), -life.pond_r * 0.7), life.bay + Vector2(lean * (life.bay_r + 22.0), -life.bay_r * 0.3)]:
		if not life.wet(p, 6.0):
			stand.append(["tree_willow", p, lean > 0.0, true])
	for n in 12:
		var turn: float = rng.randf() * TAU
		# The west and east shores are kept clear: a hero stands there.
		if absf(cos(turn)) > 0.86 and sin(turn) > -0.5:
			continue
		var from: Vector2 = life.pond if n < 8 or sin(turn) > 0.0 else life.bay
		var rim: float = life.pond_r if from == life.pond else life.bay_r
		var p: Vector2 = from + Vector2.from_angle(turn) * (rim + rng.randf_range(-3.0, 6.0))
		if p.distance_to(life.pond) > life.pond_r - 8.0 and p.distance_to(life.bay) > life.bay_r - 8.0:
			stand.append(["reeds", p, rng.randf() < 0.5, false])
	for n in 5:
		var p: Vector2 = life.pond + Vector2.from_angle(rng.randf_range(0.5, 2.6)) * (life.pond_r + rng.randf_range(14.0, 30.0)) if n < 2 else life.spot(0.3, 0.85)
		if not life.wet(p, 8.0):
			stand.append(["rock" if n % 2 == 0 else "rock_b", p, rng.randf() < 0.5, false])
	for n in 10:
		stand.append(["bush" if n % 3 != 0 else "bush_b", life.spot(0.55, 0.96), rng.randf() < 0.5, false])
	stand.append(["log_seat", life.pond + Vector2(-lean * 52.0, life.pond_r + 30.0), lean < 0.0, false])
	stand.append(["stump", life.spot(0.3, 0.7), false, false])
	stand.sort_custom(func(a: Array, b: Array) -> bool: return (a[1] as Vector2).y < (b[1] as Vector2).y)
	var blooms: Array = []
	var tufts := PackedVector2Array()
	for n in BLOOMS + TUFTS:
		var p: Vector2 = life.centre + Vector2.from_angle(rng.randf() * TAU) * life.radius * sqrt(rng.randf()) * 0.98
		if life.wet(p, 3.0):
			continue
		if n < BLOOMS:
			blooms.append([p.round(), rng.randi() % BLOOM_COLS.size(), rng.randf() * 10.0])
		else:
			tufts.append(p.round())
	var pads: Array = []
	for n in PADS:
		var from: Vector2 = life.pond if n < 7 else life.bay
		var reach: float = (life.pond_r if n < 7 else life.bay_r) - 14.0
		pads.append([(from + Vector2.from_angle(rng.randf() * TAU) * reach * rng.randf_range(0.2, 0.95)).round(), rng.randf_range(3.5, 6.5), rng.randf() < 0.3])
	var flutter := PackedVector2Array()
	for n in BUTTERFLIES:
		flutter.append(life.spot(0.2, 0.8))
	var glow := PackedVector2Array()
	for n in FIREFLIES:
		glow.append(life.centre + Vector2.from_angle(rng.randf() * TAU) * life.radius * rng.randf_range(0.6, 0.98))
	return {"stand": stand, "blooms": blooms, "tufts": tufts, "pads": pads, "flutter": flutter, "glow": glow}


## Takes the field's glades; the plans and the life are made again only when they change.
func set_glades(g: PackedFloat32Array, f: int) -> void:
	glades = g
	field = f
	if g == _planned and f == _planned_field:
		return
	_planned = g
	_planned_field = f
	plans.clear()
	lives.clear()
	for i in range(0, g.size() - STRIDE + 1, STRIDE):
		var plan: Dictionary = plan_of(f, g, i)
		var life := GladeLife.new()
		life.setup(g, i, FieldProps.hash3(f, int(g[i]) >> 5, int(g[i + 1]) >> 5, 78))
		# The flock flies to the top of the first tree well away from where it feeds.
		for s in plan["stand"]:
			if bool(s[3]) and (s[1] as Vector2).distance_to(life.flock_home) > 140.0:
				life.flock_perch = (s[1] as Vector2) + Vector2(0.0, -_size(String(s[0])).y * 0.62)
				break
		plans.append(plan)
		lives.append(life)


## Steps the creatures of the glades near her. Returns the times a flock rose in this step (the sound asks).
func step(delta: float) -> int:
	var rose: int = 0
	for life in lives:
		if life.centre.distance_to(hero_at) > NEAR_PX:
			continue
		var before: int = life.risen
		life.step(delta, hero_at)
		rose += life.risen - before
	return rose


func _pic(id: String) -> Texture2D:
	if not _tex.has(id):
		var path: String = "res://art/ui_village_%s.png" % id
		_tex[id] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _tex[id]


## A picture's size in field px (zero with no file).
func _size(id: String) -> Vector2:
	var t: Texture2D = _pic(id)
	return t.get_size() * K if t != null else Vector2.ZERO


## Stands the picture `id` on `p`, over a soft shadow; `size_k` shrinks it (the fawn).
func _stand(id: String, p: Vector2, flip: bool, tint: Color = TINT, size_k: float = 1.0) -> void:
	var t: Texture2D = _pic(id)
	if t == null:
		return
	var sz: Vector2 = t.get_size() * K * size_k
	draw_set_transform(p + Vector2(0.0, 1.0), 0.0, Vector2(1.0, 0.3))
	draw_circle(Vector2.ZERO, sz.x * 0.34, Color(0, 0, 0, 0.22 * tint.a))
	draw_set_transform(Vector2.ZERO)
	# A negative width mirrors the picture where it stands.
	draw_texture_rect(t, Rect2(p - Vector2(sz.x * 0.5, sz.y - FOOT * K * size_k), Vector2(-sz.x if flip else sz.x, sz.y)), false, tint)


func _draw() -> void:
	var src: FieldGlade = under if over else self
	if src == null:
		return
	var wall: float = float(Time.get_ticks_msec()) / 1000.0
	for i in src.plans.size():
		var life: GladeLife = src.lives[i]
		if not view.grow(life.radius + 140.0).has_point(life.centre):
			continue
		if over:
			_draw_over(src.plans[i], life, wall)
		else:
			_draw_under(src.plans[i], life, wall)


func _draw_under(plan: Dictionary, life: GladeLife, wall: float) -> void:
	var near: Rect2 = view.grow(10.0)
	for p in plan["tufts"] as PackedVector2Array:
		if near.has_point(p):
			draw_rect(Rect2(p + Vector2(-2, -2), Vector2(1, 2)), BLADE_DARK)
			draw_rect(Rect2(p + Vector2(0, -4), Vector2(1, 4)), BLADE_LIGHT)
			draw_rect(Rect2(p + Vector2(2, -3), Vector2(1, 3)), BLADE_DARK)
	for b in plan["blooms"]:
		var p: Vector2 = b[0]
		if near.has_point(p):
			# The wind leans a flower's head a px now and then.
			var sway: float = roundf(sin(wall * 1.1 + float(b[2])) * 0.7)
			draw_rect(Rect2(p + Vector2(0, -3), Vector2(1, 3)), BLADE_DARK)
			draw_rect(Rect2(p + Vector2(-1 + sway, -5), Vector2(3, 2)), BLOOM_COLS[int(b[1])])
			draw_rect(Rect2(p + Vector2(sway, -5), Vector2(1, 1)), Color(0.98, 0.9, 0.55))
	_draw_water(plan, life, wall)
	# What stands, north to south, the creatures among it; a tree south of her waits for the layer over the figures.
	var rows: Array = []
	for s in plan["stand"]:
		if not (bool(s[3]) and (s[1] as Vector2).y > hero_at.y):
			rows.append([(s[1] as Vector2).y, s, null])
	for b in life.beasts:
		rows.append([(b["at"] as Vector2).y, null, b])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for r in rows:
		if r[1] != null:
			var s: Array = r[1]
			if view.grow(120.0).has_point(s[1]):
				_stand(String(s[0]), s[1], bool(s[2]))
		else:
			_draw_beast(r[2], wall)
	for n in life.flock.size():
		var pose: Array = life.bird_at(n, wall)
		if not bool(pose[1]) and life.flock_state != 2:
			_bird(pose[0], false, bool(pose[2]), wall + float(n))


## The pond's own life, under everything that stands: lily pads, fish as shadows, the rings they leave, ducks and
## the ripples round them, a heron in the bay, dragonflies.
func _draw_water(plan: Dictionary, life: GladeLife, wall: float) -> void:
	for n in GladeLife.FISH:
		var p: Vector2 = life.fish_at(n, wall).round()
		var s: float = 1.0 if life.fish_at(n, wall + 0.2).x > p.x else -1.0
		var wag: float = roundf(sin(wall * 7.0 + float(n) * 2.0))
		draw_rect(Rect2(p + Vector2(-4, -1), Vector2(8, 2)), FISH_COL)
		draw_rect(Rect2(p + Vector2(-2, -2), Vector2(5, 4)), FISH_COL)
		draw_rect(Rect2(p + Vector2(-6.0 * s - (1.0 if s > 0.0 else 0.0), -2.0 + wag), Vector2(2, 3)), FISH_COL)
		var ring: Array = life.fish_ring(n, wall)
		if float(ring[1]) < 1.6:
			var k: float = float(ring[1]) / 1.6
			draw_set_transform(ring[0], 0.0, Vector2(1.0, 0.45))
			draw_arc(Vector2.ZERO, 3.0 + 15.0 * k, 0.0, TAU, 20, Color(RING_COL.r, RING_COL.g, RING_COL.b, 0.55 * (1.0 - k)), 1.0)
			draw_arc(Vector2.ZERO, 1.0 + 8.0 * k, 0.0, TAU, 16, Color(RING_COL.r, RING_COL.g, RING_COL.b, 0.35 * (1.0 - k)), 1.0)
			draw_set_transform(Vector2.ZERO)
	for pad in plan["pads"]:
		var p: Vector2 = pad[0]
		var r: float = pad[1]
		draw_set_transform(p + Vector2(0.0, roundf(sin(wall * 0.8 + p.x) * 0.6)), 0.0, Vector2(1.0, 0.55))
		draw_circle(Vector2.ZERO, r, PAD_COL)
		draw_circle(Vector2(-r * 0.3, -r * 0.2), r * 0.45, PAD_COL.lightened(0.12))
		draw_set_transform(Vector2.ZERO)
		if bool(pad[2]):
			draw_rect(Rect2(p + Vector2(-1, -2), Vector2(3, 2)), Color(0.92, 0.86, 0.88))
			draw_rect(Rect2(p + Vector2(0, -2), Vector2(1, 1)), Color(0.95, 0.75, 0.4))
	for n in GladeLife.DUCKS:
		var d: Array = life.duck_at(n, wall)
		var p: Vector2 = d[0]
		draw_set_transform(p + Vector2(0, 2), 0.0, Vector2(1.0, 0.4))
		draw_arc(Vector2.ZERO, 8.0 + 2.0 * sin(wall * 2.0 + float(n)), 0.0, TAU, 16, Color(RING_COL.r, RING_COL.g, RING_COL.b, 0.3), 1.0)
		draw_set_transform(Vector2.ZERO)
		_stand("duck", p + Vector2(0.0, roundf(sin(wall * 1.3 + float(n))) * 0.5), bool(d[1]))
	var lean: float = signf(life.bay.x - life.pond.x)
	_stand("heron", life.bay + Vector2(lean * (life.bay_r - 20.0), -life.bay_r * 0.35), lean > 0.0)
	for n in 2:
		var p: Vector2 = life.dragonfly_at(n, wall).round()
		draw_rect(Rect2(p + Vector2(-2, 0), Vector2(5, 1)), Color(0.25, 0.75, 0.8))
		if int(wall * 20.0) % 2 == 0:
			draw_rect(Rect2(p + Vector2(-1, -2), Vector2(3, 5)), Color(0.85, 0.95, 1.0, 0.35))


func _draw_beast(b: Dictionary, wall: float) -> void:
	var p: Vector2 = b["at"]
	if not view.grow(60.0).has_point(p):
		return
	var moving: bool = int(b["mode"]) != 0
	var beat: float = wall + float(b["ph"])
	if int(b["kind"]) == GladeLife.RABBIT:
		# A rabbit sits up, or goes in low arcs.
		var hop: float = absf(sin(beat * 9.0)) * 4.0 if moving else 0.0
		_stand("rabbit_b" if moving else "rabbit_a", p - Vector2(0.0, hop), bool(b["flip"]))
		return
	var id: String = "deer_g" if bool(b["graze"]) else "deer_a"
	if moving:
		id = "deer_a" if int(beat * (9.0 if int(b["mode"]) == 2 else 4.0)) % 2 == 0 else "deer_b"
	_stand(id, p, bool(b["flip"]), TINT, 0.68 if int(b["kind"]) == GladeLife.FAWN else 1.0)


## A small bird, a few px, drawn by hand: on the ground it stands and pecks, on the wing its wings beat.
func _bird(p: Vector2, flying: bool, west: bool, beat: float) -> void:
	p = p.round()
	if flying:
		var up: bool = int(beat * 11.0) % 2 == 0
		draw_rect(Rect2(p + Vector2(-2, -1), Vector2(4, 2)), BIRD_COL)
		draw_rect(Rect2(p + Vector2(-4, -4 if up else 1), Vector2(3, 2)), BIRD_COL)
		draw_rect(Rect2(p + Vector2(1, -4 if up else 1), Vector2(3, 2)), BIRD_COL)
		return
	draw_rect(Rect2(p + Vector2(-2, -3), Vector2(4, 3)), BIRD_COL)
	draw_rect(Rect2(p + Vector2(-3.0 if west else 1.0, -5), Vector2(2, 2)), BIRD_COL)
	draw_rect(Rect2(p + Vector2(-2, -1), Vector2(4, 1)), Color(0.52, 0.42, 0.34))
	draw_rect(Rect2(p + Vector2(-4.0 if west else 3.0, -4), Vector2(1, 1)), Color(0.82, 0.62, 0.22))


func _draw_over(plan: Dictionary, life: GladeLife, wall: float) -> void:
	var body: Vector2 = hero_at + Vector2(0.0, -18.0)
	for s in plan["stand"]:
		var p: Vector2 = s[1]
		if not bool(s[3]) or p.y <= hero_at.y or not view.grow(120.0).has_point(p):
			continue
		var sz: Vector2 = _size(String(s[0]))
		var hides: bool = Rect2(p.x - sz.x * 0.42, p.y - sz.y, sz.x * 0.84, sz.y * 0.86).has_point(body)
		_stand(String(s[0]), p, bool(s[2]), Color(TINT.r, TINT.g, TINT.b, HIDING_ALPHA) if hides else TINT)
	for n in life.flock.size():
		var pose: Array = life.bird_at(n, wall)
		if bool(pose[1]) or life.flock_state == 2:
			_bird(pose[0], bool(pose[1]), bool(pose[2]), wall + float(n))
	var flutter: PackedVector2Array = plan["flutter"]
	for n in flutter.size():
		var ph: float = float(n) * 2.3
		var p: Vector2 = (flutter[n] + Vector2(sin(wall * 0.9 + ph) * 24.0 + sin(wall * 2.3 + ph) * 6.0, cos(wall * 0.7 + ph) * 12.0 - 10.0)).round()
		var col: Color = BLOOM_COLS[n % BLOOM_COLS.size()]
		var open: bool = int(wall * 9.0 + ph) % 2 == 0
		draw_rect(Rect2(p + Vector2(-2 if open else -1, -1), Vector2(2 if open else 1, 2)), col)
		draw_rect(Rect2(p + Vector2(1, -1), Vector2(2 if open else 1, 2)), col)
		draw_rect(Rect2(p, Vector2(1, 2)), BIRD_COL)
	var glow: PackedVector2Array = plan["glow"]
	for n in glow.size():
		var ph: float = float(n) * 1.7
		var lit: float = maxf(0.0, sin(wall * 1.1 + ph))
		if lit < 0.05:
			continue
		var p: Vector2 = (glow[n] + Vector2(sin(wall * 0.4 + ph) * 16.0, cos(wall * 0.31 + ph * 1.7) * 10.0 - 14.0)).round()
		draw_rect(Rect2(p + Vector2(-1, -1), Vector2(3, 3)), Color(GLOW_COL.r, GLOW_COL.g, GLOW_COL.b, 0.22 * lit))
		draw_rect(Rect2(p, Vector2(1, 1)), Color(GLOW_COL.r, GLOW_COL.g, GLOW_COL.b, lit))
