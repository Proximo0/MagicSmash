class_name FieldSound
extends Node
## Sound hooks of the field: `hook("kill")` and the like play a group of the sound effects (audio/sfx.gd, the
## files made by tools/sfx/sfx.py). Each hook has its own least gap, and Sfx limits voices and plays per group
## on top, so ten thousand monsters dying are a few thumps. Kills sound only near the listener (the hero).
## Hooks: hit (own health fell), kill, bigkill, skill, ult, melee, bless (a shrine's blessing), down, ally_down,
## raise, potion, bank, tide, boss, boss_down, portal, bad, chest_wake, chest_open, rite_post, rite_begin, rite_won,
## rite_failed, rare_spot (a named rare first comes into sight), tale_found, tale_met, tale_end (a story encounter),
## moon_rise (the Blood Moon rises), curse_take (she takes a curse shrine's curse), camp_wake, camp_broken, gather_strike, gather_rustle (her own work on a node), gather_done, gather_woke (a node woke a pack),
## mon_shot (monster shots loosed near her), mon_splat (a lobbed or bursting circle landing near her),
## and the casters' spells near her: acid_spit, acid_land, bolt_charge, bolt_fire, rune_hum, rune_blast, and the bands'
## bow_draw, arrow_loose, arrow_thud, axe_throw, axe_land, bomb_toss, bomb_fuse, bomb_boom, wisp_call, wisp_fly,
## ground_fire, fire_roar, shard_raise, shard_fling, poison_aim, poison_spit, poison_hiss (bfxr sounds, tools/sfx/bfxr_sfx.mjs): quieter the farther from her they are (ATTACK_FAR_DB).
## crit_hit: her own critical blow (a damage row's rank +8), a heavy crunch.
## The night kinds call as they come into view: night_howl, night_moan, night_hiss.
## The glades: wings (a flock rises as she comes near). The life skills: fish_cast (her line goes out), fish_bite
## (a fish took the bait: strike now), line_slack (it got away), fish_catch,
## cairn_draw (she begins on a cairn), skill_up (a life skill gained a level).
## Runs (FieldFeel): kill_tick (kills near her), melee (her blows) and pickup (coin into her haul) climb in pitch while
## they come quickly and start low again after a pause (`run`); streak marks her kill streak (25, 50, 100 ...);
## found_magic, found_epic and found_prismatic a piece found by its rarity.

