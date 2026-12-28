class_name FieldDescent
extends RefCounted
## THE DESCENT (rules 10; realm/core descent.rs), drawn from `RealmLink.world().descent`: in a field `0, stair x, y`
## (a crypt stair beside the middle waystone, a broken arch over steps going down into a cold light); in the
## descent's vault `1, floor, phase, seconds left, hoard, floors cleared, three blessings, who took one (bits), three
## stones' x, y, the way up's x, y, the floor's level` (the blessing stones and THE WAY UP while a floor rests). And
## its words: each floor's name and what is told of it (one story, floor after floor, down to THE ARCHLICH's cellar),
## the blessings' names, the HUD line. Pure statics: the field's world layer and the HUD call them.

## The DESCENT event (realm/core events.rs rank 33): `hero` hers or -1, `a` the state, `b` the floor, `c` the warden,
## blessing or floors cleared.
const EV_DESCENT: int = 33
const FLOOR: int = 0
const WARDEN: int = 1
const CLEARED: int = 2
const BOON: int = 3
const UP: int = 4
const STAIR: int = 5
const WON: int = 6
const LOST: int = 7
const CANDLE: int = 8
const WITHER: int = 9
## realm/core tables: the phases, how near the stair and the way up take an interact, the floors.
const PH_FIGHT: int = 1
const PH_WARDEN: int = 2
const PH_REST: int = 3
const STAIR_PX: float = 30.0
const WAY_UP_PX: float = 34.0
const BOON_PX: float = 26.0
const FLOORS: int = 10
## The stair's name shows within this (px); the HUD points to it within this.
const LABEL_PX: float = 160.0
const POINT_PX: float = 700.0

const STONE := Color(0.36, 0.34, 0.38)
const STONE_DARK := Color(0.16, 0.15, 0.18)
const COLD := Color(0.45, 0.85, 0.8)
const GOLD := Color(1.0, 0.82, 0.45)
const BOON_COL := Color(0.75, 0.6, 1.0)

## Each floor's name and what is told as she comes down to it: read in order they tell what lies under the realm.
## The way-in screen's line.
const WAY_IN: String = "Ten floors under the realm, each older than the one above. The dead down there do not know the Archlich is their king."

const FLOOR_NAMES: Array = ["THE OSSUARY", "THE FLOODED CRYPT", "THE BELL PIT", "THE CANDLE HALLS", "THE BONE ORGAN",
	"THE SALT DARK", "THE ROOTS OF THE WORLD", "THE UNLIT CHAPEL", "THE REGENT'S VAULT", "THE ARCHLICH'S CELLAR"]
const FLOOR_LINES: Array = [
	"THE ABBEY BURIED ITS DEAD HERE, AND THE DEAD DID NOT STAY BURIED.",
	"THE MARSH CAME IN THROUGH THE WALLS. THE DROWNED STILL KEEP THEIR PEWS.",
	"THE ABBEY'S BELLS FELL DOWN HERE WHEN THE TOWER BROKE. THEY STILL RING.",
	"BROTHER MOTH LIT EVERY CANDLE IN THESE HALLS. NOW HE PUTS THEM OUT.",
	"AN ORGAN OF RIBS. SOMETHING DOWN HERE STILL PLAYS IT.",
	"NO LIGHT HAS COME THIS DEEP SINCE THE WORLD WAS SALT AND STONE.",
	"THE ROOTS OF THE HANGED WOOD DRINK FROM HERE. SO DOES SOMETHING ELSE.",
	"A CHAPEL WHERE NOBODY PRAYS. THE ALTAR IS WARM.",
	"THE BONE REGENT HOARDED THE REALM'S GOLD HERE BEFORE IT HAD A CROWN.",
	"THE ARCHLICH SLEEPS UNDER THE REALM. EVERY LANTERN PUT OUT FEEDS HER DARK.",
]
## The blessings (realm/core tables BOONS, same order): name, what it gives.
const BOONS: Array = [
	["THE MARTYR'S WICK", "+8% CRITICAL STRIKES"],
	["THE LEECH-SAINT'S KISS", "+1.5% OF YOUR DAMAGE HEALED"],
	["THE WIDE CENSER", "+15% AREA"],
	["THE QUICK BELL", "-10% SKILL COOLDOWNS"],
	["THE SLAYER'S OATH", "+25% DAMAGE TO WARDENS AND CHAMPIONS"],
	["THE THORNED HABIT", "+30% THORNS"],
	["THE SLOW HEART", "+0.6% HEALTH A SECOND"],
	["THE BONE CHALICE", "YOUR HEALTH MADE WHOLE"],
]


