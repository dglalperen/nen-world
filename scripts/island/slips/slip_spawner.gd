class_name SlipSpawner
extends Node3D
## CONTRACT (main agent; implemented by the slip-gameplay agent). Added by
## the island scene after the world is built. Fills every "slip_site"
## marker with a SlipSource (picking slip ids from SlipCatalog by source,
## rarity and Island.state.can_make, seeded by the island seed), refills
## them over time, spawns conjured beasts in "beast_zone" markers and drift
## slips. Does nothing if not on an island.
##
## Markers (from the island-world agent): nodes in group "slip_site" with
## meta "source" (a SlipCatalog.SOURCES id) and "place" (an IslandLayout
## place id); nodes in group "beast_zone" with meta "place" and "radius".
## A slip_site whose source is &"beast" becomes a beast lair (one beast).
##
## Picking: candidates are the catalog entries whose `source` matches, the
## island can still make (state.can_make) and that aren't already waiting
## somewhere else beyond their free copies; weighted by rarity (RARITY_WEIGHT,
## common first). The generator is seeded from the island seed and the
## marker's position, so a resumed island lays its slips out the same way.
## Refills come after REFILL_AFTER × (1 + rarity) seconds, rarer slips slower.

## Pick weight per rarity (common .. legendary).
const RARITY_WEIGHT := [8.0, 4.0, 2.0, 1.0]
## Seconds before a taken source refills: base × (1 + rarity of what it held).
const REFILL_AFTER := 90.0
## Seconds before retrying a source that found nothing it could make.
const RETRY_AFTER := 45.0
## Beasts per zone: 1 + radius / BEAST_PER_M, at most BEAST_MAX.
const BEAST_PER_M := 14.0
const BEAST_MAX := 3
const BEAST_RESPAWN := 150.0
## Drift slips: at most DRIFT_MAX on the wind at once; a new one every
## DRIFT_EVERY s (± a third); an untaken settled one blows away after DRIFT_LINGER.
const DRIFT_MAX := 2
const DRIFT_EVERY := 150.0
const DRIFT_LINGER := 240.0

## The session (null = the "Island" autoload) and catalog (empty = the real
## SlipCatalog): tests inject stand-ins.
var session: Object
var catalog: Array[Dictionary] = []
## Every source made, and every live beast.
var sources: Array[SlipSource] = []
var beasts: Array[SlipBeast] = []

var _rng := RandomNumberGenerator.new()
## Source -> seconds until it refills.
var _refill := {}
var _zones: Array[Dictionary] = []
var _drift_in := 0.0
var _drifts := {}
var _started := false


func _ready() -> void:
	if not _active():
		set_process(false)
		return
	_start.call_deferred()


## Fills the island (deferred so markers added in the same frame are found).
func _start() -> void:
	if _started:
		return
	_started = true
	_rng.seed = _island_seed() ^ 0x51195
	_drift_in = DRIFT_EVERY * 0.3
	for marker in _markers(&"slip_site"):
		var src := StringName(str(marker.get_meta(&"source", &"hidden")))
		var place := StringName(str(marker.get_meta(&"place", &"")))
		if src == &"beast":
			_zones.append({"at": marker.global_position, "radius": 6.0, "place": place, "count": 1, "beasts": [], "wait": 0.0})
			continue
		make_source(src, place, marker.global_transform)
	for marker in _markers(&"beast_zone"):
		var r := float(marker.get_meta(&"radius", 12.0))
		var count := mini(BEAST_MAX, 1 + int(r / BEAST_PER_M))
		_zones.append({"at": marker.global_position, "radius": r, "place": StringName(str(marker.get_meta(&"place", &""))),
			"count": count, "beasts": [], "wait": 0.0})
	for zone in _zones:
		for i in int(zone.count):
			_spawn_beast(zone)


