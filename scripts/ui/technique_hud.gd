class_name TechniqueHud
extends Control
## Readout for the advanced techniques, drawn by hand to sit beside AuraHud.
##
## - Body diagram: a small figure built from the AuraFlow regions. Each region
##   is drawn brighter and thicker the denser its aura, with a halo once it is
##   reinforced past Ten and motes of aura lifting off it. Ryu visibly pours
##   into a fist, Ko empties everything else, Gyo lights the eyes. En is a ring
##   around the figure, with what it has sensed plotted inside as a mini map.
## - Technique chips: 凝 Gyo, 円 En, 硬 Ko, 流 Ryu. Each lights and fades as the
##   technique comes and goes, flashes when it starts and shows its level.
## - Readouts: where Ryu has focused the aura, Ko charge, En radius (and how
##   many things it feels), and what the techniques cost per second.
## - Progression: a technique not yet learned shows as a dim chip with a small
##   red seal (封); trying it shakes the chip and flashes the seal with "not
##   learned". Learned techniques show their proficiency as a fine line along
##   the chip's top (story mode only: free training looks as it always did).
## - Above the panel, a strip for the held techniques: 堅 Ken (its endurance
##   left, running down), 隠 In (how deeply the aura is hidden) and 周 Shu
##   (the coat on what is in hand). It only rises while one of them is in use
##   (or holding a prop makes Shu relevant, or one is refused), so the panel
##   looks as it always did for anyone not using them. Ken flashes red when it
##   gives out.
##
## - Above the figure, on the strip's row: the Ryu split readout (RyuSplitHud,
##   offence / defence numbers and a small body glyph), shown while the split
##   is moved or held off even.
##
## Like AuraHud, every value eases toward its target so changes read as motion.

const PANEL_SIZE := Vector2(372, 150)
const FIGURE_CENTRE_X := 58.0
const FIGURE_TOP := 13.0
const DIVIDER_X := 116.0
const CHIP_TOP := 12.0
const CHIP_HEIGHT := 48.0
const CHIP_GAP := 6.0
const MAX_MOTES := 70
## Readout row baselines.
const ROW_1 := 94.0
const ROW_2 := 122.0

const COLOR_PANEL := Color(0.05, 0.06, 0.09, 0.72)
const COLOR_TEXT := Color(0.94, 0.96, 1.0)
const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_AURA := Color(0.86, 0.93, 1.0)
const COLOR_LOSS := Color(1.0, 0.55, 0.35)
const COLOR_TRACK := Color(1, 1, 1, 0.08)

## Chip order and labels.
const TECHNIQUES := [
	{"key": "gyo", "kanji": "凝", "name": "GYO", "technique": NenProgress.Technique.GYO},
	{"key": "en", "kanji": "円", "name": "EN", "technique": NenProgress.Technique.EN},
	{"key": "ko", "kanji": "硬", "name": "KO", "technique": NenProgress.Technique.KO},
	{"key": "ryu", "kanji": "流", "name": "RYU", "technique": NenProgress.Technique.RYU},
]
const SEAL_RED := Color(0.86, 0.25, 0.2)
## The held-technique strip above the panel.
const HELD := [
	{"key": "ken", "kanji": "堅", "name": "KEN", "technique": NenProgress.Technique.KEN},
	{"key": "in", "kanji": "隠", "name": "IN", "technique": NenProgress.Technique.IN},
	{"key": "shu", "kanji": "周", "name": "SHU", "technique": NenProgress.Technique.SHU},
]
const STRIP_HEIGHT := 30.0
const STRIP_GAP := 6.0

const SHORT_NAMES := {
	AuraFlow.Region.HEAD: "head",
	AuraFlow.Region.EYES: "eyes",
	AuraFlow.Region.TORSO: "torso",
	AuraFlow.Region.LEFT_ARM: "L arm",
	AuraFlow.Region.RIGHT_ARM: "R arm",
	AuraFlow.Region.LEFT_LEG: "L leg",
	AuraFlow.Region.RIGHT_LEG: "R leg",
}

