class_name ServerCfg
extends RefCounted
## Where the game connects when it is started without --gateway: the file server.cfg beside the game's program (the
## Windows installer and the Linux download ship one), so the server's address can change without a new build.
##   # Horde and Hearth: the server this copy of the game plays on.
##   host = hordeandhearth.duckdns.org
##   port = 7700
##   connect = abc.at.ply.gg:41234
## `#` starts a comment; `host` may hold the port too (name:7700). `host` is the server's name: the certificate is
## checked against it, and the game connects to it, unless `connect` (HOST:PORT) names another address to dial: a
## tunnel such as playit.gg that leads to the server (docs/realm/ops.md, Friends behind CGNAT). The certificate is
## still checked against `host`, so the tunnel cannot read or change anything. With no file (or no host in it) a
## release build plays on the friends server (FRIENDS_HOST) and a dev build on this PC (DEV_ADDR). Only an
## exported game reads the file: the editor's program folder is not the game's.

const FILE_NAME: String = "server.cfg"
## The friends server's name (docs: realm/playtest/server/README.md). server.cfg overrides it.
const FRIENDS_HOST: String = "hordeandhearth.duckdns.org"
const DEFAULT_PORT: int = 7700
const DEV_ADDR: String = "127.0.0.1:7700"


## {"host": String, "port": int} from a server.cfg's text, with "connect": "HOST:PORT" when it names a tunnel to
## dial, or {} when it names no host.
static func parse(text: String) -> Dictionary:
	var host: String = ""
	var port: int = DEFAULT_PORT
	var dial: String = ""
	for raw in text.split("\n"):
		var line: String = raw.split("#", true, 1)[0].strip_edges()
		var kv: PackedStringArray = line.split("=", true, 1)
		if kv.size() != 2:
			continue
		var key: String = kv[0].strip_edges().to_lower()
		var val: String = kv[1].strip_edges()
		if key == "host" and not val.is_empty():
			var hp: PackedStringArray = val.split(":")
			host = hp[0]
			if hp.size() == 2 and hp[1].is_valid_int():
				port = int(hp[1])
		elif key == "port" and val.is_valid_int() and int(val) > 0 and int(val) < 65536:
			port = int(val)
		elif key == "connect":
			var cp: PackedStringArray = val.split(":")
			if cp.size() == 2 and not cp[0].is_empty() and cp[1].is_valid_int() and int(cp[1]) > 0 and int(cp[1]) < 65536:
				dial = val
	if host.is_empty():
		return {}
	if not dial.is_empty():
		return {"host": host, "port": port, "connect": dial}
	return {"host": host, "port": port}


## The address to connect to: the --gateway flag, else server.cfg's (its `connect` when it has one), else the
## build's default.
static func pick(flag: String, cfg_text: String, release: bool) -> String:
	if not flag.is_empty():
		return flag
	var c: Dictionary = parse(cfg_text)
	if not c.is_empty():
		return String(c.get("connect", "%s:%d" % [c["host"], c["port"]]))
	return "%s:%d" % [FRIENDS_HOST, DEFAULT_PORT] if release else DEV_ADDR


## The name the gateway's certificate must carry: server.cfg's host (also when the game dials a tunnel), the friends
## server's in a release build with no file; "" means the host dialed (the --gateway flag, a dev build).
static func pick_name(flag: String, cfg_text: String, release: bool) -> String:
	if not flag.is_empty():
		return ""
	var c: Dictionary = parse(cfg_text)
	if not c.is_empty():
		return String(c["host"])
	return FRIENDS_HOST if release else ""


## The text of server.cfg beside the exported game's program ("" in the editor, or when there is none).
static func read_beside_game() -> String:
	if not OS.has_feature("template"):
		return ""
	var path: String = OS.get_executable_path().get_base_dir().path_join(FILE_NAME)
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)
