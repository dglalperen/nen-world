class_name HeldObjectRack
extends Node3D
## Things to pick up in the props yard: a timber rack of bamboo staves, a
## shallow tray of river stones and a board-breaking stand beside them.
## Original props, built in code. Placed once per world by
## HeldObjectHands (`ensure`), on the ground west of the crates.
##
## The rack restocks: a slot whose stave or stone was broken, or carried off
## and left elsewhere, gets a new one after RESTOCK_TIME (while there aren't
## already plenty lying about).

const RESTOCK_TIME := 6.0
const MAX_LOOSE := 14
## Where it stands in the sandbox (west of the props yard), facing east.
const SPOT := Vector3(-21.6, 0, -1.6)
const STICK_SLOTS := 4
const STONE_SLOTS := 5

## Per slot: [kind, local transform, object or null, seconds empty].
var _slots: Array = []
var stack: HeldObjectStack
var _wood: StandardMaterial3D


## Adds the rack to `scene` if it is the sandbox world and has none yet.
static func ensure(scene: Node) -> void:
	if scene == null or scene.get_node_or_null(^"Level") == null or scene.has_node(^"HeldObjectRack"):
		return
	var rack := HeldObjectRack.new()
	rack.name = "HeldObjectRack"
	scene.add_child(rack)
	rack.global_position = SPOT
	rack.rotation.y = PI * 0.5
	rack.settle_on_ground.call_deferred()


## Drops the rack onto whatever ground is under it.
func settle_on_ground() -> void:
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 5.0, global_position + Vector3.DOWN * 5.0)
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		global_position.y = (hit.position as Vector3).y
	_build()
	for i in _slots.size():
		_restock(i)


func _process(delta: float) -> void:
	for i in _slots.size():
		var slot: Array = _slots[i]
		var object: HeldObject = slot[2]
		var gone := object == null or not is_instance_valid(object) or object.broken or object.held \
			or object.global_position.distance_to(global_transform * (slot[1] as Transform3D).origin) > 0.6
		if not gone:
			slot[3] = 0.0
			continue
		slot[3] += delta
		if slot[3] >= RESTOCK_TIME and get_tree().get_nodes_in_group(&"holdable").size() < MAX_LOOSE:
			_restock(i)


func _restock(index: int) -> void:
	var slot: Array = _slots[index]
	var object := HeldObject.new()
	object.kind = slot[0]
	get_parent().add_child(object)
	object.global_transform = global_transform * (slot[1] as Transform3D)
	object.reset_physics_interpolation()
	# Racked, it waits in place until a hand takes it.
	object.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	object.freeze = true
	slot[2] = object
	slot[3] = 0.0


func _build() -> void:
	_wood = StandardMaterial3D.new()
	_wood.albedo_color = Color(0.36, 0.26, 0.18)
	_wood.roughness = 0.85
	var body := StaticBody3D.new()
	body.name = "Frame"
	body.set_meta(&"surface", "wood")
	add_child(body)
	# Two posts and a crossbar; the staves lean on the bar from the front.
	for x: float in [-0.55, 0.55]:
		_beam(body, Vector3(0.07, 1.0, 0.07), Vector3(x, 0.5, 0))
		_beam(body, Vector3(0.09, 0.06, 0.5), Vector3(x, 0.03, 0))
	_beam(body, Vector3(1.25, 0.06, 0.07), Vector3(0, 0.92, 0))
	_beam(body, Vector3(1.25, 0.05, 0.12), Vector3(0, 0.08, 0.2))
	for i in STICK_SLOTS:
		var x := -0.4 + i * (0.8 / (STICK_SLOTS - 1))
		var lean := Basis(Vector3.RIGHT, deg_to_rad(-14.0)) * Basis(Vector3.UP, randf_range(-0.3, 0.3))
		var foot := Vector3(x, 0.11, 0.22)
		_slots.append([HeldObject.Kind.STICK, Transform3D(lean, foot), null, 0.0])
	# The stone tray, to the rack's right.
	_beam(body, Vector3(0.6, 0.06, 0.4), Vector3(1.05, 0.03, 0.1))
	for side: float in [-1.0, 1.0]:
		_beam(body, Vector3(0.6, 0.08, 0.03), Vector3(1.05, 0.08, 0.1 + side * 0.185))
		_beam(body, Vector3(0.03, 0.08, 0.4), Vector3(1.05 + side * 0.285, 0.08, 0.1))
	for i in STONE_SLOTS:
		var p := Vector3(0.88 + (i % 3) * 0.16, 0.13, 0.02 + (i / 3) * 0.16 + (i % 2) * 0.03)
		_slots.append([HeldObject.Kind.STONE, Transform3D(Basis.IDENTITY, p), null, 0.0])
	# The breaking stand, a little way to the left.
	stack = HeldObjectStack.new()
	stack.name = "BreakingStand"
	add_child(stack)
	stack.position = Vector3(-1.8, 0, 0.3)


func _beam(body: StaticBody3D, size: Vector3, at: Vector3) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _wood
	mesh.position = at
	body.add_child(mesh)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = at
	body.add_child(collision)
