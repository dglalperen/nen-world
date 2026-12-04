class_name HatsuBuilder
extends CanvasLayer
## Designing a Hatsu: a washi sheet written in sumi ink, with the dark
## capacity panel (HatsuCapacityPanel) beside it, over the paused, blurred
## game. Six steps, each a tab across the top:
##
##   一 Category      the type hexagon with the affinity for each; Specialization
##                    sealed shut for anyone but a Specialist
##   二 Form          the ability's basic shape (HatsuForms.forms)
##   三 Shape         its tunables, brushed sliders, each priced in memory
##   四 Limits & Vows conditions and vows (HatsuConditions): their weight, and
##                    a vow's penalty in stern red ink
##   五 Name          typed, or picked from a few (for a controller)
##   六 Seal          a summary, and an ensō held down to seal it; then the
##                    ceremony (HatsuSealScroll) and an aura pulse
##
## The capacity vessel and the strength readout follow every change live.
##
## Modes: CREATE a new ability, REVIEW a sealed one (read-only), REWRITE a
## sealed one. In free training rewriting is free. In story mode only Oboro
## opens a rewrite (trial_hatsu.gd), and forgetting the old ability scars
## part of the memory capacity for good (FORGET_SHARE of what it took).
##
## Input: up/down choose, left/right adjust (keys, d-pad, left stick, WASD),
## accept selects or continues, cancel steps back (and closes from the first
## step). The mouse hovers, clicks, drags sliders and scrolls lists.
## Pauses the game like the journal. One instance lives under the root
## (summon()).

signal sealed(design: HatsuDesign)
signal closed

enum Mode { CREATE, REVIEW, REWRITE }
enum Step { CATEGORY, FORM, SHAPE, BINDS, NAME, SEAL }

const BACKDROP_SHADER := preload("res://shaders/menu_backdrop.gdshader")
const PAPER_SHADER := preload("res://shaders/divination_paper.gdshader")
const DESK := Vector2(1440, 800)
const SHEET := Vector2(1060, 800)
const PANEL_X := 1070.0
const STEP_NUMERALS := ["一", "二", "三", "四", "五", "六"]
const STEP_NAMES := ["Category", "Form", "Shape", "Limits & Vows", "Name", "Seal"]
## Share of a forgotten ability's capacity that stays scarred (story mode).
const FORGET_SHARE := 0.3
## Key in NenProgress.hatsu_design where the scar is kept until NenProgress
## has a field of its own for it (see scar_of()).
const SCAR_KEY := "forgotten_capacity"
const HOLD_TIME := 1.25
const PARAM_STEP := 0.05
## Hexagon on the category step.
const HEX_CENTRE := Vector2(250, 440)
const HEX_RADIUS := 160.0
const NODE_RADIUS := 38.0
## Rows of the conditions list.
const BIND_TOP := 150.0
const BIND_ROW := 50.0
const BIND_VISIBLE := 11
const KIND_KANJI := {HatsuConditions.Kind.PRECONDITION: "条", HatsuConditions.Kind.COST: "代", HatsuConditions.Kind.VOW: "誓"}
const KIND_LINES := {
	HatsuConditions.Kind.PRECONDITION: "A condition: it will not start unless this holds.",
	HatsuConditions.Kind.COST: "A cost: paid every time it is used.",
	HatsuConditions.Kind.VOW: "A vow: nothing stops you breaking it. Broken, it is punished as sworn.",
}
const CATEGORY_LINES := {
	NenType.Type.ENHANCER: "Makes what is already there stronger: the body, a blow, a held thing. Plain, and very hard to beat at its own game.",
	NenType.Type.TRANSMUTER: "Gives the aura the qualities of something else: sticky, sharp, crackling. The aura is changed, never made.",
	NenType.Type.CONJURER: "Condenses aura into something solid and real. It wants a clear picture held in the mind for a long time.",
	NenType.Type.SPECIALIST: "Fits no other category. Abilities that bend rules the other five have to obey.",
	NenType.Type.MANIPULATOR: "Puts aura into a thing and moves it by your will, near or far, held or let go.",
	NenType.Type.EMITTER: "Lets the aura leave the body and still work: thrown, set down, sent after something.",
}
## A few names per category, for a controller (and for anyone stuck).
const NAME_IDEAS := {
	NenType.Type.ENHANCER: ["Iron Lantern", "Ninefold Breath", "Unbent Reed"],
	NenType.Type.TRANSMUTER: ["Second Skin", "Thread of Rain", "Borrowed Lightning"],
	NenType.Type.CONJURER: ["Stone Without Quarry", "Paper Fortress", "The Patient Wall"],
	NenType.Type.SPECIALIST: ["Folded Hour", "The Other Tide", "Moth's Return"],
	NenType.Type.MANIPULATOR: ["Kite String", "Obedient Lantern", "Hand of Wire"],
	NenType.Type.EMITTER: ["Far Ember", "Messenger Moth", "Dropped Star"],
}

const PULSE_SHADER := """
shader_type canvas_item;
render_mode blend_add;
uniform vec2 view = vec2(1600.0, 900.0);
uniform vec2 centre = vec2(800.0, 450.0);
uniform float radius = 0.0;
uniform float strength = 0.0;
uniform float time_s = 0.0;
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 p = UV * view;
	vec2 d = p - centre;
	float dist = length(d);
	vec2 dir = d / max(dist, 1.0);
	// A ring of white smoke, torn along its length, thickening as it spreads.
	float width = 26.0 + radius * 0.16;
	float torn = noise(dir * 2.2 + vec2(time_s * 0.6, 7.0)) * 0.6 + noise(dir * 5.0 + vec2(4.0, dist * 0.012 - time_s)) * 0.4;
	float ring = exp(-pow((dist - radius - (torn - 0.5) * width) / width, 2.0)) * (0.45 + 0.75 * torn);
	float glow = exp(-dist / max(radius * 0.5, 1.0)) * 0.35;
	float a = (ring * 0.7 + glow) * strength;
	COLOR = vec4(vec3(0.86, 0.93, 1.0) * a, 1.0);
}
"""

var mode := Mode.CREATE
## True when building in story mode (rules: no free rewrite, scars).
var story := false
## The last seal: the player typed a name of their own (not left blank).
var named := false

var _open := false
var _fade := 0.0
var _time := 0.0
var _paused_before := false
var _resume_capture := false
var _step := Step.CATEGORY
var _reached := Step.CATEGORY
var _cursor := [0, 0, 0, 0, 0, 0]
var _cursor_time := 0.0
var _step_time := 0.0
var _bind_scroll := 0
var _design: HatsuDesign
var _old: HatsuDesign
var _pending_scar := 0.0
var _hits: Array = []
var _drag_param := -1
var _hold := 0.0
var _hold_armed := false
var _mouse_hold := false
var _repeat_dir := Vector2i.ZERO
var _repeat_left := 0.0
var _note := ""
var _note_left := 0.0
var _refuse_shake := 0.0
var _opened_at := 0.0
var _ceremony := false
var _ceremony_fade := 0.0
var _pulse_t := -1.0
var _effects_script: Script

var _ink := HatsuInk.new()
var _backdrop: ColorRect
var _backdrop_material: ShaderMaterial
var _desk: Control
var _paper_material: ShaderMaterial
var _sheet: Control
var _panel: HatsuCapacityPanel
var _name_edit: LineEdit
var _dim: ColorRect
var _scroll_holder: Control
var _scroll: HatsuSealScroll
var _pulse: ColorRect
var _pulse_material: ShaderMaterial


## The one builder, created under the root on first use.
static func summon(tree: SceneTree) -> HatsuBuilder:
	var existing := tree.root.get_node_or_null(^"HatsuBuilder") as HatsuBuilder
	if existing:
		return existing
	var builder := HatsuBuilder.new()
	builder.name = "HatsuBuilder"
	tree.root.add_child(builder)
	return builder


## Capacity scarred by forgotten abilities in `progress` (story mode).
static func scar_of(progress: NenProgress) -> float:
	if progress == null:
		return 0.0
	if "hatsu_scar" in progress:
		return float(progress.get("hatsu_scar"))
	return float(progress.hatsu_design.get(SCAR_KEY, 0.0))


static func _set_scar(progress: NenProgress, value: float) -> void:
	if "hatsu_scar" in progress:
		progress.set("hatsu_scar", value)
	else:
		progress.hatsu_design[SCAR_KEY] = value


func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists("res://scripts/hatsu/hatsu_forms.gd"):
		var forms_script: Script = load("res://scripts/hatsu/hatsu_forms.gd")
		for method: Dictionary in forms_script.get_script_method_list():
			if method.name == "effects":
				_effects_script = forms_script
	_build()
	_set_visible(false)


# --- Opening and closing ---------------------------------------------------------

func is_open() -> bool:
	return _open


