extends SceneTree
## Headless duel simulator for composed Hatsu balance. Pits every preset
## and a large set of random valid designs (HatsuPresets.random_design, per
## type) against scripted opponents (SimDuel.OPPONENTS) and reports, per
## design and in aggregate:
##   win    share of duels won within SimDuel.MAX_TIME
##   ttw    mean seconds to win (wins only)
##   power  one number per duel: a win scores 1..1.5 by how fast (log scale,
##          3 s = 1.5), a loss 0.6 × the share of the opponent's health
##          taken; averaged
##   edge   power over the same fighter with bare fists
##   d/AP   Hatsu damage per AP the Hatsu spent
##   held   share of the fighting time the opponent could not act (bind, stun, compel)
##   seal   share of the fight the opponent's nodes were sealed
##   sus    health mended + AP drained per duel (self-sustain)
##   c.eff  (power - fists) per 100 capacity used
## Then: power by type and by distance from type, with vs without
## conditions, each part's lift (mean power of designs with it minus without,
## within its type), and the worst chain-lock seen (fights of 15 s or more)
## with the longest unbroken stretch any opponent spent helpless.
## --experiments adds two controlled tests on the presets: each used by the
## other types (the distance penalty) and each sworn to a vow (its gain).
##
## Run (from the project root):
##   godot --headless --path . -s scripts/hatsu/sim/duel_sim.gd -- [options]
## Options: --random=N (designs per type, default 40), --seeds=N (duels per
## opponent, default 2), --seed=N, --no-dr (diminishing returns off, as before
## round 3), --mastery=X (perform every move at mastery X), --only=<preset id>,
## --csv=<path> (one row per design), --experiments, --as=<type index>
## (with --only: the preset also in that type's hands), --knowledge[=X]
## (the opponent has read every move to edge X, default 1: HatsuKnowledge's
## brace and quicker breaks; compare with a blind run to see how much a
## design leans on surprise).
## Takes a few minutes for the defaults.

## Loaded in _initialize, not preloaded: the duel reaches the opponent's
## Hatsu and through it scripts that name autoloads (Sfx, Settings), which a
## `-s` main script would compile before those autoloads exist.
var SimDuel: GDScript
const P = preload("res://scripts/hatsu/compose/hatsu_parts.gd")

var _opts := {"random": 40, "seeds": 2, "seed": 1, "no-dr": false, "mastery": -1.0, "only": "", "csv": "", "experiments": false, "as": -1, "knowledge": 0.0}
var _rows: Array[Dictionary] = []
var _baseline := {}
var _worst_lock := {"held": 0.0, "name": "", "longest": 0.0}
var _longest_lock := {"longest": 0.0, "name": ""}
var _graveyard: Array[Node] = []


func _initialize() -> void:
	await process_frame
	SimDuel = load("res://scripts/hatsu/sim/sim_duel.gd")
	_parse_args()
	# Silent: with the Sfx autoload out of the tree NenFx plays nothing (a
	# few thousand duels of hit sounds would only fill the pool).
	var sfx := root.get_node_or_null(^"Sfx")
	if sfx:
		root.remove_child(sfx)
	NenEffects.mirroring = bool(_opts["no-dr"]) # Mirroring skips diminishing returns: the "before" rules.
	var started := Time.get_ticks_msec()
	print("Duel simulator: %d random designs per type, %d duels per opponent, DR %s, mastery %s, opponent %s" % [
		_opts.random, _opts.seeds, "off" if _opts["no-dr"] else "on",
		"as written" if float(_opts.mastery) < 0.0 else str(_opts.mastery),
		"blind to the design" if float(_opts.knowledge) <= 0.0 else "has read the design (edge %.2f)" % float(_opts.knowledge)])
	for type in NenType.COUNT:
		_baseline[type] = await _evaluate(null, type, "fists", &"", false)
	for preset in HatsuPresets.all():
		if not String(_opts.only).is_empty() and String(preset.id) != String(_opts.only):
			continue
		_rows.append(await _evaluate(HatsuPresets.design(preset.id), preset.type, preset.name, &"preset", true))
		if int(_opts["as"]) >= 0:
			await _evaluate(HatsuPresets.design(preset.id), int(_opts["as"]), preset.name, &"transplant", true)
	if String(_opts.only).is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = int(_opts.seed) * 7919
		for type in NenType.COUNT:
			for n in int(_opts.random):
				var d := HatsuPresets.random_design(type, rng)
				_rows.append(await _evaluate(d, type, d.ability_name, &"random", false))
	_report()
	if _opts.experiments:
		await _transplant()
		await _vow_gain()
	if not String(_opts.csv).is_empty():
		_write_csv(String(_opts.csv))
	print("(%.1f s)" % ((Time.get_ticks_msec() - started) / 1000.0))
	NenEffects.mirroring = false
	if sfx:
		sfx.free()
	quit(0)


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		var key := kv[0]
		if not _opts.has(key):
			continue
		if kv.size() == 1:
			_opts[key] = true
		elif _opts[key] is int:
			_opts[key] = int(kv[1])
		elif _opts[key] is float:
			_opts[key] = float(kv[1])
		else:
			_opts[key] = kv[1]


