class_name MentorAura
extends Node3D
## The mentor's aura: a lighter copy of the player's AuraVisual approach (the
## same shell shader stacked over the skinned body, wisps peeling off the
## bones, a body light) plus the Ren burst's physical side (dust thrown out
## in a ring, a pressure wave bending the air, a ring of light on the ground).
##
## `sight` is how much of it the player can see: 0 before their nodes open
## (only the pressure wave and the dust, which move real air, show), 1 after.
## `intensity` is the shroud as in AuraState (1 = Ten, ~3.5 = full Ren).

const SHELL_SHADER := preload("res://shaders/aura_shell.gdshader")
const SHOCKWAVE_SHADER := preload("res://shaders/shockwave.gdshader")
const GROUND_RING_SHADER := preload("res://shaders/ground_ring.gdshader")
const SHELL_LAYERS := 6
const WISP_BONES := ["Hips", "Spine2", "Head", "LeftHand", "RightHand", "LeftForeArm", "RightForeArm", "LeftFoot", "RightFoot"]
const SHOCKWAVE_DURATION := 0.5
const SHOCKWAVE_RADIUS := 7.5
const AURA_COLOR := Color(0.92, 0.96, 1.0)
const DUST_COLOR := Color(0.66, 0.6, 0.54, 0.6)

var intensity := 1.0
var sight := 0.0
var ren_ceiling := 3.5

var skeleton: Skeleton3D
var _shown := 1.0
var _boost := 0.0
var _sight_shown := 0.0
var _shell_materials: Array[ShaderMaterial] = []
var _shells: Array[MeshInstance3D] = []
var _wisp_material: ParticleProcessMaterial
var _wisps: Array[GPUParticles3D] = []
var _wisp_bones: PackedInt32Array = []
var _light: OmniLight3D
var _dust_ring: GPUParticles3D
var _ground_dust: GPUParticles3D
var _shockwave: MeshInstance3D
var _shockwave_material: ShaderMaterial
var _ground_ring: MeshInstance3D
var _ground_ring_material: ShaderMaterial
var _shock_time := -1.0
var _shock_strength := 1.0


## Builds on `model` (an X Bot instance). Call once, after it is in the tree.
func setup(model: Node3D) -> void:
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_build_shells(model)
	_build_wisps()
	_build_light()
	_build_burst()


## The pressure wave of a Ren burst at `strength` 0..1.
func burst(strength: float) -> void:
	var s := clampf(strength, 0.2, 1.0)
	_boost = 1.6 * s
	_shock_strength = s
	_shock_time = 0.0
	var feet := global_position + Vector3.UP * 0.05
	_dust_ring.global_position = feet
	_dust_ring.amount_ratio = s
	_dust_ring.restart()
	_shockwave.visible = true
	_ground_ring.visible = _sight_shown > 0.05
	_ground_ring.global_position = global_position + Vector3.UP * 0.03


func _process(delta: float) -> void:
	if skeleton == null:
		return
	_boost = lerpf(_boost, 0.0, 1.0 - exp(-4.0 * delta))
	_shown = lerpf(_shown, intensity, 1.0 - exp(-(9.0 if intensity > _shown else 3.0) * delta))
	_sight_shown = lerpf(_sight_shown, sight, 1.0 - exp(-1.6 * delta))
	var shown := _shown + _boost
	var visible_aura := _sight_shown > 0.01
	for i in _shells.size():
		_shells[i].visible = visible_aura
	if visible_aura:
		for material in _shell_materials:
			material.set_shader_parameter("intensity", shown)
			# A master's Ten is quiet and close; it only fills out in Ren.
			var ren := clampf((shown - 1.0) / 2.0, 0.0, 1.0)
			material.set_shader_parameter("layer_opacity", 0.32 * _sight_shown * lerpf(0.4, 1.0, ren))
	var output := clampf(shown / ren_ceiling, 0.0, 1.0)
	_wisp_material.gravity = Vector3(0.0, 0.5 + 0.8 * shown, 0.0)
	_wisp_material.color = Color(AURA_COLOR, clampf(shown * 0.55, 0.0, 0.9) * _sight_shown)
	for i in _wisps.size():
		var wisp := _wisps[i]
		wisp.emitting = visible_aura and shown > 0.08
		wisp.amount_ratio = clampf(0.15 + output * 0.85, 0.0, 1.0)
		wisp.global_position = _bone_position(_wisp_bones[i])
	_light.light_energy = maxf(0.0, shown - 0.8) * 0.7 * _sight_shown
	_light.global_position = _bone_position(_wisp_bones[1])
	_ground_dust.emitting = shown > 2.0
	_ground_dust.global_position = global_position
	_update_shockwave(delta)


