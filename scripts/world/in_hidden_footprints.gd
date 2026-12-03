class_name InHiddenFootprints
extends InHiddenPiece
## A trail of footprints left in aura by someone who walked here under In.
## Gyo shows them: they draw themselves from the start of the trail outward,
## the older ones fainter, and a slow pulse keeps running toward where the
## walker stopped. The trail ends in a pair of prints standing side by side.
##
## The path is a quadratic Bézier, given in the parent's space; the node itself
## should sit near the trail's middle so Gyo's distance falloff is fair.

const SHADER := preload("res://shaders/in_footprint.gdshader")

@export var start := Vector3(-0.9, 0, 2.6)
@export var bend := Vector3(-2.4, 0, 10.6)
@export var end := Vector3(-9.15, 0, 12.25)
## Distance (m) between successive prints.
@export var stride := 0.7
## Half the distance (m) between left and right feet.
@export var gait_width := 0.11
## Print plane size (m); the sole itself is about 0.1 x 0.3.
@export var print_size := Vector2(0.26, 0.42)
## Height (m) above the ground, enough to never z-fight.
@export var lift := 0.012


func _build() -> void:
	var material := _aura_material(SHADER)
	var mesh := PlaneMesh.new()
	mesh.size = print_size
	var points := _sample_path()
	var count := points.size()
	for i in count:
		var p: Vector3 = points[i]
		var ahead: Vector3 = points[mini(i + 1, count - 1)] - points[maxi(i - 1, 0)]
		var forward := Vector3(ahead.x, 0, ahead.z).normalized()
		var right := forward.cross(Vector3.UP)
		var side := 1.0 if i % 2 == 0 else -1.0
		var jitter := sin(i * 12.9898) * 0.07
		_place(mesh, material, p + right * side * gait_width, forward.rotated(Vector3.UP, jitter - side * 0.06), side, float(i) / count, i)
	# Standing still at the end: both feet together, facing the destination.
	var last: Vector3 = points[count - 1]
	var facing := (end - last).normalized()
	if facing.length() < 0.5:
		facing = (end - points[count - 2]).normalized()
	var across := facing.cross(Vector3.UP)
	var stand := last + facing * stride * 0.6
	_place(mesh, material, stand - across * gait_width, facing.rotated(Vector3.UP, 0.08), -1.0, 1.0, count)
	_place(mesh, material, stand + across * gait_width, facing.rotated(Vector3.UP, -0.08), 1.0, 1.0, count + 1)


func _place(mesh: Mesh, material: Material, at: Vector3, forward: Vector3, side: float, order: float, index: int) -> void:
	var print_node := _aura_mesh(mesh, material)
	var local := at - position
	print_node.transform = Transform3D(Basis.looking_at(forward, Vector3.UP), Vector3(local.x, lift, local.z))
	print_node.set_instance_shader_parameter(&"side", side)
	print_node.set_instance_shader_parameter(&"order", order)
	print_node.set_instance_shader_parameter(&"seed", fposmod(index * 0.6180339, 1.0))


## Evenly spaced points (by arc length) along the Bézier, stopping short of
## its end so the final standing pair has room.
func _sample_path() -> PackedVector3Array:
	var dense := PackedVector3Array()
	for i in 201:
		var k := i / 200.0
		dense.append(start.lerp(bend, k).lerp(bend.lerp(end, k), k))
	var points := PackedVector3Array([dense[0]])
	var carried := 0.0
	for i in range(1, dense.size()):
		carried += dense[i].distance_to(dense[i - 1])
		if carried >= stride:
			points.append(dense[i])
			carried = 0.0
	if points[points.size() - 1].distance_to(end) < stride * 0.8:
		points.remove_at(points.size() - 1)
	return points
