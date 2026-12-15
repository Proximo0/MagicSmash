class_name FieldBeasts
extends Node2D
## The stable's beasts in the field (RealmLink.beast_rows): the other heroes' mounts drawn over their figures
## (HeroBatch lifts a rider to her saddle, RealmLink.set_ride_lifts), and every hero's pet at her heel. Her own
## mount is RealmLayer's, drawn with her. A pet follows on the client alone: nothing in the field reads it.

## Field px on screen (canvas px a field px is 1: the world node is scaled by the camera).
var px_scale: float = 1.0
## This player's hero id (her mount is RealmLayer's) and where her figure is drawn now.
var me: int = -1
var me_at: Vector2 = Vector2.ZERO
var me_left: bool = false
## The last rows: BEAST_ROW floats a hero.
var rows: PackedFloat32Array = PackedFloat32Array()
## Each hero's pet: id -> [place, moving, faces left].
var pets: Dictionary = {}
var _t: float = 0.0
## What the last draw showed, for the field test: [mounts, pets].
var last_drawn: Vector2i = Vector2i.ZERO

const ROW: int = 8


## Takes a frame's rows and moves every pet `dt` seconds on.
func fill(new_rows: PackedFloat32Array, dt: float) -> void:
	rows = new_rows
	_t += dt
	var seen: Dictionary = {}
	for i in range(0, rows.size() - ROW + 1, ROW):
		var id: int = int(rows[i])
		if int(rows[i + 4]) <= 0:
			continue
		seen[id] = true
		var at := Vector2(rows[i + 1], rows[i + 2])
		var left: bool = rows[i + 5] > 0.5
		if id == me:
			at = me_at
			left = me_left
		var was: Array = pets.get(id, [Vector2.INF, false, left])
		pets[id] = BeastArt.pet_follow(was[0], BeastArt.pet_spot(at, left), dt, bool(was[2]))
	for id in pets.keys():
		if not seen.has(id):
			pets.erase(id)
	queue_redraw()


func _draw() -> void:
	var items: Array = []
	for i in range(0, rows.size() - ROW + 1, ROW):
		var id: int = int(rows[i])
		var mount: int = int(rows[i + 3])
		if mount > 0 and id != me:
			items.append([rows[i + 2], 0, i])
		if pets.has(id):
			items.append([(pets[id][0] as Vector2).y, 1, i])
	items.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var shown := Vector2i.ZERO
	for it in items:
		var i: int = int(it[2])
		var id: int = int(rows[i])
		if int(it[1]) == 0:
			var m: int = int(rows[i + 3])
			var coming: bool = m >= 128
			var e: Dictionary = BeastArt.mount_entry(m % 128)
			var tint := Color(1, 1, 1, 0.55 + 0.3 * sin(_t * 8.0) if coming else 1.0)
			if rows[i + 7] < 0.5:
				tint = Color(0.55, 0.55, 0.6, 0.45)
			BeastArt.draw(self, e, Vector2(rows[i + 1], rows[i + 2]), 1.0, rows[i + 5] > 0.5, rows[i + 6] > 0.5 and not coming, _t, id, tint)
			shown.x += 1
		else:
			var p: Array = pets[id]
			var pe: Dictionary = BeastArt.pet_entry(int(rows[i + 4]))
			_shadow(p[0], pe)
			BeastArt.draw(self, pe, p[0], 1.0, bool(p[2]), bool(p[1]), _t, id)
			shown.y += 1
	last_drawn = shown


func _shadow(at: Vector2, e: Dictionary) -> void:
	if e.is_empty():
		return
	draw_set_transform(at + Vector2(0, 0.5), 0.0, Vector2(4.0, 1.6) * (0.7 if int(e["flies"]) == 1 else 1.0))
	draw_circle(Vector2.ZERO, 1.0, Color(0, 0, 0, 0.25))
	draw_set_transform(Vector2.ZERO)
