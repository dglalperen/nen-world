class_name ClingTraces
extends Node3D
## What Cling leaves on a surface, drawn in world space:
## - a film of tacky aura under each palm and sole while it is stuck, that
##   frays and evaporates as smoke once the limb lets go,
## - sticky strands drawn out between the surface and a lifting palm or sole:
##   they sag while slack, neck down as they stretch, then snap and recoil,
## - a faint puff of aura where a limb slaps onto the surface.
## Everything is subtle: smoke in the ability's colour (HatsuTint; the plain
## Transmutation shade is a pearl white). `tint` left AUTO resolves from the
## technique it hangs under, re-read as a fresh cling begins.

const FILM_SHADER := preload("res://shaders/hatsu_transmutation_film.gdshader")
const STRAND_SHADER := preload("res://shaders/hatsu_transmutation_strand.gdshader")
## Film radius (m) per limb (hands, then feet).
const FILM_RADIUS := [0.085, 0.085, 0.1, 0.1]
const FILM_FADE_IN := 0.07
## Seconds a film takes to evaporate once its limb has lifted.
const FILM_LINGER := 0.9
const MAX_FILMS := 16
## Strands snap once stretched this far (m) and recoil over this long (s).
const STRAND_SNAP := 0.22
const STRAND_RECOIL := 0.16
const STRAND_SEGMENTS := 9
## Half-width (m) of a strand at its ends.
const STRAND_WIDTH := 0.007
## Lift off the surface so films don't flicker into it.
const SURFACE_OFFSET := 0.006

## Supplies the limbs' current positions while strands are attached.
var gait: ClingGait
var tint := HatsuTint.AUTO
var _auto_tint := true
## 0..1 scale on everything (the technique's power).
var strength := 1.0


class Film:
	var position := Vector3.ZERO
	var normal := Vector3.BACK
	var limb := 0
	var held := true
	var age := 0.0
	var life := 0.0
	var seed := 0.0
	var angle := 0.0


class Strand:
	var anchor := Vector3.ZERO
	var limb := 0
	var end := Vector3.ZERO
	var snapped := false
	var recoil := 0.0
	var seed := 0.0
	var stretch := 0.0


var _films: Array[Film] = []
var _strands: Array[Strand] = []
var _film_mesh := ImmediateMesh.new()
var _strand_mesh := ImmediateMesh.new()
var _film_material: ShaderMaterial
var _strand_material: ShaderMaterial
## Two puff emitters per limb, used in turn so one puff can finish while the next starts.
var _puffs: Array[GPUParticles3D] = []
var _next_puff: Array[int] = [0, 0, 0, 0]
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_rng.randomize()
	_auto_tint = tint.a <= 0.0
	tint = _owner_tint() if _auto_tint else Color(tint, 1.0)
	_film_material = ShaderMaterial.new()
	_film_material.shader = FILM_SHADER
	_film_material.set_shader_parameter("tint", tint)
	_strand_material = ShaderMaterial.new()
	_strand_material.shader = STRAND_SHADER
	_strand_material.set_shader_parameter("tint", tint)
	for mesh: ImmediateMesh in [_film_mesh, _strand_mesh]:
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.top_level = true
		add_child(instance)
	_build_puffs()
	set_process(false)


## The colour of the technique this hangs under.
func _owner_tint() -> Color:
	var owner_node := get_parent()
	return Color(HatsuTint.of(owner_node), 1.0) if owner_node else NenFx.AURA_WHITE


## Re-colours the films, strands and puffs.
func set_tint(c: Color) -> void:
	tint = Color(c, 1.0)
	if _film_material == null:
		return
	_film_material.set_shader_parameter("tint", tint)
	_strand_material.set_shader_parameter("tint", tint)
	for puff in _puffs:
		var m := puff.process_material as ParticleProcessMaterial
		if m:
			m.color = Color(HatsuTint.haze(tint), 0.35)


