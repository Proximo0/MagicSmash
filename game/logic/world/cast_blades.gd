class_name WorldCastBlades
extends RefCounted
## SPIRIT BLADES and DANSE MACABRE for World (content list § 38, § 40), and the blades an ORBIT pickup lends (§ 51):
## the World's spell objects (World.objects, snapshot()["o"]: docs/stage3_brief.md § 4.7). Static helpers; the first
## argument is the World.
##
## The blades are never cast (WorldCasting.ALWAYS_OUT): every step she stands and holds the spell (or an ORBIT's
## lend), _update_blades turns her ring and cuts what it touches; no cooldown, no target, no aim. Her first ring holds
## the spell's count, then THE STAR's missiles, then the lent blades, evenly spaced at `r` px times THE EMPRESS's area
## round a centre `lift` px above her feet; DANSE MACABRE adds a second ring (`n2` plus THE STAR's) at `r2` turning the
## other way. Both turn once each `spin` s times what her cooldowns are multiplied by (_turn_mul). A blade touches a
## foe within its body plus `edge` px; a touched foe that may be hurt is cut (the spell's damage, a push of `knock`
## px/s away from the ring's centre) unless her seat cut it less than `cd` s ago: Enemy.blade_next, one timer a seat
## for both rings and the lend. Without the spell an ORBIT's lend is a ring of its own at the spell's level 1.


## One step of wizard `p`'s blades (WorldPlayers._update_player, after she moved and cast, while she stands): makes
## her objects when a ring's count changed, moves them, and cuts each foe they touch (none at the game over).
static func _update_blades(w: World, p: World.Player, dt: float) -> void:
	_drop_left(w)
	var sp := World.SP_BLADES
	var lv := Upgrades.weapon_level(p.upgrades, sp)
	var lent := int(w.tune.orbit_blades) if p.orbit > 0.0 else 0
	if lv <= 0 and lent <= 0:
		if not p.blades.is_empty():
			_drop_blades(w, p.slot) # the lend ended
		return
	var evo := Upgrades.evo_of(p.upgrades, sp) if lv > 0 else 0
	var at := maxi(lv, 1) # a lend alone: the spell's level 1 numbers
	var own := Spells.count(sp, at, evo) if lv > 0 else 0
	var star := WorldCasting._missiles(p) if lv > 0 else 0 # THE STAR adds to her rings, never to a lend
	var n2 := int(Spells.evo_value(sp, "n2", evo, 0.0))
	var m1 := own + star + lent
	var m2 := n2 + star if n2 > 0 else 0
	if p.blades.size() != m1 + m2 or p.blades[m1 - 1].ring != 1 or (m2 > 0 and p.blades[m1].ring != 2):
		_make_blades(w, p, m1, m2)
	var together := WorldCasting._lovers_near(w, p)
	var mul := _turn_mul(w, p, together)
	var turn := Spells.level_value(sp, "spin", at, evo) * mul * WorldCasting._skin_mul(p, sp, "cd_mul")
	p.orbit_ang = fposmod(p.orbit_ang + TAU * dt / turn, TAU)
	var area := WorldCasting._area(p)
	var r1 := Spells.level_value(sp, "r", at, evo) * area
	var r2 := Spells.evo_value(sp, "r2", evo, 0.0) * area
	var c := p.pos + Vector2(0, -Spells.level_value(sp, "lift", at, evo))
	var step1 := TAU / m1
	var step2 := TAU / m2 if m2 > 0 else 0.0
	for i: int in range(m1 + m2):
		var o: WorldEntities.SpellObject = p.blades[i]
		var j := i - m1
		o.a = fposmod(p.orbit_ang + i * step1, TAU) if i < m1 else fposmod(-p.orbit_ang + j * step2, TAU)
		o.b = r1 if i < m1 else r2
		o.pos = c + Vector2(cos(o.a), sin(o.a)) * o.b
		o.evo = evo
		o.star = (i >= own and i < own + star) if i < m1 else j >= n2
		o.lent = i >= own + star and i < m1
		if o.t >= 0.0:
			o.t += dt
	if w.phase == World.PH_GAMEOVER:
		return
	var edge := Spells.level_value(sp, "edge", at, evo)
	# Every foe's body is at most half a cell (Bestiary K_R): the cells walked and the hole in the middle allow for it.
	var outer := maxf(r1, r2) + edge + World.CELL * 0.5
	var hole := maxf(0.0, r1 - edge - World.CELL * 0.5)
	var outer2 := outer * outer
	var hole2 := hole * hole
	var rest := Spells.cooldown(sp, at, evo)
	var dmg := Spells.damage(sp, at, evo) * WorldCasting._skin_mul(p, sp, "dmg_mul")
	var knock := Spells.level_value(sp, "knock", at, evo) * WorldCasting._skin_mul(p, sp, "knock_mul")
	var slot := p.slot
	var now := w.time
	var phase := p.orbit_ang
	var blades := p.blades
	var cuts := 0
	var stars := 0
	var echoed := WorldCastEcho.every(p) > 0 # THE HIGH PRIESTESS: every 4th / 3rd / 2nd touch cuts twice
	# The grid's cells round her rings, walked in place in World._query's order (no copy of the crowd a step). A foe
	# resting from her blades is the commonest by the rings, so that is the first test; the rare ones last.
	var x1 := floori((c.x + outer) / World.CELL)
	var y0 := floori((c.y - outer) / World.CELL)
	var y1 := floori((c.y + outer) / World.CELL)
	for x: int in range(floori((c.x - outer) / World.CELL), x1 + 1):
		for y: int in range(y0, y1 + 1):
			var cell: Variant = w._grid.get(Vector2i(x, y))
			if cell == null:
				continue
			for e: World.Enemy in cell:
				if e.blade_next.size() > slot and now < e.blade_next[slot]:
					continue
				var ep := e.pos
				var v := ep - c
				var d2 := v.length_squared()
				if d2 > outer2 or d2 < hole2:
					continue
				var reach := e.r + edge
				var d := sqrt(d2)
				var near1 := absf(d - r1) < reach
				var near2 := m2 > 0 and absf(d - r2) < reach
				if not (near1 or near2):
					continue
				# The blade of each ring nearest the foe's angle is the nearest one: only it can touch first.
				var th := atan2(v.y, v.x)
				var hit: WorldEntities.SpellObject = null
				if near1:
					var o1: WorldEntities.SpellObject = blades[posmod(roundi(fposmod(th - phase, TAU) / step1), m1)]
					if o1.pos.distance_squared_to(ep) < reach * reach:
						hit = o1
				if hit == null and near2:
					var o2: WorldEntities.SpellObject = blades[m1 + posmod(roundi(fposmod(th + phase, TAU) / step2), m2)]
					if o2.pos.distance_squared_to(ep) < reach * reach:
						hit = o2
				if hit == null or e.dead or e.entering or WorldEnemies._faded(w, e):
					continue
				# The timer starts at the touch, even when the foe's brain lets nothing through (Brains.filter_damage).
				if e.blade_next.size() <= slot:
					e.blade_next.resize(maxi(G.MAX_PLAYERS, slot + 1))
				e.blade_next[slot] = now + rest
				hit.t = 0.0
				cuts += 1
				if hit.star:
					stars += 1
				w.stat_src = sp
				var push := v / d * knock if d > 0.0 else Vector2.ZERO
				WorldEnemies._damage_enemy(w, e, dmg, slot, push)
				if echoed:
					WorldCastEcho._after_cut(w, p, e, dmg, push)
	if cuts <= 0:
		return
	# The arcana are credited at a cut (docs/stage3_brief.md § 4.4): once a step, by the cuts that qualify.
	if stars > 0:
		w.record.use("star", slot, stars)
	if area > 1.0:
		w.record.use("empress", slot, cuts)
	if mul < _turn_mul(w, p, together, false):
		w.record.use("quick", slot, cuts)
	if together:
		w.record.use("lovers", slot, cuts)


