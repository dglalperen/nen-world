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
##
## Movement and reaction layers (ReactionPoses): landing compression, the
## aura step (dodge) and the air dash, the forward roll off a hard landing,
## being knocked down and getting up, sprint form, the lead into a turn and
## the flinch of a blow. Arm goals in front of the body are pushed out by the
## dressed girth (CharacterDresser.appearance_scale) so a wide build's
## forearms clear its chest.
##
## Kicks: the kicking leg is set as a whole-leg goal (CombatPose.Leg) on top of
## everything else, from the rest leg in the character's frame, so the walk
## cycle underneath can't bend it; the standing foot pivots on its ball with
## half the hip turn (a roundhouse turns the heel toward the target).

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
## Reeling from a broken guard or a parried blow (arms knocked open).
var reel := 0.0
## Weight of the kicking leg's goal this frame (0 = no kick), for the foot IK.
var kick_weight := 0.0

## Movement and reactions. All 0..1 so a multiplayer snapshot can carry them
## (see NET_KEYS); the player sets them every frame, a puppet copies them.
## Landing compression (already a spring on the player's side).
var land := 0.0
## Aura step: weight, and its direction relative to facing as a fraction of
## a turn (0 = forward, 0.25 = to the left, 0.5 = back, 0.75 = right).
var dodge := 0.0
var dodge_dir := 0.5
## Air dash tuck.
var air_dash := 0.0
## Forward roll progress (0 and 1 = not rolling).
var roll := 0.0
## Knockdown: `fall` 0 standing -> 1 lying on the back; `rise` 0 -> 1 back up.
var fall := 0.0
var rise := 0.0
## Sprint form (deeper lean, driven arms).
var sprint := 0.0
## Not synced (local feel only): turn lead (-1..1, + = turning left) and the
## flinch springs (degrees: pitch, roll, yaw) with the head snap.
var turn := 0.0
## Head and chest turned toward something off to the side (deg, + = left),
## e.g. a locked-on target while running past it.
var look_yaw := 0.0
var flinch := Vector3.ZERO
var head_snap := 0.0
## Dressed girth (CharacterDresser.appearance_scale), refreshed now and then.
var girth := 1.0
const NET_KEYS := ["land", "dodge", "dodge_dir", "air_dash", "roll", "fall", "rise", "sprint"]

## --- Combat depth (round 6). Written by PlayerCombat for the player and by
## the opponents for themselves; all smoothed or self-timed here, so a writer
## may set them as plain on/off values without snapping the pose.
## Charged heavy wind-up held (0..1): the body sinks and coils over the rear
## leg, the rear fist draws back past the hip, the lead hand reaches out to
## measure; trembling grows near full charge.
var heavy_charge := 0.0
## The current kick is thrown out of a sprint: a leaping kick. The body leaves
## the ground (hips lifted), the standing leg tucks under, the arms swing.
var flying := false
## Ko charge riding the current strike, whatever the limb (0..1). A Ko-kick
## swings bigger and more committed: deeper chamber, more hip, further reach.
## The punch Ko (Kind.KO) still reads `ko_charge` as before.
var strike_ko := 0.0
## In the air while striking (juggle follow-up, 0..1): knees tucked, the
## non-striking leg folded under, the chest over the blow.
var airborne := 0.0
## Launched (juggled): 0 = not, otherwise the progress through the air arc
## (0..1, 1 = at the ground). The body tips back and tumbles head over heels
## with the limbs loose. `tech` (0..1 progress) is the recovery on landing: a
## roll back onto the feet into a crouched guard.
var tumble := 0.0
var tech := 0.0
## Wall splat progress (0 = none, 0..1): the back slams flat into the wall
## (head snapped back, arms flung), slides down into a slump, then pushes off
## back up to the guard.
var wall_splat := 0.0
## Ren flare (0..1 target): chest and arms thrown open, head back, as aura
## bursts out. Eased in fast and out slowly, so a writer can set 1 for the
## burst and 0 after.
var ren_flare := 0.0
## How the next get-up looks: 0 = sit up and stand (the knockdown's own
## rise), 1 = a kip-up (skilled: legs whip, the body springs up off the
## shoulders), 2 = a roll back over the shoulder onto the feet (roll-away).
var rise_style := 0
## Combat fields a multiplayer snapshot may carry (all floats 0..1 except
## rise_style). Kept apart from NET_KEYS so the existing packet stays as is;
## remote players pass them through if the snapshot sends them.
const NET_COMBAT_KEYS := ["heavy_charge", "strike_ko", "airborne", "tumble", "tech", "wall_splat", "ren_flare"]
## Optional, per limb (left arm, right arm, left leg, right leg): how much
## aura is packed into it beyond Ten (0..1, e.g. Ryu or Ko from AuraFlow).
## Only thickens the strike trail; empty = derive from the strike alone.
var limb_aura := PackedFloat32Array()
## The white aura smear behind fast limbs (created in _ready, not headless).
var trail: StrikeTrail

