class_name ArenaDrawEnemies
extends RefCounted
## Arena: enemy glows, the enemies and their bars, and the hex a foe wears (World.ST_HEXED).
## Static helpers: `a` is the Arena that owns the state.

## The hex's look (WorldCastHex): the violets of its card (TarotArt "p" and "v"), EVIL EYE's hotter one, and the eye a
## hexed foe wears over its head, one row of pixels a string (O the violet rim, D the deep violet, W the white, K the
## pupil, R the hot violet): HEX's is its card's, a violet eye with a white slit; EVIL EYE's is wider, open, with a hot
## iris and its card's rays.
## A busy screen gives every foe a dark edge, 1 px (EnemyView.draw_edge): its colour, its strongest alpha, and the
## share of light (LightBudget.busy) at which it is strongest. `_edge` is this frame's strength, 0 on a calm screen.
const EDGE_COLOR := Color(0.03, 0.01, 0.08)
const EDGE_ALPHA := 0.9
const EDGE_FLOOR := 0.35
## A hit flash is the foe's own picture with its white silhouette laid over it: FLASH_CALM of white on a calm screen
## (a lone hit is seen at a glance), FLASH_BUSY on the busiest one (most foes are being hit: they keep their faces).
const FLASH_CALM := 0.6
const FLASH_BUSY := 0.3
static var _edge := 0.0
## The boss is drawn once more, part clear, on the wizards' layer (over the additive magic: `draw_boss_again`), so a
## burst of light over her does not hide her. BOSS_AGAIN is its alpha. `_boss_again` holds [enemy, key, feet, mod,
## flash, has_still] of this frame's boss, empty when none.
const BOSS_AGAIN := 0.55
static var _boss_again: Array = []
## At most this many plain foes a frame wear the edge (bosses and elites always do): four more draws each.
const EDGE_MAX := 40
static var _edges_left := 0
const HEX_VIOLET := Color("b07bff")
const HEX_DEEP := Color("6a3cd6")
const HEX_PALE := Color("f1e6ff")
const HEX_INK := Color("1a0f24")
const HEX_HOT := Color("ff5ce1")
## A hexed foe's body pulses towards this tint.
const HEX_TINT := Color(1.25, 0.8, 1.35)
## How high over its feet a curse lands on a foe's body, px (ArenaEvents, EV_HEX).
const HEX_BODY := 5.0
const HEX_EYE: Array[String] = [
	"..OOOOO..",
	".ODDWDDO.",
	"ODDDWDDDO",
	".ODDWDDO.",
	"..OOOOO..",
]
const HEX_EYE_SHUT: Array[String] = [
	".........",
	".........",
	"OOOOOOOOO",
	".ODDDDDO.",
	"..OOOOO..",
]
const EVIL_EYE: Array[String] = [
	"..R..R..R..",
	"...R.R.R...",
	"...OOOOO...",
	".OOWWRWWOO.",
	"OWWRRKRRWWO",
	".OOWWRWWOO.",
	"...OOOOO...",
]
const EVIL_EYE_SHUT: Array[String] = [
	"..R..R..R..",
	"...R.R.R...",
	"...........",
	"...........",
	"OOOOOOOOOOO",
	".OODDDDDOO.",
	"...OOOOO...",
]
## The foe a hex lands on stands this near the event's spot in the snapshot of its tick, px (_note_hex).
const HEX_MATCH := 12.0
## A hexed foe's eye blinks shut for HEX_BLINK s every HEX_BLINK_EVERY s, and flickers out in its last HEX_FADE s.
const HEX_BLINK := 0.12
const HEX_BLINK_EVERY := 2.6
const HEX_FADE := 0.8

