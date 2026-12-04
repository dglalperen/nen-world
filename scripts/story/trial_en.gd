class_name StoryTrialEn
extends RefCounted
## En: on the dojo mat the apprentice closes their eyes, and Oboro hides three
## small things around the mat (his footsteps the only clue). Eyes still
## closed, the apprentice spreads En and walks until the sphere touches each
## one, then goes and touches it. Each find is felt as a pulse. All three
## found: En is learned.
##
## Eyes closed is an overlay over the 3D view (EyesClosed below): the world
## sunk to a dark, blurred murmur, and on it only what En feels, drawn where
## it is: the sphere's edge on the floor, the hidden things as white smoke,
## anything else felt (Oboro, the dummies) as faint grey presences.

## Where the apprentice stands to begin, and where Oboro hides things.
const START := Vector3(11.6, 0, 12.2)
const MENTOR_START := Vector3(11.6, 0, 9.4)
const MENTOR_WATCH := Vector3(8.6, 0, 10.4)
const SPOTS: Array[Vector3] = [Vector3(9.3, 0, 13.9), Vector3(16.8, 0, 13.2), Vector3(12.6, 0, 5.8)]
## The mat (x, z) the things are hidden on.
const MAT := Rect2(8.0, 5.0, 10.0, 10.0)
## How close a hand has to come to touch a thing (m, flat).
const REACH := 0.95
## Seconds without a find before Oboro gives a hint.
const HINT_AFTER := 45.0

var d: StoryDirector
var eyes: EyesClosed
var objects: Array[Node3D] = []
var found: Array[bool] = []
## Seconds the search took.
var search_time := 0.0


func run(director: StoryDirector) -> void:
	d = director
	d.set_meta("lesson", self)
	var player := d.player
	var mentor := d.mentor
	var nen := d.nen
	mentor.aura.sight = 1.0
	d.show_aura_hud(true)
	if d.resumed():
		mentor.place(MENTOR_START, 0.0)
	else:
		mentor.gesture("talk")
		await d.say("En. Come to the mat. Bring your eyes. You won't be using them.")
		mentor.gesture("")
		mentor.walk_to(d._route(mentor.global_position, MENTOR_START))
	d.ui.objective = "Stand in the middle of the mat"
	d.ui.marker = START + Vector3.UP * 0.3
	await d.until(func() -> bool: return not mentor.is_walking(), 60.0)
	mentor.face_point(START)
	await d.until(func() -> bool: return StoryDirector._flat_distance(player.global_position, START) < 1.3, 600.0)
	d.ui.objective = ""
	d.ui.marker = null
	d.lock_player()
	d.lesson_input = true
	d.face_player_toward(mentor.global_position)
	d.frame_between(player.global_position, mentor.global_position, 22.0, -4.0, 2.6, 1.55)
	mentor.gesture("talk")
	await d.say("Gyo was aura in the eyes. En is aura instead of eyes.")
	await d.say("Push your Ten out past your skin, all the way round you, like a held breath. Whatever is inside that sphere, you'll feel. Hold {en}.")
	await d.say("It costs. The wider it goes, the faster it drinks. A beginner's En doesn't reach far, so you'll have to walk.")
	await d.say("Now close your eyes. I'm going to hide three things on this mat. No peeking. I'll know.")
	# Eyes closed.
	eyes = EyesClosed.new()
	eyes.name = "EyesClosed"
	eyes.trial = self
	d.get_tree().current_scene.add_child(eyes)
	eyes.closed_target = 1.0
	StorySounds.play(&"breath_out", -12.0)
	await d.wait(1.4)
	mentor.gesture("")
	var here := MENTOR_START
	for i in SPOTS.size():
		var spot := SPOTS[i]
		mentor.walk_to(_mat_route(here, spot + (START - spot).normalized() * 0.7))
		await d.until(func() -> bool: return not mentor.is_walking(), 20.0)
		mentor.face_point(spot)
		await d.wait(0.35)
		objects.append(_hide(i, spot))
		found.append(false)
		StorySounds.play_at(&"advance", spot, -10.0, 0.7)
		await d.wait(0.4)
		here = mentor.global_position
	mentor.walk_to(_mat_route(here, MENTOR_WATCH))
	await d.until(func() -> bool: return not mentor.is_walking(), 20.0)
	mentor.face_point(START)
	mentor.gesture("behind")
	await d.say("Done. Spread En and walk until it touches them. Then go and touch them with your hand. Eyes shut.")
	d.release_camera()
	d.unlock_player()
	d.ui.gauges.mode = StoryGauges.Mode.ROUNDS
	d.ui.gauges.caption = "felt with En"
	d.ui.gauges.rounds_total = SPOTS.size()
	d.ui.gauges.rounds_ok.clear()
	await _search()
	d.ui.gauges.mode = StoryGauges.Mode.NONE
	d.ui.prompt("")
	d.lesson_input = false
	nen.flow.en_held = false
	# Eyes open: there they all are.
	d.lock_player()
	await d.wait(0.8)
	mentor.gesture("talk")
	await d.say("Open your eyes.")
	eyes.closed_target = 0.0
	StorySounds.play(&"breath_in", -12.0)
	await d.wait(1.2)
	Progress.data.unlock(NenProgress.Technique.EN)
	Progress.data.train(NenProgress.Technique.EN, NenProgress.Quality.CONTROL, 0.8, 15.0)
	await d.await_unlock_moment()
	mentor.face_point(player.global_position)
	mentor.nod("agree")
	print("[story] en trial: all found in %.1f s" % search_time)
	if search_time < 70.0:
		await d.say("Quick. You stopped looking and started feeling. That's all En is.")
	else:
		await d.say("Slow. But you found every one of them with your eyes shut, and that's more than most can say.")
	await d.say("Keep it small and keep it steady. A wide En that wobbles is a lantern held up in the dark: everyone sees where you are.")
	eyes.queue_free()
	for node in objects:
		if is_instance_valid(node):
			node.queue_free()
	d.release_camera()
	d.free_player()
	d.remove_meta("lesson")


