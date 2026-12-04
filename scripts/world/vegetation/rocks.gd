class_name VegetationRocks
extends Node3D
## Loose stone: big mossy boulders at the valley edge (solid, climbable),
## rocks scattered through the forest and foothills, and pebbles along the
## trodden paths. All are tilted to the ground's normal and partly sunk.

const SEED := 5519
const HERO_COUNT := 13
const FOREST_ROCKS := 240
const PEBBLES := 900
## Rocks get colliders within this radius (where a player can walk).
const COLLISION_RADIUS := 140.0

var hero_positions: Array[Vector3] = []
var rock_count := 0
var _shapes := {}
var _body: StaticBody3D


func build() -> void:
	_body = StaticBody3D.new()
	_body.name = "RockColliders"
	_body.set_meta("surface", "rock")
	add_child(_body)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	_place_heroes(rng)
	_place_forest_rocks(rng)
	_place_pebbles(rng)


## A few large boulders around the open valley's rim.
func _place_heroes(rng: RandomNumberGenerator) -> void:
	var big: Array = VegetationAssets.pieces("rock_moss_set_01") + VegetationAssets.pieces("boulder_01")
	var tries := 0
	while hero_positions.size() < HERO_COUNT and tries < 400:
		tries += 1
		var angle := rng.randf() * TAU
		var r := rng.randf_range(37.0, 51.0)
		var x := cos(angle) * r
		var z := sin(angle) * r
		if WorldLayout.blocked(x, z, 4.0) or WorldLayout.path_amount(x, z) > 0.05 or WorldSites.keeps_clear(x, z, 4.0):
			continue
		var crowded := false
		for p in hero_positions:
			if Vector2(p.x, p.z).distance_to(Vector2(x, z)) < 9.0:
				crowded = true
		if crowded:
			continue
		var piece: Dictionary = big[rng.randi() % big.size()]
		var is_boulder: bool = piece.name.begins_with("boulder")
		var scale := rng.randf_range(1.5, 2.2) if is_boulder else rng.randf_range(0.9, 1.45)
		var node := _rock(piece, x, z, scale, rng.randf() * TAU, rng.randf_range(0.18, 0.3), true)
		node.visibility_range_end = 420.0
		hero_positions.append(Vector3(x, 0, z))
		# A couple of smaller companions at each boulder's foot.
		for k in rng.randi_range(1, 3):
			var a := rng.randf() * TAU
			var d := rng.randf_range(2.2, 4.0) * scale
			var cx := x + cos(a) * d
			var cz := z + sin(a) * d
			if WorldLayout.blocked(cx, cz, 1.0) or WorldSites.keeps_clear(cx, cz, 1.0):
				continue
			var small: Array = VegetationAssets.pieces("rock_moss_set_02")
			var companion := _rock(small[rng.randi() % small.size()], cx, cz, rng.randf_range(0.35, 0.7), rng.randf() * TAU, 0.25, false)
			companion.visibility_range_end = 120.0
			companion.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Rocks among the trees and on the foothills, more on steeper ground.
func _place_forest_rocks(rng: RandomNumberGenerator) -> void:
	var pieces: Array = VegetationAssets.pieces("rock_moss_set_02") + VegetationAssets.pieces("rock_moss_set_01")
	var placed := 0
	var tries := 0
	while placed < FOREST_ROCKS and tries < FOREST_ROCKS * 12:
		tries += 1
		var angle := rng.randf() * TAU
		var r := sqrt(rng.randf_range(54.0 * 54.0, 210.0 * 210.0))
		var x := cos(angle) * r
		var z := sin(angle) * r
		var pick := rng.randf()
		var piece: Dictionary = pieces[rng.randi() % pieces.size()]
		var scale := rng.randf_range(0.4, 1.1)
		var yaw := rng.randf() * TAU
		var h := WorldLayout.height_at(x, z)
		var up := WorldLayout.normal_at(x, z, 1.0).y
		# Rockier on slopes and up high, some in the forest.
		var chance := 0.25 + 0.5 * (1.0 - smoothstep(0.75, 0.95, up)) + 0.3 * smoothstep(30.0, 70.0, h)
		if pick > chance or WorldLayout.blocked(x, z, 2.0) or WorldSites.keeps_clear(x, z, 2.0):
			continue
		var collide: bool = r < COLLISION_RADIUS and scale * piece.aabb.size.y > 0.5
		var node := _rock(piece, x, z, scale, yaw, rng.randf_range(0.2, 0.35), collide)
		node.visibility_range_end = 130.0 + 100.0 * scale
		# Only the bigger ones are worth a shadow.
		if scale * piece.aabb.size.y < 1.0:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		placed += 1


