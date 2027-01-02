class_name Fight
## The fight rules. A fight is plain data kept on the run as `run.fight`, so it saves as it is;
## every rule here is a function that takes the run.
##
## A foe is { id, kind, elite, maxHp, maxPoise, power, hp, poise, ward, burn, weak, exposed, might, broken, angry, step, breaks }.
## A moment is { beat, look }: something that happened, and how things stood just after, for the screen to play back.

## What a tap on the ring is worth. A hit is multiplied, and so is the damage of a blow that is blocked.
## What a tap does to a number. An on-time tap ("good") is the number itself, and so is every tap with the rings off.
## "sharp" is for the few skills that are built around the ring.
const TIMING := {
	"hit": {"miss": 0.94, "good": 1.0, "perfect": 1.06},
	"block": {"miss": 1.06, "good": 1.0, "perfect": 0.94},
	"sharp": {"miss": 0.8, "good": 1.0, "perfect": 1.8},
}

static func fresh() -> Dictionary:
	return {
		"foes": [], "turn": 0, "effort": 0, "ward": 0, "burn": 0, "weak": 0, "exposed": 0, "evade": 0, "nextHit": 0, "stoke": 0, "echo": false,
		"waits": {},     # Turns until a skill is ready again.
		"swing": null,   # { skill, level, target, left, of }: a skill part way through its hits.
		"blow": null,    # { foe, left, of }: a blow waiting for a block.
		"queue": [], "exposedAtStart": 0, "effortNext": 0, "played": 0, "bellUsed": false, "struck": false, "foesTurn": false, "hurtHere": false, "nextID": 0, "moments": [],
		# For each character's own effort rule: skills used this turn, effort bought with oil this turn,
		# how far the peal has built, and whether a blow got through since your last turn.
		"usedNow": 0, "bought": 0, "peal": 0, "gotThrough": false,
		# How many times over the skill in progress hits (Heave, Twist the Knife), and the slippery foes that have already slipped a hit this turn.
		"swingTimes": 1, "slipped": [],
	}

## What a fight saved before a rule was added does not have yet.
const _LATER := {"usedNow": 0, "bought": 0, "peal": 0, "gotThrough": false, "swingTimes": 1, "slipped": []}

const _FOE := {"id": TYPE_INT, "kind": TYPE_STRING, "elite": TYPE_BOOL, "maxHp": TYPE_INT, "maxPoise": TYPE_INT, "power": TYPE_FLOAT, "hp": TYPE_INT, "poise": TYPE_INT,
	"ward": TYPE_INT, "burn": TYPE_INT, "weak": TYPE_INT, "exposed": TYPE_INT, "might": TYPE_INT, "broken": TYPE_BOOL, "angry": TYPE_BOOL, "step": TYPE_INT, "breaks": TYPE_INT}
const _SHAPE := {
	"foes": [_FOE], "turn": TYPE_INT, "effort": TYPE_INT, "ward": TYPE_INT, "burn": TYPE_INT, "weak": TYPE_INT, "exposed": TYPE_INT, "evade": TYPE_INT, "nextHit": TYPE_INT, "stoke": TYPE_INT, "echo": TYPE_BOOL,
	"waits": {"*": TYPE_INT},
	"swing": {"?": {"skill": TYPE_STRING, "level": TYPE_INT, "target": {"?": TYPE_INT}, "left": TYPE_INT, "of": TYPE_INT}},
	"blow": {"?": {"foe": TYPE_INT, "left": TYPE_INT, "of": TYPE_INT}},
	"queue": [TYPE_INT], "exposedAtStart": TYPE_INT, "effortNext": TYPE_INT, "played": TYPE_INT, "bellUsed": TYPE_BOOL, "struck": TYPE_BOOL, "foesTurn": TYPE_BOOL, "hurtHere": TYPE_BOOL, "nextID": TYPE_INT,
	"usedNow": TYPE_INT, "bought": TYPE_INT, "peal": TYPE_INT, "gotThrough": TYPE_BOOL, "swingTimes": TYPE_INT, "slipped": [TYPE_INT],
	"moments": [{"beat": {"k": TYPE_STRING}, "look": {"hp": TYPE_INT, "ward": TYPE_INT, "effort": TYPE_INT, "foes": [_FOE]}}],
}