## Limb paths in figure space (x from the centre line, y down from the top).
## Each point: x, y, half-width at Ten, and how much of a reinforcement swell
## lands there (aura pooling in a fist or foot more than at the shoulder).
const LIMBS := {
	AuraFlow.Region.LEFT_ARM: [Vector4(-16.0, 28.0, 3.4, 0.35), Vector4(-20.0, 45.0, 2.7, 0.7),
		Vector4(-22.5, 60.0, 2.2, 1.0), Vector4(-23.2, 64.5, 3.0, 1.5)],
	AuraFlow.Region.RIGHT_ARM: [Vector4(16.0, 28.0, 3.4, 0.35), Vector4(20.0, 45.0, 2.7, 0.7),
		Vector4(22.5, 60.0, 2.2, 1.0), Vector4(23.2, 64.5, 3.0, 1.5)],
	AuraFlow.Region.LEFT_LEG: [Vector4(-6.5, 67.0, 5.0, 0.4), Vector4(-7.6, 91.0, 3.4, 0.7),
		Vector4(-8.6, 112.5, 2.5, 1.0), Vector4(-10.2, 117.0, 2.8, 1.2)],
	AuraFlow.Region.RIGHT_LEG: [Vector4(6.5, 67.0, 5.0, 0.4), Vector4(7.6, 91.0, 3.4, 0.7),
		Vector4(8.6, 112.5, 2.5, 1.0), Vector4(10.2, 117.0, 2.8, 1.2)],
}
const TORSO := [
	Vector2(-3.5, 21.0), Vector2(-9.0, 24.0), Vector2(-14.5, 27.5), Vector2(-14.0, 34.0),
	Vector2(-12.0, 44.0), Vector2(-9.5, 53.0), Vector2(-11.5, 61.0), Vector2(-10.5, 68.0),
	Vector2(10.5, 68.0), Vector2(11.5, 61.0), Vector2(9.5, 53.0), Vector2(12.0, 44.0),
	Vector2(14.0, 34.0), Vector2(14.5, 27.5), Vector2(9.0, 24.0), Vector2(3.5, 21.0),
]
## Soft halo: layers drawn behind a reinforced region.
const HALO_LAYERS := 5
const HALO_STEP := 2.2
const HEAD_CENTRE := Vector2(0, 12.5)
const HEAD_RADIUS := 8.5
const EYE_OFFSET := Vector2(3.2, 0.2)

var _nen: NenController
var _player: Player
var _en_sense: Node
var _time := 0.0
## Eased density per region.
var _density := {}
## Eased 0..1 "lit" per chip, its level (0..1) and an activation flash.
var _on := {}
var _level := {}
var _flash := {}
var _was_active := {}
var _en_shown := 0.0
var _drain_shown := 0.0
var _motes: Array[Dictionary] = []
var _mote_budget := {}
var _rng := RandomNumberGenerator.new()
var _kanji_font := SystemFont.new()
## Per chip: eased 0..1 locked, refusal shake (1 -> 0), eased proficiency.
var _locked := {}
var _refused := {}
var _skill := {}
## A newly learned chip's seal breaks away (1 -> 0).
var _unsealed := {}
## The held-technique strip: eased 0..1 shown, and per chip lit, level,
## flash, refusal and the Ken "gave out" flash.
var _strip := 0.0
var _held_on := {}
var _held_level := {}
var _held_flash := {}
var _held_was := {}
var _ken_broke := 0.0


func _ready() -> void:
	custom_minimum_size = PANEL_SIZE
	size = PANEL_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.arrange_panels.call_deferred(get_parent())
	# Distance-field rendering keeps glyphs sharp when the panels are scaled up.
	_kanji_font.multichannel_signed_distance_field = true
	_kanji_font.font_names = PackedStringArray(["Hiragino Mincho ProN", "Hiragino Sans", "Yu Mincho",
		"Noto Serif CJK JP", "Noto Sans CJK JP", "MS Mincho"])
	for region: int in AuraFlow.BASE_SHARE:
		_density[region] = 1.0
		_mote_budget[region] = 0.0
	for technique: Dictionary in TECHNIQUES:
		_on[technique.key] = 0.0
		_level[technique.key] = 0.0
		_flash[technique.key] = 0.0
		_was_active[technique.key] = false
		_locked[technique.key] = 0.0
		_refused[technique.key] = 0.0
		_skill[technique.key] = 1.0
		_unsealed[technique.key] = 0.0
	for technique: Dictionary in HELD:
		_held_on[technique.key] = 0.0
		_held_level[technique.key] = 0.0
		_held_flash[technique.key] = 0.0
		_held_was[technique.key] = false
		_refused[technique.key] = 0.0
	# The Ryu split readout sits on the held strip's row, above the figure.
	var split := RyuSplitHud.new()
	split.name = "RyuSplit"
	split.position = Vector2(4.0, -STRIP_HEIGHT - STRIP_GAP)
	add_child(split)


