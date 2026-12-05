class_name HatsuBuilder
extends CanvasLayer
## Designing a Hatsu: a washi sheet written in sumi ink, with the dark
## capacity panel (HatsuCapacityPanel) beside it, over the paused, blurred
## game. A Hatsu is composed from parts (HatsuParts): up to three moves, each
## a carrier, a property, one to three effects and a trigger. Five steps,
## each a tab across the top:
##
##   一 Begin         a blank sheet, or one of the presets (HatsuPresets) as a
##                    starting point: each card says what it is, who it was
##                    written for, how well it fits your type and what it
##                    would take of your memory. Everything stays editable.
##   二 Moves         the moves strip (add, choose, reorder, rename, let go)
##                    and, for the move being written, its parts down the
##                    left and every choice for the part in hand on the
##                    right: carriers grouped by category with your affinity
##                    for each (Specialization sealed for anyone but a
##                    Specialist), properties with a living swatch of each,
##                    effects at Light / Firm / Deep, triggers, and the
##                    tunables of every part as brushed sliders. What would
##                    clash is marked and said, never silently refused. The
##                    move reads as one plain sentence (HatsuParts.describe)
##                    brushed in afresh with every change.
##   三 Limits & Vows conditions and vows (HatsuConditions)
##   四 Name          typed, or picked from a few (for a controller), and
##                    its colour: Auto (derived from its property and type,
##                    following every change), one of a dozen smoke colours
##                    (HatsuTint.PALETTE), fine-tuned by hue and brightness.
##                    The plain aura stays white; only what the ability
##                    makes takes the colour (HatsuTint, HatsuDesign.color).
##   五 Seal          a summary, and an ensō held down to seal it; then the
##                    ceremony (HatsuSealScroll) and an aura pulse
##
## The capacity panel follows every change: the vessel, what each move
## takes, and the parts of the move being written with their strength and
## memory, the dearest marked with why.
##
## Try it (free training only): the draft is applied for a moment and you
## are set on the dojo mat facing the dummies, with a small overlay
## (HatsuTryOverlay); going back restores the design you had and reopens
## the scroll where you left it. In story mode Oboro has you try it on the
## dummy once it is sealed (trial_hatsu.gd), so there is no trying first.
##
## Modes: CREATE a new ability, REVIEW a sealed one (read-only), REWRITE a
## sealed one. In free training rewriting is free. In story mode only Oboro
## opens a rewrite (trial_hatsu.gd), and forgetting the old ability scars
## part of the memory capacity for good (FORGET_SHARE of what it took).
## A classic single-form design saved before composition is reviewed as it
## was, and rewritten as a one-move composed draft (HatsuDraft.editable_copy).
##
## Input: up/down choose, left/right adjust (keys, d-pad, left stick, WASD),
## accept selects or continues, cancel steps back (and closes from the first
## step), Q/E (LB/RB) switch moves, T (Y) tries the draft. The mouse hovers,
## clicks, drags sliders and scrolls lists. Pauses the game like the
## journal. One instance lives under the root (summon()).

signal sealed(design: HatsuDesign)
signal closed
## A draft went onto the mat to be tried, and came back (free training).
signal try_started
signal try_ended

enum Mode { CREATE, REVIEW, REWRITE }
enum Step { BEGIN, MOVES, BINDS, NAME, SEAL }
## Where the keys are on the Moves step: the strip of moves, the parts of
## the move, or the choices for one part.
enum Zone { STRIP, SLOTS, PICK }

const BACKDROP_SHADER := preload("res://shaders/menu_backdrop.gdshader")
const PAPER_SHADER := preload("res://shaders/divination_paper.gdshader")
const DESK := Vector2(1440, 800)
const SHEET := Vector2(1060, 800)
const PANEL_X := 1070.0
const STEP_NUMERALS := ["一", "二", "三", "四", "五"]
const STEP_NAMES := ["Begin", "Moves", "Limits & Vows", "Name", "Seal"]
const MOVE_NUMERALS := ["壱", "弐", "参"]
## Share of a forgotten ability's capacity that stays scarred (story mode).
const FORGET_SHARE := 0.3
## Key in NenProgress.hatsu_design where the scar is kept until NenProgress
## has a field of its own for it (see scar_of()).
const SCAR_KEY := "forgotten_capacity"
const HOLD_TIME := 1.25
const PARAM_STEP := 0.05
## Seconds a try on the mat lasts before the scroll calls you back.
const TRY_SECONDS := 90.0
## Where a try sets you down: on the dojo mat facing the middle dummy (the
## spots Oboro's own test uses).
const TRY_SPOT := Vector3(13.5, 0, 13.4)
const TRY_DUMMY := Vector3(13.5, 0, 10.5)

# Layout of the sheet (sheet units; the desk is scaled to the window).
const GALLERY_TOP := 150.0
const GALLERY_COLS := 4
const CARD := Vector2(237, 108)
const CARD_STEP := Vector2(245, 116)
const STRIP_Y := 124.0
const STRIP_H := 42.0
const SENTENCE_Y := 198.0
const SLOTS_X := 40.0
const SLOTS_W := 372.0
const SLOTS_TOP := 272.0
const SLOT_H := 42.0
const PICK_X := 432.0
const PICK_W := 588.0
const PICK_TOP := 276.0
const DETAIL_TOP := 624.0
const DETAIL_BOTTOM := 742.0
const TUNE_ROW := 42.0
const TUNE_HEAD := 30.0
## Rows of the conditions list.
const BIND_TOP := 150.0
const BIND_ROW := 50.0
const BIND_VISIBLE := 11
## Rows of the Name step, top to bottom (`_name_cursor`): the name line, the
## name ideas (a row), the colour chips (a row), hue, brightness, continue.
const NAME_ROW_FIELD := -1
const NAME_ROW_IDEAS := 0
const NAME_ROW_CHIPS := 1
const NAME_ROW_HUE := 2
const NAME_ROW_BRIGHT := 3
const NAME_ROW_GO := 4
## Name step layout (sheet units).
const IDEA_Y := 348.0
const IDEA_SIZE := Vector2(280, 42)
const COLOR_HEAD_Y := 436.0
const CHIP_Y := 500.0
const CHIP_R := 24.0
const CHIP_STEP := 66.0
const COLOR_TRACK_X := 300.0
const COLOR_TRACK_W := 460.0
const HUE_Y := 568.0
const BRIGHT_Y := 608.0
const COLOR_ROW_H := 36.0
const NAME_GO_Y := 654.0