## Whether a dictionary from a file can be used as a fight.
static func fits(f: Variant) -> bool:
	if typeof(f) == TYPE_DICTIONARY:
		for k: String in _LATER:
			if not f.has(k):
				f[k] = _LATER[k].duplicate() if typeof(_LATER[k]) == TYPE_ARRAY else _LATER[k]
	if not Core.fits(f, _SHAPE):
		return false
	if f.usedNow < 0 or f.bought < 0 or f.peal < 0 or f.peal > 9 or f.swingTimes < 1 or f.swingTimes > 99:
		return false
	var ids := {}
	for e: Dictionary in f.foes:
		if ids.has(e.id) or e.step < 0 or e.maxHp < 1:
			return false
		# Only a villain with a second set of habits can have changed to them.
		if e.angry and (not Content.exists("villains", e.kind) or Content.villain(e.kind).angry.is_empty()):
			return false
		ids[e.id] = true
	for waiting: int in f.queue:
		if not ids.has(waiting):
			return false
	if f.blow != null and (not ids.has(f.blow.foe) or f.blow.left < 1):
		return false
	if f.swing != null and (f.swing.level < 1 or f.swing.level > Run.TOP_LEVEL or f.swing.left < 1):
		return false
	return true

## How hard a foe hits can only be one of a few numbers. A number read from a file is moved to the nearest of them,
## because the last digits of a fraction do not always survive being written down and read back.
static func exact_power(p: float) -> float:
	var best := p
	var gap := 1e-6
	for elite: float in [1.0, 1.2]:
		for depth: float in [1.0, 1.12, 1.22]:
			for dark: float in [1.0, 1.2]:
				var one := elite * depth * dark
				if absf(one - p) < gap:
					best = one
					gap = absf(one - p)
	return best

static func clone(f: Dictionary) -> Dictionary:
	var c := f.duplicate()
	c.foes = f.foes.map(func(e: Dictionary) -> Dictionary: return e.duplicate())
	c.waits = f.waits.duplicate()
	c.swing = f.swing.duplicate() if f.swing != null else null
	c.blow = f.blow.duplicate() if f.blow != null else null
	c.queue = f.queue.duplicate()
	c.slipped = f.slipped.duplicate()
	c.moments = f.moments.duplicate()
	return c

## The foes still up.
static func standing(f: Dictionary) -> Array:
	return f.foes.filter(func(e: Dictionary) -> bool: return e.hp > 0)

## Whether the lamplighter may choose something now.
static func is_yours(f: Dictionary) -> bool:
	return f.swing == null and not f.foesTurn and f.foes.any(func(e: Dictionary) -> bool: return e.hp > 0)

## The foe with an id, or null.
static func foe(f: Dictionary, foe_id: Variant) -> Variant:
	for e: Dictionary in f.foes:
		if e.id == foe_id:
			return e
	return null

static func villain_of(e: Dictionary) -> Dictionary:
	return Content.villain(e.kind)

static func foe_name(e: Dictionary) -> String:
	return ("Hardened " if e.elite else "") + Content.villain(e.kind).name

static func is_up(e: Dictionary) -> bool:
	return e.hp > 0

## What sets a villain apart, while it counts: { k, v }, or null. Broken footing switches it off.
## "plated" takes v off every hit, "barbed" costs you v for every hit that leaves it standing, "slippery" makes the first hit each turn a graze, for half.
static func nature(e: Dictionary) -> Variant:
	return null if e.broken else villain_of(e).nature

## Whether the next hit on a foe would only graze it because it is slippery.
static func will_slip(f: Dictionary, e: Dictionary) -> bool:
	var n: Variant = nature(e)
	return n != null and n.k == "slippery" and not f.slipped.has(e.id)

## Whether a foe's next move is the big blow it has been building up to.
static func is_winding(e: Dictionary) -> bool:
	var v: Dictionary = Content.villain(e.kind)
	var m: Array = v.angry if e.angry else v.moves
	var next: Dictionary = m[e.step % m.size()]
	if next.kind != "attack":
		return false
	return next.heavy or (e.step > 0 and m[(e.step - 1) % m.size()].kind == "ready")

