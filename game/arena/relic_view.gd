class_name ArenaRelicView
extends Node2D
## Arena: what the relics look like as they act (docs/content_list.md § 55; their rules are WorldRelics'). This node
## draws over the room's top (over the wizards); `over`, a child of the HUD node, draws the coin CHARON'S OBOL flips to
## her nova pip and the gold ANUBIS' SCALES puts round her HUD hearts. World.EV_RELIC (ArenaEvents routes it to
## on_event, a = her seat + WorldRelics.FIRST the first time, b = Vector3i(relic, ACT or END, detail)) is a relic acting:
##   MJOLNIR SHARD     a bolt from the screen's top (under the HUD) to the foe, a flash, a scorch and thunder
##   MEDUSA'S GAZE     her eyes flash red over her and a ring of stone-green runs out to the gaze's reach, with a hiss;
##                     a foe turning to stone puffs grey dust, stays grey and still (foe_tint, draw_coat: its cracks);
##                     END: the stone cracks off it in shards as it wakes
##   PROMETHEUS' COAL  a spark where a foe is lit; a burning foe flickers orange and sheds embers (foe_tint, draw_coat)
##   HUGINN'S FEATHER  the raven circling over her (every wizard holding it, from P_RELICS) dives at the foe; END:
##                     feathers where it strikes, and it flies back to her
##   ANUBIS' SCALES    a gold ankh rises over her, her HUD hearts ringed in gold, a soft bell
##   CHARON'S OBOL     a coin pops off her and flips through the air to her HUD's newest nova pip, which lights
##   HYDRA'S TOOTH     the foe bursts in venom and the fangs fly out at the World's angles; END: a fang strikes
##   THE GOLDEN FLEECE a column of gold where the gilded chest drops (World.PK_CHEST_GILT, its own gold sprite)
## The first time each relic of hers acts this run a plate names it over her, as the Readings' tags do (its icon in a
## frame of her tier's colour, its name at 2x) for PLATE_LIFE s, clear of every wizard's body and of a banner, on the
## screen (plate_rect); two at once take turns. The pause screen lists what each wizard holds (draw_pause).

## The arena's meta key for this node (attach, of).
const META := &"relic_view"

## The plate: its life and fade, the icon's frame (the Readings' ICON_BOX) and the white of its first moment, the gap
## to the name under it, the name's scale, and how far it keeps from a body or a banner, px.
const PLATE_LIFE := 1.5
const PLATE_FADE := 0.3
const ICON_BOX := 20
const ICON_FLASH := 0.12
const PLATE_GAP := 2.0
const PLATE_SCALE := 2
const PLATE_CLEAR := 3.0
## Over her the plate leaves this much room above her body for her own marks (the raven circling, MEDUSA's eyes,
## ANUBIS' ankh), px.
const PLATE_HEAD := 20.0
## The screen's band a banner covers while one is up or waiting (the minute's and the boss's at y 96 and its 44 px,
## the act card's wider band at 82), screen px.
const BANNER_BAND := Rect2(0, 76, 480, 78)

## MJOLNIR SHARD: the bolt's gold, its blue edge and pale flash, how long it lives, the scorch it leaves.
const BOLT_GOLD := Color("fff36a")
const BOLT_BLUE := Color("8fe3ff")
const BOLT_PALE := Color("fff6c0")
const BOLT_LIFE := 0.22
const BOLT_CLEAR := 7.0 # px a bolt keeps off her body: its jag and its fringe reach about this far
const BOLT_SAMPLES := 32
const VIEW_SMOOTH := 20.0 # Arena._smooth's rate: a wizard's view trails her by her speed / VIEW_SMOOTH
const SCORCH := Color("2a1e36")
## MEDUSA'S GAZE: the gaze's green, the stone's light, its dark and its tint, the coat laid over a stone foe, her eyes'
## red and how long they burn, how high over her feet.
const GAZE_GREEN := Color("9be07a")
const STONE_LIGHT := Color("cfd9bf")
const STONE_DARK := Color("4e4e5c")
const STONE_TINT := Color(0.55, 0.55, 0.58)
const STONE_COAT := Color("a8aab4")
const STONE_COAT_A := 0.72
const EYE_RED := Color("ff4d4d")
const GAZE_SECS := 0.7
const EYES_UP := 42.0
## PROMETHEUS' COAL: the fire's colours, its tint on a burning foe, how fast it flickers, an ember every so often.
const FIRE := Color("ff9a3c")
const EMBER_HOT := Color("ffe066")
const EMBER := Color("ff4d1f")
const BURN_TINT := Color(1.0, 0.62, 0.32)
const BURN_FLICKER := 23.0
const EMBER_EVERY := 0.09
const EMBERS_MOST := 24
## HUGINN'S FEATHER: the circle's middle over her feet and its half-widths, its turn (rad/s) and flaps a second, the
## flight back after a strike (s), how long a dive waits for its strike before it flies back anyway, its glow and
## feathers.
const RAVEN_UP := Vector2(0, -44)
const RAVEN_ORBIT := Vector2(13, 4)
const RAVEN_TURN := 3.4
const RAVEN_FLAP := 9.0
const RAVEN_BACK := 0.3
const RAVEN_WAIT := 0.5
const RAVEN_GLOW := Color("5d68b8")
const RAVEN_SHEEN := Color("8fa2ff")
const RAVEN_DARK := Color("2a2a4e")
## ANUBIS' SCALES: the ankh's rise (s, px) from over her head, its gold; how long her HUD hearts are ringed.
const ANKH_SECS := 1.2
const ANKH_RISE := 16.0
const ANKH_FROM := 38.0
const ANKH_GOLD := Color("ffd94d")
const HEARTS_LIT := 0.6
## CHARON'S OBOL: the coin's flight to her pip (s) and its arc (px), from over her head.
const COIN_SECS := 0.7
const COIN_ARC := 34.0
const COIN_FROM := 22.0
const COIN_GLOW := 10.0
const COIN_TRAIL := 4
const COIN_TRAIL_GAP := 0.07
## HYDRA'S TOOTH: the fang's bone, its venom.
const FANG_BONE := Color("f2ead2")
const VENOM := Color("8bff9e")
const VENOM_DARK := Color("2f9e52")
## THE GOLDEN FLEECE: its gold, its column's life and width.
const FLEECE_GOLD := Color("ffd94d")
const FLEECE_PALE := Color("fff6c0")
const FLEECE_LIFE := 0.9
const FLEECE_WIDE := 1.6
## The pause screen's holdings: a row of icons in tier frames per seat (two seats a line), from HOLD_Y.
const HOLD_Y := 206.0
const HOLD_BOX := 18
const HOLD_STEP := 19
const HOLD_LINE := 20
const HOLD_GAP := 16.0
const HOLD_HEAD := "RELICS"
const HOLD_HEAD_UP := 10.0


