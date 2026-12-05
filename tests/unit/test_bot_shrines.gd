extends TestCase
## SmashBot at a shrine: she walks in and holds her spot while she pays, leaves only for the reasons it names (her
## hearts, harm, a rescue, patience, gold, a mate in a solo shrine, a move the World makes for her), stays the second
## in a team pot with no gold, and hurries to a team shrine where a partner waits. World-driven tests step a World with
## the bot in it; arena-path tests drive `decide` with the shrine as its goal on a kinematic stage (_bs_stage).

const DT: float = 1.0 / 60.0
## Slack of these tests on every time bound, s.
const SLACK: float = 0.5
const STILL := [0, 0, 0, 0, 0, 0]
const COST := 60
## The arena path: the arena's centre and where the feet may stand (as the arena passes them).
const CENTER := Vector2(400, 238)
const ARENA := Rect2(25, 44, 750, 392)
## The arena-path shrine.
const AT := Vector2(400, 238)
## A foe's body radius on the stage.
const FOE_R: float = 5.0
## The passing foe (test_she_holds_while_a_foe_walks_past): its line runs PASS_LINE px from the shrine's centre, it
## walks at PASS_SPEED px/s, and she starts PASS_START px from the centre toward its line.
const PASS_LINE: float = 20.0
const PASS_SPEED: float = 60.0
const PASS_START: float = 10.0
## How far the foe starts and ends from the centre along its line, px.
const PASS_REACH: float = 160.0


# ----------------------------------------------------------------- World ---
func _bs_world(slots: Array = [0], seats: Dictionary = {}, radius: float = -1.0) -> World:
	var t := Tuning.new()
	t.enemy_cap = 0.0
	t.elite_interval = 9999.0
	if radius > 0.0:
		t.shrine_radius = radius
	var w := World.new(slots, 3, t, {}, seats)
	w.phase = World.PH_FIGHT
	w.powerup_timer = 9999.0
	w.shrine_t = 99999.0
	w.team_shrine_t = 99999.0
	for s: int in slots:
		(w.players[s] as World.Player).invuln = 0.0
	return w


func _bs_shrine(w: World, at: Vector2, kind: int = Gamble.SOLO, cost: int = COST) -> World.Shrine:
	var sh := World.Shrine.new()
	sh.kind = kind
	sh.pos = at
	sh.cost = cost
	sh.life = 99.0
	w.shrines.append(sh)
	return sh


func _bs_inside(w: World, slot: int, at: Vector2) -> bool:
	return (w.players[slot] as World.Player).pos.distance_to(at) < w.tune.shrine_radius


## One step: the bot drives `slot`, every other seat in `still` stands still. Returns the EV_SHRINE events of the step.
func _bs_step(w: World, bot: SmashBot, slot: int, still: Array = [], moves: Dictionary = {}) -> Array:
	var inputs: Dictionary = {slot: bot.decide_in_world(w, slot)}
	for s: int in still:
		inputs[s] = PackedFloat32Array(moves.get(s, STILL))
	w.step(DT, inputs)
	var out: Array = []
	for ev: Array in w.take_events():
		if int(ev[0]) == World.EV_SHRINE:
			out.append(ev)
	return out


## The walk in: a bot 80 px off a solo shrine on an empty floor. Returns [the bet's time (-1: none), times she stepped
## out of the World's circle after she was first in it].
func _bs_walk_in(persona: int, dir: Vector2, seed_value: int, radius: float = -1.0) -> Array:
	var w := _bs_world([0], {}, radius)
	var at: Vector2 = G.ARENA.get_center()
	var p: World.Player = w.players[0]
	p.pos = at + dir * 80.0
	p.gold = 1000.0
	_bs_shrine(w, at)
	var bot := SmashBot.new(seed_value, persona)
	var limit: float = 80.0 / w.tune.player_speed + w.tune.shrine_hold + SLACK
	var was_in := false
	var outs: int = 0
	var t := 0.0
	while t < limit:
		var bets: Array = _bs_step(w, bot, 0)
		t += DT
		for ev: Array in bets:
			if int(ev[3]) == 0:
				return [t, outs]
		var now_in: bool = _bs_inside(w, 0, at)
		if was_in and not now_in:
			outs += 1
		was_in = was_in or now_in
	return [-1.0, outs]


