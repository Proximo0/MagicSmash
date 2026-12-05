class_name ArenaDrawFx
extends RefCounted
## Arena: ambient trails and torches, spell and pickup colours, spell shots and enemy shots.
## Static helpers: `a` is the Arena that owns the state.

## THE STAR's palette (her card art: gold with a cream glint) and THE EMPRESS's (her green and her crown's gold).
const STAR_GOLD := Color("ffd94d")
const STAR_CREAM := Color("fff6e0")
const EMPRESS_GREEN := Color("2fe0b4")
const EMPRESS_GOLD := Color("fff2a8")
## Dark under her bright edges, so they hold against goblins (a green of their own) crowding the rim.
const EMPRESS_SHADE := Color(0.02, 0.06, 0.08, 0.7)


static func _spell_color(a: Arena, sp: int, slot: int) -> Color:
	var sk := _skin(a, slot, sp)
	if sk != "" and a.SKIN_COLORS.has(sk):
		return a.SKIN_COLORS[sk]
	if sp == World.SP_ARCANE:
		return G.player_fx(slot)
	return a.SPELL_COLORS[sp]


## The class skin (Classes.SKINS key) spell `sp` wears for the wizard in `slot`, "" when it is drawn as itself.
static func _skin(a: Arena, slot: int, sp: int) -> String:
	var p: Dictionary = a.vp.get(slot, {})
	return "" if p.is_empty() else Classes.weapon_skin(int(p.get("cls", 0)), sp)


static func _pickup_color(a: Arena, k: int) -> Color:
	match k:
		World.PK_COIN: return Color("ffd94d")
		World.PK_GEM: return Color("4dfff0")
		World.PK_POTION: return Color("ff3b5c")
		World.PK_TOME_FIRE: return a.SPELL_COLORS[1]
		World.PK_TOME_FROST: return a.SPELL_COLORS[2]
		World.PK_TOME_STORM: return a.SPELL_COLORS[3]
		World.PK_TOME_STAR: return a.SPELL_COLORS[4]
		World.PK_TOME_RUNE: return a.SPELL_COLORS[5]
		World.PK_BOOTS: return Color("8fe3ff")
		World.PK_ORBIT: return Sprites.ORBIT_COLOR
		World.PK_XP: return Sprites.XP_COLOR
		World.PK_CHEST: return Color("ffd94d")
		World.PK_CARD: return Color("ff4df2")
		World.PK_CHEST_RARE: return Color("8fe3ff")
		World.PK_CHEST_ULTRA: return Color("c9a6ff")
		World.PK_CHEST_GILT: return Color("ffd94d") # THE GOLDEN FLEECE's (CL § 55)
	return Color.WHITE


