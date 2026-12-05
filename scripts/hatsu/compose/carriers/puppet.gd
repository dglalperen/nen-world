extends BtCarrier
## The Puppet carrier (Possession): the user's will forced into another body
## through a medium, one they have marked (NenEffects.is_marked_by) or one
## they touched with a blow in the last few seconds. While the move is held
## the body moves as the user steers it (the movement input, relative to the
## camera) and the user stands still, puppeteering: both hands up before the
## chest, wrists dropped, fingers working, a thread of aura from every
## fingertip to the body's head, shoulders, hands and knees.
##
## - Dummies and the sparring partner are steered through NenEffects
##   ("compel" with a desired motion). A Nen user fights it with its own aura:
##   the threads strain and shake while its Ten (or Ren) pushes back, and if
##   it pushes harder than the will for long enough the threads snap.
## - Loose props are taken bodily: lifted a little off the ground and walked
##   where the hands say, as heavy as the will can carry.
## - Every DWELL_EVERY it is a lasting contact on the body (dwell grows), so
##   drains, binds and compels build while it is held.
## - Nothing of yours in reach: the threads lash out and fall slack.
## - Threads, shroud and the property's detail are the ability's colour
##   (aura_tint()); the cast flash between the raised hands is the tell.

## Seconds the threads take to reach the body and soak it.
const LATCH_TIME := 0.32
## Seconds the threads take to snap back.
const LET_GO_TIME := 0.22
## A blow touches a body for this long (s) as a medium.
const TOUCH_WINDOW := 5.0
## Seconds between contacts while held.
const DWELL_EVERY := 0.25
## How long (s) each compel request lasts: refreshed while held.
const COMPEL_REFRESH := 0.3
## Steered speed (m/s) at full hold.
const STEER_SPEED := 3.4
## Seconds a stronger resisting aura must keep pushing before the threads snap.
const SNAP_AFTER := 1.2
## AP/s while held, and extra under a struggle.
const DRAIN := 3.0
const STRUGGLE_DRAIN := 4.0
const FINGERS := ["Index", "Middle", "Ring", "Pinky"]

enum Phase { IDLE, FIZZLE, LATCH, HOLD, LET_GO }

var _phase := Phase.IDLE
var _t := 0.0
var _target: Node3D
var _prop: RigidBody3D
var _left := 0.0
var _dwell := 0.0
var _next_touch := 0.0
var _touches := 0
var _steer := Vector3.ZERO
var _steer_shown := Vector3.ZERO
var _will := 1.0
var _resist := 0.0
var _strain := 0.0
var _hold_ratio := 1.0
var _snapped := false
var _message := ""
## Why the last use took no one ("" if it did), until cast_miss() reads it.
var _miss := ""
var _threads: Array[PuppetLineView] = []
var _shroud_view: PuppetLineView
var _detail: Node3D
var _mover := Callable(self, "_stand")
var _moving := false
var _overlay := Callable(self, "_pose_layer")
var _overlay_on := false
var _ik: LimbIK
var _pose_w := 0.0
## Fingertip ends of the threads (world), worked out in the pose layer.
var _tips: Array[Vector3] = []
var _tip_dirs: Array[Vector3] = []
var _tips_valid := false
var _rng := RandomNumberGenerator.new()


static func part_params() -> Array[Dictionary]:
	return [
		{"id": &"duration", "label": "Duration", "description": "How long a body can be held.", "cost": 12.0, "default": 0.5},
		{"id": &"force", "label": "Force", "description": "How hard the will presses: against a Nen user's own aura, and how heavy a thing can be carried.", "cost": 16.0, "default": 0.5},
		{"id": &"reach", "label": "Reach", "description": "How far away a body can be taken.", "cost": 8.0, "default": 0.5},
	]


func _ready() -> void:
	BtTouchLog.of(player)


# --- Use ---------------------------------------------------------------------------------

