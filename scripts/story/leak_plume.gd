class_name StoryLeakPlume
extends Node3D
## Aura pouring off a body whose nodes were just opened and that has no Ten
## yet: thick white smoke streaming up and off the whole body, faster and
## more ragged the stronger it is, with brighter jets tearing off the hands,
## shoulders and crown. `strength` 0..1 (eased); 0 switches everything off.
## Follows the player's bones; leaves its smoke behind in the world.

const JET_BONES := ["Head", "LeftHand", "RightHand", "LeftShoulder", "RightShoulder", "Hips"]
const AURA_COLOR := Color(0.92, 0.96, 1.0)

var strength := 0.0
var player: Player

var _shown := 0.0
var _skeleton: Skeleton3D
var _body: GPUParticles3D
var _body_material: ParticleProcessMaterial
var _jets: Array[GPUParticles3D] = []
var _jet_bones: PackedInt32Array = []
var _jet_material: ParticleProcessMaterial
var _chest := -1


func setup(player_: Player) -> void:
	player = player_
	_skeleton = player.animator.pose.get_skeleton()
	_chest = _skeleton.find_bone("mixamorig_Spine1")
	_build()


func _process(delta: float) -> void:
	if player == null:
		return
	_shown = lerpf(_shown, strength, 1.0 - exp(-(3.0 if strength > _shown else 1.5) * delta))
	var on := _shown > 0.02
	_body.emitting = on
	_body.amount_ratio = clampf(_shown, 0.05, 1.0)
	_body.global_position = _bone(_chest) + Vector3.DOWN * 0.15
	_body_material.initial_velocity_max = lerpf(0.4, 2.4, _shown)
	_body_material.gravity = Vector3(0, lerpf(0.4, 2.2, _shown), 0)
	_body_material.color = Color(AURA_COLOR, lerpf(0.25, 0.55, _shown))
	_body_material.turbulence_noise_strength = lerpf(1.0, 3.5, _shown)
	for i in _jets.size():
		_jets[i].emitting = _shown > 0.35
		_jets[i].amount_ratio = clampf((_shown - 0.3) * 1.4, 0.0, 1.0)
		_jets[i].global_position = _bone(_jet_bones[i])


func _bone(bone: int) -> Vector3:
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(bone).origin


func _build() -> void:
	_body_material = ParticleProcessMaterial.new()
	_body_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_body_material.emission_box_extents = Vector3(0.22, 0.6, 0.16)
	_body_material.direction = Vector3.UP
	_body_material.spread = 75.0
	_body_material.initial_velocity_min = 0.2
	_body_material.initial_velocity_max = 1.4
	_body_material.radial_velocity_min = 0.3
	_body_material.radial_velocity_max = 0.9
	_body_material.damping_min = 0.4
	_body_material.damping_max = 1.0
	_body_material.scale_min = 0.8
	_body_material.scale_max = 2.2
	_body_material.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.25), Vector2(0.3, 1.0), Vector2(1, 1.6)])
	_body_material.color_ramp = AuraVisual.fade_ramp()
	_body_material.turbulence_enabled = true
	_body_material.turbulence_noise_scale = 2.0
	_body_material.turbulence_influence_min = 0.08
	_body_material.turbulence_influence_max = 0.25
	_body = GPUParticles3D.new()
	_body.amount = 220
	_body.lifetime = 1.8
	_body.randomness = 0.5
	_body.local_coords = false
	_body.emitting = false
	_body.process_material = _body_material
	_body.draw_pass_1 = AuraVisual.particle_quad(0.22, 1.7)
	_body.visibility_aabb = AABB(Vector3(-5, -2, -5), Vector3(10, 9, 10))
	_body.top_level = true
	add_child(_body)

	_jet_material = ParticleProcessMaterial.new()
	_jet_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_jet_material.emission_sphere_radius = 0.06
	_jet_material.direction = Vector3.UP
	_jet_material.spread = 40.0
	_jet_material.initial_velocity_min = 1.2
	_jet_material.initial_velocity_max = 3.0
	_jet_material.damping_min = 1.5
	_jet_material.damping_max = 3.0
	_jet_material.gravity = Vector3(0, 1.6, 0)
	_jet_material.scale_min = 0.5
	_jet_material.scale_max = 1.2
	_jet_material.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.5), Vector2(0.2, 1.0), Vector2(1, 0.4)])
	_jet_material.color = Color(AURA_COLOR, 0.8)
	_jet_material.color_ramp = AuraVisual.fade_ramp()
	_jet_material.turbulence_enabled = true
	_jet_material.turbulence_noise_strength = 2.0
	var jet_draw := AuraVisual.particle_quad(0.12, 2.4)
	for bone_name: String in JET_BONES:
		var bone := _skeleton.find_bone("mixamorig_" + bone_name)
		if bone < 0:
			continue
		var jet := GPUParticles3D.new()
		jet.amount = 40
		jet.lifetime = 0.7
		jet.randomness = 0.5
		jet.local_coords = false
		jet.emitting = false
		jet.process_material = _jet_material
		jet.draw_pass_1 = jet_draw
		jet.visibility_aabb = AABB(Vector3(-3, -2, -3), Vector3(6, 6, 6))
		jet.top_level = true
		add_child(jet)
		_jets.append(jet)
		_jet_bones.append(bone)
