class_name WorldCastCircles
extends RefCounted
## Circles for World (World.Rune, kind Spells.CIRCLE_*): the "rune" and "candle" casters and where their circles go,
## circles ticking and pulling, a vigil candle's haste and the lights that heal, GREEK FIRE's burning patches and
## WINTER VEIL's mist. Static helpers; the first argument is the World.

## How far inside the arena's edge (px) a circle's centre is kept.
const CIRCLE_EDGE := 4.0


## "rune": circles inscribed on the floor. Returns the circles placed.
static func _cast_rune(w: World, p: World.Player, _sp: int, lv: int, evo: int, dir: Vector2, _tip: Vector2, n: int, dmg: float) -> int:
	return _inscribe_runes(w, p, lv, evo, dir, n, dmg)


## "candle": `n` lights (circles of kind Spells.CIRCLE_CANDLE) on the densest clusters within Spells.CANDLE_RANGE.
## Returns the lights set.
static func _cast_candle(w: World, p: World.Player, sp: int, lv: int, evo: int, dir: Vector2, _tip: Vector2, n: int, dmg: float) -> int:
	return _place_circles(w, p, sp, lv, evo, dir, n, dmg, Spells.CANDLE_RANGE, Spells.CANDLE_AIM_DIST, Spells.CIRCLE_CANDLE)


## Inscribes `n` rune circles (see _place_circles) within Spells.RUNE_RANGE of the wizard; returns how many.
static func _inscribe_runes(w: World, p: World.Player, lv: int, evo: int, dir: Vector2, n: int, dmg: float) -> int:
	return _place_circles(w, p, World.SP_RUNE, lv, evo, dir, n, dmg, Spells.RUNE_RANGE, Spells.RUNE_AIM_DIST, Spells.CIRCLE_RUNE)


## Sets `n` circles of spell `sp` (kind `kind`), each on the densest cluster of enemies within `reach` of the
## wizard that no circle of this cast already covers; with no enemy in range, one circle goes `aim_dist` ahead
## along `dir`. Returns the circles set. A circle's radius is its row's times THE EMPRESS's area, read at the cast
## (the clusters are measured with it too); its life is the row's. Each candidate's cluster is counted once a cast:
## nothing moves while the centres are chosen, so every pick reads the same counts (THE STAR's missiles add picks,
## and once cost a full count of every cluster each).
static func _place_circles(w: World, p: World.Player, sp: int, lv: int, evo: int, dir: Vector2, n: int, dmg: float,
		reach: float, aim_dist: float, kind: int) -> int:
	var radius := Spells.level_value(sp, "r", lv, evo) * WorldCasting._area(p)
	var near: Array[World.Enemy] = []
	for e: World.Enemy in w._query(p.pos, reach):
		if not e.entering and not WorldEnemies._faded(w, e) and e.pos.distance_to(p.pos) <= reach:
			near.append(e)
	# Per candidate: how many foes stand within `radius` of it, and their positions summed (their mean is the centre).
	var counts := PackedInt32Array()
	var sums := PackedVector2Array()
	if n > 0:
		for e: World.Enemy in near:
			var sum := Vector2.ZERO
			var cnt := 0
			for o: World.Enemy in w._query(e.pos, radius):
				if not o.entering and o.pos.distance_to(e.pos) <= radius:
					sum += o.pos
					cnt += 1
			counts.append(cnt)
			sums.append(sum)
	var centres: Array[Vector2] = []
	for i in n:
		var best := Vector2.INF
		var best_n := 0
		var best_d := INF
		for j: int in range(near.size()):
			var e: World.Enemy = near[j]
			var covered := false
			for c: Vector2 in centres:
				if c.distance_to(e.pos) < radius * Spells.RUNE_SPACING:
					covered = true
					break
			if covered:
				continue
			var cnt := counts[j]
			var d := e.pos.distance_squared_to(p.pos)
			if cnt > best_n or (cnt == best_n and d < best_d):
				best_n = cnt
				best_d = d
				best = sums[j] / maxf(1.0, float(cnt))
		if best == Vector2.INF:
			break
		centres.append(best)
	if centres.is_empty():
		centres.append(p.pos + dir * aim_dist)
	for c: Vector2 in centres:
		var rn := World.Rune.new()
		rn.pos = _on_floor(c)
		rn.r = radius
		rn.life = Spells.level_value(sp, "life", lv, evo)
		rn.tick = Spells.RUNE_ARM
		rn.dmg = dmg
		rn.owner = p.slot
		rn.evo = evo
		rn.pull = Spells.evo_value(sp, "pull", evo, 0.0)
		rn.kind = kind
		rn.plain = radius / WorldCasting._area(p) if WorldCasting._area(p) > 1.0 else 0.0 # THE EMPRESS's band: plain..r
		w.runes.append(rn)
		w.emit(World.EV_RUNE, rn.pos.x, rn.pos.y, rn.r, p.slot + Spells.evo_bits(evo) + 16 * kind
			+ WorldCasting._band_bits(rn.plain, WorldCasting._area(p)))
	return centres.size()


