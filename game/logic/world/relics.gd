class_name WorldRelics
extends RefCounted
## The relics (docs/content_list.md § 55): chest finds that change how she plays, for World. Static helpers; the first
## argument is the World. A wizard's relics live on her Player (`relics`: each one's strength by Loot.RELIC_*, her
## copies' RARITY_MUL joined by the copies rule (stacked: a later copy adds the less the stronger she holds it, toward
## tune.relic_strength_cap); the counters each keeps), a foe's stone and burn on the Enemy (World.ST_STONE, ST_BURNING
## in its status), HYDRA'S TOOTH's fangs in World.fangs. Every number is the Tuning "Relics" group's; a hit is in "foe
## health" (WorldWaves._hp_scale: a goblin has 2) and is hers (WorldEnemies._damage_enemy with her seat: her damage
## counts), credited to SRC_RELIC + the relic. On the horde a foe health is the minute's she found her first copy of
## the relic, each later copy tune.relic_copy_minutes nearer this minute (give), grown tune.relic_hp_growth a minute
## since (unit): it fells a plain foe of the minute it is found and falls behind the horde's enemy_hp_growth after.
## On a boss it is tune.relic_boss_share of the boss's own full health (per_foe_health), whatever the minute, taken
## within the boss's room for hits she did not cast (WorldEnemies.uncast_room, the boss rule).
##
## The hooks, one line each: WorldEnemies._kill_enemy (relic_kill), _damage_enemy (relic_hit), _update_enemy
## (stone_hold), WorldPlayers.hurt_player (relic_hurt), WorldDrops._update_pickups and _collect (obol_pull, relic_gold),
## WorldDrops._chest_item and WorldSatchel.pack (wear), World.step (relics_step: only once anyone holds one),
## World.state_hash (hash_into), World.snapshot (relic_bits, the wizard row's P_RELICS).
##
## Each relic is seen every time it acts: World.EV_RELIC where it acts, a = her seat (+ FIRST the first time this relic
## of hers acts this run: the arena names it), b = Vector3i(Loot.RELIC_*, ACT or END, a detail):
##   MJOLNIR SHARD     ACT at each foe a bolt strikes; detail: the bolt's place in the strike (0 first)
##   MEDUSA'S GAZE     ACT at her as she loses a heart; detail: the foes it turned. END at a foe that wakes; its id
##   PROMETHEUS' COAL  ACT at a foe set burning (or the one its spark leapt to); its id (no event while it burns:
##                     World.ST_BURNING shows it)
##   HUGINN'S FEATHER  ACT at the foe the raven dives at; its id. END where the dive lands; the foe's id, -1 for none
##   ANUBIS' SCALES    ACT at her as she heals; her hearts now
##   CHARON'S OBOL     ACT at her as her gold buys a nova charge; her charges now
##   HYDRA'S TOOTH     ACT at the foe that bursts; its fangs + FANG_STEP x the burst's turn (fang_angle). END at a
##                     fang's hit; the foe's id
##   THE GOLDEN FLEECE ACT where the gilded chest drops (World.PK_CHEST_GILT); 0
## Each is credited (Results.use, credit_key) where its effect lands: a strike, a gaze that turned a foe, a foe lit, a
## dive that struck, a heart, a coin the obol brought from beyond her reach and each charge it bought, a burst, a chest.

const FIRST := 8 # EV_RELIC's a: + this the first time a relic of hers acts this run
const ACT := 0
const END := 1
## HYDRA'S TOOTH: a burst's first fang flies at one of FANG_TURNS turns of the circle (drawn at the kill), the rest
## evenly round from it; the event's detail is the fangs + FANG_STEP x that turn.
const FANG_TURNS := 64
const FANG_STEP := 16
## A fang strikes a foe it passes within the foe's radius + FANG_HIT px of; it looks for one within FANG_LOOK px.
const FANG_HIT := 3.0
const FANG_LOOK := 24.0
const NEAR_SLACK := 8.0 # px past a reach the grid is asked for: a foe moves less than this in a step
## MJOLNIR SHARD: strikes earned while no foe is in reach wait for one, this many at most.
const STRIKES_HELD := 3
## HUGINN'S FEATHER: with no foe in reach the raven looks again this often, s.
const RAVEN_LOOK := 0.2
## THE GOLDEN FLEECE: its chest drops this far from the elite's own (which falls where it died; a party tome falls on
## the other side, WorldDrops.ELITE_TOME_ASIDE), and slides this way as it lands.
const GILT_ASIDE := Vector2(-18, -2)
const GILT_POP := Vector2(0, 30)


