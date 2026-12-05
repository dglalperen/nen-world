class_name KoVisual
extends Node3D
## Ko, as seen at the fist (or whichever limb AuraFlow.ko_region names).
## Gathered at the core (once Ko is learned) it burns in front of the navel;
## released into a strike it travels to that limb, a fist or the kicking
## foot, at the snap's speed (AuraFlow.KO_SNAP_GAIN x the Ryu flow rate), so
## the leg lights up as the kick comes round and a slow snap is seen lagging.
##
## The shroud itself already collapses into the limb through AuraVisual's Ryu
## flow. This adds what only a full concentration has:
## - a hot, churning core of aura at the fist that throbs faster as it
##   charges, burning upward like a tongue of flame (glow_point `lift`),
## - a light that lets the fist glow on the body and the ground,
## - a crackle of short bright streaks snapping off the fist,
## - on release (AuraFlow.ko_spent): a flash, shreds of aura flung forward,
##   long licks of smoke torn off with them (stretched along their flight,
##   thinning away), a small pressure wave and a camera kick.
## - A novice's Ko (stats.ko_spill above 0) can't be held whole: the core
##   jitters and gutters, and aura keeps slopping out of the fist in heavy
##   licks that sag and drift off instead of staying gathered.

const GLOW_SHADER := preload("res://shaders/glow_point.gdshader")
const STREAK_SHADER := preload("res://shaders/aura_streak.gdshader")
const SHOCKWAVE_SHADER := preload("res://shaders/shockwave.gdshader")
## Bones the concentration point sits between, per Ko region.
const LIMB_POINTS := {
	AuraFlow.Region.RIGHT_ARM: ["RightHand", "RightHandMiddle1"],
	AuraFlow.Region.LEFT_ARM: ["LeftHand", "LeftHandMiddle1"],
	AuraFlow.Region.RIGHT_LEG: ["RightFoot", "RightToeBase"],
	AuraFlow.Region.LEFT_LEG: ["LeftFoot", "LeftToeBase"],
	AuraFlow.Region.TORSO: ["Hips", "Spine1"],
}
## The core point sits this far in front of the belly (m), outside the body.
const CORE_FORWARD := 0.2

## Set by AuraVisual before add_child.
var visual: AuraVisual

@export_group("Charging")
## Core quad size (m) at no / full charge.
@export var core_size := Vector2(0.2, 0.56)
## Heartbeat of the core (Hz) at no / full charge.
@export var pulse_rate := Vector2(1.6, 6.5)
@export var light_energy := 1.6
@export var light_range := 3.2
@export_group("Release")
@export var flash_time := 0.28
@export var shockwave_time := 0.26
@export var shockwave_radius := 0.9

var _points := {}
var _shown_charge := 0.0
var _phase := 0.0
var _flash := 0.0
var _flash_strength := 0.0
var _release_point := Vector3.ZERO
var _core: MeshInstance3D
var _core_material: ShaderMaterial
var _light: OmniLight3D
var _crackle: GPUParticles3D
var _shreds: GPUParticles3D
var _shred_material: ParticleProcessMaterial
var _smoke: GPUParticles3D
var _smoke_material: ParticleProcessMaterial
var _wave: MeshInstance3D
var _wave_material: ShaderMaterial
var _wave_time := -1.0
var _spill: GPUParticles3D
var _spill_material: ParticleProcessMaterial
var _jitter := 0.0
## Where the concentration is drawn: travels to the Ko region's point.
var _shown_point := Vector3.INF


func _ready() -> void:
	for region: int in LIMB_POINTS:
		var pair: Array = LIMB_POINTS[region]
		_points[region] = PackedInt32Array([
			visual.skeleton.find_bone("mixamorig_" + pair[0]),
			visual.skeleton.find_bone("mixamorig_" + pair[1]),
		])
	_build()
	visual.nen.flow.ko_spent.connect(_on_ko_spent)


