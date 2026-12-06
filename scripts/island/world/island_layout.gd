class_name IslandLayout
extends RefCounted
## CONTRACT (main agent; shape and dressing owned by the island-world
## agent). The shape of the Isle of Slips, shared by everything that builds
## on it or moves across it (world, slip sources, beasts, AI rivals), the
## way WorldLayout is for the valley. Pure functions, no nodes.
##
## Top view, -Z is north. Units are metres; sea level is y = 0.
##   south   the pier (where every visitor arrives) on a stone quay, and the
##           town behind it on one flat terrace (TOWN_Y): a main street up to
##           a square with a well and the notice board, the market west of
##           it, the inn east, a few houses and a cross street
##   centre  meadows over low rolling hills, a road north through them, an
##           east road to the cliffs and a west path to the marsh
##   north   the forest: higher hills, dense and dark, beasts at dusk; a path
##           to a shrine in a clearing
##   east    a plateau ending in cliffs over the sea; a ruined watchtower
##   west    a low reed marsh of shallow pools, a fishing hut at the shore
## Land within ~ISLAND_RADIUS; a beach (or the cliffs, or the quay) at the
## shore; past it the seabed falls away to SEA_FLOOR by COAST_RADIUS + 40.
## Visitors can't walk into deep water (the island world rings it with an
## invisible wall at WALL_DEPTH).
##
## The island-world agent may refine every number and add places, but keeps
## these function signatures and the place ids below (others code against
## them). New places go in PLACES too.

const ISLAND_RADIUS := 150.0
const COAST_RADIUS := 165.0
## The seabed far out (and everywhere past SEA_FLOOR_RADIUS).
const SEA_FLOOR := -16.0
const SEA_FLOOR_RADIUS := 205.0
## The town's terrace and the quay along its waterfront.
const TOWN_Y := 1.8
const TOWN_RECT := Rect2(-42.0, 84.0, 84.0, 62.5)
const TOWN_BLEND := 14.0
## The quay's sea edge (a stone wall straight down into the water) along z,
## between -QUAY_HALF and QUAY_HALF in x.
const QUAY_Z := 146.5
const QUAY_HALF := 44.0
## The pier: a timber deck from the quay out over the water (x0, z0, w, d),
## its walking height, and where a visitor stands on arrival.
const PIER_RECT := Rect2(-1.8, 146.0, 3.6, 26.0)
const PIER_Y := 1.8
const ARRIVAL := Vector3(0.0, PIER_Y, 151.0)
## Depth at which the invisible shore wall stands (nobody wades out further).
const WALL_DEPTH := -0.9

## Place id -> {"name": String, "at": Vector3 (ground point), "radius": float}.
## Ferry and recall go to these; rivals plan routes between them. Every "at"
## is walkable (tests/test_island_world.gd).
const PLACES := {
	&"pier": {"name": "The Pier", "at": Vector3(0, 0, 141), "radius": 8.0},
	&"town_square": {"name": "Town Square", "at": Vector3(0, 0, 110), "radius": 14.0},
	&"market": {"name": "The Market", "at": Vector3(-26, 0, 108), "radius": 10.0},
	&"inn": {"name": "The Inn", "at": Vector3(22, 0, 108), "radius": 8.0},
	&"meadow": {"name": "The Meadows", "at": Vector3(0, 0, 40), "radius": 30.0},
	&"forest_edge": {"name": "Forest Edge", "at": Vector3(0, 0, -30), "radius": 18.0},
	&"forest_shrine": {"name": "The Forest Shrine", "at": Vector3(-15, 0, -92), "radius": 10.0},
	&"watchtower": {"name": "The Old Watchtower", "at": Vector3(112, 0, -10), "radius": 10.0},
	&"marsh": {"name": "The Reed Marsh", "at": Vector3(-108, 0, 20), "radius": 20.0},
	&"fishing_hut": {"name": "The Fishing Hut", "at": Vector3(-124, 0, 36), "radius": 8.0},
}

## Roads and paths: polylines (x, z) and a half width. Worn earth in the
## ground, thinned grass, trees kept off; rivals may prefer them.
const ROADS := [
	# Main street from the quay up through the square and north to the forest.
	{"half": 2.2, "points": [Vector2(0, 144), Vector2(0, 124), Vector2(0, 96), Vector2(2, 72), Vector2(-2, 46),
		Vector2(3, 12), Vector2(0, -24)]},
	# The forest path to the shrine.
	{"half": 1.3, "points": [Vector2(0, -24), Vector2(-5, -48), Vector2(-13, -70), Vector2(-15, -84)]},
	# The east road to the watchtower.
	{"half": 1.8, "points": [Vector2(2, 30), Vector2(34, 22), Vector2(68, 8), Vector2(96, -5), Vector2(108, -9)]},
	# The west path to the marsh and the fishing hut.
	{"half": 1.4, "points": [Vector2(-1, 44), Vector2(-34, 38), Vector2(-68, 31), Vector2(-96, 24), Vector2(-118, 32)]},
	# Town: the cross street, and the lanes to the market and the inn.
	{"half": 1.8, "points": [Vector2(-40, 130), Vector2(40, 130)]},
	{"half": 1.6, "points": [Vector2(-10, 108), Vector2(-34, 106)]},
	{"half": 1.6, "points": [Vector2(10, 108), Vector2(30, 108)]},
]

