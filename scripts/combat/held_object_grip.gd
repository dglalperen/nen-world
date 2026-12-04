class_name HeldObjectGrip
extends SkeletonModifier3D
## The right hand around a held object. Runs after ProceduralPose (it is a
## later child of the skeleton), so it has the last word on the hand:
## - the fingers close around the grip (a fist around the stave);
## - the wrist turns so the stave points where HeldObjectHands.stave_aim()
##   says (skeleton space): forward and up when carried, cocked back and
##   brought through in a swing, laid back and whipped out in a throw.
##   The turn is the shortest one from where the arm put the stave.
##
## Hand bone axes on the X Bot (local, in its rest frame): -X runs along the
## fingers, -Y is the palm, +Z the knuckle line toward the thumb. The stave
## leaves the fist along +Z.

const PREFIX := "mixamorig_"

var hands: HeldObjectHands
## 0..1 eased: how much the hand is closed around something.
var _grip := 0.0
var _bones := {}


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or hands == null:
		return
	if _bones.is_empty():
		for name: String in ["RightHand", "RightHandIndex1", "RightHandPinky1"]:
			_bones[name] = skeleton.find_bone(PREFIX + name)
	var holding := hands.held != null
	_grip = lerpf(_grip, 1.0 if holding else 0.0, 1.0 - exp(-14.0 * delta))
	if _grip < 0.01:
		return
	var hand: int = _bones.RightHand
	if hand < 0:
		return
	var aim := hands.stave_aim()
	if aim != Vector3.ZERO:
		_aim_hand(skeleton, hand, aim.normalized(), _grip)
	_close_fingers(skeleton, _grip * hands.finger_curl())


## Turns the hand (in skeleton space) so its +Z, the stave, points along `aim`.
func _aim_hand(skeleton: Skeleton3D, hand: int, aim: Vector3, w: float) -> void:
	var rotation := skeleton.get_bone_global_pose(hand).basis.get_rotation_quaternion()
	var along := (rotation * Vector3.BACK).normalized()
	if along.dot(aim) < -0.98:
		aim = (aim + Vector3.UP * 0.2).normalized()
	var goal := along.slerp(aim, clampf(w, 0.0, 1.0))
	if along.is_equal_approx(goal):
		return
	var turn := Quaternion(along, goal)
	var parent := skeleton.get_bone_parent(hand)
	var parent_rotation := skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	skeleton.set_bone_pose_rotation(hand, (parent_rotation.inverse() * turn * rotation).normalized())


## Curls the right fingers around the knuckle line, as ProceduralPose closes
## a fist (whatever it did, this is the grip).
func _close_fingers(skeleton: Skeleton3D, curl: float) -> void:
	var index1: int = _bones.RightHandIndex1
	var pinky1: int = _bones.RightHandPinky1
	if index1 < 0 or pinky1 < 0:
		return
	var knuckles := (skeleton.get_bone_global_pose(pinky1).origin - skeleton.get_bone_global_pose(index1).origin).normalized()
	for finger: String in ProceduralPose.FINGERS:
		for j in 3:
			var bone := skeleton.find_bone("%sRightHand%s%d" % [PREFIX, finger, j + 1])
			_curl(skeleton, bone, knuckles, -ProceduralPose.FINGER_CURL[j] * 1.05, curl)
	for j in 3:
		var bone := skeleton.find_bone("%sRightHandThumb%d" % [PREFIX, j + 1])
		_curl(skeleton, bone, knuckles, -ProceduralPose.THUMB_CURL[j] * 1.2, curl)


## Sets `bone` to its rest-relative curl about the skeleton-space `axis`
## (absolute, so a fist ProceduralPose already made isn't curled twice).
func _curl(skeleton: Skeleton3D, bone: int, axis: Vector3, degrees: float, w: float) -> void:
	if bone < 0:
		return
	var parent := skeleton.get_bone_parent(bone)
	var parent_rotation := skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
	var turn := Quaternion(axis, deg_to_rad(degrees))
	var goal := (parent_rotation.inverse() * turn * parent_rotation * rest).normalized()
	skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(goal, clampf(w, 0.0, 1.0)).normalized())
