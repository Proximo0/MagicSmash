class_name Satchel
extends RefCounted
## The satchel screen (docs/content_list.md § 46): one page of the mirror's hero screens showing everything a hero carries
## into her next run: her three card sockets (as the album draws them), her pockets (a kept piece of armour at its tier
## with what it gives, or a provision, or a lock for a pocket THE SATCHEL has not given her) and her keepsake, with the
## keepsakes the profile holds to choose from. One press takes a card out of a socket or wears or takes off a keepsake;
## the album stays the place to socket a new card and the shop the place to buy a provision. Opened by HeroRoster.

const R_SOCKET := "socket"
const R_POCKET := "pocket"
const R_KEEP := "keep"

const PANEL_X := 112.0
const PANEL_W := 356.0
const SOCKETS_PANEL := Rect2(112, 30, 356, 66)
const POCKETS_PANEL := Rect2(112, 100, 356, 64)
const KEEP_PANEL := Rect2(112, 168, 356, 58)
const INFO_PANEL := Rect2(112, 230, 356, 16)
const PORTRAIT_PANEL := Rect2(12, 30, 92, 154)
const NOTE_PANEL := Rect2(12, 188, 92, 58)
const BOX_W := 112.0
const BOX_PITCH := 118.0
const TEXT_W := 70
const DIM_COL := Color("b8a8d8")
const GOOD_COL := Color("5dff7a")
const LOCK_COL := Color(1, 1, 1, 0.3)
const KEEP_CELL := Vector2(27, 32)
const KEEP_PITCH := 29.0
const ICON_SCALE := 2

var active := false
var sel := 0
var message := ""
var message_t := 0.0
var _prof: Profile
var _hi := 0
var _t := 0.0


func open(profile: Profile, hero_index: int = -1) -> void:
	_prof = profile
	_hi = profile.hero if hero_index < 0 else clampi(hero_index, 0, profile.heroes.size() - 1)
	sel = 0
	message = ""
	message_t = 0.0
	active = true


func hero() -> Hero:
	return _prof.heroes[_hi]


# ============================================================== LOGIC ===
## Everything the page shows, in the order the cursor visits it: {"kind": R_SOCKET, "i": the socket}, {"kind": R_POCKET,
## "i": the pocket, "open": true} for each pocket THE SATCHEL has given her (the rest are drawn locked), and {"kind": R_KEEP, "key": the
## armour key, "n": how many the profile holds} for each distinct keepsake.
func rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: int in range(Cards.SOCKETS):
		out.append({"kind": R_SOCKET, "i": s})
	for k: int in range(_prof.pocket_count()):
		out.append({"kind": R_POCKET, "i": k, "open": true})
	var seen: Array[String] = []
	for key: Variant in _prof.keepsakes:
		if not seen.has(String(key)):
			seen.append(String(key))
	for key: String in seen:
		out.append({"kind": R_KEEP, "key": key, "n": _prof.keepsakes.count(key)})
	return out


## The line under the page for row `r`: what it holds and what it gives.
func describe(r: Dictionary) -> String:
	var h := hero()
	match String(r.kind):
		R_SOCKET:
			var idx := Cards.index_of(h.sockets[int(r.i)])
			if idx < 0:
				return "EMPTY. SOCKET A CARD IN THE ALBUM."
			return "%s  %s" % [Cards.card_name(idx), Cards.bonus_text(idx)]
		R_POCKET:
			if not r.open:
				return "THE SATCHEL OPENS THIS POCKET."
			var k := int(r.i)
			if k >= h.pockets.size():
				return "EMPTY. BUY A PROVISION AT THE SHOP, OR KEEP A FIND AFTER A RUN."
			var pk: Dictionary = h.pockets[k]
			if pk.kind == Hero.POCKET_PROV:
				return "%s: %s" % [Loot.item_name(Loot.index_of(pk.key)), Profile.provision_words(pk.key)]
			var idx := Loot.index_of(pk.key)
			return "%s KEPT %s: %s" % [Loot.item_name(idx), Loot.RARITY_NAMES[int(pk.tier)], Loot.armor_words(idx, int(pk.tier))]
		R_KEEP:
			var idx := Loot.index_of(r.key)
			return "%s: %s" % [Loot.item_name(idx), Loot.armor_words(idx, Loot.KEEPSAKE_TIER)]
	return ""