## Knuckle positions (skeleton space, after all layers) of the left and right
## fist, recorded each update. Skeleton3D only exposes the posed result while
## the modifiers run, so hit detection reads it from here.
var fists := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var fists_ready := false
## Kick contact points per leg (skeleton space): toes, ankle, mid-shin; left
## leg first (0..2), then right (3..5). Recorded like the fists.
var feet := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])

var _weights := {"ren": 0.0, "tremble": 0.0, "zetsu": 0.0, "exhausted": 0.0, "hang": 0.0, "stationary": 1.0,
	"fight": 0.0, "guard": 0.0, "ko": 0.0, "ko_charge": 0.0, "en": 0.0, "en_open": 0.0, "gyo": 0.0, "reel": 0.0,
	"heavy_charge": 0.0, "charging": 0.0, "flying": 0.0, "airborne": 0.0, "strike_ko": 0.0}
const _RATES := {"ren": 7.0, "tremble": 6.0, "zetsu": 3.0, "exhausted": 2.5, "hang": 6.0, "stationary": 6.0,
	"fight": 7.0, "guard": 13.0, "ko": 9.0, "ko_charge": 10.0, "en": 4.0, "en_open": 3.0, "gyo": 5.0, "reel": 14.0,
	"heavy_charge": 6.0, "charging": 9.0, "flying": 12.0, "airborne": 10.0, "strike_ko": 14.0}
## Ren flare: eased in fast (the burst), out slowly (the aura settling).
const FLARE_IN := 26.0
const FLARE_OUT := 3.5
var _flare := 0.0
## Hit reaction springs (local feel, driven by take_hit): a spin from round
## blows (deg, + to the left), a buckling knee (deg, on _buckle_side), the
## guard pushed back by a heavy (0..1), and the stagger clock.
var _spin := 0.0
var _spin_vel := 0.0
var _buckle := 0.0
var _buckle_vel := 0.0
var _buckle_side := 0
var _guard_push := 0.0
var _guard_push_vel := 0.0
var _stagger_p := 0.0
var _stagger_dir := Vector2.ZERO
var _stagger_amp := 0.0
## Seconds a full stagger (two catching steps) takes.
const STAGGER_TIME := 0.55
## The current strike's foot pivot, leaping-kick lift (cm) and standing-leg tuck.
var _pivot := 0.0
var _pivot_side := 1
var _lift := 0.0
var _tuck := 0.0
## Combat-body hip shift and yaw that the planted feet undo (see _plant_legs).
var _plant_shift := Vector3.ZERO
var _plant_yaw := 0.0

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
## Hips joint height above the soles in the rest pose (skeleton units, cm).
var _hips_height := 100.0
var _girth_check := 0.0
## Weight of the full-body reactions (roll, knockdown) that own the arms.
var _body_takeover := 0.0
## The kicking leg this frame: its goal and side (null = no kick).
var _leg_goal: CombatPose.Leg = null
var _leg_side := 1


