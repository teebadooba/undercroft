extends SceneTree
## tools/test.sh runs this. Every res://tests/test_*.gd is loaded and each of its test_ methods called.

func _init() -> void:
	var only := OS.get_cmdline_user_args()
	var failed := 0
	var total := 0
	var names := Array(DirAccess.get_files_at("res://tests"))
	names.sort()
	for file: String in names:
		if not (file.begins_with("test_") and file.ends_with(".gd")):
			continue
		if not only.is_empty() and not only.has(file.trim_suffix(".gd")):
			continue
		var script: GDScript = load("res://tests/" + file)
		if script == null or not script.can_instantiate():
			print("FAIL %s: does not load" % file)
			failed += 1
			continue
		var case: RefCounted = script.new()
		var began := Time.get_ticks_msec()
		for m: Dictionary in script.get_script_method_list():
			if String(m.name).begins_with("test_"):
				var before: int = case.failures.size()
				case.call(m.name)
				for f: String in case.failures.slice(before):
					print("  %s: %s" % [m.name, f])
		total += case.checks
		var bad: int = case.failures.size()
		failed += bad
		print("%s %s: %d checks, %d ms" % ["FAIL" if bad else "ok  ", file, case.checks, Time.get_ticks_msec() - began])
	print("%d checks, %d failed" % [total, failed])
	quit(1 if failed else 0)
