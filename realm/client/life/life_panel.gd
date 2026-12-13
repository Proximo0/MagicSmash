class_name LifePanel
extends PanelBase
## What the life stations' panels share (docs/realm/life.md): her XP in the seven skills (asked when the panel
## opens, kept fresh from every reply), the skill's strip at the top (level, the bar to the next level, what the
## skill is for), the rows a recipe is drawn as and the line that says what the last work made.
## The gateway judges every request; a panel only shows what it will say.

const HEAD_H: float = 60.0
const ROW_BG: Color = Color(0.065, 0.055, 0.065)
const ROW_BG_HOVER: Color = Color(0.1, 0.085, 0.09)
const ROW_BG_SEL: Color = Color(0.1, 0.06, 0.06)
const LOCKED: Color = Color(0.45, 0.4, 0.38)

## Her XP in the seven skills (LifeNames' order), and whether the gateway has said so yet.
var xp: Array[int] = [0, 0, 0, 0, 0, 0, 0]
var have_xp: bool = false
## What the last work made, shown at the foot.
var result: String = ""
var result_bad: bool = false


func opened() -> void:
	read_skills()


func read_skills() -> void:
	var r: Dictionary = await shell.link.call_req(LifeWire.skills(shell.hero_id()))
	if not is_instance_valid(self):
		return
	if int(r["t"]) == LifeWire.R_LIFE and int(r.get("k", -1)) == LifeWire.K_SKILLS:
		xp.assign(r["xp"])
		have_xp = true


func level_of(skill: int) -> int:
	return LifeNames.level(xp[skill])


## A reply's new XP total in `skill`: kept; a level gained is told and sounded.
func learned(skill: int, total: int) -> void:
	var before: int = level_of(skill)
	xp[skill] = maxi(xp[skill], total)
	var now: int = level_of(skill)
	if have_xp and now > before:
		Sfx.play("skill_up")
		say("%s LEVEL %d" % [LifeNames.skill_name(skill), now])


## The skill's strip across the top of `inner`; returns the y under it.
func skill_head(inner: Rect2, skill: int) -> float:
	var r := Rect2(inner.position, Vector2(inner.size.x, HEAD_H - 10.0))
	UiKit.frame(self, r, Color(UiKit.GOLD_DIM, 0.5), Color(0.06, 0.05, 0.06, 1.0))
	var col: Color = LifeNames.SKILL_COLOURS[skill]
	var lv: int = level_of(skill)
	var wide: bool = r.size.x >= 560.0
	UiKit.text(self, r.position + Vector2(12, 5), LifeNames.skill_name(skill), 18, col)
	if wide:
		UiKit.text(self, r.position + Vector2(12, 28), LifeNames.SKILL_NOTES[skill], 12, UiKit.BONE_DIM)
	var bw: float = 220.0 if wide else r.size.x - 24.0
	var bx: float = r.end.x - bw - 12.0
	UiKit.text(self, Vector2(bx - 12.0 if wide else r.end.x - 12.0, r.position.y + 5), "LEVEL %d" % lv, 18, UiKit.BONE, HORIZONTAL_ALIGNMENT_RIGHT)
	var bar_r := Rect2(bx, r.position.y + (12.0 if wide else 30.0), bw, 10.0)
	UiKit.bar(self, bar_r, LifeNames.level_part(xp[skill]), col)
	if wide:
		UiKit.text(self, Vector2(bar_r.end.x, r.position.y + 28), to_next(skill), 11, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	return inner.position.y + HEAD_H


## "120 XP TO LEVEL 5", or the top's own words.
func to_next(skill: int) -> String:
	var lv: int = level_of(skill)
	if lv >= int(LifeNames.tables().get("level_max", 99)):
		return "THE TOP OF THE CRAFT"
	return "%s XP TO LEVEL %d" % [GameNames.commas(LifeNames.xp_to_reach(lv + 1) - xp[skill]), lv + 1]


## One recipe's row: the icon of a stack kind, its name, a line under it and a word at the right. A row she has
## not the level for is dimmed and its line says the level it asks. Registers the hit `id`.
func recipe_row(id: String, r: Rect2, icon_kind: int, name: String, sub: String, right: String, locked: String, selected: bool) -> void:
	hit(id, r)
	draw_rect(r, ROW_BG_SEL if selected else (ROW_BG_HOVER if hover_id == id else ROW_BG))
	draw_rect(r, UiKit.GOLD if selected else Color(UiKit.GOLD_DIM, 0.3), false, 1.0)
	var is_locked: bool = not locked.is_empty()
	var side: float = minf(32.0, r.size.y - 6.0)
	draw_texture_rect(UiArt.stack_icon(icon_kind, 32), Rect2(r.position + Vector2(6, (r.size.y - side) / 2.0), Vector2(side, side)), false, Color(1, 1, 1, 0.4) if is_locked else Color.WHITE)
	UiKit.text(self, r.position + Vector2(side + 14.0, r.size.y / 2.0 - 17.0), name, 14, LOCKED if is_locked else UiKit.BONE)
	UiKit.text(self, r.position + Vector2(side + 14.0, r.size.y / 2.0 + 1.0), locked if is_locked else sub, 11, UiKit.BAD.darkened(0.15) if is_locked else UiKit.BONE_DIM)
	if not right.is_empty():
		UiKit.text(self, Vector2(r.end.x - 8.0, r.position.y + r.size.y / 2.0 - 8.0), right, 13, LOCKED if is_locked else UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)


## "HAVE / NEED" of a stack kind in her bag, as a line at `at`, red when she is short. Returns whether she has it.
func need_line(at: Vector2, kind: int, need: int) -> bool:
	var have: int = shell.coin() if kind == GameNames.KIND_COIN else shell.stack_count(GameNames.PLACE_BAG, kind)
	draw_texture_rect(UiArt.stack_icon(kind, 20), Rect2(at + Vector2(0, -2), Vector2(20, 20)), false)
	UiKit.text(self, at + Vector2(26, 0), "%s %s" % [GameNames.commas(need), GameNames.stack_name(kind)], 13, UiKit.BONE if have >= need else UiKit.BAD)
	UiKit.text(self, at + Vector2(300, 0), "YOU HAVE %s" % GameNames.commas(have), 12, UiKit.BONE_DIM if have >= need else UiKit.BAD, HORIZONTAL_ALIGNMENT_RIGHT)
	return have >= need


## The last work's line, at the foot of `inner`.
func result_line(inner: Rect2) -> void:
	UiKit.text(self, Vector2(inner.position.x, inner.end.y - 18.0), result, 13, UiKit.BAD if result_bad else UiKit.GOLD)


## Reads a "made" reply (cook, smelt, bind) into the foot's line and her XP; `made_word` and `lost_word` name
## what came out and what was lost ("COOKED", "BURNT").
func take_made(r: Dictionary, thing: String, made_word: String, lost_word: String) -> bool:
	if not is_instance_valid(self) or int(r["t"]) != LifeWire.R_LIFE or int(r.get("k", -1)) != LifeWire.K_COOK:
		result = ""
		return false
	var made: int = int(r["made"])
	var lost: int = int(r["lost"])
	result = "%s %d %s" % [made_word, made, thing]
	if lost > 0:
		result += "   %s %d" % [lost_word, lost]
	result += "   +%s %s XP" % [GameNames.commas(int(r["xp"])), LifeNames.skill_name(int(r["skill"]))]
	result_bad = made == 0
	learned(int(r["skill"]), int(r["total"]))
	return true
