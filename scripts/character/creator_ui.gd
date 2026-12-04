class_name CreatorUI
extends CanvasLayer
## The character creator: a turntable of your character in a lit studio (its
## own little world in a SubViewport, so it works over the title, a paused
## game or anything else), and a panel of categories: Name, Body, Head & hair,
## Outfit, Colours. Every change shows at once on the turntable, with the
## camera moving in for the head. Randomise (whole look, or one category),
## Undo, and preview poses (idle, walk, Ren, fighting stance) with or without
## the aura, to check how clothes and hair move and how the aura sits.
##
##   CreatorUI.open(on_finished: Callable(look: Appearance, accepted: bool),
##                  first_time := false) -> CreatorUI
##
## Done saves the look (AppearanceStore.commit), which re-dresses the player
## and tells the other players. The game is paused while it is open.
##
## Keyboard / mouse: click or arrow keys, drag the stage to turn, wheel to
## zoom, Q / E category, R randomise, Ctrl+Z undo, Ctrl+Enter done, Esc cancel.
## Controller: d-pad / stick to move and change, LB / RB category, right stick
## turns, Y randomise, Back undo, Start done, B cancel.

signal finished(look: Appearance, accepted: bool)

const MODEL := preload("res://assets/characters/xbot/xbot.glb")
const CATEGORIES := ["Name", "Body", "Head & hair", "Outfit", "Colours"]
## Which Appearance.randomize_category each page shuffles.
const SHUFFLE := ["", "body", "head", "outfit", "colours"]
const POSES := [["idle", "Stand"], ["walk", "Walk"], ["ren", "Ren"], ["stance", "Stance"]]
const PANEL_WIDTH := 470.0
const ROW_LABEL := 128.0

var look: Appearance
var first_time := false
var category := 1

var _history: Array[Dictionary] = []
var _last_push_field := ""
var _last_push_time := 0.0
var _was_paused := false
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
var _closing := false
var _fade := 0.0
var _time := 0.0

# Stage.
var _viewport: SubViewport
var _container: SubViewportContainer
var _camera: Camera3D
var _turntable: Node3D
var _model: Node3D
var _tree: AnimationTree
var _pose: ProceduralPose
var _aura: MentorAura
var _aura_on := false
var _preview := "idle"
var _yaw := 0.35
var _zoom := 1.0
var _dragging := false
var _cam_target := Vector3(0, 0.95, 0)
var _cam_distance := 3.4

# Panel.
var _root: Control
var _panel: PanelContainer
var _tabs: Array[Button] = []
var _page: VBoxContainer
var _help: Label
var _readout: Label
var _pose_buttons: Array[Button] = []
var _aura_button: Button
var _undo_button: Button
var _name_edit: LineEdit
## field -> refresh callable for the rows on the current page.
var _refreshers: Array[Callable] = []


static func open(on_finished: Callable, first_time_ := false) -> CreatorUI:
	var tree := Engine.get_main_loop() as SceneTree
	var ui := CreatorUI.new()
	ui.name = "CharacterCreator"
	ui.first_time = first_time_
	if on_finished.is_valid():
		ui.finished.connect(on_finished)
	tree.root.add_child(ui)
	return ui


func _ready() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	look = AppearanceStore.current().duplicate()
	if first_time and not AppearanceStore.has_saved():
		look = Appearance.random(int(Time.get_unix_time_from_system()))
	_was_paused = get_tree().paused
	get_tree().paused = true
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_stage()
	_build_panel()
	_apply_look()
	select_category(category)
	UiSounds.open()


# --- Public (also driven by the autotest) -------------------------------------------------

func select_category(index: int) -> void:
	category = wrapi(index, 0, CATEGORIES.size())
	for i in _tabs.size():
		_tabs[i].button_pressed = i == category
	_build_page()


func randomize_all() -> void:
	_push_undo("*")
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var keep := look.name
	look = Appearance.random(rng.randi())
	look.name = keep
	_apply_look()
	_refresh()


