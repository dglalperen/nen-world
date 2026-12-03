extends RefCounted
## Nen and combat audio. Master is muted in scripted runs, so this checks what
## *would* be heard: every one-shot is logged by NenSfx ("[nen_audio] ..."),
## loop levels are read from NenAudio. It drives each aura state and technique
## and checks:
## - the right sound plays for each state change, and the continuous layers
##   rise and fall with the state (Ten, Zetsu, leaking, Ren, Gyo, En, Ko);
## - the Ren burst plays on the same frame the shockwave starts, and impacts
##   (jab/cross/Ko) on the same frame the dummy takes the hit;
## - impacts follow the verdict (thin spot, normal, reinforced);
## - Foresight slows and muffles the world buses and leaves the Nen bus alone;
## - the SFX limiter is in place and voices stay under budget.
## Ends with "[audio_nen] RESULT ..." and a FAIL line per failed check.

const T := NenType.Type
const VOICE_BUDGET := 25

var t
var player: Player
var nen: NenController
var rig: CameraRig
var audio: Node
var fails: Array[String] = []
var checks := 0
var _hits: Array[Dictionary] = []


func run(t_) -> void:
	t = t_
	player = t.player
	nen = player.nen
	rig = player.camera_rig
	audio = player.get_node(^"NenAudio")
	for dummy: TrainingDummy in _dummies():
		dummy.hit_taken.connect(func(r: DamageModel.Result) -> void:
			_hits.append({"frame": Engine.get_process_frames(), "msec": Time.get_ticks_msec(),
				"verdict": r.verdict, "dummy": dummy.name}))
	_check(NenBuses.has_limiter(), "limiter on SFX")
	_check(AudioServer.get_bus_index(&"Combat") >= 0, "Combat bus exists")
	await _ten_zetsu_leak()
	await _ren()
	await _exhaustion()
	await _gyo_en()
	await _ko_and_strikes()
	await _foresight()
	await _hatsu()
	_check(audio.max_voices <= VOICE_BUDGET, "voices %d <= %d" % [audio.max_voices, VOICE_BUDGET])
	_summary()


# --- Aura states -------------------------------------------------------------------

func _ten_zetsu_leak() -> void:
	player.teleport(Vector3(0, 0, 4), PI)
	rig.set_view(deg_to_rad(160), deg_to_rad(-10))
	await t.wait(1.5)
	_levels("ten idle")
	_check(_level("ten") > 0.6, "Ten hum present at rest")
	var mark := Time.get_ticks_msec()
	t.press_once("zetsu")
	await t.wait(2.5)
	_levels("zetsu")
	_check(NenSfx.count(&"zetsu_close", mark) == 1, "zetsu_close once")
	_check(_level("ten") < 0.08, "Ten hum gone in Zetsu")
	mark = Time.get_ticks_msec()
	t.press_once("zetsu")
	await t.wait(1.5)
	_check(NenSfx.count(&"zetsu_open", mark) == 1, "zetsu_open once")
	_check(_level("ten") > 0.5, "Ten hum back after Zetsu")
	mark = Time.get_ticks_msec()
	t.press_once("ten_toggle")
	await t.wait(2.0)
	_levels("leaking")
	_check(NenSfx.count(&"leak_start", mark) == 1, "leak_start once")
	_check(_level("leak") > 0.5 and _level("ten") < 0.4, "leak drift replaces the hum")
	mark = Time.get_ticks_msec()
	t.press_once("ten_toggle")
	await t.wait(1.2)
	_check(NenSfx.count(&"leak_gather", mark) == 1, "leak_gather once")