func test_each_persona_walks_in_and_pays_without_stepping_out() -> void:
	var dirs: Array[Vector2] = [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]
	for persona: int in [SmashBot.NOVICE, SmashBot.CASUAL, SmashBot.VETERAN]:
		for k: int in range(dirs.size()):
			var got: Array = _bs_walk_in(persona, dirs[k], k + 1)
			var tag := "%s from %s" % [SmashBot.persona_name(persona), dirs[k]]
			assert_true(float(got[0]) >= 0.0, "%s: she pays in time" % tag)
			assert_eq(got[1], 0, "%s: once in the circle she stays in it until the bet" % tag)


func test_the_circle_is_the_worlds() -> void:
	for radius: float in [30.0, 8.0]:
		var got: Array = _bs_walk_in(SmashBot.CASUAL, Vector2.RIGHT, 1, radius)
		assert_true(float(got[0]) >= 0.0, "radius %.0f: she pays" % radius)
		assert_eq(got[1], 0, "radius %.0f: she stays inside the World's circle" % radius)


func test_a_fire_at_her_feet_takes_her_out() -> void:
	var w := _bs_world([0, 1])
	var at: Vector2 = G.ARENA.get_center()
	var p: World.Player = w.players[0]
	p.pos = at
	p.gold = 1000.0
	(w.players[1] as World.Player).pos = at + Vector2(250, 0) # her partner, alive and far off
	_bs_shrine(w, at, Gamble.TEAM, COST * 2)
	var bot := SmashBot.new(2)
	var hp: int = p.hp
	for _i: int in range(roundi(0.5 / DT)):
		_bs_step(w, bot, 0, [1])
	assert_true(_bs_inside(w, 0, at), "she waits in the team shrine")
	w.add_hazard(Hazards.FIRE, p.pos, p.pos, KindsLibrary.CENSOR_FIRE_R, KindsLibrary.CENSOR_FIRE_WARN, KindsLibrary.CENSOR_FIRE_HOT)
	var left := false
	var t := 0.0
	while t < KindsLibrary.CENSOR_FIRE_WARN + KindsLibrary.CENSOR_FIRE_HOT:
		_bs_step(w, bot, 0, [1])
		t += DT
		if not _bs_inside(w, 0, at) and t < KindsLibrary.CENSOR_FIRE_WARN:
			left = true
	assert_true(left, "she leaves the shrine before the fire is hot (her patience, %.1f s, is not why)" % SmashBot.SHRINE_PATIENCE)
	assert_eq(p.hp, hp, "and loses no heart")


func test_a_bot_with_no_gold_left_stays_the_second() -> void:
	var w := _bs_world([0, 1])
	var at: Vector2 = G.ARENA.get_center()
	var human: World.Player = w.players[0]
	human.pos = at
	human.gold = 1000.0
	var p: World.Player = w.players[1]
	p.pos = at + Vector2(3, 2)
	p.gold = 5.0
	_bs_shrine(w, at, Gamble.TEAM, COST * 2)
	var bot := SmashBot.new(3)
	var paid := false
	var stayed := true
	var t := 0.0
	while t < w.tune.team_pay_time + SLACK and not paid:
		for ev: Array in _bs_step(w, bot, 1, [0]):
			paid = paid or int(ev[4]) / 16 == Gamble.TEAM
		t += DT
		if not paid and not _bs_inside(w, 1, at):
			stayed = false
	assert_true(paid, "the pot fills")
	assert_true(stayed, "she stays in it with no gold of her own until it does")
	assert_near(p.gold, 0.0, 0.0001, "she paid what she had")


func test_she_hurries_to_a_partner_from_beyond_shrine_range() -> void:
	var w := _bs_world([0, 1])
	var at: Vector2 = G.ARENA.get_center() + Vector2(-150, 0)
	var human: World.Player = w.players[0]
	human.pos = at
	human.gold = 1000.0
	var p: World.Player = w.players[1]
	p.pos = at + Vector2(300, 0)
	p.gold = 1000.0
	assert_true(300.0 > SmashBot.SHRINE_RANGE and 300.0 < w.tune.leash_x, "beyond her shrine range, inside the leash")
	_bs_shrine(w, at, Gamble.TEAM, COST * 2)
	var bot := SmashBot.new(4)
	var paid := false
	var t := 0.0
	while t < 300.0 / w.tune.player_speed + w.tune.team_pay_time + SLACK and not paid:
		for ev: Array in _bs_step(w, bot, 1, [0]):
			paid = paid or int(ev[4]) / 16 == Gamble.TEAM
		t += DT
	assert_true(paid, "she walks to her partner and the pot is paid")


