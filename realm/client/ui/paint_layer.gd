class_name PaintLayer
extends Node2D
## One sheet of a layered picture (the village's ground, its standing things, its night, its glows; the title's sky,
## scene and river): it redraws every frame by calling its painter with itself, so each sheet can carry its own
## material. Drawing on a canvas item is only legal inside that item's own draw, so a painter draws on the sheet it
## is handed, never on the screen that owns it.

var painter: Callable = Callable()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if painter.is_valid():
		painter.call(self)
