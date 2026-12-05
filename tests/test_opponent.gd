extends SceneTree
## Unit tests for the sparring partner's logic: OpponentFootwork (step rules,
## planting), OpponentBrain (what it does against Ko, Ren, In and a guard;
## her Hatsu, combinations, counters to habits, breaking holds),
## OpponentHatsu's designs and the resistance a guard or Ken gives her silk,
## OpponentNotebook (habits, the post-bout notes), OpponentBarks (quiet),
## OpponentTier (levels ordered by their training), and how blows on the
## partner and on the Ko trial's stone resolve through DamageModel. Run headless:
##   godot --headless --path . --script res://tests/test_opponent.gd
## Exits with code 1 if any check fails.

const DT := 1.0 / 60.0
const R := AuraFlow.Region
const Move := OpponentBrain.Move
const Action := OpponentBrain.Action

var _failures := 0
var _checks := 0


func _initialize() -> void:
	# The root joins the tree only after _initialize starts: without this
	# frame, bodies added to it (the silk test) are outside the tree and
	# every global transform read is an engine error.
	await process_frame
	root.get_node("Settings").autotest = true # never touch the player's files
	_test_footwork_plants_in_stance()
	_test_footwork_one_foot_at_a_time()
	_test_footwork_lead_foot_goes_first()
	_test_footwork_rear_foot_goes_first_backing_off()
	_test_footwork_side_foot_leads_sideways()
	_test_footwork_feet_keep_up()
	_test_footwork_tidies_when_still()
	_test_footwork_lock_and_unlock()
	_test_brain_punishes_ko()
	_test_brain_respects_ren()
	_test_brain_looks_through_in()
	_test_brain_goes_low_on_a_guard()
	_test_brain_reads_thin_spots()
	_test_brain_closes_and_backs_off()
	_test_tiers_are_ordered()
	_test_blows_on_the_partner()
	_test_stone_needs_ko()
	_test_tiers_fight_smarter()
	_test_hatsu_designs()
	_test_brain_throws_line_from_range()
	_test_brain_punishes_the_held()
	_test_brain_leaves_their_field()
	_test_brain_shields_against_shots()
	_test_brain_arms_cocoon_against_rushers()
	_test_brain_strings_combinations()
	_test_brain_counters_a_dropped_guard()
	_test_brain_breaks_holds()
	_test_notebook_habits_and_notes()
	_test_silk_resisted_by_guard_and_ken()
	_test_barks_keep_quiet()
	_test_brain_grabs_a_turtle()
	_test_brain_punishes_whiffs_and_breaks()
	_test_reflexes_by_move()
	_test_parry_and_grab_break_by_skill()
	_test_brain_mixes_high_and_low()
	_test_brain_baits_parries()
	_test_bias_by_situation()
	_test_notebook_defence_habits()
	_test_move_data()
	_test_round6_profiles()
	_test_brain_flares_off_pressure()
	_test_reflex_flare()
	_test_brain_juggles()
	_test_brain_ko_kicks_thin_legs()
	_test_brain_charges_a_turtle()
	_test_brain_launches_openings()
	_test_brain_armours_through_lights()
	_test_temper_seasons_round6()
	_test_cunning_by_tier()
	_test_brain_probes_first()
	_test_brain_saves_its_best()
	_test_brain_fakes_known_tells()
	_test_brain_looks_when_quiet()
	_test_brain_answers_known_tells()
	_test_brain_breaks_known_holds()
	_test_master_parries_a_rhythm()
	_test_master_punishes_whiffs_from_further()
	_test_master_breaks_a_held_guard()
	_test_master_answers_strings()
	_test_master_ko_only_into_openings()
	_test_master_winded()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


# --- Footwork ----------------------------------------------------------------------

func _test_footwork_plants_in_stance() -> void:
	var f := OpponentFootwork.new()
	f.reset(Vector3(2, 0, 3), 0.0)
	var lead := f.feet[OpponentFootwork.LEFT]
	var rear := f.feet[OpponentFootwork.RIGHT]
	_check(not lead.swinging and not rear.swinging, "both feet start planted")
	_check(lead.planted.z > rear.planted.z, "the lead foot stands ahead of the rear one")
	_check(lead.planted.x > 2.0 and rear.planted.x < 2.0, "lead foot to the left (+X), rear to the right")
	_check(rear.yaw < lead.yaw, "the rear toes turn out")


## Runs the footwork with the body moving at `velocity` for `seconds`; returns
## the order in which feet started steps.
func _walk(f: OpponentFootwork, velocity: Vector3, seconds: float, origin := Vector3.ZERO) -> Array:
	var order := []
	var both := false
	var t := 0.0
	var was := [false, false]
	while t < seconds:
		origin += velocity * DT
		f.update(DT, origin, 0.0, velocity)
		for side in 2:
			if f.feet[side].swinging and not was[side]:
				order.append(side)
			was[side] = f.feet[side].swinging
		t += DT
	return order


func _test_footwork_one_foot_at_a_time() -> void:
	var f := OpponentFootwork.new()
	f.reset(Vector3.ZERO, 0.0)
	var overlap := 0
	var origin := Vector3.ZERO
	var velocity := Vector3(0, 0, 0.6)
	for i in 240:
		origin += velocity * DT
		f.update(DT, origin, 0.0, velocity)
		if f.feet[0].swinging and f.feet[1].swinging:
			overlap += 1
	_check(overlap == 0, "walking pace: one foot in the air at a time (%d overlapping frames)" % overlap)


func _test_footwork_lead_foot_goes_first() -> void:
	var f := OpponentFootwork.new()
	f.reset(Vector3.ZERO, 0.0)
	var order := _walk(f, Vector3(0, 0, 0.9), 0.6)
	_check(not order.is_empty() and order[0] == OpponentFootwork.LEFT, "stepping in, the lead foot goes first (%s)" % str(order))


func _test_footwork_rear_foot_goes_first_backing_off() -> void:
	var f := OpponentFootwork.new()
	f.reset(Vector3.ZERO, 0.0)
	var order := _walk(f, Vector3(0, 0, -0.9), 0.6)
	_check(not order.is_empty() and order[0] == OpponentFootwork.RIGHT, "backing off, the rear foot goes first (%s)" % str(order))


func _test_footwork_side_foot_leads_sideways() -> void:
	var f := OpponentFootwork.new()
	f.reset(Vector3.ZERO, 0.0)
	var left := _walk(f, Vector3(0.9, 0, 0), 0.6)
	f.reset(Vector3.ZERO, 0.0)
	var right := _walk(f, Vector3(-0.9, 0, 0), 0.6)
	_check(not left.is_empty() and left[0] == OpponentFootwork.LEFT, "moving left, the left foot leads (%s)" % str(left))
	_check(not right.is_empty() and right[0] == OpponentFootwork.RIGHT, "moving right, the right foot leads (%s)" % str(right))


func _test_footwork_feet_keep_up() -> void:
	var f := OpponentFootwork.new()
	f.reset(Vector3.ZERO, 0.0)
	var origin := Vector3.ZERO
	var velocity := Vector3(0, 0, 2.0)
	var worst := 0.0
	for i in 180:
		origin += velocity * DT
		f.update(DT, origin, 0.0, velocity)
		for side in 2:
			var foot := f.feet[side]
			var gap := Vector2(foot.position.x - origin.x, foot.position.z - origin.z).length()
			worst = maxf(worst, gap)
	# A leg reaches about 0.95 m from the hip; the IK may drop the hips 0.3 m.
	_check(worst < 0.75, "at a fast 2 m/s the feet stay under the body (worst %.2f m)" % worst)


func _test_footwork_tidies_when_still() -> void:
	var f := OpponentFootwork.new()
	f.reset(Vector3.ZERO, 0.0)
	# The body shifts a little (less than a step) and then stands still.
	var origin := Vector3(0.07, 0, 0.0)
	var steps := [0]
	f.planted.connect(func(_s: int, _p: Vector3, _h: bool) -> void: steps[0] += 1)
	for i in 120:
		f.update(DT, origin, 0.0, Vector3.ZERO)
	_check(steps[0] >= 1, "an untidy stance is fixed with a small step after a moment (%d steps)" % steps[0])
	var error := Vector2(f.feet[0].planted.x - f.home(0, origin, 0.0).x, f.feet[0].planted.z - f.home(0, origin, 0.0).z).length()
	_check(error < f.tidy_distance + 0.01, "after tidying the lead foot is home (%.3f m)" % error)


