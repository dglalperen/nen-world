class_name VegetationForest
extends Node3D
## The conifers: a few scattered at the valley edge, belts of forest on the
## foothills, thinning up the mountains to a tree line. Trees are procedural
## (ConiferBuilder) in three levels of detail, drawn as MultiMeshes per
## sector with visibility ranges: full cards near, fewer cards further, and
## far away an impostor (crossed quads with a picture of the tree, rendered
## at start). Shadows come from solid low-poly stand-ins near the camera.
## Trunks within walking reach get a cylinder collider.

## Jittered grid step for tree candidates (m).
const CELL := 4.2
## Sector size for MultiMesh batching and visibility ranges (m).
const SECTOR := 40.0
const REACH := 300.0
## Trunks get colliders within this radius (where a player can walk).
const COLLISION_RADIUS := 140.0
## Camera distance where each level of detail starts (and the last ends).
const LOD_RANGES := [0.0, 50.0, 115.0, 0.0]
## Trees cast shadows (with their mid-detail mesh as the caster) this far.
const SHADOW_RANGE := 80.0
const LOD_MARGIN := 6.0
const SEED := 7341

const TEX := "res://assets/textures/vegetation/"

## Species: builder, shape parameters and bark / foliage textures.
const SPECIES := {
	"fir_a": {"kind": "fir", "height": 15.0, "crown_base": 0.07, "radius": 0.25, "whorl": 0.5, "branches": 7, "seed": 101},
	"fir_b": {"kind": "fir", "height": 19.0, "crown_base": 0.14, "radius": 0.21, "whorl": 0.55, "branches": 8, "seed": 202},
	"spruce": {"kind": "fir", "height": 23.0, "crown_base": 0.18, "radius": 0.165, "whorl": 0.5, "branches": 7, "seed": 303},
	"young_fir": {"kind": "fir", "height": 5.0, "crown_base": 0.02, "radius": 0.3, "whorl": 0.32, "branches": 6, "seed": 404},
	"pine_a": {"kind": "pine", "height": 17.0, "crown_base": 0.58, "radius": 0.22, "seed": 505},
	"pine_b": {"kind": "pine", "height": 13.0, "crown_base": 0.48, "radius": 0.27, "seed": 606},
	"alder": {"kind": "broadleaf", "height": 10.0, "crown_base": 0.4, "radius": 0.3, "seed": 707},
	"aspen": {"kind": "broadleaf", "height": 13.0, "crown_base": 0.45, "radius": 0.22, "seed": 808},
	"bush": {"kind": "bush", "height": 1.8, "crown_base": 0.0, "radius": 0.6, "seed": 909},
}
## Leafy bushes scattered on the rim and the forest margins.
const BUSHES := 260

var tree_count := 0
var collider_count := 0
## [species, Transform3D] of every tree, for the suite and other scatterers.
var trees: Array = []
var _meshes := {}
var _shadow_meshes := {}
var _foliage_materials := {}
var _impostor_materials := {}
## The baked broadleaf leaf spray (once ready).
var leaf_texture: ImageTexture
var _quality := 2


func build() -> void:
	_build_meshes()
	_place()
	_batch()
	_bake_impostors.call_deferred()