## The search, eyes closed: En read here (it isn't learned yet), each thing
## touched in turn.
func _search() -> void:
	var tree := d.get_tree()
	var nen := d.nen
	var player := d.player
	var since_find := 0.0
	var bump_cooldown := 0.0
	var off_mat_cooldown := 0.0
	var spent_told := false
	while found.has(false):
		await tree.process_frame
		var delta := d.get_process_delta_time()
		search_time += delta
		since_find += delta
		bump_cooldown = maxf(0.0, bump_cooldown - delta)
		off_mat_cooldown = maxf(0.0, off_mat_cooldown - delta)
		nen.flow.en_held = Input.is_action_pressed(&"en")
		d.ui.prompt("" if nen.flow.en_radius > 0.6 else "hold {en}  spread En")
		var centre := player.global_position + Vector3.UP * 0.95
		for i in objects.size():
			if found[i]:
				continue
			var at := objects[i].global_position
			if StoryDirector._flat_distance(player.global_position, at) > REACH:
				continue
			if nen.flow.en_radius > centre.distance_to(at):
				_find(i)
				since_find = 0.0
			elif bump_cooldown <= 0.0:
				bump_cooldown = 6.0
				d.bark("You stumbled into that one. Feel it first. {en}.", 3.0)
		var p := player.global_position
		if not MAT.grow(1.2).has_point(Vector2(p.x, p.z)) and off_mat_cooldown <= 0.0:
			off_mat_cooldown = 10.0
			d.bark("You're off the mat. Nothing out there but grass.", 3.0)
		# En is expensive: spread it all the way across the mat and it empties you.
		if not spent_told and (nen.aura.is_exhausted or (nen.flow.en_held and nen.aura.reserve_ratio < 0.2)):
			spent_told = true
			d.bark("You're pouring it all out. Let En go while you walk, breathe, spread it when you're close.", 4.5)
		if since_find > HINT_AFTER:
			since_find = HINT_AFTER - 25.0
			d.bark(_hint(), 3.5)


