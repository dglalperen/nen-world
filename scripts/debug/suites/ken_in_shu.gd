extends RefCounted
## Ken, In and Shu in the sandbox, end to end through real input: Ken's
## settle, steady hold, fatigue and giving out (and guard + Ren starting it);
## In hiding the shroud, the Hatsu and En, and the user's own Gyo reading it
## back; Shu: picking up a stave from the yard rack, carrying it, coating it,
## swinging it into a dummy and the breaking stand, a bare stave snapping, a
## thrown stone (bare and coated), and interact going to the right thing.
## Run with
##   godot --path . -- --autotest=<dir> --suite=ken_in_shu

const R := AuraFlow.Region

var t
var player: Player
var nen: NenController
var rig
var _fails := 0


func run(t_) -> void:
	t = t_
	player = t.player
	nen = player.nen
	rig = player.camera_rig
	await _ken()
	await _in()
	await _shu()
	t.log_line("ken_in_shu done: %d failed checks" % _fails)


func _check(label: String, ok: bool, detail := "") -> void:
	t.log_line("%s %s  %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		_fails += 1
		push_error("[ken_in_shu] check failed: " + label)


func _frame(yaw_deg: float, pitch_deg: float, distance: float) -> void:
	rig.set_view(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	rig.distance = distance


# --- Ken ------------------------------------------------------------------------

func _ken() -> void:
	var aura := nen.aura
	player.teleport(Vector3(0, 0, 6), PI)
	_frame(160, -8, 3.0)
	await t.wait(1.0)
	await t.shot("k01_ten")
	var ten_torso := nen.density(R.TORSO)
	t.press_once("ken")
	await t.wait(0.18)
	await t.shot("k02_ken_settling")
	await t.wait(1.2)
	await t.shot("k03_ken_held")
	_check("Ken on with its key", nen.ken_active, "mode=%s ken=%s" % [AuraState.MODE_NAMES[aura.mode], aura.ken])
	var torso := nen.density(R.TORSO)
	var leg := nen.density(R.LEFT_LEG)
	var arm := nen.density(R.RIGHT_ARM)
	_check("Ken raises the defence evenly", torso > ten_torso * 1.8 and absf(torso - leg) < 0.15 and absf(torso - arm) < 0.15,
		"torso=%.2f leg=%.2f arm=%.2f (Ten %.2f)" % [torso, leg, arm, ten_torso])
	_check("Ken holds no Ren charge", aura.ren_power < 0.05, "ren_power=%.2f" % aura.ren_power)
	var hit := DamageModel.resolve(10.0, 1.0, torso)
	_check("a Ten blow on Ken does little", hit.damage < 6.0, "%.1f" % hit.damage)
	_frame(95, -6, 2.6)
	await t.wait(0.3)
	await t.shot("k04_ken_side")
	# Ren for comparison.
	t.press_once("ken")
	await t.wait(0.8)
	_check("Ken off with its key", not aura.ken)
	_frame(160, -8, 3.0)
	Input.action_press("ren")
	await t.wait(0.9)
	await t.shot("k05_ren_for_comparison")
	Input.action_release("ren")
	await t.wait(1.2)
	# Guard + Ren starts it; Ren alone ends it.
	Input.action_press("guard")
	await t.wait(0.1)
	Input.action_press("ren")
	await t.wait(0.2)
	_check("guard + Ren starts Ken", nen.ken_active)
	Input.action_release("ren")
	Input.action_release("guard")
	await t.wait(0.4)
	_check("Ken stays after letting go", nen.ken_active)
	t.press_once("ren")
	await t.wait(0.3)
	_check("tapping Ren ends Ken without a Ren", not aura.ken and aura.mode == AuraState.Mode.TEN,
		"mode=%s" % AuraState.MODE_NAMES[aura.mode])
	await t.wait(1.0)
	# Fatigue: most of the endurance spent, then it gives out.
	nen.set_ken(true)
	await t.wait(0.4)
	aura.ken_time = aura.stats.ken_endurance * 0.88
	await t.wait(0.5)
	await t.shot("k06_ken_tiring")
	var broke := [false]
	var on_broke := func() -> void: broke[0] = true
	nen.ken_broke.connect(on_broke)
	await t.wait_until(func() -> bool: return broke[0], aura.stats.ken_endurance * 0.2 + 2.0)
	nen.ken_broke.disconnect(on_broke)
	await t.wait(0.15)
	await t.shot("k07_ken_gave_out")
	_check("Ken gives out at the end of its endurance", broke[0] and not aura.ken)
	_check("Ken can't restart while spent", not nen.set_ken(true))
	await t.wait(1.5)


# --- In ------------------------------------------------------------------------------

func _in() -> void:
	player.teleport(Vector3(0, 0, 6), PI)
	_frame(160, -8, 3.0)
	await t.wait(0.6)
	t.press_once("in")
	await t.wait(1.4)
	await t.shot("i01_in_held")
	_check("In on with its key", nen.in_active and nen.in_strength > 0.6, "strength=%.2f" % nen.in_strength)
	var visual: AuraVisual = player.get_node(^"AuraVisual")
	_check("the shroud is drawn hidden", visual.in_visibility < 0.3, "visibility=%.2f" % visual.in_visibility)
	_check("a Gyo glance misses a settled In", nen.visibility_to(0.3) < 0.3, "%.2f" % nen.visibility_to(0.3))
	_check("full Gyo sees through it", nen.visibility_to(1.0) > 0.5, "%.2f" % nen.visibility_to(1.0))
	if nen.hatsu:
		_check("the Hatsu is concealed", is_equal_approx(nen.hatsu.concealment, nen.in_strength) or absf(nen.hatsu.concealment - nen.in_strength) < 0.02,
			"%.2f vs %.2f" % [nen.hatsu.concealment, nen.in_strength])
	t.press_once("gyo")
	await t.wait(1.2)
	await t.shot("i02_in_seen_with_own_gyo")
	_check("own Gyo reads the hidden shroud", visual.in_visibility > 0.45, "visibility=%.2f" % visual.in_visibility)
	t.press_once("gyo")
	await t.wait(0.8)
	Input.action_press("en")
	await t.wait(1.6)
	await t.shot("i03_in_en_hidden")
	_check("En hidden under In", visual.en_visibility < 0.3 and nen.en_concealment > 0.5,
		"en_vis=%.2f concealment=%.2f" % [visual.en_visibility, nen.en_concealment])
	Input.action_release("en")
	await t.wait(0.6)
	# Ren pushes through it.
	Input.action_press("ren")
	await t.wait(0.8)
	_check("Ren breaks the hold", nen.in_strength < 0.4, "strength=%.2f" % nen.in_strength)
	Input.action_release("ren")
	await t.wait(0.5)
	# guard + Zetsu toggles In off instead of closing the nodes.
	Input.action_press("guard")
	await t.wait(0.05)
	t.press_once("zetsu")
	await t.wait(0.1)
	Input.action_release("guard")
	_check("guard + Zetsu toggles In, not Zetsu", not nen.in_active and nen.aura.mode != AuraState.Mode.ZETSU)
	await t.wait(0.8)
	await t.shot("i04_in_off")


# --- Shu -------------------------------------------------------------------------------

func _shu() -> void:
	var rack := t.get_tree().current_scene.get_node_or_null(^"HeldObjectRack") as HeldObjectRack
	await t.wait_until(func() -> bool: return rack != null and rack.stack != null, 3.0)
	_check("the yard has a rack", rack != null and rack.stack != null)
	if rack == null:
		return
	var hands := player.combat.hands
	var front := rack.global_transform * Vector3(0, 0, 1.0)
	player.teleport(front, rack.global_rotation.y + PI)
	_frame(rad_to_deg(rack.global_rotation.y) + 200.0, -12, 3.2)
	await t.wait(0.8)
	await t.shot("s01_rack")
	t.press_once("interact")
	await t.wait(0.4)
	_check("interact picks up the nearest stave", hands.holding and hands.held.kind == HeldObject.Kind.STICK)
	player.teleport(Vector3(-17.0, 0, 4.0), 0.0)
	_frame(150, -8, 2.6)
	await t.wait(0.8)
	await t.shot("s02_carry_front")
	_frame(90, -6, 2.4)
	await t.wait(0.3)
	await t.shot("s03_carry_side")
	t.press_once("shu")
	await t.wait(1.0)
	_check("Shu coats the stave", hands.coat > 0.95 and nen.shu_drain > 0.0, "coat=%.2f drain=%.2f" % [hands.coat, nen.shu_drain])
	await t.shot("s04_shu_coat")
	_frame(120, -4, 1.5)
	await t.wait(0.2)
	await t.shot("s05_shu_coat_close")
	# Swing poses, frozen mid-strike.
	_frame(100, -6, 2.8)
	for i in 2:
		t.press_once("attack")
		var label := "s06_swing_chop" if i == 0 else "s07_swing_cut"
		var move := hands.swing_chop if i == 0 else hands.swing_cut
		await t.wait_until(func() -> bool: return player.combat.seq.current == move, 1.0)
		await t.wait_until(func() -> bool: return player.combat.seq.time > move.windup * 0.9, 1.0)
		await t.shot(label + "_windup")
		await t.wait_until(func() -> bool: return player.combat.seq.time > move.windup + move.extend, 1.0)
		await t.shot(label + "_extended")
		await t.wait(0.25)
	await t.wait(0.6)
	# Into the breaking stand, coated.
	var stand := rack.stack
	stand.auto_restack = false
	await _strike_stand(stand, "s08_stand_shu")
	_check("a Shu stave goes through the stand", stand.remaining == 0 and hands.holding,
		"remaining=%d force=%.2f holding=%s" % [stand.remaining, stand.last_force, hands.holding])
	stand.restack()
	# Bare: it snaps.
	t.press_once("shu")
	await t.wait(0.8)
	await _strike_stand(stand, "s09_stand_bare")
	_check("a bare stave snaps on the stand", not hands.holding, "remaining=%d force=%.2f" % [stand.remaining, stand.last_force])
	await t.wait(0.3)
	await t.shot("s10_snapped")
	stand.restack()
	stand.auto_restack = true
	# A stone thrown at a dummy: bare, then coated.
	var dummy := t.get_tree().current_scene.get_node(^"Level/Dummy1") as Node3D
	for coated in [false, true]:
		var stone := HeldObject.new()
		stone.kind = HeldObject.Kind.STONE
		t.get_tree().current_scene.add_child(stone)
		stone.global_position = player.global_position + Vector3.UP
		await t.wait(0.1)
		hands.give(stone)
		# Deterministic target: whatever earlier suites did to the dummy
		# (damage, a Ryu guard parked on a region, a lingering Hatsu effect)
		# is undone, and its habit of shifting Ryu is held off for the throw.
		_reset_dummy(dummy)
		var aim := dummy.global_position + dummy.global_basis.z * 5.0
		player.teleport(aim, atan2(dummy.global_position.x - aim.x, dummy.global_position.z - aim.z))
		rig.set_view(atan2(-(dummy.global_position.x - aim.x), -(dummy.global_position.z - aim.z)), deg_to_rad(-8))
		rig.distance = 3.0
		nen.set_shu(coated)
		await t.wait(1.0)
		var health: float = dummy.get(&"health")
		t.press_once("throw")
		await t.wait(0.12)
		await t.shot("s11_throw_windup" if not coated else "s13_throw_shu_windup")
		await t.wait(0.16)
		await t.shot("s12_stone_flying" if not coated else "s14_stone_shu_flying")
		await t.wait(0.8)
		var dealt := health - float(dummy.get(&"health"))
		var intact := is_instance_valid(stone) and not stone.broken
		t.log_line("thrown stone coated=%s dealt=%.1f intact=%s" % [coated, dealt, intact])
		_check("thrown stone %s" % ("holds and hits hard" if coated else "shatters"),
			(intact and dealt > 8.0) if coated else not intact, "dealt=%.1f" % dealt)
		await t.wait(0.6)
	nen.set_shu(false)
	# Interact near a dummy goes to the dummy, not to a stone at its feet.
	var stone2 := HeldObject.new()
	stone2.kind = HeldObject.Kind.STONE
	t.get_tree().current_scene.add_child(stone2)
	var near := dummy.global_position + dummy.global_basis.z * 1.6
	stone2.global_position = near + Vector3.UP * 0.2
	player.teleport(near, 0.0)
	await t.wait(0.6)
	await _press_event("interact")
	await t.wait(0.3)
	_check("interact by a dummy starts sparring, not a pickup", dummy.get(&"sparring") and not hands.holding)
	await _press_event("interact")
	await t.wait(0.3)
	if is_instance_valid(stone2):
		stone2.queue_free()


## Puts a training dummy back to a known state: upright, full health, aura
## even (no Ryu guard anywhere, shares snapped back), no Hatsu effects, not
## sparring, and its next Ryu shift pushed well past the throw.
func _reset_dummy(dummy: Node3D) -> void:
	if dummy.get(&"sparring") and dummy.has_method(&"stop_sparring"):
		dummy.call(&"stop_sparring")
	var fx := NenEffects.find(dummy)
	if fx:
		fx.clear_all()
	dummy.set(&"is_down", false)
	dummy.set(&"health", float(dummy.get(&"max_health")))
	dummy.set(&"_regen_wait", 0.0)
	dummy.set(&"guarded_region", -1)
	dummy.set(&"next_region", -1)
	dummy.set(&"_pending_region", -1)
	dummy.set(&"_next_shift", 60.0)
	dummy.set(&"_rest_tilt", Vector3.ZERO)
	dummy.set(&"_tilt", Vector3.ZERO)
	dummy.set(&"_tilt_vel", Vector3.ZERO)
	var aura: AuraState = dummy.get(&"aura")
	if aura:
		aura.set_mode(AuraState.Mode.TEN)
	var flow: AuraFlow = dummy.get(&"flow")
	if flow:
		flow.clear_ryu()
		flow.share = AuraFlow.BASE_SHARE.duplicate()


## A press as a real input event (reaches _unhandled_input as well as polling).
func _press_event(action: String) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	Input.parse_input_event(down)
	await t.get_tree().physics_frame
	await t.get_tree().physics_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)


func _strike_stand(stand: HeldObjectStack, label: String) -> void:
	var at := stand.global_transform * Vector3(0, 0, 1.4)
	var yaw := atan2(stand.global_position.x - at.x, stand.global_position.z - at.z)
	player.teleport(at, yaw)
	rig.set_view(yaw + PI + deg_to_rad(50), deg_to_rad(-12))
	rig.distance = 2.8
	await t.wait(0.6)
	t.press_once("attack")
	var move: StrikeMove = player.combat.hands.swing_chop
	await t.wait_until(func() -> bool: return player.combat.seq.current != null, 1.0)
	await t.wait_until(func() -> bool: return player.combat.seq.current == null or player.combat.seq.time > move.windup + move.extend * 0.9, 1.0)
	await t.shot(label)
	await t.wait(0.6)
