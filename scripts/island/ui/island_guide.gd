class_name IslandGuide
extends RefCounted
## What the player has learned of where each slip is found: the register
## page shows a missing slip's "found" line only once it is in the guide.
## A line is learned by perceiving the slip in the world (Gyo on a hidden
## one, En on a buried one, standing at its seal, stall, board or stone) or
## from the rumours on a notice board (reading one adds a few lines).
##
## Kept per island in user://islands/<island_id>.guide.cfg beside the
## island's own save, so a resumed island remembers; a fresh island starts
## with an empty guide. Static: sources and the HUD share it.

const DIR := "user://islands/"

static var _seen := {}
static var _island_id := ""
## Bumped on every change, so the HUD can redraw only when needed.
static var revision := 0


static func _sync() -> void:
	var id := _current_island()
	if id == _island_id:
		return
	_island_id = id
	_seen.clear()
	if id.is_empty():
		return
	var file := ConfigFile.new()
	if file.load(DIR + id + ".guide.cfg") == OK and file.has_section("seen"):
		for key: String in file.get_section_keys("seen"):
			_seen[StringName(key)] = true
	revision += 1


static func is_seen(id: StringName) -> bool:
	_sync()
	return _seen.has(id)


## Notes `id`'s found line (no-op if known). Saved at once: it's tiny.
static func mark(id: StringName) -> void:
	if id == &"":
		return
	_sync()
	if _seen.has(id):
		return
	_seen[id] = true
	revision += 1
	_save()


## A notice board's rumours: up to `count` register lines not yet known.
static func hear_rumours(count: int) -> Array[StringName]:
	_sync()
	var out: Array[StringName] = []
	for id in SlipCatalog.register():
		if out.size() >= count:
			break
		if not _seen.has(id):
			out.append(id)
	for id in out:
		_seen[id] = true
	if not out.is_empty():
		revision += 1
		_save()
	return out


## Forgets everything (tests, a fresh island).
static func reset() -> void:
	_seen.clear()
	revision += 1


static func _save() -> void:
	if _island_id.is_empty() or Engine.get_main_loop() == null:
		return
	var settings := (Engine.get_main_loop() as SceneTree).root.get_node_or_null(^"Settings")
	if settings and settings.get(&"autotest"):
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	var file := ConfigFile.new()
	for id: StringName in _seen:
		file.set_value("seen", String(id), true)
	file.save(DIR + _island_id + ".guide.cfg")


static func _current_island() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var island := tree.root.get_node_or_null(^"Island") if tree else null
	var state: Variant = island.get(&"state") if island else null
	return str(state.island_id) if state else ""