func _ready() -> void:
	_make_trail()


## The strike trail, kept outside the character: the dressing, aura and
## Hatsu code treat every mesh under a model as skinned body (the trail is
## top_level anyway). Freed when the pose leaves the tree, made again when
## it comes back (a character hidden by being taken out of the scene).
func _make_trail() -> void:
	if DisplayServer.get_name() == "headless" or trail != null or not is_inside_tree():
		return
	trail = StrikeTrail.new()
	trail.name = "StrikeTrail"
	trail.pose = self
	var host: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	host.add_child.call_deferred(trail)


func _enter_tree() -> void:
	if is_node_ready():
		_make_trail()


func _exit_tree() -> void:
	if trail and is_instance_valid(trail):
		trail.queue_free()
	trail = null


func _validate_bone_names() -> void:
	_bones.clear()


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if _bones.is_empty():
		_cache_bones(skeleton)
	_time += delta
	_girth_check -= delta
	if _girth_check <= 0.0:
		_girth_check = 1.0
		girth = CharacterDresser.appearance_scale(skeleton)
	_smooth_weights(delta)
	_ops.clear()
	_overlay_crouch = 0.0
	_step_springs(delta)
	_body_takeover = ReactionPoses.takeover_all(roll, fall, rise, tumble, tech, wall_splat)
	_frame = _combat_frame()
	_layer_breathing(delta)
	_layer_stances()
	_layer_combat_body(_frame.body)
	_layer_tremble(_frame.body.tremble)
	_layer_motion()
	for overlay in _overlays:
		if overlay.is_valid():
			overlay.call(self, delta)
	_layer_overlay_crouch()
	_apply(skeleton)
	_plant_legs(skeleton)
	for side in 2:
		_solve_arm(skeleton, side, _frame.arms[side])
	if _leg_goal != null and kick_weight > 0.001:
		_solve_leg(skeleton, _leg_side, _leg_goal, kick_weight)
	_curl_fingers(skeleton)
	_record_fists(skeleton)


func _record_fists(skeleton: Skeleton3D) -> void:
	for side in 2:
		var prefix := "Left" if side == 0 else "Right"
		var bone: int = _bones.get(prefix + "HandMiddle1", -1)
		if bone >= 0:
			fists[side] = skeleton.get_bone_global_pose(bone).origin
		var knee: int = _bones.get(prefix + "Leg", -1)
		var ankle: int = _bones.get(prefix + "Foot", -1)
		var toe: int = _bones.get(prefix + "ToeBase", ankle)
		if knee >= 0 and ankle >= 0:
			var a := skeleton.get_bone_global_pose(ankle).origin
			feet[side * 3] = skeleton.get_bone_global_pose(toe).origin
			feet[side * 3 + 1] = a
			feet[side * 3 + 2] = (skeleton.get_bone_global_pose(knee).origin + a) * 0.5
	fists_ready = true


func _smooth_weights(delta: float) -> void:
	var targets := {"ren": ren, "tremble": tremble, "zetsu": zetsu, "exhausted": exhausted,
		"hang": hang, "stationary": stationary, "fight": fight, "guard": guard, "ko": ko,
		"ko_charge": ko_charge, "en": en, "en_open": en_open, "gyo": gyo, "reel": reel,
		"heavy_charge": heavy_charge, "charging": 1.0 if heavy_charge > 0.01 else 0.0,
		"flying": 1.0 if flying and strike_move != null and strike_move.is_kick else 0.0,
		"airborne": airborne, "strike_ko": strike_ko}
	for key: String in targets:
		_weights[key] = lerpf(_weights[key], targets[key], 1.0 - exp(-_RATES[key] * delta))
	var flare_rate := FLARE_IN if ren_flare > _flare else FLARE_OUT
	_flare = lerpf(_flare, clampf(ren_flare, 0.0, 1.0), 1.0 - exp(-flare_rate * delta))
	if _flare < 0.002 and ren_flare <= 0.0:
		_flare = 0.0


