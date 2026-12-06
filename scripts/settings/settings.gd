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
##
## Layouts: the file records the default layout it was written against
## ([meta] layout, InputSetup.LAYOUT). A file from an older layout is
## migrated when loaded (apply_saved_bindings): saved bindings that are still
## that layout's defaults give way to the new defaults, the player's own
## rebinds are kept.

signal changed
signal bindings_changed
## The player switched between keyboard/mouse and a controller (hints follow).
signal device_changed

const PATH := "user://settings.cfg"
const SLOTS := 2
const InputSetupScript := preload("res://scripts/core/input_setup.gd")

enum Device { KEYBOARD_MOUSE, CONTROLLER }
enum Glyphs { XBOX, PLAYSTATION, NINTENDO }
enum WindowMode { WINDOWED, FULLSCREEN, EXCLUSIVE_FULLSCREEN }

const FPS_CAPS: Array[int] = [0, 30, 60, 120, 144, 240]
const MSAA_LEVELS: Array[int] = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X]
## Sun shadow map size per shadow quality (Low, Medium, High, Ultra). The
## map holds four cascades: at 4096 the nearest is already finer than a
## pixel at the player's feet, and 8192 mostly costs fill rate.
const SHADOW_SIZES: Array[int] = [2048, 4096, 4096, 8192]
## How far the sun's shadows reach (m) and the soft-shadow filter, per shadow quality.
const SHADOW_DISTANCES: Array[float] = [60.0, 100.0, 140.0, 200.0]
const SHADOW_FILTERS: Array[int] = [RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
	RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM]

## Graphics presets. Each sets every graphics option below; changing one by
## hand makes it Custom. Levels are 0 Low, 1 Medium, 2 High, 3 Ultra.
enum GraphicsPreset { LOW, MEDIUM, HIGH, ULTRA, CUSTOM }
const GRAPHICS_PRESET_NAMES := ["Low", "Medium", "High", "Ultra", "Custom"]
const QUALITY_NAMES := ["Low", "Medium", "High", "Ultra"]
## Upscaler used below 100% render scale (and FSR 2's own anti-aliasing at 100%).
enum Upscaler { FSR1, FSR2 }
const GRAPHICS_PRESETS := [
	{"render_scale": 0.67, "upscaler": Upscaler.FSR1, "msaa": 0, "shadow_quality": 0, "ssao": false, "ssao_quality": 0, "glow": true,
		"ssr": false, "vegetation_quality": 0, "aura_quality": 0, "effects_quality": 0, "fog_quality": 0},
	{"render_scale": 0.85, "upscaler": Upscaler.FSR1, "msaa": 0, "shadow_quality": 1, "ssao": true, "ssao_quality": 0, "glow": true,
		"ssr": false, "vegetation_quality": 1, "aura_quality": 1, "effects_quality": 1, "fog_quality": 1},
	{"render_scale": 1.0, "upscaler": Upscaler.FSR1, "msaa": 1, "shadow_quality": 2, "ssao": true, "ssao_quality": 1, "glow": true,
		"ssr": false, "vegetation_quality": 2, "aura_quality": 2, "effects_quality": 2, "fog_quality": 2},
	{"render_scale": 1.0, "upscaler": Upscaler.FSR1, "msaa": 2, "shadow_quality": 3, "ssao": true, "ssao_quality": 2, "glow": true,
		"ssr": true, "vegetation_quality": 3, "aura_quality": 3, "effects_quality": 3, "fog_quality": 3},
]
## The options a preset sets (the menu marks the preset Custom when one moves).
const GRAPHICS_KEYS := ["render_scale", "upscaler", "msaa", "shadow_quality", "ssao", "ssao_quality", "glow", "ssr",
	"vegetation_quality", "aura_quality", "effects_quality", "fog_quality"]
## SSAO per quality: [RenderingServer quality, half size].
const SSAO_LEVELS := [[RenderingServer.ENV_SSAO_QUALITY_LOW, true], [RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true],
	[RenderingServer.ENV_SSAO_QUALITY_HIGH, false]]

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
## Index into SHADOW_SIZES (0 Low .. 3 Ultra).
var shadow_quality := 2
var ssao := true
var glow := true

# Graphics quality (see GRAPHICS_PRESETS). Systems read these through
# `quality_level()` and refresh on `changed`.
var graphics_preset := GraphicsPreset.HIGH
var upscaler := Upscaler.FSR1
## Index into SSAO_LEVELS.
var ssao_quality := 1
## Screen-space reflections (the water and wet stone).
var ssr := false
## Grass reach and density, trees' detail distance, small plants' shadows.
var vegetation_quality := 2
## The aura's flame sheet, shells and wisps.
var aura_quality := 2
## Hatsu effects, weather and particles.
var effects_quality := 2
## Fog, mist banks and the sky's detail.
var fog_quality := 2

