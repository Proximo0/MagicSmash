extends Node
## Dev only: live reload while the game runs. main.gd adds this node only in a debug run (the editor binary or
## a debug export) with HH_HOT_RELOAD=1 in the environment; release exports leave the dev/ folder out
## (export_presets.cfg) and never add it. How to use it: docs/hot_reload.md, realm/dev/hot_loop.sh.
##
## Every HH_HOT_POLL seconds (default 0.3) it looks at the file times of the project's .gd and .gdshader files:
## - a changed .gd is reloaded in place (GDScript.reload with its state kept: live nodes keep their member values,
##   new members start at their defaults), then every node running it is redrawn and, if it has one, its
##   `_hot_reloaded()` method is called (to rebuild what _ready built);
## - a changed .gdshader gets its new code (every material using it redraws with it);
## - realm.gdextension's module (bin/librealm_godot.so) changing is only reported: that fixed layer cannot be
##   swapped under a running game (docs/hot_reload.md says why); relaunch for changes to it.
## - Rust look rules (realm/godot/show): when the file HH_HOT_SHOTS/swap_rust appears (realm/dev/hot_loop.sh rust
##   writes it after building), it holds a realm-show library's path; RealmLink.hot_swap_rust loads it and the field
##   draws with the new rules from the worker's next frame. Needs a module built with `--features hot-reload`.
## - the local server restarting under the game (realm/dev/hot_loop.sh server): the child node dev/relink.gd joins the
##   field again, as the same hero in the kept world.
## After each reload, and when the file HH_HOT_SHOTS/shoot appears, it saves a screenshot of the window as
## HH_HOT_SHOTS/NNN_<name>.png (default user://hot_shots) and prints one line:
##   HOT_RELOAD ok|failed path=res://... ms=N        (failed: the old script keeps running; Godot printed why)
##   HOT_RELOAD ok|failed path=rust:<file> ms=N swaps=N   (a Rust swap; failed: the old rules keep running)
##   HOT_SHOT path=/abs/NNN_name.png ms=N           (ms: from seeing the file change to the picture on disk)

const SKIP_DIRS: PackedStringArray = [".godot", ".mcp", "addons", "bin", "art", "audio"]
## After a Rust swap, wait this long before the picture: the worker thread builds its next frame with the new rules
## after its next tick (20 a second), and the field takes the newest frame.
const RUST_SETTLE_S: float = 0.15

var _poll_s: float = 0.3
var _shots_dir: String = ""
var _times: Dictionary = {}
var _t: float = 0.0
var _shot_n: int = 0
var _busy: bool = false


static func wanted() -> bool:
	return OS.is_debug_build() and OS.get_environment("HH_HOT_RELOAD") == "1"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var poll: String = OS.get_environment("HH_HOT_POLL")
	if poll.is_valid_float():
		_poll_s = maxf(float(poll), 0.05)
	_shots_dir = OS.get_environment("HH_HOT_SHOTS")
	if _shots_dir.is_empty():
		_shots_dir = ProjectSettings.globalize_path("user://hot_shots")
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	for f in DirAccess.get_files_at(_shots_dir):
		if f.ends_with(".png") and f.substr(0, 3).is_valid_int():
			_shot_n = maxi(_shot_n, int(f.substr(0, 3)))
	_scan("res://", _times)
	# The field joins again by itself when hot_loop.sh restarts the local server (dev/relink.gd).
	var relink: Node = (load("res://dev/relink.gd") as GDScript).new()
	relink.name = "Relink"
	add_child(relink)
	print("HOT_RELOAD watching files=%d shots=%s" % [_times.size(), _shots_dir])


func _process(delta: float) -> void:
	_t += delta
	if _t < _poll_s or _busy:
		return
	_t = 0.0
	var trigger: String = _shots_dir.path_join("shoot")
	if FileAccess.file_exists(trigger):
		var label: String = FileAccess.get_file_as_string(trigger).strip_edges()
		DirAccess.remove_absolute(trigger)
		_shoot(label if not label.is_empty() else "shot", Time.get_ticks_msec())
		return
	var swap: String = _shots_dir.path_join("swap_rust")
	if FileAccess.file_exists(swap):
		var lib: String = FileAccess.get_file_as_string(swap).strip_edges()
		DirAccess.remove_absolute(swap)
		_swap_rust(lib)
		return
	var now: Dictionary = {}
	_scan("res://", now)
	var changed: Array[String] = []
	for p: String in now:
		if _times.get(p, -1) != now[p]:
			changed.append(p)
	_times = now
	if changed.is_empty():
		return
	var t0: int = Time.get_ticks_msec()
	var label: String = ""
	for p in changed:
		label = p.get_file().get_basename()
		if p.ends_with(".gd"):
			_reload_script(p, t0)
		elif p.ends_with(".gdshader"):
			_reload_shader(p, t0)
		else:
			print("HOT_RELOAD needs-relaunch path=%s (the Rust module: relaunch the game)" % p)
	_shoot(label, t0)


