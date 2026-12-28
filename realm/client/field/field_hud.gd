class_name FieldHud
extends Control
## The hero's HUD, drawn in the 480 x 270 canvas: health and XP bars, the three skills with cooldowns, the
## three potions, the haul and class level, a shrine's blessing while it lasts, the tide's clock, a boss's
## bar, and the downed and raising screens. It reads the dictionary `RealmLink.hero_view()` and `world()`.
## Skills Space (1), E (2), R (the ultimate); F holds
## interact (banking), G the BLOOD MARK's rite at a waystone (both rebindable); potions 4 5 6. A hero who carries
## the mark sees it by her health; standing at a waystone shows what holding does there.

const W: float = 480.0
const H: float = 270.0
## The faces, each at one canvas px a design px (3 screen px in the 1440 x 810 window): BODY Jersey10 (capitals
## 10 px) for every word and number, MID Jersey15 (15) for a cooldown's seconds and a potion's letter, GOTHIC_S
## Jacquard12 (12) for a boss's name, GOTHIC Jacquard24 (24) for the downed and joining words.
enum { BODY, MID, GOTHIC_S, GOTHIC }
const STYLES: Array = ["jersey10", "jersey15", "jacquard12", "jacquard24"]
## From one line of BODY text to the next.
const LINE: float = 14.0
const TICKS_PER_S: float = 20.0
## The tide's clock from the field's tick, rules section 8: one begins every 30 minutes and lasts 5. (A
## stand-in until the core's tide job gives its own clock; `world.tide` decides which side it is on.)
const TIDE_EVERY_TICKS: int = 30 * 60 * 20
const TIDE_LEN_TICKS: int = 5 * 60 * 20
const BANK_HOLD_TICKS: float = 60.0
## Cursed chests (realm/core CHEST_PX, CHEST_NEAR_PX, CHEST_WAKING, CHEST_SHUT).
const CHEST_TOUCH_PX: float = 32.0
const CHEST_NEAR_PX: float = 420.0
const CHEST_SHUT: int = 0
const CHEST_WAKING: int = 1
## The rite (realm/core RITE_NEAR_PX, RITE_POSTED, RITE_RUNNING); a posted one is pointed to within this (px).
const RITE_NEAR_PX: float = 460.0
const RITE_POINT_PX: float = 2000.0
const COMPASS: Array[String] = ["EAST", "SOUTH-EAST", "SOUTH", "SOUTH-WEST", "WEST", "NORTH-WEST", "NORTH", "NORTH-EAST"]
## The BLOOD MARK's rite is held this long (realm/core pvp.rs MARK_HOLD, 5 s).
const MARK_HOLD_TICKS: float = 100.0
const MARK_RED: Color = Color(0.85, 0.08, 0.1)
const SKILL_KEYS: Array[String] = ["SPACE", "E", "R"]
const POTION_KEYS: Array[String] = ["4", "5", "6"]
## The class levels the three buttons unseal at (skill 2 moved from 25 to 15 with skills from level 1).
const SKILL_LEVELS: Array[int] = [GameNames.SKILL1_LEVEL, GameNames.SKILL2_LEVEL, GameNames.JOB_LEVEL]
## A skill's name on its box when the whole name does not fit (else its first word): SECOND WIND read "SECOND".
const SKILL_SHORT: Dictionary = {"SECOND WIND": "2ND WIND", "HALLOWED GROUND": "HALLOWED"}
const PANEL: Color = Color(0.04, 0.03, 0.06, 0.72)
const EDGE: Color = Color(0.55, 0.45, 0.3, 0.9)
const TEXT: Color = Color(0.92, 0.92, 0.85)
const DIM: Color = Color(0.6, 0.6, 0.62)
## Coin she would lose on a death far from a waystone: a warm warning, not the grey of a quiet line.
const UNBANKED: Color = Color(0.95, 0.6, 0.35)
const GOOD: Color = Color(0.55, 0.85, 0.5)
## A shrine's blessing: its gold, and when its clock turns to warn (ticks: the last 15 s).
const BLESS_COL: Color = Color(0.95, 0.85, 0.5)
const BLESS_LATE_TICKS: int = 300
## The bounty list's top (canvas px): under the coin box and the corner map.
const BOUNTY_TOP: float = 110.0
## The jobs' short names for the field (WorldWire.BOUNTY_JOBS, the board's words, in the same order).
const BOUNTY_SHORT: Array[String] = ["BREAK A CAMP", "SLAY A RARE", "WIN A RITE", "OPEN 2 CHESTS", "MINE 4 VEINS",
	"CUT 4 SEAMS", "PICK 4 SHADE", "GATHER 8 NODES"]
const BOUNTY_W: float = 150.0
## The bounties' share of their look while she fights (`fighting`).
const BOUNTY_FIGHT_ALPHA: float = 0.3
## Low health (the screen's edge): it shows under LOW_HP, pulses faster under LOW_HP_DIRE, this many px deep.
const LOW_HP: float = 0.3
const LOW_HP_DIRE: float = 0.15
const LOW_EDGE_PX: float = 22.0
const LOW_EDGE_COL: Color = Color(0.75, 0.04, 0.03)
## A vault's run (`world.vault`): which row is THE CLASS TRIAL (realm/core VAULT_CLASS_TRIAL).
const VAULT_TRIAL: int = 5
## THE DESCENT's vault (realm/core tables VAULT_DESCENT).
## The boss bar's box ends here (HUD px); what stands under it starts lower.
const BOSS_BAR_END_Y: float = 55.0
const VAULT_DESCENT: int = 6
## The banner's life (s): it comes in over BANNER_IN_S, holds, and goes over BANNER_OUT_S.
const BANNER_S: float = 3.2
## A banner with words spoken under it (Brother Moth) stays longer, to be read.
const BANNER_SUB_S: float = 5.5
const BANNER_IN_S: float = 0.25
const BANNER_OUT_S: float = 0.8
const BANNER_Y: float = 64.0
## It keeps this far from each side (the corner map's width), so it never runs under the map.
const BANNER_CLEAR_PX: float = 74.0
## A notice under the big words of a fall sits this far (px) over the screen's foot, clear of the bottom bar.
const NOTICE_LOW_PX: float = 62.0
## Her gravestone's box: left of the corner map, under the row the rite's banner takes.
const GRAVE_BOX: Rect2 = Rect2(W - 166.0, 72.0, 93.0, 33.0)