func on_planted(limb: int, anchor: Vector3, normal: Vector3) -> void:
	if _auto_tint and not is_processing():
		var c := _owner_tint()
		if not c.is_equal_approx(tint):
			set_tint(c)
	var film := Film.new()
	film.position = anchor
	film.normal = normal
	film.limb = limb
	film.seed = _rng.randf()
	film.angle = _rng.randf() * TAU
	_films.append(film)
	if _films.size() > MAX_FILMS:
		_films.pop_front()
	_puff(limb, anchor, normal)
	NenSfx.play(&"cling_plant", anchor, randf_range(-3.0, 0.0))
	set_process(true)


func on_lifted(limb: int, anchor: Vector3, _normal: Vector3) -> void:
	for film in _films:
		if film.limb == limb and film.held:
			film.held = false
			film.life = 0.0
	var strand := Strand.new()
	strand.anchor = anchor
	strand.limb = limb
	strand.end = anchor
	strand.seed = _rng.randf()
	_strands.append(strand)
	NenSfx.play(&"cling_peel", anchor, randf_range(-3.0, 0.0))
	set_process(true)


## The body let go: every film starts to evaporate and every strand snaps.
func release_all() -> void:
	for film in _films:
		film.held = false
	for strand in _strands:
		strand.snapped = true


## Removes everything at once (cancel).
func clear() -> void:
	_films.clear()
	_strands.clear()
	_film_mesh.clear_surfaces()
	_strand_mesh.clear_surfaces()
	for puff in _puffs:
		puff.emitting = false
	set_process(false)


func _process(delta: float) -> void:
	_step_films(delta)
	_step_strands(delta)
	_draw_films()
	_draw_strands()
	if _films.is_empty() and _strands.is_empty():
		set_process(false)


func _step_films(delta: float) -> void:
	for i in range(_films.size() - 1, -1, -1):
		var film := _films[i]
		film.age += delta
		if not film.held:
			film.life += delta
			if film.life >= FILM_LINGER:
				_films.remove_at(i)


func _step_strands(delta: float) -> void:
	for i in range(_strands.size() - 1, -1, -1):
		var strand := _strands[i]
		if strand.snapped:
			strand.recoil += delta / STRAND_RECOIL
			if strand.recoil >= 1.0:
				_strands.remove_at(i)
			continue
		if gait == null:
			strand.snapped = true
			continue
		strand.end = gait.position(strand.limb)
		var length := strand.anchor.distance_to(strand.end)
		strand.stretch = clampf(length / STRAND_SNAP, 0.0, 1.0)
		if length >= STRAND_SNAP or gait.is_planted(strand.limb):
			strand.snapped = true
			if length >= STRAND_SNAP:
				NenSfx.play(&"cling_snap", strand.end)


func _draw_films() -> void:
	_film_mesh.clear_surfaces()
	if _films.is_empty():
		return
	var drew := false
	for film in _films:
		var fade_in := clampf(film.age / FILM_FADE_IN, 0.0, 1.0)
		var age := 0.0 if film.held else film.life / FILM_LINGER
		var alpha := fade_in * (1.0 - age * age) * strength
		if alpha < 0.002:
			continue
		if not drew:
			_film_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _film_material)
			drew = true
		var n := film.normal
		var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		var v := n.cross(u)
		var turn := Basis(n, film.angle)
		var radius: float = FILM_RADIUS[film.limb] * (0.85 + 0.15 * fade_in)
		u = turn * u * radius
		v = turn * v * radius
		var c := film.position + n * SURFACE_OFFSET
		var corners := [c - u - v, c + u - v, c + u + v, c - u + v]
		var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			_film_mesh.surface_set_color(Color(1, 1, 1, alpha))
			_film_mesh.surface_set_uv(uvs[k])
			_film_mesh.surface_set_uv2(Vector2(film.seed, age))
			_film_mesh.surface_add_vertex(corners[k])
	if drew:
		_film_mesh.surface_end()


