class_name VegetationAssets
## Loads the Poly Haven models under assets/models/vegetation and hands out
## their meshes, re-dressed with the wind-aware vegetation shaders.

const ROOT := "res://assets/models/vegetation/"

static var _cache := {}


## The meshes in a model: [{mesh, scale (the node's scale), aabb}], each
## mesh used in its own space (the pieces are laid out side by side).
static func pieces(id: String) -> Array:
	if _cache.has(id):
		return _cache[id]
	var scene: PackedScene = load(ROOT + id + "/" + id + ".gltf")
	var root := scene.instantiate()
	var out := []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var scale := mi.global_transform.basis.get_scale().x if mi.is_inside_tree() else _scale_of(mi)
		out.append({"mesh": mi.mesh, "scale": scale, "aabb": mi.mesh.get_aabb(), "name": String(mi.name)})
	root.free()
	_cache[id] = out
	return out


static func _scale_of(node: Node3D) -> float:
	var s := 1.0
	var n: Node = node
	while n is Node3D:
		s *= (n as Node3D).scale.x
		n = n.get_parent()
	return s


## A foliage material for a Poly Haven plant (its albedo and normal map),
## swaying with the wind and, if `interact`, bending away from the player.
static func plant_material(id: String, height: float, flex: float, interact: float, tint := Color(1, 1, 1)) -> ShaderMaterial:
	var source: BaseMaterial3D = pieces(id)[0].mesh.surface_get_material(0)
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/vegetation_foliage.gdshader")
	material.set_shader_parameter("albedo_tex", source.albedo_texture)
	material.set_shader_parameter("normal_tex", source.normal_texture)
	material.set_shader_parameter("use_normal_map", source.normal_texture != null)
	material.set_shader_parameter("normal_depth", 0.8)
	material.set_shader_parameter("plant_height", height)
	material.set_shader_parameter("flex", flex)
	material.set_shader_parameter("flex_from_color", 0.0)
	material.set_shader_parameter("interact", interact)
	material.set_shader_parameter("alpha_cut", 0.4)
	material.set_shader_parameter("far_alpha_cut", 0.4)
	material.set_shader_parameter("backlight", 0.5)
	material.set_shader_parameter("ao_amount", 0.0)
	material.set_shader_parameter("tint", tint)
	return material