## What a press on row `i` does, in two words for the hint, or "" for nothing.
func action_of(i: int) -> String:
	var r := rows()[i]
	match String(r.kind):
		R_SOCKET:
			return "TAKE OUT" if hero().sockets[int(r.i)] != "" else ""
		R_KEEP:
			return "TAKE OFF" if hero().keepsake == r.key else "WEAR"
	return ""


## The hero who wears keepsake `key` besides this one, "" for none.
func worn_by_other(key: String) -> String:
	for i: int in range(_prof.heroes.size()):
		if i != _hi and (_prof.heroes[i] as Hero).keepsake == key and _prof.keepsakes.count(key) <= _count_worn(key):
			return (_prof.heroes[i] as Hero).name
	return ""


func _count_worn(key: String) -> int:
	var n := 0
	for h: Hero in _prof.heroes:
		if h.keepsake == key:
			n += 1
	return n


## One press on row `i`: takes the card out of a socket, or wears (or takes off) a keepsake. True when something changed;
## a refusal is said in `message`. It never writes (handle does).
func press(i: int) -> bool:
	var r := rows()[i]
	var h := hero()
	message = ""
	match String(r.kind):
		R_SOCKET:
			if h.sockets[int(r.i)] == "":
				message = "NOTHING IN THIS SOCKET"
				return false
			h.sockets[int(r.i)] = ""
			return true
		R_KEEP:
			if h.keepsake == r.key:
				return _prof.wear_keepsake(_hi, "")
			if _prof.wear_keepsake(_hi, r.key):
				return true
			var other := worn_by_other(r.key)
			message = "WORN BY " + other if other != "" else "NO ONE MORE CAN WEAR IT"
			return false
		R_POCKET:
			message = "THE RUN USES A POCKET UP"
	return false


# ============================================================== INPUT ===
func update(delta: float) -> void:
	_t += delta
	message_t = maxf(0.0, message_t - delta)


func _step(d: int) -> void:
	sel = wrapi(sel + d, 0, rows().size())
	Sfx.play("menu_move")


func _do(i: int) -> void:
	if press(i):
		Save.write()
		Sfx.play("card_pick", -2.0, 0.8 if rows()[i].kind == R_SOCKET else 1.1)
	else:
		Sfx.play("hurt", -8.0)
	message_t = 2.0


## One input event. Returns true when the page closes.
func handle(event: InputEvent) -> bool:
	if not active:
		return false
	if PlayerInput.back_pressed(event):
		active = false
		Sfx.play("menu_select")
		return true
	var d := PlayerInput.menu_dir(event)
	if d != 0:
		_step(d)
		return false
	var side: Array = PlayerInput.menu_side(event)
	if int(side[1]) != 0:
		_step(int(side[1]))
		return false
	if event is InputEventMouseMotion:
		for i: int in range(rows().size()):
			if row_rect(i).has_point(event.position) and sel != i:
				sel = i
				Sfx.play("menu_move")
		return false
	if HeroSheet.tap_of(event):
		for i: int in range(rows().size()):
			if row_rect(i).has_point(event.position):
				if sel == i:
					_do(i)
				sel = i
		return false
	if PlayerInput.confirm_device(event) != -99:
		_do(sel)
	return false


## The rectangle of row `i` (the sockets and pockets in their boxes, the keepsakes in the little row).
func row_rect(i: int) -> Rect2:
	var r := rows()[i]
	match String(r.kind):
		R_SOCKET:
			return Rect2(PANEL_X + 4.0 + int(r.i) * BOX_PITCH, SOCKETS_PANEL.position.y + 14.0, BOX_W, 48.0)
		R_POCKET:
			return pocket_rect(int(r.i))
	var j := i - Cards.SOCKETS - _prof.pocket_count()
	return Rect2(KEEP_LIST_X + j * KEEP_PITCH, KEEP_PANEL.position.y + 18.0, KEEP_CELL.x, KEEP_CELL.y)


const KEEP_LIST_X := 288.0


