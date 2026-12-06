class_name IslandState
extends RefCounted
## CONTRACT (main agent; implemented by the island-core agent). The whole
## island as its host keeps it: who is on it, every case, how many copies
## of each slip exist, who is barred, who won. Pure logic, no nodes, so it
## is unit-tested headless and later run unchanged by a dedicated server.
##
## AUTHORITY: only the island's host changes this (single-player: the local
## game is the host). Visitors ask through IslandSession; in multiplayer the
## session will forward requests to the host and mirror the replies (a later
## round), so every rule lives here and nowhere else.
##
## Visitors are keyed by a stable visitor id (String): the local player's
## profile token in multiplayer, "you" in single-player, "rival:<n>" for AI
## hunters. Bans are kept by that id.
##
## Workings and positions: reach checks need positions, but the state holds
## no nodes. The caller passes them in `context` ({"user_pos": Vector3,
## "target_pos": Vector3}); IslandSession fills them from registered bodies.
##
## Refusals vs defences: a working refused for a reason its user could see
## coming (no such slip, target out of reach, target in arrival grace,
## place not visited) returns ok = false and is NOT spent. A hidden defence
## (the target's latch or mirror) spends the slip: the attempt was made.

signal slip_granted(visitor: String, slip_id: StringName, source: StringName)
signal slip_lost(visitor: String, slip_id: StringName, why: StringName) # dissolved, spent, lifted, yielded, died
signal working_used(user: String, slip_id: StringName, target: String, result: Dictionary)
signal visitor_died(visitor: String)
signal visitor_barred(visitor: String)
signal island_won(visitor: String)
## A visitor was beaten and yielded (their loose slips dissolved).
signal visitor_yielded(visitor: String)

## Where every visitor arrives and where recall sends them.
const PIER := &"pier"

var island_id := ""
var island_seed := 0
var created_unix := 0
## visitor id -> {"name": String, "case": SlipCase, "alive": bool,
##                "arrived": float (island clock), "visited": Array[StringName] places}
## plus "present": bool (on the island now), "place": StringName (last
## place reached), "latch_until": float, "mirror_until": float (island clock;
## a mirror is spent by the first working it turns).
var visitors := {}
## Barred visitor ids (dead on this island).
var barred: Array[String] = []
## Copies of each slip currently in existence (held loose or pocketed).
var copies_out := {}
var winner := ""
## Island clock in seconds (advanced by step()).
var clock := 0.0

var _rng := RandomNumberGenerator.new()


static func create(island_id_: String, seed_: int) -> IslandState:
	var s := IslandState.new()
	s.island_id = island_id_
	s.island_seed = seed_
	s.created_unix = int(Time.get_unix_time_from_system())
	s._rng.seed = seed_
	return s


## A visitor arrives (refused if barred or if the island is full later).
## Returns false with no change when refused. Arriving again (a resumed
## visit) keeps the case and starts a fresh arrival grace at the pier.
func arrive(visitor: String, display_name: String) -> bool:
	if visitor == "" or is_barred(visitor):
		return false
	if not visitors.has(visitor):
		var seen: Array[StringName] = []
		visitors[visitor] = {"name": display_name, "case": SlipCase.new(), "alive": true,
			"arrived": clock, "visited": seen, "present": true, "place": PIER,
			"latch_until": -1.0, "mirror_until": -1.0}
	var v: Dictionary = visitors[visitor]
	if display_name != "":
		v.name = display_name
	if not v.present:
		v.present = true
		v.arrived = clock
		v.place = PIER
	visit(visitor, PIER)
	return true


## Leaves by the pier: the case is kept (and frozen) for the next visit.
func leave(visitor: String) -> void:
	if visitors.has(visitor):
		visitors[visitor].present = false


func is_barred(visitor: String) -> bool:
	return visitor in barred


## True while `visitor` is on the island and alive.
func is_present(visitor: String) -> bool:
	return visitors.has(visitor) and visitors[visitor].present and visitors[visitor].alive


## True if `visitor` is in their arrival grace: nothing can be lifted from
## them and blows can't kill them.
func in_grace(visitor: String) -> bool:
	return is_present(visitor) and clock - float(visitors[visitor].arrived) < IslandRules.ARRIVAL_GRACE


## Records that `visitor` reached `place` (ferry goes only to visited
## places; trace falls back to the last place). True if it was new.
func visit(visitor: String, place: StringName) -> bool:
	if not is_present(visitor) or place == &"":
		return false
	var v: Dictionary = visitors[visitor]
	v.place = place
	var seen: Array[StringName] = v.visited
	if place in seen:
		return false
	seen.append(place)
	return true