## A plate naming a relic the first time it acts: whose, which, its age (it waits while one is up before it), and
## where it sits from her feet (its top-left; INF until placed).
class RvPlate:
	var slot := 0
	var relic := 0
	var age := 0.0
	var at := Vector2.ZERO # her feet as it came (if she goes)
	var spot := Vector2.INF


var arena: Arena
var over: Node2D
var plates: Array[RvPlate] = []
var ankhs: Array = [] # [slot, age]
var coins: Array = [] # [slot, screen point it leaves from, age]
var fangs: Array = [] # [pos, velocity, life left]
var _ravens := {} # slot -> {"ang", "at", "goal", "from", "t", "back"}
var _gazes := {} # slot -> s left
var _hearts := {} # slot -> s left
var _stone := {} # foe id -> true while it is stone (its dust puffs once)
var _ember_t := 0.0
var _tune_default: Tuning = null
## When each relic last acted and last ended (Loot.RELIC_* -> the arena's time of its last ACT, END) and how many foes
## burn: the autotest's stills key on them (look_up).
var acted := {}
var ended := {}
var burning := 0


## Builds the relics' looks into Arena `a` (its _ready, after the HUD node): this node over the room and `over` on the
## HUD. Returns the node.
static func attach(a: Arena) -> ArenaRelicView:
	var n := ArenaRelicView.new()
	n.arena = a
	a.root.add_child(n)
	if a.hud != null:
		n.over = Node2D.new()
		a.hud.add_child(n.over)
		n.over.draw.connect(n._draw_over)
	a.set_meta(META, n)
	return n


## The relics' looks of Arena `a`, null when none were attached (a test's bare Arena).
static func of(a: Arena) -> ArenaRelicView:
	if not a.has_meta(META):
		return null
	var n: Object = a.get_meta(META)
	return n as ArenaRelicView if is_instance_valid(n) else null


## World.EV_RELIC in Arena `a` (ArenaEvents), at `pos`.
static func on_event(a: Arena, ev: Array, pos: Vector2) -> void:
	var n := of(a)
	if n != null:
		n.take(int(ev[3]), ev[4], pos)


## [relic, tier] of each relic a wizard's view row holds (its `relics`, the snapshot's P_RELICS), by Loot.RELIC_*.
static func holdings(p: Dictionary) -> Array:
	var bits := int(p.get("relics", 0))
	var out: Array = []
	for r: int in range(Loot.RELIC_COUNT):
		var lv := WorldRelics.bits_level(bits, r)
		if lv > 0:
			out.append([r, lv - 1])
	return out


## The tint a foe's sprite takes from a relic: grey while it is stone, a flickering orange while it burns.
static func foe_tint(a: Arena, e: Dictionary) -> Color:
	var st := int(e.get("status", 0))
	if st & World.ST_STONE:
		return STONE_TINT
	if st & World.ST_BURNING:
		var k := 0.5 + 0.5 * sin(a.time * BURN_FLICKER + float(e.get("t", 0.0)) * 7.0)
		return Color.WHITE.lerp(BURN_TINT, 0.45 + 0.35 * k)
	return Color.WHITE


## Over a foe's sprite (`key` at `feet`): a stone foe's coat of grey and its cracks; a burning one's flicker of fire.
static func draw_coat(a: Arena, ci: CanvasItem, e: Dictionary, key: String, feet: Vector2) -> void:
	var st := int(e.get("status", 0))
	if st & (World.ST_STONE | World.ST_BURNING) == 0:
		return
	var flip := bool(e.get("flip", false))
	if st & World.ST_STONE:
		Sprites.draw_at(ci, key, feet, flip, true, Color(STONE_COAT, STONE_COAT_A))
		var t := int(e.get("type", 0))
		var top := float(SpritesEnemies.TOP[t]) if t >= 0 and t < SpritesEnemies.TOP.size() else 16.0
		var x := feet.x + (1.0 if flip else -1.0)
		var y0 := feet.y - top * 0.85
		var pts: Array[Vector2] = [Vector2(x, y0), Vector2(x + 2, y0 + top * 0.2), Vector2(x - 1, y0 + top * 0.38),
			Vector2(x + 1, y0 + top * 0.55)]
		for i: int in range(pts.size() - 1):
			Sprites.line(ci, pts[i], pts[i + 1], STONE_DARK)
		Sprites.rect(ci, Rect2((pts[1] + Vector2(1, 0)).floor(), Vector2.ONE), STONE_LIGHT)
		return
	var k := 0.5 + 0.5 * sin(a.time * BURN_FLICKER * 0.7 + float(e.get("t", 0.0)) * 5.0)
	Sprites.draw_at(ci, key, feet, flip, true, Color(FIRE, 0.14 + 0.2 * k))
	# a crown of flame on its head, three tongues flickering
	var t := int(e.get("type", 0))
	var head := feet.y - (float(SpritesEnemies.TOP[t]) if t >= 0 and t < SpritesEnemies.TOP.size() else 16.0)
	for i: int in range(3):
		var h := 2.0 + floorf(2.5 * (0.5 + 0.5 * sin(a.time * BURN_FLICKER + i * 2.1 + float(e.get("t", 0.0)) * 3.0)))
		var x := floorf(feet.x) - 2.0 + i * 2.0
		Sprites.rect(ci, Rect2(x, head - h + 1.0, 1, h), FIRE)
		Sprites.rect(ci, Rect2(x, head - 0.0, 1, 1), EMBER_HOT)


