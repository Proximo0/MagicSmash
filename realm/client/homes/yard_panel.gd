class_name YardPanel
extends PanelBase
## The training yard's dummy: strike it (the button, or Space) as fast as the weapon swings, or let AUTO swing for
## her; the gateway keeps the pace and says her damage per second over the last ten seconds, and the board lists
## the best rounds.

const AUTO_S: float = 0.45

var last: Dictionary = {}
var rows: Array[Array] = []
var auto: bool = false
var _t: float = 0.0
var _flash: float = 0.0
var note: String = ""


func opened() -> void:
	title = "THE TRAINING DUMMY"
	frame_rect = Rect2(130, 50, 700, 440)
	await load_board()


func load_board() -> void:
	var r: Dictionary = await shell.link.call_req(HomeWire.hero_only(HomeWire.Q_YARD_BOARD, shell.hero_id()))
	if int(r["t"]) == HomeWire.R_HOME and int(r.get("k", -1)) == HomeWire.K_BOARD:
		rows = r["rows"]


func _process(delta: float) -> void:
	super(delta)
	_flash = maxf(0.0, _flash - delta)
	if auto and not busy:
		_t += delta
		if _t >= AUTO_S:
			_t = 0.0
			strike()


func strike() -> void:
	if busy:
		return
	busy = true
	var r: Dictionary = await shell.link.call_req(HomeWire.hero_only(HomeWire.Q_STRIKE, shell.hero_id()))
	if is_instance_valid(self):
		busy = false
		if int(r["t"]) == HomeWire.R_HOME and int(r.get("k", -1)) == HomeWire.K_STRIKE:
			last = r
			_flash = 0.15
			note = ""
			if int(r["best"]) > 0 and int(r["count"]) % 10 == 0:
				await load_board()
		elif int(r["t"]) == GwWire.R_ERR and int(r.get("code", 0)) == GwWire.E_SLOW_DOWN:
			note = "TOO FAST FOR THE WEAPON"
		elif int(r["t"]) == GwWire.R_ERR:
			note = Shell.error_text(r)


func paint_body(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y
	# The yard's straw man (the room's own picture, three times its size on the sand): it shudders when struck and
	# straw flies from it.
	var c := Vector2(x + 120, y + 250)
	var sh: float = sin(time * 60.0) * 4.0 * (_flash / 0.15) if _flash > 0.0 else 0.0
	draw_rect(Rect2(x + 20, c.y - 4, 200, 14), Color(0.34, 0.28, 0.2))
	draw_rect(Rect2(x + 20, c.y + 10, 200, 4), Color(0.22, 0.18, 0.13))
	if UiArt.has_file("village_dummy"):
		var tex: Texture2D = UiArt.texture("village_dummy", 96)
		var ps: Vector2 = tex.get_size() * 3.0
		draw_set_transform(c + Vector2(0, 4), sh * 0.012, Vector2.ONE)
		draw_texture_rect(tex, Rect2(Vector2(-ps.x / 2.0, -ps.y), ps), false)
		draw_set_transform(Vector2.ZERO)
	if _flash > 0.0:
		for k in 7:
			var a: float = float(k) * 0.9 + time * 3.0
			var d: float = (1.0 - _flash / 0.15) * 60.0 + 10.0
			draw_rect(Rect2(c + Vector2(cos(a) * d, -150.0 + sin(a) * d * 0.6), Vector2(6, 2)), Color(0.85, 0.72, 0.42, _flash / 0.15))
	button("strike", Rect2(x + 40, y + 276, 160, 36), "STRIKE  [SPACE]", not busy, false, 14)
	button("auto", Rect2(x + 40, y + 318, 160, 30), "AUTO SWING: " + ("ON" if auto else "OFF"), true, auto, 13)
	UiKit.text(self, Vector2(x + 250, y), "DAMAGE A SECOND", 13, UiKit.GOLD)
	UiKit.text(self, Vector2(x + 250, y + 22), "%s" % GameNames.commas(int(last.get("dps", 0))), 44, UiKit.BONE)
	UiKit.text(self, Vector2(x + 250, y + 84), "LAST BLOW %s    BLOWS %d    TOTAL %s" % [GameNames.commas(int(last.get("damage", 0))), int(last.get("count", 0)), GameNames.commas(int(last.get("total", 0)))], 12, UiKit.BONE_DIM)
	UiKit.text(self, Vector2(x + 250, y + 104), "YOUR BEST FULL ROUND: %s" % GameNames.commas(int(last.get("best", 0))), 13, UiKit.GOOD)
	UiKit.text(self, Vector2(x + 250, y + 126), note, 12, UiKit.BAD)
	UiKit.text(self, Vector2(x + 250, y + 156), "THE BEST ROUNDS", 13, UiKit.GOLD)
	for i in mini(rows.size(), 10):
		var row: Array = rows[i]
		UiKit.text(self, Vector2(x + 250, y + 180 + i * 20.0), "%d  %s" % [i + 1, String(row[0])], 12, UiKit.BONE)
		UiKit.text(self, Vector2(x + 250 + 200, y + 180 + i * 20.0), GameNames.class_name_of(int(row[1])), 11, UiKit.BONE_DIM)
		UiKit.text(self, Vector2(inner.end.x, y + 180 + i * 20.0), GameNames.commas(int(row[2])), 12, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	if rows.is_empty():
		UiKit.text(self, Vector2(x + 250, y + 180), "No round has lasted 5 seconds yet.", 11, UiKit.BONE_DIM)


func press_body(id: String) -> void:
	match id:
		"strike":
			strike()
		"auto":
			auto = not auto


func key_body(e: InputEventKey) -> bool:
	if e.keycode == KEY_SPACE:
		strike()
		return true
	return false