## The living wizards and every enemy on the entities layer, in one pass over the crowd so the sprites batch together:
## first what lies under them, the shadows (each body's, and the kinds that fly theirs set down the floor from the
## sprite, which stays on the body that spells hit; one colour, so their order does not show), then the halo of each
## elite and of the Lich, then the ring of motes that turns under each hexed foe; then the enemies back to front.
## The wizards themselves stand on their own layer, over the crowd and out of the room's dark (`_draw_wizards`).
static func _draw_crowd(a: Arena, ci: CanvasItem) -> void:
	# How busy the screen's light is (the budget's lowest share, from the bolts, flashes, sparks and shots): a busy
	# screen gives each foe a dark edge so it stands off the magic. 0 on a calm one: the picture is today's.
	_edge = LightBudget.busy(minf(a.fx.light_share, LightBudget.share(float(a.vs.size()), ArenaDrawFx.SHOT_KNEE,
		ArenaDrawFx.SHOT_FLOOR)), EDGE_FLOOR)
	_edges_left = EDGE_MAX
	_boss_again = []
	# Back to front: by their feet's y, a Vector2(y, n) a body (n its place in `bodies`). The sort compares y alone, as
	# it always has, so bodies on the same y (pressed on a wall) keep the order they always had. `wiz`: where the
	# living wizards stand, for the enemies' facing.
	var bodies: Array[Dictionary] = []
	var order: Array[Vector2] = []
	var wiz := PackedVector2Array()
	var halos: Array[Dictionary] = []
	var hexed: Array[Dictionary] = []
	for p: Dictionary in a.vp.values():
		if p.alive:
			var at: Vector2 = p.pos
			order.append(Vector2(at.y, bodies.size()))
			bodies.append(p)
			wiz.append(at)
			ArenaDrawWorld._shadow(a, ci, at, 12)
	var first_enemy := bodies.size()
	for e: Dictionary in a.ve.values():
		var at: Vector2 = e.pos
		order.append(Vector2(at.y, bodies.size()))
		bodies.append(e)
		var t: int = e.type
		var sw: int = EnemyView.SHADOW[t]
		if sw > 0 and t != World.BAT and not (t == World.GARGOYLE and e.state == 1):
			ArenaDrawWorld._shadow(a, ci, at, sw)
		if int(e.get("status", 0)) & World.ST_HEXED:
			hexed.append(e)
		elif e.has("hex_at"):
			e.erase("hex_at") # its hex is gone: the next one is timed from its own throw or jump
		match t:
			World.BAT:
				ArenaDrawWorld._shadow(a, ci, at + Vector2(0, 6), 8)
			World.TOME:
				ArenaDrawWorld._shadow(a, ci, at + Vector2(0, 5), 10)
			World.GARGOYLE:
				if e.state == 1:
					ArenaDrawWorld._shadow(a, ci, at + Vector2(0, 6), 14)
			World.LICH:
				halos.append(e)
			Bestiary.CHANDELIER, Bestiary.GHOSTWRITER:
				ArenaDrawBoss.shadow(a, ci, e)
		if e.elite:
			halos.append(e)
	for e: Dictionary in halos:
		if e.type == World.LICH:
			var glow := Color(1, 1, 1, 0.75 + 0.25 * sin(a.time * 4.0))
			Sprites.draw_at(ci, "archlich_halo" if e.final else "lich_halo", e.pos + Vector2(0, 9), false, false, glow)
			if e.final and int(e.get("status", 0)) & World.STATUS_TURN:
				ArchTurnView.draw_ring(ci, e.pos + Vector2(0, -6), a.time, ArenaDrawBoss.BONE) # her turn: warded
		else:
			Sprites.draw_at(ci, "elite_halo", e.pos + Vector2(0, 6), false, false, Color(1, 1, 1, 0.7 + 0.3 * sin(a.time * 6.0 + e.t)))
	for e: Dictionary in hexed:
		_draw_hex_ring(a, ci, e, false)
	order.sort_custom(func(u: Vector2, v: Vector2) -> bool: return u.x < v.x)
	for k: Vector2 in order:
		var n := int(k.y)
		if n >= first_enemy:
			_draw_enemy(a, ci, bodies[n], wiz)


## The hex's ring round a hexed foe's feet: motes that turn round it on the floor (EVIL EYE's more, hotter, faster).
## The far half here, under the sprite and the room's dark; the near half (`front`) over both, with the eye.
static func _draw_hex_ring(a: Arena, ci: CanvasItem, e: Dictionary, front: bool) -> void:
	var evil: bool = e.get("hex_evil", false)
	var rx := maxf(8.0, float(a.ENEMY_SHADOW[int(e.type)])) * 0.5 + 3.0
	var n := 8 if evil else 6
	var col := HEX_HOT if evil else HEX_VIOLET
	var spin := a.time * (2.4 if evil else 1.6) + float(e.t)
	for k: int in range(n):
		var ang := spin + k * TAU / n
		if (sin(ang) > 0.0) != front:
			continue
		var at: Vector2 = ((e.pos as Vector2) + Vector2(cos(ang) * rx, sin(ang) * rx * 0.4 + 1.0)).floor()
		Sprites.rect(ci, Rect2(at, Vector2(2, 1)), Color(col, 0.95 if front else 0.6))


