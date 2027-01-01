class_name Btn
extends PanelContainer
## A button that can hold anything: key caps, pictures, several lines of words. It is pressed by a click, or by Enter or Space when it has the focus.

signal pressed

## "", "main", "danger" or "flat", with " big" added for the large one.
var kind := ""
## The name of a colour for the border, or null for the usual one.
var tone: Variant = null
var disabled := false: set = set_disabled
## Shown lit, like a switch that is on.
var on := false
var row: HBoxContainer

var _hover := false
var _down := false

func _init(what: String = "") -> void:
	kind = what
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", UI.rem(0.1))
	add_child(row)
	if not kind.contains("flat"):
		custom_minimum_size.y = UI.rem(2.6)
	restyle()

## Adds something inside the button. Nothing inside takes the mouse, so a click anywhere presses the button.
func put(c: Control) -> Control:
	_seal(c)
	if row.get_child_count() > 0 and row.get_child(row.get_child_count() - 1) is PanelContainer and row.get_theme_constant("separation") < UI.rem(0.4):
		row.add_theme_constant_override("separation", UI.rem(0.4))
	row.add_child(c)
	return c

func _seal(c: Node) -> void:
	if c is Control:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k: Node in c.get_children():
		_seal(k)

func set_disabled(v: bool) -> void:
	disabled = v
	modulate.a = 0.5 if v else 1.0
	mouse_default_cursor_shape = Control.CURSOR_ARROW if v else Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_NONE if v else Control.FOCUS_ALL
	restyle()

func restyle() -> void:
	var lit := _hover and not disabled
	var bg := Color("263740") if lit else UI.SLATE
	var border: Color = UI.PAPER if lit else UI.EDGE
	if tone != null:
		border = UI.tone(tone)
	if on:
		border = UI.LAMP
		bg = Color("2c3029")
	var pad_x := 0.85
	var pad_y := 0.3
	if kind.contains("main"):
		bg = Color("ffd987") if lit else UI.LAMP
		border = UI.LAMP
	elif kind.contains("danger"):
		border = UI.BLOOD
	elif kind.contains("flat"):
		bg = Color(1, 1, 1, 0.08) if lit else Color(0, 0, 0, 0)
		border = Color(0, 0, 0, 0)
		pad_x = 0.5
		pad_y = 0.1
	if kind.contains("big"):
		pad_x = 1.6
		pad_y = 0.8
	add_theme_stylebox_override("panel", UI.flat(bg, border, 2, 0.5, pad_x, pad_y))
	queue_redraw()

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_MOUSE_ENTER:
			_hover = true
			restyle()
		NOTIFICATION_MOUSE_EXIT:
			_hover = false
			_down = false
			restyle()
		NOTIFICATION_FOCUS_ENTER, NOTIFICATION_FOCUS_EXIT:
			queue_redraw()

func _draw() -> void:
	if has_focus():
		draw_rect(Rect2(Vector2(-3, -3), size + Vector2(6, 6)), UI.STEEL, false, 3.0)

func _gui_input(e: InputEvent) -> void:
	if disabled:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_down = true
		elif _down:
			_down = false
			accept_event()
			release_focus()
			if Rect2(Vector2.ZERO, size).has_point(e.position):
				pressed.emit()
	elif e is InputEventKey and e.pressed and not e.echo and (e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER or e.keycode == KEY_SPACE) and has_focus():
		accept_event()
		pressed.emit()
