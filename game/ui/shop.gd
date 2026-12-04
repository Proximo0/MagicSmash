class_name Shop
extends RefCounted
## The shopkeeper's shop (docs/content_list.md § 45): three shelves (STATS, RUN, DECKS) and a counter (A CLEAN SLATE and
## the three provisions) drawn as a wooden shop in candle light over the dimmed room. Each thing has its picture
## (ShopArt), level pips and its price in crystals, or its gate in words (Profile.gate_why, closed_why, provision_why);
## the chosen one shows what it does and what its next level gives. Opened by the Sanctum's shopkeeper (sanctum_view.gd)
## and by the title's UNLOCKS. Left/right and up/down choose, confirm buys, back closes; a click or touch chooses a thing,
## a second one buys it. A provision goes into the pocket of the active hero (Profile.hero). The logic half (things,
## price, why, buy, move) reads and writes the profile it was opened with and nothing else; press() adds the save, the
## sounds and the burst.

const K_META := "meta"
const K_PROV := "prov"
const SHELF_NAMES: Array[String] = ["STATS", "RUN", "DECKS", "THE COUNTER"]
## The META keys on each shelf (the counter's provisions follow its A CLEAN SLATE).
const SHELF_META: Array = [
	["vigor", "might", "wisdom", "fortune", "novas", "luck"],
	["redraw", "banish", "start_level", "satchel", "favour"],
	["deck_hex", "deck_blades", "deck_priestess"],
	[Profile.RESPEC],
]
const COUNTER := 3

const PANEL := Rect2(4, 4, 472, 262)
const SHELF_X := 14.0
const SHELF_Y := 28.0
const SHELF_H := 53.0
const CELL_W := 48.0
const SHELF_W := 288.0
const ICON_SCALE := 2
const DETAIL := Rect2(310, 28, 158, 210)
const BIG_SCALE := 3
## Widths in px: the chosen thing's name, its words, and the BUY button.
const NAME_WIDTH := 142
const TEXT_WIDTH := 142
const BUY_RECT := Rect2(316, 216, 146, 16)
const CLOSE_RECT := Rect2(448, 8, 20, 14)
## What the counter shows of a thing a hero cannot be sold now, in the cell under it (the button says it in full).
const FULL_TAG := "FULL"
const NONE_TAG := "NONE"
const CRYSTAL_COL := Color("8bdcff")
const NO_COL := Color("ff7a8a")
const OK_COL := Color("8bff9e")
const DIM_COL := Color("b8a8d8")
const SPARK_LIFE := 0.7
const FLY_TIME := 0.55
const SHELF_LABEL_COL := Color("e8c98a")
const POCKET_X := 210.0
const POCKET_PITCH := 29.0
## The candles on the DECKS shelf's plank (their bases).
const CANDLES: Array[Vector2] = [Vector2(222, 166), Vector2(282, 166)]

