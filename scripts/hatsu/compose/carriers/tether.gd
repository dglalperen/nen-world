extends EcCarrier
## Tether (Conjuration): a chain of condensed aura thrown from the right
## hand. The arm cocks back over the shoulder and whips through; a pointed
## weight flies out along the aim, links condensing behind it out of the
## fist. It latches onto the first body or surface it strikes. While the
## input is held it stays latched: the right fist and the left hand grip it,
## the body leaning back against the pull; whoever it holds is reached
## every PULSE with dwell. `reel` shortens it hand over hand: a loose body
## is hauled in, a surface hauls the user to it. Strained too far (the
## holder runs, the held is thrown off) it snaps; let go, it goes slack and
## dissolves into smoke from the hand outward. Using the move again while it
## holds gives one hard yank and lets go.

## A press shorter than this (s) is a tap: it runs its short automatic course.
const TAP_TIME := 0.25

enum State { IDLE, WIND, FLY, LATCHED, SLACK }

const WIND_TIME := 0.16
const SLACK_TIME := 0.5
## Head speed (m/s) and the drop it feels in flight (m/s²).
const SPEED := 34.0
const DROP := 3.0
## Chain links: spacing along it (m), link ring size (m).
const PITCH := 0.082
const LINK_OUTER := 0.046
const LINK_INNER := 0.03
const MAX_LINKS := 260
## Stretch past its length (share) that snaps it, and for how long.
const SNAP_STRAIN := 0.4
const SNAP_HOLD := 0.22
## Shortest it can be reeled to (m).
const MIN_LENGTH := 1.3
## Seconds a trigger-fired tether holds before it lets go.
const AUTO_HOLD := 1.6
const SLAB_SHADER := preload("res://shaders/hatsu_conjuration_slab.gdshader")
const LINE_SHADER := preload("res://shaders/hatsu_manipulation_line.gdshader")

var _state := State.IDLE
var _t := 0.0
var _held := false
var _held_frames := 0
var _held_time := 0.0
var _used := false
var _done := false
var _head := Vector3.ZERO
var _velocity := Vector3.ZERO
var _hand := Vector3.ZERO
var _anchor_node: Node3D
var _anchor_offset := Vector3.ZERO
var _anchor_target: Node3D
var _anchor_normal := Vector3.UP
var _rest := 0.0
var _strain_time := 0.0
var _latched_for := 0.0
var _twang := 0.0
var _snapped := false
var _slack_from := 0.0
var _w := 0.0
var _w_throw := 0.0
var _w_hold := 0.0
var _haul := 0.0
var _tension := 0.0

var _links: MultiMeshInstance3D
var _multimesh: MultiMesh
var _material: ShaderMaterial
var _head_node: Node3D
var _glow: MeshInstance3D
var _glow_mat: ShaderMaterial
var _smoke: GPUParticles3D
var _smoke_mat: ParticleProcessMaterial
var _points := PackedVector3Array()


static func part_params() -> Array[Dictionary]:
	return [
		{"id": &"reach", "label": "Reach", "description": "How far the chain can be thrown.", "cost": 10.0, "default": 0.5},
		{"id": &"reel", "label": "Reel", "description": "How hard it is drawn in while it holds (0: it only holds).", "cost": 10.0, "default": 0.3},
		{"id": &"strength", "label": "Strength", "description": "How much strain it takes before it snaps, and how long it holds.", "cost": 12.0, "default": 0.5},
	]


func _ready() -> void:
	_build()


func _max_length() -> float:
	return lerpf(6.0, 18.0, param(&"reach")) * clampf(0.6 + 0.4 * potency, 0.5, 1.3)


func _max_hold() -> float:
	return lerpf(2.5, 8.0, param(&"strength")) * clampf(potency, 0.5, 1.4)


# --- Use ------------------------------------------------------------------------

func begin(_charge: float) -> void:
	if _state == State.LATCHED:
		_yank()
		return
	if _state != State.IDLE:
		return
	_used = true
	_held = true
	_held_frames = 0
	_held_time = 0.0
	_state = State.WIND
	_t = 0.0
	_snapped = false
	_dwell.clear()
	nen.aura.spend(7.0)
	NenSfx.play(&"puppet_cast", player, -4.0, 0.8)
	set_overlay(true)


func hold(delta: float) -> void:
	_held_frames += 1
	_held_time += delta