func _test_footwork_lock_and_unlock() -> void:
	var f := OpponentFootwork.new()
	f.reset(Vector3.ZERO, 0.0)
	f.lock(OpponentFootwork.RIGHT)
	_walk(f, Vector3(0, 0, 0.8), 0.5)
	_check(not f.feet[OpponentFootwork.RIGHT].swinging, "a locked foot (a kick) never steps on its own")
	_check(f.weight_bias() > 0.5, "with the rear foot up the weight is over the lead")
	var landed := [false]
	f.planted.connect(func(side: int, _p: Vector3, hard: bool) -> void: landed[0] = side == OpponentFootwork.RIGHT and hard)
	f.unlock(OpponentFootwork.RIGHT, Vector3(0, 0, 0.5), 0.0)
	_check(landed[0] and not f.feet[OpponentFootwork.RIGHT].locked, "unlocking plants the kicking foot hard")


# --- Brain -----------------------------------------------------------------------------

func _brain(level := OpponentTier.Level.STEADY, seed_ := 7) -> OpponentBrain:
	return OpponentBrain.new(OpponentTier.profile(level), seed_)


func _seen(distance := 1.6) -> OpponentBrain.Seen:
	var seen := OpponentBrain.Seen.new()
	seen.distance = distance
	seen.densities = {R.HEAD: 1.0, R.TORSO: 1.0, R.LEFT_ARM: 1.0, R.RIGHT_ARM: 1.0, R.LEFT_LEG: 1.0, R.RIGHT_LEG: 1.0}
	return seen


func _own(since := 0.5) -> OpponentBrain.Own:
	var me := OpponentBrain.Own.new()
	me.since_attack = since
	return me


func _test_brain_punishes_ko() -> void:
	var brain := _brain()
	var seen := _seen(1.5)
	seen.ko = 0.5
	seen.densities[R.TORSO] = 0.3
	seen.densities[R.HEAD] = 0.5
	var plan := brain.decide(seen, _own())
	_check(plan.action == Action.ATTACK and plan.move == Move.JAB, "their Ko: it jabs at once (%s)" % OpponentBrain.ACTION_NAMES[plan.action])
	_check(plan.target == R.TORSO, "…at the barest of head and body (%s)" % AuraFlow.REGION_NAMES[plan.target])
	seen.distance = 3.5
	_check(brain.decide(seen, _own()).action == Action.APPROACH, "their Ko from far off: it closes in")


func _test_brain_respects_ren() -> void:
	var brain := _brain()
	var seen := _seen(1.8)
	seen.ren = 0.8
	var plan := brain.decide(seen, _own(3.0))
	# Trained (steady): it steps out, or braces in Ren with its split to
	# defence (Ken) and gives ground round them; a novice always steps out.
	var braced := plan.action == Action.CIRCLE and plan.armour and plan.bias < -0.2
	_check(plan.action == Action.RETREAT or braced, "a strong Ren up close: it steps out or braces in Ken (%s)" % plan.reason)
	var novice := _brain(OpponentTier.Level.NOVICE)
	var ran := 0
	for i in 40:
		ran += 1 if novice.decide(seen, _own(3.0)).action == Action.RETREAT else 0
	_check(ran == 40, "a novice always backs off a strong Ren (%d of 40)" % ran)
	seen.distance = 4.0
	_check(brain.decide(seen, _own(3.0)).action == Action.CIRCLE, "a strong Ren from outside: it circles and waits")


func _test_brain_looks_through_in() -> void:
	var brain := _brain(OpponentTier.Level.ADEPT)
	var seen := _seen(2.2)
	seen.in_strength = 0.9
	var gyo := 0
	for i in 40:
		if brain.decide(seen, _own()).action == Action.GYO:
			gyo += 1
	_check(gyo >= 15, "against In it looks with Gyo often (%d of 40)" % gyo)
	var me := _own()
	me.gyo = true
	_check(not OpponentBrain.hidden_from(seen, me), "with its own Gyo up, In hides nothing")


func _test_brain_goes_low_on_a_guard() -> void:
	var profile := OpponentTier.profile(OpponentTier.Level.NOVICE)
	profile.read_chance = 0.0
	profile.feint_chance = 0.0
	var brain := OpponentBrain.new(profile, 3)
	var seen := _seen(1.6)
	seen.guarding = true
	var low := 0
	var tries := 0
	for i in 200:
		var plan := brain.decide(seen, _own(5.0))
		if plan.action != Action.ATTACK:
			continue
		tries += 1
		if plan.target == R.LEFT_LEG:
			low += 1
	_check(tries > 20 and float(low) / tries > 0.45, "against a raised guard it mostly goes low (%d of %d)" % [low, tries])


func _test_brain_reads_thin_spots() -> void:
	var profile := OpponentTier.profile(OpponentTier.Level.ADEPT)
	profile.read_chance = 1.0
	profile.feint_chance = 0.0
	var brain := OpponentBrain.new(profile, 11)
	var seen := _seen(1.6)
	seen.densities[R.HEAD] = 0.4
	var hits := 0
	var tries := 0
	for i in 200:
		var plan := brain.decide(seen, _own(5.0))
		if plan.action != Action.ATTACK:
			continue
		tries += 1
		if plan.target == R.HEAD:
			hits += 1
	_check(tries > 20 and hits == tries, "reading the aura it aims at the thin spot (%d of %d)" % [hits, tries])


func _test_brain_closes_and_backs_off() -> void:
	var brain := _brain()
	_check(brain.decide(_seen(5.0), _own()).action == Action.APPROACH, "far away: it closes the distance")
	_check(brain.decide(_seen(0.5), _own()).action == Action.RETREAT, "smothered: it steps out")
	var attacks := 0
	for i in 60:
		if brain.decide(_seen(1.8), _own(4.0)).action == Action.ATTACK:
			attacks += 1
	var patient := 0
	for i in 60:
		if brain.decide(_seen(1.8), _own(0.2)).action == Action.ATTACK:
			patient += 1
	_check(attacks > patient + 15, "the longer since its last blow, the readier it is (%d vs %d of 60)" % [attacks, patient])


# --- Tiers --------------------------------------------------------------------------------

func _test_tiers_are_ordered() -> void:
	var novice := OpponentTier.profile(OpponentTier.Level.NOVICE)
	var steady := OpponentTier.profile(OpponentTier.Level.STEADY)
	var adept := OpponentTier.profile(OpponentTier.Level.ADEPT)
	_check(novice.reaction > steady.reaction and steady.reaction > adept.reaction, "reactions quicken with training (%.2f, %.2f, %.2f)" % [novice.reaction, steady.reaction, adept.reaction])
	_check(novice.tell_scale > adept.tell_scale, "a novice telegraphs longer")
	_check(novice.max_health < adept.max_health, "a deeper reserve takes more (%.0f vs %.0f)" % [novice.max_health, adept.max_health])
	_check(novice.stats.ryu_flow_rate < adept.stats.ryu_flow_rate, "an adept's Ryu moves faster")
	_check(not novice.uses_in and adept.uses_in, "only the adept hides its aura with In")
	_check(not novice.uses_ko and adept.uses_ko, "only the adept throws a real Ko")
	_check(novice.progress.is_unlocked(NenProgress.Technique.RYU), "even the novice has learned Ryu (it's the lesson)")


# --- Damage --------------------------------------------------------------------------------

func _test_blows_on_the_partner() -> void:
	var profile := OpponentTier.profile(OpponentTier.Level.NOVICE)
	var flow := AuraFlow.new(profile.stats)
	for i in 120:
		flow.step(DT, 1.0, true)
	var plain := DamageModel.resolve(10.0, 1.0, flow.density(R.TORSO))
	_check(absf(plain.damage - 10.0) < 0.5, "Ten on its even Ten is a plain exchange (%.1f)" % plain.damage)
	# Its Ryu into its striking arm leaves the head thin.
	flow.set_ryu(R.RIGHT_ARM, profile.strike_ryu)
	for i in 120:
		flow.step(DT, 1.0, true)
	var head := DamageModel.resolve(10.0, 1.0, flow.density(R.HEAD))
	_check(head.damage > plain.damage, "while it pours aura into its fist, a counter to the head hurts more (%.1f)" % head.damage)