const KIND_KANJI := {HatsuConditions.Kind.PRECONDITION: "条", HatsuConditions.Kind.COST: "代", HatsuConditions.Kind.VOW: "誓"}
const KIND_LINES := {
	HatsuConditions.Kind.PRECONDITION: "A condition: it will not start unless this holds.",
	HatsuConditions.Kind.COST: "A cost: paid every time it is used.",
	HatsuConditions.Kind.VOW: "A vow: nothing stops you breaking it. Broken, it is punished as sworn.",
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
## The seal cut for each preset on its card (and the blank sheet's).
const PRESET_SEALS := {
	&"": "白",
	&"mending_knuckle": "癒", &"anvil_fall": "砧", &"rubber_snare": "弾", &"tar_step": "粘",
	&"grey_tide": "霧", &"lantern_volley": "灯", &"tally_blade": "刻", &"iron_vine": "鎖",
	&"stone_bell": "鐘", &"hollow_crown": "冠", &"kite_warden": "凧", &"handshake": "握",
	&"changeling_step": "替", &"debt_collector": "債", &"sleepwalker": "夢",
}
const SLOT_LABELS := {
	&"name": "NAME", &"carrier": "CARRIER", &"property": "PROPERTY", &"effect": "EFFECT", &"trigger": "TRIGGER",
	&"tuning": "TUNING", &"order": "ORDER", &"remove": "LET GO", &"continue": "",
}
## What each kind of part is, for the detail when nothing better is shown.
const KIND_HELP := {
	&"carrier": "How the aura reaches the world: through your body, a blow, something thrown, set down or made. It decides what the move can carry and how it can be set off.",
	&"property": "What the aura is like. Plain costs nothing; the rest are Transmutation, as strong as your affinity for it.",
	&"effect": "What happens to whatever it reaches. Light, Firm or Deep: deeper bites harder and takes more memory.",
	&"trigger": "When it goes off: the moment you call it, gathered first, after your blow lands, when you are struck, when someone comes close, or on a fuse.",
	&"tuning": "Every part has tunables. Pushed further, each takes more of your mind to hold.",
}

const PULSE_SHADER := """
shader_type canvas_item;
render_mode blend_add;
uniform vec2 view = vec2(1600.0, 900.0);
uniform vec2 centre = vec2(800.0, 450.0);
uniform float radius = 0.0;
uniform float strength = 0.0;
uniform float time_s = 0.0;
// The sealed ability's colour (HatsuTint): the ring's hue, its torn thick
// parts whitening toward a hot core.
uniform vec3 tint = vec3(0.86, 0.93, 1.0);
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
	COLOR = vec4(mix(tint, vec3(1.0), clamp(ring * 0.35, 0.0, 0.5)) * a, 1.0);
}
"""

var mode := Mode.CREATE
## True when building in story mode (rules: no free rewrite, scars, no trying).
var story := false
## The last seal: the player typed a name of their own (not left blank).
var named := false
## The preset the draft was started from (&"" for a blank sheet or a rewrite).
var preset_used: StringName = &""

var _open := false
var _fade := 0.0
var _time := 0.0
var _paused_before := false
var _resume_capture := false
var _step := Step.BEGIN
var _reached := Step.BEGIN
var _cursor_time := 0.0
var _step_time := 0.0
var _design: HatsuDesign
var _old: HatsuDesign
var _pending_scar := 0.0
var _hits: Array = []
var _hold := 0.0
var _hold_armed := false
var _mouse_hold := false
var _repeat_dir := Vector2i.ZERO
var _repeat_left := 0.0
var _note := ""
var _note_left := 0.0
var _note_red := true
var _refuse_shake := 0.0
var _opened_at := 0.0
var _ceremony := false
var _ceremony_fade := 0.0
var _pulse_t := -1.0
var _effects_script: Script

# Begin
var _gallery: Array[Dictionary] = []
var _card := 0
var _confirm_card := -1
var _confirm_left := 0.0
# Moves
var _move_i := 0
## The draft was begun as a new ability (kept between openings until
## sealed); a rewrite's draft is not carried into a new one.
var _draft_is_new := false
var _zone := Zone.SLOTS
var _slot := 1
var _pick := 0
var _strip := 0
var _tune := 0
var _drag_tune := -1
var _remove_left := 0.0
var _sentence := ""
var _sentence_t := 0.0
# Limits & vows, name
var _bind_cursor := 0
var _bind_scroll := 0
var _name_cursor := 0
## Column within the Name step's row (an idea, a colour chip).
var _name_col := 0
## The colour choice being written (HatsuDraft.color_state), for `_color_for`.
var _color_index := HatsuDraft.COLOR_AUTO
var _color_hue := 0.0
var _color_bright := 0.0
var _color_own := HatsuTint.AUTO
var _color_for: HatsuDesign
## A colour slider held by the mouse (NAME_ROW_HUE / _BRIGHT, -1 none).
var _drag_color := -1
## The design's colour as drawn, eased toward the choice (nothing snaps).
var _shown_color := HatsuInk.AURA
# Trying
var _trying := false
var _try_previous: HatsuDesign
var _try_previous_saved := {}
var _try_position := Vector3.ZERO
var _try_facing := 0.0
var _try_view := Vector2.ZERO
var _try_reserve := 0.0
var _try_journal := false

var _ink := HatsuInk.new()
var _backdrop: ColorRect
var _backdrop_material: ShaderMaterial
var _desk: Control
var _paper_material: ShaderMaterial
var _sheet: Control
var _panel: HatsuCapacityPanel
var _name_edit: LineEdit
var _move_edit: LineEdit
var _dim: ColorRect
var _scroll_holder: Control
var _scroll: HatsuSealScroll
var _pulse: ColorRect
var _pulse_material: ShaderMaterial
var _try_overlay: HatsuTryOverlay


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


## True while a draft is out on the mat being tried (the builder is hidden).
func is_trying() -> bool:
	return _trying


## The design being written (or reviewed).
func draft() -> HatsuDesign:
	return _design


## Opens on a new ability (CREATE), the sealed one (REVIEW) or a rewrite of
## it (REWRITE). Story rules apply when the progress is not the sandbox.
func open(open_mode: Mode = Mode.CREATE) -> void:
	var nen := _nen()
	if _open or _trying or nen == null:
		return
	story = not nen.progress.sandbox
	mode = open_mode
	if mode != Mode.CREATE and nen.design == null:
		mode = Mode.CREATE
	_old = nen.design if mode == Mode.REWRITE else null
	_pending_scar = 0.0
	if mode == Mode.REWRITE and story:
		_pending_scar = _old.capacity_used(nen.nen_type) * FORGET_SHARE
	_gallery = HatsuDraft.gallery(nen.nen_type)
	match mode:
		Mode.CREATE:
			if _design == null or _design.is_sealed() or not _design.is_composed() or not _draft_is_new:
				_design = HatsuDraft.blank(nen.nen_type)
				_draft_is_new = true
				preset_used = &""
				_reached = Step.BEGIN
				_move_i = 0
			_go(_reached if _reached <= Step.SEAL else Step.BEGIN, true)
		Mode.REVIEW:
			_design = nen.design
			_reached = Step.SEAL
			_go(Step.SEAL, true)
		Mode.REWRITE:
			_start_rewrite()
	_show()


## The journal's way in: review a sealed ability, or (free training) start one.
func open_from_journal() -> void:
	var nen := _nen()
	if nen == null:
		return
	if nen.design:
		open(Mode.REVIEW)
	elif nen.progress.sandbox:
		open(Mode.CREATE)


func _show() -> void:
	_name_edit.text = _design.ability_name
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


func close() -> void:
	if not _open:
		return
	_open = false
	_name_edit.release_focus()
	_move_edit.release_focus()
	_move_edit.visible = false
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


func _player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player


func _nen() -> NenController:
	var player := _player()
	return player.nen if player and player.nen and player.nen.progress else null


func _set_visible(on: bool) -> void:
	visible = on
	for node: CanvasItem in [_backdrop, _desk, _dim, _scroll_holder, _pulse]:
		node.visible = on


func _start_rewrite() -> void:
	var nen := _nen()
	_design = HatsuDraft.editable_copy(_old, nen.nen_type)
	_draft_is_new = false
	preset_used = &""
	_reached = Step.SEAL
	_move_i = 0
	_go(Step.MOVES, true)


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

	_name_edit = _line_edit(52)
	_name_edit.position = Vector2(90, 194)
	_name_edit.size = Vector2(880, 82)
	_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.text_submitted.connect(func(_text: String) -> void:
		UiSounds.press()
		_name_edit.release_focus()
		_go(Step.SEAL))
	_name_edit.focus_entered.connect(func() -> void: _name_cursor = -1)
	_sheet.add_child(_name_edit)

	_move_edit = _line_edit(19)
	_move_edit.size = Vector2(SLOTS_W - 130, SLOT_H - 4)
	_move_edit.placeholder_text = "a name for this move"
	_move_edit.text_changed.connect(func(text: String) -> void:
		if _design and _move_i < _design.moves.size():
			_design.moves[_move_i]["name"] = text)
	_move_edit.text_submitted.connect(func(_text: String) -> void:
		UiSounds.press()
		_move_edit.release_focus())
	_move_edit.focus_exited.connect(func() -> void:
		_move_edit.visible = false
		if _design and _move_i < _design.moves.size():
			_design.moves[_move_i]["name"] = String(_design.moves[_move_i].get("name", "")).strip_edges())
	_sheet.add_child(_move_edit)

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

	_try_overlay = HatsuTryOverlay.new()
	_try_overlay.name = "TryOverlay"
	add_child(_try_overlay)
	_try_overlay.return_requested.connect(_try_end)


func _line_edit(font_size: int) -> LineEdit:
	var edit := LineEdit.new()
	edit.max_length = HatsuDesign.MAX_NAME_LENGTH
	edit.add_theme_font_override("font", _ink.brush if font_size > 30 else _ink.bold)
	edit.add_theme_font_size_override("font_size", font_size)
	edit.add_theme_color_override("font_color", HatsuInk.INK)
	edit.add_theme_color_override("font_placeholder_color", Color(HatsuInk.INK_FAINT, 0.55))
	edit.add_theme_color_override("caret_color", HatsuInk.SEAL_RED)
	edit.add_theme_color_override("selection_color", Color(HatsuInk.SEAL_RED, 0.25))
	edit.add_theme_constant_override("caret_width", 3)
	for style_name: String in ["normal", "focus", "read_only"]:
		edit.add_theme_stylebox_override(style_name, StyleBoxEmpty.new())
	edit.visible = false
	return edit


# --- Frame ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	_cursor_time += delta
	_step_time += delta
	_sentence_t += delta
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
	_confirm_left = maxf(0.0, _confirm_left - delta)
	_remove_left = maxf(0.0, _remove_left - delta)
	if _open and not _ceremony:
		_poll_directions(delta)
		_step_hold(delta)
		_update_panel()
		var sentence := _current_sentence()
		if sentence != _sentence:
			_sentence = sentence
			_sentence_t = 0.0
	_name_edit.visible = _step == Step.NAME and mode != Mode.REVIEW
	if _design:
		_shown_color = _shown_color.lerp(HatsuTint.of_design(_design), 1.0 - exp(-10.0 * delta))
	if _move_edit.visible and (_step != Step.MOVES or not _open):
		_move_edit.release_focus()
		_move_edit.visible = false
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
	if _design:
		var c := HatsuTint.of_design(_design)
		_pulse_material.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	if k >= 1.0:
		_pulse_t = -1.0


func _current_sentence() -> String:
	if _step != Step.MOVES or _design == null or not _design.is_composed():
		return ""
	return HatsuParts.describe(_move())


## Feeds the capacity panel from the design as it stands.
func _update_panel() -> void:
	var nen := _nen()
	if nen == null or _design == null:
		return
	var nen_type := nen.nen_type
	if _step == Step.BEGIN and mode != Mode.REVIEW:
		_update_panel_preview(nen_type)
		return
	var scar := scar_of(nen.progress)
	_panel.scar = scar
	_panel.scar_pending = _pending_scar
	_panel.capacity_total = HatsuDesign.CAPACITY - scar - _pending_scar
	_panel.capacity_used = _design.capacity_used(nen_type)
	_panel.aura_color = HatsuTint.of_design(_design)
	var multiplier := _design.condition_multiplier()
	var totals: Array = []
	if _design.is_composed():
		for i in _design.moves.size():
			var move := _design.moves[i]
			totals.append(["%d  %s" % [i + 1, _move_label(move)], "%.1f" % HatsuParts.move_capacity(move, nen_type),
				_step == Step.MOVES and i == _move_i and _design.moves.size() > 1])
		if _design.moves.size() > 1:
			totals.append(["holding %d at once" % _design.moves.size(), "+%d" % roundi(HatsuParts.EXTRA_MOVE_COST * (_design.moves.size() - 1))])
	elif HatsuForms.has_form(_design.form):
		var complexity := HatsuForms.complexity(_design.form)
		var raw := HatsuForms.capacity_cost(_design.form, _design.params)
		totals.append(["form", "%d" % roundi(complexity)])
		totals.append(["tuning", "+%d" % roundi(raw - complexity)])
		var distance := NenType.distance(nen_type, _design.category)
		if distance > 0:
			totals.append(["far from your type", "×%.2f" % HatsuDesign.DISTANCE_COST[distance]])
	if scar > 0.0:
		totals.append(["scarred", "−%d" % roundi(scar)])
	if _pending_scar > 0.0:
		totals.append(["forgetting the old", "−%d" % roundi(_pending_scar)])
	_panel.totals = totals
	var rows: Array = []
	_panel.empty_line = ""
	if _design.is_composed() and _step == Step.MOVES:
		var move := _move()
		_panel.section_title = "Move %d  ·  %s" % [_move_i + 1, _move_label(move)]
		_panel.section_line = "This move, part by part  ·  conditions ×%.2f" % multiplier
		for row in HatsuDraft.part_rows(_design, move, nen_type):
			var bad := false
			match row.kind:
				HatsuParts.KIND_CARRIER, HatsuParts.KIND_EFFECT:
					bad = float(row.strength) <= 0.0
			rows.append({"name": row.name, "strength": row.strength, "memory": row.capacity, "why": row.why,
				"heaviest": row.heaviest, "bad": bad})
		_panel.empty_line = "Nothing chosen yet. Choose how it reaches the world: the carrier."
	elif _design.is_composed():
		_panel.section_title = "THE WHOLE ABILITY"
		_panel.section_line = "%s  ·  conditions ×%.2f" % [NenType.CATEGORY_NAMES.get(_design.category, ""), multiplier]
		for i in _design.moves.size():
			var move := _design.moves[i]
			var carrier := HatsuParts.carrier_of(move)
			var strength := HatsuParts.potency_of(_design, HatsuParts.KIND_CARRIER, carrier, nen_type) \
				* HatsuParts.potency_of(null, HatsuParts.KIND_TRIGGER, HatsuParts.trigger_of(move), nen_type) if HatsuParts.CARRIERS.has(carrier) else 0.0
			rows.append({"name": "%d  %s" % [i + 1, _move_label(move)], "strength": strength,
				"memory": HatsuParts.move_capacity(move, nen_type), "why": HatsuParts.effects_title(move)})
	else:
		_panel.section_title = "STRENGTH"
		var affinity := NenType.affinity(nen_type, _design.category)
		_panel.section_line = "affinity %d%%  ·  conditions ×%.2f" % [roundi(affinity * 100.0), multiplier]
		if HatsuForms.has_form(_design.form):
			rows.append({"name": HatsuForms.form_name(_design.form), "strength": affinity * multiplier, "memory": _design.capacity_used(nen_type),
				"why": "a single form, written before abilities were composed"})
			if _effects_script:
				var result: Variant = _effects_script.call("effects", _design.form, _design.params, affinity * multiplier)
				if result is Array:
					for effect: Variant in result:
						if effect is Dictionary:
							rows.append({"name": str(effect.get("label", "")), "value": str(effect.get("value", ""))})
	_panel.rows = rows


## On the gallery: the panel shows what the card under the cursor would take.
func _update_panel_preview(nen_type: int) -> void:
	var scar := scar_of(_nen().progress)
	_panel.scar = scar
	_panel.scar_pending = _pending_scar
	_panel.capacity_total = HatsuDesign.CAPACITY - scar - _pending_scar
	var entry := _card_entry(_card)
	var preview: HatsuDesign = HatsuPresets.design(entry.id) if not entry.is_empty() else null
	_panel.capacity_used = preview.capacity_used(nen_type) if preview else 0.0
	_panel.aura_color = HatsuTint.of_design(preview) if preview else HatsuInk.AURA
	var totals: Array = []
	var rows: Array = []
	if preview:
		for i in preview.moves.size():
			var move := preview.moves[i]
			totals.append(["%d  %s" % [i + 1, HatsuParts.move_name(move)], "%.1f" % HatsuParts.move_capacity(move, nen_type)])
			var carrier := HatsuParts.carrier_of(move)
			rows.append({"name": "%d  %s" % [i + 1, HatsuParts.move_name(move)], "memory": HatsuParts.move_capacity(move, nen_type),
				"strength": HatsuParts.potency_of(preview, HatsuParts.KIND_CARRIER, carrier, nen_type)
					* HatsuParts.potency_of(null, HatsuParts.KIND_TRIGGER, HatsuParts.trigger_of(move), nen_type),
				"why": HatsuParts.effects_title(move)})
		if preview.moves.size() > 1:
			totals.append(["holding %d at once" % preview.moves.size(), "+%d" % roundi(HatsuParts.EXTRA_MOVE_COST * (preview.moves.size() - 1))])
		_panel.section_title = String(entry.name)
		_panel.section_line = "As written, for you  ·  fit %d%%" % roundi(HatsuDraft.preset_fit(entry, nen_type) * 100.0)
	else:
		_panel.section_title = "A BLANK SHEET"
		_panel.section_line = "Nothing yet"
	if scar > 0.0:
		totals.append(["scarred", "−%d" % roundi(scar)])
	_panel.totals = totals
	_panel.rows = rows
	_panel.empty_line = "Choose a starting point. Everything in it stays yours to change: every part, every move, the name."


## The move being written.
func _move() -> Dictionary:
	if _design == null or not _design.is_composed():
		return {}
	_move_i = clampi(_move_i, 0, _design.moves.size() - 1)
	return _design.moves[_move_i]


func _move_label(move: Dictionary) -> String:
	if not HatsuParts.CARRIERS.has(HatsuParts.carrier_of(move)) and String(move.get("name", "")).strip_edges().is_empty():
		return "a new move"
	return HatsuParts.move_name(move)


# --- Input -----------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not _open or event is InputEventMouse:
		return
	if _ceremony:
		get_viewport().set_input_as_handled()
		return
	var pressed := event.is_pressed() and not event.is_echo()
	var pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if _move_edit.has_focus():
		# Renaming a move: the line takes the keys; cancel, accept or a pad leave it.
		if pressed and (event.is_action("menu") or event.is_action("ui_cancel") or pad):
			_move_edit.release_focus()
			UiSounds.press()
			get_viewport().set_input_as_handled()
		return
	var editing := _name_edit.has_focus()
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
		if pressed and event.is_action("ui_down") and not pad:
			_name_edit.release_focus()
			_name_cursor = NAME_ROW_IDEAS
			_name_col = 0
			UiSounds.hover()
			get_viewport().set_input_as_handled()
		elif pad:
			_name_edit.release_focus()
		else:
			return
	if pressed and event.is_action("ten_toggle"):
		_try_start()
	elif pressed and event.is_action("ko"):
		_switch_move(-1)
	elif pressed and ((event.is_action("en") and not pad) or (event.is_action("heavy_attack") and event is InputEventJoypadButton)):
		_switch_move(1)
	elif pressed and (event.is_action("ui_accept") or event.is_action("interact")):
		if _time - _opened_at > 0.2:
			_activate()
	get_viewport().set_input_as_handled()


## Directions are polled so keys, the d-pad and the stick all repeat alike.
func _poll_directions(delta: float) -> void:
	if _name_edit.has_focus() or _move_edit.has_focus():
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
		var sliding := dir.x != 0 and ((_step == Step.MOVES and _zone == Zone.PICK and _slot_kind() == &"tuning")
			or (_step == Step.NAME and (_name_cursor == NAME_ROW_HUE or _name_cursor == NAME_ROW_BRIGHT)))
		_repeat_left = 0.06 if sliding else 0.1
		_direction(dir)


func _held(a: StringName, b: StringName) -> bool:
	return Input.is_action_pressed(a) or Input.is_action_pressed(b)


func _direction(dir: Vector2i) -> void:
	if mode == Mode.REVIEW:
		return
	match _step:
		Step.BEGIN:
			var rects: Array = []
			for i in _card_count():
				rects.append(_card_rect(i))
			var next := HatsuDraft.nav(rects, _card, dir)
			if next != _card:
				_card = next
				_cursor_time = 0.0
				_confirm_left = 0.0
				UiSounds.hover()
		Step.MOVES:
			_moves_direction(dir)
		Step.BINDS:
			if dir.y != 0:
				_move_bind(dir.y)
			else:
				var catalog := HatsuConditions.catalog()
				if _bind_cursor < catalog.size():
					_set_level(_bind_cursor, _design.condition_level(catalog[_bind_cursor].id) + dir.x)
		Step.NAME:
			_name_direction(dir)


func _moves_direction(dir: Vector2i) -> void:
	match _zone:
		Zone.STRIP:
			var items := _strip_items()
			if dir.x != 0:
				var next := clampi(_strip + dir.x, 0, items.size() - 1)
				if next != _strip:
					_strip = next
					if items[_strip].kind == &"move":
						_select_move(int(items[_strip].index))
					_cursor_time = 0.0
					UiSounds.hover()
			elif dir.y > 0:
				_zone = Zone.SLOTS
				_slot = 0
				_cursor_time = 0.0
				UiSounds.hover()
		Zone.SLOTS:
			if dir.y != 0:
				var next := _slot + dir.y
				if next < 0:
					_zone = Zone.STRIP
					_strip = _move_i
				else:
					_slot = clampi(next, 0, _slots().size() - 1)
				_cursor_time = 0.0
				_remove_left = 0.0
				UiSounds.hover()
			else:
				_adjust_slot(dir.x)
		Zone.PICK:
			if _slot_kind() == &"tuning":
				var tunables := _tunables()
				if dir.y != 0:
					if tunables.is_empty():
						return
					_tune = clampi(_tune + dir.y, 0, tunables.size() - 1)
					_cursor_time = 0.0
					UiSounds.hover()
				elif not tunables.is_empty():
					_set_tunable(_tune, float(tunables[_tune].value) + dir.x * PARAM_STEP)
				return
			var options := _options()
			var rects: Array = []
			for o: Dictionary in options:
				rects.append(o.rect)
			var next := HatsuDraft.nav(rects, _pick, dir)
			if next == _pick and dir.x < 0:
				_zone = Zone.SLOTS
				UiSounds.back()
			elif next != _pick:
				_pick = next
				_cursor_time = 0.0
				UiSounds.hover()


func _on_sheet_input(event: InputEvent) -> void:
	if not _open or _ceremony or not event is InputEventMouse:
		return
	var at := (event as InputEventMouse).position
	if event is InputEventMouseMotion:
		if _drag_tune >= 0:
			_drag_tune_to(at)
			return
		if _drag_color >= 0:
			_drag_color_to(at)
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
				else:
					if _name_edit.has_focus():
						_name_edit.release_focus()
					if _move_edit.has_focus():
						_move_edit.release_focus()
			else:
				_drag_tune = -1
				_drag_color = -1
				_mouse_hold = false
		_sheet.accept_event()


func _hit_at(at: Vector2) -> Array:
	for i in range(_hits.size() - 1, -1, -1):
		var hit: Array = _hits[i]
		if (hit[0] as Rect2).has_point(at):
			return hit
	return []


func _hover(hit: Array) -> void:
	if mode == Mode.REVIEW:
		return
	var kind: String = hit[1]
	var index: int = hit[2]
	var changed := false
	match kind:
		"card":
			changed = _card != index
			_card = index
		"strip":
			changed = _zone != Zone.STRIP or _strip != index
			_zone = Zone.STRIP
			_strip = index
		"slot":
			if _zone != Zone.PICK:
				changed = _zone != Zone.SLOTS or _slot != index
				_zone = Zone.SLOTS
				_slot = index
		"opt":
			changed = _zone != Zone.PICK or _pick != index
			_zone = Zone.PICK
			_pick = index
		"tune", "tune_track":
			changed = _zone != Zone.PICK or _tune != index
			_zone = Zone.PICK
			_tune = index
		"bind":
			changed = _bind_cursor != index
			_bind_cursor = index
		"idea":
			changed = _name_cursor != NAME_ROW_IDEAS or _name_col != index
			_name_cursor = NAME_ROW_IDEAS
			_name_col = index
		"chip":
			changed = _name_cursor != NAME_ROW_CHIPS or _name_col != index
			_name_cursor = NAME_ROW_CHIPS
			_name_col = index
		"color_track":
			changed = _name_cursor != index
			_name_cursor = index
		"name_go":
			changed = _name_cursor != NAME_ROW_GO
			_name_cursor = NAME_ROW_GO
	if changed:
		_cursor_time = 0.0
		UiSounds.hover()


func _click(hit: Array, at: Vector2) -> void:
	var kind: String = hit[1]
	var index: int = hit[2]
	match kind:
		"tab":
			if index != _step and _tab_open(index):
				UiSounds.press()
				_go(index)
		"card":
			_card = index
			_choose_card(index)
		"strip":
			_zone = Zone.STRIP
			_strip = index
			_activate_strip()
		"slot":
			_zone = Zone.SLOTS
			_slot = index
			_activate_slot()
		"slot_arrow":
			_zone = Zone.SLOTS
			_slot = index
			_adjust_slot(int(hit[3]))
		"level":
			_zone = Zone.SLOTS
			_slot = index
			var s := _slot_info()
			var level := HatsuDraft.set_level(_move(), int(s.index), int(hit[3]))
			if level >= 0:
				UiSounds.tick(level / 2.0)
		"opt":
			_zone = Zone.PICK
			_pick = index
			_choose_option()
		"tune_track":
			_zone = Zone.PICK
			_tune = index
			_drag_tune = index
			_drag_tune_to(at)
		"tune":
			_zone = Zone.PICK
			_tune = index
		"bind_level":
			_bind_cursor = index
			_set_level(index, int(hit[3]))
		"bind":
			_bind_cursor = index
			_activate()
		"idea":
			_name_cursor = NAME_ROW_IDEAS
			_name_col = index
			_activate()
		"chip":
			_name_cursor = NAME_ROW_CHIPS
			_name_col = index
			_choose_chip(index)
		"color_track":
			_name_cursor = index
			_drag_color = index
			_drag_color_to(at)
		"name_go":
			_name_cursor = NAME_ROW_GO
			_activate()
		"seal":
			_mouse_hold = true
			_arm_hold()
		"rewrite":
			_activate()


func _wheel(dir: int) -> void:
	match _step:
		Step.NAME:
			if _name_cursor == NAME_ROW_HUE:
				_set_color_tune(_color_hue - dir * HatsuDraft.HUE_STEP, _color_bright)
			elif _name_cursor == NAME_ROW_BRIGHT:
				_set_color_tune(_color_hue, _color_bright - dir * HatsuDraft.BRIGHT_STEP)
		Step.BINDS:
			var rows := HatsuConditions.catalog().size()
			_bind_scroll = clampi(_bind_scroll + dir, 0, maxi(0, rows - BIND_VISIBLE))
		Step.MOVES:
			if _zone == Zone.PICK and _slot_kind() == &"tuning":
				var tunables := _tunables()
				if not tunables.is_empty():
					_set_tunable(_tune, float(tunables[_tune].value) - dir * PARAM_STEP)


func _drag_tune_to(at: Vector2) -> void:
	var track := _tune_track(_drag_tune)
	if track.size.x <= 0.0:
		return
	_set_tunable(_drag_tune, snappedf(clampf((at.x - track.position.x) / track.size.x, 0.0, 1.0), PARAM_STEP))


# --- Actions ----------------------------------------------------------------------------

func _go(step: int, quiet := false) -> void:
	_step = step as Step
	_reached = maxi(_reached, step) as Step
	_step_time = 0.0
	_cursor_time = 0.0
	_hold = 0.0
	_hold_armed = false
	_drag_tune = -1
	_drag_color = -1
	_confirm_left = 0.0
	match step:
		Step.BEGIN:
			_card = 0
			for i in _gallery.size():
				if _gallery[i].id == preset_used:
					_card = i + 1
		Step.MOVES:
			if _design.is_composed() and not HatsuParts.CARRIERS.has(HatsuParts.carrier_of(_move())):
				_zone = Zone.PICK
				_slot = 1
				_open_pick(true)
			else:
				_zone = Zone.SLOTS
				_slot = clampi(_slot, 0, _slots().size() - 1)
		Step.BINDS:
			_bind_cursor = 0
			_bind_scroll = 0
		Step.NAME:
			_name_cursor = NAME_ROW_IDEAS
			_name_col = 0
			_load_color()
			if Settings.active_device == Settings.Device.KEYBOARD_MOUSE and not quiet:
				_name_edit.grab_focus.call_deferred()
				_name_edit.caret_column = _name_edit.text.length()
	if step != Step.NAME:
		_name_edit.release_focus()
	if step != Step.MOVES:
		_move_edit.release_focus()


func _tab_open(step: int) -> bool:
	if mode == Mode.REVIEW:
		return false
	return step <= _reached


func _back() -> void:
	if mode == Mode.REVIEW or _step == Step.BEGIN:
		UiSounds.back()
		_close_request()
		return
	UiSounds.back()
	if _step == Step.MOVES and _zone == Zone.PICK:
		_zone = Zone.SLOTS
		_drag_tune = -1
		return
	_go(_step - 1)


func _activate() -> void:
	if mode == Mode.REVIEW:
		if story:
			_refuse("Only Oboro can help you rewrite it. Forgetting costs memory.")
		else:
			UiSounds.press()
			mode = Mode.REWRITE
			_old = _design
			_start_rewrite()
			_name_edit.text = _design.ability_name
		return
	match _step:
		Step.BEGIN:
			_choose_card(_card)
		Step.MOVES:
			match _zone:
				Zone.STRIP: _activate_strip()
				Zone.SLOTS: _activate_slot()
				Zone.PICK:
					if _slot_kind() == &"tuning":
						UiSounds.press()
						_zone = Zone.SLOTS
					else:
						_choose_option()
		Step.BINDS:
			var catalog := HatsuConditions.catalog()
			if _bind_cursor >= catalog.size():
				UiSounds.press()
				_go(Step.NAME)
				return
			var taken := _design.condition_level(catalog[_bind_cursor].id) >= 0
			_set_level(_bind_cursor, -1 if taken else 0)
		Step.NAME:
			var ideas := _name_ideas()
			match _name_cursor:
				NAME_ROW_FIELD:
					_name_edit.grab_focus()
				NAME_ROW_IDEAS:
					if _name_col < ideas.size():
						UiSounds.press()
						_name_edit.text = ideas[_name_col]
						_on_name_changed(ideas[_name_col])
				NAME_ROW_CHIPS:
					_choose_chip(_name_col)
				NAME_ROW_HUE:
					UiSounds.press()
					_set_color_tune(0.0, _color_bright)
				NAME_ROW_BRIGHT:
					UiSounds.press()
					_set_color_tune(_color_hue, 0.0)
				_:
					UiSounds.press()
					_go(Step.SEAL)
		Step.SEAL:
			_arm_hold()


# Begin ------------------------------------------------------------------------------

func _card_count() -> int:
	return _gallery.size() + 1


## The gallery entry of card `index` ({} for the blank sheet).
func _card_entry(index: int) -> Dictionary:
	return _gallery[index - 1] if index >= 1 and index <= _gallery.size() else {}


## Starts the draft from card `index` (0 = a blank sheet). Replacing a draft
## already worked on wants a second press.
func _choose_card(index: int) -> void:
	var nen := _nen()
	var entry := _card_entry(index)
	var id: StringName = entry.get("id", &"")
	var worked := _reached > Step.BEGIN and _design.is_composed() and HatsuParts.CARRIERS.has(HatsuParts.carrier_of(_design.moves[0]))
	if worked and not (id == preset_used and mode == Mode.CREATE):
		if _confirm_card != index or _confirm_left <= 0.0:
			_confirm_card = index
			_confirm_left = 2.6
			_say("Press again to start over from %s: it replaces what you have written." % (entry.get("name", "a blank sheet")))
			UiSounds.hover()
			return
	elif worked:
		# The same preset again: carry on with the draft as it is.
		UiSounds.press()
		_go(Step.MOVES)
		return
	UiSounds.press()
	var conditions := _design.conditions.duplicate(true) if _design else []
	_design = HatsuDraft.from_preset(id, nen.nen_type) if id != &"" else HatsuDraft.blank(nen.nen_type)
	if id == &"" and mode == Mode.REWRITE and _old:
		_design.ability_name = _old.ability_name
	for c: Dictionary in conditions:
		if _design.condition_level(c.id) < 0:
			_design.conditions.append(c)
	preset_used = id
	_name_edit.text = _design.ability_name
	_move_i = 0
	_slot = 1
	_confirm_left = 0.0
	_reached = maxi(_reached, Step.MOVES) as Step
	_go(Step.MOVES)
	if id != &"":
		_say("%s: it is yours now. Change anything." % entry.name)


# Moves ------------------------------------------------------------------------------

## The parts of the move as rows down the left: Array of {kind, index}.
func _slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"kind": &"name", "index": 0}, {"kind": &"carrier", "index": 0}, {"kind": &"property", "index": 0}]
	var effects := HatsuParts.effects_of(_move())
	for i in effects.size():
		out.append({"kind": &"effect", "index": i})
	if effects.size() < HatsuParts.MAX_EFFECTS:
		out.append({"kind": &"effect", "index": effects.size()})
	out.append({"kind": &"trigger", "index": 0})
	out.append({"kind": &"tuning", "index": 0})
	if _design.moves.size() > 1:
		out.append({"kind": &"order", "index": 0})
		out.append({"kind": &"remove", "index": 0})
	out.append({"kind": &"continue", "index": 0})
	return out