## `at` kept on the floor: CIRCLE_EDGE inside the arena's edge.
static func _on_floor(at: Vector2) -> Vector2:
	return Vector2(clampf(at.x, G.ARENA.position.x + CIRCLE_EDGE, G.ARENA.end.x - CIRCLE_EDGE),
		clampf(at.y, G.ARENA.position.y + CIRCLE_EDGE, G.ARENA.end.y - CIRCLE_EDGE))


## GREEK FIRE: blast `s` leaves a burning patch at its centre, kept on the floor: a circle of kind Spells.CIRCLE_FIRE
## of `patch_r` px times THE EMPRESS's area, read at the blast (her card taken later widens no patch laid), that
## burns `patch_dmg` on every foe in it each `patch_tick` s from Spells.RUNE_ARM for `patch_life` s, and never pulls.
## Patches are never merged or capped: overlapping ones, one wizard's or several, each burn. Its EV_RUNE is the
## view's. A blast of any row without `patch_r` (THUNDERFIRE, a plain FIREBALL) lays none.
static func _lay_patch(w: World, s: World.Shot) -> void:
	var r := Spells.evo_value(s.spell, "patch_r", s.evo, 0.0)
	if r <= 0.0:
		return
	var rn := World.Rune.new()
	rn.pos = _on_floor(s.pos)
	rn.r = r * WorldCasting._area(w.players.get(s.owner))
	rn.life = Spells.evo_value(s.spell, "patch_life", s.evo, 0.0)
	rn.tick = Spells.RUNE_ARM
	rn.tick_every = Spells.evo_value(s.spell, "patch_tick", s.evo, 0.0)
	rn.dmg = Spells.evo_value(s.spell, "patch_dmg", s.evo, 0.0)
	rn.owner = s.owner
	rn.evo = s.evo
	rn.kind = Spells.CIRCLE_FIRE
	w.runes.append(rn)
	w.emit(World.EV_RUNE, rn.pos.x, rn.pos.y, rn.r, s.owner + Spells.evo_bits(s.evo) + 16 * rn.kind)


## WINTER VEIL: one mist (a circle of kind Spells.CIRCLE_VEIL) on every standing wizard whose FROST FAN wears the veil.
## A bit a slot for each such wizard: one lookup a wizard, nothing allocated.
static func _veil_wearers(w: World) -> int:
	var wear := 0
	for p: World.Player in w._plist:
		if p.alive and not p.down and _veil_r(p) > 0.0:
			wear |= 1 << p.slot
	return wear


## Keeps mist `c` on its wizard, at her feet and `veil_r` px times THE EMPRESS's area (both read each step), while
## she wears the veil (her bit in `wear`) and has no other mist on (`worn`). Otherwise it goes on this step (she
## fell, died alone, left or no longer holds it): its life is set to its age, so it never ticks again and the step's
## filter takes it. Returns `worn` with her bit when it stays on.
static func _keep_veil(w: World, c: World.Rune, wear: int, worn: int) -> int:
	if c.age >= c.life:
		return worn
	var bit := 1 << c.owner
	if (wear & bit) == 0 or (worn & bit) != 0:
		c.life = c.age
		return worn
	var p: World.Player = w.players[c.owner]
	c.pos = p.pos
	c.r = _veil_r(p) * WorldCasting._area(p)
	return worn | bit