## Once a frame: what the shots, the rune circles, the enemies and the wizards shed, and the view state that
## follows from the snapshot rather than from an event (who is casting, who took a level-up card, which star landed).
static func _emit_trails(a: Arena, dt: float) -> void:
	var stars: Array = []
	for s in a.vs:
		var p: Vector2 = s[1]
		if _shot_echoed(s):
			# An echo sheds a few silver motes, whatever the spell.
			if a._fx_rng.randf() < 0.35:
				a.fx.spawn(p, Vector2(a._fx_rng.randf_range(-8, 8), a._fx_rng.randf_range(-10, -2)), 0.35, 1.0, ECHO_PALE, ECHO_SILVER, true, 2.0)
			if s[0] == World.SP_STAR:
				stars.append(s)
			continue
		match s[0]:
			World.SP_ARCANE:
				# The comet is a sprite with its own tail; only the Astral Lance sheds motes.
				if int(s[5]) == 2:
					# LODESTAR's trail is a few motes left on every step of its path: where it bends the trail bends.
					var lc := G.player_fx(s[3])
					if a._fx_rng.randf() < LODE_TRAIL_ODDS:
						a.fx.spawn(p, -(s[2] as Vector2).normalized() * 6.0, LODE_TRAIL_LIFE, 2.0, lc.lerp(Color.WHITE, 0.25), Color(lc, 0.0), true, 4.0, 0.0, 0.0)
				elif s[4] and a._fx_rng.randf() < 0.3:
					var col := G.player_fx(s[3])
					a.fx.spawn(p, Vector2(a._fx_rng.randf_range(-12, 12), a._fx_rng.randf_range(-12, 12)), 0.22, 1.0, Color.WHITE, col, true, 3.0)
			World.SP_FIRE:
				# A lick of flame left behind every frame; now and then an ember that falls, or smoke.
				a.fx.spawn(p + Vector2(a._fx_rng.randf_range(-1.5, 1.5), a._fx_rng.randf_range(-1.5, 1.5)), -s[2] * 0.12 + Vector2(0, -14),
					0.26, 3.0 if s[4] else 2.0, Color("ffcf5a"), Color("c85a1e"), true, 3.0, -20.0, 0.0, true)
				if a._fx_rng.randf() < 0.25:
					a.fx.spawn(p, Vector2(a._fx_rng.randf_range(-25, 25), a._fx_rng.randf_range(-30, 0)), 0.5, 1.0, Color("fff6c0"),
						Color("c0263a"), true, 1.0, 160.0)
				if a._fx_rng.randf() < 0.12:
					a.fx.spawn(p, Vector2(a._fx_rng.randf_range(-8, 8), -12), 0.6, 2.0, Color(0.23, 0.19, 0.31, 0.6), Color(0.1, 0.06, 0.14, 0.0),
						false, 1.0, -10.0, 4.0)
			World.SP_FROST:
				if a._fx_rng.randf() < 0.2:
					a.fx.spawn(p, Vector2(a._fx_rng.randf_range(-10, 10), a._fx_rng.randf_range(-10, 10)), 0.25, 1.0, Color.WHITE,
						a.SPELL_COLORS[World.SP_FROST], true, 2.0)
			World.SP_STAR:
				stars.append(s)
				if a._fx_rng.randf() < 0.5:
					a.fx.spawn(p + Vector2(a._fx_rng.randf_range(-2, 2), a._fx_rng.randf_range(-2, 2)), Vector2(a._fx_rng.randf_range(-8, 8), 10),
						0.45, 1.0, Color.WHITE, _spell_color(a, World.SP_STAR, s[3]), true, 2.0, 30.0)
			World.SP_BONE:
				if a._fx_rng.randf() < 0.15:
					a.fx.spawn(p, -s[2] * 0.05, 0.2, 1.0, Color.WHITE, _spell_color(a, World.SP_BONE, s[3]), true, 1.0)
	for s: Array in a.vs:
		# THE STAR's missiles shed gold; a splinter flying the stretch THE EMPRESS added sheds her green.
		if s.size() > 6 and (s[6] or s[7]) and a._fx_rng.randf() < 0.6:
			a.fx.spawn((s[1] as Vector2) + Vector2(a._fx_rng.randf_range(-1.5, 1.5), a._fx_rng.randf_range(-1.5, 1.5)),
				-(s[2] as Vector2) * 0.04 + Vector2(a._fx_rng.randf_range(-6, 6), a._fx_rng.randf_range(-6, 6)), 0.35, 1.0,
				STAR_CREAM if s[6] else EMPRESS_GOLD, STAR_GOLD if s[6] else EMPRESS_GREEN, true, 2.0)
	# A star that was here a frame ago and is nowhere near now has landed: a burst, and a mark on the floor.
	var reach := maxf(24.0, 420.0 * dt)
	for old: Array in a._stars_seen:
		var alive := false
		for s: Array in stars:
			if (s[1] as Vector2).distance_squared_to(old[0]) < reach * reach:
				alive = true
				break
		if not alive:
			a.fx.star_land((old[0] as Vector2) + (old[1] as Vector2) * dt, old[3], old[2])
	a._stars_seen.clear()
	for s: Array in stars:
		a._stars_seen.append([s[1], s[2], s[4], _spell_color(a, World.SP_STAR, s[3])])
	for c: Array in a.vr:
		if a._fx_rng.randf() < (0.3 if c[5] else 0.18):
			# Motes rise from a circle's edge, gold fading to its colour; WINTER VEIL's rise round her as she is drawn,
			# white fading to ice, so no gold sparks come off a frost mist.
			var veil := int(c[6]) == Spells.CIRCLE_VEIL
			var o: Vector2 = ArenaDrawWorld._veil_at(a, c) if veil else c[0]
			var at: Vector2 = o + Vector2.from_angle(a._fx_rng.randf() * TAU) * float(c[1])
			a.fx.spawn(at, Vector2(0, a._fx_rng.randf_range(-22, -8)), 0.5, 1.0, Color.WHITE if veil else a.RUNE_GOLD,
				ArenaDrawWorld._circle_color(a, c), true, 1.0)
	for e in a.ve.values():
		if e.type == World.LICH and a._fx_rng.randf() < 0.4:
			a.fx.spawn(e.pos + Vector2(a._fx_rng.randf_range(-14, 14), a._fx_rng.randf_range(-24, 0)), Vector2(0, a._fx_rng.randf_range(-30, -10)),
				0.7, 1.0, Color("d8fff6"), Color("158f86"), true, 1.0)
		elif e.slow > 0.0 and a._fx_rng.randf() < 0.1:
			a.fx.spawn(e.pos + Vector2(a._fx_rng.randf_range(-5, 5), -a._fx_rng.randf_range(0, 10)), Vector2(0, -8), 0.4, 1.0, Color.WHITE,
				a.SPELL_COLORS[World.SP_FROST], true)
		elif e.type == World.MAGE and e.state == 1:
			# A mage gathering its shot burns red: the colour of everything an enemy throws.
			a.fx.spawn(e.pos + Vector2(a._fx_rng.randf_range(-6, 6), -8 + a._fx_rng.randf_range(-4, 4)), Vector2(0, -20), 0.3, 1.0,
				Color("ffcf5a"), Color("c0263a"), true)
	a.fx.keep_clear.clear()
	var tagged := a.vp.size() > 1 or Net.is_online()
	for p: Dictionary in a.vp.values():
		if not p.alive:
			continue
		# Floating words start above the wizard (and the P-tag), never across them.
		var head := 24.0
		if tagged:
			head = (a.TAG_UP_ORBS if p.orbit > 0.0 else a.TAG_UP) + 2.0
		a.fx.keep_clear.append(Rect2(p.pos.x - 9.0, p.pos.y - head, 18.0, head + 2.0))
		var tip: Vector2 = (p.target as Vector2) + Vector2(0, -7) + (p.aim as Vector2) * 9.0
		for c: Array in a.fx.casts:
			# Matched by the caster's slot; by staff distance only when the cast did not say who cast it.
			var mine: bool = int(c[1]) == int(p.slot) if int(c[1]) >= 0 \
					else (c[0] as Vector2).distance_squared_to(tip) < a.CAST_NEAR * a.CAST_NEAR
			if mine:
				p["flare_at"] = a.time
				if a.time - float(p.get("cast_at", -9.0)) > a.CAST_EVERY:
					p["cast_at"] = a.time
				break
		# The column of light walks with its wizard.
		var pillar: Array = p.get("pillar", [])
		if not pillar.is_empty():
			if float(pillar[1]) > 0.0:
				pillar[0] = p.pos
			else:
				p.erase("pillar")
		if p.haste > 0.0 and p.moving and a._fx_rng.randf() < 0.4:
			a.fx.spawn(p.pos + Vector2(a._fx_rng.randf_range(-3, 3), 0), Vector2(0, -10), 0.35, 1.0, Color.WHITE, Color("8fe3ff"), true)
	ArenaDrawSkills.keep_banners_clear(a) # and over a second effect's name plate
	a.fx.casts.clear()


