extends CanvasLayer
## Pause menu with settings: Layout (the whole control layout drawn for the
## device in use, ControlsOverview), Controls (rebinding per device), Camera,
## Audio, Display, Interface and Multiplayer. Opened with the `menu` action (Esc / Start); pauses the game.
## Built in code so its look stays in one place (see _make_theme).
##
## Rebinding: pick a slot, then press the new input. Esc cancels, Backspace or
## Delete clears the slot. An input already used elsewhere on the same device
## is moved, and the menu says where it was taken from.
##
## Discoverability: every setting has a line saying what it does, shown in a
## strip at the foot of the page for the row under the mouse or the focus.
## Controller navigation: the focused row lights up as a whole (not just its
## small control), and the open page's nav button reads differently from the
## focused one (filled vs outlined).

const COLOR_TEXT := Color(0.94, 0.96, 1.0)
const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_AURA := Color(0.86, 0.93, 1.0)
const COLOR_WARN := Color(1.0, 0.72, 0.5)
const PANEL_SIZE := Vector2(1040, 680)
const BACKDROP_SHADER := preload("res://shaders/menu_backdrop.gdshader")

## The menu's action list: [group, [[action, label], ...]]. Actions registered
## in code but missing here still appear, under "Other".
## Inputs that are shared or combined say so: an action with no input of its
## own still works through the one named in its label.
const CATALOG := [
	["Movement", [
		["move_forward", "Move forward"], ["move_back", "Move back"], ["move_left", "Move left"],
		["move_right", "Move right"], ["jump", "Jump"],
		["dodge", "Step (tap) · sprint (hold)"], ["sprint", "Sprint, own key (optional)"], ["walk", "Walk"]]],
	["Camera", [
		["look_up", "Look up"], ["look_down", "Look down"], ["look_left", "Look left"], ["look_right", "Look right"]]],
	["Combat", [["attack", "Strike"], ["heavy_attack", "Heavy strike (or guard + strike)"],
		["kick", "Kick (guard + kick: axe kick)"], ["grab", "Grab (default: strike + kick)"],
		["guard", "Guard / parry (hold)"], ["lock_on", "Lock on / let go"], ["throw", "Throw held object"]]],
	["Nen", [
		["ren", "Ren (hold)"], ["zetsu", "Zetsu (pad: hold interact)"], ["ten_toggle", "Hold / release Ten"],
		["gyo", "Gyo"], ["en", "En (hold)"], ["ko", "Ko (hold, then strike)"],
		["ken", "Ken (default: guard + Ren)"], ["in", "In (default: guard + Zetsu)"],
		["shu", "Shu (default: guard + Ten)"],
		["ryu_bias_up", "Ryu toward offence (guard held)"], ["ryu_bias_down", "Ryu toward defence (guard held)"]]],
	["Hatsu", [["hatsu", "Use Hatsu (the last move used)"], ["nen_type_cycle", "Change type (debug)"]]],
	["Hatsu range (free training)", [["hatsu_range", "Open / close the Hatsu range"],
		["hatsu_range_prev", "Range: previous design"], ["hatsu_range_next", "Range: next design"],
		["hatsu_range_reset", "Range: reset the numbers"]]],
	["System", [["interact", "Talk / interact / pick up"], ["journal", "Training journal"], ["island_case", "Slip case (on the island)"], ["menu", "Pause menu"],
		["hints_toggle", "Full control list on / off"]]],
]
## Help-strip lines for bindings whose input is shared or combined.
const BINDING_HELP := {
	"dodge": "Tap to aura step where you're moving (no direction: a backstep; in the air: a dash). Hold to sprint.",
	"sprint": "Sprinting is the step key held. Bind a key here only if you want sprint on a key of its own.",
	"grab": "By default strike and kick pressed together grab. A key here grabs on its own.",
	"zetsu": "On a controller, hold interact (d-pad right) to close your nodes; with guard held it is In.",
	"ken": "By default guard and Ren held together. A key here raises Ken on its own.",
	"in": "By default guard + Zetsu. A key here draws In on its own.",
	"shu": "By default guard + Ten. A key here coats a held object on its own.",
	"ko": "Hold to gather aura into one point; strike, kick or heavy releases it into that limb.",
	"heavy_attack": "A slower blow that breaks guards. Guard + strike throws one too.",
	"kick": "Kicks chain after strikes (roundhouse). Guard + kick: axe kick. In the air: stomp.",
	"ryu_bias_up": "With guard held, the wheel (or d-pad up on a controller) shifts aura toward offence.",
	"ryu_bias_down": "With guard held, the wheel (or d-pad down on a controller) shifts aura toward defence.",
	"hatsu": "Uses the move you used last. Each move also has its own input: 1 / 2 / 3, or on a controller hold this and press strike / kick / step. With guard held, this alone steps to the next move, and a move's own input feints it (only the tell, a little aura).",
	"hatsu_select_1": "Casts your Hatsu's first move directly: tap, or hold to charge or aim. With guard held it feints the move instead. With a classic technique it tries a type.",
	"hatsu_select_2": "Casts your Hatsu's second move directly (on a controller: hold Hatsu, then kick).",
	"hatsu_select_3": "Casts your Hatsu's third move directly (on a controller: hold Hatsu, then step).",
	"hatsu_range": "Free training only. Every preset, a random design per type and your own Hatsu to try on targets east of the dojo, with live numbers. Nothing tried there is kept.",
	"hatsu_range_prev": "Steps to the previous design without opening the range (a controller uses LB / RB in the range's panel).",
	"hatsu_range_next": "Steps to the next design without opening the range (a controller uses LB / RB in the range's panel).",
	"hatsu_range_reset": "Clears the range's numbers: casts, hits, damage and AP.",
}

