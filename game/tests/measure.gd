extends SceneTree
## tools/measure.sh runs this. It is the measure of how deep the fights are: the same seeded runs played by a player
## that repeats a routine and by three that read the villain: one that takes the best move at once, one that looks
## two turns ahead and one that looks three. The wider the gaps, the more decisions and planning matter.
## "-- --runs=40" sets how many runs each kind of player gets (30 if not given). "--kit=shadow", "--hands=average"
## and "--turns=1,2" (0 is the routine player) narrow it. The players that look ahead are slow: minutes for each kit.

func _init() -> void:
	var runs := 30
	var only_kit := ""
	var only_hands := ""
	var kinds: Array = [0, 1, 2, 3]
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--runs="):
			runs = int(a.trim_prefix("--runs="))
		if a.begins_with("--kit="):
			only_kit = a.trim_prefix("--kit=")
		if a.begins_with("--hands="):
			only_hands = a.trim_prefix("--hands=")
		if a.begins_with("--turns="):
			kinds = Array(a.trim_prefix("--turns=").split(",")).map(func(t: String) -> int: return int(t))
	print("%d runs each, on the first depth, with nothing bought but the kit" % runs)
	for kit: Dictionary in Content.all("kits"):
		if only_kit != "" and kit.id != only_kit:
			continue
		print("%s (%s)" % [kit.name, kit.effort.name])
		for hands: String in ["poor", "average", "skilled"]:
			if only_hands != "" and hands != only_hands:
				continue
			for ahead: int in kinds:
				var began := Time.get_ticks_msec()
				var won := 0
				var floors := 0
				for i in runs:
					var profile := Profile.new()
					profile.ranks["kit-" + kit.id] = 1
					profile.kit = kit.id
					var run := Run.new(profile, 2000 + i)
					assert(run.kit == kit.id)
					var bot := Player.new(Player.HANDS[hands], i + 7)
					bot.routine = ahead == 0
					bot.turns = maxi(1, ahead)
					bot.finish(run)
					won += 1 if run.won else 0
					floors += run.floor_number
				var what: String = ["repeats a routine", "takes the best move now", "looks 2 turns ahead", "looks 3 turns ahead"][mini(ahead, 3)]
				print("  %-8s taps, %-23s won %2d of %d, reached floor %.1f on average (%d s)" % [hands, what, won, runs, float(floors) / runs, (Time.get_ticks_msec() - began) / 1000])
	quit(0)