## A fang of HYDRA'S TOOTH in flight (World.fangs): where it is, its velocity, s left, its hit on the horde (a boss
## takes its share instead: per_foe_health) and the seat it serves.
class Fang:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var life := 0.0
	var dmg := 0.0
	var slot := 0


## The use counter's key of relic `r` (a Loot.RELIC_*): "relic_" + its row's key (the coverage family "relics").
static func credit_key(r: int) -> String:
	return "relic_" + Loot.item_key(Loot.relic_index(r))


## Wizard `p` takes relic row `idx` (a Loot index) at `tier`. The copies rule: a first copy is whole, its strength and
## this minute's foe health (unit); a later copy adds its strength the less the stronger she holds it (stacked) and
## brings its hits on the horde tune.relic_copy_minutes minutes nearer this minute's foe health. Not a relic row:
## nothing.
static func give(w: World, p: World.Player, idx: int, tier: int) -> void:
	var r := Loot.relic_of(idx)
	if r < 0:
		return
	if p.relics.is_empty():
		p.relics.resize(Loot.RELIC_COUNT)
		p.relic_wave.resize(Loot.RELIC_COUNT)
	var held := p.relics[r] > 0.0
	p.relics[r] = stacked(w.tune, p.relics[r], Loot.value(idx, clampi(tier, Loot.COMMON, Loot.ULTRA)))
	p.relic_wave[r] = mini(w.wave, p.relic_wave[r] + int(w.tune.relic_copy_minutes)) if held else w.wave
	if r == Loot.RELIC_RAVEN and p.raven_dive < 0.0 and p.raven_t <= 0.0:
		p.raven_t = w.tune.relic_raven_every # the raven comes and circles before its first dive
	w.relics_on = true


## Wizard `p` puts on row `idx` at `tier`: a relic (give) or armour (WorldDrops.wear_armor, within `cap` hearts). A
## chest's piece and the satchel's (a kept piece, a keepsake) come through here.
static func wear(w: World, p: World.Player, idx: int, tier: int, cap: int = 0) -> void:
	if Loot.relic_of(idx) >= 0:
		give(w, p, idx, tier)
	elif Loot.kind(idx) == Loot.KIND_ARMOR:
		WorldDrops.wear_armor(p, idx, tier, cap)


## The copies rule: a relic's strength after a copy worth `add` joins `held` (0: her first copy, whole). A later copy
## adds `add` x (1 - held / tune.relic_strength_cap), so copies stack toward that strength and none adds past it (0: no
## ceiling, copies add up).
static func stacked(t: Tuning, held: float, add: float) -> float:
	if held <= 0.0 or t.relic_strength_cap <= 0.0:
		return held + add
	return held + add * maxf(0.0, 1.0 - held / t.relic_strength_cap)


## Wizard `p`'s strength in relic `r` (0: she holds none).
static func power(p: World.Player, r: int) -> float:
	return float(p.relics[r]) if r >= 0 and r < p.relics.size() else 0.0


## One foe health of relic `r`'s hit on the horde for wizard `p`: the foe health of her copies' minute (relic_wave: her
## first copy's, each later one tune.relic_copy_minutes nearer, give), grown tune.relic_hp_growth a minute since (the
## horde's grows enemy_hp_growth: at or above it the relic keeps pace, the minute's own foe health).
static func unit(w: World, p: World.Player, r: int) -> float:
	var since := maxi(0, w.wave - p.relic_wave[r]) if r >= 0 and r < p.relic_wave.size() else 0
	return WorldWaves._hp_scale(w) * pow(minf(1.0, w.tune.relic_hp_growth / w.tune.enemy_hp_growth), since)


