class_name RewindTrace
extends Node3D
## How Rewind looks: the body's own recent past, made visible.
##
## Held, the path the body took is drawn as a thin band of pale smoke at
## chest height, fainter toward now and denser toward the past, and at its
## far end stands a ghost: a column of drifting smoke the height of a body
## with a cold point of light at its heart. Released, the body rushes back
## along the band, eating it as it goes and trailing smoke, and on arrival
## the ghost folds into it with a flash and a ring along the ground.
##
## Lives under the technique but draws in world space (top_level); idle and
## hidden when there is nothing to show.

const GLOW_SHADER := preload("res://shaders/glow_point.gdshader")
## Specialization's accent, as Foresight's screen: a cold lilac white.
const TINT := Color(0.9, 0.86, 1.0)

const BAND_HEIGHT := 1.0
const BAND_WIDTH := 0.07
const ARRIVE_TIME := 0.6

var player: Player
## The trace's colour (HatsuTint): AUTO resolves from the technique (or its
## host carrier) it hangs under, re-read each time the path is first shown,
## so a design edit shows on the next use. Specialization shimmers: the
## band's hue drifts a little along its length (HatsuTint.shimmer).
var tint := HatsuTint.AUTO
var _auto_tint := true
var _shown_tint := TINT
var _iridescent := false
var _path: Array[Dictionary] = []
var _strength := 0.0
## -1 while only shown; 0..1 along the path while travelling back.
var _travel := -1.0
var _arrive := -1.0
var _band: MeshInstance3D
var _band_mesh := ImmediateMesh.new()
var _band_mat: StandardMaterial3D
var _ghost: GPUParticles3D
var _ghost_glow: MeshInstance3D
var _ghost_glow_mat: ShaderMaterial
var _wake: GPUParticles3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _light: OmniLight3D


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_transform = Transform3D.IDENTITY
	_auto_tint = tint.a <= 0.0
	_shown_tint = _owner_tint() if _auto_tint else Color(tint, 1.0)
	_band_mat = StandardMaterial3D.new()
	_band_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_band_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_band_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_band_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_band_mat.vertex_color_use_as_albedo = true
	_band_mat.albedo_texture = _soft_line_texture()
	_band = MeshInstance3D.new()
	_band.mesh = _band_mesh
	_band.material_override = _band_mat
	_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_band)
	_ghost = _smoke_column()
	add_child(_ghost)
	var visual := player.get_node_or_null("AuraVisual") as AuraVisual
	_ghost_glow_mat = ShaderMaterial.new()
	_ghost_glow_mat.shader = GLOW_SHADER
	_ghost_glow_mat.set_shader_parameter("color", HatsuTint.core(_shown_tint))
	_ghost_glow_mat.set_shader_parameter("noise_tex", visual.noise if visual else null)
	_ghost_glow_mat.set_shader_parameter("core", 0.12)
	_ghost_glow_mat.set_shader_parameter("halo", 0.45)
	_ghost_glow_mat.set_shader_parameter("roil", 0.5)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_ghost_glow = MeshInstance3D.new()
	_ghost_glow.mesh = quad
	_ghost_glow.material_override = _ghost_glow_mat
	_ghost_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost_glow.scale = Vector3.ONE * 0.5
	add_child(_ghost_glow)
	_wake = _wake_particles()
	add_child(_wake)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.92
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 6
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring_mat.albedo_color = Color(HatsuTint.rim(_shown_tint), 0.0)
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_light = OmniLight3D.new()
	_light.light_color = _shown_tint
	_light.omni_range = 3.0
	add_child(_light)
	clear()


## The colour of the technique this hangs under.
func _owner_tint() -> Color:
	var owner_node := get_parent()
	var c := HatsuTint.of(owner_node) if owner_node else HatsuTint.of_user(player)
	var category: Variant = owner_node.get(&"category") if owner_node else null
	_iridescent = category != null and HatsuTint.iridescent(int(category))
	return Color(c, 1.0)


## Re-colours the band, ghost, wake, ring and light.
func set_tint(c: Color) -> void:
	_shown_tint = Color(c, 1.0)
	tint = _shown_tint
	if _ghost_glow_mat == null:
		return
	_ghost_glow_mat.set_shader_parameter("color", HatsuTint.core(_shown_tint))
	_ring_mat.albedo_color = Color(HatsuTint.rim(_shown_tint), _ring_mat.albedo_color.a)
	_light.light_color = _shown_tint
	for p: GPUParticles3D in [_ghost, _wake]:
		var m := p.process_material as ParticleProcessMaterial
		if m:
			m.color = Color(HatsuTint.haze(_shown_tint), m.color.a)


