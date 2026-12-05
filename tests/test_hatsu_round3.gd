extends SceneTree
## Round-3 composed Hatsu: move mastery (NenProgress, HatsuParts), the
## diminishing returns on control (NenEffects), the random design generator
## (HatsuPresets.random_design), and the new parts: the Relay Burst carrier,
## the Echo trigger, the Covenant effect and the Barbed property. Run:
##   godot --headless --path . -s tests/test_hatsu_round3.gd
## Exits with code 1 if any check fails.

const P = preload("res://scripts/hatsu/compose/hatsu_parts.gd")
const SimBody = preload("res://scripts/hatsu/sim/sim_body.gd")
const DT := 1.0 / 30.0

var _failures := 0
var _checks := 0


func _initialize() -> void:
	await process_frame
	_test_mastery_numbers()
	_test_mastery_training()
	_test_mastery_carry()
	_test_dr_steps()
	_test_dr_cap()
	_test_random_designs()
	_test_new_parts_catalog()
	_test_covenant()
	_test_barbed()
	_test_relay_carrier()
	_test_balance_pass()
	print("")
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if ok:
		print("  ok   " + what)
	else:
		_failures += 1
		print("  FAIL " + what)


func _body(at := Vector3.ZERO) -> SimBody:
	var b := SimBody.new(NenType.Type.MANIPULATOR, 100.0)
	root.add_child(b)
	b.global_position = at
	return b


# --- Mastery ---------------------------------------------------------------------------

func _test_mastery_numbers() -> void:
	for aspect: StringName in P.MASTERY_ASPECTS:
		_check(is_equal_approx(P.mastery_factor(P.MASTERY_BASE, aspect), 1.0), "%s: a move as written (base mastery) is unchanged" % aspect)
	_check(P.mastery_factor(1.0, &"potency") > 1.0 and P.mastery_factor(0.0, &"potency") < 1.0, "mastery strengthens, clumsiness weakens")
	_check(P.mastery_factor(1.0, &"cost") < 1.0 and P.mastery_factor(0.0, &"cost") > 1.0, "a mastered move costs less, a clumsy one more")
	_check(P.mastery_grade(0.1) == "novice" and P.mastery_grade(0.5) == "adept" and P.mastery_grade(0.96) == "mastered", "grades")
	_check(is_equal_approx(P.next_milestone(0.3), 0.5) and P.next_milestone(0.99) < 0.0, "next milestone")
	var snare := P.make_move("Snap", &"tether", [&"pull", &"bind"])
	_check(P.refined_move(snare, 0.6) == snare, "below skilled the move is as written")
	var skilled := P.refined_move(snare, 0.8)
	var reel := P.param_value(snare, P.KIND_CARRIER, &"reel")
	_check(P.param_value(skilled, P.KIND_CARRIER, &"reel") > reel + 0.1, "skilled: the refinement tunable reaches past what was written")
	_check(P.param_value(P.refined_move(snare, 0.97), P.KIND_CARRIER, &"reel") > P.param_value(skilled, P.KIND_CARRIER, &"reel"),
		"mastered reaches further still")
	_check(P.milestone_line(snare, 2) == "reels faster now", "the milestone line names the refinement")
	var pots := P.move_potencies(HatsuDesign.composed("T", [snare]), snare, NenType.Type.CONJURER, 1.0)
	var plain := P.move_potencies(HatsuDesign.composed("T", [snare]), snare, NenType.Type.CONJURER)
	_check(float(pots[&"bind"]) > float(plain[&"bind"]) and pots.has(&"mastery"), "move_potencies carries mastery")


func _test_mastery_training() -> void:
	var progress := NenProgress.apprentice()
	progress.awaken(NenProgress.Awakening.SLOW)
	var move := P.make_move("Shot", &"shot", [&"impact"])
	_check(is_equal_approx(progress.move_mastery(move), NenProgress.MASTERY_START), "story mode: a new move starts clumsy")
	_check(progress.train_move(move, 0.1, 30.0) == 0.0, "use that does not matter (thrown at air) teaches nothing")
	var milestones := []
	progress.move_milestone.connect(func(_k: String, m: int) -> void: milestones.append(m))
	var gained := progress.train_move(move, 0.9, 60.0)
	_check(gained > 0.0, "use under strain teaches")
	_check(not milestones.is_empty(), "crossing a milestone is announced")
	var low := NenProgress.apprentice()
	low.awaken(NenProgress.Awakening.SLOW)
	_check(low.train_move(move, 0.5, 10.0) < low.train_move(P.make_move("Shot", &"shot", [&"heal"]), 0.95, 10.0),
		"harder use teaches faster")
	var renamed := move.duplicate(true)
	renamed["name"] = "Another name"
	_check(is_equal_approx(progress.move_mastery(renamed), progress.move_mastery(move)), "mastery belongs to what the move is, not its name")
	var data := progress.to_dict()
	_check(is_equal_approx(NenProgress.from_dict(data).move_mastery(move), progress.move_mastery(move)), "mastery is saved")
	var sandbox := NenProgress.new()
	_check(is_equal_approx(sandbox.move_mastery(move), P.MASTERY_BASE), "free training: moves start as written")
	sandbox.train_move(move, 0.9, 120.0)
	_check(sandbox.move_mastery(move) > P.MASTERY_BASE, "free training: use can still refine a move past that")


