class_name IslandVegetation
extends "res://scripts/world/vegetation/vegetation.gd"
## Everything that grows on the island, with the valley's own systems (this
## extends the valley's vegetation node: the same wind, player and Ren
## response through the global shader uniforms, the same GPU grass rings
## and their quality scaling). What differs is where:
##   - the grass field (height, density, meadow tallness, flowers) is baked
##     from IslandLayout: bare beaches, thin grass in the town and under the
##     forest, tall patches and flowers in the meadows;
##   - a reed ring (the grass shader with its own field: tall, olive blades)
##     stands in the marsh's pools and on its low ground;
##   - trees (IslandForest), ferns and deadwood (IslandUndergrowth) and a
##     scatter of granite boulders.
## The fields and the keep-clear mask are the same every launch (GenCache).

const FIELD_RECT := Rect2(-208.0, -208.0, 416.0, 416.0)
const FIELD_RES := 320
## Metres per texel of the island's keep-clear mask.
const ISLAND_CLEAR_CELL := 0.4
const ROCK_SEED := 5521

static var _SOURCES := PackedStringArray(["res://scripts/island/world/island_vegetation.gd",
	"res://scripts/island/world/island_layout.gd"])

var reed_texture: ImageTexture
var rock_count := 0
var _reed_layer: GrassLayer


func _ready() -> void:
	if "--no-vegetation" in OS.get_cmdline_user_args():
		set_process(false)
		return
	var started := Time.get_ticks_msec()
	quality = GraphicsQuality.level(&"vegetation")
	IslandLayout.ensure()
	var baked := GenCache.get_or_make("island_vegetation_field", _SOURCES, bake_fields)
	field_texture = ImageTexture.create_from_image(GenCache.unpack_image(baked.field))
	reed_texture = ImageTexture.create_from_image(GenCache.unpack_image(baked.reeds))
	clear_texture = ImageTexture.create_from_image(GenCache.unpack_image(baked.clear))
	clear_rect = baked.clear_rect
	_build_grass()
	_build_reeds()
	forest = IslandForest.new()
	forest.name = "Forest"
	add_child(forest)
	forest.build()
	undergrowth = IslandUndergrowth.new()
	undergrowth.name = "Undergrowth"
	add_child(undergrowth)
	undergrowth.build(field_texture)
	forest.apply_quality(quality)
	undergrowth.apply_quality(quality)
	_build_rocks()
	var settings := get_node_or_null(^"/root/Settings")
	if settings:
		settings.changed.connect(_on_settings_changed)
	print("[island vegetation] built in %d ms: %d trees and bushes, %d ferns, %d rocks" % [Time.get_ticks_msec() - started,
		forest.tree_count, undergrowth.fern_count, rock_count])
	_find_player.call_deferred()


func _on_settings_changed() -> void:
	var level := GraphicsQuality.level(&"vegetation")
	if level == quality:
		return
	quality = level
	for layer in _layers:
		layer.queue_free()
	_layers.clear()
	_build_grass()
	_build_reeds()
	forest.apply_quality(quality)
	undergrowth.apply_quality(quality)


func _add_layer(mesh: Mesh, material: ShaderMaterial, chunk: float, patch_size: float, tuft_spacing: float, reach: float) -> void:
	var layer := IslandGrassLayer.new()
	layer.name = "Grass%d" % _layers.size()
	add_child(layer)
	layer.setup(mesh, material, chunk, patch_size, tuft_spacing, reach)
	_layers.append(layer)


func _grass_material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("field_tex", field_texture)
	material.set_shader_parameter("field_rect", Vector4(FIELD_RECT.position.x, FIELD_RECT.position.y, FIELD_RECT.size.x, FIELD_RECT.size.y))
	material.set_shader_parameter("footprint_count", 0)
	material.set_shader_parameter("path_count", 0)
	material.set_shader_parameter("landmark_ring", 1.0e5)
	material.set_shader_parameter("clear_tex", clear_texture)
	material.set_shader_parameter("clear_rect", Vector4(clear_rect.position.x, clear_rect.position.y, clear_rect.size.x, clear_rect.size.y))
	return material


## Reeds: the grass shader over the reed field, tall and olive, a little
## sparser and nearer on Low.
func _build_reeds() -> void:
	var q := clampi(quality, 0, 3)
	var shader: Shader = load("res://shaders/vegetation_grass.gdshader")
	var m := _grass_material(shader)
	m.set_shader_parameter("field_tex", reed_texture)
	var reach: float = [28.0, 40.0, 52.0, 64.0][q]
	m.set_shader_parameter("fade_out", Vector2(reach - 10.0, reach))
	m.set_shader_parameter("density_scale", [0.7, 0.85, 1.0, 1.0][q])
	m.set_shader_parameter("short_height", Vector2(0.9, 1.3))
	m.set_shader_parameter("tall_height", Vector2(1.4, 2.2))
	m.set_shader_parameter("width_scale", 0.7)
	m.set_shader_parameter("color_root", Color(0.09, 0.1, 0.04))
	m.set_shader_parameter("color_tip", Color(0.5, 0.47, 0.22))
	m.set_shader_parameter("color_lush", Color(0.28, 0.36, 0.12))
	m.set_shader_parameter("color_dry", Color(0.62, 0.54, 0.3))
	m.set_shader_parameter("color_far", Color(0.3, 0.3, 0.12))
	_add_layer(GrassMeshes.patch(2.4, 0.4, 7, 3, 0.12, 0.03, 53), m, 12.0, 2.4, 0.4, reach)


