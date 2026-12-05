extends EcCarrier
## Relay Burst (Emission, round 3): a spark of aura sent down the thread
## every mark of the user's still holds. The palm snaps open toward the
## nearest mark and a bright point leaves it, running along a fine trail of
## smoke that arcs up and over to each marked body in reach (up to
## MAX_SPARKS, the nearest first), wherever they stand: round a corner,
## behind cover, across the field. At the mark it bursts: a ring of white
## smoke blows out from the body and everything within the burst radius is
## reached, the marked one in full, the rest less toward the edge.
##
## It needs a mark to go anywhere (HatsuParts.design_problems asks for a
## marking move); with none in reach it fizzles in the palm and costs
## little. The spark runs fast but not instantly (speed), so a marked body
## far off has a moment to see it coming.

const MAX_SPARKS := 3
## AP for the send and for each spark.
## (Duel sim: at 4 + 3 the Lamplighter's Kindle was the best damage per AP
## of any carrier with its mark already down; 5 + 3.5 brought it to the
## shot's. The composed shot then halved its price (shot.gd BALL_COST) and
## the relay, which needs a marking move first, fell to the worst carrier
## of all (-0.53): send 5 -> 3.5.)
const SEND_COST := 3.5
const SPARK_COST := 3.5
## Seconds before the palm can send again.
const COOLDOWN := 0.6
const TRAIL_POINTS := 16
const RING_POINTS := 28
const BURST_TIME := 0.45

## Each spark: {target, from, start, time, travel, done, burst_age, centre, radius}.
var _sparks: Array[Dictionary] = []
var _hands: EmissionHands
var _cooldown := 0.0
var _used := false
var _done := false
var _thrust := -1.0
## The palm's thrust (0.45 s as written) at this use's tempo (windup()).
var _thrust_dur := 0.45
var _mesh := ImmediateMesh.new()
var _material: ShaderMaterial
var _view: MeshInstance3D
var _heads: Array[MeshInstance3D] = []
## Why the last send went nowhere ("" if it reached a mark), until cast_miss().
var _miss := ""


static func part_params() -> Array[Dictionary]:
	return [
		{"id": &"range", "label": "Reach", "description": "How far off a mark can be and still answer (10 to 40 m).", "cost": 8.0, "default": 0.5},
		{"id": &"radius", "label": "Burst", "description": "How wide it bursts at the mark (1.2 to 3.5 m).", "cost": 12.0, "default": 0.4},
		{"id": &"speed", "label": "Speed", "description": "How fast the spark runs down the thread.", "cost": 5.0, "default": 0.5},
	]


func _ready() -> void:
	if player and player.get(&"animator") != null:
		_hands = EmissionHands.new(player)
	# The spark's thread in the move's colour (HatsuTint).
	_material = NenFx.material(&"strand", aura_tint(), {&"energy": 2.6, &"core_width": 0.28, &"smoke": 0.3})
	dress(_material)
	_view = NenFx.ribbon_view(self, _mesh)


## Metres a mark may be away and still answer.
func reach_metres() -> float:
	return lerpf(10.0, 40.0, param(&"range")) * clampf(0.75 + 0.25 * strength(), 0.6, 1.2)


func burst_radius() -> float:
	return lerpf(1.2, 3.5, param(&"radius")) * clampf(0.8 + 0.2 * strength(), 0.7, 1.15)


## m/s the spark runs at (the property's temper too: heavy is slow).
func speed() -> float:
	return lerpf(18.0, 45.0, param(&"speed")) * HatsuProperty.speed_scale(property)


## Marked bodies in reach, nearest first (a trigger's target first if marked).
func marked_in_reach() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if player == null or not player.is_inside_tree():
		return out
	var reach_sq := reach_metres() * reach_metres()
	var found: Array[Dictionary] = []
	for node in player.get_tree().get_nodes_in_group(&"strike_target"):
		var body := node as Node3D
		if body == null or body == player or not NenTarget.alive(body):
			continue
		var fx := NenEffects.find(body)
		if fx == null or not fx.is_marked_by(player):
			continue
		var d := body.global_position.distance_squared_to(player.global_position)
		if d <= reach_sq:
			found.append({"body": body, "d": d})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.d < b.d)
	var first: Variant = get_meta(&"trigger_target") if has_meta(&"trigger_target") else null
	if first is Node3D and is_instance_valid(first):
		for i in found.size():
			if found[i].body == first:
				found.push_front(found.pop_at(i))
				break
	for f in found:
		out.append(f.body)
	return out


## No mark in reach when the spark was sent, once ("" otherwise).
func cast_miss() -> String:
	var why := _miss
	_miss = ""
	return why


func begin(_charge: float) -> void:
	if _cooldown > 0.0:
		return
	_send()


