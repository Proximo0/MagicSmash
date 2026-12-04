class_name MonsterCard
extends RefCounted
## Draws a monster card face (Cards): a tarot-style frame around the monster's sprite, its name and its bonus.
## Used by the arena's card reveal and the card album. Unfound cards draw as a dark silhouette.

## Sprite per Bestiary kind, in kind order (Cards.enemy maps a card to its kind). The ten kinds after these draw their
## still picture (`Still.enemy_key`, the figure the arena shows them as): see face_texture.
const ENEMY_SPRITES := ["goblin_a", "skeleton_a", "slime_a", "mslime_a", "bat_a", "orc_a", "mage_a", "lich",
	"wraith_a", "tome_a", "gargoyle_a", "priest_a"]
const SOCKET_COLORS := [Color("8bdcff"), Color("ff8af0"), Color("ffd94d")]
const INK := Color("0b0716")
const FACE := Color("1b1030")
const GOLD := Color("ffd94d")
## The least share of a sprite's width and height a card must show to draw it at twice its size.
const BUST := 0.65
## A still picture of which less than this share of its width or height fits at its own size is drawn at half of it.
const SHRINK := 0.5
## A card narrower than this draws no name (the satchel's 30 px socket thumbnail).
const THUMB := 40.0
## The rectangle of each sprite that holds pixels, by sprite key (read once from its texture).
static var _drawn := {}


## A card face filling `r` (best at 64x96 or larger). `found` false draws the silhouette and "?????".
## `with_bonus` false leaves the bonus line off (the album's small cards show it in the info panel instead).
static func draw(ci: CanvasItem, r: Rect2, idx: int, found: bool, t: float, shine: float = 0.0,
		with_bonus: bool = true) -> void:
	var sock: int = Cards.socket(idx)
	# The owner's painted card (frame, name and type painted in) when its file exists; found cards only.
	if found:
		ci.draw_rect(r.grow(1), INK)
		if Art.draw(ci, "cards/monsters", Cards.key(idx), r):
			_shine(ci, r, t, shine)
			return
	ci.draw_rect(r.grow(1), INK)
	ci.draw_rect(r, FACE)
	if r.size.x < 16.0:
		return # a card seen edge-on while it turns over: too narrow for a window, a frame or text
	ci.draw_rect(r.grow(-1), Color(GOLD, 0.85 if found else 0.3), false, 1.0)
	ci.draw_rect(r.grow(-3), Color(SOCKET_COLORS[sock], 0.5 if found else 0.15), false, 1.0)
	var win := Rect2(r.position.x + 6, r.position.y + 12, r.size.x - 12, r.size.y * 0.5)
	ci.draw_rect(win, Color("0f0820"))
	# A slow ray burst behind a found monster.
	if found:
		var c := win.get_center()
		for i: int in range(8):
			var a := t * 0.4 + i * TAU / 8.0
			ci.draw_line(c, c + Vector2.from_angle(a) * win.size.length() * 0.5, Color(SOCKET_COLORS[sock], 0.12), 2.0)
	var kind := Cards.enemy(idx) # the monster on the card; a Seal card has none
	var sprite := face_key(kind)
	var tex: Texture2D = face_texture(kind, not found)
	if kind < 0: # a Seal card: a plain stand-in face, its numeral, until its painting lands
		var num := Seals.numeral(Seals.of_card(idx))
		var ns := clampi(int((win.size.x - 4.0) / PixelFont.text_width(num, 1)), 1, 3)
		PixelFont.draw_centered(ci, num, win.get_center().x, win.get_center().y - 3.5 * ns, ns, Color(GOLD, 0.9 if found else 0.3), INK)
	if tex:
		# The card frames the drawn part of the sprite (its map is padded so that it stays centred when it flips)
		# at the largest whole scale that fits the window. A monster too big for twice its size is still drawn
		# so when at least BUST of its width and height fits: what does not fit is cut from the feet up and
		# evenly from both sides, which leaves a bust of the big monsters.
		var src := _drawn_part(sprite, tex)
		var room := win.size - Vector2(2, 2)
		var scale := maxf(1.0, floorf(minf(room.x / src.size.x, room.y / src.size.y)))
		var shrunk := scale == 1.0 and kind >= ENEMY_SPRITES.size() \
			and (room.x < src.size.x * SHRINK or room.y < src.size.y * SHRINK)
		if shrunk: # a boss still too big to be a bust at its own size: half of it, whole
			scale = 0.5
		elif scale < 2.0 and room.x >= src.size.x * 2.0 * BUST and room.y >= src.size.y * 2.0 * BUST:
			scale = 2.0
		var seen := Vector2(minf(src.size.x, floorf(room.x / scale)), minf(src.size.y, floorf(room.y / scale)))
		src = Rect2(src.position.x + floorf((src.size.x - seen.x) / 2.0), src.position.y, seen.x, seen.y)
		var size := seen * scale
		var at := (win.get_center() - size / 2.0).floor()
		var tint := Color.WHITE if found else Color(0.12, 0.06, 0.2)
		ci.draw_texture_rect_region(tex, Rect2(at, size), src, tint)
	ci.draw_rect(win, Color(GOLD, 0.5 if found else 0.2), false, 1.0)
	var cx := r.get_center().x
	PixelFont.draw_centered(ci, Cards.SOCKET_NAMES[sock], cx, r.position.y + 4, 1,
		Color(SOCKET_COLORS[sock], 0.9 if found else 0.35), INK)
	var name_y := win.end.y + 4
	if found and r.size.x < THUMB:
		pass # a thumbnail (the satchel's socket box) has no room for a name: its box names the card
	elif found:
		var under := _fit_centered(ci, Cards.card_name(idx), cx, name_y, r.size.x - 6, GOLD)
		if with_bonus:
			_fit_centered(ci, Cards.bonus_text(idx), cx, under + 1.0, r.size.x - 6, Color("5dff7a"))
	else:
		PixelFont.draw_centered(ci, "?????", cx, name_y, 1, Color(GOLD, 0.35), INK)
	_shine(ci, r, t, shine)


