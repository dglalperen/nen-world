class_name CombatPose
extends RefCounted
## Pose library for fighting and Nen techniques, as data that ProceduralPose
## applies: a Body (torso twist, crouch, lean, hip shift, shoulder girdle) and
## one Arm goal per side (where the wrist goes, where the elbow points, how the
## forearm rolls, whether the hand is a fist).
##
## Arm offsets are in centimetres from the posed shoulder joint, in the
## character's frame with x mirrored per side: +x = outward (away from the
## body's midline), +y = up, +z = forward. A straight arm reaches ~56 cm.
## Poles are directions the elbow points to, in the same mirrored frame.
## Pronation is the forearm roll in degrees: 0 = thumb up (neutral),
## +90 = palm down, -90 = palm up.
##
## Strikes are keyframed on the StrikeMove timeline: start (the stance it is
## thrown from) -> windup (anticipation) -> extension (snap) -> follow-through
## (slight overshoot) -> back to the fighting stance. The body leads the fist a
## little, so the hips and shoulders turn before the arm snaps out.


class Arm:
	var offset := Vector3(0, -50, 0)
	var pole := Vector3(0, -1, -0.3)
	var pron := 0.0
	## Wrist extension in degrees (back of the hand toward the forearm).
	var wrist := 0.0
	## Finger curl: 1 = fist, 0 = as animated, below 0 opens the hand.
	var fist := 0.0
	## IK blend: 0 = animation, 1 = this goal.
	var weight := 0.0

	func _init(offset_: Vector3 = Vector3(0, -50, 0), pole_: Vector3 = Vector3(0, -1, -0.3),
			pron_: float = 0.0, fist_: float = 0.0, wrist_: float = 0.0) -> void:
		offset = offset_
		pole = pole_
		pron = pron_
		fist = fist_
		wrist = wrist_
		weight = 1.0

	func copy() -> Arm:
		var a := Arm.new(offset, pole, pron, fist, wrist)
		a.weight = weight
		return a

	func lerp_to(o: Arm, t: float) -> Arm:
		var a := Arm.new(offset.lerp(o.offset, t), pole.lerp(o.pole, t), lerpf(pron, o.pron, t),
			lerpf(fist, o.fist, t), lerpf(wrist, o.wrist, t))
		a.weight = lerpf(weight, o.weight, t)
		return a

	## Layers `o` over this goal with weight `w` (o takes over as w -> 1).
	func layer(o: Arm, w: float) -> Arm:
		if w <= 0.0:
			return self
		if weight <= 0.001:
			var a := o.copy()
			a.weight = w * o.weight
			return a
		var b := lerp_to(o, w)
		b.weight = lerpf(weight, 1.0, w * o.weight)
		return b


class Body:
	## Torso yaw (deg) spread over the spine; + turns the right shoulder forward.
	var twist := 0.0
	## Pelvis yaw (deg); the legs counter it so the feet stay put.
	var hip_yaw := 0.0
	## Forward lean of the spine (deg).
	var lean := 0.0
	## Side bend (deg); + leans toward the character's right.
	var side := 0.0
	## Knee bend (deg at the hip; the knee bends twice as much).
	var crouch := 0.0
	## Fore-aft split of the legs (deg): + puts the left foot forward.
	var stride := 0.0
	## Legs apart (deg each).
	var width := 0.0
	## Hip translation (cm, character frame).
	var shift := Vector3.ZERO
	## Neck/head pitch (deg); + tucks the chin.
	var neck := 0.0
	var head := 0.0
	## Shoulder girdle per side (deg): protraction (reach forward) and elevation.
	var pro_l := 0.0
	var pro_r := 0.0
	var up_l := 0.0
	var up_r := 0.0
	## Strain trembling 0..1.
	var tremble := 0.0

	func copy() -> Body:
		var b := Body.new()
		b.twist = twist; b.hip_yaw = hip_yaw; b.lean = lean; b.side = side
		b.crouch = crouch; b.stride = stride; b.width = width; b.shift = shift
		b.neck = neck; b.head = head; b.pro_l = pro_l; b.pro_r = pro_r
		b.up_l = up_l; b.up_r = up_r; b.tremble = tremble
		return b

	func lerp_to(o: Body, t: float) -> Body:
		var b := Body.new()
		b.twist = lerpf(twist, o.twist, t); b.hip_yaw = lerpf(hip_yaw, o.hip_yaw, t)
		b.lean = lerpf(lean, o.lean, t); b.side = lerpf(side, o.side, t)
		b.crouch = lerpf(crouch, o.crouch, t); b.stride = lerpf(stride, o.stride, t)
		b.width = lerpf(width, o.width, t); b.shift = shift.lerp(o.shift, t)
		b.neck = lerpf(neck, o.neck, t); b.head = lerpf(head, o.head, t)
		b.pro_l = lerpf(pro_l, o.pro_l, t); b.pro_r = lerpf(pro_r, o.pro_r, t)
		b.up_l = lerpf(up_l, o.up_l, t); b.up_r = lerpf(up_r, o.up_r, t)
		b.tremble = lerpf(tremble, o.tremble, t)
		return b

	## This body plus a delta built from a dictionary of field -> value.
	func plus(delta: Dictionary) -> Body:
		var b := copy()
		for key: String in delta:
			b.set(key, b.get(key) + delta[key])
		return b

	static func make(values: Dictionary) -> Body:
		return Body.new().plus(values)


