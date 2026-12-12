class_name Music
extends Node
## The soundtrack (audio/music/hh_*.ogg, made by audio/music/src/render.sh with chipforge): one autoload
## ("MusicBus") with two players that crossfade between the looping tracks (title, town, a field's own, boss) and a third
## for the stings (the hero's death). `Music.play("town")` from anywhere; asking for the track that already plays
## does nothing. Its volume is the settings screen's MUSIC bar (ShellSettings.music), under the master volume. At
## zero, or `silent` (a scripted run's --mute, a test), nothing is decoded: the players stop, and the track asked
## for starts again when the volume comes back.

const DIR: String = "res://audio/music/"
## Track -> file. Each loops whole.
## "field" is THE FOOL'S ROAD's; each other field has its own ("field_1" THE HANGED WOOD .. "field_5" THE WORLD'S EDGE).
const TRACKS: Dictionary = {"title": "hh_title", "town": "hh_town", "field": "hh_field", "boss": "hh_boss",
	"field_1": "hh_wood", "field_2": "hh_marsh", "field_3": "hh_peaks", "field_4": "hh_tower", "field_5": "hh_edge"}
## Sting -> file. Each plays once over the track, which ducks under it.
const STINGS: Dictionary = {"death": "hh_death"}
const FADE_S: float = 1.5
const TRACK_DB: float = -7.0
const STING_DB: float = -4.0
const DUCK_DB: float = -12.0
const DUCK_FADE_S: float = 0.5
const QUIET: float = 0.001

## How long the quitting game waits for the audio server's next mix (see `_notification`).
const EXIT_MIX_MS: int = 150
static var inst: Music = null
## The track asked for ("" for none).
var current: String = ""
## Switches and stings asked for, by name (the tests read it).
var asked: Dictionary = {}
var silent: bool = false
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
## What each player holds, and how far it is faded in (0..1).
var _tracks: PackedStringArray = PackedStringArray(["", ""])
var _gain: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var _live: int = 0
var _sting: AudioStreamPlayer = null
var _duck: float = 0.0


func _init() -> void:
	if inst == null:
		inst = self


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE:
		# Stop and let go of every stream as the game quits: a track still playing at exit kept its stream and
		# playback alive past the engine's cleanup ("2 resources still in use at exit", the Linux kit's smoke test).
		for p in _players + ([_sting] if _sting != null else []):
			p.stop()
			p.stream = null
		_streams.clear()
		# The audio server drops a stopped playback on its next mix: give it one before the engine counts what is
		# still held.
		OS.delay_msec(EXIT_MIX_MS)
	if what == NOTIFICATION_PREDELETE and inst == self:
		inst = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for f in files():
		var s := load(DIR + f + ".ogg") as AudioStreamOggVorbis
		if s != null:
			s.loop = TRACKS.values().has(f)
			_streams[f] = s
	for i in 2:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_sting = AudioStreamPlayer.new()
	add_child(_sting)


## Every file name: the tracks, then the stings.
static func files() -> PackedStringArray:
	var out := PackedStringArray()
	for f in TRACKS.values():
		out.append(String(f))
	for f in STINGS.values():
		out.append(String(f))
	return out


## A field's own track (0 THE FOOL'S ROAD .. 5 THE WORLD'S EDGE; anything else the road's).
static func field_track(field: int) -> String:
	return "field_%d" % field if TRACKS.has("field_%d" % field) else "field"


## Crossfades to `track` (a key of TRACKS; "" fades out).
static func play(track: String) -> void:
	if inst != null:
		inst.switch_to(track)


## Plays the sting `name` (a key of STINGS) once over the track.
static func sting(name: String) -> void:
	if inst != null:
		inst.play_sting(name)


## True when the track changed. The player that is not sounding takes the new track; a track that is still
## fading out when it is asked for again fades back in from where it is.
func switch_to(track: String) -> bool:
	if track == current or not (track.is_empty() or TRACKS.has(track)):
		return false
	current = track
	asked[track] = int(asked.get(track, 0)) + 1
	if track.is_empty() or _tracks[_live] == track or _players.is_empty():
		return true
	_live = 1 - _live
	if _tracks[_live] != track:
		var p: AudioStreamPlayer = _players[_live]
		p.stop()
		p.stream = _streams.get(String(TRACKS[track]))
		_tracks[_live] = track
		_gain[_live] = 0.0
	return true


func play_sting(name: String) -> bool:
	if not STINGS.has(name):
		return false
	asked[name] = int(asked.get(name, 0)) + 1
	var s: AudioStream = _streams.get(String(STINGS[name]))
	if silent or s == null or _sting == null or ShellSettings.music < QUIET:
		return true
	_sting.stream = s
	_sting.volume_db = STING_DB + linear_to_db(ShellSettings.music)
	_sting.play()
	return true


func _process(delta: float) -> void:
	var vol: float = 0.0 if silent else ShellSettings.music
	var stinging: bool = _sting != null and _sting.playing
	if stinging and vol < QUIET:
		_sting.stop()
	_duck = move_toward(_duck, 1.0 if stinging else 0.0, delta / DUCK_FADE_S)
	for i in _players.size():
		var p: AudioStreamPlayer = _players[i]
		var want: float = 1.0 if i == _live and not current.is_empty() else 0.0
		_gain[i] = move_toward(_gain[i], want, delta / FADE_S)
		# The square root keeps the loudness even through a crossfade (equal power).
		var g: float = sqrt(_gain[i]) * vol
		if g < QUIET or p.stream == null:
			if p.playing:
				p.stop()
			continue
		p.volume_db = TRACK_DB + linear_to_db(g) + DUCK_DB * _duck
		if not p.playing and p.is_inside_tree():
			p.play()
