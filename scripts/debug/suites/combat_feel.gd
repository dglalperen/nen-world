extends RefCounted
## Movement and combat feel: frame sequences of sprint, turning on the spot,
## feet on stairs, a hard landing roll and a three-point landing, the aura
## step and the air dash, a light-light-light-heavy string on a dummy with its
## hit-stop, lock-on framing, the partner reacting and being floored, the
## player flinching, guarding (aura splash) and being knocked down and getting
## up, and a wide build's guard. Shots freeze time through the
## TimeScaleCoordinator so each pose is caught exactly. The impact part shows
## the parry flash and guard shatter (FeelFx), the hit-stop ladder, a dummy
## knocked along by a roundhouse's launch and the partner's region reactions
## (head snap, leg buckle, roundhouse spin, uppercut lift).
##
## COMBAT_FEEL_ONLY=<parts> (comma list) limits it: move (sprint to steps),
## string, partner, reactions, wide, heights, impact.

const FREEZE_KEY := &"autotest_freeze"

var t
var player: Player
var combat: PlayerCombat
var moves: PlayerMoves
var rig: CameraRig
var _started := 0
var _started_base := 0


func run(t_) -> void:
	t = t_
	player = t.player
	combat = player.combat
	moves = player.moves
	rig = player.camera_rig
	# The HUD panels would cover the feet in low shots: moved off screen for
	# this suite (HudFader keeps the layer itself visible).
	var hud := player.get_tree().current_scene.get_node_or_null(^"HUD") as CanvasLayer
	if hud:
		hud.offset.y += 5000.0
	combat.strike_started.connect(func(m: StrikeMove) -> void:
		_started += 1
		t.log_line("strike %s heavy=%s" % [StrikeMove.Kind.keys()[m.kind], m.heavy]))
	combat.struck.connect(_on_struck)
	var only := OS.get_environment("COMBAT_FEEL_ONLY").to_lower()
	if only == "" or "move" in only:
		await _sprint_and_turn()
		await _stairs()
		await _landings()
		await _steps()
	if only == "" or "string" in only:
		await _string_on_dummy()
	if only == "" or "partner" in only:
		await _lock_on_and_partner()
	if only == "" or "reactions" in only:
		await _player_reactions()
	if only == "" or "wide" in only:
		await _wide_build_guard()
	if only == "" or "heights" in only:
		await _heights_reach()
	if only == "" or "impact" in only:
		await _impact()
	await t.wait(0.3)
	if hud:
		hud.offset.y -= 5000.0


func _sprint_and_turn() -> void:
	player.teleport(Vector3(0, 0, 12), PI)
	rig.distance = 3.6
	rig.set_view(0.0, deg_to_rad(-10))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await t.wait(1.0)
	await _view_shot("f01_sprint_side", PI * 0.5, deg_to_rad(-6))
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await t.wait(0.1)
	await _view_shot("f02_stopping", PI * 0.5, deg_to_rad(-6))
	await t.wait(0.8)
	# Turn on the spot: lock onto a dummy behind and let the body square up.
	var dummy := _dummy(0)
	_stand_before(dummy, 2.2)
	player.face(player.visual.rotation.y + PI)
	rig.set_view(player.visual.rotation.y + deg_to_rad(140), deg_to_rad(-12))
	rig.distance = 3.4
	await t.wait(0.4)
	combat.lock.target = dummy
	await t.wait(0.12)
	await _freeze_shot("f03_turn_in_place_a")
	await t.wait(0.18)
	await _freeze_shot("f04_turn_in_place_b")
	await t.wait(0.6)
	await _freeze_shot("f05_turn_done")
	t.log_line("turn: facing err=%.2f rad" % absf(wrapf(player.visual.rotation.y - player._lock_yaw(), -PI, PI)))
	combat.lock.target = null


