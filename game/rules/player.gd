class_name Player
extends RefCounted
## Plays whole runs by itself, for balancing and for tests. The game itself does not use it.

## How often a player's taps miss or are only good, and how often a choice is made without thinking.
const HANDS := {
	"poor": {"miss": 0.4, "good": 0.48, "careless": 0.35},
	"average": {"miss": 0.18, "good": 0.56, "careless": 0.22},
	"skilled": {"miss": 0.05, "good": 0.42, "careless": 0.05},
}

## The bot's own luck, apart from the run's dice (a 64-bit xorshift, the same one the other versions use).
class Luck:
	extends RefCounted
	var s: int

	func _init(seed_value: int) -> void:
		s = (seed_value * -7046029254386353131) | 1  # 0x9E3779B97F4A7C15 as a signed number

	func next() -> float:
		s ^= s << 13
		s ^= (s >> 7) & 0x01FFFFFFFFFFFFFF
		s ^= s << 17
		return float((s >> 11) & 0x1FFFFFFFFFFFFF) / 9007199254740992.0

var hands: Dictionary
var luck: Luck
## A routine player never looks at the villain: every turn it uses its skills in the order they sit in, then Strike.
var routine := false
## How far ahead the player weighs a move. 1 takes whatever gains most at once. 2 and 3 play the fight on to the end
## of this turn and one or two more before judging, so they can hold back or set something up.
var turns := 1
## How many of the likeliest moves a player that looks ahead plays out.
const WIDTH := 5
## How often each skill was used, by id, for looking into why runs go as they do.
var used := {}

func _init(how_good: Dictionary, seed_value: int) -> void:
	hands = how_good
	luck = Luck.new(seed_value)

func tap() -> String:
	var r := luck.next()
	return "miss" if r < hands.miss else ("good" if r < hands.miss + hands.good else "perfect")

func any(list: Array) -> Variant:
	return list[int(luck.next() * list.size())]

static func _first_min(list: Array, f: Callable) -> Variant:
	var best: Variant = list[0]
	for i in range(1, list.size()):
		if f.call(list[i]) < f.call(best):
			best = list[i]
	return best

static func _first_max(list: Array, f: Callable) -> Variant:
	var best: Variant = list[0]
	for i in range(1, list.size()):
		if f.call(best) < f.call(list[i]):
			best = list[i]
	return best

## Counts a use. Names that begin with "+" are not skills: turns, effort left unspent, bought or saved, and the peal.
func _note(what: String, n: int) -> void:
	used[what] = used.get(what, 0) + n

## Plays one step of whatever is on screen.
func act(run: Run) -> void:
	match run.stage:
		"map": walk(run)
		"fight": fight(run)
		"check": check(run)
		"reward": choose(run)

## Plays until the run is over. Returns how many steps it took.
func finish(run: Run, limit: int = 20000) -> int:
	var n := 0
	while run.stage != "over" and n < limit:
		act(run)
		n += 1
	return n

func walk(run: Run) -> void:
	var f := run.floor
	if run.hp * 5 < run.max_hp() * 3:
		for i in run.items.size():
			if run.items[i] in ["loaf", "tonic", "linen"]:
				if run.can_use_item(i):
					run.use_on_map(i)
					return
				break
	if run.oil < 12:
		var i := run.items.find("flask")
		if i >= 0:
			run.use_on_map(i)
			return
	var weary := run.hp * 10 < run.max_hp() * 4
	var spots: Array = []
	var marks := f.visible_marks()
	for m: Dictionary in marks:
		if m.kind.k == "stairs" or (Floor.is_foe(m) and Core.same_pt(m.at, f.stairs)):
			continue
		var way: Variant = f.path(run.at, m.at)
		if way == null:
			continue
		var cost: int = way.size()
		if Floor.is_foe(m):
			cost += 60 if weary else 8
		if m.kind.k == "lamp":
			cost -= 20 if weary else 4
		spots.append([m.at, cost])
	for y in Floor.HEIGHT:
		for x in Floor.WIDTH:
			var p := Core.pt(x, y)
			if Core.same_pt(p, run.at) or not f.is_open(p) or not f.is_seen(p):
				continue
			if not Core.beside(p).any(func(q: Dictionary) -> bool: return f.is_open(q) and not f.is_seen(q)):
				continue
			if marks.any(func(m: Dictionary) -> bool: return Core.same_pt(m.at, p)):
				continue
			var way: Variant = f.path(run.at, p)
			if way != null:
				spots.append([p, way.size() + 3])
	# Go down when the oil is running out or there is nothing left worth the walk.
	var done: bool = run.oil < 22 or spots.all(func(s: Array) -> bool: return s[1] > 45)
	if f.is_seen(f.stairs) and done:
		var down: Variant = f.path(run.at, f.stairs)
		if down != null:
			follow(down, run)
			return
	if run.can_descend() and done:
		run.descend()
		return
	var path: Variant = f.path(run.at, _first_min(spots, func(s: Array) -> int: return s[1])[0]) if not spots.is_empty() else null
	if path == null:
		# Everything left is behind something: walk into the nearest thing.
		var ways: Array = []
		for m: Dictionary in marks:
			if Core.same_pt(m.at, run.at):
				continue
			var way: Variant = f.path(run.at, m.at)
			if way != null:
				ways.append(way)
		if not ways.is_empty():
			follow(_first_min(ways, func(w: Array) -> int: return w.size()), run)
		else:
			run.descend()
		return
	follow(path, run)

