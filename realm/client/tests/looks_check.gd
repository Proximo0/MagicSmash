extends SceneTree
## The hero shader against the CPU's composer, on a real renderer: figures_hero.gdshader (HeroBatch, the field's other
## heroes) must draw what RealmLooks.bake composes (the town, the lists, the field's own hero), or a hero would change
## her face between the town and the field. Every race and class, in her own look and in rolled ones, standing, in
## each fight strip and two emotes, facing both ways, hurt and dead, is drawn by the batch into a viewport at one screen pixel a
## texel, read back and compared pixel by pixel with the composed picture of the same frame.
## One line: LOOKS_CHECK ok figures=<n> pixels=<compared> | LOOKS_CHECK FAILED ...; exit 1 on failure
## (realm/check_client.sh runs it). Needs a display (xvfb-run).
## godot --path realm/client -s res://tests/looks_check.gd [-- --out=<folder for looks_check.png> --list]

## Room for the tallest frame (an emote with a staff raised) and the widest (a fall): a figure never reaches into the next cell.
const CELL: Vector2i = Vector2i(220, 160)
const COLS: int = 12
## A colour may be one step off: the shader darkens a seam in floats, the composer in whole numbers.
const NEAR: int = 2
## Per hero: [state, age in ticks, faces left, flags (1 hurt, 2 dead), a look's seed or -1 her own].
## States 4 and up are the emotes (WAVE at its frame 3, KNEEL held on its last). A sixth number: the armour tier she
## wears (her metal in its finish). A seventh: what shows of her gear, [weapon kind, body weight] (-1 none), so a
## hero with gear layers draws each armour set and a weapon of another kind.
const CASES: Array = [[0, 0, false, 0, -1], [1, 3, true, 0, 11], [3, 6, false, 1, 23], [2, 1, true, 0, 37], [1, 5, false, 2, 41], [0, 0, true, 0, 53],
	[4, 3, false, 0, 61], [9, 40, true, 0, 71], [1, 2, false, 0, 83, 5], [0, 0, true, 1, 97, 3],
	[1, 4, false, 0, -1, 2, [6, 0]], [2, 2, true, 0, 13, 3, [1, 1]], [3, 3, false, 1, 29, 4, [5, 2]], [1, 1, true, 0, -1, 5, [0, 3]],
	[0, 0, false, 0, 43, 1, [9, -1]]]
## The figures are drawn where their tick put them (no glide left).
const BLEND: float = 1.0
## What the hero shader does to a hurt and a dead hero's colour (figures_hero.gdshader HURT, DEAD).
const HURT: Color = Color(1.0, 0.3, 0.3)
const DEAD: Color = Color(0.55, 0.55, 0.6, 0.45)


func _initialize() -> void:
	var out: String = ""
	var list: bool = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a == "--list":
			list = true
	_run(out, list)


