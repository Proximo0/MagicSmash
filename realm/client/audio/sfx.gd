class_name Sfx
extends Node
## The sound effects (audio/sfx/*.wav, made by tools/sfx/sfx.py): one autoload ("SfxBus") with a pool of voices.
## `Sfx.play("hit")` from anywhere; a name is a group, and a group with numbered files (hit_1, hit_2, hit_3)
## picks one at random with a little pitch jitter. Two limits keep 20,000 dying monsters from a wall of noise:
## at most VOICES sounds at once (a request with no free voice is dropped, unless it is an important one, which
## takes the oldest voice), and per group at most `limit` plays in any RATE_WINDOW_S. The master volume is the
## settings screen's (ShellSettings.volume, on the master bus); the EFFECTS bar (ShellSettings.effects) is under it.
## A third limit is for hordes: the monsters' attack sounds (HORDE, the bfxr ones of tools/sfx/bfxr_sfx.mjs) share
## at most HORDE_VOICES voices between them, so forty archers loosing at once leave room for her own blows, and
## they get a wider pitch jitter (HORDE_JITTER) so the same arrow twice never sounds like a machine.

const VOICES: int = 24
const RATE_WINDOW_S: float = 0.1
const DIR: String = "res://audio/sfx/"
const PITCH_JITTER: float = 0.06
## The monsters' attack groups, their shared voice cap and their pitch jitter.
const HORDE: Array[String] = ["spit", "splat", "acid_spit", "acid_land", "bolt_charge", "bolt_fire", "rune_hum",
	"rune_blast", "bow_draw", "arrow_loose", "arrow_thud", "axe_throw", "axe_land", "bomb_toss", "bomb_fuse",
	"bomb_boom", "wisp_call", "wisp_fly", "ground_fire", "fire_roar"]