## What a hit of some size does once the foe's nature has had its say.
static func after_nature(f: Dictionary, e: Dictionary, amount: int) -> int:
	if will_slip(f, e):
		return Core.whole(amount / 2.0)
	var n: Variant = nature(e)
	return maxi(0, amount - n.v) if n != null and n.k == "plated" else amount

## What a foe will do next. Broken footing costs it this move.
static func next_move(e: Dictionary) -> Dictionary:
	var v: Dictionary = Content.villain(e.kind)
	var m: Array = v.angry if e.angry else v.moves
	return m[e.step % m.size()]

# Starting

static func start(run: Run, kind: Dictionary) -> void:
	if kind.k != "foes":
		return
	run.stage = "fight"
	run.fight = fresh()
	var ids: Array = kind.ids
	for i in ids.size():
		add_foe(run, ids[i], kind.elite)
		# Two of a kind take turns at being dangerous.
		run.fight.foes[i].step = ids.slice(0, i).count(ids[i])
	fire(run, "fightStart")
	start_turn(run)

static func add_foe(run: Run, kind: String, elite: bool) -> void:
	var v: Dictionary = Content.villain(kind)
	var f := run.fight
	var depth := run.depth
	var hp := Core.whole(v.hp * (1.6 if elite else 1.0) * (1.12 if depth >= 1 else 1.0))
	var power: float = (1.2 if elite else 1.0) * (1.22 if depth >= 8 else (1.12 if depth >= 2 else 1.0)) * (1.2 if run.is_dark() else 1.0)
	var poise: int = v.poise + (1 if elite else 0) + (2 if depth >= 8 else 0)
	f.foes.append({"id": f.nextID, "kind": kind, "elite": elite, "maxHp": hp, "maxPoise": poise, "power": power, "hp": hp, "poise": poise,
		"ward": 0, "burn": 0, "weak": 0, "exposed": 0, "might": 0, "broken": false, "angry": false, "step": 0, "breaks": 0})
	f.nextID += 1

static func start_turn(run: Run) -> void:
	var f := run.fight
	f.turn += 1
	f.foesTurn = false
	if f.turn > 1:
		f.ward = int(f.ward / 2.0) if run.has_quirk("keepWard") else 0
	var rule := effort_rule(run)
	# The peal builds while nothing gets through, and falls silent when something does.
	if rule.k == "peal" and f.turn > 1:
		f.peal = 0 if f.gotThrough else mini(rule.most, f.peal + 1)
	var fresh_effort := maxi(0, rule.get("base", 3) + run.stat("maxEffort") + f.effortNext + (f.peal if rule.k == "peal" else 0))
	if rule.k == "keep":
		f.effort = mini(maxi(rule.most, fresh_effort), fresh_effort + f.effort)
	else:
		f.effort = fresh_effort + (f.effort if f.turn == 1 else 0)
	f.effortNext = 0
	f.usedNow = 0
	f.bought = 0
	f.gotThrough = false
	f.slipped = []
	f.bellUsed = false
	for skill_id: String in f.waits.keys():
		if f.waits[skill_id] > 1:
			f.waits[skill_id] -= 1
		else:
			f.waits.erase(skill_id)
	if f.turn > 1:
		tell(run, {"k": "yourTurn"})
	if f.burn > 0:
		wound(run, f.burn, {"k": "burned", "n": f.burn})
		f.burn -= 1
		if run.stage == "over":
			return
	fire(run, "turnStart")
	finish_if_won(run)

# Numbers

## The damage to print on a skill, against nobody in particular.
static func damage_shown(run: Run, skill: Dictionary) -> int:
	return Core.whole(plain_damage(run, skill, maxi(1, run.level(skill.id)), null))

## What a hit would do to a foe with a plain tap.
static func damage(run: Run, skill: Dictionary, target: Dictionary) -> int:
	return after_nature(run.fight, target, Core.whole(plain_damage(run, skill, maxi(1, run.level(skill.id)), target)))

## How many times over a skill would hit if it were used now (Heave, Twist the Knife), or is hitting if it is under way.
static func times(run: Run, skill: Dictionary) -> int:
	var f := run.fight
	var tk: String = skill.trick.k if skill.trick != null else ""
	if tk != "allEffort" and tk != "perUsed":
		return 1
	if f.swing != null and f.swing.skill == skill.id:
		return f.swingTimes
	return maxi(1, f.effort) if tk == "allEffort" else 1 + f.usedNow

