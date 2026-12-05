extends HostableTechnique
## Manipulation: Puppet Line. A thread of aura runs from the fingertips into
## a loose object; once the object is soaked with your aura it moves as you
## direct it, and you can hurl it.
##
## - Aim at a loose object (RigidBody3D) within 10 m and hold V. The line
##   reaches out and aura flows down it for about half a second, wrapping the
##   object in a shroud ("charging").
## - Charged, it lifts and follows a point in front of the aim, at the range
##   it was taken at. It is driven by forces (a damped spring capped by how
##   much you can lift), so it collides, pushes and knocks things over; a body
##   heavier than you can lift only strains and scrapes along.
## - Release V to hurl it along the aim. A training dummy it strikes takes the
##   hit (through its take_strike API, damage from the impact's energy).
## - Costs a steady trickle of AP while charging and holding, more for heavier
##   loads. Liftable mass, stiffness and throw speed follow power().
## - Pose: the right arm extended along the line, two fingers guiding, the
##   wrist following the object's motion; a flick of the hand on the throw.
##
## Forms (HatsuForms): "puppet_line" is the above (remote control), its lift,
## throw and reach tuned by the design. "sentinel" is automatic control: the
## object is soaked the same way, then the line lets go and it carries its
## order out alone. It hovers at the user's shoulder, wrapped in aura, and
## whenever something that can be struck comes within its watch it rams it,
## then drifts back. The hands are free meanwhile; the order runs out after a
## while (or press V again to call it off).

enum State { IDLE, REACHING, CHARGING, CONTROLLING, THROWN, SENTINEL }

@export_group("Reach")
## Farthest object that can be taken (m from the chest).
@export var max_range := 10.0
## Extra aim tolerance (degrees) on top of the object's apparent size.
@export var aim_tolerance := 3.0
## Seconds to charge an object at full power.
@export var charge_time := 0.5
@export_group("Control")
## Heaviest object (kg) that can be lifted at full power.
@export var lift_mass := 55.0
## Spring frequency (rad/s) at full power, and damping ratio.
@export var stiffness := 6.5
@export var damping_ratio := 0.75
## Range (m) the object is held at: the range it was taken at, within these.
@export var min_hold := 2.2
@export var max_hold := 6.0
## Where the object is held relative to the aim line: to the guiding (right)
## side and a little up, so the body does not hide it from the camera.
@export var hold_offset := Vector2(0.75, 0.35)
## The line lets go beyond this distance from the chest.
@export var break_range := 13.0
@export_group("Throw")
## Throw speed (m/s) at full power.
@export var throw_speed := 19.0
## Seconds a thrown object is watched for hits.
@export var flight_time := 2.5
## Damage per joule of impact energy (before the aura contest).
@export var damage_per_joule := 0.009
@export_group("Aura")
## AP/s while charging or holding, plus the extra at the heaviest liftable load.
@export var drain_base := 1.5
@export var drain_load := 3.5
@export var tint := Color(0.93, 0.92, 1.0)
@export_group("Look")
@export var pose_rate := 9.0
@export var flick_time := 0.3

const CHEST_HEIGHT := 1.3
const REACH_TIME := 0.22
## How far (m) the crosshair is traced for the throw's target point.
const AIM_DISTANCE := 40.0
## Below this share of the liftable mass a body cannot be thrown at all.
const MIN_THROW_SHARE := 0.4

## A world point to aim at instead of the camera's crosshair (tests, scripted
## use); INF = use the camera.
var aim_override := Vector3.INF

var _state := State.IDLE
var _body: RigidBody3D
var _charge := 0.0
var _hold_range := 3.0
var _reach := 0.0
var _flash := 0.0
var _flight := 0.0
var _hit_done := false
var _last_velocity := Vector3.ZERO
var _saved_monitor := false
var _saved_contacts := 0
var _flick := -1.0
var _aim := Vector3.FORWARD
var _message := ""
var _bob := 0.0
var _view: PuppetLineView
var _pose_weight := 0.0
var _overlay: Callable
var _overlay_added := false
var _ik: LimbIK
var _hand_world := Vector3.ZERO
var _hand_dir := Vector3.FORWARD
var _hand_valid := false
var _hits := 0
## The design's form and what it tunes (the exported values without a design).
var _form := &"puppet_line"
var _lift := -1.0
var _throw_speed := -1.0
var _range := -1.0
## Sentinel: how far it watches, seconds between strikes, how long the order lasts.
var _watch := 7.0
var _interval := 1.6
var _order_time := 14.0
var _order_left := 0.0
var _lunge := -1.0
var _lunge_wait := 0.0
var _lunge_target: Node3D
var _watching_contacts := false
## Why the last press took nothing ("" if it did), until take_miss() reads it.
var _miss := ""

