class_name ValleyWater
extends Node3D
## The valley's water (WorldSites): a granite outcrop in the north-west with
## a spring pouring off a stone shelf into a pool, a stream winding south
## from the pool between stones, and a still pond at its end with a few
## lily pads. The outcrop and the larger stones are solid; the water is not
## (it is shallow: the player wades, shin-deep in the pool).
##
## The waterfall training spot parts the falling water round an aura shell:
## `set_part(centre, radius)`.

const WATER_SHADER := preload("res://shaders/world_water.gdshader")
const FALLS_SHADER := preload("res://shaders/world_falls.gdshader")
const POOL_Y := 0.3
const STREAM_Y := 0.1
const POND_Y := 0.13
## The falls: lip forward of FALLS, its height, width and launch speed.
const LIP_FORWARD := 1.2
const LIP_WIDTH := 1.35
const LAUNCH := 1.2

var falls_material: ShaderMaterial
var pool_material: ShaderMaterial
var falls_mesh: MeshInstance3D
var spray: GPUParticles3D
## Where the falling water meets the pool (world).
var impact := Vector3.ZERO
var _body: StaticBody3D
var _rng := RandomNumberGenerator.new()
var _ripple: NoiseTexture2D


func _ready() -> void:
	_rng.seed = 3131
	_body = StaticBody3D.new()
	_body.name = "Stones"
	_body.set_meta("surface", "rock")
	add_child(_body)
	_ripple = _ripple_texture()
	_build_outcrop()
	_build_pool()
	_build_stream()
	_build_pond()
	_build_falls()


