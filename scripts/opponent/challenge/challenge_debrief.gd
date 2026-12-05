class_name ChallengeDebrief
extends CanvasLayer
## The card after a challenge bout, on a washi sheet in sumi ink (HatsuInk),
## the way Oboro's graduation advice follows a lost bout: what happened (the
## bout's numbers), what beat you and what to practise (ChallengeLessons:
## the two or three heaviest lessons, from what actually happened), one thing
## you did well, and the record for that opponent and level.
##
## The game pauses under it. Enter / interact / Esc (pad A / B) or a click
## closes it; it fades in and out (UiStyle.FADE_TIME) and scales like the
## HUD (Settings.hud_scale), shrunk to fit the window.

signal closed

const BASE := Vector2(680, 520)
const MARGIN := 24.0
const LEFT_W := 250.0

var ink := HatsuInk.new()
var stats: ChallengeStats
var lessons: Array[Dictionary] = []
var praise := ""
var record := {}

var _sheet: Control
var _open := false
var _alpha := 0.0
var _age := 0.0
var _resume_capture := false
var _last_view := Vector2.ZERO
var _last_scale := -1.0


func _ready() -> void:
	layer = 63
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sheet = Control.new()
	_sheet.name = "DebriefSheet"
	_sheet.size = BASE
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.draw.connect(_draw_sheet)
	_sheet.gui_input.connect(_on_sheet_input)
	add_child(_sheet)
	visible = false


func is_open() -> bool:
	return _open


## Shows the card for `s` (the record `rec` from ChallengeRecords.entry).
func open(s: ChallengeStats, rec: Dictionary) -> void:
	stats = s
	record = rec
	lessons = ChallengeLessons.pick(s)
	praise = ChallengeLessons.praise(s)
	_open = true
	_age = 0.0
	_resume_capture = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	visible = true
	_last_scale = -1.0
	UiSounds.open()


func close() -> void:
	if not _open:
		return
	_open = false
	get_tree().paused = false
	if _resume_capture:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	UiSounds.close()
	closed.emit()


func _input(event: InputEvent) -> void:
	if not _open or event is InputEventMouse:
		return
	get_viewport().set_input_as_handled()
	# A short beat before it can be closed, so a blow still held doesn't skip it.
	if _age < 0.5 or not event.is_pressed() or event.is_echo():
		return
	for action: StringName in [&"ui_accept", &"ui_cancel", &"interact"]:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			close()
			return


func _on_sheet_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if _open and click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and _age > 0.5:
		_sheet.accept_event()
		close()


func _process(delta: float) -> void:
	_age += delta
	_alpha = move_toward(_alpha, 1.0 if _open else 0.0, delta / UiStyle.FADE_TIME)
	if not _open and _alpha <= 0.0:
		visible = false
		return
	var view := _sheet.get_viewport_rect().size
	if view != _last_view or not is_equal_approx(Settings.hud_scale, _last_scale):
		_last_view = view
		_last_scale = Settings.hud_scale
		var s := minf(Settings.hud_scale, minf((view.x - 2.0 * MARGIN) / BASE.x, (view.y - 2.0 * MARGIN) / BASE.y))
		_sheet.scale = Vector2.ONE * maxf(s, 0.5)
	var rise := (1.0 - UiStyle.smooth(_alpha)) * 12.0
	_sheet.position = (view - BASE * _sheet.scale) * 0.5 + Vector2(0, rise)
	_sheet.modulate.a = UiStyle.smooth(_alpha)
	_sheet.queue_redraw()


# --- Drawing ---------------------------------------------------------------------------

