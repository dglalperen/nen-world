extends SceneTree
## The control layout (InputSetup layout 2), its hints, the migration of old
## settings files, and the step key's tap / hold. Run headless:
##   godot --headless --path . --script res://tests/test_controls.gd
## Never touches the saved settings file (Settings.autotest).

var _failures := 0
var _checks := 0
var settings: Node


func _initialize() -> void:
	await process_frame
	settings = root.get_node("Settings")
	settings.autotest = true
	var KB: int = settings.Device.KEYBOARD_MOUSE
	var PAD: int = settings.Device.CONTROLLER

	# --- Defaults ---------------------------------------------------------------
	settings.reset_all_bindings()
	var expect_kb := {
		"attack": "mouse:%d" % MOUSE_BUTTON_LEFT, "guard": "mouse:%d" % MOUSE_BUTTON_RIGHT,
		"lock_on": "mouse:%d" % MOUSE_BUTTON_MIDDLE, "kick": "key:%d" % KEY_Q, "heavy_attack": "key:%d" % KEY_F,
		"jump": "key:%d" % KEY_SPACE, "dodge": "key:%d" % KEY_SHIFT, "walk": "key:%d" % KEY_CTRL,
		"interact": "key:%d" % KEY_E, "ren": "key:%d" % KEY_R, "ko": "key:%d" % KEY_X, "zetsu": "key:%d" % KEY_C,
		"ten_toggle": "key:%d" % KEY_T, "gyo": "key:%d" % KEY_G, "en": "key:%d" % KEY_B, "hatsu": "key:%d" % KEY_V,
		"journal": "key:%d" % KEY_TAB, "menu": "key:%d" % KEY_ESCAPE, "hints_toggle": "key:%d" % KEY_F1,
		"nen_type_cycle": "key:%d" % KEY_F2, "throw": "key:%d" % KEY_K, "hatsu_select_1": "key:%d" % KEY_1,
	}
	for action: String in expect_kb:
		_check(_first(action, KB) == expect_kb[action], "keyboard: %s on %s (got %s)" % [action, expect_kb[action], _first(action, KB)])
	_check(_has(&"walk", "key:%d" % KEY_ALT), "Alt still walks")
	_check(_has(&"heavy_attack", "mouse:%d" % MOUSE_BUTTON_XBUTTON1) and _has(&"kick", "mouse:%d" % MOUSE_BUTTON_XBUTTON2),
		"Mouse 4 heavy, Mouse 5 kick")
	_check(_has(&"ryu_bias_up", "mouse:%d" % MOUSE_BUTTON_WHEEL_UP), "the wheel still shifts Ryu (with guard)")
	var expect_pad := {
		"jump": "joyb:%d" % JOY_BUTTON_A, "dodge": "joyb:%d" % JOY_BUTTON_B, "attack": "joyb:%d" % JOY_BUTTON_X,
		"kick": "joyb:%d" % JOY_BUTTON_Y, "heavy_attack": "joyb:%d" % JOY_BUTTON_RIGHT_SHOULDER,
		"ko": "joyb:%d" % JOY_BUTTON_LEFT_SHOULDER, "guard": "joya:%d:1" % JOY_AXIS_TRIGGER_LEFT,
		"ren": "joya:%d:1" % JOY_AXIS_TRIGGER_RIGHT, "gyo": "joyb:%d" % JOY_BUTTON_DPAD_UP,
		"en": "joyb:%d" % JOY_BUTTON_DPAD_DOWN, "hatsu": "joyb:%d" % JOY_BUTTON_DPAD_LEFT,
		"interact": "joyb:%d" % JOY_BUTTON_DPAD_RIGHT, "ten_toggle": "joyb:%d" % JOY_BUTTON_LEFT_STICK,
		"lock_on": "joyb:%d" % JOY_BUTTON_RIGHT_STICK, "journal": "joyb:%d" % JOY_BUTTON_BACK,
		"menu": "joyb:%d" % JOY_BUTTON_START,
	}
	for action: String in expect_pad:
		_check(_first(action, PAD) == expect_pad[action], "controller: %s on %s (got %s)" % [action, expect_pad[action], _first(action, PAD)])
	for action: StringName in [&"sprint", &"grab", &"ken", &"in", &"shu"]:
		_check(InputMap.has_action(action) and InputMap.action_get_events(action).is_empty(),
			"%s exists, rebindable, with no default input" % action)
		_check(settings.bindable_actions().has(action), "%s is listed for rebinding" % action)
	_check(settings.events_for(&"zetsu", PAD).is_empty(), "Zetsu has no pad button (interact held)")

	# --- No input does two things ---------------------------------------------
	var clashes := _clashes()
	_check(clashes.is_empty(), "no two actions share an input%s" % ("" if clashes.is_empty() else ": " + str(clashes)))
	var combat := [&"attack", &"guard", &"kick", &"heavy_attack", &"dodge", &"jump", &"lock_on", &"ren", &"ko", &"zetsu",
		&"ten_toggle", &"gyo", &"en", &"hatsu", &"interact", &"walk"]
	var right_side := [KEY_N, KEY_J, KEY_L, KEY_K, KEY_H, KEY_Y, KEY_U, KEY_I, KEY_O, KEY_P, KEY_M]
	var stray := []
	for action: StringName in combat:
		for event: InputEvent in settings.events_for(action, KB):
			if event is InputEventKey and right_side.has((event as InputEventKey).physical_keycode):
				stray.append(action)
	_check(stray.is_empty(), "every combat and Nen key sits under the left hand %s" % str(stray))

	# --- Hints ------------------------------------------------------------------
	settings.active_device = KB
	_check(settings.hint(&"sprint") == "Shift", "sprint hints the step key (Shift) [%s]" % settings.hint(&"sprint"))
	_check(settings.hint(&"ken") == "RMB+R", "Ken hints guard + Ren [%s]" % settings.hint(&"ken"))
	_check(settings.hint(&"in") == "RMB+C" and settings.hint(&"shu") == "RMB+T", "In and Shu hint their combos [%s, %s]" % [settings.hint(&"in"), settings.hint(&"shu")])
	_check(settings.hint(&"grab") == "LMB+Q", "grab hints strike + kick [%s]" % settings.hint(&"grab"))
	_check(settings.hint(&"throw") == "K", "throw keeps its own key")
	_check(settings.hint(&"attack") == "LMB" and settings.event_label(settings.events_for(&"attack", KB)[0]) == "Left Click",
		"hints use short mouse names, the menu the long ones")
	settings.active_device = PAD
	settings.glyphs = 0
	_check(settings.hint(&"sprint") == "B", "pad: sprint is B held [%s]" % settings.hint(&"sprint"))
	_check(settings.hint(&"zetsu") == "hold D-pad →", "pad: Zetsu is interact held [%s]" % settings.hint(&"zetsu"))
	_check(settings.hint(&"in") == "LT+D-pad →", "pad: In is guard + d-pad right [%s]" % settings.hint(&"in"))
	_check(settings.hint(&"ken") == "LT+RT" and settings.hint(&"shu") == "LT+LS", "pad: Ken LT+RT, Shu LT+L3 [%s, %s]" % [settings.hint(&"ken"), settings.hint(&"shu")])
	_check(settings.hint(&"grab") == "X+Y" and settings.hint(&"throw") == "LT+X", "pad: grab X+Y, throw LT+X")
	settings.active_device = KB

	# --- Direct Hatsu casting -----------------------------------------------------
	# Keys 1-3 cast a composed Hatsu's moves; on a pad, hatsu held + the
	# strike / kick / step buttons (no new actions, so nothing can clash).
	var bar = load("res://scripts/ui/hatsu_bar.gd")
	_check(bar.cast_hint(0, KB) == "1" and bar.cast_hint(1, KB) == "2" and bar.cast_hint(2, KB) == "3",
		"keyboard: 1 / 2 / 3 cast moves 1-3")
	_check(bar.cast_hint(0, PAD) == "D-pad ←+X" and bar.cast_hint(1, PAD) == "D-pad ←+Y" and bar.cast_hint(2, PAD) == "D-pad ←+B",
		"pad: d-pad left held + X / Y / B cast moves 1-3 [%s, %s, %s]" % [bar.cast_hint(0, PAD), bar.cast_hint(1, PAD), bar.cast_hint(2, PAD)])
	var nc = load("res://scripts/nen/nen_controller.gd")
	_check(nc.PAD_CAST_ACTIONS == [&"attack", &"kick", &"dodge"], "the pad chord rides on strike, kick and step")
	var overview = load("res://scripts/ui/controls_overview.gd")
	_check(overview.NAMES["hatsu_select_1"] == "Hatsu 1" and overview.NAMES["hatsu_select_4"] == "Type 4",
		"the Layout page names 1-3 as Hatsu moves, 4-6 as types")

	# --- Migration --------------------------------------------------------------
	# 1. A layout-1 file: jump rebound to G (Gyo lost G then), the rest default.
	settings.reset_all_bindings()
	var f1 := ConfigFile.new()
	f1.set_value("bindings", "jump", PackedStringArray(["key:%d" % KEY_G, "joyb:%d" % JOY_BUTTON_A]))
	f1.set_value("bindings", "gyo", PackedStringArray(["joyb:%d" % JOY_BUTTON_DPAD_UP]))
	_check(settings.apply_saved_bindings(f1), "a file with no layout version migrates")
	_check(_first("jump", KB) == "key:%d" % KEY_G, "the player's own rebind (jump on G) is kept")
	_check(_first("jump", PAD) == "joyb:%d" % JOY_BUTTON_A, "jump's untouched pad button stays")
	_check(settings.events_for(&"gyo", KB).is_empty(), "G stays the player's jump (Gyo doesn't take it back)")
	_check(_first("kick", KB) == "key:%d" % KEY_Q and _first("dodge", KB) == "key:%d" % KEY_SHIFT,
		"actions not in the file get the new defaults")
	_check(_clashes().is_empty(), "migrated layout has no clashes")

	# 2. Old defaults written out verbatim (an older build saved everything).
	settings.reset_all_bindings()
	var f2 := ConfigFile.new()
	f2.set_value("bindings", "kick", PackedStringArray(["key:%d" % KEY_Z, "joyb:%d" % JOY_BUTTON_RIGHT_SHOULDER]))
	f2.set_value("bindings", "interact", PackedStringArray(["key:%d" % KEY_X, "joyb:%d" % JOY_BUTTON_DPAD_RIGHT]))
	f2.set_value("bindings", "dodge", PackedStringArray(["key:%d" % KEY_CTRL]))
	f2.set_value("bindings", "lock_on", PackedStringArray(["key:%d" % KEY_L, "mouse:%d" % MOUSE_BUTTON_XBUTTON2, "joyb:%d" % JOY_BUTTON_RIGHT_STICK]))
	settings.apply_saved_bindings(f2)
	for action: StringName in [&"kick", &"interact", &"dodge", &"lock_on"]:
		_check(settings.is_default(action), "%s saved at the old default moves to the new default" % action)

	# 3. A pad rebind: Zetsu moved to Y (Ten lost Y). Y is the new kick.
	settings.reset_all_bindings()
	var f3 := ConfigFile.new()
	f3.set_value("bindings", "zetsu", PackedStringArray(["key:%d" % KEY_C, "joyb:%d" % JOY_BUTTON_Y]))
	f3.set_value("bindings", "ten_toggle", PackedStringArray(["key:%d" % KEY_T]))
	settings.apply_saved_bindings(f3)
	_check(_first("zetsu", PAD) == "joyb:%d" % JOY_BUTTON_Y, "the pad rebind (Zetsu on Y) is kept")
	_check(_first("zetsu", KB) == "key:%d" % KEY_C, "its untouched key stays")
	_check(settings.events_for(&"kick", PAD).is_empty(), "the rebind wins over the new default on Y (kick loses it)")
	_check(_first("ten_toggle", PAD) == "joyb:%d" % JOY_BUTTON_LEFT_STICK, "Ten, displaced back then, gets its new default L3")
	_check(_clashes().is_empty(), "no clashes after a pad migration")

	# 4. A genuinely cleared slot stays cleared.
	settings.reset_all_bindings()
	var f4 := ConfigFile.new()
	f4.set_value("bindings", "hatsu", PackedStringArray(["joyb:%d" % JOY_BUTTON_DPAD_LEFT]))
	settings.apply_saved_bindings(f4)
	_check(settings.events_for(&"hatsu", KB).is_empty(), "a slot the player cleared stays clear")

	# 5. A current-layout file loads as written, without migrating.
	settings.reset_all_bindings()
	var f5 := ConfigFile.new()
	f5.set_value("meta", "layout", 2)
	f5.set_value("bindings", "kick", PackedStringArray(["key:%d" % KEY_Z]))
	_check(not settings.apply_saved_bindings(f5), "a layout-2 file is not migrated")
	_check(_first("kick", KB) == "key:%d" % KEY_Z and settings.events_for(&"kick", PAD).is_empty(), "and loads verbatim")
	settings.reset_all_bindings()
	settings.apply_saved_bindings(ConfigFile.new())
	_check(settings.is_default(&"kick") and settings.is_default(&"dodge"), "an empty file leaves the defaults")
	settings.reset_all_bindings()

	# --- Tap / hold (fake clock) --------------------------------------------------
	var TapHold = load("res://scripts/player/player_moves.gd").TapHold
	var k = TapHold.new(0.2)
	_check(k.update(true, 0.0) == TapHold.PRESS, "a press reports PRESS")
	_check(k.update(true, 0.1) == TapHold.NONE, "still short: nothing yet")
	_check(k.update(false, 0.15) == TapHold.TAP, "released within 0.2 s: a tap")
	k.update(true, 1.0)
	var events := []
	for i in 30:
		events.append(k.update(true, 1.0 + i * 0.02))
	_check(events.count(TapHold.HOLD) == 1, "held: HOLD once")
	_check(k.update(false, 1.8) == TapHold.HOLD_END, "a hold's release ends it")
	_check(not events.has(TapHold.TAP), "holding never taps")
	k.update(true, 2.0)
	k.consume()
	_check(k.update(false, 2.05) == TapHold.NONE, "a consumed press (air dash) is no tap")
	k.update(true, 3.0)
	_check(k.update(false, 9.0) == TapHold.NONE, "released after a pause with no HOLD seen: still no tap")

	await _player_checks()

	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


