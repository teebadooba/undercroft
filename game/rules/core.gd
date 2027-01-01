class_name Core
## What every rules file shares: the seeded dice, tile helpers, and the few places where
## JavaScript arithmetic has to be copied exactly so that the same seed gives the same run.

const MASK := 0xFFFFFFFF

## An unsigned 32-bit value, as JavaScript's `n >>> 0`.
static func u32(n: int) -> int:
	return n & MASK

## JavaScript's Math.imul, kept unsigned.
static func imul(a: int, b: int) -> int:
	a &= MASK
	b &= MASK
	return ((a & 0xFFFF) * b + ((((a >> 16) * b) & 0xFFFF) << 16)) & MASK

## Rounds half up, as the JavaScript rules do. Never use round(), which rounds half away from zero.
static func whole(n: float) -> int:
	return floori(n + 0.5)

## A number in words the way JavaScript prints it: 3, not 3.0, and 2.5 as it is.
static func num(v: Variant) -> String:
	if typeof(v) == TYPE_FLOAT and v == floorf(v) and absf(v) < 9.0e15:
		return str(int(v))
	return str(v)

static func capped(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)

## "1 turn", "2 turns".
static func count(n: int, word: String) -> String:
	return "%d %s%s" % [n, word, "" if n == 1 else "s"]

## Sorts in place and keeps equal items in their order, as JavaScript's sort does. less(a, b) is true when a comes first.
static func stable_sort(list: Array, less: Callable) -> void:
	for i in range(1, list.size()):
		var item: Variant = list[i]
		var j := i - 1
		while j >= 0 and less.call(item, list[j]):
			list[j + 1] = list[j]
			j -= 1
		list[j + 1] = item

## A value read from JSON, with every whole float turned into an int, all the way down.
## JSON has one kind of number, but here only an int can index a list, and 7 / 2 must not be 3.5 by accident.
static func ints(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			return int(v) if v == floorf(v) and absf(v) < 9.0e15 else v
		TYPE_ARRAY:
			for i: int in v.size():
				v[i] = ints(v[i])
		TYPE_DICTIONARY:
			for k: Variant in v:
				v[k] = ints(v[k])
	return v

## A copy that shares nothing with the original.
static func copy(v: Variant) -> Variant:
	return v.duplicate(true) if typeof(v) in [TYPE_ARRAY, TYPE_DICTIONARY] else v

## Whether a value read from a file has the shape the rules need, so that nothing later trips on it.
## A shape is a type (TYPE_INT, TYPE_BOOL, TYPE_STRING; TYPE_FLOAT takes any number; TYPE_NIL takes anything),
## [shape] for a list of that shape, { key: shape } for a dictionary with at least those keys,
## { "?": shape } for that shape or null, and { "*": shape } for a dictionary whose every value has that shape.
static func fits(v: Variant, shape: Variant) -> bool:
	var t := typeof(v)
	match typeof(shape):
		TYPE_INT:
			if shape == TYPE_NIL:
				return true
			if shape == TYPE_FLOAT:
				return t == TYPE_INT or (t == TYPE_FLOAT and is_finite(v))
			return t == shape
		TYPE_ARRAY:
			if t != TYPE_ARRAY:
				return false
			for x: Variant in v:
				if not fits(x, shape[0]):
					return false
			return true
		TYPE_DICTIONARY:
			if shape.has("?"):
				return v == null or fits(v, shape["?"])
			if t != TYPE_DICTIONARY:
				return false
			if shape.has("*"):
				for k: Variant in v:
					if typeof(k) != TYPE_STRING or not fits(v[k], shape["*"]):
						return false
				return true
			for k: Variant in shape:
				if not v.has(k) or not fits(v[k], shape[k]):
					return false
			return true
	return false

## The shape of a tile.
const PT := {"x": TYPE_INT, "y": TYPE_INT}

## Text for a save file. Whole numbers stay whole and fractions keep every digit.
static func to_json(v: Variant) -> String:
	return JSON.stringify(v, "", false, true)

## A value from JSON text with whole numbers as ints, or null if the text is not JSON.
static func from_json(text: String) -> Variant:
	var j := JSON.new()
	return ints(j.data) if j.parse(text) == OK else null

# Tiles. A tile is { "x": int, "y": int }, the shape it has in a save.

static func pt(x: int, y: int) -> Dictionary:
	return {"x": x, "y": y}

static func same_pt(a: Dictionary, b: Dictionary) -> bool:
	return a.x == b.x and a.y == b.y

## Steps between two tiles, walking in four directions.
static func steps(a: Dictionary, b: Dictionary) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

static func beside(p: Dictionary) -> Array:
	return [pt(p.x, p.y - 1), pt(p.x + 1, p.y), pt(p.x, p.y + 1), pt(p.x - 1, p.y)]

const TEMPO := {"quick": 0.75, "steady": 1.05, "slow": 1.5}


## Seeded dice (mulberry32). The same seed and the same choices always give the same run.
class Dice:
	extends RefCounted
	var state: int

	func _init(seed_value: int = 0, roll_once: bool = true) -> void:
		state = seed_value & Core.MASK
		if roll_once:
			next_u32()

	static func from_dict(d: Dictionary) -> Dice:
		return Dice.new(int(d.state), false)

	func to_dict() -> Dictionary:
		return {"state": state}

	## The next value as a whole number below 2^32.
	func next_u32() -> int:
		state = (state + 0x6D2B79F5) & Core.MASK
		var t := state
		t = Core.imul(t ^ (t >> 15), t | 1)
		t = (t ^ ((t + Core.imul(t ^ (t >> 7), t | 61)) & Core.MASK)) & Core.MASK
		return (t ^ (t >> 14)) & Core.MASK

	## The next value, from 0 up to but not including 1.
	func next() -> float:
		return next_u32() / 4294967296.0

	func below(n: int) -> int:
		return int(next() * n)

	func between(a: int, b: int) -> int:
		return a + below(b - a + 1)

	func chance(p: float) -> bool:
		return next() < p

	## One item. With a weight function, heavier items come up more often.
	func pick(list: Array, weight: Callable = Callable()) -> Variant:
		if not weight.is_valid():
			return list[below(list.size())]
		var sum := 0
		for x: Variant in list:
			sum += int(weight.call(x))
		var r := below(maxi(1, sum))
		for x: Variant in list:
			r -= int(weight.call(x))
			if r < 0:
				return x
		return list[list.size() - 1]

	func shuffled(list: Array) -> Array:
		var out := list.duplicate()
		for i in range(out.size() - 1, 0, -1):
			var j := below(i + 1)
			var t: Variant = out[i]
			out[i] = out[j]
			out[j] = t
		return out
