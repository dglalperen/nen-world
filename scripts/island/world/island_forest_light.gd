class_name IslandForestLight
extends Node3D
## Keeps the northern forest navigable at dusk and night: dim and moody,
## never a black wall. Under its canopy the sun is shadowed away and the
## valley's night ambient (DayLighting) left the trunks, the path and the
## shrine clearing unreadable. As the visitor walks in (IslandLayout's
## forest amount at their feet) and the light fails, this
##   - lifts the scene's ambient energy a touch over the hour's palette,
##   - adds a soft, shadowless, cool fill from above (a DirectionalLight3D
##     that lights only surfaces, never the sky),
##   - lets a few fireflies drift low between the trees (the valley's
##     firefly shader), on Medium and up.
## Out of the forest, or by day, all three ease back to nothing, so the
## meadows and the town keep the valley's own night.
##
## It runs after DayLighting each frame (process_priority) and always writes
## from the palette's own value, so the lift never compounds. Low keeps the
## ambient lift and the fill (two numbers and one light without shadows)
## and drops the fireflies.

## How much the ambient energy rises at full strength (share of the palette's).
const AMBIENT_LIFT := 0.6
## The fill light's energy at full strength, and its colour.
const FILL_ENERGY := 0.16
const FILL_COLOR := Color(0.7, 0.77, 0.92)
const FIREFLIES := 70
const FIREFLIES_HIGH := 120

var fill: DirectionalLight3D
var fireflies: GPUParticles3D
## 0..1: forest at the visitor's feet × how far the light has failed.
var strength := 0.0
var _firefly_mat: ShaderMaterial
var _environment: Environment
var _lifted := false


func _ready() -> void:
	process_priority = 100
	fill = DirectionalLight3D.new()
	fill.name = "ForestFill"
	fill.light_color = FILL_COLOR
	fill.light_energy = 0.0
	fill.shadow_enabled = false
	fill.light_specular = 0.0
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	fill.visible = false
	add_child(fill)
	fill.rotation = Vector3(deg_to_rad(-70.0), deg_to_rad(30.0), 0.0)
	var detail := GraphicsQuality.level(&"effects")
	if detail > GraphicsQuality.LOW:
		_build_fireflies(FIREFLIES_HIGH if detail >= GraphicsQuality.HIGH else FIREFLIES)


func _build_fireflies(amount: int) -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(16.0, 1.0, 16.0)
	process.direction = Vector3(0, 0.2, 0)
	process.spread = 180.0
	process.initial_velocity_min = 0.05
	process.initial_velocity_max = 0.25
	process.gravity = Vector3.ZERO
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.6
	process.turbulence_noise_scale = 3.0
	process.turbulence_influence_min = 0.05
	process.turbulence_influence_max = 0.15
	_firefly_mat = ShaderMaterial.new()
	_firefly_mat.shader = preload("res://shaders/life_firefly.gdshader")
	_firefly_mat.set_shader_parameter("brightness", 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.08, 0.08)
	quad.material = _firefly_mat
	fireflies = GPUParticles3D.new()
	add_child(fireflies)
	fireflies.name = "ForestFireflies"
	fireflies.amount = amount
	fireflies.lifetime = 9.0
	fireflies.preprocess = 9.0
	fireflies.local_coords = false
	fireflies.process_material = process
	fireflies.draw_pass_1 = quad
	fireflies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fireflies.custom_aabb = AABB(Vector3(-30, -5, -30), Vector3(60, 15, 60))
	fireflies.emitting = false


func _process(delta: float) -> void:
	var time := WorldTime.current
	if time == null or not time.driving or time.lighting == null:
		_ease_out(delta)
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	var forest := 0.0
	if player:
		forest = IslandLayout.forest_amount(player.global_position.x, player.global_position.z)
	var dark := 1.0 - WorldTime.daylight(time.hour)
	var want := clampf(forest, 0.0, 1.0) * smoothstep(0.15, 0.7, dark)
	strength = move_toward(strength, want, delta * 0.5)
	if strength < 0.002 and want <= 0.0:
		strength = 0.0
	_apply(time.lighting.last, player)


func _ease_out(delta: float) -> void:
	if strength <= 0.0 and not _lifted:
		return
	strength = move_toward(strength, 0.0, delta)
	var time := WorldTime.current
	_apply(time.lighting.last if time and time.lighting else {}, null)


func _apply(palette: Dictionary, player: Node3D) -> void:
	if _environment == null:
		var scene := get_tree().current_scene
		var env_node := scene.get_node_or_null(^"WorldEnvironment") as WorldEnvironment if scene else null
		_environment = env_node.environment if env_node else null
	var k := UiStyle.smooth(strength)
	if _environment and palette.has("ambient_energy"):
		if k > 0.0 or _lifted:
			_environment.ambient_light_energy = float(palette.ambient_energy) * (1.0 + AMBIENT_LIFT * k)
		_lifted = k > 0.0
	fill.light_energy = FILL_ENERGY * k
	fill.visible = k > 0.005
	if fireflies:
		var on := k > 0.3 and WorldWeather.sky_state().y < 0.4
		if fireflies.emitting != on:
			fireflies.emitting = on
		_firefly_mat.set_shader_parameter("brightness", k * 0.8)
		if player:
			var p := player.global_position
			fireflies.global_position = Vector3(p.x, IslandLayout.height_at(p.x, p.z) + 1.0, p.z)