static func plain_damage(run: Run, skill: Dictionary, level: int, target: Variant) -> float:
	var i := level - 1
	var trick: Variant = skill.trick
	var tk: String = trick.k if trick != null else ""
	var f := run.fight
	var base: float = skill.damage[i] + (run.stat("strike") if skill.id == "strike" else 0)
	match tk:
		"wardHits": base = f.ward * trick.v[i]
		"allEffort", "perUsed": base *= times(run, skill)
		"doubleIfEvading":
			if f.evade > 0:
				base *= 2
	var broken_by := 1.5 + run.stat("broken") / 100.0
	if target != null:
		match tk:
			"burnHits": base = target.burn * trick.v[i]
			"eatBurn": base = target.burn * 4
			"tripleIfBroken": broken_by = maxf(3, broken_by)
			"halfAgainIfBroken": broken_by *= 1.5
			"doubleIfFresh":
				if target.hp == target.maxHp:
					base *= 2
			"doubleIfWeak":
				if target.weak > 0:
					base *= 2
	if not (base > 0):
		return 0.0
	var more: int = run.stat("damage") + 6 * run.rank("hits") + f.nextHit
	if skill.school != null:
		more += run.stat("school-" + skill.school)
	if skill.cost >= 2:
		more += run.stat("heavy")
	if run.has_quirk("firstBlow") and not f.struck:
		more += 100
	base *= maxf(0.2, 1 + more / 100.0)
	if f.weak > 0:
		base *= 0.75
	if target != null:
		if target.exposed > 0:
			base *= 1.5 + run.stat("exposed") / 100.0
		if target.broken:
			base *= broken_by
	return base

## What each hit of a foe's next move would do, before ward and blocking.
static func incoming(run: Run, e: Dictionary) -> int:
	var move := next_move(e)
	if not (move.damage > 0):
		return 0
	var n: float = move.damage * e.power + e.might
	if e.weak > 0:
		n *= 0.75
	if run.fight.exposed > 0:
		n *= 1.5
	return Core.whole(n)

static func oil_cost(run: Run, s: Dictionary) -> int:
	return 0 if run.has_quirk("freeOil") else s.oil

## How this run's character earns and spends effort: { k, name, text } and the rule's own numbers.
## "keep" holds unspent effort, "oil" buys effort with oil, "peal" builds while no blow gets through, "third" makes every third skill in a turn cheaper.
static func effort_rule(run: Run) -> Dictionary:
	return Content.kit(run.kit).effort

## What a skill would cost in effort if it were used now.
static func cost(run: Run, s: Dictionary) -> int:
	var rule := effort_rule(run)
	if rule.k == "third" and run.fight.usedNow % 3 == 2:
		return maxi(0, s.cost - rule.less)
	return s.cost

static func can_use(run: Run, s: Dictionary) -> bool:
	var f := run.fight
	return run.stage == "fight" and is_yours(f) and f.effort >= cost(run, s) and not f.waits.has(s.id) and run.oil >= oil_cost(run, s)

## What the next point of effort costs in oil, or 0 if this character cannot buy any more this turn.
static func effort_price(run: Run) -> int:
	var rule := effort_rule(run)
	if rule.k != "oil" or run.stage != "fight" or run.fight.bought >= rule.prices.size():
		return 0
	return rule.prices[run.fight.bought]

static func can_buy_effort(run: Run) -> bool:
	var price := effort_price(run)
	return price > 0 and is_yours(run.fight) and run.oil >= price

## Burns oil for one more effort this turn.
static func buy_effort(run: Run) -> void:
	if not can_buy_effort(run):
		return
	run.add_oil(-effort_price(run))
	run.fight.bought += 1
	gain_effort(run, 1)

## How things stand, for a moment.
static func look(run: Run) -> Dictionary:
	var f := run.fight
	return {"hp": maxi(0, run.hp), "ward": f.ward, "effort": f.effort, "foes": f.foes.map(func(e: Dictionary) -> Dictionary: return e.duplicate())}

static func tell(run: Run, beat: Dictionary) -> void:
	run.fight.moments.append({"beat": beat, "look": look(run)})

## What has happened since this was last asked, oldest first.
static func take_moments(run: Run) -> Array:
	var m: Array = run.fight.moments
	run.fight.moments = []
	return m

