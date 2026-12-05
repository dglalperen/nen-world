extends SceneTree
## Unit tests for the wandering Nen users: WandererIdentity (the same seed is
## the same person; original names; a Hatsu that validates and that a
## wanderer can drive, its roles, its size by tier; their voice), WandererLook
## (a recipe per archetype), WandererGround (open spots and ways in),
## WandererLog (the encounter record), WandererHatsu (roles, names,
## potencies), the brain's CLOSE move, and a wanderer's profile. Run headless:
##   godot --headless --path . --script res://tests/test_wanderers.gd
## Exits with code 1 if any check fails.

const L := OpponentTier.Level
const A := WandererIdentity.Archetype

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_same_seed_same_person()
	_test_names_are_original()
	_test_designs_validate_and_drive()
	_test_moves_by_tier()
	_test_watcher_only_watches()
	_test_voice_covers_the_moments()
	_test_looks_differ_by_archetype()
	_test_ground_spots()
	_test_log_records()
	_test_wanderer_hatsu()
	_test_wanderer_mastery()
	_test_mastery_through_the_hooks()
	_test_brain_close_move()
	_test_brain_unchanged_without_close()
	_test_profile_seasoned()
	_test_temper_cunning()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s  %s%s" % ["ok   " if ok else "FAIL ", label, "" if ok else "  (%s)" % detail])


func _test_same_seed_same_person() -> void:
	var a := WandererIdentity.generate(4242)
	var b := WandererIdentity.generate(4242)
	_check("same seed, same name and place", a.full_name == b.full_name, "%s / %s" % [a.full_name, b.full_name])
	_check("same type, tier, archetype", a.nen_type == b.nen_type and a.level == b.level and a.archetype == b.archetype)
	_check("same Hatsu", a.move_names() == b.move_names() and a.design.ability_name == b.design.ability_name,
		"%s / %s" % [a.move_names(), b.move_names()])
	_check("same look", a.look.hash() == b.look.hash())
	var c := WandererIdentity.generate(4243)
	_check("another seed, someone else", c.full_name != a.full_name or c.nen_type != a.nen_type)
	var forced := WandererIdentity.generate(99, A.HERMIT)
	_check("an archetype can be asked for", forced.archetype == A.HERMIT)


func _test_names_are_original() -> void:
	var bad: Array[String] = []
	var names := {}
	for s in 400:
		var id := WandererIdentity.generate(s * 7919 + 13)
		if not WandererIdentity.allowed_name(id.given):
			bad.append(id.given)
		names[id.given] = true
	_check("no name from the blacklist", bad.is_empty(), str(bad))
	_check("names vary", names.size() > 300, "%d distinct of 400" % names.size())
	_check("the blacklist bites", not WandererIdentity.allowed_name("Hisoka") and not WandererIdentity.allowed_name("Gon"))


func _test_designs_validate_and_drive() -> void:
	var invalid: Array[String] = []
	var undrivable: Array[String] = []
	var bad_roles: Array[String] = []
	var carriers := {}
	for s in 300:
		var id := WandererIdentity.generate(s * 104729 + 1)
		if id.design == null:
			invalid.append("%d: none" % s)
			continue
		var problems := id.design.validate(id.nen_type)
		if not problems.is_empty():
			invalid.append("%d: %s" % [s, problems[0]])
		if id.roles.size() != id.design.moves.size():
			bad_roles.append("%d: %d roles, %d moves" % [s, id.roles.size(), id.design.moves.size()])
		var unique := {}
		for i in id.design.moves.size():
			var move: Dictionary = id.design.moves[i]
			var carrier := HatsuParts.carrier_of(move)
			carriers[carrier] = true
			if not (carrier in WandererIdentity.RANGED_CARRIERS or carrier == WandererIdentity.FIELD_CARRIER):
				undrivable.append("%d: %s" % [s, carrier])
			for e in HatsuParts.effects_of(move):
				if not StringName(e.id) in WandererIdentity.FIGHT_EFFECTS:
					undrivable.append("%d: effect %s" % [s, e.id])
			if i < id.roles.size():
				if WandererIdentity.role_of(move) != id.roles[i]:
					bad_roles.append("%d: role %s for %s" % [s, id.roles[i], carrier])
				unique[id.roles[i]] = true
		if unique.size() != id.roles.size():
			bad_roles.append("%d: roles repeat %s" % [s, id.roles])
		if not id.roles.is_empty() and id.roles[0] != OpponentHatsu.LINE:
			bad_roles.append("%d: leads with %s" % [s, id.roles[0]])
	_check("every design validates for its type", invalid.is_empty(), str(invalid.slice(0, 4)))
	_check("every move is one a wanderer can drive", undrivable.is_empty(), str(undrivable.slice(0, 4)))
	_check("roles match moves, unique, the ranged move first", bad_roles.is_empty(), str(bad_roles.slice(0, 4)))
	var thrown := 0
	for s in 200:
		var id := WandererIdentity.generate(s * 13 + 2)
		if WandererIdentity.thrown(id.design.moves[0]):
			thrown += 1
	_check("some throw a field from range", thrown > 20, "%d of 200" % thrown)
	_check("tethers and fields both appear", carriers.size() == 2, str(carriers.keys()))


