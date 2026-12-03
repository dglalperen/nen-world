extends HatsuTechnique
## Transmutation: Cling. The aura on the palms and soles is turned tacky, like
## a gecko's grip, so the body can stick to any steep surface and crawl on it.
##
## - Hold V against a wall, a crate's side or a slope too steep to walk: the
##   limbs slap onto it and the body hangs there with no effort but aura.
##   In the air it catches the first surface in reach; on the ground it grips
##   when you press into the wall (or face it as you press V).
## - Crawl with WASD, camera-relative and laid onto the surface: pushing
##   "into" the wall climbs up, sideways moves sideways. Sprint crawls faster.
## - Reaching the top of a wall hands over to the ledge climb and pulls up.
## - Jump kicks off the surface into a wall-jump you can steer in the air;
##   with V still held you can catch the next wall.
## - Releasing V lets go.
## - It costs a steady trickle of aura (more while crawling). Grip and crawl
##   speed follow power(): below half power the grip is too weak to hold the
##   body's weight and it slowly slides down, faster on steeper faces.
## - A loose body you hang off takes your weight: a light crate tips over.
##
## The look: a procedural climbing gait (ClingGait) placed with two-bone IK
## (LimbIK) as a ProceduralPose overlay, body hugging the surface and head up;
## tacky films where palms and soles touch and sticky strands that stretch and
## snap as they lift (ClingTraces).

enum State { IDLE, SEEKING, CLINGING }

@export_group("Grip")
## How far beyond the body's radius a surface can be and still be caught (m).
@export var reach := 0.32
## Steepest overhang that can be held (degrees between the surface normal and up).
@export var max_overhang_degrees := 115.0
## How far (m) the body may settle back onto the surface each physics frame.
@export var snap_distance := 0.2
## Seconds without any surface before the grip is lost.
@export var lost_grace := 0.12
## Below this power the grip can't hold the body's weight.
@export var slide_below := 0.5
## Slide speed (m/s) at zero power on a vertical face (scaled toward slide_below).
@export var slide_speed := 1.8
## Share of the body's weight hung on a loose object gripped in the air.
@export var grip_load := 1.0

@export_group("Crawl")
## Crawl speed (m/s) at full power.
@export var crawl_speed := 1.5
@export var sprint_factor := 1.6
## How far (m) the body springs up when it grips a wall from the ground.
@export var catch_hop := 0.3
@export var catch_hop_speed := 1.6

@export_group("Wall jump")
## Push-off speed (m/s) away from the surface, and the share of a normal jump's rise.
@export var jump_out := 4.6
@export var jump_up := 0.9
## Sideways steering (m/s) from the stick at the push-off.
@export var jump_steer := 2.6
@export var regrab_delay := 0.3

@export_group("Aura")
## AP per second while stuck, extra at full crawl speed, and while primed.
@export var drain_hold := 2.5
@export var drain_crawl := 2.0
@export var drain_primed := 0.3

@export_group("Look")
## How far (m) the model sinks toward the surface from the collision cylinder.
@export var hug := 0.1
@export var pose_rate := 12.0
## Seconds of the push-off pose after a wall-jump.
@export var kick_time := 0.45

const CENTER_HEIGHT := 0.9
## Probe offsets (m, along the surface) for the edges ahead.
const UP_PROBE := 0.95
const DOWN_PROBE := 0.82
const SIDE_PROBE := 0.42

var _state := State.IDLE
var _held := false
var _just_pressed := false
var _normal := Vector3.BACK
var _up := Vector3.UP
var _right := Vector3.RIGHT
var _plane_point := Vector3.ZERO
var _surface: Object
var _lost := 0.0
var _regrab := 0.0
var _kick := 0.0
var _kick_yaw := 0.0
var _hop := 0.0
var _speed := 0.0
var _slipping := 0.0
var _pose_weight := 0.0
var _catch_pending := false
var _move_callable: Callable
var _overlay: Callable
var _overlay_added := false
var _ik: LimbIK
var _gait := ClingGait.new()
var _traces: ClingTraces