func _markers(group: StringName) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not is_inside_tree():
		return out
	for node in get_tree().get_nodes_in_group(group):
		if node is Node3D:
			out.append(node)
	# Stable order whatever the tree order: by position.
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		var pa := a.global_position
		var pb := b.global_position
		return pa.x < pb.x if not is_equal_approx(pa.x, pb.x) else pa.z < pb.z)
	return out


## Makes a source of `src` at `at` and fills it. Returns it.
func make_source(src: StringName, place: StringName, at: Transform3D) -> SlipSource:
	var s := SlipSource.new()
	s.source = src
	s.place = place
	s.session = session
	if not catalog.is_empty():
		s.catalog = _entry
	var id := pick(src, _site_rng(at.origin))
	s.set_slip(id)
	if src == &"task":
		s.task = SlipSource.TASKS[_site_rng(at.origin + Vector3.ONE).randi() % SlipSource.TASKS.size()]
		if id != &"" and int(_entry(id).get("rarity", 0)) >= 3:
			s.task = SlipSource.ERRANDS_TASK
	s.transform = _local(at)
	add_child(s)
	s.taken.connect(_on_taken.bind(s))
	sources.append(s)
	if id == &"":
		_refill[s] = RETRY_AFTER
	return s


## A generator for one site, from the island seed and where the site is.
func _site_rng(at: Vector3) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_island_seed(), at.snapped(Vector3.ONE * 0.5)])
	return rng


## Picks a slip id for a `src` source with `rng`: matching source, makeable,
## with a free copy not already waiting elsewhere, weighted by rarity.
## &"" if none.
func pick(src: StringName, rng: RandomNumberGenerator) -> StringName:
	var candidates: Array[StringName] = []
	var weights: Array[float] = []
	var total := 0.0
	for e in _all():
		if StringName(str(e.get("source", &""))) != src:
			continue
		var id: StringName = e.id
		if not _can_make(id) or _free_copies(e) <= 0:
			continue
		var w: float = RARITY_WEIGHT[clampi(int(e.get("rarity", 0)), 0, RARITY_WEIGHT.size() - 1)]
		candidates.append(id)
		weights.append(w)
		total += w
	if candidates.is_empty():
		return &""
	var roll := rng.randf() * total
	for i in candidates.size():
		roll -= weights[i]
		if roll <= 0.0:
			return candidates[i]
	return candidates.back()


## Copies of `e` the island could still make, minus those already waiting
## in a source, a beast or on the wind (so two sources never show the same
## last copy).
func _free_copies(e: Dictionary) -> int:
	var id: StringName = e.id
	var out := 0
	var state: Variant = _state()
	if state:
		out = int(state.copies_out.get(id, 0))
	return int(e.get("copies", 1)) - out - waiting(id)


## How many of `id` wait in this spawner's sources and beasts.
func waiting(id: StringName) -> int:
	var n := 0
	for s in sources:
		if is_instance_valid(s) and s.slip_id == id:
			n += 1
	for b in beasts:
		if is_instance_valid(b) and b.mode != SlipBeast.Mode.GONE and b.carried == id:
			n += 1
	return n


func _process(delta: float) -> void:
	for s: SlipSource in _refill.keys():
		if not is_instance_valid(s):
			_refill.erase(s)
			continue
		_refill[s] = float(_refill[s]) - delta
		if float(_refill[s]) <= 0.0:
			_refill.erase(s)
			refill(s)
	for zone in _zones:
		var alive: Array = (zone.beasts as Array).filter(func(b: Variant) -> bool:
			return is_instance_valid(b) and (b as SlipBeast).mode != SlipBeast.Mode.GONE)
		zone.beasts = alive
		if alive.size() < int(zone.count):
			zone.wait = float(zone.wait) - delta
			if float(zone.wait) <= 0.0:
				_spawn_beast(zone)
				zone.wait = BEAST_RESPAWN
	_step_drift(delta)


## Refills a taken (or empty) source with a fresh pick, or retries later.
func refill(s: SlipSource) -> void:
	if s.available():
		return
	var id := pick(s.source, _rng)
	if id == &"":
		_refill[s] = RETRY_AFTER
		return
	s.set_slip(id)


