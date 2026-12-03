class_name BroadleafBuilder
## Deciduous trees and leafy bushes for the valley's rim. Poly Haven has no
## light enough leafy tree, so the leaves are cards showing a leaf spray that
## is rendered once at start from a Poly Haven sapling (shrub_04): several
## of its twigs fanned out and photographed from the side.
## Mesh layout as ConiferBuilder: surface 0 bark, surface 1 leaves.

const LEAF_SOURCE := "shrub_04"
const SPRITE := Rect2(0.0, 0.0, 1.0, 1.0)


## Renders the leaf spray texture: returns it once ready (await this).
static func bake_leaves(host: Node) -> ImageTexture:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.size = Vector2i(512, 512)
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
	var piece: Dictionary = VegetationAssets.pieces(LEAF_SOURCE)[0]
	var mesh: Mesh = piece.mesh
	var aabb: AABB = mesh.get_aabb()
	# The source is a row of three saplings; fan copies of it out from a
	# common stem point so the sprite reads as one full spray.
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var fan := 7
	for k in fan:
		var twig := MeshInstance3D.new()
		twig.mesh = mesh
		var angle := lerpf(-0.5, 0.5, float(k) / (fan - 1)) + rng.randf_range(-0.06, 0.06)
		var spin := Basis(Vector3.RIGHT, rng.randf() * TAU)
		# Stand each row of saplings on its end, then lean it out.
		var basis := Basis(Vector3.FORWARD, angle) * Basis(Vector3.FORWARD, -PI * 0.5) * spin
		var s := rng.randf_range(0.8, 1.1)
		twig.transform = Transform3D(basis.scaled(Vector3.ONE * s), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -Vector3(aabb.position.x, 0, aabb.get_center().z))
		viewport.add_child(twig)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var reach := aabb.size.x * 1.08
	camera.size = reach
	camera.near = 0.01
	camera.far = 10.0
	camera.position = Vector3(0, reach * 0.5, 3.0)
	viewport.add_child(camera)
	host.add_child(viewport)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	image.convert(Image.FORMAT_RGBA8)
	image.fix_alpha_edges()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## A small broadleaf tree (alder / aspen-like). spec: height, radius
## (crown radius / height), seed.
static func tree(spec: Dictionary, lod: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.seed
	var height: float = spec.height
	var radius: float = spec.radius * height
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk_r := height * 0.016 + 0.05
	ConiferBuilder._trunk(bark, height * 0.62, trunk_r, [7, 5, 3][lod], [1.6, 3.0, 20.0][lod])
	var centre := Vector3(0, height * 0.64, 0)
	var radii := Vector3(radius, height * 0.33, radius)
	# Main limbs from the trunk into the crown.
	if lod < 2:
		for k in 5:
			var a := TAU * k / 5.0 + rng.randf_range(-0.4, 0.4)
			var from := Vector3(0, height * rng.randf_range(0.38, 0.55), 0)
			var to := centre + Vector3(cos(a) * radii.x * 0.7, radii.y * rng.randf_range(-0.1, 0.6), sin(a) * radii.z * 0.7)
			ConiferBuilder._limb(bark, from, to, trunk_r * 0.45, [5, 3, 3][lod])
	var clusters: int = [46, 20, 9][lod]
	var size: float = height * [0.17, 0.24, 0.34][lod]
	_crown(leaves, rng, centre, radii, clusters, size, lod)
	return ConiferBuilder._commit(bark, leaves)


## A leafy bush: a low dome of leaf cards on a few stems.
static func bush(spec: Dictionary, lod: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.seed
	var height: float = spec.height
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := TAU * k / 3.0
		ConiferBuilder._limb(bark, Vector3.ZERO, Vector3(cos(a) * height * 0.25, height * 0.6, sin(a) * height * 0.25), 0.025, 3)
	var centre := Vector3(0, height * 0.5, 0)
	var radii := Vector3(height * 0.65, height * 0.5, height * 0.65)
	_crown(leaves, rng, centre, radii, [16, 8, 4][lod], height * [0.62, 0.8, 1.1][lod], lod)
	return ConiferBuilder._commit(bark, leaves)


static func _crown(st: SurfaceTool, rng: RandomNumberGenerator, centre: Vector3, radii: Vector3, clusters: int, size: float, lod: int) -> void:
	for c in clusters:
		# Points spread through the crown, denser near its surface and top.
		var dir := Vector3(rng.randfn(), absf(rng.randfn()) * 0.9 - 0.15, rng.randfn()).normalized()
		var depth := sqrt(rng.randf_range(0.25, 1.0))
		var p := centre + dir * radii * depth
		var out := (dir + Vector3.UP * 0.35).normalized()
		var s := size * rng.randf_range(0.8, 1.2)
		var cards := 2 if lod == 0 else 1
		for k in cards:
			var roll := rng.randf_range(-0.6, 0.6) + k * PI * 0.5
			ConiferBuilder._card(st, p - out * s * 0.35, out, s, s * 0.95, roll, 0.12, SPRITE, 1, rng.randf(), centre.y, radii.x)