func randomize_category() -> void:
	if SHUFFLE[category] == "":
		_push_undo("*")
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		look.name = Appearance.random_name(rng)
		_refresh()
		return
	_push_undo("*")
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	look.randomize_category(SHUFFLE[category], rng)
	_apply_look()
	_refresh()


func undo() -> void:
	if _history.is_empty():
		return
	look = Appearance.from_dict(_history.pop_back())
	_last_push_field = ""
	_apply_look()
	_refresh()


func set_preview_pose(pose_name: String) -> void:
	_preview = pose_name
	for b in _pose_buttons:
		b.button_pressed = b.get_meta("pose") == pose_name


func set_aura(on: bool) -> void:
	_aura_on = on
	if on and _aura == null:
		_aura = MentorAura.new()
		_aura.name = "Aura"
		_turntable.add_child(_aura)
		_aura.setup(_model)
		_aura.sight = 1.0
	if _aura_button:
		_aura_button.button_pressed = on


func accept() -> void:
	if _closing:
		return
	look.name = Appearance.clean_name(_name_edit.text if _name_edit else look.name)
	AppearanceStore.commit(look)
	_close(true)


func cancel() -> void:
	if _closing:
		return
	_close(false)


func _close(accepted: bool) -> void:
	_closing = true
	UiSounds.close()
	get_tree().paused = _was_paused
	Input.mouse_mode = _mouse_mode
	finished.emit(look.duplicate(), accepted)
	queue_free()


# --- Changes ------------------------------------------------------------------------------

func _set_field(field: String, value: Variant) -> void:
	if look.get(field) == value:
		return
	_push_undo(field)
	look.set(field, value)
	_apply_look()
	_refresh()