## Stances from the smoothed weights, with the current strike layered on top.
func _combat_frame() -> CombatPose.Frame:
	# Hanging owns the arms: a guard or strike that is still fading out must
	# not pull the hands off the ledge.
	var free_arms: float = (1.0 - clampf(_weights.hang, 0.0, 1.0)) * (1.0 - _body_takeover)
	var f := CombatPose.stance(_weights.fight * free_arms, _weights.guard * free_arms, _weights.ko * free_arms,
		_weights.ko_charge * free_arms, _weights.en, _weights.en_open, _weights.gyo)
	# A heavy blow on the guard shoves the forearms back into the face and
	# rocks the weight onto the heels.
	var push := clampf(_guard_push, -0.3, 1.5) * free_arms
	if absf(push) > 0.01:
		f.body = f.body.plus({"lean": -6.0 * push, "neck": 4.0 * push, "shift": Vector3(0, 0, -4.0 * push)})
		for side in 2:
			f.arms[side].offset += Vector3(-1.0, 2.0, -8.0) * push
	# Charged heavy: coiled over the rear leg while the charge is held.
	var charge_w: float = _weights.charging * free_arms
	if charge_w > 0.001:
		f.body = f.body.lerp_to(CombatPose.heavy_charge_body(_weights.heavy_charge), charge_w)
		f.arms[0] = f.arms[0].layer(CombatPose.HEAVY_CHARGE_LEAD, charge_w)
		f.arms[1] = f.arms[1].layer(CombatPose.HEAVY_CHARGE_REAR, charge_w)
	var reel_w: float = _weights.reel * free_arms
	if reel_w > 0.001:
		f.body = f.body.lerp_to(CombatPose.REEL_BODY, reel_w)
		f.arms[0] = f.arms[0].layer(CombatPose.REEL_LEAD, reel_w)
		f.arms[1] = f.arms[1].layer(CombatPose.REEL_REAR, reel_w)
	_leg_goal = null
	kick_weight = 0.0
	_pivot = 0.0
	_lift = 0.0
	_tuck = 0.0
	if strike_move != null:
		var mods := {"charge": _weights.heavy_charge, "ko": _weights.strike_ko, "flying": _weights.flying > 0.5}
		var s := CombatPose.strike(strike_move, strike_time, strike_aim, _weights.ko_charge, mods)
		var blend: float = s.blend * free_arms
		_pivot = float(s.get("pivot", 0.0)) * blend
		_pivot_side = int(s.get("pivot_side", 1))
		_lift = float(s.get("lift", 0.0)) * blend * _weights.flying
		_tuck = float(s.get("tuck", 0.0)) * blend * _weights.flying
		var side := strike_move.side
		f.body = f.body.lerp_to(s.body, blend)
		f.arms[side] = f.arms[side].layer(s.arm, blend)
		f.arms[1 - side] = f.arms[1 - side].layer(s.off, blend)
		var leg: CombatPose.Leg = s.get("leg")
		if leg != null:
			_leg_goal = leg
			_leg_side = side
			kick_weight = blend * (1.0 - _body_takeover)
	# Ren flare over everything else: the burst throws the arms open even
	# out of a guard or a strike's recovery.
	var flare_w := _flare * (1.0 - clampf(_weights.hang, 0.0, 1.0)) * (1.0 - _body_takeover)
	if flare_w > 0.001:
		f.body = f.body.lerp_to(CombatPose.REN_FLARE_BODY, flare_w)
		f.arms[0] = f.arms[0].layer(CombatPose.REN_FLARE_ARM, flare_w)
		f.arms[1] = f.arms[1].layer(CombatPose.REN_FLARE_ARM, flare_w)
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
	# Kicking, the standing foot pivots with half the turn instead.
	# Punching, the pivoting foot (rear on a cross, lead on a hook) turns on
	# its ball with part of the turn and lifts its heel.
	var pivot := [1.0, 1.0]
	if kick_weight > 0.0:
		pivot[1 - _leg_side] = 1.0 - 0.5 * kick_weight
	if _pivot > 0.001:
		pivot[_pivot_side] = minf(pivot[_pivot_side], 1.0 - 0.55 * _pivot)
		var foot_bone := "LeftFoot" if _pivot_side == 0 else "RightFoot"
		var toe_bone := "LeftToeBase" if _pivot_side == 0 else "RightToeBase"
		_add(foot_bone, Vector3.RIGHT, 16.0 * _pivot)
		_add(toe_bone, Vector3.RIGHT, -16.0 * _pivot)
	_add("Hips", Vector3.UP, body.hip_yaw)
	_add("LeftUpLeg", Vector3.UP, -body.hip_yaw * pivot[0])
	_add("RightUpLeg", Vector3.UP, -body.hip_yaw * pivot[1])
	_plant_yaw = body.hip_yaw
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
	_plant_shift = body.shift


