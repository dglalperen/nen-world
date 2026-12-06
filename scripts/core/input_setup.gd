extends Node
## Registers every input action in code so all bindings live in one place.
## Keys use physical keycodes, so WASD works on any keyboard layout.
##
## Layout 2 (action-game conventions): the right hand stays on the mouse or
## the right stick, so every combat and Nen input sits under the left hand.
##
## Keyboard + mouse: LMB strike, RMB guard (raise it just before a blow to
## parry), MMB lock on, wheel zoom (with guard held: the Ryu split), Mouse 4 /
## Mouse 5 heavy / kick for mice that have them. Q kick, F heavy, Space jump,
## Shift step (tap) or sprint (hold), Ctrl / Alt walk, E interact. Nen round
## the WASD block: R Ren, X Ko, C Zetsu, T Ten, G Gyo, B En, V Hatsu.
##
## Controller: A jump, B step (tap) / sprint (hold), X strike, Y kick, RB
## heavy, LB Ko, LT guard, RT Ren; d-pad up Gyo, down En, left Hatsu, right
## interact (held: Zetsu); L3 Ten, R3 lock on, View journal, Menu pause.
##
## On the Isle of Slips: I (pad Share / touchpad) is the slip case.
##
## Some inputs share a button on purpose and are told apart by context:
## - `dodge` is the step on a tap and sprint on a hold. `sprint` has no
##   default of its own: PlayerMoves presses it while the step key is held
##   (a separate sprint key can still be bound in Settings).
## - On a pad, `zetsu` has no button: holding interact (d-pad right) closes
##   the nodes, guard + interact is In at once (Player._read_context_key).
## - Ken, In, Shu and grab have no default input: they are combinations,
##   read by NenController / PlayerCombat: guard + Ren = Ken, guard + Zetsu =
##   In, guard + Ten = Shu, strike + kick together = grab, guard + strike with
##   an object in hand = throw. The actions stay so Settings can bind them.
## - The wheel zooms unless guard is held; then it is ryu_bias_up / _down.
##
## LAYOUT is saved with the bindings: Settings migrates a file written for an
## older layout (LEGACY) to these defaults, keeping the player's own rebinds.
## A new action on a key no default ever used needs no bump: Settings keeps
## defaults for actions a saved file doesn't mention (the Hatsu range's F3,
## [ / ] and Backspace were added that way). Changing an existing default does.

## Version of the default layout. Bump it (and keep the old tables in
## LEGACY) whenever a default binding changes.
const LAYOUT := 2

## Actions that exist with no default binding (see above).
const UNBOUND := ["sprint", "grab", "ken", "in", "shu"]

const KEYS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE],
	"dodge": [KEY_SHIFT],
	"walk": [KEY_CTRL, KEY_ALT],
	"menu": [KEY_ESCAPE],
	"kick": [KEY_Q],
	"heavy_attack": [KEY_F],
	"interact": [KEY_E],
	"ren": [KEY_R],
	"ko": [KEY_X],
	"zetsu": [KEY_C],
	"ten_toggle": [KEY_T],
	"gyo": [KEY_G],
	"en": [KEY_B],
	"hatsu": [KEY_V],
	"throw": [KEY_K],
	"hatsu_select_1": [KEY_1],
	"hatsu_select_2": [KEY_2],
	"hatsu_select_3": [KEY_3],
	"hatsu_select_4": [KEY_4],
	"hatsu_select_5": [KEY_5],
	"hatsu_select_6": [KEY_6],
	"journal": [KEY_TAB],
	"hints_toggle": [KEY_F1],
	"nen_type_cycle": [KEY_F2],
	# Free training's Hatsu range (HatsuRange): the panel, stepping designs
	# without it, and clearing its numbers. New actions on keys no layout ever
	# used, so no LAYOUT bump: a settings file without them simply gets these.
	"hatsu_range": [KEY_F3],
	"hatsu_range_prev": [KEY_BRACKETLEFT],
	"hatsu_range_next": [KEY_BRACKETRIGHT],
	"hatsu_range_reset": [KEY_BACKSPACE],
	# The Isle of Slips' slip case (IslandHud): tap pockets the loose slip
	# nearest to dissolving, hold opens the case. I was never a default in any
	# layout, so no LAYOUT bump.
	"island_case": [KEY_I],
}