func _test_moves_by_tier() -> void:
	var novice_ok := true
	var adept_min := 9
	var adept_max := 0
	for s in 300:
		var id := WandererIdentity.generate(s * 31 + 5)
		var n := id.design.moves.size()
		if id.level == L.NOVICE and n != 1:
			novice_ok = false
		if id.level == L.ADEPT:
			adept_min = mini(adept_min, n)
			adept_max = maxi(adept_max, n)
	_check("a novice has one move", novice_ok)
	_check("the strong ones have two or three", adept_max == 3 and adept_min >= 1, "adept %d..%d" % [adept_min, adept_max])


func _test_watcher_only_watches() -> void:
	var w := WandererIdentity.generate(7, A.WATCHER)
	_check("the watcher doesn't fight", not w.fights)
	_check("the watcher is an old woman", w.pronoun == "she" and float(w.look.hunch) > 0.5)
	_check("she says so", w.greeting()[1].contains("watch"))
	_check("others fight", WandererIdentity.generate(7, A.RIVAL).fights)


func _test_voice_covers_the_moments() -> void:
	var keys := [&"bow_in", &"line_caught", &"line_guarded", &"line_dodged", &"cocoon", &"break_bind", &"compelled",
		&"counter_ko", &"counter_in", &"counter_field", &"counter_ranged", &"counter_guard", &"hit_hard", &"yield",
		&"won", &"tier_up", &"gyo_noticed"]
	var missing: Array[String] = []
	for t in WandererIdentity.Temper.size():
		var id := WandererIdentity.generate(t * 3 + 1)
		id.temper = t
		var lines := id.lines()
		for k: StringName in keys:
			if not lines.has(k) or (lines[k] as Array).is_empty():
				missing.append("%s/%s" % [WandererIdentity.TEMPER_NAMES[t], k])
	_check("every temperament has a line for every moment", missing.is_empty(), str(missing))
	var id := WandererIdentity.generate(55)
	_check("a greeting of two lines", id.greeting().size() == 2 and not id.greeting()[0].is_empty())
	_check("a background", id.background.length() > 20, id.background)
	_check("a Gyo hint for each move", id.gyo_hint(0).begins_with("Aura") and id.gyo_hint(5).begins_with("Aura"))


func _test_looks_differ_by_archetype() -> void:
	var heads := {}
	for a in A.size():
		var id := WandererIdentity.generate(1000 + a, a)
		heads["%s/%s/%s" % [id.look.headwear, id.look.outer, id.look.pack]] = true
	_check("six archetypes, distinct silhouettes", heads.size() >= 5, str(heads.keys()))
	var pilgrim := WandererIdentity.generate(3, A.PILGRIM)
	_check("the pilgrim wears a cone hat and beads", pilgrim.look.headwear == "straw_cone" and pilgrim.look.beads)
	_check("bare arms map to skin", WandererLook.part_for("mixamorig_LeftArm", {"sleeves": "bare", "hands": "bare"}) == 2)
	_check("long sleeves cover the forearm", WandererLook.part_for("mixamorig_LeftForeArm", {"sleeves": "long", "hands": "bare"}) == 0)
	var bounty := WandererIdentity.generate(31, A.BOUNTY)
	var look := WandererLook.appearance(bounty, bounty.look)
	var again := WandererLook.appearance(bounty, bounty.look)
	_check("the creator's look is seeded and fits the archetype", look.equals(again) and look.outfit == 3 and look.footwear == 3,
		"outfit %d footwear %d" % [look.outfit, look.footwear])
	var clean := Appearance.from_dict(look.to_dict())
	_check("the look survives the creator's clamping", clean.equals(look))
	_check("hair stays short under a hat", WandererLook.appearance(pilgrim, pilgrim.look).hair <= 1)