var hero: Dictionary = {}
var world: Dictionary = {}
var debug_text: String = ""
## A line over the field (the shell's warning before leaving by Esc); empty draws nothing.
var notice: String = ""
## The notice tells of a PRISMATIC find: drawn in the turning colours instead of the warning red.
var notice_prismatic: bool = false
## The numbers panel, a developer's view: only with F3 or --debug=1.
var show_debug: bool = false
## Screenshots and tests: show a tide or a boss the core has not made yet.
var fake_tide: bool = false
var fake_boss: bool = false
## The waystone she stands at (0..6, -1 none), and whether the rite's key is held (the hold bar is the rite's).
var near_stone: int = -1
## Where the hero stands (px), for the cursed chests' words.
var hero_at: Vector2 = Vector2.ZERO
## The lesson of the vale's teaching stone she stands by (FieldVale), or -1.
var vale_lesson: int = -1
var rite_held: bool = false
## The low-health beat's phase last frame (its heartbeat is played as a beat begins).
var _beat_ph: float = 1.0
## The gate's guard (RealmClient._gate_guard): a step south is held back at the gate, whether her yes can be taken
## yet, and whether it has been given.
var gate_asking: bool = false
var gate_ready: bool = false
var gate_yes: bool = false
## The field she is going into (-1 not known), for the way in; when she last fell (s, -1 never), what it cost and
## where she wakes (the waystone she banked at, 7 none): see FieldScreens.
var entering_field: int = -1
var entering_descent: bool = false
var fallen_at: float = -1.0
var fallen_coin: int = 0
var fallen_xp: int = 0
var fallen_banked: int = 7
## Her hero id, for the node she works.
var me: int = -1
## The class she chose (1..6; -1 not known): named on the HUD while the rules make her a NOVICE (RealmClient.chosen).
var chosen_class: int = -1
## Other heroes in view (RealmLink.player_buffer): with none, nobody is there to raise her when she is struck down.
var others_in_view: int = 0
## Today's bounties as the shell last heard them (WorldWire.K_BOUNTIES: rows of [job, count, need]); empty draws none.
var bounties: Dictionary = {}
## True while she was hit in the last few seconds (realm_client): the bounties fade so the fight shows through.
var fighting: bool = false
## A boss's coming and its fall in big words (`show_banner`): the text, its colour and when it was asked (s).
var banner: String = ""
var banner_col: Color = Color.WHITE
var banner_at: float = -100.0
## A smaller line under the banner (Brother Moth's words), "" none.
var banner_sub: String = ""
## Where this frame's notice and the gate's question are drawn (no size: none), so the gravestone's box gives way
## to their words.
var _notice_box: Rect2 = Rect2()
## How far down this frame's banner reaches, its words under it too (0: none), so the notice goes under it.
var _banner_end_y: float = 0.0
## Where this frame's banner (and its words) lies, Rect2() none: the gravestone's box gives way to it.
var _banner_box: Rect2 = Rect2()
## When the banner was last looked at (s), so a held banner's age stands still; -1 never.
var _banner_drawn_t: float = -1.0
var _gate_box: Rect2 = Rect2()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_state(h: Dictionary, w: Dictionary, dbg: String) -> void:
	hero = h
	world = w
	debug_text = dbg
	queue_redraw()


func _txt(p: Vector2, s: String, col: Color = TEXT, style: int = BODY) -> void:
	# `p` is the top left of the capitals. One design pixel of shadow, whole pixels only.
	var n: String = STYLES[style]
	var f: Font = UiKit.face(n)
	var fs: int = UiKit.crisp(n)
	if style >= GOTHIC_S:
		s = UiKit.title_case(s)
	var base: Vector2 = (p + Vector2(0, UiKit.cap(n))).round()
	f.draw_string(get_canvas_item(), base + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.85))
	f.draw_string(get_canvas_item(), base, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _width(s: String, style: int = BODY) -> float:
	var n: String = STYLES[style]
	if style >= GOTHIC_S:
		s = UiKit.title_case(s)
	return UiKit.face(n).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.crisp(n)).x


## `s` cut short (no dots: a name is still read by its start) until it fits in `w` px.
func _fit(s: String, w: float, style: int = BODY) -> String:
	var t: String = s
	while t.length() > 1 and _width(t, style) > w:
		t = t.left(t.length() - 1)
	return t


func _ctxt(center_x: float, y: float, s: String, col: Color = TEXT, style: int = BODY) -> void:
	_txt(Vector2(roundf(center_x - _width(s, style) / 2.0), y), s, col, style)


func _rtxt(right_x: float, y: float, s: String, col: Color = TEXT, style: int = BODY) -> void:
	_txt(Vector2(right_x - _width(s, style), y), s, col, style)


## A centred line as one row, or two when one would run under the corner map: cut after a ": " when both halves
## fit, else at the space nearest the middle.
func _corner_lines(s: String) -> PackedStringArray:
	var room: float = (FieldMini.RECT.position.x - 2.0 - W / 2.0) * 2.0 - 16.0
	if _width(s) <= room or not s.contains(" "):
		return [s]
	var colon: int = s.find(": ")
	if colon > 0 and _width(s.left(colon + 1)) <= room and _width(s.substr(colon + 2)) <= room:
		return [s.left(colon + 1), s.substr(colon + 2)]
	var mid: int = s.length() / 2
	var cut: int = s.rfind(" ", mid)
	var cut2: int = s.find(" ", mid)
	if cut < 0 or (cut2 >= 0 and cut2 - mid < mid - cut):
		cut = cut2
	return [s.left(cut), s.substr(cut + 1)]


func _box(r: Rect2, fill: Color = PANEL, edge: Color = EDGE) -> void:
	draw_rect(r, fill)
	draw_rect(r, edge, false, 1.0)


func _bar(r: Rect2, frac: float, col: Color) -> void:
	draw_rect(r, Color(0, 0, 0, 0.7))
	draw_rect(Rect2(r.position, Vector2(roundf(r.size.x * clampf(frac, 0.0, 1.0)), r.size.y)), col)
	draw_rect(r, EDGE, false, 1.0)


static func clock(ticks: int) -> String:
	var s: int = maxi(ticks, 0) / 20
	return "%d:%02d" % [s / 60, s % 60]


func _draw() -> void:
	_notice_box = Rect2()
	_gate_box = Rect2()
	if show_debug and not debug_text.is_empty():
		var lines: PackedStringArray = debug_text.split("\n")
		var dw: float = 0.0
		for l in lines:
			dw = maxf(dw, _width(l))
		_box(Rect2(2, 60, dw + 8.0, 4 + lines.size() * LINE), Color(0, 0, 0, 0.6), Color(0, 0, 0, 0))
		for i in lines.size():
			_txt(Vector2(6, 63 + i * LINE), lines[i], Color(0.85, 0.95, 0.8))
	_draw_world_clock()
	_draw_banner()
	if not notice.is_empty():
		# One line, or two split at the space nearest the middle when one would run under the corner map.
		var lines: PackedStringArray = _corner_lines(notice)
		var nw: float = 0.0
		for l in lines:
			nw = maxf(nw, _width(l))
		nw = minf(nw + 16.0, W - 20.0)
		var ny: float = maxf(58.0, _banner_end_y + 4.0)
		# Struck down or fallen: the big words take the middle, so the notice sits just over the bottom bar.
		if _big_words_up(Time.get_ticks_msec() / 1000.0):
			ny = H - NOTICE_LOW_PX - lines.size() * LINE
		_notice_box = Rect2(roundf(W / 2.0 - nw / 2.0), ny, roundf(nw), 4 + lines.size() * LINE)
		var nt: float = Time.get_ticks_msec() / 1000.0
		if notice_prismatic:
			_box(_notice_box, Color(0.05, 0.04, 0.08, 0.92), GameNames.prismatic_colour(nt))
		else:
			_box(_notice_box, Color(0.2, 0.04, 0.04, 0.88), EDGE)
		for i in lines.size():
			if notice_prismatic:
				# Each letter a step further round the colour wheel, all of it turning.
				var lx: float = roundf(W / 2.0 - _width(lines[i]) / 2.0)
				for c in lines[i].length():
					var ch: String = lines[i][c]
					if ch != " ":
						_txt(Vector2(lx, 62 + i * LINE), ch, GameNames.prismatic_colour(nt + i, c * 0.04))
					lx += _width(ch)
			else:
				_ctxt(W / 2.0, 62 + i * LINE, lines[i], TEXT)
	if hero.is_empty():
		_draw_entering()
		return
	if int(hero["downed"]) > 0 or not bool(hero["alive"]):
		_draw_downed()
	else:
		_draw_low_health()
	_draw_vale()
	_draw_vitals()
	_draw_skills()
	_draw_potions()
	_draw_haul()
	_draw_bounties()
	_draw_blessing()
	_draw_banking()
	_draw_gate()
	_draw_chest()
	_draw_omens()
	_draw_node()
	_draw_rite()
	_draw_lantern()
	_draw_descent()
	_draw_mark()
	_draw_grave()
	_draw_fallen()


