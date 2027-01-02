extends "res://tests/case.gd"
## The rule tests of the browser version (test/rules.test.cjs), test for test and in the same order.
## The three about sessions are in test_session.gd, and the one about the dice is in test_core.gd.

func unique(list: Array) -> bool:
	var seen := {}
	for x: Variant in list:
		if seen.has(x):
			return false
		seen[x] = true
	return true

## Checks that must hold whatever is going on. Returns "" or what is wrong.
func unsound(r: Run) -> String:
	if not r.is_sound():
		return "not sound"
	if not (r.hp <= r.max_hp() and (r.hp > 0 or r.stage == "over")):
		return "health %d of %d" % [r.hp, r.max_hp()]
	if not (r.oil >= 0 and r.oil <= r.max_oil()):
		return "oil %d" % r.oil
	if not (r.skills.size() <= Run.SLOTS and unique(r.skills.map(func(s: Dictionary) -> String: return s.id))):
		return "skills"
	if r.items.size() > r.pocket():
		return "pocket"
	if not unique(r.relics):
		return "a relic twice"
	var numbers: Array = [r.hp, r.oil, r.embers, r.dice.state] + r.tally.values()
	for e: Dictionary in r.fight.foes:
		numbers.append_array([e.hp, e.poise, e.burn, e.ward])
	for n: Variant in numbers:
		if typeof(n) != TYPE_INT:
			return "a number that is not whole: %s" % n
	if r.stage == "fight":
		if not (Fight.is_yours(r.fight) or r.fight.swing != null or r.fight.blow != null):
			return "a fight waiting for nothing"
		if Fight.standing(r.fight).size() > 3:
			return "more than three foes"
		for e: Dictionary in r.fight.foes:
			if not (e.hp <= e.maxHp and e.poise >= 0 and e.burn >= 0 and e.ward >= 0):
				return "a foe out of range"
	return ""

func reload(r: Run) -> Run:
	return Run.from_dict(Core.ints(JSON.parse_string(JSON.stringify(r.to_dict()))))

func test_every_run_ends_and_stays_sound() -> void:
	for n in 24:
		var profile := Profile.new() if n % 2 == 0 else Profile.full()
		profile.kit = Content.SCHOOLS[n % 4]
		profile.deepest = 8
		profile.depth = n % 9
		var run := Run.new(profile, n)
		var player := Player.new(Player.HANDS.skilled if n % 3 == 0 else Player.HANDS.average, n)
		var wrong := ""
		var i := 0
		while i < 20000 and run.stage != "over" and wrong == "":
			player.act(run)
			wrong = unsound(run)
			# A run taken out of a file goes on exactly as it was.
			if i % 60 == 0 and wrong == "":
				var back := reload(run)
				wrong = differ(back.to_dict(), run.to_dict(), "read back")
				run = back
			i += 1
		ok(wrong == "", "run %d, act %d: %s" % [n, i, wrong])
		same(run.stage, "over", "run %d ends" % n)

func test_the_same_choices_give_the_same_run() -> void:
	var play := func() -> Dictionary:
		var r := Run.new(Profile.full(), 5)
		Player.new(Player.HANDS.average, 9).finish(r)
		return r.to_dict()
	same(play.call(), play.call(), "two plays")

# Maps

func test_everything_can_be_walked_to() -> void:
	for seed_value in 300:
		var f := Run.new(Profile.new(), seed_value).floor
		var far := f.reach(f.start)
		for m: Dictionary in f.marks:
			ok(far.has(Floor.index(m.at)), "seed %d: a mark out of reach" % seed_value)
		ok(far[Floor.index(f.stairs)] >= 8, "stairs too close, seed %d" % seed_value)
		ok(f.mark(f.start) == null, "seed %d: something on the start" % seed_value)
		ok(f.marks.any(func(m: Dictionary) -> bool: return m.kind.k == "lamp"), "seed %d: no lamp" % seed_value)

func test_walks_go_round_what_stands_in_the_way() -> void:
	for seed_value in 100:
		var run := Run.new(Profile.new(), seed_value)
		var f := run.floor
		f.light_all()
		for m: Dictionary in f.visible_marks():
			var path: Variant = f.path(run.at, m.at)
			if path == null:
				continue
			ok(Core.same_pt(path[path.size() - 1], m.at) and Core.steps(path[0], run.at) == 1, "seed %d: path ends" % seed_value)
			var clear := true
			for p: Dictionary in path.slice(0, path.size() - 1):
				var on: Variant = f.mark(p)
				if on != null and not on.hidden:
					clear = false
			ok(clear, "seed %d: a path through a mark" % seed_value)

