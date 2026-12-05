extends EcCarrier
## Beam (Emission): a held ray of aura from the right palm. The right hand
## draws back beside the ribs while a knot of aura gathers in it (the left
## hand out front, sighting), then drives forward: the ray leaves the palm,
## grows out along the aim until it meets something, and is sustained while
## the input is held, the left hand clamped round the right forearm against
## the push. It sweeps after the aim at a limited rate (heavier aura turns
## slower), and frays with distance like any emitted aura: what it touches
## far off it touches weakly. Let go and the ray tears free of the palm and
## runs out along its line; the arm recoils.
##
## Whatever the ray rests on is reached every PULSE with dwell (first on the
## first touch). Without a held input (a trigger) it fires a short burst.
## Cost: a lump to open it and AP per second while it runs.

## A press shorter than this (s) is a tap: it runs its short automatic course.
const TAP_TIME := 0.25

enum State { IDLE, WIND, FIRE, END }

const WIND_TIME := 0.32
const END_TIME := 0.4
## WIND_TIME / END_TIME at this use's tempo (windup()): set as it begins.
var _wind_time := WIND_TIME
var _end_time := END_TIME
## Ray growth speed (m/s) and the fastest sweep (rad/s) at sweep 1.
const GROW_SPEED := 75.0
const TURN_MAX := 6.0
## AP to open the ray, and per second at width 0.5. RUN_COST 9 -> 5.5: a
## ray of Impact bites a third of a blow per second it rests on a body
## (HatsuEffects.DWELL_SHARE), so at 9 AP a second it did the least damage
## per AP of any carrier and was the worst Emission pick in the duel sim
## (carrier:beam -0.50).
const OPEN_COST := 6.0
const RUN_COST := 5.5
## Seconds a trigger-fired burst lasts.
const BURST_TIME := 0.7
const LINE_SHADER := preload("res://shaders/hatsu_manipulation_line.gdshader")
const SMOKE_SHADER := preload("res://shaders/hatsu_emission_trail.gdshader")
const GLOW_SHADER := preload("res://shaders/glow_point.gdshader")
const SEGMENTS := 24
## Glowing knots that run out along the ray (they keep it readable head-on,
## where a ribbon is edge-on to the eye).
const BEADS := 7

var _state := State.IDLE
var _t := 0.0
var _fire_time := 0.0
var _held := false
var _held_frames := 0
var _held_time := 0.0
var _direction := Vector3.FORWARD
var _origin := Vector3.ZERO
var _length := 0.0
var _end := Vector3.ZERO
var _end_normal := Vector3.UP
var _end_target: Node3D
var _end_hit := false
var _strength := 0.0
var _used := false
var _done := false
var _sound_clock := 0.0
var _burst_clock := 0.0
var _w := 0.0
var _w_wind := 0.0
var _w_fire := 0.0
var _kick := 0.0
var _tail := 0.0

var _orb: AuraShot
var _core: MeshInstance3D
var _smoke: MeshInstance3D
var _haze: MeshInstance3D
var _core_mat: ShaderMaterial
var _smoke_mat: ShaderMaterial
var _haze_mat: ShaderMaterial
var _shed: GPUParticles3D
var _shed_mat: ParticleProcessMaterial
var _splash: GPUParticles3D
var _splash_mat: ParticleProcessMaterial
var _end_glow: MeshInstance3D
var _end_glow_mat: ShaderMaterial
var _end_light: OmniLight3D
var _palm_light: OmniLight3D
var _detail: Node3D
var _detail_holder: Node3D
var _beads: Array[MeshInstance3D] = []
var _bead_mat: ShaderMaterial
var _bead_phase := 0.0


static func part_params() -> Array[Dictionary]:
	return [
		{"id": &"reach", "label": "Reach", "description": "How far the ray holds together before it frays to nothing.", "cost": 12.0, "default": 0.5},
		{"id": &"width", "label": "Width", "description": "How thick the ray is: easier to keep on someone, dearer to run.", "cost": 8.0, "default": 0.4},
		{"id": &"sweep", "label": "Sweep", "description": "How quickly the ray follows the aim.", "cost": 8.0, "default": 0.5},
		{"id": &"duration", "label": "Duration", "description": "How long it can be held before the palm gives out.", "cost": 10.0, "default": 0.5},
	]