## Pushes the current look before a change. Runs of the same field (a slider
## dragged, a value stepped) close together are one undo step.
func _push_undo(field: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if field != "*" and field == _last_push_field and now - _last_push_time < 0.8:
		_last_push_time = now
		return
	_history.append(look.to_dict())
	if _history.size() > 60:
		_history.pop_front()
	_last_push_field = field
	_last_push_time = now


func _apply_look() -> void:
	CharacterDresser.dress(_model, look)
	if _undo_button:
		_undo_button.disabled = _history.is_empty()
	if _readout:
		_readout.text = "%s  ·  %.2f m" % [look.name, look.height_metres()]


func _refresh() -> void:
	for r in _refreshers:
		r.call()
	if _undo_button:
		_undo_button.disabled = _history.is_empty()
	if _readout:
		_readout.text = "%s  ·  %.2f m" % [look.name, look.height_metres()]


# --- Frame ----------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	_fade = move_toward(_fade, 1.0, delta * 4.0)
	_root.modulate.a = UiStyle.smooth(_fade)
	# Right stick turns the turntable.
	var turn := Input.get_axis("look_left", "look_right")
	if absf(turn) > 0.15:
		_yaw += turn * 2.4 * delta
	_turntable.rotation.y = _yaw
	# Camera: full body for most pages, close on the head for Head & hair.
	var scale := look.height_scale()
	var head := category == 2
	var target := Vector3(0, (1.6 if head else 0.92) * scale, 0)
	var distance := (1.55 if head else 4.6) * _zoom
	_cam_target = _cam_target.lerp(target, 1.0 - exp(-6.0 * delta))
	_cam_distance = lerpf(_cam_distance, distance, 1.0 - exp(-6.0 * delta))
	var pitch := deg_to_rad(-4.0 if head else -7.0)
	var from := _cam_target + Vector3(0, -sin(pitch), cos(pitch)) * _cam_distance
	_camera.look_at_from_position(from, _cam_target, Vector3.UP)
	# Keep the character clear of the panel: shift the view toward the right.
	var view := _viewport_size()
	var panel_share := (PANEL_WIDTH + 40.0) / maxf(view.x, 1.0)
	_camera.h_offset = -_cam_distance * tan(deg_to_rad(_camera.fov * 0.5)) * (view.x / view.y) * panel_share * 0.9
	# Preview pose.
	var walk := 1.0 if _preview == "walk" else 0.0
	var amount: float = _tree.get(&"parameters/walk_blend/blend_amount")
	_tree.set(&"parameters/walk_blend/blend_amount", lerpf(amount, walk, 1.0 - exp(-6.0 * delta)))
	_pose.ren = 1.0 if _preview == "ren" else 0.0
	_pose.fight = 1.0 if _preview == "stance" else 0.0
	_pose.stationary = 1.0 - walk
	_pose.tremble = 0.0
	if _aura:
		_aura.visible = _aura_on
		_aura.intensity = (3.2 if _preview == "ren" else 1.0) if _aura_on else 0.0


func _viewport_size() -> Vector2:
	return get_viewport().get_visible_rect().size


# --- Input ----------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _closing:
		return
	var typing := get_viewport().gui_get_focus_owner() is LineEdit
	if event.is_action_pressed("menu") or event.is_action_pressed("ui_cancel"):
		if typing:
			get_viewport().gui_get_focus_owner().release_focus()
			_focus_first()
		else:
			cancel()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_LEFT_SHOULDER: select_category(category - 1); _focus_first()
			JOY_BUTTON_RIGHT_SHOULDER: select_category(category + 1); _focus_first()
			JOY_BUTTON_Y: randomize_all()
			JOY_BUTTON_BACK: undo()
			JOY_BUTTON_START: accept()
			_: return
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: InputEventKey = event
		if key.ctrl_pressed or key.meta_pressed:
			if key.keycode == KEY_Z:
				undo()
				get_viewport().set_input_as_handled()
			elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
				accept()
				get_viewport().set_input_as_handled()
			return
		if typing:
			return
		match key.keycode:
			KEY_Q: select_category(category - 1); _focus_first()
			KEY_E: select_category(category + 1); _focus_first()
			KEY_R: randomize_all()
			_: return
		get_viewport().set_input_as_handled()


func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = clampf(_zoom * 0.92, 0.55, 1.3)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = clampf(_zoom / 0.92, 0.55, 1.3)
	elif event is InputEventMouseMotion and _dragging:
		_yaw += (event as InputEventMouseMotion).relative.x * 0.012


func _focus_first() -> void:
	for c in _page.find_children("*", "Control", true, false):
		var control := c as Control
		if control.focus_mode == Control.FOCUS_ALL and control.is_visible_in_tree():
			control.grab_focus.call_deferred()
			return


# --- Stage ----------------------------------------------------------------------------

func _build_stage() -> void:
	_container = SubViewportContainer.new()
	_container.stretch = true
	_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_container.gui_input.connect(_on_stage_input)
	add_child(_container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.handle_input_locally = false
	_container.add_child(_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.045, 0.05, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.72)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.ssao_enabled = true
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_viewport.add_child(world_env)

	# A soft backdrop: an inside-out dome, dark at the top, a pale band behind.
	var dome := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 9.0
	sphere.height = 18.0
	sphere.flip_faces = true
	dome.mesh = sphere
	dome.material_override = _shader_material("""
shader_type spatial;
render_mode unshaded, cull_back;
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	float h = normalize(p).y;
	float band = exp(-pow((h - 0.06) / 0.16, 2.0));
	vec3 c = mix(vec3(0.03, 0.035, 0.05), vec3(0.16, 0.18, 0.23), band);
	ALBEDO = c;
}""")
	_viewport.add_child(dome)
	# The floor: a dark disc with a faint ring of light under the character.
	var floor_mesh := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 6.0
	disc.bottom_radius = 6.0
	disc.height = 0.02
	disc.radial_segments = 64
	floor_mesh.mesh = disc
	floor_mesh.position.y = -0.01
	floor_mesh.material_override = _shader_material("""
shader_type spatial;
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	float r = length(p.xz);
	float ring = exp(-pow((r - 0.95) / 0.012, 2.0)) * 0.6 + exp(-pow((r - 1.02) / 0.006, 2.0)) * 0.25;
	vec3 base = mix(vec3(0.11, 0.12, 0.15), vec3(0.035, 0.04, 0.055), smoothstep(0.4, 4.0, r));
	ALBEDO = base;
	ROUGHNESS = 0.8;
	EMISSION = vec3(0.86, 0.93, 1.0) * ring * 0.35;
}""")
	_viewport.add_child(floor_mesh)

	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-38), deg_to_rad(32), 0)
	key.light_energy = 1.2
	key.light_color = Color(1.0, 0.96, 0.9)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 12.0
	_viewport.add_child(key)
	var rim := SpotLight3D.new()
	rim.position = Vector3(-1.8, 2.6, -2.4)
	rim.light_energy = 3.0
	rim.light_color = Color(0.8, 0.88, 1.0)
	rim.spot_range = 7.0
	rim.spot_angle = 35.0
	_viewport.add_child(rim)
	rim.look_at(Vector3(0, 1.1, 0))
	var fill := OmniLight3D.new()
	fill.position = Vector3(2.0, 1.2, 2.2)
	fill.light_energy = 0.6
	fill.light_color = Color(0.7, 0.78, 1.0)
	fill.omni_range = 7.0
	_viewport.add_child(fill)

	_camera = Camera3D.new()
	_camera.fov = 34.0
	_camera.current = true
	_viewport.add_child(_camera)

	_turntable = Node3D.new()
	_turntable.name = "Turntable"
	_viewport.add_child(_turntable)
	_model = MODEL.instantiate()
	_model.name = "Model"
	_turntable.add_child(_model)
	_build_animation()


