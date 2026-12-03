class_name DivinationHands
extends SkeletonModifier3D
## Places the hands for water divination: both palms cupped around the glass,
## fingers curving round its front, and (for the Transmuter's taste) one hand
## lifting a wet fingertip to the lips.
##
## A SkeletonModifier3D added to the player's skeleton after ProceduralPose
## while the ceremony runs, so it works on the finished body pose (Ren stance,
## the lean from the station's pose overlay, breathing) and only takes over
## the arms, hands and fingers. `influence` blends it in and out. The arm is a
## two-bone IK (shoulder to wrist, elbow bent toward a pole) with the forearm
## taking part of the hand's roll so the wrist never candy-wraps.
##
## Skeleton space of the X Bot: centimetres, +X the character's left, +Y up,
## +Z forward, every bone's rest rotation the identity. A left arm bone points
## along +X, a right one along -X; the forearm folds toward local +Z; palms
## face local -Y with the thumb on the +Z side.

const PREFIX := "mixamorig_"
const FINGERS := ["Index", "Middle", "Ring", "Pinky"]
## Share of the hand's roll taken by the forearm.
const FOREARM_ROLL_SHARE := 0.5

## Glass to hold, in world space: centre of the part the hands wrap (m), its
## radius there, and the direction away from the person (horizontal).
var glass_centre := Vector3.ZERO
var glass_radius := 0.042
var glass_away := Vector3.FORWARD
## Per hand [left, right]: blend from cupping to the override pose below.
var override_weight: Array[float] = [0.0, 0.0]
## Override pose (world space): wrist position, finger direction, palm facing,
## elbow pole, and how far the index finger points out of a loose fist.
var override_wrist: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var override_fingers: Array[Vector3] = [Vector3.DOWN, Vector3.DOWN]
var override_palm: Array[Vector3] = [Vector3.BACK, Vector3.BACK]
var override_pole: Array[Vector3] = [Vector3.DOWN, Vector3.DOWN]
var override_point: Array[float] = [0.0, 0.0]
## Fingers press in a little harder while aura is pushed into the glass (0..1).
var grip := 0.0
## 0 = palms against the glass, 1 = hands held open a few centimetres off it,
## as if feeling the water answer (and leaving the glass in view).
var open_hands := 0.0

## Results recorded each update (world space), for effects and the station:
## palm centres, and the index fingertips.
var palms: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var fingertips: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## Mouth position (world), recorded each update for the taste gesture.
var mouth := Vector3.ZERO
var ready_pose := false

@export_group("Cupping (cm, skeleton space)")
## How far the palm sits outside the glass wall.
@export var palm_gap := 1.6
## Extra gap when the hands open off the glass.
@export var open_gap := 3.5
## Wrist behind / below the palm centre along the hand.
@export var wrist_back := 7.5
## Palms sit this far toward the body from the glass's axis, fingers along its sides.
@export var palm_back := 3.0
## Fingers angled inward around the glass (degrees from straight ahead).
@export var wrap_angle := 10.0
## Hands tipped forward-down (degrees).
@export var tip_down := 18.0
## Finger curl per joint (degrees) when cupping.
@export var cup_curl := Vector3(20.0, 26.0, 16.0)
@export var thumb_curl := Vector3(8.0, 18.0, 12.0)

var _bones := {}


func _validate_bone_names() -> void:
	_bones.clear()


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if _bones.is_empty():
		for i in skeleton.get_bone_count():
			_bones[skeleton.get_bone_name(i).trim_prefix(PREFIX)] = i
	var to_world := skeleton.get_global_transform_interpolated()
	var to_skeleton := to_world.affine_inverse()
	var head: int = _bones.get("Head", -1)
	if head >= 0:
		mouth = to_world * (skeleton.get_bone_global_pose(head) * Vector3(0, -1.5, 9.5))
	for side in 2:
		_solve(skeleton, side, to_skeleton)
		var hand: int = _bones.get(_prefix(side) + "Hand", -1)
		var middle: int = _bones.get(_prefix(side) + "HandMiddle1", -1)
		var tip: int = _bones.get(_prefix(side) + "HandIndex4", -1)
		if hand >= 0 and middle >= 0:
			var a := skeleton.get_bone_global_pose(hand)
			var b := skeleton.get_bone_global_pose(middle).origin
			# Palm centre: between wrist and knuckles, pushed to the palm side.
			var palm_side := -a.basis.y.normalized() * 2.0
			palms[side] = to_world * (a.origin.lerp(b, 0.6) + palm_side)
		if tip >= 0:
			fingertips[side] = to_world * skeleton.get_bone_global_pose(tip).origin
	ready_pose = true


func _prefix(side: int) -> String:
	return "Left" if side == 0 else "Right"


