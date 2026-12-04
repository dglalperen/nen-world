extends Node
## Player settings (autoload "Settings"): input bindings per device, camera,
## display and interface. Saved to user://settings.cfg and applied on start.
##
## Bindings: InputSetup registers the defaults. This node snapshots them and
## then applies any saved overrides, so new actions added in code keep their
## defaults even for players with an old settings file. Only actions the
## player changed are written to disk.
##
## Autotest runs ignore the saved file, so scripted playtests stay reproducible.

signal changed
signal bindings_changed
## The player switched between keyboard/mouse and a controller (hints follow).
signal device_changed

const PATH := "user://settings.cfg"
const SLOTS := 2

enum Device { KEYBOARD_MOUSE, CONTROLLER }
enum Glyphs { XBOX, PLAYSTATION, NINTENDO }
enum WindowMode { WINDOWED, FULLSCREEN, EXCLUSIVE_FULLSCREEN }

const FPS_CAPS: Array[int] = [0, 30, 60, 120, 144, 240]
const MSAA_LEVELS: Array[int] = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X]
const SHADOW_SIZES: Array[int] = [2048, 4096, 8192]

# Camera
## Multipliers on the camera rig's base sensitivities.
var mouse_sensitivity := 1.0
var stick_sensitivity := 1.0
var invert_y := false
var fov := 65.0
## Scales every camera shake and FOV kick (0 = off).
var camera_shake := 1.0
var stick_deadzone := 0.2

# Display
var window_mode := WindowMode.WINDOWED
var vsync := true
## Index into FPS_CAPS (0 = unlimited).
var fps_cap := 0
## 3D resolution scale; below 1 uses FSR upscaling.
var render_scale := 1.0
## Index into MSAA_LEVELS.
var msaa := 1
## Index into SHADOW_SIZES.
var shadow_quality := 2
var ssao := true
var glow := true

# World (WorldTime, WorldWeather)
## 0 = the day runs, then fixed dawn, noon, dusk, night (WorldTime.PRESET_HOURS).
var time_of_day := 0
## Index into WorldTime.DAY_LENGTHS (real minutes per day).
var day_length := 1
## 0 = changing, then fixed clear, overcast, light rain, mist.
var weather := 0

# Interface
var hud_scale := 1.4
var glyphs := Glyphs.XBOX
var show_control_hints := true
## The control hints list everything (true) or only what matters right now.
var hints_expanded := false

# Audio (linear 0..1, applied to the buses of the same name)
var volume_master := 0.8
var volume_music := 0.7
var volume_sfx := 1.0
var volume_ambience := 0.8
var volume_ui := 0.8
## Audio buses, created at startup if the project's bus layout lacks them.
## Nen and Foley route into SFX, so the SFX volume covers both.
const BUSES := {
	"Music": "Master", "SFX": "Master", "Ambience": "Master", "UI": "Master",
	"Nen": "SFX", "Foley": "SFX",
	# The player's own body (footsteps, landings): stays clear while
	# Foresight muffles the world's Foley.
	"Body": "SFX",
}
const VOLUME_BUSES := {
	"volume_master": "Master", "volume_music": "Music", "volume_sfx": "SFX",
	"volume_ambience": "Ambience", "volume_ui": "UI",
}

var autotest := false
## The device the player last used, so on-screen hints show the right inputs.
var active_device := Device.KEYBOARD_MOUSE
## Action -> Array of default InputEvents (duplicates), captured at startup.
var _defaults := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--autotest="):
			autotest = true
	_add_ui_actions()
	for action: StringName in InputMap.get_actions():
		if str(action).begins_with("ui_"):
			continue
		var events: Array[InputEvent] = []
		for event in InputMap.action_get_events(action):
			events.append(event.duplicate())
		_defaults[action] = events
	if not autotest:
		load_settings()
	apply_all()
	get_tree().node_added.connect(_on_node_added)
	get_tree().root.size_changed.connect(func() -> void: _apply_scene(get_tree().current_scene))