const MOUSE_BUTTONS := {
	"attack": [MOUSE_BUTTON_LEFT],
	"guard": [MOUSE_BUTTON_RIGHT],
	"lock_on": [MOUSE_BUTTON_MIDDLE],
	"heavy_attack": [MOUSE_BUTTON_XBUTTON1],
	"kick": [MOUSE_BUTTON_XBUTTON2],
	# Ryu bias between offence and defence; the wheel still zooms the camera
	# unless guard is held (CameraRig skips the zoom then).
	"ryu_bias_up": [MOUSE_BUTTON_WHEEL_UP],
	"ryu_bias_down": [MOUSE_BUTTON_WHEEL_DOWN],
}

const JOY_AXES := {
	"move_forward": [JOY_AXIS_LEFT_Y, -1.0],
	"move_back": [JOY_AXIS_LEFT_Y, 1.0],
	"move_left": [JOY_AXIS_LEFT_X, -1.0],
	"move_right": [JOY_AXIS_LEFT_X, 1.0],
	"look_up": [JOY_AXIS_RIGHT_Y, -1.0],
	"look_down": [JOY_AXIS_RIGHT_Y, 1.0],
	"look_left": [JOY_AXIS_RIGHT_X, -1.0],
	"look_right": [JOY_AXIS_RIGHT_X, 1.0],
	"ren": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
	"guard": [JOY_AXIS_TRIGGER_LEFT, 1.0],
}

const JOY_BUTTONS := {
	"jump": [JOY_BUTTON_A],
	"dodge": [JOY_BUTTON_B],
	"attack": [JOY_BUTTON_X],
	"kick": [JOY_BUTTON_Y],
	"heavy_attack": [JOY_BUTTON_RIGHT_SHOULDER],
	"ko": [JOY_BUTTON_LEFT_SHOULDER],
	"gyo": [JOY_BUTTON_DPAD_UP],
	"en": [JOY_BUTTON_DPAD_DOWN],
	"hatsu": [JOY_BUTTON_DPAD_LEFT],
	"interact": [JOY_BUTTON_DPAD_RIGHT],
	"ten_toggle": [JOY_BUTTON_LEFT_STICK],
	"lock_on": [JOY_BUTTON_RIGHT_STICK],
	"journal": [JOY_BUTTON_BACK],
	"menu": [JOY_BUTTON_START],
	# The slip case: every other button is taken, so the extra one modern pads
	# have (Share / Capture = MISC1, the PlayStation touchpad).
	"island_case": [JOY_BUTTON_MISC1, JOY_BUTTON_TOUCHPAD],
}