func _ready() -> void:
	_move_callable = _move
	_overlay = _pose_layer
	_traces = ClingTraces.new()
	_traces.name = "ClingTraces"
	_traces.gait = _gait
	add_child(_traces)
	_gait.planted.connect(func(limb: int, at: Vector3) -> void: _traces.on_planted(limb, at, _normal))
	_gait.lifted.connect(func(limb: int, at: Vector3) -> void: _traces.on_lifted(limb, at, _normal))


func technique_name() -> String:
	return "Cling"


func status_text() -> String:
	match _state:
		State.CLINGING:
			if _slipping > 0.0:
				return "Clinging, grip too weak: slipping"
			return "Clinging (Jump kicks off, release V to drop)"
		State.SEEKING:
			return "Palms tacky: touch a steep surface"
	return "Hold V at a wall to stick and crawl"


func press() -> void:
	_held = true
	_just_pressed = true
	if _state == State.IDLE:
		_state = State.SEEKING


func hold(_delta: float) -> void:
	_held = true


func release() -> void:
	_held = false
	if _state == State.CLINGING:
		NenSfx.play(&"cling_release", player)
		_detach(true)
	_state = State.IDLE


func tick(delta: float) -> void:
	_regrab -= delta
	if _kick > 0.0:
		_kick -= delta
		if _state != State.CLINGING and not player.is_on_floor():
			player.face(lerp_angle(player.visual.rotation.y, _kick_yaw, 1.0 - exp(-14.0 * delta)))
	if _held and _state != State.CLINGING and _regrab <= 0.0 \
			and not player.ledge.is_busy() and not player.has_movement_override():
		var hit := _find_grip()
		if not hit.is_empty():
			_attach(hit)
	_just_pressed = false
	if _state == State.CLINGING:
		_traces.strength = clampf(0.45 + 0.55 * power(), 0.0, 1.0)
	# Idle and fully faded out: leave the pose alone.
	if _overlay_added and _state != State.CLINGING and _pose_weight < 0.002 and _kick <= 0.0:
		player.animator.pose.remove_overlay(_overlay)
		_overlay_added = false


func cancel() -> void:
	if _state == State.CLINGING:
		player.release_movement(_move_callable)
	_state = State.IDLE
	_held = false
	_kick = 0.0
	_hop = 0.0
	_slipping = 0.0
	_pose_weight = 0.0
	_traces.clear()
	if _overlay_added:
		player.animator.pose.remove_overlay(_overlay)
		_overlay_added = false


func is_active() -> bool:
	return _state != State.IDLE


func is_clinging() -> bool:
	return _state == State.CLINGING


## The surface normal held right now (meaningful while clinging).
func surface_normal() -> Vector3:
	return _normal


func drain_per_second() -> float:
	match _state:
		State.CLINGING:
			return drain_hold + drain_crawl * clampf(_speed / crawl_speed, 0.0, 1.5)
		State.SEEKING:
			return drain_primed
	return 0.0


# --- Gripping ------------------------------------------------------------------

## A steep surface within reach worth gripping (empty if none).
func _find_grip() -> Dictionary:
	var p := player
	var center := p.global_position + Vector3.UP * CENTER_HEIGHT
	var facing := p.visual.global_basis.z
	facing.y = 0.0
	facing = facing.normalized()
	var wish := p.camera_relative(p.move_input)
	var directions: Array[Vector3] = []
	if wish.length_squared() > 0.04:
		directions.append(wish.normalized())
	var planar := p.planar_velocity
	if planar.length_squared() > 0.25:
		directions.append(planar.normalized())
	directions.append(facing)
	var on_floor := p.is_on_floor()
	var length := _body_radius() + reach
	for direction in directions:
		for height: float in [0.0, 0.45, -0.3, -0.7]:
			var from := center + Vector3.UP * height
			var hit := _ray(from, from + direction * length)
			if hit.is_empty() or not _grippable(hit.normal):
				continue
			var n: Vector3 = hit.normal
			var flat := Vector3(n.x, 0.0, n.z).normalized()
			if on_floor:
				# From the ground: press into the wall, or face it as V goes down.
				var pressing := wish.dot(-flat) > 0.4
				var facing_it := _just_pressed and facing.dot(-flat) > 0.5
				if not pressing and not facing_it:
					continue
			return hit
	return {}