func _begin(_charge: float) -> void:
	if _phase == Phase.LATCH or _phase == Phase.HOLD:
		return
	_ensure_threads()
	_set_overlay(true)
	_message = ""
	_snapped = false
	_target = _find_target()
	_t = 0.0
	NenSfx.play(&"puppet_cast", player, 0.0, 0.9)
	# The tell: the colour sparks between the hands as they come up.
	cast_flash(player.global_position + Vector3.UP * 1.3 + player.visual.global_basis.z * 0.32, 0.45)
	if _target == null:
		_phase = Phase.FIZZLE
		_message = "Nothing of yours in reach: mark it or strike it first"
		_miss = "No mark to follow: mark or strike them first"
		return
	_prop = _target as RigidBody3D if not _target.is_in_group(&"strike_target") else null
	_will = potency * lerpf(0.6, 1.5, param(&"force"))
	_left = lerpf(3.0, 9.0, param(&"duration"))
	_dwell = 0.0
	_next_touch = 0.0
	_touches = 0
	_strain = 0.0
	_phase = Phase.LATCH
	_shroud_view.wrap(_target)
	if property != &"plain":
		_detail = HatsuProperty.make_detail(_target, property, 0.5, aura_tint())
	player.take_movement(_mover)
	_moving = true
	NenSfx.play(&"puppet_latch", _target, 0.0, 0.85)


func _hold(_delta: float) -> void:
	pass


func _release() -> void:
	# Set off by a blow or a hit, nothing is held down: it runs its time.
	if latched():
		return
	if _phase == Phase.LATCH or _phase == Phase.HOLD:
		_let_go()


func _tick(delta: float) -> void:
	if _phase == Phase.IDLE:
		if _overlay_on and _pose_w < 0.01:
			_set_overlay(false)
			for view in _threads:
				view.clear()
				view.set_process(false)
		return
	_t += delta
	if _target != null and not is_instance_valid(_target):
		_target = null
		_prop = null
		if _phase == Phase.LATCH or _phase == Phase.HOLD:
			_let_go()
	match _phase:
		Phase.FIZZLE:
			if _t > 0.6:
				_end()
		Phase.LATCH:
			_steer = Vector3.ZERO
			if _t >= LATCH_TIME:
				_phase = Phase.HOLD
				_t = 0.0
				player.camera_rig.add_trauma(0.08)
				NenSfx.play(&"puppet_latch", _target, -2.0, 1.15)
		Phase.HOLD:
			_step_hold(delta)
			if is_instance_valid(_target):
				HatsuSfx.carrier_loop(self, 0.5 + 0.5 * _hold_ratio, 0.95 + 0.2 * clampf(_strain, 0.0, 1.0) + 0.1 * _steer.length(), _target)
		Phase.LET_GO:
			if _t >= LET_GO_TIME:
				_end()
	_steer_shown = _steer_shown.lerp(_steer, 1.0 - exp(-8.0 * delta))
	_update_threads()


func _step_hold(delta: float) -> void:
	_left -= delta
	var input: Vector2 = player.move_input
	var wish: Vector3 = player.camera_relative(input)
	wish.y = 0.0
	_steer = wish.limit_length(1.0)
	_resist = _aura_of(_target)
	_hold_ratio = clampf(_will / (_will + _resist * 0.8), 0.15, 1.0)
	if _resist > _will:
		_strain += delta * (_resist / maxf(_will, 0.01))
	else:
		_strain = maxf(0.0, _strain - delta)
	_compel(_target, _hold_ratio, _steer)
	if _prop:
		_carry_prop(delta)
	_dwell += delta
	_next_touch -= delta
	if _next_touch <= 0.0:
		_next_touch = DWELL_EVERY
		var at := aim_point(_target)
		var dir := _steer if _steer.length_squared() > 0.01 else (at - player.global_position).normalized()
		touch(_target, at, (player.global_position - at).normalized(), dir, _hold_ratio, _dwell, _touches == 0)
		_touches += 1
	if _strain > SNAP_AFTER:
		_snapped = true
		_message = "It broke free"
		player.camera_rig.add_trauma(0.25)
		HitEffect.spawn(get_tree().current_scene, aim_point(_target), (player.global_position - _target.global_position).normalized(), 0.6, false)
		_let_go()
		return
	if _left <= 0.0 or nen.aura.reserve <= 0.0:
		_let_go()


func _let_go() -> void:
	if _phase == Phase.LET_GO:
		return
	_phase = Phase.LET_GO
	_t = 0.0
	_steer = Vector3.ZERO
	if is_instance_valid(_target):
		_compel(_target, 0.0, Vector3.ZERO)
	NenSfx.play(&"cling_snap" if _snapped else &"puppet_release", player, 0.0 if _snapped else -2.0)
	_release_body()


