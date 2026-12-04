class_name WorldLife
extends Node3D
## Small life in the valley, by the clock and the weather:
## - sparrows (StoryBirds flocks) pecking in the grass in a few places by day;
##   they feel aura and burst up into the trees, and roost at night;
## - butterflies drifting over the meadow round the player on fine days,
##   scattering from Ren;
## - fireflies blinking low over the grass on dry nights;
## - fish in the pool, the stream and the pond, darting off from anyone who
##   comes close.

const FLOCKS := [Vector3(-21.5, 0, -17.0), Vector3(31.0, 0, 7.5), Vector3(-9.0, 0, 32.0)]
const BUTTERFLIES := 14
const FIREFLIES := 180
const FISH_COUNT := 8

var flocks: Array[StoryBirds] = []
var butterflies: MultiMeshInstance3D
var fireflies: GPUParticles3D
var fish: Array[Dictionary] = []
var _flies: Array[Dictionary] = []
var _player: Player
var _rng := RandomNumberGenerator.new()
var _day := 1.0
var _firefly_mat: ShaderMaterial


func _ready() -> void:
	_rng.seed = 4242
	_build_butterflies()
	_build_fireflies()
	_build_fish()
	_find_player.call_deferred()


func _find_player() -> void:
	_player = get_tree().get_first_node_in_group(&"player") as Player
	if _player == null:
		return
	for at: Vector3 in FLOCKS:
		var flock := StoryBirds.new()
		flock.name = "Sparrows"
		flock.position = at
		add_child(flock)
		flock.setup(_player)
		flocks.append(flock)


func _process(delta: float) -> void:
	var w := WorldWeather.sky_state()
	var daylight := WorldTime.daylight_now()
	_day = daylight
	var fine := (1.0 - w.y) * (1.0 - 0.6 * w.x)
	# Birds roost at night and in the rain.
	var birds_out := daylight > 0.35 and w.y < 0.4
	for flock in flocks:
		if flock.visible != birds_out:
			flock.visible = birds_out
			flock.set_process(birds_out)
	_step_butterflies(delta, daylight * fine)
	_firefly_mat.set_shader_parameter("brightness", WorldTime.night_now() * (1.0 - w.y) * (1.0 - 0.5 * w.z))
	var cam := get_viewport().get_camera_3d()
	var on := WorldTime.night_now() > 0.3 and w.y < 0.3
	if fireflies.emitting != on:
		fireflies.emitting = on
	if cam:
		fireflies.global_position = Vector3(cam.global_position.x, maxf(WorldLayout.height_at(cam.global_position.x, cam.global_position.z), 0.0) + 0.9, cam.global_position.z)
	_step_fish(delta)


# --- Butterflies ---------------------------------------------------------------------

func _build_butterflies() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [-1.0, 1.0]:
		var quad := [Vector3(0, 0, -0.035), Vector3(s * 0.05, 0, -0.035), Vector3(s * 0.05, 0, 0.035), Vector3(0, 0, 0.035)]
		var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for idx: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uvs[idx])
			st.set_normal(Vector3.UP)
			st.add_vertex(quad[idx])
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/life_butterfly.gdshader")
	mesh.surface_set_material(0, mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = BUTTERFLIES
	var colours := [Color(0.98, 0.92, 0.55), Color(0.96, 0.96, 0.92), Color(0.95, 0.6, 0.2), Color(0.75, 0.82, 0.98)]
	for i in BUTTERFLIES:
		mm.set_instance_color(i, colours[i % colours.size()])
		mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), 0, 0))
		_flies.append({"pos": Vector3(0, -50, 0), "home": Vector3.ZERO, "phase": _rng.randf() * TAU, "speed": _rng.randf_range(0.6, 1.1), "flee": Vector3.ZERO, "timer": 0.0})
	butterflies = MultiMeshInstance3D.new()
	butterflies.name = "Butterflies"
	butterflies.multimesh = mm
	butterflies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Moved every frame in _process: no physics interpolation of the instances.
	butterflies.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	butterflies.custom_aabb = AABB(Vector3(-200, -10, -200), Vector3(400, 60, 400))
	add_child(butterflies)


