class_name WaterfallSpot
extends TrainingSpot
## Standing under the falls (takigyo). The cold water hammers down; the
## shroud is what stands between it and the body. Ten holds the ordinary
## flow; every so often the falls surge (the water whitens and roars a moment
## before), and only more aura holds a surge: raise Ren as it comes, ease off
## after. Too little and the water batters through the shell (the cold bites
## into the reserve); too much and the reserve pours away for nothing.
##
## Meeting each surge just strongly enough is the practice: it trains Ten
## and CONTROL (timing, steadiness) and QUANTITY (holding out under the
## drain). The falling water visibly parts round the aura shell, wider as
## the aura rises, and closes over a body in Zetsu.

## The ordinary pressure, and a surge's peak range.
const BASE := 0.42
const SURGE := Vector2(0.72, 0.98)
## Seconds of warning before a surge peaks, how long it holds, between surges.
const WARN := 1.1
const HOLD := Vector2(1.2, 2.4)
const GAP := Vector2(3.0, 6.5)

var water: ValleyWater
## 0..1 the water's pressure now, and the shell holding against it.
var pressure := BASE
var shell := 0.0
## Seconds until the next surge's peak (negative while one holds).
var _surge_in := 4.0
var _surge_len := 1.6
var _surge_peak := 0.85
var _w := 0.0
var _rng := RandomNumberGenerator.new()
var _spray: GPUParticles3D
var _batter := 0.0
var _hits := 0
var _met := 0


func _init() -> void:
	kind = TrainingSpots.KIND_WATERFALL
	title = "Under the falls"
	kanji = "滝"
	verb = "stand under the falls"
	instruction = "Hold Ten against the water. When the falls surge, raise Ren just enough to hold them."
	reach = 1.4


func _build() -> void:
	_rng.randomize()
	position = WorldSites.FALLS_STAND
	_spray = GPUParticles3D.new()
	add_child(_spray)
	_spray.name = "ShellSpray"
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.5
	process.direction = Vector3.UP
	process.spread = 80.0
	process.initial_velocity_min = 0.8
	process.initial_velocity_max = 2.0
	process.gravity = Vector3(0, -6.0, 0)
	process.scale_min = 0.3
	process.scale_max = 0.8
	var fade := GradientTexture1D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.5))
	g.set_color(1, Color(1, 1, 1, 0.0))
	fade.gradient = g
	process.color_ramp = fade
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = ValleyWater._soft_dot()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.22)
	quad.material = mat
	_spray.process_material = process
	_spray.draw_pass_1 = quad
	_spray.amount = 90
	_spray.lifetime = 0.7
	_spray.emitting = false
	_spray.local_coords = false
	_spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _find_water() -> ValleyWater:
	if water == null or not is_instance_valid(water):
		var systems := get_parent().get_parent()
		water = systems.get_node_or_null(^"Water") as ValleyWater if systems else null
	return water


## In the pool, under the falls, facing out over the valley.
func seat() -> Transform3D:
	var f := WorldSites.FALLS_FACING
	return Transform3D(Basis(Vector3.UP, atan2(f.x, f.z)), WorldSites.FALLS_STAND)


func interact_point() -> Vector3:
	return WorldSites.FALLS_STAND


func prompt_point() -> Vector3:
	return WorldSites.FALLS_STAND + WorldSites.FALLS_FACING * 0.6 + Vector3.UP * 2.0


func pose_hint() -> StringName:
	return &"palms"


## The shell (0..1.3) a body's aura makes against the water.
static func shell_of(aura: AuraState) -> float:
	match aura.mode:
		AuraState.Mode.ZETSU, AuraState.Mode.DORMANT:
			return 0.0
		AuraState.Mode.LEAK:
			return 0.15
	if aura.is_exhausted:
		return 0.05
	return clampf(0.12 + 0.32 * aura.intensity, 0.0, 1.3) * lerpf(0.7, 1.0, aura.stats.ten_stability)