func _build_animation() -> void:
	var player: AnimationPlayer = _model.find_children("*", "AnimationPlayer", true, false)[0]
	for clip: String in ["idle", "walk"]:
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var root := AnimationNodeBlendTree.new()
	var idle := AnimationNodeAnimation.new()
	idle.animation = "idle"
	var walk := AnimationNodeAnimation.new()
	walk.animation = "walk"
	root.add_node(&"idle", idle, Vector2(0, 0))
	root.add_node(&"walk", walk, Vector2(0, 200))
	root.add_node(&"walk_blend", AnimationNodeBlend2.new(), Vector2(250, 100))
	root.connect_node(&"walk_blend", 0, &"idle")
	root.connect_node(&"walk_blend", 1, &"walk")
	root.connect_node(&"output", 0, &"walk_blend")
	_tree = AnimationTree.new()
	_tree.tree_root = root
	player.get_parent().add_child(_tree)
	_tree.anim_player = _tree.get_path_to(player)
	_tree.active = true
	var skeleton: Skeleton3D = _model.find_children("*", "Skeleton3D", true, false)[0]
	_pose = ProceduralPose.new()
	_pose.name = "ProceduralPose"
	skeleton.add_child(_pose)


func _shader_material(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var m := ShaderMaterial.new()
	m.shader = shader
	return m


# --- Panel ----------------------------------------------------------------------------

func _build_panel() -> void:
	_root = Control.new()
	_root.theme = _make_theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiStyle.panel(UiStyle.COLOR_PANEL_SOLID, 14))
	_root.add_child(_panel)
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 32
	_panel.offset_top = 32
	_panel.offset_right = 32 + PANEL_WIDTH
	_panel.offset_bottom = -32
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	column.add_child(head)
	var kanji := Label.new()
	kanji.text = "姿"
	kanji.add_theme_font_override("font", UiStyle.kanji_font())
	kanji.add_theme_font_size_override("font_size", 46)
	kanji.add_theme_color_override("font_color", UiStyle.COLOR_AURA)
	head.add_child(kanji)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(titles)
	var title := Label.new()
	title.text = "YOUR APPEARANCE"
	title.add_theme_font_size_override("font_size", UiStyle.SIZE_TITLE)
	titles.add_child(title)
	var sub := Label.new()
	sub.text = "Before the valley, who climbs the hill?" if first_time else "How you look to the valley and to others."
	sub.add_theme_font_size_override("font_size", UiStyle.SIZE_SMALL + 1)
	sub.add_theme_color_override("font_color", UiStyle.COLOR_DIM)
	titles.add_child(sub)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	column.add_child(tabs)
	for i in CATEGORIES.size():
		var tab := Button.new()
		tab.text = CATEGORIES[i]
		tab.toggle_mode = true
		tab.focus_mode = Control.FOCUS_NONE
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", UiStyle.SIZE_SMALL + 1)
		tab.add_theme_stylebox_override("pressed", _box(Color(UiStyle.COLOR_AURA, 0.18), 7, Color(UiStyle.COLOR_AURA, 0.5), Vector2(6, 5)))
		tab.add_theme_stylebox_override("normal", _box(Color(1, 1, 1, 0.03), 7, Color(0, 0, 0, 0), Vector2(6, 5)))
		tab.add_theme_stylebox_override("hover", _box(Color(1, 1, 1, 0.08), 7, Color(0, 0, 0, 0), Vector2(6, 5)))
		tab.pressed.connect(func() -> void: select_category(i))
		tabs.add_child(tab)
		_tabs.append(tab)
	var hint := Label.new()
	hint.text = "Q / E  or  LB / RB  to switch"
	hint.add_theme_font_size_override("font_size", UiStyle.SIZE_LABEL)
	hint.add_theme_color_override("font_color", UiStyle.COLOR_FAINT)
	column.add_child(hint)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	column.add_child(scroll)
	_page = VBoxContainer.new()
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 8)
	scroll.add_child(_page)

	var rule := ColorRect.new()
	rule.color = Color(UiStyle.COLOR_AURA, 0.08)
	rule.custom_minimum_size = Vector2(0, 1)
	column.add_child(rule)
	_help = Label.new()
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.custom_minimum_size = Vector2(0, 38)
	_help.add_theme_font_size_override("font_size", UiStyle.SIZE_SMALL + 1)
	_help.add_theme_color_override("font_color", UiStyle.COLOR_DIM)
	column.add_child(_help)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	column.add_child(actions)
	var rand := _action_button("Randomise", "R / Y", actions)
	rand.pressed.connect(randomize_all)
	_undo_button = _action_button("Undo", "Ctrl+Z", actions)
	_undo_button.pressed.connect(undo)
	var cancel_b := _action_button("Cancel", "Esc", actions)
	cancel_b.pressed.connect(cancel)
	var done := _action_button("Begin" if first_time else "Done", "Ctrl+Enter", actions)
	done.add_theme_stylebox_override("normal", _box(Color(UiStyle.COLOR_AURA, 0.16), 8, Color(UiStyle.COLOR_AURA, 0.45)))
	done.pressed.connect(accept)

	# Over the stage: who this is, and the preview poses.
	_readout = Label.new()
	_readout.add_theme_font_size_override("font_size", UiStyle.SIZE_TITLE)
	_readout.add_theme_color_override("font_color", UiStyle.COLOR_TEXT)
	_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_readout.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_readout.offset_left = -520
	_readout.offset_right = -36
	_readout.offset_top = 34
	_root.add_child(_readout)
	var stage_bar := PanelContainer.new()
	stage_bar.add_theme_stylebox_override("panel", UiStyle.panel(UiStyle.COLOR_PANEL, 10))
	stage_bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	stage_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	stage_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	stage_bar.offset_right = -32
	stage_bar.offset_bottom = -32
	_root.add_child(stage_bar)
	var bar_margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		bar_margin.add_theme_constant_override("margin_" + side, 8)
	stage_bar.add_child(bar_margin)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	bar_margin.add_child(bar)
	var turn_hint := Label.new()
	turn_hint.text = "Drag to turn · wheel to zoom   "
	turn_hint.add_theme_font_size_override("font_size", UiStyle.SIZE_SMALL)
	turn_hint.add_theme_color_override("font_color", UiStyle.COLOR_FAINT)
	bar.add_child(turn_hint)
	for p: Array in POSES:
		var b := Button.new()
		b.text = p[1]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta("pose", p[0])
		b.add_theme_font_size_override("font_size", UiStyle.SIZE_SMALL + 1)
		b.pressed.connect(set_preview_pose.bind(p[0]))
		bar.add_child(b)
		_pose_buttons.append(b)
	_aura_button = Button.new()
	_aura_button.text = "Aura"
	_aura_button.toggle_mode = true
	_aura_button.focus_mode = Control.FOCUS_NONE
	_aura_button.add_theme_font_size_override("font_size", UiStyle.SIZE_SMALL + 1)
	_aura_button.toggled.connect(set_aura)
	bar.add_child(_aura_button)
	set_preview_pose("idle")


