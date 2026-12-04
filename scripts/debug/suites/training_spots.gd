extends RefCounted
## The valley's training spots, played as an apprentice (progress recorded):
## the meditation stone (breathing with Zetsu and Ten), the waterfall (Ten
## under the falls' pressure, the water parting round the aura), the boulder
## yard (Ren, Ryu into the arms, a stone near the limit) and the candle shrine
## (a thread of aura to the leaf without stirring the flames). Each is entered
## through the real interact input (nearest-target rule), driven with
## simulated input, photographed with the aura, and its strain and gains
## logged. Free training (sandbox) is restored at the end. Run with
##   godot --path . -- --autotest=<dir> --suite=training_spots

const T := NenProgress.Technique
const Q := NenProgress.Quality

var _t
var _progress: NenProgress


func run(t) -> void:
	_t = t
	var store: Node = t.get_node("/root/Progress")
	var root: Window = t.get_tree().root
	var ui = root.get_node_or_null("NenProgressUi")
	var nen: NenController = t.player.nen
	var rig = t.player.camera_rig
	if TrainingSpots.all().is_empty():
		t.log_line("training_spots: no TrainingSpots in the scene")
		return
	var clock := WorldTime.current
	if clock:
		clock.drive(true)
		clock.running = false
		clock.set_hour(15.0)

	# An apprentice: awake, with the four nodes' basics and a little Ryu.
	store.start_apprenticeship()
	await t.wait(0.5)
	store.data.awaken(NenProgress.Awakening.FORCED)
	if ui:
		await t.wait_until(func() -> bool: return not ui.reveal.is_playing(), 10.0)
	for tech: int in [T.TEN, T.ZETSU, T.REN, T.KEN, T.GYO, T.IN, T.RYU]:
		store.data.unlock(tech)
	store.data.proficiency[T.TEN] = 0.55
	store.data.proficiency[T.REN] = 0.4
	store.data.proficiency[T.RYU] = 0.3
	await t.wait(0.5)
	if ui:
		ui.reveal._queue.clear()
		await t.wait_until(func() -> bool: return not ui.reveal.is_playing(), 10.0)
	_progress = nen.progress
	t.log_line("apprentice: sandbox=%s mode=%s reserve=%.0f/%.0f" % [_progress.sandbox if _progress else true,
		AuraState.MODE_NAMES[nen.aura.mode], nen.aura.reserve, nen.aura.stats.reserve_max])

	# --- Meditation stone ---------------------------------------------------------
	var stone: TrainingSpot = TrainingSpots.get_spot(TrainingSpots.KIND_MEDITATION)
	await _approach(stone, deg_to_rad(40), -14.0, 3.6)
	await t.shot("s01_meditation_prompt")
	await _interact()
	await t.wait(0.4)
	t.log_line("meditation: entered by interact=%s" % stone.in_session)
	if not stone.in_session:
		stone.begin(t.player)
	_progress.fatigue = 0.5
	t.press_once("zetsu")
	var fatigue_before := _progress.fatigue
	await _breathe(stone, 9.0)
	_log(stone, "meditation zetsu")
	t.log_line("   fatigue %.3f -> %.3f (Zetsu rest)" % [fatigue_before, _progress.fatigue])
	await t.shot("s02_meditation_zetsu")
	t.press_once("zetsu")
	await _breathe(stone, 6.0, "s03_meditation_ten")
	_log(stone, "meditation ten")
	# Breathing against the guide: focus should fall.
	var good := stone.focus
	Input.action_press("interact")
	await t.wait(5.0)
	Input.action_release("interact")
	t.log_line("   focus with a held breath: %.2f (was %.2f)" % [stone.focus, good])
	# At night by the lantern.
	if clock:
		clock.set_hour(22.5)
		rig.set_view(deg_to_rad(60), deg_to_rad(-12))
		rig.distance = 4.0
		await _breathe(stone, 3.0, "s04_meditation_night")
		clock.set_hour(15.0)
	# Moving stands the player up.
	Input.action_press("move_forward")
	await t.wait(0.5)
	Input.action_release("move_forward")
	await t.wait(0.4)
	t.log_line("meditation: ended by moving=%s" % (not stone.in_session))
	if stone.in_session:
		stone.end()

	# --- Waterfall -----------------------------------------------------------------
	var falls: WaterfallSpot = TrainingSpots.get_spot(TrainingSpots.KIND_WATERFALL)
	await _approach(falls, deg_to_rad(225 - 180 + 20), -6.0, 4.5)
	await t.shot("s10_falls_prompt")
	await _interact()
	await t.wait(0.4)
	if not falls.in_session:
		falls.begin(t.player)
	rig.set_view(atan2(WorldSites.FALLS_FACING.x, WorldSites.FALLS_FACING.z) + deg_to_rad(25), deg_to_rad(-4))
	rig.distance = 4.5
	var reserve_before: float = nen.aura.reserve
	var peak := 0.0
	var shots := 0
	var elapsed := 0.0
	while elapsed < 12.0:
		await t.get_tree().process_frame
		elapsed += t.get_process_delta_time()
		peak = maxf(peak, falls.pressure)
		if shots == 0 and elapsed > 2.0:
			await t.shot("s11_falls_ten")
			shots += 1
		elif shots == 1 and falls.pressure > WaterfallSpot.SURGE.x:
			await t.shot("s12_falls_surge")
			shots += 1
	_log(falls, "waterfall ten")
	t.log_line("   pressure peak %.2f shell %.2f reserve %.0f -> %.0f" % [peak, falls.shell, reserve_before, nen.aura.reserve])
	Input.action_press("ren")
	await t.wait(2.0)
	await t.shot("s13_falls_ren")
	_log(falls, "waterfall ren")
	Input.action_release("ren")
	t.press_once("zetsu")
	await t.wait(1.5)
	await t.shot("s14_falls_zetsu")
	t.log_line("   zetsu: shell %.2f (the water falls on the body)" % falls.shell)
	t.press_once("zetsu")
	if clock:
		clock.set_hour(22.5)
		await t.wait(1.2)
		await t.shot("s15_falls_night")
		clock.set_hour(15.0)
	falls.end()
	await t.wait(0.8)

	# --- Boulder yard ---------------------------------------------------------------
	var yard: BoulderYard = TrainingSpots.get_spot(TrainingSpots.KIND_BOULDERS)
	for i in [1, 2]:
		t.player.teleport(yard.stand_for(i) + Vector3(0, 0, 0.6), 0.0)
		rig.set_view(deg_to_rad(120), deg_to_rad(-10))
		rig.distance = 4.2
		await t.wait(0.8)
		if i == 1:
			await t.shot("s20_boulders_prompt")
		await _interact()
		await t.wait(0.3)
		if not yard.in_session:
			yard.begin(t.player)
		Input.action_press("ren")
		var at := 0.0
		var shot_taken := false
		while at < 7.0:
			await t.get_tree().process_frame
			at += t.get_process_delta_time()
			if not shot_taken and yard.phase == BoulderYard.Phase.HOLD:
				await t.shot("s21_boulders_lift_%d" % int(yard.stones[i].weight))
				shot_taken = true
		if not shot_taken:
			await t.shot("s21_boulders_strain_%d" % int(yard.stones[i].weight))
		_log(yard, "boulders %d kg" % int(yard.stones[i].weight))
		t.log_line("   capacity %.0f kg ratio %.2f lifts %d arms %.2f" % [yard.capacity(), yard.ratio, yard.lifts, yard._arm_share])
		Input.action_release("ren")
		await t.wait(0.4)
		yard.end()
		await t.wait(0.8)

	# --- Candle shrine --------------------------------------------------------------
	var shrine: CandleShrine = TrainingSpots.get_spot(TrainingSpots.KIND_CANDLES)
	await _approach(shrine, deg_to_rad(150), -16.0, 3.0)
	await t.shot("s30_candles_prompt")
	await _interact()
	await t.wait(0.4)
	if not shrine.in_session:
		shrine.begin(t.player)
	rig.set_view(deg_to_rad(205), deg_to_rad(-20))
	rig.distance = 2.6
	var steady := 0.0
	var count := 0
	elapsed = 0.0
	while elapsed < 12.0:
		await t.get_tree().process_frame
		var dt: float = t.get_process_delta_time()
		elapsed += dt
		# Feed toward the band's middle.
		if shrine.thread < shrine.band - 0.01:
			Input.action_press("interact")
		else:
			Input.action_release("interact")
		if elapsed > 3.0:
			steady += shrine.focus
			count += 1
		if absf(elapsed - 6.0) < dt:
			await t.shot("s31_candles_thread")
	Input.action_release("interact")
	_log(shrine, "candles steady")
	t.log_line("   mean focus %.2f flames out %d" % [steady / maxf(count, 1), shrine.flames_out])
	# Gyo widens the band.
	t.press_once("gyo")
	await t.wait(0.3)
	t.log_line("   gyo band %.3f (plain %.3f)" % [shrine.half_band, CandleShrine.HALF_BAND])
	t.press_once("gyo")
	# Pour it on: the flames gutter and go out.
	Input.action_press("interact")
	await t.wait(3.5)
	await t.shot("s32_candles_overfed")
	Input.action_release("interact")
	t.log_line("   overfed: pressure %.2f flames out %d" % [shrine.pressure, shrine.flames_out])
	_log(shrine, "candles overfed")
	shrine.end()
	await t.wait(0.5)

	# --- API for wanderers ------------------------------------------------------------
	var nearest := TrainingSpots.nearest(TrainingSpots.KIND_MEDITATION, Vector3.ZERO)
	t.log_line("api: nearest meditation=%s free=%s seat=%s pose=%s" % [nearest.name, nearest.is_free(), nearest.seat().origin, nearest.pose_hint()])

	t.log_line("totals: Q %.1f O %.1f C %.1f fatigue %.2f prof Ten %.3f Zetsu %.3f Ren %.3f Ryu %.3f In %.3f" % [
		_progress.experience[Q.QUANTITY], _progress.experience[Q.OUTPUT], _progress.experience[Q.CONTROL],
		_progress.fatigue, _progress.proficiency.get(T.TEN, 0.0), _progress.proficiency.get(T.ZETSU, 0.0),
		_progress.proficiency.get(T.REN, 0.0), _progress.proficiency.get(T.RYU, 0.0), _progress.proficiency.get(T.IN, 0.0)])

	# Free training records nothing.
	store.start_free_training()
	await t.wait(0.6)
	stone.begin(t.player)
	await t.wait(3.0)
	t.log_line("sandbox: gains %s" % stone.gained)
	await t.shot("s40_sandbox_meditation")
	stone.end()
	if clock:
		clock.drive(false)
	await t.wait(0.5)