## The pause screen's holdings (ArenaResultsView._draw_pause): under RELICS each wizard who holds one, her seat's tag
## and a row of her relics' icons, each in a frame of its tier's colour; two seats a line, the lines centred under the
## menu.
static func draw_pause(a: Arena, ci: CanvasItem) -> void:
	var rows: Array = []
	for slot: int in range(4):
		if a.vp.has(slot) and not holdings(a.vp[slot]).is_empty():
			rows.append(slot)
	var lines := (rows.size() + 1) / 2
	if lines > 0 and a.time - a.pause_note_t >= a.PAUSE_NOTE_SECS: # its heading, where ONLY P1 CAN END THE RUN goes
		PixelFont.draw_centered(ci, HOLD_HEAD, 240, HOLD_Y - HOLD_HEAD_UP + (HOLD_LINE / 2.0 if lines == 1 else 0.0), 1,
			Occult.DIM, Occult.INK)
	for li: int in range(lines):
		var seats: Array = rows.slice(li * 2, li * 2 + 2)
		var w := 0.0
		for slot: int in seats:
			w += _hold_width(holdings(a.vp[slot]))
		w += HOLD_GAP * (seats.size() - 1)
		var x := floorf(240.0 - w / 2.0)
		var y := HOLD_Y + li * HOLD_LINE + (HOLD_LINE / 2.0 if lines == 1 else 0.0)
		for slot: int in seats:
			var held := holdings(a.vp[slot])
			PixelFont.draw(ci, "P%d" % (slot + 1), Vector2(x, y + 6), 1, G.player_color(slot).lerp(Color.WHITE, 0.25), Occult.INK)
			var ix := x + PixelFont.text_width("P0") + 3.0
			for h: Array in held:
				var box := Rect2(ix, y, HOLD_BOX, HOLD_BOX)
				ArenaReadingGlyphs.box(ci, box, a.RARITY_COLORS[int(h[1])], Color(Occult.INK, 0.92))
				RelicArt.draw_relic(ci, Loot.relic_index(int(h[0])), box.position + Vector2.ONE)
				ix += HOLD_STEP
			x += _hold_width(held) + HOLD_GAP


static func _hold_width(held: Array) -> float:
	return PixelFont.text_width("P0") + 3.0 + held.size() * HOLD_STEP - (HOLD_STEP - HOLD_BOX)


## The screen's banner band in the room (world px), while a banner is up or waiting; Rect2() otherwise.
static func banner_band(a: Arena) -> Rect2:
	if a.banner.t > 0.0 or not a._banner_queue.is_empty():
		return Rect2(BANNER_BAND.position + a.cam, BANNER_BAND.size)
	return Rect2()


# ================================================================ THE EVENTS ===

## One EV_RELIC: seat (+ FIRST) `a_code`, `b` the Vector3i(relic, ACT or END, detail), at `pos`.
func take(a_code: int, b: Variant, pos: Vector2) -> void:
	var v := Vector3i(b) if b is Vector3i else Vector3i.ZERO
	var slot := a_code % WorldRelics.FIRST
	var r := v.x
	var act := v.y == WorldRelics.ACT
	if act:
		acted[r] = arena.time
	else:
		ended[r] = arena.time
	if a_code >= WorldRelics.FIRST and r >= 0 and r < Loot.RELIC_COUNT:
		var pl := RvPlate.new()
		pl.slot = slot
		pl.relic = r
		pl.at = _feet(slot, pos)
		plates.append(pl)
	match r:
		Loot.RELIC_MJOLNIR:
			_bolt(pos, v.z, slot)
		Loot.RELIC_MEDUSA:
			if act:
				_gaze(slot, pos)
			else:
				_crack(pos)
		Loot.RELIC_COAL:
			arena.fx.flash(pos + Vector2(0, -6), 10.0, FIRE, 0.15)
			arena.fx.burst(pos + Vector2(0, -6), 8, 70.0, 0.4, 1.0, EMBER_HOT, EMBER, true, -40.0)
			Sfx.play("shoot_fire", -9.0, 1.35, 0.06)
		Loot.RELIC_RAVEN:
			if act:
				_dive(slot, pos)
			else:
				_strike(slot, pos, v.z >= 0)
		Loot.RELIC_ANUBIS:
			ankhs.append([slot, 0.0])
			_hearts[slot] = HEARTS_LIT
			arena.fx.flash(pos + Vector2(0, -ANKH_FROM), 14.0, ANKH_GOLD, 0.25)
			arena.fx.ring(pos, 2.0, 18.0, 0.4, ANKH_GOLD, 1.0)
			Sfx.play("heal", -3.0, 0.9)
			Sfx.play("bell_toll", -12.0, 1.5, 0.2)
		Loot.RELIC_OBOL:
			coins.append([slot, arena._on_screen(_feet(slot, pos) + Vector2(0, -COIN_FROM)), 0.0])
			arena.fx.flash(_feet(slot, pos) + Vector2(0, -COIN_FROM), 9.0, ANKH_GOLD, 0.2)
			Sfx.play("coin", -2.0, 0.75)
		Loot.RELIC_HYDRA:
			if act:
				_burst(pos, v.z)
			else:
				_fang_hit(pos)
		Loot.RELIC_FLEECE:
			arena.fx.pillars.append([pos + Vector2(0, 2), FLEECE_LIFE, FLEECE_LIFE, FLEECE_GOLD, FLEECE_WIDE])
			arena.fx.flash(pos + Vector2(0, -6), 18.0, FLEECE_PALE, 0.25)
			arena.fx.ring(pos + Vector2(0, 2), 2.0, 26.0, 0.5, FLEECE_GOLD, 2.0)
			arena.fx.sparkle(pos + Vector2(0, -8), FLEECE_GOLD, 16)
			arena.fx.text(pos + Vector2(0, -26), "GILDED CHEST", FLEECE_GOLD, 1.0, 1)
			Sfx.play("star", -2.0, 0.9)
			Sfx.play("powerup", -7.0, 1.2)