func _ready() -> void:
	_build()


# --- Use ------------------------------------------------------------------------

func begin(_charge: float) -> void:
	if _state == State.FIRE:
		return
	if _state != State.IDLE and _state != State.END:
		return
	_used = true
	_state = State.WIND
	_wind_time = windup(WIND_TIME)
	_end_time = windup(END_TIME)
	_t = 0.0
	_held = true
	_held_frames = 0
	_held_time = 0.0
	_fire_time = 0.0
	_length = 0.0
	_dwell.clear()
	if is_instance_valid(_orb):
		_orb.discard()
	_orb = AuraShot.create(scene_root(), player, _power())
	_orb.tint = aura_tint()
	_orb.dress(property)
	_orb.hold_at(_palm_world(), 0.0)
	cast_flash(_palm_world(), 0.45)
	HatsuSfx.carrier(self, &"form")
	set_overlay(true)
	refresh_visibility()


func hold(delta: float) -> void:
	_held_frames += 1
	_held_time += delta


func release() -> void:
	_held = false
	if _held_time < TAP_TIME:
		# A tap: it runs as if a trigger had set it off.
		_held_frames = 0
	if _state == State.FIRE and _held_frames > 0:
		_stop()


func tick(delta: float) -> void:
	_t += delta
	keep_faded(delta)
	match _state:
		State.WIND:
			face(_aim_dir())
			if is_instance_valid(_orb):
				_orb.hold_at(_palm_world(), smoothstep(0.0, _wind_time, _t) * 0.7)
			if _t >= _wind_time:
				_open()
		State.FIRE:
			_fire_time += delta
			_step_fire(delta)
			var limit := _max_time() if _held_frames > 0 else BURST_TIME + 0.4 * param(&"duration")
			if (not _held and _held_frames > 0) or _fire_time >= limit or nen.aura.reserve <= 0.5:
				_stop()
		State.END:
			_tail = minf(1.0, _tail + delta / _end_time)
			_draw(delta)
			if _t >= _end_time:
				_state = State.IDLE
				_hide()
	if _state == State.IDLE and _w < 0.01:
		set_overlay(false)
		if _used and not _done:
			_done = true
			finished.emit()


func cancel() -> void:
	_state = State.IDLE
	if is_instance_valid(_orb):
		_orb.discard()
	_orb = null
	_hide()
	set_overlay(false)
	_w = 0.0


func is_active() -> bool:
	return _state != State.IDLE


func drain_per_second() -> float:
	if _state != State.FIRE:
		return 0.0
	return RUN_COST * lerpf(0.7, 1.5, param(&"width")) / maxf(sqrt(_power()), 0.5)


func status_text() -> String:
	match _state:
		State.WIND:
			return "Gathering the ray"
		State.FIRE:
			return "Beam · %.1f s" % maxf(0.0, _max_time() - _fire_time)
	return ""


## The ray's current far end and whether it rests on something (tests).
func beam_end() -> Vector3:
	return _end


func is_firing() -> bool:
	return _state == State.FIRE


func _concealable() -> Array[Node]:
	return [_orb] if is_instance_valid(_orb) else []


func _power() -> float:
	return clampf(potency, 0.05, 1.0)


func _max_time() -> float:
	return lerpf(1.5, 5.0, param(&"duration")) * clampf(potency, 0.5, 1.4)


## Metres over which the ray loses half its strength.
func _half_reach() -> float:
	return AuraShotModel.half_distance(_power()) * lerpf(0.55, 1.3, param(&"reach"))


func _max_length() -> float:
	return _half_reach() * log(1.0 / AuraShotModel.FIZZLE_BELOW) / log(2.0)


func _radius() -> float:
	return lerpf(0.05, 0.16, param(&"width"))