## Bottom left: her class or calling and its level, health, and her class XP, numbers inside the bars.
func _draw_vitals() -> void:
	var hp: int = int(hero["health"])
	var mx: int = maxi(int(hero["max_health"]), 1)
	var frac: float = float(hp) / float(mx)
	_box(Rect2(3, H - 55, 130, 52))
	# Her class (or job) and her level now, once: the level she came in with is not shown beside it (28 Dec: "NOVICE
	# 1 ... LV 4" read as two levels).
	_txt(Vector2(7, H - 52), _fit(who_text(hero, chosen_class), 84.0), Color(1.0, 0.85, 0.5))
	_rtxt(129, H - 52, "LV %d" % int(hero["level"]), DIM)
	_bar(Rect2(7, H - 38, 122, 14), frac, Color(0.75, 0.15, 0.15) if frac > 0.3 else Color(0.95, 0.35, 0.1))
	_ctxt(68, H - 36, "%d / %d" % [hp, mx], TEXT)
	# Class XP (the saved hero's, with this outing's); at 60 there is no next step.
	var need: int = int(hero["xp_need"])
	_bar(Rect2(7, H - 21, 122, 14), float(hero["xp"]) / float(need) if need > 0 else 1.0, Color(0.25, 0.4, 0.75))
	var xp_words: String = "%d / %d" % [int(hero["xp"]), need] if need > 0 else "MASTERED"
	# Named, so the blue bar under the red one reads as experience (dropped when the numbers fill the bar).
	if need > 0 and _width("XP " + xp_words) <= 116.0:
		xp_words = "XP " + xp_words
	_ctxt(68, H - 19, xp_words, Color(0.85, 0.9, 1.0))


## The HUD's name for her: her job's, else her class's; while the rules make her a NOVICE (below level 10) the class
## she chose, as the town and the sheet name her.
static func who_text(h: Dictionary, chosen_cls: int) -> String:
	var job: int = int(h.get("job", -1))
	if job >= 0:
		return GameNames.job_name_of(job)
	var c: int = int(h.get("class", 0))
	if c == 0 and chosen_cls > 0:
		c = chosen_cls
	return GameNames.class_name_of(c)


## A NOVICE's sealed third box: when her own class's skills open (she chose `chosen_cls`), else when the slot does.
static func lock_lines(slot: int, rules_class: int, chosen_cls: int) -> PackedStringArray:
	if rules_class == 0 and chosen_cls > 0 and slot == 2:
		var cname: String = GameNames.class_name_of(chosen_cls)
		return PackedStringArray([cname + " AT" if cname.length() <= 7 else cname, "LEVEL %d" % GameNames.SKILL1_LEVEL])
	return PackedStringArray(["OPENS AT", "LEVEL %d" % SKILL_LEVELS[slot]])


func _draw_skills() -> void:
	var skills: PackedInt32Array = hero["skills"]
	var x0: float = 137.0
	for slot in 3:
		var id: int = skills[slot * 4]
		var r := Rect2(x0 + slot * 87, H - 55, 84, 52)
		_box(r)
		var cx: float = r.position.x + 42.0
		if id < 0:
			var lock: Texture2D = UiArt.glyph("lock")
			if lock != null:
				draw_texture_rect(lock, Rect2(r.position.x + 3, r.position.y + 4, 16, 16), false, Color(1, 1, 1, 0.55))
				cx += 9.0
			# The lock says sealed; the words say when it opens, the level in the keys' gold.
			var lines: PackedStringArray = lock_lines(slot, int(hero["class"]), chosen_class)
			_ctxt(cx, r.position.y + 4, _fit(lines[0], 62.0), DIM)
			_ctxt(cx, r.position.y + 19, lines[1], Color(0.85, 0.72, 0.45))
		else:
			var info: Dictionary = RealmLink.skill_info(id)
			var whole: String = String(info["name"])
			# Its action tile on the left (the 16 px half), the words centred in the rest.
			var tile: Texture2D = UiArt.skill_icon(whole, 16)
			# A name too long beside its tile (SECOND WIND read "SECOND") is written whole across the box instead.
			if tile != null and _width(whole) > 62.0 and _width(whole) <= 80.0:
				tile = null
			if tile != null:
				draw_texture_rect(tile, Rect2(r.position.x + 3, r.position.y + 4, 16, 16), false)
				cx += 9.0
			var room: float = 80.0 if tile == null else 62.0
			var word: String = whole if _width(whole) <= room else _fit(SKILL_SHORT.get(whole, whole.split(" ")[0]), room)
			var rank: int = (skills[slot * 4 + 3] - 100) / 15 + 1
			var left: int = skills[slot * 4 + 1]
			var full: int = maxi(skills[slot * 4 + 2], 1)
			if left > 0:
				# Cooling: the shade falls as it readies, the seconds left large where the rank was.
				var f: float = clampf(float(left) / float(full), 0.0, 1.0)
				draw_rect(Rect2(r.position.x + 1, r.position.y + 1, 82, roundf(50.0 * f)), Color(0, 0, 0, 0.7))
				_ctxt(cx, r.position.y + 4, word, DIM)
				_ctxt(cx, r.position.y + 17, "%d" % ceili(float(left) / TICKS_PER_S), Color(1, 0.9, 0.6), MID)
			else:
				draw_rect(r.grow(-1.0), Color(0.9, 0.8, 0.4, 0.1))
				_ctxt(cx, r.position.y + 4, word, TEXT)
				_ctxt(cx, r.position.y + 19, "RANK %d" % rank, DIM)
		_ctxt(r.position.x + 42.0, r.position.y + 37, SKILL_KEYS[slot], Color(0.75, 0.65, 0.45))


func _draw_potions() -> void:
	var belt: PackedInt32Array = hero["belt"]
	var x0: float = 399.0
	for slot in 3:
		var id: int = belt[slot * 3]
		var r := Rect2(x0 + slot * 26, H - 55, 23, 52)
		_box(r)
		var cx: float = r.position.x + 12.0
		if id < 0:
			# An empty belt slot: its flask's shape, pressed in.
			var ghost: Texture2D = UiArt.named_icon("slot_belt", 16)
			if ghost != null:
				draw_texture_rect(ghost, Rect2(r.position.x + 4, r.position.y + 4, 16, 16), false)
			else:
				_ctxt(cx, r.position.y + 12, "-", DIM)
		else:
			# Its picture (a potion, a cooked fish, a bound rune: stack kind 100 + id), else its first letter.
			var pic: Texture2D = UiArt.stack_icon(100 + id, 16)
			if pic != null and pic.get_width() == 16:
				draw_texture_rect(pic, Rect2(r.position.x + 4, r.position.y + 4, 16, 16), false)
			else:
				_ctxt(cx, r.position.y + 4, String(RealmLink.potion_name(id)).left(1), TEXT, MID)
			_ctxt(cx, r.position.y + 23, "x%d" % belt[slot * 3 + 1], Color(0.8, 0.9, 1.0))
			var rest: int = belt[slot * 3 + 2]
			if rest > 0:
				draw_rect(Rect2(r.position.x + 1, r.position.y + 1, 21, roundf(50.0 * clampf(float(rest) / 200.0, 0.0, 1.0))), Color(0, 0, 0, 0.6))
		_ctxt(cx, r.position.y + 37, POTION_KEYS[slot], Color(0.75, 0.65, 0.45))


