class_name TownEmotes
extends RefCounted
## Emotes in town: a hero types /wave, /bow, /cheer, /dance, /laugh, /kneel, /salute or /weep in the town's say box.
## The line goes to the room as said (the gateway passes it unchanged), so every client in the room sees the emote
## with no new message: the line shows as "* MIRA WAVES" and the hero moves for a few seconds.

## name: [what the line says, seconds it lasts].
const EMOTES: Dictionary = {
	"wave": ["WAVES", 3.0],
	"bow": ["BOWS", 2.5],
	"cheer": ["CHEERS", 3.0],
	"dance": ["DANCES", 8.0],
	"laugh": ["LAUGHS", 3.0],
	"kneel": ["KNEELS", 8.0],
	"salute": ["SALUTES", 2.5],
	"weep": ["WEEPS", 5.0],
}
## The emotes in the core's order (its emote numbers 1 to 8, `realm_core::EMOTES`), which is also the order of a
## hero's emote strips in the hero shader.
const NAMES: Array[String] = ["wave", "bow", "cheer", "dance", "laugh", "kneel", "salute", "weep"]
## The hint under the say box.
const HINT: String = "/wave /bow /cheer /dance /kneel ..."


## The emote a line asks for ("" when it is not one): "/wave", " /WAVE " and "/wave!" all wave.
static func parse(text: String) -> String:
	var t: String = text.strip_edges().to_lower()
	if not t.begins_with("/"):
		return ""
	t = t.substr(1).rstrip("!.")
	return t if EMOTES.has(t) else ""


## The line the room reads: "* MIRA WAVES".
static func line(hero: String, emote: String) -> String:
	return "* %s %s" % [hero.to_upper(), String(EMOTES[emote][0])] if EMOTES.has(emote) else ""


static func seconds(emote: String) -> float:
	return float(EMOTES[emote][1]) if EMOTES.has(emote) else 0.0


## The emotes whose strips loop; the others play once over their time and hold the last frame (realm_core::emote).
const LOOPS: Array[String] = ["wave", "cheer", "dance", "laugh", "weep"]
## Frames a second an emote strip steps at (the core's EMOTE_FPS).
const FPS: float = 12.0


## The frame of an emote's strip of `n` frames `t` seconds in, as the core counts it in the field.
static func frame(emote: String, t: float, n: int) -> int:
	var m: int = maxi(n, 1)
	var step: int = int(maxf(t, 0.0) * FPS)
	if LOOPS.has(emote):
		return step % m
	return mini(mini(int(maxf(t, 0.0) / maxf(seconds(emote), 0.01) * float(m)), step), m - 1)


## How a hero's picture moves `t` seconds into an emote (when she has no strip for it): [lift px (up is +), height scale, mirrored].
static func pose(emote: String, t: float) -> Array:
	match emote:
		"dance":
			return [absf(sin(t * 9.0)) * 5.0, 1.0 - 0.06 * absf(cos(t * 9.0)), int(t * 2.0) % 2 == 1]
		"cheer":
			return [absf(sin(t * 7.0)) * 7.0 if t < 1.6 else 0.0, 1.0, false]
		"bow":
			return [0.0, 0.84 if t > 0.2 and t < 1.8 else 1.0, false]
		"kneel":
			return [-2.0, 0.74, false]
		"laugh":
			return [absf(sin(t * 16.0)) * 2.0, 1.0, false]
		"weep":
			return [0.0, 0.94 + 0.02 * sin(t * 3.0), false]
		"wave":
			return [absf(sin(t * 6.0)) * 1.5, 1.0, false]
	return [0.0, 1.0, false]