## Each hook: the Sfx group it plays, least gap s.
const HOOKS: Dictionary = {
	"hit": ["hurt", 0.25],
	"kill": ["mon_small", 0.03],
	"bigkill": ["mon_big", 0.12],
	"melee": ["hit", 0.05],
	"skill": ["spell", 0.1],
	"ult": ["crit", 0.3],
	"crit_hit": ["crit_hit", 0.12],
	"bless": ["level_up", 0.3],
	"down": ["hero_death", 0.4],
	"ally_down": ["hurt", 0.3],
	"raise": ["bell", 0.3],
	"thunder": ["thunder", 3.0],
	"far_bell": ["far_bell", 30.0],
	"lantern_post": ["lantern_post", 2.0],
	"lantern_won": ["lantern_won", 2.0],
	"lantern_lost": ["lantern_lost", 2.0],
	"moth_laugh": ["moth_laugh", 2.0],
	"camp_alarm_far": ["camp_alarm", 4.0],
	"potion": ["item", 0.15],
	"bank": ["gold", 0.3],
	"tide": ["horn", 1.0],
	"boss": ["boss_roar", 1.0],
	"boss_down": ["boss_death", 1.0],
	"portal": ["portal", 1.0],
	"bad": ["ui_error", 0.2],
	"chest_wake": ["curse_wake", 1.0],
	"moon_rise": ["blood_moon", 1.0],
	"curse_take": ["curse_wake", 1.0],
	"chest_open": ["chest", 1.0],
	"rite_post": ["rite_toll", 1.0],
	"rite_begin": ["rite_chant", 1.0],
	"rite_won": ["rite_won", 1.0],
	"rare_spot": ["rare_spot", 2.0],
	"tale_found": ["bell", 2.0],
	"tale_met": ["rite_toll", 2.0],
	"tale_end": ["item", 0.5],
	"camp_wake": ["camp_alarm", 1.0],
	"camp_broken": ["rare", 1.0],
	"gather_strike": ["pick_strike", 0.4],
	"gather_rustle": ["rustle", 0.4],
	"gather_done": ["item", 0.3],
	"gather_woke": ["curse_wake", 1.0],
	"fish_cast": ["cast", 0.6],
	"fish_catch": ["fish_catch", 0.4],
	"fish_bite": ["fish_bite", 0.3],
	"line_slack": ["line_slack", 0.6],
	"cairn_draw": ["cairn", 0.6],
	"skill_up": ["skill_up", 1.0],
	"mon_shot": ["spit", 0.09],
	"mon_splat": ["splat", 0.15],
	"acid_spit": ["acid_spit", 0.12],
	"acid_land": ["acid_land", 0.2],
	"bolt_charge": ["bolt_charge", 0.3],
	"bolt_fire": ["bolt_fire", 0.1],
	"rune_hum": ["rune_hum", 0.4],
	"rune_blast": ["rune_blast", 0.2],
	"bow_draw": ["bow_draw", 0.25],
	"arrow_loose": ["arrow_loose", 0.08],
	"arrow_thud": ["arrow_thud", 0.12],
	"axe_throw": ["axe_throw", 0.2],
	"axe_land": ["axe_land", 0.15],
	"bomb_toss": ["bomb_toss", 0.2],
	"bomb_fuse": ["bomb_fuse", 0.3],
	"bomb_boom": ["bomb_boom", 0.15],
	"wisp_call": ["wisp_call", 0.5],
	"wisp_fly": ["wisp_fly", 0.25],
	"ground_fire": ["ground_fire", 0.35],
	"fire_roar": ["fire_roar", 0.3],
	"shard_raise": ["shard_raise", 0.4],
	"shard_fling": ["shard_fling", 0.12],
	"poison_aim": ["poison_aim", 0.3],
	"poison_spit": ["poison_spit", 0.12],
	"poison_hiss": ["poison_hiss", 0.25],
	"night_howl": ["wolf_howl", 12.0],
	"night_moan": ["ghost_moan", 10.0],
	"night_hiss": ["vampire_hiss", 8.0],
	"rite_failed": ["ui_error", 1.0],
	"wings": ["wings", 3.0],
	"kill_tick": ["kill_tick", 0.07],
	"pickup": ["pickup", 0.08],
	"streak": ["streak", 0.5],
	"found_magic": ["drop_magic", 0.25],
	"found_epic": ["drop_epic", 0.6],
	"found_prismatic": ["drop_prismatic", 1.0],
}
## Runs: a hook whose pitch climbs, and the most seconds between its plays that keep the run going.
const RUNS: Dictionary = {"kill_tick": 0.9, "melee": 0.8, "pickup": 1.2}
## Chests and rites sound only this near the listener (px).
const SITE_PX: float = 2000.0
## Monster shots and globs sound only this near the listener (px).
const ATTACK_PX: float = 420.0
## A monster's attack at the edge of ATTACK_PX is this many dB under one at her feet.
const ATTACK_FAR_DB: float = -9.0
## The hook a spell's stage plays as it begins (FieldCasts' stages: glob, pool, aim, bolt, rune, blast, spark, then
## FieldVolleys': draw, arrow, thud, axe, stuck, bomb, fuse, boom, call, wisp, fire line, flame, then FieldShards':
## raise, shard, poison aim, poison bolt, venom: the venom's sound is the strike that poisons her, or poisons her again).
const SPELL_HOOKS: Array[String] = ["", "acid_spit", "acid_land", "bolt_charge", "bolt_fire", "rune_hum", "rune_blast", "",
	"bow_draw", "arrow_loose", "arrow_thud", "axe_throw", "axe_land", "bomb_toss", "bomb_fuse", "bomb_boom", "wisp_call", "wisp_fly", "ground_fire", "fire_roar",
	"shard_raise", "shard_fling", "poison_aim", "poison_spit", "poison_hiss"]
