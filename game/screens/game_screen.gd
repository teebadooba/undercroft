class_name GameScreen
extends Control
## What every screen shares. A screen builds itself from the session, and is thrown away when the page changes.

var main: Main
var session: Session
var _sound_words: Label = null

func _init(m: Main) -> void:
	main = m
	session = m.session
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## What this screen does with a key. Returns true if it used it. `k` is the key as the browser names it: "a", "1", "Enter", "ArrowUp", " ".
func key(_k: String, _e: InputEventKey) -> bool:
	return false

## Whether the screen is waiting for the player, with nothing still playing out.
func is_idle() -> bool:
	return true

## Waits, in the game's own time. If the screen is thrown away meanwhile, whatever was waiting simply never goes on.
func wait(seconds: float) -> void:
	var t := Timer.new()
	t.one_shot = true
	add_child(t)
	t.start(maxf(0.001, seconds / main.fast))
	await t.timeout
	t.queue_free()

func clear() -> void:
	main.hide_tip()
	for c: Node in get_children():
		if c is Timer:
			continue
		remove_child(c)
		c.queue_free()

## Fills the screen with one column of content that scrolls if it is too tall, and the bar of keys along the bottom.
func page(content: Control, keys: Array, max_rem: float = 82.0, scroll_to: int = 0) -> ScrollContainer:
	clear()
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.name = "scroll"
	var column := Column.new(max_rem)
	column.add_child(content)
	scroll.add_child(column)
	add_child(scroll)
	add_child(keybar(keys, false))
	if scroll_to > 0:
		_scroll_later(scroll, scroll_to)
	return scroll

func _scroll_later(scroll: ScrollContainer, to: int) -> void:
	await get_tree().process_frame
	scroll.scroll_vertical = to
	await get_tree().process_frame
	scroll.scroll_vertical = to

## The keys that work on this screen, always in the same place. Each entry is [key or [keys], what it does].
func keybar(list: Array, inline: bool) -> Control:
	var spans := HFlowContainer.new()
	spans.add_theme_constant_override("h_separation", UI.rem(1.1))
	spans.add_theme_constant_override("v_separation", UI.rem(0.25))
	spans.alignment = FlowContainer.ALIGNMENT_BEGIN if inline else FlowContainer.ALIGNMENT_CENTER
	for entry: Array in list:
		var span := UI.row(0.35)
		for k: String in (entry[0] if entry[0] is Array else [entry[0]]):
			span.add_child(UI.key(k))
		span.add_child(UI.text(entry[1], "", 0.95 if inline else 1.0, "body", false))
		spans.add_child(span)
	spans.add_child(UI.button("How to play", main.help, "H", "flat"))
	var sound := UI.button("Sound: %s" % ("on" if main.sfx.on else "off"), main.flip_sound, "M", "flat")
	sound.name = "sound-key"
	_sound_words = sound.row.get_child(1)
	spans.add_child(sound)
	var box := PanelContainer.new()
	box.name = "keybar"
	if inline:
		box.add_theme_stylebox_override("panel", UI.flat(Color(0, 0, 0, 0), UI.EDGE, 2, 0.6, 0.6, 0.35))
	else:
		var s := UI.flat(Color("060a0ef2"), UI.EDGE, 0, 0, 1.0, 0.3)
		s.border_width_top = 2
		box.add_theme_stylebox_override("panel", s)
		box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.add_child(spans)
	return box

func sound_changed() -> void:
	if _sound_words != null and is_instance_valid(_sound_words):
		_sound_words.text = "Sound: %s" % ("on" if main.sfx.on else "off")