## Interface actions registered here (InputSetup holds the game's): the key
## that opens or shortens the control hints (F1 / right stick click).
func _add_ui_actions() -> void:
	if InputMap.has_action(&"hints_toggle"):
		return
	InputMap.add_action(&"hints_toggle", 0.2)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F1
	InputMap.action_add_event(&"hints_toggle", key)
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_RIGHT_STICK
	InputMap.action_add_event(&"hints_toggle", button)


## The hints key: shows the full list, or back to the short row (and turns
## the hints back on if they were off).
func toggle_hints() -> void:
	if not show_control_hints:
		show_control_hints = true
		hints_expanded = false
		_apply_scene(get_tree().current_scene)
	else:
		hints_expanded = not hints_expanded
	changed.emit()
	save_settings()


func _input(event: InputEvent) -> void:
	var device := active_device
	if event is InputEventJoypadButton and event.pressed:
		device = Device.CONTROLLER
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		device = Device.CONTROLLER
	elif (event is InputEventKey and event.pressed) or event is InputEventMouseButton:
		device = Device.KEYBOARD_MOUSE
	elif event is InputEventMouseMotion and event.relative.length() > 3.0:
		device = Device.KEYBOARD_MOUSE
	if device != active_device:
		active_device = device
		device_changed.emit()


## The input for `action` on the device in use, for on-screen hints. Falls back
## to the keyboard binding (then `fallback`) when the device has none.
func hint(action: StringName, fallback := "—") -> String:
	var label := action_label(action, active_device)
	if label == "—" and active_device != Device.KEYBOARD_MOUSE:
		label = action_label(action, Device.KEYBOARD_MOUSE)
	return fallback if label == "—" else label


## The four movement inputs as one hint: "WASD" on keys, "Left Stick" on a pad.
func move_hint() -> String:
	if active_device == Device.CONTROLLER:
		return "Left Stick"
	var keys := ""
	for action: StringName in [&"move_forward", &"move_left", &"move_back", &"move_right"]:
		var label := action_label(action)
		if label.length() != 1:
			return "%s/%s/%s/%s" % [action_label(&"move_forward"), action_label(&"move_left"), action_label(&"move_back"), action_label(&"move_right")]
		keys += label
	return keys


# --- Bindings ----------------------------------------------------------------

## Actions players can rebind, in the order the menu lists them.
func bindable_actions() -> Array[StringName]:
	var actions: Array[StringName] = []
	for action: StringName in _defaults:
		actions.append(action)
	return actions


static func device_of(event: InputEvent) -> int:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return Device.CONTROLLER
	return Device.KEYBOARD_MOUSE


## The action's events for one device, in slot order.
func events_for(action: StringName, device: int) -> Array[InputEvent]:
	var result: Array[InputEvent] = []
	if not InputMap.has_action(action):
		return result
	for event in InputMap.action_get_events(action):
		if device_of(event) == device:
			result.append(event)
	return result


## Binds `event` to `action` in `slot` for its device, replacing what was
## there. The same input is removed from any other action on that device;
## returns those actions so the menu can say what was unbound.
func bind(action: StringName, slot: int, event: InputEvent) -> Array[StringName]:
	var device := device_of(event)
	var displaced: Array[StringName] = []
	for other in conflicts(event, action):
		_remove_matching(other, event)
		displaced.append(other)
	var events := events_for(action, device)
	if slot < events.size():
		events[slot] = event
	else:
		events.append(event)
	_set_device_events(action, device, events)
	bindings_changed.emit()
	return displaced


## Removes the binding in `slot` for `device`.
func unbind(action: StringName, device: int, slot: int) -> void:
	var events := events_for(action, device)
	if slot < events.size():
		events.remove_at(slot)
		_set_device_events(action, device, events)
		bindings_changed.emit()


