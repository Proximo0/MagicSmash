class_name WorldApprentices
extends RefCounted
## Apprentices for World: computer wizards that fill a seat (Player.ai; a human seat whose device went silent is
## played the same way until it speaks again, see Net). Static helpers; the first argument is the World.
##
## The rules (numbers in Tuning's "Apprentices" rows): World plays an apprentice that has no input this step with a
## SmashBot (make_apprentice; all of them decide every SmashBot.APPRENTICE_TICKS ticks on one shared_senses), and
## takes its level-up card the moment the hand is dealt (WorldLevels, on main). Its damage is x apprentice_damage and
## it counts apprentice_scale toward the party size (World.pscale, World.xp_needed). It never takes chests, tomes, cards,
## shrine bets or fate cards; the coins and gems it touches go to the nearest human (an away human's seat keeps her
## loot: is_human_seat); it takes a potion only at
## apprentice_potion_hp hearts or fewer and only while no standing human is hurt. Fallen, it gets up by itself
## after apprentice_up_time seconds without losing a life, except under DARKNESS. It answers a human's call.
## Seated with a class (Net.add_apprentice: the party's first missing role), it becomes a level 1 hero of it on the
## run's first step (take_class) and its brain plays that class; the rules above stack on top.


## `inputs` with an input for every apprentice that has none (the caller's dictionary when nothing is added).
static func with_inputs(w: World, inputs: Dictionary) -> Dictionary:
	var out := inputs
	var copied := false
	var ctx: Dictionary = {}
	var think := w._tick % SmashBot.APPRENTICE_TICKS == 0
	if not w.classes_taken: # the run's first step: apprentices seated with a class become heroes of it, once
		w.classes_taken = true
		join_for_reading(w) # FOUR OF WANDS's apprentice sits down first, so it takes its class with the others
		for p: World.Player in w._plist:
			take_class(w, p)
	for p: World.Player in w._plist:
		if not p.ai or inputs.has(p.slot):
			continue
		if not copied:
			out = inputs.duplicate()
			copied = true
		var bot: SmashBot = w.apprentice_bots.get(p.slot)
		if bot == null:
			bot = SmashBot.make_apprentice(int(w.rng.seed % 100000) * 10 + p.slot + 1)
			w.apprentice_bots[p.slot] = bot
		var decide := think or bot.thinks == 0
		if decide and ctx.is_empty():
			ctx = SmashBot.shared_senses(w)
		out[p.slot] = bot.apprentice_input(w, p, ctx if decide else {})
		if in_bower(w, p): # FOUR OF WANDS: it stands where the table sees it join, casting as ever
			var held: PackedFloat32Array = out[p.slot]
			held[0] = 0.0
			held[1] = 0.0
			out[p.slot] = held
	return out


## FOUR OF WANDS's apprentice sits down here, from the arena's centre: below the table, BOWER_CLEAR px and more from
## every seat (World.SEAT_OFFSETS), so the four wands the arena plants round it stand clear of the wizards.
const BOWER_AT := Vector2(0, 44)
const BOWER_CLEAR := 36.0


## FOUR OF WANDS, on the run's first step: an apprentice joins the table for this run in the lowest free seat, seated
## as Net.add_apprentice seats one at the lobby (the first free robe, the class of the party's first missing role at
## class level 1, the meta unlocks and the Seal's share of every seat, the run's redraws and banishes) and played by
## the World as any apprentice, but it sits down in its bower (BOWER_AT) and stands there for the run's first
## read_bower seconds (in_bower), while the arena shows it join; it has no roster row, so Arena keeps it
## (World.reading_seat). With all four seats taken, every wizard has read_full_hearts more hearts instead. Either is
## shown (Readings.SHOW_JOIN, SHOW_HEART) and credited.
static func join_for_reading(w: World) -> void:
	if not w.read_apprentice:
		return
	w.record.use("r_wands_4")
	if w.players.size() >= G.MAX_PLAYERS:
		for p: World.Player in w.players.values():
			p.max_hp += w.read_full_hearts
			p.hp += w.read_full_hearts
			w.emit(World.EV_READING, p.pos.x, p.pos.y - 14, Readings.SHOW_HEART, p.slot)
		return
	var slot := 0
	while w.players.has(slot):
		slot += 1
	var robes: Array = []
	var have: Array[int] = []
	for q: World.Player in w.players.values():
		robes.append(q.wizard)
		have.append(q.cls)
	var p := w.seat_wizard(slot, Wizards.first_free(slot, robes),
		{"ai": true, "away": false, "race": 0, "cls": role_class(have), "look": 0, "cls_level": 1})
	p.pos = G.ARENA.get_center() + BOWER_AT
	p.redraws = Upgrades.REDRAWS
	p.banishes = Upgrades.BANISHES
	w.meta_wizard(p)
	var v := Seals.values(w.seal)
	w.seal_wizard(p, v, int(v.hearts))
	if int(v.lives) > 0: # the table is a party now: the party's lives, as a lobby apprentice makes it
		for q: World.Player in w.players.values():
			q.lives = int(v.lives)
	w._plist.assign(w.players.values())
	w.record.join(slot)
	w.record.ai[slot] = true
	w.reading_seat = slot
	w.emit(World.EV_READING, p.pos.x, p.pos.y - 14, Readings.SHOW_JOIN, slot)