const PAGES := ["Layout", "Controls", "Camera", "Audio", "Display", "Interface", "Multiplayer"]
## Shown in the help strip when no row is under the mouse or focus.
const PAGE_HELP := [
	"Shows the device you last touched: move the mouse or press a controller button to switch. Change any input on the Controls page.",
	"Each action has two slots per device. Pick one with the mouse or the controller, then press the new input. A rebound action shows in light blue; Reset puts it back.",
	"Point at a setting (or move to it with the controller) to see what it does.",
	"Point at a setting (or move to it with the controller) to see what it does.",
	"If the frame rate drops, pick a lower Quality preset, or lower Render scale first, then Anti-aliasing and Ambient occlusion.",
	"Point at a setting (or move to it with the controller) to see what it does.",
	"Host a valley for friends, or join one with the host's address.",
]

var _open := false
var _fade := 0.0
var _resume_capture := false
var _device := Settings.Device.KEYBOARD_MOUSE
var _page := 0

var _backdrop: ColorRect
var _backdrop_material: ShaderMaterial
var _root: Control
var _panel: PanelContainer
var _nav_buttons: Array[Button] = []
var _pages: Array[Control] = []
var _controls_list: VBoxContainer
## The Layout page's drawing.
var _overview: ControlsOverview
var _device_buttons: Array[Button] = []
var _notice: Label
## The strip at the foot of the content: what the focused setting does.
var _help: Label
var _page_help := ""
## Host / join (scripts/net/net_panel.gd) on the Multiplayer page.
var _net_panel: NetPanel
## "Change appearance" (free training only).
var _appearance_button: Button

var _capture_action := &""
var _capture_slot := 0
var _capture_wait := 0.0
var _capture_overlay: Control
var _capture_label: Label
var _capture_title: Label
## What building the menu cost (µs, on its first open; 0 until then).
var build_usec := 0


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Hidden and unbuilt until first opened (see _ensure_built).
	visible = false
	Settings.bindings_changed.connect(_refresh_controls)
	Settings.changed.connect(_refresh_controls)


## Builds the menu the first time it is needed. Building every page costs
## ~110 ms (measured headless), paid by every launch and every `-s` test at
## startup while most sessions never open the menu, so it waits for the
## first open. Nothing reads the pages before then: _refresh_controls skips
## an unbuilt list, and the multiplayer page's NetPanel reads Net's state
## when it is made.
func _ensure_built() -> void:
	if _root:
		return
	var t0 := Time.get_ticks_usec()
	_build()
	build_usec = Time.get_ticks_usec() - t0
	UiSounds.attach(_root)
	_set_visible(false)


## True once the pages exist (after the first open).
func is_built() -> bool:
	return _root != null


func _input(event: InputEvent) -> void:
	if not _capture_action.is_empty():
		_handle_capture(event)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("menu") and not event.is_echo():
		toggle()
		get_viewport().set_input_as_handled()
	elif _open and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## Shrinks the panel to fit a window smaller than it (a small window, or a
## large Interface size), never grows it.
func _fit() -> float:
	var room := get_viewport().get_visible_rect().size
	return clampf(minf(room.x * 0.96 / PANEL_SIZE.x, room.y * 0.94 / PANEL_SIZE.y), 0.4, 1.0)


func _process(delta: float) -> void:
	if not visible and not _open:
		return
	_fade = move_toward(_fade, 1.0 if _open else 0.0, delta * 6.0)
	var eased := 1.0 - pow(1.0 - _fade, 3.0)
	_backdrop_material.set_shader_parameter("fade", eased)
	_root.modulate.a = eased
	_panel.scale = Vector2.ONE * lerpf(0.97, 1.0, eased) * _fit()
	if not _open and _fade <= 0.0 and visible:
		_set_visible(false)
	if _capture_wait > 0.0:
		_capture_wait -= delta


func toggle() -> void:
	if _open:
		close()
	else:
		open()


func open() -> void:
	if _open:
		return
	_ensure_built()
	_open = true
	UiSounds.open()
	_resume_capture = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	_set_visible(true)
	# The bindings list opens on the device in use, like the Layout picture.
	_device = Settings.active_device
	_refresh_controls()
	if _net_panel:
		_net_panel.refresh()
	var store := get_node_or_null(^"/root/Progress")
	_appearance_button.visible = store != null and store.data.sandbox
	_nav_buttons[_page].grab_focus.call_deferred()


func close() -> void:
	if not _open:
		return
	_open = false
	UiSounds.close()
	_end_capture()
	get_tree().paused = false
	Settings.save_settings()
	if _resume_capture:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func is_open() -> bool:
	return _open


func _set_visible(on: bool) -> void:
	visible = on
	_backdrop.visible = on
	_root.visible = on


# --- Construction -----------------------------------------------------------