## Building footprints (x, z, w, d): solid, not walkable, kept clear of
## scatter. Kept in step with IslandTown's buildings (it reads them here).
const BUILDINGS := {
	"inn": Rect2(16.0, 113.5, 14.0, 9.0),
	"house_w1": Rect2(-11.0, 133.5, 7.0, 6.0),
	"house_w2": Rect2(-11.0, 121.0, 6.5, 6.0),
	"house_e1": Rect2(4.5, 133.5, 7.0, 6.0),
	"house_e2": Rect2(5.0, 121.5, 6.0, 5.5),
	"house_w3": Rect2(-26.0, 133.5, 8.0, 6.0),
	"house_e3": Rect2(18.0, 133.5, 7.5, 6.0),
	"house_n1": Rect2(-24.0, 88.0, 7.0, 6.0),
	"house_n2": Rect2(16.0, 89.0, 6.5, 6.0),
	"storehouse": Rect2(30.0, 133.0, 7.0, 6.5),
	"shrine": Rect2(-17.5, -101.0, 5.0, 4.0),
	"watchtower": Rect2(115.0, -14.5, 6.0, 6.0),
	"fishing_hut": Rect2(-131.0, 37.5, 5.0, 4.0),
}
## Footprints with a walkable inside (the ruined tower: walls only).
const OPEN_INSIDE := ["watchtower"]
## The town square's paving (x, z, w, d), the well at its centre.
const SQUARE := Rect2(-12.0, 98.0, 24.0, 22.0)
const WELL := Vector2(0.0, 109.0)
const NOTICE_BOARD := Vector3(-7.5, 0.0, 101.0)
## Market stalls: centre (x, z) and the yaw their counters face.
const STALLS := [
	[Vector2(-20.0, 102.5), 0.0], [Vector2(-26.0, 102.5), 0.0], [Vector2(-32.0, 102.5), 0.0],
	[Vector2(-20.0, 113.0), PI], [Vector2(-26.0, 113.0), PI], [Vector2(-32.0, 113.0), PI],
]
## Clearings: centre (x, z), radius. No trees.
const CLEARINGS := [
	[Vector2(-15.0, -94.0), 13.0],
	[Vector2(0.0, -30.0), 7.0],
]
## The forest's southern edge (z) and the marsh's centre and reach.
const FOREST_EDGE_Z := -22.0
const MARSH_CENTRE := Vector2(-112.0, 22.0)
const MARSH_REACH := 46.0

static var _noise: FastNoiseLite
static var _ridge: FastNoiseLite
static var _shore: FastNoiseLite
static var _marsh: FastNoiseLite
static var _flat_cache := {}


## Ground height at (x, z): the land, the beach and the seabed, and the
## pier's deck where it stands over the water (the height a body stands at).
static func height_at(x: float, z: float) -> float:
	var h := land_height(x, z)
	if PIER_RECT.has_point(Vector2(x, z)):
		return maxf(h, PIER_Y)
	return h


## True where a body can stand and walk (land above the waterline, not
## inside a building footprint or a cliff).
static func is_walkable(x: float, z: float) -> bool:
	if PIER_RECT.has_point(Vector2(x, z)):
		return true
	var h := land_height(x, z)
	if h <= -0.3:
		return false
	if in_building(x, z, 0.0, true):
		return false
	# Cliffs: steeper than the character's floor angle (about 50 degrees).
	var s := 0.75
	var dx := land_height(x + s, z) - land_height(x - s, z)
	var dz := land_height(x, z + s) - land_height(x, z - s)
	return Vector2(dx, dz).length() / (2.0 * s) < 1.15


static func place(id: StringName) -> Dictionary:
	return PLACES.get(id, {})


static func place_point(id: StringName) -> Vector3:
	var p: Dictionary = place(id)
	if p.is_empty():
		return Vector3.ZERO
	var at: Vector3 = p.at
	return Vector3(at.x, height_at(at.x, at.z), at.z)


