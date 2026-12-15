class_name CreditsPanel
extends PanelBase
## Credits and licences, from the title screen: who made what, the engine's licence and its third-party parts (read
## from Godot itself, so they always match the engine that runs), the Rust parts in the native module, and each
## font's licence in full (ui/fonts/*.txt, packed with the game). The wheel, the arrows or Page Up / Page Down scroll.

const ROW_H: float = 15.0
const BODY_SIZE: int = 11
const HEAD_SIZE: int = 14
## The Rust crates built into librealm_godot.so (`cargo tree -e normal` in realm/godot), with their licences.
const RUST_PARTS: Array = [
	["godot-rust (godot, godot-core, godot-ffi, godot-cell, godot-macros)", "MPL-2.0", "https://github.com/godot-rust/gdext"],
	["glam", "MIT OR Apache-2.0", "https://github.com/bitshifter/glam-rs"],
	["libc", "MIT OR Apache-2.0", "https://github.com/rust-lang/libc"],
	["proc-macro2, quote", "MIT OR Apache-2.0", "https://github.com/dtolnay"],
	["unicode-ident", "(MIT OR Apache-2.0) AND Unicode-3.0", "https://github.com/dtolnay/unicode-ident"],
	["venial", "MIT", "https://github.com/PoignardAzur/venial"],
]
## The two sample libraries the soundtrack is played from (audio/music/LICENCES.md lists every track).
const MUSIC_PARTS: Array = [
	["VSCO 2 Community Edition, Versilian Studios (recorded by Sam Gossner and Simon Dalzell): violin, bass viol, cellos, violas", "CC0 1.0", "https://github.com/sgossner/VSCO-2-CE"],
	["Versilian Community Sample Library, Versilian Studios: bowed and plucked psaltery, folk harp, harpsichords, recorders, organ, drums", "CC0 1.0", "https://github.com/sgossner/VCSL"],
]
## The fonts and their licence files under res://ui/fonts/.
const FONTS: Array = [
	["JERSEY 10, 15, 20, 25", "OFL-Jersey10.txt"],
	["JACQUARD 12, 24", "OFL-Jacquard24.txt"],
	["IM FELL DW PICA", "OFL-IMFellDWPica.txt"],
	["DEJAVU SERIF", "LICENSE-DejaVu.txt"],
]

## [text, is_heading] per wrapped line, made once on opening.
var lines: Array = []
var _rows: int = 1


func opened() -> void:
	title = "CREDITS AND LICENCES"
	frame_rect = Rect2(70, 12, 820, 516)
	lines = build_lines(frame_rect.size.x - 60.0)