func _end() -> void:
	_phase = Phase.IDLE
	_release_body()
	_target = null
	_prop = null


func _release_body() -> void:
	if _moving:
		_moving = false
		player.release_movement(_mover)
	if _shroud_view:
		_shroud_view.unwrap()
	if is_instance_valid(_detail):
		_detail.queue_free()
	_detail = null


func _cancel() -> void:
	if (_phase == Phase.LATCH or _phase == Phase.HOLD) and is_instance_valid(_target):
		_compel(_target, 0.0, Vector3.ZERO)
	_phase = Phase.IDLE
	_release_body()
	_target = null
	_prop = null
	_pose_w = 0.0
	_tips_valid = false
	for view in _threads:
		view.clear()
		view.set_process(false)
	_set_overlay(false)


func _is_active() -> bool:
	return _phase != Phase.IDLE


func drain_per_second() -> float:
	if _phase != Phase.HOLD:
		return 0.0
	return DRAIN * lerpf(0.7, 1.4, param(&"force")) + STRUGGLE_DRAIN * clampf(_resist / maxf(_will, 0.01) - 0.5, 0.0, 1.5)


func _status_text() -> String:
	match _phase:
		Phase.FIZZLE:
			return _message
		Phase.LATCH:
			return "Taking hold of %s" % _name_of(_target)
		Phase.HOLD:
			var line := "Possessing %s · %.1f s" % [_name_of(_target), maxf(_left, 0.0)]
			if _resist > _will * 0.7:
				line += " · it fights back"
			return line
		Phase.LET_GO:
			return _message if not _message.is_empty() else "Letting go"
	return "Press to take over a body you have marked or just struck" if _message.is_empty() else _message


## No marked or freshly struck body in reach when it was used, once ("" otherwise).
func cast_miss() -> String:
	var why := _miss
	_miss = ""
	return why


## The body under control (null if none), for tests.
func controlled() -> Node3D:
	return _target if _phase == Phase.HOLD or _phase == Phase.LATCH else null


# --- Targets ------------------------------------------------------------------------------

## The body to take: one marked or freshly touched, in reach, nearest the aim.
func _find_target() -> Node3D:
	var reach_m := lerpf(6.0, 16.0, param(&"reach"))
	var candidates: Array[Node3D] = []
	var cue := trigger_target()
	if cue:
		candidates.append(cue)
	for node in BtTouchLog.of(player).recent(TOUCH_WINDOW):
		if not candidates.has(node):
			candidates.append(node)
	for node in get_tree().get_nodes_in_group(&"strike_target"):
		var body := node as Node3D
		if body and not candidates.has(body):
			var fx := NenEffects.find(body)
			if fx and fx.is_marked_by(player):
				candidates.append(body)
	var look := HatsuCarrier.user_look(player)
	var chest := player.global_position + Vector3.UP * 1.3
	var best: Node3D = null
	var best_score := INF
	for body in candidates:
		if body == player or not is_instance_valid(body) or not body.is_inside_tree():
			continue
		var to := aim_point(body) - chest
		var d := to.length()
		if d > reach_m:
			continue
		var angle := rad_to_deg(look.angle_to(to)) if d > 0.01 else 0.0
		var score := angle + d * 2.0
		if score < best_score:
			best_score = score
			best = body
	return best


## How hard a body's own aura pushes back (its Ten, more under Ren, none in Zetsu).
func _aura_of(body: Node3D) -> float:
	if body == null or not body.has_method("get_aura_state"):
		return 0.0
	var aura := body.call("get_aura_state") as AuraState
	if aura == null or aura.mode == AuraState.Mode.ZETSU or aura.mode == AuraState.Mode.DORMANT:
		return 0.0
	return clampf(aura.intensity, 0.0, 4.0)


## Steers the body through its NenEffects: `direction` on the ground (zero
## holds it where it stands), `strength` 0..1 how much of its own will is
## overridden (0 lets go).
func _compel(body: Node3D, strength: float, direction: Vector3) -> void:
	if strength <= 0.0:
		var existing := NenEffects.find(body)
		if existing:
			existing.release_compel()
		return
	NenEffects.of(body).set_compel(direction, strength, player, COMPEL_REFRESH)