func test_exploring_sees_the_whole_floor() -> void:
	for seed_value in 60:
		var run := Run.new(Profile.new(), seed_value)
		var f := run.floor
		f.marks = []
		run.oil = 1000
		var walks := 0
		var way: Variant = f.way_on(run.at)
		while way != null and walks < 200:
			for p: Dictionary in way:
				if run.step(p):
					break
			walks += 1
			way = f.way_on(run.at)
		var all_seen := true
		for i: int in f.reach(run.at):
			if not f.seen[i]:
				all_seen = false
		ok(walks < 200 and all_seen, "seed %d" % seed_value)

func test_the_lantern_runs_down() -> void:
	var run := Run.new(Profile.new(), 3)
	run.oil = 1
	run.floor.marks = []
	for p: Dictionary in Core.beside(run.at):
		if run.floor.is_open(p):
			run.step(p)
			break
	ok(run.is_dark() and run.sight() == 1 and run.note != "", "dark, short sight and a note")

# Fights: a chosen fight, and nothing left to chance.

func start(foes: Array, skills: Array = [], relics: Array = []) -> Run:
	var r := Run.new(Profile.new(), 1)
	r.skills = skills.map(func(s: String) -> Dictionary: return Run.learned(s))
	r.relics = relics
	r.hp = r.max_hp()
	Fight.start(r, {"k": "foes", "ids": foes, "elite": false})
	return r

func foe0(r: Run) -> Dictionary:
	return r.fight.foes[0]

func test_timing_is_a_small_edge_on_a_hit() -> void:
	for pair: Array in [["miss", 24], ["good", 25], ["perfect", 27]]:
		var r := start(["hound"], ["post"])
		Fight.use(r, Content.skill("post"))
		ok(not Fight.is_yours(r.fight), "a hit waits for its tap")
		Fight.land(r, pair[0])
		same(foe0(r).hp, foe0(r).maxHp - pair[1], "a %s hit" % pair[0])
		same(r.fight.effort, 1, "effort after a skill that costs 2")
	var r := start(["hound"])
	Fight.use(r, Content.strike())
	Fight.land(r, "good")
	same([foe0(r).hp, r.fight.effort], [foe0(r).maxHp - 8, 2], "a strike on time")
	same([Fight.TIMING.hit.perfect / Fight.TIMING.hit.miss < 1.15, Fight.TIMING.block.miss / Fight.TIMING.block.perfect < 1.15], [true, true], "the best tap beats the worst by under 15%")

func test_sharp_skills_are_the_ones_the_ring_pays() -> void:
	for pair: Array in [["miss", 6], ["good", 8], ["perfect", 14]]:
		var r := start(["hound"], ["thincut"])
		Fight.use(r, Content.skill("thincut"))
		Fight.land(r, pair[0])
		same(foe0(r).hp, foe0(r).maxHp - pair[1], "a %s thin cut" % pair[0])

func test_blocking_softens_a_blow_and_ward_holds_the_rest() -> void:
	for pair: Array in [["miss", 11], ["good", 10], ["perfect", 9]]:
		var r := start(["hound"])
		Fight.end_turn(r)
		ok(r.fight.blow != null, "a blow waits")
		Fight.block(r, pair[0])
		same(r.hp, r.max_hp() - pair[1], "a %s block" % pair[0])
		ok(Fight.is_yours(r.fight) and r.fight.turn == 2, "your turn again")
	var r := start(["hound"])
	for n in 3:
		Fight.use(r, Content.guard_up())
	ok(r.fight.ward == 18 and not Fight.can_use(r, Content.guard_up()), "three guards")
	Fight.end_turn(r)
	Fight.block(r, "miss")
	ok(r.hp == r.max_hp() and r.fight.ward == 0, "ward held the blow")

func test_ward_stops_what_else_a_blow_does_and_a_perfect_tap_does_not() -> void:
	# Long Dribble hits for 7 and leaves you weak.
	var r := start(["spitter"])
	foe0(r).step = 1
	Fight.end_turn(r)
	Fight.block(r, "perfect")
	same([r.hp, r.fight.weak], [r.max_hp() - 7, 1], "a perfect block with no ward is still weakened")
	r = start(["spitter"])
	foe0(r).step = 1
	Fight.use(r, Content.guard_up())
	Fight.end_turn(r)
	Fight.block(r, "miss")
	same([r.hp, r.fight.weak], [r.max_hp() - 1, 1], "some of it got through 6 ward, and so did the weakness")
	r = start(["spitter"])
	foe0(r).step = 1
	Fight.use(r, Content.guard_up())
	Fight.use(r, Content.guard_up())
	Fight.end_turn(r)
	Fight.block(r, "miss")
	same([r.hp, r.fight.weak], [r.max_hp(), 0], "12 ward stopped all of it, weakness too")

