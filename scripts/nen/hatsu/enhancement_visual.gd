class_name SurgeVisual
extends Node3D
## How a Surge looks. Built on first use, idle (no processing) when the surge
## is off and the last effect has finished.
##
## - The shroud pulls in to the skin and brightens: AuraVisual's shell
##   materials get less lift and thickness and more energy while it lasts
##   (only uniforms it never writes after building; restored exactly), and
##   the silhouette flame (AuraVisual.flame, AuraFlame.surge) draws in tight,
##   short-tongued, denser and a little warm.
## - A glow shell on the skin itself, lit from within with currents of light
##   rising up the limbs (shaders/hatsu_enhancement_glow.gdshader).
## - Heat shimmer: the air just off the body wavers
##   (shaders/hatsu_enhancement_shimmer.gdshader).
## - Footfalls while sprinting kick up dust.
## - A hard landing cracks the air: a pressure wave, a ring along the ground,
##   dust thrown out, loose objects shoved and the camera jolted.
## - Colour (HatsuTint): the skin glow, the pressure wave's tint and the
##   ground ring are the ability's colour. `tint` left AUTO resolves from
##   the node it is added under (the technique: its host carrier's or its
##   design's colour; a carrier: its aura_tint()) and follows a design edit.
##   The dust stays dust.

const GLOW_SHADER := preload("res://shaders/hatsu_enhancement_glow.gdshader")
const SHIMMER_SHADER := preload("res://shaders/hatsu_enhancement_shimmer.gdshader")
const SHOCKWAVE_SHADER := preload("res://shaders/shockwave.gdshader")
const GROUND_RING_SHADER := preload("res://shaders/ground_ring.gdshader")
## Enhancement's accent: a warm white, like metal near heat.
const TINT := Color(1.0, 0.93, 0.8)
const DUST := Color(0.66, 0.6, 0.54, 0.6)
## Seconds between checks that an AUTO colour still matches its owner.
const TINT_CHECK := 0.5
const DUST_POOL := 4
const SHOCK_TIME := 0.38
const SHOCK_RADIUS := 2.4
## How the shroud's shell uniforms move at full surge: [name, default, factor].
## Lift and thickness shrink (the aura is held in), energy and opacity rise.
const SHELL_TWEAKS := [
	["ten_lift", 0.03, 0.25], ["ren_lift", 0.42, 0.3],
	["ten_thickness", 0.025, 0.55], ["ren_thickness", 0.06, 0.6],
	["energy", 1.8, 1.45], ["layer_opacity", 0.32, 1.3], ["front_opacity", 0.025, 1.0],
]
## Footfalls: a foot is down below this height (m) and re-armed above the other.
const FOOT_DOWN := 0.09
const FOOT_UP := 0.16

var player: Player
## The ability's colour (HatsuTint.AUTO: resolve from the owner, see above).
var tint := HatsuTint.AUTO
## 0..1, set every tick by the technique.
var surge := 0.0
## Set by the technique while sprinting in a surge: feet striking the ground kick dust.
var footfalls_enabled := false
var footfall_strength := 0.0
var _flash := 0.0
var _sent_surge := -1.0
var _glow_materials: Array[ShaderMaterial] = []
var _shimmer_materials: Array[ShaderMaterial] = []
var _shell_materials: Array[ShaderMaterial] = []
var _shells: Array[MeshInstance3D] = []
var _flame: AuraFlame
var _dust: Array[GPUParticles3D] = []
var _dust_next := 0
var _feet := PackedInt32Array()
var _foot_armed := [true, true]
var _skeleton: Skeleton3D
var _shock: MeshInstance3D
var _shock_mat: ShaderMaterial
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _shock_dust: GPUParticles3D
var _shock_time := -1.0
## Size of the current shock (0.45 for a light one .. 1.2 for a hard landing).
var _shock_scale := 1.0
var _busy := 0.0
## Footfalls detected so far (for tests).
var footfall_count := 0
var _auto_tint := false
var _tint_check := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	_auto_tint = tint.a <= 0.0
	tint = _owner_tint() if _auto_tint else Color(tint, 1.0)
	var model := player.get_node("Visual/LeanPivot/Model")
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	var visual := player.get_node_or_null("AuraVisual") as AuraVisual
	var noise: Texture3D = visual.noise if visual else null
	_flame = visual.flame if visual else null
	_build_shells(model, noise)
	_find_aura_shells(model)
	_build_dust()
	_build_shock()
	for bone_name: String in ["mixamorig_LeftToeBase", "mixamorig_RightToeBase"]:
		_feet.append(_skeleton.find_bone(bone_name))


