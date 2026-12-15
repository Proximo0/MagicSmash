class_name SheetPanel
extends PanelBase
## The hero sheet: who she is and what she wears on the left (each piece with its sockets), and four pages on the
## right that say what every number does, in the core's own sentences (RealmLink.stat_rows and the notes):
## ATTRIBUTES (the six: points spent, her race's gift, what her gear adds, the total and what it comes to), BONUSES
## (the eleven her gems add, each under its cap), SKILLS (her weapon, her class's and job's passives and each skill
## at her level) and GATHERING (the three skills, a node's time and yield with her gear). Her attribute points are
## spent here, in town or over the field (H): + on an attribute sets a point aside (- takes it back), the totals show
## what they would come to, and CONFIRM sends them to the server (which checks each against her points); UNDO drops
## them. Over the field (`field` set) her points are the field's own (rules 2): a level is hers to spend once its XP
## is banked, and a spend takes hold there at once.

const TAB_NAMES: Array[String] = ["ATTRIBUTES", "BONUSES", "SKILLS", "GATHERING"]
const T_ATTRIBUTES: int = 0
const T_BONUSES: int = 1
const T_SKILLS: int = 2
const T_GATHERING: int = 3
## The left column's width and the pages' (canvas px).
const SIDE_W: float = 196.0
const PAGE_W: float = 622.0
const DIM: Color = Color(0.45, 0.4, 0.38)
## An attribute's row on the ATTRIBUTES page, and the strip over the rows that says what is left to spend.
const ROW_H: float = 50.0
const STRIP_H: float = 26.0

var tab: int = T_ATTRIBUTES
## Points set aside on each attribute and not yet confirmed.
var pending: Array[int] = [0, 0, 0, 0, 0, 0]
var last_result: String = ""
## The field client when the sheet is open over a field (its `sheet_view`), else null.
var field: Node = null


func opened() -> void:
	title = "THE HERO SHEET"
	shell.refresh_inventory()


## Her hero as the sheet shows it: the shell's, and over a field the field's points and what she may spend there.
func sheet_hero() -> Dictionary:
	if field == null or not field.has_method("sheet_view"):
		return shell.hero
	var v: Dictionary = field.sheet_view()
	if not v.has("points"):
		return shell.hero
	var h: Dictionary = shell.hero.duplicate()
	h["stats"] = Array(v["points"])
	h["unspent"] = int(v.get("unspent", 0))
	h["unspent_carried"] = int(v.get("unspent_carried", 0))
	return h


func paint_body(inner: Rect2) -> void:
	var h: Dictionary = sheet_hero()
	var x: float = inner.position.x
	var y: float = inner.position.y - 6
	_side(h, x, y)
	var px: float = x + SIDE_W + 14.0
	tabs(TAB_NAMES, tab, Vector2(px, y), 118.0)
	match tab:
		T_ATTRIBUTES:
			_attributes(h, px, y + 40)
		T_BONUSES:
			_bonuses(px, y + 40)
		T_SKILLS:
			_skills(h, px, y + 40)
		T_GATHERING:
			_gathering(h, px, y + 40)
	var said: String = "Points are spent on this page, anywhere; gear is worn from the bag; gems are set at the jeweller."
	if field != null:
		said = "A level's point is yours to spend once its XP is banked at a waystone; it takes hold at once."
	var foot: String = last_result if not last_result.is_empty() else said
	UiKit.text(self, Vector2(x, inner.end.y - 14), foot, 11, UiKit.GOLD if not last_result.is_empty() else UiKit.BONE_DIM)
	button("bag", Rect2(inner.end.x - 110, inner.end.y - 34, 100, 30), "THE BAG", true, false, 12)