# Each character earns and spends effort in a way of its own.

func start_as(kit: String, foes: Array, skills: Array = []) -> Run:
	var r := Run.new(Profile.new(), 1)
	r.kit = kit
	r.skills = skills.map(func(s: String) -> Dictionary: return Run.learned(s))
	r.hp = r.max_hp()
	Fight.start(r, {"k": "foes", "ids": foes, "elite": false})
	return r

## Ends the turn and meets every blow on time.
func pass_turn(r: Run) -> void:
	Fight.end_turn(r)
	while r.stage == "fight" and r.fight.blow != null:
		Fight.block(r, "good")

func test_the_long_hook_keeps_unspent_effort() -> void:
	var r := start_as("hook", ["porter"])
	same(Fight.effort_rule(r).k, "keep", "the rule")
	Fight.use(r, Content.guard_up())
	pass_turn(r)
	same(r.fight.effort, 5, "2 kept and 3 new")
	pass_turn(r)
	same(r.fight.effort, 6, "kept up to 6")
	pass_turn(r)
	same(r.fight.effort, 6, "and no further")

func test_the_spare_wick_buys_effort_with_oil() -> void:
	var r := start_as("flame", ["porter"])
	var oil := r.oil
	same([Fight.effort_price(r), Fight.can_buy_effort(r)], [4, true], "the first point costs 4 oil")
	Fight.buy_effort(r)
	Fight.buy_effort(r)
	same([r.fight.effort, r.oil, Fight.effort_price(r)], [5, oil - 12, 12], "two bought, and the third costs 12")
	Fight.buy_effort(r)
	same([r.fight.effort, r.oil, Fight.effort_price(r), Fight.can_buy_effort(r)], [6, oil - 24, 0, false], "three is the most in a turn")
	Fight.buy_effort(r)
	same([r.fight.effort, r.oil], [6, oil - 24], "a fourth does nothing")
	for n in 6:
		Fight.use(r, Content.guard_up())
	pass_turn(r)
	same([r.fight.effort, Fight.effort_price(r)], [3, 4], "the next turn starts over")
	r.oil = 3
	Fight.buy_effort(r)
	same([r.fight.effort, r.oil, Fight.can_buy_effort(r)], [3, 3, false], "no oil, no more effort")
	r = start_as("hook", ["porter"])
	Fight.buy_effort(r)
	same([r.fight.effort, Fight.effort_price(r)], [3, 0], "the others cannot")

func test_the_hand_bell_peals_while_nothing_gets_through() -> void:
	# The hound hits for 10, then 10, then 16.
	var r := start_as("bell", ["hound"])
	pass_turn(r)
	same([r.fight.effort, r.hp], [3, r.max_hp() - 10], "a blow got through, so 3")
	Fight.use(r, Content.guard_up())
	Fight.use(r, Content.guard_up())
	pass_turn(r)
	same([r.fight.effort, r.fight.peal], [4, 1], "nothing got through, so 4")
	for n in 3:
		Fight.use(r, Content.guard_up())
	pass_turn(r)
	same(r.fight.effort, 5, "and again, 5")
	Fight.use(r, Content.guard_up())
	Fight.use(r, Content.guard_up())
	pass_turn(r)
	same(r.fight.effort, 5, "5 is the most")
	pass_turn(r)
	same([r.fight.effort, r.fight.peal], [3, 0], "a blow got through, and it is 3 again")
	r = start_as("hook", ["hound"])
	for n in 3:
		Fight.use(r, Content.guard_up())
	pass_turn(r)
	same(r.fight.effort, 3, "the others do not peal")

func test_the_soft_shoes_have_less_effort_and_every_third_skill_free() -> void:
	var r := start_as("shadow", ["porter"], ["post"])
	var post: Dictionary = Content.skill("post")
	same([r.fight.effort, Fight.cost(r, post), Fight.cost(r, Content.strike())], [2, 2, 1], "2 effort, and the first skill costs what it costs")
	Fight.use(r, Content.guard_up())
	Fight.use(r, Content.guard_up())
	same([r.fight.effort, Fight.cost(r, post), Fight.can_use(r, post)], [0, 0, true], "the third is free, whatever it costs")
	Fight.use(r, post)
	Fight.land(r, "good")
	same([foe0(r).hp < foe0(r).maxHp, Fight.cost(r, Content.strike()), Fight.can_use(r, Content.strike())], [true, 1, false], "and the fourth is paid for")
	pass_turn(r)
	same([r.fight.usedNow, r.fight.effort, Fight.cost(r, Content.strike())], [0, 2, 1], "the count starts over each turn")
	r = start_as("hook", ["porter"], ["post"])
	Fight.use(r, Content.guard_up())
	Fight.use(r, Content.guard_up())
	same(Fight.can_use(r, post), false, "the others pay every time")