func _water_material(still: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WATER_SHADER
	m.set_shader_parameter("ripple_normal", _ripple)
	m.set_shader_parameter("still", 1.0 if still else 0.0)
	return m


static func _ripple_texture() -> NoiseTexture2D:
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.as_normal_map = true
	tex.bump_strength = 6.0
	tex.generate_mipmaps = true
	var noise := FastNoiseLite.new()
	noise.seed = 66
	noise.frequency = 0.03
	noise.fractal_octaves = 3
	tex.noise = noise
	return tex


func _facing_basis() -> Basis:
	var f := WorldSites.FALLS_FACING
	return Basis(Vector3.UP, atan2(f.x, f.z))


func _rock(mesh: Mesh, xform: Transform3D, material: Material, collide: bool, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.transform = xform
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if collide:
		var shape := CollisionShape3D.new()
		shape.shape = mesh.create_trimesh_shape()
		shape.transform = xform
		_body.add_child(shape)
	return mi


# --- The outcrop ---------------------------------------------------------------------

func _build_outcrop() -> void:
	var facing := WorldSites.FALLS_FACING
	var basis := _facing_basis()
	var material := RockShapes.material("falls", 0.55)
	material.set_shader_parameter("wet_band", Vector4(WorldSites.FALLS.x, WorldSites.FALLS.z, 0.9, 0.0))
	material.set_shader_parameter("wet_dir", facing)
	# The main tor behind, with a recess under the lip.
	var tor := RockShapes.blob(Vector3(5.4, 6.6, 4.6), 2.8, 0.13, 11, 48,
		{"sink": 0.08, "carve": [Vector3(0, 0, 1), 0.72, 0.3, 0.8]})
	_rock(tor, Transform3D(basis, WorldSites.FALLS - facing * 2.9), material, true)
	# Shoulders either side, lower, and a few blocks fallen at the foot.
	var side := basis * Vector3.RIGHT
	for s: float in [-1.0, 1.0]:
		var shoulder := RockShapes.blob(Vector3(3.2, 3.6, 3.0), 2.6, 0.16, 20 + int(s), 36, {"sink": 0.1})
		var at := WorldSites.FALLS - facing * 1.6 + side * s * 4.3
		_rock(shoulder, Transform3D(basis.rotated(Vector3.UP, s * 0.4), at), material, true)
		var block := RockShapes.blob(Vector3(1.3, 1.0, 1.1), 2.4, 0.2, 30 + int(s), 24, {"sink": 0.2})
		_rock(block, Transform3D(Basis(Vector3.UP, s * 1.1), WorldSites.FALLS + facing * 0.8 + side * s * 2.9), material, true)
	# The shelf the water pours off.
	var shelf := RockShapes.blob(Vector3(1.25, 0.4, 1.1), 3.0, 0.1, 41, 24)
	_rock(shelf, Transform3D(basis, WorldSites.FALLS + facing * 0.35 + Vector3.UP * (WorldSites.FALLS_HEIGHT - 0.3)), material, true)


# --- Pool ------------------------------------------------------------------------------

func _build_pool() -> void:
	pool_material = _water_material(true)
	var centre := Vector3(WorldSites.POOL.x, POOL_Y, WorldSites.POOL.y)
	var mesh := _disc(WorldSites.POOL_RADIUS + 0.15, 56)
	var mi := MeshInstance3D.new()
	mi.name = "Pool"
	mi.mesh = mesh
	mi.material_override = pool_material
	mi.position = centre
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# Stones round the rim, leaving a gap where the stream leaves and one
	# where the trail comes down to the water.
	var stream_dir := (WorldSites.STREAM[0] as Vector2 - WorldSites.POOL).normalized()
	var trail_end: Vector2 = (WorldSites.TRAILS[1] as Array).back()
	var trail_dir := (trail_end - WorldSites.POOL).normalized()
	var meshes: Array[Mesh] = []
	for k in 4:
		meshes.append(RockShapes.blob(Vector3(0.5, 0.42, 0.42), 2.2, 0.22, 60 + k, 16))
	var count := 26
	for i in count:
		var a := TAU * i / count + _rng.randf_range(-0.06, 0.06)
		var dir := Vector2(cos(a), sin(a))
		if dir.dot(stream_dir) > 0.93 or dir.dot(trail_dir) > 0.96:
			continue
		var r := WorldSites.POOL_RADIUS + _rng.randf_range(0.0, 0.25)
		var at := Vector3(WorldSites.POOL.x + dir.x * r, 0.0, WorldSites.POOL.y + dir.y * r)
		if Vector2(at.x, at.z).distance_to(Vector2(WorldSites.FALLS.x, WorldSites.FALLS.z)) < 3.0:
			continue
		var s := _rng.randf_range(0.65, 1.15)
		var h := 0.42 * s * 0.6 + 0.1
		var xform := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * 0.75, s)), at + Vector3.UP * (0.42 * s * 0.75 * 0.45 - 0.08))
		_rock(meshes[i % meshes.size()], xform, RockShapes.material("stone", 0.35), false, false)
		# Low enough to step over.
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.38 * s
		cyl.height = minf(h, 0.36) * 2.0
		var col := CollisionShape3D.new()
		col.shape = cyl
		col.position = at
		_body.add_child(col)


