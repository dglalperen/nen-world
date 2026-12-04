extends Node3D
## Everything that grows in the valley: grass, ferns, shrubs, trees and loose
## stones, scattered over WorldLayout's land and kept off its footprints.
##
## The grass lives on the GPU (GrassLayer: chunks recentred on the camera);
## trees, rocks and undergrowth are placed once from fixed seeds. Wind, the
## player's body and Ren reach every vegetation shader through global shader
## uniforms set here each frame (see shaders/vegetation_common.gdshaderinc).

const GLOBALS := ["veg_wind", "veg_player", "veg_burst", "veg_ren"]
## Base wind lean (radians) and gust travel speed (m/s).
const WIND_STRENGTH := 0.2
const WIND_GUST_SPEED := 5.5
## Seconds a Ren burst keeps moving the grass.
const BURST_LIFETIME := 3.5
## Metres per texel of the grass's keep-clear mask (_bake_clear_mask).
const CLEAR_CELL := 0.2

var field_texture: ImageTexture
## Where grass may not grow (R) and the paths (G), for the grass shader.
var clear_texture: ImageTexture
var clear_rect := Rect2()
var _layers: Array[GrassLayer] = []
var _player: Node3D
var _burst_age := -1.0
var _burst_origin := Vector2.ZERO
var _burst_strength := 0.0
var _ren := 0.0
var _time := 0.0
var forest: VegetationForest
var rocks: VegetationRocks
var undergrowth: VegetationUndergrowth
## Settings' vegetation quality the grass was built for (0 Low .. 3 Ultra).
var quality := 2


static var _globals_added := false


func _enter_tree() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Added once per run and kept: shaders compiled against them stay valid.
	if not _globals_added:
		_globals_added = true
		for name_: StringName in GLOBALS:
			RenderingServer.global_shader_parameter_add(name_, RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4.ZERO)
	RenderingServer.global_shader_parameter_set("veg_burst", Vector4(0, 0, -1, 0))


func _ready() -> void:
	# `-- --no-vegetation` leaves the valley bare (to measure what it costs).
	if "--no-vegetation" in OS.get_cmdline_user_args():
		set_process(false)
		return
	var started := Time.get_ticks_msec()
	quality = GraphicsQuality.level(&"vegetation")
	field_texture = VegetationField.bake()
	_bake_clear_mask()
	var baked := Time.get_ticks_msec()
	_build_grass()
	forest = VegetationForest.new()
	forest.name = "Forest"
	add_child(forest)
	forest.build()
	var trees_done := Time.get_ticks_msec()
	var t_rocks := Time.get_ticks_msec()
	rocks = VegetationRocks.new()
	rocks.name = "Rocks"
	add_child(rocks)
	rocks.build()
	var t_under := Time.get_ticks_msec()
	undergrowth = VegetationUndergrowth.new()
	undergrowth.name = "Undergrowth"
	add_child(undergrowth)
	undergrowth.build(field_texture)
	forest.apply_quality(quality)
	undergrowth.apply_quality(quality)
	var settings := get_node_or_null(^"/root/Settings")
	if settings:
		settings.changed.connect(_on_settings_changed)
	print("[vegetation] built in %d ms (field %d, grass+trees %d, rocks %d, undergrowth %d): %d trees and bushes, %d rocks, %d ferns" % [Time.get_ticks_msec() - started, baked - started, trees_done - baked, t_under - t_rocks, Time.get_ticks_msec() - t_under, forest.tree_count, rocks.rock_count, undergrowth.fern_count])
	_find_player.call_deferred()


## The vegetation quality moved: rebuild the grass rings, retune the trees.
func _on_settings_changed() -> void:
	var level := GraphicsQuality.level(&"vegetation")
	if level == quality:
		return
	quality = level
	for layer in _layers:
		layer.queue_free()
	_layers.clear()
	_build_grass()
	forest.apply_quality(quality)
	undergrowth.apply_quality(quality)


func _find_player() -> void:
	_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player and "nen" in _player and _player.nen:
		_player.nen.ren_burst.connect(_on_ren_burst)


func _on_ren_burst(strength: float) -> void:
	var p := _player.global_position
	_burst_origin = Vector2(p.x, p.z)
	_burst_strength = clampf(strength, 0.3, 1.0)
	_burst_age = 0.0