## The radius of the mist wizard `p`'s FROST FAN wears (WINTER VEIL's veil_r), 0 when it wears none.
static func _veil_r(p: World.Player) -> float:
	return Spells.evo_value(World.SP_FROST, "veil_r", Upgrades.evo_of(p.upgrades, World.SP_FROST), 0.0)


## A new mist on wizard `p` (see _keep_veil), and its EV_RUNE: it lasts while she wears it, its first tick
## Spells.RUNE_ARM away. She gets one each time she stands with the veil and has none: when she takes it, rises, gets
## up or comes back.
static func _lay_veil(w: World, p: World.Player) -> void:
	var evo := Upgrades.evo_of(p.upgrades, World.SP_FROST)
	var rn := World.Rune.new()
	rn.pos = p.pos
	rn.r = _veil_r(p) * WorldCasting._area(p)
	rn.life = INF
	rn.tick = Spells.RUNE_ARM
	rn.tick_every = Spells.evo_value(World.SP_FROST, "veil_tick", evo, 0.0)
	rn.dmg = Spells.evo_value(World.SP_FROST, "veil_dmg", evo, 0.0)
	rn.owner = p.slot
	rn.evo = evo
	rn.kind = Spells.CIRCLE_VEIL
	w.runes.append(rn)
	w.emit(World.EV_RUNE, rn.pos.x, rn.pos.y, rn.r, p.slot + Spells.evo_bits(evo) + 16 * rn.kind)


## Circles age, tick damage on every enemy standing in them each `tick_every` s (a mist also slows them: _veil_tick)
## and (the Seal of Solomon) pull enemies in. In the same pass each mist is kept on its wizard (_keep_veil); after it,
## a wizard who wears the veil with no mist on gets one (_lay_veil), which ages and ticks from the next step. So a
## step in which nobody wears the veil pays a lookup a wizard and a kind test a circle for it.
static func _update_runes(w: World, dt: float) -> void:
	var wear := _veil_wearers(w)
	var worn := 0 # a bit a slot: her mist is on
	w.stat_src = World.SP_RUNE
	var lights := false
	for c: World.Rune in w.runes:
		if c.kind == Spells.CIRCLE_VEIL:
			worn = _keep_veil(w, c, wear, worn)
		c.age += dt
		if c.kind == Spells.CIRCLE_CANDLE:
			lights = true
			_vigil(w, c)
		if c.pull > 0.0:
			_pull_in(w, c, dt)
		c.tick -= dt
		if c.tick > 0.0 or c.age > c.life:
			continue
		c.tick += c.tick_every
		w.stat_src = _circle_source(c.kind)
		if c.kind == Spells.CIRCLE_VEIL:
			_veil_tick(w, c)
			continue
		for e: World.Enemy in w._query(c.pos, c.r + World.CELL * 0.5):
			if e.pos.distance_to(c.pos) <= c.r + e.r * 0.5:
				WorldEnemies._damage_enemy(w, e, c.dmg, c.owner, Vector2.ZERO)
	if worn != wear:
		for p: World.Player in w._plist:
			if (wear & ~worn & (1 << p.slot)) != 0:
				_lay_veil(w, p)
	if lights:
		_light_heals(w, dt)


## The Seal of Solomon: circle `c` draws every foe within Spells.SEAL_REACH times its radius towards its centre, its
## `pull` px a second times the foe's heft (WorldEnemies._heft), never past the centre. The foes in the cells round it
## are walked in place (World._query's cells and order, no list made): with a seal or more on every wizard this loop
## was a third of a step at the enemy cap.
static func _pull_in(w: World, c: World.Rune, dt: float) -> void:
	var reach := c.r * Spells.SEAL_REACH
	var at := c.pos
	var pull := c.pull
	var y0 := floori((at.y - reach) / World.CELL)
	var y1 := floori((at.y + reach) / World.CELL)
	for x: int in range(floori((at.x - reach) / World.CELL), floori((at.x + reach) / World.CELL) + 1):
		for y: int in range(y0, y1 + 1):
			var cell: Variant = w._grid.get(Vector2i(x, y))
			if cell == null:
				continue
			for e: World.Enemy in cell:
				if e.dead or e.entering:
					continue
				var to := at - e.pos
				var d := to.length()
				if d > reach or d < 1.0:
					continue
				var heft: float = Bestiary.KINDS[e.type][Bestiary.K_HEFT]
				e.pos += to / d * minf(d, pull * heft * dt)


