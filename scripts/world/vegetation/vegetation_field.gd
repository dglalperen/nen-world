class_name VegetationField
## Where things grow: forest density, meadow tallness and flowers over the
## valley, read by the scatterers on the CPU and baked once at start into a
## texture (with the ground height) for the GPU grass. Everything derives
## from WorldLayout at runtime and fixed seeds, so it is the same every run
## and follows the terrain if its shape changes.

## The baked field covers this square (x, z, size) around the origin.
const RECT := Rect2(-160.0, -160.0, 320.0, 320.0)
const RESOLUTION := 256
## Altitude where the forest thins out, and where it ends.
const TREE_LINE := Vector2(40.0, 66.0)

static var _noise: FastNoiseLite
static var _detail: FastNoiseLite
## CPU copies of the bake (height, forest density, normal's y), for quick
## candidate tests by the scatterers.
static var _heights := PackedFloat32Array()
static var _forest := PackedFloat32Array()
static var _up := PackedFloat32Array()


## Baked (height, forest, up) at (x, z), bilinear. Call after bake().
static func sample(x: float, z: float) -> Vector3:
	var n := RESOLUTION
	var cell := RECT.size.x / float(n)
	var fx := clampf((x - RECT.position.x) / cell - 0.5, 0.0, n - 1.001)
	var fz := clampf((z - RECT.position.y) / cell - 0.5, 0.0, n - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var k := j * n + i
	return Vector3(
		lerpf(lerpf(_heights[k], _heights[k + 1], tx), lerpf(_heights[k + n], _heights[k + n + 1], tx), tz),
		lerpf(lerpf(_forest[k], _forest[k + 1], tx), lerpf(_forest[k + n], _forest[k + n + 1], tx), tz),
		lerpf(lerpf(_up[k], _up[k + 1], tx), lerpf(_up[k + n], _up[k + n + 1], tx), tz))


## True when (x, z) lies inside the baked square.
static func covers(x: float, z: float) -> bool:
	return RECT.grow(-2.0).has_point(Vector2(x, z))


static func noise() -> FastNoiseLite:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 4242
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = 0.016
		_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		_noise.fractal_octaves = 3
	return _noise


static func detail() -> FastNoiseLite:
	if _detail == null:
		_detail = FastNoiseLite.new()
		_detail.seed = 917
		_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_detail.frequency = 0.07
	return _detail


## 0..1 how forested (x, z) is, given its height and the normal's y.
static func forest(x: float, z: float, h: float, up: float) -> float:
	var r := Vector2(x, z).length()
	if r < WorldLayout.TREE_FREE_RADIUS:
		return 0.0
	var n := 0.5 + 0.5 * noise().get_noise_2d(x, z)
	var belt := smoothstep(0.36, 0.6, n)
	# Sparse groups at the valley edge, belts on the foothills.
	var edge := smoothstep(WorldLayout.TREE_FREE_RADIUS, WorldLayout.VALLEY_RADIUS + 14.0, r)
	var amount := lerpf(0.16, 1.0, edge) * belt
	var line_shift := 9.0 * detail().get_noise_2d(x * 0.3, z * 0.3)
	amount *= 1.0 - smoothstep(TREE_LINE.x + line_shift, TREE_LINE.y + line_shift, h)
	amount *= smoothstep(0.6, 0.8, up)
	return clampf(amount, 0.0, 1.0)


## 0..1 tall meadow grass: none near the arena, patches towards the edge.
static func tallness(x: float, z: float, forest_amount: float) -> float:
	var r := Vector2(x, z).length()
	var zone := smoothstep(28.0, 44.0, r)
	var n := 0.5 + 0.5 * detail().get_noise_2d(x * 0.6 + 40.0, z * 0.6)
	return clampf(zone * smoothstep(0.25, 0.6, n) * (1.0 - 0.6 * forest_amount), 0.0, 1.0)


## 0..1 wildflower density.
static func flowers(x: float, z: float, forest_amount: float) -> float:
	var r := Vector2(x, z).length()
	var n := 0.5 + 0.5 * detail().get_noise_2d(x * 0.9 - 70.0, z * 0.9 + 15.0)
	var zone := lerpf(0.12, 0.5, smoothstep(18.0, 40.0, r))
	return clampf(zone * smoothstep(0.5, 0.8, n) * (1.0 - forest_amount), 0.0, 1.0)


## Bakes height (R), grass density (G), tallness (B) and flowers (A).
## The same every launch: kept in GenCache (keyed by the scripts it reads).
static func bake() -> ImageTexture:
	var baked := GenCache.get_or_make("vegetation_field", PackedStringArray([
			"res://scripts/world/vegetation/vegetation_field.gd", "res://scripts/world/world_layout.gd",
			"res://scripts/world/world_sites.gd"]), _bake_data)
	_heights = baked.heights
	_forest = baked.forest
	_up = baked.up
	return ImageTexture.create_from_image(GenCache.unpack_image(baked.image))


## Rows are sampled on worker threads (the noises and WorldSites' bounds are
## made first, so the threads only read them); the result is the same texel
## for texel as sampling them one by one.
static func _bake_data() -> Dictionary:
	var n := RESOLUTION
	var cell := RECT.size.x / float(n)
	WorldLayout.height_at(WorldLayout.VALLEY_RADIUS + 1.0, 0.0)
	noise()
	var d := detail()
	WorldSites.grass_clear(0.0, 0.0)
	var height_rows: Array = []
	height_rows.resize(n)
	var task := WorkerThreadPool.add_group_task(func(j: int) -> void:
		var row := PackedFloat32Array()
		row.resize(n)
		var z := RECT.position.y + (j + 0.5) * cell
		for i in n:
			var x := RECT.position.x + (i + 0.5) * cell
			row[i] = WorldLayout.height_at(x, z) if x * x + z * z > WorldLayout.VALLEY_RADIUS * WorldLayout.VALLEY_RADIUS - 4.0 else 0.0
		height_rows[j] = row, n)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var heights := PackedFloat32Array()
	for j in n:
		heights.append_array(height_rows[j])
	# Each row: [forest, up, RGBA texels].
	var rows: Array = []
	rows.resize(n)
	task = WorkerThreadPool.add_group_task(func(j: int) -> void:
		var forest_row := PackedFloat32Array()
		forest_row.resize(n)
		var up_row := PackedFloat32Array()
		up_row.resize(n)
		var texels := PackedFloat32Array()
		texels.resize(n * 4)
		var z := RECT.position.y + (j + 0.5) * cell
		for i in n:
			var x := RECT.position.x + (i + 0.5) * cell
			var h := heights[j * n + i]
			var hx := heights[j * n + mini(i + 1, n - 1)] - heights[j * n + maxi(i - 1, 0)]
			var hz := heights[mini(j + 1, n - 1) * n + i] - heights[maxi(j - 1, 0) * n + i]
			var up := Vector3(-hx, 4.0 * cell, -hz).normalized().y
			var f := forest(x, z, h, up)
			forest_row[i] = f
			up_row[i] = up
			var r := Vector2(x, z).length()
			var grass := 0.88 + 0.12 * d.get_noise_2d(x * 2.0, z * 2.0)
			grass *= 1.0 - 0.75 * f
			grass *= smoothstep(0.68, 0.86, up)
			grass *= 1.0 - smoothstep(TREE_LINE.y - 6.0, TREE_LINE.y + 14.0, h)
			grass *= 1.0 - smoothstep(140.0, 155.0, r)
			# The training spots, the water and its banks (WorldSites).
			grass *= 1.0 - WorldSites.grass_clear(x, z)
			texels[i * 4] = h
			texels[i * 4 + 1] = clampf(grass, 0.0, 1.0)
			texels[i * 4 + 2] = tallness(x, z, f)
			texels[i * 4 + 3] = flowers(x, z, f)
		rows[j] = [forest_row, up_row, texels], n)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var forest_all := PackedFloat32Array()
	var up_all := PackedFloat32Array()
	var data := PackedFloat32Array()
	for j in n:
		forest_all.append_array(rows[j][0])
		up_all.append_array(rows[j][1])
		data.append_array(rows[j][2])
	var image := Image.create_from_data(n, n, false, Image.FORMAT_RGBAF, data.to_byte_array())
	return {"image": GenCache.pack_image(image), "heights": heights, "forest": forest_all, "up": up_all}
