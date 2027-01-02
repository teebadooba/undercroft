class_name GuildScreen
extends GameScreen
## The Guild: where a run starts, and where embers are spent.

const SHELVES := {"training": "Training", "kit": "Training", "skill": "Skills", "relic": "Relics"}

func _ready() -> void:
	draw()
	if not session.settings.seenHelp:
		session.adjust({"seenHelp": true})
		main.help()

func start() -> void:
	session.begin(main.fixed_seed)
	main.journal = []
	main.write("Floor 1, %s" % Content.floor_name(1), "turn")
	main.write(session.run.note if session.run.note != null else "")
	main.sfx.play("door")
	main.show_page()

func go_on() -> void:
	main.sfx.play("door")
	session.turn_page()
	main.show_page()

func primary() -> void:
	if session.is_underway():
		go_on()
	else:
		start()

func _scroll() -> int:
	var s := get_node_or_null("scroll") as ScrollContainer
	return s.scroll_vertical if s != null else 0

func draw(keep_place: bool = false) -> void:
	var p := session.profile
	var underway := session.is_underway()
	var place := _scroll() if keep_place else 0
	var all := UI.stack(0.7)

	all.add_child(UI.row(0.6, [UI.grow(UI.h1("Undercroft")), UI.button("Settings", func() -> void: Dialogs.settings(main)), UI.button("Save file", func() -> void: Dialogs.saves(main))]))
	if session.notice != null:
		var notice := UI.p(session.notice, "lamp")
		notice.name = "notice"
		all.add_child(notice)
	if not main.can_save:
		all.add_child(UI.p("The game cannot write to its save folder. Progress will be lost when it closes.", "blood"))
	all.add_child(Strip.new([["lit", 1], ["door", 5, 1], [main.hero(session.run if underway else null), 6.6], ["lit", 9]], true))
	all.add_child(UI.centred(UI.p("Nine floors down, nine lamps gone out. Go and light them." if p.runs == 0 else "%s, %s. Deepest floor: %d." % [Core.count(p.runs, "run"), Core.count(p.wins, "win"), p.best_floor])))

	var begin := UI.button("Go on, floor %d" % session.run.floor_number if underway else "Go down", primary, "Enter", "main big")
	begin.name = "begin"
	var go := UI.row(0.6, [begin])
	go.alignment = BoxContainer.ALIGNMENT_CENTER
	if underway:
		go.add_child(UI.middle(UI.button("New run", func() -> void: main.ask("Start over?", "The run you are on ends without paying its embers.", "Start a new run", start))))
	all.add_child(go)

	all.add_child(UI.h2("Next run, begin with" if underway else "Begin with"))
	var kits := Shelf.new(24)
	for k: Dictionary in Content.all("kits"):
		if p.has(k.id):
			var id: String = k.id
			kits.put(UI.choice("", k.name, "%s %s\n%s: %s" % [k.text, Content.school_line(k.id), k.effort.name, k.effort.text], "Chosen" if p.kit == k.id else "", func() -> void:
				session.pick_kit(id)
				draw(true)
				main.sfx.play("menu"), "lamp" if p.kit == k.id else null, UI.sprite("hero-" + k.id, 3)))
	all.add_child(kits)

	if p.deepest > 0:
		var less := UI.button("−", func() -> void:
			session.pick_depth(p.depth - 1)
			draw(true))
		less.disabled = p.depth <= 0
		UI.tip(less, "Shallower")
		var more := UI.button("+", func() -> void:
			session.pick_depth(p.depth + 1)
			draw(true))
		more.disabled = p.depth >= p.deepest
		UI.tip(more, "Deeper")
		all.add_child(UI.row(0.6, [UI.h2("Depth %d" % p.depth, "", false), less, more]))
		all.add_child(UI.p("The usual dangers." if p.depth == 0 else "%s Embers are worth %d%% more." % [" ".join(Content.all("depthRules").slice(0, p.depth)), 15 * p.depth], "faint"))

	var embers := UI.b("%d embers to spend" % p.embers, "lamp")
	embers.name = "embers"
	all.add_child(UI.row(0.6, [UI.grow(UI.h2("The Guild")), embers]))
	all.add_child(UI.p("Every run pays embers, however it ends. What you buy here is yours for good.", "faint"))
	var tabs := UI.row(0.6)
	for s: String in ["Training", "Skills", "Relics", "Feats"]:
		var tab := UI.button(s, func() -> void:
			main.shelf = s
			draw(true))
		tab.tone = "lamp" if s == main.shelf else null
		tab.restyle()
		tabs.add_child(tab)
	all.add_child(tabs)

	var wares := Shelf.new(24)
	wares.name = "wares"
	if main.shelf == "Feats":
		for f: Dictionary in Content.all("feats"):
			var done: bool = p.feats.has(f.id)
			wares.put(UI.plate(f.name, f.text, "Done" if done else "%d embers" % f.embers, "moss" if done else null))
	else:
		for u: Dictionary in Profile.upgrades():
			if SHELVES[u.kind.k] != main.shelf:
				continue
			var price: Variant = p.price(u)
			var school: Variant = Content.skill(u.kind.v).school if u.kind.k == "skill" else null
			var icon: Control = null
			if school != null:
				icon = UI.sprite(school, 1.5)
			elif u.kind.k == "relic":
				icon = UI.sprite("relic", 1.5)
			elif u.kind.k == "kit":
				icon = UI.sprite("hero-" + u.kind.v, 2)
			var tag := ""
			if school != null:
				tag = Content.school_name(school)
			elif u.prices.size() > 1:
				tag = "%d of %d" % [p.rank(u.id), u.prices.size()]
			var extra: Control
			if price == null:
				extra = UI.b("Yours", "moss")
			elif p.can_buy(u):
				extra = UI.button("Buy %d" % price, func() -> void:
					main.sfx.play("coin")
					session.buy(u)
					draw(true), "", "main")
			else:
				extra = UI.text("%d embers" % price, "faint", 1.0, "body", false)
			extra.name = "buy-" + u.id
			var plate := UI.plate(u.name, u.text, tag, "moss" if price == null else school, extra, icon)
			plate.set_meta("buy", extra)
			wares.put(plate)
	all.add_child(wares)
	all.add_child(UI.p("Version %s. F11 fills the screen." % ProjectSettings.get_setting("application/config/version"), "faint", 0.9))
	page(all, [["Enter", "Go on with your run" if underway else "Start a run"], ["Tab", "Next button"]], 82.0, place)

func key(k: String, _e: InputEventKey) -> bool:
	if k == "Enter":
		primary()
		return true
	return false
