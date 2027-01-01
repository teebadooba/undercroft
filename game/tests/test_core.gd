extends "res://tests/case.gd"

func test_dice_match_the_javascript() -> void:
	for g: Dictionary in golden("dice"):
		var d := Core.Dice.new(g.seed)
		var label := "seed %d" % g.seed
		var got := []
		for i in 200:
			got.append(d.next_u32())
		same(got, g.next, label + " next")
		got = []
		for i in 50:
			got.append(d.below(6))
		same(got, g.below, label + " below")
		got = []
		for i in 50:
			got.append(d.between(3, 9))
		same(got, g.between, label + " between")
		same(d.shuffled(range(20)), g.shuffled, label + " shuffled")
		var weights := [1, 0, 5, 2]
		got = []
		for i in 50:
			got.append(d.pick(range(4), func(i: int) -> int: return weights[i]))
		same(got, g.picks, label + " weighted picks")
		got = []
		for i in 20:
			got.append(d.pick(["a", "b", "c"]))
		same(got, g.plain, label + " plain picks")
		got = []
		for i in 40:
			got.append(d.chance(0.3))
		same(got, g.chance, label + " chance")
		same(d.state, g.state, label + " state")
		same(Core.Dice.from_dict(d.to_dict()).next_u32(), d.next_u32(), label + " saved dice go on the same")

func test_arithmetic_like_javascript() -> void:
	same(Core.imul(0xFFFFFFFF, 0xFFFFFFFF), 1, "imul wraps")
	same(Core.imul(0x6D2B79F5, 0x9E3779B9), 3669159693, "imul of two large values")
	same(Core.whole(2.5), 3, "half rounds up")
	same(Core.whole(-2.5), -2, "minus a half rounds up too")
	same(Core.whole(7.49), 7, "below a half rounds down")
	same(Core.capped("burn"), "Burn", "capped")
	same(Core.count(1, "turn"), "1 turn", "count one")
	same(Core.count(3, "turn"), "3 turns", "count many")

func test_stable_sort_keeps_equal_items_in_order() -> void:
	var list := [["b", 2], ["a", 1], ["c", 2], ["d", 1], ["e", 2]]
	Core.stable_sort(list, func(a: Array, b: Array) -> bool: return a[1] < b[1])
	same(list.map(func(x: Array) -> String: return x[0]), ["a", "d", "b", "c", "e"], "order")

func test_ints_only_changes_whole_floats() -> void:
	var v: Variant = Core.ints(JSON.parse_string('{"a": 3, "b": 0.75, "c": [1, 2.5, {"d": 4}]}'))
	ok(typeof(v.a) == TYPE_INT and typeof(v.b) == TYPE_FLOAT and typeof(v.c[0]) == TYPE_INT and typeof(v.c[2].d) == TYPE_INT, "types")
