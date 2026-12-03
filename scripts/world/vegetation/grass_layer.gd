class_name GrassLayer
extends Node3D
## One ring of GPU grass around the camera. All chunks share one MultiMesh
## (a grid of tufts over one chunk); the chunk nodes are moved to the cells
## around the camera as it travels, and the shader does the rest (placement,
## density, height, fade, wind). Nothing is generated per chunk on the CPU.

var chunk_size := 8.0
## Patch size: the grid step of the instances.
var spacing := 1.2
var radius := 26.0
var _multimesh: MultiMesh
var _material: ShaderMaterial
var _chunks := {}
var _pool: Array[MultiMeshInstance3D] = []
var _centre := Vector2i(1 << 20, 0)


## `mesh` is a patch `patch_size` metres wide of tufts `tuft_spacing` apart.
func setup(mesh: Mesh, material: ShaderMaterial, chunk: float, patch_size: float, tuft_spacing: float, reach: float) -> void:
	chunk_size = chunk
	spacing = patch_size
	radius = reach
	_material = material
	_material.set_shader_parameter("spacing", tuft_spacing)
	var per_side := int(round(chunk_size / spacing))
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.mesh = mesh
	_multimesh.instance_count = per_side * per_side
	var buffer := PackedFloat32Array()
	buffer.resize(per_side * per_side * 12)
	var k := 0
	for j in per_side:
		for i in per_side:
			buffer[k + 0] = 1.0
			buffer[k + 3] = i * spacing
			buffer[k + 5] = 1.0
			buffer[k + 10] = 1.0
			buffer[k + 11] = j * spacing
			k += 12
	_multimesh.buffer = buffer


func update(camera_position: Vector3) -> void:
	var centre := Vector2i(floori(camera_position.x / chunk_size), floori(camera_position.z / chunk_size))
	if centre == _centre:
		return
	_centre = centre
	var reach := ceili(radius / chunk_size) + 1
	var wanted := {}
	var cam := Vector2(camera_position.x, camera_position.z)
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var key := centre + Vector2i(dx, dz)
			var rect := Rect2(Vector2(key) * chunk_size, Vector2.ONE * chunk_size)
			var nearest := cam.clamp(rect.position, rect.end)
			if nearest.distance_to(cam) < radius + 2.0:
				wanted[key] = true
	for key: Vector2i in _chunks.keys():
		if not wanted.has(key):
			var node: MultiMeshInstance3D = _chunks[key]
			node.visible = false
			_pool.append(node)
			_chunks.erase(key)
	for key: Vector2i in wanted:
		if _chunks.has(key):
			continue
		var node: MultiMeshInstance3D
		if _pool.is_empty():
			node = MultiMeshInstance3D.new()
			node.multimesh = _multimesh
			node.material_override = _material
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			add_child(node)
		else:
			node = _pool.pop_back()
			node.visible = true
		var corner := Vector2(key) * chunk_size
		node.position = Vector3(corner.x, 0.0, corner.y)
		node.custom_aabb = _chunk_aabb(corner)
		_chunks[key] = node


func _chunk_aabb(corner: Vector2) -> AABB:
	var lo := INF
	var hi := -INF
	for sz in 3:
		for sx in 3:
			var h := WorldLayout.height_at(corner.x + sx * chunk_size * 0.5, corner.y + sz * chunk_size * 0.5)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return AABB(Vector3(-1.0, lo - 1.5, -1.0), Vector3(chunk_size + 2.0, hi - lo + 3.5, chunk_size + 2.0))
