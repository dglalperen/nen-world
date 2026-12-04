class_name CandleShrine
extends TrainingSpot
## A small open shrine on the south-west trail: under its roof, a low altar
## with a row of five candles and a black lacquered bowl of water with a
## single leaf floating in it. Kneel before it and reach out with a thread of
## aura: hold interact to feed the thread, let go to ease it. The leaf turns
## while the thread is in the band (the band drifts, so the thread must be
## fed and eased all the time); too much and the leaf spins and the water
## shivers; any surge of aura, or Ren, stirs the flames and can put them out.
##
## Fine control: trains CONTROL, and the technique it is practised with:
## with Gyo on, the thread is seen clearly (the band is wider) and Gyo
## trains; with In, the aura is hidden from the flames and In trains;
## otherwise Ten.

const CANDLES := 5
## Thread rates (per second) feeding and easing.
const FEED := 0.32
const EASE := 0.28
const HALF_BAND := 0.085

var thread := 0.0
var band := 0.5
var half_band := HALF_BAND
## 0..1 how hard the aura presses on the flames now.
var pressure := 0.0
var leaf_turn := 0.0
var flames_out := 0
var _w := 0.0
var _t := 0.0
var _last_thread := 0.0
var _flames: Array[MeshInstance3D] = []
var _out: Array[float] = []
var _relight: Array[float] = []
var _leaf: Node3D
var _light: OmniLight3D
var _thread_mesh: MeshInstance3D
var _thread_mat: ShaderMaterial
var _immediate: ImmediateMesh
var _bowl_water: ShaderMaterial
var _over := 0.0


func _init() -> void:
	kind = TrainingSpots.KIND_CANDLES
	title = "Candle shrine"
	kanji = "灯"
	verb = "kneel at the shrine"
	interact_ends = false
	reach = 1.6