## True while FOUR OF WANDS's apprentice `p` stands in its bower: the run's first read_bower seconds (World.time).
static func in_bower(w: World, p: World.Player) -> bool:
	return p.slot == w.reading_seat and w.time < w.read_bower


## The roles an apprentice fills, first missing first, and the class that fills each: Net.APPRENTICE_ROLES, which seats
## the lobby's (tests/unit/test_world_readings.gd holds the two equal).
const ROLES: Array = [[Classes.ROLE_TANK, Classes.KNIGHT], [Classes.ROLE_HEALER, Classes.PRIEST],
	[Classes.ROLE_RANGED, Classes.ARCHER], [Classes.ROLE_DAMAGE, Classes.MAGE]]


## The class an apprentice takes beside a table of the classes `have`: the first of ROLES whose role none of them
## fills (a PALADIN's support counts as the tank), a MAGE when all are filled. Net.apprentice_class's rule.
static func role_class(have: Array[int]) -> int:
	var roles: Array[int] = []
	for c: int in have:
		var role := Classes.role(c)
		roles.append(Classes.ROLE_TANK if role == Classes.ROLE_SUPPORT else role)
	for row: Array in ROLES:
		if not roles.has(int(row[0])):
			return int(row[1])
	return Classes.MAGE


## An apprentice seated with a class (its seat's cls_level 1 or more: Net.add_apprentice) becomes a hero of that
## class and race at that level on the run's first step (with_inputs; after apply_meta, as Arena applies a human's
## hero). A seat with no class level, and an away human seat, keep what they have.
static func take_class(w: World, p: World.Player) -> void:
	if not p.ai or p.away or p.cls_level <= 0:
		return
	var h := Hero.make(p.race, p.cls, p.wizard) # a mage keeps the spell of her colour
	h.level = p.cls_level
	w.apply_hero(p, h.to_dict())


## True for a human's seat, whether she plays it or is away (her pad fell silent and an apprentice AI moves her):
## her loot stays hers. World.humans() leaves the away seats out.
static func is_human_seat(p: World.Player) -> bool:
	return not p.ai or p.away


## Every human seat, away or not, in slot order (is_human_seat): who is paid loot (THE EMPEROR's chests).
static func human_seats(w: World) -> Array[World.Player]:
	var out: Array[World.Player] = []
	for p: World.Player in w.players.values():
		if is_human_seat(p):
			out.append(p)
	return out


## True if wizard `p` may pick up a pickup of `kind` (always, for a human seat, away or not).
static func may_take(w: World, p: World.Player, kind: int) -> bool:
	if is_human_seat(p):
		return true
	if kind == World.PK_POTION:
		return p.hp <= int(w.tune.apprentice_potion_hp) and not human_hurt(w)
	return SmashBot.APPRENTICE_KINDS.has(kind)


## True while a standing human is missing a heart.
static func human_hurt(w: World) -> bool:
	for q: World.Player in w._plist:
		if q.alive and not q.ai and q.hp < q.max_hp:
			return true
	return false


## Who is paid for a coin or gem `p` touched: `p` on a human seat (away or not); for an apprentice the nearest human
## seat (standing first), else the apprentice itself.
static func payee(w: World, p: World.Player, kind: int) -> World.Player:
	if is_human_seat(p) or (kind != World.PK_COIN and kind != World.PK_GEM):
		return p
	var best: World.Player = null
	var bd := INF
	for q: World.Player in w._plist:
		if not is_human_seat(q):
			continue
		var d := q.pos.distance_to(p.pos) + (0.0 if q.alive else 1e6)
		if d < bd:
			bd = d
			best = q
	return best if best != null else p


## True when a fallen apprentice gets up by itself now (after apprentice_up_time; never under DARKNESS, whose
## rituals take longer: World.seal_ritual > 1). An away human seat never does: her lives are her own.
static func gets_up(w: World, p: World.Player) -> bool:
	return p.ai and not p.away and p.down and w.seal_ritual <= 1.0 and p.down_t >= w.tune.apprentice_up_time