func release() -> void:
	_held = false
	if _held_time < TAP_TIME:
		# A tap: it runs as if a trigger had set it off.
		_held_frames = 0
	if _state == State.LATCHED and _held_frames > 0:
		_go_slack(false)


func tick(delta: float) -> void:
	_t += delta
	keep_faded(delta)
	_hand = _hand_world()
	match _state:
		State.WIND:
			face(aim_direction(_hand))
			if _t >= WIND_TIME:
				_throw()
		State.FLY:
			_fly(delta)
			HatsuSfx.carrier_loop(self, 0.9, 1.0, _head, &"fly")
		State.LATCHED:
			_hold_on(delta)
			HatsuSfx.carrier_loop(self, 0.45 + 0.55 * _tension, 0.9 + 0.25 * _tension, _head.lerp(_hand, 0.5))
		State.SLACK:
			if _t >= SLACK_TIME:
				_state = State.IDLE
				_links.visible = false
				_head_node.visible = false
				_glow.visible = false
	if _state != State.IDLE:
		_shape(delta)
	if _state == State.IDLE and _w < 0.01:
		set_overlay(false)
		if _used and not _done:
			_done = true
			finished.emit()


func cancel() -> void:
	_state = State.IDLE
	if _links:
		_links.visible = false
		_head_node.visible = false
		_glow.visible = false
		_smoke.emitting = false
	set_overlay(false)
	_w = 0.0


func is_active() -> bool:
	return _state != State.IDLE


func drain_per_second() -> float:
	if _state != State.LATCHED:
		return 0.0
	return (1.5 + 2.5 * param(&"reel") * _haul) / clampf(potency, 0.5, 1.2)


func status_text() -> String:
	match _state:
		State.WIND, State.FLY:
			return "Chain thrown"
		State.LATCHED:
			return "Chain bound · %.1f s" % maxf(0.0, _max_hold() - _latched_for)
	return ""


## What the chain holds (null if nothing, or a surface), and whether it holds.
func held_target() -> Node3D:
	return _anchor_target if _state == State.LATCHED else null


func is_latched() -> bool:
	return _state == State.LATCHED


func _is_own(_node: Node) -> bool:
	return false


# --- Chain --------------------------------------------------------------------------

func _throw() -> void:
	_state = State.FLY
	_t = 0.0
	_head = _hand
	_velocity = aim_direction(_hand) * SPEED * HatsuProperty.speed_scale(property)
	_links.visible = true
	_head_node.visible = true
	_glow.visible = true
	# The tell: the hand flashes in the chain's colour as it is thrown.
	cast_flash(_hand, 0.4)
	HatsuSfx.carrier(self, &"throw")
	player.camera_rig.add_trauma(0.08)
	refresh_visibility()


func _fly(delta: float) -> void:
	_velocity += Vector3.DOWN * DROP * delta
	var step := _velocity * delta
	var hit := _sweep(_head, step)
	if hit.is_empty():
		_head += step
		if _head.distance_to(_hand) >= _max_length():
			# Ran out of chain: it jerks taut and falls back.
			HatsuSfx.carrier(self, &"snap", _head, 0.6, 1.15)
			_go_slack(false)
		return
	_head = hit.point
	_latch(hit)


func _sweep(from: Vector3, motion: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, from + motion + motion.normalized() * 0.08)
	query.exclude = [player.get_rid()]
	query.collide_with_areas = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		var sphere := SphereShape3D.new()
		sphere.radius = 0.09
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = sphere
		q.transform = Transform3D(Basis.IDENTITY, from)
		q.motion = motion
		q.exclude = [player.get_rid()]
		var space := get_world_3d().direct_space_state
		var fractions := space.cast_motion(q)
		if fractions.is_empty() or fractions[1] >= 1.0:
			return {}
		q.transform = Transform3D(Basis.IDENTITY, from + motion * fractions[1])
		q.motion = Vector3.ZERO
		var info := space.get_rest_info(q)
		if info.is_empty():
			return {}
		return {"point": info.point, "normal": info.normal, "collider": instance_from_id(info.collider_id), "shape": info.shape}
	return {"point": hit.position, "normal": hit.normal, "collider": hit.collider, "shape": hit.shape}


