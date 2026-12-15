extends SceneTree
## ServerCfg (ui/server_cfg.gd): the server.cfg shipped beside the game picks the address, the --gateway flag beats
## it, and with no file a release build plays on the friends server and a dev build on this PC.
##   godot --headless --path realm/client -s res://tests/server_cfg_test.gd
## Prints one line: SERVER_CFG_TEST ok checks=N, or SERVER_CFG_TEST failed and the failed checks.

var _checks: int = 0
var _failed: PackedStringArray = []


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed.append(what)


func _initialize() -> void:
	var shipped: String = "# Horde and Hearth server\nhost = friends.example.org\nport = 7710\n"
	_check(ServerCfg.parse(shipped) == {"host": "friends.example.org", "port": 7710}, "host and port lines")
	_check(ServerCfg.parse("host=a.example:7720 # mine\n") == {"host": "a.example", "port": 7720}, "host:port, a comment")
	_check(ServerCfg.parse("HOST = b.example\r\n") == {"host": "b.example", "port": ServerCfg.DEFAULT_PORT}, "no port: 7700; CRLF; any case")
	_check(ServerCfg.parse("port = 7710\n").is_empty(), "no host: nothing")
	_check(ServerCfg.parse("host = c.example\nport = 99999\n")["port"] == ServerCfg.DEFAULT_PORT, "a port out of range is ignored")
	_check(ServerCfg.parse("").is_empty(), "empty file")
	_check(ServerCfg.pick("1.2.3.4:9", shipped, true) == "1.2.3.4:9", "--gateway beats server.cfg")
	_check(ServerCfg.pick("", shipped, true) == "friends.example.org:7710", "server.cfg in a release build")
	_check(ServerCfg.pick("", shipped, false) == "friends.example.org:7710", "server.cfg in a dev build")
	_check(ServerCfg.pick("", "", true) == "%s:7700" % ServerCfg.FRIENDS_HOST, "release, no file: the friends server")
	_check(ServerCfg.pick("", "", false) == ServerCfg.DEV_ADDR, "dev, no file: this PC")
	_check(ServerCfg.read_beside_game() == "", "the editor reads no file beside its own program")
	if _failed.is_empty():
		print("SERVER_CFG_TEST ok checks=%d" % _checks)
	else:
		print("SERVER_CFG_TEST failed checks=%d: %s" % [_checks, ", ".join(_failed)])
	quit(0 if _failed.is_empty() else 1)
