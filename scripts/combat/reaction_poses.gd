class_name ReactionPoses
extends RefCounted
## Whole-body movement and reaction layers, written into a ProceduralPose
## through its overlay API (add_rotation, add_crouch, add_leg_bend,
## add_hip_shift). ProceduralPose runs them from its own fields (land, dodge,
## roll, fall, rise, ...), so the player, multiplayer puppets and the
## sparring partners share one look for each.
##
## Skeleton space as in ProceduralPose: +X is the character's left, +Y up, +Z
## forward. About +X a positive angle pitches the top of a bone forward; about
## +Z it leans it toward the character's right; about +Y it turns the body to
## its left. An arm hanging down swings back about +X by a positive angle and
## (left arm) out to the side about +Z by a positive angle.
##
## The knockdown and the roll turn the whole skeleton at the Hips joint and
## set the hips' height above the ground themselves (in skeleton units, cm),
## so the fall reads as buckling knees, landing on the seat, then the back,
## and the get-up as sitting up, a squat over the feet and standing.

## Knockdown keyframes: [progress, hips pitch (deg, - = back), hips height
## above the soles (cm; 0 or below = that far under standing height), hips fore-aft (cm), thigh
## forward (deg), knee fold (deg), spine curl (deg, + = forward), arms raised
## forward (deg), arms out (deg)].
const FALL_KEYS := [
	[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	[0.2, -12.0, -12.0, -4.0, 26.0, 52.0, -6.0, 35.0, 25.0],
	[0.55, -42.0, 17.0, -24.0, 78.0, 100.0, 10.0, 60.0, 45.0],
	[0.8, -86.0, 13.0, -38.0, 48.0, 55.0, -4.0, 75.0, 65.0],
	[1.0, -84.0, 13.0, -38.0, 32.0, 42.0, 0.0, 30.0, 70.0],
]
const RISE_KEYS := [
	[0.0, -84.0, 13.0, -38.0, 32.0, 42.0, 0.0, 30.0, 70.0],
	[0.32, -24.0, 15.0, -30.0, 72.0, 118.0, 20.0, -20.0, 30.0],
	[0.64, 14.0, 50.0, -10.0, 84.0, 135.0, 14.0, 20.0, 12.0],
	[1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
]
## Kip-up (a skilled fighter's get-up, ProceduralPose.rise_style 1), same
## channels as RISE_KEYS: rock back onto the shoulders with the knees to the
## chest and the hands by the ears, whip the legs out and spring up off the
## shoulders, land in a deep squat, stand into the guard.
const KIP_KEYS := [
	[0.0, -84.0, 13.0, -38.0, 32.0, 42.0, 0.0, 30.0, 70.0],
	[0.3, -112.0, 16.0, -36.0, 112.0, 125.0, 26.0, 150.0, 28.0],
	[0.5, -58.0, 42.0, -22.0, 30.0, 24.0, -6.0, 150.0, 20.0],
	[0.72, 4.0, -44.0, -6.0, 74.0, 122.0, 16.0, 40.0, 22.0],
	[1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
]
## Back roll from lying onto the feet (tech on landing, and the roll-away
## get-up, rise_style 2): over the shoulders, tucked tight, hands pushing by
## the ears, landing crouched in guard. Pitch runs on to -360 (a full turn
## back), which is the standing orientation again.
const BACK_ROLL_KEYS := [
	[0.0, -84.0, 13.0, -38.0, 32.0, 42.0, 0.0, 30.0, 70.0],
	[0.25, -150.0, 22.0, -30.0, 98.0, 128.0, 26.0, 140.0, 22.0],
	[0.5, -250.0, 30.0, -16.0, 104.0, 130.0, 20.0, 70.0, 24.0],
	[0.74, -342.0, -38.0, -4.0, 68.0, 118.0, 10.0, 30.0, 26.0],
	[1.0, -360.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
]
## Wall splat: slammed flat against the wall (arched, head snapped back, arms
## flung up and out), held a beat, slid down into a slump with the head bowed,
## then pushed off back up.
const SPLAT_KEYS := [
	[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	[0.08, -9.0, 0.0, -9.0, 4.0, 8.0, -14.0, 55.0, 70.0],
	[0.2, -7.0, -2.0, -9.0, 8.0, 14.0, -10.0, 42.0, 74.0],
	[0.55, -3.0, -46.0, -11.0, 80.0, 118.0, 24.0, 8.0, 36.0],
	[0.76, 5.0, -40.0, -4.0, 70.0, 110.0, 16.0, 22.0, 20.0],
	[1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
]
## Hips height (cm above the soles) while tucked in a roll.
const ROLL_HEIGHT := 44.0


## How much a roll or a knockdown owns the body (0..1): fighting stances and
## arm goals fade out under it, leg IK lets go.
static func takeover(roll_: float, fall: float, rise: float) -> float:
	return takeover_all(roll_, fall, rise)


## takeover() plus the round-6 whole-body reactions: a launched tumble, the
## tech roll after it, and a wall splat (its slump owns the arms; the
## impact and the push-off share them with the guard).
static func takeover_all(roll_: float, fall: float, rise: float, tumble_ := 0.0, tech := 0.0, splat := 0.0) -> float:
	var t := 0.0
	if tumble_ > 0.001:
		t = _smooth(tumble_ / 0.06)
	if tech > 0.001 and tech < 0.999:
		t = maxf(t, 1.0 - _smooth((tech - 0.8) / 0.2))
	if splat > 0.001 and splat < 0.999:
		t = maxf(t, _smooth(splat / 0.05) * (1.0 - _smooth((splat - 0.8) / 0.2)))
	return maxf(t, _takeover_base(roll_, fall, rise))


static func _takeover_base(roll_: float, fall: float, rise: float) -> float:
	var r := 0.0
	if roll_ > 0.001 and roll_ < 0.999:
		r = _smooth(roll_ / 0.08) * (1.0 - _smooth((roll_ - 0.86) / 0.14))
	var k := 0.0
	if fall > 0.001:
		k = _smooth(fall / 0.2) * (1.0 - _smooth((rise - 0.78) / 0.22))
	return maxf(r, k)


## Knees give on landing, the chest dips, the arms spread for balance. `w`
## 0..1 is the compression (a spring on the player's side); `still` softens it
## while running.
static func landing(pose: ProceduralPose, w: float, still: float) -> void:
	if w < 0.001:
		return
	pose.add_crouch(40.0 * w)
	pose.add_rotation("Spine", Vector3.RIGHT, 7.0 * w)
	pose.add_rotation("Spine1", Vector3.RIGHT, 5.0 * w)
	pose.add_rotation("Neck", Vector3.RIGHT, -6.0 * w)
	var arms := w * (0.5 + 0.5 * still)
	pose.add_rotation("LeftArm", Vector3.BACK, 16.0 * arms)
	pose.add_rotation("RightArm", Vector3.BACK, -16.0 * arms)
	pose.add_rotation("LeftArm", Vector3.RIGHT, -10.0 * arms)
	pose.add_rotation("RightArm", Vector3.RIGHT, -10.0 * arms)


## Sprint: the chest drops into the run, the eyes stay up, the elbows bend
## tighter so the arms drive instead of swinging loose.
static func sprint_form(pose: ProceduralPose, w: float) -> void:
	if w < 0.001:
		return
	pose.add_rotation("Spine", Vector3.RIGHT, 6.0 * w)
	pose.add_rotation("Spine1", Vector3.RIGHT, 4.0 * w)
	pose.add_rotation("Neck", Vector3.RIGHT, -7.0 * w)
	pose.add_rotation("Head", Vector3.RIGHT, -3.0 * w)
	pose.add_rotation("LeftForeArm", Vector3.RIGHT, -22.0 * w)
	pose.add_rotation("RightForeArm", Vector3.RIGHT, -22.0 * w)
	pose.add_rotation("LeftShoulder", Vector3.UP, -4.0 * w)
	pose.add_rotation("RightShoulder", Vector3.UP, 4.0 * w)


## Turning on the spot: head and chest lead into the turn, the hips follow.
## `t` -1..1, + turns to the left.
static func turn_lead(pose: ProceduralPose, t: float) -> void:
	if absf(t) < 0.01:
		return
	pose.add_rotation("Spine", Vector3.UP, 5.0 * t)
	pose.add_rotation("Spine2", Vector3.UP, 6.0 * t)
	pose.add_rotation("Neck", Vector3.UP, 9.0 * t)
	pose.add_rotation("Head", Vector3.UP, 7.0 * t)
	pose.add_rotation("Spine", Vector3.BACK, -2.0 * t)


## Looking off to the side by `degrees` (+ = left, at most 75): the head
## turns most, the chest some, the hips not at all.
static func look(pose: ProceduralPose, degrees: float) -> void:
	if absf(degrees) < 0.5:
		return
	var d := clampf(degrees, -75.0, 75.0)
	pose.add_rotation("Spine1", Vector3.UP, d * 0.15)
	pose.add_rotation("Spine2", Vector3.UP, d * 0.2)
	pose.add_rotation("Neck", Vector3.UP, d * 0.3)
	pose.add_rotation("Head", Vector3.UP, d * 0.3)


## Aura step (dodge): sunk low, leaning into the direction of travel, hips
## leading it. `angle` (rad) is the step's direction relative to facing,
## 0 = forward, PI/2 = to the left.
static func step(pose: ProceduralPose, w: float, angle: float) -> void:
	if w < 0.001:
		return
	var x := sin(angle)
	var z := cos(angle)
	pose.add_crouch(20.0 * w)
	pose.add_rotation("Spine", Vector3.RIGHT, (10.0 * z + 3.0) * w)
	pose.add_rotation("Spine1", Vector3.RIGHT, 5.0 * z * w)
	pose.add_rotation("Spine", Vector3.BACK, -10.0 * x * w)
	pose.add_rotation("Spine1", Vector3.BACK, -6.0 * x * w)
	pose.add_rotation("Neck", Vector3.BACK, 7.0 * x * w)
	pose.add_rotation("Neck", Vector3.RIGHT, -4.0 * z * w)
	pose.add_hip_shift(Vector3(x, 0.0, z) * 5.0 * w)


## Air dash: knees tucked, chest over them, arms swept back.
static func air_dash(pose: ProceduralPose, w: float) -> void:
	if w < 0.001:
		return
	for side in 2:
		pose.add_leg_bend(side, 48.0 * w, 85.0 * w, -15.0 * w)
	pose.add_rotation("Spine", Vector3.RIGHT, 12.0 * w)
	pose.add_rotation("Spine1", Vector3.RIGHT, 6.0 * w)
	pose.add_rotation("Neck", Vector3.RIGHT, -12.0 * w)
	pose.add_rotation("LeftArm", Vector3.RIGHT, 38.0 * w)
	pose.add_rotation("RightArm", Vector3.RIGHT, 38.0 * w)
	pose.add_rotation("LeftArm", Vector3.BACK, 10.0 * w)
	pose.add_rotation("RightArm", Vector3.BACK, -10.0 * w)


## Forward roll at `progress` 0..1: tuck, over the shoulders, back up. The
## body travels with the character's own velocity.
static func roll(pose: ProceduralPose, progress: float) -> void:
	if progress <= 0.001 or progress >= 0.999:
		return
	var tuck := _smooth(progress / 0.16) * (1.0 - _smooth((progress - 0.74) / 0.26))
	# Fast through the inverted half, easing onto the feet at the end.
	var e := progress - sin(TAU * progress) / TAU * 0.35
	pose.add_rotation("Hips", Vector3.RIGHT, 360.0 * e)
	for side in 2:
		pose.add_leg_bend(side, 72.0 * tuck, 125.0 * tuck, -25.0 * tuck)
	for bone: String in ["Spine", "Spine1", "Spine2"]:
		pose.add_rotation(bone, Vector3.RIGHT, 15.0 * tuck)
	pose.add_rotation("Neck", Vector3.RIGHT, 26.0 * tuck)
	pose.add_rotation("LeftArm", Vector3.RIGHT, -45.0 * tuck)
	pose.add_rotation("RightArm", Vector3.RIGHT, -45.0 * tuck)
	pose.add_rotation("LeftForeArm", Vector3.RIGHT, -80.0 * tuck)
	pose.add_rotation("RightForeArm", Vector3.RIGHT, -80.0 * tuck)
	var height := lerpf(pose.hips_height, ROLL_HEIGHT + 8.0 * sin(PI * e), tuck)
	pose.add_hip_shift(Vector3(0.0, height - pose.hips_height, 0.0))


## Knocked down (`fall` 0..1) and getting up (`rise` 0..1, once lying).
## `style` picks the get-up: 0 sit up and stand, 1 kip-up, 2 roll-away.
static func knockdown(pose: ProceduralPose, fall: float, rise: float, style := 0) -> void:
	if fall < 0.001:
		return
	var hh := pose.hips_height
	var k: Array = sample_knockdown(fall, rise, hh, style)
	apply_body_keys(pose, k, clampf(fall * (1.0 - rise), 0.0, 1.0))


## Writes one sample of a whole-body key track ([pitch, hips height, fore-aft,
## thigh, knee, curl, arms up, arms out]) into the pose. `chin` tucks the
## head while lying (protecting it).
static func apply_body_keys(pose: ProceduralPose, k: Array, chin: float) -> void:
	var hh := pose.hips_height
	var height: float = minf(k[1], hh)
	pose.add_rotation("Hips", Vector3.RIGHT, k[0])
	pose.add_hip_shift(Vector3(0.0, height - hh, k[2]))
	# Legs: the far (right) leg a little straighter, so they don't mirror.
	pose.add_leg_bend(0, k[3], k[4], -k[3] * 0.3)
	pose.add_leg_bend(1, k[3] * 0.8, k[4] * 0.75, -k[3] * 0.3)
	for bone: String in ["Spine", "Spine1", "Spine2"]:
		pose.add_rotation(bone, Vector3.RIGHT, k[5] / 3.0)
	pose.add_rotation("Neck", Vector3.RIGHT, k[5] * 0.5 + 8.0 * chin)
	pose.add_rotation("LeftArm", Vector3.RIGHT, -k[6])
	pose.add_rotation("RightArm", Vector3.RIGHT, -k[6] * 0.85)
	pose.add_rotation("LeftArm", Vector3.BACK, k[7])
	pose.add_rotation("RightArm", Vector3.BACK, -k[7] * 0.9)
	var bent := clampf(absf(k[0]) / 40.0 + absf(k[3]) / 60.0, 0.0, 1.0)
	pose.add_rotation("LeftForeArm", Vector3.RIGHT, -20.0 * bent)
	pose.add_rotation("RightForeArm", Vector3.RIGHT, -25.0 * bent)


## Parried: the striking arm flung up and out past the head, the chest
## opened, the weight rocked back onto the heels. The counter window reads
## from across the mat.
static func parried(pose: ProceduralPose, w: float) -> void:
	if w < 0.001:
		return
	pose.add_rotation("Spine1", Vector3.RIGHT, -10.0 * w)
	pose.add_rotation("Spine2", Vector3.RIGHT, -8.0 * w)
	pose.add_rotation("Spine1", Vector3.UP, 12.0 * w)
	pose.add_rotation("Neck", Vector3.RIGHT, -10.0 * w)
	pose.add_rotation("RightArm", Vector3.BACK, -55.0 * w)
	pose.add_rotation("RightArm", Vector3.RIGHT, -40.0 * w)
	pose.add_rotation("RightForeArm", Vector3.RIGHT, -15.0 * w)
	pose.add_rotation("LeftArm", Vector3.BACK, 30.0 * w)
	pose.add_hip_shift(Vector3(0.0, 0.0, -4.0 * w))


## A guard just broken: the forearms knocked down and apart, the head
## dropped, the knees soft. Open, and it shows.
static func guard_broken(pose: ProceduralPose, w: float) -> void:
	if w < 0.001:
		return
	pose.add_crouch(10.0 * w)
	pose.add_rotation("Spine", Vector3.RIGHT, 6.0 * w)
	pose.add_rotation("Neck", Vector3.RIGHT, 10.0 * w)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var prefix := "Left" if side == 0 else "Right"
		pose.add_rotation(prefix + "Arm", Vector3.BACK, 26.0 * s * w)
		pose.add_rotation(prefix + "Arm", Vector3.RIGHT, 22.0 * w)
		pose.add_rotation(prefix + "ForeArm", Vector3.RIGHT, 30.0 * w)


## Held in a grab: shoulders hunched under the other's arms, hands pushing
## at their chest, the feet scrabbling (`t` the clock).
static func held(pose: ProceduralPose, w: float, t: float) -> void:
	if w < 0.001:
		return
	var jolt := sin(t * 13.0) * 3.0 * w
	pose.add_crouch(8.0 * w)
	pose.add_rotation("Spine1", Vector3.RIGHT, -6.0 * w + jolt)
	pose.add_rotation("Neck", Vector3.RIGHT, 8.0 * w)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var prefix := "Left" if side == 0 else "Right"
		pose.add_rotation(prefix + "Shoulder", Vector3.BACK, 8.0 * s * w)
		pose.add_rotation(prefix + "Arm", Vector3.RIGHT, -48.0 * w + jolt)
		pose.add_rotation(prefix + "ForeArm", Vector3.RIGHT, -70.0 * w)


## Spun by a roundhouse: `degrees` (a spring, + to the left) turns the
## whole body at the hips, the chest a little behind it.
static func spin(pose: ProceduralPose, degrees: float) -> void:
	if absf(degrees) < 0.2:
		return
	pose.add_rotation("Hips", Vector3.UP, degrees * 0.7)
	pose.add_rotation("Spine1", Vector3.UP, degrees * 0.2)
	pose.add_rotation("Spine", Vector3.BACK, -degrees * 0.08)


## A leg buckling under a kick: `amount` (a spring, degrees) folds the knee
## on `side` (0 left, 1 right) and drops the hip toward it.
static func buckle(pose: ProceduralPose, side: int, amount: float) -> void:
	if absf(amount) < 0.2:
		return
	var a := maxf(amount, 0.0)
	pose.add_leg_bend(side, a * 0.35, a * 0.9, -a * 0.2)
	pose.add_rotation("Hips", Vector3.BACK, (a * 0.12) * (1.0 if side == 1 else -1.0))
	pose.add_crouch(a * 0.18)


## Launched (juggled) at `progress` 0..1 of the air arc: tipped back off the
## blow, tumbling head over heels with the limbs loose, ending on the back in
## the knockdown's lying pose (a writer then sets fall = 1, or runs `tech`).
## The turn is centred on the chest, not the hips, so it reads as a body
## spinning in the air rather than swinging round its seat.
static func tumble(pose: ProceduralPose, progress: float) -> void:
	if progress <= 0.001:
		return
	var k := sample_tumble(progress, pose.hips_height)
	apply_body_keys(pose, k, 0.0)
	var a := deg_to_rad(float(k[0]))
	var centre := 22.0 * (1.0 - _smooth((progress - 0.75) / 0.25))
	pose.add_hip_shift(Vector3(0.0, centre - centre * cos(a), -centre * sin(a)))


## [pitch, hips height, fore-aft, thigh, knee, curl, arms up, arms out] of a
## launched body at `progress` (pure, unit-tested): a turn and a half back
## (-444 deg ends at the lying -84), the limbs loose and the hips up in the
## air until the last fifth, then set down on the back as in FALL_KEYS.
static func sample_tumble(progress: float, hips_height := 100.0) -> Array:
	var p := clampf(progress, 0.0, 1.0)
	var e := p - sin(TAU * p) / TAU * 0.4
	var lying: Array = _sample(FALL_KEYS, 1.0, hips_height)
	var loose := sin(PI * p)
	var air := [0.0, hips_height, -6.0 * loose, 30.0 + 40.0 * loose, 40.0 + 50.0 * absf(sin(PI * p * 2.0 + 0.6)),
		-10.0 + 30.0 * sin(PI * minf(p * 1.4, 1.0)), 40.0 + 40.0 * loose, 50.0 + 25.0 * loose]
	var down := _smooth((p - 0.8) / 0.2)
	var out := []
	for j in air.size():
		out.append(lerpf(air[j], lying[j], down))
	out[0] = -444.0 * e
	return out


## Tech on landing (`progress` 0..1): a back roll from the lying pose up onto
## the feet into a crouched guard. Also the roll-away get-up.
static func tech_roll(pose: ProceduralPose, progress: float) -> void:
	if progress <= 0.001 or progress >= 0.999:
		return
	apply_body_keys(pose, _sample(BACK_ROLL_KEYS, progress, pose.hips_height), 0.0)


## Wall splat at `progress` 0..1 (see SPLAT_KEYS).
static func wall_splat(pose: ProceduralPose, progress: float) -> void:
	if progress <= 0.001 or progress >= 0.999:
		return
	var k := sample_splat(progress, pose.hips_height)
	apply_body_keys(pose, k, 0.0)
	# The head snaps back on the impact and rolls forward in the slump.
	var snap := sin(PI * clampf(progress / 0.2, 0.0, 1.0))
	pose.add_rotation("Head", Vector3.RIGHT, -12.0 * snap + 14.0 * _smooth((progress - 0.3) / 0.25) * (1.0 - _smooth((progress - 0.7) / 0.2)))


static func sample_splat(progress: float, hips_height := 100.0) -> Array:
	return _sample(SPLAT_KEYS, clampf(progress, 0.0, 1.0), hips_height)


## Stagger steps after a hard blow (`progress` 0..1 of ~0.55 s, `dir` the
## push in the body's frame: x left, y forward; `amp` 0..1.5). The hips are
## knocked along the push and the torso lags behind them, then two quick
## catching steps: the leg on the side the body is falling toward goes first.
static func stagger(pose: ProceduralPose, progress: float, dir: Vector2, amp: float) -> void:
	if progress <= 0.001 or progress >= 0.999 or amp < 0.01:
		return
	var knock := sin(PI * clampf(progress / 0.75, 0.0, 1.0)) * amp
	pose.add_hip_shift(Vector3(dir.x, -0.25 * absf(knock) * 4.0, dir.y) * 9.0 * knock)
	pose.add_crouch(10.0 * knock)
	# The torso is left behind by the hips (whiplash), the head more so.
	pose.add_rotation("Spine", Vector3.RIGHT, 9.0 * dir.y * knock)
	pose.add_rotation("Spine1", Vector3.RIGHT, 7.0 * dir.y * knock)
	pose.add_rotation("Spine", Vector3.BACK, 8.0 * dir.x * knock)
	pose.add_rotation("Neck", Vector3.RIGHT, 6.0 * dir.y * knock)
	# Arms come out a little to catch the balance.
	pose.add_rotation("LeftArm", Vector3.BACK, 14.0 * knock)
	pose.add_rotation("RightArm", Vector3.BACK, -14.0 * knock)
	# Steps: pushed back, the rear (right) foot catches first; pushed to the
	# left, the left foot does.
	var first := 1 if dir.y < 0.0 else 0
	if absf(dir.x) > absf(dir.y):
		first = 0 if dir.x > 0.0 else 1
	var s1 := sin(PI * clampf((progress - 0.04) / 0.34, 0.0, 1.0)) * amp
	var s2 := sin(PI * clampf((progress - 0.34) / 0.32, 0.0, 1.0)) * amp * 0.7
	pose.add_leg_bend(first, 26.0 * s1, 48.0 * s1, -12.0 * s1)
	pose.add_leg_bend(1 - first, 20.0 * s2, 38.0 * s2, -10.0 * s2)


## In the air while striking (a juggle follow-up): the knees tuck under, the
## leg that isn't kicking (`skip`, -1 = none) folded beneath the body.
static func air_tuck(pose: ProceduralPose, w: float, skip := -1) -> void:
	if w < 0.001:
		return
	for side in 2:
		if side == skip:
			continue
		var s := 1.0 if side == 0 else 0.8
		pose.add_leg_bend(side, 46.0 * w * s, 92.0 * w * s, -18.0 * w)
	pose.add_rotation("Spine", Vector3.RIGHT, 6.0 * w)


## [pitch, hips height (cm), fore-aft, thigh, knee, curl, arms up, arms out]
## at a point of the knockdown, for a body whose hips stand `hips_height`
## above its soles. Pure, unit-tested.
static func sample_knockdown(fall: float, rise: float, hips_height := 100.0, style := 0) -> Array:
	if rise > 0.0:
		var keys: Array = RISE_KEYS
		if style == 1:
			keys = KIP_KEYS
		elif style == 2:
			keys = BACK_ROLL_KEYS
		return _sample(keys, clampf(rise, 0.0, 1.0), hips_height)
	return _sample(FALL_KEYS, clampf(fall, 0.0, 1.0), hips_height)


static func _sample(keys: Array, t: float, hh: float) -> Array:
	var i := 0
	while i < keys.size() - 2 and t > keys[i + 1][0]:
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[i + 1]
	var u := _smooth((t - a[0]) / maxf(b[0] - a[0], 0.0001))
	var out := []
	for j in range(1, a.size()):
		var va: float = a[j]
		var vb: float = b[j]
		if j == 2: # Heights at or below 0 count down from standing.
			va = hh + va if va <= 0.0 else va
			vb = hh + vb if vb <= 0.0 else vb
		out.append(lerpf(va, vb, u))
	return out


static func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