func _disc(radius: float, segments: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 4
	for ring in rings:
		for i in segments:
			var a0 := TAU * i / segments
			var a1 := TAU * (i + 1) / segments
			var r0 := radius * ring / rings
			var r1 := radius * (ring + 1) / rings
			var quad := [Vector2(cos(a0), sin(a0)) * r0, Vector2(cos(a0), sin(a0)) * r1, Vector2(cos(a1), sin(a1)) * r1, Vector2(cos(a1), sin(a1)) * r0]
			for idx: int in [0, 2, 1, 0, 3, 2]:
				var p: Vector2 = quad[idx]
				st.set_color(Color(1.0 - p.length() / radius, 0, 0))
				st.set_normal(Vector3.UP)
				st.set_uv(p)
				st.add_vertex(Vector3(p.x, 0.0, p.y))
	return st.commit()


# --- Stream ----------------------------------------------------------------------------

## The stream's centre line, smoothed (Catmull-Rom), with its half width.
static func stream_curve(step := 0.5) -> Array:
	var pts: Array = WorldSites.STREAM
	var widths: Array = WorldSites.STREAM_WIDTH
	var out: Array = []
	for i in pts.size() - 1:
		var p0: Vector2 = pts[maxi(i - 1, 0)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[mini(i + 2, pts.size() - 1)]
		var n := maxi(int(p1.distance_to(p2) / step), 1)
		for k in n:
			var t := float(k) / n
			var t2 := t * t
			var t3 := t2 * t
			var p := 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
			out.append([p, lerpf(widths[i], widths[i + 1], t)])
	out.append([pts.back(), widths.back()])
	return out


func _build_stream() -> void:
	var curve := stream_curve()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := 0.0
	var rows: Array = []
	for i in curve.size():
		var p: Vector2 = curve[i][0]
		var w: float = curve[i][1]
		var tangent: Vector2 = ((curve[mini(i + 1, curve.size() - 1)][0] as Vector2) - (curve[maxi(i - 1, 0)][0] as Vector2)).normalized()
		var normal := Vector2(-tangent.y, tangent.x)
		if i > 0:
			along += p.distance_to(curve[i - 1][0])
		rows.append([p + normal * (w + 0.15), p - normal * (w + 0.15), along])
	for i in rows.size() - 1:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		var verts := [[a[0], 0.0, a[2]], [a[1], 1.0, a[2]], [b[1], 1.0, b[2]], [b[0], 0.0, b[2]]]
		for idx: int in [0, 1, 2, 0, 2, 3]:
			var v: Array = verts[idx]
			var q: Vector2 = v[0]
			st.set_uv(Vector2(v[2], v[1]))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(q.x, STREAM_Y, q.y))
	var mi := MeshInstance3D.new()
	mi.name = "Stream"
	mi.mesh = st.commit()
	var m := _water_material(false)
	m.set_shader_parameter("edge_soft", 0.22)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# Stones along the banks and a few in the current.
	var meshes: Array[Mesh] = []
	for k in 5:
		meshes.append(RockShapes.blob(Vector3(0.3, 0.2, 0.26), 2.2, 0.25, 80 + k, 12))
	var xforms: Array = []
	for k in meshes.size():
		xforms.append([])
	for i in range(0, curve.size(), 2):
		var p: Vector2 = curve[i][0]
		var w: float = curve[i][1]
		var tangent: Vector2 = ((curve[mini(i + 1, curve.size() - 1)][0] as Vector2) - (curve[maxi(i - 1, 0)][0] as Vector2)).normalized()
		var normal := Vector2(-tangent.y, tangent.x)
		for s: float in [-1.0, 1.0]:
			if _rng.randf() < 0.45:
				continue
			var q := p + normal * s * (w + _rng.randf_range(0.0, 0.35)) + tangent * _rng.randf_range(-0.2, 0.2)
			var sc := _rng.randf_range(0.6, 1.6)
			xforms[_rng.randi() % meshes.size()].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(q.x, 0.02, q.y)))
		if _rng.randf() < 0.12:
			var q := p + normal * _rng.randf_range(-w * 0.5, w * 0.5)
			xforms[_rng.randi() % meshes.size()].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.3)), Vector3(q.x, 0.0, q.y)))
	for k in meshes.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[k]
		mm.instance_count = xforms[k].size()
		for i in xforms[k].size():
			mm.set_instance_transform(i, xforms[k][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = RockShapes.material("stone", 0.35)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 90.0
		add_child(node)


# --- Pond ------------------------------------------------------------------------------

func _build_pond() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Pond"
	mi.mesh = _disc(WorldSites.POND_RADIUS + 0.1, 40)
	var m := _water_material(true)
	m.set_shader_parameter("flow_speed", 0.15)
	m.set_shader_parameter("deep_color", Color(0.015, 0.045, 0.04))
	mi.material_override = m
	mi.position = Vector3(WorldSites.POND.x, POND_Y, WorldSites.POND.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# Lily pads: a notched disc each.
	var pad := CylinderMesh.new()
	pad.top_radius = 0.16
	pad.bottom_radius = 0.16
	pad.height = 0.006
	pad.radial_segments = 14
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.16, 0.3, 0.1)
	pad_mat.roughness = 0.45
	for i in 9:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * (WorldSites.POND_RADIUS - 0.6)
		var p := MeshInstance3D.new()
		p.mesh = pad
		p.material_override = pad_mat
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.position = Vector3(WorldSites.POND.x + cos(a) * r, POND_Y + 0.006, WorldSites.POND.y + sin(a) * r)
		p.scale = Vector3.ONE * _rng.randf_range(0.7, 1.4)
		add_child(p)
	# A ring of stones, open on the trail's side.
	var stone := RockShapes.blob(Vector3(0.4, 0.28, 0.34), 2.3, 0.22, 90, 14)
	for i in 16:
		var a := TAU * i / 16.0
		if i % 5 == 1:
			continue
		var at := Vector3(WorldSites.POND.x + cos(a) * (WorldSites.POND_RADIUS + 0.1), 0.0, WorldSites.POND.y + sin(a) * (WorldSites.POND_RADIUS + 0.1))
		var s := _rng.randf_range(0.6, 1.2)
		_rock(stone, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * 0.8, s)), at), RockShapes.material("stone", 0.35), false, false)


