class_name FieldGlow
extends Node2D
## Light over the field: one soft dot for each glowing thing (a bolt's head, a rune charging, an eruption, a
## hero's arrow). FieldFx (the instance over the figures) lists the dots while it draws and asks this node, its
## child, to draw after it, so they show in the same frame. They are added to what is under them, never laid over
## it: where lights meet they grow brighter, and a crowd under them stays readable.

## Floats a dot: x, y, radius (field px), red, green, blue, strength.
const DOT: int = 7
## Dots a frame at most; more are dropped (a screen of a hundred bolts is already white).
const MAX_DOTS: int = 600
## The dot's texture: this many texels a side, bright in the middle, nothing at the rim.
const TEX: int = 32

static var _dot: ImageTexture
## The night's lit pools (28 Dec 2026): every light this big or bigger, from every FieldGlow, is also listed here
## (x, y, radius, strength) for FieldAir, which opens the dark round them and takes the list each frame.
const LIT_MIN_PX: float = 14.0
const LIT_MAX: int = 96
static var lit: PackedFloat32Array = PackedFloat32Array()

var dots: PackedFloat32Array = PackedFloat32Array()
## Dots drawn in the last frame (the tests and the debug line read it).
var drawn: int = 0


func _init() -> void:
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


## A round falloff, white, its alpha the square of the way in from the rim.
static func dot_texture() -> ImageTexture:
	if _dot != null:
		return _dot
	var img := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
	var mid: float = (TEX - 1) / 2.0
	for y in TEX:
		for x in TEX:
			var d: float = Vector2(x - mid, y - mid).length() / mid
			var a: float = clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a))
	_dot = ImageTexture.create_from_image(img)
	return _dot


func add(p: Vector2, radius: float, col: Color) -> void:
	if dots.size() >= MAX_DOTS * DOT or radius <= 0.0 or col.a <= 0.0:
		return
	dots.append_array(PackedFloat32Array([p.x, p.y, radius, col.r, col.g, col.b, col.a]))
	if radius >= LIT_MIN_PX and lit.size() < LIT_MAX * 4:
		lit.append_array(PackedFloat32Array([p.x, p.y, radius, col.a]))


func _draw() -> void:
	var tex: ImageTexture = dot_texture()
	drawn = dots.size() / DOT
	for i in drawn:
		var o: int = i * DOT
		var r: float = dots[o + 2]
		draw_texture_rect(tex, Rect2(dots[o] - r, dots[o + 1] - r, r * 2.0, r * 2.0), false, Color(dots[o + 3], dots[o + 4], dots[o + 5], dots[o + 6]))
	dots.clear()
