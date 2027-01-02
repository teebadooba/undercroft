class_name Run
extends RefCounted
## One descent, from the hatch to wherever it ends. All of it can be saved at any moment.
## This file holds the walk, the rewards, the checks and the ending. The fights are in fight.gd.
##
## A learned skill is { id, level }. A reward is { kind: { k, rare }, offers: [{ k, id }] }.
## A check in progress is { id, result: null or { way, die, bonus, passed } }.

const SLOTS := 5
const TOP_LEVEL := 3
const LAMP_OIL := 5
const LAMP_BONUS := 3

## "map", "fight", "check", "reward" or "over".
var stage := "map"
var floor_number := 0
var hp := 0
var oil := 0
var grown_hp := 0
var skills: Array = []
var relics: Array = []
var items: Array = []
var embers := 0
var tally: Dictionary = {}
var fight: Dictionary = {}
var check: Variant = null
var rewards: Array = []
var won := false
var ending := ""
var note := ""
var revived := false
var seen_checks: Array = []
var depth := 0
var kit := "hook"
var id := 0
var ranks: Dictionary = {}
var dice: Core.Dice
var abilities: Dictionary = {}
var rerolls := 0
@warning_ignore("shadowed_global_identifier")
var floor: Floor
var at: Dictionary = {}

## Starts a run for a Guild member. With no profile, makes an empty run to be filled from a save.
func _init(profile: Profile = null, seed_value: int = 0) -> void:
	if profile == null:
		return
	var k: Dictionary = Content.kit(profile.kit if profile.has(profile.kit) else "hook")
	tally = Profile.tally()
	fight = Fight.fresh()
	depth = mini(profile.depth, profile.deepest)
	kit = k.id
	id = seed_value
	ranks = profile.ranks.duplicate()
	dice = Core.Dice.new(seed_value)
	abilities = k.abilities.duplicate()
	for a: String in Content.ABILITIES:
		abilities[a] = abilities.get(a, 0) + profile.rank(a)
	rerolls = profile.rank("second")
	floor = Floor.new(dice, func(_on: bool) -> Array: return [], null)
	at = floor.start
	for sid: String in k.skills:
		skills.append(learned(sid, 2 if profile.rank("drill") > 0 else 1))
	items = k.items.duplicate()
	hp = max_hp()
	oil = max_oil()
	for i in profile.rank("ready"):
		if items.size() < pocket():
			items.append(dice.pick(Content.all("items")).id)
	enter_floor(1)
	if profile.rank("head") > 0:
		offer({"k": "skill"})
	if profile.rank("keepsake") > 0:
		offer({"k": "relic", "rare": false})

static func learned(skill_id: String, level_now: int = 1) -> Dictionary:
	return {"id": skill_id, "level": level_now}

static func make_offer(k: String, what: Variant = null) -> Dictionary:
	return {"k": k} if what == null else {"k": k, "id": what}

static func reward_title(r: Dictionary) -> String:
	return {"skill": "Learn a skill", "relic": "Keep one", "item": "You found something", "practise": "Practise a skill", "lamp": "The lamp is lit"}[r.kind.k]

## Rolling again only makes sense where the offers were rolled.
static func reward_can_reroll(r: Dictionary) -> bool:
	return r.kind.k == "skill" or r.kind.k == "relic"

## The run as it is saved, with the same names the browser version uses.
func to_dict() -> Dictionary:
	return {
		"stage": stage, "floorNumber": floor_number, "hp": hp, "oil": oil, "grownHp": grown_hp,
		"skills": skills.duplicate(true), "relics": relics.duplicate(), "items": items.duplicate(), "embers": embers,
		"tally": tally.duplicate(), "fight": fight.duplicate(true), "check": Core.copy(check), "rewards": rewards.duplicate(true),
		"won": won, "ending": ending, "note": note, "revived": revived, "seenChecks": seen_checks.duplicate(),
		"depth": depth, "kit": kit, "id": id, "ranks": ranks.duplicate(), "dice": dice.to_dict(),
		"abilities": abilities.duplicate(), "rerolls": rerolls, "floor": floor.to_dict(), "at": at.duplicate(),
	}

