extends SceneTree
## Plays the real screens without a window: a whole run by keys, then the mouse, the ring, damaged saves and odd window sizes.
## Run: tools/test-screens.sh (godot --headless --fixed-fps 60 --path game --script res://tests/screens.gd)

var main: Main
var failures: Array[String] = []
var checks := 0
var _folders := 0

func _initialize() -> void:
	_go()

func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond and failures.size() < 40:
		failures.append(what)
		print("  FAIL: ", what)

func frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func fresh_folder() -> String:
	_folders += 1
	var folder := "user://tests/screens-%d/" % _folders
	DirAccess.make_dir_recursive_absolute(folder)
	for f: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + f)
	return folder

## Opens the game on a folder of saves, as if the program had just been started.
func open(folder: String, fast: float = 40.0) -> void:
	if main != null:
		root.remove_child(main)
		main.free()
	main = load("res://screens/main.tscn").instantiate()
	main.test_mode = true
	main.saves_folder = folder
	main.fast = fast
	root.add_child(main)
	await frames(3)

func seen_help(folder: String, timing: bool) -> void:
	Store.new(folder).save({"timing": timing, "slow": false, "seenHelp": true}, "settings")

func press(k: Key, echo: bool = false, shift: bool = false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	e.echo = echo
	e.shift_pressed = shift
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await frames(1)

func digit(n: int) -> void:
	await press(KEY_0 + n)

## Mouse positions are given in the game's own units and sent as the window would send them.
func move_mouse(to: Vector2) -> void:
	var at := root.get_final_transform() * to
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	root.push_input(e)
	await frames(2)

func click(to: Vector2) -> void:
	await move_mouse(to)
	var at := root.get_final_transform() * to
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		root.push_input(e)
		await frames(1)

func centre(c: Control) -> Vector2:
	return c.get_global_rect().get_center()

func find(name: String) -> Control:
	return main.find_child(name, true, false) as Control

## Waits until nothing is playing out and no walk is under way.
func settle(limit: int = 4000) -> void:
	for i in limit:
		await frames(1)
		# Rings run on the real clock, which these tests outrun, so a ring left open is tapped on the line.
		if main.ring() != null and not main.ring().paused:
			main.ring().finish(main.ring().ring.seconds)
		if main.screen != null and main.screen.is_inside_tree() and main.screen.is_idle() and main.ring() == null:
			return
	ok(false, "the screen never came to rest on page %s" % main.session.page)

# One simple player, twice: once by pressing keys on the screens, once by calling the rules. Both must end the same.

func first_usable(run: Run) -> int:
	var list: Array = [{"id": "strike"}, {"id": "guard"}] + run.skills
	for i in list.size():
		if Fight.can_use(run, skill_of(list[i].id)):
			return i
	return -1

func skill_of(id: String) -> Dictionary:
	return Content.strike() if id == "strike" else (Content.guard_up() if id == "guard" else Content.skill(id))

func foe_at(run: Run, p: Dictionary) -> Variant:
	for m: Dictionary in run.floor.visible_marks():
		if Core.same_pt(m.at, p) and Floor.is_foe(m):
			return m
	return null

func in_the_way(run: Run) -> Variant:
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

func follow(run: Run, path: Array) -> void:
	for p: Dictionary in path:
		var stop := run.step(p)
		if run.stage != "map" or stop:
			return

## What the simple player does on the map: "fight", "down", "explore", "stairs", "face" or "stuck".
func map_choice(run: Run, facing: Variant) -> String:
	var f := run.floor
	if facing != null:
		return "fight"
	if run.can_descend():
		return "down"
	if f.way_on(run.at) != null:
		return "explore"
	if in_the_way(run) != null:
		return "face"
	var to_stairs: Variant = f.path(run.at, f.stairs) if f.is_seen(f.stairs) else null
	if to_stairs != null and not to_stairs.is_empty() and foe_at(run, f.stairs) == null:
		return "stairs"
	return "stuck"

## The whole run by the rules alone. Returns the run as it ended.
func by_rules(seed_value: int, limit: int) -> Run:
	var run := Run.new(Profile.new(), seed_value)
	var facing: Variant = null
	var acts := 0
	while run.stage != "over" and acts < limit:
		acts += 1
		match run.stage:
			"map":
				match map_choice(run, facing):
					"fight":
						var to: Dictionary = facing.at
						facing = null
						follow(run, run.floor.path(run.at, to))
					"down": run.descend()
					"explore": follow(run, run.floor.way_on(run.at))
					"face": facing = in_the_way(run)
					"stairs": follow(run, run.floor.path(run.at, run.floor.stairs))
					"stuck": run.give_up()
				if run.stage != "map":
					facing = null
			"check":
				if run.check.result == null:
					var ways: Array = run.check_entry().ways
					for i in ways.size():
						if run.can_try(ways[i], false):
							run.attempt(i, false)
							break
				else:
					run.finish_check()
			"reward":
				var o: Dictionary = run.rewards[0].offers[0]
				if run.can_use_found(o) and run.needs_room(o):
					run.use_found(o)
				elif run.needs_room(o):
					run.take(o, 0)
				else:
					run.take(o)
			"fight":
				var i := first_usable(run)
				if i >= 0:
					var up := Fight.standing(run.fight)
					var list: Array = [{"id": "strike"}, {"id": "guard"}] + run.skills
					Fight.use(run, skill_of(list[i].id), up[0].id if not up.is_empty() else null)
				else:
					Fight.end_turn(run)
				while run.stage == "fight" and (run.fight.swing != null or run.fight.blow != null):
					if run.fight.blow != null:
						Fight.block(run, "good")
					else:
						Fight.land(run, "good")
	if run.stage != "over":
		run.give_up()
	return run

func give_up_by_keys() -> void:
	await press(KEY_P)
	var d := main.dialog()
	ok(d != null, "P opens the pack")
	if d == null:
		return
	for b: Node in d.find_children("*", "Btn", true, false):
		if b.kind.contains("danger"):
			b.pressed.emit()
			break
	await frames(2)
	d = main.dialog()
	ok(d != null and d.title == "Give up this run?", "giving up asks first")
	for b: Node in d.find_children("*", "Btn", true, false):
		if b.kind.contains("danger"):
			b.pressed.emit()
			break
	await frames(3)

## The same run through the screens. Returns the run as it ended.
func by_keys(seed_value: int, limit: int) -> Run:
	var folder := fresh_folder()
	seen_help(folder, false)
	await open(folder)
	main.fixed_seed = seed_value
	ok(main.session.page == "guild" and main.screen is GuildScreen, "the game opens at the Guild")
	await press(KEY_ENTER)
	await settle()
	ok(main.session.page == "map" and main.screen is MapScreen, "Enter starts a run on the map")
	var acts := 0
	var last: Run = main.session.run
	while main.session.page != "over" and acts < limit:
		acts += 1
		var s := main.session
		var run := s.run
		last = run
		match s.page:
			"map":
				var facing: Variant = (main.screen as MapScreen).facing
				match map_choice(run, facing):
					"fight": await press(KEY_ENTER)
					"down": await press(KEY_G)
					"explore", "face": await press(KEY_E)
					"stairs": await press(KEY_T)
					"stuck": await give_up_by_keys()
			"check":
				if run.check.result == null:
					var ways: Array = run.check_entry().ways
					for i in ways.size():
						if run.can_try(ways[i], false):
							await digit(i + 1)
							break
				else:
					await press(KEY_ENTER)
			"reward":
				await digit(1)
				if main.screen is RewardScreen and (main.screen as RewardScreen).squeezing != null:
					await digit(1)
			"fight":
				var i := first_usable(run)
				if i >= 0:
					await digit(i + 1)
				else:
					await press(KEY_ENTER)
			_:
				ok(false, "an unexpected page: %s" % s.page)
				return last
		await settle()
		if main.session.run == null:
			break
	if main.session.page != "over":
		await give_up_by_keys()
		await settle()
	ok(main.session.page == "over" and main.screen is OverScreen, "the run ends on the last screen")
	return main.session.run

func test_whole_runs() -> void:
	for seed_value: int in [11, 4, 2027]:
		var rules := by_rules(seed_value, 900)
		var keys: Run = await by_keys(seed_value, 900)
		if keys == null:
			ok(false, "seed %d: no run at the end" % seed_value)
			continue
		ok(keys.floor_number == rules.floor_number, "seed %d: floor %d by keys, %d by rules" % [seed_value, keys.floor_number, rules.floor_number])
		ok(keys.embers == rules.embers, "seed %d: %d embers by keys, %d by rules" % [seed_value, keys.embers, rules.embers])
		var a := keys.to_dict()
		var b := rules.to_dict()
		a.erase("fight")
		b.erase("fight")
		ok(Core.to_json(a) == Core.to_json(b), "seed %d: the run ends the same in every other way" % seed_value)
		var paid := Profile.new().close(rules.to_dict())
		ok(main.session.payout != null and main.session.payout.embers == paid.embers and main.session.profile.embers == paid.embers, "seed %d: the Guild is paid the same" % seed_value)
		ok(find("payout") != null and (find("payout") as Label).text == Core.count(paid.embers, "ember"), "seed %d: the last screen shows the payout" % seed_value)
		print("  seed %d: floor %d, %d embers, %s" % [seed_value, keys.floor_number, keys.embers, keys.ending])
		await press(KEY_ENTER)
		await frames(2)
		ok(main.session.page == "guild" and main.session.run == null, "Enter on the last screen goes back to the Guild")
		ok(not FileAccess.file_exists(main.session.store.path("run")), "no run is left on disk after it ends")

func test_first_visit_and_dialogs() -> void:
	var folder := fresh_folder()
	await open(folder)
	ok(main.dialog() != null and main.dialog().title == "How to play", "the first visit opens How to play")
	ok(Store.new(folder).read("settings").value.get("seenHelp") == true, "and remembers that it did")
	await press(KEY_ENTER)
	ok(main.session.run == null, "Enter does not start a run behind a dialog")
	await press(KEY_ESCAPE)
	ok(main.dialog() == null, "Escape closes it")
	await press(KEY_H)
	ok(main.dialog() != null, "H opens it again")
	await press(KEY_H)
	ok(main.dialog() != null and main.find_children("*", "Dialog", true, false).size() == 1, "H twice does not open two")
	await press(KEY_ESCAPE)
	ok(not main.sfx.on, "sound starts off")
	await press(KEY_M)
	ok(main.sfx.on and Store.new(folder).read("settings").value.get("sound") == true, "M turns sound on and it is saved")
	ok(main.sfx.played > 0, "and plays a sound")
	var words := find("sound-key")
	ok(words != null and (words as Btn).row.get_child(1).text == "Sound: on", "the key bar says so")
	await press(KEY_M)
	ok(not main.sfx.on, "M turns it off again")
	Dialogs.settings(main)
	await frames(3)
	var ticks := main.dialog().find_children("*", "Btn", true, false).filter(func(b: Node) -> bool: return b is Dialogs.Tick)
	ok(ticks.size() == 3, "settings has three switches")
	ok(ticks[2].disabled == false, "slower rings can be set while rings are on")
	await click(centre(ticks[1]))
	ok(main.session.settings.timing == false, "a click turns timing rings off")
	ticks = main.dialog().find_children("*", "Btn", true, false).filter(func(b: Node) -> bool: return b is Dialogs.Tick)
	ok(ticks[2].disabled, "and then slower rings cannot be set")
	await press(KEY_ESCAPE)
	var again := Session.new(Store.new(folder))
	ok(again.settings.timing == false and again.settings.seenHelp == true, "settings are still there after a restart")

func test_guild_shop() -> void:
	var folder := fresh_folder()
	seen_help(folder, true)
	var p := Profile.new()
	p.embers = 25
	Store.new(folder).save(p.to_dict(), "guild")
	await open(folder)
	var buy := find("buy-health")
	ok(buy is Btn, "a price that can be paid is a button")
	var price: int = main.session.profile.price(Profile.upgrade("health"))
	await click(centre(buy))
	ok(main.session.profile.rank("health") == 1 and main.session.profile.embers == 25 - price, "clicking it buys the training")
	ok(Profile.read(Store.new(folder).read("guild").value).embers == 25 - price, "and the Guild's books are saved")
	ok((find("embers") as Label).text == "%d embers to spend" % (25 - price), "the embers shown go down")
	main.shelf = "Relics"
	main.show_page()
	await frames(3)
	var dear := 0
	for c: Node in find("wares").get_children():
		if c.get_meta("buy") is Label and (c.get_meta("buy") as Label).text.ends_with("embers"):
			dear += 1
	ok(dear > 0, "what costs too much shows its price without a button")
	main.shelf = "Training"
	# Tab walks the buttons, and Enter presses the one with the focus instead of starting a run.
	await press(KEY_TAB)
	var focus := root.gui_get_focus_owner()
	ok(focus is Btn, "Tab gives a button the focus")
	await press(KEY_ESCAPE)

func test_map_mouse_and_held_keys() -> void:
	var folder := fresh_folder()
	seen_help(folder, false)
	await open(folder)
	main.fixed_seed = 11
	await press(KEY_ENTER)
	await settle()
	var screen := main.screen as MapScreen
	var board := screen.board
	var run := main.session.run
	ok(board.size.y + 10 <= main.size.y, "the board fits the window's height")
	# Find an open tile two or three steps away and click it.
	var reach: Dictionary = run.floor.reach(run.at, 3)
	var goal: Variant = null
	for i: int in reach:
		var p := Floor.at(i)
		if reach[i] >= 2 and run.floor.mark(p) == null:
			goal = p
	ok(goal != null, "there is somewhere to walk")
	if goal != null:
		var t := board.tile()
		var at := board.global_position + Vector2(2, 2) + (Vector2(goal.x, goal.y) + Vector2(0.5, 0.5)) * t
		await click(at)
		await settle()
		ok(Core.same_pt(main.session.run.at, goal), "a click on a tile walks there")
		ok(main.session.run.oil < run.oil, "and burns oil on the way")
	# Pointing at the lamplighter says who it is.
	var me := board.global_position + Vector2(2, 2) + (Vector2(main.session.run.at.x, main.session.run.at.y) + Vector2(0.5, 0.5)) * board.tile()
	await move_mouse(me + Vector2(1, 1))
	await frames(3)
	ok(main.tip.visible and main.tip.words == "You", "pointing at a tile says what is there")
	await move_mouse(Vector2(5, main.size.y - 40))
	await frames(3)
	ok(not main.tip.visible, "and the words go away when the mouse does")
	# Walk until a villain is next to the lamplighter, then hold a key towards it.
	var found := false
	var way := ""
	var r := main.session.run.clone()
	for n in 60:
		var foes: Array = r.floor.visible_marks().filter(Floor.is_foe)
		var path: Variant = r.floor.path(r.at, foes[0].at) if not foes.is_empty() else r.floor.way_on(r.at)
		if path == null or path.is_empty():
			break
		if not foes.is_empty():
			for p: Dictionary in path.slice(0, path.size() - 1):
				r.step(p)
			for k: String in MapScreen.WAYS:
				if k.begins_with("Arrow") and Core.same_pt(Core.pt(r.at.x + MapScreen.WAYS[k][0], r.at.y + MapScreen.WAYS[k][1]), foes[0].at):
					found = true
					way = k
			break
		r.step(path[0])
		if r.stage != "map":
			break
	if r.stage == "map":
		main.session.run = r
	screen.draw()
	if found:
		var code: Key = {"ArrowUp": KEY_UP, "ArrowDown": KEY_DOWN, "ArrowLeft": KEY_LEFT, "ArrowRight": KEY_RIGHT}[way]
		await press(code)
		ok(screen.facing != null and main.session.run.stage == "map", "the first press towards a villain only picks it out")
		ok(find("facing") != null, "and shows who it is")
		for i in 12:
			await press(code, true)
		await settle()
		ok(main.session.run.stage == "map" and main.session.page == "map", "holding the key down never starts the fight")
		await press(code)
		await settle()
		ok(main.session.page == "fight" and main.screen is FightScreen, "a second press does")
	else:
		ok(false, "no villain was found to walk up to")

func test_ring_and_closing_mid_ring() -> void:
	var folder := fresh_folder()
	seen_help(folder, true)
	await open(folder)
	main.fixed_seed = 11
	await press(KEY_ENTER)
	await settle()
	var bot := Player.new(Player.HANDS.skilled, 5)
	var run := main.session.run.clone()
	for n in 4000:
		if run.stage == "fight" and Fight.is_yours(run.fight) and run.fight.swing == null and run.fight.blow == null:
			break
		bot.act(run)
	Fight.take_moments(run)
	main.session.run = run
	main.session.store.save(run.to_dict(), "run")
	main.session.page = "fight"
	main.show_page()
	await settle()
	ok(main.screen is FightScreen and main.ring() == null, "a fight waits for the player")
	var hp_before: int = Fight.standing(main.session.run.fight)[0].hp
	await digit(1)
	for i in 200:
		if main.ring() != null:
			break
		await frames(1)
	ok(main.ring() != null, "Strike opens the ring")
	ok(main.session.run.fight.swing != null, "and the hit is waiting in the saved run")
	await press(KEY_H)
	ok(main.dialog() == null, "H does nothing while a ring is open")
	main.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok(main.ring() != null and main.ring().paused, "the ring pauses when the window loses the focus")
	await frames(80)
	ok(main.ring() != null and main.ring().paused, "and stays paused")
	# Closing the program here: the run is on disk with the hit still waiting.
	await open(folder)
	ok(main.session.page == "guild" and main.session.is_underway(), "after closing mid-ring the run is still there")
	ok(find("begin") != null, "and the Guild offers to go on")
	await press(KEY_ENTER)
	for i in 400:
		if main.ring() != null:
			break
		await frames(1)
	ok(main.screen is FightScreen and main.ring() != null, "going on opens the same ring again")
	var ring := main.ring()
	ring.finish(ring.ring.seconds)
	await settle()
	var now: Dictionary = Fight.foe(main.session.run.fight, Fight.standing(run.fight)[0].id) if main.session.run.fight != null else {}
	ok(main.session.run.stage != "fight" or now.is_empty() or now.hp < hp_before, "a tap on the line lands the hit")
	ok(main.session.run.tally.perfectHits >= run.tally.perfectHits + 1, "and it counts as perfect")
	ok(main.fx.flown > 0, "with words flying up from it")
	# A click anywhere counts as the tap, and too late is a miss.
	if main.session.run.stage == "fight" and not (main.screen as FightScreen).busy and first_usable(main.session.run) >= 0:
		await digit(first_usable(main.session.run) + 1)
		for i in 200:
			if main.ring() != null:
				break
			await frames(1)
		if main.ring() != null:
			await click(Vector2(40, 40))
			ok(main.ring() == null or main.ring() != ring, "a click anywhere is the tap")
		await settle()

## Opens the fight screen on a fight of a run begun with a kit, at the player's turn.
func fight_as(kit: String) -> void:
	var folder := fresh_folder()
	seen_help(folder, false)
	await open(folder)
	main.fixed_seed = 11
	await press(KEY_ENTER)
	await settle()
	var profile := Profile.new()
	profile.ranks["kit-" + kit] = 1
	profile.kit = kit
	var run := Run.new(profile, 11)
	var bot := Player.new(Player.HANDS.skilled, 5)
	for n in 4000:
		if run.stage == "fight" and Fight.is_yours(run.fight) and run.fight.swing == null and run.fight.blow == null:
			break
		bot.act(run)
	Fight.take_moments(run)
	main.session.run = run
	main.session.store.save(run.to_dict(), "run")
	main.session.page = "fight"
	main.show_page()
	await settle()

func shown(words: String) -> bool:
	for l: Node in main.find_children("*", "Label", true, false):
		if (l as Label).text.contains(words):
			return true
	return false

func test_each_kit_shows_and_uses_its_effort_rule() -> void:
	for kit: Dictionary in Content.all("kits"):
		await fight_as(kit.id)
		var run: Run = main.session.run
		ok(main.screen is FightScreen and run.kit == kit.id, "%s: a fight is open" % kit.name)
		ok(shown(kit.effort.name), "%s: the fight names its effort rule, %s" % [kit.name, kit.effort.name])
		ok((find("buy-effort") != null) == (kit.effort.k == "oil"), "%s: only the Spare Wick has the oil button" % kit.name)
		var before := [run.fight.effort, run.oil]
		await press(KEY_E)
		await settle()
		run = main.session.run
		if kit.effort.k == "oil":
			same_pair([run.fight.effort, run.oil], [before[0] + 1, before[1] - 4], "E burns 4 oil for 1 effort")
			ok(shown("8 oil"), "and the button shows the next price")
			await click(centre(find("buy-effort")))
			await settle()
			run = main.session.run
			same_pair([run.fight.effort, run.oil], [before[0] + 2, before[1] - 12], "a click buys the second for 8")
		else:
			same_pair([run.fight.effort, run.oil], before, "%s: E does nothing" % kit.name)
		if kit.effort.k == "third":
			ok(shown("free after 2 skills"), "the Soft Shoes count toward the free skill")
			await digit(2)
			await settle()
			await digit(2)
			await settle()
			run = main.session.run
			ok(run.fight.usedNow == 2 and run.fight.effort == 0, "two Guards used both points: %d used, %d effort" % [run.fight.usedNow, run.fight.effort])
			ok(shown("next skill is free"), "after two skills the rule says the next is free")
			ok(not (find("skill-strike") as Btn).disabled and Fight.cost(run, Content.strike()) == 0, "and Strike can be used with no effort left")
		await digit(1)
		await settle()
		ok(main.screen != null, "%s: a skill can be used" % kit.name)

## Opens the fight screen on a fresh run against these villains.
func fight_with(foes: Array, skills: Array = []) -> void:
	var folder := fresh_folder()
	seen_help(folder, false)
	await open(folder)
	main.fixed_seed = 11
	await press(KEY_ENTER)
	await settle()
	var run := Run.new(Profile.new(), 11)
	run.skills = skills.map(func(k: String) -> Dictionary: return Run.learned(k))
	Fight.start(run, {"k": "foes", "ids": foes, "elite": false})
	Fight.take_moments(run)
	main.session.run = run
	main.session.store.save(run.to_dict(), "run")
	main.session.page = "fight"
	main.show_page()
	await settle()

func test_villain_natures_show_and_count() -> void:
	await fight_with(["bailiff", "goose"])
	var run: Run = main.session.run
	ok(main.screen is FightScreen, "a fight with a plated and a barbed villain is open")
	ok(find("nature-0") != null and find("nature-1") != null, "each has its nature on its card")
	ok(shown("Plated 2") and shown("Barbed 2"), "by name and number")
	ok(shown("6"), "Strike says 6 against the plated one")
	await digit(1)
	await settle()
	run = main.session.run
	same_pair([run.fight.foes[0].maxHp - run.fight.foes[0].hp, run.hp], [6, run.max_hp()], "a Strike does 6 to it and costs nothing")
	var screen := main.screen as FightScreen
	screen.aim = run.fight.foes[1].id
	screen.draw()
	await settle()
	await digit(1)
	await settle()
	run = main.session.run
	same_pair([run.fight.foes[1].maxHp - run.fight.foes[1].hp, run.max_hp() - run.hp], [8, 2], "a Strike on the barbed one does 8 and costs 2")
	await fight_with(["thief"])
	run = main.session.run
	ok(shown("Slippery") and shown("4"), "a slippery villain says so, and Strike says 4")
	await digit(1)
	await settle()
	await digit(1)
	await settle()
	run = main.session.run
	same_pair([run.fight.foes[0].maxHp - run.fight.foes[0].hp, run.fight.slipped], [12, [run.fight.foes[0].id]], "the first Strike grazes for 4 and the second lands for 8")
	ok(main.screen != null and find("nature-0") != null, "and the screen is still standing")

func same_pair(a: Array, b: Array, what: String) -> void:
	ok(a == b, "%s: %s, not %s" % [what, a, b])

func test_a_full_pocket_offers_to_use_things() -> void:
	for choice: String in ["use the find", "use a carried one", "leave a carried one"]:
		var folder := fresh_folder()
		seen_help(folder, false)
		await open(folder)
		main.fixed_seed = 11
		await press(KEY_ENTER)
		await settle()
		var run: Run = main.session.run.clone()
		run.items = ["tonic", "shot", "stub", "chalk", "shawl"].slice(0, run.pocket())
		run.hp = 10
		run.rewards = [{"kind": {"k": "item"}, "offers": [run.make_offer("item", "loaf")]}]
		run.stage = "reward"
		main.session.run = run
		main.session.store.save(run.to_dict(), "run")
		main.session.page = "reward"
		main.show_page()
		await settle()
		ok(main.screen is RewardScreen and (main.screen as RewardScreen).squeezing != null, "%s: a find with a full pocket asks what to do at once" % choice)
		ok(find("use-found") != null and find("leave-0") != null and find("leave-1") != null, "%s: the find and each carried item are listed" % choice)
		ok(shown("Use it now, pocket the find") and shown("Leave it behind"), "%s: each row says what choosing it does" % choice)
		await digit({"use the find": 1, "use a carried one": 2, "leave a carried one": 3}[choice])
		await settle()
		run = main.session.run
		var want: Array = {"use the find": [22, "tonic", "shot"], "use a carried one": [32, "loaf", "shot"], "leave a carried one": [10, "tonic", "loaf"]}[choice]
		same_pair([run.hp, run.items[0], run.items[1]], want, choice)
		ok(run.stage == "map" and main.screen is MapScreen, "%s: back on the map" % choice)

func test_saves() -> void:
	# A damaged run is put away and the Guild says so.
	var folder := fresh_folder()
	seen_help(folder, true)
	var store := Store.new(folder)
	var p := Profile.new()
	p.embers = 33
	store.save(p.to_dict(), "guild")
	store.write_text("{\"stage\":\"map\",\"hp\":", "run")
	await open(folder)
	ok(main.screen is GuildScreen and main.session.run == null, "a cut-short run file does not stop the game opening")
	ok(find("notice") != null and (find("notice") as Label).text.contains("could not be opened"), "and the Guild says what happened")
	ok(main.session.profile.embers == 33, "what was bought is safe")
	# A browser save, pasted in.
	var saves: Array = Core.from_json(FileAccess.get_file_as_string("res://tests/golden/saves.json"))
	for entry: Dictionary in saves:
		folder = fresh_folder()
		seen_help(folder, false)
		await open(folder)
		Dialogs.saves(main)
		await frames(3)
		var d := main.dialog()
		(d.find_child("paste", true, false) as TextEdit).text = "not a save"
		(d.find_child("load", true, false) as Btn).pressed.emit()
		await frames(2)
		ok(main.dialog() != null and (d.find_child("said", true, false) as Label).text.begins_with("That is not an Undercroft save"), "%s: other text is refused" % entry.name)
		(d.find_child("paste", true, false) as TextEdit).text = entry.text
		(d.find_child("load", true, false) as Btn).pressed.emit()
		await frames(3)
		ok(main.dialog() == null and find("notice") != null and (find("notice") as Label).text == "Save file imported.", "%s: a browser save loads from pasted text" % entry.name)
		var had_run: bool = Core.from_json(entry.text).run != null
		ok(main.session.is_underway() == had_run, "%s: the run came with it" % entry.name)
		Dialogs.saves(main)
		await frames(3)
		d = main.dialog()
		(d.find_child("export", true, false) as Btn).pressed.emit()
		await frames(2)
		var shown := d.find_child("save-text", true, false) as TextEdit
		ok(shown.visible and Core.from_json(shown.text) != null and Core.from_json(shown.text).game == Session.GAME, "%s: Export shows the save as text" % entry.name)
		(d.find_child("copy", true, false) as Btn).pressed.emit()
		await press(KEY_ESCAPE)
		if had_run:
			await press(KEY_ENTER)
			await settle()
			ok(main.session.page == main.session.run.stage and main.screen != null, "%s: Go on opens the %s screen" % [entry.name, main.session.page])

func fits(what: String) -> void:
	await frames(4)
	var window := main.size
	var bar := find("keybar")
	ok(bar != null and bar.get_global_rect().end.y <= window.y + 1 and bar.get_global_rect().end.x <= window.x + 1, "%s: the key bar is inside the window" % what)
	for c: Node in main.screen.find_children("*", "Btn", true, false):
		var r: Rect2 = (c as Control).get_global_rect()
		if r.position.x < -1 or r.end.x > window.x + 1:
			ok(false, "%s: the button %s runs off the side (%s in %s)" % [what, c.name, r, window])
			return
	ok(true, "")

func test_window_sizes() -> void:
	var folder := fresh_folder()
	seen_help(folder, false)
	var rich := Profile.full()
	Store.new(folder).save(rich.to_dict(), "guild")
	var bot := Player.new(Player.HANDS.skilled, 9)
	for window: Vector2i in [Vector2i(960, 540), Vector2i(1366, 768), Vector2i(3440, 1080), Vector2i(800, 1000)]:
		root.size = window
		await open(folder)
		var what := "%dx%d" % [window.x, window.y]
		await fits(what + " Guild")
		if not main.session.is_underway():
			main.fixed_seed = 21
			await press(KEY_ENTER)
		else:
			main.session.turn_page()
			main.show_page()
		await settle()
		for stage: String in ["map", "check", "reward", "fight"]:
			var run := main.session.run.clone()
			for n in 6000:
				if run.stage == stage and (stage != "fight" or (Fight.is_yours(run.fight) and run.fight.swing == null and run.fight.blow == null and run.fight.foes.size() > 1)):
					break
				if run.stage == "over":
					break
				bot.act(run)
			if run.stage != stage:
				continue
			if run.fight != null:
				Fight.take_moments(run)
			main.session.run = run
			main.session.page = stage
			main.show_page()
			await settle()
			await fits("%s %s" % [what, stage])
			if stage == "map":
				var board := (main.screen as MapScreen).board
				ok(board.get_global_rect().end.y <= main.size.y + 1, "%s: the whole board is in the window" % what)
				ok((main.screen as MapScreen).side.size.x >= UI.rem(18), "%s: the side of the map has room (%d)" % [what, (main.screen as MapScreen).side.size.x])
		main.session.store.remove("run")
	root.size = Vector2i(1280, 720)

func _go() -> void:
	await frames(2)
	for t: String in ["test_whole_runs", "test_first_visit_and_dialogs", "test_guild_shop", "test_map_mouse_and_held_keys", "test_ring_and_closing_mid_ring", "test_each_kit_shows_and_uses_its_effort_rule", "test_villain_natures_show_and_count", "test_a_full_pocket_offers_to_use_things", "test_saves", "test_window_sizes"]:
		var only := OS.get_cmdline_user_args()
		if not only.is_empty() and not only.has(t):
			continue
		var before := checks
		var bad := failures.size()
		var began := Time.get_ticks_msec()
		await call(t)
		print("%s %s: %d checks, %d ms" % ["FAIL" if failures.size() > bad else "ok  ", t, checks - before, Time.get_ticks_msec() - began])
	print("%d checks, %d failed" % [checks, failures.size()])
	quit(1 if not failures.is_empty() else 0)
