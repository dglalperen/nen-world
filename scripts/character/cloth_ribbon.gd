class_name ClothRibbon
extends MeshInstance3D
## A cheap spring chain for anything that should swing: sash tails, coat and
## tunic panels, a ponytail, loose strands of hair. A few Verlet points hang
## from a bone, are pulled back toward their rest shape (stiff at the root,
## loose at the tip), fall with gravity, keep their length, and are pushed out
## of a few body capsules (thighs, hips, back) so they ride over the legs in a
## stride or a crouch instead of through them. Drawn as a flat strip (cloth)
## or a tapered tube (hair), rebuilt each frame in world space.
##
## Stepped from the rig's `skeleton_updated`, from the drawn
## (interpolated) pose, like AuraFlame. Offsets and directions are given in
## metres in the bone's frame (X Bot bones rest unrotated: +X the character's
## left, +Y up, +Z forward) and scale with the model.

var rig: Skeleton3D
var bone := -1
## Root position and rest direction in the bone's frame.
var anchor := Vector3.ZERO
var rest_dir := Vector3.DOWN
## Width axis in the bone's frame (strips).
var side := Vector3.RIGHT
var length := 0.3
var segments := 5
var width := 0.05
var width_end := 0.05
## A round tube (hair) instead of a flat strip.
var tube := false
## Strips: the side that faces out (bone frame); the normals are turned to it
## so a strip is lit from the outside whichever way it twists. Zero: as built.
var facing := Vector3.ZERO
## Pull toward the rest shape per step, at the root and at the tip.
var stiffness := 0.3
var stiffness_tip := 0.06
var damping := 0.92
var gravity := 6.0
## Flutter strength (sideways noise while moving).
var flutter := 0.4
## [bone_a, bone_b, radius (m)] capsules the points stay out of.
var colliders: Array = []

var _p := PackedVector3Array()
var _prev := PackedVector3Array()
var _mesh := ImmediateMesh.new()
var _time := 0.0
var _seed := 0.0
var _ready_sim := false


func setup(rig_: Skeleton3D, bone_name: String, mat: Material) -> void:
	rig = rig_
	bone = rig.find_bone("mixamorig_" + bone_name)
	mesh = _mesh
	material_override = mat
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_seed = randf() * 10.0
	_p.resize(segments + 1)
	_prev.resize(segments + 1)
	rig.skeleton_updated.connect(_on_skeleton_updated)


func _exit_tree() -> void:
	if rig and is_instance_valid(rig) and rig.skeleton_updated.is_connected(_on_skeleton_updated):
		rig.skeleton_updated.disconnect(_on_skeleton_updated)


func _enter_tree() -> void:
	if rig and is_instance_valid(rig) and not rig.skeleton_updated.is_connected(_on_skeleton_updated):
		rig.skeleton_updated.connect(_on_skeleton_updated)
	_ready_sim = false


func _on_skeleton_updated() -> void:
	if bone < 0 or not is_inside_tree():
		return
	global_transform = Transform3D.IDENTITY
	var dt := clampf(get_process_delta_time(), 0.0, 1.0 / 30.0)
	_time += dt
	var skel := rig.get_global_transform_interpolated()
	var pose := rig.get_bone_global_pose(bone)
	var frame := skel * pose
	var units := skel.basis.get_scale().x * 100.0 # world metres per rest metre
	var basis := frame.basis.orthonormalized()
	var root := frame * (anchor * 100.0)
	var dir := (basis * rest_dir).normalized()
	var seg := length * units / segments
	if not _ready_sim or root.distance_to(_p[0]) > 1.5:
		for i in segments + 1:
			_p[i] = root + dir * seg * i
			_prev[i] = _p[i]
		_ready_sim = true
	var caps := _capsules(skel, units)
	var speed := (root - _p[0]).length() / maxf(dt, 0.001)
	_p[0] = root
	_prev[0] = root
	var side_world := (basis * side).normalized()
	if dt > 0.0:
		for i in range(1, segments + 1):
			var f := float(i) / segments
			var v := (_p[i] - _prev[i]) * damping
			_prev[i] = _p[i]
			var wave := sin(_time * (7.0 + 3.0 * f) + _seed + f * 4.0)
			var push := side_world * wave * flutter * minf(speed, 6.0) * 0.02 * f
			_p[i] += v + Vector3.DOWN * gravity * dt * dt + push * dt
			var target := _p[i - 1] + dir * seg
			_p[i] = _p[i].lerp(target, lerpf(stiffness, stiffness_tip, f))
	for iteration in 2:
		for i in range(1, segments + 1):
			var d := _p[i] - _p[i - 1]
			var l := d.length()
			_p[i] = _p[i - 1] + (d / l * seg if l > 1e-6 else dir * seg)
			for cap: Array in caps:
				_p[i] = _push_out(_p[i], cap[0], cap[1], cap[2])
	_build(basis, units)