## One enemy: the frame its type and state call for (see `SpritesEnemies`), anchored bottom centre on its feet. `wiz`:
## where the living wizards stand (it faces the nearest).
static func _draw_enemy(a: Arena, ci: CanvasItem, e: Dictionary, wiz: PackedVector2Array) -> void:
	var t: int = e.type
	var st: int = e.state
	# A snapshot carries the state but not its age, so the view times each state: hops, wind-ups and wakes read it.
	if e.get("st", -1) != st:
		e.st = st
		e.st_t = a.time
	var since: float = a.time - float(e.st_t)
	var cyc: Array = EnemyView.KEYS[t]
	var fi := int(e.t * EnemyView.ANIM[t]) % cyc.size()
	var key: String = cyc[fi]
	var pos: Vector2 = e.pos
	# Face the nearest wizard; hold the facing while that wizard is almost straight above or below.
	var near_dx := 0.0
	var nd := INF
	for q: Vector2 in wiz:
		var d: float = q.distance_squared_to(pos)
		if d < nd:
			nd = d
			near_dx = q.x - pos.x
	var turn := absf(near_dx) > 3.0
	var feet: Vector2 = pos + Vector2(0, 1)
	var mod := Color.WHITE
	if e.slow > 0.0:
		mod = Color(0.6, 0.9, 1.4)
	# Every tint and coat a foe wears below comes from its status bits (or NOVA II's frost): most foes have none, and
	# skip the calls.
	var status := int(e.get("status", 0))
	if status != 0:
		if status & World.ST_HEXED:
			mod = mod * Color.WHITE.lerp(HEX_TINT, 0.5 + 0.5 * sin(a.time * 5.0 + float(e.t)))
		mod = mod * ArenaDrawSkills.enemy_tint(a, e) # PROVOKE II: its broken guard
		mod = mod * ArenaRelicView.foe_tint(a, e) # MEDUSA'S GAZE's stone, PROMETHEUS' COAL's fire (CL § 55)
	match t:
		World.SLIME:
			# The hop: it stretches off the floor, hangs in the air and squashes where it lands.
			if st == 1:
				var u := clampf(since / 0.5, 0.0, 1.0)
				key = "slime_c" if u < 0.2 else ("slime_d" if u < 0.85 else "slime_b")
				feet.y -= roundf(sin(u * PI) * 5.0)
			elif since < 0.12:
				key = "slime_b"
		World.MSLIME:
			if fi == 1:
				feet.y -= 2.0
		World.BAT:
			turn = false
			feet.y -= 1.0 + roundf(sin(e.t * 8.0))
		World.ORC:
			if st == 1:
				# The wind-up: the club goes up and the brute shakes with it.
				key = "orc_wind"
				feet.x += float(int(a.time * 30.0) % 2)
			elif st == 2:
				key = "orc_charge" if int(a.time * 12.0) % 2 == 0 else "orc_charge2"
		World.MAGE:
			if st == 1:
				key = "mage_cast"
		World.LICH:
			turn = false
			feet.y -= 3.0 + roundf(sin(e.t * 2.0) * 1.5)
			if st == 5:
				# About to step through the dark: its fire flares and it flickers.
				key = "lich_cast"
				mod.a = 0.6 + 0.3 * sin(a.time * 30.0)
			elif st >= 1 and st <= 3 and int(a.time * 8.0) % 3 != 0:
				key = "lich_cast"
			if e.final:
				key = "arch" + key
				if status & World.STATUS_TURN:
					mod = ArchTurnView.body_tint(mod, a.time) # her turn: faded toward her rim, nothing can hurt her
		World.WRAITH:
			feet.y -= 1.0 + roundf(sin(e.t * 3.0))
			if st == 1:
				# Faded: only its rim is left, and spells pass through.
				key = "wraith_fade_a" if fi == 0 else "wraith_fade_b"
				mod.a = 0.55 + 0.15 * sin(a.time * 20.0)
		World.TOME:
			feet.y -= 1.0 + roundf(sin(e.t * 6.0))
			if st == 1:
				key = "tome_rear"
				feet.x += float(int(a.time * 30.0) % 2)
			elif st == 2:
				key = "tome_dash" if int(a.time * 14.0) % 2 == 0 else "tome_rear"
		World.GARGOYLE:
			# It flies in from the door with its wings out and lands where it first stops. From then on it is
			# stone whenever it perches: it does not turn, and its eyes light shortly before it wakes.
			if st == 1:
				e.down = true
			elif not e.get("down", false):
				var moved: bool = pos.distance_squared_to(e.get("at", Vector2.INF)) > 0.04
				e.at = pos
				e.still = 0 if moved else int(e.get("still", 0)) + 1
				e.down = e.still >= 6
			if st == 1 or not e.down:
				feet.y -= 2.0 + float(fi)
			else:
				turn = false
				key = "gargoyle_wake" if since > World.GARGOYLE_PERCH - 0.5 else "gargoyle_a"
				mod = mod * Color(0.86, 0.86, 0.94)
		World.PRIEST:
			if st == 1:
				key = "priest_raise"
		Bestiary.CHANDELIER, Bestiary.GHOSTWRITER:
			var pose := ArenaDrawBoss.pose(a, e)
			turn = false
			feet += pose[0]
			mod = mod * (pose[1] as Color)
		_:
			if Bestiary.is_new_kind(t):
				var look: Array = EnemyView.state_look(a, e, feet, mod)
				feet = look[0]
				mod = look[1]
	if turn:
		e.flip = near_dx < 0.0
	var elite: bool = e.elite
	if elite:
		key = "elite_" + key
	var flash: bool = e.flash > 0.0 and (t != World.LICH or not Save.settings.strobes() or int(a.time * 40.0) % 3 == 0)
	# Only the kinds with a still picture ask for it (its name is looked up once a run: _still_name).
	var has_still := not _still_name(a, t, e.final).is_empty()
	var boss := t == World.LICH or t == Bestiary.CHANDELIER or t == Bestiary.GHOSTWRITER
	if _edge > 0.0 and (boss or elite or _edges_left > 0):
		if not (boss or elite):
			_edges_left -= 1
		EnemyView.draw_edge(ci, e, key, feet, Color(EDGE_COLOR, EDGE_ALPHA * _edge * mod.a), has_still, a.time)
	if not has_still or not EnemyView.draw_still(ci, e, feet, false, mod, a.time):
		Sprites.draw_at(ci, key, feet, e.flip, false, mod)
		if status != 0 or e.has("nova_frost"):
			ArenaDrawSkills.draw_frost_coat(a, ci, e, key, feet) # NOVA II: its coat of ice
			ArenaRelicView.draw_coat(a, ci, e, key, feet) # the stone's grey and cracks, the fire's flicker (CL § 55)
		has_still = false
	if flash:
		# The white silhouette over the picture, part clear: the foe's colours and shape show through the flash.
		var white := mod
		white.a *= LightBudget.mix(_edge, FLASH_CALM, FLASH_BUSY)
		if not has_still or not EnemyView.draw_still(ci, e, feet, true, white, a.time):
			Sprites.draw_at(ci, key, feet, e.flip, true, white)
	if t == World.LICH and e.final and status & World.STATUS_TURN:
		# A slow pale pulse over her faded body (a modulate can only darken, so the bone shows as a silhouette).
		var pale := Color(0.8, 0.86, 1.0, ArchTurnView.PALE_ALPHA * ArchTurnView.pulse(a.time))
		if not has_still or not EnemyView.draw_still(ci, e, feet, true, pale, a.time):
			Sprites.draw_at(ci, key, feet, e.flip, true, pale)
	if boss:
		_boss_again = [e, key, feet, mod, flash, has_still]
	if Bestiary.is_new_kind(t):
		EnemyView.draw_state(a, ci, e, feet)
	if elite:
		# The mark of an elite: a small crown that bobs over its head, above the health bar.
		Sprites.draw_at(ci, "elite_mark", pos + Vector2(0, -5.0 - SpritesEnemies.TOP[t] + roundf(sin(a.time * 4.0 + e.t))))