func _test_ground_spots() -> void:
	var entrances := WandererGround.entrances()
	_check("ways in between the towers", entrances.size() >= 6, str(entrances.size()))
	var all_open := true
	for p in entrances:
		all_open = all_open and WandererGround.open(p.x, p.z, 1.5)
	_check("each way in is open floor", all_open)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var bad: Array[String] = []
	var from := Vector3(0, 0, 32)
	for i in 40:
		var p := WandererGround.random_spot(rng, from, [Vector3(20, 0, 20)])
		if p == Vector3.INF:
			bad.append("none")
			continue
		if WorldLayout.blocked(p.x, p.z, 2.0):
			bad.append("blocked %s" % p)
		if Vector2(p.x - 20, p.z - 20).length() < 5.0:
			bad.append("too near %s" % p)
		if WandererGround.route(from, p).is_empty():
			bad.append("no route %s" % p)
		from = p
	_check("spots are open, apart and reachable", bad.is_empty(), str(bad.slice(0, 3)))
	_check("never in the dojo", not WandererGround.open(12.0, 10.0))
	var path := WandererGround.route(Vector3(26, 0, 4), Vector3(10, 0, 25))
	_check("a route round the dojo", path.size() == 2 and WandererGround.clear_line(Vector3(26, 0, 4), path[0]),
		str(path))
	_check("never in the water or on a training site", not WandererGround.open(WorldSites.POND.x, WorldSites.POND.y)
		and not WandererGround.open(WorldSites.BOULDERS.x, WorldSites.BOULDERS.z))


func _test_log_records() -> void:
	var log := WandererLog.new()
	var a := WandererIdentity.generate(11)
	var b := WandererIdentity.generate(12)
	log.met(a)
	log.met(b)
	_check("met two", log.list().size() == 2 and log.knows(11) and log.knows(12))
	_check("most recent first", log.known_seeds()[0] == 12)
	log.read_type(a)
	log.read_hint(a, a.gyo_hint(0))
	log.read_hint(a, a.gyo_hint(0))
	log.bout(a, "yielded")
	log.bout(a, "stopped")
	var e := log.entry(11)
	_check("type read", int(e.type) == a.nen_type and e.type_name == a.type_name)
	_check("a hint once", (e.hints as Array).size() == 1)
	_check("a win and a loss", int(e.wins) == 1 and int(e.losses) == 1 and e.last == "lost")
	_check("now the most recent", log.known_seeds()[0] == 11)
	_check("not saved in tests", not log.persist)


func _test_wanderer_hatsu() -> void:
	var id: WandererIdentity
	for s in 200:
		var c := WandererIdentity.generate(s * 17 + 3, A.HERMIT)
		if c.design.moves.size() >= 2:
			id = c
			break
	var h := WandererHatsu.new()
	h.configure(id)
	var aura := AuraState.new(NenStats.new())
	var owner := Node3D.new()
	h.setup(owner, aura, id.level)
	_check("its moves have their roles as ids", h.id_at(0) == id.roles[0] and h.id_at(1) == id.roles[1])
	_check("it knows them", h.knows(id.roles[0]) and h.has_moves())
	_check("move names are spoken", h.move_name(id.roles[0]) == HatsuParts.move_name(id.design.moves[0]))
	_check("the ability's name", h.ability_name() == id.design.ability_name)
	_check("the chant is theirs", is_equal_approx(h.chant_time(), id.chant))
	_check("the link carries their type", h.nen.nen_type == id.nen_type)
	var pot: Dictionary = h._potencies(0)
	# Was "affinity × skill" (one flat number per tier): wanderers now carry
	# per-move mastery and their potencies go through the player's hook.
	var raw := HatsuParts.move_potencies(id.design, id.design.moves[0], id.nen_type, id.mastery_of(0))
	_check("potency is affinity × that move's mastery", is_equal_approx(float(pot[&"carrier"]), float(raw[&"carrier"])))
	h.free()
	owner.free()
	var tsumugi := OpponentHatsu.new()
	tsumugi.setup(null, aura, L.ADEPT)
	_check("Tsumugi's names unchanged", tsumugi.move_name(OpponentHatsu.LINE) == "Spindle Line"
		and tsumugi.ability_name() == "Raw Silk" and tsumugi.id_at(1) == OpponentHatsu.COCOON)
	tsumugi.free()


