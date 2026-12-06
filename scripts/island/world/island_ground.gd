class_name IslandGround
extends Node3D
## The island's land: hills, beaches, the cliffs, the marsh and the seabed,
## shaped by IslandLayout.land_height and drawn with the valley's layered
## ground material (shaders/terrain_ground.gdshader), fed the island's own
## height map and a site mask (worn earth on the roads, the forest floor and
## the beaches, damp ground by the water, dark silt under it).
##
## Visuals: square chunks over the whole height grid, each in two levels of
## detail (1 m cells near, 4 m cells far) with a skirt along every edge, so
## the two never show a crack where they meet. Collision: one height map
## collider on the same 1 m grid. An invisible wall stands where the water
## gets deep (IslandLayout.WALL_DEPTH) and along the quay edge, leaving the
## pier open; the pier's own sides are walled by the town.
##
## The heights, the mask and the far-shadow map are the same every launch:
## kept in GenCache, keyed by this script and the layout.

const VALLEY_GROUND := preload("res://scripts/world/terrain/valley_ground.gd")
const GROUND_SHADER := preload("res://shaders/terrain_ground.gdshader")
const TEXTURE_DIR := "res://assets/textures/ground/"

## Half the side of the height grid (1 m cells, centred on the origin).
const GRID_HALF := 208
const CHUNK := 32
## Coarse level: one vertex every COARSE metres.
const COARSE := 4
## Camera distance where the fine chunks give way to the coarse ones, per
## vegetation quality (Low .. Ultra).
const FINE_RANGE := [80.0, 110.0, 140.0, 180.0]
const SKIRT := 3.0
const MASK_SIZE := 768
const HEIGHT_MAP_SIZE := 256
## Segments of the shore wall (rays from the centre).
const WALL_RAYS := 300
const WALL_HEIGHT := 7.0

static var _CACHE_SOURCES := PackedStringArray(["res://scripts/island/world/island_ground.gd",
	"res://scripts/island/world/island_layout.gd"])

var material: ShaderMaterial
var heights := PackedFloat32Array()
## The shore wall (the camera's spring arm is told to ignore it).
var wall: StaticBody3D
var build_msec := 0
var _fine: Array[MeshInstance3D] = []


func _ready() -> void:
	var start := Time.get_ticks_msec()
	IslandLayout.ensure()
	heights = GenCache.get_or_make("island_heights", _CACHE_SOURCES,
		func() -> Dictionary: return {"heights": bake_heights()}).heights
	material = _make_material()
	_build_chunks()
	_build_collision()
	_build_wall()
	apply_quality(GraphicsQuality.level(&"vegetation"))
	var settings := get_node_or_null(^"/root/Settings")
	if settings and settings.has_signal(&"changed"):
		settings.changed.connect(func() -> void: apply_quality(GraphicsQuality.level(&"vegetation")))
	build_msec = Time.get_ticks_msec() - start


## The grid's side in samples.
static func grid_size() -> int:
	return GRID_HALF * 2 + 1


## Land heights on the 1 m grid, a row per worker task.
static func bake_heights() -> PackedFloat32Array:
	IslandLayout.ensure()
	var n := grid_size()
	var rows: Array = []
	rows.resize(n)
	var task := WorkerThreadPool.add_group_task(func(j: int) -> void:
		var row := PackedFloat32Array()
		row.resize(n)
		var z := float(j - GRID_HALF)
		for i in n:
			row[i] = IslandLayout.land_height(float(i - GRID_HALF), z)
		rows[j] = row, n)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var data := PackedFloat32Array()
	for j in n:
		data.append_array(rows[j])
	return data


func _h(i: int, j: int) -> float:
	var n := grid_size()
	return heights[clampi(j, 0, n - 1) * n + clampi(i, 0, n - 1)]


# --- Visuals ------------------------------------------------------------------------------