func pocket_rect(k: int) -> Rect2:
	return Rect2(PANEL_X + 4.0 + k * BOX_PITCH, POCKETS_PANEL.position.y + 14.0, BOX_W, 46.0)


# ============================================================== DRAW ===
func draw(ci: CanvasItem, t: float) -> void:
	if not active:
		return
	var h := hero()
	var all := rows()
	if not Still.draw_scene(ci, "sheet"):
		ci.draw_rect(Rect2(0, 0, 480, 270), Color(0.02, 0.0, 0.05, 0.94))
	Occult.frame(ci, Rect2(4, 4, 472, 262), t)
	Still.draw_scene(ci, "sheet", Still.SCENE_INNER)
	PixelFont.draw(ci, "THE SATCHEL", Vector2(14, 11), 2, Occult.GOLD, Occult.INK)
	var sub := "%s  LV %d" % [h.name, h.level]
	PixelFont.draw(ci, sub, Vector2(466 - PixelFont.text_width(sub), 14), 1, Occult.BONE, Occult.INK)
	Occult.frame(ci, PORTRAIT_PANEL, t, false)
	HeroSheet.draw_portrait(ci, PORTRAIT_PANEL.grow(-3), h.race, h.cls, h.name)
	Occult.frame(ci, NOTE_PANEL, t, false)
	PixelFont.draw_centered(ci, "TAKES INTO", NOTE_PANEL.get_center().x, NOTE_PANEL.position.y + 6, 1, Occult.GOLD, Occult.INK)
	PixelFont.draw_centered(ci, "THE NEXT RUN", NOTE_PANEL.get_center().x, NOTE_PANEL.position.y + 15, 1, Occult.GOLD, Occult.INK)
	var used := mini(h.pockets.size(), _prof.pocket_count())
	PixelFont.draw_centered(ci, "POCKETS %d/%d" % [used, _prof.pocket_count()], NOTE_PANEL.get_center().x, NOTE_PANEL.position.y + 30, 1, Occult.BONE, Occult.INK)
	PixelFont.draw_centered(ci, "KEEPSAKE %s" % ("WORN" if h.keepsake != "" else "NONE"), NOTE_PANEL.get_center().x, NOTE_PANEL.position.y + 42, 1, DIM_COL, Occult.INK)
	_draw_sockets(ci, t, all)
	_draw_pockets(ci, t, all)
	_draw_keepsakes(ci, t, all)
	_draw_info(ci, t, all)


func _pick_box(ci: CanvasItem, r: Rect2, t: float) -> void:
	var pulse := 0.5 + 0.5 * sin(t * 6.0)
	ci.draw_rect(r.grow(2), Color(Occult.GOLD, 0.6 + 0.4 * pulse), false, 1.0)


func _draw_sockets(ci: CanvasItem, t: float, all: Array[Dictionary]) -> void:
	var p := SOCKETS_PANEL
	Occult.frame(ci, p, t, false)
	PixelFont.draw(ci, "CARD SOCKETS", p.position + Vector2(6, 5), 1, Occult.GOLD, Occult.INK)
	var h := hero()
	for i: int in range(all.size()):
		if all[i].kind != R_SOCKET:
			continue
		var s: int = all[i].i
		var box := row_rect(i)
		var col: Color = MonsterCard.SOCKET_COLORS[s]
		ci.draw_rect(box, Color(col, 0.08))
		ci.draw_rect(box, Color(col, 0.6), false, 1.0)
		PixelFont.draw(ci, String(Cards.SOCKET_NAMES[s]), box.position + Vector2(38, 4), 1, col, Occult.INK)
		var idx := Cards.index_of(h.sockets[s])
		if idx >= 0:
			MonsterCard.draw(ci, Rect2(box.position + Vector2(4, 4), Vector2(30, 40)), idx, true, t, 0.0, false)
			var y := box.position.y + 15.0
			for line: String in HeroSheet.wrap_words(Cards.card_name(idx).trim_prefix("THE "), TEXT_W).slice(0, 2):
				PixelFont.draw(ci, line, Vector2(box.position.x + 38, y), 1, Color.WHITE, Occult.INK)
				y += 9.0
			PixelFont.draw(ci, HeroSheet.fit_text(Cards.bonus_text(idx), TEXT_W), Vector2(box.position.x + 38, y), 1, GOOD_COL, Occult.INK)
		else:
			ci.draw_rect(Rect2(box.position + Vector2(4, 4), Vector2(30, 40)), Color(0, 0, 0, 0.3))
			ci.draw_rect(Rect2(box.position + Vector2(4, 4), Vector2(30, 40)), Color(col, 0.3), false, 1.0)
			PixelFont.draw(ci, "EMPTY", box.position + Vector2(38, 16), 1, LOCK_COL, Occult.INK)
		if i == sel:
			_pick_box(ci, box, t)


