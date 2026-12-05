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

	# Layout 2 defaults (the full layout, clashes and migration: test_controls.gd).
	var first := func(action: StringName, device: int) -> String:
		var events: Array = settings.events_for(action, device)
		return settings.event_to_string(events[0]) if not events.is_empty() else ""
	_check(first.call(&"kick", 0) == "key:%d" % KEY_Q and first.call(&"heavy_attack", 0) == "key:%d" % KEY_F,
		"kick on Q, heavy on F")
	_check(first.call(&"interact", 0) == "key:%d" % KEY_E and first.call(&"dodge", 0) == "key:%d" % KEY_SHIFT,
		"interact on E, step / sprint on Shift")
	_check(first.call(&"lock_on", 0) == "mouse:%d" % MOUSE_BUTTON_MIDDLE and first.call(&"walk", 0) == "key:%d" % KEY_CTRL,
		"lock on the middle button, walk on Ctrl")
	_check(first.call(&"dodge", 1) == "joyb:%d" % JOY_BUTTON_B and first.call(&"kick", 1) == "joyb:%d" % JOY_BUTTON_Y
		and first.call(&"heavy_attack", 1) == "joyb:%d" % JOY_BUTTON_RIGHT_SHOULDER, "pad: B step, Y kick, RB heavy")
	_check(settings.events_for(&"sprint", 0).is_empty() and settings.events_for(&"grab", 0).is_empty(),
		"sprint and grab ride on other inputs by default")
	_check(_input_setup().LAYOUT == 2, "layout version 2")

	# Graphics presets: each sets every graphics option; a hand-moved option
	# reads as Custom until it matches a preset again.
	settings.apply_preset("low")
	_check(settings.graphics_preset == 0 and settings.vegetation_quality == 0 and not settings.ssao and settings.render_scale < 0.9, "Low preset applies")
	_check(settings.quality_level(&"aura") == 0 and settings.quality_level(&"effects") == 0, "quality_level reads the options")
	settings.apply_preset(2)
	_check(settings.graphics_preset == 2 and settings.msaa == 1 and settings.ssao and settings.render_scale == 1.0, "High preset applies")
	settings.set_graphics_option("aura_quality", 1)
	_check(settings.graphics_preset == 4, "moving one option makes it Custom")
	settings.set_graphics_option("aura_quality", 2)
	_check(settings.graphics_preset == 2, "and back to High when it matches again")
	for i in settings.GRAPHICS_PRESETS.size():
		var keys: Array = settings.GRAPHICS_PRESETS[i].keys()
		keys.sort()
		var expected: Array = settings.GRAPHICS_KEYS.duplicate()
		expected.sort()
		_check(keys == expected, "%s sets every graphics option" % settings.GRAPHICS_PRESET_NAMES[i])
	_check(GraphicsQuality.aura_shell_slot(1, 4, 2) > 0.3 and GraphicsQuality.aura_shell_slot(2, 4, 0) < 0.0 and GraphicsQuality.aura_shell_slot(3, 4, 0) == 1.0, "aura detail picks the shell layers")
	_check(GraphicsQuality.aura_shell_slot(1, 4, 1) == 0.5 and GraphicsQuality.aura_shell_slot(2, 4, 1) < 0.0, "Medium keeps one middle layer")

	# The pause menu waits for its first open to build its pages (~110 ms
	# headless), and then behaves as before.
	var menu: CanvasLayer = root.get_node("SettingsMenu")
	_check(not menu.is_built() and not menu.visible and not menu.is_open(), "the pause menu isn't built at startup")
	settings.changed.emit()
	settings.bindings_changed.emit()
	_check(not menu.is_built(), "a settings change doesn't build it either")
	menu.open()
	_check(menu.is_built() and menu.is_open() and menu.visible and paused, "opening builds it, shows it and pauses")
	print("  (menu build: %.1f ms)" % (menu.build_usec / 1000.0))
	_check(menu._page == 0 and menu._overview != null and menu._net_panel != null, "it opens on Layout with every page made")
	_check(menu._pages.size() == menu.PAGES.size(), "one page per nav entry")
	menu._show_page(menu.PAGES.find("Controls"))
	_check(menu._controls_list.get_child_count() > 0, "the Controls page lists the bindings")
	menu.close()
	_check(not menu.is_open() and not paused, "closing unpauses")
	var root_before: Control = menu._root
	menu.open()
	_check(menu._root == root_before, "a second open reuses what was built")
	menu.close()
	for i in 12:
		await process_frame
	_check(not menu.visible, "and it fades out hidden")
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _input_setup() -> GDScript:
	return load("res://scripts/core/input_setup.gd")


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
