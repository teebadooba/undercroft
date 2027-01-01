class_name MapScreen
extends GameScreen
## The map: walking the floor, meeting what is on it, and the way down.

const WAYS := {"ArrowUp": [0, -1], "w": [0, -1], "ArrowDown": [0, 1], "s": [0, 1], "ArrowLeft": [-1, 0], "a": [-1, 0], "ArrowRight": [1, 0], "d": [1, 0]}

## A villain that was picked out. Walking into a fight always takes a second press.
var facing: Variant = null
## Counts walks, so that a walk knows when another has taken over. `walking` is 0 when standing still.
var walking := 0
var _walks := 0
var leaving := false
var board: MapBoard
var side: VBoxContainer

static func picture_of(m: Dictionary) -> String:
	match m.kind.k:
		"foes": return m.kind.ids[0]
		"item": return "item"
	return m.kind.k

static func threat(m: Dictionary) -> String:
	var ids: Array = m.kind.ids
	if ids.any(func(id: String) -> bool: return Content.villain(id).isBoss):
		return "Guards the stairs. Be ready."
	if m.kind.elite:
		return "Tougher than most. Drops a relic."
	return "Alone." if ids.size() == 1 else "%d of them." % ids.size()

func _ready() -> void:
	var frame := Column.new(82.0, 1.0, 5.0 / UI.REM, 9.0 / UI.REM)
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	board = MapBoard.new(self)
	board.name = "board"
	side = UI.stack(0.5)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var both := UI.row(1.2, [board, side])
	frame.add_child(both)
	add_child(frame)
	if main.journal.is_empty():
		var run := session.run
		main.write("Floor %d, %s" % [run.floor_number, Content.floor_name(run.floor_number)], "turn")
		main.write(run.note if run.note != null and run.note != "" else "You go on from where you left off.")
	draw()

func is_idle() -> bool:
	return walking == 0 and not leaving

func foe_at(p: Dictionary) -> Variant:
	for m: Dictionary in session.run.floor.visible_marks():
		if Core.same_pt(m.at, p) and Floor.is_foe(m):
			return m
	return null

## The nearest villain, when there is nowhere new to go without a fight.
func in_the_way() -> Variant:
	var run := session.run
	var f := run.floor
	if f.way_on(run.at) != null or (f.is_seen(f.stairs) and (Core.same_pt(run.at, f.stairs) or f.path(run.at, f.stairs) != null)):
		return null
	var best: Variant = null
	var least := 0
	for m: Dictionary in f.visible_marks():
		if Floor.is_foe(m):
			var path: Variant = f.path(run.at, m.at)
			if path != null and path.size() > 0 and (best == null or path.size() < least):
				best = m
				least = path.size()
	return best

