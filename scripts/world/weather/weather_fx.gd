class_name WeatherFx
extends Node3D
## What the weather looks like right around the camera: rain streaks blown
## by the wind, little rings where drops land on the valley floor, and soft
## banks of mist drifting low over the grass. Three GPU particle systems
## that follow the camera (world-space, so drops already falling stay put),
## costing nothing while their weather is absent (they stop emitting).

const RAIN_SHADER := preload("res://shaders/weather_rain.gdshader")
const MIST_SHADER := preload("res://shaders/weather_mist.gdshader")
const RAIN_AMOUNT := 2600
const SPLASH_AMOUNT := 700
const MIST_AMOUNT := 36

var rain: GPUParticles3D
var splashes: GPUParticles3D
var mist: GPUParticles3D
var _rain_process: ParticleProcessMaterial
var _rain_material: ShaderMaterial
var _splash_material: ShaderMaterial
var _mist_material: ShaderMaterial
## Settings' effects quality as a share of the drops, and the fog quality's
## share of the mist banks.
var _effects := 1.0
var _mist_banks := 1.0
var _sent := {}


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build_rain()
	_build_splashes()
	_build_mist()
	_apply_quality()
	var settings := get_node_or_null(^"/root/Settings")
	if settings:
		settings.changed.connect(_apply_quality)


## Effects quality thins the rain and its splashes (Low a third, Medium two
## thirds); fog quality Low leaves out the drifting mist banks (the fog
## itself still thickens), Medium draws fewer of them.
func _apply_quality() -> void:
	_effects = [0.35, 0.65, 1.0, 1.0][GraphicsQuality.level(&"effects")]
	_mist_banks = [0.0, 0.6, 1.0, 1.0][GraphicsQuality.level(&"fog")]


## Sets a shader parameter only when it changed (each set re-uploads the material).
func _send(material: ShaderMaterial, key: StringName, value: Variant) -> void:
	var id := material.get_instance_id() * 7 + hash(key)
	if _sent.get(id) == value:
		return
	_sent[id] = value
	material.set_shader_parameter(key, value)


func _shelter(material: ShaderMaterial) -> void:
	var half := DojoPavilion.EAVE_D - 0.3
	material.set_shader_parameter("shelter", Vector4(13.0 - half, 10.0 - half, 13.0 + half, 10.0 + half))
	material.set_shader_parameter("shelter_top", DojoPavilion.POST_TOP)


func _build_rain() -> void:
	_rain_process = ParticleProcessMaterial.new()
	_rain_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_rain_process.emission_box_extents = Vector3(16.0, 0.5, 16.0)
	_rain_process.direction = Vector3(0.1, -1.0, 0.05)
	_rain_process.spread = 2.0
	_rain_process.initial_velocity_min = 11.0
	_rain_process.initial_velocity_max = 13.5
	_rain_process.gravity = Vector3.ZERO
	_rain_process.particle_flag_align_y = true
	_rain_material = ShaderMaterial.new()
	_rain_material.shader = RAIN_SHADER
	_shelter(_rain_material)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = _rain_material
	rain = GPUParticles3D.new()
	add_child(rain)
	rain.name = "Rain"
	rain.amount = RAIN_AMOUNT
	rain.lifetime = 1.2
	rain.local_coords = false
	rain.process_material = _rain_process
	rain.draw_pass_1 = quad
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.custom_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	rain.emitting = false


func _build_splashes() -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(11.0, 0.0, 11.0)
	process.gravity = Vector3.ZERO
	process.initial_velocity_min = 0.0
	process.initial_velocity_max = 0.0
	_splash_material = ShaderMaterial.new()
	_splash_material.shader = RAIN_SHADER
	_splash_material.set_shader_parameter("splash", 1.0)
	_shelter(_splash_material)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = _splash_material
	splashes = GPUParticles3D.new()
	add_child(splashes)
	splashes.name = "Splashes"
	splashes.amount = SPLASH_AMOUNT
	splashes.lifetime = 0.35
	splashes.local_coords = false
	splashes.process_material = process
	splashes.draw_pass_1 = quad
	splashes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	splashes.custom_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 10, 40))
	splashes.emitting = false


func _build_mist() -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(30.0, 0.6, 30.0)
	process.direction = Vector3(1.0, 0.0, 0.3)
	process.spread = 30.0
	process.initial_velocity_min = 0.2
	process.initial_velocity_max = 0.6
	process.gravity = Vector3.ZERO
	process.scale_min = 7.0
	process.scale_max = 12.0
	var noise := NoiseTexture2D.new()
	noise.width = 128
	noise.height = 128
	noise.seamless = true
	noise.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.02
	fn.fractal_octaves = 4
	noise.noise = fn
	_mist_material = ShaderMaterial.new()
	_mist_material.shader = MIST_SHADER
	_mist_material.set_shader_parameter("noise_tex", noise)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = _mist_material
	mist = GPUParticles3D.new()
	add_child(mist)
	mist.name = "Mist"
	mist.amount = MIST_AMOUNT
	mist.lifetime = 24.0
	mist.preprocess = 24.0
	mist.local_coords = false
	mist.process_material = process
	mist.draw_pass_1 = quad
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist.custom_aabb = AABB(Vector3(-50, -5, -50), Vector3(100, 20, 100))
	mist.emitting = false


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var w := WorldWeather.current
	if camera == null or w == null or not w.driving:
		_set_emitting(rain, false)
		_set_emitting(splashes, false)
		_set_emitting(mist, false)
		return
	var cam := camera.global_position
	var light := 0.12 + 0.88 * WorldTime.daylight_now()
	# Rain: falls from a box above and a little upwind of the camera.
	var wind_dir := Vector2(cos(deg_to_rad(-35.0)), sin(deg_to_rad(-35.0)))
	var slant := 0.08 + 0.12 * w.wind
	var direction := Vector3(wind_dir.x * slant, -1.0, wind_dir.y * slant).snappedf(0.002)
	if not _rain_process.direction.is_equal_approx(direction):
		_rain_process.direction = direction
	rain.global_position = cam + Vector3(-wind_dir.x * slant * 9.0, 9.0, -wind_dir.y * slant * 9.0)
	var raining := w.rain > 0.03
	_set_emitting(rain, raining)
	rain.amount_ratio = clampf(w.rain, 0.0, 1.0) * _effects
	var l := snappedf(light, 0.005)
	_send(_rain_material, &"tint", Color(0.72 * l, 0.77 * l, 0.86 * l, 0.2 + 0.1 * (1.0 - l)))
	# Splashes on the valley floor (flat at y = 0 within the valley).
	var on_floor := Vector2(cam.x, cam.z).length() < WorldLayout.VALLEY_RADIUS - 4.0
	splashes.global_position = Vector3(cam.x, 0.0, cam.z)
	_set_emitting(splashes, raining and on_floor)
	splashes.amount_ratio = clampf(w.rain, 0.0, 1.0) * _effects
	_send(_splash_material, &"tint", Color(0.8 * l, 0.84 * l, 0.9 * l, 0.35))
	# Mist banks low over the ground.
	mist.global_position = Vector3(cam.x, maxf(WorldLayout.height_at(cam.x, cam.z), 0.0) + 0.9, cam.z)
	_set_emitting(mist, w.mist > 0.03 and _mist_banks > 0.0)
	mist.amount_ratio = _mist_banks
	_send(_mist_material, &"density", snappedf(clampf(w.mist, 0.0, 1.0) * 0.55, 0.002))


func _set_emitting(p: GPUParticles3D, on: bool) -> void:
	if p.emitting != on:
		p.emitting = on
