class_name IslandUndergrowth
extends VegetationUndergrowth
## Ferns over the island's forest floor (thick under the trees, not only at
## the margin as in the valley: the forest here is old and shaded), round
## the shrine's clearing and in the marsh's drier hummocks; stumps and
## fallen trunks in the deep forest. VegetationUndergrowth's batching and
## quality scaling, island placement.

const ISLAND_SEED := 4411


func build(_field: Texture2D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ISLAND_SEED
	_ferns(rng)
	_deadwood(rng)


func _ferns(rng: RandomNumberGenerator) -> void:
	var pieces: Array = VegetationAssets.pieces("fern_02")
	var material: ShaderMaterial = VegetationAssets.plant_material("fern_02", 0.45, 0.7, 1.0, Color(0.78, 0.9, 0.74))
	var detail := FastNoiseLite.new()
	detail.seed = 77
	detail.frequency = 0.07
	var groups := {}
	var cell := 2.2
	var reach := 165.0
	var cells := int(reach / cell)
	for j in range(-cells, cells + 1):
		for i in range(-cells, cells + 1):
			var jx := rng.randf()
			var jz := rng.randf()
			var roll := rng.randf()
			var kind := rng.randi() % pieces.size()
			var size := rng.randf()
			var yaw := rng.randf() * TAU
			var x := (i + jx) * cell
			var z := (j + jz) * cell
			var f := IslandLayout.forest_amount(x, z)
			var marsh := IslandLayout.marsh_amount(x, z)
			var want := maxf(f * 0.85, marsh * 0.25)
			if want <= 0.02:
				continue
			var patch := 0.5 + 0.5 * detail.get_noise_2d(x * 1.3, z * 1.3)
			if roll > want * smoothstep(0.3, 0.65, patch):
				continue
			var h := IslandLayout.land_height(x, z)
			if h < 0.35 or IslandLayout.keeps_clear(x, z, 0.4):
				continue
			var piece: Dictionary = pieces[kind]
			var s: float = lerpf(1.1, 2.0, size) * piece.scale
			var n := _normal(x, z)
			var basis := (Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, yaw)).scaled(Vector3.ONE * s)
			var key := Vector2i(floori(x / FERN_SECTOR), floori(z / FERN_SECTOR)) * 8 + Vector2i(kind, 0)
			if not groups.has(key):
				groups[key] = [piece.mesh, []]
			groups[key][1].append(Transform3D(basis, Vector3(x, h - 0.03, z)))
			fern_count += 1
	for key in groups:
		_batch(groups[key][0], groups[key][1], material, FERN_RANGE, false)


func _deadwood(rng: RandomNumberGenerator) -> void:
	var stump: Dictionary = VegetationAssets.pieces("tree_stump_01")[0]
	var log_: Dictionary = VegetationAssets.pieces("dead_tree_trunk")[0]
	var placed := 0
	var tries := 0
	while placed < 34 and tries < 4000:
		tries += 1
		var x := rng.randf_range(-120.0, 120.0)
		var z := rng.randf_range(-150.0, -25.0)
		var is_log := rng.randf() < 0.5
		var yaw := rng.randf() * TAU
		if IslandLayout.forest_amount(x, z) < 0.55 or IslandLayout.keeps_clear(x, z, 1.5):
			continue
		var h := IslandLayout.land_height(x, z)
		if h < 1.0:
			continue
		var n := _normal(x, z, 1.5)
		var piece := log_ if is_log else stump
		var s := rng.randf_range(0.9, 1.4) * (1.6 if is_log else 1.0)
		var node := MeshInstance3D.new()
		node.mesh = piece.mesh
		var basis := (Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, yaw)).scaled(Vector3.ONE * s)
		node.transform = Transform3D(basis, Vector3(x, h - piece.aabb.position.y * s - 0.06, z))
		node.visibility_range_end = 110.0
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(node)
		placed += 1


static func _normal(x: float, z: float, step := 0.5) -> Vector3:
	var dx := IslandLayout.land_height(x + step, z) - IslandLayout.land_height(x - step, z)
	var dz := IslandLayout.land_height(x, z + step) - IslandLayout.land_height(x, z - step)
	return Vector3(-dx, 2.0 * step, -dz).normalized()
