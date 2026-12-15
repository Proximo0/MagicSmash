class_name HomeDraw
extends RefCounted
## What the town screen draws for a place other than the plaza: the floor's colour, the fires, a house's furniture.
## Furniture and plaques use their rendered pictures (ui_home_*.png, see HomeMap.thing_art) and fall back to flat stand-ins
## drawn by code in the dark frame style (`UiArt.texture("home_...")`) where a file is missing.

## Picture pixels south of a cell's centre that a standing thing's bottom edge sits (its depth key too).
const THING_BASE: float = 14.0
## The pieces that give light of their own (a glow added over the night): kind -> [radius world px, warmth].
const LIGHTS: Dictionary = {8: [64.0, 1.0], 9: [34.0, 0.8], 10: [44.0, 1.0], 15: [30.0, 0.5], 18: [36.0, 0.8]}
## Sparks over a lit fire: how many, how high they rise (screen px) and how long each lives (s).
const EMBER_COUNT: int = 10
const EMBER_RISE: float = 90.0
const EMBER_LIFE_S: float = 1.6


## The tint of the floor tile at `wp` for a place, or null for the plaza (which the town screen draws itself).
static func floor_tint(place: Array, wp: Vector2) -> Variant:
	match int(place[0]):
		HomeMap.TAVERN:
			return Color(0.16, 0.11, 0.07)
		HomeMap.MARKET:
			return Color(0.12, 0.14, 0.11)
		HomeMap.YARD:
			return Color(0.2, 0.17, 0.11)
		HomeMap.GUILD_HALL:
			return Color(0.13, 0.1, 0.17)
		HomeMap.STREET:
			# A cobbled lane down the middle, dark ground either side.
			return Color(0.17, 0.155, 0.15) if absf(wp.y - 2048.0) < 330.0 else Color(0.07, 0.065, 0.06)
		HomeMap.HOUSE:
			var inside: bool = wp.x >= HomeMap.GRID_ORIGIN and wp.x < HomeMap.GRID_ORIGIN + HomeMap.GRID * HomeMap.CELL_PX and wp.y >= HomeMap.GRID_ORIGIN and wp.y < HomeMap.GRID_ORIGIN + HomeMap.GRID * HomeMap.CELL_PX
			if not inside:
				return Color(0.05, 0.045, 0.05)
			# Planks in rows a tile high, each row a shade of its own.
			var row: int = int(wp.y / 64.0)
			var sh: float = 0.025 * float((row * 7) % 4)
			return Color(0.18 + sh, 0.125 + sh * 0.7, 0.075 + sh * 0.4)
	return null


## Fires, and a house's grid and furniture, over the floor and under the heroes.
static func props(t: TownScreen) -> void:
	var place: Array = t.shell.place
	var kind: int = int(place[0])
	if kind == HomeMap.HOUSE:
		_house(t)
	var items: Array = t.shell.house.get("items", []) if kind == HomeMap.HOUSE else []
	for f in HomeMap.fires_here(place, items):
		_fire(t, f)
	if kind == HomeMap.TAVERN:
		for p in [Vector2(1500, 1700), Vector2(2600, 1700), Vector2(1500, 2500), Vector2(2600, 2500)]:
			var c: Vector2 = t.w2s(p)
			t.draw_circle(c, 46.0 * TownScreen.ZOOM * 0.6, Color(0.24, 0.16, 0.09))
			t.draw_arc(c, 46.0 * TownScreen.ZOOM * 0.6, 0.0, TAU, 20, UiKit.GOLD_DIM, 1.0)


static func _fire(t: TownScreen, at: Vector2) -> void:
	var c: Vector2 = t.w2s(at)
	var fl: float = 0.85 + 0.15 * sin(t._clock * 8.0 + at.x)
	t.draw_circle(c, 40.0 * TownScreen.ZOOM * fl, Color(0.9, 0.5, 0.1, 0.07))
	if UiArt.has_file("town_brazier"):
		return
	t.draw_circle(c, 14.0 * TownScreen.ZOOM, Color(0.1, 0.08, 0.08))
	t.draw_arc(c, 14.0 * TownScreen.ZOOM, 0.0, TAU, 20, UiKit.GOLD_DIM, 1.5)
	t.draw_colored_polygon(PackedVector2Array([c + Vector2(-8, 3), c + Vector2(0, -22 * fl), c + Vector2(8, 3)]), Color(0.85, 0.32, 0.08, 0.9))
	t.draw_colored_polygon(PackedVector2Array([c + Vector2(-3, 3), c + Vector2(0, -10 * fl), c + Vector2(3, 3)]), Color(1.0, 0.8, 0.3))