## The World's leash clamps the wizard who moves, so a partner who walks away is held back by a wizard who stands. A
## partner moved by hand (as a revive or a VOLLEY's roll moves a wizard the leash never held back) drags her instead.
func test_the_leash_takes_her_out_and_she_walks_back() -> void:
	var w := _bs_world([0, 1])
	var at := Vector2(150, G.ARENA.get_center().y)
	var p: World.Player = w.players[0]
	p.pos = at
	p.gold = 1000.0
	var human: World.Player = w.players[1]
	human.pos = at + Vector2(w.tune.leash_x - 20.0, 0)
	_bs_shrine(w, at)
	var bot := SmashBot.new(5)
	var leg: float = 0.5
	var dragged := false
	var back := -1.0
	var paid := -1.0
	var out_after_back := false
	var t := 0.0
	while t < leg * 3.0 + SLACK + w.tune.shrine_hold * 3.0 and paid < 0.0:
		if t < leg:
			human.pos.x += w.tune.player_speed * DT
		elif t >= leg * 2.0 and t < leg * 3.0:
			human.pos.x -= w.tune.player_speed * DT
		for ev: Array in _bs_step(w, bot, 0, [1]):
			if int(ev[3]) == 0:
				paid = t
		t += DT
		var now_in: bool = _bs_inside(w, 0, at)
		if not now_in and t <= leg * 2.0:
			dragged = true
		if dragged and now_in and back < 0.0 and t >= leg * 2.0:
			back = t
		if back >= 0.0 and not now_in and paid < 0.0:
			out_after_back = true
	assert_true(dragged, "the leash drags her out of the circle")
	assert_true(back >= 0.0 and back <= leg * 3.0 + SLACK, "she is back inside within the walk back (at %.2f s)" % back)
	assert_false(out_after_back, "and stays inside")
	assert_true(paid >= 0.0, "until she pays")


## A shrine whose centre lies past her leash (a far mate holds her back): she walks toward it as she would to any
## goal, and waits only once she stands by the leash's nearest point to it; she does not freeze where she stands.
func test_a_shrine_past_her_leash_draws_her_toward_it() -> void:
	var w := _bs_world([0, 1])
	var c: Vector2 = G.ARENA.get_center()
	var p: World.Player = w.players[0]
	p.pos = c
	p.gold = 1000.0
	var room: float = 60.0 # how far below her the leash ends
	(w.players[1] as World.Player).pos = c + Vector2(0, room - w.tune.leash_y)
	var at := c + Vector2(0, room + w.tune.shrine_radius) # its centre past the leash
	assert_true(at.distance_to(c) < SmashBot.SHRINE_RANGE, "a shrine in her range")
	_bs_shrine(w, at)
	var bot := SmashBot.new(15)
	var start: float = p.pos.distance_to(at)
	for _i: int in range(roundi(2.0 / DT)):
		_bs_step(w, bot, 0, [1])
	assert_true(p.pos.distance_to(at) < start * 0.75, "she walks toward it (%.1f px of %.1f left)" % [p.pos.distance_to(at), start])