static func _torch_fx(a: Arena, dt: float) -> void:
	# Sparks rise from the fires of the backdrop that shows most: the old act's for the first half of a fade.
	var from := a._prev_act if a._act_fade >= 0.0 and a._act_fade < 1.0 else a.act
	ArenaArtLive.sparks(a.fx, ArenaBg.scene(from), a._fx_rng, dt, a.door_anim)


## The wizards' magic, on the additive layer over the actors: every shot is a glow and one or two sprites from
## the atlas, plotted for its direction, so hundreds of them are one batch. An evolved spell is the grown form of
## the same shape. Also here: the glow of each staff head (it flares on a cast), the rune shield's orbs, a red
## halo under every enemy shot, and the auras of the Lich and of a mage gathering its shot.
static func _draw_shots(a: Arena) -> void:
	var ci := a.shot_layer
	var bolts: Array = Sprites.strip("fx_bolt", Sprites.DIRS)
	var lances: Array = Sprites.strip("fx_lance", Sprites.DIRS)
	var lodes: Array = Sprites.strip("fx_lode", Sprites.DIRS)
	var shards: Array = Sprites.strip("fx_shard", Sprites.DIRS)
	var big_shards: Array = Sprites.strip("fx_shardx", Sprites.DIRS)
	var fires: Array = Sprites.strip("fx_fire", 4)
	var big_fires: Array = Sprites.strip("fx_firex", 4)
	var stars: Array = Sprites.strip("fx_star", 4)
	var big_stars: Array = Sprites.strip("fx_starx", 4)
	var core := Sprites.region("fx_core_0")
	var big_core := Sprites.region("fx_core_1")
	var tick := int(a.time * 12.0)
	# The light budget: past SHOT_KNEE shots in the air each one's glow keeps less of its light, never below SHOT_FLOOR.
	var gs := LightBudget.share(float(a.vs.size()), SHOT_KNEE, SHOT_FLOOR)
	var ss := lerpf(1.0, gs, SHOT_BODY_KEEP) # the white heads and bodies of the shots keep more of theirs
	var white := Color(Color.WHITE.lerp(SHOT_CREAM, LightBudget.busy(gs, SHOT_FLOOR)), ss)
	var fire_glow := Color(a.SPELL_COLORS[World.SP_FIRE], 0.4 * gs)
	var frost_glow := Color(a.SPELL_COLORS[World.SP_FROST], 0.3 * gs)
	var star_col: Color = a.SPELL_COLORS[World.SP_STAR]
	# How crowded LODESTAR's volley is: its glow and glints thin out as the bolts add up, so forty still read as bolts.
	var lode_n := 0
	for s in a.vs:
		if s[0] == World.SP_ARCANE and int(s[5]) == 2 and not _shot_echoed(s):
			lode_n += 1
	var crowd := clampf(LODE_CROWD / maxf(1.0, float(lode_n)), LODE_CROWD_MIN, 1.0)
	ArenaDrawSkills.draw_glows(a, ci) # AEGIS's dome glow
	for s in a.vs:
		var p: Vector2 = s[1]
		var v: Vector2 = s[2]
		var evo: bool = s[4]
		if _shot_echoed(s): # an echo of THE HIGH PRIESTESS: the same shot as a pale silver-blue ghost with an after-image
			_draw_echo_shot(a, ci, s, lances, bolts, shards, fires, lodes)
			continue
		if s.size() > 9 and s[9]: # a VOLLEY II arrow: it blazes gold, whatever it flies as
			ArenaDrawSkills.draw_volley_arrow(a, ci, p, v, gs)
			continue
		match s[0]:
			World.SP_ARCANE:
				# A small comet in its caster's colour with a white head; the Astral Lance is a long pointed one
				# with a white comet inside it; LODESTAR's is a big one with a tail, and a four-point glint at its head.
				var col := G.player_fx(s[3])
				var d := Sprites.dir16(v)
				if int(s[5]) == 2:
					_draw_lodestar(ci, p, v, col, lodes[d], big_core, tick, crowd)
					continue
				Sprites.glow(ci, p, 5.0 if evo else 3.5, Color(col, 0.4 * gs))
				Sprites.draw_mid_r(ci, lances[d] if evo else bolts[d], p, col)
				Sprites.draw_mid_r(ci, bolts[d] if evo else core, p, white)
			World.SP_FIRE:
				# A tumbling flame: four frames a quarter turn apart, each ball out of step with the next.
				var f := (tick + int(absf(v.x) * 7.0 + absf(v.y) * 3.0)) & 3
				Sprites.glow(ci, p, 13.0 if evo else 9.0, fire_glow)
				Sprites.draw_mid_r(ci, big_fires[f] if evo else fires[f], p, white)
			World.SP_FROST:
				var d := Sprites.dir16(v)
				Sprites.glow(ci, p, 5.0 if evo else 3.0, frost_glow)
				Sprites.draw_mid_r(ci, big_shards[d] if evo else shards[d], p, white)
			World.SP_STAR:
				if _skin(a, s[3], World.SP_STAR) == "smite":
					_draw_hammer(a, ci, p, v, evo)
				else:
					# A falling star: a twinkling star with a comet's tail (the mark and the burst when it lands are Fx's).
					var d := Sprites.dir16(v)
					Sprites.glow(ci, p, 10.0 if evo else 7.0, Color(star_col, 0.4 * gs))
					Sprites.draw_mid_r(ci, lances[d] if evo else bolts[d], p, Color(star_col, 0.7))
					Sprites.draw_mid_r(ci, big_stars[tick & 3] if evo else stars[tick & 3], p, white)
			World.SP_BONE:
				if _skin(a, s[3], World.SP_BONE) == "longbow":
					_draw_arrow(a, ci, p, v, evo)
				else:
					# A bone spear: a pale shaft with a white point, longer and thicker evolved.
					var dn := v.normalized()
					var col: Color = a.SPELL_COLORS[World.SP_BONE]
					Sprites.glow(ci, p, 5.0 if evo else 4.0, Color(col, 0.35 * gs))
					Sprites.line(ci, p - dn * (10.0 if evo else 7.0), p, col, 1 if evo else 0)
					Sprites.line(ci, p, p + dn * 2.0, Color.WHITE)
	for s in a.vs:
		if s.size() > 6 and s[6]:
			_draw_star_shot(ci, s[1], s[2], tick, _spell_color(a, s[0], s[3]))
		elif s.size() > 6 and s[7]:
			Sprites.glow(ci, s[1], 5.0, Color(EMPRESS_GREEN, 0.45))
	# Staff heads and the rune shield's orbs
	var orb := Sprites.region("fx_orb")
	var orb_glow := Color(Sprites.ORBIT_COLOR, 0.4)
	for slot in a.vp:
		var p: Dictionary = a.vp[slot]
		if not p.alive:
			continue
		var aim: Vector2 = p.aim
		var tip: Vector2 = p.pos + Vector2(0, -7) + aim * 9.0
		var sc := G.player_fx(slot)
		# A staff held away from the camera is behind the wizard's hat: its light is dimmer, and never white.
		var hidden := aim.y < 0.0 and absf(aim.y) > absf(aim.x) * 1.1
		if a.time - float(p.get("flare_at", -9.0)) < a.CAST_FLARE:
			Sprites.glow(ci, tip, 5.0, Color(sc, 0.5 if hidden else 0.95))
			if not hidden:
				Sprites.draw_mid_r(ci, big_core, tip)
		else:
			Sprites.glow(ci, tip, 3.5 if hidden else 5.0, Color(sc, 0.4 + 0.12 * sin(a.time * 6.0 + slot)))
		if p.orbit > 0.0 and (p.orbit > 2.0 or int(a.time * 10) % 2 == 0):
			for i in 3:
				var ang: float = p.orbit_ang + i * TAU / 3.0
				var op: Vector2 = p.pos + Vector2(0, -6) + Vector2(cos(ang), sin(ang)) * 22.0
				Sprites.glow(ci, op, 6.0, orb_glow)
				Sprites.draw_mid_r(ci, orb, op)
		_draw_devil_glow(a, ci, p, slot)
	# Danger is red: a halo under each enemy shot, and round a mage that is gathering one.
	var danger := Color(0.75, 0.15, 0.23, 0.5)
	for s in a.ves:
		Sprites.glow(ci, s[1], 5.0, danger)
	for e in a.ve.values():
		if e.type == World.LICH:
			Sprites.glow(ci, e.pos + Vector2(0, -14), 28.0, Color(0.2, 0.88, 0.77, 0.1 + 0.03 * sin(a.time * 3.0)))
		elif e.type == World.MAGE and e.state == 1:
			Sprites.glow(ci, e.pos + Vector2(0, -8), 7.0, danger)