## Signature high, newer moves low, all of it by tier and stable per seed.
func _test_wanderer_mastery() -> void:
	var sig_by_tier := [[], [], []]
	var signature_leads := true
	var in_range := true
	var multi := 0
	var real_books := true
	for s in 240:
		var id := WandererIdentity.generate(s * 31 + 7)
		var n := id.design.moves.size()
		real_books = real_books and id.progress != null and not id.progress.sandbox
		var sig := id.mastery_of(id.signature)
		(sig_by_tier[id.level] as Array).append(sig)
		var lo: float = WandererIdentity.SIGNATURE_MASTERY[id.level].x
		in_range = in_range and sig >= lo - 1e-4 and sig <= 0.98 + 1e-4
		if n >= 2:
			multi += 1
			for i in n:
				if i != id.signature and NenProgress.move_key(id.design.moves[i]) != NenProgress.move_key(id.design.moves[id.signature]):
					signature_leads = signature_leads and id.mastery_of(i) < sig
					in_range = in_range and id.mastery_of(i) >= NenProgress.MASTERY_START - 1e-4
	_check("each keeps a real book of mastery (not the sandbox floor)", real_books)
	_check("several-move wanderers sampled", multi > 20)
	_check("the signature is their best-known move", signature_leads)
	_check("mastery stays within its tier's bounds", in_range)
	var mean := func(a: Array) -> float:
		var t := 0.0
		for v: float in a:
			t += v
		return t / maxf(a.size(), 1.0)
	_check("every tier sampled", (sig_by_tier[0] as Array).size() > 3 and (sig_by_tier[1] as Array).size() > 3 and (sig_by_tier[2] as Array).size() > 3)
	var m0: float = mean.call(sig_by_tier[0])
	var m1: float = mean.call(sig_by_tier[1])
	var m2: float = mean.call(sig_by_tier[2])
	_check("signatures deepen by tier (%.2f < %.2f < %.2f)" % [m0, m1, m2], m0 < m1 and m1 < m2)
	_check("an adept's signature is skilled or better", m2 >= HatsuParts.MASTERY_MILESTONES[2])
	var a := WandererIdentity.generate(4242)
	var b := WandererIdentity.generate(4242)
	var same := a.signature == b.signature
	for i in a.design.moves.size():
		same = same and is_equal_approx(a.mastery_of(i), b.mastery_of(i))
	_check("same seed, same mastery", same)
	_check("mastery is keyed as the player's", is_equal_approx(a.progress.move_mastery(a.design.moves[a.signature]), a.mastery_of(a.signature)))


## Their Hatsu performs through the hooks the player's does.
func _test_mastery_through_the_hooks() -> void:
	var id: WandererIdentity
	for s in 400:
		var c := WandererIdentity.generate(s * 13 + 5, A.HERMIT)
		if c.design.moves.size() >= 2 and c.level == L.ADEPT:
			id = c
			break
	_check("an adept with two moves", id != null)
	if id == null:
		return
	var h := WandererHatsu.new()
	h.configure(id)
	var aura := AuraState.new(NenStats.new())
	var owner := Node3D.new()
	h.setup(owner, aura, id.level)
	var all_match := true
	for i in id.design.moves.size():
		all_match = all_match and is_equal_approx(h.mastery_of(i), id.mastery_of(i))
		var want := HatsuParts.move_potencies(id.design, id.design.moves[i], id.nen_type, id.mastery_of(i))
		var got: Dictionary = h._potencies(i)
		for key: Variant in want:
			all_match = all_match and is_equal_approx(float(got[key]), float(want[key]))
	_check("potencies follow each move's mastery", all_match)
	# Force a mastered signature to see the refinement reach the carrier.
	var sig := id.signature
	h.mastery[sig] = 0.97
	var c := h._carrier(sig)
	var refined := HatsuParts.refined_move(id.design.moves[sig], 0.97)
	var r := HatsuParts.refinement(id.design.moves[sig])
	if c and not r.is_empty():
		_check("a mastered signature's carrier runs the refined move",
			is_equal_approx(HatsuParts.param_value(c.move, r[0], r[1]), HatsuParts.param_value(refined, r[0], r[1]))
			and HatsuParts.param_value(c.move, r[0], r[1]) > HatsuParts.param_value(id.design.moves[sig], r[0], r[1]) + 1e-4)
	# The same spend costs a clumsy move more, a mastered one less.
	aura.reserve = 50.0
	var before := aura.reserve
	h.mastery[sig] = 0.15
	aura.reserve -= 10.0
	h._meter_since(before, {sig: 1.0})
	var clumsy := before - aura.reserve
	aura.reserve = 50.0
	h.mastery[sig] = 0.97
	aura.reserve -= 10.0
	h._meter_since(before, {sig: 1.0})
	var mastered := before - aura.reserve
	_check("a clumsy move costs more (%.1f vs %.1f AP)" % [clumsy, mastered], clumsy > 10.5 and mastered < 9.5)
	h.free()
	owner.free()