func _on_taken(_visitor: String, slip_id: StringName, s: SlipSource) -> void:
	var r := int(_entry(slip_id).get("rarity", 0))
	_refill[s] = REFILL_AFTER * (1.0 + r) * _rng.randf_range(0.8, 1.25)
	if _drifts.has(s):
		_drifts.erase(s)
		sources.erase(s)
		_refill.erase(s)
		s.queue_free.call_deferred()


func _spawn_beast(zone: Dictionary) -> SlipBeast:
	var id := pick(&"beast", _rng)
	if id == &"":
		zone.wait = RETRY_AFTER
		return null
	var b := SlipBeast.new()
	b.carried = id
	b.session = session
	if not catalog.is_empty():
		b.catalog = _entry
	b.home = zone.at
	b.radius = float(zone.radius)
	var rng := RandomNumberGenerator.new()
	rng.seed = _rng.randi()
	var at := IslandLayout.random_walkable(rng, zone.at, float(zone.radius) * 0.6) + Vector3.UP * SlipBeast.HOVER
	b.transform = _local(Transform3D(Basis.IDENTITY, at))
	add_child(b)
	beasts.append(b)
	(zone.beasts as Array).append(b)
	return b


# --- Drift --------------------------------------------------------------------------------

func _step_drift(delta: float) -> void:
	for s: SlipSource in _drifts.keys():
		if not is_instance_valid(s):
			_drifts.erase(s)
			continue
		if s.settled:
			_drifts[s] = float(_drifts[s]) - delta
			if float(_drifts[s]) <= 0.0:
				# The wind takes it again: it frays away, nothing was made.
				_drifts.erase(s)
				sources.erase(s)
				s._vanish()
				s.queue_free.call_deferred()
	_drift_in -= delta
	if _drift_in > 0.0:
		return
	_drift_in = DRIFT_EVERY * _rng.randf_range(0.67, 1.33)
	if _drifts.size() < DRIFT_MAX:
		spawn_drift()


## Releases one drift slip onto the wind somewhere over the island.
func spawn_drift() -> SlipSource:
	var id := pick(&"drift", _rng)
	if id == &"":
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = _rng.randi()
	var at := IslandLayout.random_walkable(rng, Vector3(0, 0, 20), IslandLayout.ISLAND_RADIUS - 40.0)
	var s := SlipSource.new()
	s.source = &"drift"
	s.place = &""
	s.session = session
	if not catalog.is_empty():
		s.catalog = _entry
	s.set_slip(id)
	s.transform = _local(Transform3D(Basis.IDENTITY, at + Vector3.UP * 5.0))
	add_child(s)
	s.taken.connect(_on_taken.bind(s))
	sources.append(s)
	_drifts[s] = DRIFT_LINGER
	return s


# --- Helpers ------------------------------------------------------------------------------

## A world transform in this node's space (children are placed before they
## enter the tree, so their _ready sees where they stand).
func _local(at: Transform3D) -> Transform3D:
	return (global_transform.affine_inverse() if is_inside_tree() else Transform3D.IDENTITY) * at


func _all() -> Array[Dictionary]:
	return catalog if not catalog.is_empty() else SlipCatalog.all()


func _entry(id: StringName) -> Dictionary:
	if catalog.is_empty():
		return SlipCatalog.entry(id)
	for e in catalog:
		if e.id == id:
			return e
	return {}


func _island() -> Object:
	if session:
		return session
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"Island") if tree else null


func _state() -> Variant:
	var island := _island()
	return island.get(&"state") if island else null


func _active() -> bool:
	var island := _island()
	return island != null and bool(island.get(&"active")) and _state() != null


func _can_make(id: StringName) -> bool:
	var state: Variant = _state()
	return state != null and state.can_make(id)


func _island_seed() -> int:
	var state: Variant = _state()
	return int(state.island_seed) if state else 0
