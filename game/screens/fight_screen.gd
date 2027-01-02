class_name FightScreen
extends GameScreen
## A fight, shown one thing at a time. The rules are always ahead; this catches up at a pace the eye can follow.

var began: Run
## How things stood at the moment being shown.
var look: Dictionary
var line := ""
## The villain whose turn is being shown, or null.
var acting: Variant = null
var aim: Variant = null
var busy := true
var turn := 0
## How the last tap went, in words, or null.
var timed: Variant = null
## A boss, two helpers and five wordy skills do not fit a short window, so the pictures give way.
var snug := false
var fight_log: Array = []
var _boxes := {}
var _figures := {}
var _skills: Array = []
var _stack: Control

## What a villain's next move does besides damage, in words a new player can use.
static func effects(m: Dictionary) -> String:
	var out: Array = []
	if m.heavy: out.append("Timing cannot soften this. Ward can.")
	if m.exposed > 0: out.append("Makes you Exposed for %s" % Core.count(m.exposed, "turn"))
	if m.weak > 0: out.append("Makes you Weak for %s" % Core.count(m.weak, "turn"))
	if m.burn > 0: out.append("Sets %d Burn on you" % m.burn)
	if m.oil > 0: out.append("Spills %d oil" % m.oil)
	if m.ward > 0: out.append("Gains %d Ward" % m.ward)
	if m.heal > 0: out.append("Heals %d" % m.heal)
	if m.might > 0: out.append("Hits %d harder from now on" % m.might)
	if m.calls != null: out.append("Calls a %s" % Content.villain(m.calls).name)
	if m.kind == "ready": out.append("No blow this turn. The next one is big.")
	if m.kind == "rest": out.append("No blow this turn.")
	return ". ".join(out)

func _ready() -> void:
	began = session.run
	look = Fight.look(session.run)
	turn = session.run.fight.turn
	get_viewport().size_changed.connect(_resized)
	line = ", ".join(Fight.standing(session.run.fight).map(Fight.foe_name)) if session.run.fight.turn <= 1 else "Where you left off."
	say("Turn %d" % turn, "turn")
	draw()
	await wait(0.5)
	catch_up()

func _exit_tree() -> void:
	if get_viewport().size_changed.is_connected(_resized):
		get_viewport().size_changed.disconnect(_resized)

func _resized() -> void:
	if main.ring() == null:
		snug = false
		draw()

func is_idle() -> bool:
	return not busy

func say(text: String, tone: String = "") -> void:
	Log.write(fight_log, text, tone)

func target() -> Variant:
	var up := Fight.standing(session.run.fight)
	for e: Dictionary in up:
		if aim != null and e.id == aim:
			return aim
	return up[0].id if not up.is_empty() else null

func chips(x: Dictionary, extra: Array = []) -> Control:
	var out := UI.flow(0.7)
	out.alignment = FlowContainer.ALIGNMENT_CENTER
	out.custom_minimum_size.y = UI.rem(1.5)
	for c: Array in [["Ward", x.ward, "steel"], ["Burn", x.burn, "lamp"], ["Weak", x.weak, "steel"], ["Exposed", x.exposed, "blood"]]:
		if c[1] > 0:
			var l := UI.b("%s %d" % [c[0], c[1]], c[2])
			l.mouse_default_cursor_shape = Control.CURSOR_HELP
			out.add_child(UI.tip(l, UI.WORDS[c[0]]))
	for e: Variant in extra:
		if e != null:
			out.add_child(e)
	return out