## The real step key on a real player: tap steps (backward with no
## direction), a hold sprints and never steps, i-frames still open.
func _player_checks() -> void:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0, -0.5, 0)
	world.add_child(floor_body)
	var player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	world.add_child(player)
	for i in 20:
		await physics_frame
	var moves = player.moves
	var STEP: int = moves.State.STEP
	_check(player.is_on_floor(), "player stands on the test floor")

	# Tap, no direction: a backstep.
	var forward: Vector3 = player.forward()
	var states := await _press("dodge", 3, 20, moves)
	_check(states.has(STEP), "a tap of the step key steps")
	_check(moves._dir.dot(-forward) > 0.9, "with no direction held it is a backstep (dot %.2f)" % moves._dir.dot(-forward))
	_check(not Input.is_action_pressed("sprint"), "a tap never sprints")
	await _frames(40)

	# Tap with a direction: steps that way, with i-frames.
	Input.action_press("move_right")
	await _frames(4)
	var inv := [false]
	var watch := func() -> void: inv[0] = inv[0] or moves.invulnerable()
	physics_frame.connect(watch)
	states = await _press("dodge", 3, 20, moves)
	physics_frame.disconnect(watch)
	Input.action_release("move_right")
	_check(states.has(STEP), "a tap with a direction steps")
	_check(moves._dir.dot(-forward) < 0.5, "toward the direction, not back (dot %.2f)" % moves._dir.dot(-forward))
	_check(inv[0], "the step keeps its evasion window (i-frames)")
	await _frames(40)

	# Hold: sprint, and no step at any point, including the release.
	Input.action_press("move_forward")
	Input.action_press("dodge")
	var stepped := false
	var sprinted := false
	for i in 50:
		await physics_frame
		stepped = stepped or moves.state == STEP
		sprinted = sprinted or Input.is_action_pressed("sprint")
	var speed: float = player.planar_velocity.length()
	Input.action_release("dodge")
	for i in 20:
		await physics_frame
		stepped = stepped or moves.state == STEP
	Input.action_release("move_forward")
	_check(sprinted, "holding the step key sprints")
	_check(speed > player.run_speed * 1.05, "at sprint speed (%.1f m/s > run %.1f)" % [speed, player.run_speed])
	_check(not stepped, "holding never fires a step, not even on the release")
	_check(not Input.is_action_pressed("sprint") and not moves.sprint_held, "letting go stops the sprint")
	await _frames(20)

	# Pad: interact tapped talks only; held, it closes the nodes (Zetsu);
	# with guard held the press is Zetsu at once (guard + Zetsu = In).
	settings.active_device = settings.Device.CONTROLLER
	var zetsu := [0]
	var count := func() -> void:
		if Input.is_action_just_pressed("zetsu"):
			zetsu[0] += 1
	physics_frame.connect(count)
	await _press("interact", 4, 10, moves)
	_check(zetsu[0] == 0, "pad: a tap of interact is no Zetsu")
	await _press("interact", 40, 10, moves)
	_check(zetsu[0] == 1, "pad: interact held closes the nodes once (%d)" % zetsu[0])
	zetsu[0] = 0
	Input.action_press("guard")
	await _frames(3)
	Input.action_press("interact")
	await _frames(4)
	var early: int = zetsu[0]
	await _frames(30)
	Input.action_release("interact")
	Input.action_release("guard")
	await _frames(5)
	_check(early == 1 and zetsu[0] == 1, "pad: guard + interact is Zetsu at once, once (In) [%d, %d]" % [early, zetsu[0]])
	settings.active_device = settings.Device.KEYBOARD_MOUSE
	zetsu[0] = 0
	await _press("interact", 40, 10, moves)
	_check(zetsu[0] == 0, "keyboard: holding E never Zetsus (C is Zetsu)")
	physics_frame.disconnect(count)
	world.queue_free()
	# Let the step and footstep sounds finish, so nothing is held at exit.
	await create_timer(1.5).timeout


## Presses `action` for `hold` physics frames, then watches `after` more;
## returns the move states seen.
func _press(action: String, hold: int, after: int, moves) -> Array:
	var seen := []
	Input.action_press(action)
	for i in hold:
		await physics_frame
		seen.append(moves.state)
	Input.action_release(action)
	for i in after:
		await physics_frame
		seen.append(moves.state)
	return seen


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _first(action: String, device: int) -> String:
	var events: Array = settings.events_for(StringName(action), device)
	return settings.event_to_string(events[0]) if not events.is_empty() else ""


func _has(action: StringName, text: String) -> bool:
	for event: InputEvent in InputMap.action_get_events(action):
		if settings.event_to_string(event) == text:
			return true
	return false


## Inputs bound to more than one rebindable action: {input: [actions]}.
func _clashes() -> Dictionary:
	var by_input := {}
	for action: StringName in settings.bindable_actions():
		for event: InputEvent in InputMap.action_get_events(action):
			var key: String = settings.event_to_string(event)
			if not by_input.has(key):
				by_input[key] = []
			by_input[key].append(action)
	var out := {}
	for key: String in by_input:
		if by_input[key].size() > 1:
			out[key] = by_input[key]
	return out


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