const _SHAPE := {
	"stage": TYPE_STRING, "floorNumber": TYPE_INT, "hp": TYPE_INT, "oil": TYPE_INT, "grownHp": TYPE_INT,
	"skills": [{"id": TYPE_STRING, "level": TYPE_INT}], "relics": [TYPE_STRING], "items": [TYPE_STRING], "embers": TYPE_INT,
	"tally": {"*": TYPE_INT}, "fight": TYPE_DICTIONARY,
	"check": {"?": {"id": TYPE_STRING, "result": {"?": {"way": TYPE_INT, "die": {"?": TYPE_INT}, "bonus": TYPE_INT, "passed": TYPE_BOOL}}}},
	"rewards": [{"kind": {"k": TYPE_STRING}, "offers": [{"k": TYPE_STRING}]}],
	"won": TYPE_BOOL, "ending": TYPE_STRING, "note": TYPE_STRING, "revived": TYPE_BOOL, "seenChecks": [TYPE_STRING],
	"depth": TYPE_INT, "kit": TYPE_STRING, "id": TYPE_INT, "ranks": {"*": TYPE_INT}, "dice": {"state": TYPE_INT},
	"abilities": {"*": TYPE_INT}, "rerolls": TYPE_INT, "floor": TYPE_DICTIONARY, "at": Core.PT,
}

## A run from a file, or null if the file is not a run this version can carry on with.
## Anything read from disk goes through here, so a damaged or hand-edited file is turned away instead of tripping the rules later.
static func read(o: Variant) -> Run:
	if not Core.fits(o, _SHAPE) or not Fight.fits(o.fight) or not Floor.fits(o.floor):
		return null
	if not Content.exists("kits", o.kit) or o.depth < 0 or o.depth > Profile.depth_most() or not o.tally.has_all(Profile.tally().keys()):
		return null
	for w: Dictionary in o.rewards:
		if w.kind.k not in ["skill", "relic", "item", "practise", "lamp"] or not w.offers.all(_known_offer):
			return null
		if not w.offers.all(func(x: Dictionary) -> bool: return x.k in ["skill", "practise", "relic", "item", "rest"]):
			return null
	var r := from_dict(o)
	return r if r.is_sound() else null

## A run from what to_dict gave. The dictionary must have the right shape; use `read` for anything from a file.
static func from_dict(o: Dictionary) -> Run:
	var r := Run.new()
	r.stage = o.stage
	r.floor_number = o.floorNumber
	r.hp = o.hp
	r.oil = o.oil
	r.grown_hp = o.grownHp
	r.skills = o.skills.duplicate(true)
	r.relics = o.relics.duplicate()
	r.items = o.items.duplicate()
	r.embers = o.embers
	r.tally = o.tally.duplicate()
	r.fight = o.fight.duplicate(true)
	for e: Dictionary in r.fight.foes:
		e.power = Fight.exact_power(e.power)
	r.check = Core.copy(o.check)
	r.rewards = o.rewards.duplicate(true)
	r.won = o.won
	r.ending = o.ending
	r.note = o.note
	r.revived = o.revived
	r.seen_checks = o.seenChecks.duplicate()
	r.depth = o.depth
	r.kit = o.kit
	r.id = o.id
	r.ranks = o.ranks.duplicate()
	r.dice = Core.Dice.from_dict(o.dice)
	r.abilities = o.abilities.duplicate()
	r.rerolls = o.rerolls
	r.floor = Floor.from_dict(o.floor)
	r.at = o.at.duplicate()
	return r

## A copy to try something on. It shares only what never changes.
func clone() -> Run:
	var r := Run.new()
	r.stage = stage
	r.floor_number = floor_number
	r.hp = hp
	r.oil = oil
	r.grown_hp = grown_hp
	r.skills = skills.map(func(s: Dictionary) -> Dictionary: return s.duplicate())
	r.relics = relics.duplicate()
	r.items = items.duplicate()
	r.embers = embers
	r.tally = tally.duplicate()
	r.fight = Fight.clone(fight)
	r.check = check.duplicate() if check != null else null
	r.rewards = rewards.map(func(w: Dictionary) -> Dictionary: return {"kind": w.kind, "offers": w.offers.duplicate()})
	r.won = won
	r.ending = ending
	r.note = note
	r.revived = revived
	r.seen_checks = seen_checks.duplicate()
	r.depth = depth
	r.kit = kit
	r.id = id
	r.ranks = ranks
	r.dice = Core.Dice.new(dice.state, false)
	r.abilities = abilities.duplicate()
	r.rerolls = rerolls
	r.floor = floor.clone()
	r.at = at
	return r