## What each of `p`'s cooldowns is multiplied by now, exactly as WorldCasting._auto_cast makes it: haste, the staff's
## focus, the cast-speed bonuses (THE LOVERS, with its test `together` made, and a vigil candle), THE MAGICIAN (left
## out with `with_quick` false: the test that credits him), the cast floor and tune.spell_cd_mul. Her blades turn once
## each `spin` s times this. test_cast_blades holds it to _auto_cast's.
static func _turn_mul(w: World, p: World.Player, together: bool, with_quick: bool = true) -> float:
	var haste: float = w.tune.haste_rate_mul if p.haste > 0.0 else 1.0
	var focus: float = 1.0 - p.armor[Loot.ST_FOCUS]
	var speed: float = 1.0 + WorldCasting._speed_bonus(p, together)
	var quick := Upgrades.cast_mul(p.upgrades) if with_quick else 1.0
	return maxf(Spells.CAST_FLOOR, haste * quick * focus / speed) * w.tune.spell_cd_mul


## An ORBIT pickup taken (WorldDrops._collect): tune.orbit_blades more blades for tune.orbit_time s from now. One taken
## while a lend lasts starts the time again and lends no more.
static func _lend_orbit(w: World, p: World.Player) -> void:
	p.orbit = w.tune.orbit_time


## Her objects anew: `m1` blades of her first ring, then `m2` of the second, at the end of World.objects.
static func _make_blades(w: World, p: World.Player, m1: int, m2: int) -> void:
	_drop_blades(w, p.slot)
	for i: int in range(m1 + m2):
		var o := WorldEntities.SpellObject.new()
		o.kind = World.O_BLADE
		o.owner = p.slot
		o.ring = 1 if i < m1 else 2
		p.blades.append(o)
		w.objects.append(o)


## Takes every object of seat `slot` out of World.objects: she fell, died, or her lend ended with no spell.
static func _drop_blades(w: World, slot: int) -> void:
	var p: World.Player = w.players.get(slot)
	if p != null:
		p.blades.clear()
	if not w.objects.is_empty():
		w.objects = w.objects.filter(func(o: WorldEntities.SpellObject) -> bool: return o.owner != slot)


## Drops the objects of a seat that left (World.remove_player): the seated wizards' blades add up to World.objects
## unless one left with hers, so a step without a leaver costs one sum.
static func _drop_left(w: World) -> void:
	if _held(w) != w.objects.size():
		w.objects = w.objects.filter(func(o: WorldEntities.SpellObject) -> bool: return w.players.has(o.owner))


## How many blades the seated wizards hold.
static func _held(w: World) -> int:
	var n := 0
	for q: World.Player in w._plist:
		n += q.blades.size()
	return n


## snapshot()["o"]: World.O_FLOATS floats an object, in World.objects' order: kind, owner, x, y, a, b, t, evolved
## (SpellObject). A seat that left shows none, before the next step drops them.
static func snapshot_objects(w: World) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if w.objects.is_empty():
		return out
	var left := _held(w) != w.objects.size()
	for o: WorldEntities.SpellObject in w.objects:
		if left and not w.players.has(o.owner):
			continue
		out.append_array([o.kind, o.owner, o.pos.x, o.pos.y, o.a, o.b, o.t, o.evo])
	return out
