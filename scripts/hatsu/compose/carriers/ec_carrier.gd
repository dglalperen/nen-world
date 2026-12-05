class_name EcCarrier
extends HatsuCarrier
## Shared ground for the Emission and Conjuration carriers (shot, seeker,
## mine, beam, field, slab, bulwark, pillar, tether, weapon): finding what
## the aura reached, lasting contacts with dwell, In and the property's
## visibility, the aim, physical shoves that belong to a shape, and the pose
## overlay's bookkeeping.

## Seconds between the contacts of a lasting carrier (beam, field, tether,
## a slab someone leans on): each carries `dwell`, the time inside so far.
const PULSE := 0.2
## Metres the aim ray looks along.
const AIM_RANGE := 90.0

## How clearly Gyo sees through the concealment right now (0..1).
var _gyo_seen := 0.0
var _hidden_lights := {}
var _ec_fade_clock := 0.0
var _ec_last_seen := 1.0
## Lasting contacts: target instance id -> {"node", "time", "touched"}.
var _dwell := {}
var _pulse_clock := 0.0
var _overlay_on := false
var _overlay := Callable(self, "_pose_layer")


# --- Contacts -------------------------------------------------------------------

## The node that can take a blow for `collider` (walks up its parents), or null.
static func strike_target_of(collider: Object) -> Node3D:
	var node := collider as Node
	while node:
		if node.has_method(&"take_strike"):
			return node as Node3D
		# (Generalised: the player takes blows through its PlayerCombat, so a
		# carrier driven by someone else, the sparring partner, can reach it.
		# A player's own carriers still skip it: contact_target_of excludes the user.)
		if NenTarget.kind(node) == NenTarget.Kind.PLAYER:
			return node as Node3D
		node = node.get_parent()
	return null


## What a contact would be about for `collider`: its strike target, else a
## loose rigid body, else null (walls, floors, the caster).
func contact_target_of(collider: Object) -> Node3D:
	var target := strike_target_of(collider)
	if target == null and collider is RigidBody3D and not (collider as RigidBody3D).freeze:
		target = collider as Node3D
	if target == null or target == player or _is_own(target):
		return null
	return target


## Override: true for things this carrier made itself (its own slabs, its weapon).
func _is_own(_node: Node) -> bool:
	return false


## A one-off contact (a shot landing, a pillar breaking the ground).
func reach_full(target: Node3D, point: Vector3, normal: Vector3, direction: Vector3, strength: float,
		collider: Object = null, shape_index := -1) -> HatsuContact:
	return _emit(target, point, normal, direction, strength, collider, shape_index, 0.0, true)


## True once every PULSE seconds (call once per tick from a lasting carrier),
## and opens a round of touch() calls.
func pulse_due(delta: float) -> bool:
	_pulse_clock -= delta
	if _pulse_clock > 0.0:
		return false
	_pulse_clock += PULSE
	if _pulse_clock < 0.0:
		_pulse_clock = PULSE
	for key: int in _dwell:
		_dwell[key].touched = false
	return true


## A lasting contact, inside a round opened by pulse_due(): `first` the first
## time this target is touched (or after it left), `dwell` the time so far.
func touch(target: Node3D, point: Vector3, normal: Vector3, direction: Vector3, strength: float,
		collider: Object = null, shape_index := -1) -> HatsuContact:
	var key := target.get_instance_id()
	var entry: Dictionary = _dwell.get(key, {})
	var first := entry.is_empty()
	if first:
		entry = {"node": target, "time": 0.0, "touched": true}
		_dwell[key] = entry
	else:
		if entry.touched:
			return null
		entry.time += PULSE
		entry.touched = true
	return _emit(target, point, normal, direction, strength, collider, shape_index, entry.time, first)


## Ends a round: whoever wasn't touched has left (re-entry is `first` again).
func end_pulse() -> void:
	for key: int in _dwell.keys():
		if not _dwell[key].touched or not is_instance_valid(_dwell[key].node):
			_dwell.erase(key)


## Seconds `target` has been held by this carrier (0 if not).
func dwell_of(target: Node3D) -> float:
	var entry: Dictionary = _dwell.get(target.get_instance_id(), {})
	return float(entry.get("time", 0.0))


