class_name FieldNature
extends Node2D
## The field's nature sounds (28 Dec 2026, round 6): the weather, the water and the animals you see, under the music
## and the fighting at the settings screen's AMBIENCE volume (the files: audio/nature/*.ogg, made by
## tools/sfx/nature.py; no outside recordings). Nothing is sent on the wire: FieldSky's hour and weather are the
## same on every client, and the calls follow the animals FieldWild draws.
## - Loops, faded by the hour, the weather and where she stands: rain (light, and heavy in a storm), wind, a brook
##   (its player sits at the nearest brook, so it grows as she walks to the water and pans to its side), and the
##   crickets of the night (from dusk, and not in the snow or the ash).
## - Calls, each from a place on the ground so it pans: a frog croaks as one on screen swells its throat (more often
##   at dusk, at night and in rain), a frog or fish goes plop into the water, songbirds by day (a chorus at dawn,
##   hushed by rain), an owl at night.
## Thunder stays FieldSound's (FieldAir only flashes in a storm). Everything ducks while she fights.

const DIR: String = "res://audio/nature/"
## Loop -> its level (dB) at full strength and full AMBIENCE volume. The files are mastered even with the ambience
## beds (RMS 0.09), whose level is Music.AMB_DB (-9 dB): the nature sits a little under the bed.
const LOOPS: Dictionary = {"rain_light": -9.0, "rain_heavy": -6.0, "wind": -10.0, "brook": -6.0, "night": -12.0}
## Call -> [files, level dB, how far it carries (px)].
const CALLS: Dictionary = {
	"frog": [["frog_1", "frog_2", "frog_3"], -13.0, 420.0],
	"frog_deep": [["frog_deep"], -14.0, 520.0],
	"plop": [["plop"], -12.0, 360.0],
	"bird": [["bird_1", "bird_2", "bird_3", "bird_4", "bird_5"], -13.0, 700.0],
	"owl": [["owl_1", "owl_2"], -12.0, 900.0],
}
## Voices for the calls (a call with no free voice is dropped: nature never crowds out the fight).
const VOICES: int = 5
## A loop moves this much of its strength a second (fades of about 2 s).
const FADE_PER_S: float = 0.5
## While she fights, everything here drops to this share.
const FIGHT_DUCK: float = 0.45
## The brook is heard from this far (px) from its middle line; looked for every BROOK_EVERY_S on rings round her.
const BROOK_HEAR_PX: float = 300.0
const BROOK_EVERY_S: float = 0.25
const BROOK_RINGS: Array[float] = [0.0, 90.0, 180.0, 270.0]
## Calls a second at their busiest: birds by day (doubled in the dawn chorus), owls at night.
const BIRDS_PER_S: float = 0.22
const OWLS_PER_S: float = 0.035
## The dawn chorus: at the height of dawn the birds call this many times more than by day (plus one).
const DAWN_CHORUS: float = 2.5
## Birds and owls call from this far from her (px), somewhere round her.
const CALL_NEAR_PX: float = 90.0
const CALL_FAR_PX: float = 320.0
## At most this many frogs croak in any second, and each visible croak is heard with frog_odds.
const CROAKS_PER_S: float = 1.6
## At most this many splashes a second are heard (a pond of jumping fish on screen is not a drum).
const PLOPS_PER_S: float = 0.7
## A big frog's croak in place of a small one's this share of the time.
const DEEP_SHARE: float = 0.15
const QUIET: float = 0.001
## Fields (0 THE FOOL'S ROAD .. 5 THE WORLD'S EDGE): songbirds' share, owls', crickets'.
const FIELD_LIFE: Array = [
	[1.0, 0.6, 1.0],
	[0.7, 1.0, 0.8],
	[0.5, 0.6, 0.6],
	[0.25, 0.3, 0.0],
	[0.6, 0.8, 0.7],
	[0.0, 0.0, 0.0],
]

var muted: bool = false
## What played, by name (tests, the debug line).
var played: Dictionary = {}
## Each loop's strength now (0..1, before the AMBIENCE volume).
var gains: Dictionary = {}
## The nearest brook point (the brook player's place) and how far it is from her (INF none near).
var brook_at: Vector2 = Vector2.ZERO
var brook_px: float = INF

var _loops: Dictionary = {}
var _voices: Array[AudioStreamPlayer2D] = []
var _streams: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _brook_t: float = 0.0
var _croak_budget: float = 0.0
var _plop_budget: float = 0.0
var _field: int = -1


