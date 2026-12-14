class_name BestiaryPanel
extends PanelBase
## The bestiary (Bestiary): every monster kind she has slain, as a wall of pictures with how many of each, and the
## one picked on the right: its picture, its count, and the pages she has opened by slaying it (its home at 1, its
## ways at 10, its numbers at 100, the old word on it at 1000), and how many more open the next. B opens it in town
## and in the field. Kinds she has not slain are not shown, only counted; a kind added to the core's table appears
## when she first slays one.

const CELL: float = 48.0
const COLS: int = 8
const ROWS: int = 6
const DETAIL_X: float = 404.0
const DIM: Color = Color(0.45, 0.4, 0.38)
## The colour of each page's heading (1, 10, 100, 1000).
const PAGE_COL: Array[Color] = [Color(0.85, 0.8, 0.7), Color(0.75, 0.85, 0.65), Color(0.65, 0.8, 0.95), Color(1.0, 0.72, 0.3)]
const PAGE_NAMES: Array[String] = ["FIRST SLAIN", "ITS WAYS", "ITS NUMBERS", "THE OLD WORD"]

## The kind picked (-1: the first slain).
var picked: int = -1


func opened() -> void:
	title = "THE BESTIARY"
	if shell != null and shell.has_method("refresh_kills") and not bool(shell.get("in_field")):
		shell.refresh_kills()


func paint_body(inner: Rect2) -> void:
	var slain: Array[int] = Bestiary.slain()
	var x: float = inner.position.x
	var y: float = inner.position.y - 4
	UiKit.text(self, Vector2(x, y), "%d OF %d KINDS SLAIN   %s KILLS IN ALL" % [slain.size(), RealmLink.kind_count(), GameNames.commas(Bestiary.total())], 12, UiKit.GOLD)
	if slain.is_empty():
		UiKit.paragraph(self, Vector2(x, y + 40), "Nothing slain yet. Every monster you kill in the fields is written here: its picture, how many you have slain, and more of what it is as the count grows.", inner.size.x - 40.0, 13)
		return
	if picked < 0 or not slain.has(picked):
		picked = slain[0]
	var first: int = scroll_of("wall") * COLS
	for i in range(first, mini(slain.size(), first + COLS * ROWS)):
		var k: int = slain[i]
		var j: int = i - first
		var r := Rect2(x + (j % COLS) * CELL, y + 22 + (j / COLS) * CELL, CELL - 4, CELL - 4)
		hit("kind:%d" % k, r)
		draw_rect(r, Color(0.09, 0.07, 0.08) if hover_id == "kind:%d" % k else Color(0.06, 0.05, 0.06))
		_picture(k, r.grow(-3))
		var n: int = Bestiary.kills(k)
		UiKit.text(self, Vector2(r.end.x - 2, r.end.y - 13), _short(n), 10, PAGE_COL[_pages_open(n) - 1], HORIZONTAL_ALIGNMENT_RIGHT)
		draw_rect(r, UiKit.GOLD if k == picked else Color(UiKit.GOLD_DIM, 0.35), false, 1.0)
	if slain.size() > COLS * ROWS:
		UiKit.text(self, Vector2(x, y + 26 + ROWS * CELL), "THE WHEEL SHOWS MORE", 10, UiKit.BONE_DIM)
	_detail(picked, Rect2(x + DETAIL_X, y, inner.size.x - DETAIL_X, inner.size.y))


func _detail(k: int, r: Rect2) -> void:
	var box := Rect2(r.position + Vector2(0, 22), Vector2(96, 96))
	UiKit.frame(self, box, UiKit.GOLD_DIM, Color(0.04, 0.035, 0.04, 0.95))
	_picture(k, box.grow(-8))
	var tx: float = box.end.x + 14.0
	UiKit.text(self, Vector2(tx, box.position.y + 2), Bestiary.name_of(k), 18, UiKit.BONE)
	var n: int = Bestiary.kills(k)
	UiKit.text(self, Vector2(tx, box.position.y + 28), "SLAIN %s" % GameNames.commas(n), 14, UiKit.GOLD)
	var next: int = Bestiary.next_page(n)
	UiKit.text(self, Vector2(tx, box.position.y + 50), "THE NEXT PAGE AT %s (%s MORE)" % [GameNames.commas(next), GameNames.commas(next - n)] if next > 0 else "EVERY PAGE IS OPEN", 11, UiKit.BONE_DIM)
	var y: float = box.end.y + 14.0
	var w: float = r.size.x - 8.0
	for p in Bestiary.pages(k, n):
		var at: int = Bestiary.PAGES.find(int(p[0]))
		UiKit.text(self, Vector2(r.position.x, y), "%s  (%s)" % [PAGE_NAMES[at], GameNames.commas(int(p[0]))], 12, PAGE_COL[at])
		y += UiKit.line_height(12) + 2.0
		for line in p[1]:
			y += UiKit.paragraph(self, Vector2(r.position.x + 8, y), String(line), w - 8.0, 12) + 2.0
		y += 6.0
	if next > 0:
		UiKit.text(self, Vector2(r.position.x, y), "%s  (%s)" % [PAGE_NAMES[Bestiary.PAGES.find(next)], GameNames.commas(next)], 12, DIM)


## A kind's picture, its painted part fitted into `r` at a whole-number scale where it can be (pixel art stays crisp).
func _picture(k: int, r: Rect2) -> void:
	var p: Array = Bestiary.picture(k)
	var tex: Texture2D = p[0]
	var src: Rect2 = p[1]
	var s: float = minf(r.size.x / src.size.x, r.size.y / src.size.y)
	if s >= 1.0:
		s = floorf(s)
	var sz: Vector2 = (src.size * s).round()
	draw_texture_rect_region(tex, Rect2((r.get_center() - sz / 2.0).round(), sz), src)


## Pages open at `n` kills (1..4).
static func _pages_open(n: int) -> int:
	var open: int = 0
	for p in Bestiary.PAGES:
		if n >= p:
			open += 1
	return maxi(open, 1)


## A count in four characters at most: 999, 1.2K, 34K, 1.2M.
static func _short(n: int) -> String:
	if n < 1000:
		return str(n)
	if n < 10000:
		return "%.1fK" % (n / 1000.0)
	if n < 1000000:
		return "%dK" % (n / 1000)
	return "%.1fM" % (n / 1000000.0)


func press_body(id: String) -> void:
	if id.begins_with("kind:"):
		picked = int(id.trim_prefix("kind:"))


func wheel_body(dir: int) -> void:
	scroll_by("wall", dir, int(ceil(Bestiary.slain().size() / float(COLS))), ROWS)


func key_body(e: InputEventKey) -> bool:
	if e.keycode == KEY_B:
		close()
		return true
	return false