## Top right: the coin she carries and whether it is banked yet.
func _draw_haul() -> void:
	_box(Rect2(W - 122, 3, 119, 32))
	if not bool(hero["banked"]) and int(hero["coin"]) > 0:
		# Coin at risk: the box's edge breathes in the warning colour until she banks it at a waystone.
		var glow: float = 0.7 + 0.3 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 0.6)
		draw_rect(Rect2(W - 121, 4, 117, 30), Color(UNBANKED, glow), false, 2.0)
	_txt(Vector2(W - 117, 6), "COIN %d" % int(hero["coin"]), Color(1.0, 0.85, 0.35))
	var banked: String = "SAFE AT STONE %d" % (int(hero["waystone"]) + 1) if bool(hero["banked"]) else "NOT YET BANKED"
	_txt(Vector2(W - 117, 20), banked, GOOD if bool(hero["banked"]) else UNBANKED)


## A shrine's blessing (rules 6, quiet zones), over her vitals while it lasts: its name, what it gives and the time
## left. `blessed` is the ticks left.
func _draw_blessing() -> void:
	var left: int = int(hero.get("blessed", 0))
	if left <= 0:
		return
	var r := Rect2(3, H - 72, 130, 15)
	_box(r, Color(0.1, 0.08, 0.03, 0.8), BLESS_COL)
	_txt(Vector2(7, H - 70), "BLESSED", BLESS_COL)
	_rtxt(129, H - 70, clock(left), TEXT if left > BLESS_LATE_TICKS else Color(0.95, 0.5, 0.3))


func _draw_banking() -> void:
	var hold: int = int(hero["hold"])
	var y: float = H / 2.0 + 16.0
	if hold > 0 and rite_held:
		_ctxt(W / 2.0, y, "THE RITE OF THE BLOOD MARK", MARK_RED)
		_bar(Rect2(W / 2.0 - 40, y + 14, 80, 5), float(hold) / MARK_HOLD_TICKS, MARK_RED)
	elif hold > 0:
		_ctxt(W / 2.0, y, "BANKING THE SPOILS", Color(1.0, 0.85, 0.3))
		_bar(Rect2(W / 2.0 - 40, y + 14, 80, 5), float(hold) / BANK_HOLD_TICKS, Color(1.0, 0.85, 0.3))
	elif near_stone >= 0 and bool(hero["alive"]):
		var bank: String = "HOLD %s  BANK AND LEAVE" % _key("interact")
		var rite: String = "HOLD %s  %s THE BLOOD MARK" % [_key("mark"), "LAY DOWN" if marked() else "TAKE UP"]
		var bw: float = maxf(_width(bank), _width(rite)) + 14.0
		_box(Rect2(roundf(W / 2.0 - bw / 2.0), y - 4, roundf(bw), 32))
		_ctxt(W / 2.0, y, bank, TEXT)
		_ctxt(W / 2.0, y + 14, rite, MARK_RED if not marked() else DIM)


## The gate's question: she pushed south at the gate, and leaving takes a yes. The gate keeps all she carries, but
## a gravestone of hers in this field stays where it is on its clock (rules 7): a third line says so. Beside her
## own stone the gate does not ask: the interact key takes back what she left first (RealmClient.confirm_leave),
## and the stone's own line stands here.
func _draw_gate() -> void:
	if not (gate_asking or gate_yes) or not bool(hero["alive"]) or int(hero["hold"]) > 0:
		return
	var g: Dictionary = FieldGrave.mine(hero, int(world.get("field", -1)))
	if FieldGrave.near(g, hero_at):
		return
	var lines: PackedStringArray = gate_lines(gate_yes, gate_ready, g, _key("interact"))
	# Under her, where the banking prompt stands.
	var y: float = H / 2.0 + 16.0
	var bw: float = 14.0
	for l in lines:
		bw = maxf(bw, _width(l) + 14.0)
	_gate_box = Rect2(roundf(W / 2.0 - bw / 2.0), y - 4, roundf(bw), 4 + lines.size() * LINE)
	# Solid under its frame: the question stands over whatever it meets (the bounties' box at the right).
	draw_rect(_gate_box, Color(0.04, 0.035, 0.045, 0.94))
	_box(_gate_box)
	_ctxt(W / 2.0, y, lines[0], Color(1.0, 0.85, 0.3))
	_ctxt(W / 2.0, y + LINE, lines[1], TEXT if gate_ready or gate_yes else DIM)
	if lines.size() > 2:
		_ctxt(W / 2.0, y + 2 * LINE, lines[2], FieldGrave.LATE if float(g["secs"]) < FieldGrave.LATE_S else FieldGrave.PALE)


## The gate's question in words: what she is asked, then what the interact key (`key`) does or why it does nothing
## yet (after her yes: that the gate is open), and a third line while her own gravestone (`g`, FieldGrave.mine)
## stands in this field: the gate keeps what she carries, the stone stays behind with the time it has left.
static func gate_lines(yes: bool, ready: bool, g: Dictionary, key: String) -> PackedStringArray:
	var out := PackedStringArray(["LEAVE THE FIELD BY THE GATE?", "PRESS %s TO LEAVE, KEEPING ALL YOU CARRY" % key])
	if yes:
		out = PackedStringArray(["THE GATE IS OPEN", "WALK SOUTH THROUGH IT"])
	elif not ready:
		out[1] = "YOU HAVE ONLY JUST COME THROUGH: STEP AWAY FIRST"
	if not g.is_empty() and bool(g["here"]):
		out.append("YOUR GRAVESTONE STAYS HERE: %s LEFT" % FieldGrave.clock(float(g["secs"])))
	return out


## Is she carrying the BLOOD MARK?
func marked() -> bool:
	return bool(hero.get("marked", false))


static func _key(action: String) -> String:
	return ShellSettings.key_label(ShellSettings.key(action))


## The mark she carries: a red seal by her health, seen at a glance.
func _draw_mark() -> void:
	if not marked():
		return
	var r := Rect2(3, H - 73, 98, 16)
	_box(r, Color(0.3, 0.02, 0.03, 0.88), MARK_RED)
	_txt(r.position + Vector2(5, 3), "BLOOD MARKED", Color(1.0, 0.75, 0.72))


func _draw_downed() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.45, 0.0, 0.0, 0.22))
	var secs: int = ceili(float(hero["downed"]) / TICKS_PER_S)
	_ctxt(W / 2.0, H / 2.0 - 76, "Struck down  %d" % secs, Color(1.0, 0.4, 0.35), GOTHIC)
	_ctxt(W / 2.0, H / 2.0 - 42, downed_line(others_in_view), TEXT)
	_bar(Rect2(W / 2.0 - 40, H / 2.0 - 26, 80, 5), float(hero["raise_pct"]) / 100.0, Color(0.5, 1.0, 0.65))


## The line under "Struck down": a friend in view can raise her; alone, she is told plainly that none will come.
static func downed_line(others: int) -> String:
	return "An ally at your side can raise you" if others > 0 else "No one is near to raise you"


