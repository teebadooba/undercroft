class_name Fx
extends Control
## Numbers and words that fly up from what they happened to, and the red glow of being hurt. They sit over the page, so drawing the page again does not cut them short.

var glow := 0.0: set = _set_glow
var flown := 0

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _set_glow(v: float) -> void:
	glow = v
	queue_redraw()

func hurt(fast: float) -> void:
	glow = 0.75
	create_tween().tween_property(self, "glow", 0.0, 0.45 / fast)

func _draw() -> void:
	if glow <= 0.0:
		return
	var deep := UI.rem(8.0)
	var steps := 28
	for i in steps:
		var part := 1.0 - float(i) / steps
		var inset := deep * i / steps
		draw_rect(Rect2(Vector2(inset, inset), size - Vector2(inset, inset) * 2), Color(UI.BLOOD, glow * part * part * 0.5), false, deep / steps + 1.0)

## Sends `text` up from `from`, a rectangle of the window. `key` names what it is about, so several for the same thing stack. `mine` is for the player's own card.
func fly(key: String, from: Rect2, text: String, tone: String, large: bool, mine: bool, fast: float) -> void:
	var level := 0
	for c: Node in get_children():
		if c.get_meta("on", "") == key:
			level += 1
	var l := Label.new()
	l.text = text
	l.set_meta("on", key)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", UI.font("bold"))
	l.add_theme_font_size_override("font_size", UI.rem(2.8 if large else 1.9))
	l.add_theme_color_override("font_color", UI.tone(tone))
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", UI.rem(0.5))
	add_child(l)
	var box := l.get_combined_minimum_size()
	l.size = box
	l.pivot_offset = box / 2
	var at := Vector2(from.position.x + 12, from.position.y - box.y * 0.8) if mine else Vector2(from.position.x + from.size.x / 2 - box.x / 2, from.position.y + from.size.y * 0.28)
	at.y -= level * box.y * 0.8
	l.position = at + Vector2(0, 14)
	l.scale = Vector2(0.6, 0.6)
	l.modulate.a = 0.0
	flown += 1
	var long := 1.15 / fast
	var t := l.create_tween()
	t.set_parallel(true)
	t.tween_property(l, "position:y", at.y, long * 0.12)
	t.tween_property(l, "scale", Vector2(1.15, 1.15), long * 0.12)
	t.tween_property(l, "modulate:a", 1.0, long * 0.12)
	t.chain().tween_property(l, "position:y", at.y - 6, long * 0.58)
	t.parallel().tween_property(l, "scale", Vector2.ONE, long * 0.58)
	t.chain().tween_property(l, "position:y", at.y - 34, long * 0.3)
	t.parallel().tween_property(l, "modulate:a", 0.0, long * 0.3)
	t.chain().tween_callback(l.queue_free)