func _build_chunks() -> void:
	var chunks := Node3D.new()
	chunks.name = "Chunks"
	add_child(chunks)
	var per_side := GRID_HALF * 2 / CHUNK
	for cj in per_side:
		for ci in per_side:
			var i0 := ci * CHUNK
			var j0 := cj * CHUNK
			var hi := -INF
			for j in range(j0, j0 + CHUNK + 1, 4):
				for i in range(i0, i0 + CHUNK + 1, 4):
					hi = maxf(hi, _h(i, j))
			var name_ := "Chunk_%d_%d" % [ci, cj]
			var coarse := _chunk_mesh(i0, j0, COARSE)
			var far := MeshInstance3D.new()
			far.name = name_ + "_far"
			far.mesh = coarse
			far.material_override = material
			far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chunks.add_child(far)
			# Deep seabed needs no detail at any distance.
			if hi < -5.0:
				continue
			var near := MeshInstance3D.new()
			near.name = name_
			near.mesh = _chunk_mesh(i0, j0, 1)
			near.material_override = material
			if hi < 1.0:
				near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chunks.add_child(near)
			near.set_meta(&"far", far)
			_fine.append(near)


## One chunk from grid corner (i0, j0), a vertex every `step` cells, with a
## skirt hanging SKIRT metres down from its rim.
func _chunk_mesh(i0: int, j0: int, step: int) -> ArrayMesh:
	var cells := CHUNK / step
	var w := cells + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	verts.resize(w * w)
	normals.resize(w * w)
	for j in w:
		for i in w:
			var gi := i0 + i * step
			var gj := j0 + j * step
			var h := _h(gi, gj)
			verts[j * w + i] = Vector3(gi - GRID_HALF, h, gj - GRID_HALF)
			var dx := _h(gi + step, gj) - _h(gi - step, gj)
			var dz := _h(gi, gj + step) - _h(gi, gj - step)
			normals[j * w + i] = Vector3(-dx, 2.0 * step, -dz).normalized()
	var indices := PackedInt32Array()
	for j in cells:
		for i in cells:
			var a := j * w + i
			var b := a + 1
			var c := a + w
			var d := c + 1
			if absf(verts[a].y - verts[d].y) <= absf(verts[b].y - verts[c].y):
				indices.append_array([a, b, d, a, d, c])
			else:
				indices.append_array([a, b, c, b, d, c])
	# Skirt: the rim again, SKIRT lower, joined to it (both faces drawn by
	# winding them outwards along each edge).
	var rim: Array[int] = []
	for i in w:
		rim.append(i)
	for j in range(1, w):
		rim.append(j * w + (w - 1))
	for i in range(w - 2, -1, -1):
		rim.append((w - 1) * w + i)
	for j in range(w - 2, 0, -1):
		rim.append(j * w)
	var base := verts.size()
	for k in rim:
		verts.append(verts[k] + Vector3.DOWN * SKIRT)
		normals.append(normals[k])
	for r in rim.size():
		var a: int = rim[r]
		var b: int = rim[(r + 1) % rim.size()]
		var a2 := base + r
		var b2 := base + (r + 1) % rim.size()
		indices.append_array([a, a2, b, b, a2, b2, a, b, a2, b, b2, a2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Vegetation quality moves where the fine chunks hand over to the coarse.
func apply_quality(level: int) -> void:
	var reach: float = FINE_RANGE[clampi(level, 0, 3)]
	for near in _fine:
		near.visibility_range_end = reach
		near.visibility_range_end_margin = 8.0
		var far: MeshInstance3D = near.get_meta(&"far")
		far.visibility_range_begin = reach
		far.visibility_range_begin_margin = 8.0


# --- Collision ----------------------------------------------------------------------------

func _build_collision() -> void:
	var n := grid_size()
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = heights
	var body := StaticBody3D.new()
	body.name = "Land"
	body.set_meta("surface", func(point: Vector3, normal: Vector3) -> String: return surface_at(point, normal))
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


## Footstep surface on the land (FootSurface): rock on the cliffs, gravel on
## the beaches and the quay, earth on the roads and the forest floor, stone
## in the square, grass elsewhere.
static func surface_at(p: Vector3, normal := Vector3.UP) -> String:
	var slope := 1.0 - normal.y
	if slope > 0.24:
		return "rock"
	if IslandLayout.SQUARE.has_point(Vector2(p.x, p.z)):
		return "stone"
	if p.z > IslandLayout.QUAY_Z - 8.0 and absf(p.x) < IslandLayout.QUAY_HALF:
		return "stone"
	if IslandLayout.road_amount(p.x, p.z) > 0.45 or IslandLayout.town_amount(p.x, p.z) > 0.9:
		return "earth"
	if p.y < 0.9:
		return "gravel"
	if IslandLayout.forest_amount(p.x, p.z) > 0.6:
		return "earth"
	return "grass"


## The shore wall: boxes joining the points along rays from the centre where
## the water first reaches WALL_DEPTH, plus a straight wall along the quay
## edge with a gap for the pier.
func _build_wall() -> void:
	wall = StaticBody3D.new()
	wall.name = "ShoreWall"
	add_child(wall)
	var pts: Array[Vector3] = []
	for k in WALL_RAYS:
		var a := TAU * k / WALL_RAYS
		var dir := Vector2(cos(a), sin(a))
		var r := 90.0
		while r < IslandLayout.SEA_FLOOR_RADIUS:
			var p := dir * r
			if IslandLayout.land_height(p.x, p.y) < IslandLayout.WALL_DEPTH:
				break
			r += 0.5
		var q := dir * r
		pts.append(Vector3(q.x, 0.0, q.y))
	for k in pts.size():
		var a := pts[k]
		var b := pts[(k + 1) % pts.size()]
		# The quay has its own straight wall.
		var mid := (a + b) * 0.5
		if absf(mid.x) < IslandLayout.QUAY_HALF and mid.z > IslandLayout.QUAY_Z - 3.0:
			continue
		_wall_box(a, b)
	var qz := IslandLayout.QUAY_Z + 0.35
	var gap := IslandLayout.PIER_RECT.position.x
	_wall_box(Vector3(-IslandLayout.QUAY_HALF - 2.0, 0, qz), Vector3(gap, 0, qz))
	_wall_box(Vector3(-gap, 0, qz), Vector3(IslandLayout.QUAY_HALF + 2.0, 0, qz))
	# Close the quay wall's ends onto the ray wall.
	for s: float in [-1.0, 1.0]:
		var end := Vector3(s * (IslandLayout.QUAY_HALF + 2.0), 0, qz)
		var nearest := pts[0]
		for p in pts:
			if p.z > 100.0 and p.distance_to(end) < nearest.distance_to(end):
				nearest = p
		_wall_box(end, nearest)


func _wall_box(a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	if length < 0.05:
		return
	var shape := BoxShape3D.new()
	shape.size = Vector3(length + 0.6, WALL_HEIGHT, 0.6)
	var col := CollisionShape3D.new()
	col.shape = shape
	var mid := (a + b) * 0.5
	var ground := maxf(IslandLayout.land_height(mid.x, mid.z), -2.0)
	col.position = Vector3(mid.x, ground + WALL_HEIGHT * 0.5 - 1.0, mid.z)
	col.rotation.y = -atan2(b.z - a.z, b.x - a.x)
	wall.add_child(col)


# --- Material -----------------------------------------------------------------------------

func _make_material() -> ShaderMaterial:
	WorldWeather.ensure_globals()
	var m := ShaderMaterial.new()
	m.shader = GROUND_SHADER
	for layer: String in VALLEY_GROUND.LAYERS:
		var id: String = VALLEY_GROUND.LAYERS[layer]
		m.set_shader_parameter(layer + "_ah", load(TEXTURE_DIR + id + "/" + id + "_albedo_height.png"))
		m.set_shader_parameter(layer + "_nr", load(TEXTURE_DIR + id + "/" + id + "_normal_rough.png"))
	m.set_shader_parameter("macro_noise", VALLEY_GROUND._macro_noise())
	# No valley paths, footprints or pillar ring: the island's wear is all in
	# its site mask.
	m.set_shader_parameter("path_count", 0)
	m.set_shader_parameter("footprint_count", 0)
	m.set_shader_parameter("landmark_ring", 1.0e5)
	m.set_shader_parameter("valley_radius", IslandLayout.ISLAND_RADIUS)
	# Sandy island soil: the trodden earth reads paler and warmer.
	m.set_shader_parameter("earth_tint", Color(1.06, 0.98, 0.86))
	m.set_shader_parameter("snow_line", 1.0e4)
	var baked := GenCache.get_or_make("island_ground_maps", _CACHE_SOURCES, func() -> Dictionary:
		return {"mask": GenCache.pack_image(bake_mask(heights)), "height": GenCache.pack_image(_bake_height_map(heights))})
	m.set_shader_parameter("height_map", ImageTexture.create_from_image(GenCache.unpack_image(baked.height)))
	m.set_shader_parameter("height_map_half", float(GRID_HALF))
	var mask := GenCache.unpack_image(baked.mask)
	m.set_shader_parameter("site_mask", ImageTexture.create_from_image(mask))
	m.set_shader_parameter("site_rect", Vector4(-GRID_HALF, -GRID_HALF, GRID_HALF * 2.0, GRID_HALF * 2.0))
	m.set_shader_parameter("has_site_mask", true)
	return m


## The site mask over the grid: R worn earth (roads, the town's streets, the
## forest floor, the beaches), G damp ground (by the water, the marsh), B the
## dark bed under the water.
static func bake_mask(grid: PackedFloat32Array) -> Image:
	IslandLayout.ensure()
	var n := MASK_SIZE
	var cell := GRID_HALF * 2.0 / n
	var gs := grid_size()
	var sample := func(x: float, z: float) -> float:
		var fx := clampf(x + GRID_HALF, 0.0, gs - 1.001)
		var fz := clampf(z + GRID_HALF, 0.0, gs - 1.001)
		var i := int(fx)
		var j := int(fz)
		var tx := fx - i
		var tz := fz - j
		var k := j * gs + i
		return lerpf(lerpf(grid[k], grid[k + 1], tx), lerpf(grid[k + gs], grid[k + gs + 1], tx), tz)
	var rows: Array = []
	rows.resize(n)
	var task := WorkerThreadPool.add_group_task(func(j: int) -> void:
		var row := PackedByteArray()
		row.resize(n * 4)
		var z := -GRID_HALF + (j + 0.5) * cell
		for i in n:
			var x := -GRID_HALF + (i + 0.5) * cell
			var h: float = sample.call(x, z)
			var wear := 0.0
			var damp := 0.0
			var bed := 0.0
			if h < 0.0:
				bed = smoothstep(0.0, -0.7, h)
			elif h < 1.4 and IslandLayout.town_amount(x, z) < 0.5:
				# Beaches: trodden sand and shingle down to the water.
				wear = 0.85 * (1.0 - smoothstep(0.7, 1.4, h))
				damp = 1.0 - smoothstep(0.05, 0.45, h)
			var marsh := IslandLayout.marsh_amount(x, z)
			if marsh > 0.0:
				damp = maxf(damp, marsh * 0.75)
				wear = maxf(wear, marsh * 0.35 * (1.0 - smoothstep(0.2, 0.6, h)))
			wear = maxf(wear, IslandLayout.forest_amount(x, z) * 0.62)
			var town := IslandLayout.town_amount(x, z)
			wear = maxf(wear, town * 0.45)
			if absf(x) < 250.0:
				wear = maxf(wear, IslandLayout.road_amount(x, z))
			row[i * 4] = roundi(clampf(wear, 0.0, 1.0) * 255.0)
			row[i * 4 + 1] = roundi(clampf(damp, 0.0, 1.0) * 255.0)
			row[i * 4 + 2] = roundi(clampf(bed, 0.0, 1.0) * 255.0)
			row[i * 4 + 3] = 255
		rows[j] = row, n)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var data := PackedByteArray()
	for j in n:
		data.append_array(rows[j])
	return Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, data)


## The land's heights for the shader's far shadows (texel centres over the grid).
static func _bake_height_map(grid: PackedFloat32Array) -> Image:
	var n := HEIGHT_MAP_SIZE
	var gs := grid_size()
	var cell := GRID_HALF * 2.0 / n
	var out := PackedFloat32Array()
	out.resize(n * n)
	for j in n:
		var gj := clampi(int((j + 0.5) * cell), 0, gs - 1)
		for i in n:
			var gi := clampi(int((i + 0.5) * cell), 0, gs - 1)
			out[j * n + i] = grid[gj * gs + gi]
	return Image.create_from_data(n, n, false, Image.FORMAT_RF, out.to_byte_array())