## Sentinel: where it hovers relative to the body (right, up, back; m), its
## ramming speed (m/s at potency 1) and how long one lunge is watched (s).
const SENTINEL_HOVER := Vector3(0.85, 1.05, -0.55)
const SENTINEL_SPEED := 15.0
const LUNGE_TIME := 1.1


func on_design_changed() -> void:
	cancel()
	_form = form()
	_lift = tuned(&"lift", 35.0, 75.0, lift_mass)
	_throw_speed = tuned(&"throw", 14.0, 24.0, throw_speed)
	_range = tuned(&"reach", 7.0, 13.0, max_range)
	if _form == &"sentinel":
		_lift = lerpf(25.0, 60.0, setting(&"lift"))
		_watch = lerpf(5.0, 11.0, setting(&"vigilance"))
		_interval = lerpf(2.2, 0.9, setting(&"vigilance"))
		_order_time = lerpf(8.0, 24.0, setting(&"duration"))


func _reach_range() -> float:
	return _range if _range > 0.0 else max_range


func _concealable() -> Array[Node]:
	var nodes: Array[Node] = []
	if is_instance_valid(_body):
		nodes.append(_body)
	return nodes


func _ready() -> void:
	_overlay = _pose_layer
	_view = PuppetLineView.new()
	_view.name = "PuppetLineView"
	_view.tint = tint
	add_child(_view)
	_view.set_process(false)


func technique_name() -> String:
	return HatsuForms.form_name(_form)


func _status_text() -> String:
	match _state:
		State.SENTINEL:
			if _lunge >= 0.0:
				return "Sentinel striking (%.0f s left)" % _order_left
			return "Sentinel on watch, %.0f s left (press to call it off)" % _order_left
		State.REACHING:
			return "Nothing loose there to take hold of"
		State.CHARGING:
			return "Charging %s: %d%%" % [_body_name(), int(_charge * 100.0)]
		State.CONTROLLING:
			if _body.mass > _lift_limit():
				return "Too heavy: %d kg" % int(_body.mass)
			return "Holding %d kg" % int(_body.mass)
		State.THROWN:
			return "Thrown" + _message
	return "Aim at a loose object and hold V" + _message


func _press() -> void:
	if _state == State.SENTINEL:
		# Calling the order off: the object drops where it is.
		_let_go()
		return
	_message = ""
	var body := _find_target()
	_ensure_overlay()
	_view.set_process(true)
	NenSfx.play(&"puppet_cast", player)
	if body == null:
		_state = State.REACHING
		_reach = 0.0
		_miss = "Nothing loose in reach: aim at a crate, stave or stone"
		return
	_take(body)


func _hold(_delta: float) -> void:
	pass


func _release() -> void:
	match _state:
		State.CONTROLLING:
			_throw()
		State.CHARGING, State.REACHING:
			_let_go()


func tick(delta: float) -> void:
	_aim = _aim_ray()[1]
	_flash = maxf(0.0, _flash - delta * 3.0)
	if _flick >= 0.0:
		_flick += delta
		if _flick > flick_time:
			_flick = -1.0
	if _state != State.IDLE and _state != State.THROWN and _body and not is_instance_valid(_body):
		_drop_body()
		_state = State.IDLE
	match _state:
		State.REACHING:
			_reach = minf(1.0, _reach + delta / REACH_TIME)
			if _reach >= 1.0:
				_let_go()
		State.CHARGING:
			_step_charging(delta)
		State.CONTROLLING:
			_step_controlling(delta)
		State.THROWN:
			_step_thrown(delta)
		State.SENTINEL:
			_step_sentinel(delta)
		State.IDLE:
			_reach = maxf(0.0, _reach - delta / (REACH_TIME * 0.7))
	_update_view()
	if _overlay_added and _state == State.IDLE and _pose_weight < 0.002 and _flick < 0.0 and _reach <= 0.0:
		player.animator.pose.remove_overlay(_overlay)
		_overlay_added = false
		_view.set_process(false)
		_view.clear()


