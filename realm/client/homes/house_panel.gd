class_name HousePanel
extends PanelBase
## A house: its two 10 x 10 rooms drawn as a floor of planks to place things on, and beside it three pages for the
## owner: FURNISH (the furniture in her bag, the carpenter's pieces made from field materials and the plain ones he
## sells for coin; at her own WORKBENCH she makes them herself and pays no coin), STRONGBOX (48 slots safe from a
## fall, like the bank, and 48 more on a page of its own for each CHEST placed in the house: a click on a thing in her
## bag stows it on the page shown, a click on a thing in the box takes it back), TROPHIES (the bosses whose plaques
## hang in the house) and DOOR (who may come in, the guestbook). Placing moves the item from her bag into the house
## (the store keeps one copy: nothing is made by placing), picking up moves it back; TURN turns a placed piece.
## BUILD on the town screen does the same where she stands (HomeBuild). Visitors see the rooms and may sign the book.

const CELL: float = 34.0
const RECIPE_TABS: Array[String] = ["F1", "F2", "F3", "F4", "F5", "F6", "PLAQUES", "FOR COIN"]
const COIN_TAB: int = 7
const SECTIONS: Array[String] = ["FURNISH", "STRONGBOX", "TROPHIES", "DOOR"]
const BOX_COLS: int = 12
const BAG_COLS: int = 10
const BOX_CELL: float = 34.0
## Stacks shown on the strongbox page (coin stays in the bag and the bank).
const BOX_STACKS: int = 6

var room: int = 0
## The chosen item: from her bag (in_house false) or from the house.
var selected: int = 0
var in_house: bool = false
var tab: int = 0
var recipes: Array[Dictionary] = []
## The carpenter's coin pieces (kind, coin) and her strongbox as the gateway last said.
var pieces: Array[Dictionary] = []
var chest: Dictionary = {}
var section: int = 0
## The strongbox page shown (0 the box, 1..4 a placed chest's).
var box_page: int = 0
var typing: bool = false
var text: String = ""
var last_result: String = ""


func opened() -> void:
	title = "THE HOUSE"
	var r: Dictionary = await shell.link.call_req(HomeWire.hero_only(HomeWire.Q_CATALOGUE, shell.hero_id()))
	if int(r["t"]) == HomeWire.R_HOME and int(r.get("k", -1)) == HomeWire.K_CATALOGUE:
		recipes = r["recipes"]
	var sp: Dictionary = await shell.link.call_req(HomeWire.hero_only(HomeWire.Q_SHOP, shell.hero_id()))
	if int(sp["t"]) == HomeWire.R_HOME and int(sp.get("k", -1)) == HomeWire.K_SHOP:
		pieces = sp["pieces"]
	await shell.refresh_all()
	await shell.refresh_house()
	if _mine():
		await refresh_chest()


## Reads her strongbox again (it answers only in her own house, or anywhere when she holds none).
func refresh_chest() -> void:
	var r: Dictionary = await shell.link.call_req(HomeWire.hero_only(HomeWire.Q_CHEST, shell.hero_id()))
	_got_chest(r)


func _got_chest(r: Dictionary) -> void:
	if int(r.get("t", 0)) == HomeWire.R_HOME and int(r.get("k", -1)) == HomeWire.K_CHEST:
		chest = r


func _mine() -> bool:
	return bool(shell.house.get("mine", false))


func _house_items() -> Array:
	return shell.house.get("items", [])


func _item_at(cell: int) -> Dictionary:
	for it in _house_items():
		if int(it["slot"]) == cell:
			return it
	return {}


func _bag_things() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in shell.items_at(GameNames.PLACE_BAG):
		if HomeMap.is_thing(int(it["base"])):
			out.append(it)
	return out