func _process(delta: float) -> void:
	if _nen == null:
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player == null or _player.nen == null or _player.nen.flow == null:
			return
		_nen = _player.nen
		_nen.technique_refused.connect(_on_refused)
		_nen.ken_broke.connect(func() -> void: _ken_broke = 1.0)
		for technique: Dictionary in TECHNIQUES:
			_locked[technique.key] = 0.0 if _nen.knows(technique.technique) else 1.0
	if _en_sense == null or not is_instance_valid(_en_sense):
		_en_sense = get_tree().get_first_node_in_group("en_sense")
	_time += delta
	var flow := _nen.flow
	var stats := flow.stats

	var ease_fast := 1.0 - exp(-12.0 * delta)
	for region: int in _density:
		_density[region] = lerpf(_density[region], flow.density(region), ease_fast)

	var states := {
		"gyo": [flow.gyo or flow.gyo_strength > 0.02, flow.gyo_strength],
		"en": [flow.en_held or flow.en_radius > 0.05, flow.en_radius / maxf(stats.en_max_radius, 0.01)],
		"ko": [flow.ko_held or flow.ko_charge > 0.01, flow.ko_charge],
		"ryu": [flow.ryu_region >= 0 and flow.ryu_amount > 0.0, flow.ryu_amount / maxf(stats.ryu_max_focus, 0.01)],
	}
	for key: String in states:
		var active: bool = states[key][0]
		if active and not _was_active[key]:
			_flash[key] = 1.0
		_was_active[key] = active
		_on[key] = lerpf(_on[key], 1.0 if active else 0.0, 1.0 - exp(-(9.0 if active else 5.0) * delta))
		_level[key] = lerpf(_level[key], clampf(states[key][1], 0.0, 1.0), ease_fast)
		_flash[key] = maxf(0.0, _flash[key] - delta * 2.2)
	for technique: Dictionary in TECHNIQUES:
		var key: String = technique.key
		var locked := 0.0 if _nen.knows(technique.technique) else 1.0
		if locked < _locked[key] and _locked[key] > 0.5:
			_unsealed[key] = 1.0
		_locked[key] = lerpf(_locked[key], locked, 1.0 - exp(-6.0 * delta))
		_refused[key] = maxf(0.0, _refused[key] - delta * 1.6)
		_unsealed[key] = maxf(0.0, _unsealed[key] - delta * 1.2)
		_skill[key] = lerpf(_skill[key], _nen.skill(technique.technique), 1.0 - exp(-3.0 * delta))
	_en_shown = lerpf(_en_shown, flow.en_radius, ease_fast)
	# Everything held on top of Ten/Ren: the flow techniques and the Hatsu.
	_drain_shown = lerpf(_drain_shown, _nen.aura.technique_drain, 1.0 - exp(-8.0 * delta))

	_step_held(delta)
	_step_motes(delta)
	queue_redraw()


func _step_held(delta: float) -> void:
	var aura := _nen.aura
	var holding: bool = _player.combat.hands.holding if _player.combat and _player.combat.hands else false
	var states := {
		"ken": [_nen.ken_active, 1.0 - aura.ken_fatigue],
		"in": [_nen.in_active, _nen.in_strength],
		"shu": [_nen.shu_coat > 0.01, _nen.shu_coat],
	}
	var wanted := holding or _ken_broke > 0.0
	for key: String in states:
		var active: bool = states[key][0]
		if active and not _held_was[key]:
			_held_flash[key] = 1.0
		_held_was[key] = active
		_held_on[key] = lerpf(_held_on[key], 1.0 if active else 0.0, 1.0 - exp(-(9.0 if active else 4.0) * delta))
		_held_level[key] = lerpf(_held_level[key], clampf(states[key][1], 0.0, 1.0), 1.0 - exp(-10.0 * delta))
		_held_flash[key] = maxf(0.0, _held_flash[key] - delta * 2.2)
		_refused[key] = maxf(0.0, _refused[key] - delta * 1.6)
		wanted = wanted or active or _refused[key] > 0.0 or _held_on[key] > 0.05
	_ken_broke = maxf(0.0, _ken_broke - delta * 0.6)
	_strip = lerpf(_strip, 1.0 if wanted else 0.0, 1.0 - exp(-(10.0 if wanted else 3.0) * delta))


func _on_refused(technique: int) -> void:
	for chip: Dictionary in TECHNIQUES + HELD:
		if chip.technique == technique:
			_refused[chip.key] = 1.0


func _draw() -> void:
	if _nen == null:
		return
	var panel := StyleBoxFlat.new()
	panel.bg_color = COLOR_PANEL
	panel.set_corner_radius_all(10)
	var any_flash := 0.0
	for key: String in _flash:
		any_flash = maxf(any_flash, _flash[key])
	panel.border_color = Color(COLOR_AURA, 0.12 + 0.4 * any_flash)
	panel.set_border_width_all(1)
	draw_style_box(panel, Rect2(Vector2.ZERO, PANEL_SIZE))
	draw_line(Vector2(DIVIDER_X, 14), Vector2(DIVIDER_X, PANEL_SIZE.y - 14), Color(COLOR_AURA, 0.08), 1.0)

	_draw_en_ring()
	_draw_figure()
	_draw_motes()
	_draw_chips()
	_draw_readouts()
	_draw_held_strip()


# --- Body figure --------------------------------------------------------------

func _origin() -> Vector2:
	return Vector2(FIGURE_CENTRE_X, FIGURE_TOP)


## Brightness 0..1 for a density: 0 bare, ~0.67 at Ten, saturating above.
func _brightness(density: float) -> float:
	return 1.0 - exp(-1.1 * maxf(density, 0.0))


## Width multiplier: thinner when bare, swelling when reinforced.
func _thickness(density: float) -> float:
	return lerpf(0.55, 1.0, clampf(density, 0.0, 1.0)) * (1.0 + 0.17 * sqrt(maxf(density - 1.0, 0.0)))


## Halo strength once a region is reinforced beyond Ten.
func _reinforced(density: float) -> float:
	return clampf((density - 1.0) / 4.0, 0.0, 1.0)


