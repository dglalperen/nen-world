extends RefCounted
## Playtest for the body-side Hatsu: Enhancement's Surge, Emission's Aura Shot
## and Specialization's Foresight. Drives each through NenController's code
## controls and screenshots the moments that matter: the surge coming on,
## sprinting and landing in it, a 60% Surge, the ball gathering (partial, full),
## the throw, the ball in flight, impacts on a dummy and on a wall, and
## Foresight's preview of a dummy's next guard.

const T := NenType.Type

var t
var player: Player
var nen: NenController
var rig: CameraRig


func run(t_) -> void:
	t = t_
	player = t.player
	nen = player.nen
	rig = player.camera_rig
	for dummy: TrainingDummy in _dummies():
		dummy.hit_taken.connect(func(r: DamageModel.Result) -> void:
			t.log_line("dummy %s hit: %.1f dmg, attacker %.2f vs %.2f (%s)" % [dummy.name, r.damage,
				r.attacker_density, r.defender_density, AuraFlow.REGION_NAMES.get(r.region, "?")]))
	await _surge()
	await _aura_shot()
	await _foresight()
	nen.set_nen_type(T.ENHANCER)
	await t.wait(0.3)


# --- Enhancement: Surge --------------------------------------------------------

func _surge() -> void:
	_refill()
	nen.set_nen_type(T.ENHANCER)
	nen.select_hatsu(T.ENHANCER)
	player.teleport(Vector3(0, 0, 6), PI)
	rig.set_view(deg_to_rad(155), deg_to_rad(-8))
	rig.distance = 3.4
	await t.wait(1.0)
	await t.shot("h01_surge_idle")
	nen.hatsu_press()
	await t.wait(0.1)
	await t.shot("h02_surge_onset")
	await t.wait(0.7)
	_log_body("surging")
	await t.shot("h03_surging")
	rig.set_view(deg_to_rad(95), deg_to_rad(-6))
	await t.wait(0.3)
	await t.shot("h04_surging_side")

	# Sprint and jump in a surge: dust at the feet, a shock on landing.
	# (A teleport cancels techniques, so the surge is taken up again.)
	# Run across the view (camera looks along -Z, the player runs to +X).
	player.teleport(Vector3(-11, 0, 14), PI / 2.0)
	nen.hatsu_release()
	nen.hatsu_press()
	rig.set_view(deg_to_rad(-12), deg_to_rad(-10))
	rig.distance = 5.0
	Input.action_press("move_right")
	Input.action_press("sprint")
	await t.wait(0.9)
	t.log_line("sprint speed %.2f (x%.2f)" % [player.planar_velocity.length(), nen.speed_multiplier])
	var surge_visual := nen.hatsu.find_child("*", false, false) as SurgeVisual
	await t.shot("h05_surge_sprint")
	await t.wait(0.4)
	await t.shot("h05b_surge_sprint_dust")
	Input.action_press("jump")
	await t.wait_until(func() -> bool: return not player.is_on_floor(), 1.0)
	var peak := player.global_position.y
	while not player.is_on_floor():
		peak = maxf(peak, player.global_position.y)
		await player.get_tree().physics_frame
	Input.action_release("jump")
	t.log_line("surge jump peak %.2f m, footfalls %d" % [peak, surge_visual.footfall_count if surge_visual else -1])
	await t.wait(0.05)
	await t.shot("h06_surge_land_shock")
	await t.wait(0.12)
	await t.shot("h06b_surge_land_shock_later")
	Input.action_release("sprint")
	Input.action_release("move_right")
	await t.wait(0.5)
	nen.hatsu_release()
	await t.wait(0.25)
	await t.shot("h07_surge_easing")
	await t.wait(0.6)

	# A Conjurer trying Enhancement: two steps round the hexagon, 60%.
	_refill()
	nen.set_nen_type(T.CONJURER)
	nen.select_hatsu(T.ENHANCER)
	player.teleport(Vector3(0, 0, 6), PI)
	rig.set_view(deg_to_rad(155), deg_to_rad(-8))
	rig.distance = 3.4
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.8)
	_log_body("conjurer surging")
	await t.shot("h08_conjurer_surge_60")
	nen.hatsu_release()
	await t.wait(0.8)


# --- Emission: Aura Shot ---------------------------------------------------------

