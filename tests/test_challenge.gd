extends SceneTree
## The challenge board and the MASTER tier: tier ordering with MASTER on top
## (and Novice/Steady/Adept exactly as they were), MASTER's habits quicker
## than an adept's but never frame-perfect, its weaknesses present, the
## records saving and loading, the lesson picker choosing the right lessons
## from made-up bout numbers, free-training-only gating, the KNOWN modifier
## seeding a full read, the roster's fixed wanderers, Oboro's rematch levels.
## Then a balance check on a real partner body: scripted players box MASTER
## Tsumugi (a naive one and a good one) and the outcomes are reported.
## Run headless:
##   godot --headless --path . --script res://tests/test_challenge.gd

const LV := OpponentTier.Level

var _failures := 0
var _checks := 0


func _initialize() -> void:
	await process_frame
	root.get_node("Settings").autotest = true # never touch the player's files
	_test_tiers()
	_test_master_quicker()
	_test_master_weaknesses()
	_test_lower_tiers_unchanged()
	_test_records()
	_test_lessons()
	_test_praise()
	_test_gating()
	_test_known_seed()
	_test_roster()
	_test_oboro_rematch()
	await _test_balance()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


# --- The tier ----------------------------------------------------------------------------

func _test_tiers() -> void:
	_check(OpponentTier.NAMES.size() == 4 and OpponentTier.NAMES[LV.MASTER] == "Master", "four levels, Master on top")
	var p := [OpponentTier.profile(LV.NOVICE), OpponentTier.profile(LV.STEADY), OpponentTier.profile(LV.ADEPT),
		OpponentTier.profile(LV.MASTER)]
	var ordered := true
	for i in 3:
		ordered = ordered and p[i].max_health < p[i + 1].max_health and p[i].stats.reserve_max < p[i + 1].stats.reserve_max \
			and p[i].stats.ryu_flow_rate < p[i + 1].stats.ryu_flow_rate and p[i].think > p[i + 1].think
	_check(ordered, "health, reserve, Ryu flow and decisions grow tier by tier (hp %.0f/%.0f/%.0f/%.0f)" % [p[0].max_health,
		p[1].max_health, p[2].max_health, p[3].max_health])
	var m: OpponentTier.Profile = p[3]
	var a: OpponentTier.Profile = p[2]
	_check(m.level == LV.MASTER and m.uses_in and m.uses_ko, "a master hides with In and throws a real Ko")
	var prog := OpponentTier.progress_for(LV.MASTER)
	var high := true
	for t: int in [NenProgress.Technique.TEN, NenProgress.Technique.REN, NenProgress.Technique.GYO, NenProgress.Technique.RYU,
			NenProgress.Technique.KEN, NenProgress.Technique.KO, NenProgress.Technique.IN]:
		high = high and prog.skill(t) >= 0.85
	_check(high and prog.level(NenProgress.Quality.CONTROL) > 0.9, "every technique at high proficiency, control near the top (%.2f)" % prog.level(NenProgress.Quality.CONTROL))
	_check(m.stats.reserve_max < a.stats.reserve_max * 1.35 and m.max_health < a.max_health * 1.2,
		"a notch above an adept, not a different game (reserve %.0f vs %.0f)" % [m.stats.reserve_max, a.stats.reserve_max])