func _draw_figure() -> void:
	var origin := _origin()
	var breath := 1.0 + 0.012 * sin(_time * 1.7)
	# Ground shadow.
	_draw_ellipse(origin + Vector2(0, 121), Vector2(20, 3.2), Color(0, 0, 0, 0.25))

	# Halos first, so the bodies sit on top of them.
	for region: int in LIMBS:
		var d: float = _density[region]
		var halo := _reinforced(d)
		if halo > 0.0:
			for layer in HALO_LAYERS:
				_fill_poly(_limb_polygon(region, d, _halo_grow(layer)), Color(COLOR_AURA, _halo_alpha(layer, halo)))
	var torso_d: float = _density[AuraFlow.Region.TORSO]
	if _reinforced(torso_d) > 0.0:
		for layer in HALO_LAYERS:
			_fill_poly(_torso_polygon(torso_d, breath, _halo_grow(layer)), Color(COLOR_AURA, _halo_alpha(layer, _reinforced(torso_d))))
	var head_d: float = _density[AuraFlow.Region.HEAD]
	if _reinforced(head_d) > 0.0:
		for layer in HALO_LAYERS:
			draw_circle(origin + HEAD_CENTRE, HEAD_RADIUS * _thickness(head_d) + _halo_grow(layer),
				Color(COLOR_AURA, _halo_alpha(layer, _reinforced(head_d))), true, -1.0, true)

	# Bodies: legs, torso, arms (arms in front), head.
	for region: int in [AuraFlow.Region.LEFT_LEG, AuraFlow.Region.RIGHT_LEG]:
		_draw_region_poly(_limb_polygon(region, _density[region], 0.0), _density[region])
	_draw_region_poly(_torso_polygon(torso_d, breath, 0.0), torso_d)
	for region: int in [AuraFlow.Region.LEFT_ARM, AuraFlow.Region.RIGHT_ARM]:
		_draw_region_poly(_limb_polygon(region, _density[region], 0.0), _density[region])
	var head_r := HEAD_RADIUS * _thickness(head_d)
	draw_circle(origin + HEAD_CENTRE, head_r, _region_color(head_d), true, -1.0, true)
	draw_circle(origin + HEAD_CENTRE, head_r, _edge_color(head_d), false, 1.0, true)

	_draw_eyes(origin + HEAD_CENTRE)


## Outermost layer first: each layer is drawn on top of the wider ones, so
## the stack builds a soft falloff toward the body.
func _halo_grow(layer: int) -> float:
	return HALO_STEP * (HALO_LAYERS - layer)


func _halo_alpha(_layer: int, strength: float) -> float:
	return 0.045 * strength


func _region_color(density: float) -> Color:
	var b := _brightness(density)
	return Color(COLOR_AURA.lerp(Color.WHITE, _reinforced(density) * 0.8), 0.06 + 0.8 * b)


func _edge_color(density: float) -> Color:
	# Bare regions keep a faint outline so the silhouette never disappears.
	return Color(COLOR_AURA, 0.16 + 0.6 * _brightness(density))


func _draw_region_poly(polygon: PackedVector2Array, density: float) -> void:
	_fill_poly(polygon, _region_color(density))
	var outline := polygon.duplicate()
	outline.append(polygon[0])
	draw_polyline(outline, _edge_color(density), 1.0, true)


func _draw_eyes(head: Vector2) -> void:
	var gyo := clampf((_density[AuraFlow.Region.EYES] - 1.0) / 8.0, 0.0, 1.0)
	gyo = smoothstep(0.0, 1.0, gyo)
	var flicker := 0.85 + 0.15 * sin(_time * 9.0)
	for side: float in [-1.0, 1.0]:
		var eye := head + Vector2(EYE_OFFSET.x * side, EYE_OFFSET.y)
		# At rest, small dark marks on the head; under Gyo, burning points.
		draw_circle(eye, 1.35, Color(0.05, 0.06, 0.09, 0.85 * (1.0 - gyo)), true, -1.0, true)
		if gyo > 0.01:
			# A dark socket first, so the lit eye reads against a bright head.
			draw_circle(eye, 2.1, Color(0.05, 0.06, 0.09, 0.5 * gyo), true, -1.0, true)
			draw_circle(eye, 3.4, Color(Color.WHITE, 0.16 * gyo * flicker), true, -1.0, true)
			draw_circle(eye, 1.5, Color(Color.WHITE, gyo), true, -1.0, true)
			# A short flare trailing outward from each eye.
			var glint := 5.5 * gyo
			draw_line(eye + Vector2(side * 1.6, 0), eye + Vector2(side * (1.6 + glint), -1.2 * gyo),
				Color(Color.WHITE, 0.5 * gyo * flicker), 1.0, true)


## A limb as one closed outline: offset both sides of its path by the
## (density-scaled) half-width, with round caps at both ends.
func _limb_polygon(region: int, density: float, grow: float) -> PackedVector2Array:
	var origin := _origin()
	var base := lerpf(0.55, 1.0, clampf(density, 0.0, 1.0))
	var swell := 0.2 * sqrt(maxf(density - 1.0, 0.0))
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	for p: Vector4 in LIMBS[region]:
		points.append(origin + Vector2(p.x, p.y))
		widths.append(p.z * (base + swell * p.w) + grow)
	return _stroke_polygon(points, widths)