func cancel() -> void:
	if _state != State.IDLE and _state != State.REACHING:
		_drop_body()
	_state = State.IDLE
	_reach = 0.0
	_flick = -1.0
	_pose_weight = 0.0
	_view.clear()
	_view.set_process(false)
	if _overlay_added:
		player.animator.pose.remove_overlay(_overlay)
		_overlay_added = false


func is_active() -> bool:
	return _state != State.IDLE


func drain_per_second() -> float:
	if (_state == State.CHARGING or _state == State.CONTROLLING or _state == State.SENTINEL) and is_instance_valid(_body):
		return drain_base + drain_load * clampf(_body.mass / _lift_limit(), 0.0, 1.5)
	return 0.0


## Why the last press took hold of nothing, once ("" otherwise): the line
## reached into empty air (no loose body in the aim within reach). A
## composed move's carrier hands it to ComposedHatsu's status line.
func take_miss() -> String:
	var why := _miss
	_miss = ""
	return why


## The object on the line (null if none), for tests and other systems.
func controlled_body() -> RigidBody3D:
	return _body if _state != State.IDLE and is_instance_valid(_body) else null


func is_controlling() -> bool:
	return _state == State.CONTROLLING


## Strikes landed by thrown objects so far.
func hits() -> int:
	return _hits


# --- Taking hold ------------------------------------------------------------------

func _lift_limit() -> float:
	return (_lift if _lift > 0.0 else lift_mass) * minf(potency(), 1.5)


func _chest() -> Vector3:
	return player.global_position + Vector3.UP * CHEST_HEIGHT


## [origin, direction] of the aim: a ray from the centre of the screen.
func _aim_ray() -> Array:
	if aim_override.is_finite():
		var chest := _chest()
		return [chest, (aim_override - chest).normalized()]
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return [_chest(), player.visual.global_basis.z]
	var centre := get_viewport().get_visible_rect().size * 0.5
	return [camera.project_ray_origin(centre), camera.project_ray_normal(centre)]


## The loose body closest to the aim, within range and in plain sight.
func _find_target() -> RigidBody3D:
	var aim := _aim_ray()
	var origin: Vector3 = aim[0]
	var direction: Vector3 = aim[1]
	var chest := _chest()
	var space := player.get_world_3d().direct_space_state
	# What the aim hits directly wins.
	var hit := _ray(origin, origin + direction * (origin.distance_to(chest) + _reach_range()))
	if not hit.is_empty() and hit.collider is RigidBody3D and _usable(hit.collider, chest):
		return hit.collider
	# Otherwise the nearest to the aim line, allowing for its size.
	var sphere := SphereShape3D.new()
	sphere.radius = _reach_range()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, chest)
	query.exclude = [player.get_rid()]
	var best: RigidBody3D = null
	var best_angle := INF
	for result in space.intersect_shape(query, 64):
		var body := result.collider as RigidBody3D
		if body == null or not _usable(body, chest):
			continue
		var to := body.global_position - origin
		var distance := to.length()
		var angle := rad_to_deg(direction.angle_to(to))
		var allowance := rad_to_deg(atan(0.4 / maxf(distance, 0.5))) + aim_tolerance
		if angle > allowance or angle >= best_angle:
			continue
		var sight := _ray(chest, body.global_position)
		if not sight.is_empty() and sight.collider != body:
			continue
		best = body
		best_angle = angle
	return best


## The point under the crosshair (or far along the aim), ignoring the held body.
func _aim_point() -> Vector3:
	if aim_override.is_finite():
		return aim_override
	var aim := _aim_ray()
	var origin: Vector3 = aim[0]
	var far: Vector3 = origin + (aim[1] as Vector3) * AIM_DISTANCE
	var exclude: Array[RID] = [player.get_rid()]
	if is_instance_valid(_body):
		exclude.append(_body.get_rid())
	var query := PhysicsRayQueryParameters3D.create(origin, far, player.collision_mask, exclude)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if not hit.is_empty() else far


func _usable(body: RigidBody3D, chest: Vector3) -> bool:
	return not body.freeze and body.global_position.distance_to(chest) <= _reach_range()


func _take(body: RigidBody3D) -> void:
	_body = body
	_state = State.CHARGING
	_charge = 0.0
	_reach = 0.0
	_hit_done = false
	_view.wrap(body)
	body.sleeping = false
	NenSfx.play(&"puppet_latch", body)


