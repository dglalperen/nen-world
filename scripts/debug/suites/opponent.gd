extends RefCounted
## Sparring partner playtest: Tsumugi waiting at the spot, the interact
## prompt and bow-in, the fighting stance and footwork, each blow's tell and
## contact (jab, heavy, kick, feint), the guard, a hit and its stagger, the
## Ryu glow read with Gyo and the bout HUD, and the yield. Also measures how
## well the feet stay planted (IK error, slide while planted) and the fps.
##
## OPPONENT_ONLY=<parts> (comma list) limits it: look, moves, react, free, yield;
## perf (only on request) compares the fps with the partner sparring and hidden.

var t
var player: Player
var rig: CameraRig
var partner: SparringPartner
var _results: Array = []
var _steps := 0
var _ended := ""


func run(t_) -> void:
	t = t_
	player = t.player
	rig = player.camera_rig
	partner = t.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	if partner == null:
		push_error("[opponent] no sparring partner in the scene")
		return
	partner.strike_resolved.connect(func(result: DamageModel.Result, target: int, move: int) -> void:
		_results.append(result)
		t.log_line("partner %s at %s: %s" % [OpponentBrain.MOVE_NAMES[move], AuraFlow.REGION_NAMES[target],
			"missed" if result == null else "%.1f dmg region=%s blocked=%s verdict=%s" % [result.damage,
			AuraFlow.REGION_NAMES[result.region], result.blocked, DamageModel.VERDICT_LABELS[result.verdict]]]))
	player.combat.strike_started.connect(func(m: StrikeMove) -> void:
		var d := partner.global_position - player.global_position
		t.log_line("player %s: gap %.2f, facing err %.0f deg, partner act=%s" % [m.name if "name" in m else "strike",
			Vector2(d.x, d.z).length(), rad_to_deg(angle_difference(player.visual.rotation.y, atan2(d.x, d.z))),
			SparringPartner.ACT_NAMES[partner.act]]))
	player.combat.struck.connect(func(target: Node, result) -> void:
		t.log_line("player struck %s: %s" % [target.name, "%.1f dmg blocked=%s" % [result.damage, result.blocked] if result else "-"]))
	partner.footwork.planted.connect(func(_s: int, _p: Vector3, _h: bool) -> void: _steps += 1)
	partner.bout_ended.connect(func(outcome: String) -> void: _ended = outcome)
	var only := OS.get_environment("OPPONENT_ONLY").to_lower()
	if only == "" or "look" in only:
		await _look()
	if only == "" or "moves" in only:
		await _moves()
	if only == "" or "react" in only:
		await _react()
	if only == "" or "free" in only:
		await _free()
	if only == "" or "yield" in only:
		await _yield()
	if "perf" in only:
		await _perf()
	t.log_line("fps=%d" % Engine.get_frames_per_second())


## Frames the two of them from the side, a little behind the player.
func _frame(side_deg := 70.0, distance := 3.6, pitch := -8.0) -> void:
	var d := partner.global_position - player.global_position
	rig.set_view(atan2(-d.x, -d.z) + deg_to_rad(side_deg), deg_to_rad(pitch))
	rig.distance = distance


func _face_off(gap := 2.2) -> void:
	var toward := Vector3(sin(partner.facing), 0, cos(partner.facing))
	var spot := partner.global_position + toward * gap
	player.teleport(spot, atan2(-toward.x, -toward.z))


func _check(label: String, ok: bool, detail := "") -> void:
	t.log_line("%s %s  %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		push_error("[opponent] check failed: " + label)


# --- Waiting, prompt, bow-in ----------------------------------------------------

func _look() -> void:
	partner.reset_to(partner.home, partner.home_yaw)
	_face_off(3.4)
	_frame(25.0, 4.6, -6.0)
	await t.wait(1.6)
	await t.shot("op01_waiting_post")
	_face_off(1.8)
	_frame(60.0, 3.4, -8.0)
	await t.wait(0.6)
	_check("prompt shows near the partner", partner._prompt != null and partner._prompt.visible,
		partner._prompt.text if partner._prompt else "")
	await t.shot("op02_prompt")
	# The real input path: an interact event.
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)
	await t.wait(0.05)
	event = InputEventAction.new()
	event.action = &"interact"
	event.pressed = false
	Input.parse_input_event(event)
	await t.wait(0.9)
	_check("interact bows in", partner.in_bout, SparringPartner.PHASE_NAMES[partner.phase])
	_frame(85.0, 4.0, -6.0)
	await t.shot("op03_bow")
	await t.wait_until(func() -> bool: return partner.phase == SparringPartner.Phase.FIGHTING, 4.0)
	await t.wait(0.4)
	await t.shot("op04_begin_stance")
	partner.reset_to(partner.home, partner.home_yaw)
	await t.wait(0.2)


# --- Each blow ------------------------------------------------------------------------

func _fight_setup(level := OpponentTier.Level.NOVICE) -> void:
	_ended = ""
	partner.set_level(level)
	partner.reset_to(partner.arena + Vector3.UP * 0.02, partner.home_yaw)
	_face_off(2.2)
	partner.autonomous = false
	partner.start_bout(player)
	await t.wait_until(func() -> bool: return partner.phase == SparringPartner.Phase.FIGHTING, 5.0)
	await t.wait(0.6)


