class_name TavernPanel
extends PanelBase
## The tavern (docs/realm/homes.md, "The tavern"): the barkeep's fare (a meal is coin for RESTED, up to an hour; a
## bed is still the long rest), the talk of the town (what the gateway knows today: the yard's best, how full the
## streets are) and the storyteller's two tales of the day. The barkeep opens it on FOOD, the storyteller on TALES.

const PAGES: Array[String] = ["FOOD AND DRINK", "THE TALK OF THE TOWN", "TALES BY THE FIRE"]
## What each dish is, under its name.
const FARE: Array[String] = [
	"A heel of yesterday's loaf and the pan's dripping. Warm, and enough.",
	"Mutton, barley and leeks from the pot that never empties.",
	"A joint off the spit with a jug of the dark ale. Sleep well after it."]

var page: int = 0
var dishes: Array[Dictionary] = []
var rumours: Array[String] = []
var last_result: String = ""


func opened() -> void:
	title = "THE TAVERN"
	frame_rect = Rect2(110, 46, 740, 450)
	await load_talk()


func load_talk() -> void:
	var r: Dictionary = await shell.link.call_req(HomeWire.hero_only(HomeWire.Q_TAVERN, shell.hero_id()))
	if int(r["t"]) == HomeWire.R_HOME and int(r.get("k", -1)) == HomeWire.K_TAVERN:
		dishes = r["dishes"]
		rumours = r["rumours"]


## The day's talk without its tales (the gateway sends the two tales last).
func talk() -> Array[String]:
	return rumours.slice(0, maxi(0, rumours.size() - 2))


func tales() -> Array[String]:
	return rumours.slice(maxi(0, rumours.size() - 2))


func paint_body(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y
	for i in PAGES.size():
		button("page:%d" % i, Rect2(x + i * 232.0, y, 226, 26), PAGES[i], true, i == page, 12)
	var top: float = y + 40.0
	# The picture of who serves this page, from the room itself.
	var pics: Array[String] = ["village_bar_back", "village_tavern_table", "village_storyteller"]
	if UiArt.has_file(pics[page]):
		var tex: Texture2D = UiArt.texture(pics[page], 96)
		var k: float = minf(200.0 / tex.get_width(), 150.0 / tex.get_height())
		draw_texture_rect(tex, Rect2(Vector2(x + 110 - tex.get_width() * k / 2.0, top + 160 - tex.get_height() * k), tex.get_size() * k), false)
		if page == 0 and UiArt.has_file("village_bar"):
			var bar: Texture2D = UiArt.texture("village_bar", 96)
			draw_texture_rect(bar, Rect2(Vector2(x + 110 - bar.get_width() * k / 2.0, top + 196 - bar.get_height() * k), bar.get_size() * k), false)
	var rx: float = x + 240.0
	var rw: float = inner.end.x - rx
	match page:
		0:
			_food(rx, top, rw)
		1:
			_lines(rx, top, rw, talk(), "Nobody has much to say tonight.")
		2:
			_lines(rx, top, rw, tales(), "The storyteller is hoarse tonight.")
			UiKit.text(self, Vector2(rx, top + 250), "Two tales a night, and new ones tomorrow. Some of them are even true.", 11, UiKit.BONE_DIM)
	var ms: int = int(shell.rest.get("rested_ms", 0))
	if ms > 0:
		UiKit.text(self, Vector2(x, inner.end.y - 18), "RESTED +%d%% CLASS XP  %d:%02d LEFT" % [int(shell.rest.get("pct", 0)), ms / 60000, (ms / 1000) % 60], 12, UiKit.GOOD)
	UiKit.text(self, Vector2(inner.end.x, inner.end.y - 18), last_result, 12, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)


func _food(rx: float, y: float, rw: float) -> void:
	UiKit.text(self, Vector2(rx, y), "A full belly is RESTED: more class XP from the fields while it lasts.", 12, UiKit.BONE_DIM)
	for i in dishes.size():
		var d: Dictionary = dishes[i]
		var dish: int = int(d["dish"])
		var ry: float = y + 26 + i * 86.0
		UiKit.frame(self, Rect2(rx, ry, rw, 78), Color(UiKit.GOLD_DIM, 0.5), Color(0.06, 0.05, 0.05, 0.8))
		UiKit.text(self, Vector2(rx + 10, ry + 6), HomeMap.DISHES[clampi(dish, 0, HomeMap.DISHES.size() - 1)], 14, UiKit.GOLD)
		var fare: PackedStringArray = UiKit.fit_lines(FARE[clampi(dish, 0, FARE.size() - 1)], 11, rw - 175.0)
		for j in mini(fare.size(), 2):
			UiKit.text(self, Vector2(rx + 10, ry + 26 + j * 14.0), fare[j], 11, UiKit.BONE)
		UiKit.text(self, Vector2(rx + 10, ry + 58), "%d MINUTES RESTED" % int(d["mins"]), 11, UiKit.GOOD)
		button("eat:%d" % dish, Rect2(rx + rw - 150, ry + 24, 140, 30), "%s COIN" % GameNames.commas(int(d["coin"])), shell.coin() >= int(d["coin"]) and not busy, false, 12)
	if dishes.is_empty():
		UiKit.text(self, Vector2(rx, y + 30), "The barkeep is busy. Ask again.", 12, UiKit.BONE_DIM)


func _lines(rx: float, y: float, rw: float, lines: Array[String], none: String) -> void:
	var ly: float = y
	for line in lines:
		UiKit.frame(self, Rect2(rx, ly, rw, 56), Color(UiKit.GOLD_DIM, 0.4), Color(0.06, 0.05, 0.05, 0.8))
		var words: PackedStringArray = line.split(" ")
		var row: String = ""
		var row_y: float = ly + 8
		for w in words:
			if UiKit.text_width(row + " " + w, 12) > rw - 24 and not row.is_empty():
				UiKit.text(self, Vector2(rx + 12, row_y), row, 12, UiKit.BONE)
				row_y += 18
				row = w
			else:
				row = w if row.is_empty() else row + " " + w
		UiKit.text(self, Vector2(rx + 12, row_y), row, 12, UiKit.BONE)
		ly += 64
	if lines.is_empty():
		UiKit.text(self, Vector2(rx, y + 4), none, 12, UiKit.BONE_DIM)


func press_body(id: String) -> void:
	if id.begins_with("page:"):
		page = int(id.trim_prefix("page:"))
		await load_talk()
	elif id.begins_with("eat:"):
		var dish: int = int(id.trim_prefix("eat:"))
		var r: Dictionary = await do(HomeWire.with_u8(HomeWire.Q_EAT, shell.hero_id(), dish))
		if int(r.get("t", 0)) == HomeWire.R_HOME and int(r.get("k", -1)) == HomeWire.K_REST:
			shell.rest = r
			last_result = "YOU ATE: " + HomeMap.DISHES[clampi(dish, 0, HomeMap.DISHES.size() - 1)]
