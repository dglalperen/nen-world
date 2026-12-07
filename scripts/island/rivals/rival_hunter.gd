class_name RivalHunter
extends Node3D
## One AI rival hunter on Fudajima: a visitor exactly like the player, who
## only acts through the island session ("Island": request_pocket,
## request_working, request_visit, report_yield, report_death) and takes
## slips only through SlipSource.can_take / take, so every rule and copy
## limit holds for it as for you.
##
## It runs a throttled loop (THINK_HZ) over a RivalBrain:
##   IDLE    decide: rest if ahead of its pace or hurt, else pick a place
##   TRAVEL  run there along walkable ground (a ferry slip for a long trip)
##   SEARCH  work the place's sources: walk to each, really use the
##           technique it needs (Gyo, En, Ko, Ren) through its own aura,
##           then can_take / take; pocket at once (a greedy one may wait)
##   SEAL    Ko into the fist and a heavy into a sealed source
##   ERRAND  a notice-board task or a shrine trial: hold what it asks (Ren
##           in the circle, a Ryu lean, Zetsu at the named place...) and
##           report it to the source each tick until it grants the slip
##   BEAST   fight a slip beast in reach (hit(damage, by_visitor))
##   MEET    met the player: nod, bargain, or challenge (a real bout)
##   AMBUSH  a hostile rival turning on the player in its near range: the
##           tell (bark, stance, Ren flare or Zetsu), then closing in; the
##           fight itself is a BOUT opened without a bow (attack_state)
##   BOUT    in a bout (the body's own rules); off-screen, an abstract one
##   REST    seiza: ahead of its pace, licking its wounds, or waiting
##   WON / DONE / DEAD
##
## Level of detail: near the player (NEAR_IN) its RivalBody is shown and
## does everything for real; far away (NEAR_OUT) the body is hidden and
## frozen and the hunter moves a simulated point at the same speed, takes
## from the same sources with the techniques it would use, and settles
## fights with RivalStakes. Fights between rivals are real only when both
## are within REAL_FIGHT_RANGE of the player.

signal gone(hunter: RivalHunter)
## It turned on `target` (a visitor id): the tell has begun.
signal ambush_started(target: String)

enum Task { IDLE, TRAVEL, SEARCH, SEAL, BEAST, MEET, BOUT, REST, WON, DONE, DEAD, ERRAND, AMBUSH }
const TASK_NAMES := ["idle", "travel", "search", "seal", "beast", "meet", "bout", "rest", "won", "done", "dead", "errand", "ambush"]
## Tasks it may break off to ambush someone (not a seal blow, a beast, a
## meeting or a bout).
const AMBUSH_FROM := [Task.IDLE, Task.TRAVEL, Task.SEARCH, Task.REST, Task.ERRAND]

## Brain ticks per second (staggered per rival).
const THINK_HZ := 6.0
## Shown and real within NEAR_IN of the player; hidden past NEAR_OUT.
const NEAR_IN := 55.0
const NEAR_OUT := 70.0
## Two rivals fight for real only this close to the player.
const REAL_FIGHT_RANGE := 40.0
## A source counts as in reach to work within TAKE_REACH; its slip is seen
## (remembered for planning) within SOURCE_SIGHT.
const TAKE_REACH := 2.6
const SOURCE_SIGHT := 14.0
## Seconds a technique is held before reaching for the slip (Gyo ramping
## into the eyes, En spreading to the source).
const WORK_SECONDS := 1.4
## Sources belong to a place within its radius plus this.
const PLACE_MARGIN := 10.0
const BEAST_RANGE := 22.0
## A real bout between two rivals is settled after this long (the one worse
## off gives it): their regeneration would otherwise stretch it out.
const RIVAL_BOUT_MAX := 75.0
## An errand given up after need() × this plus ERRAND_SLACK seconds.
const ERRAND_FACTOR := 2.0
const ERRAND_SLACK := 15.0
## The market's own stand-in visitor (SlipSource.MARKET_VISITOR): never a target.
const MARKET_VISITOR := "market"
## Health share needed to take on a beast, and to stay in the fight.
const BEAST_HEALTH := 0.55
const BEAST_FLEE := 0.3
const SPOT_RANGE := 16.0
const MEET_RANGE := 9.0
const SPOT_COOLDOWN := 180.0
## Challenge: how close the player must stay, how long the rival waits, and
## how far is walking away.
const CHALLENGE_STAY := 3.8
const CHALLENGE_WAIT := 6.0
const CHALLENGE_LEAVE := 13.0
## Seconds between working checks.
const WORKING_EVERY := 2.5
## Off-screen health regained per second (share), resting and otherwise.
const REGEN_REST := 0.012
const REGEN := 0.003
## How long a latch / mirror is believed up (the island's default durations).
const LATCH_TIME := 180.0
const MIRROR_TIME := 300.0

## The island session (the Island autoload, or a test's stand-in). Untyped:
## it is reached by its API, so a fake with the same methods serves.
var island = null
var identity: RivalIdentity
var brain: RivalBrain
var body: RivalBody
var visitor_id := ""
var task := Task.IDLE
var task_left := 0.0
## The place it is working or heading for.
var place: StringName = &""
var last_place: StringName = &""
## Simulated position (far) and the route still to run.
var sim_pos := Vector3.ZERO
var path: Array = []
var near := false
## Off: the loop doesn't run by itself (tests call think()).
var auto := true
## Seconds on the hunt this visit (the pace clock) and register slips held at arrival.
var hunting_for := 0.0
var have_at_arrival := 0
## What it believes of others: visitor id -> {"count": int, "t": float}.
var knowledge := {}
## Every take it made this visit (tests and debugging).
var takes: Array[StringName] = []
## Where its hostile side stands toward the player: &"" (nothing), &"tell"
## (barking, squaring up, flaring), &"closing" (running in), &"fighting" (an
## ambush bout), &"cooldown" (fought them or lost them lately).
var attack_state: StringName = &""
## Why it turned (RivalBrain.hostility_of) and how it tells (&"flare" / &"zetsu").
var ambush_reason: StringName = &""
var ambush_style: StringName = &""

var _clock := 0.0
var _think_acc := 0.0
var _working_acc := 0.0
var _lod_acc := 0.0
var _sim_health := 1.0
var _queue: Array = []
var _source: Node
var _work_t := -1.0
var _tried := {}
var _memory := {}
var _pocket_wait := 0.0
## Resting by a slip because it is ahead of its pace: back to the search after.
var _linger := false
var _travel_done := false
var _beast: Node3D
var _beast_clock := 0.0
var _meet_with: Node3D
var _meet_kind: StringName = &""
var _met := {}
var _spotted_at := -INF
var _bout_with: RivalHunter
var _abstract_bout := false
var _player_yielded := false
var _targeted_at := -INF
var _latched_until := -INF
var _mirror_until := -INF
var _rng := RandomNumberGenerator.new()
## The task or trial source it is working, and how long it has.
var _errand: Node
var _errand_left := 0.0
var _errand_travel := false
var _hatsu_shown := false
var _bout_time := 0.0
## A rest spent on its feet (stepping off the boat), not in seiza.
var _standing := false
var _ambush_target: Node3D
var _ambush_bout := false
## Island clock when the current tell ends (kept apart from task_left, which
## any task change overwrites).
var _tell_until := -INF
var _chase_for := 0.0
var _beyond_for := 0.0
## visitor id -> island clock before which it won't ambush them again.
var _cool_until := {}
## visitor id -> when they last yielded (left alone a while after).
var _yielded_at := {}


## Sets who it is, where it starts, which session it talks to and its body
## (null: a body-less hunter, always simulated; the tests use that).
func setup(session, id: RivalIdentity, start: Vector3, body_: RivalBody = null) -> void:
	island = session
	identity = id
	visitor_id = id.visitor_id
	brain = RivalBrain.for_identity(id)
	_rng.seed = id.seed ^ 0x51ed270b
	sim_pos = start
	name = "Hunter_%s" % id.given
	body = body_
	if body:
		body.hunter = self
		body.visitor_id = visitor_id
		body.died_on_island.connect(_on_body_died)
		body.reached.connect(func() -> void: _travel_done = true)
		body.seal_struck.connect(_on_seal_struck)
	_think_acc = float(id.index) / THINK_HZ / 3.0