static func floor_name(f: int) -> String:
	return FLOOR_NAMES[clampi(f - 1, 0, FLOOR_NAMES.size() - 1)]


static func boon_name(b: int) -> String:
	return BOONS[clampi(b, 0, BOONS.size() - 1)][0]


static func boon_gift(b: int) -> String:
	return BOONS[clampi(b, 0, BOONS.size() - 1)][1]


## The banner's words and the line under it for an event ("", "": none); her own blessing is a notice, not a banner.
static func banner(state: int, floor_n: int) -> PackedStringArray:
	match state:
		FLOOR:
			return PackedStringArray(["Floor %d: %s" % [floor_n, UiKit.title_case(floor_name(floor_n))], FLOOR_LINES[clampi(floor_n - 1, 0, FLOOR_LINES.size() - 1)]])
		CLEARED:
			return PackedStringArray(["Floor %d is cleared" % floor_n, "TAKE A BLESSING. CLIMB THE WAY UP WITH THE HOARD, OR STAY AND GO DEEPER."])
		WON:
			return PackedStringArray(["The Descent is conquered", "THE ARCHLICH'S DARK IS BROKEN UNDER THE REALM. THE HOARD IS YOURS."])
		LOST:
			return PackedStringArray(["The dark takes you", "THE DESCENT KEEPS THREE QUARTERS OF THE HOARD."])
		CANDLE:
			return PackedStringArray(["The last candle flares", "YOU RISE. IT WILL NOT LIGHT AGAIN THIS DESCENT."])
		WITHER:
			return PackedStringArray(["The warden withers", "THE DEEP WILL NOT HOLD IT UP FOR EVER. A MINUTE MORE AND IT CRUMBLES."])
	return PackedStringArray(["", ""])


## THE LAST CANDLE's flare: a warm ring that sweeps out to the room it burned clear (CANDLE_PX), and a glow.
const CANDLE_PX: float = 200.0
const CANDLE_SECS: float = 1.4
static func draw_candle(ci: CanvasItem, t0: float, at: Vector2, w: float, glow: FieldGlow) -> void:
	if t0 < 0.0:
		return
	var k: float = (float(Time.get_ticks_msec()) / 1000.0 - t0) / CANDLE_SECS
	if k < 0.0 or k > 1.0:
		return
	var ease_k: float = 1.0 - pow(1.0 - k, 3.0)
	ci.draw_arc(at, CANDLE_PX * ease_k, 0.0, TAU, 64, Color(GOLD, 0.9 * (1.0 - k)), 4.0 * w * (1.0 - k) + w, true)
	ci.draw_arc(at, CANDLE_PX * ease_k * 0.8, 0.0, TAU, 48, Color(1.0, 0.95, 0.8, 0.5 * (1.0 - k)), 2.0 * w, true)
	if glow != null:
		glow.add(at, CANDLE_PX * (0.4 + 0.6 * ease_k), Color(GOLD, 0.8 * (1.0 - k)))


static func sound(state: int) -> String:
	match state:
		FLOOR:
			return "lantern_post"
		CLEARED, WON, CANDLE:
			return "lantern_won"
		LOST:
			return "lantern_lost"
		WITHER:
			return "camp_wake"
		BOON:
			return "bank"
	return ""