## Every opponent × seeds duels of `design` for a user of `type`.
func _evaluate(design: HatsuDesign, type: int, label: String, group: StringName, verbose: bool) -> Dictionary:
	var sums := {"win": 0.0, "ttw": 0.0, "wins": 0, "power": 0.0, "hatsu_damage": 0.0, "ap": 0.0, "held": 0.0,
		"sealed": 0.0, "sus": 0.0, "time": 0.0, "broke": 0.0, "longest": 0.0}
	var by_opp := {}
	var n := 0
	for opponent in SimDuel.OPPONENTS:
		var opp_power := 0.0
		for s in int(_opts.seeds):
			var duel: RefCounted = SimDuel.new()
			duel.mastery = float(_opts.mastery)
			duel.knowledge = float(_opts.knowledge)
			duel.setup(root, design, type, opponent, int(_opts.seed) * 1000 + s * 31 + SimDuel.OPPONENTS.find(opponent) * 7)
			var r: Dictionary = duel.run()
			_graveyard.append_array(duel.cleanup())
			# A win scores 1..1.5 by how fast, on a log scale (a 6 s knockout
			# and a 12 s one differ as much as 12 s and 24 s); a loss scores
			# by the share of the opponent's health taken.
			var power: float = 1.0 + 0.5 * clampf(log(SimDuel.MAX_TIME / maxf(float(r.time), 1.0)) / log(SimDuel.MAX_TIME / 3.0), 0.0, 1.0) if r.win \
				else 0.6 * clampf((r.hatsu_damage + r.melee_damage) / SimDuel.OPP_HEALTH, 0.0, 1.0)
			sums.win += 1.0 if r.win else 0.0
			if r.win:
				sums.ttw += r.time
				sums.wins += 1
			sums.power += power
			opp_power += power
			sums.hatsu_damage += r.hatsu_damage
			sums.ap += r.ap_hatsu
			var fight := maxf(float(r.time), 1.0)
			# Held and sealed are shares of all the fighting time (not a mean
			# of per-fight shares, which a 6 s knockout would inflate).
			sums.held += r.held
			sums.sealed += r.sealed
			sums.longest = maxf(sums.longest, r.longest)
			sums.sus += r.healed + r.drained
			sums.time += fight
			sums.broke += r.broke_free
			n += 1
		by_opp[opponent] = opp_power / float(_opts.seeds)
		# Let freed nodes and stray one-off visuals go between designs.
	await create_timer(0.25).timeout
	_sweep()
	for body in _graveyard:
		if is_instance_valid(body):
			body.free()
	_graveyard.clear()
	var row := {
		"label": label, "group": group, "type": type, "design": design,
		"win": sums.win / n, "ttw": sums.ttw / maxi(sums.wins, 1) if sums.wins > 0 else NAN,
		"power": sums.power / n, "dpa": sums.hatsu_damage / maxf(sums.ap, 1.0),
		"held": sums.held / sums.time, "sealed": sums.sealed / sums.time, "longest": sums.longest, "sus": sums.sus / n, "broke": sums.broke / n,
		"by_opp": by_opp,
		"capacity": design.capacity_used(type) if design else 0.0,
		"conditions": design.conditions.size() if design else 0,
		"distance": _mean_distance(design, type),
	}
	var base: Dictionary = _baseline.get(type, {})
	row["edge"] = row.power / maxf(float(base.get("power", row.power)), 0.01)
	row["c_eff"] = (row.power - float(base.get("power", row.power))) / maxf(row.capacity / 100.0, 0.05)
	row["fight"] = sums.time / n
	# A chain-lock is control kept up over a fight: a 5 s knockout with a
	# 3.5 s bind in it is a burst, not a lock, so short fights don't count.
	if row.held > _worst_lock.held and row.fight >= 15.0:
		_worst_lock = {"held": row.held, "name": label, "longest": row.longest}
	if row.longest > _longest_lock.longest:
		_longest_lock = {"longest": row.longest, "name": label}
	if verbose:
		print("  %-17s %-13s cap %5.1f  win %3d%%  ttw %5s  power %.2f  edge %.2f  d/AP %4.2f  held %3d%%  seal %3d%%  sus %5.1f  c.eff %5.2f  [brawl %.2f skirm %.2f tsumugi %.2f]" % [
			label, NenType.CATEGORY_NAMES[type], row.capacity, roundi(row.win * 100), "-" if is_nan(row.ttw) else "%.1f" % row.ttw,
			row.power, row.edge, row.dpa, roundi(row.held * 100), roundi(row.sealed * 100), row.sus, row.c_eff,
			by_opp[&"brawler"], by_opp[&"skirmisher"], by_opp[&"tsumugi"]])
	return row