## A kicking leg's goal, set as a whole-leg rotation in the character's frame
## (ProceduralPose._solve_leg), mirrored per side like Arm. Applied to the
## straight rest leg in this order: `roll` (internal rotation of the thigh, +
## turns the knee inward: a roundhouse's knee points across), `abduct` (+ lifts
## the leg out sideways), `flex` (+ raises the thigh forward), then `yaw`
## swings the whole leg round the vertical (+ toward its own outside). `knee`
## folds the shin back (deg), `foot` points the toes (+) or pulls them up to
## show the heel (-).
class Leg:
	var flex := 0.0
	var abduct := 0.0
	var roll := 0.0
	var knee := 0.0
	var foot := 0.0
	var yaw := 0.0
	var weight := 0.0

	func _init(flex_ := 0.0, abduct_ := 0.0, roll_ := 0.0, knee_ := 0.0, foot_ := 0.0, yaw_ := 0.0) -> void:
		flex = flex_
		abduct = abduct_
		roll = roll_
		knee = knee_
		foot = foot_
		yaw = yaw_
		weight = 1.0

	func lerp_to(o: Leg, t: float) -> Leg:
		var l := Leg.new(lerpf(flex, o.flex, t), lerpf(abduct, o.abduct, t), lerpf(roll, o.roll, t),
			lerpf(knee, o.knee, t), lerpf(foot, o.foot, t), lerpf(yaw, o.yaw, t))
		l.weight = lerpf(weight, o.weight, t)
		return l


## Result of one evaluation: the body and both arm goals (index 0 = left).
class Frame:
	var body := Body.new()
	var arms: Array[Arm] = [Arm.new(), Arm.new()]

	func _init() -> void:
		arms[0].weight = 0.0
		arms[1].weight = 0.0


# --- Stances -----------------------------------------------------------------

## Loose fighting stance between strikes: bladed slightly, lead (left) hand
## forward, rear hand by the chin, chin down, knees soft.
static var FIGHT_BODY := Body.make({"twist": -10.0, "crouch": 9.0, "lean": 4.0, "stride": 7.0,
	"neck": 7.0, "up_l": 4.0, "up_r": 4.0, "pro_l": 3.0, "pro_r": 3.0})
static var FIGHT_LEAD := Arm.new(Vector3(-8, 6, 30), Vector3(0.5, -1, -0.2), 30.0, 1.0)
static var FIGHT_REAR := Arm.new(Vector3(-7, 8, 19), Vector3(0.5, -1, -0.3), 20.0, 1.0)

## Full guard (held): forearms up in front of face and chest, elbows tucked
## over the ribs, chin buried, shoulders rolled up and forward, knees bent.
static var GUARD_BODY := Body.make({"twist": -6.0, "crouch": 13.0, "lean": 8.0, "stride": 6.0,
	"neck": 14.0, "head": 4.0, "up_l": 9.0, "up_r": 9.0, "pro_l": 8.0, "pro_r": 8.0})
static var GUARD_LEAD := Arm.new(Vector3(-11, 13, 21), Vector3(0.2, -1, 0.4), 0.0, 1.0)
static var GUARD_REAR := Arm.new(Vector3(-10, 12, 17), Vector3(0.2, -1, 0.4), 0.0, 1.0)