func _build() -> void:
	_backdrop_material = ShaderMaterial.new()
	_backdrop_material.shader = BACKDROP_SHADER
	_backdrop = ColorRect.new()
	_backdrop.material = _backdrop_material
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	_root = Control.new()
	_root.theme = _make_theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = PANEL_SIZE
	_panel.pivot_offset = PANEL_SIZE * 0.5
	_root.add_child(_panel)
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -PANEL_SIZE.x * 0.5
	_panel.offset_top = -PANEL_SIZE.y * 0.5
	_panel.offset_right = PANEL_SIZE.x * 0.5
	_panel.offset_bottom = PANEL_SIZE.y * 0.5

	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 0)
	_panel.add_child(layout)
	layout.add_child(_build_nav())
	var divider := ColorRect.new()
	divider.color = Color(COLOR_AURA, 0.08)
	divider.custom_minimum_size = Vector2(1, 0)
	layout.add_child(divider)

	var content := MarginContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		content.add_theme_constant_override("margin_" + side, 26)
	layout.add_child(content)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	content.add_child(column)
	var stack := Control.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(stack)
	var rule := ColorRect.new()
	rule.color = Color(COLOR_AURA, 0.08)
	rule.custom_minimum_size = Vector2(0, 1)
	column.add_child(rule)
	_help = Label.new()
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.custom_minimum_size = Vector2(0, 40)
	_help.add_theme_font_size_override("font_size", 14)
	_help.add_theme_color_override("font_color", COLOR_DIM)
	column.add_child(_help)
	_pages = [_build_layout_page(), _build_controls_page(), _build_camera_page(), _build_audio_page(), _build_display_page(), _build_interface_page(),
		_build_multiplayer_page()]
	for page in _pages:
		page.set_anchors_preset(Control.PRESET_FULL_RECT)
		stack.add_child(page)
	_show_page(0)
	_build_capture_overlay()


func _build_nav() -> Control:
	var margin := MarginContainer.new()
	margin.custom_minimum_size = Vector2(230, 0)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)

	var kanji := Label.new()
	kanji.text = "設定"
	var kanji_font := SystemFont.new()
	kanji_font.font_names = PackedStringArray(["Hiragino Mincho ProN", "Hiragino Sans", "Yu Mincho",
		"Noto Serif CJK JP", "Noto Sans CJK JP", "MS Mincho"])
	kanji_font.multichannel_signed_distance_field = true
	kanji.add_theme_font_override("font", kanji_font)
	kanji.add_theme_font_size_override("font_size", 44)
	kanji.add_theme_color_override("font_color", COLOR_AURA)
	column.add_child(kanji)
	var title := Label.new()
	title.text = "PAUSED"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", COLOR_DIM)
	column.add_child(title)
	column.add_child(_spacer(18))

	var resume := _nav_button("Resume")
	resume.pressed.connect(close)
	column.add_child(resume)
	# Free training only: the character creator (CreatorUI) over the game.
	_appearance_button = _nav_button("Change appearance")
	_appearance_button.pressed.connect(func() -> void:
		close()
		CreatorUI.open(Callable()))
	column.add_child(_appearance_button)
	column.add_child(_spacer(10))
	for i in PAGES.size():
		var button := _nav_button(PAGES[i])
		button.toggle_mode = true
		button.pressed.connect(_show_page.bind(i))
		column.add_child(button)
		_nav_buttons.append(button)

	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(filler)
	var quit := _nav_button("Quit game")
	quit.pressed.connect(func() -> void: Settings.save_settings(); get_tree().quit())
	column.add_child(quit)
	return margin


## The control layout as a picture (ControlsOverview), for the device in use.
func _build_layout_page() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	page.add_child(_page_title("Layout", "Every combat and Nen input at a glance."))
	_overview = ControlsOverview.new()
	_overview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(_overview)
	return page


func _build_controls_page() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	page.add_child(_page_title("Controls", "Pick a slot, then press the new input. Esc cancels · Backspace clears."))

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	for device in [Settings.Device.KEYBOARD_MOUSE, Settings.Device.CONTROLLER]:
		var button := Button.new()
		button.text = "Keyboard & mouse" if device == Settings.Device.KEYBOARD_MOUSE else "Controller"
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(170, 34)
		button.pressed.connect(func() -> void: _device = device; _refresh_controls())
		bar.add_child(button)
		_device_buttons.append(button)
	var filler := Control.new()
	filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(filler)
	var reset_all := Button.new()
	reset_all.text = "Reset all to defaults"
	reset_all.pressed.connect(func() -> void: Settings.reset_all_bindings(); _say("All bindings reset."))
	bar.add_child(reset_all)
	page.add_child(bar)

	_notice = Label.new()
	_notice.add_theme_color_override("font_color", COLOR_WARN)
	_notice.add_theme_font_size_override("font_size", 13)
	_notice.custom_minimum_size = Vector2(0, 18)
	page.add_child(_notice)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	_controls_list = VBoxContainer.new()
	_controls_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_controls_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_controls_list)
	return page


