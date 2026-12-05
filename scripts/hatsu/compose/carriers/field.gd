extends EcCarrier
## Field (Emission): aura let out to fill a zone and held there. Close by
## (anchor low) the right hand rises, then slams palm-down to the ground and
## the field blooms from it round the user, moving with them; far (anchor
## high) the hand sweeps out underhand and a seed of aura arcs to where the
## aim falls, and the field blooms where it lands. A pale dome of smoke, a
## ring of smoke circling its rim along the ground, slow wisps rising inside.
##
## Everything inside is reached every PULSE with its dwell (first on entry),
## more strongly toward the centre. It lasts its duration, then thins and
## rises away; using the move again closes it early. Cost: a lump to open it
## (bigger is dearer) and AP per second while it stands.

enum State { IDLE, CAST, SEED, OPEN, CLOSE }

const CAST_TIME := 0.42
## When in the cast the palm meets the ground / the seed leaves the hand.
const SLAM_AT := 0.3
## CAST_TIME / SLAM_AT at this use's tempo (windup()): set as it begins.
var _cast_time := CAST_TIME
var _slam_at := SLAM_AT
const SEED_TIME := 0.5
const GROW_TIME := 0.45
const CLOSE_TIME := 0.7
const HEIGHT := 3.2
const FIELD_SHADER := preload("res://shaders/en_field.gdshader")
const RING_SHADER := preload("res://shaders/ground_ring.gdshader")
const GLOW_SHADER := preload("res://shaders/glow_point.gdshader")
## Farthest a field can be set down (m).
const THROW_RANGE := 11.0

var _state := State.IDLE
var _t := 0.0
var _life := 0.0
var _radius := 0.0
var _centre := Vector3.ZERO
var _seed_from := Vector3.ZERO
var _anchored := false
var _used := false
var _done := false
var _w := 0.0
var _slam := 0.0
var _hum_clock := 0.0

var _dome: MeshInstance3D
var _dome_mat: ShaderMaterial
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _rim: GPUParticles3D
var _rim_mat: ParticleProcessMaterial
var _inside: GPUParticles3D
var _inside_mat: ParticleProcessMaterial
var _seed: MeshInstance3D
var _seed_mat: ShaderMaterial
var _light: OmniLight3D
var _root: Node3D
var _detail: Node3D


static func part_params() -> Array[Dictionary]:
	return [
		{"id": &"radius", "label": "Radius", "description": "How far the zone reaches.", "cost": 14.0, "default": 0.4},
		{"id": &"duration", "label": "Duration", "description": "How long it stands.", "cost": 10.0, "default": 0.5},
		{"id": &"anchor", "label": "Anchor", "description": "Low: round you, moving with you. High: thrown down where you aim.", "cost": 6.0, "default": 0.2},
	]


func _ready() -> void:
	_build()


func _full_radius() -> float:
	return lerpf(2.0, 6.5, param(&"radius")) * clampf(0.6 + 0.4 * potency, 0.5, 1.3)


func _duration() -> float:
	return lerpf(3.0, 10.0, param(&"duration")) * clampf(potency, 0.5, 1.4)


# --- Use ------------------------------------------------------------------------

func begin(_charge: float) -> void:
	if _state == State.OPEN:
		_close()
		return
	if _state != State.IDLE:
		return
	_used = true
	_anchored = param(&"anchor") >= 0.5
	_state = State.CAST
	_cast_time = windup(CAST_TIME)
	_slam_at = windup(SLAM_AT)
	_t = 0.0
	_radius = 0.0
	_dwell.clear()
	nen.aura.spend(5.0 + 1.6 * _full_radius())
	if _anchored:
		var hit := aim_hit(THROW_RANGE + 6.0)
		var at: Vector3 = hit.position if not hit.is_empty() else player.global_position + player.visual.global_basis.z * 5.0
		var flat := at - player.global_position
		flat.y = 0.0
		if flat.length() > THROW_RANGE:
			at = player.global_position + flat.normalized() * THROW_RANGE + Vector3.UP * (at.y - player.global_position.y)
		_centre = _ground(at)
		face(_centre - player.global_position)
	else:
		_centre = _ground(player.global_position)
	# The tell: the hands flash in the field's colour as it is cast.
	cast_flash(player.global_position + Vector3.UP * 1.15 + player.visual.global_basis.z * 0.35, 0.55)
	HatsuSfx.carrier(self, &"form")
	set_overlay(true)