## Who she is, what she wears (six pieces, each with its sockets) and her belt.
func _side(h: Dictionary, x: float, y: float) -> void:
	var cls: int = int(h.get("class", 1))
	var race: int = int(h.get("race", 0))
	var mid: float = x + SIDE_W / 2.0
	var c0 := Vector2(mid, y + 62)
	draw_arc(c0 + Vector2(0, 30), 46.0, 0.0, TAU, 40, Color(UiKit.GOLD_DIM, 0.6), 1.0)
	UiArt.draw_hero(self, cls, race, c0, 88.0, int(h.get("look", 0)))
	UiKit.text(self, Vector2(mid, y + 116), String(h.get("name", "")), 18, UiKit.BONE, HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.text(self, Vector2(mid, y + 140), "LEVEL %d %s" % [int(h.get("level", 1)), GameNames.class_name_of(cls)], 13, UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	var job: String = GameNames.job_name_of(int(h.get("job", GameNames.NO_JOB)))
	UiKit.text(self, Vector2(mid, y + 157), GameNames.race_name_of(race) + ("  " + job if job != "NONE" else ""), 11, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.text(self, Vector2(mid, y + 172), "%s XP" % GameNames.commas(int(h.get("xp", 0))), 11, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	var unspent: int = int(h.get("unspent", 0))
	UiKit.text(self, Vector2(mid, y + 187), "%d POINTS TO SPEND" % unspent, 11, UiKit.GOOD if unspent > 0 else UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	# What she wears: three by two, in the slots' order.
	UiKit.text(self, Vector2(x + 4, y + 210), "WORN", 12, UiKit.GOLD)
	var worn: Dictionary = {}
	for it in shell.items_at(GameNames.PLACE_WORN):
		worn[int(it["slot"])] = it
	for s in 6:
		var r := Rect2(mid - 66.0 + (s % 3) * 44.0, y + 228 + (s / 3) * 44.0, 42, 42)
		draw_rect(r, Color(0.06, 0.05, 0.06))
		if worn.has(s):
			var it: Dictionary = worn[s]
			hit("wornit:%d" % int(it["id"]), r)
			item_cell(it, r)
		else:
			draw_rect(r, Color(UiKit.GOLD_DIM, 0.35), false, 1.0)
			# The slot's shape, pressed into it: nothing worn there.
			UiArt.draw_icon(self, UiArt.named_icon("slot_" + GameNames.SLOTS[s].to_lower()), r)
			hit("slot:%d" % s, r)
			tip("slot:%d" % s, GameNames.SLOTS[s], "Nothing worn here. Wear a piece from the bag.")
	# Her belt.
	UiKit.text(self, Vector2(x + 4, y + 324), "BELT", 12, UiKit.GOLD)
	var belt: Array = h.get("belt", [0, 0, 0])
	for i in 3:
		var r := Rect2(mid - 66.0 + i * 44.0, y + 342, 42, 42)
		draw_rect(r, Color(0.06, 0.05, 0.06))
		draw_rect(r, Color(UiKit.GOLD_DIM, 0.35), false, 1.0)
		var k: int = int(belt[i]) if i < belt.size() else 0
		if k != 0:
			hit("belt:%d" % i, r)
			tip_stack("belt:%d" % i, k)
			UiArt.draw_icon(self, UiArt.stack_icon(k, 32), r)
		else:
			UiArt.draw_icon(self, UiArt.named_icon("slot_belt"), r)
			hit("belt:%d" % i, r)
			tip("belt:%d" % i, "BELT", "Empty. Put a potion or cooked fish on the belt at the merchant.")


## An attribute's total: the points she spent, her race's gift and what her worn gear adds.
func attribute_total(h: Dictionary, attribute: int) -> int:
	var stats: Array = h.get("stats", [0, 0, 0, 0, 0, 0])
	return int(stats[attribute]) + int((GameNames.RACE_BONUS[clampi(int(h.get("race", 0)), 0, GameNames.RACE_BONUS.size() - 1)] as Array)[attribute]) + shell.gear_points(attribute)


## Points she has that are not set aside yet (her unspent less the pending ones; never below 0).
func points_left(h: Dictionary) -> int:
	return maxi(int(h.get("unspent", 0)) - pending_total(), 0)


func pending_total() -> int:
	var n: int = 0
	for p in pending:
		n += p
	return n


func _attributes(h: Dictionary, px: float, y: float) -> void:
	# Her points changed under the page (a level, another window): what was set aside no longer fits, so it goes.
	if pending_total() > int(h.get("unspent", 0)):
		pending = [0, 0, 0, 0, 0, 0]
	_spend_strip(h, px, y)
	y += STRIP_H + 4.0
	var left: int = points_left(h)
	for col in [["SPENT", 250], ["RACE", 300], ["GEAR", 350], ["TOTAL", 412]]:
		UiKit.text(self, Vector2(px + int(col[1]), y), String(col[0]), 11, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	UiKit.text(self, Vector2(px + 430, y), "WHAT IT COMES TO", 11, UiKit.BONE_DIM)
	var stats: Array = h.get("stats", [0, 0, 0, 0, 0, 0])
	var race: int = clampi(int(h.get("race", 0)), 0, GameNames.RACE_BONUS.size() - 1)
	for i in 6:
		var ry: float = y + 16 + i * ROW_H
		draw_rect(Rect2(px - 6, ry - 3, PAGE_W + 6, ROW_H - 4), Color(0.065, 0.055, 0.065) if i % 2 == 0 else Color(0.05, 0.043, 0.05))
		var add: int = pending[i]
		var total: int = attribute_total(h, i) + add
		UiArt.draw_icon(self, UiArt.named_icon("stat_" + GameNames.STATS[i].to_lower()), Rect2(px - 2, ry + 5, 32, 32))
		UiKit.text(self, Vector2(px + 38, ry), GameNames.STATS[i], 16, UiKit.BONE)
		# + sets a point aside, - takes one back; the points set aside stand after them in green.
		if left > 0 or add > 0:
			button("add:%d" % i, Rect2(px + 132, ry - 1, 28, 22), "+", left > 0 and not busy, false, 14)
			tip("add:%d" % i, GameNames.STATS[i], GameNames.stat_note(i), "SET A POINT ASIDE: CONFIRM SPENDS IT")
		if add > 0:
			button("sub:%d" % i, Rect2(px + 164, ry - 1, 28, 22), "-", not busy, false, 14)
			UiKit.text(self, Vector2(px + 198, ry + 2), "+%d" % add, 13, UiKit.GOOD)
		for col in [[int(stats[i]), 250], [int((GameNames.RACE_BONUS[race] as Array)[i]), 300], [shell.gear_points(i), 350]]:
			UiKit.text(self, Vector2(px + int(col[1]), ry + 2), str(int(col[0])), 14, UiKit.BONE if int(col[0]) > 0 else DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		UiKit.text(self, Vector2(px + 412, ry - 1), str(total), 18, UiKit.GOOD if add > 0 else UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		UiKit.text(self, Vector2(px + 430, ry + 2), String(RealmLink.attribute_now(i, total)), 13, UiKit.GOOD if total > 0 else DIM)
		UiKit.paragraph(self, Vector2(px + 38, ry + 22), GameNames.stat_note(i), PAGE_W - 50.0, 11, UiKit.BONE_DIM)


## The strip over the attributes: how many points are left to spend (a gentle gold while there are any), and,
## once some are set aside, CONFIRM and UNDO.
func _spend_strip(h: Dictionary, px: float, y: float) -> void:
	var left: int = points_left(h)
	var set_aside: int = pending_total()
	var r := Rect2(px - 6, y, PAGE_W + 6, STRIP_H)
	var glow: float = 0.5 + 0.5 * sin(time * 2.4) if left > 0 else 0.0
	draw_rect(r, Color(0.09, 0.075, 0.05) if left > 0 or set_aside > 0 else Color(0.05, 0.043, 0.05))
	draw_rect(r, Color(UiKit.GOLD, 0.35 + 0.35 * glow) if left > 0 else Color(UiKit.GOLD_DIM, 0.35), false, 1.0)
	var words: String = "NO POINTS TO SPEND: ONE COMES WITH EVERY LEVEL"
	var later: int = int(h.get("unspent_carried", 0))
	if later > 0:
		words = "NO POINTS TO SPEND: BANK AT A WAYSTONE FOR %d MORE" % later
	if left > 0 and set_aside > 0:
		words = "%d OF %d POINTS LEFT TO SPEND: + ON AN ATTRIBUTE" % [left, left + set_aside]
	elif left > 0:
		words = ("%d POINT TO SPEND" if left == 1 else "%d POINTS TO SPEND") % left + ": + ON AN ATTRIBUTE"
	elif set_aside > 0:
		words = "EVERY POINT IS SET ASIDE"
	UiKit.text(self, Vector2(px + 4, y + 5), words, 13, UiKit.GOLD if left > 0 else UiKit.BONE_DIM)
	if set_aside > 0:
		button("confirm", Rect2(r.end.x - 196, y + 3, 110, STRIP_H - 6), "CONFIRM %d" % set_aside, not busy, true, 12)
		button("undo", Rect2(r.end.x - 80, y + 3, 76, STRIP_H - 6), "UNDO", not busy, false, 12)
		tip("confirm", "CONFIRM", "Spend the points set aside. They are hers for good: no station takes them back.")
		tip("undo", "UNDO", "Take back every point set aside; nothing is spent.")


## Sends what is set aside, one attribute at a time (the server checks each against her points), then clears it.
func confirm_points() -> void:
	var spent: PackedStringArray = []
	for i in 6:
		var n: int = pending[i]
		if n <= 0:
			continue
		var r: Dictionary = await do(GwWire.spend_point(shell.hero_id(), i, n))
		if int(r["t"]) != GwWire.R_OK:
			break
		pending[i] = 0
		spent.append("+%d %s" % [n, GameNames.STATS[i]])
	done_sound({"t": GwWire.R_OK if pending_total() == 0 else GwWire.R_ERR}, "bell")
	if not spent.is_empty():
		last_result = "SPENT: " + ", ".join(spent)
	pending = [0, 0, 0, 0, 0, 0]
	queue_redraw()


func _bonuses(px: float, y: float) -> void:
	UiKit.text(self, Vector2(px, y), "What the gems in her worn gear add. Each counts up to its cap, and no further.", 11, UiKit.BONE_DIM)
	for b in GameNames.BONUSES:
		var ry: float = y + 20 + b * 30.0
		draw_rect(Rect2(px - 6, ry - 2, PAGE_W + 6, 28), Color(0.065, 0.055, 0.065) if b % 2 == 0 else Color(0.05, 0.043, 0.05))
		_bonus_row(b, px, ry)


## One bonus on a row: its name, what she has of it over the most that counts, and what it does.
func _bonus_row(b: int, px: float, ry: float) -> void:
	var row: Dictionary = RealmLink.stat_rows()[6 + b]
	var v: int = shell.gear_bonus(b)
	var cap: int = int(row["cap"])
	UiKit.text(self, Vector2(px, ry + 4), String(row["name"]), 14, UiKit.BONE if v > 0 else UiKit.BONE_DIM)
	UiKit.text(self, Vector2(px + 150, ry - 1), String(RealmLink.bonus_now(b, v)), 15, UiKit.GOLD if v > 0 else DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	UiKit.text(self, Vector2(px + 150, ry + 14), "of %s" % String(RealmLink.bonus_now(b, cap)), 9, UiKit.BAD if v >= cap else UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	# The core's sentence ends with its cap, which stands under the value here.
	var note: String = String(row["note"])
	var at_most: int = note.rfind(" At most ")
	if at_most > 0:
		note = note.left(at_most)
	var lines: PackedStringArray = UiKit.fit_lines(note, 11, PAGE_W - 170.0)
	for i in lines.size():
		UiKit.text(self, Vector2(px + 164, ry + (6 if lines.size() == 1 else 0) + i * 12.0), lines[i], 11, UiKit.BONE_DIM)


## A heading and what it says, wrapped; returns the y under it.
func _said(px: float, y: float, head: String, words: String, col: Color = UiKit.BONE_DIM) -> float:
	UiKit.text(self, Vector2(px, y), head, 12, UiKit.GOLD)
	return y + 16.0 + UiKit.paragraph(self, Vector2(px, y + 16), words, PAGE_W - 12.0, 12, col) + 6.0


func _skills(h: Dictionary, px: float, y: float) -> void:
	var cls: int = int(h.get("class", 1))
	var job: int = int(h.get("job", GameNames.NO_JOB))
	var level: int = int(h.get("level", 1))
	var cooldown: int = shell.gear_bonus(GameNames.B_COOLDOWN)
	y = _said(px, y, "WEAPON", GameNames.plain(String(RealmLink.weapon_note(cls))), UiKit.BONE)
	var own: String = GameNames.plain(String(RealmLink.class_note(cls)))
	y = _said(px, y, "THE %s" % GameNames.class_name_of(cls), own if not own.is_empty() else "No passive of her own: the trainer's classes each have one.", UiKit.BONE if not own.is_empty() else UiKit.BONE_DIM)
	if cls != 0:
		var jn: String = GameNames.job_note(job)
		y = _said(px, y, "THE %s" % GameNames.job_name_of(job) if not jn.is_empty() else "JOB", jn if not jn.is_empty() else "None yet: the trainer gives one at level %d, after THE CLASS TRIAL." % GameNames.JOB_LEVEL, UiKit.BONE if not jn.is_empty() else UiKit.BONE_DIM)
	for s in GameNames.class_skills(cls, job, level, int(h.get("picks", 0))):
		var row: Array = s
		var rank: int = int(row[2])
		UiArt.draw_icon(self, UiArt.skill_icon(String(row[0])), Rect2(px, y + 2, 32, 32), Color.WHITE if rank > 0 else Color(0.55, 0.5, 0.5, 0.8))
		UiKit.text(self, Vector2(px + 40, y), String(row[0]), 14, UiKit.BONE if rank > 0 else UiKit.BONE_DIM)
		var state: String = "RANK %d OF 5" % rank if rank > 0 else "AT LEVEL %d" % int(row[1])
		UiKit.text(self, Vector2(px + 40 + UiKit.text_width(String(row[0]), 14) + 12.0, y + 2), state, 11, UiKit.GOLD if rank > 0 else Color(0.6, 0.4, 0.4))
		var words: String = GameNames.skill_words(int(row[6]), cls, level, cooldown)
		if words.is_empty():
			words = String(row[3]) + "."
		y += 18.0 + maxf(18.0, UiKit.paragraph(self, Vector2(px + 40, y + 18), words, PAGE_W - 52.0, 12, UiKit.BONE if rank > 0 else UiKit.BONE_DIM)) + 6.0
	var cut: int = RealmLink.cooldown_cut(cls, cooldown)
	if cut > 0:
		UiKit.text(self, Vector2(px, y + 2), "Her skills are ready %d%% sooner (her class and her COOLDOWN bonus): the times above count it." % cut, 11, UiKit.GOOD)


func _gathering(h: Dictionary, px: float, y: float) -> void:
	var gather: Array = h.get("gather", [0, 0, 0])
	var speed: int = shell.gear_bonus(GameNames.B_GATHER_SPEED)
	var yield_pct: int = mini(shell.gear_bonus(GameNames.B_GATHER_YIELD), int((RealmLink.stat_rows()[6 + GameNames.B_GATHER_YIELD] as Dictionary)["cap"]))
	for i in 3:
		var ry: float = y + i * 76.0
		draw_rect(Rect2(px - 6, ry - 3, PAGE_W + 6, 72), Color(0.065, 0.055, 0.065) if i % 2 == 0 else Color(0.05, 0.043, 0.05))
		var xp: int = int(gather[i]) if i < gather.size() else 0
		var lv: int = GameNames.gather_level(xp)
		UiArt.draw_icon(self, UiArt.named_icon("life_" + GameNames.GATHER_SKILLS[i].to_lower()), Rect2(px - 2, ry + 2, 32, 32))
		UiKit.text(self, Vector2(px + 38, ry), GameNames.GATHER_SKILLS[i], 16, UiKit.BONE)
		UiKit.text(self, Vector2(px + 160, ry + 2), "LEVEL %d" % lv, 14, UiKit.GOLD)
		if lv < GameNames.GATHER_LEVEL_MAX:
			var from: int = GameNames.gather_xp_to_reach(lv)
			var to: int = GameNames.gather_xp_to_reach(lv + 1)
			UiKit.bar(self, Rect2(px + 240, ry + 6, 180, 8), float(xp - from) / float(maxi(to - from, 1)), UiKit.GOLD_DIM)
			UiKit.text(self, Vector2(px + 430, ry + 2), "%s / %s XP TO LEVEL %d" % [GameNames.commas(xp - from), GameNames.commas(to - from), lv + 1], 11, UiKit.BONE_DIM)
		UiKit.paragraph(self, Vector2(px + 38, ry + 22), String(RealmLink.gather_note(i, lv)), PAGE_W - 50.0, 11, UiKit.BONE_DIM)
		# With what she wears, when her gems add to it: the time her GATHER SPEED leaves a node, and what her
		# GATHER YIELD makes of her level's share.
		if speed > 0 or (yield_pct > 0 and i < 2):
			var tenths: int = RealmLink.gather_tenths(i, lv, speed)
			var with: String = "WITH HER GEAR: %s s a node" % (str(tenths / 10) if tenths % 10 == 0 else "%d.%d" % [tenths / 10, tenths % 10])
			if i < 2:
				with += ", %d%% more from each" % GameNames.gather_more(lv, yield_pct)
			UiKit.text(self, Vector2(px + 38, ry + 52), with, 11, UiKit.GOOD)
	var by: float = y + 3 * 76.0 + 8.0
	UiKit.text(self, Vector2(px, by), "WHAT HER GEMS ADD TO GATHERING (A TOPAZ, AN EMERALD OR AN AMBER IN A CHARM)", 12, UiKit.GOLD)
	for j in 3:
		_bonus_row(GameNames.B_GATHER_SPEED + j, px, by + 20 + j * 30.0)


func press_body(id: String) -> void:
	if id.begins_with("add:"):
		last_result = ""
		if points_left(shell.hero) > 0:
			pending[int(id.trim_prefix("add:"))] += 1
	elif id.begins_with("sub:"):
		var i: int = int(id.trim_prefix("sub:"))
		pending[i] = maxi(pending[i] - 1, 0)
	elif id == "undo":
		pending = [0, 0, 0, 0, 0, 0]
		last_result = "NOTHING SPENT"
	elif id == "confirm":
		last_result = ""
		await confirm_points()
	elif id.begins_with("tab:"):
		tab = int(id.trim_prefix("tab:"))
	elif id == "bag":
		close()
		var t: Node = shell.base
		if t is TownScreen:
			(t as TownScreen).open_bag()
