extends RefCounted
## Playtest for a user's own Hatsu: designs applied through
## NenController.apply_design(), each used through the controller's code
## controls, with their conditions and vows enforced by HatsuVows.
##
## - One Point (Enhancer) bound by a spoken name and Spent Nodes: the chant
##   written over the head, the fist gathering, a right cross landing it, the
##   nodes forced shut afterwards.
## - Seeker Orb (Emitter) under the Blind Oath: the orb curving onto a dummy
##   the aim missed, then Gyo raised while it flies: the vow breaks, the aura
##   snaps shut and the ability is sealed (a press is refused).
## - Aura Mine: set before a dummy, armed, set off by it.
## - Rising Pillar and Bulwark (Conjurer), Current (Transmuter), Sentinel
##   (Manipulator), Rewind (Specialist).
## - Surge sworn to the Quiet Oath at its heaviest: Ren breaks it and the
##   ability is lost (the design cleared).
## - In: a Surge hidden (concealment 1), then seen through Gyo.

const T := NenType.Type
const C = preload("res://scripts/hatsu/hatsu_conditions.gd")

var t
var player: Player
var nen: NenController
var rig: CameraRig
var _broken: Array[StringName] = []


func run(t_) -> void:
	t = t_
	player = t.player
	nen = player.nen
	rig = player.camera_rig
	for dummy: TrainingDummy in _dummies():
		dummy.hit_taken.connect(func(r: DamageModel.Result) -> void:
			t.log_line("dummy %s hit: %.1f dmg (attacker %.2f)" % [dummy.name, r.damage, r.attacker_density]))
	await _one_point()
	await _seeker_and_blind_oath()
	await _mine()
	await _pillar_and_bulwark()
	await _current()
	await _sentinel()
	await _rewind()
	await _lost_ability()
	await _concealed()
	nen.apply_design(null)
	nen.set_nen_type(T.ENHANCER)
	_release_inputs()
	await t.wait(0.3)
	t.log_line("vows broken: %s" % [_broken])


# --- Designs ---------------------------------------------------------------------

func _design(category: int, form: StringName, label: String, params := {}, conditions := []) -> HatsuDesign:
	var d := HatsuDesign.new()
	d.ability_name = label
	d.category = category
	d.form = form
	d.params = HatsuForms.default_params(form)
	for key: StringName in params:
		d.params[key] = params[key]
	for c: Dictionary in conditions:
		d.conditions.append(c)
	d.sealed_at = int(Time.get_unix_time_from_system())
	return d


func _apply(nen_type: int, d: HatsuDesign) -> void:
	nen.set_nen_type(nen_type)
	var problems := d.validate(nen_type)
	t.log_line("design '%s' (%s): capacity %.0f/%d, x%.2f, problems %s" % [d.ability_name, d.form,
		d.capacity_used(nen_type), int(HatsuDesign.CAPACITY), d.condition_multiplier(), problems])
	nen.apply_design(d)
	_refill()
	if not nen.hatsu.vows.vow_broken.is_connected(_on_vow_broken):
		nen.hatsu.vows.vow_broken.connect(_on_vow_broken)


func _on_vow_broken(id: StringName) -> void:
	_broken.append(id)
	t.log_line("VOW BROKEN: %s" % id)


# --- Enhancement: One Point, chanted, Spent Nodes ---------------------------------------

func _one_point() -> void:
	var d := _design(T.ENHANCER, &"one_point", "Iron Seed", {&"concentration": 0.8},
		[{"id": &"chant", "level": 1}, {"id": &"zetsu_after", "level": 0}])
	_apply(T.ENHANCER, d)
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 1.15)
	await t.wait(0.6)
	nen.hatsu_press()
	await t.wait(0.55)
	_status("chanting")
	await _frozen_shot("d01_chant", facing + deg_to_rad(35), -6.0, 3.0)
	await t.wait_until(func() -> bool: return not nen.hatsu.vows.is_chanting(), 3.0)
	await t.wait(0.9)
	_status("gathered")
	t.log_line("one point: strength x%.2f idle, speed x%.2f" % [nen.strength_multiplier, nen.speed_multiplier])
	await _frozen_shot("d02_one_point_gathered", facing + deg_to_rad(40), -8.0, 2.6)
	# Jab (left) then cross (right): the right fist carries it.
	t.press_once("attack")
	await t.wait(0.32)
	t.press_once("attack")
	await t.wait_until(func() -> bool: return player.combat.striking and player.combat.seq.current.side == 1, 1.0)
	await t.wait(0.12)
	await _frozen_shot("d03_one_point_cross", facing + deg_to_rad(70), -6.0, 3.2)
	await t.wait(0.5)
	_status("after the cross")
	nen.hatsu_release()
	await t.wait(0.4)
	_status("released")
	t.log_line("forced zetsu: mode %s, %.1f s left" % [AuraState.MODE_NAMES[nen.aura.mode], nen.hatsu.vows.zetsu_left()])
	await t.shot("d04_spent_nodes")
	await t.wait_until(func() -> bool: return nen.hatsu.vows.zetsu_left() <= 0.0, 6.0)
	await t.wait(0.3)
	t.log_line("nodes reopen: mode %s" % AuraState.MODE_NAMES[nen.aura.mode])


