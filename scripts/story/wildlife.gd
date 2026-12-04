class_name StoryBirds
extends Node3D
## A small flock of sparrows pecking at the forest edge. Birds feel aura:
## anyone in Ten (or leaking, or in Ren) is felt from metres away, and the
## flock bursts up into the trees. In Zetsu a person is just a large quiet
## animal: only noise (running) or coming right up close startles them.
##
## Each bird hops and pecks around the flock's centre; a bird that senses
## something stops, raises its head and stares (the warning); past that it
## flies. Startled birds wait in the trees and drift back down a while later.

signal startled

const COUNT := 7
const AREA_RADIUS := 2.4
## Distance (m) at which aura is felt, at Ten intensity (scales with it).
const AURA_SENSE := 7.0
## In Zetsu: felt only this close (walking), or this close (running).
const QUIET_SENSE := 0.75
const NOISY_SENSE := 3.2
## The warning band, as a multiple of the sense radius.
const ALERT_BAND := 1.45
## Seconds of moving inside a bird's range before it flies (stopping slows
## it to a quarter; leaving lets it calm down).
const SUSPICION_LIMIT := 0.55
## Seconds a bird keeps staring at someone who has frozen in the warning band
## (outside its range) before it goes back to pecking.
const WATCH_HOLD := 1.1

## Times the flock was startled.
var startle_count := 0
## Seconds the player has been within reach of a calm bird.
var close_time := 0.0
## True while any landed bird is suspicious (about to flee): the lesson cues it.
var wary := false
var _since_startle := 99.0

var _birds: Array[Dictionary] = []
var _player: Player
var _rng := RandomNumberGenerator.new()
var _chirp_wait := 2.0


func setup(player: Player) -> void:
	_player = player
	_rng.seed = 4711
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.45, 0.33, 0.22)
	body_mat.roughness = 0.9
	var belly_mat := StandardMaterial3D.new()
	belly_mat.albedo_color = Color(0.78, 0.72, 0.62)
	belly_mat.roughness = 0.9
	var wing_mat := StandardMaterial3D.new()
	wing_mat.albedo_color = Color(0.32, 0.23, 0.15)
	wing_mat.roughness = 0.9
	wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var beak_mat := StandardMaterial3D.new()
	beak_mat.albedo_color = Color(0.2, 0.17, 0.12)
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.36, 0.36, 0.38)
	for i in COUNT:
		var root := Node3D.new()
		root.name = "Sparrow%d" % i
		# A touch larger than life so they read in the grass from a few metres.
		root.scale = Vector3.ONE * 1.6
		add_child(root)
		var body := Node3D.new()
		root.add_child(body)
		_part(body, _sphere(0.045), Vector3(0, 0.055, 0), Vector3(0.9, 0.85, 1.3), body_mat)
		_part(body, _sphere(0.038), Vector3(0, 0.045, 0.01), Vector3(0.85, 0.7, 1.1), belly_mat)
		var head := Node3D.new()
		head.position = Vector3(0, 0.09, 0.045)
		body.add_child(head)
		_part(head, _sphere(0.03), Vector3.ZERO, Vector3.ONE, body_mat)
		_part(head, _sphere(0.026), Vector3(0, 0.012, -0.004), Vector3(1.0, 0.7, 1.0), cap_mat)
		var beak := CylinderMesh.new()
		beak.top_radius = 0.0
		beak.bottom_radius = 0.008
		beak.height = 0.022
		_part(head, beak, Vector3(0, -0.004, 0.034), Vector3.ONE, beak_mat, Vector3(PI * 0.5, 0, 0))
		var tail := BoxMesh.new()
		tail.size = Vector3(0.035, 0.006, 0.06)
		_part(body, tail, Vector3(0, 0.07, -0.08), Vector3.ONE, wing_mat, Vector3(-0.35, 0, 0))
		var wings: Array[Node3D] = []
		for side in [-1.0, 1.0]:
			var hinge := Node3D.new()
			hinge.position = Vector3(side * 0.03, 0.08, 0.0)
			body.add_child(hinge)
			var wing := BoxMesh.new()
			wing.size = Vector3(0.08, 0.004, 0.06)
			_part(hinge, wing, Vector3(side * 0.04, 0, -0.01), Vector3.ONE, wing_mat)
			hinge.rotation.z = side * 1.35
			wings.append(hinge)
		var home := _random_spot()
		root.position = home
		root.rotation.y = _rng.randf() * TAU
		_birds.append({"root": root, "body": body, "head": head, "wings": wings, "state": "peck",
			"timer": _rng.randf_range(0.3, 2.0), "hop_from": home, "hop_to": home, "hop_t": 1.0,
			"alert": 0.0, "fly_from": Vector3.ZERO, "fly_to": Vector3.ZERO, "fly_t": 0.0, "flap": _rng.randf() * 10.0,
			"peck": 0.0, "suspicion": 0.0, "watch": 0.0})