## A target that is still up, or the first foe standing, or null.
static func aimed(run: Run, target: Variant) -> Variant:
	var up := standing(run.fight)
	for e: Dictionary in up:
		if e.id == target:
			return target
	return up[0].id if not up.is_empty() else null

# Your turn

## Starts a skill. One that hits then waits for `land`, once a hit.
static func use(run: Run, skill: Dictionary, on: Variant = null) -> void:
	if not can_use(run, skill) or not (run.level(skill.id) > 0 or skill.school == null):
		return
	var f := run.fight
	var target: Variant = aimed(run, on) if skill.target == "one" else null
	var tk: String = skill.trick.k if skill.trick != null else ""
	f.swingTimes = times(run, skill)
	f.effort = 0 if tk == "allEffort" else f.effort - cost(run, skill)
	f.usedNow += 1
	run.add_oil(-oil_cost(run, skill))
	if skill.wait > 0:
		f.waits[skill.id] = skill.wait
	f.played += 1
	if f.played % 4 == 0:
		fire(run, "fourthSkill")
	if skill.school == "bell" and not f.bellUsed:
		f.bellUsed = true
		if run.has_quirk("bellRefund"):
			gain_effort(run, 1)
	var passes := 2 if f.echo else 1
	var level := maxi(1, run.level(skill.id))
	f.echo = false
	if skill.isAttack:
		f.swing = {"skill": skill.id, "level": level, "target": target, "left": skill.hits * passes, "of": skill.hits * passes}
	else:
		for n in passes:
			apply(run, skill, level, target)
		finish_if_won(run)

## Lands the next hit of the skill in progress. `timing` is "miss", "good" or "perfect".
static func land(run: Run, timing: String) -> void:
	var f := run.fight
	if run.stage != "fight" or f.swing == null:
		return
	var swing: Dictionary = f.swing.duplicate()
	var skill: Dictionary = Content.skill(swing.skill)
	# The rest of a flurry goes to whoever is still up.
	var target: Variant = aimed(run, swing.target)
	var ids: Array = []
	if skill.target == "all":
		ids = standing(f).map(func(e: Dictionary) -> int: return e.id)
	elif target != null:
		ids = [target]
	for foe_id: int in ids:
		hit_foe(run, skill, swing.level, foe_id, timing)
		# Barbs can be the end of you.
		if run.stage != "fight":
			return
	if timing == "perfect":
		run.tally.perfectHits += 1
		fire(run, "perfectHit")
	swing.left -= 1
	f.swing = swing if swing.left > 0 and not standing(f).is_empty() else null
	if (swing.of - swing.left) % skill.hits == 0 or f.swing == null:
		apply(run, skill, swing.level, target)
	if f.swing == null:
		f.nextHit = 0
		f.struck = true
	finish_if_won(run)

static func hit_foe(run: Run, skill: Dictionary, level: int, foe_id: int, timing: String) -> void:
	var f := run.fight
	var e: Dictionary = foe(f, foe_id)
	var lv := level - 1
	var tk: String = skill.trick.k if skill.trick != null else ""
	var kind: Variant = nature(e)
	var by: float = TIMING.sharp[timing] if tk == "sharpTiming" else TIMING.hit[timing]
	var amount := after_nature(f, e, Core.whole(plain_damage(run, skill, level, e) * by))
	if will_slip(f, e):
		f.slipped.append(foe_id)
		tell(run, {"k": "foeSlipped", "id": foe_id})
	if tk == "eatBurn":
		e.burn = 0
	strike(run, foe_id, amount, timing)
	if not is_up(e):
		return
	if kind != null and kind.k == "barbed":
		var held := mini(f.ward, kind.v)
		f.ward -= held
		if kind.v > held:
			wound(run, kind.v - held, {"k": "barbed", "id": foe_id, "n": kind.v - held}, foe_name(e))
		else:
			tell(run, {"k": "barbed", "id": foe_id, "n": 0})
		if run.stage != "fight":
			return
	if tk == "breakIfWinding" and is_winding(e):
		shake(run, foe_id, e.poise)
	# Heave knocks at the footing once for each point of effort behind it.
	shake(run, foe_id, skill.poise[lv] * (f.swingTimes if tk == "allEffort" else 1) + run.stat("poise"))
	ignite(run, foe_id, skill.burn[lv])
	e.weak = maxi(e.weak, skill.weak[lv])
	e.exposed = maxi(e.exposed, skill.exposed[lv])

