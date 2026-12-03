class_name DivinationVessel
extends Node3D
## The glass of water used for water divination, and everything each sign does
## to it. The origin is the foot of the glass, standing on the table; local -Z
## points away from the person divining (they stand on the +Z side).
##
## DivinationStation drives it with a handful of values and the vessel turns
## them into visuals every frame:
## - `flow` (0..1): aura pouring in from the hands: smoke from each palm,
##   white swirls in the water, a trembling surface, a soft light.
## - `sign_type` and `sign_time`: which sign is playing and for how long.
## - `settle` (0..1): 0 = the sign at full effect, 1 = back to plain water.
##   The station raises it after the reveal (or on a cancel), so every sign
##   reverses smoothly: the spill dries, the colour clears, the grains
##   dissolve, the leaf drifts home, the sphere sinks back in.
##
## The signs:
## - Enhancer: the level climbs, domes over the rim and spills; rivulets run
##   down the outside and a puddle spreads on the table.
## - Transmuter: nothing visible but a faint pearly glint; the taste changed
##   (the station plays the finger-tasting gesture and the caption).
## - Emitter: colour blooms from both palms until it fills the water.
## - Conjurer: crystalline grains condense, glinting, and sink to the bottom.
## - Manipulator: the leaf turns and glides around the surface by itself.
## - Specialist: the water lifts out of the glass into a trembling sphere that
##   hangs in the air with the leaf turning inside it.

const WATER_SHADER := preload("res://shaders/divination_water.gdshader")
const GLASS_SHADER := preload("res://shaders/divination_glass.gdshader")
const LEAF_SHADER := preload("res://shaders/divination_leaf.gdshader")
const SPILL_SHADER := preload("res://shaders/divination_spill.gdshader")
const POOL_SHADER := preload("res://shaders/divination_pool.gdshader")
const ORB_SHADER := preload("res://shaders/divination_orb.gdshader")
const GRAIN_SHADER := preload("res://shaders/divination_grain.gdshader")
const WISP_SHADER := preload("res://shaders/divination_wisp.gdshader")

## Glass dimensions (m): a plain tumbler, a little wider at the rim.
const HEIGHT := 0.15
const R_FOOT := 0.046
const R_RIM := 0.057
const WALL := 0.003
const BASE := 0.014
## Resting water level, measured from the foot of the glass.
const LEVEL := 0.11
const SEGMENTS := 64
## Transparent draw order. Everything here draws after the body's aura shells
## (priorities 0-5 in AuraVisual), so the glass stays crisp inside a full Ren
## instead of vanishing into the haze around the hands.
const PRIORITY_POOL := 20
const PRIORITY_GLASS_BACK := 21
const PRIORITY_WATER := 22
const PRIORITY_INSIDE := 23
const PRIORITY_GLASS_FRONT := 24
const PRIORITY_SPILL := 25
const PRIORITY_WISPS := 26

## Seconds each sign takes to play out fully.
const SIGN_DURATION := 4.0

@export_group("Look")
@export var aura_color := Color(0.92, 0.96, 1.0)
## The colour the water turns for an Emitter.
@export var dye_color := Color(0.5, 0.2, 0.95)
@export_group("Leaf")
@export var leaf_length := 0.056
@export var leaf_rest := Vector2(0.008, -0.006)
@export var leaf_rest_yaw := 0.7
@export_group("Grains")
@export var grain_count := 80
@export var grain_fall_speed := 0.022
@export_group("Specialist sphere")
## How much of the water rises into the sphere (as a drop in level, m).
@export var orb_level_drop := 0.06
@export var orb_hover := 0.1

var flow := 0.0
var sign_type := -1
var sign_time := 0.0
var settle := 1.0
## Palm centres (world) while the hands hold the glass; null-like when zero.
var palms: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]