## Movement and reaction layers (see the fields): ReactionPoses writes them
## through the overlay API, so the sparring partner can share them.
func _layer_motion() -> void:
	var still: float = _weights.stationary
	ReactionPoses.landing(self, land, still)
	ReactionPoses.sprint_form(self, sprint)
	ReactionPoses.turn_lead(self, turn * still)
	ReactionPoses.look(self, look_yaw * (1.0 - _body_takeover))
	ReactionPoses.step(self, dodge, dodge_dir * TAU)
	ReactionPoses.air_dash(self, air_dash)
	ReactionPoses.roll(self, roll)
	ReactionPoses.knockdown(self, fall, rise, rise_style)
	ReactionPoses.tumble(self, tumble)
	ReactionPoses.tech_roll(self, tech)
	ReactionPoses.wall_splat(self, wall_splat)
	if _stagger_p > 0.0:
		ReactionPoses.stagger(self, _stagger_p, _stagger_dir, _stagger_amp * (1.0 - _body_takeover))
	ReactionPoses.spin(self, _spin * (1.0 - _body_takeover))
	ReactionPoses.buckle(self, _buckle_side, _buckle * (1.0 - _body_takeover))
	# Striking in the air: knees tucked under the blow.
	var skip := _leg_side if kick_weight > 0.01 else -1
	ReactionPoses.air_tuck(self, _weights.airborne * (1.0 - _body_takeover) * (1.0 if strike_move else 0.6), skip)
	# Leaping kick: the hips rise off the ground, the standing leg tucks up.
	if _lift > 0.01 or _tuck > 0.01:
		add_hip_shift(Vector3(0.0, _lift, 0.0))
		add_leg_bend(1 - _leg_side, 62.0 * _tuck, 112.0 * _tuck, -14.0 * _tuck)
	if absf(flinch.x) + absf(flinch.y) + absf(flinch.z) + absf(head_snap) > 0.05:
		OpponentPoses.flinch(self, flinch.x, flinch.y, flinch.z, head_snap)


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

	var offset := _girth_clear(goal.offset) * mirror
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