func _action_button(text: String, keys: String, parent: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = keys
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 38)
	b.add_theme_font_size_override("font_size", UiStyle.SIZE_BODY)
	parent.add_child(b)
	return b


# --- Pages ----------------------------------------------------------------------------

func _build_page() -> void:
	_refreshers.clear()
	_name_edit = null
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	_set_help("")
	match category:
		0:
			_section("NAME")
			_name_row()
			_note("Oboro, and the people you train with, will call you this.")
		1:
			_section("BODY", "body")
			_slider_row("Height", "height", "How tall you stand. Reach and the ledge hang follow.",
				func(v: float) -> String: return "%.2f m" % (1.81 * lerpf(Appearance.HEIGHT_SCALE.x, Appearance.HEIGHT_SCALE.y, v)))
			_slider_row("Build", "build", "Lean to heavy-set.", _words.bind(["Lean", "Wiry", "Even", "Solid", "Heavy"]))
			_slider_row("Shoulders", "shoulders", "Shoulder width.", _words.bind(["Narrow", "Slight", "Even", "Broad", "Wide"]))
			_slider_row("Hips", "hips", "Hip width.", _words.bind(["Narrow", "Slight", "Even", "Broad", "Wide"]))
			_section("SKIN")
			_swatch_row("skin", Appearance.SKIN_TONES, "Skin tone.")
		2:
			_section("HEAD & HAIR", "head")
			_choice_row("Head", "head", "The shape of the head.")
			_choice_row("Face", "face", "Brows and marks.")
			_choice_row("Hair", "hair", "Tied back, cropped, long or shaved. Loose hair swings as you move.")
			_section("HAIR COLOUR")
			_swatch_row("hair_color", Appearance.HAIR_COLORS.map(func(e: Array) -> Color: return e[1]), "Hair colour.")
		3:
			_section("OUTFIT", "outfit")
			_choice_row("Outfit", "outfit", "")
			_choice_row("Belt", "belt", "What ties it at the waist. Sash ends swing.")
			_choice_row("Wraps", "wraps", "Linen wraps on the hands, forearms or shins.")
			_choice_row("Feet", "footwear", "Bare feet, soft shoes, sandals or boots.")
			var desc := Label.new()
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc.add_theme_font_size_override("font_size", UiStyle.SIZE_SMALL + 1)
			desc.add_theme_color_override("font_color", UiStyle.COLOR_DIM)
			_page.add_child(desc)
			var update := func() -> void: desc.text = Appearance.OUTFITS[look.outfit][1]
			update.call()
			_refreshers.append(update)
		4:
			_section("COLOURS", "colours")
			var dyes := Appearance.DYES.map(func(e: Array) -> Color: return e[1])
			_note("Main cloth")
			_swatch_row("primary", dyes, "The jacket, vest, coat or top.")
			_note("Trousers and under-layer")
			_swatch_row("secondary", dyes, "Trousers, hakama, leggings.")
			_note("Accent")
			_swatch_row("accent", dyes, "Sash, collar, ties and trim.")
	_wire_sounds()
	_focus_first()