## Other actions already triggered by the same physical input.
func conflicts(event: InputEvent, except: StringName = &"") -> Array[StringName]:
	var key := event_to_string(event)
	var found: Array[StringName] = []
	for action in bindable_actions():
		if action == except:
			continue
		for existing in InputMap.action_get_events(action):
			if event_to_string(existing) == key:
				found.append(action)
				break
	return found


func reset_action(action: StringName) -> void:
	InputMap.action_erase_events(action)
	for event: InputEvent in _defaults.get(action, []):
		InputMap.action_add_event(action, event.duplicate())
	bindings_changed.emit()


func reset_all_bindings() -> void:
	for action in bindable_actions():
		InputMap.action_erase_events(action)
		for event: InputEvent in _defaults[action]:
			InputMap.action_add_event(action, event.duplicate())
	bindings_changed.emit()


func is_default(action: StringName) -> bool:
	return _event_strings(InputMap.action_get_events(action)) == _event_strings(_defaults.get(action, []))


func _set_device_events(action: StringName, device: int, events: Array[InputEvent]) -> void:
	var keep: Array[InputEvent] = []
	for event in InputMap.action_get_events(action):
		if device_of(event) != device:
			keep.append(event)
	InputMap.action_erase_events(action)
	for event in keep + events:
		InputMap.action_add_event(action, event)


func _remove_matching(action: StringName, event: InputEvent) -> void:
	var key := event_to_string(event)
	for existing in InputMap.action_get_events(action):
		if event_to_string(existing) == key:
			InputMap.action_erase_event(action, existing)


func _event_strings(events: Array) -> PackedStringArray:
	var strings := PackedStringArray()
	for event: InputEvent in events:
		strings.append(event_to_string(event))
	return strings


# --- Event <-> text -----------------------------------------------------------

## Stable text form for saving: key:<physical>, mouse:<button>, joyb:<button>,
## joya:<axis>:<+1|-1>. Empty for events we don't store.
static func event_to_string(event: InputEvent) -> String:
	if event is InputEventKey:
		var key := event as InputEventKey
		var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		return "key:%d" % code
	if event is InputEventMouseButton:
		return "mouse:%d" % (event as InputEventMouseButton).button_index
	if event is InputEventJoypadButton:
		return "joyb:%d" % (event as InputEventJoypadButton).button_index
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		return "joya:%d:%d" % [motion.axis, 1 if motion.axis_value >= 0.0 else -1]
	return ""


static func string_to_event(text: String) -> InputEvent:
	var parts := text.split(":")
	match parts[0]:
		"key":
			var key := InputEventKey.new()
			key.physical_keycode = int(parts[1]) as Key
			return key
		"mouse":
			var mouse := InputEventMouseButton.new()
			mouse.button_index = int(parts[1]) as MouseButton
			return mouse
		"joyb":
			var button := InputEventJoypadButton.new()
			button.button_index = int(parts[1]) as JoyButton
			return button
		"joya":
			if parts.size() < 3:
				return null
			var motion := InputEventJoypadMotion.new()
			motion.axis = int(parts[1]) as JoyAxis
			motion.axis_value = 1.0 if int(parts[2]) >= 0 else -1.0
			return motion
	return null


# --- Persistence ------------------------------------------------------------

const _SAVED := {
	"camera": ["mouse_sensitivity", "stick_sensitivity", "invert_y", "fov", "camera_shake", "stick_deadzone"],
	"display": ["window_mode", "vsync", "fps_cap", "render_scale", "msaa", "shadow_quality", "ssao", "glow"],
	"interface": ["hud_scale", "glyphs", "show_control_hints", "hints_expanded"],
	"audio": ["volume_master", "volume_music", "volume_sfx", "volume_ambience", "volume_ui"],
	"world": ["time_of_day", "day_length", "weather"],
}