func _stairs() -> void:
	player.teleport(Vector3(0, 0, 0), PI)
	rig.set_view(0.0, deg_to_rad(-15))
	Input.action_press("move_forward")
	Input.action_press("walk")
	await t.wait_until(func() -> bool: return player.global_position.y > 0.3, 6.0)
	await t.wait(0.5)
	Input.action_release("walk")
	Input.action_release("move_forward")
	await t.wait(0.8)
	rig.distance = 2.6
	rig.set_view(deg_to_rad(-90), deg_to_rad(-24))
	await t.wait(0.4)
	t.log_line("stairs: feet offsets %.3f %.3f hip_drop %.3f" % [player.foot_ik.offsets[0], player.foot_ik.offsets[1], player.foot_ik.hip_drop])
	await _freeze_shot("f06_stairs_feet_side")
	rig.set_view(deg_to_rad(-60), deg_to_rad(-24))
	await t.wait(0.05)
	await _freeze_shot("f07_stairs_feet_3q")
	# Walking up, mid-stride.
	player.teleport(Vector3(0, 0, 0), PI)
	rig.set_view(0.0, deg_to_rad(-12))
	Input.action_press("move_forward")
	Input.action_press("walk")
	await t.wait_until(func() -> bool: return player.global_position.y > 0.5, 6.0)
	await _view_shot("f08_stairs_walk_up", deg_to_rad(-90), deg_to_rad(-22))
	Input.action_release("walk")
	Input.action_release("move_forward")
	await t.wait(0.4)


func _landings() -> void:
	# Running drop from 4.5 m: a roll.
	player.teleport(Vector3(-2, 4.5, 14), PI)
	player.velocity = Vector3(0, 0, -6)
	rig.distance = 4.0
	rig.set_view(0.0, deg_to_rad(-8))
	Input.action_press("move_forward")
	await t.wait_until(func() -> bool: return moves.state == PlayerMoves.State.ROLL, 2.0)
	t.log_line("landing state=%s" % PlayerMoves.State.keys()[moves.state])
	for i in 4:
		await _view_shot("f09_roll_%d" % i, deg_to_rad(-90), deg_to_rad(-20))
		await t.wait(0.12)
	Input.action_release("move_forward")
	await t.wait(0.6)
	await _freeze_shot("f10_after_roll")
	# Standing drop: a three-point landing.
	player.teleport(Vector3(2, 4.5, 14), PI)
	rig.set_view(deg_to_rad(150), deg_to_rad(-8))
	await t.wait(0.2)
	await t.wait_until(func() -> bool: return player.is_on_floor(), 2.0)
	await t.wait(0.06)
	t.log_line("standing drop state=%s land=%.2f" % [PlayerMoves.State.keys()[moves.state], moves.land])
	await _view_shot("f11_hard_landing", player.visual.rotation.y + 0.5, deg_to_rad(-18))
	await t.wait(0.5)
	# A normal jump landing, for comparison.
	Input.action_press("jump")
	await t.wait(0.2)
	Input.action_release("jump")
	await t.wait_until(func() -> bool: return player.is_on_floor(), 2.0)
	await t.wait(0.05)
	await _view_shot("f12_soft_landing", player.visual.rotation.y + 0.5, deg_to_rad(-18))
	await t.wait(0.5)


func _steps() -> void:
	var dummy := _dummy(1)
	_stand_before(dummy, 1.6)
	rig.distance = 3.6
	await t.wait(0.6)
	combat.lock.target = dummy
	await t.wait(0.5)
	var ap := player.nen.aura.reserve
	var from := player.global_position
	Input.action_press("move_left")
	t.press_once("dodge")
	await t.wait_until(func() -> bool: return moves.state == PlayerMoves.State.STEP, 0.5)
	await t.wait(0.05)
	t.log_line("step: invulnerable=%s power=%.2f aura=%s" % [moves.invulnerable(), moves.step_power, moves.step_aura])
	await _view_shot("f13_step_side_early", player.visual.rotation.y + 0.4, deg_to_rad(-18))
	await t.wait(0.1)
	await _view_shot("f14_step_side_mid", player.visual.rotation.y + 0.4, deg_to_rad(-18))
	Input.action_release("move_left")
	await t.wait(0.4)
	t.log_line("step: moved %.2f m, AP %.1f -> %.1f" % [from.distance_to(player.global_position), ap, player.nen.aura.reserve])
	# Backstep (no direction).
	t.press_once("dodge")
	await t.wait(0.08)
	await _view_shot("f15_backstep", player.visual.rotation.y + PI * 0.5, deg_to_rad(-18))
	await t.wait(0.5)
	# Stronger in Ren.
	Input.action_press("ren")
	await t.wait(1.0)
	from = player.global_position
	Input.action_press("move_right")
	t.press_once("dodge")
	await t.wait(0.4)
	Input.action_release("move_right")
	t.log_line("ren step: moved %.2f m power=%.2f" % [from.distance_to(player.global_position), moves.step_power])
	Input.action_release("ren")
	combat.lock.target = null
	await t.wait(0.8)
	# Air dash.
	player.teleport(Vector3(-4, 0, 12), PI)
	rig.set_view(0.0, deg_to_rad(-6))
	await t.wait(0.4)
	Input.action_press("jump")
	await t.wait(0.25)
	Input.action_press("move_forward")
	t.press_once("dodge")
	await t.wait(0.08)
	t.log_line("air: state=%s vy=%.2f" % [PlayerMoves.State.keys()[moves.state], player.velocity.y])
	await _view_shot("f16_air_dash", deg_to_rad(-90), deg_to_rad(-6))
	Input.action_release("jump")
	Input.action_release("move_forward")
	await t.wait(1.0)


