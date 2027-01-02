class_name After
extends Node
## Calls something a few frames from now, unless its parent is thrown away first.

var left := 1
var then: Callable

static func frames(parent: Node, n: int, what: Callable) -> void:
	var a := After.new()
	a.left = n
	a.then = what
	parent.add_child(a)

func _process(_dt: float) -> void:
	left -= 1
	if left <= 0:
		set_process(false)
		then.call()
		queue_free()