func _build_meshes() -> void:
	var fir_twig: Texture2D = load(TEX + "fir_twig_albedo.png")
	var fir_twig_n: Texture2D = load(TEX + "src/fir_tree_01_twig_nor_gl_2k.jpg")
	var pine_twig: Texture2D = load(TEX + "pine_twig_albedo.png")
	var pine_twig_n: Texture2D = load(TEX + "src/pine_tree_01_twig_nor_gl_2k.jpg")
	var foliage_shader: Shader = load("res://shaders/vegetation_foliage.gdshader")
	var bark_shader: Shader = load("res://shaders/vegetation_bark.gdshader")
	for id: String in SPECIES:
		var spec: Dictionary = SPECIES[id]
		var is_pine: bool = spec.kind == "pine"
		var leafy: bool = spec.kind == "broadleaf" or spec.kind == "bush"
		var foliage := ShaderMaterial.new()
		foliage.shader = foliage_shader
		foliage.set_shader_parameter("albedo_tex", pine_twig if is_pine else fir_twig)
		foliage.set_shader_parameter("normal_tex", pine_twig_n if is_pine else fir_twig_n)
		foliage.set_shader_parameter("plant_height", spec.height)
		foliage.set_shader_parameter("tint", Color(0.72, 0.98, 0.62) if is_pine else Color(0.82, 0.95, 0.8))
		if leafy:
			# The leaf spray is baked at start; until then the leaves are hidden.
			foliage.set_shader_parameter("use_normal_map", false)
			foliage.set_shader_parameter("albedo_tex", null)
			foliage.set_shader_parameter("alpha_cut", 2.0)
			foliage.set_shader_parameter("far_alpha_cut", 2.0)
			foliage.set_shader_parameter("tint", Color(0.72, 0.9, 0.6) if id != "aspen" else Color(0.86, 0.95, 0.62))
			foliage.set_shader_parameter("backlight", 0.6)
			foliage.set_shader_parameter("flex", 1.4)
		var bark := ShaderMaterial.new()
		bark.shader = bark_shader
		var prefix := TEX + "src/" + ("pine_tree_01" if is_pine or leafy else "fir_tree_01") + "_bark_"
		bark.set_shader_parameter("albedo_tex", load(prefix + "diff_1k.jpg"))
		bark.set_shader_parameter("normal_tex", load(prefix + "nor_gl_1k.jpg"))
		bark.set_shader_parameter("arm_tex", load(prefix + "arm_1k.jpg"))
		bark.set_shader_parameter("plant_height", spec.height)
		bark.set_shader_parameter("tint", Color(1.05, 0.9, 0.8) if is_pine else (Color(1.5, 1.45, 1.35) if leafy else Color(1, 1, 1)))
		var lods := []
		for lod in 2:
			var mesh: ArrayMesh
			match spec.kind:
				"pine": mesh = ConiferBuilder.pine(spec, lod)
				"broadleaf": mesh = BroadleafBuilder.tree(spec, lod)
				"bush": mesh = BroadleafBuilder.bush(spec, lod)
				_: mesh = ConiferBuilder.fir(spec, lod)
			mesh.surface_set_material(0, bark)
			mesh.surface_set_material(1, foliage)
			lods.append(mesh)
		# Far: crossed quads framing the full tree; textured once baked.
		var aabb: AABB = lods[0].get_aabb()
		var width := maxf(aabb.size.x, aabb.size.z)
		var impostor := ConiferBuilder.impostor(width, aabb.end.y, 2)
		var impostor_material := ShaderMaterial.new()
		impostor_material.shader = foliage_shader
		impostor_material.set_shader_parameter("use_normal_map", false)
		impostor_material.set_shader_parameter("plant_height", spec.height)
		impostor_material.set_shader_parameter("flex", 0.3)
		impostor_material.set_shader_parameter("alpha_cut", 0.5)
		impostor_material.set_shader_parameter("far_alpha_cut", 0.4)
		impostor_material.set_shader_parameter("backlight", 0.35)
		impostor.surface_set_material(0, impostor_material)
		lods.append(impostor)
		_meshes[id] = lods
		_foliage_materials[id] = foliage
		_impostor_materials[id] = impostor_material
		if spec.kind != "bush":
			var proxy_spec := spec.duplicate()
			if leafy:
				proxy_spec.kind = "pine"
				proxy_spec.radius = spec.radius * 0.9
			var proxy := ConiferBuilder.shadow_proxy(proxy_spec)
			proxy.surface_set_material(0, bark)
			_shadow_meshes[id] = proxy


