class_name AuraShotBurst
extends Node3D
## Where an Aura Shot ends.
##
## TARGET (a dummy, a crate): the ball bursts. A hard white flash and pressure
## ring from HitEffect, plus its own heavier part: a ring of aura opening
## along the surface, a cloud of smoke thrown back toward the shooter that
## swells and rises, and a brief light.
## SURFACE (a wall, the floor): it splashes. The aura can't go through, so it
## spreads across the surface in a flat ring of smoke, leaves a soft glowing
## mark that cools off, and a little curls back up.
## FIZZLE: the ball came apart (out of range, let go too early): just a soft
## puff that drifts up and thins.
##
## `strength` (0..1) is what was left of the ball's aura when it got there.

enum Kind { TARGET, SURFACE, FIZZLE }

const LIFETIME := 2.4
const RING_TIME := 0.38
const MARK_TIME := 1.6
## The house white, for a burst nobody coloured (warm-up, plain aura).
const TINT := AuraShot.TINT

static var _soft_texture: GradientTexture2D

var kind := Kind.TARGET
## The colour of the ability that burst (HatsuTint): ring, mark, smoke, light.
var tint := TINT
var size := 1.0
var strength := 1.0
var _age := 0.0
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _mark: MeshInstance3D
var _mark_mat: StandardMaterial3D
var _light: OmniLight3D


## Spawns a burst at `point`; `normal` points out of the surface (back toward
## the shooter for a target). `size_` 0..1 is the ball's size, `strength_` its
## remaining aura, `tint_` the ability's colour (HatsuTint; the house white
## if left out).
static func spawn(parent: Node, point: Vector3, normal: Vector3, size_: float, kind_: Kind,
		strength_: float = 1.0, tint_: Color = TINT) -> AuraShotBurst:
	var fx := AuraShotBurst.new()
	fx.kind = kind_
	fx.tint = Color(tint_.r, tint_.g, tint_.b) if tint_.a > 0.0 else TINT
	fx.size = clampf(size_, 0.2, 1.0)
	fx.strength = clampf(strength_, 0.1, 1.0)
	parent.add_child(fx)
	fx.global_position = point
	var n := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var side := n.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = n.cross(Vector3.FORWARD)
	side = side.normalized()
	fx.global_basis = Basis(side, n, side.cross(n)).orthonormalized() # local +Y = the normal
	fx._build()
	return fx


## Built once placed: the smoke's world-up gravity depends on the orientation.
func _build() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build_texture()
	var s := size * lerpf(0.6, 1.0, strength)
	match kind:
		Kind.TARGET:
			HitEffect.spawn(get_parent(), global_position, global_basis.y, 0.55 + 0.5 * s, false)
			_add_ring(s)
			# The ball's own aura bursting back off the target, swelling as it rises.
			_add_smoke(int(18 + 26 * s), 1.6, 0.8 + 1.8 * s, 75.0, 0.0, 0.4 * strength + 0.14, 0.3 * (0.6 + s))
			_add_smoke(int(8 + 10 * s), 2.0, 0.3 + 0.5 * s, 160.0, 0.0, 0.22 * strength + 0.08, 0.42 * (0.6 + s))
			_add_light(4.0 * s)
		Kind.SURFACE:
			HitEffect.spawn(get_parent(), global_position, global_basis.y, 0.45 + 0.4 * s, false)
			_add_ring(s * 1.15)
			# Smoke fanning out across the surface, then a little curling back up.
			_add_smoke(int(18 + 22 * s), 1.6, 0.2, 12.0, 2.5 + 3.5 * s, 0.3 * strength + 0.1, 0.24 * (0.6 + s))
			_add_smoke(int(6 + 8 * s), 1.8, 0.4 + 0.6 * s, 50.0, 0.0, 0.2 * strength + 0.08, 0.3 * (0.6 + s))
			_add_mark(s)
			_add_light(2.6 * s)
		Kind.FIZZLE:
			_add_smoke(int(8 + 10 * s), 1.3, 0.3 + 0.4 * s, 180.0, 0.4, 0.22, 0.18 * (0.6 + s))


