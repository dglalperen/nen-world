class_name PropImpacts
extends Node3D
## Sounds of the loose props: crates knocking and tumbling, balls bouncing
## and rolling, the 400 kg block thudding and grinding.
##
## Every RigidBody3D tagged with `surface` metadata gets contact reporting
## switched on. Each physics frame the awake ones are read: a new contact
## with enough closing speed plays an impact from the body's material set,
## louder for harder hits, deeper for heavier bodies. Sliding and rolling
## bodies share a few looping voices. Rate-limited per body and overall.

const DIR := "res://assets/audio/foley/props/"
## Closing speed (m/s) below which a contact is silent, and where it is loudest.
const MIN_SPEED := 0.45
const FULL_SPEED := 6.0
const PER_BODY_GAP := 0.07
const MAX_PER_SECOND := 14
## Looping voices for sliding and rolling, given to the fastest movers.
const LOOP_VOICES := 4
const MIN_SLIDE := 0.25

var _bodies: Array[RigidBody3D] = []
var _contacts := {}  # body id -> {collider id: true}
var _last_hit := {}  # body id -> seconds
var _hit_times: Array[float] = []
var _time := 0.0
var _loops: Array[AudioStreamPlayer3D] = []
var _loop_owner: Array = []  # body per voice (or null)
var _slide := {}  # body id -> [speed, kind] this frame


func _ready() -> void:
	for i in LOOP_VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"Foley"
		p.unit_size = 2.5
		p.max_distance = 35.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		_loops.append(p)
		_loop_owner.append(null)
	get_tree().node_added.connect(_on_node_added)
	_scan.call_deferred()


func _scan() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	for node in scene.find_children("*", "RigidBody3D", true, false):
		_track(node as RigidBody3D)


func _on_node_added(node: Node) -> void:
	if node is RigidBody3D:
		_track.call_deferred(node)


func _track(body: RigidBody3D) -> void:
	if not is_instance_valid(body) or body in _bodies or not body.has_meta(&"surface"):
		return
	body.contact_monitor = true
	body.max_contacts_reported = maxi(body.max_contacts_reported, 4)
	_bodies.append(body)


## The impact set for a body: by material, then weight.
static func impact_set(body: RigidBody3D) -> String:
	var tag := str(body.get_meta(&"surface", "wood"))
	match tag:
		"rattan":
			return "rattan"
		"leather":
			return "leather"
		"stone", "rock":
			return "stone_heavy" if body.mass > 100.0 else "stone_light"
	return "wood_heavy" if body.mass > 20.0 else "wood_light"


func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return
	_time += delta
	while not _hit_times.is_empty() and _time - _hit_times[0] > 1.0:
		_hit_times.pop_front()
	_slide.clear()
	for i in range(_bodies.size() - 1, -1, -1):
		var body := _bodies[i]
		if not is_instance_valid(body) or not body.is_inside_tree():
			_bodies.remove_at(i)
			continue
		if body.sleeping or body.freeze:
			_contacts.erase(body.get_instance_id())
			continue
		_read(body)
	_update_loops(delta)


func _read(body: RigidBody3D) -> void:
	var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
	if state == null:
		return
	var id := body.get_instance_id()
	var before: Dictionary = _contacts.get(id, {})
	var now := {}
	var strongest := 0.0
	var hit_at := body.global_position
	var touching_ground := false
	for c in state.get_contact_count():
		var other := state.get_contact_collider_id(c)
		now[other] = true
		var normal := state.get_contact_local_normal(c)
		if normal.y > 0.6:
			touching_ground = true
		if before.has(other):
			continue
		var relative := state.linear_velocity - state.get_contact_collider_velocity_at_position(c)
		var closing := absf(relative.dot(normal))
		var from_impulse := state.get_contact_impulse(c).length() / maxf(body.mass, 0.1)
		var speed := maxf(closing, from_impulse)
		if speed > strongest:
			strongest = speed
			hit_at = state.get_contact_collider_position(c)
	_contacts[id] = now
	if strongest >= MIN_SPEED:
		_impact(body, strongest, hit_at)
	if touching_ground:
		var planar := Vector3(state.linear_velocity.x, 0.0, state.linear_velocity.z).length()
		if planar > MIN_SLIDE:
			var tag := str(body.get_meta(&"surface", "wood"))
			var kind := "roll" if _is_ball(body) else ("slide_stone" if tag == "stone" else "slide_wood")
			# A tumbling crate isn't sliding: only flat, slow-turning motion scrapes.
			if kind == "roll" or state.angular_velocity.length() < 2.0:
				_slide[id] = [planar, kind, body]


func _is_ball(body: RigidBody3D) -> bool:
	for child in body.get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape is SphereShape3D:
			return true
	return false


func _impact(body: RigidBody3D, speed: float, at: Vector3) -> void:
	var id := body.get_instance_id()
	if _time - float(_last_hit.get(id, -10.0)) < PER_BODY_GAP or _hit_times.size() >= MAX_PER_SECOND:
		return
	_last_hit[id] = _time
	_hit_times.append(_time)
	var t := clampf((speed - MIN_SPEED) / (FULL_SPEED - MIN_SPEED), 0.0, 1.0)
	var db := lerpf(-26.0, 0.0, sqrt(t))
	var kind := impact_set(body)
	# Bigger bodies of the same material sound lower.
	var pitch := clampf(1.15 - 0.08 * log(maxf(body.mass, 1.0) / 8.0) / log(2.0), 0.75, 1.25)
	if not at.is_finite() or at.distance_to(body.global_position) > 3.0:
		at = body.global_position
	Sfx.play_at(DIR + kind, at, &"Foley", db, pitch, 0.06, 3.0, 55.0)
	WorldAudioLog.add("prop", kind, str(body.get_meta(&"surface", "")), db, at)


func _update_loops(delta: float) -> void:
	# Keep voices on bodies still moving; give free ones to the fastest others.
	var wanted: Array = _slide.values()
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for v in LOOP_VOICES:
		var holder: Variant = _loop_owner[v]
		if holder != null and (not is_instance_valid(holder) or not _slide.has((holder as Node).get_instance_id())):
			_loop_owner[v] = null
	for entry: Array in wanted:
		var body: RigidBody3D = entry[2]
		if body in _loop_owner:
			continue
		var free := _loop_owner.find(null)
		if free < 0:
			break
		_loop_owner[free] = body
		var p := _loops[free]
		p.stream = load(DIR + "loops/%s.ogg" % entry[1])
		p.volume_db = -60.0
		p.play(randf() * 2.5)
	for v in LOOP_VOICES:
		var p := _loops[v]
		var holder: Variant = _loop_owner[v]
		var target := -60.0
		if holder != null:
			var entry: Array = _slide[(holder as Node).get_instance_id()]
			var speed: float = entry[0]
			var body := holder as RigidBody3D
			p.global_position = body.global_position
			target = lerpf(-24.0, -6.0, clampf(speed / 4.0, 0.0, 1.0)) + clampf(log(body.mass / 10.0), -2.0, 4.0)
			p.pitch_scale = clampf(0.75 + speed * 0.12, 0.7, 1.4) * (0.8 if body.mass > 100.0 else 1.0)
		p.volume_db = move_toward(p.volume_db, target, delta * (90.0 if target > p.volume_db else 60.0))
		if p.playing and holder == null and p.volume_db <= -59.0:
			p.stop()