# --- Emission: Seeker Orb under the Blind Oath --------------------------------------------

func _seeker_and_blind_oath() -> void:
	var d := _design(T.EMITTER, &"seeker", "Patient Lantern", {&"tracking": 0.8},
		[{"id": &"vow_no_gyo", "level": 0}])
	_apply(T.EMITTER, d)
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 7.0)
	# Aim well wide of the dummy: the orb has to find it.
	rig.set_view(facing + PI + deg_to_rad(28), deg_to_rad(-3))
	await t.wait(0.6)
	nen.hatsu_press()
	await t.wait_until(func() -> bool: return nen.hatsu.charge >= 1.0, 3.0)
	nen.hatsu_release()
	await t.wait(0.35)
	_watch(facing + PI - deg_to_rad(40), -16.0, 6.5)
	await t.wait(0.25)
	await t.shot("d05_seeker_turning")
	await t.wait(0.35)
	await t.shot("d06_seeker_closing")
	# Another, and Gyo while it flies: the Blind Oath breaks.
	await t.wait(1.0)
	_refill()
	_stand_before(dummy, 7.0)
	rig.set_view(facing + PI + deg_to_rad(28), deg_to_rad(-3))
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait_until(func() -> bool: return nen.hatsu.charge >= 1.0, 3.0)
	nen.hatsu_release()
	await t.wait(0.2)
	rig.set_view(facing + deg_to_rad(150), deg_to_rad(-6))
	rig.distance = 3.2
	t.press_once("gyo")
	await t.wait(0.06)
	await t.shot("d07_vow_broken_snap")
	await t.wait(0.25)
	await t.shot("d07b_vow_broken_shudder")
	await t.wait(0.5)
	_status("sealed")
	t.log_line("sealed: %s, mode %s" % [nen.hatsu.vows.is_sealed(), AuraState.MODE_NAMES[nen.aura.mode]])
	if nen.flow.gyo:
		t.press_once("gyo")
	await t.wait(2.6)
	nen.hatsu_press()
	await t.wait(0.1)
	_status("pressed while sealed")
	nen.hatsu_release()
	await t.shot("d08_sealed_refused")


# --- Emission: Aura Mine -------------------------------------------------------------

func _mine() -> void:
	var d := _design(T.EMITTER, &"mine", "Quiet Seed", {&"blast": 0.6})
	_apply(T.EMITTER, d)
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 4.2)
	# Aimed down at the ground just short of the dummy.
	rig.set_view(facing + PI, deg_to_rad(-24))
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait_until(func() -> bool: return nen.hatsu.charge >= 1.0, 3.0)
	nen.hatsu_release()
	await t.wait(0.5)
	_status("mine")
	_watch(facing + PI + deg_to_rad(45), -22.0, 5.5)
	await t.wait(0.05)
	await t.shot("d09_mine_armed")
	# Walked into by the dummy's side: nudge the player close so it reads
	# as an approach, or set it off by hand if nothing comes.
	await t.wait(0.4)
	if _armed():
		nen.hatsu_press()
		nen.hatsu_release()
	await t.wait(0.06)
	await t.shot("d10_mine_blast")
	await t.wait(0.8)


func _armed() -> bool:
	for shot in t.get_tree().current_scene.get_children():
		if shot is AuraShot and shot.is_armed():
			return true
	return false


# --- Conjuration: Rising Pillar and Bulwark ------------------------------------------------

func _pillar_and_bulwark() -> void:
	var d := _design(T.CONJURER, &"pillar", "Pale Column", {&"force": 0.8, &"height": 0.7})
	_apply(T.CONJURER, d)
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 4.5)
	# The view ray runs through the player's head (1.5 m up): pitched down
	# atan(1.5 / 4.5) it meets the ground at the dummy's feet.
	rig.set_view(facing + PI, -atan(1.5 / 4.5))
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.5)
	_status("pillar shaping")
	await t.shot("d11_pillar_preview")
	nen.hatsu_release()
	_watch(facing + PI + deg_to_rad(50), -10.0, 6.0)
	await t.wait(0.1)
	await t.shot("d12_pillar_erupting")
	await t.wait(0.3)
	await t.shot("d12b_pillar_standing")
	await t.wait(0.5)

	var b := _design(T.CONJURER, &"bulwark", "Hollow Keep", {&"breadth": 0.8})
	_apply(T.CONJURER, b)
	player.teleport(Vector3(-6, 0, 10), 0.0)
	rig.set_view(PI, deg_to_rad(-12))
	rig.distance = 3.5
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.5)
	_status("bulwark shaping")
	await t.shot("d13_bulwark_preview")
	nen.hatsu_release()
	await t.wait(0.5)
	_watch(deg_to_rad(200), -28.0, 6.0)
	await t.wait(0.6)
	await t.shot("d14_bulwark_standing")
	await t.wait(0.3)