## MJOLNIR SHARD's bolt `k` of a strike at `pos` for seat `slot`: down from the screen's top under the HUD (bolt_path:
## beside her, never through her where she walks while it lasts), a flash, a ring, sparks and a scorch; the strike's
## first bolt thunders and shakes the room.
func _bolt(pos: Vector2, k: int, slot: int) -> void:
	var her := _feet(slot, pos)
	var q: Dictionary = arena.vp.get(slot, {})
	var path := bolt_path(pos + Vector2(0, -4), her, ((q.get("target", her) as Vector2) - her) * VIEW_SMOOTH * BOLT_LIFE)
	arena.fx.bolt(path, BOLT_GOLD, BOLT_LIFE, true)
	arena.fx.flash(pos + Vector2(0, -4), 20.0, BOLT_PALE, 0.2)
	arena.fx.flash(path[0], 8.0, BOLT_GOLD, 0.2)
	arena.fx.ring(pos + Vector2(0, 2), 2.0, 18.0, 0.3, BOLT_BLUE, 2.0)
	arena.fx.burst(pos + Vector2(0, -2), 8, 110.0, 0.35, 1.0, Color.WHITE, BOLT_GOLD, true, 60.0)
	arena._decal(pos + Vector2(0, 3), SCORCH, 5.0)
	if k == 0:
		Sfx.play("explode", -5.0, 0.5, 0.1)
		Sfx.play("zap", -3.0, 0.7, 0.05)
		arena._add_shake(2.0)
		if Save.settings.strobes():
			arena.screen_flash = Color(1.0, 1.0, 0.85, 0.22)
	else:
		Sfx.play("zap", -8.0, 0.8, 0.05)


## A bolt's three points from the screen's top under the HUD to `to`, a knee between: straight down over the foe unless
## that crosses her body (BOLT_CLEAR round it) standing at `her` or anywhere she walks while it lasts (`going`, px);
## then down beside her and in to the foe: from under her feet, on the side she walks from (standing: the foe's side),
## or, a foe beside her, from its own height on its side; the other side at the screen's edge.
func bolt_path(to: Vector2, her: Vector2, going := Vector2.ZERO) -> PackedVector2Array:
	var rng := arena._fx_rng
	var top := Vector2(clampf(to.x + rng.randf_range(-14.0, 14.0), arena.cam.x + 2.0, arena.cam.x + G.SCREEN.x - 2.0),
		arena.cam.y + G.HUD_H)
	var mid := top.lerp(to, 0.55) + Vector2(rng.randf_range(-10.0, 10.0), 0.0)
	var body := ArenaReadingFx.body_rect(her).grow(BOLT_CLEAR)
	body = body.merge(Rect2(body.position + going, body.size))
	if _crosses(top, mid, body) or _crosses(mid, to, body):
		var under := to.y > body.end.y
		var side := 1.0 if to.x >= her.x else -1.0
		if under and absf(going.x) >= 1.0:
			side = -signf(going.x)
		var x := (body.end.x if side > 0.0 else body.position.x) + side * BOLT_CLEAR * 2.0
		if x < arena.cam.x + BOLT_CLEAR or x > arena.cam.x + G.SCREEN.x - BOLT_CLEAR:
			side = -side
			x = (body.end.x if side > 0.0 else body.position.x) + side * BOLT_CLEAR * 2.0
		top.x = x + side * rng.randf_range(0.0, BOLT_CLEAR)
		mid = Vector2(x, body.end.y if under else to.y)
	return PackedVector2Array([top, mid, to])


## Whether the segment `from` to `to` runs through `box` (BOLT_SAMPLES points along it).
static func _crosses(from: Vector2, to: Vector2, box: Rect2) -> bool:
	for i: int in range(BOLT_SAMPLES + 1):
		if box.has_point(from.lerp(to, float(i) / BOLT_SAMPLES)):
			return true
	return false


## MEDUSA'S GAZE from seat `slot` at `pos`: her eyes flash over her, a ring runs out to the gaze's reach, a hiss.
func _gaze(slot: int, pos: Vector2) -> void:
	_gazes[slot] = GAZE_SECS
	var reach := _tune().relic_medusa_r
	arena.fx.ring(pos, 6.0, reach, 0.45, GAZE_GREEN, 2.0)
	arena.fx.ring(pos, 4.0, reach * 0.75, 0.6, STONE_LIGHT, 1.0)
	arena.fx.flash(pos + Vector2(0, -EYES_UP), 9.0, EYE_RED, 0.3)
	Sfx.play("whisper", -1.0, 1.5)
	Sfx.play("rune_bad", -7.0, 0.7)


## A stone foe waking at `pos`: its stone cracks off in shards.
func _crack(pos: Vector2) -> void:
	arena.fx.burst(pos + Vector2(0, -6), 10, 80.0, 0.45, 2.0, STONE_LIGHT, STONE_DARK, false, 220.0)
	arena.fx.flash(pos + Vector2(0, -6), 8.0, STONE_LIGHT, 0.12)
	Sfx.play("hit_4", -6.0, 0.55, 0.05)


## HUGINN'S FEATHER: seat `slot`'s raven leaves its circle for the foe at `pos`.
func _dive(slot: int, pos: Vector2) -> void:
	var rv := _raven(slot)
	rv.from = rv.at
	rv.goal = pos + Vector2(0, -6)
	rv.t = 0.0
	rv.back = false
	Sfx.play("arrow", -7.0, 0.75, 0.05)