func _emit(target: Node3D, point: Vector3, normal: Vector3, direction: Vector3, strength: float,
		collider: Object, shape_index: int, dwell: float, first: bool) -> HatsuContact:
	var c := HatsuContact.new()
	c.target = target
	c.caster = player
	c.point = point
	c.normal = normal.normalized() if normal.length_squared() > 0.0 else Vector3.UP
	c.direction = direction.normalized() if direction.length_squared() > 0.0 else Vector3.FORWARD
	c.strength = clampf(strength, 0.0, 1.0)
	c.dwell = dwell
	c.first = first
	c.move = move
	c.potency = potency
	c.collider = collider
	c.shape = shape_index
	dress_contact(c)
	contact.emit(c)
	return c


## Everything that can be reached inside `shape` at `xform`: Array of
## {target, collider, shape} with one entry per target (nearest first).
func overlaps(shape: Shape3D, xform: Transform3D, max_results := 24) -> Array[Dictionary]:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = xform
	query.collision_mask = 0xFFFFFFFF
	if player:
		query.exclude = [player.get_rid()]
	var seen := {}
	var found: Array[Dictionary] = []
	# Ask for far more raw hits than targets wanted: the terrain alone is a
	# static body of a hundred-odd shapes and would fill a small result list
	# before any body got in. `max_results` caps the targets returned.
	for hit in get_world_3d().direct_space_state.intersect_shape(query, maxi(max_results * 16, 512)):
		var target := contact_target_of(hit.collider)
		if target == null or seen.has(target):
			continue
		seen[target] = true
		found.append({"target": target, "collider": hit.collider, "shape": hit.shape})
		if found.size() >= max_results:
			break
	return found


## A point to aim at on `target` (its chest for a body).
static func aim_point_of(target: Node3D) -> Vector3:
	if target.has_method(&"get_aim_point"):
		return target.call(&"get_aim_point")
	if target is RigidBody3D:
		return target.global_position
	return target.global_position + Vector3.UP * 1.1


## A push that belongs to the shape itself (a pillar throwing someone up, a
## chain hauling a crate in): rigid bodies take it as an impulse (N·s), a
## spring-mounted dummy as a jolt, a walking body as velocity.
static func shove(target: Node3D, point: Vector3, impulse: Vector3) -> void:
	if target is RigidBody3D:
		var rigid := target as RigidBody3D
		rigid.apply_impulse(impulse, point - rigid.global_position)
	elif target is CharacterBody3D:
		var body := target as CharacterBody3D
		body.velocity += impulse / 70.0
	elif target.has_method(&"apply_impulse"):
		target.call(&"apply_impulse", point, impulse)


# --- Aim ------------------------------------------------------------------------

## The camera's ray through the screen centre: {origin, normal}.
func aim_ray() -> Dictionary:
	# (Generalised: a user's aim override (net, AI) wins; another Nen user,
	# such as the sparring partner, aims with its own eyes.)
	var override := HatsuCarrier.aim_override(player)
	if override.is_valid():
		var eyes := player.global_position + Vector3.UP * 1.55
		return {"origin": eyes, "normal": HatsuCarrier.user_aim(player, eyes)}
	if player and player.has_method(&"hatsu_aim_ray"):
		return player.call(&"hatsu_aim_ray")
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return {"origin": player.global_position + Vector3.UP * 1.5, "normal": player.visual.global_basis.z}
	var centre := get_viewport().get_visible_rect().size * 0.5
	return {"origin": camera.project_ray_origin(centre), "normal": camera.project_ray_normal(centre)}


## What the screen centre points at: {position, normal, collider} or {} if
## nothing within `range_`.
func aim_hit(range_ := AIM_RANGE) -> Dictionary:
	var ray := aim_ray()
	var origin: Vector3 = ray.origin
	var query := PhysicsRayQueryParameters3D.create(origin, origin + (ray.normal as Vector3) * range_)
	query.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)


## Unit direction from `from` toward what the screen centre points at.
func aim_direction(from: Vector3) -> Vector3:
	return EmissionHands.aim_from(player, from, AIM_RANGE)


