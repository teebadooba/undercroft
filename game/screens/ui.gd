class_name UI
## Colours, sizes and the small builders every screen uses. The look follows the browser version's style.css.

## One "rem" of the browser version, in this project's units. The window is 1280 by 720 of these and scales as a whole.
const REM := 15.0

const NIGHT := Color("0d141a")
const SLATE := Color("1c2930")
const EDGE := Color("40545e")
const PAPER := Color("f5eddb")
const FAINT := Color("b9c4c4")
const LAMP := Color("ffc752")
const BLOOD := Color("f0685c")
const STEEL := Color("78bde6")
const MOSS := Color("7dc778")
const SHADOW := Color("c79eeb")
const INK := Color("201804")
const TONES := {"": PAPER, "paper": PAPER, "faint": FAINT, "lamp": LAMP, "blood": BLOOD, "steel": STEEL, "moss": MOSS, "edge": EDGE,
	"hook": STEEL, "flame": LAMP, "bell": MOSS, "shadow": SHADOW, "ink": INK}

## Screen pixels for each unit, set by Main when the window changes. Pictures use it to stay on whole screen pixels.
static var scale := 1.0

static var _fonts := {}
static var _pictures := {}
static var _palette := {}

## The colours the pictures are drawn in, by the letter the browser version's art uses for each.
static func palette() -> Dictionary:
	if _palette.is_empty():
		_palette = Core.from_json(FileAccess.get_file_as_string("res://data/palette.json"))
	return _palette

static func rem(n: float) -> int:
	return roundi(n * REM)

static func tone(name: Variant) -> Color:
	return TONES.get(name if name != null else "", PAPER)

## "body", "bold", "head" (titles) or "mono" (key caps). The computer's own fonts, as in the browser.
static func font(kind: String) -> Font:
	if not _fonts.has(kind):
		var f := SystemFont.new()
		match kind:
			"head":
				f.font_names = PackedStringArray(["Georgia", "DejaVu Serif", "Liberation Serif", "serif"])
				f.font_weight = 600
			"mono":
				f.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "Liberation Mono", "monospace"])
				f.font_weight = 700
			_:
				f.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "DejaVu Sans", "Liberation Sans", "sans-serif"])
				f.font_weight = 700 if kind == "bold" else (800 if kind == "heavy" else 400)
		_fonts[kind] = f
	return _fonts[kind]

static func picture(id: String) -> Texture2D:
	if not _pictures.has(id):
		var path := "res://art/%s.png" % id
		_pictures[id] = load(path) if ResourceLoader.exists(path) else load("res://art/check.png")
	return _pictures[id]

# Words