## The brazier picture of a fire to sit at (ui_town_brazier.png, standing on the fire's point); drawn in the town's
## depth order. Without the picture `_fire` has drawn the old stand-in.
static func fire_picture(t: TownScreen, at: Vector2) -> void:
	if not UiArt.has_file("town_brazier"):
		return
	if int(t.shell.place[0]) == HomeMap.HOUSE and UiArt.has_file("home_hearth"):
		return		# a house's fire is its hearth's own picture
	var tex: Texture2D = UiArt.texture("town_brazier", 96)
	var ps: Vector2 = tex.get_size() * TownScreen.PIC_K * TownScreen.ZOOM
	var c: Vector2 = t.w2s(at)
	t.draw_texture_rect(tex, Rect2(Vector2(c.x - ps.x / 2.0, c.y + 8.0 * TownScreen.ZOOM - ps.y), ps), false)
	flame_life(t, Vector2(c.x, c.y + 8.0 * TownScreen.ZOOM - ps.y * 0.7), ps.x * 0.36, at.x, 0.8)


## A lit fire's life over its picture: a warm pulse on the flames and sparks drifting up from `top` (screen px),
## spread `wide` px, each on its own beat from `seed`; `k` scales the count and the rise (a brazier is smaller).
static func flame_life(t: CanvasItem, top: Vector2, wide: float, seed: float, k: float = 1.0) -> void:
	var clock: float = float(t.get("_clock"))
	var pulse: float = 0.5 + 0.5 * sin(clock * 9.0 + seed) * sin(clock * 5.3 + seed * 0.7)
	t.draw_circle(top + Vector2(0, wide * 0.6), wide * 1.4, Color(1.0, 0.55, 0.15, 0.04 + 0.06 * pulse))
	t.draw_circle(top + Vector2(0, wide * 0.7), wide * 0.8, Color(1.0, 0.8, 0.4, 0.05 + 0.08 * pulse))
	var n: int = maxi(roundi(EMBER_COUNT * k), 2)
	for i in n:
		var beat: float = fmod(seed * 0.013 + float(i) * 0.618, 1.0)
		var age: float = fmod(clock / EMBER_LIFE_S + beat, 1.0)
		var sway: float = sin(clock * 2.1 + float(i) * 1.7 + seed) * 6.0 * age
		var x0: float = (fmod(float(i) * 0.4142 + floor(clock / EMBER_LIFE_S + beat) * 0.317, 1.0) - 0.5) * wide
		var p := top + Vector2(x0 + sway, -age * EMBER_RISE * k)
		var col: Color = Color(1.0, 0.95, 0.6).lerp(Color(1.0, 0.35, 0.08), age)
		col.a = 1.0 - age * age
		var sz: float = (2.0 if age < 0.5 else 1.0) * TownScreen.ZOOM
		t.draw_rect(Rect2(p.round(), Vector2(sz, sz)), col)


