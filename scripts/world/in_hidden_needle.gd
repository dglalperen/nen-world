class_name InHiddenNeedle
extends InHiddenPiece
## A plain wooden crate with a needle of aura driven into it at an angle, the
## kind of thing a concealed attack leaves behind. Without Gyo it is only a
## crate. With it: a bright, slender spike with a smoky haze around it, a glow
## where it pierced the lid, and wisps curling off its length.

const AURA_SHADER := preload("res://shaders/in_aura.gdshader")

@export var crate_size := 0.9
@export var crate_color := Color(0.80, 0.58, 0.34)
## Length (m) of the needle that sticks out of the lid.
@export var needle_length := 0.85
## Tilt from vertical, and the direction it leans (yaw), in degrees.
@export var tilt_degrees := 38.0
@export var lean_yaw_degrees := 205.0
## Where it went in, on the lid, relative to the lid's centre.
@export var entry := Vector2(0.17, -0.12)


func _build() -> void:
	var body := StaticBody3D.new()
	body.position.y = crate_size * 0.5
	add_child(body)
	# The same plank crate as the props yard's, so nothing marks this one out.
	body.add_child(ArchPieces.crate(crate_size, 7.4))
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE * crate_size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)

	# Pivot at the entry point; its +Y is the needle's axis, pointing out.
	var pivot := Node3D.new()
	pivot.position = Vector3(entry.x, crate_size, entry.y)
	pivot.rotation_order = EULER_ORDER_YXZ
	pivot.rotation = Vector3(deg_to_rad(tilt_degrees), deg_to_rad(lean_yaw_degrees), 0)
	add_child(pivot)

	# Core: a slender spike, thickest just above the lid, tapering to the end.
	var core_mesh := CylinderMesh.new()
	core_mesh.top_radius = 0.003
	core_mesh.bottom_radius = 0.014
	core_mesh.height = needle_length
	core_mesh.radial_segments = 12
	var core := _aura_material(AURA_SHADER)
	core.set_shader_parameter(&"volume", 1.0)
	core.set_shader_parameter(&"energy", 3.0)
	core.set_shader_parameter(&"smokiness", 0.15)
	core.set_shader_parameter(&"noise_scale", 18.0)
	_aura_mesh(core_mesh, core, pivot).position.y = needle_length * 0.5

	# Haze: a wider soft cone around it.
	var haze_mesh := CylinderMesh.new()
	haze_mesh.top_radius = 0.05
	haze_mesh.bottom_radius = 0.11
	haze_mesh.height = needle_length * 1.05
	haze_mesh.radial_segments = 16
	var haze := _aura_material(AURA_SHADER)
	haze.set_shader_parameter(&"volume", 1.0)
	haze.set_shader_parameter(&"opacity", 0.9)
	haze.set_shader_parameter(&"smokiness", 0.85)
	haze.set_shader_parameter(&"noise_scale", 9.0)
	haze.set_shader_parameter(&"energy", 1.5)
	_aura_mesh(haze_mesh, haze, pivot).position.y = needle_length * 0.5

	# Glow on the lid where it went in.
	var disc_mesh := PlaneMesh.new()
	disc_mesh.size = Vector2(0.55, 0.55)
	var disc := _aura_material(AURA_SHADER)
	disc.set_shader_parameter(&"disc", 1.0)
	disc.set_shader_parameter(&"noise_scale", 14.0)
	disc.set_shader_parameter(&"energy", 1.7)
	var glow := _aura_mesh(disc_mesh, disc)
	glow.position = Vector3(entry.x, crate_size + 0.004, entry.y)

	_wisp_emitter(pivot, Vector3(0, needle_length * 0.45, 0), Vector3(0.03, needle_length * 0.4, 0.03), 22, 0.14)
