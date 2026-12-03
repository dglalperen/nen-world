class_name LimbIK
extends RefCounted
## Two-bone reach for ProceduralPose overlays, shared by the basic Hatsu poses
## (Cling's hands and feet on a wall, the shaping hands of a conjured slab, the
## guiding arm of a puppet line).
##
## Overlays can only add rotations, so this works out the rotations that take
## the limb from its animated pose to the goal and hands them to
## `pose.add_rotation`: the upper bone swings onto the solved direction and
## rolls so the elbow or knee bends as a true hinge toward the pole, the lower
## bone swings onto its direction, and the hand or foot can be turned to face
## a surface. Everything is in skeleton space (+X left, +Y up, +Z forward;
## centimetres on the X Bot, whose skeleton is scaled 0.01).

enum Limb { LEFT_ARM, RIGHT_ARM, LEFT_LEG, RIGHT_LEG }

const PREFIX := "mixamorig_"
## Upper, lower, end bone and a bone past the end (to read the hand or foot's direction).
const CHAINS := [
	["LeftArm", "LeftForeArm", "LeftHand", "LeftHandMiddle1"],
	["RightArm", "RightForeArm", "RightHand", "RightHandMiddle1"],
	["LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase"],
	["RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"],
]
## Direction the lower bone folds toward when the joint bends, in skeleton space
## at rest (arms in a T-pose fold forward, knees fold backward).
const FOLD := [Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(0, 0, -1)]
## Palm / sole normal at rest (T-pose palms face down).
const END_NORMAL_REST := Vector3(0, -1, 0)
## Keeps a fully stretched limb from snapping straight (share of full length).
const MAX_REACH := 0.995
const FINGER_NAMES := ["Index", "Middle", "Ring", "Pinky", "Thumb"]

var skeleton: Skeleton3D
var valid := false
var _ids: Array[PackedInt32Array] = []
## Hinge axis (in the upper bone's local frame), the end bone's forward and
## palm/sole normal (in its local frame), per limb.
var _hinge_local: Array[Vector3] = []
var _end_forward_local: Array[Vector3] = []
var _end_normal_local: Array[Vector3] = []


func _init(skeleton_: Skeleton3D) -> void:
	skeleton = skeleton_
	valid = true
	for limb in CHAINS.size():
		var ids := PackedInt32Array()
		for bone_name: String in CHAINS[limb]:
			ids.append(skeleton.find_bone(PREFIX + bone_name))
		if ids.has(-1):
			valid = false
			return
		_ids.append(ids)
		var upper := skeleton.get_bone_global_rest(ids[0])
		var lower := skeleton.get_bone_global_rest(ids[1])
		var end := skeleton.get_bone_global_rest(ids[2])
		var tip := skeleton.get_bone_global_rest(ids[3])
		var upper_dir := (lower.origin - upper.origin).normalized()
		var hinge: Vector3 = upper_dir.cross(FOLD[limb]).normalized()
		_hinge_local.append(upper.basis.orthonormalized().inverse() * hinge)
		var forward := (tip.origin - end.origin).normalized()
		var normal := (END_NORMAL_REST - forward * END_NORMAL_REST.dot(forward)).normalized()
		var end_inv := end.basis.orthonormalized().inverse()
		_end_forward_local.append(end_inv * forward)
		_end_normal_local.append(end_inv * normal)


## The skeleton's transform as drawn (interpolated between physics ticks).
func skeleton_transform() -> Transform3D:
	return skeleton.get_global_transform_interpolated()


## World point -> skeleton space.
func to_skeleton(world: Vector3) -> Vector3:
	return skeleton_transform().affine_inverse() * world


## World direction -> skeleton space (normalised).
func dir_to_skeleton(world_dir: Vector3) -> Vector3:
	return (skeleton_transform().basis.inverse() * world_dir).normalized()


## Bone position (animated pose, before this frame's overlays) in world space.
func bone_world(bone_name: String) -> Vector3:
	var bone := skeleton.find_bone(PREFIX + bone_name)
	return skeleton_transform() * skeleton.get_bone_global_pose(bone).origin


## Position of the limb's end joint (wrist / ankle), skeleton space.
func end_position(limb: int) -> Vector3:
	return skeleton.get_bone_global_pose(_ids[limb][2]).origin


## Position of the limb's root joint (shoulder / hip), skeleton space.
func root_position(limb: int) -> Vector3:
	return skeleton.get_bone_global_pose(_ids[limb][0]).origin


## Full length of the limb (upper + lower), skeleton units.
func length(limb: int) -> float:
	var ids := _ids[limb]
	var s := skeleton.get_bone_global_pose(ids[0]).origin
	var e := skeleton.get_bone_global_pose(ids[1]).origin
	var w := skeleton.get_bone_global_pose(ids[2]).origin
	return s.distance_to(e) + e.distance_to(w)