func _draw_pockets(ci: CanvasItem, t: float, all: Array[Dictionary]) -> void:
	var p := POCKETS_PANEL
	Occult.frame(ci, p, t, false)
	PixelFont.draw(ci, "POCKETS", p.position + Vector2(6, 5), 1, Occult.GOLD, Occult.INK)
	var h := hero()
	for k: int in range(Profile.max_pockets()):
		var box := pocket_rect(k)
		var open := k < _prof.pocket_count()
		var i := Cards.SOCKETS + k
		ci.draw_rect(box, Color(0.03, 0.01, 0.06, 0.6 if open else 0.3))
		ci.draw_rect(box, Color(Occult.GOLD, 0.45 if open else 0.15), false, 1.0)
		var mid := box.position + Vector2(18, 23)
		var tx := box.position.x + 38.0
		if not open:
			Shop._draw_lock(ci, mid, 0.4)
			PixelFont.draw(ci, "LOCKED", Vector2(tx, box.position.y + 14), 1, LOCK_COL, Occult.INK)
			PixelFont.draw(ci, "THE SATCHEL", Vector2(tx, box.position.y + 24), 1, LOCK_COL, Occult.INK)
			PixelFont.draw(ci, "LEVEL %d" % k, Vector2(tx, box.position.y + 33), 1, LOCK_COL, Occult.INK)
			continue
		if k >= h.pockets.size():
			PixelFont.draw(ci, "EMPTY", Vector2(tx, box.position.y + 18), 1, LOCK_COL, Occult.INK)
		else:
			var pk: Dictionary = h.pockets[k]
			if pk.kind == Hero.POCKET_PROV:
				ShopArt.draw_thing(ci, Shop.K_PROV, pk.key, mid, ICON_SCALE, t)
				PixelFont.draw(ci, "PROVISION", Vector2(tx, box.position.y + 5), 1, Occult.BONE, Occult.INK)
				var y := box.position.y + 15.0
				for line: String in HeroSheet.wrap_words(Loot.item_name(Loot.index_of(pk.key)), TEXT_W).slice(0, 2):
					PixelFont.draw(ci, line, Vector2(tx, y), 1, Color.WHITE, Occult.INK)
					y += 9.0
				PixelFont.draw(ci, "WAITS", Vector2(tx, y), 1, GOOD_COL, Occult.INK)
			else:
				var tier := clampi(int(pk.tier), 0, 3)
				var col: Color = Arena.RARITY_COLORS[tier]
				var idx := Loot.index_of(pk.key)
				SatchelArt.draw_piece(ci, idx, mid - Vector2(11, 11), col)
				ci.draw_rect(Rect2(mid - Vector2(14, 14), Vector2(28, 28)), Color(col, 0.35), false, 1.0)
				PixelFont.draw(ci, String(Loot.RARITY_NAMES[tier]), Vector2(tx, box.position.y + 5), 1, col, Occult.INK)
				var y := box.position.y + 15.0
				for line: String in HeroSheet.wrap_words(Loot.item_name(idx), TEXT_W).slice(0, 2):
					PixelFont.draw(ci, line, Vector2(tx, y), 1, Color.WHITE, Occult.INK)
					y += 9.0
				PixelFont.draw(ci, HeroSheet.fit_text(Loot.armor_words(idx, tier), TEXT_W), Vector2(tx, y), 1, GOOD_COL, Occult.INK)
		if i == sel:
			_pick_box(ci, box, t)