func _draw_strands() -> void:
	_strand_mesh.clear_surfaces()
	if _strands.is_empty():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var drew := false
	for strand in _strands:
		var a := strand.anchor
		var b := strand.end
		var alpha := strength
		if strand.snapped:
			# The free end whips back to the surface and the strand fades.
			var t := clampf(strand.recoil, 0.0, 1.0)
			b = b.lerp(a, 1.0 - pow(1.0 - t, 3.0))
			alpha *= 1.0 - t
		var length := a.distance_to(b)
		if length < 0.004:
			continue
		if not drew:
			_strand_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _strand_material)
			drew = true
		var slack := 1.0 - strand.stretch
		# Main strand and a thinner twin that parts from it in the middle.
		var side := (b - a).cross(eye - (a + b) * 0.5).normalized()
		_ribbon(a, b, 0.035 * length * slack + 0.006, Vector3.ZERO, STRAND_WIDTH, alpha, strand)
		_ribbon(a, b, 0.06 * length * slack + 0.004, side * 0.012 * slack, STRAND_WIDTH * 0.55, alpha * 0.6, strand)
	if drew:
		_strand_mesh.surface_end()


## One sagging, camera-facing ribbon from `a` to `b`.
func _ribbon(a: Vector3, b: Vector3, sag: float, bulge: Vector3, width: float, alpha: float, strand: Strand) -> void:
	var eye := get_viewport().get_camera_3d().global_position
	var points: Array[Vector3] = []
	for k in STRAND_SEGMENTS + 1:
		var s := float(k) / STRAND_SEGMENTS
		var arc := sin(PI * s)
		points.append(a.lerp(b, s) + Vector3.DOWN * sag * arc + bulge * arc)
	for k in STRAND_SEGMENTS:
		var p0 := points[k]
		var p1 := points[k + 1]
		var tangent := (p1 - p0).normalized()
		var s0 := float(k) / STRAND_SEGMENTS
		var s1 := float(k + 1) / STRAND_SEGMENTS
		var w0 := tangent.cross((eye - p0).normalized()).normalized() * width
		var w1 := tangent.cross((eye - p1).normalized()).normalized() * width
		var quad := [p0 - w0, p0 + w0, p1 + w1, p1 - w1]
		var uvs := [Vector2(0, s0), Vector2(1, s0), Vector2(1, s1), Vector2(0, s1)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			_strand_mesh.surface_set_color(Color(1, 1, 1, alpha))
			_strand_mesh.surface_set_uv(uvs[i])
			_strand_mesh.surface_set_uv2(Vector2(strand.stretch, strand.seed))
			_strand_mesh.surface_add_vertex(quad[i])


func _puff(limb: int, at: Vector3, normal: Vector3) -> void:
	var index := limb * 2 + _next_puff[limb]
	_next_puff[limb] = 1 - _next_puff[limb]
	var puff := _puffs[index]
	puff.global_position = at + normal * 0.03
	(puff.process_material as ParticleProcessMaterial).direction = (normal + Vector3.UP * 0.6).normalized()
	puff.amount_ratio = clampf(strength, 0.3, 1.0)
	puff.restart()


# GPUParticles3D are left unnamed before add_child (see AuraVisual).
func _build_puffs() -> void:
	var draw := AuraVisual.particle_quad(0.09, 1.2)
	for i in 8:
		var material := ParticleProcessMaterial.new()
		material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		material.emission_sphere_radius = 0.04
		material.direction = Vector3.UP
		material.spread = 50.0
		material.initial_velocity_min = 0.15
		material.initial_velocity_max = 0.45
		material.damping_min = 1.0
		material.damping_max = 2.0
		material.gravity = Vector3(0, 0.35, 0)
		material.scale_min = 0.6
		material.scale_max = 1.3
		material.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.4), Vector2(0.3, 1.0), Vector2(1, 1.5)])
		material.color = Color(HatsuTint.haze(tint), 0.35)
		material.color_ramp = AuraVisual.fade_ramp()
		material.turbulence_enabled = true
		material.turbulence_noise_strength = 1.2
		material.turbulence_noise_scale = 2.0
		material.turbulence_influence_min = 0.05
		material.turbulence_influence_max = 0.15
		var puff := GPUParticles3D.new()
		puff.amount = 6
		puff.lifetime = 0.9
		puff.one_shot = true
		puff.explosiveness = 0.85
		puff.randomness = 0.4
		puff.emitting = false
		puff.local_coords = false
		puff.process_material = material
		puff.draw_pass_1 = draw
		puff.visibility_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
		puff.top_level = true
		add_child(puff)
		_puffs.append(puff)