## The parts of a skill that are not hits.
static func apply(run: Run, skill: Dictionary, level: int, target: Variant) -> void:
	var i := level - 1
	var f := run.fight
	var tk: String = skill.trick.k if skill.trick != null else ""
	var n: Variant = skill.trick.get("v") if skill.trick != null else null
	if skill.ward[i] > 0:
		gain_ward(run, skill.ward[i] + (run.stat("guardWard") if skill.id == "guard" else 0))
	if skill.heal[i] > 0:
		recover(run, skill.heal[i])
	if not skill.isAttack:
		var who: Array = []
		if skill.target == "all":
			who = standing(f).map(func(e: Dictionary) -> int: return e.id)
		elif skill.target == "one" and target != null:
			who = [target]
		for foe_id: int in who:
			var e: Dictionary = foe(f, foe_id)
			ignite(run, foe_id, skill.burn[i])
			if tk == "doubleBurn":
				e.burn *= 2
			if tk == "ifBurning" and e.burn > 0:
				shake(run, foe_id, n[i])
			e.weak = maxi(e.weak, skill.weak[i])
	if skill.id == "guard":
		fire(run, "guarded")
	match tk:
		"eatBurn": recover(run, n + 2 * i)
		"stoke": f.stoke += n[i]
		"echo": f.echo = true
		"effort": gain_effort(run, n[i])
		"effortNextTurn": f.effortNext += n
		"evade": f.evade += n[i]
		"nextHit": f.nextHit = maxi(f.nextHit, n[i])
		"oil":
			run.add_oil(n[i])
			tell(run, {"k": "oil", "n": n[i]})
		"cleanse": shed(run)
		"burnNow":
			for e: Dictionary in standing(f):
				if e.burn > 0:
					var flash := Core.whole(e.burn * n[i])
					run.tally.burned += mini(flash, e.hp)
					wound_foe(run, e.id, flash, {"k": "foeBurned", "id": e.id, "n": flash})

## Uses the item in a place in the pocket.
static func use_item(run: Run, i: int, on: Variant = null) -> void:
	if run.stage != "fight" or not run.can_use_item(i):
		return
	var f := run.fight
	var effect: Dictionary = Content.item(run.items[i]).use
	var n: Variant = effect.get("v")
	var all := standing(f)
	var target: Variant = foe(f, aimed(run, on))
	run.spend(i)
	match effect.k:
		"heal": recover(run, n)
		"cleanse":
			recover(run, n)
			shed(run)
		"oil":
			run.add_oil(n)
			tell(run, {"k": "oil", "n": n})
		"burnAll":
			for e: Dictionary in all:
				ignite(run, e.id, n)
		"hurt": strike(run, target.id, n, null)
		"weakAll":
			for e: Dictionary in all:
				e.weak = maxi(n, e.weak)
		"poiseAll":
			for e: Dictionary in all:
				shake(run, e.id, n)
		"expose": target.exposed = maxi(n, target.exposed)
		"ward": gain_ward(run, n)
		"evade": f.evade += n
	finish_if_won(run)

# The villains' turn

## Hands the turn over. Each blow then waits for `block`.
static func end_turn(run: Run) -> void:
	var f := run.fight
	if run.stage != "fight" or not is_yours(f):
		return
	f.foesTurn = true
	f.weak = maxi(0, f.weak - 1)
	f.exposedAtStart = f.exposed
	f.queue = standing(f).map(func(e: Dictionary) -> int: return e.id)
	carry_on(run)