# World (WorldTime, WorldWeather)
## 0 = the day runs, then fixed dawn, noon, dusk, night (WorldTime.PRESET_HOURS).
var time_of_day := 0
## Index into WorldTime.DAY_LENGTHS (real minutes per day).
var day_length := 1
## 0 = changing, then fixed clear, overcast, light rain, mist.
var weather := 0

# Interface
var hud_scale := 1.4
## Size of everything on screen (menus, dialogue, HUD, hints), on top of the
## screen's own pixel density: a Retina display draws at twice the pixels, so
## without this the whole interface came out half size on a MacBook.
var ui_scale := 1.0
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


## Inputs that are another action's input used differently, so their hint
## names that input: [base action, device it applies to (-1 = both), prefix].
## Sprint is the step key held (PlayerMoves); on a pad Zetsu is interact held
## (Player). Only used while the action has no binding of its own.
const HOLD_ALIASES := {
	&"sprint": [&"dodge", -1, ""],
	&"zetsu": [&"interact", Device.CONTROLLER, "hold "],
}
## Combination actions with no default input of their own: their hint shows
## the two inputs pressed together (NenController / PlayerCombat read them).
const COMBOS := {
	&"ken": [&"guard", &"ren"],
	&"in": [&"guard", &"zetsu"],
	&"shu": [&"guard", &"ten_toggle"],
	&"grab": [&"attack", &"kick"],
	&"throw": [&"guard", &"attack"],
}


## The input for `action` on the device in use, for on-screen hints. An
## action with no binding names what triggers it instead (HOLD_ALIASES,
## COMBOS); then the keyboard binding, then `fallback`.
func hint(action: StringName, fallback := "—") -> String:
	var label := hint_for(action, active_device)
	if label.is_empty() and active_device != Device.KEYBOARD_MOUSE:
		label = hint_for(action, Device.KEYBOARD_MOUSE)
	return fallback if label.is_empty() else label


## Hint text for `action` on `device` ("" when nothing triggers it there).
func hint_for(action: StringName, device: int) -> String:
	var events := events_for(action, device)
	if not events.is_empty():
		return short_label(events[0])
	if HOLD_ALIASES.has(action):
		var alias: Array = HOLD_ALIASES[action]
		var base := _raw_hint(action, device)
		if not base.is_empty():
			return alias[2] + base
	if COMBOS.has(action):
		var pair: Array = COMBOS[action]
		var a := _raw_hint(pair[0], device)
		var b := _raw_hint(pair[1], device)
		if not a.is_empty() and not b.is_empty():
			return "%s+%s" % [a, b]
	return ""


## The bare input behind `action` on `device`: its own binding, or the input
## its alias rides on (without "hold"), for building combination hints.
func _raw_hint(action: StringName, device: int) -> String:
	var events := events_for(action, device)
	if not events.is_empty():
		return short_label(events[0])
	if HOLD_ALIASES.has(action):
		var alias: Array = HOLD_ALIASES[action]
		if alias[1] < 0 or alias[1] == device:
			var base := events_for(alias[0], device)
			if not base.is_empty():
				return short_label(base[0])
	return ""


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
	"graphics": ["graphics_preset", "upscaler", "ssao_quality", "ssr", "vegetation_quality", "aura_quality", "effects_quality", "fog_quality"],
	"interface": ["ui_scale", "hud_scale", "glyphs", "show_control_hints", "hints_expanded"],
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
	file.set_value("meta", "layout", InputSetupScript.LAYOUT)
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
	if apply_saved_bindings(file):
		save_settings() # Written once in the new layout, so it migrates only once.