func paint_body(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y
	var h: Dictionary = shell.house
	if h.is_empty():
		UiKit.text(self, Vector2(x, y), "You are not in a house.", 14, UiKit.BONE_DIM)
		return
	var nm: String = String(h["name"]) if not String(h["name"]).is_empty() else "THE HOUSE OF %s" % String(h["owner"])
	UiKit.text(self, Vector2(x, y), "%s  ·  DOOR %s" % [nm, HomeMap.RULE_NAMES[int(h["rule"])]], 14, UiKit.BONE)
	# The two rooms and the grid.
	var rooms: Array[String] = ["DOWNSTAIRS", "UPSTAIRS"]
	for i in 2:
		button("room:%d" % i, Rect2(x + i * 112.0, y + 24, 108, 26), rooms[i], true, i == room, 12)
	var go := Vector2(x, y + 58)
	_room_floor(go)
	for cy in HomeMap.GRID:
		for cx in HomeMap.GRID:
			var cell: int = HomeMap.cell_of(room, cx, cy)
			var r := Rect2(go + Vector2(cx, cy) * CELL, Vector2(CELL, CELL))
			hit("cell:%d:%d:%d" % [room, cx, cy], r, _mine())
			var it: Dictionary = _item_at(cell)
			if not it.is_empty():
				if int(it["base"]) == HomeMap.FURNITURE_BASE + HomeMap.HEARTH:
					var fl: float = 0.85 + 0.15 * sin(time * 7.0 + float(cell))
					draw_circle(r.get_center(), CELL * 1.3 * fl, Color(1.0, 0.55, 0.15, 0.09))
				HomeDraw.draw_thing(self, int(it["base"]), int(it["rarity"]), r.get_center(), CELL - 6.0)
			var sel: bool = not it.is_empty() and in_house and int(it["id"]) == selected
			if sel:
				draw_rect(r.grow(-1), UiKit.GOLD, false, 2.0)
			if hover_id == "cell:%d:%d:%d" % [room, cx, cy] and _mine():
				draw_rect(r.grow(-1), Color(1, 1, 1, 0.12))
				draw_rect(r.grow(-1), Color(UiKit.GOLD, 0.6), false, 1.0)
	UiKit.text(self, Vector2(x + 232, y + 30), last_result, 12, UiKit.GOLD)
	UiKit.text(self, Vector2(x, y + 58 + 10 * CELL + 10), _rest_hint(), 11, UiKit.BONE_DIM)
	var rx: float = x + 372.0
	var rw: float = inner.end.x - rx
	if not _mine():
		UiKit.text(self, Vector2(rx, y), "You are a visitor here.", 13, UiKit.BONE_DIM)
		_trophy_side(rx, y + 24.0, rw)
		_book(rx, y + 200.0, rw)
		return
	var n: float = float(SECTIONS.size())
	for i in SECTIONS.size():
		button("sec:%d" % i, Rect2(rx + i * (rw / n), y, rw / n - 4, 26), SECTIONS[i], true, i == section, 11)
	var top: float = y + 36.0
	match section:
		0:
			_mine_side(rx, top, rw)
		1:
			_box_side(rx, top, rw)
		2:
			_trophy_side(rx, top, rw)
		3:
			_door_side(rx, top, rw)


## The room's floor: dark walls round it, planks in rows (each a shade of its own), seams between the cells.
func _room_floor(go: Vector2) -> void:
	var size: float = HomeMap.GRID * CELL
	var wall: float = 8.0
	draw_rect(Rect2(go - Vector2(wall, wall), Vector2(size + 2 * wall, size + 2 * wall)), Color(0.09, 0.07, 0.065))
	# timbers along the wall, every other cell
	for i in HomeMap.GRID + 1:
		if i % 3 == 0:
			draw_rect(Rect2(go + Vector2(i * CELL - 3.0, -wall), Vector2(6, wall)), Color(0.2, 0.13, 0.08))
	for cy in HomeMap.GRID:
		var shade: float = 0.03 * float((cy * 7 + room * 3) % 4)
		draw_rect(Rect2(go + Vector2(0, cy * CELL), Vector2(size, CELL)), Color(0.17 + shade, 0.115 + shade * 0.7, 0.07 + shade * 0.4))
		draw_line(go + Vector2(0, cy * CELL), go + Vector2(size, cy * CELL), Color(0, 0, 0, 0.45), 1.0)
		# plank ends, staggered by row
		var off: int = (cy * 3) % 5
		for k in range(off, HomeMap.GRID, 4):
			draw_line(go + Vector2(k * CELL, cy * CELL), go + Vector2(k * CELL, (cy + 1) * CELL), Color(0, 0, 0, 0.35), 1.0)
	for i in range(1, HomeMap.GRID):
		draw_line(go + Vector2(i * CELL, 0), go + Vector2(i * CELL, size), Color(UiKit.GOLD_DIM, 0.1), 1.0)
	draw_rect(Rect2(go - Vector2(wall, wall), Vector2(size + 2 * wall, size + 2 * wall)), UiKit.GOLD_DIM, false, 1.0)
	draw_rect(Rect2(go, Vector2(size, size)), Color(0, 0, 0, 0.6), false, 1.0)


## What rest the house gives: a bed to sleep in, a hearth to sit at.
func _rest_hint() -> String:
	var bed: bool = false
	var hearth: bool = false
	for it in _house_items():
		var k: int = int(it["base"]) - HomeMap.FURNITURE_BASE
		bed = bed or k in HomeMap.BEDS
		hearth = hearth or k == HomeMap.HEARTH
	if bed:
		return "Walk to your bed and press SLEEP: a minute asleep is an hour RESTED."
	if hearth:
		return "Sit by the hearth to rest. A bed rests you faster."
	return "A bed or a hearth would let you rest here."


func _mine_side(rx: float, y: float, rw: float) -> void:
	UiKit.text(self, Vector2(rx, y), "FURNITURE IN YOUR BAG (CLICK, THEN A CELL)", 12, UiKit.GOLD)
	var things: Array[Dictionary] = _bag_things()
	for i in mini(things.size(), 4):
		var it: Dictionary = things[i]
		var r := Rect2(rx + (i % 2) * (rw / 2.0), y + 18 + (i / 2) * 24.0, rw / 2.0 - 4, 22)
		var id: String = "bag:%d" % int(it["id"])
		hit(id, r)
		var sel: bool = not in_house and int(it["id"]) == selected
		draw_rect(r, Color(0.1, 0.06, 0.06) if sel else Color(0.07, 0.06, 0.07))
		draw_rect(r, UiKit.GOLD if sel else Color(UiKit.GOLD_DIM, 0.3), false, 1.0)
		HomeDraw.draw_thing(self, int(it["base"]), int(it["rarity"]), r.position + Vector2(14, 11), 20.0)
		UiKit.text(self, r.position + Vector2(28, 3), HomeMap.thing_name(int(it["base"])), 11, UiKit.BONE)
	if things.is_empty():
		UiKit.text(self, Vector2(rx, y + 20), "None yet. The carpenter makes them.", 11, UiKit.BONE_DIM)
	button("pickup", Rect2(rx + rw - 150, y + 70, 150, 24), "PICK UP", in_house and selected != 0 and not busy, false, 12)
	button("turn", Rect2(rx + rw - 230, y + 70, 76, 24), "TURN", in_house and selected != 0 and not busy, false, 12)
	if _at_workbench():
		UiKit.text(self, Vector2(rx + 120, y + 74), "AT YOUR WORKBENCH: NO COIN", 11, UiKit.GOOD)
	# The carpenter.
	UiKit.text(self, Vector2(rx, y + 74), "THE CARPENTER", 12, UiKit.GOLD)
	var tx: float = rx
	for i in RECIPE_TABS.size():
		var tw: float = 40.0 if i < 6 else 76.0
		if i < 6:
			# A field's tab wears that field's material (PLAGUE LINEN ... ASH GLASS), named in its tooltip.
			var mat: int = GameNames.KIND_EMBERS + 1 + i
			button("tab:%d" % i, Rect2(tx, y + 98, tw, 22), "", true, i == tab, 11, UiArt.stack_icon(mat, 16))
			tip("tab:%d" % i, GameNames.stack_name(mat), "What the carpenter makes from the material of field %d." % (i + 1))
		else:
			button("tab:%d" % i, Rect2(tx, y + 98, tw, 22), RECIPE_TABS[i], true, i == tab, 11)
		tx += tw + 4.0
	if tab == COIN_TAB:
		for i in mini(pieces.size(), 10):
			var pc: Dictionary = pieces[i]
			var r3 := Rect2(rx + (i % 2) * (rw / 2.0), y + 126 + (i / 2) * 26.0, rw / 2.0 - 4, 24)
			button("buy:%d" % int(pc["kind"]), r3, "%s  ·  %s COIN" % [HomeMap.FURNITURE[int(pc["kind"])], GameNames.commas(int(pc["coin"]))], shell.coin() >= int(pc["coin"]) and not busy, false, 10)
		UiKit.text(self, Vector2(rx, y + 262), "Plain pieces, no materials. Made from the fields' cloth and wood they cost far less.", 10, UiKit.BONE_DIM)
		return
	var shown: Array[Dictionary] = _tab_recipes()
	for i in mini(shown.size(), 8):
		var rc: Dictionary = shown[i]
		var r2 := Rect2(rx + (i % 2) * (rw / 2.0), y + 126 + (i / 2) * 26.0, rw / 2.0 - 4, 24)
		var coin: int = 0 if _at_workbench() else int(rc["coin"])
		var afford: bool = shell.stack_count(GameNames.PLACE_BAG, int(rc["material"])) >= int(rc["count"]) and shell.coin() >= coin
		var label: String = "%s  ·  %d %s, %s COIN" % [_recipe_name(int(rc["kind"])), int(rc["count"]), GameNames.stack_name(int(rc["material"])).split(" ")[-1], GameNames.commas(coin)]
		button("craft:%d" % int(rc["kind"]), r2, label, afford and not busy, false, 10)


## The door's rule and the guestbook.
func _door_side(rx: float, y: float, rw: float) -> void:
	UiKit.text(self, Vector2(rx, y + 4), "WHO MAY COME IN", 12, UiKit.GOLD)
	for i in 4:
		button("rule:%d" % i, Rect2(rx + i * (rw / 4.0), y + 24, rw / 4.0 - 4, 24), HomeMap.RULE_NAMES[i], not busy, i == int(shell.house.get("rule", 0)), 11)
	var until: int = int(shell.house.get("until", 0))
	UiKit.text(self, Vector2(rx, y + 56), "OWNED: the house is yours for good." if until == 0 else "RENTED: the street board says until when.", 11, UiKit.BONE_DIM)
	_book(rx, y + 84, rw)


## The strongbox: a page of 48 slots (the box, or a placed chest's) over her bag's 40; a click moves a thing across.
## Stacks (not coin) below.
func _box_side(rx: float, y: float, rw: float) -> void:
	var box: Array[Dictionary] = []
	for it in chest.get("items", []):
		if int(it.get("tab", 0)) == box_page:
			box.append(it)
	var tabs: int = int(chest.get("tabs", 1))
	for i in HomeMap.CHEST_TABS:
		var label: String = "BOX" if i == 0 else "CHEST %d" % i
		button("page:%d" % i, Rect2(rx + i * 62.0, y - 4, 58, 20), label, i < tabs, i == box_page, 9)
	if tabs < HomeMap.CHEST_TABS:
		tip("page:%d" % tabs, "ANOTHER CHEST", "Place a CHEST in your house and its page of 48 opens here.")
	UiKit.text(self, Vector2(rx + rw, y - 2), "%d/%d  ·  SAFE IF YOU FALL" % [box.size(), HomeMap.CHEST_SLOTS], 11, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	item_grid("take:", box, Vector2(rx, y + 18), BOX_COLS, HomeMap.CHEST_SLOTS / BOX_COLS, BOX_CELL)
	var by: float = y + 18 + 4 * BOX_CELL + 8
	UiKit.text(self, Vector2(rx, by), "YOUR BAG  (CLICK AN ITEM TO STOW IT)", 12, UiKit.GOLD)
	item_grid("stow:", shell.items_at(GameNames.PLACE_BAG), Vector2(rx, by + 18), BAG_COLS, 4, BOX_CELL)
	var sy: float = by + 18 + 4 * BOX_CELL + 6
	var bw: float = rw / 3.0 - 4.0
	var shown: int = 0
	for s in chest.get("stacks", []):
		if shown >= BOX_STACKS / 2:
			break
		button("takes:%d" % int(s[0]), Rect2(rx + shown * (bw + 4), sy, bw, 20), "TAKE %d %s" % [int(s[1]), GameNames.stack_name(int(s[0])).split(" ")[-1]], not busy, false, 9)
		shown += 1
	var bag_shown: int = 0
	for s in shell.stacks_at(GameNames.PLACE_BAG):
		if bag_shown >= BOX_STACKS / 2:
			break
		if int(s[1]) == GameNames.KIND_COIN or int(s[2]) <= 0:
			continue
		button("stows:%d" % int(s[1]), Rect2(rx + bag_shown * (bw + 4), sy + 22, bw, 20), "STOW %d %s" % [int(s[2]), GameNames.stack_name(int(s[1])).split(" ")[-1]], not busy, false, 9)
		bag_shown += 1


## The bosses whose plaques hang in the house, and those still to win; a TROPHY WALL shows them off.
func _trophy_side(rx: float, y: float, rw: float) -> void:
	var have: Dictionary = {}
	var wall: bool = false
	for it in _house_items():
		var b: int = int(it["base"])
		if b >= HomeMap.TROPHY_BASE:
			have[b - HomeMap.TROPHY_BASE] = true
		wall = wall or b == HomeMap.FURNITURE_BASE + HomeMap.TROPHY_WALL
	UiKit.text(self, Vector2(rx, y), "TROPHIES  %d OF 8" % have.size(), 12, UiKit.GOLD)
	for b in 8:
		var r := Rect2(rx + (b % 2) * (rw / 2.0), y + 18 + (b / 2) * 34.0, rw / 2.0 - 4, 30)
		draw_rect(r, Color(0.07, 0.06, 0.07))
		draw_rect(r, UiKit.GOLD if have.has(b) else Color(UiKit.GOLD_DIM, 0.3), false, 1.0)
		HomeDraw.draw_thing(self, HomeMap.TROPHY_BASE + b, 3, r.position + Vector2(16, 15), 26.0)
		if not have.has(b):
			draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(28, 26)), Color(0, 0, 0, 0.7))
		UiKit.text(self, r.position + Vector2(36, 8), GameNames.BOSSES[b], 10, UiKit.BONE if have.has(b) else UiKit.BONE_DIM)
	var hint: String = "Plaques hang on your TROPHY WALL." if wall else "A TROPHY WALL shows them off to your visitors."
	var lines: PackedStringArray = UiKit.fit_lines(hint + " A boss's trophy and 500 coin make its plaque.", 10, rw)
	for i in lines.size():
		UiKit.text(self, Vector2(rx, y + 158 + i * 14.0), lines[i], 10, UiKit.BONE_DIM)