func _exit_tree() -> void:
	_restore_aura_shells()


## The shells hang beside the body meshes, outside this node: take them along.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for shell in _shells:
			if is_instance_valid(shell):
				shell.queue_free()
		_shells.clear()


## The ability's colour from the node this hangs under.
func _owner_tint() -> Color:
	var owner_node := get_parent()
	var c := HatsuTint.of(owner_node) if owner_node else HatsuTint.of_user(player)
	return Color(c, 1.0)


## Re-colours the glow, wave and ring to `c` (stops following the owner).
func set_tint(c: Color) -> void:
	_auto_tint = false
	_apply_tint(Color(c, 1.0))


func _apply_tint(c: Color) -> void:
	if c.is_equal_approx(tint) and _shock_mat != null:
		return
	tint = c
	for mat in _glow_materials:
		mat.set_shader_parameter("tint", c)
	if _shock_mat:
		_shock_mat.set_shader_parameter("tint", c)
	if _ring_mat:
		_ring_mat.set_shader_parameter("color", HatsuTint.rim(c))


## A short spike of the inner glow (the surge clenching on, a hard landing).
func flash(amount: float) -> void:
	_flash = maxf(_flash, amount)
	_busy = maxf(_busy, 0.6)
	set_process(true)


func _process(delta: float) -> void:
	if _auto_tint:
		_tint_check -= delta
		if _tint_check <= 0.0:
			_tint_check = TINT_CHECK
			_apply_tint(_owner_tint())
	_flash = maxf(0.0, _flash - delta * 3.0)
	_busy = maxf(0.0, _busy - delta)
	var shown := surge
	var visible_now := shown > 0.002 or _flash > 0.002
	for shell in _shells:
		shell.visible = visible_now
	if absf(shown - _sent_surge) > 0.004 or _flash > 0.0:
		_sent_surge = shown
		for mat in _glow_materials:
			mat.set_shader_parameter("surge", shown)
			mat.set_shader_parameter("flash", _flash)
		for mat in _shimmer_materials:
			mat.set_shader_parameter("surge", clampf(shown + _flash * 0.5, 0.0, 1.0))
		_tweak_aura_shells(shown)
	_update_feet()
	_update_shock(delta)
	if shown <= 0.0 and _flash <= 0.0 and _busy <= 0.0 and _shock_time < 0.0:
		_restore_aura_shells()
		set_process(false)


## Keep processing while surging (the technique calls this each tick).
func wake() -> void:
	if not is_processing():
		set_process(true)


## A landing at `impact` m/s: the harder, the bigger the shock.
func land_shock(impact: float, strength: float) -> void:
	var s := clampf(strength, 0.0, 1.5)
	var at := player.global_position
	_shock_time = 0.0
	_shock.visible = true
	_ring.visible = true
	_shock.global_position = at + Vector3.UP * 0.4
	_ring.global_position = at + Vector3.UP * 0.03
	_shock_dust.global_position = at + Vector3.UP * 0.05
	_shock_dust.amount_ratio = clampf(0.4 + 0.6 * s, 0.0, 1.0)
	_shock_dust.restart()
	_shock_mat.set_shader_parameter("strength", 0.05 + 0.06 * s)
	_shock_scale = clampf(0.4 + 0.6 * s, 0.4, 1.2)
	_ring.scale = Vector3.ONE * _shock_scale
	_ring_mat.set_shader_parameter("energy", 0.7 + 0.9 * s)
	flash(0.4 + 0.5 * s)
	player.camera_rig.add_trauma(0.1 + 0.3 * s)
	player.camera_rig.kick_fov(2.0 + 3.0 * s)
	set_process(true)