func _latch(hit: Dictionary) -> void:
	_state = State.LATCHED
	_t = 0.0
	_latched_for = 0.0
	_strain_time = 0.0
	_twang = 1.0
	_anchor_normal = hit.normal
	_anchor_target = contact_target_of(hit.collider)
	_anchor_node = hit.collider as Node3D
	if _anchor_target:
		_anchor_node = _anchor_target
	if _anchor_node == null:
		_anchor_node = scene_root() as Node3D
	_anchor_offset = _anchor_node.global_transform.affine_inverse() * _head if _anchor_node else _head
	_rest = _hand.distance_to(_head)
	HatsuSfx.carrier(self, &"latch", _head)
	if seen():
		AuraShotBurst.spawn(scene_root(), _head, _anchor_normal, 0.35, AuraShotBurst.Kind.FIZZLE, 0.5, aura_tint())
	player.camera_rig.add_trauma(0.14)
	if _anchor_target:
		_pulse_clock = 0.0
		if pulse_due(0.0):
			touch(_anchor_target, _head, _anchor_normal, _velocity, 1.0, hit.collider, hit.shape)
			end_pulse()
		var combat := user_combat() # (generalised: a partner has no PlayerCombat)
		if combat:
			combat.hit_stop(0.05)


func _anchor() -> Vector3:
	if is_instance_valid(_anchor_node):
		return _anchor_node.global_transform * _anchor_offset
	return _head


func _hold_on(delta: float) -> void:
	_latched_for += delta
	if not is_instance_valid(_anchor_node):
		_go_slack(true)
		return
	_head = _anchor()
	var to_anchor := _head - _hand
	var dist := to_anchor.length()
	var dir := to_anchor / maxf(dist, 0.001)
	face(dir)
	# Reel: shortened hand over hand.
	var reel := param(&"reel")
	if reel > 0.02 and (_held or _held_frames == 0):
		_rest = maxf(MIN_LENGTH, _rest - lerpf(1.0, 7.0, reel) * delta * clampf(potency, 0.5, 1.3))
		_haul = 1.0
	else:
		_haul = maxf(0.0, _haul - delta * 3.0)
	var stretch := maxf(0.0, dist - _rest)
	_tension = clampf(stretch / maxf(_rest * 0.15, 0.2), 0.0, 1.0)
	var push := HatsuProperty.impact_scale(property)
	if stretch > 0.0:
		if _anchor_target == null:
			# Fast to a surface: the chain hauls its user in.
			player.velocity += dir * minf(stretch * 22.0, 60.0) * delta * (1.0 + reel)
		elif _anchor_target is RigidBody3D:
			var rigid := _anchor_target as RigidBody3D
			var pull := -dir * minf(stretch * 40.0, 140.0) * rigid.mass * delta * push
			rigid.apply_impulse(pull, _head - rigid.global_position)
		elif _anchor_target is CharacterBody3D:
			(_anchor_target as CharacterBody3D).velocity += -dir * minf(stretch * 14.0, 30.0) * delta * push
		elif reel > 0.02:
			shove(_anchor_target, _head, -dir * stretch * 30.0 * delta * push)
	# Snaps under strain held too long.
	var strain := stretch / maxf(_rest, 0.5)
	var holds := lerpf(0.7, 1.4, param(&"strength")) * clampf(potency, 0.5, 1.3)
	if strain > SNAP_STRAIN * holds:
		_strain_time += delta
		if _strain_time > SNAP_HOLD:
			_snap()
			return
	else:
		_strain_time = maxf(0.0, _strain_time - delta)
	if _anchor_target and pulse_due(delta):
		touch(_anchor_target, _head, _anchor_normal, -dir, lerpf(0.55, 1.0, _tension), null, -1)
		end_pulse()
	var limit := _max_hold() if _held_frames > 0 else AUTO_HOLD
	if _latched_for >= limit or nen.aura.reserve <= 0.5 or (not _held and _held_frames > 0):
		_go_slack(false)


func _yank() -> void:
	if not is_instance_valid(_anchor_node):
		_go_slack(true)
		return
	var dir := (_hand - _head).normalized()
	var push := HatsuProperty.impact_scale(property) * clampf(potency, 0.5, 1.4)
	if _anchor_target is RigidBody3D:
		var rigid := _anchor_target as RigidBody3D
		rigid.apply_central_impulse(dir * rigid.mass * 7.0 * push + Vector3.UP * rigid.mass * 2.0)
	elif _anchor_target:
		shove(_anchor_target, _head, dir * 70.0 * push)
		reach_full(_anchor_target, _head, _anchor_normal, dir, 1.0)
	else:
		player.velocity += -dir * 9.0 + Vector3.UP * 3.0
	HatsuSfx.carrier(self, &"yank")
	player.camera_rig.add_trauma(0.2)
	_twang = 1.0
	_go_slack(false)