func _begin_session() -> void:
	_surge_in = _rng.randf_range(3.0, 4.5)
	_w = 0.0
	_hits = 0
	_met = 0


func _end_session() -> void:
	_spray.emitting = false


func _process(delta: float) -> void:
	super(delta)
	_step_water(delta)


## The water's pressure and the parting, whoever stands here.
func _step_water(delta: float) -> void:
	var w := _find_water()
	if w == null:
		return
	# Surges come in their own time (a trainee or not).
	_surge_in -= delta
	if _surge_in < -_surge_len:
		_surge_in = _rng.randf_range(GAP.x, GAP.y)
		_surge_len = _rng.randf_range(HOLD.x, HOLD.y)
		_surge_peak = _rng.randf_range(SURGE.x, SURGE.y)
	var rise := smoothstep(WARN, 0.0, _surge_in) if _surge_in > 0.0 else 1.0 - smoothstep(_surge_len - 0.5, _surge_len, -_surge_in)
	pressure = BASE + (_surge_peak - BASE) * rise + 0.03 * sin(Time.get_ticks_msec() * 0.007)
	w.falls_material.set_shader_parameter("flow", 0.85 + 0.4 * (pressure - BASE) / (SURGE.y - BASE))
	if w.spray:
		w.spray.amount_ratio = 0.6 + 0.4 * rise
	# Part round whoever stands under it with their aura up.
	var body := _body_under()
	shell = 0.0
	if body and "nen" in body and body.nen:
		shell = shell_of(body.nen.aura)
	var centre := WorldSites.FALLS_STAND + Vector3.UP * 1.3
	if body:
		centre = body.global_position + Vector3.UP * 1.3
	var holds := shell >= pressure
	var radius := 0.0
	if shell > 0.02:
		radius = (0.42 + 0.3 * minf(shell, 1.2)) if holds else lerpf(0.12, 0.42, shell / maxf(pressure, 0.01))
	w.set_part(centre, radius)
	_spray.global_position = centre + Vector3.UP * 0.25
	var spraying := body != null
	if _spray.emitting != spraying:
		_spray.emitting = spraying
	(_spray.process_material as ParticleProcessMaterial).emission_sphere_radius = maxf(radius, 0.25)


func _body_under() -> Node3D:
	if in_session:
		return player
	if occupant and is_instance_valid(occupant) and occupant is Node3D:
		return occupant
	var p := _local_player()
	if p and distance_to_player(p) < 0.6:
		return p
	return null


func _session_step(delta: float) -> void:
	_w = move_toward(_w, 1.0, delta / 0.8)
	var aura := player.nen.aura
	var margin := shell - pressure
	var surging := pressure > BASE + 0.15
	if margin < 0.0:
		# The water batters through: the cold bites into the reserve.
		_batter = minf(1.0, _batter + delta * 3.0)
		aura.spend(minf(aura.reserve, -margin * 6.0 * delta))
	else:
		_batter = maxf(0.0, _batter - delta * 2.0)
	# How well the shell meets the water: just enough is best.
	var fit := 0.0
	if aura.mode == AuraState.Mode.ZETSU:
		fit = 0.0
	elif margin < 0.0:
		fit = clampf(1.0 + margin * 4.0, 0.0, 0.6)
	else:
		fit = 1.0 - smoothstep(0.12, 0.6, margin)
	focus = lerpf(focus, fit, 1.0 - exp(-delta / (0.8 if surging else 2.0)))
	if surging and _surge_in <= 0.0 and -_surge_in < delta * 1.5:
		_hits += 1
	if aura.mode == AuraState.Mode.ZETSU:
		strain = 0.0
		return
	var s := 0.3 + 0.62 * fit
	if surging:
		s += 0.08
	report(T.TEN, Q.CONTROL, minf(s, 1.0), delta)
	# Holding out under the drain (the cold and the surges) grows the reserve.
	report(-1, Q.QUANTITY, minf(s * 0.75 + 0.3 * (1.0 - aura.reserve_ratio), 1.0), delta)
	tire(s, delta)


