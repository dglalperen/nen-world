class_name NenEffectBurst
extends Node3D
## One-off moments of an ability taking hold, in the white-smoke style:
##   heal       motes of aura drawn in and rising through the body, a soft column
##   knockback  a pressure ring opening along the shove, shreds flung with it
##   pull       a strand from the body to the user snapping taut and reeling in
##   swap       two columns of light where they stood, a thread between them
##   reveal     a shell of aura opening out over the radius, a ring on the ground
##   slash      (edged) a thin bright line across the contact
##   jolt       (electric) jagged arcs crackling round the contact
##   thud       (heavy) a ring of dense smoke slumping out over the ground
## Frees itself when done.

var kind: StringName
var tint := NenFx.AURA_WHITE
var size := 1.0
var direction := Vector3.FORWARD
## Nodes it follows (pull: from `a` to `b`).
var a: Node3D
var b: Node3D
var point_b := Vector3.ZERO
var life := 1.0
var age := 0.0

var _mesh: ImmediateMesh
var _material: ShaderMaterial
var _parts: Array[Node3D] = []
var _particles: Array[GPUParticles3D] = []
var _seed := randf() * 100.0
var _arcs: Array[PackedVector3Array] = []
var _arc_timer := 0.0


## `extra`: "a", "b" (nodes the pull runs between), "point_b" (the swap's other spot).
static func spawn(near: Node, kind_: StringName, at: Vector3, tint_: Color, size_ := 1.0,
		direction_ := Vector3.FORWARD, extra := {}) -> NenEffectBurst:
	var root := NenFx.scene_root(near)
	if root == null or NenFx.see < NenFx.SEE_MIN:
		return null # Hidden by In.
	var fx := NenEffectBurst.new()
	fx.kind = kind_
	fx.tint = tint_
	fx.size = size_
	fx.direction = direction_.normalized() if direction_.length_squared() > 1e-6 else Vector3.FORWARD
	fx.a = extra.get("a") as Node3D
	fx.b = extra.get("b") as Node3D
	fx.point_b = extra.get("point_b", at)
	root.add_child(fx)
	fx.global_position = at
	fx._build()
	return fx


func _build() -> void:
	match kind:
		&"heal": _build_heal()
		&"knockback": _build_knockback()
		&"pull": _build_ribbon(0.45)
		&"swap": _build_swap()
		&"reveal": _build_reveal()
		&"slash": _build_ribbon(0.3)
		&"jolt": _build_ribbon(0.35)
		&"thud": _build_thud()
		_: life = 0.0


func _process(delta: float) -> void:
	age += delta
	if age >= life:
		queue_free()
		return
	var u := age / life
	match kind:
		&"heal": _animate_heal(u)
		&"knockback": _animate_knockback(u)
		&"pull": _animate_pull(u)
		&"swap": _animate_swap(u)
		&"reveal": _animate_reveal(u)
		&"slash": _animate_slash(u)
		&"jolt": _animate_jolt(u, delta)
		&"thud": _animate_thud(u)
	# Particles stop early so the last ones fade before the node goes.
	for p in _particles:
		if p.emitting and age > life - p.lifetime:
			p.emitting = false


# --- heal ----------------------------------------------------------------------

func _build_heal() -> void:
	life = 1.6
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.34 * size
	cylinder.bottom_radius = 0.42 * size
	cylinder.height = 2.0 * size
	_parts.append(NenFx.shell(self, tint, cylinder, {&"alpha": 0.0, &"energy": 1.7, &"rim_power": 1.4, &"face": 0.1, &"scroll": 1.6}))
	_parts[0].position.y = 1.0 * size
	var inward := NenFx.wisps(self, tint, {"ring": true, "radius": 0.75 * size, "height": 1.2 * size,
		"direction": Vector3.UP, "spread": 10.0, "velocity": Vector2(0.4, 0.9), "gravity": Vector3(0, 0.6, 0),
		"amount": 26, "lifetime": 1.0, "alpha": 0.5, "size": Vector2(0.4, 0.8), "energy": 2.0})
	inward.position.y = 0.6 * size
	(inward.process_material as ParticleProcessMaterial).radial_velocity_min = -0.7
	(inward.process_material as ParticleProcessMaterial).radial_velocity_max = -0.4
	_particles.append(inward)
	inward.emitting = true


func _animate_heal(u: float) -> void:
	var shell := _parts[0] as MeshInstance3D
	shell.material_override.set_shader_parameter(&"alpha", sin(PI * minf(u * 1.3, 1.0)) * 0.7)
	shell.scale = Vector3(1.0 - 0.15 * u, 1.0 + 0.1 * u, 1.0 - 0.15 * u)


# --- knockback ------------------------------------------------------------------