func follow(path: Array, run: Run) -> void:
	for p: Dictionary in path:
		if run.step(p) or run.stage != "map":
			return

func check(run: Run) -> void:
	if run.check == null:
		return
	if run.check.result != null:
		run.finish_check()
		return
	var ways: Array = Content.check(run.check.id).ways
	var close := run.oil > 35
	var open: Array = range(ways.size()).filter(func(i: int) -> bool: return run.can_try(ways[i], close))
	var need := 0.5 if run.hp * 2 > run.max_hp() else 0.75
	var bold: Array = open.filter(func(i: int) -> bool: return run.odds(ways[i], close) >= need and (ways[i].oil == 0 or run.oil > 40))
	var pick: Variant
	if bold.is_empty():
		pick = open[open.size() - 1] if not open.is_empty() else null
	elif luck.next() < 0.8:
		pick = bold[0]
	else:
		pick = any(bold)
	run.attempt(pick, close)

func choose(run: Run) -> void:
	if run.rewards.is_empty():
		return
	var reward: Dictionary = run.rewards[0]
	var known: Array = run.skills.map(func(s: Dictionary) -> Dictionary: return Content.skill(s.id))
	var worth_of := func(o: Dictionary) -> int:
		match o.k:
			"rest": return 9 if run.hp * 10 < run.max_hp() * 7 else 0
			"practise": return 5 if Content.skill(o.id).isAttack else 4
			"relic": return Content.relic(o.id).rarity + (2 if Content.relic(o.id).stats.has("damage") else 0) + 4
			"item": return 3
			"skill":
				var s: Dictionary = Content.skill(o.id)
				var same: int = known.filter(func(k: Dictionary) -> bool: return k.school == s.school).size()
				var attacks: int = known.filter(func(k: Dictionary) -> bool: return k.isAttack).size()
				return (6 if run.level(o.id) > 0 else 3) + same + (2 if s.isAttack and attacks < 3 else 0) + (-4 if run.skills.size() >= Run.SLOTS and run.level(o.id) == 0 else 0) + _set_up(run, known, s)
		return 0
	var pick: Dictionary = any(reward.offers) if luck.next() < hands.careless else _first_max(reward.offers, worth_of)
	if not run.needs_room(pick):
		run.take(pick)
		return
	if pick.k == "item":
		# With a full pocket: use the find if that is worth doing now, or use something carried and pocket the find.
		if run.can_use_found(pick) and _worth_using_now(run, Content.item(pick.id)):
			run.use_found(pick)
			return
		for i in run.items.size():
			var carried: Dictionary = Content.item(run.items[i])
			if carried.worksOnMap and _worth_using_now(run, carried):
				run.take(pick, i)
				return
	if pick.k != "skill":
		run.skip()
		return
	# Make room only for something that fits better than the odd one out.
	var school: String = Content.skill(pick.id).school
	var odd := -1
	for i in run.skills.size():
		if known[i].school != school and run.skills[i].level == 1:
			odd = i
			break
	if odd >= 0 and known.any(func(k: Dictionary) -> bool: return k.school == school):
		run.take(pick, odd)
	else:
		run.skip()

