extends "res://tests/case.gd"

func test_counts() -> void:
	var c: Dictionary = golden("texts").counts
	for kind: String in c:
		same(Content.all(kind).size(), c[kind], kind)
	same(Content.all("skills").size(), 40, "skills that belong to a school")
	same(Content.all("relics").size(), 36, "relics")
	same(Content.all("villains").size(), 25, "villains")
	same(Content.all("checks").size(), 24, "checks")

func test_skill_texts_match_the_javascript() -> void:
	for g: Dictionary in golden("texts").skills:
		var s: Dictionary = Content.skill(g.id)
		for level in [1, 2, 3]:
			same(Content.skill_text(s, level), g.texts[level - 1], "%s level %d" % [g.id, level])
		same([Content.skill_text(s, 0), Content.skill_text(s, 9)], g.clamped, g.id + " outside 1 to 3")
		same(s.isAttack, g.isAttack, g.id + " is an attack")

func test_floors_and_names() -> void:
	var g: Dictionary = golden("texts")
	for n in range(1, Content.LAST_FLOOR + 1):
		var f: Dictionary = g.floors[n - 1]
		same([Content.region_at(n).id, Content.floor_name(n), Content.floor_text(n)], [f.region, f.name, f.text], "floor %d" % n)
	same(Content.ABILITIES.map(Content.ability_name), g.abilities, "ability names")
	same(Content.ABILITIES, Content.data().abilities, "abilities")
	same(Content.SCHOOLS, Content.all("schools").map(func(s: Dictionary) -> String: return s.id), "schools")
	same(Content.LAST_FLOOR, Content.data().lastFloor, "last floor")

func test_finding() -> void:
	ok(Content.skill("strike") != null and Content.skill("guard") != null, "Strike and Guard are found")
	ok(Content.exists("relics", "soup") and not Content.exists("relics", "nothing") and not Content.exists("relics", null), "exists")
	ok(Content.find("villains", "nobody") == null, "a missing villain is null")
