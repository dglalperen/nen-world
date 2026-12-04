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


## Roundhouse with the rear (right) leg. `chamber` 0..1 lifts the knee up
## and out, `extend` 0..1 turns the hip over and snaps the shin out; the
## torso leans away and the arms stay up. `height` picks the target: 0 the
## lead thigh, 1 the head (knee chambered high, the body laid back, the hip
## turned right over), -1 a low sweep at the shin (knee barely up, the leg
## near straight and swung low, the body sinking over the standing leg).
static func kick(pose: ProceduralPose, w: float, chamber: float, extend: float, height := 0.0) -> void:
	if w < 0.001:
		return
	var c := clampf(chamber, 0.0, 1.0) * w
	var e := clampf(extend, 0.0, 1.0) * w
	var hi := clampf(height, 0.0, 1.0)
	var lo := clampf(-height, 0.0, 1.0)
	# Pivot on the lead foot: the right hip comes round.
	pose.add_rotation("Hips", Vector3.UP, (26.0 + 8.0 * hi) * c + (30.0 + 14.0 * hi) * e)
	pose.add_rotation("Spine", Vector3.UP, -10.0 * c - 18.0 * e)
	pose.add_rotation("Spine1", Vector3.UP, -6.0 * c - 10.0 * e)
	# Lean away from the kick for balance (far back for a head kick).
	pose.add_rotation("Spine", Vector3.BACK, (4.0 + 6.0 * hi) * c + (10.0 + 14.0 * hi - 4.0 * lo) * e)
	pose.add_rotation("Spine", Vector3.RIGHT, -4.0 * c - (8.0 + 8.0 * hi - 10.0 * lo) * e)
	pose.add_rotation("Neck", Vector3.BACK, -6.0 * e - 6.0 * hi * e)
	# Kicking leg: knee up and out, then the shin whips round.
	pose.add_rotation("RightUpLeg", Vector3.RIGHT, (-62.0 - 34.0 * hi + 36.0 * lo) * c + (8.0 - 6.0 * lo) * e)
	pose.add_rotation("RightUpLeg", Vector3.BACK, (-30.0 - 22.0 * hi + 10.0 * lo) * c - (26.0 + 18.0 * hi) * e)
	pose.add_rotation("RightUpLeg", Vector3.UP, 20.0 * e)
	pose.add_rotation("RightLeg", Vector3.RIGHT, (118.0 - 70.0 * lo) * c - (104.0 - 60.0 * lo) * e)
	pose.add_rotation("RightFoot", Vector3.RIGHT, -30.0 * c)
	# A sweep sinks over the standing leg.
	if lo > 0.0:
		pose.add_crouch(14.0 * lo * maxf(c, e))


## Grab tell: hands open and drop a little, the body dips to shoot in.
static func tell_grab(pose: ProceduralPose, w: float, u: float) -> void:
	if w < 0.001:
		return
	var k := _smooth(u) * w
	pose.add_crouch(12.0 * k)
	pose.add_rotation("Spine", Vector3.RIGHT, 8.0 * k)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var prefix := "Left" if side == 0 else "Right"
		pose.add_rotation(prefix + "Arm", Vector3.RIGHT, -18.0 * k)
		pose.add_rotation(prefix + "Arm", Vector3.BACK, 10.0 * s * k)
		pose.add_rotation(prefix + "Hand", Vector3.RIGHT, -20.0 * k)


## The clinch of a grab: both arms reached forward and closed round the
## other's shoulders, the hips in under them.
static func clinch(pose: ProceduralPose, w: float) -> void:
	if w < 0.001:
		return
	pose.add_crouch(10.0 * w)
	pose.add_rotation("Spine", Vector3.RIGHT, 10.0 * w)
	pose.add_rotation("Neck", Vector3.RIGHT, -6.0 * w)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var prefix := "Left" if side == 0 else "Right"
		pose.add_rotation(prefix + "Arm", Vector3.RIGHT, -62.0 * w)
		pose.add_rotation(prefix + "Arm", Vector3.BACK, -14.0 * s * w)
		pose.add_rotation(prefix + "ForeArm", Vector3.RIGHT, -38.0 * w)
		pose.add_rotation(prefix + "ForeArm", Vector3.UP, -30.0 * s * w)


## The tell before a parry: the lead palm turns open and drifts forward a
## few centimetres, the chin settles. Small, but always the same: a fighter
## who watches for it can bait it, or wait it out.
static func parry_cue(pose: ProceduralPose, w: float) -> void:
	if w < 0.001:
		return
	pose.add_rotation("LeftForeArm", Vector3.UP, -22.0 * w)
	pose.add_rotation("LeftHand", Vector3.BACK, 25.0 * w)
	pose.add_rotation("LeftArm", Vector3.RIGHT, -8.0 * w)
	pose.add_rotation("Neck", Vector3.RIGHT, 4.0 * w)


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