func tick(delta: float) -> void:
	_t += delta
	keep_faded(delta)
	match _state:
		State.CAST:
			if _anchored:
				face(_centre - player.global_position)
			if _t >= _slam_at and _t - delta < _slam_at:
				if _anchored:
					_throw_seed()
				else:
					_bloom()
			if _t >= _cast_time and _state == State.CAST:
				pass
		State.SEED:
			var u := clampf(_t / SEED_TIME, 0.0, 1.0)
			var p := _seed_from.lerp(_centre, u) + Vector3.UP * sin(PI * u) * 1.6
			_seed.global_position = p
			_seed_mat.set_shader_parameter("strength", 1.0 - 0.3 * u)
			if u >= 1.0:
				_seed.visible = false
				_bloom()
		State.OPEN:
			_life += delta
			if not _anchored:
				_centre = _ground(player.global_position)
			var grow := clampf(_life / GROW_TIME, 0.0, 1.0)
			_radius = _full_radius() * (1.0 - pow(1.0 - grow, 3.0))
			_dome_mat.set_shader_parameter("growth", 1.0 - grow)
			_ring_mat.set_shader_parameter("progress", minf(1.0, _life / (GROW_TIME * 1.6)))
			if pulse_due(delta):
				_reach_inside()
				end_pulse()
			_hum_clock -= delta
			if _hum_clock <= 0.0:
				_hum_clock = 1.1
				if not _dwell.is_empty():
					HatsuSfx.carrier(self, &"contact", _centre + Vector3.UP)
			HatsuSfx.carrier_loop(self, 0.4 + 0.6 * clampf(_life / GROW_TIME, 0.0, 1.0), 1.1 - 0.15 * _radius / maxf(_full_radius(), 0.1), _centre + Vector3.UP)
			if _life >= _duration() or nen.aura.reserve <= 0.5:
				_close()
		State.CLOSE:
			var u := clampf(_t / CLOSE_TIME, 0.0, 1.0)
			_radius = _full_radius() * (1.0 + 0.15 * u)
			_dome_mat.set_shader_parameter("strength", 1.0 - u)
			if u >= 1.0:
				_state = State.IDLE
				_root.visible = false
				_rim.emitting = false
				_inside.emitting = false
	_place()
	if _state == State.IDLE and _w < 0.01:
		set_overlay(false)
		if _used and not _done:
			_done = true
			finished.emit()


func cancel() -> void:
	_state = State.IDLE
	if _root:
		_root.visible = false
		_rim.emitting = false
		_inside.emitting = false
		_seed.visible = false
	set_overlay(false)
	_w = 0.0


func is_active() -> bool:
	return _state != State.IDLE


func drain_per_second() -> float:
	if _state != State.OPEN:
		return 0.0
	return (1.2 + 0.45 * _full_radius()) / clampf(potency, 0.5, 1.2)


func status_text() -> String:
	match _state:
		State.CAST, State.SEED:
			return "Opening the field"
		State.OPEN:
			return "Field · %.1f s" % maxf(0.0, _duration() - _life)
		State.CLOSE:
			return "Field closing"
	return ""


## The zone now: centre on the ground and radius (tests).
func zone() -> Dictionary:
	return {"centre": _centre, "radius": _radius, "open": _state == State.OPEN}


func _concealable() -> Array[Node]:
	return []


# --- Field ------------------------------------------------------------------------

func _throw_seed() -> void:
	_state = State.SEED
	_t = 0.0
	var pose: ProceduralPose = player.animator.pose
	var skeleton := pose.get_skeleton()
	_seed_from = skeleton.get_global_transform_interpolated() * pose.fists[1] if skeleton and pose.fists_ready \
		else player.global_position + Vector3.UP * 1.0
	_seed.visible = true
	_seed.global_position = _seed_from
	HatsuSfx.carrier(self, &"throw")


func _bloom() -> void:
	_state = State.OPEN
	_t = 0.0
	_life = 0.0
	_root.visible = true
	_dome_mat.set_shader_parameter("strength", 1.0)
	_rim.restart()
	_rim.emitting = true
	_inside.emitting = true
	_slam = 1.0
	HatsuSfx.carrier(self, &"open", _centre + Vector3.UP * 0.5)
	var dist: float = player.camera_rig.camera.global_position.distance_to(_centre) if player.camera_rig.camera else 8.0
	player.camera_rig.add_trauma(clampf(0.35 - dist / 50.0, 0.08, 0.3))
	if seen():
		AuraShotBurst.spawn(scene_root(), _centre + Vector3.UP * 0.03, Vector3.UP, 0.8, AuraShotBurst.Kind.SURFACE, 0.8, aura_tint())
	refresh_visibility()


