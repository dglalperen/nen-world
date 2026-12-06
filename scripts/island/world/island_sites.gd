class_name IslandSites
extends Node3D
## The markers the island's systems build on (the slip spawner fills them):
##   - "slip_site" Marker3Ds, meta "source" (a SlipCatalog.SOURCES id) and
##     "place" (an IslandLayout place id):
##       hidden   in the town's corners and alleys and under the forest
##       felt     buried in the meadows and the marsh
##       sealed   at the shrine and the watchtower
##       market   on the stalls' counters
##       task     on the notice board and at the inn
##       trial    in the shrine's clearing
##       drift    spread over the whole island
##   - "beast_zone" Marker3Ds, meta "place" and "radius": the forest, the
##     marsh, the cliffs.
## Placed from fixed positions and a fixed seed, so every island has the
## same sites (which slip waits where is the spawner's, by the island seed).

const SEED := 6271
## How many of each source (sums to 50).
const COUNTS := {&"hidden": 12, &"felt": 8, &"sealed": 6, &"market": 6, &"task": 5, &"trial": 3, &"drift": 10}

## Fixed hidden spots in town (corners, alleys, under eaves, among cargo).
const TOWN_HIDDEN := [Vector2(0.0, 107.4), Vector2(-12.6, 124.6), Vector2(12.6, 127.6), Vector2(-14.6, 143.6),
	Vector2(29.2, 131.6), Vector2(-36.8, 111.4)]
## Drift anchors spread round the island (jittered a little).
const DRIFT_ANCHORS := [Vector2(-18.0, 30.0), Vector2(26.0, 58.0), Vector2(14.0, -36.0), Vector2(96.0, -26.0),
	Vector2(-92.0, 12.0), Vector2(-116.0, 46.0), Vector2(8.0, 116.0), Vector2(-70.0, 92.0), Vector2(56.0, 14.0), Vector2(-48.0, -40.0)]
## Beast zones: centre (x, z), radius.
const BEASTS := [[Vector2(-42.0, -68.0), 22.0], [Vector2(36.0, -82.0), 22.0], [Vector2(4.0, -122.0), 18.0],
	[Vector2(-104.0, 4.0), 16.0], [Vector2(-92.0, 40.0), 13.0], [Vector2(100.0, -42.0), 15.0]]

var _rng := RandomNumberGenerator.new()
var _count := {}


func _ready() -> void:
	_rng.seed = SEED
	IslandLayout.ensure()
	_hidden()
	_felt()
	_sealed()
	_market()
	_task()
	_trial()
	_drift()
	_beasts()


## A slip site at `at` (y from the ground unless `raised`).
func site(source: StringName, at: Vector3, place := &"", raised := false) -> Marker3D:
	var m := Marker3D.new()
	var n: int = _count.get(source, 0)
	_count[source] = n + 1
	m.name = "Slip_%s_%d" % [source, n]
	m.add_to_group(&"slip_site")
	m.set_meta("source", source)
	m.set_meta("place", place if place != &"" else nearest_place(at))
	var y := at.y if raised else IslandLayout.height_at(at.x, at.z)
	add_child(m)
	m.position = Vector3(at.x, y, at.z)
	return m


## The place id nearest (x, z), measured from each place's edge.
static func nearest_place(at: Vector3) -> StringName:
	var best := &"pier"
	var best_d := INF
	for id: StringName in IslandLayout.PLACES:
		var p: Dictionary = IslandLayout.PLACES[id]
		var c: Vector3 = p.at
		var d := Vector2(at.x - c.x, at.z - c.z).length() - float(p.radius)
		if d < best_d:
			best_d = d
			best = id
	return best


## A walkable, open ground point in `rect` where `accept` holds.
func _find(rect: Rect2, accept: Callable) -> Vector3:
	for _i in 400:
		var x := _rng.randf_range(rect.position.x, rect.end.x)
		var z := _rng.randf_range(rect.position.y, rect.end.y)
		if IslandLayout.is_walkable(x, z) and not IslandLayout.in_building(x, z, 1.0) and accept.call(x, z):
			return Vector3(x, IslandLayout.height_at(x, z), z)
	return Vector3(rect.get_center().x, 0, rect.get_center().y)


func _spread(rect: Rect2, accept: Callable, taken: Array[Vector3], gap: float) -> Vector3:
	for _i in 30:
		var p := _find(rect, accept)
		var ok := true
		for q in taken:
			if q.distance_to(p) < gap:
				ok = false
				break
		if ok:
			taken.append(p)
			return p
	var p := _find(rect, accept)
	taken.append(p)
	return p


