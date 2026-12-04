class_name EcRibbon
extends RefCounted
## Camera-facing ribbons through a list of points, drawn into an
## ImmediateMesh (a beam's core and smoke sheath, a cord). Two UV layouts,
## matching the existing aura shaders:
##   ALONG_X  UV.x 0..1 along, UV.y 0/1 across (hatsu_emission_trail)
##   ALONG_Y  UV.x 0/1 across, UV.y 0..1 along (hatsu_manipulation_line,
##            which also reads UV2 = (flow, flash))

enum Layout { ALONG_X, ALONG_Y }


## Adds one triangle strip to `mesh` (call mesh.clear_surfaces() first).
## `widths` and `alphas` are per point (half-widths in metres); `eye` the
## camera position.
static func strip(mesh: ImmediateMesh, material: Material, points: PackedVector3Array,
		widths: PackedFloat32Array, alphas: PackedFloat32Array, eye: Vector3, layout: Layout,
		uv2 := Vector2.ZERO) -> void:
	var count := points.size()
	if count < 2:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, material)
	for i in count:
		var p := points[i]
		var tangent := points[mini(i + 1, count - 1)] - points[maxi(i - 1, 0)]
		var side := tangent.cross(eye - p)
		if side.length_squared() < 1e-10:
			side = tangent.cross(Vector3.UP)
			if side.length_squared() < 1e-10:
				side = Vector3.RIGHT
		side = side.normalized()
		var along := float(i) / float(count - 1)
		for edge in 2:
			var across := float(edge)
			mesh.surface_set_color(Color(1, 1, 1, alphas[i]))
			if layout == Layout.ALONG_X:
				mesh.surface_set_uv(Vector2(along, across))
			else:
				mesh.surface_set_uv(Vector2(across, along))
			mesh.surface_set_uv2(uv2)
			mesh.surface_add_vertex(p + side * widths[i] * (across * 2.0 - 1.0))
	mesh.surface_end()


## A MeshInstance3D for ribbons: top level, no shadow, wide cull margin.
static func instance(parent: Node, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = ImmediateMesh.new()
	mi.material_override = material
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 60.0
	parent.add_child(mi)
	mi.global_transform = Transform3D.IDENTITY
	return mi
