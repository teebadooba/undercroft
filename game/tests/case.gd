extends RefCounted
## The base of every test file. A method whose name starts with "test_" is a test.

var failures: Array[String] = []
var checks := 0

func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond and failures.size() < 20:
		failures.append(what)

## Deep equality. A whole number is the same whether it is held as an int or a float.
func same(a: Variant, b: Variant, what: String) -> void:
	checks += 1
	var where := differ(a, b, "")
	if where != "" and failures.size() < 20:
		failures.append("%s: %s" % [what, where])

## "" when equal, otherwise where the two first differ.
static func differ(a: Variant, b: Variant, path: String) -> String:
	var ta := typeof(a)
	var tb := typeof(b)
	var num_a := ta == TYPE_INT or ta == TYPE_FLOAT
	var num_b := tb == TYPE_INT or tb == TYPE_FLOAT
	if num_a and num_b:
		# Whole numbers must match exactly. A fraction may differ in its last digits after a trip through a file.
		var exact := ta == TYPE_INT and tb == TYPE_INT
		var close := absf(float(a) - float(b)) <= 1e-9 * maxf(1.0, absf(float(a)))
		return "" if (a == b if exact else close) else "%s: %s is not %s" % [path, a, b]
	if ta == TYPE_ARRAY and tb == TYPE_ARRAY:
		if a.size() != b.size():
			return "%s: %d items, not %d" % [path, a.size(), b.size()]
		for i in a.size():
			var w := differ(a[i], b[i], "%s[%d]" % [path, i])
			if w != "":
				return w
		return ""
	if ta == TYPE_DICTIONARY and tb == TYPE_DICTIONARY:
		for k: Variant in b:
			if not a.has(k):
				return "%s: no key %s" % [path, k]
		for k: Variant in a:
			if not b.has(k):
				return "%s: extra key %s" % [path, k]
			var w := differ(a[k], b[k], "%s.%s" % [path, k])
			if w != "":
				return w
		return ""
	if ta != tb:
		return "%s: %s is not %s" % [path, var_to_str(a).left(120), var_to_str(b).left(120)]
	return "" if a == b else "%s: %s is not %s" % [path, var_to_str(a).left(120), var_to_str(b).left(120)]

## A golden file written by tools/golden.cjs from the JavaScript rules.
func golden(name: String) -> Variant:
	var path := "res://tests/golden/%s.json" % name
	var text := FileAccess.get_file_as_string(path)
	if text == "" and FileAccess.file_exists(path + ".gz"):
		text = FileAccess.get_file_as_bytes(path + ".gz").decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()
	assert(text != "", "no golden file " + name)
	return Core.ints(JSON.parse_string(text))