## How much more (or less) a pay-off skill is worth for what is already known to set it up.
static func _set_up(run: Run, known: Array, s: Dictionary) -> int:
	if s.trick == null:
		return 0
	var others: Array = known.filter(func(k: Dictionary) -> bool: return k.id != s.id)
	var has := func(what: String) -> bool: return others.any(func(k: Dictionary) -> bool: return k[what][0] > 0)
	var trick := func(what: String) -> bool: return others.any(func(k: Dictionary) -> bool: return k.trick != null and k.trick.k == what)
	match s.trick.k:
		"doubleIfWeak": return 3 if has.call("weak") else -2
		"burnNow", "ifBurning": return 3 if has.call("burn") else -3
		"wardHits": return 3 if has.call("ward") else -3
		"doubleIfEvading": return 3 if trick.call("evade") else -3
		"perUsed": return 3 if run.kit == "shadow" or others.any(func(k: Dictionary) -> bool: return k.cost == 0) else -1
		"allEffort": return 3 if run.kit == "hook" else 0
	return 0

func fight(run: Run) -> void:
	if run.fight.swing != null:
		Fight.land(run, tap())
		return
	if run.fight.blow != null:
		Fight.block(run, tap())
		return
	Fight.take_moments(run)
	var m: Variant = plan(run)
	if m == null and _would_buy_effort(run):
		_note("+bought", 1)
		Fight.buy_effort(run)
	elif m == null:
		_note("+turns", 1)
		_note("+unspent", run.fight.effort)
		_note("+peal", run.fight.peal)
		Fight.end_turn(run)
	elif m.has("skill"):
		_note(m.skill.id, 1)
		_note("+saved", m.skill.cost - Fight.cost(run, m.skill))
		Fight.use(run, m.skill, m.target)
	else:
		Fight.use_item(run, m.item, m.target)

## Whether using an item away from a fight would not be a waste.
static func _worth_using_now(run: Run, item: Dictionary) -> bool:
	match item.use.k:
		"heal", "cleanse": return run.max_hp() - run.hp >= item.use.v * 0.6
		"oil": return run.oil + item.use.v <= run.max_oil()
	return false

## Whether a fight is one to spend things on.
static func is_hard(run: Run) -> bool:
	return run.fight.foes.any(func(e: Dictionary) -> bool: return e.elite or Fight.villain_of(e).isBoss) or run.hp * 2 < run.max_hp()

## Oil for effort, when the character can: only in a hard fight, with light left to walk by, and with a use for it.
func _would_buy_effort(run: Run) -> bool:
	if routine or not Fight.can_buy_effort(run) or not is_hard(run) or run.oil - Fight.effort_price(run) < 20:
		return false
	var r := run.clone()
	r.fight.effort += 1
	return plan(r) != null

## Everything that could be done now: { skill, target } for each skill on each foe it could be aimed at, and items in a hard fight.
static func _moves(run: Run) -> Array:
	var moves: Array = []
	var up := Fight.standing(run.fight)
	var book: Array = [Content.strike(), Content.guard_up()]
	for k: Dictionary in run.skills:
		book.append(Content.skill(k.id))
	for s: Dictionary in book:
		if not Fight.can_use(run, s):
			continue
		if s.target == "one":
			for e: Dictionary in up:
				moves.append({"skill": s, "target": e.id})
		else:
			moves.append({"skill": s, "target": null})
	if is_hard(run):
		for i in run.items.size():
			if not run.can_use_item(i):
				continue
			if Content.item(run.items[i]).needsTarget:
				for e: Dictionary in up:
					moves.append({"item": i, "target": e.id})
			else:
				moves.append({"item": i, "target": null})
	return moves

## The next choice in a fight, or null to end the turn: { skill, target } or { item, target }.
func plan(run: Run) -> Variant:
	var moves: Array = []
	var up := Fight.standing(run.fight)
	if routine:
		var order: Array = run.skills.map(func(k: Dictionary) -> Dictionary: return Content.skill(k.id))
		order.append(Content.strike())
		for s: Dictionary in order:
			if Fight.can_use(run, s) and not up.is_empty():
				return {"skill": s, "target": up[0].id if s.target == "one" else null}
		return null
	moves = _moves(run)
	var weighed := _weigh(run, moves)
	var best: Variant = null
	if turns > 1:
		best = _best_ahead(run, weighed)
	else:
		var most := 0.0
		for w: Array in weighed:
			if w[0] > 0.5 and w[0] > most:
				best = w[1]
				most = w[0]
	if best != null and luck.next() < hands.careless:
		best = any(moves)
	return best

