extends SceneTree
## tools/why.sh runs this. It replays the runs tools/measure.sh counts (the player that reads the villain) and says
## what ended the lost ones and what the won ones had that the lost ones did not.
## "-- --runs=40 --hands=average --kit=hook" narrow it. "--turns=2" replays the player that looks that many turns ahead.

var turns := 1

func _init() -> void:
	var runs := 40
	var hands := "average"
	var only_kit := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--runs="): runs = int(a.trim_prefix("--runs="))
		if a.begins_with("--hands="): hands = a.trim_prefix("--hands=")
		if a.begins_with("--kit="): only_kit = a.trim_prefix("--kit=")
		if a.begins_with("--turns="): turns = maxi(1, int(a.trim_prefix("--turns=")))
	for kit: Dictionary in Content.all("kits"):
		if only_kit != "" and kit.id != only_kit:
			continue
		var all: Array = []
		for i in runs:
			all.append(play(kit.id, hands, i))
		report(kit, all)
	quit(0)

func play(kit: String, hands: String, i: int) -> Dictionary:
	var profile := Profile.new()
	profile.ranks["kit-" + kit] = 1
	profile.kit = kit
	var run := Run.new(profile, 2000 + i)
	var bot := Player.new(Player.HANDS[hands], i + 7)
	bot.turns = turns
	var fights: Array = []
	var now: Variant = null
	var n := 0
	while run.stage != "over" and n < 20000:
		var was := run.stage
		bot.act(run)
		n += 1
		if run.stage == "fight" and was != "fight":
			var foes: Array = run.fight.foes
			now = {"floor": run.floor_number, "hp": run.hp + 0, "max": run.max_hp(), "kinds": foes.map(func(e: Dictionary) -> String: return e.kind),
				"elite": foes.any(func(e: Dictionary) -> bool: return e.elite), "boss": foes.any(func(e: Dictionary) -> bool: return Fight.villain_of(e).isBoss)}
		if now != null and run.stage != "fight":
			now.lost = now.hp - maxi(0, run.hp)
			now.turns = run.fight.turn
			now.died = run.stage == "over" and not run.won
			fights.append(now)
			now = null
	return {"run": run, "fights": fights, "used": bot.used}

static func mean(list: Array) -> float:
	var t := 0.0
	for v: Variant in list:
		t += v
	return t / maxi(1, list.size())

static func top(counts: Dictionary, most: int) -> String:
	var keys := counts.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return counts[a] > counts[b])
	return ", ".join(keys.slice(0, most).map(func(k: Variant) -> String: return "%s %s" % [k, counts[k]]))