func _test_mastery_carry() -> void:
	var progress := NenProgress.apprentice()
	progress.awaken(NenProgress.Awakening.SLOW)
	var a := P.make_move("A", &"tether", [&"pull", &"bind"])
	var b := P.make_move("B", &"shot", [&"impact"])
	progress.set_move_mastery(a, 0.8)
	progress.set_move_mastery(b, 0.6)
	var same_effects := P.make_move("A2", &"tether", [&"pull", &"bind"], &"elastic")
	var same_carrier := P.make_move("A3", &"tether", [&"slow"])
	progress.carry_mastery([a, b], [same_effects, same_carrier])
	var learned := 0.8 - NenProgress.MASTERY_START
	_check(is_equal_approx(progress.move_mastery(same_effects), NenProgress.MASTERY_START + learned * NenProgress.MASTERY_CARRY.same_effects),
		"rewritten with another property: most of it is kept")
	_check(progress.move_mastery(same_carrier) < progress.move_mastery(same_effects) and progress.move_mastery(same_carrier) > NenProgress.MASTERY_START,
		"the same carrier keeps less")
	_check(is_equal_approx(progress.move_mastery(b), NenProgress.MASTERY_START), "a move dropped from the design is forgotten")


# --- Diminishing returns ----------------------------------------------------------------

func _test_dr_steps() -> void:
	var body := _body()
	var fx := NenEffects.of(body)
	fx.apply(&"stun", 1.0, 1.0, null)
	_check(is_equal_approx(fx.time_left(&"stun"), 1.0), "the first hold lasts in full")
	fx.clear(&"stun")
	fx.apply(&"bind", 1.0, 1.0, null)
	_check(is_equal_approx(fx.time_left(&"bind"), NenEffects.DR_STEPS[1]), "a second hold soon after lasts less (bind and stun share a track)")
	fx.clear(&"bind")
	for i in roundi(NenEffects.DR_RESET[&"hold"] / DT) + 2:
		fx.step(DT)
	fx.apply(&"stun", 1.0, 1.0, null)
	_check(is_equal_approx(fx.time_left(&"stun"), 1.0), "a track left clear for DR_RESET is forgotten")
	fx.clear(&"stun")
	fx.apply(&"slow", 1.0, 1.0, null)
	_check(is_equal_approx(fx.time_left(&"slow"), 1.0), "slows are not holds")
	NenEffects.mirroring = true
	fx.apply(&"bind", 1.0, 1.0, null)
	fx.clear(&"bind")
	fx.apply(&"bind", 1.0, 1.0, null)
	_check(is_equal_approx(fx.time_left(&"bind"), 1.0), "a multiplayer mirror takes the entry as it comes")
	NenEffects.mirroring = false
	body.free()


func _test_dr_cap() -> void:
	var body := _body()
	var fx := NenEffects.of(body)
	var broke := []
	fx.broke_free.connect(func(g: StringName) -> void: broke.append(g))
	var held := 0.0
	var longest := 0.0
	var stretch := 0.0
	var t := 0.0
	while t < 40.0:
		fx.apply(&"bind", 1.0, 3.0, null) # A chain topping its bind up every frame.
		fx.step(DT)
		if not fx.can_act():
			held += DT
			stretch += DT
			longest = maxf(longest, stretch)
		else:
			stretch = 0.0
		t += DT
	_check(not broke.is_empty() and broke[0] == &"hold", "a hold kept up bursts free")
	_check(longest <= NenEffects.HOLD_CAP[&"hold"] + 0.05, "never held longer than HOLD_CAP at a stretch (%.1f s)" % longest)
	_check(held / t < 0.4, "a chain-lock holds the body under 40%% of the time (%d%%)" % roundi(held / t * 100.0))
	fx.clear_all()
	fx._break_free(&"hold")
	_check(fx.resists(&"bind") and fx.resists(&"stun") and not fx.resists(&"slow"), "just burst free: holds slide off for a moment")
	body.free()


# --- Random designs ----------------------------------------------------------------------