## True when she stands at a WORKBENCH in her own house (the gateway waives the carpenter's coin there).
func _at_workbench() -> bool:
	if not _mine():
		return false
	var town: TownScreen = shell.base as TownScreen
	if town == null or not town.members.has(town.me):
		return false
	for it in _house_items():
		if int(it["base"]) == HomeMap.FURNITURE_BASE + HomeMap.WORKBENCH and town.shown(town.me).distance_to(HomeMap.cell_px(int(it["slot"]))) <= HomeMap.BENCH_REACH:
			return true
	return false


func _tab_recipes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rc in recipes:
		var k: int = int(rc["kind"])
		var t: int = 6 if k >= HomeMap.TROPHY_CRAFT else k / 4
		if k == HomeMap.WORKBENCH:
			t = 1
		elif k == HomeMap.TROPHY_WALL:
			t = 2
		if t == tab:
			out.append(rc)
	return out


func _recipe_name(kind: int) -> String:
	if kind >= HomeMap.TROPHY_CRAFT:
		return "PLAQUE " + str(kind - HomeMap.TROPHY_CRAFT + 1)
	return HomeMap.FURNITURE[kind]


func _book(rx: float, y: float, rw: float) -> void:
	UiKit.text(self, Vector2(rx, y), "THE GUESTBOOK", 12, UiKit.GOLD)
	var book: Array = shell.house.get("book", [])
	for i in mini(book.size(), 3):
		var e: Dictionary = book[i]
		var r := Rect2(rx, y + 18 + i * 20.0, rw, 18)
		UiKit.text(self, r.position + Vector2(2, 1), "%s: %s" % [String(e["name"]), String(e["text"])], 11, UiKit.BONE)
		if _mine():
			button("wipe:%d" % int(e["id"]), Rect2(r.end.x - 44, r.position.y, 44, 18), "WIPE", not busy, false, 9)
	if book.is_empty():
		UiKit.text(self, Vector2(rx, y + 20), "No one has signed yet.", 11, UiKit.BONE_DIM)
	if not _mine():
		var box := Rect2(rx, y + 88, rw - 70, 24)
		hit("typebox", box)
		UiKit.frame(self, box, UiKit.GOLD if typing else UiKit.GOLD_DIM, Color(0.04, 0.035, 0.045, 0.9))
		var cur: String = "_" if typing and int(time * 2.0) % 2 == 0 else ""
		UiKit.text(self, box.position + Vector2(6, 4), (text + cur) if typing or not text.is_empty() else "CLICK AND WRITE A LINE", 12, UiKit.BONE if typing else UiKit.BONE_DIM)
		button("sign", Rect2(rx + rw - 64, y + 88, 64, 24), "SIGN", not text.strip_edges().is_empty() and not busy, false, 12)


