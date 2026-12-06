class_name IslandBuilder
extends Node3D
## Shared helpers for the island's builders (town, landmarks, piers): solid
## bodies with a footstep surface, merged meshes with a visibility range,
## and lantern points the night lights pick up (IslandLights).


## A static body at `xform` with a box of `size` (centre offset `offset`).
func solid_box(xform: Transform3D, size: Vector3, offset := Vector3.ZERO, surface := "stone", parent: Node = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.transform = xform
	body.add_to_group(&"arch_solid")
	body.set_meta("surface", surface)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = offset
	body.add_child(col)
	(parent if parent else self).add_child(body)
	return body


## A static cylinder (posts, lanterns, wells).
func solid_cylinder(at: Vector3, radius: float, height: float, surface := "stone", parent: Node = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	body.add_to_group(&"arch_solid")
	body.set_meta("surface", surface)
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = height * 0.5
	body.add_child(col)
	(parent if parent else self).add_child(body)
	return body


## A mesh instance at `xform`, drawn out to `range_end` metres (0 = always).
func mesh_at(mesh: Mesh, xform: Transform3D, range_end := 0.0, parent: Node = null, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xform
	if range_end > 0.0:
		mi.visibility_range_end = range_end
		mi.visibility_range_end_margin = 6.0
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	(parent if parent else self).add_child(mi)
	return mi


## A point that lights up at dusk (IslandLights reads the group).
func lantern_point(world: Vector3, energy := 1.0, reach := 7.0, color := Color(1.0, 0.68, 0.36)) -> void:
	var marker := Marker3D.new()
	marker.add_to_group(&"island_lantern")
	marker.set_meta("energy", energy)
	marker.set_meta("reach", reach)
	marker.set_meta("color", color)
	add_child(marker)
	marker.global_position = world


## The ground height under (x, z) (the pier's deck included).
static func ground(x: float, z: float) -> float:
	return IslandLayout.height_at(x, z)


## A flat textured rectangle (paving, planks) at height y over `rect`.
static func flat(m: ArchMesh.Merger, material: Material, rect: Rect2, y: float) -> void:
	var a := Vector3(rect.position.x, y, rect.position.y)
	var b := Vector3(rect.end.x, y, rect.position.y)
	var c := Vector3(rect.end.x, y, rect.end.y)
	var d := Vector3(rect.position.x, y, rect.end.y)
	var pos := PackedVector3Array([a, b, c, a, c, d])
	var nrm := PackedVector3Array()
	var uvs := PackedVector2Array()
	for v in pos:
		nrm.append(Vector3.UP)
		uvs.append(Vector2(v.x, v.z))
	m.tris(material, pos, nrm, uvs)
