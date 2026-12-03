class_name StoryPoses
extends RefCounted
## Pose layers for the onboarding, shared by the mentor and the player: each
## writes rotations into a ProceduralPose overlay at weight `w` (0..1).
## Skeleton space: +X is the character's left, +Y up, +Z forward. On X Bot,
## rotating an arm about +X by a negative angle raises it forward; a forearm
## about +X by a negative angle flexes the elbow; positive spine rotation
## about +X bends forward.


## Hands clasped behind the back, chest up: the teacher waiting.
static func hands_behind(pose: ProceduralPose, w: float) -> void:
	if w < 0.001:
		return
	pose.add_rotation("Spine1", Vector3.RIGHT, -3.0 * w)
	pose.add_rotation("Neck", Vector3.RIGHT, -2.0 * w)
	pose.add_rotation("LeftShoulder", Vector3.UP, 7.0 * w)
	pose.add_rotation("RightShoulder", Vector3.UP, -7.0 * w)
	pose.add_rotation("LeftArm", Vector3.RIGHT, 24.0 * w)
	pose.add_rotation("RightArm", Vector3.RIGHT, 24.0 * w)
	pose.add_rotation("LeftArm", Vector3.BACK, -10.0 * w)
	pose.add_rotation("RightArm", Vector3.BACK, 10.0 * w)
	pose.add_rotation("LeftForeArm", Vector3.BACK, -78.0 * w)
	pose.add_rotation("RightForeArm", Vector3.BACK, 78.0 * w)
	pose.add_rotation("LeftForeArm", Vector3.RIGHT, 14.0 * w)
	pose.add_rotation("RightForeArm", Vector3.RIGHT, 14.0 * w)


## One open hand raised while speaking; `t` drives a small emphasis beat.
static func talk(pose: ProceduralPose, w: float, t: float) -> void:
	if w < 0.001:
		return
	var beat := sin(t * 2.3) * 0.5 + sin(t * 3.7) * 0.3
	pose.add_rotation("RightArm", Vector3.RIGHT, (-28.0 - 6.0 * beat) * w)
	pose.add_rotation("RightArm", Vector3.BACK, -8.0 * w)
	pose.add_rotation("RightForeArm", Vector3.RIGHT, (-62.0 - 10.0 * beat) * w)
	pose.add_rotation("RightForeArm", Vector3.UP, 25.0 * w)
	pose.add_rotation("RightHand", Vector3.RIGHT, -12.0 * w)
	pose.add_rotation("Spine2", Vector3.UP, 4.0 * beat * w)


## An arm held out toward something. `yaw` is the target's bearing relative
## to the body's facing (radians, + = to the character's left), `pitch` up.
static func point(pose: ProceduralPose, w: float, yaw: float, pitch := 0.0) -> void:
	if w < 0.001:
		return
	var right := yaw <= 0.25
	var side := "Right" if right else "Left"
	var s := 1.0 if right else -1.0
	var bearing := clampf(rad_to_deg(yaw), -80.0, 80.0)
	pose.add_rotation(side + "Arm", Vector3.RIGHT, (-78.0 - rad_to_deg(pitch)) * w)
	pose.add_rotation(side + "Arm", Vector3.UP, bearing * w * 0.9)
	pose.add_rotation(side + "ForeArm", Vector3.RIGHT, -8.0 * w)
	pose.add_rotation("Spine2", Vector3.UP, bearing * 0.2 * w)
	pose.add_rotation(side + "Shoulder", Vector3.UP, 6.0 * s * w)


## A short formal bow.
static func bow(pose: ProceduralPose, w: float) -> void:
	if w < 0.001:
		return
	pose.add_rotation("Spine", Vector3.RIGHT, 14.0 * w)
	pose.add_rotation("Spine1", Vector3.RIGHT, 10.0 * w)
	pose.add_rotation("Spine2", Vector3.RIGHT, 6.0 * w)
	pose.add_rotation("Neck", Vector3.RIGHT, 8.0 * w)
	pose.add_rotation("LeftArm", Vector3.BACK, 4.0 * w)
	pose.add_rotation("RightArm", Vector3.BACK, -4.0 * w)


