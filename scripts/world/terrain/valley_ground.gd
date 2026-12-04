extends Node3D
## The land: the flat valley floor (y = 0 within WorldLayout.VALLEY_RADIUS)
## and the hills and mountains around it, shaped by WorldLayout.height_at.
##
## Visuals: a static quadtree of terrain chunks (see terrain_mesher.gd), fine
## around the valley and coarse on the far mountains, all drawn with one
## layered ground material (shaders/terrain_ground.gdshader).
## Collision: an exactly flat box for the valley floor, a height map over the
## foothills a player can walk or climb, and an invisible ring beyond them.

const Mesher := preload("res://scripts/world/terrain/terrain_mesher.gd")
const GROUND_SHADER := preload("res://shaders/terrain_ground.gdshader")
const TEXTURE_DIR := "res://assets/textures/ground/"
## Layer name in the shader -> Poly Haven texture set.
const LAYERS := {
	"grass": "sparse_grass",
	"earth": "forest_ground_04",
	"rock": "rock_face_03",
	"scree": "rocks_ground_02",
	"snow": "snow_02",
}

## Half the side of the foothill height map collider (1 m cells).
const COLLISION_HALF := 128
## The invisible boundary ring: the player can roam the foothills up to here.
const BOUNDARY_RADIUS := 116.0
const BOUNDARY_SEGMENTS := 72
## Resolution of the height texture the far shadows are traced in.
const HEIGHT_MAP_SIZE := 256
## Chunks farther than this from the origin do not cast shadows.
const SHADOW_CASTER_RANGE := 200.0

var material: ShaderMaterial
## How long building the land took, in milliseconds.
var build_msec := 0
var build_report := ""


func _ready() -> void:
	var start := Time.get_ticks_msec()
	material = _make_material()
	var after_material := Time.get_ticks_msec()
	_build_chunks()
	var after_chunks := Time.get_ticks_msec()
	_build_valley_floor()
	_build_foothill_collision()
	_build_boundary()
	build_msec = Time.get_ticks_msec() - start
	build_report = "material %d ms, chunks %d ms, collision %d ms" % [after_material - start, after_chunks - after_material, Time.get_ticks_msec() - after_chunks]


func _build_chunks() -> void:
	var chunks := Node3D.new()
	chunks.name = "Chunks"
	add_child(chunks)
	# Build the chunks' arrays on worker threads, then make the meshes here.
	var rects := Mesher.leaves()
	var arrays: Array = []
	arrays.resize(rects.size())
	WorldLayout.height_at(WorldLayout.VALLEY_RADIUS + 1.0, 0.0)  # Creates the noise before the threads read it.
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void: arrays[i] = Mesher.build_arrays(rects[i]), rects.size())
	WorkerThreadPool.wait_for_group_task_completion(task)
	for index in rects.size():
		var rect := rects[index]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays[index])
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.material_override = material
		var centre := rect.get_center()
		var near := Vector2(clampf(0.0, rect.position.x, rect.end.x), clampf(0.0, rect.position.y, rect.end.y))
		var far := Vector2(maxf(absf(rect.position.x), absf(rect.end.x)), maxf(absf(rect.position.y), absf(rect.end.y)))
		# Flat valley floor and far chunks cast no shadows.
		if near.length() > SHADOW_CASTER_RANGE or far.length() <= WorldLayout.VALLEY_RADIUS:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.name = "Chunk_%d_%d_%d" % [int(centre.x), int(centre.y), int(rect.size.x)]
		chunks.add_child(instance)


## The valley floor: an exact flat collider with its top at y = 0. It reaches
## a little past the valley edge, where it is buried under the foothills.
func _build_valley_floor() -> void:
	var body := StaticBody3D.new()
	body.name = "Floor"
	# Footstep surface: grass, worn earth on the paths and round the areas, gravel and paving (FootSurface.valley).
	body.set_meta("surface", func(point: Vector3, normal: Vector3) -> String: return FootSurface.valley(point, normal))
	body.position = Vector3(0, -0.5, 0)
	var shape := BoxShape3D.new()
	var side := WorldLayout.VALLEY_RADIUS * 2.0
	shape.size = Vector3(side, 1.0, side)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


## The foothill collider's heights, a row per worker task (the same values as
## sampling them one by one).
static func _bake_foothill_heights() -> PackedFloat32Array:
	var size := COLLISION_HALF * 2 + 1
	WorldLayout.height_at(WorldLayout.VALLEY_RADIUS + 1.0, 0.0)
	var rows: Array = []
	rows.resize(size)
	var task := WorkerThreadPool.add_group_task(func(j: int) -> void:
		var row := PackedFloat32Array()
		row.resize(size)
		var z := float(j - COLLISION_HALF)
		for i in size:
			row[i] = WorldLayout.height_at(float(i - COLLISION_HALF), z)
		rows[j] = row, size)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var data := PackedFloat32Array()
	for j in size:
		data.append_array(rows[j])
	return data


## Height map collider over the foothills, sampled on the same 1 m grid as
## the nearest render chunks.
func _build_foothill_collision() -> void:
	var size := COLLISION_HALF * 2 + 1
	var data: PackedFloat32Array = GenCache.get_or_make("foothill_heights", _CACHE_SOURCES,
		func() -> Dictionary: return {"heights": _bake_foothill_heights()}).heights
	var shape := HeightMapShape3D.new()
	shape.map_width = size
	shape.map_depth = size
	shape.map_data = data
	var body := StaticBody3D.new()
	body.name = "Foothills"
	# Footstep surface: grass, scree and rock by slope (FootSurface.foothills).
	body.set_meta("surface", func(point: Vector3, normal: Vector3) -> String: return FootSurface.foothills(point, normal))
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