## Uses a skill that hits and lands every hit of it on time.
func hit_with(r: Run, skill_id: String, on: Variant = null) -> void:
	Fight.use(r, Content.strike() if skill_id == "strike" else Content.skill(skill_id), on)
	while r.stage == "fight" and r.fight.swing != null:
		Fight.land(r, "good")

func test_a_plated_villain_shrugs_off_small_hits() -> void:
	# The Moss Bailiff is Plated 2.
	var r := start(["bailiff"], ["post"])
	var full: int = foe0(r).maxHp
	same([Fight.damage(r, Content.strike(), foe0(r)), Fight.damage(r, Content.skill("post"), foe0(r))], [6, 23], "what the skills say they will do")
	hit_with(r, "strike")
	same(foe0(r).hp, full - 6, "a strike of 8 does 6")
	hit_with(r, "post")
	same(foe0(r).hp, full - 6 - 23, "a big hit loses the same 2, which is far less of it")
	foe0(r).burn = 5
	pass_turn(r)
	same(foe0(r).hp, full - 6 - 23 - 5, "burn does not care about plates")
	foe0(r).poise = 1
	hit_with(r, "strike")
	ok(foe0(r).broken, "the hit that breaks its footing is still plated")
	var before: int = foe0(r).hp
	hit_with(r, "strike")
	same(before - foe0(r).hp, 12, "with its footing broken the plates hang open: 8, half as much again, nothing off")

func test_a_barbed_villain_costs_you_for_every_hit() -> void:
	# The Barrow Goose is Barbed 2.
	var r := start(["goose"])
	hit_with(r, "strike")
	same(r.hp, r.max_hp() - 2, "a hit costs 2")
	Fight.use(r, Content.guard_up())
	hit_with(r, "strike")
	same([r.hp, r.fight.ward], [r.max_hp() - 2, 4], "ward takes the barbs first")
	r = start(["goose"])
	foe0(r).broken = true
	hit_with(r, "strike")
	same(r.hp, r.max_hp(), "no barbs while its footing is broken")
	r = start(["goose"])
	foe0(r).burn = 4
	Fight.end_turn(r)
	ok(foe0(r).hp == foe0(r).maxHp - 4 and r.fight.blow != null, "burn does not touch the barbs")
	r = start(["goose"])
	foe0(r).hp = 5
	hit_with(r, "strike")
	same([r.hp, r.stage != "fight"], [r.max_hp(), true], "the hit that fells it is free")
	r = start(["goose"])
	r.hp = 2
	hit_with(r, "strike")
	same([r.stage, r.won, r.ending], ["over", false, "Barrow Goose"], "barbs can be the end of you, and the page says whose")

func test_a_slippery_villain_slips_half_of_the_first_hit_each_turn() -> void:
	# The Wick Thief is Slippery.
	var r := start(["thief"], ["flurry", "post"])
	var full: int = foe0(r).maxHp
	same([Fight.damage(r, Content.strike(), foe0(r)), Fight.damage(r, Content.skill("post"), foe0(r))], [4, 13], "the skills say half")
	hit_with(r, "strike")
	same([foe0(r).hp, foe0(r).poise, r.fight.effort], [full - 4, foe0(r).maxPoise - 1, 2], "the first hit is a graze for half, and still knocks its footing")
	same(Fight.damage(r, Content.skill("post"), foe0(r)), 25, "now the big one says 25")
	hit_with(r, "post")
	same(foe0(r).hp, full - 4 - 25, "the second lands whole")
	pass_turn(r)
	hit_with(r, "flurry")
	same(foe0(r).hp, full - 29 - 10, "next turn it slips half of one of three quick hits of 4")
	pass_turn(r)
	foe0(r).broken = true
	hit_with(r, "strike")
	same(foe0(r).hp, full - 39 - 12, "with its footing broken it cannot slip anything")
	var old: Dictionary = r.fight.duplicate(true)
	ok(Fight.fits(old), "a fight with a slipped hit in it saves and loads")

