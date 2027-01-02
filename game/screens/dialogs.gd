class_name Dialogs
## The dialogs that can be opened from more than one place: how to play, settings and the save file.

## The ring, closing over and over, for the help page.
class RingDemo extends Control:
	var t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(UI.rem(9), UI.rem(9))
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(dt: float) -> void:
		t = fmod(t + dt, 2.1)
		queue_redraw()

	func _draw() -> void:
		var u := UI.rem(9) / 300.0
		var centre := size / 2
		var left := maxf(0.0, 1.0 - t / 1.2)
		var on := t >= 1.2
		draw_arc(centre, 66 * u, 0, TAU, 64, Color(UI.LAMP, 0.25), 30 * u, true)
		draw_arc(centre, 66 * u, 0, TAU, 64, UI.PAPER, 5 * u, true)
		draw_arc(centre, (66 + 76 * left) * u, 0, TAU, 96, UI.MOSS if on else UI.LAMP, 8 * u, true)
		var font := UI.font("bold")
		var font_size := roundi(30 * u)
		var words := "Now!" if on else "wait"
		var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, Vector2(centre.x - wide / 2, centre.y + 10 * u), words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UI.MOSS if on else UI.PAPER)

static func _lesson(picture: Control, title: String, words: String, more: String) -> Control:
	return UI.card(null, [UI.row(0.8, [UI.middle(picture), UI.grow(UI.stack(0.15, [UI.h2(title, "lamp"), UI.rich(words), UI.p(more, "faint")]))])])

static func help(main: Main) -> void:
	main.open_dialog("How to play", func(_fill: Callable, _close: Callable) -> Array:
		var pairs := Shelf.new(1, 0.7, 2)
		pairs.put(_lesson(UI.sprite(main.hero(), 3), "The map", "{Arrows} or {WASD} or click a tile. {E} walks on to somewhere new.", "Each step burns 1 lamp oil. Find the stairs. An unlit lamp gives oil, then a rest or practice."))
		pairs.put(_lesson(UI.sprite("nipper", 3), "Fights", "Skills cost effort, which comes back every turn. Each kit earns or spends it in a way of its own. {1} to {7} use skills, {Tab} changes target, {Enter} ends the turn.", "Each villain shows its next move. Guard gives Ward, which soaks up damage."))
		pairs.put(_lesson(UI.sprite("triphammer", 3), "Footing", "The pale bars under a villain are its footing. Knock them all out and it loses its next move.", "It also takes half as much damage again until it stands up. Some villains are Plated, Barbed or Slippery, named in yellow under their name: point at the word to see what it does. Broken footing switches it off."))
		pairs.put(_lesson(UI.sprite("check", 3), "Checks and chests", "Something odd is a choice. You see the odds and both results before you roll.", "Chests hold an item or a relic. Relics work by themselves."))
		return [
			_lesson(RingDemo.new(), "The ring: press Space when it reaches the white line",
				"Every hit and every block opens a closing ring. Press {Space} or click anywhere. On the line is perfect, in the pale band is on time, and anything else is mistimed.",
				"The ring is a small edge. An on-time tap does the number shown, a perfect one is 6% better and a mistimed one 6% worse. Only a few Shadow skills pay more for a perfect tap. You can slow the rings or turn them off in Settings."),
			pairs,
			_lesson(UI.sprite("lit", 3), "What you keep",
				"When a run ends, skills, relics and items are gone. Embers, and everything you buy with them at the Guild, are yours for good.",
				"The game saves after every step, so you can close it at any time. Press H to see this again, and point at anything for more about it.")], true)

## A switch with a name and a line of text: a box that is filled when it is on.
class Tick extends Btn:
	func _init(label: String, words: String, is_on: bool, is_off_limits: bool, change: Callable) -> void:
		super("")
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", UI.rem(0.8))
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(UI.rem(1.6), UI.rem(1.6))
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_theme_stylebox_override("panel", UI.flat(UI.LAMP if is_on else Color.BLACK, UI.LAMP if is_on else UI.EDGE, 2, 0.25, 0, 0))
		if is_on:
			box.add_child(UI.centred(UI.text("✓", "ink", 1.1, "heavy", false)))
		put(box)
		put(UI.grow(UI.stack(0.1, [UI.b(label, "", 1.0, true), UI.p(words, "faint")])))
		disabled = is_off_limits
		pressed.connect(func() -> void: change.call(not is_on))