func _build_camera_page() -> Control:
	var page := _settings_page("Camera", "How the camera answers your hands.")
	var list: VBoxContainer = page.get_meta("list")
	_slider_row(list, "Mouse sensitivity", "mouse_sensitivity", 0.2, 3.0, 0.05, "%.2f×", 1.0,
		"How far the camera turns for a given mouse movement.")
	_slider_row(list, "Controller look sensitivity", "stick_sensitivity", 0.2, 3.0, 0.05, "%.2f×", 1.0,
		"How fast the camera turns with the right stick held all the way.")
	_check_row(list, "Invert vertical look", "invert_y", "Pushing up looks down, like a flight stick.")
	_slider_row(list, "Field of view", "fov", 50.0, 100.0, 1.0, "%d°", 1.0,
		"How wide the view is. Wider shows more around you; narrower feels closer.")
	_slider_row(list, "Camera shake", "camera_shake", 0.0, 1.5, 0.05, "%d%%", 100.0,
		"Shake and field-of-view kicks on impacts, Ren and Ko. 0% turns them off.")
	_slider_row(list, "Stick deadzone", "stick_deadzone", 0.05, 0.5, 0.01, "%d%%", 100.0,
		"How far a stick must move before it counts. Raise it if the character drifts on its own.")
	return page


func _build_audio_page() -> Control:
	var page := _settings_page("Audio", "How loud each part of the world is.")
	var list: VBoxContainer = page.get_meta("list")
	_slider_row(list, "Master", "volume_master", 0.0, 1.0, 0.01, "%d%%", 100.0, "Everything at once.")
	_slider_row(list, "Effects (aura, combat, footsteps)", "volume_sfx", 0.0, 1.0, 0.01, "%d%%", 100.0,
		"The aura, blows, Hatsu and your own footsteps.")
	_slider_row(list, "Ambience (wind, birds, water)", "volume_ambience", 0.0, 1.0, 0.01, "%d%%", 100.0,
		"The valley around you: wind in the trees, birds, the stream.")
	_slider_row(list, "Music", "volume_music", 0.0, 1.0, 0.01, "%d%%", 100.0, "The score.")
	_slider_row(list, "Menus", "volume_ui", 0.0, 1.0, 0.01, "%d%%", 100.0, "Clicks and chimes in menus and the journal.")
	return page


func _build_display_page() -> Control:
	var page := _settings_page("Display", "Lower these if the frame rate drops.")
	var list: VBoxContainer = page.get_meta("list")
	_option_row(list, "Window", "window_mode", ["Windowed", "Fullscreen", "Exclusive fullscreen"],
		"Exclusive fullscreen can be smoother but is slower to switch away from.")
	_check_row(list, "Vertical sync", "vsync", "Matches frames to the screen to stop tearing. Adds a little input delay.")
	var caps: Array = []
	for cap in Settings.FPS_CAPS:
		caps.append("Unlimited" if cap == 0 else "%d fps" % cap)
	_option_row(list, "Frame rate limit", "fps_cap", caps, "Caps the frame rate to save power and heat.")
	# Graphics quality: a preset, or each option by hand (then it reads Custom).
	list.add_child(_group_header("Graphics"))
	_preset_row(list)
	_graphics_slider_row(list, "Render scale", "render_scale", 0.5, 1.0, 0.05, "%d%%", 100.0,
		"Draws the world at a lower resolution and upscales it. The biggest speed-up; the HUD stays sharp.")
	_graphics_option_row(list, "Upscaler", "upscaler", ["FSR 1 (sharp)", "FSR 2 (temporal)"],
		"FSR 1 sharpens a lower render scale frame by frame. FSR 2 rebuilds detail over several frames and smooths edges itself (MSAA is then off); fast motion can smear a little.")
	_graphics_option_row(list, "Anti-aliasing (MSAA)", "msaa", ["Off", "2×", "4×", "8×"], "Smooths jagged edges. Higher costs more.")
	_graphics_option_row(list, "Shadow quality", "shadow_quality", Settings.QUALITY_NAMES,
		"Sharpness of the sun's shadows and how far they reach.")
	_graphics_check_row(list, "Ambient occlusion", "ssao", "Soft contact shadows in corners and under things. Costly on older hardware.")
	_graphics_option_row(list, "Ambient occlusion quality", "ssao_quality", ["Low", "Medium", "High"],
		"More samples: smoother, steadier contact shadows. Medium and up also smooth the glow.")
	_graphics_check_row(list, "Glow", "glow", "Bloom around bright light and the aura.")
	_graphics_check_row(list, "Screen-space reflections", "ssr", "The sky and lanterns mirrored in wet stone and puddles.")
	_graphics_option_row(list, "Vegetation", "vegetation_quality", Settings.QUALITY_NAMES,
		"How far the grass reaches and how thick it grows, and how far trees keep their full detail and shadows.")
	_graphics_option_row(list, "Aura detail", "aura_quality", Settings.QUALITY_NAMES,
		"Layers of the aura's shroud and the detail of its flame. Lower helps most when many Nen users fight close to the camera.")
	_graphics_option_row(list, "Effects", "effects_quality", Settings.QUALITY_NAMES,
		"Particles in Hatsu, dust, rain and spray.")
	_graphics_option_row(list, "Fog and mist", "fog_quality", Settings.QUALITY_NAMES,
		"Banks of morning mist, the haze in the distance and the stars' detail.")
	# The valley's day and weather (WorldTime, WorldWeather).
	list.add_child(_group_header("World"))
	_option_row(list, "Time of day", "time_of_day", ["Cycle", "Fixed dawn", "Fixed noon", "Fixed dusk", "Fixed night"],
		"Let the day pass (sunrise, noon, dusk, a moonlit night), or keep one time. The lanterns light at dusk.")
	_option_row(list, "Day length", "day_length", ["12 minutes", "24 minutes", "48 minutes", "96 minutes"],
		"Real minutes for a whole day and night when the time of day cycles.")
	_option_row(list, "Weather", "weather", ["Changing", "Clear", "Overcast", "Light rain", "Mist"],
		"Changing weather turns over every few minutes: cloud, light rain, a morning mist, gusts of wind.")
	return page


