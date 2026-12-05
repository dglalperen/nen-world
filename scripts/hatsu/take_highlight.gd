class_name TakeHighlight
extends Node3D
## What Manipulation can take, shown before you reach for it: while the
## local player's composed Hatsu has a move that runs a thread into a loose
## object (Puppet Line, Sentinel: TAKE_CARRIERS), loose bodies within that
## move's reach and near the crosshair get a faint skin of aura, and the one
## a tap would take right now is brighter. A Manipulator senses what their
## aura could hold the way Gyo shows aura: a quiet read, never a target box.
##
## It answers with the take's own rules (scripts/nen/hatsu/manipulation.gd,
## _find_target), read off the move's hosted technique so a design's reach
## tunable counts: a body is takeable if it isn't frozen (held, pinned) and
## sits within the reach of the chest; what the camera's aim ray hits
## directly wins; otherwise the body nearest the aim line within its
## allowance (atan(0.4 m / distance) + aim_tolerance) and in plain sight of
## the chest. Bodies a little wider of the aim (NEAR_DEG more) get the faint
## skin, so you see what you are about to have in hand as you aim.
##
## The skin is the Shu coat's shell shader (shaders/shu_coat.gdshader) in
## the move's HatsuTint (white for a white ability): two shells on Medium and
## up, one on Low, with no wisps; scans run ten times a second (five on Low).
## Nothing exists without such a move: ComposedHatsu calls sync() when its
## design changes, which makes or frees this node. Nothing shows while the
## line is out (a body held, a sentinel on its order), while the nodes are
## shut, or for remote players.
##
## The choice itself is a pure function (choose()), tested in
## tests/test_hatsu_combat.gd.

## Carriers whose move takes a loose object.
const TAKE_CARRIERS: Array[StringName] = [&"puppet_line", &"sentinel"]
## Manipulation's own numbers, for a move whose technique isn't built yet:
## its default reach (m from the chest), aim tolerance (degrees), the chest
## height the reach is measured from, and the body size the allowance assumes.
const DEFAULT_REACH := 10.0
const DEFAULT_TOLERANCE := 3.0
const CHEST_HEIGHT := 1.3
const BODY_HALF := 0.4
## Extra degrees beyond a body's allowance at which it still gets the faint skin.
const NEAR_DEG := 14.0
## Most bodies skinned at once, and mesh instances per body.
const MAX_SHOWN := 5
const MAX_MESHES := 6
## Coat strength of a nearby body and of the one a tap would take.
const NEAR_COAT := 0.38
const PICK_COAT := 1.0
const SHADER := preload("res://shaders/shu_coat.gdshader")

## The composed technique (ComposedHatsu) whose moves this reads.
var hatsu: HatsuTechnique
## Indices of its moves that take a loose object.
var moves: Array[int] = []
var tint := Color(0.92, 0.96, 1.0)
## The body a tap would take now (null: none), for tests and readouts.
var pick: RigidBody3D
## Bodies skinned now: instance id -> {body, shells, materials, a, want}.
var _shown := {}
var _scan := 0.0

static var _fallback_noise: NoiseTexture3D


## The moves of `list` (move dictionaries) that take a loose object.
static func take_moves(list: Array) -> Array[int]:
	var out: Array[int] = []
	for i in list.size():
		var move: Variant = list[i]
		if move is Dictionary and HatsuParts.carrier_of(move) in TAKE_CARRIERS:
			out.append(i)
	return out


## The hook: ComposedHatsu calls this whenever its design changes. Makes the
## highlight (a child of `composed`) for a local player whose design has a
## take move, and frees it otherwise. Returns it (null when there is none).
static func sync(composed: HatsuTechnique) -> TakeHighlight:
	if composed == null:
		return null
	var existing := composed.get_node_or_null(^"TakeHighlight") as TakeHighlight
	var list: Array = composed.call(&"moves") if composed.has_method(&"moves") else []
	var found := take_moves(list)
	var user := composed.player
	if found.is_empty() or user == null or user.remote:
		if existing:
			existing.clear_now()
			existing.queue_free()
		return null
	if existing == null:
		existing = TakeHighlight.new()
		existing.name = "TakeHighlight"
		composed.add_child(existing)
	existing.hatsu = composed
	existing.moves = found
	var move: Dictionary = list[found[0]]
	existing.tint = HatsuTint.of_move(move, composed.design)
	return existing


## Degrees off the aim a body at `distance` (m from the aim's origin) may sit
## and still be taken: its apparent size plus the technique's tolerance.
static func allowance(distance: float, tolerance: float) -> float:
	return rad_to_deg(atan(BODY_HALF / maxf(distance, 0.5))) + tolerance


