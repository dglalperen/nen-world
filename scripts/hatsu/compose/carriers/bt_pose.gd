class_name BtPose
extends RefCounted
## Pose pieces shared by the body-side techniques and carriers (ProceduralPose
## overlays; skeleton space: +X the character's left, +Y up, +Z forward).

## Knuckle line bone ids per skeleton: {skeleton id: {"Left": [index1, pinky1], "Right": [...]}}.
static var _knuckles := {}


## Fingers curl around the knuckle line of both hands, as ProceduralPose
## closes a fist (`curl` 0 = open, 1 = a fist).
static func close_hands(pose: ProceduralPose, curl: float) -> void:
	for side in 2:
		close_hand(pose, side, curl)


## One hand (0 = left, 1 = right).
static func close_hand(pose: ProceduralPose, side: int, curl: float) -> void:
	if absf(curl) < 0.001:
		return
	var skeleton := pose.get_skeleton()
	if skeleton == null:
		return
	var id := skeleton.get_instance_id()
	if not _knuckles.has(id):
		var ends := {}
		for prefix: String in ["Left", "Right"]:
			ends[prefix] = [skeleton.find_bone("mixamorig_%sHandIndex1" % prefix),
				skeleton.find_bone("mixamorig_%sHandPinky1" % prefix)]
		_knuckles[id] = ends
	var prefix := "Left" if side == 0 else "Right"
	var ends: Array = _knuckles[id][prefix]
	if ends[0] < 0 or ends[1] < 0:
		return
	var knuckles := (skeleton.get_bone_global_pose(ends[1]).origin - skeleton.get_bone_global_pose(ends[0]).origin).normalized()
	var sign := 1.0 if side == 0 else -1.0
	for finger: String in ProceduralPose.FINGERS:
		for j in 3:
			pose.add_rotation("%sHand%s%d" % [prefix, finger, j + 1], knuckles, sign * ProceduralPose.FINGER_CURL[j] * curl)
	for j in 3:
		pose.add_rotation("%sHandThumb%d" % [prefix, j + 1], knuckles, sign * ProceduralPose.THUMB_CURL[j] * curl)


## A smooth 0..1..0 bump over `t` in 0..1 (anticipation and follow-through).
static func bump(t: float) -> float:
	return sin(PI * clampf(t, 0.0, 1.0))


## 0..1 ease-out (fast start, soft landing).
static func ease_out(t: float) -> float:
	var u := 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - u * u * u


## A fine held-tension tremor (degrees), `w` its amount.
static func tremor(w: float, rate := 1.0) -> float:
	var t := Time.get_ticks_msec() * 0.001 * rate
	return (sin(t * 47.0) + 0.6 * sin(t * 71.0 + 1.3)) * 0.35 * w


## Where a user's hand is drawn now (0 = left, 1 = right), for a cast tell:
## the fist from its PlayerCombat, else a point before the chest on that
## side (a partner or puppet without one).
static func hand_point(user: Node3D, side: int) -> Vector3:
	if user == null:
		return Vector3.ZERO
	var combat: Variant = user.get(&"combat")
	if combat is Object and is_instance_valid(combat) and (combat as Object).has_method(&"fist_position"):
		return (combat as Object).call(&"fist_position", side)
	var body: Variant = user.get(&"visual")
	var basis: Basis = (body as Node3D).global_basis if body is Node3D else user.global_basis
	var left := basis.x * (0.22 if side == 0 else -0.22)
	return user.global_position + Vector3.UP * 1.2 + basis.z * 0.35 + left


## Before the chest between the hands (a two-handed cast, a self carrier).
static func chest_point(user: Node3D) -> Vector3:
	if user == null:
		return Vector3.ZERO
	var body: Variant = user.get(&"visual")
	var basis: Basis = (body as Node3D).global_basis if body is Node3D else user.global_basis
	return user.global_position + Vector3.UP * 1.3 + basis.z * 0.3