## LODESTAR's bolt: a wide glow in its caster's colour, a long lance of it, a white tail behind and a big white head with
## a four-point glint that turns, so one bolt reads as a heavy star on a leash (its trail is shed in _emit_trails).
static func _draw_lodestar(ci: CanvasItem, p: Vector2, v: Vector2, col: Color, comet: Rect2, core: Rect2, tick: int, crowd: float) -> void:
	var dn := v.normalized()
	Sprites.glow(ci, p, 7.5, Color(col, 0.22 * crowd))
	Sprites.draw_mid_r(ci, comet, p - dn * 4.0, col)
	Sprites.draw_mid_r(ci, core, p + dn)
	if crowd > LODE_CROWD_MIN and (tick + int(p.x + p.y)) % 5 == 0: # a glint on a few, so a volley twinkles instead of whiting out
		for k: Vector2 in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
			Sprites.rect(ci, Rect2((p + k).floor(), Vector2(1, 1)), Color(1, 1, 1, 0.7))


## The light budget for every shot's glow (LightBudget.share): this many shots in the air keep their full glow, more
## share it out, down to SHOT_FLOOR of it each.
const SHOT_KNEE := 80.0
const SHOT_FLOOR := 0.3
## How much of the budget's cut the white bodies of the shots take (0 none, 1 all of it).
const SHOT_BODY_KEEP := 0.7
## The cool cream a crowd of shots' white heads turn toward (at the floor's share) so they do not glare.
const SHOT_CREAM := Color(0.74, 0.82, 1.0)
## A volley of this many bolts or fewer keeps its full glow; beyond it the glow shrinks to no less than LODE_CROWD_MIN.
const LODE_CROWD := 10.0
const LODE_CROWD_MIN := 0.3
## How long a mote of a LODESTAR bolt's trail lives, s.
const LODE_TRAIL_LIFE := 0.55
## The share of steps a bolt sheds a mote: forty bolts in the air light one soft streak, not a white sheet.
const LODE_TRAIL_ODDS := 0.75
## THE HIGH PRIESTESS's echo, in the silver-blue of her card: the ghost's body, its white, the alpha it keeps and how far
## behind (px) its after-image trails.
const ECHO_SILVER := Color("9db8f0")
const ECHO_PALE := Color("e6efff")
const ECHO_ALPHA := 0.55
## The ring of a ghost: every echoed shot wears one round its head, whatever its spell, so it reads as a copy even among
## frost's own blue.
const ECHO_HALO := 4.5
const ECHO_AFTER := 4.0