func _ren() -> void:
	_refill()
	var visual := player.get_node(^"AuraVisual")
	var sync := {}
	var on_burst := func(_s: float) -> void:
		var e := NenSfx.last(&"ren_burst")
		sync.merge({"sound_frame": e.get("frame", -1), "frame": Engine.get_process_frames(),
			"shockwave_time": visual.get(&"_shockwave_time")}, true)
	nen.ren_burst.connect(on_burst)
	var mark := Time.get_ticks_msec()
	Input.action_press("ren")
	await t.wait(0.3)
	_levels("ren 0.3s")
	await t.wait(1.5)
	_levels("ren 1.8s")
	_check(NenSfx.count(&"ren_burst", mark) == 1, "ren_burst once")
	t.log_line("ren burst sync: %s" % sync)
	_check(sync.get("sound_frame", -2) == sync.get("frame", -1) and is_zero_approx(float(sync.get("shockwave_time", -1.0))),
		"ren burst on the shockwave's frame")
	_check(_level("ren_low") > 0.6, "Ren rumble up at full Ren")
	_check(_level("ren_high") > 0.2, "Ren roar up at full Ren")
	nen.ren_burst.disconnect(on_burst)
	mark = Time.get_ticks_msec()
	Input.action_release("ren")
	await t.wait(1.5)
	_check(NenSfx.count(&"ren_release", mark) == 1, "ren_release once")
	_check(_level("ren_low") < 0.2, "Ren rumble gone after Ren")
	await _ceremony()


## The divination ceremony's Ren is calm: a low pressure, no roar, so the
## water is heard; the glass trembles while aura pours in and the sign plays.
func _ceremony() -> void:
	var station := player.get_tree().current_scene.find_child("DivinationStation", true, false) as DivinationStation
	if station == null:
		t.log_line("no divination station: ceremony check skipped")
		return
	_refill()
	nen.set_nen_type(T.CONJURER)
	var away := station.away_direction()
	var start := station.stand_point() - away * 0.45
	start.y = 0.0
	player.teleport(start, atan2(away.x, away.z))
	await t.wait(1.0)
	var mark := Time.get_ticks_msec()
	Input.action_press("ren")
	await t.wait_until(func() -> bool: return station.phase == DivinationStation.Phase.SIGN, 6.0)
	var tremble: float = station.vessel.get_node(^"DivinationAudio")._tremble.gain
	await t.wait(1.0)
	_levels("ceremony sign")
	t.log_line("ceremony: tremble at sign start %.2f" % tremble)
	_check(_level("ren_high") < 0.05 and _level("ren_low") < 0.5, "ceremony Ren stays calm")
	_check(tremble > 0.4, "the glass trembles while aura pours in")
	_check(NenSfx.count(&"div_crystals", mark) == 1, "the Conjurer's sign is heard")
	Input.action_release("ren")
	await t.wait_until(func() -> bool: return station.phase == DivinationStation.Phase.IDLE, 8.0)
	nen.set_nen_type(T.ENHANCER)
	player.teleport(Vector3(0, 0, 4), PI)
	await t.wait(0.8)


func _exhaustion() -> void:
	nen.aura.reserve = 6.0
	var mark := Time.get_ticks_msec()
	Input.action_press("ren")
	await t.wait_until(func() -> bool: return nen.aura.is_exhausted, 6.0)
	Input.action_release("ren")
	await t.wait(1.0)
	_levels("exhausted")
	_check(NenSfx.count(&"exhaust", mark) == 1, "exhaust once")
	_check(NenSfx.count(&"zetsu_close", mark) == 0, "no zetsu_close on exhaustion")
	_check(_level("ten") < 0.15, "hum guttered out")
	await t.wait_until(func() -> bool: return not nen.aura.is_exhausted, 12.0)
	await t.wait(0.5)
	_check(NenSfx.count(&"recover", mark) == 1, "recover once")
	_refill()


