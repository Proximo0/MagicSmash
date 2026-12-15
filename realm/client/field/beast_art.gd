class_name BeastArt
extends RefCounted
## The stable's mounts and pets (realm_core::tables::beasts, read through RealmLink.stable_rows): their rows and
## their pictures (tools/char3d/beasts2d.py: `mount_<art>_walk.png`, `pet_<art>_walk.png` and `_idle.png`, each
## with a `_walk.json`), and how one is drawn over a hero or at her heel. FieldBeasts draws them in the field, the
## town screen in town, the stable panel in its list: all through here.

## A rider's hips over her feet, in sprite px of her race's pictures (FieldArt.RACES order: human, elf, dwarf,
## orc, halfling), measured off the stills: half her height, a little less.
const RIDER_HIP: Array[float] = [26.0, 29.0, 21.0, 33.0, 16.0]
## The store's number of pet 1 is PET_BEAST + 1.
const PET_BEAST: int = 100
## Ways a beast comes (the core's FROM_*), in the stable's words.
const FROM_STABLE: int = 0
const FROM_ELITE: int = 1
const FROM_BOSS: int = 2
const FROM_BESTIARY: int = 3
## A pet walks this far behind her (field px) and keeps to her side a little, and catches up at this rate.
const PET_BEHIND: float = 15.0
const PET_SIDE: float = 5.0
const PET_CATCH: float = 4.0
## A pet farther than this from its place jumps to it (she went through the gate, or came in).
const PET_SNAP: float = 160.0
## A mount comes in over the summon: drawn from this alpha up.
const SUMMON_ALPHA: float = 0.25
## The core's summon in ticks (RIDE_SUMMON_TICKS), for how far it has come.
const SUMMON_TICKS: float = 30.0

static var _rows: Array = []
static var _entries: Dictionary = {}


## Every beast, mounts then pets: dictionaries of RealmLink.stable_rows (beast, id, pet, name, rarity, speed, from,
## n, art, about).
static func rows() -> Array:
	if _rows.is_empty():
		_rows = RealmLink.stable_rows()
	return _rows


static func mounts() -> Array:
	return rows().filter(func(r: Dictionary) -> bool: return not bool(r["pet"]))


static func pets() -> Array:
	return rows().filter(func(r: Dictionary) -> bool: return bool(r["pet"]))


## A mount's row (1..), or {}.
static func mount_row(m: int) -> Dictionary:
	var all: Array = mounts()
	return all[m - 1] if m >= 1 and m <= all.size() else {}


static func pet_row(p: int) -> Dictionary:
	var all: Array = pets()
	return all[p - 1] if p >= 1 and p <= all.size() else {}


## A beast's row by the store's number.
static func beast_row(beast: int) -> Dictionary:
	return pet_row(beast - PET_BEAST) if beast > PET_BEAST else mount_row(beast)


## How a beast comes, in a line: "THE STABLE MASTER: 5000 COIN", "ELITES: 1 IN 800" ...
static func way(r: Dictionary) -> String:
	var n: int = int(r.get("n", 0))
	match int(r.get("from", 0)):
		FROM_STABLE:
			return "THE STABLE MASTER SELLS IT: %s COIN" % GameNames.commas(n)
		FROM_ELITE:
			return "AN ELITE'S KILL: 1 IN %s" % GameNames.commas(n)
		FROM_BOSS:
			return "A BOSS'S CHEST: 1 IN %s" % GameNames.commas(n)
		_:
			return "THE BESTIARY: %s KILLS IN ALL" % GameNames.commas(n)


## The pictures of a mount (1..) or a pet: {tex (walk strip), still, idle, n, idle_n, fps, scale, saddle (Array of
## [x, y] a frame), saddle_still, veil, glow, flies}; {} without pictures.
static func entry(art_key: String) -> Dictionary:
	if _entries.has(art_key):
		return _entries[art_key]
	var e: Dictionary = {}
	var walk: String = "res://art/%s_walk.png" % art_key
	if ResourceLoader.exists(walk):
		var side: Dictionary = {}
		var path: String = "res://art/%s_walk.json" % art_key
		if FileAccess.file_exists(path):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary:
				side = d
		var tex: Texture2D = load(walk) as Texture2D
		e = {"tex": tex, "n": maxi(int(side.get("frames", 8)), 1), "fps": float(side.get("fps", 10.0)), "scale": float(side.get("scale", FieldArt.WALK_SCALE)),
			"saddle": side.get("saddle", []), "saddle_still": side.get("saddle_still", [0, 0]), "veil": int(side.get("veil", 0)),
			"glow": int(side.get("glow", 0)), "flies": int(side.get("flies", 0)), "idle_n": maxi(int(side.get("idle_frames", 1)), 1)}
		e["still"] = load("res://art/%s.png" % art_key) as Texture2D if ResourceLoader.exists("res://art/%s.png" % art_key) else tex
		var idle: String = "res://art/%s_idle.png" % art_key
		e["idle"] = load(idle) as Texture2D if ResourceLoader.exists(idle) else null
	_entries[art_key] = e
	return e