var _water_material: ShaderMaterial
var _glass_front: ShaderMaterial
var _glass_back: ShaderMaterial
var _spill_material: ShaderMaterial
var _pool_material: ShaderMaterial
var _orb_material: ShaderMaterial
var _leaf: MeshInstance3D
var _orb: MeshInstance3D
var _spill: MeshInstance3D
var _pool: MeshInstance3D
var _grains: MultiMeshInstance3D
var _grain_seeds: Array[Vector4] = []
var _light: OmniLight3D
var _wisps: Array[GPUParticles3D] = []
var _time := 0.0
var _dip_age := 10.0
var _dip_pos := Vector2.ZERO
var _leaf_pos := Vector2.ZERO
var _leaf_yaw := 0.0
var _leaf_y := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 7
	_leaf_pos = leaf_rest
	_leaf_yaw = leaf_rest_yaw
	_build_glass()
	_build_water()
	_build_leaf()
	_build_spill()
	_build_grains()
	_build_orb()
	_build_wisps()
	DivinationAudio.attach(self)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.22, 0.05)
	_light.omni_range = 1.2
	_light.omni_attenuation = 1.6
	_light.light_energy = 0.0
	_light.light_color = aura_color
	_light.shadow_enabled = false
	add_child(_light)
	_apply(0.0)


func _process(delta: float) -> void:
	_time += delta
	_dip_age += delta
	_apply(delta)


## Starts the ripple of a fingertip touching the surface at `world` (the taste).
func dip(world: Vector3) -> void:
	var local := to_local(world)
	_dip_pos = Vector2(local.x, local.z)
	_dip_age = 0.0
	NenSfx.play(&"div_taste", world)


## The water's surface height (vessel space) at the centre right now.
func surface_height() -> float:
	return _leaf_y


## World position of the centre of the water surface.
func surface_world() -> Vector3:
	return to_global(Vector3(0, _current_level(), 0))


## World position of the middle of the water (where the hands pour aura).
func heart_world() -> Vector3:
	return to_global(Vector3(0, (BASE + LEVEL) * 0.5 + 0.015, 0))


## Inner radius of the glass at height `y` (vessel space).
static func inner_radius(y: float) -> float:
	return lerpf(R_FOOT, R_RIM, clampf(y / HEIGHT, 0.0, 1.0)) - WALL


## Outer radius of the glass at height `y`.
static func outer_radius(y: float) -> float:
	return lerpf(R_FOOT, R_RIM, clampf(y / HEIGHT, 0.0, 1.0))


# --- Per-frame state ------------------------------------------------------------

## How strongly the current sign shows (fades out as `settle` rises).
func _strength() -> float:
	return 1.0 - smoothstep(0.0, 1.0, settle)


func _is(type: int) -> bool:
	return sign_type == type


func _current_level() -> float:
	var s := _strength()
	var level := LEVEL
	if _is(NenType.Type.ENHANCER):
		level = lerpf(LEVEL, HEIGHT + 0.0005, _ease(_window(sign_time, 0.2, 1.7)) * s)
	elif _is(NenType.Type.SPECIALIST):
		level -= orb_level_drop * _orb_lift() * s
	return level


func _orb_lift() -> float:
	return _ease(_window(sign_time, 0.35, 1.9))