static func settings(main: Main) -> void:
	var session := main.session
	main.open_dialog("Settings", func(fill: Callable, close: Callable) -> Array:
		var s := session.settings
		var sound: bool = s.get("sound", false)
		var volume := HSlider.new()
		volume.name = "volume"
		volume.min_value = 0.0
		volume.max_value = 1.0
		volume.step = 0.05
		volume.value = s.get("volume", 0.5)
		volume.editable = sound
		volume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		volume.custom_minimum_size.y = UI.rem(1.6)
		volume.modulate = Color(UI.LAMP, 1.0 if sound else 0.5)
		var set_volume := func(_changed: Variant = null) -> void:
			main.set_sound(true, volume.value)
			main.sfx.play("hit")
		volume.drag_ended.connect(set_volume)
		volume.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventKey and not e.pressed and (e.keycode == KEY_LEFT or e.keycode == KEY_RIGHT):
				set_volume.call())
		var erase := UI.button("Erase everything", func() -> void:
			close.call()
			main.ask("Erase everything?", "Ends the current run and gives up every ember, feat and purchase. This cannot be undone.", "Erase everything", func() -> void:
				session.erase_everything()
				main.show_page()), "", "danger")
		erase.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		return [
			Tick.new("Sound", "Short effects for steps, hits, blocks and the rest. The M key does the same.", sound, false, func(v: bool) -> void:
				main.set_sound(v)
				fill.call()),
			UI.row(0.6, [UI.b("Volume"), volume]),
			Tick.new("Timing rings", "With rings off, every hit and block counts as on time, so only your choices matter.", s.timing, false, func(v: bool) -> void:
				session.adjust({"timing": v})
				fill.call()),
			Tick.new("Slower rings", "Half as much time again, and a wider band.", s.slow, not s.timing, func(v: bool) -> void:
				session.adjust({"slow": v})
				fill.call()),
			erase])

static func _text_box(rows: int, read_only: bool, hint: String = "") -> TextEdit:
	var t := TextEdit.new()
	t.editable = not read_only
	t.placeholder_text = hint
	t.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	t.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	t.scroll_fit_content_height = false
	t.custom_minimum_size.y = UI.rem(1.25 * rows + 1.0)
	t.add_theme_font_override("font", UI.font("mono"))
	t.add_theme_font_size_override("font_size", UI.rem(0.85))
	t.add_theme_color_override("font_color", UI.PAPER)
	t.add_theme_color_override("font_readonly_color", UI.PAPER)
	t.add_theme_color_override("font_placeholder_color", UI.FAINT)
	for state: String in ["normal", "read_only"]:
		t.add_theme_stylebox_override(state, UI.flat(Color.BLACK, UI.EDGE, 2, 0.5, 0.6, 0.5))
	t.add_theme_stylebox_override("focus", UI.flat(Color(0, 0, 0, 0), UI.STEEL, 3, 0.5, 0.6, 0.5))
	return t

static func _file_dialog(main: Main, saving: bool, then: Callable) -> void:
	if main.test_mode:
		return
	var d := FileDialog.new()
	d.use_native_dialog = true
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	d.filters = PackedStringArray(["*.json ; Undercroft save"])
	d.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if saving:
		d.current_file = "undercroft-save.json"
	d.file_selected.connect(func(path: String) -> void:
		then.call(path)
		d.queue_free())
	d.canceled.connect(d.queue_free)
	main.add_child(d)
	d.popup_centered_ratio(0.7)

static func saves(main: Main) -> void:
	var session := main.session
	main.open_dialog("Save file", func(_fill: Callable, close: Callable) -> Array:
		var said := UI.p("", "lamp")
		said.name = "said"
		var text := _text_box(4, true)
		text.name = "save-text"
		text.visible = false
		var copy := UI.button("Copy save text", func() -> void:
			DisplayServer.clipboard_set(text.text)
			said.text = "Copied. Paste it somewhere safe, such as a note or an email to yourself.")
		copy.name = "copy"
		copy.visible = false
		var load_words := func(words: String) -> void:
			if session.import_text(words.strip_edges()):
				close.call()
				session.notice = "Save file imported."
				main.journal = []
				main.show_page()
			else:
				said.text = "That is not an Undercroft save. Nothing was changed."
		var paste := _text_box(3, false, "Or paste save text here")
		paste.name = "paste"
		var folder := ProjectSettings.globalize_path(session.store.folder) if session.store.folder.begins_with("user://") else session.store.folder
		var export := UI.button("Export", func() -> void:
			var save := session.export_text()
			text.text = save
			text.visible = true
			copy.visible = true
			said.text = "Choose where to keep the file. The same save is shown above as text, and Copy save text puts it on the clipboard."
			_file_dialog(main, true, func(path: String) -> void:
				var f := FileAccess.open(path, FileAccess.WRITE)
				if f == null:
					said.text = "That file could not be written. Press Copy save text and paste it somewhere safe instead."
				else:
					f.store_string(save)
					f.close()
					said.text = "Saved to %s." % path), "", "main")
		export.name = "export"
		var import := UI.button("Import a save file", func() -> void:
			_file_dialog(main, false, func(path: String) -> void:
				var f := FileAccess.open(path, FileAccess.READ)
				if f == null:
					said.text = "That file could not be read. Nothing was changed."
				else:
					load_words.call(f.get_as_text())))
		import.name = "import"
		var load_button := UI.button("Load pasted text", func() -> void: load_words.call(paste.text))
		load_button.name = "load"
		load_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var open_folder := UI.button("Open the folder", func() -> void: OS.shell_open(folder))
		return [
			UI.p("The game saves by itself after every step, in this folder on your computer:"),
			UI.row(0.6, [UI.grow(UI.text(folder, "faint", 0.9, "mono", true)), open_folder]),
			UI.p("Export a copy to keep it safe, or to move it to another computer."),
			UI.row(0.6, [export, copy]),
			text,
			UI.p("Importing replaces what is here now. A save exported from the browser version works too."),
			UI.row(0.6, [import]),
			paste, load_button, said])