## The way in: a dark veil, a turning sigil, the field's name, a line of its lore and a tip that changes.
func _draw_entering() -> void:
	var t: float = Time.get_ticks_msec() / 1000.0
	draw_rect(Rect2(0, 0, W, H), FieldScreens.VEIL)
	var f: int = entering_field if entering_field >= 0 else int(world.get("field", -1))
	var pulse: float = 0.5 + 0.5 * sin(t * 2.0)
	FieldScreens.sigil(self, Vector2(W / 2.0, H / 2.0 - 58), 22.0, t, Color(FieldScreens.BLOOD.r, FieldScreens.BLOOD.g, FieldScreens.BLOOD.b, 0.4 + 0.4 * pulse))
	var name: String = GameNames.FIELDS[f] if f >= 0 and f < GameNames.FIELDS.size() else "THE FIELDS"
	var lore: String = FieldScreens.LORE[f] if f >= 0 and f < FieldScreens.LORE.size() else ""
	if entering_descent:
		name = "THE DESCENT"
		lore = FieldDescent.WAY_IN
	_ctxt(W / 2.0, H / 2.0 - 22, name, FieldScreens.GOLD, GOTHIC)
	var y: float = H / 2.0 + 14
	if not lore.is_empty():
		for line in FieldScreens.wrap(lore, 54):
			_ctxt(W / 2.0, y, line, FieldScreens.BONE)
			y += LINE
	var dots: String = ".".repeat(1 + int(t * 2.0) % 3)
	_ctxt(W / 2.0, y + 8, "ENTERING" + dots, FieldScreens.DIM)
	var tip: String = FieldScreens.tip(t, _key("interact"), _key("map"))
	_ctxt(W / 2.0, H - 30, _fit(tip, W - 30.0), FieldScreens.DIM)


## Her own gravestone, if one stands (rules 7, FieldGrave). Left of the corner map: a small stone, the time it has
## left and which way it lies (or the field it stands in, when that is another). Beside it: what holding interact
## does, and the hold as a gold bar under the line.
func _draw_grave() -> void:
	var g: Dictionary = FieldGrave.mine(hero, int(world.get("field", -1)))
	if g.is_empty():
		return
	var secs: float = float(g["secs"])
	var f: int = int(g["field"])
	var where: String = FieldGrave.bearing(hero_at, g["at"] as Vector2, true)
	if not bool(g["here"]):
		# Another field: its last word (THE HANGED WOOD is WOOD).
		var names: PackedStringArray = (GameNames.FIELDS[f] if f >= 0 and f < GameNames.FIELDS.size() else "AWAY").split(" ")
		where = names[names.size() - 1]
	# Beside the corner map, under the line the rite's banner takes. A notice that reaches it is read first, and so
	# are the gate's question (which says the same of a stone here), the big words of a fall (which say the same)
	# or of being struck down.
	var up: bool = bool(hero["alive"]) and int(hero["downed"]) <= 0
	var falling: bool = fallen_at >= 0.0 and FieldScreens.fall_alpha(Time.get_ticks_msec() / 1000.0 - fallen_at) > 0.0
	if up and not falling and not _notice_box.intersects(GRAVE_BOX) and not _gate_box.intersects(GRAVE_BOX) and not _banner_box.intersects(GRAVE_BOX):
		_box(GRAVE_BOX)
		FieldGrave.stone(self, GRAVE_BOX.position + Vector2(13, 27), true, Time.get_ticks_msec() / 1000.0)
		var mid: float = GRAVE_BOX.position.x + 26.0 + (GRAVE_BOX.size.x - 28.0) / 2.0
		_ctxt(mid, GRAVE_BOX.position.y + 3, FieldGrave.clock(secs), FieldGrave.LATE if secs < FieldGrave.LATE_S else FieldGrave.GOLD)
		if bool(g["here"]):
			# Here: how far in yards and an arrow that points at it (28 Dec: "14 N" did not read as a way).
			var to: Vector2 = (g["at"] as Vector2) - hero_at
			var yd: int = maxi(1, roundi(to.length() / float(GameNames.PX_PER_YARD)))
			var words: String = "%d YD" % yd
			var tw: float = _width(words)
			var ax: float = mid - (tw + 12.0) / 2.0
			_txt(Vector2(ax, GRAVE_BOX.position.y + 17), words, TEXT)
			_arrow(Vector2(ax + tw + 7.0, GRAVE_BOX.position.y + 23.0), to.angle(), FieldGrave.GOLD)
		else:
			_ctxt(mid, GRAVE_BOX.position.y + 17, _fit(where, GRAVE_BOX.size.x - 30.0), DIM)
	if not up:
		return
	var p: Dictionary = FieldGrave.prompt(g, hero_at, _key("interact"))
	if p.is_empty():
		return
	var line: String = p["line"]
	var bw: float = _width(line) + 14.0
	# Over her head when a waystone's own lines are under her feet.
	var y: float = H / 2.0 - 52.0 if near_stone >= 0 else H / 2.0 + 12.0
	var pb := Rect2(roundf(W / 2.0 - bw / 2.0), y, roundf(bw), 18)
	_box(pb, PANEL, FieldGrave.PALE)
	_ctxt(W / 2.0, y + 4, line, TEXT if float(p["work"]) < 0.0 else FieldGrave.GOLD)
	if float(p["work"]) >= 0.0:
		var bar := Rect2(pb.position + Vector2(4, pb.size.y + 2), Vector2(pb.size.x - 8, 3))
		draw_rect(bar, Color(0, 0, 0, 0.75))
		draw_rect(Rect2(bar.position, Vector2(roundf(bar.size.x * float(p["work"])), bar.size.y)), FieldGrave.GOLD)


## A small solid arrow centred at `c` pointing at `angle` (radians, world: 0 east, PI/2 south), with a dark edge.
func _arrow(c: Vector2, angle: float, col: Color) -> void:
	var d := Vector2.from_angle(angle)
	var n := Vector2(-d.y, d.x)
	var tip: Vector2 = c + d * 5.0
	var pts := PackedVector2Array([tip, c - d * 4.0 + n * 4.0, c - d * 1.5, c - d * 4.0 - n * 4.0])
	var edge := PackedVector2Array([tip + d, c - d * 5.0 + n * 5.0, c - d * 2.0, c - d * 5.0 - n * 5.0])
	draw_colored_polygon(edge, Color(0, 0, 0, 0.8))
	draw_colored_polygon(pts, col)


## The fall: for a few seconds after her own FALLEN, what she dropped, where her gravestone stands and how long she
## has to take it back, and where she wakes, fading out.
func _draw_fallen() -> void:
	var a: float = FieldScreens.fall_alpha(Time.get_ticks_msec() / 1000.0 - fallen_at) if fallen_at >= 0.0 else 0.0
	if a <= 0.0:
		return
	draw_rect(Rect2(0, 0, W, H), Color(0.12, 0.0, 0.0, 0.55 * a))
	var g: Dictionary = FieldGrave.mine(hero, int(world.get("field", -1)))
	var lines: PackedStringArray = FieldScreens.fall_lines(fallen_coin, fallen_xp, fallen_banked, FieldGrave.fall_lines(g, hero_at, _key("interact")))
	var blood: Color = FieldScreens.BLOOD
	_ctxt(W / 2.0, H / 2.0 - 64, lines[0], Color(blood.r, blood.g, blood.b, a), GOTHIC)
	for i in range(1, lines.size()):
		# The last line (where she wakes) in gold, the rest in bone.
		var col: Color = FieldScreens.GOLD if i == lines.size() - 1 else TEXT
		_ctxt(W / 2.0, H / 2.0 - 26 + (i - 1) * LINE, _fit(lines[i], W - 16.0), Color(col.r, col.g, col.b, a))


