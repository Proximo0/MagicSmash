extends SceneTree
## The floor stains' cost (field/field_splats.gd), with a full horde on screen: the field's real ground and its
## shader, the monsters' batch built exactly as the client builds it, N monsters spread over one zoom-Z screen, and
## the stains in three modes that take turns:
##   off    the ground reads no stain texture (the STAINS switch off)
##   idle   the texture is bound and full of old stains, nothing dies
##   kills  K monsters die every tick (20 a second): each leaves its pool and drops, stamped that frame
## Prints one line per count (medians of the frames; the modes take turns three times, so a busy machine's drift
## falls on all of them):
##   SPLAT_BENCH n=<N> zoom=<Z> kills_per_tick=<K> cpu_ms_per_frame off=.. idle=.. kills=.. cpu_pct idle=.. kills=..
##   frame_ms ... frame_pct ... stamped=<stamps drawn> dropped=<kills past a frame's cap>
## The process's CPU a frame (every thread, so the software renderer's work too) is the cost to read on a shared
## machine. Needs a display (xvfb-run).
## godot --path realm/client -s res://tests/splat_bench.gd -- [--counts=20000] [--zoom=8] [--kills=100] [--frames=60]
##
## With --check it draws nothing but proves the texture on this renderer, reading it back: a kill's stamp is there
## and stays, the next adds to it, a fade turn takes one step off, a strip that comes into the square is wiped and
## nothing else is. One line, SPLAT_CHECK ok|FAILED ..., exit 1 on failure (realm/check_client.sh runs it).

const BASE: Vector2 = Vector2(480, 270)
const MODES: Array[String] = ["off", "idle", "kills"]
const CENTRE: Vector2 = Vector2(8192, 8192)
const WARM: int = 10
const ROUNDS: int = 3
const TICK_S: float = 0.05


func _initialize() -> void:
	var counts: Array[int] = [20000]
	var zoom: float = 8.0
	var kills: int = 100
	var frames: int = 60
	var check: bool = false
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		if kv[0] == "check":
			check = true
		if kv.size() < 2:
			continue
		match kv[0]:
			"counts":
				counts.clear()
				for c in kv[1].split(","):
					counts.append(int(c))
			"zoom":
				zoom = maxf(float(kv[1]), 1.0)
			"kills":
				kills = maxi(int(kv[1]), 0)
			"frames":
				frames = int(kv[1])
	if check:
		_check()
	else:
		_run(counts, zoom, kills, frames)


func _texel(s: FieldSplats, img: Image, p: Vector2) -> Color:
	var t: Vector2 = FieldSplats.texel_of(p)
	return img.get_pixel(int(t.x), int(t.y))


func _check() -> void:
	var s := FieldSplats.new()
	root.add_child(s)
	var bad: Array[String] = []
	s.fade_every_s = 1000.0
	s.follow(CENTRE)
	await process_frame
	await process_frame
	var here: Vector2 = CENTRE + Vector2(100, 40)
	# A pool with no drops, twice on one spot, then one of ichor that will leave the square.
	var leaving: Vector2 = CENTRE - Vector2(FieldSplats.SPAN_PX / 2.0 - 60.0, 0)
	s.splat(here, FieldSplats.BLOOD, 12.0, 0)
	s.splat(leaving, FieldSplats.ICHOR, 12.0, 0)
	for i in 3:
		await process_frame
	var img: Image = s.get_texture().get_image()
	var one: float = _texel(s, img, here).r
	if one < 0.35 or _texel(s, img, here).g > 0.01 or _texel(s, img, CENTRE - Vector2(300, 300)).r > 0.0:
		bad.append("a kill's stamp is in the texture, blood only, and nowhere else (r=%.2f)" % one)
	var ichor: float = _texel(s, img, leaving).g
	if ichor < 0.35:
		bad.append("ichor is the green channel (g=%.2f)" % ichor)
	for i in 20:
		await process_frame
	s.splat(here, FieldSplats.BLOOD, 12.0, 0)
	for i in 3:
		await process_frame
	img = s.get_texture().get_image()
	var two: float = _texel(s, img, here).r
	if two < one + 0.2:
		bad.append("the texture is kept and the next stamp adds to it (%.2f then %.2f)" % [one, two])
	# Every square's fade turn, twice: two steps of 255 off everything.
	s.fade_every_s = 0.0
	for i in FieldSplats.FADE_TILES * FieldSplats.FADE_TILES * 2:
		await process_frame
	s.fade_every_s = 1000.0
	for i in 3:
		await process_frame
	img = s.get_texture().get_image()
	var faded: float = _texel(s, img, here).r
	var steps: int = roundi((two - faded) * 255.0)
	if steps < 2 or steps > 4:
		bad.append("two fade turns take two steps off (%d)" % steps)
	# The square moves two steps right: the ichor's column comes in on the far side and is wiped; the blood stays.
	s.follow(CENTRE + Vector2(FieldSplats.STEP_PX * 2.0, 0))
	for i in 3:
		await process_frame
	img = s.get_texture().get_image()
	if _texel(s, img, leaving).g > 0.0:
		bad.append("a strip that comes into the square is wiped (g=%.2f)" % _texel(s, img, leaving).g)
	if absf(_texel(s, img, here).r - faded) > 0.01:
		bad.append("what stays in the square is untouched (%.2f then %.2f)" % [faded, _texel(s, img, here).r])
	print("SPLAT_CHECK %s renderer=\"%s\" stamp=%.2f twice=%.2f fade_steps=%d%s" % ["ok" if bad.is_empty() else "FAILED", RenderingServer.get_video_adapter_name(),
		one, two, steps, "" if bad.is_empty() else " problems=\"%s\"" % "; ".join(bad)])
	quit(0 if bad.is_empty() else 1)


