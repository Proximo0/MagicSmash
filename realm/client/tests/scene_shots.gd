extends SceneTree
## Films a fixed list of scenes, one PNG each, to catch visuals that went missing (water, weather, day and night,
## animals, monsters). Run by realm/dev/shots.sh (which builds the server, starts the gateway and compares); not on
## its own. One Godot process: for each field it starts a realm-server (no bots, no horde), joins it with the bare
## field client and steps the hour, weather and camera from scene to scene; then the town through the shell.
##
## The clock the sky reads is pinned (FieldSky.offset_s), the weather forced and the lightning held off, so two runs
## of the same build differ only by the small animations that follow the machine's own clock.
##
##   godot --path realm/client -s res://tests/scene_shots.gd -- --out=DIR --server-bin=FILE --gateway=HOST:PORT
##       --dev-cert=PEM [--port=7840] [--only=NAME,NAME]

## Where the day count stands for every scene: any whole number of days would do, this one is near today's.
const BASE_DAY: int = 1250000
## Frames a scene is played before its picture (30 a game second: --fixed-fps 30), a field's first after joining.
## Only the last DRAWN of them are drawn (RenderingServer.render_loop_enabled): without a graphics card drawing is
## nearly all the time. This needs --fixed-fps; shader TIME runs on drawn frames only, so it is the same every run.
const SETTLE: int = 45
const DRAWN: int = 6
const SIZE := Vector2i(960, 540)
## The heart is at (8151, 8094) in every field. `entry` is where the hero appears: 60 px south of a brook with frogs
## and reeds, so the water crosses the upper half of the picture (FieldBrook places it; a change that moves or
## removes it shows as a changed scene).
const FIELDS: Dictionary = {
	0: "8151,8026",
	1: "7831,9434",
	2: "8023,7706",
	3: "8215,7962",
	5: "",
}
## name, field, hour, weather, extra --fake flags. In field order: each field is joined once.
const SCENES: Array = [
	["marsh_brook_day", 1, 12.0, "clear", ""],
	["marsh_night_fireflies", 1, 23.0, "clear", ""],
	["marsh_night_storm", 1, 23.0, "storm", ""],
	["marsh_dawn_fog", 1, 3.6, "fog", ""],
	["road_day_rain", 0, 12.0, "rain", ""],
	["road_day_monsters", 0, 12.0, "clear", "night,bands"],
	["wood_dusk", 2, 19.0, "clear", ""],
	["peaks_snow_icy_brook", 3, 12.0, "snow", ""],
	["edge_ash", 5, 12.0, "ash", ""],
]
const TOWN: Array = ["town_day", 12.0]

