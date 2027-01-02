class_name Main
extends Control
## The window. It holds the session, shows the screen the session is on, and owns what sits over every screen: dialogs, the ring, flying numbers and hover text.

var session: Session
var sfx: Sfx
## Plays the pauses this many times faster, for tests. Rings keep their real speed.
var fast := 1.0
## When 0 or more, every run starts from this seed.
var fixed_seed := -1
## Set by tests: rings run even when the window is not the one in front.
var test_mode := false
## Where the save files are kept. Tests point it somewhere else before the window opens.
var saves_folder := "user://"
var screen: GameScreen = null
## What happened on the map, kept where it can be read again.
var journal: Array = []
## Which shelf of the Guild is open.
var shelf := "Training"
var fx: Fx
var tip: TipBox
var _pages: Control
var _rings: Control
var _dialogs: Control
## False when the save folder cannot be written to, so the Guild can say so.
var can_save := true
var _by_keys := false
var _mouse := Vector2.ZERO

func _screen_for(page: String) -> GameScreen:
	match page:
		"map": return MapScreen.new(self)
		"fight": return FightScreen.new(self)
		"check": return CheckScreen.new(self)
		"reward": return RewardScreen.new(self)
		"over": return OverScreen.new(self)
	return GuildScreen.new(self)

func _ready() -> void:
	var where := saves_folder
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--fast="):
			fast = maxf(1.0, a.trim_prefix("--fast=").to_float())
		elif a.begins_with("--seed="):
			fixed_seed = maxi(0, a.trim_prefix("--seed=").to_int())
		elif a == "--test":
			test_mode = true
		elif a.begins_with("--saves="):
			where = a.trim_prefix("--saves=")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_window().min_size = Vector2i(960, 540)
	var check_only := OS.get_cmdline_user_args().has("--check")
	session = Session.new(Store.new(where))
	can_save = session.store.write_text("1", "try")
	session.store.remove("try")
	if check_only:
		_check_files()
		return
	sfx = Sfx.new()
	add_child(sfx)
	sfx.setup(session.settings.get("sound", false), session.settings.get("volume", 0.5))
	_pages = _layer()
	_rings = _layer()
	fx = Fx.new()
	add_child(fx)
	_dialogs = _layer()
	tip = TipBox.new()
	add_child(tip)
	get_viewport().size_changed.connect(_sized)
	_sized()
	show_page()

## For the build: makes sure everything the game loads by name is in the package, says so, and quits.
func _check_files() -> void:
	var missing: Array = []
	var pictures := ["wall", "door", "lit", "lamp", "stairs", "check", "chest", "item", "relic", "heart", "strike", "guard"]
	for s: String in Content.SCHOOLS:
		pictures.append(s)
	for kind: String in ["villains", "items"]:
		for x: Dictionary in Content.all(kind):
			pictures.append(x.id)
	for k: Dictionary in Content.all("kits"):
		pictures.append("hero-" + k.id)
	for id: String in pictures:
		if not ResourceLoader.exists("res://art/%s.png" % id):
			missing.append("art/%s.png" % id)
	for n: String in Sfx.NAMES:
		if not ResourceLoader.exists("res://sound/%s.wav" % n):
			missing.append("sound/%s.wav" % n)
	if UI.palette().is_empty():
		missing.append("data/palette.json")
	if missing.is_empty():
		print("Undercroft %s check ok: %d skills, %d villains, %d pictures, %d sounds, saves %s" % [ProjectSettings.get_setting("application/config/version"),
			Content.all("skills").size(), Content.all("villains").size(), pictures.size(), Sfx.NAMES.size(), "work" if can_save else "DO NOT WORK"])
	else:
		print("Undercroft check FAILED, missing: ", ", ".join(missing))
	get_tree().quit(0 if missing.is_empty() and can_save else 1)

func toggle_fullscreen() -> void:
	var w := get_window()
	w.mode = Window.MODE_MAXIMIZED if w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN else Window.MODE_FULLSCREEN