# --- Firing -----------------------------------------------------------------------

func _open() -> void:
	_state = State.FIRE
	_t = 0.0
	_fire_time = 0.0
	_tail = 0.0
	_origin = _palm_world()
	_direction = _aim_dir()
	_length = 0.0
	nen.aura.spend(OPEN_COST * lerpf(0.8, 1.3, param(&"width")))
	_set_visible(true)
	_shed.emitting = true
	_core_mat.set_shader_parameter("energy", 2.4)
	HatsuSfx.carrier(self, &"open", _origin)
	player.camera_rig.add_trauma(0.22)
	player.camera_rig.kick_fov(4.0)
	player.velocity += -Vector3(_direction.x, 0.0, _direction.z).normalized() * 1.6 * HatsuProperty.impact_scale(property)
	_kick = 1.0


func _stop() -> void:
	if _state != State.FIRE:
		return
	_state = State.END
	_t = 0.0
	_tail = 0.0
	_shed.emitting = false
	_splash.emitting = false
	if is_instance_valid(_orb):
		_orb.dissipate()
	_orb = null
	_dwell.clear()
	HatsuSfx.carrier(self, &"end", _origin)
	player.camera_rig.add_trauma(0.1)
	_kick = 0.6


func _step_fire(delta: float) -> void:
	_origin = _palm_world()
	var want := _aim_dir()
	var turn := TURN_MAX * lerpf(0.15, 1.0, param(&"sweep")) * HatsuProperty.speed_scale(property)
	var angle := _direction.angle_to(want)
	if angle > 0.0001:
		_direction = _direction.slerp(want, minf(1.0, turn * delta / angle)).normalized()
	face(_direction)
	var reach_max := _max_length()
	_length = minf(_length + GROW_SPEED * HatsuProperty.speed_scale(property) * delta, reach_max)
	var hit := _cast(_length)
	_end_hit = not hit.is_empty()
	if _end_hit:
		_end = hit.point
		_end_normal = hit.normal
		_length = _origin.distance_to(_end)
		_end_target = contact_target_of(hit.collider)
	else:
		_end = _origin + _direction * _length
		_end_normal = -_direction
		_end_target = null
	var ramp := smoothstep(0.0, 0.12, _fire_time)
	_strength = AuraShotModel.retention(_length * AuraShotModel.half_distance(_power()) / maxf(_half_reach(), 0.01), _power()) * ramp
	if is_instance_valid(_orb):
		_orb.hold_at(_origin, 0.55 + 0.1 * sin(_fire_time * 31.0))
	if pulse_due(delta):
		if _end_target and _end_hit:
			touch(_end_target, _end, _end_normal, _direction, _strength, hit.collider, hit.shape)
		end_pulse()
	_burst_clock -= delta
	if _end_hit and _burst_clock <= 0.0 and seen():
		_burst_clock = 0.35
		AuraShotBurst.spawn(scene_root(), _end, _end_normal, 0.35 + 0.35 * param(&"width"),
			AuraShotBurst.Kind.TARGET if _end_target else AuraShotBurst.Kind.SURFACE, 0.35 + 0.4 * _strength, aura_tint())
	_sound_clock -= delta
	if _sound_clock <= 0.0:
		_sound_clock = 0.3
		if _end_hit:
			HatsuSfx.carrier(self, &"contact", _end, _strength, 0.95 + 0.1 * randf())
	HatsuSfx.carrier_loop(self, 0.55 + 0.45 * _strength, 0.9 + 0.15 * smoothstep(0.0, 0.12, _fire_time), _origin)
	player.camera_rig.add_trauma(0.035 * delta * 60.0 * (0.5 + 0.5 * param(&"width")))
	_draw(delta)