func _build_knockback() -> void:
	life = 0.6
	var plane := NenFx.pool(self, tint, 1.6 * size, {&"ring": 1.0, &"progress": 0.0, &"width": 0.12, &"alpha": 1.0, &"energy": 2.2})
	# The plane's normal (+Y) along the shove.
	var up := direction
	var side := up.cross(Vector3.UP)
	if side.length_squared() < 1e-4:
		side = Vector3.RIGHT
	side = side.normalized()
	plane.basis = Basis(side, up, side.cross(up)).orthonormalized()
	_parts.append(plane)
	var shreds := NenFx.wisps(self, tint, {"radius": 0.15, "direction": direction, "spread": 35.0,
		"velocity": Vector2(2.0, 4.5), "gravity": Vector3.ZERO, "damping": Vector2(4.0, 7.0), "amount": 18,
		"lifetime": 0.45, "alpha": 0.55, "size": Vector2(0.5, 1.0), "energy": 2.0})
	shreds.one_shot = true
	shreds.explosiveness = 0.9
	shreds.emitting = true
	_particles.append(shreds)


func _animate_knockback(u: float) -> void:
	var ring := _parts[0] as MeshInstance3D
	ring.material_override.set_shader_parameter(&"progress", ease(u, 0.4) * 0.95)
	ring.material_override.set_shader_parameter(&"alpha", 1.0 - u)
	ring.position = direction * u * 0.6 * size


# --- ribbons (pull, slash, jolt) -----------------------------------------------

func _build_ribbon(seconds: float) -> void:
	life = seconds
	_mesh = ImmediateMesh.new()
	_material = NenFx.material(&"strand", tint, {&"energy": 2.4 if kind != &"pull" else 2.0, &"core_width": 0.25, &"smoke": 0.5})
	NenFx.ribbon_view(self, _mesh)


## Pull: a strand from the body (a) back to the user (b), taut at once, then
## reeling in from the body's end.
func _animate_pull(u: float) -> void:
	_mesh.clear_surfaces()
	var from := NenTarget.center(a) if NenTarget.alive(a) else global_position
	var to := NenTarget.center(b) if NenTarget.alive(b) else point_b
	var reel := smoothstep(0.35, 1.0, u)
	var start := from.lerp(to, reel)
	var points := PackedVector3Array()
	for k in 13:
		var s := k / 12.0
		var p := start.lerp(to, s)
		p += Vector3.UP * sin(PI * s) * sin(u * 40.0) * 0.03 * (1.0 - u)
		points.append(p)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	NenFx.ribbon(_mesh, points, NenFx.eye(self), 0.028, (1.0 - reel * 0.6) * (1.0 - smoothstep(0.85, 1.0, u)), 2.0, _seed)
	_mesh.surface_end()


## Edged: one thin, bright stroke across the contact, drawn fast and gone.
func _animate_slash(u: float) -> void:
	_mesh.clear_surfaces()
	var across := direction.cross(Vector3.UP)
	if across.length_squared() < 1e-4:
		across = Vector3.RIGHT
	across = (across.normalized() + Vector3.UP * 0.55).normalized()
	var half := 0.45 * size
	var draw := minf(u / 0.25, 1.0)
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()
	var origin := global_position
	for k in 9:
		var s := k / 8.0 * draw
		points.append(origin + across * lerpf(-half, half, s) - direction * 0.05)
		widths.append(0.016 * sin(PI * (k / 8.0)) + 0.002)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	NenFx.ribbon(_mesh, points, NenFx.eye(self), 0.01, 1.0 - smoothstep(0.4, 1.0, u), 0.0, _seed, widths)
	_mesh.surface_end()


## Electric: jagged arcs round the contact, re-struck every few hundredths.
func _animate_jolt(u: float, delta: float) -> void:
	_arc_timer -= delta
	if _arc_timer <= 0.0:
		_arc_timer = randf_range(0.03, 0.06)
		_arcs = HatsuPropertyDetail.arcs(global_position, 0.32 * size, 3)
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	var eye := NenFx.eye(self)
	for arc in _arcs:
		NenFx.ribbon(_mesh, arc, eye, 0.009, (1.0 - u) * randf_range(0.6, 1.0), 0.0, _seed)
	_mesh.surface_end()


# --- swap ---------------------------------------------------------------------

func _build_swap() -> void:
	life = 0.75
	for at: Vector3 in [Vector3.ZERO, point_b - global_position]:
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.3
		cylinder.bottom_radius = 0.45
		cylinder.height = 2.2
		var column := NenFx.shell(self, tint, cylinder, {&"alpha": 0.0, &"energy": 2.2, &"rim_power": 1.8, &"face": 0.04, &"scroll": 2.8, &"noise_scale": 3.0})
		column.position = at + Vector3.UP * 1.1
		_parts.append(column)
		var ring := NenFx.pool(self, tint, 2.2, {&"ring": 1.0, &"progress": 0.0, &"width": 0.1, &"energy": 2.0})
		ring.position = at + Vector3.UP * 0.03
		_parts.append(ring)
	_mesh = ImmediateMesh.new()
	_material = NenFx.material(&"strand", tint, {&"energy": 2.6, &"core_width": 0.3})
	NenFx.ribbon_view(self, _mesh)


