class_name Content
## Everything the game contains: skills, relics, items, villains, floors, checks, kits and feats.
## The tables are in res://data/content.json. Each entry is a Dictionary with the keys it has there.

const SCHOOLS := ["hook", "flame", "bell", "shadow"]
const ABILITIES := ["might", "hands", "wits", "nerve"]
const LAST_FLOOR := 9

static var _d: Dictionary = {}
static var _by: Dictionary = {}

## The whole file, read once.
static func data() -> Dictionary:
	if _d.is_empty():
		_d = Core.ints(JSON.parse_string(FileAccess.get_file_as_string("res://data/content.json")))
		_by = {}
		_by["skills"] = _index([_d.strike, _d.guardUp] + _d.skills)
		for kind: String in ["relics", "items", "villains", "checks", "kits", "regions", "training", "feats", "schools"]:
			_by[kind] = _index(_d[kind])
	return _d

static func _index(list: Array) -> Dictionary:
	var out := {}
	for e: Dictionary in list:
		out[e.id] = e
	return out

## A table in its own order: "skills" (the 32 that belong to a school), "relics", "items", "villains",
## "checks", "kits", "regions", "training", "feats", "schools", "depthRules".
static func all(kind: String) -> Array:
	return data()[kind]

## One entry, or null. For "skills" this also finds Strike and Guard.
static func find(kind: String, id: Variant) -> Variant:
	data()
	return _by[kind].get(id)

static func exists(kind: String, id: Variant) -> bool:
	data()
	return typeof(id) in [TYPE_STRING, TYPE_STRING_NAME, TYPE_INT] and _by[kind].has(id)

static func skill(id: String) -> Variant: return find("skills", id)
static func relic(id: String) -> Variant: return find("relics", id)
static func item(id: String) -> Variant: return find("items", id)
static func villain(id: String) -> Variant: return find("villains", id)
static func check(id: String) -> Variant: return find("checks", id)

## What sets a villain apart, as a short tag ("Plated 3") and as a sentence.
static func nature_name(n: Dictionary) -> String:
	var d: Dictionary = data().natures[n.k]
	return "%s %d" % [d.name, n.v] if n.v > 0 else d.name

static func nature_text(n: Dictionary) -> String:
	return data().natures[n.k].text.replace("{v}", Core.num(n.v))
static func kit(id: String) -> Variant: return find("kits", id)
static func strike() -> Dictionary: return data().strike
static func guard_up() -> Dictionary: return data().guardUp

static func school_name(id: String) -> String: return find("schools", id).name
static func school_line(id: String) -> String: return find("schools", id).line
static func ability_name(id: String) -> String: return Core.capped(id)

# Floors. Three to a region.

static func region_at(floor_number: int) -> Dictionary:
	return all("regions")[int(float(floor_number - 1) / 3)]

static func floor_name(floor_number: int) -> String:
	return region_at(floor_number).floors[(floor_number - 1) % 3][0]

static func floor_text(floor_number: int) -> String:
	return region_at(floor_number).floors[(floor_number - 1) % 3][1]

## What a skill does at a level, in words. Levels outside 1 to 3 read as the nearest.
static func skill_text(s: Dictionary, level: int) -> String:
	var i := mini(3, maxi(1, level)) - 1
	var who := "every foe" if s.target == "all" else "a foe"
	var out: Array[String] = []
	if s.damage[i] > 0:
		out.append("Deal %d%s%s" % [s.damage[i], ", %d times" % s.hits if s.hits > 1 else "", " to every foe" if s.target == "all" else ""])
	if s.poise[i] > 0:
		out.append("%d to footing%s" % [s.poise[i], " each hit" if s.hits > 1 else ""])
	if s.burn[i] > 0:
		out.append("%d burn%s" % [s.burn[i], " on " + who if s.damage[i] == 0 else ""])
	if s.exposed[i] > 0:
		out.append("exposed for " + Core.count(s.exposed[i], "turn"))
	if s.weak[i] > 0:
		out.append("weak for " + Core.count(s.weak[i], "turn") + (" on every foe" if s.damage[i] == 0 and s.target == "all" else ""))
	if s.ward[i] > 0:
		out.append("%d ward" % s.ward[i])
	if s.heal[i] > 0:
		out.append("heal %d" % s.heal[i])
	var t := Core.capped(", ".join(out)) + "." if not out.is_empty() else ""
	var extra := _trick_text(s.trick, i)
	if extra != "":
		t += (" " if t != "" else "") + extra
	return t

static func _trick_text(trick: Variant, i: int) -> String:
	if trick == null:
		return ""
	var n: Variant = trick.get("v")
	match trick.k:
		"tripleIfBroken": return "Three times that if its footing is broken."
		"halfAgainIfBroken": return "Half again if its footing is broken."
		"doubleIfFresh": return "Double against a foe at full health."
		"sharpTiming": return "A perfect tap deals 80% more. A mistimed one deals 20% less."
		"doubleBurn": return "Then double the burn on it."
		"burnHits": return "Deal %s times the foe's burn. The burn stays." % Core.num(n[i])
		"eatBurn": return "Put out a foe's burn, deal four times that much, and heal %d." % (n + 2 * i)
		"stoke": return "For this fight, burn you cause is %s higher." % Core.num(n[i])
		"echo": return "Your next skill happens twice."
		"effort": return "Gain %s effort." % Core.num(n[i])
		"effortNextTurn": return "Gain %s more effort next turn." % Core.num(n)
		"evade": return "The next %s you." % ("hit misses" if n[i] == 1 else "%d hits miss" % n[i])
		"nextHit": return "Your next attack deals %s%% more." % Core.num(n[i])
		"cleanse": return "Shed every ailment."
		"oil": return "Gain %s oil." % Core.num(n[i])
		"allEffort": return "Spends all your effort, and does that much for each point spent."
		"breakIfWinding": return "Breaks the footing of a foe about to land a wound-up or heavy blow."
		"burnNow": return "Every burning foe takes %s its burn at once. The burn stays." % ("all of" if n[i] == 1 else "%s times" % Core.num(n[i]))
		"ifBurning": return "If it is burning, also knock its footing by %s." % Core.num(n[i])
		"doubleIfWeak": return "Double against a Weak foe."
		"wardHits": return "Deals %s your Ward. The Ward stays." % ("as much as" if n[i] == 1 else "%s times" % Core.num(n[i]))
		"perUsed": return "Deals that again for each skill already used this turn."
		"doubleIfEvading": return "Double while a hit on you is set to miss."
	return ""