func _test_random_designs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var invalid := 0
	var seen := {}
	for n in 240:
		var type := n % NenType.COUNT
		var d := HatsuPresets.random_design(type, rng)
		if not d.validate(type).is_empty():
			invalid += 1
		for move in d.moves:
			seen[P.carrier_of(move)] = true
			seen[P.trigger_of(move)] = true
	_check(invalid == 0, "every random design can be sealed by its type (%d invalid)" % invalid)
	# Balance pass: drafts with a Brand nothing reads, or with no way to
	# finish a fight, are thrown away (HatsuPresets._idle_mark, _can_finish).
	var idle := 0
	var toothless := 0
	rng.seed = 4242
	for n in 240:
		var d := HatsuPresets.random_design(n % NenType.COUNT, rng)
		idle += 1 if HatsuPresets._idle_mark(d.moves) else 0
		toothless += 0 if HatsuPresets._can_finish(d.moves) else 1
	_check(idle == 0, "no random design brands a body that nothing reads (%d)" % idle)
	_check(toothless == 0, "every random design can finish a fight (%d without)" % toothless)
	_check(seen.has(&"relay") and seen.has(&"echo"), "the generator uses the round-3 parts")


# --- New parts ----------------------------------------------------------------------------

func _test_new_parts_catalog() -> void:
	_check(P.has_part(P.KIND_CARRIER, &"relay") and ResourceLoader.exists(P.carrier_script_path(&"relay")), "the Relay Burst has a script")
	_check(P.has_part(P.KIND_EFFECT, &"pact") and P.has_part(P.KIND_PROPERTY, &"barbed") and P.has_part(P.KIND_TRIGGER, &"echo"),
		"Covenant, Barbed and Echo are in the catalog")
	var relay := P.make_move("Kindle", &"relay", [&"impact"])
	_check(not P.design_problems([relay]).is_empty(), "a relay with nothing marking is refused")
	_check(P.design_problems([relay, P.make_move("Wick", &"shot", [&"mark"])]).is_empty(), "with a marking move it is fine")
	_check(not P.move_problems(P.make_move("X", &"body", [&"heal"], &"barbed")).is_empty(), "barbs on your own body are refused")
	var echo := P.make_move("Clap", &"shot", [&"impact"], &"plain", &"echo")
	_check(P.describe(echo).contains("echo"), "describe() tells of the echo: %s" % P.describe(echo))
	_check(P.describe(P.make_move("Writ", &"shot", [&"pact"])).contains("covenant"), "describe() tells of the covenant")
	_check(P.echo_fidelity(echo) > 0.3 and P.echo_fidelity(echo) < 0.75 and P.echo_lag(echo) >= P.ECHO_LAG.x, "echo numbers")
	for id in [&"lamplighter", &"second_thunder", &"oathkeeper", &"hook_and_thorn"]:
		var entry := HatsuPresets.entry(id)
		_check(not entry.is_empty() and HatsuPresets.design(id).validate(entry.type).is_empty(), "preset %s is valid" % id)


func _test_covenant() -> void:
	var caster := _body(Vector3.ZERO)
	var target := _body(Vector3(2, 0, 0))
	var c := HatsuContact.new()
	c.target = target
	c.caster = caster
	c.point = target.global_position
	c.direction = Vector3.RIGHT
	c.move = P.make_move("Writ", &"shot", [&"pact"])
	HatsuEffects.apply(c, {&"pact": 1.0})
	var tfx := NenEffects.find(target)
	_check(tfx.has(&"pact") and tfx.pact_source() == caster, "the covenant binds the body to the caster")
	var before := target.health
	var strike := Strike.new()
	strike.attacker = caster
	strike.base_damage = 5.0
	strike.attacker_density = 1.0
	target.take_strike(strike) # Struck by the caster: no breach.
	_check(tfx.has(&"pact"), "being struck by the protected one breaks nothing")
	var blow := Strike.new()
	blow.attacker = target
	blow.base_damage = 5.0
	blow.attacker_density = 1.0
	var broken := []
	NenEffects.find(caster).pact_broken.connect(func(b: Node3D) -> void: broken.append(b))
	var hp := target.health
	caster.take_strike(blow)
	_check(broken.size() == 1 and broken[0] == target, "striking the protected one breaks the covenant")
	_check(not tfx.has(&"pact") and tfx.has(&"stun") and target.health < hp, "the breaker pays: hurt and held still")
	_check(before > target.health, "the toll is real damage")
	caster.free()
	target.free()