func _foe_card(e: Dictionary, run: Run, ready: bool, chosen: Variant, many: bool) -> Control:
	var n := Fight.next_move(e)
	var blow := Fight.incoming(run, e)
	var boss: bool = Content.villain(e.kind).isBoss
	var attack: bool = n.kind == "attack"
	var side := effects(n)
	var down: bool = e.hp <= 0
	var is_aimed: bool = ready and chosen != null and chosen == e.id
	var card := PanelContainer.new()
	card.name = "foe-%d" % e.id
	var style := UI.flat(Color("57251f") if acting != null and acting == e.id else UI.SLATE, UI.EDGE, 2, 0.6, 0.7, 0.5)
	if acting != null and acting == e.id:
		style.border_color = UI.BLOOD
	if is_aimed:
		style.border_color = UI.LAMP
		style.set_border_width_all(4)
	card.add_theme_stylebox_override("panel", style)
	card.modulate.a = 0.35 if down else 1.0
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var id: int = e.id
	card.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and not down:
			aim = id
			draw())
	var inner := UI.stack(0.25)
	var name_row := UI.centred(UI.b(Fight.foe_name(e), "", 1.0, true))
	inner.add_child(name_row)
	var kind: Variant = Content.villain(e.kind).nature
	if kind != null and not down:
		# What sets this villain apart. Faint while broken footing has switched it off, or once a slippery one has slipped.
		var off: bool = e.broken or (kind.k == "slippery" and run.fight.slipped.has(e.id))
		var tag := UI.centred(UI.b(Content.nature_name(kind), "faint" if off else "lamp", 0.95, true))
		tag.name = "nature-%d" % e.id
		tag.mouse_default_cursor_shape = Control.CURSOR_HELP
		inner.add_child(UI.tip(tag, Content.nature_text(kind) + (" Not now." if off else "")))
	var figure := UI.sprite(e.kind, 3.0 if snug else (6.0 if boss else 5.0))
	figure.tilt = 9.0 if e.broken else 0.0
	_figures["foe-%d" % e.id] = figure
	inner.add_child(figure)
	inner.add_child(UI.bar(e.hp, e.maxHp, "blood", "Health"))
	var footing := UI.row(0.2, [UI.text("Footing", "faint", 0.85, "body", false)])
	for i in maxi(e.maxPoise, e.poise):
		var pip := ColorRect.new()
		pip.color = UI.PAPER if i < e.poise else Color("3a4650")
		pip.custom_minimum_size = Vector2(4, UI.rem(0.6))
		pip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		footing.add_child(pip)
	inner.add_child(UI.tip(footing, UI.WORDS.Footing))
	inner.add_child(chips(e))
	if down:
		inner.add_child(UI.centred(UI.text("Down", "faint", 1.5, "heavy", true)))
	elif e.broken:
		inner.add_child(UI.centred(UI.text("Off balance", "lamp", 1.5, "heavy", true)))
		inner.add_child(UI.centred(UI.p("Loses its next move. Hit it now.")))
	else:
		var words: String = n.name
		if attack:
			words = "Hits %d × %d" % [blow, n.hits] if n.hits > 1 else "Hits %d" % blow
		var next := UI.centred(UI.text(words, "blood" if attack else "steel", 1.5, "heavy", true))
		if attack:
			var late := Core.whole(blow * Fight.TIMING.block.miss)
			var perfect := Core.whole(blow * Fight.TIMING.block.perfect)
			var rest := " If your Ward stops all of a blow, nothing else it does reaches you."
			UI.tip(next, "%d damage, less your Ward. No tap softens this one.%s" % [blow, rest] if n.heavy else "%d damage%s, less your Ward. A perfect block makes it %d, a mistimed one %d.%s" % [blow, " for each blow" if n.hits > 1 else "", perfect, late, rest])
		inner.add_child(next)
		inner.add_child(UI.small("%s. " % n.name if attack else "", "faint", n.text, true))
		if side != "":
			inner.add_child(UI.centred(UI.b(side, "shadow", 1.0, true)))
	card.add_child(inner)
	if is_aimed and many:
		var mark := UI.text("Target", "lamp", 0.85, "heavy", false)
		mark.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		card.add_child(mark)
	_boxes["foe-%d" % e.id] = card
	return card