func _attach(hit: Dictionary) -> void:
	var p := player
	var impact := p.velocity.length()
	_state = State.CLINGING
	_normal = hit.normal
	_plane_point = hit.position
	_surface = hit.collider
	_update_frame()
	_lost = 0.0
	_hop = catch_hop if p.is_on_floor() else 0.0
	p.take_movement(_move_callable)
	p.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	# Pressed into the surface, slow slides must still slide.
	p.wall_min_slide_angle = 0.0
	p.velocity = Vector3.ZERO
	_catch_pending = true
	if impact > 3.0:
		p.camera_rig.add_trauma(clampf(impact * 0.025, 0.0, 0.25))
	NenSfx.play(&"cling_attach", hit.position, NenSfx.strength_db(clampf(impact / 6.0, 0.3, 1.0), 9.0))
	if not _overlay_added:
		p.animator.pose.add_overlay(_overlay)
		_overlay_added = true


func _detach(drop: bool) -> void:
	if _state != State.CLINGING:
		return
	_state = State.SEEKING if _held else State.IDLE
	player.release_movement(_move_callable)
	_traces.release_all()
	_hop = 0.0
	_slipping = 0.0
	_speed = 0.0
	if drop:
		player.velocity = _normal * 0.8
	_regrab = 0.2


## Surface up (gravity's direction laid onto the surface) and the character's right.
func _update_frame() -> void:
	var up := Vector3.UP - _normal * _normal.y
	if up.length_squared() < 0.01:
		up = -player.visual.global_basis.z
		up = up - _normal * up.dot(_normal)
	_up = up.normalized()
	_right = (-_normal).cross(_up).normalized()


# --- Movement (called by Player in place of walking) ---------------------------

func _move(delta: float) -> void:
	var p := player
	if p.consume_jump():
		_wall_jump()
		return
	if not _probe(delta):
		_lost += delta
		if _lost > lost_grace:
			_detach(false)
			return
	else:
		_lost = 0.0

	var direction := _crawl_direction()
	var speed := crawl_speed * (0.25 + 0.75 * power()) * nen.speed_multiplier
	if Input.is_action_pressed("sprint"):
		speed *= sprint_factor
	var move := direction * speed

	# Stepping down onto the ground ends the climb.
	if move.dot(_up) < -0.05 and _floor_below():
		_detach(false)
		return
	move = _limit_to_surface(move)
	if _state != State.CLINGING:
		return # Handed over to the ledge climb.

	# Too weak a grip slides down, faster on steeper faces.
	var steep := sqrt(maxf(0.0, 1.0 - _normal.y * _normal.y))
	_slipping = 0.0
	if power() < slide_below:
		_slipping = slide_speed * (slide_below - power()) / slide_below * steep
		if _floor_below():
			_slipping = 0.0
	var velocity := move - _up * _slipping
	if _hop > 0.0:
		velocity += _up * catch_hop_speed
		_hop -= catch_hop_speed * delta
	velocity += _surface_velocity()
	# Move along the surface only (a floating body would turn any push into
	# the wall into extra slide speed), then settle back onto it.
	p.velocity = velocity
	p.move_and_slide()
	_after_slide(move)
	p.move_and_collide(-_normal * snap_distance)
	_speed = move.length()
	_load_surface()

	var yaw := atan2(-_normal.x, -_normal.z)
	if Vector2(_normal.x, _normal.z).length_squared() > 0.01:
		p.face(lerp_angle(p.visual.rotation.y, yaw, 1.0 - exp(-12.0 * delta)))
	var tilt := PI * 0.5 - _normal.angle_to(Vector3.UP)
	p.set_body_pose(clampf(tilt, -0.4, 0.85), -_normal * hug)