func test_heave_spends_everything() -> void:
	var r := start_as("hook", ["hound"], ["heave"])
	var heave: Dictionary = Content.skill("heave")
	same([Fight.times(r, heave), Fight.damage_shown(r, heave)], [3, 30], "3 effort, so 10 three times over")
	pass_turn(r)
	same([r.fight.effort, Fight.damage_shown(r, heave)], [6, 60], "a turn held back, and it says 60")
	var before: int = foe0(r).hp
	Fight.use(r, heave)
	same([r.fight.effort, r.fight.swingTimes], [0, 6], "all of it is spent on the way in")
	Fight.land(r, "good")
	ok(before - foe0(r).hp == 60 and foe0(r).broken, "one hit of 60, and 6 to its footing, which breaks it")
	r = start_as("hook", ["hound"], ["heave"])
	hit_with(r, "strike")
	hit_with(r, "strike")
	before = foe0(r).hp
	hit_with(r, "heave")
	same(before - foe0(r).hp, 10, "with 1 effort left it is a hit of 10")

func test_catch_the_swing_breaks_a_wound_up_villain() -> void:
	# The Rope Eel winds up, then hits for 21.
	var r := start(["eel"], ["catch"])
	ok(not Fight.is_winding(foe0(r)), "it has not wound up yet")
	pass_turn(r)
	ok(Fight.is_winding(foe0(r)), "now it has")
	hit_with(r, "catch")
	ok(foe0(r).broken and foe0(r).hp == foe0(r).maxHp - 10, "the catch hits for 10 and breaks its footing outright")
	pass_turn(r)
	same(r.hp, r.max_hp(), "and the big blow never comes")
	r = start(["hound"], ["catch"])
	hit_with(r, "catch")
	ok(not foe0(r).broken and foe0(r).poise == foe0(r).maxPoise, "on anything else it is only a hit")
	r = start(["triphammer"], ["catch"])
	pass_turn(r)
	ok(Fight.is_winding(foe0(r)), "a heavy blow counts as wound up without a turn spent readying")

func test_flashover_and_smother_pay_off_burn() -> void:
	var r := start(["bailiff", "spitter"], ["flashover", "smother"])
	foe0(r).burn = 6
	var full: Array = r.fight.foes.map(func(e: Dictionary) -> int: return e.hp)
	Fight.use(r, Content.skill("flashover"))
	same([full[0] - r.fight.foes[0].hp, full[1] - r.fight.foes[1].hp, foe0(r).burn], [9, 0, 6], "the burning one takes its burn and half again, plates or not, and keeps burning")
	r = start(["hound", "hound"], ["smother"])
	r.fight.foes[1].burn = 3
	Fight.use(r, Content.skill("smother"), r.fight.foes[0].id)
	same([r.fight.foes[0].weak, r.fight.foes[0].poise], [2, 4], "smother weakens a foe that is not burning")
	r = start(["hound", "hound"], ["smother"])
	r.fight.foes[1].burn = 3
	Fight.use(r, Content.skill("smother"), r.fight.foes[1].id)
	same([r.fight.foes[1].weak, r.fight.foes[1].poise], [2, 1], "and knocks 3 footing out of one that is")

func test_knell_and_toll_pay_off_weakness_and_ward() -> void:
	var r := start(["hound"], ["knell", "toll"])
	var full: int = foe0(r).maxHp
	hit_with(r, "knell")
	same(foe0(r).hp, full - 9, "knell on a steady foe")
	r = start(["hound"], ["knell", "toll"])
	foe0(r).weak = 1
	hit_with(r, "knell")
	same(foe0(r).hp, full - 18, "double on a weak one")
	Fight.use(r, Content.guard_up())
	same(Fight.damage_shown(r, Content.skill("toll")), 6, "toll says as much as your ward")
	pass_turn(r)
	r.fight.ward = 12
	var before: int = foe0(r).hp
	hit_with(r, "toll")
	same([before - foe0(r).hp, r.fight.ward], [12, 12], "it hits for the ward and the ward stays")

func test_twist_the_knife_and_from_nowhere_pay_off_a_busy_turn() -> void:
	var r := start(["hound"], ["twist", "nowhere", "sidestep"])
	var full: int = foe0(r).maxHp
	hit_with(r, "twist")
	same(foe0(r).hp, full - 4, "first thing in a turn, the twist is 4")
	r = start_as("shadow", ["hound"], ["twist", "grit", "quick"])
	hit_with(r, "grit")
	Fight.use(r, Content.skill("quick"))
	var twist: Dictionary = Content.skill("twist")
	same([Fight.cost(r, twist), Fight.damage(r, twist, foe0(r))], [0, 12], "third in a turn it is free for the Soft Shoes and says 12")
	var before: int = foe0(r).hp
	hit_with(r, "twist")
	same(before - foe0(r).hp, 12, "and does 12")
	r = start(["hound"], ["nowhere", "sidestep"])
	same(Fight.damage_shown(r, Content.skill("nowhere")), 15, "from nowhere, with nothing set up")
	Fight.use(r, Content.skill("sidestep"))
	hit_with(r, "nowhere")
	same([full - foe0(r).hp, r.fight.evade], [30, 1], "double with a sidestep ready, and the sidestep is still there")