## Every line of the panel, wrapped to `width` px.
static func build_lines(width: float) -> Array:
	var out: Array = []
	var per: int = maxi(int(width / maxf(UiKit.text_width("abcdefghijklmnopqrstuvwxyz", BODY_SIZE) / 26.0, 1.0)), 20)
	_head(out, "HORDE & HEARTH")
	_body(out, "A game by Proximo0. Game design, code, pictures, music and sounds were made for this game. The sound effects come from our own sound tool; the music was written for the game and is played from recordings of real instruments.", per)
	_gap(out)
	_head(out, "THE INSTRUMENTS IN THE MUSIC")
	for m in MUSIC_PARTS:
		_body(out, "%s: %s, %s" % [m[0], m[1], m[2]], per)
	_body(out, "Both libraries are given to the public domain (CC0 1.0), so no credit is owed; we thank the players and the people who recorded them all the same. The ground of THE TOWER's music is the first phrase of the Dies irae, a chant of the 13th century.", per)
	_gap(out)
	_head(out, "THE SOUND EFFECTS")
	_body(out, "Made by our own tools. The monsters' arrows, axes, bombs, wisps, fire and acid, the critical blow and the level up were shaped with bfxr2 by Stephen Lavelle (MIT, https://github.com/increpare/bfxr2), driven through bfxr2-mcp by the Bfxr2 MCP contributors (MIT, https://github.com/avi892nash/bfxr2-mcp). The sounds are ours; we thank them for the synth.", per)
	_gap(out)
	_head(out, "MADE WITH THE GODOT ENGINE")
	var v: Dictionary = Engine.get_version_info()
	_body(out, "Godot Engine %s (https://godotengine.org). Its licence:" % String(v.get("string", "")), per)
	_body(out, Engine.get_license_text(), per)
	_gap(out)
	_head(out, "PARTS OF THE GODOT ENGINE")
	for c in Engine.get_copyright_info():
		var d: Dictionary = c
		for part in d.get("parts", []):
			var p: Dictionary = part
			var who: PackedStringArray = PackedStringArray(p.get("copyright", []))
			_body(out, "%s: %s. %s" % [String(d.get("name", "")), String(p.get("license", "")), "; ".join(who)], per)
	_gap(out)
	_head(out, "THE RUST PARTS OF THE GAME'S MODULE")
	for r in RUST_PARTS:
		_body(out, "%s: %s, %s" % [r[0], r[1], r[2]], per)
	_body(out, "godot-rust is used unchanged; its source is at the address above, under the Mozilla Public License 2.0.", per)
	_gap(out)
	_head(out, "FONTS")
	for f in FONTS:
		_head(out, String(f[0]))
		var fa := FileAccess.open("res://ui/fonts/" + String(f[1]), FileAccess.READ)
		_body(out, fa.get_as_text() if fa != null else "(licence file missing)", per)
		_gap(out)
	_head(out, "FULL TEXTS OF THE ENGINE PARTS' LICENCES")
	var info: Dictionary = Engine.get_license_info()
	for k in info.keys():
		_head(out, String(k))
		_body(out, String(info[k]), per)
		_gap(out)
	return out


static func _head(out: Array, s: String) -> void:
	out.append([s.to_upper(), true])


static func _gap(out: Array) -> void:
	out.append(["", false])


## Wraps `s` at `per` characters a line, keeping its own line breaks.
static func _body(out: Array, s: String, per: int) -> void:
	for para in s.replace("\r", "").split("\n"):
		var line: String = ""
		for word in para.split(" "):
			if line.length() + word.length() + 1 > per and not line.is_empty():
				out.append([line, false])
				line = ""
			line = word if line.is_empty() else line + " " + word
			while line.length() > per:
				out.append([line.substr(0, per), false])
				line = line.substr(per)
		out.append([line, false])


func paint_body(inner: Rect2) -> void:
	_rows = maxi(int((inner.size.y - 20.0) / ROW_H), 1)
	var first: int = scroll_of("lines")
	for i in _rows:
		var k: int = first + i
		if k >= lines.size():
			break
		var ln: Array = lines[k]
		var head: bool = bool(ln[1])
		UiKit.text(self, inner.position + Vector2(8, i * ROW_H), String(ln[0]), HEAD_SIZE if head else BODY_SIZE, UiKit.GOLD if head else UiKit.BONE_DIM)
	UiKit.text(self, Vector2(inner.end.x - 8, inner.end.y - 14), "%d / %d  (WHEEL, ARROWS, PAGE UP / DOWN)" % [mini(first + _rows, lines.size()), lines.size()], 10, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_RIGHT)


func wheel_body(dir: int) -> void:
	scroll_by("lines", dir * 3, lines.size(), _rows)


func key_body(e: InputEventKey) -> bool:
	match e.keycode:
		KEY_DOWN:
			scroll_by("lines", 1, lines.size(), _rows)
		KEY_UP:
			scroll_by("lines", -1, lines.size(), _rows)
		KEY_PAGEDOWN:
			scroll_by("lines", _rows, lines.size(), _rows)
		KEY_PAGEUP:
			scroll_by("lines", -_rows, lines.size(), _rows)
		_:
			return false
	return true