func _snap() -> void:
	_snapped = true
	HatsuSfx.carrier(self, &"snap", _head.lerp(_hand, 0.5))
	seen_puff(scene_root(), _head.lerp(_hand, 0.5), 0.3, 20, 0.8, 0.5, 0.5, HatsuTint.haze(aura_tint()))
	player.camera_rig.add_trauma(0.22)
	_go_slack(true)


func _go_slack(snapped: bool) -> void:
	if _state == State.SLACK or _state == State.IDLE:
		return
	_snapped = _snapped or snapped
	_state = State.SLACK
	_t = 0.0
	_slack_from = maxf(_hand.distance_to(_head), 0.5)
	_dwell.clear()
	_smoke.emitting = true
	_smoke.restart()
	if not snapped:
		HatsuSfx.carrier(self, &"end", _hand)


func _hand_world() -> Vector3:
	var pose: ProceduralPose = player.animator.pose
	var skeleton := pose.get_skeleton()
	if skeleton == null or not pose.fists_ready:
		return player.global_position + Vector3.UP * 1.3 + player.visual.global_basis.z * 0.4
	return skeleton.get_global_transform_interpolated() * pose.fists[1]


# --- Look ---------------------------------------------------------------------------

## Colours (HatsuTint, the move's colour): the conjured links and the bob
## carry the colour, the soft line along the chain reads it brighter (rim),
## the smoke it dissolves into is paler (haze).
func _build() -> void:
	var tint := aura_tint()
	_material = ShaderMaterial.new()
	_material.shader = SLAB_SHADER
	_material.set_shader_parameter("size", Vector3.ONE * 40.0)
	_material.set_shader_parameter("condense", 1.0)
	_material.set_shader_parameter("glow", 0.95)
	_material.set_shader_parameter("seed", randf() * 10.0)
	dress(_material)
	_material.set_shader_parameter("tint", tint)
	var torus := TorusMesh.new()
	torus.inner_radius = LINK_INNER
	torus.outer_radius = LINK_OUTER
	torus.rings = 12
	torus.ring_segments = 6
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.mesh = torus
	_multimesh.instance_count = MAX_LINKS
	_multimesh.visible_instance_count = 0
	_links = MultiMeshInstance3D.new()
	_links.multimesh = _multimesh
	_links.material_override = _material
	_links.top_level = true
	_links.visible = false
	_links.extra_cull_margin = 40.0
	add_child(_links)
	_links.global_transform = Transform3D.IDENTITY

	# The weight at its end: a pointed bob on a ring.
	_head_node = Node3D.new()
	_head_node.top_level = true
	_head_node.visible = false
	add_child(_head_node)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.075
	cone.height = 0.24
	cone.radial_segments = 8
	cone.rings = 1
	var tip := MeshInstance3D.new()
	tip.mesh = cone
	tip.material_override = _material
	tip.rotation_degrees = Vector3(-90, 0, 0)
	tip.position = Vector3(0, 0, -0.12)
	_head_node.add_child(tip)
	var collar := MeshInstance3D.new()
	var collar_mesh := CylinderMesh.new()
	collar_mesh.top_radius = 0.075
	collar_mesh.bottom_radius = 0.05
	collar_mesh.height = 0.07
	collar_mesh.radial_segments = 8
	collar_mesh.rings = 1
	collar.mesh = collar_mesh
	collar.material_override = _material
	collar.rotation_degrees = Vector3(-90, 0, 0)
	collar.position = Vector3(0, 0, 0.03)
	_head_node.add_child(collar)
	detail(_head_node, 0.15)

	# A soft line of aura along the chain, so it reads at a distance.
	_glow_mat = ShaderMaterial.new()
	_glow_mat.shader = LINE_SHADER
	_glow_mat.set_shader_parameter("energy", 1.3)
	dress(_glow_mat)
	_glow_mat.set_shader_parameter("tint", HatsuTint.rim(tint))
	_glow = EcRibbon.instance(self, _glow_mat)
	_glow.visible = false

	# Smoke along the chain as it dissolves.
	_smoke_mat = ParticleProcessMaterial.new()
	_smoke_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_smoke_mat.emission_box_extents = Vector3(0.04, 0.04, 1.0)
	_smoke_mat.direction = Vector3.UP
	_smoke_mat.spread = 180.0
	_smoke_mat.initial_velocity_min = 0.1
	_smoke_mat.initial_velocity_max = 0.4
	_smoke_mat.gravity = Vector3(0, 0.6, 0)
	_smoke_mat.scale_min = 0.6
	_smoke_mat.scale_max = 1.3
	_smoke_mat.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.4), Vector2(0.3, 1.0), Vector2(1, 1.4)])
	_smoke_mat.color = Color(HatsuTint.haze(tint), 0.35)
	_smoke_mat.color_ramp = AuraVisual.fade_ramp()
	_smoke = GPUParticles3D.new()
	_smoke.amount = 80
	_smoke.lifetime = 0.9
	_smoke.one_shot = true
	_smoke.explosiveness = 0.6
	_smoke.local_coords = false
	_smoke.emitting = false
	_smoke.process_material = _smoke_mat
	_smoke.draw_pass_1 = AuraVisual.particle_quad(0.16, 1.3)
	_smoke.visibility_aabb = AABB(Vector3(-3, -3, -20), Vector3(6, 8, 40))
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_smoke.top_level = true
	add_child(_smoke)