## Older default layouts, by version, in the same four tables. Only used to
## tell "still the old default" from "the player rebound it" when migrating
## a saved settings file (Settings.apply_saved_bindings). Layout 1 had no
## version in the file. hints_toggle was added by Settings then (F1, R3).
const LEGACY := {
	1: {
		"keys": {
			"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN], "move_left": [KEY_A, KEY_LEFT],
			"move_right": [KEY_D, KEY_RIGHT], "jump": [KEY_SPACE], "sprint": [KEY_SHIFT], "walk": [KEY_ALT],
			"menu": [KEY_ESCAPE], "ren": [KEY_R], "zetsu": [KEY_C], "ten_toggle": [KEY_T], "gyo": [KEY_G],
			"en": [KEY_E], "ko": [KEY_Q], "ken": [KEY_B], "in": [KEY_H], "shu": [KEY_Y], "throw": [KEY_K],
			"kick": [KEY_Z], "grab": [KEY_J], "guard": [KEY_F], "hatsu": [KEY_V], "hatsu_select_1": [KEY_1],
			"hatsu_select_2": [KEY_2], "hatsu_select_3": [KEY_3], "hatsu_select_4": [KEY_4],
			"hatsu_select_5": [KEY_5], "hatsu_select_6": [KEY_6], "nen_type_cycle": [KEY_F2],
			"interact": [KEY_X], "journal": [KEY_TAB], "dodge": [KEY_CTRL], "lock_on": [KEY_L],
			"heavy_attack": [KEY_N], "hints_toggle": [KEY_F1],
		},
		"mouse": {
			"attack": [MOUSE_BUTTON_LEFT], "guard": [MOUSE_BUTTON_RIGHT], "throw": [MOUSE_BUTTON_MIDDLE],
			"heavy_attack": [MOUSE_BUTTON_XBUTTON1], "lock_on": [MOUSE_BUTTON_XBUTTON2],
			"ryu_bias_up": [MOUSE_BUTTON_WHEEL_UP], "ryu_bias_down": [MOUSE_BUTTON_WHEEL_DOWN],
		},
		"joy_axes": JOY_AXES,
		"joy_buttons": {
			"jump": [JOY_BUTTON_A], "sprint": [JOY_BUTTON_LEFT_STICK], "kick": [JOY_BUTTON_RIGHT_SHOULDER],
			"zetsu": [JOY_BUTTON_B], "ten_toggle": [JOY_BUTTON_Y], "attack": [JOY_BUTTON_X],
			"ko": [JOY_BUTTON_LEFT_SHOULDER], "gyo": [JOY_BUTTON_DPAD_UP], "en": [JOY_BUTTON_DPAD_DOWN],
			"hatsu": [JOY_BUTTON_DPAD_LEFT], "menu": [JOY_BUTTON_START], "interact": [JOY_BUTTON_DPAD_RIGHT],
			"journal": [JOY_BUTTON_BACK], "lock_on": [JOY_BUTTON_RIGHT_STICK], "hints_toggle": [JOY_BUTTON_RIGHT_STICK],
		},
	},
}


func _enter_tree() -> void:
	for action: String in UNBOUND:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
	var defaults := default_events()
	for action: String in defaults:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		for event: InputEvent in defaults[action]:
			InputMap.action_add_event(action, event)


## Action -> Array[InputEvent] for a layout (the current one by default), in
## the order the bindings are registered: keys, mouse, stick axes, buttons.
static func default_events(layout := LAYOUT) -> Dictionary:
	if layout == LAYOUT:
		return _events_from(KEYS, MOUSE_BUTTONS, JOY_AXES, JOY_BUTTONS)
	var old: Dictionary = LEGACY.get(layout, {})
	if old.is_empty():
		return {}
	return _events_from(old.keys, old.mouse, old.joy_axes, old.joy_buttons)


static func _events_from(keys: Dictionary, mouse: Dictionary, axes: Dictionary, buttons: Dictionary) -> Dictionary:
	var out := {}
	for action: String in keys:
		for key: Key in keys[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			_add(out, action, event)
	for action: String in mouse:
		for button: MouseButton in mouse[action]:
			var event := InputEventMouseButton.new()
			event.button_index = button
			_add(out, action, event)
	for action: String in axes:
		var event := InputEventJoypadMotion.new()
		event.axis = axes[action][0]
		event.axis_value = axes[action][1]
		_add(out, action, event)
	for action: String in buttons:
		for button: JoyButton in buttons[action]:
			var event := InputEventJoypadButton.new()
			event.button_index = button
			_add(out, action, event)
	return out


static func _add(out: Dictionary, action: String, event: InputEvent) -> void:
	if not out.has(action):
		out[action] = []
	out[action].append(event)