func save_settings() -> void:
	if autotest:
		return
	var file := ConfigFile.new()
	for section: String in _SAVED:
		for property: String in _SAVED[section]:
			file.set_value(section, property, get(property))
	for action in bindable_actions():
		if not is_default(action):
			file.set_value("bindings", action, _event_strings(InputMap.action_get_events(action)))
	file.save(PATH)


func load_settings() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	for section: String in _SAVED:
		for property: String in _SAVED[section]:
			if file.has_section_key(section, property):
				set(property, file.get_value(section, property))
	if file.has_section("bindings"):
		for action_name in file.get_section_keys("bindings"):
			var action := StringName(action_name)
			if not InputMap.has_action(action):
				continue
			InputMap.action_erase_events(action)
			for text: String in file.get_value("bindings", action_name, PackedStringArray()):
				var event := string_to_event(text)
				if event:
					InputMap.action_add_event(action, event)


# --- Applying -----------------------------------------------------------------

## Pushes every setting to the engine and the current scene, then notifies.
func apply_all() -> void:
	_apply_audio()
	_apply_display()
	_apply_deadzone()
	_apply_scene(get_tree().current_scene)
	changed.emit()


## Makes sure every bus exists (the layout file may predate one), then sets
## the volumes.
func _apply_audio() -> void:
	for bus: String in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, BUSES[bus])
	for property: String in VOLUME_BUSES:
		var index := AudioServer.get_bus_index(VOLUME_BUSES[property])
		var linear: float = get(property)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.0001)))
		AudioServer.set_bus_mute(index, linear <= 0.001)
	# Scripted test runs stay silent (they still play everything, just muted).
	if autotest:
		AudioServer.set_bus_mute(0, true)


func _apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	match window_mode:
		WindowMode.WINDOWED:
			if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		WindowMode.FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		WindowMode.EXCLUSIVE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = FPS_CAPS[clampi(fps_cap, 0, FPS_CAPS.size() - 1)]
	var root := get_tree().root
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if render_scale < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale = render_scale
	root.msaa_3d = MSAA_LEVELS[clampi(msaa, 0, MSAA_LEVELS.size() - 1)] as Viewport.MSAA
	var shadow_size := SHADOW_SIZES[clampi(shadow_quality, 0, SHADOW_SIZES.size() - 1)]
	RenderingServer.directional_shadow_atlas_set_size(shadow_size, true)
	root.positional_shadow_atlas_size = shadow_size / 2


func _apply_deadzone() -> void:
	for action in bindable_actions():
		InputMap.action_set_deadzone(action, stick_deadzone)


## Scene-side settings: environment effects, HUD scale and hints. Also run for
## scenes loaded later (see _on_node_added).
func _apply_scene(scene: Node) -> void:
	if scene == null:
		return
	for environment_node in scene.find_children("*", "WorldEnvironment", true, false):
		var environment := (environment_node as WorldEnvironment).environment
		if environment:
			environment.ssao_enabled = ssao
			environment.glow_enabled = glow
	for node in get_tree().get_nodes_in_group("hud_scalable"):
		_scale_hud(node as Control)
	var panels := scene.get_node_or_null("HUD/Panels") as Control
	if panels and not panels.is_in_group("hud_scalable"):
		_scale_hud(panels)
	var hints := scene.get_node_or_null("HUD/Controls") as CanvasItem
	if hints:
		hints.visible = show_control_hints
	# Hiding and showing the HUD fades rather than pops.
	HudFader.attach(scene.get_node_or_null("HUD") as CanvasLayer)


## HUD scale, shrunk if needed so the control still fits across the screen
## (with its left margin mirrored on the right).
func _scale_hud(control: Control) -> void:
	var scale := hud_scale
	var width := control.size.x
	if width > 0.0 and control.is_inside_tree():
		var room := control.get_viewport_rect().size.x - 2.0 * maxf(control.offset_left, 0.0)
		scale = minf(scale, room / width)
	control.scale = Vector2.ONE * maxf(scale, 0.5)