func _draw_world_clock() -> void:
	var vault: PackedFloat32Array = world.get("vault", PackedFloat32Array())
	if vault.size() >= 5:
		_draw_vault_clock(vault)
		_draw_boss_bar()
		return
	var tick: int = int(world.get("tick", 0))
	var tide: bool = bool(world.get("tide", false)) or fake_tide
	var phase: int = tick % TIDE_EVERY_TICKS
	var s: String
	var col: Color
	if tide:
		var left: int = maxi(TIDE_LEN_TICKS - phase, 0) if not fake_tide else TIDE_LEN_TICKS * 3 / 5
		if world.has("tide_left") and not fake_tide:
			left = int(world["tide_left"])
		s = "THE TIDE  %s" % clock(left)
		col = Color(1.0, 0.45, 0.35)
		draw_rect(Rect2(0, 0, W, 3), Color(0.9, 0.15, 0.1, 0.55))
		draw_rect(Rect2(0, H - 3, W, 3), Color(0.9, 0.15, 0.1, 0.55))
		draw_rect(Rect2(0, 0, 3, H), Color(0.9, 0.15, 0.1, 0.55))
		draw_rect(Rect2(W - 3, 0, 3, H), Color(0.9, 0.15, 0.1, 0.55))
	else:
		var wait: int = int(world["tide_in"]) if world.has("tide_in") else TIDE_EVERY_TICKS - phase
		s = "TIDE IN %s" % clock(wait)
		col = DIM
	_box(Rect2(W / 2.0 - 55, 3, 110, 17), PANEL if not tide else Color(0.3, 0.04, 0.03, 0.85))
	_ctxt(W / 2.0, 6, s, col)
	_draw_boss_bar()


## A vault's own clock in place of the tide's (a vault has no tide): the trial's or the vault's time left, the next
## boss's coming while it waits, and the overtime in red once the run's minutes are up.
func _draw_vault_clock(v: PackedFloat32Array) -> void:
	# THE DESCENT keeps no vault clock: its floors' line says the time (FieldDescent.hud_line); here the depth.
	if int(v[0]) == VAULT_DESCENT:
		var d: PackedFloat32Array = world.get("descent", PackedFloat32Array())
		var depth: String = "THE DESCENT  FLOOR %d / %d" % [int(d[1]), FieldDescent.FLOORS] if d.size() >= 2 else "THE DESCENT"
		var dw: float = _width(depth, BODY) + 14.0
		_box(Rect2(W / 2.0 - dw / 2.0, 3, dw, 17), PANEL, FieldDescent.COLD)
		_ctxt(W / 2.0, 6, depth, FieldDescent.COLD.lightened(0.3))
		return
	var secs: float = v[1]
	var length: float = v[2]
	var name: String = "THE TRIAL" if int(v[0]) == VAULT_TRIAL else "THE VAULT"
	var s: String = "%s  %s" % [name, clock(int((length - secs) * 20.0))]
	var col: Color = TEXT
	var fill: Color = PANEL
	if secs >= length:
		s = "LAST  %s" % clock(int((length + v[3] - secs) * 20.0))
		col = Color(1.0, 0.45, 0.35)
		fill = Color(0.3, 0.04, 0.03, 0.85)
	_box(Rect2(W / 2.0 - 55, 3, 110, 17), fill)
	_ctxt(W / 2.0, 6, s, col)
	if v[4] >= 0.0 and (world.get("boss", {}) as Dictionary).is_empty():
		var who: String = "THE WARDEN" if int(v[0]) == VAULT_TRIAL else "A BOSS"
		var soon: bool = v[4] < 10.0
		_box(Rect2(W / 2.0 - 55, 22, 110, 15), PANEL, Color(0.8, 0.2, 0.55) if soon else EDGE)
		_ctxt(W / 2.0, 24, "%s IN %s" % [who, clock(int(v[4] * 20.0))], Color(1.0, 0.75, 0.45) if soon else DIM)


func _draw_boss_bar() -> void:
	var boss: Dictionary = world.get("boss", {})
	if fake_boss and boss.is_empty():
		boss = {"name": "THE HARVESTER", "health": 61000, "max_health": 80000}
	if not boss.is_empty():
		var mx: int = maxi(int(boss["max_health"]), 1)
		var frac: float = float(boss["health"]) / float(mx)
		_box(Rect2(W / 2.0 - 120, 23, 240, BOSS_BAR_END_Y - 23.0), PANEL, Color(0.8, 0.2, 0.55))
		_ctxt(W / 2.0, 26, String(boss["name"]), Color(1.0, 0.75, 0.45), GOTHIC_S)
		_bar(Rect2(W / 2.0 - 114, 44, 228, 6), frac, Color(0.8, 0.2, 0.55))


## Right side, under the corner map: today's three bounties and how far each is, done ones in green.
func _draw_bounties() -> void:
	var rows: Array = bounties.get("rows", [])
	# A vault's run is no place for the field's bounties.
	if rows.is_empty() or world.get("vault", PackedFloat32Array()).size() > 0:
		return
	var top: float = BOUNTY_TOP
	var x: float = W - 3.0 - BOUNTY_W
	var k: float = BOUNTY_FIGHT_ALPHA if fighting else 1.0
	_box(Rect2(x, top, BOUNTY_W, 6 + (rows.size() + 1) * LINE), Color(PANEL, PANEL.a * k), Color(EDGE, EDGE.a * k))
	_txt(Vector2(x + 5, top + 3), "BOUNTIES", Color(1.0, 0.85, 0.35, k))
	for i in rows.size():
		var row: Array = rows[i]
		var done: bool = int(row[1]) >= int(row[2])
		var j: int = int(row[0])
		var what: String = BOUNTY_SHORT[j] if j >= 0 and j < BOUNTY_SHORT.size() else "A BOUNTY"
		var count: String = "DONE" if done else "%d/%d" % [int(row[1]), int(row[2])]
		var y: float = top + 3 + (i + 1) * LINE
		_txt(Vector2(x + 5, y), _fit(what, BOUNTY_W - 46.0), Color(GOOD if done else DIM, k))
		_rtxt(W - 8, y, count, Color(GOOD if done else TEXT, k))


## The cursed chests (rules 6, things to find; `world.chests`: x, y, state, seconds left a chest). Beside a shut one:
## how to wake it. Within reach of a waking one: the curse's countdown, and that she must stay to open it.
func _draw_chest() -> void:
	var c: PackedFloat32Array = world.get("chests", PackedFloat32Array())
	if not bool(hero["alive"]):
		return
	for i in range(0, c.size() - 3, 4):
		var d: float = hero_at.distance_to(Vector2(c[i], c[i + 1]))
		var state: int = int(c[i + 2])
		if state == CHEST_WAKING and d <= CHEST_NEAR_PX:
			var line: String = "THE CURSE  %d S  STAY CLOSE TO OPEN IT" % int(c[i + 3])
			var bw: float = _width(line) + 14.0
			_box(Rect2(roundf(W / 2.0 - bw / 2.0), 52, roundf(bw), 18), PANEL, MARK_RED)
			_ctxt(W / 2.0, 56, line, MARK_RED)
			return
		if state == CHEST_SHUT and d <= CHEST_TOUCH_PX and near_stone < 0:
			var wake: String = "PRESS %s  WAKE THE CURSED CHEST" % _key("interact")
			var ww: float = _width(wake) + 14.0
			_box(Rect2(roundf(W / 2.0 - ww / 2.0), H / 2.0 + 12, roundf(ww), 18))
			_ctxt(W / 2.0, H / 2.0 + 16, wake, TEXT)
			return