## The stick laid onto the surface as seen from the camera. The camera's
## forward, written in the surface's frame (along it, and "into it" = up),
## gives the forward axis; right is square to it on the surface. Both lean
## toward the surface's own axes, so with the camera roughly facing the wall
## forward climbs straight up and sideways stays level, and looking along the
## wall forward crawls away from the camera.
func _crawl_direction() -> Vector3:
	var stick := player.move_input
	var amount := minf(stick.length(), 1.0)
	if amount < 0.05:
		return Vector3.ZERO
	var forward := player.camera_relative(Vector2(0.0, -1.0))
	var f2 := Vector2(forward.dot(_right), -forward.dot(_normal))
	if f2.length_squared() < 1e-4:
		f2 = Vector2(0.0, 1.0)
	f2 = f2.normalized()
	f2 = Vector2(f2.x * f2.x * f2.x, f2.y * f2.y * f2.y).normalized()
	var r2 := Vector2(f2.y, -f2.x)
	var planar := r2 * stick.x - f2 * stick.y
	var direction := _right * planar.x + _up * planar.y
	return direction.normalized() * amount if direction.length_squared() > 1e-6 else Vector3.ZERO


## Finds the surface under the body again. False if nothing is in reach.
func _probe(delta: float) -> bool:
	var center := player.global_position + Vector3.UP * CENTER_HEIGHT
	var distance := (center - _plane_point).dot(_normal)
	for offset: float in [0.0, 0.45, -0.45]:
		var from := center + _up * offset + _normal * 0.1
		var hit := _ray(from, from - _normal * (maxf(distance, 0.0) + 0.1 + reach))
		if hit.is_empty() or not _grippable(hit.normal):
			continue
		var n: Vector3 = hit.normal
		if n.dot(_normal) < 0.5:
			continue
		_normal = n if n.dot(_normal) > 0.996 else _normal.slerp(n, 1.0 - exp(-18.0 * delta)).normalized()
		_plane_point = hit.position
		_surface = hit.collider
		_update_frame()
		return true
	return false


## Keeps the crawl on the surface: stops at side and bottom edges, and at the
## top of a wall pulls up onto it (LedgeClimber) if there is room.
func _limit_to_surface(move: Vector3) -> Vector3:
	if move.length_squared() < 1e-6:
		return move
	var center := player.global_position + Vector3.UP * CENTER_HEIGHT
	var distance := (center - _plane_point).dot(_normal)
	var up_part := move.dot(_up)
	var side_part := move.dot(_right)
	if up_part > 0.0 and not _surface_at(center + _up * UP_PROBE, distance):
		if absf(_normal.y) < 0.35 and player.ledge.grab_toward(-_normal, true):
			_hand_over_to_ledge()
			return Vector3.ZERO
		up_part = 0.0
	if up_part < 0.0 and not _surface_at(center - _up * DOWN_PROBE, distance):
		up_part = 0.0
	if absf(side_part) > 0.0 and not _surface_at(center + _right * signf(side_part) * SIDE_PROBE, distance):
		side_part = 0.0
	return _up * up_part + _right * side_part


func _hand_over_to_ledge() -> void:
	_state = State.SEEKING if _held else State.IDLE
	player.release_movement(_move_callable)
	_traces.release_all()
	_regrab = 0.8
	_speed = 0.0


func _surface_at(point: Vector3, distance: float) -> bool:
	var from := point + _normal * 0.15
	var hit := _ray(from, from - _normal * (maxf(distance, 0.0) + 0.15 + reach))
	return not hit.is_empty() and _grippable(hit.normal) and (hit.normal as Vector3).dot(_normal) > 0.7