func _process(delta: float) -> void:
	var flow := visual.nen.flow
	var goal := concentration_point()
	# The point travels with the aura: fast for a master's snap, visibly
	# late for a novice's.
	if _shown_point == Vector3.INF or flow.ko_charge <= 0.01:
		_shown_point = goal
	else:
		var rate := flow.stats.ryu_flow_rate * (AuraFlow.KO_SNAP_GAIN if flow.ko_locked else 1.5)
		_shown_point = _shown_point.lerp(goal, 1.0 - exp(-rate * delta))
	var point := _shown_point
	# The charge as shown: follows how much has actually gathered in the Ko
	# region, so it arrives with the flow instead of before it. At the core
	# (a wide region) it is the charge itself.
	var gathered := 1.0 if flow.ko_region == AuraFlow.Region.TORSO else flow.ko_arrival(flow.ko_region)
	var target := flow.ko_charge * lerpf(0.35, 1.0, gathered) if flow.ko_charge > 0.0 else 0.0
	_shown_charge = lerpf(_shown_charge, target, 1.0 - exp(-10.0 * delta))
	var c := _shown_charge * clampf(visual.shown_intensity, 0.0, 1.6)

	_phase += delta * lerpf(pulse_rate.x, pulse_rate.y, c) * TAU
	var beat := pow(0.5 + 0.5 * sin(_phase), 4.0)

	_flash = maxf(0.0, _flash - delta / flash_time)
	var flash := _flash * _flash * _flash_strength
	var core_point := point if _flash <= 0.0 else _release_point.lerp(point, 0.5)

	var spill := visual.nen.aura.stats.ko_spill
	var gutter := 1.0
	if spill > 0.0:
		# The concentration won't hold still: uneven surges and dips.
		_jitter += delta
		var n := sin(_jitter * 17.0) * sin(_jitter * 6.3 + 0.7) + 0.5 * sin(_jitter * 29.0)
		gutter = 1.0 - spill * 0.3 * (0.5 + 0.5 * n)
	var core_strength := smoothstep(0.03, 0.5, c) * (0.85 + 0.3 * beat * c) * gutter
	_core.visible = core_strength > 0.01 or flash > 0.01
	if _core.visible:
		var size := lerpf(core_size.x, core_size.y, c) * (1.0 + 0.12 * beat * c) + flash * 1.1
		_core.global_position = core_point
		_core.scale = Vector3.ONE * size
		_core_material.set_shader_parameter("strength", core_strength + flash * 1.5)
		_core_material.set_shader_parameter("roil", 0.35 + 0.5 * c)

	_light.global_position = core_point
	var lit := minf(c, 1.15)
	_light.light_energy = light_energy * (lit * lit * (0.8 + 0.35 * beat) + flash * 2.0)
	_light.omni_range = light_range * (0.6 + 0.4 * c) + flash * 1.5
	_light.visible = _light.light_energy > 0.01

	_crackle.global_position = point
	_crackle.emitting = c > 0.2
	_crackle.amount_ratio = clampf(pow(c, 1.5), 0.05, 1.0)

	var spilling := spill * smoothstep(0.08, 0.4, c)
	_spill.emitting = spilling > 0.02
	if _spill.emitting:
		_spill.global_position = point
		_spill.amount_ratio = clampf(0.25 + spilling, 0.0, 1.0)
		_spill_material.color = Color(visual.aura_color, 0.35 + 0.35 * spilling)

	_update_wave(delta)


## Where Ko gathers right now (between the bones of the Ko limb's fist or foot).
func concentration_point() -> Vector3:
	var region := visual.nen.flow.ko_region
	var bones: PackedInt32Array = _points.get(region, _points[AuraFlow.Region.RIGHT_ARM])
	var at := visual.bone_position(bones[0]).lerp(visual.bone_position(bones[1]), 0.5)
	if region == AuraFlow.Region.TORSO:
		at += visual.player.visual.global_basis.z.normalized() * CORE_FORWARD
	return at


func _on_ko_spent(charge: float) -> void:
	var s := clampf(charge, 0.0, 1.0)
	if s < 0.05:
		return
	var point := _shown_point if _shown_point != Vector3.INF else concentration_point()
	var forward := visual.player.visual.global_basis.z.normalized()
	_release_point = point
	_flash = 1.0
	_flash_strength = 0.35 + 0.65 * s

	_shred_material.direction = (forward + Vector3.UP * 0.08).normalized()
	_shreds.global_position = point
	_shreds.amount_ratio = 0.3 + 0.7 * s
	_shreds.restart()
	_smoke_material.direction = (forward + Vector3.UP * 0.15).normalized()
	_smoke.global_position = point
	_smoke.amount_ratio = 0.3 + 0.7 * s
	_smoke.restart()

	_wave_time = 0.0
	_wave.global_position = point + forward * 0.15
	_wave.visible = true
	visual.player.camera_rig.add_trauma(0.25 + 0.35 * s)
	visual.player.camera_rig.kick_fov(3.0 + 5.0 * s)