func _capsules(skel: Transform3D, units: float) -> Array:
	var out := []
	for c: Array in colliders:
		var a: int = c[0]
		var b: int = c[1]
		if a < 0 or b < 0:
			continue
		out.append([skel * rig.get_bone_global_pose(a).origin, skel * rig.get_bone_global_pose(b).origin,
			float(c[2]) * units])
	return out


static func _push_out(p: Vector3, a: Vector3, b: Vector3, r: float) -> Vector3:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
	var c := a + ab * t
	var d := p - c
	var l := d.length()
	if l >= r or l < 1e-6:
		return p
	return c + d / l * r


func _build(basis: Basis, units: float) -> void:
	_mesh.clear_surfaces()
	var n := segments + 1
	if tube:
		_build_tube(units)
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var side_world := (basis * side).normalized()
	var out := (basis * facing).normalized() if facing != Vector3.ZERO else Vector3.ZERO
	for i in n:
		var t := (_p[mini(i + 1, n - 1)] - _p[maxi(i - 1, 0)]).normalized()
		var s := (side_world - t * side_world.dot(t)).normalized()
		var w := lerpf(width, width_end, float(i) / (n - 1)) * units * 0.5
		var normal := t.cross(s).normalized()
		if out != Vector3.ZERO and normal.dot(out) < 0.0:
			normal = -normal
		_mesh.surface_set_normal(normal)
		_mesh.surface_set_uv(Vector2(0.0, float(i) / (n - 1)))
		_mesh.surface_add_vertex(_p[i] - s * w)
		_mesh.surface_set_normal(normal)
		_mesh.surface_set_uv(Vector2(1.0, float(i) / (n - 1)))
		_mesh.surface_add_vertex(_p[i] + s * w)
	_mesh.surface_end()


func _build_tube(units: float) -> void:
	const SIDES := 6
	var n := segments + 1
	var rings: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	var ref := Vector3.RIGHT
	for i in n:
		var t := (_p[mini(i + 1, n - 1)] - _p[maxi(i - 1, 0)]).normalized()
		var u := (ref - t * ref.dot(t)).normalized()
		if u.length_squared() < 0.5:
			u = t.cross(Vector3.FORWARD).normalized()
		var v := t.cross(u)
		var r := lerpf(width, width_end, float(i) / (n - 1)) * units * 0.5
		var ring := PackedVector3Array()
		var nr := PackedVector3Array()
		for k in SIDES:
			var a := TAU * k / SIDES
			var dir := u * cos(a) + v * sin(a)
			ring.append(_p[i] + dir * r)
			nr.append(dir)
		rings.append(ring)
		normals.append(nr)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n - 1:
		for k in SIDES:
			var k2 := (k + 1) % SIDES
			for idx: Array in [[i, k], [i + 1, k], [i + 1, k2], [i, k], [i + 1, k2], [i, k2]]:
				_mesh.surface_set_normal(normals[idx[0]][idx[1]])
				_mesh.surface_add_vertex(rings[idx[0]][idx[1]])
	# Close the tip.
	var tip := _p[n - 1]
	for k in SIDES:
		var k2 := (k + 1) % SIDES
		for v: Vector3 in [rings[n - 1][k], tip + (_p[n - 1] - _p[n - 2]).normalized() * width_end * units * 0.5, rings[n - 1][k2]]:
			_mesh.surface_set_normal((_p[n - 1] - _p[n - 2]).normalized())
			_mesh.surface_add_vertex(v)
	_mesh.surface_end()