## The damage one foe health of relic `r`'s hit does to foe `e` for wizard `p` (null: a seat that left): on a boss
## tune.relic_boss_share of its own full health, on any other foe the relic's unit.
static func per_foe_health(w: World, e: World.Enemy, p: World.Player, r: int) -> float:
	if e.flags & Bestiary.F_BOSS:
		return w.tune.relic_boss_share * e.maxhp
	return unit(w, p, r) if p != null else WorldWaves._hp_scale(w)


## The highest tier whose one copy strength `pw` reaches (COMMON .. ULTRA), -1 for none: two COMMON copies are as
## strong as an EPIC one and show its colour.
static func band(pw: float) -> int:
	if pw <= 0.0:
		return -1
	var t := Loot.COMMON
	for i: int in range(Loot.RARITY_MUL.size()):
		if pw + 0.001 >= float(Loot.RARITY_MUL[i]):
			t = i
	return t


## The wizard row's P_RELICS: 3 bits a relic by RELIC_* (its band + 1, 0 for none); 24 bits, exact in a float32.
static func relic_bits(p: World.Player) -> int:
	var bits := 0
	for r: int in range(p.relics.size()):
		bits |= (band(p.relics[r]) + 1) << (3 * r)
	return bits


## Relic `r`'s 3 bits of a P_RELICS value: 0 none, else its band + 1.
static func bits_level(bits: int, r: int) -> int:
	return (bits >> (3 * r)) & 7


## HYDRA'S TOOTH: the angle of fang `k` of `n` in a burst at `turn` (of FANG_TURNS), rad. The arena draws the burst
## with the same angles.
static func fang_angle(turn: int, k: int, n: int) -> float:
	return turn * TAU / FANG_TURNS + k * TAU / maxi(n, 1)


# ================================================================== HOOKS ===

## A foe `e` she (`p`) killed (WorldEnemies._kill_enemy): MJOLNIR SHARD counts it towards a strike (relics_step throws
## it); ANUBIS' SCALES towards a heart (healed here, or kept waiting while she is full); HYDRA'S TOOTH may burst it
## into fangs; THE GOLDEN FLEECE may drop a gilded chest beside an elite's.
static func relic_kill(w: World, e: World.Enemy, p: World.Player) -> void:
	var pw := power(p, Loot.RELIC_MJOLNIR)
	if pw > 0.0:
		p.relic_kills += 1
		if p.relic_kills >= maxi(1, int(w.tune.relic_mjolnir_kills)):
			p.relic_kills = 0
			p.relic_strikes = mini(p.relic_strikes + 1, STRIKES_HELD)
	pw = power(p, Loot.RELIC_ANUBIS)
	if pw > 0.0:
		var every := Loot.relic_kills_per_heart(pw, w.tune)
		p.relic_heal_kills = mini(p.relic_heal_kills + 1, every)
		if p.relic_heal_kills >= every and p.alive and not p.down and p.hp < p.max_hp:
			p.relic_heal_kills = 0
			p.hp += 1
			w.record.use(credit_key(Loot.RELIC_ANUBIS), p.slot)
			_show(w, p.pos, p.slot + _first(p, Loot.RELIC_ANUBIS), Loot.RELIC_ANUBIS, ACT, p.hp)
	pw = power(p, Loot.RELIC_HYDRA)
	if pw > 0.0 and w.rng.randf() < minf(1.0, w.tune.relic_hydra_chance * pw):
		_burst(w, e, p)
	pw = power(p, Loot.RELIC_FLEECE)
	if pw > 0.0 and e.elite and w.rng.randf() < minf(1.0, w.tune.relic_fleece_chance * pw):
		var at := e.pos + GILT_ASIDE
		WorldDrops._drop(w, World.PK_CHEST_GILT, at, GILT_POP, w.tune.chest_life, int(w.tune.elite_chest_luck))
		w.record.use(credit_key(Loot.RELIC_FLEECE), p.slot)
		_show(w, at, p.slot + _first(p, Loot.RELIC_FLEECE), Loot.RELIC_FLEECE, ACT, 0)


