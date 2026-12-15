class_name SkillsPanel
extends LifePanel
## HEARTHCRAFT (Curtis, 15 Dec 2026: the life skills' name in the game): her seven crafts on one page (docs/realm/life.md): the level of each, the bar to the next level, what the
## skill is for and where it is trained. Read from the gateway when it opens (LifeWire.skills).

const ROW_H: float = 56.0
## Where each skill is trained (LifeNames' order).
const WHERE: Array[String] = [
	"EMBER VEINS, IN EVERY FIELD",
	"SEAMS, IN EVERY FIELD",
	"NIGHTSHADE, IN EVERY FIELD",
	"THE JETTY, AND THE PONDS OF THE GLADES",
	"BONE CAIRNS IN THE FIELDS, THE BINDING STONE",
	"THE HEARTH",
	"THE FURNACE"]


func opened() -> void:
	title = "HEARTHCRAFT"
	super()


func paint_body(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y - 6.0
	var top: int = int(LifeNames.tables().get("level_max", 99))
	var total: int = 0
	for s in WHERE.size():
		var r := Rect2(x, y + s * ROW_H, inner.size.x, ROW_H - 6.0)
		var col: Color = LifeNames.SKILL_COLOURS[s]
		var lv: int = level_of(s)
		total += lv
		draw_rect(r, ROW_BG)
		draw_rect(r, Color(UiKit.GOLD_DIM, 0.3), false, 1.0)
		draw_rect(Rect2(r.position, Vector2(4, r.size.y)), col)
		UiArt.draw_icon(self, UiArt.named_icon("life_" + LifeNames.skill_name(s).to_lower()), Rect2(r.position + Vector2(12, (r.size.y - 32.0) / 2.0), Vector2(32, 32)))
		UiKit.text(self, r.position + Vector2(54, 5), LifeNames.skill_name(s), 17, col)
		UiKit.text(self, r.position + Vector2(54, 28), LifeNames.SKILL_NOTES[s], 12, UiKit.BONE_DIM)
		UiKit.text(self, Vector2(r.position.x + 262, r.position.y + 5), "LEVEL %d" % lv, 17, UiKit.BONE if lv > 1 else LOCKED)
		var bar_r := Rect2(r.position.x + 350, r.position.y + 10, 240, 10)
		UiKit.bar(self, bar_r, LifeNames.level_part(xp[s]), col)
		UiKit.text(self, Vector2(bar_r.end.x + 12, r.position.y + 6), to_next(s) if lv < top else "THE TOP OF THE CRAFT", 12, UiKit.BONE_DIM)
		UiKit.text(self, Vector2(r.end.x - 10, r.position.y + 28), WHERE[s], 11, UiKit.GOLD_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	UiKit.text(self, Vector2(inner.end.x, inner.end.y - 14.0), "ALL SEVEN TOGETHER: %d OF %d" % [total, top * WHERE.size()], 12, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	if not have_xp:
		UiKit.text(self, Vector2(x, inner.end.y - 14.0), "ASKING THE REALM...", 12, UiKit.BONE_DIM)