func _test_stone_needs_ko() -> void:
	var cross := DamageModel.resolve(10.0, 1.0, BreakingSlab.DEFENCE)
	_check(cross.damage < BreakingSlab.CRACK_DAMAGE, "a Ten cross doesn't mark the stone (%.1f)" % cross.damage)
	var ren := DamageModel.resolve(10.0, 2.2, BreakingSlab.DEFENCE, 1.4)
	_check(ren.damage < BreakingSlab.BREAK_DAMAGE, "even with Ren it doesn't break (%.1f)" % ren.damage)
	# A novice's Ko at its spill limit: the fist holds most of the aura.
	var stats := NenProgress.apprentice().derive_stats(NenStats.new())
	var flow := AuraFlow.new(stats)
	flow.ko_held = true
	for i in 600:
		flow.step(DT, 1.0, true)
	var charge := flow.ko_charge
	var ko := DamageModel.resolve(16.0 * (0.35 + 0.65 * charge), flow.density(R.RIGHT_ARM), BreakingSlab.DEFENCE)
	_check(ko.damage >= BreakingSlab.BREAK_DAMAGE, "a full novice Ko (%.2f) breaks it (%.1f)" % [charge, ko.damage])
	# A plain Ryu heavy (no Ko) only cracks it: stone yields to concentration.
	var heavy := DamageModel.resolve(15.0, 6.5, BreakingSlab.DEFENCE)
	_check(heavy.damage >= BreakingSlab.CRACK_DAMAGE and heavy.damage < BreakingSlab.BREAK_DAMAGE * BreakingSlab.NON_KO_BREAK,
		"a Ryu heavy cracks it but doesn't break it (%.1f)" % heavy.damage)
	_check(flow.density(R.TORSO) < DamageModel.WEAK_BELOW, "…and leaves the body bare while it gathers (%.2f)" % flow.density(R.TORSO))


# --- Her Hatsu and the smarter fight ----------------------------------------------

const LINE := OpponentHatsu.LINE
const COCOON := OpponentHatsu.COCOON
const LV := OpponentTier.Level


func _hatsu_own(ready: Array[StringName]) -> OpponentBrain.Own:
	var me := _own(1.0)
	me.hatsu_ready = ready
	me.since_hatsu = 99.0
	me.bout_time = 30.0
	return me


func _count(brain: OpponentBrain, seen: OpponentBrain.Seen, me: OpponentBrain.Own, n: int, test: Callable) -> int:
	var hits := 0
	for i in n:
		if test.call(brain.decide(seen, me)):
			hits += 1
	return hits


func _test_tiers_fight_smarter() -> void:
	var p := [OpponentTier.profile(LV.NOVICE), OpponentTier.profile(LV.STEADY), OpponentTier.profile(LV.ADEPT)]
	_check(p[0].combo_chance == 0.0 and p[0].hatsu_chance == 0.0 and p[0].ren_break == 0.0,
		"a novice strings no combinations, has no Hatsu and can't break a hold")
	_check(p[1].combo_chance < p[2].combo_chance and p[1].broken_rhythm < p[2].broken_rhythm, "combinations and broken rhythm grow with training")
	_check(p[1].hatsu_gap > p[2].hatsu_gap and p[1].ren_break < p[2].ren_break, "an adept reaches for its Hatsu sooner and breaks stronger holds")
	_check(p[0].compel_resist < p[2].compel_resist, "a trained body fights a compel off better")


func _test_hatsu_designs() -> void:
	_check(OpponentHatsu.design_for(LV.NOVICE) == null and OpponentHatsu.ids_for(LV.NOVICE).is_empty(), "no Hatsu at Novice")
	var steady := OpponentHatsu.design_for(LV.STEADY)
	var adept := OpponentHatsu.design_for(LV.ADEPT)
	_check(steady.moves.size() == 1 and adept.moves.size() == 2, "Steady has one move, Adept two")
	for d: HatsuDesign in [steady, adept]:
		var problems: Array[String] = []
		for move in d.moves:
			problems.append_array(HatsuParts.move_problems(move))
		_check(problems.is_empty(), "%d-move design is well formed %s" % [d.moves.size(), problems])
		_check(d.capacity_used(OpponentHatsu.NEN_TYPE) <= HatsuDesign.CAPACITY,
			"it fits a Transmuter's mind (%.0f)" % d.capacity_used(OpponentHatsu.NEN_TYPE))
		_check(d.condition_level(&"chant") >= 0 and d.condition_multiplier() > 1.0, "the spoken name is a real condition (×%.2f)" % d.condition_multiplier())
	_check(OpponentHatsu.chant_for(LV.STEADY) > OpponentHatsu.chant_for(LV.ADEPT), "Steady says the name slowly, Adept briskly")
	_check(steady.condition_multiplier() > adept.condition_multiplier(), "the longer chant makes the thread stronger")
	for id: StringName in [&"tether", &"field"]:
		var script := load(HatsuParts.carrier_script_path(id)) as Script
		_check(script != null and script.can_instantiate(), "her %s carrier loads" % id)
	_check(HatsuParts.trigger_of(adept.moves[1]) == &"on_hit", "Cocoon waits for a blow (Riposte)")


func _test_brain_throws_line_from_range() -> void:
	var brain := _brain(LV.ADEPT, 3)
	var seen := _seen(5.0)
	var is_line := func(plan: OpponentBrain.Plan) -> bool: return plan.action == Action.HATSU and plan.hatsu == LINE
	var far := _count(brain, seen, _hatsu_own([LINE]), 80, is_line)
	_check(far >= 12, "from range it throws the line now and then (%d of 80)" % far)
	_check(_count(brain, seen, _hatsu_own([]), 80, is_line) == 0, "never when the line isn't ready")
	var close := _seen(1.2)
	_check(_count(brain, close, _hatsu_own([LINE]), 80, is_line) == 0, "never from inside striking range")
	var spent := _seen(5.0)
	spent.health = 0.2
	_check(_count(brain, spent, _hatsu_own([LINE]), 80, is_line) == 0, "never on a partner already beaten")
	var guarded := _seen(5.0)
	guarded.guarding = true
	guarded.ken = true
	var into_guard := _count(brain, guarded, _hatsu_own([LINE]), 80, is_line)
	_check(into_guard < far, "rarer into a raised guard and Ken (%d vs %d)" % [into_guard, far])
	var me := _hatsu_own([LINE])
	me.since_hatsu = 1.0
	_check(_count(brain, seen, me, 80, is_line) == 0, "it waits between Hatsu moves")


func _test_brain_punishes_the_held() -> void:
	var brain := _brain(LV.STEADY)
	var seen := _seen(1.6)
	seen.bound = 0.7
	var plan := brain.decide(seen, _own(0.2))
	_check(plan.action == Action.ATTACK and plan.move == Move.HEAVY, "held fast by its silk: a heavy blow at once (%s)" % plan.reason)
	seen.distance = 3.4
	_check(brain.decide(seen, _own(0.2)).action == Action.APPROACH, "held out of reach: it closes")


func _test_brain_leaves_their_field() -> void:
	var brain := _brain(LV.STEADY)
	var seen := _seen(2.2)
	seen.their_field = -1.0
	var plan := brain.decide(seen, _own(3.0))
	_check(plan.action == Action.RETREAT and plan.reason == "out of the field", "inside their field: it gets out (%s)" % plan.reason)
	seen.their_field = 3.0
	_check(brain.decide(seen, _own(3.0)).reason != "out of the field", "a field far off doesn't move it")


func _test_brain_shields_against_shots() -> void:
	var seen := _seen(4.5)
	seen.their_ranged = true
	var plan := _brain(LV.STEADY).decide(seen, _own(3.0))
	_check(plan.guard and plan.action == Action.CIRCLE, "their shot coming: guard turned to it, moving off the line")
	_check(not _brain(LV.NOVICE).decide(seen, _own(3.0)).guard, "a novice doesn't think to guard against it")
	var brain := _brain(LV.ADEPT)
	brain.notebook = OpponentNotebook.new()
	brain.notebook.hatsu_seen(HatsuParts.Reach.RANGED)
	brain.notebook.hatsu_seen(HatsuParts.Reach.RANGED)
	_check(brain.decide(seen, _own(3.0)).action == Action.APPROACH, "after their shots twice it closes the range instead")