func _process(delta: float) -> void:
	_time += delta
	# Wind veers slowly and breathes.
	var angle := deg_to_rad(-35.0) + 0.35 * sin(_time * 0.031) + 0.15 * sin(_time * 0.11)
	var strength := WIND_STRENGTH * (0.8 + 0.2 * sin(_time * 0.07) + 0.1 * sin(_time * 0.23))
	# The weather's wind: calm in the mist, gusting before rain (WorldWeather).
	strength *= WorldWeather.wind_gain()
	RenderingServer.global_shader_parameter_set("veg_wind", Vector4(cos(angle), sin(angle), strength, WIND_GUST_SPEED))

	var ren_target := 0.0
	if is_instance_valid(_player):
		var p := _player.get_global_transform_interpolated().origin
		RenderingServer.global_shader_parameter_set("veg_player", Vector4(p.x, p.y, p.z, 1.0))
		if "nen" in _player and _player.nen and _player.nen.aura:
			ren_target = clampf((_player.nen.aura.intensity - 2.0) / 1.2, 0.0, 1.0)
	_ren = lerpf(_ren, ren_target, 1.0 - exp(-4.0 * delta))
	RenderingServer.global_shader_parameter_set("veg_ren", Vector4(_ren, 0, 0, 0))

	if _burst_age >= 0.0:
		_burst_age += delta
		if _burst_age > BURST_LIFETIME:
			_burst_age = -1.0
	RenderingServer.global_shader_parameter_set("veg_burst", Vector4(_burst_origin.x, _burst_origin.y, _burst_age, _burst_strength))

	var camera := get_viewport().get_camera_3d()
	if camera:
		for layer in _layers:
			layer.update(camera.global_position)


func _build_grass() -> void:
	var shader: Shader = load("res://shaders/vegetation_grass.gdshader")
	# Vegetation quality: Low keeps the near and middle rings (thinner, not
	# as far), Medium pulls the far ring in, Ultra lets it reach further.
	var q := clampi(quality, 0, 3)
	var density: float = [0.7, 0.88, 1.0, 1.0][q]
	var mid_out: Vector2 = [Vector2(20.0, 28.0), Vector2(26.0, 34.0), Vector2(28.0, 38.0), Vector2(28.0, 38.0)][q]
	var far_out: Vector2 = [Vector2.ZERO, Vector2(50.0, 62.0), Vector2(68.0, 82.0), Vector2(96.0, 112.0)][q]
	# Near: fine tufts of short blades around the feet.
	var near := _grass_material(shader)
	near.set_shader_parameter("fade_out", Vector2(8.0, 13.0))
	near.set_shader_parameter("density_scale", density)
	_add_layer(GrassMeshes.patch(1.2, 0.2, 6, 2, 0.08, 0.034, 11), near, 6.0, 1.2, 0.2, 13.0)
	# Mid: coarser, wider tufts.
	var mid := _grass_material(shader)
	mid.set_shader_parameter("fade_in", Vector2(7.0, 13.0))
	mid.set_shader_parameter("fade_out", mid_out)
	mid.set_shader_parameter("width_scale", 1.5)
	mid.set_shader_parameter("density_scale", density)
	_add_layer(GrassMeshes.patch(2.52, 0.36, 9, 1, 0.16, 0.036, 23), mid, 12.6, 2.52, 0.36, mid_out.y)
	# Far: sparse broad clumps that carry the meadow's colour out to the rim.
	if far_out.y > 0.0:
		var far := _grass_material(shader)
		far.set_shader_parameter("fade_in", Vector2(mid_out.x - 2.0, mid_out.y - 2.0))
		far.set_shader_parameter("fade_out", far_out)
		far.set_shader_parameter("width_scale", 1.0)
		far.set_shader_parameter("short_height", Vector2(0.12, 0.24))
		far.set_shader_parameter("density_scale", density)
		_add_layer(GrassMeshes.patch(4.8, 0.8, 8, 1, 0.3, 0.075, 37), far, 24.0, 4.8, 0.8, far_out.y)
	# Wildflowers.
	if q >= 1:
		var flowers := _grass_material(shader)
		flowers.set_shader_parameter("flower_layer", 1.0)
		flowers.set_shader_parameter("fade_out", Vector2(17.0, 24.0) if q >= 2 else Vector2(13.0, 18.0))
		flowers.set_shader_parameter("short_height", Vector2(0.14, 0.24))
		flowers.set_shader_parameter("tall_height", Vector2(0.3, 0.5))
		_add_layer(GrassMeshes.flower_patch(3.6, 0.9, 5), flowers, 14.4, 3.6, 0.9, 24.0 if q >= 2 else 18.0)


func _add_layer(mesh: Mesh, material: ShaderMaterial, chunk: float, patch_size: float, tuft_spacing: float, reach: float) -> void:
	var layer := GrassLayer.new()
	layer.name = "Grass%d" % _layers.size()
	add_child(layer)
	layer.setup(mesh, material, chunk, patch_size, tuft_spacing, reach)
	_layers.append(layer)


