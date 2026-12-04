class_name ProceduralPose
extends SkeletonModifier3D
## Layers procedural motion on top of whatever animation is playing:
## breathing, the Ren power stance (knees bent, elbows back, fists clenched,
## trembling under high output), a calm Zetsu posture, an exhausted slump,
## arms reaching up while hanging from a ledge, and the fighting and technique
## poses from CombatPose (fighting stance, guard, Ko coil, strikes, En, Gyo).
##
## Rotations are written in skeleton space, where +X is the character's left,
## +Y is up and +Z is forward. Bones are processed parent-first, so each
## rotation is applied around the bone's current (already posed) orientation.
## Arms in the combat poses are placed with a two-bone IK (shoulder, elbow,
## wrist) that keeps the elbow a true hinge and rolls the forearm for the fist.

const PREFIX := "mixamorig_"
const FINGERS := ["Index", "Middle", "Ring", "Pinky"]
const FINGER_CURL := [70.0, 95.0, 60.0]
const THUMB_CURL := [20.0, 35.0, 25.0]
## Share of the forearm roll taken by the forearm; the hand takes the rest.
const FOREARM_ROLL_SHARE := 0.6
## How much of the torso twist the neck and head undo to keep the eyes on target.
const NECK_COUNTER := 0.5
const HEAD_COUNTER := 0.3

# Target weights 0..1, set every frame by the player.
var ren := 0.0
var tremble := 0.0
var zetsu := 0.0
var exhausted := 0.0
var hang := 0.0
## 1 when standing still on the ground; gates the leg stance.
var stationary := 1.0
## Fighting stance between strikes (hands up).
var fight := 0.0
## Held guard.
var guard := 0.0
## Ko coil pose weight, and the charge itself (drives depth and trembling).
var ko := 0.0
var ko_charge := 0.0
## En pose weight, and how far the sphere has spread (0..1) for the opening arms.
var en := 0.0
var en_open := 0.0
var gyo := 0.0
## The strike being thrown (null = none), seconds into it, and its aim height (cm).
var strike_move: StrikeMove = null
var strike_time := 0.0
var strike_aim := 4.0

## Knuckle positions (skeleton space, after all layers) of the left and right
## fist, recorded each update. Skeleton3D only exposes the posed result while
## the modifiers run, so hit detection reads it from here.
var fists := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var fists_ready := false

var _weights := {"ren": 0.0, "tremble": 0.0, "zetsu": 0.0, "exhausted": 0.0, "hang": 0.0, "stationary": 1.0,
	"fight": 0.0, "guard": 0.0, "ko": 0.0, "ko_charge": 0.0, "en": 0.0, "en_open": 0.0, "gyo": 0.0}
const _RATES := {"ren": 7.0, "tremble": 6.0, "zetsu": 3.0, "exhausted": 2.5, "hang": 6.0, "stationary": 6.0,
	"fight": 7.0, "guard": 13.0, "ko": 9.0, "ko_charge": 10.0, "en": 4.0, "en_open": 3.0, "gyo": 5.0}

var _bones := {}
var _leg_length := 0.0
var _time := 0.0
var _breath_phase := 0.0
var _ops := {}
## Extra pose layers from other systems (Hatsu techniques): callables taking
## (pose: ProceduralPose, delta: float) that call `add_rotation`. Run after the
## built-in body layers, before the arm IK. Use add_overlay / remove_overlay.
var _overlays: Array[Callable] = []
## Knee bend (degrees at the thigh) requested by overlays this frame.
var _overlay_crouch := 0.0
var _frame: CombatPose.Frame
var _hip_offset := Vector3.ZERO
var _crouch := 0.0


func _validate_bone_names() -> void:
	_bones.clear()


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if _bones.is_empty():
		_cache_bones(skeleton)
	_time += delta
	_smooth_weights(delta)
	_ops.clear()
	_frame = _combat_frame()
	_layer_breathing(delta)
	_layer_stances()
	_layer_combat_body(_frame.body)
	_layer_tremble(_frame.body.tremble)
	_overlay_crouch = 0.0
	for overlay in _overlays:
		if overlay.is_valid():
			overlay.call(self, delta)
	_layer_overlay_crouch()
	_apply(skeleton)
	for side in 2:
		_solve_arm(skeleton, side, _frame.arms[side])
	_curl_fingers(skeleton)
	_record_fists(skeleton)