func test_she_leaves_a_solo_shrine_to_a_mate_in_it() -> void:
	var bot := SmashBot.new(6)
	var far := Vector2(100, 0)
	var at := Vector2(200, 200)
	var other := at + Vector2(0, 100)
	var me := at + Vector2(-60, 0)
	var one := [[Gamble.SOLO, at.x, at.y, 40.0, 0.0, COST, 0]]
	var two := [[Gamble.SOLO, at.x, at.y, 40.0, 0.0, COST, 0], [Gamble.SOLO, other.x, other.y, 40.0, 0.0, COST, 0]]
	var mate: Array = [at + Vector2(3, 0), far]
	assert_eq(bot.shrine_pick(me, 1000.0, 2000.0, one, 0.0, mate), Vector2.INF, "a mate stands in it: she leaves it to her")
	assert_eq(bot.shrine_pick(me, 1000.0, 2000.0, two, 0.1, mate), other, "she takes the other one")
	assert_eq(bot.shrine_pick(at + Vector2(-3, 0), 1000.0, 2000.0, two, 0.2, mate), at, "both inside: neither leaves")
	assert_eq(bot.shrine_pick(me, 1000.0, 2000.0, one, 0.3, []), at, "nobody in it: hers")
	# In a World, an apprentice in the shrine is no payer the World takes: she walks in and pays.
	var w := _bs_world([0, 1], {1: {"ai": true}})
	var c: Vector2 = G.ARENA.get_center()
	var p: World.Player = w.players[0]
	p.pos = c + Vector2(60, 0)
	p.gold = 1000.0
	(w.players[1] as World.Player).pos = c
	_bs_shrine(w, c)
	var walker := SmashBot.new(6)
	var paid := false
	var t := 0.0
	while t < 60.0 / w.tune.player_speed + w.tune.shrine_hold + SLACK and not paid:
		for ev: Array in _bs_step(w, walker, 0, [1]):
			paid = paid or int(ev[3]) == 0
		t += DT
	assert_true(paid, "an apprentice standing in it does not turn her away")


func test_patience_still_lets_her_go() -> void:
	var w := _bs_world([0, 1])
	var at: Vector2 = G.ARENA.get_center()
	var p: World.Player = w.players[0]
	p.pos = at
	p.gold = 1000.0
	(w.players[1] as World.Player).pos = at + Vector2(-300, 0) # her partner stays far off
	_bs_shrine(w, at, Gamble.TEAM, COST * 2)
	var bot := SmashBot.new(7)
	var hold_r: float = w.tune.shrine_radius - SmashBot.SHRINE_EDGE
	var left := -1.0
	var nearest_after := INF # the closest she comes back once she has left the hold circle
	var edge_t := -1.0
	var back_in := false
	var t := 0.0
	while t < SmashBot.SHRINE_PATIENCE + SLACK + 3.0:
		_bs_step(w, bot, 0, [1])
		t += DT
		var d: float = p.pos.distance_to(at)
		if edge_t < 0.0 and d >= hold_r:
			edge_t = t
		elif edge_t >= 0.0:
			nearest_after = minf(nearest_after, d)
		if left < 0.0 and not _bs_inside(w, 0, at):
			left = t
		elif left >= 0.0 and _bs_inside(w, 0, at):
			back_in = true
	assert_true(edge_t >= SmashBot.SHRINE_PATIENCE, "she stays inside for her patience (out of the hold circle at %.2f s)" % edge_t)
	assert_true(left > 0.0 and left <= SmashBot.SHRINE_PATIENCE + SLACK, "then she leaves the circle (at %.2f s)" % left)
	assert_true(nearest_after >= hold_r, "she does not turn back as she crosses its edge (came back to %.1f px)" % nearest_after)
	assert_false(back_in, "and does not come back while her partner stays away")
	# Her own place is read by the World's circle: a bot that gave up, between the hold circle and the World's edge,
	# is counted in it by the World (the row needs 1 more), and that one is herself, no partner.
	var quit := SmashBot.new(7)
	var row := [[Gamble.TEAM, at.x, at.y, 60.0, 0.25, COST * 2, 1]]
	var tq := 0.0
	while quit.shrine_pick(at, 1000.0, 2000.0, row, tq).is_finite():
		tq += 0.1
	var band := at + Vector2((hold_r + w.tune.shrine_radius) * 0.5, 0)
	assert_eq(quit.shrine_pick(band, 1000.0, 2000.0, row, tq + 0.1), Vector2.INF, "crossing the edge she does not take herself for a partner")