var _out: String = ""
var _server_bin: String = ""
var _gateway: String = ""
var _port: int = 7840
var _only: PackedStringArray = PackedStringArray()
var _servers: Array[int] = []
var _taken: int = 0
## Per scene, what the game says it drew: small things a pixel count misses (a frog is a few dozen pixels).
var _facts: Dictionary = {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		if kv.size() < 2:
			continue
		match kv[0]:
			"out":
				_out = kv[1]
			"server-bin":
				_server_bin = kv[1]
			"gateway":
				_gateway = kv[1]
			"port":
				_port = int(kv[1])
			"only":
				_only = kv[1].split(",", false)
	_run.call_deferred()


func _wanted(name: String) -> bool:
	return _only.is_empty() or _only.has(name)


func _run() -> void:
	await process_frame
	root.size = SIZE
	DisplayServer.window_set_size(SIZE)
	var ok: bool = true
	var field: int = -1
	var client: RealmClient = null
	for s: Array in SCENES:
		if not _wanted(s[0]):
			continue
		if int(s[1]) != field:
			_leave(client)
			field = int(s[1])
			client = await _join(field)
			if client == null:
				print("SCENE_SHOTS failed: field %d was not joined (scene %s)" % [field, s[0]])
				ok = false
				break
		await _scene(client, s)
	_leave(client)
	if ok and _wanted(TOWN[0]):
		ok = await _town()
	_stop_servers()
	var f := FileAccess.open(_out.path_join("facts.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_facts, "\t"))
	f.close()
	print("SCENE_SHOTS %s shots=%d" % ["ok" if ok else "failed", _taken])
	quit(0 if ok else 1)


func _join(field: int) -> RealmClient:
	_stop_servers()
	var port: int = _port + field
	# --ticks: a server left behind by a killed run stops by itself after five minutes.
	var args: PackedStringArray = ["--port=%d" % port, "--field=%d" % field, "--seed=1", "--bots=0", "--monsters=0", "--ticks=6000"]
	if not String(FIELDS[field]).is_empty():
		args.append("--entry=%s" % FIELDS[field])
	_servers.append(OS.create_process(_server_bin, args))
	await create_timer(1.0, true, false, true).timeout
	var c := RealmClient.new()
	c._host = "127.0.0.1"
	c._port = port
	c._hero_class = 0
	c._window = SIZE
	c._mute = true
	c.hero_name = "SHOTS"
	root.add_child(c)
	# Real time, not frames: with --fixed-fps a frame is as quick as the machine draws it.
	RenderingServer.render_loop_enabled = false
	var until: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < until:
		await process_frame
		if c._hero_ready and int(c._world_info.get("tick", 0)) > 0:
			await _frames(SETTLE)
			return c
	_leave(c)
	return null


func _leave(c: RealmClient) -> void:
	if c != null:
		c.link.close()
		c.queue_free()


func _stop_servers() -> void:
	for pid in _servers:
		OS.kill(pid)
	_servers.clear()


## The sky's clock set so that it is `hour` now, on the same day every run.
func _pin(hour: float) -> void:
	FieldSky.day_s = FieldSky.DAY_S
	var at: float = float(BASE_DAY) * FieldSky.DAY_S + hour / 24.0 * FieldSky.DAY_S
	FieldSky.offset_s = at - Time.get_unix_time_from_system()


func _scene(c: RealmClient, s: Array) -> void:
	_pin(s[2])
	FieldSky.force_weather(s[3])
	c._fake = String(s[4]).split(",", false)
	# No lightning: a flash is chance and would whiten one run's picture and not the next's.
	c._air._flash_in = -1.0
	c._air._flash_age = -1.0
	for i in SETTLE:
		_pin(s[2])
		RenderingServer.render_loop_enabled = i >= SETTLE - DRAWN
		await process_frame
	c._air._flash_in = -1.0
	c._air._t = 100.0
	_pin(s[2])
	await _save(s[0])
	_facts[s[0]] = {"animals": c._wild.drawn, "monsters": c._monsters.count}
	RenderingServer.render_loop_enabled = false


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_out, name])
	_taken += 1


func _town() -> bool:
	_pin(TOWN[1])
	FieldSky.force_weather("clear")
	RenderingServer.render_loop_enabled = false
	var shell := Shell.new()
	shell.set_gateway(_gateway)
	root.add_child(shell)
	await _frames(2)
	root.size = SIZE
	DisplayServer.window_set_size(SIZE)
	var err: String = await shell.login("SHOTS")
	if err.is_empty():
		err = await shell.create_hero("SHOTS", 0, 1, 0)
	if err.is_empty():
		err = await shell.enter_town()
	if not err.is_empty():
		print("SCENE_SHOTS failed: town: ", err)
		return false
	var town: TownScreen = shell.base as TownScreen
	# The camera over the plaza, not on her: where she arrives is scattered.
	town.look_at = Village.arrive()
	for i in SETTLE * 2:
		_pin(TOWN[1])
		RenderingServer.render_loop_enabled = i >= SETTLE * 2 - DRAWN
		await process_frame
	await _save(TOWN[0])
	_facts[TOWN[0]] = {"town_pictures": town._village.drawn if town._village != null else 0}
	shell.link.close()
	return true
