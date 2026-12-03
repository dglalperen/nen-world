extends RefCounted
## Visual and behavioural check of the shaping techniques: Transmutation
## (Cling), Conjuration (conjured slab) and Manipulation (puppet line). Run with
##   godot --path . -- --autotest=<dir> --suite=hatsu_shape
## Optional: --only=cling,slab,puppet to run a subset.

const T := NenType.Type

var t
var nen: NenController
var rig: CameraRig


func run(test) -> void:
	t = test
	nen = t.player.nen
	nen.read_input = false
	rig = t.player.camera_rig
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.get_slice("=", 1)
	if only == "" or "cling" in only:
		await _cling()
	if only == "" or "slab" in only:
		await _slab()
	if only == "" or "puppet" in only:
		await _puppet()
	nen.hatsu_release()
	nen.read_input = true
	nen.set_nen_type(T.ENHANCER)


func _refill() -> void:
	nen.aura.reserve = nen.aura.stats.reserve_max


func _state(label: String) -> void:
	var p: Player = t.player
	var h := nen.hatsu
	t.log_line("%s: pos=(%.2f, %.2f, %.2f) v=(%.2f, %.2f, %.2f) active=%s status='%s' AP=%.1f" % [label,
		p.global_position.x, p.global_position.y, p.global_position.z,
		p.velocity.x, p.velocity.y, p.velocity.z,
		h.is_active() if h else false, h.status_text() if h else "", nen.aura.reserve])


func _release_moves() -> void:
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "jump", "sprint"]:
		Input.action_release(action)


# --- Cling ---------------------------------------------------------------------

func _cling() -> void:
	var p: Player = t.player
	nen.set_nen_type(T.TRANSMUTER)
	nen.select_hatsu(T.TRANSMUTER)
	_refill()

	# The long wall at z = 22 (face at z = 21.5), approached from the south.
	p.teleport(Vector3(0, 0, 18.8), 0.0)
	rig.set_view(PI + 0.35, deg_to_rad(-8))
	rig.distance = 4.0
	await t.wait(0.4)
	Input.action_press("move_forward")
	await t.wait(0.5)
	await t.shot("c01_approach")
	nen.hatsu_press()
	await t.wait(0.1)
	_state("cling grabbed")
	await t.wait(0.25)
	await t.shot("c02_stuck")
	await t.wait(0.45)
	await t.shot("c03_crawl_up")
	_state("cling crawling up")
	Input.action_release("move_forward")
	await t.wait(0.6)
	await t.shot("c03b_resting")
	rig.set_view(PI + 1.25, deg_to_rad(-5))
	rig.distance = 3.0
	await t.wait(0.4)
	await t.shot("c03c_resting_side")
	rig.set_view(PI + 0.5, deg_to_rad(-10))
	rig.distance = 4.0
	Input.action_press("move_right")
	await t.wait(0.45)
	await t.shot("c04_crawl_side")
	await t.wait(0.35)
	await t.shot("c04a_crawl_side_later")
	_state("cling crawling sideways")
	Input.action_release("move_right")
	rig.set_view(PI + 0.25, deg_to_rad(-6))
	rig.distance = 2.2
	Input.action_press("move_left")
	await t.wait(0.55)
	await t.shot("c04c_hands_close")
	Input.action_release("move_left")
	rig.set_view(PI + 1.35, deg_to_rad(-8))
	rig.distance = 3.0
	Input.action_press("move_back")
	await t.wait(0.4)
	await t.shot("c04b_crawl_down_side_view")
	Input.action_release("move_back")
	rig.set_view(PI + 0.7, deg_to_rad(-12))
	rig.distance = 4.5
	await t.wait(0.4)
	# Kick off the wall.
	Input.action_press("jump")
	await t.wait(0.1)
	await t.shot("c05_walljump")
	_state("wall jump")
	await t.wait(0.22)
	await t.shot("c05b_walljump_air")
	Input.action_release("jump")
	nen.hatsu_release()
	await t.wait(1.0)
	_state("after wall jump")

	# Up the 4 m wall and over the top.
	_refill()
	p.teleport(Vector3(-4, 0, 21.1), 0.0)
	rig.set_view(PI + 0.4, deg_to_rad(-12))
	await t.wait(0.3)
	Input.action_press("move_forward")
	nen.hatsu_press()
	await t.wait_until(func() -> bool: return p.ledge.is_busy(), 5.0)
	_state("cling at the top")
	await t.shot("c06_at_top")
	await t.wait(0.25)
	await t.shot("c06b_pulling_up")
	Input.action_release("move_forward")
	await t.wait(0.5)
	await t.shot("c06c_on_top")
	_state("cling on top")
	nen.hatsu_release()
	await t.wait(0.3)

	# The 55° ramp (x = 19.5): too steep to walk, fine to crawl.
	_refill()
	p.teleport(Vector3(19.5, 0, -2.6), PI)
	rig.set_view(0.0, deg_to_rad(-10))
	await t.wait(0.3)
	Input.action_press("move_forward")
	await t.wait(0.3)
	nen.hatsu_press()
	await t.wait(1.3)
	_state("cling on 55 ramp")
	Input.action_release("move_forward")
	rig.set_view(1.2, deg_to_rad(-10))
	await t.wait(0.5)
	await t.shot("c07_ramp55")
	nen.hatsu_release()
	await t.wait(0.8)

	# A Manipulator trying Cling: 40% power, the grip can't hold the weight.
	nen.set_nen_type(T.MANIPULATOR)
	nen.select_hatsu(T.TRANSMUTER)
	_refill()
	p.teleport(Vector3(5, 0, 21.0), 0.0)
	rig.set_view(PI + 0.5, deg_to_rad(-8))
	await t.wait(0.3)
	Input.action_press("move_forward")
	nen.hatsu_press()
	await t.wait(1.2)
	Input.action_release("move_forward")
	_state("low power, climbed")
	var y0 := p.global_position.y
	await t.wait(0.8)
	await t.shot("c08_low_power_slipping")
	_state("low power, slipping")
	t.log_line("low power slid %.2f m in 0.8 s" % (y0 - p.global_position.y))
	nen.hatsu_release()
	_release_moves()
	await t.wait(0.8)
	nen.set_nen_type(T.TRANSMUTER)