func _draw_keepsakes(ci: CanvasItem, t: float, all: Array[Dictionary]) -> void:
	var p := KEEP_PANEL
	Occult.frame(ci, p, t, false)
	PixelFont.draw(ci, "KEEPSAKE", p.position + Vector2(6, 5), 1, Occult.GOLD, Occult.INK)
	var h := hero()
	var prism := Color.from_hsv(fposmod(t * 0.25, 1.0), 0.45, 1.0)
	var worn_idx := Loot.index_of(h.keepsake)
	var wx := p.position.x + 8.0
	var wy := p.position.y + 20.0
	ci.draw_rect(Rect2(wx, wy, 30, 30), Color(0, 0, 0, 0.35))
	ci.draw_rect(Rect2(wx, wy, 30, 30), Color(prism, 0.5 if worn_idx >= 0 else 0.15), false, 1.0)
	if worn_idx >= 0:
		SatchelArt.draw_piece(ci, worn_idx, Vector2(wx + 4, wy + 4), prism)
		SatchelArt.draw_gem(ci, Vector2(wx + 21, wy + 2), prism)
		PixelFont.draw(ci, "WORN", Vector2(wx + 38, wy + 2), 1, GOOD_COL, Occult.INK)
		PixelFont.draw(ci, Loot.item_name(worn_idx), Vector2(wx + 38, wy + 12), 1, Color.WHITE, Occult.INK)
		PixelFont.draw(ci, HeroSheet.fit_text(Loot.armor_words(worn_idx, Loot.KEEPSAKE_TIER), 130), Vector2(wx + 38, wy + 22), 1, GOOD_COL, Occult.INK)
	else:
		PixelFont.draw(ci, "NONE WORN", Vector2(wx + 38, wy + 2), 1, LOCK_COL, Occult.INK)
		PixelFont.draw(ci, "AN ULTRA RARE FIND", Vector2(wx + 38, wy + 14), 1, LOCK_COL, Occult.INK)
		PixelFont.draw(ci, "IS KEPT FOR GOOD", Vector2(wx + 38, wy + 23), 1, LOCK_COL, Occult.INK)
	var any := false
	for i: int in range(all.size()):
		if all[i].kind != R_KEEP:
			continue
		any = true
		var r := row_rect(i)
		var worn: bool = h.keepsake == all[i].key
		ci.draw_rect(r, Color(prism, 0.14 if worn else 0.05))
		ci.draw_rect(r, Color(prism, 0.8 if worn else 0.35), false, 1.0)
		var idx := Loot.index_of(all[i].key)
		SatchelArt.draw_piece(ci, idx, r.position + Vector2(8, 3), prism)
		var other := worn_by_other(all[i].key)
		var tag := "WORN" if worn else ("ELSE" if other != "" else "x%d" % int(all[i].n))
		PixelFont.draw_centered(ci, tag, r.get_center().x, r.end.y - 11, 1, GOOD_COL if worn else DIM_COL, Occult.INK)
		if i == sel:
			_pick_box(ci, r, t)
	if not any:
		PixelFont.draw(ci, "NONE KEPT YET", Vector2(KEEP_LIST_X, p.position.y + 28), 1, LOCK_COL, Occult.INK)
	PixelFont.draw(ci, "KEPT", Vector2(KEEP_LIST_X, p.position.y + 5), 1, DIM_COL, Occult.INK)


func _draw_info(ci: CanvasItem, t: float, all: Array[Dictionary]) -> void:
	var p := INFO_PANEL
	Occult.frame(ci, p, t, false)
	var line := message if message_t > 0.0 and message != "" else describe(all[sel])
	var col := Color("ff7a8a") if message_t > 0.0 and message != "" else Occult.BONE
	PixelFont.draw(ci, HeroSheet.fit_text(line, int(p.size.x) - 12), p.position + Vector2(6, 5), 1, col, Occult.INK)
	var act := action_of(sel)
	var hint: Array = [&"up_down", "CHOOSE   "]
	if act != "":
		hint += [&"confirm", act + "   "]
	hint += [&"back", "BACK"]
	Glyphs.draw_hint_centered(ci, 240, 252, hint, Glyphs.table_family(), Color(1, 1, 1, 0.5), Occult.INK)