func _hidden() -> void:
	for p: Vector2 in TOWN_HIDDEN:
		site(&"hidden", Vector3(p.x, 0, p.y))
	var taken: Array[Vector3] = []
	var forest := func(x: float, z: float) -> bool:
		return IslandLayout.forest_amount(x, z) > 0.65 and not IslandLayout.keeps_clear(x, z, 0.5)
	for i in COUNTS[&"hidden"] - TOWN_HIDDEN.size():
		var p := _spread(Rect2(-90.0, -140.0, 170.0, 105.0), forest, taken, 18.0)
		site(&"hidden", p, &"forest_shrine" if p.z < -70.0 else &"forest_edge")


func _felt() -> void:
	var taken: Array[Vector3] = []
	var meadow := func(x: float, z: float) -> bool:
		return IslandLayout.forest_amount(x, z) < 0.1 and IslandLayout.town_amount(x, z) < 0.05 \
			and IslandLayout.road_distance(x, z) > 2.0 and IslandLayout.marsh_amount(x, z) < 0.1
	for i in 4:
		site(&"felt", _spread(Rect2(-55.0, 8.0, 110.0, 66.0), meadow, taken, 16.0), &"meadow")
	var marsh := func(x: float, z: float) -> bool:
		# On the reed banks, not in the pools (a buried slip wants dry mud).
		return IslandLayout.marsh_amount(x, z) > 0.6 and IslandLayout.road_distance(x, z) > 1.5 \
			and IslandLayout.height_at(x, z) > 0.05
	for i in COUNTS[&"felt"] - 4:
		site(&"felt", _spread(Rect2(-140.0, -10.0, 60.0, 60.0), marsh, taken, 10.0), &"marsh")


func _sealed() -> void:
	var shrine: Vector2 = (IslandLayout.BUILDINGS["shrine"] as Rect2).get_center()
	for off: Vector2 in [Vector2(-3.4, 1.0), Vector2(3.4, 1.0), Vector2(0.0, -3.6)]:
		site(&"sealed", Vector3(shrine.x + off.x, 0, shrine.y + off.y), &"forest_shrine")
	var tower: Vector2 = (IslandLayout.BUILDINGS["watchtower"] as Rect2).get_center()
	for off: Vector2 in [Vector2(0.0, 0.0), Vector2(1.2, -1.2), Vector2(5.4, 2.2)]:
		site(&"sealed", Vector3(tower.x + off.x, 0, tower.y + off.y), &"watchtower")


func _market() -> void:
	for s: Array in IslandLayout.STALLS:
		var p: Vector2 = s[0]
		var xf := Transform3D(Basis(Vector3.UP, s[1]), Vector3(p.x, IslandLayout.TOWN_Y, p.y))
		# On the counter, among the goods.
		site(&"market", xf * Vector3(0.3, 1.0, 0.95), &"market", true)


func _task() -> void:
	var nb := IslandLayout.NOTICE_BOARD
	for x: float in [-0.55, 0.05, 0.6]:
		site(&"task", Vector3(nb.x + x, IslandLayout.TOWN_Y + 1.35, nb.z + 0.12), &"town_square", true)
	var inn: Rect2 = IslandLayout.BUILDINGS["inn"]
	site(&"task", Vector3(inn.position.x + 3.2, 0, inn.position.y - 1.4), &"inn")
	site(&"task", Vector3(inn.position.x + 9.5, 0, inn.position.y - 1.1), &"inn")


func _trial() -> void:
	var shrine: Vector2 = (IslandLayout.BUILDINGS["shrine"] as Rect2).get_center()
	for off: Vector2 in [Vector2(-3.6, 5.2), Vector2(3.6, 5.2), Vector2(0.0, 10.0)]:
		site(&"trial", Vector3(shrine.x + off.x, 0, shrine.y + off.y), &"forest_shrine")


func _drift() -> void:
	for a: Vector2 in DRIFT_ANCHORS:
		var p := IslandLayout.random_walkable(_rng, Vector3(a.x, 0, a.y), 6.0)
		site(&"drift", p)


func _beasts() -> void:
	for i in BEASTS.size():
		var b: Array = BEASTS[i]
		var c: Vector2 = b[0]
		var m := Marker3D.new()
		m.name = "BeastZone_%d" % i
		m.add_to_group(&"beast_zone")
		var at := Vector3(c.x, IslandLayout.height_at(c.x, c.y), c.y)
		m.set_meta("place", nearest_place(at))
		m.set_meta("radius", float(b[1]))
		add_child(m)
		m.position = at