## A loose prop is lifted a hand's breadth and dangles on its threads (its
## walking is NenEffects' compel); as heavy as the will can carry.
func _carry_prop(_delta: float) -> void:
	var body := _prop
	body.sleeping = false
	var lift_mass := lerpf(30.0, 90.0, param(&"force")) * minf(potency, 1.5)
	var carry := clampf(lift_mass / maxf(body.mass, 0.1), 0.0, 1.0)
	var g := ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) as float * body.gravity_scale
	var ground := _ground_under(body.global_position)
	var hover := ground + 0.45 + 0.05 * sin(Time.get_ticks_msec() * 0.003)
	var lift := ((hover - body.global_position.y) * 40.0 - body.linear_velocity.y * 9.0) * carry
	var force := Vector3.UP * (lift + g * carry) * body.mass
	body.apply_central_force(force.limit_length(lift_mass * g * 2.0))
	body.apply_torque(-body.angular_velocity * body.mass * 0.4)


func _ground_under(at: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.1, at + Vector3.DOWN * 6.0, 1)
	query.exclude = [_prop.get_rid(), player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return (hit.position as Vector3).y if not hit.is_empty() else at.y - 0.5


func _name_of(body: Node3D) -> String:
	if body == null:
		return "nothing"
	if body is SparringPartner:
		return "the partner"
	if body is TrainingDummy:
		return "the dummy"
	return "the %d kg object" % int((body as RigidBody3D).mass) if body is RigidBody3D else String(body.name)


# --- The user's body -----------------------------------------------------------------------

## Movement override while puppeteering: rooted, turned toward the body.
func _stand(delta: float) -> void:
	var p: Player = player
	var v := p.velocity
	v.x = move_toward(v.x, 0.0, 30.0 * delta)
	v.z = move_toward(v.z, 0.0, 30.0 * delta)
	if not p.is_on_floor():
		v.y -= p.fall_gravity * delta
	else:
		v.y = -0.5
	p.velocity = v
	p.move_and_slide()
	var look_at := aim_point(_target) if is_instance_valid(_target) else p.global_position + p.visual.global_basis.z
	var to := look_at - p.global_position
	if Vector2(to.x, to.z).length_squared() > 0.01:
		p.face(lerp_angle(p.visual.rotation.y, atan2(to.x, to.z), 1.0 - exp(-10.0 * delta)))


# --- Look ----------------------------------------------------------------------------------

func _ensure_threads() -> void:
	if not _threads.is_empty():
		return
	for i in 8:
		var view := PuppetLineView.new()
		view.tint = aura_tint()
		add_child(view)
		view.set_process(false)
		_threads.append(view)
		_tips.append(Vector3.ZERO)
		_tip_dirs.append(Vector3.FORWARD)
	_shroud_view = _threads[0]
	for view in _threads:
		HatsuProperty.dress(view.get("_line_material"), property, aura_tint())
	if concealment > 0.0 or HatsuProperty.visibility(property) < 0.999:
		on_concealment_changed()


## Where each thread ties on, in the body's frame: head, shoulder, hand, knee
## per side (a prop: its upper corners and middle).
func _anchors() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if _target == null or not is_instance_valid(_target):
		return out
	var xf := _target.global_transform
	var flat := Basis(Vector3.UP, xf.basis.get_euler().y)
	if _prop:
		var r := 0.25
		for mesh in _prop.find_children("*", "MeshInstance3D", true, false):
			r = maxf(0.2, (mesh as MeshInstance3D).get_aabb().size.length() * 0.3)
			break
		var c := _prop.global_position
		for side in 2:
			var s := 1.0 if side == 0 else -1.0
			out.append(c + flat * Vector3(s * r * 0.5, r, r * 0.5))
			out.append(c + flat * Vector3(s * r, r * 0.6, -r * 0.3))
			out.append(c + flat * Vector3(s * r * 0.8, 0.0, r * 0.8))
			out.append(c + flat * Vector3(s * r * 0.4, -r * 0.4, 0.0))
		return out
	var base := _target.global_position
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		out.append(base + flat * Vector3(s * 0.06, 1.74, 0.02))
		out.append(base + flat * Vector3(s * 0.2, 1.45, 0.0))
		out.append(base + flat * Vector3(s * 0.36, 1.0, 0.08))
		out.append(base + flat * Vector3(s * 0.13, 0.5, 0.08))
	return out


func _update_threads() -> void:
	var reach := 0.0
	var flow := 0.2
	var flash := 0.0
	match _phase:
		Phase.FIZZLE:
			reach = BtPose.bump(_t / 0.6)
			flow = 0.6
		Phase.LATCH:
			reach = BtPose.ease_out(_t / LATCH_TIME)
			flow = 1.0
			flash = clampf(_t / LATCH_TIME, 0.0, 1.0) * 0.5
		Phase.HOLD:
			reach = 1.0
			flow = 0.25 + 0.5 * clampf(_resist / maxf(_will, 0.01), 0.0, 1.0)
		Phase.LET_GO:
			reach = 1.0 - clampf(_t / LET_GO_TIME, 0.0, 1.0)
			flash = (1.0 - clampf(_t / LET_GO_TIME, 0.0, 1.0)) * (1.0 if _snapped else 0.3)
	var anchors := _anchors()
	var strain := clampf(_resist / maxf(_will, 0.01), 0.0, 1.6)
	# The threads are under the carrier: BtCarrier._fade_tree already fades them
	# (instance transparency). The shroud sits on the target's body, outside
	# the carrier, so only it takes the visibility here.
	var vis := visibility()
	var shown_strength := 0.6 + 0.4 * minf(potency, 1.2)
	var velocity := _prop.linear_velocity if _prop else _steer_shown * STEER_SPEED
	for i in _threads.size():
		var view := _threads[i]
		view.set_process(_tips_valid and reach > 0.005)
		if not _tips_valid:
			continue
		view.hand = _tips[i]
		view.hand_direction = _tip_dirs[i]
		var end: Vector3
		if anchors.size() == _threads.size():
			end = anchors[i]
		else:
			# Nothing taken: the threads lash out along the aim and fall slack.
			var look := HatsuCarrier.user_look(player)
			end = _tips[i] + (look + Vector3.DOWN * 0.25 * float(i % 4)).normalized() * (3.0 + 0.3 * float(i))
		if strain > 0.3 and _phase == Phase.HOLD:
			end += Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 0.025 * strain
		view.target = end
		view.target_velocity = velocity
		view.reach = reach
		view.strength = shown_strength
		view.flow = flow
		view.flash = flash
	if _shroud_view:
		var shroud := 0.0
		if _phase == Phase.LATCH:
			shroud = clampf(_t / LATCH_TIME, 0.0, 1.0)
		elif _phase == Phase.HOLD:
			shroud = 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.006)
		_shroud_view.set_shroud(shroud * 0.8 * shown_strength * vis, flash)