func _aura_shot() -> void:
	_refill()
	nen.set_nen_type(T.EMITTER)
	nen.select_hatsu(T.EMITTER)
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 6.0)
	await t.wait(0.6)
	nen.hatsu_press()
	await t.wait(0.35)
	t.log_line("gather partial: %s AP=%.0f" % [nen.hatsu.status_text(), nen.aura.reserve])
	await _frozen_shot("e01_gather_partial", facing + deg_to_rad(30), -6.0)
	await t.wait_until(func() -> bool: return nen.hatsu.charge >= 1.0, 3.0)
	await t.wait(0.2)
	t.log_line("gather full: %s AP=%.0f" % [nen.hatsu.status_text(), nen.aura.reserve])
	await _frozen_shot("e02_gather_full", facing + deg_to_rad(30), -6.0)
	await _frozen_shot("e02b_gather_full_side", facing + deg_to_rad(95), -4.0)
	await _frozen_shot("e02c_gather_full_back", facing + PI, -4.0)
	nen.hatsu_release()
	await t.wait(0.05)
	await _frozen_shot("e03_firing", facing + deg_to_rad(70), -6.0)
	await t.wait(0.07)
	await _frozen_shot("e04_in_flight", facing + deg_to_rad(110), -8.0, 5.5)
	await _wait_for_landing()
	_watch(facing + deg_to_rad(105), -10.0, 6.0)
	await t.wait(0.06)
	await t.shot("e05_impact_dummy")
	await t.wait(0.3)
	await t.shot("e05b_impact_dummy_later")
	await t.wait(0.8)

	# From the side, mid-flight, so the trail and the stretch read.
	_refill()
	facing = _stand_before(_dummies()[1], 9.0)
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait_until(func() -> bool: return nen.hatsu.charge >= 0.7, 3.0)
	nen.hatsu_release()
	_watch(facing - deg_to_rad(90), -6.0, 6.5)
	await t.wait(0.2)
	await t.shot("e06_flight_side")
	await t.wait(1.2)

	# Into a wall: it splashes.
	_refill()
	player.teleport(Vector3(2, 0, 15), 0.0)
	_aim_behind(0.0, 2.0)
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait_until(func() -> bool: return nen.hatsu.charge >= 1.0, 3.0)
	nen.hatsu_release()
	await t.wait(0.05)
	_watch(deg_to_rad(-120), -8.0, 6.0)
	await _wait_for_landing()
	await t.wait(0.06)
	await t.shot("e07_impact_wall")
	await t.wait(0.45)
	await t.shot("e07b_wall_mark")
	await t.wait(0.8)


func _wait_for_landing() -> void:
	var shot: AuraShot = nen.hatsu.last_shot
	if shot == null:
		return
	await t.wait_until(func() -> bool: return not is_instance_valid(shot) or shot.phase != AuraShot.Phase.FLYING, 2.0)
	if is_instance_valid(shot):
		t.log_line("shot landed after %.2f m" % shot.travelled)


# --- Specialization: Foresight ---------------------------------------------------

func _foresight() -> void:
	_refill()
	nen.set_nen_type(T.SPECIALIST)
	nen.select_hatsu(T.SPECIALIST)
	# A dummy about to move its Ryu somewhere (not back to even Ten).
	var dummy := _dummies()[1]
	for d: TrainingDummy in _dummies():
		if d.next_region >= 0 and d.seconds_to_shift > 1.8:
			dummy = d
			break
	t.log_line("foreseeing %s: next %s" % [dummy.name, _region(dummy.next_region)])
	var facing := _stand_before(dummy, 2.6)
	_watch(facing + PI - deg_to_rad(55), -12.0, 4.4)
	await t.wait(0.8)
	for d: TrainingDummy in _dummies():
		t.log_line("%s guards %s, next %s in %.1fs" % [d.name, _region(d.guarded_region), _region(d.next_region), d.seconds_to_shift])
	await t.shot("f00_before")
	nen.hatsu_press()
	await t.wait(0.12)
	await t.shot("f01_foresight_entering")
	await t.wait(0.5)
	t.log_line("foresight: time_scale %.2f speed x%.2f status '%s' AP=%.0f" % [Engine.time_scale,
		nen.speed_multiplier, nen.hatsu.status_text(), nen.aura.reserve])
	await t.shot("f02_foresight_preview")
	await _frozen_shot("f02b_foresight_close", facing + PI - deg_to_rad(62), -6.0, 2.6)
	Input.action_press("move_left")
	await t.wait(0.4)
	Input.action_release("move_left")
	await t.shot("f03_foresight_moving")
	await t.wait_until(func() -> bool: return not nen.hatsu.is_active() or Engine.time_scale > 0.99, 4.0)
	t.log_line("foresight ended: time_scale %.2f status '%s' AP=%.0f" % [Engine.time_scale, nen.hatsu.status_text(), nen.aura.reserve])
	nen.hatsu_release()
	await t.wait(0.3)
	await t.shot("f04_after")
	# Anyone else: no Specialization at all.
	nen.set_nen_type(T.ENHANCER)
	nen.select_hatsu(T.SPECIALIST)
	nen.hatsu_press()
	await t.wait(0.3)
	t.log_line("enhancer foresight: power %.1f active %s time_scale %.2f status '%s'" % [nen.hatsu.power(),
		nen.hatsu.is_active(), Engine.time_scale, nen.hatsu.status_text()])
	nen.hatsu_release()


