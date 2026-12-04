class_name VowBreakEffect
extends Node3D
## What a broken vow looks like from outside: the aura snapping shut.
##
## The shroud is yanked in all at once: a shell of white smoke round the body
## collapses onto the chest, a hard white flash shrinks to nothing inside it,
## and a ring of displaced air runs out along the ground. The aura itself
## goes dark through the forced Zetsu that HatsuVows sets; this is only the
## moment it slams.

const TINT := Color(0.95, 0.97, 1.0)
const LIFETIME := 2.2
const FLASH_TIME := 0.28
const RING_TIME := 0.5

## 0.6 for a seal .. 1.2 for an ability lost: how violent the snap is.
var severity := 1.0
var _age := 0.0
var _flash: MeshInstance3D
var _flash_mat: StandardMaterial3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _light: OmniLight3D


## Spawns the effect at `body`'s chest (in `body`'s scene, not under it, so
## it stays where the snap happened).
static func spawn(body: Node3D, severity_: float) -> VowBreakEffect:
	var fx := VowBreakEffect.new()
	fx.severity = clampf(severity_, 0.3, 1.5)
	body.get_tree().current_scene.add_child(fx)
	fx.global_position = body.global_position
	fx._build()
	return fx


func _build() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var s := severity
	# The shell collapsing inward onto the chest.
	_add_collapse(int(48 + 40 * s), 0.9 + 0.35 * s, 0.55)
	# A few slower wisps left hanging where the shroud was.
	_add_collapse(int(14 + 10 * s), 1.25 + 0.3 * s, 1.4)
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.albedo_color = Color(TINT, 0.9)
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 24
	sphere.rings = 12
	_flash = MeshInstance3D.new()
	_flash.mesh = sphere
	_flash.material_override = _flash_mat
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.position = Vector3.UP * 1.15
	add_child(_flash)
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
	_ring_mat.albedo_color = Color(TINT, 0.0)
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position = Vector3.UP * 0.04
	_ring.scale = Vector3.ONE * 0.2
	add_child(_ring)
	_light = OmniLight3D.new()
	_light.light_color = TINT
	_light.omni_range = 4.0
	_light.light_energy = 3.5 * s
	_light.position = Vector3.UP * 1.2
	add_child(_light)


func _process(delta: float) -> void:
	_age += delta
	var f := clampf(_age / FLASH_TIME, 0.0, 1.0)
	# Sucked in: the flash starts the size of the shroud and shrinks to a point.
	_flash.scale = Vector3.ONE * lerpf(2.1, 0.05, 1.0 - pow(1.0 - f, 3.0)) * (0.8 + 0.2 * severity)
	_flash_mat.albedo_color.a = 0.55 * (1.0 - f) * severity
	_flash.visible = f < 1.0
	var r := clampf((_age - 0.12) / RING_TIME, 0.0, 1.0)
	_ring.scale = Vector3(0.3 + 2.6 * r * severity, 0.6, 0.3 + 2.6 * r * severity)
	_ring_mat.albedo_color.a = 0.45 * sin(PI * r)
	_ring.visible = r > 0.0 and r < 1.0
	_light.light_energy = 3.5 * severity * maxf(0.0, 1.0 - _age / 0.3)
	if _age > LIFETIME:
		queue_free()


## Smoke born on a shell round the body, pulled hard in to the chest.
func _add_collapse(amount: int, radius: float, lifetime: float) -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	process.emission_sphere_radius = radius
	process.emission_shape_scale = Vector3(0.8, 1.15, 0.8)
	process.radial_velocity_min = -radius / lifetime * 2.2
	process.radial_velocity_max = -radius / lifetime * 1.6
	process.gravity = Vector3.ZERO
	process.damping_min = 1.0
	process.damping_max = 2.5
	process.scale_min = 0.6
	process.scale_max = 1.2
	process.scale_curve = AuraVisual.curve_texture([Vector2(0, 1.0), Vector2(0.6, 0.7), Vector2(1, 0.15)])
	process.color = Color(TINT, 0.42 * clampf(severity, 0.5, 1.2))
	process.color_ramp = AuraVisual.fade_ramp()
	process.angle_min = 0.0
	process.angle_max = 360.0
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.8
	process.turbulence_noise_scale = 2.0
	process.turbulence_influence_min = 0.02
	process.turbulence_influence_max = 0.08
	var particles := GPUParticles3D.new()
	particles.amount = maxi(amount, 4)
	particles.lifetime = lifetime
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.local_coords = true
	particles.process_material = process
	particles.draw_pass_1 = AuraVisual.particle_quad(0.34, 1.3)
	particles.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 5, 6))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.position = Vector3.UP * 1.1
	add_child(particles)
	particles.emitting = true
