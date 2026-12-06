class_name StartScreen
extends CanvasLayer
## The title over the live valley: the world keeps moving behind a soft blur
## (the pause menu's backdrop), the camera drifting slowly over the compound.
## Begin apprenticeship / Continue (with a story save) / Free training
## (everything unlocked) / Fudajima (the Isle of Slips, free play) /
## Appearance / Settings / Quit. Styled like the pause
## menu. The first Begin opens the character creator (CreatorUI) first.

const COLOR_TEXT := Color(0.94, 0.96, 1.0)
const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_AURA := Color(0.86, 0.93, 1.0)
const BACKDROP_SHADER := preload("res://shaders/menu_backdrop.gdshader")
const KANJI_FONTS := ["Hiragino Mincho ProN", "Hiragino Sans", "Yu Mincho", "Noto Serif CJK JP", "Noto Sans CJK JP", "MS Mincho"]
## Where the player waits, at the gate looking in, while the title shows.
const VIEW_FROM := Vector3(2.0, 0, 31.0)

var director: StoryDirector

var _backdrop_material: ShaderMaterial
var _root: Control
var _panel: PanelContainer
var _buttons: Array[Button] = []
var _begin: Button
var _confirm_begin := false
var _fade := 0.0
var _closing := false
var _time := 0.0
var _player: Player
## Multiplayer: the host / join panel beside the menu (built on first use).
var _net_panel: PanelContainer
## The open character creator, if any.
var _creator: CreatorUI


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = director.player
	_build()
	_hold_world()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_buttons[0].grab_focus.call_deferred()
	# Back from Fudajima by ferry: no title, straight into free training (the
	# ValleyPier stands the player on its landing stage).
	var island := get_node_or_null(^"/root/Island")
	if island and bool(island.get(&"arriving_from_island")):
		_choose.call_deferred("island_return")


func _hold_world() -> void:
	_player.teleport(VIEW_FROM, PI)
	director.lock_player()
	_player.nen.read_input = false
	var hud := get_tree().current_scene.get_node_or_null(^"HUD") as CanvasItem
	if hud:
		hud.visible = false


func _process(delta: float) -> void:
	_time += delta
	_fade = move_toward(_fade, 0.0 if _closing else 1.0, delta * (2.5 if _closing else 1.2))
	var eased := _fade * _fade * (3.0 - 2.0 * _fade)
	_backdrop_material.set_shader_parameter("fade", eased)
	_root.modulate.a = eased
	_panel.position.x = 72.0 - (1.0 - eased) * 24.0
	if not _closing:
		# A slow drift over the compound, looking north from the gate.
		var rig := _player.camera_rig
		rig.set_view(deg_to_rad(8.0) + sin(_time * 0.05) * 0.25, deg_to_rad(-14.0 + 3.0 * sin(_time * 0.07)))
		rig.distance = 7.5
		# Other systems may show the HUD again (unlock reveals, autoload state).
		var hud := get_tree().current_scene.get_node_or_null(^"HUD") as CanvasItem
		if hud:
			hud.visible = false
	elif _fade <= 0.0:
		queue_free()


func _input(event: InputEvent) -> void:
	if _closing or _creator:
		return
	# The title owns Esc: there is nothing to pause yet.
	if event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()


func _choose(action: String) -> void:
	if _closing:
		return
	if action == "begin" and director.has_saved_story() and not _confirm_begin:
		_confirm_begin = true
		_begin.text = "Start over? Your apprenticeship will be lost"
		_begin.add_theme_color_override("font_color", Color(1.0, 0.72, 0.5))
		return
	if action == "settings":
		SettingsMenu.open()
		return
	# The first apprenticeship starts with the character creator.
	if action == "begin" and not AppearanceStore.has_saved():
		_open_creator(true)
		return
	if action == "appearance":
		_open_creator(false)
		return
	if action == "together":
		_toggle_net_panel()
		return
	if action == "quit":
		get_tree().quit()
		return
	StorySounds.play(&"choose", -8.0)
	_closing = true
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for button in _buttons:
		button.disabled = true
	director.free_player()
	_player.camera_rig.distance = 4.2
	var hud := get_tree().current_scene.get_node_or_null(^"HUD") as CanvasItem
	if hud:
		hud.visible = true
	match action:
		"begin":
			director.begin_apprenticeship()
		"continue":
			director.continue_story()
		"free":
			_player.teleport(Vector3.ZERO, PI)
			_player.camera_rig.set_view(0.0, deg_to_rad(-15))
			director.start_free_training()
		"island_return":
			director.start_free_training()
		"island":
			# Fudajima is free play: the crossing starts from free training.
			director.start_free_training()
			# Bound to the Island autoload, not to this screen: the title frees
			# itself (0.4 s) before the fade ends (0.9 s), and a callable on a
			# freed object is silently invalid, which left the screen black.
			IslandFade.fade_out(get_tree().current_scene,
				Callable(get_node(^"/root/Island"), &"go_to_island"))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The character creator (CreatorUI) over the title. Opened first time from