## Still.enemy_name(t, final), kept on the arena: the pictures a run can find do not change while it lasts (Art keeps
## what it found), and the name costs a few string joins and lookups, too many for every foe of every frame.
static func _still_name(a: Arena, t: int, final: bool) -> String:
	if a._enemy_stills.is_empty():
		for k: int in range(Bestiary.count()):
			a._enemy_stills.append(Still.enemy_name(k))
		a._enemy_stills.append(Still.enemy_name(Bestiary.LICH, true))
	return a._enemy_stills[Bestiary.count()] if final and t == Bestiary.LICH else a._enemy_stills[t]


## Health bars over the big enemies and the elites, once they are hurt, then the hex's eye over each hexed foe and the
## sight on each hunted one. Drawn after every sprite, so they do not split the sprite batch, and over the room's dark
## (the wizards' layer). One pass over the horde finds the hexed and the hunted for the passes after it.
static func _draw_enemy_bars(a: Arena, ci: CanvasItem) -> void:
	var hexed: Array[Dictionary] = []
	var hunted: Array[Dictionary] = []
	for e: Dictionary in a.ve.values():
		var t: int = e.type
		var elite: bool = e.elite
		if e.hpf < 1.0 and (elite or t == World.ORC or t == World.GARGOYLE):
			var w := 16.0 if elite else 12.0
			var bp: Vector2 = (e.pos + Vector2(-w / 2.0, -3.0 - SpritesEnemies.TOP[t])).floor()
			ci.draw_rect(Rect2(bp - Vector2(1, 1), Vector2(w + 2, 4)), BAR_RIM_ELITE if elite else BAR_RIM)
			ci.draw_rect(Rect2(bp, Vector2(w, 2)), BAR_BACK)
			ci.draw_rect(Rect2(bp, Vector2(ceilf(w * e.hpf), 2)), BAR_RED)
		var st := int(e.get("status", 0))
		if st & World.ST_HEXED:
			hexed.append(e)
		if st & World.STATUS_LOCK:
			hunted.append(e)
	_draw_hex_marks(a, ci, hexed)
	_draw_lock_marks(a, ci, hunted)
	ArenaDrawSkills.draw_marks(a, ci) # PROVOKE's mark on each foe it holds


