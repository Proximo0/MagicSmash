extends Node
## Dev only: when the local realm-server restarts under a running game (realm/dev/hot_loop.sh server: the server saves
## its world, a rebuilt one loads it back), the bare field client joins again by itself, no relaunch. hot_reload.gd adds
## this node, so it exists only where the watcher does (a debug run with HH_HOT_RELOAD=1); release exports leave dev/
## out. A game joined with a gateway ticket (the shell's field) is left alone: its tickets come from the gateway.
##
## How: once the field has joined, when hot_loop.sh writes the file HH_HOT_SHOTS/relink (right after the new server has
## loaded the world), or when no new tick arrives for SILENT_S seconds (a server restarted by hand), the link is closed
## and opened again with the same address, class and race. The new link keeps saying HELLO (twice a second) until the server answers; the
## resumed server hands that HELLO the hero this client played (realm/server/src/resume.rs), and the field downloads.
## Prints `HOT_RELINK reconnecting after=N.Ns`, once in again `HOT_RELINK joined hero=N tick=N ms=N`, and 3 s later
## `HOT_RELINK checks passed=N failed=N`: the lockstep hash checks since the rejoin (failed must stay 0).

const SILENT_S: float = 1.5
## A frame longer than this counts as this long toward SILENT_S (a stalled frame is not a silent server).
const FRAME_CAP_S: float = 0.1
## How often the relink file is looked for.
const LOOK_S: float = 0.1

var _last_tick: int = -1
var _quiet: float = 0.0
var _joined_once: bool = false
var _relinking: bool = false
var _relink_ms: int = 0
var _client: RealmClient = null
var _look_t: float = 0.0
var _file_t: float = 0.0
var _relink_file: String = ""
var _check_at: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shots: String = OS.get_environment("HH_HOT_SHOTS")
	if shots.is_empty():
		shots = ProjectSettings.globalize_path("user://hot_shots")
	_relink_file = shots.path_join("relink")


func _process(delta: float) -> void:
	if not is_instance_valid(_client):
		_client = null
		_look_t -= delta
		if _look_t <= 0.0:
			_look_t = 1.0
			_client = _field(get_tree().root)
	var c: RealmClient = _client
	if c == null or c.embedded:
		_last_tick = -1
		_joined_once = false
		return
	var link: RealmLink = c.link
	var tick: int = link.confirmed_tick() if link.is_joined() else -1
	if _relinking and tick > 0:
		_relinking = false
		print("HOT_RELINK joined hero=%d tick=%d ms=%d" % [link.hero_id(), tick, Time.get_ticks_msec() - _relink_ms])
		_check_at = Time.get_ticks_msec() + 3000
	if _check_at > 0 and Time.get_ticks_msec() >= _check_at:
		_check_at = 0
		var n: Dictionary = link.counters()
		print("HOT_RELINK checks passed=%d failed=%d" % [int(n.get("hash_checks_passed", 0)), int(n.get("hash_checks_failed", 0))])
	if tick > 0:
		_joined_once = true
	if tick != _last_tick:
		_last_tick = tick
		_quiet = 0.0
		return
	_quiet += minf(delta, FRAME_CAP_S)
	_file_t += delta
	var asked: bool = false
	if _file_t >= LOOK_S:
		_file_t = 0.0
		asked = FileAccess.file_exists(_relink_file)
		if asked:
			DirAccess.remove_absolute(_relink_file)
	if not _joined_once or (_relinking and not asked) or (_quiet < SILENT_S and not asked):
		return
	print("HOT_RELINK reconnecting after=%.1fs%s" % [_quiet, " (asked)" if asked else ""])
	_relinking = true
	_relink_ms = Time.get_ticks_msec()
	_quiet = 0.0
	link.close()
	link.connect_to_host(c._host, c._port, c._hero_class, c._race)


func _field(n: Node) -> RealmClient:
	if n is RealmClient:
		return n as RealmClient
	for k: Node in n.get_children():
		var f: RealmClient = _field(k)
		if f != null:
			return f
	return null
