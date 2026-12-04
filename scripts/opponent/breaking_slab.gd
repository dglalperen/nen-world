class_name BreakingSlab
extends StaticBody3D
## A standing stone for the Ko trial: a tablet of grey stone held upright in a
## wooden frame on a low plinth, chest high, its face toward +Z. Stone is read
## as heavily reinforced aura (DEFENCE in Ten-density units), so an ordinary
## blow barely marks it. A blow above CRACK_DAMAGE cracks it from where it
## landed, the cracks growing with the blow; only a single blow above
## BREAK_DAMAGE breaks it (chipping away never does). Broken, it falls apart
## into slabs of rubble that tumble from the impact, with a burst of stone dust.
##
## A strike target like the dummies: it joins "strike_target" and answers
## take_strike(strike), so the player's own strikes find it.

signal struck(result: DamageModel.Result, broke: bool)

const FOLEY := "res://assets/audio/foley/"
## How hard the stone is, as aura density (an adept's guard is ~3).
const DEFENCE := 3.0
## Damage that cracks it, and the single blow that breaks it (on the
## compressed damage scale, see DamageModel). Stone yields to concentration:
## a Ko breaks it at BREAK_DAMAGE; anything else needs NON_KO_BREAK times
## that (a Ren and Ryu heavy can, a plain heavy only cracks it).
const CRACK_DAMAGE := 5.0
const BREAK_DAMAGE := 8.0
const NON_KO_BREAK := 1.8
## The tablet (m): width, height, thickness, and its bottom edge above the floor.
const SIZE := Vector3(0.62, 1.2, 0.14)
const BOTTOM := 0.46
## Rubble grid the tablet breaks into.
const COLUMNS := 3
const ROWS := 4
## Seconds the rubble lies on the mat before it sinks away.
const RUBBLE_LIFE := 7.0

var broken := false
## Ko charge behind the last blow (0 = an ordinary strike).
var last_ko := 0.0
var _tablet: MeshInstance3D
var _tablet_shape: CollisionShape3D
var _cracks: MeshInstance3D
var _crack_lines: Array = []
var _stone: StandardMaterial3D
var _rubble: Array[RigidBody3D] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("strike_target")
	collision_layer = 1
	collision_mask = 0
	_rng.randomize()
	_build()


## Puts the stone back whole (a retry), clearing cracks and rubble.
func reset() -> void:
	broken = false
	_tablet.visible = true
	_tablet_shape.disabled = false
	_crack_lines.clear()
	_draw_cracks()
	for piece in _rubble:
		if is_instance_valid(piece):
			piece.queue_free()
	_rubble.clear()


## The player's strikes land here (PlayerCombat finds take_strike up the tree).
func take_strike(strike: Strike) -> DamageModel.Result:
	var result := DamageModel.resolve(strike.base_damage, strike.attacker_density, DEFENCE, strike.strength)
	result.region = -1
	last_ko = strike.ko_charge
	var extra := strike.caption
	if extra == "" and strike.ko_charge > 0.0:
		extra = "KO"
	DamageNumber.spawn(get_tree().current_scene, strike.point + global_basis.z * 0.08, result, extra)
	var local := to_local(strike.point)
	var broke := false
	if broken:
		pass
	elif result.damage >= BREAK_DAMAGE * (1.0 if strike.ko_charge > 0.0 else NON_KO_BREAK):
		_shatter(strike, local)
		broke = true
	elif result.damage >= CRACK_DAMAGE:
		_crack(local, result.damage)
	else:
		# A dull knock: the stone doesn't notice.
		_sound(FOLEY + "hands/stone", strike.point, &"SFX", -6.0, 0.9)
	struck.emit(result, broke)
	return result


# --- Cracks ---------------------------------------------------------------------

## Cracks run out from `at` (local), longer and more of them the harder the blow.
func _crack(at: Vector3, damage: float) -> void:
	var power := clampf((damage - CRACK_DAMAGE) / (BREAK_DAMAGE - CRACK_DAMAGE), 0.0, 1.0)
	var origin := _on_face(at)
	var count := 3 + roundi(power * 4.0)
	for i in count:
		var angle := TAU * (float(i) + _rng.randf_range(-0.3, 0.3)) / count
		var length := lerpf(0.08, 0.42, power) * _rng.randf_range(0.6, 1.1)
		var line: Array[Vector2] = [origin]
		var point := origin
		var heading := angle
		var steps := 4 + roundi(power * 3.0)
		for s in steps:
			heading += _rng.randf_range(-0.5, 0.5)
			point += Vector2(cos(heading), sin(heading)) * length / steps
			point.x = clampf(point.x, -SIZE.x * 0.5, SIZE.x * 0.5)
			point.y = clampf(point.y, BOTTOM, BOTTOM + SIZE.y)
			line.append(point)
		_crack_lines.append(line)
	_draw_cracks()
	_sound(FOLEY + "props/stone_light", to_global(at), &"SFX", -2.0, 0.8)
	_dust(to_global(Vector3(origin.x, origin.y, SIZE.z * 0.5)), 0.35 + power * 0.5, Vector3.BACK)


