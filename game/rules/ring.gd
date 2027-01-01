class_name Ring
extends RefCounted
## The closing ring that times a hit or a block.

## Seconds until the ring closes.
var seconds: float
## How far off a tap may be, in seconds, and still count as good.
var good: float
var perfect: float

func _init(seconds_to_close: float, width: float) -> void:
	seconds = seconds_to_close
	good = minf(0.17 * width, seconds * 0.6)
	perfect = 0.065 * width

## "perfect", "good" or "miss" for a tap this many seconds after the ring began.
func judge(elapsed: float) -> String:
	var off := absf(elapsed - seconds)
	return "perfect" if off <= perfect else ("good" if off <= good else "miss")

## Past this the moment is gone, tap or no tap.
func end() -> float:
	return seconds + good

## The ring for the hit or the blow that is waiting in a run's fight, or null if a tap cannot change it.
static func waiting(run: Run, slow: bool) -> Ring:
	var ease := 1.5 if slow else 1.0
	var f := run.fight
	var tempo := 0.0
	if f.swing != null:
		# The first hit of a flurry gives time to find the beat.
		tempo = 0.95 if f.swing.left == f.swing.of else 0.65
	elif f.blow != null and not Fight.next_move(Fight.foe(f, f.blow.foe)).heavy:
		var s: float = Core.TEMPO[Fight.next_move(Fight.foe(f, f.blow.foe)).tempo]
		tempo = s if f.blow.left == f.blow.of else maxf(0.6, s * 0.75)
	else:
		return null
	return Ring.new(tempo * run.ring_pace() * ease, run.ring_width() * ease)
