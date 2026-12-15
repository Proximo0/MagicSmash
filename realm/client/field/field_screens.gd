class_name FieldScreens
extends RefCounted
## The field's two whole-screen moments, drawn by FieldHud in its 480 x 270 canvas: the way in (before her hero
## arrives: the field's name, a line of its lore and a tip, over a dark veil with a pulsing sigil) and the fall (her
## own FALLEN event: what she left at her gravestone, where it stands and for how long, and where she wakes, for
## FALL_SHOW_S, fading out).

const W: float = 480.0
const H: float = 270.0
const FALL_SHOW_S: float = 8.0
const FALL_FADE_S: float = 1.0
const VEIL: Color = Color(0.03, 0.02, 0.04, 0.94)
const BLOOD: Color = Color(0.85, 0.16, 0.14)
const GOLD: Color = Color(1.0, 0.78, 0.35)
const BONE: Color = Color(0.92, 0.9, 0.82)
const DIM: Color = Color(0.6, 0.58, 0.62)
## One line of lore a field (0 THE FOOL'S ROAD .. 5 THE WORLD'S EDGE).
const LORE: Array[String] = [
	"THE ROAD WAS PAVED BY THE FIRST WHO LEFT. NONE OF THEM CAME BACK FOR THE STONES.",
	"EVERY TREE IN THE WOOD BEARS ONE FRUIT. THE CROWS KNOW EACH ONE BY NAME.",
	"THE MOON DROWNED HERE ONCE. ON STILL NIGHTS YOU CAN SEE IT BREATHING UNDER THE WATER.",
	"THE HERMIT CLIMBED TO BE ALONE. THE PEAKS MADE SURE HE NEVER WAS.",
	"THE TOWER WAS STRUCK FOR A LIE IT TOLD. IT IS STILL TELLING IT.",
	"PAST THE EDGE THE WORLD IS NOT DARK. IT IS UNFINISHED."]
const TIPS: Array[String] = [
	"HOLD %s AT A WAYSTONE TO BANK YOUR HAUL. IF YOU FALL, ALL YOU CARRY STAYS AT YOUR GRAVESTONE.",
	"A RING OF CANDLES IS A RITE: STEP IN AND KILL INSIDE IT FOR A CHEST.",
	"PRESS AND HOLD %s BY AN EMBER VEIN, A SEAM OR NIGHTSHADE TO GATHER IT. AT A POND: CAST, WAIT FOR THE BITE, STRIKE.",
	"A SLEEPING CAMP WAKES WHEN YOU COME NEAR. ITS CAPTAIN PAYS A CHEST.",
	"PRESS %s FOR THE FIELD MAP.",
	"AN ALLY CAN RAISE YOU WHILE YOU ARE STRUCK DOWN. STAND BY THEM TO RAISE THEM."]


## The tip shown at `secs` (one every 6 s), with the keys filled in.
static func tip(secs: float, interact: String, map_key: String) -> String:
	var i: int = int(secs / 6.0) % TIPS.size()
	var t: String = TIPS[i]
	if not t.contains("%s"):
		return t
	return t % (map_key if i == 4 else interact)


## `s` in lines of at most `n` characters, broken at spaces.
static func wrap(s: String, n: int) -> PackedStringArray:
	var out := PackedStringArray()
	var line: String = ""
	for word in s.split(" "):
		if not line.is_empty() and line.length() + 1 + word.length() > n:
			out.append(line)
			line = word
		else:
			line = word if line.is_empty() else line + " " + word
	if not line.is_empty():
		out.append(line)
	return out


## The fall's lines (rules 7): the title, what she dropped (`coin` and `xp` she had not banked, and her bag), where
## her gravestone stands and how long she has (`grave`: FieldGrave.fall_lines, none when no stone was raised), and
## where she wakes.
static func fall_lines(coin: int, xp: int, banked_at: int, grave: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	var out := PackedStringArray(["You have fallen", "YOU DROPPED %s" % FieldGrave.holds(coin, xp)])
	out.append_array(grave)
	out.append("YOU WAKE AT YOUR WAYSTONE" if banked_at >= 0 and banked_at < 7 else "YOU WAKE AT THE GATE")
	return out


## The fall's opacity `secs` after it (1 until the fade, then down to 0).
static func fall_alpha(secs: float) -> float:
	if secs < 0.0 or secs >= FALL_SHOW_S:
		return 0.0
	return clampf((FALL_SHOW_S - secs) / FALL_FADE_S, 0.0, 1.0)


## A compass rose turning slowly at `c`: four long points, four short, the way into the field (14 Dec 2026: was a
## seven-pointed sigil; Curtis wants nothing occult).
static func sigil(ci: CanvasItem, c: Vector2, r: float, t: float, col: Color) -> void:
	for k in 8:
		var a: float = t * 0.25 + TAU * float(k) / 8.0 - PI / 2.0
		var long: float = r if k % 2 == 0 else r * 0.55
		var tip: Vector2 = c + Vector2(cos(a), sin(a)) * long
		var side: Vector2 = Vector2(cos(a + PI / 2.0), sin(a + PI / 2.0)) * r * 0.14
		ci.draw_polyline(PackedVector2Array([c + side, tip, c - side]), col, 1.0)
	ci.draw_arc(c, r + 3.0, 0.0, TAU, 48, Color(col.r, col.g, col.b, col.a * 0.6), 1.0)