func _ready() -> void:
	_rng.randomize()
	for n: String in LOOPS:
		var s := load(DIR + n + ".ogg") as AudioStreamOggVorbis
		if s == null:
			continue
		s.loop = true
		_streams[n] = s
		var p: Node = AudioStreamPlayer2D.new() if n == "brook" else AudioStreamPlayer.new()
		p.set("stream", s)
		if p is AudioStreamPlayer2D:
			(p as AudioStreamPlayer2D).max_distance = BROOK_HEAR_PX
		add_child(p)
		_loops[n] = p
		gains[n] = 0.0
	for c: String in CALLS:
		for f: String in CALLS[c][0]:
			var s := load(DIR + f + ".ogg") as AudioStreamOggVorbis
			if s != null:
				_streams[f] = s
	for i in VOICES:
		var v := AudioStreamPlayer2D.new()
		add_child(v)
		_voices.append(v)


func _notification(what: int) -> void:
	# Let go of every stream as the game quits (a playing stream kept alive past the engine's cleanup is reported as
	# a leak by the Linux smoke test; Music does the same).
	if what == NOTIFICATION_EXIT_TREE:
		for p: Node in _loops.values():
			p.call("stop")
			p.set("stream", null)
		for v in _voices:
			v.stop()
			v.stream = null
		_streams.clear()


## Each loop's strength (0..1) for `field` at day share `u` under weather `wx` (FieldSky.weather), her brook `bpx`
## px off (INF none), fighting or not.
static func mix(field: int, u: float, wx: PackedFloat32Array, bpx: float, fighting: bool) -> Dictionary:
	var rain: float = wx[0] if wx.size() > 0 else 0.0
	var wind: float = wx[2] if wx.size() > 2 else 0.0
	var life: Array = FIELD_LIFE[clampi(field, 0, FIELD_LIFE.size() - 1)]
	var heavy: float = smoothstep(0.38, 0.55, rain)
	var duck: float = FIGHT_DUCK if fighting else 1.0
	var out: Dictionary = {}
	out["rain_light"] = smoothstep(0.02, 0.25, rain) * (1.0 - heavy) * duck
	out["rain_heavy"] = heavy * duck
	out["wind"] = smoothstep(0.2, 0.9, wind) * duck
	var near: float = 0.0 if bpx == INF else 1.0 - smoothstep(0.0, BROOK_HEAR_PX, bpx)
	# The brook under the downpour: partly drowned.
	out["brook"] = (1.0 if FieldBrook.on(field) and near > 0.0 else 0.0) * (1.0 - 0.4 * heavy) * duck
	var dark: float = FieldSky.dark(u)
	out["night"] = dark * float(life[2]) * (1.0 - smoothstep(0.1, 0.4, rain)) * (1.0 - 0.5 * smoothstep(0.5, 1.0, wind)) * duck
	return out


## Songbird calls a second: by day, a chorus at dawn, hushed by rain and strong wind.
static func bird_rate(field: int, u: float, wx: PackedFloat32Array) -> float:
	var life: Array = FIELD_LIFE[clampi(field, 0, FIELD_LIFE.size() - 1)]
	var dawn: float = FieldSky.warm(u) if u < 0.5 else 0.0
	var wet: float = smoothstep(0.05, 0.35, wx[0]) if wx.size() > 0 else 0.0
	var gale: float = smoothstep(0.6, 1.0, wx[2]) if wx.size() > 2 else 0.0
	return BIRDS_PER_S * float(life[0]) * sqrt(1.0 - FieldSky.dark(u)) * (1.0 + DAWN_CHORUS * dawn) * (1.0 - 0.85 * wet) * (1.0 - 0.6 * gale)


## Owl calls a second: at night, not in rain.
static func owl_rate(field: int, u: float, wx: PackedFloat32Array) -> float:
	var life: Array = FIELD_LIFE[clampi(field, 0, FIELD_LIFE.size() - 1)]
	var wet: float = smoothstep(0.05, 0.3, wx[0]) if wx.size() > 0 else 0.0
	return OWLS_PER_S * float(life[1]) * smoothstep(0.6, 1.0, FieldSky.dark(u)) * (1.0 - wet)


## The share of the frogs' visible croaks that are heard: some by day, most at dusk and night, all in rain.
static func frog_odds(u: float, wx: PackedFloat32Array) -> float:
	var rain: float = wx[0] if wx.size() > 0 else 0.0
	var dusk: float = FieldSky.warm(u) if u > 0.5 else 0.0
	return clampf(0.3 + 0.6 * FieldSky.dark(u) + 0.4 * dusk + 2.5 * rain, 0.0, 1.0)