func _slot_info() -> Dictionary:
	var slots := _slots()
	_slot = clampi(_slot, 0, slots.size() - 1)
	return slots[_slot]


func _slot_kind() -> StringName:
	return _slot_info().kind if _step == Step.MOVES and _design.is_composed() else &""


func _slot_index_of(kind: StringName, index := 0) -> int:
	var slots := _slots()
	for i in slots.size():
		if slots[i].kind == kind and int(slots[i].index) == index:
			return i
	return 1


## The part kind (HatsuParts) a slot row stands for (&"" if none).
static func _part_kind(slot_kind: StringName) -> StringName:
	match slot_kind:
		&"carrier": return HatsuParts.KIND_CARRIER
		&"property": return HatsuParts.KIND_PROPERTY
		&"effect": return HatsuParts.KIND_EFFECT
		&"trigger": return HatsuParts.KIND_TRIGGER
	return &""


## The id a slot holds now (&"" if nothing).
func _slot_value(s: Dictionary) -> StringName:
	var move := _move()
	match s.kind:
		&"carrier": return HatsuParts.carrier_of(move)
		&"property": return HatsuParts.property_of(move)
		&"trigger": return HatsuParts.trigger_of(move)
		&"effect": return HatsuDraft.effect_at(move, int(s.index))
	return &""


func _select_move(index: int) -> void:
	if index == _move_i or index < 0 or index >= _design.moves.size():
		return
	_move_edit.release_focus()
	_move_i = index
	_slot = clampi(_slot, 0, _slots().size() - 1)
	_tune = 0
	_remove_left = 0.0


func _switch_move(dir: int) -> void:
	if _step != Step.MOVES or mode == Mode.REVIEW or _design.moves.size() <= 1:
		return
	_select_move(posmod(_move_i + dir, _design.moves.size()))
	if _zone == Zone.PICK:
		_zone = Zone.SLOTS
	_strip = _move_i
	_cursor_time = 0.0
	UiSounds.hover()


## The strip across the top: the moves, adding one, trying the draft.
func _strip_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var x := SLOTS_X
	for i in _design.moves.size():
		out.append({"kind": &"move", "index": i, "rect": Rect2(x, STRIP_Y, 214, STRIP_H)})
		x += 220.0
	if _design.moves.size() < HatsuParts.MAX_MOVES:
		out.append({"kind": &"add", "index": 0, "rect": Rect2(x, STRIP_Y, 170, STRIP_H)})
	out.append({"kind": &"try", "index": 0, "rect": Rect2(SHEET.x - 40 - 190, STRIP_Y, 190, STRIP_H)})
	return out


func _activate_strip() -> void:
	var items := _strip_items()
	_strip = clampi(_strip, 0, items.size() - 1)
	var item: Dictionary = items[_strip]
	match item.kind:
		&"move":
			UiSounds.press()
			_select_move(int(item.index))
			_zone = Zone.SLOTS
			_slot = 1
		&"add":
			_add_move()
		&"try":
			_try_start()


func _add_move() -> void:
	var index := HatsuDraft.add_move(_design)
	if index < 0:
		_refuse("A mind can hold at most %d moves in one ability." % HatsuParts.MAX_MOVES)
		return
	UiSounds.press()
	_select_move(index)
	_strip = index
	_slot = 1
	_zone = Zone.PICK
	_open_pick(true)
	_say("A new move. Holding several at once takes %d more of your memory each." % roundi(HatsuParts.EXTRA_MOVE_COST))


func _activate_slot() -> void:
	var s := _slot_info()
	match s.kind:
		&"name":
			_edit_move_name()
		&"carrier", &"property", &"effect", &"trigger", &"tuning":
			_zone = Zone.PICK
			_open_pick()
		&"order":
			_say("Left and right move it earlier or later. The first move decides the ability's category.")
		&"remove":
			if _remove_left > 0.0:
				var name := _move_label(_move())
				if HatsuDraft.remove_move(_design, _move_i):
					UiSounds.back()
					_move_i = mini(_move_i, _design.moves.size() - 1)
					_strip = _move_i
					_slot = 1
					_remove_left = 0.0
					_say("%s let go." % name.capitalize())
			else:
				_remove_left = 2.6
				_say("Press again to let this move go.")
				UiSounds.hover()
		&"continue":
			UiSounds.press()
			var problems := _move_problems()
			_go(Step.BINDS)
			if not problems.is_empty():
				_say("Still to fix before it can be sealed: " + problems[0])


func _edit_move_name() -> void:
	UiSounds.press()
	_move_edit.text = String(_move().get("name", ""))
	_move_edit.placeholder_text = HatsuParts.part_name(HatsuParts.KIND_CARRIER, HatsuParts.carrier_of(_move())) \
		if HatsuParts.CARRIERS.has(HatsuParts.carrier_of(_move())) else "a name for this move"
	var row := _slot_rect(_slot_index_of(&"name"))
	_move_edit.position = Vector2(row.position.x + 116, row.position.y + 2)
	_move_edit.visible = true
	_move_edit.grab_focus()
	_move_edit.caret_column = _move_edit.text.length()


## Into the choices for the slot under the cursor, starting on what it holds.
func _open_pick(quiet := false) -> void:
	_cursor_time = 0.0
	_tune = 0
	if not quiet:
		UiSounds.press()
	var value := _slot_value(_slot_info())
	_pick = 0
	var options := _options()
	for i in options.size():
		if options[i].id == value and (value != &"" or _slot_kind() == &"effect"):
			_pick = i
			return
	# Nothing chosen yet: start on the first that fits the user best.
	for i in options.size():
		var o: Dictionary = options[i]
		var kind := _part_kind(_slot_kind())
		var c := HatsuParts.category_of(kind, o.id)
		if o.id != &"" and (c < 0 or NenType.affinity(_nen().nen_type, c) >= 1.0):
			_pick = i
			return


## Takes the option under the picker cursor into the move.
func _choose_option() -> void:
	var s := _slot_info()
	var options := _options()
	if _pick < 0 or _pick >= options.size():
		return
	var id: StringName = options[_pick].id
	var kind := _part_kind(s.kind)
	var move := _move()
	var slot := int(s.index)
	var refusal := HatsuDraft.refusal(move, kind, id, slot, _nen().nen_type)
	if not refusal.is_empty():
		_refuse(refusal)
		return
	var was_blank := not HatsuParts.CARRIERS.has(HatsuParts.carrier_of(move))
	var problems := HatsuDraft.new_problems(move, kind, id, slot)
	match kind:
		HatsuParts.KIND_CARRIER: HatsuDraft.set_carrier(move, id)
		HatsuParts.KIND_PROPERTY: HatsuDraft.set_property(move, id)
		HatsuParts.KIND_TRIGGER: HatsuDraft.set_trigger(move, id)
		HatsuParts.KIND_EFFECT:
			if id == &"":
				HatsuDraft.remove_effect(move, slot)
			else:
				HatsuDraft.set_effect(move, slot, id)
	_design.sync_category()
	UiSounds.press()
	_zone = Zone.SLOTS
	_cursor_time = 0.0
	if not problems.is_empty():
		_refuse("Taken, but: " + problems[0], false)
	if kind == HatsuParts.KIND_CARRIER and was_blank and HatsuParts.effects_of(move).is_empty():
		# A new move: straight on to what it does.
		_slot = _slot_index_of(&"effect", 0)
		_zone = Zone.PICK
		_open_pick(true)
	elif kind == HatsuParts.KIND_EFFECT and id == &"":
		_slot = clampi(_slot, 0, _slots().size() - 1)


## Left/right on a part row: a quick change without opening the choices.
func _adjust_slot(dir: int) -> void:
	var s := _slot_info()
	var move := _move()
	var nen_type := _nen().nen_type
	match s.kind:
		&"carrier":
			var order: Array[StringName] = []
			for c in _category_order():
				if NenType.affinity(nen_type, c) > 0.0:
					order.append_array(HatsuParts.carriers_of(c))
			_cycle(HatsuParts.KIND_CARRIER, order, dir)
		&"property":
			var order: Array[StringName] = []
			order.assign(HatsuParts.PROPERTIES)
			_cycle(HatsuParts.KIND_PROPERTY, order, dir)
		&"trigger":
			var carrier := HatsuParts.carrier_of(move)
			var order: Array[StringName] = HatsuParts.triggers_for(carrier) if HatsuParts.CARRIERS.has(carrier) else HatsuParts.ids(HatsuParts.KIND_TRIGGER)
			_cycle(HatsuParts.KIND_TRIGGER, order, dir)
		&"effect":
			var slot := int(s.index)
			var now := HatsuDraft.level_of(move, slot)
			if now < 0:
				return
			var level := HatsuDraft.set_level(move, slot, now + dir)
			if level != now:
				UiSounds.tick(level / 2.0)
				_cursor_time = 0.0
		&"order":
			var to := HatsuDraft.shift_move(_design, _move_i, dir)
			if to != _move_i:
				_move_i = to
				_strip = to
				UiSounds.toggle(dir > 0)
				if to == 0:
					_say("First now: the ability belongs to %s, the category of its first move." % NenType.CATEGORY_NAMES[_design.category])


func _cycle(kind: StringName, order: Array[StringName], dir: int) -> void:
	if order.is_empty():
		return
	var s := _slot_info()
	var now := order.find(_slot_value(s))
	var next: StringName = order[posmod(now + dir, order.size())] if now >= 0 else order[0]
	var problems := HatsuDraft.new_problems(_move(), kind, next, int(s.index))
	match kind:
		HatsuParts.KIND_CARRIER: HatsuDraft.set_carrier(_move(), next)
		HatsuParts.KIND_PROPERTY: HatsuDraft.set_property(_move(), next)
		HatsuParts.KIND_TRIGGER: HatsuDraft.set_trigger(_move(), next)
	_design.sync_category()
	_cursor_time = 0.0
	UiSounds.tick(float(posmod(now + dir, order.size())) / maxf(1.0, order.size() - 1))
	if not problems.is_empty():
		_refuse(problems[0], false)


func _tunables() -> Array[Dictionary]:
	return HatsuDraft.tunables(_move(), _nen().nen_type)


func _set_tunable(index: int, value: float) -> void:
	var tunables := _tunables()
	if index < 0 or index >= tunables.size():
		return
	var t: Dictionary = tunables[index]
	value = clampf(snappedf(value, PARAM_STEP), 0.0, 1.0)
	if is_equal_approx(value, float(t.value)):
		return
	HatsuDraft.set_param(_move(), t.part_key, t.param.id, value)
	UiSounds.tick(value)


