class_name Main
extends Node
## The entry scene. With `--server=host:port` (or --shots, --bot) it is the bare field client as before (the
## lockstep checks, the frame-rate station); otherwise it is the shell: title, login, heroes, town, and from a
## field gate the field client.
##   godot --path realm/client [-- --gateway=127.0.0.1:7700] [--check-server]   (no --gateway: server.cfg beside the game, ServerCfg)

const FIELD_FLAGS: PackedStringArray = ["server", "shots", "bot", "fake", "zooms"]


func _ready() -> void:
	_dev_hot_reload()
	var gateway: String = ""
	var field_only: bool = false
	var check: bool = false
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		if FIELD_FLAGS.has(kv[0]):
			field_only = true
		elif kv[0] == "gateway" and kv.size() > 1:
			gateway = kv[1]
		elif kv[0] == "check-server":
			check = true
	if field_only:
		add_child(RealmClient.new())
		return
	var shell := Shell.new()
	# No --gateway: the server.cfg beside the game (ServerCfg), else the friends server (release) or this PC (dev).
	var cfg_text: String = ServerCfg.read_beside_game()
	var release: bool = not OS.is_debug_build()
	shell.set_gateway(ServerCfg.pick(gateway, cfg_text, release), ServerCfg.pick_name(gateway, cfg_text, release))
	add_child(shell)
	shell.show_base(TitleScreen.new(), "title")
	if check:
		_check_server(shell)


## Dev only: the live reload watcher (dev/hot_reload.gd, docs/hot_reload.md) in a debug run with HH_HOT_RELOAD=1.
## Loaded by path, not preloaded: release exports leave dev/ out and never get here (OS.is_debug_build).
func _dev_hot_reload() -> void:
	if not OS.is_debug_build() or OS.get_environment("HH_HOT_RELOAD") != "1":
		return
	const PATH: String = "res://dev/hot_reload.gd"
	if not ResourceLoader.exists(PATH):
		return
	var w: Node = (load(PATH) as GDScript).new()
	w.name = "HotReload"
	get_tree().root.add_child.call_deferred(w)


## --check-server: connects the way the login does (TLS, the certificate checked), prints one line and quits:
##   CHECK_SERVER ok|failed addr=HOST:PORT release=true|false error=...
## For the downloads' tests and for a player whose game cannot reach the server (HordeAndHearth -- --check-server).
func _check_server(shell: Shell) -> void:
	var ok: bool = await shell.connect_gateway()
	var why: String = shell.link.last_error
	if not ok and why.is_empty():
		why = "cannot reach it"
	print("CHECK_SERVER %s addr=%s:%d release=%s error=%s" % ["ok" if ok else "failed", shell.gateway_host, shell.gateway_port, not OS.is_debug_build(), why])
	get_tree().quit(0 if ok else 1)