## A walkable ground point within `radius` of `near`, from `rng`.
static func random_walkable(rng: RandomNumberGenerator, near: Vector3, radius: float) -> Vector3:
	for _i in 24:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * radius
		var x := near.x + cos(a) * r
		var z := near.z + sin(a) * r
		if is_walkable(x, z):
			return Vector3(x, height_at(x, z), z)
	return Vector3(near.x, height_at(near.x, near.z), near.z)


# --- The land ---------------------------------------------------------------------------

## Makes the noises (call once before reading heights from worker threads).
static func ensure() -> void:
	if _noise != null:
		return
	_noise = FastNoiseLite.new()
	_noise.seed = 5113
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.011
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 4
	_ridge = FastNoiseLite.new()
	_ridge.seed = 7741
	_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ridge.frequency = 0.017
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge.fractal_octaves = 3
	_shore = FastNoiseLite.new()
	_shore.seed = 313
	_shore.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_shore.frequency = 0.9
	_shore.fractal_octaves = 3
	_marsh = FastNoiseLite.new()
	_marsh.seed = 2207
	_marsh.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_marsh.frequency = 0.06
	_marsh.fractal_octaves = 2
	# The flattened spots read the land at their centres: work them out now,
	# so worker threads only ever read the cache.
	for key: String in FLATS:
		var f: Array = FLATS[key]
		var c: Vector2 = f[0]
		_flat_cache[key] = _interior(c.x, c.y, false)


## Spots levelled to the land at their centre: centre, radius, blend.
const FLATS := {
	"shrine": [Vector2(-15.0, -94.0), 9.0, 7.0],
	"watchtower": [Vector2(114.0, -11.0), 8.0, 6.0],
	"meadow_rise": [Vector2(0.0, 40.0), 6.0, 10.0],
	"forest_edge": [Vector2(0.0, -30.0), 5.0, 6.0],
}


## Distance from the centre to the shoreline at bearing `angle` (radians).
static func shore_radius(angle: float) -> float:
	ensure()
	var a := Vector2(cos(angle), sin(angle))
	var n := _shore.get_noise_2d(a.x * 1.7 + 10.0, a.y * 1.7)
	var r := 148.0 + 8.0 * n
	# The east cliffs stand a little further out, the marsh's shore a little in.
	r += 4.0 * maxf(a.x, 0.0) * (1.0 - absf(a.y))
	return r


## 0..1 how much of the town's terrace (x, z) is on.
static func town_amount(x: float, z: float) -> float:
	var r := TOWN_RECT
	var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
	var dz := maxf(maxf(r.position.y - z, z - QUAY_Z), 0.0)
	var d := Vector2(dx, dz).length()
	return 1.0 - smoothstep(0.0, TOWN_BLEND, d)


## 0..1 how far into the marsh (x, z) is.
static func marsh_amount(x: float, z: float) -> float:
	return 1.0 - smoothstep(MARSH_REACH * 0.55, MARSH_REACH, Vector2(x, z).distance_to(MARSH_CENTRE))


## 0..1 the east plateau (high ground ending in the cliffs).
static func cliff_amount(x: float, z: float) -> float:
	return smoothstep(55.0, 100.0, x) * (1.0 - smoothstep(48.0, 90.0, absf(z + 12.0)))


## 0..1 the forest (north of its edge, thinning into the meadows).
static func forest_amount(x: float, z: float) -> float:
	var n := 0.0
	if _noise:
		n = _noise.get_noise_2d(x * 1.7 + 300.0, z * 1.7)
	var edge := FOREST_EDGE_Z + 9.0 * n
	return smoothstep(edge + 6.0, edge - 10.0, z) * (1.0 - 0.85 * cliff_amount(x, z)) * (1.0 - marsh_amount(x, z))


## The land before the coast, the town and the levelled spots.
static func _interior(x: float, z: float, flats := true) -> float:
	ensure()
	var n := _noise.get_noise_2d(x, z)
	var h := 3.0 + 2.4 * n
	# Northern hills under the forest.
	var north := smoothstep(-12.0, -70.0, z)
	var ridge := _ridge.get_noise_2d(x, z) * 0.5 + 0.5
	h += north * (4.0 + 7.0 * ridge + 2.0 * n)
	# The east plateau.
	var cliff := cliff_amount(x, z)
	h += cliff * (10.0 + 3.0 * n)
	# The marsh: low, with shallow pools (never deeper than wading).
	var marsh := marsh_amount(x, z)
	if marsh > 0.0:
		var m := _marsh.get_noise_2d(x, z)
		var low := 0.32 + 0.4 * m
		if m < -0.25:
			low = lerpf(0.0, -0.24, smoothstep(-0.25, -0.5, m))
		h = lerpf(h, low, marsh)
	if flats:
		for key: String in FLATS:
			var f: Array = FLATS[key]
			var c: Vector2 = f[0]
			var d := Vector2(x, z).distance_to(c)
			var reach: float = f[1] + f[2]
			if d < reach:
				h = lerpf(_flat_cache.get(key, h), h, smoothstep(f[1], reach, d))
	return h