## Plays one fight to its end with a test player whose choices and taps never slip. Returns the health left, or 0 if it lost.
func fight_out(turns: int, kit: String, foes: Array, skills: Array) -> int:
	var r := start_as(kit, foes, skills)
	var bot := Player.new({"miss": 0.0, "good": 1.0, "careless": 0.0}, 3)
	bot.turns = turns
	var steps := 0
	while r.stage == "fight" and steps < 600:
		bot.fight(r)
		steps += 1
	ok(steps < 600, "a player looking %d ahead finishes its fight with %s" % [turns, foes])
	same(unsound(r), "", "and leaves the run sound")
	return r.hp if r.stage != "over" else 0

func test_players_that_look_ahead() -> void:
	same(Player.new(Player.HANDS.average, 1).turns, 1, "a test player takes the best move at once unless told to look ahead")
	var fights := [
		["hook", ["hound"], ["shoulder", "haul", "brace", "heave"]],
		["hook", ["eel", "thief"], ["shoulder", "brace", "heave", "catch"]],
		["flame", ["bailiff"], ["spill", "longwick", "trim", "flashover"]],
		["flame", ["thief", "spitter"], ["spill", "longwick", "trim", "flashover"]],
		["bell", ["eel", "nipper"], ["lowbell", "hymn", "carry", "knell"]],
		["bell", ["bailiff"], ["lowbell", "hymn", "carry", "knell"]],
		["shadow", ["hound"], ["thincut", "sidestep", "grit", "twist"]],
		["shadow", ["thief", "reader"], ["thincut", "sidestep", "grit", "twist"]],
	]
	var left := [0, 0, 0]
	for f: Array in fights:
		for turns: int in [1, 2, 3]:
			left[turns - 1] += fight_out(turns, f[0], f[1], f[2])
	print("    health left over 8 fights, looking 1, 2 and 3 turns ahead: %s" % [left])
	ok(left[1] >= left[0], "looking two turns ahead keeps at least as much health as taking the best move at once: %s" % [left])
	# The same fight, the same player: the same choices.
	same(fight_out(2, "hook", ["hound"], ["shoulder", "haul", "brace", "heave"]), fight_out(2, "hook", ["hound"], ["shoulder", "haul", "brace", "heave"]), "a player that looks ahead plays the same fight the same way twice")

func test_a_fight_saved_before_the_effort_rules_still_loads() -> void:
	var r := start(["hound"])
	var old: Dictionary = r.fight.duplicate(true)
	for k: String in ["usedNow", "bought", "peal", "gotThrough", "swingTimes", "slipped"]:
		old.erase(k)
	ok(Fight.fits(old), "it is taken")
	same([old.usedNow, old.bought, old.peal, old.gotThrough, old.swingTimes, old.slipped], [0, 0, 0, false, 1, []], "with the new parts at rest")
	old.peal = 40
	ok(not Fight.fits(old), "but not with a peal that cannot be")

func test_rings_judge_taps() -> void:
	var ring := Ring.new(1, 1)
	same([ring.judge(1.05), ring.judge(0.95), ring.judge(1.15), ring.judge(0.85)], ["perfect", "perfect", "good", "good"], "taps")
	ok(ring.judge(0.5) == "miss" and ring.judge(1.3) == "miss" and ring.end() < 1.3, "misses")
	var r := start(["hound"], [], ["steady"])
	ok(Ring.waiting(r, false) == null, "no ring while choosing")
	Fight.use(r, Content.strike())
	var usual := Ring.waiting(r, false)
	var slow := Ring.waiting(r, true)
	ok(slow.seconds > usual.seconds and slow.good > usual.good and usual.perfect > ring.perfect, "slow rings and wider windows")
	var heavy := start(["bailiff"])
	foe0(heavy).step = 2
	Fight.end_turn(heavy)
	ok(heavy.fight.blow != null and Ring.waiting(heavy, false) == null, "a heavy blow has no ring")

func test_heavy_blows_ignore_timing() -> void:
	var r := start(["bailiff"])
	foe0(r).step = 2
	var n := Fight.incoming(r, foe0(r))
	Fight.end_turn(r)
	Fight.block(r, "perfect")
	same(r.hp, r.max_hp() - n, "health after a heavy blow")