func _part(parent: Node3D, mesh: Mesh, at: Vector3, scale_: Vector3, material: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.scale = scale_
	instance.rotation = rot
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _sphere(radius: float) -> SphereMesh:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 10
	sphere.rings = 6
	return sphere


func _random_spot() -> Vector3:
	var a := _rng.randf() * TAU
	var r := sqrt(_rng.randf()) * AREA_RADIUS
	return Vector3(cos(a) * r, 0, sin(a) * r)


## How far away the player is felt right now.
func sense_radius() -> float:
	if _player == null:
		return 0.0
	var aura := _player.nen.aura
	var speed := _player.planar_velocity.length()
	var quiet := aura.mode == AuraState.Mode.ZETSU or aura.mode == AuraState.Mode.DORMANT
	if quiet:
		# In Zetsu they hear you, scaled smoothly by pace (walk ~1.2 m, run
		# ~2.2 m, sprint ~3.2 m), plus whatever aura is still fading off you.
		var hearing := QUIET_SENSE + 0.33 * speed
		return hearing + AURA_SENSE * 0.5 * maxf(0.0, aura.intensity - 0.05)
	return AURA_SENSE * clampf(maxf(aura.intensity, 0.35), 0.35, 3.0)


## Nearest landed bird's distance to the player (INF if none).
func nearest_landed() -> float:
	var best := INF
	for bird in _birds:
		if bird.state in ["peck", "hop", "alert"]:
			best = minf(best, _flat(bird.root.global_position, _player.global_position))
	return best


func landed_count() -> int:
	var n := 0
	for bird in _birds:
		if bird.state in ["peck", "hop", "alert"]:
			n += 1
	return n


## Sends the whole flock up (the mentor walking over, for instance).
func scare_all(from: Vector3) -> void:
	for bird in _birds:
		if bird.state in ["peck", "hop", "alert"]:
			_fly(bird, from)


func _process(delta: float) -> void:
	if _player == null:
		return
	var sense := sense_radius()
	var moving := _player.planar_velocity.length() > 0.4
	var any_flew := false
	var near_calm := false
	var suspicious := false
	for bird in _birds:
		var root: Node3D = bird.root
		var d := _flat(root.global_position, _player.global_position)
		var state: String = bird.state
		if state in ["peck", "hop", "alert"]:
			# Inside their range a bird grows suspicious first (head up, an alarm
			# chirp) and only flies if you keep coming or don't stop: freezing
			# lets it settle again. Right on top of it, it goes at once.
			if d < sense:
				if bird.suspicion <= 0.0:
					StorySounds.play_at(&"chirp", root.global_position, -6.0, 1.45)
				bird.suspicion += delta * (2.2 if moving else 0.5)
				if bird.suspicion > SUSPICION_LIMIT or d < sense * 0.5:
					_fly(bird, _player.global_position)
					any_flew = true
					continue
			else:
				bird.suspicion = maxf(0.0, bird.suspicion - delta * 0.6)
			if bird.suspicion > 0.0:
				suspicious = true
			# The warning band: something moving there (or a bird already
			# suspicious) makes it look up; someone who freezes there is
			# stared at a moment, then it settles and pecks again.
			if bird.suspicion > 0.0 or (d < sense * ALERT_BAND and moving):
				bird.watch = WATCH_HOLD
			else:
				bird.watch = maxf(0.0, bird.watch - delta)
			var alert_target := 1.0 if bird.watch > 0.0 else 0.0
			bird.alert = lerpf(bird.alert, alert_target, 1.0 - exp(-8.0 * delta))
			if d < 1.4 and bird.alert < 0.5:
				near_calm = true
			if bird.alert > 0.5:
				_look_at(bird, _player.global_position, delta)
				bird.state = "alert"
			elif state == "alert":
				bird.state = "peck"
			_ground_step(bird, delta)
		else:
			_air_step(bird, delta)
		_animate(bird, delta)
	_since_startle += delta
	if any_flew:
		# One scare is one event, however many birds lift off over it.
		if _since_startle > 1.5:
			startle_count += 1
			startled.emit()
		_since_startle = 0.0
		StorySounds.play_at(&"flutter", global_position + Vector3.UP * 0.3, -2.0)
	close_time = close_time + delta if near_calm else 0.0
	wary = suspicious
	_chirp_wait -= delta
	if _chirp_wait <= 0.0 and landed_count() > 0:
		_chirp_wait = _rng.randf_range(1.5, 4.5)
		StorySounds.play_at(&"chirp", global_position + Vector3.UP * 0.2, -10.0, _rng.randf_range(0.9, 1.2))


func _ground_step(bird: Dictionary, delta: float) -> void:
	var root: Node3D = bird.root
	if bird.state == "alert":
		return
	bird.timer -= delta
	if bird.hop_t < 1.0:
		bird.hop_t = minf(1.0, bird.hop_t + delta / 0.22)
		var k: float = bird.hop_t
		var p: Vector3 = bird.hop_from.lerp(bird.hop_to, k)
		p.y = sin(PI * k) * 0.06
		root.position = p
		return
	if bird.timer <= 0.0:
		bird.timer = _rng.randf_range(0.6, 2.4)
		if _rng.randf() < 0.55:
			var step := Vector3(_rng.randf_range(-0.25, 0.25), 0, _rng.randf_range(-0.25, 0.25))
			var to: Vector3 = root.position + step
			if Vector2(to.x, to.z).length() > AREA_RADIUS:
				to = root.position - step
			bird.hop_from = root.position
			bird.hop_to = Vector3(to.x, 0, to.z)
			bird.hop_t = 0.0
			root.rotation.y = atan2(step.x, step.z)
		else:
			bird.peck = 1.0


func _air_step(bird: Dictionary, delta: float) -> void:
	var root: Node3D = bird.root
	match bird.state:
		"flee":
			bird.fly_t += delta / 1.6
			var k: float = minf(bird.fly_t, 1.0)
			var e := 1.0 - pow(1.0 - k, 2.0)
			var p: Vector3 = bird.fly_from.lerp(bird.fly_to, e)
			p.y += sin(PI * e) * 1.2
			root.position = p
			if k >= 1.0:
				bird.state = "away"
				bird.timer = _rng.randf_range(7.0, 11.0)
				root.visible = false
		"away":
			bird.timer -= delta
			if bird.timer <= 0.0:
				var land := _random_spot()
				var dir := Vector3(land.x, 0, land.z).normalized()
				bird.fly_from = land + dir * 9.0 + Vector3.UP * 6.0
				bird.fly_to = land
				bird.fly_t = 0.0
				bird.state = "return"
				root.visible = true
				root.position = bird.fly_from
		"return":
			bird.fly_t += delta / 2.2
			var k: float = minf(bird.fly_t, 1.0)
			var e := k * k * (3.0 - 2.0 * k)
			root.position = bird.fly_from.lerp(bird.fly_to, e)
			var d: Vector3 = bird.fly_to - bird.fly_from
			root.rotation.y = atan2(d.x, d.z)
			if k >= 1.0:
				bird.state = "peck"
				bird.alert = 0.0
				bird.watch = 0.0
				bird.hop_t = 1.0
				bird.timer = _rng.randf_range(0.5, 1.5)


func _fly(bird: Dictionary, from: Vector3) -> void:
	var root: Node3D = bird.root
	var away := root.global_position - from
	away.y = 0.0
	if away.length() < 0.01:
		away = Vector3(1, 0, 0)
	away = away.normalized().rotated(Vector3.UP, _rng.randf_range(-0.6, 0.6))
	bird.fly_from = root.position
	bird.fly_to = root.position + away * _rng.randf_range(9.0, 13.0) + Vector3.UP * _rng.randf_range(4.5, 7.0)
	bird.fly_t = 0.0
	bird.suspicion = 0.0
	bird.state = "flee"
	root.rotation.y = atan2(away.x, away.z)


func _look_at(bird: Dictionary, point: Vector3, delta: float) -> void:
	var root: Node3D = bird.root
	var d := point - root.global_position
	root.rotation.y = lerp_angle(root.rotation.y, atan2(d.x, d.z), 1.0 - exp(-6.0 * delta))


func _animate(bird: Dictionary, delta: float) -> void:
	var body: Node3D = bird.body
	var head: Node3D = bird.head
	var wings: Array = bird.wings
	var flying: bool = bird.state in ["flee", "return"]
	bird.flap += delta * (34.0 if flying else 0.0)
	bird.peck = maxf(0.0, bird.peck - delta * 3.0)
	var peck := sin(PI * bird.peck)
	# Pecking tips the body forward; alert stands it up tall.
	body.rotation.x = 0.55 * peck - 0.35 * bird.alert - (0.15 if flying else 0.0)
	head.rotation.x = 0.4 * peck - 0.3 * bird.alert
	for i in wings.size():
		var side := -1.0 if i == 0 else 1.0
		var hinge: Node3D = wings[i]
		if flying:
			hinge.rotation.z = side * (0.2 + 0.9 * sin(bird.flap))
		else:
			hinge.rotation.z = side * (1.35 - 0.2 * bird.alert)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