# ----------------------------------------------------------- shrine_pick ---
func test_a_partner_waiting_comes_before_a_nearer_shrine() -> void:
	var me := Vector2(300, 200)
	var solo := me + Vector2(40, 0)
	var team := me + Vector2(0, 200)
	var mate: Array = [team]
	var rows := func(need: int) -> Array:
		return [[Gamble.SOLO, solo.x, solo.y, 40.0, 0.0, COST, 0], [Gamble.TEAM, team.x, team.y, 60.0, 0.0, COST * 2, need]]
	var bot := SmashBot.new(8)
	assert_eq(bot.shrine_pick(me, 1000.0, 2000.0, rows.call(1), 0.0, mate), team, "a partner waits: the team shrine")
	assert_eq(bot.shrine_pick(me, 1000.0, 2000.0, rows.call(2), 0.1, mate), solo, "nobody waits there: the nearer one")
	assert_eq(bot.shrine_pick(me, 1000.0, 2000.0, rows.call(1), 0.2, []), solo, "she is the last human: no partner's")


func test_a_bot_with_no_gold_answers_a_partner() -> void:
	var me := Vector2(300, 200)
	var at := me + Vector2(150, 0)
	var lack: float = COST * 2 * 0.75
	var row := func(need: int) -> Array:
		return [[Gamble.TEAM, at.x, at.y, 60.0, 0.25, COST * 2, need]]
	var bot := SmashBot.new(9)
	var mate: Array = [at]
	assert_eq(bot.shrine_pick(me, 0.0, lack, row.call(1), 0.0, mate), at, "the table covers what the pot lacks")
	assert_eq(bot.shrine_pick(me, 0.0, lack - 1.0, row.call(1), 0.1, mate), Vector2.INF, "the table is short")
	assert_eq(bot.shrine_pick(me, 0.0, lack, row.call(2), 0.2, mate), Vector2.INF, "nobody waits there: her own gold is needed")


func test_she_leaves_a_shrine_she_can_no_longer_pay() -> void:
	var at := Vector2(300, 200)
	var bot := SmashBot.new(10)
	var solo := [[Gamble.SOLO, at.x, at.y, 40.0, 0.5, COST, 0]]
	assert_eq(bot.shrine_pick(at, COST - 1.0, 9999.0, solo, 0.0), Vector2.INF, "a solo shrine above her gold")
	var lack: float = COST * 2 * 0.5
	var team := [[Gamble.TEAM, at.x, at.y, 60.0, 0.5, COST * 2, 0]]
	assert_eq(bot.shrine_pick(at, 100.0, lack - 1.0, team, 0.1), Vector2.INF, "a pot that lacks more than the table's gold")
	assert_eq(bot.shrine_pick(at, 0.0, lack, team, 0.2), at, "the table covers it: she stays with no gold of her own")


# ------------------------------------------------------------ arena path ---
## A kinematic stage for the arena path, shaped like test_smash_bot's: she walks where `decide` says (no clamping),
## each foe [pos, vel] walks its straight line, a pickup [pos, kind] within 11 px is taken. The shrine at AT is her
## goal until `goal_until` s. Returns {path: positions per tick, gap: the closest gap to a foe's body, picked: kinds
## taken, picked_t: when}.
func _bs_stage(bot: SmashBot, me: Vector2, seconds: float, foes: Array, pickups: Array, ctx: Dictionary = {},
		goal_until: float = INF) -> Dictionary:
	var path: Array[Vector2] = []
	var gap: float = INF
	var picked: Array[int] = []
	var picked_t: Array[float] = []
	var none: Array[Vector2] = []
	var c: Dictionary = ctx.duplicate()
	c.arena = ARENA
	c.shrine_r = ctx.get("shrine_r", Tuning.new().shrine_radius)
	var t: float = 0.0
	for _i: int in range(roundi(seconds / DT)):
		var ep: Array[Vector2] = []
		var ev: Array = []
		var er: Array = []
		for e: Array in foes:
			ep.append(e[0])
			ev.append(e[1])
			er.append(FOE_R)
		var kp: Array[Vector2] = []
		var kk: Array = []
		for k: Array in pickups:
			kp.append(k[0])
			kk.append(k[1])
		c.enemy_vel = ev
		c.enemy_r = er
		c.pickup_kinds = kk
		var goal: Vector2 = AT if t < goal_until else Vector2.INF
		var out: PackedFloat32Array = bot.decide(0, me, CENTER, t, ep, none, kp, goal, c)
		me += Vector2(out[0], out[1]).limit_length(1.0) * SmashBot.WALK_SPEED * DT
		t += DT
		for e: Array in foes:
			e[0] = (e[0] as Vector2) + (e[1] as Vector2) * DT
			gap = minf(gap, (e[0] as Vector2).distance_to(me) - FOE_R - SmashBot.BODY)
		for k: Array in pickups.duplicate():
			if (k[0] as Vector2).distance_to(me) < 11.0:
				picked.append(int(k[1]))
				picked_t.append(t)
				pickups.erase(k)
		path.append(me)
	return {"path": path, "gap": gap, "picked": picked, "picked_t": picked_t}