func _torso_polygon(density: float, breath: float, grow: float) -> PackedVector2Array:
	var origin := _origin()
	var spread := lerpf(0.82, 1.0, clampf(density, 0.0, 1.0)) * (1.0 + 0.08 * sqrt(maxf(density - 1.0, 0.0))) * breath
	var centre := Vector2(0, 45)
	var polygon := PackedVector2Array()
	for p: Vector2 in TORSO:
		var offset := p - centre
		var pushed := Vector2(offset.x * spread, offset.y)
		pushed += pushed.normalized() * grow
		polygon.append(origin + centre + pushed)
	return polygon


func _stroke_polygon(points: PackedVector2Array, half_widths: PackedFloat32Array) -> PackedVector2Array:
	var count := points.size()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var normals := PackedVector2Array()
	for i in count:
		var tangent := (points[mini(i + 1, count - 1)] - points[maxi(i - 1, 0)]).normalized()
		var normal := Vector2(-tangent.y, tangent.x)
		normals.append(normal)
		left.append(points[i] + normal * half_widths[i])
		right.append(points[i] - normal * half_widths[i])
	var polygon := left.duplicate()
	_append_cap(polygon, points[count - 1], normals[count - 1], half_widths[count - 1])
	for i in range(count - 1, -1, -1):
		polygon.append(right[i])
	_append_cap(polygon, points[0], -normals[0], half_widths[0])
	return polygon


## Half circle from `+normal` round to `-normal`, bulging forward.
func _append_cap(polygon: PackedVector2Array, centre: Vector2, normal: Vector2, radius: float) -> void:
	var start := normal.angle()
	for i in range(1, 8):
		var angle := start - PI * i / 8.0
		polygon.append(centre + Vector2.from_angle(angle) * radius)


func _fill_poly(polygon: PackedVector2Array, color: Color) -> void:
	if color.a <= 0.002 or polygon.size() < 3:
		return
	draw_colored_polygon(polygon, color)


func _draw_ellipse(centre: Vector2, radii: Vector2, color: Color) -> void:
	var polygon := PackedVector2Array()
	for i in 24:
		var angle := TAU * i / 24.0
		polygon.append(centre + Vector2(cos(angle) * radii.x, sin(angle) * radii.y))
	draw_colored_polygon(polygon, color)


# --- Motes: aura lifting off dense regions -------------------------------------

func _step_motes(delta: float) -> void:
	var origin := _origin()
	for region: int in _density:
		if region == AuraFlow.Region.EYES:
			continue
		var d: float = _density[region]
		# Roughly one mote per second at Ten for a limb; many off a Ko fist.
		var rate := 0.7 * pow(maxf(d, 0.0), 1.3) * (1.6 if region == AuraFlow.Region.TORSO else 1.0)
		_mote_budget[region] += rate * delta
		while _mote_budget[region] >= 1.0:
			_mote_budget[region] -= 1.0
			if _motes.size() >= MAX_MOTES:
				break
			_motes.append({
				"pos": origin + _random_point(region),
				"vel": Vector2(_rng.randf_range(-4.0, 4.0), _rng.randf_range(-16.0, -7.0)),
				"age": 0.0,
				"life": _rng.randf_range(0.7, 1.4),
				"size": _rng.randf_range(0.9, 1.8) * (1.0 + 0.25 * _reinforced(d)),
			})
	for i in range(_motes.size() - 1, -1, -1):
		var mote: Dictionary = _motes[i]
		mote.age += delta
		if mote.age >= mote.life:
			_motes.remove_at(i)
			continue
		mote.vel.x += sin(_time * 3.0 + mote.pos.y * 0.3) * 6.0 * delta
		mote.pos += mote.vel * delta


func _random_point(region: int) -> Vector2:
	if region == AuraFlow.Region.HEAD:
		return HEAD_CENTRE + Vector2.from_angle(_rng.randf() * TAU) * HEAD_RADIUS * _rng.randf_range(0.6, 1.0)
	if region == AuraFlow.Region.TORSO:
		return Vector2(_rng.randf_range(-11.0, 11.0), _rng.randf_range(26.0, 64.0))
	var path: Array = LIMBS[region]
	var k := _rng.randf()
	# Favour the extremity: hands and feet shed the most.
	k = 1.0 - k * k
	var last := path.size() - 2
	var segment := mini(int(k * (last + 1)), last)
	var local := k * (last + 1) - segment
	var a: Vector4 = path[segment]
	var b: Vector4 = path[segment + 1]
	var p := Vector2(lerpf(a.x, b.x, local), lerpf(a.y, b.y, local))
	return p + Vector2(_rng.randf_range(-2.5, 2.5), _rng.randf_range(-2.0, 2.0))


func _draw_motes() -> void:
	for mote: Dictionary in _motes:
		var k: float = mote.age / mote.life
		var alpha := sin(k * PI) * 0.55
		var r: float = mote.size * (1.0 + k * 1.2)
		draw_circle(mote.pos, r * 1.8, Color(COLOR_AURA, alpha * 0.25), true, -1.0, true)
		draw_circle(mote.pos, r, Color(COLOR_AURA, alpha), true, -1.0, true)


# --- En ring ---------------------------------------------------------------------