## A line of words. `size` is in rem. Wrapping text fills the width it is given.
static func text(words: String, colour: Variant = "", size: float = 1.0, weight: String = "body", wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = words
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", rem(size))
	l.add_theme_color_override("font_color", tone(colour))
	l.add_theme_constant_override("line_spacing", roundi(rem(size) * 0.12))
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

static func p(words: String, colour: Variant = "", size: float = 1.0) -> Label:
	return text(words, colour, size, "body", true)

static func b(words: String, colour: Variant = "", size: float = 1.0, wrap: bool = false) -> Label:
	return text(words, colour, size, "bold", wrap)

static func h1(words: String, colour: Variant = "", wrap: bool = true) -> Label:
	return text(words, colour, 2.0, "head", wrap)

static func h2(words: String, colour: Variant = "", wrap: bool = true) -> Label:
	return text(words, colour, 1.35, "head", wrap)

static func centred(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

## Words with key caps in the middle of them. Write a key as {Space}.
static func rich(words: String, colour: Variant = "", size: float = 1.0) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_override("normal_font", font("body"))
	l.add_theme_font_override("bold_font", font("mono"))
	l.add_theme_font_size_override("normal_font_size", rem(size))
	l.add_theme_font_size_override("bold_font_size", rem(size * 0.82))
	l.add_theme_color_override("default_color", tone(colour))
	var parts := words.split("{")
	var out := parts[0]
	for i in range(1, parts.size()):
		var end := parts[i].find("}")
		out += "[bgcolor=#000000][color=#f5eddb][b]\u00a0%s\u00a0[/b][/color][/bgcolor]%s" % [parts[i].substr(0, end), parts[i].substr(end + 1)]
	l.text = out
	return l

## Small words that begin with a few stronger ones, as under a skill's name.
static func small(strong: String, strong_colour: String, rest: String) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_override("normal_font", font("body"))
	l.add_theme_font_override("bold_font", font("bold"))
	l.add_theme_font_size_override("normal_font_size", rem(0.95))
	l.add_theme_font_size_override("bold_font_size", rem(0.95))
	l.add_theme_color_override("default_color", FAINT)
	l.add_theme_constant_override("line_separation", 0)
	l.text = "[color=#%s][b]%s[/b][/color]%s" % [tone(strong_colour).to_html(false), strong.replace("[", "[lb]"), rest.replace("[", "[lb]")]
	return l

## A key cap.
static func key(k: String) -> Control:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_theme_stylebox_override("panel", flat(Color.BLACK, EDGE, 1, 0.3, 0.4, 0.15))
	box.add_child(text(k, "", 0.82, "mono", false))
	return box

# Boxes

static func flat(bg: Color, border: Color, width: int, radius: float, pad_x: float, pad_y: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(rem(radius))
	s.content_margin_left = rem(pad_x)
	s.content_margin_right = rem(pad_x)
	s.content_margin_top = rem(pad_y)
	s.content_margin_bottom = rem(pad_y)
	s.anti_aliasing = true
	return s

static func row(gap: float = 0.6, kids: Array = []) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", rem(gap))
	for k: Variant in kids:
		if k != null:
			r.add_child(k)
	return r

## A row that wraps onto more lines when it runs out of width.
static func flow(gap: float = 0.6, kids: Array = []) -> HFlowContainer:
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", rem(gap))
	r.add_theme_constant_override("v_separation", rem(gap * 0.6))
	for k: Variant in kids:
		if k != null:
			r.add_child(k)
	return r

static func stack(gap: float = 0.7, kids: Array = []) -> VBoxContainer:
	var s := VBoxContainer.new()
	s.add_theme_constant_override("separation", rem(gap))
	for k: Variant in kids:
		if k != null:
			s.add_child(k)
	return s

static func grow(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

static func middle(c: Control) -> Control:
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return c

## A bordered panel. `colour` names the border.
static func card(colour: Variant = null, kids: Array = [], bg: Color = SLATE) -> PanelContainer:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", flat(bg, tone(colour) if colour != null else EDGE, 2, 0.6, 0.8, 0.6))
	for k: Variant in kids:
		if k != null:
			c.add_child(k)
	return c

static func tip(c: Control, words: String) -> Control:
	if words != "":
		c.set_meta("tip", words)
		if c.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			c.mouse_filter = Control.MOUSE_FILTER_PASS
	return c

static func sprite(id: String, tall: float) -> PixelSprite:
	return PixelSprite.new(id, tall)

# Buttons

## A plain button: an optional key cap, then words. `kind` is "", "main", "danger" or "flat", with " big" added for the large one.
static func button(words: String, on_press: Callable, hint: String = "", kind: String = "") -> Btn:
	var btn := Btn.new(kind)
	if hint != "":
		btn.put(key(hint))
	var colour := "ink" if kind.contains("main") else ("blood" if kind.contains("danger") else "")
	btn.put(text(words, colour, 1.35 if kind.contains("big") else 1.0, "bold" if kind.contains("main") else "body", false))
	btn.pressed.connect(on_press)
	return btn

## A wide button with a name, a line of text under it, and a tag at the end.
static func choice(hint: String, name: String, words: String, tag: String, on_press: Callable, colour: Variant = null, icon: Control = null) -> Btn:
	var btn := Btn.new("")
	btn.tone = colour
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.row.add_theme_constant_override("separation", rem(0.7))
	if hint != "":
		btn.put(key(hint))
	if icon != null:
		btn.put(middle(icon))
	var words_box := stack(0.1, [b(name, "", 1.0, true), p(words, "faint") if words != "" else null])
	btn.put(grow(words_box))
	if tag != "":
		btn.put(text(tag, "faint", 0.95, "body", false))
	btn.pressed.connect(on_press)
	btn.restyle()
	return btn

## A card with a name and text, a tag, and something at the end (a button, say).
static func plate(name: String, words: String, tag: String = "", colour: Variant = null, extra: Control = null, icon: Control = null) -> PanelContainer:
	var r := row(0.6)
	if icon != null:
		r.add_child(middle(icon))
	r.add_child(grow(stack(0.1, [b(name, "", 1.0, true), p(words, "faint")])))
	if tag != "":
		r.add_child(text(tag, "faint", 1.0, "body", false))
	if extra != null:
		r.add_child(middle(extra))
	return card(colour, [r])

## A small labelled box to point at for more.
static func chip(icon: Control, name: String, words: String) -> Control:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", flat(SLATE, EDGE, 2, 0.4, 0.45, 0.1))
	c.custom_minimum_size.y = rem(2.0)
	c.mouse_default_cursor_shape = Control.CURSOR_HELP
	c.add_child(row(0.35, [middle(icon) if icon != null else null, text(name, "", 1.0, "body", false)]))
	return tip(c, words)

static func bar(value: int, full: int, colour: String, label: String, words: String = "") -> Bar:
	return Bar.new(value, full, colour, label, words)

static func vitals(run: Run) -> Control:
	return row(0.6, [bar(run.hp, run.max_hp(), "blood", "Health", WORDS.Health), bar(run.oil, run.max_oil(), "lamp", "Lamp oil", WORDS.Oil)])

# Words used in more than one place

const WORDS := {
	"Ward": "Ward soaks up damage before your health does. Yours is gone at the start of your next turn.",
	"Burn": "Burn does this much damage at the start of a turn, then fades by 1.",
	"Weak": "Weak: deals a quarter less damage. The number is how many turns are left.",
	"Exposed": "Exposed: takes half as much damage again. The number is how many turns are left.",
	"Footing": "Footing. Hits knock these bars out. When they are all gone the villain loses its next move and takes half as much damage again until then.",
	"Oil": "Lamp oil. Each step burns 1, and Flame skills use some. With none left you see one tile, villains hit harder, and things find you in the dark.",
	"Health": "Health. At 0 the run is over. Rest at a lamp to get some back.",
}

static func range_text(n: int) -> String:
	return "1 to %d" % n if n > 1 else "1"

static func cost_text(s: Dictionary) -> String:
	var rest := ""
	if s.wait > 1:
		rest = ", then rests " + Core.count(s.wait - 1, "turn")
	elif s.wait == 1:
		rest = ", once a turn"
	return "Costs %d effort%s%s." % [s.cost, " and %d oil" % s.oil if s.oil > 0 else "", rest]

static func skill_icon(s: Dictionary, tall: float = 1.5) -> PixelSprite:
	return sprite(s.school if s.school != null else s.id, tall)

static func skill_tip(s: Dictionary, level: int) -> String:
	var out: String = s.name
	if s.school != null:
		out += ", %s level %d" % [Content.school_name(s.school), level]
	out += "\n%s\n%s" % [Content.skill_text(s, level), cost_text(s)]
	if s.school != null and level < Run.TOP_LEVEL:
		out += "\n\nAt level %d: %s" % [level + 1, Content.skill_text(s, level + 1)]
	return out

# Floor tiles, drawn the way the browser version draws them. (x, y) is the tile's corner in picture pixels, `u` the size of one.

static func _px(on: CanvasItem, at: Vector2, u: float, x: int, y: int, w: int, h: int, c: Color) -> void:
	on.draw_rect(Rect2(at + Vector2(x, y) * u, Vector2(w, h) * u), c)

## Floor stones, a little different from tile to tile but always the same for the same tile.
static func draw_stones(on: CanvasItem, at: Vector2, u: float, x: int, y: int) -> void:
	_px(on, at, u, x, y, 16, 16, Color("73664f"))
	var odd := ((x + y) / 16) % 2 != 0
	var dark := Color("5f5443")
	_px(on, at, u, x, y + 15, 16, 1, dark)
	_px(on, at, u, x + 15, y, 1, 16, dark)
	_px(on, at, u, x, y + 7, 16, 1, dark)
	_px(on, at, u, x + (5 if odd else 9), y, 1, 7, dark)
	_px(on, at, u, x + (11 if odd else 4), y + 8, 1, 7, dark)
	var s := (x * 7 + y * 13) / 16
	_px(on, at, u, x + 2 + s % 5, y + 2 + s % 3, 2, 1, Color("857659"))
	_px(on, at, u, x + 7 + s % 6, y + 10 + s % 4, 1, 1, Color("857659"))

static func draw_fog(on: CanvasItem, at: Vector2, u: float, x: int, y: int) -> void:
	_px(on, at, u, x, y, 16, 16, Color("0a0d13"))
	for i in 6:
		var s := (x * 3 + y * 5) / 16 + i * 7
		_px(on, at, u, x + s * 5 % 15, y + s * 11 % 15, 2, 1, Color("141a24"))