func _skill_button(entry: Dictionary, i: int, run: Run, ready: bool, aimed: Variant) -> Control:
	var f := run.fight
	var s: Dictionary = Content.strike() if entry.id == "strike" else (Content.guard_up() if entry.id == "guard" else Content.skill(entry.id))
	var level: int = entry.level
	var rest: int = f.waits.get(s.id, 0)
	var num := 0
	if s.isAttack:
		num = Fight.damage(run, s, aimed) if aimed != null else Fight.damage_shown(run, s)
	var oil := Fight.oil_cost(run, s)
	var value := ""
	var slips: bool = s.isAttack and aimed != null and s.target == "one" and Fight.will_slip(f, aimed)
	if num > 0:
		value = "%d%s" % [num, "×%d" % s.hits if s.hits > 1 else ""]
	elif s.ward[level - 1] > 0:
		value = "+%d" % s.ward[level - 1]
	elif s.burn[level - 1] > 0:
		value = "%d" % s.burn[level - 1]
	var plain: float = Fight.plain_damage(run, s, level, aimed) if s.isAttack and num > 0 else 0.0
	var price := Fight.cost(run, s)
	var taps: Dictionary = Fight.TIMING.sharp if s.trick != null and s.trick.k == "sharpTiming" else Fight.TIMING.hit
	var why := ""
	if rest > 0:
		why = "Ready in %s." % Core.count(rest, "turn")
	elif f.effort < price:
		why = "Not enough effort left this turn."
	elif run.oil < oil:
		why = "Not enough oil."
	var btn := Btn.new("")
	btn.name = "skill-%s" % s.id
	btn.tone = s.school
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := UI.row(0.35, [UI.key(str(i + 1)), UI.skill_icon(s, 1.3), UI.grow(UI.b(s.name, "", 1.0, true)), UI.text(value, "", 1.3, "heavy", false)])
	var cost := "Ready in %s. " % Core.count(rest, "turn") if rest > 0 else "%s%s. " % ["Free" if price == 0 else "%d effort" % price, ", %d oil" % oil if oil > 0 else ""]
	var body := UI.stack(0.1, [head, UI.small(cost, "steel" if rest > 0 else "paper", Content.skill_text(s, level))])
	btn.put(UI.grow(body))
	btn.disabled = not ready or not Fight.can_use(run, s)
	btn.pressed.connect(use.bind(s))
	btn.restyle()
	if ready:
		var words := UI.skill_tip(s, level)
		if plain > 0:
			var lands := func(x: float) -> int: return Fight.after_nature(f, aimed, Core.whole(x)) if aimed != null else Core.whole(x)
			words += "\n\nOn time %d, perfect %d, mistimed %d%s." % [lands.call(plain), lands.call(plain * taps.perfect), lands.call(plain * taps.miss), " for each hit" if s.hits > 1 else ""]
		if slips:
			words += " %s is slippery: the first hit on it this turn lands for half." % Fight.foe_name(aimed)
		if why != "":
			words += "\n\n" + why
		UI.tip(btn, words)
	return btn

func skills_now() -> Array:
	return [{"id": "strike", "level": 1}, {"id": "guard", "level": 1}] + session.run.skills