## A sprinting foot touching down: a puff of dust kicked back from it.
func footfall(at: Vector3, back: Vector3, strength: float) -> void:
	var dust := _dust[_dust_next]
	_dust_next = (_dust_next + 1) % _dust.size()
	dust.global_position = at + Vector3.UP * 0.03
	var mat := dust.process_material as ParticleProcessMaterial
	mat.direction = (back * 0.8 + Vector3.UP * 0.5).normalized()
	dust.amount_ratio = clampf(0.5 + 0.5 * strength, 0.0, 1.0)
	dust.restart()
	footfall_count += 1
	_busy = maxf(_busy, 0.8)


func _update_feet() -> void:
	if _feet.size() < 2 or not footfalls_enabled:
		_foot_armed = [true, true]
		return
	var xf := _skeleton.get_global_transform_interpolated()
	var ground := player.global_position.y
	var back := -Vector3(player.velocity.x, 0.0, player.velocity.z).normalized()
	for i in 2:
		if _feet[i] < 0:
			continue
		var pos := xf * _skeleton.get_bone_global_pose(_feet[i]).origin
		var h := pos.y - ground
		if _foot_armed[i] and h < FOOT_DOWN:
			_foot_armed[i] = false
			footfall(Vector3(pos.x, ground, pos.z), back, footfall_strength)
		elif not _foot_armed[i] and h > FOOT_UP:
			_foot_armed[i] = true


func _update_shock(delta: float) -> void:
	if _shock_time < 0.0:
		return
	_shock_time += delta
	var t := _shock_time / SHOCK_TIME
	if t >= 1.8:
		_shock_time = -1.0
		_shock.visible = false
		_ring.visible = false
		return
	var eased := 1.0 - pow(1.0 - minf(t, 1.0), 3.0)
	_shock.visible = t < 1.0
	_shock.scale = Vector3(1.0, 0.45, 1.0) * lerpf(0.4, SHOCK_RADIUS * _shock_scale, eased)
	_shock_mat.set_shader_parameter("progress", minf(t, 1.0))
	var ring_t := clampf(t / 1.8, 0.0, 1.0)
	_ring_mat.set_shader_parameter("progress", 1.0 - pow(1.0 - ring_t, 2.5))


func _tweak_aura_shells(w: float) -> void:
	if is_instance_valid(_flame):
		_flame.surge = w
	for mat in _shell_materials:
		for tweak: Array in SHELL_TWEAKS:
			mat.set_shader_parameter(tweak[0], float(tweak[1]) * lerpf(1.0, float(tweak[2]), w))


func _restore_aura_shells() -> void:
	if _sent_surge == 0.0:
		return
	_sent_surge = 0.0
	_tweak_aura_shells(0.0)


## The shroud's shells, as AuraVisual built them next to the body meshes.
func _find_aura_shells(model: Node) -> void:
	var shell_shader := load("res://shaders/aura_shell.gdshader")
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var mat := mi.material_override as ShaderMaterial
		if mat and mat.shader == shell_shader:
			_shell_materials.append(mat)