## PROMETHEUS' COAL: a hit of `src` on foe `e` (WorldEnemies._damage_enemy) may set it burning: for relic_coal_secs,
## at relic_coal_dps of foe health a second (per_foe_health as it is lit), a tick every relic_coal_tick s
## (relics_step). A hit that kills it sends the spark to the nearest foe within relic_coal_leap of it instead (most
## hits kill early on). A spark on a burning foe starts its seconds again. A relic's own hits (its burns too) light
## nothing.
static func relic_hit(w: World, e: World.Enemy, src: World.Player) -> void:
	var pw := power(src, Loot.RELIC_COAL)
	if pw <= 0.0 or _relic_source(w.stat_src):
		return
	if w.rng.randf() >= minf(1.0, w.tune.relic_coal_chance * pw):
		return
	if e.hp <= 0.0:
		var near := _nearest(w, e.pos, w.tune.relic_coal_leap, 2)
		near.erase(e)
		if near.is_empty():
			return
		e = near[0]
	var fresh := e.burn_t <= 0.0
	e.burn_t = w.tune.relic_coal_secs
	e.burn_dps = w.tune.relic_coal_dps * per_foe_health(w, e, src, Loot.RELIC_COAL)
	e.burn_slot = src.slot
	if not fresh:
		return
	e.burn_tick = w.tune.relic_coal_tick
	e.status |= World.ST_BURNING
	w.burning.append(e)
	w.record.use(credit_key(Loot.RELIC_COAL), src.slot)
	_show(w, e.pos, src.slot + _first(src, Loot.RELIC_COAL), Loot.RELIC_COAL, ACT, e.id)


## MEDUSA'S GAZE: wizard `p` lost a heart (WorldPlayers.hurt_player): every foe within relic_medusa_r of her turns to
## stone for relic_medusa_secs x her strength (stone_hold keeps it still and harmless); a boss is only slowed so long
## (its Enemy.slow), its stone look the same.
static func relic_hurt(w: World, p: World.Player) -> void:
	var pw := power(p, Loot.RELIC_MEDUSA)
	if pw <= 0.0:
		return
	var secs := w.tune.relic_medusa_secs * pw
	var n := 0
	for e: World.Enemy in w.enemies:
		if e.dead or e.pos.distance_to(p.pos) > w.tune.relic_medusa_r + e.r:
			continue
		if e.flags & Bestiary.F_BOSS:
			e.slow = maxf(e.slow, secs)
		else:
			e.vel = Vector2.ZERO
			e.knock = Vector2.ZERO
		e.stone_t = maxf(e.stone_t, secs)
		e.stone_slot = p.slot
		e.status |= World.ST_STONE
		n += 1
	if n > 0:
		w.record.use(credit_key(Loot.RELIC_MEDUSA), p.slot)
	_show(w, p.pos, p.slot + _first(p, Loot.RELIC_MEDUSA), Loot.RELIC_MEDUSA, ACT, n)


## A stone foe's step (WorldEnemies._update_enemy, while its stone_t runs): true while it is held, neither moving nor
## touching; false as it wakes (an END event at it: the arena cracks the stone) and for a boss, which only slows.
static func stone_hold(w: World, e: World.Enemy, dt: float) -> bool:
	e.stone_t -= dt
	if e.stone_t <= 0.0:
		e.stone_t = 0.0
		e.status &= ~World.ST_STONE
		_show(w, e.pos, e.stone_slot, Loot.RELIC_MEDUSA, END, e.id)
		e.stone_slot = -1
		return false
	if e.flags & Bestiary.F_BOSS:
		return false
	e.knock = Vector2.ZERO
	if w._sep_ok and e.gi >= 0:
		w._sep_pos[e.gi] = e.pos
	return true


## Every step once anyone holds a relic (World.step, after the casts): MJOLNIR SHARD's waiting strikes, each raven,
## the fangs in flight and the burns.
static func relics_step(w: World, dt: float) -> void:
	if not w.relics_on or w.phase == World.PH_GAMEOVER:
		return
	for p: World.Player in w._plist:
		if p.relics.is_empty():
			continue
		if p.relic_strikes > 0 and p.alive:
			_strike(w, p)
		if p.relics[Loot.RELIC_RAVEN] > 0.0:
			_raven(w, p, dt)
	if not w.fangs.is_empty():
		_fly_fangs(w, dt)
	if not w.burning.is_empty():
		_burn(w, dt)