func _test_master_quicker() -> void:
	var a := OpponentTier.profile(LV.ADEPT)
	var m := OpponentTier.profile(LV.MASTER)
	var m_lo := m.reaction * m.reaction_jitter.x
	var m_hi := m.reaction * m.reaction_jitter.y
	var a_hi := a.reaction * a.reaction_jitter.y
	_check(m_lo >= 0.18 and m_hi <= 0.22, "master reactions 0.18..0.22 s, never frame-perfect (%.3f..%.3f)" % [m_lo, m_hi])
	_check(m_hi < a_hi, "its slowest reaction beats an adept's slowest (%.3f vs %.3f)" % [m_hi, a_hi])
	_check(m.think < a.think and m.tell_scale < a.tell_scale and m.tell_scale >= 0.8,
		"decides faster, tells shorter but readable (think %.2f vs %.2f, tell %.2f vs %.2f)" % [m.think, a.think, m.tell_scale, a.tell_scale])
	_check(m.guard_chance > a.guard_chance and m.punish_chance >= 1.0 and m.parry_chance >= a.parry_chance,
		"guards more, punishes every whiff it can reach, parries at least as often")
	_check(m.anticipate > 0.5 and m.rhythm_parry > 0.0 and m.turtle_read < a.turtle_read and m.turtle_grab > m.turtle_read,
		"times parries into a rhythm, reads a held guard sooner (%.1f s), grabs it later (%.1f s)" % [m.turtle_read, m.turtle_grab])
	_check(m.ko_open_only and m.ken_strings > 0.3 and m.bias_read > 0.0 and m.cloak_chance > a.cloak_chance and m.adapts > a.adapts,
		"Ko only into openings, Ken through strings, answers your split, hides more casts, adapts harder")


func _test_master_weaknesses() -> void:
	var a := OpponentTier.profile(LV.ADEPT)
	var m := OpponentTier.profile(LV.MASTER)
	_check(m.heavy_recover > a.heavy_recover + 0.25 and m.whiff_recover > 0.0,
		"its own heavy leaves it open (%.2f s, +%.2f on a miss; adept %.2f)" % [m.heavy_recover, m.whiff_recover, a.heavy_recover])
	_check(m.reflex_cost > 0.0 and m.winded_at > 0.15, "every defence costs aura and a low reserve winds it (below %d%%)" % roundi(m.winded_at * 100))
	_check(m.bites > 0.5 and m.bite_reel > 0.2, "it believes the tells it reads: a feint it bites on leaves it reeling %.2f s" % m.bite_reel)
	var brain := OpponentBrain.new(m, 3)
	var nb := OpponentNotebook.new()
	brain.notebook = nb
	var bit := 0
	for i in 200:
		bit += 1 if brain.bites_on_feint() else 0
	for i in 6:
		nb.feint_seen(false)
	var bit_after := 0
	for i in 200:
		bit_after += 1 if brain.bites_on_feint() else 0
	_check(bit > 120 and bit_after < bit and bit_after > 50, "it learns feints a little, never all the way (%d then %d of 200)" % [bit, bit_after])


func _test_lower_tiers_unchanged() -> void:
	var ok := true
	for lv in [LV.NOVICE, LV.STEADY, LV.ADEPT]:
		var p := OpponentTier.profile(lv)
		ok = ok and p.heavy_recover == 0.25 and p.whiff_recover == 0.0 and p.anticipate == 0.0 and p.rhythm_parry == 0.0 \
			and p.bites == 0.0 and p.turtle_read == 1.1 and p.turtle_grab == 0.0 and not p.ko_open_only and p.reflex_cost == 0.0 \
			and p.winded_at == 0.0 and p.bias_read == 0.0 and p.ken_strings == 0.0 and p.reaction_jitter == Vector2(0.85, 1.2)
	_check(ok, "Novice, Steady and Adept carry none of the master habits")
	var a := OpponentTier.profile(LV.ADEPT)
	_check(is_equal_approx(a.punish_chance, 0.8) and is_equal_approx(a.probe_time, 7.0) and is_equal_approx(a.cloak_chance, 0.55)
		and a.juggle_hits == 3 and is_equal_approx(a.adapts, 1.0), "the adept's numbers are as they were")


# --- Records -----------------------------------------------------------------------------