func _find(i: int) -> void:
	found[i] = true
	d.ui.gauges.rounds_ok.append(true)
	eyes.felt(objects[i])
	NenSfx.play(&"en_ping_nen")
	StorySounds.play(&"bell_small", -10.0, 1.0 + 0.12 * found.count(true))
	var left := found.count(false)
	print("[story] en trial: found %d of %d at %.1f s" % [found.count(true), found.size(), search_time])
	if left == 2:
		d.bark("Good. Two more.", 2.2)
	elif left == 1:
		d.bark("One more.", 2.2)


## Which way the nearest thing still hidden lies, from where the camera looks.
func _hint() -> String:
	var player := d.player
	var best := -1
	var best_d := INF
	for i in objects.size():
		var dist := StoryDirector._flat_distance(player.global_position, objects[i].global_position)
		if not found[i] and dist < best_d:
			best_d = dist
			best = i
	if best < 0:
		return ""
	var camera := d.get_viewport().get_camera_3d()
	var to := objects[best].global_position - player.global_position
	to.y = 0.0
	var forward := -camera.global_basis.z if camera else Vector3.FORWARD
	forward.y = 0.0
	var angle := rad_to_deg(forward.normalized().signed_angle_to(to.normalized(), Vector3.UP))
	var side := "ahead of you"
	if absf(angle) > 125.0:
		side = "behind you"
	elif angle > 35.0:
		side = "to your left"
	elif angle < -35.0:
		side = "to your right"
	var far := "close" if best_d < 3.0 else "a fair way off"
	return "Stop staring at the dark. The nearest is %s, %s. Feel for it." % [side, far]


## A route over the mat that keeps a step clear of the dummies.
func _mat_route(from: Vector3, to: Vector3) -> Array:
	var points: Array = []
	var dummies: Array[Vector3] = []
	for spot: Vector3 in [Vector3(10.5, 0, 8.0), Vector3(13.5, 0, 10.5), Vector3(16.0, 0, 7.0)]:
		dummies.append(spot)
	for dummy in dummies:
		var ab := to - from
		var t := clampf((dummy - from).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var closest := from + ab * t
		if StoryDirector._flat_distance(closest, dummy) < 0.9 and t > 0.05 and t < 0.95:
			var away := closest - dummy
			away.y = 0.0
			if away.length() < 0.01:
				away = Vector3(ab.z, 0, -ab.x)
			points.append(dummy + away.normalized() * 1.3)
	points.append(to)
	return points


## Something small set down on the mat: a handbell, a closed fan or a tea
## cup. A kinematic body, so En feels it as a thing (not as the floor), on a
## collision layer of its own so nobody trips on it.
func _hide(index: int, at: Vector3) -> Node3D:
	var body := AnimatableBody3D.new()
	body.name = "HiddenThing%d" % (index + 1)
	body.sync_to_physics = false
	body.collision_layer = 1 << 11
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.16
	shape.shape = sphere
	shape.position.y = 0.1
	body.add_child(shape)
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.55, 0.38, 0.18)
	bronze.metallic = 0.85
	bronze.roughness = 0.35
	var lacquer := StandardMaterial3D.new()
	lacquer.albedo_color = Color(0.32, 0.06, 0.05)
	lacquer.roughness = 0.3
	var glaze := StandardMaterial3D.new()
	glaze.albedo_color = Color(0.78, 0.8, 0.74)
	glaze.roughness = 0.2
	match index:
		0:
			# A handbell with a short wooden grip.
			var bell := CylinderMesh.new()
			bell.top_radius = 0.035
			bell.bottom_radius = 0.085
			bell.height = 0.11
			_part(body, bell, bronze, Vector3(0, 0.055, 0))
			var grip := CylinderMesh.new()
			grip.top_radius = 0.014
			grip.bottom_radius = 0.016
			grip.height = 0.1
			var wood := StandardMaterial3D.new()
			wood.albedo_color = Color(0.28, 0.17, 0.1)
			_part(body, grip, wood, Vector3(0, 0.16, 0))
		1:
			# A closed folding fan, lying on its side.
			var fan := BoxMesh.new()
			fan.size = Vector3(0.05, 0.025, 0.27)
			_part(body, fan, lacquer, Vector3(0, 0.0125, 0))
			var rivet := SphereMesh.new()
			rivet.radius = 0.012
			rivet.height = 0.024
			_part(body, rivet, bronze, Vector3(0, 0.026, -0.12))
		2:
			# A tea cup.
			var cup := CylinderMesh.new()
			cup.top_radius = 0.045
			cup.bottom_radius = 0.032
			cup.height = 0.07
			_part(body, cup, glaze, Vector3(0, 0.035, 0))
	d.get_tree().current_scene.add_child(body)
	body.global_position = at + Vector3.UP * 0.02
	body.rotation.y = index * 1.3 + 0.4
	return body