## A swept sphere of the ray's half-radius from the palm along the ray.
func _cast(length: float) -> Dictionary:
	var sphere := SphereShape3D.new()
	sphere.radius = maxf(_radius() * 0.6, 0.03)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, _origin)
	query.motion = _direction * length
	query.exclude = [player.get_rid()]
	var space := get_world_3d().direct_space_state
	var fractions := space.cast_motion(query)
	if fractions.is_empty() or fractions[1] >= 1.0:
		return {}
	var at := _origin + query.motion * fractions[1]
	query.transform = Transform3D(Basis.IDENTITY, at)
	query.motion = Vector3.ZERO
	var info := space.get_rest_info(query)
	if info.is_empty():
		var hits := space.intersect_shape(query, 4)
		if hits.is_empty():
			return {}
		return {"point": at, "normal": -_direction, "collider": hits[0].collider, "shape": hits[0].shape}
	return {"point": info.point, "normal": info.normal, "collider": instance_from_id(info.collider_id),
		"shape": info.shape}


func _aim_dir() -> Vector3:
	return aim_direction(_palm_world())


## Just ahead of the right palm (the knuckles of the posed hand).
func _palm_world() -> Vector3:
	var pose: ProceduralPose = player.animator.pose
	var skeleton := pose.get_skeleton()
	if skeleton == null or not pose.fists_ready:
		return player.global_position + Vector3.UP * 1.35 + player.visual.global_basis.z * 0.6
	var xf := skeleton.get_global_transform_interpolated()
	var forward := _direction if _state == State.FIRE else xf.basis.z.normalized()
	return xf * pose.fists[1] + forward * 0.07


# --- Look ---------------------------------------------------------------------------

