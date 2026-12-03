class_name InHiddenThread
extends InHiddenPiece
## An ordinary pebble resting on a low pillar. To normal eyes there is nothing
## to it. Under Gyo it is wrapped in a smoky shell of concealed aura, wisps
## curl off it, and a thin thread of aura rises from it high into the air, the
## kind of marker someone would leave for whoever can see it.
##
## The pillar and pebble are physical and always visible; only the aura hides.

const GRID_SHADER := preload("res://shaders/proto_grid.gdshader")
const AURA_SHADER := preload("res://shaders/in_aura.gdshader")
const THREAD_SHADER := preload("res://shaders/in_thread.gdshader")

@export var pillar_height := 0.9
@export var pillar_radius := 0.26
@export var pillar_color := Color(0.62, 0.63, 0.66)
@export var stone_color := Color(0.36, 0.34, 0.33)
## Height (m) of the rising thread above the pebble.
@export var thread_height := 5.0


func _build() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var pillar := CylinderMesh.new()
	pillar.top_radius = pillar_radius * 0.9
	pillar.bottom_radius = pillar_radius
	pillar.height = pillar_height
	pillar.radial_segments = 24
	var pillar_mesh := MeshInstance3D.new()
	pillar_mesh.mesh = pillar
	pillar_mesh.position.y = pillar_height * 0.5
	pillar_mesh.material_override = ArchMaterials.get_material("granite_object")
	body.add_child(pillar_mesh)
	var shape := CylinderShape3D.new()
	shape.radius = pillar_radius
	shape.height = pillar_height
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = pillar_height * 0.5
	body.add_child(collision)

	# The pebble: flattened, a little off-centre, slightly turned.
	var stone_at := Vector3(0.03, pillar_height + 0.045, -0.02)
	var pebble := SphereMesh.new()
	pebble.radius = 0.08
	pebble.height = 0.16
	var stone := MeshInstance3D.new()
	stone.mesh = pebble
	stone.position = stone_at
	stone.scale = Vector3(1.25, 0.6, 0.95)
	stone.rotation.y = 0.6
	var stone_material := StandardMaterial3D.new()
	stone_material.albedo_color = stone_color
	stone_material.roughness = 0.85
	stone.material_override = stone_material
	add_child(stone)

	# Concealed shell around the pebble: a smoky rim and a soft inner glow.
	var shell_mesh := SphereMesh.new()
	shell_mesh.radius = 0.15
	shell_mesh.height = 0.3
	var rim := _aura_material(AURA_SHADER)
	rim.set_shader_parameter(&"noise_scale", 16.0)
	rim.set_shader_parameter(&"energy", 1.8)
	var shell := _aura_mesh(shell_mesh, rim)
	shell.position = stone_at + Vector3(0, 0.02, 0)
	shell.scale = Vector3(1.15, 0.8, 1.0)
	var glow := _aura_material(AURA_SHADER)
	glow.set_shader_parameter(&"volume", 1.0)
	glow.set_shader_parameter(&"noise_scale", 12.0)
	glow.set_shader_parameter(&"opacity", 0.55)
	glow.set_shader_parameter(&"energy", 1.4)
	var halo := SphereMesh.new()
	halo.radius = 0.24
	halo.height = 0.4
	var inner := _aura_mesh(halo, glow)
	inner.position = stone_at + Vector3(0, 0.05, 0)

	# The thread.
	var width := 1.2
	var thread := QuadMesh.new()
	thread.size = Vector2(width, thread_height)
	thread.center_offset = Vector3(0, thread_height * 0.5, 0)
	var thread_material := _aura_material(THREAD_SHADER)
	thread_material.set_shader_parameter(&"quad_size", Vector2(width, thread_height))
	thread_material.set_shader_parameter(&"seed", 2.7)
	var strand := _aura_mesh(thread, thread_material)
	strand.position = stone_at + Vector3(0, 0.03, 0)
	# The quad bends in the vertex shader; keep it from being culled early.
	strand.custom_aabb = AABB(Vector3(-1, 0, -1), Vector3(2, thread_height, 2))

	_wisp_emitter(self, stone_at + Vector3(0, 0.05, 0), Vector3(0.09, 0.03, 0.08), 14, 0.13)


func _grid_material(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GRID_SHADER
	material.set_shader_parameter(&"base_color", color)
	material.set_shader_parameter(&"line_color", color.darkened(0.35))
	return material