# --- The falls ----------------------------------------------------------------------

## Where the falling water is at `drop` metres below the lip (world).
func falls_point(drop: float, across := 0.0) -> Vector3:
	var facing := WorldSites.FALLS_FACING
	var side := _facing_basis() * Vector3.RIGHT
	var t := sqrt(2.0 * maxf(drop, 0.0) / 9.8)
	var lip := WorldSites.FALLS + facing * LIP_FORWARD + Vector3.UP * WorldSites.FALLS_HEIGHT
	return lip + facing * LAUNCH * t + Vector3.DOWN * drop + side * across


func _build_falls() -> void:
	var noise := NoiseTexture2D.new()
	noise.width = 128
	noise.height = 256
	noise.seamless = true
	noise.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.seed = 9
	fn.frequency = 0.035
	fn.fractal_octaves = 3
	noise.noise = fn
	falls_material = ShaderMaterial.new()
	falls_material.shader = FALLS_SHADER
	falls_material.set_shader_parameter("streak_noise", noise)
	var height := WorldSites.FALLS_HEIGHT - POOL_Y
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var across := 12
	var down := 34
	for j in down:
		for i in across:
			var quad := [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]
			for idx: int in [0, 1, 2, 0, 2, 3]:
				var q: Vector2 = quad[idx]
				var u := q.x / across
				var v := q.y / down
				# Widens a little as it falls.
				var w := LIP_WIDTH * (1.0 + 0.25 * v)
				var p := falls_point(height * v * v * 0.35 + height * v * 0.65, (u - 0.5) * w)
				st.set_uv(Vector2(u, v))
				st.set_normal(WorldSites.FALLS_FACING)
				st.add_vertex(p)
	falls_mesh = MeshInstance3D.new()
	falls_mesh.name = "Falls"
	falls_mesh.mesh = st.commit()
	falls_mesh.material_override = falls_material
	falls_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(falls_mesh)
	impact = falls_point(height)
	pool_material.set_shader_parameter("impact", Vector3(impact.x, impact.z, 1.0))
	_build_spray()


func _build_spray() -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(0.6, 0.05, 0.6)
	process.direction = Vector3.UP
	process.spread = 60.0
	process.initial_velocity_min = 0.6
	process.initial_velocity_max = 1.8
	process.gravity = Vector3(0, -2.0, 0)
	process.scale_min = 0.5
	process.scale_max = 1.4
	var curve := CurveTexture.new()
	var c := Curve.new()
	c.add_point(Vector2(0, 0.4))
	c.add_point(Vector2(1, 1.0))
	curve.curve = c
	process.scale_curve = curve
	var fade := GradientTexture1D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.35))
	g.set_color(1, Color(1, 1, 1, 0.0))
	fade.gradient = g
	process.color_ramp = fade
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.9, 0.93, 0.95)
	mat.albedo_texture = _soft_dot()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.disable_receive_shadows = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5)
	quad.material = mat
	spray = GPUParticles3D.new()
	add_child(spray)
	spray.name = "Spray"
	spray.amount = 70
	spray.lifetime = 1.3
	spray.process_material = process
	spray.draw_pass_1 = quad
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.position = impact + Vector3.UP * 0.05
	spray.visibility_range_end = 80.0


static func _soft_dot() -> GradientTexture2D:
	var tex := GradientTexture2D.new()
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	tex.gradient = g
	return tex


## Parts the falling water round a shell at `centre` of `radius` (0 = none).
func set_part(centre: Vector3, radius: float) -> void:
	if falls_material:
		falls_material.set_shader_parameter("part", Vector4(centre.x, centre.y, centre.z, radius))