func _gyo_en() -> void:
	player.teleport(Vector3(0, 0, 4), PI)
	await t.wait(0.5)
	var mark := Time.get_ticks_msec()
	t.press_once("gyo")
	await t.wait(1.5)
	_levels("gyo")
	_check(NenSfx.count(&"gyo_on", mark) == 1, "gyo_on once")
	_check(_level("gyo") > 0.5, "Gyo shimmer up")
	t.log_line("gyo reveals: %d" % NenSfx.count(&"gyo_reveal", mark))
	_check(NenSfx.count(&"gyo_reveal", mark) >= 1, "hidden aura revealed with a tone")
	t.press_once("gyo")
	await t.wait(1.0)
	_check(NenSfx.count(&"gyo_off", mark) == 1, "gyo_off once")

	var dummy: TrainingDummy = _dummies()[0]
	_stand_before(dummy, 3.5)
	await t.wait(0.6)
	mark = Time.get_ticks_msec()
	Input.action_press("en")
	await t.wait(2.0)
	_levels("en")
	_check(NenSfx.count(&"en_open", mark) == 1, "en_open once")
	_check(_level("en") > 0.4, "En field up")
	t.log_line("en pings: objects=%d nen users=%d" % [NenSfx.count(&"en_ping", mark), NenSfx.count(&"en_ping_nen", mark)])
	_check(NenSfx.count(&"en_ping_nen", mark) >= 1, "En pings a dummy")
	Input.action_release("en")
	await t.wait(1.5)
	_check(_level("en") < 0.1, "En field gone")


# --- Strikes -------------------------------------------------------------------------

func _ko_and_strikes() -> void:
	_refill()
	var dummy: TrainingDummy = _dummies()[1]
	_stand_before(dummy, 0.78)
	await t.wait(0.8)
	# Plain strikes: a swish each, an impact on the hit's frame.
	var mark := Time.get_ticks_msec()
	_hits.clear()
	for i in 4:
		_face_camera_forward()
		t.press_once("attack")
		await t.wait(0.26)
	await t.wait(0.8)
	var swishes := NenSfx.count(&"swish_jab", mark) + NenSfx.count(&"swish_cross", mark)
	var impacts := NenSfx.count(&"hit_normal", mark) + NenSfx.count(&"hit_weak", mark) + NenSfx.count(&"hit_reinforced", mark)
	t.log_line("strikes: swishes=%d impacts=%d hits=%d creaks=%d springs=%d" % [swishes, impacts, _hits.size(),
		NenSfx.count(&"dummy_creak", mark), NenSfx.count(&"dummy_spring", mark)])
	_check(swishes >= 3, "a swish per strike")
	_check(impacts == _hits.size() and impacts > 0, "an impact per hit")
	_check(_impacts_on_hit_frames(mark), "impacts on the hit's frame, matching the verdict")
	_check(NenSfx.count(&"dummy_spring", mark) >= 1 and NenSfx.count(&"dummy_creak", mark) >= 1, "dummy spring rings and creaks")
	await t.wait(2.0)

	# Guard: forearms set, Ryu moving into them.
	mark = Time.get_ticks_msec()
	Input.action_press("guard")
	await t.wait(0.6)
	Input.action_release("guard")
	await t.wait(0.5)
	_check(NenSfx.count(&"guard_up", mark) == 1, "guard_up once")
	_check(NenSfx.count(&"ryu_whoosh", mark) >= 1, "Ryu whoosh into the guard")

	# Ko: the crackle rises with the charge, a heavy swish and the blast.
	_refill()
	_stand_before(dummy, 0.78)
	await t.wait(0.5)
	mark = Time.get_ticks_msec()
	_hits.clear()
	Input.action_press("ko")
	await t.wait(0.4)
	var early: float = _level("ko_crackle")
	await t.wait(1.0)
	_levels("ko charged")
	_check(_level("ko_crackle") > early and _level("ko_crackle") > 0.7, "Ko crackle rises with charge")
	_check(NenSfx.count(&"ko_full", mark) == 1, "ko_full once")
	_face_camera_forward()
	t.press_once("attack")
	await t.wait(0.6)
	Input.action_release("ko")
	await t.wait(0.6)
	var ko := NenSfx.last(&"ko_impact")
	t.log_line("ko: swish=%d impact=%s hits=%s" % [NenSfx.count(&"swish_ko", mark), ko, _hits])
	_check(NenSfx.count(&"swish_ko", mark) == 1, "Ko swish once")
	_check(NenSfx.count(&"ko_impact", mark) == 1 and not _hits.is_empty() and ko.frame == _hits[0].frame,
		"Ko impact on the hit's frame")
	_check(NenSfx.count(&"ko_fizzle", mark) == 0, "no fizzle when Ko is thrown")
	await t.wait(1.5)

	# Ko gathered and let go without a strike: it fizzles.
	_refill()
	mark = Time.get_ticks_msec()
	Input.action_press("ko")
	await t.wait(0.9)
	Input.action_release("ko")
	await t.wait(0.8)
	_check(NenSfx.count(&"ko_fizzle", mark) == 1, "Ko fizzles when let go")
	await t.wait(2.0)