func _draw_en_ring() -> void:
	var on: float = _on["en"]
	if on < 0.01 and _en_shown < 0.02:
		return
	var max_radius := _nen.flow.stats.en_max_radius
	var centre := _origin() + Vector2(0, 64)
	var px := 10.0 + 44.0 * clampf(_en_shown / maxf(max_radius, 0.01), 0.0, 1.0)
	draw_circle(centre, px, Color(COLOR_AURA, 0.045 * on), true, -1.0, true)
	draw_arc(centre, px, 0.0, TAU, 64, Color(COLOR_AURA, 0.4 * on), 1.2, true)
	# A soft pulse runs outward, like the shroud being felt through.
	var wave := fmod(_time * 0.8, 1.0)
	draw_arc(centre, px * wave, 0.0, TAU, 48, Color(COLOR_AURA, 0.18 * on * (1.0 - wave)), 1.0, true)

	# What En is touching, in camera space (forward is up).
	if _en_sense == null or not ("detected" in _en_sense) or _en_shown < 0.05:
		return
	var yaw := 0.0
	if _player.camera_rig != null:
		yaw = _player.camera_rig.yaw
	var to_view := Basis(Vector3.UP, -yaw)
	var per_metre := px / maxf(_en_shown, 0.5)
	for node in _en_sense.detected:
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		var rel := to_view * ((node as Node3D).global_position - _player.global_position)
		var dot := Vector2(rel.x, rel.z) * per_metre
		if dot.length() > px:
			dot = dot.normalized() * px
		var beat := 0.7 + 0.3 * sin(_time * 6.0 + rel.x)
		draw_circle(centre + dot, 4.0, Color(COLOR_AURA, 0.15 * on), true, -1.0, true)
		draw_circle(centre + dot, 1.8, Color(Color.WHITE, 0.9 * on * beat), true, -1.0, true)


# --- Chips and readouts ---------------------------------------------------------

func _chip_width() -> float:
	return (PANEL_SIZE.x - DIVIDER_X - 12.0 - 14.0 - CHIP_GAP * 3.0) / 4.0


func _draw_chips() -> void:
	var font := get_theme_default_font()
	var width := _chip_width()
	for i in TECHNIQUES.size():
		var technique: Dictionary = TECHNIQUES[i]
		var key: String = technique.key
		var on: float = _on[key]
		var flash: float = _flash[key]
		var locked: float = _locked[key]
		var refused: float = _refused[key]
		var shake := sin(refused * 38.0) * 3.0 * refused
		var rect := Rect2(DIVIDER_X + 12.0 + i * (width + CHIP_GAP) + shake, CHIP_TOP, width, CHIP_HEIGHT)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(COLOR_AURA, (0.025 + 0.07 * on + 0.12 * flash) * (1.0 - 0.6 * locked))
		box.border_color = Color(COLOR_AURA.lerp(Color.WHITE, flash), 0.09 + 0.4 * on + 0.4 * flash)
		if locked > 0.01:
			box.border_color = box.border_color.lerp(Color(SEAL_RED, 0.25 + 0.6 * refused), locked * (0.3 + 0.7 * refused))
		box.set_border_width_all(1)
		box.set_corner_radius_all(6)
		draw_style_box(box, rect)

		var full: bool = key == "ko" and _level[key] > 0.98
		var pulse := (0.5 + 0.5 * sin(_time * 10.0)) if full else 0.0
		var kanji_pos := Vector2(rect.position.x, rect.position.y + 29.0)
		var glow := on * (0.18 + 0.12 * pulse) + flash * 0.3
		if glow > 0.01:
			draw_string_outline(_kanji_font, kanji_pos, technique.kanji, HORIZONTAL_ALIGNMENT_CENTER, width, 25, 7,
				Color(COLOR_AURA, glow * 0.5))
			draw_string_outline(_kanji_font, kanji_pos, technique.kanji, HORIZONTAL_ALIGNMENT_CENTER, width, 25, 3,
				Color(COLOR_AURA, glow))
		var kanji_color := Color(COLOR_DIM, 0.32).lerp(COLOR_AURA, on).lerp(Color.WHITE, maxf(flash, pulse * 0.6))
		kanji_color.a *= 1.0 - 0.6 * locked
		draw_string(_kanji_font, kanji_pos, technique.kanji, HORIZONTAL_ALIGNMENT_CENTER, width, 25, kanji_color)
		var label: String = technique.name
		var label_color := Color(COLOR_DIM, (0.4 + 0.5 * on) * (1.0 - 0.45 * locked))
		if refused > 0.0 and locked > 0.5:
			label = "SEALED"
			label_color = Color(SEAL_RED.lerp(COLOR_DIM, 1.0 - refused), 0.5 + 0.5 * refused)
		draw_string(font, Vector2(rect.position.x, rect.position.y + 41.0), label, HORIZONTAL_ALIGNMENT_CENTER,
			width, UiStyle.SIZE_LABEL if label.length() <= 6 else 9, label_color)
		if locked > 0.01 or _unsealed[key] > 0.0:
			_draw_seal(rect, locked, refused, _unsealed[key])
		elif not _nen.progress.sandbox:
			# Proficiency: a fine line along the chip's top edge.
			var line_w := (width - 16.0) * clampf(_skill[key], 0.0, 1.0)
			draw_line(Vector2(rect.position.x + 8.0, rect.position.y + 3.5), Vector2(rect.position.x + 8.0 + line_w, rect.position.y + 3.5),
				Color(COLOR_AURA, 0.45), 1.0)
		# Level bar along the chip's foot.
		var bar := Rect2(rect.position.x + 6.0, rect.end.y - 5.0, width - 12.0, 2.0)
		draw_rect(bar, COLOR_TRACK)
		var level: float = _level[key]
		if level > 0.005:
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * level, bar.size.y)),
				Color(COLOR_AURA.lerp(Color.WHITE, pulse), 0.35 + 0.6 * on))


