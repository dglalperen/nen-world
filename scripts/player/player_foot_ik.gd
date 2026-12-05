class_name PlayerFootIK
extends SkeletonModifier3D
## Fits the player's feet to the ground under them: runs after ProceduralPose
## and, for each foot, finds the ground below the animated ankle. The
## animation is authored for flat ground at the body's feet, so the foot keeps
## its animated height above whatever is really there: on a stair the front
## foot rests on the higher step, on a rock the low foot reaches down. The
## hips drop by the lower foot's shortfall so both can reach, the legs bend
## with a two-bone IK (knee kept in the plane the animation gave it) and a
## planted foot tilts toward the surface.
##
## Offsets are eased so stepping between surfaces doesn't pop. `weight` (set
## by the player every frame) hands it back to the animation: in the air,
## hanging, rolling, knocked down. Per foot it also asks the ProceduralPose
## beside it (ProceduralPose.foot_release): a kicking leg or the tucked leg
## of a leaping kick is let go while the standing foot stays fitted.

const PREFIX := "mixamorig_"
const SIDES := ["Left", "Right"]
## Largest correction (m) up or down; beyond it the ground is a ledge, not a step.
const MAX_OFFSET := 0.45
## Sole-to-ankle height (m) at scale 1.
const ANKLE_HEIGHT := 0.084
## Foot tilt toward the ground normal, at most (deg).
const MAX_TILT := 22.0

## 0 = animation only, 1 = feet on the ground. Eased here.
var weight := 0.0
## If set, read every frame for `weight` (`func() -> float`), so a multiplayer
## puppet's feet follow its synced state too.
var weight_source := Callable()
## Physics bodies the rays ignore (the player's own).
var exclude: Array[RID] = []
var collision_mask := 1
## Per foot, after the last solve: the eased vertical correction (m).
var offsets: Array[float] = [0.0, 0.0]
## Eased hip drop (m, <= 0).
var hip_drop := 0.0

var _bones := {}
var _w := 0.0
var _normals: Array[Vector3] = [Vector3.UP, Vector3.UP]
## The procedural pose on the same skeleton (found once), for per-foot release.
var _pose: ProceduralPose
var _pose_looked := false
## Eased per-foot hold (1 = fitted, 0 = released to the pose).
var _hold: Array[float] = [1.0, 1.0]


func _validate_bone_names() -> void:
	_bones.clear()


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or not skeleton.is_inside_tree():
		return
	if _bones.is_empty():
		for i in skeleton.get_bone_count():
			_bones[skeleton.get_bone_name(i).trim_prefix(PREFIX)] = i
	if weight_source.is_valid():
		weight = weight_source.call()
	_w = move_toward(_w, clampf(weight, 0.0, 1.0), delta * 6.0)
	if not _pose_looked:
		_pose_looked = true
		for child in skeleton.get_children():
			if child is ProceduralPose:
				_pose = child
	for side in 2:
		var free := _pose.foot_release(side) if _pose else 0.0
		_hold[side] = move_toward(_hold[side], 1.0 - free, delta * 8.0)
	var hips: int = _bones.get("Hips", -1)
	if hips < 0:
		return
	var xf := skeleton.global_transform
	var unit := xf.basis.get_scale().y
	if unit < 1e-5:
		return
	var floor_y := xf.origin.y
	var space := skeleton.get_world_3d().direct_space_state
	var blend := 1.0 - exp(-16.0 * delta)
	var want: Array[float] = [0.0, 0.0]
	for side in 2:
		var foot: int = _bones.get(SIDES[side] + "Foot", -1)
		if foot < 0:
			continue
		var ankle := xf * skeleton.get_bone_global_pose(foot).origin
		var target := 0.0
		var normal := Vector3.UP
		if _w > 0.001 and space:
			var query := PhysicsRayQueryParameters3D.create(
				Vector3(ankle.x, floor_y + MAX_OFFSET + 0.1, ankle.z),
				Vector3(ankle.x, floor_y - MAX_OFFSET - 0.1, ankle.z), collision_mask, exclude)
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				target = clampf(hit.position.y - floor_y, -MAX_OFFSET, MAX_OFFSET)
				normal = hit.normal
				if normal.angle_to(Vector3.UP) > deg_to_rad(50.0):
					target = 0.0 # A wall face: leave the foot be.
					normal = Vector3.UP
		want[side] = target * _hold[side]
		offsets[side] = lerpf(offsets[side], target * _w * _hold[side], blend)
		_normals[side] = _normals[side].lerp(normal, blend).normalized()
	hip_drop = lerpf(hip_drop, minf(0.0, minf(want[0], want[1])) * _w, blend)
	if _w <= 0.001 and absf(hip_drop) < 0.001 and absf(offsets[0]) < 0.001 and absf(offsets[1]) < 0.001:
		return
	# Hips down by the lower foot's shortfall (skeleton units).
	var drop_local := hip_drop / unit
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) + Vector3(0.0, drop_local, 0.0))
	var inv := xf.affine_inverse()
	for side in 2:
		_solve(skeleton, xf, inv, side, unit)