func draw() -> void:
	main.hide_tip()
	board.queue_redraw()
	for c: Node in side.get_children():
		side.remove_child(c)
		c.queue_free()
	var run := session.run
	var f := run.floor
	var way: Variant = f.way_on(run.at)
	var block: Variant = in_the_way()
	var to_stairs: bool = f.is_seen(f.stairs) and f.path(run.at, f.stairs) != null and not f.path(run.at, f.stairs).is_empty()
	var hint := "Find the stairs down. Each step burns 1 oil."
	if run.is_dark():
		hint = "Your lamp is out. Villains hit harder, and something may find you."
	elif run.can_descend():
		hint = "You are at the stairs. Going down gives back 15 oil."
	elif block != null:
		hint = "Something stands between you and the rest of this floor."
	elif run.oil <= 15:
		hint = "Your lamp is low. Look for the stairs or the unlit lamp."

	var embers := UI.b(Core.count(run.embers, "ember"), "lamp")
	UI.tip(embers, "Embers. You are paid these when the run ends, however it ends.")
	side.add_child(UI.row(0.6, [UI.grow(UI.stack(0.0, [UI.b("Floor %d of %d" % [run.floor_number, Content.LAST_FLOOR], "lamp"), UI.h1(Content.floor_name(run.floor_number))])), embers]))
	side.add_child(UI.vitals(run))
	if facing != null:
		var pictures := UI.row(0.3)
		for id: String in facing.kind.ids:
			pictures.add_child(UI.sprite(id, 3))
		var card := UI.card(null, [UI.row(0.6, [pictures, UI.grow(UI.stack(0.1, [UI.b(Floor.mark_name(facing), "", 1.0, true), UI.p(threat(facing), "faint")])), UI.middle(UI.button("Fight", fight_it, "Enter", "danger"))])])
		card.name = "facing"
		side.add_child(card)
	else:
		var note := UI.p(hint, "lamp" if run.is_dark() or run.oil <= 15 else "", 1.08)
		note.name = "note"
		note.custom_minimum_size.y = UI.rem(2.8)
		side.add_child(note)

	var buttons := UI.flow(0.6)
	if run.can_descend():
		buttons.add_child(_named("descend", UI.button("Go down the stairs", descend, "G", "main")))
	if way != null:
		buttons.add_child(_named("explore", UI.button("Explore", explore, "E")))
	elif block != null and facing == null:
		buttons.add_child(UI.button("Face it", explore, "E"))
	if not run.can_descend() and to_stairs:
		buttons.add_child(_named("stairs", UI.button("Walk to the stairs", stairs, "T")))
	buttons.add_child(_named("pack", UI.button("Pack %d/%d" % [run.items.size(), run.pocket()], pack, "P")))
	buttons.add_child(UI.tip(UI.button("Guild", leave, "Esc"), "Back to the Guild. Your run is kept, and you can go on with it."))
	side.add_child(buttons)

	var skills := UI.flow(0.35)
	for s: Dictionary in run.skills:
		var skill: Dictionary = Content.skill(s.id)
		skills.add_child(UI.chip(UI.skill_icon(skill), "%s %d" % [skill.name, s.level], UI.skill_tip(skill, s.level)))
	side.add_child(skills)
	if not run.relics.is_empty() or not run.items.is_empty():
		var held := UI.flow(0.35)
		for id: String in run.relics:
			held.add_child(UI.chip(UI.sprite("relic", 1.5), Content.relic(id).name, "Relic: %s\n%s" % [Content.relic(id).name, Content.relic(id).text]))
		for id: String in run.items:
			held.add_child(UI.chip(UI.sprite(id, 1.5), Content.item(id).name, "Item: %s\n%s" % [Content.item(id).name, Content.item(id).text]))
		side.add_child(held)
	side.add_child(Log.new(main.journal, "What happened"))
	var legend := UI.flow(0.8, [UI.text("Gold frame: hardened, or a boss", "faint", 0.95, "body", false)])
	for entry: Array in [["check", "A choice"], ["chest", "Chest"], ["item", "Item"], ["lamp", "Unlit lamp"], ["stairs", "Stairs"]]:
		legend.add_child(UI.row(0.3, [UI.sprite(entry[0], 1), UI.text(entry[1], "faint", 0.95, "body", false)]))
	side.add_child(legend)
	side.add_child(keybar([[["Arrows", "WASD"], "Move"], ["Click", "Walk there"]], true))

func _named(id: String, c: Control) -> Control:
	c.name = id
	return c

## Walks a path a step at a time, stopping for anything met on the way.
func follow(path: Array) -> void:
	_walks += 1
	var mine := _walks
	walking = mine
	facing = null
	for p: Dictionary in path:
		var stop := [false]
		main.change(func(run: Run) -> void: stop[0] = run.step(p))
		main.sfx.play("step")
		draw()
		if session.run == null or session.run.stage != "map":
			leaving = true
			walking = 0
			main.sfx.play("door")
			await wait(0.45)
			session.turn_page()
			main.show_page()
			return
		await wait(0.11)
		if stop[0] or walking != mine:
			break
	if walking == mine:
		walking = 0

func tap(p: Dictionary) -> void:
	if leaving:
		return
	if walking != 0:  # A click while walking stops the walk.
		walking = 0
		return
	var run := session.run
	var foe: Variant = foe_at(p)
	var path: Variant = run.floor.path(run.at, p)
	if foe != null:
		if facing != null and facing.id == foe.id:
			fight_it()
			return
		facing = foe if path != null else null
		draw()
		return
	if path != null:
		follow(path)
	elif facing != null:
		facing = null
		draw()