func _layer() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c

func _sized() -> void:
	var window := Vector2(get_window().size)
	UI.scale = maxf(0.25, minf(window.x / 1280.0, window.y / 720.0))

# Pages

## Shows the screen the session is on, from new.
func show_page() -> void:
	hide_tip()
	close_ring()
	if screen != null:
		_pages.remove_child(screen)
		screen.queue_free()
	screen = _screen_for(session.page)
	_pages.add_child(screen)

## Changes the run through the rules, and writes down what came of it.
func change(f: Callable) -> void:
	var was := session.run
	session.act(f)
	compare(was, session.run)

## Changes the run and shows whatever screen that leads to.
func act(f: Callable) -> void:
	change(f)
	show_page()

func write(text: String, tone: String = "") -> void:
	Log.write(journal, text, tone)

## Writes down what a run gained and lost between two moments.
func compare(a: Run, b: Run) -> void:
	if a == null or b == null or a.id != b.id:
		return
	var left: Array = a.items.duplicate()
	if b.note != null and b.note != "" and b.note != a.note:
		write(b.note)
	for id: String in b.items:
		var i := left.find(id)
		if i >= 0:
			left.remove_at(i)
		else:
			write("Found: %s." % Content.item(id).name, "moss")
	for s: Dictionary in b.skills:
		var was := a.level(s.id)
		if was == 0:
			write("Learned %s." % Content.skill(s.id).name, "moss")
		elif s.level > was:
			write("%s is now level %d." % [Content.skill(s.id).name, s.level], "moss")
	for s: Dictionary in a.skills:
		if b.level(s.id) == 0:
			write("Forgot %s." % Content.skill(s.id).name)
	for id: String in b.relics:
		if not a.relics.has(id):
			write("Kept %s." % Content.relic(id).name, "moss")
	if b.hp != a.hp:
		write("%d health back." % (b.hp - a.hp) if b.hp > a.hp else "Lost %d health." % (a.hp - b.hp), "moss" if b.hp > a.hp else "blood")
	if absi(b.oil - a.oil) > 1:
		write("%d oil gained." % (b.oil - a.oil) if b.oil > a.oil else "%d oil used." % (a.oil - b.oil), "lamp")
	if b.embers > a.embers:
		write("%s earned." % Core.count(b.embers - a.embers, "ember"), "lamp")
		sfx.play("coin")

func hero(run: Run = null) -> String:
	return "hero-" + (run.kit if run != null else session.profile.kit)

# Sound

func set_sound(on: bool, volume: float = -1.0) -> void:
	var loud: float = volume if volume >= 0.0 else float(session.settings.get("volume", 0.5))
	session.adjust({"sound": on, "volume": loud})
	sfx.setup(on, loud)
	if on:
		sfx.play("menu")
	if screen != null:
		screen.sound_changed()

func flip_sound() -> void:
	set_sound(not sfx.on)

# Dialogs

func dialog() -> Dialog:
	return _dialogs.get_child(_dialogs.get_child_count() - 1) if _dialogs.get_child_count() > 0 else null

func open_dialog(title: String, build: Callable, wide: bool = false) -> Dialog:
	hide_tip()
	var d := Dialog.new(self, title, build, wide)
	_dialogs.add_child(d)
	sfx.play("menu")
	return d

## Asks before doing something that cannot be taken back.
func ask(title: String, text: String, yes: String, then: Callable) -> Dialog:
	return open_dialog(title, func(_fill: Callable, close: Callable) -> Array:
		return [UI.p(text), UI.row(0.6, [
			UI.button(yes, func() -> void:
				close.call()
				then.call(), "", "danger"),
			UI.button("Never mind", close)])])

func help() -> void:
	if dialog() == null:
		Dialogs.help(self)

# The ring

func ring() -> RingTap:
	return _rings.get_child(0) if _rings.get_child_count() > 0 else null

