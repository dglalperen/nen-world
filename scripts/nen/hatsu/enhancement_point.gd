class_name OnePointVisual
extends Node3D
## How One Point looks: all the aura pooled in the right fist.
##
## While it gathers, wisps stream in to the knuckles from all round the hand
## and a dense knot of white smoke builds on the fist, churning faster as it
## fills, with a hot point of light at its heart. A fist that lands the blow
## bursts it: the knot is gone at once in a flash and a spray of smoke.
## Follows the fist's rendered position (no physics interpolation), idle when
## there is nothing to show.
##
## Drawn in the ability's colour (HatsuTint): `tint` left AUTO resolves from
## the node it is added under (a technique: its host carrier's or its
## design's colour; a carrier: its aura_tint()) and follows a design edit.
## The glow's heart still burns near white (energy blooms it); the knot and
## the inflowing wisps carry the colour.

const GLOW_SHADER := preload("res://shaders/glow_point.gdshader")
## Enhancement's warm white (HatsuTint.TYPE_COLORS), when nothing says otherwise.
const TINT := Color(1.0, 0.94, 0.84)
## Seconds between checks that an AUTO colour still matches its owner.
const TINT_CHECK := 0.5
const FIST := 1

var player: Player
## Which fist it pools in (0 = left, 1 = right) and its colour: set before
## add_child (the Strike carrier lights both fists with them).
var fist := FIST
var tint := HatsuTint.AUTO
## Where it sits instead of the fist (a `func() -> Vector3`, world), and its
## size (1 = a fist's knot): the Body carrier gathers a larger one at the chest.
var anchor := Callable()
var size := 1.0
## 0..1 gathered (times the strength it shows at), set by the technique.
var charge := 0.0
var _shown := 0.0
var _flash := 0.0
var _glow: MeshInstance3D
var _glow_mat: ShaderMaterial
var _knot: GPUParticles3D
var _knot_mat: ParticleProcessMaterial
var _inflow: GPUParticles3D
var _inflow_mat: ParticleProcessMaterial
var _light: OmniLight3D
var _auto_tint := false
var _tint_check := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	_auto_tint = tint.a <= 0.0
	tint = _owner_tint() if _auto_tint else Color(tint, 1.0)
	var visual := player.get_node_or_null("AuraVisual") as AuraVisual
	var noise: Texture3D = visual.noise if visual else null
	_glow_mat = ShaderMaterial.new()
	_glow_mat.shader = GLOW_SHADER
	_glow_mat.set_shader_parameter("color", tint)
	_glow_mat.set_shader_parameter("noise_tex", noise)
	_glow_mat.set_shader_parameter("core", 0.14)
	_glow_mat.set_shader_parameter("halo", 0.42)
	_glow_mat.set_shader_parameter("roil", 0.6)
	_glow_mat.set_shader_parameter("roil_speed", 3.0)
	_glow_mat.set_shader_parameter("pull", 0.12)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_glow = MeshInstance3D.new()
	_glow.mesh = quad
	_glow.material_override = _glow_mat
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glow)
	_build_knot()
	_build_inflow()
	_light = OmniLight3D.new()
	_light.light_color = tint
	_light.omni_range = 2.2 * sqrt(size)
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	add_child(_light)
	set_process(false)


## The ability's colour from the node this hangs under (see class comment).
func _owner_tint() -> Color:
	var owner_node := get_parent()
	var c := HatsuTint.of(owner_node) if owner_node else HatsuTint.of_user(player)
	return Color(c, 1.0)


## Re-colours everything to `c` (a host may call it; it stops following
## the owner's colour).
func set_tint(c: Color) -> void:
	_auto_tint = false
	_apply_tint(Color(c, 1.0))


func _apply_tint(c: Color) -> void:
	if c.is_equal_approx(tint) or _glow_mat == null:
		tint = c
		return
	tint = c
	_glow_mat.set_shader_parameter("color", c)
	_knot_mat.color = Color(c, 0.5)
	_inflow_mat.color = Color(HatsuTint.haze(c), 0.55)
	_light.light_color = c


## The glow's material (for a property to dress).
func glow_material() -> ShaderMaterial:
	return _glow_mat


## Keep processing while there is something to show.
func wake() -> void:
	if not is_processing():
		set_process(true)


## A spike of the glow (the fist clenching on).
func flash(amount: float) -> void:
	_flash = maxf(_flash, amount)
	wake()


## The blow landed at `at` and carried the whole charge (`strength` 0..1+).
func discharge(at: Vector3, strength: float) -> void:
	_shown = 0.0
	charge = 0.0
	_flash = 1.0
	HitEffect.spawn(get_tree().current_scene, at, (at - player.global_position).normalized(),
		clampf(0.7 + 0.6 * strength, 0.5, 1.4), true)
	wake()