func has_visited(visitor: String, place: StringName) -> bool:
	return visitors.has(visitor) and place in (visitors[visitor].visited as Array[StringName])


## True if one more copy of `slip_id` may come into existence now.
func can_make(slip_id: StringName) -> bool:
	if winner != "":
		return false
	var e := SlipCatalog.entry(slip_id)
	if e.is_empty():
		return false
	return int(copies_out.get(slip_id, 0)) < int(e.copies)


## Makes a slip and gives it to `visitor` as loose. False if the copy limit
## is reached, the island is won, or the visitor can't hold it.
func grant(visitor: String, slip_id: StringName, source: StringName) -> bool:
	if not is_present(visitor) or not can_make(slip_id):
		return false
	copies_out[slip_id] = int(copies_out.get(slip_id, 0)) + 1
	_give_loose(visitor, slip_id)
	slip_granted.emit(visitor, slip_id, source)
	return true


## Seals loose slip `loose_index` into a pocket; the register is checked
## here (the only way a pocket fills), so the first full register wins.
func pocket(visitor: String, loose_index: int) -> bool:
	var c := case_of(visitor)
	if c == null or not is_present(visitor) or not c.pocket(loose_index):
		return false
	_check_win(visitor)
	return true


func unpocket(visitor: String, pocket_index: int) -> bool:
	var c := case_of(visitor)
	return c != null and is_present(visitor) and c.unpocket(pocket_index)


## Spends working `slip_id` from `user`'s case on `target` ("" for self or
## none). Returns {"ok": bool, "why": String, ...effect data}: e.g. trace
## -> {"where": Vector3 or place id}, glance -> {"slips": {...}}, lift ->
## {"taken": slip_id}, ferry/recall -> {"to": place}. Applies latch and
## mirror. The world carries out movement (ferry/recall) from the result.
##
## Context keys: "user_pos", "target_pos" (Vector3, for reach), "place"
## (ferry's destination; the target string is accepted too), "slip"
## (census on one slip; else every treasure).
func use_working(user: String, slip_id: StringName, target: String, context := {}) -> Dictionary:
	var e := SlipCatalog.entry(slip_id)
	if e.is_empty() or e.kind != SlipCatalog.Kind.WORKING:
		return _refuse("not a working")
	if not is_present(user):
		return _refuse("not on the island")
	var c := case_of(user)
	if c.count(slip_id) <= 0:
		return _refuse("not held")
	var effect: StringName = e.effect
	var params: Dictionary = e.get("params", {})
	var result := {}
	match effect:
		&"ferry":
			var place := StringName(str(context.get("place", target)))
			if place == &"" or not has_visited(user, place):
				return _refuse("not visited")
			result = {"to": place}
		&"recall":
			result = {"to": PIER}
		&"latch":
			visitors[user].latch_until = clock + float(params.get("duration", 180.0))
			result = {"until": visitors[user].latch_until}
		&"mirror":
			visitors[user].mirror_until = clock + float(params.get("duration", 300.0))
			result = {"until": visitors[user].mirror_until}
		&"census":
			result = _census(StringName(str(context.get("slip", ""))))
		&"trace", &"glance", &"lift":
			var check := _check_target(user, target, effect, params, context)
			if not check.is_empty():
				return check
			_spend(user, slip_id)
			result = _targeted(effect, params, user, target, context)
			result.ok = true
			working_used.emit(user, slip_id, target, result)
			return result
		_:
			return _refuse("unknown working")
	_spend(user, slip_id)
	result.ok = true
	working_used.emit(user, slip_id, target, result)
	return result


func _refuse(why: String) -> Dictionary:
	return {"ok": false, "why": why}


## Refusals a targeted working's user could see coming ({} = go ahead).
func _check_target(user: String, target: String, effect: StringName, params: Dictionary, context: Dictionary) -> Dictionary:
	if target == "" or target == user or not is_present(target):
		return _refuse("no target")
	var reach := float(params.get("reach", 0.0))
	if reach > 0.0:
		if not (context.get("user_pos") is Vector3 and context.get("target_pos") is Vector3):
			return _refuse("out of reach")
		var d: float = (context.user_pos as Vector3).distance_to(context.target_pos)
		if d > reach:
			return _refuse("out of reach")
	if effect == &"lift" and in_grace(target):
		return _refuse("grace")
	return {}