func _set_overlay(on: bool) -> void:
	if on == _overlay_on:
		return
	_overlay_on = on
	if on:
		player.animator.pose.add_overlay(_overlay)
	else:
		player.animator.pose.remove_overlay(_overlay)


func _exit_tree() -> void:
	_set_overlay(false)
	if _moving and is_instance_valid(player):
		player.release_movement(_mover)


## ProceduralPose overlay: the puppeteer. Both hands up before the chest,
## wrists dropped and fingers working the threads; the hands lean the way
## the body is steered (the near hand pulls, the other gives), tremble when
## a strong aura fights back, and fly out with the threads as they latch.
## Skeleton space: +X the character's left, +Y up, +Z forward.
func _pose_layer(pose: ProceduralPose, delta: float) -> void:
	var on := _phase != Phase.IDLE
	_pose_w = lerpf(_pose_w, 1.0 if on else 0.0, 1.0 - exp(-(12.0 if on else 6.0) * delta))
	var w := smoothstep(0.0, 1.0, _pose_w)
	if w < 0.002:
		_tips_valid = false
		return
	if _ik == null:
		_ik = LimbIK.new(pose.get_skeleton())
	if not _ik.valid:
		return
	# The fighting stance lingers after the blow that marked the body (its
	# arm IK runs after the overlays): hand the arms over to the threads.
	for side in 2:
		var held: CombatPose.Arm = pose._frame.arms[side]
		held.weight *= 1.0 - w
	var xf := _ik.skeleton_transform()
	var unit := 1.0 / xf.basis.get_scale().x
	var t := Time.get_ticks_msec() * 0.001
	var strain := clampf(_resist / maxf(_will, 0.01), 0.0, 1.6) if _phase == Phase.HOLD else 0.0
	var steer_s := _ik.dir_to_skeleton(_steer_shown) * _steer_shown.length() if _steer_shown.length_squared() > 1e-4 else Vector3.ZERO
	# The cast: hands thrown forward as the threads fly, then drawn back to hold.
	var thrust := 0.0
	if _phase == Phase.LATCH:
		thrust = BtPose.bump(_t / LATCH_TIME)
	elif _phase == Phase.FIZZLE:
		thrust = BtPose.bump(_t / 0.6)
	var flick := BtPose.bump(_t / LET_GO_TIME) if _phase == Phase.LET_GO else 0.0
	var shake := Vector3(sin(t * 41.0), sin(t * 53.0 + 1.0), sin(t * 37.0 + 2.0)) * 0.012 * unit * strain
	# Body: leaning into the work, knees soft, eyes on the body.
	pose.add_rotation("Spine1", Vector3.RIGHT, 4.0 * w + 4.0 * thrust)
	pose.add_rotation("Spine2", Vector3.RIGHT, 3.0 * w + 3.0 * strain)
	pose.add_crouch(8.0 * w + 6.0 * strain)
	if is_instance_valid(_target):
		var to := _ik.to_skeleton(aim_point(_target)) - _ik.to_skeleton(player.global_position + Vector3.UP * 1.6)
		var pitch := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
		pose.add_rotation("Neck", Vector3.RIGHT, -pitch * 0.35 * w)
		pose.add_rotation("Head", Vector3.RIGHT, -pitch * 0.35 * w)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var limb := LimbIK.Limb.LEFT_ARM if side == 0 else LimbIK.Limb.RIGHT_ARM
		var shoulder := _ik.root_position(limb)
		# Steering: the hand on the side steered toward pulls in and up, the
		# other gives; forward tips both out and down, back draws both in.
		var lateral := steer_s.x * s
		var goal := shoulder + Vector3(-s * 0.1, -0.12 + 0.05 * lateral, 0.36 + 0.05 * thrust - 0.03 * flick) * unit
		goal += Vector3(steer_s.x * 0.06, -steer_s.z * 0.03, steer_s.z * 0.08) * unit
		goal += Vector3(0.0, 0.035 * lateral, -0.04 * maxf(lateral, 0.0)) * unit
		goal += Vector3(0.0, 0.03 * thrust, 0.12 * thrust) * unit + shake
		goal.y += sin(t * 2.2 + float(side)) * 0.008 * unit
		# Wrist dropped: fingers point down and forward, palms down; tipped
		# further down as the body is driven forward.
		var tip := 0.55 + 0.25 * maxf(steer_s.z, 0.0) - 0.25 * maxf(-steer_s.z, 0.0) - 0.4 * thrust
		var fingers := Vector3(-s * 0.15, -tip, 1.0 - 0.3 * tip).normalized()
		var palm := Vector3(s * 0.15, -1.0, -0.2).normalized()
		var turned := _ik.reach(pose, limb, goal, Vector3(s * 0.9, -1.0, -0.3), w, fingers, palm)
		# Fingers working the threads, each on its own phase; the steered
		# side's fingers curl in harder.
		var curls: Array = []
		for f in 4:
			var pluck := sin(t * (3.1 + 0.7 * f) + f * 1.7 + side * 0.9) * 9.0
			curls.append(18.0 + 8.0 * f + pluck + 22.0 * maxf(lateral, 0.0) + 10.0 * strain - 35.0 * thrust - 30.0 * flick)
		curls.append(10.0 - 10.0 * thrust)
		_ik.curl_fingers(pose, side, turned, curls, w)
		# Thread ends: just past each fingertip, across the knuckle line.
		var fingers_w := (xf.basis * fingers).normalized()
		var across := (xf.basis * Vector3(1, 0, 0)).normalized()
		for f in 4:
			var i := side * 4 + f
			var spread := (float(f) - 1.5) * 0.022 * s
			_tips[i] = xf * goal + fingers_w * (0.17 - 0.012 * absf(float(f) - 1.0)) + across * spread
			_tip_dirs[i] = fingers_w
	_tips_valid = true
