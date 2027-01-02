extends "res://tests/case.gd"

func test_the_shop_matches() -> void:
	var g: Dictionary = golden("guild")
	same(Profile.upgrades(), g.upgrades, "every upgrade")
	same(Profile.new().to_dict(), g.fresh, "a fresh book")
	same(Profile.full().to_dict(), g.full, "everything bought")

func test_buying() -> void:
	var g: Dictionary = golden("guild")
	var p := Profile.new()
	p.embers = 900
	var n := 0
	for b: Dictionary in g.buys:
		var u: Dictionary = Profile.upgrade(b.id)
		var before := [p.price(u), p.can_buy(u)]
		p.buy(u)
		same([before[0], before[1], p.embers, p.rank(u.id)], [b.price, b.could, b.embers, b.rank], "buy %d, %s" % [n, b.id])
		n += 1
	same(p.to_dict(), g.afterBuys, "the book after buying")

func test_closing_runs() -> void:
	var g: Dictionary = golden("guild")
	for part: Array in [[Profile.new(), g.closes], [_deep(), g.top]]:
		var p: Profile = part[0]
		for c: Dictionary in part[1]:
			same(p.close(c.run), c.payout, "payout for run %d" % c.run.id)
			same(p.to_dict(), c.after, "the book after run %d" % c.run.id)

func _deep() -> Profile:
	var p := Profile.new()
	p.deepest = 8
	p.depth = 8
	return p

func test_which_books_are_accepted() -> void:
	var g: Dictionary = golden("guild")
	for s: Dictionary in g.sound:
		same(Profile.read(s.o) != null, s.ok, "accepting %s" % JSON.stringify(s.o).left(80))
	var full := Profile.read(g.full)
	same(full.to_dict(), g.full, "a book read back is the same")
	ok(Profile.read("text") == null and Profile.read(null) == null and Profile.read([]) == null, "things that are not books")
	var has := Profile.new()
	has.ranks["kit-bell"] = 1
	same(Content.all("kits").map(func(k: Dictionary) -> bool: return has.has(k.id)), g.has, "kits owned")