# Numbers

## The sum of one number over every relic carried.
func stat(s: String) -> int:
	var n := 0
	for rid: String in relics:
		n += Content.relic(rid).stats.get(s, 0)
	return n

## Whether a relic with this quirk is carried.
func has_quirk(q: String) -> bool:
	for rid: String in relics:
		if Content.relic(rid).quirk == q:
			return true
	return false

## How many times the Guild has been paid for an upgrade.
func rank(upgrade_id: String) -> int:
	return ranks.get(upgrade_id, 0)

func max_hp() -> int:
	return maxi(10, 50 + 8 * rank("health") + grown_hp + stat("maxHp"))

func max_oil() -> int:
	return 70 + 10 * rank("oil") + stat("maxOil")

func pocket() -> int:
	return 3 + rank("pocket") + stat("pocket")

func is_dark() -> bool:
	return oil == 0

func region() -> Dictionary:
	return Content.region_at(floor_number)

func is_boss_floor() -> bool:
	return floor_number % 3 == 0

func sight() -> int:
	return 1 if is_dark() else 3

func ring_pace() -> float:
	return 0.85 if depth >= 5 else 1.0

func ring_width() -> float:
	return 1 + stat("window") / 100.0

## The level of a skill, or 0 if it is not known.
func level(skill_id: String) -> int:
	for s: Dictionary in skills:
		if s.id == skill_id:
			return s.level
	return 0

# The map

func enter_floor(n: int) -> void:
	floor_number = n
	var here: Dictionary = Content.region_at(n)
	var boss := {}
	for v: Dictionary in Content.all("villains"):
		if v.region == here.id and v.isBoss:
			boss = v
			break
	var elite := n % 3 == 2 or depth >= 4
	var d := dice
	var local: Array = Content.all("checks").filter(func(c: Dictionary) -> bool: return c.region == here.id)
	var checks: Array = d.shuffled(local.filter(func(c: Dictionary) -> bool: return not seen_checks.has(c.id)))
	if checks.size() < 3:
		checks = checks + d.shuffled(local.filter(func(c: Dictionary) -> bool: return seen_checks.has(c.id)))
	var on_way: Array = [group(d, false)]
	var found: String = d.pick(Content.all("items")).id
	var off: Array = [{"k": "lamp"}, {"k": "chest"}, {"k": "check", "id": checks[0].id}, {"k": "item", "id": found}, {"k": "check", "id": checks[1].id}]
	if elite:
		off.append(group(d, true))
	if not is_boss_floor():
		off.append(group(d, false))
	var guarded: Variant = {"k": "foes", "ids": [boss.id], "elite": false} if is_boss_floor() else null
	floor = Floor.new(d, func(on: bool) -> Array: return on_way if on else off, guarded)
	if d.chance(0.5):
		floor.hide(group(d, false, true) if d.chance(0.6) else {"k": "check", "id": checks[2].id}, d)
	at = floor.start
	note = Content.floor_text(n)
	floor.light(at, sight())
	if has_quirk("farHearing"):
		floor.hear()

## Villains that fit the floor. A hardened one leads its group.
func group(d: Core.Dice, elite: bool, small: bool = false) -> Dictionary:
	var here: int = Content.region_at(floor_number).id
	var third := (floor_number - 1) % 3
	var pool: Array = Content.all("villains").filter(func(v: Dictionary) -> bool: return v.region == here and not v.isBoss)
	if elite:
		return {"k": "foes", "ids": [d.pick(pool.filter(func(v: Dictionary) -> bool: return v["size"] >= 2 and v.id != "sleeper")).id], "elite": true}
	var left := 0
	if small:
		left = 2
	elif floor_number == 1:
		left = d.between(1, 2)
	else:
		left = [3, 3, 4][third]
		if here == 1 and third == 1 and d.chance(0.5):
			left -= 1
	var ids: Array = []
	while left > 0 and ids.size() < 3:
		var room := left
		var v: Dictionary = d.pick(pool.filter(func(x: Dictionary) -> bool: return x["size"] <= room and not (ids.has(x.id) and x["size"] > 1)))
		ids.append(v.id)
		left -= v["size"]
	return {"k": "foes", "ids": ids, "elite": false}

