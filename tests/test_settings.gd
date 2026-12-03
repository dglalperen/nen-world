extends SceneTree
## Unit tests for Settings bindings (rebinding, conflicts, save format). Run headless:
##   godot --headless --path . --script res://tests/test_settings.gd
## Uses the autoloaded InputSetup defaults; never touches the saved file.

var _failures := 0
var _checks := 0


func _initialize() -> void:
	await process_frame
	var settings: Node = root.get_node("Settings")
	settings.autotest = true

	for text in ["key:%d" % KEY_W, "mouse:%d" % MOUSE_BUTTON_RIGHT, "joyb:%d" % JOY_BUTTON_A, "joya:%d:-1" % JOY_AXIS_LEFT_Y]:
		_check(settings.event_to_string(settings.string_to_event(text)) == text, "round-trips " + text)

	_check(settings.is_default(&"jump"), "jump starts at its default")
	var g := InputEventKey.new()
	g.physical_keycode = KEY_G
	var displaced: Array = settings.bind(&"jump", 0, g)
	_check(displaced.has(&"gyo"), "binding G to jump reports it was taken from Gyo")
	_check(settings.events_for(&"gyo", 0).is_empty(), "Gyo lost its keyboard binding")
	_check(settings.event_to_string(settings.events_for(&"jump", 0)[0]) == "key:%d" % KEY_G, "jump's first slot is now G")
	_check(settings.event_to_string(settings.events_for(&"jump", 1)[0]) == "joyb:%d" % JOY_BUTTON_A, "jump keeps its controller button")
	_check(not settings.is_default(&"jump"), "jump is marked as changed")

	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_XBUTTON1
	settings.bind(&"jump", 1, mouse)
	_check(settings.events_for(&"jump", 0).size() == 2, "second keyboard/mouse slot fills")
	settings.unbind(&"jump", 0, 1)
	_check(settings.events_for(&"jump", 0).size() == 1, "unbind clears a slot")

	settings.reset_all_bindings()
	_check(settings.is_default(&"jump") and settings.is_default(&"gyo"), "reset restores every default")
	_check(settings.event_label(g) != "" and settings.event_label(mouse) == "Mouse 4", "labels read naturally")
	settings.glyphs = 1
	var cross := InputEventJoypadButton.new()
	cross.button_index = JOY_BUTTON_A
	_check(settings.event_label(cross) == "Cross", "PlayStation names")
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