func _slab() -> void:
	var p: Player = t.player
	nen.set_nen_type(T.CONJURER)
	nen.select_hatsu(T.CONJURER)
	_refill()
	var conj = nen.hatsu

	# A step on the open ground, the long wall (z = 21.5) further ahead.
	p.teleport(Vector3(-6, 0, 13.5), 0.0)
	rig.set_view(PI, deg_to_rad(-30))
	rig.distance = 4.0
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.6)
	await t.shot("s01_preview_step")
	_state("slab shaping")
	t.log_line("plan: kind=%d size=%s valid=%s at=%s" % [conj.plan().kind, conj.plan().size, conj.plan().valid, conj.plan().xform.origin])
	nen.hatsu_release()
	rig.set_view(PI + 0.75, deg_to_rad(-16))
	await t.wait(0.12)
	await t.shot("s02_materialising")
	await t.wait(0.18)
	await t.shot("s02b_materialising_later")
	await t.wait(0.5)
	await t.shot("s03_solid")
	_state("slab made")
	var step: ConjuredSlab = conj.slabs()[0] if not conj.slabs().is_empty() else null
	t.log_line("slabs=%d step top=%.2f" % [conj.slabs().size(), step.global_position.y + step.size.y * 0.5 if step else -1.0])

	# Walk up and stand on it.
	rig.set_view(PI, deg_to_rad(-15))
	Input.action_press("move_forward")
	await t.wait(0.2)
	Input.action_press("jump")
	await t.wait(0.15)
	Input.action_release("jump")
	await t.wait_until(func() -> bool: return p.is_on_floor() and p.global_position.y > 0.5, 1.5)
	Input.action_release("move_forward")
	await t.wait(0.4)
	rig.set_view(PI + 0.9, deg_to_rad(-12))
	await t.wait(0.3)
	await t.shot("s04_standing_on_it")
	_state("standing on the step")

	# A shelf out of the long wall, 5 m ahead.
	rig.set_view(PI, deg_to_rad(-2))
	await t.wait(0.3)
	nen.hatsu_press()
	await t.wait(0.5)
	await t.shot("s05_preview_shelf")
	t.log_line("plan: kind=%d valid=%s at=%s" % [conj.plan().kind, conj.plan().valid, conj.plan().xform.origin])
	nen.hatsu_release()
	await t.wait(0.9)
	rig.set_view(PI + 0.6, deg_to_rad(-8))
	await t.wait(0.3)
	await t.shot("s06_shelf")

	# A free-standing wall in open air: the third, so the oldest (the step) goes.
	rig.set_view(PI - 1.3, deg_to_rad(2))
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(0.5)
	await t.shot("s07_preview_wall")
	t.log_line("plan: kind=%d valid=%s at=%s" % [conj.plan().kind, conj.plan().valid, conj.plan().xform.origin])
	nen.hatsu_release()
	await t.wait(0.3)
	rig.set_view(PI - 0.4, deg_to_rad(-12))
	rig.distance = 6.0
	await t.wait(0.25)
	await t.shot("s08_wall_and_oldest_dissolving")
	_state("three made")
	t.log_line("standing slabs=%d" % conj.slabs().size())
	_refill()
	await t.wait_until(func() -> bool: return conj.slabs().size() < 2, 10.0)
	await t.wait(0.3)
	await t.shot("s09_dissolving")
	await t.wait(2.5)
	t.log_line("after lifetime: standing slabs=%d nodes=%d" % [conj.slabs().size(),
		t.get_tree().get_nodes_in_group("conjured_slab").size()])
	rig.distance = 4.0