func _test_brain_arms_cocoon_against_rushers() -> void:
	var is_cocoon := func(plan: OpponentBrain.Plan) -> bool: return plan.action == Action.HATSU and plan.hatsu == COCOON
	var seen := _seen(2.0)
	var calm := _count(_brain(LV.ADEPT, 5), seen, _hatsu_own([COCOON]), 100, is_cocoon)
	var brain := _brain(LV.ADEPT, 5)
	brain.notebook = OpponentNotebook.new()
	for i in 6:
		brain.notebook.rush_seen()
	var rushed := _count(brain, seen, _hatsu_own([COCOON]), 100, is_cocoon)
	_check(rushed > calm + 10, "it arms Cocoon against someone who keeps rushing in (%d vs %d)" % [rushed, calm])
	var me := _hatsu_own([COCOON])
	me.cocoon_armed = true
	_check(_count(brain, seen, me, 60, is_cocoon) == 0, "not again while it lies armed")


func _test_brain_strings_combinations() -> void:
	var seen := _seen(1.5)
	var combos := 0
	var attacks := 0
	var rhythm_ok := true
	var broken := 0
	var brain := _brain(LV.ADEPT, 11)
	for i in 400:
		var plan := brain.decide(seen, _own(4.0))
		if plan.action != Action.ATTACK:
			continue
		attacks += 1
		if not plan.combo.is_empty():
			combos += 1
			for r in plan.rhythm:
				rhythm_ok = rhythm_ok and r >= 0.02 and r <= 0.42
				if r > 0.2:
					broken += 1
	_check(attacks > 50 and combos > attacks / 5, "an adept strings blows together (%d of %d attacks)" % [combos, attacks])
	_check(rhythm_ok and broken > 0, "with a varied beat, sometimes a held half-beat (%d)" % broken)
	var novice := _brain(LV.NOVICE, 11)
	var any := false
	for i in 300:
		any = any or not novice.decide(seen, _own(4.0)).combo.is_empty()
	_check(not any, "a novice throws one blow at a time")


func _test_brain_counters_a_dropped_guard() -> void:
	var seen := _seen(1.0)
	var brain := _brain(LV.STEADY, 2)
	brain.notebook = OpponentNotebook.new()
	var before := 0
	for i in 50:
		before += 1 if brain.counter_after_strike(seen) else 0
	for i in 5:
		brain.notebook.after_strike(false)
	var after := 0
	for i in 50:
		after += 1 if brain.counter_after_strike(seen) else 0
	_check(before == 0 and after > 15, "once it has seen the guard drop after their blows, it hits the gap (%d of 50)" % after)
	var novice := _brain(LV.NOVICE, 2)
	novice.notebook = brain.notebook
	var n := 0
	for i in 50:
		n += 1 if novice.counter_after_strike(seen) else 0
	_check(n == 0, "a novice doesn't")
	_check(not brain.counter_after_strike(_seen(3.0)), "not from out of reach")


func _test_brain_breaks_holds() -> void:
	var adept := _brain(LV.ADEPT, 4)
	var broke := 0
	for i in 40:
		broke += 1 if adept.break_hold(0.7, 0.8) else 0
	_check(broke > 10, "an adept breaks a firm hold with Ren (%d of 40)" % broke)
	var never := 0
	for i in 40:
		never += 1 if adept.break_hold(1.2, 0.8) or adept.break_hold(0.5, 0.1) or _brain(LV.NOVICE).break_hold(0.3, 1.0) else 0
	_check(never == 0, "not a hold stronger than it, not on an empty reserve, never a novice")


func _test_notebook_habits_and_notes() -> void:
	var book := OpponentNotebook.new()
	_check(book.notes().size() == 1, "a quiet bout still gets a line: %s" % book.notes()[0])
	for i in 4:
		book.after_strike(false)
	book.after_strike(true)
	_check(book.habit(&"drops_guard") > 0.5, "four blows of five without a guard after: noticed (%.2f)" % book.habit(&"drops_guard"))
	book.ko_seen()
	book.ko_seen()
	book.line_result(&"guarded")
	book.observe(20.0, false, true)
	var notes := book.notes()
	_check(notes.size() == 3, "three notes at most")
	_check(notes[0].contains("guard drops"), "the strongest first: %s" % notes[0])
	var all := " ".join(notes)
	_check(all.contains("telegraph your Ko"), "it saw the Ko telegraphed")
	_check(book.habit(&"kites") > 0.9, "always out of reach: kiting")
	book.reset()
	_check(book.habit(&"drops_guard") == 0.0 and book.ko_tells == 0, "a new bout starts a clean page")
	book.she_used_in = true
	book.observe(12.0, false, false)
	_check(" ".join(book.notes()).contains("never looked with Gyo"), "she hid her Ryu and they never looked")


class _FakeCombat:
	var guarding := false


class _FakeNen:
	var ken_active := false
	var aura: AuraState


class _FakeBody:
	extends Node3D
	var combat := _FakeCombat.new()
	var nen := _FakeNen.new()
	var visual: Node3D


func _test_silk_resisted_by_guard_and_ken() -> void:
	var body := _FakeBody.new()
	root.add_child(body)
	body.visual = Node3D.new()
	body.add_child(body.visual)
	body.nen.aura = AuraState.new(NenStats.new())
	var front := body.global_position + Vector3(0, 0, 3)
	_check(is_equal_approx(OpponentHatsu.resistance(body, front), 1.0), "standing open, the silk takes hold in full")
	body.combat.guarding = true
	var guarded := OpponentHatsu.resistance(body, front)
	_check(guarded < 0.6, "a guard turned to it takes the gum (%.2f)" % guarded)
	_check(is_equal_approx(OpponentHatsu.resistance(body, body.global_position - Vector3(0, 0, 3)), 1.0), "a guard facing away doesn't")
	body.nen.ken_active = true
	_check(OpponentHatsu.resistance(body, front) < guarded, "Ken on top resists more")
	body.combat.guarding = false
	body.nen.ken_active = false
	body.nen.aura.force_mode(AuraState.Mode.ZETSU)
	_check(OpponentHatsu.resistance(body, front) > 1.0, "a body in Zetsu is bare to it")
	body.free()


func _test_barks_keep_quiet() -> void:
	var barks := OpponentBarks.new()
	_check(barks.say(&"line_caught") != "", "a line for a moment of its own")
	_check(barks.say(&"hit_hard") == "", "then quiet for a while")
	_check(barks.say(&"yield", true) != "", "a call that must be said is said")
	barks._quiet = 0.0
	_check(barks.say(&"line_caught") == "", "the same moment isn't voiced again soon")
	barks.free()


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL  " + label)
	else:
		print("ok    " + label)


# --- Defence, grabs, the mix-up and the Ryu split ---------------------------------

func _test_brain_grabs_a_turtle() -> void:
	var brain := _brain(LV.STEADY, 5)
	var seen := _seen(1.2)
	seen.guarding = true
	seen.guard_time = 2.0
	seen.turtling = true
	var is_grab := func(p: OpponentBrain.Plan) -> bool: return p.action == Action.ATTACK and p.move == Move.GRAB
	var grabs := _count(brain, seen, _own(1.0), 100, is_grab)
	seen.turtling = false
	seen.guard_time = 0.2
	var plain := _count(brain, seen, _own(1.0), 100, is_grab)
	_check(grabs > 15 and plain == 0, "a guard held too long gets grabbed (%d of 100), a raised one doesn't (%d)" % [grabs, plain])


func _test_brain_punishes_whiffs_and_breaks() -> void:
	# A launch is a punish too (it opens a juggle, round 6).
	var is_heavy := func(p: OpponentBrain.Plan) -> bool:
		return p.action == Action.ATTACK and (p.move == Move.HEAVY or p.move == Move.HIGH_KICK or p.move == Move.LAUNCH)
	var seen := _seen(1.4)
	seen.whiffed = true
	var adept := _count(_brain(LV.ADEPT, 3), seen, _own(0.3), 100, is_heavy)
	var novice := _count(_brain(LV.NOVICE, 3), seen, _own(0.3), 100, is_heavy)
	_check(adept > 55 and adept > novice + 25, "a whiffed big blow is punished, by an adept far more (%d vs %d of 100)" % [adept, novice])
	var broken := _seen(1.4)
	broken.guard_broken = true
	_check(_count(_brain(LV.NOVICE, 3), broken, _own(0.3), 50, is_heavy) > 35, "even a novice hits a broken guard")


