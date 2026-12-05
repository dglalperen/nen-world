class_name FeelFx
extends Node3D
## Small one-shot effects for movement and hit feel:
## - dust: pale ground dust kicked up by a slide, a fall or a hard landing,
##   low and spreading, thrown along the motion;
## - guard_sparks: a burst of white aura flecks where a blow meets a raised
##   guard, denser and brighter the more Ryu the guard holds (aura is white:
##   it reads as the shroud splashing, not as fire);
## - step_burst: the white puff of aura pushed out of the legs by an aura step
##   or an air dash, streaming back from the direction of travel;
## - parry_flash: a sharp white flash and a thin ring snapping open where a
##   guard raised on time turned a blow aside (crisper and shorter than a
##   block: a parry costs the guard nothing, it reads as a click, not a crunch);
## - guard_shatter: the guard's aura bursting apart when it is worn to nothing,
##   flecks flung out in a ring and a slow cloud of shroud drifting down.
## - ren_flare: Ren raised in a fight bursting outward: a low ring of white
##   shroud rolling out along the ground to the flare's reach, a pressure
##   ring at chest height and a pale flash, the smoke thinning as it goes;
## - armour_flare: a light blow taken in Ren's shroud: a small, dense white
##   bloom flattened against the body and a few flecks, no splash;
## - charge_glint: a held heavy reaching full charge: a hard glint at the fist;
## - wall_splat: a body slammed into a wall: dust and grit off the wall and
##   a ring across its face.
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


## A parry at `point`: a hard white flash, a ring opening across `normal`
## (toward the attacker), a few needle-bright flecks. Called by PlayerCombat,
## the sparring partners, wanderers and Oboro when GuardState returns PARRY.
static func parry_flash(parent: Node, point: Vector3, normal: Vector3) -> FeelFx:
	if parent == null:
		return null
	_build_shared()
	var low := GraphicsQuality.level(&"effects") == GraphicsQuality.LOW
	var fx := FeelFx.new()
	parent.add_child(fx)
	fx.global_position = point
	var n := normal.normalized() if normal.length_squared() > 0.001 else Vector3.BACK
	fx._emit_flash(0.7, Color(1.8, 1.8, 1.9, 1.0), 0.12)
	fx._emit_ring(n, 0.7, 0.2, Color(1.6, 1.6, 1.7, 0.9))
	if not low:
		fx._emit_ring(n, 0.45, 0.13, Color(1.3, 1.3, 1.4, 0.7))
		var process := ParticleProcessMaterial.new()
		process.direction = n
		process.spread = 80.0
		process.initial_velocity_min = 5.0
		process.initial_velocity_max = 9.0
		process.damping_min = 16.0
		process.damping_max = 22.0
		process.scale_min = 0.4
		process.scale_max = 0.8
		process.scale_curve = _curve_texture([Vector2(0.0, 1.0), Vector2(1.0, 0.0)])
		process.color_ramp = _ramp(Color(1.0, 1.0, 1.0), 1.0)
		fx._emit(process, _spark_material, 14, 0.22, 0.05, 1.0)
	return fx


## The guard's aura bursting apart at `point` (the forearms): a pop of light,
## flecks flung out in every direction, then a slow cloud of white shroud
## sinking as it thins. Called when GuardState returns BREAK.
static func guard_shatter(parent: Node, point: Vector3) -> FeelFx:
	if parent == null:
		return null
	_build_shared()
	var low := GraphicsQuality.level(&"effects") == GraphicsQuality.LOW
	var fx := FeelFx.new()
	parent.add_child(fx)
	fx.global_position = point
	fx._emit_flash(0.9, Color(1.5, 1.5, 1.55, 0.9), 0.22)
	fx._emit_ring(Vector3.UP, 1.1, 0.32, Color(1.2, 1.2, 1.25, 0.7))
	var shards := ParticleProcessMaterial.new()
	shards.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	shards.emission_sphere_radius = 0.12
	shards.direction = Vector3.UP
	shards.spread = 180.0
	shards.initial_velocity_min = 3.0
	shards.initial_velocity_max = 7.5
	shards.damping_min = 7.0
	shards.damping_max = 11.0
	shards.gravity = Vector3(0.0, -2.5, 0.0)
	shards.scale_min = 0.5
	shards.scale_max = 1.1
	shards.scale_curve = _curve_texture([Vector2(0.0, 1.0), Vector2(1.0, 0.1)])
	shards.color_ramp = _ramp(Color(1.0, 1.0, 1.0), 0.95)
	fx._emit(shards, _spark_material, 12 if low else 30, 0.5, 0.07, 1.0)
	if not low:
		var cloud := ParticleProcessMaterial.new()
		cloud.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		cloud.emission_sphere_radius = 0.25
		cloud.direction = Vector3.UP
		cloud.spread = 180.0
		cloud.initial_velocity_min = 0.6
		cloud.initial_velocity_max = 1.6
		cloud.damping_min = 2.5
		cloud.damping_max = 4.0
		cloud.gravity = Vector3(0.0, -0.35, 0.0)
		cloud.scale_min = 0.8
		cloud.scale_max = 1.5
		cloud.scale_curve = _curve_texture([Vector2(0.0, 0.5), Vector2(0.5, 1.0), Vector2(1.0, 1.4)])
		cloud.color_ramp = _ramp(Color(0.96, 0.97, 1.0), 0.45)
		cloud.angle_max = 360.0
		fx._emit(cloud, _wisp_material, 10, 1.1, 0.3, 0.85)
	return fx


