extends "res://tests/case.gd"

const ON_WAY := [{"k": "foes", "ids": ["nipper", "spitter"], "elite": false}, {"k": "check", "id": "wishingtank"}, {"k": "foes", "ids": ["reader"], "elite": true}]
const OFF := [{"k": "chest"}, {"k": "lamp"}, {"k": "item", "id": "loaf"}, {"k": "foes", "ids": ["nipper"], "elite": false}, {"k": "check", "id": "twocups"}]

func test_floors_match_the_javascript() -> void:
	for g: Dictionary in golden("floors"):
		var seed_value: int = g.seed
		var label := "seed %d" % seed_value
		var dice := Core.Dice.new(seed_value * 7919)
		var f := Floor.new(dice, func(on: bool) -> Array: return ON_WAY.slice(0, 1 + seed_value % 3) if on else OFF.slice(0, 2 + seed_value % 4), g.guarded)
		same(f.to_dict(), g.made, label + " as made")
		same(f.marks.map(Floor.mark_name), g.names, label + " names")
		same(_ids(f.light(f.start, 2)), g.came, label + " first light")
		same(f.seen, g.lit, label + " seen after first light")
		same(f.way_on(f.start), g.wayOn1, label + " way on")
		var here: Dictionary = f.start
		var n := 0
		for s: Dictionary in g.steps:
			var w: Array = f.way_on(here)
			here = w[w.size() - 1]
			same([here, w.size(), _ids(f.light(here, 2))], [s.to, s.len, s.came], "%s walk %d" % [label, n])
			n += 1
		same(_ids(f.visible_marks()), g.visible, label + " visible")
		same(f.path(here, f.start), g.pathBack, label + " path back")
		same(f.path(f.start, f.stairs), g.pathStairs, label + " path to the stairs")
		same(f.path(here, here), g.pathSelf, label + " path to itself")
		var far := f.reach(f.start, 3)
		var keys := far.keys()
		keys.sort()
		same(keys.map(func(k: int) -> Array: return [k, far[k]]), g.reach3, label + " reach 3")
		var other := f.clone()
		other.hear()
		same(other.seen, g.heard, label + " heard")
		f.hide({"k": "foes", "ids": ["nipper"], "elite": false}, dice)
		f.hide({"k": "chest"}, dice)
		same(f.marks, g.hidden, label + " hidden marks")
		var m: Variant = f.mark(f.stairs)
		same(m.id if m != null else null, g.markAtStairs, label + " mark at the stairs")
		f.light_all()
		same(_ids(f.visible_marks()), g.afterSeen, label + " all lit")
		same(dice.state, g.state, label + " dice")
		var probes := [Core.pt(-1, 0), Core.pt(0, 0), Core.pt(1, 1), Core.pt(8, 12), Core.pt(9, 3), f.start]
		same(probes.map(func(p: Dictionary) -> Array: return [f.is_open(p), f.is_seen(p)]), g.probes, label + " probes")
		same(Floor.from_dict(f.to_dict()).to_dict(), f.to_dict(), label + " saved and read")

func _ids(list: Array) -> Array:
	return list.map(func(m: Dictionary) -> int: return m.id)
