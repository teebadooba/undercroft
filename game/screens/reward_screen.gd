class_name RewardScreen
extends GameScreen
## Something to take: a skill, a relic, an item, practice, or a rest at a lamp.

## The offer that needs something let go to make room, or null.
var squeezing: Variant = null
var list: Array = []

func _ready() -> void:
	# One thing found and no room for it: go straight to what to do about that.
	var r: Dictionary = session.run.rewards[0]
	if r.kind.k == "item" and r.offers.size() == 1 and session.run.needs_room(r.offers[0]):
		squeezing = r.offers[0]
	draw()

func icon(o: Dictionary, tall: float = 3.0) -> Control:
	if o.k == "skill" or o.k == "practise":
		return UI.skill_icon(Content.skill(o.id), tall)
	return UI.sprite(o.id if o.k == "item" else ("heart" if o.k == "rest" else "relic"), tall)

## [name, words, tag, colour] for an offer.
func describe(o: Dictionary) -> Array:
	var run := session.run
	match o.k:
		"skill":
			var s: Dictionary = Content.skill(o.id)
			var has := run.level(o.id)
			return [s.name, "%s\n%s" % [Content.skill_text(s, has + 1), UI.cost_text(s)], "Level %d to %d" % [has, has + 1] if has > 0 else "New, %s" % Content.school_name(s.school), s.school]
		"practise":
			var s: Dictionary = Content.skill(o.id)
			var has := run.level(o.id)
			return [s.name, "Now: %s\nThen: %s" % [Content.skill_text(s, has), Content.skill_text(s, has + 1)], "Level %d to %d" % [has, has + 1], s.school]
		"relic":
			var r: Dictionary = Content.relic(o.id)
			return [r.name, r.text, ["Common", "Uncommon", "Rare"][r.rarity - 1], null]
		"item":
			return [Content.item(o.id).name, Content.item(o.id).text, "", null]
	return ["Rest", "Heal %d." % mini(run.rest_heals(), run.max_hp() - run.hp), "", "blood"]

func _row(hint: String, d: Array, on_press: Callable, id: String, pic: Control) -> Btn:
	var btn := UI.choice(hint, d[0], d[1], d[2], on_press, d[3], pic)
	btn.name = id
	return btn

func pick(o: Dictionary) -> void:
	if session.run.needs_room(o):
		squeezing = o
		main.sfx.play("menu")
		draw()
	else:
		main.sfx.play("heal")
		main.act(func(x: Run) -> void: x.take(o))

func swap(i: int) -> void:
	var o: Dictionary = squeezing
	main.sfx.play("heal")
	main.act(func(x: Run) -> void: x.take(o, i))

## Uses the found item where it lies.
func use_found() -> void:
	var o: Dictionary = squeezing
	main.sfx.play("heal")
	main.act(func(x: Run) -> void: x.use_found(o))

func skip() -> void:
	main.sfx.play("menu")
	main.act(func(x: Run) -> void: x.skip())

func can_reroll() -> bool:
	return session.run.rerolls > 0 and Run.reward_can_reroll(session.run.rewards[0])

func reroll() -> void:
	main.sfx.play("dice")
	main.act(func(x: Run) -> void: x.reroll())

func back() -> void:
	squeezing = null
	draw()

func draw() -> void:
	var run := session.run
	var r: Dictionary = run.rewards[0]
	var kind: String = r.kind.k
	var kids: Array = []
	list = []
	if squeezing == null:
		var line: String = {
			"skill": "%d of %d skills known. One you know gets better." % [run.skills.size(), Run.SLOTS],
			"relic": "Relics work all by themselves, for the rest of the run.",
			"item": "%d of %d in your pocket." % [run.items.size(), run.pocket()],
			"practise": "It goes up a level.",
			"lamp": "Rest here, or practise by its light. You have %d of %d health." % [run.hp, run.max_hp()]}[kind]
		kids.append(UI.vitals(run))
		kids.append(UI.row(0.6, [UI.sprite({"lamp": "lit", "item": "item", "relic": "chest"}.get(kind, main.hero(run)), 3), UI.grow(UI.stack(0.1, [UI.h1(Run.reward_title(r)), UI.p(line, "faint")]))]))
		for i in r.offers.size():
			var o: Dictionary = r.offers[i]
			list.append(pick.bind(o))
			kids.append(_row(str(i + 1), describe(o), list[i], "offer-%d" % i, icon(o)))
		var skip_button := UI.button("Take nothing", skip, "0")
		skip_button.name = "skip"
		var last := UI.row(0.6, [skip_button])
		if can_reroll():
			last.add_child(UI.button("Look again (%d)" % run.rerolls, reroll, "R"))
		kids.append(last)
		page(UI.stack(0.7, kids), [[UI.range_text(list.size()), "Take it"], ["0", "Take nothing"]], 46.0)
	else:
		var is_skill: bool = squeezing.k == "skill"
		var held: Array = run.skills if is_skill else run.items
		var d := describe(squeezing)
		kids.append(UI.vitals(run))
		kids.append(UI.h1("Forget which skill?" if is_skill else "Your pocket is full"))
		kids.append(UI.p("To make room for:" if is_skill else "You found this. Use it here, or use or leave something you carry and pocket it.", "faint"))
		kids.append(UI.plate(d[0], d[1], d[2], d[3], null, icon(squeezing)))
		if run.can_use_found(squeezing):
			list.append(use_found)
			kids.append(_row("1", ["Use the %s now" % d[0], d[1], "Pocket stays as it is", "moss"], use_found, "use-found", icon(squeezing, 2)))
		for i in held.size():
			list.append(swap.bind(i))
			var hint := str(list.size())
			if is_skill:
				var s: Dictionary = Content.skill(held[i].id)
				kids.append(_row(hint, [s.name, Content.skill_text(s, held[i].level), "Level %d" % held[i].level, s.school], list[i], "leave-%d" % i, UI.skill_icon(s, 2)))
			else:
				var item: Dictionary = Content.item(held[i])
				kids.append(_row(hint, [item.name, item.text, "Use it now, pocket the find" if item.worksOnMap else "Leave it behind", null], list[-1], "leave-%d" % i, UI.sprite(item.id, 2)))
		var back_button := UI.button("Back", back, "0")
		back_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		kids.append(back_button)
		page(UI.stack(0.7, kids), [[UI.range_text(list.size()), "Let it go" if is_skill else "Choose"], ["0", "Back"]], 46.0)

func key(k: String, e: InputEventKey) -> bool:
	if e.echo:
		return true
	if k.is_valid_int() and k.to_int() >= 1 and k.to_int() <= list.size():
		list[k.to_int() - 1].call()
	elif k == "0":
		if squeezing != null:
			back()
		else:
			skip()
	elif k == "Escape" and squeezing != null:
		back()
	elif k == "r" and squeezing == null and can_reroll():
		reroll()
	else:
		return false
	return true
