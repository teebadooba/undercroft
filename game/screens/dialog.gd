class_name Dialog
extends Control
## A box over the page that must be closed before the page is used again.

signal closed

var main: Main
var title := ""
## Called with (fill, close) and returns the list of things to show. Calling `fill` draws the box again.
var build: Callable
var wide := false
## Set to take keys while the box is open: called with the key, returns true if it used it.
var on_key: Callable = Callable()
var panel: PanelContainer
var body: VBoxContainer
var scroll: ScrollContainer
var head: Control

func _init(m: Main, heading: String, builder: Callable, is_wide: bool = false) -> void:
	main = m
	title = heading
	build = builder
	wide = is_wide
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	var veil := ColorRect.new()
	veil.color = Color("000000bb")
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.flat(UI.NIGHT, UI.EDGE, 2, 0.8, 1.1, 1.1))
	centre.add_child(panel)
	head = UI.row(0.6, [UI.grow(UI.h1(title)), UI.button("Close", close, "Esc")])
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body = UI.stack(0.7)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	panel.add_child(UI.stack(0.7, [head, scroll]))
	get_viewport().size_changed.connect(_fit)
	fill()

func _exit_tree() -> void:
	if get_viewport().size_changed.is_connected(_fit):
		get_viewport().size_changed.disconnect(_fit)

## Draws the inside of the box again.
func fill() -> void:
	main.hide_tip()
	for c: Node in body.get_children():
		body.remove_child(c)
		c.queue_free()
	for c: Variant in build.call(fill, close):
		if c != null:
			body.add_child(c)
	_fit()
	_fit_later()

func _fit_later() -> void:
	for n in 2:
		await get_tree().process_frame
		_fit()

func _fit() -> void:
	var window := get_viewport_rect().size
	var w := minf(UI.rem(72.0 if wide else 44.0), window.x * (0.97 if wide else 0.95))
	var inner := w - UI.rem(2.2) - 4
	scroll.custom_minimum_size.x = inner
	var room := window.y * 0.95 - UI.rem(2.2) - 4 - head.get_combined_minimum_size().y - UI.rem(0.7)
	scroll.custom_minimum_size.y = minf(body.get_combined_minimum_size().y, room)

func close() -> void:
	if is_queued_for_deletion():
		return
	main.hide_tip()
	closed.emit()
	get_parent().remove_child(self)
	queue_free()

func key(k: String, _e: InputEventKey) -> bool:
	if k == "Escape":
		close()
		return true
	if on_key.is_valid():
		return on_key.call(k)
	return false