## Opens on a new ability (CREATE), the sealed one (REVIEW) or a rewrite of
## it (REWRITE). Story rules apply when the progress is not the sandbox.
func open(open_mode: Mode = Mode.CREATE) -> void:
	var nen := _nen()
	if _open or nen == null:
		return
	story = not nen.progress.sandbox
	mode = open_mode
	if mode != Mode.CREATE and nen.design == null:
		mode = Mode.CREATE
	_old = nen.design if mode == Mode.REWRITE else null
	_pending_scar = 0.0
	if mode == Mode.REWRITE and story:
		_pending_scar = _old.capacity_used(nen.nen_type) * FORGET_SHARE
	match mode:
		Mode.CREATE:
			if _design == null or _design.is_sealed():
				_design = HatsuDesign.new()
				_design.category = nen.nen_type
				_reached = Step.CATEGORY
			_go(_reached if _reached <= Step.SEAL else Step.CATEGORY, true)
		Mode.REVIEW:
			_design = nen.design
			_reached = Step.SEAL
			_go(Step.SEAL, true)
		Mode.REWRITE:
			_design = HatsuDesign.from_dict(_old.to_dict())
			_design.sealed_at = 0
			_design.broken = {}
			_reached = Step.SEAL
			_go(Step.CATEGORY, true)
	_name_edit.text = _design.ability_name
	_cursor[Step.CATEGORY] = _design.category
	_open = true
	_opened_at = _time
	_ceremony = false
	_hold = 0.0
	_hold_armed = false
	_paused_before = get_tree().paused
	_resume_capture = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	_set_visible(true)
	_update_panel()
	_panel.reset()
	UiSounds.open()


## The journal's way in: review a sealed ability, or (free training) start one.
func open_from_journal() -> void:
	var nen := _nen()
	if nen == null:
		return
	if nen.design:
		open(Mode.REVIEW)
	elif nen.progress.sandbox:
		open(Mode.CREATE)


func close() -> void:
	if not _open:
		return
	_open = false
	_name_edit.release_focus()
	get_tree().paused = _paused_before
	if _resume_capture and not _paused_before:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	UiSounds.close()
	closed.emit()


func _close_request() -> void:
	if _ceremony:
		return
	if story and mode == Mode.CREATE:
		_refuse("Oboro is waiting. Make it, and seal it.")
		return
	close()


func _nen() -> NenController:
	var player := get_tree().get_first_node_in_group("player") as Player
	return player.nen if player and player.nen and player.nen.progress else null


func _set_visible(on: bool) -> void:
	visible = on
	for node: CanvasItem in [_backdrop, _desk, _dim, _scroll_holder, _pulse]:
		node.visible = on


# --- Construction -----------------------------------------------------------------

func _build() -> void:
	_backdrop_material = ShaderMaterial.new()
	_backdrop_material.shader = BACKDROP_SHADER
	_backdrop = ColorRect.new()
	_backdrop.material = _backdrop_material
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	_desk = Control.new()
	_desk.size = DESK
	_desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_desk)
	var shadow := Panel.new()
	var shadow_style := StyleBoxFlat.new()
	shadow_style.bg_color = Color(0, 0, 0, 0)
	shadow_style.shadow_color = Color(0, 0, 0, 0.5)
	shadow_style.shadow_size = 30
	shadow_style.shadow_offset = Vector2(0, 14)
	shadow.add_theme_stylebox_override("panel", shadow_style)
	shadow.size = SHEET
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desk.add_child(shadow)
	var paper := ColorRect.new()
	paper.size = SHEET
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_material = ShaderMaterial.new()
	_paper_material.shader = PAPER_SHADER
	_paper_material.set_shader_parameter("size", SHEET)
	paper.material = _paper_material
	_desk.add_child(paper)
	_sheet = Control.new()
	_sheet.size = SHEET
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.draw.connect(_draw_sheet)
	_sheet.gui_input.connect(_on_sheet_input)
	_desk.add_child(_sheet)

	_name_edit = LineEdit.new()
	_name_edit.max_length = HatsuDesign.MAX_NAME_LENGTH
	_name_edit.position = Vector2(90, 214)
	_name_edit.size = Vector2(880, 92)
	_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_edit.add_theme_font_override("font", _ink.brush)
	_name_edit.add_theme_font_size_override("font_size", 52)
	_name_edit.add_theme_color_override("font_color", HatsuInk.INK)
	_name_edit.add_theme_color_override("font_placeholder_color", Color(HatsuInk.INK_FAINT, 0.45))
	_name_edit.add_theme_color_override("caret_color", HatsuInk.SEAL_RED)
	_name_edit.add_theme_color_override("selection_color", Color(HatsuInk.SEAL_RED, 0.25))
	_name_edit.add_theme_constant_override("caret_width", 3)
	for style_name: String in ["normal", "focus", "read_only"]:
		_name_edit.add_theme_stylebox_override(style_name, StyleBoxEmpty.new())
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.text_submitted.connect(func(_text: String) -> void:
		UiSounds.press()
		_name_edit.release_focus()
		_go(Step.SEAL))
	_name_edit.focus_entered.connect(func() -> void: _cursor[Step.NAME] = -1)
	_name_edit.visible = false
	_sheet.add_child(_name_edit)

	_panel = HatsuCapacityPanel.new()
	_panel.ink = _ink
	_panel.position = Vector2(PANEL_X, 0)
	_desk.add_child(_panel)

	_dim = ColorRect.new()
	_dim.color = Color(0.01, 0.012, 0.02, 0.0)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_pulse = ColorRect.new()
	_pulse.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pulse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pulse_material = ShaderMaterial.new()
	var pulse_shader := Shader.new()
	pulse_shader.code = PULSE_SHADER
	_pulse_material.shader = pulse_shader
	_pulse.material = _pulse_material
	add_child(_pulse)
	_scroll_holder = Control.new()
	_scroll_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scroll_holder)
	_scroll = HatsuSealScroll.new()
	_scroll.name = "SealScroll"
	_scroll_holder.add_child(_scroll)
	_scroll.pulse.connect(func() -> void: _pulse_t = 0.0)
	_scroll.finished.connect(_finish_seal)



# --- Frame ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	_cursor_time += delta
	_step_time += delta
	_fade = move_toward(_fade, 1.0 if _open else 0.0, delta * 5.0)
	var eased := 1.0 - pow(1.0 - _fade, 3.0)
	_backdrop_material.set_shader_parameter("fade", eased)
	_ceremony_fade = move_toward(_ceremony_fade, 1.0 if _ceremony else 0.0, delta * 2.2)
	_desk.modulate.a = eased * (1.0 - _ceremony_fade)
	_dim.color.a = 0.55 * _ceremony_fade * eased
	var view := get_viewport().get_visible_rect().size
	var fit := minf(view.x * 0.96 / DESK.x, view.y * 0.94 / DESK.y)
	_desk.scale = Vector2.ONE * fit * lerpf(0.965, 1.0, eased)
	_desk.position = (view - DESK * _desk.scale) * 0.5 + Vector2(0, (1.0 - eased) * 18.0)
	_scroll_holder.scale = Vector2.ONE * fit * 1.15
	_scroll_holder.position = (view - CalligraphyReveal.PAPER_SIZE * _scroll_holder.scale) * 0.5
	_update_pulse(delta, view)
	if not _open and _fade <= 0.0 and visible and _pulse_t < 0.0:
		_set_visible(false)
	if not visible:
		return
	_note_left = maxf(0.0, _note_left - delta)
	_refuse_shake = maxf(0.0, _refuse_shake - delta * 2.5)
	if _open and not _ceremony:
		_poll_directions(delta)
		_step_hold(delta)
		_update_panel()
	_name_edit.visible = _step == Step.NAME and mode != Mode.REVIEW
	_sheet.queue_redraw()


func _update_pulse(delta: float, view: Vector2) -> void:
	if _pulse_t < 0.0:
		_pulse_material.set_shader_parameter("strength", 0.0)
		return
	_pulse_t += delta
	var k := _pulse_t / 1.6
	_pulse_material.set_shader_parameter("view", view)
	_pulse_material.set_shader_parameter("centre", view * 0.5)
	_pulse_material.set_shader_parameter("radius", HatsuInk.ease_out(k) * view.length() * 0.62)
	_pulse_material.set_shader_parameter("strength", (1.0 - smoothstep(0.35, 1.0, k)) * 1.2)
	_pulse_material.set_shader_parameter("time_s", _time)
	if k >= 1.0:
		_pulse_t = -1.0


