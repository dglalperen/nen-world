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