## Candidate trees on a jittered grid, kept by the forest density.
func _place() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var cells := int(REACH / CELL)
	var trunk_body := StaticBody3D.new()
	trunk_body.name = "TrunkColliders"
	add_child(trunk_body)
	for j in range(-cells, cells + 1):
		for i in range(-cells, cells + 1):
			var jitter := Vector2(rng.randf(), rng.randf())
			var roll := rng.randf()
			var pick := rng.randf()
			var size := rng.randf()
			var yaw := rng.randf() * TAU
			var x := (i + jitter.x) * CELL
			var z := (j + jitter.y) * CELL
			var r := Vector2(x, z).length()
			if r < WorldLayout.TREE_FREE_RADIUS or r > REACH:
				continue
			# Cheap reject before touching the height field.
			var belt := 0.5 + 0.5 * VegetationField.noise().get_noise_2d(x, z)
			if belt < 0.36:
				continue
			var f: float
			var h: float
			if VegetationField.covers(x, z):
				var baked := VegetationField.sample(x, z)
				f = baked.y
				if roll > f * 0.62:
					continue
				h = WorldLayout.height_at(x, z)
			else:
				h = WorldLayout.height_at(x, z)
				f = VegetationField.forest(x, z, h, WorldLayout.normal_at(x, z, 1.0).y)
				if roll > f * 0.62:
					continue
			if WorldLayout.blocked(x, z, 2.5) or WorldSites.keeps_clear(x, z, 2.5):
				continue
			var id := _species(f, h, r, pick)
			var spec: Dictionary = SPECIES[id]
			var scale := lerpf(0.75, 1.2, size) if id != "young_fir" else lerpf(0.6, 1.5, size)
			# Smaller trees at the open valley edge and near the tree line.
			if r < WorldLayout.VALLEY_RADIUS:
				scale *= 0.85
			scale *= lerpf(1.0, 0.7, smoothstep(VegetationField.TREE_LINE.x - 10.0, VegetationField.TREE_LINE.y, h))
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale)
			var xform := Transform3D(basis, Vector3(x, h - 0.25, z))
			trees.append([id, xform])
			if r < COLLISION_RADIUS and id != "bush":
				var trunk_r: float = (spec.height * 0.017 + 0.06) * scale * 1.1
				var shape := CylinderShape3D.new()
				shape.radius = maxf(trunk_r, 0.12)
				shape.height = 5.0
				var collider := CollisionShape3D.new()
				collider.shape = shape
				collider.position = Vector3(x, h + 2.2, z)
				trunk_body.add_child(collider)
				collider_count += 1
	_place_bushes(rng)
	tree_count = trees.size()


func _place_bushes(rng: RandomNumberGenerator) -> void:
	var placed := 0
	var tries := 0
	while placed < BUSHES and tries < BUSHES * 40:
		tries += 1
		var angle := rng.randf() * TAU
		var r := rng.randf_range(WorldLayout.TREE_FREE_RADIUS - 1.0, 130.0)
		var x := cos(angle) * r
		var z := sin(angle) * r
		var roll := rng.randf()
		var size := rng.randf()
		var yaw := rng.randf() * TAU
		var f := VegetationField.sample(x, z).y
		# The valley rim and the forest's edges, in small clumps.
		var rim := 1.0 - smoothstep(3.0, 12.0, absf(r - 47.0))
		var margin := 1.0 - absf(f - 0.3) / 0.35
		var clump := 0.5 + 0.5 * VegetationField.detail().get_noise_2d(x * 2.0 + 99.0, z * 2.0)
		if roll > maxf(rim * 0.7, margin) * smoothstep(0.42, 0.68, clump):
			continue
		if WorldLayout.blocked(x, z, 2.0) or WorldLayout.path_amount(x, z) > 0.0 or WorldSites.keeps_clear(x, z, 1.5):
			continue
		var h := WorldLayout.height_at(x, z)
		var scale := lerpf(0.6, 1.35, size)
		trees.append(["bush", Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), Vector3(x, h - 0.1, z))])
		placed += 1


func _species(f: float, h: float, r: float, pick: float) -> String:
	if r < WorldLayout.VALLEY_RADIUS + 4.0:
		# The valley edge: lone firs, young trees, broadleaves, a few pines.
		if pick < 0.25:
			return "young_fir"
		if pick < 0.5:
			return "alder" if pick < 0.4 else "aspen"
		if pick < 0.62:
			return "pine_b"
		return "fir_a" if pick < 0.85 else "fir_b"
	if h > VegetationField.TREE_LINE.x - 8.0:
		if pick < 0.3:
			return "young_fir"
		return "spruce" if pick < 0.75 else "fir_a"
	if f < 0.4:
		if pick < 0.25:
			return "young_fir"
		if pick < 0.45:
			return "pine_a" if pick < 0.37 else "pine_b"
		if pick < 0.62 and h < 25.0:
			return "alder" if pick < 0.54 else "aspen"
		return "fir_a"
	if pick < 0.12:
		return "pine_a"
	if pick < 0.2:
		return "young_fir"
	if pick < 0.5:
		return "fir_b"
	return "spruce" if pick < 0.78 else "fir_a"