func _run(counts: Array[int], zoom: float, kills: int, frames: int) -> void:
	root.size = Vector2i(1440, 810)
	RenderingServer.set_default_clear_color(Color(0.055, 0.05, 0.075))
	var view: Vector2 = BASE * zoom
	var splats := FieldSplats.new()
	root.add_child(splats)
	var world := Node2D.new()
	root.add_child(world)
	var soil := FieldGround.new()
	world.add_child(soil)
	soil.set_field(0, 16384.0)
	# An open terrain (no rock, water or mire), so the shader takes the path it takes in a field.
	var open_a := PackedByteArray()
	open_a.resize(FieldGround.CELLS_W * FieldGround.CELLS_W * 4)
	var open_b := PackedByteArray()
	open_b.resize(FieldGround.CELLS_W * FieldGround.CELLS_W * 2)
	soil.set_cells([open_a, open_b], 1)
	soil.set_scale_px(3.0 / zoom)
	var cam := Camera2D.new()
	cam.position = CENTRE
	cam.zoom = Vector2.ONE / zoom
	world.add_child(cam)
	await process_frame
	cam.make_current()
	var kinds: Array[Dictionary] = FieldArt.monster_entries()
	var atlas: Array[Dictionary] = kinds.duplicate()
	atlas.append_array(FieldArt.boss_entries(kinds))
	var batch := RealmBatch.new(world, atlas, 1, false, true, true)
	batch.set_smooth(zoom > 1.5)
	batch.set_bars(false)
	var vp: RID = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	splats.follow(CENTRE)
	for n in counts:
		var buf: PackedFloat32Array = _buffer(n, kinds.size(), view)
		for k in 2:
			batch.fill(buf.duplicate())
		var res: Dictionary = {}
		for mode in MODES:
			res[mode] = [[], 0.0, 0]
		# Old stains for "idle" to read: a few hundred deaths over the screen, stamped before any measuring.
		for i in 30:
			for k in 20:
				splats.kill(CENTRE + Vector2(rng.randf_range(-0.5, 0.5) * view.x, rng.randf_range(-0.5, 0.5) * view.y), rng.randi_range(0, kinds.size() - 1), 0)
			await process_frame
		for round in ROUNDS:
			for mode in MODES:
				soil.set_splats(null if mode == "off" else splats.get_texture(), splats.centre, FieldSplats.SPAN_PX)
				var t: int = Time.get_ticks_usec()
				var c0: float = 0.0
				var acc: float = 0.0
				for i in WARM + frames:
					await process_frame
					var now: int = Time.get_ticks_usec()
					acc += (now - t) / 1000000.0
					if mode == "kills":
						while acc >= TICK_S:
							acc -= TICK_S
							for k in kills:
								splats.kill(CENTRE + Vector2(rng.randf_range(-0.5, 0.5) * view.x, rng.randf_range(-0.5, 0.5) * view.y), rng.randi_range(0, kinds.size() - 1), 0)
					else:
						acc = 0.0
					if i == WARM - 1:
						c0 = RealmClient.cpu_ms()
					if i >= WARM:
						res[mode][0].append((now - t) / 1000.0)
					t = now
				res[mode][1] += RealmClient.cpu_ms() - c0
				res[mode][2] += frames
		var m: Dictionary = {}
		for mode in MODES:
			m[mode] = [_median(res[mode][0]), float(res[mode][1]) / maxf(float(res[mode][2]), 1.0)]
		var pct := func(mode: String, k: int) -> float: return 100.0 * (float(m[mode][k]) - float(m["off"][k])) / maxf(float(m["off"][k]), 0.001)
		print("SPLAT_BENCH n=%d zoom=%d kills_per_tick=%d cpu_ms_per_frame off=%.2f idle=%.2f kills=%.2f cpu_pct idle=%+.1f kills=%+.1f frame_ms off=%.2f idle=%.2f kills=%.2f frame_pct idle=%+.1f kills=%+.1f stamped=%d dropped=%d renderer=\"%s\"" % [
			n, int(zoom), kills, m["off"][1], m["idle"][1], m["kills"][1], pct.call("idle", 1), pct.call("kills", 1),
			m["off"][0], m["idle"][0], m["kills"][0], pct.call("idle", 0), pct.call("kills", 0), splats.stamped, splats.dropped,
			RenderingServer.get_video_adapter_name()])
	quit(0)


## N monsters in draw order (by y) over the view, as draw.rs writes them: transform, tint, (no glide, kind, bob).
func _buffer(n: int, kinds: int, view: Vector2) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pts: Array[Vector2] = []
	for i in n:
		pts.append(CENTRE + Vector2(rng.randf_range(-0.5, 0.5) * view.x, rng.randf_range(-0.5, 0.5) * view.y))
	pts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	var out := PackedFloat32Array()
	out.resize(n * RealmBatch.STRIDE)
	for i in n:
		var p: Vector2 = pts[i]
		var o: int = i * RealmBatch.STRIDE
		var face: float = 1.0 if rng.randf() < 0.5 else -1.0
		var vals: Array = [face, 0.0, 0.0, p.x, 0.0, 1.0, 0.0, p.y, 1.0, 1.0, 1.0, 1.0, 0.0, 0.0, float(rng.randi_range(0, kinds - 1)), float(1 + i % 31)]
		for k in RealmBatch.STRIDE:
			out[o + k] = vals[k]
	return out


func _median(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s: Array = a.duplicate()
	s.sort()
	return float(s[s.size() / 2])