## Lays the links along the chain: a sag that deepens with slack, a twang
## along it when it latches or is yanked, a travelling wave in flight.
func _shape(delta: float) -> void:
	_twang = maxf(0.0, _twang - delta * 2.5)
	var a := _hand
	var b := _head
	var span := b - a
	var dist := span.length()
	if dist < 0.05:
		_multimesh.visible_instance_count = 0
		return
	var dir := span / dist
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(dir).normalized()
	var sag := 0.0
	var dissolve := 0.0
	match _state:
		State.FLY:
			sag = 0.04 * dist
		State.LATCHED:
			sag = maxf(0.0, _rest - dist) * 0.5 + 0.02 * dist * (1.0 - _tension)
		State.SLACK:
			var u := clampf(_t / SLACK_TIME, 0.0, 1.0)
			sag = (0.05 + 0.25 * u) * _slack_from
			dissolve = u
	var time := Time.get_ticks_msec() * 0.001
	var count := mini(int(dist / PITCH) + 1, MAX_LINKS)
	_points.resize(count + 1)
	for i in count + 1:
		var u := float(i) / float(count)
		var p := a + span * u
		p += Vector3.DOWN * sag * 4.0 * u * (1.0 - u)
		if _state == State.FLY:
			p += up * sin(u * 9.0 - time * 30.0) * 0.06 * u * (1.0 - u) * 4.0
		p += side * sin(u * 20.0 - time * 40.0) * 0.08 * _twang * sin(PI * u)
		_points[i] = p
	# The first `gone` links (from the hand) have dissolved.
	var gone := int(dissolve * count)
	var shown := 0
	for i in range(gone, count):
		var p := _points[i]
		var q := _points[i + 1]
		var t := (q - p).normalized()
		var n := t.cross(up)
		if n.length_squared() < 0.001:
			n = t.cross(side)
		n = n.normalized()
		var ring_axis := n if i % 2 == 0 else t.cross(n).normalized()
		var x := t
		var y := ring_axis
		var z := x.cross(y).normalized()
		var basis := Basis(x * 1.45, y, z)
		_multimesh.set_instance_transform(shown, Transform3D(basis, (p + q) * 0.5))
		shown += 1
	_multimesh.visible_instance_count = shown
	# The bob points along the last stretch of chain (or its flight).
	var forward := _velocity.normalized() if _state == State.FLY else (b - _points[maxi(count - 1, 0)]).normalized()
	if forward.length_squared() < 0.001:
		forward = dir
	_head_node.global_transform = Transform3D(Basis.looking_at(forward, Vector3.UP if absf(forward.y) < 0.95 else Vector3.RIGHT), b)
	_head_node.visible = dissolve < 0.95
	# The glow line.
	var camera := get_viewport().get_camera_3d()
	(_glow.mesh as ImmediateMesh).clear_surfaces()
	if camera:
		var pts := PackedVector3Array()
		var widths := PackedFloat32Array()
		var alphas := PackedFloat32Array()
		var steps := mini(count, 30)
		# (In and mist fade the glow through instance transparency, EcCarrier._fade_tree.)
		for k in steps + 1:
			var idx := int(float(k) / steps * count)
			pts.append(_points[idx])
			widths.append(0.06 + 0.04 * _tension)
			var on := 1.0 if float(idx) >= float(gone) else 0.0
			alphas.append(on * (0.35 + 0.4 * _tension + 0.6 * _twang) * (1.0 - dissolve))
		EcRibbon.strip(_glow.mesh, _glow_mat, pts, widths, alphas, camera.global_position, EcRibbon.Layout.ALONG_Y,
			Vector2(1.0 + 4.0 * _haul, _twang))
	if _state == State.SLACK:
		var mid := a.lerp(b, 0.5)
		_smoke.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT), mid)
		_smoke_mat.emission_box_extents = Vector3(0.05, 0.05 + sag * 0.5, dist * 0.5)
	_material.set_shader_parameter("condense", 1.0 - dissolve * 0.6)
	_material.set_shader_parameter("flash", _twang * 0.6)


