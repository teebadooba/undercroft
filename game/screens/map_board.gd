class_name MapBoard
extends Control
## The floor, drawn tile by tile the way the browser version draws it. A click on a tile is passed to the map screen.

var screen: MapScreen
var hover := -1
var _t := 0.0
var _glow: GradientTexture2D

func _init(s: MapScreen) -> void:
	screen = s
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var g := Gradient.new()
	g.set_color(0, Color("ffc75266"))
	g.set_color(1, Color("ffc75200"))
	g.set_offset(0, 2.0 / 26.0)
	_glow = GradientTexture2D.new()
	_glow.gradient = g
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(0.5 + 26.0 / 64.0, 0.5)
	_glow.width = 128
	_glow.height = 128
	fit()

func _enter_tree() -> void:
	get_viewport().size_changed.connect(fit)

func _exit_tree() -> void:
	get_viewport().size_changed.disconnect(fit)

## The side of one tile, in units. Every picture pixel is a whole number of screen pixels, as many as fit the window's height.
func tile() -> float:
	var tall := 720.0
	if is_inside_tree():
		tall = get_viewport_rect().size.y
	var k := maxi(1, floori((tall - 14) * UI.scale / (Floor.HEIGHT * 16)))
	return 16.0 * k / UI.scale

func fit() -> void:
	custom_minimum_size = Vector2(Floor.WIDTH, Floor.HEIGHT) * tile() + Vector2(4, 4)
	queue_redraw()

func _process(dt: float) -> void:
	if screen.facing != null:
		_t += dt
		queue_redraw()

func _tile_at(at: Vector2) -> int:
	var t := tile()
	var x := floori((at.x - 2) / t)
	var y := floori((at.y - 2) / t)
	return y * Floor.WIDTH + x if x >= 0 and y >= 0 and x < Floor.WIDTH and y < Floor.HEIGHT else -1

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var now := _tile_at(e.position)
		if now != hover:
			hover = now
			queue_redraw()
		var run := screen.session.run
		var walkable := now >= 0 and run != null and run.floor.is_seen(Floor.at(now)) and run.floor.is_open(Floor.at(now))
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if walkable else Control.CURSOR_ARROW
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var i := _tile_at(e.position)
		if i >= 0:
			accept_event()
			screen.tap(Floor.at(i))

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		hover = -1
		queue_redraw()

## The words for the tile under the mouse.
func tip_at(at: Vector2) -> Array:
	var i := _tile_at(at - global_position)
	var run := screen.session.run
	if i < 0 or run == null:
		return []
	var p := Floor.at(i)
	var f := run.floor
	var says := ""
	var m: Variant = null
	for mark: Dictionary in f.visible_marks():
		if Core.same_pt(mark.at, p):
			m = mark
	if Core.same_pt(p, run.at):
		says = "You"
	elif m != null:
		says = Floor.mark_name(m)
		match m.kind.k:
			"foes": says += "\n%s Click once to look, and again to fight." % MapScreen.threat(m)
			"check": says += "\nA choice, and a roll of the die."
			"item": says += "\n" + Content.item(m.kind.id).text
			"chest": says += "\nHolds an item or a relic."
			"lamp": says += "\nLight it for oil, then rest or practise."
			"stairs": says += "\nThe way on. Press G when you stand here."
	elif f.is_seen(p) and Core.same_pt(p, f.start):
		says = "The way you came in."
	if says == "":
		return []
	var t := tile()
	return [says, Rect2(global_position + Vector2(2, 2) + Vector2(p.x, p.y) * t, Vector2(t, t))]

func _draw() -> void:
	var run := screen.session.run
	if run == null or run.floor == null:
		return
	var f := run.floor
	var u := tile() / 16.0
	var at := Vector2(2, 2)
	var marks := {}
	for m: Dictionary in f.visible_marks():
		marks[Floor.index(m.at)] = m
	var dark := run.is_dark()
	var gold := Color(UI.palette().y)
	for y in Floor.HEIGHT:
		for x in Floor.WIDTH:
			var p := Core.pt(x, y)
			var seen := f.is_seen(p)
			var open := f.is_open(p)
			var m: Variant = marks.get(Floor.index(p))
			var here := Rect2(at + Vector2(x, y) * 16 * u, Vector2(16, 16) * u)
			var near := Core.steps(p, run.at) <= 3 and not dark
			if not seen:
				UI.draw_fog(self, at, u, x * 16, y * 16)
			elif not open:
				draw_texture_rect(UI.picture("wall"), here, false)
			else:
				UI.draw_stones(self, at, u, x * 16, y * 16)
			if seen and m == null and Core.same_pt(p, f.start):
				draw_texture_rect(UI.picture("door"), here, false)
			if seen and not near:
				draw_rect(here, Color("0a0d1380"))
			if m != null:
				draw_texture_rect(UI.picture(MapScreen.picture_of(m)), here, false)
				var boss: bool = m.kind.k == "foes" and Content.villain(m.kind.ids[0]).get("isBoss", false)
				if boss or m.kind.get("elite", false):
					draw_rect(Rect2(here.position + Vector2(0.5, 0.5) * u, Vector2(15, 15) * u), gold, false, u)
			if Core.same_pt(p, run.at) and not dark:
				draw_texture_rect(_glow, Rect2(here.position - Vector2(24, 24) * u, Vector2(64, 64) * u), false)
	# The lamplighter last, so that no tile's glow or stone covers them.
	draw_texture_rect(UI.picture(screen.main.hero(run)), Rect2(at + Vector2(run.at.x, run.at.y) * 16 * u, Vector2(16, 16) * u), false)
	# How many stand together, and what the mouse and the player have picked out.
	var font := UI.font("mono")
	var font_size := UI.rem(0.95)
	for i: int in marks:
		var m: Dictionary = marks[i]
		if m.kind.k == "foes" and m.kind.ids.size() > 1:
			var words := str(m.kind.ids.size())
			var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			var box := Vector2(wide.x + UI.rem(0.5), UI.rem(1.19))
			var corner := at + Vector2(m.at.x + 1, m.at.y) * 16 * u - Vector2(box.x, 0)
			draw_rect(Rect2(corner, box), Color.BLACK)
			draw_string(font, corner + Vector2(UI.rem(0.25), UI.rem(0.12) + font.get_ascent(font_size)), words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
	if hover >= 0:
		var p := Floor.at(hover)
		if f.is_seen(p) and f.is_open(p):
			draw_rect(Rect2(at + Vector2(p.x, p.y) * 16 * u + Vector2(1, 1), Vector2(16, 16) * u - Vector2(2, 2)), UI.PAPER, false, 2.0)
	if screen.facing != null:
		var p: Dictionary = screen.facing.at
		draw_rect(Rect2(at + Vector2(p.x, p.y) * 16 * u + Vector2(1.5, 1.5), Vector2(16, 16) * u - Vector2(3, 3)), UI.LAMP.lerp(Color.WHITE, 0.5 - 0.5 * cos(_t * PI)), false, 3.0)
	draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), UI.EDGE, false, 2.0)
