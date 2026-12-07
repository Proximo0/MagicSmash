extends TestCase
## The playtest tool's pure parts (tools/playtest_lib.gd): the boss rows a run lays (r.bosses).

const PlaytestLib := preload("res://tools/playtest_lib.gd")
const Career := preload("res://tools/career.gd")
const DT := 1.0 / 60.0


## Steps solo World `w` for `secs` of run clock with an idle wizard nothing can hurt, keeping the boss rows as the
## playtest does (PlaytestLib.track_boss after each step). Returns the open row.
func _step_rows(w: World, secs: float, row: Dictionary, r: Dictionary) -> Dictionary:
	for _i: int in int(secs / DT):
		var before: World.Enemy = w.boss
		var moments := w.record.moments.size()
		w.players[0].invuln = 99.0
		w.step(DT, {})
		row = PlaytestLib.track_boss(w, before, moments, row, r)
	return row


## A boss that gave way to the next one at its minute (Bosses._leave: it leaves, no bounty) is met, not slain, as
## Career.fallen reads a run from its moments: the chandelier still up at 10:00 closes its row unslain, the ghost writer
## that comes 2.5 s later has a row of its own, and a boss that falls is slain.
func test_a_boss_that_gave_way_is_met_not_slain() -> void:
	var w := World.new([0], 7)
	w.phase = World.PH_FIGHT
	w.wave = 10
	w.wave_time = 599.0
	var r := {"bosses": [], "arch": -1.0, "arch_slain": false}
	var chandelier: World.Enemy = w._spawn_boss(Bestiary.CHANDELIER, false)
	var row := PlaytestLib.track_boss(w, null, w.record.moments.size(), {}, r)
	assert_eq(str(row.get("kind", "")), "chandelier", "the chandelier's row opens")
	row = _step_rows(w, 4.0, row, r)
	assert_true(chandelier.dead, "the chandelier gave way at 10:00")
	assert_false(Career.fallen(w.record).has("chandelier"), "the record saw no chandelier fall")
	assert_eq((r.bosses as Array).size(), 1, "its row closed")
	var gave_way: Dictionary = r.bosses[0]
	assert_eq(str(gave_way.kind), "chandelier")
	assert_false(bool(gave_way.slain), "a boss that gave way is met, not slain")
	assert_near(float(gave_way.fight), 1.0, 0.05, "met from 9:59 to 10:00")
	assert_true(w.boss != null and w.boss.type == Bestiary.GHOSTWRITER, "the ghost writer came")
	assert_eq(str(row.get("kind", "")), "ghostwriter", "with a row of its own")
	var ghost: World.Enemy = w.boss
	var before: World.Enemy = w.boss
	var moments := w.record.moments.size()
	w._kill_enemy(ghost, 0)
	row = PlaytestLib.track_boss(w, before, moments, row, r)
	assert_true(row.is_empty())
	assert_eq((r.bosses as Array).size(), 2)
	assert_true(bool(r.bosses[1].slain), "a boss that falls is slain")
	assert_false(bool(r.bosses[0].slain))
	assert_eq(float(r.arch), -1.0, "no final boss met")



## The damage table (r.damage, the `damage:` line, the JSON): each relic by its own key, and every source's hits added,
## never one source's written over another's: two relics, a spell, the nova and JUSTICE keep their own rows, and two
## sources with no name of their own (the retired orbit and one past every list) add up under "other".
func test_the_damage_table_names_each_relic_and_adds_its_hits() -> void:
	var dealt := {
		Results.SRC_RELIC + Loot.RELIC_MJOLNIR: 120.0,
		Results.SRC_RELIC + Loot.RELIC_COAL: 30.0,
		Results.SRC_RELIC + Loot.RELIC_HYDRA: 7.5,
		World.SP_ARCANE: 400.0,
		Results.SRC_NOVA: 50.0,
		Results.SRC_JUSTICE: 25.0,
		Results.SRC_ORBIT: 4.0,
		Results.SRC_RELIC + Loot.RELIC_COUNT: 6.0,
	}
	var table: Dictionary = PlaytestLib.damage_table(dealt)
	assert_near(float(table.get("mjolnir", 0.0)), 120.0, 0.001, "MJOLNIR SHARD by its key")
	assert_near(float(table.get("coal", 0.0)), 30.0, 0.001, "PROMETHEUS' COAL by its key, not over MJOLNIR's")
	assert_near(float(table.get("hydra", 0.0)), 7.5, 0.001)
	assert_near(float(table.get(Upgrades.key(Upgrades.weapon_entry(World.SP_ARCANE)).trim_prefix("w_"), 0.0)), 400.0, 0.001)
	assert_near(float(table.get("nova", 0.0)), 50.0, 0.001)
	assert_near(float(table.get("justice", 0.0)), 25.0, 0.001)
	assert_near(float(table.get("orbit", 0.0)), 4.0, 0.001)
	assert_near(float(table.get("other", 0.0)), 6.0, 0.001, "a source past every list")
	var total := 0.0
	for k: String in table:
		total += float(table[k])
	assert_near(total, 642.5, 0.001, "every hit counted once")
	assert_eq(table.size(), 8)
	var twice := PlaytestLib.damage_table({Results.SRC_RELIC + Loot.RELIC_COUNT: 6.0, Results.SRC_RELIC + Loot.RELIC_COUNT + 1: 3.0})
	assert_near(float(twice.get("other", 0.0)), 9.0, 0.001, "two nameless sources add up")