## Sets the kicking leg from its goal (CombatPose.Leg): the rest leg (straight
## down) turned by roll, abduction, flexion and swing in the character's frame,
## the shin folded back by the knee angle, the foot pitched. Global rotations,
## so whatever the animation did to the leg is replaced, blended by `w`.
func _solve_leg(skeleton: Skeleton3D, side: int, goal: CombatPose.Leg, w: float) -> void:
	var prefix := "Left" if side == 0 else "Right"
	var thigh: int = _bones.get(prefix + "UpLeg", -1)
	var shin: int = _bones.get(prefix + "Leg", -1)
	var foot: int = _bones.get(prefix + "Foot", -1)
	if thigh < 0 or shin < 0 or foot < 0:
		return
	var sgn := 1.0 if side == 0 else -1.0
	var chain := Quaternion(Vector3.UP, deg_to_rad(goal.yaw * sgn)) \
		* Quaternion(Vector3.RIGHT, deg_to_rad(-goal.flex)) \
		* Quaternion(Vector3.BACK, deg_to_rad(goal.abduct * sgn)) \
		* Quaternion(Vector3.UP, deg_to_rad(-goal.roll * sgn))
	var knee := Quaternion(Vector3.RIGHT, deg_to_rad(goal.knee))
	var ankle := Quaternion(Vector3.RIGHT, deg_to_rad(goal.foot))
	var rest_thigh := skeleton.get_bone_global_rest(thigh).basis.get_rotation_quaternion()
	var rest_shin := skeleton.get_bone_global_rest(shin).basis.get_rotation_quaternion()
	var rest_foot := skeleton.get_bone_global_rest(foot).basis.get_rotation_quaternion()
	_set_global_rotation(skeleton, thigh, (chain * rest_thigh).normalized(), w)
	_set_global_rotation(skeleton, shin, (chain * knee * rest_shin).normalized(), w)
	_set_global_rotation(skeleton, foot, (chain * knee * ankle * rest_foot).normalized(), w)


## Keeps the standing feet where they were while the combat body shifts and
## turns the hips over them: without this a power straight's 9 cm hip drive
## and a roundhouse's 66 deg hip turn slide both feet across the floor. Each
## planted leg is re-solved with a two-bone IK (knee kept in the plane the
## pose gave it, foot orientation kept), so the knees bend and straighten to
## absorb the weight transfer instead. The kicking leg, a leaping kick and the
## whole-body reactions are left alone; moving, the walk cycle owns the feet.
func _plant_legs(skeleton: Skeleton3D) -> void:
	var plant: float = _weights.stationary * (1.0 - _body_takeover) * (1.0 - _weights.flying) * (1.0 - _weights.airborne)
	if plant < 0.01 or (_plant_shift.length_squared() < 0.04 and absf(_plant_yaw) < 0.5):
		return
	var hips: int = _bones.get("Hips", -1)
	if hips < 0:
		return
	var centre := skeleton.get_bone_global_pose(hips).origin
	var unturn := Quaternion(Vector3.UP, deg_to_rad(-_plant_yaw))
	for side in 2:
		if kick_weight > 0.01 and side == _leg_side:
			continue
		var prefix := "Left" if side == 0 else "Right"
		var thigh: int = _bones.get(prefix + "UpLeg", -1)
		var shin: int = _bones.get(prefix + "Leg", -1)
		var foot: int = _bones.get(prefix + "Foot", -1)
		if thigh < 0 or shin < 0 or foot < 0:
			continue
		var ankle := skeleton.get_bone_global_pose(foot).origin
		# Where the ankle would be had the hips not turned or moved.
		var rel := ankle - centre
		var flat := Vector3(rel.x, 0.0, rel.z)
		var back := (unturn * flat) - flat
		var target := ankle + (back - _plant_shift) * plant
		_two_bone_leg(skeleton, thigh, shin, foot, target)