## Feeds the capacity panel from the design as it stands.
func _update_panel() -> void:
	var nen := _nen()
	if nen == null or _design == null:
		return
	var nen_type := nen.nen_type
	var scar := scar_of(nen.progress)
	_panel.scar = scar
	_panel.scar_pending = _pending_scar
	_panel.capacity_total = HatsuDesign.CAPACITY - scar - _pending_scar
	_panel.own_type = nen_type
	var has_form := HatsuForms.has_form(_design.form)
	_panel.category = _design.category if _reached > Step.CATEGORY or mode != Mode.CREATE else -1
	_panel.capacity_used = _design.capacity_used(nen_type) if has_form else 0.0
	_panel.affinity = NenType.affinity(nen_type, _design.category)
	_panel.multiplier = _design.condition_multiplier()
	var lines: Array = []
	if has_form:
		var complexity := HatsuForms.complexity(_design.form)
		var raw := HatsuForms.capacity_cost(_design.form, _design.params)
		lines.append(["form", "%d" % roundi(complexity)])
		lines.append(["tuning", "+%d" % roundi(raw - complexity)])
		var distance := NenType.distance(nen_type, _design.category)
		if distance > 0:
			lines.append(["far from your type", "×%.2f" % HatsuDesign.DISTANCE_COST[distance]])
	if scar > 0.0:
		lines.append(["scarred", "−%d" % roundi(scar)])
	if _pending_scar > 0.0:
		lines.append(["forgetting the old", "−%d" % roundi(_pending_scar)])
	_panel.breakdown = lines
	_panel.effects = []
	if has_form and _effects_script:
		var potency := _panel.affinity * _panel.multiplier
		var result: Variant = _effects_script.call("effects", _design.form, _design.params, potency)
		if result is Array:
			for effect: Variant in result:
				if effect is Dictionary:
					_panel.effects.append([str(effect.get("label", "")), str(effect.get("value", ""))])


# --- Input -----------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not _open or event is InputEventMouse:
		return
	if _ceremony:
		get_viewport().set_input_as_handled()
		return
	var editing := _name_edit.has_focus()
	var pressed := event.is_pressed() and not event.is_echo()
	if pressed and (event.is_action("menu") or event.is_action("ui_cancel")):
		if editing:
			_name_edit.release_focus()
		_back()
		get_viewport().set_input_as_handled()
		return
	if pressed and event.is_action("journal"):
		_close_request()
		get_viewport().set_input_as_handled()
		return
	if editing:
		# Typing: the line takes the keys. Down (or a controller) leaves it.
		var pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
		if pressed and event.is_action("ui_down") and not pad:
			_name_edit.release_focus()
			_cursor[Step.NAME] = 0
			UiSounds.hover()
			get_viewport().set_input_as_handled()
		elif pad:
			_name_edit.release_focus()
		else:
			return
	if pressed and (event.is_action("ui_accept") or event.is_action("interact")):
		if _time - _opened_at > 0.2:
			_activate()
	get_viewport().set_input_as_handled()


## Directions are polled so keys, the d-pad and the stick all repeat alike.
func _poll_directions(delta: float) -> void:
	if _name_edit.has_focus():
		_repeat_dir = Vector2i.ZERO
		return
	var dir := Vector2i(
		int(_held(&"ui_right", &"move_right")) - int(_held(&"ui_left", &"move_left")),
		int(_held(&"ui_down", &"move_back")) - int(_held(&"ui_up", &"move_forward")))
	if dir.y != 0:
		dir.x = 0
	if dir == Vector2i.ZERO:
		_repeat_dir = dir
		return
	if dir != _repeat_dir:
		_repeat_dir = dir
		_repeat_left = 0.38
		_direction(dir)
		return
	_repeat_left -= delta
	if _repeat_left <= 0.0:
		_repeat_left = 0.06 if dir.x != 0 and _step == Step.SHAPE else 0.09
		_direction(dir)


func _held(a: StringName, b: StringName) -> bool:
	return Input.is_action_pressed(a) or Input.is_action_pressed(b)


func _direction(dir: Vector2i) -> void:
	if dir.y != 0:
		_move(dir.y)
	elif dir.x != 0:
		_adjust(dir.x)


func _on_sheet_input(event: InputEvent) -> void:
	if not _open or _ceremony:
		return
	if not event is InputEventMouse:
		return
	var at := (event as InputEventMouse).position
	if event is InputEventMouseMotion:
		if _drag_param >= 0:
			_drag_to(at)
			return
		var hit := _hit_at(at)
		if not hit.is_empty():
			_hover(hit)
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_WHEEL_UP and button.pressed:
			_wheel(-1)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN and button.pressed:
			_wheel(1)
		elif button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				var hit := _hit_at(at)
				if not hit.is_empty():
					_click(hit, at)
				elif _name_edit.has_focus():
					_name_edit.release_focus()
			else:
				if _drag_param >= 0:
					_drag_param = -1
				_mouse_hold = false
		_sheet.accept_event()


func _hit_at(at: Vector2) -> Array:
	for i in range(_hits.size() - 1, -1, -1):
		var hit: Array = _hits[i]
		if (hit[0] as Rect2).has_point(at):
			return hit
	return []


func _hover(hit: Array) -> void:
	var kind: String = hit[1]
	var index: int = hit[2]
	var step := _step_of_hit(kind)
	if step != _step or index == _cursor[step]:
		return
	if kind in ["tab", "seal", "rewrite", "level"]:
		return
	_cursor[step] = index
	_cursor_time = 0.0
	UiSounds.hover()


func _step_of_hit(kind: String) -> int:
	match kind:
		"category": return Step.CATEGORY
		"form": return Step.FORM
		"param", "param_track": return Step.SHAPE
		"bind", "level": return Step.BINDS
		"idea": return Step.NAME
	return -1


func _click(hit: Array, at: Vector2) -> void:
	var kind: String = hit[1]
	var index: int = hit[2]
	match kind:
		"tab":
			if index != _step and _tab_open(index):
				UiSounds.press()
				_go(index)
		"param_track":
			_cursor[Step.SHAPE] = index
			_drag_param = index
			_drag_to(at)
		"level":
			_cursor[Step.BINDS] = index
			_set_level(index, int(hit[3]))
		"seal":
			_mouse_hold = true
			_arm_hold()
		"rewrite":
			_activate()
		_:
			var step := _step_of_hit(kind)
			if step >= 0:
				_cursor[step] = index
			_activate()


func _wheel(dir: int) -> void:
	if _step == Step.BINDS:
		var rows := HatsuConditions.catalog().size()
		_bind_scroll = clampi(_bind_scroll + dir, 0, maxi(0, rows - BIND_VISIBLE))
	elif _step == Step.SHAPE:
		_adjust(-dir)
	else:
		_move(dir)


func _drag_to(at: Vector2) -> void:
	var track := _param_track(_drag_param)
	var value := snappedf(clampf((at.x - track.position.x) / track.size.x, 0.0, 1.0), PARAM_STEP)
	_set_param(_drag_param, value)


# --- Actions ----------------------------------------------------------------------------

func _go(step: int, quiet := false) -> void:
	_step = step as Step
	_reached = maxi(_reached, step) as Step
	_step_time = 0.0
	_cursor_time = 0.0
	_hold = 0.0
	_hold_armed = false
	_drag_param = -1
	match step:
		Step.CATEGORY:
			_cursor[step] = _design.category
		Step.FORM:
			_cursor[step] = maxi(0, HatsuForms.forms(_design.category).find(_design.form))
		Step.SHAPE:
			_cursor[step] = 0
		Step.BINDS:
			_cursor[step] = 0
			_bind_scroll = 0
		Step.NAME:
			_cursor[step] = 0
			if Settings.active_device == Settings.Device.KEYBOARD_MOUSE and not quiet:
				_name_edit.grab_focus.call_deferred()
				_name_edit.caret_column = _name_edit.text.length()
	if step != Step.NAME:
		_name_edit.release_focus()


func _tab_open(step: int) -> bool:
	if mode == Mode.REVIEW:
		return false
	return step <= _reached


func _back() -> void:
	if mode == Mode.REVIEW or _step == Step.CATEGORY:
		UiSounds.back()
		_close_request()
		return
	UiSounds.back()
	_go(_step - 1)


func _move(dir: int) -> void:
	var count := _rows(_step)
	if count <= 0:
		return
	var now: int = _cursor[_step]
	if _step == Step.CATEGORY:
		# Around the hexagon.
		_cursor[_step] = posmod(now + dir, NenType.COUNT)
	elif _step == Step.NAME:
		_cursor[_step] = clampi(now + dir, -1, count - 1)
		if _cursor[_step] == -1:
			_name_edit.grab_focus()
	else:
		_cursor[_step] = posmod(now + dir, count)
	if _step == Step.BINDS:
		var c: int = _cursor[_step]
		if c < _bind_scroll:
			_bind_scroll = c
		elif c >= _bind_scroll + BIND_VISIBLE and c < HatsuConditions.catalog().size():
			_bind_scroll = c - BIND_VISIBLE + 1
	_cursor_time = 0.0
	UiSounds.hover()


func _adjust(dir: int) -> void:
	match _step:
		Step.CATEGORY:
			_move(dir)
		Step.SHAPE:
			var params := HatsuForms.params(_design.form)
			var index: int = _cursor[Step.SHAPE]
			if index < params.size():
				_set_param(index, _design.param(params[index].id) + dir * PARAM_STEP)
		Step.BINDS:
			var catalog := HatsuConditions.catalog()
			var index: int = _cursor[Step.BINDS]
			if index < catalog.size():
				_set_level(index, _design.condition_level(catalog[index].id) + dir)


## Rows the cursor moves over on `step` (the last one often "continue").
func _rows(step: int) -> int:
	match step:
		Step.CATEGORY: return NenType.COUNT
		Step.FORM: return HatsuForms.forms(_design.category).size()
		Step.SHAPE: return HatsuForms.params(_design.form).size() + 1
		Step.BINDS: return HatsuConditions.catalog().size() + 1
		Step.NAME: return _name_ideas().size() + 1
	return 0