## The raven's dive ends at `pos`: feathers and a strike when it hit (`hit`), then it flies back.
func _strike(slot: int, pos: Vector2, hit: bool) -> void:
	var rv := _raven(slot)
	if hit:
		var rng := arena._fx_rng
		for i: int in range(6):
			var ang := rng.randf() * TAU
			arena.fx.spawn(pos + Vector2(rng.randf_range(-3.0, 3.0), -6.0 + rng.randf_range(-3.0, 3.0)),
				Vector2.from_angle(ang) * rng.randf_range(20.0, 55.0), rng.randf_range(0.5, 0.8), 1.0,
				RAVEN_SHEEN if i % 2 == 0 else RAVEN_GLOW, RAVEN_DARK, false, 2.0, 30.0)
		arena.fx.hit_spark(pos + Vector2(0, -6), RAVEN_SHEEN)
		Sfx.play("hit_2", -6.0, 1.25, 0.05)
	rv.from = rv.at
	rv.goal = Vector2.INF
	rv.t = 0.0
	rv.back = true


## HYDRA'S TOOTH: the foe at `pos` bursts; `detail` is the fangs + FANG_STEP x the burst's turn (WorldRelics.fang_angle).
func _burst(pos: Vector2, detail: int) -> void:
	var n := maxi(1, detail % WorldRelics.FANG_STEP)
	var turn := detail / WorldRelics.FANG_STEP
	var t := _tune()
	for k: int in range(n):
		fangs.append([pos + Vector2(0, -4), Vector2.from_angle(WorldRelics.fang_angle(turn, k, n)) * t.relic_hydra_speed,
			t.relic_hydra_life])
	arena.fx.burst(pos + Vector2(0, -4), 12, 70.0, 0.4, 1.0, VENOM, VENOM_DARK, true, 80.0)
	arena.fx.flash(pos + Vector2(0, -4), 12.0, VENOM, 0.18)
	arena.fx.ring(pos + Vector2(0, -2), 2.0, 16.0, 0.3, VENOM, 1.0)
	Sfx.play("slime", -5.0, 1.5, 0.05)
	Sfx.play("arrow", -10.0, 1.5, 0.05)


## A fang strikes at `pos`: the fang nearest it is gone, a spark of venom.
func _fang_hit(pos: Vector2) -> void:
	var best := -1
	var bd := INF
	for i: int in range(fangs.size()):
		var d := (fangs[i][0] as Vector2).distance_to(pos)
		if d < bd:
			bd = d
			best = i
	if best >= 0 and bd < 40.0:
		fangs.remove_at(best)
	arena.fx.hit_spark(pos, VENOM)
	Sfx.play("hit_3", -8.0, 1.4, 0.05)


# ================================================================== THE STEP ===

func _process(delta: float) -> void:
	step(delta)


## Ages every look by `dt` s of the arena: the plates (one a wizard at a time), the ravens, the coins (a nova pip lights
## as one lands), the fangs, the ankhs, the stone's dust and the embers; keeps the floating words off the plate; then
## asks both layers to redraw.
func step(dt: float) -> void:
	var up := {}
	var keep: Array[RvPlate] = []
	for pl: RvPlate in plates:
		if up.has(pl.slot):
			keep.append(pl)
			continue
		up[pl.slot] = true
		pl.age += dt
		if pl.age < PLATE_LIFE:
			keep.append(pl)
	plates = keep
	_step_ravens(dt)
	var still: Array = []
	for c: Array in coins:
		c[2] = float(c[2]) + dt
		if float(c[2]) >= COIN_SECS:
			ArenaDrawArcana.tower_flash[int(c[0])] = arena.time
			Sfx.play("charge", -5.0, 1.35, 0.05)
		else:
			still.append(c)
	coins = still
	still = []
	for f: Array in fangs:
		f[2] = float(f[2]) - dt
		f[0] = (f[0] as Vector2) + (f[1] as Vector2) * dt
		if float(f[2]) > 0.0:
			still.append(f)
			if arena._fx_rng.randf() < 0.3:
				arena.fx.spawn(f[0], Vector2(0, 10), 0.3, 1.0, VENOM, VENOM_DARK, true, 1.0, 60.0)
	fangs = still
	still = []
	for k: Array in ankhs:
		k[1] = float(k[1]) + dt
		if float(k[1]) < ANKH_SECS:
			still.append(k)
	ankhs = still
	for d: Dictionary in [_gazes, _hearts]:
		for s: Variant in d.keys():
			d[s] = float(d[s]) - dt
			if float(d[s]) <= 0.0:
				d.erase(s)
	_step_foes(dt)
	if arena.fx != null:
		for pl: RvPlate in plates:
			if plate_shown(pl):
				var box := plate_rect(pl)
				arena.fx.keep_clear.append(box)
				_lift_words(box)
	queue_redraw()
	if over != null:
		over.queue_redraw()


## Lifts the floating words already up that cross plate box `box` to just over it, TEXT_GAP clear (Fx.keep_clear only
## places words as they come).
func _lift_words(box: Rect2) -> void:
	var top := box.position.y - Fx.TEXT_GAP
	for t: Array in arena.fx.texts:
		var at: Vector2 = t[0]
		var r := Fx.word_rect(at, String(t[1]), int(t[5]))
		if r.intersects(box.grow(Fx.TEXT_GAP)):
			t[0] = Vector2(at.x, at.y - ceilf(r.end.y - top))


## The foes' looks no event carries: a foe turning to stone puffs grey dust once and holds its frame; a burning foe
## sheds an ember every EMBER_EVERY s.
func _step_foes(dt: float) -> void:
	_ember_t -= dt
	var embers := _ember_t <= 0.0
	if embers:
		_ember_t += EMBER_EVERY
		_ember_t = maxf(_ember_t, 0.0)
	var lit := 0
	var stone := {}
	burning = 0
	for id: Variant in arena.ve:
		var e: Dictionary = arena.ve[id]
		var st := int(e.get("status", 0))
		if st & (World.ST_STONE | World.ST_BURNING) == 0:
			continue
		var t := int(e.get("type", 0))
		var top := float(SpritesEnemies.TOP[t]) if t >= 0 and t < SpritesEnemies.TOP.size() else 16.0
		var pos: Vector2 = e.pos
		if st & World.ST_STONE:
			stone[id] = true
			if not _stone.has(id):
				arena.fx.burst(pos + Vector2(0, -top * 0.5), 4, 35.0, 0.3, 1.0, STONE_COAT, STONE_DARK, false, -20.0)
			if Bestiary.flags(t) & Bestiary.F_BOSS == 0:
				e.t = float(e.get("t", 0.0)) - dt # its walk holds still (the arena's step moved it on)
			continue
		burning += 1
		if embers and lit < EMBERS_MOST:
			lit += 1
			var rng := arena._fx_rng
			arena.fx.spawn(pos + Vector2(rng.randf_range(-4.0, 4.0), -rng.randf_range(2.0, top)),
				Vector2(rng.randf_range(-8.0, 8.0), -rng.randf_range(20.0, 45.0)), rng.randf_range(0.45, 0.8), 1.0, EMBER_HOT,
				EMBER, true, 1.0, -10.0)
	_stone = stone