## The long words of each thing (what the owner's CL § 45 says it does, without its numbers: the numbers come from the
## data, level_words and provision_words).
const META_WORDS := {
	"vigor": "ROBES STITCHED WITH WARDS. EACH LEVEL ADDS HEARTS TO EVERY RUN, FOR EVERY HERO.",
	"might": "A STAFF ETCHED WITH RUNES THAT BITE. EVERY SPELL HITS HARDER, RUN AFTER RUN.",
	"wisdom": "BANNED PAGES READ BY CANDLELIGHT. EVERY WIZARD LEARNS FASTER.",
	"fortune": "GOLD FINDS ITS WAY TO HER. EVERY COIN AND GEM IS WORTH MORE.",
	"novas": "A STAR SHUT IN GLASS. EVERY HERO STARTS WITH MORE NOVA CHARGES.",
	"luck": "THE CHESTS OPEN BETTER FOR HER. BETTER ARMOUR, AND NOW AND THEN A PRISMATIC ONE.",
	"redraw": "LOOK AGAIN. REDRAW THE LEVEL-UP HAND, EVERY RUN.",
	"banish": "STRIKE A CARD FROM THE DECK FOR THE REST OF THE RUN, EVERY RUN.",
	"start_level": "THE PARTY STARTS HIGHER AND KEEPS THE LEAD ALL RUN. EACH WIZARD DRAWS THOSE HANDS BEFORE THE FIRST DOOR OPENS.",
	"satchel": "ONE MORE POCKET FOR EVERY HERO, FOR PROVISIONS AND KEPT ARMOUR.",
	"favour": "THE READER DEALS THE READING AGAIN, ONCE, WHEN THE TABLE ASKS.",
	"respec": "WIPE THE SLATE. THE ACTIVE HERO GETS HER SPENT STAT POINTS BACK TO SPEND AGAIN. BOUGHT EACH TIME.",
	"deck_hex": "A DECK FOR WITCHES. OPENS HEX AND THE DEVIL, AND WITH THEM EVIL EYE.",
	"deck_blades": "A DECK FOR DUELLISTS. OPENS SPIRIT BLADES AND THE EMPRESS, AND WITH THEM DANSE MACABRE.",
	"deck_priestess": "A VEILED DECK. OPENS THE HIGH PRIESTESS, AND WITH HER WINTER VEIL.",
}
const PROV_WORDS := {
	"elixir": "A DRAUGHT FOR THE LAST HEART. WHEN HER HEARTS WOULD REACH NONE, SHE DRINKS IT AND STANDS UP.",
	"novas": "A FLASK OF STARLIGHT FOR HER NEXT RUN.",
	"tome": "HER CLASS WEAPON IS ALREADY WELL READ WHEN THE RUN BEGINS.",
}
## What the next-level lines call each META effect (Profile.EFFECTS' name -> [one, many]), and the favour's two levels.
const EFFECT_WORDS := {
	"hearts": ["+%d HEART", "+%d HEARTS"],
	"damage": ["+%d%% DAMAGE", "+%d%% DAMAGE"],
	"xp": ["+%d%% XP", "+%d%% XP"],
	"gold": ["+%d%% GOLD", "+%d%% GOLD"],
	"novas": ["+%d NOVA", "+%d NOVAS"],
	"luck": ["+%d CHEST LUCK", "+%d CHEST LUCK"],
	"redraws": ["+%d REDRAW", "+%d REDRAWS"],
	"banishes": ["+%d BANISH", "+%d BANISHES"],
	"start_level": ["THE PARTY STARTS AT LEVEL %d", "THE PARTY STARTS AT LEVEL %d"],
}
const FAVOUR_WORDS: Array[String] = ["THE READING DEALT AGAIN, ONCE", "AND IT DEALS ONE CARD MORE"]
const NOTHING := "NOTHING YET"

var active := false
var sel := 0
var message := ""
var message_t := 0.0
var _prof: Profile
var _t := 0.0
var _shown := 0.0 # the crystals as the counter shows them: they count down to the profile's
var _sparks: Array = []
var _pop := 0.0 # seconds left of the burst on the bought thing
var _pop_at := Vector2.ZERO
var _fly := -1.0 # a bought provision flying to its pocket: 0..1, -1 for none
var _fly_key := ""
var _fly_from := Vector2.ZERO
var _fly_to := Vector2.ZERO
var _bought := 0


func open(profile: Profile) -> void:
	_prof = profile
	sel = 0
	message = ""
	message_t = 0.0
	_shown = float(profile.crystals)
	_sparks.clear()
	_pop = 0.0
	_fly = -1.0
	active = true
	_t = 0.0


# ============================================================== LOGIC ===
## Every thing on sale, shelf by shelf: {"kind": K_META or K_PROV, "key", "shelf", "col"}.
static func things() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: int in range(SHELF_META.size()):
		var col := 0
		for key: String in SHELF_META[s]:
			out.append({"kind": K_META, "key": key, "shelf": s, "col": col})
			col += 1
		if s == COUNTER:
			for row: Array in Profile.PROVISIONS:
				out.append({"kind": K_PROV, "key": row[Profile.PV_KEY], "shelf": s, "col": col})
				col += 1
	return out


