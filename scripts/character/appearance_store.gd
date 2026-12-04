class_name AppearanceStore
extends RefCounted
## The player's own look, kept in user://appearance.cfg (apart from the Nen
## progress, so starting over keeps your face). One shared hub:
##   AppearanceStore.current()          the look in use (a copy is safe to edit)
##   AppearanceStore.commit(look)       use and save it; emits `changed`
##   AppearanceStore.has_saved()        false until the player has made one
##   AppearanceStore.hub().changed      (look: Appearance)
## Scripted test runs (--autotest) never read or write the file and start from
## the default look.

signal changed(look: Appearance)

const PATH := "user://appearance.cfg"

static var _hub: AppearanceStore

var look: Appearance
var saved := false
var autotest := false


static func hub() -> AppearanceStore:
	if _hub == null:
		_hub = AppearanceStore.new()
		_hub._load()
	return _hub


static func current() -> Appearance:
	return hub().look


static func has_saved() -> bool:
	return hub().saved


## Makes `next` the player's look, saves it and tells everyone.
static func commit(next: Appearance) -> void:
	var h := hub()
	h.look = next.duplicate()
	h.saved = true
	h._save()
	h.changed.emit(h.look)


func _load() -> void:
	look = Appearance.new()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--autotest="):
			autotest = true
	if autotest:
		return
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		look = Appearance.from_dict(file.get_value("appearance", "look", {}))
		saved = true


func _save() -> void:
	if autotest:
		return
	var file := ConfigFile.new()
	file.set_value("appearance", "look", look.to_dict())
	file.save(PATH)
