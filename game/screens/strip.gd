class_name Strip
extends Control
## A strip of undercroft with the given pictures standing in it. Each entry of `cast` is [picture, tiles from the left, tiles from the top (1.4 if left out)].

const WIDE := 11

var cast: Array
var bright := false

func _init(who: Array, is_bright: bool) -> void:
	cast = who
	bright = is_bright
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit()

func _enter_tree() -> void:
	get_viewport().size_changed.connect(_fit)

func _exit_tree() -> void:
	get_viewport().size_changed.disconnect(_fit)

## Screen pixels for each picture pixel: as many as keep the strip within half the window's width and a quarter of its height.
func _k() -> int:
	var window := Vector2(1280, 720) * UI.scale
	if is_inside_tree():
		window = get_viewport_rect().size * UI.scale
	return maxi(2, floori(minf(window.x * 0.5 / (WIDE * 16), window.y * 0.26 / 48)))

func _fit() -> void:
	custom_minimum_size = Vector2(WIDE * 16, 48) * _k() / UI.scale + Vector2(4, 4)
	queue_redraw()

func _draw() -> void:
	var u := _k() / UI.scale
	var at := Vector2(2, 2)
	var wall := UI.picture("wall")
	for x in WIDE:
		draw_texture_rect(wall, Rect2(at + Vector2(x * 16, 0) * u, Vector2(16, 16) * u), false)
		draw_texture_rect(wall, Rect2(at + Vector2(x * 16, 16) * u, Vector2(16, 16) * u), false)
		UI.draw_stones(self, at, u, x * 16, 32)
	draw_rect(Rect2(at, Vector2(WIDE * 16, 48) * u), Color("0a0d1355") if bright else Color("0a0d13b0"))
	for entry: Array in cast:
		var tex := UI.picture(entry[0])
		var y: float = entry[2] if entry.size() > 2 else 1.4
		draw_texture_rect(tex, Rect2(at + Vector2(roundi(entry[1] * 16), roundi(y * 16)) * u, Vector2(tex.get_size()) * u), false)
	draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), UI.EDGE, false, 2.0)