func _move_player(delta: float) -> void:
	super(delta)
	# Battered: knees give a little.
	player.set_body_pose(0.0, Vector3.DOWN * 0.05 * _batter)


func _pose_layer(pose: ProceduralPose, _delta: float) -> void:
	var w := smooth(_w)
	if w < 0.001:
		return
	palms_pose(pose, w, _batter, Time.get_ticks_msec() * 0.001)


func visitor_pose(pose: ProceduralPose, w: float, t: float) -> void:
	var batter := clampf((pressure - BASE) / (SURGE.y - BASE), 0.0, 1.0) * 0.6
	palms_pose(pose, w, batter, t)


## Palms together before the chest, head bowed into the water; `batter`
## (0..1) crouches and shakes under a surge.
static func palms_pose(pose: ProceduralPose, w: float, batter: float, t: float) -> void:
	StoryPoses.post(pose, w * 0.55, Vector2.ZERO)
	for side in ["Left", "Right"]:
		var out := 1.0 if side == "Left" else -1.0
		pose.add_rotation(side + "Arm", Vector3.RIGHT, -18.0 * w)
		pose.add_rotation(side + "Arm", Vector3.BACK, 6.0 * out * w)
		pose.add_rotation(side + "ForeArm", Vector3.UP, 38.0 * out * w)
		pose.add_rotation(side + "ForeArm", Vector3.RIGHT, -52.0 * w)
		pose.add_rotation(side + "Hand", Vector3.BACK, -18.0 * out * w)
	pose.add_rotation("Neck", Vector3.RIGHT, 14.0 * w)
	pose.add_rotation("Head", Vector3.RIGHT, 8.0 * w)
	if batter > 0.01:
		var shake := sin(t * 45.0) * 2.5 * batter
		pose.add_rotation("Spine", Vector3.RIGHT, (6.0 * batter + shake) * w)
		pose.add_crouch(14.0 * batter * w)


func draw_gauge(canvas: Control, rect: Rect2, font: Font) -> void:
	# A horizontal bar: the water's pressure (a line) and the shell (a fill).
	var bar := Rect2(rect.position + Vector2(0, 20), Vector2(rect.size.x, 14))
	canvas.draw_rect(bar, UiStyle.COLOR_TRACK)
	var scale := bar.size.x / 1.3
	var holds := shell >= pressure
	var fill_col := Color(UiStyle.COLOR_AURA, 0.55) if holds else Color(UiStyle.COLOR_WARN, 0.6)
	canvas.draw_rect(Rect2(bar.position, Vector2(minf(shell, 1.3) * scale, bar.size.y)), fill_col)
	var px := bar.position.x + pressure * scale
	canvas.draw_line(Vector2(px, bar.position.y - 6), Vector2(px, bar.end.y + 6), Color(0.6, 0.85, 1.0), 3.0)
	# The sweet spot just above the water.
	canvas.draw_rect(Rect2(Vector2(px, bar.end.y + 3), Vector2(0.12 * scale, 3)), Color(UiStyle.COLOR_GOOD, 0.7))
	var warn := _surge_in > 0.0 and _surge_in < WARN
	var text := "the falls surge!" if (warn or pressure > BASE + 0.15) else ("the water batters through the shell" if not holds else "holding")
	canvas.draw_string(font, Vector2(rect.position.x, rect.position.y + 12), "water", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, Color(0.6, 0.85, 1.0))
	canvas.draw_string(font, Vector2(rect.position.x + 60, rect.position.y + 12), "shell", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, UiStyle.COLOR_AURA)
	canvas.draw_string(font, Vector2(rect.position.x, rect.end.y - 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, UiStyle.COLOR_WARN if (warn or not holds) else UiStyle.COLOR_DIM)