func _step_butterflies(delta: float, amount: float) -> void:
	var visible_count := int(round(BUTTERFLIES * clampf((amount - 0.35) / 0.5, 0.0, 1.0)))
	butterflies.visible = visible_count > 0
	if not butterflies.visible or _player == null:
		return
	var p := _player.global_position
	var ren: bool = _player.nen and _player.nen.aura.mode == AuraState.Mode.REN
	var mm := butterflies.multimesh
	var t := Time.get_ticks_msec() * 0.001
	for i in BUTTERFLIES:
		var f: Dictionary = _flies[i]
		if i >= visible_count:
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(0, -50, 0)))
			continue
		f.timer -= delta
		var home: Vector3 = f.home
		if f.timer <= 0.0 or Vector2(home.x - p.x, home.z - p.z).length() > 26.0:
			# A new patch of meadow within sight, off the gameplay areas.
			for tries in 8:
				var a := _rng.randf() * TAU
				var r := _rng.randf_range(4.0, 20.0)
				var cand := p + Vector3(cos(a) * r, 0, sin(a) * r)
				if not WorldLayout.blocked(cand.x, cand.z, 1.0):
					home = Vector3(cand.x, maxf(WorldLayout.height_at(cand.x, cand.z), 0.0), cand.z)
					break
			if (f.pos as Vector3).y < -10.0:
				f.pos = home + Vector3(0, 0.8, 0)
			f.home = home
			f.timer = _rng.randf_range(8.0, 20.0)
		var phase: float = f.phase
		var speed: float = f.speed
		var wander := Vector3(sin(t * 0.7 * speed + phase) * 1.6, 0.5 + 0.35 * sin(t * 1.3 + phase * 2.0), cos(t * 0.53 * speed + phase * 1.7) * 1.6)
		var target := home + wander
		var away := Vector3((f.pos as Vector3).x - p.x, 0, (f.pos as Vector3).z - p.z)
		if ren and away.length() < 6.0:
			f.flee = away.normalized() * 4.0 + Vector3.UP * 1.5
		f.flee = (f.flee as Vector3).lerp(Vector3.ZERO, 1.0 - exp(-0.8 * delta))
		var pos: Vector3 = f.pos
		var vel := (target - pos) * 0.9 * speed + (f.flee as Vector3)
		vel += Vector3(sin(t * 7.0 + phase), sin(t * 9.0 + phase * 3.0) * 0.8, cos(t * 6.0 + phase)) * 0.35
		pos += vel * delta
		f.pos = pos
		var heading := atan2(vel.x, vel.z)
		var basis := Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, -0.25)
		mm.set_instance_transform(i, Transform3D(basis.scaled(Vector3.ONE * 1.4), pos))


# --- Fireflies -----------------------------------------------------------------------

func _build_fireflies() -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(22.0, 0.8, 22.0)
	process.direction = Vector3(0, 0.2, 0)
	process.spread = 180.0
	process.initial_velocity_min = 0.05
	process.initial_velocity_max = 0.3
	process.gravity = Vector3.ZERO
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.6
	process.turbulence_noise_scale = 3.0
	process.turbulence_influence_min = 0.05
	process.turbulence_influence_max = 0.15
	_firefly_mat = ShaderMaterial.new()
	_firefly_mat.shader = preload("res://shaders/life_firefly.gdshader")
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	quad.material = _firefly_mat
	fireflies = GPUParticles3D.new()
	add_child(fireflies)
	fireflies.name = "Fireflies"
	fireflies.amount = FIREFLIES
	fireflies.lifetime = 9.0
	fireflies.preprocess = 9.0
	fireflies.local_coords = false
	fireflies.process_material = process
	fireflies.draw_pass_1 = quad
	fireflies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fireflies.custom_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 15, 80))
	fireflies.emitting = false


# --- Fish ------------------------------------------------------------------------------

