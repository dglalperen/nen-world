extends RefCounted
## Combat playtest: strike poses (jab, cross), guard, Ko charge and impact,
## En and Gyo poses, hits on a training dummy and a crate, and the player's
## own damage intake in Ten vs while charging Ko. Screenshots freeze time so
## each key pose is caught exactly.

var t
var player: Player
var combat: PlayerCombat
var rig: CameraRig


func run(t_) -> void:
	t = t_
	player = t.player
	combat = player.combat
	rig = player.camera_rig
	combat.struck.connect(_on_struck)
	combat.strike_started.connect(func(m: StrikeMove) -> void:
		t.log_line("strike %s ko_charge=%.2f" % [StrikeMove.Kind.keys()[m.kind], player.nen.flow.ko_charge]))
	await _strike_poses()
	await _guard_and_techniques()
	await _dummy_hits()
	await _ko_on_dummy()
	await _gyo_on_dummy()
	await _crate_hit()
	_damage_intake()
	await t.wait(0.3)


func _strike_poses() -> void:
	var spot := Vector3(2.0, 0, 11.0)
	var side := deg_to_rad(-90)
	var front := deg_to_rad(150)
	player.teleport(spot, PI)
	rig.distance = 2.6
	rig.set_view(0.0, deg_to_rad(-12))
	await t.wait(0.8)
	await _throw(StrikeMove.Kind.JAB, side)
	await _shot_at(0.04, "c01_jab_anticipation")
	await _shot_at(0.1, "c01b_jab_snap")
	await _shot_at(0.15, "c02_jab_extended")
	await _shot_at(0.3, "c03_jab_recover")
	await _throw(StrikeMove.Kind.CROSS, side)
	await _shot_at(0.08, "c04_cross_windup")
	await _shot_at(0.2, "c05_cross_extended")
	await t.wait(0.6)
	await _freeze_shot("c06_fight_stance_side")
	rig.set_view(front, deg_to_rad(-8))
	await t.wait(0.05)
	await _freeze_shot("c07_fight_stance_front")
	await t.wait(1.8)
	player.teleport(spot, PI)
	await t.wait(0.5)
	await _throw(StrikeMove.Kind.JAB, front)
	await _shot_at(0.15, "c08_jab_front")
	await _throw(StrikeMove.Kind.CROSS, front)
	await _shot_at(0.2, "c09_cross_front")
	await t.wait(1.8)


## Presses attack with the camera behind the player (the strike aims where the
## camera looks), then swings the camera to `view_yaw` once the strike is out.
func _throw(kind: StrikeMove.Kind, view_yaw: float) -> void:
	rig.set_view(wrapf(player.visual.rotation.y + PI, -PI, PI), deg_to_rad(-12))
	t.log_line("throw %s from %s t=%.3f" % [StrikeMove.Kind.keys()[kind], StrikeMove.Kind.keys()[combat.seq.current.kind] if combat.striking else "-", combat.seq.time])
	t.press_once("attack")
	await t.wait_until(func() -> bool: return combat.striking and combat.seq.current.kind == kind and combat.seq.time < 0.07, 1.0)
	rig.set_view(view_yaw, deg_to_rad(-6))