static func mount_entry(m: int) -> Dictionary:
	var r: Dictionary = mount_row(m)
	return {} if r.is_empty() else entry("mount_" + String(r["art"]))


static func pet_entry(p: int) -> Dictionary:
	var r: Dictionary = pet_row(p)
	return {} if r.is_empty() else entry("pet_" + String(r["art"]))


## Where a rider of `race` sits on mount `m`, in field px over her feet (x forward, y up), standing still.
static func lift(m: int, race: int) -> Vector2:
	var e: Dictionary = mount_entry(m)
	if e.is_empty():
		return Vector2.ZERO
	var s: Array = e["saddle_still"]
	var sc: float = float(e["scale"])
	return Vector2(float(s[0]), float(s[1]) - RIDER_HIP[clampi(race, 0, RIDER_HIP.size() - 1)]) * sc


## The lifts of every mount and race, for RealmLink.set_ride_lifts (the other heroes' figures).
static func lifts() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for m in range(1, mounts().size() + 1):
		for race in RIDER_HIP.size():
			var v: Vector2 = lift(m, race)
			out.append(v.x)
			out.append(v.y)
	return out


## The frame of a strip at time `t` (seconds), `seed` keeping beasts side by side out of step.
static func frame_at(e: Dictionary, t: float, moving: bool, seed: int = 0) -> int:
	var n: int = int(e["n"]) if moving else int(e["idle_n"])
	return int((t + float(seed) * 0.37) * float(e["fps"])) % maxi(n, 1)


## Draws a beast's picture on `c` standing at `feet` (canvas px), `k` canvas px a field px, facing left or right.
## A walk strip while it moves, the idle strip (or the still) while it stands.
static func draw(c: CanvasItem, e: Dictionary, feet: Vector2, k: float, flip: bool, moving: bool, t: float, seed: int = 0, tint: Color = Color.WHITE) -> void:
	if e.is_empty():
		return
	var tex: Texture2D = e["tex"]
	var n: int = int(e["n"])
	if not moving:
		if e["idle"] != null:
			tex = e["idle"]
			n = int(e["idle_n"])
		else:
			tex = e["still"]
			n = 1
	var f: int = frame_at(e, t, moving, seed) % n
	var fw: float = float(tex.get_width()) / float(n)
	var size := Vector2(fw, tex.get_height()) * float(e["scale"]) * k
	var col: Color = tint
	if int(e["veil"]) == 1:
		# The PALE STEED: a little seen through, and breathing.
		col.a *= 0.78 + 0.12 * sin(t * 3.0 + float(seed))
	if int(e["glow"]) == 1:
		c.draw_circle(feet + Vector2(0, -size.y * 0.6), size.x * 0.45, Color(0.5, 1.0, 0.85, 0.12 * col.a))
	c.draw_set_transform(feet, 0.0, Vector2(-1.0 if flip else 1.0, 1.0))
	c.draw_texture_rect_region(tex, Rect2(Vector2(-size.x / 2.0, -size.y), size), Rect2(Vector2(fw * f, 0), Vector2(fw, tex.get_height())), col)
	c.draw_set_transform(Vector2.ZERO)


## Where a pet should be for a hero at `at` facing left or right: behind her and a little to her side.
static func pet_spot(at: Vector2, faces_left: bool) -> Vector2:
	return at + Vector2(PET_BEHIND if faces_left else -PET_BEHIND, PET_SIDE)


## A pet's place after `dt` seconds following its spot: [new place, moving, faces left].
static func pet_follow(pos: Vector2, spot: Vector2, dt: float, faces_left: bool) -> Array:
	if pos == Vector2.INF or pos.distance_to(spot) > PET_SNAP:
		return [spot, false, faces_left]
	var nxt: Vector2 = pos.lerp(spot, clampf(dt * PET_CATCH, 0.0, 1.0))
	var step: Vector2 = nxt - pos
	var moving: bool = step.length() > 0.08
	return [nxt, moving, step.x < 0.0 if absf(step.x) > 0.02 else faces_left]