## Opens the closing ring. Wait for its `done` signal, which gives { timing, early }.
func open_ring(r: Ring, is_block: bool, label: String) -> RingTap:
	close_ring()
	var tap := RingTap.new(self, r, is_block, label)
	_rings.add_child(tap)
	return tap

func close_ring() -> void:
	for c: Node in _rings.get_children():
		_rings.remove_child(c)
		c.queue_free()

# Hover text

func hide_tip() -> void:
	if tip != null:
		tip.visible = false

func _tip_of(c: Control, at: Vector2) -> Array:
	while c != null and c != self:
		if c.has_method("tip_at"):
			var found: Array = c.tip_at(at)
			if not found.is_empty():
				return found
		if c.has_meta("tip"):
			return [c.get_meta("tip"), c.get_global_rect()]
		c = c.get_parent() as Control
	return []

func _process(_dt: float) -> void:
	if tip == null:
		return
	var on: Control = get_viewport().gui_get_focus_owner() if _by_keys else get_viewport().gui_get_hovered_control()
	var found := _tip_of(on, _mouse) if on != null and ring() == null else []
	if found.is_empty():
		tip.visible = false
	elif not tip.visible or tip.words != found[0] or tip.get_meta("of", Rect2()) != found[1]:
		tip.set_meta("of", found[1])
		tip.show_for(found[0], found[1], size)

# Keys

## The key as the browser names it: "a", "1", "Enter", "ArrowUp", " ".
static func key_name(e: InputEventKey) -> String:
	var code := e.keycode
	if code >= KEY_A and code <= KEY_Z:
		return char(code).to_lower()
	if code >= KEY_0 and code <= KEY_9:
		return char(code)
	if code >= KEY_KP_0 and code <= KEY_KP_9:
		return str(code - KEY_KP_0)
	match code:
		KEY_ENTER, KEY_KP_ENTER: return "Enter"
		KEY_ESCAPE: return "Escape"
		KEY_SPACE: return " "
		KEY_TAB, KEY_BACKTAB: return "Tab"
		KEY_UP: return "ArrowUp"
		KEY_DOWN: return "ArrowDown"
		KEY_LEFT: return "ArrowLeft"
		KEY_RIGHT: return "ArrowRight"
		KEY_QUESTION: return "?"
		KEY_SLASH: return "?" if e.shift_pressed else "/"
	return ""

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_by_keys = false
		_mouse = event.position
		if event.pressed:
			hide_tip()
		return
	if event is InputEventMouseMotion:
		_by_keys = false
		_mouse = event.position
		return
	var e := event as InputEventKey
	if e == null or not e.pressed:
		return
	if not e.echo and (e.keycode == KEY_F11 or (e.keycode == KEY_ENTER and e.alt_pressed)):
		toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if e.ctrl_pressed or e.alt_pressed or e.meta_pressed:
		return
	var k := key_name(e)
	var focus := get_viewport().gui_get_focus_owner()
	if focus is TextEdit or focus is LineEdit:
		if k == "Escape" and dialog() != null:
			dialog().close()
			get_viewport().set_input_as_handled()
		return
	var d := dialog()
	if d != null:
		_by_keys = _by_keys or k == "Tab"
		if not e.echo and d.key(k, e):
			get_viewport().set_input_as_handled()
		return
	# Enter and Space on a focused button press that button, unless a ring is waiting for the tap.
	if (k == "Enter" or k == " ") and focus is Btn and ring() == null:
		return
	if ring() == null and not e.echo and (k == "h" or k == "?"):
		help()
		get_viewport().set_input_as_handled()
		return
	if k == "m" and not e.echo:
		flip_sound()
		get_viewport().set_input_as_handled()
		return
	if ring() != null:
		if (k == " " or k == "Enter") and not e.echo:
			ring().press()
		get_viewport().set_input_as_handled()
		return
	if screen != null and k != "" and screen.key(k, e):
		get_viewport().set_input_as_handled()
	elif k == "Tab":
		_by_keys = true

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and ring() != null:
		ring().pause()