## A hurt foe's health bar: the rim (an elite's gold), the empty bar and the health left.
const BAR_RIM := Color("0b0716")
const BAR_RIM_ELITE := Color("c48a10")
const BAR_BACK := Color("2a1f45")
const BAR_RED := Color("ff3b5c")


## A LODESTAR bolt hunts the foe: four corner brackets of a sight round its body (the snapshot's World.STATUS_LOCK), in
## a pale gold no hex or health bar uses, closing and opening twice a second so it reads as "aimed at", not as a status.
const LOCK_GOLD := Color("ffe9a8")
## The dark under each arm: the gold keeps its edge on the red carpet and under a bright volley.
const LOCK_SHADE := Color("1a1020")
const LOCK_PAD := 3.0
const LOCK_ARM := 3.0
## An elite's or a boss's sight is the same shape, bigger: the heavier prey is the one the eye must find first.
const LOCK_ARM_BIG := 6.0
## Above this y the HUD's band begins: a sight is not drawn into it.
const LOCK_TOP := 26.0


## The sight on each hunted foe (`hunted`, in the horde's order): an arm of LOCK_ARM px (LOCK_ARM_BIG on an elite or a boss) at each corner of a box
## LOCK_PAD px wider than the foe's sprite, over a dark shade so it reads on any floor.
static func _draw_lock_marks(a: Arena, ci: CanvasItem, hunted: Array[Dictionary]) -> void:
	for e: Dictionary in hunted:
		var big: bool = e.get("elite", false) or e.get("final", false) or Bestiary.has_flag(int(e.type), Bestiary.F_BOSS)
		var arm := LOCK_ARM_BIG if big else LOCK_ARM
		var h := float(SpritesEnemies.TOP[int(e.type)])
		var half := maxf(6.0, h * 0.5) + LOCK_PAD + (1.0 if int(a.time * 5.0 + float(e.t)) % 2 == 0 else 0.0)
		var c: Vector2 = ((e.pos as Vector2) + Vector2(0, -h * 0.5)).round()
		for sx: int in [-1, 1]:
			for sy: int in [-1, 1]:
				var corner := c + Vector2(sx * half, sy * half)
				if corner.y < LOCK_TOP:
					continue
				var hx := corner.x if sx < 0 else corner.x - arm + 1.0
				var vy := corner.y if sy < 0 else corner.y - arm + 1.0
				Sprites.rect(ci, Rect2(hx - 1.0, corner.y - 1.0, arm + 2.0, 3), LOCK_SHADE)
				Sprites.rect(ci, Rect2(corner.x - 1.0, vy - 1.0, 3, arm + 2.0), LOCK_SHADE)
				Sprites.rect(ci, Rect2(hx, corner.y, arm, 1), LOCK_GOLD)
				Sprites.rect(ci, Rect2(corner.x, vy, 1, arm), LOCK_GOLD)