## Granite boulders: many on the cliffs, a few in the meadows and the
## forest, some on the beaches. The bigger ones are solid.
func _build_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ROCK_SEED
	var meshes: Array[Mesh] = []
	for k in 5:
		meshes.append(RockShapes.blob(Vector3(1.0, 0.7, 0.85), 2.4 + k * 0.2, 0.16, 140 + k, 24, {"sink": 0.25}))
	var xforms: Array = []
	for k in meshes.size():
		xforms.append([])
	var body := StaticBody3D.new()
	body.name = "Boulders"
	body.set_meta("surface", "rock")
	add_child(body)
	var placed := 0
	var tries := 0
	while placed < 150 and tries < 6000:
		tries += 1
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 158.0
		var x := cos(a) * r
		var z := sin(a) * r
		var roll := rng.randf()
		var s := rng.randf_range(0.35, 1.6)
		var yaw := rng.randf() * TAU
		var kind := rng.randi() % meshes.size()
		var h := IslandLayout.land_height(x, z)
		var cliff := IslandLayout.cliff_amount(x, z)
		var beach := 1.0 - smoothstep(0.4, 1.4, absf(h - 0.4))
		var want := 0.05 + cliff * 0.5 + beach * 0.25 + IslandLayout.forest_amount(x, z) * 0.1
		want *= 1.0 - IslandLayout.town_amount(x, z)
		if roll > want or h < -0.6 or IslandLayout.keeps_clear(x, z, 1.5 + s):
			continue
		xforms[kind].append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s * rng.randf_range(0.7, 1.1), s)), Vector3(x, h - 0.05, z)))
		if s > 0.7:
			var shape := CylinderShape3D.new()
			shape.radius = 0.85 * s
			shape.height = 1.0 * s
			var col := CollisionShape3D.new()
			col.shape = shape
			col.position = Vector3(x, h + 0.2 * s, z)
			body.add_child(col)
		placed += 1
	rock_count = placed
	var material := RockShapes.material("island", 0.45)
	for k in meshes.size():
		if xforms[k].is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[k]
		mm.instance_count = xforms[k].size()
		for i in xforms[k].size():
			mm.set_instance_transform(i, xforms[k][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = material
		node.visibility_range_end = 220.0
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(node)


# --- Bakes --------------------------------------------------------------------------------

## The grass field (RGBA float: height, density, tallness, flowers), the
## reed field (height, density, 1, 0) and the keep-clear mask (RG8: R no
## grass, G path amount) with its rect.
static func bake_fields() -> Dictionary:
	IslandLayout.ensure()
	var n := FIELD_RES
	var cell := FIELD_RECT.size.x / n
	var detail := FastNoiseLite.new()
	detail.seed = 917
	detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	detail.frequency = 0.07
	var rows: Array = []
	rows.resize(n)
	var task := WorkerThreadPool.add_group_task(func(j: int) -> void:
		var grass_row := PackedFloat32Array()
		grass_row.resize(n * 4)
		var reed_row := PackedFloat32Array()
		reed_row.resize(n * 4)
		var z := FIELD_RECT.position.y + (j + 0.5) * cell
		for i in n:
			var x := FIELD_RECT.position.x + (i + 0.5) * cell
			var h := IslandLayout.land_height(x, z)
			var hx := IslandLayout.land_height(x + cell, z) - IslandLayout.land_height(x - cell, z)
			var hz := IslandLayout.land_height(x, z + cell) - IslandLayout.land_height(x, z - cell)
			var up := Vector3(-hx, 2.0 * cell, -hz).normalized().y
			var f := IslandLayout.forest_amount(x, z)
			var marsh := IslandLayout.marsh_amount(x, z)
			var town := IslandLayout.town_amount(x, z)
			var nd := detail.get_noise_2d(x * 2.0, z * 2.0)
			var grass := 0.88 + 0.12 * nd
			grass *= 1.0 - 0.72 * f
			grass *= smoothstep(0.68, 0.86, up)
			grass *= smoothstep(0.5, 1.1, h)
			grass *= 1.0 - 0.8 * town
			grass *= 1.0 - 0.6 * marsh
			var meadow := (1.0 - f) * (1.0 - town)
			var nt := 0.5 + 0.5 * detail.get_noise_2d(x * 0.6 + 40.0, z * 0.6)
			var tall := clampf(meadow * smoothstep(0.3, 0.62, nt) * 0.85 + marsh * 0.5, 0.0, 1.0)
			var nf := 0.5 + 0.5 * detail.get_noise_2d(x * 0.9 - 70.0, z * 0.9 + 15.0)
			var flowers := meadow * (1.0 - marsh) * smoothstep(0.5, 0.8, nf) * 0.5 * smoothstep(0.8, 1.6, h)
			grass_row[i * 4] = h
			grass_row[i * 4 + 1] = clampf(grass, 0.0, 1.0)
			grass_row[i * 4 + 2] = tall
			grass_row[i * 4 + 3] = clampf(flowers, 0.0, 1.0)
			var clump := smoothstep(0.35, 0.7, 0.5 + 0.5 * detail.get_noise_2d(x * 1.4 + 300.0, z * 1.4))
			var reeds := marsh * smoothstep(-0.3, -0.06, h) * (1.0 - smoothstep(0.5, 0.95, h)) * (0.35 + 0.65 * clump)
			reed_row[i * 4] = h
			reed_row[i * 4 + 1] = clampf(reeds, 0.0, 1.0)
			reed_row[i * 4 + 2] = 1.0
			reed_row[i * 4 + 3] = 0.0
		rows[j] = [grass_row, reed_row], n)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var grass_data := PackedFloat32Array()
	var reed_data := PackedFloat32Array()
	for j in n:
		grass_data.append_array(rows[j][0])
		reed_data.append_array(rows[j][1])
	var field := Image.create_from_data(n, n, false, Image.FORMAT_RGBAF, grass_data.to_byte_array())
	var reeds_img := Image.create_from_data(n, n, false, Image.FORMAT_RGBAF, reed_data.to_byte_array())
	var clear := _bake_clear()
	return {"field": GenCache.pack_image(field), "reeds": GenCache.pack_image(reeds_img),
		"clear": GenCache.pack_image(clear[0]), "clear_rect": clear[1]}


## The keep-clear mask: each feature stamped only over its own bounds.
static func _bake_clear() -> Array:
	var c := ISLAND_CLEAR_CELL
	var rect := FIELD_RECT
	var n := int(rect.size.x / c)
	var data := PackedByteArray()
	data.resize(n * n * 2)
	var origin := rect.position
	var span := func(lo: float, hi: float) -> Vector2i:
		return Vector2i(clampi(int(floor(lo / c - 0.5)), 0, n - 1), clampi(int(ceil(hi / c - 0.5)), 0, n - 1))
	var blocks: Array[Rect2] = []
	for r: Rect2 in IslandLayout.BUILDINGS.values():
		blocks.append(r.grow(0.3))
	blocks.append(IslandLayout.SQUARE)
	blocks.append(Rect2(-IslandLayout.QUAY_HALF, IslandLayout.QUAY_Z - 8.0, IslandLayout.QUAY_HALF * 2.0, 9.0))
	for s: Array in IslandLayout.STALLS:
		var p: Vector2 = s[0]
		blocks.append(Rect2(p - Vector2(2.2, 1.8), Vector2(4.4, 3.6)))
	for r: Rect2 in blocks:
		var xs: Vector2i = span.call(r.position.x - origin.x, r.end.x - origin.x)
		var zs: Vector2i = span.call(r.position.y - origin.y, r.end.y - origin.y)
		for j in range(zs.x, zs.y + 1):
			for i in range(xs.x, xs.y + 1):
				var p := origin + (Vector2(i, j) + Vector2(0.5, 0.5)) * c
				if r.has_point(p):
					data[(j * n + i) * 2] = 255
	for road: Dictionary in IslandLayout.ROADS:
		var pts: Array = road.points
		var half: float = road.half
		var reach := half + 1.5
		for k in pts.size() - 1:
			var a: Vector2 = pts[k]
			var b: Vector2 = pts[k + 1]
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * reach
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * reach
			var xs: Vector2i = span.call(lo.x - origin.x, hi.x - origin.x)
			var zs: Vector2i = span.call(lo.y - origin.y, hi.y - origin.y)
			for j in range(zs.x, zs.y + 1):
				for i in range(xs.x, xs.y + 1):
					var p := origin + (Vector2(i, j) + Vector2(0.5, 0.5)) * c
					var d := IslandLayout.segment_distance(p, a, b) - half
					var amount := roundi(255.0 * (1.0 - smoothstep(-0.6, 1.4, d)))
					var idx := (j * n + i) * 2 + 1
					if amount > data[idx]:
						data[idx] = amount
	var image := Image.create_from_data(n, n, false, Image.FORMAT_RG8, data)
	return [image, Rect2(origin, Vector2.ONE * n * c)]