func draw() -> void:
	var run := session.run
	if run == null or run.fight == null:
		return
	var f := run.fight
	var chosen: Variant = target()
	var aimed: Variant = Fight.foe(f, chosen) if chosen != null else null
	var ready := not busy and run.stage == "fight"
	_boxes = {}
	_figures = {}
	var shown: Array = look.foes.filter(func(e: Dictionary) -> bool: return e.hp > 0 or (acting != null and acting == e.id) or e.get("fell", false))
	var foes := Shelf.new(1, 0.7, maxi(1, shown.size()))
	foes.most = UI.rem(26)
	for e: Dictionary in shown:
		foes.put(_foe_card(e, run, ready, chosen, shown.size() > 1))

	var said := UI.centred(UI.text(line, "", 1.3, "bold", true))
	said.name = "line"
	said.custom_minimum_size.y = UI.rem(1.8)

	var you_figure := UI.sprite(main.hero(run), 2.4)
	_figures["you"] = you_figure
	var you := UI.card(null, [UI.row(0.8, [you_figure, UI.grow(UI.row(0.6, [UI.bar(look.hp, run.max_hp(), "blood", "You", UI.WORDS.Health), UI.bar(run.oil, run.max_oil(), "lamp", "Lamp oil", UI.WORDS.Oil)]))])])
	you.name = "you"
	_boxes["you"] = you

	var dots := UI.row(0.25)
	for i in maxi(Fight.effort_rule(run).get("base", 3), f.effort):
		dots.add_child(Dot.new(i < f.effort))
	var more: Array = [
		UI.b("Next %s will miss" % Core.count(f.evade, "hit")) if f.evade > 0 else null,
		UI.b("Echo: next skill happens twice", "moss") if f.echo else null,
		UI.b("Next attack +%d%%" % f.nextHit, "lamp") if f.nextHit > 0 else null,
		UI.b("Stoke +%d" % f.stoke) if f.stoke > 0 else null]
	var can_item := false
	for i in run.items.size():
		can_item = can_item or run.can_use_item(i)
	var items := UI.button("Items %d" % run.items.size(), bag, "Q")
	items.name = "items"
	items.disabled = not ready or not can_item
	var end := UI.button("End turn", end_turn, "Enter", "main")
	end.name = "end-turn"
	end.disabled = not ready
	var rule := Fight.effort_rule(run)
	var rule_words := "Effort is what skills cost. It comes back every turn.\n\n%s: %s" % [rule.name, rule.text]
	var burn: Btn = null
	if rule.k == "oil":
		var oil_price := Fight.effort_price(run)
		burn = UI.button("+1 effort, %d oil" % oil_price if oil_price > 0 else "Lamp burned enough", buy_effort, "E")
		burn.name = "buy-effort"
		burn.disabled = not ready or not Fight.can_buy_effort(run)
		UI.tip(burn, "%s. %s" % [rule.name, rule.text])
	var effort := UI.row(0.6, [UI.tip(UI.b("Effort"), rule_words), dots, UI.tip(UI.text(_rule_now(rule, f), "lamp", 1.0, "body", false), rule_words), UI.text("Turn %d" % turn, "faint", 1.0, "body", false),
		UI.grow(chips({"ward": look.ward, "burn": f.burn, "weak": f.weak, "exposed": f.exposed}, more)), burn, items, end])

	_skills = skills_now()
	var buttons := Shelf.new(13.5, 0.5)
	buttons.name = "skills"
	for i in _skills.size():
		buttons.put(_skill_button(_skills[i], i, run, ready, aimed))

	_stack = UI.stack(0.5, [foes, said, you, effort, buttons])
	_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var log := Log.new(fight_log, "What happened")
	log.custom_minimum_size = Vector2(UI.rem(15.5), maxf(UI.rem(9), size.y - UI.rem(4.8)))
	log.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var scroll := page(UI.row(0.8, [_stack, log]), [[UI.range_text(_skills.size()), "Skill"], ["Tab", "Next target"], ["Space", "Ring"], ["Q", "Item"]] + ([["E", "Burn oil"]] if rule.k == "oil" else []) + [["Enter", "End turn"]])
	if not snug:
		var stack := _stack
		After.frames(self, 2, func() -> void:
			if not snug and is_instance_valid(stack) and stack.get_combined_minimum_size().y > scroll.size.y - UI.rem(3.9):
				snug = true
				draw())

## A small diamond for one effort.
class Dot extends Control:
	var on := false

	func _init(lit: bool) -> void:
		on = lit
		custom_minimum_size = Vector2(UI.rem(1.2), UI.rem(1.2))
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size / 2
		var r := UI.rem(1.2) * 0.75 * 0.7071
		var shape := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
		draw_colored_polygon(shape, UI.LAMP if on else Color.BLACK)
		shape.append(shape[0])
		draw_polyline(shape, UI.LAMP if on else UI.EDGE, 2.0, true)

# Choosing

## Does one thing in the fight, then plays back what came of it.
func choose(change: Callable, what: String) -> void:
	if busy:
		return
	busy = true
	look = Fight.look(session.run)
	if what != "":
		say(what, "steel")
	session.act(change)
	catch_up()

func use(s: Dictionary) -> void:
	if busy:
		return
	var run := session.run
	var rest: int = run.fight.waits.get(s.id, 0)
	if Fight.can_use(run, s):
		var t: Variant = target()
		line = "You use %s." % s.name
		choose(func(r: Run) -> void: Fight.use(r, s, t), line)
		return
	line = "%s is ready in %s." % [s.name, Core.count(rest, "turn")] if rest > 0 else "Not enough %s for %s." % ["effort" if run.fight.effort < Fight.cost(run, s) else "oil", s.name]
	main.sfx.play("miss")
	draw()