func _scan(dir: String, into: Dictionary) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") or f.ends_with(".gdshader"):
			var p: String = dir.path_join(f)
			into[p] = FileAccess.get_modified_time(p)
	for d in DirAccess.get_directories_at(dir):
		if dir == "res://" and SKIP_DIRS.has(d):
			continue
		_scan(dir.path_join(d), into)
	if dir == "res://":
		var so: String = "res://bin/librealm_godot.so"
		if FileAccess.file_exists(so):
			into[so] = FileAccess.get_modified_time(so)


func _reload_script(path: String, t0: int) -> void:
	if not ResourceLoader.has_cached(path):
		# Not loaded yet: the next load() reads the new file anyway.
		print("HOT_RELOAD ok path=%s ms=%d (not loaded yet)" % [path, Time.get_ticks_msec() - t0])
		return
	var s: GDScript = load(path) as GDScript
	if s == null:
		print("HOT_RELOAD failed path=%s (not a GDScript)" % path)
		return
	var old_src: String = s.source_code
	s.source_code = FileAccess.get_file_as_string(path)
	var err: Error = s.reload(true)
	if err != OK:
		# Keep the old code running (a half-typed edit must not take the game down).
		s.source_code = old_src
		s.reload(true)
		print("HOT_RELOAD failed path=%s err=%s ms=%d" % [path, error_string(err), Time.get_ticks_msec() - t0])
		return
	var hooked: int = _touch_nodes(get_tree().root, s)
	print("HOT_RELOAD ok path=%s ms=%d nodes=%d" % [path, Time.get_ticks_msec() - t0, hooked])


func _touch_nodes(n: Node, s: Script, count: int = 0) -> int:
	var ns: Script = n.get_script() as Script
	var runs_it: bool = false
	while ns != null:
		if ns == s:
			runs_it = true
			break
		ns = ns.get_base_script()
	if runs_it:
		count += 1
		if n is CanvasItem:
			(n as CanvasItem).queue_redraw()
		if n.has_method("_hot_reloaded"):
			n.call("_hot_reloaded")
	for c in n.get_children():
		count = _touch_nodes(c, s, count)
	return count


func _reload_shader(path: String, t0: int) -> void:
	if not ResourceLoader.has_cached(path):
		print("HOT_RELOAD ok path=%s ms=%d (not loaded yet)" % [path, Time.get_ticks_msec() - t0])
		return
	var sh: Shader = load(path) as Shader
	sh.code = FileAccess.get_file_as_string(path)
	print("HOT_RELOAD ok path=%s ms=%d" % [path, Time.get_ticks_msec() - t0])


## Swaps the Rust look rules for the library at `lib`, then takes a picture once the worker drew with them.
func _swap_rust(lib: String) -> void:
	var t0: int = Time.get_ticks_msec()
	if not ClassDB.class_has_method("RealmLink", "hot_swap_rust"):
		print("HOT_RELOAD failed path=rust:%s (this module has no hot_swap_rust: rebuild it, realm/dev/hot_loop.sh rust)" % lib.get_file())
		return
	var err: String = ClassDB.class_call_static("RealmLink", "hot_swap_rust", lib)
	var swaps: int = ClassDB.class_call_static("RealmLink", "hot_rust_swaps")
	if not err.is_empty():
		print("HOT_RELOAD failed path=rust:%s ms=%d (%s)" % [lib.get_file(), Time.get_ticks_msec() - t0, err])
		return
	print("HOT_RELOAD ok path=rust:%s ms=%d swaps=%d" % [lib.get_file(), Time.get_ticks_msec() - t0, swaps])
	_shoot("rust_" + lib.get_file().get_basename(), t0, RUST_SETTLE_S)


func _shoot(label: String, t0: int, settle_s: float = 0.0) -> void:
	_busy = true
	if settle_s > 0.0:
		await get_tree().create_timer(settle_s, true, false, true).timeout
	# Two frames so the new code has drawn, then the frame that is on screen.
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_shot_n += 1
	var out: String = _shots_dir.path_join("%03d_%s.png" % [_shot_n, label.validate_filename()])
	var img: Image = get_viewport().get_texture().get_image()
	var err: Error = img.save_png(out)
	print("HOT_SHOT path=%s ms=%d%s" % [out, Time.get_ticks_msec() - t0, "" if err == OK else " err=" + error_string(err)])
	_busy = false