## Every problem keeping the moves from being sealed (not the name's).
func _move_problems() -> Array[String]:
	var out: Array[String] = []
	if not _design.is_composed():
		return out
	for move in _design.moves:
		for p in HatsuParts.move_problems(move):
			if not p in out:
				out.append(p)
	var nen_type := _nen().nen_type
	for move in _design.moves:
		for pair: Array in [[HatsuParts.KIND_CARRIER, HatsuParts.carrier_of(move)]]:
			var r := HatsuDraft.refusal(move, pair[0], pair[1], 0, nen_type)
			if not r.is_empty() and not r in out:
				out.append(r)
		for e in HatsuParts.effects_of(move):
			var r := HatsuDraft.refusal({}, HatsuParts.KIND_EFFECT, StringName(e.get("id", &"")), 0, nen_type)
			if not r.is_empty() and not r in out:
				out.append(r)
	for p in HatsuParts.design_problems(_design.moves):
		if not p in out:
			out.append(p)
	return out


# Limits and vows --------------------------------------------------------------------

func _move_bind(dir: int) -> void:
	var count := HatsuConditions.catalog().size() + 1
	_bind_cursor = posmod(_bind_cursor + dir, count)
	if _bind_cursor < _bind_scroll:
		_bind_scroll = _bind_cursor
	elif _bind_cursor >= _bind_scroll + BIND_VISIBLE and _bind_cursor < count - 1:
		_bind_scroll = _bind_cursor - BIND_VISIBLE + 1
	_cursor_time = 0.0
	UiSounds.hover()


## Why condition `id` at `level` can't bind this design ("" if it can).
func _condition_clash(id: StringName, level: int) -> String:
	if _design.is_composed():
		for move in _design.moves:
			var clash := HatsuConditions.move_conflict(id, move, level)
			if not clash.is_empty():
				return clash
		return ""
	return HatsuConditions.form_conflict(id, _design.form, level)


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
		# Taking it up: refuse what can't be held together, and say why.
		if _design.conditions.size() >= HatsuConditions.MAX_CONDITIONS:
			_refuse("A mind can keep at most %d conditions on one ability." % HatsuConditions.MAX_CONDITIONS)
			return
		for c: Dictionary in _design.conditions:
			var clash := HatsuConditions.conflict(id, c.id)
			if not clash.is_empty():
				_refuse(clash)
				return
	if level >= 0:
		var with_moves := _condition_clash(id, level)
		if not with_moves.is_empty():
			_refuse(with_moves)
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


# Notes ------------------------------------------------------------------------------

## A refusal (or a warning) in red ink across the foot of the sheet.
func _refuse(text: String, shake := true) -> void:
	_note = text
	_note_left = 3.6
	_note_red = true
	_refuse_shake = 1.0 if shake else 0.0
	if shake:
		UiSounds.back()


## A plain remark in ink across the foot of the sheet.
func _say(text: String) -> void:
	_note = text
	_note_left = 3.2
	_note_red = false
	_refuse_shake = 0.0


func _on_name_changed(text: String) -> void:
	_design.ability_name = text.strip_edges()


func _name_ideas() -> Array:
	return NAME_IDEAS.get(_design.category, [])


## Up/down walks the Name step's rows, left/right walks a row (ideas, the
## colour chips: these choose as they go, like a quick change) or moves a
## fine-tune slider.
func _name_direction(dir: Vector2i) -> void:
	if dir.y != 0:
		var row := clampi(_name_cursor + dir.y, NAME_ROW_FIELD, NAME_ROW_GO)
		if row == NAME_ROW_IDEAS and _name_ideas().is_empty():
			row = clampi(row + dir.y, NAME_ROW_FIELD, NAME_ROW_GO)
		if row == _name_cursor:
			return
		_name_cursor = row
		match row:
			NAME_ROW_FIELD:
				_name_edit.grab_focus()
			NAME_ROW_IDEAS:
				_name_col = clampi(_name_col, 0, maxi(0, _name_ideas().size() - 1))
			NAME_ROW_CHIPS:
				_name_col = maxi(0, _chip_of_choice())
		_cursor_time = 0.0
		UiSounds.hover()
		return
	match _name_cursor:
		NAME_ROW_IDEAS:
			var next := clampi(_name_col + dir.x, 0, maxi(0, _name_ideas().size() - 1))
			if next != _name_col:
				_name_col = next
				_cursor_time = 0.0
				UiSounds.hover()
		NAME_ROW_CHIPS:
			var next := clampi(_name_col + dir.x, 0, HatsuTint.PALETTE.size())
			if next != _name_col:
				_name_col = next
				_cursor_time = 0.0
				_choose_chip(next, true)
		NAME_ROW_HUE:
			_set_color_tune(_color_hue + dir.x * HatsuDraft.HUE_STEP, _color_bright)
		NAME_ROW_BRIGHT:
			_set_color_tune(_color_hue, _color_bright + dir.x * HatsuDraft.BRIGHT_STEP)


## Reads the design's colour into the choice (once per draft: a new draft,
## a preset taken, a rewrite opened).
func _load_color() -> void:
	if _design == null or _color_for == _design:
		return
	_color_for = _design
	var state := HatsuDraft.color_state(_design)
	_color_index = int(state.index)
	_color_hue = float(state.hue)
	_color_bright = float(state.bright)
	_color_own = state.own
	_shown_color = HatsuTint.of_design(_design)


## The chip of the current choice (0 Auto, 1.. the swatches, -1 a colour of
## one's own that matches none).
func _chip_of_choice() -> int:
	if _color_index >= 0:
		return _color_index + 1
	return 0 if _color_index == HatsuDraft.COLOR_AUTO else -1


## Chooses colour chip `chip` (0 Auto): the fine-tune starts again from it.
func _choose_chip(chip: int, quiet := false) -> void:
	if mode == Mode.REVIEW or _design == null:
		return
	_load_color()
	_color_index = HatsuDraft.COLOR_AUTO if chip <= 0 else chip - 1
	_color_hue = 0.0
	_color_bright = 0.0
	_color_own = HatsuTint.AUTO
	HatsuDraft.apply_color(_design, _color_index, 0.0, 0.0)
	if quiet:
		UiSounds.tick(float(chip) / float(HatsuTint.PALETTE.size()))
	else:
		UiSounds.press()


## The fine-tune of the chosen colour (hue in turns, brightness -1..1).
func _set_color_tune(hue: float, bright: float) -> void:
	if mode == Mode.REVIEW or _design == null:
		return
	_load_color()
	hue = clampf(snappedf(hue, HatsuDraft.HUE_STEP * 0.5), -HatsuDraft.HUE_RANGE, HatsuDraft.HUE_RANGE)
	bright = clampf(snappedf(bright, HatsuDraft.BRIGHT_STEP * 0.5), -1.0, 1.0)
	if is_equal_approx(hue, _color_hue) and is_equal_approx(bright, _color_bright):
		return
	_color_hue = hue
	_color_bright = bright
	HatsuDraft.apply_color(_design, _color_index, hue, bright, _color_own)
	UiSounds.tick(0.5 + 0.5 * (hue / HatsuDraft.HUE_RANGE if _name_cursor == NAME_ROW_HUE else bright))


func _drag_color_to(at: Vector2) -> void:
	var track := _color_track(_drag_color)
	var u := clampf((at.x - track.position.x) / track.size.x, 0.0, 1.0)
	if _drag_color == NAME_ROW_HUE:
		_set_color_tune(snappedf((u * 2.0 - 1.0) * HatsuDraft.HUE_RANGE, HatsuDraft.HUE_STEP), _color_bright)
	else:
		_set_color_tune(_color_hue, snappedf(u * 2.0 - 1.0, HatsuDraft.BRIGHT_STEP))


## The wisp colour of a property swatch: the chosen colour, or (Auto) what
## that property would give in the current move's category, so the builder
## shows each property as it will look.
func _swatch_color(property: StringName) -> Color:
	if _design == null:
		return HatsuInk.AURA
	if _design.color.a > 0.0:
		return HatsuTint.luminous(_design.color)
	var move := _move()
	var category: int = HatsuParts.CARRIERS.get(HatsuParts.carrier_of(move), _design.category) if not move.is_empty() else _design.category
	return HatsuTint.default_for(category, property)


## The name it will be sealed with: the one written, else the first move's.
func _effective_name() -> String:
	return HatsuDraft.effective_name(_design)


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


# --- Trying it on the mat (free training) ------------------------------------------

## Why the draft can't be tried now ("" if it can).
func try_refusal() -> String:
	if story:
		return "Oboro will have you try it on the dummy once it is sealed."
	if mode == Mode.REVIEW:
		return "It is already yours: close the scroll and use it."
	if not _design.is_composed():
		return "There is nothing to try yet."
	var problems := _move_problems()
	if not problems.is_empty():
		return "Not yet: " + problems[0]
	return ""


## Holds the draft for a moment and sets the user down on the dojo mat
## facing the dummies; the overlay brings them back (_try_end).
func _try_start() -> void:
	if not _open or _ceremony or _step == Step.BEGIN and mode == Mode.CREATE and _reached == Step.BEGIN:
		if _open and not _ceremony:
			_refuse("Choose a starting point first.")
		return
	var refusal := try_refusal()
	if not refusal.is_empty():
		_refuse(refusal)
		return
	var player := _player()
	var nen := _nen()
	UiSounds.press()
	_try_previous = nen.design
	_try_previous_saved = nen.progress.hatsu_design.duplicate(true)
	_try_position = player.global_position
	_try_facing = player.visual.rotation.y
	_try_view = Vector2(player.camera_rig.yaw, player.camera_rig.pitch)
	_try_reserve = nen.aura.reserve
	var probe := HatsuDesign.from_dict(_design.to_dict())
	probe.ability_name = _effective_name()
	probe.sealed_at = 0
	probe.broken = {}
	_trying = true
	_open = false
	_name_edit.release_focus()
	_move_edit.release_focus()
	var journal := get_tree().root.get_node_or_null(^"NenJournal")
	_try_journal = journal != null and journal.has_method(&"is_open") and journal.call(&"is_open")
	if _try_journal:
		journal.call(&"close")
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	nen.apply_design(probe, false)
	# The draft is only held for the try: what is kept on disk stays as it was.
	nen.progress.hatsu_design = _try_previous_saved.duplicate(true)
	var store := get_node_or_null(^"/root/Progress")
	if store and store.has_method("save_progress") and store.get("data") == nen.progress:
		store.save_progress()
	player.teleport(TRY_SPOT, PI)
	var to_dummy := TRY_DUMMY - TRY_SPOT
	player.camera_rig.set_view(atan2(-to_dummy.x, -to_dummy.z), deg_to_rad(-12.0))
	nen.aura.reserve = nen.aura.stats.reserve_max
	_try_overlay.start(probe.ability_name, nen.hatsu, TRY_SECONDS)
	StorySounds.play(&"breath_in", -14.0)
	print("[hatsu] trying \"%s\" (%d moves) on the mat" % [probe.ability_name, probe.moves.size()])
	try_started.emit()


## Back from the mat: the design held before is restored, the user put back
## where they stood, and the scroll reopened where it was left.
func _try_end() -> void:
	if not _trying:
		return
	_trying = false
	_try_overlay.stop()
	var player := _player()
	var nen := _nen()
	if player and nen:
		player.teleport(_try_position, _try_facing)
		player.camera_rig.set_view(_try_view.x, _try_view.y)
		nen.apply_design(_try_previous)
		nen.progress.hatsu_design = _try_previous_saved.duplicate(true)
		nen.aura.reserve = minf(_try_reserve, nen.aura.stats.reserve_max)
	_try_previous = null
	try_ended.emit()
	if _try_journal:
		var journal := get_tree().root.get_node_or_null(^"NenJournal")
		if journal and journal.has_method(&"open"):
			journal.call(&"open")
	if nen:
		_show()
		_go(Step.MOVES, true)
		_say("Back at the scroll. Nothing was sealed; your draft is as you left it.")


# --- Sealing -----------------------------------------------------------------------------

func _arm_hold() -> void:
	if mode == Mode.REVIEW:
		return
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
	_move_edit.release_focus()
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
	_scroll.play_name(_design.ability_name, _seal_title(), line)
	print("[hatsu] sealing \"%s\": %s, %d moves, capacity %.1f, conditions x%.2f" % [_design.ability_name,
		NenType.CATEGORY_NAMES[_design.category], _design.moves.size(), _design.capacity_used(_nen().nen_type),
		_design.condition_multiplier()])


## The line under the name on the scroll: its category and its moves.
func _seal_title() -> String:
	var category: String = NenType.CATEGORY_NAMES.get(_design.category, "")
	if not _design.is_composed():
		return "%s  ·  %s" % [category, HatsuForms.form_name(_design.form)]
	var names: Array[String] = []
	for move in _design.moves:
		names.append(HatsuParts.move_name(move))
	return "%s  ·  %s" % [category, "  ·  ".join(names)]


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
		Step.BEGIN: _draw_begin()
		Step.MOVES: _draw_moves()
		Step.BINDS: _draw_binds()
		Step.NAME: _draw_name()
		Step.SEAL: _draw_seal()
	_draw_footer()


func _draw_header() -> void:
	var s := _sheet
	s.draw_string(_ink.brush, Vector2(42, 96), "発", HORIZONTAL_ALIGNMENT_LEFT, -1, 64, HatsuInk.INK)
	_ink.spaced(s, _ink.serif, "HATSU", Vector2(124, 56), 16, 6.0, HatsuInk.INK_SOFT)
	var line := "An ability of your own, born of what you are."
	match mode:
		Mode.REVIEW: line = "Sealed. What you made, as you made it."
		Mode.REWRITE: line = "Rewriting it. What is forgotten leaves a scar." if story else "Rewriting it, freely: this is free training."
	_ink.wrapped(s, _ink.italic, line, Vector2(124, 82), 330, 15, HatsuInk.RUST, 2)
	# The steps, as tabs.
	var x0 := 466.0
	var tab_w := 110.0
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
		s.draw_string(_ink.bold if current else _ink.serif, Vector2(rect.position.x, rect.position.y + 57), STEP_NAMES[i],
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 14, Color(color, alpha))
		if current:
			_ink.brush_rule(s, Vector2(rect.position.x + 14, rect.position.y + 67), rect.size.x - 28, 0.9, HatsuInk.SEAL_RED, 3.0)
		elif done:
			var c := Vector2(rect.end.x - 16, rect.position.y + 16)
			s.draw_polyline(PackedVector2Array([c + Vector2(-5, 0), c + Vector2(-1, 4), c + Vector2(6, -6)]), Color(HatsuInk.INK_SOFT, 0.7), 2.0, true)
		if can_open:
			_hits.append([rect, "tab", i, 0])
	_ink.brush_rule(s, Vector2(40, 116), SHEET.x - 80, 0.5)


func _draw_footer() -> void:
	var s := _sheet
	var y := SHEET.y - 24
	_ink.brush_rule(s, Vector2(40, y - 28), SHEET.x - 80, 0.25)
	if _note_left > 0.0:
		var shake := sin(_time * 60.0) * 3.0 * _refuse_shake
		var alpha := minf(1.0, _note_left * 2.0)
		var color := HatsuInk.VOW_RED if _note_red else HatsuInk.INK
		s.draw_string(_ink.italic, Vector2(44 + shake, y), _note, HORIZONTAL_ALIGNMENT_LEFT, SHEET.x - 88, 16, Color(color, alpha))
		return
	s.draw_string(_ink.italic, Vector2(44, y), _hint_line(), HORIZONTAL_ALIGNMENT_LEFT, SHEET.x - 88, 15, Color(HatsuInk.INK_FAINT, 1.0))


