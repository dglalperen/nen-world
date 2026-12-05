extends RefCounted
## The control layout in play: the compact hint row beside a training dummy
## (strike, kick, heavy, grab, guard, tap-to-step, lock on) and the full list,
## on keyboard + mouse and then on a controller (hints follow the device);
## then the step key on the real body: a tap steps, a hold sprints and never
## steps. Leaves hints compact, the device on keyboard and the player free.
##   godot --path . -- --autotest=<outdir> --suite=controls


func run(t) -> void:
	var dummy := _nearest_target(t)
	if dummy:
		var at: Vector3 = dummy.global_position + Vector3(0, 0, 2.6)
		t.player.teleport(at, 0.0)
		t.player.camera_rig.set_view(0.0, deg_to_rad(-10))
	await t.wait(1.2)
	# The basics row (move, look, jump, sprint) leads until they're done once.
	var hints := t.get_tree().current_scene.get_node_or_null(^"HUD/Controls")
	if hints:
		hints._did = {"move": 5.0, "look": 2.0, "jump": true, "sprint": true}
	Settings.active_device = Settings.Device.KEYBOARD_MOUSE
	Settings.device_changed.emit()
	await t.wait(0.8)
	await t.shot("c01_fight_row_keyboard")
	Settings.hints_expanded = true
	Settings.changed.emit()
	await t.wait(0.6)
	await t.shot("c02_full_list_keyboard")
	Settings.active_device = Settings.Device.CONTROLLER
	Settings.device_changed.emit()
	await t.wait(0.8)
	await t.shot("c03_full_list_controller")
	Settings.hints_expanded = false
	Settings.changed.emit()
	await t.wait(0.8)
	await t.shot("c04_fight_row_controller")
	Settings.active_device = Settings.Device.KEYBOARD_MOUSE
	Settings.device_changed.emit()

	# The step key on the body, on open ground, camera behind the player.
	t.player.teleport(Vector3(0, 0, 6), PI)
	t.player.camera_rig.set_view(PI, deg_to_rad(-8))
	await t.wait(0.8)
	var moves: PlayerMoves = t.player.moves
	var stepped := false
	t.press_once("dodge")
	for i in 30:
		await t.get_tree().physics_frame
		stepped = stepped or moves.state == PlayerMoves.State.STEP
	_check(t, stepped, "a tap of the step key steps (backstep: no direction)")
	await t.wait(0.5)
	stepped = false
	var sprinted := false
	Input.action_press("move_forward")
	Input.action_press("dodge")
	var speed := 0.0
	for i in 60:
		await t.get_tree().physics_frame
		stepped = stepped or moves.state == PlayerMoves.State.STEP
		sprinted = sprinted or Input.is_action_pressed("sprint")
		speed = maxf(speed, t.player.planar_velocity.length())
		if i == 45:
			await t.shot("c05_hold_sprint")
	Input.action_release("dodge")
	for i in 20:
		await t.get_tree().physics_frame
		stepped = stepped or moves.state == PlayerMoves.State.STEP
	Input.action_release("move_forward")
	_check(t, sprinted and speed > t.player.run_speed * 1.05, "holding it sprints (top %.1f m/s, run %.1f)" % [speed, t.player.run_speed])
	_check(t, not stepped, "holding never steps, not even on the release")
	_check(t, not Input.is_action_pressed("sprint"), "letting go ends the sprint")
	await t.wait(0.5)


func _nearest_target(t) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for node in t.get_tree().get_nodes_in_group(&"strike_target"):
		var target := node as Node3D
		if target == null or target == t.player or not target.is_class("Node3D"):
			continue
		if not target.get_script() or not String(target.get_script().resource_path).ends_with("training_dummy.gd"):
			continue
		var d: float = target.global_position.distance_to(t.player.global_position)
		if d < best_d:
			best_d = d
			best = target
	return best


func _check(t, ok: bool, label: String) -> void:
	t.log_line("%s %s" % ["PASS" if ok else "FAIL", label])
