class_name ValleyPier
extends IslandBuilder
## The valley end of the crossing: a low timber landing stage east of the
## dojo, where the stepping stones to the boulders pass, running out toward
## the trees into a bank of white mist that lies on the grass like still
## water. The ferry doesn't need the sea: it is part of
## the island's Hatsu, and it crosses on that mist. A boat rides on it at the
## stage's end, a lantern on its stern pole; the ferryman waits beside it.
##
## Ask him (interact) and he takes you across: Island.go_to_island() after
## the screen eases to black. If the island you last stood on has barred you
## (you died there), his prompt is only "ask the ferryman": asked, he tells
## you so and offers a fresh one ("take the new island"); ask again to go.
## Coming back (Island.arriving_from_island), you step off here and he greets
## you by how it went (Island.last_outcome).
##
## Free training only, offline, never while the story runs (the same rule as
## the challenge board): otherwise he has nothing to offer. The mist is a few
## soft sheets of drifting noise, lit by the scene; Low draws two of them
## without the second noise layer.

## Where the stage starts (on the valley floor) and the way it runs. Stage
## and boat stay inside WorldLayout.TREE_FREE_RADIUS (no valley tree or bush
## grows through them); the mist spreads out among the first trees.
const STAGE_START := Vector3(22.8, 0.0, 0.4)
const STAGE_DIR := Vector3(0.966, 0.0, 0.259)
const STAGE_LENGTH := 9.0
const STAGE_WIDTH := 2.4
const DECK_Y := 0.32
const MIST_RADIUS := 9.0
const MIST_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float density = 0.5;
uniform float detail = 1.0;
uniform float phase = 0.0;
uniform vec3 color : source_color = vec3(0.9, 0.92, 0.95);
varying vec3 v_world;
void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv = UV - 0.5;
	float r = length(uv * 2.0);
	float body = 1.0 - smoothstep(0.35, 1.0, r);
	vec2 w = v_world.xz * 0.06;
	float n = texture(noise_tex, w + vec2(TIME * 0.006 + phase, TIME * 0.004)).r;
	float m = texture(noise_tex, w * 2.3 + vec2(-TIME * 0.011, phase + TIME * 0.007)).r;
	float smoke = smoothstep(0.25, 0.85, mix(n, n * 0.6 + m * 0.6, detail));
	float near = smoothstep(0.8, 3.5, length(VERTEX));
	ALBEDO = color;
	ROUGHNESS = 1.0;
	ALPHA = clamp(body * smoke * density * near, 0.0, 1.0);
}
"""

const LINES := {
	&"offer": ["Fudajima? Step in. Keep your hands inside the boat; the mist bites.",
		"Across, then. The island's been waiting.", "Sit low and don't look back at the valley until we're through."],
	&"barred": ["Not that one. It remembers you fell there, and it won't open again. There's a new one out past the mist, if you want it."],
	&"barred_go": ["The new one, then. Nobody's walked it yet."],
	&"closed": ["No crossings while your teacher has you. Come when you're your own."],
	&"won": ["Every slip in the register, and you came back walking. They'll talk about that one.",
		"So you emptied the island. Well done. It'll sleep a while now."],
	&"died": ["You came back with nothing in your hands, and the island has shut its door on you. Breathe. You're here.",
		"It let you go, but it won't let you back. There are other islands."],
	&"yielded": ["Beaten, but breathing. That's the better half of it.",
		"Lost your loose slips, kept your pockets. Rest, then go again."],
	&"left": ["Back already? The island keeps your case for you.", "Home for now. Your pockets will be where you left them."],
}

var boat: Node3D
var ferryman: IslandFerryman
var mist_materials: Array[ShaderMaterial] = []
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _crossing := false
var _barred_offer := false
var _boat_base := Vector3.ZERO
var _arriving := false
var _outcome: int = 0


func _ready() -> void:
	add_to_group(&"valley_pier")
	_rng.randomize()
	_build_stage()
	_build_mist()
	_build_boat()
	ferryman = IslandFerryman.new()
	ferryman.name = "Ferryman"
	add_child(ferryman)
	var at := stage_point(STAGE_LENGTH - 1.2) + _side() * 0.55
	ferryman.global_position = Vector3(at.x, DECK_Y, at.z)
	ferryman.rotation.y = atan2(-STAGE_DIR.x, -STAGE_DIR.z)
	ferryman.interacted.connect(_on_asked)
	var island := _island()
	if island and bool(island.get(&"arriving_from_island")):
		_arriving = true
		_outcome = int(island.get(&"last_outcome"))
		_arrive.call_deferred()


func _island() -> Node:
	return get_node_or_null(^"/root/Island")


## A point `along` metres down the stage's centre line (on the deck).
static func stage_point(along: float) -> Vector3:
	return STAGE_START + STAGE_DIR * along + Vector3.UP * DECK_Y


static func _side() -> Vector3:
	return Vector3(-STAGE_DIR.z, 0.0, STAGE_DIR.x)


## Where a visitor back from the island stands, and the way they face (back
## toward the valley).
static func arrival() -> Transform3D:
	var p := stage_point(STAGE_LENGTH - 2.4) - _side() * 0.3
	return Transform3D(Basis(Vector3.UP, atan2(-STAGE_DIR.x, -STAGE_DIR.z)), p)


# --- Building --------------------------------------------------------------------------------

func _build_stage() -> void:
	var yaw := atan2(STAGE_DIR.x, STAGE_DIR.z)
	var basis := Basis(Vector3.UP, yaw)
	var root := Node3D.new()
	root.name = "LandingStage"
	root.transform = Transform3D(basis, STAGE_START)
	add_child(root)
	# Local frame: +Z down the stage, X across.
	var m := ArchMesh.Merger.new()
	var planks := IslandArch.mat("timber_planks")
	var dark := IslandArch.mat("timber_dark")
	var z := 0.0
	var k := 0
	while z < STAGE_LENGTH:
		m.box(Vector3(STAGE_WIDTH + (0.05 if k % 3 == 0 else 0.0), 0.07, 0.28), IslandArch.at(0, DECK_Y - 0.035, z + 0.15), planks, 0.006, 0)
		z += 0.3
		k += 1
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0.2, 0.26, STAGE_LENGTH), IslandArch.at(s * (STAGE_WIDTH * 0.5 - 0.15), DECK_Y - 0.2, STAGE_LENGTH * 0.5), dark, 0.01, 2)
		var pz := 1.0
		while pz < STAGE_LENGTH:
			m.box(Vector3(0.18, DECK_Y + 0.2, 0.18), IslandArch.at(s * (STAGE_WIDTH * 0.5 + 0.02), (DECK_Y - 0.2) * 0.5, pz), IslandArch.mat("timber"), 0.01, 1)
			pz += 2.6
	# A granite step up onto it.
	m.box(Vector3(STAGE_WIDTH, 0.16, 0.5), IslandArch.at(0, 0.08, -0.3), IslandArch.mat("granite"), 0.02, 0)
	# The post at the landward end: a lantern on a bracket and a board with
	# the crossing's character.
	m.box(Vector3(0.2, 2.6, 0.2), IslandArch.at(STAGE_WIDTH * 0.5 + 0.35, 1.3, -0.1), dark, 0.015, 1)
	m.box(Vector3(0.7, 0.06, 0.06), IslandArch.at(STAGE_WIDTH * 0.5 + 0.05, 2.5, -0.1), dark, 0.0, 0)
	m.box(Vector3(0.5, 0.9, 0.06), IslandArch.at(STAGE_WIDTH * 0.5 + 0.35, 1.55, -0.21), IslandArch.mat("timber_planks"), 0.008, 1)
	var lantern := IslandArch.hanging_lantern(false)
	for i in lantern.get_surface_count():
		m.add(lantern, IslandArch.at(STAGE_WIDTH * 0.5 - 0.15, 2.47, -0.1), lantern.surface_get_material(i), i)
	# Mooring posts at the end.
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0.22, 1.2, 0.22), IslandArch.at(s * (STAGE_WIDTH * 0.5 - 0.15), DECK_Y + 0.3, STAGE_LENGTH - 0.3), dark, 0.02, 1)
	mesh_at(m.commit(), Transform3D.IDENTITY, 160.0, root)
	var label := ArchMaterials.carving("渡", 0.42 / 96.0, Color(0.1, 0.09, 0.08, 0.9))
	label.position = Vector3(STAGE_WIDTH * 0.5 + 0.35, 1.55, -0.25)
	label.rotation.y = PI
	root.add_child(label)
	lantern_point(root.transform * Vector3(STAGE_WIDTH * 0.5 - 0.15, 2.05, -0.1), 0.8, 7.0)
	# Collision: the deck, the step, rails along the sides and the end (the
	# mist is not ground).
	solid_box(root.transform, Vector3(STAGE_WIDTH, DECK_Y, STAGE_LENGTH), Vector3(0, DECK_Y * 0.5, STAGE_LENGTH * 0.5), "wood")
	solid_box(root.transform, Vector3(STAGE_WIDTH, 0.16, 0.5), Vector3(0, 0.08, -0.3), "stone")
	solid_box(root.transform, Vector3(0.3, 2.6, 0.3), Vector3(STAGE_WIDTH * 0.5 + 0.35, 1.3, -0.1), "wood")
	var rails := StaticBody3D.new()
	rails.name = "StageRails"
	rails.transform = root.transform
	add_child(rails)
	for s: float in [-1.0, 1.0]:
		_shape(rails, Vector3(0.3, 2.2, STAGE_LENGTH - 2.0), Vector3(s * (STAGE_WIDTH * 0.5 + 0.15), DECK_Y + 1.1, STAGE_LENGTH * 0.5 + 1.0))
	_shape(rails, Vector3(STAGE_WIDTH + 0.6, 2.2, 0.3), Vector3(0, DECK_Y + 1.1, STAGE_LENGTH + 0.15))


func _shape(body: StaticBody3D, size: Vector3, at: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = at
	body.add_child(col)


func _build_mist() -> void:
	var shader := Shader.new()
	shader.code = MIST_SHADER
	var noise := NoiseTexture2D.new()
	noise.width = 256
	noise.height = 256
	noise.seamless = true
	noise.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.seed = 1201
	fn.frequency = 0.012
	fn.fractal_octaves = 4
	noise.noise = fn
	var centre := STAGE_START + STAGE_DIR * (STAGE_LENGTH + 3.0)
	var low := GraphicsQuality.level(&"effects") == GraphicsQuality.LOW
	var sheets := 2 if low else 4
	for i in sheets:
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("noise_tex", noise)
		m.set_shader_parameter("density", 0.55 - i * 0.08)
		m.set_shader_parameter("detail", 0.0 if low else 1.0)
		m.set_shader_parameter("phase", i * 0.37)
		mist_materials.append(m)
		var quad := PlaneMesh.new()
		var size := (MIST_RADIUS + 3.0 - i * 1.2) * 2.0
		quad.size = Vector2(size, size)
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var spread := float(i) / maxf(sheets - 1, 1)
		mi.position = centre + Vector3(0, 0.08 + spread * 0.55, 0) + STAGE_DIR * (i * 0.6)
		mi.name = "Mist%d" % i
		add_child(mi)


func _build_boat() -> void:
	boat = Node3D.new()
	boat.name = "FerryBoat"
	add_child(boat)
	var mesh: ArrayMesh = IslandArch.boat(5.6, 1.7, true)
	mesh_at(mesh, Transform3D.IDENTITY, 0.0, boat)
	# Alongside the stage's end, bow pointing out into the mist.
	var at := stage_point(STAGE_LENGTH - 2.2) - _side() * (STAGE_WIDTH * 0.5 + 1.15)
	_boat_base = Vector3(at.x, 0.12, at.z)
	boat.global_position = _boat_base
	boat.rotation.y = atan2(-STAGE_DIR.x, -STAGE_DIR.z)
	var lantern: Vector3 = mesh.get_meta(&"lantern")
	lantern_point(boat.global_transform * lantern, 0.8, 7.0)
	solid_box(boat.global_transform, Vector3(1.6, 0.8, 5.4), Vector3(0, 0.25, 0), "wood")
	# Bow and stern lines to the mooring posts.
	var m := ArchMesh.Merger.new()
	for s: float in [-1.0, 1.0]:
		# Bow line to the end post, stern line to the stage's edge.
		var along := STAGE_LENGTH - 0.3 if s < 0.0 else STAGE_LENGTH - 4.6
		var post := STAGE_START + STAGE_DIR * along - _side() * (STAGE_WIDTH * 0.5 - 0.15) + Vector3.UP * (DECK_Y + (0.8 if s < 0.0 else 0.05))
		var cleat := boat.global_transform * Vector3(0.0, 0.62, s * 2.5)
		var pts := PackedVector3Array()
		for i in 11:
			var t := i / 10.0
			pts.append(cleat.lerp(post, t) + Vector3.DOWN * sin(t * PI) * 0.15)
		m.tube(pts, 0.022, Transform3D.IDENTITY, IslandArch.mat("rope"), 6)
	mesh_at(m.commit(), Transform3D.IDENTITY, 80.0, null, false)


# --- The crossing ------------------------------------------------------------------------------

func _say(key: StringName) -> void:
	var options: Array = LINES[key]
	ferryman.say(options[_rng.randi() % options.size()])


## Free training, offline, no story running (pure, for tests).
static func allowed(sandbox: bool, online: bool, story_active: bool) -> bool:
	return sandbox and not online and not story_active


func _is_allowed() -> bool:
	var progress: Node = get_node_or_null(^"/root/Progress")
	var sandbox: bool = progress != null and progress.get(&"data") != null and bool(progress.data.sandbox)
	var net: Node = get_node_or_null(^"/root/Net")
	var online: bool = net != null and bool(net.get(&"online"))
	var scene := get_tree().current_scene
	var story := scene.get_node_or_null(^"Story") if scene else null
	var story_active: bool = story != null and bool(story.get(&"active"))
	return allowed(sandbox, online, story_active)


func _barred_here() -> bool:
	var island := _island()
	if island == null or not island.has_method(&"current_island_id") or not island.has_method(&"is_barred_on"):
		return false
	var id := str(island.call(&"current_island_id"))
	return not id.is_empty() and bool(island.call(&"is_barred_on", id))


func _on_asked() -> void:
	if _crossing:
		return
	if not _is_allowed():
		_say(&"closed")
		return
	if _barred_here() and not _barred_offer:
		_barred_offer = true
		_say(&"barred")
		ferryman.prompt = "take the new island"
		return
	_say(&"barred_go" if _barred_offer else &"offer")
	cross()


## Casts off for the island: the fade, then Island.go_to_island() (which
## makes a fresh island if the player is barred on the current one).
func cross() -> void:
	_crossing = true
	ferryman.available = false
	var scene := get_tree().current_scene
	IslandFade.fade_out(scene if scene else self, func() -> void:
		var island := _island()
		if island:
			island.call(&"go_to_island"))


## Back from the island: stand on the stage, the scene opens out of black,
## and the ferryman greets you by how it went.
func _arrive() -> void:
	var scene := get_tree().current_scene
	IslandFade.fade_in(scene if scene else self)
	# The title (StartScreen) and the story place the player on their first
	# frames; step off the boat after them.
	await get_tree().create_timer(0.3).timeout
	place_player()
	var island := _island()
	if island:
		island.set(&"arriving_from_island", false)
	await get_tree().create_timer(1.2).timeout
	if not is_instance_valid(ferryman):
		return
	match _outcome:
		IslandRules.Outcome.WON:
			_say(&"won")
		IslandRules.Outcome.DIED:
			_say(&"died")
		IslandRules.Outcome.YIELDED:
			_say(&"yielded")
		_:
			_say(&"left")


func place_player() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null:
		return
	var at := arrival()
	var facing := at.basis.get_euler().y
	if player.has_method(&"teleport"):
		player.call(&"teleport", at.origin + Vector3.UP * 0.05, facing)
	else:
		player.global_position = at.origin
	var rig: Variant = player.get(&"camera_rig")
	if rig and (rig as Object).has_method(&"set_view"):
		(rig as Object).call(&"set_view", facing + PI, deg_to_rad(-12.0))


func _process(delta: float) -> void:
	_time += delta
	ferryman.prompt = prompt_for(_is_allowed_cached(), _barred_cached(), _barred_offer)
	boat.position.y = _boat_base.y + 0.04 * sin(_time * 0.8) + 0.015 * sin(_time * 1.9)
	boat.rotation.z = 0.02 * sin(_time * 0.6 + 0.4)
	boat.rotation.x = 0.01 * sin(_time * 0.5)
	# The mist sits brighter at dusk and night, thinner in rain's wind.
	var night := WorldTime.night_now() if WorldTime.current else 0.0
	for i in mist_materials.size():
		mist_materials[i].set_shader_parameter("density", (0.55 - i * 0.08) * lerpf(1.0, 1.2, night))


var _allowed_cache := false
var _allowed_check := 0.0
var _barred_cache := false


## What the ferryman offers (pure, for tests). Barred from the current
## island, he never offers "cross to Fudajima": asking him first brings the
## barred line and the fresh island, which is then what he offers.
static func prompt_for(allowed: bool, barred: bool, offered_fresh: bool) -> String:
	if not allowed:
		return ""
	if offered_fresh:
		return "take the new island"
	return "ask the ferryman" if barred else "cross to Fudajima"


## Refreshed with the allowed check (_is_allowed_cached runs first each frame).
func _barred_cached() -> bool:
	return _barred_cache


func _is_allowed_cached() -> bool:
	_allowed_check -= get_process_delta_time()
	if _allowed_check <= 0.0:
		_allowed_check = 0.5
		_allowed_cache = _is_allowed()
		_barred_cache = _barred_here()
	return _allowed_cache