func fight_it() -> void:
	if facing != null and walking == 0 and not leaving:
		var path: Variant = session.run.floor.path(session.run.at, facing.at)
		if path != null:
			follow(path)

func explore() -> void:
	if walking != 0 or leaving:
		return
	var way: Variant = session.run.floor.way_on(session.run.at)
	if way != null:
		follow(way)
	else:
		facing = in_the_way()
		draw()

func stairs() -> void:
	if walking == 0 and not leaving:
		tap(session.run.floor.stairs)

func descend() -> void:
	if walking != 0 or leaving or not session.run.can_descend():
		return
	var n := session.run.floor_number + 1
	main.write("Floor %d, %s" % [n, Content.floor_name(n)], "turn")
	main.change(func(r: Run) -> void: r.descend())
	main.sfx.play("descend")
	main.show_page()

func leave() -> void:
	if not leaving:
		walking = 0
		session.leave()
		main.show_page()

func pack() -> void:
	if walking != 0 or leaving:
		return
	main.open_dialog("Your pack", func(fill: Callable, close: Callable) -> Array:
		var run := session.run
		var out: Array = []
		var abilities := ", ".join(Content.ABILITIES.map(func(a: String) -> String: return "%s +%d" % [Content.ability_name(a), run.abilities[a]]))
		out.append(UI.row(0.6, [UI.grow(UI.p("In checks: " + abilities)), UI.button("Give up this run", func() -> void:
			close.call()
			main.ask("Give up this run?", "This ends the run here, on floor %d. You keep the embers you earned, and lose the skills, relics and items." % run.floor_number, "Give up", func() -> void:
				session.act(func(r: Run) -> void: r.give_up())
				session.turn_page()
				main.show_page()), "", "danger")]))
		out.append(UI.h2("Items, %d of %d" % [run.items.size(), run.pocket()]))
		if run.items.is_empty():
			out.append(UI.p("Nothing in your pocket yet.", "faint"))
		for i in run.items.size():
			var item: Dictionary = Content.item(run.items[i])
			var extra: Control
			if run.can_use_item(i):
				extra = UI.button("Use", func() -> void:
					main.change(func(r: Run) -> void: r.use_on_map(i))
					main.sfx.play("heal")
					draw()
					fill.call(), "", "main")
			else:
				extra = UI.text("In a fight" if item.worksInFight else "", "faint", 1.0, "body", false)
			out.append(UI.plate(item.name, item.text, "", null, extra, UI.sprite(item.id, 2)))
		out.append(UI.h2("Skills, %d of %d" % [run.skills.size(), Run.SLOTS]))
		for s: Dictionary in run.skills:
			var skill: Dictionary = Content.skill(s.id)
			out.append(UI.plate(skill.name, "%s %s" % [Content.skill_text(skill, s.level), UI.cost_text(skill)], "Level %d" % s.level, skill.school, null, UI.skill_icon(skill, 2)))
		out.append(UI.h2("Relics, %d" % run.relics.size()))
		if run.relics.is_empty():
			out.append(UI.p("Hardened villains, bosses and some chests give relics.", "faint"))
		for id: String in run.relics:
			out.append(UI.plate(Content.relic(id).name, Content.relic(id).text, "", null, null, UI.sprite("relic", 2)))
		return out, true)

func key(k: String, e: InputEventKey) -> bool:
	if WAYS.has(k):
		if walking != 0 or leaving:
			return true
		var run := session.run
		var p := Core.pt(run.at.x + WAYS[k][0], run.at.y + WAYS[k][1])
		if not Floor.holds(p) or not run.floor.is_open(p):
			return true
		var foe: Variant = foe_at(p)
		# Holding a key down never starts a fight.
		if foe != null:
			if facing != null and facing.id == foe.id:
				if not e.echo:
					fight_it()
			else:
				facing = foe
				draw()
		else:
			follow([p])
		return true
	if e.echo:
		return true
	match k:
		"e": explore()
		"t": stairs()
		"g": descend()
		"p": pack()
		"Escape": leave()
		"Enter":
			if facing != null:
				fight_it()
			else:
				descend()
		_: return false
	return true