func _close() -> void:
	if _state != State.OPEN:
		return
	_state = State.CLOSE
	_t = 0.0
	_rim.emitting = false
	_inside.emitting = false
	_dwell.clear()
	seen_puff(scene_root(), _centre + Vector3.UP * 0.6, _radius * 0.6, 24, 1.4, 0.8, 0.3, HatsuTint.haze(aura_tint()))
	HatsuSfx.carrier(self, &"end", _centre + Vector3.UP)


func _reach_inside() -> void:
	var cylinder := CylinderShape3D.new()
	cylinder.radius = maxf(_radius, 0.1)
	cylinder.height = HEIGHT
	for found in overlaps(cylinder, Transform3D(Basis.IDENTITY, _centre + Vector3.UP * HEIGHT * 0.5), 32):
		var target: Node3D = found.target
		var at := aim_point_of(target)
		var flat := at - _centre
		flat.y = 0.0
		var depth := 1.0 - clampf(flat.length() / maxf(_radius, 0.1), 0.0, 1.0)
		var out := flat.normalized() if flat.length_squared() > 0.0001 else Vector3.UP
		touch(target, at, -out, out, lerpf(0.5, 1.0, depth), found.collider, found.shape)


## The walkable ground under `at` (or `at` itself if there is none near).
func _ground(at: Vector3) -> Vector3:
	var hit := ray(at + Vector3.UP * 1.0, at + Vector3.DOWN * 4.0)
	return hit.position if not hit.is_empty() else at


func _place() -> void:
	if not _root.visible:
		return
	_root.global_position = _centre
	var r := maxf(_radius, 0.01)
	_dome.scale = Vector3(r, r * 0.85, r)
	_dome_mat.set_shader_parameter("radius", r)
	_ring.scale = Vector3.ONE * _full_radius() * 1.25
	_rim_mat.emission_ring_radius = r
	_rim_mat.emission_ring_inner_radius = r * 0.88
	_inside_mat.emission_ring_radius = r * 0.85
	_light.light_energy = 0.9 * (1.0 - clampf(_t / CLOSE_TIME, 0.0, 1.0) if _state == State.CLOSE else 1.0)
	_light.omni_range = r * 1.2


# --- Look ---------------------------------------------------------------------------