## The take, as a pure function. `candidates`: one Dictionary per loose body,
## {pos: Vector3, frozen: bool, sight: bool (nothing between the chest and
## it)}. `direct`: the index of the body the aim ray hits first (-1: none).
## Returns {pick: index of the body a tap takes (-1: none), near: indices to
## skin, nearest the aim first, at most MAX_SHOWN, the pick among them}.
static func choose(candidates: Array, origin: Vector3, direction: Vector3, chest: Vector3, reach: float,
		tolerance: float, direct := -1) -> Dictionary:
	var best := -1
	var best_angle := INF
	var near: Array = []
	for i in candidates.size():
		var c: Dictionary = candidates[i]
		var pos: Vector3 = c.get("pos", Vector3.ZERO)
		if bool(c.get("frozen", false)) or pos.distance_to(chest) > reach:
			continue
		var to := pos - origin
		var distance := to.length()
		var angle := rad_to_deg(direction.angle_to(to)) if distance > 1e-4 else 0.0
		var allowed := allowance(distance, tolerance)
		if i == direct:
			near.append([i, -1.0])
			continue
		if not bool(c.get("sight", true)):
			continue
		if angle <= allowed and angle < best_angle:
			best = i
			best_angle = angle
		if angle <= allowed + NEAR_DEG:
			near.append([i, angle])
	# What the aim hits directly wins (if it can be taken at all).
	for entry: Array in near:
		if int(entry[0]) == direct:
			best = direct
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) < float(b[1]))
	var out: Array[int] = []
	for entry: Array in near:
		if out.size() < MAX_SHOWN:
			out.append(int(entry[0]))
	if best >= 0 and not best in out:
		out.append(best)
	return {"pick": best, "near": out}


func _exit_tree() -> void:
	clear_now()


## Drops every skin at once (the design changed, the node goes).
func clear_now() -> void:
	for id: int in _shown.keys():
		_drop(id)
	_shown.clear()
	pick = null


func _process(delta: float) -> void:
	var low := GraphicsQuality.level(&"effects") <= GraphicsQuality.LOW
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.2 if low else 0.1
		_rescan()
	var step := delta / maxf(UiStyle.FADE_TIME * 1.6, 0.01)
	for id: int in _shown.keys():
		var e: Dictionary = _shown[id]
		if not is_instance_valid(e.body):
			_drop(id)
			continue
		e.a = move_toward(float(e.a), float(e.want), step)
		if float(e.a) <= 0.0 and float(e.want) <= 0.0:
			_drop(id)
			continue
		var bright: bool = e.body == pick
		var coat := float(e.a)
		for m: ShaderMaterial in e.materials:
			m.set_shader_parameter(&"coat", coat)
			m.set_shader_parameter(&"density", 1.5 if bright else 0.7)


## True while a take would mean something: the line isn't out, the nodes are
## open, the user is in the world.
func _can_show() -> bool:
	if hatsu == null or not is_instance_valid(hatsu) or hatsu.player == null or not hatsu.player.is_inside_tree():
		return false
	if hatsu.nen and not hatsu.nen.techniques_available:
		return false
	for i in moves:
		var tech := _technique_of(i)
		if tech and tech.is_active():
			return false
	return true


## The hosted technique (Manipulation) running move `index`, if built.
func _technique_of(index: int) -> HatsuTechnique:
	var c: HatsuCarrier = hatsu.call(&"carrier_of_move", index) if hatsu.has_method(&"carrier_of_move") else null
	if c == null:
		return null
	var tech: Variant = c.get(&"technique")
	return tech as HatsuTechnique if tech is HatsuTechnique else null


## [reach, tolerance]: the widest of the take moves (any of them could take it).
func _reach() -> Vector2:
	var reach := 0.0
	var tolerance := DEFAULT_TOLERANCE
	for i in moves:
		var tech := _technique_of(i)
		if tech and tech.has_method(&"_reach_range"):
			reach = maxf(reach, float(tech.call(&"_reach_range")))
			tolerance = float(tech.get(&"aim_tolerance"))
	return Vector2(reach if reach > 0.0 else DEFAULT_REACH, tolerance)


