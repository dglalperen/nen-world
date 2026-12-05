class_name ConjuredSlab
extends AnimatableBody3D
## A slab of condensed aura: a real, solid object for as long as it lasts.
##
## It is an AnimatableBody3D, so it carries whoever stands on it, blocks
## thrown things and pushes loose bodies out of its way while it forms:
## - a step grows up out of the ground (lifting a crate that sits there),
## - a shelf slides out of a wall,
## - a free-standing wall condenses where it was placed.
## Life: smoke gathers and condenses into it (`condense` 0 -> 1, with a flash
## as it sets), it holds, falters near the end, then dissolves back into
## smoke that rises off it; the collision goes partway through.

enum Kind { STEP, SHELF, WALL }
enum Phase { CONDENSING, SOLID, DISSOLVING }

const SHADER := preload("res://shaders/hatsu_conjuration_slab.gdshader")
const HAZE_SHADER := preload("res://shaders/hatsu_conjuration_haze.gdshader")
const CONDENSE_TIME := 0.8
## Smoke left around it once solid (a faint, steady smoking).
const RESTING_HAZE := 0.12
const DISSOLVE_TIME := 0.9
const FAST_DISSOLVE_TIME := 0.3
## Seconds before the end when it starts to falter.
const WEAR_TIME := 1.6
const FLASH_TIME := 0.35
## Share of the dissolve after which it stops being solid.
const SOLID_UNTIL := 0.45

signal gone

var kind := Kind.STEP
var size := Vector3.ONE
## Where it ends up (centre and orientation).
var final_transform := Transform3D.IDENTITY
## World offset it starts from (sunk into the ground, inside the wall); it
## moves out of it while condensing.
var start_offset := Vector3.ZERO
var lifetime := 8.0
## Seconds from smoke to solid (a Rising Pillar erupts much faster).
var condense_time := CONDENSE_TIME
## The slab's colour (HatsuTint), set by its ConjurationShaper before it is
## added: the body and its haze carry it, the smoke off it is paler (haze).
var tint := Color(0.88, 0.93, 1.0)
## Composed: the aura's property (HatsuParts.PROPERTIES) dresses its look.
var property: StringName = &"plain"

var phase := Phase.CONDENSING
var _time := 0.0
var _dissolve_time := DISSOLVE_TIME
var _material: ShaderMaterial
var _haze_material: ShaderMaterial
var _collision: CollisionShape3D
var _wisps: GPUParticles3D
var _gather: GPUParticles3D
var _smoke: GPUParticles3D


## Configures it before add_child.
func setup(kind_: Kind, size_: Vector3, at: Transform3D, from_offset: Vector3, lifetime_: float) -> void:
	kind = kind_
	size = size_
	final_transform = at
	start_offset = from_offset
	lifetime = lifetime_


func _ready() -> void:
	add_to_group("conjured_slab")
	sync_to_physics = true
	global_transform = final_transform.translated(start_offset)
	_build()
	SlabAudio.attach(self)


## Seconds left before it starts to dissolve.
func remaining() -> float:
	return maxf(0.0, lifetime - _time) if phase != Phase.DISSOLVING else 0.0


## Starts dissolving now (the oldest when a third is made, or cancel).
func dissolve(fast := false) -> void:
	if phase == Phase.DISSOLVING:
		if fast:
			_dissolve_time = minf(_dissolve_time, FAST_DISSOLVE_TIME)
		return
	phase = Phase.DISSOLVING
	_time = 0.0
	_dissolve_time = FAST_DISSOLVE_TIME if fast else DISSOLVE_TIME
	_gather.emitting = false
	_wisps.emitting = false
	_smoke.restart()


func is_dissolving() -> bool:
	return phase == Phase.DISSOLVING