## Colours (HatsuTint, the move's colour): the dome's churning smoke and its
## ground ring carry the colour, the rim smoke and the wisps inside are paler
## (haze), the seed a thrown field rides on burns near white (core).
func _build() -> void:
	var noise := _noise()
	var tint := aura_tint()
	_root = Node3D.new()
	_root.top_level = true
	_root.visible = false
	add_child(_root)

	_dome_mat = ShaderMaterial.new()
	_dome_mat.shader = FIELD_SHADER
	_dome_mat.set_shader_parameter("noise_tex", noise)
	# Smoke more than glass: the shell's body is churning haze, its rim soft.
	_dome_mat.set_shader_parameter("base_glow", 0.01)
	_dome_mat.set_shader_parameter("smoke_glow", 0.095)
	_dome_mat.set_shader_parameter("ripple_glow", 0.04)
	_dome_mat.set_shader_parameter("edge_glow", 0.3)
	_dome_mat.set_shader_parameter("contact_glow", 1.1)
	_dome_mat.set_shader_parameter("contact_width", 0.4)
	dress(_dome_mat)
	_dome_mat.set_shader_parameter("color", tint)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	_dome = MeshInstance3D.new()
	_dome.mesh = sphere
	_dome.material_override = _dome_mat
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(_dome)

	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = RING_SHADER
	_ring_mat.set_shader_parameter("color", HatsuTint.rim(tint))
	_ring_mat.set_shader_parameter("energy", 2.2)
	_ring_mat.set_shader_parameter("width", 0.06)
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	_ring = MeshInstance3D.new()
	_ring.mesh = plane
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position = Vector3.UP * 0.03
	_root.add_child(_ring)

	# Smoke circling the rim, low along the ground.
	_rim_mat = ParticleProcessMaterial.new()
	_rim_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_rim_mat.emission_ring_axis = Vector3.UP
	_rim_mat.emission_ring_height = 0.15
	_rim_mat.emission_ring_radius = 2.0
	_rim_mat.emission_ring_inner_radius = 1.8
	_rim_mat.direction = Vector3.UP
	_rim_mat.spread = 25.0
	_rim_mat.initial_velocity_min = 0.1
	_rim_mat.initial_velocity_max = 0.75
	_rim_mat.orbit_velocity_min = 0.04
	_rim_mat.orbit_velocity_max = 0.09
	_rim_mat.gravity = Vector3(0, 0.25, 0)
	_rim_mat.damping_min = 0.5
	_rim_mat.damping_max = 1.0
	_rim_mat.scale_min = 0.9
	_rim_mat.scale_max = 2.6
	_rim_mat.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.4), Vector2(0.3, 1.0), Vector2(1, 1.5)])
	_rim_mat.color = Color(HatsuTint.haze(tint), 0.34)
	_rim_mat.color_ramp = AuraVisual.fade_ramp()
	_rim_mat.turbulence_enabled = true
	_rim_mat.turbulence_noise_strength = 1.0
	_rim_mat.turbulence_noise_scale = 2.5
	_rim_mat.turbulence_influence_min = 0.04
	_rim_mat.turbulence_influence_max = 0.1
	_rim = GPUParticles3D.new()
	_rim.amount = 200
	_rim.lifetime = 2.0
	_rim.randomness = 0.4
	_rim.local_coords = true
	_rim.emitting = false
	_rim.process_material = _rim_mat
	_rim.draw_pass_1 = AuraVisual.particle_quad(0.44, 1.25)
	_rim.visibility_aabb = AABB(Vector3(-8, -1, -8), Vector3(16, 5, 16))
	_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(_rim)

	# Slow wisps rising inside.
	_inside_mat = ParticleProcessMaterial.new()
	_inside_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_inside_mat.emission_ring_axis = Vector3.UP
	_inside_mat.emission_ring_height = 0.1
	_inside_mat.emission_ring_radius = 1.7
	_inside_mat.emission_ring_inner_radius = 0.0
	_inside_mat.direction = Vector3.UP
	_inside_mat.spread = 15.0
	_inside_mat.initial_velocity_min = 0.2
	_inside_mat.initial_velocity_max = 0.5
	_inside_mat.gravity = Vector3(0, 0.15, 0)
	_inside_mat.scale_min = 0.6
	_inside_mat.scale_max = 1.3
	_inside_mat.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.3), Vector2(0.4, 1.0), Vector2(1, 1.4)])
	_inside_mat.color = Color(HatsuTint.haze(tint), 0.18)
	_inside_mat.color_ramp = AuraVisual.fade_ramp()
	_inside = GPUParticles3D.new()
	_inside.amount = 40
	_inside.lifetime = 2.4
	_inside.randomness = 0.5
	_inside.local_coords = false
	_inside.emitting = false
	_inside.process_material = _inside_mat
	_inside.draw_pass_1 = AuraVisual.particle_quad(0.26, 1.1)
	_inside.visibility_aabb = AABB(Vector3(-8, -1, -8), Vector3(16, 6, 16))
	_inside.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(_inside)

	_light = OmniLight3D.new()
	_light.light_color = HatsuTint.haze(tint)
	_light.omni_attenuation = 1.6
	_light.position = Vector3.UP * 0.4
	_light.shadow_enabled = false
	_root.add_child(_light)
	_detail = detail(_root, 1.0)

	# The seed a thrown field rides out on.
	_seed_mat = ShaderMaterial.new()
	_seed_mat.shader = GLOW_SHADER
	_seed_mat.set_shader_parameter("color", HatsuTint.core(tint))
	_seed_mat.set_shader_parameter("noise_tex", noise)
	_seed_mat.set_shader_parameter("energy", 3.0)
	_seed_mat.set_shader_parameter("core", 0.18)
	_seed_mat.set_shader_parameter("halo", 0.45)
	_seed_mat.set_shader_parameter("roil", 0.8)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.0
	_seed = MeshInstance3D.new()
	_seed.mesh = quad
	_seed.material_override = _seed_mat
	_seed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_seed.top_level = true
	_seed.scale = Vector3.ONE * 0.22
	_seed.visible = false
	add_child(_seed)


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


# --- Pose ------------------------------------------------------------------------------