## The key `_drawn_part` files kind `kind`'s picture under: its code sprite's or its still's name; "" for none.
static func face_key(kind: int) -> String:
	if kind < 0 or kind >= Bestiary.count():
		return ""
	return ENEMY_SPRITES[kind] if kind < ENEMY_SPRITES.size() else Still.enemy_key(kind)


## The picture on the face of the card of Bestiary kind `kind`: the code sprite of the first twelve (`flash` the white
## copy, for the silhouette), the still picture of the rest; null for none.
static func face_texture(kind: int, flash: bool = false) -> Texture2D:
	var key := face_key(kind)
	if key == "":
		return null
	if kind < ENEMY_SPRITES.size():
		return Sprites.get_tex(key, flash)
	return Art.tex(Still.GROUP, key)


## The light that sweeps across a card.
static func _shine(ci: CanvasItem, r: Rect2, t: float, shine: float) -> void:
	if shine > 0.0:
		var sx := r.position.x + fposmod(t * 140.0, r.size.x + 40.0) - 20.0
		for k: int in range(6):
			var x := sx + k
			if x >= r.position.x and x < r.end.x:
				ci.draw_rect(Rect2(x, r.position.y, 1, r.size.y), Color(1, 1, 1, 0.18 * shine))


static func _drawn_part(key: String, tex: Texture2D) -> Rect2:
	if not _drawn.has(key):
		_drawn[key] = Rect2(tex.get_image().get_used_rect())
	return _drawn[key]


## The lines a card's name is drawn in, each at most `width` px: the whole name, else without its leading "THE ",
## else that broken at a space or a hyphen, a word still too wide cut in two with a hyphen. At most two lines.
static func name_lines(text: String, width: float) -> Array[String]:
	var out: Array[String] = [text]
	if PixelFont.text_width(text, 1) <= width:
		return out
	var short := text.trim_prefix("THE ")
	out = [short]
	if PixelFont.text_width(short, 1) <= width:
		return out
	var words: Array[String] = []
	for w: String in short.split(" ", false):
		var parts := w.split("-")
		for k: int in range(parts.size()):
			words.append(parts[k] + ("-" if k < parts.size() - 1 else ""))
	var lines: Array[String] = []
	var cur := ""
	for w: String in words:
		var join := w if cur == "" else (cur + w if cur.ends_with("-") else cur + " " + w)
		if cur != "" and PixelFont.text_width(join, 1) > width:
			lines.append(cur)
			cur = w
		else:
			cur = join
	lines.append(cur)
	var fixed: Array[String] = []
	for l: String in lines:
		if PixelFont.text_width(l, 1) <= width or l.length() < 4:
			fixed.append(l)
		else:
			var mid := int(ceil(l.length() / 2.0))
			fixed.append(l.substr(0, mid) + "-")
			fixed.append(l.substr(mid))
	return fixed.slice(0, 2)


## Draws the card's name centred from `y` in name_lines; returns the y under it.
static func _fit_centered(ci: CanvasItem, text: String, cx: float, y: float, width: float, c: Color) -> float:
	for line: String in name_lines(text, width):
		PixelFont.draw_centered(ci, line, cx, y, 1, c, INK)
		y += 9.0
	return y
