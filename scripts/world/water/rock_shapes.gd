class_name RockShapes
## Procedural granite: rounded, weathered blobs (a superellipsoid roughened
## with noise) for the outcrop over the falls, the meditation stone, the
## lifting boulders and the stones round the water, all in one triplanar rock
## material (shaders/world_rock.gdshader, the mountains' own rock texture).

const SHADER := preload("res://shaders/world_rock.gdshader")
const TEX := "res://assets/textures/ground/rock_face_03/rock_face_03_%s.png"

static var _materials := {}


## The rock material; `key` keeps variants apart (e.g. a wet band).
static func material(key := "plain", moss := 0.5, object_space := false) -> ShaderMaterial:
	var id := "%s:%s:%s" % [key, moss, object_space]
	if _materials.has(id):
		return _materials[id]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("rock_ah", load(TEX % "albedo_height"))
	m.set_shader_parameter("rock_nr", load(TEX % "normal_rough"))
	m.set_shader_parameter("moss", moss)
	m.set_shader_parameter("object_space", object_space)
	_materials[id] = m
	return m


## A rock: a superellipsoid of half sizes `radii` and squareness `exponent`
## (2 = an ellipsoid, higher = boxier), roughened by `rough` (share of the
## radius) with noise seeded `seed`. Optional:
##   flat_top    cut flat at this share of the height (0 = none)
##   sink        share of the height below y = 0 (buried; the base is cut flat)
##   carve       [direction (local), cos of the cone, depth share, top share]:
##               an alcove scooped out of one side (the falls' recess)
static func blob(radii: Vector3, exponent := 2.5, rough := 0.12, seed := 1, segments := 32, options := {}) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = segments
	sphere.rings = maxi(segments / 2, 6)
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.9
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	var flat_top: float = options.get("flat_top", 0.0)
	var sink: float = options.get("sink", 0.0)
	var carve: Array = options.get("carve", [])
	var n := exponent
	for i in verts.size():
		var d := verts[i].normalized()
		var s := pow(absf(d.x), n) + pow(absf(d.y), n) + pow(absf(d.z), n)
		var r := 1.0 / pow(maxf(s, 1e-5), 1.0 / n)
		var p := d * r
		p = Vector3(p.x * radii.x, p.y * radii.y, p.z * radii.z)
		var bump := noise.get_noise_3dv(d * 2.2) * 0.75 + noise.get_noise_3dv(d * 6.0) * 0.25
		p *= 1.0 + rough * bump
		if not carve.is_empty():
			var dir: Vector3 = carve[0]
			var cone: float = carve[1]
			var depth: float = carve[2]
			var top: float = carve[3]
			var facing := Vector3(d.x, 0.0, d.z).normalized().dot(dir)
			var k := smoothstep(cone, cone + 0.25, facing) * (1.0 - smoothstep(top - 0.15, top, (p.y / radii.y + sink)))
			p.x *= 1.0 - depth * k
			p.z *= 1.0 - depth * k
		if flat_top > 0.0:
			var cap := radii.y * flat_top
			if p.y > cap:
				p.y = cap + (p.y - cap) * 0.12
		p.y -= radii.y * sink
		p.y = maxf(p.y, -0.3)
		verts[i] = p
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for idx in indices:
		st.add_vertex(verts[idx])
	st.index()
	st.generate_normals()
	return st.commit()