func _ready() -> void:
	if island == null:
		return
	for pair in [[&"island_won", _on_won], [&"working_used", _on_working_used],
			[&"visitor_yielded", _on_visitor_yielded], [&"visitor_died", _on_visitor_died],
			[&"slip_lost", _on_slip_lost]]:
		if island.has_signal(pair[0]) and not island.is_connected(pair[0], pair[1]):
			island.connect(pair[0], pair[1])
	have_at_arrival = register_have()
	if body:
		_set_near(false)
	if _won_by() != "":
		task = Task.DONE


func _exit_tree() -> void:
	if island == null or not is_instance_valid(island):
		return
	for pair in [[&"island_won", _on_won], [&"working_used", _on_working_used],
			[&"visitor_yielded", _on_visitor_yielded], [&"visitor_died", _on_visitor_died],
			[&"slip_lost", _on_slip_lost]]:
		if island.has_signal(pair[0]) and island.is_connected(pair[0], pair[1]):
			island.disconnect(pair[0], pair[1])


func _physics_process(delta: float) -> void:
	if not auto or task == Task.DEAD:
		return
	_lod_acc += delta
	if _lod_acc >= 0.5:
		_lod_acc = 0.0
		_update_lod()
	_think_acc += delta
	if _think_acc >= 1.0 / THINK_HZ:
		var dt := _think_acc
		_think_acc = 0.0
		think(dt)


# --- Reading the island ------------------------------------------------------------

func _state():
	return island.get(&"state") if island else null


func _case() -> SlipCase:
	var st = _state()
	return st.case_of(visitor_id) if st else null


func _won_by() -> String:
	var st = _state()
	return String(st.winner) if st else ""


func register_have() -> int:
	var c := _case()
	return (c.register_progress().have as Array).size() if c else 0


## Share of the register in its pockets (what Gyo reads off its aura).
func register_fraction() -> float:
	var total := SlipCatalog.register().size()
	return float(register_have()) / float(total) if total > 0 else 0.0


## Its working slips: effect -> slip id (loose ones too: they'd dissolve anyway).
func held_workings() -> Dictionary:
	var out := {}
	var c := _case()
	if c == null:
		return out
	for id: StringName in c.held():
		var e := SlipCatalog.entry(id)
		if not e.is_empty() and e.kind == SlipCatalog.Kind.WORKING:
			out[StringName(e.effect)] = id
	return out


func position_now() -> Vector3:
	return body.global_position if near and body else sim_pos


func health_share() -> float:
	if body:
		return clampf(body.health / maxf(body.max_health, 1.0), 0.0, 1.0)
	return _sim_health