func _test_brain_close_move() -> void:
	var p := OpponentTier.profile(L.STEADY)
	p.hatsu_chance = 1.0
	var brain := OpponentBrain.new(p, 3)
	var seen := OpponentBrain.Seen.new()
	seen.distance = p.reach + 0.3
	var me := OpponentBrain.Own.new()
	me.hatsu_ready.append(OpponentBrain.CLOSE)
	_check("a field up close", brain.choose_hatsu(seen, me) == OpponentBrain.CLOSE)
	seen.distance = p.reach + 3.0
	_check("not from range", brain.choose_hatsu(seen, me) == &"")


func _test_brain_unchanged_without_close() -> void:
	# Tsumugi never has CLOSE ready: the same seed decides the same way.
	var p := OpponentTier.profile(L.ADEPT)
	var a := OpponentBrain.new(p, 77)
	var b := OpponentBrain.new(p, 77)
	var same := true
	for i in 60:
		var seen := OpponentBrain.Seen.new()
		seen.distance = 1.0 + (i % 7)
		var me := OpponentBrain.Own.new()
		me.hatsu_ready = [OpponentBrain.LINE, OpponentBrain.COCOON] as Array[StringName]
		me.since_attack = i * 0.3
		var pa := a.decide(seen, me)
		var pb := b.decide(seen, me)
		same = same and pa.action == pb.action and pa.hatsu == pb.hatsu and pa.move == pb.move
	_check("her decisions repeat for a seed", same)


func _test_profile_seasoned() -> void:
	var id := WandererIdentity.generate(21, A.RIVAL)
	id.temper = WandererIdentity.Temper.PROUD
	var base := OpponentTier.profile(L.STEADY)
	var p := WandererIdentity.season(OpponentTier.profile(L.STEADY), id, L.STEADY)
	_check("a proud fighter strings more blows", p.combo_chance > base.combo_chance)
	var n := WandererIdentity.season(OpponentTier.profile(L.NOVICE), id, L.NOVICE)
	_check("even a novice wanderer reaches for its Hatsu, rarely", n.hatsu_chance > 0.0 and n.hatsu_chance < 0.2)


## The information war by temperament (WandererIdentity._season_cunning).
func _test_temper_cunning() -> void:
	var by := {}
	for seed_ in 600:
		var id := WandererIdentity.generate(seed_)
		if id.level != OpponentTier.Level.ADEPT or by.has(id.temper):
			continue
		by[id.temper] = WandererIdentity.season(OpponentTier.profile(id.level), id, id.level)
	var T := WandererIdentity.Temper
	if by.has(T.GRUFF):
		_check("a gruff wanderer never fakes a tell", by[T.GRUFF].hatsu_feint == 0.0)
	if by.has(T.PLAYFUL) and by.has(T.CALM):
		_check("a playful one fakes more tells than a calm one", by[T.PLAYFUL].hatsu_feint > by[T.CALM].hatsu_feint)
	if by.has(T.CALM) and by.has(T.PROUD):
		_check("a calm one probes longer and saves its best; a proud one shows off",
			by[T.CALM].save_best > by[T.PROUD].save_best and by[T.CALM].probe_time > by[T.PROUD].probe_time)
	if by.has(T.CURIOUS) and by.has(T.WEARY):
		_check("a curious one looks and learns more than a weary one",
			by[T.CURIOUS].gyo_quiet > by[T.WEARY].gyo_quiet and by[T.CURIOUS].learns > by[T.WEARY].learns)
	var novice: WandererIdentity = null
	for seed_ in 600:
		var id := WandererIdentity.generate(seed_)
		if id.level == OpponentTier.Level.NOVICE:
			novice = id
			break
	if novice:
		var p := WandererIdentity.season(OpponentTier.profile(novice.level), novice, novice.level)
		_check("a novice wanderer stays honest whatever its temper", p.hatsu_feint == 0.0 and p.probe_time == 0.0 and p.cloak_chance == 0.0)
	_check("enough adept tempers sampled", by.size() >= 4, str(by.size()))