func ray(from: Vector3, to: Vector3, exclude: Array[RID] = []) -> Dictionary:
	var all := exclude.duplicate()
	all.append(player.get_rid())
	var query := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, all)
	return get_world_3d().direct_space_state.intersect_ray(query)


func scene_root() -> Node:
	return get_tree().current_scene


## Affinity × conditions, kept within what the shapes are tuned for.
func strength() -> float:
	return clampf(potency, 0.0, 1.6)


# --- Property -------------------------------------------------------------------

## Styles a material in the move's colour (HatsuTint) and its property's
## temper. Plain moves are coloured too: a chosen colour has no property.
func dress(material: Material) -> void:
	if material:
		HatsuProperty.dress(material, property, aura_tint())


## The property's living detail on `parent` (arcs, glints...), in the move's
## colour, or null.
func detail(parent: Node3D, radius: float) -> Node3D:
	if property == &"plain" or parent == null:
		return null
	return HatsuProperty.make_detail(parent, property, radius, aura_tint())


# --- In and visibility ------------------------------------------------------------

func on_concealment_changed() -> void:
	if concealment > 0.001:
		if not is_in_group(&"in_hidden"):
			add_to_group(&"in_hidden")
	else:
		if is_in_group(&"in_hidden"):
			remove_from_group(&"in_hidden")
		_gyo_seen = 0.0
	refresh_visibility()


## GyoVision, every frame Gyo is up (and once with 0 as it ends).
func set_gyo_reveal(t: float) -> void:
	if is_equal_approx(t, _gyo_seen):
		return
	_gyo_seen = clampf(t, 0.0, 1.0)
	refresh_visibility()


## 0..1 how much an onlooker sees: In (unless Gyo reads through it) and the
## property (mist is faint even unhidden).
func visibility() -> float:
	var hidden := 1.0 - clampf(concealment, 0.0, 1.0) * (1.0 - _gyo_seen)
	return hidden * clampf(HatsuProperty.visibility(property), 0.0, 1.0)


## Fades the carrier and what it spawned elsewhere (_concealable) to visibility().
func refresh_visibility() -> void:
	var v := visibility()
	var roots: Array[Node] = [self]
	roots.append_array(_concealable())
	for root in roots:
		if is_instance_valid(root):
			_fade_tree(root, v)


## Called from tick: re-applies the fade a few times a second while hidden
## at all (and once more as it clears), so what spawned since is hidden too.
func keep_faded(delta: float) -> void:
	_ec_fade_clock -= delta
	if _ec_fade_clock > 0.0:
		return
	_ec_fade_clock = 0.25
	var v := visibility()
	if v < 0.999 or _ec_last_seen < 0.999:
		refresh_visibility()
	_ec_last_seen = v


## Override: nodes the carrier spawned outside itself (shots in flight, slabs).
func _concealable() -> Array[Node]:
	return []


## Instance transparency fades every mesh, particle system and ribbon: the
## aura and Hatsu shaders multiply their alpha into the instance's own
## (`ALPHA *= ...`). A ball of aura gets its own visibility.
func _fade_tree(root: Node, v: float) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is AuraShot:
			(node as AuraShot).visibility = v
			continue
		if node is GeometryInstance3D:
			(node as GeometryInstance3D).transparency = clampf(1.0 - v, 0.0, 1.0)
		elif node is Light3D:
			_switch(node, v >= 0.35)
		stack.append_array(node.get_children())


## Hides `node` while `on` is false and shows it again once true, touching
## only what this carrier hid itself.
func _switch(node: Node, on: bool) -> void:
	var id := node.get_instance_id()
	if not on and node.visible:
		node.visible = false
		_hidden_lights[id] = true
	elif on and _hidden_lights.has(id):
		node.visible = true
		_hidden_lights.erase(id)


# --- Pose ------------------------------------------------------------------------

func set_overlay(on: bool) -> void:
	if on == _overlay_on or player == null:
		return
	_overlay_on = on
	if on:
		player.animator.pose.add_overlay(_overlay)
	else:
		player.animator.pose.remove_overlay(_overlay)


## Override: the ProceduralPose layer (skeleton space: +X the character's
## left, +Y up, +Z forward).
func _pose_layer(_pose: ProceduralPose, _delta: float) -> void:
	pass


