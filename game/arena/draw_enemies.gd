class_name ArenaDrawEnemies
extends RefCounted
## Arena: enemy glows, the enemies and their bars, and the hex a foe wears (World.ST_HEXED).
## Static helpers: `a` is the Arena that owns the state.

## The hex's look (WorldCastHex): the violets of its card (TarotArt "p" and "v"), EVIL EYE's hotter one, and the eye a
## hexed foe wears over its head, one row of pixels a string (O the violet rim, D the deep violet, W the white, K the
## pupil, R the hot violet): HEX's is its card's, a violet eye with a white slit; EVIL EYE's is wider, open, with a hot
## iris and its card's rays.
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

## Under the sprites, in one pass, so the sprites batch together: the shadows of the kinds that fly (set down the
## floor from the sprite, which stays on the body that spells hit), then the halo of each elite and of the Lich,
## then the ring of motes that turns under each hexed foe.
static func _draw_enemy_glows(a: Arena, ci: CanvasItem) -> void:
	var halos: Array = []
	var hexed: Array = []
	for e: Dictionary in a.ve.values():
		if int(e.get("status", 0)) & World.ST_HEXED:
			hexed.append(e)
		elif e.has("hex_at"):
			e.erase("hex_at") # its hex is gone: the next one is timed from its own throw or jump
		match int(e.type):
			World.BAT:
				ArenaDrawWorld._shadow(a, ci, e.pos + Vector2(0, 6), 8)
			World.TOME:
				ArenaDrawWorld._shadow(a, ci, e.pos + Vector2(0, 5), 10)
			World.GARGOYLE:
				if e.state == 1:
					ArenaDrawWorld._shadow(a, ci, e.pos + Vector2(0, 6), 14)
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
		else:
			Sprites.draw_at(ci, "elite_halo", e.pos + Vector2(0, 6), false, false, Color(1, 1, 1, 0.7 + 0.3 * sin(a.time * 6.0 + e.t)))
	for e: Dictionary in hexed:
		_draw_hex_ring(a, ci, e, false)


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


## One enemy: the frame its type and state call for (see `SpritesEnemies`), anchored bottom centre on its feet.
static func _draw_enemy(a: Arena, ci: CanvasItem, e: Dictionary) -> void:
	var t: int = e.type
	var st: int = e.state
	# A snapshot carries the state but not its age, so the view times each state: hops, wind-ups and wakes read it.
	if e.get("st", -1) != st:
		e.st = st
		e.st_t = a.time
	var since: float = a.time - float(e.st_t)
	var cyc: Array = a.ENEMY_KEYS[t]
	var fi := int(e.t * a.ENEMY_ANIM[t]) % cyc.size()
	var key: String = cyc[fi]
	# Face the nearest wizard; hold the facing while that wizard is almost straight above or below.
	var near_dx := 0.0
	var nd := INF
	for p in a.vp.values():
		if p.alive:
			var d: float = p.pos.distance_squared_to(e.pos)
			if d < nd:
				nd = d
				near_dx = p.pos.x - e.pos.x
	var turn := absf(near_dx) > 3.0
	var feet: Vector2 = e.pos + Vector2(0, 1)
	var mod := Color.WHITE
	if e.slow > 0.0:
		mod = Color(0.6, 0.9, 1.4)
	if int(e.get("status", 0)) & World.ST_HEXED:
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
				var moved: bool = e.pos.distance_squared_to(e.get("at", Vector2.INF)) > 0.04
				e.at = e.pos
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
	if not EnemyView.draw_still(ci, e, feet, flash, mod, a.time):
		Sprites.draw_at(ci, key, feet, e.flip, flash, mod)
		ArenaDrawSkills.draw_frost_coat(a, ci, e, key, feet) # NOVA II: its coat of ice
		ArenaRelicView.draw_coat(a, ci, e, key, feet) # the stone's grey and cracks, the fire's flicker (CL § 55)
	if Bestiary.is_new_kind(t):
		EnemyView.draw_state(a, ci, e, feet)
	if elite:
		# The mark of an elite: a small crown that bobs over its head, above the health bar.
		Sprites.draw_at(ci, "elite_mark", e.pos + Vector2(0, -5.0 - SpritesEnemies.TOP[t] + roundf(sin(a.time * 4.0 + e.t))))


## Health bars over the big enemies and the elites, once they are hurt, then the hex's eye over each hexed foe. Drawn
## after every sprite, so they do not split the sprite batch, and over the room's dark (the wizards' layer).
static func _draw_enemy_bars(a: Arena, ci: CanvasItem) -> void:
	for e: Dictionary in a.ve.values():
		var t: int = e.type
		var elite: bool = e.elite
		if e.hpf < 1.0 and (elite or t == World.ORC or t == World.GARGOYLE):
			var w := 16.0 if elite else 12.0
			var bp: Vector2 = (e.pos + Vector2(-w / 2.0, -3.0 - SpritesEnemies.TOP[t])).floor()
			ci.draw_rect(Rect2(bp - Vector2(1, 1), Vector2(w + 2, 4)), Color("c48a10") if elite else Color("0b0716"))
			ci.draw_rect(Rect2(bp, Vector2(w, 2)), Color("2a1f45"))
			ci.draw_rect(Rect2(bp, Vector2(ceilf(w * e.hpf), 2)), Color("ff3b5c"))
	_draw_hex_marks(a, ci)
	_draw_lock_marks(a, ci)
	ArenaDrawSkills.draw_marks(a, ci) # PROVOKE's mark on each foe it holds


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


## The sight on each hunted foe: an arm of LOCK_ARM px (LOCK_ARM_BIG on an elite or a boss) at each corner of a box
## LOCK_PAD px wider than the foe's sprite, over a dark shade so it reads on any floor.
static func _draw_lock_marks(a: Arena, ci: CanvasItem) -> void:
	for e: Dictionary in a.ve.values():
		if int(e.get("status", 0)) & World.STATUS_LOCK == 0:
			continue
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


## The near half of each hexed foe's ring, then the eye over it, above its health bar and an elite's crown: EVIL
## EYE's for a hex the arena saw EVIL EYE lay (_note_hex). The eye bobs, blinks now and then, and flickers out in the
## last HEX_FADE s of its time (timed from the throw or jump the arena saw; the snapshot carries only the bit).
static func _draw_hex_marks(a: Arena, ci: CanvasItem) -> void:
	var life := Spells.level_value(World.SP_HEX, "life", Spells.MAX_LEVEL, 0)
	for e: Dictionary in a.ve.values():
		if int(e.get("status", 0)) & World.ST_HEXED == 0:
			continue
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