## Ko coil at full charge: right fist chambered at the hip, torso wound away,
## weight sunk over the rear leg, open lead hand aimed at the target.
static var KO_COIL_BODY := Body.make({"twist": -40.0, "hip_yaw": -10.0, "crouch": 22.0, "lean": 5.0,
	"side": 3.0, "stride": 12.0, "neck": 4.0, "shift": Vector3(0, 0, -3), "pro_r": -10.0,
	"up_r": -2.0, "pro_l": 6.0, "up_l": 4.0})
static var KO_COIL_START := Body.make({"twist": -24.0, "hip_yaw": -6.0, "crouch": 15.0, "lean": 4.0,
	"stride": 10.0, "neck": 4.0, "pro_r": -6.0, "pro_l": 4.0})
static var KO_CHAMBER := Arm.new(Vector3(3, -40, -11), Vector3(0.3, -0.25, -1), -75.0, 1.0)
static var KO_AIM := Arm.new(Vector3(-6, -2, 44), Vector3(0.7, -1, 0), 70.0, -0.2, 20.0)

## En: centred and calm, feet a little wider, chest open, arms lowered and
## opening outward with the palms turning out as the sphere grows.
static var EN_BODY := Body.make({"crouch": 7.0, "width": 6.0, "lean": -2.0, "neck": -1.0,
	"up_l": -3.0, "up_r": -3.0})
static var EN_CLOSED := Arm.new(Vector3(14, -46, 6), Vector3(0.3, 0.0, -1), -20.0, -0.1, 5.0)
static var EN_OPEN := Arm.new(Vector3(30, -32, 16), Vector3(0.4, 0.1, -1), -80.0, -0.35, 30.0)

## Gyo: a subtle lift of the chin and stillness, as if focusing on something far.
static var GYO_BODY := Body.make({"neck": -6.0, "head": -4.0, "lean": -1.0})

## The rear leg as the fighting stance leaves it (soft knee, foot flat): every
## kick starts from and returns to this, so the leg never snaps.
static var STANCE_LEG := Leg.new(2.0, 2.0, 0.0, 18.0, -16.0, 0.0)

## Reeling (guard broken, parried): the arms knocked open and low, chest
## open, head back, weight thrown onto the heels. Read at a glance as "open".
static var REEL_BODY := Body.make({"twist": 4.0, "lean": -11.0, "crouch": 6.0, "neck": -10.0, "head": -6.0,
	"shift": Vector3(0, -1, -4), "up_l": 6.0, "up_r": 6.0, "pro_l": -10.0, "pro_r": -10.0})
static var REEL_LEAD := Arm.new(Vector3(22, -26, 8), Vector3(0.6, -0.3, -1), -40.0, 0.3, 10.0)
static var REEL_REAR := Arm.new(Vector3(24, -30, 2), Vector3(0.6, -0.3, -1), -50.0, 0.3, 10.0)


## Builds the stance frame from smoothed layer weights.
static func stance(fight: float, guard: float, ko: float, ko_charge: float, en: float,
		en_open: float, gyo: float) -> Frame:
	var f := Frame.new()
	var en_arm := EN_CLOSED.lerp_to(EN_OPEN, en_open)
	f.body = f.body.lerp_to(GYO_BODY, gyo)
	f.body = f.body.lerp_to(EN_BODY, en)
	f.arms[0] = f.arms[0].layer(en_arm, en)
	f.arms[1] = f.arms[1].layer(en_arm, en)
	f.body = f.body.lerp_to(FIGHT_BODY, fight)
	f.arms[0] = f.arms[0].layer(FIGHT_LEAD, fight)
	f.arms[1] = f.arms[1].layer(FIGHT_REAR, fight)
	f.body = f.body.lerp_to(GUARD_BODY, guard)
	f.arms[0] = f.arms[0].layer(GUARD_LEAD, guard)
	f.arms[1] = f.arms[1].layer(GUARD_REAR, guard)
	var coil := ko_coil_body(ko_charge)
	f.body = f.body.lerp_to(coil, ko)
	f.arms[0] = f.arms[0].layer(KO_AIM, ko)
	f.arms[1] = f.arms[1].layer(KO_CHAMBER, ko)
	return f


static func ko_coil_body(charge: float) -> Body:
	var b := KO_COIL_START.lerp_to(KO_COIL_BODY, clampf(charge, 0.0, 1.0))
	b.tremble = clampf(charge, 0.0, 1.0)
	return b


# --- Strikes -----------------------------------------------------------------