## Applies a saved file's [bindings]. Returns true if the file was written for
## an older layout and was migrated.
##
## Migration, per action and per device: the saved inputs are compared with
## the old layout's defaults for that action on that device, less any of
## those inputs another saved action now holds (the menu moved them there
## when the player rebound that other action). Equal means the player never
## touched this action: the new default stays. Different means a real rebind:
## it is kept, and it wins over any new default on the same input (that
## action loses the input, as a rebind in the menu would do). Actions not in
## the file were at the old default and simply get the new one.
func apply_saved_bindings(file: ConfigFile) -> bool:
	var layout: int = file.get_value("meta", "layout", 1)
	var migrate := layout < InputSetupScript.LAYOUT
	if not file.has_section("bindings"):
		return migrate
	var old: Dictionary = InputSetupScript.default_events(layout) if migrate else {}
	var saved_all := {}
	var holder := {} # input text -> the saved action that has it
	for action_name in file.get_section_keys("bindings"):
		var events: Array[InputEvent] = []
		for text: String in file.get_value("bindings", action_name, PackedStringArray()):
			var event := string_to_event(text)
			if event:
				events.append(event)
				holder[event_to_string(event)] = action_name
		saved_all[action_name] = events
	var kept: Array = []
	for action_name: String in saved_all:
		var action := StringName(action_name)
		if not InputMap.has_action(action):
			continue
		var saved: Array[InputEvent] = saved_all[action_name]
		if not migrate:
			InputMap.action_erase_events(action)
			for event in saved:
				InputMap.action_add_event(action, event)
			continue
		for device: int in [Device.KEYBOARD_MOUSE, Device.CONTROLLER]:
			var mine := _of_device(saved, device)
			var was: Array[InputEvent] = []
			for event in _of_device(old.get(action_name, []), device):
				if holder.get(event_to_string(event), action_name) == action_name:
					was.append(event)
			if _event_strings(mine) == _event_strings(was):
				continue
			_set_device_events(action, device, mine)
			for event in mine:
				kept.append([action, event])
	for pair: Array in kept:
		for other in conflicts(pair[1], pair[0]):
			_remove_matching(other, pair[1])
	return migrate


func _of_device(events: Array, device: int) -> Array[InputEvent]:
	var out: Array[InputEvent] = []
	for event: InputEvent in events:
		if device_of(event) == device:
			out.append(event)
	return out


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
	_apply_ui_scale()
	_size_first_window()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = FPS_CAPS[clampi(fps_cap, 0, FPS_CAPS.size() - 1)]
	_apply_rendering()


## The window's content scale: the screen's pixel density times ui_scale.
## With the stretch mode disabled this scales 2D only; 3D keeps rendering at
## the window's full resolution. Autotests keep 1:1 so their layouts and
## screenshots stay comparable from machine to machine.
func _apply_ui_scale() -> void:
	var root := get_tree().root
	if autotest:
		root.content_scale_factor = 1.0
		return
	var factor := screen_density() * clampf(ui_scale, 0.6, 2.0)
	if not is_equal_approx(root.content_scale_factor, factor):
		root.content_scale_factor = factor
	if root.has_signal(&"dpi_changed") and not root.is_connected(&"dpi_changed", _apply_ui_scale):
		root.connect(&"dpi_changed", _apply_ui_scale)


var _window_sized := false

## The project's window size is in pixels, so on a Retina screen the first
## window came up at half its intended size on screen. Once, at launch, a
## window still at the project size grows by the screen's density (kept
## inside the usable screen area) and is centred.
func _size_first_window() -> void:
	if _window_sized or autotest:
		return
	_window_sized = true
	if window_mode != WindowMode.WINDOWED:
		return
	var density := screen_density()
	var base := Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width", 1600),
		ProjectSettings.get_setting("display/window/size/viewport_height", 900))
	if density <= 1.0 or DisplayServer.window_get_size() != base:
		return
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var fit := minf(1.0, minf(usable.size.x * 0.92 / (base.x * density), usable.size.y * 0.92 / (base.y * density)))
	var size := Vector2i(Vector2(base) * density * fit)
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(usable.position + (usable.size - size) / 2)


## Pixels per point of the screen the window is on (2 on Retina).
func screen_density() -> float:
	var scale := DisplayServer.screen_get_scale(DisplayServer.window_get_current_screen())
	return clampf(scale, 1.0, 4.0) if scale > 0.0 else 1.0


## Resolution, anti-aliasing, shadow maps and the screen-space effects'
## quality: everything global to the renderer. Runs headless too (tests).
func _apply_rendering() -> void:
	var root := get_tree().root
	if upscaler == Upscaler.FSR2:
		root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	else:
		root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if render_scale < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale = render_scale
	# FSR 2 brings its own temporal anti-aliasing; MSAA on top only costs.
	root.msaa_3d = (MSAA_LEVELS[clampi(msaa, 0, MSAA_LEVELS.size() - 1)] if upscaler != Upscaler.FSR2 else Viewport.MSAA_DISABLED) as Viewport.MSAA
	var level := clampi(shadow_quality, 0, SHADOW_SIZES.size() - 1)
	var shadow_size := SHADOW_SIZES[level]
	RenderingServer.directional_shadow_atlas_set_size(shadow_size, true)
	root.positional_shadow_atlas_size = shadow_size / 2
	RenderingServer.directional_soft_shadow_filter_set_quality(SHADOW_FILTERS[level] as RenderingServer.ShadowQuality)
	RenderingServer.positional_soft_shadow_filter_set_quality(SHADOW_FILTERS[level] as RenderingServer.ShadowQuality)
	var ao: Array = SSAO_LEVELS[clampi(ssao_quality, 0, SSAO_LEVELS.size() - 1)]
	RenderingServer.environment_set_ssao_quality(ao[0], ao[1], 0.5, 2, 50.0, 300.0)
	# Bicubic glow upscaling (smooth bloom round the aura) from Medium up.
	RenderingServer.environment_glow_set_use_bicubic_upscale(ssao_quality >= 1)