## Shows the path (newest sample first) at `strength` 0..1+.
func show_path(path: Array[Dictionary], strength: float) -> void:
	if _auto_tint and _strength <= 0.0:
		var c := _owner_tint()
		if not c.is_equal_approx(_shown_tint):
			var keep_auto := _auto_tint
			set_tint(c)
			_auto_tint = keep_auto
	_path = path
	_strength = strength
	_travel = -1.0
	_arrive = -1.0
	set_process(true)


func hide_path() -> void:
	_strength = 0.0
	_path = []
	_ghost.emitting = false
	set_process(true)


## Released: the trip back begins along the path last shown.
func begin_travel() -> void:
	_travel = 0.0
	_wake.emitting = true
	set_process(true)


## How far along the trip back (0..1) and where the body is now.
func travel(t: float, at: Vector3) -> void:
	_travel = t
	_wake.global_position = at + Vector3.UP * BAND_HEIGHT


## The body arrived at `at`: the ghost folds into it.
func arrive(at: Vector3) -> void:
	_travel = -1.0
	_arrive = 0.0
	_path = []
	_wake.emitting = false
	_ghost.emitting = false
	_ring.global_position = at + Vector3.UP * 0.04
	_light.global_position = at + Vector3.UP * 1.1
	_ghost_glow.global_position = at + Vector3.UP * 1.15


func clear() -> void:
	_path = []
	_strength = 0.0
	_travel = -1.0
	_arrive = -1.0
	_band_mesh.clear_surfaces()
	_ghost.emitting = false
	_wake.emitting = false
	_ghost_glow.visible = false
	_ring.visible = false
	_light.visible = false
	set_process(false)


func _process(delta: float) -> void:
	_band_mesh.clear_surfaces()
	if _arrive >= 0.0:
		_step_arrive(delta)
		return
	if _path.size() < 2 or _strength <= 0.0:
		_ghost_glow.visible = false
		_light.visible = false
		if not _ghost.emitting and not _wake.emitting:
			set_process(false)
		return
	var end: Vector3 = _path.back().p
	_ghost.global_position = end + Vector3.UP * 0.9
	_ghost.emitting = true
	_ghost.amount_ratio = clampf(_strength, 0.2, 1.0)
	_ghost_glow.visible = true
	_ghost_glow.global_position = end + Vector3.UP * 1.15
	var t := Time.get_ticks_msec() * 0.001
	var pull := clampf(_travel, 0.0, 1.0) if _travel >= 0.0 else 0.0
	_ghost_glow_mat.set_shader_parameter("energy", 2.0 + 2.5 * _strength + 4.0 * pull)
	_ghost_glow_mat.set_shader_parameter("strength", clampf(_strength * (0.8 + 0.2 * sin(t * 3.1)), 0.0, 1.0))
	_light.visible = true
	_light.global_position = end + Vector3.UP * 1.1
	_light.light_energy = 0.5 * _strength + 1.5 * pull
	_draw_band()


## A camera-facing band through the path, from the body (or, travelling,
## from where the body has got to) to the ghost.
func _draw_band() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var count := _path.size()
	var start := 0
	if _travel >= 0.0:
		var u := _travel * _travel * (3.0 - 2.0 * _travel)
		start = mini(int(u * float(count - 1)), count - 2)
	# Samples taken while standing still coincide; drop them, so a path with
	# no length draws nothing rather than an empty surface.
	var points: Array[Vector3] = []
	var at: Array[int] = []
	for i in range(start, count):
		var p: Vector3 = _path[i].p + Vector3.UP * BAND_HEIGHT
		if points.is_empty() or points[-1].distance_squared_to(p) > 0.000001:
			points.append(p)
			at.append(i)
	if points.size() < 2:
		return
	var t := Time.get_ticks_msec() * 0.001
	_band_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _band_mat)
	for k in points.size() - 1:
		var a := points[k]
		var b := points[k + 1]
		# Specialization's opal play: the hue drifts a little along the band.
		var band := HatsuTint.shimmer(_shown_tint, t * 0.6 + float(k) * 0.12) if _iridescent else _shown_tint
		var along := (b - a)
		var s0 := float(at[k]) / float(count - 1)
		var s1 := float(at[k + 1]) / float(count - 1)
		# Denser toward the past, with a slow ripple running back along it.
		var a0 := _strength * (0.15 + 0.65 * s0) * (0.8 + 0.2 * sin(s0 * 24.0 - t * 6.0))
		var a1 := _strength * (0.15 + 0.65 * s1) * (0.8 + 0.2 * sin(s1 * 24.0 - t * 6.0))
		var w0 := BAND_WIDTH * (0.6 + 0.8 * s0)
		var w1 := BAND_WIDTH * (0.6 + 0.8 * s1)
		var side0 := along.cross(eye - a).normalized() * w0
		var side1 := along.cross(eye - b).normalized() * w1
		var quad := [a - side0, a + side0, b + side1, b - side1]
		var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		var alphas := [a0, a0, a1, a1]
		for i: int in [0, 1, 2, 0, 2, 3]:
			_band_mesh.surface_set_color(Color(band, clampf(alphas[i], 0.0, 1.0)))
			_band_mesh.surface_set_uv(uvs[i])
			_band_mesh.surface_add_vertex(quad[i])
	_band_mesh.surface_end()