## Takes one step onto a neighbouring tile. Returns true if the walk should stop there.
func step(p: Dictionary) -> bool:
	if stage != "map" or Core.steps(at, p) != 1 or not floor.is_open(p):
		return true
	at = Core.pt(p.x, p.y)
	tally.steps += 1
	note = ""
	var had_light := not is_dark()
	oil = maxi(0, oil - 1)
	if had_light and is_dark():
		note = dice.pick(["The lamp goes out. Everything that was waiting stops waiting.", "Dark. You hold up a hand and take it on trust."])
	elif oil == 15:
		note = dice.pick(["Your lamp coughs. Not long now.", "You tilt the lamp to find the last of the oil."])
	var fresh := floor.light(p, sight())
	var m: Variant = floor.mark(p)
	if m != null:
		meet(m)
		return true
	if is_dark() and dice.chance(0.09):
		note = "Something found you in the dark."
		Fight.start(self, group(dice, false, true))
		return true
	return not fresh.is_empty() or (had_light and is_dark())

## What happens on walking into a mark.
func meet(m: Dictionary) -> void:
	var k: String = m.kind.k
	if k != "stairs":
		floor.marks = floor.marks.filter(func(x: Dictionary) -> bool: return x.id != m.id)
	match k:
		"foes":
			Fight.start(self, m.kind)
		"check":
			seen_checks.append(m.kind.id)
			check = {"id": m.kind.id, "result": null}
			stage = "check"
		"item":
			note = dice.pick(["Someone put this down meaning to come back.", "Still good. You thank whoever it was."])
			gain_item(m.kind.id)
		"chest":
			offer({"k": "relic", "rare": false} if dice.chance(0.4) else {"k": "item"})
		"lamp":
			tally.lamps += 1
			earn(5)
			note = dice.pick(["The lamp catches. Somewhere above, a window turns gold.", "Light, all at once, like being forgiven.", "It lights on the first try. It had only wanted asking."])
			add_oil(15 if depth >= 3 else 30)
			offer({"k": "lamp"})
		"stairs":
			note = "The stairs go down. So does everything else here."

func can_descend() -> bool:
	if stage != "map" or not Core.same_pt(at, floor.stairs) or floor_number >= Content.LAST_FLOOR:
		return false
	var m: Variant = floor.mark(at)
	return m != null and m.kind.k == "stairs"

func descend() -> void:
	if not can_descend():
		return
	earn(4)
	add_oil(15)
	enter_floor(floor_number + 1)

# Gains

func earn(n: int) -> void:
	embers += Core.whole(n * (1 + 0.15 * depth))

func add_oil(n: int) -> void:
	oil = mini(max_oil(), maxi(0, oil + n))

func heal(n: int) -> void:
	hp = mini(max_hp(), hp + n)

## Puts an item in the pocket, or asks what to leave behind when it is full.
func gain_item(item_id: String) -> void:
	if items.size() < pocket():
		items.append(item_id)
	else:
		rewards.append({"kind": {"k": "item"}, "offers": [make_offer("item", item_id)]})
		stage = "reward"

## Adds a relic to the ones carried.
func keep(relic_id: String) -> void:
	relics.append(relic_id)
	var r: Dictionary = Content.relic(relic_id)
	var extra: int = r.stats.get("maxHp", 0)
	if extra > 0:
		hp += extra
	hp = mini(hp, max_hp())
	if r.stats.has("maxOil"):
		add_oil(r.stats.maxOil)
	if r.quirk == "farHearing":
		floor.hear()

# Rewards

func unlocked(kind: String, what: String, starter: bool) -> bool:
	return starter or rank(kind + "-" + what) > 0

## Schools already leaned on come up more, so a run can grow into something.
func lean(school: String) -> int:
	var n := 0
	for s: Dictionary in skills:
		if Content.skill(s.id).school == school:
			n += 1
	return 2 + 3 * n

func practisable() -> Array:
	return skills.filter(func(s: Dictionary) -> bool: return s.level < TOP_LEVEL)

func _practise_offers() -> Array:
	return practisable().map(func(s: Dictionary) -> Dictionary: return make_offer("practise", s.id))

