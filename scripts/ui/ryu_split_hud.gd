class_name RyuSplitHud
extends Control
## The Ryu split readout (AuraFlow.bias): a small glass chip above the body
## figure of TechniqueHud, on the row of its held-technique strip.
##
## - A body glyph: head, torso, arms and legs lit by their aura density, so
##   offence shows bright fists and legs around a dim core and defence a
##   bright core with thin limbs.
## - The split as offence / defence numbers on the 10% grid (攻 70 / 30 守),
##   the leading side bright, and under them a fine balance line filling from
##   the centre toward the side the aura leans to. While the aura is still
##   flowing to a new split, a small tick marks where it is going.
## - It fades in when the split is moved or held off even, faintly while the
##   guard is up (the wheel / d-pad moves it then), and fades out when the
##   split is even and nothing is happening.
## - The first time the split moves in a session, Oboro's one-line remark
##   floats above it for a few seconds (MentorBarks.SPLIT_REMARK).
##
## Created by TechniqueHud in its _ready; sizes are HUD px (the panel row is
## scaled by Settings, the root by content_scale_factor for Retina).

const SIZE := Vector2(114, 30)
## Seconds the readout stays up after a change at even split.
const LINGER := 2.6
const REMARK_TIME := 6.5

const FIGURE_X := 13.0
const FIGURE_TOP := 3.0

## Only one remark per session, whichever HUD shows it.
static var _remarked := false

var _nen: NenController
var _player: Player
var _time := 0.0
var _shown := 0.0
var _flash := 0.0
var _since_change := 99.0
var _remark := 0.0
var _bias_shown := 0.0
var _density := {}
## Something was drawn last frame (one more redraw clears it).
var _drawn := false


func _ready() -> void:
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for region: int in AuraFlow.BASE_SHARE:
		_density[region] = 1.0


func _process(delta: float) -> void:
	if _nen == null:
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player == null or _player.nen == null or _player.nen.flow == null:
			return
		_nen = _player.nen
		_nen.ryu_bias_changed.connect(_on_changed)
	_time += delta
	var flow := _nen.flow
	_since_change += delta
	var ease_k := 1.0 - exp(-10.0 * delta)
	for region: int in _density:
		_density[region] = lerpf(_density[region], flow.density(region), ease_k)
	_bias_shown = lerpf(_bias_shown, flow.bias, 1.0 - exp(-14.0 * delta))
	var leaning := absf(flow.target_bias) > 0.01 or absf(flow.bias) > 0.01
	var guard := _nen.knows(NenProgress.Technique.RYU) and Input.is_action_pressed(&"guard") \
		and _nen.techniques_available
	var want := 0.0
	if leaning or _since_change < LINGER:
		want = 1.0
	elif guard:
		want = 0.5
	_shown = lerpf(_shown, want, 1.0 - exp(-(10.0 if want > _shown else 3.5) * delta))
	if _shown < 0.002 and want == 0.0:
		_shown = 0.0
	_flash = maxf(0.0, _flash - delta * 2.4)
	_remark = maxf(0.0, _remark - delta)
	if _shown > 0.0 or _remark > 0.0 or _drawn:
		queue_redraw()
	_drawn = _shown > 0.0 or _remark > 0.0


func _on_changed(_value: float) -> void:
	_flash = 1.0
	_since_change = 0.0
	if not _remarked:
		_remarked = true
		_remark = REMARK_TIME


## Shows Oboro's remark now (suites; the real path is the first change).
func show_remark() -> void:
	_remarked = true
	_remark = REMARK_TIME