func _record_fists(skeleton: Skeleton3D) -> void:
	for side in 2:
		var bone: int = _bones.get(("Left" if side == 0 else "Right") + "HandMiddle1", -1)
		if bone >= 0:
			fists[side] = skeleton.get_bone_global_pose(bone).origin
	fists_ready = true


func _smooth_weights(delta: float) -> void:
	var targets := {"ren": ren, "tremble": tremble, "zetsu": zetsu, "exhausted": exhausted,
		"hang": hang, "stationary": stationary, "fight": fight, "guard": guard, "ko": ko,
		"ko_charge": ko_charge, "en": en, "en_open": en_open, "gyo": gyo}
	for key: String in targets:
		_weights[key] = lerpf(_weights[key], targets[key], 1.0 - exp(-_RATES[key] * delta))


## Stances from the smoothed weights, with the current strike layered on top.
func _combat_frame() -> CombatPose.Frame:
	# Hanging owns the arms: a guard or strike that is still fading out must
	# not pull the hands off the ledge.
	var free_arms: float = 1.0 - clampf(_weights.hang, 0.0, 1.0)
	var f := CombatPose.stance(_weights.fight * free_arms, _weights.guard * free_arms, _weights.ko * free_arms,
		_weights.ko_charge * free_arms, _weights.en, _weights.en_open, _weights.gyo)
	if strike_move != null:
		var s := CombatPose.strike(strike_move, strike_time, strike_aim, _weights.ko_charge)
		var blend: float = s.blend * free_arms
		var side := strike_move.side
		f.body = f.body.lerp_to(s.body, blend)
		f.arms[side] = f.arms[side].layer(s.arm, blend)
		f.arms[1 - side] = f.arms[1 - side].layer(s.off, blend)
	return f


func _layer_breathing(delta: float) -> void:
	var effort: float = maxf(_weights.exhausted, _weights.ren * 0.5)
	var calm: float = maxf(_weights.zetsu, _weights.en)
	var rate_hz: float = lerpf(0.25, 0.6, effort) * lerpf(1.0, 0.8, calm)
	_breath_phase += delta * TAU * rate_hz
	var b: float = sin(_breath_phase) * (1.0 + 2.2 * _weights.exhausted)
	_add("Spine1", Vector3.RIGHT, -0.8 * b)
	_add("Spine2", Vector3.RIGHT, -0.6 * b)
	_add("LeftShoulder", Vector3.BACK, 0.9 * b)
	_add("RightShoulder", Vector3.BACK, -0.9 * b)


func _layer_stances() -> void:
	var w_ren: float = _weights.ren
	var still: float = _weights.stationary
	var exh: float = _weights.exhausted
	var zet: float = _weights.zetsu
	var hng: float = _weights.hang
	var legs_ren := w_ren * still
	var arms_ren := w_ren * (0.35 + 0.65 * still)
	var legs_exh := exh * still

	# Torso: Ren leans in with the chest up; exhaustion hunches; Zetsu settles.
	_add("Spine", Vector3.RIGHT, 3.0 * w_ren + 14.0 * exh + 2.0 * zet)
	_add("Spine1", Vector3.RIGHT, 2.0 * w_ren + 10.0 * exh + 2.0 * zet)
	_add("Neck", Vector3.RIGHT, -7.0 * w_ren + 12.0 * exh + 6.0 * zet - 12.0 * hng)
	_add("LeftShoulder", Vector3.BACK, -3.0 * zet - 4.0 * exh)
	_add("RightShoulder", Vector3.BACK, 3.0 * zet + 4.0 * exh)

	# Arms: Ren draws the elbows back and the fists up to the waist.
	_add("LeftArm", Vector3.BACK, 6.0 * arms_ren)
	_add("LeftArm", Vector3.RIGHT, 26.0 * arms_ren - 8.0 * exh)
	_add("RightArm", Vector3.BACK, -6.0 * arms_ren)
	_add("RightArm", Vector3.RIGHT, 26.0 * arms_ren - 8.0 * exh)
	_add("LeftForeArm", Vector3.RIGHT, -88.0 * arms_ren)
	_add("RightForeArm", Vector3.RIGHT, -88.0 * arms_ren)

	# Hanging: arms reach up and forward to the ledge, slightly apart.
	_add("LeftArm", Vector3.RIGHT, -165.0 * hng)
	_add("LeftArm", Vector3.BACK, -10.0 * hng)
	_add("RightArm", Vector3.RIGHT, -165.0 * hng)
	_add("RightArm", Vector3.BACK, 10.0 * hng)

	# Legs: a wide, sunk Ren stance; knees give a little when exhausted or hanging.
	_crouch = 30.0 * legs_ren + 12.0 * legs_exh
	var thigh := _crouch + 15.0 * hng
	var shin := 2.0 * _crouch + 35.0 * hng
	var foot := _crouch
	for side in ["Left", "Right"]:
		var out := 1.0 if side == "Left" else -1.0
		_add(side + "UpLeg", Vector3.RIGHT, -thigh)
		_add(side + "UpLeg", Vector3.BACK, 7.0 * legs_ren * out)
		_add(side + "Leg", Vector3.RIGHT, shin)
		_add(side + "Foot", Vector3.RIGHT, -foot)