func _animate_swap(u: float) -> void:
	var flash := (1.0 - smoothstep(0.0, 1.0, u)) * smoothstep(0.0, 0.05, u)
	for i in range(0, _parts.size(), 2):
		var column := _parts[i] as MeshInstance3D
		column.material_override.set_shader_parameter(&"alpha", flash * 0.7)
		column.scale = Vector3(1.0 - 0.5 * u, 1.0 + 0.3 * u, 1.0 - 0.5 * u)
		var ring := _parts[i + 1] as MeshInstance3D
		ring.material_override.set_shader_parameter(&"progress", ease(u, 0.4))
		ring.material_override.set_shader_parameter(&"alpha", 1.0 - u)
	_mesh.clear_surfaces()
	if u < 0.4:
		var from := global_position + Vector3.UP * 1.1
		var to := point_b + Vector3.UP * 1.1
		var points := PackedVector3Array()
		for k in 17:
			var s := k / 16.0
			points.append(from.lerp(to, s) + Vector3.UP * sin(PI * s) * 0.35)
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
		NenFx.ribbon(_mesh, points, NenFx.eye(self), 0.03, 1.0 - u / 0.4, 4.0, _seed)
		_mesh.surface_end()


# --- reveal -------------------------------------------------------------------

func _build_reveal() -> void:
	life = 1.1
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 32
	sphere.rings = 16
	_parts.append(NenFx.shell(self, tint, sphere, {&"alpha": 0.0, &"energy": 1.7, &"rim_power": 3.0, &"face": 0.0, &"scroll": 0.3, &"noise_scale": 0.6}))
	_parts.append(NenFx.pool(self, tint, 2.0, {&"ring": 1.0, &"progress": 0.0, &"width": 0.03, &"energy": 2.0}))
	_parts[1].position.y = 0.03


func _animate_reveal(u: float) -> void:
	var r := ease(u, 0.35) * size
	var shell := _parts[0] as MeshInstance3D
	shell.scale = Vector3.ONE * maxf(r, 0.01)
	shell.material_override.set_shader_parameter(&"alpha", (1.0 - u) * 0.85)
	var ring := _parts[1] as MeshInstance3D
	ring.scale = Vector3.ONE * maxf(size, 0.01)
	ring.material_override.set_shader_parameter(&"progress", ease(u, 0.35))
	ring.material_override.set_shader_parameter(&"alpha", 1.0 - u)


# --- thud ---------------------------------------------------------------------

func _build_thud() -> void:
	life = 1.2
	var ring := NenFx.pool(self, Color(tint.r * 0.85, tint.g * 0.85, tint.b * 0.88), 2.4 * size, {&"ring": 1.0, &"progress": 0.0, &"width": 0.16, &"energy": 1.2})
	ring.position.y = 0.03
	_parts.append(ring)
	var slump := NenFx.wisps(self, Color(tint.r * 0.85, tint.g * 0.85, tint.b * 0.88), {"ring": true, "radius": 0.35 * size,
		"height": 0.05, "direction": Vector3.UP, "spread": 70.0, "velocity": Vector2(0.4, 0.9), "gravity": Vector3(0, -0.6, 0),
		"damping": Vector2(1.5, 2.5), "amount": 16, "lifetime": 0.9, "alpha": 0.4, "size": Vector2(1.0, 1.8), "quad": 0.25})
	slump.position.y = 0.1
	(slump.process_material as ParticleProcessMaterial).radial_velocity_min = 0.6
	(slump.process_material as ParticleProcessMaterial).radial_velocity_max = 1.2
	slump.one_shot = true
	slump.explosiveness = 0.85
	slump.emitting = true
	_particles.append(slump)


func _animate_thud(u: float) -> void:
	var ring := _parts[0] as MeshInstance3D
	ring.material_override.set_shader_parameter(&"progress", ease(u, 0.3) * 0.9)
	ring.material_override.set_shader_parameter(&"alpha", (1.0 - u) * 0.8)


## A brief white wash over the screen (real time), to hide a cut such as a swap.
static func screen_flash(near: Node, strength: float) -> void:
	var root := NenFx.scene_root(near)
	if root == null:
		return
	var layer := CanvasLayer.new()
	layer.layer = 5
	var rect := ColorRect.new()
	rect.color = Color(0.94, 0.97, 1.0, clampf(strength, 0.0, 1.0))
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(rect)
	root.add_child(layer)
	var tween := layer.create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(rect, "color:a", 0.0, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(layer.queue_free)