## Colours (HatsuTint, the move's colour): the ray's line burns near white
## with a breath of the colour (core), the smoke round it carries the colour,
## the outer haze and the light it throws are paler (haze). dress() applies
## the property's temper first; the shade each layer wants is set after it.
func _build() -> void:
	var noise := _noise()
	var tint := aura_tint()
	_core_mat = ShaderMaterial.new()
	_core_mat.shader = LINE_SHADER
	_core_mat.set_shader_parameter("energy", 2.4)
	_core_mat.render_priority = 3
	dress(_core_mat)
	_core_mat.set_shader_parameter("tint", HatsuTint.core(tint))
	_smoke_mat = ShaderMaterial.new()
	_smoke_mat.shader = SMOKE_SHADER
	_smoke_mat.set_shader_parameter("noise_tex", noise)
	_smoke_mat.set_shader_parameter("energy", 1.35)
	_smoke_mat.render_priority = 2
	dress(_smoke_mat)
	_smoke_mat.set_shader_parameter("color", tint)
	_haze_mat = ShaderMaterial.new()
	_haze_mat.shader = SMOKE_SHADER
	_haze_mat.set_shader_parameter("noise_tex", noise)
	_haze_mat.set_shader_parameter("color", HatsuTint.haze(tint))
	_haze_mat.set_shader_parameter("energy", 0.9)
	_haze_mat.render_priority = 1
	_haze = EcRibbon.instance(self, _haze_mat)
	_smoke = EcRibbon.instance(self, _smoke_mat)
	_core = EcRibbon.instance(self, _core_mat)

	# Smoke shed off the length of the ray, drifting up and away.
	_shed_mat = ParticleProcessMaterial.new()
	_shed_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_shed_mat.emission_box_extents = Vector3(0.05, 0.05, 1.0)
	_shed_mat.direction = Vector3.UP
	_shed_mat.spread = 180.0
	_shed_mat.initial_velocity_min = 0.2
	_shed_mat.initial_velocity_max = 0.8
	_shed_mat.gravity = Vector3(0, 0.7, 0)
	_shed_mat.damping_min = 0.8
	_shed_mat.damping_max = 1.5
	_shed_mat.scale_min = 0.7
	_shed_mat.scale_max = 1.6
	_shed_mat.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.4), Vector2(0.3, 1.0), Vector2(1, 1.6)])
	_shed_mat.color = Color(HatsuTint.haze(tint), 0.3)
	_shed_mat.color_ramp = AuraVisual.fade_ramp()
	_shed_mat.turbulence_enabled = true
	_shed_mat.turbulence_noise_strength = 1.4
	_shed_mat.turbulence_noise_scale = 2.0
	_shed_mat.turbulence_influence_min = 0.05
	_shed_mat.turbulence_influence_max = 0.15
	_shed = GPUParticles3D.new()
	_shed.amount = 160
	_shed.lifetime = 0.9
	_shed.local_coords = false
	_shed.emitting = false
	_shed.process_material = _shed_mat
	_shed.draw_pass_1 = AuraVisual.particle_quad(0.2, 1.3)
	_shed.visibility_aabb = AABB(Vector3(-4, -4, -40), Vector3(8, 8, 80))
	_shed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shed.top_level = true
	add_child(_shed)

	# Spray where the ray meets something, thrown back along the surface.
	_splash_mat = ParticleProcessMaterial.new()
	_splash_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_splash_mat.emission_sphere_radius = 0.08
	_splash_mat.direction = Vector3.UP
	_splash_mat.spread = 70.0
	_splash_mat.initial_velocity_min = 1.2
	_splash_mat.initial_velocity_max = 3.2
	_splash_mat.gravity = Vector3(0, 0.4, 0)
	_splash_mat.damping_min = 3.0
	_splash_mat.damping_max = 5.0
	_splash_mat.scale_min = 0.6
	_splash_mat.scale_max = 1.4
	_splash_mat.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.3), Vector2(0.3, 1.0), Vector2(1, 1.8)])
	_splash_mat.color = Color(tint, 0.45)
	_splash_mat.color_ramp = AuraVisual.fade_ramp()
	_splash = GPUParticles3D.new()
	_splash.amount = 70
	_splash.lifetime = 0.55
	_splash.local_coords = false
	_splash.emitting = false
	_splash.process_material = _splash_mat
	_splash.draw_pass_1 = AuraVisual.particle_quad(0.24, 1.5)
	_splash.visibility_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash.top_level = true
	add_child(_splash)

	_end_glow_mat = ShaderMaterial.new()
	_end_glow_mat.shader = GLOW_SHADER
	_end_glow_mat.set_shader_parameter("color", HatsuTint.rim(tint))
	_end_glow_mat.set_shader_parameter("noise_tex", noise)
	_end_glow_mat.set_shader_parameter("energy", 2.6)
	_end_glow_mat.set_shader_parameter("core", 0.14)
	_end_glow_mat.set_shader_parameter("halo", 0.45)
	_end_glow_mat.set_shader_parameter("roil", 0.9)
	_end_glow_mat.set_shader_parameter("pull", 0.25)
	_end_glow_mat.render_priority = 4
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.0
	_end_glow = MeshInstance3D.new()
	_end_glow.mesh = quad
	_end_glow.material_override = _end_glow_mat
	_end_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_end_glow.top_level = true
	add_child(_end_glow)

	_bead_mat = _end_glow_mat.duplicate() as ShaderMaterial
	_bead_mat.set_shader_parameter("color", HatsuTint.core(tint))
	_bead_mat.set_shader_parameter("core", 0.22)
	_bead_mat.set_shader_parameter("halo", 0.3)
	_bead_mat.set_shader_parameter("energy", 2.0)
	_bead_mat.set_shader_parameter("pull", 0.1)
	_bead_mat.render_priority = 4
	for i in BEADS:
		var bead := MeshInstance3D.new()
		bead.mesh = quad
		bead.material_override = _bead_mat
		bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bead.top_level = true
		add_child(bead)
		_beads.append(bead)

	_end_light = OmniLight3D.new()
	_end_light.light_color = HatsuTint.haze(tint)
	_end_light.omni_range = 3.0
	_end_light.omni_attenuation = 1.3
	_end_light.top_level = true
	add_child(_end_light)
	_palm_light = OmniLight3D.new()
	_palm_light.light_color = HatsuTint.haze(tint)
	_palm_light.omni_range = 2.2
	_palm_light.omni_attenuation = 1.4
	_palm_light.top_level = true
	add_child(_palm_light)
	_detail_holder = Node3D.new()
	_detail_holder.top_level = true
	add_child(_detail_holder)
	_detail = detail(_detail_holder, _radius() * 2.0)
	_hide()


