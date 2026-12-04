class_name FeelFx
extends Node3D
## Small one-shot effects for movement and hit feel:
## - dust: pale ground dust kicked up by a slide, a fall or a hard landing,
##   low and spreading, thrown along the motion;
## - guard_sparks: a burst of white aura flecks where a blow meets a raised
##   guard, denser and brighter the more Ryu the guard holds (aura is white:
##   it reads as the shroud splashing, not as fire);
## - step_burst: the white puff of aura pushed out of the legs by an aura step
##   or an air dash, streaming back from the direction of travel.
## Each frees itself when done. Particle counts are small on purpose.

const LIFETIME := 1.6

static var _soft: GradientTexture2D
static var _dust_material: StandardMaterial3D
static var _spark_material: StandardMaterial3D
static var _wisp_material: StandardMaterial3D

var _age := 0.0
var _life := LIFETIME


## Ground dust at `point`, thrown along `direction` (world; may be zero),
## `amount` 0..1 (a slide ~0.4, a body landing ~1).
static func dust(parent: Node, point: Vector3, direction: Vector3, amount: float) -> FeelFx:
	if parent == null or amount <= 0.02:
		return null
	_build_shared()
	var fx := FeelFx.new()
	parent.add_child(fx)
	fx.global_position = point + Vector3.UP * 0.05
	var flat := Vector3(direction.x, 0.0, direction.z)
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.18 + 0.15 * amount
	process.direction = (flat.normalized() * 0.8 + Vector3.UP * 0.45).normalized() if flat.length_squared() > 0.01 else Vector3.UP
	process.spread = 70.0 if flat.length_squared() > 0.01 else 85.0
	process.initial_velocity_min = 0.4 + 0.8 * amount
	process.initial_velocity_max = 1.2 + 2.2 * amount
	process.damping_min = 3.0
	process.damping_max = 5.0
	process.gravity = Vector3(0.0, 0.25, 0.0)
	process.scale_min = 0.7
	process.scale_max = 1.4
	process.scale_curve = _curve_texture([Vector2(0.0, 0.4), Vector2(0.4, 0.9), Vector2(1.0, 1.4)])
	process.color_ramp = _ramp(Color(0.78, 0.72, 0.62), 0.36)
	process.angle_max = 360.0
	fx._emit(process, _dust_material, int(6 + 12 * amount), 1.1 + 0.4 * amount, 0.32 + 0.2 * amount, 0.9)
	return fx


## Aura flecks off a guard at `point`, splashing back along `normal` (toward
## the attacker). `density` is the guarding forearm's aura density.
static func guard_sparks(parent: Node, point: Vector3, normal: Vector3, density: float) -> FeelFx:
	if parent == null:
		return null
	_build_shared()
	var strength := clampf(density / 3.0, 0.25, 1.4)
	var fx := FeelFx.new()
	parent.add_child(fx)
	fx.global_position = point
	var process := ParticleProcessMaterial.new()
	process.direction = normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	process.spread = 55.0
	process.initial_velocity_min = 2.0 + 2.0 * strength
	process.initial_velocity_max = 4.5 + 4.0 * strength
	process.damping_min = 9.0
	process.damping_max = 14.0
	process.gravity = Vector3(0.0, 0.6, 0.0)
	process.scale_min = 0.5
	process.scale_max = 1.0
	process.scale_curve = _curve_texture([Vector2(0.0, 1.0), Vector2(1.0, 0.15)])
	process.color_ramp = _ramp(Color(1.0, 1.0, 1.0), 0.95)
	fx._emit(process, _spark_material, int(10 + 16 * strength), 0.32, 0.05 + 0.03 * strength, 1.0)
	# A soft white bloom where the shroud took it.
	fx._emit_flash(0.35 + 0.35 * strength)
	return fx


## Aura pushed out of the legs, streaming back from `direction` (world).
static func step_burst(parent: Node, point: Vector3, direction: Vector3, power: float) -> FeelFx:
	if parent == null:
		return null
	_build_shared()
	var fx := FeelFx.new()
	parent.add_child(fx)
	fx.global_position = point
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.2
	var back := -Vector3(direction.x, 0.0, direction.z)
	process.direction = (back.normalized() + Vector3.UP * 0.6).normalized() if back.length_squared() > 0.01 else Vector3.UP
	process.spread = 40.0
	process.initial_velocity_min = 1.0 + power
	process.initial_velocity_max = 2.5 + 2.0 * power
	process.damping_min = 4.0
	process.damping_max = 7.0
	process.gravity = Vector3(0.0, 1.2, 0.0)
	process.scale_min = 0.6
	process.scale_max = 1.2
	process.scale_curve = _curve_texture([Vector2(0.0, 0.5), Vector2(0.5, 1.0), Vector2(1.0, 1.5)])
	process.color_ramp = _ramp(Color(0.96, 0.97, 1.0), 0.5)
	process.angle_max = 360.0
	fx._emit(process, _wisp_material, int(8 + 8 * power), 0.7, 0.26, 0.9)
	return fx


func _process(delta: float) -> void:
	# Effects keep their pace through hit-stop: they read as part of the hit.
	var real := delta / Engine.time_scale if Engine.time_scale > 0.001 and Engine.time_scale < 0.999 else delta
	_age += minf(real, 0.1)
	if _age > _life:
		queue_free()


func _emit(process: ParticleProcessMaterial, material: Material, amount: int, lifetime: float, size: float, explosiveness: float) -> void:
	var particles := GPUParticles3D.new()
	particles.amount = maxi(amount, 3)
	particles.lifetime = lifetime
	particles.one_shot = true
	particles.explosiveness = explosiveness
	particles.local_coords = false
	particles.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = material
	particles.draw_pass_1 = quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	particles.emitting = true
	_life = maxf(_life, lifetime + 0.3)


func _emit_flash(size: float) -> void:
	var flash := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	flash.mesh = quad
	var mat := _spark_material.duplicate() as StandardMaterial3D
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = false
	mat.albedo_color = Color(1.4, 1.4, 1.45, 0.8)
	flash.material_override = mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flash)
	var tween := flash.create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.16)
	tween.parallel().tween_property(flash, "scale", Vector3.ONE * 1.6, 0.16)


static func _curve_texture(points: Array) -> CurveTexture:
	var curve := Curve.new()
	for p: Vector2 in points:
		curve.add_point(p)
	var tex := CurveTexture.new()
	tex.curve = curve
	return tex


static func _ramp(color: Color, alpha: float) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(color, 0.0))
	g.set_color(1, Color(color, 0.0))
	g.add_point(0.08, Color(color, alpha))
	g.add_point(0.45, Color(color, alpha * 0.5))
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex


static func _build_shared() -> void:
	if _soft:
		return
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.3, Color(1, 1, 1, 0.6))
	gradient.add_point(0.6, Color(1, 1, 1, 0.18))
	_soft = GradientTexture2D.new()
	_soft.gradient = gradient
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(0.5, 0.0)
	_soft.width = 64
	_soft.height = 64
	_dust_material = _particle_material(false)
	_spark_material = _particle_material(true)
	_wisp_material = _particle_material(false)
	_wisp_material.albedo_color = Color(1, 1, 1, 1)


static func _particle_material(additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft
	return m