## Lets villains act until a blow needs blocking or the turn is over.
static func carry_on(run: Run) -> void:
	var f := run.fight
	while run.stage == "fight" and f.blow == null:
		if f.queue.is_empty():
			if f.exposed > 0 and f.exposed == f.exposedAtStart:
				f.exposed -= 1
			start_turn(run)
			return
		var foe_id: int = f.queue.pop_front()
		var e: Dictionary = foe(f, foe_id)
		if not is_up(e):
			continue
		e.ward = 0
		if e.burn > 0:
			var n: int = e.burn
			run.tally.burned += mini(n, e.hp)
			e.burn -= 1
			wound_foe(run, foe_id, n, {"k": "foeBurned", "id": foe_id, "n": n})
			if run.stage != "fight":
				return
			if not is_up(e):
				finish_if_won(run)
				continue
			# Being on fire is hard on the footing too.
			shake(run, foe_id, 2)
		if e.broken:
			e.broken = false
			e.breaks += 1
			e.poise = e.maxPoise + e.breaks
			tell(run, {"k": "foeUp", "id": foe_id})
			rest(run, foe_id)
			continue
		tell(run, {"k": "foeActs", "id": foe_id})
		var move := next_move(e)
		match move.kind:
			"attack":
				f.blow = {"foe": foe_id, "left": move.hits, "of": move.hits}
				dodge(run)
			"brace":
				e.ward += move.ward
				tell(run, {"k": "foeShielded", "id": foe_id})
				rest(run, foe_id)
			"mend":
				e.hp = mini(e.maxHp, e.hp + move.heal)
				rest(run, foe_id)
			"rouse":
				e.might += move.might
				if move.exposed > 0:
					f.exposed = maxi(f.exposed, move.exposed)
				rest(run, foe_id)
			"call":
				if standing(f).size() < 3:
					add_foe(run, move.calls, false)
					tell(run, {"k": "joined", "id": f.foes[f.foes.size() - 1].id})
				rest(run, foe_id)
			_:
				rest(run, foe_id)

## A sidestep needs no tap: the blow simply misses.
static func dodge(run: Run) -> void:
	var f := run.fight
	while f.evade > 0 and f.blow != null:
		f.evade -= 1
		tell(run, {"k": "evaded"})
		used_blow(run)

static func used_blow(run: Run) -> void:
	var f := run.fight
	f.blow.left -= 1
	if f.blow.left == 0:
		var foe_id: int = f.blow.foe
		f.blow = null
		rest(run, foe_id)

## Ends a villain's action.
static func rest(run: Run, foe_id: int) -> void:
	var e: Dictionary = foe(run.fight, foe_id)
	e.step += 1
	e.weak = maxi(0, e.weak - 1)
	e.exposed = maxi(0, e.exposed - 1)

## Meets the blow on its way. `timing` is "miss", "good" or "perfect".
static func block(run: Run, timing: String) -> void:
	var f := run.fight
	if run.stage != "fight" or f.blow == null:
		return
	var from: int = f.blow.foe
	var e: Dictionary = foe(f, from)
	var move := next_move(e)
	var amount: float = incoming(run, e)
	if not move.heavy:
		amount *= TIMING.block[timing]
	var n := Core.whole(amount)
	var held := mini(f.ward, n)
	f.ward -= held
	if n > held:
		f.gotThrough = true
		wound(run, n - held, {"k": "hurt", "n": n - held, "timing": timing})
	else:
		tell(run, {"k": "blocked", "timing": timing})
	if run.stage == "over":
		return
	# Whatever else the blow does reaches you only if some of it got through your ward.
	if n > held:
		f.weak = maxi(f.weak, move.weak)
		f.exposed = maxi(f.exposed, move.exposed)
		f.burn += move.burn
		if move.oil > 0:
			run.add_oil(-move.oil)
			tell(run, {"k": "oil", "n": -move.oil})
	if timing == "perfect":
		run.tally.perfectBlocks += 1
		fire(run, "perfectBlock", from)
	if run.stage != "fight":
		return
	# The answer to a perfect block may have ended the blow already.
	if not is_up(e):
		f.blow = null
	if f.blow != null:
		used_blow(run)
		dodge(run)
	finish_if_won(run)
	if run.stage == "fight":
		carry_on(run)

# Shared parts

## Hits a foe for an amount, through its ward.
static func strike(run: Run, foe_id: int, amount: int, timing: Variant) -> void:
	var e: Dictionary = foe(run.fight, foe_id)
	var held := mini(e.ward, amount)
	e.ward -= held
	run.tally.bestHit = maxi(run.tally.bestHit, amount)
	if amount > held or amount == 0:
		wound_foe(run, foe_id, amount - held, {"k": "foeHurt", "id": foe_id, "n": amount - held, "timing": timing})
	else:
		wound_foe(run, foe_id, amount - held, {"k": "foeShielded", "id": foe_id})

