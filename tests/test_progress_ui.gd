extends SceneTree
## ProgressUi's growth slips for Hatsu move mastery: NenProgress.move_milestone
## reaches ProgressToast as one 発 slip per move (name, grade, the bar filled
## to the move's mastery with every milestone ticked), refreshes rather than
## stacks (NenController's own note shares the key), and a rebound UI stops
## listening to the progress it left. Run headless:
##   godot --headless --path . --script res://tests/test_progress_ui.gd
## Exits with code 1 if any check fails.

var _failures := 0
var _checks := 0
## ProgressUi names Player and NenController, whose scripts name autoloads:
## loaded once they exist (a `-s` script compiles before them).
var UiScript: GDScript


func _initialize() -> void:
	await process_frame
	root.get_node("Settings").autotest = true
	root.get_node("Progress").autotest = true
	UiScript = load("res://scripts/ui/progress_ui.gd")
	_test_move_note()
	await _test_milestone_shows_a_slip()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _apprentice_with(moves: Array) -> NenProgress:
	var progress := NenProgress.apprentice()
	progress.awaken(NenProgress.Awakening.SLOW)
	progress.hatsu_design = HatsuDesign.composed("Test", moves).to_dict()
	return progress


func _test_move_note() -> void:
	var shot := HatsuParts.make_move("Pebble", &"shot", [&"impact"])
	var progress := _apprentice_with([shot])
	var key := NenProgress.move_key(shot)
	progress.set_move_mastery(shot, 0.52)
	var note: Dictionary = UiScript.move_note([shot], key, 1, progress)
	_check(note.get("key") == UiScript.MOVE_KEY_PREFIX + key, "the slip is keyed by the move (shared with NenController's note)")
	_check(note.get("kanji") == "発", "a move's slip is stamped 発")
	_check(String(note.get("title", "")).begins_with("Pebble"), "it names the move (%s)" % note.get("title"))
	_check(note.get("detail") == "adept", "its detail is the grade reached")
	_check(is_equal_approx(float(note.get("level", 0.0)), 0.52), "its bar fills to the move's mastery")
	_check((note.get("ticks", []) as Array).size() == HatsuParts.MASTERY_MILESTONES.size(), "every milestone is ticked on the bar")
	_check(String(UiScript.move_note([shot], key, 2, progress).title).length() <= UiScript.MOVE_TITLE_MAX,
		"a title too long for the slip falls back to the name")
	_check(UiScript.move_note([shot], "no|such|move|", 1, progress).is_empty(), "a key outside the design shows nothing")
	_check(UiScript.move_note([shot], key, 9, progress).is_empty(), "an unknown milestone shows nothing")


func _test_milestone_shows_a_slip() -> void:
	var ui: CanvasLayer = UiScript.new()
	root.add_child(ui)
	await process_frame
	var shot := HatsuParts.make_move("Pebble", &"shot", [&"impact"])
	var progress := _apprentice_with([shot])
	ui.call(&"_bind", progress)
	var toast: Control = ui.toast
	var milestones: Array = []
	progress.move_milestone.connect(func(_k: String, m: int) -> void: milestones.append(m))
	progress.train_move(shot, 0.9, 60.0)
	var key: String = UiScript.MOVE_KEY_PREFIX + NenProgress.move_key(shot)
	var shown: Dictionary = toast.find_slip(key)
	_check(not milestones.is_empty(), "hard use crosses a mastery milestone (%s)" % str(milestones))
	_check(not shown.is_empty(), "crossing it puts up the move's slip")
	_check(toast.active_count() == 1, "one slip, however many milestones were crossed (%d)" % toast.active_count())
	_check(shown.get("detail") == HatsuParts.MASTERY_GRADES[milestones.back()] if not milestones.is_empty() else false,
		"the slip shows the grade just reached (%s)" % shown.get("detail"))
	_check(is_equal_approx(float(shown.get("level", 0.0)), progress.move_mastery(shot)), "its bar is the move's mastery now")

	# NenController notes the same milestone first (it connects earlier):
	# the two land on one slip, and ProgressUi's words stand.
	progress.set_move_mastery(shot, 0.7)
	toast.notify(key, "発", "older words", "adept", 0.7)
	progress.train_move(shot, 1.0, 120.0)
	_check(toast.active_count() == 1, "NenController's note and ProgressUi's share one slip")
	_check(String(toast.find_slip(key).get("title", "")).begins_with("Pebble"), "ProgressUi's title stands on the shared slip")

	# Rebound to a fresh progress: the old one no longer reaches the toasts.
	var other := _apprentice_with([shot])
	ui.call(&"_bind", other)
	var before: int = toast.active_count()
	var moved := HatsuParts.make_move("Second", &"shot", [&"heal"])
	progress.hatsu_design = HatsuDesign.composed("Test", [shot, moved]).to_dict()
	progress.train_move(moved, 1.0, 120.0)
	_check(toast.active_count() == before, "a progress the UI left shows nothing")
	_check(toast.find_slip(UiScript.MOVE_KEY_PREFIX + NenProgress.move_key(moved)).is_empty(), "…not even its new moves")
	other.hatsu_design = HatsuDesign.composed("Test", [shot, moved]).to_dict()
	other.train_move(moved, 1.0, 120.0)
	_check(not toast.find_slip(UiScript.MOVE_KEY_PREFIX + NenProgress.move_key(moved)).is_empty(), "the progress it follows does")
	ui.queue_free()
	await process_frame


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