## Puts a reward in the queue: { k: "skill" }, { k: "relic", rare }, { k: "item" }, { k: "practise" } or { k: "lamp" }.
func offer(kind: Dictionary) -> void:
	var most := 3 + stat("choices")
	var offers: Array = []
	match kind.k:
		"skill":
			var pool: Array = Content.all("skills").filter(func(s: Dictionary) -> bool: return level(s.id) < TOP_LEVEL and unlocked("skill", s.id, s.starter))
			var known: Array = pool.filter(func(s: Dictionary) -> bool: return level(s.id) > 0)
			var fresh: Array = pool.filter(func(s: Dictionary) -> bool: return level(s.id) == 0)
			var leaning := {}
			for school: String in Content.SCHOOLS:
				leaning[school] = lean(school)
			# Getting better at what you know stays as likely however many skills the Guild has taught you.
			while offers.size() < most:
				var s: Variant = null
				if not known.is_empty() and (fresh.is_empty() or dice.chance(0.4)):
					s = dice.pick(known)
				elif not fresh.is_empty():
					s = dice.pick(fresh, func(x: Dictionary) -> int: return leaning[x.school])
				if s == null:
					break
				known = known.filter(func(x: Dictionary) -> bool: return x.id != s.id)
				fresh = fresh.filter(func(x: Dictionary) -> bool: return x.id != s.id)
				offers.append(make_offer("skill", s.id))
		"relic":
			var rare: bool = kind.get("rare", false)
			var pool: Array = Content.all("relics").filter(func(r: Dictionary) -> bool: return not relics.has(r.id) and unlocked("relic", r.id, r.starter))
			while offers.size() < most and not pool.is_empty():
				var r: Dictionary = dice.pick(pool, func(x: Dictionary) -> int: return [6, 5, 3][x.rarity - 1] + ([-5, 2, 6][x.rarity - 1] if rare else 0))
				pool = pool.filter(func(x: Dictionary) -> bool: return x.id != r.id)
				offers.append(make_offer("relic", r.id))
		"item":
			for i: Dictionary in dice.shuffled(Content.all("items")).slice(0, most - 1):
				offers.append(make_offer("item", i.id))
		"practise":
			offers = _practise_offers()
		"lamp":
			offers = [make_offer("rest")] + _practise_offers()
	if offers.is_empty():
		earn(8)
		return
	rewards.append({"kind": kind, "offers": offers})
	if stage == "map":
		stage = "reward"

## Health a rest at the lamp gives back.
func rest_heals() -> int:
	return int(max_hp() * (13 if depth >= 6 else 25) / 100.0)

func needs_room(o: Dictionary) -> bool:
	if o.k == "skill":
		return level(o.id) == 0 and skills.size() >= SLOTS
	if o.k == "item":
		return items.size() >= pocket()
	return false

## Takes one thing on offer. When there is no room, `leaving` says which skill or item (by its place) makes way.
func take(o: Dictionary, leaving: Variant = null) -> void:
	if stage != "reward" or rewards.is_empty():
		return
	var reward: Dictionary = rewards[0]
	if not reward.offers.any(func(x: Dictionary) -> bool: return x.k == o.k and x.get("id") == o.get("id")):
		return
	var full := needs_room(o)
	if full and leaving == null:
		return
	var known: Variant = null
	for s: Dictionary in skills:
		if s.id == o.get("id"):
			known = s
			break
	match o.k:
		"skill":
			if known != null:
				known.level += 1
			elif full and leaving >= 0 and leaving < skills.size():
				skills[leaving] = learned(o.id)
			else:
				skills.append(learned(o.id))
		"practise":
			if known != null:
				known.level += 1
		"relic":
			keep(o.id)
		"item":
			if full and leaving >= 0 and leaving < items.size():
				# Nothing is thrown away that could be used on the spot: it is used, then the find takes its place.
				var old: Dictionary = Content.item(items[leaving])
				if _use_outside(old):
					tally.itemsUsed += 1
					note = "%s used, and %s pocketed." % [old.name, Content.item(o.id).name]
				items[leaving] = o.id
			else:
				items.append(o.id)
		"rest":
			heal(rest_heals())
	if reward.kind.k == "lamp" and has_quirk("twoLessons") and o.k == "practise" and not practisable().is_empty():
		rewards.insert(1, {"kind": {"k": "practise"}, "offers": _practise_offers()})
	_next_reward()

func skip() -> void:
	if stage == "reward":
		_next_reward()