## An open-palm strike, right hand: `reach` 0 = drawn back at the hip,
## 1 = fully out.
static func palm(pose: ProceduralPose, w: float, reach: float) -> void:
	if w < 0.001:
		return
	var out := clampf(reach, 0.0, 1.0)
	pose.add_rotation("Hips", Vector3.UP, lerpf(18.0, -14.0, out) * w)
	pose.add_rotation("Spine1", Vector3.UP, lerpf(10.0, -12.0, out) * w)
	pose.add_rotation("Spine", Vector3.RIGHT, lerpf(0.0, 8.0, out) * w)
	pose.add_rotation("RightArm", Vector3.RIGHT, lerpf(-20.0, -84.0, out) * w)
	pose.add_rotation("RightArm", Vector3.BACK, lerpf(-10.0, 4.0, out) * w)
	pose.add_rotation("RightForeArm", Vector3.RIGHT, lerpf(-100.0, -10.0, out) * w)
	pose.add_rotation("RightHand", Vector3.RIGHT, lerpf(0.0, 70.0, out) * w)
	# The off hand draws back to the hip.
	pose.add_rotation("LeftArm", Vector3.RIGHT, 18.0 * w)
	pose.add_rotation("LeftForeArm", Vector3.RIGHT, -70.0 * w)
	pose.add_crouch(14.0 * w)


## The writing hand up in front of the face, index finger out; `pen` (-1..1
## on each axis) is where the fingertip is in the character's writing plane.
static func write(pose: ProceduralPose, w: float, pen: Vector2) -> void:
	if w < 0.001:
		return
	pose.add_rotation("RightArm", Vector3.RIGHT, (-70.0 - pen.y * 16.0) * w)
	pose.add_rotation("RightArm", Vector3.UP, (pen.x * 22.0 + 6.0) * w)
	pose.add_rotation("RightForeArm", Vector3.RIGHT, (-34.0 + pen.y * 8.0) * w)
	pose.add_rotation("RightHand", Vector3.RIGHT, 18.0 * w)
	pose.add_rotation("Neck", Vector3.RIGHT, -4.0 * w)
	# Every finger but the index curls.
	for finger in ["Middle", "Ring", "Pinky"]:
		for j in 3:
			pose.add_rotation("RightHand%s%d" % [finger, j + 1], Vector3.BACK, 70.0 * w)
	pose.add_rotation("LeftArm", Vector3.RIGHT, 20.0 * w)
	pose.add_rotation("LeftForeArm", Vector3.BACK, -60.0 * w)


## Kneeling (seiza): thighs forward, shins folded under, hands on the thighs.
## The model has to be lowered by SEIZA_DROP to sit on the heels.
const SEIZA_DROP := 0.6
static func seiza(pose: ProceduralPose, w: float, breath := 0.0) -> void:
	if w < 0.001:
		return
	for side in ["Left", "Right"]:
		var out := 1.0 if side == "Left" else -1.0
		pose.add_rotation(side + "UpLeg", Vector3.RIGHT, -88.0 * w)
		pose.add_rotation(side + "UpLeg", Vector3.BACK, 6.0 * out * w)
		pose.add_rotation(side + "Leg", Vector3.RIGHT, 166.0 * w)
		pose.add_rotation(side + "Foot", Vector3.RIGHT, -70.0 * w)
		pose.add_rotation(side + "Arm", Vector3.RIGHT, -22.0 * w)
		pose.add_rotation(side + "Arm", Vector3.BACK, -3.0 * out * w)
		pose.add_rotation(side + "ForeArm", Vector3.RIGHT, -44.0 * w)
		pose.add_rotation(side + "Hand", Vector3.RIGHT, 14.0 * w)
	pose.add_rotation("Spine", Vector3.RIGHT, (-6.0 - 1.5 * breath) * w)
	pose.add_rotation("Spine1", Vector3.RIGHT, -2.0 * breath * w)
	pose.add_rotation("Neck", Vector3.RIGHT, (6.0 + 1.0 * breath) * w)
	pose.add_rotation("Head", Vector3.RIGHT, 6.0 * w)