## CHARON'S OBOL (WorldDrops._update_pickups, a coin or a gem): the index in `who` of the nearest wizard holding the
## obol within relic_obol_reach x her XP magnet's reach (`reach`), -1 for none. One brought from beyond her plain
## reach is marked hers (Pickup.moon), so taking it credits the obol.
static func obol_pull(w: World, k: World.Pickup, who: Array[World.Player], reach: PackedFloat64Array) -> int:
	var best := -1
	var bd := INF
	for i: int in range(who.size()):
		if power(who[i], Loot.RELIC_OBOL) <= 0.0:
			continue
		var d: float = who[i].pos.distance_to(k.pos)
		if d < reach[i] * w.tune.relic_obol_reach and d < bd:
			bd = d
			best = i
	if best >= 0 and bd >= reach[best]:
		k.moon = who[best].slot
	return best


## CHARON'S OBOL: wizard `p` took `gold` from coin or gem `k` (WorldDrops._collect): each relic_obol_gold / her
## strength of it buys a nova charge (an event at her names her charges); the obol is credited for each charge and for
## a coin it brought from beyond her reach.
static func relic_gold(w: World, p: World.Player, k: World.Pickup, gold: float) -> void:
	var pw := power(p, Loot.RELIC_OBOL)
	if pw <= 0.0:
		return
	if k.moon == p.slot:
		w.record.use(credit_key(Loot.RELIC_OBOL), p.slot)
	p.relic_gold += gold
	var per := maxf(1.0, w.tune.relic_obol_gold / pw)
	while p.relic_gold >= per:
		p.relic_gold -= per
		p.bombs += 1
		w.record.use(credit_key(Loot.RELIC_OBOL), p.slot)
		_show(w, p.pos, p.slot + _first(p, Loot.RELIC_OBOL), Loot.RELIC_OBOL, ACT, p.bombs)


## The relics' state no snapshot carries (World.state_hash), only once anyone holds one: so a run without relics
## hashes as it always did.
static func hash_into(w: World, h: Array) -> void:
	if not w.relics_on:
		return
	var rows: Array = []
	for p: World.Player in w.players.values():
		if not p.relics.is_empty():
			rows.append([p.slot, p.relics, p.relic_wave, p.relic_shown, p.relic_kills, p.relic_strikes, p.relic_heal_kills,
				p.relic_gold, p.raven_t, p.raven_dive, p.raven_foe.id if p.raven_foe != null else -1])
	for e: World.Enemy in w.enemies:
		if e.stone_t > 0.0 or e.burn_t > 0.0:
			rows.append([e.id, e.stone_t, e.stone_slot, e.burn_t, e.burn_dps, e.burn_tick, e.burn_slot])
	for f: Fang in w.fangs:
		rows.append([f.pos, f.vel, f.life, f.dmg, f.slot])
	h.append(rows)


## The autotest's --relic=<key>[@tier][,<key>...] (films, the coverage robot): [[Loot index, tier], ...] of the relic
## keys in `text` (tier COMMON when none is given; a key that is no relic is left out).
static func from_flag(text: String) -> Array:
	var out: Array = []
	for part: String in text.split(",", false):
		var bits := part.split("@")
		var idx := Loot.index_of(bits[0].strip_edges())
		if Loot.relic_of(idx) < 0:
			continue
		var tier := clampi(int(bits[1]), Loot.COMMON, Loot.ULTRA) if bits.size() > 1 else Loot.COMMON
		out.append([idx, tier])
	return out


## Gives every wizard of `w` each [Loot index, tier] of `list` (from_flag).
static func give_all(w: World, list: Array) -> void:
	for p: World.Player in w.players.values():
		for it: Array in list:
			give(w, p, int(it[0]), int(it[1]))


# ================================================================ THE RULES ===