## One MultiMesh per sector, species and level of detail.
func _batch() -> void:
	var groups := {}
	for entry: Array in trees:
		var xform: Transform3D = entry[1]
		var key := [floori(xform.origin.x / SECTOR), floori(xform.origin.z / SECTOR), entry[0]]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(xform)
	for key: Array in groups:
		var xforms: Array = groups[key]
		var lods: Array = _meshes[key[2]]
		for lod in 3:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = lods[lod]
			mm.instance_count = xforms.size()
			for k in xforms.size():
				mm.set_instance_transform(k, xforms[k])
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.visibility_range_begin = LOD_RANGES[lod]
			node.visibility_range_end = LOD_RANGES[lod + 1]
			node.visibility_range_begin_margin = LOD_MARGIN if lod > 0 else 0.0
			node.visibility_range_end_margin = LOD_MARGIN if lod < 2 else 0.0
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			node.set_meta(&"lod", lod)
			add_child(node)
			if lod == 0 and _shadow_meshes.has(key[2]):
				# Solid stand-ins cast every near tree's shadow.
				var shadow_mm := MultiMesh.new()
				shadow_mm.transform_format = MultiMesh.TRANSFORM_3D
				shadow_mm.mesh = _shadow_meshes[key[2]]
				shadow_mm.instance_count = xforms.size()
				for k in xforms.size():
					shadow_mm.set_instance_transform(k, xforms[k])
				var caster := MultiMeshInstance3D.new()
				caster.multimesh = shadow_mm
				caster.visibility_range_end = SHADOW_RANGE
				caster.visibility_range_end_margin = LOD_MARGIN
				caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				caster.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				caster.set_meta(&"lod", -1)
				add_child(caster)
	apply_quality(_quality)


## Vegetation quality (Settings, 0 Low .. 3 Ultra): how far trees keep their
## full and middle detail, and how far they cast shadows. High is as built.
func apply_quality(level: int) -> void:
	_quality = level
	var reach: float = [0.6, 0.8, 1.0, 1.3][clampi(level, 0, 3)]
	var shadow: float = [0.5, 0.75, 1.0, 1.4][clampi(level, 0, 3)]
	for node in get_children():
		if not node is MultiMeshInstance3D or not node.has_meta(&"lod"):
			continue
		var lod: int = node.get_meta(&"lod")
		var mmi := node as MultiMeshInstance3D
		if lod < 0:
			mmi.visibility_range_end = SHADOW_RANGE * shadow
		else:
			mmi.visibility_range_begin = LOD_RANGES[lod] * reach
			mmi.visibility_range_end = LOD_RANGES[lod + 1] * reach


## Bakes the broadleaf leaf spray, then renders each species once from the
## side into a texture for its impostor.
func _bake_impostors() -> void:
	var leaves: ImageTexture = await BroadleafBuilder.bake_leaves(self)
	leaf_texture = leaves
	for id: String in SPECIES:
		if SPECIES[id].kind in ["broadleaf", "bush"]:
			var foliage: ShaderMaterial = _foliage_materials[id]
			foliage.set_shader_parameter("albedo_tex", leaves)
			foliage.set_shader_parameter("alpha_cut", 0.5)
			foliage.set_shader_parameter("far_alpha_cut", 0.35)
			_impostor_materials[id].set_shader_parameter("tint", foliage.get_shader_parameter("tint"))
	var viewports := {}
	for id: String in SPECIES:
		var mesh: ArrayMesh = _meshes[id][0]
		var aabb := mesh.get_aabb()
		var width := maxf(aabb.size.x, aabb.size.z)
		var top := aabb.end.y
		var viewport := SubViewport.new()
		viewport.own_world_3d = true
		viewport.transparent_bg = true
		viewport.msaa_3d = Viewport.MSAA_4X
		viewport.size = Vector2i(int(round(512.0 * width / top / 8.0)) * 8, 512)
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color.WHITE
		env.ambient_light_energy = 1.0
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		var world_env := WorldEnvironment.new()
		world_env.environment = env
		viewport.add_child(world_env)
		var tree := MeshInstance3D.new()
		tree.mesh = mesh
		viewport.add_child(tree)
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = top
		camera.near = 0.1
		camera.far = width * 4.0 + 10.0
		camera.position = Vector3(0, top * 0.5, width * 2.0 + 2.0)
		viewport.add_child(camera)
		add_child(viewport)
		viewports[id] = viewport
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for id: String in viewports:
		var viewport: SubViewport = viewports[id]
		var image := viewport.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		image.fix_alpha_edges()
		image.generate_mipmaps()
		_impostor_materials[id].set_shader_parameter("albedo_tex", ImageTexture.create_from_image(image))
		viewport.queue_free()
