class_name Floor
extends RefCounted
## One floor of the undercroft: a small maze that fits on the screen.
##
## A mark is { id, at, kind, hidden }. kind is { k: "foes", ids, elite }, { k: "check", id },
## { k: "item", id }, or { k: "chest" | "lamp" | "stairs" }.

const WIDTH := 9
const HEIGHT := 13
const ACROSS := 4  # cells across, (WIDTH - 1) / 2
const DOWN := 6    # cells down, (HEIGHT - 1) / 2
const NO_LIMIT := 1 << 30

## Which tiles can be walked on, row by row.
var open: Array = []
## Which tiles the lamp has shown.
var seen: Array = []
var marks: Array = []
var start: Dictionary
var stairs: Dictionary

static func holds(p: Dictionary) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < WIDTH and p.y < HEIGHT

static func index(p: Dictionary) -> int:
	return p.y * WIDTH + p.x

static func at(i: int) -> Dictionary:
	return Core.pt(i % WIDTH, int(float(i) / WIDTH))

static func is_foe(m: Dictionary) -> bool:
	return m.kind.k == "foes"

static func mark_name(m: Dictionary) -> String:
	match m.kind.k:
		"foes":
			var names: Array = m.kind.ids.map(func(i: String) -> String: return Content.villain(i).name)
			return ("Hardened " if m.kind.elite else "") + ", ".join(names)
		"check": return "Something odd"
		"item": return Content.item(m.kind.id).name
		"chest": return "A Guild chest"
		"lamp": return "An unlit lamp"
		"stairs": return "The stairs down"
	return ""

static func _cell(x: int, y: int) -> Dictionary:
	return Core.pt(2 * x + 1, 2 * y + 1)

static func _is_cell(p: Dictionary) -> bool:
	return p.x % 2 == 1 and p.y % 2 == 1 and p.x >= 1 and p.y >= 1 and p.x <= 2 * ACROSS - 1 and p.y <= 2 * DOWN - 1

## Digs a new floor. kinds.call(true) lists what waits on the way to the stairs, kinds.call(false) what is off it.
## guarded, if not null, stands on the stairs. With no dice, makes an empty floor to be filled from a save.
func _init(dice: Core.Dice = null, kinds: Callable = Callable(), guarded: Variant = null) -> void:
	if dice == null:
		return
	open.resize(WIDTH * HEIGHT)
	open.fill(false)
	var cells: Array = []
	for y in DOWN:
		for x in ACROSS:
			cells.append(_cell(x, y))
	# A maze that reaches everywhere.
	start = _cell(dice.below(ACROSS), DOWN - 1)
	var trail: Array = [start]
	open[index(start)] = true
	while not trail.is_empty():
		var here: Dictionary = trail[trail.size() - 1]
		var next: Array = []
		for p: Dictionary in Core.beside(here):
			var q := Core.pt(2 * p.x - here.x, 2 * p.y - here.y)
			if _is_cell(q) and not open[index(q)]:
				next.append(q)
		if next.is_empty():
			trail.pop_back()
			continue
		var to: Dictionary = dice.pick(next)
		open[index(Core.pt((here.x + to.x) >> 1, (here.y + to.y) >> 1))] = true
		open[index(to)] = true
		trail.append(to)
	# Extra gaps, so there is more than one way round, and a few rooms.
	for c: Dictionary in cells:
		for wall: Dictionary in [Core.pt(c.x + 1, c.y), Core.pt(c.x, c.y + 1)]:
			if wall.x < WIDTH - 1 and wall.y < HEIGHT - 1 and dice.chance(0.16):
				open[index(wall)] = true
	for n in 2:
		var cx := dice.below(ACROSS - 1)
		var cy := dice.below(DOWN - 1)
		var corner := _cell(cx, cy)
		for y in 3:
			for x in 3:
				open[index(Core.pt(corner.x + x, corner.y + y))] = true
	seen.resize(open.size())
	seen.fill(false)
	var far := reach(start)
	var farthest := cells.duplicate()
	Core.stable_sort(farthest, func(a: Dictionary, b: Dictionary) -> bool:
		var da: int = far[index(a)]
		var db: int = far[index(b)]
		if da != db:
			return da > db
		if a.y != b.y:
			return a.y > b.y
		return a.x > b.x)
	stairs = farthest[dice.below(3)]

	if guarded != null:
		_add(guarded, stairs)
	_add({"k": "stairs"}, stairs)
	# Something waits on the way to the stairs; everything else is worth a detour.
	var way: Array = route(start, stairs)
	if way == null:
		way = []
	var on_way: Array = dice.shuffled(way.filter(func(p: Dictionary) -> bool: return _is_cell(p) and not Core.same_pt(p, stairs) and far[index(p)] >= 3))
	var off: Array = dice.shuffled(cells.filter(func(p: Dictionary) -> bool:
		return not way.any(func(w: Dictionary) -> bool: return Core.same_pt(w, p)) and not Core.same_pt(p, start) and far[index(p)] >= 2))
	for kind: Dictionary in kinds.call(true):
		var p: Variant = on_way.pop_back() if not on_way.is_empty() else (off.pop_back() if not off.is_empty() else null)
		if p != null:
			_add(kind, p)
	for kind: Dictionary in kinds.call(false):
		var p: Variant = off.pop_back() if not off.is_empty() else (on_way.pop_back() if not on_way.is_empty() else null)
		if p != null:
			_add(kind, p)

