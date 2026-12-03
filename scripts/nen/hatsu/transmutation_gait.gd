class_name ClingGait
extends RefCounted
## Where Cling's hands and feet are on the surface: a crawling gait with planted limbs.
##
## Each limb has a home on the surface relative to the body (hands above the
## shoulders, feet below the hips, a little out to the side). A planted limb
## stays exactly where it stuck while the body moves on; once it trails too far
## behind its home, it peels off and swings to a new spot ahead, lifted off the
## surface on an arc. Limbs move in diagonal pairs (left hand with right foot),
## like a gecko or a climbing child, and only one pair swings at a time, so the
## body is always held by the other two. Standing still, the limbs settle into a
## staggered rest grip one pair at a time.
##
## Purely visual: it runs in the pose overlay (render frames) and only reads the
## surface frame the technique found in physics.

signal lifted(limb: int, anchor: Vector3)
signal planted(limb: int, anchor: Vector3)

enum { LEFT_HAND, RIGHT_HAND, LEFT_FOOT, RIGHT_FOOT }
const LIMBS := 4
const PAIRS := [[LEFT_HAND, RIGHT_FOOT], [RIGHT_HAND, LEFT_FOOT]]
## Home on the surface: metres along the surface's up from the root joint
## (shoulder / hip), out to the side, and a resting stagger so the grip looks held.
const HOME_UP := [0.34, 0.34, -0.52, -0.52]
const HOME_SIDE := [0.13, 0.13, 0.17, 0.17]
const REST_STAGGER := [0.07, -0.07, -0.05, 0.06]
## How far a planted limb may trail its home before it steps (moving / settling).
const STEP_TRIGGER := 0.13
const SETTLE_TRIGGER := 0.045
## How far ahead of its home a stepping limb lands, in seconds of body motion.
const LEAD_TIME := 0.24
## Swing time (s) when crawling slowly and at full speed (m/s given).
const SWING_SLOW := 0.3
const SWING_FAST := 0.17
const FAST_SPEED := 2.2
## Arc height (m) of a swing off the surface, hands and feet.
const LIFT := [0.11, 0.11, 0.08, 0.08]
## A limb further than this from its home is out of reach: it lets go at once.
const MAX_STRETCH := 0.75

## Surface frame, set by the technique every frame: normal (out of the
## surface), surface up, the character's right, and a point on the surface.
var normal := Vector3.BACK
var up := Vector3.UP
var right := Vector3.RIGHT
var plane_point := Vector3.ZERO
## Body velocity along the surface (m/s).
var velocity := Vector3.ZERO

## Contact points (world) where each limb is stuck or heading.
var anchor: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
## Swing progress: < 0 planted (or waiting to start), 0..1 in the air.
var swing: Array[float] = [-1.0, -1.0, -1.0, -1.0]
var _from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _to: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _delay: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _swing_time: Array[float] = [0.2, 0.2, 0.2, 0.2]
var _last_pair := 1
## Distance crawled, for the sway of the hips.
var travelled := 0.0
var started := false


## Catches the surface: every limb swings from where it is now (`from`, world)
## onto its home, staggered so it reads as hand, hand, foot, foot.
func catch(from: Array[Vector3], homes: Array[Vector3]) -> void:
	started = true
	for i in LIMBS:
		_from[i] = from[i]
		anchor[i] = from[i]
		_to[i] = _on_plane(homes[i])
		swing[i] = 0.0001 # Not 0: catching leaves no strand behind.
		_delay[i] = [0.0, 0.05, 0.08, 0.12][i]
		_swing_time[i] = 0.16


## Advances the gait. `homes` are this frame's home points (world, unprojected).
func step(delta: float, homes: Array[Vector3]) -> void:
	var speed := velocity.length()
	travelled += speed * delta
	for i in LIMBS:
		anchor[i] = _on_plane(anchor[i])
		_to[i] = _on_plane(_to[i])

	# Swings in progress.
	var swinging := false
	for i in LIMBS:
		if swing[i] < 0.0:
			continue
		if _delay[i] > 0.0:
			_delay[i] -= delta
			swinging = true
			continue
		if swing[i] == 0.0:
			lifted.emit(i, anchor[i])
		# The landing spot keeps up with the body while in the air.
		_to[i] = _on_plane(_target(i, homes[i], speed))
		swing[i] += delta / _swing_time[i]
		if swing[i] >= 1.0:
			swing[i] = -1.0
			anchor[i] = _to[i]
			planted.emit(i, anchor[i])
		else:
			swinging = true

	# A limb dragged out of reach lets go at once.
	for i in LIMBS:
		if swing[i] < 0.0 and anchor[i].distance_to(_on_plane(homes[i])) > MAX_STRETCH:
			_start(i, homes[i], speed)
			swinging = true
	if swinging:
		return

	# Next pair: the one trailing furthest, alternating when both need it.
	var moving := speed > 0.05
	var trigger := STEP_TRIGGER if moving else SETTLE_TRIGGER
	var errors := [0.0, 0.0]
	for p in 2:
		for i: int in PAIRS[p]:
			errors[p] = maxf(errors[p], anchor[i].distance_to(_on_plane(_target(i, homes[i], speed))))
	var pick := -1
	if errors[0] > trigger and errors[1] > trigger:
		pick = 1 - _last_pair
	elif errors[0] > trigger:
		pick = 0
	elif errors[1] > trigger:
		pick = 1
	if pick < 0:
		return
	_last_pair = pick
	for i: int in PAIRS[pick]:
		# Settling moves only the limbs that need it; crawling moves the pair.
		if moving or anchor[i].distance_to(_on_plane(_target(i, homes[i], speed))) > SETTLE_TRIGGER * 0.5:
			_start(i, homes[i], speed)


## Where limb `i` is right now (world): its anchor, or on its arc.
func position(i: int) -> Vector3:
	if swing[i] < 0.0 or _delay[i] > 0.0:
		return anchor[i] if swing[i] < 0.0 else _from[i]
	var t := swing[i]
	var eased := t * t * (3.0 - 2.0 * t)
	return _from[i].lerp(_to[i], eased) + normal * LIFT[i] * sin(PI * t)


## 0 when planted, rising to 1 at the top of a swing.
func lift_amount(i: int) -> float:
	if swing[i] < 0.0 or _delay[i] > 0.0:
		return 0.0
	return sin(PI * swing[i])


func is_planted(i: int) -> bool:
	return swing[i] < 0.0


## Home point of limb `i` given its root joint (world) and whether it's a hand.
func home(i: int, root: Vector3) -> Vector3:
	var side := -right if i == LEFT_HAND or i == LEFT_FOOT else right
	return root + up * (HOME_UP[i] + REST_STAGGER[i]) + side * HOME_SIDE[i]


func _start(i: int, home_point: Vector3, speed: float) -> void:
	_from[i] = anchor[i]
	_to[i] = _on_plane(_target(i, home_point, speed))
	swing[i] = 0.0
	_delay[i] = 0.0
	_swing_time[i] = lerpf(SWING_SLOW, SWING_FAST, clampf(speed / FAST_SPEED, 0.0, 1.0))


func _target(_i: int, home_point: Vector3, _speed: float) -> Vector3:
	return home_point + velocity * LEAD_TIME


func _on_plane(p: Vector3) -> Vector3:
	return p - normal * (p - plane_point).dot(normal)