func _process(delta: float) -> void:
	_age += delta
	if _ring:
		var r := clampf(_age / RING_TIME, 0.0, 1.0)
		var grow := 1.0 - pow(1.0 - r, 3.0)
		var radius := size * (0.12 + 0.7 * grow) * (1.3 if kind == Kind.SURFACE else 1.0)
		_ring.scale = Vector3(radius, 0.5 + 0.5 * (1.0 - r), radius)
		_ring_mat.albedo_color.a = 0.6 * strength * (1.0 - r) * (1.0 - r)
		_ring.visible = r < 1.0
	if _mark:
		var m := clampf(_age / MARK_TIME, 0.0, 1.0)
		_mark_mat.albedo_color.a = 0.85 * strength * pow(1.0 - m, 2.0)
		_mark.scale = Vector3.ONE * size * lerpf(0.7, 1.15, 1.0 - pow(1.0 - m, 3.0))
		_mark.visible = m < 1.0
	if _light:
		_light.light_energy = _light.get_meta("peak") * maxf(0.0, 1.0 - _age / 0.22)
	if _age > LIFETIME:
		queue_free()


## A ring of aura opening along the surface (local XZ plane).
func _add_ring(s: float) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 8
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var edge := HatsuTint.rim(tint)
	_ring_mat.albedo_color = Color(edge.r * 1.4, edge.g * 1.4, edge.b * 1.5, 0.9)
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position = Vector3.UP * 0.03
	_ring.scale = Vector3.ONE * 0.01 * s
	add_child(_ring)


## A soft glowing mark on the surface where the aura spread and cooled.
func _add_mark(s: float) -> void:
	_mark_mat = StandardMaterial3D.new()
	_mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mark_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mark_mat.albedo_texture = _soft_texture
	_mark_mat.albedo_color = Color(tint.r * 1.2, tint.g * 1.2, tint.b * 1.3, 0.85)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (0.6 + 0.9 * s)
	_mark = MeshInstance3D.new()
	_mark.mesh = plane
	_mark.material_override = _mark_mat
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mark.position = Vector3.UP * 0.012
	add_child(_mark)


func _add_light(energy: float) -> void:
	_light = OmniLight3D.new()
	_light.light_color = HatsuTint.haze(tint)
	_light.omni_range = 3.5 + 2.0 * size
	_light.light_energy = energy * strength
	_light.set_meta("peak", energy * strength)
	_light.position = Vector3.UP * 0.25
	add_child(_light)


## One-shot smoke along local +Y. `radial` > 0 throws it out along the surface
## plane instead (a ring emitter around the normal).
func _add_smoke(amount: int, lifetime: float, speed: float, spread: float, radial: float,
		alpha: float, puff: float) -> void:
	var process := ParticleProcessMaterial.new()
	if radial > 0.0:
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		process.emission_ring_axis = Vector3.UP
		process.emission_ring_radius = 0.12 * size
		process.emission_ring_inner_radius = 0.02
		process.emission_ring_height = 0.02
		process.radial_velocity_min = radial * 0.6
		process.radial_velocity_max = radial
	else:
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		process.emission_sphere_radius = 0.1 * size
	process.direction = Vector3.UP
	process.spread = spread
	process.initial_velocity_min = speed * 0.4
	process.initial_velocity_max = speed
	process.damping_min = 3.0
	process.damping_max = 5.5
	process.gravity = global_basis.inverse() * Vector3(0, 0.5, 0) # rises in world space
	process.scale_min = 0.7
	process.scale_max = 1.4
	process.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.35), Vector2(0.3, 1.0), Vector2(1, 1.6)])
	process.color = Color(HatsuTint.haze(tint), alpha)
	process.color_ramp = AuraVisual.fade_ramp()
	process.angle_min = 0.0
	process.angle_max = 360.0
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 1.0
	process.turbulence_noise_scale = 2.2
	process.turbulence_influence_min = 0.04
	process.turbulence_influence_max = 0.12
	var particles := GPUParticles3D.new()
	particles.amount = maxi(amount, 4)
	particles.lifetime = lifetime
	particles.one_shot = true
	particles.explosiveness = 0.9
	particles.local_coords = true
	particles.process_material = process
	particles.draw_pass_1 = AuraVisual.particle_quad(puff * 2.0, 1.3)
	particles.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	particles.emitting = true


static func _build_texture() -> void:
	if _soft_texture:
		return
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.25, Color(1, 1, 1, 0.6))
	gradient.add_point(0.55, Color(1, 1, 1, 0.15))
	_soft_texture = GradientTexture2D.new()
	_soft_texture.gradient = gradient
	_soft_texture.fill = GradientTexture2D.FILL_RADIAL
	_soft_texture.fill_from = Vector2(0.5, 0.5)
	_soft_texture.fill_to = Vector2(0.5, 0.0)
	_soft_texture.width = 64
	_soft_texture.height = 64