## The small red seal on a locked chip: pulses when refused, and on learning
## splits and falls away.
func _draw_seal(rect: Rect2, locked: float, refused: float, unsealed: float) -> void:
	var side := 13.0 * (1.0 + 0.35 * refused)
	var centre := Vector2(rect.end.x - 10.0, rect.position.y + 10.0)
	if unsealed > 0.0 and locked < 0.5:
		# Two halves drifting apart and fading.
		var drift := (1.0 - unsealed) * 7.0
		for half: float in [-1.0, 1.0]:
			var piece := Rect2(centre + Vector2(half * (side * 0.25 + drift) - side * 0.25, drift * 0.6 - side * 0.5),
				Vector2(side * 0.5, side))
			draw_rect(piece, Color(SEAL_RED, 0.85 * unsealed))
		return
	var box := Rect2(centre - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	draw_rect(box, Color(SEAL_RED.lerp(Color(1, 0.45, 0.35), refused), 0.75 * locked + 0.25 * refused))
	draw_string(_kanji_font, Vector2(box.position.x, box.position.y + side * 0.8), "封", HORIZONTAL_ALIGNMENT_CENTER,
		side, int(side * 0.78), Color(1, 0.93, 0.88, locked))


func _draw_readouts() -> void:
	var font := get_theme_default_font()
	var flow := _nen.flow
	var left := DIVIDER_X + 12.0
	var column := (PANEL_SIZE.x - left - 14.0) * 0.5
	var right := left + column + 8.0
	var cell := column - 8.0

	# Ryu: the regions holding clearly more than their resting share. A split
	# over both arms or both legs reads as one pair ("arms 55%"). Measured
	# against the Ryu split's resting lean, which has its own readout.
	var focused: Array[int] = []
	var focus_share := 0.0
	var resting := AuraFlow.bias_profile(flow.bias)
	for region: int in flow.share:
		if region == AuraFlow.Region.EYES:
			continue
		var extra: float = flow.share[region] - resting[region]
		if extra > 0.03:
			focused.append(region)
			focus_share += flow.share[region]
	var ryu_text := "even"
	var ryu_on := not focused.is_empty()
	if ryu_on:
		var label: String = SHORT_NAMES[focused[0]]
		if focused.size() == 2 and AuraFlow.Region.LEFT_ARM in focused and AuraFlow.Region.RIGHT_ARM in focused:
			label = "arms"
		elif focused.size() == 2 and AuraFlow.Region.LEFT_LEG in focused and AuraFlow.Region.RIGHT_LEG in focused:
			label = "legs"
		elif focused.size() > 1:
			label = "split"
		ryu_text = "%d%%  %s" % [roundi(focus_share * 100.0), label]
	_readout(font, Vector2(left, ROW_1), cell, "RYU", ryu_text, ryu_on)

	var ko_on := flow.ko_charge > 0.01
	_readout(font, Vector2(right, ROW_1), cell, "KO", "%d%%" % roundi(flow.ko_charge * 100.0) if ko_on else "—", ko_on)

	var en_on := _en_shown > 0.05
	var en_text := "%.1f m" % _en_shown if en_on else "—"
	if en_on and _en_sense != null and "detected" in _en_sense:
		var felt: int = _en_sense.detected.size()
		if felt > 0:
			en_text += "  · %d" % felt
	_readout(font, Vector2(left, ROW_2), cell, "EN", en_text, en_on)

	var cost_on := _drain_shown > 0.05
	var regen := _nen.aura.stats.regen
	var cost_color := COLOR_LOSS if _drain_shown > regen else (COLOR_TEXT if cost_on else Color(COLOR_DIM, 0.6))
	draw_string(font, Vector2(right, ROW_2), "COST", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, COLOR_DIM)
	draw_string(font, Vector2(right, ROW_2), "%.1f AP/s" % _drain_shown, HORIZONTAL_ALIGNMENT_RIGHT, cell, UiStyle.SIZE_BODY, cost_color)
	# A hairline between the two rows (the keys live in the control hints).
	draw_line(Vector2(left, (ROW_1 + ROW_2) * 0.5 - 4.0), Vector2(PANEL_SIZE.x - 14.0, (ROW_1 + ROW_2) * 0.5 - 4.0),
		Color(COLOR_AURA, 0.05), 1.0)


func _readout(font: Font, at: Vector2, width: float, label: String, value: String, active: bool) -> void:
	draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, COLOR_DIM)
	draw_string(font, at, value, HORIZONTAL_ALIGNMENT_RIGHT, width, UiStyle.SIZE_BODY,
		COLOR_TEXT if active else Color(COLOR_DIM, 0.45))


# --- Held techniques (Ken, In, Shu) ------------------------------------------