## Resolves trace / glance / lift after the slip is spent. A target's armed
## mirror turns it: the effect runs as if the target had used it on the
## user (one bounce only; the mirror is spent).
func _targeted(effect: StringName, params: Dictionary, user: String, target: String, context: Dictionary) -> Dictionary:
	var actor := user
	var victim := target
	var actor_pos: Variant = context.get("user_pos")
	var victim_pos: Variant = context.get("target_pos")
	var mirrored := false
	if float(visitors[target].mirror_until) > clock:
		visitors[target].mirror_until = -1.0
		mirrored = true
		actor = target
		victim = user
		var swap: Variant = actor_pos
		actor_pos = victim_pos
		victim_pos = swap
	var out := {"mirrored": mirrored, "by": actor, "on": victim}
	match effect:
		&"trace":
			var place: StringName = visitors[victim].place
			out.where = victim_pos if victim_pos is Vector3 else place
			out.place = place
			out.until = clock + float(params.get("duration", 90.0))
		&"glance":
			var c := case_of(victim)
			out.slips = c.held(true)
			out.pocketed = c.pockets.size() - c.free_pockets()
			out.loose = c.loose.size()
		&"lift":
			if in_grace(victim):
				out.blocked = "grace"
			elif float(visitors[victim].latch_until) > clock:
				out.blocked = "latched"
			else:
				var ids := case_of(victim).pocketed_ids()
				if ids.is_empty():
					out.blocked = "empty"
				else:
					var taken := ids[_rng.randi_range(0, ids.size() - 1)]
					_move_slip(victim, actor, taken, &"lifted", &"lift")
					out.taken = taken
	return out


## Copies and holdings, for census: one slip, or every treasure.
func _census(slip_id: StringName) -> Dictionary:
	var ids: Array[StringName] = SlipCatalog.ids_of(SlipCatalog.Kind.TREASURE)
	if slip_id != &"" and not SlipCatalog.entry(slip_id).is_empty():
		ids = [slip_id]
	var slips := {}
	for id in ids:
		var holders := 0
		var pocketed := 0
		for v in visitors:
			var c: SlipCase = visitors[v].case
			var n := c.count(id)
			if n > 0:
				holders += 1
			pocketed += c.count(id, true)
		slips[id] = {"copies": int(SlipCatalog.entry(id).copies), "out": int(copies_out.get(id, 0)),
			"pocketed": pocketed, "holders": holders}
	var out := {"slips": slips}
	if slip_id != &"" and slips.has(slip_id):
		out.slip = slip_id
		out.merge(slips[slip_id])
	return out


## Hands a slip from one visitor to another (trade, or a lift). It arrives
## loose, so it must be pocketed to count; copies are unchanged unless the
## receiver's loose overflow dissolves one.
func transfer(from: String, to: String, slip_id: StringName) -> bool:
	if from == to or not is_present(from) or not is_present(to) or case_of(from).count(slip_id) <= 0:
		return false
	_move_slip(from, to, slip_id, &"traded", &"trade")
	return true


## A market swap: `give_id` leaves `visitor`'s case and is spent (its copy
## freed, a loose copy first), and one new `take_id` is made and handed over
## loose. All or nothing: refused with no change if the visitor lacks the
## slip, the island can't make `take_id`, or the island is won. Copies are
## checked before anything moves, so a refused swap never costs a slip.
func trade(visitor: String, give_id: StringName, take_id: StringName, source: StringName) -> bool:
	if give_id == take_id or not is_present(visitor):
		return false
	var c := case_of(visitor)
	if c.count(give_id) <= 0 or not can_make(take_id):
		return false
	c.remove(give_id, true)
	_free_copy(give_id)
	slip_lost.emit(visitor, give_id, &"traded")
	return grant(visitor, take_id, source)


func _move_slip(from: String, to: String, slip_id: StringName, lost_why: StringName, gained_source: StringName) -> void:
	case_of(from).remove(slip_id)
	slip_lost.emit(from, slip_id, lost_why)
	_give_loose(to, slip_id)
	slip_granted.emit(to, slip_id, gained_source)


## Beaten: every loose slip dissolves. Pocketed slips are kept. In arrival
## grace nothing is lost (the grace protects the case).
func yielded(visitor: String) -> void:
	if not is_present(visitor):
		return
	if not in_grace(visitor):
		for id in case_of(visitor).drop_loose():
			_free_copy(id)
			slip_lost.emit(visitor, id, &"yielded")
	visitor_yielded.emit(visitor)


