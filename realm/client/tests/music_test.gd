extends SceneTree
## The soundtrack in the real tree (the MusicBus autoload, audio/music.gd), with no server: every track is asked
## for in the order a player meets them (title, town, three fields' own, boss, back to a field), the crossfade is left to
## finish each time, the death sting plays over the last, and the music's volume at 0 stops every player.
##   godot --headless --path realm/client -s res://tests/music_test.gd
## Prints one line: MUSIC_TEST ok checks=N, or MUSIC_TEST failed and the failed checks.

var _checks: int = 0
var _failed: PackedStringArray = []


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed.append(what)


func _wait(secs: float) -> void:
	var until: int = Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame


func _initialize() -> void:
	await process_frame
	var m: Music = Music.inst
	_check(m != null and m.is_inside_tree(), "the MusicBus autoload is there")
	if m != null:
		ShellSettings.music = 0.6
		for track in ["title", "town", "field", "field_2", "field_5", "boss", Music.field_track(3)]:
			Music.play(track)
			await _wait(Music.FADE_S + 0.3)
			var live: AudioStreamPlayer = m._players[m._live]
			_check(m.current == track and live.playing and m._tracks[m._live] == track, "%s plays" % track)
			_check(not m._players[1 - m._live].playing, "the track before %s has stopped" % track)
			_check(absf(live.volume_db - (Music.TRACK_DB + linear_to_db(0.6))) < 0.2, "%s is at the music volume (%.1f dB)" % [track, live.volume_db])
		Music.sting("death")
		await _wait(Music.DUCK_FADE_S + 0.3)
		_check(m._sting.playing, "the death sting plays")
		_check(m._players[m._live].volume_db < Music.TRACK_DB + linear_to_db(0.6) + Music.DUCK_DB + 0.5, "the track ducks under the sting")
		ShellSettings.music = 0.0
		await _wait(0.2)
		_check(not m._players[0].playing and not m._players[1].playing and not m._sting.playing, "at volume 0 nothing plays")
		ShellSettings.music = 0.6
		await _wait(0.3)
		_check(m._players[m._live].playing, "the track starts again when the volume comes back")
		# The ambience beds: each field's and the town's load, play at their volume, fade over, and stop at 0.
		ShellSettings.ambience = 0.7
		for a in Music.AMBIENCES:
			_check(m._streams.has("amb_" + a), "the %s bed is loaded" % a)
		_check(Music.field_ambience(2) == "marsh" and Music.field_ambience(9) == "road", "a field's bed by its index")
		for a in ["wood", "town"]:
			Music.ambience(a)
			await _wait(Music.AMB_FADE_S * 2.0 + 0.4)
			_check(m._amb_loaded == a and m._amb.playing, "the %s bed plays" % a)
			_check(absf(m._amb.volume_db - (Music.AMB_DB + linear_to_db(0.7))) < 0.3, "%s is at the ambience volume (%.1f dB)" % [a, m._amb.volume_db])
		ShellSettings.ambience = 0.0
		await _wait(0.2)
		_check(not m._amb.playing, "at ambience 0 the bed stops")
		ShellSettings.ambience = 0.7
		Music.ambience("")
		await _wait(Music.AMB_FADE_S + 0.3)
		_check(not m._amb.playing, "no bed asked for, none plays")
		m.silent = true
		await _wait(0.2)
		_check(not m._players[m._live].playing, "silent (--mute) stops it")
	if _failed.is_empty():
		print("MUSIC_TEST ok checks=%d" % _checks)
	else:
		print("MUSIC_TEST failed")
		for f in _failed:
			print("  FAILED: " + f)
	quit(0 if _failed.is_empty() else 1)