# --- Pose -------------------------------------------------------------------------------

## Wind: the right arm cocked back over the shoulder, the left pointing the
## way. Throw: the arm whips through along the aim and follows through.
## Held: the right fist out toward the chain, the left hand gripping it a
## forearm further on, the body leaning back against the tension; reeling,
## the hands draw hand over hand. Slack: the arms drop and ease out.
func _pose_layer(pose: ProceduralPose, delta: float) -> void:
	var on := _state != State.IDLE and _state != State.SLACK
	_w = lerpf(_w, 1.0 if on else 0.0, 1.0 - exp(-(16.0 if on else 6.0) * delta))
	var throwing := 1.0 if _state == State.WIND else 0.0
	_w_throw = lerpf(_w_throw, throwing, 1.0 - exp(-24.0 * delta))
	_w_hold = lerpf(_w_hold, 1.0 if _state == State.LATCHED else 0.0, 1.0 - exp(-10.0 * delta))
	if _w < 0.002:
		return
	var limb := ik(pose)
	if limb == null:
		return
	var unit := skeleton_unit(limb)
	var w := smoothstep(0.0, 1.0, _w)
	var r_root := limb.root_position(LimbIK.Limb.RIGHT_ARM)
	var l_root := limb.root_position(LimbIK.Limb.LEFT_ARM)
	var reach := limb.length(LimbIK.Limb.RIGHT_ARM)
	var to_head := limb.dir_to_skeleton(_head - _hand) if _head.distance_to(_hand) > 0.2 else Vector3(0, 0, 1)
	if _state == State.WIND or _state == State.FLY:
		to_head = limb.dir_to_skeleton(aim_direction(_hand))
	var cocked := r_root + Vector3(-0.1, 0.22, -0.32) * unit
	var thrown := r_root + (to_head + Vector3(0, -0.12, 0)).normalized() * reach * 0.95
	var held := r_root + to_head * reach * 0.72 + Vector3(0, -0.06, 0) * unit
	var phase := Time.get_ticks_msec() * 0.001 * 7.0
	var hh := 0.12 * unit * _haul
	var r_goal := thrown.lerp(cocked, _w_throw).lerp(held + to_head * hh * sin(phase), _w_hold)
	arm_to(pose, 1, r_goal, Vector3(-0.8, -0.7, -0.3), w, to_head, Vector3(0.6, -0.4, 0).normalized(),
		lerpf(30.0, 75.0, maxf(_w_hold, _w_throw)))
	var point := l_root + (to_head + Vector3(-0.2, 0.05, 0)).normalized() * reach * 0.8
	var grip := held + to_head * (0.24 * unit + hh * sin(phase + PI)) + Vector3(0, -0.02, 0) * unit
	var l_goal := (l_root + Vector3(-0.1, -0.35, 0.25) * unit).lerp(point, _w_throw).lerp(grip, _w_hold)
	arm_to(pose, 0, l_goal, Vector3(0.8, -0.8, -0.2), w * maxf(_w_throw, _w_hold),
		to_head, Vector3(-0.6, -0.4, 0).normalized(), lerpf(0.0, 75.0, _w_hold))
	var lean := _w_hold * (4.0 + 12.0 * _tension)
	pose.add_rotation("Spine1", Vector3.UP, (-24.0 * _w_throw + 10.0 * (1.0 - _w_throw) * (1.0 - _w_hold)) * w)
	pose.add_rotation("Spine", Vector3.RIGHT, (-lean - 4.0 * _w_throw) * w)
	pose.add_crouch((6.0 + 10.0 * _w_hold * _tension + 4.0 * _w_throw) * w)
