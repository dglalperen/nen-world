extends RefCounted
## Oboro's Ryu and Ko trials, scripted through the real StoryDirector: an
## apprentice (slow awakening; Ten, Zetsu, Ren, Ken and Gyo learned) is set at
## the TRIALS beat, walks up to Oboro and picks each trial from his menu.
## Ryu: squared up to Tsumugi, the aura sent to each telegraphed blow's target
## with the move keys (one round deliberately left alone, to see a miss), then
## Ryu learned. Ko: a plain blow on the stone, a short Ko that only cracks it
## (Tsumugi jabbing the bare body during the gather), then a full Ko that
## breaks it, then Ko learned.
##
## TRIALS_ONLY=ryu or =ko runs one of them.

const T := NenProgress.Technique
const R := AuraFlow.Region

var t
var d: StoryDirector
var player: Player
var partner: SparringPartner


func run(t_) -> void:
	t = t_
	player = t.player
	d = player.get_tree().current_scene.get_node(^"Story") as StoryDirector
	partner = player.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	_setup()
	var only := OS.get_environment("TRIALS_ONLY").to_lower()
	if only == "" or "ryu" in only.split(","):
		await _ryu()
	if only == "" or "ko" in only.split(","):
		await _ko()
	d.start_free_training()
	await t.wait(0.5)


