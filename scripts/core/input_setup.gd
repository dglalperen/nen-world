extends Node
## Registers every input action in code so all bindings live in one place.
## Keys use physical keycodes, so WASD works on any keyboard layout.
##
## Ken, In, Shu and throwing have keys of their own but no controller button:
## on a pad (and on keys too) they are modifiers on guard, read by
## NenController and HeldObjectHands: guard + Ren = Ken, guard + Zetsu = In,
## guard + Ten = Shu, guard + strike with an object in hand = throw.
## The same goes for the step and the heavy strike: guard + jump steps
## (PlayerMoves), guard + strike with empty hands throws a heavy (PlayerCombat).
##
## Kicks: `kick` (Z, which the left hand reaches beside WASD; the right
## shoulder on a pad, so sprint lives on the left stick click there), guard +
## kick for the axe kick. Strike + kick together grabs on every device; `grab`
## is the same as its own (rebindable) key. Throwing a held object keeps
## guard + strike and the middle mouse button, its own key moved to K.

const KEYS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE],
	"sprint": [KEY_SHIFT],
	"walk": [KEY_ALT],
	"menu": [KEY_ESCAPE],
	"ren": [KEY_R],
	"zetsu": [KEY_C],
	"ten_toggle": [KEY_T],
	"gyo": [KEY_G],
	"en": [KEY_E],
	"ko": [KEY_Q],
	"ken": [KEY_B],
	"in": [KEY_H],
	"shu": [KEY_Y],
	"throw": [KEY_K],
	"kick": [KEY_Z],
	"grab": [KEY_J],
	"guard": [KEY_F],
	"hatsu": [KEY_V],
	"hatsu_select_1": [KEY_1],
	"hatsu_select_2": [KEY_2],
	"hatsu_select_3": [KEY_3],
	"hatsu_select_4": [KEY_4],
	"hatsu_select_5": [KEY_5],
	"hatsu_select_6": [KEY_6],
	"nen_type_cycle": [KEY_F2],
	"interact": [KEY_X],
	"journal": [KEY_TAB],
	"dodge": [KEY_CTRL],
	"lock_on": [KEY_L],
	"heavy_attack": [KEY_N],
}

const MOUSE_BUTTONS := {
	"attack": [MOUSE_BUTTON_LEFT],
	"guard": [MOUSE_BUTTON_RIGHT],
	"throw": [MOUSE_BUTTON_MIDDLE],
	"heavy_attack": [MOUSE_BUTTON_XBUTTON1],
	"lock_on": [MOUSE_BUTTON_XBUTTON2],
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
	"sprint": [JOY_BUTTON_LEFT_STICK],
	"kick": [JOY_BUTTON_RIGHT_SHOULDER],
	"zetsu": [JOY_BUTTON_B],
	"ten_toggle": [JOY_BUTTON_Y],
	"attack": [JOY_BUTTON_X],
	"ko": [JOY_BUTTON_LEFT_SHOULDER],
	"gyo": [JOY_BUTTON_DPAD_UP],
	"en": [JOY_BUTTON_DPAD_DOWN],
	"hatsu": [JOY_BUTTON_DPAD_LEFT],
	"menu": [JOY_BUTTON_START],
	"interact": [JOY_BUTTON_DPAD_RIGHT],
	"journal": [JOY_BUTTON_BACK],
	"lock_on": [JOY_BUTTON_RIGHT_STICK],
}


func _enter_tree() -> void:
	for action: String in KEYS:
		for key: Key in KEYS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			_bind(action, event)
	for action: String in MOUSE_BUTTONS:
		for button: MouseButton in MOUSE_BUTTONS[action]:
			var event := InputEventMouseButton.new()
			event.button_index = button
			_bind(action, event)
	for action: String in JOY_AXES:
		var event := InputEventJoypadMotion.new()
		event.axis = JOY_AXES[action][0]
		event.axis_value = JOY_AXES[action][1]
		_bind(action, event)
	for action: String in JOY_BUTTONS:
		for button: JoyButton in JOY_BUTTONS[action]:
			var event := InputEventJoypadButton.new()
			event.button_index = button
			_bind(action, event)


func _bind(action: String, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	InputMap.action_add_event(action, event)