# --- Helpers ---------------------------------------------------------------------

func _dummies() -> Array[TrainingDummy]:
	var list: Array[TrainingDummy] = []
	for node in player.get_tree().get_nodes_in_group("training_dummy"):
		list.append(node as TrainingDummy)
	return list


## Puts the player `dist` in front of a dummy, facing it, camera behind.
## Returns the player's facing yaw.
func _stand_before(dummy: TrainingDummy, dist: float) -> float:
	var front := dummy.global_basis.z
	front.y = 0.0
	front = front.normalized()
	var pos := dummy.global_position + front * dist
	pos.y = 0.0
	var facing := atan2(-front.x, -front.z)
	player.teleport(pos, facing)
	_aim_behind(facing, -4.0)
	return facing


## Camera behind the player looking along `facing`, pitched `pitch_degrees`.
func _aim_behind(facing: float, pitch_degrees: float) -> void:
	rig.set_view(facing + PI, deg_to_rad(pitch_degrees))
	rig.distance = 3.4


## Swings the camera to look on from `yaw` (yaw = the player's facing looks at
## the front) without touching the aim of anything already thrown.
func _watch(yaw: float, pitch_degrees: float, distance: float) -> void:
	rig.set_view(yaw, deg_to_rad(pitch_degrees))
	rig.distance = distance


## Freezes time, swings the camera to `yaw`, shoots, swings back, resumes.
## An aiming technique turns the body toward the camera's view, so a front
## view of a gather has to be taken between two frames.
func _frozen_shot(label: String, yaw: float, pitch_degrees: float, distance := -1.0) -> void:
	var keep_yaw := rig.yaw
	var keep_pitch := rig.pitch
	var keep_distance := rig.distance
	TimeScaleCoordinator.request(&"autotest_freeze", TimeScaleCoordinator.MIN_SCALE)
	rig.set_view(yaw, deg_to_rad(pitch_degrees))
	if distance > 0.0:
		# The spring arm eases toward its length over (frozen) time: set it directly.
		rig.distance = distance
		rig.get_node("Yaw/Pitch/SpringArm3D").spring_length = distance
		rig.set("_arm_length", distance)
	await player.get_tree().process_frame
	await player.get_tree().process_frame
	await t.shot(label)
	rig.set_view(keep_yaw, keep_pitch)
	if distance > 0.0:
		rig.distance = keep_distance
		rig.get_node("Yaw/Pitch/SpringArm3D").spring_length = keep_distance
		rig.set("_arm_length", keep_distance)
	await player.get_tree().process_frame
	TimeScaleCoordinator.release(&"autotest_freeze")


func _refill() -> void:
	nen.aura.reserve = nen.aura.stats.reserve_max


func _log_body(label: String) -> void:
	t.log_line("%s: '%s' power %.1f strength x%.2f speed x%.2f jump x%.2f drain %.1f AP/s" % [label,
		nen.hatsu.status_text(), nen.hatsu.power(), nen.strength_multiplier, nen.speed_multiplier,
		nen.jump_multiplier, nen.hatsu.drain_per_second()])


func _region(region: int) -> String:
	return AuraFlow.REGION_NAMES.get(region, "even Ten")