func _test_barbed() -> void:
	var caster := _body(Vector3.ZERO)
	var target := _body(Vector3(1, 0, 0))
	var c := HatsuContact.new()
	c.target = target
	c.caster = caster
	c.point = target.global_position
	c.direction = Vector3.RIGHT
	c.strength = 1.0
	c.move = P.make_move("Thorn", &"tether", [&"bind"], &"barbed")
	HatsuEffects.apply(c, {&"bind": 1.0})
	HatsuProperty.apply_contact(c, 1.0)
	var fx := NenEffects.find(target)
	var plain := HatsuEffects.duration_of(&"bind", c.move)
	_check(fx.time_left(&"bind") > plain * 1.1, "a barbed hold lasts longer")
	_check(fx.has(&"barb"), "the hooks stay in")
	var hp := target.health
	for i in 60:
		fx.step(DT)
	_check(target.health < hp, "and sting on")
	caster.free()
	target.free()


func _test_relay_carrier() -> void:
	var script := load(P.carrier_script_path(&"relay")) as Script
	_check(script != null and script.can_instantiate(), "the relay script compiles")
	var params: Array = script.part_params()
	var ids := params.map(func(p: Dictionary) -> StringName: return p.id)
	_check(&"range" in ids and &"radius" in ids, "its tunables include range and radius (refined: %s)" % P.REFINEMENTS[&"relay"][0])


# --- Balance pass (duel sim, after the damage rework) --------------------------------------

func _contact_of(target: Node3D, caster: Node3D, carrier: StringName, effects: Array, params := {}) -> HatsuContact:
	var c := HatsuContact.new()
	c.target = target
	c.caster = caster
	c.point = target.global_position + Vector3.UP
	c.direction = (target.global_position - caster.global_position).normalized()
	c.move = P.make_move("Test", carrier, effects, &"plain", &"press", params)
	return c


func _test_balance_pass() -> void:
	var user := _body()
	var other := _body(Vector3(6, 0, 0))
	# Mending on one's own blows mends the user, not the body struck.
	user.health = 40.0
	other.health = 60.0
	HatsuEffects.apply(_contact_of(other, user, &"strike", [&"impact", &"heal"]), {})
	_check(user.health > 40.0, "Mending on laden blows knits the striker (%.0f)" % user.health)
	_check(other.health < 60.0, "and the body struck is only hurt (%.0f)" % other.health)
	# Repulsion bruises.
	var before := other.health
	HatsuEffects.apply(_contact_of(other, user, &"shot", [&"knockback"]), {})
	_check(other.health < before, "a Repulsion hurts the body it throws (%.1f)" % (before - other.health))
	# A Command walks its catch to its caster.
	HatsuEffects.apply(_contact_of(other, user, &"shot", [&"compel"], {&"compel": {&"grip": 1.0}}), {})
	_check(NenEffects.of(other).compel_direction().x < -0.9, "a Command walks the body toward its caster")
	user.free()
	other.free()
	# A hold joining one already on is cut at that window's step.
	var a := _body()
	var fx := NenEffects.of(a)
	fx.apply(&"bind", 1.0, 0.5, null)
	for i in roundi(0.6 / DT):
		fx.step(DT)
	fx.apply(&"stun", 1.0, 0.3, null) # Opens the second window (DR_STEPS[1]).
	fx.apply(&"compel", 1.0, 2.0, null)
	var kept := fx.time_left(&"compel")
	_check(absf(kept - 2.0 * NenEffects.DR_STEPS[1]) < 0.05, "a Command riding in on a fresh Jolt is cut like it (%.2f s)" % kept)
	a.free()
	# A breath free gives back only as much hold as it lasted.
	var b := _body()
	var bfx := NenEffects.of(b)
	bfx.apply(&"bind", 1.0, 2.0, null)
	for i in roundi(2.5 / DT):
		bfx.step(DT)
	_check(bfx.held_for(&"hold") > 1.2 and bfx.held_for(&"hold") < 1.8, "half a second free wins back half a second of hold (%.2f)" % bfx.held_for(&"hold"))
	b.free()
	# A chain re-thrown every three seconds, topping its hold up while it holds.
	var c := _body()
	var cfx := NenEffects.of(c)
	var held := 0.0
	var t := 0.0
	while t < 40.0:
		if fmod(t, 3.0) < 2.6:
			cfx.apply(&"bind", 1.0, 0.3, null)
		cfx.step(DT)
		held += DT if not cfx.can_act() else 0.0
		t += DT
	_check(held / t < 0.45, "a chain thrown again and again holds under 45%% of the time (%d%%)" % roundi(held / t * 100.0))
	c.free()
	# The Exchange's daze, and the charge's gain.
	var swap := P.make_move("X", &"shot", [&"swap"], &"plain", &"press", {&"swap": {&"daze": 1.0}})
	_check(absf(HatsuEffects.duration_of(&"swap", swap) - 1.0) < 0.01, "an Exchange can leave the other reeling a full second")
	_check(P.potency_of(null, P.KIND_TRIGGER, &"charge", NenType.Type.ENHANCER) > 1.0, "a full gather bites deeper than a press")
