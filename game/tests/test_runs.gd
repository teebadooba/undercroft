extends "res://tests/case.gd"
## Whole runs played by the bot must go exactly as they do in the JavaScript version:
## the same state after every act, the same rings, and the same saved run at the end.

const STAGES := ["map", "fight", "check", "reward", "over"]

## The numbers a checksum is made from. Keep in step with tools/golden-runs.cjs.
static func digest(run: Run) -> Array:
	var f := run.fight
	var out: Array = [STAGES.find(run.stage), run.floor_number, run.at.x, run.at.y, run.hp, run.oil, run.embers, run.dice.state,
		run.rewards.size(), run.skills.size(), run.relics.size(), run.items.size(), run.floor.marks.size(), run.floor.seen.count(true),
		f.turn, f.effort, f.ward, f.burn, f.weak, f.exposed, f.evade, f.nextHit, f.stoke,
		f.swing.left if f.swing != null else -1, f.blow.left if f.blow != null else -1]
	for e: Dictionary in f.foes:
		out.append_array([e.hp, e.poise, e.ward, e.burn, e.weak, e.exposed, e.step, e.might, 1 if e.broken else 0, 1 if e.angry else 0])
	return out

static func checksum(list: Array) -> int:
	var h := 0x811C9DC5
	for v: int in list:
		h = Core.imul(h ^ (v & Core.MASK), 16777619)
	return h

static func begin(c: Dictionary) -> Run:
	var profile := Profile.full() if c.full else Profile.new()
	if c.full:
		profile.deepest = 8
		profile.depth = c.depth
		profile.kit = c.kit
	return Run.new(profile, c.seed)

func test_bot_runs_match_the_javascript() -> void:
	var cases: Array = golden("runs")
	var only := OS.get_environment("RUNS")  # RUNS=12 plays only the first 12, for a quick look.
	if only != "":
		cases = cases.slice(0, int(only))
	var number := -1
	for c: Dictionary in cases:
		number += 1
		var label := "run %d (%s, %s, seed %d)" % [number, c.hands, "everything" if c.full else "fresh", c.seed]
		var run := begin(c)
		var bot := Player.new(Player.HANDS[c.hands], c.bot)
		var sums: Array = c.sums
		var rings := {}
		for r: Array in c.rings:
			rings[r[0]] = r
		var n := 0
		var good := true
		while true:
			if n >= sums.size() or checksum(digest(run)) != sums[n]:
				good = false
				ok(false, "%s differs at act %d: %s" % [label, n, digest(run)])
				break
			if c.shots.has(str(n)):
				same(run.to_dict(), c.shots[str(n)], "%s saved at act %d" % [label, n])
			if rings.has(n):
				var want: Array = rings[n]
				var ring := Ring.waiting(run, false)
				var slow := Ring.waiting(run, true)
				same([n] if ring == null else [n, ring.seconds, ring.good, ring.perfect, slow.seconds, slow.end()], want, "%s ring at act %d" % [label, n])
			if run.stage == "over" or n >= 20000:
				break
			bot.act(run)
			n += 1
		if not good:
			break
		ok(n == sums.size() - 1, "%s ends after %d acts, not %d" % [label, sums.size() - 1, n])
		same(run.to_dict(), c.end, label + " at the end")
		same(Run.from_dict(c.end).to_dict(), c.end, label + " read back")

func test_timing_numbers_are_the_ones_in_the_tables() -> void:
	same(Fight.TIMING, Content.data().timing, "timing")
	same(Player.HANDS, Content.data().hands, "hands")
	same({"slots": Run.SLOTS, "topLevel": Run.TOP_LEVEL, "lampOil": Run.LAMP_OIL, "lampBonus": Run.LAMP_BONUS}, Content.data().run, "run numbers")
