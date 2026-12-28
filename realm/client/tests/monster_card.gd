extends SceneTree
## Every monster kind and field boss drawn from the monsters' batch, built exactly as the client builds it
## (realm_client.gd: the kinds, then the bosses, with their atk, hit and die strips), standing still so two runs
## give the same picture: each kind in four cells (walk frame 0, the middle of its attack, its hit, the middle of
## its death), then the bosses the same way on a second card, zoomed out (the smoothed, mipmapped path).
## For a before/after look at the atlas: run it on two commits and compare the pictures (a ghost kind shimmers, so
## its cells differ a little from run to run). Needs a display (xvfb-run) and the OpenGL renderer:
## xvfb-run -a -s "-screen 0 1920x1080x24" godot --path realm/client --rendering-driver opengl3 -s res://tests/monster_card.gd -- --out=DIR
## Writes DIR/kinds.png and DIR/bosses.png and prints MONSTER_CARD ok kinds=N bosses=M atlas=WxH[ pages=P].

const VIEW: Vector2i = Vector2i(1920, 1080)
const KIND_CELL: Vector2 = Vector2(64, 120)
const KINDS_A_ROW: int = 7
const BOSS_CELL: Vector2 = Vector2(380, 300)
const BOSSES_A_ROW: int = 2
## Ticks into each state's strip (figures.gdshader STRIP_TICKS 6, 3, 12): the middle of the attack, the hit, the
## middle of the death.
const AGES: Array[int] = [0, 3, 1, 6]


func _initialize() -> void:
	var out_dir: String = "/tmp/monster_card"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	RenderingServer.set_default_clear_color(Color(0.36, 0.5, 0.34))
	# A view of its own at a fixed size: the project's stretch settings do not touch it.
	var vp := SubViewport.new()
	vp.size = VIEW
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var world := Node2D.new()
	vp.add_child(world)
	var cam := Camera2D.new()
	world.add_child(cam)
	await process_frame
	cam.make_current()
	var kinds: Array[Dictionary] = FieldArt.monster_entries()
	var atlas: Array[Dictionary] = kinds.duplicate()
	atlas.append_array(FieldArt.boss_entries(kinds))
	var batch := RealmBatch.new(world, atlas, 1, false, true, true)
	batch.set_bars(false)
	batch.set_blend(1.0)
	var view: Vector2 = Vector2(VIEW)
	# The kinds, at zoom 1 with nearest texels (the game's close view).
	var buf := PackedFloat32Array()
	for k in kinds.size():
		var col: int = k % KINDS_A_ROW
		var row: int = k / KINDS_A_ROW
		for s in 4:
			var at := Vector2((col * 4 + s + 0.5) * KIND_CELL.x, (row + 0.8) * KIND_CELL.y)
			buf.append_array(RealmBatch.figure(at, k, false, 0, s, AGES[s]))
	var rows: int = (kinds.size() + KINDS_A_ROW - 1) / KINDS_A_ROW
	var span := Vector2(KINDS_A_ROW * 4 * KIND_CELL.x, rows * KIND_CELL.y)
	var ok: bool = await _shot(vp, batch, cam, buf, span, view, false, out_dir + "/kinds.png")
	# The bosses, zoomed out with smoothing (mipmaps), as the game draws a big view.
	buf = PackedFloat32Array()
	var bosses: int = atlas.size() - kinds.size()
	for b in bosses:
		var col: int = b % BOSSES_A_ROW
		var row: int = b / BOSSES_A_ROW
		for s in 4:
			var at := Vector2((col * 4 + s + 0.5) * BOSS_CELL.x, (row + 0.85) * BOSS_CELL.y)
			buf.append_array(RealmBatch.figure(at, kinds.size() + b, false, 0, s, AGES[s]))
	rows = (bosses + BOSSES_A_ROW - 1) / BOSSES_A_ROW
	span = Vector2(BOSSES_A_ROW * 4 * BOSS_CELL.x, rows * BOSS_CELL.y)
	ok = await _shot(vp, batch, cam, buf, span, view, true, out_dir + "/bosses.png") and ok
	var pages: String = (" pages=%d" % int(batch.get("pages"))) if "pages" in batch else ""
	print("MONSTER_CARD %s kinds=%d bosses=%d atlas=%dx%d%s" % ["ok" if ok else "FAILED", kinds.size(), bosses, batch.atlas_size.x, batch.atlas_size.y, pages])
	quit(0 if ok else 1)


## Frames `span` (field px from the origin) in the view, draws `buf` for a few frames and saves the screen.
func _shot(vp: SubViewport, batch: RealmBatch, cam: Camera2D, buf: PackedFloat32Array, span: Vector2, view: Vector2, smooth: bool, path: String) -> bool:
	var z: float = minf(view.x / span.x, view.y / span.y)
	cam.zoom = Vector2(z, z)
	cam.position = span / 2.0
	batch.set_smooth(smooth)
	for i in 6:
		batch.fill(buf.duplicate())
		await process_frame
	var img: Image = vp.get_texture().get_image()
	return img.save_png(path) == OK
