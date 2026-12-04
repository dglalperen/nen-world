extends SceneTree
## Unit tests for the sparring partner's logic: OpponentFootwork (step rules,
## planting), OpponentBrain (what it does against Ko, Ren, In and a guard),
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
	_check(plan.action == Action.RETREAT, "a strong Ren up close: it steps out (%s)" % OpponentBrain.ACTION_NAMES[plan.action])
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
	_check(flow.density(R.TORSO) < DamageModel.WEAK_BELOW, "…and leaves the body bare while it gathers (%.2f)" % flow.density(R.TORSO))


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL  " + label)
	else:
		print("ok    " + label)