func _build() -> void:
	position = WorldSites.SHRINE
	instruction = "Hold %s to feed a thread of aura to the leaf; keep it turning in the band. Don't stir the flames. Gyo or In for finesse." % Settings.hint(&"interact")
	var m := ArchMesh.Merger.new()
	var timber := ArchMaterials.get_material("timber_dark")
	var light_wood := ArchMaterials.get_material("timber_light")
	var granite := ArchMaterials.get_material("granite")
	# Stone base, four posts, a back wall of boards and a small hipped roof.
	m.box(Vector3(2.4, 0.22, 1.5), Transform3D(Basis.IDENTITY, Vector3(0, 0.11, 0.25)), granite, 0.03)
	for sx: float in [-1.05, 1.05]:
		for sz: float in [-0.35, 0.85]:
			m.box(Vector3(0.11, 1.75, 0.11), Transform3D(Basis.IDENTITY, Vector3(sx, 0.22 + 0.875, sz)), timber, 0.012)
	m.box(Vector3(2.2, 1.3, 0.05), Transform3D(Basis.IDENTITY, Vector3(0, 0.22 + 0.65 + 0.1, 0.88)), light_wood, 0.005, 0)
	m.box(Vector3(2.4, 0.1, 1.45), Transform3D(Basis.IDENTITY, Vector3(0, 2.0, 0.25)), timber, 0.02)
	var roof := ArchMaterials.get_material("roof_tiles_plain")
	for s: float in [-1.0, 1.0]:
		var tilt := Basis(Vector3.RIGHT, s * 0.42)
		m.box(Vector3(2.9, 0.07, 1.15), Transform3D(tilt, Vector3(0, 2.25, 0.25 + s * 0.46)), roof, 0.01)
	m.box(Vector3(2.95, 0.12, 0.14), Transform3D(Basis.IDENTITY, Vector3(0, 2.47, 0.25)), timber, 0.02)
	# The altar: a low table along the back.
	m.box(Vector3(1.8, 0.06, 0.5), Transform3D(Basis.IDENTITY, Vector3(0, 0.62, 0.48)), light_wood, 0.01)
	for sx: float in [-0.82, 0.82]:
		m.box(Vector3(0.08, 0.38, 0.4), Transform3D(Basis.IDENTITY, Vector3(sx, 0.22 + 0.19, 0.48)), timber, 0.01)
	var shrine := ArchPieces.instance(m.commit())
	add_child(shrine)
	var body := StaticBody3D.new()
	body.set_meta("surface", "stone")
	for part: Array in [[Vector3(2.4, 0.22, 1.5), Vector3(0, 0.11, 0.25)], [Vector3(2.2, 1.3, 0.1), Vector3(0, 0.97, 0.88)]]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part[0]
		shape.shape = box
		shape.position = part[1]
		body.add_child(shape)
	add_child(body)
	# Candles on brass dishes.
	var wax := StandardMaterial3D.new()
	wax.albedo_color = Color(0.93, 0.89, 0.8)
	wax.roughness = 0.55
	wax.subsurf_scatter_enabled = true
	wax.subsurf_scatter_strength = 0.5
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.55, 0.42, 0.2)
	brass.metallic = 0.85
	brass.roughness = 0.35
	var flame_mat := ShaderMaterial.new()
	flame_mat.shader = preload("res://shaders/candle_flame.gdshader")
	var flame_quad := QuadMesh.new()
	flame_quad.size = Vector2(0.035, 1.0)
	flame_quad.material = flame_mat
	for i in CANDLES:
		var x := -0.7 + i * 0.35
		var h := 0.1 + 0.035 * ((i * 7) % 3)
		var base := Vector3(x, 0.65, 0.6)
		var dish := MeshInstance3D.new()
		var dmesh := CylinderMesh.new()
		dmesh.top_radius = 0.05
		dmesh.bottom_radius = 0.04
		dmesh.height = 0.015
		dish.mesh = dmesh
		dish.material_override = brass
		dish.position = base + Vector3.UP * 0.008
		add_child(dish)
		var candle := MeshInstance3D.new()
		var cmesh := CylinderMesh.new()
		cmesh.top_radius = 0.022
		cmesh.bottom_radius = 0.024
		cmesh.height = h
		candle.mesh = cmesh
		candle.material_override = wax
		candle.position = base + Vector3.UP * (0.015 + h * 0.5)
		add_child(candle)
		var flame := MeshInstance3D.new()
		flame.mesh = flame_quad
		flame.position = base + Vector3.UP * (0.015 + h + 0.004)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.set_instance_shader_parameter(&"seed", float(i) * 1.37)
		add_child(flame)
		_flames.append(flame)
		_out.append(0.0)
		_relight.append(0.0)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.7, 0.4)
	_light.omni_range = 4.0
	_light.light_energy = 0.8
	_light.position = Vector3(0, 0.9, 0.45)
	add_child(_light)
	# The bowl: black lacquer, water, a leaf.
	var lacquer := StandardMaterial3D.new()
	lacquer.albedo_color = Color(0.03, 0.025, 0.025)
	lacquer.roughness = 0.15
	var bowl := MeshInstance3D.new()
	var bmesh := CylinderMesh.new()
	bmesh.top_radius = 0.16
	bmesh.bottom_radius = 0.1
	bmesh.height = 0.08
	bowl.mesh = bmesh
	bowl.material_override = lacquer
	bowl.position = Vector3(0, 0.65 + 0.04, 0.32)
	add_child(bowl)
	_bowl_water = ShaderMaterial.new()
	_bowl_water.shader = preload("res://shaders/world_water.gdshader")
	_bowl_water.set_shader_parameter("ripple_normal", ValleyWater._ripple_texture())
	_bowl_water.set_shader_parameter("still", 1.0)
	_bowl_water.set_shader_parameter("clarity", 0.9)
	var water := MeshInstance3D.new()
	var wmesh := CylinderMesh.new()
	wmesh.top_radius = 0.145
	wmesh.bottom_radius = 0.145
	wmesh.height = 0.002
	wmesh.radial_segments = 24
	water.mesh = wmesh
	water.material_override = _bowl_water
	water.position = Vector3(0, 0.65 + 0.07, 0.32)
	add_child(water)
	_leaf = Node3D.new()
	_leaf.position = water.position + Vector3.UP * 0.003
	add_child(_leaf)
	var leaf := MeshInstance3D.new()
	var lmesh := SphereMesh.new()
	lmesh.radius = 0.5
	lmesh.height = 1.0
	lmesh.radial_segments = 12
	lmesh.rings = 4
	leaf.mesh = lmesh
	leaf.scale = Vector3(0.035, 0.003, 0.075)
	leaf.position = Vector3(0.025, 0, 0)
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.32, 0.45, 0.12)
	leaf_mat.roughness = 0.5
	leaf.material_override = leaf_mat
	_leaf.add_child(leaf)
	# The thread of aura (drawn while it is fed).
	_immediate = ImmediateMesh.new()
	_thread_mesh = MeshInstance3D.new()
	_thread_mesh.mesh = _immediate
	_thread_mat = ShaderMaterial.new()
	_thread_mat.shader = preload("res://shaders/aura_thread.gdshader")
	_thread_mesh.material_override = _thread_mat
	_thread_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_thread_mesh.top_level = true
	add_child(_thread_mesh)


## Kneeling before the altar, facing it (south).
func seat() -> Transform3D:
	return Transform3D(Basis.IDENTITY, WorldSites.SHRINE + Vector3(0, 0, -1.05))