func _impacts_on_hit_frames(since: int) -> bool:
	var ok := true
	var ids := {DamageModel.Verdict.WEAK_SPOT: &"hit_weak", DamageModel.Verdict.REINFORCED: &"hit_reinforced",
		DamageModel.Verdict.NORMAL: &"hit_normal"}
	for hit in _hits:
		var found := false
		for e in NenSfx.history:
			if e.msec >= since and e.frame == hit.frame and e.id == ids[hit.verdict]:
				found = true
		t.log_line("hit frame %d verdict %s -> %s" % [hit.frame, DamageModel.Verdict.keys()[hit.verdict], "ok" if found else "MISSING"])
		ok = ok and found
	return ok


# --- Foresight ---------------------------------------------------------------------------

func _foresight() -> void:
	_refill()
	nen.set_nen_type(T.SPECIALIST)
	nen.select_hatsu(T.SPECIALIST)
	await t.wait(0.3)
	var mark := Time.get_ticks_msec()
	nen.hatsu_press()
	await t.wait(0.25) # game time: ~0.7 s real at 35%
	var world := NenBuses.foresight_state(&"Ambience")
	var combat := NenBuses.foresight_state(&"Combat")
	t.log_line("foresight: ambience=%s combat=%s nen=%s levels=%s" % [world, combat, NenBuses.foresight_state(&"Nen"), audio.loop_levels().foresight])
	_check(NenSfx.count(&"foresight_in", mark) == 1, "foresight_in once")
	_check(world.get("enabled", false) and world.get("pitch", 1.0) < 0.8 and world.get("cutoff", 20000.0) < 1500.0,
		"world buses slowed and muffled")
	_check(NenBuses.foresight_state(&"Nen").is_empty(), "Nen bus left clear")
	_check(_level("foresight") > 0.5, "Foresight heartbeat up")
	nen.hatsu_release()
	await t.wait(0.8)
	world = NenBuses.foresight_state(&"Ambience")
	_check(NenSfx.count(&"foresight_out", mark) == 1, "foresight_out once")
	_check(not world.get("enabled", true) and is_equal_approx(world.get("pitch", 0.0), 1.0), "world buses restored")
	nen.set_nen_type(T.ENHANCER)
	await t.wait(0.5)


# --- Hatsu ---------------------------------------------------------------------------------

