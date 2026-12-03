extends RefCounted
## Water divination: for each type, walk up to the glass, hold Ren and
## photograph the key moments (prompt, hands cupped, the sign half way and
## complete, the calligraphy reveal). Also photographs the type HUD before and
## after the first reveal and with other categories selected, and checks a
## cancel (letting go of Ren mid-sign) puts everything back.

const HUD_CROP := Rect2i(1060, 640, 540, 260)


func run(t) -> void:
	var player: Player = t.player
	var nen: NenController = player.nen
	var station: DivinationStation = player.get_tree().get_first_node_in_group("divination_station")
	if station == null:
		station = player.get_tree().current_scene.find_child("DivinationStation", true, false)
	if station == null:
		push_error("[divination] no DivinationStation in the scene")
		return
	t.log_line("station at %s, glass faces %s, stand %s" % [station.global_position, station.global_basis.z, station.stand_point()])

	# HUD before anything is known.
	player.teleport(Vector3(0, 0, 1), PI)
	player.camera_rig.set_view(0.0, deg_to_rad(-15))
	await t.wait(1.0)
	await t.shot("d00_hud_unknown")
	nen.select_hatsu(NenType.Type.EMITTER)
	await t.wait(0.15)
	await t.shot("d00b_hud_unknown_select_anim")
	await t.wait(0.8)
	nen.select_hatsu(NenType.Type.ENHANCER)
	await t.wait(0.6)

	var order: Array[int] = [NenType.Type.ENHANCER, NenType.Type.TRANSMUTER, NenType.Type.EMITTER,
		NenType.Type.CONJURER, NenType.Type.MANIPULATOR, NenType.Type.SPECIALIST]
	# DIVINATION_ONLY=enhancer,emitter limits the run while iterating on looks.
	var only := OS.get_environment("DIVINATION_ONLY").to_lower()
	var first := true
	for user_type: int in order:
		if only != "" and not (NenType.USER_NAMES[user_type] as String).to_lower() in only:
			continue
		await _divine(t, station, user_type, first)
		first = false

	# HUD after: the type known, other categories selected.
	nen.set_nen_type(NenType.Type.EMITTER)
	player.teleport(Vector3(0, 0, 1), PI)
	player.camera_rig.set_view(0.0, deg_to_rad(-15))
	await t.wait(1.2)
	await t.shot("d90_hud_emitter")
	nen.select_hatsu(NenType.Type.CONJURER)
	await t.wait(0.12)
	await t.shot("d91_hud_ring_travelling")
	await t.wait(0.8)
	await t.shot("d92_hud_conjuration_selected")
	nen.select_hatsu(NenType.Type.SPECIALIST)
	await t.wait(0.9)
	await t.shot("d93_hud_specialization_selected")
	nen.set_nen_type(NenType.Type.SPECIALIST)
	await t.wait(0.25)
	await t.shot("d94_hud_type_morph")
	await t.wait(1.0)
	await t.shot("d95_hud_specialist")

	# Cancel: let go of Ren in the middle of a sign.
	nen.set_nen_type(NenType.Type.EMITTER)
	_refill(nen)
	await _approach(t, station)
	Input.action_press("ren")
	await t.wait_until(func() -> bool: return station.phase == DivinationStation.Phase.SIGN, 8.0)
	await t.wait(1.5)
	Input.action_release("ren")
	await t.wait(0.5)
	await t.shot("d96_cancel_easing_back")
	await t.wait_until(func() -> bool: return station.phase == DivinationStation.Phase.IDLE, 6.0)
	await t.wait(1.5)
	await t.shot("d97_cancel_settled")
	t.log_line("cancel: phase=%d cancelled=%s vessel sign=%d settle=%.2f height=%.2f distance=%.2f" % [station.phase,
		station.cancelled, station.vessel.sign_type, station.vessel.settle, player.camera_rig.height_offset, player.camera_rig.distance])
	nen.set_nen_type(NenType.Type.ENHANCER)


func _refill(nen: NenController) -> void:
	nen.aura.reserve = nen.aura.stats.reserve_max


## Stand a little short of the glass, facing it, the camera behind.
func _approach(t, station: DivinationStation) -> void:
	var away := station.away_direction()
	var start := station.stand_point() - away * 0.45 + station.global_basis.x * 0.12
	start.y = 0.0
	var facing := atan2(away.x, away.z)
	t.player.teleport(start, facing)
	t.player.camera_rig.set_view(facing + PI + deg_to_rad(25.0), deg_to_rad(-14))
	t.player.camera_rig.distance = 3.2
	await t.wait(1.0)


func _divine(t, station: DivinationStation, user_type: int, first: bool) -> void:
	var nen: NenController = t.player.nen
	var name: String = NenType.USER_NAMES[user_type].to_lower()
	nen.set_nen_type(user_type)
	_refill(nen)
	await _approach(t, station)
	if first or user_type == NenType.Type.MANIPULATOR:
		await t.shot("d%d0_%s_prompt" % [user_type + 1, name])
	Input.action_press("ren")
	await t.wait_until(func() -> bool: return station.phase == DivinationStation.Phase.FLOW, 4.0)
	await t.wait(1.2)
	await t.shot("d%d1_%s_cupped_flow" % [user_type + 1, name])
	await t.wait_until(func() -> bool: return station.phase == DivinationStation.Phase.SIGN, 4.0)
	var duration := station.taste_sign_time if user_type == NenType.Type.TRANSMUTER else station.sign_time
	if user_type == NenType.Type.TRANSMUTER:
		await t.wait(1.6)
		await t.shot("d%d2_%s_dip" % [user_type + 1, name])
		await t.wait(1.4)
		await t.shot("d%d3_%s_taste" % [user_type + 1, name])
		await t.wait(duration - 3.0 - 0.15)
	else:
		await t.wait(duration * 0.45)
		await t.shot("d%d2_%s_sign_mid" % [user_type + 1, name])
		await t.wait(duration * 0.55 - 0.15)
		await t.shot("d%d3_%s_sign_done" % [user_type + 1, name])
		var rig: Node3D = t.player.camera_rig
		var arm := rig.get_node(^"Yaw/Pitch/SpringArm3D") as SpringArm3D
		t.log_line("%s camera: pivot=%s cam=%s arm=%.2f/%.2f glass=%s" % [name, rig.global_position, rig.camera.global_position,
			arm.get_hit_length(), arm.spring_length, station.glass_centre()])
	await t.wait_until(func() -> bool: return station.phase == DivinationStation.Phase.REVEAL, 3.0)
	await t.wait(0.9)
	await t.shot("d%d4_%s_brushing" % [user_type + 1, name])
	t.log_line("%s: known=%s phase=%d reserve=%.0f" % [name, nen.type_known, station.phase, nen.aura.reserve])
	# Ren is no longer needed once the name is being written.
	Input.action_release("ren")
	await t.wait(1.9)
	await t.shot("d%d5_%s_revealed" % [user_type + 1, name])
	await t.wait(1.0)
	if first:
		await t.shot("d%d6_%s_returning_hud_flourish" % [user_type + 1, name])
	await t.wait_until(func() -> bool: return station.phase == DivinationStation.Phase.IDLE, 6.0)
	await t.wait_until(func() -> bool: return station.vessel.sign_type < 0, 4.0)
	await t.wait(0.3)