func _build_interface_page() -> Control:
	var page := _settings_page("Interface", "The HUD and how inputs are named.")
	var list: VBoxContainer = page.get_meta("list")
	_slider_row(list, "Interface size", "ui_scale", 0.75, 1.6, 0.05, "%d%%", 100.0,
		"Size of all text and menus: settings, dialogue, hints and the HUD. Already matched to your screen's pixel density at 100%.", false)
	_slider_row(list, "HUD scale", "hud_scale", 1.0, 1.8, 0.05, "%d%%", 100.0,
		"Size of the aura, technique and type panels, on top of the interface size. On small screens they shrink to fit anyway.")
	_option_row(list, "Controller button names", "glyphs", ["Xbox", "PlayStation", "Nintendo"],
		"How buttons are named in hints and dialogue when you play with a controller.")
	_check_row(list, "Show control hints", "show_control_hints",
		"The key hints at the top of the screen. They show what matters right now; %s opens the full list." % Settings.hint(&"hints_toggle", "F1"))
	_check_row(list, "Full control list", "hints_expanded",
		"List every control at once instead of only what matters right now.")
	return page


## Multiplayer: host or join a free-training valley (Net autoload).
func _build_multiplayer_page() -> Control:
	var page := _settings_page("Multiplayer", "Train in the same valley with friends (up to eight, the host sets the cap). Games on your network are listed; join any other by address.")
	var list: VBoxContainer = page.get_meta("list")
	_net_panel = NetPanel.new()
	_net_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(_net_panel)
	return page


func _build_capture_overlay() -> void:
	_capture_overlay = ColorRect.new()
	(_capture_overlay as ColorRect).color = Color(0.02, 0.03, 0.05, 0.82)
	_capture_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_capture_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_capture_overlay.visible = false
	_root.add_child(_capture_overlay)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(520, 0)
	card.add_theme_stylebox_override("panel", _box(Color(0.06, 0.07, 0.10, 0.98), 14, Color(COLOR_AURA, 0.35), Vector2(32, 28)))
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_capture_overlay.add_child(center)
	center.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	card.add_child(column)
	_capture_title = Label.new()
	_capture_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_capture_title.add_theme_font_size_override("font_size", 28)
	column.add_child(_capture_title)
	_capture_label = Label.new()
	_capture_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_capture_label.add_theme_font_size_override("font_size", 18)
	_capture_label.add_theme_color_override("font_color", COLOR_AURA)
	column.add_child(_capture_label)
	var hint := Label.new()
	hint.text = "Esc cancels  ·  Backspace clears this slot"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", COLOR_DIM)
	column.add_child(hint)


# --- Controls page ------------------------------------------------------------

func _refresh_controls() -> void:
	if _controls_list == null:
		return
	for i in _device_buttons.size():
		_device_buttons[i].button_pressed = i == _device
	for child in _controls_list.get_children():
		child.queue_free()
	var listed := {}
	for group: Array in _catalog():
		var rows: Array = []
		for entry: Array in group[1]:
			var action := StringName(entry[0])
			if not InputMap.has_action(action):
				continue
			listed[action] = true
			rows.append(entry)
		if rows.is_empty():
			continue
		_controls_list.add_child(_group_header(group[0]))
		for entry: Array in rows:
			_controls_list.add_child(_binding_row(StringName(entry[0]), entry[1]))
	var others: Array = []
	for action in Settings.bindable_actions():
		if not listed.has(action):
			others.append(action)
	if not others.is_empty():
		_controls_list.add_child(_group_header("Other"))
		for action: StringName in others:
			_controls_list.add_child(_binding_row(action, str(action).capitalize()))


## CATALOG plus the "try another category" keys, named after the categories.
func _catalog() -> Array:
	var catalog := CATALOG.duplicate(true)
	for group: Array in catalog:
		if group[0] == "Hatsu":
			var entries: Array = group[1]
			for i in NenType.LIST_ORDER.size():
				var label := "Try %s" % NenType.CATEGORY_NAMES[NenType.LIST_ORDER[i]]
				if i < HatsuParts.MAX_MOVES:
					label = "Cast move %d · %s" % [i + 1, label.to_lower()]
				entries.insert(entries.size() - 1, ["hatsu_select_%d" % (i + 1), label])
	return catalog