func _on_face(at: Vector3) -> Vector2:
	return Vector2(clampf(at.x, -SIZE.x * 0.45, SIZE.x * 0.45), clampf(at.y, BOTTOM + 0.05, BOTTOM + SIZE.y - 0.05))


## Rebuilds the crack lines as thin dark ribbons just in front of the face.
func _draw_cracks() -> void:
	var mesh := ImmediateMesh.new()
	if not _crack_lines.is_empty():
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var z := SIZE.z * 0.5 + 0.002
		for line: Array in _crack_lines:
			for i in line.size() - 1:
				var a: Vector2 = line[i]
				var b: Vector2 = line[i + 1]
				# Thinner toward the tip.
				var width := lerpf(0.012, 0.003, float(i) / maxf(1.0, line.size() - 1.0))
				var n := (b - a).orthogonal().normalized() * width * 0.5
				var quad := [a + n, a - n, b - n, b + n]
				for k in [0, 1, 2, 0, 2, 3]:
					var v: Vector2 = quad[k]
					mesh.surface_add_vertex(Vector3(v.x, v.y, z))
		mesh.surface_end()
	_cracks.mesh = mesh


# --- Breaking -----------------------------------------------------------------------

func _shatter(strike: Strike, at: Vector3) -> void:
	broken = true
	_tablet.visible = false
	_tablet_shape.set_deferred("disabled", true)
	_crack_lines.clear()
	_draw_cracks()
	var origin := _on_face(at)
	var push := strike.direction
	push.y = maxf(push.y, 0.05)
	var cell := Vector2(SIZE.x / COLUMNS, SIZE.y / ROWS)
	for c in COLUMNS:
		for r in ROWS:
			var center := Vector2(-SIZE.x * 0.5 + cell.x * (c + 0.5), BOTTOM + cell.y * (r + 0.5))
			# Uneven pieces: each cell a little shrunk and jittered.
			var size := Vector3(cell.x * _rng.randf_range(0.7, 0.95), cell.y * _rng.randf_range(0.7, 0.95), SIZE.z * _rng.randf_range(0.75, 1.0))
			var piece := _piece(size)
			# The stone's own children (freed with it), but moving in the world.
			piece.top_level = true
			add_child(piece)
			piece.global_transform = global_transform * Transform3D(
				Basis.from_euler(Vector3(_rng.randf_range(-0.15, 0.15), _rng.randf_range(-0.15, 0.15), _rng.randf_range(-0.3, 0.3))),
				Vector3(center.x + _rng.randf_range(-0.02, 0.02), center.y, 0.0))
			# Pieces near the blow fly; the edges mostly drop.
			var near := 1.0 - clampf(center.distance_to(origin) / 0.6, 0.0, 1.0)
			var away := (piece.global_position - to_global(Vector3(origin.x, origin.y, 0.0)))
			away = away.normalized() if away.length() > 0.01 else Vector3.UP
			var impulse := (push * lerpf(1.5, 9.0, near * near) + away * lerpf(0.8, 3.0, near)) * piece.mass * 0.35
			piece.apply_central_impulse(impulse)
			piece.apply_torque_impulse(Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * piece.mass * 0.06)
			_rubble.append(piece)
	var hit := to_global(Vector3(origin.x, origin.y, SIZE.z * 0.5))
	_dust(hit, 1.4, -push)
	_dust(to_global(Vector3(0, BOTTOM + 0.1, 0)), 0.9, Vector3.UP)
	_sound(FOLEY + "props/stone_heavy", hit, &"SFX", 2.0, 0.85, 0.06, 5.0)
	_later(0.32, func() -> void: _sound(FOLEY + "land/stone", global_position, &"SFX", -2.0, 0.8, 0.08, 4.0))
	_later(0.55, func() -> void: _sound(FOLEY + "props/stone_light", global_position + Vector3.UP * 0.2, &"SFX", -5.0, 0.9))
	_later(RUBBLE_LIFE, _clear_rubble)