# --- Transmutation: Current -----------------------------------------------------------

func _current() -> void:
	var d := _design(T.TRANSMUTER, &"current", "Wire Hands", {&"voltage": 0.7, &"arc": 0.8})
	_apply(T.TRANSMUTER, d)
	# A dummy the pillar has not knocked askew (the current jumps on to the
	# first one, close by).
	var dummy := _dummies()[1]
	var facing := _stand_before(dummy, 1.15)
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.6)
	_status("current")
	await _frozen_shot("d15_current_charged", facing + deg_to_rad(40), -8.0, 2.4)
	# Jab, then cross; the shot is taken the moment a blow lands, while the
	# discharge bolt is still in the air.
	var landed := [0]
	var on_struck := func(_target: Object, _result: DamageModel.Result) -> void: landed[0] += 1
	player.combat.struck.connect(on_struck)
	t.press_once("attack")
	await t.wait(0.32)
	t.press_once("attack")
	await t.wait_until(func() -> bool: return landed[0] > 0, 1.2)
	await _frozen_shot("d16_current_discharge", facing + deg_to_rad(65), -6.0, 3.2)
	player.combat.struck.disconnect(on_struck)
	t.log_line("current: %d blows landed" % landed[0])
	await t.wait(0.4)
	nen.hatsu_release()
	await t.wait(0.5)


# --- Manipulation: Sentinel ------------------------------------------------------------

func _sentinel() -> void:
	var d := _design(T.MANIPULATOR, &"sentinel", "Watchful Crate", {&"vigilance": 0.8})
	_apply(T.MANIPULATOR, d)
	var dummy := _dummies()[0]
	var crate := _crate_near(dummy.global_position)
	if crate == null:
		t.log_line("sentinel: no loose object in the scene")
		return
	# Stand between the crate and the dummy, facing the crate.
	var to_crate := crate.global_position - dummy.global_position
	to_crate.y = 0.0
	var spot := crate.global_position - to_crate.normalized() * 3.0
	spot.y = 0.0
	var facing := atan2(to_crate.x, to_crate.z)
	player.teleport(spot, facing)
	nen.hatsu.aim_override = crate.global_position
	rig.set_view(facing + PI, deg_to_rad(-10))
	rig.distance = 3.5
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(1.2)
	nen.hatsu_release()
	nen.hatsu.aim_override = Vector3.INF
	_status("sentinel")
	_watch(facing + PI + deg_to_rad(60), -16.0, 5.0)
	await t.wait(0.05)
	await t.shot("d17_sentinel_hovering")
	# Walk toward the dummy: it comes within the watch and the sentinel rams it.
	# (Set the position directly: teleport() cancels the technique.)
	var near := dummy.global_position + (spot - dummy.global_position).normalized() * 4.0
	near.y = player.global_position.y
	player.global_position = near
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	rig.snap_to_target()
	var toward := atan2(dummy.global_position.x - near.x, dummy.global_position.z - near.z)
	_watch(toward + PI + deg_to_rad(55), -12.0, 6.5)
	await t.wait_until(func() -> bool: return nen.hatsu.hits() > 0, 4.0)
	await t.shot("d18_sentinel_rammed")
	_status("sentinel after")
	t.log_line("sentinel hits %d" % nen.hatsu.hits())
	nen.hatsu.cancel()
	await t.wait(0.3)


# --- Specialization: Rewind ------------------------------------------------------------

func _rewind() -> void:
	var d := _design(T.SPECIALIST, &"rewind", "Second Breath", {&"span": 0.6})
	_apply(T.SPECIALIST, d)
	player.teleport(Vector3(-10, 0, 14), PI / 2.0)
	rig.set_view(deg_to_rad(-20), deg_to_rad(-22))
	rig.distance = 6.5
	await t.wait(0.4)
	var start := player.global_position
	player.combat.health = 100.0
	Input.action_press("move_right")
	await t.wait(2.0)
	Input.action_release("move_right")
	var walked := player.global_position
	player.combat.health = 60.0
	await t.wait(0.2)
	nen.hatsu_press()
	await t.wait(0.5)
	_status("rewind trace")
	await t.shot("d19_rewind_trace")
	nen.hatsu_release()
	await t.wait(0.2)
	await t.shot("d20_rewinding")
	await t.wait(0.5)
	await t.shot("d21_rewound")
	t.log_line("rewound: walked %.1f m, carried back %.1f m, now %.1f m from the start, health %.0f" % [
		start.distance_to(walked), walked.distance_to(player.global_position),
		start.distance_to(player.global_position), player.combat.health])