func _moves() -> void:
	await _fight_setup()
	player.combat.health = player.combat.max_health
	var Move := OpponentBrain.Move
	var R := AuraFlow.Region
	var plan := [[Move.JAB, R.HEAD, "jab"], [Move.HEAVY, R.TORSO, "heavy"], [Move.KICK, R.LEFT_LEG, "kick"]]
	for p: Array in plan:
		_face_off(1.9)
		_frame(80.0, 3.6, -6.0)
		await t.wait(0.5)
		partner.throw(p[0], p[1], 0.9)
		await t.wait(0.62)
		await t.shot("op1%d_%s_tell" % [plan.find(p), p[2]])
		await t.wait_until(func() -> bool: return partner.act == SparringPartner.Act.STRIKE, 2.0)
		await t.wait(0.09 if p[0] != Move.KICK else 0.2)
		await t.shot("op1%d_%s_contact" % [plan.find(p), p[2]])
		await t.wait_until(func() -> bool: return partner.act == SparringPartner.Act.NONE, 3.0)
		player.combat.health = player.combat.max_health
	# Ryu glow seen with Gyo (and the HUD reading).
	_face_off(2.0)
	player.nen.flow.gyo = true
	await t.wait(0.8)
	partner.throw(Move.HEAVY, R.HEAD, 1.2)
	_frame(40.0, 2.8, -4.0)
	await t.wait(0.9)
	await t.shot("op14_ryu_glow_gyo_hud")
	await t.wait_until(func() -> bool: return partner.act == SparringPartner.Act.NONE, 3.0)
	# Feint: the coil without the aura.
	partner.throw(Move.FEINT, R.HEAD, 0.9)
	await t.wait(0.5)
	await t.shot("op15_feint_tell_gyo")
	await t.wait(0.5)
	await t.shot("op16_feint_pulled")
	player.nen.flow.gyo = false
	await t.wait(1.0)
	var landed := 0
	for r in _results:
		if r != null:
			landed += 1
	_check("scripted blows reach the player", landed >= 2, "%d of %d landed" % [landed, _results.size()])


# --- Guard, hits, stagger -----------------------------------------------------------------

func _react() -> void:
	if not partner.in_bout:
		await _fight_setup()
	# Guard up, the player's jab into it.
	_face_off(1.15)
	# The player's strike aims within a cone around the camera: keep it in.
	_frame(45.0, 3.4, -6.0)
	await t.wait(0.3)
	partner._raise_guard(1.4)
	await t.wait(0.25)
	var before := partner.health
	t.press_once("attack")
	await t.wait(0.12)
	await t.shot("op20_guard_blocked")
	await t.wait(0.5)
	var blocked := partner.last_taken
	_check("a guarded jab is blocked", blocked != null and blocked.blocked,
		"%.1f dmg region=%s" % [blocked.damage, AuraFlow.REGION_NAMES[blocked.region]] if blocked else "no hit")
	# Open: reflexes off, a jab and a cross land.
	partner.profile.guard_chance = 0.0
	await t.wait(0.6)
	_face_off(1.15)
	before = partner.health
	t.press_once("attack")
	await t.wait(0.22)
	t.press_once("attack")
	await t.wait(0.14)
	await t.shot("op21_hit_stagger")
	await t.wait(0.1)
	await t.shot("op22_hit_stagger_later")
	var hit := partner.last_taken
	_check("open blows land", partner.health < before,
		"%.1f -> %.1f last=%s" % [before, partner.health, AuraFlow.REGION_NAMES[hit.region] if hit else "-"])
	await t.wait(1.0)
	partner.profile.guard_chance = OpponentTier.profile(partner.level).guard_chance


# --- Free sparring: footwork and the AI -------------------------------------------------------