## UI sounds on every control (UiSounds.attach keeps a tree-wide hook alive
## after its root is gone, so the creator wires its own controls instead).
func _wire_sounds() -> void:
	for c in _root.find_children("*", "Control", true, false):
		UiSounds._wire(c)


func _section(text: String, shuffle := "") -> void:
	var row := HBoxContainer.new()
	_page.add_child(row)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", UiStyle.SIZE_LABEL)
	label.add_theme_color_override("font_color", UiStyle.COLOR_DIM)
	row.add_child(label)
	if shuffle != "":
		var b := Button.new()
		b.text = "Shuffle"
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", UiStyle.SIZE_SMALL)
		b.pressed.connect(randomize_category)
		row.add_child(b)


func _note(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", UiStyle.SIZE_SMALL + 1)
	label.add_theme_color_override("font_color", UiStyle.COLOR_DIM)
	_page.add_child(label)


func _row(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.custom_minimum_size = Vector2(0, 40)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(ROW_LABEL, 0)
	label.add_theme_font_size_override("font_size", UiStyle.SIZE_BODY + 1)
	row.add_child(label)
	_page.add_child(row)
	return row


func _name_row() -> void:
	var row := _row("Name")
	_name_edit = LineEdit.new()
	_name_edit.text = look.name
	_name_edit.max_length = Appearance.NAME_MAX
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.add_theme_font_size_override("font_size", UiStyle.SIZE_VALUE + 1)
	_name_edit.text_changed.connect(func(text: String) -> void:
		_push_undo("name")
		look.name = Appearance.clean_name(text) if not text.strip_edges().is_empty() else look.name
		_readout.text = "%s  ·  %.2f m" % [look.name, look.height_metres()])
	_name_edit.text_submitted.connect(func(_t: String) -> void: _name_edit.release_focus(); _focus_first())
	row.add_child(_name_edit)
	var dice := Button.new()
	dice.text = "Random"
	dice.pressed.connect(randomize_category)
	row.add_child(dice)
	_refreshers.append(func() -> void:
		if _name_edit and _name_edit.text != look.name:
			_name_edit.text = look.name)


func _choice_row(text: String, field: String, help: String) -> void:
	var row := _row(text)
	var count: int = Appearance.CHOICES[field]
	var prev := Button.new()
	prev.text = "‹"
	prev.focus_mode = Control.FOCUS_NONE
	prev.custom_minimum_size = Vector2(34, 0)
	row.add_child(prev)
	var value := Button.new()
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.clip_text = true
	value.add_theme_font_size_override("font_size", UiStyle.SIZE_VALUE)
	row.add_child(value)
	var next := Button.new()
	next.text = "›"
	next.focus_mode = Control.FOCUS_NONE
	next.custom_minimum_size = Vector2(34, 0)
	row.add_child(next)
	var step := func(d: int) -> void: _set_field(field, wrapi(int(look.get(field)) + d, 0, count))
	prev.pressed.connect(step.bind(-1))
	next.pressed.connect(step.bind(1))
	value.pressed.connect(step.bind(1))
	value.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_left"):
			step.call(-1)
			value.accept_event()
		elif event.is_action_pressed("ui_right"):
			step.call(1)
			value.accept_event())
	var refresh := func() -> void:
		var i := int(look.get(field))
		value.text = "%s   %d / %d" % [Appearance.choice_label(field, i), i + 1, count]
	refresh.call()
	_refreshers.append(refresh)
	_watch(value, help if help != "" else text)


func _slider_row(text: String, field: String, help: String, describe: Callable) -> void:
	var row := _row(text)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value = look.get(field)
	row.add_child(slider)
	var readout := Label.new()
	readout.custom_minimum_size = Vector2(72, 0)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.add_theme_font_size_override("font_size", UiStyle.SIZE_SMALL + 1)
	readout.add_theme_color_override("font_color", UiStyle.COLOR_DIM)
	row.add_child(readout)
	slider.value_changed.connect(func(v: float) -> void:
		_set_field(field, v)
		readout.text = describe.call(v))
	var refresh := func() -> void:
		slider.set_value_no_signal(look.get(field))
		readout.text = describe.call(float(look.get(field)))
	refresh.call()
	_refreshers.append(refresh)
	_watch(slider, help)


func _words(v: float, words: Array) -> String:
	return words[clampi(int(v * words.size()), 0, words.size() - 1)]


func _swatch_row(field: String, colors: Array, help: String) -> void:
	var grid := GridContainer.new()
	grid.columns = colors.size() if colors.size() <= 9 else 7
	var swatch_w := floorf((PANEL_WIDTH - 50.0 - 6.0 * (grid.columns - 1)) / grid.columns)
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_page.add_child(grid)
	var buttons: Array[Button] = []
	for i in colors.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(swatch_w, 30)
		b.tooltip_text = Appearance.choice_label(field, i)
		b.pressed.connect(_set_field.bind(field, i))
		grid.add_child(b)
		buttons.append(b)
		_watch(b, "%s  ·  %s" % [help, Appearance.choice_label(field, i)])
	var refresh := func() -> void:
		var sel := int(look.get(field))
		for i in buttons.size():
			var on := i == sel
			var c: Color = colors[i]
			var normal := _box(c, 6, Color(UiStyle.COLOR_AURA, 0.95) if on else Color(1, 1, 1, 0.12), Vector2.ZERO)
			normal.set_border_width_all(3 if on else 1)
			buttons[i].add_theme_stylebox_override("normal", normal)
			buttons[i].add_theme_stylebox_override("hover", normal)
			buttons[i].add_theme_stylebox_override("pressed", normal)
			var focus := _box(Color(0, 0, 0, 0), 7, UiStyle.COLOR_FOCUS, Vector2.ZERO)
			focus.set_border_width_all(2)
			focus.set_expand_margin_all(3)
			buttons[i].add_theme_stylebox_override("focus", focus)
	refresh.call()
	_refreshers.append(refresh)


func _watch(control: Control, help: String) -> void:
	control.focus_entered.connect(_set_help.bind(help))
	control.mouse_entered.connect(_set_help.bind(help))


func _set_help(text: String) -> void:
	if _help:
		_help.text = text if text != "" else "Changes show at once. Drag the stage to turn, try a pose, and Undo if it went wrong."


# --- Theme ----------------------------------------------------------------------------

func _make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = UiStyle.SIZE_BODY + 1
	theme.set_color("font_color", "Label", UiStyle.COLOR_TEXT)
	theme.set_stylebox("normal", "Button", _box(Color(1, 1, 1, 0.04), 8))
	theme.set_stylebox("hover", "Button", _box(Color(1, 1, 1, 0.10), 8))
	theme.set_stylebox("pressed", "Button", _box(Color(UiStyle.COLOR_AURA, 0.20), 8, Color(UiStyle.COLOR_AURA, 0.35)))
	theme.set_stylebox("disabled", "Button", _box(Color(1, 1, 1, 0.015), 8))
	var focus := _box(Color(UiStyle.COLOR_AURA, 0.06), 8, UiStyle.COLOR_FOCUS)
	focus.set_border_width_all(2)
	focus.set_expand_margin_all(2)
	theme.set_stylebox("focus", "Button", focus)
	theme.set_color("font_color", "Button", UiStyle.COLOR_TEXT)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_focus_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color(UiStyle.COLOR_DIM, 0.35))
	theme.set_stylebox("normal", "LineEdit", _box(Color(1, 1, 1, 0.05), 8, UiStyle.COLOR_BORDER))
	theme.set_stylebox("focus", "LineEdit", focus)
	theme.set_color("font_color", "LineEdit", UiStyle.COLOR_TEXT)
	theme.set_color("caret_color", "LineEdit", UiStyle.COLOR_AURA)
	var track := _box(UiStyle.COLOR_TRACK, 3, Color(0, 0, 0, 0), Vector2.ZERO)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	theme.set_stylebox("slider", "HSlider", track)
	var fill := _box(Color(UiStyle.COLOR_AURA, 0.55), 3, Color(0, 0, 0, 0), Vector2.ZERO)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	theme.set_stylebox("grabber_area", "HSlider", fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var slider_focus := _box(Color(0, 0, 0, 0), 6, UiStyle.COLOR_FOCUS, Vector2.ZERO)
	slider_focus.set_border_width_all(2)
	slider_focus.set_expand_margin_all(6)
	theme.set_stylebox("focus", "HSlider", slider_focus)
	theme.set_icon("grabber", "HSlider", _dot(16, UiStyle.COLOR_TEXT))
	theme.set_icon("grabber_highlight", "HSlider", _dot(16, Color.WHITE))
	return theme


func _dot(size: int, color: Color) -> ImageTexture:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := (size - 1) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x - c, y - c).length()
			image.set_pixel(x, y, Color(color, clampf(c - d + 0.5, 0.0, 1.0)))
	return ImageTexture.create_from_image(image)


func _box(color: Color, radius: int, border := Color(0, 0, 0, 0), padding := Vector2(12, 6)) -> StyleBoxFlat:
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
