class_name Profile
extends RefCounted
## Everything that lasts between runs: embers, what has been bought, feats, and the depths opened.

var embers := 0
## Upgrade id to how many ranks of it are bought.
var ranks := {}
var feats: Array = []
var runs := 0
var wins := 0
var best_floor := 0
## The hardest depth that may be chosen. Winning at it opens the next.
var deepest := 0
## The id of the last run paid out, so none is ever paid twice. null before the first.
var closed: Variant = null
var kit := "hook"
var depth := 0

static var _upgrades: Array = []
static var _upgrade_by: Dictionary = {}

## The most depths there are.
static func depth_most() -> int:
	return Content.all("depthRules").size()

## A fresh count of what happened in a run.
static func tally() -> Dictionary:
	return Content.data().tally.duplicate()

## Everything the Guild sells, in shop order. Each is { id, name, text, kind: { k, v }, prices }.
static func upgrades() -> Array:
	if _upgrades.is_empty():
		var out: Array = Content.all("training").duplicate()
		for k: Dictionary in Content.all("kits"):
			if k.id != "hook":
				out.append({"id": "kit-" + k.id, "name": k.name, "text": "A new way to begin. " + k.text, "kind": {"k": "kit", "v": k.id}, "prices": [40]})
		for s: Dictionary in Content.all("skills"):
			if not s.starter:
				out.append({"id": "skill-" + s.id, "name": s.name, "text": Content.skill_text(s, 1), "kind": {"k": "skill", "v": s.id}, "prices": [45 if s.cost >= 2 else 30]})
		for r: Dictionary in Content.all("relics"):
			if not r.starter:
				out.append({"id": "relic-" + r.id, "name": r.name, "text": r.text, "kind": {"k": "relic", "v": r.id}, "prices": [20 + 15 * r.rarity]})
		_upgrades = out
		for u: Dictionary in out:
			_upgrade_by[u.id] = u
	return _upgrades

static func upgrade(id: Variant) -> Variant:
	upgrades()
	return _upgrade_by.get(id) if typeof(id) == TYPE_STRING else null

## Whether a finished run earned a feat. r is the run as saved, t its tally.
static func feat_done(id: String, r: Dictionary, t: Dictionary) -> bool:
	match id:
		"down1": return r.floorNumber > 3
		"down2": return r.floorNumber > 6
		"won": return r.won
		"deep4": return r.won and r.depth >= 4
		"deep8": return r.won and r.depth >= 8
		"clean": return t.untouched >= 5
		"blocks": return t.perfectBlocks >= 25
		"hits": return t.perfectHits >= 40
		"big": return t.bestHit >= 80
		"broken": return t.broken >= 12
		"fire": return t.burned >= 250
		"checks": return t.checksPassed >= 8
		"bare": return t.bosses > 0 and t.itemsUsed == 0
		"master": return r.skills.any(func(s: Dictionary) -> bool: return s.level == 3)
	return false

func to_dict() -> Dictionary:
	return {"embers": embers, "ranks": ranks.duplicate(), "feats": feats.duplicate(), "runs": runs, "wins": wins, "bestFloor": best_floor, "deepest": deepest, "closed": closed, "kit": kit, "depth": depth}

## A Guild book from a save, or null if it is not one. Keys that are missing keep their starting values.
static func read(o: Variant) -> Profile:
	if typeof(o) != TYPE_DICTIONARY:
		return null
	var d: Dictionary = Profile.new().to_dict()
	d.merge(Core.ints(o.duplicate(true)), true)
	var counts := ["embers", "runs", "wins", "bestFloor", "deepest", "depth"]
	if not counts.all(func(k: String) -> bool: return _whole(d[k])):
		return null
	if d.deepest > depth_most() or typeof(d.kit) != TYPE_STRING or not Content.SCHOOLS.has(d.kit):
		return null
	if typeof(d.feats) != TYPE_ARRAY or not d.feats.all(func(f: Variant) -> bool: return Content.exists("feats", f)):
		return null
	if typeof(d.ranks) != TYPE_DICTIONARY:
		return null
	for id: Variant in d.ranks:
		var u: Variant = upgrade(id)
		if u == null or not _whole(d.ranks[id]) or d.ranks[id] > u.prices.size():
			return null
	var p := Profile.new()
	p.embers = d.embers
	p.ranks = d.ranks
	p.feats = d.feats
	p.runs = d.runs
	p.wins = d.wins
	p.best_floor = d.bestFloor
	p.deepest = d.deepest
	p.closed = d.closed if typeof(d.closed) == TYPE_INT else null  # Anything else could not be a run's number.
	p.kit = d.kit
	p.depth = d.depth
	return p

static func _whole(n: Variant) -> bool:
	return typeof(n) == TYPE_INT and n >= 0

func rank(id: String) -> int:
	return ranks.get(id, 0)

## What the next rank costs, or null when there is no more to buy.
func price(u: Dictionary) -> Variant:
	var r := rank(u.id)
	return u.prices[r] if r < u.prices.size() else null

func can_buy(u: Dictionary) -> bool:
	var p: Variant = price(u)
	return p != null and p <= embers

func buy(u: Dictionary) -> void:
	if not can_buy(u):
		return
	embers -= price(u)
	ranks[u.id] = rank(u.id) + 1

## Whether a starting kit is owned. The Long Hook always is.
func has(kit_id: String) -> bool:
	return kit_id == "hook" or rank("kit-" + kit_id) > 0

## Puts a finished run on the record and pays for it. run is the run as saved.
## Returns { embers, feats, newDepth }.
func close(run: Dictionary) -> Dictionary:
	var fresh: Array = Content.all("feats").filter(func(f: Dictionary) -> bool: return not feats.has(f.id) and Profile.feat_done(f.id, run, run.tally))
	var deeper: bool = run.won and run.depth == deepest and deepest < depth_most()
	runs += 1
	closed = run.id
	if run.won:
		wins += 1
	best_floor = maxi(best_floor, run.floorNumber)
	if deeper:
		deepest += 1
	var total: int = run.embers
	var ids: Array = []
	for f: Dictionary in fresh:
		feats.append(f.id)
		ids.append(f.id)
		total += f.embers
	embers += total
	return {"embers": total, "feats": ids, "newDepth": deeper}

## Everything bought, for balance runs and tests.
static func full() -> Profile:
	var p := Profile.new()
	for u: Dictionary in upgrades():
		p.ranks[u.id] = u.prices.size()
	return p
