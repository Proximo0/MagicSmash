class_name HomeBuild
extends RefCounted
## Furnishing her own house where she stands (the town screen's BUILD, B): the floor's grid shows, a tray holds the
## furniture and plaques in her bag; she picks one, the piece follows the mouse from cell to cell (green where it may
## stand, red where something already does), R turns it a quarter, a click sets it down. A click on a placed piece
## takes it in hand to move or turn; PICK UP puts it back in her bag. Every change is the gateway's (Place, Move, Turn,
## Pickup: docs/realm/homes.md "Furnishing"), and the room is read again after it.

const TRAY_SLOTS: int = 10
const TRAY_CELL: float = 40.0


## The cell under a screen point on the floor she is on, or -1 off the grid.
static func cell_at(t: TownScreen, pos: Vector2) -> int:
	var w: Vector2 = t.s2w(pos)
	var gx: int = int(floor((w.x - HomeMap.GRID_ORIGIN) / HomeMap.CELL_PX))
	var gy: int = int(floor((w.y - HomeMap.GRID_ORIGIN) / HomeMap.CELL_PX))
	if gx < 0 or gy < 0 or gx >= HomeMap.GRID or gy >= HomeMap.GRID:
		return -1
	return HomeMap.cell_of(t.floor_no, gx, gy)


static func item_at(t: TownScreen, cell: int) -> Dictionary:
	for it in t.shell.house.get("items", []):
		if int(it["slot"]) == cell:
			return it
	return {}


static func bag_things(t: TownScreen) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in t.shell.items_at(GameNames.PLACE_BAG):
		if HomeMap.is_thing(int(it["base"])):
			out.append(it)
	return out


## The piece in her hand ({} when none): from the bag or from the floor.
static func held(t: TownScreen) -> Dictionary:
	if t.build_pick == 0:
		return {}
	if t.build_house:
		for it in t.shell.house.get("items", []):
			if int(it["id"]) == t.build_pick:
				return it
		return {}
	for it in bag_things(t):
		if int(it["id"]) == t.build_pick:
			return it
	return {}


static func tray_rect() -> Rect2:
	var w: float = TRAY_SLOTS * TRAY_CELL + 300.0
	return Rect2(UiKit.W / 2.0 - w / 2.0, UiKit.H - 132.0, w, 58.0)


## The grid, the piece under the mouse and the tray.
static func draw(t: TownScreen) -> void:
	var o: Vector2 = t.w2s(Vector2(HomeMap.GRID_ORIGIN, HomeMap.GRID_ORIGIN))
	var cs: float = HomeMap.CELL_PX * TownScreen.ZOOM
	var size: float = cs * HomeMap.GRID
	for i in HomeMap.GRID + 1:
		t.draw_line(o + Vector2(i * cs, 0), o + Vector2(i * cs, size), Color(UiKit.GOLD, 0.16), 1.0)
		t.draw_line(o + Vector2(0, i * cs), o + Vector2(size, i * cs), Color(UiKit.GOLD, 0.16), 1.0)
	var mouse: Vector2 = t.get_local_mouse_position()
	var cell: int = cell_at(t, mouse)
	var h: Dictionary = held(t)
	if cell >= 0 and not tray_rect().grow(8).has_point(mouse):
		var c: int = cell % (HomeMap.GRID * HomeMap.GRID)
		var r := Rect2(o + Vector2(c % HomeMap.GRID, c / HomeMap.GRID) * cs, Vector2(cs, cs))
		var there: Dictionary = item_at(t, cell)
		var free: bool = there.is_empty() or (not h.is_empty() and int(there["id"]) == int(h["id"]))
		var col: Color = UiKit.GOOD if free else UiKit.BLOOD
		if h.is_empty():
			col = UiKit.GOLD if not there.is_empty() else Color(UiKit.GOLD, 0.4)
		t.draw_rect(r, Color(col, 0.16))
		t.draw_rect(r, col, false, 2.0)
		if not h.is_empty():
			var ghost: Dictionary = h.duplicate()
			ghost["slot"] = cell
			HomeDraw.thing_picture(t, ghost, null, Color(1, 1, 1, 0.65), t.build_turn)
	_tray(t, h)