## Seconds left before sparks can be sent again (the input buffer holds a
## press through it).
func ready_in() -> float:
	return _cooldown


func release() -> void:
	pass


func _send() -> void:
	_used = true
	_cooldown = COOLDOWN
	var targets := marked_in_reach()
	var from := _palm()
	if targets.is_empty():
		# Nothing marked in reach: a flicker in the palm and it is gone.
		seen_puff(scene_root(), from, 0.12, 6, 0.6, 0.4, 0.3, HatsuTint.haze(aura_tint()))
		HatsuSfx.carrier(self, &"fizzle")
		nen.aura.spend(minf(SEND_COST * 0.25, nen.aura.reserve))
		_miss = "No mark in reach to follow"
		return
	targets = targets.slice(0, MAX_SPARKS)
	nen.aura.spend(minf(SEND_COST + SPARK_COST * targets.size(), nen.aura.reserve))
	for target in targets:
		var to := NenTarget.center(target)
		_sparks.append({"target": target, "from": from, "time": 0.0, "travel": maxf(from.distance_to(to) / speed(), 0.08),
			"done": false, "burst_age": -1.0, "centre": to, "radius": burst_radius()})
		_heads.append(NenFx.glow(self, HatsuTint.core(aura_tint()), 0.22, 3.0))
		_heads.back().top_level = true
	_thrust = 0.0
	_thrust_dur = windup(0.45)
	if _hands:
		_hands.set_overlay(true)
		face(targets[0].global_position - player.global_position)
	seen_puff(scene_root(), from, 0.1, 8, 0.5, 0.6, 0.35, HatsuTint.haze(aura_tint()))
	# The tell: the palm flashes in the spark's colour as it is sent.
	cast_flash(from, 0.35)
	HatsuSfx.carrier(self, &"form", null, 1.0, 1.0 + 0.04 * (targets.size() - 1))
	refresh_visibility()


func _palm() -> Vector3:
	if _hands:
		return _hands.palm_point(0.08)
	return NenTarget.center(player) + player.global_basis.z * 0.35


func tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if _thrust >= 0.0:
		_thrust += delta
		if _thrust > _thrust_dur:
			_thrust = -1.0
	if _hands:
		_hands.gathering = false
		_hands.charge = 0.6
		_hands.thrust_u = clampf(_thrust / (_thrust_dur * 0.667), 0.0, 1.0) if _thrust >= 0.0 else -1.0
		if _thrust < 0.0 and _hands.overlay_on and _hands.at_rest():
			_hands.set_overlay(false)
	for i in _sparks.size():
		_step_spark(_sparks[i], i, delta)
	_draw()
	keep_faded(delta)
	if not _sparks.is_empty() and _sparks.all(func(s: Dictionary) -> bool: return s.done and float(s.burst_age) > BURST_TIME):
		_sparks.clear()
		for head in _heads:
			if is_instance_valid(head):
				head.queue_free()
		_heads.clear()
	if _used and not _done and _sparks.is_empty() and _thrust < 0.0 and (_hands == null or not _hands.overlay_on):
		_done = true
		finished.emit()


func _step_spark(spark: Dictionary, i: int, delta: float) -> void:
	if spark.done:
		spark.burst_age = float(spark.burst_age) + delta
		if i < _heads.size() and is_instance_valid(_heads[i]):
			_heads[i].visible = false
		return
	spark.time = float(spark.time) + delta
	var target: Node3D = spark.target if is_instance_valid(spark.target) else null
	if target:
		spark.centre = NenTarget.center(target) # It follows the thread to where the mark is now.
	var u := clampf(float(spark.time) / float(spark.travel), 0.0, 1.0)
	if i < _heads.size() and is_instance_valid(_heads[i]):
		_heads[i].global_position = _arc(spark, u)
		# Each spark fizzes along its thread, rising as it nears the mark.
		HatsuSfx.carrier_loop(self, 1.0, 0.9 + 0.3 * u, _heads[i], &"fly", _heads[i])
		_heads[i].material_override.set_shader_parameter(&"strength", visibility() * (0.8 + 0.4 * sin(spark.time * 40.0)))
	if u >= 1.0:
		spark.done = true
		spark.burst_age = 0.0
		_burst(spark)


## The point `u` (0..1) along a spark's path: up and over in a shallow arc.
func _arc(spark: Dictionary, u: float) -> Vector3:
	var from: Vector3 = spark.from
	var to: Vector3 = spark.centre
	var lift := minf(from.distance_to(to) * 0.18, 3.0)
	return from.lerp(to, u) + Vector3.UP * lift * 4.0 * u * (1.0 - u)