## A ring of tall invisible walls on the foothills, so nobody walks off the
## edge of the world or up the visual-only mountains.
func _build_boundary() -> void:
	var body := StaticBody3D.new()
	body.name = "Boundary"
	var width := TAU * BOUNDARY_RADIUS / BOUNDARY_SEGMENTS * 1.08
	for i in BOUNDARY_SEGMENTS:
		var angle := TAU * i / BOUNDARY_SEGMENTS
		var dir := Vector3(cos(angle), 0, sin(angle))
		var at := dir * (BOUNDARY_RADIUS + 1.0)
		var ground := WorldLayout.height_at(at.x, at.z)
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.0, 120.0, width)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position = Vector3(at.x, ground + 50.0, at.z)
		collision.rotation.y = -angle
		body.add_child(collision)
	add_child(body)


func _make_material() -> ShaderMaterial:
	WorldWeather.ensure_globals()
	var m := ShaderMaterial.new()
	m.shader = GROUND_SHADER
	for layer: String in LAYERS:
		var id: String = LAYERS[layer]
		m.set_shader_parameter(layer + "_ah", load(TEXTURE_DIR + id + "/" + id + "_albedo_height.png"))
		m.set_shader_parameter(layer + "_nr", load(TEXTURE_DIR + id + "/" + id + "_normal_rough.png"))
	m.set_shader_parameter("macro_noise", _macro_noise())
	var segments := PackedVector4Array()
	for end: Vector2 in WorldLayout.PATH_ENDS:
		segments.append(Vector4(0.0, 0.0, end.x, end.y))
	m.set_shader_parameter("path_segments", segments)
	m.set_shader_parameter("path_count", segments.size())
	var rects := PackedVector4Array()
	for rect: Rect2 in WorldLayout.FOOTPRINTS.values():
		rects.append(Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	m.set_shader_parameter("footprints", rects)
	m.set_shader_parameter("footprint_count", rects.size())
	m.set_shader_parameter("landmark_ring", WorldLayout.LANDMARK_RING)
	m.set_shader_parameter("valley_radius", WorldLayout.VALLEY_RADIUS)
	m.set_shader_parameter("height_map", _height_map())
	m.set_shader_parameter("height_map_half", Mesher.ROOT_HALF)
	# The training spots, the stream and its banks (WorldSites).
	m.set_shader_parameter("site_mask", WorldSites.mask_texture())
	var sr := WorldSites.MASK_RECT
	m.set_shader_parameter("site_rect", Vector4(sr.position.x, sr.position.y, sr.size.x, sr.size.y))
	m.set_shader_parameter("has_site_mask", true)
	return m


## The land's heights as a float texture over the whole terrain square (one
## texel per HEIGHT_MAP_CELL metres), sampled on worker threads.
func _height_map() -> ImageTexture:
	# The same every launch: kept in GenCache (keyed by the scripts it reads).
	var baked := GenCache.get_or_make("ground_height_map", _CACHE_SOURCES,
		func() -> Dictionary: return {"image": GenCache.pack_image(_bake_height_map())})
	return ImageTexture.create_from_image(GenCache.unpack_image(baked.image))


## Scripts the ground's generated data depends on (GenCache keys).
static var _CACHE_SOURCES := PackedStringArray(["res://scripts/world/terrain/valley_ground.gd",
	"res://scripts/world/world_layout.gd", "res://scripts/world/terrain/terrain_mesher.gd"])


static func _bake_height_map() -> Image:
	var n := HEIGHT_MAP_SIZE
	var cell := Mesher.ROOT_HALF * 2.0 / n
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	var rows: Array = []
	rows.resize(n)
	WorldLayout.height_at(WorldLayout.VALLEY_RADIUS + 1.0, 0.0)
	var task := WorkerThreadPool.add_group_task(func(j: int) -> void:
		var row := PackedFloat32Array()
		row.resize(n)
		var z := -Mesher.ROOT_HALF + (j + 0.5) * cell
		for i in n:
			row[i] = WorldLayout.height_at(-Mesher.ROOT_HALF + (i + 0.5) * cell, z)
		rows[j] = row, n)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for j in n:
		var row: PackedFloat32Array = rows[j]
		for i in n:
			heights[j * n + i] = row[i]
	return Image.create_from_data(n, n, false, Image.FORMAT_RF, heights.to_byte_array())


## Tileable fractal noise for large-scale variation in the ground material.
static func _macro_noise() -> ImageTexture:
	var baked := GenCache.get_or_make("ground_macro_noise", PackedStringArray(["res://scripts/world/terrain/valley_ground.gd"]),
		func() -> Dictionary: return {"image": GenCache.pack_image(_bake_macro_noise())})
	return ImageTexture.create_from_image(GenCache.unpack_image(baked.image))


static func _bake_macro_noise() -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = 4242
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.008
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 5
	var image := noise.get_seamless_image(512, 512)
	image.convert(Image.FORMAT_L8)
	image.generate_mipmaps()
	return image