static func _tray(t: TownScreen, h: Dictionary) -> void:
	var tr: Rect2 = tray_rect()
	UiKit.frame(t, tr, UiKit.GOLD_DIM, Color(0.05, 0.042, 0.05, 0.92))
	var things: Array[Dictionary] = bag_things(t)
	for i in TRAY_SLOTS:
		var r := Rect2(tr.position + Vector2(8 + i * TRAY_CELL, 9), Vector2(TRAY_CELL - 4, TRAY_CELL - 4))
		t.draw_rect(r, Color(0.08, 0.07, 0.08))
		if i >= things.size():
			t.draw_rect(r, Color(UiKit.GOLD_DIM, 0.25), false, 1.0)
			continue
		var it: Dictionary = things[i]
		var id: String = "b:pick:%d" % int(it["id"])
		t.hit(id, r)
		var sel: bool = not t.build_house and int(it["id"]) == t.build_pick
		HomeDraw.draw_thing(t, int(it["base"]), int(it["rarity"]), r.get_center(), r.size.x - 4.0)
		t.draw_rect(r, UiKit.GOLD if sel or t.hover_id == id else Color(UiKit.GOLD_DIM, 0.5), false, 2.0 if sel else 1.0)
	var bx: float = tr.position.x + 16 + TRAY_SLOTS * TRAY_CELL
	var holding: bool = not h.is_empty()
	t.button("b:turn", Rect2(bx, tr.position.y + 6, 84, 22), "TURN  R", holding, false, 11)
	t.button("b:lift", Rect2(bx, tr.position.y + 31, 84, 22), "PICK UP", holding and t.build_house, false, 11)
	t.button("b:done", Rect2(bx + 90, tr.position.y + 6, 84, 47), "DONE", true, false, 12)
	var hint: String = "PICK A PIECE BELOW, THEN A CELL" if not holding else "%s: A CELL TO SET IT DOWN" % HomeMap.thing_name(int(h["base"]))
	if things.is_empty() and not holding:
		hint = "NO FURNITURE IN YOUR BAG: CLICK A PIECE ON THE FLOOR TO MOVE IT"
	UiKit.text(t, Vector2(tr.get_center().x, tr.position.y - 18), hint, 12, UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	if not t.build_note.is_empty():
		UiKit.text(t, Vector2(tr.get_center().x, tr.position.y - 34), t.build_note, 11, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_CENTER)


## A tray or tray-button press (ids "b:...").
static func press(t: TownScreen, id: String) -> void:
	var hero: int = t.shell.hero_id()
	if id.begins_with("b:pick:"):
		t.build_pick = int(id.trim_prefix("b:pick:"))
		t.build_house = false
		t.build_turn = 0
	elif id == "b:turn":
		t.build_turn = (t.build_turn + 1) % 4
		if t.build_house and t.build_pick != 0:
			await _act(t, HomeWire.turn(hero, t.build_pick, t.build_turn), "TURNED")
	elif id == "b:lift" and t.build_house and t.build_pick != 0:
		await _act(t, HomeWire.pickup(hero, t.build_pick), "BACK IN YOUR BAG")
		t.build_pick = 0
	elif id == "b:done":
		leave(t)


## A click on the floor: set the held piece down there, or take up the piece standing there.
static func click(t: TownScreen, pos: Vector2) -> void:
	if tray_rect().grow(8).has_point(pos):
		return
	var cell: int = cell_at(t, pos)
	if cell < 0:
		return
	var hero: int = t.shell.hero_id()
	var there: Dictionary = item_at(t, cell)
	if t.build_pick == 0 or (t.build_house and not there.is_empty() and int(there["id"]) == t.build_pick):
		if there.is_empty():
			return
		t.build_pick = int(there["id"])
		t.build_house = true
		t.build_turn = int((t.shell.house.get("turns", {}) as Dictionary).get(t.build_pick, 0))
		t.build_note = "%s IN HAND" % HomeMap.thing_name(int(there["base"]))
		return
	if not there.is_empty():
		t.build_note = "SOMETHING STANDS THERE ALREADY"
		return
	var item: int = t.build_pick
	var placed: bool = await _act(t, HomeWire.item_to(HomeWire.Q_MOVE if t.build_house else HomeWire.Q_PLACE, hero, item, cell), "SET DOWN")
	if placed and t.build_turn != int((t.shell.house.get("turns", {}) as Dictionary).get(item, 0)):
		await _act(t, HomeWire.turn(hero, item, t.build_turn), "SET DOWN")
	if placed:
		t.build_pick = 0
		t.build_house = false
		t.build_turn = 0


static func _act(t: TownScreen, req: Array, ok_text: String) -> bool:
	var r: Dictionary = await t.shell.act(req)
	var ok: bool = int(r.get("t", 0)) == HomeWire.R_HOME
	t.build_note = ok_text if ok else Shell.error_text(r)
	await t.shell.refresh_house()
	await t.shell.refresh_all()
	return ok


static func enter(t: TownScreen) -> void:
	t.build = true
	t.build_pick = 0
	t.build_house = false
	t.build_turn = 0
	t.build_note = ""
	t.shell.refresh_all()


static func leave(t: TownScreen) -> void:
	t.build = false
	t.build_pick = 0
	t.build_note = ""