func _apply(delta: float) -> void:
	var s := _strength()
	var level := _current_level()
	var water := _water_material
	water.set_shader_parameter("level", level)

	# Enhancer: dome over the rim, spill, puddle.
	var enh := s if _is(NenType.Type.ENHANCER) else 0.0
	var dome := 0.005 * _ease(_window(sign_time, 1.3, 2.0)) * enh
	water.set_shader_parameter("dome", dome)
	water.set_shader_parameter("rim_spread", _ease(_window(sign_time, 1.55, 2.05)) * enh)
	var spill := _window(sign_time, 1.85, 3.9) if _is(NenType.Type.ENHANCER) else 0.0
	_spill.visible = spill > 0.0 and settle < 0.999
	_spill_material.set_shader_parameter("spill", spill)
	_spill_material.set_shader_parameter("dry", smoothstep(0.0, 1.0, settle))
	var pool := _ease(_window(sign_time, 2.4, 4.2)) if _is(NenType.Type.ENHANCER) else 0.0
	_pool.visible = pool > 0.0 and settle < 0.999
	_pool_material.set_shader_parameter("spread", pool)
	_pool_material.set_shader_parameter("dry", smoothstep(0.0, 1.0, settle))

	# Emitter: colour from the palms.
	var dye := _ease(_window(sign_time, 0.15, 3.4)) * (s if _is(NenType.Type.EMITTER) else 0.0)
	water.set_shader_parameter("dye", dye)
	var left := palms[0]
	var right := palms[1]
	if left != Vector3.ZERO and right != Vector3.ZERO:
		water.set_shader_parameter("dye_left", _palm_on_wall(left))
		water.set_shader_parameter("dye_right", _palm_on_wall(right))

	# Transmuter: the faintest glint.
	var shimmer := _window(sign_time, 1.2, 2.2) * (1.0 - _window(sign_time, 3.4, 4.6) * 0.6)
	water.set_shader_parameter("shimmer", shimmer * (s if _is(NenType.Type.TRANSMUTER) else 0.0))

	# Aura poured in, and the surface trembling under it.
	water.set_shader_parameter("aura", flow * 0.8 + (0.25 * s if sign_type >= 0 else 0.0) * flow)
	var tremble := flow * 0.8
	if _is(NenType.Type.SPECIALIST):
		tremble += 1.2 * _window(sign_time, 0.0, 0.4) * (1.0 - _orb_lift()) * s
	water.set_shader_parameter("tremble", tremble)
	water.set_shader_parameter("dip", Vector4(_dip_pos.x, _dip_pos.y, _dip_age, 1.0 if _dip_age < 4.0 else 0.0))
	_glass_front.set_shader_parameter("aura", flow)

	_update_leaf(delta, level, dome, s)
	_update_grains(s)
	_update_orb(s, level)
	_update_wisps()

	var glow := flow * 0.4 + 0.35 * s * (1.0 if sign_type >= 0 else 0.0)
	_light.light_energy = lerpf(_light.light_energy, glow, 1.0 - exp(-6.0 * delta)) if delta > 0.0 else glow
	_light.light_color = aura_color.lerp(dye_color, dye * 0.8)


## A palm's position pulled onto the inside of the wall (vessel space).
func _palm_on_wall(world: Vector3) -> Vector3:
	var p := to_local(world)
	var y := clampf(p.y, BASE + 0.01, LEVEL - 0.01)
	var flat := Vector2(p.x, p.z)
	if flat.length() < 0.001:
		flat = Vector2(1, 0)
	flat = flat.normalized() * (inner_radius(y) - 0.004)
	return Vector3(flat.x, y, flat.y)


func _update_leaf(delta: float, level: float, dome: float, s: float) -> void:
	var t := _time
	var target_pos := leaf_rest
	var target_yaw := leaf_rest_yaw
	var follow := 2.0
	if _is(NenType.Type.MANIPULATOR) and s > 0.001:
		# It starts to turn on the spot, then glides around the glass on its own.
		var k := _window(sign_time, 0.2, 4.0)
		var spin := _ease(_window(sign_time, 0.1, 1.2))
		var angle := leaf_rest_yaw + k * k * 7.0 + spin * 0.9
		var orbit := 0.022 * _ease(_window(sign_time, 0.8, 1.8))
		var around := 0.6 + k * k * 9.0
		target_pos = leaf_rest.lerp(Vector2(cos(around), sin(around)) * orbit, _ease(_window(sign_time, 0.6, 1.4)))
		target_yaw = angle
		follow = 10.0
		_water_material.set_shader_parameter("wake", Vector3(_leaf_pos.x, _leaf_pos.y, s * _window(sign_time, 0.6, 1.5)))
	else:
		_water_material.set_shader_parameter("wake", Vector3.ZERO)
	var blend := 1.0 - exp(-follow * delta) if delta > 0.0 else 1.0
	_leaf_pos = _leaf_pos.lerp(target_pos, blend)
	_leaf_yaw = lerp_angle(_leaf_yaw, target_yaw, blend)
	# Keep the whole leaf inside the glass.
	var max_r := inner_radius(level) - leaf_length * 0.5 - 0.002
	if _leaf_pos.length() > max_r:
		_leaf_pos = _leaf_pos.normalized() * max_r

	var f := _leaf_pos.length() / maxf(inner_radius(level), 0.001)
	_leaf_y = level + dome * (1.0 - f * f) + 0.0004
	var bob := sin(t * 1.3) * 0.0006 + sin(t * 2.1 + 1.0) * 0.0003
	var tilt_x := sin(t * 1.1) * 0.035 + flow * sin(t * 17.0) * 0.03
	var tilt_z := sin(t * 0.9 + 2.0) * 0.03
	var drift := sin(t * 0.35) * 0.08
	var pos := Vector3(_leaf_pos.x, _leaf_y + bob, _leaf_pos.y)
	var basis := Basis.from_euler(Vector3(tilt_x, _leaf_yaw + drift, tilt_z))

	if _is(NenType.Type.SPECIALIST) and _orb.visible:
		# Carried up into the sphere, turning slowly inside it.
		var lift := _orb_lift() * s
		pos = pos.lerp(_orb.position + Vector3(0, -0.003, 0), _ease(clampf(lift * 1.3, 0.0, 1.0)))
		basis = Basis.from_euler(Vector3(0.25 * lift + tilt_x, _leaf_yaw + t * 0.6 * lift, 0.15 * lift)) * Basis.IDENTITY.scaled(Vector3.ONE * lerpf(1.0, 0.82, lift))
	_leaf.transform = Transform3D(basis, pos)