# --- A vow sworn on the ability itself ----------------------------------------------------

func _lost_ability() -> void:
	var d := _design(T.ENHANCER, &"surge", "Last Stand", {}, [{"id": &"vow_no_ren", "level": 2}])
	_apply(T.ENHANCER, d)
	player.teleport(Vector3(0, 0, 6), PI)
	rig.set_view(deg_to_rad(155), deg_to_rad(-8))
	rig.distance = 3.4
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(0.6)
	await t.shot("d22_surge_sworn")
	Input.action_press("ren")
	await t.wait(0.08)
	Input.action_release("ren")
	await t.shot("d23_vow_lost_snap")
	await t.wait(0.3)
	await t.shot("d23b_vow_lost_shudder")
	nen.hatsu_release()
	await t.wait(0.3)
	t.log_line("after the Quiet Oath broke: design %s, technique '%s'" % [
		"cleared" if nen.design == null else "kept", nen.hatsu.technique_name()])
	await t.wait_until(func() -> bool: return nen.hatsu.vows.zetsu_left() <= 0.0, 10.0)


# --- In --------------------------------------------------------------------------------

func _concealed() -> void:
	var d := _design(T.ENHANCER, &"surge", "Hidden Iron")
	_apply(T.ENHANCER, d)
	player.teleport(Vector3(0, 0, 6), PI)
	rig.set_view(deg_to_rad(155), deg_to_rad(-8))
	rig.distance = 3.4
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(0.7)
	await t.shot("d24_surge_plain")
	nen.hatsu.concealment = 1.0
	nen.hatsu.on_concealment_changed()
	await t.wait(0.3)
	t.log_line("concealed: visibility %.2f, in group %s" % [nen.hatsu.visibility(), nen.hatsu.is_in_group(&"in_hidden")])
	await t.shot("d25_surge_hidden")
	t.press_once("gyo")
	await t.wait(0.8)
	t.log_line("through Gyo: visibility %.2f" % nen.hatsu.visibility())
	await t.shot("d26_surge_seen_with_gyo")
	t.press_once("gyo")
	nen.hatsu_release()
	nen.hatsu.concealment = 0.0
	nen.hatsu.on_concealment_changed()
	await t.wait(0.5)


# --- Helpers -------------------------------------------------------------------------------

func _status(label: String) -> void:
	t.log_line("%s: '%s' AP=%.0f hp=%.0f" % [label, nen.hatsu.status_text(), nen.aura.reserve, player.combat.health])


func _dummies() -> Array[TrainingDummy]:
	var list: Array[TrainingDummy] = []
	for node in player.get_tree().get_nodes_in_group("training_dummy"):
		list.append(node as TrainingDummy)
	return list


func _crate_near(point: Vector3) -> RigidBody3D:
	var best: RigidBody3D = null
	for body: RigidBody3D in t.get_tree().current_scene.find_children("*", "RigidBody3D", true, false):
		if body.freeze or body.mass > 40.0:
			continue
		if best == null or body.global_position.distance_to(point) < best.global_position.distance_to(point):
			best = body
	return best


func _stand_before(dummy: TrainingDummy, dist: float) -> float:
	var front := dummy.global_basis.z
	front.y = 0.0
	front = front.normalized()
	var pos := dummy.global_position + front * dist
	pos.y = 0.0
	var facing := atan2(-front.x, -front.z)
	player.teleport(pos, facing)
	rig.set_view(facing + PI, deg_to_rad(-4.0))
	rig.distance = 3.4
	return facing


func _watch(yaw: float, pitch_degrees: float, distance: float) -> void:
	rig.set_view(yaw, deg_to_rad(pitch_degrees))
	rig.distance = distance


## Freezes time, swings the camera, shoots, swings back, resumes (an aiming
## technique turns the body toward the camera's view).
func _frozen_shot(label: String, yaw: float, pitch_degrees: float, distance := -1.0) -> void:
	var keep_yaw := rig.yaw
	var keep_pitch := rig.pitch
	var keep_distance := rig.distance
	TimeScaleCoordinator.request(&"autotest_freeze", TimeScaleCoordinator.MIN_SCALE)
	rig.set_view(yaw, deg_to_rad(pitch_degrees))
	if distance > 0.0:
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
	player.combat.health = player.combat.max_health


func _release_inputs() -> void:
	for action: String in ["move_right", "ren", "sprint", "attack"]:
		Input.action_release(action)