func press_body(id: String) -> void:
	var hero: int = shell.hero_id()
	if id.begins_with("sec:"):
		section = int(id.trim_prefix("sec:"))
		if section == 1:
			await refresh_chest()
	elif id.begins_with("page:"):
		box_page = int(id.trim_prefix("page:"))
	elif id == "turn" and in_house and selected != 0:
		var q: int = (int((shell.house.get("turns", {}) as Dictionary).get(selected, 0)) + 1) % 4
		var rt: Dictionary = await do(HomeWire.turn(hero, selected, q))
		_done(rt, "TURNED")
		await shell.refresh_house()
	elif id.begins_with("room:"):
		room = int(id.trim_prefix("room:"))
	elif id.begins_with("tab:"):
		tab = int(id.trim_prefix("tab:"))
	elif id.begins_with("bag:"):
		selected = int(id.trim_prefix("bag:"))
		in_house = false
	elif id.begins_with("cell:"):
		var p: PackedStringArray = id.split(":")
		await _cell(int(p[1]), int(p[2]), int(p[3]))
	elif id == "pickup":
		var r: Dictionary = await do(HomeWire.pickup(hero, selected))
		_done(r, "PICKED UP")
		selected = 0
		await shell.refresh_house()
	elif id.begins_with("craft:"):
		var k: int = int(id.trim_prefix("craft:"))
		var r2: Dictionary = await do(HomeWire.craft(hero, k))
		_done(r2, "MADE " + _recipe_name(k))
	elif id.begins_with("buy:"):
		var kb: int = int(id.trim_prefix("buy:"))
		var rb: Dictionary = await do(HomeWire.buy_piece(hero, kb))
		_done(rb, "BOUGHT " + HomeMap.FURNITURE[kb])
	elif id.begins_with("stow:") or id.begins_with("take:"):
		var stow: bool = id.begins_with("stow:")
		var item: int = int(id.split(":")[1])
		var rs: Dictionary = await do(HomeWire.stow_to(hero, item, box_page) if stow else HomeWire.chest_item(HomeWire.Q_TAKE, hero, item))
		_got_chest(rs)
		_done(rs, "STOWED" if stow else "TAKEN")
	elif id.begins_with("stows:") or id.begins_with("takes:"):
		var stow2: bool = id.begins_with("stows:")
		var k2: int = int(id.split(":")[1])
		var n: int = shell.stack_count(GameNames.PLACE_BAG, k2) if stow2 else _box_count(k2)
		var rk: Dictionary = await do(HomeWire.chest_stack(HomeWire.Q_STOW_STACK if stow2 else HomeWire.Q_TAKE_STACK, hero, k2, n))
		_got_chest(rk)
		_done(rk, "STOWED" if stow2 else "TAKEN")
	elif id.begins_with("rule:"):
		var r3: Dictionary = await do(HomeWire.with_u8(HomeWire.Q_RULE, hero, int(id.trim_prefix("rule:"))))
		_done(r3, "DOOR SET")
		await shell.refresh_house()
	elif id.begins_with("wipe:"):
		var r4: Dictionary = await do(HomeWire.wipe(hero, int(id.trim_prefix("wipe:"))))
		_done(r4, "WIPED")
		await shell.refresh_house()
	elif id == "typebox":
		typing = true
	elif id == "sign":
		var r5: Dictionary = await do(HomeWire.sign_book(hero, text.strip_edges()))
		if _done(r5, "SIGNED"):
			text = ""
			typing = false
		await shell.refresh_house()


