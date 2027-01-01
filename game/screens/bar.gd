class_name Bar
extends Control
## A bar of health or oil with its number written on it. It flashes when it is a quarter full or less and says why it matters.

var value := 0
var full := 1
var colour := "blood"
var label := ""
var low := false
var _t := 0.0

func _init(v: int, of: int, tone: String, what: String, words: String = "") -> void:
	value = v
	full = of
	colour = tone
	label = what
	low = words != "" and v > 0 and v <= of / 4.0
	custom_minimum_size = Vector2(UI.rem(7), UI.rem(1.7))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if words != "":
		UI.tip(self, words)
	set_process(low)

func _process(dt: float) -> void:
	_t += dt
	queue_redraw()

func _draw() -> void:
	var edge: Color = UI.EDGE
	if low:
		edge = UI.BLOOD.lerp(Color.WHITE, 0.5 - 0.5 * cos(_t * PI))
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	var part := clampf(float(value) / maxi(1, full), 0.0, 1.0)
	draw_rect(Rect2(Vector2(2, 2), Vector2((size.x - 4) * part, size.y - 4)), UI.tone(colour).darkened(0.28))
	draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), edge, false, 2.0)
	var font := UI.font("bold")
	var font_size := UI.rem(1.02)
	var words := "%s %d/%d" % [label, value, full]
	var at := Vector2(0, (size.y - font.get_height(font_size)) / 2 + font.get_ascent(font_size))
	draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, 5, Color.BLACK)
	draw_string(font, at, words, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, UI.PAPER)