func _add(kind: Dictionary, p: Dictionary) -> void:
	marks.append({"id": marks.size() + 1, "at": p, "kind": kind, "hidden": false})

func to_dict() -> Dictionary:
	return {"open": open.duplicate(), "seen": seen.duplicate(), "marks": marks.duplicate(true), "start": start.duplicate(), "stairs": stairs.duplicate()}

static func from_dict(o: Dictionary) -> Floor:
	var f := Floor.new()
	f.open = o.open.duplicate()
	f.seen = o.seen.duplicate()
	f.marks = o.marks.duplicate(true)
	f.start = o.start.duplicate()
	f.stairs = o.stairs.duplicate()
	return f

## Whether a dictionary from a file can be made into a floor.
static func fits(o: Variant) -> bool:
	var mark := {"id": TYPE_INT, "at": Core.PT, "kind": {"k": TYPE_STRING}, "hidden": TYPE_BOOL}
	if not Core.fits(o, {"open": [TYPE_BOOL], "seen": [TYPE_BOOL], "marks": [mark], "start": Core.PT, "stairs": Core.PT}):
		return false
	if o.open.size() != WIDTH * HEIGHT or o.seen.size() != WIDTH * HEIGHT or not holds(o.start) or not holds(o.stairs):
		return false
	for m: Dictionary in o.marks:
		match m.kind.k:
			"foes":
				if not Core.fits(m.kind, {"ids": [TYPE_STRING], "elite": TYPE_BOOL}) or m.kind.ids.is_empty():
					return false
			"check", "item":
				if not Core.fits(m.kind, {"id": TYPE_STRING}):
					return false
			"chest", "lamp", "stairs":
				pass
			_:
				return false
	return true

func clone() -> Floor:
	return Floor.from_dict(to_dict())

func is_open(p: Dictionary) -> bool:
	return holds(p) and open[index(p)]

func is_seen(p: Dictionary) -> bool:
	return holds(p) and seen[index(p)]

## The mark the lamplighter would meet on a tile, or null. A guard is met before whatever it guards.
func mark(p: Dictionary) -> Variant:
	for m: Dictionary in marks:
		if Core.same_pt(m.at, p):
			return m
	return null

func visible_marks() -> Array:
	return marks.filter(func(m: Dictionary) -> bool: return not m.hidden and is_seen(m.at))