## The passing foe: a line PASS_LINE px above the shrine's centre, walked left to right.
func _bs_pass(line: float = PASS_LINE) -> Array:
	return [[AT + Vector2(-PASS_REACH, -line), Vector2(PASS_SPEED, 0)]]


## The casual's margin from a foe's body, px.
func _bs_margin() -> float:
	return float(SmashBot.PERSONAS[SmashBot.CASUAL].margin)


func _bs_pass_secs() -> float:
	return PASS_REACH * 2.0 / PASS_SPEED


## Ticks of `path` outside the World's circle (Tuning's default radius) round AT.
func _bs_outs(path: Array[Vector2]) -> int:
	var radius: float = Tuning.new().shrine_radius
	var n: int = 0
	for at: Vector2 in path:
		if at.distance_to(AT) >= radius:
			n += 1
	return n


func test_she_holds_while_a_foe_walks_past() -> void:
	var radius: float = Tuning.new().shrine_radius
	assert_true(PASS_LINE + radius - SmashBot.SHRINE_EDGE >= _bs_margin() + FOE_R + SmashBot.BODY,
		"the far side of the hold circle is beyond the casual's margin")
	assert_true(PASS_START < radius - SmashBot.SHRINE_EDGE, "she starts inside the hold circle")
	var got := _bs_stage(SmashBot.new(11), AT + Vector2(0, -PASS_START), _bs_pass_secs(), _bs_pass(), [], {"hp": 5})
	assert_eq(_bs_outs(got.path), 0, "inside the World's circle on every tick of its pass")
	assert_true(float(got.gap) >= 0.0, "never touched (closest gap %.1f px)" % float(got.gap))


func test_a_foe_through_the_middle_takes_her_out_unhurt() -> void:
	var hold: float = Tuning.new().shrine_hold
	var radius: float = Tuning.new().shrine_radius
	var hold_r: float = radius - SmashBot.SHRINE_EDGE
	var secs: float = _bs_pass_secs() + hold + SLACK * 4.0
	var got := _bs_stage(SmashBot.new(12), AT, secs, _bs_pass(0.0), [], {"hp": 5})
	var path: Array[Vector2] = got.path
	assert_true(float(got.gap) >= 0.0, "never touched (closest gap %.1f px)" % float(got.gap))
	var out_at: int = -1
	for i: int in range(path.size()):
		if path[i].distance_to(AT) >= hold_r:
			out_at = i
			break
	assert_true(out_at >= 0, "she leaves the hold circle")
	# Once the foe has passed (beyond the centre by more than the casual's margin and both bodies), she is back
	# inside for shrine_hold.
	var passed: int = roundi((PASS_REACH + _bs_margin() + FOE_R + SmashBot.BODY) / PASS_SPEED / DT)
	var run: int = 0
	var best: int = 0
	for i: int in range(passed, path.size()):
		run = run + 1 if path[i].distance_to(AT) < radius else 0
		best = maxi(best, run)
	assert_true(best * DT >= hold, "back inside for shrine_hold once it has passed (%.2f s)" % (best * DT))


func test_at_her_hearts_floor_she_does_not_hold() -> void:
	var low := _bs_stage(SmashBot.new(11), AT + Vector2(0, -PASS_START), _bs_pass_secs(), _bs_pass(), [],
		{"hp": SmashBot.SHRINE_HOLD_HP})
	assert_true(_bs_outs(low.path) > 0, "at %d hearts she steps out" % SmashBot.SHRINE_HOLD_HP)
	var up := _bs_stage(SmashBot.new(11), AT + Vector2(0, -PASS_START), _bs_pass_secs(), _bs_pass(), [],
		{"hp": SmashBot.SHRINE_HOLD_HP + 1})
	assert_eq(_bs_outs(up.path), 0, "at %d she holds" % (SmashBot.SHRINE_HOLD_HP + 1))