## Burns oil for one more effort, for the character who can.
func buy_effort() -> void:
	if busy:
		return
	if Fight.can_buy_effort(session.run):
		line = "You turn the lamp up."
		choose(func(r: Run) -> void: Fight.buy_effort(r), line)
		return
	if Fight.effort_rule(session.run).k == "oil":
		line = "Not enough oil for more effort." if Fight.effort_price(session.run) > 0 else "The lamp has burned enough this turn."
		main.sfx.play("miss")
		draw()

## A few words on where the character's own effort rule stands right now.
static func _rule_now(rule: Dictionary, f: Dictionary) -> String:
	match rule.k:
		"keep": return "%s: unspent effort is kept" % rule.name
		"oil": return rule.name
		"peal": return "%s +%d" % [rule.name, f.peal]
		"third":
			var left: int = 2 - f.usedNow % 3
			return "%s: next skill is free" % rule.name if left == 0 else "%s: free after %s" % [rule.name, Core.count(left, "skill")]
	return ""

func end_turn() -> void:
	if not busy:
		line = ""
		choose(func(r: Run) -> void: Fight.end_turn(r), "You end your turn.")

func bag() -> void:
	var run := session.run
	var any := false
	for i in run.items.size():
		any = any or run.can_use_item(i)
	if busy or not any:
		return
	var pick := func(i: int, close: Callable) -> void:
		close.call()
		var t: Variant = target()
		var name: String = Content.item(session.run.items[i]).name
		choose(func(r: Run) -> void: Fight.use_item(r, i, t), "You use the %s." % name)
	var d := main.open_dialog("Use an item", func(_fill: Callable, close: Callable) -> Array:
		var out: Array = []
		for i in session.run.items.size():
			if session.run.can_use_item(i):
				var item: Dictionary = Content.item(session.run.items[i])
				var row := UI.choice(str(i + 1), item.name, item.text, "", pick.bind(i, close), null, UI.sprite(item.id, 2))
				row.name = "item-%d" % i
				out.append(row)
		return out)
	d.on_key = func(k: String) -> bool:
		if k.is_valid_int() and k.to_int() >= 1 and k.to_int() <= session.run.items.size() and session.run.can_use_item(k.to_int() - 1):
			pick.call(k.to_int() - 1, d.close)
			return true
		return false

# Playing it back

func fly(on: String, text: String, tone: String = "", large: bool = false) -> void:
	var box: Variant = _boxes.get(on)
	if box != null and is_instance_valid(box) and box.is_inside_tree():
		main.fx.fly(on, box.get_global_rect(), text, tone, large, on == "you", main.fast)

func jolt(on: String, how: String) -> void:
	var figure: Variant = _figures.get(on)
	if figure == null or not is_instance_valid(figure):
		return
	var t: Tween = figure.create_tween()
	if how == "hit":
		var step := 0.24 / main.fast / 3
		figure.glow = 4.0
		t.tween_property(figure, "nudge", Vector2(9, 0), step)
		t.tween_property(figure, "nudge", Vector2(-7, 0), step)
		t.parallel().tween_property(figure, "glow", 1.0, step)
		t.tween_property(figure, "nudge", Vector2.ZERO, step)
	else:
		var step := 0.42 / main.fast / 3
		t.tween_property(figure, "nudge", Vector2(0, -8), step)
		t.tween_property(figure, "nudge", Vector2(0, 16), step)
		t.tween_property(figure, "nudge", Vector2.ZERO, step)

