class_name OpponentLegIK
extends SkeletonModifier3D
## Plants a fighter's feet: runs after ProceduralPose on the same skeleton and
## bends each leg (two-bone IK, knee pointing over the toes) so the ankle sits
## exactly over the foot's planted spot from OpponentFootwork, with the foot
## flat and turned the way it was set down. The hips can be shifted (weight
## onto one leg, a bounce, a stagger) and drop by themselves when a wide step
## would otherwise leave a foot short of the floor.
##
## A raised heel (toe-off) pivots the foot on the ball. Each leg has a weight:
## 0 hands it back to the animation and the pose layers (a kick, kneeling).
##
## Also records where a few bones ended up after every layer (fists, feet,
## head, spine), for hit detection and region lookups: Skeleton3D only shows
## the final pose while the modifiers run.

const PREFIX := "mixamorig_"
const SIDES := ["Left", "Right"]
## Sole-to-ankle height (m) in the rest pose, and ankle-to-ball distance.
const ANKLE_HEIGHT := 0.084
const BALL_FORWARD := 0.107
## Largest toe-off angle (deg) at heel 1.
const HEEL_ANGLE := 38.0
## Bones whose final positions are recorded (see `point`).
const RECORDED := ["Hips", "Spine1", "Spine2", "Neck", "Head", "HeadTop_End",
	"LeftArm", "LeftForeArm", "LeftHand", "LeftHandMiddle1",
	"RightArm", "RightForeArm", "RightHand", "RightHandMiddle1",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
	"RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"]

## Per leg (0 = left): planted sole position and toe yaw (world), heel lift
## 0..1 and IK weight 0..1.
var targets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var yaws: Array[float] = [0.0, 0.0]
var heels: Array[float] = [0.0, 0.0]
var weights: Array[float] = [0.0, 0.0]
## Hip translation (skeleton-space centimetres) on top of the pose.
var hip_shift := Vector3.ZERO
## The yaw (world) the body's visual faces, to turn feet relative to it.
var body_yaw := 0.0
## Per leg, after the last solve: how far (m) the ankle ended from its target,
## and how far (cm) the hips had to drop for the legs to reach.
var errors: Array[float] = [0.0, 0.0]
var drop := 0.0

var _bones := {}
var _recorded := PackedInt32Array()
var _points := PackedVector3Array()
var points_ready := false
## The skeleton's world transform when the points were recorded.
var _recorded_at := Transform3D.IDENTITY


func _validate_bone_names() -> void:
	_bones.clear()


## Final skeleton-space position of a recorded bone ("RightHandMiddle1", ...).
func point(bone_name: String) -> Vector3:
	var i := RECORDED.find(bone_name)
	if i < 0 or i >= _points.size():
		return Vector3.ZERO
	return _points[i]


## World position of a recorded bone where it was posed (the body may have
## moved since, before the next frame's pose).
func posed_point(bone_name: String) -> Vector3:
	return _recorded_at * point(bone_name)


## World position of a recorded bone, as last posed.
func world_point(bone_name: String) -> Vector3:
	var skeleton := get_skeleton()
	if skeleton == null:
		return Vector3.ZERO
	return skeleton.global_transform * point(bone_name)


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if _bones.is_empty():
		_cache(skeleton)
	var hips: int = _bones.get("Hips", -1)
	var inv := skeleton.global_transform.affine_inverse()
	var active := weights[0] > 0.001 or weights[1] > 0.001
	if hips >= 0 and (active or hip_shift.length_squared() > 0.0001):
		var pos := skeleton.get_bone_pose_position(hips) + hip_shift
		skeleton.set_bone_pose_position(hips, pos)
		if active:
			# Drop the hips if a leg can't reach its foot otherwise.
			drop = 0.0
			for side in 2:
				if weights[side] <= 0.001:
					continue
				var bones := _leg(side)
				var hip := skeleton.get_bone_global_pose(bones[0]).origin
				var ankle := inv * _ankle_target(side)
				var reach := _length(skeleton, bones) * 0.985
				var excess := hip.distance_to(ankle) - reach
				if excess > 0.0:
					drop = maxf(drop, excess * weights[side])
			if drop > 0.0:
				skeleton.set_bone_pose_position(hips, pos + Vector3.DOWN * minf(drop, 30.0))
	for side in 2:
		errors[side] = 0.0
		if weights[side] > 0.001:
			_solve(skeleton, inv, side)
			var ankle := skeleton.global_transform * skeleton.get_bone_global_pose(_leg(side)[2]).origin
			errors[side] = ankle.distance_to(_ankle_target(side))
	_record(skeleton)