func _exit_tree() -> void:
	set_overlay(false)


var _ik: LimbIK


## The arm IK for this skeleton (null until the skeleton is there).
func ik(pose: ProceduralPose) -> LimbIK:
	if _ik == null and pose.get_skeleton():
		_ik = LimbIK.new(pose.get_skeleton())
	return _ik if _ik and _ik.valid else null


## Puts a wrist at `goal` (skeleton space), elbow toward `pole`, fingers
## along `fingers` with the palm facing `palm`, the fingers curled by `curl`
## degrees (index..pinky; the thumb a little less). Side 0 = left, 1 = right.
func arm_to(pose: ProceduralPose, side: int, goal: Vector3, pole: Vector3, w: float,
		fingers: Vector3, palm: Vector3, curl := 0.0) -> void:
	var limb := ik(pose)
	if limb == null or w < 0.001:
		return
	var turned := limb.reach(pose, LimbIK.Limb.LEFT_ARM if side == 0 else LimbIK.Limb.RIGHT_ARM,
		goal, pole, w, fingers, palm)
	if absf(curl) > 0.01:
		limb.curl_fingers(pose, side, turned, [curl, curl * 1.1, curl * 1.15, curl * 1.2, curl * 0.4], w)


## Skeleton units per metre (the armature is in centimetres).
func skeleton_unit(limb: LimbIK) -> float:
	return 1.0 / maxf(limb.skeleton_transform().basis.get_scale().x, 0.0001)


## Turns the body toward `direction` (the player's own turn rate).
func face(direction: Vector3) -> void:
	if Vector2(direction.x, direction.z).length_squared() > 0.0001:
		player.aim_yaw = atan2(direction.x, direction.z)


## True while an onlooker sees enough of it for one-off flashes and bursts
## (NenFx.SEE_MIN): a carrier cast under In shows no burst to the naked eye.
func seen() -> bool:
	return visibility() >= NenFx.SEE_MIN


## puff() as this carrier sees it: thinned by visibility() (In, mist), and
## not made at all when hidden. One-off puffs go to the scene, outside the
## carrier's own fade, so they must be faded as they are made.
func seen_puff(parent: Node, at: Vector3, radius: float, amount: int, lifetime := 1.1, rise := 0.6,
		alpha := 0.4, tint := NenFx.AURA_WHITE) -> GPUParticles3D:
	var v := visibility()
	if v < 0.05 or parent == null:
		return null
	return puff(parent, at, radius, amount, lifetime, rise, alpha * v, tint)


## A one-off cloud of aura smoke (dissolving constructs, a field closing),
## in `tint` (pass the carrier's aura_tint(), haze()d for soft smoke).
static func puff(parent: Node, at: Vector3, radius: float, amount: int, lifetime := 1.1, rise := 0.6,
		alpha := 0.4, tint := NenFx.AURA_WHITE) -> GPUParticles3D:
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = maxf(radius, 0.02)
	mat.direction = Vector3.UP
	mat.spread = 180.0
	mat.initial_velocity_min = 0.1
	mat.initial_velocity_max = 0.6
	mat.damping_min = 0.8
	mat.damping_max = 1.6
	mat.gravity = Vector3(0, rise, 0)
	mat.scale_min = 0.7
	mat.scale_max = 1.5
	mat.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.4), Vector2(0.3, 1.0), Vector2(1, 1.5)])
	mat.color = Color(tint, alpha)
	mat.color_ramp = AuraVisual.fade_ramp()
	mat.turbulence_enabled = true
	mat.turbulence_noise_strength = 1.2
	mat.turbulence_noise_scale = 2.0
	mat.turbulence_influence_min = 0.05
	mat.turbulence_influence_max = 0.15
	var fx := GPUParticles3D.new()
	fx.amount = maxi(amount, 4)
	fx.lifetime = lifetime
	fx.one_shot = true
	fx.explosiveness = 0.8
	fx.randomness = 0.4
	fx.local_coords = false
	fx.process_material = mat
	fx.draw_pass_1 = AuraVisual.particle_quad(0.22, 1.3)
	fx.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 5, 6))
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(fx)
	fx.global_position = at
	fx.emitting = true
	fx.finished.connect(fx.queue_free)
	return fx