## Plays back what happened, then asks for the next tap, or hands the turn over, or leaves.
func catch_up() -> void:
	busy = true
	for m: Dictionary in session.take_moments():
		await show_moment(m)
	var run := session.run
	var f := run.fight
	look = Fight.look(run)
	timed = null
	if run.stage != "fight":
		var lost := run.stage == "over" and not run.won
		line = "The lamp goes out." if lost else "The way is clear."
		if not lost:
			main.write("Beat %s." % ", ".join(began.fight.foes.map(Fight.foe_name)), "moss")
		main.compare(began, run)
		draw()
		await wait(0.9)
		session.turn_page()
		main.show_page()
		return
	if f.swing == null and f.blow == null:
		acting = null
		line = "Your turn. Use your effort, then end the turn."
		busy = false
		draw()
		return
	var is_block: bool = f.blow != null
	var ring: Ring = Ring.waiting(run, session.settings.slow) if session.settings.timing else null
	# Without timing, and for blows that timing cannot soften, there is nothing to tap.
	if ring == null:
		if is_block and Fight.next_move(Fight.foe(f, f.blow.foe)).heavy:
			line = "Too heavy to block! Only Ward helps."
		draw()
		await wait(0.35)
		settle("good", is_block)
		return
	draw()
	var x: Dictionary = f.swing if f.swing != null else f.blow
	var tap: Dictionary = await main.open_ring(ring, is_block, "%d of %d" % [x.of - x.left + 1, x.of] if x.of > 1 else "").done
	var timing: String = tap.timing
	timed = ("too early" if tap.early else "too late") if timing == "miss" else timing
	var on := "you"
	if not is_block:
		var struck: Variant = Fight.foe(f, f.swing.target) if f.swing.target != null else null
		on = "foe-%d" % (f.swing.target if struck != null and struck.hp > 0 else target())
	var words: String = {"miss": "Too early" if tap.early else "Too late", "good": "On time", "perfect": "Perfect block!" if is_block else "Perfect hit!"}[timing]
	fly(on, words, {"miss": "faint", "good": "", "perfect": "lamp"}[timing], timing == "perfect")
	main.sfx.play("miss" if timing == "miss" else ("perfect" if timing == "perfect" else ("block" if is_block else "hit")))
	settle(timing, is_block)

func settle(timing: String, is_block: bool) -> void:
	session.act(func(r: Run) -> void:
		if is_block:
			Fight.block(r, timing)
		else:
			Fight.land(r, timing))
	catch_up()