func _set_visible(on: bool) -> void:
	for node: Node3D in [_core, _smoke, _haze, _end_glow, _detail_holder]:
		node.visible = on
	for bead in _beads:
		bead.visible = on
	# Lights stay dark while In hides the ray.
	var lit := on and visibility() >= 0.35
	_end_light.visible = lit
	_palm_light.visible = lit


func _hide() -> void:
	_set_visible(false)
	if _shed:
		_shed.emitting = false
		_splash.emitting = false
	for mi: MeshInstance3D in [_core, _smoke, _haze]:
		if mi:
			(mi.mesh as ImmediateMesh).clear_surfaces()


## The ray as drawn: a thin hot core with flowing beads, a smoke sheath that
## frays toward the far end, a wide faint haze; shed smoke and a splash.
func _draw(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var r := _radius()
	var start_u := 0.0
	var fading := 1.0
	if _state == State.END:
		# Torn free of the palm, the ray runs out along its line and thins.
		start_u = smoothstep(0.0, 1.0, _tail)
		fading = 1.0 - smoothstep(0.3, 1.0, _tail)
	var opening := smoothstep(0.0, 0.1, _fire_time) if _state == State.FIRE else 1.0
	var flicker := 0.92 + 0.08 * sin(Time.get_ticks_msec() * 0.047)
	# In and mist: EcCarrier._fade_tree already fades every mesh under the
	# carrier (ribbons, beads, the end glow) through instance transparency, so
	# only the lights take `seen` here (fading the ribbons again doubled it).
	var seen := visibility()
	var points := PackedVector3Array()
	var core_w := PackedFloat32Array()
	var smoke_w := PackedFloat32Array()
	var haze_w := PackedFloat32Array()
	var core_a := PackedFloat32Array()
	var smoke_a := PackedFloat32Array()
	var haze_a := PackedFloat32Array()
	var length := _origin.distance_to(_end)
	var t := Time.get_ticks_msec() * 0.001
	for i in SEGMENTS + 1:
		var u := lerpf(start_u, 1.0, float(i) / SEGMENTS)
		var d := u * length
		# A slight writhe along the ray, stronger far out where it frays.
		var side := _direction.cross(Vector3.UP)
		if side.length_squared() < 0.001:
			side = Vector3.RIGHT
		side = side.normalized()
		var up := side.cross(_direction).normalized()
		var wob := r * 0.35 * u * (sin(d * 2.3 - t * 9.0) * side + cos(d * 1.7 - t * 7.0) * up)
		points.append(_origin + _direction * d + wob)
		var keep := AuraShotModel.retention(d * AuraShotModel.half_distance(_power()) / maxf(_half_reach(), 0.01), _power())
		var swell := 1.0 + 0.6 * (1.0 - keep) # it loosens as it frays
		var mouth := 1.0 + 0.8 * pow(1.0 - u, 6.0) # flares off the palm
		core_w.append(r * 0.55 * opening * mouth * flicker * lerpf(0.5, 1.0, keep))
		smoke_w.append(r * 1.6 * mouth * swell * opening)
		haze_w.append(r * 3.4 * swell * opening)
		var end_soft := 1.0 - smoothstep(0.93, 1.0, float(i) / SEGMENTS) * (0.0 if _end_hit else 0.8)
		core_a.append(clampf(keep * 1.4, 0.0, 1.0) * fading * end_soft)
		smoke_a.append(lerpf(0.25, 0.85, keep) * fading * end_soft)
		haze_a.append(0.22 * lerpf(0.4, 1.0, keep) * fading * end_soft)
	for mi: MeshInstance3D in [_core, _smoke, _haze]:
		(mi.mesh as ImmediateMesh).clear_surfaces()
	EcRibbon.strip(_haze.mesh, _haze_mat, points, haze_w, haze_a, eye, EcRibbon.Layout.ALONG_X)
	EcRibbon.strip(_smoke.mesh, _smoke_mat, points, smoke_w, smoke_a, eye, EcRibbon.Layout.ALONG_X)
	EcRibbon.strip(_core.mesh, _core_mat, points, core_w, core_a, eye, EcRibbon.Layout.ALONG_Y,
		Vector2(3.0, (1.0 - opening) * 1.5))
	# Shed smoke along the ray.
	var mid := _origin.lerp(_end, 0.5)
	_shed.global_transform = Transform3D(Basis.looking_at(_direction, Vector3.UP if absf(_direction.y) < 0.95 else Vector3.RIGHT), mid)
	_shed_mat.emission_box_extents = Vector3(r * 1.2, r * 1.2, length * 0.5)
	_shed.amount_ratio = clampf(length / 18.0, 0.25, 1.0)
	# The far end: a splash and a glow on what it meets.
	_splash.emitting = _state == State.FIRE and _end_hit
	_splash.global_transform = Transform3D(_basis_up(_end_normal), _end + _end_normal * 0.04)
	_end_glow.visible = _end_hit or _state == State.FIRE
	_end_glow.global_position = _end
	_end_glow.scale = Vector3.ONE * r * (3.2 if _end_hit else 1.6)
	_end_glow_mat.set_shader_parameter("strength", (0.4 + 0.6 * _strength) * fading)
	# Beads stream out from the palm and dim as the ray frays.
	var bead_from := start_u * length
	var span := length - bead_from
	_bead_mat.set_shader_parameter("strength", 0.55 * fading * opening * flicker)
	_bead_phase = fposmod(_bead_phase + delta * 14.0 / maxf(span, 4.0), 1.0)
	for k in _beads.size():
		var u := fposmod(float(k) / _beads.size() + _bead_phase, 1.0)
		var d := bead_from + u * span
		var keep := AuraShotModel.retention(d * AuraShotModel.half_distance(_power()) / maxf(_half_reach(), 0.01), _power())
		var bead := _beads[k]
		bead.visible = span > 0.3 and (_state == State.FIRE or _state == State.END)
		bead.global_position = _origin + _direction * d
		bead.scale = Vector3.ONE * r * lerpf(0.6, 1.5, keep) * (1.0 - 0.6 * u * u)
	var lit := seen >= 0.35
	_end_light.global_position = _end + _end_normal * 0.25
	_end_light.light_energy = (1.2 + 1.6 * _strength) * fading * seen * (1.0 if _end_hit else 0.4)
	_palm_light.global_position = _origin
	_palm_light.light_energy = 1.8 * fading * seen * opening
	_end_light.visible = lit and _end_glow.visible
	_palm_light.visible = lit
	_detail_holder.global_transform = Transform3D(Basis.looking_at(_direction, Vector3.UP if absf(_direction.y) < 0.95 else Vector3.RIGHT), _origin.lerp(_end, 0.35))


static func _basis_up(n: Vector3) -> Basis:
	var y := n.normalized() if n.length_squared() > 0.0001 else Vector3.UP
	var x := y.cross(Vector3.FORWARD)
	if x.length_squared() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, y, x.cross(y)).orthonormalized()