## Mean hexagon distance of the design's carriers and effects from `type`, by capacity.
func _mean_distance(design: HatsuDesign, type: int) -> float:
	if design == null:
		return 0.0
	var total := 0.0
	var weight := 0.0
	for move in design.moves:
		for entry in P.cost_breakdown(move, type):
			if entry.kind == P.KIND_TRIGGER:
				continue
			total += float(entry.distance) * float(entry.capacity)
			weight += float(entry.capacity)
	return total / maxf(weight, 0.01)


func _sweep() -> void:
	for child in root.get_children():
		if child.name.begins_with("Sim") or child is NenEffectCaption or child is NenEffectBurst or child is NenRevealField or child is HitEffect:
			child.queue_free()


func _report() -> void:
	print("")
	print("Fists only (power by type): %s" % ", ".join(range(NenType.COUNT).map(
		func(t: int) -> String: return "%s %.2f" % [NenType.CATEGORY_NAMES[t].substr(0, 5), _baseline[t].power])))
	var presets := _rows.filter(func(r: Dictionary) -> bool: return r.group == &"preset")
	if not presets.is_empty():
		print("")
		print("Presets by type             n   win   power  edge  d/AP  held  seal   sus")
		for type in NenType.COUNT:
			_line("  " + NenType.CATEGORY_NAMES[type], presets.filter(func(r: Dictionary) -> bool: return r.type == type))
		_line("  all presets", presets)
	var randoms := _rows.filter(func(r: Dictionary) -> bool: return r.group == &"random")
	if randoms.is_empty():
		return
	print("")
	print("Random designs by type      n   win   power  edge  d/AP  held  seal   sus")
	for type in NenType.COUNT:
		_line("  " + NenType.CATEGORY_NAMES[type], randoms.filter(func(r: Dictionary) -> bool: return r.type == type))
	print("By distance from type (capacity-weighted)")
	_line("  near (< 0.5)", randoms.filter(func(r: Dictionary) -> bool: return r.distance < 0.5))
	_line("  middle (0.5-1.2)", randoms.filter(func(r: Dictionary) -> bool: return r.distance >= 0.5 and r.distance < 1.2))
	_line("  far (>= 1.2)", randoms.filter(func(r: Dictionary) -> bool: return r.distance >= 1.2))
	print("Conditions")
	_line("  none", randoms.filter(func(r: Dictionary) -> bool: return r.conditions == 0))
	_line("  some", randoms.filter(func(r: Dictionary) -> bool: return r.conditions > 0))
	var vowed := randoms.filter(func(r: Dictionary) -> bool:
		for c in (r.design as HatsuDesign).conditions:
			if HatsuConditions.is_vow(StringName(c.id)):
				return true
		return false)
	_line("  with a vow", vowed)
	print("Moves")
	for count in [1, 2, 3]:
		_line("  %d move%s" % [count, "" if count == 1 else "s"], randoms.filter(func(r: Dictionary) -> bool: return (r.design as HatsuDesign).moves.size() == count))
	_part_lift(randoms)
	print("")
	print("Worst chain-lock: %s, opponent unable to act %d%% of the fight; longest helpless stretch %.1f s (%s)" % [
		_worst_lock.name, roundi(_worst_lock.held * 100), _longest_lock.longest, _longest_lock.name])