func _test_records() -> void:
	var path := OS.get_cache_dir().path_join("nen_world_test_challenges_%d.cfg" % Time.get_ticks_usec())
	var r := ChallengeRecords.new()
	r.persist = true
	r.path = path
	_check(ChallengeRecords.summary(r.entry("tsumugi", LV.MASTER)) == "not fought yet", "a blank record reads 'not fought yet'")
	r.record("tsumugi", LV.MASTER, false, 80.0, 14)
	r.record("tsumugi", LV.MASTER, true, 150.0, 9)
	r.record("tsumugi", LV.MASTER, true, 110.0, 12)
	r.record("oboro", LV.ADEPT, true, 200.0, 3)
	var e := r.entry("tsumugi", LV.MASTER)
	_check(int(e.wins) == 2 and int(e.losses) == 1 and is_equal_approx(float(e.best_time), 110.0) and int(e.fewest_hits) == 9,
		"wins, losses, fastest win and fewest hits kept apart (%s)" % ChallengeRecords.summary(e))
	_check(String(e.last) == "won", "the last result is kept")
	var back := ChallengeRecords.new()
	back.path = path
	back.load_file()
	var b := back.entry("tsumugi", LV.MASTER)
	_check(int(b.wins) == 2 and int(b.fewest_hits) == 9 and back.fought("oboro", LV.ADEPT) and not back.fought("oboro", LV.MASTER),
		"records save and load per opponent and level")
	var off := ChallengeRecords.new()
	off.path = path + ".never"
	off.record("tsumugi", LV.NOVICE, true, 30.0, 1)
	_check(not FileAccess.file_exists(off.path), "a record that doesn't persist writes nothing")
	DirAccess.remove_absolute(path)


# --- Lessons -----------------------------------------------------------------------------

func _stats(level := LV.MASTER, won := false) -> ChallengeStats:
	var s := ChallengeStats.new()
	s.opponent = "tsumugi"
	s.opponent_name = "Tsumugi"
	s.level = level
	s.outcome = "yielded" if won else "stopped"
	s.seconds = 90.0
	# A bout where the obvious master weaknesses were used, so they don't crowd in.
	s.punished_them = 2
	s.feints = 3
	s.feints_bit = 1
	s.winded_them = 1
	s.parries_you = 1
	return s