const HORDE_VOICES: int = 6
const HORDE_JITTER: float = 0.12
## Group: [files, most plays per RATE_WINDOW_S, volume dB, important (may steal a voice)].
const GROUPS: Dictionary = {
	"hit": [["hit_1", "hit_2", "hit_3"], 2, -4.0, false],
	"spell": [["spell_1", "spell_2"], 2, -6.0, false],
	"crit": [["crit"], 1, -3.0, false],
	"crit_hit": [["bx_crit_1", "bx_crit_2", "bx_crit_3"], 1, -4.0, false],
	"hurt": [["hurt_1", "hurt_2"], 1, -3.0, false],
	"hero_death": [["hero_death"], 1, -2.0, true],
	"mon_small": [["mon_small_1", "mon_small_2", "mon_small_3"], 3, -9.0, false],
	"mon_big": [["mon_big_1", "mon_big_2"], 1, -4.0, false],
	"gold": [["gold"], 1, -6.0, false],
	"item": [["item"], 1, -5.0, false],
	"rare": [["rare"], 1, -4.0, true],
	"level_up": [["bx_level_up"], 1, -2.0, true],
	"horn": [["horn"], 1, -2.0, true],
	"boss_roar": [["boss_roar"], 1, -2.0, true],
	"boss_death": [["boss_death"], 1, -2.0, true],
	"portal": [["portal"], 1, -4.0, true],
	"ui_click": [["ui_click"], 2, -8.0, false],
	"ui_open": [["ui_open"], 1, -6.0, false],
	"ui_error": [["ui_error"], 1, -6.0, false],
	"bell": [["bell"], 1, -5.0, true],
	"far_bell": [["far_bell"], 1, -9.0, false],
	"lantern_post": [["lantern_post"], 1, -4.0, true],
	"lantern_won": [["lantern_won"], 1, -3.0, true],
	"lantern_lost": [["lantern_lost"], 1, -3.0, true],
	"moth_laugh": [["moth_laugh"], 1, -3.0, true],
	"thunder": [["thunder_1", "thunder_2"], 1, -4.0, true],
	"heartbeat": [["heartbeat"], 1, -5.0, true],
	"chest": [["chest"], 1, -5.0, false],
	"rite_toll": [["rite_toll"], 1, -4.0, true],
	"rite_chant": [["rite_chant"], 1, -3.0, true],
	"rite_won": [["rite_won"], 1, -3.0, true],
	"curse_wake": [["curse_wake"], 1, -4.0, true],
	"blood_moon": [["blood_moon"], 1, -3.0, true],
	"rare_spot": [["rare_spot"], 1, -4.0, true],
	"camp_alarm": [["camp_alarm"], 1, -3.0, true],
	"pick_strike": [["pick_strike_1", "pick_strike_2"], 3, -7.0, false],
	"rustle": [["rustle_1", "rustle_2"], 3, -6.0, false],
	"spit": [["spit_1", "spit_2"], 2, -11.0, false],
	"splat": [["splat_1", "splat_2"], 2, -9.0, false],
	"acid_spit": [["bx_acid_spit_1", "bx_acid_spit_2"], 2, -9.0, false],
	"acid_land": [["bx_acid_land_1", "bx_acid_land_2"], 2, -8.0, false],
	"bolt_charge": [["bolt_charge_1", "bolt_charge_2"], 1, -9.0, false],
	"bolt_fire": [["bolt_fire_1", "bolt_fire_2"], 2, -6.0, false],
	"rune_hum": [["rune_hum_1", "rune_hum_2"], 1, -7.0, false],
	"rune_blast": [["rune_blast_1", "rune_blast_2"], 1, -4.0, false],
	"bow_draw": [["bow_draw_1", "bow_draw_2"], 2, -9.0, false],
	"arrow_loose": [["bx_arrow_loose_1", "bx_arrow_loose_2", "bx_arrow_loose_3"], 3, -7.0, false],
	"arrow_thud": [["bx_arrow_hit_1", "bx_arrow_hit_2", "bx_arrow_hit_3"], 2, -8.0, false],
	"axe_throw": [["bx_axe_throw_1", "bx_axe_throw_2"], 2, -8.0, false],
	"axe_land": [["bx_axe_hit_1", "bx_axe_hit_2"], 2, -6.0, false],
	"bomb_toss": [["bx_bomb_toss_1", "bx_bomb_toss_2"], 2, -8.0, false],
	"bomb_fuse": [["bx_bomb_fuse_1", "bx_bomb_fuse_2"], 2, -10.0, false],
	"bomb_boom": [["bx_bomb_boom_1", "bx_bomb_boom_2"], 2, -4.0, false],
	"wisp_call": [["bx_wisp_cast_1", "bx_wisp_cast_2"], 1, -6.0, false],
	"wisp_fly": [["bx_wisp_fly_1", "bx_wisp_fly_2"], 2, -10.0, false],
	"ground_fire": [["bx_ground_fire_1", "bx_ground_fire_2"], 1, -6.0, false],
	"fire_roar": [["bx_flame_roar_1", "bx_flame_roar_2"], 1, -5.0, false],
	"shard_raise": [["bx_shard_raise_1", "bx_shard_raise_2"], 1, -8.0, false],
	"shard_fling": [["bx_shard_fling_1", "bx_shard_fling_2"], 2, -7.0, false],
	"poison_aim": [["bx_poison_aim_1", "bx_poison_aim_2"], 1, -9.0, false],
	"poison_spit": [["bx_poison_spit_1", "bx_poison_spit_2"], 2, -7.0, false],
	"poison_hiss": [["bx_poison_hiss_1", "bx_poison_hiss_2"], 1, -6.0, false],
	"wolf_howl": [["wolf_howl_1", "wolf_howl_2"], 1, -5.0, false],
	"ghost_moan": [["ghost_moan_1", "ghost_moan_2"], 1, -6.0, false],
	"vampire_hiss": [["vampire_hiss_1", "vampire_hiss_2"], 1, -6.0, false],
	"anvil": [["anvil_1", "anvil_2"], 1, -5.0, false],
	"coins": [["coins_1", "coins_2"], 1, -6.0, false],
	"card": [["card_1", "card_2"], 1, -5.0, false],
	"seal": [["seal"], 1, -5.0, false],
	"wings": [["wings_1", "wings_2"], 1, -8.0, false],
	"cast": [["cast_1", "cast_2"], 1, -6.0, false],
	"fish_catch": [["fish_catch_1", "fish_catch_2"], 1, -5.0, false],
	"fish_bite": [["fish_bite_1", "fish_bite_2"], 1, -3.0, false],
	"line_slack": [["line_slack"], 1, -6.0, false],
	"sizzle": [["sizzle_1", "sizzle_2"], 1, -6.0, false],
	"smelt": [["smelt"], 1, -6.0, false],
	"bind": [["bind"], 1, -5.0, false],
	"cairn": [["cairn"], 1, -6.0, false],
	"skill_up": [["skill_up"], 1, -3.0, true],
	"kill_tick": [["kill_tick_1", "kill_tick_2"], 2, -12.0, false],
	"pickup": [["pickup_1", "pickup_2"], 2, -10.0, false],
	"streak": [["streak_1", "streak_2", "streak_3"], 1, -4.0, true],
	"drop_magic": [["drop_magic"], 1, -6.0, false],
	"drop_epic": [["drop_epic"], 1, -4.0, true],
	"drop_prismatic": [["drop_prismatic"], 1, -1.0, true],
}