## Torso, legs and shoulder girdle for the fighting and technique poses.
func _layer_combat_body(body: CombatPose.Body) -> void:
	var still: float = _weights.stationary
	# Pelvis turns with the strike; the legs undo it so the feet stay planted.
	_add("Hips", Vector3.UP, body.hip_yaw)
	_add("LeftUpLeg", Vector3.UP, -body.hip_yaw)
	_add("RightUpLeg", Vector3.UP, -body.hip_yaw)
	# Spine: twist builds up the chain, the lean follows the hips.
	_add("Spine", Vector3.UP, body.twist * 0.3)
	_add("Spine1", Vector3.UP, body.twist * 0.3)
	_add("Spine2", Vector3.UP, body.twist * 0.4)
	_add("Spine", Vector3.RIGHT, body.lean * 0.4)
	_add("Spine1", Vector3.RIGHT, body.lean * 0.3)
	_add("Spine2", Vector3.RIGHT, body.lean * 0.3)
	_add("Spine", Vector3.BACK, body.side * 0.5)
	_add("Spine1", Vector3.BACK, body.side * 0.5)
	# Eyes stay on the target: neck and head undo part of the turn and bend.
	var turn := body.twist + body.hip_yaw
	_add("Neck", Vector3.UP, -turn * NECK_COUNTER)
	_add("Head", Vector3.UP, -turn * HEAD_COUNTER)
	_add("Neck", Vector3.RIGHT, body.neck - body.lean * 0.4)
	_add("Neck", Vector3.BACK, -body.side * 0.6)
	_add("Head", Vector3.RIGHT, body.head)
	# Shoulder girdle: protraction swings the clavicle forward, elevation up.
	_add("LeftShoulder", Vector3.UP, -body.pro_l)
	_add("RightShoulder", Vector3.UP, body.pro_r)
	_add("LeftShoulder", Vector3.BACK, body.up_l)
	_add("RightShoulder", Vector3.BACK, -body.up_r)
	# Legs: soft knees (also while moving, a bit less), stride and width.
	var legs := 0.45 + 0.55 * still
	var crouch := body.crouch * legs
	_crouch += crouch
	var stride := body.stride * still
	for side in ["Left", "Right"]:
		var out := 1.0 if side == "Left" else -1.0
		_add(side + "UpLeg", Vector3.RIGHT, -crouch - stride * out)
		_add(side + "UpLeg", Vector3.BACK, body.width * still * out)
		_add(side + "Leg", Vector3.RIGHT, 2.0 * crouch)
		_add(side + "Foot", Vector3.RIGHT, -crouch + stride * out)
	_hip_offset = body.shift


func _layer_overlay_crouch() -> void:
	if _overlay_crouch <= 0.0:
		return
	var still: float = _weights.stationary
	var crouch := minf(_overlay_crouch, 60.0) * (0.45 + 0.55 * still)
	_crouch += crouch
	for side in ["Left", "Right"]:
		_add(side + "UpLeg", Vector3.RIGHT, -crouch)
		_add(side + "Leg", Vector3.RIGHT, 2.0 * crouch)
		_add(side + "Foot", Vector3.RIGHT, -crouch)