## Steps from a tile to every tile that can be walked to, up to a distance. Keyed by tile index.
func reach(from: Dictionary, limit: int = NO_LIMIT, through: Callable = Callable()) -> Dictionary:
	var far := {index(from): 0}
	var edge: Array = [from]
	var n := 0
	while not edge.is_empty() and n < limit:
		n += 1
		var next: Array = []
		for e: Dictionary in edge:
			for p: Dictionary in Core.beside(e):
				if not is_open(p) or far.has(index(p)) or (through.is_valid() and not through.call(p)):
					continue
				far[index(p)] = n
				next.append(p)
		edge = next
	return far

## The shortest walk over seen tiles, going round anything standing in the way. Leaves out the first tile. null if there is none.
func path(from: Dictionary, to: Dictionary) -> Variant:
	if Core.same_pt(from, to) or not is_open(to) or not is_seen(to):
		return null
	var blocked := {}
	for m: Dictionary in visible_marks():
		blocked[index(m.at)] = true
	return route(from, to, func(p: Dictionary) -> bool: return is_seen(p) and (Core.same_pt(p, to) or not blocked.has(index(p))))

## The way to the nearest tile with something still dark beside it, or null.
func way_on(from: Dictionary) -> Variant:
	var best: Variant = null
	var shown := visible_marks()
	for i in WIDTH * HEIGHT:
		var p := at(i)
		if Core.same_pt(p, from) or not is_open(p) or not is_seen(p):
			continue
		if not Core.beside(p).any(func(q: Dictionary) -> bool: return is_open(q) and not is_seen(q)):
			continue
		if shown.any(func(m: Dictionary) -> bool: return Core.same_pt(m.at, p)):
			continue
		var found: Variant = path(from, p)
		if found != null and (best == null or found.size() < best.size()):
			best = found
	return best

## The shortest walk from one tile to another, without the first tile, or null.
func route(from: Dictionary, to: Dictionary, through: Callable = Callable()) -> Variant:
	var far := reach(from, NO_LIMIT, through)
	if not far.has(index(to)):
		return null
	var d: int = far[index(to)]
	var out: Array = [to]
	while d > 1:
		d -= 1
		for p: Dictionary in Core.beside(out[out.size() - 1]):
			if holds(p) and far.get(index(p), -1) == d:
				out.append(p)
				break
	out.reverse()
	return out

## Lights the tiles near a point, and the walls beside them. Returns the marks that came into view.
func light(p: Dictionary, radius: int) -> Array:
	var before := {}
	for m: Dictionary in visible_marks():
		before[m.id] = true
	for i: int in reach(p, radius):
		var near := at(i)
		for y in range(near.y - 1, near.y + 2):
			for x in range(near.x - 1, near.x + 2):
				var q := Core.pt(x, y)
				if holds(q) and (Core.same_pt(q, near) or not is_open(q)):
					seen[index(q)] = true
	return visible_marks().filter(func(m: Dictionary) -> bool: return not before.has(m.id))

func light_all() -> void:
	seen.fill(true)

## Shows the villains, the lamp and the stairs without the walk between.
func hear() -> void:
	for m: Dictionary in marks:
		if not m.hidden and m.kind.k in ["foes", "lamp", "stairs"]:
			seen[index(m.at)] = true

## Puts something on a free tile at least four steps from the start, where it cannot be seen until met.
func hide(kind: Dictionary, dice: Core.Dice) -> void:
	var taken := {}
	for m: Dictionary in marks:
		taken[index(m.at)] = true
	var far := reach(start)
	var free: Array = []
	for i: int in far:
		if far[i] >= 4 and not taken.has(i):
			free.append(i)
	free.sort()
	if free.is_empty():
		return
	var top := 0
	for m: Dictionary in marks:
		top = maxi(top, m.id)
	marks.append({"id": top + 1, "at": at(dice.pick(free)), "kind": kind, "hidden": true})