static var inst: Sfx = null
## Plays started and requests refused, by group (the tests read them).
var started: Dictionary = {}
var refused: int = 0
## The pitch asked of each group's last start (the tests read it).
var last_pitch: Dictionary = {}
var _streams: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _began: PackedFloat64Array = PackedFloat64Array()
## The group each voice last started (for the horde cap).
var _voice_group: PackedStringArray = PackedStringArray()
var _recent: Dictionary = {}
var _rng := RandomNumberGenerator.new()
## Set by a scripted run (--mute) or a test: requests are counted and limited but nothing is played.
var silent: bool = false


func _init() -> void:
	_rng.seed = 4242
	if inst == null:
		inst = self


func _ready() -> void:
	for g in GROUPS:
		for f in GROUPS[g][0]:
			var s := load(DIR + String(f) + ".wav") as AudioStream
			if s != null:
				_streams[f] = s
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
		_began.append(-100.0)
		_voice_group.append("")


## Every file name of every group.
static func files() -> PackedStringArray:
	var out := PackedStringArray()
	for g in GROUPS:
		out.append_array(PackedStringArray(GROUPS[g][0]))
	return out


## Starts a sound of the group `group` (`gain_db` is added; `pitch` scales its pitch, under the jitter: the runs of
## FieldFeel climb with it). True when it was started.
static func play(group: String, gain_db: float = 0.0, pitch: float = 1.0) -> bool:
	return inst != null and inst.request(group, gain_db, -1.0, pitch)


## `at` (seconds, tests only) stands in for the clock, so a test of the rate window does not depend on how fast the
## machine runs its loop (a busy station took longer than the window for 1000 requests, 24 Nov).
func request(group: String, gain_db: float = 0.0, at: float = -1.0, pitch: float = 1.0) -> bool:
	if not GROUPS.has(group):
		return false
	var spec: Array = GROUPS[group]
	var now: float = at if at >= 0.0 else Time.get_ticks_usec() / 1000000.0
	var recent: PackedFloat64Array = _recent.get(group, PackedFloat64Array())
	var kept := PackedFloat64Array()
	for t in recent:
		if now - t < RATE_WINDOW_S:
			kept.append(t)
	if kept.size() >= int(spec[1]):
		_recent[group] = kept
		refused += 1
		return false
	var horde: bool = HORDE.has(group)
	var v: int = -1 if horde and horde_busy(now) >= HORDE_VOICES else _free_voice(now, bool(spec[3]))
	if v < 0:
		_recent[group] = kept
		refused += 1
		return false
	kept.append(now)
	_recent[group] = kept
	var files: Array = spec[0]
	var file: String = String(files[_rng.randi() % files.size()])
	started[group] = int(started.get(group, 0)) + 1
	last_pitch[group] = pitch
	_began[v] = now
	_voice_group[v] = group
	if silent or not _streams.has(file) or ShellSettings.effects < 0.001:
		return true
	var p: AudioStreamPlayer = _voices[v]
	p.stream = _streams[file]
	p.volume_db = float(spec[2]) + gain_db + linear_to_db(ShellSettings.effects)
	# A climbing run keeps its steps clean: the jitter is a third as wide under a raised pitch.
	var wide: float = HORDE_JITTER if horde else PITCH_JITTER
	var jitter: float = wide if is_equal_approx(pitch, 1.0) else wide / 3.0
	p.pitch_scale = pitch * (1.0 + _rng.randf_range(-jitter, jitter))
	p.play()
	return true


## How many voices are sounding now.
func busy() -> int:
	var now: float = Time.get_ticks_usec() / 1000000.0
	var n: int = 0
	for i in _voices.size():
		if _is_busy(i, now):
			n += 1
	return n


## How many voices sound a monster's attack now (`now` in seconds, as `request` takes it).
func horde_busy(now: float) -> int:
	var n: int = 0
	for i in _voices.size():
		if HORDE.has(_voice_group[i]) and _is_busy(i, now):
			n += 1
	return n


func _is_busy(i: int, now: float) -> bool:
	if silent:
		return now - _began[i] < 0.3
	return _voices[i].playing


## An idle voice, else (for an important sound) the oldest one, else -1.
func _free_voice(now: float, important: bool) -> int:
	var oldest: int = 0
	for i in _voices.size():
		if not _is_busy(i, now):
			return i
		if _began[i] < _began[oldest]:
			oldest = i
	return oldest if important else -1