func _string_on_dummy() -> void:
	var dummy := _dummy(0)
	_stand_before(dummy, 0.85)
	rig.distance = 2.4
	var behind := player.visual.rotation.y + PI
	rig.set_view(behind, deg_to_rad(-12))
	await t.wait(1.0)
	_started_base = _started
	var labels := ["f17_jab_contact", "f18_cross_contact", "f19_hook_contact", "f20_uppercut_contact"]
	for i in 4:
		if i < 3:
			t.press_once("attack")
		else:
			t.press_once("heavy_attack")
		var kind_index := i
		await t.wait_until(func() -> bool: return _started > i + _started_base, 0.8)
		var move := combat.seq.current
		if move:
			await t.wait_until(func() -> bool: return not combat.striking or combat.seq.time >= move.windup + move.extend * 0.75, 0.8)
		t.log_line("%s scale=%.3f" % [labels[kind_index], Engine.time_scale])
		await _view_shot(labels[kind_index], behind + deg_to_rad(90), deg_to_rad(-12))
		await t.wait_until(func() -> bool: return not combat.striking or combat.seq.time > combat.seq.current.recover_start, 0.6)
	await t.wait(0.4)
	await _view_shot("f21_after_string", behind + deg_to_rad(90), deg_to_rad(-12))
	await t.wait(1.0)
	# Heavy from neutral, its wind-up.
	t.press_once("heavy_attack")
	await t.wait_until(func() -> bool: return combat.striking and combat.seq.time > 0.16, 0.6)
	await _view_shot("f22_heavy_windup", behind + deg_to_rad(90), deg_to_rad(-12))
	await t.wait(0.8)


func _lock_on_and_partner() -> void:
	var partner := player.get_tree().get_first_node_in_group("sparring_partner") as Node3D
	if partner == null:
		t.log_line("no sparring partner in the scene")
		return
	var front := partner.global_basis.z
	front.y = 0.0
	front = front.normalized() if front.length() > 0.1 else Vector3.FORWARD
	var at := partner.global_position + front * 4.5
	at.y = partner.global_position.y
	player.teleport(at, atan2(-front.x, -front.z))
	rig.set_view(atan2(front.x, front.z) + 0.9, deg_to_rad(-12))
	rig.distance = 4.2
	await t.wait(0.5)
	t.press_once("lock_on")
	await t.wait(1.0)
	t.log_line("lock target=%s" % (combat.lock_target().name if combat.lock_target() else "none"))
	await _freeze_shot("f23_lock_on_framing")
	# Walk around her while locked.
	Input.action_press("move_left")
	await t.wait(0.8)
	await _freeze_shot("f24_lock_on_circling")
	Input.action_release("move_left")
	# Close in and hit: a heavy floors her.
	var near := partner.global_position + (player.global_position - partner.global_position).normalized() * 0.9
	near.y = partner.global_position.y
	player.teleport(near, atan2(partner.global_position.x - near.x, partner.global_position.z - near.z))
	await t.wait(0.4)
	t.press_once("attack")
	await t.wait(0.12)
	await _view_shot("f25_partner_flinch", player.visual.rotation.y + PI * 0.5 + 0.35, deg_to_rad(-14))
	await t.wait(0.5)
	Input.action_press("ren")
	await t.wait(0.6)
	t.press_once("heavy_attack")
	await t.wait_until(func() -> bool: return partner.get(&"is_floored") == true, 1.2)
	Input.action_release("ren")
	t.log_line("partner floored=%s" % partner.get(&"is_floored"))
	await t.wait(0.15)
	await _view_shot("f26_partner_falling", player.visual.rotation.y + PI * 0.5 + 0.35, deg_to_rad(-14))
	await t.wait(0.4)
	await _view_shot("f27_partner_down", player.visual.rotation.y + PI * 0.5 + 0.35, deg_to_rad(-14))
	await t.wait(1.0)
	await _view_shot("f28_partner_rising", player.visual.rotation.y + PI * 0.5 + 0.35, deg_to_rad(-14))
	await t.wait(0.7)
	await _view_shot("f29_partner_up", player.visual.rotation.y + PI * 0.5 + 0.35, deg_to_rad(-14))
	t.press_once("lock_on")
	await t.wait(0.5)