func set_health_share(v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	_sim_health = v
	if body:
		body.health = v * body.max_health


func alive() -> bool:
	return task != Task.DEAD


func in_grace(visitor := "") -> bool:
	return island != null and island.has_method(&"in_grace") and bool(island.in_grace(visitor if visitor != "" else visitor_id))


## In grace: blows can't kill it (RivalBody asks).
func protected() -> bool:
	return in_grace()


## The island's own lethal rule (Island.is_lethal_blow), or the same rule here.
func is_lethal(strike: Strike, result: DamageModel.Result) -> bool:
	if island and island.has_method(&"is_lethal_blow"):
		return bool(island.is_lethal_blow(strike, result))
	return RivalStakes.is_hard_clean(strike, result)


func id_of(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	if node.is_in_group(&"player"):
		return String(island.get(&"local_id")) if island else "you"
	if node is RivalBody:
		return (node as RivalBody).visitor_id
	return ""


## A fight with `who` is allowed: neither is in arrival grace, and it isn't
## dead, won or out of the race.
func fight_allowed(who: Node) -> bool:
	if task in [Task.DEAD, Task.WON, Task.DONE] or in_grace():
		return false
	var other := id_of(who)
	return other == "" or not in_grace(other)


## The player may greet or challenge it now (not while it is turning on them).
func accepts_player() -> bool:
	return task not in [Task.DEAD] and not ambushing()


func _player() -> Node3D:
	return get_tree().get_first_node_in_group(&"player") as Node3D if is_inside_tree() else null


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _hour() -> float:
	return WorldTime.current.hour if WorldTime.current else 12.0


func _bark(key: StringName, force := false) -> void:
	if body and near and not body.dead:
		body.barks.say(key, force)


# --- The loop -----------------------------------------------------------------------

## One brain tick of `dt` seconds.
func think(dt: float) -> void:
	_clock += dt
	if task == Task.DEAD or task == Task.DONE:
		if task == Task.DONE and not near:
			_sim_move(dt)
		return
	if task != Task.WON:
		hunting_for += dt
	_step_pocket(dt)
	if not near:
		_sim_move(dt)
		var regen := REGEN_REST if task == Task.REST else REGEN
		if task != Task.BOUT and task != Task.BEAST:
			set_health_share(health_share() + regen * dt)
		if body:
			body.global_position = sim_pos
	match task:
		Task.IDLE:
			_decide()
		Task.TRAVEL:
			_step_travel()
		Task.SEARCH:
			_step_search(dt)
		Task.SEAL:
			pass # Waiting for the blow (RivalBody.seal_struck).
		Task.ERRAND:
			_step_errand(dt)
		Task.BEAST:
			_step_beast(dt)
		Task.MEET:
			_step_meet(dt)
		Task.BOUT:
			_step_bout(dt)
		Task.AMBUSH:
			_step_ambush(dt)
		Task.REST, Task.WON:
			task_left -= dt
			if task_left <= 0.0 and task == Task.REST:
				if _linger and not _queue.is_empty():
					_set_task(Task.SEARCH, 6.0)
				else:
					_set_task(Task.IDLE)
				_linger = false
	if task in [Task.IDLE, Task.TRAVEL, Task.SEARCH, Task.REST, Task.BOUT]:
		_working_acc += dt
		if _working_acc >= WORKING_EVERY:
			_working_acc = 0.0
			try_working()
	if near:
		_watch_player()
	if attack_state == &"cooldown" and not _cooling(_player_id()):
		attack_state = &""


func _set_task(t: int, seconds := 0.0) -> void:
	task = t as Task
	task_left = seconds
	_standing = false


## What to do next: rest (hurt, or ahead of its pace) or go to the best place.
func _decide() -> void:
	if _won_by() != "":
		_set_task(Task.DONE)
		return
	var c := _case()
	if c == null:
		return
	if health_share() < 0.4:
		_rest(brain.rest_seconds() + 20.0)
		return
	if _ahead_of_pace():
		_rest(brain.rest_seconds())
		return
	var target := brain.choose_place(place_context())
	if target == &"":
		_rest(10.0)
		return
	go_to(target)


## True while it is ahead of its pace (RivalBrain.pace_allows says wait).
func _ahead_of_pace() -> bool:
	return not brain.pace_allows(hunting_for, register_have() - have_at_arrival, SlipCatalog.register().size())


func _missing() -> Array:
	var c := _case()
	return c.register_progress().missing if c else []


## Waits `seconds` standing (a fresh landing: stepping off one after another).
func hold_for(seconds: float) -> void:
	_set_task(Task.REST, seconds)
	_standing = true


func _rest(seconds: float) -> void:
	_standing = false
	_set_task(Task.REST, seconds)
	if body and near:
		body.stop_working()
		body.rest(seconds)


## What the planner needs to choose a place (public for tests).
func place_context() -> Dictionary:
	var c := _case()
	var missing: Array = c.register_progress().missing if c else []
	var kinds := {}
	for id: StringName in missing:
		var k: StringName = SlipCatalog.entry(id).get("source", &"")
		kinds[k] = int(kinds.get(k, 0)) + 1
	var sources: Array = []
	if is_inside_tree():
		for s in get_tree().get_nodes_in_group(&"slip_source"):
			var mem: Dictionary = _memory.get(s.get_instance_id(), {})
			sources.append({"place": s.get(&"place"), "source": s.get(&"source"),
				"slip": mem.get("slip", &""), "available": mem.get("available", true)})
	var visited: Array = []
	var st = _state()
	if st and st.visitors.has(visitor_id):
		visited = st.visitors[visitor_id].get("visited", [])
	return {"at": position_now(), "missing": missing, "missing_kinds": kinds, "sources": sources,
		"hour": _hour(), "health": health_share(), "last": last_place, "visited": visited}


## Heads for `target` (a place id), by ferry if the brain wants one.
func go_to(target: StringName) -> void:
	place = target
	var p := IslandLayout.place(target)
	var centre := IslandLayout.place_point(target)
	var dest := IslandLayout.random_walkable(brain.rng, centre, float(p.get("radius", 8.0)) * 0.5)
	var trip := _flat(position_now(), dest)
	var st = _state()
	var visited: bool = st != null and st.has_method(&"has_visited") and st.has_visited(visitor_id, target)
	if trip > RivalBrain.FERRY_TRIP and visited and held_workings().has(&"ferry"):
		var res := _use(&"ferry", "", {"place": target})
		if res.get("ok", false):
			_bark(&"ferry")
			_after_teleport()
			_arrive_place()
			return
	_travel_to(dest, Task.TRAVEL)


func _travel_to(dest: Vector3, as_task: int) -> void:
	path = route(position_now(), dest)
	_travel_done = false
	_set_task(as_task)
	if body and near:
		body.stop_working()
		body.travel(path)


## A walkable route: straight if the line stays on land, else by way of the
## place whose two legs both do (the meadows usually).
static func route(from: Vector3, to: Vector3) -> Array:
	if _line_walkable(from, to):
		return [to]
	var best := Vector3.INF
	var best_len := INF
	for id: StringName in IslandLayout.PLACES:
		var via := IslandLayout.place_point(id)
		if _line_walkable(from, via) and _line_walkable(via, to):
			var length := _flat(from, via) + _flat(via, to)
			if length < best_len:
				best_len = length
				best = via
	return [best, to] if best != Vector3.INF else [to]


static func _line_walkable(a: Vector3, b: Vector3) -> bool:
	var steps := maxi(1, int(_flat(a, b) / 6.0))
	for i in range(1, steps):
		var p := a.lerp(b, float(i) / float(steps))
		if not IslandLayout.is_walkable(p.x, p.z):
			return false
	return true


## Far: runs the simulated point along the route.
func _sim_move(dt: float) -> void:
	var budget := RivalBrain.RUN_SPEED * dt
	while budget > 0.0 and not path.is_empty() and task in [Task.TRAVEL, Task.SEARCH, Task.MEET, Task.DONE]:
		var target: Vector3 = path[0]
		var to := Vector3(target.x - sim_pos.x, 0.0, target.z - sim_pos.z)
		var d := to.length()
		if d <= budget:
			sim_pos = target
			path.pop_front()
			budget -= d
		else:
			sim_pos += to / d * budget
			budget = 0.0
	sim_pos.y = IslandLayout.height_at(sim_pos.x, sim_pos.z)
	if path.is_empty() and not near:
		_travel_done = true


func _step_travel() -> void:
	if near and body and not body.is_walking() and not _travel_done and body.phase == SparringPartner.Phase.WAITING:
		body.travel(path) # Interrupted (a word, a bow): back on the road.
	if _travel_done:
		_arrive_place()
	elif not near:
		_maybe_beast()


## Reached its place: report it, gather the sources to work, search.
func _arrive_place() -> void:
	_travel_done = false
	path.clear()
	last_place = place
	if island:
		if island.has_method(&"request_visit"):
			island.request_visit(visitor_id, place)
		elif island.has_method(&"visit"):
			island.visit(visitor_id, place)
	if _errand_travel and is_instance_valid(_errand):
		_errand_travel = false
		_set_task(Task.ERRAND)
		return
	_errand_travel = false
	_queue = sources_at(place)
	_source = null
	_work_t = -1.0
	_set_task(Task.SEARCH, RivalBrain.SEARCH_SECONDS * (1.3 if identity.hunt == RivalIdentity.Hunt.SCHOLAR else 1.0))


## Available sources belonging to `p` (by their place id or within its radius), nearest first.
func sources_at(p: StringName) -> Array:
	var out: Array = []
	if not is_inside_tree():
		return out
	var centre := IslandLayout.place_point(p)
	var radius := float(IslandLayout.place(p).get("radius", 8.0)) + PLACE_MARGIN
	var at := position_now()
	for s in get_tree().get_nodes_in_group(&"slip_source"):
		if not (s is Node3D) or not s.has_method(&"available"):
			continue
		var mine: bool = s.get(&"place") == p or _flat((s as Node3D).global_position, centre) <= radius
		if mine:
			out.append(s)
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return _flat(a.global_position, at) < _flat(b.global_position, at))
	return out


# --- Working a place ------------------------------------------------------------------

func _step_search(dt: float) -> void:
	task_left -= dt
	_remember_sources()
	if _source == null or not is_instance_valid(_source):
		_source = null
		while not _queue.is_empty():
			var next: Node = _queue.pop_front()
			if is_instance_valid(next) and next.available() and not _tried.has(_try_key(next)):
				_source = next
				break
		if _source == null:
			if not _maybe_beast() and task_left <= 0.0:
				if body and near:
					body.stop_working()
				_set_task(Task.IDLE)
			return
		_work_t = -1.0
		_approach(_source)
	var src := _source as Node3D
	if not _source.available():
		_source = null
		return
	if _flat(position_now(), src.global_position) > TAKE_REACH:
		if near and body and not body.is_walking() and _work_t < 0.0:
			body.travel([_stand_near(src.global_position)])
		return
	if _work_t < 0.0:
		if _ahead_of_pace() and _source.get(&"slip_id") in _missing():
			# Ahead of its pace: it lingers by the slip a while (anyone
			# quicker may take it first).
			_queue.push_front(_source)
			_source = null
			_linger = true
			_rest(brain.rest_seconds())
			return
		_work_t = 0.0
		if not _begin_work(_source):
			_tried[_try_key(_source)] = true
			_source = null
		return
	_work_t += dt
	if _work_t >= WORK_SECONDS:
		_take(_source, skills_for(_source.get(&"source")))
		_source = null


func _try_key(s: Node) -> String:
	return "%d:%s" % [s.get_instance_id(), String(s.get(&"slip_id"))]


func _approach(s: Node) -> void:
	var at := _stand_near((s as Node3D).global_position)
	if near and body:
		body.travel([at])
	else:
		path = [at]


func _stand_near(point: Vector3) -> Vector3:
	var from := position_now() - point
	from.y = 0.0
	var dir := from.normalized() if from.length() > 0.1 else Vector3.BACK
	# The side facing it first, then round the source until the ground holds
	# (a stall counter, a wall of the watchtower, the water by the pier).
	for i in 8:
		var turned := dir.rotated(Vector3.UP, (PI / 4.0) * ceilf(i / 2.0) * (1.0 if i % 2 == 0 else -1.0))
		var at := point + turned * (TAKE_REACH * 0.6)
		if IslandLayout.is_walkable(at.x, at.z):
			return Vector3(at.x, IslandLayout.height_at(at.x, at.z), at.z)
	return Vector3(point.x, IslandLayout.height_at(point.x, point.z), point.z)


## Raises the technique a source wants, visibly when near. False if it has
## no way to work this kind (no Ko for a seal).
func _begin_work(s: Node) -> bool:
	var kind: StringName = s.get(&"source")
	var can := identity.can
	match kind:
		&"hidden":
			if near and body:
				body.look_with_gyo(WORK_SECONDS + 2.5)
		&"felt":
			if not can.get("en", false):
				return false
			if near and body:
				body.spread_en(WORK_SECONDS + 2.0)
				body.look_with_gyo(WORK_SECONDS + 2.0)
		&"sealed":
			if not can.get("ko", false):
				return false
			_set_task(Task.SEAL)
			if near and body:
				body.strike_seal((s as Node3D).global_position, s)
			else:
				_on_seal_struck(0.8)
			return true
		&"trial", &"task":
			if not s.has_method(&"report"):
				return true # A plain source: can_take / take.
			return _begin_errand(s)
		_:
			if near and body:
				body.look_with_gyo(WORK_SECONDS + 1.0)
	return true


func _on_seal_struck(charge: float) -> void:
	if task != Task.SEAL:
		return
	_set_task(Task.SEARCH, maxf(task_left, 4.0))
	if _source and is_instance_valid(_source):
		var skills := skills_for(&"sealed")
		skills.ko = charge >= 0.15
		skills.ko_charge = charge
		_take(_source, skills)
	_source = null


## The skills dict SlipSource reads. Near: built from the body's live aura
## (the technique must really be up). Far: the techniques it would bring to
## this kind of source, if it has them.
func skills_for(kind: StringName) -> Dictionary:
	if near and body:
		return body.skills_now()
	var can := identity.can
	var out := {"gyo": false, "en": false, "ko": false, "ren": false, "zetsu": false, "in": false,
		"power": identity.power, "ko_charge": 0.0, "en_radius": 0.0, "gyo_strength": 0.0,
		"ryu_bias": 0.0, "shu": 0.0, "visitor": visitor_id, "offer": &""}
	out.gyo = bool(can.get("gyo", false))
	out.gyo_strength = 1.0 if out.gyo else 0.0
	match kind:
		&"felt":
			out.en = bool(can.get("en", false))
			out.en_radius = 6.0 if out.en else 0.0
		&"sealed":
			out.ko = bool(can.get("ko", false))
			out.ko_charge = 0.8 if out.ko else 0.0
		&"trial":
			out.ren = bool(can.get("ren", false))
	return out


func _take(s: Node, skills: Dictionary) -> bool:
	if not is_instance_valid(s) or not s.available():
		return false
	_tried[_try_key(s)] = true
	if s.get(&"source") == &"market" and s.has_method(&"offer_for"):
		skills.offer = s.call(&"offer_for", _case()) # A spare of its own for the stall's slip.
	var slip: StringName = s.get(&"slip_id")
	if not s.can_take(skills) or not s.take(visitor_id, skills):
		return false
	takes.append(slip)
	_bark(&"took_slip")
	_pocket_wait = brain.pocket_delay()
	print("[rival] %s takes %s at %s" % [identity.given, slip, place])
	return true


## Notes what it can see of nearby sources (for planning the next trips).
func _remember_sources() -> void:
	if not is_inside_tree():
		return
	var at := position_now()
	for s in get_tree().get_nodes_in_group(&"slip_source"):
		if s is Node3D and _flat((s as Node3D).global_position, at) <= SOURCE_SIGHT:
			_memory[s.get_instance_id()] = {"slip": s.get(&"slip_id"), "available": s.available(), "t": _clock}


## Loose slips go into pockets promptly (a greedy one may wait a little).
func _step_pocket(dt: float) -> void:
	var c := _case()
	if c == null or c.loose.is_empty() or island == null:
		return
	if _pocket_wait > 0.0:
		_pocket_wait -= dt
		return
	for i in c.loose.size():
		if not island.request_pocket(visitor_id, 0):
			break


# --- Tasks and trials ------------------------------------------------------------------

## Starts working a task or trial source (SlipSource.report each tick).
## False if it is one it can't do (a Shu strike, a Hatsu it can't show).
func _begin_errand(s: Node) -> bool:
	var need := float(s.call(&"need")) if s.has_method(&"need") else 10.0
	if s.get(&"source") == &"trial" and s.get(&"trial") == &"shu":
		return false # A coated stave strike: not something a hunter's brain does yet.
	if s.get(&"source") == &"trial" and s.get(&"trial") == &"ryu" and identity.level < OpponentTier.Level.STEADY:
		return false
	_errand = s
	_errand_left = need * ERRAND_FACTOR + ERRAND_SLACK
	_errand_travel = false
	_hatsu_shown = false
	var where := _errand_place(s)
	if where != &"" and _flat(position_now(), IslandLayout.place_point(where)) > float(IslandLayout.place(where).get("radius", 6.0)) + 3.0:
		# "Sit in Zetsu by the shrine": accept it here, then go and do it there.
		s.call(&"report", visitor_id, skills_for(&"task"), 0.0, position_now())
		_errand_travel = true
		place = where
		var p := IslandLayout.place(where)
		_travel_to(IslandLayout.random_walkable(brain.rng, IslandLayout.place_point(where), float(p.get("radius", 6.0)) * 0.5), Task.TRAVEL)
		return true
	_set_task(Task.ERRAND)
	return true


## The place a task wants it at (&"" when it is done where the source is).
static func _errand_place(s: Node) -> StringName:
	if s.get(&"source") != &"task":
		return &""
	var t: Variant = s.get(&"task")
	if t is Dictionary and (t as Dictionary).get("kind", &"") in [&"zetsu_at", &"ren_at"]:
		return StringName(str((t as Dictionary).get("place", "")))
	return &""


## What the errand asks of it right now: the state it holds (shown on the
## body when near) and the skills it reports.
func _errand_skills(s: Node) -> Dictionary:
	var want: StringName = &"ren"
	if s.get(&"source") == &"trial":
		want = s.get(&"trial")
	else:
		var t: Dictionary = s.get(&"task") if s.get(&"task") is Dictionary else {}
		want = &"zetsu" if t.get("kind", &"") == &"zetsu_at" else (&"ren" if t.get("kind", &"") == &"ren_at" else &"")
	if near and body:
		match want:
			&"ren": body.flare_ren(0.6)
			&"zetsu": body.hold_zetsu(0.6)
			&"ryu": body.hold_lean(0.6)
			&"hatsu":
				if not _hatsu_shown:
					body.aura_view.burst(0.5)
	var skills := skills_for(&"task")
	match want:
		&"ren": skills.ren = true if not (near and body) else skills.ren
		&"zetsu": skills.zetsu = true if not (near and body) else skills.zetsu
		&"ryu":
			if not (near and body):
				skills.ryu_bias = 0.5
		&"hatsu":
			# Each showing counts (the rising edge): show, let go, show again.
			_hatsu_shown = not _hatsu_shown
			skills.hatsu = _hatsu_shown
	return skills


func _step_errand(dt: float) -> void:
	var s := _errand
	_errand_left -= dt
	if s == null or not is_instance_valid(s) or not s.available() or _errand_left <= 0.0:
		_end_errand(s)
		return
	# Stand inside a trial's circle.
	if s.get(&"source") == &"trial" and _flat(position_now(), (s as Node3D).global_position) > 1.6:
		if near and body:
			if not body.is_walking():
				body.travel([(s as Node3D).global_position + Vector3(0.6, 0, 0.6)])
		else:
			sim_pos = (s as Node3D).global_position + Vector3(0.6, 0, 0.6)
		return
	var had := takes.size()
	var slip: StringName = s.get(&"slip_id")
	s.call(&"report", visitor_id, _errand_skills(s), dt, position_now())
	if not s.available() and _won_by() == "":
		if _case() and _case().count(slip) > 0 and takes.size() == had:
			takes.append(slip)
			_bark(&"took_slip")
			_pocket_wait = brain.pocket_delay()
			print("[rival] %s earns %s at %s" % [identity.given, slip, place])
		_end_errand(s)


func _end_errand(s: Node) -> void:
	if s and is_instance_valid(s):
		_tried[_try_key(s)] = true
	_errand = null
	_errand_travel = false
	_source = null
	if body and near:
		body.stop_working()
	if task == Task.ERRAND:
		_set_task(Task.SEARCH, 4.0)


# --- Beasts ---------------------------------------------------------------------------

## Takes on a slip beast in reach if it is willing and fit. True if it did.
func _maybe_beast() -> bool:
	if not is_inside_tree() or health_share() < BEAST_HEALTH or brain.workable(&"beast", health_share()) < 0.35:
		return false
	var at := position_now()
	for b in get_tree().get_nodes_in_group(&"slip_beast"):
		if not (b is Node3D) or not b.has_method(&"hit") or not _beast_alive(b):
			continue
		if _flat((b as Node3D).global_position, at) <= BEAST_RANGE:
			_engage_beast(b as Node3D)
			return true
	return false


static func _beast_alive(b: Node) -> bool:
	if not is_instance_valid(b) or b.is_queued_for_deletion():
		return false
	var h: Variant = b.get(&"health")
	if h != null and float(h) <= 0.0:
		return false
	var d: Variant = b.get(&"defeated_already")
	return d == null or not bool(d)


func _engage_beast(b: Node3D) -> void:
	_beast = b
	_beast_clock = 0.0
	_set_task(Task.BEAST)
	if b.has_signal(&"defeated") and not b.is_connected(&"defeated", _on_beast_defeated):
		b.connect(&"defeated", _on_beast_defeated, CONNECT_ONE_SHOT)
	_bark(&"beast")
	if near and body:
		body.stop_working()
		body.begin_drill(b, _stand_near(b.global_position), 1.3)


func _on_beast_defeated(_a = null, _b = null) -> void:
	_end_beast()


func _end_beast() -> void:
	_beast = null
	if body and body.drilling:
		body.end_drill()
	if task == Task.BEAST:
		_set_task(Task.SEARCH, 6.0)


func _step_beast(dt: float) -> void:
	if _beast == null or not _beast_alive(_beast):
		_end_beast()
		return
	if health_share() < BEAST_FLEE:
		_end_beast()
		_rest(RivalBrain.LICK_WOUNDS)
		return
	_beast_clock -= dt
	if near and body:
		if not body.drilling:
			body.begin_drill(_beast, _stand_near(_beast.global_position), 1.3)
		var from := body.global_position - _beast.global_position
		from.y = 0.0
		body._drill_spot = _beast.global_position + (from.normalized() if from.length() > 0.1 else Vector3.BACK) * 1.3
		if _beast_clock <= 0.0 and body.act == SparringPartner.Act.NONE \
				and _flat(body.global_position, _beast.global_position) < 2.2:
			_beast_clock = _rng.randf_range(0.8, 1.4)
			var moves := [SparringPartner.Move.JAB, SparringPartner.Move.HEAVY, SparringPartner.Move.KICK, SparringPartner.Move.JAB]
			var m: int = moves[_rng.randi() % moves.size()]
			if m == SparringPartner.Move.HEAVY and identity.can.get("ko", false) and _rng.randf() < 0.4:
				body._start_move(m, AuraFlow.Region.TORSO, true)
			else:
				body.throw(m, AuraFlow.Region.TORSO)
	elif _beast_clock <= 0.0:
		_beast_clock = 1.5
		var threat: Variant = _beast.get(&"threat")
		var x := RivalStakes.beast_exchange(identity.power, float(threat) if threat != null else 0.5, _rng)
		_beast.call(&"hit", float(x.damage), visitor_id)
		set_health_share(health_share() - float(x.bite))


# --- Workings -------------------------------------------------------------------------

## Asks the brain whether to spend a working now, and spends it.
func try_working() -> Dictionary:
	var held := held_workings()
	if held.is_empty():
		return {}
	var choice := brain.choose_working(working_context(held))
	if choice.is_empty():
		return {}
	var effect: StringName = choice.effect
	var ctx := {}
	if effect == &"census":
		var c := _case()
		var missing: Array = c.register_progress().missing if c else []
		if not missing.is_empty():
			ctx.slip = missing[0]
	return _use(effect, String(choice.target), ctx)


## What the brain needs to choose a working (public for tests).
func working_context(held := {}) -> Dictionary:
	var near_list: Array = []
	var leader := ""
	var leader_count := -1
	var at := position_now()
	var bodies: Dictionary = island.get(&"bodies") if island and island.get(&"bodies") != null else {}
	for vid: String in bodies:
		if vid == visitor_id or vid == MARKET_VISITOR or not is_instance_valid(bodies[vid]):
			continue
		var k: Dictionary = knowledge.get(vid, {})
		near_list.append({"id": vid, "dist": _flat((bodies[vid] as Node3D).global_position, at),
			"grace": in_grace(vid), "known": int(k.get("count", -1))})
	for vid: String in knowledge:
		if vid != MARKET_VISITOR and int(knowledge[vid].count) > leader_count:
			leader_count = int(knowledge[vid].count)
			leader = vid
	var leader_near := false
	for n: Dictionary in near_list:
		if n.id == leader and float(n.dist) < RivalBrain.GLANCE_REACH:
			leader_near = true
	var opp_health := 0.0
	var in_bout := task == Task.BOUT
	if in_bout and body and body.opponent and is_instance_valid(body.opponent):
		var h := NenTarget.health_of(body.opponent)
		opp_health = h.x / maxf(h.y, 1.0) if h.x >= 0.0 else 0.5
	return {"held": held, "progress": register_fraction(), "mine": register_have(), "in_bout": in_bout,
		"health": health_share(), "opp_health": opp_health, "near": near_list, "leader": leader,
		"leader_count": leader_count, "leader_near": leader_near, "trip": 0.0, "trip_visited": false,
		"latched": _clock < _latched_until, "targeted": _clock - _targeted_at < 180.0,
		"mirror_up": _clock < _mirror_until}


## Spends working `effect` on `target` through the session and acts on the result.
func _use(effect: StringName, target: String, ctx := {}) -> Dictionary:
	var slip: StringName = held_workings().get(effect, &"")
	if slip == &"" or island == null:
		return {}
	var res: Dictionary = island.request_working(visitor_id, slip, target, ctx)
	if not res.get("ok", false):
		return res
	print("[rival] %s uses %s%s" % [identity.given, effect, (" on " + target) if target != "" else ""])
	match effect:
		&"recall":
			_bark(&"recall", true)
			if _ambush_bout or ambushing():
				# Out of its own ambush: the bout simply stops (no bout_ended).
				var pid := _player_id()
				_ambush_bout = false
				_ambush_target = null
				_cool_until[pid] = maxf(float(_cool_until.get(pid, -INF)), _clock + RivalBrain.AMBUSH_COOLDOWN)
				attack_state = &"cooldown"
			if body and body.in_bout:
				body.reset_to(body.global_position, body.facing)
			_after_teleport()
			_rest(RivalBrain.LICK_WOUNDS)
		&"latch":
			_latched_until = _clock + LATCH_TIME
		&"mirror":
			_mirror_until = _clock + MIRROR_TIME
		&"glance":
			var on: String = res.get("on", target)
			if on != visitor_id and on != MARKET_VISITOR:
				knowledge[on] = {"count": _register_count(res.get("slips", {})), "t": _clock}
		&"lift":
			if res.has("taken"):
				_bark(&"lift_done", true)
				_pocket_wait = 0.0
			else:
				_bark(&"lift_failed")
		&"trace":
			var where: Variant = res.get("where")
			if where is Vector3 and task in [Task.IDLE, Task.SEARCH, Task.REST]:
				_travel_to(where as Vector3, Task.TRAVEL)
	return res


static func _register_count(slips: Dictionary) -> int:
	var n := 0
	var register := SlipCatalog.register()
	for id in slips:
		if StringName(str(id)) in register:
			n += 1
	return n


## After a ferry or recall the session moved the registered body: follow it.
func _after_teleport() -> void:
	path.clear()
	if body:
		sim_pos = body.global_position
		if near:
			body.place(body.global_position, body.facing)
			body.aura_view.burst(0.5)


# --- Meeting people ---------------------------------------------------------------------

## Near: notices the player and, now and then, meets them.
func _watch_player() -> void:
	var player := _player()
	if player == null or body == null or body.in_bout or body.talking:
		return
	var d := _flat(player.global_position, body.global_position)
	if d < SPOT_RANGE and _clock - _spotted_at > SPOT_COOLDOWN:
		_spotted_at = _clock
		_bark(&"spot_player", true)
	var pid := id_of(player)
	if task in AMBUSH_FROM and try_ambush(player):
		return
	if d < MEET_RANGE and task in [Task.IDLE, Task.TRAVEL, Task.SEARCH, Task.REST] \
			and _clock - float(_met.get(pid, -INF)) > RivalBrain.ENCOUNTER_COOLDOWN:
		meet(player)


## Decides how to meet `who` (the player or another rival's body) and starts it.
func meet(who: Node3D) -> StringName:
	var other := id_of(who)
	_met[other] = _clock
	var known: Dictionary = knowledge.get(other, {})
	var their_power := -1.0
	if who is RivalBody and (who as RivalBody).identity is RivalIdentity:
		their_power = ((who as RivalBody).identity as RivalIdentity).power
	var kind := brain.encounter({"grace": in_grace() or (other != "" and in_grace(other)),
		"health": health_share(), "their_power": their_power,
		"their_known": int(known.get("count", -1)), "mine": register_have()})
	if not fight_allowed(who) and kind == &"challenge":
		kind = &"nod"
	_meet_with = who
	_meet_kind = kind
	_set_task(Task.MEET, 2.0 if kind != &"challenge" else CHALLENGE_WAIT)
	if body and near:
		body.halt()
		body._face_target_yaw(who.global_position)
		match kind:
			&"nod":
				_bark(&"nod", true)
				body._set_goal({"bow": 0.35})
			&"bargain":
				_bark(&"bargain", true)
			&"challenge":
				_bark(&"challenge", true)
				body.travel([_stand_near(who.global_position)], 2.0)
	return kind


func _step_meet(dt: float) -> void:
	task_left -= dt
	var who := _meet_with
	if who == null or not is_instance_valid(who) or not near or body == null:
		_set_task(Task.IDLE)
		return
	if body.in_bout:
		_set_task(Task.BOUT)
		return
	var d := _flat(who.global_position, body.global_position)
	if _meet_kind == &"nod" and task_left < 1.2:
		body._set_goal({"bow": 0.0})
	if _meet_kind != &"challenge":
		body._face_target_yaw(who.global_position)
		if task_left <= 0.0:
			_resume()
		return
	if d > CHALLENGE_LEAVE:
		_bark(&"challenge_dropped", true)
		_resume()
		return
	if task_left <= 0.0:
		if d <= CHALLENGE_STAY and fight_allowed(who):
			_player_yielded = false
			body.challenge(who)
			_set_task(Task.BOUT)
		else:
			_bark(&"challenge_dropped", true)
			_resume()


## Back to what it was doing (its place still holds its search).
func _resume() -> void:
	if body:
		body._set_goal({"bow": 0.0})
	if place != &"" and not _queue.is_empty():
		_set_task(Task.SEARCH, 6.0)
	else:
		_set_task(Task.IDLE)


## Another rival is close (RivalSpawner checks pairs): meet; a challenge is
## a real bout near the player, an abstract one far from them.
func meet_rival(other: RivalHunter) -> StringName:
	if other == null or not other.alive() or not alive():
		return &""
	var other_body: Node3D = other.body if other.body else null
	var kind: StringName
	_met[other.visitor_id] = _clock
	other._met[visitor_id] = other._clock
	var known: Dictionary = knowledge.get(other.visitor_id, {})
	kind = brain.encounter({"grace": in_grace() or in_grace(other.visitor_id), "health": health_share(),
		"their_power": other.identity.power, "their_known": int(known.get("count", -1)), "mine": register_have()})
	if kind != &"challenge":
		if near and other_body:
			_bark(&"nod" if kind == &"nod" else &"bargain")
		return kind
	var player := _player()
	var real := near and other.near and body and other.body and player != null \
		and _flat(player.global_position, position_now()) < REAL_FIGHT_RANGE \
		and _flat(player.global_position, other.position_now()) < REAL_FIGHT_RANGE
	if real:
		_start_rival_bout(other)
	else:
		resolve_offscreen(other)
	return kind


func _start_rival_bout(other: RivalHunter) -> void:
	_bout_time = 0.0
	other._bout_time = 0.0
	_bout_with = other
	other._bout_with = self
	_abstract_bout = false
	other._abstract_bout = false
	_set_task(Task.BOUT)
	other._set_task(Task.BOUT)
	_bark(&"challenge", true)
	body.start_bout(other.body)
	other.body.start_bout(body)


## Settles a fight with `other` the way a bout would most likely go
## (RivalStakes.resolve): the loser yields (loose slips dissolve) or, rarely,
## dies; both stand there for the bout's length. Returns the resolution.
func resolve_offscreen(other: RivalHunter) -> Dictionary:
	var r := RivalStakes.resolve(identity.power, health_share(), other.identity.power, other.health_share(), _rng,
		identity.hunt == RivalIdentity.Hunt.RUTHLESS, other.identity.hunt == RivalIdentity.Hunt.RUTHLESS)
	var winner: RivalHunter = self if r.a_wins else other
	var loser: RivalHunter = other if r.a_wins else self
	print("[rival] off-screen: %s beats %s%s" % [winner.identity.given, loser.identity.given, " (dies)" if r.loser_dies else ""])
	winner.set_health_share(float(r.winner_health))
	winner._set_task(Task.REST, RivalStakes.OFFSCREEN_BOUT_SECONDS)
	if r.loser_dies:
		loser._die_offscreen()
		if loser.alive():
			loser.set_health_share(0.15) # In grace: the island made it a yield.
			loser._set_task(Task.REST, RivalStakes.OFFSCREEN_BOUT_SECONDS + RivalBrain.LICK_WOUNDS)
	else:
		loser.set_health_share(float(r.loser_health))
		loser._report_yield()
		loser._set_task(Task.REST, RivalStakes.OFFSCREEN_BOUT_SECONDS + RivalBrain.LICK_WOUNDS)
	return r


func _report_yield() -> void:
	if island and island.has_method(&"report_yield"):
		island.report_yield(visitor_id)


func _die_offscreen() -> void:
	if island and island.has_method(&"report_death"):
		island.report_death(visitor_id)
	var st = _state()
	if st and st.has_method(&"is_present") and st.is_present(visitor_id):
		return # Arrival grace turned it into a yield.
	_mark_dead()
	if body:
		body.queue_free()
		body = null



# --- Ambush: the hostile side -----------------------------------------------------------

## True if it means to turn on the player: mid-ambush, or the odds say so
## right now (RivalBrain.should_ambush without the range and sight checks).
## What Gyo reads off its aura (RivalBody._show_reading).
func is_hostile() -> bool:
	if attack_state in [&"tell", &"closing", &"fighting"]:
		return true
	if task in [Task.DEAD, Task.WON, Task.DONE] or not is_inside_tree():
		return false
	var player := _player()
	if player == null:
		return false
	return brain.should_ambush(ambush_context(player, false), true) != &""


## In the tell or closing in (the body asks before a bow-in, and when struck).
func ambushing() -> bool:
	return task == Task.AMBUSH and attack_state in [&"tell", &"closing"]


func _player_id() -> String:
	return String(island.get(&"local_id")) if island and island.get(&"local_id") != null else "you"


func _cooling(visitor: String) -> bool:
	return _clock < float(_cool_until.get(visitor, -INF))


## What RivalBrain.should_ambush weighs, read off the island and `who` (the
## player): their health and AP, their Nen, whether they hide in Zetsu, how
## many register slips they carry (a glance's count, else Gyo weighing the
## case on their aura; Zetsu hides it), the race, grace, cooldown, mercy, the
## distance and (`with_sight`) a clear line of sight. Public for tests.
func ambush_context(who: Node3D, with_sight := true) -> Dictionary:
	var pid := id_of(who)
	var h := NenTarget.health_of(who)
	var their_health := h.x / maxf(h.y, 1.0) if h.x >= 0.0 else 1.0
	var aura := NenTarget.aura_state(who)
	var their_ap := aura.reserve_ratio if aura else 1.0
	var zetsu := aura != null and aura.mode == AuraState.Mode.ZETSU
	var nen: Variant = who.get(&"nen")
	var their_power := -1.0
	if nen is Object and is_instance_valid(nen):
		their_power = IslandSkills.power_of(nen.get(&"progress"))
	var slips := -1
	var st = _state()
	if knowledge.has(pid):
		slips = int(knowledge[pid].count)
	elif not zetsu and st and st.case_of(pid):
		slips = register_carried(st.case_of(pid))
	var best := slips
	for vid: String in knowledge:
		if vid != visitor_id and vid != MARKET_VISITOR:
			best = maxi(best, int(knowledge[vid].count))
	var busy := false
	if body:
		busy = body.talking or body._player_busy(who)
	var dist := _flat(who.global_position, position_now())
	var sight := with_sight
	if with_sight and dist <= brain.aggro_range(zetsu):
		sight = _sees(who)
	return {"health": health_share(), "their_health": their_health, "their_ap": their_ap,
		"their_power": their_power, "their_slips": slips, "mine": register_carried(_case()), "best_other": best,
		"grace": in_grace() or (pid != "" and in_grace(pid)), "cooldown": _cooling(pid),
		"mercy": _clock - float(_yielded_at.get(pid, -INF)) < RivalBrain.MERCY_SECONDS,
		"busy": busy, "dist": dist, "zetsu": zetsu, "sight": sight}


## Distinct register slips in case `c`, loose ones too: what a case weighs
## (and what a yield or a lift would put at stake).
static func register_carried(c: SlipCase) -> int:
	if c == null:
		return 0
	var register := SlipCatalog.register()
	var n := 0
	for id: StringName in c.held():
		if id in register:
			n += 1
	return n


## A clear line from its eyes to `who`'s chest (the world and other bodies
## block it; trees too, which is what makes the forest an ambusher's place).
func _sees(who: Node3D) -> bool:
	if body == null or not near or not body.is_inside_tree():
		return true
	var space := body.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(body.global_position + Vector3.UP * 1.6,
		who.global_position + Vector3.UP * 1.2)
	var skip: Array[RID] = [body.get_rid()]
	if who is CollisionObject3D:
		skip.append((who as CollisionObject3D).get_rid())
	q.exclude = skip
	var hit := space.intersect_ray(q)
	return hit.is_empty() or hit.get("collider") == who


## Turns on `who` if the brain says so. True if the ambush began.
func try_ambush(who: Node3D) -> bool:
	if who == null or not fight_allowed(who):
		return false
	if _mid_ambush(who):
		_rejoin_ambush()
		return true
	var reason := brain.should_ambush(ambush_context(who))
	if reason == &"":
		return false
	begin_ambush(who, reason)
	return true


## The tell: it stops what it was doing, faces `who`, barks why, squares up
## and flares (or snuffs its aura out). It commits after RivalBrain.tell_seconds.
func begin_ambush(who: Node3D, reason: StringName) -> void:
	if _mid_ambush(who):
		_rejoin_ambush()
		return
	var pid := id_of(who)
	if task == Task.ERRAND:
		_end_errand(_errand)
	_ambush_target = who
	ambush_reason = reason
	ambush_style = brain.tell_style()
	_chase_for = 0.0
	_beyond_for = 0.0
	_met[pid] = _clock # No polite meeting on top of it.
	_tell_until = _clock + brain.tell_seconds()
	_set_task(Task.AMBUSH, brain.tell_seconds())
	attack_state = &"tell"
	if body and near:
		if body.drilling:
			body.end_drill()
		body._face_target_yaw(who.global_position)
		body.ambush_tell(ambush_style, task_left)
		_bark(RivalLines.ambush_key(reason), true)
	_toast_ambush(pid)
	print("[rival] %s turns on %s (%s, %s)" % [identity.given, pid, reason, ambush_style])
	ambush_started.emit(pid)


## True if it is already turning on `who` (telling or closing in), even when
## something else took its task meanwhile (a hold, a rest).
func _mid_ambush(who: Node3D) -> bool:
	return attack_state in [&"tell", &"closing"] and _ambush_target == who and is_instance_valid(who)


## Back to the ambush it was already in, where it left off: the same tell
## (only what is left of it), no second bark, toast or ambush_started. One
## ambush is one announcement, however often its task was taken from it.
func _rejoin_ambush() -> void:
	_set_task(Task.AMBUSH, maxf(0.0, _tell_until - _clock) if attack_state == &"tell" else 0.0)
	if attack_state == &"tell" and body and near and not body.dead and not body.in_bout:
		body.halt() # Back up out of whatever took it (a seated rest), squared up.
		body._enter_fight_mode()


## The island HUD says it plainly: this is an ambush, not a bout you agreed to.
func _toast_ambush(pid: String) -> void:
	if pid != _player_id() or not is_inside_tree():
		return
	var hud := get_tree().get_first_node_in_group(&"island_hud")
	if hud and hud.has_method(&"toast"):
		hud.toast(&"", "Ambush", "%s turns on you" % identity.island_name, true)


func _step_ambush(dt: float) -> void:
	var who := _ambush_target
	if who == null or not is_instance_valid(who) or not who.is_inside_tree() or body == null or not near:
		give_up_ambush()
		return
	if body.in_bout and body.phase != SparringPartner.Phase.BOWING_OUT:
		_set_task(Task.BOUT)
		return
	var d := _flat(who.global_position, position_now())
	if attack_state == &"tell":
		task_left -= dt
		body._face_target_yaw(who.global_position)
		if ambush_style == &"zetsu":
			body.hold_zetsu(0.6)
		if task_left > 0.0:
			return
		attack_state = &"closing"
	_chase_for += dt
	_beyond_for = _beyond_for + dt if d > RivalBrain.GIVE_UP_RANGE else 0.0
	if not brain.keeps_chasing(d, _beyond_for, _chase_for) or not fight_allowed(who) or body._player_busy(who):
		give_up_ambush()
		return
	if ambush_style == &"zetsu":
		body.hold_zetsu(0.6) # Dark all the way in.
	if d <= RivalBrain.STRIKE_RANGE:
		strike_now(who)
		return
	body.chase(_stand_near(who.global_position), RivalBrain.CLOSE_SPEED)


## In reach (or struck first): the fight begins, no bow.
func strike_now(who: Node3D) -> void:
	if body == null or body.dead or (body.in_bout and body.phase != SparringPartner.Phase.BOWING_OUT):
		return
	if body.phase == SparringPartner.Phase.BOWING_OUT:
		body.chase(body.global_position) # Drops what is left of the last bout.
	if ambush_style == &"zetsu":
		body.stop_working() # Out of Zetsu: the aura comes back with the blow.
		body.flare_ren(0.4)
	_ambush_bout = true
	_player_yielded = false
	attack_state = &"fighting"
	print("[rival] %s strikes (%s)" % [identity.given, ambush_reason])
	body.ambush(who)
	if body.in_bout:
		_set_task(Task.BOUT)
	else:
		_ambush_bout = false
		give_up_ambush()


## It lets them go: a parting word, then back to the hunt; not again for a while.
func give_up_ambush() -> void:
	var pid := id_of(_ambush_target)
	_ambush_target = null
	_ambush_bout = false
	if pid != "":
		_cool_until[pid] = maxf(float(_cool_until.get(pid, -INF)), _clock + RivalBrain.ESCAPE_COOLDOWN)
	attack_state = &"cooldown" if pid != "" else &""
	if body and near and not body.dead:
		_bark(&"ambush_give_up", true)
		body.stop_working()
		if body.phase == SparringPartner.Phase.BOWING_OUT:
			body.chase(body.global_position)
		body.halt()
		body._leave_fight_mode()
	print("[rival] %s gives up on %s" % [identity.given, pid])
	if task == Task.AMBUSH:
		_resume()


## They ran out of the bout it started: after them, while it still can.
## Gives up at once when they're already too far (a recall, a ferry).
## True if it took the ending in hand.
func _resume_chase(who: Node3D) -> bool:
	if who == null or not is_instance_valid(who) or body == null or body.dead:
		return false
	_ambush_target = who
	var d := _flat(who.global_position, position_now())
	if not near or not brain.keeps_chasing(d, 0.0, _chase_for) or not fight_allowed(who):
		give_up_ambush()
		_set_task(Task.IDLE)
		return true
	attack_state = &"closing"
	_set_task(Task.AMBUSH)
	body.chase(_stand_near(who.global_position), RivalBrain.CLOSE_SPEED)
	return true


## Having beaten someone it ambushed: a lift working on them, if it has one
## and they're in reach (the island refuses a latched or grace-shielded case).
func _lift_after_ambush(who: Node3D) -> void:
	var pid := id_of(who)
	if pid == "" or not held_workings().has(&"lift") or in_grace(pid):
		return
	if _flat(who.global_position, position_now()) > RivalBrain.AMBUSH_LIFT_REACH:
		return
	_use(&"lift", pid)


# --- Bouts ----------------------------------------------------------------------------

func on_bout_started() -> void:
	_bout_time = 0.0
	if task != Task.DEAD:
		_set_task(Task.BOUT)
		if body and body.opponent and body.opponent.is_in_group(&"player"):
			_player_yielded = false
			if _ambush_bout:
				attack_state = &"fighting"


func _step_bout(dt: float) -> void:
	if _abstract_bout or body == null:
		task_left -= dt
		if task_left <= 0.0:
			_set_task(Task.IDLE)
		return
	if not body.in_bout and not body.dead:
		_set_task(Task.IDLE)
		return
	_bout_time += dt
	var other_h := _bout_with
	if other_h and other_h.body and _bout_time > RIVAL_BOUT_MAX \
			and body.phase == SparringPartner.Phase.FIGHTING and other_h.body.phase == SparringPartner.Phase.FIGHTING:
		var mine := health_share()
		var theirs := other_h.health_share()
		(body if mine < theirs else other_h.body)._yield() # The worse off gives it.
	# A rival bout that drifted away from the player is settled off-screen.
	if _bout_with and not near:
		var other := _bout_with
		body.reset_to(body.global_position, body.facing)
		if other.body:
			other.body.reset_to(other.body.global_position, other.body.facing)
		_bout_with = null
		other._bout_with = null
		resolve_offscreen(other)


## The body's bout ended (`outcome` as SparringPartner.bout_ended).
func on_bout_ended(outcome: String, opponent: Node) -> void:
	if task == Task.DEAD:
		return
	var other := _bout_with
	_bout_with = null
	var was_ambush := _ambush_bout
	_ambush_bout = false
	var with_player := opponent != null and is_instance_valid(opponent) and opponent.is_in_group(&"player")
	if with_player:
		# Any fight with them (ambush or challenge): not again for a while.
		_cool_until[id_of(opponent)] = _clock + RivalBrain.AMBUSH_COOLDOWN
		attack_state = &"cooldown"
	if was_ambush and with_player and outcome == "abandoned" and _resume_chase(opponent as Node3D):
		return
	if outcome == "yielded":
		_report_yield()
		if other and other.body and other.body.in_bout:
			other.body.end_bout("stopped")
		_set_task(Task.REST, RivalBrain.LICK_WOUNDS)
		if body:
			body.rest(RivalBrain.LICK_WOUNDS)
		return
	if outcome == "stopped":
		if other and other.body and other.body.in_bout and other.body.phase == SparringPartner.Phase.FIGHTING:
			other.body._yield() # Spent: it gives the bout.
		elif opponent and is_instance_valid(opponent) and opponent.is_in_group(&"player") and not _player_yielded:
			# It beat the player: the player has yielded the bout.
			var pid := id_of(opponent)
			if island and pid != "" and not in_grace(pid):
				island.report_yield(pid)
				if was_ambush:
					_lift_after_ambush(opponent as Node3D)
	_set_task(Task.IDLE)


## The island says someone yielded: if it is the player it is fighting, it
## stops pressing them.
func _on_visitor_yielded(visitor: String) -> void:
	_yielded_at[visitor] = _clock
	if body == null or not body.in_bout or visitor != id_of(body.opponent):
		return
	_player_yielded = true
	if body.phase == SparringPartner.Phase.FIGHTING:
		body.end_bout("stopped")


func _on_body_died() -> void:
	var other := _bout_with
	_bout_with = null
	if island and island.has_method(&"report_death"):
		island.report_death(visitor_id)
	if other and other.body and other.body.in_bout:
		other.body.end_bout("stopped")
	_mark_dead()


func _on_visitor_died(visitor: String) -> void:
	if visitor != visitor_id or task == Task.DEAD:
		return
	_mark_dead()
	if body and not body.dead:
		body.die_on_island()


func _mark_dead() -> void:
	if task == Task.DEAD:
		return
	task = Task.DEAD
	path.clear()
	attack_state = &""
	_ambush_bout = false
	gone.emit(self)


# --- The island's news ------------------------------------------------------------------

func _on_won(visitor: String) -> void:
	if task == Task.DEAD:
		return
	if visitor == visitor_id:
		_bark(&"won_island", true)
		_set_task(Task.WON, 1e9)
		if body and near:
			body.halt()
			body.flare_ren(3.0)
		print("[rival] %s completes the register and wins the island" % identity.given)
	else:
		_bark(&"lost_island", true)
		_set_task(Task.DONE)
		if body and near and not body.in_bout:
			body.halt()


func _on_working_used(_user: String, _slip: StringName, target: String, _result: Dictionary) -> void:
	if target == visitor_id:
		_targeted_at = _clock


func _on_slip_lost(visitor: String, _slip: StringName, why: StringName) -> void:
	if visitor == visitor_id and why == &"dissolved":
		_bark(&"loose_lost")


# --- Level of detail ---------------------------------------------------------------------

func _update_lod() -> void:
	if body == null or body.dead:
		return
	var player := _player()
	if player == null:
		if near:
			_set_near(false)
		return
	var d := _flat(player.global_position, position_now())
	if near and d > NEAR_OUT and not (body.in_bout and body.opponent == player):
		_set_near(false)
	elif not near and d < NEAR_IN:
		_set_near(true)


## Shows the body and hands it the task (near), or hides and freezes it and
## goes on simulated (far).
func _set_near(on: bool) -> void:
	if body == null:
		near = false
		return
	if on:
		near = true
		var at := Vector3(sim_pos.x, IslandLayout.height_at(sim_pos.x, sim_pos.z) + 0.05, sim_pos.z)
		body.visible = true
		body.process_mode = Node.PROCESS_MODE_INHERIT
		body.collision_layer = 1
		body.place(at, body.facing)
		match task:
			Task.TRAVEL:
				if not path.is_empty():
					body.travel(path)
			Task.SEARCH:
				if _source and is_instance_valid(_source):
					body.travel([_stand_near((_source as Node3D).global_position)])
			Task.REST:
				if not _standing:
					body.rest(maxf(task_left, 2.0))
			Task.BEAST:
				if _beast and is_instance_valid(_beast):
					body.begin_drill(_beast, _stand_near(_beast.global_position), 1.3)
	else:
		near = false
		sim_pos = body.global_position
		if task == Task.TRAVEL and body.is_walking():
			path = body._walk_path.duplicate()
		if body.drilling:
			body.end_drill()
		body.stop_working()
		body.halt()
		body.visible = false
		body.process_mode = Node.PROCESS_MODE_DISABLED
		body.collision_layer = 0