## Moves one ankle up by its offset (minus the hip drop already applied) with a
## two-bone IK, then tilts the foot toward the ground normal.
func _solve(skeleton: Skeleton3D, xf: Transform3D, inv: Transform3D, side: int, unit: float) -> void:
	var up_leg: int = _bones.get(SIDES[side] + "UpLeg", -1)
	var leg: int = _bones.get(SIDES[side] + "Leg", -1)
	var foot: int = _bones.get(SIDES[side] + "Foot", -1)
	if up_leg < 0 or leg < 0 or foot < 0:
		return
	var hip := skeleton.get_bone_global_pose(up_leg).origin
	var knee := skeleton.get_bone_global_pose(leg).origin
	var ankle := skeleton.get_bone_global_pose(foot).origin
	var l1 := hip.distance_to(knee)
	var l2 := knee.distance_to(ankle)
	if l1 < 0.001 or l2 < 0.001:
		return
	# The hip drop moved the ankle down with it; the ground wants it at offset.
	var target := ankle + inv.basis * Vector3(0.0, offsets[side] - hip_drop, 0.0)
	var offset := target - hip
	var dir := offset.normalized()
	var d := clampf(offset.length(), absf(l1 - l2) + 0.5, (l1 + l2) * 0.999)
	# Keep the knee in the plane the animation put it in.
	var pole := knee - hip
	var bend := pole - dir * pole.dot(dir)
	if bend.length_squared() < 1e-5:
		bend = Vector3.BACK - dir * dir.z
	bend = bend.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var knee_goal := hip + (dir * cos_a + bend * sqrt(1.0 - cos_a * cos_a)) * l1
	var foot_before := skeleton.get_bone_global_pose(foot).basis.get_rotation_quaternion()
	var thigh := skeleton.get_bone_global_pose(up_leg).basis.get_rotation_quaternion()
	_set_global_rotation(skeleton, up_leg, _arc(knee - hip, knee_goal - hip) * thigh)
	knee = skeleton.get_bone_global_pose(leg).origin
	ankle = skeleton.get_bone_global_pose(foot).origin
	var shin := skeleton.get_bone_global_pose(leg).basis.get_rotation_quaternion()
	var reach := knee + (hip + dir * d - knee).normalized() * l2
	_set_global_rotation(skeleton, leg, _arc(ankle - knee, reach - knee) * shin)
	# Foot: keep its animated orientation, tilted toward the surface while it
	# is low (planted); a foot swinging high stays as animated.
	var height := (xf * skeleton.get_bone_global_pose(foot).origin).y - xf.origin.y - offsets[side]
	var planted := clampf(1.0 - (height - ANKLE_HEIGHT * unit * 100.0) / 0.08, 0.0, 1.0)
	var n_local := (inv.basis * _normals[side]).normalized()
	var tilt := _arc(Vector3.UP, n_local)
	var limited := Quaternion.IDENTITY.slerp(tilt, minf(1.0, deg_to_rad(MAX_TILT) / maxf(tilt.get_angle(), 0.001)))
	var foot_goal := Quaternion.IDENTITY.slerp(limited, planted) * foot_before
	_set_global_rotation(skeleton, foot, foot_goal)


static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	if from.length_squared() < 1e-8 or to.length_squared() < 1e-8:
		return Quaternion.IDENTITY
	var a := from.normalized()
	var b := to.normalized()
	if a.dot(b) > 0.99999:
		return Quaternion.IDENTITY
	return Quaternion(a, b)


func _set_global_rotation(skeleton: Skeleton3D, bone: int, rotation: Quaternion) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_rotation := Quaternion.IDENTITY
	if parent >= 0:
		parent_rotation = skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone, (parent_rotation.inverse() * rotation).normalized())