func _line(label: String, rows: Array) -> void:
	if rows.is_empty():
		print("%-26s  -" % label)
		return
	var avg := func(key: String) -> float:
		var s := 0.0
		for r: Dictionary in rows:
			s += float(r[key])
		return s / rows.size()
	print("%-26s %3d  %3d%%   %.2f  %.2f  %4.2f  %3d%%  %3d%%  %5.1f" % [label, rows.size(), roundi(avg.call("win") * 100), avg.call("power"),
		avg.call("edge"), avg.call("dpa"), roundi(avg.call("held") * 100), roundi(avg.call("sealed") * 100), avg.call("sus")])


## Each part's lift: mean edge of the designs that have it minus the mean
## edge of their type's designs. A part far above the rest is a must-pick.
func _part_lift(rows: Array) -> void:
	var type_mean := {}
	for type in NenType.COUNT:
		var of_type := rows.filter(func(r: Dictionary) -> bool: return r.type == type)
		var s := 0.0
		for r: Dictionary in of_type:
			s += float(r.edge)
		type_mean[type] = s / maxf(of_type.size(), 1.0)
	var lift := {}
	for r: Dictionary in rows:
		var parts := {}
		for move in (r.design as HatsuDesign).moves:
			parts["carrier:" + String(P.carrier_of(move))] = true
			parts["property:" + String(P.property_of(move))] = true
			parts["trigger:" + String(P.trigger_of(move))] = true
			for e in P.effects_of(move):
				parts["effect:" + String(e.id)] = true
		for key: String in parts:
			var entry: Dictionary = lift.get(key, {"sum": 0.0, "n": 0})
			entry.sum += float(r.edge) - float(type_mean[r.type])
			entry.n += 1
			lift[key] = entry
	var keys := lift.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return lift[a].sum / lift[a].n > lift[b].sum / lift[b].n)
	print("Part lift (edge over its type's mean; n designs)")
	var line := ""
	for i in keys.size():
		var key: String = keys[i]
		line += "%-22s %+5.2f (%3d)   " % [key, lift[key].sum / lift[key].n, lift[key].n]
		if i % 3 == 2:
			print("  " + line)
			line = ""
	if not line.is_empty():
		print("  " + line)


