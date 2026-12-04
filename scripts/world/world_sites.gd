class_name WorldSites
## The valley's quiet places, outside the gameplay footprints: the training
## spots, the waterfall with its pool, the stream that runs from it down the
## west side to a pond, and the stepping-stone trails that lead to them.
## Static data, shared by the scatterers (grass, trees, rocks keep off it),
## the ground (worn earth, wet banks, stream bed) and the builders.
##
## Top view (-Z is north):
##   north-west  (-36, -36)  the waterfall: a rock outcrop, a pool at its foot
##   west        x = -28..-32  the stream, winding south to the pond (-27, 5)
##   west        (-26, 13)  the meditation stone, facing the pass at sunset
##   south-west  (-16, 18)  the candle shrine (leaf bowls and a candle row)
##   east        (27, -9)  the boulder yard, past the ramps
## Nothing here overlaps WorldLayout.FOOTPRINTS (tests/test_world_time.gd).

const MEDITATION := Vector3(-26.0, 0.0, 13.0)
const SHRINE := Vector3(-16.5, 0.0, 18.0)
const BOULDERS := Vector3(27.5, 0.0, -9.0)
## The rock outcrop the water falls from (its foot, on the valley floor), and
## the direction the falling water faces (toward the valley).
const FALLS := Vector3(-37.4, 0.0, -37.4)
const FALLS_FACING := Vector3(0.7071, 0.0, 0.7071)
const FALLS_HEIGHT := 5.6
## Where a trainee stands under the falling water.
const FALLS_STAND := Vector3(-35.78, 0.0, -35.78)
const POOL := Vector2(-35.0, -35.0)
const POOL_RADIUS := 3.4
const POND := Vector2(-27.2, 4.6)
const POND_RADIUS := 2.6
## Water surface height in the pool, the stream and the pond.
const WATER_Y := 0.16

## The stream's centre line from the pool to the pond, and its half width at
## each point.
const STREAM := [
	Vector2(-33.2, -32.6), Vector2(-31.8, -28.6), Vector2(-31.1, -24.0), Vector2(-31.9, -19.6),
	Vector2(-31.0, -15.0), Vector2(-29.2, -10.6), Vector2(-28.4, -6.2), Vector2(-28.9, -1.8),
	Vector2(-27.9, 2.4),
]
const STREAM_WIDTH := [0.75, 0.62, 0.55, 0.6, 0.55, 0.62, 0.55, 0.6, 0.7]

## Stepping-stone trails from the trodden paths: polylines (x, z).
const TRAILS := [
	# From the south path, west past the shrine to the meditation stone and the pond.
	[Vector2(0.0, 16.4), Vector2(-6.0, 16.2), Vector2(-12.4, 16.6), Vector2(-15.0, 16.2),
		Vector2(-19.5, 15.4), Vector2(-23.4, 14.0), Vector2(-25.0, 11.0), Vector2(-25.8, 7.6)],
	# Up the stream's east bank to the waterfall.
	[Vector2(-24.4, 4.4), Vector2(-25.4, -1.8), Vector2(-25.8, -7.0), Vector2(-27.0, -12.0),
		Vector2(-28.4, -18.0), Vector2(-29.0, -24.0), Vector2(-30.0, -29.0), Vector2(-31.6, -31.2)],
	# From between the ramps and the dojo east to the boulders.
	[Vector2(5.8, -1.0), Vector2(11.0, -1.4), Vector2(16.0, -1.2), Vector2(21.5, -1.8),
		Vector2(24.6, -4.2), Vector2(26.4, -6.6)],
]

## Round clearings of worn ground (centre x, z, radius): the spots' pads.
const PADS := [
	[Vector2(-26.0, 13.0), 3.4],   # meditation stone and its raked gravel
	[Vector2(-16.5, 18.0), 3.2],   # candle shrine
	[Vector2(27.5, -9.0), 5.2],    # boulder yard
]