## The things on shelf `s`, in order.
static func shelf_things(s: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for th: Dictionary in things():
		if th.shelf == s:
			out.append(th)
	return out


static func thing_name(th: Dictionary) -> String:
	if th.kind == K_PROV:
		return Loot.item_name(Loot.index_of(th.key))
	return Profile.META[Profile.meta_index(th.key)][1]


static func thing_words(th: Dictionary) -> String:
	return String((PROV_WORDS if th.kind == K_PROV else META_WORDS).get(th.key, ""))


static func wrap_text(text: String, width: int) -> Array[String]:
	return HeroSheet.wrap_words(text, width)


## What level `lv` of META row `key` gives in all, in words ("+8% DAMAGE", "3 POCKETS"), from the data.
static func level_words(key: String, lv: int) -> String:
	if lv <= 0:
		return NOTHING
	if key == "satchel":
		return "%d POCKETS" % (Profile.BASE_POCKETS + lv)
	if key == "favour":
		var parts: Array[String] = []
		for k: int in range(mini(lv, FAVOUR_WORDS.size())):
			parts.append(FAVOUR_WORDS[k])
		return " ".join(parts)
	if key.begins_with("deck_"):
		return "OPEN"
	var e: Variant = Profile.EFFECTS.get(key)
	if e == null:
		return ""
	var name: String = e[0]
	var amount := roundi(float(e[1]) * lv * (100.0 if name in ["damage", "xp", "gold"] else 1.0))
	if name == "start_level":
		amount += 1
	var forms: Array = EFFECT_WORDS.get(name, ["%d", "%d"])
	return String(forms[0] if amount == 1 else forms[1]) % amount


func _meta_of(th: Dictionary) -> int:
	return Profile.meta_index(th.key) if th.kind == K_META else -1


## The level of thing `i` bought (a provision: 1 when packed) and its last.
func level(i: int) -> int:
	var th := things()[i]
	if th.kind == K_PROV:
		return 1 if _prof.heroes[_prof.hero].has_provision(th.key) else 0
	return _prof.level(th.key)


func max_level(i: int) -> int:
	var th := things()[i]
	if th.kind == K_PROV:
		return 1
	return Profile.max_level(_meta_of(th))


## True for a provision the active hero carries.
func packed(i: int) -> bool:
	var th := things()[i]
	return th.kind == K_PROV and level(i) > 0


## What thing `i` costs now, -1 for none (maxed or held back: why says so).
func price(i: int) -> int:
	var th := things()[i]
	if th.kind == K_PROV:
		return Profile.provision_price(th.key)
	return _prof.next_cost(_meta_of(th))


## Why thing `i` cannot be bought now, in words: "" when it can (crystals aside), as the profile says it.
func why(i: int) -> String:
	var th := things()[i]
	if th.kind == K_PROV:
		return _prof.provision_why(_prof.hero, th.key)
	return _prof.closed_why(_meta_of(th))


## The refusal as a player reads it: why, or NOT ENOUGH CRYSTALS.
func refusal(i: int) -> String:
	var w := why(i)
	match w:
		"":
			return "NOT ENOUGH CRYSTALS" if price(i) > _prof.crystals else ""
		Profile.WHY_MAX:
			return "MAXED"
		Profile.WHY_PACKED:
			return "ALREADY PACKED"
		Profile.WHY_NO_POCKET:
			return "NO POCKET FREE"
		Profile.WHY_NO_POINTS:
			return "NO POINTS SPENT"
	return w


func can_buy(i: int) -> bool:
	return why(i) == "" and price(i) <= _prof.crystals


## Buys thing `i`: the crystals go, the row levels up or the provision lands in the active hero's first free pocket.
## False, nothing paid, for any refusal. It never writes (press does).
func buy(i: int) -> bool:
	var th := things()[i]
	if th.kind == K_PROV:
		return _prof.buy_provision(_prof.hero, th.key)
	return _prof.buy(_meta_of(th))


## The text under a thing's picture: its price, MAX, PACKED, FULL, or the numeral of the Seal it waits for.
func cell_tag_words(th: Dictionary) -> String:
	var i := things().find(th)
	var w := why(i)
	if w == "":
		return "%d" % price(i)
	if w == Profile.WHY_NO_POCKET:
		return FULL_TAG
	if w == Profile.WHY_NO_POINTS:
		return NONE_TAG
	if w.begins_with(Profile.WHY_WIN):
		return Seals.numeral(Profile.gate_step(th.key, level(i) + 1))
	return w


## Moves the cursor: `dx` along its shelf (wrapping), `dy` to another shelf (wrapping, to the same place or the last).
func move(dx: int, dy: int) -> void:
	var all := things()
	var th: Dictionary = all[sel]
	var row := shelf_things(th.shelf)
	if dx != 0:
		var c := wrapi(th.col + dx, 0, row.size())
		sel = all.find(row[c])
	if dy != 0:
		var s := wrapi(th.shelf + dy, 0, SHELF_META.size())
		var to := shelf_things(s)
		sel = all.find(to[mini(th.col, to.size() - 1)])


## The rectangle of thing `i`'s cell (its picture, plank and tag).
func cell_rect(i: int) -> Rect2:
	var th := things()[i]
	return Rect2(SHELF_X + th.col * CELL_W, SHELF_Y + th.shelf * SHELF_H + 8.0, CELL_W - 2.0, SHELF_H - 9.0)


func _pocket_mid(k: int) -> Vector2:
	return Vector2(POCKET_X + 14.0 + k * POCKET_PITCH, SHELF_Y + COUNTER * SHELF_H + 21.0)


# ============================================================== INPUT ===
func update(delta: float) -> void:
	if not active:
		return
	_t += delta
	message_t = maxf(0.0, message_t - delta)
	_pop = maxf(0.0, _pop - delta)
	var gap := _shown - float(_prof.crystals)
	if absf(gap) > 0.5:
		_shown -= signf(gap) * minf(absf(gap), maxf(40.0, absf(gap) * 4.0) * delta)
	else:
		_shown = float(_prof.crystals)
	for sp: Dictionary in _sparks:
		sp.p += sp.v * delta
		sp.v.y += 110.0 * delta
		sp.life -= delta
	_sparks = _sparks.filter(func(sp: Dictionary) -> bool: return sp.life > 0.0)
	if _fly >= 0.0:
		_fly += delta / FLY_TIME
		if _fly >= 1.0:
			_fly = -1.0
			_burst(_fly_to, 12, Color("8bff9e"))


## Buys the chosen thing with its save, sounds and burst, or says why not. True when it was bought.
func press() -> bool:
	var i := sel
	var th := things()[i]
	var at := cell_rect(i).get_center() - Vector2(0, 4)
	if buy(i):
		Save.write()
		_bought += 1
		Sfx.play("coin")
		Sfx.play("powerup", -4.0)
		_pop = 0.5
		_pop_at = at
		_burst(at, 22, CRYSTAL_COL)
		if th.kind == K_PROV:
			_fly = 0.0
			_fly_key = th.key
			_fly_from = at
			_fly_to = _pocket_mid((_prof.heroes[_prof.hero] as Hero).pockets.size() - 1)
		message = "BOUGHT: " + thing_name(th)
		message_t = 2.0
		return true
	Sfx.play("hurt", -6.0)
	message = refusal(i)
	message_t = 2.0
	return false


## `n` sparks from `at`, fanned out on the golden angle (no randomness: the same buy always bursts the same).
func _burst(at: Vector2, n: int, col: Color) -> void:
	for k: int in range(n):
		var a := float(k + _bought * 3) * 2.399963
		var sp := 38.0 + 52.0 * fposmod(float(k) * 0.37, 1.0)
		_sparks.append({"p": at, "v": Vector2(cos(a), sin(a) - 0.5) * sp, "life": SPARK_LIFE * (0.6 + 0.4 * fposmod(float(k) * 0.61, 1.0)),
			"col": col if k % 3 != 0 else Color.WHITE})


## One input event. Returns true when the shop closes.
func handle(event: InputEvent) -> bool:
	if not active:
		return false
	if PlayerInput.back_pressed(event):
		active = false
		Sfx.play("menu_select")
		return true
	var d := PlayerInput.menu_dir(event)
	if d != 0:
		move(0, d)
		Sfx.play("menu_move")
		return false
	var side: Array = PlayerInput.menu_side(event)
	if int(side[1]) != 0:
		move(int(side[1]), 0)
		Sfx.play("menu_move")
		return false
	if event is InputEventMouseMotion:
		_hover(event.position)
		return false
	if HeroSheet.tap_of(event):
		if CLOSE_RECT.has_point(event.position):
			active = false
			Sfx.play("menu_select")
			return true
		if BUY_RECT.has_point(event.position):
			press()
			return false
		for i: int in range(things().size()):
			if cell_rect(i).has_point(event.position):
				if sel == i:
					press()
				else:
					sel = i
					Sfx.play("menu_move")
		return false
	if PlayerInput.confirm_device(event) != -99:
		press()
	return false


func _hover(at: Vector2) -> void:
	for i: int in range(things().size()):
		if cell_rect(i).has_point(at) and sel != i:
			sel = i
			Sfx.play("menu_move")


# ============================================================== DRAW ===
const SHOP_HINT: Array = [&"left_right", "THING   ", &"up_down", "SHELF   ", &"confirm", "BUY   ", &"back", "BACK"]


func draw(ci: CanvasItem, t: float) -> void:
	if not active:
		return
	var all := things()
	# The room dims, the back wall shows through a little, the candles light it.
	ci.draw_rect(Rect2(0, 0, 480, 270), Color(0.02, 0.0, 0.05, 0.72))
	ShopArt.draw_wall(ci, PANEL, 1.0)
	for c: Vector2 in CANDLES:
		ShopArt.draw_glow(ci, c - Vector2(0, 16), t, c.x)
	ShopArt.draw_glow(ci, Vector2(DETAIL.position.x + 20.0, 30.0), t, 3.0, 0.6)
	_frame(ci, t)
	PixelFont.draw(ci, "THE SHOP", Vector2(14, 11), 2, Occult.GOLD, Occult.INK)
	_draw_crystals(ci)
	_draw_close(ci)
	for s: int in range(SHELF_META.size()):
		_draw_shelf(ci, s, t)
	for c: Vector2 in CANDLES:
		Occult.candle(ci, c, t, c.x, 14)
	_draw_pockets(ci, t)
	for i: int in range(all.size()):
		_draw_cell(ci, i, all[i], t)
	_draw_detail(ci, t)
	for sp: Dictionary in _sparks:
		var a := clampf(sp.life / SPARK_LIFE, 0.0, 1.0)
		ci.draw_rect(Rect2((sp.p as Vector2).floor(), Vector2(2, 2)), Color(sp.col, a))
	if _fly >= 0.0:
		var k := _fly
		var p := _fly_from.lerp(_fly_to, k) - Vector2(0, sin(k * PI) * 26.0)
		ShopArt.draw_thing(ci, K_PROV, _fly_key, p, ICON_SCALE, t)
	if message_t > 0.0:
		var a := clampf(message_t * 2.0, 0.0, 1.0)
		var bad := message.begins_with("BOUGHT") == false
		PixelFont.draw_centered(ci, message, DETAIL.get_center().x, BUY_RECT.position.y - 11.0, 1, Color(NO_COL if bad else OK_COL, a), Occult.INK)
	Glyphs.draw_hint_centered(ci, 240, 251, SHOP_HINT, Glyphs.table_family(), Color(1, 1, 1, 0.55), Occult.INK)


func _frame(ci: CanvasItem, t: float) -> void:
	var r := PANEL
	ci.draw_rect(r, Occult.INK, false, 2.0)
	ci.draw_rect(r.grow(-2), Color(Occult.GOLD, 0.55), false, 1.0)
	for c: Vector2 in [r.position + Vector2(3, 3), Vector2(r.end.x - 6, r.position.y + 3), Vector2(r.position.x + 3, r.end.y - 6), r.end - Vector2(6, 6)]:
		ci.draw_rect(Rect2(c, Vector2(3, 3)), Occult.GOLD)
	ci.draw_rect(Rect2(DETAIL.position.x - 5, 28, 1, 210), Color(Occult.GOLD, 0.25))


func _draw_crystals(ci: CanvasItem) -> void:
	var txt := "%d" % roundi(_shown)
	var w := PixelFont.text_width(txt, 2)
	var x := 440.0 - w
	PixelFont.draw(ci, txt, Vector2(x, 11), 2, CRYSTAL_COL if _shown > 0.5 else NO_COL, Occult.INK)
	var g := Vector2(x - 12.0, 12.0)
	ci.draw_colored_polygon(PackedVector2Array([g + Vector2(4, 0), g + Vector2(8, 5), g + Vector2(4, 11), g + Vector2(0, 5)]), Occult.INK)
	ci.draw_colored_polygon(PackedVector2Array([g + Vector2(4, 1), g + Vector2(7, 5), g + Vector2(4, 9), g + Vector2(1, 5)]), CRYSTAL_COL)
	ci.draw_rect(Rect2(g + Vector2(3, 3), Vector2(1, 2)), Color.WHITE)


func _draw_close(ci: CanvasItem) -> void:
	var r := CLOSE_RECT
	ci.draw_rect(r, Color(Occult.INK, 0.8))
	ci.draw_rect(r, Color(Occult.GOLD, 0.5), false, 1.0)
	PixelFont.draw_centered(ci, "X", r.get_center().x, r.position.y + 4, 1, Occult.BONE)


func _draw_shelf(ci: CanvasItem, s: int, t: float) -> void:
	var y0 := SHELF_Y + s * SHELF_H
	PixelFont.draw(ci, SHELF_NAMES[s], Vector2(SHELF_X, y0), 1, SHELF_LABEL_COL, Occult.INK)
	ShopArt.draw_plank(ci, SHELF_X - 2.0, y0 + 32.0, SHELF_W + 2.0)
	# Two brackets hold each plank to the wall.
	for bx: float in [SHELF_X + 20.0, SHELF_X + SHELF_W - 24.0]:
		ci.draw_rect(Rect2(bx, y0 + 36.0, 3, 4), ShopArt.WOOD_DARK)
		ci.draw_rect(Rect2(bx - 1.0, y0 + 39.0, 5, 1), ShopArt.WOOD_DARK)


## The counter's pockets: the active hero's, with what each holds (a flying provision is not in its pocket yet).
func _draw_pockets(ci: CanvasItem, t: float) -> void:
	var y0 := SHELF_Y + COUNTER * SHELF_H
	var h: Hero = _prof.heroes[_prof.hero]
	var name := h.name
	PixelFont.draw(ci, "POCKETS", Vector2(POCKET_X, y0), 1, SHELF_LABEL_COL, Occult.INK)
	PixelFont.draw(ci, name, Vector2(SHELF_X + SHELF_W - PixelFont.text_width(name), y0), 1, DIM_COL, Occult.INK)
	for k: int in range(Profile.max_pockets()):
		var mid := _pocket_mid(k)
		var r := Rect2(mid - Vector2(13, 12), Vector2(26, 24))
		var open := k < _prof.pocket_count()
		ci.draw_rect(r, Color(0.03, 0.01, 0.06, 0.7 if open else 0.35))
		ci.draw_rect(r, Color(Occult.GOLD, 0.45 if open else 0.15), false, 1.0)
		if not open:
			_draw_lock(ci, mid, 0.4)
			continue
		if k >= h.pockets.size() or (_fly >= 0.0 and k == h.pockets.size() - 1):
			continue
		var pk: Dictionary = h.pockets[k]
		if pk.kind == Hero.POCKET_PROV:
			ShopArt.draw_thing(ci, K_PROV, pk.key, mid, 2, t)
		else:
			SatchelArt.draw_piece_mid(ci, Loot.index_of(pk.key), mid, Arena.RARITY_COLORS[clampi(int(pk.tier), 0, 3)])


## A padlock 7 x 8, its middle on `mid`.
static func _draw_lock(ci: CanvasItem, mid: Vector2, alpha: float) -> void:
	var p := (mid - Vector2(3.5, 4.0)).floor()
	ci.draw_rect(Rect2(p + Vector2(1, 0), Vector2(5, 4)), Color(Occult.BONE, alpha), false, 1.0)
	ci.draw_rect(Rect2(p + Vector2(0, 3), Vector2(7, 5)), Color(Occult.GOLD, alpha))
	ci.draw_rect(Rect2(p + Vector2(3, 5), Vector2(1, 2)), Color(Occult.INK, alpha))


func _draw_cell(ci: CanvasItem, i: int, th: Dictionary, t: float) -> void:
	var r := cell_rect(i)
	var picked := i == sel
	var w := why(i)
	var closed := w != "" and w != Profile.WHY_MAX and w != Profile.WHY_PACKED
	var lv := level(i)
	var mid := Vector2(r.position.x + (CELL_W - 2.0) / 2.0, r.position.y + 12.0)
	if picked:
		var pulse := 0.5 + 0.5 * sin(t * 6.0)
		ci.draw_rect(r, Color(Occult.GOLD, 0.10 + 0.06 * pulse))
		ci.draw_rect(r, Color(Occult.GOLD, 0.65 + 0.35 * pulse), false, 1.0)
		mid.y -= 1.0 + roundf(sin(t * 4.0))
	var alpha := 0.5 if closed and w != Profile.WHY_NO_POCKET else 1.0
	var scale := ICON_SCALE
	if _pop > 0.0 and picked:
		mid.y -= sin(_pop / 0.5 * PI) * 4.0
	ShopArt.draw_thing(ci, th.kind, th.key, mid, scale, t, alpha)
	if _pop > 0.0 and picked:
		var k := 1.0 - _pop / 0.5
		ci.draw_arc(_pop_at, 6.0 + 20.0 * k, 0.0, TAU, 20, Color(Color.WHITE, 1.0 - k), 1.0)
	# The pips: one for each level of the row, lit for the levels bought.
	var y := r.position.y + 30.0
	if th.kind == K_META and th.key != Profile.RESPEC:
		var mx := max_level(i)
		var px := r.position.x + (CELL_W - 2.0 - (mx * 7.0 - 2.0)) / 2.0
		for k: int in range(mx):
			ci.draw_rect(Rect2(px + k * 7.0, y, 5, 4), CRYSTAL_COL if k < lv else Color("3a2f55"))
	# The tag: the price (blue when she can pay, red when she cannot), MAX, PACKED, FULL or the Seal it waits for.
	var tag := cell_tag_words(th)
	var col := CRYSTAL_COL if price(i) <= _prof.crystals else NO_COL
	if w == Profile.WHY_MAX or w == Profile.WHY_PACKED:
		col = OK_COL
	elif w != "":
		col = DIM_COL
	var tw := PixelFont.text_width(tag)
	var lock := w.begins_with(Profile.WHY_WIN)
	var tx := r.position.x + (CELL_W - 2.0 - tw - (9.0 if lock else 0.0)) / 2.0
	if lock:
		_draw_lock(ci, Vector2(tx + 3.5, y + 10.0), 0.9)
		tx += 9.0
	PixelFont.draw(ci, tag, Vector2(tx, y + 6.0), 1, col, Occult.INK)


func _draw_detail(ci: CanvasItem, t: float) -> void:
	var th := things()[sel]
	var d := DETAIL
	ci.draw_rect(d, Color(0.04, 0.015, 0.08, 0.82))
	ci.draw_rect(d, Color(Occult.GOLD, 0.5), false, 1.0)
	var x := d.position.x + 8.0
	# The picture on a little stand, and beside it the levels and the price.
	var ic := Rect2(x, d.position.y + 8.0, 40, 40)
	ci.draw_rect(ic, Color(0.0, 0.0, 0.0, 0.35))
	ci.draw_rect(ic, Color(Occult.GOLD, 0.35), false, 1.0)
	ShopArt.draw_thing(ci, th.kind, th.key, ic.get_center(), BIG_SCALE, t)
	var tx := x + 48.0
	var i := sel
	var mx := max_level(i)
	if th.kind == K_META and th.key != Profile.RESPEC:
		PixelFont.draw(ci, "LEVEL %d OF %d" % [level(i), mx], Vector2(tx, d.position.y + 10.0), 1, Occult.BONE, Occult.INK)
		for k: int in range(mx):
			ci.draw_rect(Rect2(tx + k * 9.0, d.position.y + 22.0, 7, 7), CRYSTAL_COL if k < level(i) else Color("3a2f55"))
	elif th.kind == K_PROV:
		PixelFont.draw(ci, "PROVISION", Vector2(tx, d.position.y + 10.0), 1, Occult.BONE, Occult.INK)
		PixelFont.draw(ci, "USED UP BY A RUN", Vector2(tx, d.position.y + 22.0), 1, DIM_COL, Occult.INK)
	else:
		PixelFont.draw(ci, "BOUGHT EACH TIME", Vector2(tx, d.position.y + 10.0), 1, Occult.BONE, Occult.INK)
	var price_txt := "%d CRYSTALS" % price(i) if price(i) >= 0 else why(i)
	var w := why(i)
	var pc := CRYSTAL_COL if w == "" and price(i) <= _prof.crystals else (OK_COL if w == Profile.WHY_MAX or w == Profile.WHY_PACKED else NO_COL)
	if w != "" and w != Profile.WHY_MAX and w != Profile.WHY_PACKED:
		pc = DIM_COL
	PixelFont.draw(ci, price_txt, Vector2(tx, d.position.y + 36.0), 1, pc, Occult.INK)
	var y := d.position.y + 56.0
	PixelFont.draw(ci, thing_name(th), Vector2(x, y), 1, Occult.GOLD, Occult.INK)
	y += 13.0
	for line: String in wrap_text(thing_words(th), TEXT_WIDTH):
		PixelFont.draw(ci, line, Vector2(x, y), 1, Occult.BONE, Occult.INK)
		y += 9.0
	y += 4.0
	for line: Array in _lines(th):
		for l: String in wrap_text(line[0], TEXT_WIDTH):
			PixelFont.draw(ci, l, Vector2(x, y), 1, line[1], Occult.INK)
			y += 9.0
	_draw_button(ci, t)


## The lines under a thing's words: what it gives now and what the next level gives, as [text, colour].
func _lines(th: Dictionary) -> Array:
	var out: Array = []
	var i := sel
	if th.kind == K_PROV:
		out.append([Profile.provision_words(th.key), Color("c9b8ff")])
		var h: Hero = _prof.heroes[_prof.hero]
		out.append(["INTO %s'S POCKET" % h.name, DIM_COL])
		return out
	if th.key == Profile.RESPEC:
		var n := (_prof.heroes[_prof.hero] as Hero).points_spent()
		out.append(["SHE HAS SPENT %d POINT%s" % [n, "" if n == 1 else "S"], Color("c9b8ff")])
		return out
	var lv := level(i)
	if th.key.begins_with("deck_"):
		out.append(["THE CARDS ARE OPEN" if lv > 0 else "THE CARDS ARE SEALED", Color("c9b8ff")])
		return out
	out.append(["NOW: " + level_words(th.key, lv), DIM_COL])
	if lv < max_level(i):
		out.append(["NEXT: " + level_words(th.key, lv + 1), Color("c9b8ff")])
	return out


func _draw_button(ci: CanvasItem, t: float) -> void:
	var i := sel
	var r := BUY_RECT
	var w := why(i)
	var txt := ""
	var col := CRYSTAL_COL
	if w == "":
		if price(i) <= _prof.crystals:
			txt = "BUY    %d" % price(i)
		else:
			txt = "NEED %d MORE" % (price(i) - _prof.crystals)
			col = NO_COL
	elif w == Profile.WHY_MAX:
		txt = "MAX"
		col = OK_COL
	elif w == Profile.WHY_PACKED:
		txt = "PACKED"
		col = OK_COL
	else:
		txt = w
		col = DIM_COL
	var live := w == "" and price(i) <= _prof.crystals
	ci.draw_rect(r, Color(Occult.BLOOD if live else Color("2a1f40"), 0.6 + (0.2 * sin(t * 6.0) if live else 0.0)))
	ci.draw_rect(r, Color(col, 0.8), false, 1.0)
	PixelFont.draw_centered(ci, txt, r.get_center().x, r.position.y + 5, 1, col, Occult.INK)
