extends Node
## Autoload "Progress": the player character's NenProgress, kept across
## sessions in user://progress.cfg.
##
## `data` is replaced (never mutated into another mode) when a new
## apprenticeship or free training starts; listen to `replaced` to re-read it.
## Scripted test runs always get a fresh sandbox and never save.
##
## Saving: at once when a technique is learned or the nodes open, otherwise
## every AUTOSAVE_SECONDS while training has changed something, and on quit.

signal replaced(data: NenProgress)

const PATH := "user://progress.cfg"
const AUTOSAVE_SECONDS := 20.0

var data: NenProgress = NenProgress.new()
var autotest := false
var _dirty := false
var _since_save := 0.0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--autotest="):
			autotest = true
	if not autotest:
		load_progress()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_watch(data)


## True if a story save exists (to offer "Continue").
func has_apprenticeship() -> bool:
	return not data.sandbox


## Starts over as an unawakened apprentice.
func start_apprenticeship() -> void:
	_replace(NenProgress.apprentice())


## Everything unlocked at base stats: the free sandbox.
func start_free_training() -> void:
	_replace(NenProgress.new())


func save_progress() -> void:
	_dirty = false
	_since_save = 0.0
	if autotest:
		return
	var file := ConfigFile.new()
	file.set_value("progress", "data", data.to_dict())
	file.save(PATH)


func load_progress() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		data = NenProgress.from_dict(file.get_value("progress", "data", {}))


func _replace(progress: NenProgress) -> void:
	data = progress
	_watch(data)
	save_progress()
	replaced.emit(data)


func _watch(progress: NenProgress) -> void:
	progress.technique_unlocked.connect(func(_t: int) -> void: if progress == data: save_progress())
	progress.awakened_changed.connect(func(_a: bool) -> void: if progress == data: save_progress())
	progress.quality_grew.connect(func(_q: int, _v: float) -> void: _dirty = true)
	progress.proficiency_changed.connect(func(_t: int, _v: float) -> void: _dirty = true)


func _process(delta: float) -> void:
	_since_save += delta
	if _dirty and _since_save >= AUTOSAVE_SECONDS:
		save_progress()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_progress()