func _noise() -> Texture3D:
	var visual := player.get_node_or_null(^"AuraVisual") as AuraVisual
	if visual and visual.noise:
		return visual.noise
	var fallback := NoiseTexture3D.new()
	fallback.width = 32
	fallback.height = 32
	fallback.depth = 32
	fallback.seamless = true
	fallback.noise = FastNoiseLite.new()
	return fallback


# --- Pose ----------------------------------------------------------------------------

## Wind: the right hand drawn back beside the ribs, palm forward, the torso
## turned away; the left hand out front, sighting. Fire: the right arm driven
## out along the ray, palm open to it, fingers up; the left hand clamps the
## right forearm; the body leans into the push and settles low. End: the arm
## kicks up and back as the ray tears free, then everything eases out.
func _pose_layer(pose: ProceduralPose, delta: float) -> void:
	var wind_t := 1.0 if _state == State.WIND else 0.0
	var fire_t := 1.0 if _state == State.FIRE else 0.0
	var on := _state != State.IDLE
	_w = lerpf(_w, 1.0 if on else 0.0, 1.0 - exp(-(12.0 if on else 7.0) * delta))
	_w_wind = lerpf(_w_wind, wind_t, 1.0 - exp(-14.0 * delta))
	_w_fire = lerpf(_w_fire, fire_t, 1.0 - exp(-(26.0 if fire_t > 0.5 else 8.0) * delta))
	_kick = maxf(0.0, _kick - delta * 3.2)
	if _w < 0.002:
		return
	var limb := ik(pose)
	if limb == null:
		return
	var unit := skeleton_unit(limb)
	var w := smoothstep(0.0, 1.0, _w)
	var aim := limb.dir_to_skeleton(_direction if _state != State.WIND else _aim_dir())
	var r_root := limb.root_position(LimbIK.Limb.RIGHT_ARM)
	var l_root := limb.root_position(LimbIK.Limb.LEFT_ARM)
	var reach := limb.length(LimbIK.Limb.RIGHT_ARM)
	var ww := _w_wind
	var wf := _w_fire
	var shudder := 0.012 * unit * wf * sin(Time.get_ticks_msec() * 0.09) * (0.6 + 0.4 * param(&"width"))
	var kick := _kick * (1.0 - wf * 0.5)

	# Right arm: drawn back (wind) -> driven along the ray (fire).
	var back := r_root + Vector3(0.06, -0.3, -0.02) * unit
	var out := r_root + aim * reach * 0.93 + Vector3(0, shudder, 0) + Vector3(0, 0.06, -0.05) * unit * kick
	var r_rest := r_root + Vector3(0.12, -0.42, 0.18) * unit
	var r_goal := r_rest.lerp(back, ww).lerp(out, wf)
	var r_fingers := (Vector3.UP * 0.9 + aim * 0.35).normalized().lerp(Vector3(0, 0.3, 1).normalized(), ww)
	var r_palm := aim.lerp(Vector3(-0.3, 0.2, 1).normalized(), ww)
	arm_to(pose, 1, r_goal, Vector3(-0.6, -1.0, -0.3), w, r_fingers, r_palm, lerpf(-8.0, 18.0, ww))

	# Left arm: sighting out front (wind) -> clamped round the right forearm.
	var sight := l_root + (aim * 0.75 + Vector3(-0.15, 0.05, 0)).normalized() * reach * 0.8
	var forearm := r_root.lerp(out, 0.62) + Vector3(0.0, -0.05, 0.0) * unit
	var l_rest := l_root + Vector3(-0.1, -0.42, 0.2) * unit
	var l_goal := l_rest.lerp(sight, ww).lerp(forearm, wf)
	var l_fingers := Vector3(-1, 0.1, 0.4).normalized().lerp((Vector3.UP + aim).normalized(), ww)
	var l_palm := Vector3(0, 1, 0).lerp(aim, ww)
	arm_to(pose, 0, l_goal, Vector3(1.0, -0.8, -0.2), w, l_fingers, l_palm, lerpf(10.0, 55.0, wf))

	# Body: wound away from the aim, then leaning in, braced low.
	var pitch := rad_to_deg(asin(clampf(aim.y, -1.0, 1.0)))
	pose.add_rotation("Spine1", Vector3.UP, (-22.0 * ww + 10.0 * wf) * w)
	pose.add_rotation("Spine2", Vector3.UP, (-14.0 * ww + 6.0 * wf) * w)
	pose.add_rotation("Spine", Vector3.RIGHT, (3.0 * ww + 8.0 * wf - 6.0 * kick) * w)
	pose.add_rotation("Neck", Vector3.RIGHT, (-pitch * 0.4 + 4.0 * ww) * w)
	pose.add_rotation("Neck", Vector3.UP, (16.0 * ww - 6.0 * wf) * w)
	pose.add_crouch((8.0 * ww + 14.0 * wf + 4.0 * kick) * w)
