class_name OpponentFootwork
extends RefCounted
## Where a fighter's feet are: each foot is planted on the ground (world
## space) until it steps, and only one foot steps at a time. The body glides;
## the feet don't. When the body has drifted far enough from where a foot
## belongs (its home in the stance, predicted for when the step would land),
## that foot lifts, swings on a low arc and plants again. The leg IK
## (OpponentLegIK) then bends the legs to reach the planted feet.
##
## Boxing footwork rules: moving forward the lead foot goes first and the rear
## one follows (step-drag); backward the rear foot goes first; sideways the
## foot on the side of the motion leads. A turn of the body far enough pivots
## the feet round. Standing still, a stance that has got untidy is fixed with a
## small adjusting step after a moment.
##
## Pure logic: world positions in metres, yaw as atan2(x, z) (the body faces
## +Z at yaw 0, +X is the character's left). Unit-tested in tests/test_opponent.gd.

signal planted(side: int, position: Vector3, hard: bool)

const LEFT := 0
const RIGHT := 1

class Foot:
	## Where the foot stands (sole on the ground) and the way its toes point.
	var planted := Vector3.ZERO
	var yaw := 0.0
	var swinging := false
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var from_yaw := 0.0
	var to_yaw := 0.0
	var t := 0.0
	var duration := 0.2
	var lift := 0.06
	## Live position and yaw (on the arc while swinging).
	var position := Vector3.ZERO
	var current_yaw := 0.0
	## 0..1 how far the heel is off the ground (toe-off before a step).
	var heel := 0.0
	## Held by something else (a kick): never steps on its own.
	var locked := false
	## Seconds since it last planted.
	var since := 1.0

	## 0..1 through the current swing (1 when planted).
	var progress: float:
		get: return clampf(t / duration, 0.0, 1.0) if swinging else 1.0


## Fighting stance, character frame (x = left, z = forward), metres: lead
## (left) foot forward, rear foot back and a little wider, rear toes turned out.
const FIGHT_HOME := [Vector3(0.11, 0, 0.19), Vector3(-0.15, 0, -0.21)]
const FIGHT_YAW := [-0.12, -0.72]
## Standing naturally: feet under the hips, toes slightly out.
const REST_HOME := [Vector3(0.1, 0, 0.0), Vector3(-0.1, 0, 0.0)]
const REST_YAW := [0.12, -0.12]

var feet: Array[Foot] = [Foot.new(), Foot.new()]
## 0 = feet at rest, 1 = fighting stance (blended).
var stance := 1.0
## A step starts when a foot is this far (m) from its predicted home…
var step_distance := 0.12
## …or turned this far (rad) from its home yaw.
var step_yaw := 0.55
## An untidy stance (this far off, m) is fixed after `tidy_delay` s of standing still.
var tidy_distance := 0.045
var tidy_delay := 0.45
## Longest single step (m): a body moving faster takes several.
var max_step := 0.7
## Scales step speed (a staggered body takes quick, short steps).
var urgency := 1.0
## Extra home offset in the character frame (a wider base, a weight shift).
var home_offset := [Vector3.ZERO, Vector3.ZERO]

var _still := 0.0


## Plants both feet in the stance around `origin`, facing `yaw`.
func reset(origin: Vector3, yaw: float) -> void:
	for side in 2:
		var f := feet[side]
		f.swinging = false
		f.planted = home(side, origin, yaw)
		f.yaw = home_yaw(side, yaw)
		f.position = f.planted
		f.current_yaw = f.yaw
		f.heel = 0.0
		f.t = 0.0
		f.since = 1.0


## Where a foot belongs for a body at `origin` facing `yaw`.
func home(side: int, origin: Vector3, yaw: float) -> Vector3:
	var local: Vector3 = (REST_HOME[side] as Vector3).lerp(FIGHT_HOME[side], stance) + home_offset[side]
	var at := origin + Basis(Vector3.UP, yaw) * local
	at.y = origin.y
	return at


func home_yaw(side: int, yaw: float) -> float:
	return yaw + lerpf(REST_YAW[side], FIGHT_YAW[side], stance)


func is_stepping() -> bool:
	return feet[0].swinging or feet[1].swinging


## Advances swings and starts new steps. `velocity` is the body's planar
## velocity (m/s), used to land each step where the body will be.
func update(delta: float, origin: Vector3, yaw: float, velocity: Vector3) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	for side in 2:
		_advance(side, delta, origin.y)
	_still = _still + delta if speed < 0.15 else 0.0
	if is_stepping():
		# Moving fast, the trailing foot doesn't wait for the other to land: it
		# leaves as the first comes down (a quick shuffle), or the stance would
		# stretch past what the legs can reach.
		for side in 2:
			var other := feet[1 - side]
			if feet[side].swinging or feet[side].locked or not other.swinging or other.progress < 0.6:
				continue
			if _error(side, origin + flat * 0.22 / urgency, yaw) > step_distance * 2.2:
				_start(side, origin, yaw, flat)
		return
	var pick := _choose(origin, yaw, flat)
	if pick >= 0:
		_start(pick, origin, yaw, flat)


## Lifts `side` off the ground for something else to place it (a kick).
func lock(side: int) -> void:
	feet[side].locked = true
	feet[side].swinging = false


