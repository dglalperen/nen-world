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
##
## It reads and writes the session's own save folder (Island.save_dir), and
## in autotest mode (Settings.autotest) never touches the player's real
## user://islands/, the same rule IslandSession keeps (its _store_ok): a
## test run once read the player's guide for an island id it happened to
## share.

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
	if not _store_ok():
		revision += 1
		return
	var file := ConfigFile.new()
	if file.load(_folder() + id + ".guide.cfg") == OK and file.has_section("seen"):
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
	if _island_id.is_empty() or not _store_ok():
		return
	var folder := _folder()
	DirAccess.make_dir_recursive_absolute(folder)
	var file := ConfigFile.new()
	for id: StringName in _seen:
		file.set_value("seen", String(id), true)
	file.save(folder + _island_id + ".guide.cfg")


static func _session() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"Island") if tree else null


## The session's save folder (trailing slash), DIR without one.
static func _folder() -> String:
	var island := _session()
	if island and island.has_method(&"_dir"):
		return str(island.call(&"_dir"))
	return DIR


## False when files are off limits: autotest on the real folder (the
## session's own rule), or no tree at all.
static func _store_ok() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return false
	var island := _session()
	if island and island.has_method(&"_store_ok"):
		return bool(island.call(&"_store_ok"))
	var settings := tree.root.get_node_or_null(^"Settings")
	return not (settings and bool(settings.get(&"autotest")))


static func _current_island() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var island := tree.root.get_node_or_null(^"Island") if tree else null
	var state: Variant = island.get(&"state") if island else null
	return str(state.island_id) if state else ""