## A gathering node within reach (rules 6, gathering; FieldNodes.prompt): what pressing interact does, and her work
## done as a gold bar under it while she holds it; at a fishing spot the bite flashes and the reel's gauge stands
## beside the line.
func _draw_node() -> void:
	if not bool(hero["alive"]) or near_stone >= 0 or FieldGrave.near(FieldGrave.mine(hero, int(world.get("field", -1))), hero_at):
		return
	var skills: PackedInt32Array = hero.get("gather", PackedInt32Array())
	var fishing: int = skills[FieldNodes.KIND_FISH] if skills.size() > FieldNodes.KIND_FISH else 99
	var p: Dictionary = FieldNodes.prompt(world.get("nodes", PackedFloat32Array()), int(world.get("field", 0)), hero_at, _key("interact"), me, fishing,
		LifeNames.fish_gate(int(world.get("field", 0))))
	if p.is_empty():
		return
	var line: String = p["line"]
	var bw: float = _width(line) + 14.0
	var box := Rect2(roundf(W / 2.0 - bw / 2.0), H / 2.0 + 12, roundf(bw), 18)
	_box(box)
	var bite: bool = bool(p.get("bite", false))
	var col: Color = TEXT if float(p["work"]) < 0.0 else FieldNodes.RING
	if bite:
		# The bite: the line flashes so it is seen in a fight.
		col = FieldNodes.BITE_COL if fmod(Time.get_ticks_msec() / 120.0, 2.0) < 1.0 else Color(1, 1, 1)
		draw_rect(box.grow(2.0), Color(FieldNodes.BITE_COL.r, FieldNodes.BITE_COL.g, FieldNodes.BITE_COL.b, 0.5), false, 2.0)
	_ctxt(W / 2.0, H / 2.0 + 16, line, col)
	if p.has("reel"):
		FieldNodes.draw_reel(self, Rect2(box.end.x + 8.0, box.position.y - 40.0, 16.0, 64.0), p["reel"])
	if float(p["work"]) >= 0.0:
		var bar := Rect2(box.position + Vector2(4, box.size.y + 2), Vector2(box.size.x - 8, 3))
		draw_rect(bar, Color(0, 0, 0, 0.75))
		draw_rect(Rect2(bar.position, Vector2(roundf(bar.size.x * clampf(float(p["work"]), 0.0, 1.0)), bar.size.y)), FieldNodes.RING)


## The rite (rules 6, public events; `world.rite`: x, y, state, seconds left, kills, goal). Posted and near: which
## way it lies. Running and within its reach: the kills against the goal and the time left.
func _draw_rite() -> void:
	var r: PackedFloat32Array = world.get("rite", PackedFloat32Array())
	if r.size() < 6 or not bool(hero["alive"]):
		return
	var to: Vector2 = Vector2(r[0], r[1]) - hero_at
	var line: String = ""
	if int(r[2]) == 2 and to.length() <= RITE_NEAR_PX:
		line = "THE RITE  %d / %d  %d S  KILL INSIDE THE CIRCLE" % [int(r[4]), int(r[5]), int(r[3])]
	elif int(r[2]) == 1 and to.length() <= RITE_POINT_PX:
		var dir: String = COMPASS[posmod(roundi(to.angle() / (PI / 4.0)), 8)]
		line = "A RITE WAITS %d YARDS %s: STEP INTO ITS CIRCLE" % [maxi(1, roundi(to.length() / float(GameNames.PX_PER_YARD))), dir]
	if line == "":
		return
	# One row, or two when one would run under the corner map (a far rite to the north-east: 15 Dec playtest).
	var lines: PackedStringArray = _corner_lines(line)
	var bw: float = 0.0
	for l in lines:
		bw = maxf(bw, _width(l) + 14.0)
	# A second row grows it upward, under the tide's clock: below, the gravestone's box stands at the corner map.
	var top: float = 52.0 - (lines.size() - 1) * LINE
	_box(Rect2(roundf(W / 2.0 - bw / 2.0), top, roundf(bw), 4 + lines.size() * LINE), PANEL, Color(0.9, 0.12, 0.16))
	for i in lines.size():
		_ctxt(W / 2.0, top + 4.0 + i * LINE, lines[i], Color(1.0, 0.72, 0.28))


## THE BESET LANTERN's line (FieldLantern.hud_line): which way a set-down lantern lies, or a lit one's flame, wave and
## time; under the rite's line when both show.
## THE DESCENT's line (FieldDescent.hud_line): a field's stair when near; in the vault the floor, the hoard and what
## the phase asks. Under the clock, and under a banner or a notice when one is up.
func _draw_descent() -> void:
	if not bool(hero["alive"]):
		return
	var line: String = FieldDescent.hud_line(world.get("descent", PackedFloat32Array()), hero_at, COMPASS, float(GameNames.PX_PER_YARD))
	if line == "":
		return
	var lines: PackedStringArray = _corner_lines(line)
	var bw: float = 0.0
	for l in lines:
		bw = maxf(bw, _width(l) + 14.0)
	var top: float = maxf(_banner_end_y + 4.0, 34.0)
	if not notice.is_empty():
		top = maxf(top, _notice_box.end.y + 2.0)
	# Under the warden's bar while it is up (they once covered each other).
	if not (world.get("boss", {}) as Dictionary).is_empty():
		top = maxf(top, BOSS_BAR_END_Y + 3.0)
	var box := Rect2(roundf(W / 2.0 - bw / 2.0), top, roundf(bw), 4 + lines.size() * LINE)
	_box(box, PANEL, FieldDescent.COLD)
	for i in lines.size():
		_ctxt(W / 2.0, top + 4.0 + i * LINE, lines[i], FieldDescent.COLD.lightened(0.35))


func _draw_lantern() -> void:
	if not bool(hero["alive"]):
		return
	var line: String = FieldLantern.hud_line(world.get("lantern", PackedFloat32Array()), hero_at, COMPASS, float(GameNames.PX_PER_YARD))
	# Under a banner (Brother Moth's words) the line waits: the two would cover each other.
	var age: float = Time.get_ticks_msec() / 1000.0 - banner_at
	if line == "" or (not banner.is_empty() and age >= 0.0 and age <= _banner_span()):
		return
	var rite_up: bool = not (world.get("rite", PackedFloat32Array()) as PackedFloat32Array).is_empty()
	var lines: PackedStringArray = _corner_lines(line)
	var bw: float = 0.0
	for l in lines:
		bw = maxf(bw, _width(l) + 14.0)
	var top: float = 52.0 - (lines.size() - 1) * LINE + (2.0 * LINE + 8.0 if rite_up else 0.0)
	var box := Rect2(roundf(W / 2.0 - bw / 2.0), top, roundf(bw), 4 + lines.size() * LINE)
	# A notice showing takes these rows (it is read first): the line goes just under it.
	if not notice.is_empty() and _notice_box.intersects(box):
		top = _notice_box.end.y + 2.0
		box.position.y = top
	_box(box, PANEL, FieldLantern.RING_COL)
	for i in lines.size():
		_ctxt(W / 2.0, top + 4.0 + i * LINE, lines[i], FieldLantern.FLAME)


## The vale's lesson while she stands by its stone: a title and three lines, under the world clock (clear of her).
func _draw_vale() -> void:
	if vale_lesson < 0 or not bool(hero["alive"]):
		return
	var lines: PackedStringArray = FieldVale.lines(vale_lesson, _key)
	var title: String = "THE VALE: " + FieldVale.TITLES[vale_lesson]
	var bw: float = _width(title) + 16.0
	for l in lines:
		bw = maxf(bw, _width(l) + 16.0)
	var r := Rect2(roundf(W / 2.0 - bw / 2.0), 26, roundf(bw), 6 + (lines.size() + 1) * LINE)
	_box(r, PANEL, Color(0.62, 0.8, 0.5))
	_ctxt(W / 2.0, r.position.y + 3, title, Color(0.8, 0.95, 0.6))
	for i in lines.size():
		_ctxt(W / 2.0, r.position.y + 3 + (i + 1) * LINE, lines[i], TEXT)