func _draw() -> void:
	if _nen == null:
		return
	_draw_remark()
	var a := UiStyle.smooth(_shown)
	if a < 0.005:
		return
	var flow := _nen.flow
	var box := UiStyle.panel(Color(UiStyle.COLOR_PANEL, UiStyle.COLOR_PANEL.a * a), 6,
		Color(UiStyle.COLOR_AURA.lerp(Color.WHITE, _flash), (0.12 + 0.45 * _flash) * a))
	box.bg_color = box.bg_color.blend(Color(UiStyle.COLOR_AURA, 0.1 * _flash * a))
	draw_style_box(box, Rect2(Vector2.ZERO, SIZE))
	_draw_glyph(a)

	var split := AuraFlow.split_percent(flow.target_bias)
	var font := get_theme_default_font()
	var kanji := UiStyle.kanji_font()
	var baseline := 18.0
	var x := 26.0
	var offence_lead := split.x > 50
	var defence_lead := split.y > 50
	draw_string(kanji, Vector2(x, baseline), "攻", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL,
		Color(UiStyle.COLOR_AURA if offence_lead else UiStyle.COLOR_DIM, (0.95 if offence_lead else 0.6) * a))
	x += 14.0
	var value_w := 19.0
	draw_string(font, Vector2(x, baseline), "%d" % split.x, HORIZONTAL_ALIGNMENT_RIGHT, value_w, UiStyle.SIZE_VALUE,
		Color(Color.WHITE if offence_lead else UiStyle.COLOR_DIM, (1.0 if offence_lead else 0.75) * a))
	x += value_w + 1.0
	draw_string(font, Vector2(x, baseline - 1.0), "/", HORIZONTAL_ALIGNMENT_CENTER, 8.0, UiStyle.SIZE_SMALL,
		Color(UiStyle.COLOR_FAINT, UiStyle.COLOR_FAINT.a * a))
	x += 9.0
	draw_string(font, Vector2(x, baseline), "%d" % split.y, HORIZONTAL_ALIGNMENT_LEFT, value_w, UiStyle.SIZE_VALUE,
		Color(Color.WHITE if defence_lead else UiStyle.COLOR_DIM, (1.0 if defence_lead else 0.75) * a))
	x += value_w + 2.0
	draw_string(kanji, Vector2(x, baseline), "守", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL,
		Color(UiStyle.COLOR_AURA if defence_lead else UiStyle.COLOR_DIM, (0.95 if defence_lead else 0.6) * a))

	# Balance line: centre tick, fill toward the side the aura leans to
	# (offence left, under its number), the target as a small tick.
	var left := 30.0
	var right := SIZE.x - 9.0
	var centre := (left + right) * 0.5
	var half := (right - left) * 0.5
	var y := 24.5
	draw_line(Vector2(left, y), Vector2(right, y), Color(UiStyle.COLOR_TRACK, UiStyle.COLOR_TRACK.a * 1.6 * a), 1.0)
	draw_line(Vector2(centre, y - 2.0), Vector2(centre, y + 2.0), Color(UiStyle.COLOR_DIM, 0.5 * a), 1.0)
	var now := centre - _bias_shown * half
	if absf(now - centre) > 0.3:
		draw_line(Vector2(centre, y), Vector2(now, y), Color(UiStyle.COLOR_AURA, 0.9 * a), 2.0, true)
		draw_circle(Vector2(now, y), 1.8, Color(Color.WHITE, 0.95 * a), true, -1.0, true)
	var goal := centre - flow.target_bias * half
	if absf(goal - now) > 1.0:
		draw_line(Vector2(goal, y - 2.5), Vector2(goal, y + 2.5), Color(Color.WHITE, 0.7 * a), 1.0, true)


## A small figure lit by where the aura sits (density per region).
func _draw_glyph(a: float) -> void:
	var o := Vector2(FIGURE_X, FIGURE_TOP)
	var R := AuraFlow.Region
	var lit := func(region: int) -> Color:
		var d: float = _density[region]
		var b := 1.0 - exp(-1.2 * maxf(d, 0.0))
		return Color(UiStyle.COLOR_AURA.lerp(Color.WHITE, clampf(d - 1.0, 0.0, 1.0)), (0.12 + 0.95 * b * b) * a)
	var width := func(region: int, base: float) -> float:
		return base * lerpf(0.6, 1.25, clampf((_density[region] - 0.5) / 1.0, 0.0, 1.0))
	# Legs, torso, arms, head (arms over the torso).
	for side: float in [-1.0, 1.0]:
		var leg: int = R.LEFT_LEG if side < 0.0 else R.RIGHT_LEG
		draw_line(o + Vector2(2.2 * side, 14.5), o + Vector2(3.6 * side, 23.5), lit.call(leg), width.call(leg, 2.4), true)
	var torso := Rect2(o + Vector2(-3.6, 6.8), Vector2(7.2, 8.4))
	var tw: float = width.call(R.TORSO, 1.0)
	torso = torso.grow_individual(tw - 1.0, 0.0, tw - 1.0, 0.0)
	var torso_box := StyleBoxFlat.new()
	torso_box.bg_color = lit.call(R.TORSO)
	torso_box.set_corner_radius_all(2)
	draw_style_box(torso_box, torso)
	for side: float in [-1.0, 1.0]:
		var arm: int = R.LEFT_ARM if side < 0.0 else R.RIGHT_ARM
		var shoulder := o + Vector2(4.4 * side, 7.6)
		var fist := o + Vector2(7.0 * side, 15.0)
		draw_line(shoulder, fist, lit.call(arm), width.call(arm, 1.8), true)
		draw_circle(fist, width.call(arm, 1.35), lit.call(arm), true, -1.0, true)
	draw_circle(o + Vector2(0, 3.2), width.call(R.HEAD, 2.6), lit.call(R.HEAD), true, -1.0, true)


func _draw_remark() -> void:
	if _remark <= 0.0:
		return
	var a := UiStyle.smooth(minf(_remark / UiStyle.FADE_TIME / 2.0, (REMARK_TIME - _remark) / UiStyle.FADE_TIME))
	if a < 0.01:
		return
	var font := get_theme_default_font()
	var text: String = MentorBarks.SPLIT_REMARK
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL).x
	var name_w := font.get_string_size("OBORO", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL).x + 9.0
	var rect := Rect2(Vector2(0, -26), Vector2(w + name_w + 20.0, 21))
	draw_style_box(UiStyle.panel(Color(UiStyle.COLOR_PANEL, UiStyle.COLOR_PANEL.a * a), 6, Color(UiStyle.COLOR_BORDER, UiStyle.COLOR_BORDER.a * a)), rect)
	draw_string(font, Vector2(10, -11), "OBORO", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, Color(UiStyle.COLOR_DIM, a))
	draw_string(font, Vector2(10 + name_w, -11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, Color(UiStyle.COLOR_TEXT, a))
