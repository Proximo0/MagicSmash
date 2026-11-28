class_name WorldCastEcho
extends RefCounted
## THE HIGH PRIESTESS for World (content list § 39): every 4th / 3rd / 2nd cast of each of her spells, counted per
## spell, is cast again Spells.ECHO_DELAY s later (WorldCasting._cast, from where she stands then, along the first
## cast's aim, at its level, evolution and THE STAR's missiles); every such touch of her SPIRIT BLADES, which are never
## cast, cuts its foe a second time. The waiting echoes are World.echoes (in the state hash); an echo never counts
## toward the next one, and one still waiting when she falls, leaves or the run ends is dropped. What an echo sends is
## marked for the view (Shot.echo: World.SHOT_ECHO in the snapshot's shot owner column; Rune.echo: Spells.ECHO_MARK on
## its kind) and its events sit between two EV_ECHO events (World.echoing). Static helpers; the first argument is the
## World.


## The casts between her echoes at her level (4 / 3 / 2), 0 without the card or with no wizard (a seat that left).
static func every(p: World.Player) -> int:
	if p == null:
		return 0
	return int(Upgrades.value(p.upgrades, Upgrades.PRIESTESS, 0.0))


## Counts one cast (or touch) of spell `sp` by `p` holding the card at `every`: true when it is the one that echoes.
static func _tally(p: World.Player, sp: int, every_n: int) -> bool:
	if p.echo_n.size() < Spells.COUNT:
		p.echo_n.resize(Spells.COUNT)
	p.echo_n[sp] += 1
	if p.echo_n[sp] < every_n:
		return false
	p.echo_n[sp] = 0
	return true


## A cast of `sp` was just made (WorldCasting._auto_cast): counts it, and queues its echo when it is the one.
static func _after_cast(w: World, p: World.Player, sp: int, lv: int, evo: int, dir: Vector2) -> void:
	var n := every(p)
	if n <= 0 or not WorldCasting.CASTS.has(Spells.cast_kind(sp)) or not _tally(p, sp, n):
		return
	var j := WorldEntities.EchoJob.new()
	j.due = w.time + Spells.ECHO_DELAY
	j.slot = p.slot
	j.sp = sp
	j.lv = lv
	j.evo = evo
	j.dir = dir
	j.more = WorldCasting._missiles(p)
	w.echoes.append(j)


## A touch of her blades cut foe `e` for `dmg` pushing it `knock` (WorldCastBlades): counts it and, when it is the one,
## queues the second cut. A foe the first cut slew is cut no more.
static func _after_cut(w: World, p: World.Player, e: World.Enemy, dmg: float, knock: Vector2) -> void:
	var n := every(p)
	if n <= 0 or not _tally(p, World.SP_BLADES, n) or e.dead:
		return
	var j := WorldEntities.EchoJob.new()
	j.due = w.time + Spells.ECHO_DELAY
	j.slot = p.slot
	j.sp = World.SP_BLADES
	j.foe = e.id
	j.who = e
	j.dmg = dmg
	j.knock = knock
	w.echoes.append(j)


## The echoes that fall due this step are made, in the order queued; the others wait. A wizard who fell, left or is
## no more drops hers; the game over drops all.
static func _update_echoes(w: World) -> void:
	if w.echoes.is_empty():
		return
	var wait: Array[WorldEntities.EchoJob] = []
	var due: Array[WorldEntities.EchoJob] = []
	for j: WorldEntities.EchoJob in w.echoes:
		if w.phase == World.PH_GAMEOVER:
			break
		if j.due <= w.time:
			due.append(j)
		else:
			wait.append(j)
	w.echoes = wait
	for j: WorldEntities.EchoJob in due:
		var p: World.Player = w.players.get(j.slot)
		if p == null or not p.alive or p.down:
			continue
		if j.foe >= 0:
			_second_cut(w, p, j)
		else:
			_recast(w, p, j)


## The cast again: the same call as the first (WorldCasting._cast), its shots and circles marked as an echo's.
static func _recast(w: World, p: World.Player, j: WorldEntities.EchoJob) -> void:
	var tip := p.pos + Vector2(0, -7) + j.dir * WorldCasting.STAFF_REACH
	var shots_before := w.shots.size()
	var runes_before := w.runes.size()
	w.echoing = true
	w.emit(World.EV_ECHO, tip.x, tip.y, j.sp, j.slot)
	WorldCasting._cast(w, p, j.sp, j.lv, j.evo, j.dir, j.more)
	for i: int in range(shots_before, w.shots.size()):
		w.shots[i].echo = true
	for i: int in range(runes_before, w.runes.size()):
		w.runes[i].echo = true
	w.emit(World.EV_ECHO, tip.x, tip.y, -1, j.slot)
	w.echoing = false
	w.record.use("priestess", j.slot)


## The second cut of her blades: the same damage and push on the same foe, if it still stands and may be hurt.
static func _second_cut(w: World, p: World.Player, j: WorldEntities.EchoJob) -> void:
	var e := j.who
	if e == null or e.dead or e.entering or WorldEnemies._faded(w, e):
		return
	w.stat_src = j.sp
	WorldEnemies._damage_enemy(w, e, j.dmg, p.slot, j.knock)
	w.emit(World.EV_ECHO, e.pos.x, e.pos.y, j.sp, p.slot + Spells.ECHO_MARK)
	w.record.use("priestess", p.slot)
