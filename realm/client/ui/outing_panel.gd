class_name OutingPanel
extends PanelBase
## What a field outing brought back, shown over the town when she walks in again: coin banked, XP, levels, potions
## drunk, items found, nodes gathered, and how she left (the gate, a waystone, fled or a lost connection, a kick, a
## shutdown). While a gravestone of hers stands (rules 7), three lines say where it is, what it holds and how long
## she has to take it back.

const LEFT: Array[String] = ["WALKED OUT OF THE GATE", "BANKED AT A WAYSTONE", "FLED THE FIELD: YOU DIED WHERE YOU STOOD", "WAS SENT HOME", "THE FIELD CLOSED", "THE VAULT RUN IS OVER", "THE FIELD WAS LOST", "NEVER ENTERED", "WENT DOWN THE CRYPT STAIR"]

var outing: Dictionary = {}


func opened() -> void:
	title = "THE RETURN"
	frame_rect = Rect2(260, 96, 440, 330) if shell.grave_lines().is_empty() else Rect2(230, 78, 500, 384)


func paint_body(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y
	var left: int = int(outing.get("left", 0))
	UiKit.text(self, Vector2(inner.get_center().x, y), LEFT[left] if left < LEFT.size() else "LEFT THE FIELD", 14, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	var rows: Array = [["COIN BANKED", GameNames.commas(int(outing.get("coin", 0)))], ["XP", GameNames.commas(int(outing.get("xp", 0)))],
		["LEVELS", "+%d" % int(outing.get("levels", 0))], ["ITEMS FOUND", str(int(outing.get("found", 0)))],
		["NODES GATHERED", str(int(outing.get("gathered", 0)))], ["POTIONS DRUNK", str(int(outing.get("potions", 0)))]]
	for i in rows.size():
		var quiet: bool = String(rows[i][1]) == "0" or String(rows[i][1]) == "+0"
		UiKit.text(self, Vector2(x + 30, y + 36 + i * 28.0), String(rows[i][0]), 15, UiKit.BONE_DIM if quiet else UiKit.BONE)
		UiKit.text(self, Vector2(inner.end.x - 30, y + 36 + i * 28.0), String(rows[i][1]), 17, UiKit.BONE_DIM if quiet else UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	var stone: PackedStringArray = shell.grave_lines()
	for i in stone.size():
		UiKit.text(self, Vector2(inner.get_center().x, y + 36 + rows.size() * 28.0 + 8.0 + i * 18.0), stone[i], 13, UiKit.BAD if i == 0 else UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	button("close", Rect2(inner.get_center().x - 60, inner.end.y - 40, 120, 34), "ONWARD", true, false, 15)