func _build_fish() -> void:
	var body := SphereMesh.new()
	body.radius = 0.5
	body.height = 1.0
	body.radial_segments = 10
	body.rings = 6
	var back := StandardMaterial3D.new()
	back.albedo_color = Color(0.16, 0.17, 0.13)
	back.roughness = 0.35
	back.metallic_specular = 0.8
	var koi := StandardMaterial3D.new()
	koi.albedo_color = Color(0.85, 0.42, 0.16)
	koi.roughness = 0.35
	var homes := []
	for i in 3:
		homes.append(["pool", Vector2(WorldSites.POOL.x, WorldSites.POOL.y), WorldSites.POOL_RADIUS - 0.7, ValleyWater.POOL_Y])
	for i in 3:
		homes.append(["pond", WorldSites.POND, WorldSites.POND_RADIUS - 0.5, ValleyWater.POND_Y])
	homes.append(["stream", WorldSites.STREAM[3], 0.3, ValleyWater.STREAM_Y])
	homes.append(["stream", WorldSites.STREAM[6], 0.3, ValleyWater.STREAM_Y])
	for i in homes.size():
		var h: Array = homes[i]
		var root := Node3D.new()
		root.name = "Fish%d" % i
		add_child(root)
		var mi := MeshInstance3D.new()
		mi.mesh = body
		mi.material_override = koi if (h[0] == "pond" and i % 2 == 0) else back
		var size := _rng.randf_range(0.16, 0.26)
		mi.scale = Vector3(0.32, 0.28, 1.0) * size
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		var tail := MeshInstance3D.new()
		var tmesh := PrismMesh.new()
		tmesh.size = Vector3(0.5, 0.5, 0.02)
		tail.mesh = tmesh
		tail.material_override = mi.material_override
		tail.rotation = Vector3(PI * 0.5, 0, PI * 0.5)
		tail.scale = Vector3.ONE * size * 0.45
		tail.position = Vector3(0, 0, -size * 0.55)
		root.add_child(tail)
		var centre: Vector2 = h[1]
		var start := centre + Vector2(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.5, 0.5)) * float(h[2])
		root.position = Vector3(start.x, float(h[3]) - 0.07, start.y)
		fish.append({"root": root, "tail": tail, "kind": h[0], "centre": centre, "radius": h[2], "y": float(h[3]) - 0.07,
			"target": start, "speed": 0.0, "timer": _rng.randf_range(0.5, 3.0), "phase": _rng.randf() * TAU, "dart": 0.0})


func _step_fish(delta: float) -> void:
	var p := _player.global_position if _player else Vector3(0, -100, 0)
	var t := Time.get_ticks_msec() * 0.001
	for f in fish:
		var root: Node3D = f.root
		if Vector2(root.position.x - p.x, root.position.z - p.z).length() > 60.0:
			continue
		var pos := Vector2(root.position.x, root.position.z)
		var near := Vector2(p.x, p.z).distance_to(pos) < 1.6
		f.timer -= delta
		if near and f.dart <= 0.0:
			# Dart away from the intruder.
			var away := (pos - Vector2(p.x, p.z)).normalized()
			var to: Vector2 = pos + away * 1.5
			f.target = _clamp_home(f, to)
			f.dart = 0.9
		elif f.timer <= 0.0:
			f.timer = _rng.randf_range(1.5, 5.0)
			var centre: Vector2 = f.centre
			if f.kind == "stream":
				f.target = centre + Vector2(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.6, 0.6))
			else:
				var a := _rng.randf() * TAU
				f.target = centre + Vector2(cos(a), sin(a)) * sqrt(_rng.randf()) * float(f.radius)
		f.dart = maxf(0.0, f.dart - delta)
		var to_target: Vector2 = f.target - pos
		var want := 0.0 if to_target.length() < 0.1 else (2.6 if f.dart > 0.0 else 0.35)
		f.speed = lerpf(f.speed, want, 1.0 - exp(-(6.0 if f.dart > 0.0 else 1.5) * delta))
		if to_target.length() > 0.02:
			var dir := to_target.normalized()
			pos += dir * minf(f.speed * delta, to_target.length())
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), 1.0 - exp(-6.0 * delta))
		elif f.kind == "stream":
			# Holding in the current, nose upstream.
			root.rotation.y = lerp_angle(root.rotation.y, atan2(0.0, -1.0), 1.0 - exp(-1.0 * delta))
		root.position = Vector3(pos.x, f.y + 0.01 * sin(t + f.phase), pos.y)
		var beat: float = 6.0 + f.speed * 12.0
		(f.tail as Node3D).rotation.y = sin(t * beat + f.phase) * 0.5


func _clamp_home(f: Dictionary, to: Vector2) -> Vector2:
	var centre: Vector2 = f.centre
	var r: float = f.radius
	if f.kind == "stream":
		r = 1.0
	var off := to - centre
	if off.length() > r:
		off = off.normalized() * r
	return centre + off
