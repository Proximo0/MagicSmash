extends SceneTree
## What drawing her gear costs (figures_hero.gdshader's set and weapon layers): N heroes with gear pictures (every
## class of a race that has them, each in a set and a weapon of her own) walking and striking over one screen, drawn
## by HeroBatch as the field draws the other heroes, in two modes that take turns:
##   plain   the gear table is empty, so the shader draws her body strip alone (what a hero without layers costs)
##   gear    the gear table as the game builds it: two more atlas reads a pixel, her set's and her weapon's
## One line per count (medians of the frames, the modes taking turns three times so a busy machine's drift falls on
## both):
##   HERO_BENCH n=<N> geared=<heroes with layers> cpu_ms_per_frame plain=.. gear=.. cpu_pct=.. frame_ms plain=.. gear=..
##   frame_pct=..
## The process's CPU a frame (every thread, so the software renderer's work too) is the cost to read on a shared
## machine. Needs a display (xvfb-run).
## godot --path realm/client -s res://tests/hero_bench.gd -- [--counts=200,1000] [--frames=60]

const MODES: Array[String] = ["plain", "gear"]
const SCREEN: Vector2i = Vector2i(1440, 810)
const WARM: int = 10
const ROUNDS: int = 3


func _initialize() -> void:
	var counts: Array[int] = [200, 1000]
	var frames: int = 60
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--counts="):
			counts.clear()
			for c in a.trim_prefix("--counts=").split(","):
				counts.append(int(c))
		elif a.begins_with("--frames="):
			frames = int(a.trim_prefix("--frames="))
	_run(counts, frames)


func _run(counts: Array[int], frames: int) -> void:
	root.size = SCREEN
	var world := Node2D.new()
	root.add_child(world)
	var batch := HeroBatch.new(world, 2)
	var scale: float = float(HeroLooks.side(1, 0).get("scale", 1.0))
	world.scale = Vector2.ONE * 2.0 / scale
	var race: int = -1
	for r in FieldArt.RACES.size():
		if not HeroLooks.gear(1, r).is_empty():
			race = r
			break
	if race < 0:
		print("HERO_BENCH FAILED no hero has gear pictures")
		quit(1)
		return
	var full: Texture2D = batch.material.get_shader_parameter("gears")
	var blank_img := Image.create(full.get_width(), full.get_height(), false, Image.FORMAT_RGBAF)
	var blank := ImageTexture.create_from_image(blank_img)
	var vp: RID = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var classes: int = FieldArt.CLASSES.size()
	var geared: int = 0
	for c in classes:
		geared += 0 if HeroLooks.gear(c, race).is_empty() else 1
	for n in counts:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var buf := PackedFloat32Array()
		var view: Vector2 = Vector2(SCREEN) * scale / 2.0
		for i in n:
			var cls: int = i % classes
			var look: int = RealmLooks.with_wears(RealmLooks.varied(race, cls, i), rng.randi_range(-1, 9), rng.randi_range(-1, 3), false)
			var at := Vector2(rng.randf_range(0.05, 0.95) * view.x, rng.randf_range(0.15, 1.0) * view.y)
			buf.append_array(HeroBatch.figure(at, cls, race, look, rng.randf() < 0.5, 0, rng.randi_range(0, 2), rng.randi_range(0, 8), 0))
		batch.fill(buf)
		batch.set_blend(1.0)
		var res: Dictionary = {}
		for mode in MODES:
			res[mode] = [[], 0.0, 0]
		for round in ROUNDS:
			for mode in MODES:
				batch.material.set_shader_parameter("gears", blank if mode == "plain" else full)
				var t: int = Time.get_ticks_usec()
				var c0: float = 0.0
				for i in WARM + frames:
					await process_frame
					var now: int = Time.get_ticks_usec()
					if i == WARM - 1:
						c0 = RealmClient.cpu_ms()
					if i >= WARM:
						res[mode][0].append((now - t) / 1000.0)
					t = now
				res[mode][1] += RealmClient.cpu_ms() - c0
				res[mode][2] += frames
		var m: Dictionary = {}
		for mode in MODES:
			m[mode] = [_median_ms(res[mode][0]), float(res[mode][1]) / maxf(float(res[mode][2]), 1.0)]
		var pct := func(k: int) -> float: return 100.0 * (float(m["gear"][k]) - float(m["plain"][k])) / maxf(float(m["plain"][k]), 0.001)
		print("HERO_BENCH n=%d geared=%d/%d cpu_ms_per_frame plain=%.2f gear=%.2f cpu_pct=%+.1f frame_ms plain=%.2f gear=%.2f frame_pct=%+.1f renderer=\"%s\"" % [
			n, geared, classes, m["plain"][1], m["gear"][1], pct.call(1), m["plain"][0], m["gear"][0], pct.call(0), RenderingServer.get_video_adapter_name()])
	quit(0)


func _median_ms(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s: Array = a.duplicate()
	s.sort()
	return float(s[s.size() / 2])