## Begin apprenticeship, which then carries on once the look is chosen.
func _open_creator(then_begin: bool) -> void:
	if _creator and is_instance_valid(_creator):
		return
	var done := func(_look: Appearance, accepted: bool) -> void:
		_creator = null
		if accepted and then_begin:
			_choose("begin")
		else:
			_begin.grab_focus.call_deferred()
	_creator = CreatorUI.open(done, then_begin)


## Multiplayer: hosting or joining drops into free training first (the
## session is free training only), then Net connects.
func _toggle_net_panel() -> void:
	if _net_panel:
		_net_panel.visible = not _net_panel.visible
		return
	_net_panel = PanelContainer.new()
	_net_panel.custom_minimum_size = Vector2(440, 0)
	_root.add_child(_net_panel)
	_net_panel.position = Vector2(72 + 420 + 24, _panel.position.y)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 26)
	_net_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var title := Label.new()
	title.text = "PLAY TOGETHER"
	title.add_theme_font_size_override("font_size", 18)
	column.add_child(title)
	var hint := Label.new()
	hint.text = "Up to four players in the same valley (the host may allow more)."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", COLOR_DIM)
	column.add_child(hint)
	var panel := NetPanel.new()
	panel.compact = true
	panel.ignore_gate = true
	panel.about_to_connect.connect(func() -> void: _choose("free"))
	column.add_child(panel)


# --- Construction ------------------------------------------------------------------

func _build() -> void:
	_backdrop_material = ShaderMaterial.new()
	_backdrop_material.shader = BACKDROP_SHADER
	_backdrop_material.set_shader_parameter("blur_lod", 1.6)
	_backdrop_material.set_shader_parameter("darken", 0.62)
	var backdrop := ColorRect.new()
	backdrop.material = _backdrop_material
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	_root = Control.new()
	_root.theme = _make_theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(420, 0)
	_root.add_child(_panel)
	var view := get_viewport().get_visible_rect().size
	_panel.position = Vector2(72, view.y * 0.5 - 260)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 30)
	_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	var kanji := Label.new()
	kanji.text = "念"
	var kanji_font := SystemFont.new()
	kanji_font.font_names = PackedStringArray(KANJI_FONTS)
	kanji_font.multichannel_signed_distance_field = true
	kanji.add_theme_font_override("font", kanji_font)
	kanji.add_theme_font_size_override("font_size", 92)
	kanji.add_theme_color_override("font_color", COLOR_AURA)
	column.add_child(kanji)
	var title := Label.new()
	title.text = "NEN WORLD"
	title.add_theme_font_size_override("font_size", 22)
	column.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "The valley of still water"
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", COLOR_DIM)
	column.add_child(subtitle)
	column.add_child(_spacer(22))

	_begin = _button("Begin apprenticeship  ·  single-player", "begin", column)
	if director.has_saved_story():
		_button("Continue", "continue", column)
	_button("Free training  ·  everything unlocked", "free", column)
	_button("Fudajima  ·  the Isle of Slips", "island", column)
	_button("Play together  ·  LAN or internet", "together", column)
	_button("Appearance", "appearance", column)
	column.add_child(_spacer(12))
	_button("Settings", "settings", column)
	_button("Quit", "quit", column)
	column.add_child(_spacer(10))
	var foot := Label.new()
	foot.text = "An original story inspired by the idea of Nen."
	foot.add_theme_font_size_override("font_size", 12)
	foot.add_theme_color_override("font_color", Color(COLOR_DIM, 0.7))
	column.add_child(foot)


func _button(text: String, action: String, parent: Control) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0, 42)
	button.pressed.connect(_choose.bind(action))
	parent.add_child(button)
	_buttons.append(button)
	return button


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	return spacer


func _make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 17
	theme.set_stylebox("panel", "PanelContainer", _box(Color(0.05, 0.06, 0.09, 0.82), 14, Color(COLOR_AURA, 0.14), Vector2.ZERO))
	theme.set_color("font_color", "Label", COLOR_TEXT)
	theme.set_stylebox("normal", "Button", _box(Color(1, 1, 1, 0.04), 8))
	theme.set_stylebox("hover", "Button", _box(Color(1, 1, 1, 0.10), 8))
	theme.set_stylebox("pressed", "Button", _box(Color(COLOR_AURA, 0.20), 8, Color(COLOR_AURA, 0.35)))
	theme.set_stylebox("disabled", "Button", _box(Color(1, 1, 1, 0.015), 8))
	# Focus reads the same as in the pause menu: a bright double-weight outline.
	var focus := _box(Color(COLOR_AURA, 0.06), 8, Color(COLOR_AURA, 0.95))
	focus.set_border_width_all(2)
	focus.expand_margin_left = 2
	focus.expand_margin_right = 2
	focus.expand_margin_top = 2
	focus.expand_margin_bottom = 2
	theme.set_stylebox("focus", "Button", focus)
	theme.set_color("font_color", "Button", COLOR_TEXT)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_focus_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color(COLOR_DIM, 0.35))
	return theme


func _box(color: Color, radius: int, border := Color(0, 0, 0, 0), padding := Vector2(14, 6)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.content_margin_left = padding.x
	box.content_margin_right = padding.x
	box.content_margin_top = padding.y
	box.content_margin_bottom = padding.y
	if border.a > 0.0:
		box.border_color = border
		box.set_border_width_all(1)
	return box