## Inside corners: pushing into a second surface the body bumped turns onto it.
func _after_slide(move: Vector3) -> void:
	if move.length_squared() < 0.01:
		return
	for i in player.get_slide_collision_count():
		var collision := player.get_slide_collision(i)
		var n := collision.get_normal()
		if n.dot(_normal) > 0.6 or not _grippable(n):
			continue
		if move.normalized().dot(-n) > 0.4:
			_normal = n
			_plane_point = collision.get_position()
			_surface = collision.get_collider()
			_update_frame()
			return


func _floor_below() -> bool:
	var feet := player.global_position
	var hit := _ray(feet + Vector3.UP * 0.15, feet + Vector3.DOWN * 0.1)
	return not hit.is_empty() and (hit.normal as Vector3).angle_to(Vector3.UP) <= player.floor_max_angle


## Velocity of the gripped point if it's a moving body (a tipping crate).
func _surface_velocity() -> Vector3:
	var body := _surface as RigidBody3D
	if body == null or not is_instance_valid(body):
		return Vector3.ZERO
	var r := player.global_position + Vector3.UP * CENTER_HEIGHT - _normal * _body_radius() - body.global_position
	return body.linear_velocity + body.angular_velocity.cross(r)


## Hanging off a loose body puts the climber's weight on it.
func _load_surface() -> void:
	var body := _surface as RigidBody3D
	if body == null or not is_instance_valid(body) or _floor_below():
		return
	var contact := player.global_position + Vector3.UP * CENTER_HEIGHT - _normal * _body_radius()
	var weight := Vector3.DOWN * player.body_mass * 9.81 * grip_load
	body.apply_force(weight, contact - body.global_position)


func _wall_jump() -> void:
	var p := player
	var push := lerpf(0.6, 1.0, power())
	var wish := p.camera_relative(p.move_input)
	var steer := wish - _normal * wish.dot(_normal)
	steer.y = 0.0
	var out := _normal
	if absf(out.y) < 0.6:
		out = Vector3(out.x, 0.0, out.z).normalized()
	var launch := out * jump_out * push + Vector3.UP * p.jump_velocity * jump_up * push + steer * jump_steer
	_detach(false)
	p.launch(launch)
	NenSfx.play(&"cling_jump", p.global_position + Vector3.UP * 0.9, NenSfx.strength_db(push, 5.0))
	_regrab = regrab_delay
	_kick = kick_time
	_kick_yaw = atan2(launch.x, launch.z)
	p.camera_rig.kick_fov(3.0)


func _grippable(n: Vector3) -> bool:
	var angle := n.angle_to(Vector3.UP)
	return angle > player.floor_max_angle + 0.02 and angle < deg_to_rad(max_overhang_degrees)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, player.collision_mask, [player.get_rid()])
	return player.get_world_3d().direct_space_state.intersect_ray(query)


func _body_radius() -> float:
	var shape := (player.get_node("Collision") as CollisionShape3D).shape as CylinderShape3D
	return shape.radius if shape else 0.3


# --- Pose ------------------------------------------------------------------------

