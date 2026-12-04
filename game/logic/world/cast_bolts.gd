class_name WorldCastBolts
extends RefCounted
## Bolt casts for World: the "bolt" caster, shots in flight (homing, bursting), what a shot does on a hit
## (frost, splinters, blasts). Static helpers; the first argument is the World.


## "bolt": `n` projectiles from `tip`, THE STAR's missiles among them (WorldCasting._missiles). The spell's own bolts
## fan `spread` apart along `dir`, each nudged by the row's jitter; each of THE STAR's flies at a foe of its own when
## one is in reach (_star_aims), and one with nobody to seek joins the fan as one of its outer bolts (a wider fan, as
## before). Her missiles are marked (Shot.star). LODESTAR's bolts, hers among them, hunt the cast's prey (Shot.tgt,
## _hunt). Returns `n`, every one sent.
static func _cast_bolts(w: World, p: World.Player, sp: int, _lv: int, evo: int, dir: Vector2, tip: Vector2, n: int, dmg: float) -> int:
	var spread := Spells.stat(sp, "spread")
	var speed := Spells.stat(sp, "speed")
	var jitter := Spells.bolt_value(sp, "jitter", evo, 0.0)
	var pierce := int(Spells.bolt_value(sp, "pierce", evo, 0.0))
	# A class skin's range (the LONGBOW) stretches the flight; every other bolt flies its row's life.
	var reach := Classes.skin_value(p.skin, "range") if sp == p.class_weapon else 0.0
	# LODESTAR: the whole cast hunts the one toughest foe in `hunt` px of the staff, found once here, not once a bolt;
	# THE STAR's missiles too, once they leave the staff for the foes of their own they are aimed at.
	var hunt := Spells.evo_value(sp, "hunt", evo, 0.0)
	var prey: World.Enemy = WorldCasting._toughest_enemy(w, tip, hunt, true) if hunt > 0.0 else null
	var missiles := mini(WorldCasting._missiles(p), n)
	var aims := _star_aims(w, sp, evo, dir, tip, n - missiles, missiles, reach if reach > 0.0 else speed * Spells.stat(sp, "life"))
	var fan := n - aims.size()
	for i in fan:
		var a := (i - (fan - 1) * 0.5) * spread
		if jitter > 0.0:
			a += w.rng.randf_range(-jitter, jitter)
		var s := _shot(w, p.slot, sp, evo, tip, dir.rotated(a) * speed, dmg, pierce)
		s.star = _fan_rank(i, fan) < missiles - aims.size()
		if reach > 0.0:
			s.life = reach / speed
		s.tgt = prey
	for aim: Vector2 in aims:
		var s := _shot(w, p.slot, sp, evo, tip, aim * speed, dmg, pierce)
		s.star = true
		if reach > 0.0:
			s.life = reach / speed
		s.tgt = prey
	return n


## Bolt `i` of a fan of `fan`, ranked from its edges in: the outer pair 0 and 1, the next pair 2 and 3, and so on (the
## middle bolt of an odd fan last). THE STAR's missiles with nobody to seek are the fan's outer bolts.
static func _fan_rank(i: int, fan: int) -> int:
	var edge := mini(i, fan - 1 - i)
	return 2 * edge + (1 if i > fan - 1 - i else 0)


