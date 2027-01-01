class_name PixelSprite
extends Control
## One picture, about `tall` rem high, at a whole number of screen pixels for each picture pixel.

var tex: Texture2D
var tall := 1.0
## Where the picture sits from its usual place, in units, and how bright. The fight moves these to show a hit or a lunge.
var nudge := Vector2.ZERO: set = _set_nudge
var glow := 1.0: set = _set_glow
var tilt := 0.0

func _init(id: String, how_tall: float) -> void:
	tex = UI.picture(id)
	tall = how_tall
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fit()

func _enter_tree() -> void:
	get_viewport().size_changed.connect(_fit)

func _exit_tree() -> void:
	get_viewport().size_changed.disconnect(_fit)

func _fit() -> void:
	var n := tex.get_width()
	var k := maxi(1, roundi(tall * UI.REM * UI.scale / n))
	custom_minimum_size = Vector2(n * k, n * k) / UI.scale
	queue_redraw()

func _set_nudge(v: Vector2) -> void:
	nudge = v
	queue_redraw()

func _set_glow(v: float) -> void:
	glow = v
	queue_redraw()

func _draw() -> void:
	var at := (size - custom_minimum_size) / 2 + nudge
	if tilt != 0.0:
		draw_set_transform(size / 2, deg_to_rad(tilt), Vector2.ONE)
		at -= size / 2
	draw_texture_rect(tex, Rect2(at, custom_minimum_size), false, Color(glow, glow, glow))