func _update_grains(s: float) -> void:
	var active := _is(NenType.Type.CONJURER) and s > 0.001
	_grains.visible = active
	if not active:
		return
	var mm := _grains.multimesh
	for i in mm.instance_count:
		var seed: Vector4 = _grain_seeds[i]
		var born := seed.w
		var age := sign_time - born
		var presence := smoothstep(0.0, 0.5, age) * s
		var start := Vector3(seed.x, seed.y, seed.z)
		var floor_y := BASE + 0.0015 + float(i % 5) * 0.0008
		var fall := maxf(age - 0.4, 0.0) * grain_fall_speed * (0.7 + 0.6 * fmod(seed.x * 731.0, 1.0))
		var y := maxf(start.y - fall, floor_y)
		var swirl := Vector2(start.x, start.z).rotated(age * 0.4 * (1.0 if i % 2 == 0 else -1.0) * (1.0 if y > floor_y else 0.0))
		var r_max := inner_radius(y) - 0.004
		if swirl.length() > r_max:
			swirl = swirl.normalized() * r_max
		var spin := Basis.from_euler(Vector3(seed.x * 300.0 + _time * 1.3, seed.z * 200.0 + _time, seed.y * 100.0))
		var size := (0.6 + fmod(seed.z * 977.0, 1.0) * 0.9) * smoothstep(0.0, 0.35, age)
		mm.set_instance_transform(i, Transform3D(spin.scaled(Vector3.ONE * maxf(size, 0.001)), Vector3(swirl.x, y, swirl.y)))
		mm.set_instance_custom_data(i, Color(fmod(seed.y * 53.0, 1.0), 0, 0, presence))


func _update_orb(s: float, level: float) -> void:
	var lift := _orb_lift() * s if _is(NenType.Type.SPECIALIST) else 0.0
	_orb.visible = lift > 0.01
	if not _orb.visible:
		return
	# The sphere holds the water that left the glass.
	var r_level := inner_radius(level)
	var volume := PI * r_level * r_level * orb_level_drop * lift
	var radius := pow(volume * 3.0 / (4.0 * PI), 1.0 / 3.0)
	var hover := level + lerpf(radius * 0.4, orb_hover + 0.03, _ease(lift))
	var t := _time
	_orb.position = Vector3(sin(t * 1.7) * 0.002, hover + sin(t * 2.3) * 0.003, cos(t * 1.3) * 0.002)
	_orb.scale = Vector3.ONE * radius * Vector3(1.0 + 0.04 * sin(t * 7.0), 1.0 - 0.04 * sin(t * 7.0), 1.0 + 0.03 * cos(t * 5.0))
	_orb_material.set_shader_parameter("wobble", 0.05 + 0.05 * _window(sign_time, 1.6, 2.4))
	_orb_material.set_shader_parameter("glow", 0.25 * flow + 0.15 * lift)


func _update_wisps() -> void:
	for side in 2:
		var wisp := _wisps[side]
		var palm := palms[side]
		var on := flow > 0.02 and palm != Vector3.ZERO
		wisp.emitting = on
		if not on:
			continue
		wisp.amount_ratio = clampf(flow, 0.05, 1.0)
		var target := heart_world()
		wisp.global_position = palm
		if palm.distance_to(target) > 0.01:
			wisp.look_at(target, Vector3.UP)


# --- Construction -----------------------------------------------------------------