func _ids(list: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for c in list:
		out.append(String(c.id))
	return out


func _test_lessons() -> void:
	var s := _stats()
	s.hit_while_charging = 6
	s.guard_breaks_you = 1
	var picked := _ids(ChallengeLessons.pick(s))
	_check(picked.size() >= 2 and picked.size() <= 3, "two or three lessons (%s)" % ", ".join(picked))
	_check(picked[0] == "ko_charging", "six hits taken gathering Ko is the first lesson (%s)" % picked[0])
	var text := String(ChallengeLessons.pick(s)[0].text)
	_check(text.contains("6 times") and text.contains("feint"), "it says how often and what to do (\"%s\")" % text)
	s = _stats()
	s.guard_breaks_you = 2
	s.whiffs_punished = 4
	s.whiffs_you = 5
	picked = _ids(ChallengeLessons.pick(s))
	_check(picked[0] == "whiff_punished" and "guard_broken" in picked, "four punished whiffs outweigh two broken guards (%s)" % ", ".join(picked))
	s = _stats()
	s.hidden_casts = 3
	s.hidden_missed = 3
	s.gyo_time = 0.0
	picked = _ids(ChallengeLessons.pick(s))
	_check("no_gyo" in picked and String(ChallengeLessons.pick(s)[0].text).contains("3 casts"), "never used Gyo against three hidden casts")
	s.gyo_time = 6.0
	picked = _ids(ChallengeLessons.pick(s))
	_check("gyo_late" in picked and not ("no_gyo" in picked), "with Gyo used, the lesson is timing, not looking")
	s = _stats()
	s.offence_pressed = 7.0
	s.hit_leaning = 4
	picked = _ids(ChallengeLessons.pick(s))
	_check("lean_offence" in picked, "an offence lean under pressure is named (%s)" % ", ".join(picked))
	s = _stats()
	s.parries_them = 4
	s.rhythm = 0.8
	picked = _ids(ChallengeLessons.pick(s))
	_check(picked[0] == "rhythm", "parried on a beat: break the rhythm (%s)" % ", ".join(picked))
	# A master's weaknesses come up when they went unused.
	var raw := ChallengeStats.new()
	raw.level = LV.MASTER
	raw.outcome = "stopped"
	raw.seconds = 70.0
	picked = _ids(ChallengeLessons.pick(raw))
	_check("master_recovery" in picked and "master_feint" in picked, "an unused master weakness is taught (%s)" % ", ".join(picked))
	raw.level = LV.ADEPT
	_check(not ("master_recovery" in _ids(ChallengeLessons.candidates(raw))), "below Master those lessons don't come up")
	# A clean win still gives two lessons.
	var clean := _stats(LV.STEADY, true)
	picked = _ids(ChallengeLessons.pick(clean))
	_check(picked.size() == 2 and "next_level" in picked, "a clean win: what next (%s)" % ", ".join(picked))
	var empty_text := true
	for c in ChallengeLessons.candidates(raw) + ChallengeLessons.pick(clean):
		empty_text = empty_text and not String(c.text).is_empty() and not String(c.title).is_empty()
	_check(empty_text, "every lesson has a title and words")


func _test_praise() -> void:
	var s := ChallengeStats.new()
	s.parries_you = 4
	_check(ChallengeLessons.praise(s).contains("parried 4"), "four parries are praised")
	s = ChallengeStats.new()
	s.ko_landed = 1
	s.parries_you = 4
	_check(ChallengeLessons.praise(s).contains("Ko landed"), "a landed Ko outranks parries")
	s = ChallengeStats.new()
	_check(not ChallengeLessons.praise(s).is_empty(), "there is always one thing done well")
	var lines := _stats().lines()
	_check(lines.size() >= 5 and String(lines[0][0]) == "Clean hits", "the numbers block reads hits first (%d lines)" % lines.size())


# --- Gating, modifiers, roster -------------------------------------------------------------

func _test_gating() -> void:
	var board: GDScript = load("res://scripts/opponent/challenge/challenge_board.gd")
	_check(board.allowed(true, false, false), "free training, offline, no story: the board is there")
	_check(not board.allowed(false, false, false), "not in the apprenticeship")
	_check(not board.allowed(true, true, false), "not online")
	_check(not board.allowed(true, false, true), "not while the story runs")
	var tsumugi: GDScript = load("res://scripts/opponent/sparring_partner.gd")
	var src := tsumugi.source_code
	_check(src.contains("var max_level := OpponentTier.Level.ADEPT") and src.contains("clampi(new_level, 0, maxi(max_level, 0))"),
		"Tsumugi's set_level stays capped at Adept unless the board lifts it")


func _test_known_seed() -> void:
	var bout: GDScript = load("res://scripts/opponent/challenge/challenge_bout.gd")
	var design := OpponentHatsu.design_for(LV.ADEPT)
	var rec := HatsuKnowledge.new("you", "tsumugi")
	_check(rec.read(design.moves[0]) == 0.0, "a fresh record knows nothing")
	bout.seed_known(rec, design)
	var full := true
	for move: Dictionary in design.moves:
		full = full and rec.read(move) >= 0.99
	_check(full, "'known to you' seeds every move fully (%.2f)" % rec.read(design.moves[0]))


func _test_roster() -> void:
	var roster: GDScript = load("res://scripts/opponent/challenge/challenge_roster.gd")
	var list: Array = roster.entries()
	var kinds := {}
	var tempers := {}
	var types := {}
	var strong := true
	for e: Dictionary in list:
		kinds[int(e.kind)] = true
		if int(e.kind) == 1:
			var id := WandererIdentity.generate(int(e.seed))
			tempers[id.temper] = true
			types[id.nen_type] = true
			strong = strong and id.fights and id.level == LV.ADEPT and id.design != null and id.design.moves.size() >= 2
	_check(kinds.size() == 3 and list.size() >= 6, "Tsumugi, wanderers and Oboro on the board (%d)" % list.size())
	_check(strong, "every board wanderer fights, is an adept by training and has two moves or more")
	_check(tempers.size() >= 4 and types.size() >= 4, "different tempers and types (%d tempers, %d types)" % [tempers.size(), types.size()])
	var ids := {}
	for e: Dictionary in list:
		ids[String(e.id)] = true
	_check(ids.size() == list.size(), "every opponent has its own record id")


func _test_oboro_rematch() -> void:
	var novice := MentorProfile.rematch(MentorProfile.Phase.TEST, LV.NOVICE)
	var adept := MentorProfile.rematch(MentorProfile.Phase.TEST, LV.ADEPT)
	var master := MentorProfile.rematch(MentorProfile.Phase.VEIL, LV.MASTER)
	var graduation := MentorProfile.profile(MentorProfile.Phase.TEST)
	_check(is_equal_approx(adept.reaction, graduation.reaction) and is_equal_approx(adept.parry_chance, graduation.parry_chance),
		"Oboro's Adept rematch is the graduation bout's Oboro")
	_check(novice.reaction > adept.reaction and novice.tell_scale > adept.tell_scale and novice.parry_chance < adept.parry_chance,
		"at Novice he holds back")
	_check(master.anticipate > 0.0 and master.heavy_recover > 0.5 and master.level == LV.MASTER, "at Master he fights with a master's habits, weaknesses included")
	var last := MentorProfile.rematch(MentorProfile.Phase.LAST, LV.MASTER)
	_check(last.parry_chance == 0.0 and last.anticipate == 0.0 and last.grab_chance == 0.0, "the last exchange stays Ko against Ko")


# --- Balance: scripted players against a real MASTER body ------------------------------------

## A stand-in for the player that the partner can see and hit: guards,
## strikes (StrikeMove timings), whiffs, parries by GuardState.
class SimCombat:
	extends Node
	signal strike_started(move: StrikeMove)
	signal struck(target: Object, result: DamageModel.Result)
	signal guard_broken()
	signal hurt(result: DamageModel.Result)
	var body: CharacterBody3D
	var guarding := false
	var striking := false
	var health := 100.0
	var max_health := 100.0
	var guard := GuardState.new()
	var now := 0.0
	var stagger := 0.0
	var parried := 0
	var broke := 0

	func receive_strike(strike: Strike) -> DamageModel.Result:
		var outcome := GuardState.Outcome.HIT
		if guarding:
			outcome = guard.resolve(strike.guard_wear, now, 2.2, strike.unblockable) as GuardState.Outcome
		var result: DamageModel.Result
		if outcome == GuardState.Outcome.PARRY:
			result = DamageModel.Result.new()
			result.blocked = true
			result.outcome = outcome
			parried += 1
			return result
		var blocked := outcome == GuardState.Outcome.BLOCK
		result = DamageModel.resolve(strike.base_damage * 2.2, strike.attacker_density, 1.6, strike.strength, blocked)
		result.outcome = outcome
		if outcome == GuardState.Outcome.BREAK:
			broke += 1
			guarding = false
			guard_broken.emit()
		health = maxf(0.0, health - result.damage)
		if not blocked:
			stagger = maxf(stagger, 0.25)
		hurt.emit(result)
		return result

	func on_parried(_by: Node3D) -> void:
		stagger = 0.6
		striking = false


class SimBody:
	extends CharacterBody3D
	var combat: SimCombat


## One scripted bout: `good` plays the whole system it can without Nen
## (parries the fixed tell, punishes the heavy's recovery, feints, varies its
## beat, never turtles); naive mashes on a beat, swings heavies from out of
## reach and holds its guard. Returns [player won, seconds, partner health
## share, player health share, partner notebook].
func _bout(world: Node3D, good: bool, level: int, seed_: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var p: Node3D = (load("res://scripts/opponent/sparring_partner.gd") as GDScript).new()
	p.set(&"max_level", LV.MASTER)
	p.set(&"level", level)
	p.set(&"home", Vector3(1.6, 0, 0))
	p.set(&"home_yaw", -PI * 0.5)
	world.add_child(p)
	p.call(&"place", Vector3(1.6, 0, 0), -PI * 0.5)
	(p.get(&"brain") as OpponentBrain).rng.seed = seed_ * 31 + 7
	(p.get(&"_rng") as RandomNumberGenerator).seed = seed_ * 17 + 3
	var body := SimBody.new()
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.3
	cyl.height = 1.8
	shape.shape = cyl
	shape.position = Vector3.UP * 0.9
	body.add_child(shape)
	var combat := SimCombat.new()
	combat.body = body
	body.combat = combat
	body.add_child(combat)
	world.add_child(body)
	body.global_position = Vector3(-1.2, 0, 0)
	var profile: OpponentTier.Profile = p.get(&"profile")
	profile.hatsu_gap = 999.0 # Fists only: the stand-in has no Nen to meet a Hatsu with.
	p.call(&"start_bout", body)
	var outcome := [""]
	p.connect(&"bout_ended", func(o: String) -> void: outcome[0] = o)
	var act: Dictionary = (load("res://scripts/opponent/sparring_partner.gd") as GDScript).get_script_constant_map()["Act"]
	var t := 0.0
	var dt := 1.0 / 60.0
	var cooldown := 0.6
	var move: StrikeMove
	var move_t := 0.0
	var landed := false
	var feint := false
	var guard_t := 0.0
	var count := 0
	var next_parry := -1.0
	var last_act := -1
	while outcome[0] == "" and t < 150.0:
		await physics_frame
		t += dt
		combat.now = t
		combat.guard.step(dt, t)
		combat.stagger = maxf(0.0, combat.stagger - dt)
		var to: Vector3 = p.global_position - body.global_position
		to.y = 0.0
		var dist := to.length()
		var dir := to / maxf(dist, 0.01)
		var pact := int(p.get(&"act"))
		# Footwork: close to striking range (the naive one charges in and out).
		var want := 1.15 if good else (1.0 if count % 6 < 4 else 2.3)
		var speed := clampf((dist - want) * 3.0, -2.5, 3.0) if combat.stagger <= 0.0 else 0.0
		body.velocity = Vector3(dir.x * speed, -0.5, dir.z * speed)
		body.move_and_slide()
		if combat.stagger > 0.0:
			combat.guarding = false
			combat.guard.set_guarding(false, t)
			continue
		# Defence.
		if good:
			# Its tell is always the same: guard raised fresh as the tell ends
			# lands the blow in the parry window (a human's timing: jittered).
			if pact == act.TELL and last_act != act.TELL:
				var tell: float = p.get(&"_tell")
				next_parry = t + tell - 0.03 + rng.randf_range(-0.035, 0.035)
				if rng.randf() < 0.2:
					next_parry += 0.12 # Misread now and then.
			if next_parry > 0.0 and t >= next_parry and move == null:
				combat.guarding = true
				guard_t = 0.0
				next_parry = -1.0
			if combat.guarding:
				guard_t += dt
				if guard_t > 0.35:
					combat.guarding = false
		else:
			# Turtles: guard up whenever she winds up, held a long beat.
			if pact == act.TELL and move == null:
				combat.guarding = true
				guard_t = 0.0
			if combat.guarding:
				guard_t += dt
				if guard_t > 1.6:
					combat.guarding = false
		last_act = pact
		combat.guard.set_guarding(combat.guarding, t)
		# Offence.
		cooldown -= dt
		if move != null:
			move_t += dt
			if feint and move_t > 0.12:
				# Broken off in the windup: the guard it raised is for nothing.
				move = null
				combat.striking = false
				cooldown = 0.08
				continue
			if not landed and move_t >= move.active_start:
				landed = true
				if dist < 1.55:
					var s := Strike.new()
					s.attacker = body
					s.move = move
					s.base_damage = move.damage if move.damage > 0.0 else 6.0
					s.attacker_density = 1.4
					s.strength = 1.0
					s.impulse = 20.0
					s.guard_wear = move.guard_wear
					s.direction = dir
					s.point = p.global_position + Vector3.UP * 1.18 - dir * 0.2
					var r: DamageModel.Result = p.call(&"take_strike", s)
					combat.struck.emit(p, r)
			if move_t >= move.duration + (move.whiff_recover if not landed or dist >= 1.55 else 0.0):
				move = null
				combat.striking = false
			continue
		if cooldown > 0.0 or combat.guarding:
			continue
		var pick: StrikeMove = null
		if good:
			# A long opening (parried, her heavy's recovery) takes the heavy;
			# a short one (a bitten feint) only the jab gets into.
			var long_open: bool = pact == act.PARRIED or bool(p.call(&"heavy_open"))
			if long_open and dist < 1.5:
				pick = StrikeMove.heavy_straight()
			elif pact == act.STAGGER and dist < 1.5:
				pick = StrikeMove.jab()
			elif dist < 1.45 and pact != act.TELL and pact != act.STRIKE:
				if rng.randf() < 0.18:
					pick = StrikeMove.heavy_straight()
					feint = true
				elif rng.randf() < 0.35:
					pick = StrikeMove.jab()
			if pick != null:
				cooldown = rng.randf_range(0.25, 0.9)
		else:
			count += 1
			pick = StrikeMove.heavy_straight() if count % 4 == 0 else StrikeMove.jab()
			cooldown = 0.45
		if pick != null:
			if not feint or pick.id != &"heavy":
				feint = false
			move = pick
			move_t = 0.0
			landed = false
			combat.striking = true
			combat.strike_started.emit(pick)
	var nb: OpponentNotebook = p.get(&"notebook")
	var result := [String(outcome[0]) == "yielded", t, float(p.get(&"health")) / profile.max_health, combat.health / combat.max_health,
		{"parried_her": nb.parried_her, "she_parried": nb.she_parried, "punished": nb.punished, "punished_her": nb.punished_her,
			"whiffs": nb.whiffs, "bitten": nb.bitten, "feints": nb.feints, "winded": nb.winded, "broke": combat.broke, "throws": nb.throws}]
	p.call(&"reset_to", Vector3(1.6, 0, 0), 0.0)
	p.queue_free()
	body.queue_free()
	await physics_frame
	return result


func _test_balance() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0, -0.5, 0)
	world.add_child(floor_body)
	# Eight game seconds per real one: delta stays 1/60 (more ticks, not bigger).
	Engine.physics_ticks_per_second = 480
	Engine.max_physics_steps_per_frame = 32
	Engine.time_scale = 8.0
	var naive_wins := 0
	var good_wins := 0
	var good_health := 0.0
	var naive_health := 0.0
	var runs := 6
	for i in runs:
		var n := await _bout(world, false, LV.MASTER, 100 + i)
		var g := await _bout(world, true, LV.MASTER, 200 + i)
		naive_wins += 1 if n[0] else 0
		good_wins += 1 if g[0] else 0
		naive_health += float(n[3])
		good_health += float(g[3])
		print("  naive vs Master #%d: %s in %.0f s, her health %.0f%%, yours %.0f%%  %s" % [i, "won" if n[0] else "lost", n[1], n[2] * 100.0, n[3] * 100.0, n[4]])
		print("  good  vs Master #%d: %s in %.0f s, her health %.0f%%, yours %.0f%%  %s" % [i, "won" if g[0] else "lost", g[1], g[2] * 100.0, g[3] * 100.0, g[4]])
	var adept := await _bout(world, false, LV.ADEPT, 300)
	print("  naive vs Adept: %s in %.0f s, her health %.0f%%, yours %.0f%%  %s" % ["won" if adept[0] else "lost", adept[1], adept[2] * 100.0, adept[3] * 100.0, adept[4]])
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 8
	# A live sim is noisy (frame timing), so the bars leave a bout's slack.
	_check(naive_wins <= 1, "a naive player (one beat, heavies from out of reach, a held guard) loses to Master (%d/%d won)" % [naive_wins, runs])
	_check(good_wins >= runs - 2, "a good player (parries the fixed tell, punishes the heavy, feints, varies the beat) wins (%d/%d)" % [good_wins, runs])
	world.queue_free()
	await process_frame