## Two-bone IK for a leg in skeleton space: the ankle to `target`, the knee in
## the plane it already bends in, the foot's orientation unchanged.
func _two_bone_leg(skeleton: Skeleton3D, thigh: int, shin: int, foot: int, target: Vector3) -> void:
	var hip := skeleton.get_bone_global_pose(thigh).origin
	var knee := skeleton.get_bone_global_pose(shin).origin
	var ankle := skeleton.get_bone_global_pose(foot).origin
	var l1 := hip.distance_to(knee)
	var l2 := knee.distance_to(ankle)
	if l1 < 0.01 or l2 < 0.01:
		return
	var foot_rot := skeleton.get_bone_global_pose(foot).basis.get_rotation_quaternion()
	var offset := target - hip
	var dir := offset.normalized()
	var d := clampf(offset.length(), absf(l1 - l2) + 0.5, (l1 + l2) * 0.999)
	var pole := knee - hip
	var bend := pole - dir * pole.dot(dir)
	if bend.length_squared() < 1e-5:
		bend = Vector3.FORWARD - dir * dir.z
	bend = bend.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var knee_goal := hip + (dir * cos_a + bend * sqrt(1.0 - cos_a * cos_a)) * l1
	var thigh_rot := skeleton.get_bone_global_pose(thigh).basis.get_rotation_quaternion()
	_set_global_rotation(skeleton, thigh, _arc(knee - hip, knee_goal - hip) * thigh_rot, 1.0)
	knee = skeleton.get_bone_global_pose(shin).origin
	ankle = skeleton.get_bone_global_pose(foot).origin
	var shin_rot := skeleton.get_bone_global_pose(shin).basis.get_rotation_quaternion()
	var reach := knee + (hip + dir * d - knee).normalized() * l2
	_set_global_rotation(skeleton, shin, _arc(ankle - knee, reach - knee) * shin_rot, 1.0)
	_set_global_rotation(skeleton, foot, foot_rot, 1.0)


static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	if from.length_squared() < 1e-8 or to.length_squared() < 1e-8:
		return Quaternion.IDENTITY
	var a := from.normalized()
	var b := to.normalized()
	if a.dot(b) > 0.99999:
		return Quaternion.IDENTITY
	return Quaternion(a, b)


## A blow landed on this body: kicks off the reaction springs that make it
## read by region, strength and direction. Shared by the player (PlayerCombat),
## puppets, Tsumugi, the wanderers and Oboro, so a roundhouse spins all of
## them the same way. `local_dir` is the blow's travel in the body's frame
## (+x its left, +z its forward; a blow from the front has z < 0), `force`
## ~0.15 (a tap) .. 1.5 (a heavy), `region` an AuraFlow.Region, `move_kind`
## a StrikeMove.Kind (-1 unknown), `blocked` through a guard.
##  - round blows (hook, roundhouse, Ko-kicks) to the head or body spin it,
##  - low kicks to a leg buckle that knee,
##  - hard clean blows stagger it two catching steps along the push,
##  - heavies on the guard shove the forearms back into the face.
func take_hit(local_dir: Vector3, force: float, region: int, move_kind := -1, blocked := false) -> void:
	var f := clampf(force, 0.0, 1.6)
	var flat := Vector2(local_dir.x, local_dir.z)
	flat = flat.normalized() if flat.length_squared() > 1e-4 else Vector2(0.0, -1.0)
	var round_blow := move_kind == StrikeMove.Kind.HOOK or move_kind == StrikeMove.Kind.ROUNDHOUSE
	var legs := region == AuraFlow.Region.LEFT_LEG or region == AuraFlow.Region.RIGHT_LEG
	if blocked:
		var heavy_blow := f > 0.55 or move_kind in [StrikeMove.Kind.HEAVY, StrikeMove.Kind.KO, StrikeMove.Kind.AXE_KICK,
			StrikeMove.Kind.ROUNDHOUSE, StrikeMove.Kind.DASH]
		_guard_push_vel += (9.0 if heavy_blow else 3.5) * clampf(f / 0.5, 0.4, 1.6)
		return
	if round_blow and not legs:
		# Turned away from the blow: a blow travelling to the body's right
		# (x < 0) turns it to the right (negative yaw).
		_spin_vel += signf(flat.x if absf(flat.x) > 0.15 else -1.0) * 520.0 * f
	if legs and (move_kind == StrikeMove.Kind.LOW_KICK or move_kind == -1 or f > 0.3):
		_buckle_side = 0 if region == AuraFlow.Region.LEFT_LEG else 1
		_buckle_vel += 360.0 * clampf(f / 0.6, 0.4, 1.6)
	if f >= 0.5 and not legs:
		_stagger_p = 0.001
		_stagger_dir = flat
		_stagger_amp = clampf((f - 0.3) / 0.8, 0.25, 1.2)