## The HUD's line ("" none). In a field: the stair's way when near, or the key on it. In the vault: the floor, the
## hoard and what this phase asks.
static func hud_line(d: PackedFloat32Array, at: Vector2, compass: PackedStringArray, yard_px: float) -> String:
	if d.size() >= 3 and int(d[0]) == 0:
		var to: Vector2 = Vector2(d[1], d[2]) - at
		if to.length() <= STAIR_PX:
			return "THE DESCENT: PRESS F TO GO DOWN (YOU BANK WHAT YOU CARRY)"
		if to.length() <= POINT_PX:
			var dir: String = compass[posmod(roundi(to.angle() / (PI / 4.0)), 8)]
			return "A CRYPT STAIR GOES DOWN %d YARDS %s: THE DESCENT" % [maxi(1, roundi(to.length() / yard_px)), dir]
		return ""
	if d.size() < 19:
		return ""
	var fl: int = int(d[1])
	var left: int = int(d[3])
	var hoard: String = GameNames.commas(int(d[4]))
	match int(d[2]):
		PH_FIGHT:
			return "FLOOR %d  %s  LEVEL %d  HOARD %s  THE WARDEN IN %d:%02d" % [fl, floor_name(fl), int(d[18]), hoard, left / 60, left % 60]
		PH_WARDEN:
			if left > 0:
				return "FLOOR %d  %s  HOARD %s  SLAY THE WARDEN (IT WITHERS IN %d:%02d)" % [fl, floor_name(fl), hoard, left / 60, left % 60]
			return "FLOOR %d  %s  HOARD %s  THE WARDEN WITHERS" % [fl, floor_name(fl), hoard]
		PH_REST:
			var up: float = Vector2(d[16], d[17]).distance_to(at)
			if up <= WAY_UP_PX:
				return "THE WAY UP: PRESS F TO CLIMB OUT WITH %s COIN" % hoard
			return "HOARD %s  DOWN TO FLOOR %d IN %d:%02d  OR CLIMB THE WAY UP (SOUTH)" % [hoard, fl + 1, left / 60, left % 60]
	return ""


## The stair (a field) or the rest's stones and the way up (the vault), in field px (`w` one screen pixel, `wall`
## seconds; `me` her hero id, for the stone she has taken), their light added to `glow` (may be null).
static func draw_world(ci: CanvasItem, d: PackedFloat32Array, view: Rect2, w: float, wall: float, glow: FieldGlow, me: int, at: Vector2) -> void:
	if d.size() >= 3 and int(d[0]) == 0:
		var s := Vector2(d[1], d[2])
		if view.grow(80).has_point(s):
			_stair(ci, s, wall, glow, s.distance_to(at) <= LABEL_PX, w)
		return
	if d.size() < 19 or int(d[2]) != PH_REST:
		return
	var taken: bool = me >= 0 and me < 24 and (int(d[9]) >> me) & 1 == 1
	for k in 3:
		var p := Vector2(d[10 + k * 2], d[11 + k * 2])
		if view.grow(60).has_point(p):
			_stone(ci, p, int(d[6 + k]), wall, taken, glow, w)
	var u := Vector2(d[16], d[17])
	if view.grow(80).has_point(u):
		_way_up(ci, u, wall, glow, w)


## A crypt stair: a dark pit with steps going down into a cold light, a broken arch over it, motes rising.
static func _stair(ci: CanvasItem, s: Vector2, wall: float, glow: FieldGlow, label: bool, w: float) -> void:
	var breathe: float = 0.85 + 0.15 * sin(wall * 1.7)
	ci.draw_rect(Rect2(s + Vector2(-17, -9), Vector2(34, 22)), Color(0, 0, 0, 0.35))
	ci.draw_rect(Rect2(s + Vector2(-15, -8), Vector2(30, 20)), STONE_DARK)
	# The steps: lighter at the top, lost in the dark below, the cold light coming up from the bottom.
	for k in 5:
		var y: float = -6.0 + k * 3.6
		var shade: float = 0.42 - k * 0.07
		ci.draw_rect(Rect2(s + Vector2(-12 + k, y), Vector2(24 - 2 * k, 2)), Color(shade, shade * 0.95, shade * 1.05))
	ci.draw_rect(Rect2(s + Vector2(-7, 9), Vector2(14, 3)), Color(COLD, 0.35 * breathe))
	# The arch: two broken pillars and a cracked lintel with a skull's mark.
	ci.draw_rect(Rect2(s + Vector2(-17, -26), Vector2(5, 20)), STONE)
	ci.draw_rect(Rect2(s + Vector2(12, -22), Vector2(5, 16)), STONE)
	ci.draw_rect(Rect2(s + Vector2(-18, -30), Vector2(27, 5)), STONE.lightened(0.1))
	ci.draw_rect(Rect2(s + Vector2(-17, -26), Vector2(1, 20)), STONE.lightened(0.25))
	ci.draw_circle(s + Vector2(-4, -28), 1.6, STONE_DARK)
	# Motes of the cold light rising out of it.
	for k in 4:
		var t: float = fmod(wall * 0.35 + k * 0.25, 1.0)
		var p := s + Vector2(sin(wall * 1.1 + k * 1.9) * 6.0, 6.0 - 34.0 * t)
		ci.draw_rect(Rect2(p.round(), Vector2(1, 1)), Color(COLD, (1.0 - t) * 0.8))
	if glow != null:
		glow.add(s + Vector2(0, 4), 46.0 * breathe, Color(COLD, 0.45))
	if label:
		_label(ci, s + Vector2(0, -34), "THE DESCENT", COLD, w)