func _grass_material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("field_tex", field_texture)
	var r := VegetationField.RECT
	material.set_shader_parameter("field_rect", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	var rects := PackedVector4Array()
	for rect: Rect2 in WorldLayout.FOOTPRINTS.values():
		rects.append(Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	material.set_shader_parameter("footprints", rects)
	material.set_shader_parameter("footprint_count", rects.size())
	var ends := PackedVector2Array()
	for p: Vector2 in WorldLayout.PATH_ENDS:
		ends.append(p)
	material.set_shader_parameter("path_ends", ends)
	material.set_shader_parameter("path_count", ends.size())
	material.set_shader_parameter("landmark_ring", WorldLayout.LANDMARK_RING)
	if clear_texture:
		material.set_shader_parameter("clear_tex", clear_texture)
		material.set_shader_parameter("clear_rect", Vector4(clear_rect.position.x, clear_rect.position.y, clear_rect.size.x, clear_rect.size.y))
	return material


## Bakes the grass shader's keep-clear tests into a texture (CLEAR_CELL m a
## texel): R = 1 on the gameplay footprints (with the shader's margin) and
## around the landmark pillars, G = how much of a path is there. Matches
## vegetation_grass.gdshader's blocked() and path_amount(); each feature is
## stamped only over its own bounds, so this takes a few milliseconds.
func _bake_clear_mask() -> void:
	const MARGIN := 0.3
	const PILLAR := 1.2
	const PATH_REACH := 2.6
	var ring := WorldLayout.LANDMARK_RING
	var bounds := Rect2(-ring - PILLAR - MARGIN - 1.0, -ring - PILLAR - MARGIN - 1.0, 2.0 * (ring + PILLAR + MARGIN + 1.0), 2.0 * (ring + PILLAR + MARGIN + 1.0))
	for rect: Rect2 in WorldLayout.FOOTPRINTS.values():
		bounds = bounds.merge(rect.grow(MARGIN + 1.0))
	for end: Vector2 in WorldLayout.PATH_ENDS:
		bounds = bounds.expand(end + Vector2.ONE * (PATH_REACH + 1.0)).expand(end - Vector2.ONE * (PATH_REACH + 1.0))
	var n := int(ceil(maxf(bounds.size.x, bounds.size.y) / CLEAR_CELL))
	clear_rect = Rect2(bounds.position, Vector2.ONE * n * CLEAR_CELL)
	var blocked := PackedByteArray()
	blocked.resize(n * n)
	var path_d := PackedFloat32Array()
	path_d.resize(n * n)
	path_d.fill(1e6)
	var origin := clear_rect.position
	# Texel (i, j) covers the cell whose centre is origin + (i + 0.5, j + 0.5) * CELL.
	var span := func(lo: float, hi: float) -> Vector2i:
		return Vector2i(clampi(int(floor(lo / CLEAR_CELL - 0.5)), 0, n - 1), clampi(int(ceil(hi / CLEAR_CELL - 0.5)), 0, n - 1))
	for rect: Rect2 in WorldLayout.FOOTPRINTS.values():
		var r := rect.grow(MARGIN)
		var xs: Vector2i = span.call(r.position.x - origin.x, r.end.x - origin.x)
		var zs: Vector2i = span.call(r.position.y - origin.y, r.end.y - origin.y)
		for j in range(zs.x, zs.y + 1):
			var z := origin.y + (j + 0.5) * CLEAR_CELL
			if z <= r.position.y or z >= r.end.y:
				continue
			for i in range(xs.x, xs.y + 1):
				var x := origin.x + (i + 0.5) * CLEAR_CELL
				if x > r.position.x and x < r.end.x:
					blocked[j * n + i] = 255
	# Pillars: the shader compares with the nearest pillar's bearing at the
	# point's own radius.
	var reach := PILLAR + MARGIN
	var step_a := TAU / 12.0
	for k in 12:
		var c := Vector2.from_angle(step_a * k) * ring
		var xs: Vector2i = span.call(c.x - reach - 0.5 - origin.x, c.x + reach + 0.5 - origin.x)
		var zs: Vector2i = span.call(c.y - reach - 0.5 - origin.y, c.y + reach + 0.5 - origin.y)
		for j in range(zs.x, zs.y + 1):
			for i in range(xs.x, xs.y + 1):
				var p := origin + (Vector2(i, j) + Vector2(0.5, 0.5)) * CLEAR_CELL
				var rr := p.length()
				if absf(rr - ring) < reach:
					var a := roundf(atan2(p.y, p.x) / step_a) * step_a
					if (Vector2.from_angle(a) * rr).distance_to(p) < reach:
						blocked[j * n + i] = 255
	# Paths: segments from the spawn to each end.
	for end: Vector2 in WorldLayout.PATH_ENDS:
		var lo := Vector2(minf(0.0, end.x), minf(0.0, end.y)) - Vector2.ONE * PATH_REACH
		var hi := Vector2(maxf(0.0, end.x), maxf(0.0, end.y)) + Vector2.ONE * PATH_REACH
		var xs: Vector2i = span.call(lo.x - origin.x, hi.x - origin.x)
		var zs: Vector2i = span.call(lo.y - origin.y, hi.y - origin.y)
		var len2 := end.length_squared()
		for j in range(zs.x, zs.y + 1):
			for i in range(xs.x, xs.y + 1):
				var p := origin + (Vector2(i, j) + Vector2(0.5, 0.5)) * CLEAR_CELL
				var t := clampf(p.dot(end) / len2, 0.0, 1.0)
				var d := p.distance_to(end * t)
				if d < path_d[j * n + i]:
					path_d[j * n + i] = d
	var data := PackedByteArray()
	data.resize(n * n * 2)
	for k in n * n:
		data[k * 2] = blocked[k]
		var d := path_d[k]
		data[k * 2 + 1] = 0 if d >= PATH_REACH else roundi(255.0 * (1.0 - smoothstep(0.8, PATH_REACH, d)))
	clear_texture = ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RG8, data))