func _step_arrive(delta: float) -> void:
	_arrive += delta
	var r := clampf(_arrive / ARRIVE_TIME, 0.0, 1.0)
	_ring.visible = r < 1.0
	_ring.scale = Vector3(0.3 + 1.6 * r, 0.6, 0.3 + 1.6 * r)
	_ring_mat.albedo_color.a = 0.5 * (1.0 - r) * (1.0 - r)
	_ghost_glow.visible = r < 0.5
	_ghost_glow.scale = Vector3.ONE * lerpf(0.9, 0.1, r * 2.0)
	_ghost_glow_mat.set_shader_parameter("energy", 7.0 * (1.0 - r))
	_ghost_glow_mat.set_shader_parameter("strength", 1.0 - r)
	_light.visible = true
	_light.light_energy = 3.0 * (1.0 - r)
	if r >= 1.0:
		_ghost_glow.scale = Vector3.ONE * 0.5
		clear()


## The ghost: smoke drifting up out of a body-sized column.
func _smoke_column() -> GPUParticles3D:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(0.16, 0.78, 0.12)
	process.direction = Vector3.UP
	process.spread = 25.0
	process.initial_velocity_min = 0.05
	process.initial_velocity_max = 0.22
	process.gravity = Vector3(0, 0.18, 0)
	process.damping_min = 0.5
	process.damping_max = 1.0
	process.scale_min = 0.7
	process.scale_max = 1.3
	process.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.4), Vector2(0.35, 1.0), Vector2(1, 1.3)])
	process.color = Color(HatsuTint.haze(_shown_tint), 0.36)
	process.color_ramp = AuraVisual.fade_ramp()
	process.angle_min = 0.0
	process.angle_max = 360.0
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.6
	process.turbulence_noise_scale = 2.4
	process.turbulence_influence_min = 0.02
	process.turbulence_influence_max = 0.06
	var particles := GPUParticles3D.new()
	particles.amount = 90
	particles.lifetime = 1.1
	particles.local_coords = false
	particles.process_material = process
	particles.draw_pass_1 = AuraVisual.particle_quad(0.22, 1.2)
	particles.visibility_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 5, 4))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.emitting = false
	return particles


## Smoke streaming off the body as it rushes back.
func _wake_particles() -> GPUParticles3D:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(0.18, 0.7, 0.18)
	process.direction = Vector3.UP
	process.spread = 180.0
	process.initial_velocity_min = 0.05
	process.initial_velocity_max = 0.4
	process.gravity = Vector3(0, 0.3, 0)
	process.damping_min = 1.0
	process.damping_max = 2.0
	process.scale_min = 0.6
	process.scale_max = 1.2
	process.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.5), Vector2(0.3, 1.0), Vector2(1, 1.4)])
	process.color = Color(HatsuTint.haze(_shown_tint), 0.4)
	process.color_ramp = AuraVisual.fade_ramp()
	var particles := GPUParticles3D.new()
	particles.amount = 120
	particles.lifetime = 0.8
	particles.local_coords = false
	particles.process_material = process
	particles.draw_pass_1 = AuraVisual.particle_quad(0.2, 1.3)
	particles.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 20, 60))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.emitting = false
	return particles


## A soft line across the band's width, so its edges dissolve.
static func _soft_line_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 0))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.5, Color(1, 1, 1, 1))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 4
	return texture