static func _house(t: TownScreen) -> void:
	var size: float = HomeMap.GRID * HomeMap.CELL_PX * TownScreen.ZOOM
	var o: Vector2 = t.w2s(Vector2(HomeMap.GRID_ORIGIN, HomeMap.GRID_ORIGIN))
	var cell: float = HomeMap.CELL_PX * TownScreen.ZOOM
	# The walls: dark stone round the floor, a timber post every third cell, the north wall taller (it faces her).
	var wall: float = 28.0 * TownScreen.ZOOM
	var north: float = 64.0 * TownScreen.ZOOM
	var stone := Color(0.1, 0.085, 0.085)
	t.draw_rect(Rect2(o + Vector2(-wall, -north), Vector2(size + 2 * wall, north)), stone)
	t.draw_rect(Rect2(o + Vector2(-wall, size), Vector2(size + 2 * wall, wall)), stone)
	t.draw_rect(Rect2(o + Vector2(-wall, 0), Vector2(wall, size)), stone)
	t.draw_rect(Rect2(o + Vector2(size, 0), Vector2(wall, size)), stone)
	for i in range(0, HomeMap.GRID + 1, 3):
		t.draw_rect(Rect2(o + Vector2(i * cell - 5.0 * TownScreen.ZOOM, -north), Vector2(10.0 * TownScreen.ZOOM, north)), Color(0.22, 0.14, 0.08))
	# Two narrow windows in the north wall, a cold light through each.
	for wx in [2.5, 7.5]:
		var wr := Rect2(o + Vector2(wx * cell - 10.0 * TownScreen.ZOOM, -north + 12.0 * TownScreen.ZOOM), Vector2(20, 34) * TownScreen.ZOOM)
		t.draw_rect(wr, Color(0.2, 0.26, 0.32))
		t.draw_rect(wr, Color(0.04, 0.03, 0.03), false, 2.0)
		t.draw_colored_polygon(PackedVector2Array([Vector2(wr.position.x, o.y), Vector2(wr.end.x, o.y), Vector2(wr.end.x + 30 * TownScreen.ZOOM, o.y + 90 * TownScreen.ZOOM), Vector2(wr.position.x + 30 * TownScreen.ZOOM, o.y + 90 * TownScreen.ZOOM)]), Color(0.5, 0.6, 0.7, 0.05))
	t.draw_rect(Rect2(o + Vector2(-wall, -north), Vector2(size + 2 * wall, size + north + wall)), UiKit.GOLD_DIM, false, 2.0)
	t.draw_rect(Rect2(o, Vector2(size, size)), Color(0, 0, 0, 0.5), false, 2.0)
	# Plank seams: the end of a plank every few cells, staggered by row.
	for row in HomeMap.GRID * 2:
		var y: float = o.y + row * cell / 2.0
		t.draw_line(Vector2(o.x, y), Vector2(o.x + size, y), Color(0, 0, 0, 0.3), 1.0)
		for k in range((row * 3) % 5, HomeMap.GRID, 4):
			t.draw_line(Vector2(o.x + k * cell, y), Vector2(o.x + k * cell, y + cell / 2.0), Color(0, 0, 0, 0.25), 1.0)
	var floor_no: int = t.floor_no
	for it in t.shell.house.get("items", []):
		var slot: int = int(it["slot"])
		if slot / (HomeMap.GRID * HomeMap.GRID) != floor_no:
			continue
		var base: int = int(it["base"])
		if UiArt.has_file(HomeMap.thing_art(base)):
			if HomeMap.is_flat(base):
				thing_picture(t, it)
			continue		# the rest are drawn with the heroes, by depth (`depth_things`)
		draw_thing(t, base, int(it["rarity"]), t.w2s(HomeMap.cell_px(slot)), cell * 0.78)


## The house's rugs on the floor she is on, drawn on `c` under everything else.
static func flat_things(t: TownScreen, c: CanvasItem) -> void:
	if int(t.shell.place[0]) != HomeMap.HOUSE:
		return
	for it in t.shell.house.get("items", []):
		var slot: int = int(it["slot"])
		if slot / (HomeMap.GRID * HomeMap.GRID) == t.floor_no and HomeMap.is_flat(int(it["base"])) and UiArt.has_file(HomeMap.thing_art(int(it["base"]))):
			thing_picture(t, it, c)


## The glow a house's fires and lamps add over the night (VillageView's glow sheet).
static func thing_glows(t: TownScreen, c: CanvasItem, glow: Texture2D, fire_k: float) -> void:
	if int(t.shell.place[0]) != HomeMap.HOUSE:
		return
	for it in t.shell.house.get("items", []):
		var slot: int = int(it["slot"])
		var k: int = int(it["base"]) - HomeMap.FURNITURE_BASE
		if slot / (HomeMap.GRID * HomeMap.GRID) != t.floor_no or not LIGHTS.has(k):
			continue
		var rad: float = float(LIGHTS[k][0]) * (0.94 + 0.08 * fire_k)
		var p: Vector2 = t.w2s(HomeMap.cell_px(slot) + Vector2(0, -6))
		var warm: float = float(LIGHTS[k][1])
		c.draw_texture_rect(glow, Rect2(p - Vector2(rad, rad) * TownScreen.ZOOM, Vector2(rad, rad) * 2.0 * TownScreen.ZOOM), false, Color(1.0, 0.45 + 0.25 * (1.0 - warm), 0.16 + 0.3 * (1.0 - warm), 0.3 * fire_k))