func _on_node_added(node: Node) -> void:
	if node == get_tree().current_scene:
		_apply_scene.call_deferred(node)


# --- Labels -------------------------------------------------------------------

const _MOUSE_NAMES := {
	MOUSE_BUTTON_LEFT: "Left Click",
	MOUSE_BUTTON_RIGHT: "Right Click",
	MOUSE_BUTTON_MIDDLE: "Middle Click",
	MOUSE_BUTTON_WHEEL_UP: "Wheel Up",
	MOUSE_BUTTON_WHEEL_DOWN: "Wheel Down",
	MOUSE_BUTTON_XBUTTON1: "Mouse 4",
	MOUSE_BUTTON_XBUTTON2: "Mouse 5",
}

## Face buttons and shoulders per controller family, indexed by JoyButton.
const _BUTTON_NAMES := {
	Glyphs.XBOX: ["A", "B", "X", "Y", "View", "Guide", "Menu", "LS", "RS", "LB", "RB"],
	Glyphs.PLAYSTATION: ["Cross", "Circle", "Square", "Triangle", "Create", "PS", "Options", "L3", "R3", "L1", "R1"],
	Glyphs.NINTENDO: ["B", "A", "Y", "X", "Minus", "Home", "Plus", "LS", "RS", "L", "R"],
}
const _TRIGGER_NAMES := {
	Glyphs.XBOX: ["LT", "RT"],
	Glyphs.PLAYSTATION: ["L2", "R2"],
	Glyphs.NINTENDO: ["ZL", "ZR"],
}


## Short human-readable name of an input, in the chosen controller style.
func event_label(event: InputEvent) -> String:
	if event is InputEventKey:
		var key := event as InputEventKey
		var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		# Layout-aware name (Z on AZERTY for the physical W key) where the display supports it.
		var logical := KEY_NONE if DisplayServer.get_name() == "headless" else DisplayServer.keyboard_get_keycode_from_physical(code)
		var text := OS.get_keycode_string(logical if logical != KEY_NONE else code)
		return text if not text.is_empty() else "Key %d" % code
	if event is InputEventMouseButton:
		var button := (event as InputEventMouseButton).button_index
		return _MOUSE_NAMES.get(button, "Mouse %d" % button)
	if event is InputEventJoypadButton:
		var index := (event as InputEventJoypadButton).button_index
		var names: Array = _BUTTON_NAMES[glyphs]
		if index < names.size():
			return names[index]
		match index:
			JOY_BUTTON_DPAD_UP: return "D-pad Up"
			JOY_BUTTON_DPAD_DOWN: return "D-pad Down"
			JOY_BUTTON_DPAD_LEFT: return "D-pad Left"
			JOY_BUTTON_DPAD_RIGHT: return "D-pad Right"
			JOY_BUTTON_TOUCHPAD: return "Touchpad"
		return "Button %d" % index
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		var positive := motion.axis_value >= 0.0
		match motion.axis:
			JOY_AXIS_LEFT_X: return "Left Stick " + ("Right" if positive else "Left")
			JOY_AXIS_LEFT_Y: return "Left Stick " + ("Down" if positive else "Up")
			JOY_AXIS_RIGHT_X: return "Right Stick " + ("Right" if positive else "Left")
			JOY_AXIS_RIGHT_Y: return "Right Stick " + ("Down" if positive else "Up")
			JOY_AXIS_TRIGGER_LEFT: return _TRIGGER_NAMES[glyphs][0]
			JOY_AXIS_TRIGGER_RIGHT: return _TRIGGER_NAMES[glyphs][1]
		return "Axis %d" % motion.axis
	return "?"


## First binding of `action` for `device` as text (for hints), or "—".
func action_label(action: StringName, device: int = Device.KEYBOARD_MOUSE) -> String:
	var events := events_for(action, device)
	return event_label(events[0]) if not events.is_empty() else "—"