## Raw Silk's tell (Spindle Line): the right fist comes up before the chest,
## the left hand pinches at its wrist and draws away, spinning the filament
## off the wraps as the name is spoken; the body turns a little side-on.
## `u` 0..1 through the chant, `t` the clock (the pinch works the thread).
static func spin_tell(pose: ProceduralPose, w: float, u: float, t: float) -> void:
	if w < 0.001:
		return
	var k := _smooth(u)
	var work := sin(t * 18.0) * 3.0 * w
	pose.add_rotation("Spine1", Vector3.UP, -10.0 * w)
	pose.add_rotation("Spine2", Vector3.UP, -6.0 * w)
	pose.add_rotation("Spine", Vector3.RIGHT, 3.0 * w)
	pose.add_rotation("Neck", Vector3.UP, 8.0 * w)
	# Right: forearm up before the chest, the wrapped fist turned in.
	pose.add_rotation("RightArm", Vector3.RIGHT, -38.0 * w)
	pose.add_rotation("RightArm", Vector3.BACK, -18.0 * w)
	pose.add_rotation("RightForeArm", Vector3.RIGHT, -78.0 * w)
	pose.add_rotation("RightForeArm", Vector3.UP, 30.0 * w)
	pose.add_rotation("RightHand", Vector3.RIGHT, 12.0 * w)
	# Left: from the right wrist, drawn out and back as the thread lengthens.
	pose.add_rotation("LeftArm", Vector3.RIGHT, lerpf(-44.0, -18.0, k) * w)
	pose.add_rotation("LeftArm", Vector3.BACK, lerpf(-6.0, 38.0, k) * w + work * 0.5)
	pose.add_rotation("LeftForeArm", Vector3.RIGHT, lerpf(-96.0, -30.0, k) * w + work)
	pose.add_rotation("LeftForeArm", Vector3.UP, lerpf(-58.0, -10.0, k) * w)
	pose.add_rotation("LeftHand", Vector3.RIGHT, -20.0 * w)
	pose.add_crouch(7.0 * w)


## Raw Silk's tell (Cocoon): the wrapped forearms cross before the chest and
## press in, the body sinks and folds round them as the name is spoken.
static func cocoon_tell(pose: ProceduralPose, w: float, u: float) -> void:
	if w < 0.001:
		return
	var k := 0.5 + 0.5 * _smooth(u)
	pose.add_rotation("Spine", Vector3.RIGHT, 6.0 * k * w)
	pose.add_rotation("Spine2", Vector3.RIGHT, 5.0 * k * w)
	pose.add_rotation("Neck", Vector3.RIGHT, -4.0 * w)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var prefix := "Left" if side == 0 else "Right"
		pose.add_rotation(prefix + "Arm", Vector3.RIGHT, -42.0 * w)
		pose.add_rotation(prefix + "Arm", Vector3.BACK, -10.0 * s * w)
		pose.add_rotation(prefix + "ForeArm", Vector3.RIGHT, -96.0 * w)
		pose.add_rotation(prefix + "ForeArm", Vector3.UP, (-52.0 - 6.0 * side) * s * k * w)
		pose.add_rotation(prefix + "Hand", Vector3.RIGHT, 18.0 * w)
	pose.add_crouch(10.0 * k * w)


## Fighting a Nen hold (compel, bind): the body leans away from where it is
## being dragged, the arms thrash for balance, the knees dig in. `local` is
## the pull in skeleton space (x = her left, z = forward), `t` the clock.
static func struggle(pose: ProceduralPose, w: float, local: Vector3, t: float) -> void:
	if w < 0.001:
		return
	var thrash := sin(t * 11.0) * w
	var thrash2 := sin(t * 8.3 + 1.2) * w
	pose.add_rotation("Spine", Vector3.RIGHT, (-14.0 * local.z) * w)
	pose.add_rotation("Spine1", Vector3.RIGHT, (-8.0 * local.z) * w + 3.0 * thrash2)
	pose.add_rotation("Spine1", Vector3.BACK, (10.0 * local.x) * w + 3.0 * thrash)
	pose.add_rotation("Neck", Vector3.RIGHT, 6.0 * w)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var prefix := "Left" if side == 0 else "Right"
		var flail := thrash if side == 0 else thrash2
		pose.add_rotation(prefix + "Arm", Vector3.BACK, (28.0 * w + 14.0 * flail) * s)
		pose.add_rotation(prefix + "Arm", Vector3.RIGHT, -20.0 * w + 16.0 * flail)
		pose.add_rotation(prefix + "ForeArm", Vector3.RIGHT, -40.0 * w + 12.0 * flail)
	pose.add_crouch(14.0 * w)


## A Ren flare that breaks a hold: arms flung down and out, chest open,
## chin up. `k` 0..1..0 through the burst.
static func burst_free(pose: ProceduralPose, k: float) -> void:
	if k < 0.001:
		return
	pose.add_rotation("Spine1", Vector3.RIGHT, -8.0 * k)
	pose.add_rotation("Spine2", Vector3.RIGHT, -6.0 * k)
	pose.add_rotation("Neck", Vector3.RIGHT, -8.0 * k)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var prefix := "Left" if side == 0 else "Right"
		pose.add_rotation(prefix + "Arm", Vector3.BACK, 40.0 * s * k)
		pose.add_rotation(prefix + "ForeArm", Vector3.RIGHT, -10.0 * k)
	pose.add_crouch(12.0 * k)


static func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