## The house's pictured things (not rugs) on this floor as [ground y, item], for the town's depth-ordered list.
static func depth_things(t: TownScreen) -> Array:
	var out: Array = []
	if int(t.shell.place[0]) != HomeMap.HOUSE:
		return out
	for it in t.shell.house.get("items", []):
		var slot: int = int(it["slot"])
		var base: int = int(it["base"])
		if slot / (HomeMap.GRID * HomeMap.GRID) != t.floor_no or HomeMap.is_flat(base) or not UiArt.has_file(HomeMap.thing_art(base)):
			continue
		out.append([HomeMap.cell_px(slot).y + THING_BASE, it])
	return out


## A thing's picture at its own size (a pixel as big as a hero's), standing on its cell's centre, turned as she set it
## (HomeMap.turned_art), on `ci` (the town screen when null). A TROPHY WALL wears the house's plaques.
static func thing_picture(t: TownScreen, it: Dictionary, ci: CanvasItem = null, tint: Color = Color.WHITE, turn: int = -1) -> void:
	var on: CanvasItem = t if ci == null else ci
	var base: int = int(it["base"])
	var q: int = turn if turn >= 0 else int((t.shell.house.get("turns", {}) as Dictionary).get(int(it.get("id", 0)), 0))
	var art: Array = HomeMap.turned_art(base, q)
	var tex: Texture2D = UiArt.texture(String(art[0]), 96)
	var ps: Vector2 = tex.get_size() * TownScreen.PIC_K * TownScreen.ZOOM
	var c: Vector2 = t.w2s(HomeMap.cell_px(int(it["slot"]))).round()
	var bottom: float = c.y + THING_BASE * TownScreen.ZOOM
	var r := Rect2(Vector2(c.x - ps.x / 2.0, bottom - ps.y), ps)
	on.draw_texture_rect(tex, Rect2(r.position + Vector2(r.size.x if bool(art[1]) else 0.0, 0.0), Vector2(-r.size.x if bool(art[1]) else r.size.x, r.size.y)), false, tint)
	if base == HomeMap.FURNITURE_BASE + HomeMap.TROPHY_WALL:
		_plaques_on(t, on, r)


## The house's plaques, small, on a trophy wall's hooks (three to a row, two rows).
static func _plaques_on(t: TownScreen, on: CanvasItem, r: Rect2) -> void:
	var n: int = 0
	for it in t.shell.house.get("items", []):
		var b: int = int(it["base"])
		if b < HomeMap.TROPHY_BASE or n >= 6:
			continue
		var pc: Vector2 = r.position + Vector2(r.size.x * (0.25 + 0.25 * float(n % 3)), r.size.y * (0.4 + 0.24 * float(n / 3)))
		var tex: Texture2D = UiArt.texture(HomeMap.thing_art(b), 96)
		var s: float = r.size.x * 0.2
		var k: float = s / maxf(tex.get_width(), tex.get_height())
		on.draw_texture_rect(tex, Rect2(pc - tex.get_size() * k / 2.0, tex.get_size() * k), false)
		n += 1


## One piece of furniture or a plaque, centred at `c`, fitted in `s` px (the panel's cells and list). Its picture when
## the file is there, else the flat stand-in with a rarity frame.
static func draw_thing(ci: CanvasItem, base: int, rarity: int, c: Vector2, s: float) -> void:
	var name: String = HomeMap.thing_art(base)
	if UiArt.has_file(name):
		var tex: Texture2D = UiArt.texture(name, 96)
		var k: float = minf(2.0, minf(s / tex.get_width(), s / tex.get_height()))
		var ps: Vector2 = tex.get_size() * k
		ci.draw_texture_rect(tex, Rect2(c - ps / 2.0, ps), false)
		ci.draw_line(Vector2(c.x - s / 4.0, c.y + s / 2.0 - 1.0), Vector2(c.x + s / 4.0, c.y + s / 2.0 - 1.0), GameNames.rarity_colour(rarity), 2.0)
		return
	var r := Rect2(c - Vector2(s, s) / 2.0, Vector2(s, s))
	ci.draw_texture_rect(UiArt.texture(name, 48, GameNames.rarity_colour(rarity).darkened(0.35)), r, false)
	ci.draw_rect(r, GameNames.rarity_colour(rarity), false, 1.0)
