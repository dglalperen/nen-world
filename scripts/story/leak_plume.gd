class_name StoryLeakPlume
extends Node3D
## Aura pouring off a body whose nodes were just opened and that has no Ten
## yet, drawn in the same language as the held aura but with nobody holding
## it: a huge, ragged silhouette flame (AuraFlame, `wild`) gushing up off the
## whole body, long streaks of smoke tearing off it and streaming away, and
## brighter jets licking off the hands, shoulders and crown. Faster and more
## ragged the stronger it is. `strength` 0..1 (eased); 0 switches everything
## off. Follows the player's bones; leaves its smoke behind in the world.

const JET_BONES := ["Head", "LeftHand", "RightHand", "LeftShoulder", "RightShoulder", "Hips"]
const AURA_COLOR := Color(0.92, 0.96, 1.0)

var strength := 0.0
var player: Player

var _shown := 0.0
var _skeleton: Skeleton3D
var _flame: AuraFlame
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
	# The gush itself: a Ren-sized flame, wilder than any held aura.
	_flame.intensity = lerpf(1.0, 4.2, _shown) if on else 0.0
	_flame.opacity = smoothstep(0.02, 0.3, _shown) * 0.9
	_flame.wild = clampf(0.4 + 0.6 * _shown, 0.0, 1.0)
	_flame.update(delta)
	_body.emitting = on
	_body.amount_ratio = clampf(_shown, 0.05, 1.0)
	_body.global_position = _bone(_chest) + Vector3.DOWN * 0.15
	_body_material.initial_velocity_max = lerpf(0.5, 2.6, _shown)
	_body_material.gravity = Vector3(0, lerpf(0.5, 2.4, _shown), 0)
	_body_material.color = Color(AURA_COLOR, lerpf(0.2, 0.45, _shown))
	_body_material.turbulence_noise_strength = lerpf(1.0, 3.0, _shown)
	for i in _jets.size():
		_jets[i].emitting = _shown > 0.35
		_jets[i].amount_ratio = clampf((_shown - 0.3) * 1.4, 0.0, 1.0)
		_jets[i].global_position = _bone(_jet_bones[i])


func _bone(bone: int) -> Vector3:
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(bone).origin


# GPUParticles3D stay unnamed before add_child (see AuraVisual).
func _build() -> void:
	var visual := player.get_node_or_null(^"AuraVisual") as AuraVisual
	var noise: Texture3D = visual.noise if visual else null
	_flame = AuraFlame.new()
	_flame.name = "PlumeFlame"
	add_child(_flame)
	_flame.setup(_skeleton, noise, AURA_COLOR)
	_flame.ren_ceiling = 3.5

	# Long streaks of smoke tearing off the body and streaming up and away.
	_body_material = AuraVisual.lick_process_material()
	_body_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_body_material.emission_box_extents = Vector3(0.22, 0.6, 0.16)
	_body_material.spread = 60.0
	_body_material.initial_velocity_min = 0.3
	_body_material.initial_velocity_max = 1.6
	_body_material.radial_velocity_min = 0.2
	_body_material.radial_velocity_max = 0.7
	_body_material.damping_min = 0.4
	_body_material.damping_max = 1.0
	_body_material.scale_min = 0.8
	_body_material.scale_max = 1.6
	_body_material.turbulence_noise_scale = 2.0
	_body_material.turbulence_influence_min = 0.05
	_body_material.turbulence_influence_max = 0.16
	_body = GPUParticles3D.new()
	_body.amount = 120
	_body.lifetime = 1.6
	_body.randomness = 0.5
	_body.local_coords = false
	_body.emitting = false
	_body.process_material = _body_material
	_body.draw_pass_1 = AuraVisual.lick_quad(Vector2(0.16, 0.6), 1.6)
	_body.visibility_aabb = AABB(Vector3(-5, -2, -5), Vector3(10, 9, 10))
	_body.top_level = true
	add_child(_body)

	# Brighter, quicker licks off the hands, shoulders and crown.
	_jet_material = AuraVisual.lick_process_material()
	_jet_material.emission_sphere_radius = 0.06
	_jet_material.spread = 35.0
	_jet_material.initial_velocity_min = 1.2
	_jet_material.initial_velocity_max = 2.8
	_jet_material.damping_min = 1.5
	_jet_material.damping_max = 3.0
	_jet_material.gravity = Vector3(0, 1.6, 0)
	_jet_material.scale_min = 0.6
	_jet_material.scale_max = 1.2
	_jet_material.color = Color(AURA_COLOR, 0.7)
	_jet_material.turbulence_noise_strength = 1.6
	var jet_draw := AuraVisual.lick_quad(Vector2(0.07, 0.42), 2.2)
	for bone_name: String in JET_BONES:
		var bone := _skeleton.find_bone("mixamorig_" + bone_name)
		if bone < 0:
			continue
		var jet := GPUParticles3D.new()
		jet.amount = 26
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
