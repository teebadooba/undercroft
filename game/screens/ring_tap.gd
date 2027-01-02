class_name RingTap
extends Control
## The closing ring. The whole window takes the click, so the eye can stay on the ring. It waits while the player is looking elsewhere.

## Gives { timing: "perfect", "good" or "miss", early: bool }.
signal done(result: Dictionary)

var main: Main
var ring: Ring
var is_block := false
var label := ""
var paused := false
var over := false
## When the ring began closing, in microseconds of the clock. It can be a little in the future.
var start := 0
var _says := ""

func _init(m: Main, r: Ring, block: bool, count_label: String) -> void:
	main = m
	ring = r
	is_block = block
	label = count_label
	_says = "Press Space or click on the white line to block" if block else "Press Space or click on the white line to hit harder"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func _ready() -> void:
	if away():
		pause()
	else:
		begin(100)

func away() -> bool:
	if main.dialog() != null:
		return true
	return DisplayServer.get_name() != "headless" and not main.test_mode and not get_window().has_focus()

## Begins the ring from its widest, `lead` milliseconds from now.
func begin(lead: int) -> void:
	paused = false
	start = Time.get_ticks_usec() + lead * 1000
	queue_redraw()

func pause() -> void:
	if over or paused:
		return
	paused = true
	queue_redraw()

func elapsed() -> float:
	return (Time.get_ticks_usec() - start) / 1000000.0

## A tap: with the ring paused it starts the ring again, otherwise it is judged.
func press() -> void:
	if paused:
		begin(600)
	else:
		finish(elapsed())

## Ends the ring. `seconds` is when the tap came, or null if none did.
func finish(seconds: Variant) -> void:
	if over:
		return
	over = true
	var result := {"timing": "miss" if seconds == null else ring.judge(seconds), "early": seconds != null and seconds < ring.seconds}
	if get_parent() != null:
		get_parent().remove_child(self)
	done.emit(result)
	queue_free()

func _process(_dt: float) -> void:
	if over or paused:
		return
	if main.dialog() != null:
		pause()
	elif elapsed() >= ring.end():
		finish(null)
	else:
		queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		press()

func _draw() -> void:
	var tone: Color = UI.STEEL if is_block else UI.LAMP
	var centre := size / 2
	# The page stays in sight, dimmed most behind the ring.
	draw_rect(Rect2(Vector2.ZERO, size), Color(UI.NIGHT, 0.35))
	for i in 12:
		draw_circle(centre, lerpf(UI.rem(26), UI.rem(12), i / 11.0), Color(UI.NIGHT, 0.09))
	var u := UI.rem(21) / 350.0
	var left := 1.0 if paused else clampf(1.0 - elapsed() / ring.seconds, 0.0, 1.0)
	# The band to land in, and the mark at its heart.
	draw_arc(centre, 64 * u, 0, TAU, 96, Color(tone, 0.3), 210.0 * ring.good / ring.seconds * u, true)
	draw_arc(centre, 64 * u, 0, TAU, 96, UI.PAPER, 4 * u, true)
	draw_arc(centre, (64 + 105 * left) * u, 0, TAU, 128, tone, 7 * u, true)
	var bold := UI.font("bold")
	var big := roundi(30 * u)
	_centred(bold, "Block" if is_block else "Hit", centre.y + (2 if label != "" else 10) * u, big, UI.PAPER)
	if label != "":
		_centred(UI.font("body"), label, centre.y + 26 * u, roundi(18 * u), UI.PAPER)
	var words := "Paused. Press Space or click to start this ring again." if paused else _says
	var font_size := UI.rem(1.7 if paused else 1.35)
	var wide := bold.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var box := Rect2(centre.x - wide.x / 2 - UI.rem(0.9), centre.y + UI.rem(10.5) + UI.rem(1.0), wide.x + UI.rem(1.8), wide.y + UI.rem(0.7))
	draw_style_box(UI.flat(Color("05080be0"), Color(0, 0, 0, 0), 0, 0.5, 0, 0), box)
	draw_string(bold, Vector2(box.position.x + UI.rem(0.9), box.position.y + UI.rem(0.35) + bold.get_ascent(font_size)), words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UI.LAMP if paused else UI.PAPER)

func _centred(font: Font, words: String, baseline: float, font_size: int, colour: Color) -> void:
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(size.x / 2 - wide / 2, baseline), words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
