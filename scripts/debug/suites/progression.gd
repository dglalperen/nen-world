extends RefCounted
## Progression, end to end: an unawakened apprentice (dormant, no Nen input),
## a forced awakening (the gush, the scroll), learning Ten (the leak settles),
## locked techniques refusing, a novice's Ten flickering under Ren, novice vs
## master Gyo at a training dummy, novice vs master En, a novice's spilling
## Ko, growth toasts from training at the limit, exhaustion and Zetsu
## recovery, and the journal. Restores free training (sandbox) at the end and
## checks the live stats are exactly the base again. Run with
##   godot --path . -- --autotest=<dir> --suite=progression

const T := NenProgress.Technique
const Q := NenProgress.Quality


func run(t) -> void:
	var store: Node = t.get_node("/root/Progress")
	var nen: NenController = t.player.nen
	var flow := nen.flow
	var rig = t.player.camera_rig
	var root: Window = t.get_tree().root
	var ui: ProgressUi = root.get_node("NenProgressUi")
	var journal: Journal = root.get_node("NenJournal")
	var sandbox_stats := _snapshot(nen.aura.stats)
	var type_known_before := nen.type_known

	t.player.teleport(Vector3(0, 0, 6), PI)
	rig.set_view(deg_to_rad(160), deg_to_rad(-8))
	rig.distance = 3.0

	# --- Unawakened -------------------------------------------------------------
	store.start_apprenticeship()
	await t.wait(2.0)
	t.log_line("dormant: mode=%s intensity=%.2f reserve=%.0f/%.0f" % [AuraState.MODE_NAMES[nen.aura.mode],
		nen.aura.intensity, nen.aura.reserve, nen.aura.stats.reserve_max])
	await t.shot("p01_dormant")
	t.press_once("ren")
	t.press_once("gyo")
	Input.action_press("en")
	Input.action_press("ko")
	await t.wait(0.5)
	Input.action_release("en")
	Input.action_release("ko")
	t.log_line("dormant after Nen input: mode=%s gyo=%s en=%.2f ko=%.2f" % [AuraState.MODE_NAMES[nen.aura.mode],
		flow.gyo, flow.en_radius, flow.ko_charge])

	# --- Forced awakening -------------------------------------------------------
	store.data.awaken(NenProgress.Awakening.FORCED)
	await t.wait(0.2)
	await t.shot("p02a_awakening_gush")
	await t.wait(1.4)
	await t.shot("p02b_awakening_scroll")
	await t.wait(1.8)
	await t.shot("p02c_awakening_scroll_named")
	await t.wait_until(func() -> bool: return not ui.reveal.is_playing(), 8.0)
	await t.wait(0.5)
	t.log_line("forced awake: mode=%s leak=%.1f AP/s reserve=%.0f/%.0f" % [AuraState.MODE_NAMES[nen.aura.mode],
		nen.aura.stats.leak_rate, nen.aura.reserve, nen.aura.stats.reserve_max])
	await t.shot("p03_forced_leaking")

	# Ren isn't learned: refused, with a flicker on the HUD.
	var refusals := []
	nen.technique_refused.connect(func(technique: int) -> void: refusals.append(technique))
	t.press_once("ren")
	await t.wait(0.15)
	await t.shot("p04a_ren_refused")
	t.log_line("refused: %s mode=%s" % [refusals.map(func(x: int) -> String: return NenProgress.TECHNIQUE_NAMES[x]),
		AuraState.MODE_NAMES[nen.aura.mode]])

	# --- Learning Ten --------------------------------------------------------------
	store.data.unlock(T.TEN)
	await t.wait(1.6)
	await t.shot("p05a_ten_scroll_brushing")
	await t.wait(1.7)
	await t.shot("p05b_ten_scroll_sealed")
	await t.wait_until(func() -> bool: return not ui.reveal.is_playing(), 8.0)
	t.log_line("ten learned: mode=%s stability=%.2f upkeep=%.2f" % [AuraState.MODE_NAMES[nen.aura.mode],
		nen.aura.stats.ten_stability, nen.aura.stats.ten_upkeep])
	t.press_once("gyo")
	await t.wait(0.1)
	await t.shot("p05c_locked_chips_gyo_refused")

	for technique in [T.ZETSU, T.REN, T.GYO, T.EN, T.KEN, T.KO]:
		store.data.unlock(technique)
	await t.wait(0.3)
	ui.reveal._queue.clear()
	await t.wait_until(func() -> bool: return not ui.reveal.is_playing(), 8.0)
	nen.aura.reserve = nen.aura.stats.reserve_max

	# --- A novice's Ten under strain ---------------------------------------------
	Input.action_press("ren")
	await t.wait(1.2)
	await t.shot("p06a_novice_ren_flicker")
	await t.wait(0.13)
	await t.shot("p06b_novice_ren_flicker_later")
	t.log_line("novice ren: ceiling=%.2f intensity=%.2f ten_leak=%.2f AP/s" % [nen.aura.stats.ren_ceiling,
		nen.aura.intensity, nen.aura.ten_leak])
	Input.action_release("ren")
	await t.wait(0.8)

	# --- Gyo at a training dummy: novice, then master ------------------------------
	var dummy: Node3D = t.get_tree().get_first_node_in_group("training_dummy")
	if dummy:
		var to_dummy := dummy.global_position + dummy.global_basis.z * 3.2
		t.player.teleport(Vector3(to_dummy.x, dummy.global_position.y, to_dummy.z), 0.0)
		t.player.face(atan2(dummy.global_position.x - to_dummy.x, dummy.global_position.z - to_dummy.z))
		var yaw: float = atan2(to_dummy.x - dummy.global_position.x, to_dummy.z - dummy.global_position.z)
		rig.set_view(yaw + 0.35, deg_to_rad(-10))
		rig.distance = 3.6
	nen.aura.reserve = nen.aura.stats.reserve_max
	await t.wait(0.6)
	var gyo_trace := await _gyo_trace(t, flow)
	t.log_line("novice gyo strength at 0.25/0.5/1.0/1.5 s: %s clarity=%.2f" % [gyo_trace, nen.aura.stats.gyo_clarity])
	await t.shot("p07_gyo_novice_faint")
	t.press_once("gyo")
	await t.wait(0.8)

	var data: NenProgress = store.data
	data.proficiency[T.GYO] = 1.0
	data.experience[Q.CONTROL] = 4000.0
	nen._recompute_stats()
	gyo_trace = await _gyo_trace(t, flow)
	t.log_line("master gyo strength at 0.25/0.5/1.0/1.5 s: %s clarity=%.2f" % [gyo_trace, nen.aura.stats.gyo_clarity])
	await t.shot("p08_gyo_master_crisp")
	t.press_once("gyo")
	await t.wait(0.6)
	data.experience[Q.CONTROL] = 0.0
	nen._recompute_stats()

	# --- Strikes at the dummy: Ryu and Ko learn from hits ------------------------
	if dummy:
		data.unlock(T.RYU)
		ui.reveal._queue.clear()
		data.fatigue = 0.0
		var ryu_before := data.skill(T.RYU)
		var control_before: float = data.experience[Q.CONTROL]
		var front := dummy.global_basis.z
		front.y = 0.0
		front = front.normalized()
		var spot := dummy.global_position + front * 0.78
		var facing := atan2(-front.x, -front.z)
		t.player.teleport(Vector3(spot.x, 0.0, spot.z), facing)
		rig.set_view(facing + PI + deg_to_rad(25), deg_to_rad(-12))
		rig.distance = 3.2
		await t.wait(0.8)
		var hits := []
		t.player.combat.struck.connect(func(_target: Object, result: DamageModel.Result) -> void:
			if result: hits.append("%.1f/%.1f %s" % [result.attacker_density, result.defender_density,
				DamageModel.VERDICT_LABELS[result.verdict]]))
		for i in 4:
			t.press_once("attack")
			await t.wait(0.75)
		t.log_line("ryu strikes: hits=%s ryu %.3f -> %.3f control xp %.2f -> %.2f" % [hits, ryu_before, data.skill(T.RYU),
			control_before, data.experience[Q.CONTROL]])
		nen.aura.reserve = nen.aura.stats.reserve_max
		var ko_before := data.skill(T.KO)
		Input.action_press("ko")
		await t.wait(2.8)
		t.press_once("attack")
		await t.wait(0.2)
		Input.action_release("ko")
		await t.wait(1.0)
		t.log_line("ko hit: hits=%d ko %.3f -> %.3f" % [hits.size(), ko_before, data.skill(T.KO)])

	# --- En: novice, then master -----------------------------------------------------
	t.player.teleport(Vector3(-8.5, 0, -3.5), deg_to_rad(90) + PI)
	rig.set_view(deg_to_rad(80), deg_to_rad(-22))
	rig.distance = 5.5
	nen.aura.reserve = nen.aura.stats.reserve_max
	await t.wait(0.5)
	Input.action_press("en")
	await t.wait(2.6)
	t.log_line("novice en: radius=%.2f max=%.2f cost=%.2f AP/s steadiness=%.2f" % [flow.en_radius,
		nen.aura.stats.en_max_radius, nen.aura.technique_drain, nen.aura.stats.en_steadiness])
	await t.shot("p09_en_novice")
	Input.action_release("en")
	await t.wait(1.0)
	data.proficiency[T.EN] = 1.0
	data.experience[Q.CONTROL] = 4000.0
	nen._recompute_stats()
	nen.aura.reserve = nen.aura.stats.reserve_max
	rig.distance = 11.0
	rig.set_view(deg_to_rad(80), deg_to_rad(-34))
	Input.action_press("en")
	await t.wait(3.6)
	t.log_line("master en: radius=%.2f max=%.2f cost=%.2f AP/s detected=%d" % [flow.en_radius,
		nen.aura.stats.en_max_radius, nen.aura.technique_drain, nen.en_contacts])
	await t.shot("p10_en_master")
	Input.action_release("en")
	await t.wait(1.0)
	data.proficiency[T.EN] = NenProgress.UNLOCK_PROFICIENCY
	data.experience[Q.CONTROL] = 0.0
	nen._recompute_stats()

	# --- A novice's Ko spills ----------------------------------------------------------
	t.player.teleport(Vector3(0, 0, 6), PI)
	rig.set_view(deg_to_rad(200), deg_to_rad(-6))
	rig.distance = 2.4
	nen.aura.reserve = nen.aura.stats.reserve_max
	await t.wait(0.5)
	Input.action_press("ko")
	await t.wait(2.6)
	t.log_line("novice ko: charge=%.2f limit=%.2f rate=%.2f spill=%.2f" % [flow.ko_charge, flow.ko_limit,
		nen.aura.stats.ko_charge_rate, nen.aura.stats.ko_spill])
	await t.shot("p11_ko_novice_spill")
	Input.action_release("ko")
	await t.wait(1.0)

	# --- Training at the limit: growth toasts, exhaustion, Zetsu recovery ---------------
	rig.distance = 3.4
	rig.set_view(deg_to_rad(160), deg_to_rad(-8))
	data.fatigue = 0.0
	nen.aura.reserve = nen.aura.stats.reserve_max
	var grew := []
	data.quality_grew.connect(func(q: int, v: float) -> void: grew.append("%s %.2f" % [NenProgress.QUALITY_NAMES[q], v]))
	var xp_before: Dictionary = data.experience.duplicate()
	var ceiling_before := nen.aura.stats.ren_ceiling
	Input.action_press("ren")
	await t.wait(3.0)
	await t.shot("p12_toast_output_grows")
	await t.wait_until(func() -> bool: return nen.aura.is_exhausted, 25.0)
	Input.action_release("ren")
	t.log_line("ren to exhaustion: grew=%s fatigue=%.2f ceiling %.2f -> %.2f output xp %.1f -> %.1f quantity xp %.1f -> %.1f" % [
		grew, data.fatigue, ceiling_before, nen.aura.stats.ren_ceiling, xp_before[Q.OUTPUT], data.experience[Q.OUTPUT],
		xp_before[Q.QUANTITY], data.experience[Q.QUANTITY]])
	await t.wait_until(func() -> bool: return not nen.aura.is_exhausted, 10.0)
	var fatigue_tired := data.fatigue
	var quantity_before: float = data.experience[Q.QUANTITY]
	t.press_once("zetsu")
	await t.wait(4.0)
	await t.shot("p13_zetsu_recovery")
	t.log_line("zetsu recovery 4 s: fatigue %.2f -> %.2f quantity xp %.1f -> %.1f mode=%s" % [fatigue_tired, data.fatigue,
		quantity_before, data.experience[Q.QUANTITY], AuraState.MODE_NAMES[nen.aura.mode]])
	t.press_once("zetsu")
	await t.wait(0.4)

	# --- The journal ----------------------------------------------------------------------
	journal.open()
	await t.wait(1.0)
	t.log_line("journal open: paused=%s" % t.get_tree().paused)
	await t.shot("p14_journal")
	journal.close()
	await t.wait(0.4)
	nen.type_known = true
	data.unlock(T.HATSU)
	ui.reveal._queue.clear()
	data.proficiency[T.TEN] = 0.62
	data.proficiency[T.GYO] = 0.3
	journal.open()
	await t.wait(1.0)
	await t.shot("p15_journal_type_known")
	journal.close()
	await t.wait(0.5)
	t.log_line("journal closed: paused=%s" % t.get_tree().paused)
	await t.wait_until(func() -> bool: return not ui.reveal.is_playing(), 8.0)

	# --- Back to free training -----------------------------------------------------------
	nen.type_known = type_known_before
	store.start_free_training()
	await t.wait(0.8)
	var same := _snapshot(nen.aura.stats) == sandbox_stats
	t.log_line("sandbox restored: stats identical=%s mode=%s all unlocked=%s ryu=%s" % [same,
		AuraState.MODE_NAMES[nen.aura.mode], nen.knows(T.HATSU) and nen.knows(T.RYU), flow.ryu_enabled])
	await t.shot("p16_sandbox_restored")


## Holds Gyo for 1.5 s and returns its strength at 0.25 / 0.5 / 1.0 / 1.5 s.
func _gyo_trace(t, flow: AuraFlow) -> String:
	t.press_once("gyo")
	var trace: Array[String] = []
	var elapsed := 0.0
	for mark: float in [0.25, 0.5, 1.0, 1.5]:
		await t.wait(mark - elapsed)
		elapsed = mark
		trace.append("%.2f" % flow.gyo_strength)
	return " ".join(trace)


func _snapshot(stats: NenStats) -> Dictionary:
	var values := {}
	for property in stats.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			values[property.name] = stats.get(property.name)
	return values
