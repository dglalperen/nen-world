class_name EmissionHands
extends RefCounted
## The hands of an Emission user gathering a ball of aura and thrusting it
## away, shared by the classic Aura Shot (emission.gd) and the shot, seeker
## and mine carriers: the aim, the point between the palms, and the FK pose
## overlay (palms cupped before the chest while gathering, a two-palm thrust
## on release; its weights smoothed here).
##
## The owner sets `gathering`, `charge` and `thrust_u` (0..1 through the
## thrust, < 0 when not thrusting) every tick, and switches the overlay.

## Metres the aim ray looks for a target point.
const AIM_RANGE := 90.0
## Pose blend rates (1/s).
const GATHER_IN := 9.0
const GATHER_OUT := 14.0
## Ball offset (m) forward of the knuckles' midpoint, as a share of its radius
## (the knuckles sit a little ahead of the palms' centre).
const PALM_GAP := -0.2

var player: Node3D
var gathering := false
var charge := 0.0
## 0..1 through the thrust, < 0 when not thrusting.
var thrust_u := -1.0
## Smoothed pose weights.
var w_gather := 0.0
var w_thrust := 0.0
var spread := 0.0

var _overlay_on := false
var _overlay := Callable(self, "pose_layer")


func _init(player_: Node3D) -> void:
	player = player_


## True once the pose has eased fully out.
func at_rest() -> bool:
	return w_gather < 0.01 and w_thrust < 0.01


func reset() -> void:
	gathering = false
	charge = 0.0
	thrust_u = -1.0
	w_gather = 0.0
	w_thrust = 0.0


func set_overlay(on: bool) -> void:
	if on == _overlay_on:
		return
	_overlay_on = on
	if on:
		player.animator.pose.add_overlay(_overlay)
	else:
		player.animator.pose.remove_overlay(_overlay)


var overlay_on: bool:
	get: return _overlay_on


## Where the screen centre points, from `from`: the first thing under the
## crosshair within AIM_RANGE, or that far along the view if nothing is there.
func aim_direction(from: Vector3) -> Vector3:
	return aim_from(player, from, AIM_RANGE)


static func aim_from(player_: Node3D, from: Vector3, range_: float) -> Vector3:
	# (Generalised for carriers driven by another Nen user: a remote or AI
	# user's aim override, or the sparring partner's own eyes, not the camera.)
	var own := HatsuCarrier.user_aim(player_, from)
	if own != Vector3.ZERO:
		return own
	var viewport := player_.get_viewport()
	var camera := viewport.get_camera_3d()
	if camera == null:
		return player_.visual.global_basis.z
	var centre := viewport.get_visible_rect().size * 0.5
	var origin := camera.project_ray_origin(centre)
	var normal := camera.project_ray_normal(centre)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + normal * range_)
	query.exclude = [player_.get_rid()]
	var hit := player_.get_world_3d().direct_space_state.intersect_ray(query)
	var target: Vector3 = hit.position if not hit.is_empty() else origin + normal * range_
	var direction := target - from
	# Something right in front of the camera (or behind the hands): use the view.
	if direction.length() < 1.0 or direction.dot(normal) <= 0.0:
		return normal
	return direction.normalized()


## Midpoint between the palms, a little forward, where a ball of `radius` sits.
func palm_point(radius: float) -> Vector3:
	var pose: ProceduralPose = player.animator.pose
	var skeleton := pose.get_skeleton()
	if skeleton == null or not pose.fists_ready:
		return player.global_position + Vector3.UP * 1.2 + player.visual.global_basis.z * 0.35
	var xf := skeleton.get_global_transform_interpolated()
	var mid := xf * ((pose.fists[0] + pose.fists[1]) * 0.5)
	var forward := xf.basis.z.normalized()
	return mid + forward * (PALM_GAP * radius)


## The body turns to where the camera looks (or, for a user with its own
## aim, where that points: an AI or remote user mustn't turn with the local
## camera).
func face_aim() -> void:
	var own := HatsuCarrier.user_aim(player, player.global_position + Vector3.UP * 1.3)
	if own != Vector3.ZERO:
		face_yaw(atan2(own.x, own.z))
		return
	var camera := player.get_viewport().get_camera_3d()
	if camera == null:
		return
	var look := -camera.global_basis.z
	face_yaw(atan2(look.x, look.z))


## The player turns toward `yaw` (its own aim_turn_sharpness); set every tick.
func face_yaw(yaw: float) -> void:
	if not is_nan(yaw):
		player.aim_yaw = yaw


## FK pose: palms cupped before the chest while gathering, a two-palm thrust
## on release. Skeleton space: +X the character's left, +Y up, +Z forward.
func pose_layer(pose: ProceduralPose, delta: float) -> void:
	var g_target := 1.0 if gathering else 0.0
	w_gather = lerpf(w_gather, g_target, 1.0 - exp(-(GATHER_IN if gathering else GATHER_OUT) * delta))
	var thrust := 0.0
	if thrust_u >= 0.0:
		var u := thrust_u
		# Snap out in the first 15%, hold, then ease back.
		thrust = smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.45, 1.0, u))
	w_thrust = lerpf(w_thrust, thrust, 1.0 - exp(-30.0 * delta))
	spread = lerpf(spread, charge, 1.0 - exp(-8.0 * delta))
	var g := w_gather
	var th := w_thrust
	if g < 0.001 and th < 0.001:
		return
	# Gather: settle into the legs, lean over the ball, elbows out, forearms
	# folded up and in so the palms meet before the sternum. They open as the
	# ball grows.
	var inward := lerpf(52.0, 30.0, spread)
	pose.add_rotation("Spine", Vector3.RIGHT, 4.0 * g + 7.0 * th)
	pose.add_rotation("Spine2", Vector3.RIGHT, -2.0 * g)
	pose.add_rotation("Neck", Vector3.RIGHT, 6.0 * g - 4.0 * th)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var prefix := "Left" if side == 0 else "Right"
		pose.add_rotation(prefix + "Shoulder", Vector3.UP, -6.0 * s * (g + th))
		# Upper arm: forward and a little out (gather), straight forward (thrust).
		pose.add_rotation(prefix + "Arm", Vector3.RIGHT, -10.0 * g - 78.0 * th)
		pose.add_rotation(prefix + "Arm", Vector3.BACK, 24.0 * s * g)
		pose.add_rotation(prefix + "Arm", Vector3.UP, -10.0 * s * th)
		# Forearm: folded up and in, palms facing; nearly straight on the thrust.
		pose.add_rotation(prefix + "ForeArm", Vector3.RIGHT, -100.0 * g - 8.0 * th)
		pose.add_rotation(prefix + "ForeArm", Vector3.UP, -inward * s * g)
		pose.add_rotation(prefix + "ForeArm", Vector3.BACK, 55.0 * s * th)
		# Hand: palm turned toward the ball; on the thrust, pronated and bent
		# back so the palm faces the target.
		pose.add_rotation(prefix + "Hand", Vector3.BACK, 35.0 * s * th)
		pose.add_rotation(prefix + "Hand", Vector3.RIGHT, -70.0 * th - 10.0 * g)
	# Legs: a slightly braced stance for both.
	# Bent knees with the hips lowered to match, so the feet stay planted.
	pose.add_crouch(6.0 * g + 9.0 * th)