func _build_glass() -> void:
	# Outer wall up, a rounded lip, the inner wall down, the thick base.
	var profile := PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(R_FOOT - 0.003, 0.0), Vector2(R_FOOT - 0.0008, 0.0006), Vector2(R_FOOT, 0.003),
		Vector2(R_RIM, HEIGHT - 0.0015), Vector2(R_RIM - 0.0004, HEIGHT - 0.0002), Vector2(R_RIM - WALL * 0.5, HEIGHT),
		Vector2(R_RIM - WALL + 0.0004, HEIGHT - 0.0002), Vector2(R_RIM - WALL, HEIGHT - 0.0015),
		Vector2(inner_radius(BASE) + 0.0008, BASE + 0.0015), Vector2(inner_radius(BASE) - 0.004, BASE),
		Vector2(0.0, BASE + 0.0012),
	])
	var mesh := DivinationMeshes.lathe(profile, SEGMENTS, PackedInt32Array([1]))
	_glass_back = ShaderMaterial.new()
	var back_shader := Shader.new()
	back_shader.code = GLASS_SHADER.code.replace("cull_back", "cull_front")
	_glass_back.shader = back_shader
	_glass_back.render_priority = PRIORITY_GLASS_BACK
	_glass_back.set_shader_parameter("edge_alpha", 0.45)
	_glass_front = ShaderMaterial.new()
	_glass_front.shader = GLASS_SHADER
	_glass_front.render_priority = PRIORITY_GLASS_FRONT
	for material: ShaderMaterial in [_glass_back, _glass_front]:
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
	# A faint contact shadow under the glass so it sits on the table.
	var shadow := MeshInstance3D.new()
	shadow.mesh = DivinationMeshes.disc(R_FOOT * 1.35, 32)
	shadow.position.y = 0.0004
	var shadow_material := StandardMaterial3D.new()
	shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_material.albedo_texture = _radial_texture(Color(0, 0, 0, 0.45))
	shadow_material.render_priority = -3
	shadow.material_override = shadow_material
	add_child(shadow)


func _build_water() -> void:
	var mesh := DivinationMeshes.water_body(SEGMENTS, 14)
	mesh.custom_aabb = AABB(Vector3(-0.06, -0.01, -0.06), Vector3(0.12, 0.2, 0.12))
	_water_material = ShaderMaterial.new()
	_water_material.shader = WATER_SHADER
	_water_material.render_priority = PRIORITY_WATER
	_water_material.set_shader_parameter("floor_y", BASE + 0.0003)
	_water_material.set_shader_parameter("r_bottom", R_FOOT - WALL - 0.0003)
	_water_material.set_shader_parameter("r_top", R_RIM - WALL - 0.0003)
	_water_material.set_shader_parameter("glass_height", HEIGHT)
	_water_material.set_shader_parameter("r_rim", R_RIM - 0.0005)
	_water_material.set_shader_parameter("aura_color", aura_color)
	_water_material.set_shader_parameter("dye_color", dye_color)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _water_material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _build_leaf() -> void:
	_leaf = MeshInstance3D.new()
	_leaf.mesh = DivinationMeshes.leaf(leaf_length, leaf_length * 0.5)
	var material := ShaderMaterial.new()
	material.shader = LEAF_SHADER
	_leaf.material_override = material
	add_child(_leaf)


func _build_spill() -> void:
	# A shell a hair outside the glass, from the foot over the lip.
	var gap := 0.0009
	var profile := PackedVector2Array([
		Vector2(R_FOOT + gap, 0.0005), Vector2(R_RIM + gap, HEIGHT - 0.0015),
		Vector2(R_RIM - 0.0004 + gap * 0.7, HEIGHT + gap * 0.6), Vector2(R_RIM - WALL * 0.5, HEIGHT + gap),
	])
	_spill = MeshInstance3D.new()
	_spill.mesh = DivinationMeshes.lathe(profile, SEGMENTS)
	_spill_material = ShaderMaterial.new()
	_spill_material.shader = SPILL_SHADER
	_spill_material.render_priority = PRIORITY_SPILL
	_spill_material.set_shader_parameter("rim", HEIGHT)
	_spill.material_override = _spill_material
	_spill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_spill)

	_pool = MeshInstance3D.new()
	_pool.mesh = DivinationMeshes.disc(0.16, 96)
	_pool.position.y = 0.0006
	_pool_material = ShaderMaterial.new()
	_pool_material.shader = POOL_SHADER
	_pool_material.render_priority = PRIORITY_POOL
	_pool_material.set_shader_parameter("inner_radius", R_FOOT)
	_pool.material_override = _pool_material
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pool)