func _physics_process(delta: float) -> void:
	_time += delta
	match phase:
		Phase.CONDENSING:
			var t := clampf(_time / condense_time, 0.0, 1.0)
			# Out of the ground or wall with a firm, slightly springy set.
			var travel := 1.0 - pow(1.0 - t, 3.0)
			global_transform = final_transform.translated(start_offset * (1.0 - travel))
			# The cloud gathers first, then the solid forms inside it.
			_material.set_shader_parameter("condense", smoothstep(0.15, 1.0, t))
			_haze_material.set_shader_parameter("haze", lerpf(smoothstep(0.0, 0.25, t), RESTING_HAZE, smoothstep(0.55, 1.0, t)))
			if kind == Kind.WALL:
				_collision.disabled = t < 0.5
			if t >= 1.0:
				phase = Phase.SOLID
				_time = 0.0
				_collision.disabled = false
				_wisps.emitting = true
		Phase.SOLID:
			_material.set_shader_parameter("flash", clampf(1.0 - _time / FLASH_TIME, 0.0, 1.0))
			_material.set_shader_parameter("wear", clampf(1.0 - (lifetime - _time) / WEAR_TIME, 0.0, 1.0))
			if _time >= lifetime:
				dissolve()
		Phase.DISSOLVING:
			var d := clampf(_time / _dissolve_time, 0.0, 1.0)
			_material.set_shader_parameter("condense", 1.0 - smoothstep(0.0, 1.0, d))
			_material.set_shader_parameter("flash", 0.0)
			_haze_material.set_shader_parameter("haze", RESTING_HAZE + 0.55 * sin(PI * minf(d * 1.2, 1.0)))
			_collision.disabled = d > SOLID_UNTIL
			# Gone once the last of its smoke has risen away.
			if _time >= _dissolve_time + _smoke.lifetime:
				gone.emit()
				queue_free()


# --- Construction -----------------------------------------------------------
# GPUParticles3D are left unnamed before add_child (see AuraVisual).