## The Ren flare at `point` (feet), `power` 0.3..1.3, reaching about
## `radius` m (NenController.FLARE_RADIUS; passed in so this file stays free
## of the player's dependencies). Low quality: the rings and the flash only.
static func ren_flare(parent: Node, point: Vector3, power: float, radius := 2.5) -> FeelFx:
	if parent == null:
		return null
	_build_shared()
	var low := GraphicsQuality.level(&"effects") == GraphicsQuality.LOW
	var p := clampf(power, 0.3, 1.3)
	var fx := FeelFx.new()
	parent.add_child(fx)
	fx.global_position = point
	var reach := radius * (0.8 + 0.25 * p)
	fx._emit_ring(Vector3.UP, reach, 0.34, Color(1.25, 1.25, 1.3, 0.75))
	var chest := FeelFx.new()
	fx.add_child(chest)
	chest.position = Vector3.UP * 1.1
	chest._emit_ring(Vector3.UP, reach * 0.8, 0.26, Color(1.1, 1.1, 1.15, 0.5))
	chest._emit_flash(1.2 + 0.6 * p, Color(1.3, 1.3, 1.35, 0.55), 0.2)
	if not low:
		# The shroud rolling out along the ground: slow, soft, thinning.
		var roll := ParticleProcessMaterial.new()
		roll.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		roll.emission_ring_axis = Vector3.UP
		roll.emission_ring_radius = 0.35
		roll.emission_ring_inner_radius = 0.2
		roll.emission_ring_height = 0.2
		roll.direction = Vector3(1, 0.15, 0)
		roll.spread = 180.0
		roll.flatness = 0.85
		roll.initial_velocity_min = 4.0 + 2.0 * p
		roll.initial_velocity_max = 6.5 + 3.0 * p
		roll.damping_min = 5.0
		roll.damping_max = 7.0
		roll.gravity = Vector3(0.0, 0.5, 0.0)
		roll.scale_min = 0.8
		roll.scale_max = 1.5
		roll.scale_curve = _curve_texture([Vector2(0.0, 0.4), Vector2(0.4, 1.0), Vector2(1.0, 1.6)])
		roll.color_ramp = _ramp(Color(0.97, 0.98, 1.0), 0.42)
		roll.angle_max = 360.0
		fx._emit(roll, _wisp_material, int(18 + 14 * p), 0.9, 0.55, 0.95)
		# A column of aura thrown up off the body.
		var lift := ParticleProcessMaterial.new()
		lift.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		lift.emission_sphere_radius = 0.35
		lift.direction = Vector3.UP
		lift.spread = 35.0
		lift.initial_velocity_min = 1.5
		lift.initial_velocity_max = 3.5 + 1.5 * p
		lift.damping_min = 3.0
		lift.damping_max = 5.0
		lift.scale_min = 0.7
		lift.scale_max = 1.3
		lift.scale_curve = _curve_texture([Vector2(0.0, 0.5), Vector2(0.5, 1.0), Vector2(1.0, 1.4)])
		lift.color_ramp = _ramp(Color(0.97, 0.98, 1.0), 0.35)
		lift.angle_max = 360.0
		chest._emit(lift, _wisp_material, int(8 + 8 * p), 0.8, 0.4, 0.9)
	return fx


