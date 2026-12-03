class_name HitEffect
extends Node3D
## Impact at a strike's contact point: a white flash, a pressure ring opening
## along the blow, and a puff of pale dust and smoke thrown back off the
## surface, rising and thinning. No colour: it reads as force, not element.
## A Ko impact adds a second, slower ring, more smoke and a brief light.

const LIFETIME := 1.4
const FLASH_TIME := 0.11
const RING_TIME := 0.24

static var _soft_texture: GradientTexture2D
static var _smoke_texture: GradientTexture2D
static var _flash_material: StandardMaterial3D
static var _ring_material: StandardMaterial3D
static var _smoke_material: StandardMaterial3D

var size := 1.0
var heavy := false
var _age := 0.0
var _flash: MeshInstance3D
var _rings: Array[MeshInstance3D] = []
var _light: OmniLight3D


## Spawns an impact at `point`; `normal` faces back toward the attacker.
static func spawn(parent: Node, point: Vector3, normal: Vector3, size_: float, heavy_: bool) -> HitEffect:
	var fx := HitEffect.new()
	fx.size = size_
	fx.heavy = heavy_
	parent.add_child(fx)
	fx.global_position = point
	var n := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.BACK
	var side := n.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	side = side.normalized()
	fx.global_basis = Basis(side, n, side.cross(n)).orthonormalized() # local +Y = the normal
	return fx


func _ready() -> void:
	_build_shared()
	_flash = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.5
	_flash.mesh = quad
	_flash.material_override = _flash_material.duplicate()
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flash)

	for i in (2 if heavy else 1):
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.94
		torus.outer_radius = 1.0
		torus.rings = 48
		torus.ring_segments = 6
		ring.mesh = torus
		ring.material_override = _ring_material.duplicate()
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.scale = Vector3.ONE * 0.01
		add_child(ring)
		_rings.append(ring)

	_add_smoke(int((16 if heavy else 9) * clampf(size, 0.7, 1.6)), 0.8 if heavy else 0.55)
	if heavy:
		_add_smoke(12, 1.2, true)
		_light = OmniLight3D.new()
		_light.light_color = Color(0.95, 0.97, 1.0)
		_light.omni_range = 4.0
		_light.light_energy = 5.0
		add_child(_light)


func _process(delta: float) -> void:
	_age += delta
	var f := clampf(_age / FLASH_TIME, 0.0, 1.0)
	_flash.scale = Vector3.ONE * size * lerpf(0.6, 1.5, 1.0 - pow(1.0 - f, 2.0))
	var flash_mat := _flash.material_override as StandardMaterial3D
	flash_mat.albedo_color.a = (1.0 - f) * (1.0 - f)
	_flash.visible = f < 1.0

	for i in _rings.size():
		var ring := _rings[i]
		var duration := RING_TIME * (1.0 + i * 1.2)
		var r := clampf((_age - i * 0.03) / duration, 0.0, 1.0)
		var grow := 1.0 - pow(1.0 - r, 3.0)
		var ring_size := minf(size, 1.2)
		ring.scale = Vector3(1.0, 0.6, 1.0) * maxf(0.01, ring_size * (0.12 + 0.5 * grow) * (1.0 + i * 0.6))
		var ring_mat := ring.material_override as StandardMaterial3D
		ring_mat.albedo_color.a = 0.85 * (1.0 - r) * (1.0 - r)
		ring.visible = r < 1.0 and r > 0.0

	if _light:
		_light.light_energy = 5.0 * maxf(0.0, 1.0 - _age / 0.15)
	if _age > LIFETIME:
		queue_free()


func _add_smoke(amount: int, lifetime: float, slow: bool = false) -> void:
	var spread_size := clampf(size, 0.6, 1.4)
	var particles := GPUParticles3D.new()
	particles.amount = maxi(amount, 4)
	particles.lifetime = lifetime
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.local_coords = false
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP # local +Y = back toward the attacker
	process.spread = 75.0 if not slow else 100.0
	process.initial_velocity_min = (0.5 if slow else 1.2) * spread_size
	process.initial_velocity_max = (1.2 if slow else 2.8) * spread_size
	process.damping_min = 5.0
	process.damping_max = 8.0
	process.gravity = Vector3(0.0, 0.45, 0.0) # warm air: the smoke rises
	process.scale_min = 0.6
	process.scale_max = 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(0.3, 0.8))
	grow.add_point(Vector2(1.0, 1.2))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	process.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.set_color(1, Color(0.85, 0.85, 0.85, 0.0))
	fade.add_point(0.06, Color(1, 1, 1, 0.42))
	fade.add_point(0.4, Color(0.93, 0.93, 0.92, 0.22))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	process.color_ramp = fade_tex
	process.angle_min = 0.0
	process.angle_max = 360.0
	particles.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.2 * spread_size
	quad.material = _smoke_material
	particles.draw_pass_1 = quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	particles.emitting = true


static func _build_shared() -> void:
	if _soft_texture:
		return
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.35, Color(1, 1, 1, 0.55))
	_soft_texture = GradientTexture2D.new()
	_soft_texture.gradient = gradient
	_soft_texture.fill = GradientTexture2D.FILL_RADIAL
	_soft_texture.fill_from = Vector2(0.5, 0.5)
	_soft_texture.fill_to = Vector2(0.5, 0.0)
	_soft_texture.width = 64
	_soft_texture.height = 64

	_flash_material = StandardMaterial3D.new()
	_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_flash_material.albedo_texture = _soft_texture
	_flash_material.albedo_color = Color(1.6, 1.6, 1.6, 1.0)
	_flash_material.no_depth_test = true

	_ring_material = StandardMaterial3D.new()
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_material.albedo_color = Color(1.3, 1.3, 1.35, 0.85)
	_ring_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Smoke: a wide, slow falloff so puffs read as vapour, not discs.
	var smoke := Gradient.new()
	smoke.set_color(0, Color(1, 1, 1, 0.9))
	smoke.set_color(1, Color(1, 1, 1, 0.0))
	smoke.add_point(0.3, Color(1, 1, 1, 0.55))
	smoke.add_point(0.6, Color(1, 1, 1, 0.18))
	_smoke_texture = GradientTexture2D.new()
	_smoke_texture.gradient = smoke
	_smoke_texture.fill = GradientTexture2D.FILL_RADIAL
	_smoke_texture.fill_from = Vector2(0.5, 0.5)
	_smoke_texture.fill_to = Vector2(0.5, 0.0)
	_smoke_texture.width = 64
	_smoke_texture.height = 64

	_smoke_material = StandardMaterial3D.new()
	_smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_smoke_material.vertex_color_use_as_albedo = true
	_smoke_material.albedo_texture = _smoke_texture
	_smoke_material.albedo_color = Color(0.92, 0.92, 0.9, 1.0)