## Steps the reaction springs and the stagger clock (see take_hit).
func _step_springs(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_spin_vel += (-90.0 * _spin - 2.0 * sqrt(90.0) * 0.6 * _spin_vel) * dt
	_spin += _spin_vel * dt
	_buckle_vel += (-140.0 * _buckle - 2.0 * sqrt(140.0) * 0.7 * _buckle_vel) * dt
	_buckle += _buckle_vel * dt
	_guard_push_vel += (-180.0 * _guard_push - 2.0 * sqrt(180.0) * 0.55 * _guard_push_vel) * dt
	_guard_push += _guard_push_vel * dt
	if _stagger_p > 0.0:
		_stagger_p += dt / STAGGER_TIME
		if _stagger_p >= 1.0:
			_stagger_p = 0.0
	for name: String in ["_spin", "_buckle", "_guard_push"]:
		if absf(get(name)) < 0.01 and absf(get(name + "_vel")) < 0.05:
			set(name, 0.0)
			set(name + "_vel", 0.0)


## How much the feet are off the ground in the pose itself (0 = planted):
## a leaping kick, a launched tumble, the tech roll. PlayerFootIK lets go by it.
func ground_release() -> float:
	return clampf(maxf(_weights.flying, maxf(_body_takeover, _weights.airborne)), 0.0, 1.0)


## How much `side`'s foot is free of the ground this frame (the kicking leg,
## or the standing leg tucked in a leaping kick), for a per-foot ground fit.
func foot_release(side: int) -> float:
	var r := ground_release()
	if side == _leg_side:
		r = maxf(r, kick_weight)
	else:
		r = maxf(r, _tuck)
	return clampf(r, 0.0, 1.0)


## A wide build (girth above 1) needs its hands further out and forward to
## clear the chest: goals in front of the torso are pushed by the extra bulk.
## Mirrored frame (cm): +x outward, +z forward.
func _girth_clear(offset: Vector3) -> Vector3:
	var extra := clampf(girth - 1.0, -0.1, 0.4)
	if absf(extra) < 0.005:
		return offset
	var in_front := clampf(offset.z / 18.0, 0.0, 1.0) * clampf((offset.y + 40.0) / 25.0, 0.0, 1.0)
	return offset + Vector3(16.0, 2.0, 20.0) * extra * in_front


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


## For overlays: moves the hips joint by `cm` (skeleton space: +x left, +y up,
## +z forward), on top of the stance's own shift. Requests add up.
func add_hip_shift(cm: Vector3) -> void:
	_hip_offset += cm


## For overlays: bends one leg without lowering the hips (add_crouch lowers
## them to keep the feet planted; a body lying or rolling has no planted feet).
## Thigh forward by `thigh` degrees, the knee folds by `knee`, the foot by `foot`.
func add_leg_bend(side: int, thigh: float, knee: float, foot: float) -> void:
	var prefix := "Left" if side == 0 else "Right"
	_add(prefix + "UpLeg", Vector3.RIGHT, -thigh)
	_add(prefix + "Leg", Vector3.RIGHT, knee)
	_add(prefix + "Foot", Vector3.RIGHT, foot)


## Height of the hips joint above the soles when standing (skeleton units).
var hips_height: float:
	get: return _hips_height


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
	var hips: int = _bones.get("Hips", -1)
	var toe: int = _bones.get("LeftToe_End", _bones.get("LeftToeBase", -1))
	if hips >= 0:
		var hip_y := skeleton.get_bone_global_rest(hips).origin.y
		var sole_y := skeleton.get_bone_global_rest(toe).origin.y if toe >= 0 else 0.0
		_hips_height = maxf(hip_y - minf(sole_y, 0.0), 40.0)