# --- Graphics presets ---------------------------------------------------------

## 0 Low .. 3 Ultra for a part of the game: &"vegetation", &"aura",
## &"effects", &"fog" or &"shadow". Safe to call from anywhere (static);
## High (2) when there is no Settings node.
static func quality_level(part: StringName) -> int:
	return GraphicsQuality.level(part)


## Sets every graphics option to `preset` (a GraphicsPreset, or its name)
## and applies them.
func apply_preset(preset: Variant) -> void:
	var index := int(preset) if not preset is String else GRAPHICS_PRESET_NAMES.map(func(n: String) -> String: return n.to_lower()).find(String(preset).to_lower())
	if index < 0 or index >= GRAPHICS_PRESETS.size():
		return
	var values: Dictionary = GRAPHICS_PRESETS[index]
	for key: String in values:
		set(key, values[key])
	graphics_preset = index as GraphicsPreset
	apply_all()
	save_settings()


## Sets one graphics option by hand: the preset becomes Custom unless the
## values still match one.
func set_graphics_option(property: String, value: Variant) -> void:
	set(property, value)
	graphics_preset = matching_preset() as GraphicsPreset
	apply_all()


## The preset whose values every graphics option matches, else CUSTOM.
func matching_preset() -> int:
	for i in GRAPHICS_PRESETS.size():
		var values: Dictionary = GRAPHICS_PRESETS[i]
		var same := true
		for key: String in values:
			var mine: Variant = get(key)
			if typeof(mine) == TYPE_FLOAT or typeof(values[key]) == TYPE_FLOAT:
				same = absf(float(mine) - float(values[key])) < 0.001
			else:
				same = mine == values[key]
			if not same:
				break
		if same:
			return i
	return GraphicsPreset.CUSTOM


## Preset name for logs and the menu.
var graphics_preset_name: String:
	get: return GRAPHICS_PRESET_NAMES[clampi(graphics_preset, 0, GRAPHICS_PRESET_NAMES.size() - 1)]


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
			environment.ssr_enabled = ssr
	# The sun's shadow reach follows the shadow quality.
	var sun := scene.get_node_or_null(^"Sun") as DirectionalLight3D
	if sun:
		sun.directional_shadow_max_distance = SHADOW_DISTANCES[clampi(shadow_quality, 0, SHADOW_DISTANCES.size() - 1)]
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
			# Arrows keep d-pad hints short ("LT+D-pad →" for In).
			JOY_BUTTON_DPAD_UP: return "D-pad ↑"
			JOY_BUTTON_DPAD_DOWN: return "D-pad ↓"
			JOY_BUTTON_DPAD_LEFT: return "D-pad ←"
			JOY_BUTTON_DPAD_RIGHT: return "D-pad →"
			JOY_BUTTON_TOUCHPAD: return "Touchpad"
			JOY_BUTTON_MISC1: return "Share"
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


## Compact mouse names for hints and key caps (the menu keeps the long ones).
const _MOUSE_SHORT := {
	MOUSE_BUTTON_LEFT: "LMB",
	MOUSE_BUTTON_RIGHT: "RMB",
	MOUSE_BUTTON_MIDDLE: "MMB",
	MOUSE_BUTTON_WHEEL_UP: "Wheel ↑",
	MOUSE_BUTTON_WHEEL_DOWN: "Wheel ↓",
}


## event_label, with short mouse names: hints sit in small key caps.
func short_label(event: InputEvent) -> String:
	if event is InputEventMouseButton:
		var button := (event as InputEventMouseButton).button_index
		if _MOUSE_SHORT.has(button):
			return _MOUSE_SHORT[button]
	return event_label(event)


## First binding of `action` for `device` as text (for hints), or "—".
func action_label(action: StringName, device: int = Device.KEYBOARD_MOUSE) -> String:
	var events := events_for(action, device)
	return event_label(events[0]) if not events.is_empty() else "—"