## MJOLNIR SHARD: a strike of hers, lightning on the nearest foes in reach (Loot.relic_bolts of them), each bolt an
## event at its foe and relic_mjolnir_dmg of foe health; with none in reach it waits.
static func _strike(w: World, p: World.Player) -> void:
	var foes := _nearest(w, p.pos, w.tune.relic_mjolnir_reach, Loot.relic_bolts(power(p, Loot.RELIC_MJOLNIR), w.tune))
	if foes.is_empty():
		return
	p.relic_strikes -= 1
	var a := p.slot + _first(p, Loot.RELIC_MJOLNIR)
	for k: int in range(foes.size()):
		var e: World.Enemy = foes[k]
		_show(w, e.pos, a if k == 0 else p.slot, Loot.RELIC_MJOLNIR, ACT, k)
		_hit(w, e, w.tune.relic_mjolnir_dmg * per_foe_health(w, e, p, Loot.RELIC_MJOLNIR), p.slot, Loot.RELIC_MJOLNIR)
	w.record.use(credit_key(Loot.RELIC_MJOLNIR), p.slot)


## HUGINN'S FEATHER: her raven's clock. Every relic_raven_every s it dives at the nearest foe in reach (an event at it);
## relic_raven_flight s later its hit lands (relic_raven_dmg x her strength of foe health) and it circles her again.
## It waits while she is down.
static func _raven(w: World, p: World.Player, dt: float) -> void:
	if p.raven_dive >= 0.0:
		p.raven_dive -= dt
		if p.raven_dive > 0.0:
			return
		p.raven_dive = -1.0
		p.raven_t = w.tune.relic_raven_every
		var foe := p.raven_foe
		p.raven_foe = null
		if foe == null or foe.dead or WorldEnemies._faded(w, foe):
			_show(w, p.pos, p.slot, Loot.RELIC_RAVEN, END, -1)
			return
		_show(w, foe.pos, p.slot, Loot.RELIC_RAVEN, END, foe.id)
		_hit(w, foe, w.tune.relic_raven_dmg * power(p, Loot.RELIC_RAVEN) * per_foe_health(w, foe, p, Loot.RELIC_RAVEN),
			p.slot, Loot.RELIC_RAVEN)
		w.record.use(credit_key(Loot.RELIC_RAVEN), p.slot)
		return
	if not p.alive:
		return
	p.raven_t -= dt
	if p.raven_t > 0.0:
		return
	var near := _nearest(w, p.pos, w.tune.relic_raven_reach, 1)
	if near.is_empty():
		p.raven_t = RAVEN_LOOK
		return
	p.raven_foe = near[0]
	p.raven_dive = w.tune.relic_raven_flight
	_show(w, p.raven_foe.pos, p.slot + _first(p, Loot.RELIC_RAVEN), Loot.RELIC_RAVEN, ACT, p.raven_foe.id)


## HYDRA'S TOOTH: foe `e` she killed bursts into relic_hydra_fangs fangs, evenly round from a turn drawn now; never
## more than leaves relic_hydra_cap in flight over every wizard (a chain of kills cannot grow without end), none at it.
static func _burst(w: World, e: World.Enemy, p: World.Player) -> void:
	var n := mini(maxi(1, int(w.tune.relic_hydra_fangs)), int(w.tune.relic_hydra_cap) - w.fangs.size())
	if n <= 0:
		return
	var turn := w.rng.randi() % FANG_TURNS
	var dmg := w.tune.relic_hydra_dmg * unit(w, p, Loot.RELIC_HYDRA)
	for k: int in range(n):
		var f := Fang.new()
		f.pos = e.pos
		f.vel = Vector2.from_angle(fang_angle(turn, k, n)) * w.tune.relic_hydra_speed
		f.life = w.tune.relic_hydra_life
		f.dmg = dmg
		f.slot = p.slot
		w.fangs.append(f)
	w.record.use(credit_key(Loot.RELIC_HYDRA), p.slot)
	_show(w, e.pos, p.slot + _first(p, Loot.RELIC_HYDRA), Loot.RELIC_HYDRA, ACT, n + FANG_STEP * turn)


