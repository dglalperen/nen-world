class_name HeldObjectDebris
extends RigidBody3D
## What is left when a held object or a board breaks: loose pieces that fall,
## knock about and fade away after a while, and one-shot bursts of splinters
## or grit. Debris never strikes and can't be picked up.

const LIFETIME := 9.0
const FADE := 1.5

var _age := 0.0
var _meshes: Array[GeometryInstance3D] = []


## A falling piece: `mesh` with `material` at `center` / `basis_`, a box
## collider of `half_extents`, thrown with `velocity` and `spin`.
static func piece(scene: Node, mesh: Mesh, material: Material, center: Vector3, basis_: Basis,
		half_extents: Vector3, velocity: Vector3, spin: Vector3, surface := "wood") -> HeldObjectDebris:
	var body := HeldObjectDebris.new()
	body.mass = 0.2
	body.set_meta(&"surface", surface)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = half_extents * 2.0
	shape.shape = box
	body.add_child(shape)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	body.add_child(visual)
	body._meshes.append(visual)
	scene.add_child(body)
	body.global_transform = Transform3D(basis_, center)
	body.reset_physics_interpolation()
	body.linear_velocity = velocity
	body.angular_velocity = spin
	return body


## A small stone shard (a squashed, rough little sphere).
static func shard(scene: Node, at: Vector3, size: float, velocity: Vector3) -> HeldObjectDebris:
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 1.4
	mesh.radial_segments = 6
	mesh.rings = 3
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.45, 0.44, 0.42)
	material.roughness = 0.8
	var basis_ := Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU))
	return piece(scene, mesh, material, at, basis_, Vector3.ONE * size * 0.7, velocity,
		Vector3(randf_range(-10, 10), randf_range(-10, 10), randf_range(-10, 10)), "stone")


## A burst of splinters (or grit) at `at`, thrown along `direction`.
static func splinters(scene: Node, at: Vector3, direction: Vector3, tint: Color) -> void:
	var burst := CPUParticles3D.new()
	burst.amount = 26
	burst.lifetime = 0.9
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.local_coords = false
	burst.direction = direction.normalized() if direction.length_squared() > 0.01 else Vector3.UP
	burst.spread = 55.0
	burst.initial_velocity_min = 1.5
	burst.initial_velocity_max = 4.5
	burst.gravity = Vector3(0, -9.0, 0)
	burst.angular_velocity_min = -720.0
	burst.angular_velocity_max = 720.0
	burst.scale_amount_min = 0.5
	burst.scale_amount_max = 1.4
	var chip := BoxMesh.new()
	chip.size = Vector3(0.008, 0.035, 0.004)
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.7
	chip.material = material
	burst.mesh = chip
	scene.add_child(burst)
	burst.global_position = at
	burst.emitting = true
	burst.finished.connect(burst.queue_free)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age > LIFETIME - FADE:
		var t := clampf((_age - (LIFETIME - FADE)) / FADE, 0.0, 1.0)
		for mesh in _meshes:
			mesh.transparency = t
	if _age > LIFETIME:
		queue_free()
