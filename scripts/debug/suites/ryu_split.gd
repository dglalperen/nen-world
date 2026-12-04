extends RefCounted
## The Ryu split (AuraFlow.bias) in the running game:
## 1. Even split at rest: the split readout is faded out.
## 2. Real input: guard + mouse wheel steps it to 70/30 (readout, Oboro's
##    remark), on to the free-training limit 80/20, and no further.
## 3. Pad path: guard + En / Gyo (d-pad down / up) step it back toward
##    defence without opening En or toggling Gyo.
## 4. Close-ups of the player's own aura in offence and in defence.
## 5. Back to even: the readout fades; the wheel without guard still zooms.
## 6. Reading Tsumugi: locked on, her split shows nothing without Gyo, and
##    "≈ 80 / 20" (then defence) over her head with Gyo.
## 7. The readout at the real Retina scale.
## Run:
##   godot --path . -- --autotest=<outdir> --suite=ryu_split

const R := AuraFlow.Region

var t
var player: Player
var nen: NenController
var flow: AuraFlow
var rig: CameraRig


func run(t_) -> void:
	t = t_
	player = t.player
	nen = player.nen
	flow = nen.flow
	rig = player.camera_rig
	var hud := t.get_tree().current_scene.get_node_or_null(^"HUD/Panels/TechniqueHud/RyuSplit") as RyuSplitHud
	_check(hud != null, "the split readout hangs off the technique HUD")
	nen.set_ryu_bias(0.0)

	# 1. Even, at rest.
	player.teleport(Vector3(0, 0, 4), PI)
	rig.set_view(deg_to_rad(160), deg_to_rad(-10))
	rig.distance = 3.4
	await t.wait(1.5)
	_check(hud == null or hud._shown < 0.02, "at an even split nothing is shown (%.2f)" % (hud._shown if hud else -1.0))
	await t.shot("r01_even")

	# 2. Guard + wheel.
	var changes := [0]
	nen.ryu_bias_changed.connect(func(_v: float) -> void: changes[0] += 1)
	Input.action_press("guard")
	await t.wait(0.4)
	await _wheel(true)
	await _wheel(true)
	await t.wait(0.5)
	_check(is_equal_approx(flow.target_bias, 0.4), "guard + two wheel steps lean to 70/30 (%.2f)" % flow.target_bias)
	_check(changes[0] == 2, "each step tells the HUD (%d signals)" % changes[0])
	_check(hud != null and hud._shown > 0.8, "the readout is up")
	await t.shot("r02_offence_70_guard")
	await _wheel(true)
	await _wheel(true)
	await t.wait(0.2)
	_check(is_equal_approx(flow.target_bias, flow.bias_limit), "free training stops at its limit (%.2f = %.2f)" % [flow.target_bias, flow.bias_limit])
	Input.action_release("guard")
	await t.wait(1.0)
	_log_densities("offence 80/20")
	_check(flow.density(R.RIGHT_ARM) > 1.2 and flow.density(R.TORSO) < 0.8, "offence fills the fists and thins the torso")
	await t.shot("r03_offence_80")

	# 3. Guard + En / Gyo (the d-pad on a pad).
	Input.action_press("guard")
	await t.wait(0.2)
	for i in 6:
		await t.press_once("en")
		await t.wait(0.1)
	await t.wait(0.3)
	_check(is_equal_approx(flow.target_bias, -0.6), "guard + En steps down to 20/80 (%.2f)" % flow.target_bias)
	_check(not flow.en_held and flow.en_radius < 0.05, "En stayed shut for those presses")
	await t.press_once("gyo")
	await t.wait(0.3)
	_check(is_equal_approx(flow.target_bias, -0.4) and not flow.gyo, "guard + Gyo steps up without toggling Gyo")
	await t.press_once("en")
	await t.wait(0.6)
	await t.shot("r04_defence_80_guard")
	Input.action_release("guard")
	await t.wait(1.0)
	_log_densities("defence 20/80")
	_check(flow.density(R.TORSO) > 1.2 and flow.density(R.RIGHT_ARM) < 0.85, "defence wraps the torso and thins the limbs")

	# 4. Close-ups of the smoke.
	rig.distance = 2.2
	rig.set_view(deg_to_rad(150), deg_to_rad(-6))
	await t.wait(0.8)
	await t.shot("r05_aura_defence_close")
	nen.set_ryu_bias(0.6)
	await t.wait(0.25)
	await t.shot("r06_aura_shifting")
	await t.wait(1.2)
	await t.shot("r07_aura_offence_close")

	# 5. Back to even: the readout fades; the wheel zooms again.
	nen.set_ryu_bias(0.0)
	await t.wait(4.0)
	_check(hud != null and hud._shown < 0.05, "back at 50/50 the readout fades away (%.2f)" % (hud._shown if hud else -1.0))
	var before := rig.distance
	await _wheel(false)
	await t.wait(0.2)
	_check(flow.target_bias == 0.0 and rig.distance > before, "without guard the wheel zooms the camera (%.1f -> %.1f)" % [before, rig.distance])
	rig.distance = 3.4
	await t.shot("r08_back_even")

	# 6. Reading Tsumugi.
	await _read_partner()

	# 7. Retina scale.
	nen.set_ryu_bias(0.4)
	player.teleport(Vector3(0, 0, 4), PI)
	rig.set_view(deg_to_rad(160), deg_to_rad(-10))
	var settings: Node = t.get_tree().root.get_node("Settings")
	var window_size: Vector2i = t.get_tree().root.size
	settings.autotest = false
	settings.apply_all()
	settings.autotest = true
	await t.wait(1.2)
	t.log_line("retina scale=%.2f" % t.get_tree().root.content_scale_factor)
	await t.shot("r11_retina_split")
	t.get_tree().root.content_scale_factor = 1.0
	t.get_tree().root.size = window_size
	settings.apply_all()
	nen.set_ryu_bias(0.0)
	await t.wait(1.0)


