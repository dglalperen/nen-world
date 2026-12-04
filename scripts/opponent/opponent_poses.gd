class_name OpponentPoses
extends RefCounted
## Pose layers for the sparring partner, written into a ProceduralPose
## overlay at weight `w` (0..1). The fighting stance, the guard, the punches
## and the Ko coil come from CombatPose (the same frames the player uses);
## these add what makes them readable at a glance from across the mat: the
## tells before a blow, the roundhouse kick, the flinch of a hit landing.
##
## Skeleton space as in StoryPoses: +X is the character's left, +Y up, +Z
## forward. On X Bot a thigh rotated about +X by a negative angle swings
## forward; a shin about +X by a positive angle folds back; about +Z a
## positive angle swings a limb toward the character's left.


## Jab tell: the lead shoulder dips and rolls in, the knees sink a touch, the
## chin tucks behind the shoulder. `u` 0..1 through the tell.
static func tell_jab(pose: ProceduralPose, w: float, u: float) -> void:
	if w < 0.001:
		return
	var k := _smooth(u) * w
	pose.add_rotation("Spine1", Vector3.UP, -7.0 * k)
	pose.add_rotation("Spine2", Vector3.UP, -5.0 * k)
	pose.add_rotation("Spine", Vector3.BACK, 4.0 * k)
	pose.add_rotation("LeftShoulder", Vector3.BACK, -5.0 * k)
	pose.add_rotation("LeftShoulder", Vector3.UP, -6.0 * k)
	pose.add_rotation("Neck", Vector3.RIGHT, 5.0 * k)
	pose.add_crouch(7.0 * k)


## Heavy tell, on top of the Ko coil: sinking over the rear leg, the rear
## shoulder drawn far back, head steady on the target.
static func tell_heavy(pose: ProceduralPose, w: float, u: float) -> void:
	if w < 0.001:
		return
	var k := _smooth(u) * w
	pose.add_rotation("Spine", Vector3.RIGHT, -3.0 * k)
	pose.add_rotation("Spine2", Vector3.UP, -8.0 * k)
	pose.add_rotation("RightShoulder", Vector3.UP, 9.0 * k)
	pose.add_rotation("Neck", Vector3.UP, 6.0 * k)
	pose.add_crouch(8.0 * k)


## Roundhouse with the rear (right) leg at the lead thigh. `chamber` 0..1
## lifts the knee up and out, `extend` 0..1 turns the hip over and snaps the
## shin out; the torso leans away and the arms stay up.
static func kick(pose: ProceduralPose, w: float, chamber: float, extend: float) -> void:
	if w < 0.001:
		return
	var c := clampf(chamber, 0.0, 1.0) * w
	var e := clampf(extend, 0.0, 1.0) * w
	# Pivot on the lead foot: the right hip comes round.
	pose.add_rotation("Hips", Vector3.UP, 26.0 * c + 30.0 * e)
	pose.add_rotation("Spine", Vector3.UP, -10.0 * c - 18.0 * e)
	pose.add_rotation("Spine1", Vector3.UP, -6.0 * c - 10.0 * e)
	# Lean away from the kick for balance.
	pose.add_rotation("Spine", Vector3.BACK, 4.0 * c + 10.0 * e)
	pose.add_rotation("Spine", Vector3.RIGHT, -4.0 * c - 8.0 * e)
	pose.add_rotation("Neck", Vector3.BACK, -6.0 * e)
	# Kicking leg: knee up and out, then the shin whips round.
	pose.add_rotation("RightUpLeg", Vector3.RIGHT, -62.0 * c + 8.0 * e)
	pose.add_rotation("RightUpLeg", Vector3.BACK, -30.0 * c - 26.0 * e)
	pose.add_rotation("RightUpLeg", Vector3.UP, 20.0 * e)
	pose.add_rotation("RightLeg", Vector3.RIGHT, 118.0 * c - 104.0 * e)
	pose.add_rotation("RightFoot", Vector3.RIGHT, -30.0 * c)


## Kick tell: weight rocks onto the lead leg, the rear heel lifts, the hip
## starts to open. `u` 0..1.
static func tell_kick(pose: ProceduralPose, w: float, u: float) -> void:
	if w < 0.001:
		return
	var k := _smooth(u) * w
	pose.add_rotation("Hips", Vector3.UP, 12.0 * k)
	pose.add_rotation("Spine", Vector3.UP, -8.0 * k)
	pose.add_rotation("Spine", Vector3.BACK, 3.0 * k)
	pose.add_rotation("RightUpLeg", Vector3.RIGHT, -14.0 * k)
	pose.add_rotation("RightLeg", Vector3.RIGHT, 18.0 * k)
	pose.add_crouch(5.0 * k)


## A hit landing: `pitch` (deg) bends the body back (+) or folds it forward
## (-), `roll` bends it to the character's right (+), `yaw` twists it (+ turns
## the right shoulder forward). `head` snaps the head on top.
static func flinch(pose: ProceduralPose, pitch: float, roll: float, yaw: float, head: float) -> void:
	if absf(pitch) + absf(roll) + absf(yaw) + absf(head) < 0.05:
		return
	pose.add_rotation("Spine", Vector3.RIGHT, -pitch * 0.35)
	pose.add_rotation("Spine1", Vector3.RIGHT, -pitch * 0.35)
	pose.add_rotation("Spine2", Vector3.RIGHT, -pitch * 0.3)
	pose.add_rotation("Spine1", Vector3.BACK, roll * 0.5)
	pose.add_rotation("Spine2", Vector3.BACK, roll * 0.5)
	pose.add_rotation("Spine1", Vector3.UP, yaw * 0.5)
	pose.add_rotation("Spine2", Vector3.UP, yaw * 0.5)
	pose.add_rotation("Neck", Vector3.RIGHT, -head * 0.5)
	pose.add_rotation("Head", Vector3.RIGHT, -head * 0.5)
	pose.add_rotation("Head", Vector3.BACK, roll * 0.4)
	if pitch < 0.0:
		pose.add_crouch(-pitch * 0.5)


## Standing guard against a low kick: the lead knee lifts and turns out to
## take it on the shin.
static func check(pose: ProceduralPose, w: float) -> void:
	if w < 0.001:
		return
	pose.add_rotation("LeftUpLeg", Vector3.RIGHT, -38.0 * w)
	pose.add_rotation("LeftUpLeg", Vector3.BACK, 18.0 * w)
	pose.add_rotation("LeftLeg", Vector3.RIGHT, 60.0 * w)
	pose.add_rotation("Spine", Vector3.BACK, -3.0 * w)


static func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