func _step_charging(delta: float) -> void:
	_reach = minf(1.0, _reach + delta / REACH_TIME)
	if _reach < 1.0:
		return
	_charge = minf(1.0, _charge + delta / (charge_time / (0.5 + 0.5 * minf(potency(), 1.3))))
	if _body.global_position.distance_to(_chest()) > break_range:
		_let_go()
		return
	# The aura soaking in makes it shiver.
	var shiver := Vector3(randf_range(-1, 1), randf_range(0, 1), randf_range(-1, 1)) * _charge * 0.6
	_body.apply_central_impulse(shiver * minf(_body.mass, _lift_limit()) * 0.02)
	if _charge >= 1.0 and _form == &"sentinel":
		_begin_sentinel()
		return
	if _charge >= 1.0:
		_state = State.CONTROLLING
		_hold_range = clampf(_body.global_position.distance_to(_chest()), min_hold, max_hold)
		_flash = 0.6


func _step_controlling(delta: float) -> void:
	var body := _body
	var chest := _chest()
	if body.global_position.distance_to(chest) > break_range:
		_let_go()
		return
	body.sleeping = false
	_bob += delta
	var side := _aim.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.01 else player.visual.global_basis.x * -1.0
	var hold := chest + _aim * _hold_range + side * hold_offset.x \
			+ Vector3.UP * (hold_offset.y + 0.08 * sin(_bob * 2.1))
	var omega := stiffness * (0.55 + 0.45 * minf(potency(), 1.3))
	var k := omega * omega
	var c := 2.0 * damping_ratio * omega
	var g := ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) as float * body.gravity_scale
	var accel := (hold - body.global_position) * k - body.linear_velocity * c
	var force := accel * body.mass + Vector3.UP * body.mass * g
	var limit := _lift_limit() * g * 1.8
	if force.length() > limit:
		force = force.normalized() * limit
	body.apply_central_force(force)
	# Steadied, with a slow turn: it is being held, not tumbling.
	body.apply_torque(-body.angular_velocity * body.mass * 0.25 + Vector3.UP * body.mass * 0.05)
	var to := body.global_position - player.global_position
	player.aim_yaw = atan2(to.x, to.z)
	_last_velocity = body.linear_velocity


func _throw() -> void:
	var body := _body
	var heavy := clampf(_lift_limit() / body.mass, 0.0, 1.0)
	if heavy < MIN_THROW_SHARE:
		# Far too heavy to throw: the line just lets go.
		_message = " (too heavy to throw)"
		_let_go()
		return
	var speed := (_throw_speed if _throw_speed > 0.0 else throw_speed) * (0.4 + 0.6 * minf(potency(), 1.4)) * heavy * travel_scale()
	# Toward what the crosshair is on (not merely parallel to the aim), with a
	# little loft for the drop over the distance.
	var to := _aim_point() - body.global_position
	var flight := to.length() / speed
	var g := ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) as float * body.gravity_scale
	var want := to.normalized() * speed + Vector3.UP * minf(0.5 * g * flight, speed * 0.3)
	body.apply_central_impulse((want - body.linear_velocity) * body.mass)
	body.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * body.mass * 0.15)
	_state = State.THROWN
	_flight = 0.0
	_flash = 1.0
	_flick = 0.0
	_hit_done = false
	_last_velocity = want
	NenSfx.play(&"puppet_throw", body.global_position, NenSfx.strength_db(heavy * minf(potency(), 1.0), 6.0))
	_watch_contacts(body)
	player.camera_rig.kick_fov(2.0)


## Reports the body's contacts to _on_thrown_contact (restored by _unwatch_contacts).
func _watch_contacts(body: RigidBody3D) -> void:
	if _watching_contacts:
		return
	_watching_contacts = true
	_saved_monitor = body.contact_monitor
	_saved_contacts = body.max_contacts_reported
	body.contact_monitor = true
	body.max_contacts_reported = maxi(body.max_contacts_reported, 4)
	if not body.body_shape_entered.is_connected(_on_thrown_contact):
		body.body_shape_entered.connect(_on_thrown_contact)