func _player_reactions() -> void:
	player.teleport(Vector3(2, 0, 11), PI)
	rig.distance = 3.2
	rig.set_view(deg_to_rad(120), deg_to_rad(-10))
	await t.wait(0.8)
	var from_front := -player.visual.global_basis.z
	# A head shot.
	var r := combat.receive_strike(_strike(8.0, from_front, 1.62, StrikeMove.jab()))
	await t.wait(0.06)
	t.log_line("head hit dmg=%.1f" % r.damage)
	await _freeze_shot("f30_flinch_head")
	await t.wait(0.6)
	# A body shot.
	combat.receive_strike(_strike(9.0, from_front, 1.15, StrikeMove.cross()))
	await t.wait(0.07)
	await _freeze_shot("f31_flinch_body")
	await t.wait(0.8)
	# Into the guard.
	Input.action_press("guard")
	await t.wait(0.6)
	var g := combat.receive_strike(_strike(10.0, from_front, 1.35, StrikeMove.cross()))
	await t.wait(0.04)
	t.log_line("guarded: blocked=%s dmg=%.1f" % [g.blocked, g.damage])
	await _freeze_shot("f32_guard_absorbs")
	Input.action_release("guard")
	await t.wait(0.8)
	# Floored and getting up.
	var k := combat.receive_strike(_strike(30.0, from_front, 1.2, StrikeMove.heavy_straight(), 70.0))
	t.log_line("heavy on player dmg=%.1f down=%s" % [k.damage, moves.is_down])
	for i in 7:
		await t.wait(0.22)
		await _freeze_shot("f33_knockdown_%d" % i)
	# A dodge through a blow.
	await t.wait_until(func() -> bool: return moves.state == PlayerMoves.State.NONE, 4.0)
	await t.wait(0.4)
	t.press_once("dodge")
	await t.wait(0.06)
	var e := combat.receive_strike(_strike(10.0, from_front, 1.3, StrikeMove.cross()))
	t.log_line("dodged through: dmg=%.1f evaded=%s" % [e.damage, e.has_meta(&"evaded")])
	await t.wait(0.6)


func _wide_build_guard() -> void:
	var look := player.get_node(^"Look") as Node
	var dresser := CharacterDresser.of(player.get_node(^"Visual/LeanPivot/Model"))
	if dresser == null:
		t.log_line("no dresser")
		return
	var before: Appearance = dresser.look.duplicate()
	var wide: Appearance = dresser.look.duplicate()
	wide.build = 1.0
	wide.outfit = 3
	dresser.apply(wide)
	await t.wait(1.2)
	t.log_line("wide girth=%.2f" % player.animator.pose.girth)
	player.teleport(Vector3(2, 0, 11), PI)
	rig.distance = 2.4
	rig.set_view(deg_to_rad(160), deg_to_rad(-6))
	Input.action_press("guard")
	await t.wait(0.7)
	await _view_shot("f34_wide_guard_front", player.visual.rotation.y + 0.35, deg_to_rad(-8))
	rig.set_view(deg_to_rad(-90), deg_to_rad(-4))
	await t.wait(0.05)
	await _view_shot("f35_wide_guard_side", player.visual.rotation.y + PI * 0.5, deg_to_rad(-8))
	Input.action_release("guard")
	await t.wait(0.3)
	rig.set_view(deg_to_rad(150), deg_to_rad(-8))
	t.press_once("attack")
	await t.wait(0.6)
	await _view_shot("f36_wide_fight_stance", player.visual.rotation.y + 0.6, deg_to_rad(-8))
	dresser.apply(before)
	await t.wait(0.4)
	if look == null:
		pass