func _free() -> void:
	if not partner.in_bout:
		await _fight_setup()
	partner.autonomous = true
	_face_off(2.4)
	_frame(90.0, 5.0, -10.0)
	_steps = 0
	var worst_ik := 0.0
	var worst_slide := 0.0
	var worst_note := ""
	var slide_note := ""
	var anchors := [Vector3.INF, Vector3.INF]
	var shots := 0
	var elapsed := 0.0
	while elapsed < 9.0:
		await t.get_tree().process_frame
		elapsed += t.get_process_delta_time()
		player.combat.health = player.combat.max_health
		partner.health = partner.max_health
		# IK accuracy and slide while planted.
		for side in 2:
			var foot: OpponentFootwork.Foot = partner.footwork.feet[side]
			var bone := "LeftFoot" if side == 0 else "RightFoot"
			var ankle := partner.legs.posed_point(bone)
			var goal := partner.legs._ankle_target(side)
			var error: float = partner.legs.errors[side]
			if partner.legs.weights[side] > 0.95 and error > worst_ik:
				worst_ik = error
				var flat := Vector2(goal.x - partner.global_position.x, goal.z - partner.global_position.z).length()
				worst_note = "side=%d act=%s swing=%s heel=%.2f drop=%.1fcm flat=%.2f speed=%.2f goal_y=%.2f ankle_y=%.2f" % [side,
					SparringPartner.ACT_NAMES[partner.act], foot.swinging, foot.heel, partner.legs.drop, flat,
					Vector2(partner.velocity.x, partner.velocity.z).length(), goal.y, ankle.y]
			# The posed points lag the footwork by a frame: anchor once the foot
			# has been down a moment.
			if foot.swinging or foot.locked or partner.legs.weights[side] < 0.95 or foot.since < 0.1:
				anchors[side] = Vector3.INF
			elif anchors[side] == Vector3.INF:
				anchors[side] = ankle
			else:
				var slide := Vector2(ankle.x - anchors[side].x, ankle.z - anchors[side].z).length()
				if slide > worst_slide:
					worst_slide = slide
					slide_note = "side=%d act=%s drop=%.1fcm ik_error=%.3f speed=%.2f" % [side, SparringPartner.ACT_NAMES[partner.act],
						partner.legs.drop, partner.legs.errors[side], Vector2(partner.velocity.x, partner.velocity.z).length()]
		if elapsed > shots * 1.8 + 0.8 and shots < 5:
			_frame(90.0 + shots * 25.0, 4.6, -10.0)
			await t.shot("op3%d_free_%s" % [shots, SparringPartner.ACT_NAMES[partner.act]])
			shots += 1
	_check("feet step while sparring", _steps >= 6, "%d steps in 9 s" % _steps)
	_check("ankles reach their targets", worst_ik < 0.035, "worst IK error %.3f m (%s)" % [worst_ik, worst_note])
	_check("planted feet don't slide", worst_slide < 0.03, "worst slide %.3f m (%s)" % [worst_slide, slide_note])
	t.log_line("free: plan=%s act=%s fps=%d" % [OpponentBrain.ACTION_NAMES[partner._plan.action] if partner._plan else "-",
		SparringPartner.ACT_NAMES[partner.act], Engine.get_frames_per_second()])


# --- Yield --------------------------------------------------------------------------------------

func _yield() -> void:
	if not partner.in_bout:
		await _fight_setup()
	partner.autonomous = false
	partner.profile.guard_chance = 0.0
	_face_off(1.15)
	_frame(45.0, 3.8, -8.0)
	await t.wait(0.4)
	partner.health = partner.max_health * 0.22
	t.press_once("attack")
	await t.wait(0.25)
	t.press_once("attack")
	# A blow hard enough floors her first: she yields once she's back up.
	var floor_time := SparringPartner.DOWN_FALL + SparringPartner.DOWN_LIE + SparringPartner.DOWN_RISE
	await t.wait_until(func() -> bool: return partner.phase == SparringPartner.Phase.YIELDING, 2.0 + floor_time)
	_check("it yields at low health", partner.phase == SparringPartner.Phase.YIELDING, "health %.0f" % partner.health)
	await t.wait(0.7)
	await t.shot("op40_yield_banner")
	await t.wait(1.3)
	_frame(110.0, 3.4, -6.0)
	await t.shot("op41_kneel")
	await t.wait(1.1)
	await t.shot("op42_kneel_bow")
	await t.wait_until(func() -> bool: return _ended != "", 6.0)
	_check("the bout ends with a yield", _ended == "yielded", _ended)
	await t.wait(2.0)
	await t.shot("op43_walking_back")
	partner.autonomous = true
	partner.profile.guard_chance = OpponentTier.profile(partner.level).guard_chance


# --- Frame cost ---------------------------------------------------------------------------------

func _perf() -> void:
	if not partner.in_bout:
		await _fight_setup()
	partner.autonomous = true
	_face_off(2.4)
	_frame(90.0, 4.6, -10.0)
	await t.wait(4.0)
	var with_partner := Engine.get_frames_per_second()
	var cost_with: String = await _costs()
	partner.end_bout("stopped")
	await t.wait(0.5)
	partner.visible = false
	partner.process_mode = Node.PROCESS_MODE_DISABLED
	await t.wait(4.0)
	var without := Engine.get_frames_per_second()
	var cost_without: String = await _costs()
	partner.process_mode = Node.PROCESS_MODE_INHERIT
	partner.visible = true
	t.log_line("perf: fps sparring=%d hidden=%d" % [with_partner, without])
	t.log_line("perf: sparring %s" % cost_with)
	t.log_line("perf: hidden   %s" % cost_without)


## Averaged frame costs over half a second: process and physics ms, draw calls, primitives.
func _costs() -> String:
	var sums := [0.0, 0.0, 0.0, 0.0]
	var n := 0
	var until := Time.get_ticks_msec() + 500
	while Time.get_ticks_msec() < until:
		await t.get_tree().process_frame
		sums[0] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		sums[1] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		sums[2] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		sums[3] += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		n += 1
	return "process=%.2fms physics=%.2fms draws=%d prims=%d" % [sums[0] / n, sums[1] / n, sums[2] / n, sums[3] / n]