## The omens (rules 6, omens; FieldCurses): top left, the Blood Moon's banner and her curse's countdown, each with a
## bar of the time left; beside a resting curse shrine, what pressing interact does.
func _draw_omens() -> void:
	var rows: Array = FieldCurses.hud_rows(float(world.get("moon", 0.0)), float(world.get("curse_left", 0.0)))
	var y: float = 4.0
	for row: Array in rows:
		# Narrow enough to stay clear of the world clock in the middle.
		var bw: float = minf(maxf(_width(row[0], GOTHIC_S), _width(row[1])) + 14.0, W / 2.0 - 62.0)
		var r := Rect2(4, y, roundf(bw), 36)
		_box(r, Color(0.16, 0.02, 0.03, 0.9), FieldCurses.MOON_RED)
		_txt(Vector2(r.position.x + 7, y + 2), _fit(row[0], r.size.x - 14.0, GOTHIC_S), Color(1.0, 0.35, 0.3), GOTHIC_S)
		_txt(Vector2(r.position.x + 7, y + 20), _fit(row[1], r.size.x - 14.0), Color(1.0, 0.75, 0.65))
		_bar(Rect2(r.position.x + 7, y + 31, r.size.x - 14, 2), float(row[2]), FieldCurses.MOON_RED)
		y += 40.0
	if not bool(hero["alive"]) or float(world.get("curse_left", 0.0)) > 0.0 or near_stone >= 0:
		return
	if FieldCurses.ready_near(world.get("curses", PackedFloat32Array()), hero_at) < 0:
		return
	var line: String = "PRESS %s  TAKE THE CURSE: FOES HUNT YOU 2 MINUTES, FOR BETTER FINDS" % _key("interact")
	var lw: float = _width(line) + 14.0
	_box(Rect2(roundf(W / 2.0 - lw / 2.0), H / 2.0 + 12, roundf(lw), 18), PANEL, FieldCurses.MOON_RED)
	_ctxt(W / 2.0, H / 2.0 + 16, line, Color(1.0, 0.6, 0.55))


## Low health: the screen's edge reddens under LOW_HP of her health, deeper and pulsing as it falls, faster under
## LOW_HP_DIRE, the beat a heart's (a quick double pulse), and her heartbeat is heard with it.
func _draw_low_health() -> void:
	var frac: float = float(hero["health"]) / maxf(float(hero["max_health"]), 1.0)
	if frac >= LOW_HP:
		return
	var depth: float = clampf(1.0 - frac / LOW_HP, 0.0, 1.0)
	var rate: float = 1.6 if frac < LOW_HP_DIRE else 1.0
	var ph: float = fposmod(Time.get_ticks_msec() / 1000.0 * rate, 1.0)
	var beat: float = maxf(exp(-pow((ph - 0.1) * 12.0, 2.0)), 0.7 * exp(-pow((ph - 0.32) * 12.0, 2.0)))
	# Her heart is heard with the first pulse of each beat (the sound holds both of its thumps).
	if _beat_ph > ph or (_beat_ph < 0.06 and ph >= 0.06):
		if ph >= 0.06 and ph < 0.5:
			Sfx.play("heartbeat", -2.0 * (1.0 - depth))
	_beat_ph = ph
	var a: float = (0.22 + 0.33 * depth) * (0.55 + 0.45 * beat)
	var steps: int = 6
	for i in steps:
		var d: float = LOW_EDGE_PX * (1.0 + depth) * float(i + 1) / float(steps)
		var c := Color(LOW_EDGE_COL, a / float(steps) * 1.6)
		draw_rect(Rect2(0, 0, W, d), c)
		draw_rect(Rect2(0, H - d, W, d), c)
		draw_rect(Rect2(0, 0, d, H), c)
		draw_rect(Rect2(W - d, 0, d, H), c)



## Big words across the top of the field for a moment (a boss rises, a boss is slain).
func show_banner(text: String, col: Color, sub: String = "") -> void:
	banner = text
	banner_col = col
	banner_sub = sub
	banner_at = Time.get_ticks_msec() / 1000.0


func _draw_banner() -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	var span: float = _banner_span()
	_banner_end_y = 0.0
	_banner_box = Rect2()
	# Struck down or her fall's words up: those big words take the banner's rows, so a banner not yet begun waits
	# (it opens once she is up), and one already showing holds where it is.
	var held: bool = not banner.is_empty() and _big_words_up(now) and now - banner_at < span
	if held and _banner_drawn_t >= 0.0:
		banner_at += now - _banner_drawn_t
	_banner_drawn_t = now
	if held:
		return
	var age: float = now - banner_at
	if banner.is_empty() or age < 0.0 or age > span:
		return
	var a: float = minf(clampf(age / BANNER_IN_S, 0.0, 1.0), clampf((span - age) / BANNER_OUT_S, 0.0, 1.0))
	# The big face when it fits, else the small one (a long name).
	var style: int = GOTHIC if _width(banner, GOTHIC) + 40.0 <= W - 2.0 * BANNER_CLEAR_PX else GOTHIC_S
	var w: float = _width(banner, style) + 40.0
	# It opens out from the middle as it comes in: a dark band, two thin rules, the words.
	var open: float = lerpf(0.6, 1.0, clampf(age / BANNER_IN_S, 0.0, 1.0))
	var r := Rect2(W / 2.0 - w * open / 2.0, BANNER_Y - 4.0, w * open, 30.0)
	draw_rect(r, Color(0.03, 0.01, 0.02, 0.78 * a))
	draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1.0), Color(banner_col, 0.8 * a))
	draw_rect(Rect2(r.position.x, r.end.y - 1.0, r.size.x, 1.0), Color(banner_col, 0.8 * a))
	_ctxt(W / 2.0, BANNER_Y + (0.0 if style == GOTHIC else 6.0), banner, Color(banner_col, a), style)
	_banner_end_y = r.end.y
	_banner_box = r
	if not banner_sub.is_empty():
		# Who speaks under it (Brother Moth at a lantern), on its own dark strip.
		# A long line breaks at words so it stays clear of the corner map.
		var rows: PackedStringArray = _banner_lines(banner_sub, W - 2.0 * BANNER_CLEAR_PX)
		var sw: float = 0.0
		for row in rows:
			sw = maxf(sw, _width(row) + 14.0)
		draw_rect(Rect2(W / 2.0 - sw / 2.0, r.end.y + 2.0, sw, LINE * rows.size() + 4.0), Color(0.03, 0.01, 0.02, 0.72 * a))
		for k in rows.size():
			_ctxt(W / 2.0, r.end.y + 4.0 + LINE * k, rows[k], Color(0.92, 0.9, 0.82, a))
		_banner_end_y = r.end.y + 6.0 + LINE * rows.size()
		_banner_box = Rect2(W / 2.0 - maxf(sw, r.size.x) / 2.0, r.position.y, maxf(sw, r.size.x), _banner_end_y - r.position.y)


## Are the big words of being struck down, or of her fall, on the screen now?
func _big_words_up(now: float) -> bool:
	if hero.is_empty():
		return false
	var down: bool = int(hero.get("downed", 0)) > 0
	return down or (fallen_at >= 0.0 and FieldScreens.fall_alpha(now - fallen_at) > 0.0)


## How long the banner shows, in s.
func _banner_span() -> float:
	return BANNER_S if banner_sub.is_empty() else BANNER_SUB_S


## `s` broken at spaces into rows no wider than `max_w` on screen (a word longer than that keeps its own row).
func _banner_lines(s: String, max_w: float) -> PackedStringArray:
	var rows := PackedStringArray()
	var row: String = ""
	for word in s.split(" ", false):
		var next: String = word if row.is_empty() else row + " " + word
		if not row.is_empty() and _width(next) > max_w:
			rows.append(row)
			row = word
		else:
			row = next
	if not row.is_empty():
		rows.append(row)
	return rows