## Whether an item on offer can be used where it lies, in place of pocketing it.
func can_use_found(o: Dictionary) -> bool:
	return stage == "reward" and not rewards.is_empty() and o.k == "item" and Content.exists("items", o.get("id")) and Content.item(o.id).worksOnMap \
		and rewards[0].offers.any(func(x: Dictionary) -> bool: return x.k == "item" and x.get("id") == o.id)

## Uses an item on offer at once. The pocket stays as it is.
func use_found(o: Dictionary) -> void:
	if not can_use_found(o):
		return
	var item: Dictionary = Content.item(o.id)
	_use_outside(item)
	tally.itemsUsed += 1
	note = item.name + " used."
	_next_reward()

func reroll() -> void:
	if stage != "reward" or rerolls <= 0 or rewards.is_empty() or not reward_can_reroll(rewards[0]):
		return
	var kind: Dictionary = rewards[0].kind
	rerolls -= 1
	var rest := rewards.slice(1)
	rewards = []
	offer(kind)
	rewards.append_array(rest)

func _next_reward() -> void:
	rewards.pop_front()
	# What is on offer may have changed with what was just taken.
	if not rewards.is_empty() and rewards[0].kind.k == "practise":
		rewards[0].offers = _practise_offers()
	settle_stage()

## Shows waiting rewards, or goes back to the map.
func settle_stage() -> void:
	while not rewards.is_empty() and rewards[0].offers.is_empty():
		rewards.pop_front()
		earn(8)
	stage = "map" if rewards.is_empty() else "reward"

# Checks

func check_entry() -> Dictionary:
	return Content.check(check.id)

## The outcome of the check that has been rolled, or null.
func check_outcome() -> Variant:
	if check == null or check.result == null:
		return null
	var way: Dictionary = Content.check(check.id).ways[check.result.way]
	return way.good if check.result.passed else way.bad

## What is added to the die for a way.
func bonus(way: Dictionary, lamp_close: bool) -> int:
	return (abilities[way.ability] if way.ability != null else 0) + (LAMP_BONUS if lamp_close else 0)

## The chance of passing, from 0 to 1.
func odds(way: Dictionary, lamp_close: bool) -> float:
	if way.ability == null:
		return 1.0
	return mini(19, maxi(1, 21 - (way.target - bonus(way, lamp_close)))) / 20.0

func can_try(way: Dictionary, lamp_close: bool) -> bool:
	return oil >= way.oil + (LAMP_OIL if lamp_close and way.ability != null else 0)

## Tries one way through a check. `index` is the way's place in the list.
func attempt(index: Variant, lamp_close: bool) -> void:
	if stage != "check" or check == null or check.result != null or index == null:
		return
	var ways: Array = Content.check(check.id).ways
	if index < 0 or index >= ways.size():
		return
	var way: Dictionary = ways[index]
	var close: bool = lamp_close and way.ability != null
	if not can_try(way, close):
		return
	add_oil(-way.oil - (LAMP_OIL if close else 0))
	var plus := bonus(way, close)
	var die: Variant = dice.between(1, 20) if way.ability != null else null
	var passed: bool = true if die == null else (die == 20 or (die != 1 and die + plus >= way.target))
	check = {"id": check.id, "result": {"way": index, "die": die, "bonus": plus, "passed": passed}}
	if way.ability != null and passed:
		tally.checksPassed += 1
		earn(2)
	if die == 20:
		earn(6)

## Puts the result of a check into effect and moves on.
func finish_check() -> void:
	var outcome: Variant = check_outcome()
	if stage != "check" or outcome == null:
		return
	var title: String = check_entry().title
	check = null
	stage = "map"
	var foes: Variant = null
	for e: Dictionary in outcome.effects:
		var n: Variant = e.get("v")
		match e.k:
			"heal": heal(n)
			"hurt": hp -= n
			"oil": add_oil(n)
			"maxHp":
				grown_hp += n
				if n > 0:
					hp += n
				hp = mini(hp, max_hp())
			"item": gain_item(n if n != null else dice.pick(Content.all("items")).id)
			"relic": offer({"k": "relic", "rare": false})
			"skill": offer({"k": "skill"})
			"practise": offer({"k": "practise"})
			"embers": earn(n)
			"reveal": floor.light_all()
			"ability": abilities[n] += 1
			"foes": foes = n
	if hp <= 0 and not survive_once():
		end(false, title)
		return
	if foes != null:
		Fight.start(self, {"k": "foes", "ids": foes, "elite": false})
	else:
		settle_stage()