## True when an echo of THE HIGH PRIESTESS sent shot `s`, a row of Arena.vs (its [8]: World.SHOT_ECHO in the owner
## column; [6] is THE STAR's missile and [7] THE EMPRESS's stretch, never the echo).
static func _shot_echoed(s: Array) -> bool:
	return s.size() > 8 and bool(s[8])


## A shot an echo sent: the shape its spell has, in pale silver-blue and a little see-through, over a soft silver glow,
## with a fainter copy of itself ECHO_AFTER px behind (a flicker of a double image). `s` is a row of Arena.vs.
static func _draw_echo_shot(a: Arena, ci: CanvasItem, s: Array, lances: Array, bolts: Array, shards: Array, fires: Array, lodes: Array) -> void:
	var p: Vector2 = s[1]
	var v: Vector2 = s[2]
	var dn := v.normalized()
	var d := Sprites.dir16(v)
	var ghost := Color(ECHO_SILVER, ECHO_ALPHA)
	var after := Color(ECHO_SILVER, 0.3)
	Sprites.glow(ci, p, 7.0 if s[4] else 5.5, Color(ECHO_SILVER, 0.35))
	ci.draw_arc(p, ECHO_HALO + (1.5 if s[4] else 0.0), 0.0, TAU, 14, Color(ECHO_PALE, 0.7), 1.0)
	match s[0]:
		World.SP_FIRE:
			var f := (int(a.time * 12.0) + int(absf(v.x) * 7.0)) & 3
			Sprites.draw_mid_r(ci, fires[f], p - dn * ECHO_AFTER, after)
			Sprites.draw_mid_r(ci, fires[f], p, ghost)
		World.SP_FROST:
			Sprites.draw_mid_r(ci, shards[d], p - dn * ECHO_AFTER, after)
			Sprites.draw_mid_r(ci, shards[d], p, ghost)
		World.SP_STAR, World.SP_ARCANE:
			var body: Rect2 = lodes[d] if int(s[5]) == 2 else (lances[d] if s[4] else bolts[d])
			Sprites.draw_mid_r(ci, body, p - dn * ECHO_AFTER, after)
			Sprites.draw_mid_r(ci, body, p, ghost)
		_:
			Sprites.line(ci, p - dn * 7.0, p, ghost, 0)
			Sprites.line(ci, p - dn * (7.0 + ECHO_AFTER), p - dn * ECHO_AFTER, after, 0)