func _layer_tremble(extra: float) -> void:
	var tr: float = maxf(_weights.tremble, extra)
	if tr < 0.001:
		return
	var t := _time
	_add("Spine2", Vector3.RIGHT, (sin(t * 41.0) + 0.5 * sin(t * 67.0)) * 0.8 * tr)
	_add("Spine2", Vector3.FORWARD, (sin(t * 37.0 + 1.0) + 0.5 * sin(t * 59.0)) * 0.6 * tr)
	_add("Head", Vector3.RIGHT, sin(t * 31.0 + 2.0) * 0.8 * tr)
	_add("LeftForeArm", Vector3.RIGHT, (sin(t * 53.0) + 0.6 * sin(t * 71.0)) * 1.8 * tr)
	_add("RightForeArm", Vector3.RIGHT, (sin(t * 47.0 + 2.0) + 0.6 * sin(t * 79.0)) * 1.8 * tr)


func _apply(skeleton: Skeleton3D) -> void:
	var hips: int = _bones.get("Hips", -1)
	if hips >= 0:
		# Bent knees lower the hips by the leg's lost height (thigh angle c, shin 2c).
		var drop := _leg_length * (1.0 - cos(deg_to_rad(minf(_crouch, 80.0))))
		skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) + Vector3.DOWN * drop + _hip_offset)
	var order: Array = _ops.keys()
	order.sort()
	for bone: int in order:
		for op: Array in _ops[bone]:
			_rotate(skeleton, bone, op[0], op[1])


## Two-bone IK: places the wrist at the goal (offset from the shoulder joint),
## bends the elbow toward the pole as a hinge, and rolls forearm and hand.
##
## X Bot arm bones: local +X runs along the left arm (-X along the right), the
## elbow hinges around local Y and the forearm folds toward local +Z. Zero roll
## is the thumb-up fist; positive roll about the bone axis pronates.
func _solve_arm(skeleton: Skeleton3D, side: int, goal: CombatPose.Arm) -> void:
	var w := clampf(goal.weight, 0.0, 1.0)
	if w < 0.001:
		return
	var prefix := "Left" if side == 0 else "Right"
	var arm: int = _bones.get(prefix + "Arm", -1)
	var fore: int = _bones.get(prefix + "ForeArm", -1)
	var hand: int = _bones.get(prefix + "Hand", -1)
	if arm < 0 or fore < 0 or hand < 0:
		return
	var sgn := 1.0 if side == 0 else -1.0
	var mirror := Vector3(sgn, 1.0, 1.0)
	var shoulder := skeleton.get_bone_global_pose(arm).origin
	var elbow_now := skeleton.get_bone_global_pose(fore).origin
	var l1 := shoulder.distance_to(elbow_now)
	var l2 := elbow_now.distance_to(skeleton.get_bone_global_pose(hand).origin)

	var offset := goal.offset * mirror
	var tr: float = _frame.body.tremble
	if tr > 0.001:
		offset += Vector3(sin(_time * 43.0 + side), sin(_time * 57.0 + 2.0 * side), sin(_time * 39.0)) * 0.9 * tr
	var dir := offset.normalized()
	var d := clampf(offset.length(), absf(l1 - l2) + 1.0, (l1 + l2) * 0.995)
	var pole := (goal.pole * mirror).normalized()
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
	var upper_basis := Basis(x_upper, hinge, x_upper.cross(hinge)).orthonormalized()
	var x_lower := lower * sgn
	var lower_basis := Basis(x_lower, hinge, x_lower.cross(hinge)).orthonormalized()
	lower_basis = lower_basis.rotated(x_lower, deg_to_rad(goal.pron * FOREARM_ROLL_SHARE))

	_set_global_rotation(skeleton, arm, upper_basis.get_rotation_quaternion(), w)
	_set_global_rotation(skeleton, fore, lower_basis.get_rotation_quaternion(), w)
	var hand_local := Quaternion(Vector3.RIGHT, deg_to_rad(goal.pron * (1.0 - FOREARM_ROLL_SHARE))) \
		* Quaternion(Vector3.BACK, deg_to_rad(goal.wrist * sgn))
	skeleton.set_bone_pose_rotation(hand, skeleton.get_bone_pose_rotation(hand).slerp(hand_local, w).normalized())