## Standing post for Ten ("holding a tree"): knees soft, arms rounded in
## front of the chest. `sway` (-1..1 on each axis) tilts the body toward
## where the aura is pulling.
static func post(pose: ProceduralPose, w: float, sway: Vector2) -> void:
	if w < 0.001:
		return
	pose.add_crouch(16.0 * w)
	pose.add_rotation("Spine", Vector3.BACK, -sway.x * 5.0 * w)
	pose.add_rotation("Spine", Vector3.RIGHT, sway.y * 5.0 * w)
	pose.add_rotation("Spine1", Vector3.BACK, -sway.x * 3.0 * w)
	for side in ["Left", "Right"]:
		var out := 1.0 if side == "Left" else -1.0
		pose.add_rotation(side + "Arm", Vector3.RIGHT, -52.0 * w)
		pose.add_rotation(side + "Arm", Vector3.BACK, -14.0 * out * w)
		pose.add_rotation(side + "ForeArm", Vector3.UP, 52.0 * out * w)
		pose.add_rotation(side + "ForeArm", Vector3.RIGHT, -12.0 * w)
		pose.add_rotation(side + "Hand", Vector3.BACK, 10.0 * out * w)


## Thrown back by pressure: leaning away, an arm up over the face.
static func brace(pose: ProceduralPose, w: float) -> void:
	if w < 0.001:
		return
	pose.add_rotation("Spine", Vector3.RIGHT, -10.0 * w)
	pose.add_rotation("Spine1", Vector3.RIGHT, -4.0 * w)
	pose.add_rotation("Neck", Vector3.RIGHT, 14.0 * w)
	pose.add_rotation("Head", Vector3.UP, 18.0 * w)
	pose.add_rotation("LeftArm", Vector3.RIGHT, -70.0 * w)
	pose.add_rotation("LeftArm", Vector3.BACK, 22.0 * w)
	pose.add_rotation("LeftForeArm", Vector3.RIGHT, -95.0 * w)
	pose.add_rotation("LeftForeArm", Vector3.UP, -40.0 * w)
	pose.add_rotation("RightArm", Vector3.BACK, -18.0 * w)
	pose.add_rotation("RightForeArm", Vector3.RIGHT, -40.0 * w)
	pose.add_crouch(18.0 * w)


## Down on one knee, spent (after collapsing from the forced awakening).
static func collapse(pose: ProceduralPose, w: float) -> void:
	if w < 0.001:
		return
	pose.add_rotation("LeftUpLeg", Vector3.RIGHT, -95.0 * w)
	pose.add_rotation("LeftLeg", Vector3.RIGHT, 100.0 * w)
	pose.add_rotation("LeftFoot", Vector3.RIGHT, -5.0 * w)
	pose.add_rotation("RightUpLeg", Vector3.RIGHT, -10.0 * w)
	pose.add_rotation("RightLeg", Vector3.RIGHT, 120.0 * w)
	pose.add_rotation("RightFoot", Vector3.RIGHT, 30.0 * w)
	pose.add_rotation("Spine", Vector3.RIGHT, 22.0 * w)
	pose.add_rotation("Spine1", Vector3.RIGHT, 12.0 * w)
	pose.add_rotation("Neck", Vector3.RIGHT, 20.0 * w)
	pose.add_rotation("LeftArm", Vector3.RIGHT, -30.0 * w)
	pose.add_rotation("LeftForeArm", Vector3.RIGHT, -30.0 * w)
	pose.add_rotation("RightArm", Vector3.RIGHT, -10.0 * w)
	pose.add_rotation("RightArm", Vector3.BACK, -10.0 * w)
	pose.add_rotation("RightForeArm", Vector3.RIGHT, -20.0 * w)


## Turns the head toward a bearing (radians, + = to the character's left)
## and elevation, split between neck and head.
static func look(pose: ProceduralPose, w: float, yaw: float, pitch := 0.0) -> void:
	if w < 0.001:
		return
	var y := clampf(rad_to_deg(yaw), -70.0, 70.0) * w
	var p := clampf(rad_to_deg(pitch), -30.0, 30.0) * w
	pose.add_rotation("Neck", Vector3.UP, y * 0.45)
	pose.add_rotation("Head", Vector3.UP, y * 0.55)
	pose.add_rotation("Neck", Vector3.RIGHT, -p * 0.4)
	pose.add_rotation("Head", Vector3.RIGHT, -p * 0.6)
	if absf(y) > 40.0:
		pose.add_rotation("Spine2", Vector3.UP, (absf(y) - 40.0) * signf(y) * 0.5)