func _hint_line() -> String:
	var pad := Settings.active_device == Settings.Device.CONTROLLER
	var arrows := "D-pad" if pad else "Arrows"
	var accept := Settings.hint(&"ui_accept", "Enter")
	var cancel := Settings.hint(&"ui_cancel", "Esc")
	var parts: Array[String] = []
	if mode == Mode.REVIEW:
		parts.append("Only Oboro can help you rewrite it." if story else "%s  rewrite it" % accept)
		parts.append("%s  close" % cancel)
		return "   ·   ".join(parts)
	match _step:
		Step.BEGIN:
			parts.append("%s  choose" % arrows)
			parts.append("%s  start from this" % accept)
		Step.MOVES:
			match _zone:
				Zone.STRIP:
					parts.append("Left/Right  moves")
					parts.append("%s  open" % accept)
					parts.append("Down  its parts")
				Zone.SLOTS:
					parts.append("Up/Down  part")
					match _slot_kind():
						&"carrier", &"property", &"trigger":
							parts.append("Left/Right  quick change")
							parts.append("%s  all choices" % accept)
						&"effect":
							if HatsuDraft.level_of(_move(), int(_slot_info().index)) >= 0:
								parts.append("Left/Right  depth")
							parts.append("%s  all effects" % accept)
						&"name": parts.append("%s  rename" % accept)
						&"tuning": parts.append("%s  tune" % accept)
						&"order": parts.append("Left/Right  earlier or later")
						&"remove": parts.append("%s  let it go" % accept)
						&"continue": parts.append("%s  continue" % accept)
				Zone.PICK:
					if _slot_kind() == &"tuning":
						parts.append("Up/Down  tunable")
						parts.append("Left/Right  further or back")
					else:
						parts.append("%s  choose" % arrows)
						parts.append("%s  take it" % accept)
			if _design.moves.size() > 1:
				parts.append("%s  other move" % ("LB/RB" if pad else "%s/%s" % [Settings.hint(&"ko", "Q"), Settings.hint(&"en", "E")]))
		Step.BINDS:
			parts.append("Up/Down  choose")
			parts.append("Left/Right  severity")
			parts.append("%s  take or drop it" % accept)
		Step.NAME:
			match _name_cursor:
				NAME_ROW_FIELD:
					parts.append("Type a name" if not pad else "%s  choose" % arrows)
					parts.append("Down  ideas and colour")
				NAME_ROW_IDEAS:
					parts.append("Left/Right  idea")
					parts.append("%s  take it" % accept)
				NAME_ROW_CHIPS:
					parts.append("Left/Right  colour")
					parts.append("Down  fine-tune")
				NAME_ROW_HUE, NAME_ROW_BRIGHT:
					parts.append("Left/Right  adjust")
					parts.append("%s  reset" % accept)
				_:
					parts.append("%s  continue" % accept)
		Step.SEAL:
			parts.append("Hold %s  to seal" % accept)
	if not story and _step != Step.BEGIN:
		parts.append("%s  try it" % Settings.hint(&"ten_toggle", "T"))
	parts.append("%s  %s" % [cancel, "close" if _step == Step.BEGIN else "back"])
	return "   ·   ".join(parts)