## The raw land height (no pier deck): what the terrain mesh and its
## collider are made from.
static func land_height(x: float, z: float) -> float:
	ensure()
	var r := Vector2(x, z).length()
	if r >= SEA_FLOOR_RADIUS:
		return SEA_FLOOR
	var angle := atan2(z, x)
	var rs := shore_radius(angle)
	var inland := rs - r
	var h := SEA_FLOOR
	if inland > -45.0:
		var land := _interior(x, z)
		# The cliffs drop in a few metres; elsewhere a beach.
		var cliff := cliff_amount(x, z)
		var beach := lerpf(11.0, 3.0, cliff)
		if inland >= beach:
			h = land
		elif inland >= 0.0:
			var t := inland / beach
			h = lerpf(0.0, land, t * t * (3.0 - 2.0 * t) if cliff < 0.5 else t)
		else:
			h = _seabed(-inland)
	# The town's terrace and its quay: a stone wall straight down into the
	# water along the waterfront, the seabed deepening off it.
	var town := town_amount(x, z)
	if town > 0.0:
		h = lerpf(h, TOWN_Y, town)
	if absf(x) < QUAY_HALF + 10.0 and z > QUAY_Z - 14.0:
		var along := 1.0 - smoothstep(QUAY_HALF, QUAY_HALF + 10.0, absf(x))
		var out := z - QUAY_Z
		var quay_h := TOWN_Y
		if out > 0.0:
			if out < 1.0:
				quay_h = lerpf(TOWN_Y, -2.4, out)
			else:
				quay_h = minf(lerpf(-2.4, -5.0, clampf((out - 1.0) / 14.0, 0.0, 1.0)), h)
		h = lerpf(h, quay_h, along * (1.0 - smoothstep(16.0, 30.0, out)))
	return minf(h, _seabed_cap(r))


## The seabed `out` metres past the shoreline.
static func _seabed(out: float) -> float:
	if out < 10.0:
		var t := out / 10.0
		return lerpf(0.0, -2.6, t * (2.0 - t))
	return lerpf(-2.6, SEA_FLOOR, smoothstep(10.0, 48.0, out))


## Far out the seabed is flat at SEA_FLOOR whatever the land does.
static func _seabed_cap(r: float) -> float:
	return lerpf(60.0, SEA_FLOOR, smoothstep(SEA_FLOOR_RADIUS - 20.0, SEA_FLOOR_RADIUS, r))


# --- Shared tests ------------------------------------------------------------------------

## True if (x, z) is within `margin` of a building footprint. With
## `solid_only`, footprints you can walk inside (OPEN_INSIDE) don't count.
static func in_building(x: float, z: float, margin := 0.0, solid_only := false) -> bool:
	var p := Vector2(x, z)
	for id: String in BUILDINGS:
		if solid_only and id in OPEN_INSIDE:
			continue
		if (BUILDINGS[id] as Rect2).grow(margin).has_point(p):
			return true
	return false


## Distance from (x, z) to the nearest road's edge (negative on a road).
static func road_distance(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := INF
	for road: Dictionary in ROADS:
		var pts: Array = road.points
		var half: float = road.half
		for i in pts.size() - 1:
			best = minf(best, segment_distance(p, pts[i], pts[i + 1]) - half)
	return best


## 0..1 how trodden (x, z) is: 1 on a road, fading over a couple of metres.
static func road_amount(x: float, z: float) -> float:
	return 1.0 - smoothstep(-0.6, 1.4, road_distance(x, z))


static func segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## True where trees and big scatter must stay off: buildings, roads, the
## square, the market, clearings, the pier and the quay.
static func keeps_clear(x: float, z: float, margin := 0.0) -> bool:
	if in_building(x, z, margin + 1.0):
		return true
	if road_distance(x, z) < margin + 0.5:
		return true
	var p := Vector2(x, z)
	if SQUARE.grow(margin + 2.0).has_point(p):
		return true
	for c: Array in CLEARINGS:
		if p.distance_to(c[0]) < float(c[1]) + margin:
			return true
	for s: Array in STALLS:
		if p.distance_to(s[0]) < 4.0 + margin:
			return true
	if z > QUAY_Z - 9.0 and absf(x) < QUAY_HALF + 4.0:
		return true
	return false
