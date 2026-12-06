class_name RivalEnField
extends Node3D
## A rival's En, seen: the same faint sphere the player's En draws
## (shaders/en_field.gdshader: rising smoke, ripples, a bright wavefront
## while it grows, a soft glow where it passes through the ground), sized by
## its AuraFlow's en_radius. A rival working a buried slip spreads it where
## you can watch; feeling for slips this way is how it finds them.
##
## Visual only (the rival's sensing is the SlipSource check). Hidden with the
## body off-screen; Low quality draws a coarser sphere.

const FIELD_SHADER := preload("res://shaders/en_field.gdshader")
const CENTER_HEIGHT := 0.95

var flow: AuraFlow
var noise: Texture3D
var _sphere: MeshInstance3D
var _material: ShaderMaterial
var _last := 0.0
var _growth := 0.0


func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = FIELD_SHADER
	_material.set_shader_parameter("color", Color(0.92, 0.96, 1.0))
	if noise:
		_material.set_shader_parameter("noise_tex", noise)
	var low := GraphicsQuality.level(&"effects") <= GraphicsQuality.LOW
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 32 if low else 64
	mesh.rings = 16 if low else 32
	_sphere = MeshInstance3D.new()
	_sphere.name = "EnField"
	_sphere.mesh = mesh
	_sphere.material_override = _material
	_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sphere.top_level = true
	_sphere.visible = false
	add_child(_sphere)


func _process(delta: float) -> void:
	var r := flow.en_radius if flow else 0.0
	_sphere.visible = r > 0.05
	if not _sphere.visible:
		_last = 0.0
		_growth = 0.0
		return
	_growth = move_toward(_growth, 1.0 if r > _last + 0.001 else 0.0, delta * 3.0)
	_last = r
	_sphere.global_position = (get_parent() as Node3D).global_position + Vector3.UP * CENTER_HEIGHT
	_sphere.scale = Vector3.ONE * r
	_material.set_shader_parameter("strength", smoothstep(0.3, 1.6, r))
	_material.set_shader_parameter("growth", _growth)
	_material.set_shader_parameter("radius", r)