## The source a circle's ticks are credited to (World.stat_src): its spell. GREEK FIRE's patch is FIREBALL's damage
## and WINTER VEIL's mist FROST FAN's, as every evolution's damage is its spell's.
static func _circle_source(kind: int) -> int:
	match kind:
		Spells.CIRCLE_CANDLE:
			return World.SP_CANDLE
		Spells.CIRCLE_FIRE:
			return World.SP_FIRE
		Spells.CIRCLE_VEIL:
			return World.SP_FROST
	return World.SP_RUNE


## A mist's tick: every foe inside is hit as by a shard of the fan (WorldCastBolts._frost_hit: the fan's own slow,
## which overwrites and is taken back from a foe the hit cannot touch) for the mist's damage. THE EMPRESS, who widens
## it, is credited once a tick while she does, never once a foe.
static func _veil_tick(w: World, c: World.Rune) -> void:
	var slow := Spells.bolt_value(World.SP_FROST, "slow", c.evo, 0.0)
	if WorldCasting._area(w.players.get(c.owner)) > 1.0:
		w.record.use("empress", c.owner)
	for e: World.Enemy in w._query(c.pos, c.r + World.CELL * 0.5):
		if e.pos.distance_to(c.pos) <= c.r + e.r * 0.5:
			WorldCastBolts._frost_hit(w, e, slow, c.dmg, c.owner, Vector2.ZERO)


## A vigil candle's light: every standing hero inside it (the caster too) casts faster for Spells.VIGIL_AFTER s.
static func _vigil(w: World, c: World.Rune) -> void:
	if c.age > c.life:
		return
	for q: World.Player in w._plist:
		if q.alive and not q.down and q.pos.distance_to(c.pos) <= c.r:
			q.vigil = Spells.VIGIL_AFTER


## Seconds between the hearts `p`'s lights heal (the priest's HOLY LIGHT, else CONSECRATION), 0 when they heal none.
static func _heal_every(p: World.Player) -> float:
	if p.class_weapon == World.SP_CANDLE and Classes.skin_value(p.skin, "heal_every") > 0.0:
		return Classes.skin_value(p.skin, "heal_every")
	var evo := Upgrades.evo_of(p.upgrades, World.SP_CANDLE)
	if evo > 0:
		return Spells.evo_value(World.SP_CANDLE, "heal_every", evo, 0.0)
	return 0.0


## Lights that heal: while a healer has a light burning her timer runs; once it is due, the most hurt standing hero
## inside one of her lights (fewest hearts, then the lower slot) heals (HOLY LIGHT's `heal`, else one heart).
static func _light_heals(w: World, dt: float) -> void:
	for p: World.Player in w._plist:
		var every := _heal_every(p)
		if every <= 0.0:
			continue
		var best: World.Player = null
		var burning := false
		for c: World.Rune in w.runes:
			if c.kind != Spells.CIRCLE_CANDLE or c.owner != p.slot or c.age > c.life:
				continue
			burning = true
			for q: World.Player in w._plist:
				if q.alive and not q.down and q.hp < q.max_hp and q.pos.distance_to(c.pos) <= c.r \
						and (best == null or q.hp < best.hp or (q.hp == best.hp and q.slot < best.slot)):
					best = q
		if not burning:
			continue
		p.light_heal_t = minf(every, p.light_heal_t + dt)
		if best == null or p.light_heal_t < every:
			continue
		p.light_heal_t = 0.0
		var hearts := int(Classes.skin_value(p.skin, "heal", 1.0)) if p.class_weapon == World.SP_CANDLE else 1
		var got := mini(maxi(1, hearts), best.max_hp - best.hp)
		best.hp += got
		w.emit(World.EV_HEAL, best.pos.x, best.pos.y - 6, best.slot, got)