func interact_point() -> Vector3:
	return seat().origin


func prompt_point() -> Vector3:
	return WorldSites.SHRINE + Vector3(0, 1.6, -0.4)


func pose_hint() -> StringName:
	return &"seiza"


## The leaf (world), where the thread goes.
func leaf_point() -> Vector3:
	return _leaf.global_position


func _begin_session() -> void:
	thread = 0.0
	_last_thread = 0.0
	_t = 0.0
	_w = 0.0


func _end_session() -> void:
	thread = 0.0


func _session_step(delta: float) -> void:
	_w = move_toward(_w, 1.0, delta / 0.9)
	_t += delta
	var nen := player.nen
	var aura := nen.aura
	var can_feed := _w >= 1.0 and (aura.mode == AuraState.Mode.TEN or aura.mode == AuraState.Mode.REN) and not aura.is_exhausted
	var feeding := can_feed and Input.is_action_pressed(&"interact") and interact_fresh()
	thread = clampf(thread + (FEED if feeding else -EASE) * delta, 0.0, 1.0)
	if not can_feed:
		thread = maxf(0.0, thread - delta)
	aura.spend(minf(aura.reserve, thread * 0.6 * delta))
	# The band drifts slowly; Gyo shows the thread, so it is easier to hold.
	band = 0.47 + 0.14 * sin(_t * 0.23) + 0.05 * sin(_t * 0.61 + 1.0)
	half_band = HALF_BAND * (1.35 if nen.flow.gyo else 1.0)
	var off := absf(thread - band)
	var in_band := off < half_band and thread > 0.05
	focus = lerpf(focus, (1.0 - off / half_band * 0.5) if in_band else 0.0, 1.0 - exp(-delta / 1.6))
	focus = clampf(focus, 0.0, 1.0)
	var surge := absf(thread - _last_thread) / maxf(delta, 1e-4)
	_last_thread = thread
	_over = maxf(0.0, thread - (band + half_band))
	var veil := nen.veil.strength if nen.veil and nen.veil.held else 0.0
	var raw := _over * 2.2 + maxf(0.0, surge - FEED) * 0.8 + maxf(0.0, aura.intensity - 1.05) * 0.9
	pressure = clampf(raw * (1.0 - 0.9 * veil), 0.0, 1.5)
	if aura.mode == AuraState.Mode.ZETSU:
		pressure = 0.0
	if _w < 1.0 or thread < 0.02:
		strain = 0.0
		return
	var steady := 1.0 - clampf(pressure, 0.0, 1.0)
	var s := 0.3 + 0.65 * focus * steady
	var technique := T.TEN
	if nen.flow.gyo:
		technique = T.GYO
	elif veil > 0.2:
		technique = T.IN
	report(technique, Q.CONTROL, s, delta)
	tire(s * 0.6, delta)


func _physics_process(delta: float) -> void:
	super(delta)


func _process(delta: float) -> void:
	super(delta)
	if not in_session:
		pressure = move_toward(pressure, 0.0, delta)
		thread = move_toward(thread, 0.0, delta * EASE)
	# Leaf: turns with the thread, spins when it is overfed.
	leaf_turn += delta * (thread * 2.0 + _over * 9.0)
	_leaf.rotation.y = leaf_turn
	_bowl_water.set_shader_parameter("flow_speed", 0.1 + thread * 0.6 + _over * 4.0)
	# Flames: lean from the press, flicker, go out under too much.
	var lit := 0.0
	flames_out = 0
	for i in _flames.size():
		var f := _flames[i]
		var p := pressure * (0.8 + 0.4 * sin(i * 1.7 + _t * 3.0))
		if p > 0.95 and _out[i] < 1.0:
			_out[i] = minf(1.0, _out[i] + delta * 4.0)
			_relight[i] = 4.0
		elif _relight[i] > 0.0:
			_relight[i] -= delta
		else:
			_out[i] = maxf(0.0, _out[i] - delta * 1.5)
		if _out[i] > 0.5:
			flames_out += 1
		f.set_instance_shader_parameter(&"lean", -p * 0.8)
		f.set_instance_shader_parameter(&"flicker", clampf(p, 0.0, 1.0))
		f.set_instance_shader_parameter(&"out_amount", _out[i])
		lit += 1.0 - _out[i]
	var night := WorldTime.night_now()
	_light.light_energy = (0.35 + 0.65 * night) * lit / CANDLES * (0.95 + 0.05 * sin(_t * 17.0))
	_draw_thread()


