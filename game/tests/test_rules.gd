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

func test_timing_decides_how_hard_a_hit_lands() -> void:
	for pair: Array in [["miss", 6], ["good", 8], ["perfect", 9]]:
		var r := start(["hound"])
		Fight.use(r, Content.strike())
		ok(not Fight.is_yours(r.fight), "a hit waits for its tap")
		Fight.land(r, pair[0])
		same(foe0(r).hp, foe0(r).maxHp - pair[1], "a %s hit" % pair[0])
		same(r.fight.effort, 2, "effort after a strike")

func test_blocking_softens_a_blow_and_ward_holds_the_rest() -> void:
	for pair: Array in [["miss", 15], ["good", 10], ["perfect", 5]]:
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
	same(Fight.damage(r, Content.strike(), foe0(r)), 9, "a strike on broken footing")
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
	same([Content.all("skills").size(), Content.all("relics").size()], [32, 36], "how much there is")
	ok(unique(Content.all("relics").map(func(r: Dictionary) -> String: return r.id)), "relic ids")

func test_winning_opens_the_next_depth_once() -> void:
	var p := Profile.new()
	var r := Run.new(p, 1)
	r.end(true, "")
	ok(p.close(r.to_dict()).newDepth and p.deepest == 1, "a new depth")
	ok(not p.close(r.to_dict()).newDepth, "only once")

func test_a_fixed_seed_gives_a_stable_run() -> void:
	# The browser version checks a fingerprint of these; here they are, from that version.
	var r := Run.new(Profile.new(), 5)
	Player.new(Player.HANDS.average, 9).finish(r)
	same({"tally": r.tally, "dice": r.dice.state, "embers": r.embers, "floor": r.floor_number, "won": r.won, "skills": r.skills, "relics": r.relics},
		{"tally": {"kills": 35, "elites": 1, "bosses": 1, "perfectHits": 63, "perfectBlocks": 8, "bestHit": 61, "broken": 37, "burned": 15, "checksPassed": 3, "lamps": 5, "steps": 340, "fights": 16, "turns": 57, "untouched": 9, "itemsUsed": 8},
		"dice": 597284972, "embers": 138, "floor": 6, "won": false,
		"skills": [{"id": "shoulder", "level": 3}, {"id": "brace", "level": 3}, {"id": "haul", "level": 3}, {"id": "thincut", "level": 3}, {"id": "grit", "level": 3}],
		"relics": ["nettle", "hearth", "restless", "notyet", "longear", "reservoir", "whetstone"]}, "seed 5")