func _draw_sheet() -> void:
	if stats == null:
		return
	var c := _sheet
	var box := StyleBoxFlat.new()
	box.bg_color = Color(HatsuInk.PAPER, 0.97)
	box.set_corner_radius_all(6)
	box.border_color = Color(HatsuInk.INK, 0.35)
	box.set_border_width_all(1)
	box.shadow_color = Color(0, 0, 0, 0.38)
	box.shadow_size = 12
	box.shadow_offset = Vector2(0, 5)
	c.draw_style_box(box, Rect2(Vector2.ZERO, BASE))
	# Head: the seal, the result, who and at what level.
	var won := stats.won
	ink.stamp(c, Vector2(16, 16), 38.0, "勝" if won else "負", 0.95, HatsuInk.SEAL_RED if won else HatsuInk.INK)
	ink.spaced(c, ink.bold, "AFTER THE BOUT", Vector2(64, 27), 12, 3.0, HatsuInk.RUST)
	var title := ("You beat %s" if won else "%s beat you") % stats.opponent_name
	c.draw_string(ink.brush, Vector2(64, 54), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, HatsuInk.INK)
	var sub := "%s  ·  %s" % [OpponentTier.NAMES[clampi(stats.level, 0, 3)], ChallengeRecords.clock(stats.seconds)]
	var mods: Array[String] = []
	if stats.knowledge != ChallengeBout.Knowledge.AS_KNOWN:
		mods.append("their Hatsu " + ChallengeBout.KNOWLEDGE_NAMES[stats.knowledge])
	if stats.aura_halved:
		mods.append("your aura halved")
	if not mods.is_empty():
		sub += "  ·  " + ", ".join(mods)
	c.draw_string(ink.italic, Vector2(BASE.x - 330, 28), UiStyle.fit(ink.italic, sub, 13, 314), HORIZONTAL_ALIGNMENT_RIGHT, 314, 13,
		HatsuInk.INK_SOFT)
	ink.brush_rule(c, Vector2(16, 68), BASE.x - 32, 0.35)
	# Left: what happened.
	ink.spaced(c, ink.bold, "WHAT HAPPENED", Vector2(18, 92), 11, 2.0, HatsuInk.INK_FAINT)
	var y := 114.0
	for line: Array in stats.lines():
		c.draw_string(ink.bold, Vector2(18, y), String(line[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HatsuInk.INK)
		y += 16.0
		c.draw_string(ink.serif, Vector2(26, y), UiStyle.fit(ink.serif, String(line[1]), 13, LEFT_W - 16), HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			HatsuInk.INK_SOFT)
		y += 20.0
	c.draw_line(Vector2(LEFT_W + 16, 84), Vector2(LEFT_W + 16, BASE.y - 92), Color(HatsuInk.INK, 0.15), 1.0, true)
	# Right: what beat you, and what to practise.
	var x := LEFT_W + 32.0
	var w := BASE.x - x - 18.0
	ink.spaced(c, ink.bold, "WHAT TO PRACTISE" if won else "WHAT BEAT YOU", Vector2(x, 92), 11, 2.0, HatsuInk.INK_FAINT)
	y = 116.0
	for i in lessons.size():
		var lesson: Dictionary = lessons[i]
		c.draw_circle(Vector2(x + 5, y - 5), 3.5, HatsuInk.SEAL_RED)
		c.draw_string(ink.bold, Vector2(x + 16, y), String(lesson.title), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HatsuInk.INK)
		y += 20.0
		for row in ink.wrap_lines(ink.serif, String(lesson.text), w - 16, 13):
			c.draw_string(ink.serif, Vector2(x + 16, y), row, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HatsuInk.INK_SOFT)
			y += 18.0
		y += 12.0
	# Foot: what you did well, the record, how to close.
	ink.brush_rule(c, Vector2(16, BASE.y - 84), BASE.x - 32, 0.25)
	ink.spaced(c, ink.bold, "DONE WELL", Vector2(18, BASE.y - 60), 11, 2.0, HatsuInk.INK_FAINT)
	c.draw_string(ink.italic, Vector2(110, BASE.y - 60), UiStyle.fit(ink.italic, praise, 14, BASE.x - 128), HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
		HatsuInk.INK)
	var rec_line := "Record at %s: %s" % [OpponentTier.NAMES[clampi(stats.level, 0, 3)], ChallengeRecords.summary(record)]
	c.draw_string(ink.serif, Vector2(18, BASE.y - 34), UiStyle.fit(ink.serif, rec_line, 13, BASE.x - 220), HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
		HatsuInk.INK_SOFT)
	var key := "%s / %s  close" % [Settings.hint(&"interact"), "Enter"]
	c.draw_string(ink.italic, Vector2(BASE.x - 200, BASE.y - 34), key, HORIZONTAL_ALIGNMENT_RIGHT, 182, 12, HatsuInk.INK_FAINT)
