class_name WorldCastHex
extends RefCounted
## Hex casts for World: the "hex" caster (HEX and its evolution EVIL EYE), the hex a foe holds, its jump when the foe
## dies and EVIL EYE's burst. Static helpers; the first argument is the World (or the foe, for the hex's own fields).
##
## A hex lives on its foe: World.Enemy.hex_t, hex_mul, hex_slot, hex_jumps, hex_evo, with World.ST_HEXED in `status`
## exactly while hex_t runs. WorldEnemies._taken_mul reads its share (the one place it is read), _update_enemy counts
## its time down, and _kill_enemy hands a hexed foe's death to _hex_died. A foe that leaves the field another way (a
## bloat's pop and a coffin's hatching, a boss leaving or clearing the field, THE ASCENSION, a shard's end) takes its
## hex with it: no burst, no jump.

## What an EV_HEX is: its b is the owner's slot + Spells.evo_bits(evolution id) + HEX_KIND_STEP x one of these.
const HEX_THROW := 0
const HEX_JUMP := 1
const HEX_BURST := 2
const HEX_KIND_STEP := 16


## Where a hex of `sp` is thrown: the unit vector from her feet to the toughest foe within its `range` of them
## (WorldCasting._toughest_enemy: the aim stick never steers a hex, and THE EMPRESS does not widen its range), RIGHT
## for a foe on her feet, ZERO when there is none (the hex waits, ready: WorldCasting._auto_cast).
static func _hex_dir(w: World, p: World.Player, sp: int, lv: int, evo: int) -> Vector2:
	var foe := WorldCasting._toughest_enemy(w, p.pos, Spells.level_value(sp, "range", lv, evo))
	if foe == null:
		return Vector2.ZERO
	var to := foe.pos - p.pos
	return to.normalized() if to.length_squared() > 0.0 else Vector2.RIGHT


## "hex": a curse thrown at the toughest foe within the hex's `range` of her; it has no flight and lands at once. The
## hex is laid first (_lay_hex: `n` jumps, THE STAR's in it, her level's share `taken` and the row's time `life`,
## evolution `evo`), then the throw deals `dmg` with no shove (a guard's shield never stops a curse), raised by the hex
## it has just laid, so a throw that slays its foe makes the hex act at once (_hex_died). Returns `n` when its hex took
## the foe, 0 when the foe kept a hex with a larger share or no foe is in range (THE STAR is credited only for jumps
## she added to a hex that holds).
static func _cast_hex(w: World, p: World.Player, sp: int, lv: int, evo: int, _dir: Vector2, tip: Vector2, n: int, dmg: float) -> int:
	var foe := WorldCasting._toughest_enemy(w, p.pos, Spells.level_value(sp, "range", lv, evo))
	if foe == null:
		return 0
	var took := _lay_hex(foe, Spells.level_value(sp, "taken", lv, evo), p.slot, n, evo, Spells.level_value(sp, "life", lv, evo))
	w.emit(World.EV_HEX, foe.pos.x, foe.pos.y, Vector3(tip.x, tip.y, 0.0), p.slot + Spells.evo_bits(evo) + HEX_KIND_STEP * HEX_THROW)
	w.record.use(_hex_key(sp, evo), p.slot)
	WorldEnemies._damage_enemy(w, foe, dmg, p.slot, Vector2.ZERO)
	return n if took else 0


## Lays a hex on `e`. A foe with no hex, or with one whose share is the same or smaller, takes the new hex whole (its
## share, owner `slot`, `jumps`, evolution `evo` and time `life`); a hex with a larger share stays whole and only its
## time starts again. Shares never add. Returns true when the new hex took the foe.
static func _lay_hex(e: World.Enemy, share: float, slot: int, jumps: int, evo: int, life: float) -> bool:
	if e.hex_t > 0.0 and e.hex_mul > share:
		e.hex_t = life
		return false
	e.hex_t = life
	e.hex_mul = share
	e.hex_slot = slot
	e.hex_jumps = jumps
	e.hex_evo = evo
	e.status |= World.ST_HEXED
	return true


## Lifts the hex off `e`: every field back to its default, World.ST_HEXED cleared (its time ran out, or it died).
static func _lift_hex(e: World.Enemy) -> void:
	e.hex_t = 0.0
	e.hex_mul = 0.0
	e.hex_slot = -1
	e.hex_jumps = 0
	e.hex_evo = 0
	e.status &= ~World.ST_HEXED