## What each move would gain at once, for each point of effort it takes: [gain, move] in the order given.
func _weigh(run: Run, moves: Array) -> Array:
	var now := worth(run)
	var out: Array = []
	for m: Dictionary in moves:
		var r := run.clone()
		_do(r, m)
		var gain := worth(r) - now
		if m.has("skill"):
			# Weighed against the effort it really took, which for Heave is all of it.
			gain /= maxi(1, maxi(Fight.cost(run, m.skill), run.fight.effort - r.fight.effort)) if r.stage == "fight" else maxi(1, Fight.cost(run, m.skill))
		else:
			gain -= 9
		out.append([gain, m])
	return out

## Makes a move on a run, landing every hit on time.
static func _do(r: Run, m: Dictionary) -> void:
	if m.has("skill"):
		Fight.use(r, m.skill, m.target)
		while r.stage == "fight" and r.fight.swing != null:
			Fight.land(r, "good")
	else:
		Fight.use_item(r, m.item, m.target)

## The move a player who only looks at this moment would make, with no slips: the one with the best gain at once, or null.
func _best_now(run: Run) -> Variant:
	var best: Variant = null
	var most := 0.0
	for w: Array in _weigh(run, _moves(run)):
		if w[0] > 0.5 and w[0] > most:
			best = w[1]
			most = w[0]
	return best

## Plays a copy of a fight on to the end of so many turns, this one included, the way the one-turn player would,
## meeting every blow on time. `ended` says this turn is to be ended at once. Returns how good things look then.
## A fight won with turns to spare counts for a little more, because the real fight has slips in it that this one does not.
func _play_on(r: Run, turns_left: int, ended: bool) -> float:
	var first := true
	while turns_left > 0 and r.stage == "fight":
		if not (first and ended):
			for n in 30:
				if r.stage != "fight" or not Fight.is_yours(r.fight):
					break
				var m: Variant = _best_now(r)
				if m == null:
					break
				_do(r, m)
		first = false
		if r.stage != "fight":
			break
		Fight.end_turn(r)
		while r.stage == "fight" and r.fight.blow != null:
			Fight.block(r, "good")
		turns_left -= 1
	return worth(r) + (2.0 * turns_left if r.stage != "fight" and r.stage != "over" else 0.0)

## The choice of a player who looks `turns` turns ahead: each of the likeliest moves, and ending the turn here,
## is played on that far on a copy of the fight, and the one that leaves the fight looking best is taken.
## So it will hold effort back, or set something up at a cost now, when that pays within its view.
func _best_ahead(run: Run, weighed: Array) -> Variant:
	var order: Array = range(weighed.size())
	order.sort_custom(func(a: int, b: int) -> bool: return weighed[a][0] > weighed[b][0] or (weighed[a][0] == weighed[b][0] and a < b))
	var best: Variant = null
	var most := -INF
	for i: int in order.slice(0, WIDTH):
		var m: Dictionary = weighed[i][1]
		var r := run.clone()
		_do(r, m)
		# An item is gone for the rest of the run, which the fight alone does not show.
		var score := _play_on(r, turns, false) - (0.0 if m.has("skill") else 9.0)
		if score > most + 0.01:
			best = m
			most = score
	# Ending the turn here has to be clearly better than the best move to be chosen over it.
	return null if best == null or _play_on(run.clone(), turns, true) > most + 0.01 else best

## How good a fight looks from here, in rough points of health.
func worth(run: Run) -> float:
	if run.stage != "fight":
		return (1000.0 if run.won else -1000.0) if run.stage == "over" else 500.0 + run.hp
	var f := run.fight
	var foes := 0.0
	var coming := 0.0
	for e: Dictionary in Fight.standing(f):
		var next := Fight.next_move(e)
		var burning := mini(e.hp, int(e.burn * (e.burn + 1) / 2.0))
		foes += 7 + e.hp - 0.75 * burning + (-6.0 if e.broken else 1.2 * e.poise) - (4 if e.exposed > 1 else 0)
		# A slippery foe will still halve a hit: worth a cheap one to be rid of that.
		if Fight.will_slip(f, e):
			foes += 6
		if not e.broken and e.burn < e.hp and next.kind == "attack":
			coming += Fight.incoming(run, e) * next.hits
	coming *= maxf(0.2, 1 - 0.45 * f.evade)
	var taken := maxf(0, coming - f.ward)
	var fear := 2.6 if run.hp - taken < 12 else 1.3
	return run.hp * 1.5 - foes - taken * fear - f.burn * f.burn / 2.0 + (5 if f.echo else 0) + f.stoke * 4 + f.nextHit / 12.0 + f.effort * 5 + run.oil * 0.08