func _heights_reach() -> void:
	var dresser := CharacterDresser.of(player.get_node(^"Visual/LeanPivot/Model"))
	if dresser == null:
		return
	var before: Appearance = dresser.look.duplicate()
	for h: float in [0.0, 1.0]:
		var look: Appearance = before.duplicate()
		look.height = h
		dresser.apply(look)
		await t.wait(0.6)
		var dummy := _dummy(2)
		_stand_before(dummy, 0.85)
		rig.set_view(player.visual.rotation.y + PI, deg_to_rad(-12))
		rig.distance = 3.0
		await t.wait(0.8)
		var hits := [0]
		var count := func(_target: Object, _result: DamageModel.Result) -> void: hits[0] += 1
		combat.struck.connect(count)
		t.press_once("attack")
		await t.wait_until(func() -> bool: return combat.striking and combat.seq.time > combat.seq.current.windup + combat.seq.current.extend * 0.8, 0.6)
		await _view_shot("f37_reach_height_%d" % int(h * 100), player.visual.rotation.y + PI + deg_to_rad(85), deg_to_rad(-6))
		await t.wait(0.6)
		combat.struck.disconnect(count)
		t.log_line("height scale %.2f: aim=%.1f cm, connected=%d" % [look.height_scale(), player.animator.pose.strike_aim, hits[0]])
	dresser.apply(before)
	await t.wait(0.3)


# --- Impact: parry, shatter, hit-stop, launch, region reactions ------------------