func _activate() -> void:
	if mode == Mode.REVIEW:
		if story:
			_refuse("Only Oboro can help you rewrite it. Forgetting costs memory.")
		else:
			UiSounds.press()
			mode = Mode.REWRITE
			_old = _design
			_design = HatsuDesign.from_dict(_old.to_dict())
			_design.sealed_at = 0
			_design.broken = {}
			_name_edit.text = _design.ability_name
			_go(Step.CATEGORY)
		return
	match _step:
		Step.CATEGORY:
			var category: int = _cursor[Step.CATEGORY]
			if NenType.affinity(_nen().nen_type, category) <= 0.0:
				_refuse("Only a Specialist can build in Specialization.")
				return
			UiSounds.press()
			if category != _design.category or not HatsuForms.has_form(_design.form):
				_design.category = category
				_choose_form(HatsuForms.default_form(category))
			_reached = maxi(_reached, Step.FORM) as Step
			_go(Step.FORM)
		Step.FORM:
			var forms := HatsuForms.forms(_design.category)
			var index: int = _cursor[Step.FORM]
			if index >= forms.size():
				return
			UiSounds.press()
			if forms[index] != _design.form:
				_choose_form(forms[index])
			_go(Step.SHAPE)
		Step.SHAPE:
			UiSounds.press()
			_go(Step.BINDS)
		Step.BINDS:
			var catalog := HatsuConditions.catalog()
			var index: int = _cursor[Step.BINDS]
			if index >= catalog.size():
				UiSounds.press()
				_go(Step.NAME)
				return
			var taken := _design.condition_level(catalog[index].id) >= 0
			_set_level(index, -1 if taken else 0)
		Step.NAME:
			var index: int = _cursor[Step.NAME]
			var ideas := _name_ideas()
			if index < 0:
				_name_edit.grab_focus()
			elif index < ideas.size():
				UiSounds.press()
				_name_edit.text = ideas[index]
				_on_name_changed(ideas[index])
			else:
				UiSounds.press()
				_go(Step.SEAL)
		Step.SEAL:
			_arm_hold()


func _choose_form(form: StringName) -> void:
	_design.form = form
	_design.params = HatsuForms.default_params(form)
	# Conditions that can't bind the new form fall away.
	for c: Dictionary in _design.conditions.duplicate():
		if not HatsuConditions.form_conflict(c.id, form, int(c.level)).is_empty():
			_design.conditions.erase(c)


func _set_param(index: int, value: float) -> void:
	var params := HatsuForms.params(_design.form)
	if index < 0 or index >= params.size():
		return
	var id: StringName = params[index].id
	var before := _design.param(id)
	value = clampf(snappedf(value, PARAM_STEP), 0.0, 1.0)
	if is_equal_approx(before, value):
		return
	_design.params[id] = value
	UiSounds.tick(value)


## Sets condition `index` of the catalog to severity `level` (-1 = not taken).
func _set_level(index: int, level: int) -> void:
	var entry: Dictionary = HatsuConditions.catalog()[index]
	var id: StringName = entry.id
	var levels: Array = entry.levels
	level = clampi(level, -1, levels.size() - 1)
	var now := _design.condition_level(id)
	if level == now:
		return
	if now < 0:
		# Taking it up: refuse what can't be held together.
		if _design.conditions.size() >= HatsuConditions.MAX_CONDITIONS:
			_refuse("A mind can keep at most %d conditions on one ability." % HatsuConditions.MAX_CONDITIONS)
			return
		for c: Dictionary in _design.conditions:
			var clash := HatsuConditions.conflict(id, c.id)
			if not clash.is_empty():
				_refuse(clash)
				return
	if level >= 0:
		var with_form := HatsuConditions.form_conflict(id, _design.form, level)
		if not with_form.is_empty():
			_refuse(with_form)
			return
	for c: Dictionary in _design.conditions.duplicate():
		if c.id == id:
			_design.conditions.erase(c)
	if level >= 0:
		_design.conditions.append({"id": id, "level": level})
	_cursor_time = 0.0
	if level >= 0 and entry.kind == HatsuConditions.Kind.VOW and level > now:
		# Swearing (or swearing harder): a low bell.
		StorySounds.play(&"bell_small", -14.0, 0.5 + 0.08 * level)
	UiSounds.toggle(level >= 0)


func _refuse(text: String) -> void:
	_note = text
	_note_left = 3.2
	_refuse_shake = 1.0
	UiSounds.back()


func _on_name_changed(text: String) -> void:
	_design.ability_name = text.strip_edges()


func _name_ideas() -> Array:
	return NAME_IDEAS.get(_design.category, [])


## The name it will be sealed with: the one written, else the form's own.
func _effective_name() -> String:
	var written := _design.ability_name.strip_edges()
	return written if not written.is_empty() else HatsuForms.form_name(_design.form)


## What still keeps it from being sealed.
func _problems() -> Array[String]:
	var nen := _nen()
	var probe := HatsuDesign.from_dict(_design.to_dict())
	probe.ability_name = _effective_name()
	var problems := probe.validate(nen.nen_type)
	var room := HatsuDesign.CAPACITY - scar_of(nen.progress) - _pending_scar
	var used := probe.capacity_used(nen.nen_type)
	if used <= HatsuDesign.CAPACITY + 0.001 and used > room + 0.001:
		problems.append("It needs %d of your memory, but the scarred mind holds only %d." % [ceili(used), floori(room)])
	return problems


# --- Sealing -----------------------------------------------------------------------------

func _arm_hold() -> void:
	if not _problems().is_empty():
		_refuse(_problems()[0])
		return
	if not _hold_armed:
		_hold_armed = true
		StorySounds.play(&"breath_in", -12.0)


func _step_hold(delta: float) -> void:
	if _step != Step.SEAL or mode == Mode.REVIEW:
		_hold = 0.0
		return
	var held := _mouse_hold or Input.is_action_pressed(&"ui_accept") or Input.is_action_pressed(&"interact")
	if _hold_armed and held:
		_hold = minf(1.0, _hold + delta / HOLD_TIME)
		if _hold >= 1.0:
			_hold_armed = false
			_mouse_hold = false
			_begin_seal()
	else:
		if _hold_armed and _hold > 0.05:
			UiSounds.back()
		_hold_armed = false
		_hold = move_toward(_hold, 0.0, delta * 3.0)


func _begin_seal() -> void:
	_ceremony = true
	_name_edit.release_focus()
	named = not _design.ability_name.strip_edges().is_empty()
	_design.ability_name = _effective_name()
	var vows := 0
	var limits := 0
	for c: Dictionary in _design.conditions:
		if HatsuConditions.is_vow(c.id):
			vows += 1
		else:
			limits += 1
	var line := "Unbound: no conditions, no vows."
	if limits + vows > 0:
		var parts: Array[String] = []
		if limits > 0:
			parts.append("%d condition%s" % [limits, "" if limits == 1 else "s"])
		if vows > 0:
			parts.append("%d vow%s" % [vows, "" if vows == 1 else "s"])
		line = "Bound by %s." % " and ".join(parts)
	var title := "%s  ·  %s" % [NenType.CATEGORY_NAMES[_design.category], HatsuForms.form_name(_design.form)]
	_scroll.play_name(_design.ability_name, title, line)
	print("[hatsu] sealing \"%s\": %s / %s, capacity %.1f, strength x%.2f" % [_design.ability_name,
		NenType.CATEGORY_NAMES[_design.category], _design.form, _design.capacity_used(_nen().nen_type),
		NenType.affinity(_nen().nen_type, _design.category) * _design.condition_multiplier()])


func _finish_seal() -> void:
	var nen := _nen()
	var design := _design
	design.sealed_at = int(Time.get_unix_time_from_system())
	var scar := scar_of(nen.progress) + _pending_scar
	nen.apply_design(design)
	if scar > 0.0:
		_set_scar(nen.progress, scar)
		var store := get_node_or_null(^"/root/Progress")
		if store and store.has_method("save_progress"):
			store.save_progress()
	_pending_scar = 0.0
	_old = null
	_ceremony = false
	mode = Mode.REVIEW
	sealed.emit(design)
	close()


# --- Drawing: the sheet ---------------------------------------------------------------------

func _draw_sheet() -> void:
	_hits.clear()
	if _design == null or _nen() == null:
		return
	_draw_header()
	match _step:
		Step.CATEGORY: _draw_category()
		Step.FORM: _draw_form()
		Step.SHAPE: _draw_shape()
		Step.BINDS: _draw_binds()
		Step.NAME: _draw_name()
		Step.SEAL: _draw_seal()
	_draw_footer()