## Every raven: over each wizard who holds the feather it circles; a dive flies to its foe in the World's flight time,
## and back to her after its strike (or after RAVEN_WAIT when no strike came).
func _step_ravens(dt: float) -> void:
	var flight := maxf(_tune().relic_raven_flight, 0.01)
	for slot: int in range(4):
		var holds := arena.vp.has(slot) and WorldRelics.bits_level(int(arena.vp[slot].get("relics", 0)), Loot.RELIC_RAVEN) > 0
		if not holds:
			_ravens.erase(slot)
			continue
		var rv := _raven(slot)
		rv.ang = fposmod(float(rv.ang) + dt * RAVEN_TURN, TAU)
		var ring := _circle(slot, float(rv.ang))
		rv.t = float(rv.t) + dt
		if rv.goal != Vector2.INF:
			var k := clampf(float(rv.t) / flight, 0.0, 1.0)
			var was: Vector2 = rv.at
			rv.at = (rv.from as Vector2).lerp(rv.goal, k * k)
			if k < 1.0: # a trail of dark feathers behind the dive
				arena.fx.spawn(was.lerp(rv.at, 0.5), Vector2(arena._fx_rng.randf_range(-12.0, 12.0), 8.0), 0.35, 1.0,
					RAVEN_SHEEN, RAVEN_DARK, false, 2.0, 20.0)
			if float(rv.t) > flight + RAVEN_WAIT:
				rv.from = rv.at
				rv.goal = Vector2.INF
				rv.t = 0.0
				rv.back = true
		elif rv.back:
			var k := clampf(float(rv.t) / RAVEN_BACK, 0.0, 1.0)
			rv.at = (rv.from as Vector2).lerp(ring, 1.0 - (1.0 - k) * (1.0 - k))
			if k >= 1.0:
				rv.back = false
		else:
			rv.at = ring


## Seat `slot`'s raven (made circling over her when it is not yet).
func _raven(slot: int) -> Dictionary:
	if not _ravens.has(slot):
		var ang := slot * TAU / 4.0
		_ravens[slot] = {"ang": ang, "at": _circle(slot, ang), "goal": Vector2.INF, "from": Vector2.ZERO, "t": 0.0,
			"back": false}
	return _ravens[slot]


## Where on its circle over seat `slot` a raven at angle `ang` is.
func _circle(slot: int, ang: float) -> Vector2:
	return _feet(slot, Vector2.ZERO) + RAVEN_UP + Vector2(cos(ang) * RAVEN_ORBIT.x, sin(ang) * RAVEN_ORBIT.y)


## Where seat `slot`'s raven is, Vector2.INF when she has none.
func raven_at(slot: int) -> Vector2:
	return _ravens[slot].at if _ravens.has(slot) else Vector2.INF


## Where seat `slot`'s raven is diving to, Vector2.INF while it circles (or flies back).
func raven_goal(slot: int) -> Vector2:
	if not _ravens.has(slot) or (_ravens[slot].goal as Vector2) == Vector2.INF:
		return Vector2.INF
	return (_ravens[slot].goal as Vector2) - Vector2(0, -6)


## Seconds seat `slot`'s eyes still burn after her gaze (0: none).
func gaze_left(slot: int) -> float:
	return float(_gazes.get(slot, 0.0))


# ================================================================= THE PLATE ===

## The relic's name a plate shows.
func plate_words(pl: RvPlate) -> String:
	return Loot.item_name(Loot.relic_index(pl.relic))


## True for the plate being shown (each wizard's first; the rest wait their turn).
func plate_shown(pl: RvPlate) -> bool:
	for o: RvPlate in plates:
		if o.slot == pl.slot:
			return o == pl
	return false


## A plate's size, px: the icon's frame over its name at PLATE_SCALE (the Readings' tag_size).
func plate_size(pl: RvPlate) -> Vector2:
	var words := Vector2(PixelFont.text_width(plate_words(pl), PLATE_SCALE) + 2.0 * PLATE_SCALE,
		(PixelFont.H + 2.0) * PLATE_SCALE)
	return Vector2(maxf(words.x, ICON_BOX), words.y + ICON_BOX + PLATE_GAP)


## Plate `pl`'s box in the room as it is drawn now: where it sat while that is still clear, else the clear spot nearest
## over her head of those over her, under her, aside of her (and, with a banner up, the same past the band), so it
## never covers a wizard's body (hers too) or the banner and stays on the screen under the HUD; with no spot clear, the
## one that covers least.
func plate_rect(pl: RvPlate) -> Rect2:
	var size := plate_size(pl)
	var feet := _feet(pl.slot, pl.at)
	if pl.spot != Vector2.INF:
		var kept := _on_screen_rect(Rect2(feet + pl.spot, size))
		if _covers(kept) == 0.0:
			return kept
	var head := feet + Vector2(0, -ArenaReadingFx.BODY_UP * 0.5)
	var best := Rect2()
	var best_cover := INF
	var best_d := INF
	for r: Rect2 in _plate_spots(feet, size):
		var c := _covers(r)
		var d := r.get_center().distance_to(head)
		if c < best_cover or (c == best_cover and d < best_d):
			best = r
			best_cover = c
			best_d = d
	pl.spot = best.position - feet
	return best