func test_broken_footing_costs_a_move_and_hurts_more() -> void:
	var r := start(["hound"], ["topple"])
	Fight.use(r, Content.skill("topple"))
	Fight.land(r, "miss")
	ok(foe0(r).broken, "broken")
	same(Fight.damage(r, Content.strike(), foe0(r)), 12, "a strike on broken footing")
	Fight.end_turn(r)
	ok(r.hp == r.max_hp() and Fight.is_yours(r.fight) and not foe0(r).broken, "it lost its move")
	same(foe0(r).poise, foe0(r).maxPoise + 1, "footing comes back stronger")

func test_burn_bites_and_fades() -> void:
	var r := start(["hound"], ["scatter"])
	Fight.use(r, Content.skill("scatter"))
	same(foe0(r).burn, 7, "burn")
	Fight.end_turn(r)
	same([foe0(r).burn, foe0(r).hp, foe0(r).poise], [6, foe0(r).maxHp - 7, foe0(r).maxPoise - 2], "after its turn")

func test_skills_wait_their_turn() -> void:
	var r := start(["bailiff"], ["haul"])
	var haul: Dictionary = Content.skill("haul")
	Fight.use(r, haul)
	Fight.land(r, "good")
	ok(not Fight.can_use(r, haul), "waiting at once")
	Fight.end_turn(r)
	Fight.block(r, "perfect")
	ok(not Fight.can_use(r, haul), "waiting a turn later")
	Fight.end_turn(r)
	ok(Fight.can_use(r, haul), "ready again")

func test_sidesteps_and_echoes() -> void:
	var r := start(["hound"], ["sidestep", "echo", "shoulder"])
	Fight.use(r, Content.skill("sidestep"))
	Fight.end_turn(r)
	ok(r.hp == r.max_hp() and Fight.is_yours(r.fight), "the blow missed")
	Fight.use(r, Content.skill("echo"))
	Fight.use(r, Content.skill("shoulder"))
	same(r.fight.swing.left, 2, "an echoed hit lands twice")
	Fight.land(r, "miss")
	Fight.land(r, "miss")
	ok(foe0(r).hp <= foe0(r).maxHp - 16, "both landed")

func test_bosses_change_their_habits() -> void:
	var r := start(["penstock"])
	foe0(r).hp = int(foe0(r).maxHp / 2.0) + 1
	Fight.use(r, Content.strike())
	Fight.land(r, "good")
	ok(foe0(r).angry, "angry")
	same(Fight.next_move(foe0(r)).name, "Undertow", "its next move")
	ok(r.fight.moments.any(func(m: Dictionary) -> bool: return m.beat.k == "foeAngry"), "the screen is told")

func test_the_one_that_will_not_let_go() -> void:
	var r := start(["hound"], [], ["notyet"])
	r.hp = 1
	Fight.end_turn(r)
	Fight.block(r, "miss")
	ok(r.stage == "fight" and r.hp == int(r.max_hp() / 3.0), "saved once")
	r.hp = 1
	Fight.end_turn(r)
	Fight.block(r, "miss")
	ok(r.stage == "over" and not r.won, "not twice")
	same(r.ending, "Lockside Hound", "what ended it")

func test_winning_offers_skills() -> void:
	var r := start(["nipper"])
	foe0(r).hp = 1
	Fight.use(r, Content.strike())
	Fight.land(r, "miss")
	ok(r.stage == "reward" and r.rewards[0].kind.k == "skill" and r.rewards[0].offers.size() == 3, "three skills on offer")
	r.skip()
	ok(r.stage != "fight", "back out of the fight")

func test_a_full_set_makes_room() -> void:
	var r := start(["nipper"], ["shoulder", "haul", "brace", "spill", "trim"])
	var grit := {"k": "skill", "id": "grit"}
	r.rewards = [{"kind": {"k": "skill"}, "offers": [grit, {"k": "skill", "id": "haul"}]}]
	r.stage = "reward"
	r.take(grit)
	same(r.stage, "reward", "nothing taken without saying what leaves")
	r.take(grit, 0)
	same(r.skills.map(func(s: Dictionary) -> String: return s.id), ["grit", "haul", "brace", "spill", "trim"], "the first made way")

func found(r: Run, item_id: String) -> Dictionary:
	var o := r.make_offer("item", item_id)
	r.rewards = [{"kind": {"k": "item"}, "offers": [o]}]
	r.stage = "reward"
	return o