## A foe that held a hex has died (WorldEnemies._kill_enemy, before an elite's or a boss's own death acts): its hex is
## lifted, then EVIL EYE's burst goes off (an evolution with a `burst_share`), then the hex jumps to a foe the burst
## left alive. A foe the burst slays bursts in turn only when a hex of EVIL EYE held it, and at most once (it is dead
## before it bursts). The owner's THE EMPRESS widens both (a seat that left: their plain reach).
static func _hex_died(w: World, e: World.Enemy) -> void:
	var slot := e.hex_slot
	var evo := e.hex_evo
	var jumps := e.hex_jumps
	var share := e.hex_mul
	_lift_hex(e)
	var area := WorldCasting._area(w.players.get(slot))
	var burst := Spells.evo_value(World.SP_HEX, "burst_share", evo, 0.0)
	if burst > 0.0:
		_hex_burst(w, e, slot, evo, burst, area)
	if jumps > 0:
		_hex_jump(w, e, slot, evo, share, jumps - 1, area)


## EVIL EYE's burst at slain foe `e`: every other living foe whose body is within `burst_r` x `area` px of it takes
## `share` of e's full health, at most `burst_max`, once, as a hit of the hex's owner `slot` (her multipliers and a hex
## on that foe raise it) with a shove away from `e`. It goes off at once, inside the death, and is HEX's damage:
## World.stat_src is put back afterwards, as the burst may go off inside another spell's loop of hits.
static func _hex_burst(w: World, e: World.Enemy, slot: int, evo: int, share: float, area: float) -> void:
	var reach := Spells.evo_value(World.SP_HEX, "burst_r", evo, 0.0) * area
	var dmg := minf(share * e.maxhp, Spells.evo_value(World.SP_HEX, "burst_max", evo, INF))
	var was := w.stat_src
	w.stat_src = World.SP_HEX
	w.emit(World.EV_HEX, e.pos.x, e.pos.y, Vector3(e.pos.x, e.pos.y, reach), slot + Spells.evo_bits(evo) + HEX_KIND_STEP * HEX_BURST)
	for o: World.Enemy in w._query(e.pos, reach + World.CELL): # a boss is wider than half a cell
		if not o.dead and o.pos.distance_to(e.pos) <= reach + o.r:
			WorldEnemies._damage_enemy(w, o, dmg, slot, (o.pos - e.pos).normalized() * Spells.BLAST_KNOCK)
	w.stat_src = was


## The hex of slain foe `e` jumps to the nearest other living foe, centre to centre, strictly within the row's `jump`
## x `area` px of it, that holds no hex (dead, entering and faded foes are passed over; a tie goes to the first
## w._query returns), with `jumps` jumps left, the row's full time and the same share, owner and evolution. A jump deals
## no damage; with no foe in reach the hex is gone.
static func _hex_jump(w: World, e: World.Enemy, slot: int, evo: int, share: float, jumps: int, area: float) -> void:
	var reach := Spells.level_value(World.SP_HEX, "jump", Spells.MAX_LEVEL, evo) * area
	var best: World.Enemy = null
	var bd := reach * reach
	for o: World.Enemy in w._query(e.pos, reach):
		if o.dead or o.entering or o.hex_t > 0.0 or WorldEnemies._faded(w, o):
			continue
		var d := o.pos.distance_squared_to(e.pos)
		if d < bd:
			bd = d
			best = o
	if best == null:
		return
	_lay_hex(best, share, slot, jumps, evo, Spells.level_value(World.SP_HEX, "life", Spells.MAX_LEVEL, evo))
	w.emit(World.EV_HEX, best.pos.x, best.pos.y, Vector3(e.pos.x, e.pos.y, 0.0), slot + Spells.evo_bits(evo) + HEX_KIND_STEP * HEX_JUMP)
	w.record.use(_hex_key(World.SP_HEX, evo), slot)


## The use counter a hex credits at its throw and at each jump: its spell's row, or its evolution's (`w_hex`, `e_hex`).
static func _hex_key(sp: int, evo: int) -> String:
	return Upgrades.key(Upgrades.evo_entry(sp, evo) if evo > 0 else Upgrades.weapon_entry(sp))