func _unwatch_contacts(body: RigidBody3D) -> void:
	if not _watching_contacts:
		return
	_watching_contacts = false
	if body.body_shape_entered.is_connected(_on_thrown_contact):
		body.body_shape_entered.disconnect(_on_thrown_contact)
	body.contact_monitor = _saved_monitor
	body.max_contacts_reported = _saved_contacts


# --- Sentinel (automatic control) --------------------------------------------------

## Soaked through: the line lets go and the order takes over.
func _begin_sentinel() -> void:
	_state = State.SENTINEL
	_order_left = _order_time * sqrt(minf(potency(), 2.0))
	_lunge = -1.0
	_lunge_wait = 0.6
	_flash = 0.8
	_flick = 0.0
	NenSfx.play(&"puppet_release", player, -2.0, 1.2)
	player.camera_rig.kick_fov(1.5)


func _step_sentinel(delta: float) -> void:
	var body := _body
	_order_left -= delta
	_reach = maxf(0.0, _reach - delta / 0.15)
	if _order_left <= 0.0 or body.global_position.distance_to(_chest()) > break_range + _watch:
		_let_go()
		return
	body.sleeping = false
	if _lunge >= 0.0:
		_lunge += delta
		if not _hit_done:
			_last_velocity = body.linear_velocity
		if _lunge > LUNGE_TIME or _hit_done and _lunge > 0.35:
			_lunge = -1.0
			_lunge_wait = _interval
			_unwatch_contacts(body)
		return
	_bob += delta
	# Hovering at the shoulder, turning slowly, following the body.
	var yaw := player.visual.global_rotation.y
	var basis := Basis(Vector3.UP, yaw)
	var hover := player.global_position + basis * Vector3(-SENTINEL_HOVER.x, SENTINEL_HOVER.y, SENTINEL_HOVER.z) \
		+ Vector3.UP * 0.07 * sin(_bob * 2.3)
	var omega := stiffness * 0.8
	var g := ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) as float * body.gravity_scale
	var accel := (hover - body.global_position) * omega * omega - body.linear_velocity * 2.0 * damping_ratio * omega
	var force := accel * body.mass + Vector3.UP * body.mass * g
	var limit := _lift_limit() * g * 1.8
	if force.length() > limit:
		force = force.normalized() * limit
	body.apply_central_force(force)
	body.apply_torque(-body.angular_velocity * body.mass * 0.25 + Vector3.UP * body.mass * 0.08)
	_lunge_wait -= delta
	if _lunge_wait <= 0.0:
		_lunge_wait = 0.25
		var target := _sentinel_target()
		if target:
			_ram(target)


## The nearest thing that can be struck within the watch, in plain sight.
func _sentinel_target() -> Node3D:
	var sphere := SphereShape3D.new()
	sphere.radius = _watch
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, player.global_position)
	query.exclude = [player.get_rid(), _body.get_rid()]
	var best: Node3D = null
	var best_d := INF
	for hit in player.get_world_3d().direct_space_state.intersect_shape(query, 32):
		var target := _strike_target(hit.collider) as Node3D
		if target == null or target == player:
			continue
		var d := target.global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = target
	return best


func _ram(target: Node3D) -> void:
	var body := _body
	var heavy := clampf(_lift_limit() / body.mass, 0.0, 1.0)
	var speed := SENTINEL_SPEED * (0.5 + 0.5 * minf(potency(), 1.4)) * maxf(heavy, 0.4) * travel_scale()
	var aim := target.global_position + Vector3.UP * 1.1
	var to := aim - body.global_position
	var g := ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) as float * body.gravity_scale
	var want := to.normalized() * speed + Vector3.UP * minf(0.5 * g * to.length() / speed, speed * 0.25)
	body.apply_central_impulse((want - body.linear_velocity) * body.mass)
	_lunge = 0.0
	_lunge_target = target
	_hit_done = false
	_last_velocity = want
	_flash = 1.0
	_watch_contacts(body)
	NenSfx.play(&"puppet_throw", body.global_position, NenSfx.strength_db(heavy, 6.0) - 2.0, 1.1)


func _step_thrown(delta: float) -> void:
	_flight += delta
	_reach = maxf(0.0, _reach - delta / 0.12)
	if not is_instance_valid(_body):
		_state = State.IDLE
		return
	if not _hit_done:
		_last_velocity = _body.linear_velocity
	if _flight > flight_time:
		_drop_body()
		_state = State.IDLE