## Where THE STAR's `missiles` of one volley of `sp` fly: a unit direction for each that has a foe of its own, the
## nearest foes to the staff's `tip` first, one each, within tune.star_seek_range and the bolt's `flight` (px), and
## outside the cone the spell's `own` bolts fly in (their fan along `dir`, its jitter, and the foe's size and the
## bolt's: those foes are the volley's own). Aimed where the foe will be when the bolt gets there. One search for the
## volley, close rings first and wider only while too few are found (as _homing_target, its HOME_RING numbers),
## looking at tune.star_seek_foes foes at most. Shorter than `missiles` when fewer foes are to be had.
static func _star_aims(w: World, sp: int, evo: int, dir: Vector2, tip: Vector2, own: int, missiles: int, flight: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if missiles <= 0:
		return out
	var reach := minf(w.tune.star_seek_range, flight)
	var cone := (own - 1) * 0.5 * Spells.stat(sp, "spread") + Spells.bolt_value(sp, "jitter", evo, 0.0) if own > 0 else -1.0
	var r := Spells.stat(sp, "r")
	var left := int(w.tune.star_seek_foes)
	var found: Array[World.Enemy] = []
	var dist: Array[float] = []
	var ring := minf(reach, Spells.HOME_RING)
	while true:
		found.clear()
		dist.clear()
		for e: World.Enemy in w._query(tip, ring):
			left -= 1
			if left < 0:
				break
			if e.entering or WorldEnemies._faded(w, e):
				continue
			var to := e.pos + Vector2(0, -e.r * 0.8) - tip
			var d := to.length()
			if d > reach or d < 0.01 or absf(to.y) > w.tune.star_seek_height or (ring < reach and d > ring - Spells.HOME_RING_SLACK):
				continue
			if cone >= 0.0 and absf(dir.angle_to(to)) <= cone + asin(minf(1.0, (e.r + r) / d)):
				continue
			var at := dist.size()
			while at > 0 and dist[at - 1] > d:
				at -= 1
			if at >= missiles:
				continue
			found.insert(at, e)
			dist.insert(at, d)
			if found.size() > missiles:
				found.resize(missiles)
				dist.resize(missiles)
		if found.size() >= missiles or ring >= reach or left < 0:
			break
		ring = minf(reach, ring * Spells.HOME_RING_GROW)
	var speed := Spells.stat(sp, "speed")
	for k: int in range(found.size()):
		var e := found[k]
		out.append((e.pos + Vector2(0, -e.r * 0.8) + e.vel * (dist[k] / speed) - tip).normalized())
	return out


## A shot's owner column in the snapshot (World.SHOT_SLOT_MASK and the bits after it): the caster's slot, + SHOT_STAR
## for a missile THE STAR added, + SHOT_WIDE while a splinter flies the stretch THE EMPRESS added to its flight, +
## SHOT_ECHO for a shot an echo of THE HIGH PRIESTESS sent (WorldCastEcho), + SHOT_VOLLEY for an arrow of a class
## level 5 VOLLEY (WorldPlayers._volley).
static func _owner_column(s: World.Shot) -> int:
	return s.owner + (World.SHOT_STAR if s.star else 0) + (World.SHOT_WIDE if s.wide > 0.0 and s.life <= s.wide else 0) \
		+ (World.SHOT_ECHO if s.echo else 0) + (World.SHOT_VOLLEY if s.volley else 0)


static func _shot(w: World, slot: int, sp: int, evo: int, pos: Vector2, vel: Vector2, dmg: float, pierce: int) -> World.Shot:
	var s := World.Shot.new()
	s.pos = pos
	s.vel = vel
	s.spell = sp
	s.evo = evo
	s.kind = Spells.shot_kind(sp, evo)
	s.dmg = dmg
	s.owner = slot
	s.r = Spells.stat(sp, "r")
	s.life = Spells.stat(sp, "life")
	s.pierce = pierce
	s.home = Spells.bolt_value(sp, "home", evo, 0.0)
	s.hunt = Spells.evo_value(sp, "hunt", evo, 0.0)
	if s.home > 0.0 or s.hunt > 0.0:
		s.turn = Spells.bolt_value(sp, "turn", evo, 0.0)
		s.speed = Spells.stat(sp, "speed")
	w.shots.append(s)
	return s


## How far from a shot (px) a foe is looked for in the grid: a foe is at most half a cell wide (Bestiary K_R).
const HIT_REACH := 20.0


## Bolts fly, home in (a row with "home"), hunt (LODESTAR), burst when they run out (a row with "blast") and hit the
## first enemy they touch.
static func _update_shots(w: World, dt: float) -> void:
	var bounds := G.ARENA.grow(4)
	for s in w.shots:
		if s.dead:
			continue
		w.stat_src = s.spell
		s.life -= dt
		if s.home > 0.0:
			var best := _homing_target(w, s, s.home)
			if best:
				var want := (best.pos + Vector2(0, -4) - s.pos).normalized() * s.speed
				s.vel = s.vel.lerp(want, minf(1.0, dt * s.turn)).normalized() * s.speed
		elif s.hunt > 0.0:
			_hunt(w, s, s.hunt, dt)
		s.pos += s.vel * dt
		if s.life <= 0.0 or not bounds.has_point(s.pos):
			s.dead = true
			if Spells.bolt_value(s.spell, "blast", s.evo, 0.0) > 0.0:
				_explode(w, s)
			continue
		# The foes in the cells round it, walked in place (World._query's order, no list made): the first it touches is hit.
		var x1 := floori((s.pos.x + HIT_REACH) / World.CELL)
		var y0 := floori((s.pos.y - HIT_REACH) / World.CELL)
		var y1 := floori((s.pos.y + HIT_REACH) / World.CELL)
		var hit := false
		for x in range(floori((s.pos.x - HIT_REACH) / World.CELL), x1 + 1):
			for y in range(y0, y1 + 1):
				var cell: Variant = w._grid.get(Vector2i(x, y))
				if cell == null:
					continue
				for e: World.Enemy in cell:
					if e.dead or s.hits.has(e.id) or WorldEnemies._faded(w, e):
						continue
					var hit_pos := e.pos + Vector2(0, -e.r * 0.8)
					if s.pos.distance_to(hit_pos) < s.r + e.r + 1.0:
						_shot_hit(w, s, e)
						hit = true
						break
				if hit:
					break
			if hit:
				break


## LODESTAR's bolt `s` turns after its foe (the row's `turn` a second, as STARFALL's stars do). It keeps the foe its cast
## chose until it dies, fades or is `hunt` px away; then it looks round itself for the toughest foe (WorldCasting.
## _toughest_enemy), and when it finds none looks again after Spells.HUNT_LOOK s, so a bolt with nothing to hunt flies
## straight and costs one test a step. The foe is marked hunted (Enemy.lock_tick: the snapshot's STATUS_LOCK).
static func _hunt(w: World, s: World.Shot, hunt: float, dt: float) -> void:
	var e := s.tgt
	if e != null and (e.dead or WorldEnemies._faded(w, e) or e.pos.distance_squared_to(s.pos) > hunt * hunt):
		e = null
		s.tgt = null
		s.look = 0.0
	if e == null:
		s.look -= dt
		if s.look > 0.0:
			return
		e = WorldCasting._toughest_enemy(w, s.pos, hunt, true)
		s.tgt = e
		if e == null:
			s.look = Spells.HUNT_LOOK
			return
	e.lock_tick = w._tick
	var speed := Spells.stat(s.spell, "speed")
	var want := (e.pos + Vector2(0, -4) - s.pos).normalized() * speed
	s.vel = s.vel.lerp(want, minf(1.0, dt * Spells.bolt_value(s.spell, "turn", s.evo, 0.0))).normalized() * speed


## The nearest enemy within `home` of homing shot `s` that it has not hit and that has not faded, or null. It looks
## close by first and widens only when it finds nobody near enough: a foe found well inside a ring is nearer than
## every foe outside it, so the answer (ties too: _query walks the same cells in the same order) is that of one wide
## search, for a fraction of the work in a crowd. One wide search per star per step was most of a step at the enemy
## cap. The grid is a step old, so a ring only counts up to HOME_RING_SLACK short of its edge: a foe that walked in
## since the grid was built is still found.
static func _homing_target(w: World, s: World.Shot, home: float) -> World.Enemy:
	var ring := minf(home, Spells.HOME_RING)
	while true:
		var best: World.Enemy = null
		var bd := home
		for e: World.Enemy in w._query(s.pos, ring):
			if s.hits.has(e.id) or WorldEnemies._faded(w, e):
				continue
			var d := e.pos.distance_to(s.pos)
			if d < bd:
				bd = d
				best = e
		if ring >= home or (best != null and bd <= ring - Spells.HOME_RING_SLACK):
			return best
		ring = minf(home, ring * Spells.HOME_RING_GROW)
	return null


static func _shot_hit(w: World, s: World.Shot, e: World.Enemy) -> void:
	if Spells.bolt_value(s.spell, "blast", s.evo, 0.0) > 0.0:
		s.dead = true
		_explode(w, s)
		return
	var dmg := s.dmg
	# LODESTAR: `big_mul` times the damage to an elite or a boss (EV_LODE: a heavier hit on the screen).
	var big := Spells.evo_value(s.spell, "big_mul", s.evo, 1.0)
	if big > 1.0 and (e.elite or e.flags & Bestiary.F_BOSS):
		dmg *= big
		w.emit(World.EV_LODE, e.pos.x, e.pos.y - e.r * 0.8, 1 if e.flags & Bestiary.F_BOSS else 0, s.owner)
	var slow := Spells.bolt_value(s.spell, "slow", s.evo, 0.0)
	if slow > 0.0:
		if _frost_hit(w, e, slow, dmg, s.owner, s.vel.normalized() * Spells.BOLT_KNOCK):
			w.emit(World.EV_FROST, s.pos.x, s.pos.y, 0, 0)
	else:
		WorldEnemies._damage_enemy(w, e, dmg, s.owner, s.vel.normalized() * Spells.BOLT_KNOCK)
	if Spells.evo_value(s.spell, "burst", s.evo, 0.0) > 0.0:
		_frost_burst(w, s, e)
	if not s.splinter and Spells.evo_value(s.spell, "splinter", s.evo, 0.0) > 0.0:
		_splinter(w, s, e)
	if s.pierce != 0:
		if s.pierce > 0:
			s.pierce -= 1
		s.hits[e.id] = true
	else:
		s.dead = true


## Ossuary Lance: splinters fly sideways (square to the spear, both ways in turn) from the foe it hit, each a
## Spells.SPLINTER_DMG share of the spear's damage; they never hit that foe and never splinter again. Their flight
## (Spells.SPLINTER_LIFE at the spear's speed) is an area THE EMPRESS widens, read at the hit.
static func _splinter(w: World, s: World.Shot, e: World.Enemy) -> void:
	var n := int(Spells.evo_value(s.spell, "splinter", s.evo, 0.0))
	var side := s.vel.orthogonal()
	for i in n:
		var v := side * (1.0 if i % 2 == 0 else -1.0)
		var sp := _shot(w, s.owner, s.spell, s.evo, s.pos, v.rotated((i / 2) * 0.3), s.dmg * Spells.SPLINTER_DMG, 0)
		sp.kind = Spells.shot_kind(s.spell, 0)
		sp.splinter = true
		sp.life = Spells.SPLINTER_LIFE * WorldCasting._area(w.players.get(s.owner))
		sp.wide = sp.life - Spells.SPLINTER_LIFE # her band: the flight she added, its last stretch
		sp.hits[e.id] = true


## Comet Rain: a star that hits bursts into ice, slowing and hurting every other enemy nearby (the burst's radius
## times THE EMPRESS's area, read at the hit; EV_FROST carries it to the view, and the radius without her).
static func _frost_burst(w: World, s: World.Shot, center: World.Enemy) -> void:
	var radius := Spells.evo_value(s.spell, "burst", s.evo, 0.0) * WorldCasting._area(w.players.get(s.owner))
	var band := WorldCasting._band_bits(Spells.evo_value(s.spell, "burst", s.evo, 0.0), WorldCasting._area(w.players.get(s.owner)))
	w.emit(World.EV_FROST, s.pos.x, s.pos.y, radius, s.owner + band if band > 0 else 0)
	for e in w._query(s.pos, radius + 8.0):
		if e == center or e.dead or e.pos.distance_to(s.pos) > radius + e.r:
			continue
		_frost_hit(w, e, Spells.FROST_SLOW, s.dmg * Spells.BURST_DMG, s.owner, (e.pos - s.pos).normalized() * 60.0)


## A frost hit: the slow is on before the damage (a kill by frost counts as frosted: a bloat makes no blast) and is
## taken back when the hit did nothing (a guard's shield, a faded wraith). True when it landed.
static func _frost_hit(w: World, e: World.Enemy, slow: float, dmg: float, slot: int, knock: Vector2) -> bool:
	var was := e.slow
	var hp := e.hp
	e.slow = slow
	WorldEnemies._damage_enemy(w, e, dmg, slot, knock)
	if e.dead or e.hp < hp:
		return true
	e.slow = was
	return false


## A blast: every enemy within the row's blast radius takes the bolt's damage plus a bonus that fades over
## blast_reach; THE EMPRESS's area widens both, read at the hit (EV_EXPLODE carries the radius to the view). An
## evolution with "chain" (Thunderfire) forks lightning from it to the nearest survivor: that reach is not an area.
static func _explode(w: World, s: World.Shot) -> void:
	var area := WorldCasting._area(w.players.get(s.owner))
	var radius := Spells.bolt_value(s.spell, "blast", s.evo, 0.0)
	var reach := Spells.bolt_value(s.spell, "blast_reach", s.evo, radius) * area
	radius *= area
	var bonus := Spells.bolt_value(s.spell, "blast_bonus", s.evo, 0.0)
	w.emit(World.EV_EXPLODE, s.pos.x, s.pos.y, int(radius), s.owner + WorldCasting._band_bits(radius / area, area))
	for e in w._query(s.pos, reach):
		var d = e.pos.distance_to(s.pos)
		if d < radius + e.r:
			WorldEnemies._damage_enemy(w, e, s.dmg + bonus * (1.0 - d / reach), s.owner, (e.pos - s.pos).normalized() * Spells.BLAST_KNOCK)
	var runes_before := w.runes.size()
	WorldCastCircles._lay_patch(w, s)
	if s.echo: # an echoed blast leaves an echoed patch
		for i: int in range(runes_before, w.runes.size()):
			w.runes[i].echo = true
	var jumps := int(Spells.evo_value(s.spell, "chain", s.evo, 0.0))
	if jumps > 0:
		var tgt := WorldCasting._nearest_enemy(w, s.pos, Spells.CHAIN_JUMP_RANGE)
		if tgt:
			WorldCastChain._zap_chain(w, s.owner, s.pos, tgt, jumps, s.dmg * Spells.CHAIN_FALLOFF, Spells.CHAIN_JUMP_RANGE, {}, Vector2.ZERO)