## Three small chips in a row above the panel, rising into place while in use.
func _draw_held_strip() -> void:
	if _strip < 0.01:
		return
	var font := get_theme_default_font()
	var left := DIVIDER_X + 12.0
	var width := (PANEL_SIZE.x - left - 14.0 - STRIP_GAP * (HELD.size() - 1)) / HELD.size()
	var top := -STRIP_HEIGHT - STRIP_GAP + (1.0 - _strip) * 10.0
	for i in HELD.size():
		var technique: Dictionary = HELD[i]
		var key: String = technique.key
		var on: float = _held_on[key]
		var flash: float = _held_flash[key]
		var refused: float = _refused[key]
		var locked := 0.0 if _nen.knows(technique.technique) else 1.0
		var broke := _ken_broke if key == "ken" else 0.0
		var shake := sin(maxf(refused, broke) * 38.0) * 3.0 * maxf(refused, broke)
		var rect := Rect2(left + i * (width + STRIP_GAP) + shake, top, width, STRIP_HEIGHT)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(COLOR_PANEL, COLOR_PANEL.a * _strip)
		box.bg_color = box.bg_color.blend(Color(COLOR_AURA, (0.03 + 0.08 * on + 0.12 * flash) * _strip))
		var border := Color(COLOR_AURA.lerp(Color.WHITE, flash), (0.1 + 0.4 * on + 0.4 * flash) * _strip)
		if broke > 0.0:
			border = border.lerp(Color(COLOR_LOSS, _strip), broke)
		if locked > 0.5:
			border = border.lerp(Color(SEAL_RED, (0.25 + 0.6 * refused) * _strip), 0.3 + 0.7 * refused)
		box.border_color = border
		box.set_border_width_all(1)
		box.set_corner_radius_all(6)
		draw_style_box(box, rect)

		var alpha := _strip * (1.0 - 0.55 * locked)
		var kanji_pos := Vector2(rect.position.x + 5.0, rect.position.y + 22.0)
		if on + flash > 0.01:
			draw_string_outline(_kanji_font, kanji_pos, technique.kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 4,
				Color(COLOR_AURA, (0.2 * on + 0.3 * flash) * alpha))
		var kanji_color := Color(COLOR_DIM, 0.35).lerp(COLOR_AURA, on).lerp(Color.WHITE, flash)
		draw_string(_kanji_font, kanji_pos, technique.kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(kanji_color, kanji_color.a * alpha))
		var text_x := rect.position.x + 27.0
		var text_w := rect.size.x - 32.0
		var label: String = technique.name
		var label_color := Color(COLOR_DIM, (0.45 + 0.5 * on) * alpha)
		if refused > 0.0 and locked > 0.5:
			label = "SEALED"
			label_color = Color(SEAL_RED.lerp(COLOR_DIM, 1.0 - refused), (0.5 + 0.5 * refused) * _strip)
		elif broke > 0.3:
			label = "SPENT"
			label_color = Color(COLOR_LOSS, _strip)
		draw_string(font, Vector2(text_x, rect.position.y + 14.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1,
			UiStyle.SIZE_LABEL if label.length() <= 6 else 9, label_color)
		draw_string(font, Vector2(text_x, rect.position.y + 14.0), _held_value(key), HORIZONTAL_ALIGNMENT_RIGHT, text_w, UiStyle.SIZE_LABEL,
			Color(COLOR_TEXT if on > 0.5 else COLOR_DIM, (0.4 + 0.6 * on) * alpha))
		# The level: Ken's endurance left, In's depth, Shu's coat.
		var bar := Rect2(text_x, rect.position.y + 19.0, text_w, 3.0)
		draw_rect(bar, Color(COLOR_TRACK, COLOR_TRACK.a * _strip))
		var level: float = _held_level[key]
		if level > 0.005:
			var fill := COLOR_AURA
			var flicker := 1.0
			if key == "ken" and level < 0.25:
				# Running out: the bar warms and flickers.
				fill = COLOR_AURA.lerp(COLOR_LOSS, 1.0 - level / 0.25)
				flicker = 0.75 + 0.25 * sin(_time * 18.0)
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * level, bar.size.y)), Color(fill, (0.35 + 0.6 * on) * alpha * flicker))
		if locked > 0.5 and refused > 0.0:
			_draw_seal(Rect2(rect.position + Vector2(0, -3), rect.size), 1.0, refused, 0.0)


## The value beside a held chip's name.
func _held_value(key: String) -> String:
	match key:
		"ken":
			var aura := _nen.aura
			if _nen.ken_active:
				var left := aura.ken_left
				return "%d s" % ceili(left) if left < 90.0 else "%d:%02d" % [floori(left / 60.0), floori(fmod(left, 60.0))]
			return "%d%%" % roundi((1.0 - aura.ken_fatigue) * 100.0) if aura.ken_fatigue > 0.02 else "—"
		"in":
			return "%d%%" % roundi(_nen.in_strength * 100.0) if _nen.in_active else "—"
		"shu":
			var hands: HeldObjectHands = _player.combat.hands if _player.combat else null
			if hands and hands.holding:
				return hands.held.noun
			return "—"
	return ""