func _burst(spark: Dictionary) -> void:
	var centre: Vector3 = spark.centre
	var r: float = spark.radius
	var root := scene_root()
	seen_puff(root, centre, r * 0.35, 18, 0.9, 0.5, 0.42, HatsuTint.haze(aura_tint()))
	HatsuSfx.carrier(self, &"contact", centre)
	var marked: Node3D = spark.target if is_instance_valid(spark.target) else null
	var sphere := SphereShape3D.new()
	sphere.radius = r
	var reached := {}
	if marked and NenTarget.alive(marked):
		reached[marked.get_instance_id()] = true
		reach_full(marked, centre, Vector3.UP, (centre - player.global_position).normalized(), 1.0)
	for hit in overlaps(sphere, Transform3D(Basis.IDENTITY, centre)):
		var target := contact_target_of(hit.collider)
		if target == null or reached.has(target.get_instance_id()):
			continue
		reached[target.get_instance_id()] = true
		var at := NenTarget.center(target)
		var share := clampf(1.0 - at.distance_to(centre) / maxf(r, 0.1), 0.0, 1.0)
		var away := at - centre
		away.y = 0.0
		reach_full(target, at, Vector3.UP, away.normalized() if away.length_squared() > 1e-4 else Vector3.FORWARD,
			lerpf(0.55, 0.9, share), hit.collider, int(hit.get("shape", -1)))


func _draw() -> void:
	_mesh.clear_surfaces()
	if _sparks.is_empty():
		return
	# Spent sparks linger a frame before they are dropped: an empty surface is an engine error.
	var any := false
	for spark in _sparks:
		if not spark.done or float(spark.burst_age) < BURST_TIME:
			any = true
			break
	if not any:
		return
	var eye := NenFx.eye(self)
	var seen := visibility()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	var drew := false
	for i in _sparks.size():
		var spark: Dictionary = _sparks[i]
		var u := clampf(float(spark.time) / float(spark.travel), 0.0, 1.0)
		# The trail: from the palm to the head, thinning behind it; it fades once the spark has burst.
		var fade := 1.0 if not spark.done else clampf(1.0 - float(spark.burst_age) / 0.25, 0.0, 1.0)
		if fade > 0.01:
			var points := PackedVector3Array()
			var widths := PackedFloat32Array()
			var alphas := PackedFloat32Array()
			for k in TRAIL_POINTS + 1:
				var s := float(k) / TRAIL_POINTS
				var p := _arc(spark, u * s)
				p += Vector3.UP * sin(s * 11.0 + float(spark.time) * 30.0) * 0.015 * s
				points.append(p)
				widths.append(lerpf(0.006, 0.03, s * s))
				alphas.append(lerpf(0.15, 1.0, s))
			NenFx.ribbon(_mesh, points, eye, 0.02, seen * fade * 0.9, 1.0, float(i), widths, alphas)
			drew = true
		# The burst: a ring of smoke blowing out from the mark.
		if spark.done and float(spark.burst_age) < BURST_TIME:
			var b := float(spark.burst_age) / BURST_TIME
			var r := float(spark.radius) * ease(b, 0.4)
			var centre: Vector3 = spark.centre
			var points := PackedVector3Array()
			for k in RING_POINTS + 1:
				var a := TAU * float(k) / RING_POINTS
				points.append(centre + Vector3(cos(a), 0.0, sin(a)) * r + Vector3.UP * sin(a * 3.0 + b * 6.0) * 0.05)
			NenFx.ribbon(_mesh, points, eye, lerpf(0.09, 0.02, b), seen * (1.0 - b) * 0.85, 0.5, 11.0 + i)
			drew = true
	if not drew:
		# Never close an empty surface: add one degenerate (invisible) triangle.
		for k in 3:
			_mesh.surface_set_color(Color(1, 1, 1, 0))
			_mesh.surface_add_vertex(eye)
	_mesh.surface_end()
	if not drew:
		_mesh.clear_surfaces()


func cancel() -> void:
	_sparks.clear()
	for head in _heads:
		if is_instance_valid(head):
			head.queue_free()
	_heads.clear()
	_mesh.clear_surfaces()
	_thrust = -1.0
	if _hands:
		_hands.reset()
		_hands.set_overlay(false)


func is_active() -> bool:
	return not _sparks.is_empty()


func status_text() -> String:
	if not _sparks.is_empty():
		return "Relayed to %d mark%s" % [_sparks.size(), "" if _sparks.size() == 1 else "s"]
	var n := marked_in_reach().size()
	return "%d mark%s in reach" % [n, "" if n == 1 else "s"] if n > 0 else "No mark in reach"


func _concealable() -> Array[Node]:
	var nodes: Array[Node] = [_view]
	for head in _heads:
		if is_instance_valid(head):
			nodes.append(head)
	return nodes


func _exit_tree() -> void:
	if _hands:
		_hands.set_overlay(false)
	super()