func _guard_and_techniques() -> void:
	var spot := Vector3(2.0, 0, 11.0)
	player.teleport(spot, PI)
	rig.set_view(deg_to_rad(150), deg_to_rad(-8))
	rig.distance = 2.6
	Input.action_press("guard")
	await t.wait(0.7)
	t.log_line("guard ryu region=%d left_arm=%.2f torso=%.2f" % [player.nen.flow.ryu_region,
		player.nen.density(AuraFlow.Region.LEFT_ARM), player.nen.density(AuraFlow.Region.TORSO)])
	await _freeze_shot("c10_guard_front")
	rig.set_view(deg_to_rad(-90), deg_to_rad(-6))
	await t.wait(0.05)
	await _freeze_shot("c11_guard_side")
	Input.action_release("guard")
	await t.wait(0.6)

	rig.set_view(deg_to_rad(140), deg_to_rad(-8))
	Input.action_press("ko")
	await t.wait(0.45)
	await _freeze_shot("c12_ko_charge_early")
	await t.wait(1.0)
	t.log_line("ko charge=%.2f fist=%.2f torso=%.2f" % [player.nen.flow.ko_charge,
		player.nen.density(AuraFlow.Region.RIGHT_ARM), player.nen.density(AuraFlow.Region.TORSO)])
	await _freeze_shot("c13_ko_charge_full")
	rig.set_view(deg_to_rad(-90), deg_to_rad(-6))
	await t.wait(0.05)
	await _freeze_shot("c14_ko_charge_side")
	Input.action_release("ko")
	await t.wait(1.2)

	rig.set_view(deg_to_rad(160), deg_to_rad(-8))
	rig.distance = 3.0
	Input.action_press("en")
	await t.wait(0.9)
	await _freeze_shot("c15_en_early")
	await t.wait(2.0)
	t.log_line("en radius=%.2f" % player.nen.flow.en_radius)
	await _freeze_shot("c16_en_wide")
	Input.action_release("en")
	await t.wait(1.0)

	rig.distance = 1.8
	rig.set_view(deg_to_rad(150), deg_to_rad(-4))
	t.press_once("gyo")
	await t.wait(1.0)
	await _freeze_shot("c17_gyo")
	t.press_once("gyo")
	await t.wait(0.5)


func _dummy_hits() -> void:
	var dummy := _dummy(0)
	_stand_before(dummy, 0.78)
	rig.distance = 3.2
	await t.wait(1.0)
	var start_health := dummy.health
	t.log_line("dummy guards region=%d" % dummy.guarded_region)
	for i in 4:
		t.press_once("attack")
		await t.wait(0.24)
	await t.wait(0.05)
	await _freeze_shot("c18_dummy_wobble_numbers")
	await t.wait(0.4)
	await _freeze_shot("c19_dummy_wobble_later")
	t.log_line("dummy health %.0f -> %.0f, tilt=%.3f" % [start_health, dummy.health, dummy._tilt.length()])
	await t.wait(2.5)
	t.log_line("dummy settled tilt=%.4f" % dummy._tilt.length())
	# Body shot: look down to punch low.
	rig.set_view(rig.yaw, deg_to_rad(-38))
	t.press_once("attack")
	await t.wait(0.6)
	rig.set_view(rig.yaw, deg_to_rad(-12))


func _ko_on_dummy() -> void:
	var dummy := _dummy(1)
	_stand_before(dummy, 0.78)
	rig.distance = 3.0
	await t.wait(0.8)
	Input.action_press("ko")
	await t.wait(1.3)
	var reserve_before := player.nen.aura.reserve
	await _throw(StrikeMove.Kind.KO, rig.yaw - deg_to_rad(80))
	await t.wait_until(func() -> bool: return combat.ko_spent > 0.0 or not combat.striking, 1.0)
	await _freeze_shot("c20_ko_impact")
	Input.action_release("ko")
	await t.wait(0.12)
	await _freeze_shot("c21_ko_after")
	await t.wait(0.35)
	await _freeze_shot("c22_ko_dummy_slammed")
	t.log_line("ko spent=%.2f reserve %.1f -> %.1f dummy health=%.0f down=%s" % [combat.ko_spent, reserve_before,
		player.nen.aura.reserve, dummy.health, dummy.is_down])
	combat.ko_spent = 0.0
	await t.wait(2.0)


func _gyo_on_dummy() -> void:
	var dummy := _dummy(2)
	_stand_before(dummy, 1.6)
	rig.distance = 2.4
	rig.set_view(rig.yaw + deg_to_rad(-55), deg_to_rad(-4))
	await t.wait_until(func() -> bool: return dummy.guarded_region >= 0, 8.0)
	await t.wait(0.8)
	await _freeze_shot("c23_dummy_no_gyo")
	t.press_once("gyo")
	await t.wait(1.0)
	t.log_line("dummy guards region=%d density=%.2f" % [dummy.guarded_region, dummy.flow.density(dummy.guarded_region)])
	await _freeze_shot("c24_dummy_with_gyo")
	t.press_once("gyo")
	await t.wait(0.3)