func show_moment(m: Dictionary) -> void:
	var b: Dictionary = m.beat
	var l: Dictionary = m.look
	var one := func(id: int) -> Dictionary:
		for e: Dictionary in l.foes:
			if e.id == id:
				return e
		return {}
	var name := func(id: int) -> String: return Fight.foe_name(one.call(id))
	var how := " (%s)" % timed if timed != null else ""
	var pause := 0.4
	var moved: Array = []
	look = l
	match b.k:
		"foeHurt":
			var perfect: bool = b.get("timing") == "perfect"
			fly("foe-%d" % b.id, "−%d" % b.n, "lamp" if perfect else "", true)
			say("%s takes %d%s." % [name.call(b.id), b.n, how if b.get("timing") != null else ""], "lamp" if perfect else "")
			if timed == null:
				main.sfx.play("hit")
			moved = ["foe-%d" % b.id, "hit"]
			pause = 0.32
		"foeBurned":
			fly("foe-%d" % b.id, "Burn −%d" % b.n, "lamp", true)
			line = "%s burns." % name.call(b.id)
			say("%s burns for %d." % [name.call(b.id), b.n], "lamp")
			main.sfx.play("burn")
			moved = ["foe-%d" % b.id, "hit"]
		"foeShielded":
			fly("foe-%d" % b.id, "Ward", "steel")
			say("%s gains Ward." % name.call(b.id) if acting != null and acting == b.id else "%s's Ward takes the hit." % name.call(b.id))
			main.sfx.play("ward")
		"foeDown":
			one.call(b.id)["fell"] = true
			line = "%s goes down." % name.call(b.id)
			say(line, "moss")
			main.sfx.play("down")
			pause = 0.55
		"foeBroken":
			fly("foe-%d" % b.id, "Footing broken!", "lamp", true)
			line = "%s loses its footing and its next move." % name.call(b.id)
			say(line, "lamp")
			main.sfx.play("break")
			pause = 0.75
		"foeUp":
			acting = b.id
			line = "%s finds its feet." % name.call(b.id)
			say(line)
			pause = 0.7
		"foeActs":
			acting = b.id
			timed = null
			var n := Fight.next_move(one.call(b.id))
			line = "%s: %s" % [name.call(b.id), n.name]
			say("%s.%s" % [line, "" if n.kind == "attack" else " %s." % effects(n)])
			moved = ["foe-%d" % b.id, "lunge"]
			pause = 0.6 if n.kind == "attack" else 0.9
		"foeSlipped":
			fly("foe-%d" % b.id, "Grazed", "steel")
			say("%s slips half of the first hit." % name.call(b.id), "steel")
		"barbed":
			if b.n > 0:
				fly("you", "Barbs −%d" % b.n, "blood", true)
				say("%s's barbs cost you %d." % [name.call(b.id), b.n], "blood")
				main.sfx.play("hurt")
				moved = ["you", "hit"]
			else:
				say("Your Ward turns %s's barbs." % name.call(b.id), "moss")
			pause = 0.3
		"foeAngry":
			fly("foe-%d" % b.id, "Angry!", "blood", true)
			line = "%s changes its habits." % name.call(b.id)
			say(line, "blood")
			main.sfx.play("break")
			pause = 1.1
		"joined":
			line = "%s joins in." % name.call(b.id)
			say(line, "blood")
			main.sfx.play("door")
			pause = 0.8
		"hurt":
			fly("you", "−%d" % b.n, "blood", true)
			say("You take %d%s." % [b.n, how], "blood")
			main.sfx.play("hurt")
			moved = ["you", "hit"]
			main.fx.hurt(main.fast)
			pause = 0.45
		"burned":
			fly("you", "Burn −%d" % b.n, "blood", true)
			line = "You are burning."
			say("You burn for %d." % b.n, "blood")
			main.sfx.play("burn")
			pause = 0.6
		"warded":
			fly("you", "+%d Ward" % b.n, "steel")
			say("You gain %d Ward." % b.n)
			main.sfx.play("ward")
			pause = 0.3
		"blocked":
			fly("you", "Ward held", "steel", true)
			say("Your Ward takes all of it%s." % how, "moss")
			main.sfx.play("block")
		"evaded":
			fly("you", "It misses you", "moss", true)
			say("The blow misses you.", "moss")
			pause = 0.5
		"healed":
			fly("you", "+%d health" % b.n, "moss")
			say("You heal %d." % b.n, "moss")
			main.sfx.play("heal")
		"oil":
			fly("you", "+%d oil" % b.n if b.n > 0 else "−%d oil" % -b.n, "lamp")
			say("You gain %d oil." % b.n if b.n > 0 else "You lose %d oil." % -b.n, "lamp")
			pause = 0.25
		"effort":
			fly("you", "+%d effort" % b.n, "lamp")
			say("You gain %d effort." % b.n, "lamp")
			pause = 0.3
		"saved":
			line = "Not yet. You get back up."
			say(line, "moss")
			main.sfx.play("heal")
			pause = 1.2
		"yourTurn":
			acting = null
			turn += 1
			timed = null
			say("Turn %d" % turn, "turn")
			pause = 0.15
	draw()
	if not moved.is_empty():
		jolt(moved[0], moved[1])
	await wait(pause)

func key(k: String, e: InputEventKey) -> bool:
	if e.echo:
		return true
	if k.is_valid_int() and k.to_int() >= 1 and k.to_int() <= skills_now().size():
		var entry: Dictionary = skills_now()[k.to_int() - 1]
		use(Content.strike() if entry.id == "strike" else (Content.guard_up() if entry.id == "guard" else Content.skill(entry.id)))
	elif k == "Enter":
		end_turn()
	elif k == "q":
		bag()
	elif k == "e":
		buy_effort()
	elif k == "Tab" or k == "ArrowRight" or k == "ArrowLeft":
		var up := Fight.standing(session.run.fight)
		var now: Variant = target()
		var i := 0
		for j in up.size():
			if up[j].id == now:
				i = j
		var by := up.size() - 1 if k == "ArrowLeft" or e.shift_pressed else 1
		if not up.is_empty():
			aim = up[(i + by) % up.size()].id
		if not busy:
			draw()
	else:
		return k == " "
	return true