func _draw_thread() -> void:
	_immediate.clear_surfaces()
	if thread < 0.02 or not in_session:
		_thread_mesh.visible = false
		return
	_thread_mesh.visible = true
	_thread_mat.set_shader_parameter("strength", clampf(thread * 1.4, 0.0, 1.0))
	_thread_mat.set_shader_parameter("visibility", 0.85 if player.nen.flow.gyo else 0.4)
	var forward := player.visual.global_basis.z
	var from := player.global_position + forward * 0.32 + Vector3.UP * (0.62 - StoryPoses.SEIZA_DROP * 0.0 + 0.0)
	from.y = player.global_position.y + 0.52
	var to := leaf_point() + Vector3.UP * 0.01
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_immediate.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var segments := 20
	var t := Time.get_ticks_msec() * 0.001
	for k in segments + 1:
		var u := float(k) / segments
		var p := from.lerp(to, u) + Vector3.UP * sin(u * PI) * 0.12
		p += Vector3(sin(u * 9.0 + t * 3.0), cos(u * 7.0 + t * 2.3), 0) * 0.012 * sin(u * PI)
		var dir := (to - from).normalized()
		var side := dir.cross((camera.global_position - p).normalized()).normalized()
		var w := 0.025 + 0.02 * sin(u * PI)
		_immediate.surface_set_uv(Vector2(u, 0.0))
		_immediate.surface_add_vertex(p - side * w)
		_immediate.surface_set_uv(Vector2(u, 1.0))
		_immediate.surface_add_vertex(p + side * w)
	_immediate.surface_end()


func _move_player(delta: float) -> void:
	super(delta)
	player.set_body_pose(0.0, Vector3.DOWN * StoryPoses.SEIZA_DROP * smooth(_w))


func _pose_layer(pose: ProceduralPose, _delta: float) -> void:
	var w := smooth(_w)
	StoryPoses.seiza(pose, w, 0.0)
	# Hands raised a little toward the bowl, fingertips reaching.
	var reach_ := clampf(thread * 1.5, 0.0, 1.0) * w
	pose.add_rotation("RightArm", Vector3.RIGHT, -26.0 * reach_)
	pose.add_rotation("RightForeArm", Vector3.RIGHT, -18.0 * reach_)
	pose.add_rotation("LeftArm", Vector3.RIGHT, -20.0 * reach_)
	pose.add_rotation("LeftForeArm", Vector3.RIGHT, -14.0 * reach_)


func visitor_pose(pose: ProceduralPose, w: float, t: float) -> void:
	StoryPoses.seiza(pose, w, sin(t * TAU / 7.0))
	var reach_ := (0.5 + 0.2 * sin(t * 0.7)) * w
	pose.add_rotation("RightArm", Vector3.RIGHT, -26.0 * reach_)
	pose.add_rotation("RightForeArm", Vector3.RIGHT, -18.0 * reach_)
	pose.add_rotation("LeftArm", Vector3.RIGHT, -20.0 * reach_)
	pose.add_rotation("LeftForeArm", Vector3.RIGHT, -14.0 * reach_)


func draw_gauge(canvas: Control, rect: Rect2, font: Font) -> void:
	# The thread against the drifting band.
	var bar := Rect2(rect.position + Vector2(0, 18), Vector2(rect.size.x, 14))
	canvas.draw_rect(bar, UiStyle.COLOR_TRACK)
	var b0 := bar.position.x + (band - half_band) * bar.size.x
	canvas.draw_rect(Rect2(Vector2(b0, bar.position.y), Vector2(half_band * 2.0 * bar.size.x, bar.size.y)), Color(UiStyle.COLOR_GOOD, 0.3))
	var tx := bar.position.x + thread * bar.size.x
	canvas.draw_line(Vector2(tx, bar.position.y - 5), Vector2(tx, bar.end.y + 5), UiStyle.COLOR_AURA, 3.0)
	canvas.draw_string(font, Vector2(rect.position.x, rect.position.y + 10), "thread", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, UiStyle.COLOR_AURA)
	# The five flames.
	for i in CANDLES:
		var c := Vector2(rect.position.x + 14 + i * 22, rect.end.y - 8)
		var on := 1.0 - _out[i]
		canvas.draw_circle(c, 5.0, Color(1.0, 0.75, 0.4, 0.15 + 0.8 * on))
	var note := "the flames are still"
	if flames_out > 0:
		note = "%d flame%s out: you stirred them" % [flames_out, "" if flames_out == 1 else "s"]
	elif pressure > 0.4:
		note = "the flames lean away from you"
	elif _over > 0.0:
		note = "too much: the leaf spins"
	elif thread < band - half_band:
		note = "the leaf slows: a little more"
	canvas.draw_string(font, Vector2(rect.position.x + 130, rect.end.y - 3), note, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, UiStyle.COLOR_DIM)