## The spots a plate of `size` may take round feet `feet`, on the screen: over her head (PLATE_HEAD clear of it), under
## her feet, either side of her (each centred, then aside); with a banner up each also moved past the band, over it and
## under it.
func _plate_spots(feet: Vector2, size: Vector2) -> Array[Rect2]:
	var up := feet.y - ArenaReadingFx.BODY_UP - PLATE_HEAD - size.y
	var down := feet.y + ArenaReadingFx.BODY_DOWN + PLATE_CLEAR
	var mid := feet.y - ArenaReadingFx.BODY_UP + (ArenaReadingFx.BODY_UP + ArenaReadingFx.BODY_DOWN - size.y) / 2.0
	var side := size.x / 2.0 + ArenaReadingFx.BODY_HALF + PLATE_CLEAR
	var base: Array[Rect2] = []
	for y: float in [up, down]:
		for dx: float in [0.0, side, -side]:
			base.append(Rect2(feet.x + dx - size.x / 2.0, y, size.x, size.y))
	for dx: float in [side, -side]:
		base.append(Rect2(feet.x + dx - size.x / 2.0, mid, size.x, size.y))
	var band := banner_band(arena)
	var out: Array[Rect2] = []
	for r: Rect2 in base:
		out.append(_on_screen_rect(r))
	if band.has_area():
		for r: Rect2 in base:
			out.append(_on_screen_rect(Rect2(r.position.x, band.position.y - PLATE_CLEAR - size.y, size.x, size.y)))
			out.append(_on_screen_rect(Rect2(r.position.x, band.end.y + PLATE_CLEAR, size.x, size.y)))
	return out


## `r` moved onto the screen: between its sides, under the HUD, over the bottom bar (world px, whole).
func _on_screen_rect(r: Rect2) -> Rect2:
	var cam := arena.cam
	var x := clampf(r.position.x, cam.x + 1.0, cam.x + G.SCREEN.x - 1.0 - r.size.x)
	var y := clampf(r.position.y, cam.y + G.HUD_H + 1.0, cam.y + ArenaReadingFx._pill_top(arena) - 1.0 - r.size.y)
	return Rect2(Vector2(x, y).floor(), r.size)


## How much of `r` covers what a plate keeps off: every wizard's body (PLATE_CLEAR round it), the banner's band and a
## chest's reel over her (the relic it lands on may act at once), px².
func _covers(r: Rect2) -> float:
	var c := 0.0
	for q: Dictionary in arena.vp.values():
		if bool(q.get("alive", false)) or bool(q.get("down", false)):
			c += r.intersection(ArenaReadingFx.body_rect(q.pos).grow(PLATE_CLEAR)).get_area()
	var band := banner_band(arena)
	if band.has_area():
		c += r.intersection(band).get_area()
	for rv: Dictionary in arena._reveals:
		c += r.intersection(reel_box(rv).grow(PLATE_CLEAR)).get_area()
	return c


## Chest reel `rv`'s box in the room (ArenaFateView._draw_reveals), as wide as it is while it spins, px.
func reel_box(rv: Dictionary) -> Rect2:
	var size := Vector2(ArenaFateView._widest_item_name() + ArenaFateView.REVEAL_PAD * 2.0 + ArenaFateView.LOOT_ICON + 3.0,
		ArenaFateView.REVEAL_H)
	return Rect2(ArenaFateView._reveal_at(arena, rv) + arena.cam - size / 2.0, size)


## Where seat `slot` stands, `fallback` when she is not in the view.
func _feet(slot: int, fallback: Vector2) -> Vector2:
	return arena.vp[slot].pos if arena.vp.has(slot) else fallback


func _tune() -> Tuning:
	if arena.world != null:
		return arena.world.tune
	if _tune_default == null:
		_tune_default = Tuning.new()
	return _tune_default


# ================================================================== THE DRAW ===

func _draw() -> void:
	for slot: Variant in _ravens:
		var rv: Dictionary = _ravens[slot]
		var at: Vector2 = rv.at
		var diving: bool = rv.goal != Vector2.INF
		Sprites.glow(self, at, 9.0, Color(RAVEN_SHEEN, 0.3))
		Sprites.glow(self, at, 5.0, Color(RAVEN_GLOW, 0.45))
		var frame := "raven_down" if diving or int(arena.time * RAVEN_FLAP + int(slot)) % 2 == 1 else "raven_up"
		RelicArt.draw_sprite(self, frame, at)
	for f: Array in fangs:
		var p: Vector2 = f[0]
		var dir := (f[1] as Vector2).normalized()
		var side := dir.orthogonal().round()
		Sprites.glow(self, p, 7.0, Color(VENOM, 0.45))
		Sprites.line(self, p - dir * 10.0, p - dir * 4.0, VENOM_DARK)
		Sprites.line(self, p - dir * 4.0, p - dir * 1.0, VENOM)
		Sprites.line(self, p - dir * 1.0, p + dir * 4.0, FANG_BONE) # a fang 2 px thick, its tip white
		Sprites.line(self, p - dir * 1.0 + side, p + dir * 2.0 + side, FANG_BONE)
		Sprites.rect(self, Rect2((p + dir * 4.0).floor(), Vector2.ONE), Color.WHITE)
	for slot: Variant in _gazes:
		if arena.vp.has(slot):
			var k := float(_gazes[slot]) / GAZE_SECS
			var eye: Vector2 = (arena.vp[slot].pos as Vector2) + Vector2(0, -EYES_UP)
			Sprites.glow(self, eye, 8.0, Color(EYE_RED, 0.45 * k))
			for dx: float in [-3.0, 2.0]:
				Sprites.rect(self, Rect2((eye + Vector2(dx, 0)).floor(), Vector2(2, 1)), Color(EYE_RED.lerp(Color.WHITE, 0.3 * k), k))
	for k: Array in ankhs:
		var slot := int(k[0])
		if not arena.vp.has(slot):
			continue
		var u := float(k[1]) / ANKH_SECS
		var alpha := clampf((1.0 - u) / 0.35, 0.0, 1.0)
		var at: Vector2 = (arena.vp[slot].pos as Vector2) + Vector2(0, -ANKH_FROM - ANKH_RISE * (1.0 - (1.0 - u) * (1.0 - u)))
		Sprites.glow(self, at, 10.0, Color(ANKH_GOLD, 0.35 * alpha))
		RelicArt.draw_sprite(self, "ankh", at, Color(1, 1, 1, alpha))
	for pl: RvPlate in plates:
		if plate_shown(pl):
			_draw_plate(pl)