func _piece(size: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = 2600.0 * size.x * size.y * size.z
	body.collision_layer = 1
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = size
	mesh.mesh = cube
	mesh.material_override = _stone
	body.add_child(mesh)
	return body


## Sinks the rubble into the mat and frees it.
func _clear_rubble() -> void:
	for piece in _rubble:
		if not is_instance_valid(piece):
			continue
		var body := piece
		body.freeze = true
		body.collision_layer = 0
		var tween := body.create_tween()
		tween.tween_property(body, "global_position", body.global_position + Vector3.DOWN * 0.3, 1.2)
		tween.tween_callback(body.queue_free)
	_rubble.clear()


## A puff of stone dust at `at`, thrown toward `toward`.
func _dust(at: Vector3, amount: float, toward: Vector3) -> void:
	var dust := CPUParticles3D.new()
	dust.one_shot = true
	dust.emitting = false
	dust.amount = roundi(18 + 50 * amount)
	dust.lifetime = 1.6
	dust.explosiveness = 0.92
	dust.direction = toward.normalized() if toward.length() > 0.01 else Vector3.UP
	dust.spread = 70.0
	dust.initial_velocity_min = 0.4 * amount
	dust.initial_velocity_max = 2.2 * amount
	dust.gravity = Vector3(0, -0.6, 0)
	dust.damping_min = 1.5
	dust.damping_max = 3.0
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.35))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1.0, 1.6))
	dust.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.78, 0.76, 0.72, 0.55))
	ramp.set_color(1, Color(0.78, 0.76, 0.72, 0.0))
	dust.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _soft_dot()
	quad.material = material
	dust.mesh = quad
	dust.top_level = true
	add_child(dust)
	dust.global_position = at
	dust.emitting = true
	dust.finished.connect(dust.queue_free)


static var _dot: GradientTexture2D

static func _soft_dot() -> GradientTexture2D:
	if _dot == null:
		_dot = GradientTexture2D.new()
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(0.5, 0.0)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_dot.gradient = g
		_dot.width = 32
		_dot.height = 32
	return _dot


## A positional one-shot through the Sfx autoload (looked up, so the pure
## logic here also loads in the headless unit tests).
func _sound(path: String, at: Vector3, bus: StringName, db: float, pitch: float, jitter := 0.06, unit := 3.0) -> void:
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx:
		sfx.play_at(path, at, bus, db, pitch, jitter, unit)


## Calls `call` after `seconds`, unless the stone is gone by then.
func _later(seconds: float, call: Callable) -> void:
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = seconds
	timer.timeout.connect(call)
	timer.timeout.connect(timer.queue_free)
	add_child(timer)
	timer.start()


# --- Construction -------------------------------------------------------------------

func _build() -> void:
	_stone = StandardMaterial3D.new()
	_stone.albedo_color = Color(0.56, 0.55, 0.52)
	_stone.roughness = 0.93
	var noise := FastNoiseLite.new()
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var grain := NoiseTexture2D.new()
	grain.noise = noise
	grain.seamless = true
	grain.width = 256
	grain.height = 256
	var tint := Gradient.new()
	tint.set_color(0, Color(0.72, 0.71, 0.68))
	tint.set_color(1, Color(1.0, 0.99, 0.96))
	grain.color_ramp = tint
	_stone.albedo_texture = grain
	_stone.uv1_triplanar = true
	_stone.uv1_scale = Vector3(1.6, 1.6, 1.6)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.2, 0.13)
	wood.roughness = 0.8
	var plinth_stone := _stone.duplicate() as StandardMaterial3D
	plinth_stone.albedo_color = Color(0.4, 0.39, 0.37)

	# The tablet.
	_tablet = _box(Vector3(0, BOTTOM + SIZE.y * 0.5, 0), SIZE, _stone)
	_tablet.name = "Tablet"
	_tablet_shape = _shape(Vector3(0, BOTTOM + SIZE.y * 0.5, 0), SIZE)
	# Its plinth and a wooden frame holding it upright.
	var plinth := Vector3(SIZE.x + 0.2, BOTTOM, 0.46)
	_box(Vector3(0, BOTTOM * 0.5, 0), plinth, plinth_stone)
	_shape(Vector3(0, BOTTOM * 0.5, 0), plinth)
	var top := BOTTOM + SIZE.y + 0.12
	for side in [-1.0, 1.0]:
		var x: float = side * (SIZE.x * 0.5 + 0.05)
		_box(Vector3(x, (top + 0.06) * 0.5, 0), Vector3(0.08, top + 0.06, 0.1), wood)
		_shape(Vector3(x, (top + 0.06) * 0.5, 0), Vector3(0.08, top + 0.06, 0.1))
		# Wedges pinning the tablet's edges.
		_box(Vector3(side * (SIZE.x * 0.5 + 0.005), BOTTOM + SIZE.y * 0.7, SIZE.z * 0.5 + 0.015), Vector3(0.03, 0.12, 0.03), wood)
	_box(Vector3(0, top + 0.04, 0), Vector3(SIZE.x + 0.3, 0.08, 0.12), wood)
	# Cracks, drawn on the face.
	_cracks = MeshInstance3D.new()
	_cracks.name = "Cracks"
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.08, 0.075, 0.07)
	ink.roughness = 1.0
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cracks.material_override = ink
	add_child(_cracks)
	_draw_cracks()


func _box(at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = at
	add_child(mesh)
	return mesh


func _shape(at: Vector3, size: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	add_child(shape)
	return shape