func test_a_full_pocket_uses_what_it_can_before_it_lets_go() -> void:
	var r := Run.new(Profile.new(), 3)
	r.items = ["tonic", "shot", "flask"].slice(0, r.pocket())
	same(r.items.size(), r.pocket(), "the pocket is full")
	r.hp = 10
	var loaf := found(r, "loaf")
	ok(r.needs_room(loaf) and r.can_use_found(loaf), "a loaf found with no room can be eaten on the spot")
	r.take(loaf, 0)
	same([r.hp, r.items[0], r.tally.itemsUsed, r.stage], [32, "loaf", 1, "map"], "the tonic is drunk, not thrown away, and the loaf takes its place")
	var stub := found(r, "stub")
	ok(not r.can_use_found(stub), "a candle stub is no use outside a fight")
	r.use_found(stub)
	same(r.stage, "reward", "so it cannot be used where it lies")
	r.take(stub, 1)
	same([r.hp, r.items, r.tally.itemsUsed], [32, ["loaf", "stub", "flask"].slice(0, r.pocket()), 1], "the shot is only left behind")
	var tonic := found(r, "tonic")
	r.use_found(tonic)
	same([r.hp, r.items.has("tonic"), r.tally.itemsUsed, r.stage], [mini(r.max_hp(), 54), false, 2, "map"], "a found tonic drunk where it lies, and the pocket is as it was")
	r.oil = 30
	var chalk := found(r, "chalk")
	r.take(chalk, r.items.find("flask"))
	same([r.oil, r.items.has("flask"), r.items.has("chalk")], [50, false, true], "the flask is poured into the lamp before the chalk is pocketed")

func test_linen_heals_on_the_map_too() -> void:
	var r := Run.new(Profile.new(), 3)
	r.items = ["linen"]
	r.hp = 10
	ok(r.can_use_item(0), "it can be used on the map")
	r.use_on_map(0)
	same([r.hp, r.items], [17, []], "7 health, and it is used up")

# Checks and the Guild

func test_odds_match_the_die() -> void:
	var r := Run.new(Profile.new(), 2)
	var odds := r.odds(Content.check("cork").ways[0], true)
	var passed := 0
	for i in 4000:
		r.stage = "check"
		r.check = {"id": "cork", "result": null}
		r.oil = 70
		r.attempt(0, true)
		if r.check.result.passed:
			passed += 1
	ok(absf(passed / 4000.0 - odds) < 0.03, "passed %d of 4000 at odds %s" % [passed, odds])
	same(r.oil, 65, "the lamp held close costs oil")

func test_every_check_has_a_way_that_is_always_open() -> void:
	var r := Run.new(Profile.new(), 2)
	r.oil = 0
	for c: Dictionary in Content.all("checks"):
		ok(c.ways.any(func(w: Dictionary) -> bool: return r.can_try(w, false)), c.id)
	for n: int in [1, 2, 3]:
		same(Content.all("checks").filter(func(c: Dictionary) -> bool: return c.region == n).size(), 8, "checks in region %d" % n)

func test_effects_of_every_outcome_are_safe() -> void:
	for c: Dictionary in Content.all("checks"):
		for i: int in c.ways.size():
			for passed: bool in ([true, false] if c.ways[i].bad != null else [true]):
				var r := Run.new(Profile.new(), 7)
				r.stage = "check"
				r.check = {"id": c.id, "result": {"way": i, "die": null, "bonus": 0, "passed": passed}}
				r.finish_check()
				ok(r.stage != "check", "%s way %d moves on" % [c.id, i])
				same(unsound(r), "", "%s way %d %s" % [c.id, i, passed])

func test_embers_buy_things() -> void:
	var p := Profile.new()
	var health: Dictionary = Profile.upgrade("health")
	p.embers = 100
	p.buy(health)
	ok(p.embers == 80 and Run.new(p, 1).max_hp() == 58, "bought health")
	p.embers = 0
	p.buy(health)
	same(p.rank("health"), 1, "nothing bought with nothing")
	ok(unique(Profile.upgrades().map(func(u: Dictionary) -> String: return u.id)), "upgrade ids")
	same([Content.all("skills").size(), Content.all("relics").size()], [40, 36], "how much there is")
	ok(unique(Content.all("relics").map(func(r: Dictionary) -> String: return r.id)), "relic ids")

func test_winning_opens_the_next_depth_once() -> void:
	var p := Profile.new()
	var r := Run.new(p, 1)
	r.end(true, "")
	ok(p.close(r.to_dict()).newDepth and p.deepest == 1, "a new depth")
	ok(not p.close(r.to_dict()).newDepth, "only once")
