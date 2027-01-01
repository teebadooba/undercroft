class_name Column
extends Container
## Holds one child, centred, no wider than `most`. Its height follows the child.

var most := 0.0
## Space left empty at the sides, top and bottom.
var pad := Vector4.ZERO  # left, top, right, bottom

func _init(max_rem: float, pad_left: float = 1.0, pad_top: float = 0.7, pad_bottom: float = 3.2) -> void:
	most = UI.rem(max_rem)
	pad = Vector4(UI.rem(pad_left), UI.rem(pad_top), UI.rem(pad_left), UI.rem(pad_bottom))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL

func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		for c: Node in get_children():
			if c is Control and c.visible:
				var w := minf(size.x - pad.x - pad.z, most)
				fit_child_in_rect(c, Rect2((size.x - w) / 2, pad.y, w, maxf(size.y - pad.y - pad.w, c.get_combined_minimum_size().y)))

func _get_minimum_size() -> Vector2:
	var h := 0.0
	for c: Node in get_children():
		if c is Control and c.visible:
			h = maxf(h, c.get_combined_minimum_size().y)
	return Vector2(0, h + pad.y + pad.w)