func _rescan() -> void:
	var picked: Array[RigidBody3D] = []
	var near: Array[RigidBody3D] = []
	pick = null
	var camera := get_viewport().get_camera_3d() if _can_show() else null
	if camera:
		var player := hatsu.player
		var r := _reach()
		var centre := get_viewport().get_visible_rect().size * 0.5
		var origin := camera.project_ray_origin(centre)
		var direction := camera.project_ray_normal(centre)
		var chest := player.global_position + Vector3.UP * CHEST_HEIGHT
		var space := player.get_world_3d().direct_space_state
		var bodies: Array[RigidBody3D] = []
		var candidates: Array = []
		var direct := -1
		var hit := _ray(space, player, origin, origin + direction * (origin.distance_to(chest) + r.x))
		if not hit.is_empty() and hit.collider is RigidBody3D:
			bodies.append(hit.collider)
			candidates.append({"pos": (hit.collider as RigidBody3D).global_position, "frozen": (hit.collider as RigidBody3D).freeze, "sight": true})
			direct = 0
		var sphere := SphereShape3D.new()
		sphere.radius = r.x
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = sphere
		query.transform = Transform3D(Basis.IDENTITY, chest)
		query.exclude = [player.get_rid()]
		for result in space.intersect_shape(query, 64):
			var body := result.collider as RigidBody3D
			if body == null or body in bodies or body.freeze:
				continue
			var to := body.global_position - origin
			# Only bodies near the aim are worth a sight ray.
			if rad_to_deg(direction.angle_to(to)) > allowance(to.length(), r.y) + NEAR_DEG:
				continue
			var sight := _ray(space, player, chest, body.global_position)
			bodies.append(body)
			candidates.append({"pos": body.global_position, "frozen": false, "sight": sight.is_empty() or sight.collider == body})
		var chosen := choose(candidates, origin, direction, chest, r.x, r.y, direct)
		if int(chosen.pick) >= 0:
			pick = bodies[int(chosen.pick)]
		for i: int in chosen.near:
			near.append(bodies[i])
	for id: int in _shown:
		_shown[id].want = 0.0
	for body in near:
		var e := _entry(body)
		if not e.is_empty():
			e.want = PICK_COAT if body == pick else NEAR_COAT


## The skin of `body` (made on first use; {} if it has nothing to skin).
func _entry(body: RigidBody3D) -> Dictionary:
	var id := body.get_instance_id()
	if _shown.has(id):
		return _shown[id]
	var low := GraphicsQuality.level(&"effects") <= GraphicsQuality.LOW
	var layers: Array[float] = [0.6]
	if not low:
		layers = [0.3, 0.85]
	var noise := _noise()
	var shells: Array[MeshInstance3D] = []
	var materials: Array[ShaderMaterial] = []
	var meshes := body.find_children("*", "MeshInstance3D", true, false)
	for source: MeshInstance3D in meshes:
		if source.mesh == null or shells.size() >= MAX_MESHES * layers.size() or source.has_meta(&"take_shell"):
			continue
		# A Shu coat's own shells (a held object's) are not the object.
		var own := source.material_override as ShaderMaterial
		if own and own.shader == SHADER:
			continue
		for i in layers.size():
			var material := ShaderMaterial.new()
			material.shader = SHADER
			material.render_priority = i
			material.set_shader_parameter(&"layer", layers[i])
			material.set_shader_parameter(&"coat", 0.0)
			material.set_shader_parameter(&"aura_color", Color(tint.r, tint.g, tint.b))
			material.set_shader_parameter(&"front_opacity", 0.02)
			if noise:
				material.set_shader_parameter(&"noise_tex", noise)
			var shell := MeshInstance3D.new()
			shell.mesh = source.mesh
			shell.material_override = material
			shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shell.set_meta(&"take_shell", true)
			source.add_child(shell)
			shells.append(shell)
			materials.append(material)
	if shells.is_empty():
		return {}
	var e := {"body": body, "shells": shells, "materials": materials, "a": 0.0, "want": 0.0}
	_shown[id] = e
	return e


func _drop(id: int) -> void:
	var e: Dictionary = _shown.get(id, {})
	for shell: Variant in e.get("shells", []):
		if is_instance_valid(shell):
			(shell as Node).queue_free()
	_shown.erase(id)


## The player's aura noise (AuraVisual), else a small one of our own.
func _noise() -> Texture3D:
	var player := hatsu.player if hatsu and is_instance_valid(hatsu) else null
	var visual := player.get_node_or_null(^"AuraVisual") as AuraVisual if player else null
	if visual and visual.noise:
		return visual.noise
	if _fallback_noise == null:
		var n := FastNoiseLite.new()
		n.frequency = 0.08
		_fallback_noise = NoiseTexture3D.new()
		_fallback_noise.width = 32
		_fallback_noise.height = 32
		_fallback_noise.depth = 32
		_fallback_noise.seamless = true
		_fallback_noise.noise = n
	return _fallback_noise


static func _ray(space: PhysicsDirectSpaceState3D, player: Node3D, from: Vector3, to: Vector3) -> Dictionary:
	var collision_mask: int = player.get(&"collision_mask") if player.get(&"collision_mask") != null else 0xFFFFFFFF
	var query := PhysicsRayQueryParameters3D.create(from, to, collision_mask, [(player as CollisionObject3D).get_rid()])
	return space.intersect_ray(query)
