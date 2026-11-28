extends "res://tests/bot/cover/family.gd"
## The coverage family "reading": every row of Readings.ROWS, dealt by World.apply_reading before the first step (the
## arena applied none, so it is the run's one Reading) and credited by its use counter: a Reading that is only merged
## numbers when it is applied, one with a rule where the rule fires. A row of Readings.UNBUILT is planned as unbuilt.


## FOUR OF PENTACLES's staged shrine timer, s, and where NINE OF PENTACLES's staged chest lies from her feet, px.
const STAGE_SHRINE := 5.0
const STAGE_CHEST := Vector2(0, 4)


func family() -> String:
	return "reading"


func keys() -> Array[String]:
	var out: Array[String] = []
	for row: Array in Readings.ROWS:
		out.append(row[Readings.KEY])
	return out


func unbuilt(key: String) -> bool:
	return Readings.UNBUILT.has(key)


func deal(w: World, p: World.Player, key: String) -> void:
	w.apply_reading(key)
	if key == "r_cups_2":
		_stage_bond(w, p)
	_stage_swords_pentacles(w, p, key)


## The state a Swords or Pentacles row (job R2b) needs before the robot's first CEILING seconds can credit it, staged
## at the deal in the smallest way. FOUR OF PENTACLES is credited when a shrine is due and none comes (the first is
## due at 40 s of fighting): the solo shrine's timer is brought down to STAGE_SHRINE s. NINE OF PENTACLES is credited
## for a chest's second item: a chest lies at her feet. The others are credited at the start (ACE OF SWORDS, THREE OF
## SWORDS, ACE and TEN OF PENTACLES), at the first elite (SEVEN OF SWORDS, at half the interval) or at the first gems
## (TEN OF SWORDS).
func _stage_swords_pentacles(w: World, p: World.Player, key: String) -> void:
	match key:
		"r_pent_4":
			w.shrine_t = STAGE_SHRINE
		"r_pent_9":
			WorldDrops._drop(w, World.PK_CHEST, p.pos + STAGE_CHEST, Vector2.ZERO, w.tune.chest_life)


func credit(w: World, _p: World.Player, key: String) -> int:
	return w.record.used(key)


## TWO OF CUPS acts on a hit on a wizard who holds fewer hearts than a standing mate (at even hearts a hit is a tie and
## takes her own heart), and the play-bots dodge well enough to go 40 s unhit: the dealt wizard starts one heart below
## the most a mate holds, without her start shield (World.Player.invuln) and with one goblin touching her, so the first
## step's contact is a real hit (WorldEnemies, WorldPlayers.hurt_player) that takes the mate's heart.
func _stage_bond(w: World, p: World.Player) -> void:
	var most := 0
	for q: World.Player in w.players.values():
		if q != p:
			most = maxi(most, q.hp)
	p.hp = clampi(most - 1, 1, p.max_hp)
	p.invuln = 0.0
	w.spawn_enemy(Bestiary.GOBLIN, 0, p.pos + Vector2(float(Bestiary.KINDS[Bestiary.GOBLIN][Bestiary.K_R]), 0.0))