func _test_reflexes_by_move() -> void:
	var profile := OpponentTier.profile(LV.ADEPT)
	profile.guard_chance = 1.0
	var brain := OpponentBrain.new(profile, 9)
	var seen := _seen(1.2)
	seen.striking = true
	seen.their_move = &"grab"
	var guards := 0
	for i in 60:
		guards += 1 if brain.reflex(seen, true) in [OpponentBrain.Reflex.GUARD, OpponentBrain.Reflex.PARRY] else 0
	_check(guards == 0, "a guard doesn't answer a grab: it steps out or is caught")
	seen.their_move = &"low_kick"
	var checks := 0
	for i in 60:
		checks += 1 if brain.reflex(seen, true) == OpponentBrain.Reflex.CHECK else 0
	_check(checks > 20, "a low kick is checked on the shin (%d of 60)" % checks)
	seen.their_move = &"jab"
	var broken_guard := 0
	for i in 60:
		broken_guard += 1 if brain.reflex(seen, true, false) in [OpponentBrain.Reflex.GUARD, OpponentBrain.Reflex.PARRY] else 0
	_check(broken_guard == 0, "with its guard broken it can only slip or take it")


func _parries(profile: OpponentTier.Profile, n := 300) -> int:
	profile.guard_chance = 1.0
	var brain := OpponentBrain.new(profile, 21)
	var seen := _seen(1.2)
	seen.striking = true
	seen.their_move = &"cross"
	var count := 0
	for i in n:
		count += 1 if brain.reflex(seen, true) == OpponentBrain.Reflex.PARRY else 0
	return count


func _test_parry_and_grab_break_by_skill() -> void:
	var novice := _parries(OpponentTier.profile(LV.NOVICE))
	var adept := _parries(OpponentTier.profile(LV.ADEPT))
	var oboro := _parries(MentorProfile.profile(MentorProfile.Phase.TEST))
	var last := _parries(MentorProfile.profile(MentorProfile.Phase.LAST))
	_check(novice < 40 and adept > novice * 2 and oboro > adept, "parries by skill: novice %d, adept %d, Oboro %d of 300" % [novice, adept, oboro])
	_check(last == 0, "never in the last exchange (Ko against Ko)")
	_check(MentorProfile.profile(MentorProfile.Phase.TEST).parry_tell > 0.5, "and Oboro's parries show a tell")
	var nb := OpponentBrain.new(OpponentTier.profile(LV.NOVICE), 4)
	var ob := OpponentBrain.new(MentorProfile.profile(MentorProfile.Phase.TEST), 4)
	var n_breaks := 0
	var o_breaks := 0
	var late := 0
	for i in 200:
		n_breaks += 1 if nb.breaks_grab(0.2) else 0
		o_breaks += 1 if ob.breaks_grab(0.2) else 0
		late += 1 if ob.breaks_grab(0.6) else 0
	_check(n_breaks < 40 and o_breaks > 100 and late == 0, "grab breaks by skill, only if in time (novice %d, Oboro %d, late %d of 200)" % [n_breaks, o_breaks, late])


func _test_brain_mixes_high_and_low() -> void:
	var tally := func(level: int) -> Dictionary:
		var brain := _brain(level, 13)
		var out := {}
		for i in 600:
			var p := brain.decide(_seen(1.5), _own(5.0))
			if p.action == Action.ATTACK:
				out[p.move] = int(out.get(p.move, 0)) + 1
				for m in p.combo:
					out[m] = int(out.get(m, 0)) + 1
		return out
	var adept: Dictionary = tally.call(LV.ADEPT)
	var novice: Dictionary = tally.call(LV.NOVICE)
	_check(int(adept.get(Move.LOW_KICK, 0)) > 5 and int(adept.get(Move.HIGH_KICK, 0)) > 3,
		"an adept kicks high and low (low %d, high %d)" % [adept.get(Move.LOW_KICK, 0), adept.get(Move.HIGH_KICK, 0)])
	_check(int(novice.get(Move.HIGH_KICK, 0)) == 0 and int(novice.get(Move.KICK, 0)) > 5, "a novice keeps to the thigh kick")


func _test_brain_baits_parries() -> void:
	var profile := OpponentTier.profile(LV.ADEPT)
	profile.feint_chance = 0.0
	var brain := OpponentBrain.new(profile, 6)
	var is_bait := func(p: OpponentBrain.Plan) -> bool: return p.action == Action.ATTACK and p.move == Move.FEINT
	var before := _count(brain, _seen(1.5), _own(5.0), 200, is_bait)
	brain.notebook = OpponentNotebook.new()
	brain.notebook.parry_seen(true)
	brain.notebook.parry_seen(true)
	var after := _count(brain, _seen(1.5), _own(5.0), 200, is_bait)
	_check(before == 0 and after > 20, "once they parry, it feints to bait the parry (%d of 200)" % after)


func _test_bias_by_situation() -> void:
	var adept := _brain(LV.ADEPT, 8)
	var novice := _brain(LV.NOVICE, 8)
	var low := _own()
	low.health = 0.2
	_check(adept.choose_bias(_seen(), low) < -0.4, "low on health it leans to defence (%.2f)" % adept.choose_bias(_seen(), low))
	var turtle := _seen()
	turtle.turtling = true
	_check(adept.choose_bias(turtle, _own()) > 0.4, "against a turtle it leans to offence (%.2f)" % adept.choose_bias(turtle, _own()))
	var ko := _seen(3.5)
	ko.ko = 0.6
	_check(adept.choose_bias(ko, _own()) < -0.5, "their Ko gathering out of reach: brace (%.2f)" % adept.choose_bias(ko, _own()))
	_check(absf(novice.choose_bias(turtle, _own())) < absf(adept.choose_bias(turtle, _own())), "a novice barely leans")
	var plan := adept.decide(_seen(5.0), _own())
	_check(plan.bias >= -1.0 and plan.bias <= 1.0, "every plan carries a split to lean into (%.2f)" % plan.bias)


func _test_notebook_defence_habits() -> void:
	var nb := OpponentNotebook.new()
	for i in 4:
		nb.strike_started(&"cross")
	_check(nb.habit(&"repeats") > 0.5, "the same blow again and again reads as a habit")
	nb.observe(10.0, false, false)
	nb.turtled(5.0)
	_check(nb.habit(&"turtles") > 0.5, "half a bout behind a guard reads as turtling")
	nb.parry_seen(true)
	nb.parry_seen(true)
	_check(nb.habit(&"parries") >= 1.0, "two parries of hers: they parry")
	var notes := nb.notes(5)
	_check(notes.any(func(n: String) -> bool: return "guard" in n or "parr" in n), "and the card says so")


func _test_move_data() -> void:
	var k := OpponentMoves.knockback(Move.HIGH_KICK, Vector3(0, 0, 1))
	_check(k.z > 1.0 and k.y > 0.0, "a high kick sends the body back along the kick (%s)" % k)
	var t := OpponentMoves.knockback(Move.GRAB, Vector3(1, 0, 0), true)
	_check(t.x > 3.0 and t.y > 2.0, "a throw launches up and over (%s)" % t)
	var ok := true
	for m in [Move.JAB, Move.HEAVY, Move.KICK, Move.LOW_KICK, Move.HIGH_KICK, Move.GRAB]:
		ok = ok and OpponentMoves.TELL.has(m) and OpponentMoves.DAMAGE.has(m) and OpponentMoves.GUARD_WEAR.has(m)
	_check(ok, "every move has a tell, a damage and a guard wear")
	_check(OpponentMoves.GUARD_WEAR[Move.HIGH_KICK] > OpponentMoves.GUARD_WEAR[Move.JAB], "a high kick wears a guard far more than a jab")


# --- Round 6: Ren in the fight, Ko-kicks, charges, launches and juggles ----------