func _draw_header() -> void:
	var s := _sheet
	s.draw_string(_ink.brush, Vector2(42, 96), "発", HORIZONTAL_ALIGNMENT_LEFT, -1, 64, HatsuInk.INK)
	_ink.spaced(s, _ink.serif, "HATSU", Vector2(124, 56), 15, 6.0, HatsuInk.INK_SOFT)
	var line := "An ability of your own, born of what you are."
	match mode:
		Mode.REVIEW: line = "Sealed. What you made, as you made it."
		Mode.REWRITE: line = "Rewriting it. What is forgotten leaves a scar." if story else "Rewriting it, freely: this is free training."
	s.draw_string(_ink.italic, Vector2(124, 82), line, HORIZONTAL_ALIGNMENT_LEFT, 330, 14, HatsuInk.RUST)
	# The steps, as tabs.
	var x0 := 448.0
	var tab_w := 94.0
	for i in STEP_NAMES.size():
		var rect := Rect2(x0 + i * tab_w, 30, tab_w - 4, 72)
		var current := i == _step
		var can_open := _tab_open(i)
		var done := i < _reached and not current
		var alpha := 1.0 if current else (0.75 if can_open else 0.3)
		if mode == Mode.REVIEW and i == Step.SEAL:
			alpha = 1.0
		var color := HatsuInk.INK if current else HatsuInk.INK_SOFT
		s.draw_string(_ink.brush if current else _ink.kanji, Vector2(rect.position.x, rect.position.y + 34), STEP_NUMERALS[i],
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 28 if current else 24, Color(color, alpha))
		s.draw_string(_ink.bold if current else _ink.serif, Vector2(rect.position.x, rect.position.y + 56), STEP_NAMES[i],
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 12, Color(color, alpha))
		if current:
			_ink.brush_rule(s, Vector2(rect.position.x + 14, rect.position.y + 66), rect.size.x - 28, 0.9, HatsuInk.SEAL_RED, 3.0)
		elif done:
			# A small tick of the brush.
			var c := Vector2(rect.end.x - 18, rect.position.y + 16)
			s.draw_polyline(PackedVector2Array([c + Vector2(-5, 0), c + Vector2(-1, 4), c + Vector2(6, -6)]), Color(HatsuInk.INK_SOFT, 0.7), 2.0, true)
		if can_open:
			_hits.append([rect, "tab", i, 0])
	_ink.brush_rule(s, Vector2(40, 116), SHEET.x - 80, 0.5)


func _draw_footer() -> void:
	var s := _sheet
	var y := SHEET.y - 26
	_ink.brush_rule(s, Vector2(40, y - 26), SHEET.x - 80, 0.25)
	var pad := Settings.active_device == Settings.Device.CONTROLLER
	var arrows := "D-pad" if pad else "Arrows"
	var accept := Settings.hint(&"ui_accept", "Enter")
	var cancel := Settings.hint(&"ui_cancel", "Esc")
	var hint := ""
	match _step:
		Step.CATEGORY: hint = "%s  move round the hexagon   ·   %s  choose" % [arrows, accept]
		Step.FORM: hint = "%s  choose   ·   %s  take this form" % [arrows, accept]
		Step.SHAPE: hint = "Up/Down  part   ·   Left/Right  push it further or pull it back   ·   %s  continue" % accept
		Step.BINDS: hint = "Up/Down  choose   ·   Left/Right  severity   ·   %s  take or drop it" % accept
		Step.NAME: hint = "Type a name   ·   Down  ideas   ·   %s  continue" % accept
		Step.SEAL: hint = "Hold %s  to seal" % accept
	if mode == Mode.REVIEW:
		hint = "%s  rewrite it" % accept if not story else "Only Oboro can help you rewrite it."
	hint += "   ·   %s  %s" % [cancel, "close" if _step == Step.CATEGORY or mode == Mode.REVIEW else "back"]
	s.draw_string(_ink.italic, Vector2(44, y), hint, HORIZONTAL_ALIGNMENT_LEFT, SHEET.x - 360, 13, Color(HatsuInk.INK_FAINT, 0.95))
	if _note_left > 0.0:
		var shake := sin(_time * 60.0) * 3.0 * _refuse_shake
		var alpha := minf(1.0, _note_left * 2.0)
		s.draw_string(_ink.italic, Vector2(44 + shake, y - 38), _note, HORIZONTAL_ALIGNMENT_LEFT, SHEET.x - 88, 15,
			Color(HatsuInk.VOW_RED, alpha))


# --- Step one: category ------------------------------------------------------------------

func _hex(i: int, radius: float) -> Vector2:
	var angle := i * TAU / 6.0
	return HEX_CENTRE + Vector2(sin(angle), -cos(angle)) * radius


func _draw_category() -> void:
	var s := _sheet
	var own := _nen().nen_type
	var appear := HatsuInk.ease_out(_step_time * 1.8)
	# The grid and the user's affinity shape.
	for level: float in [0.5, 1.0]:
		var grid := PackedVector2Array()
		for i in 7:
			grid.append(_hex(i % 6, HEX_RADIUS * level))
		s.draw_polyline(grid, Color(HatsuInk.INK, 0.18 if level < 1.0 else 0.4), 1.2, true)
	var shape := PackedVector2Array()
	for i in 6:
		shape.append(_hex(i, HEX_RADIUS * NenType.affinity(own, i) * appear))
	s.draw_colored_polygon(shape, Color(HatsuInk.INK, 0.1))
	var outline := shape.duplicate()
	outline.append(shape[0])
	s.draw_polyline(outline, Color(HatsuInk.INK, 0.7), 2.0, true)
	var chosen := _reached > Step.CATEGORY or mode != Mode.CREATE
	for i in 6:
		var at := _hex(i, HEX_RADIUS)
		var locked := NenType.affinity(own, i) <= 0.0
		var is_own := i == own
		var is_chosen := chosen and i == _design.category
		var kanji: String = (NenType.KANJI[i] as String).left(1)
		if is_chosen:
			s.draw_circle(at, NODE_RADIUS, Color(HatsuInk.INK, 0.92), true, -1.0, true)
			s.draw_string(_ink.brush, at + Vector2(-NODE_RADIUS, 13), kanji, HORIZONTAL_ALIGNMENT_CENTER, NODE_RADIUS * 2, 36,
				HatsuInk.PAPER)
		else:
			s.draw_circle(at, NODE_RADIUS, Color(HatsuInk.PAPER, 0.85), true, -1.0, true)
			s.draw_arc(at, NODE_RADIUS, 0, TAU, 48, Color(HatsuInk.INK, 0.25 if locked else 0.55), 1.4, true)
			s.draw_string(_ink.brush if not locked else _ink.kanji, at + Vector2(-NODE_RADIUS, 13), kanji, HORIZONTAL_ALIGNMENT_CENTER,
				NODE_RADIUS * 2, 36, Color(HatsuInk.INK, 0.25 if locked else 0.9))
		if is_own:
			s.draw_arc(at, NODE_RADIUS + 5, 0, TAU, 56, Color(HatsuInk.SEAL_RED, 0.85), 2.0, true)
		if locked:
			_ink.stamp(s, at + Vector2(8, 2), 26.0, "封", 0.85)
		# Labels: above the top node, below the rest.
		var label_y := at.y - NODE_RADIUS - 34 if i == 0 else at.y + NODE_RADIUS + 32
		var name_text: String = (NenType.CATEGORY_NAMES[i] as String).to_upper()
		var faint := 0.35 if locked else 1.0
		s.draw_string(_ink.bold, Vector2(at.x - 90, label_y), name_text, HORIZONTAL_ALIGNMENT_CENTER, 180, 12, Color(HatsuInk.INK, faint))
		var aff := "locked" if locked else "%d%%%s" % [roundi(NenType.affinity(own, i) * 100.0), "  · yours" if is_own else ""]
		s.draw_string(_ink.italic, Vector2(at.x - 90, label_y + 16), aff, HORIZONTAL_ALIGNMENT_CENTER, 180, 13,
			Color(HatsuInk.SEAL_RED if is_own else (HatsuInk.RUST if locked else HatsuInk.INK_SOFT), faint))
		_hits.append([Rect2(at - Vector2.ONE * (NODE_RADIUS + 6), Vector2.ONE * (NODE_RADIUS + 6) * 2), "category", i, 0])
	# The cursor: an ensō swept round the node.
	var cursor: int = _cursor[Step.CATEGORY]
	var shake := Vector2(sin(_time * 60.0) * 4.0 * _refuse_shake, 0)
	_ink.enso(s, _hex(cursor, HEX_RADIUS) + shake, NODE_RADIUS + 14, HatsuInk.ease_out(_cursor_time * 3.0),
		Color(HatsuInk.INK, 0.85), 7.0, cursor * 0.7)
	_draw_category_detail(cursor, own)


