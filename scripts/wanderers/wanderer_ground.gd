class_name WandererGround
extends RefCounted
## Where wanderers may go: open valley floor off every WorldLayout footprint
## (with a margin), inside the tree line, clear of the landmark towers; the
## ways in and out between the towers at the tree line; straight routes
## that keep off footprints (with one dog-leg if needed). With a World3D the
## spot and the route are also checked against what is actually standing
## there (rocks, trunks): a sphere the size of a body swept along the way.

## Spots are this far from the centre (m).
const INNER := 9.0
const OUTER := 32.0
## The ways in and out: at the tree line, between two landmark towers.
const ENTRY_RADIUS := 38.0
const MARGIN := 2.6
const BODY := 0.4


## True if (x, z) is open floor a wanderer may stand on (not on a
## footprint, nor in the water or on one of the valley's training sites:
## those they only walk to on purpose, see TrainingSpots).
static func open(x: float, z: float, margin := MARGIN) -> bool:
	var r := Vector2(x, z).length()
	if r > ENTRY_RADIUS + 1.0 or WorldLayout.blocked(x, z, margin):
		return false
	if WorldSites.in_water(x, z):
		return false
	var p := Vector2(x, z)
	for rect: Rect2 in _sites():
		if rect.grow(margin * 0.5).has_point(p):
			return false
	return true


static var _site_rects: Array = []


static func _sites() -> Array:
	if _site_rects.is_empty():
		_site_rects = WorldSites.rects().values()
	return _site_rects


## True if the straight way a..b stays on open floor.
static func clear_line(a: Vector3, b: Vector3, margin := 1.0) -> bool:
	var d := Vector2(b.x - a.x, b.z - a.z)
	var steps := maxi(1, ceili(d.length() / 0.5))
	for i in range(1, steps + 1):
		var p := a.lerp(b, float(i) / steps)
		# The first stretch may still be near whatever it stood beside.
		if Vector2(p.x - a.x, p.z - a.z).length() < 1.6:
			continue
		if not open(p.x, p.z, margin):
			return false
	return true


## True if nothing solid stands at `at` (a body-sized sphere at chest height).
static func standing_clear(world: World3D, at: Vector3, exclude: Array[RID] = []) -> bool:
	if world == null:
		return true
	var shape := SphereShape3D.new()
	shape.radius = 0.55
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(), at + Vector3.UP * 0.95)
	q.collision_mask = 1
	q.exclude = exclude
	return world.direct_space_state.intersect_shape(q, 1).is_empty()


## True if a body can be swept from a to b without touching anything solid.
static func sweep_clear(world: World3D, a: Vector3, b: Vector3, exclude: Array[RID] = []) -> bool:
	if world == null:
		return true
	var shape := SphereShape3D.new()
	shape.radius = BODY
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(), a + Vector3.UP * 0.95)
	q.motion = Vector3(b.x - a.x, 0.0, b.z - a.z)
	q.collision_mask = 1
	q.exclude = exclude
	var hit := world.direct_space_state.cast_motion(q)
	return hit.size() < 2 or hit[0] >= 0.999


## A random open spot, at least 5 m from each of `avoid`, reachable from
## `from` (straight or with one dog-leg). INF vector if none was found.
static func random_spot(rng: RandomNumberGenerator, from: Vector3, avoid: Array = [], world: World3D = null,
		exclude: Array[RID] = []) -> Vector3:
	for attempt in 60:
		var angle := rng.randf() * TAU
		var r := sqrt(rng.randf_range(INNER * INNER, OUTER * OUTER))
		var p := Vector3(cos(angle) * r, 0.0, sin(angle) * r)
		if not open(p.x, p.z):
			continue
		var far := true
		for other: Vector3 in avoid:
			if Vector2(other.x - p.x, other.z - p.z).length() < 5.0:
				far = false
				break
		if not far or from.distance_to(p) < 4.0:
			continue
		if not standing_clear(world, p, exclude):
			continue
		if route(from, p, world, exclude).is_empty():
			continue
		return p
	return Vector3.INF


## Waypoints from `from` to `to` (the last is `to`), or [] if no way was found.
static func route(from: Vector3, to: Vector3, world: World3D = null, exclude: Array[RID] = []) -> Array[Vector3]:
	if clear_line(from, to) and sweep_clear(world, from, to, exclude):
		return [to]
	var mid := (from + to) * 0.5
	var side := Vector3(to.z - from.z, 0.0, from.x - to.x).normalized()
	for k in [4.0, -4.0, 8.0, -8.0, 12.0, -12.0]:
		var via := mid + side * float(k)
		if open(via.x, via.z) and clear_line(from, via) and clear_line(via, to) \
				and sweep_clear(world, from, via, exclude) and sweep_clear(world, via, to, exclude):
			return [via, to]
	return []


## The ways into the valley: between each pair of landmark towers, at the tree line.
static func entrances() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for k in 12:
		var angle := deg_to_rad(15.0 + 30.0 * k)
		var p := Vector3(cos(angle), 0.0, sin(angle)) * ENTRY_RADIUS
		if open(p.x, p.z, 1.5):
			out.append(p)
	return out


## A way in that leads straight into open floor (random among the clear ones).
static func entrance(rng: RandomNumberGenerator, world: World3D = null, exclude: Array[RID] = []) -> Vector3:
	var list := entrances()
	var order := range(list.size())
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: int = order[i]
		order[i] = order[j]
		order[j] = t
	for i: int in order:
		var p: Vector3 = list[i]
		var inward := p * (OUTER - 4.0) / ENTRY_RADIUS
		if clear_line(p, inward) and standing_clear(world, p, exclude) and sweep_clear(world, p, inward, exclude):
			return p
	return list[0] if not list.is_empty() else Vector3(0, 0, OUTER)


## The way out nearest `from` (by angle), clear of what stands there.
static func nearest_exit(from: Vector3, world: World3D = null, exclude: Array[RID] = []) -> Vector3:
	var best := Vector3.INF
	var best_d := INF
	for p in entrances():
		var d := Vector2(p.x - from.x, p.z - from.z).length()
		if d < best_d and standing_clear(world, p, exclude):
			best = p
			best_d = d
	return best if best != Vector3.INF else from.normalized() * ENTRY_RADIUS