## `list`: a line for every figure that differs, not only the first.
func _run(out: String, list: bool) -> void:
	var heroes: int = FieldArt.CLASSES.size() * FieldArt.RACES.size()
	var n: int = heroes * CASES.size()
	var rows: int = (n + COLS - 1) / COLS
	var vp := SubViewport.new()
	# A little room under the last row: a figure is drawn down past her feet by her picture's clear rows; and a cell's
	# width right of the last column, where a fall stood off her feet's middle reaches past the cell.
	vp.size = Vector2i(CELL.x * COLS + CELL.x, CELL.y * rows + 24)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var world := Node2D.new()
	vp.add_child(world)
	var batch := HeroBatch.new(world, 2)
	var scale: float = float(HeroLooks.side(1, 0).get("scale", 1.0))
	# One screen pixel a texel: the strips are drawn at `scale` field px a texel.
	world.scale = Vector2.ONE / scale
	var buf := PackedFloat32Array()
	var want: Array[Dictionary] = []
	var names: Array[String] = HeroLooks.strip_names()
	for i in n:
		var h: int = i / CASES.size()
		var cls: int = h / FieldArt.RACES.size()
		var race: int = h % FieldArt.RACES.size()
		var c: Array = CASES[i % CASES.size()]
		var look: int = RealmLooks.own(race, cls) if int(c[4]) < 0 else RealmLooks.varied(race, cls, int(c[4]) + h)
		if c.size() > 5:
			look = RealmLooks.with_worn(look, int(c[5]))
		if c.size() > 6:
			look = RealmLooks.with_wears(look, int(c[6][0]), int(c[6][1]), false)
		var feet := Vector2i((i % COLS) * CELL.x + CELL.x / 2, (i / COLS) * CELL.y + CELL.y - 2)
		var strip: String = HeroLooks.IDLE if int(c[0]) == 0 else names[int(c[0])]
		var raw: Dictionary = HeroLooks.raw(cls, race, strip)
		var frames: int = int(raw["frames"])
		# The quad is as wide as a frame and stands on its middle: a frame of an odd width goes half a pixel over,
		# so its texels fall on whole screen pixels.
		var odd: float = float(((raw["size"] as Vector2i).x / frames) % 2) * 0.5
		buf.append_array(HeroBatch.figure((Vector2(feet) + Vector2(odd, 0.0)) * scale, cls, race, look, bool(c[2]), 0, int(c[0]), int(c[1]), int(c[3])))
		var frame: int = 0
		if int(c[0]) >= 4:
			# An emote: the link gives the frame itself (the core's timeline), the shader holds the last.
			frame = mini(int(c[1]), frames - 1)
		elif int(c[0]) > 0:
			# As the shader steps a fight strip: its age and how far the tick has glided (BLEND) over its ticks.
			frame = int(floor(clampf((float(c[1]) + BLEND) / float(HeroBatch.FIGHT_TICKS[strip]), 0.0, 0.999) * frames))
		# The shader stands her feet on her place: the frame moved by the strip's clear rows and its feet's offset
		# (HeroBatch.feet_shift; the offset mirrored with her).
		var sh: Vector2i = HeroBatch.feet_shift(raw)
		var at: Vector2i = feet + Vector2i(-sh.x if bool(c[2]) else sh.x, sh.y)
		want.append({"cls": cls, "race": race, "look": look, "strip": strip, "frame": frame, "frames": frames, "feet": at, "left": bool(c[2]), "flags": int(c[3])})
	batch.fill(buf)
	batch.set_blend(BLEND)
	# Only the figures: the blob shadows would sit under their feet.
	for s in batch._shadows:
		s.visible = false
	for k in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var got: Image = vp.get_texture().get_image()
	got.convert(Image.FORMAT_RGBA8)
	if not out.is_empty():
		DirAccess.make_dir_recursive_absolute(out)
		got.save_png(out.path_join("looks_check.png"))
	var bad: int = 0
	var compared: int = 0
	var solid: int = 0
	var first: String = ""
	for w in want:
		var tex: ImageTexture = HeroLooks.bake(int(w["cls"]), int(w["race"]), String(w["strip"]), int(w["look"]))
		var img: Image = tex.get_image()
		var fw: int = img.get_width() / int(w["frames"])
		var fh: int = img.get_height()
		var feet: Vector2i = w["feet"]
		var wrong: int = 0
		for y in fh:
			for x in fw:
				var e: Color = img.get_pixel(int(w["frame"]) * fw + (fw - 1 - x if bool(w["left"]) else x), y)
				var g: Color = got.get_pixel(feet.x - fw / 2 + x, feet.y - fh + y)
				compared += 1
				if e.a > 0.5:
					solid += 1
					if int(w["flags"]) & 2 != 0:
						# Faded onto nothing: the viewport holds colour times alpha.
						e = Color(e.r * DEAD.r * DEAD.a, e.g * DEAD.g * DEAD.a, e.b * DEAD.b * DEAD.a, DEAD.a)
					elif int(w["flags"]) & 1 != 0:
						e = Color(e.r * HURT.r, e.g * HURT.g, e.b * HURT.b, 1.0)
				else:
					e = Color(0, 0, 0, 0)
				if absi(e.r8 - g.r8) > NEAR or absi(e.g8 - g.g8) > NEAR or absi(e.b8 - g.b8) > NEAR or absi(e.a8 - g.a8) > NEAR:
					wrong += 1
		if wrong > 0:
			bad += 1
			if list:
				print("  differs: %s %s %s frame %d left=%s flags=%d look %d: %d px" % [FieldArt.RACES[int(w["race"])], FieldArt.CLASSES[int(w["cls"])], String(w["strip"]), int(w["frame"]), str(w["left"]), int(w["flags"]), int(w["look"]), wrong])
			if first.is_empty():
				first = "%s %s %s frame %d look %d: %d px differ" % [FieldArt.RACES[int(w["race"])], FieldArt.CLASSES[int(w["cls"])], String(w["strip"]), int(w["frame"]), int(w["look"]), wrong]
	var ok: bool = bad == 0 and solid > n * 400
	if ok:
		print("LOOKS_CHECK ok figures=%d pixels=%d drawn=%d" % [n, compared, solid])
	else:
		print("LOOKS_CHECK FAILED %d of %d figures differ from the composed picture (%s); drawn=%d" % [bad, n, first, solid])
	quit(0 if ok else 1)
