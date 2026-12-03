class_name InHiddenPiece
extends Node3D
## Base for aura hidden with In: invisible to normal sight, revealed by Gyo.
##
## GyoVision calls `set_gyo_reveal(t)` every frame Gyo is up (t 0..1, already
## eased and distance-weighted) and once with 0 when it ends. A piece registers
## the materials and nodes that are pure aura; at t = 0 those nodes are hidden
## outright (no cost, no stray pixels), above that every material gets the
## eased value as its `reveal` uniform and does its own condensing.
##
## Subclasses build themselves in `_build()` and may react in `_on_reveal(t)`.

const WISP_SHADER := preload("res://shaders/in_wisp.gdshader")

## Seconds of extra smoothing on top of Gyo's own easing, so aura condenses
## rather than snapping when the falloff or Gyo strength jumps.
@export var reveal_smoothing := 0.12

var reveal := 0.0
var _target := 0.0
var _materials: Array[ShaderMaterial] = []
var _aura_nodes: Array[Node3D] = []
var _emitters: Array[GPUParticles3D] = []


func _ready() -> void:
	add_to_group(&"in_hidden")
	_build()
	_apply(0.0)


func _process(delta: float) -> void:
	if is_equal_approx(reveal, _target):
		return
	var rate := 1.0 / maxf(reveal_smoothing, 0.001)
	reveal = lerpf(reveal, _target, 1.0 - exp(-rate * delta))
	if absf(reveal - _target) < 0.002:
		reveal = _target
	_apply(reveal)


## Gyo entry point. `t` is how clearly the viewer's Gyo sees this piece.
func set_gyo_reveal(t: float) -> void:
	_target = clampf(t, 0.0, 1.0)


## Override: create meshes and materials, registering them with `_track_*`.
func _build() -> void:
	pass


## Override for anything beyond the `reveal` uniform (particles, lights).
func _on_reveal(_t: float) -> void:
	pass


func _track_material(material: ShaderMaterial) -> ShaderMaterial:
	_materials.append(material)
	return material


func _track_node(node: Node3D) -> Node3D:
	_aura_nodes.append(node)
	return node


func _apply(t: float) -> void:
	var shown := t > 0.001
	for node in _aura_nodes:
		node.visible = shown
	for material in _materials:
		material.set_shader_parameter(&"reveal", t)
	for emitter in _emitters:
		emitter.emitting = shown
		emitter.amount_ratio = clampf(t * 1.5, 0.0, 1.0)
	_on_reveal(t)


## Shader material with `shader`, tracked so it receives `reveal`.
func _aura_material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return _track_material(material)


## A mesh that is pure aura: hidden until revealed.
func _aura_mesh(mesh: Mesh, material: Material, parent: Node3D = self) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	_track_node(instance)
	return instance


## Wisps peeling off the aura and drifting up. Emits from a box of half-size
## `extents` around `at` (in `parent`'s space); runs only while revealed.
func _wisp_emitter(parent: Node3D, at: Vector3, extents: Vector3, amount: int, puff_size: float) -> GPUParticles3D:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = extents
	process.direction = Vector3.UP
	process.spread = 25.0
	process.initial_velocity_min = 0.04
	process.initial_velocity_max = 0.14
	process.gravity = Vector3(0.0, 0.22, 0.0)
	process.damping_min = 0.05
	process.damping_max = 0.15
	process.scale_min = puff_size * 0.6
	process.scale_max = puff_size * 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 1.6))
	var grow_texture := CurveTexture.new()
	grow_texture.curve = grow
	process.scale_curve = grow_texture
	var fade := Gradient.new()
	fade.set_color(0, Color(0.92, 0.96, 1.0, 0.0))
	fade.set_color(1, Color(0.92, 0.96, 1.0, 0.0))
	fade.add_point(0.2, Color(0.92, 0.96, 1.0, 0.5))
	fade.add_point(0.6, Color(0.92, 0.96, 1.0, 0.25))
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade
	process.color_ramp = fade_texture

	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var material := _aura_material(WISP_SHADER)
	quad.material = material

	# Never set `name` on GPUParticles3D before add_child (4.7 leaks its shader).
	var emitter := GPUParticles3D.new()
	emitter.process_material = process
	emitter.draw_pass_1 = quad
	emitter.amount = amount
	emitter.lifetime = 2.2
	emitter.preprocess = 2.0
	emitter.emitting = false
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.visibility_aabb = AABB(Vector3(-1.5, -0.5, -1.5), Vector3(3.0, 3.5, 3.0))
	emitter.position = at
	parent.add_child(emitter)
	_emitters.append(emitter)
	_track_node(emitter)
	return emitter