func _draw_category_detail(category: int, own: int) -> void:
	var s := _sheet
	var x := 560.0
	var w := SHEET.x - x - 48
	var affinity := NenType.affinity(own, category)
	var locked := affinity <= 0.0
	s.draw_string(_ink.brush, Vector2(x - 4, 214), NenType.KANJI[category], HORIZONTAL_ALIGNMENT_LEFT, -1, 58,
		Color(HatsuInk.INK, 0.4 if locked else 1.0))
	s.draw_string(_ink.bold, Vector2(x, 256), (NenType.CATEGORY_NAMES[category] as String).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 22,
		HatsuInk.INK)
	var distance := NenType.distance(own, category)
	var where: String = ["your own category", "a neighbour of your type", "two steps from your type", "the far side of the hexagon"][distance]
	var line := "Only a Specialist can build here." if locked else "Affinity %d%%: %s." % [roundi(affinity * 100.0), where]
	s.draw_string(_ink.italic, Vector2(x, 284), line, HORIZONTAL_ALIGNMENT_LEFT, w, 16, HatsuInk.VOW_RED if locked else HatsuInk.RUST)
	_ink.ink_bar(s, Rect2(x, 298, w, 9), affinity * HatsuInk.ease_out(_cursor_time * 2.5), HatsuInk.INK, 0.9, category * 5)
	var y := _ink.wrapped(s, _ink.italic, CATEGORY_LINES[category], Vector2(x, 346), w, 16, HatsuInk.INK_SOFT, 4, 6)
	if not locked and distance > 0:
		y = _ink.wrapped(s, _ink.italic, "Built here it takes ×%.2f of the memory it would in your own category." % HatsuDesign.DISTANCE_COST[distance],
			Vector2(x, y + 10), w, 14, HatsuInk.INK_FAINT, 2)
	y += 24
	s.draw_string(_ink.bold, Vector2(x, y), "FORMS", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HatsuInk.INK)
	y += 24
	for form in HatsuForms.forms(category):
		s.draw_string(_ink.serif, Vector2(x + 14, y), HatsuForms.form_name(form), HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			Color(HatsuInk.INK, 0.4 if locked else 0.9))
		s.draw_circle(Vector2(x + 4, y - 5), 2.5, Color(HatsuInk.INK, 0.6), true, -1.0, true)
		y += 24


# --- Step two: form ------------------------------------------------------------------------

func _draw_form() -> void:
	var s := _sheet
	var forms := HatsuForms.forms(_design.category)
	var cursor: int = _cursor[Step.FORM]
	var x := 44.0
	var w := 470.0
	s.draw_string(_ink.kanji, Vector2(x, 168), NenType.KANJI[_design.category], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, HatsuInk.INK)
	s.draw_string(_ink.bold, Vector2(x + 96, 166), (NenType.CATEGORY_NAMES[_design.category] as String).to_upper() + ": ITS FORMS",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HatsuInk.INK_SOFT)
	for i in forms.size():
		var form := forms[i]
		var rect := Rect2(x - 10, 196 + i * 112, w + 20, 100)
		if i == cursor:
			_ink.wash(s, Rect2(rect.position + Vector2(0, 8), rect.size - Vector2(0, 16)), HatsuInk.INK, 0.1, i * 9 + 3)
			_ink.enso(s, Vector2(rect.position.x + 4, rect.position.y + 30), 9.0, HatsuInk.ease_out(_cursor_time * 4.0),
				Color(HatsuInk.SEAL_RED, 0.9), 3.0)
		var chosen := form == _design.form
		s.draw_string(_ink.bold, Vector2(x + 18, rect.position.y + 36), HatsuForms.form_name(form), HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
			HatsuInk.INK)
		if chosen:
			_ink.stamp(s, Vector2(rect.end.x - 120, rect.position.y + 14), 24.0, "選", 0.9)
		s.draw_string(_ink.serif, Vector2(x, rect.position.y + 34), "%d" % roundi(HatsuForms.complexity(form)), HORIZONTAL_ALIGNMENT_RIGHT,
			w - 10, 18, HatsuInk.INK_SOFT)
		s.draw_string(_ink.italic, Vector2(x, rect.position.y + 50), "memory", HORIZONTAL_ALIGNMENT_RIGHT, w - 10, 11, HatsuInk.INK_FAINT)
		_ink.wrapped(s, _ink.italic, HatsuForms.form_description(form), Vector2(x + 18, rect.position.y + 60), w - 90, 13,
			HatsuInk.INK_SOFT, 2)
		_hits.append([rect, "form", i, 0])
	if cursor < forms.size():
		_draw_form_detail(forms[cursor])


func _draw_form_detail(form: StringName) -> void:
	var s := _sheet
	var x := 580.0
	var w := SHEET.x - x - 48
	s.draw_string(_ink.serif, Vector2(x, 206), HatsuForms.form_name(form), HORIZONTAL_ALIGNMENT_LEFT, -1, 34, HatsuInk.INK)
	_ink.brush_rule(s, Vector2(x, 222), w, 0.45)
	var y := _ink.wrapped(s, _ink.italic, HatsuForms.form_description(form), Vector2(x, 252), w, 16, HatsuInk.INK_SOFT, 5, 6)
	y += 18
	s.draw_string(_ink.bold, Vector2(x, y), "WHAT CAN BE TUNED", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HatsuInk.INK)
	y += 26
	for p in HatsuForms.params(form):
		s.draw_string(_ink.serif, Vector2(x, y), String(p.label), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, HatsuInk.INK)
		s.draw_string(_ink.italic, Vector2(x, y), "up to %d" % roundi(p.cost), HORIZONTAL_ALIGNMENT_RIGHT, w, 13, HatsuInk.INK_FAINT)
		y = _ink.wrapped(s, _ink.italic, String(p.description), Vector2(x + 14, y + 19), w - 14, 13, HatsuInk.INK_SOFT, 2) + 8
	var probe := HatsuDesign.new()
	probe.category = _design.category
	probe.form = form
	probe.params = HatsuForms.default_params(form)
	var used := probe.capacity_used(_nen().nen_type)
	s.draw_string(_ink.italic, Vector2(x, minf(y + 14, 712)), "As it comes: %d of your memory." % ceili(used), HORIZONTAL_ALIGNMENT_LEFT, w, 15,
		HatsuInk.RUST)


# --- Step three: shape -----------------------------------------------------------------------

func _param_track(index: int) -> Rect2:
	return Rect2(64, 236 + index * 106 + 46, 600, 14)