## Walks up to `spot` (teleport a step short of its interact point) and frames it.
func _approach(spot: TrainingSpot, yaw: float, pitch_deg: float, distance: float) -> void:
	var at := spot.interact_point()
	var back := spot.seat().basis.z * 0.8
	_t.player.teleport(at + back, yaw + PI)
	_t.player.camera_rig.set_view(yaw, deg_to_rad(pitch_deg))
	_t.player.camera_rig.distance = distance
	await _t.wait(0.8)
	_t.log_line("%s: prompt shown=%s claims=%s" % [spot.title, spot._prompt.visible, spot.claims(_t.player)])


## Presses interact the way a key does (through _unhandled_input).
func _interact() -> void:
	var down := InputEventAction.new()
	down.action = &"interact"
	down.pressed = true
	Input.parse_input_event(down)
	await _t.get_tree().physics_frame
	await _t.get_tree().physics_frame
	var up := InputEventAction.new()
	up.action = &"interact"
	up.pressed = false
	Input.parse_input_event(up)
	await _t.get_tree().physics_frame


## Breathes with the stone's guide for `seconds` (a screenshot halfway if `shot`).
func _breathe(stone: MeditationStone, seconds: float, shot := "") -> void:
	var elapsed := 0.0
	var taken := shot == ""
	while elapsed < seconds:
		await _t.get_tree().process_frame
		elapsed += _t.get_process_delta_time()
		if stone.guide_rising():
			Input.action_press("interact")
		else:
			Input.action_release("interact")
		if not taken and elapsed > seconds * 0.5:
			await _t.shot(shot)
			taken = true
	Input.action_release("interact")


func _log(spot: TrainingSpot, label: String) -> void:
	var aura := _t.player.nen.aura as AuraState
	_t.log_line("%s: in=%s t=%.1f focus=%.2f strain=%.2f gained Q %.2f O %.2f C %.2f mode=%s I=%.2f AP=%.0f fatigue=%.2f" % [
		label, spot.in_session, spot.session_time, spot.focus, spot.strain, spot.gained[Q.QUANTITY], spot.gained[Q.OUTPUT],
		spot.gained[Q.CONTROL], AuraState.MODE_NAMES[aura.mode], aura.intensity, aura.reserve, _progress.fatigue if _progress else 0.0])