func _check(label: String, ok: bool, detail: String) -> void:
	t.log_line("%s %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		push_error("[trials_ryu_ko] check failed: " + label)


## An apprentice through the onboarding and Ken, at the trials.
func _setup() -> void:
	Progress.start_apprenticeship()
	var p := Progress.data
	p.awaken(NenProgress.Awakening.SLOW)
	for technique in [T.TEN, T.ZETSU, T.REN, T.KEN, T.GYO]:
		p.unlock(technique)
	d.temperament = Temperament.new()
	d._enter_story()
	d._story_type = NenType.Type.ENHANCER
	d._type_known = true
	player.nen.set_nen_type(NenType.Type.ENHANCER)
	player.nen.reveal_type()
	d.autoplay = 0.3
	d.ui.dialogue.type_speed = 4.0
	d.pace = 0.5
	d._resumed = true
	d._run(StoryDirector.Beat.TRIALS)


## Waits out the unlock scrolls the setup's unlocks queued up.
func _reveals_done() -> void:
	await t.wait(0.5)
	for node in player.get_tree().root.find_children("*", "ProgressUnlockReveal", true, false):
		if node.has_method("is_playing"):
			await t.wait_until(func() -> bool: return not node.is_playing(), 30.0)


## Walks up to Oboro and picks trial `index` from his menu.
func _ask_for(index: int, label: String) -> void:
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Ask Oboro"), 30.0)
	await t.wait_until(func() -> bool: return not d.ui.dialogue.showing, 20.0)
	d.scripted_choices = [index]
	player.teleport(d.mentor.global_position + Vector3(0, 0, 1.8), PI)
	_look_at(d.mentor.global_position, -8.0)
	await t.wait(0.8)
	await _tap("interact")
	await t.wait_until(func() -> bool: return not d.ui.dialogue.choices.is_empty(), 10.0)
	await t.wait(0.15)
	await t.shot(label)


# --- Ryu ---------------------------------------------------------------------------------

const RYU_KEYS := {R.HEAD: "move_forward", R.TORSO: "move_left", R.LEFT_LEG: "move_back"}


func _ryu() -> void:
	await _reveals_done()
	await _ask_for(4, "tr01_menu_ryu")
	await t.wait_until(func() -> bool: return d.has_meta("lesson") and d.get_meta("lesson") is StoryTrialRyu, 20.0)
	var lesson: StoryTrialRyu = d.get_meta("lesson")
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Stand across"), 20.0)
	await t.wait(1.0)
	await t.shot("tr02_partner_walks_over")
	await t.wait_until(func() -> bool: return d.ui.marker != null, 30.0)
	player.teleport(StoryTrialRyu.PLAYER_SPOT, PI * 0.5)
	await t.wait_until(func() -> bool: return d.ui.dialogue.showing, 20.0)
	await t.wait(0.8)
	await t.shot("tr03_meet_tsumugi")
	await t.wait_until(func() -> bool: return d.ui.gauges.mode == StoryGauges.Mode.ROUNDS, 90.0)
	var round := 0
	var skip := 2
	while round < StoryTrialRyu.ROUNDS:
		await t.wait_until(func() -> bool: return lesson.incoming >= 0, 12.0)
		var zone := lesson.incoming
		if zone < 0:
			break
		# Read the tell, then move the aura (a human beat after it starts).
		await t.wait(0.4)
		var key: String = RYU_KEYS[zone]
		if round != skip:
			Input.action_press(key)
		await t.wait(0.35)
		if round == 0:
			await t.shot("tr04_aura_moved_head")
		elif round == 2:
			await t.shot("tr05_round_left_alone")
		elif round == 1:
			# The view the apprentice gets, with Gyo, on the body shot.
			player.nen.flow.gyo = true
			await t.shot("tr06_body_shot_tell")
		await t.wait_until(func() -> bool: return lesson.incoming < 0, 4.0)
		await t.wait(0.05)
		if round <= 2:
			await t.shot("tr0%d_contact" % (7 + round))
		Input.action_release(key)
		player.nen.flow.gyo = false
		round += 1
		var counted := round
		await t.wait_until(func() -> bool: return lesson.outcomes.size() >= counted or d.ui.gauges.mode != StoryGauges.Mode.ROUNDS, 4.0)
		t.log_line("ryu round %d zone=%s ok=%s" % [round, AuraFlow.REGION_NAMES[zone],
			lesson.outcomes.back() if not lesson.outcomes.is_empty() else "-"])
	var ok := lesson.outcomes.count(true)
	_check("ryu rounds read and covered", ok >= StoryTrialRyu.NEEDED, "%d of %d" % [ok, lesson.outcomes.size()])
	_check("the round left alone is a miss", lesson.outcomes.size() > skip and not lesson.outcomes[skip], str(lesson.outcomes))
	await t.wait_until(func() -> bool: return Progress.data.is_unlocked(T.RYU), 30.0)
	_check("Ryu learned", Progress.data.is_unlocked(T.RYU), "")
	await t.wait(1.0)
	await t.shot("tr10_ryu_unlocked")
	await t.wait_until(func() -> bool: return not d.has_meta("lesson"), 40.0)
	await t.wait(1.5)
	_check("partner leaves the drill", partner == null or not partner.drilling, SparringPartner.PHASE_NAMES[partner.phase] if partner else "-")


# --- Ko -----------------------------------------------------------------------------------

func _ko() -> void:
	if not Progress.data.is_unlocked(T.KO) and not Progress.data.can_learn(T.KO):
		_check("Ko can be learned", false, "missing prerequisites")
		return
	await _reveals_done()
	await _ask_for(5, "tk01_menu_ko")
	await t.wait_until(func() -> bool: return d.has_meta("lesson") and d.get_meta("lesson") is StoryTrialKo, 20.0)
	var lesson: StoryTrialKo = d.get_meta("lesson")
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Stand before"), 20.0)
	await t.wait_until(func() -> bool: return d.ui.marker != null, 30.0)
	player.teleport(StoryTrialKo.PLAYER_SPOT, -PI * 0.5)
	await t.wait_until(func() -> bool: return d.ui.dialogue.showing, 20.0)
	await t.wait(0.8)
	await t.shot("tk02_the_stone")
	await t.wait_until(func() -> bool: return d.lesson_input and not d.is_locked(), 90.0)
	await t.wait(0.4)
	var face := StoryTrialKo.STONE_AT + Vector3.UP * 1.1
	_look_at(face, -10.0)
	await t.wait(0.3)
	# A plain blow: the stone doesn't notice.
	await t.press_once("attack")
	await t.wait(0.8)
	_check("a plain blow doesn't break it", not lesson.broken and lesson.blows >= 1, "blows=%d best=%.1f" % [lesson.blows, lesson.best])
	# A short Ko: Tsumugi's jab lands in the gather; it cracks, no more.
	_look_at(face, -10.0)
	Input.action_press("ko")
	await t.wait(0.75)
	await t.shot("tk03_gathering_partner_tell")
	await t.wait_until(func() -> bool: return lesson.hits_taken > 0, 2.0)
	await t.wait(0.05)
	await t.shot("tk04_hit_while_gathering")
	_check("hit while gathering lands on a bare spot", lesson.hits_taken > 0 and partner.last_result != null
		and partner.last_result.defender_density < DamageModel.WEAK_BELOW,
		"%.1f dmg density %.2f" % [partner.last_result.damage, partner.last_result.defender_density] if partner.last_result else "no hit")
	await t.press_once("attack")
	Input.action_release("ko")
	await t.wait(0.5)
	_side_view(120.0, 3.0)
	await t.wait(0.3)
	await t.shot("tk05_cracked")
	t.log_line("ko: after the short Ko blows=%d best=%.1f broken=%s charge spent=%.2f" % [lesson.blows, lesson.best, lesson.broken, lesson.stone.last_ko])
	# A full Ko: hold until it's near full, take the jab, strike.
	await t.wait(0.8)
	_look_at(face, -10.0)
	Input.action_press("ko")
	var limit := player.nen.flow.ko_limit
	await t.wait_until(func() -> bool: return player.nen.flow.ko_charge >= limit * 0.95, 6.0)
	t.log_line("ko charge %.2f of limit %.2f, health %.0f" % [player.nen.flow.ko_charge, limit, player.combat.health])
	await t.shot("tk06_full_gather")
	await t.press_once("attack")
	Input.action_release("ko")
	await t.wait(0.12)
	await t.shot("tk07_impact")
	_side_view(115.0, 4.5)
	await t.wait(0.25)
	await t.shot("tk08_rubble")
	_check("the stone breaks in one Ko", lesson.broken, "blows=%d best=%.1f" % [lesson.blows, lesson.best])
	await t.wait_until(func() -> bool: return Progress.data.is_unlocked(T.KO), 30.0)
	_check("Ko learned", Progress.data.is_unlocked(T.KO), "")
	await t.wait(1.0)
	await t.shot("tk09_ko_unlocked")
	await t.wait_until(func() -> bool: return not d.has_meta("lesson"), 40.0)
	await t.wait(BreakingSlab.RUBBLE_LIFE + 3.0)
	_check("stone and rubble cleared", not is_instance_valid(lesson.stone), "")


# --- Helpers -------------------------------------------------------------------------------

func _tap(action: String) -> void:
	Input.action_press(action)
	for i in 3:
		await player.get_tree().process_frame
	Input.action_release(action)


## The stone from the side, past the apprentice.
func _side_view(degrees: float, distance: float) -> void:
	var side := StoryTrialKo.STONE_AT - player.global_position
	player.camera_rig.set_view(atan2(-side.x, -side.z) + deg_to_rad(degrees), deg_to_rad(-16.0))
	player.camera_rig.distance = distance


func _look_at(point: Vector3, pitch_deg: float) -> void:
	var dir := point - player.global_position
	player.camera_rig.set_view(atan2(-dir.x, -dir.z), deg_to_rad(pitch_deg))