## The nearest point on a brook's middle line to `p` (looked for on rings round her), or INF in x when none is near.
static func nearest_brook(field: int, p: Vector2) -> Vector2:
	var best := Vector2(INF, INF)
	if not FieldBrook.on(field):
		return best
	for r: float in BROOK_RINGS:
		var steps: int = 1 if r == 0.0 else 8
		for i in steps:
			var mid: Vector2 = _to_brook(field, p + Vector2.from_angle(TAU * float(i) / float(steps)) * r, 1)
			if mid.x != INF and (best.x == INF or mid.distance_to(p) < best.distance_to(p)):
				best = mid
	# The probe's distance is a straight-line guess from the slope: a few more steps settle on the line itself.
	return best if best.x == INF else _to_brook(field, best, 3)


## Steps from `q` toward the brook's middle line `n` times along the slope (INF in x if no brook is near).
static func _to_brook(field: int, q: Vector2, n: int) -> Vector2:
	for k in n:
		var pr: Vector3 = FieldBrook.probe(field, q)
		if pr.x == INF:
			return Vector2(INF, INF) if k == 0 else q
		if pr.x < 1.0:
			return q
		var fl: Vector2 = FieldBrook.flow(field, q)
		q += Vector2(fl.y, -fl.x) * -pr.z * pr.x
	return q


## One frame: `croaks` the frogs that began a croak on screen since the last frame, `plops` animals that went into
## the water (FieldWild).
func step(delta: float, field: int, u: float, wx: PackedFloat32Array, hero: Vector2, croaks: PackedVector2Array,
		plops: PackedVector2Array, fighting: bool) -> void:
	if field != _field:
		_field = field
		_brook_t = 0.0
	_brook_t -= delta
	if _brook_t <= 0.0:
		_brook_t = BROOK_EVERY_S
		var b: Vector2 = nearest_brook(field, hero)
		brook_px = INF if b.x == INF else b.distance_to(hero)
		if b.x != INF:
			brook_at = b
	var want: Dictionary = mix(field, u, wx, brook_px, fighting)
	var vol: float = 0.0 if muted else ShellSettings.ambience
	for n: String in LOOPS:
		gains[n] = move_toward(float(gains.get(n, 0.0)), float(want.get(n, 0.0)), delta * FADE_PER_S)
		var p: Node = _loops.get(n)
		if p == null:
			continue
		if p is AudioStreamPlayer2D:
			(p as AudioStreamPlayer2D).global_position = brook_at
		var g: float = float(gains[n]) * vol
		if g < QUIET:
			if p.call("is_playing"):
				p.call("stop")
			continue
		p.set("volume_db", float(LOOPS[n]) + linear_to_db(g))
		if not p.call("is_playing") and is_inside_tree():
			# Each loop starts somewhere in its length, so two fields never begin on the same drop.
			var s: AudioStream = p.get("stream")
			p.call("play", _rng.randf() * (s.get_length() if s != null else 0.0))
	var duck: float = FIGHT_DUCK if fighting else 1.0
	# Frogs: the croaks the eye sees, a few a second at most.
	_croak_budget = minf(_croak_budget + delta * CROAKS_PER_S, CROAKS_PER_S)
	var odds: float = frog_odds(u, wx)
	for c in croaks:
		if _croak_budget >= 1.0 and _rng.randf() < odds:
			_croak_budget -= 1.0
			call_at("frog_deep" if _rng.randf() < DEEP_SHARE else "frog", c, duck, vol)
	_plop_budget = minf(_plop_budget + delta * PLOPS_PER_S, 1.0)
	for c in plops:
		if _plop_budget >= 1.0:
			_plop_budget -= 1.0
			call_at("plop", c, duck, vol)
	if _rng.randf() < bird_rate(field, u, wx) * delta:
		call_at("bird", hero + _round_her(), duck, vol)
	if _rng.randf() < owl_rate(field, u, wx) * delta:
		call_at("owl", hero + _round_her(), duck, vol)


func _round_her() -> Vector2:
	return Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(CALL_NEAR_PX, CALL_FAR_PX)


## Plays a call (a key of CALLS) from `at` on the ground, if a voice is free.
func call_at(name: String, at: Vector2, duck: float = 1.0, vol: float = -1.0) -> void:
	if not CALLS.has(name):
		return
	played[name] = int(played.get(name, 0)) + 1
	if vol < 0.0:
		vol = 0.0 if muted else ShellSettings.ambience
	var g: float = vol * duck
	if g < QUIET:
		return
	var files: Array = CALLS[name][0]
	var s: AudioStream = _streams.get(String(files[_rng.randi() % files.size()]))
	if s == null:
		return
	for v in _voices:
		if not v.playing and v.is_inside_tree():
			v.stream = s
			v.global_position = at
			v.max_distance = float(CALLS[name][2])
			v.volume_db = float(CALLS[name][1]) + linear_to_db(g)
			v.pitch_scale = _rng.randf_range(0.94, 1.06)
			v.play()
			return