func test_no_pickup_takes_her_off_a_shrine_she_is_paying() -> void:
	var best: int = 0
	for k: int in range(SmashBot.PICKUP_VALUE.size()):
		if SmashBot.PICKUP_VALUE[k] > SmashBot.PICKUP_VALUE[best]:
			best = k
	var hold: float = Tuning.new().shrine_hold
	var radius: float = Tuning.new().shrine_radius
	var got := _bs_stage(SmashBot.new(13), AT, hold + 1.0, [], [[AT + Vector2(20, 0), best]], {"hp": 5}, hold)
	var path: Array[Vector2] = got.path
	var outs: int = 0
	for i: int in range(roundi(hold / DT)):
		if path[i].distance_to(AT) >= radius:
			outs += 1
	assert_eq(outs, 0, "she stays inside for shrine_hold")
	assert_true((got.picked as Array).has(best), "then she fetches it")
	assert_true((got.picked_t as Array).is_empty() or float(got.picked_t[0]) >= hold, "once the goal is gone, not before")


func test_a_fallen_ally_still_takes_her_off() -> void:
	var ally := AT + Vector2(80, 0)
	assert_true(80.0 < SmashBot.RESCUE_REACH)
	var got := _bs_stage(SmashBot.new(14), AT, 2.0, [], [], {"hp": 5, "fallen": [ally]})
	var path: Array[Vector2] = got.path
	assert_true(_bs_outs(path) > 0, "she leaves the shrine")
	assert_true(path[path.size() - 1].distance_to(ally) < SmashBot.GOAL_STAND, "for the rescue")


# ----------------------------------------------------------- arena seat ---
## Frees a bare Arena of the seat test and every node it made that has no parent (as test_relic_view frees one).
func _bs_free_arena(a: Arena) -> void:
	for prop: Dictionary in a.get_property_list():
		var v: Variant = a.get(prop["name"])
		if v is Node and is_instance_valid(v) and v != a and (v as Node).get_parent() == null:
			(v as Node).free()
	a.free()


## The arena's own bot (ArenaSeats._bot_input: the view, its `humans` list, then decide) with no gold of her own,
## beside a human who stands in a team shrine beyond her SHRINE_RANGE: she hurries there, holds it from her first step
## into the World's circle, and is inside after every step until the human's gold has filled the pot (a wizard with no
## gold still counts as the second). Without the human in `humans` she would take herself for the last wizard, and
## with no gold she would never go.
func test_a_bot_seat_hurries_to_a_human_in_a_team_shrine_and_holds_it() -> void:
	var w := _bs_world([0, 1])
	var at: Vector2 = G.ARENA.get_center() + Vector2(-150, 0)
	var human: World.Player = w.players[0]
	human.pos = at
	human.gold = 1000.0
	var p: World.Player = w.players[1]
	p.pos = at + Vector2(300, 0)
	p.gold = 0.0
	_bs_shrine(w, at, Gamble.TEAM, COST * 2)
	var a := Arena.new()
	ArenaViewSync._apply_snapshot(a, w.snapshot(), true)
	var paid := false
	var was_in := false
	var outs: int = 0
	var t := 0.0
	while t < 300.0 / w.tune.player_speed + w.tune.team_pay_time + SLACK and not paid:
		var inputs := {0: PackedFloat32Array(STILL), 1: ArenaSeats._bot_input(a, 1)}
		w.step(DT, inputs)
		ArenaViewSync._apply_snapshot(a, w.snapshot(), true)
		a.time += DT
		t += DT
		for ev: Array in w.take_events():
			paid = paid or (int(ev[0]) == World.EV_SHRINE and int(ev[4]) / 16 == Gamble.TEAM)
		var now_in: bool = _bs_inside(w, 1, at)
		if was_in and not now_in and not paid:
			outs += 1
		was_in = was_in or now_in
	_bs_free_arena(a)
	assert_true(paid, "she walks to the human's team shrine and the pot is paid")
	assert_true(was_in, "she stood in it")
	assert_eq(outs, 0, "once in its circle she stays in it until it is")