## Per strike kind: the arm at windup and at full extension (striking side),
## the off arm, and the body at windup and extension. `aim` (cm) raises or
## lowers the extended fist (head vs body shots).
static func strike(move: StrikeMove, t: float, aim: float, ko_charge: float) -> Dictionary:
	var start_body: Body
	var wind_body: Body
	var ext_body: Body
	var start_arm: Arm
	var wind_arm: Arm
	var ext_arm: Arm
	var off_start: Arm
	var off_ext: Arm
	# Kicks: the kicking leg at windup (the chamber), at full extension, and
	# the chamber it folds back through on the way down (null = straight down).
	var leg_wind: Leg = null
	var leg_ext: Leg = null
	var leg_back: Leg = null
	# Head (1) or body (0) for kicks that follow the aim.
	var high := clampf(inverse_lerp(-24.0, 6.0, aim), 0.0, 1.0)
	match move.kind:
		StrikeMove.Kind.JAB:
			start_body = FIGHT_BODY
			wind_body = FIGHT_BODY.plus({"twist": 5.0, "crouch": 3.0, "lean": -1.0, "shift": Vector3(0, 0, -1.5)})
			ext_body = FIGHT_BODY.plus({"twist": -14.0, "lean": 4.0, "side": -2.0, "shift": Vector3(0.5, 0, 3),
				"pro_l": 14.0, "up_l": 6.0, "neck": 2.0})
			start_arm = FIGHT_LEAD
			wind_arm = Arm.new(FIGHT_LEAD.offset + Vector3(1, -2, -4), FIGHT_LEAD.pole, 20.0, 1.0)
			ext_arm = Arm.new(Vector3(-11, aim, 54), Vector3(0.55, -1, -0.1), 80.0, 1.0)
			off_start = FIGHT_REAR
			off_ext = Arm.new(Vector3(-8, 9, 17), FIGHT_REAR.pole, 20.0, 1.0)
		StrikeMove.Kind.CROSS:
			start_body = FIGHT_BODY
			wind_body = FIGHT_BODY.plus({"twist": -9.0, "crouch": 4.0, "shift": Vector3(0, -0.5, -2), "pro_r": -4.0})
			ext_body = FIGHT_BODY.plus({"twist": 38.0, "hip_yaw": 14.0, "lean": 7.0, "side": -4.0, "crouch": 2.0,
				"shift": Vector3(2, 0, 5), "pro_r": 16.0, "up_r": 6.0, "neck": 2.0})
			start_arm = FIGHT_REAR
			wind_arm = Arm.new(FIGHT_REAR.offset + Vector3(2, -3, -5), FIGHT_REAR.pole, 15.0, 1.0)
			ext_arm = Arm.new(Vector3(-14, aim, 54), Vector3(0.5, -1, -0.1), 85.0, 1.0)
			off_start = FIGHT_LEAD
			off_ext = Arm.new(Vector3(-9, 10, 18), Vector3(0.4, -1, 0.1), 15.0, 1.0)
		StrikeMove.Kind.HOOK:
			# Lead hook: the left shoulder loads back a touch, then the hips and
			# torso turn over and the bent arm arcs in level, elbow out.
			start_body = FIGHT_BODY
			wind_body = FIGHT_BODY.plus({"twist": 7.0, "crouch": 4.0, "side": 3.0, "shift": Vector3(-0.5, -0.5, -1)})
			ext_body = FIGHT_BODY.plus({"twist": -34.0, "hip_yaw": -12.0, "lean": 5.0, "side": 3.0, "crouch": 3.0,
				"shift": Vector3(-1.5, 0, 3), "pro_l": 14.0, "up_l": 7.0, "neck": 2.0})
			start_arm = FIGHT_LEAD
			wind_arm = Arm.new(FIGHT_LEAD.offset + Vector3(6, -1, -7), Vector3(1, -0.4, -0.4), 10.0, 1.0)
			ext_arm = Arm.new(Vector3(-24, aim + 1.0, 36), Vector3(1, 0.15, -0.25), 15.0, 1.0)
			off_start = FIGHT_REAR
			off_ext = Arm.new(Vector3(-9, 10, 17), FIGHT_REAR.pole, 20.0, 1.0)
		StrikeMove.Kind.HEAVY:
			# Power straight: a long load over the rear leg (rear shoulder drawn
			# back, knees sunk), then everything turns over behind the fist.
			start_body = FIGHT_BODY
			wind_body = FIGHT_BODY.plus({"twist": -24.0, "hip_yaw": -9.0, "crouch": 8.0, "lean": -2.0, "side": 3.0,
				"shift": Vector3(-1, -1, -4), "pro_r": -10.0, "up_r": -2.0, "neck": 3.0})
			ext_body = FIGHT_BODY.plus({"twist": 48.0, "hip_yaw": 18.0, "lean": 12.0, "side": -6.0, "crouch": 6.0,
				"stride": 4.0, "shift": Vector3(3, -1, 9), "pro_r": 22.0, "up_r": 6.0, "neck": 3.0})
			start_arm = FIGHT_REAR
			wind_arm = Arm.new(FIGHT_REAR.offset + Vector3(4, -4, -11), Vector3(0.6, -1, -0.5), 10.0, 1.0)
			ext_arm = Arm.new(Vector3(-13, aim + 1.0, 56), Vector3(0.5, -1, -0.1), 88.0, 1.0)
			off_start = FIGHT_LEAD
			off_ext = Arm.new(Vector3(-10, 11, 15), Vector3(0.4, -1, 0.1), 15.0, 1.0)
		StrikeMove.Kind.UPPERCUT:
			# Rear uppercut: dip and drop the right shoulder, then drive up off the
			# legs, the fist rising close in front, palm turned in.
			start_body = FIGHT_BODY
			wind_body = FIGHT_BODY.plus({"twist": -14.0, "hip_yaw": -5.0, "crouch": 10.0, "lean": 5.0, "side": 5.0,
				"shift": Vector3(0, -2, -1), "pro_r": -4.0, "up_r": -5.0})
			ext_body = FIGHT_BODY.plus({"twist": 30.0, "hip_yaw": 12.0, "lean": -3.0, "side": -4.0, "crouch": -5.0,
				"shift": Vector3(1, 2, 4), "pro_r": 12.0, "up_r": 9.0, "neck": -2.0})
			start_arm = FIGHT_REAR
			wind_arm = Arm.new(Vector3(-3, -27, 13), Vector3(0.3, -1, -0.2), -70.0, 1.0)
			ext_arm = Arm.new(Vector3(-15, aim + 7.0, 35), Vector3(0.25, -1, 0.5), -80.0, 1.0)
			off_start = FIGHT_LEAD
			off_ext = Arm.new(Vector3(-9, 11, 17), Vector3(0.4, -1, 0.1), 15.0, 1.0)
		StrikeMove.Kind.LOW_KICK:
			# Rear-leg low kick: a short load, the hip turns over and the shin
			# whips in low across the lead thigh; the lead leg stays planted.
			start_body = FIGHT_BODY
			wind_body = FIGHT_BODY.plus({"twist": -8.0, "hip_yaw": -6.0, "crouch": 3.0, "shift": Vector3(1, -0.5, -1)})
			ext_body = FIGHT_BODY.plus({"twist": 26.0, "hip_yaw": 38.0, "lean": 3.0, "side": -8.0, "crouch": 4.0,
				"shift": Vector3(4, -1, 3), "pro_l": 6.0, "neck": 2.0})
			start_arm = FIGHT_REAR
			wind_arm = Arm.new(Vector3(-5, 4, 16), FIGHT_REAR.pole, 20.0, 1.0)
			ext_arm = Arm.new(Vector3(6, -30, 4), Vector3(0.4, -0.2, -1), -10.0, 1.0)
			off_start = FIGHT_LEAD
			off_ext = Arm.new(Vector3(-11, 11, 21), Vector3(0.3, -1, 0.3), 10.0, 1.0)
			leg_wind = Leg.new(34.0, 16.0, 35.0, 72.0, 20.0, 12.0)
			leg_ext = Leg.new(40.0, 22.0, 70.0, 8.0, 30.0, -14.0)
			leg_back = Leg.new(30.0, 12.0, 40.0, 70.0, 10.0, 0.0)
		StrikeMove.Kind.ROUNDHOUSE:
			# Roundhouse: knee lifted out to the side (chamber), the standing foot
			# pivots, the hip turns right over and the shin swings in level at the
			# body or (aim high) the head, the torso leaning away to balance it.
			start_body = FIGHT_BODY
			wind_body = FIGHT_BODY.plus({"twist": -12.0, "hip_yaw": 10.0, "lean": -2.0, "side": -4.0, "crouch": 4.0,
				"shift": Vector3(2, -1, -2)})
			ext_body = FIGHT_BODY.plus({"twist": 34.0, "hip_yaw": 66.0, "lean": -6.0 - 6.0 * high, "side": -14.0 - 6.0 * high,
				"crouch": 3.0, "shift": Vector3(5, 0.5, 2), "neck": 4.0, "pro_l": 6.0})
			start_arm = FIGHT_REAR
			wind_arm = Arm.new(Vector3(-4, 2, 14), FIGHT_REAR.pole, 10.0, 1.0)
			ext_arm = Arm.new(Vector3(8, -42, -8), Vector3(0.3, -0.1, -1), -20.0, 1.0)
			off_start = FIGHT_LEAD
			off_ext = Arm.new(Vector3(-12, 13, 20), Vector3(0.2, -1, 0.4), 0.0, 1.0)
			leg_wind = Leg.new(72.0 + 10.0 * high, 34.0, 75.0, 118.0, 25.0, 26.0)
			leg_ext = Leg.new(86.0 + 26.0 * high, 24.0 + 6.0 * high, 90.0, 6.0, 38.0, -14.0)
			leg_back = Leg.new(68.0, 30.0, 70.0, 112.0, 20.0, 18.0)
		StrikeMove.Kind.AXE_KICK:
			# Axe kick: the straight leg rises high from outside in (a slow,
			# readable crescent while the body leans back), then the heel chops
			# down as the body drives forward over it.
			start_body = FIGHT_BODY
			wind_body = FIGHT_BODY.plus({"twist": -6.0, "hip_yaw": 8.0, "lean": -12.0, "side": -6.0, "crouch": 1.0,
				"shift": Vector3(3, 1, -3), "neck": 6.0})
			ext_body = FIGHT_BODY.plus({"twist": 12.0, "hip_yaw": 14.0, "lean": 15.0, "side": -3.0, "crouch": 12.0,
				"shift": Vector3(2, -3, 6), "neck": 2.0, "pro_l": 4.0, "pro_r": 6.0})
			start_arm = FIGHT_REAR
			wind_arm = Arm.new(Vector3(14, -10, 10), Vector3(0.6, -0.4, -1), -30.0, 1.0)
			ext_arm = Arm.new(Vector3(8, -36, 6), Vector3(0.4, -0.2, -1), -20.0, 1.0)
			off_start = FIGHT_LEAD
			off_ext = Arm.new(Vector3(-11, 12, 20), Vector3(0.3, -1, 0.3), 10.0, 1.0)
			leg_wind = Leg.new(138.0, 26.0, 10.0, 6.0, -18.0, 16.0)
			leg_ext = Leg.new(24.0, 6.0, 4.0, 6.0, -12.0, -2.0)
		StrikeMove.Kind.DASH:
			# Dash-in strike: out of the step, the body already low and moving,
			# the rear fist drives on with the hips and the whole weight behind.
			start_body = FIGHT_BODY.plus({"lean": 6.0, "crouch": 6.0})
			wind_body = FIGHT_BODY.plus({"twist": -16.0, "hip_yaw": -6.0, "crouch": 10.0, "lean": 8.0,
				"shift": Vector3(0, -2, -1), "pro_r": -6.0})
			ext_body = FIGHT_BODY.plus({"twist": 44.0, "hip_yaw": 16.0, "lean": 16.0, "side": -5.0, "crouch": 10.0,
				"stride": 10.0, "shift": Vector3(2, -3, 10), "pro_r": 22.0, "up_r": 6.0, "neck": 4.0})
			start_arm = FIGHT_REAR
			wind_arm = Arm.new(FIGHT_REAR.offset + Vector3(3, -3, -8), Vector3(0.6, -1, -0.5), 10.0, 1.0)
			ext_arm = Arm.new(Vector3(-13, aim + 1.0, 56), Vector3(0.5, -1, -0.1), 88.0, 1.0)
			off_start = FIGHT_LEAD
			off_ext = Arm.new(Vector3(-10, 11, 15), Vector3(0.4, -1, 0.1), 15.0, 1.0)
		StrikeMove.Kind.AIR:
			# Flying front kick: the knee tucks up, then the leg drives out heel
			# first while the body leans back over it; hands stay up.
			start_body = FIGHT_BODY
			wind_body = FIGHT_BODY.plus({"lean": 4.0, "crouch": 2.0, "shift": Vector3(0, 0, -1)})
			ext_body = FIGHT_BODY.plus({"twist": 14.0, "hip_yaw": 12.0, "lean": -12.0, "side": -4.0,
				"shift": Vector3(1, 0, -2), "neck": 8.0})
			start_arm = FIGHT_REAR
			wind_arm = Arm.new(Vector3(-6, 6, 18), FIGHT_REAR.pole, 20.0, 1.0)
			ext_arm = Arm.new(Vector3(8, -24, -6), Vector3(0.3, -0.3, -1), -10.0, 1.0)
			off_start = FIGHT_LEAD
			off_ext = Arm.new(Vector3(-10, 12, 22), Vector3(0.3, -1, 0.3), 10.0, 1.0)
			leg_wind = Leg.new(84.0, 8.0, 0.0, 118.0, 10.0, 4.0)
			leg_ext = Leg.new(86.0, 8.0, 10.0, 4.0, -16.0, 0.0)
			leg_back = Leg.new(70.0, 6.0, 0.0, 100.0, 0.0, 0.0)
		StrikeMove.Kind.STOMP:
			# Stomp from a jump: the leg lifts with the arms, then the body drops
			# heel first, arms driving down with it.
			start_body = FIGHT_BODY
			wind_body = FIGHT_BODY.plus({"lean": -8.0, "crouch": -2.0, "neck": 8.0, "up_l": 6.0, "up_r": 6.0})
			ext_body = FIGHT_BODY.plus({"lean": 12.0, "crouch": 8.0, "twist": 8.0, "hip_yaw": 6.0, "neck": -2.0,
				"shift": Vector3(0, -2, 2)})
			start_arm = FIGHT_REAR
			wind_arm = Arm.new(Vector3(16, 12, 8), Vector3(0.6, -0.5, -1), -40.0, 1.0)
			ext_arm = Arm.new(Vector3(10, -36, 10), Vector3(0.4, -0.3, -1), -20.0, 1.0)
			off_start = FIGHT_LEAD
			off_ext = Arm.new(Vector3(4, -26, 18), Vector3(0.4, -0.5, -1), 0.0, 1.0)
			leg_wind = Leg.new(104.0, 14.0, 0.0, 42.0, -10.0, 8.0)
			leg_ext = Leg.new(8.0, 4.0, 0.0, 6.0, -14.0, 0.0)
		StrikeMove.Kind.GRAB:
			# Grab: a dip, then both open hands shoot out for the collar; they
			# close as the hold begins.
			var reach_y := clampf(aim, -20.0, 4.0) - 6.0
			start_body = FIGHT_BODY
			wind_body = FIGHT_BODY.plus({"crouch": 8.0, "lean": 3.0, "twist": -4.0, "shift": Vector3(0, -1, -2)})
			ext_body = FIGHT_BODY.plus({"twist": 6.0, "lean": 12.0, "crouch": 10.0, "stride": 6.0,
				"shift": Vector3(0, -2, 8), "pro_l": 12.0, "pro_r": 12.0, "neck": 4.0})
			start_arm = FIGHT_REAR
			wind_arm = Arm.new(Vector3(-4, -6, 18), Vector3(0.6, -1, -0.3), 30.0, -0.3, 15.0)
			ext_arm = Arm.new(Vector3(-13, reach_y, 47), Vector3(0.8, -0.6, 0), 50.0, -0.45, 25.0)
			off_start = FIGHT_LEAD
			off_ext = Arm.new(Vector3(-13, reach_y, 47), Vector3(0.8, -0.6, 0), 50.0, -0.45, 25.0)
		StrikeMove.Kind.THROW:
			# Throw: sink under the hold and lift (hands pulled up to the
			# chest), then turn and hurl forward and down, releasing.
			start_body = FIGHT_BODY.plus({"lean": 12.0, "crouch": 10.0, "shift": Vector3(0, -2, 8)})
			wind_body = FIGHT_BODY.plus({"lean": -10.0, "crouch": 2.0, "twist": -10.0, "hip_yaw": -6.0,
				"shift": Vector3(0, 1, -2), "neck": 6.0, "up_l": 8.0, "up_r": 8.0})
			ext_body = FIGHT_BODY.plus({"twist": 26.0, "hip_yaw": 14.0, "lean": 18.0, "crouch": 12.0, "stride": 8.0,
				"shift": Vector3(1, -3, 9), "pro_l": 12.0, "pro_r": 14.0})
			start_arm = Arm.new(Vector3(-13, -8, 44), Vector3(0.8, -0.6, 0), 50.0, 1.0, 25.0)
			wind_arm = Arm.new(Vector3(-12, 16, 24), Vector3(0.7, -0.6, -0.4), 20.0, 1.0)
			ext_arm = Arm.new(Vector3(-12, -18, 46), Vector3(0.6, -1, 0), 60.0, -0.3, 10.0)
			off_start = start_arm
			off_ext = ext_arm
		_:
			start_body = ko_coil_body(ko_charge)
			wind_body = start_body.plus({"twist": -6.0, "crouch": 4.0, "shift": Vector3(0, -1, -1.5)})
			ext_body = FIGHT_BODY.plus({"twist": 44.0, "hip_yaw": 16.0, "lean": 11.0, "side": -5.0, "crouch": 8.0,
				"stride": 6.0, "shift": Vector3(2, -2, 7), "pro_r": 20.0, "up_r": 6.0, "neck": 3.0})
			ext_body.tremble = 0.0
			start_arm = KO_CHAMBER
			wind_arm = Arm.new(KO_CHAMBER.offset + Vector3(1, -2, -4), KO_CHAMBER.pole, -80.0, 1.0)
			ext_arm = Arm.new(Vector3(-11, aim + 2.0, 55), Vector3(0.45, -1, -0.15), 90.0, 1.0)
			off_start = KO_AIM
			off_ext = Arm.new(Vector3(-10, -8, 12), Vector3(0.5, -0.6, -1), -30.0, 1.0)

	# Timeline -> keyframe blend factors.
	var w := move.windup
	var x := move.extend
	var a := _smooth(clampf(t / w, 0.0, 1.0))
	var u := clampf((t - w) / x, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - u, 3.0) # snap out, sharp stop
	# The body leads: hips and shoulders start turning before the arm fires.
	var ub := clampf((t - w * 0.7) / (x * 0.9 + w * 0.3), 0.0, 1.0)
	var eb := _smooth(ub)
	var r := _smooth(clampf((t - move.recover_start) / move.recover, 0.0, 1.0))
	var follow := sin(clampf((t - w - x) / move.hold, 0.0, 1.0) * PI) if t > w + x else 0.0

	var body: Body
	var arm: Arm
	var off: Arm
	var leg: Leg = null
	if leg_ext != null:
		if t < move.recover_start:
			leg = STANCE_LEG.lerp_to(leg_wind, a).lerp_to(leg_ext, e)
			# Follow-through: the leg carries on across a touch (roundhouse) or
			# down (axe) before it is pulled back.
			leg.yaw -= 8.0 * follow
			leg.flex -= (6.0 if move.kind == StrikeMove.Kind.AXE_KICK else 0.0) * follow
		elif leg_back != null:
			# Re-chamber (the knee folds back first), then set the foot down.
			var back := _smooth(clampf(r / 0.45, 0.0, 1.0))
			var down := _smooth(clampf((r - 0.45) / 0.55, 0.0, 1.0))
			leg = leg_ext.lerp_to(leg_back, back).lerp_to(STANCE_LEG, down)
		else:
			leg = leg_ext.lerp_to(STANCE_LEG, r)
	if t < move.recover_start:
		body = start_body.lerp_to(wind_body, a).lerp_to(ext_body, eb)
		arm = start_arm.lerp_to(wind_arm, a).lerp_to(ext_arm, e)
		off = off_start.lerp_to(off_ext, maxf(a * 0.5, eb))
		if move.limb != StrikeMove.Limb.FOOT:
			arm.offset.z += 2.0 * follow # follow-through: the fist drives on a touch
		if move.kind == StrikeMove.Kind.GRAB and t > w + x * 0.6:
			# The hands close on the collar.
			arm.fist = 1.0
			off.fist = 1.0
	else:
		var end_lead := FIGHT_LEAD if move.side == 0 else FIGHT_REAR
		var end_off := FIGHT_REAR if move.side == 0 else FIGHT_LEAD
		body = ext_body.lerp_to(FIGHT_BODY, r)
		arm = ext_arm.lerp_to(end_lead, r)
		off = off_ext.lerp_to(end_off, r)

	# Blend weight: eases in over the first half of the windup (from whatever
	# the arms were doing) and out at the end of recovery (into the stance).
	var blend := _smooth(clampf(t / (w * 0.5), 0.0, 1.0))
	blend *= 1.0 - _smooth(clampf((t - move.recover_start - move.recover * 0.7) / (move.recover * 0.3), 0.0, 1.0))
	arm.weight = 1.0
	off.weight = 1.0
	if leg:
		leg.weight = 1.0
	return {"body": body, "arm": arm, "off": off, "blend": blend, "extension": e * (1.0 - r), "leg": leg}


static func _smooth(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)