## Death on the island: the case dissolves and the visitor is barred.
## In arrival grace no blow kills: it counts as a yield instead.
func died(visitor: String) -> void:
	if not is_present(visitor):
		return
	if in_grace(visitor):
		yielded(visitor)
		return
	for id in case_of(visitor).drop_all():
		_free_copy(id)
		slip_lost.emit(visitor, id, &"died")
	var v: Dictionary = visitors[visitor]
	v.alive = false
	v.present = false
	barred.append(visitor)
	visitor_died.emit(visitor)
	visitor_barred.emit(visitor)


## Advances the clock and every case's loose timers. Absent visitors'
## cases are frozen (the island keeps them as they left).
func step(delta: float) -> void:
	clock += delta
	for visitor in visitors:
		if not is_present(visitor):
			continue
		for id in case_of(visitor).tick(delta):
			_free_copy(id)
			slip_lost.emit(visitor, id, &"dissolved")


func case_of(visitor: String) -> SlipCase:
	return visitors[visitor].case if visitors.has(visitor) else null


## Total copies of `slip_id` held by `visitor` (loose and pocketed).
func held_by(visitor: String, slip_id: StringName) -> int:
	var c := case_of(visitor)
	return c.count(slip_id) if c else 0


func _give_loose(visitor: String, slip_id: StringName) -> void:
	var evicted := case_of(visitor).add_loose(slip_id)
	if evicted != &"":
		_free_copy(evicted)
		slip_lost.emit(visitor, evicted, &"dissolved")


func _spend(user: String, slip_id: StringName) -> void:
	case_of(user).remove(slip_id, true) # A loose copy first: it would dissolve anyway.
	_free_copy(slip_id)
	slip_lost.emit(user, slip_id, &"spent")


func _free_copy(slip_id: StringName) -> void:
	var n := int(copies_out.get(slip_id, 0)) - 1
	if n > 0:
		copies_out[slip_id] = n
	else:
		copies_out.erase(slip_id)


func _check_win(visitor: String) -> void:
	if winner != "":
		return
	if (case_of(visitor).register_progress().missing as Array).is_empty():
		winner = visitor
		island_won.emit(visitor)


## Plain data (Strings, floats, arrays) for ConfigFile and the network.
func to_dict() -> Dictionary:
	var vs := {}
	for id in visitors:
		var v: Dictionary = visitors[id]
		var seen: Array[String] = []
		for p in v.visited:
			seen.append(String(p))
		vs[id] = {"name": v.name, "case": (v.case as SlipCase).to_dict(), "alive": v.alive,
			"arrived": float(v.arrived), "visited": seen, "present": v.present, "place": String(v.place),
			"latch_until": float(v.latch_until), "mirror_until": float(v.mirror_until)}
	return {"island_id": island_id, "seed": island_seed, "created_unix": created_unix, "clock": clock,
		"winner": winner, "barred": barred.duplicate(), "visitors": vs, "rng_state": _rng.state}


## Copies are recounted from the cases rather than trusted from the file,
## so a hand-edited or older save can never break the copy limits.
static func from_dict(data: Dictionary) -> IslandState:
	var s := IslandState.create(str(data.get("island_id", "")), int(data.get("seed", 0)))
	s.created_unix = int(data.get("created_unix", s.created_unix))
	s.clock = float(data.get("clock", 0.0))
	s.winner = str(data.get("winner", ""))
	for b in data.get("barred", []):
		s.barred.append(str(b))
	if data.has("rng_state"):
		s._rng.state = int(data.rng_state)
	var vs: Dictionary = data.get("visitors", {})
	for id in vs:
		var d: Dictionary = vs[id]
		var seen: Array[StringName] = []
		for p in d.get("visited", []):
			seen.append(StringName(str(p)))
		var c := SlipCase.from_dict(d.get("case", {}))
		s.visitors[str(id)] = {"name": str(d.get("name", id)), "case": c, "alive": bool(d.get("alive", true)),
			"arrived": float(d.get("arrived", 0.0)), "visited": seen, "present": bool(d.get("present", false)),
			"place": StringName(str(d.get("place", PIER))), "latch_until": float(d.get("latch_until", -1.0)),
			"mirror_until": float(d.get("mirror_until", -1.0))}
		var held := c.held()
		for slip in held:
			s.copies_out[slip] = int(s.copies_out.get(slip, 0)) + int(held[slip])
	return s