func _update_wave(delta: float) -> void:
	if _wave_time < 0.0:
		return
	_wave_time += delta
	var t := _wave_time / shockwave_time
	if t >= 1.0:
		_wave_time = -1.0
		_wave.visible = false
		return
	var eased := 1.0 - pow(1.0 - t, 3.0)
	_wave.scale = Vector3.ONE * lerpf(0.15, shockwave_radius * _flash_strength, eased)
	_wave_material.set_shader_parameter("progress", t)


# --- Construction -----------------------------------------------------------
# GPUParticles3D are left unnamed before add_child (see AuraVisual).

func _build() -> void:
	var color := visual.aura_color

	_core_material = ShaderMaterial.new()
	_core_material.shader = GLOW_SHADER
	_core_material.set_shader_parameter("color", color)
	_core_material.set_shader_parameter("energy", 5.0)
	_core_material.set_shader_parameter("core", 0.22)
	_core_material.set_shader_parameter("halo", 0.45)
	_core_material.set_shader_parameter("roil_speed", 3.0)
	_core_material.set_shader_parameter("pull", 0.1)
	_core_material.set_shader_parameter("lift", 0.75)
	_core_material.set_shader_parameter("noise_tex", visual.noise)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_core = MeshInstance3D.new()
	_core.name = "KoCore"
	_core.mesh = quad
	_core.material_override = _core_material
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core.top_level = true
	_core.visible = false
	add_child(_core)

	_light = OmniLight3D.new()
	_light.light_color = color
	_light.omni_range = light_range
	_light.omni_attenuation = 1.8
	_light.shadow_enabled = false
	_light.light_energy = 0.0
	_light.top_level = true
	add_child(_light)

	# Crackle: short, fast streaks snapping out of the fist in every direction.
	var crackle := ParticleProcessMaterial.new()
	crackle.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	crackle.emission_sphere_radius = 0.07
	crackle.direction = Vector3.UP
	crackle.spread = 180.0
	crackle.initial_velocity_min = 1.2
	crackle.initial_velocity_max = 3.2
	crackle.gravity = Vector3(0, 1.5, 0)
	crackle.damping_min = 6.0
	crackle.damping_max = 10.0
	crackle.particle_flag_align_y = true
	crackle.scale_min = 0.5
	crackle.scale_max = 1.1
	crackle.color = Color(color, 0.9)
	crackle.color_ramp = AuraVisual.fade_ramp()
	_crackle = GPUParticles3D.new()
	_crackle.amount = 28
	_crackle.lifetime = 0.16
	_crackle.randomness = 0.6
	_crackle.emitting = false
	_crackle.local_coords = false
	_crackle.process_material = crackle
	_crackle.draw_pass_1 = _streak_quad(Vector2(0.012, 0.11), 3.5)
	_crackle.visibility_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3, 3, 3))
	_crackle.top_level = true
	add_child(_crackle)

	# Release: bright shreds flung forward, slowing hard.
	_shred_material = ParticleProcessMaterial.new()
	_shred_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_shred_material.emission_sphere_radius = 0.08
	_shred_material.direction = Vector3.FORWARD
	_shred_material.spread = 24.0
	_shred_material.initial_velocity_min = 7.0
	_shred_material.initial_velocity_max = 15.0
	_shred_material.damping_min = 14.0
	_shred_material.damping_max = 22.0
	_shred_material.particle_flag_align_y = true
	_shred_material.scale_min = 0.4
	_shred_material.scale_max = 1.5
	_shred_material.scale_curve = AuraVisual.curve_texture([Vector2(0, 1.0), Vector2(1, 0.3)])
	_shred_material.color = Color(color, 1.0)
	_shred_material.color_ramp = AuraVisual.fade_ramp()
	_shreds = GPUParticles3D.new()
	_shreds.amount = 56
	_shreds.lifetime = 0.45
	_shreds.one_shot = true
	_shreds.explosiveness = 0.92
	_shreds.randomness = 0.4
	_shreds.emitting = false
	_shreds.local_coords = false
	_shreds.process_material = _shred_material
	_shreds.draw_pass_1 = _streak_quad(Vector2(0.026, 0.36), 2.2)
	_shreds.visibility_aabb = AABB(Vector3(-5, -5, -5), Vector3(10, 10, 10))
	_shreds.top_level = true
	add_child(_shreds)

	# Release: torn smoke following the shreds, slower and swirling.
	_smoke_material = ParticleProcessMaterial.new()
	_smoke_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_smoke_material.emission_sphere_radius = 0.1
	_smoke_material.direction = Vector3.FORWARD
	_smoke_material.spread = 32.0
	_smoke_material.initial_velocity_min = 2.5
	_smoke_material.initial_velocity_max = 7.0
	_smoke_material.damping_min = 6.0
	_smoke_material.damping_max = 9.0
	_smoke_material.gravity = Vector3(0, 0.8, 0)
	_smoke_material.particle_flag_align_y = true
	_smoke_material.scale_min = 0.7
	_smoke_material.scale_max = 1.5
	_smoke_material.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.6), Vector2(0.3, 1.0), Vector2(1, 0.8)])
	_smoke_material.color = Color(color, 0.55)
	_smoke_material.color_ramp = AuraVisual.lick_ramp()
	_smoke_material.turbulence_enabled = true
	_smoke_material.turbulence_noise_strength = 2.0
	_smoke_material.turbulence_noise_scale = 1.5
	_smoke_material.turbulence_influence_min = 0.1
	_smoke_material.turbulence_influence_max = 0.25
	_smoke = GPUParticles3D.new()
	_smoke.amount = 40
	_smoke.lifetime = 0.8
	_smoke.one_shot = true
	_smoke.explosiveness = 0.85
	_smoke.randomness = 0.5
	_smoke.emitting = false
	_smoke.local_coords = false
	_smoke.process_material = _smoke_material
	_smoke.draw_pass_1 = AuraVisual.lick_quad(Vector2(0.09, 0.5), 1.8)
	_smoke.visibility_aabb = AABB(Vector3(-5, -5, -5), Vector3(10, 10, 10))
	_smoke.top_level = true
	add_child(_smoke)

	# Spill: a novice's Ko slops out of the fist. Heavy, slow puffs that sag
	# off the knuckles, then lose their hold and drift away.
	_spill_material = ParticleProcessMaterial.new()
	_spill_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_spill_material.emission_sphere_radius = 0.09
	_spill_material.direction = Vector3.DOWN
	_spill_material.spread = 75.0
	_spill_material.initial_velocity_min = 0.3
	_spill_material.initial_velocity_max = 0.9
	_spill_material.gravity = Vector3(0, -0.5, 0)
	_spill_material.damping_min = 1.5
	_spill_material.damping_max = 2.5
	_spill_material.particle_flag_align_y = true
	_spill_material.scale_min = 0.7
	_spill_material.scale_max = 1.3
	_spill_material.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.5), Vector2(0.35, 1.0), Vector2(1, 0.9)])
	_spill_material.color = Color(color, 0.5)
	_spill_material.color_ramp = AuraVisual.lick_ramp()
	_spill_material.turbulence_enabled = true
	_spill_material.turbulence_noise_strength = 1.8
	_spill_material.turbulence_noise_scale = 1.6
	_spill_material.turbulence_noise_speed = Vector3(0.0, 0.6, 0.0)
	_spill_material.turbulence_influence_min = 0.1
	_spill_material.turbulence_influence_max = 0.3
	_spill = GPUParticles3D.new()
	_spill.amount = 36
	_spill.lifetime = 0.9
	_spill.randomness = 0.5
	_spill.emitting = false
	_spill.local_coords = false
	_spill.process_material = _spill_material
	_spill.draw_pass_1 = AuraVisual.lick_quad(Vector2(0.07, 0.3), 1.7)
	_spill.visibility_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
	_spill.top_level = true
	add_child(_spill)

	# A small pressure wave at the fist.
	_wave_material = ShaderMaterial.new()
	_wave_material.shader = SHOCKWAVE_SHADER
	_wave_material.set_shader_parameter("tint", color)
	_wave_material.set_shader_parameter("strength", 0.06)
	_wave_material.set_shader_parameter("tint_amount", 0.08)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 32
	sphere.rings = 16
	_wave = MeshInstance3D.new()
	_wave.name = "KoWave"
	_wave.mesh = sphere
	_wave.material_override = _wave_material
	_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wave.visible = false
	_wave.top_level = true
	add_child(_wave)


## Velocity-aligned streak quad for particles; colour from the process material.
func _streak_quad(size: Vector2, energy: float) -> QuadMesh:
	var material := ShaderMaterial.new()
	material.shader = STREAK_SHADER
	material.set_shader_parameter("energy", energy)
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = material
	return quad