func _process(delta: float) -> void:
	if _auto_tint:
		_tint_check -= delta
		if _tint_check <= 0.0:
			_tint_check = TINT_CHECK
			_apply_tint(_owner_tint())
	_flash = maxf(0.0, _flash - delta * 4.0)
	_shown = lerpf(_shown, charge, 1.0 - exp(-12.0 * delta))
	var at: Vector3
	if anchor.is_valid():
		at = anchor.call()
	else:
		at = player.combat.fist_position(fist) if player.combat else player.global_position + Vector3.UP * 1.2
	global_position = at
	var s := clampf(_shown, 0.0, 1.35)
	var on := s > 0.01 or _flash > 0.01
	_glow.visible = on
	_knot.emitting = s > 0.05
	_inflow.emitting = s > 0.02 and s < 0.97
	if on:
		var t := Time.get_ticks_msec() * 0.001
		var throb := 1.0 + 0.08 * sin(t * 17.0) * s
		_glow.scale = Vector3.ONE * (0.18 + 0.26 * s + 0.2 * _flash) * throb * size
		_glow_mat.set_shader_parameter("energy", 2.5 + 4.0 * s + 6.0 * _flash)
		_glow_mat.set_shader_parameter("strength", clampf(s + _flash, 0.0, 1.0))
		_knot_mat.orbit_velocity_min = 0.6 + 1.4 * s
		_knot_mat.orbit_velocity_max = 1.0 + 2.0 * s
		_knot.amount_ratio = clampf(0.25 + 0.75 * s, 0.0, 1.0)
	_light.light_energy = 0.4 + 1.8 * s + 3.0 * _flash if on else 0.0
	if not on and not _knot.emitting:
		set_process(false)


## The knot: smoke held in a tight churning ball round the fist (local
## coordinates, so it rides along with the punch).
func _build_knot() -> void:
	_knot_mat = ParticleProcessMaterial.new()
	_knot_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_knot_mat.emission_sphere_radius = 0.07 * size
	_knot_mat.direction = Vector3.UP
	_knot_mat.spread = 180.0
	_knot_mat.initial_velocity_min = 0.02
	_knot_mat.initial_velocity_max = 0.12
	_knot_mat.orbit_velocity_min = 0.8
	_knot_mat.orbit_velocity_max = 1.6
	_knot_mat.radial_velocity_min = -0.05
	_knot_mat.radial_velocity_max = 0.05
	_knot_mat.gravity = Vector3(0, 0.25, 0)
	_knot_mat.scale_min = 0.6
	_knot_mat.scale_max = 1.2
	_knot_mat.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.4), Vector2(0.35, 1.0), Vector2(1, 0.6)])
	_knot_mat.color = Color(tint, 0.5)
	_knot_mat.color_ramp = AuraVisual.fade_ramp()
	_knot_mat.angle_min = 0.0
	_knot_mat.angle_max = 360.0
	_knot = GPUParticles3D.new()
	_knot.amount = 64
	_knot.lifetime = 0.5
	_knot.local_coords = true
	_knot.process_material = _knot_mat
	_knot.draw_pass_1 = AuraVisual.particle_quad(0.13 * size, 1.6)
	_knot.visibility_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	_knot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_knot.emitting = false
	add_child(_knot)


## Wisps drawn in to the knuckles from round the hand while it fills.
func _build_inflow() -> void:
	_inflow_mat = ParticleProcessMaterial.new()
	_inflow_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	_inflow_mat.emission_sphere_radius = 0.38 * size
	_inflow_mat.direction = Vector3.UP
	_inflow_mat.spread = 180.0
	_inflow_mat.initial_velocity_min = 0.0
	_inflow_mat.initial_velocity_max = 0.05
	_inflow_mat.radial_velocity_min = -1.1 * size
	_inflow_mat.radial_velocity_max = -0.7 * size
	_inflow_mat.orbit_velocity_min = 0.2
	_inflow_mat.orbit_velocity_max = 0.5
	_inflow_mat.gravity = Vector3.ZERO
	_inflow_mat.scale_min = 0.4
	_inflow_mat.scale_max = 1.0
	_inflow_mat.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.3), Vector2(0.4, 1.0), Vector2(1, 0.15)])
	_inflow_mat.color = Color(HatsuTint.haze(tint), 0.55)
	_inflow_mat.color_ramp = AuraVisual.fade_ramp()
	_inflow = GPUParticles3D.new()
	_inflow.amount = 40
	_inflow.lifetime = 0.38
	_inflow.local_coords = true
	_inflow.process_material = _inflow_mat
	_inflow.draw_pass_1 = AuraVisual.particle_quad(0.06 * sqrt(size), 1.8)
	_inflow.visibility_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	_inflow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_inflow.emitting = false
	add_child(_inflow)
