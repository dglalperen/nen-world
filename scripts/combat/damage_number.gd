class_name DamageNumber
extends Label3D
## A floating damage number: pops in, rises and slows, drifts aside and fades.
## Size and brightness grow with damage; a caption under it says whether the
## blow met a reinforced spot or a weak one (warm, bright) or was blocked.

const LIFETIME := 1.25
const FADE_FROM := 0.65
const COLOR_NORMAL := Color(1.0, 1.0, 1.0)
const COLOR_WEAK := Color(1.0, 0.78, 0.42)
const COLOR_REINFORCED := Color(0.66, 0.74, 0.86)
## A new number pushes live ones within this distance up by STACK_STEP, so a
## flurry reads as a column instead of a pile.
const STACK_RADIUS := 0.9
const STACK_STEP := 0.3

static var _live: Array[DamageNumber] = []

var _age := 0.0
var _velocity := Vector3.ZERO
var _base_scale := 1.0
var _caption: Label3D
var _color := COLOR_NORMAL
var _bump := 0.0


static func spawn(parent: Node, point: Vector3, result: DamageModel.Result, extra: String = "") -> DamageNumber:
	var n := DamageNumber.new()
	n._setup(result, extra)
	parent.add_child(n)
	n.global_position = point + Vector3.UP * 0.15
	for other in _live:
		if is_instance_valid(other) and other.global_position.distance_to(n.global_position) < STACK_RADIUS:
			other._bump += STACK_STEP * (other.scale.x / maxf(n.scale.x, 0.01) * 0.5 + 0.5)
			other._velocity.y = maxf(other._velocity.y, n._velocity.y) # keep ahead of the newcomer
	_live.append(n)
	return n


## A caption alone, without a number ("ABSORBED", "COUNTER-HIT"): the same
## pop, rise and fade, in the caption style but larger.
static func caption(parent: Node, point: Vector3, text_: String) -> DamageNumber:
	if parent == null:
		return null
	var r := DamageModel.Result.new()
	r.damage = 0.0
	var n := spawn(parent, point, r, "")
	n.text = text_
	n.font_size = 34
	n._base_scale = 1.0
	return n


func _setup(result: DamageModel.Result, extra: String) -> void:
	var amount := result.damage
	text = str(roundi(amount)) if amount >= 1.0 else "%.1f" % amount
	# Scaled to the compressed damage range (DamageModel: ~6 a jab, ~110 the
	# hardest Ko): a clean Ren heavy already reads big.
	var heft := clampf(log(1.0 + amount) / log(90.0), 0.0, 1.0)
	_base_scale = lerpf(0.75, 2.2, heft)
	match result.verdict:
		DamageModel.Verdict.WEAK_SPOT: _color = COLOR_WEAK
		DamageModel.Verdict.REINFORCED: _color = COLOR_REINFORCED
		_: _color = COLOR_NORMAL
	var brightness := lerpf(0.8, 1.6, heft)
	modulate = Color(_color.r * brightness, _color.g * brightness, _color.b * brightness, 1.0)
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	fixed_size = false
	pixel_size = 0.0022
	font_size = 72
	outline_size = 18
	outline_modulate = Color(0.0, 0.0, 0.0, 0.7)
	render_priority = 10
	outline_render_priority = 9
	double_sided = true
	_velocity = Vector3(randf_range(-0.35, 0.35), lerpf(1.3, 2.0, heft), randf_range(-0.2, 0.2))

	var label: String = DamageModel.VERDICT_LABELS[result.verdict]
	if result.blocked:
		label = "PARRIED" if result.outcome == GuardState.Outcome.PARRY else "BLOCKED"
	if extra != "":
		label = extra if label == "" else extra + " · " + label
	if label != "":
		_caption = Label3D.new()
		_caption.text = label
		_caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_caption.no_depth_test = true
		_caption.pixel_size = 0.0022
		_caption.font_size = 26
		_caption.outline_size = 10
		_caption.outline_modulate = Color(0, 0, 0, 0.7)
		_caption.render_priority = 10
		_caption.outline_render_priority = 9
		_caption.modulate = Color(_color, 1.0)
		_caption.position = Vector3(0, -0.11, 0)
		add_child(_caption)


func _process(delta: float) -> void:
	_age += delta
	var lift := minf(_bump, delta * 3.0)
	_bump -= lift
	global_position += _velocity * delta + Vector3.UP * lift
	_velocity *= exp(-3.2 * delta)
	# Pop: overshoot then settle (ease-out-back).
	var p := clampf(_age / 0.16, 0.0, 1.0)
	var back := 1.0 + 2.7 * pow(p - 1.0, 3.0) + 1.7 * pow(p - 1.0, 2.0)
	scale = Vector3.ONE * _base_scale * lerpf(0.4, 1.0, back) * (1.0 + 0.5 * maxf(0.0, 1.0 - _age / 0.08))
	var fade := 1.0 - clampf((_age - FADE_FROM) / (LIFETIME - FADE_FROM), 0.0, 1.0)
	modulate.a = fade
	outline_modulate.a = 0.7 * fade
	if _caption:
		_caption.modulate.a = fade
		_caption.outline_modulate.a = 0.7 * fade
	if _age >= LIFETIME:
		_live.erase(self)
		queue_free()


func _exit_tree() -> void:
	_live.erase(self)