func _check(label: String, ok: bool, detail := "") -> void:
	t.log_line("%s %s  %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		push_error("[combat_feel] check failed: " + label)


func _impact() -> void:
	var dummy := _dummy(0)
	_stand_before(dummy, 1.3)
	rig.distance = 3.0
	var side := player.visual.rotation.y + PI * 0.5
	await t.wait(0.8)
	var root := player.get_tree().current_scene
	var at := player.global_position.lerp(dummy.global_position, 0.5) + Vector3.UP * 1.35
	var toward := (dummy.global_position - player.global_position)
	toward.y = 0.0
	toward = toward.normalized()
	# The parry flash: a hard white flash and a ring facing the blow.
	FeelFx.parry_flash(root, at, -toward)
	await t.wait(0.05)
	await _view_shot("f40_parry_flash", side, deg_to_rad(-8))
	await t.wait(0.6)
	# The guard shatter: shards and a flat ring, a wisp cloud sinking.
	FeelFx.guard_shatter(root, at)
	await t.wait(0.06)
	await _view_shot("f41_guard_shatter", side, deg_to_rad(-8))
	await t.wait(0.25)
	await _view_shot("f42_guard_shatter_later", side, deg_to_rad(-8))
	await t.wait(0.8)
	# The hit-stop ladder: block < light < heavy < break; a parry is its own beat.
	var stops := []
	for row: Array in [[GuardState.Outcome.BLOCK, 10.0, false], [GuardState.Outcome.HIT, 6.0, false],
			[GuardState.Outcome.HIT, 30.0, true], [GuardState.Outcome.BREAK, 10.0, false], [GuardState.Outcome.PARRY, 0.0, false]]:
		stops.append(FeelFx.impact_stop(0.06, row[1], row[0], row[2]))
	t.log_line("impact stops block/jab/heavy/break/parry: %s" % str(stops))
	_check("hit-stop grows with the blow", stops[0] < stops[1] and stops[1] < stops[2] and stops[2] <= stops[3],
		str(stops))
	# A roundhouse's launch swings the dummy's post (knockback on a clean hit).
	var kick := _strike(20.0, toward, 1.2, StrikeMove.roundhouse() if StrikeMove.new().has_method(&"roundhouse") else StrikeMove.jab(), 10.0)
	kick.point = dummy.global_position + Vector3.UP * 1.2 - toward * 0.25
	kick.knockback = toward * 2.4 + Vector3.UP * 0.6
	kick.attacker = player
	dummy.take_strike(kick)
	await t.wait(0.2)
	await _view_shot("f43_dummy_launched", side, deg_to_rad(-8))
	await t.wait(0.5)
	await t.wait(1.5)
	await _partner_reactions()


## The partner's reactions by region and blow, each caught at its peak.
func _partner_reactions() -> void:
	var partner := player.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	if partner == null:
		t.log_line("no sparring partner in the scene")
		return
	partner.reset_to(partner.arena + Vector3.UP * 0.02, partner.home_yaw)
	await t.wait(0.4)
	var face := Vector3(sin(partner.facing), 0, cos(partner.facing))
	var spot := partner.global_position + face * 1.1
	player.teleport(spot, atan2(-face.x, -face.z))
	var side := atan2(-face.x, -face.z) + PI * 0.5
	rig.distance = 3.4
	await t.wait(0.5)
	var probe := StrikeMove.new()
	var rows := [["f44_partner_head_snap", &"jab", 1.62, Vector3.ZERO],
		["f45_partner_leg_buckle", &"low_kick", 0.45, Vector3(0, 0.3, 0.3)],
		["f46_partner_spin", &"roundhouse", 1.55, Vector3(1.2, 0.2, 1.6)],
		["f47_partner_uppercut_lift", &"uppercut", 1.45, Vector3(0, 2.0, 0.6)]]
	for row: Array in rows:
		partner.reset_to(partner.arena + Vector3.UP * 0.02, partner.home_yaw)
		player.teleport(spot, atan2(-face.x, -face.z))
		await t.wait(0.7)
		var id: StringName = row[1]
		var move: StrikeMove = probe.call(id) if probe.has_method(id) else StrikeMove.jab()
		var s := _strike(6.0, -face, row[2], move, 20.0)
		s.attacker = player
		s.kind = &"kick" if id in [&"low_kick", &"roundhouse"] else &"punch"
		s.point = partner.global_position + Vector3.UP * row[2] + face * 0.2
		var k: Vector3 = row[3]
		s.knockback = -face * k.z + Vector3.UP * k.y + Vector3.UP.cross(-face) * k.x
		var r := partner.take_strike(s)
		await t.wait(0.12)
		t.log_line("%s: region=%s dmg=%.1f act=%s" % [row[0], AuraFlow.REGION_NAMES[r.region], r.damage,
			SparringPartner.ACT_NAMES[partner.act]])
		await _view_shot(row[0], side, deg_to_rad(-8))
	await t.wait(1.2)


func _strike(damage: float, direction: Vector3, height: float, move: StrikeMove, impulse := 25.0) -> Strike:
	var s := Strike.new()
	s.move = move
	s.base_damage = damage
	s.attacker_density = 1.0
	s.strength = 1.0
	s.direction = direction.normalized()
	s.impulse = impulse
	s.point = player.global_position + Vector3.UP * height - direction.normalized() * 0.2
	return s


func _on_struck(target: Object, result: DamageModel.Result) -> void:
	if result:
		_log_hit.call_deferred((target as Node).name, result)


func _log_hit(target_name: String, result: DamageModel.Result) -> void:
	t.log_line("hit %s region=%s dmg=%.1f blocked=%s hit_stop=%s scale=%.3f" % [target_name,
		AuraFlow.REGION_NAMES.get(result.region, "?"), result.damage, result.blocked,
		TimeScaleCoordinator.has_request(&"hit_stop"), Engine.time_scale])


func _dummy(i: int) -> TrainingDummy:
	return player.get_tree().get_nodes_in_group("training_dummy")[i]


func _stand_before(dummy: Node3D, dist: float) -> void:
	var front := dummy.global_basis.z
	front.y = 0.0
	front = front.normalized()
	var pos := dummy.global_position + front * dist
	pos.y = 0.0
	var facing := atan2(-front.x, -front.z)
	player.teleport(pos, facing)
	rig.set_view(facing + PI + deg_to_rad(25), deg_to_rad(-12))


## Freezes time, swings the camera to `yaw`/`pitch` for the shot, then puts
## it back (movement is camera-relative: swinging it live would steer).
func _view_shot(label: String, yaw: float, pitch: float) -> void:
	TimeScaleCoordinator.request(FREEZE_KEY, 0.0001)
	var saved := Vector2(rig.yaw, rig.pitch)
	rig.set_view(yaw, pitch)
	await player.get_tree().process_frame
	await player.get_tree().process_frame
	await t.shot(label)
	rig.set_view(saved.x, saved.y)
	await player.get_tree().process_frame
	TimeScaleCoordinator.release(FREEZE_KEY)


func _freeze_shot(label: String) -> void:
	TimeScaleCoordinator.request(FREEZE_KEY, 0.0001)
	await t.shot(label)
	await player.get_tree().process_frame
	TimeScaleCoordinator.release(FREEZE_KEY)