func _build_grains() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = DivinationMeshes.crystal(0.0014, 0.0034)
	mm.instance_count = grain_count
	for i in grain_count:
		var y := _rng.randf_range(BASE + 0.02, LEVEL - 0.006)
		var r := sqrt(_rng.randf()) * (inner_radius(y) - 0.006)
		var a := _rng.randf() * TAU
		# Born in a slow wave from the middle outward over the first second.
		_grain_seeds.append(Vector4(cos(a) * r, y, sin(a) * r, 0.15 + _rng.randf() * 1.3 + r * 8.0))
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(0, y, 0)))
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	_grains = MultiMeshInstance3D.new()
	_grains.multimesh = mm
	var material := ShaderMaterial.new()
	material.shader = GRAIN_SHADER
	material.render_priority = PRIORITY_INSIDE
	_grains.material_override = material
	_grains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grains.custom_aabb = AABB(Vector3(-0.06, -0.01, -0.06), Vector3(0.12, 0.2, 0.12))
	_grains.visible = false
	# Moved every frame from _process: no physics interpolation.
	_grains.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_grains)


func _build_orb() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	_orb = MeshInstance3D.new()
	_orb.mesh = sphere
	_orb_material = ShaderMaterial.new()
	_orb_material.shader = ORB_SHADER
	_orb_material.render_priority = PRIORITY_INSIDE
	_orb.material_override = _orb_material
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orb.visible = false
	add_child(_orb)


func _build_wisps() -> void:
	for side in 2:
		var material := ParticleProcessMaterial.new()
		material.direction = Vector3(0, 0, -1)
		material.spread = 18.0
		material.initial_velocity_min = 0.08
		material.initial_velocity_max = 0.16
		material.gravity = Vector3(0, 0.02, 0)
		material.damping_min = 0.05
		material.damping_max = 0.15
		material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		material.emission_sphere_radius = 0.025
		material.scale_min = 0.6
		material.scale_max = 1.2
		material.scale_curve = _curve_texture([Vector2(0, 0.4), Vector2(0.4, 1.0), Vector2(1, 0.5)])
		material.turbulence_enabled = true
		material.turbulence_noise_strength = 0.4
		material.turbulence_noise_scale = 1.5
		material.turbulence_influence_min = 0.02
		material.turbulence_influence_max = 0.06
		material.color = Color(aura_color, 0.35)
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 0))
		ramp.set_color(1, Color(1, 1, 1, 0))
		ramp.add_point(0.25, Color(1, 1, 1, 1))
		ramp.add_point(0.7, Color(1, 1, 1, 0.6))
		var ramp_texture := GradientTexture1D.new()
		ramp_texture.gradient = ramp
		material.color_ramp = ramp_texture

		var quad := QuadMesh.new()
		quad.size = Vector2(0.045, 0.045)
		var draw := ShaderMaterial.new()
		draw.shader = WISP_SHADER
		draw.render_priority = PRIORITY_WISPS
		quad.material = draw

		var wisp := GPUParticles3D.new()
		wisp.process_material = material
		wisp.draw_pass_1 = quad
		wisp.amount = 28
		wisp.lifetime = 0.9
		wisp.local_coords = false
		wisp.emitting = false
		wisp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wisp.visibility_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
		add_child(wisp)
		_wisps.append(wisp)


# --- Helpers ------------------------------------------------------------------------

## 0 before `from`, 1 after `to`, linear in between.
static func _window(t: float, from: float, to: float) -> float:
	return clampf((t - from) / maxf(to - from, 0.0001), 0.0, 1.0)


static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


static func _curve_texture(points: Array) -> CurveTexture:
	var curve := Curve.new()
	for p: Vector2 in points:
		curve.add_point(p)
	var texture := CurveTexture.new()
	texture.curve = curve
	return texture


static func _radial_texture(color: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, color)
	gradient.set_color(1, Color(color, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	return texture
