class_name VegetationUndergrowth
extends Node3D
## Ferns under and along the forest, stumps and fallen trunks on the forest
## floor (the leafy bushes are VegetationForest's). Ferns sway and bend away
## from the player; batched per sector with a short visibility range (they
## are small and many).

const SEED := 2207
const FERN_SECTOR := 24.0
const FERN_RANGE := 34.0

var fern_count := 0


func build(_field: Texture2D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	_ferns(rng)
	_deadwood(rng)


func _ferns(rng: RandomNumberGenerator) -> void:
	var pieces: Array = VegetationAssets.pieces("fern_02")
	var material: ShaderMaterial = VegetationAssets.plant_material("fern_02", 0.45, 0.7, 1.0, Color(0.9, 0.95, 0.85))
	var groups := {}
	var cell := 2.6
	var reach := 150.0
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
			var r := Vector2(x, z).length()
			if r < WorldLayout.TREE_FREE_RADIUS + 2.0 or r > reach:
				continue
			var belt := 0.5 + 0.5 * VegetationField.noise().get_noise_2d(x, z)
			if belt < 0.3:
				continue
			var f := VegetationField.sample(x, z).y
			# Thickest at the forest's margin, patchy inside it.
			var margin := 1.0 - absf(f - 0.35) / 0.65
			var patch := 0.5 + 0.5 * VegetationField.detail().get_noise_2d(x * 1.3, z * 1.3)
			if roll > clampf(margin, 0.0, 1.0) * smoothstep(0.38, 0.72, patch) * 0.75 or WorldLayout.blocked(x, z, 1.0) or WorldSites.keeps_clear(x, z, 0.5):
				continue
			var piece: Dictionary = pieces[kind]
			var s: float = lerpf(1.1, 1.9, size) * piece.scale
			var h := WorldLayout.height_at(x, z)
			var n := WorldLayout.normal_at(x, z)
			var basis := (Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, yaw)).scaled(Vector3.ONE * s)
			var key := Vector2i(floori(x / FERN_SECTOR), floori(z / FERN_SECTOR)) * 8 + Vector2i(kind, 0)
			if not groups.has(key):
				groups[key] = [piece.mesh, []]
			groups[key][1].append(Transform3D(basis, Vector3(x, h - 0.03, z)))
			fern_count += 1
	for key in groups:
		_batch(groups[key][0], groups[key][1], material, FERN_RANGE, false)


## A few stumps and fallen trunks on the forest floor.
func _deadwood(rng: RandomNumberGenerator) -> void:
	var stump: Dictionary = VegetationAssets.pieces("tree_stump_01")[0]
	var log_: Dictionary = VegetationAssets.pieces("dead_tree_trunk")[0]
	var placed := 0
	var tries := 0
	while placed < 26 and tries < 3000:
		tries += 1
		var angle := rng.randf() * TAU
		var r := rng.randf_range(50.0, 130.0)
		var x := cos(angle) * r
		var z := sin(angle) * r
		var is_log := rng.randf() < 0.45
		var yaw := rng.randf() * TAU
		var h := WorldLayout.height_at(x, z)
		var n := WorldLayout.normal_at(x, z, 1.5)
		if VegetationField.forest(x, z, h, n.y) < 0.45 or WorldLayout.blocked(x, z, 2.0) or WorldSites.keeps_clear(x, z, 1.0):
			continue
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


func _batch(mesh: Mesh, xforms: Array, material: Material, range_end: float, shadows: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = material
	node.visibility_range_end = range_end
	node.visibility_range_end_margin = 4.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.set_meta(&"range", range_end)
	add_child(node)


## Vegetation quality (Settings, 0 Low .. 3 Ultra): how far the ferns and
## deadwood reach. High is as built.
func apply_quality(level: int) -> void:
	var reach: float = [0.6, 0.8, 1.0, 1.3][clampi(level, 0, 3)]
	for node in get_children():
		if node is GeometryInstance3D:
			if not node.has_meta(&"range"):
				node.set_meta(&"range", (node as GeometryInstance3D).visibility_range_end)
			(node as GeometryInstance3D).visibility_range_end = float(node.get_meta(&"range")) * reach
