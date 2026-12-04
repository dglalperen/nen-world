extends RefCounted
## Tsumugi's Hatsu (OpponentHatsu, Raw Silk) and her smarter fighting:
## - line: Spindle Line at Steady: the spoken name and the filament drawn off
##   her wraps (the tell), the throw, the latch on the player, BOUND and the
##   pull, then the heavy blow that punishes it.
## - guard: the same line into a raised guard (Ryu on the forearms): held
##   weaker. dodge: a step off the line while she says the name: it misses.
## - cocoon: Adept arms Cocoon (the name, the crossed wraps, the wisps), the
##   player strikes her, the sticky pool blooms and slows the player.
## - holds: a bind on her broken with a Ren flare (at a cost), a compel she
##   leans and thrashes against.
## - counters: a dropped guard after the player's blow answered by a jab;
##   the player's field, which she backs out of.
## - card: a bout she yields: the post-bout card (what she noticed, her
##   tier-up and the move it brings); a round clock running out.
## - free: an Adept spar left to her own judgement for a while.
## OPP_HATSU_ONLY=<parts> (comma list) limits it.

const LINE := OpponentHatsu.LINE
const COCOON := OpponentHatsu.COCOON
const LV := OpponentTier.Level

var t
var player: Player
var rig: CameraRig
var partner: SparringPartner
var _contacts: Array[String] = []
var _ended := ""


func run(t_) -> void:
	t = t_
	player = t.player
	rig = player.camera_rig
	partner = t.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	if partner == null:
		push_error("[opponent_hatsu] no sparring partner in the scene")
		return
	partner.hatsu.contact_made.connect(func(c: HatsuContact, i: int) -> void:
		_contacts.append("%s->%s" % [OpponentHatsu.ids_for(partner.level)[i], c.target.name])
		if c.first:
			t.log_line("silk contact: move %d on %s strength=%.2f resist=%.2f" % [i + 1, c.target.name, c.strength, partner.hatsu.last_resist]))
	partner.bout_ended.connect(func(outcome: String) -> void: _ended = outcome)
	partner.strike_resolved.connect(func(result: DamageModel.Result, _target: int, move: int) -> void:
		t.log_line("partner %s: %s" % [OpponentBrain.MOVE_NAMES[move], "missed" if result == null else "%.1f dmg blocked=%s" % [result.damage, result.blocked]]))
	var only := OS.get_environment("OPP_HATSU_ONLY").to_lower()
	for part in ["line", "guard", "dodge", "cocoon", "holds", "counters", "card", "free"]:
		if only == "" or part in only:
			t.log_line("--- %s" % part)
			await call("_" + part)
			await _clear()
	t.log_line("fps=%d" % Engine.get_frames_per_second())