## World ankle position for a foot planted at targets[side] with its heel raised.
func _ankle_target(side: int) -> Vector3:
	var yaw := yaws[side]
	var forward := Vector3(sin(yaw), 0.0, cos(yaw))
	var angle := deg_to_rad(HEEL_ANGLE * clampf(heels[side], 0.0, 1.0))
	# Pivot on the ball of the foot: the ankle swings up and forward.
	var back_y := ANKLE_HEIGHT
	var back_z := -BALL_FORWARD
	var y := back_y * cos(angle) - back_z * sin(angle)
	var z := back_y * sin(angle) + back_z * cos(angle)
	var ball := targets[side] + forward * BALL_FORWARD
	return ball + Vector3.UP * y + forward * z


func _solve(skeleton: Skeleton3D, inv: Transform3D, side: int) -> void:
	var w := clampf(weights[side], 0.0, 1.0)
	var bones := _leg(side)
	var up_leg := bones[0]
	var leg := bones[1]
	var foot := bones[2]
	var hip := skeleton.get_bone_global_pose(up_leg).origin
	var knee := skeleton.get_bone_global_pose(leg).origin
	var ankle := skeleton.get_bone_global_pose(foot).origin
	var foot_ref := skeleton.get_bone_global_pose(foot).basis.get_rotation_quaternion()
	var l1 := hip.distance_to(knee)
	var l2 := knee.distance_to(ankle)
	if l1 < 0.001 or l2 < 0.001:
		return
	var target := inv * _ankle_target(side)
	var offset := target - hip
	var dir := offset.normalized()
	var d := clampf(offset.length(), absf(l1 - l2) + 1.0, (l1 + l2) * 0.999)
	# The knee points over the toes, between where the body and the foot face.
	var turn := wrapf(yaws[side] - body_yaw, -PI, PI)
	var out := 1.0 if side == 0 else -1.0
	var pole := Quaternion(Vector3.UP, turn * 0.6) * Vector3(0.12 * out, 0.0, 1.0)
	var bend := pole - dir * pole.dot(dir)
	if bend.length_squared() < 1e-5:
		bend = Vector3.BACK - dir * dir.z
	bend = bend.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var knee_goal := hip + (dir * cos_a + bend * sqrt(1.0 - cos_a * cos_a)) * l1

	# Thigh: swing the knee to its goal.
	var thigh := skeleton.get_bone_global_pose(up_leg).basis.get_rotation_quaternion()
	var swing := _arc(knee - hip, knee_goal - hip)
	_set_global_rotation(skeleton, up_leg, swing * thigh, w)
	# Shin: swing the ankle to the target from wherever the knee now is.
	knee = skeleton.get_bone_global_pose(leg).origin
	ankle = skeleton.get_bone_global_pose(foot).origin
	var shin := skeleton.get_bone_global_pose(leg).basis.get_rotation_quaternion()
	var reach := knee + (target - knee).normalized() * l2
	_set_global_rotation(skeleton, leg, _arc(ankle - knee, reach - knee) * shin, w)
	# Foot: flat, turned to its planted yaw, pivoted onto the ball.
	var yawed := Quaternion(Vector3.UP, turn) * foot_ref
	var lateral := Quaternion(Vector3.UP, turn) * Vector3.RIGHT
	var pitch := deg_to_rad(HEEL_ANGLE * clampf(heels[side], 0.0, 1.0))
	_set_global_rotation(skeleton, foot, Quaternion(lateral, pitch) * yawed, w)


static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	if from.length_squared() < 1e-8 or to.length_squared() < 1e-8:
		return Quaternion.IDENTITY
	var a := from.normalized()
	var b := to.normalized()
	if a.dot(b) > 0.99999:
		return Quaternion.IDENTITY
	return Quaternion(a, b)


func _set_global_rotation(skeleton: Skeleton3D, bone: int, rotation: Quaternion, w: float) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_rotation := Quaternion.IDENTITY
	if parent >= 0:
		parent_rotation = skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var local := (parent_rotation.inverse() * rotation).normalized()
	skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(local, w).normalized())


func _leg(side: int) -> PackedInt32Array:
	var prefix: String = SIDES[side]
	return PackedInt32Array([_bones.get(prefix + "UpLeg", -1), _bones.get(prefix + "Leg", -1), _bones.get(prefix + "Foot", -1)])


func _length(skeleton: Skeleton3D, bones: PackedInt32Array) -> float:
	return skeleton.get_bone_rest(bones[1]).origin.length() + skeleton.get_bone_rest(bones[2]).origin.length()


func _record(skeleton: Skeleton3D) -> void:
	for i in _recorded.size():
		var bone := _recorded[i]
		if bone >= 0:
			_points[i] = skeleton.get_bone_global_pose(bone).origin
	_recorded_at = skeleton.global_transform
	points_ready = true


func _cache(skeleton: Skeleton3D) -> void:
	for i in skeleton.get_bone_count():
		_bones[skeleton.get_bone_name(i).trim_prefix(PREFIX)] = i
	_recorded.resize(RECORDED.size())
	_points.resize(RECORDED.size())
	for i in RECORDED.size():
		_recorded[i] = _bones.get(RECORDED[i], -1)