## THE DEVIL's colours, the card's own: its red head, its orange horns and its yellow eyes.
const DEVIL_RED := Color("e8364f")
const DEVIL_EMBER := Color("ff8a2a")
const DEVIL_EYE := Color("ffd94d")
## Embers rising off her for each heart that counts, and how far (px) one rises before it dies out.
const DEVIL_EMBERS_PER_HEART := 4
const DEVIL_EMBER_RISE := 26.0
## Tongues of flame in the arc before her feet: this many, and this many more for each heart that counts.
const DEVIL_FLAMES := 4
const DEVIL_FLAMES_PER_HEART := 2


## How many of wizard `p`'s missing hearts THE DEVIL counts now (at most Tuning.devil_hearts): 0 without the card or
## at full hearts, when the card does nothing. Her hellfire and her panel's burning hearts both show this.
static func devil_hearts_burning(p: Dictionary) -> int:
	for pa: Array in p.get("passives", []):
		if int(pa[0]) == Upgrades.DEVIL:
			var hurt := int(p.get("max_hp", World.BASE_HEARTS)) - int(p.get("hp", 0))
			return clampi(hurt, 0, int(Tuning.shared().devil_hearts))
	return 0


## THE DEVIL's hellfire on a hurt wizard, in three layers: the floor round her glows red (here, on the additive shot
## layer, which the wizards' layer covers, so it reaches past her dark backing); a red halo behind her
## (`draw_devil_halo`, after her backing); tongues of flame licking up before her feet and embers rising off her,
## orange reddening as they die (`draw_devil_fire`, after her sprite). All of it grows with each heart the card
## counts, so the bonus she has is the fire she stands in; at full hearts there is none.
static func _draw_devil_glow(a: Arena, ci: CanvasItem, p: Dictionary, slot: int) -> void:
	var burn := devil_hearts_burning(p)
	if burn <= 0:
		return
	var k := _devil_k(burn)
	var feet: Vector2 = p.pos
	Sprites.glow(ci, feet + Vector2(0, -6), 24.0 + 10.0 * k, Color(DEVIL_RED, 0.3 + 0.3 * k + 0.12 * _devil_beat(a, k, slot)))


