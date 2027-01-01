class_name Sfx
extends Node
## Sound effects. The files in res://sound were recorded from the browser version's own sound code.

const NAMES := ["step", "door", "hit", "perfect", "block", "miss", "hurt", "down", "break", "burn", "ward", "heal", "coin", "descend", "dice", "menu", "death", "victory"]
## The recordings are as quiet as the browser played them at half volume. This brings them up to a usual level.
const BOOST_DB := 9.0

var on := false
var volume := 0.5
var played := 0
var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0

func _ready() -> void:
	for n: String in NAMES:
		var path := "res://sound/%s.wav" % n
		if ResourceLoader.exists(path):
			_streams[n] = load(path)
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)

func setup(is_on: bool, loud: float) -> void:
	on = is_on
	volume = clampf(loud, 0.0, 1.0)

func play(sound: String) -> bool:
	if not on or not _streams.has(sound) or volume <= 0.0:
		return false
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[sound]
	p.volume_db = linear_to_db(volume / 0.5) + BOOST_DB
	p.pitch_scale = randf_range(0.9, 1.25) if sound == "step" else 1.0
	p.play()
	played += 1
	return true