## A light blow absorbed by Ren's shroud at `point`, `normal` toward the
## attacker, `ren` 0..1 (denser for more).
static func armour_flare(parent: Node, point: Vector3, normal: Vector3, ren: float) -> FeelFx:
	if parent == null:
		return null
	_build_shared()
	var fx := FeelFx.new()
	parent.add_child(fx)
	fx.global_position = point
	var n := normal.normalized() if normal.length_squared() > 0.001 else Vector3.BACK
	var r := clampf(ren, 0.2, 1.0)
	fx._emit_flash(0.45 + 0.35 * r, Color(1.5, 1.5, 1.55, 0.85), 0.14)
	fx._emit_ring(n, 0.35 + 0.2 * r, 0.16, Color(1.3, 1.3, 1.35, 0.7))
	if GraphicsQuality.level(&"effects") != GraphicsQuality.LOW:
		var process := ParticleProcessMaterial.new()
		process.direction = n
		process.spread = 70.0
		process.flatness = 0.6
		process.initial_velocity_min = 1.5
		process.initial_velocity_max = 3.0
		process.damping_min = 10.0
		process.damping_max = 14.0
		process.scale_min = 0.5
		process.scale_max = 0.9
		process.scale_curve = _curve_texture([Vector2(0.0, 1.0), Vector2(1.0, 0.2)])
		process.color_ramp = _ramp(Color(1.0, 1.0, 1.0), 0.9)
		fx._emit(process, _spark_material, 8, 0.25, 0.05, 1.0)
	return fx


## A held heavy at full charge: a hard little glint at the fist.
static func charge_glint(parent: Node, point: Vector3) -> FeelFx:
	if parent == null:
		return null
	_build_shared()
	var fx := FeelFx.new()
	parent.add_child(fx)
	fx.global_position = point
	fx._emit_flash(0.4, Color(1.8, 1.8, 1.9, 0.9), 0.18)
	fx._emit_ring(Vector3.UP, 0.3, 0.16, Color(1.4, 1.4, 1.45, 0.7))
	return fx


## A body slammed into a wall at `point`, `normal` out of the wall.
static func wall_splat(parent: Node, point: Vector3, normal: Vector3) -> FeelFx:
	if parent == null:
		return null
	var fx := dust(parent, point, normal, 0.8)
	if fx == null:
		return null
	fx._emit_ring(normal, 0.8, 0.22, Color(1.1, 1.1, 1.15, 0.6))
	fx._emit_flash(0.6, Color(1.2, 1.2, 1.25, 0.5), 0.14)
	return fx


## Hit-stop (real seconds) for a blow: the move's own (`base`), scaled by
## how hard it landed (`damage`, on the 100-health scale) and by how cleanly
## (`outcome`, GuardState.Outcome): a clean heavy holds longest, a block is
## a short clack, a parry a crisp click, a broken guard the longest of all
## (the moment everything opens). Always applied through
## TimeScaleCoordinator by the caller. Pure, unit-tested.
static func impact_stop(base: float, damage: float, outcome: int, heavy := false) -> float:
	var power := clampf(damage / 40.0, 0.0, 1.0)
	var stop := base * (0.8 + 0.9 * sqrt(power))
	match outcome:
		1: # BLOCK
			stop = base * 0.6
		2: # PARRY
			stop = 0.09
		3: # BREAK
			stop = maxf(stop, 0.12) + 0.03
	if heavy and outcome == 0:
		stop += 0.02
	return clampf(stop, 0.035, 0.16)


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


func _emit_flash(size: float, color := Color(1.4, 1.4, 1.45, 0.8), time := 0.16) -> void:
	var flash := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	flash.mesh = quad
	var mat := _spark_material.duplicate() as StandardMaterial3D
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = false
	mat.albedo_color = color
	flash.material_override = mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flash)
	var tween := flash.create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(mat, "albedo_color:a", 0.0, time)
	tween.parallel().tween_property(flash, "scale", Vector3.ONE * 1.6, time)


## A thin white ring opening across `normal` to `radius` (m) over `time` (s),
## fading as it goes: the pressure front of a parry or a guard giving way.
func _emit_ring(normal: Vector3, radius: float, time: float, color: Color) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.95
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 4
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	var side := normal.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	side = side.normalized()
	# The torus lies in its local XZ plane: point its +Y along the normal.
	ring.basis = Basis(side, normal, side.cross(normal)).orthonormalized()
	ring.scale = Vector3.ONE * 0.05
	var tween := ring.create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(ring, "scale", Vector3.ONE * radius, time)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, time * 1.4)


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
