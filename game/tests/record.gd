extends SceneTree
## tools/record.sh runs this. It plays the test bot's runs with the rules as they are now and writes what
## the tests compare against: tests/golden/runs.json.gz, the skill texts in texts.json, the shop list in
## guild.json, and how each saved run in saves.json plays on. Run it after a rule or a number is changed on purpose, and read what it prints
## (how many runs changed, and how far each kind of player gets) before committing the new files.
## With "-- --look" it prints the same and writes nothing.

const Runs := preload("res://tests/test_runs.gd")
const SHOTS_AT := [1, 60, 400, 1500]
const FOLDER := "res://tests/golden/"

static func cases() -> Array:
	var out: Array = []
	var kits := Content.all("kits")
	for hands: String in ["poor", "average", "skilled"]:
		for full: bool in [false, true]:
			for i in 15:
				out.append({"hands": hands, "full": full, "seed": 1000 + i, "bot": i + 7, "depth": i % 9 if full else 0,
					"kit": kits[i % kits.size()].id if full else "hook"})
	return out

static func play(c: Dictionary) -> Dictionary:
	var run: Run = Runs.begin(c)
	var bot := Player.new(Player.HANDS[c.hands], c.bot)
	var sums: Array = []
	var rings: Array = []
	var shots := {}
	var n := 0
	while true:
		sums.append(Runs.checksum(Runs.digest(run)))
		if SHOTS_AT.has(n):
			shots[str(n)] = run.to_dict()
		if run.stage == "fight" and (run.fight.swing != null or run.fight.blow != null) and rings.size() < 40:
			var ring := Ring.waiting(run, false)
			var slow := Ring.waiting(run, true)
			rings.append([n] if ring == null else [n, ring.seconds, ring.good, ring.perfect, slow.seconds, slow.end()])
		if run.stage == "over" or n >= 20000:
			break
		bot.act(run)
		n += 1
	var out := c.duplicate()
	out.merge({"sums": sums, "rings": rings, "shots": shots, "end": run.to_dict()})
	return out

static func read_gz(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return Core.from_json(FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())

func _init() -> void:
	var look := OS.get_cmdline_user_args().has("--look")
	var before: Variant = read_gz(FOLDER + "runs.json.gz")
	var runs: Array = []
	var changed := 0
	var groups := {}
	var number := 0
	for c: Dictionary in cases():
		var r := play(c)
		runs.append(r)
		if before == null or number >= before.size() or before[number].sums != r.sums:
			changed += 1
		var key := "%s, %s" % [c.hands, "everything unlocked" if c.full else "fresh"]
		if not groups.has(key):
			groups[key] = {"won": 0, "floors": 0, "n": 0}
		groups[key].n += 1
		groups[key].floors += r.end.floorNumber
		groups[key].won += 1 if r.end.won else 0
		number += 1
	for key: String in groups:
		var g: Dictionary = groups[key]
		print("%-32s won %2d of %d, reached floor %.1f on average" % [key, g.won, g.n, float(g.floors) / g.n])
	print("%d of %d runs go differently from the recorded ones" % [changed, runs.size()])

	var texts: Dictionary = Core.from_json(FileAccess.get_file_as_string(FOLDER + "texts.json"))
	var lines: Array = []
	var book: Array = [Content.strike(), Content.guard_up()]
	book.append_array(Content.all("skills"))
	for s: Dictionary in book:
		lines.append({"id": s.id, "isAttack": s.isAttack, "texts": [1, 2, 3].map(func(level: int) -> String: return Content.skill_text(s, level)),
			"clamped": [Content.skill_text(s, 0), Content.skill_text(s, 9)]})
	var texts_changed := Core.to_json(lines) != Core.to_json(texts.skills)
	print("skill texts %s" % ("changed" if texts_changed else "are the same"))
	for kind: String in texts.counts:
		texts.counts[kind] = Content.all(kind).size()
	texts.skills = lines

	var guild: Dictionary = Core.from_json(FileAccess.get_file_as_string(FOLDER + "guild.json"))
	guild.upgrades = Profile.upgrades()
	guild.full = Profile.full().to_dict()
	# Saved runs from the first version must still load, and from there they play on by today's rules.
	var saves: Array = Core.from_json(FileAccess.get_file_as_string(FOLDER + "saves.json"))
	for g: Dictionary in saves:
		var saved: Variant = Core.from_json(g.text).get("run")
		if saved == null:
			continue
		var run := Run.read(saved)
		var bot := Player.new(Player.HANDS.average, 11)
		var sums: Array = [Runs.checksum(Runs.digest(run))]
		while run.stage != "over" and sums.size() <= 300:
			bot.act(run)
			sums.append(Runs.checksum(Runs.digest(run)))
		g.sums = sums

	if look:
		print("nothing written")
	else:
		var file := FileAccess.open(FOLDER + "runs.json.gz", FileAccess.WRITE)
		file.store_buffer(Core.to_json(runs).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
		file.close()
		file = FileAccess.open(FOLDER + "texts.json", FileAccess.WRITE)
		file.store_string(Core.to_json(texts))
		file.close()
		for pair: Array in [["guild.json", guild], ["saves.json", saves]]:
			file = FileAccess.open(FOLDER + pair[0], FileAccess.WRITE)
			file.store_string(Core.to_json(pair[1]))
			file.close()
		print("written: runs.json.gz, texts.json, and the shop list and played-on saves")
	quit(0)