## ProceduralPose overlay: the climbing body. Runs every rendered frame.
func _pose_layer(pose: ProceduralPose, delta: float) -> void:
	var clinging := _state == State.CLINGING
	_pose_weight = lerpf(_pose_weight, 1.0 if clinging else 0.0, 1.0 - exp(-pose_rate * delta))
	if _kick > 0.0:
		_kick_pose(pose)
	if _pose_weight < 0.002:
		return
	if _ik == null:
		_ik = LimbIK.new(pose.get_skeleton())
	if not _ik.valid:
		return
	var w := smoothstep(0.0, 1.0, _pose_weight)

	if clinging:
		_gait.normal = _normal
		_gait.up = _up
		_gait.right = _right
		_gait.plane_point = _plane_point
		var v := player.velocity
		_gait.velocity = v - _normal * v.dot(_normal)
		var homes := _homes()
		if _catch_pending:
			_catch_pending = false
			var now: Array[Vector3] = []
			var xf := _ik.skeleton_transform()
			for i in ClingGait.LIMBS:
				now.append(xf * _ik.end_position(i))
			_gait.catch(now, homes)
		_gait.step(delta, homes)
	if not _gait.started:
		return

	var n := _normal
	for i in ClingGait.LIMBS:
		var hand := i < 2
		var left := i == ClingGait.LEFT_HAND or i == ClingGait.LEFT_FOOT
		var side := -_right if left else _right
		var contact := _gait.position(i)
		var lift := _gait.lift_amount(i)
		var goal: Vector3
		var pole: Vector3
		var forward: Vector3
		var facing: Vector3
		if hand:
			forward = (_up * 0.85 + side * 0.45).normalized()
			# A lifted palm curls back toward the body a little.
			facing = (-n).lerp(-_up, lift * 0.35).normalized()
			goal = contact + n * 0.03 - forward * 0.075
			pole = side * 0.75 - _up * 0.6 + n * 0.35
		else:
			forward = (-_up * 0.6 + side * 0.5 - n * 0.3).normalized()
			facing = -n
			goal = contact + n * 0.07 - forward * 0.08
			pole = side * 0.8 + n * 0.55 + _up * 0.15
		_ik.reach(pose, i, _ik.to_skeleton(goal), _ik.dir_to_skeleton(pole), w,
			_ik.dir_to_skeleton(forward), _ik.dir_to_skeleton(facing))

	# Head up, looking where the crawl goes; a strained shiver when slipping.
	var lateral := 0.0
	var vertical := 0.0
	if clinging:
		lateral = clampf(_gait.velocity.dot(_right) / crawl_speed, -1.0, 1.0)
		vertical = clampf(_gait.velocity.dot(_up) / crawl_speed, -1.0, 1.0)
	pose.add_rotation("Neck", Vector3.RIGHT, (-12.0 + 16.0 * maxf(0.0, -vertical)) * w)
	pose.add_rotation("Head", Vector3.RIGHT, (-14.0 + 10.0 * maxf(0.0, -vertical)) * w)
	pose.add_rotation("Head", Vector3.UP, -24.0 * lateral * w)
	if _slipping > 0.0:
		var t := Time.get_ticks_msec() * 0.001
		pose.add_rotation("Head", Vector3.RIGHT, sin(t * 37.0) * 1.2 * w)
		pose.add_rotation("Neck", Vector3.BACK, sin(t * 29.0 + 1.0) * 1.0 * w)


## Home points (world) for each limb, from the shoulders and hips as drawn.
func _homes() -> Array[Vector3]:
	var roots := [_ik.bone_world("LeftArm"), _ik.bone_world("RightArm"),
		_ik.bone_world("LeftUpLeg"), _ik.bone_world("RightUpLeg")]
	var homes: Array[Vector3] = []
	for i in ClingGait.LIMBS:
		homes.append(_gait.home(i, roots[i]))
	return homes


## The push-off of a wall-jump: legs drive out straight, arms swing up and back.
func _kick_pose(pose: ProceduralPose) -> void:
	var k := clampf(1.0 - _kick / kick_time, 0.0, 1.0)
	var drive := sin(PI * k)
	pose.add_rotation("LeftUpLeg", Vector3.RIGHT, 18.0 * drive)
	pose.add_rotation("RightUpLeg", Vector3.RIGHT, 28.0 * drive)
	pose.add_rotation("LeftLeg", Vector3.RIGHT, 10.0 * drive)
	pose.add_rotation("RightLeg", Vector3.RIGHT, 35.0 * drive)
	pose.add_rotation("LeftArm", Vector3.RIGHT, -70.0 * drive)
	pose.add_rotation("RightArm", Vector3.RIGHT, -55.0 * drive)
	pose.add_rotation("LeftArm", Vector3.BACK, -25.0 * drive)
	pose.add_rotation("RightArm", Vector3.BACK, 25.0 * drive)
	pose.add_rotation("Spine1", Vector3.RIGHT, -8.0 * drive)
	pose.add_rotation("Neck", Vector3.RIGHT, -10.0 * drive)