## The near half of each hexed foe's ring (`hexed`, in the horde's order), then the eye over it, above its health bar and an elite's crown: EVIL
## EYE's for a hex the arena saw EVIL EYE lay (_note_hex). The eye bobs, blinks now and then, and flickers out in the
## last HEX_FADE s of its time (timed from the throw or jump the arena saw; the snapshot carries only the bit).
static func _draw_hex_marks(a: Arena, ci: CanvasItem, hexed: Array[Dictionary]) -> void:
	if hexed.is_empty():
		return
	var life := Spells.level_value(World.SP_HEX, "life", Spells.MAX_LEVEL, 0)
	for e: Dictionary in hexed:
		_draw_hex_ring(a, ci, e, true)
		if a.time - float(e.get("hex_at", a.time)) > life - HEX_FADE and int(a.time * 12.0) % 2 == 0:
			continue
		var evil: bool = e.get("hex_evil", false)
		var shut := fposmod(a.time + float(e.t) * 0.37, HEX_BLINK_EVERY) < HEX_BLINK
		var lift := 5.0 + (6.0 if e.elite else 0.0)
		var at: Vector2 = (e.pos as Vector2) + Vector2(0, -lift - float(SpritesEnemies.TOP[int(e.type)])
			+ roundf(sin(a.time * 3.0 + float(e.t))))
		var rows: Array[String] = (EVIL_EYE_SHUT if shut else EVIL_EYE) if evil else (HEX_EYE_SHUT if shut else HEX_EYE)
		_draw_hex_rows(ci, rows, at)


## Draws an eye of HEX_EYE's alphabet with the middle of its bottom row at `at`, one rectangle a run of one colour.
static func _draw_hex_rows(ci: CanvasItem, rows: Array[String], at: Vector2) -> void:
	var wide := rows[0].length()
	var top := (at - Vector2(wide * 0.5, rows.size())).round()
	for y: int in range(rows.size()):
		var row := rows[y]
		var x := 0
		while x < wide:
			var ch := row[x]
			var run := 1
			while x + run < wide and row[x + run] == ch:
				run += 1
			if ch != ".":
				var col := HEX_INK
				match ch:
					"O": col = HEX_VIOLET
					"D": col = HEX_DEEP
					"W": col = HEX_PALE
					"R": col = HEX_HOT
				Sprites.rect(ci, Rect2(top.x + x, top.y + y, run, 1), col)
			x += run


## Notes on the hexed foe the World's hex landed on (the nearest to the EV_HEX's spot within HEX_MATCH, in this
## snapshot) whether EVIL EYE laid it and when, for its eye and ring: the snapshot carries only the bit.
static func _note_hex(a: Arena, at: Vector2, evil: bool) -> void:
	var best: Dictionary = {}
	var bd := HEX_MATCH * HEX_MATCH
	for e: Dictionary in a.ve.values():
		if int(e.get("status", 0)) & World.ST_HEXED == 0:
			continue
		var d: float = (e.get("target", e.pos) as Vector2).distance_squared_to(at)
		if d < bd:
			bd = d
			best = e
	if not best.is_empty():
		best.hex_evil = evil
		best.hex_at = a.time


## The boss again, BOSS_AGAIN clear, on the wizards' layer: over the shots and bursts of light, under the wizards.
static func draw_boss_again(a: Arena, ci: CanvasItem) -> void:
	if _boss_again.is_empty():
		return
	var e: Dictionary = _boss_again[0]
	var mod: Color = _boss_again[3]
	mod.a *= BOSS_AGAIN
	var key: String = _boss_again[1]
	var feet: Vector2 = _boss_again[2]
	var has_still: bool = _boss_again[5]
	if not has_still or not EnemyView.draw_still(ci, e, feet, false, mod, a.time):
		Sprites.draw_at(ci, key, feet, e.flip, false, mod)