# Items

## Whether the item in a place in the pocket can be used right now.
func can_use_item(i: int) -> bool:
	if i < 0 or i >= items.size():
		return false
	var item: Dictionary = Content.item(items[i])
	if stage == "map":
		return item.worksOnMap
	return stage == "fight" and Fight.is_yours(fight) and item.worksInFight

func spend(i: int) -> void:
	tally.itemsUsed += 1
	if not (has_quirk("thrift") and dice.chance(1.0 / 3)):
		items.remove_at(i)

func use_on_map(i: int) -> void:
	if stage != "map" or not can_use_item(i):
		return
	var item: Dictionary = Content.item(items[i])
	if not _use_outside(item):
		return
	note = item.name + " used."
	spend(i)

## What an item does away from a fight. False if it does nothing there.
func _use_outside(item: Dictionary) -> bool:
	if not item.worksOnMap:
		return false
	var n: Variant = item.use.get("v")
	match item.use.k:
		"heal", "cleanse":
			heal(n)
		"oil":
			var was := is_dark()
			add_oil(n)
			if was:
				floor.light(at, sight())
		"reveal":
			floor.light_all()
		_:
			return false
	return true

# Ending

## The one relic that will not let go yet.
func survive_once() -> bool:
	if not has_quirk("revive") or revived:
		return false
	revived = true
	hp = int(max_hp() / 3.0)
	return true

func end(did_win: bool, cause: String) -> void:
	won = did_win
	ending = cause
	hp = maxi(0, hp)
	stage = "over"

func give_up() -> void:
	end(false, "You turned back")

## After a won fight: what it paid, and the way back to the map.
func collect(elite: bool, boss: bool) -> void:
	if boss:
		tally.bosses += 1
		earn(25)
		if floor_number == Content.LAST_FLOOR:
			earn(60)
			end(true, "")
			return
		heal(int(max_hp() * 25 / 100.0))
		offer({"k": "relic", "rare": true})
	if elite:
		tally.elites += 1
		earn(6)
		offer({"k": "relic", "rare": false})
	offer({"k": "skill"})
	if dice.chance(0.25):
		gain_item(dice.pick(Content.all("items")).id)
	settle_stage()

# Saves

## A saved run may be well formed and still name things this version does not have.
func is_sound() -> bool:
	if floor_number < 1 or floor_number > Content.LAST_FLOOR or not floor.is_open(at) or not (hp > 0 or stage == "over"):
		return false
	for a: String in Content.ABILITIES:
		if typeof(abilities.get(a)) != TYPE_INT:
			return false
	for s: Dictionary in skills:
		if not Content.exists("skills", s.id) or s.level < 1 or s.level > TOP_LEVEL:
			return false
	for rid: Variant in relics:
		if not Content.exists("relics", rid):
			return false
	for iid: Variant in items:
		if not Content.exists("items", iid):
			return false
	for m: Dictionary in floor.marks:
		if not _known_mark(m.kind):
			return false
	for e: Dictionary in fight.foes:
		if not Content.exists("villains", e.kind):
			return false
	match stage:
		"check":
			if check == null or not Content.exists("checks", check.id):
				return false
			return check.result == null or (check.result.way >= 0 and check.result.way < Content.check(check.id).ways.size())
		"reward":
			return not rewards.is_empty() and rewards.all(func(r: Dictionary) -> bool: return not r.offers.is_empty() and r.offers.all(_known_offer))
		"fight":
			return not Fight.standing(fight).is_empty() and (fight.swing == null or Content.exists("skills", fight.swing.skill))
		"map", "over":
			return true
	return false

static func _known_mark(k: Dictionary) -> bool:
	match k.k:
		"foes": return k.ids.all(func(v: Variant) -> bool: return Content.exists("villains", v))
		"check": return Content.exists("checks", k.id)
		"item": return Content.exists("items", k.id)
	return true

static func _known_offer(o: Dictionary) -> bool:
	match o.k:
		"skill", "practise": return Content.exists("skills", o.get("id"))
		"relic": return Content.exists("relics", o.get("id"))
		"item": return Content.exists("items", o.get("id"))
	return true