func _hatsu() -> void:
	# Surge.
	_refill()
	nen.set_nen_type(T.ENHANCER)
	nen.select_hatsu(T.ENHANCER)
	player.teleport(Vector3(0, 0, 6), PI)
	await t.wait(0.5)
	var mark := Time.get_ticks_msec()
	nen.hatsu_press()
	await t.wait(0.8)
	_levels("surge")
	_check(NenSfx.count(&"surge_on", mark) == 1 and _level("surge") > 0.5, "Surge: onset and body pressure")
	nen.hatsu_release()
	await t.wait(1.2)
	_levels("surge released")
	_check(NenSfx.count(&"surge_off", mark) == 1 and _level("surge") < 0.1, "Surge: eases off")

	# Aura Shot at a dummy.
	_refill()
	nen.set_nen_type(T.EMITTER)
	nen.select_hatsu(T.EMITTER)
	var dummy: TrainingDummy = _dummies()[0]
	_stand_before(dummy, 5.0)
	_face_camera_forward()
	rig.set_view(rig.yaw, deg_to_rad(-4))
	await t.wait(0.6)
	mark = Time.get_ticks_msec()
	nen.hatsu_press()
	await t.wait(0.3)
	var gather_early: float = _level("shot_gather")
	var pitch_early: float = audio._shot_gather.pitch
	await t.wait(1.2)
	_levels("shot gathered")
	_check(_level("shot_gather") > gather_early and audio._shot_gather.pitch > pitch_early, "Aura Shot: whirl grows with charge")
	nen.hatsu_release()
	await t.wait_until(func() -> bool: return NenSfx.count(&"shot_splash", mark) > 0 or NenSfx.count(&"shot_fizzle", mark) > 0, 3.0)
	await t.wait(0.3)
	t.log_line("shot: release=%d splash=%d fizzle=%d" % [NenSfx.count(&"shot_release", mark), NenSfx.count(&"shot_splash", mark), NenSfx.count(&"shot_fizzle", mark)])
	_check(NenSfx.count(&"shot_release", mark) == 1, "Aura Shot: thrust")
	_check(NenSfx.count(&"shot_splash", mark) == 1, "Aura Shot: splash on impact")
	_check(_level("shot_gather") < 0.1, "Aura Shot: whirl gone after the throw")

	# Condensed Slab: shaped, condensed, set, then dissolved by a cancel.
	_refill()
	nen.set_nen_type(T.CONJURER)
	nen.select_hatsu(T.CONJURER)
	player.teleport(Vector3(-6, 0, 13.5), 0.0)
	rig.set_view(PI, deg_to_rad(-30))
	await t.wait(0.5)
	mark = Time.get_ticks_msec()
	nen.hatsu_press()
	await t.wait(0.6)
	_levels("slab shaping")
	_check(_level("slab_shape") > 0.3, "Slab: shaping hum")
	nen.hatsu_release()
	await t.wait(1.2)
	_check(NenSfx.count(&"slab_condense", mark) == 1 and NenSfx.count(&"slab_set", mark) == 1, "Slab: condenses and sets")
	var condense := NenSfx.last(&"slab_condense")
	var set_ := NenSfx.last(&"slab_set")
	if not condense.is_empty() and not set_.is_empty():
		t.log_line("slab condense -> set: %.3f s game" % (set_.game - condense.game))
	nen.select_hatsu(T.ENHANCER)
	await t.wait(1.0)
	_check(NenSfx.count(&"slab_dissolve_fast", mark) + NenSfx.count(&"slab_dissolve", mark) >= 1, "Slab: dissolves")
	nen.set_nen_type(T.ENHANCER)
	await t.wait(0.5)


# --- Helpers ---------------------------------------------------------------------------------

func _check(ok: bool, label: String) -> void:
	checks += 1
	t.log_line("%s %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		fails.append(label)


func _level(layer: String) -> float:
	return float(audio.loop_levels()[layer])


func _levels(label: String) -> void:
	var parts: Array[String] = []
	var levels: Dictionary = audio.loop_levels()
	for key: String in levels:
		if levels[key] > 0.01:
			parts.append("%s=%.2f" % [key, levels[key]])
	t.log_line("levels %s: %s (voices %d)" % [label, ", ".join(parts), audio.voices()])


func _summary() -> void:
	var counts := {}
	for e in NenSfx.history:
		counts[e.id] = counts.get(e.id, 0) + 1
	t.log_line("events: %s" % counts)
	t.log_line("max voices %d" % audio.max_voices)
	t.log_line("[audio_nen] RESULT %d/%d passed%s" % [checks - fails.size(), checks,
		"" if fails.is_empty() else " FAILED: " + ", ".join(fails)])


func _refill() -> void:
	nen.aura.reserve = nen.aura.stats.reserve_max


func _dummies() -> Array:
	return player.get_tree().get_nodes_in_group("training_dummy")


func _stand_before(dummy: TrainingDummy, dist: float) -> void:
	var front := dummy.global_basis.z
	front.y = 0.0
	front = front.normalized()
	var pos := dummy.global_position + front * dist
	pos.y = 0.0
	var facing := atan2(-front.x, -front.z)
	player.teleport(pos, facing)
	rig.set_view(facing + PI, deg_to_rad(-12))


## Camera behind the player so strikes and shots aim where the body faces.
func _face_camera_forward() -> void:
	rig.set_view(wrapf(player.visual.rotation.y + PI, -PI, PI), deg_to_rad(-12))