func _binding_row(action: StringName, label_text: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label := Label.new()
	label.text = label_text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# A long label shortens with an ellipsis instead of widening the page.
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.add_theme_color_override("font_color", COLOR_TEXT if Settings.is_default(action) else COLOR_AURA)
	row.add_child(label)
	var help: String = BINDING_HELP.get(String(action), "")
	if not help.is_empty():
		label.mouse_entered.connect(_set_help.bind(help))
		label.mouse_exited.connect(_set_help.bind(""))
	var events := Settings.events_for(action, _device)
	for slot in Settings.SLOTS:
		var button := Button.new()
		button.custom_minimum_size = Vector2(190, 32)
		button.clip_text = true
		if slot < events.size():
			button.text = Settings.event_label(events[slot])
		else:
			button.text = "—"
			button.add_theme_color_override("font_color", Color(COLOR_DIM, 0.6))
		button.pressed.connect(_begin_capture.bind(action, slot, label_text))
		if not help.is_empty():
			button.focus_entered.connect(_set_help.bind(help))
			button.focus_exited.connect(_set_help.bind(""))
			button.mouse_entered.connect(_set_help.bind(help))
			button.mouse_exited.connect(_set_help.bind(""))
		row.add_child(button)
	var reset := Button.new()
	reset.text = "Reset"
	reset.custom_minimum_size = Vector2(64, 32)
	reset.disabled = Settings.is_default(action)
	reset.pressed.connect(func() -> void: Settings.reset_action(action))
	row.add_child(reset)
	return row


func _group_header(text: String) -> Control:
	var box := VBoxContainer.new()
	box.add_child(_spacer(8))
	var label := Label.new()
	label.text = text.to_upper()
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", COLOR_DIM)
	box.add_child(label)
	return box


func _begin_capture(action: StringName, slot: int, label_text: String) -> void:
	_capture_action = action
	_capture_slot = slot
	_capture_wait = 0.15
	var what := "a key or mouse button" if _device == Settings.Device.KEYBOARD_MOUSE else "a button, trigger or stick direction"
	_capture_title.text = label_text
	_capture_label.text = "Press %s" % what
	_capture_overlay.visible = true


func _end_capture() -> void:
	_capture_action = &""
	if _capture_overlay:
		_capture_overlay.visible = false


func _handle_capture(event: InputEvent) -> void:
	if _capture_wait > 0.0:
		return
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var key := event as InputEventKey
		var code := key.physical_keycode
		if code == KEY_ESCAPE and _capture_action != &"menu":
			_end_capture()
			return
		if code == KEY_BACKSPACE or code == KEY_DELETE:
			Settings.unbind(_capture_action, _device, _capture_slot)
			_end_capture()
			return
		if _device == Settings.Device.KEYBOARD_MOUSE:
			var clean := InputEventKey.new()
			clean.physical_keycode = code
			_commit(clean)
		return
	if _device == Settings.Device.KEYBOARD_MOUSE and event is InputEventMouseButton and event.is_pressed():
		var clean_mouse := InputEventMouseButton.new()
		clean_mouse.button_index = (event as InputEventMouseButton).button_index
		_commit(clean_mouse)
	elif _device == Settings.Device.CONTROLLER and event is InputEventJoypadButton and event.is_pressed():
		var clean_button := InputEventJoypadButton.new()
		clean_button.button_index = (event as InputEventJoypadButton).button_index
		_commit(clean_button)
	elif _device == Settings.Device.CONTROLLER and event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if absf(motion.axis_value) > 0.6:
			var clean_axis := InputEventJoypadMotion.new()
			clean_axis.axis = motion.axis
			clean_axis.axis_value = signf(motion.axis_value)
			_commit(clean_axis)


func _commit(event: InputEvent) -> void:
	var action := _capture_action
	_end_capture()
	var displaced := Settings.bind(action, _capture_slot, event)
	if displaced.is_empty():
		_say("")
	else:
		var names := PackedStringArray()
		for other in displaced:
			names.append(_label_for(other))
		_say("%s was also bound to %s; it has been moved here." % [Settings.event_label(event), ", ".join(names)])


func _label_for(action: StringName) -> String:
	for group: Array in _catalog():
		for entry: Array in group[1]:
			if StringName(entry[0]) == action:
				return entry[1]
	return str(action).capitalize()


func _say(text: String) -> void:
	_notice.text = text


## The help strip: `text`, or the page's own line when empty.
func _set_help(text: String) -> void:
	if _help:
		_help.text = text if not text.is_empty() else _page_help


## Lights the row (`holder`) while `control` has the focus or the mouse, and
## shows `help` in the strip.
func _watch(control: Control, holder: PanelContainer, help: String) -> void:
	var lit := func(on: bool) -> void:
		holder.add_theme_stylebox_override("panel", _row_box(on or control.has_focus()))
		_set_help(help if on or control.has_focus() else "")
	control.focus_entered.connect(lit.bind(true))
	control.focus_exited.connect(lit.bind(false))
	control.mouse_entered.connect(lit.bind(true))
	control.mouse_exited.connect(lit.bind(false))
	holder.mouse_entered.connect(lit.bind(true))
	holder.mouse_exited.connect(lit.bind(false))


func _row_box(lit: bool) -> StyleBoxFlat:
	var box := _box(Color(COLOR_AURA, 0.07) if lit else Color(1, 1, 1, 0.0), 8,
		Color(COLOR_AURA, 0.45) if lit else Color(0, 0, 0, 0), Vector2(12, 4))
	if lit:
		box.border_width_top = 0
		box.border_width_right = 0
		box.border_width_bottom = 0
		box.border_width_left = 3
	return box


# --- Generic rows -------------------------------------------------------------

func _settings_page(title: String, subtitle: String) -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	page.add_child(_page_title(title, subtitle))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	page.set_meta("list", list)
	return page


func _page_title(title: String, subtitle: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var heading := Label.new()
	heading.text = title
	heading.add_theme_font_size_override("font_size", 26)
	box.add_child(heading)
	var sub := Label.new()
	sub.text = subtitle
	sub.add_theme_color_override("font_color", COLOR_DIM)
	sub.add_theme_font_size_override("font_size", 13)
	box.add_child(sub)
	return box


func _row(list: VBoxContainer, label_text: String) -> HBoxContainer:
	var holder := PanelContainer.new()
	holder.add_theme_stylebox_override("panel", _row_box(false))
	holder.mouse_filter = Control.MOUSE_FILTER_PASS
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.custom_minimum_size = Vector2(0, 36)
	var label := Label.new()
	label.text = label_text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	holder.add_child(row)
	list.add_child(holder)
	return row


## `display_scale` multiplies the value for its readout (0.85 -> "85%").
func _slider_row(list: VBoxContainer, label_text: String, property: String, low: float, high: float,
		step: float, format: String, display_scale := 1.0, help := "", live := true) -> void:
	var row := _row(list, label_text)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.custom_minimum_size = Vector2(300, 24)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value = Settings.get(property)
	var readout := Label.new()
	readout.custom_minimum_size = Vector2(70, 0)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.add_theme_color_override("font_color", COLOR_AURA)
	var show := func(value: float) -> void:
		var shown := value * display_scale
		readout.text = format % (roundi(shown) if format.contains("%d") else shown)
	show.call(slider.value)
	# A slider that resizes the menu itself applies on release: applied live,
	# the slider would slide out from under the mouse while it is dragged.
	var dragging := [false]
	slider.drag_started.connect(func() -> void: dragging[0] = true)
	slider.drag_ended.connect(func(_changed: bool) -> void:
		dragging[0] = false
		if not live and not is_equal_approx(float(Settings.get(property)), slider.value):
			Settings.set(property, slider.value)
			Settings.apply_all())
	slider.value_changed.connect(func(value: float) -> void:
		show.call(value)
		if live or not dragging[0]:
			Settings.set(property, value)
			Settings.apply_all())
	row.add_child(slider)
	row.add_child(readout)
	_watch(slider, row.get_parent(), help)


func _check_row(list: VBoxContainer, label_text: String, property: String, help := "") -> void:
	var row := _row(list, label_text)
	var check := CheckButton.new()
	check.button_pressed = Settings.get(property)
	check.toggled.connect(func(on: bool) -> void:
		Settings.set(property, on)
		Settings.apply_all())
	row.add_child(check)
	_watch(check, row.get_parent(), help)
	# Also changed outside the menu (the hints key).
	Settings.changed.connect(func() -> void: check.set_pressed_no_signal(bool(Settings.get(property))))


func _option_row(list: VBoxContainer, label_text: String, property: String, options: Array, help := "") -> void:
	var row := _row(list, label_text)
	var picker := OptionButton.new()
	picker.custom_minimum_size = Vector2(240, 34)
	for option: String in options:
		picker.add_item(option)
	picker.selected = int(Settings.get(property))
	picker.item_selected.connect(func(index: int) -> void:
		Settings.set(property, index)
		Settings.apply_all())
	row.add_child(picker)
	_watch(picker, row.get_parent(), help)


## The graphics preset: picking one sets every graphics option; moving an
## option by hand turns it to Custom.
func _preset_row(list: VBoxContainer) -> void:
	var row := _row(list, "Quality preset")
	var picker := OptionButton.new()
	picker.custom_minimum_size = Vector2(240, 34)
	for option: String in Settings.GRAPHICS_PRESET_NAMES:
		picker.add_item(option)
	picker.selected = int(Settings.graphics_preset)
	picker.item_selected.connect(func(index: int) -> void:
		if index < Settings.GraphicsPreset.CUSTOM:
			Settings.apply_preset(index)
		else:
			picker.select(Settings.matching_preset()))
	Settings.changed.connect(func() -> void: picker.select(int(Settings.graphics_preset)))
	row.add_child(picker)
	_watch(picker, row.get_parent(), "Low suits integrated graphics; High is the look the valley was made for; Ultra adds reach, sharper shadows and reflections. Change any option below to make your own.")


func _graphics_option_row(list: VBoxContainer, label_text: String, property: String, options: Array, help := "") -> void:
	var row := _row(list, label_text)
	var picker := OptionButton.new()
	picker.custom_minimum_size = Vector2(240, 34)
	for option: String in options:
		picker.add_item(option)
	picker.selected = int(Settings.get(property))
	picker.item_selected.connect(func(index: int) -> void: Settings.set_graphics_option(property, index))
	Settings.changed.connect(func() -> void:
		if picker.selected != int(Settings.get(property)):
			picker.select(int(Settings.get(property))))
	row.add_child(picker)
	_watch(picker, row.get_parent(), help)


func _graphics_check_row(list: VBoxContainer, label_text: String, property: String, help := "") -> void:
	var row := _row(list, label_text)
	var check := CheckButton.new()
	check.button_pressed = Settings.get(property)
	check.toggled.connect(func(on: bool) -> void: Settings.set_graphics_option(property, on))
	row.add_child(check)
	_watch(check, row.get_parent(), help)
	Settings.changed.connect(func() -> void: check.set_pressed_no_signal(bool(Settings.get(property))))


func _graphics_slider_row(list: VBoxContainer, label_text: String, property: String, low: float, high: float,
		step: float, format: String, display_scale := 1.0, help := "") -> void:
	var row := _row(list, label_text)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.custom_minimum_size = Vector2(300, 24)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value = Settings.get(property)
	var readout := Label.new()
	readout.custom_minimum_size = Vector2(70, 0)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.add_theme_color_override("font_color", COLOR_AURA)
	var show := func(value: float) -> void:
		readout.text = format % (roundi(value * display_scale) if format.contains("%d") else value * display_scale)
	show.call(slider.value)
	slider.value_changed.connect(func(value: float) -> void:
		show.call(value)
		Settings.set_graphics_option(property, value))
	Settings.changed.connect(func() -> void:
		var value := float(Settings.get(property))
		if not is_equal_approx(slider.value, value):
			slider.set_value_no_signal(value)
			show.call(value))
	row.add_child(slider)
	row.add_child(readout)
	_watch(slider, row.get_parent(), help)


func _nav_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0, 38)
	return button


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	return spacer


func _show_page(index: int) -> void:
	_ensure_built()
	_page = index
	for i in _pages.size():
		_pages[i].visible = i == index
	for i in _nav_buttons.size():
		_nav_buttons[i].button_pressed = i == index
	_say("")
	_page_help = PAGE_HELP[index] if index < PAGE_HELP.size() else ""
	_set_help("")


# --- Theme --------------------------------------------------------------------

func _box(color: Color, radius: int, border := Color(0, 0, 0, 0), padding := Vector2(12, 6)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	if border.a > 0.0:
		box.border_color = border
		box.set_border_width_all(1)
	box.content_margin_left = padding.x
	box.content_margin_right = padding.x
	box.content_margin_top = padding.y
	box.content_margin_bottom = padding.y
	return box


func _make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 16
	theme.set_stylebox("panel", "PanelContainer", _box(Color(0.05, 0.06, 0.09, 0.94), 14, Color(COLOR_AURA, 0.14), Vector2.ZERO))
	theme.set_color("font_color", "Label", COLOR_TEXT)

	theme.set_stylebox("normal", "Button", _box(Color(1, 1, 1, 0.04), 8))
	theme.set_stylebox("hover", "Button", _box(Color(1, 1, 1, 0.10), 8))
	theme.set_stylebox("pressed", "Button", _box(Color(COLOR_AURA, 0.20), 8, Color(COLOR_AURA, 0.35)))
	theme.set_stylebox("hover_pressed", "Button", _box(Color(COLOR_AURA, 0.24), 8, Color(COLOR_AURA, 0.45)))
	theme.set_stylebox("disabled", "Button", _box(Color(1, 1, 1, 0.015), 8))
	# Focus (keyboard / controller) is a bright double-weight outline; the open
	# page (pressed) is a fill. The two never look alike.
	var focus := _box(Color(COLOR_AURA, 0.06), 8, Color(COLOR_AURA, 0.95))
	focus.set_border_width_all(2)
	focus.expand_margin_left = 2
	focus.expand_margin_right = 2
	focus.expand_margin_top = 2
	focus.expand_margin_bottom = 2
	theme.set_stylebox("focus", "Button", focus)
	theme.set_color("font_color", "Button", COLOR_TEXT)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color(COLOR_DIM, 0.35))

	for type in ["OptionButton", "CheckButton"]:
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			theme.set_stylebox(state, type, theme.get_stylebox(state, "Button"))
		theme.set_color("font_color", type, COLOR_TEXT)
	theme.set_stylebox("panel", "PopupMenu", _box(Color(0.07, 0.08, 0.11, 0.98), 8, Color(COLOR_AURA, 0.14), Vector2(6, 6)))
	theme.set_stylebox("hover", "PopupMenu", _box(Color(COLOR_AURA, 0.14), 6))
	theme.set_color("font_color", "PopupMenu", COLOR_TEXT)

	var track := _box(Color(1, 1, 1, 0.08), 3, Color(0, 0, 0, 0), Vector2(0, 3))
	var fill := _box(Color(COLOR_AURA, 0.55), 3, Color(0, 0, 0, 0), Vector2(0, 3))
	theme.set_stylebox("slider", "HSlider", track)
	theme.set_stylebox("grabber_area", "HSlider", fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", _box(Color(COLOR_AURA, 0.8), 3, Color(0, 0, 0, 0), Vector2(0, 3)))
	theme.set_stylebox("focus", "HSlider", StyleBoxEmpty.new())

	var bar := _box(Color(1, 1, 1, 0.03), 4, Color(0, 0, 0, 0), Vector2(2, 2))
	var grabber := _box(Color(1, 1, 1, 0.16), 4, Color(0, 0, 0, 0), Vector2(2, 2))
	theme.set_stylebox("scroll", "VScrollBar", bar)
	theme.set_stylebox("grabber", "VScrollBar", grabber)
	theme.set_stylebox("grabber_highlight", "VScrollBar", _box(Color(1, 1, 1, 0.26), 4, Color(0, 0, 0, 0), Vector2(2, 2)))
	theme.set_stylebox("grabber_pressed", "VScrollBar", _box(Color(COLOR_AURA, 0.4), 4, Color(0, 0, 0, 0), Vector2(2, 2)))
	return theme
