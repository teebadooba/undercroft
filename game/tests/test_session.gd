extends "res://tests/case.gd"
## Saving, loading, and carrying a save over from the browser version.

const Runs := preload("res://tests/test_runs.gd")

var _stores := 0

## A store in an empty folder of its own.
func fresh_store() -> Store:
	_stores += 1
	var folder := "user://tests/%d/" % _stores
	DirAccess.make_dir_recursive_absolute(folder)
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + file)
	return Store.new(folder)

# The three session tests of the browser version.

func test_a_run_is_kept_and_paid_out_once() -> void:
	var files := fresh_store()
	var s := Session.new(files)
	var player := Player.new(Player.HANDS.average, 3)
	s.begin(4)
	same(s.page, "map", "a new run opens on the map")
	for i in 40:
		s.act(func(r: Run) -> void: player.act(r))
		s.turn_page()
	var again := Session.new(Store.new(files.folder))
	ok(again.is_underway() and again.run.hp == s.run.hp and again.page == "guild", "the run is still there after a restart")
	same(again.run.to_dict(), s.run.to_dict(), "and it is the same run")
	again.act(func(r: Run) -> void: player.finish(r))
	again.turn_page()
	ok(again.page == "over" and again.payout.embers > 0 and again.profile.embers == again.payout.embers, "paid out at the end")
	var after := Session.new(Store.new(files.folder))
	ok(not after.is_underway() and after.profile.embers == again.profile.embers and after.profile.runs == 1, "paid out once")

func test_a_damaged_save_is_put_aside() -> void:
	for bad: String in ['{"nope":1}', "{{{", "", "null", "[1,2]", '"text"']:
		var files := fresh_store()
		files.write_text(bad, "run")
		var s := Session.new(files)
		ok(s.run == null and s.notice == "Your saved run could not be opened, so it was put away. What you have bought is safe.", "told about %s" % bad)
		same(files.text("run-unreadable"), bad, "kept aside: %s" % bad)
		ok(files.text("run") == null, "and out of the way: %s" % bad)
	var files := fresh_store()
	files.write_text('{"embers":"lots"}', "guild")
	var s := Session.new(files)
	same(s.notice, "The Guild's books could not be read, so they were put away and new ones begun.", "told about the books")
	same([s.profile.embers, files.text("guild-unreadable")], [0, '{"embers":"lots"}'], "new books, old ones kept")

func test_export_and_import_carry_the_guild_and_the_run() -> void:
	var s := Session.new(fresh_store())
	s.change(func(p: Profile) -> void: p.embers = 77)
	s.begin(4)
	var text := s.export_text()
	var t := Session.new(fresh_store())
	ok(t.import_text(text), "imports")
	same(t.profile.embers, 77, "embers came over")
	same(t.run.to_dict(), s.run.to_dict(), "the run came over")
	for bad: String in ["", "{}", "null", text.replace('"embers":77', '"embers":"x"')]:
		ok(not t.import_text(bad), "turned away: %s" % bad.left(30))
	same(t.profile.embers, 77, "nothing changed by the bad files")

# Saves made by the browser version.

## A save from the first version, with the parts a fight has gained since then at rest.
func _as_today(save: Dictionary) -> Dictionary:
	if save.get("run") != null:
		for k: String in Fight._LATER:
			if not save.run.fight.has(k):
				save.run.fight[k] = Fight._LATER[k]
	return save

func test_browser_saves_load_and_play_on_the_same() -> void:
	for g: Dictionary in golden("saves"):
		var label: String = g.name
		var files := fresh_store()
		var s := Session.new(files)
		ok(s.import_text(g.text), label + ": imports")
		same(Core.from_json(s.export_text()), _as_today(Core.from_json(g.text)), label + ": exports the same again")
		same([s.page, s.is_underway(), s.run.stage if s.run != null else null], ["guild", g.stage != null, g.stage], label + ": opens at the Guild with the run waiting")
		var again := Session.new(Store.new(files.folder))
		same(Core.from_json(again.export_text()), _as_today(Core.from_json(g.text)), label + ": the same after a restart")
		if s.run == null:
			continue
		s.turn_page()
		same(s.page, g.stage, label + ": continues on the same screen")
		var run := s.run.clone()
		var bot := Player.new(Player.HANDS.average, 11)
		var n := 0
		while true:
			if Runs.checksum(Runs.digest(run)) != g.sums[n]:
				ok(false, "%s: plays on differently at act %d" % [label, n])
				break
			if n == g.sums.size() - 1:
				break
			bot.act(run)
			n += 1
		same(n, g.sums.size() - 1, label + ": acts played on")