func _write_csv(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("duel_sim: can't write %s" % path)
		return
	file.store_line("group,label,type,capacity,distance,conditions,win,ttw,power,edge,dpa,held,sealed,sus,c_eff,brawler,skirmisher,tsumugi,moves")
	for r in _rows:
		var moves: Array[String] = []
		for move in (r.design as HatsuDesign).moves:
			moves.append("%s/%s/%s/%s" % [P.carrier_of(move), P.property_of(move), P.trigger_of(move),
				"+".join(P.effects_of(move).map(func(e: Dictionary) -> String: return "%s%d" % [e.id, e.level]))])
		file.store_line("%s,%s,%s,%.1f,%.2f,%d,%.2f,%.1f,%.3f,%.3f,%.2f,%.3f,%.3f,%.1f,%.3f,%.2f,%.2f,%.2f,%s" % [
			r.group, String(r.label).replace(",", " "), NenType.CATEGORY_NAMES[r.type], r.capacity, r.distance, r.conditions,
			r.win, 0.0 if is_nan(r.ttw) else r.ttw, r.power, r.edge, r.dpa, r.held, r.sealed, r.sus, r.c_eff,
			r.by_opp[&"brawler"], r.by_opp[&"skirmisher"], r.by_opp[&"tsumugi"], " | ".join(moves)])
	file.close()


## Controlled test of the distance penalty: the same design (every preset
## and a few random ones) in every type's hands that may use all its parts.
## Each is compared with itself in the hands of the type it sits closest to,
## bucketed by how much further (capacity-weighted hexagon steps) its parts
## are from the new hands: same parts, same brain, only the distance moves.
func _transplant() -> void:
	var designs: Array[HatsuDesign] = []
	for preset in HatsuPresets.all():
		designs.append(HatsuPresets.design(preset.id))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_opts.seed) * 104729
	while designs.size() < HatsuPresets.all().size() + 15:
		var d := HatsuPresets.random_design(rng.randi() % NenType.COUNT, rng)
		if not _uses_specialist(d):
			designs.append(d)
	var buckets := [[], [], []]
	for design in designs:
		var points: Array[Dictionary] = []
		for type in NenType.COUNT:
			if type != NenType.Type.SPECIALIST and _uses_specialist(design):
				continue
			var row: Dictionary = await _evaluate(design, type, design.ability_name, &"transplant", false)
			points.append({"distance": _mean_distance(design, type), "power": row.power, "capacity": row.capacity,
				"win": row.win, "ttw": row.ttw, "dpa": row.dpa})
		points.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.distance < b.distance)
		var home: Dictionary = points[0]
		for point in points.slice(1):
			var extra: float = point.distance - home.distance
			var bucket := 0 if extra < 0.75 else (1 if extra < 1.5 else 2)
			buckets[bucket].append({"keep": point.power / maxf(home.power, 0.01), "cap": point.capacity / maxf(home.capacity, 0.01),
				"win": point.win - home.win, "dpa": point.dpa / home.dpa if home.dpa > 0.05 else NAN,
				"ttw": point.ttw / home.ttw if not is_nan(point.ttw) and not is_nan(home.ttw) else NAN})
	print("")
	print("The same design further from its user's type   n   power kept   capacity   wins   time to win   dmg/AP")
	var labels := ["under +0.75 steps", "+0.75..1.5 steps", "+1.5 steps or more"]
	for i in 3:
		var rows: Array = buckets[i]
		if rows.is_empty():
			continue
		var keep := 0.0
		var cap := 0.0
		var win := 0.0
		var sums := {"ttw": [0.0, 0], "dpa": [0.0, 0]}
		for r: Dictionary in rows:
			keep += r.keep
			cap += r.cap
			win += r.win
			for key in sums:
				if not is_nan(float(r[key])):
					sums[key][0] += float(r[key])
					sums[key][1] += 1
		print("  %-40s %3d     %3d%%       x%.2f    %+3d%%     x%.2f       x%.2f" % [labels[i], rows.size(),
			roundi(keep / rows.size() * 100), cap / rows.size(), roundi(win / rows.size() * 100),
			sums.ttw[0] / maxf(sums.ttw[1], 1), sums.dpa[0] / maxf(sums.dpa[1], 1)])


static func _uses_specialist(design: HatsuDesign) -> bool:
	for move in design.moves:
		for entry in P.cost_breakdown(move, NenType.Type.SPECIALIST):
			if entry.kind != P.KIND_TRIGGER and P.category_of(entry.kind, entry.id) == NenType.Type.SPECIALIST:
				return true
	return false


## Controlled test of vows: every preset stripped of its conditions, then
## sworn to one vow at each level (the sim enacts no penalty, so this is
## the most a vow can give: the oath kept perfectly).
func _vow_gain() -> void:
	var gains := [[], [], []]
	for preset in HatsuPresets.all():
		var bare := HatsuPresets.design(preset.id)
		bare.conditions.clear()
		var base: Dictionary = await _evaluate(bare, preset.type, preset.name, &"vow", false)
		for level in 3:
			var sworn := HatsuPresets.design(preset.id)
			sworn.conditions = [{"id": &"vow_no_ren", "level": level}]
			var row: Dictionary = await _evaluate(sworn, preset.type, preset.name, &"vow", false)
			gains[level].append({"power": row.power - base.power, "mult": sworn.condition_multiplier(),
				"win": row.win - base.win,
				"ttw": row.ttw / base.ttw if not is_nan(row.ttw) and not is_nan(base.ttw) else NAN})
	print("")
	print("A vow sworn on every preset (Quiet Oath)      potency   power   wins   time to win")
	for level in 3:
		var p := 0.0
		var m := 0.0
		var w := 0.0
		var t := 0.0
		var tn := 0
		for g: Dictionary in gains[level]:
			p += g.power
			m += g.mult
			w += g.win
			if not is_nan(g.ttw):
				t += g.ttw
				tn += 1
		var n := float(gains[level].size())
		print("  %-40s x%.2f    %+.2f   %+3d%%   x%.2f" % [HatsuConditions.VOW_LEVELS[level].label, m / n, p / n, roundi(w / n * 100), t / maxf(tn, 1)])
