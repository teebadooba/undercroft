extends SceneTree
## tools/measure.sh runs this. It is the measure of how deep the fights are: the same seeded runs played by a player
## that reads the villain and by one that repeats a routine. The wider the gap, the more the decisions matter.
## "-- --runs=40" sets how many runs each kind of player gets (30 if not given). "--kit=shadow" and "--hands=average" narrow it.

func _init() -> void:
	var runs := 30
	var only_kit := ""
	var only_hands := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--runs="):
			runs = int(a.trim_prefix("--runs="))
		if a.begins_with("--kit="):
			only_kit = a.trim_prefix("--kit=")
		if a.begins_with("--hands="):
			only_hands = a.trim_prefix("--hands=")
	print("%d runs each, on the first depth, with nothing bought but the kit" % runs)
	for kit: Dictionary in Content.all("kits"):
		if only_kit != "" and kit.id != only_kit:
			continue
		print("%s (%s)" % [kit.name, kit.effort.name])
		for hands: String in ["poor", "average", "skilled"]:
			if only_hands != "" and hands != only_hands:
				continue
			for routine: bool in [false, true]:
				var won := 0
				var floors := 0
				for i in runs:
					var profile := Profile.new()
					profile.ranks["kit-" + kit.id] = 1
					profile.kit = kit.id
					var run := Run.new(profile, 2000 + i)
					assert(run.kit == kit.id)
					var bot := Player.new(Player.HANDS[hands], i + 7)
					bot.routine = routine
					bot.finish(run)
					won += 1 if run.won else 0
					floors += run.floor_number
				print("  %-8s taps, %-17s won %2d of %d, reached floor %.1f on average" % [hands, "repeats a routine" if routine else "reads the villain", won, runs, float(floors) / runs])
	quit(0)
