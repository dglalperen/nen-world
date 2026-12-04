class_name WandererSpawner
extends Node3D
## Brings wandering Nen users (Wanderer) through the valley: none, one or
## two at a time, on a loose schedule. The valley's mood drifts every few
## minutes (empty for a while, a lone traveller, two at once); someone new
## walks in at the tree line between the landmark towers now and then, and
## each moves on when their visit is over. Now and then it is someone you
## met before (WandererLog), coming back.
##
## Never during the onboarding: in the apprenticeship only once Oboro's
## basics are done (the trials beat); in free training once the start
## screen is gone. Off under autotest unless a suite turns `auto` on (other
## suites need a quiet valley); spawn() works regardless.
##
## Multiplayer: the host's spawner runs the schedule; NetWorld sends
## net_list() and a client's spawner shows puppets through net_apply().

signal arrived(w: Wanderer)
signal departed(w: Wanderer)

const MAX_PRESENT := 2
## Seconds between arrival checks, and how long a mood lasts.
const CHECK := Vector2(35.0, 90.0)
const MOOD := Vector2(150.0, 360.0)
## Chance an arrival is someone already met.
const RETURNING := 0.35

@export var auto := true
var wanderers: Array[Wanderer] = []
var rng := RandomNumberGenerator.new()
var record: WandererLog
## How many it wants present in the current mood.
var target := 1
var _next := 0.0
var _mood_left := 0.0
var _next_net_id := 1
var _puppets := {}


func _ready() -> void:
	add_to_group(&"wanderer_spawner")
	rng.randomize()
	record = WandererLog.shared()
	if Progress.autotest:
		auto = false
	_next = rng.randf_range(20.0, 45.0)
	_mood_left = rng.randf_range(MOOD.x, MOOD.y)
	target = _pick_target()


func _pick_target() -> int:
	return WandererIdentity.pick_weighted(rng, [0.25, 0.5, 0.25])


## True if wanderers may be in the valley now (see the class comment).
func allowed() -> bool:
	var scene := get_tree().current_scene
	var d := scene.get_node_or_null(^"Story") as StoryDirector if scene else null
	if d == null:
		return true
	if d.active:
		return d.beat == StoryDirector.Beat.TRIALS
	return d.get_node_or_null(^"StartScreen") == null


func _physics_process(delta: float) -> void:
	_prune()
	if Net.online and not Net.is_host:
		return
	if not allowed():
		for w in wanderers:
			if not w.in_bout:
				w.depart()
		return
	if not auto:
		return
	_mood_left -= delta
	if _mood_left <= 0.0:
		_mood_left = rng.randf_range(MOOD.x, MOOD.y)
		target = _pick_target()
	_next -= delta
	if _next <= 0.0:
		_next = rng.randf_range(CHECK.x, CHECK.y)
		if present() < mini(target, MAX_PRESENT):
			spawn()


## Wanderers here and not on their way out.
func present() -> int:
	var n := 0
	for w in wanderers:
		if w.life != Wanderer.Life.LEAVE:
			n += 1
	return n


func _prune() -> void:
	for i in range(wanderers.size() - 1, -1, -1):
		if not is_instance_valid(wanderers[i]) or wanderers[i].is_queued_for_deletion():
			wanderers.remove_at(i)


## A seed for the next arrival: someone met before (not here now), or new.
func next_seed() -> int:
	if rng.randf() < RETURNING:
		var here := {}
		for w in wanderers:
			here[w.identity.seed] = true
		var known := record.known_seeds()
		var options: Array[int] = []
		for s in known:
			if not here.has(s):
				options.append(s)
		if not options.is_empty():
			return options[rng.randi() % mini(options.size(), 6)]
	return rng.randi() & 0x7fffffff


## Brings one in. `seed_` < 0: next_seed(); `archetype` < 0: by the seed.
## `at` INF: walks in from the tree line; otherwise appears there (tests).
func spawn(seed_ := -1, archetype := -1, at := Vector3.INF, auto_life := true) -> Wanderer:
	var s := seed_ if seed_ >= 0 else next_seed()
	var a := archetype
	if a < 0 and record.knows(s):
		a = WandererIdentity.ARCHETYPE_NAMES.find(String(record.entry(s).get("archetype", "")))
	var id := WandererIdentity.generate(s, a)
	var w := Wanderer.new()
	w.auto_life = auto_life
	w.net_id = _next_net_id
	_next_net_id += 1
	var world := get_world_3d()
	var start := at
	if start == Vector3.INF:
		start = WandererGround.entrance(rng, world)
	w.setup_identity(id, start)
	w.set_meta(&"archetype_forced", a)
	add_child(w)
	w.greeted = record.knows(s)
	wanderers.append(w)
	w.departed.connect(func(gone: Wanderer) -> void: departed.emit(gone))
	if at == Vector3.INF:
		var avoid: Array = []
		for other in wanderers:
			if other != w:
				avoid.append(other.global_position)
		var spot := WandererGround.random_spot(rng, start, avoid, world, [w.get_rid()])
		if spot == Vector3.INF:
			spot = start * 0.7
		w.arrive(start, spot)
	else:
		w.begin_life(Wanderer.Life.PAUSE, 6.0 if auto_life else 1e9)
	print("[wanderer] %s arrives (%s, %s %s, %s, Hatsu %s: %s)" % [id.full_name, id.archetype_name,
		OpponentTier.NAMES[id.level], id.type_name, WandererIdentity.TEMPER_NAMES[id.temper],
		id.design.ability_name if id.design else "-", ", ".join(id.move_names())])
	arrived.emit(w)
	return w


## Sends everyone away at once (no bout interrupted).
func clear_all(now := false) -> void:
	for w in wanderers:
		if now:
			w.queue_free()
		else:
			w.depart()
	if now:
		wanderers.clear()


# --- Multiplayer --------------------------------------------------------------------

## Host: [[net id, seed, archetype, state], ...] for every wanderer here.
func net_list() -> Array:
	var out: Array = []
	for w in wanderers:
		if is_instance_valid(w) and not w.is_queued_for_deletion():
			out.append([w.net_id, w.identity.seed, int(w.get_meta(&"archetype_forced", -1)), w.net_state()])
	return out


## Client: shows the host's wanderers (puppets made from the same seed).
func net_apply(list: Array) -> void:
	var seen := {}
	for entry: Variant in list:
		if not (entry is Array) or (entry as Array).size() < 4:
			continue
		var e: Array = entry
		var nid := int(e[0])
		seen[nid] = true
		var w: Wanderer = _puppets.get(nid)
		if w == null or not is_instance_valid(w):
			var state: PackedFloat32Array = e[3]
			var at := Vector3(state[0], state[1], state[2]) if state.size() >= 3 else Vector3.ZERO
			w = Wanderer.new()
			w.net_puppet = true
			w.net_id = nid
			w.auto_life = false
			w.setup_identity(WandererIdentity.generate(int(e[1]), int(e[2])), at)
			add_child(w)
			_puppets[nid] = w
		w.net_apply(e[3])
	for nid: int in _puppets.keys():
		if not seen.has(nid):
			var gone: Wanderer = _puppets[nid]
			if is_instance_valid(gone):
				gone.queue_free()
			_puppets.erase(nid)


## Client: the session ended, the puppets go.
func net_clear() -> void:
	for nid: int in _puppets:
		if is_instance_valid(_puppets[nid]):
			(_puppets[nid] as Node).queue_free()
	_puppets.clear()