func _read_partner() -> void:
	var partner := t.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	if partner == null:
		t.log_line("no sparring partner in the scene: reading skipped")
		return
	var read := t.get_tree().root.get_node_or_null(^"RyuSplitRead") as RyuSplitRead
	_check(read != null, "the Gyo read overlay exists")
	var front := partner.global_basis.z
	front.y = 0.0
	front = front.normalized() if front.length() > 0.1 else Vector3.FORWARD
	var at := partner.global_position + front * 4.0
	at.y = partner.global_position.y
	player.teleport(at, atan2(-front.x, -front.z))
	rig.set_view(atan2(front.x, front.z) + 0.6, deg_to_rad(-10))
	rig.distance = 3.6
	await t.wait(0.5)
	await t.press_once("lock_on")
	await t.wait(0.8)
	t.log_line("lock target=%s" % (player.combat.lock_target().name if player.combat.lock_target() else "none"))
	# Outside a bout her own brain keeps her even (SparringPartner._step_guard),
	# so the suite pins a lean for her, at free-training reach.
	var focus := partner.flow.stats.ryu_max_focus
	partner.flow.stats.ryu_max_focus = maxf(focus, 0.55)
	await _pin_partner(partner, 0.6, 1.5)
	_check(read != null and not read.visible, "without Gyo nothing reads her split")
	var aura := partner.aura_view
	t.log_line("partner bias=%.2f limit=%.2f split_read=%.2f shown torso=%.2f arm=%.2f" % [partner.flow.bias,
		partner.flow.bias_limit, aura.split_read, aura.shown_density(R.TORSO), aura.shown_density(R.RIGHT_ARM)])
	_check(absf(aura.shown_density(R.TORSO) - 1.0) < 0.15, "without Gyo her regions look even")
	await t.shot("r09_partner_no_gyo")
	flow.gyo = true
	await _pin_partner(partner, 0.6, 2.0)
	t.log_line("gyo read=%.2f shown torso=%.2f arm=%.2f label=%.2f" % [aura.split_read, aura.shown_density(R.TORSO),
		aura.shown_density(R.RIGHT_ARM), read._shown_bias if read else 0.0])
	_check(read != null and read.visible and absf(read._shown_bias - partner.flow.bias) < 0.08, "with Gyo her split reads over her head")
	_check(aura.shown_density(R.RIGHT_ARM) > aura.shown_density(R.TORSO) * 1.6, "with Gyo her fists burn thicker than her torso")
	await _pin_partner(partner, 0.6, 0.0, "r10_partner_gyo_offence")
	await _pin_partner(partner, -0.6, 2.0)
	t.log_line("defence: shown torso=%.2f arm=%.2f label=%.2f" % [aura.shown_density(R.TORSO),
		aura.shown_density(R.RIGHT_ARM), read._shown_bias if read else 0.0])
	_check(aura.shown_density(R.TORSO) > aura.shown_density(R.RIGHT_ARM) * 1.6, "a defence lean wraps her torso under Gyo")
	await _pin_partner(partner, -0.6, 0.0, "r10b_partner_gyo_defence")
	flow.gyo = false
	await _pin_partner(partner, 0.6, 1.5, "r10c_partner_gyo_released")
	partner.flow.stats.ryu_max_focus = focus
	partner.flow.set_bias(0.0)
	await t.press_once("lock_on")
	await t.wait(0.8)


## Holds `partner`'s lean at `value` for `seconds` (every physics frame,
## over her brain's own choice), then takes the screenshot `shot` if given.
func _pin_partner(partner: SparringPartner, value: float, seconds: float, shot := "") -> void:
	var left := seconds
	while left > 0.0:
		partner.flow.bias = value
		partner.flow.target_bias = value
		await t.get_tree().physics_frame
		left -= 1.0 / Engine.physics_ticks_per_second
	partner.flow.bias = value
	partner.flow.target_bias = value
	if shot != "":
		await t.shot(shot)


## One wheel notch, as the mouse sends it: press and release together.
func _wheel(up: bool) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	press.pressed = true
	press.factor = 1.0
	Input.parse_input_event(press)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	Input.parse_input_event(release)
	await t.get_tree().physics_frame
	await t.get_tree().physics_frame
	await t.get_tree().physics_frame


func _log_densities(label: String) -> void:
	t.log_line("%s: bias=%.2f fist=%.2f leg=%.2f torso=%.2f head=%.2f" % [label, flow.bias, flow.density(R.RIGHT_ARM),
		flow.density(R.LEFT_LEG), flow.density(R.TORSO), flow.density(R.HEAD)])


func _check(ok: bool, label: String) -> void:
	t.log_line("%s %s" % ["PASS" if ok else "FAIL", label])
