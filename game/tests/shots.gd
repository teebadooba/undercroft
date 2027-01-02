extends SceneTree
## Opens the real screens one after another and saves a picture of each, to be looked at.
## Run: xvfb-run -a tools/godot.sh --path game --rendering-driver opengl3 --fixed-fps 60 --resolution 1366x768 --script res://tests/shots.gd -- --out=/tmp/shots [--only=name,name]

var main: Main
var out := "/tmp/shots"
var only: Array = []
var folder := ""

func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = Array(a.trim_prefix("--only=").split(","))
	DirAccess.make_dir_recursive_absolute(out)
	folder = out + "/saves/"
	_go()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(name: String) -> void:
	if not only.is_empty() and not only.has(name):
		return
	await frames(6)
	# Nothing is drawn between pictures, which is most of the time on a machine with no graphics card.
	# This needs --fixed-fps, and must go if the game ever gets particles that only move on drawn frames.
	RenderingServer.render_loop_enabled = true
	await frames(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	RenderingServer.render_loop_enabled = false
	print("shot ", name)

## Starts the game again with the given Guild books, as if the program had just been opened.
func open(profile: Profile = null, seen_help: bool = true) -> void:
	if main != null:
		root.remove_child(main)
		main.free()
	DirAccess.make_dir_recursive_absolute(folder)
	for f: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + f)
	var store := Store.new(folder)
	if profile != null:
		store.save(profile.to_dict(), "guild")
	if seen_help:
		store.save({"timing": true, "slow": false, "seenHelp": true}, "settings")
	main = load("res://screens/main.tscn").instantiate()
	main.test_mode = true
	main.saves_folder = folder
	root.add_child(main)
	await frames(3)

## Plays the run on with the bot until `until` says stop, then shows it.
func play(until: Callable, bot_seed: int = 3) -> void:
	var bot := Player.new(Player.HANDS.skilled, bot_seed)
	var run := main.session.run.clone()
	var n := 0
	while not until.call(run) and run.stage != "over" and n < 20000:
		bot.act(run)
		n += 1
	Fight.take_moments(run) if run.fight != null else []
	main.session.run = run
	main.session.page = run.stage
	main.show_page()
	await frames(3)

func press(k: Key, shift: bool = false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	e.shift_pressed = shift
	Input.parse_input_event(e)
	await frames(2)

func _go() -> void:
	RenderingServer.render_loop_enabled = false
	await frames(2)
	await open(null, false)
	await shot("help")
	main.dialog().close()
	await shot("guild-first")

	var rich := Profile.full()
	rich.embers = 260
	rich.runs = 14
	rich.wins = 2
	rich.best_floor = 9
	await open(rich)
	await shot("guild")
	for s: String in ["Skills", "Relics", "Feats"]:
		main.shelf = s
		main.show_page()
		await shot("guild-" + s.to_lower())
	main.shelf = "Training"
	Dialogs.settings(main)
	await shot("settings")
	main.dialog().close()
	Dialogs.saves(main)
	await frames(2)
	(main.dialog().find_child("export", true, false) as Btn).pressed.emit()
	await shot("saves")
	main.dialog().close()

	main.fixed_seed = 11
	await press(KEY_ENTER)
	await shot("map-start")
	await play(func(r: Run) -> bool: return r.stage == "map" and r.floor_number == 1 and r.tally.kills >= 1 and r.items.size() >= 1)
	await shot("map")
	await press(KEY_P)
	await shot("pack")
	main.dialog().close()
	await play(func(r: Run) -> bool: return r.stage == "check")
	await shot("check")
	await press(KEY_L)
	await press(KEY_1)
	await frames(90)
	await shot("check-settled")
	await play(func(r: Run) -> bool: return r.stage == "reward" and r.rewards[0].kind.k == "skill")
	await shot("reward")
	await play(func(r: Run) -> bool: return r.stage == "reward" and r.rewards[0].kind.k == "lamp")
	await shot("reward-lamp")
	await play(func(r: Run) -> bool: return r.stage == "reward" and r.rewards[0].kind.k == "skill" and r.skills.size() >= Run.SLOTS and r.rewards[0].offers.any(func(o: Dictionary) -> bool: return r.needs_room(o)))
	if main.session.run.stage == "reward":
		var offers: Array = main.session.run.rewards[0].offers
		for i in offers.size():
			if main.session.run.needs_room(offers[i]) and (main.screen as RewardScreen).squeezing == null:
				(main.screen as RewardScreen).pick(offers[i])
		await shot("reward-squeeze")
	# A find with a full pocket, on a copy of the run, so that the rest goes on as before.
	var kept: Run = main.session.run.clone()
	var full: Run = kept.clone()
	full.items = ["tonic", "shot", "flask", "stub", "chalk"].slice(0, full.pocket())
	full.hp = maxi(1, full.hp - 20)
	full.rewards = [{"kind": {"k": "item"}, "offers": [Run.make_offer("item", "loaf")]}]
	full.stage = "reward"
	main.session.run = full
	main.session.page = "reward"
	main.show_page()
	await frames(3)
	(main.screen as RewardScreen).pick(full.rewards[0].offers[0])
	await shot("pocket-full")
	# Villains with natures, and the Long Hook's pay-off skills, on another copy.
	var marked: Run = kept.clone()
	marked.skills = ["shoulder", "haul", "heave", "catch", "knell"].map(func(k: String) -> Dictionary: return Run.learned(k))
	Fight.start(marked, {"k": "foes", "ids": ["bailiff", "thief", "goose"], "elite": false})
	Fight.take_moments(marked)
	main.session.run = marked
	main.session.page = "fight"
	main.show_page()
	await frames(60)
	await shot("fight-natures")
	main.session.run = kept
	main.session.page = kept.stage
	main.show_page()
	await frames(3)
	await play(func(r: Run) -> bool: return r.stage == "fight" and r.fight.foes.size() >= 2 and Fight.is_yours(r.fight) and r.fight.swing == null and r.fight.blow == null and r.fight.turn >= 2)
	await frames(60)
	await shot("fight")
	await press(KEY_1)
	await frames(20)
	await shot("fight-ring")
	if main.ring() != null:
		main.ring().finish(main.ring().ring.seconds)
	await frames(8)
	await shot("fight-hit")
	await play(func(r: Run) -> bool: return r.stage == "fight" and r.fight.foes.any(func(e: Dictionary) -> bool: return Fight.villain_of(e).isBoss) and Fight.is_yours(r.fight) and r.fight.swing == null and r.fight.blow == null and r.fight.turn >= 3)
	await frames(60)
	await shot("fight-boss")
	await press(KEY_Q)
	await shot("fight-items")
	if main.dialog() != null:
		main.dialog().close()
	await play(func(r: Run) -> bool: return false)
	await shot("over")
	await press(KEY_ENTER)
	await shot("guild-after")
	print("done")
	quit()