## Distance from (x, z) to the stream's centre line, and the half width there.
static func stream_distance(x: float, z: float) -> Vector2:
	var p := Vector2(x, z)
	var best := INF
	var width := 0.6
	for i in STREAM.size() - 1:
		var a: Vector2 = STREAM[i]
		var b: Vector2 = STREAM[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
			width = lerpf(STREAM_WIDTH[i], STREAM_WIDTH[i + 1], t)
	return Vector2(best, width)


## 0..1 how far under open water (x, z) is (pool, stream, pond).
static func water_amount(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var w := 1.0 - smoothstep(POOL_RADIUS - 0.4, POOL_RADIUS, p.distance_to(POOL))
	w = maxf(w, 1.0 - smoothstep(POND_RADIUS - 0.35, POND_RADIUS, p.distance_to(POND)))
	if _near_stream(p, 3.0):
		var s := stream_distance(x, z)
		w = maxf(w, 1.0 - smoothstep(s.y - 0.15, s.y + 0.05, s.x))
	return w


## True if (x, z) is in open water (the player wades).
static func in_water(x: float, z: float) -> bool:
	return water_amount(x, z) > 0.5


## 0..1 how damp the ground is near the water (banks, spray), 1 at the edge.
static func bank_amount(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var b := 1.0 - smoothstep(POOL_RADIUS, POOL_RADIUS + 2.6, p.distance_to(POOL))
	b = maxf(b, 1.0 - smoothstep(POND_RADIUS, POND_RADIUS + 1.6, p.distance_to(POND)))
	if _near_stream(p, 4.0):
		var s := stream_distance(x, z)
		b = maxf(b, 1.0 - smoothstep(s.y, s.y + 1.3, s.x))
	return b


## 0..1 trodden earth: the pads and the trails.
static func wear_amount(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var w := 0.0
	for pad: Array in PADS:
		w = maxf(w, 1.0 - smoothstep(pad[1] - 1.4, pad[1], p.distance_to(pad[0])))
	for trail: Array in TRAILS:
		w = maxf(w, 0.55 * (1.0 - smoothstep(0.35, 0.95, _polyline_distance(p, trail))))
	return w


## 0..1 how bare of grass (x, z) must be (water, banks, the pads; trails thin it).
static func grass_clear(x: float, z: float) -> float:
	var p := Vector2(x, z)
	if not _bounds().grow(3.0).has_point(p):
		return 0.0
	var c := 0.0
	for pad: Array in PADS:
		c = maxf(c, 1.0 - smoothstep(pad[1] - 0.6, pad[1] + 0.6, p.distance_to(pad[0])))
	c = maxf(c, 1.0 - smoothstep(POOL_RADIUS + 0.6, POOL_RADIUS + 1.8, p.distance_to(POOL)))
	c = maxf(c, 1.0 - smoothstep(POND_RADIUS + 0.4, POND_RADIUS + 1.4, p.distance_to(POND)))
	if _near_stream(p, 4.0):
		var s := stream_distance(x, z)
		c = maxf(c, 1.0 - smoothstep(s.y + 0.55, s.y + 1.5, s.x))
	for trail: Array in TRAILS:
		c = maxf(c, 0.35 * (1.0 - smoothstep(0.3, 0.8, _polyline_distance(p, trail))))
	return c


## True if solid scatter (trees, rocks, bushes) must keep off (x, z):
## within `margin` metres of a pad, the water or the outcrop.
static func keeps_clear(x: float, z: float, margin := 0.0) -> bool:
	var p := Vector2(x, z)
	if not _bounds().grow(margin + 4.0).has_point(p):
		return false
	for pad: Array in PADS:
		if p.distance_to(pad[0]) < pad[1] + margin:
			return true
	# The pool, with room round it to stand and watch the falls.
	if p.distance_to(POOL) < POOL_RADIUS + 3.0 + margin or p.distance_to(POND) < POND_RADIUS + 0.8 + margin:
		return true
	if p.distance_to(Vector2(FALLS.x, FALLS.z)) < 6.5 + margin:
		return true
	if _near_stream(p, margin + 3.0):
		var s := stream_distance(x, z)
		if s.x < s.y + 0.9 + margin:
			return true
	for trail: Array in TRAILS:
		if _polyline_distance(p, trail) < 0.5 + margin * 0.5:
			return true
	return false


## Every site on the XZ plane (for tests): name -> Rect2.
static func rects() -> Dictionary:
	var out := {}
	out["meditation"] = Rect2(MEDITATION.x - 2.2, MEDITATION.z - 2.2, 4.4, 4.4)
	out["shrine"] = Rect2(SHRINE.x - 2.4, SHRINE.z - 2.0, 4.8, 4.0)
	out["boulders"] = Rect2(BOULDERS.x - 4.5, BOULDERS.z - 4.5, 9.0, 9.0)
	out["falls"] = Rect2(FALLS.x - 5.0, FALLS.z - 5.0, 10.0, 10.0)
	out["pool"] = Rect2(POOL.x - POOL_RADIUS, POOL.y - POOL_RADIUS, POOL_RADIUS * 2.0, POOL_RADIUS * 2.0)
	out["pond"] = Rect2(POND.x - POND_RADIUS, POND.y - POND_RADIUS, POND_RADIUS * 2.0, POND_RADIUS * 2.0)
	return out


static var _bounds_cache := Rect2()


static func _bounds() -> Rect2:
	if _bounds_cache.size == Vector2.ZERO:
		var r := Rect2(Vector2(FALLS.x, FALLS.z), Vector2.ZERO)
		for pad: Array in PADS:
			r = r.merge(Rect2(pad[0] - Vector2.ONE * pad[1], Vector2.ONE * pad[1] * 2.0))
		for p: Vector2 in STREAM:
			r = r.expand(p)
		for trail: Array in TRAILS:
			for p: Vector2 in trail:
				r = r.expand(p)
		r = r.expand(POOL - Vector2.ONE * POOL_RADIUS).expand(POOL + Vector2.ONE * POOL_RADIUS)
		_bounds_cache = r.grow(2.0)
	return _bounds_cache


static func _near_stream(p: Vector2, margin: float) -> bool:
	return p.x > -34.5 - margin and p.x < -27.0 + margin and p.y > -34.0 - margin and p.y < 3.5 + margin


static func _polyline_distance(p: Vector2, line: Array) -> float:
	var best := INF
	for i in line.size() - 1:
		var a: Vector2 = line[i]
		var b: Vector2 = line[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


# --- Ground mask -----------------------------------------------------------------

## The ground mask covers this square (x, z, size).
const MASK_RECT := Rect2(-48.0, -48.0, 96.0, 96.0)
const MASK_SIZE := 384
static var _mask: ImageTexture


## R: worn earth, G: damp bank, B: stream bed (under water). For the ground
## shader (terrain_ground.gdshader's site_mask). Baked once, on worker threads.
static func mask_texture() -> ImageTexture:
	if _mask:
		return _mask
	# The same every launch: kept in GenCache (keyed by this script).
	var baked := GenCache.get_or_make("site_mask", PackedStringArray(["res://scripts/world/world_sites.gd",
			"res://scripts/world/world_layout.gd"]), func() -> Dictionary: return {"image": GenCache.pack_image(_bake_mask())})
	_mask = ImageTexture.create_from_image(GenCache.unpack_image(baked.image))
	return _mask


static func _bake_mask() -> Image:
	var n := MASK_SIZE
	var cell := MASK_RECT.size.x / n
	var rows: Array = []
	rows.resize(n)
	var bounds := _bounds().grow(2.0)
	var task := WorkerThreadPool.add_group_task(func(j: int) -> void:
		var row := PackedByteArray()
		row.resize(n * 4)
		var z := MASK_RECT.position.y + (j + 0.5) * cell
		for i in n:
			var x := MASK_RECT.position.x + (i + 0.5) * cell
			if not bounds.has_point(Vector2(x, z)):
				continue
			row[i * 4] = int(clampf(wear_amount(x, z), 0.0, 1.0) * 255.0)
			row[i * 4 + 1] = int(clampf(bank_amount(x, z), 0.0, 1.0) * 255.0)
			row[i * 4 + 2] = int(clampf(water_amount(x, z), 0.0, 1.0) * 255.0)
			row[i * 4 + 3] = 255
		rows[j] = row, n)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var data := PackedByteArray()
	for j in n:
		data.append_array(rows[j])
	return Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, data)
