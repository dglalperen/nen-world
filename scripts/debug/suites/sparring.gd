extends RefCounted
## Sparring playtest: a dummy's telegraphed counter-strikes, taken open and
## then caught on the guard.

var t: Node
var player: Player
var rig: CameraRig
var dummy: TrainingDummy
var _results: Array = []


func run(test: Node) -> void:
	t = test
	player = t.player
	rig = player.camera_rig
	dummy = t.get_tree().current_scene.find_child("Dummy1", true, false) as TrainingDummy
	if dummy == null:
		t.log_line("sparring: no Dummy1")
		return
	dummy.spar_strike.connect(func(result: DamageModel.Result, high: bool) -> void:
		_results.append(result)
		t.log_line("spar strike %s: %s" % ["high" if high else "body",
			"missed" if result == null else "%.1f dmg blocked=%s region=%s" % [result.damage, result.blocked, AuraFlow.REGION_NAMES[result.region]]]))
	var out := dummy.global_basis.z
	out.y = 0.0
	out = out.normalized()
	var spot := dummy.global_position + out * 1.25
	var face := atan2(-out.x, -out.z)
	player.teleport(spot, face)
	rig.distance = 3.0
	rig.set_view(face + deg_to_rad(80), deg_to_rad(-10))
	await t.wait(0.8)
	await t.shot("sp01_prompt")

	# Open: no guard.
	var health_before: float = player.combat.health
	dummy.start_sparring(player)
	dummy._spar_timer = 0.3
	await t.wait_until(func() -> bool: return dummy._spar == dummy.Spar.WINDUP, 3.0)
	await t.wait(dummy.spar_windup * 0.7)
	await t.shot("sp02_windup")
	await t.wait_until(func() -> bool: return dummy._spar == dummy.Spar.SWING, 2.0)
	await t.wait(0.07)
	await t.shot("sp03_swing")
	await t.wait(0.4)
	t.log_line("open: health %.1f -> %.1f" % [health_before, player.combat.health])
	var open_loss := health_before - player.combat.health
	_check("an open counter lands", open_loss > 0.0, "%.1f" % open_loss)

	# Guarded: raise the guard during the next wind-up.
	await t.wait_until(func() -> bool: return dummy._spar == dummy.Spar.WINDUP, 5.0)
	player.teleport(spot, face)
	Input.action_press("guard")
	health_before = player.combat.health
	await t.wait_until(func() -> bool: return dummy._spar == dummy.Spar.SWING, 2.0)
	await t.wait(0.07)
	await t.shot("sp04_blocked")
	await t.wait(0.4)
	Input.action_release("guard")
	t.log_line("guarded: health %.1f -> %.1f" % [health_before, player.combat.health])
	var last: DamageModel.Result = _results.back() if not _results.is_empty() else null
	_check("the guard takes the counter", last != null and last.blocked and health_before - player.combat.health < open_loss,
		"outcome=%s" % (GuardState.Outcome.keys()[last.outcome] if last else "-"))

	# Out of reach: it swings at air.
	await t.wait_until(func() -> bool: return dummy._spar == dummy.Spar.WINDUP, 5.0)
	player.teleport(spot + out * 1.5, face)
	await t.wait_until(func() -> bool: return dummy._spar == dummy.Spar.RECOVER, 2.0)
	dummy.stop_sparring()
	t.log_line("sparring=%s results=%d" % [dummy.sparring, _results.size()])
	await t.wait(0.3)


func _check(label: String, ok: bool, detail := "") -> void:
	t.log_line("%s %s  %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		push_error("[sparring] check failed: " + label)