func _box_count(kind: int) -> int:
	for s in chest.get("stacks", []):
		if int(s[0]) == kind:
			return int(s[1])
	return 0


## Marks a reply: the message on success, false when the gateway refused.
func _done(r: Dictionary, ok_text: String) -> bool:
	if int(r.get("t", 0)) == HomeWire.R_HOME:
		last_result = ok_text
		return true
	last_result = ""
	return false


func _cell(r: int, cx: int, cy: int) -> void:
	var cell: int = HomeMap.cell_of(r, cx, cy)
	var here: Dictionary = _item_at(cell)
	var hero: int = shell.hero_id()
	if selected != 0 and not in_house:
		var res: Dictionary = await do(HomeWire.item_to(HomeWire.Q_PLACE, hero, selected, cell))
		if _done(res, "PLACED"):
			selected = 0
		await shell.refresh_house()
	elif selected != 0 and in_house and here.is_empty():
		var res2: Dictionary = await do(HomeWire.item_to(HomeWire.Q_MOVE, hero, selected, cell))
		_done(res2, "MOVED")
		await shell.refresh_house()
	elif not here.is_empty():
		selected = int(here["id"])
		in_house = true


func key_body(e: InputEventKey) -> bool:
	if not typing:
		return false
	if e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER:
		typing = false
		press_body("sign")
	elif e.keycode == KEY_BACKSPACE:
		text = text.left(maxi(0, text.length() - 1))
	elif e.unicode >= 32 and e.unicode != 127 and text.length() < 80:
		text += char(e.unicode)
	return true


func on_key(e: InputEventKey) -> bool:
	if typing and e.keycode == KEY_ESCAPE:
		typing = false
		return true
	return super(e)