func _solve(skeleton: Skeleton3D, side: int, to_skeleton: Transform3D) -> void:
	var prefix := _prefix(side)
	var arm: int = _bones.get(prefix + "Arm", -1)
	var fore: int = _bones.get(prefix + "ForeArm", -1)
	var hand: int = _bones.get(prefix + "Hand", -1)
	if arm < 0 or fore < 0 or hand < 0:
		return
	var sgn := 1.0 if side == 0 else -1.0

	# Cupping goal in skeleton space.
	var centre := to_skeleton * glass_centre
	var away := (to_skeleton.basis * glass_away)
	away.y = 0.0
	away = away.normalized() if away.length_squared() > 1e-6 else Vector3.BACK
	var outward := Vector3.UP.cross(away).normalized() * sgn # toward this hand's side
	var radius_cm := glass_radius * to_skeleton.basis.x.length()
	var gap := palm_gap + open_gap * open_hands
	var fingers := away.rotated(Vector3.UP, -deg_to_rad(wrap_angle * (1.0 - open_hands) - 6.0 * open_hands) * sgn)
	fingers = fingers.rotated(fingers.cross(Vector3.UP).normalized(), -deg_to_rad(tip_down))
	var palm_face := -outward
	var palm_centre := centre + outward * (radius_cm + gap) - away * (palm_back + 1.5 * open_hands)
	var wrist := palm_centre - fingers * wrist_back
	var pole := (outward * 0.7 + Vector3.DOWN - away * 0.2).normalized()
	var point := 0.0

	var w: float = override_weight[side]
	if w > 0.001:
		var o_wrist := to_skeleton * override_wrist[side]
		var o_fingers := (to_skeleton.basis * override_fingers[side]).normalized()
		var o_palm := (to_skeleton.basis * override_palm[side]).normalized()
		var o_pole := (to_skeleton.basis * override_pole[side]).normalized()
		wrist = wrist.lerp(o_wrist, w)
		fingers = fingers.slerp(o_fingers, w).normalized() if fingers.dot(o_fingers) > -0.99 else o_fingers
		palm_face = palm_face.slerp(o_palm, w).normalized() if palm_face.dot(o_palm) > -0.99 else o_palm
		pole = pole.lerp(o_pole, w).normalized()
		point = override_point[side] * w

	# Two-bone IK.
	var shoulder := skeleton.get_bone_global_pose(arm).origin
	var l1 := skeleton.get_bone_rest(fore).origin.length()
	var l2 := skeleton.get_bone_rest(hand).origin.length()
	var offset := wrist - shoulder
	var dir := offset.normalized()
	var d := clampf(offset.length(), absf(l1 - l2) + 1.0, (l1 + l2) * 0.998)
	var bend := pole - dir * pole.dot(dir)
	if bend.length_squared() < 1e-4:
		bend = Vector3.DOWN - dir * dir.y
	bend = bend.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var upper := dir * cos_a + bend * sqrt(1.0 - cos_a * cos_a)
	var lower := (dir * d - upper * l1).normalized()

	var flex := -bend - upper * (-bend).dot(upper)
	if flex.length_squared() < 1e-4:
		flex = Vector3.FORWARD
	flex = flex.normalized()
	var x_upper := upper * sgn
	var hinge := flex.cross(x_upper).normalized()
	var upper_q := Basis(x_upper, hinge, x_upper.cross(hinge)).orthonormalized().get_rotation_quaternion()
	var x_lower := lower * sgn
	var lower_basis := Basis(x_lower, hinge, x_lower.cross(hinge)).orthonormalized()

	# Hand: fingers along local ±X, palm along local -Y.
	palm_face = (palm_face - fingers * palm_face.dot(fingers)).normalized()
	var hx := fingers * sgn
	var hy := -palm_face
	var hand_q := Basis(hx, hy, hx.cross(hy)).orthonormalized().get_rotation_quaternion()

	# Let the forearm take part of the roll between it and the hand.
	var lower_q := lower_basis.get_rotation_quaternion()
	var rel := lower_q.inverse() * hand_q
	var twist := Quaternion(rel.x, 0.0, 0.0, rel.w).normalized()
	lower_q = lower_q * Quaternion.IDENTITY.slerp(twist, FOREARM_ROLL_SHARE)

	_set_global_rotation(skeleton, arm, upper_q)
	_set_global_rotation(skeleton, fore, lower_q)
	_set_global_rotation(skeleton, hand, hand_q)
	_pose_fingers(skeleton, side, point)


## Fingers from straight (rest) to a cupped curve; `point` straightens the
## index and closes the others into a loose fist.
func _pose_fingers(skeleton: Skeleton3D, side: int, point: float) -> void:
	var prefix := _prefix(side)
	var sgn := -1.0 if side == 0 else 1.0
	var press := (1.0 + grip * 0.15) * (1.0 - 0.45 * open_hands)
	for finger: String in FINGERS:
		for j in 3:
			var bone: int = _bones.get("%sHand%s%d" % [prefix, finger, j + 1], -1)
			if bone < 0:
				continue
			var curl: float = cup_curl[j] * press
			if finger == "Index":
				curl = lerpf(curl, 4.0, point)
			else:
				curl = lerpf(curl, [75.0, 95.0, 60.0][j], point)
			skeleton.set_bone_pose_rotation(bone, Quaternion(Vector3.BACK, deg_to_rad(curl * sgn)))
	for j in 3:
		var bone: int = _bones.get("%sHandThumb%d" % [prefix, j + 1], -1)
		if bone < 0:
			continue
		var curl: float = lerpf(thumb_curl[j], [25.0, 40.0, 30.0][j], point)
		skeleton.set_bone_pose_rotation(bone, Quaternion(Vector3.BACK, deg_to_rad(curl * sgn)))


## Sets `bone` so its skeleton-space rotation is `rotation`.
func _set_global_rotation(skeleton: Skeleton3D, bone: int, rotation: Quaternion) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_rotation := Quaternion.IDENTITY
	if parent >= 0:
		parent_rotation = skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone, (parent_rotation.inverse() * rotation).normalized())