func _test_round6_profiles() -> void:
	var lv := [OpponentTier.profile(LV.NOVICE), OpponentTier.profile(LV.STEADY), OpponentTier.profile(LV.ADEPT)]
	_check(lv[0].flare_chance < lv[1].flare_chance and lv[1].flare_chance < lv[2].flare_chance,
		"Ren flares by training (%.2f < %.2f < %.2f)" % [lv[0].flare_chance, lv[1].flare_chance, lv[2].flare_chance])
	_check(lv[0].juggle_hits == 0 and lv[1].juggle_hits == 1 and lv[2].juggle_hits == Strike.JUGGLE_CAP,
		"juggles: none for a novice, one for steady, the full cap for an adept")
	_check(lv[0].tech_chance < lv[2].tech_chance and lv[2].kip_up > lv[0].kip_up, "an adept techs and kips up far more")
	_check(lv[0].ko_kick_chance == 0.0 and lv[2].ko_kick_chance > 0.3, "only a trained Ko user Ko-kicks")
	var ok := true
	for m in [Move.LAUNCH, Move.AIR]:
		ok = ok and OpponentMoves.TELL.has(m) and OpponentMoves.DAMAGE.has(m) and OpponentMoves.GUARD_WEAR.has(m) \
			and OpponentMoves.KNOCKBACK.has(m) and OpponentMoves.ID.has(m)
	_check(ok, "launch and air blows have their data")
	_check(OpponentMoves.knockback(Move.LAUNCH, Vector3(0, 0, 1)).y > 4.0, "the launcher lifts")
	_check(OpponentMoves.juggle_lift(1) > OpponentMoves.juggle_lift(2) and OpponentMoves.juggle_lift(Strike.JUGGLE_CAP) == 0.0,
		"each juggle blow lifts less, and the cap lets the body fall")


func _flare_seen() -> OpponentBrain.Seen:
	var seen := _seen(1.4)
	seen.pressing = true
	return seen


func _test_brain_flares_off_pressure() -> void:
	var is_flare := func(p: OpponentBrain.Plan) -> bool: return p.action == Action.FLARE
	var me := _own(0.3)
	me.flare_ready = true
	var adept := _count(_brain(LV.ADEPT, 4), _flare_seen(), me, 200, is_flare)
	var novice := _count(_brain(LV.NOVICE, 4), _flare_seen(), me, 200, is_flare)
	var spent := _count(_brain(LV.ADEPT, 4), _flare_seen(), _own(0.3), 200, is_flare)
	var calm := _seen(1.4)
	var unpressed := _count(_brain(LV.ADEPT, 4), calm, me, 200, is_flare)
	_check(adept > 40 and adept > novice * 3, "pressed up close, an adept bursts Ren out (%d vs a novice's %d of 200)" % [adept, novice])
	_check(spent == 0 and unpressed == 0, "never on cooldown or without pressure (%d, %d)" % [spent, unpressed])
	var far := _flare_seen()
	far.distance = 3.2
	_check(_count(_brain(LV.ADEPT, 4), far, me, 100, is_flare) == 0, "never with them outside the flare's reach")


func _test_reflex_flare() -> void:
	var profile := OpponentTier.profile(LV.ADEPT)
	profile.guard_chance = 1.0
	var brain := OpponentBrain.new(profile, 11)
	var seen := _flare_seen()
	seen.striking = true
	seen.their_move = &"jab"
	var flares := 0
	var without := 0
	for i in 200:
		flares += 1 if brain.reflex(seen, true, true, true) == OpponentBrain.Reflex.FLARE else 0
		without += 1 if brain.reflex(seen, true, true, false) == OpponentBrain.Reflex.FLARE else 0
	_check(flares > 25 and without == 0, "as a pressed blow starts it can answer with a flare (%d of 200), only when ready" % flares)
	seen.their_move = &"grab"
	var on_grab := 0
	for i in 100:
		on_grab += 1 if brain.reflex(seen, true, true, true) == OpponentBrain.Reflex.FLARE else 0
	_check(on_grab == 0, "a grab isn't flared at (it is stepped out of)")


func _test_brain_juggles() -> void:
	var seen := _seen(1.3)
	seen.airborne = true
	var is_air := func(p: OpponentBrain.Plan) -> bool: return p.action == Action.ATTACK and p.move == Move.AIR
	var me := _own(0.1)
	_check(_count(_brain(LV.ADEPT, 2), seen, me, 20, is_air) == 20, "an adept follows its launch into the air")
	me.juggle = Strike.JUGGLE_CAP
	_check(_count(_brain(LV.ADEPT, 2), seen, me, 20, is_air) == 0, "...up to the juggle cap, then lets them fall")
	var steady := _own(0.1)
	steady.juggle = 1
	_check(_count(_brain(LV.STEADY, 2), seen, steady, 20, is_air) == 0, "steady takes one air blow only")
	_check(_count(_brain(LV.NOVICE, 2), seen, _own(0.1), 20, is_air) == 0, "a novice doesn't juggle")


func _test_brain_ko_kicks_thin_legs() -> void:
	var seen := _seen(1.7)
	seen.densities[R.LEFT_LEG] = 0.3
	seen.densities[R.RIGHT_LEG] = 0.3
	var is_ko_kick := func(p: OpponentBrain.Plan) -> bool:
		return p.action == Action.ATTACK and p.ko and OpponentMoves.is_kick(p.move)
	var me := _own(4.0)
	me.gyo = true
	var with_gyo := _count(_brain(LV.ADEPT, 6), seen, me, 300, is_ko_kick)
	var blind := _count(_brain(LV.ADEPT, 6), seen, _own(4.0), 300, is_ko_kick)
	var novice := _count(_brain(LV.NOVICE, 6), seen, me, 300, is_ko_kick)
	_check(with_gyo > 15 and blind == 0 and novice == 0,
		"legs reading thin under its Gyo draw Ko-kicks (%d of 300; without Gyo %d, a novice %d)" % [with_gyo, blind, novice])


func _test_brain_charges_a_turtle() -> void:
	var seen := _seen(1.3)
	seen.guarding = true
	seen.guard_time = 2.0
	seen.turtling = true
	var is_charge := func(p: OpponentBrain.Plan) -> bool: return p.action == Action.ATTACK and p.move == Move.HEAVY and p.charge
	var adept := _count(_brain(LV.ADEPT, 8), seen, _own(1.0), 200, is_charge)
	var open := _count(_brain(LV.ADEPT, 8), _seen(1.3), _own(1.0), 200, is_charge)
	_check(adept > 25 and open == 0, "a turtle gets a charged heavy (%d of 200), an open body doesn't (%d)" % [adept, open])


func _test_brain_launches_openings() -> void:
	var seen := _seen(1.4)
	seen.guard_broken = true
	var is_launch := func(p: OpponentBrain.Plan) -> bool: return p.action == Action.ATTACK and p.move == Move.LAUNCH
	var adept := _count(_brain(LV.ADEPT, 12), seen, _own(0.3), 200, is_launch)
	var novice := _count(_brain(LV.NOVICE, 12), seen, _own(0.3), 200, is_launch)
	_check(adept > 40 and novice == 0, "a broken guard is launched by an adept (%d of 200), never by a novice" % adept)


func _test_brain_armours_through_lights() -> void:
	var seen := _flare_seen()
	seen.distance = 1.7
	var armoured := func(p: OpponentBrain.Plan) -> bool: return p.action == Action.ATTACK and p.armour
	var adept := _count(_brain(LV.ADEPT, 14), seen, _own(4.0), 300, armoured)
	seen.strike_heavy = true
	var heavy := _count(_brain(LV.ADEPT, 14), seen, _own(4.0), 300, armoured)
	_check(adept > 20 and heavy == 0, "against a flurry of lights it holds Ren and trades (%d of 300), not against heavies" % adept)


func _test_temper_seasons_round6() -> void:
	var id := WandererIdentity.new()
	id.temper = WandererIdentity.Temper.GRUFF
	var gruff := WandererIdentity.season(OpponentTier.profile(LV.STEADY), id, LV.STEADY)
	id.temper = WandererIdentity.Temper.WEARY
	var weary := WandererIdentity.season(OpponentTier.profile(LV.STEADY), id, LV.STEADY)
	id.temper = WandererIdentity.Temper.PLAYFUL
	var playful := WandererIdentity.season(OpponentTier.profile(LV.STEADY), id, LV.STEADY)
	_check(gruff.armour_chance > weary.armour_chance and gruff.charge_chance > weary.charge_chance,
		"a gruff wanderer walks through lights and charges more than a weary one")
	_check(weary.flare_chance < gruff.flare_chance and weary.kip_up == 0.0, "a weary one rarely flares and never kips up")
	_check(playful.launch_chance > weary.launch_chance and playful.kip_up > gruff.kip_up, "a playful one loves the air game")


