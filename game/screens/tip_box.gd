class_name TipBox
extends Control
## The words that appear when something is pointed at. It draws its own text so its size is known at once.

var words := ""

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	z_index = 30

## Shows `text` beside `target` (a rectangle of the window, in units), inside `window`.
func show_for(text: String, target: Rect2, window: Vector2) -> void:
	var font := UI.font("body")
	var font_size := UI.rem(1.0)
	var pad := Vector2(UI.rem(0.7), UI.rem(0.5))
	var most := UI.rem(24.0) - pad.x * 2
	var natural := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var w := minf(natural.x, most)
	var body := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, font_size)
	words = text
	size = Vector2(ceilf(w), ceilf(body.y)) + pad * 2 + Vector2(4, 4)
	var below := target.end.y + 8 + size.y < window.y
	position = Vector2(clampf(target.position.x + target.size.x / 2 - size.x / 2, 8, maxf(8, window.x - size.x - 8)),
		target.end.y + 8 if below else maxf(8, target.position.y - size.y - 8))
	visible = true
	queue_redraw()

func _draw() -> void:
	var box := UI.flat(Color("05080b"), UI.LAMP, 2, 0.5, 0, 0)
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	var font := UI.font("body")
	var font_size := UI.rem(1.0)
	var pad := Vector2(UI.rem(0.7), UI.rem(0.5)) + Vector2(2, 2)
	draw_multiline_string(font, pad + Vector2(0, font.get_ascent(font_size)), words, HORIZONTAL_ALIGNMENT_LEFT, size.x - pad.x * 2, font_size, -1, UI.PAPER)