func _on_thrown_contact(_rid: RID, other: Node, other_shape: int, _local_shape: int) -> void:
	var striking := _state == State.THROWN or (_state == State.SENTINEL and _lunge >= 0.0)
	if _hit_done or not striking or not is_instance_valid(_body):
		return
	var target := _strike_target(other)
	if target == null:
		return
	_hit_done = true
	var speed := _last_velocity.length()
	var energy := 0.5 * _body.mass * speed * speed
	if host:
		_hits += 1
		var along := _last_velocity.normalized() if speed > 0.01 else _aim
		deliver(target as Node3D, _body.global_position, -along, along,
			clampf(energy / 900.0, 0.3, 1.4), other, other_shape)
		HitEffect.spawn(get_tree().current_scene, _body.global_position, -along, clampf(speed / 14.0, 0.5, 1.3), energy > 600.0)
		NenSfx.play(&"hit_wood", _body.global_position, NenSfx.strength_db(clampf(speed / 14.0, 0.2, 1.0), 8.0))
		player.camera_rig.add_trauma(clampf(energy / 3000.0, 0.05, 0.3))
		return
	var strike := Strike.new()
	strike.attacker = player
	strike.base_damage = clampf(energy * damage_per_joule, 1.0, 30.0)
	# The object carries the user's aura, as a fist would.
	strike.attacker_density = 0.6 + 0.8 * minf(potency(), 1.6)
	strike.strength = 1.0
	strike.impulse = _body.mass * speed * 0.6
	strike.direction = _last_velocity.normalized() if speed > 0.01 else _aim
	strike.point = _body.global_position
	strike.collider = other
	strike.shape = other_shape
	strike.caption = caption("PUPPET LINE")
	var result: DamageModel.Result = target.take_strike(strike)
	_hits += 1
	_message = ": hit for %.0f" % result.damage if result else ": hit"
	HitEffect.spawn(get_tree().current_scene, strike.point, -strike.direction, clampf(speed / 14.0, 0.5, 1.3), energy > 600.0)
	NenSfx.strike_landed(strike, result, clampf(speed / 14.0, 0.0, 1.0))
	player.camera_rig.add_trauma(clampf(energy / 3000.0, 0.05, 0.3))


func _strike_target(node: Node) -> Node:
	while node:
		if node.has_method("take_strike"):
			return node
		node = node.get_parent()
	return null


## Lets go of the object (or of nothing): the line snaps back to the hand.
func _let_go() -> void:
	if _state != State.IDLE:
		NenSfx.play(&"puppet_release", player)
	_drop_body()
	_state = State.IDLE


func _drop_body() -> void:
	if is_instance_valid(_body):
		_unwatch_contacts(_body)
	_watching_contacts = false
	_lunge = -1.0
	_view.unwrap()
	_body = null
	_charge = 0.0


func _body_name() -> String:
	return "the object" if not is_instance_valid(_body) else ("a %d kg object" % int(_body.mass))


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, player.collision_mask, [player.get_rid()])
	return player.get_world_3d().direct_space_state.intersect_ray(query)


func _ensure_overlay() -> void:
	if not _overlay_added:
		player.animator.pose.add_overlay(_overlay)
		_overlay_added = true


# --- Look ----------------------------------------------------------------------

func _update_view() -> void:
	var held := _state == State.CHARGING or _state == State.CONTROLLING
	var hand := _hand_world if _hand_valid else _chest()
	_view.hand = hand
	_view.hand_direction = _hand_dir
	if held and is_instance_valid(_body):
		_view.target = _body.global_position
		_view.target_velocity = _body.linear_velocity
	elif _state == State.REACHING or _state == State.IDLE:
		_view.target = hand + _aim * 3.0
		_view.target_velocity = Vector3.ZERO
	_view.reach = _reach
	_view.strength = (1.0 if held else 0.55) * (0.5 + 0.5 * minf(potency(), 1.2)) * visibility()
	_view.flow = 1.0 if _state == State.CHARGING else 0.15
	_view.flash = _flash
	var shroud := _charge if _state == State.CHARGING else (1.0 if _state == State.CONTROLLING else 0.0)
	if _state == State.THROWN:
		shroud = clampf(1.0 - _flight / 0.8, 0.0, 1.0)
	if _state == State.SENTINEL:
		# Soaked with its order: a steady shroud that guts out as it runs low.
		_view.target = _body.global_position
		shroud = 0.85 * clampf(_order_left / 2.0, 0.25, 1.0)
	_view.set_shroud(shroud * (0.55 + 0.45 * minf(potency(), 1.2)) * visibility(), _flash)