func report(kit: Dictionary, all: Array) -> void:
	var won := all.filter(func(r: Dictionary) -> bool: return r.run.won)
	var lost := all.filter(func(r: Dictionary) -> bool: return not r.run.won)
	print("\n== %s (%s): won %d of %d ==" % [kit.name, kit.effort.name, won.size(), all.size()])
	var by_floor := {}
	var by_foe := {}
	var kind := {"boss": 0, "elite": 0, "plain fight": 0, "not in a fight": 0}
	var hp_in: Array = []
	for r: Dictionary in lost:
		var run: Run = r.run
		by_floor[run.floor_number] = by_floor.get(run.floor_number, 0) + 1
		var last: Variant = r.fights.back() if not r.fights.is_empty() and r.fights.back().died else null
		if last == null:
			kind["not in a fight"] += 1
			by_foe[run.ending] = by_foe.get(run.ending, 0) + 1
			continue
		kind["boss" if last.boss else ("elite" if last.elite else "plain fight")] += 1
		var name: String = Content.villain(last.kinds[0]).name + (" (elite)" if last.elite else "") + (" +%d" % (last.kinds.size() - 1) if last.kinds.size() > 1 else "")
		by_foe[name] = by_foe.get(name, 0) + 1
		hp_in.append(100.0 * last.hp / last.max)
	print("lost on floor: %s" % top(by_floor, 9))
	print("ended by: %s" % top(by_foe, 8))
	print("kind of last fight: %s | health going into it: %.0f%% on average" % [kind, mean(hp_in)])
	# Health lost by kind of fight and by villain, over every fight of every run.
	var cost := {}
	var boss_in := {true: [], false: []}
	for r: Dictionary in all:
		for f: Dictionary in r.fights:
			var label: String = "boss " + f.kinds[0] if f.boss else (("elite " if f.elite else "") + f.kinds[0] + ("+%d" % (f.kinds.size() - 1) if f.kinds.size() > 1 else ""))
			if not cost.has(label):
				cost[label] = {"n": 0, "lost": 0.0, "died": 0, "turns": 0}
			cost[label].n += 1
			cost[label].lost += 100.0 * f.lost / f.max
			cost[label].died += 1 if f.died else 0
			cost[label].turns += f.turns
			if f.boss:
				boss_in[not f.died].append(100.0 * f.hp / f.max)
	var labels := cost.keys().filter(func(k: String) -> bool: return cost[k].n >= 6)
	labels.sort_custom(func(a: String, b: String) -> bool: return cost[a].lost / cost[a].n > cost[b].lost / cost[b].n)
	print("fights that cost the most health (share of full health lost, deaths/fights, turns):")
	for k: String in labels.slice(0, 7):
		print("  %-22s %3.0f%%  %d/%d  %.1f turns" % [k, cost[k].lost / cost[k].n, cost[k].died, cost[k].n, float(cost[k].turns) / cost[k].n])
	print("health going into a boss: %.0f%% when the boss was beaten (%d), %.0f%% when it was not (%d)" % [mean(boss_in[true]), boss_in[true].size(), mean(boss_in[false]), boss_in[false].size()])
	# What winners carried against losers who got at least to floor 4 (so both had time to build).
	var deep := lost.filter(func(r: Dictionary) -> bool: return r.run.floor_number >= 4)
	var last_floor := lost.filter(func(r: Dictionary) -> bool: return r.run.floor_number == 9)
	print("relics: %.1f for winners, %.1f for runs lost on floor 9, %.1f for runs lost on floors 4 to 8" % [mean(won.map(func(r: Dictionary) -> int: return r.run.relics.size())),
		mean(last_floor.map(func(r: Dictionary) -> int: return r.run.relics.size())), mean(deep.filter(func(r: Dictionary) -> bool: return r.run.floor_number < 9).map(func(r: Dictionary) -> int: return r.run.relics.size()))])
	for pair: Array in [["won", won], ["lost on floor 4 or deeper", deep]]:
		var group: Array = pair[1]
		if group.is_empty():
			continue
		var own: Array = []
		var levels: Array = []
		var relics: Array = []
		var count: Array = []
		var use := {"strike": 0.0, "guard": 0.0, "own school": 0.0, "other schools": 0.0}
		var total := 0.0
		for r: Dictionary in group:
			var run: Run = r.run
			count.append(run.skills.size())
			relics.append(run.relics.size())
			levels.append(mean(run.skills.map(func(k: Dictionary) -> int: return k.level)))
			own.append(100.0 * run.skills.filter(func(k: Dictionary) -> bool: return Content.skill(k.id).school == kit.id).size() / maxi(1, run.skills.size()))
			for id: String in r.used:
				if id.begins_with("+"):
					continue
				var key: String = id if id in ["strike", "guard"] else ("own school" if Content.skill(id).school == kit.id else "other schools")
				use[key] += r.used[id]
				total += r.used[id]
		var per := {}
		for what: String in ["+unspent", "+bought", "+peal", "+saved"]:
			var t := 0.0
			var turns := 0.0
			for r: Dictionary in group:
				t += r.used.get(what, 0)
				turns += r.used.get("+turns", 0)
			per[what] = t / maxf(1, turns)
		print("%s, each turn: %.2f effort left unspent, %.2f bought with oil, peal at %.2f, %.2f saved by free skills" % [pair[0], per["+unspent"], per["+bought"], per["+peal"], per["+saved"]])
		print("%s (%d): %.1f skills at level %.1f, %.0f%% from its own school, %.1f relics | uses: strike %.0f%%, guard %.0f%%, own school %.0f%%, other schools %.0f%%" % [
			pair[0], group.size(), mean(count), mean(levels), mean(own), mean(relics), 100 * use.strike / total, 100 * use.guard / total, 100 * use["own school"] / total, 100 * use["other schools"] / total])
	# Skills and relics that winners had far more often than those losers.
	if not won.is_empty() and not deep.is_empty():
		for what: String in ["skills", "relics"]:
			var rate := {}
			for pair: Array in [[won, 0], [deep, 1]]:
				for r: Dictionary in pair[0]:
					var ids: Array = r.run.skills.map(func(k: Dictionary) -> String: return k.id) if what == "skills" else r.run.relics
					for id: String in ids:
						if not rate.has(id):
							rate[id] = [0.0, 0.0]
						rate[id][pair[1]] += 100.0 / pair[0].size()
			var ids := rate.keys().filter(func(id: String) -> bool: return rate[id][0] + rate[id][1] >= 25)
			ids.sort_custom(func(a: String, b: String) -> bool: return rate[a][0] - rate[a][1] > rate[b][0] - rate[b][1])
			var name := func(id: String) -> String: return "%s %.0f%%/%.0f%%" % [(Content.skill(id) if what == "skills" else Content.relic(id)).name, rate[id][0], rate[id][1]]
			print("%s winners had more often (winners/losers): %s" % [what, ", ".join(ids.slice(0, 5).map(name))])
			print("%s winners had less often: %s" % [what, ", ".join(ids.slice(-4).map(name))])