func _update_shockwave(delta: float) -> void:
	if _shock_time < 0.0:
		return
	_shock_time += delta
	var t := _shock_time / SHOCKWAVE_DURATION
	if t >= 1.8:
		_shock_time = -1.0
		_ground_ring.visible = false
		_shockwave.visible = false
		return
	var eased := 1.0 - pow(1.0 - minf(t, 1.0), 3.0)
	_shockwave.visible = t < 1.0
	_shockwave.global_position = global_position + Vector3.UP * 1.0
	_shockwave.scale = Vector3.ONE * lerpf(0.6, SHOCKWAVE_RADIUS * _shock_strength, eased)
	_shockwave_material.set_shader_parameter("progress", minf(t, 1.0))
	var ring_t := clampf(t / 1.8, 0.0, 1.0)
	_ground_ring_material.set_shader_parameter("progress", 1.0 - pow(1.0 - ring_t, 2.5))


func _bone_position(bone: int) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin


# --- Construction -------------------------------------------------------------
# GPUParticles3D nodes stay unnamed: naming one before add_child leaks its
# process shader at exit in Godot 4.7.

func _build_shells(model: Node3D) -> void:
	var ones := PackedFloat32Array()
	ones.resize(8)
	ones.fill(1.0)
	var regions := PackedInt32Array()
	regions.resize(128)
	regions.fill(AuraFlow.Region.TORSO)
	var depths := PackedFloat32Array()
	depths.resize(128)
	var noise := _make_noise()
	for source: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if source.skin == null:
			continue
		for i in SHELL_LAYERS:
			var material := ShaderMaterial.new()
			material.shader = SHELL_SHADER
			material.render_priority = i
			material.set_shader_parameter("noise_tex", noise)
			material.set_shader_parameter("aura_color", AURA_COLOR)
			material.set_shader_parameter("ren_ceiling", ren_ceiling)
			material.set_shader_parameter("bind_region", regions)
			material.set_shader_parameter("bind_depth", depths)
			material.set_shader_parameter("region_root", ones)
			material.set_shader_parameter("region_tip", ones)
			material.set_shader_parameter("layer", float(i) / (SHELL_LAYERS - 1))
			var shell := MeshInstance3D.new()
			shell.name = "%sAura%d" % [source.name, i]
			shell.mesh = source.mesh
			shell.skin = source.skin
			shell.transform = source.transform
			shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shell.material_override = material
			shell.visible = false
			source.get_parent().add_child(shell)
			shell.skeleton = shell.get_path_to(skeleton)
			_shell_materials.append(material)
			_shells.append(shell)


func _build_wisps() -> void:
	_wisp_material = ParticleProcessMaterial.new()
	_wisp_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_wisp_material.emission_sphere_radius = 0.1
	_wisp_material.direction = Vector3.UP
	_wisp_material.spread = 35.0
	_wisp_material.initial_velocity_min = 0.05
	_wisp_material.initial_velocity_max = 0.4
	_wisp_material.damping_min = 0.6
	_wisp_material.damping_max = 1.2
	_wisp_material.scale_min = 0.6
	_wisp_material.scale_max = 1.4
	_wisp_material.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.3), Vector2(0.3, 1.0), Vector2(1, 0.6)])
	_wisp_material.color_ramp = AuraVisual.fade_ramp()
	_wisp_material.turbulence_enabled = true
	_wisp_material.turbulence_noise_strength = 1.4
	_wisp_material.turbulence_noise_scale = 2.5
	_wisp_material.turbulence_influence_min = 0.05
	_wisp_material.turbulence_influence_max = 0.15
	var draw := AuraVisual.particle_quad(0.14, 1.5)
	for bone_name: String in WISP_BONES:
		var bone := skeleton.find_bone("mixamorig_" + bone_name)
		if bone < 0:
			continue
		var wisp := GPUParticles3D.new()
		wisp.amount = 32
		wisp.lifetime = 1.2
		wisp.randomness = 0.4
		wisp.local_coords = false
		wisp.emitting = false
		wisp.process_material = _wisp_material
		wisp.draw_pass_1 = draw
		wisp.visibility_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
		wisp.top_level = true
		add_child(wisp)
		_wisps.append(wisp)
		_wisp_bones.append(bone)