## Round the user: the right hand rises (anticipation), then slams palm-down
## to the ground with the body dropping into a deep crouch; it rises again
## with the palms spread low, holding the field down. Thrown: the right arm
## sweeps back and through underhand toward the spot, following through.
func _pose_layer(pose: ProceduralPose, delta: float) -> void:
	var casting := _state == State.CAST or _state == State.SEED
	var holding := _state == State.OPEN and _life < 0.9
	var target := 1.0 if casting or holding else 0.0
	_w = lerpf(_w, target, 1.0 - exp(-(14.0 if target > 0.5 else 5.0) * delta))
	_slam = maxf(0.0, _slam - delta * 1.6)
	if _w < 0.002:
		return
	var limb := ik(pose)
	if limb == null:
		return
	var unit := skeleton_unit(limb)
	var w := smoothstep(0.0, 1.0, _w)
	var r_root := limb.root_position(LimbIK.Limb.RIGHT_ARM)
	var l_root := limb.root_position(LimbIK.Limb.LEFT_ARM)
	var reach := limb.length(LimbIK.Limb.RIGHT_ARM)
	var u := clampf(_t / _slam_at, 0.0, 1.0) if _state == State.CAST else 1.0
	if _anchored:
		# Underhand sweep: back and low, then through and up toward the spot.
		var to := limb.dir_to_skeleton(_centre - player.global_position)
		to.y = 0.0
		to = to.normalized() if to.length_squared() > 0.001 else Vector3(0, 0, 1)
		var back := r_root + Vector3(0.1, -0.5, -0.35) * unit
		var through := r_root + (to + Vector3.UP * 0.45).normalized() * reach * 0.92
		var swing := smoothstep(0.55, 1.0, u)
		var goal := back.lerp(through, swing)
		arm_to(pose, 1, goal, Vector3(-0.8, -0.6, -0.4), w, (to + Vector3.DOWN * (1.0 - swing)).normalized(),
			Vector3.UP.lerp(to, swing), lerpf(30.0, -6.0, swing))
		arm_to(pose, 0, l_root + Vector3(-0.15, -0.38, 0.25) * unit, Vector3(1, -0.6, -0.3), w * 0.8,
			Vector3(0, -0.3, 1), Vector3(-1, 0, 0), 20.0)
		pose.add_rotation("Spine1", Vector3.UP, lerpf(-20.0, 14.0, swing) * w)
		pose.add_rotation("Spine", Vector3.RIGHT, lerpf(8.0, 4.0, swing) * w)
		pose.add_crouch(lerpf(14.0, 6.0, swing) * w)
		return
	# Slam: raise (anticipation), drive down to the ground ahead of the feet.
	var up_t := smoothstep(0.0, 0.55, u) * (1.0 - smoothstep(0.6, 1.0, u))
	var down_t := smoothstep(0.6, 1.0, u)
	var raised := r_root + Vector3(-0.05, 0.38, 0.12) * unit
	var ground := r_root + Vector3(0.05, -1.05, 0.42) * unit
	var held := r_root + Vector3(-0.3, -0.55, 0.32) * unit
	var goal := r_root.lerp(raised, up_t).lerp(ground, down_t)
	var hold_t := 0.0
	if _state != State.CAST:
		hold_t = smoothstep(0.0, 0.5, _life) if _state == State.OPEN else 1.0
		goal = ground.lerp(held, hold_t)
	arm_to(pose, 1, goal, Vector3(-1.0, 0.2, -0.6), w, Vector3(0.1, -0.2, 1).normalized(), Vector3.DOWN, -6.0)
	var l_goal := l_root + Vector3(0.12, -0.2, 0.1) * unit
	l_goal = l_goal.lerp(l_root + Vector3(0.3, -0.55, 0.32) * unit, maxf(down_t, hold_t))
	arm_to(pose, 0, l_goal, Vector3(1.0, 0.1, -0.6), w, Vector3(-0.1, -0.2, 1).normalized(), Vector3.DOWN, -4.0)
	var deep := down_t * (1.0 - hold_t)
	pose.add_rotation("Spine", Vector3.RIGHT, (28.0 * deep + 6.0 * hold_t - 6.0 * up_t) * w)
	pose.add_rotation("Spine1", Vector3.RIGHT, 14.0 * deep * w)
	pose.add_rotation("Neck", Vector3.RIGHT, (-12.0 * deep) * w)
	pose.add_crouch((42.0 * deep + 12.0 * hold_t + 4.0 * up_t) * w)