## A blessing stone: a standing stone with a sigil that glows in the blessing's colour; its name over it. Dim once she
## has taken one this rest.
static func _stone(ci: CanvasItem, p: Vector2, boon: int, wall: float, taken: bool, glow: FieldGlow, w: float) -> void:
	var a: float = 0.35 if taken else 1.0
	var pulse: float = 0.75 + 0.25 * sin(wall * 2.3 + boon)
	ci.draw_rect(Rect2(p + Vector2(-8, 1), Vector2(16, 4)), Color(0, 0, 0, 0.35))
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-6, 2), p + Vector2(-5, -18), p + Vector2(0, -22), p + Vector2(5, -18), p + Vector2(6, 2)]), Color(STONE, a))
	var sig := p + Vector2(0, -11)
	var col := Color(BOON_COL.lerp(GOLD, float(boon % 4) / 4.0), a * pulse)
	ci.draw_line(sig + Vector2(0, -5), sig + Vector2(0, 5), col, 1.0)
	ci.draw_line(sig + Vector2(-3, -2), sig + Vector2(3, -2), col, 1.0)
	ci.draw_arc(sig + Vector2(0, 2), 2.5, 0.0, TAU, 10, col, 1.0)
	ci.draw_arc(p, BOON_PX, 0.0, TAU, 32, Color(col, 0.35 * a), 1.0)
	if glow != null and not taken:
		glow.add(sig, 26.0 * pulse, Color(col, 0.4))
	_label(ci, p + Vector2(0, -26), boon_name(boon), Color(col, a), w)


## THE WAY UP: worn steps climbing to a doorway of daylight.
static func _way_up(ci: CanvasItem, u: Vector2, wall: float, glow: FieldGlow, w: float) -> void:
	var b: float = 0.8 + 0.2 * sin(wall * 1.2)
	ci.draw_rect(Rect2(u + Vector2(-14, -22), Vector2(28, 30)), STONE_DARK)
	ci.draw_rect(Rect2(u + Vector2(-9, -20), Vector2(18, 16)), Color(GOLD, 0.55 * b))
	for k in 4:
		var shade: float = 0.3 + k * 0.08
		ci.draw_rect(Rect2(u + Vector2(-12 + k, 6 - k * 3.0), Vector2(24 - 2 * k, 2)), Color(shade, shade, shade * 0.95))
	ci.draw_arc(u, WAY_UP_PX, 0.0, TAU, 32, Color(GOLD, 0.4), 1.0)
	if glow != null:
		glow.add(u + Vector2(0, -12), 60.0 * b, Color(1.0, 0.85, 0.55, 0.5))
	_label(ci, u + Vector2(0, -28), "THE WAY UP", GOLD, w)


static func _label(ci: CanvasItem, p: Vector2, text: String, col: Color, w: float) -> void:
	var font: Font = UiKit.font()
	var fs: int = 16
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var s: float = minf(w, 0.5)
	ci.draw_set_transform(p, 0.0, Vector2(s, s))
	ci.draw_rect(Rect2(-tw / 2.0 - 3.0, -fs + 2.0, tw + 6.0, fs + 2.0), Color(0.03, 0.02, 0.04, 0.75))
	ci.draw_string(font, Vector2(-tw / 2.0, 0).round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
