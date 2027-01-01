class_name Log
extends PanelContainer
## A list of what happened, newest at the bottom, with the last three lines brighter.

const TONES := {"blood": Color("ffaaa2"), "lamp": Color("ffe0a0")}

static func write(list: Array, text: String, tone: String = "") -> void:
	if text != "":
		list.append({"text": text, "tone": tone})
	if list.size() > 80:
		list.pop_front()

func _init(list: Array, label: String) -> void:
	add_theme_stylebox_override("panel", UI.flat(Color("080d12"), UI.EDGE, 2, 0.6, 0.7, 0.5))
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size.y = UI.rem(4.0)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var lines := UI.stack(0.2, [UI.b(label)])
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in list.size():
		var l: Dictionary = list[i]
		var fresh := i >= list.size() - 3
		if l.tone == "turn":
			var t := UI.b(l.text, "steel")
			lines.add_child(t)
			continue
		var words := UI.p(l.text, "paper" if fresh else "faint")
		if TONES.has(l.tone):
			words.add_theme_color_override("font_color", TONES[l.tone])
		var line := PanelContainer.new()
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0, 0, 0, 0)
		s.border_color = UI.tone(l.tone) if l.tone in ["blood", "moss", "lamp", "steel"] else UI.EDGE
		s.border_width_left = 3
		s.content_margin_left = UI.rem(0.5) + 3
		line.add_theme_stylebox_override("panel", s)
		line.add_child(words)
		lines.add_child(line)
	scroll.add_child(lines)
	add_child(scroll)
	After.frames(self, 2, func() -> void: scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value))
