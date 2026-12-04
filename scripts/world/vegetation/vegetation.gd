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

var field_texture: ImageTexture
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
	field_texture = VegetationField.bake()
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
	print("[vegetation] built in %d ms (field %d, grass+trees %d, rocks %d, undergrowth %d): %d trees and bushes, %d rocks, %d ferns" % [Time.get_ticks_msec() - started, baked - started, trees_done - baked, t_under - t_rocks, Time.get_ticks_msec() - t_under, forest.tree_count, rocks.rock_count, undergrowth.fern_count])
	_find_player.call_deferred()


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
	# Near: fine tufts of short blades around the feet.
	var near := _grass_material(shader)
	near.set_shader_parameter("fade_out", Vector2(8.0, 13.0))
	_add_layer(GrassMeshes.patch(1.2, 0.2, 6, 2, 0.08, 0.034, 11), near, 6.0, 1.2, 0.2, 13.0)
	# Mid: coarser, wider tufts.
	var mid := _grass_material(shader)
	mid.set_shader_parameter("fade_in", Vector2(7.0, 13.0))
	mid.set_shader_parameter("fade_out", Vector2(28.0, 38.0))
	mid.set_shader_parameter("width_scale", 1.5)
	_add_layer(GrassMeshes.patch(2.52, 0.36, 9, 1, 0.16, 0.036, 23), mid, 12.6, 2.52, 0.36, 38.0)
	# Far: sparse broad clumps that carry the meadow's colour out to the rim.
	var far := _grass_material(shader)
	far.set_shader_parameter("fade_in", Vector2(26.0, 36.0))
	far.set_shader_parameter("fade_out", Vector2(68.0, 82.0))
	far.set_shader_parameter("width_scale", 1.0)
	far.set_shader_parameter("short_height", Vector2(0.12, 0.24))
	_add_layer(GrassMeshes.patch(4.8, 0.8, 8, 1, 0.3, 0.075, 37), far, 24.0, 4.8, 0.8, 82.0)
	# Wildflowers.
	var flowers := _grass_material(shader)
	flowers.set_shader_parameter("flower_layer", 1.0)
	flowers.set_shader_parameter("fade_out", Vector2(17.0, 24.0))
	flowers.set_shader_parameter("short_height", Vector2(0.14, 0.24))
	flowers.set_shader_parameter("tall_height", Vector2(0.3, 0.5))
	_add_layer(GrassMeshes.flower_patch(3.6, 0.9, 5), flowers, 14.4, 3.6, 0.9, 24.0)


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
	return material