func _draw_shape() -> void:
	var s := _sheet
	var params := HatsuForms.params(_design.form)
	var cursor: int = _cursor[Step.SHAPE]
	s.draw_string(_ink.serif, Vector2(44, 176), HatsuForms.form_name(_design.form), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, HatsuInk.INK)
	s.draw_string(_ink.italic, Vector2(44, 202), "Every part pushed further takes more of your mind to hold. Half is the technique as it comes.",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HatsuInk.INK_SOFT)
	for i in params.size():
		var p: Dictionary = params[i]
		var top := 236.0 + i * 106
		var row := Rect2(34, top, 960, 96)
		if i == cursor:
			_ink.wash(s, Rect2(row.position + Vector2(0, 4), row.size - Vector2(0, 8)), HatsuInk.INK, 0.08, i * 7 + 2)
		var value := _design.param(p.id)
		s.draw_string(_ink.bold, Vector2(64, top + 28), String(p.label), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, HatsuInk.INK)
		s.draw_string(_ink.italic, Vector2(220, top + 28), String(p.description), HORIZONTAL_ALIGNMENT_LEFT, 450, 13, HatsuInk.INK_SOFT)
		var track := _param_track(i)
		# The track: a faint guide with the halfway mark, then the stroke.
		s.draw_line(Vector2(track.position.x + track.size.x * 0.5, track.position.y - 6),
			Vector2(track.position.x + track.size.x * 0.5, track.end.y + 6), Color(HatsuInk.INK_FAINT, 0.5), 1.0, true)
		_ink.ink_bar(s, track, value, HatsuInk.INK, 0.95, i * 13 + 5)
		var knob := Vector2(track.position.x + track.size.x * value, track.get_center().y)
		s.draw_circle(knob, 11.0 if i == cursor else 9.0, Color(HatsuInk.PAPER, 1.0), true, -1.0, true)
		s.draw_circle(knob, 11.0 if i == cursor else 9.0, Color(HatsuInk.INK, 0.9), false, 2.5, true)
		if i == cursor:
			s.draw_circle(knob, 4.0, HatsuInk.SEAL_RED, true, -1.0, true)
		s.draw_string(_ink.serif, Vector2(700, top + 60), "%d%%" % roundi(value * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, HatsuInk.INK)
		s.draw_string(_ink.italic, Vector2(790, top + 52), "%.1f memory" % (float(p.cost) * value), HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			HatsuInk.INK_SOFT)
		s.draw_string(_ink.italic, Vector2(790, top + 70), "of up to %d" % roundi(p.cost), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			HatsuInk.INK_FAINT)
		_hits.append([row, "param", i, 0])
		_hits.append([track.grow_individual(14, 16, 14, 16), "param_track", i, 0])
	_draw_continue(params.size(), cursor == params.size(), 236.0 + params.size() * 106 + 10, "param")


func _draw_continue(index: int, selected: bool, y: float, kind: String) -> void:
	var s := _sheet
	var rect := Rect2(SHEET.x - 290, y, 240, 44)
	if selected:
		_ink.wash(s, rect, HatsuInk.INK, 0.12, 17)
	s.draw_string(_ink.bold, Vector2(rect.position.x, rect.position.y + 29), "CONTINUE  ▸", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 15,
		HatsuInk.INK if selected else HatsuInk.INK_SOFT)
	_hits.append([rect, kind, index, 0])


# --- Step four: limits and vows -----------------------------------------------------------------

func _draw_binds() -> void:
	var s := _sheet
	var catalog := HatsuConditions.catalog()
	var cursor: int = _cursor[Step.BINDS]
	var x := 44.0
	var w := 560.0
	s.draw_string(_ink.italic, Vector2(x, 142), "A limitation is power. A vow is power with a price. At most %d." % HatsuConditions.MAX_CONDITIONS,
		HORIZONTAL_ALIGNMENT_LEFT, w + 40, 14, HatsuInk.INK_SOFT)
	var last := mini(catalog.size(), _bind_scroll + BIND_VISIBLE)
	for i in range(_bind_scroll, last):
		var entry: Dictionary = catalog[i]
		var top := BIND_TOP + (i - _bind_scroll) * BIND_ROW
		var row := Rect2(x - 8, top, w + 16, BIND_ROW - 4)
		var level := _design.condition_level(entry.id)
		var taken := level >= 0
		var vow: bool = entry.kind == HatsuConditions.Kind.VOW
		if i == cursor:
			_ink.wash(s, row, HatsuInk.VOW_RED if vow else HatsuInk.INK, 0.1, i * 5 + 1)
		var alpha := 1.0 if taken else 0.62
		var mark: String = KIND_KANJI[entry.kind]
		if taken:
			_ink.stamp(s, Vector2(x, top + 7), 30.0, mark, 0.95, HatsuInk.VOW_RED if vow else HatsuInk.INK_SOFT)
		else:
			s.draw_rect(Rect2(x, top + 7, 30, 30), Color(HatsuInk.VOW_RED if vow else HatsuInk.INK, 0.35), false, 1.2)
			s.draw_string(_ink.kanji, Vector2(x, top + 30), mark, HORIZONTAL_ALIGNMENT_CENTER, 30, 19,
				Color(HatsuInk.VOW_RED if vow else HatsuInk.INK, 0.55))
		s.draw_string(_ink.bold, Vector2(x + 44, top + 20), String(entry.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(HatsuInk.INK, alpha))
		var levels: Array = entry.levels
		var shown_level := level if taken else 0
		var sub: String = levels[shown_level].label
		if vow:
			s.draw_string(_ink.italic, Vector2(x + 44, top + 39), "If broken: " + sub.to_lower(), HORIZONTAL_ALIGNMENT_LEFT, 330, 13,
				Color(HatsuInk.VOW_RED, 1.0 if taken else 0.6))
		else:
			s.draw_string(_ink.italic, Vector2(x + 44, top + 39), sub, HORIZONTAL_ALIGNMENT_LEFT, 330, 13, Color(HatsuInk.INK_SOFT, alpha))
		# Severity: one pip per level, filled up to the one chosen.
		for l in levels.size():
			var pip := Vector2(x + 410 + l * 20, top + 16)
			var filled := taken and l <= level
			var pip_color := HatsuInk.VOW_RED if vow else HatsuInk.INK
			if filled:
				s.draw_circle(pip, 6.0, pip_color, true, -1.0, true)
			else:
				s.draw_arc(pip, 6.0, 0, TAU, 20, Color(pip_color, 0.4), 1.2, true)
			_hits.append([Rect2(pip - Vector2(9, 9), Vector2(18, 18)), "level", i, l])
		var weight: float = levels[shown_level].weight
		s.draw_string(_ink.serif, Vector2(x, top + 21), "+%.2f" % weight, HORIZONTAL_ALIGNMENT_RIGHT, w, 14,
			Color(HatsuInk.VOW_RED if vow else HatsuInk.INK, alpha))
		s.draw_string(_ink.italic, Vector2(x, top + 38), "weight", HORIZONTAL_ALIGNMENT_RIGHT, w, 11, Color(HatsuInk.INK_FAINT, alpha))
		_hits.append([row, "bind", i, 0])
	# More above or below.
	if _bind_scroll > 0:
		s.draw_string(_ink.serif, Vector2(x, BIND_TOP - 2), "▴", HORIZONTAL_ALIGNMENT_RIGHT, w + 30, 14, HatsuInk.INK_FAINT)
	if last < catalog.size():
		s.draw_string(_ink.serif, Vector2(x, BIND_TOP + BIND_VISIBLE * BIND_ROW + 4), "▾  more", HORIZONTAL_ALIGNMENT_RIGHT, w + 30, 13,
			HatsuInk.INK_FAINT)
	s.draw_string(_ink.italic, Vector2(x, 724), "%d of %d taken   ·   strength from them ×%.2f" % [_design.conditions.size(),
		HatsuConditions.MAX_CONDITIONS, _design.condition_multiplier()], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HatsuInk.RUST)
	_draw_continue(catalog.size(), cursor == catalog.size(), 698, "bind")
	if cursor < catalog.size():
		_draw_bind_detail(catalog[cursor])


func _draw_bind_detail(entry: Dictionary) -> void:
	var s := _sheet
	var x := 650.0
	var w := SHEET.x - x - 44
	var vow: bool = entry.kind == HatsuConditions.Kind.VOW
	var level := _design.condition_level(entry.id)
	var ink_color := HatsuInk.VOW_RED if vow else HatsuInk.INK
	s.draw_string(_ink.brush, Vector2(x - 2, 200), KIND_KANJI[entry.kind], HORIZONTAL_ALIGNMENT_LEFT, -1, 48, ink_color)
	s.draw_string(_ink.bold, Vector2(x + 62, 172), (HatsuConditions.KIND_NAMES[entry.kind] as String).to_upper(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink_color)
	s.draw_string(_ink.serif, Vector2(x + 62, 200), String(entry.name), HORIZONTAL_ALIGNMENT_LEFT, w - 62, 24, HatsuInk.INK)
	var y := _ink.wrapped(s, _ink.italic, String(entry.description), Vector2(x, 238), w, 15, HatsuInk.INK_SOFT, 4, 5)
	y = _ink.wrapped(s, _ink.italic, KIND_LINES[entry.kind], Vector2(x, y + 6), w, 13, HatsuInk.INK_FAINT, 3)
	y += 16
	s.draw_string(_ink.bold, Vector2(x, y), "THE PRICE SWORN" if vow else "SEVERITY", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink_color)
	y += 10
	var levels: Array = entry.levels
	for l in levels.size():
		var chosen := l == level
		var top := y + l * 44
		if chosen:
			_ink.wash(s, Rect2(x - 6, top + 4, w + 12, 38), ink_color, 0.12, l * 3 + 7)
		s.draw_string(_ink.serif, Vector2(x + 8, top + 28), String(levels[l].label), HORIZONTAL_ALIGNMENT_LEFT, w - 80, 15,
			Color(ink_color, 1.0 if chosen else 0.7))
		s.draw_string(_ink.serif, Vector2(x, top + 28), "+%.2f" % float(levels[l].weight), HORIZONTAL_ALIGNMENT_RIGHT, w - 6, 14,
			Color(ink_color, 1.0 if chosen else 0.6))
		_hits.append([Rect2(x - 6, top + 4, w + 12, 38), "level", _cursor[Step.BINDS], l])
	y += levels.size() * 44 + 18
	if vow:
		# The penalty in stern red ink, ruled off above and below.
		_ink.brush_rule(s, Vector2(x, y), w, 0.8, HatsuInk.VOW_RED, 2.5)
		var sworn: String = levels[maxi(level, 0)].label
		s.draw_string(_ink.bold, Vector2(x, y + 28), "IF BROKEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HatsuInk.VOW_RED)
		var after := _ink.wrapped(s, _ink.brush, sworn + ".", Vector2(x, y + 58), w, 20, HatsuInk.VOW_RED, 2)
		if level < 0:
			s.draw_string(_ink.italic, Vector2(x, after + 2), "(not sworn yet: %s to swear it)" % Settings.hint(&"ui_accept", "Enter"),
				HORIZONTAL_ALIGNMENT_LEFT, w, 12, Color(HatsuInk.VOW_RED, 0.7))
			after += 18
		_ink.brush_rule(s, Vector2(x, after + 6), w, 0.8, HatsuInk.VOW_RED, 2.5)
	elif level < 0:
		s.draw_string(_ink.italic, Vector2(x, y + 6), "Not taken.  %s to take it." % Settings.hint(&"ui_accept", "Enter"),
			HORIZONTAL_ALIGNMENT_LEFT, w, 13, HatsuInk.INK_FAINT)


# --- Step five: name ------------------------------------------------------------------------------

func _draw_name() -> void:
	var s := _sheet
	s.draw_string(_ink.brush, Vector2(0, 184), "名", HORIZONTAL_ALIGNMENT_CENTER, SHEET.x, 44, HatsuInk.INK)
	s.draw_string(_ink.italic, Vector2(0, 208), "Name it. A name is the handle you reach for when there is no time to think.",
		HORIZONTAL_ALIGNMENT_CENTER, SHEET.x, 15, HatsuInk.INK_SOFT)
	_name_edit.placeholder_text = HatsuForms.form_name(_design.form)
	var editing := _name_edit.has_focus()
	var line_y := 312.0
	_ink.brush_rule(s, Vector2(130, line_y), SHEET.x - 260, 0.9 if editing else 0.55, HatsuInk.SEAL_RED if editing else HatsuInk.INK, 3.0)
	_hits.append([Rect2(_name_edit.position, _name_edit.size), "name_field", -1, 0])
	var count := "%d / %d" % [_name_edit.text.length(), HatsuDesign.MAX_NAME_LENGTH]
	s.draw_string(_ink.italic, Vector2(130, line_y + 24), count, HORIZONTAL_ALIGNMENT_RIGHT, SHEET.x - 260, 12, HatsuInk.INK_FAINT)
	if _design.ability_name.strip_edges().is_empty():
		s.draw_string(_ink.italic, Vector2(130, line_y + 24), "Left blank, it will simply be called \"%s\"." % HatsuForms.form_name(_design.form),
			HORIZONTAL_ALIGNMENT_LEFT, SHEET.x - 360, 13, HatsuInk.RUST)
	# Ideas, for a controller or a blank mind.
	var cursor: int = _cursor[Step.NAME]
	s.draw_string(_ink.bold, Vector2(0, 392), "OR TAKE ONE", HORIZONTAL_ALIGNMENT_CENTER, SHEET.x, 12, HatsuInk.INK_SOFT)
	var ideas := _name_ideas()
	for i in ideas.size():
		var rect := Rect2(SHEET.x * 0.5 - 220, 404 + i * 52, 440, 46)
		if i == cursor and not editing:
			_ink.wash(s, rect, HatsuInk.INK, 0.1, i * 11 + 4)
		s.draw_string(_ink.serif, Vector2(rect.position.x, rect.position.y + 31), ideas[i], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 22,
			HatsuInk.INK if i == cursor and not editing else HatsuInk.INK_SOFT)
		_hits.append([rect, "idea", i, 0])
	_draw_continue(ideas.size(), cursor == ideas.size() and not editing, 404 + ideas.size() * 52 + 14, "idea")


# --- Step six: seal (and review) -----------------------------------------------------------------

func _draw_seal() -> void:
	var s := _sheet
	var nen := _nen()
	var x := 44.0
	var w := 540.0
	var category := _design.category
	s.draw_string(_ink.kanji, Vector2(x, 168), NenType.KANJI[category], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, HatsuInk.INK_SOFT)
	s.draw_string(_ink.bold, Vector2(x + 96, 166), "%s  ·  %s" % [(NenType.CATEGORY_NAMES[category] as String).to_upper(),
		HatsuForms.form_name(_design.form).to_upper()], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HatsuInk.INK_SOFT)
	var title := _effective_name()
	var title_size := 46
	while title_size > 24 and _ink.width(_ink.brush, title, title_size) > w:
		title_size -= 2
	s.draw_string(_ink.brush, Vector2(x - 2, 226), title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size,
		HatsuInk.INK if not _design.ability_name.strip_edges().is_empty() else Color(HatsuInk.INK, 0.55))
	_ink.brush_rule(s, Vector2(x, 244), w, 0.5)
	var y := _ink.wrapped(s, _ink.italic, HatsuForms.form_description(_design.form), Vector2(x, 272), w, 14, HatsuInk.INK_SOFT, 3)
	y += 10
	var params := HatsuForms.params(_design.form)
	for i in params.size():
		var p: Dictionary = params[i]
		var col := i % 2
		var at := Vector2(x + col * (w * 0.5 + 10), y + (i / 2) * 40)
		s.draw_string(_ink.serif, at + Vector2(0, 14), String(p.label), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HatsuInk.INK)
		s.draw_string(_ink.serif, at + Vector2(0, 14), "%d%%" % roundi(_design.param(p.id) * 100.0), HORIZONTAL_ALIGNMENT_RIGHT,
			w * 0.5 - 20, 13, HatsuInk.INK_SOFT)
		_ink.ink_bar(s, Rect2(at + Vector2(0, 22), Vector2(w * 0.5 - 20, 6)), _design.param(p.id), HatsuInk.INK, 0.85, i * 3 + 1)
	y += ceili(params.size() / 2.0) * 40 + 16
	s.draw_string(_ink.bold, Vector2(x, y), "BOUND BY", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, HatsuInk.INK)
	y += 12
	if _design.conditions.is_empty():
		s.draw_string(_ink.italic, Vector2(x, y + 20), "Nothing. Honest, and weaker for it.", HORIZONTAL_ALIGNMENT_LEFT, w, 14, HatsuInk.INK_SOFT)
	for c: Dictionary in _design.conditions:
		var vow := HatsuConditions.is_vow(c.id)
		var level := HatsuConditions.level(c.id, int(c.level))
		_ink.stamp(s, Vector2(x, y + 4), 26.0, KIND_KANJI[HatsuConditions.kind(c.id)], 0.95, HatsuInk.VOW_RED if vow else HatsuInk.INK_SOFT)
		s.draw_string(_ink.bold, Vector2(x + 38, y + 22), HatsuConditions.condition_name(c.id), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HatsuInk.INK)
		var detail: String = ("if broken: " + String(level.label).to_lower()) if vow else String(level.label)
		s.draw_string(_ink.italic, Vector2(x + 200, y + 22), detail, HORIZONTAL_ALIGNMENT_LEFT, w - 200, 13,
			HatsuInk.VOW_RED if vow else HatsuInk.INK_SOFT)
		y += 36
	_draw_seal_widget(nen)


func _draw_seal_widget(nen: NenController) -> void:
	var s := _sheet
	var centre := Vector2(812, 410)
	var radius := 112.0
	var w := 380.0
	if mode == Mode.REVIEW:
		_ink.stamp(s, centre - Vector2.ONE * 70, 140.0, "封", 0.95)
		var when := Time.get_datetime_string_from_unix_time(_design.sealed_at).left(10)
		s.draw_string(_ink.italic, Vector2(centre.x - w * 0.5, centre.y + 110), "Sealed on %s." % when, HORIZONTAL_ALIGNMENT_CENTER, w, 15,
			HatsuInk.INK_SOFT)
		var note := "Only Oboro can help you rewrite it, and forgetting it costs memory." if story else \
			"%s  rewrite it (free training: no cost)" % Settings.hint(&"ui_accept", "Enter")
		_ink.wrapped(s, _ink.italic, note, Vector2(centre.x - w * 0.5, centre.y + 140), w, 14, HatsuInk.RUST, 3)
		if not story:
			_hits.append([Rect2(centre.x - w * 0.5, centre.y + 120, w, 40), "rewrite", 0, 0])
		var broken := _design.broken
		if not broken.is_empty():
			s.draw_string(_ink.bold, Vector2(centre.x - w * 0.5, centre.y + 200), "A VOW WAS BROKEN", HORIZONTAL_ALIGNMENT_CENTER, w, 14,
				HatsuInk.VOW_RED)
		return
	var problems := _problems()
	var can_seal := problems.is_empty()
	# The ensō to hold: dashed while waiting, brushed round as it is held.
	if _hold <= 0.0:
		for i in 24:
			var a0 := TAU * i / 24.0
			s.draw_arc(centre, radius, a0, a0 + TAU / 48.0, 4, Color(HatsuInk.INK, 0.3 if can_seal else 0.15), 2.0, true)
	_ink.enso(s, centre, radius, _hold, Color(HatsuInk.INK, 0.95), 12.0, 0.4)
	var glyph_alpha := (0.25 + 0.75 * _hold) if can_seal else 0.12
	var breathe := 1.0 + 0.03 * sin(_time * 3.0) * (1.0 if can_seal and _hold <= 0.0 else 0.0)
	var glyph_size := int(96 * breathe)
	s.draw_string(_ink.brush, Vector2(centre.x - 80, centre.y + glyph_size * 0.36), "封", HORIZONTAL_ALIGNMENT_CENTER, 160, glyph_size,
		Color(HatsuInk.SEAL_RED.lerp(HatsuInk.INK, 1.0 - _hold), glyph_alpha))
	_hits.append([Rect2(centre - Vector2.ONE * radius, Vector2.ONE * radius * 2), "seal", 0, 0])
	var y := centre.y + radius + 40
	if can_seal:
		s.draw_string(_ink.bold, Vector2(centre.x - w * 0.5, y), "HOLD %s TO SEAL" % Settings.hint(&"ui_accept", "Enter").to_upper(),
			HORIZONTAL_ALIGNMENT_CENTER, w, 14, HatsuInk.INK)
		var line := "Once sealed, it is part of you."
		if story:
			line += " Changing it later means forgetting it, and forgetting leaves a scar."
		_ink.wrapped(s, _ink.italic, line, Vector2(centre.x - w * 0.5, y + 24), w, 13, HatsuInk.INK_SOFT, 3)
	else:
		s.draw_string(_ink.bold, Vector2(centre.x - w * 0.5, y), "NOT YET", HORIZONTAL_ALIGNMENT_CENTER, w, 14, HatsuInk.VOW_RED)
		y += 10
		for problem in problems:
			y = _ink.wrapped(s, _ink.italic, problem, Vector2(centre.x - w * 0.5, y + 16), w, 13, HatsuInk.VOW_RED, 2) - 2