## How far THE DEVIL's fire has grown, 0 to 1: the hearts it counts over the most it counts.
static func _devil_k(burn: int) -> float:
	return float(burn) / maxf(Tuning.shared().devil_hearts, 1.0)


## The fire's beat, 0 to 1, quicker the more hearts it counts.
static func _devil_beat(a: Arena, k: float, slot: int) -> float:
	return 0.5 + 0.5 * sin(a.time * (4.0 + 4.0 * k) + slot)


## THE DEVIL's red halo behind a hurt wizard, on the wizards' layer after her dark backing (see `_draw_devil_glow`).
static func draw_devil_halo(a: Arena, ci: CanvasItem, p: Dictionary) -> void:
	var burn := devil_hearts_burning(p)
	if burn <= 0:
		return
	var k := _devil_k(burn)
	var feet: Vector2 = p.pos
	Sprites.glow(ci, feet + Vector2(0, -9), 14.0 + 4.0 * k, Color(DEVIL_RED, 0.32 + 0.2 * k + 0.12 * _devil_beat(a, k, int(p.slot))))


## THE DEVIL's flames and embers on a hurt wizard, on the wizards' layer after her sprite (see `_draw_devil_glow`).
static func draw_devil_fire(a: Arena, ci: CanvasItem, p: Dictionary) -> void:
	var burn := devil_hearts_burning(p)
	if burn <= 0:
		return
	var k := _devil_k(burn)
	var slot := int(p.slot)
	var feet: Vector2 = p.pos
	var n := DEVIL_FLAMES + DEVIL_FLAMES_PER_HEART * burn
	for i in n:
		var ang := lerpf(-0.35, PI + 0.35, float(i) / float(n - 1))
		var root := (feet + Vector2(cos(ang) * (8.0 + 2.0 * k), sin(ang) * 3.0 + 1.0)).round()
		var lick := 0.5 + 0.5 * sin(a.time * 11.0 + i * 1.7 + slot)
		var h := roundf(2.0 + (2.0 + 4.0 * k) * lick)
		Sprites.rect(ci, Rect2(root + Vector2(0, -h), Vector2(1, h)), Color(DEVIL_RED, 0.9))
		Sprites.rect(ci, Rect2(root + Vector2(0, -1), Vector2(1, 1)), DEVIL_EMBER)
		if lick > 0.75:
			Sprites.rect(ci, Rect2(root + Vector2(0, -h - 1), Vector2(1, 1)), DEVIL_EYE)
	for i in burn * DEVIL_EMBERS_PER_HEART:
		var t := fposmod(a.time * 0.8 + i * 0.618 + slot * 0.31, 1.0)
		var x := (fposmod(i * 0.37 + slot * 0.13, 1.0) - 0.5) * 18.0 + sin(a.time * 3.0 + i * 2.4) * 2.0
		var at := (feet + Vector2(x, -2.0 - t * DEVIL_EMBER_RISE)).round()
		var c := DEVIL_EMBER.lerp(DEVIL_RED, t)
		Sprites.glow(ci, at, 3.0, Color(c, 0.35 * (1.0 - t)))
		Sprites.rect(ci, Rect2(at, Vector2.ONE), Color(c, 1.0 - t * 0.6))


