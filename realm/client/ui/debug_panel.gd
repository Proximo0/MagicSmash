class_name DebugPanel
extends PanelBase
## The debug menu (job D1): F10 in town, in a test build. Each button is a request the server checks; a server that
## is not a test server (--dev-login with --dev-grant) refuses every one, so this panel gives nothing on a release
## realm whatever build opens it. What a cheat did comes back as a line from the server. WALK FAST is a multiplier
## of her walk of its own (the server's `Sheet::walk_pct`), apart from SWIFT and a mount; MAX HERO is the whole hero
## at the top (`realm/gateway/src/debug/max_hero.rs`).

## [id, label, kind, arg]
const ROWS: Array = [
	["CLASS LEVEL", [["lv1", "+1", GwWire.CHEAT_LEVELS, 1], ["lv10", "+10", GwWire.CHEAT_LEVELS, 10], ["lv60", "TO 60", GwWire.CHEAT_LEVELS, 60]]],
	["COIN", [["c10k", "+10,000", GwWire.CHEAT_COIN, 10000], ["c1m", "+1,000,000", GwWire.CHEAT_COIN, 1000000]]],
	["GEAR (4 AT HER LEVEL)", [["g0", "COMMON", GwWire.CHEAT_GEAR, 4], ["g1", "UNCOMMON", GwWire.CHEAT_GEAR, (1 << 8) | 4], ["g2", "RARE", GwWire.CHEAT_GEAR, (2 << 8) | 4], ["g3", "EPIC", GwWire.CHEAT_GEAR, (3 << 8) | 4], ["g4", "RELIC", GwWire.CHEAT_GEAR, (4 << 8) | 4]]],
	["GEMS (3 OF EVERY KIND)", [["gm1", "CHIPPED", GwWire.CHEAT_GEMS, (1 << 8) | 3], ["gm2", "FLAWED", GwWire.CHEAT_GEMS, (2 << 8) | 3], ["gm3", "PLAIN", GwWire.CHEAT_GEMS, (3 << 8) | 3], ["gm4", "FLAWLESS", GwWire.CHEAT_GEMS, (4 << 8) | 3], ["gm5", "PERFECT", GwWire.CHEAT_GEMS, (5 << 8) | 3]]],
	["SUPPLIES", [["kit", "TEST KIT", GwWire.CHEAT_KIT, 0], ["prism", "A PRISMATIC ITEM", GwWire.CHEAT_PRISMATIC, 0], ["prismw", "A PRISMATIC WEAPON", GwWire.CHEAT_PRISMATIC, 1]]],
	["HEARTHCRAFT", [["lifekit", "FISH, ORE, ESSENCE", GwWire.CHEAT_LIFE_KIT, 0], ["life10", "+10 LEVELS", GwWire.CHEAT_LIFE_LEVELS, 10]]],
	["WALK FAST (x4)", [["walk1", "ON", GwWire.CHEAT_WALK_FAST, 1], ["walk0", "OFF", GwWire.CHEAT_WALK_FAST, 0]]],
	["MAX HERO", [["maxhero", "LEVEL 60, JOB, PRISMATIC GEAR, PERFECT GEMS", GwWire.CHEAT_MAX_HERO, 0]]],
]

var last: String = ""
## WALK FAST as the server last said (the ON or OFF button stands lit), for as long as the client runs.
static var walk_fast: bool = false


func opened() -> void:
	title = "DEBUG"
	# Wide enough for the longest rows (SUPPLIES, GEMS): at 660 they ran past the frame (15 Dec playtest).
	frame_rect = Rect2(120, 40, 720, 450)


func paint_body(inner: Rect2) -> void:
	var y: float = inner.position.y
	for row in ROWS:
		UiKit.text(self, Vector2(inner.position.x, y + 6), String(row[0]), 12, UiKit.GOLD_DIM)
		var x: float = inner.position.x + 190
		for b in row[1]:
			var w: float = 30.0 + 9.0 * String(b[1]).length()
			var lit: bool = (String(b[0]) == "walk1" and walk_fast) or (String(b[0]) == "walk0" and not walk_fast)
			button(String(b[0]), Rect2(x, y, w, 28), String(b[1]), not busy, lit, 12)
			x += w + 6
		y += 40
	UiKit.text(self, Vector2(inner.position.x, y + 10), "TEST SERVERS ONLY: THE SERVER CHECKS EVERY ONE", 10, UiKit.BONE_DIM)
	if not last.is_empty():
		UiKit.text(self, Vector2(inner.position.x, y + 32), last.to_upper(), 12, UiKit.GOOD)


func press_body(id: String) -> void:
	for row in ROWS:
		for b in row[1]:
			if String(b[0]) == id:
				_cheat(int(b[2]), int(b[3]))
				return


func _cheat(kind: int, arg: int) -> void:
	if shell.hero.is_empty():
		return
	var r: Dictionary = await do(GwWire.cheat(int(shell.hero["id"]), kind, arg))
	if int(r["t"]) == GwWire.R_CHEAT:
		last = String(r["text"])
		if kind == GwWire.CHEAT_WALK_FAST:
			walk_fast = arg != 0
	queue_redraw()