# --- The information war (HatsuKnowledge) --------------------------------------------

func _test_cunning_by_tier() -> void:
	var p := [OpponentTier.profile(LV.NOVICE), OpponentTier.profile(LV.STEADY), OpponentTier.profile(LV.ADEPT)]
	var n: OpponentTier.Profile = p[0]
	_check(n.probe_time == 0.0 and n.cloak_chance == 0.0 and n.hatsu_feint == 0.0 and n.save_best == 0.0 and n.gyo_quiet == 0.0 \
		and n.prefers_unseen == 0.0, "a novice is honest: no probing, no In casts, no false tells, nothing saved")
	_check(p[1].probe_time < p[2].probe_time and p[1].save_best < p[2].save_best and p[1].hatsu_feint < p[2].hatsu_feint,
		"an adept probes longer, saves more, fakes more tells than a steady fighter")
	_check(p[2].cloak_chance > 0.3 and p[1].cloak_chance == 0.0, "only an adept with In casts under it")
	_check(p[0].learns < p[2].learns and p[0].counters_known < p[2].counters_known, "a trained reader learns faster and answers more of what it knows")


func _test_brain_probes_first() -> void:
	var brain := OpponentBrain.new(OpponentTier.profile(LV.ADEPT), 31)
	var seen := _seen(4.0)
	var me := _hatsu_own([LINE] as Array[StringName])
	me.bout_time = 2.0
	var early := _count(brain, seen, me, 300, func(pl: OpponentBrain.Plan) -> bool: return pl.action == Action.HATSU)
	_check(early == 0, "an adept keeps its Hatsu back while it probes (%d)" % early)
	seen.committed = true
	var punish := _count(brain, seen, me, 300, func(pl: OpponentBrain.Plan) -> bool: return pl.action == Action.HATSU)
	_check(punish > 0, "unless they commit (%d)" % punish)
	seen.committed = false
	seen.shown_hatsu = true
	var shown := _count(brain, seen, me, 300, func(pl: OpponentBrain.Plan) -> bool: return pl.action == Action.HATSU)
	_check(shown > 0, "or once they have shown theirs (%d)" % shown)
	var novice := OpponentBrain.new(OpponentTier.profile(LV.STEADY), 32)
	novice.profile.probe_time = 0.0
	var me2 := _hatsu_own([LINE] as Array[StringName])
	me2.bout_time = 2.0
	_check(_count(novice, _seen(4.0), me2, 300, func(pl: OpponentBrain.Plan) -> bool: return pl.action == Action.HATSU) > 0,
		"a fighter who doesn't probe throws it at once")


func _test_brain_saves_its_best() -> void:
	var brain := OpponentBrain.new(OpponentTier.profile(LV.ADEPT), 33)
	var me := _hatsu_own([LINE, COCOON] as Array[StringName])
	me.hatsu_best = LINE
	var seen := _seen(4.0)
	seen.shown_hatsu = true
	var calm := _count(brain, seen, me, 400, func(pl: OpponentBrain.Plan) -> bool: return pl.hatsu == LINE)
	seen.committed = true
	var opened := _count(brain, seen, me, 400, func(pl: OpponentBrain.Plan) -> bool: return pl.hatsu == LINE)
	_check(opened > calm * 2, "its strongest move waits for them to commit (%d vs %d)" % [opened, calm])
	seen.committed = false
	me.hatsu_known = {LINE: 1.0}
	var known := _count(brain, seen, me, 400, func(pl: OpponentBrain.Plan) -> bool: return pl.hatsu == LINE)
	me.hatsu_best = &""
	var unsaved_known := _count(brain, seen, me, 400, func(pl: OpponentBrain.Plan) -> bool: return pl.hatsu == LINE)
	me.hatsu_known = {}
	var unsaved_fresh := _count(brain, seen, me, 400, func(pl: OpponentBrain.Plan) -> bool: return pl.hatsu == LINE)
	_check(unsaved_known < unsaved_fresh, "a move they know well is used less than a fresh one (%d vs %d)" % [unsaved_known, unsaved_fresh])
	_check(known <= calm + 5, "and a known best move is saved no less")


func _test_brain_fakes_known_tells() -> void:
	var brain := OpponentBrain.new(OpponentTier.profile(LV.ADEPT), 34)
	var seen := _seen(4.0)
	seen.shown_hatsu = true
	var me := _hatsu_own([LINE] as Array[StringName])
	var none := _count(brain, seen, me, 400, func(pl: OpponentBrain.Plan) -> bool: return pl.feint_hatsu)
	me.hatsu_tell_known = {LINE: true}
	var fakes := _count(brain, seen, me, 400, func(pl: OpponentBrain.Plan) -> bool: return pl.feint_hatsu)
	var real := _count(brain, seen, me, 400, func(pl: OpponentBrain.Plan) -> bool: return pl.action == Action.HATSU and not pl.feint_hatsu)
	_check(none == 0 and fakes > 0 and real > fakes, "a tell they know is sometimes faked, mostly real (%d fake, %d real)" % [fakes, real])
	me.hatsu_tell_known = {}
	var cloaked := _count(brain, seen, me, 400, func(pl: OpponentBrain.Plan) -> bool: return pl.cloak)
	_check(cloaked > 0, "a move they don't know is sometimes cast under In (%d)" % cloaked)
	var honest := OpponentBrain.new(OpponentTier.profile(LV.STEADY), 35)
	_check(_count(honest, seen, me, 400, func(pl: OpponentBrain.Plan) -> bool: return pl.cloak) == 0, "a steady fighter without In never cloaks a cast")


func _test_brain_looks_when_quiet() -> void:
	var adept := OpponentBrain.new(OpponentTier.profile(LV.ADEPT), 36)
	var novice := OpponentBrain.new(OpponentTier.profile(LV.NOVICE), 37)
	var seen := _seen(3.0)
	var me := _own(0.2)
	me.reserve = 1.0
	var busy := _count(adept, seen, me, 300, func(pl: OpponentBrain.Plan) -> bool: return pl.action == Action.GYO)
	seen.quiet = 6.0
	var quiet := _count(adept, seen, me, 300, func(pl: OpponentBrain.Plan) -> bool: return pl.action == Action.GYO)
	_check(quiet > busy + 20, "they go quiet: an adept looks with Gyo (%d vs %d)" % [quiet, busy])
	seen.quiet = 0.0
	seen.suspect = 1.0
	var suspect := _count(adept, seen, me, 300, func(pl: OpponentBrain.Plan) -> bool: return pl.action == Action.GYO)
	_check(suspect > busy + 20, "something laid where it couldn't see: it looks (%d)" % suspect)
	seen.quiet = 6.0
	_check(_count(novice, seen, me, 300, func(pl: OpponentBrain.Plan) -> bool: return pl.action == Action.GYO) == 0, "a novice doesn't think to look")


func _test_brain_answers_known_tells() -> void:
	var brain := OpponentBrain.new(OpponentTier.profile(LV.ADEPT), 38)
	var shot := HatsuParts.make_move("Pebble", &"shot", [&"impact"])
	var chain := HatsuParts.make_move("Hook", &"tether", [&"bind"])
	var seen := _seen(5.0)
	seen.their_tell = true
	seen.their_tell_move = shot
	seen.their_tell_known = 0.0
	var unknown := 0
	for i in 200:
		if brain.tell_reflex(seen) != OpponentBrain.Reflex.NONE:
			unknown += 1
	_check(unknown == 0, "an unknown tell gets no answer: it lands at full surprise")
	seen.their_tell_known = 1.0
	var slips := 0
	for i in 200:
		if brain.tell_reflex(seen) == OpponentBrain.Reflex.SLIP:
			slips += 1
	_check(slips > 150, "a known shot's tell: it steps off the line (%d/200)" % slips)
	seen.their_tell_move = chain
	seen.distance = 1.8
	var flares := 0
	for i in 200:
		if brain.tell_reflex(seen, true) == OpponentBrain.Reflex.FLARE:
			flares += 1
	_check(flares > 150, "a known bind up close: Ren ready to burst it (%d/200)" % flares)
	var k := HatsuKnowledge.new("adept", "you")
	for i in 6:
		k.tell_seen(true)
	k.tell_seen(false)
	brain.knowledge = k
	seen.their_tell_move = shot
	var believed := 0
	for i in 200:
		if brain.tell_reflex(seen) != OpponentBrain.Reflex.NONE:
			believed += 1
	_check(believed < slips * 0.4, "a bluffer's tells are believed far less (%d)" % believed)