## The call of each night kind as it comes into view (RealmLink.night_seen's order: werewolf, ghost, vampire).
const NIGHT_HOOKS: Array[String] = ["night_howl", "night_moan", "night_hiss"]
## Kills farther than this from the listener are silent (px).
const NEAR_PX: float = 900.0

var muted: bool = false
## The runs' and the kill streak's counts (the field client shares it for the hit-stop).
var feel: FieldFeel = FieldFeel.new()
## The last pitch each hook played at (the tests read it).
var pitched: Dictionary = {}
## Set when her kill streak crosses a mark (the field client shows it, then clears it).
var streak_mark: int = 0
## Where the hero is (set by the field client each frame).
var listener: Vector2 = Vector2.ZERO
## Hooks played, by name (the tests read it).
var played: Dictionary = {}
var _last: Dictionary = {}
## The core's tick and the shots near the listener at the last rows read (`from_rows`).
var _rows_tick: int = -1
var _near_shots: int = 0
## The night kinds in view at the last read (`from_night`).
var _night_seen: PackedInt32Array = PackedInt32Array()


func hook(name: String, pitch: float = 1.0, gain_db: float = 0.0) -> void:
	if not HOOKS.has(name):
		return
	var now: float = Time.get_ticks_usec() / 1000000.0
	# Never played yet: long ago (a hook may rest longer than the game has run).
	if now - float(_last.get(name, -1000000.0)) < float(HOOKS[name][1]):
		return
	_last[name] = now
	played[name] = int(played.get(name, 0)) + 1
	# A run climbs a step each time it is heard, so the steps are what the ear gets.
	if RUNS.has(name):
		pitch *= FieldFeel.pitch_of(feel.run_step(name, now, float(RUNS[name])))
	pitched[name] = pitch
	if not muted:
		Sfx.play(String(HOOKS[name][0]), gain_db, pitch)


## Her critical blows in a frame's damage rows (RealmLink.damage_rows: 4 ints, rank +8 her crit) crunch once.
func from_damage(rows: PackedInt32Array) -> void:
	for i in rows.size() / 4:
		if rows[i * 4 + 3] & 8 != 0:
			hook("crit_hit")
			return


## Plays the hooks the event rows of one frame call for. `me` is this hero's id.
func from_events(ev: PackedInt32Array, me: int) -> void:
	var kills: int = 0
	var big: bool = false
	for i in ev.size() / FieldFx.EV_STRIDE:
		var o: int = i * FieldFx.EV_STRIDE
		var mine: bool = ev[o + 1] == me
		match ev[o]:
			FieldFx.EV_KILL:
				if Vector2(ev[o + 5], ev[o + 6]).distance_to(listener) <= NEAR_PX:
					kills += 1
					big = big or (ev[o + 4] & (FieldFx.ELITE | FieldFx.CHAMPION)) != 0
			FieldFx.EV_CHEST:
				if Vector2(ev[o + 5], ev[o + 6]).distance_to(listener) <= SITE_PX:
					match ev[o + 3]:
						0:
							hook("chest_wake")
						1:
							hook("chest_open")
			FieldFx.EV_RITE:
				if Vector2(ev[o + 5], ev[o + 6]).distance_to(listener) <= SITE_PX:
					var names: Array[String] = ["rite_post", "rite_begin", "rite_won", "rite_failed", ""]
					hook(names[clampi(ev[o + 2], 0, 4)])
			FieldFx.EV_CAMP:
				if Vector2(ev[o + 5], ev[o + 6]).distance_to(listener) <= SITE_PX and ev[o + 3] >= 1:
					hook("camp_broken" if ev[o + 3] == 2 else "camp_wake")
			FieldFx.EV_MOON:
				if ev[o + 2] == 1:
					hook("moon_rise")
			FieldFx.EV_CURSE:
				if mine and ev[o + 3] == 0:
					hook("curse_take")
			FieldFx.EV_GATHER:
				if ev[o + 3] == 4 and Vector2(ev[o + 5], ev[o + 6]).distance_to(listener) <= SITE_PX:
					hook("gather_woke")
				if mine and ev[o + 3] == 5:
					hook("fish_bite")
				elif mine and ev[o + 3] == 6:
					hook("line_slack")
				if mine and ev[o + 3] == 2:
					hook("fish_catch" if ev[o + 4] == FieldNodes.KIND_FISH else "gather_done")
				elif mine and ev[o + 3] == 0:
					match ev[o + 4]:
						2:
							hook("gather_rustle")
						FieldNodes.KIND_FISH:
							hook("fish_cast")
						FieldNodes.KIND_CAIRN:
							hook("cairn_draw")
						_:
							hook("gather_strike")
			FieldFx.EV_SHRINE:
				if mine:
					hook("bless")
			FieldFx.EV_DOWN:
				hook("down" if mine else "ally_down")
			FieldFx.EV_RAISE:
				hook("raise")
			FieldFx.EV_BANK:
				if mine:
					hook("bank")
			FieldFx.EV_POTION:
				if mine:
					hook("potion")
			FieldFx.EV_SKILL:
				if mine:
					match ev[o + 2]:
						1:
							hook("melee")
						3:
							hook("ult")
						_:
							hook("skill")
	if big:
		hook("bigkill")
	elif kills > 0:
		hook("kill")
	if kills > 0:
		hook("kill_tick")
	# Her kill streak: a mark crossed sounds, higher for each mark up the list.
	var mark: int = feel.add_kills(FieldFeel.mine_of(ev), Time.get_ticks_usec() / 1000000.0)
	if mark > 0:
		streak_mark = mark
		hook("streak", 1.0 + 0.04 * FieldFeel.STREAK_MARKS.find(mark))


