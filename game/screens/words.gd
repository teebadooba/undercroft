class_name Words
extends Control
## A paragraph whose words can differ in weight and colour, with key caps among them. It wraps to the width it is given, and knows its height at once.

var centred := false
var _tokens: Array = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

## Adds words. `cap` draws them as a key cap. A "\n" in the text starts a new line.
func add(text: String, weight: String = "body", size_rem: float = 1.0, colour: Variant = "", cap: bool = false) -> Words:
	if text == "":
		return self
	var font := UI.font(weight)
	var font_size := UI.rem(size_rem)
	var lines := text.split("\n")
	for l in lines.size():
		if l > 0:
			_tokens.append({"br": true})
		var line: String = lines[l]
		var words := [line] if cap else Array(line.split(" "))
		for w in words.size():
			# A space belongs to the word after it, so words added one after another join up as written.
			var gap: bool = w > 0
			if words[w] == "":
				if w == words.size() - 1 and w > 0:
					_tokens.append({"br": false, "text": "", "font": font, "size": font_size, "colour": UI.tone(colour), "cap": false, "gap": true, "wide": 0.0})
				continue
			var wide := font.get_string_size(words[w], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			_tokens.append({"br": false, "text": words[w], "font": font, "size": font_size, "colour": UI.tone(colour), "cap": cap, "gap": gap, "wide": wide + (UI.rem(0.8) if cap else 0.0)})
	update_minimum_size()
	queue_redraw()
	return self

## Breaks the words into lines no wider than `width`. Each line is { words: [[token, x]], wide, tall }.
func _lines(width: float) -> Array:
	var out: Array = []
	var line := {"words": [], "wide": 0.0, "tall": 0.0}
	var pending_gap := false
	for t: Dictionary in _tokens:
		if t.br:
			if line.tall == 0.0:
				line.tall = UI.rem(1.3)
			out.append(line)
			line = {"words": [], "wide": 0.0, "tall": 0.0}
			pending_gap = false
			continue
		if t.text == "":
			pending_gap = true
			continue
		var space: float = t.font.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, t.size).x if (t.gap or pending_gap) and line.wide > 0.0 else 0.0
		pending_gap = false
		if line.wide > 0.0 and line.wide + space + t.wide > width + 0.5:
			out.append(line)
			line = {"words": [], "wide": 0.0, "tall": 0.0}
			space = 0.0
		line.words.append([t, line.wide + space])
		line.wide += space + t.wide
		line.tall = maxf(line.tall, _line_height(t))
	if not line.words.is_empty():
		out.append(line)
	return out

func _line_height(t: Dictionary) -> float:
	if not t.has("font"):
		return UI.rem(1.3)
	return ceilf(t.font.get_height(t.size) * 1.04)

func _get_minimum_size() -> Vector2:
	if _tokens.is_empty():
		return Vector2.ZERO
	if size.x < 8.0:
		return Vector2(0, _line_height(_tokens[0]))
	var tall := 0.0
	for line: Dictionary in _lines(size.x):
		tall += line.tall
	return Vector2(0, ceilf(tall))

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		update_minimum_size()
		queue_redraw()

func _draw() -> void:
	var y := 0.0
	for line: Dictionary in _lines(size.x):
		var shift: float = (size.x - line.wide) / 2 if centred else 0.0
		for entry: Array in line.words:
			var t: Dictionary = entry[0]
			var at := Vector2(entry[1] + shift, y)
			var base: float = at.y + (line.tall - t.font.get_height(t.size)) / 2 + t.font.get_ascent(t.size)
			if t.cap:
				draw_style_box(UI.flat(Color.BLACK, UI.EDGE, 1, 0.3, 0, 0), Rect2(at.x, at.y + 1, t.wide, line.tall - 2))
				draw_string(t.font, Vector2(at.x + UI.rem(0.4), base), t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, t.size, UI.PAPER)
			else:
				draw_string(t.font, Vector2(at.x, base), t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, t.size, t.colour)
		y += line.tall