func _build_shells(model: Node, noise: Texture3D) -> void:
	for source: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if source.skin == null or source.material_override is ShaderMaterial:
			continue
		var glow := ShaderMaterial.new()
		glow.shader = GLOW_SHADER
		glow.set_shader_parameter("tint", tint)
		glow.set_shader_parameter("noise_tex", noise)
		glow.render_priority = 6
		_glow_materials.append(glow)
		var shimmer := ShaderMaterial.new()
		shimmer.shader = SHIMMER_SHADER
		shimmer.set_shader_parameter("noise_tex", noise)
		shimmer.render_priority = -2
		_shimmer_materials.append(shimmer)
		for mat: ShaderMaterial in [shimmer, glow]:
			var shell := MeshInstance3D.new()
			shell.mesh = source.mesh
			shell.skin = source.skin
			shell.transform = source.transform
			shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shell.material_override = mat
			shell.visible = false
			source.get_parent().add_child(shell)
			shell.skeleton = shell.get_path_to(_skeleton)
			_shells.append(shell)


func _build_dust() -> void:
	for i in DUST_POOL:
		var process := ParticleProcessMaterial.new()
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		process.emission_sphere_radius = 0.08
		process.direction = Vector3.UP
		process.spread = 45.0
		process.initial_velocity_min = 1.0
		process.initial_velocity_max = 2.8
		process.gravity = Vector3(0, -0.6, 0)
		process.damping_min = 3.0
		process.damping_max = 5.0
		process.scale_min = 0.6
		process.scale_max = 1.4
		process.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.3), Vector2(0.3, 1.0), Vector2(1, 1.5)])
		process.color = DUST
		process.color_ramp = AuraVisual.fade_ramp()
		var dust := GPUParticles3D.new()
		dust.amount = 26
		dust.lifetime = 1.1
		dust.one_shot = true
		dust.explosiveness = 0.9
		dust.emitting = false
		dust.local_coords = false
		dust.process_material = process
		dust.draw_pass_1 = AuraVisual.particle_quad(0.5, 1.0, 0.0)
		dust.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 4, 6))
		dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(dust)
		_dust.append(dust)


func _build_shock() -> void:
	_shock_mat = ShaderMaterial.new()
	_shock_mat.shader = SHOCKWAVE_SHADER
	_shock_mat.set_shader_parameter("tint", tint)
	_shock_mat.set_shader_parameter("tint_amount", 0.2)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 40
	sphere.rings = 20
	_shock = MeshInstance3D.new()
	_shock.mesh = sphere
	_shock.material_override = _shock_mat
	_shock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shock.visible = false
	add_child(_shock)

	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = GROUND_RING_SHADER
	_ring_mat.set_shader_parameter("color", HatsuTint.rim(tint))
	_ring_mat.set_shader_parameter("energy", 2.0)
	_ring_mat.set_shader_parameter("width", 0.05)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * SHOCK_RADIUS * 2.2
	_ring = MeshInstance3D.new()
	_ring.mesh = plane
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)

	var ring := ParticleProcessMaterial.new()
	ring.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	ring.emission_ring_axis = Vector3.UP
	ring.emission_ring_radius = 0.35
	ring.emission_ring_inner_radius = 0.2
	ring.emission_ring_height = 0.04
	ring.direction = Vector3.UP
	ring.spread = 12.0
	ring.initial_velocity_min = 0.2
	ring.initial_velocity_max = 0.9
	ring.radial_velocity_min = 3.5
	ring.radial_velocity_max = 6.5
	ring.gravity = Vector3(0, -0.5, 0)
	ring.damping_min = 4.0
	ring.damping_max = 7.0
	ring.scale_min = 0.9
	ring.scale_max = 2.0
	ring.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.4), Vector2(0.25, 1.0), Vector2(1, 1.4)])
	ring.color = DUST
	ring.color_ramp = AuraVisual.fade_ramp()
	_shock_dust = GPUParticles3D.new()
	_shock_dust.amount = 70
	_shock_dust.lifetime = 1.1
	_shock_dust.one_shot = true
	_shock_dust.explosiveness = 0.95
	_shock_dust.emitting = false
	_shock_dust.local_coords = false
	_shock_dust.process_material = ring
	_shock_dust.draw_pass_1 = AuraVisual.particle_quad(0.42, 1.0, 0.0)
	_shock_dust.visibility_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 4, 12))
	_shock_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shock_dust)