## Puts a locked foot back down at `at` (a kick landing) and frees it.
func unlock(side: int, at: Vector3, yaw: float) -> void:
	var f := feet[side]
	f.locked = false
	f.swinging = false
	f.planted = at
	f.yaw = yaw
	f.position = at
	f.current_yaw = yaw
	f.heel = 0.0
	f.since = 0.0
	planted.emit(side, at, true)


## -1 = all weight on the rear foot, +1 all on the lead (left) foot: shifts
## toward the planted foot while the other swings.
func weight_bias() -> float:
	var bias := 0.0
	if feet[RIGHT].swinging or feet[RIGHT].locked:
		bias += sin(feet[RIGHT].progress * PI) if feet[RIGHT].swinging else 1.0
	if feet[LEFT].swinging or feet[LEFT].locked:
		bias -= sin(feet[LEFT].progress * PI) if feet[LEFT].swinging else 1.0
	return clampf(bias, -1.0, 1.0)


## 0..1 hip rise from a step in progress (the body lifts slightly mid-swing).
func bob() -> float:
	var b := 0.0
	for f in feet:
		if f.swinging:
			b = maxf(b, sin(f.progress * PI))
	return b


func _advance(side: int, delta: float, ground: float) -> void:
	var f := feet[side]
	f.since += delta
	if f.locked:
		return
	if not f.swinging:
		f.position = Vector3(f.planted.x, ground, f.planted.z)
		f.planted.y = ground
		f.current_yaw = f.yaw
		f.heel = move_toward(f.heel, 0.0, delta * 6.0)
		return
	f.t += delta
	var u := clampf(f.t / f.duration, 0.0, 1.0)
	# Ease out of the ground and into it; the arc peaks a little early.
	var e := u * u * (3.0 - 2.0 * u)
	f.position = f.from.lerp(f.to, e)
	f.position.y = ground + f.lift * sin(pow(u, 0.85) * PI)
	f.current_yaw = lerp_angle(f.from_yaw, f.to_yaw, e)
	f.heel = clampf(1.0 - u * 2.5, 0.0, 1.0) * 0.6
	if u >= 1.0:
		f.swinging = false
		f.planted = Vector3(f.to.x, ground, f.to.z)
		f.yaw = f.to_yaw
		f.position = f.planted
		f.current_yaw = f.yaw
		f.since = 0.0
		planted.emit(side, f.planted, f.from.distance_to(f.to) > 0.3)


## How far (m, on the ground) a planted foot is from its home.
func _error(side: int, origin: Vector3, yaw: float) -> float:
	var at := home(side, origin, yaw)
	return Vector2(feet[side].planted.x - at.x, feet[side].planted.z - at.z).length()


## Which foot should step now (-1 = none).
func _choose(origin: Vector3, yaw: float, velocity: Vector3) -> int:
	var lookahead := 0.22 / urgency
	var ahead := origin + velocity * lookahead
	var errors := [0.0, 0.0]
	var turns := [0.0, 0.0]
	for side in 2:
		var f := feet[side]
		if f.locked or f.since < 0.05:
			continue
		errors[side] = _error(side, ahead, yaw)
		turns[side] = absf(angle_difference(f.yaw, home_yaw(side, yaw)))
	var want := [false, false]
	for side in 2:
		if feet[side].locked:
			continue
		want[side] = errors[side] > step_distance or turns[side] > step_yaw
		if not want[side] and _still > tidy_delay and errors[side] > tidy_distance:
			want[side] = true
	if not want[0] and not want[1]:
		return -1
	if want[0] != want[1]:
		return 0 if want[0] else 1
	# Both want to go: who leads depends on the direction of travel.
	var speed := velocity.length()
	if speed > 0.2:
		var forward := Vector3(sin(yaw), 0.0, cos(yaw))
		var left := Vector3(cos(yaw), 0.0, -sin(yaw))
		var along := velocity.dot(forward) / speed
		var across := velocity.dot(left) / speed
		if absf(along) >= absf(across):
			return LEFT if along > 0.0 else RIGHT
		return LEFT if across > 0.0 else RIGHT
	return 0 if errors[0] >= errors[1] else 1


func _start(side: int, origin: Vector3, yaw: float, velocity: Vector3) -> void:
	var f := feet[side]
	var speed := velocity.length()
	# Land where the body will be, a little past it when moving (the step leads).
	var duration_guess := clampf(0.2 / urgency, 0.1, 0.3)
	var ahead := origin + velocity * (duration_guess + 0.12)
	var target := home(side, ahead, yaw)
	var travel := target - f.planted
	travel.y = 0.0
	if travel.length() > max_step:
		target = f.planted + travel.normalized() * max_step
	var distance := Vector2(target.x - f.planted.x, target.z - f.planted.z).length()
	f.swinging = true
	f.from = f.planted
	f.to = Vector3(target.x, origin.y, target.z)
	f.from_yaw = f.yaw
	f.to_yaw = home_yaw(side, yaw)
	f.t = 0.0
	# Quicker steps the faster the body travels: the feet keep up.
	f.duration = clampf((0.13 + distance * 0.32) / (urgency * (1.0 + 0.3 * speed)), 0.09, 0.32)
	f.lift = clampf(0.025 + distance * 0.11 + speed * 0.01, 0.02, 0.1)