func _build() -> void:
	var box := BoxShape3D.new()
	box.size = size
	_collision = CollisionShape3D.new()
	_collision.shape = box
	_collision.disabled = kind == Kind.WALL
	add_child(_collision)

	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("size", size)
	_material.set_shader_parameter("tint", tint)
	_material.set_shader_parameter("condense", 0.0)
	_material.set_shader_parameter("seed", randf() * 10.0)
	if property != &"plain":
		HatsuProperty.dress(_material, property, tint)
	var mesh := BoxMesh.new()
	mesh.size = size
	var view := MeshInstance3D.new()
	view.name = "Slab"
	view.mesh = mesh
	view.material_override = _material
	add_child(view)

	_haze_material = ShaderMaterial.new()
	_haze_material.shader = HAZE_SHADER
	_haze_material.set_shader_parameter("tint", tint)
	_haze_material.set_shader_parameter("seed", randf() * 10.0)
	var haze_mesh := BoxMesh.new()
	haze_mesh.size = size + Vector3.ONE * 0.14
	var haze := MeshInstance3D.new()
	haze.name = "Haze"
	haze.mesh = haze_mesh
	haze.material_override = _haze_material
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(haze)

	var half := size * 0.5
	var margin := Vector3.ONE * 0.45
	# Smoke drawn in from around the shape while it condenses.
	var gather := ParticleProcessMaterial.new()
	gather.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	gather.emission_box_extents = half + margin
	gather.direction = Vector3.UP
	gather.spread = 180.0
	gather.initial_velocity_min = 0.0
	gather.initial_velocity_max = 0.2
	gather.radial_velocity_min = -2.6
	gather.radial_velocity_max = -1.6
	gather.damping_min = 1.0
	gather.damping_max = 2.0
	gather.gravity = Vector3.ZERO
	gather.scale_min = 0.8
	gather.scale_max = 1.6
	gather.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.6), Vector2(0.4, 1.0), Vector2(1, 0.2)])
	gather.color = Color(tint, 0.45)
	gather.color_ramp = AuraVisual.fade_ramp()
	_gather = GPUParticles3D.new()
	_gather.amount = int(clampf(size.x * size.y * size.z * 40.0, 24.0, 64.0))
	_gather.lifetime = 0.45
	_gather.one_shot = true
	_gather.explosiveness = 0.35
	_gather.randomness = 0.4
	_gather.local_coords = false
	_gather.process_material = gather
	_gather.draw_pass_1 = AuraVisual.particle_quad(0.22, 1.4)
	_gather.visibility_aabb = AABB(-half - margin * 2.0, size + margin * 4.0)
	add_child(_gather)
	_gather.emitting = true

	# Smoke rising off it as it dissolves.
	var smoke := ParticleProcessMaterial.new()
	smoke.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	smoke.emission_box_extents = half
	smoke.direction = Vector3.UP
	smoke.spread = 40.0
	smoke.initial_velocity_min = 0.2
	smoke.initial_velocity_max = 0.7
	smoke.damping_min = 0.5
	smoke.damping_max = 1.0
	smoke.gravity = Vector3(0, 0.7, 0)
	smoke.scale_min = 0.8
	smoke.scale_max = 1.8
	smoke.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.5), Vector2(0.3, 1.0), Vector2(1, 1.6)])
	smoke.color = Color(HatsuTint.haze(tint), 0.4)
	smoke.color_ramp = AuraVisual.fade_ramp()
	smoke.turbulence_enabled = true
	smoke.turbulence_noise_strength = 1.6
	smoke.turbulence_noise_scale = 2.0
	smoke.turbulence_influence_min = 0.08
	smoke.turbulence_influence_max = 0.2
	_smoke = GPUParticles3D.new()
	_smoke.amount = int(clampf(size.x * size.y * size.z * 70.0, 32.0, 96.0))
	_smoke.lifetime = 1.3
	_smoke.one_shot = true
	_smoke.explosiveness = 0.55
	_smoke.randomness = 0.5
	_smoke.emitting = false
	_smoke.local_coords = false
	_smoke.process_material = smoke
	_smoke.draw_pass_1 = AuraVisual.particle_quad(0.26, 1.3)
	_smoke.visibility_aabb = AABB(-half - Vector3(1, 0.5, 1), size + Vector3(2, 4, 2))
	add_child(_smoke)

	# A faint, steady smoking off the top while it stands: it is still aura.
	var wisps := ParticleProcessMaterial.new()
	wisps.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	wisps.emission_box_extents = Vector3(half.x, 0.02, half.z)
	wisps.direction = Vector3.UP
	wisps.spread = 25.0
	wisps.initial_velocity_min = 0.05
	wisps.initial_velocity_max = 0.25
	wisps.gravity = Vector3(0, 0.25, 0)
	wisps.scale_min = 0.6
	wisps.scale_max = 1.2
	wisps.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.3), Vector2(0.4, 1.0), Vector2(1, 1.3)])
	wisps.color = Color(HatsuTint.haze(tint), 0.18)
	wisps.color_ramp = AuraVisual.fade_ramp()
	wisps.turbulence_enabled = true
	wisps.turbulence_noise_strength = 1.0
	wisps.turbulence_noise_scale = 2.5
	wisps.turbulence_influence_min = 0.05
	wisps.turbulence_influence_max = 0.12
	_wisps = GPUParticles3D.new()
	_wisps.amount = int(clampf(size.x * size.z * 10.0, 4.0, 14.0))
	_wisps.lifetime = 1.6
	_wisps.randomness = 0.5
	_wisps.emitting = false
	_wisps.local_coords = false
	_wisps.process_material = wisps
	_wisps.draw_pass_1 = AuraVisual.particle_quad(0.2, 1.1)
	_wisps.visibility_aabb = AABB(-half - Vector3(0.5, 0, 0.5), size + Vector3(1, 3, 1))
	_wisps.position = Vector3(0, half.y, 0)
	add_child(_wisps)
	if property != &"plain":
		HatsuProperty.make_detail(self, property, size.length() * 0.5, tint)