func _crate_hit() -> void:
	# A light crate stood on the 40 kg crate, at punching height.
	var crate := RigidBody3D.new()
	crate.mass = 8.0
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	(mesh.mesh as BoxMesh).size = Vector3.ONE * 0.5
	crate.add_child(mesh)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3.ONE * 0.5
	crate.add_child(shape)
	player.get_tree().current_scene.add_child(crate)
	crate.name = "TestCrate"
	crate.global_position = Vector3(-11.5, 1.26, -4)
	player.teleport(Vector3(-10.62, 0, -4), -PI / 2.0)
	rig.distance = 3.2
	await t.wait(0.8)
	await _throw(StrikeMove.Kind.JAB, PI / 2.0 + deg_to_rad(40))
	await t.wait(0.12)
	await _freeze_shot("c25_crate_hit")
	await t.wait(0.6)
	t.log_line("crate moved to %s" % crate.global_position)


## Resolves strikes on the player in Ten and while charging Ko.
func _damage_intake() -> void:
	var strike := Strike.new()
	strike.base_damage = 10.0
	strike.attacker_density = 1.0
	strike.strength = 1.0
	strike.direction = -player.visual.global_basis.z
	strike.point = player.global_position + Vector3.UP * 1.2
	strike.impulse = 0.0
	var ten := combat.receive_strike(strike)
	player.nen.flow.ko_charge = 1.0
	player.nen.flow.share = AuraFlow.BASE_SHARE.duplicate()
	player.nen.flow.share[AuraFlow.Region.TORSO] = 0.0
	player.nen.flow.share[AuraFlow.Region.RIGHT_ARM] = 0.9
	var ko := combat.receive_strike(strike)
	player.nen.flow.ko_charge = 0.0
	t.log_line("intake: Ten torso hit %.1f, during Ko %.1f (x%.1f)" % [ten.damage, ko.damage, ko.damage / ten.damage])


func _on_struck(target: Object, result: DamageModel.Result) -> void:
	if result:
		t.log_line("hit %s region=%s dmg=%.1f ratio=%.2f fist=%.2f def=%.2f %s" % [(target as Node).name,
			AuraFlow.REGION_NAMES.get(result.region, "?"), result.damage, result.ratio, result.attacker_density,
			result.defender_density, DamageModel.VERDICT_LABELS[result.verdict]])
	else:
		var rigid := target as RigidBody3D
		t.log_line("hit prop %s v=%.2f" % [rigid.name, rigid.linear_velocity.length()])


func _dummy(i: int) -> TrainingDummy:
	var dummies := player.get_tree().get_nodes_in_group("training_dummy")
	return dummies[i]


## Puts the player `dist` in front of a dummy, facing it, camera over the shoulder.
func _stand_before(dummy: TrainingDummy, dist: float) -> void:
	var front := dummy.global_basis.z
	front.y = 0.0
	front = front.normalized()
	var pos := dummy.global_position + front * dist
	pos.y = 0.0
	var facing := atan2(-front.x, -front.z)
	player.teleport(pos, facing)
	rig.set_view(facing + PI + deg_to_rad(25), deg_to_rad(-12))


## Waits until the current strike reaches `time`, then shoots with time frozen.
func _shot_at(time: float, label: String) -> void:
	await t.wait_until(func() -> bool: return not combat.striking or combat.seq.time >= time, 1.5)
	t.log_line("%s: %s t=%.3f" % [label, StrikeMove.Kind.keys()[combat.seq.current.kind] if combat.striking else "-", combat.seq.time])
	await _freeze_shot(label)


func _freeze_shot(label: String) -> void:
	# Not exactly 0: physics interpolation divides by the scaled step.
	Engine.time_scale = 0.0001
	await t.shot(label)
	# Stay frozen through the next frame so the time spent saving isn't caught up.
	await player.get_tree().process_frame
	Engine.time_scale = 1.0

