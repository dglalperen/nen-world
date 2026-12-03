class_name PlayerAnimator
extends Node
## Builds and drives the character's AnimationTree from movement state.
##
## Locomotion is a 1D blend space keyed by real ground speed (m/s): each clip
## sits at the speed it was authored at, so blending never slides the feet.
## Above the run clip's speed, playback speeds up instead.
## Until real jump/fall clips are imported, the air pose is a held frame of
## the run cycle. A ProceduralPose modifier layers breathing and Nen stances on top.

@export var model_path: NodePath = ^"../Visual/LeanPivot/Model"

@export_group("Clip ground speeds")
## Ground speed (m/s) each clip was authored at. Measure with tools/measure_clip_speed.gd.
@export var walk_clip_speed := 1.67
@export var run_clip_speed := 3.68

@export_group("Air")
@export var air_pose_clip := "run"
@export_range(0.0, 1.0) var air_pose_phase := 0.3

const LOOPING_CLIPS := ["idle", "walk", "run"]
const P_LOCOMOTION := &"parameters/locomotion/blend_position"
const P_SPEED_SCALE := &"parameters/speed_scale/scale"
const P_AIR_AMOUNT := &"parameters/air_blend/blend_amount"
const P_AIR_SEEK := &"parameters/air_seek/seek_request"

var tree: AnimationTree
var pose: ProceduralPose
var _player: AnimationPlayer
var _locomotion := 0.0
var _air := 0.0
var _air_time := 0.0


func _ready() -> void:
	var model := get_node(model_path)
	var players := model.find_children("*", "AnimationPlayer", true, false)
	assert(not players.is_empty(), "Character model has no AnimationPlayer")
	_player = players[0]
	for clip: String in LOOPING_CLIPS:
		if _player.has_animation(clip):
			_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_build_tree()
	pose = ProceduralPose.new()
	pose.name = "ProceduralPose"
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	skeleton.add_child(pose)


func update_locomotion(ground_speed: float, on_floor: bool, delta: float) -> void:
	_locomotion = lerpf(_locomotion, minf(ground_speed, run_clip_speed), 1.0 - exp(-12.0 * delta))
	tree.set(P_LOCOMOTION, _locomotion)
	tree.set(P_SPEED_SCALE, maxf(1.0, ground_speed / run_clip_speed))

	_air_time = 0.0 if on_floor else _air_time + delta
	var target_air := 1.0 if _air_time > 0.08 else 0.0
	var sharpness := 12.0 if target_air > _air else 22.0
	_air = lerpf(_air, target_air, 1.0 - exp(-sharpness * delta))
	tree.set(P_AIR_AMOUNT, _air)
	tree.set(P_AIR_SEEK, air_pose_phase * _player.get_animation(air_pose_clip).length)


func _build_tree() -> void:
	var locomotion := AnimationNodeBlendSpace1D.new()
	locomotion.add_blend_point(_clip("idle"), 0.0, -1, &"idle")
	locomotion.add_blend_point(_clip("walk"), walk_clip_speed, -1, &"walk")
	locomotion.add_blend_point(_clip("run"), run_clip_speed, -1, &"run")
	locomotion.min_space = 0.0
	locomotion.max_space = run_clip_speed

	var root := AnimationNodeBlendTree.new()
	root.add_node(&"locomotion", locomotion, Vector2(0, 0))
	root.add_node(&"speed_scale", AnimationNodeTimeScale.new(), Vector2(200, 0))
	root.add_node(&"air_pose", _clip(air_pose_clip), Vector2(0, 200))
	root.add_node(&"air_seek", AnimationNodeTimeSeek.new(), Vector2(200, 200))
	root.add_node(&"air_blend", AnimationNodeBlend2.new(), Vector2(400, 100))
	root.connect_node(&"speed_scale", 0, &"locomotion")
	root.connect_node(&"air_seek", 0, &"air_pose")
	root.connect_node(&"air_blend", 0, &"speed_scale")
	root.connect_node(&"air_blend", 1, &"air_seek")
	root.connect_node(&"output", 0, &"air_blend")

	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	tree.tree_root = root
	_player.get_parent().add_child(tree)
	tree.anim_player = tree.get_path_to(_player)
	tree.active = true


func _clip(clip_name: String) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = clip_name
	return node