## The night kinds in view (RealmLink.night_seen, a count each): a kind that was out of view and now is in it
## sounds its call, a howl for werewolves, a moan for ghosts, a hiss for a vampire (each hook has its own rest).
func from_night(seen: PackedInt32Array) -> void:
	for k in mini(seen.size(), NIGHT_HOOKS.size()):
		if seen[k] > 0 and (k >= _night_seen.size() or _night_seen[k] == 0):
			hook(NIGHT_HOOKS[k])
	_night_seen = seen


## True when the stage of the spell row at `o` began after tick `last` (the rows before these): a row says how
## many ticks its stage has left and began with, so its first tick is known whenever it is first seen.
static func spell_began(rows: PackedFloat32Array, o: int, tick: int, last: int) -> bool:
	return tick - int(rows[o + 5] - rows[o + 4]) > last


## The gain (dB) of a monster's attack `d` px from her: 0 at her feet, ATTACK_FAR_DB at ATTACK_PX.
static func attack_gain(d: float) -> float:
	return ATTACK_FAR_DB * clampf(d / ATTACK_PX, 0.0, 1.0)


## Monster attacks from the effect rows (FieldFx shots: a bolt has radius 0, a lobbed or bursting circle lands when
## its ticks left reach 0): more shots in flight near the listener than last tick means some were loosed (a spit); a
## circle about to land near her is a splat. Read once a tick.
func from_rows(rows: PackedFloat32Array, tick: int) -> void:
	if tick == _rows_tick:
		return
	var last: int = _rows_tick
	_rows_tick = tick
	var shots: int = 0
	var landing: bool = false
	for o in range(0, rows.size() - FieldFx.STRIDE + 1, FieldFx.STRIDE):
		if int(rows[o]) == FieldFx.FX_SHOT and Vector2(rows[o + 1], rows[o + 2]).distance_to(listener) <= ATTACK_PX:
			shots += 1
			landing = landing or (rows[o + 3] > 0.0 and rows[o + 4] <= 1.0)
		elif int(rows[o]) == FieldFx.FX_SPELL and spell_began(rows, o, tick, last):
			# A spell's stage that began since the rows were last read, near her.
			var d: float = Vector2(rows[o + 1], rows[o + 2]).distance_to(listener)
			if d <= ATTACK_PX:
				hook(SPELL_HOOKS[clampi(FieldCasts.stage_of(rows, o), 0, SPELL_HOOKS.size() - 1)], 1.0, attack_gain(d))
	if shots > _near_shots:
		hook("mon_shot")
	if landing:
		hook("mon_splat")
	_near_shots = shots