func _check(label: String, ok: bool, detail := "") -> void:
	t.log_line("%s %s  %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		push_error("[opponent_hatsu] check failed: " + label)


func _frame(side_deg := 70.0, distance := 4.2, pitch := -8.0) -> void:
	var d := partner.global_position - player.global_position
	rig.set_view(atan2(-d.x, -d.z) + deg_to_rad(side_deg), deg_to_rad(pitch))
	rig.distance = distance


func _face_off(gap: float) -> void:
	var toward := Vector3(sin(partner.facing), 0, cos(partner.facing))
	var spot := partner.global_position + toward * gap
	player.teleport(spot, atan2(-toward.x, -toward.z))


func _setup(level: int, gap := 2.2) -> void:
	_ended = ""
	player.combat.health = player.combat.max_health
	player.nen.aura.reserve = player.nen.aura.stats.reserve_max
	partner.set_level(level)
	partner.reset_to(partner.arena + Vector3.UP * 0.02, partner.home_yaw)
	_face_off(gap)
	partner.autonomous = false
	partner.start_bout(player)
	await t.wait_until(func() -> bool: return partner.phase == SparringPartner.Phase.FIGHTING, 5.0)
	await t.wait(0.5)
	_face_off(gap)
	await t.wait(0.3)


func _clear() -> void:
	Input.action_release("guard")
	Input.action_release("move_left")
	Input.action_release("move_right")
	var fx := NenEffects.find(player)
	if fx:
		fx.clear_all()
	var mine := NenEffects.find(partner)
	if mine:
		mine.clear_all()
	partner.profile.guard_chance = OpponentTier.profile(partner.level).guard_chance
	partner.autonomous = true
	if player.nen.design and player.nen.design.is_composed():
		player.nen.apply_design(null)
	partner.reset_to(partner.home, partner.home_yaw)
	await t.wait(0.4)


func _dist() -> float:
	var d := partner.global_position - player.global_position
	return Vector2(d.x, d.z).length()


# --- Spindle Line ------------------------------------------------------------------

func _line() -> void:
	await _setup(LV.STEADY, 5.0)
	_frame(78.0, 5.2, -8.0)
	await t.wait(0.3)
	var before := _dist()
	_contacts.clear()
	_check("she can use Spindle Line at Steady", partner.use_hatsu(LINE))
	var chant := partner.hatsu.chant_time()
	await t.wait(chant * 0.35)
	await t.shot("oh01_line_tell_name_early")
	await t.wait(chant * 0.4)
	_frame(60.0, 3.6, -6.0)
	await t.shot("oh02_line_tell_filament")
	await t.wait_until(func() -> bool: return partner.act == SparringPartner.Act.HATSU, 2.0)
	await t.wait(0.12)
	_frame(80.0, 5.4, -8.0)
	await t.shot("oh03_line_thrown")
	await t.wait_until(func() -> bool: return partner.hatsu.line_latched(), 1.2)
	await t.wait(0.06)
	await t.shot("oh04_line_latched")
	var fx := NenEffects.find(player)
	_check("the line reaches the player", _contacts.size() > 0 and partner.hatsu.last_contact_target == player, str(_contacts))
	_check("the player is bound by her", fx != null and fx.has(&"bind") and fx.source_of(&"bind") == partner,
		"bind %.2f slow %s" % [fx.strength_of(&"bind") if fx else 0.0, fx.has(&"slow") if fx else false])
	await t.wait(0.4)
	await t.shot("oh05_line_reeling")
	var after := _dist()
	_check("and reeled in", after < before - 1.0, "%.2f -> %.2f m" % [before, after])
	_check("the card will remember it", partner.notebook.line_caught == 1, "caught=%d" % partner.notebook.line_caught)
	await t.wait_until(func() -> bool: return partner.act == SparringPartner.Act.NONE, 2.5)
	# The punish: held, then the heavy.
	var health := player.combat.health
	partner.throw(OpponentBrain.Move.HEAVY, AuraFlow.Region.TORSO, 0.35)
	await t.wait_until(func() -> bool: return partner.act == SparringPartner.Act.STRIKE, 1.5)
	await t.wait(0.12)
	_frame(70.0, 3.6, -6.0)
	await t.shot("oh06_line_punish")
	await t.wait(0.6)
	_check("the punish lands", player.combat.health < health, "%.1f -> %.1f" % [health, player.combat.health])
	t.log_line("reserve after the line: %.0f%%" % (partner.aura.reserve_ratio * 100.0))


func _guard() -> void:
	await _setup(LV.ADEPT, 4.5)
	_frame(75.0, 5.0, -8.0)
	Input.action_press("guard")
	await t.wait(0.3)
	_contacts.clear()
	partner.use_hatsu(LINE)
	await t.wait_until(func() -> bool: return partner.hatsu.line_latched() or partner.act == SparringPartner.Act.NONE, 2.5)
	await t.wait(0.08)
	await t.shot("oh10_line_into_guard")
	var fx := NenEffects.find(player)
	var bind := fx.strength_of(&"bind") if fx else 0.0
	_check("a guard turned to it takes the gum", partner.hatsu.last_resist < 0.7 and bind < NenEffects.FULL_HOLD,
		"resist %.2f bind %.2f" % [partner.hatsu.last_resist, bind])
	_check("so the player can still act", NenEffects.can_act_of(player))
	Input.action_release("guard")
	await t.wait(1.2)


func _dodge() -> void:
	await _setup(LV.STEADY, 5.5)
	_frame(10.0, 5.5, -12.0)
	_contacts.clear()
	partner.use_hatsu(LINE)
	await t.wait(partner.hatsu.chant_time() * 0.55)
	Input.action_press("move_left")
	await t.wait(partner.hatsu.chant_time() * 0.45 + 0.1)
	await t.shot("oh11_dodge_step")
	await t.wait(0.15)
	await t.shot("oh12_dodge_miss")
	Input.action_release("move_left")
	await t.wait_until(func() -> bool: return partner.act == SparringPartner.Act.NONE, 2.5)
	_check("stepping off the line while she says the name beats it", not ("line->Player" in _contacts) and partner.notebook.line_dodged == 1,
		"%s dodged=%d" % [_contacts, partner.notebook.line_dodged])


# --- Cocoon -------------------------------------------------------------------------

func _cocoon() -> void:
	await _setup(LV.ADEPT, 1.25)
	partner.profile.guard_chance = 0.0
	_frame(60.0, 3.6, -8.0)
	_check("she can arm Cocoon at Adept", partner.use_hatsu(COCOON))
	await t.wait(partner.hatsu.chant_time() * 0.6)
	await t.shot("oh20_cocoon_tell")
	await t.wait_until(func() -> bool: return partner.hatsu.is_armed(COCOON), 1.5)
	await t.wait(0.5)
	await t.shot("oh21_cocoon_armed_wisps")
	_check("it lies armed", partner.hatsu.is_armed(COCOON))
	_contacts.clear()
	_face_off(1.15)
	await t.wait(0.1)
	t.press_once("attack")
	await t.wait_until(func() -> bool: return not partner.hatsu.is_armed(COCOON), 1.5)
	await t.wait(0.55)
	_frame(35.0, 5.0, -16.0)
	await t.shot("oh22_cocoon_bloom")
	var fx := NenEffects.find(player)
	_check("struck, it bursts into a pool round her", not partner.hatsu.is_armed(COCOON) and partner.hatsu.is_out(COCOON))
	_check("the striker is slowed in it", fx != null and fx.has(&"slow"), "speed x%.2f" % (fx.speed_scale() if fx else 1.0))
	await t.wait(0.8)
	await t.shot("oh23_cocoon_later")
	await t.wait(2.5)


# --- Holds on her ----------------------------------------------------------------

func _holds() -> void:
	await _setup(LV.ADEPT, 2.4)
	partner.brain.rng.seed = 1 # break_hold rolls: make it go.
	_frame(32.0, 4.6, -8.0)
	var fx := NenEffects.of(partner)
	var reserve := partner.aura.reserve
	fx.apply(&"bind", 0.7, 3.0, player)
	await t.wait(0.3)
	await t.shot("oh30_bound_straining")
	await t.wait_until(func() -> bool: return not fx.has(&"bind"), 1.5)
	await t.wait(0.12)
	await t.shot("oh31_ren_breaks_bind")
	_check("an adept breaks a firm bind with a Ren flare", not fx.has(&"bind"), "")
	_check("at a cost", partner.aura.reserve < reserve - partner.stats.reserve_max * 0.08,
		"%.0f -> %.0f" % [reserve, partner.aura.reserve])
	await t.wait(1.0)
	# A compel too strong to break: she leans and thrashes against it.
	var start := partner.global_position
	var dir := (player.global_position - partner.global_position)
	dir.y = 0.0
	dir = -dir.normalized()
	var held := 0.0
	while held < 1.2:
		fx.set_compel(dir, 1.0, player, 0.3)
		fx.apply(&"compel", 1.2, 0.5, player)
		await t.get_tree().physics_frame
		held += t.get_physics_process_delta_time()
		if held > 0.6 and held < 0.62:
			_frame(30.0, 5.0, -8.0)
	await t.shot("oh32_compel_struggle")
	var moved := partner.global_position.distance_to(start)
	_check("compelled she is walked, but fights it", moved > 0.8 and moved < NenEffects.COMPEL_SPEED * 1.2,
		"%.2f m in 1.2 s (free: %.2f)" % [moved, NenEffects.COMPEL_SPEED * 1.2])
	fx.release_compel()
	await t.wait(0.5)


# --- Counters -----------------------------------------------------------------------

func _counters() -> void:
	await _setup(LV.STEADY, 1.2)
	partner.profile.guard_chance = 0.0
	for i in 5:
		partner.notebook.after_strike(false)
	partner.autonomous = true
	partner.brain.rng.seed = 2
	_frame(60.0, 3.6, -8.0)
	var countered := false
	for attempt in 4:
		_face_off(1.15)
		await t.wait(0.2)
		t.press_once("attack")
		await t.wait_until(func() -> bool: return not player.combat.striking, 1.0)
		await t.wait_until(func() -> bool: return partner.act == SparringPartner.Act.TELL or partner.act == SparringPartner.Act.STRIKE, 0.4)
		if partner.act == SparringPartner.Act.TELL or partner.act == SparringPartner.Act.STRIKE:
			countered = true
			await t.wait(0.08)
			await t.shot("oh40_counter_dropped_guard")
			break
		await t.wait(0.6)
	_check("her guard-drop habit read: she answers the gap", countered, "habit %.2f" % partner.brain.habit(&"drops_guard"))
	await t.wait(0.8)
	await _clear()
	# The player's field: she backs out of it.
	await _setup(LV.ADEPT, 2.2)
	var d := HatsuPresets.design(&"grey_tide")
	d.sealed_at = int(Time.get_unix_time_from_system())
	player.nen.set_nen_type(NenType.Type.EMITTER)
	player.nen.apply_design(d)
	await t.wait(0.3)
	partner.autonomous = true
	_frame(20.0, 7.0, -20.0)
	player.nen.hatsu_press()
	await t.wait(0.15)
	player.nen.hatsu_release()
	await t.wait(0.8)
	var h = player.nen.hatsu
	var c: HatsuCarrier = h.carrier_of_move(0) if h and h.has_method(&"carrier_of_move") else null
	var radius: float = c.get(&"_radius") if c else 0.0
	for i in 8:
		await t.wait(0.2)
		t.log_line("field: plan '%s' at %s speed %.2f" % [partner._plan.reason if partner._plan else "-",
			partner.global_position, partner.velocity.length()])
	await t.shot("oh41_out_of_their_field")
	var centre: Vector3 = c.get(&"_centre") if c and is_instance_valid(c) else player.global_position
	var out := Vector2(partner.global_position.x - centre.x, partner.global_position.z - centre.z).length()
	_check("she stays out of the player's field", radius > 0.0 and out > radius - 0.3, "%.2f m from its middle, radius %.2f" % [out, radius])
	player.nen.apply_design(null)


# --- The card -------------------------------------------------------------------------

func _card() -> void:
	await _setup(LV.STEADY, 1.15)
	partner.profile.guard_chance = 0.0
	for i in 4:
		partner.notebook.after_strike(false)
	partner.notebook.ko_seen()
	partner.notebook.ko_seen()
	partner.notebook.line_result(&"guarded")
	_frame(45.0, 3.8, -8.0)
	partner.health = partner.max_health * 0.21
	t.press_once("attack")
	await t.wait(0.25)
	t.press_once("attack")
	await t.wait_until(func() -> bool: return _ended != "", 9.0)
	_check("she yields", _ended == "yielded", _ended)
	await t.wait(2.2) # the noticed lines fade in one by one
	_frame(140.0, 3.6, -10.0)
	await t.shot("oh50_card_tier_up")
	var card := partner.last_card
	_check("the card says what she noticed", (card.get("notes", []) as Array).size() == 3, str(card.get("notes", [])))
	_check("and her tier-up with Cocoon", card.get("tier", []) == [LV.STEADY, LV.ADEPT] and "Cocoon" in card.get("unlocked", []),
		"%s %s" % [card.get("tier"), card.get("unlocked")])
	await t.wait(2.0)
	await _clear()
	# A round clock that runs out.
	partner.round_seconds = 4.0
	await _setup(LV.NOVICE, 2.4)
	_frame(60.0, 4.0, -8.0)
	await t.wait(1.0)
	await t.shot("oh51_round_clock")
	await t.wait_until(func() -> bool: return _ended != "", 6.0)
	_check("the clock ends the bout", _ended == "time", _ended)
	await t.wait(1.6)
	await t.shot("oh52_card_time")
	partner.round_seconds = 0.0


# --- Free sparring at Adept -----------------------------------------------------------

func _free() -> void:
	await _setup(LV.ADEPT, 4.5)
	partner.autonomous = true
	_frame(90.0, 6.0, -12.0)
	var reasons := {}
	var shots := 0
	var elapsed := 0.0
	var hatsu_before := 0
	while elapsed < 14.0:
		await t.get_tree().process_frame
		elapsed += t.get_process_delta_time()
		player.combat.health = player.combat.max_health
		partner.health = partner.max_health
		if partner._plan:
			reasons[partner._plan.reason] = int(reasons.get(partner._plan.reason, 0)) + 1
		# Keep the player out at range for the first half (kiting), then close.
		if elapsed < 7.0 and _dist() < 4.0:
			_face_off(4.6)
		if partner.act == SparringPartner.Act.HATSU_TELL and shots < 2:
			shots += 1
			await t.shot("oh6%d_free_hatsu_tell" % shots)
	var used := 0
	for k in partner.hatsu.uses:
		used += int(partner.hatsu.uses[k])
	t.log_line("free adept: plan reasons %s, hatsu uses %s, barks last '%s'" % [reasons, partner.hatsu.uses, partner.barks.last_line])
	_check("left to herself she uses her Hatsu", used > hatsu_before, str(partner.hatsu.uses))
	await t.shot("oh69_free_end")
	partner.end_bout("stopped")
	await t.wait(1.5)
