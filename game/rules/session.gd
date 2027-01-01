class_name Session
extends RefCounted
## Everything between a key press and the rules: which page is showing, the run, the Guild's books and the save files.
## It knows nothing about what is on the screen.

const SETTINGS := {"timing": true, "slow": false, "seenHelp": false}
const GAME := "undercroft-roguelite"

var store: Store
## "guild", or the run's stage: "map", "fight", "check", "reward", "over".
var page := "guild"
var run: Run = null
## What the Guild paid for the run that just ended: { embers, feats, newDepth }, or null.
var payout: Variant = null
## Something the player should be told once, or null.
var notice: Variant = null
var settings: Dictionary = {}
var profile: Profile

func _init(files: Store) -> void:
	store = files
	open()

## Reads everything from the save files.
func open() -> void:
	page = "guild"
	run = null
	payout = null
	notice = null
	settings = SETTINGS.duplicate()
	var kept: Variant = store.read("settings").value
	if typeof(kept) == TYPE_DICTIONARY:
		for k: String in SETTINGS:
			if typeof(kept.get(k)) == TYPE_BOOL:
				settings[k] = kept[k]
		# The screens keep these two here as well. They are left out until the player sets them, as in the browser version.
		if typeof(kept.get("sound")) == TYPE_BOOL:
			settings.sound = kept.sound
		if typeof(kept.get("volume")) in [TYPE_INT, TYPE_FLOAT] and kept.volume >= 0 and kept.volume <= 1:
			settings.volume = float(kept.volume)
	var books := store.read("guild")
	var saved := store.read("run")
	profile = Profile.read(books.value) if books.value != null else Profile.new()
	if profile == null:
		store.set_aside("guild")
		books.damaged = true
		profile = Profile.new()
	var found: Run = Run.read(saved.value) if saved.value != null else null
	if found != null:
		if found.stage == "over":
			close(found)
		else:
			run = found
	elif saved.value != null or saved.damaged:
		if saved.value != null:
			store.set_aside("run")
		notice = "Your saved run could not be opened, so it was put away. What you have bought is safe."
	if books.damaged:
		notice = "The Guild's books could not be read, so they were put away and new ones begun."

func is_underway() -> bool:
	return run != null and run.stage != "over"

## Changes settings and saves them.
func adjust(changes: Dictionary) -> void:
	settings.merge(changes, true)
	store.save(settings, "settings")

# Runs

## Starts a run. With no seed, picks one.
func begin(seed_value: int = -1) -> void:
	run = Run.new(profile, seed_value if seed_value >= 0 else 1 + randi() % 2147483647)
	payout = null
	notice = null
	store.save(run.to_dict(), "run")
	turn_page()

## Does one thing in the run and saves it: `change` is called with the run. The map and the fight play it back before calling `turn_page`.
func act(change: Callable) -> void:
	if not is_underway():
		return
	var next := run.clone()
	change.call(next)
	run = next
	if next.stage == "over":
		close(next)
	else:
		store.save(next.to_dict(), "run")
	if page != "map" and page != "fight":
		turn_page()

func take_moments() -> Array:
	return Fight.take_moments(run) if run != null else []

## Shows the page the run is on now.
func turn_page() -> void:
	page = run.stage if run != null else "guild"

## Back to the Guild. A run that is not over stays where it is.
func leave() -> void:
	if run != null and run.stage == "over":
		run = null
	page = "guild"

## Pays out a finished run, once, and takes its file away.
func close(ended: Run) -> void:
	if profile.closed != ended.id:
		payout = profile.close(ended.to_dict())
		store.save(profile.to_dict(), "guild")
	store.remove("run")

# The Guild

## Changes the Guild's books and saves them: `edit` is called with the profile.
func change(edit: Callable) -> void:
	edit.call(profile)
	store.save(profile.to_dict(), "guild")

func buy(u: Dictionary) -> void:
	change(func(p: Profile) -> void: p.buy(u))

func pick_kit(kit: String) -> void:
	change(func(p: Profile) -> void:
		if p.has(kit):
			p.kit = kit)

func pick_depth(depth: int) -> void:
	change(func(p: Profile) -> void: p.depth = mini(maxi(0, depth), p.deepest))

func erase_everything() -> void:
	profile = Profile.new()
	run = null
	payout = null
	page = "guild"
	store.remove("run")
	store.remove("guild")

# Export and import

## Everything as one piece of text, the same as the browser version's save file.
func export_text() -> String:
	return Core.to_json({"game": GAME, "version": 1, "guild": profile.to_dict(), "run": run.to_dict() if is_underway() else null, "settings": settings})

## Replaces everything with an exported file, from this version or the browser one. Returns false, changing nothing, if the text is not one.
func import_text(content: String) -> bool:
	var o: Variant = Core.from_json(content)
	if typeof(o) != TYPE_DICTIONARY or typeof(o.get("game")) != TYPE_STRING or o.game != GAME or typeof(o.get("version")) != TYPE_INT or o.version != 1:
		return false
	if typeof(o.get("guild")) != TYPE_DICTIONARY or Profile.read(o.guild) == null:
		return false
	var carried: Variant = o.get("run")
	if carried != null and Run.read(carried) == null:
		return false
	store.save(o.guild, "guild")
	if carried != null:
		store.save(carried, "run")
	else:
		store.remove("run")
	var theirs: Variant = o.get("settings")
	var next := settings.duplicate()
	next.timing = not (typeof(theirs) == TYPE_DICTIONARY and typeof(theirs.get("timing")) == TYPE_BOOL and theirs.timing == false)
	next.slow = typeof(theirs) == TYPE_DICTIONARY and typeof(theirs.get("slow")) == TYPE_BOOL and theirs.slow == true
	store.save(next, "settings")
	open()
	return true
