extends "res://tests/bot/cover/family.gd"
## The coverage family "second": each hero skill's second effect (docs/content_list.md § 47, class level
## Classes.SECOND_LEVEL), one row a skill keyed Classes.second_key (nova_ii, provoke_ii, volley_ii, sanctuary_ii,
## aegis_ii). Dealt by World.apply_hero of a HUMAN hero of that skill's class at the second level to the first seat
## before the first step; her play-bot plays her class from the seat (SmashBot.seat_class, ArenaSeats). Credited by the
## use counter where the effect acts (WorldPlayers._second): a nova that slows a foe it leaves standing, a provoke that
## holds a foe, a volley of piercing arrows, a fallen raised past 80 px, a shield that bursts as it ends.
##
## The state a row needs that a run's first CEILING seconds may never bring is staged at the deal, in the smallest way:
## a mage's bot novas only when cornered at the persona's nova hearts and NOVA II slows only a foe the blast leaves
## standing, so she starts at those hearts with a ring of foes too tough for one blast closing on her; VOLLEY II,
## PROVOKE II and AEGIS II are worth a charge on a crowd near her (SmashBot VOLLEY_PIERCE_R, PROVOKE_FOCUS_CROWD,
## AEGIS_BURST_R), so the same ring stands round her; SANCTUARY II raises a fallen anywhere, so the other seat starts
## fallen across the room, past SANCTUARY's own 80 px.

## The ring: how many foes, how far round her (px) and how tough (hp: a nova's 14 leaves them standing).
const RING_N := 8
const RING_R := 46.0
const RING_HP := 60.0
## How far from the priest the other seat lies fallen, px (well past SANCTUARY's radius, inside the leash).
const FALLEN_AWAY := 260.0


func family() -> String:
	return "second"


func keys() -> Array[String]:
	var out: Array[String] = []
	for s: int in range(Classes.skill_count()):
		out.append(Classes.second_key(s))
	return out


func deal(w: World, p: World.Player, key: String) -> void:
	var s := _skill_of(key)
	var h := Hero.make(Races.HUMAN, _class_of(s), p.wizard)
	h.level = Classes.SECOND_LEVEL
	w.apply_hero(p, h.to_dict())
	if s == Classes.SK_SANCTUARY:
		for q: World.Player in w.players.values():
			if q != p:
				q.pos = (p.pos + Vector2(FALLEN_AWAY, 0)).clamp(G.ARENA.position + Vector2(5, 6), G.ARENA.end - Vector2(5, 2))
				WorldPlayers._fall(w, q)
				break
		return
	if s == Classes.SK_NOVA:
		var persona := SmashBot.persona_from_name(Flags.get_arg("persona", "casual"))
		p.hp = mini(p.hp, int(SmashBot.PERSONAS[maxi(0, persona)].nova_hp))
	for i: int in range(RING_N):
		var e := w.spawn_enemy(World.GOBLIN, 0, p.pos + Vector2.from_angle(i * TAU / RING_N) * RING_R)
		e.hp = RING_HP
		e.maxhp = RING_HP


func credit(w: World, p: World.Player, key: String) -> int:
	return w.record.used_by(p.slot, key)


static func _skill_of(key: String) -> int:
	for s: int in range(Classes.skill_count()):
		if Classes.second_key(s) == key:
			return s
	return -1


## The first class whose skill is `s`.
static func _class_of(s: int) -> int:
	for c: int in range(Classes.count()):
		if Classes.skill(c) == s:
			return c
	return Classes.MAGE