## The archer's LONGBOW: an arrow, a wooden shaft with a pale head and two fletchings (a gold head evolved).
static func _draw_arrow(a: Arena, ci: CanvasItem, p: Vector2, v: Vector2, evo: bool) -> void:
	var dn := v.normalized()
	var side := dn.orthogonal() * 2.0
	var tail := p - dn * 8.0
	Sprites.line(ci, tail, p, a.SKIN_COLORS["longbow"])
	Sprites.line(ci, p, p + dn * 2.0, a.RUNE_GOLD if evo else Color.WHITE, 1)
	Sprites.line(ci, tail, tail - dn * 2.0 + side, Color("fff6e0"))
	Sprites.line(ci, tail, tail - dn * 2.0 - side, Color("fff6e0"))


## The paladin's SMITE: a hammer of light, a handle trailing behind a crosswise head, in a gold-white glow.
static func _draw_hammer(a: Arena, ci: CanvasItem, p: Vector2, v: Vector2, evo: bool) -> void:
	var dn := v.normalized()
	var side := dn.orthogonal() * (4.0 if evo else 3.0)
	var col: Color = a.SKIN_COLORS["smite"]
	Sprites.glow(ci, p, 10.0 if evo else 7.0, Color(col, 0.45))
	Sprites.line(ci, p - dn * 7.0, p, a.RUNE_GOLD)
	Sprites.line(ci, p + side, p - side, col, 1)
	Sprites.line(ci, p + side + dn * 1.0, p - side + dn * 1.0, Color.WHITE)


## Enemy shots, over everything: a dark rim round a blood-red body with an orange core, so none can be taken for
## a wizard's magic or for a pickup. Arrows are plotted for their direction; orbs and skulls pulse.
static func _draw_eshots(a: Arena) -> void:
	var ci := a.eshot_layer
	var arrows: Array = Sprites.strip("fx_earrow", Sprites.DIRS)
	var orbs: Array = Sprites.strip("fx_eorb", 2)
	var skulls: Array = Sprites.strip("fx_eskull", 2)
	var beat := int(a.time * 8.0) & 1
	for s in a.ves:
		var p: Vector2 = s[1]
		match s[0]:
			World.ES_ARROW:
				var v: Vector2 = s[2]
				Sprites.draw_mid_r(ci, arrows[Sprites.dir16(v)], p - v.normalized() * 4.0)
			World.ES_ORB:
				Sprites.draw_mid_r(ci, orbs[beat], p)
			World.ES_SKULL:
				Sprites.draw_mid_r(ci, skulls[beat], p)
			Bestiary.ES_SWORD:
				var sv: Vector2 = (s[2] as Vector2).normalized() * 4.0
				ci.draw_line(p - sv, p + sv, Color("e8eef8"), 2.0)
				ci.draw_line(p - sv, p - sv * 0.5, Color("c48a10"), 2.0)


## A missile THE STAR added: the spell's own look under it (drawn by _draw_shots), over it a gold four-point star, big
## enough to read at 1x on a dark outline (a plus that twinkles to a cross), a core in the spell's colour `col`, and a
## short trail of chunky gold dots.
static func _draw_star_shot(ci: CanvasItem, p: Vector2, v: Vector2, tick: int, col: Color) -> void:
	var dn := v.normalized()
	Sprites.glow(ci, p, 6.0, Color(STAR_GOLD, 0.3))
	for i in 5:
		var at := (p - dn * (5.0 + 2.5 * i)).floor()
		var sz := 2.0 if i < 3 else 1.0
		ci.draw_rect(Rect2(at, Vector2(sz, sz)), Color(STAR_GOLD, 1.0 - 0.16 * i))
	var c := p.floor()
	var ink := Color(0.12, 0.05, 0.0, 0.85)
	ci.draw_rect(Rect2(c + Vector2(-6, -2), Vector2(13, 4)), ink)
	ci.draw_rect(Rect2(c + Vector2(-2, -6), Vector2(4, 13)), ink)
	ci.draw_rect(Rect2(c + Vector2(-5, -1), Vector2(11, 2)), STAR_GOLD)
	ci.draw_rect(Rect2(c + Vector2(-1, -5), Vector2(2, 11)), STAR_GOLD)
	var diag := Color(STAR_GOLD, 1.0 if tick & 2 == 0 else 0.4)
	for d: Vector2 in [Vector2(-3, -3), Vector2(3, -3), Vector2(-3, 3), Vector2(3, 3)]:
		ci.draw_rect(Rect2(c + d, Vector2(1, 1)), diag)
	ci.draw_rect(Rect2(c + Vector2(-1, -1), Vector2(2, 2)), col)
	ci.draw_rect(Rect2(c, Vector2(1, 1)), STAR_CREAM)