func _puppet() -> void:
	var p: Player = t.player
	nen.set_nen_type(T.MANIPULATOR)
	nen.select_hatsu(T.MANIPULATOR)
	_refill()
	var puppet = nen.hatsu
	var crates := _crates()
	# Aim is scripted (aim_override) so the camera can look from the side.

	# A light crate from the grid (x = -16, z = -4), the pyramid behind it.
	var crate := _crate_near(crates, Vector3(-13.6, 0.25, -1.6))
	p.teleport(Vector3(-13.0, 0, 3.4), PI)
	rig.set_view(0.75, deg_to_rad(-12))
	rig.distance = 4.5
	await t.wait(0.4)
	puppet.aim_override = crate.global_position
	nen.hatsu_press()
	await t.wait(0.12)
	await t.shot("p01_line_reaching")
	await t.wait(0.28)
	await t.shot("p02_charging")
	_state("puppet charging")
	await t.wait_until(func() -> bool: return puppet.is_controlling(), 1.5)
	puppet.aim_override = Vector3(-13.4, 1.5, -1.0)
	await t.wait(1.0)
	await t.shot("p03_floating")
	_state("puppet floating")
	t.log_line("crate at %s v=%.2f" % [crate.global_position, crate.linear_velocity.length()])
	puppet.aim_override = Vector3(-16.0, 1.4, -0.4)
	await t.wait(0.35)
	await t.shot("p04_swinging")
	await t.wait(0.6)
	# Hurl it into the pyramid of crates (base at x = -16, z = -10).
	var pyramid := crates.filter(func(c: RigidBody3D) -> bool: return c.global_position.z < -9.0)
	var before := _positions(pyramid)
	puppet.aim_override = Vector3(-15.1, 0.9, -10.0)
	rig.set_view(1.1, deg_to_rad(-14))
	rig.distance = 6.0
	await t.wait(0.4)
	nen.hatsu_release()
	await t.wait(0.1)
	await t.shot("p05_thrown")
	await t.wait(0.45)
	await t.shot("p06_into_the_pyramid")
	await t.wait(0.8)
	t.log_line("pyramid crates moved: %d of %d" % [_moved(pyramid, before), pyramid.size()])
	_state("after the throw")

	# A crate set down near the first dummy (10.5, 0, 8), thrown into it.
	_refill()
	var dummy := t.get_tree().current_scene.find_child("Dummy1", true, false) as TrainingDummy
	var ammo := _crate_near(crates, Vector3(-16, 0.25, -4))
	p.teleport(Vector3(8.6, 0, 1.6), 0.0)
	ammo.global_position = Vector3(8.0, 0.25, 4.0)
	ammo.linear_velocity = Vector3.ZERO
	ammo.angular_velocity = Vector3.ZERO
	rig.set_view(-2.45, deg_to_rad(-12))
	rig.distance = 4.5
	await t.wait(0.4)
	puppet.aim_override = ammo.global_position
	nen.hatsu_press()
	await t.wait_until(func() -> bool: return puppet.is_controlling(), 1.5)
	puppet.aim_override = dummy.global_position + Vector3.UP * 1.25
	await t.wait(1.0)
	await t.shot("p07_aiming_at_dummy")
	_state("puppet aiming")
	var hits_before: int = puppet.hits()
	nen.hatsu_release()
	await t.wait_until(func() -> bool: return puppet.hits() > hits_before, 1.5)
	await t.wait(0.05)
	await t.shot("p08_dummy_hit")
	var result: DamageModel.Result = dummy.last_result
	t.log_line("dummy hits=%d damage=%.1f status='%s'" % [puppet.hits() - hits_before,
		result.damage if result else -1.0, puppet.status_text()])
	await t.wait(0.6)

	# The 400 kg block: more than can be lifted, it only strains.
	_refill()
	var block := _crate_near(crates, Vector3(-11.5, 0.75, -7))
	p.teleport(Vector3(-9.0, 0, -4.0), PI)
	rig.set_view(1.3, deg_to_rad(-10))
	await t.wait(0.4)
	puppet.aim_override = block.global_position
	nen.hatsu_press()
	await t.wait_until(func() -> bool: return puppet.is_controlling(), 1.5)
	puppet.aim_override = block.global_position + Vector3.UP * 1.5
	await t.wait(1.0)
	await t.shot("p09_too_heavy")
	_state("puppet heavy")
	t.log_line("block y=%.2f" % block.global_position.y)
	nen.hatsu_release()
	await t.wait(0.5)
	puppet.aim_override = Vector3.INF
	rig.distance = 4.0
	_state("puppet done")


## The loose bodies in the scene (crates, balls).
func _crates() -> Array:
	return t.get_tree().current_scene.find_children("*", "RigidBody3D", true, false)


func _crate_near(bodies: Array, point: Vector3) -> RigidBody3D:
	var best: RigidBody3D = null
	for body: RigidBody3D in bodies:
		if best == null or body.global_position.distance_to(point) < best.global_position.distance_to(point):
			best = body
	return best


func _positions(bodies: Array) -> Array:
	return bodies.map(func(b: RigidBody3D) -> Vector3: return b.global_position)


func _moved(bodies: Array, before: Array) -> int:
	var count := 0
	for i in bodies.size():
		if (bodies[i] as RigidBody3D).global_position.distance_to(before[i]) > 0.15:
			count += 1
	return count
