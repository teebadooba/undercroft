class_name Shelf
extends Container
## A grid with as many equal columns as fit, each at least `least` rem wide. `fixed` columns, when set, is used instead.

var least := 24.0
var gap := 0.0
var fixed := 0
## When set, no column is wider than this many units, and the columns sit in the middle.
var most := 0.0

func _init(min_rem: float, gap_rem: float = 0.6, columns: int = 0) -> void:
	least = min_rem
	gap = UI.rem(gap_rem)
	fixed = columns
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func put(c: Control) -> Control:
	add_child(c)
	return c

func _kids() -> Array:
	var out := []
	for c: Node in get_children():
		if c is Control and c.visible:
			out.append(c)
	return out

func columns() -> int:
	return fixed if fixed > 0 else maxi(1, int((size.x + gap) / (UI.rem(least) + gap)))

func _arrange(apply: bool) -> float:
	var kids := _kids()
	var n := columns()
	var w := maxf(1.0, (size.x - gap * (n - 1)) / n)
	var left := 0.0
	if most > 0.0 and w > most:
		w = most
		left = (size.x - (w * n + gap * (n - 1))) / 2
	var y := 0.0
	for start in range(0, kids.size(), n):
		var tall := 0.0
		for i in range(start, mini(start + n, kids.size())):
			tall = maxf(tall, kids[i].get_combined_minimum_size().y)
		if apply:
			for i in range(start, mini(start + n, kids.size())):
				fit_child_in_rect(kids[i], Rect2(left + (i - start) * (w + gap), y, w, tall))
		y += tall + gap
	return maxf(0.0, y - gap)

func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		_arrange(true)
		update_minimum_size()

func _get_minimum_size() -> Vector2:
	return Vector2(0, _arrange(false))