## Blends `bone` toward a skeleton-space rotation by weight `w`.
func _set_global_rotation(skeleton: Skeleton3D, bone: int, rotation: Quaternion, w: float) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_rotation := Quaternion.IDENTITY
	if parent >= 0:
		parent_rotation = skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var local := parent_rotation.inverse() * rotation
	skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(local, w).normalized())


## Closes the hands into fists (Ren, strikes, guard) or a grip (hanging), or
## opens them (En).
func _curl_fingers(skeleton: Skeleton3D) -> void:
	var base: float = maxf(_weights.ren, _weights.hang * 0.75)
	for side in 2:
		var goal: CombatPose.Arm = _frame.arms[side]
		var want := goal.fist if goal.fist < 0.0 else maxf(base, goal.fist)
		var curl := lerpf(base, want, clampf(goal.weight, 0.0, 1.0))
		if absf(curl) < 0.01:
			continue
		var prefix := "Left" if side == 0 else "Right"
		var index1: int = _bones.get(prefix + "HandIndex1", -1)
		var pinky1: int = _bones.get(prefix + "HandPinky1", -1)
		if index1 < 0 or pinky1 < 0:
			continue
		# Fingers curl around the knuckle line.
		var knuckles := (skeleton.get_bone_global_pose(pinky1).origin - skeleton.get_bone_global_pose(index1).origin).normalized()
		var sign := 1.0 if side == 0 else -1.0
		for finger: String in FINGERS:
			for j in 3:
				var bone: int = _bones.get("%sHand%s%d" % [prefix, finger, j + 1], -1)
				_rotate(skeleton, bone, knuckles, sign * FINGER_CURL[j] * curl)
		for j in 3:
			var bone: int = _bones.get("%sHandThumb%d" % [prefix, j + 1], -1)
			_rotate(skeleton, bone, knuckles, sign * THUMB_CURL[j] * curl)


## Registers an extra pose layer (see `_overlays`). Safe to call repeatedly.
func add_overlay(layer: Callable) -> void:
	if not _overlays.has(layer):
		_overlays.append(layer)


func remove_overlay(layer: Callable) -> void:
	_overlays.erase(layer)


## For overlays: bends the knees by `degrees` at the thigh (shin twice that,
## foot back to level) and drops the hips to match, so the feet stay planted.
## Requests from several overlays add up. Softened while moving, like the
## combat stance, so it doesn't fight the walk cycle.
func add_crouch(degrees: float) -> void:
	_overlay_crouch += maxf(0.0, degrees)


## For overlays: rotates a bone ("Spine1", "LeftArm", ... without the mixamorig_
## prefix) by `degrees` around a skeleton-space axis (+X = character's left,
## +Y up, +Z forward), on top of everything layered so far this frame.
func add_rotation(bone_name: String, axis: Vector3, degrees: float) -> void:
	_add(bone_name, axis, degrees)


func _add(bone_name: String, axis: Vector3, degrees: float) -> void:
	if absf(degrees) < 0.0001:
		return
	var bone: int = _bones.get(bone_name, -1)
	if bone < 0:
		return
	if not _ops.has(bone):
		_ops[bone] = []
	_ops[bone].append([axis, degrees])


## Rotates `bone` by `degrees` around a skeleton-space `axis`, pivoting at the bone.
func _rotate(skeleton: Skeleton3D, bone: int, axis: Vector3, degrees: float) -> void:
	if bone < 0 or absf(degrees) < 0.0001:
		return
	var parent := skeleton.get_bone_parent(bone)
	var parent_rotation := Quaternion.IDENTITY
	if parent >= 0:
		parent_rotation = skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var turn := Quaternion(axis.normalized(), deg_to_rad(degrees))
	var local := skeleton.get_bone_pose_rotation(bone)
	skeleton.set_bone_pose_rotation(bone, (parent_rotation.inverse() * turn * parent_rotation * local).normalized())


func _cache_bones(skeleton: Skeleton3D) -> void:
	for i in skeleton.get_bone_count():
		_bones[skeleton.get_bone_name(i).trim_prefix(PREFIX)] = i
	var knee: int = _bones.get("LeftLeg", -1)
	var ankle: int = _bones.get("LeftFoot", -1)
	if knee >= 0 and ankle >= 0:
		_leg_length = skeleton.get_bone_rest(knee).origin.length() + skeleton.get_bone_rest(ankle).origin.length()
