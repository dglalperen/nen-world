class_name TrainingHud
extends CanvasLayer
## The panel shown while training at a spot: the spot's character and name,
## what to do, its gauge (drawn by the spot), how the practice is going and
## what it has grown this session. Top centre, fading in and out.

const SIZE := Vector2(520, 168)

static var _instance: TrainingHud

var spot: TrainingSpot
var _panel: Control
var _alpha := 0.0
var _font: Font
var _kanji_font: Font


static func show_for(s: TrainingSpot) -> void:
	if _instance == null or not is_instance_valid(_instance):
		_instance = TrainingHud.new()
		_instance.name = "TrainingHud"
		var scene := s.get_tree().current_scene
		(scene if scene else s.get_tree().root).add_child(_instance)
	_instance.spot = s


static func hide_for(s: TrainingSpot) -> void:
	if _instance and is_instance_valid(_instance) and _instance.spot == s:
		_instance.spot = null


static func current() -> TrainingHud:
	return _instance if _instance and is_instance_valid(_instance) else null


func _ready() -> void:
	layer = 4
	_font = ThemeDB.fallback_font
	_kanji_font = UiStyle.kanji_font()
	_panel = Control.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.size = SIZE
	_panel.draw.connect(_draw_panel)
	add_child(_panel)


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


func _process(delta: float) -> void:
	var want := 1.0 if spot and is_instance_valid(spot) and spot.in_session else 0.0
	_alpha = move_toward(_alpha, want, delta / UiStyle.FADE_TIME)
	var view := get_viewport().get_visible_rect().size
	_panel.position = Vector2((view.x - SIZE.x) * 0.5, 92.0)
	_panel.modulate.a = UiStyle.smooth(_alpha)
	_panel.visible = _alpha > 0.001
	if _panel.visible:
		_panel.queue_redraw()


var _last_spot: TrainingSpot


func _draw_panel() -> void:
	if spot and is_instance_valid(spot):
		_last_spot = spot
	var s := _last_spot
	if s == null or not is_instance_valid(s):
		return
	var rect := Rect2(Vector2.ZERO, SIZE)
	_panel.draw_style_box(UiStyle.panel(), rect)
	# Character and name.
	_panel.draw_string(_kanji_font, Vector2(18, 52), s.kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, 38, UiStyle.COLOR_AURA)
	_panel.draw_string(_font, Vector2(72, 30), s.title, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_TITLE, UiStyle.COLOR_TEXT)
	var line := UiStyle.fit(_font, s.instruction, UiStyle.SIZE_SMALL, SIZE.x - 90)
	_panel.draw_string(_font, Vector2(72, 50), line, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, UiStyle.COLOR_DIM)
	# The spot's own gauge.
	s.draw_gauge(_panel, Rect2(18, 66, SIZE.x - 36, 62), _font)
	# Focus and what grew.
	var y := SIZE.y - 14.0
	var focus_text := "focus %d%%" % roundi(s.focus * 100.0)
	_panel.draw_string(_font, Vector2(18, y), focus_text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, UiStyle.COLOR_GOOD if s.focus > 0.6 else UiStyle.COLOR_DIM)
	var grew := ""
	if s.sandbox:
		grew = "free training: nothing is recorded"
	else:
		var parts: PackedStringArray = []
		for q: int in s.gained:
			if s.gained[q] > 0.005:
				parts.append("%s %s +%.2f" % [NenProgress.QUALITY_KANJI[q], NenProgress.QUALITY_NAMES[q], s.gained[q]])
		var fatigue: float = s.player.nen.progress.fatigue if s.in_session else 0.0
		parts.append("fatigue %d%%" % roundi(fatigue * 100.0))
		grew = "  ·  ".join(parts)
	_panel.draw_string(_font, Vector2(130, y), grew, HORIZONTAL_ALIGNMENT_LEFT, SIZE.x - 148, UiStyle.SIZE_SMALL, UiStyle.COLOR_DIM)
	var leave := "%s / move  stand up" % Settings.hint(&"interact") if s.interact_ends else "move  stand up"
	_panel.draw_string(_font, Vector2(SIZE.x - 18 - _font.get_string_size(leave, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL).x, 30), leave, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, UiStyle.COLOR_FAINT)