func test_fractions_survive_a_file() -> void:
	# How hard a foe hits is the one fraction in a save. It must come back exactly, or a loaded run could go differently.
	for power: float in [1.2, 1.12, 1.22, 1.2 * 1.12, 1.2 * 1.22, 1.12 * 1.2, 1.2 * 1.12 * 1.2, 1.2 * 1.22 * 1.2]:
		ok(Core.from_json(Core.to_json({"p": power})).p == power, "%s through this version's file" % power)
	for pair: Array in [["1.3440000000000003", 1.2 * 1.12], ["1.464", 1.2 * 1.22], ["1.6128000000000002", 1.2 * 1.12 * 1.2], ["1.7568", 1.2 * 1.22 * 1.2]]:
		ok(Fight.exact_power(Core.from_json('{"p":%s}' % pair[0]).p) == pair[1], "%s as the browser writes it" % pair[0])
	same([Fight.exact_power(1.0), Fight.exact_power(1.5), Fight.exact_power(1.21)], [1.0, 1.5, 1.21], "other numbers are left alone")
	ok(Fight.exact_power(1.2000000001) == 1.2, "a near miss is put right")

func test_a_file_cut_short_changes_nothing() -> void:
	var saves: Array = golden("saves")
	var s := Session.new(fresh_store())
	ok(s.import_text(saves[1].text), "a good file first")
	var before := s.export_text()
	for g: Dictionary in saves:
		var text: String = g.text
		for cut: int in [1, 10, text.length() / 3, text.length() / 2, text.length() - 40, text.length() - 1]:
			ok(not s.import_text(text.left(cut)), "%s cut at %d is turned away" % [g.name, cut])
	same(s.export_text(), before, "and nothing changed")
	var files := fresh_store()
	files.write_text(Core.to_json(Core.from_json(saves[2].text).run).left(2000), "run")
	var t := Session.new(files)
	ok(t.run == null and t.notice != null and files.text("run-unreadable") != null, "a run file cut short is put aside")

## Every place in a value, as a list of keys and indexes to follow. Long lists give their first two and last places only.
func places(v: Variant, at: Array, out: Array) -> void:
	out.append(at)
	if typeof(v) == TYPE_DICTIONARY:
		for k: Variant in v:
			places(v[k], at + [k], out)
	elif typeof(v) == TYPE_ARRAY:
		var picks: Array = range(v.size()) if v.size() <= 6 else [0, 1, v.size() - 1]
		for i: int in picks:
			places(v[i], at + [i], out)

func test_an_edited_run_is_turned_away_or_plays() -> void:
	# Change one thing at a time in good saves to something that does not belong there.
	# Each result must either be refused or be a run the rules can carry on with. tools/test.sh fails on any engine error.
	var tried := 0
	var kept := 0
	for g: Dictionary in golden("saves"):
		var good: Variant = Core.from_json(g.text).run
		if good == null:
			continue
		ok(Run.read(good) != null, g.name + ": the untouched run reads")
		var all: Array = []
		places(good, [], all)
		for at: Array in all:
			if at.is_empty():
				continue
			for wrong: Variant in [null, "x", -1, 99, 2.5, true, [], {}, "gone"]:
				var o: Dictionary = good.duplicate(true)
				var holder: Variant = o
				for k: Variant in at.slice(0, at.size() - 1):
					holder = holder[k]
				var last: Variant = at[at.size() - 1]
				if typeof(wrong) == TYPE_STRING and wrong == "gone":
					if typeof(holder) == TYPE_DICTIONARY:
						holder.erase(last)
					else:
						holder.remove_at(last)
				else:
					holder[last] = wrong
				tried += 1
				var run := Run.read(o)
				if run == null:
					continue
				kept += 1
				var bot := Player.new(Player.HANDS.average, 5)
				for n in 25:
					if run.stage == "over":
						break
					bot.act(run)
				Ring.waiting(run, false)
	ok(tried > 5000 and kept > 0, "tried %d edits, %d were still runs" % [tried, kept])
	print("    %d edits tried, %d still read as runs and played on" % [tried, kept])
