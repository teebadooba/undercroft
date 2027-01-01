class_name CheckScreen
extends GameScreen
## Something odd: a choice of ways, the odds of each, and a roll of the die.

var lamp_close := false
var rolling := false
var entry: Dictionary

func _ready() -> void:
	entry = session.run.check_entry()
	if session.run.check.result != null:
		settled()
	else:
		choices()

func is_idle() -> bool:
	return not rolling

func _head() -> Array:
	return [UI.vitals(session.run), UI.row(0.6, [UI.sprite("check", 3), UI.grow(UI.h1(entry.title))]), UI.p(entry.text)]

func put(keys: Array, kids: Array) -> void:
	page(UI.stack(0.7, _head() + kids), keys, 46.0)

## A black square with the number rolled.
func die(words: String, colour: Color = UI.PAPER) -> Control:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(UI.rem(5.5), UI.rem(5.5))
	box.add_theme_stylebox_override("panel", UI.flat(colour, colour, 0, 0.8, 0, 0))
	var l := UI.centred(UI.text(words, "ink", 3.0, "heavy", false))
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", Color("17131c"))
	l.name = "number"
	box.add_child(l)
	return box

func choices() -> void:
	var run := session.run
	var kids: Array = []
	var closer := UI.choice("L", "Hold the lamp closer: %s" % ("yes" if lamp_close else "no"), "Spend %d oil for +%d on the die" % [Run.LAMP_OIL, Run.LAMP_BONUS], "", toggle, "lamp" if lamp_close else null)
	closer.name = "closer"
	closer.disabled = run.oil < Run.LAMP_OIL
	kids.append(closer)
	for i in entry.ways.size():
		var way: Dictionary = entry.ways[i]
		var odds := roundi(run.odds(way, lamp_close) * 100)
		var btn := Btn.new("")
		btn.name = "way-%d" % i
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.row.add_theme_constant_override("separation", UI.rem(0.7))
		btn.put(UI.key(str(i + 1)))
		var words := UI.stack(0.1, [UI.b(way.label, "", 1.0, true)])
		if way.oil > 0:
			words.add_child(UI.p("Costs %d oil" % way.oil, "lamp"))
		words.add_child(UI.p(("If it works: " if way.bad != null else "") + way.good.summary, "moss" if way.bad != null else "faint"))
		if way.bad != null:
			words.add_child(UI.p("If not: " + way.bad.summary, "blood"))
		btn.put(UI.grow(words))
		if way.ability != null:
			var chance := UI.text("%d%%" % odds, "moss" if odds >= 60 else ("lamp" if odds >= 40 else "blood"), 1.6, "heavy", false)
			chance.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			var with := UI.text("%s +%d" % [Content.ability_name(way.ability), run.bonus(way, lamp_close)], "faint", 1.0, "body", false)
			with.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			btn.put(UI.middle(UI.stack(0.0, [chance, with])))
		else:
			btn.put(UI.text("No roll", "faint", 1.0, "body", false))
		btn.disabled = not run.can_try(way, lamp_close)
		btn.pressed.connect(attempt.bind(i))
		kids.append(btn)
	put([[UI.range_text(entry.ways.size()), "Pick a way"], ["L", "Lamp closer"]], kids)

func toggle() -> void:
	if session.run.oil >= Run.LAMP_OIL and session.run.check.result == null and not rolling:
		lamp_close = not lamp_close
		main.sfx.play("menu")
		choices()

func attempt(i: int) -> void:
	var run := session.run
	if rolling or run.check.result != null or not run.can_try(entry.ways[i], lamp_close):
		return
	var close := lamp_close
	main.change(func(r: Run) -> void: r.attempt(i, close))
	var result: Dictionary = session.run.check.result
	if result.die != null:
		rolling = true
		main.sfx.play("dice")
		var cube := die("")
		put([], [UI.b(entry.ways[i].label, "lamp", 1.0, true), UI.row(0.6, [cube, UI.h1("Rolling", "", false)])])
		for n in 10:
			(cube.get_node("number") as Label).text = str(1 + randi() % 20)
			await wait(0.05 + n * 0.012)
		main.sfx.play("heal" if result.passed else "miss")
		rolling = false
	settled()

func settled() -> void:
	var r: Dictionary = session.run.check.result
	var way: Dictionary = entry.ways[r.way]
	var outcome: Dictionary = session.run.check_outcome()
	var tone := "moss" if r.passed else "blood"
	var kids: Array = [UI.b(way.label, "lamp", 1.0, true)]
	if r.die != null:
		kids.append(UI.row(0.6, [die(str(r.die), UI.tone(tone)), UI.grow(UI.stack(0.1, [UI.h1("It works" if r.passed else "It does not work"),
			UI.p("%d on the die + %d = %d, needed %d" % [r.die, r.bonus, r.die + r.bonus, way.target], "faint")]))]))
	kids.append(UI.p(outcome.text))
	kids.append(UI.b(outcome.summary, tone, 1.0, true))
	var on := UI.button("Go on", go_on, "Enter", "main")
	on.name = "go-on"
	on.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	kids.append(on)
	put([["Enter", "Go on"]], kids)

func go_on() -> void:
	var r: Variant = session.run.check.result if session.run.check != null else null
	if r == null or rolling:
		return
	var way: Dictionary = entry.ways[r.way]
	main.write("%s: %s.%s" % [entry.title, way.label, "" if r.die == null else (" It worked." if r.passed else " It did not work.")], "" if r.passed else "blood")
	main.act(func(x: Run) -> void: x.finish_check())

func key(k: String, e: InputEventKey) -> bool:
	if rolling:
		return true
	if session.run.check.result != null:
		if (k == "Enter" or k == " ") and not e.echo:
			go_on()
			return true
		return false
	if e.echo:
		return true
	if k == "l":
		toggle()
	elif k.is_valid_int() and k.to_int() >= 1 and k.to_int() <= entry.ways.size():
		attempt(k.to_int() - 1)
	else:
		return false
	return true