static func wound_foe(run: Run, foe_id: int, n: int, beat: Dictionary) -> void:
	var f := run.fight
	var e: Dictionary = foe(f, foe_id)
	if not is_up(e):
		return
	e.hp = maxi(0, e.hp - n)
	tell(run, beat)
	var v := villain_of(e)
	if e.hp == 0:
		run.tally.kills += 1
		run.earn(0 if v.isBoss else v["size"])
		tell(run, {"k": "foeDown", "id": foe_id})
		if run.has_quirk("burnSpreads") and e.burn > 0:
			for other: Dictionary in standing(f):
				other.burn += e.burn
		fire(run, "kill")
	elif v.isBoss and not e.angry and e.hp * 4 <= e.maxHp * (3 if run.depth >= 7 else 2):
		e.angry = true
		e.step = 0
		# A new temper does not finish an old blow.
		if f.blow != null and f.blow.foe == foe_id:
			f.blow = null
		tell(run, {"k": "foeAngry", "id": foe_id})

## Knocks at a foe's footing. At nothing, it is broken until its next action.
static func shake(run: Run, foe_id: int, n: int) -> void:
	var e: Dictionary = foe(run.fight, foe_id)
	if not (n > 0) or not is_up(e) or e.broken:
		return
	e.poise = maxi(0, e.poise - n)
	if e.poise != 0:
		return
	e.broken = true
	run.tally.broken += 1
	tell(run, {"k": "foeBroken", "id": foe_id})
	fire(run, "footingBroken")

static func ignite(run: Run, foe_id: int, n: int) -> void:
	var e: Variant = foe(run.fight, foe_id)
	if not (n > 0) or e == null or not is_up(e):
		return
	e.burn += n + run.fight.stoke + run.stat("burn")

## Hurts the lamplighter.
static func wound(run: Run, n: int, beat: Dictionary, from: Variant = null) -> void:
	if not (n > 0):
		return
	var f := run.fight
	f.hurtHere = true
	run.hp -= n
	tell(run, beat)
	if run.hp > 0:
		return
	if run.survive_once():
		tell(run, {"k": "saved"})
	else:
		var by: Variant = foe_name(foe(f, f.blow.foe)) if f.blow != null else from
		f.blow = null
		run.end(false, by if by != null else "Your own burning coat")

static func gain_ward(run: Run, n: int) -> void:
	if n > 0:
		run.fight.ward += n
		tell(run, {"k": "warded", "n": n})

static func gain_effort(run: Run, n: int) -> void:
	run.fight.effort += n
	tell(run, {"k": "effort", "n": n})

static func recover(run: Run, n: int) -> void:
	var was := run.hp
	run.heal(n)
	if run.hp > was:
		tell(run, {"k": "healed", "n": run.hp - was})

static func shed(run: Run) -> void:
	run.fight.burn = 0
	run.fight.weak = 0
	run.fight.exposed = 0

## Lets every relic that cares about a moment do its part.
static func fire(run: Run, when: String, foe_id: Variant = null) -> void:
	for rid: String in run.relics.duplicate():
		for rule: Array in Content.relic(rid).rules:
			if rule[0] != when:
				continue
			var n: int = rule[1].v
			var up := standing(run.fight)
			match rule[1].k:
				"ward": gain_ward(run, n)
				"heal": recover(run, n)
				"effort": gain_effort(run, n)
				"oil": run.add_oil(n)
				"hurtAll":
					for e: Dictionary in up:
						strike(run, e.id, n, null)
				"hurtIt":
					if foe_id != null:
						strike(run, foe_id, n, null)
				"burnOne":
					if not up.is_empty():
						var most: Dictionary = up[0]
						for e: Dictionary in up:
							if most.hp < e.hp:
								most = e
						ignite(run, most.id, n)

static func finish_if_won(run: Run) -> void:
	var f := run.fight
	if run.stage != "fight" or not standing(f).is_empty():
		return
	f.swing = null
	f.blow = null
	run.tally.fights += 1
	run.tally.turns += f.turn
	if not f.hurtHere:
		run.tally.untouched += 1
	fire(run, "fightWon")
	run.collect(f.foes.any(func(e: Dictionary) -> bool: return e.elite), f.foes.any(func(e: Dictionary) -> bool: return villain_of(e).isBoss))