## Pebbles and small stones along the edges of the trodden paths and,
## more sparsely, over the valley floor. No collision.
func _place_pebbles(rng: RandomNumberGenerator) -> void:
	var meshes := []
	for k in 6:
		meshes.append(_pebble_mesh(rng.randi()))
	var material := StandardMaterial3D.new()
	var source: BaseMaterial3D = VegetationAssets.pieces("rock_moss_set_02")[0].mesh.surface_get_material(0)
	material.albedo_texture = source.albedo_texture
	material.albedo_color = Color(0.86, 0.84, 0.8)
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * 2.2
	material.roughness = 0.9
	var xforms := []
	for k in meshes.size():
		xforms.append([])
	var tries := 0
	var placed := 0
	while placed < PEBBLES and tries < PEBBLES * 30:
		tries += 1
		var x := rng.randf_range(-30.0, 30.0)
		var z := rng.randf_range(-30.0, 30.0)
		var path := WorldLayout.path_amount(x, z)
		# Most sit in the band where a path meets the grass.
		var edge := 1.0 - absf(path - 0.4) / 0.4
		var chance := 0.04 + 0.9 * clampf(edge, 0.0, 1.0)
		if rng.randf() > chance or WorldLayout.blocked(x, z, 0.2) or WorldSites.water_amount(x, z) > 0.0:
			continue
		var scale := rng.randf_range(0.05, 0.16) * (1.6 if rng.randf() < 0.12 else 1.0)
		var n := WorldLayout.normal_at(x, z)
		var basis := Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3(rng.randf(), 0, rng.randf()).normalized(), rng.randf_range(-0.3, 0.3))
		basis = basis.scaled(Vector3(scale, scale * rng.randf_range(0.5, 0.8), scale * rng.randf_range(0.7, 1.1)))
		xforms[rng.randi() % meshes.size()].append(Transform3D(basis, Vector3(x, WorldLayout.height_at(x, z) - scale * 0.15, z)))
		placed += 1
	for k in meshes.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[k]
		mm.instance_count = xforms[k].size()
		for i in xforms[k].size():
			mm.set_instance_transform(i, xforms[k][i])
		var node := MultiMeshInstance3D.new()
		node.name = "Pebbles%d" % k
		node.multimesh = mm
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 70.0
		add_child(node)


func _rock(piece: Dictionary, x: float, z: float, scale: float, yaw: float, sink: float, collide: bool) -> MeshInstance3D:
	var aabb: AABB = piece.aabb
	var s: float = scale * piece.scale
	var n := WorldLayout.normal_at(x, z, maxf(aabb.size.x * s * 0.4, 0.5))
	# Half way between upright and the slope: rocks settle, they don't glue.
	var tilt := Vector3.UP.lerp(n, 0.7).normalized()
	var basis := (Basis(Quaternion(Vector3.UP, tilt)) * Basis(Vector3.UP, yaw)).scaled(Vector3.ONE * s)
	var ground := WorldLayout.height_at(x, z)
	var y := ground - aabb.position.y * s - aabb.size.y * s * sink
	var node := MeshInstance3D.new()
	node.mesh = piece.mesh
	node.transform = Transform3D(basis, Vector3(x, y, z))
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# Scanned rocks are dense: drop to their coarser LODs sooner.
	node.lod_bias = 0.4
	add_child(node)
	rock_count += 1
	if collide:
		var shape: Shape3D = _shapes.get(piece.mesh)
		if shape == null:
			shape = piece.mesh.create_convex_shape(true, false)
			_shapes[piece.mesh] = shape
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.transform = node.transform
		_body.add_child(collider)
	return node


## A low-poly pebble: a squashed, noise-dented icosphere.
func _pebble_mesh(seed: int) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 10
	sphere.rings = 6
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 0.9
	for i in verts.size():
		var v := verts[i]
		verts[i] = v * (1.0 + 0.28 * noise.get_noise_3dv(v * 1.7))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for idx in indices:
		st.add_vertex(verts[idx])
	st.index()
	st.generate_normals()
	return st.commit()