func _build_light() -> void:
	_light = OmniLight3D.new()
	_light.light_color = AURA_COLOR
	_light.omni_range = 5.0
	_light.omni_attenuation = 1.6
	_light.light_energy = 0.0
	_light.top_level = true
	add_child(_light)


func _build_burst() -> void:
	var ring := ParticleProcessMaterial.new()
	ring.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	ring.emission_ring_axis = Vector3.UP
	ring.emission_ring_radius = 0.5
	ring.emission_ring_inner_radius = 0.3
	ring.emission_ring_height = 0.05
	ring.direction = Vector3.UP
	ring.spread = 12.0
	ring.initial_velocity_min = 0.2
	ring.initial_velocity_max = 1.0
	ring.radial_velocity_min = 5.0
	ring.radial_velocity_max = 9.0
	ring.gravity = Vector3(0, -0.6, 0)
	ring.damping_min = 3.5
	ring.damping_max = 6.0
	ring.scale_min = 1.2
	ring.scale_max = 2.6
	ring.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.4), Vector2(0.25, 1.0), Vector2(1, 1.4)])
	ring.color = DUST_COLOR
	ring.color_ramp = AuraVisual.fade_ramp()
	_dust_ring = GPUParticles3D.new()
	_dust_ring.amount = 140
	_dust_ring.lifetime = 1.4
	_dust_ring.one_shot = true
	_dust_ring.explosiveness = 0.95
	_dust_ring.emitting = false
	_dust_ring.local_coords = false
	_dust_ring.process_material = ring
	_dust_ring.draw_pass_1 = AuraVisual.particle_quad(0.55, 1.0)
	_dust_ring.visibility_aabb = AABB(Vector3(-10, -1, -10), Vector3(20, 4, 20))
	_dust_ring.top_level = true
	add_child(_dust_ring)

	var ground := ParticleProcessMaterial.new()
	ground.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	ground.emission_ring_axis = Vector3.UP
	ground.emission_ring_radius = 1.2
	ground.emission_ring_inner_radius = 0.4
	ground.emission_ring_height = 0.02
	ground.direction = Vector3.UP
	ground.spread = 20.0
	ground.initial_velocity_min = 0.3
	ground.initial_velocity_max = 1.0
	ground.radial_velocity_min = 0.8
	ground.radial_velocity_max = 2.0
	ground.gravity = Vector3(0, 0.4, 0)
	ground.damping_min = 1.0
	ground.damping_max = 2.0
	ground.scale_min = 0.5
	ground.scale_max = 1.3
	ground.color = Color(DUST_COLOR, DUST_COLOR.a * 0.6)
	ground.color_ramp = AuraVisual.fade_ramp()
	ground.turbulence_enabled = true
	ground.turbulence_noise_strength = 2.0
	_ground_dust = GPUParticles3D.new()
	_ground_dust.amount = 70
	_ground_dust.lifetime = 1.4
	_ground_dust.emitting = false
	_ground_dust.local_coords = false
	_ground_dust.process_material = ground
	_ground_dust.draw_pass_1 = AuraVisual.particle_quad(0.38, 1.0)
	_ground_dust.visibility_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 4, 10))
	_ground_dust.top_level = true
	add_child(_ground_dust)

	_ground_ring_material = ShaderMaterial.new()
	_ground_ring_material.shader = GROUND_RING_SHADER
	_ground_ring_material.set_shader_parameter("color", AURA_COLOR)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * SHOCKWAVE_RADIUS * 2.4
	_ground_ring = MeshInstance3D.new()
	_ground_ring.name = "GroundRing"
	_ground_ring.mesh = plane
	_ground_ring.material_override = _ground_ring_material
	_ground_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_ring.visible = false
	_ground_ring.top_level = true
	add_child(_ground_ring)

	_shockwave_material = ShaderMaterial.new()
	_shockwave_material.shader = SHOCKWAVE_SHADER
	_shockwave_material.set_shader_parameter("tint", AURA_COLOR)
	_shockwave_material.set_shader_parameter("strength", 0.12)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	_shockwave = MeshInstance3D.new()
	_shockwave.name = "Shockwave"
	_shockwave.mesh = sphere
	_shockwave.material_override = _shockwave_material
	_shockwave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shockwave.visible = false
	_shockwave.top_level = true
	add_child(_shockwave)


func _make_noise() -> NoiseTexture3D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.06
	noise.fractal_octaves = 3
	var texture := NoiseTexture3D.new()
	texture.width = 64
	texture.height = 64
	texture.depth = 64
	texture.seamless = true
	texture.normalize = true
	texture.noise = noise
	return texture