## ProceduralPose overlay: the right arm along the line, two fingers guiding.
func _pose_layer(pose: ProceduralPose, delta: float) -> void:
	var active := _state == State.CHARGING or _state == State.CONTROLLING or _state == State.REACHING
	_pose_weight = lerpf(_pose_weight, 1.0 if active else 0.0, 1.0 - exp(-pose_rate * delta))
	var flick := 0.0
	if _flick >= 0.0:
		flick = sin(PI * clampf(_flick / flick_time, 0.0, 1.0))
	var w := smoothstep(0.0, 1.0, maxf(_pose_weight, flick))
	if w < 0.002:
		_hand_valid = false
		return
	if _ik == null:
		_ik = LimbIK.new(pose.get_skeleton())
	if not _ik.valid:
		return
	var xf := _ik.skeleton_transform()
	var unit := 1.0 / xf.basis.get_scale().x
	var shoulder := _ik.root_position(LimbIK.Limb.RIGHT_ARM)
	var target_world := _view.target
	if (_state == State.CHARGING or _state == State.CONTROLLING) and is_instance_valid(_body):
		target_world = _body.global_position
	var to := _ik.to_skeleton(target_world) - shoulder
	var dir := to.normalized() if to.length_squared() > 1.0 else Vector3(0, 0, 1)
	# Never point back through the body.
	if dir.z < 0.2:
		dir = (dir + Vector3(0, 0, 0.2 - dir.z)).normalized()
	var length := _ik.length(LimbIK.Limb.RIGHT_ARM)
	var extend := 0.86
	if flick > 0.0:
		# The flick: the arm snaps out along the aim, the hand whips down.
		var aim_s := _ik.dir_to_skeleton(_aim)
		dir = dir.lerp(aim_s + Vector3.DOWN * 0.25, flick).normalized()
		extend = 0.95
	var goal := shoulder + dir * length * extend

	# The wrist follows the object: it leads in the direction the object moves.
	var lead := Vector3.ZERO
	if is_instance_valid(_body) and _state == State.CONTROLLING:
		var v := _ik.skeleton_transform().basis.inverse() * _body.linear_velocity
		lead = (v - dir * v.dot(dir)) * 0.06 / unit
	var t := Time.get_ticks_msec() * 0.001
	var sway := Vector3(sin(t * 1.3), sin(t * 1.7 + 1.0), 0.0) * 0.04
	if _state == State.CHARGING:
		sway += Vector3(sin(t * 31.0), sin(t * 37.0), 0.0) * 0.015 * _charge
	var fingers := (dir + lead + sway).normalized()
	var palm := Vector3.DOWN - fingers * fingers.dot(Vector3.DOWN)
	palm = palm.normalized().lerp(Vector3(1, 0, 0), 0.35).normalized()
	var turned := _ik.reach(pose, LimbIK.Limb.RIGHT_ARM, goal, Vector3(-0.6, -1.0, -0.2), w, fingers, palm)
	# Index and middle point along the line; ring and little finger fold in.
	var curls := [4.0, 10.0, 70.0, 80.0, 25.0]
	if _state == State.CHARGING or _state == State.REACHING:
		curls = [-6.0, -4.0, 8.0, 12.0, 5.0]
	_ik.curl_fingers(pose, 1, turned, curls, w)
	_hand_world = xf * (goal + fingers * 0.1 * unit)
	_hand_dir = (xf.basis * fingers).normalized()
	_hand_valid = true

	# The other arm comes up a little for balance; eyes on the object.
	pose.add_rotation("LeftArm", Vector3.RIGHT, -25.0 * w)
	pose.add_rotation("LeftArm", Vector3.BACK, 12.0 * w)
	pose.add_rotation("LeftForeArm", Vector3.RIGHT, -35.0 * w)
	var pitch := rad_to_deg(asin(clampf(dir.y, -1.0, 1.0)))
	pose.add_rotation("Neck", Vector3.RIGHT, -pitch * 0.35 * w)
	pose.add_rotation("Head", Vector3.RIGHT, -pitch * 0.3 * w)
	pose.add_rotation("Spine2", Vector3.UP, -10.0 * w)
	pose.add_crouch(6.0 * w)