## Adds the rotations that put `limb`'s wrist or ankle at `goal` (skeleton
## space), bending toward `pole` (a direction). `weight` blends from the
## animated pose. If `end_forward` is given, the hand or foot is also turned so
## its fingers / toes point along it with the palm / sole facing `end_normal`.
## Returns the rotation added to the hand or foot (skeleton space), for curl_fingers.
func reach(pose: ProceduralPose, limb: int, goal: Vector3, pole: Vector3, weight: float,
		end_forward := Vector3.ZERO, end_normal := Vector3.ZERO) -> Quaternion:
	if not valid or weight < 0.001:
		return Quaternion.IDENTITY
	weight = minf(weight, 1.0)
	var ids := _ids[limb]
	var names: Array = CHAINS[limb]
	var g_upper := skeleton.get_bone_global_pose(ids[0])
	var g_end := skeleton.get_bone_global_pose(ids[2])
	var s := g_upper.origin
	var e := skeleton.get_bone_global_pose(ids[1]).origin
	var w := g_end.origin
	var l1 := s.distance_to(e)
	var l2 := e.distance_to(w)
	if l1 < 1e-4 or l2 < 1e-4:
		return Quaternion.IDENTITY

	var target := w.lerp(goal, weight)
	var to := target - s
	var dist := clampf(to.length(), absf(l1 - l2) + 0.02 * (l1 + l2), (l1 + l2) * MAX_REACH)
	var dir := to.normalized() if to.length_squared() > 1e-8 else (e - s).normalized()
	var bend := pole - dir * pole.dot(dir)
	if bend.length_squared() < 1e-6:
		bend = _any_perpendicular(dir)
	bend = bend.normalized()
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var upper := dir * cos_a + bend * sqrt(1.0 - cos_a * cos_a)
	var lower := (dir * dist - upper * l1).normalized()

	# Upper bone: swing onto its direction, then roll so the hinge lies across
	# the bend plane (the elbow / knee folds the way it is built to).
	var q_upper := _arc((e - s).normalized(), upper)
	var hinge := q_upper * (g_upper.basis.orthonormalized() * _hinge_local[limb])
	var hinge_want := -dir.cross(bend).normalized()
	var flat := hinge - upper * hinge.dot(upper)
	if flat.length_squared() > 1e-6:
		flat = flat.normalized()
		var roll := atan2(upper.dot(flat.cross(hinge_want)), flat.dot(hinge_want))
		q_upper = Quaternion(upper, roll * weight) * q_upper
	_emit(pose, names[0], q_upper)

	var q_lower := _arc((q_upper * (w - e)).normalized(), lower)
	_emit(pose, names[1], q_lower)

	var carried := q_lower * q_upper
	if end_forward.length_squared() < 1e-6:
		return carried
	var b := Basis(carried) * g_end.basis.orthonormalized()
	var f_now := (b * _end_forward_local[limb]).normalized()
	var n_now := b * _end_normal_local[limb]
	n_now = (n_now - f_now * n_now.dot(f_now)).normalized()
	var f_want := end_forward.normalized()
	var n_want := end_normal - f_want * end_normal.dot(f_want)
	if n_want.length_squared() < 1e-6:
		return carried
	n_want = n_want.normalized()
	var now := Basis(f_now, n_now, f_now.cross(n_now))
	var want := Basis(f_want, n_want, f_want.cross(n_want))
	var q_end := Quaternion.IDENTITY.slerp((want * now.transposed()).get_rotation_quaternion(), weight)
	_emit(pose, names[2], q_end)
	return q_end * carried


## Curls one hand's fingers (degrees per finger: index, middle, ring, pinky,
## thumb; spread over the three joints) after `hand_rotation` (from reach)
## turned the hand. Positive closes the hand, negative bends the fingers back.
func curl_fingers(pose: ProceduralPose, side: int, hand_rotation: Quaternion, curls: Array, weight: float) -> void:
	if weight < 0.001:
		return
	var prefix := "Left" if side == 0 else "Right"
	var index1 := skeleton.find_bone(PREFIX + prefix + "HandIndex1")
	var pinky1 := skeleton.find_bone(PREFIX + prefix + "HandPinky1")
	if index1 < 0 or pinky1 < 0:
		return
	var knuckles := skeleton.get_bone_global_pose(pinky1).origin - skeleton.get_bone_global_pose(index1).origin
	var axis := (hand_rotation * knuckles).normalized()
	var sgn := 1.0 if side == 0 else -1.0
	const SHARE := [0.4, 0.35, 0.25]
	for f in FINGER_NAMES.size():
		var amount: float = curls[f] * weight
		if absf(amount) < 0.01:
			continue
		for j in 3:
			pose.add_rotation("%sHand%s%d" % [prefix, FINGER_NAMES[f], j + 1], axis, sgn * amount * SHARE[j])


## Turns one bone so the direction from it to `child_bone` points along
## `direction` (skeleton space), blended by `weight`.
func aim_bone(pose: ProceduralPose, bone_name: String, child_bone: String, direction: Vector3, weight: float) -> void:
	if weight < 0.001:
		return
	var a := skeleton.find_bone(PREFIX + bone_name)
	var b := skeleton.find_bone(PREFIX + child_bone)
	if a < 0 or b < 0:
		return
	var now := skeleton.get_bone_global_pose(b).origin - skeleton.get_bone_global_pose(a).origin
	if now.length_squared() < 1e-8:
		return
	_emit(pose, bone_name, Quaternion.IDENTITY.slerp(_arc(now.normalized(), direction.normalized()), weight))


func _emit(pose: ProceduralPose, bone_name: String, q: Quaternion) -> void:
	q = q.normalized()
	var angle := q.get_angle()
	if angle < 1e-4 or not q.is_finite():
		return
	pose.add_rotation(bone_name, q.get_axis(), rad_to_deg(angle))


## Shortest rotation taking unit vector `from` onto unit vector `to`.
static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	var d := from.dot(to)
	if d > 0.99999:
		return Quaternion.IDENTITY
	if d < -0.99999:
		return Quaternion(_any_perpendicular(from), PI)
	return Quaternion(from, to)


static func _any_perpendicular(v: Vector3) -> Vector3:
	var other := Vector3.UP if absf(v.y) < 0.9 else Vector3.RIGHT
	return v.cross(other).normalized()