## A plate: its icon in a frame of her tier's colour (white for its first moment), its name under it at PLATE_SCALE in
## the arena's pop, fading for its last PLATE_FADE s.
func _draw_plate(pl: RvPlate) -> void:
	var r := plate_rect(pl)
	var alpha := clampf((PLATE_LIFE - pl.age) / PLATE_FADE, 0.0, 1.0)
	var lv := WorldRelics.bits_level(int((arena.vp.get(pl.slot, {}) as Dictionary).get("relics", 0)), pl.relic)
	var col: Color = arena.RARITY_COLORS[clampi(lv - 1, Loot.COMMON, Loot.ULTRA)]
	var mid := r.position.x + floorf(r.size.x / 2.0)
	var box := Rect2(Vector2(mid - ICON_BOX / 2.0, r.position.y), Vector2(ICON_BOX, ICON_BOX))
	draw_rect(box.grow(1.0), Color(Occult.INK, alpha))
	ArenaReadingGlyphs.box(self, box, Color(col, alpha), Color(Occult.INK, 0.92 * alpha))
	RelicArt.draw_relic(self, Loot.relic_index(pl.relic), box.position + Vector2(2, 2), alpha)
	if pl.age < ICON_FLASH:
		draw_rect(box, Color(1, 1, 1, 0.85 * (1.0 - pl.age / ICON_FLASH)))
	ArenaReadingGlyphs.pop_words(self, plate_words(pl), mid, r.position.y + ICON_BOX + PLATE_GAP, PLATE_SCALE,
		Color(col.lerp(Color.WHITE, 0.35), alpha), pl.age, ArenaEvents.POP_LIFE)


## The HUD's part (screen px): the OBOL's coins flipping on their arc to her newest nova pip, ANUBIS' gold round her
## hearts.
func _draw_over() -> void:
	if arena.paused or arena.game_over:
		return
	for c: Array in coins:
		var slot := int(c[0])
		var k := clampf(float(c[2]) / COIN_SECS, 0.0, 1.0)
		var to := _pip_at(slot)
		var at := _coin_at(c[1] as Vector2, to, k)
		for j: int in range(1, COIN_TRAIL + 1): # a trail of gold sparks behind it
			var kj := k - COIN_TRAIL_GAP * j
			if kj > 0.0:
				var dot := _coin_at(c[1] as Vector2, to, kj).floor()
				over.draw_rect(Rect2(dot, Vector2(2, 2) if j < 3 else Vector2(1, 1)), Color(FLEECE_PALE, 0.9 - 0.2 * j))
		var frame := "coin" if int(float(c[2]) * 16.0) % 4 == 0 else "coin_%d" % (int(float(c[2]) * 16.0) % 4)
		Sprites.glow(over, at, COIN_GLOW, Color(ANKH_GOLD, 0.55))
		Sprites.draw_mid_r(over, Sprites.region(frame), at)
	for slot: Variant in _hearts:
		var k := float(_hearts[slot]) / HEARTS_LIT
		var g := floorf(2.0 * k)
		var x := float(ArenaHud.PANEL_X[int(slot)] + ArenaHud.PANEL_PAD)
		over.draw_rect(Rect2(x - 2 - g, 9 - g, 38 + 2 * g, 7 + 2 * g), Color(ANKH_GOLD, 0.9 * k), false, 1.0)


## Where a coin from `from` to `to` (screen px) is `k` of its way: on an arc COIN_ARC px high, quickening.
static func _coin_at(from: Vector2, to: Vector2, k: float) -> Vector2:
	return from.lerp(to, k * k) + Vector2(0, -sin(k * PI) * COIN_ARC)


## Seat `slot`'s newest nova pip on the HUD (ArenaHud.vitals), screen px.
func _pip_at(slot: int) -> Vector2:
	var b := clampi(mini(int((arena.vp.get(slot, {}) as Dictionary).get("bombs", 1)), 4) - 1, 0, 3)
	return Vector2(ArenaHud.PANEL_X[clampi(slot, 0, 3)] + ArenaHud.PANEL_PAD + 75 + b * 7, 13)


## True while relic `r`'s look is at its height with no plate up (the autotest's --relic stills key on it): a bolt just
## struck; a gaze's ring out with a foe turned to stone; three foes burning; the raven's strike; the ankh half risen;
## the coin on its way; the fangs flying; the gilded chest's column.
func look_up(r: int) -> bool:
	if not plates.is_empty() or not acted.has(r):
		return false
	var since := arena.time - float(acted[r])
	match r:
		Loot.RELIC_MJOLNIR: # a frame after it struck: the shot is the frame last drawn
			return since >= 0.02 and since <= 0.12
		Loot.RELIC_MEDUSA:
			return since >= 0.25 and since <= 0.5 and not _stone.is_empty()
		Loot.RELIC_COAL:
			return burning >= 3
		Loot.RELIC_RAVEN:
			return ended.has(r) and arena.time - float(ended[r]) >= 0.02 and arena.time - float(ended[r]) <= 0.1
		Loot.RELIC_ANUBIS:
			return since >= 0.35 and since <= 0.6
		Loot.RELIC_OBOL:
			return since >= 0.3 and since <= 0.5
		Loot.RELIC_HYDRA:
			return since >= 0.08 and since <= 0.2
		Loot.RELIC_FLEECE:
			return since >= 0.3 and since <= 0.6
	return false