## The fangs in flight: each flies on until its life ends, it leaves the room, or it meets a foe (its hit, an event at
## it, and it is gone). A burst a fang's kill sets off flies from the next step.
static func _fly_fangs(w: World, dt: float) -> void:
	var gone := false
	var n := w.fangs.size()
	for i: int in range(n):
		var f: Fang = w.fangs[i]
		f.life -= dt
		f.pos += f.vel * dt
		if f.life <= 0.0 or not G.ARENA.has_point(f.pos):
			f.life = 0.0
			gone = true
			continue
		for e: World.Enemy in w._query(f.pos, FANG_LOOK):
			if e.dead or WorldEnemies._faded(w, e) or e.pos.distance_to(f.pos) > e.r + FANG_HIT:
				continue
			_show(w, f.pos, f.slot, Loot.RELIC_HYDRA, END, e.id)
			_hit(w, e, w.tune.relic_hydra_dmg * w.tune.relic_boss_share * e.maxhp if e.flags & Bestiary.F_BOSS else f.dmg,
				f.slot, Loot.RELIC_HYDRA)
			f.life = 0.0
			gone = true
			break
	if gone:
		w.fangs = w.fangs.filter(func(x: Fang) -> bool: return x.life > 0.0)


## The burns: each burning foe takes its tick every relic_coal_tick s until its seconds run out (World.ST_BURNING off).
## A foe lit during this pass burns from the next step.
static func _burn(w: World, dt: float) -> void:
	var out := false
	var n := w.burning.size()
	for i: int in range(n):
		var e: World.Enemy = w.burning[i]
		if e.dead:
			out = true
			continue
		e.burn_t -= dt
		e.burn_tick -= dt
		if e.burn_tick <= 0.0:
			e.burn_tick += w.tune.relic_coal_tick
			_hit(w, e, e.burn_dps * w.tune.relic_coal_tick, e.burn_slot, Loot.RELIC_COAL)
		if e.burn_t <= 0.0 and not e.dead:
			e.burn_t = 0.0
			e.status &= ~World.ST_BURNING
			out = true
	if out:
		w.burning = w.burning.filter(func(x: World.Enemy) -> bool: return not x.dead and x.burn_t > 0.0)


# ================================================================== HELPERS ===

## A relic's hit on foe `e` for seat `slot`: `dmg` through WorldEnemies._damage_enemy (sure: no facing or shield turns
## it), credited to Results.SRC_RELIC + `r` (World.stat_src put back after: it may land inside another's loop). She
## did not cast it, so a boss takes it within its room for such hits (WorldEnemies.uncast_room, the boss rule).
static func _hit(w: World, e: World.Enemy, dmg: float, slot: int, r: int) -> void:
	var was := w.stat_src
	w.stat_src = Results.SRC_RELIC + r
	WorldEnemies._damage_enemy(w, e, dmg, slot, Vector2.ZERO, true, true)
	w.stat_src = was


## True for a relic's damage source (its own hits light no coal).
static func _relic_source(src: int) -> bool:
	return src >= Results.SRC_RELIC and src < Results.SRC_RELIC + Loot.RELIC_COUNT


## The `n` nearest foes within `reach` px of `at` that can be hit, nearest first (ties: the older foe). From the World's
## grid (World._query, built as the step began), NEAR_SLACK px wider for the foes that have moved since.
static func _nearest(w: World, at: Vector2, reach: float, n: int) -> Array[World.Enemy]:
	var r2 := reach * reach
	var near: Array = []
	for e: World.Enemy in w._query(at, reach + NEAR_SLACK):
		if WorldEnemies._faded(w, e):
			continue
		var d := e.pos.distance_squared_to(at)
		if d <= r2:
			near.append([d, e.id, e])
	near.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[0]) < float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1])))
	var out: Array[World.Enemy] = []
	for k: int in range(mini(n, near.size())):
		out.append(near[k][2])
	return out


## FIRST the first time relic `r` of wizard `p` acts this run (and it is marked seen), else 0.
static func _first(p: World.Player, r: int) -> int:
	if p.relic_shown & (1 << r):
		return 0
	p.relic_shown |= 1 << r
	return FIRST


static func _show(w: World, at: Vector2, a: int, r: int, kind: int, detail: int) -> void:
	w.emit(World.EV_RELIC, at.x, at.y, a, Vector3i(r, kind, detail))
