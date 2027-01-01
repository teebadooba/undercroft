class_name OverScreen
extends GameScreen
## The end of a run, won or lost, and what it paid.

func _ready() -> void:
	var run := session.run
	var pay: Variant = session.payout
	var t: Dictionary = run.tally
	var by: Variant = null
	for v: Dictionary in Content.all("villains"):
		if by == null and run.ending != null and str(run.ending).ends_with(v.name):
			by = v
	main.sfx.play("victory" if run.won else "death")
	var cast: Array = []
	if run.won:
		cast = [["lit", 0], ["lit", 1.1], ["lit", 2.2], ["lit", 3.3], [main.hero(run), 4.4], ["lit", 5.6], ["lit", 6.7], ["lit", 7.8], ["lit", 8.9], ["lit", 10]]
	else:
		cast = [["lamp", 1.5], [main.hero(run), 4]]
		if by != null:
			cast.append([by.id, 6])
	var kids: Array = [Strip.new(cast, run.won)]
	var ending := UI.centred(UI.h1("The ninth lamp is lit" if run.won else "The lamp went out", "lamp" if run.won else "blood"))
	ending.name = "ending"
	kids.append(ending)
	kids.append(UI.centred(UI.p("Far above, a street you know turns gold, and someone at a window wonders who remembered." if run.won
		else "Floor %d, %s. Ended by: %s." % [run.floor_number, Content.floor_name(run.floor_number), run.ending])))
	if pay != null:
		var payout := UI.centred(UI.h1(Core.count(pay.embers, "ember"), "lamp"))
		payout.name = "payout"
		kids.append(UI.card(null, [UI.stack(0.2, [payout, UI.centred(UI.p("Yours to keep. You have %d to spend at the Guild." % session.profile.embers, "faint"))])]))
		for id: String in pay.feats:
			for f: Dictionary in Content.all("feats"):
				if f.id == id:
					kids.append(UI.plate(f.name, f.text, "+%d" % f.embers, "lamp"))
		if pay.newDepth:
			kids.append(UI.b("Depth %d is open." % session.profile.deepest))
	var facts := Shelf.new(1, 0.5, 3)
	for fact: Array in [["Villains beaten", t.kills], ["Lamps lit", t.lamps], ["Perfect hits", t.perfectHits], ["Perfect blocks", t.perfectBlocks], ["Hardest hit", t.bestHit], ["Checks passed", t.checksPassed]]:
		facts.put(UI.card(null, [UI.row(0.6, [UI.grow(UI.text(fact[0], "faint", 1.0, "body", true)), UI.text(str(fact[1]), "", 1.2, "bold", false)])]))
	kids.append(facts)
	var home := UI.button("To the Guild", to_guild, "Enter", "main big")
	home.name = "to-guild"
	home.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	kids.append(home)
	page(UI.stack(0.7, kids), [["Enter", "To the Guild"]], 46.0)

func to_guild() -> void:
	main.journal = []
	session.leave()
	main.show_page()

func key(k: String, e: InputEventKey) -> bool:
	if k == "Enter" and not e.echo:
		to_guild()
		return true
	return false