func _test_brain_breaks_known_holds() -> void:
	var brain := OpponentBrain.new(OpponentTier.profile(LV.STEADY), 39)
	var unknown := 0
	var known := 0
	for i in 400:
		if brain.break_hold(0.8, 1.0, 0.0):
			unknown += 1
		if brain.break_hold(0.8, 1.0, 1.0):
			known += 1
	_check(unknown == 0 and known > 150, "a hold just past its Ren is broken only once it is known (%d vs %d)" % [known, unknown])


# --- MASTER (the challenge board's top level) ---------------------------------------

## A notebook that has heard `n` blows on a steady beat (or a ragged one).
func _beat_notebook(gap: float, ragged := false, n := 8) -> OpponentNotebook:
	var nb := OpponentNotebook.new()
	var t := 1.0
	for i in n:
		nb.strike_started(&"jab", t)
		t += gap + ((0.35 if i % 2 == 0 else -0.2) if ragged else 0.0)
	return nb


func _test_master_parries_a_rhythm() -> void:
	var steady := _beat_notebook(0.5)
	var ragged := _beat_notebook(0.5, true)
	_check(steady.habit(&"rhythm") > 0.8 and ragged.habit(&"rhythm") < 0.2,
		"the notebook hears a beat (%.2f) and a broken one (%.2f)" % [steady.habit(&"rhythm"), ragged.habit(&"rhythm")])
	var master := OpponentBrain.new(OpponentTier.profile(LV.MASTER), 31)
	master.notebook = steady
	var adept := OpponentBrain.new(OpponentTier.profile(LV.ADEPT), 31)
	adept.notebook = _beat_notebook(0.5)
	var m_ant := 0
	var a_ant := 0
	for i in 200:
		m_ant += 1 if master.anticipates() else 0
		a_ant += 1 if adept.anticipates() else 0
	master.notebook = ragged
	var r_ant := 0
	for i in 200:
		r_ant += 1 if master.anticipates() else 0
	_check(m_ant > 120 and a_ant == 0 and r_ant < 30,
		"a master times its parry into your beat (%d of 200), an adept never does, a varied beat beats it (%d)" % [m_ant, r_ant])
	# On the blow itself, a beat it has read makes its parry likelier.
	var p := OpponentTier.profile(LV.MASTER)
	p.guard_chance = 1.0
	var on_beat := OpponentBrain.new(p, 33)
	on_beat.notebook = _beat_notebook(0.5)
	var off_beat := OpponentBrain.new(p, 33)
	off_beat.notebook = _beat_notebook(0.5, true)
	var seen := _seen(1.2)
	seen.striking = true
	seen.their_move = &"cross"
	var a := 0
	var b := 0
	for i in 300:
		a += 1 if on_beat.reflex(seen, true) == OpponentBrain.Reflex.PARRY else 0
		b += 1 if off_beat.reflex(seen, true) == OpponentBrain.Reflex.PARRY else 0
	_check(a > b + 60, "parries on a beat far more than off it (%d vs %d of 300)" % [a, b])


func _test_master_punishes_whiffs_from_further() -> void:
	var is_punish := func(p: OpponentBrain.Plan) -> bool:
		return p.action == Action.ATTACK and (p.move in [Move.HEAVY, Move.HIGH_KICK, Move.LAUNCH])
	var seen := _seen(1.4)
	seen.whiffed = true
	var master := _count(_brain(LV.MASTER, 3), seen, _own(0.3), 200, is_punish)
	var adept := _count(_brain(LV.ADEPT, 3), seen, _own(0.3), 200, is_punish)
	_check(master >= 190 and master > adept, "a master punishes every whiff it can reach (%d of 200; an adept %d)" % [master, adept])
	var far := _seen(2.4)
	far.whiffed = true
	var m_far := _count(_brain(LV.MASTER, 3), far, _own(0.3), 100, is_punish)
	var a_far := _count(_brain(LV.ADEPT, 3), far, _own(0.3), 100, is_punish)
	_check(m_far > 80 and a_far == 0, "...and closes the ground to do it (from 2.4 m: %d vs %d of 100)" % [m_far, a_far])


func _test_master_breaks_a_held_guard() -> void:
	var seen := _seen(1.2)
	seen.guarding = true
	seen.turtling = true
	seen.guard_time = 0.8
	var is_charge := func(p: OpponentBrain.Plan) -> bool: return p.action == Action.ATTACK and p.move == Move.HEAVY and p.charge
	var is_grab := func(p: OpponentBrain.Plan) -> bool: return p.action == Action.ATTACK and p.move == Move.GRAB
	var early_charge := _count(_brain(LV.MASTER, 8), seen, _own(1.0), 200, is_charge)
	var early_grab := _count(_brain(LV.MASTER, 8), seen, _own(1.0), 200, is_grab)
	seen.guard_time = 1.6
	var late_grab := _count(_brain(LV.MASTER, 8), seen, _own(1.0), 200, is_grab)
	_check(early_charge > 60 and early_grab == 0, "a guard held 0.8 s gets a charged heavy (%d of 200), not the hands" % early_charge)
	_check(late_grab > 100, "held past 1.2 s, it grabs (%d of 200)" % late_grab)
	var m := OpponentTier.profile(LV.MASTER)
	var a := OpponentTier.profile(LV.ADEPT)
	_check(m.turtle_read < a.turtle_read, "it reads a held guard as turtling sooner (%.1f s vs %.1f s)" % [m.turtle_read, a.turtle_read])


func _test_master_answers_strings() -> void:
	var me := _own(0.3)
	me.flare_ready = true
	var is_flare := func(p: OpponentBrain.Plan) -> bool: return p.action == Action.FLARE
	var is_ken := func(p: OpponentBrain.Plan) -> bool: return p.action == Action.CIRCLE and p.armour
	var flares := _count(_brain(LV.MASTER, 4), _flare_seen(), me, 200, is_flare)
	_check(flares > 60, "pressed by a string with a flare ready, it flares (%d of 200)" % flares)
	var spent := _own(0.3)
	var ken := _count(_brain(LV.MASTER, 4), _flare_seen(), spent, 200, is_ken)
	var adept_ken := _count(_brain(LV.ADEPT, 4), _flare_seen(), spent, 200, is_ken)
	_check(ken > 60 and adept_ken == 0, "flare spent, it holds Ken through the string (%d of 200; an adept %d)" % [ken, adept_ken])


func _test_master_ko_only_into_openings() -> void:
	var is_ko := func(p: OpponentBrain.Plan) -> bool: return p.action == Action.ATTACK and p.ko
	var me := _own(4.0)
	me.gyo = true
	var neutral := _seen(1.6)
	neutral.densities[R.LEFT_LEG] = 0.3
	neutral.densities[R.RIGHT_LEG] = 0.3
	var m_neutral := _count(_brain(LV.MASTER, 6), neutral, me, 400, is_ko)
	var a_neutral := _count(_brain(LV.ADEPT, 6), neutral, me, 400, is_ko)
	var open := _seen(1.4)
	open.whiffed = true
	var m_open := _count(_brain(LV.MASTER, 6), open, _own(0.3), 200, is_ko)
	_check(m_neutral == 0 and a_neutral > 0, "a master never throws Ko into a ready opponent (%d of 400; an adept %d)" % [m_neutral, a_neutral])
	_check(m_open > 60, "it puts Ko into an opening (%d of 200 whiffs)" % m_open)


func _test_master_winded() -> void:
	var brain := _brain(LV.MASTER, 4)
	var low := _own(0.3)
	low.reserve = 0.2
	low.flare_ready = true
	_check(brain.is_winded(low) and not _brain(LV.ADEPT).is_winded(low), "a master below 28% reserve is winded; an adept never is")
	var is_flare := func(p: OpponentBrain.Plan) -> bool: return p.action == Action.FLARE
	var is_ko := func(p: OpponentBrain.Plan) -> bool: return p.action == Action.ATTACK and p.ko
	var open := _seen(1.4)
	open.whiffed = true
	_check(_count(brain, _flare_seen(), low, 200, is_flare) == 0 and _count(brain, open, low, 200, is_ko) == 0,
		"winded, it neither flares nor throws Ko")