func _part(body: Node3D, mesh: Mesh, material: Material, offset: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = offset
	body.add_child(instance)


## Eyes closed: the 3D view sunk into a dark, blurred murmur (below the HUD
## and the story's own screen), and on it only what En feels.
class EyesClosed extends CanvasLayer:
	const SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float closed = 0.0;
uniform float time_s = 0.0;
void fragment() {
	vec3 sharp = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	vec3 blurred = textureLod(screen_tex, SCREEN_UV, 5.5).rgb;
	float grey = dot(blurred, vec3(0.3, 0.55, 0.15));
	// Light through closed lids: the faintest warm murmur, breathing slowly.
	float breathe = 0.85 + 0.15 * sin(time_s * 1.1);
	vec3 lids = mix(vec3(grey), vec3(0.42, 0.18, 0.14) * grey * 2.0, 0.35) * 0.3 * breathe;
	vec2 d = SCREEN_UV - 0.5;
	float vignette = 1.0 - 0.8 * smoothstep(0.2, 0.85, length(d * vec2(1.6, 1.0)));
	lids *= vignette;
	COLOR = vec4(mix(sharp, lids, closed), 1.0);
}
"""
	var trial: StoryTrialEn
	var closed_target := 0.0
	var closed := 0.0
	var _rect: ColorRect
	var _material: ShaderMaterial
	var _canvas: Control
	var _glow: GradientTexture2D
	var _time := 0.0
	## Finds being felt: {node, age}.
	var _pulses: Array[Dictionary] = []

	func _ready() -> void:
		layer = -1
		_rect = ColorRect.new()
		_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_material = ShaderMaterial.new()
		var shader := Shader.new()
		shader.code = SHADER
		_material.shader = shader
		_rect.material = _material
		add_child(_rect)
		_canvas = Control.new()
		_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
		_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_canvas.draw.connect(_draw_felt)
		add_child(_canvas)
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_color(1, Color(1, 1, 1, 0))
		gradient.add_point(0.35, Color(1, 1, 1, 0.45))
		_glow = GradientTexture2D.new()
		_glow.gradient = gradient
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 128
		_glow.height = 128

	func felt(node: Node3D) -> void:
		_pulses.append({"node": node, "age": 0.0})

	func _process(delta: float) -> void:
		_time += delta
		closed = move_toward(closed, closed_target, delta / 1.2)
		_material.set_shader_parameter("closed", closed * closed * (3.0 - 2.0 * closed))
		_material.set_shader_parameter("time_s", _time)
		for pulse in _pulses:
			pulse.age += delta
		visible = closed > 0.0 or closed_target > 0.0
		_canvas.queue_redraw()

	func _draw_felt() -> void:
		var camera := get_viewport().get_camera_3d()
		if camera == null or closed <= 0.01:
			return
		var a := closed
		var sense := get_tree().get_first_node_in_group("en_sense") as EnSense
		if sense and sense.radius > 0.2:
			_draw_sphere_edge(camera, sense, a)
			for node in sense.detected:
				if not is_instance_valid(node):
					continue
				var hidden := trial != null and node in trial.objects
				_draw_presence(camera, node, a, hidden)
		# Found things stay as a faint warmth where they were touched.
		if trial:
			for i in trial.objects.size():
				if trial.found[i] and is_instance_valid(trial.objects[i]):
					var at := trial.objects[i].global_position + Vector3.UP * 0.1
					if not camera.is_position_behind(at):
						var p := camera.unproject_position(at)
						_canvas.draw_texture_rect(_glow, Rect2(p - Vector2(26, 26), Vector2(52, 52)), false, Color(1.0, 0.9, 0.8, 0.35 * a))
		for pulse in _pulses:
			var node: Node3D = pulse.node
			if not is_instance_valid(node):
				continue
			var at := node.global_position + Vector3.UP * 0.1
			if camera.is_position_behind(at):
				continue
			var p := camera.unproject_position(at)
			var k: float = pulse.age / 1.4
			if k > 1.0:
				continue
			for ring in 3:
				var rk := clampf(k * 1.3 - ring * 0.15, 0.0, 1.0)
				_canvas.draw_arc(p, 20.0 + rk * 260.0, 0, TAU, 64, Color(0.92, 0.96, 1.0, (1.0 - rk) * 0.55 * a), 3.0 - ring, true)
			_canvas.draw_texture_rect(_glow, Rect2(p - Vector2(90, 90), Vector2(180, 180)), false, Color(1, 1, 1, (1.0 - k) * 0.8 * a))

	## The edge of the sphere where it meets the floor, as a faint ring.
	func _draw_sphere_edge(camera: Camera3D, sense: EnSense, a: float) -> void:
		var centre := sense.center()
		var floor_y := sense.visual.player.global_position.y + 0.03
		var height := centre.y - floor_y
		if sense.radius <= height:
			return
		var r := sqrt(sense.radius * sense.radius - height * height)
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for i in 73:
			var angle := TAU * i / 72.0
			var w := Vector3(centre.x + cos(angle) * r, floor_y, centre.z + sin(angle) * r)
			if camera.is_position_behind(w):
				if points.size() > 1:
					_canvas.draw_polyline_colors(points, colors, 2.0, true)
				points.clear()
				colors.clear()
				continue
			points.append(camera.unproject_position(w))
			var flicker := 0.75 + 0.25 * sin(_time * 3.0 + i * 0.6)
			colors.append(Color(0.86, 0.93, 1.0, 0.32 * a * flicker))
		if points.size() > 1:
			_canvas.draw_polyline_colors(points, colors, 2.0, true)

	## Something felt: a hidden thing as a soft column of white smoke, anything
	## else (a dummy, Oboro) as a faint grey presence.
	func _draw_presence(camera: Camera3D, node: Node3D, a: float, hidden: bool) -> void:
		var at := node.global_position + Vector3.UP * (0.1 if hidden else 1.0)
		if camera.is_position_behind(at):
			return
		var p := camera.unproject_position(at)
		var dist := camera.global_position.distance_to(at)
		var scale := clampf(6.0 / maxf(dist, 0.5), 0.5, 3.0)
		if not hidden:
			_canvas.draw_texture_rect(_glow, Rect2(p - Vector2(40, 70) * scale, Vector2(80, 140) * scale), false, Color(0.7, 0.72, 0.78, 0.13 * a))
			return
		var beat := 0.75 + 0.25 * sin(_time * 4.0 + node.get_instance_id() % 7)
		for wisp in 4:
			var rise := fmod(_time * 0.35 + wisp * 0.25, 1.0)
			var offset := Vector2(sin(_time * 1.3 + wisp * 2.0) * 6.0, -rise * 46.0) * scale
			var size := (22.0 + rise * 26.0) * scale
			_canvas.draw_texture_rect(_glow, Rect2(p + offset - Vector2.ONE * size * 0.5, Vector2.ONE * size), false,
				Color(0.92, 0.96, 1.0, (1.0 - rise) * 0.35 * a * beat))
		_canvas.draw_texture_rect(_glow, Rect2(p - Vector2(24, 24) * scale, Vector2(48, 48) * scale), false, Color(1, 1, 1, 0.75 * a * beat))