## Text brushed in from the left, `t` seconds after it changed.
func _draw_brushed(text: String, at: Vector2, width: float, font_size: int, color: Color, t: float, max_lines := 3) -> float:
	var s := _sheet
	var font := _ink.italic
	var lines := _ink.wrap_lines(font, text, width, font_size)
	var shown := t * 120.0
	var y := at.y
	var before := 0
	for i in mini(lines.size(), max_lines):
		var line: String = lines[i]
		var visible_chars := clampi(int(shown) - before, 0, line.length())
		var solid := maxi(0, visible_chars - 8)
		if solid > 0:
			s.draw_string(font, Vector2(at.x, y), line.left(solid), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		var x := at.x + _ink.width(font, line.left(solid), font_size)
		for c in range(solid, visible_chars):
			var k := 1.0 - float(c - solid) / 8.0
			s.draw_string(font, Vector2(x, y), line[c], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(color, color.a * k))
			x += _ink.width(font, line[c], font_size)
		before += line.length() + 1
		y += font_size + 6
	return y


# --- Step one: begin ---------------------------------------------------------------------

func _card_rect(index: int) -> Rect2:
	var col := index % GALLERY_COLS
	var row := index / GALLERY_COLS
	return Rect2(Vector2(40 + col * CARD_STEP.x, GALLERY_TOP + row * CARD_STEP.y), CARD)


func _draw_begin() -> void:
	var s := _sheet
	var nen_type := _nen().nen_type
	s.draw_string(_ink.italic, Vector2(44, 140), "Begin from a blank sheet, or from an idea below. Whatever you start from stays yours to change, every part of it.",
		HORIZONTAL_ALIGNMENT_LEFT, SHEET.x - 88, 15, HatsuInk.INK_SOFT)
	var appear := HatsuInk.ease_out(_step_time * 2.0)
	for i in _card_count():
		var rect := _card_rect(i)
		rect.position.y += (1.0 - HatsuInk.ease_out(_step_time * 2.6 - i * 0.04)) * 10.0
		_draw_card(i, rect, nen_type, appear)
		_hits.append([rect, "card", i, 0])
	_draw_card_detail(_card, nen_type)


func _draw_card(index: int, rect: Rect2, nen_type: int, appear: float) -> void:
	var s := _sheet
	var entry := _card_entry(index)
	var current := index == _card
	var chosen: bool = _reached > Step.BEGIN and entry.get("id", &"") == preset_used
	s.draw_rect(rect, Color(HatsuInk.INK, 0.035 * appear))
	s.draw_rect(rect, Color(HatsuInk.INK, (0.5 if current else 0.18) * appear), false, 2.0 if current else 1.0)
	if current:
		s.draw_rect(rect.grow(-1), Color(HatsuInk.INK, 0.075))
		if _confirm_left > 0.0 and _confirm_card == index:
			s.draw_rect(rect.grow(3), Color(HatsuInk.VOW_RED, 0.6 + 0.3 * sin(_time * 8.0)), false, 2.0)
	var id: StringName = entry.get("id", &"")
	var locked := not entry.is_empty() and HatsuDraft.preset_locked(entry, nen_type)
	_ink.stamp(s, rect.position + Vector2(12, 12), 44.0, PRESET_SEALS.get(id, "発"), 0.95 * appear,
		HatsuInk.SEAL_RED if not locked else HatsuInk.INK_FAINT)
	if current:
		_ink.enso(s, rect.position + Vector2(34, 34), 30.0, HatsuInk.ease_out(_cursor_time * 3.5), Color(HatsuInk.INK, 0.75), 3.5, index * 0.6)
	var title: String = entry.get("name", "Blank Sheet")
	var size := 19
	while size > 14 and _ink.width(_ink.bold, title, size) > CARD.x - 76:
		size -= 1
	s.draw_string(_ink.bold, rect.position + Vector2(66, 32), title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, HatsuInk.INK)
	if entry.is_empty():
		s.draw_string(_ink.italic, rect.position + Vector2(66, 54), "start from nothing", HORIZONTAL_ALIGNMENT_LEFT, CARD.x - 72, 15, HatsuInk.INK_SOFT)
		s.draw_string(_ink.italic, rect.position + Vector2(14, 96), "one empty move", HORIZONTAL_ALIGNMENT_LEFT, CARD.x - 28, 15, HatsuInk.RUST)
		return
	var own: bool = entry.type == nen_type
	var who := "for your type" if own else "for %ss" % NenType.USER_NAMES[entry.type]
	s.draw_string(_ink.italic, rect.position + Vector2(66, 54), who, HORIZONTAL_ALIGNMENT_LEFT, CARD.x - 72, 15,
		HatsuInk.SEAL_RED if own else HatsuInk.INK_SOFT)
	var fit := HatsuDraft.preset_fit(entry, nen_type)
	var design := HatsuPresets.design(id)
	var used := design.capacity_used(nen_type)
	if locked:
		s.draw_string(_ink.italic, rect.position + Vector2(14, 96), "has Specialist parts", HORIZONTAL_ALIGNMENT_LEFT, 150, 15, HatsuInk.VOW_RED)
	else:
		_ink.ink_bar(s, Rect2(rect.position + Vector2(14, 72), Vector2(118, 6)), fit * appear, HatsuInk.INK, 0.85, index * 3)
		s.draw_string(_ink.italic, rect.position + Vector2(14, 96), "fit %d%%" % roundi(fit * 100.0), HORIZONTAL_ALIGNMENT_LEFT, 120, 15,
			HatsuInk.INK_SOFT)
	var over := used > HatsuDesign.CAPACITY - scar_of(_nen().progress) - _pending_scar
	s.draw_string(_ink.italic, rect.position + Vector2(0, 78), "memory", HORIZONTAL_ALIGNMENT_RIGHT, CARD.x - 12, 14, HatsuInk.INK_FAINT)
	s.draw_string(_ink.serif, rect.position + Vector2(0, 99), "%d" % ceili(used), HORIZONTAL_ALIGNMENT_RIGHT, CARD.x - 12, 22,
		HatsuInk.VOW_RED if over else HatsuInk.INK)
	if chosen:
		s.draw_string(_ink.bold, rect.position + Vector2(0, 54), "yours", HORIZONTAL_ALIGNMENT_RIGHT, CARD.x - 12, 13, HatsuInk.SEAL_RED)


func _draw_card_detail(index: int, nen_type: int) -> void:
	var s := _sheet
	var entry := _card_entry(index)
	var top := GALLERY_TOP + 4 * CARD_STEP.y + 6
	_ink.brush_rule(s, Vector2(40, top), SHEET.x - 80, 0.35)
	if entry.is_empty():
		s.draw_string(_ink.brush, Vector2(44, top + 38), "A blank sheet", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, HatsuInk.INK)
		_ink.wrapped(s, _ink.italic, "One empty move, nothing chosen. Pick how it reaches the world, what it does to what it reaches, and when it goes off. Add up to %d moves." % HatsuParts.MAX_MOVES,
			Vector2(44, top + 68), SHEET.x - 88, 16, HatsuInk.INK_SOFT, 2)
		return
	var title_size := 28
	s.draw_string(_ink.brush, Vector2(44, top + 38), entry.name, HORIZONTAL_ALIGNMENT_LEFT, 430, title_size, HatsuInk.INK)
	_ink.wrapped(s, _ink.italic, entry.idea, Vector2(44, top + 66), 440, 15, HatsuInk.INK_SOFT, 3, 3)
	var x := 510.0
	var y := top + 30
	var moves: Array = entry.moves
	for i in moves.size():
		var move: Dictionary = moves[i]
		s.draw_string(_ink.kanji, Vector2(x, y), MOVE_NUMERALS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, HatsuInk.SEAL_RED)
		s.draw_string(_ink.bold, Vector2(x + 26, y), HatsuParts.move_name(move), HORIZONTAL_ALIGNMENT_LEFT, 150, 16, HatsuInk.INK)
		var parts := "%s · %s · %s" % [HatsuParts.part_name(HatsuParts.KIND_CARRIER, HatsuParts.carrier_of(move)), HatsuParts.effects_title(move),
			HatsuParts.part_name(HatsuParts.KIND_TRIGGER, HatsuParts.trigger_of(move))]
		s.draw_string(_ink.italic, Vector2(x + 180, y), parts, HORIZONTAL_ALIGNMENT_LEFT, SHEET.x - 44 - x - 180, 15, HatsuInk.INK_SOFT)
		y += 27


# --- Step two: moves -------------------------------------------------------------------

func _draw_moves() -> void:
	if not _design.is_composed():
		return
	_draw_strip()
	var move := _move()
	_draw_brushed(_sentence, Vector2(44, SENTENCE_Y), SHEET.x - 88, 18, HatsuInk.INK, _sentence_t)
	var problems := _move_problems()
	if not problems.is_empty():
		var line := problems[0]
		if problems.size() > 1:
			line += "   (+%d more)" % (problems.size() - 1)
		var shake := sin(_time * 50.0) * 2.0 * _refuse_shake
		s_mark(Vector2(48 + shake, SLOTS_TOP - 15))
		_sheet.draw_string(_ink.italic, Vector2(62 + shake, SLOTS_TOP - 10), line, HORIZONTAL_ALIGNMENT_LEFT, SHEET.x - 110, 15, HatsuInk.VOW_RED)
	_draw_slots(move)
	match _slot_kind():
		&"carrier", &"property", &"effect", &"trigger":
			_draw_options()
			_draw_detail()
		&"tuning":
			_draw_tuning()
		_:
			_draw_overview()


## A small red mark for something wrong.
func s_mark(at: Vector2) -> void:
	_sheet.draw_circle(at, 7.0, HatsuInk.VOW_RED, true, -1.0, true)
	_sheet.draw_string(_ink.bold, at + Vector2(-6, 5), "!", HORIZONTAL_ALIGNMENT_CENTER, 12, 12, HatsuInk.PAPER)


func _draw_strip() -> void:
	var s := _sheet
	var items := _strip_items()
	var nen_type := _nen().nen_type
	for i in items.size():
		var item: Dictionary = items[i]
		var rect: Rect2 = item.rect
		var cursor := _zone == Zone.STRIP and i == _strip
		_hits.append([rect, "strip", i, 0])
		match item.kind:
			&"move":
				var index := int(item.index)
				var move := _design.moves[index]
				var current := index == _move_i
				s.draw_rect(rect, Color(HatsuInk.INK, 0.07 if current else 0.02))
				s.draw_rect(rect, Color(HatsuInk.INK, 0.5 if current else 0.2), false, 1.5 if current else 1.0)
				if cursor:
					_ink.wash(s, rect, HatsuInk.INK, 0.12, i * 5 + 1)
				if current:
					_ink.brush_rule(s, Vector2(rect.position.x + 6, rect.end.y - 2), rect.size.x - 12, 0.9, HatsuInk.SEAL_RED, 3.0)
				s.draw_string(_ink.brush if current else _ink.kanji, rect.position + Vector2(10, 29), MOVE_NUMERALS[index],
					HORIZONTAL_ALIGNMENT_LEFT, -1, 22, HatsuInk.SEAL_RED if current else HatsuInk.INK_SOFT)
				var label := _move_label(move)
				var size := 17
				while size > 13 and _ink.width(_ink.bold, label, size) > rect.size.x - 96:
					size -= 1
				s.draw_string(_ink.bold if current else _ink.serif, rect.position + Vector2(42, 28), label, HORIZONTAL_ALIGNMENT_LEFT,
					rect.size.x - 92, size, HatsuInk.INK if current else HatsuInk.INK_SOFT)
				s.draw_string(_ink.italic, rect.position + Vector2(0, 28), "%.0f" % HatsuParts.move_capacity(move, nen_type),
					HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x - 10, 15, HatsuInk.INK_FAINT)
				if index == 0 and _design.moves.size() > 1:
					s.draw_string(_ink.kanji, rect.position + Vector2(0, 28), (NenType.KANJI[_design.category] as String).left(1),
						HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x - 40, 15, HatsuInk.RUST)
			&"add":
				_ink.dashed(s, rect.position, Vector2(rect.end.x, rect.position.y), Color(HatsuInk.INK, 0.4), 10)
				_ink.dashed(s, Vector2(rect.position.x, rect.end.y), rect.end, Color(HatsuInk.INK, 0.4), 10)
				if cursor:
					_ink.wash(s, rect, HatsuInk.INK, 0.12, 9)
				s.draw_string(_ink.bold, rect.position + Vector2(0, 28), "+  add a move", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 16,
					HatsuInk.INK if cursor else HatsuInk.INK_SOFT)
			&"try":
				var can := try_refusal().is_empty()
				var alpha := 1.0 if can else 0.4
				if cursor:
					_ink.wash(s, rect, HatsuInk.SEAL_RED, 0.14, 13)
				s.draw_rect(rect, Color(HatsuInk.SEAL_RED, 0.5 * alpha), false, 1.5)
				_ink.stamp(s, rect.position + Vector2(8, 7), 28.0, "試", 0.9 * alpha)
				s.draw_string(_ink.bold, rect.position + Vector2(44, 27), "TRY IT" if not story else "TRY: AFTER",
					HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(HatsuInk.INK, alpha))
				s.draw_string(_ink.italic, rect.position + Vector2(0, 27), Settings.hint(&"ten_toggle", "T"), HORIZONTAL_ALIGNMENT_RIGHT,
					rect.size.x - 10, 14, Color(HatsuInk.SEAL_RED, alpha))


func _slot_rect(index: int) -> Rect2:
	return Rect2(SLOTS_X, SLOTS_TOP + index * SLOT_H, SLOTS_W, SLOT_H - 3)


func _draw_slots(move: Dictionary) -> void:
	var s := _sheet
	var nen_type := _nen().nen_type
	var slots := _slots()
	var rows := HatsuDraft.part_rows(_design, move, nen_type)
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var kind: StringName = slot.kind
		var rect := _slot_rect(i)
		var current := i == _slot
		if current and _zone == Zone.SLOTS:
			_ink.wash(s, rect, HatsuInk.INK, 0.11, i * 7 + 2)
		elif current and _zone == Zone.PICK:
			_ink.wash(s, rect, HatsuInk.SEAL_RED, 0.08, i * 7 + 2)
			s.draw_line(Vector2(rect.end.x + 4, rect.get_center().y), Vector2(PICK_X - 6, rect.get_center().y), Color(HatsuInk.SEAL_RED, 0.5), 2.0, true)
		_hits.append([rect, "slot", i, 0])
		var base_y := rect.position.y + 27
		var label: String = SLOT_LABELS.get(kind, "")
		if kind == &"effect":
			label = "EFFECT %d" % (int(slot.index) + 1)
		s.draw_string(_ink.bold, Vector2(rect.position.x + 22, base_y), label, HORIZONTAL_ALIGNMENT_LEFT, 96, 14, HatsuInk.INK_SOFT)
		var problem := ""
		var part := _part_kind(kind)
		if part != &"":
			problem = HatsuDraft.slot_problem(move, part, int(slot.index), nen_type)
		if not problem.is_empty():
			s_mark(Vector2(rect.position.x + 9, rect.get_center().y))
		var vx := rect.position.x + 116
		var value_w := rect.size.x - 116 - 52
		var value := _slot_value(slot)
		var text := ""
		var faint := false
		match kind:
			&"name":
				text = String(move.get("name", "")).strip_edges()
				if text.is_empty():
					text = "unnamed: %s" % _move_label(move) if HatsuParts.CARRIERS.has(HatsuParts.carrier_of(move)) else "unnamed"
					faint = true
				if _move_edit.visible and _move_edit.has_focus():
					text = ""
					_ink.brush_rule(s, Vector2(vx, rect.end.y - 4), value_w + 40, 0.9, HatsuInk.SEAL_RED, 2.0)
			&"carrier":
				if value == &"":
					text = "choose how it reaches"
					faint = true
				else:
					text = HatsuParts.part_name(HatsuParts.KIND_CARRIER, value)
			&"property":
				HatsuSwatch.draw(s, Vector2(vx + 11, rect.get_center().y), 11.0, value, _time, i, _swatch_color(value))
				vx += 28
				value_w -= 28
				text = HatsuParts.part_name(HatsuParts.KIND_PROPERTY, value)
			&"effect":
				if value == &"":
					text = "+  add an effect" if HatsuParts.effects_of(move).size() > 0 else "+  what does it do?"
					faint = true
				else:
					text = HatsuParts.part_name(HatsuParts.KIND_EFFECT, value)
					var level := HatsuDraft.level_of(move, int(slot.index))
					value_w -= 52
					for l in 3:
						var pip := Vector2(rect.end.x - 92 + l * 15, rect.get_center().y)
						if l <= level:
							s.draw_circle(pip, 5.0, HatsuInk.INK, true, -1.0, true)
						else:
							s.draw_arc(pip, 5.0, 0, TAU, 16, Color(HatsuInk.INK, 0.45), 1.2, true)
						_hits.append([Rect2(pip - Vector2(8, 10), Vector2(16, 20)), "level", i, l])
			&"trigger":
				text = HatsuParts.part_name(HatsuParts.KIND_TRIGGER, value)
			&"tuning":
				var count := _tunables().size()
				text = "%d tunable%s" % [count, "" if count == 1 else "s"] if count > 0 else "nothing to tune"
				faint = count == 0
			&"order":
				text = "%d of %d" % [_move_i + 1, _design.moves.size()]
				for side: int in [-1, 1]:
					var arrow_rect := Rect2(vx + (110.0 if side > 0 else -6.0), rect.position.y + 4, 28, rect.size.y - 8)
					s.draw_string(_ink.serif, Vector2(arrow_rect.position.x, base_y), "▸" if side > 0 else "◂", HORIZONTAL_ALIGNMENT_CENTER,
						arrow_rect.size.x, 17, HatsuInk.INK_SOFT)
					_hits.append([arrow_rect, "slot_arrow", i, side])
				vx += 26
			&"remove":
				text = "press again to let it go" if _remove_left > 0.0 else "let this move go"
				faint = _remove_left <= 0.0
			&"continue":
				s.draw_string(_ink.bold, Vector2(rect.position.x, base_y), "CONTINUE  ▸", HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x - 14, 16,
					HatsuInk.INK if current else HatsuInk.INK_SOFT)
		if not text.is_empty():
			var size := 17
			var font := _ink.serif if not faint else _ink.italic
			while size > 13 and _ink.width(font, text, size) > value_w:
				size -= 1
			var color := HatsuInk.VOW_RED if not problem.is_empty() and kind != &"effect" else (HatsuInk.INK_FAINT if faint else HatsuInk.INK)
			if kind == &"remove" and _remove_left > 0.0:
				color = HatsuInk.VOW_RED
			if kind == &"effect" and not problem.is_empty() and value != &"":
				color = HatsuInk.VOW_RED
			s.draw_string(font, Vector2(vx, base_y), text, HORIZONTAL_ALIGNMENT_LEFT, value_w + 6, size, color)
		# What this part takes of the memory, the dearest in red.
		if part != &"" and value != &"":
			for row: Dictionary in rows:
				if row.kind == part and row.id == value:
					s.draw_string(_ink.italic, Vector2(rect.position.x, base_y), "%.1f" % float(row.capacity), HORIZONTAL_ALIGNMENT_RIGHT,
						rect.size.x - 8, 15, HatsuInk.SEAL_RED if row.heaviest else HatsuInk.INK_FAINT)


# The choices for one part -------------------------------------------------------------

## Categories, your own first, then outward round the hexagon.
func _category_order() -> Array[int]:
	var own := _nen().nen_type
	var out: Array[int] = []
	out.assign(NenType.LIST_ORDER)
	out.sort_custom(func(a: int, b: int) -> bool:
		var da := NenType.distance(own, a)
		var db := NenType.distance(own, b)
		return da < db or (da == db and NenType.LIST_ORDER.find(a) < NenType.LIST_ORDER.find(b)))
	return out


## The choices for the part under the cursor: Array of {id, rect, group}.
func _options() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var s := _slot_info()
	match s.kind:
		&"carrier":
			var y := PICK_TOP
			for c in _category_order():
				var ids := HatsuParts.carriers_of(c)
				for i in ids.size():
					out.append({"id": ids[i], "rect": Rect2(PICK_X + 132 + (i % 3) * 152, y + (i / 3) * 38, 148, 34), "group": c, "group_y": y})
				y += ceili(ids.size() / 3.0) * 38 + 6
		&"property":
			var ids := HatsuParts.ids(HatsuParts.KIND_PROPERTY)
			for i in ids.size():
				out.append({"id": ids[i], "rect": Rect2(PICK_X + (i % 2) * 296, PICK_TOP + (i / 2) * 84, 290, 78), "group": -1})
		&"effect":
			var ids := HatsuParts.ids(HatsuParts.KIND_EFFECT)
			if int(s.index) < HatsuParts.effects_of(_move()).size():
				ids.append(&"")
			for i in ids.size():
				out.append({"id": ids[i], "rect": Rect2(PICK_X + (i % 2) * 296, PICK_TOP + (i / 2) * 42, 290, 38), "group": -1})
		&"trigger":
			var ids := HatsuParts.ids(HatsuParts.KIND_TRIGGER)
			for i in ids.size():
				out.append({"id": ids[i], "rect": Rect2(PICK_X, PICK_TOP + i * 56, PICK_W, 52), "group": -1})
	return out


func _draw_options() -> void:
	var s := _sheet
	var slot := _slot_info()
	var kind := _part_kind(slot.kind)
	var move := _move()
	var nen_type := _nen().nen_type
	var current := _slot_value(slot)
	var options := _options()
	var picking := _zone == Zone.PICK
	var last_group := -2
	for i in options.size():
		var o: Dictionary = options[i]
		var id: StringName = o.id
		var rect: Rect2 = o.rect
		var category := HatsuParts.category_of(kind, id)
		var affinity := NenType.affinity(nen_type, category) if category >= 0 else 1.0
		var locked := category >= 0 and affinity <= 0.0
		var clash := not HatsuDraft.new_problems(move, kind, id, int(slot.index)).is_empty() if id != &"" else false
		var taken := kind == HatsuParts.KIND_EFFECT and id != current and id != &"" and HatsuParts.has_effect(move, id)
		var chosen := id == current and id != &""
		var under := picking and i == _pick
		var alpha := lerpf(0.5, 1.0, affinity) if not locked else 0.35
		if kind == HatsuParts.KIND_CARRIER and int(o.group) != last_group:
			last_group = int(o.group)
			_draw_group_head(int(o.group), float(o.group_y), nen_type)
		if under:
			_ink.wash(s, rect, HatsuInk.INK, 0.14, i * 3 + 1)
			_ink.enso(s, Vector2(rect.position.x + 2, rect.position.y + 4), 7.0, HatsuInk.ease_out(_cursor_time * 4.0), Color(HatsuInk.SEAL_RED, 0.9), 2.5)
		elif chosen:
			_ink.wash(s, rect, HatsuInk.INK, 0.07, i * 3 + 5)
		if chosen:
			s.draw_rect(rect, Color(HatsuInk.INK, 0.6), false, 1.5)
		else:
			s.draw_rect(rect, Color(HatsuInk.INK, 0.12 * alpha), false, 1.0)
		_hits.append([rect, "opt", i, 0])
		var name := HatsuParts.part_name(kind, id) if id != &"" else "✕  take this effect off"
		match kind:
			HatsuParts.KIND_CARRIER:
				var size := 16
				while size > 12 and _ink.width(_ink.serif, name, size) > rect.size.x - 16:
					size -= 1
				s.draw_string(_ink.bold if chosen else _ink.serif, rect.position + Vector2(9, 23), name, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 12, size,
					Color(HatsuInk.INK, alpha))
			HatsuParts.KIND_PROPERTY:
				HatsuSwatch.draw(s, rect.position + Vector2(38, rect.size.y * 0.5), 27.0, id, _time, i * 0.7, _swatch_color(id))
				s.draw_string(_ink.bold, rect.position + Vector2(76, 30), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(HatsuInk.INK, alpha))
				var cost := float(HatsuParts.PROPERTY_INFO[id].cost)
				s.draw_string(_ink.serif, rect.position + Vector2(0, 30), "free" if cost <= 0.0 else "+%d" % roundi(cost),
					HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x - 10, 16, HatsuInk.INK_SOFT)
				_ink.wrapped(s, _ink.italic, String(HatsuParts.PROPERTY_INFO[id].description).get_slice(".", 0) + ".",
					rect.position + Vector2(76, 52), rect.size.x - 84, 14, HatsuInk.INK_SOFT, 2, 2)
			HatsuParts.KIND_EFFECT:
				s.draw_string(_ink.bold if chosen else _ink.serif, rect.position + Vector2(12, 25), name, HORIZONTAL_ALIGNMENT_LEFT, 170, 16,
					Color(HatsuInk.INK if id != &"" else HatsuInk.VOW_RED, alpha * (0.55 if taken else 1.0)))
				if id != &"":
					var tag := "in this move" if taken else ("" if locked else "%d%%" % roundi(affinity * 100.0))
					s.draw_string(_ink.kanji, rect.position + Vector2(rect.size.x - 96, 25), (NenType.KANJI[category] as String).left(1),
						HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(HatsuInk.INK_SOFT, alpha))
					s.draw_string(_ink.italic, rect.position + Vector2(0, 25), tag, HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x - 10, 14,
						Color(HatsuInk.INK_SOFT, alpha))
			HatsuParts.KIND_TRIGGER:
				s.draw_string(_ink.bold, rect.position + Vector2(14, 22), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(HatsuInk.INK, alpha))
				_ink.wrapped(s, _ink.italic, String(HatsuParts.TRIGGER_INFO[id].description), rect.position + Vector2(14, 43), rect.size.x - 150, 14,
					Color(HatsuInk.INK_SOFT, alpha), 1)
				var info: Dictionary = HatsuParts.TRIGGER_INFO[id]
				var right := ("+%d" % roundi(float(info.cost))) if float(info.cost) > 0.0 else "free"
				if float(info.gain) > 1.0:
					right += "   ×%.2f" % float(info.gain)
				s.draw_string(_ink.serif, rect.position + Vector2(0, 22), right, HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x - 12, 15, HatsuInk.INK_SOFT)
		if locked:
			_ink.stamp(s, rect.position + Vector2(rect.size.x - 22, 4), 18.0, "封", 0.8)
		elif clash:
			s.draw_line(rect.position + Vector2(8, rect.size.y - 5), rect.position + Vector2(rect.size.x - 8, rect.size.y - 5),
				Color(HatsuInk.VOW_RED, 0.55), 1.5, true)
			s.draw_string(_ink.bold, rect.position + Vector2(rect.size.x - (118 if kind == HatsuParts.KIND_EFFECT else 18), 14), "✕",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, HatsuInk.VOW_RED)


func _draw_group_head(category: int, y: float, nen_type: int) -> void:
	var s := _sheet
	var affinity := NenType.affinity(nen_type, category)
	var locked := affinity <= 0.0
	var alpha := lerpf(0.45, 1.0, affinity) if not locked else 0.35
	s.draw_string(_ink.brush, Vector2(PICK_X, y + 26), (NenType.KANJI[category] as String).left(1), HORIZONTAL_ALIGNMENT_LEFT, -1, 24,
		Color(HatsuInk.INK, alpha))
	var label := (NenType.CATEGORY_NAMES[category] as String)
	var size := 14
	while size > 11 and _ink.width(_ink.bold, label, size) > 98:
		size -= 1
	s.draw_string(_ink.bold, Vector2(PICK_X + 30, y + 15), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(HatsuInk.INK, alpha))
	var tag := "Specialists only" if locked else ("%d%%  · yours" % roundi(affinity * 100.0) if category == nen_type else "%d%%" % roundi(affinity * 100.0))
	s.draw_string(_ink.italic, Vector2(PICK_X + 30, y + 31), tag, HORIZONTAL_ALIGNMENT_LEFT, 100, 14,
		Color(HatsuInk.SEAL_RED if category == nen_type else (HatsuInk.VOW_RED if locked else HatsuInk.INK_SOFT), alpha))


## The detail under the choices: what the option under the cursor (or the
## part as it is) is, what it would take, and what it would clash with.
func _draw_detail() -> void:
	var s := _sheet
	var slot := _slot_info()
	var kind := _part_kind(slot.kind)
	var move := _move()
	var nen_type := _nen().nen_type
	var options := _options()
	var id := _slot_value(slot)
	if _zone == Zone.PICK and _pick >= 0 and _pick < options.size():
		id = options[_pick].id
	var top := DETAIL_TOP
	_ink.brush_rule(s, Vector2(PICK_X, top - 8), PICK_W, 0.3)
	var x := PICK_X
	var w := PICK_W
	if id == &"":
		var line: String = KIND_HELP.get(slot.kind, "")
		if slot.kind == &"effect" and int(slot.index) < HatsuParts.effects_of(move).size():
			line = "Take this effect off the move; what is left keeps its place."
		s.draw_string(_ink.bold, Vector2(x, top + 18), String(SLOT_LABELS.get(slot.kind, "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HatsuInk.INK)
		_ink.wrapped(s, _ink.italic, line, Vector2(x, top + 44), w, 16, HatsuInk.INK_SOFT, 4)
		return
	var part := HatsuParts.part(kind, id)
	var category := int(part.category)
	var affinity := NenType.affinity(nen_type, category) if category >= 0 else 1.0
	s.draw_string(_ink.bold, Vector2(x, top + 18), String(part.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, HatsuInk.INK)
	var where := ""
	if category >= 0 and (kind != HatsuParts.KIND_PROPERTY or id != &"plain"):
		where = "%s  ·  %s" % [NenType.CATEGORY_NAMES[category], "yours" if category == nen_type else ("beyond you" if affinity <= 0.0 else "%d%% for you" % roundi(affinity * 100.0))]
	s.draw_string(_ink.italic, Vector2(x + _ink.width(_ink.bold, String(part.name), 20) + 14, top + 18), where, HORIZONTAL_ALIGNMENT_LEFT, w - 200, 15,
		HatsuInk.RUST)
	var y := _ink.wrapped(s, _ink.italic, String(part.description), Vector2(x, top + 44), w, 15, HatsuInk.INK_SOFT, 2, 4)
	# What it would take and how strong.
	var probe := move.duplicate(true)
	match kind:
		HatsuParts.KIND_CARRIER: HatsuDraft.set_carrier(probe, id)
		HatsuParts.KIND_PROPERTY: HatsuDraft.set_property(probe, id)
		HatsuParts.KIND_TRIGGER: HatsuDraft.set_trigger(probe, id)
		HatsuParts.KIND_EFFECT:
			if HatsuDraft.refusal(probe, kind, id, int(slot.index), nen_type).is_empty():
				HatsuDraft.set_effect(probe, int(slot.index), id)
	var takes := HatsuParts.move_capacity(probe, nen_type)
	var now := HatsuParts.move_capacity(move, nen_type)
	var delta := takes - now
	var cost_line := "This move would take %.1f" % takes
	if absf(delta) >= 0.05:
		cost_line += " (%s%.1f)" % ["+" if delta > 0.0 else "−", absf(delta)]
	if category >= 0 and NenType.distance(nen_type, category) > 0 and affinity > 0.0 and id != &"plain":
		cost_line += "  ·  far from your type ×%.2f" % HatsuDesign.DISTANCE_COST[NenType.distance(nen_type, category)]
	if kind == HatsuParts.KIND_EFFECT:
		var level := HatsuDraft.level_of(move, int(slot.index))
		if level >= 0:
			cost_line += "  ·  %s" % HatsuParts.LEVEL_NAMES[level]
	var problem := HatsuDraft.refusal(move, kind, id, int(slot.index), nen_type)
	if problem.is_empty():
		var clashes := HatsuDraft.new_problems(move, kind, id, int(slot.index))
		if not clashes.is_empty():
			problem = clashes[0]
	if problem.is_empty() and id == _slot_value(slot):
		problem = HatsuDraft.slot_problem(move, kind, int(slot.index), nen_type)
	if problem.is_empty():
		s.draw_string(_ink.italic, Vector2(x, maxf(y + 2, top + 100)), cost_line, HORIZONTAL_ALIGNMENT_LEFT, w, 15, HatsuInk.RUST)
	else:
		s_mark(Vector2(x + 7, maxf(y + 2, top + 100) - 5))
		_ink.wrapped(s, _ink.italic, problem, Vector2(x + 20, maxf(y + 2, top + 100)), w - 20, 15, HatsuInk.VOW_RED, 2, 2)


# Tuning --------------------------------------------------------------------------------

## Rows of the tuning page: Array of {head: bool, index (tunable), y}, and
## the scroll that keeps the cursor in view.
func _tune_layout() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tunables := _tunables()
	var y := 0.0
	var last := &"-"
	for i in tunables.size():
		var t: Dictionary = tunables[i]
		if StringName(t.part_key) != last:
			last = t.part_key
			out.append({"head": true, "index": i, "y": y})
			y += TUNE_HEAD
		out.append({"head": false, "index": i, "y": y})
		y += TUNE_ROW + (20.0 if i == _tune and _zone == Zone.PICK else 0.0)
	var room := DETAIL_BOTTOM - PICK_TOP
	var cursor_y := 0.0
	for r: Dictionary in out:
		if not r.head and int(r.index) == _tune:
			cursor_y = float(r.y)
	var scroll := clampf(cursor_y - room * 0.55, 0.0, maxf(0.0, y - room))
	for r: Dictionary in out:
		r.y = PICK_TOP + float(r.y) - scroll
	return out


func _tune_track(index: int) -> Rect2:
	for r: Dictionary in _tune_layout():
		if not r.head and int(r.index) == index:
			return Rect2(PICK_X + 176, float(r.y) + 14, 250, 12)
	return Rect2()


func _draw_tuning() -> void:
	var s := _sheet
	var tunables := _tunables()
	if tunables.is_empty():
		s.draw_string(_ink.bold, Vector2(PICK_X, PICK_TOP + 20), "TUNING", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HatsuInk.INK)
		_ink.wrapped(s, _ink.italic, "Nothing on this move can be tuned yet. Choose its carrier and effects first.", Vector2(PICK_X, PICK_TOP + 48),
			PICK_W, 16, HatsuInk.INK_SOFT, 3)
		return
	var picking := _zone == Zone.PICK
	for r: Dictionary in _tune_layout():
		var y := float(r.y)
		if y < PICK_TOP - 4 or y > DETAIL_BOTTOM - 20:
			continue
		var t: Dictionary = tunables[int(r.index)]
		if r.head:
			var kind_name := "carrier" if t.kind == HatsuParts.KIND_CARRIER else ("trigger" if t.kind == HatsuParts.KIND_TRIGGER else "effect")
			s.draw_string(_ink.bold, Vector2(PICK_X, y + 21), String(t.part).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HatsuInk.INK)
			s.draw_string(_ink.italic, Vector2(PICK_X + _ink.width(_ink.bold, String(t.part).to_upper(), 14) + 10, y + 21), kind_name,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HatsuInk.INK_FAINT)
			continue
		var i := int(r.index)
		var current := picking and i == _tune
		var row := Rect2(PICK_X - 6, y, PICK_W + 12, TUNE_ROW + (20.0 if current else 0.0))
		if current:
			_ink.wash(s, row, HatsuInk.INK, 0.09, i * 7 + 2)
		var p: Dictionary = t.param
		var value := float(t.value)
		s.draw_string(_ink.serif, Vector2(PICK_X + 8, y + 26), String(p.label), HORIZONTAL_ALIGNMENT_LEFT, 160, 17, HatsuInk.INK)
		var track := Rect2(PICK_X + 176, y + 14, 250, 12)
		s.draw_line(Vector2(track.position.x + track.size.x * float(p.default), track.position.y - 5),
			Vector2(track.position.x + track.size.x * float(p.default), track.end.y + 5), Color(HatsuInk.INK_FAINT, 0.6), 1.0, true)
		_ink.ink_bar(s, track, value, HatsuInk.INK, 0.95, i * 13 + 5)
		var knob := Vector2(track.position.x + track.size.x * value, track.get_center().y)
		s.draw_circle(knob, 10.0 if current else 8.0, HatsuInk.PAPER, true, -1.0, true)
		s.draw_circle(knob, 10.0 if current else 8.0, Color(HatsuInk.INK, 0.9), false, 2.2, true)
		if current:
			s.draw_circle(knob, 3.5, HatsuInk.SEAL_RED, true, -1.0, true)
		s.draw_string(_ink.serif, Vector2(PICK_X + 446, y + 27), "%d%%" % roundi(value * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, HatsuInk.INK)
		var per := float(t.per_point)
		s.draw_string(_ink.italic, Vector2(PICK_X, y + 27), "+%.1f" % (per * value) if per > 0.0 else "free", HORIZONTAL_ALIGNMENT_RIGHT,
			PICK_W - 4, 15, HatsuInk.INK_SOFT)
		if current:
			s.draw_string(_ink.italic, Vector2(PICK_X + 8, y + 50), String(p.description), HORIZONTAL_ALIGNMENT_LEFT, PICK_W - 16, 14, HatsuInk.INK_SOFT)
		_hits.append([row, "tune", i, 0])
		_hits.append([track.grow_individual(12, 12, 12, 12), "tune_track", i, 0])


## For the rows that are not parts (name, order, letting go, continue): the
## whole ability at a glance.
func _draw_overview() -> void:
	var s := _sheet
	var nen_type := _nen().nen_type
	s.draw_string(_ink.bold, Vector2(PICK_X, PICK_TOP + 18), "THE WHOLE ABILITY", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HatsuInk.INK)
	var spans := HatsuDraft.categories(_design)
	var line := "It belongs to %s, the category of its first move" % NenType.CATEGORY_NAMES.get(_design.category, "")
	line += ", and draws on %d categor%s." % [spans.size(), "y" if spans.size() == 1 else "ies"]
	var y := _ink.wrapped(s, _ink.italic, line, Vector2(PICK_X, PICK_TOP + 44), PICK_W, 15, HatsuInk.RUST, 2) + 8
	for i in _design.moves.size():
		var move := _design.moves[i]
		var current := i == _move_i
		s.draw_string(_ink.brush if current else _ink.kanji, Vector2(PICK_X, y + 4), MOVE_NUMERALS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
			HatsuInk.SEAL_RED if current else HatsuInk.INK_SOFT)
		s.draw_string(_ink.bold, Vector2(PICK_X + 32, y + 2), _move_label(move), HORIZONTAL_ALIGNMENT_LEFT, PICK_W - 120, 17, HatsuInk.INK)
		s.draw_string(_ink.italic, Vector2(PICK_X, y + 2), "%.1f" % HatsuParts.move_capacity(move, nen_type), HORIZONTAL_ALIGNMENT_RIGHT, PICK_W, 15,
			HatsuInk.INK_FAINT)
		y = _ink.wrapped(s, _ink.italic, HatsuParts.describe(move), Vector2(PICK_X + 32, y + 26), PICK_W - 32, 15, HatsuInk.INK_SOFT, 3, 3) + 12
	var kind := _slot_kind()
	var help := ""
	match kind:
		&"name": help = "A move's own name is what you reach for in a hurry. Left blank, it goes by its carrier's."
		&"order": help = "The first move is the ability's heart: the whole of it belongs to that move's category."
		&"remove": help = "Letting a move go frees what it took, and the %d it costs to hold several at once." % roundi(HatsuParts.EXTRA_MOVE_COST)
		&"continue": help = "Next: limits and vows. A limitation is power."
	if not help.is_empty():
		_ink.brush_rule(s, Vector2(PICK_X, DETAIL_TOP - 8), PICK_W, 0.3)
		_ink.wrapped(s, _ink.italic, help, Vector2(PICK_X, maxf(y + 10, DETAIL_TOP + 20)), PICK_W, 15, HatsuInk.INK_SOFT, 3)


# --- Step three: limits and vows -----------------------------------------------------------------

func _draw_binds() -> void:
	var s := _sheet
	var catalog := HatsuConditions.catalog()
	var cursor := _bind_cursor
	var x := 44.0
	var w := 560.0
	s.draw_string(_ink.italic, Vector2(x, 140), "A limitation is power. A vow is power with a price. At most %d." % HatsuConditions.MAX_CONDITIONS,
		HORIZONTAL_ALIGNMENT_LEFT, w + 40, 15, HatsuInk.INK_SOFT)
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
		var alpha := 1.0 if taken else 0.66
		var mark: String = KIND_KANJI[entry.kind]
		if taken:
			_ink.stamp(s, Vector2(x, top + 7), 30.0, mark, 0.95, HatsuInk.VOW_RED if vow else HatsuInk.INK_SOFT)
		else:
			s.draw_rect(Rect2(x, top + 7, 30, 30), Color(HatsuInk.VOW_RED if vow else HatsuInk.INK, 0.35), false, 1.2)
			s.draw_string(_ink.kanji, Vector2(x, top + 30), mark, HORIZONTAL_ALIGNMENT_CENTER, 30, 19,
				Color(HatsuInk.VOW_RED if vow else HatsuInk.INK, 0.55))
		var clash := _condition_clash(entry.id, maxi(level, 0))
		s.draw_string(_ink.bold, Vector2(x + 44, top + 20), String(entry.name), HORIZONTAL_ALIGNMENT_LEFT, 340, 16,
			Color(HatsuInk.INK, alpha * (0.6 if not clash.is_empty() and not taken else 1.0)))
		var levels: Array = entry.levels
		var shown_level := level if taken else 0
		var sub: String = levels[shown_level].label
		if not clash.is_empty():
			s.draw_string(_ink.italic, Vector2(x + 44, top + 40), "clashes with a move", HORIZONTAL_ALIGNMENT_LEFT, 330, 14, HatsuInk.VOW_RED)
		elif vow:
			s.draw_string(_ink.italic, Vector2(x + 44, top + 40), "If broken: " + sub.to_lower(), HORIZONTAL_ALIGNMENT_LEFT, 340, 14,
				Color(HatsuInk.VOW_RED, 1.0 if taken else 0.65))
		else:
			s.draw_string(_ink.italic, Vector2(x + 44, top + 40), sub, HORIZONTAL_ALIGNMENT_LEFT, 340, 14, Color(HatsuInk.INK_SOFT, alpha))
		for l in levels.size():
			var pip := Vector2(x + 410 + l * 20, top + 16)
			var filled := taken and l <= level
			var pip_color := HatsuInk.VOW_RED if vow else HatsuInk.INK
			if filled:
				s.draw_circle(pip, 6.0, pip_color, true, -1.0, true)
			else:
				s.draw_arc(pip, 6.0, 0, TAU, 20, Color(pip_color, 0.4), 1.2, true)
			_hits.append([Rect2(pip - Vector2(9, 9), Vector2(18, 18)), "bind_level", i, l])
		var weight: float = levels[shown_level].weight
		s.draw_string(_ink.serif, Vector2(x, top + 21), "+%.2f" % weight, HORIZONTAL_ALIGNMENT_RIGHT, w, 15,
			Color(HatsuInk.VOW_RED if vow else HatsuInk.INK, alpha))
		s.draw_string(_ink.italic, Vector2(x, top + 39), "weight", HORIZONTAL_ALIGNMENT_RIGHT, w, 13, Color(HatsuInk.INK_FAINT, alpha))
		_hits.append([row, "bind", i, 0])
	if _bind_scroll > 0:
		s.draw_string(_ink.serif, Vector2(x, BIND_TOP - 2), "▴", HORIZONTAL_ALIGNMENT_RIGHT, w + 30, 15, HatsuInk.INK_FAINT)
	if last < catalog.size():
		s.draw_string(_ink.serif, Vector2(x, BIND_TOP + BIND_VISIBLE * BIND_ROW + 4), "▾  more", HORIZONTAL_ALIGNMENT_RIGHT, w + 30, 14,
			HatsuInk.INK_FAINT)
	s.draw_string(_ink.italic, Vector2(x, 728), "%d of %d taken   ·   strength from them ×%.2f" % [_design.conditions.size(),
		HatsuConditions.MAX_CONDITIONS, _design.condition_multiplier()], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HatsuInk.RUST)
	_draw_continue(catalog.size(), cursor == catalog.size(), 700, "bind")
	if cursor < catalog.size():
		_draw_bind_detail(catalog[cursor])


func _draw_continue(index: int, selected: bool, y: float, kind: String) -> void:
	var s := _sheet
	var rect := Rect2(SHEET.x - 290, y, 240, 44)
	if selected:
		_ink.wash(s, rect, HatsuInk.INK, 0.12, 17)
	s.draw_string(_ink.bold, Vector2(rect.position.x, rect.position.y + 29), "CONTINUE  ▸", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 16,
		HatsuInk.INK if selected else HatsuInk.INK_SOFT)
	_hits.append([rect, kind, index, 0])


func _draw_bind_detail(entry: Dictionary) -> void:
	var s := _sheet
	var x := 650.0
	var w := SHEET.x - x - 44
	var vow: bool = entry.kind == HatsuConditions.Kind.VOW
	var level := _design.condition_level(entry.id)
	var ink_color := HatsuInk.VOW_RED if vow else HatsuInk.INK
	s.draw_string(_ink.brush, Vector2(x - 2, 200), KIND_KANJI[entry.kind], HORIZONTAL_ALIGNMENT_LEFT, -1, 48, ink_color)
	s.draw_string(_ink.bold, Vector2(x + 62, 172), (HatsuConditions.KIND_NAMES[entry.kind] as String).to_upper(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink_color)
	s.draw_string(_ink.serif, Vector2(x + 62, 200), String(entry.name), HORIZONTAL_ALIGNMENT_LEFT, w - 62, 24, HatsuInk.INK)
	var y := _ink.wrapped(s, _ink.italic, String(entry.description), Vector2(x, 238), w, 16, HatsuInk.INK_SOFT, 4, 5)
	y = _ink.wrapped(s, _ink.italic, KIND_LINES[entry.kind], Vector2(x, y + 6), w, 14, HatsuInk.INK_FAINT, 3)
	var clash := _condition_clash(entry.id, maxi(level, 0))
	if not clash.is_empty():
		y = _ink.wrapped(s, _ink.italic, clash, Vector2(x, y + 8), w, 15, HatsuInk.VOW_RED, 3)
	y += 16
	s.draw_string(_ink.bold, Vector2(x, y), "THE PRICE SWORN" if vow else "SEVERITY", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink_color)
	y += 10
	var levels: Array = entry.levels
	for l in levels.size():
		var chosen := l == level
		var top := y + l * 44
		if chosen:
			_ink.wash(s, Rect2(x - 6, top + 4, w + 12, 38), ink_color, 0.12, l * 3 + 7)
		s.draw_string(_ink.serif, Vector2(x + 8, top + 28), String(levels[l].label), HORIZONTAL_ALIGNMENT_LEFT, w - 80, 16,
			Color(ink_color, 1.0 if chosen else 0.7))
		s.draw_string(_ink.serif, Vector2(x, top + 28), "+%.2f" % float(levels[l].weight), HORIZONTAL_ALIGNMENT_RIGHT, w - 6, 15,
			Color(ink_color, 1.0 if chosen else 0.6))
		_hits.append([Rect2(x - 6, top + 4, w + 12, 38), "bind_level", _bind_cursor, l])
	y += levels.size() * 44 + 18
	if vow:
		_ink.brush_rule(s, Vector2(x, y), w, 0.8, HatsuInk.VOW_RED, 2.5)
		var sworn: String = levels[maxi(level, 0)].label
		s.draw_string(_ink.bold, Vector2(x, y + 28), "IF BROKEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HatsuInk.VOW_RED)
		var after := _ink.wrapped(s, _ink.brush, sworn + ".", Vector2(x, y + 58), w, 20, HatsuInk.VOW_RED, 2)
		if level < 0:
			s.draw_string(_ink.italic, Vector2(x, after + 2), "(not sworn yet: %s to swear it)" % Settings.hint(&"ui_accept", "Enter"),
				HORIZONTAL_ALIGNMENT_LEFT, w, 14, Color(HatsuInk.VOW_RED, 0.75))
			after += 18
		_ink.brush_rule(s, Vector2(x, after + 6), w, 0.8, HatsuInk.VOW_RED, 2.5)
	elif level < 0:
		s.draw_string(_ink.italic, Vector2(x, y + 6), "Not taken.  %s to take it." % Settings.hint(&"ui_accept", "Enter"),
			HORIZONTAL_ALIGNMENT_LEFT, w, 15, HatsuInk.INK_FAINT)


# --- Step four: name ------------------------------------------------------------------------------

func _draw_name() -> void:
	var s := _sheet
	_load_color()
	s.draw_string(_ink.brush, Vector2(0, 162), "名", HORIZONTAL_ALIGNMENT_CENTER, SHEET.x, 40, HatsuInk.INK)
	s.draw_string(_ink.italic, Vector2(0, 186), "Name it. A name is the handle you reach for when there is no time to think.",
		HORIZONTAL_ALIGNMENT_CENTER, SHEET.x, 16, HatsuInk.INK_SOFT)
	var fallback := HatsuDraft.effective_name(HatsuDesign.from_dict(_design.to_dict()) if _design.ability_name.is_empty() else _blank_named())
	_name_edit.placeholder_text = fallback
	var editing := _name_edit.has_focus()
	var line_y := _name_edit.position.y + _name_edit.size.y
	_ink.brush_rule(s, Vector2(130, line_y), SHEET.x - 260, 0.9 if editing else 0.55, HatsuInk.SEAL_RED if editing else HatsuInk.INK, 3.0)
	_hits.append([Rect2(_name_edit.position, _name_edit.size), "name_field", -1, 0])
	var count := "%d / %d" % [_name_edit.text.length(), HatsuDesign.MAX_NAME_LENGTH]
	s.draw_string(_ink.italic, Vector2(130, line_y + 24), count, HORIZONTAL_ALIGNMENT_RIGHT, SHEET.x - 260, 14, HatsuInk.INK_FAINT)
	if _design.ability_name.strip_edges().is_empty():
		s.draw_string(_ink.italic, Vector2(130, line_y + 24), "Left blank, it will simply be called \"%s\"." % fallback,
			HORIZONTAL_ALIGNMENT_LEFT, SHEET.x - 380, 15, HatsuInk.RUST)
	elif preset_used != &"" and _design.ability_name == String(HatsuPresets.entry(preset_used).get("name", "")):
		s.draw_string(_ink.italic, Vector2(130, line_y + 24), "The name it came with. A name of your own holds better.",
			HORIZONTAL_ALIGNMENT_LEFT, SHEET.x - 380, 15, HatsuInk.RUST)
	# The name ideas, as one row (for a controller, and for anyone stuck).
	var ideas := _name_ideas()
	s.draw_string(_ink.bold, Vector2(0, IDEA_Y - 10), "OR TAKE ONE", HORIZONTAL_ALIGNMENT_CENTER, SHEET.x, 14, HatsuInk.INK_SOFT)
	var gap := 12.0
	var ideas_w := ideas.size() * IDEA_SIZE.x + maxf(0.0, ideas.size() - 1) * gap
	for i in ideas.size():
		var rect := Rect2(Vector2((SHEET.x - ideas_w) * 0.5 + i * (IDEA_SIZE.x + gap), IDEA_Y), IDEA_SIZE)
		var on := _name_cursor == NAME_ROW_IDEAS and _name_col == i and not editing
		if on:
			_ink.wash(s, rect, HatsuInk.INK, 0.1, i * 11 + 4)
		var text := String(ideas[i])
		var size := 20
		while size > 15 and _ink.width(_ink.serif, text, size) > rect.size.x - 16:
			size -= 1
		s.draw_string(_ink.serif, Vector2(rect.position.x, rect.position.y + 28), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size,
			HatsuInk.INK if on else HatsuInk.INK_SOFT)
		_hits.append([rect, "idea", i, 0])
	_draw_color_section(editing)
	_draw_continue(0, _name_cursor == NAME_ROW_GO and not editing, NAME_GO_Y, "name_go")


## The colour row: what the ability manifests in. Chips are small inkstone
## windows with a living wisp of the colour in them (HatsuSwatch), so a pale
## smoke colour reads on the washi as it will at night.
func _draw_color_section(editing: bool) -> void:
	var s := _sheet
	var x := 130.0
	s.draw_string(_ink.kanji, Vector2(x, COLOR_HEAD_Y + 10), "色", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, HatsuInk.INK)
	s.draw_string(_ink.bold, Vector2(x + 44, COLOR_HEAD_Y - 6), "ITS COLOUR", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HatsuInk.INK)
	s.draw_string(_ink.italic, Vector2(x + 44, COLOR_HEAD_Y + 14),
		"Your aura stays white. What the ability makes takes this colour.",
		HORIZONTAL_ALIGNMENT_LEFT, SHEET.x - x - 44 - 150, 15, HatsuInk.INK_SOFT)
	# The first move's property, alive in the chosen colour.
	var property := HatsuParts.property_of(_design.moves[0]) if _design.is_composed() else &"plain"
	HatsuSwatch.draw(s, Vector2(SHEET.x - 150, COLOR_HEAD_Y + 2), 30.0, property, _time, 0.0, _shown_color)
	var chips := HatsuTint.PALETTE.size() + 1
	var x0 := (SHEET.x - chips * CHIP_STEP) * 0.5 + CHIP_STEP * 0.5
	var chosen := _chip_of_choice()
	var row_on := _name_cursor == NAME_ROW_CHIPS and not editing
	for i in chips:
		var centre := Vector2(x0 + i * CHIP_STEP, CHIP_Y)
		var focused := row_on and _name_col == i
		var r := CHIP_R * (1.0 + (0.1 * HatsuInk.ease_out(_cursor_time * 6.0) if focused else 0.0))
		var color := HatsuTint.default_for_design(_design) if i == 0 else HatsuTint.luminous(HatsuTint.PALETTE[i - 1].color)
		HatsuSwatch.draw(s, centre, r, &"plain", _time * 0.8, i * 0.9, color)
		if i == 0:
			# Auto: marked with 自 ("of itself"), faint over the smoke.
			s.draw_string(_ink.kanji, centre + Vector2(-r, 7), "自", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 18, Color(HatsuInk.PAPER, 0.75))
		if i == chosen:
			_ink.enso(s, centre, r + 6.0, 1.0, Color(HatsuInk.SEAL_RED, 0.9), 3.0, i * 0.37)
		elif focused:
			s.draw_arc(centre, r + 6.0, 0.0, TAU, 40, Color(HatsuInk.INK, 0.55), 1.6, true)
		_hits.append([Rect2(centre - Vector2.ONE * (CHIP_STEP * 0.5), Vector2.ONE * CHIP_STEP), "chip", i, 0])
	# The name of the chip in hand (focused, else chosen) and what Auto means.
	var shown := _name_col if row_on else chosen
	var label := ""
	if shown == 0 or (shown < 0 and _color_index == HatsuDraft.COLOR_AUTO):
		label = "Auto  ·  from what its aura is like"
		if _design.is_composed():
			var p := HatsuParts.property_of(_design.moves[0])
			for m in _design.moves:
				if HatsuParts.property_of(m) != &"plain":
					p = HatsuParts.property_of(m)
					break
			label += ": %s, %s" % [HatsuParts.part_name(HatsuParts.KIND_PROPERTY, p).to_lower(),
				(NenType.CATEGORY_NAMES.get(_design.category, "") as String)]
	elif shown > 0:
		label = HatsuDraft.color_name(shown - 1)
	else:
		label = HatsuDraft.color_name(_color_index)
	if _color_index != HatsuDraft.COLOR_AUTO or absf(_color_hue) > 0.0005 or absf(_color_bright) > 0.0005:
		if shown == chosen or shown < 0:
			if absf(_color_hue) > 0.0005 or absf(_color_bright) > 0.0005:
				label += "  ·  fine-tuned"
	s.draw_string(_ink.serif, Vector2(0, CHIP_Y + CHIP_R + 30), label, HORIZONTAL_ALIGNMENT_CENTER, SHEET.x, 17,
		HatsuInk.INK if row_on else HatsuInk.INK_SOFT)
	_draw_color_track(NAME_ROW_HUE, HUE_Y, "HUE", (_color_hue / HatsuDraft.HUE_RANGE) * 0.5 + 0.5,
		"%+d°" % roundi(_color_hue * 360.0), editing)
	_draw_color_track(NAME_ROW_BRIGHT, BRIGHT_Y, "BRIGHTNESS", _color_bright * 0.5 + 0.5,
		"%+d" % roundi(_color_bright * 10.0), editing)


## One fine-tune slider (centre = untouched): label, track, value.
func _draw_color_track(row: int, y: float, label: String, value: float, text: String, editing: bool) -> void:
	var s := _sheet
	var on := _name_cursor == row and not editing
	var rect := Rect2(130, y, SHEET.x - 260, COLOR_ROW_H)
	if on:
		_ink.wash(s, rect, HatsuInk.INK, 0.08, row * 7 + 3)
	s.draw_string(_ink.bold, Vector2(rect.position.x + 14, y + 23), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
		HatsuInk.INK if on else HatsuInk.INK_SOFT)
	var track := _color_track(row)
	var mid := track.position.x + track.size.x * 0.5
	# A strip of what the slider passes through, under the ink line.
	var steps := 24
	for k in steps:
		var u0 := float(k) / steps
		var u := (k + 0.5) / steps
		var c := _color_preview_at(row, u)
		s.draw_rect(Rect2(track.position.x + track.size.x * u0, track.get_center().y - 4, track.size.x / steps + 0.5, 8), c, true)
	s.draw_rect(Rect2(track.position.x, track.get_center().y - 4, track.size.x, 8), Color(HatsuInk.INK, 0.35), false, 1.0, true)
	s.draw_line(Vector2(mid, track.get_center().y - 8), Vector2(mid, track.get_center().y + 8), Color(HatsuInk.INK, 0.35), 1.0, true)
	var knob := Vector2(track.position.x + track.size.x * clampf(value, 0.0, 1.0), track.get_center().y)
	s.draw_circle(knob, 8.0 if on else 7.0, _shown_color, true, -1.0, true)
	s.draw_arc(knob, 8.0 if on else 7.0, 0.0, TAU, 24, HatsuInk.SEAL_RED if on else HatsuInk.INK, 2.0, true)
	s.draw_string(_ink.serif, Vector2(track.end.x + 16, y + 23), text, HORIZONTAL_ALIGNMENT_LEFT, 90, 15,
		HatsuInk.INK if on else HatsuInk.INK_SOFT)
	_hits.append([rect, "color_track", row, 0])


func _color_track(row: int) -> Rect2:
	var y := HUE_Y if row == NAME_ROW_HUE else BRIGHT_Y
	return Rect2(COLOR_TRACK_X, y + 6, COLOR_TRACK_W, COLOR_ROW_H - 12)


## The colour the slider of `row` would give at `u` (0..1 along it).
func _color_preview_at(row: int, u: float) -> Color:
	var base := HatsuDraft.color_base(_design, _color_index, _color_own)
	if row == NAME_ROW_HUE:
		return HatsuTint.tune(base, (u * 2.0 - 1.0) * HatsuDraft.HUE_RANGE, _color_bright)
	return HatsuTint.tune(base, _color_hue, u * 2.0 - 1.0)


## The design as it would be named if the name were left blank.
func _blank_named() -> HatsuDesign:
	var probe := HatsuDesign.from_dict(_design.to_dict())
	probe.ability_name = ""
	return probe


# --- Step five: seal (and review) -----------------------------------------------------------------

func _draw_seal() -> void:
	var s := _sheet
	var nen := _nen()
	var x := 44.0
	var w := 540.0
	var category := _design.category
	var head := (NenType.CATEGORY_NAMES[category] as String).to_upper()
	if _design.is_composed():
		var spans := HatsuDraft.categories(_design).size()
		head += "  ·  %d MOVE%s  ·  DRAWS ON %d CATEGOR%s" % [_design.moves.size(), "" if _design.moves.size() == 1 else "S", spans, "Y" if spans == 1 else "IES"]
	else:
		head += "  ·  " + HatsuForms.form_name(_design.form).to_upper()
	s.draw_string(_ink.kanji, Vector2(x, 168), NenType.KANJI[category], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, HatsuInk.INK_SOFT)
	s.draw_string(_ink.bold, Vector2(x + 96, 166), head, HORIZONTAL_ALIGNMENT_LEFT, w - 96, 14, HatsuInk.INK_SOFT)
	var title := _effective_name()
	var title_size := 46
	while title_size > 24 and _ink.width(_ink.brush, title, title_size) > w:
		title_size -= 2
	s.draw_string(_ink.brush, Vector2(x - 2, 226), title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size,
		HatsuInk.INK if not _design.ability_name.strip_edges().is_empty() else Color(HatsuInk.INK, 0.55))
	_ink.brush_rule(s, Vector2(x, 244), w, 0.5)
	var y := 274.0
	if _design.is_composed():
		for i in _design.moves.size():
			var move := _design.moves[i]
			s.draw_string(_ink.brush, Vector2(x, y), MOVE_NUMERALS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, HatsuInk.SEAL_RED)
			s.draw_string(_ink.bold, Vector2(x + 32, y - 1), HatsuParts.move_name(move), HORIZONTAL_ALIGNMENT_LEFT, w - 32, 17, HatsuInk.INK)
			y = _ink.wrapped(s, _ink.italic, HatsuParts.describe(move), Vector2(x + 32, y + 22), w - 32, 15, HatsuInk.INK_SOFT, 3, 3) + 10
	else:
		y = _ink.wrapped(s, _ink.italic, HatsuForms.form_description(_design.form), Vector2(x, y), w, 15, HatsuInk.INK_SOFT, 3)
		y += 10
		var params := HatsuForms.params(_design.form)
		for i in params.size():
			var p: Dictionary = params[i]
			var col := i % 2
			var at := Vector2(x + col * (w * 0.5 + 10), y + (i / 2) * 42)
			s.draw_string(_ink.serif, at + Vector2(0, 14), String(p.label), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HatsuInk.INK)
			s.draw_string(_ink.serif, at + Vector2(0, 14), "%d%%" % roundi(_design.param(p.id) * 100.0), HORIZONTAL_ALIGNMENT_RIGHT,
				w * 0.5 - 20, 14, HatsuInk.INK_SOFT)
			_ink.ink_bar(s, Rect2(at + Vector2(0, 22), Vector2(w * 0.5 - 20, 6)), _design.param(p.id), HatsuInk.INK, 0.85, i * 3 + 1)
		y += ceili(params.size() / 2.0) * 42 + 16
	y += 6
	s.draw_string(_ink.bold, Vector2(x, y), "BOUND BY", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HatsuInk.INK)
	y += 12
	if _design.conditions.is_empty():
		s.draw_string(_ink.italic, Vector2(x, y + 20), "Nothing. Honest, and weaker for it.", HORIZONTAL_ALIGNMENT_LEFT, w, 15, HatsuInk.INK_SOFT)
	for c: Dictionary in _design.conditions:
		var vow := HatsuConditions.is_vow(c.id)
		var level := HatsuConditions.level(c.id, int(c.level))
		_ink.stamp(s, Vector2(x, y + 4), 26.0, KIND_KANJI[HatsuConditions.kind(c.id)], 0.95, HatsuInk.VOW_RED if vow else HatsuInk.INK_SOFT)
		s.draw_string(_ink.bold, Vector2(x + 38, y + 22), HatsuConditions.condition_name(c.id), HORIZONTAL_ALIGNMENT_LEFT, 190, 15, HatsuInk.INK)
		var detail: String = ("if broken: " + String(level.label).to_lower()) if vow else String(level.label)
		s.draw_string(_ink.italic, Vector2(x + 236, y + 22), detail, HORIZONTAL_ALIGNMENT_LEFT, w - 236, 14,
			HatsuInk.VOW_RED if vow else HatsuInk.INK_SOFT)
		y += 34
	_draw_seal_widget(nen)


func _draw_seal_widget(_nen_controller: NenController) -> void:
	var s := _sheet
	var centre := Vector2(812, 410)
	var radius := 112.0
	var w := 380.0
	if mode == Mode.REVIEW:
		_ink.stamp(s, centre - Vector2.ONE * 70, 140.0, "封", 0.95)
		var when := Time.get_datetime_string_from_unix_time(_design.sealed_at).left(10)
		s.draw_string(_ink.italic, Vector2(centre.x - w * 0.5, centre.y + 110), "Sealed on %s." % when, HORIZONTAL_ALIGNMENT_CENTER, w, 16,
			HatsuInk.INK_SOFT)
		var note := "Only Oboro can help you rewrite it, and forgetting it costs memory." if story else \
			"%s  rewrite it (free training: no cost)" % Settings.hint(&"ui_accept", "Enter")
		_ink.wrapped(s, _ink.italic, note, Vector2(centre.x - w * 0.5, centre.y + 140), w, 15, HatsuInk.RUST, 3)
		if not story:
			_hits.append([Rect2(centre.x - w * 0.5, centre.y + 120, w, 40), "rewrite", 0, 0])
		if not _design.broken.is_empty():
			s.draw_string(_ink.bold, Vector2(centre.x - w * 0.5, centre.y + 200), "A VOW WAS BROKEN", HORIZONTAL_ALIGNMENT_CENTER, w, 15,
				HatsuInk.VOW_RED)
		return
	var problems := _problems()
	var can_seal := problems.is_empty()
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
			HORIZONTAL_ALIGNMENT_CENTER, w, 15, HatsuInk.INK)
		var line := "Once sealed, it is part of you."
		if story:
			line += " Changing it later means forgetting it, and forgetting leaves a scar."
		else:
			line += " Not sure? %s tries it on the dummies first." % Settings.hint(&"ten_toggle", "T")
		_ink.wrapped(s, _ink.italic, line, Vector2(centre.x - w * 0.5, y + 26), w, 15, HatsuInk.INK_SOFT, 3)
	else:
		s.draw_string(_ink.bold, Vector2(centre.x - w * 0.5, y), "NOT YET", HORIZONTAL_ALIGNMENT_CENTER, w, 15, HatsuInk.VOW_RED)
		y += 10
		for problem in problems.slice(0, 4):
			y = _ink.wrapped(s, _ink.italic, problem, Vector2(centre.x - w * 0.5, y + 18), w, 15, HatsuInk.VOW_RED, 2) - 2
