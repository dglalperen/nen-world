class_name ConjurationShaper
extends Node3D
## The work of a Conjurer's hands: shaping a slab, a rampart or a pillar
## where the aim falls and condensing it out of aura (ConjuredSlab). Shared
## by the classic Conjuration technique (conjuration.gd, which documents the
## behaviour) and the slab, bulwark and pillar carriers.
##
## The owner sets `player`, `nen`, the form and its tuning, and `potency`,
## then forwards press/hold/release/tick/cancel. With `deliver` set (the
## composed carriers), a pillar reaches whoever it erupts under through that
## callable instead of striking them, and still throws them up (the shape's
## own push).

## Made something (In should be re-applied to it).
signal manifested

const SLAB_SIZES := {
	ConjuredSlab.Kind.STEP: Vector3(1.2, 0.85, 1.2),
	ConjuredSlab.Kind.SHELF: Vector3(1.4, 0.24, 0.95),
	ConjuredSlab.Kind.WALL: Vector3(1.7, 1.9, 0.26),
}
const PREVIEW_SHADER := preload("res://shaders/hatsu_conjuration_preview.gdshader")
const STREAM_SHADER := preload("res://shaders/hatsu_conjuration_stream.gdshader")

## Farthest a slab can be placed from the chest (m).
var max_range := 6.0
## Distance (m) of a free-standing wall when the aim finds nothing nearer.
var open_air_distance := 3.2
## Seconds of holding before the shape is clear enough to make.
var min_shape_time := 0.18
## Walking speed while concentrating on the shape.
var shaping_speed := 0.55
var max_slabs := 2
var lifetime := 8.0
## AP spent to make one.
var cost := 12.0
## AP per second while holding the shape.
var shaping_drain := 0.8
## The colour of what it shapes (HatsuTint): a composed slab carrier sets its
## aura_tint() before adding it; left AUTO, the user's Hatsu colour (the
## classic Condensed Slab: its design's, else Conjuration's solid shade).
var tint := HatsuTint.AUTO
var pose_rate := 10.0
## Seconds of the push that sets the slab after release.
var set_time := 0.45

const CHEST_HEIGHT := 1.25
const STREAM_SEGMENTS := 14

var _shaping := false
var _shape_time := 0.0
var _set_time := -1.0
var _plan := {}
var _slabs: Array[ConjuredSlab] = []
var _last_result := ""
var _preview: MeshInstance3D
var _preview_material: ShaderMaterial
var _preview_xform := Transform3D.IDENTITY
var _stream_mesh := ImmediateMesh.new()
var _stream: MeshInstance3D
var _stream_material: ShaderMaterial
var _palms: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _palms_valid := false
var _pose_weight := 0.0
var _overlay: Callable
var _overlay_added := false
var _ik: LimbIK
## The form and what it tunes (the plain values without a design).
var form := &"slab"
var life_scale := 1.0
var size_scale := 1.0
var count := 2
var bulwark_panels := 3
var bulwark_arc := 110.0
var pillar_height := 2.3
var pillar_force := 1.0
var player: Node3D
var nen: NenController
## Affinity × conditions (what size and lifetime scale by).
var potency := 1.0
## Made from a design: `count` limits how many stand (else max_slabs).
var designed := false
## Name on a pillar's damage caption.
var caption := "RISING PILLAR"
## Composed: func(target, point, normal, direction, strength, collider, shape)
## called for whoever a pillar erupts under, instead of a strike.
var deliver := Callable()
## Composed: multiplier on the pillar's throw (the property's weight), on
## how fast things condense (its speed), and the property itself (its look).
var push_scale := 1.0
var rise_scale := 1.0
var property: StringName = &"plain"
var _extra_previews: Array[MeshInstance3D] = []

## Bulwark: distance (m) of the panels from the body, and a panel's size.
const BULWARK_RADIUS := 1.55
const BULWARK_PANEL := Vector3(1.05, 1.9, 0.24)
## Pillar: footprint (m), seconds it takes to erupt, seconds it stands,
## farthest it can be raised (m), damage at full force.
const PILLAR_WIDTH := 0.72
const PILLAR_RISE := 0.2
const PILLAR_LIFE := 3.2
const PILLAR_RANGE := 9.0
const PILLAR_DAMAGE := 14.0


## AP to make what is planned: a rampart is several panels' worth.
func make_cost() -> float:
	match form:
		&"bulwark": return cost * (0.45 * bulwark_panels)
		&"pillar": return cost * 1.25
	return cost


func concealable() -> Array[Node]:
	var nodes: Array[Node] = []
	for slab in _slabs:
		if is_instance_valid(slab):
			nodes.append(slab)
	return nodes


func _ready() -> void:
	_overlay = _pose_layer
	if tint.a <= 0.0:
		tint = HatsuTint.of_user(player) if player else NenFx.AURA_WHITE
	tint = Color(tint.r, tint.g, tint.b, 1.0)
	_preview_material = ShaderMaterial.new()
	_preview_material.shader = PREVIEW_SHADER
	# The ghost of where it will stand: the colour, softened.
	_preview_material.set_shader_parameter("tint", HatsuTint.haze(tint))
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_preview = MeshInstance3D.new()
	_preview.name = "SlabPreview"
	_preview.mesh = box
	_preview.material_override = _preview_material
	_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview.top_level = true
	_preview.visible = false
	add_child(_preview)
	_stream_material = ShaderMaterial.new()
	_stream_material.shader = STREAM_SHADER
	_stream_material.set_shader_parameter("tint", tint)
	_stream = MeshInstance3D.new()
	_stream.name = "ShapingStream"
	_stream.mesh = _stream_mesh
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stream.top_level = true
	add_child(_stream)
	set_process(false)


func status_text() -> String:
	var standing := _live_slabs()
	var price := make_cost()
	if _shaping:
		if not _plan.get("valid", false):
			return "Nothing to raise it from: aim at the ground" if form == &"pillar" else "No room there: aim elsewhere"
		if nen.aura.reserve < price:
			return "Not enough aura to condense it (%d AP)" % int(price)
		if form == &"bulwark":
			return "Shaping a rampart: release to raise it (%d AP)" % int(price)
		if form == &"pillar":
			return "Shaping a pillar: release to raise it (%d AP)" % int(price)
		return "Shaping a %s: release to condense (%d AP)" % [_kind_name(_plan.kind), int(price)]
	if standing > 0:
		return "%d slab%s standing, %.0f s left%s" % [standing, "" if standing == 1 else "s",
			_newest_remaining(), _last_result]
	return "Hold V to shape a slab where you aim" + _last_result


func press() -> void:
	_shaping = true
	_shape_time = 0.0
	_set_time = -1.0
	_last_result = ""
	_plan = _plan_slab()
	_preview_xform = _plan.xform
	_ensure_overlay()
	set_process(true)


func hold(delta: float) -> void:
	_shape_time += delta


func release() -> void:
	if not _shaping:
		return
	_shaping = false
	_preview.visible = false
	_hide_extra_previews()
	if not _plan.get("valid", false) or _shape_time < min_shape_time:
		_last_result = ""
		return
	var price := make_cost()
	if nen.aura.reserve < price:
		_last_result = " (not enough aura)"
		return
	nen.aura.spend(price)
	_manifest(_plan)
	_set_time = 0.0


func tick(delta: float) -> void:
	if _shaping:
		_plan = _plan_slab()
		var blend := 1.0 - exp(-22.0 * delta)
		_preview_xform = _preview_xform.interpolate_with(_plan.xform, blend)
		var centre: Vector3 = _plan.xform.origin
		var to := centre - player.global_position
		if Vector2(to.x, to.z).length_squared() > 0.04:
			player.aim_yaw = atan2(to.x, to.z)
	if _set_time >= 0.0:
		_set_time += delta
		if _set_time > set_time:
			_set_time = -1.0
	for i in range(_slabs.size() - 1, -1, -1):
		if not is_instance_valid(_slabs[i]):
			_slabs.remove_at(i)
	if _overlay_added and not _shaping and _set_time < 0.0 and _pose_weight < 0.002:
		player.animator.pose.remove_overlay(_overlay)
		_overlay_added = false
		set_process(false)
		_stream_mesh.clear_surfaces()


func cancel() -> void:
	_shaping = false
	_set_time = -1.0
	_preview.visible = false
	_hide_extra_previews()
	_stream_mesh.clear_surfaces()
	for slab in _slabs:
		if is_instance_valid(slab):
			slab.dissolve(true)
	_slabs.clear()
	_pose_weight = 0.0
	if _overlay_added:
		player.animator.pose.remove_overlay(_overlay)
		_overlay_added = false
	set_process(false)


func is_active() -> bool:
	return _shaping or _live_slabs() > 0


func drain_per_second() -> float:
	return shaping_drain if _shaping else 0.0


func speed_multiplier() -> float:
	return shaping_speed if _shaping else 1.0


## The slabs standing now (oldest first), for tests and other systems.
func slabs() -> Array[ConjuredSlab]:
	var live: Array[ConjuredSlab] = []
	for slab in _slabs:
		if is_instance_valid(slab) and not slab.is_dissolving():
			live.append(slab)
	return live


## Anything left of the work: shaping, the hands still easing out, or
## something it made still standing or dissolving.
func busy() -> bool:
	return _shaping or _overlay_added or not concealable().is_empty()


func is_shaping() -> bool:
	return _shaping


## What would be made if V were released now: {kind, size, xform, offset, valid}.
func plan() -> Dictionary:
	return _plan


# --- Placement -------------------------------------------------------------------

## Size scales with power: a weak conjurer makes smaller things. Conditions
## make it a little larger, the design's size tunes it.
func _scale() -> float:
	return (0.55 + 0.45 * minf(potency, 1.25)) * size_scale


func _plan_slab() -> Dictionary:
	match form:
		&"bulwark": return _plan_bulwark()
		&"pillar": return _plan_pillar()
	var chest := player.global_position + Vector3.UP * CHEST_HEIGHT
	var origin := chest
	var aim: Vector3 = player.visual.global_basis.z
	var ray := _aim_ray()
	if not ray.is_empty():
		origin = ray.origin
		aim = ray.normal
	var reach := origin.distance_to(chest) + max_range
	var hit := _ray(origin, origin + aim * reach)
	var s := _scale()
	var kind := ConjuredSlab.Kind.WALL
	var xform := Transform3D.IDENTITY
	var offset := Vector3.ZERO
	var size: Vector3

	var in_range := not hit.is_empty() and (hit.position as Vector3).distance_to(chest) <= max_range
	var n: Vector3 = hit.normal if in_range else Vector3.UP
	if in_range and n.y > 0.7:
		kind = ConjuredSlab.Kind.STEP
		size = SLAB_SIZES[kind] * s
		var to_player := player.global_position - (hit.position as Vector3)
		var basis := Basis(Vector3.UP, atan2(to_player.x, to_player.z))
		xform = Transform3D(basis, hit.position + Vector3.UP * size.y * 0.5)
		offset = Vector3.DOWN * size.y
	elif in_range and absf(n.y) < 0.5:
		kind = ConjuredSlab.Kind.SHELF
		size = SLAB_SIZES[kind] * s
		var out := Vector3(n.x, 0.0, n.z).normalized()
		var basis := Basis(Vector3.UP, atan2(out.x, out.z))
		xform = Transform3D(basis, hit.position + out * size.z * 0.5 - Vector3.UP * size.y * 0.5)
		offset = -out * size.z
	else:
		kind = ConjuredSlab.Kind.WALL
		size = SLAB_SIZES[kind] * s
		var flat := Vector3(aim.x, 0.0, aim.z).normalized()
		var distance := open_air_distance
		if in_range:
			distance = minf(distance, (hit.position as Vector3).distance_to(chest) - size.z)
		var at := chest + aim * distance
		var ground := _ray(at, at + Vector3.DOWN * (size.y * 0.5 + 1.6))
		if not ground.is_empty():
			at.y = (ground.position as Vector3).y + size.y * 0.5
		xform = Transform3D(Basis(Vector3.UP, atan2(flat.x, flat.z)), at)
	return {"kind": kind, "size": size, "xform": xform, "offset": offset, "valid": _has_room(size, xform)}


## Nothing of the user's own body is in the way (a slab may shove loose
## objects aside, but must not form around the person making it).
func _has_room(size: Vector3, xform: Transform3D) -> bool:
	var box := BoxShape3D.new()
	box.size = size - Vector3.ONE * 0.06
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = xform
	query.collision_mask = 0xFFFFFFFF
	for hit in player.get_world_3d().direct_space_state.intersect_shape(query, 8):
		if hit.collider == player:
			return false
	return true


func _manifest(p: Dictionary) -> void:
	var life := lifetime * (0.6 + 0.4 * minf(potency, 1.5)) * life_scale
	if form == &"bulwark":
		# A new rampart replaces the old one whole.
		for old in slabs():
			old.dissolve()
	var parts: Array = [p]
	parts.append_array(p.get("extra", []))
	for part: Dictionary in parts:
		var slab := ConjuredSlab.new()
		slab.tint = tint
		slab.property = property
		slab.condense_time = ConjuredSlab.CONDENSE_TIME / rise_scale
		if form == &"pillar":
			slab.condense_time = PILLAR_RISE / rise_scale
			slab.setup(part.kind, part.size, part.xform, part.offset, PILLAR_LIFE * life_scale)
		else:
			slab.setup(part.kind, part.size, part.xform, part.offset, life)
		get_tree().current_scene.add_child(slab)
		_slabs.append(slab)
	var live := slabs()
	var limit := count if designed else max_slabs
	while live.size() > limit:
		live.pop_front().dissolve()
	HatsuSfx.carrier_id(form, &"form", property, (p.xform as Transform3D).origin)
	if form == &"pillar":
		_erupt(p)
	if player.get(&"camera_rig") != null:
		player.camera_rig.add_trauma(0.08 if form == &"slab" else 0.16)
	manifested.emit()


## True while an onlooker sees enough of whoever shapes it (the carrier or
## technique it hangs under, cast under In) for a one-off aura burst.
func _seen() -> bool:
	var host := get_parent()
	if host and host.has_method(&"visibility"):
		return float(host.call(&"visibility")) >= NenFx.SEE_MIN
	return true


## The user's aim as {origin, normal} (empty: none, use the body's facing):
## their aim override (net, AI, lock-on, aim assist) first, then a partner's
## own hatsu_aim_ray(), then the local camera's ray through the screen
## centre. As EcCarrier.aim_ray, so lock-on reaches a shaped construct too.
func _aim_ray() -> Dictionary:
	if player == null:
		return {}
	var override := HatsuCarrier.aim_override(player)
	if override.is_valid():
		var eyes := player.global_position + Vector3.UP * 1.55
		return {"origin": eyes, "normal": HatsuCarrier.user_aim(player, eyes)}
	if player.has_method(&"hatsu_aim_ray"):
		var own: Variant = player.call(&"hatsu_aim_ray")
		if own is Dictionary and (own as Dictionary).has("origin"):
			return own
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return {}
	var centre := get_viewport().get_visible_rect().size * 0.5
	return {"origin": camera.project_ray_origin(centre), "normal": camera.project_ray_normal(centre)}


# --- Bulwark ---------------------------------------------------------------------

## Panels on an arc round the body, centred on the aim's heading, each
## standing on the ground below it and facing outward.
func _plan_bulwark() -> Dictionary:
	var aim: Vector3 = player.visual.global_basis.z
	var ray := _aim_ray()
	if not ray.is_empty():
		aim = ray.normal
	var heading := atan2(aim.x, aim.z)
	var s := _scale()
	var size := BULWARK_PANEL * Vector3(s, s, 1.0)
	var parts: Array = []
	var valid := true
	for i in bulwark_panels:
		var u := (float(i) / float(bulwark_panels - 1)) - 0.5 if bulwark_panels > 1 else 0.0
		var yaw := heading + deg_to_rad(bulwark_arc) * u
		var out := Vector3(sin(yaw), 0.0, cos(yaw))
		var at := player.global_position + out * BULWARK_RADIUS + Vector3.UP * 1.0
		var ground := _ray(at + Vector3.UP * 0.8, at + Vector3.DOWN * 2.5)
		var base_y := (ground.position as Vector3).y if not ground.is_empty() else player.global_position.y
		var xform := Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, base_y + size.y * 0.5, at.z))
		valid = valid and _has_room(size, xform)
		parts.append({"kind": ConjuredSlab.Kind.STEP, "size": size, "xform": xform, "offset": Vector3.DOWN * size.y * 0.9})
	var main: Dictionary = parts[parts.size() / 2]
	var extra := parts.duplicate()
	extra.erase(main)
	return {"kind": main.kind, "size": main.size, "xform": main.xform, "offset": main.offset,
		"valid": valid, "extra": extra}


# --- Pillar ----------------------------------------------------------------------

## The ground under the aim (or under whoever the aim is on), within reach.
func _plan_pillar() -> Dictionary:
	var chest := player.global_position + Vector3.UP * CHEST_HEIGHT
	var origin := chest
	var aim: Vector3 = player.visual.global_basis.z
	var ray := _aim_ray()
	if not ray.is_empty():
		origin = ray.origin
		aim = ray.normal
	var hit := _ray(origin, origin + aim * (origin.distance_to(chest) + PILLAR_RANGE))
	var s := _scale()
	var size := Vector3(PILLAR_WIDTH * s, pillar_height * s, PILLAR_WIDTH * s)
	var at: Vector3 = hit.position if not hit.is_empty() else origin + aim * PILLAR_RANGE
	var valid := false
	if hit.is_empty() or (hit.normal as Vector3).y < 0.7 or _strikeable(hit.collider):
		# On someone, or a wall: the ground below that point, under whoever
		# stands there (their own body and base are looked through).
		var ground := _ground_below(at + Vector3.UP * 0.2, 4.0)
		if not ground.is_empty():
			at = ground.position
			valid = true
	else:
		valid = true
	valid = valid and at.distance_to(player.global_position) <= PILLAR_RANGE \
		and Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length() > 0.9
	var xform := Transform3D(Basis.IDENTITY, at + Vector3.UP * size.y * 0.5)
	return {"kind": ConjuredSlab.Kind.STEP, "size": size, "xform": xform, "offset": Vector3.DOWN * size.y,
		"valid": valid}


## The first walkable surface below `from` within `depth`, looking through
## anything that can be struck and anything loose.
func _ground_below(from: Vector3, depth: float) -> Dictionary:
	var exclude: Array[RID] = [player.get_rid()]
	for i in 6:
		var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * depth, player.collision_mask, exclude)
		var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return {}
		if _strikeable(hit.collider) or hit.collider is RigidBody3D:
			exclude.append(hit.rid)
			continue
		return hit if (hit.normal as Vector3).y > 0.7 else {}
	return {}


func _strikeable(collider: Object) -> bool:
	var node := collider as Node
	while node:
		if node.has_method("take_strike"):
			return true
		node = node.get_parent()
	return false


## The column breaking the surface: whoever stands on it is struck and
## thrown up, loose things are flung, the ground cracks.
func _erupt(p: Dictionary) -> void:
	var size: Vector3 = p.size
	var base: Vector3 = (p.xform as Transform3D).origin - Vector3.UP * size.y * 0.5
	var box := BoxShape3D.new()
	box.size = Vector3(size.x + 0.5, size.y + 0.6, size.z + 0.5)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(Basis.IDENTITY, base + Vector3.UP * (size.y * 0.5 + 0.3))
	query.exclude = [player.get_rid()]
	var hit_any := false
	var done := {}
	var force := pillar_force * minf(potency, 1.6)
	for hit in player.get_world_3d().direct_space_state.intersect_shape(query, 24):
		var collider: Object = hit.collider
		var node := collider as Node
		var target: Node = null
		while node:
			if node.has_method("take_strike"):
				target = node
				break
			node = node.get_parent()
		if target and not done.has(target) and target != player and deliver.is_valid():
			done[target] = true
			hit_any = true
			var out := (target as Node3D).global_position - player.global_position
			var up := (Vector3.UP * 2.0 + Vector3(out.x, 0.0, out.z).normalized()).normalized()
			var at := (target as Node3D).global_position + Vector3.UP * 0.4
			EcCarrier.shove(target as Node3D, at, up * 90.0 * force * push_scale)
			deliver.call(target, at, Vector3.DOWN, up, clampf(0.55 + 0.35 * force, 0.0, 1.0), collider, hit.shape)
			HitEffect.spawn(get_tree().current_scene, at, Vector3.DOWN, 0.9, true)
		elif target and not done.has(target) and target != player:
			done[target] = true
			hit_any = true
			var strike := Strike.new()
			strike.attacker = player
			strike.base_damage = PILLAR_DAMAGE * pillar_force
			strike.attacker_density = 0.8 + 1.4 * force
			strike.strength = 1.0
			strike.impulse = 90.0 * force
			var away := (target as Node3D).global_position - player.global_position
			strike.direction = (Vector3.UP * 2.0 + Vector3(away.x, 0.0, away.z).normalized()).normalized()
			strike.point = (target as Node3D).global_position + Vector3.UP * 0.4
			strike.collider = collider
			strike.shape = hit.shape
			strike.caption = caption
			var result: DamageModel.Result = target.take_strike(strike)
			if player.get(&"combat") != null:
				player.combat.struck.emit(target, result)
			HitEffect.spawn(get_tree().current_scene, strike.point, Vector3.DOWN, 0.9, true)
		elif collider is RigidBody3D and not done.has(collider):
			done[collider] = true
			var rigid := collider as RigidBody3D
			rigid.apply_central_impulse(Vector3.UP * rigid.mass * (5.0 + 4.0 * force) * push_scale)
			if deliver.is_valid():
				deliver.call(rigid, rigid.global_position, Vector3.DOWN, Vector3.UP, clampf(0.4 + 0.3 * force, 0.0, 1.0), collider, hit.shape)
			rigid.apply_torque_impulse(Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * rigid.mass * 0.3)
	if _seen():
		AuraShotBurst.spawn(get_tree().current_scene, base + Vector3.UP * 0.02, Vector3.UP, 0.9, AuraShotBurst.Kind.SURFACE, 0.9, tint)
	if player.get(&"camera_rig") != null:
		var dist: float = player.camera_rig.camera.global_position.distance_to(base)
		player.camera_rig.add_trauma(clampf(0.4 - dist / 40.0, 0.1, 0.35) + (0.1 if hit_any else 0.0))
	HatsuSfx.carrier_id(&"pillar", &"open", property, base)


func _hide_extra_previews() -> void:
	for preview in _extra_previews:
		preview.visible = false


## The ghosts of a rampart's other panels (the main one is _preview).
func _draw_extra_previews() -> void:
	var extra: Array = _plan.get("extra", []) if _shaping else []
	while _extra_previews.size() < extra.size():
		var preview := MeshInstance3D.new()
		preview.mesh = _preview.mesh
		preview.material_override = _preview_material
		preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		preview.top_level = true
		add_child(preview)
		_extra_previews.append(preview)
	for i in _extra_previews.size():
		var preview := _extra_previews[i]
		preview.visible = i < extra.size()
		if preview.visible:
			var part: Dictionary = extra[i]
			var xform: Transform3D = part.xform
			preview.global_transform = Transform3D(xform.basis.orthonormalized().scaled_local(part.size), xform.origin)


func _live_slabs() -> int:
	return slabs().size()


func _newest_remaining() -> float:
	var live := slabs()
	return live.back().remaining() if not live.is_empty() else 0.0


func _kind_name(kind: int) -> String:
	match kind:
		ConjuredSlab.Kind.STEP: return "step"
		ConjuredSlab.Kind.SHELF: return "shelf"
	return "wall"


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, player.collision_mask, [player.get_rid()])
	return player.get_world_3d().direct_space_state.intersect_ray(query)


func _ensure_overlay() -> void:
	if not _overlay_added:
		player.animator.pose.add_overlay(_overlay)
		_overlay_added = true


# --- Look ----------------------------------------------------------------------

func _process(_delta: float) -> void:
	_preview.visible = _shaping
	if _shaping:
		var size: Vector3 = _plan.size
		_preview.global_transform = Transform3D(_preview_xform.basis.orthonormalized().scaled_local(size), _preview_xform.origin)
		_preview_material.set_shader_parameter("size", size)
		_preview_material.set_shader_parameter("grow", smoothstep(0.0, 0.3, _shape_time))
		var can_make: bool = _plan.valid and nen.aura.reserve >= make_cost()
		_preview_material.set_shader_parameter("valid", 1.0 if can_make else 0.0)
	_draw_extra_previews()
	_draw_stream()


## Two thin streams of aura from the palms into the shape while it is held.
func _draw_stream() -> void:
	_stream_mesh.clear_surfaces()
	if not _shaping or not _palms_valid or _pose_weight < 0.3:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var target := _preview.global_position
	var strength := smoothstep(0.1, 0.45, _shape_time) * (1.0 if _plan.valid else 0.35)
	_stream_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _stream_material)
	for side in 2:
		var a := _palms[side]
		var span := target - a
		var bow := span.cross(Vector3.UP).normalized() * span.length() * 0.12 * (1.0 if side == 0 else -1.0)
		var points: Array[Vector3] = []
		for k in STREAM_SEGMENTS + 1:
			var s := float(k) / STREAM_SEGMENTS
			points.append(a + span * s + bow * sin(PI * s) + Vector3.UP * 0.1 * sin(PI * s))
		for k in STREAM_SEGMENTS:
			var s0 := float(k) / STREAM_SEGMENTS
			var s1 := float(k + 1) / STREAM_SEGMENTS
			var w0 := lerpf(0.035, 0.012, s0)
			var w1 := lerpf(0.035, 0.012, s1)
			var t0 := (points[k + 1] - points[k]).normalized()
			var side0 := t0.cross((eye - points[k]).normalized()).normalized()
			var side1 := t0.cross((eye - points[k + 1]).normalized()).normalized()
			var quad := [points[k] - side0 * w0, points[k] + side0 * w0, points[k + 1] + side1 * w1, points[k + 1] - side1 * w1]
			var uvs := [Vector2(0, s0), Vector2(1, s0), Vector2(1, s1), Vector2(0, s1)]
			for i: int in [0, 1, 2, 0, 2, 3]:
				_stream_mesh.surface_set_color(Color(1, 1, 1, strength))
				_stream_mesh.surface_set_uv(uvs[i])
				_stream_mesh.surface_set_uv2(Vector2(float(side), 0.0))
				_stream_mesh.surface_add_vertex(quad[i])
	_stream_mesh.surface_end()


## ProceduralPose overlay: the hands work the shape in front of the chest,
## rolling around each other as if packing it; on release they push it out.
func _pose_layer(pose: ProceduralPose, delta: float) -> void:
	var active := _shaping or _set_time >= 0.0
	_pose_weight = lerpf(_pose_weight, 1.0 if active else 0.0, 1.0 - exp(-pose_rate * delta))
	if _pose_weight < 0.002:
		_palms_valid = false
		return
	if _ik == null:
		_ik = LimbIK.new(pose.get_skeleton())
	if not _ik.valid:
		return
	var w := smoothstep(0.0, 1.0, _pose_weight)
	var xf := _ik.skeleton_transform()
	var left_root := _ik.root_position(LimbIK.Limb.LEFT_ARM)
	var right_root := _ik.root_position(LimbIK.Limb.RIGHT_ARM)
	var chest := (left_root + right_root) * 0.5
	var unit := 1.0 / xf.basis.get_scale().x # skeleton units per metre
	var target := _ik.to_skeleton(_preview.global_position) if _shaping else chest + Vector3(0, 0, unit)
	var look := (target - chest).normalized()
	var forward := Vector3(0, 0, 1).lerp(look, 0.45).normalized()

	var t := Time.get_ticks_msec() * 0.001
	var push := 0.0
	if _set_time >= 0.0:
		push = sin(PI * clampf(_set_time / set_time, 0.0, 1.0))
	var centre := chest + forward * (0.3 + 0.18 * push) * unit + Vector3.DOWN * 0.06 * unit
	for side in 2:
		var sgn := 1.0 if side == 0 else -1.0 # +X is the character's left
		var phase := t * 2.6 + (0.0 if side == 0 else PI)
		var orbit := Vector3(0.0, sin(phase) * 0.045, cos(phase) * 0.035) * unit * (1.0 - push)
		var spread := (0.15 + 0.02 * sin(t * 1.7) + 0.08 * push) * unit
		var goal := centre + Vector3(sgn, 0, 0) * spread + orbit
		var fingers := (forward + Vector3.UP * 0.35).normalized()
		# Palms face each other, cupped around the shape; pushing, they face it.
		var palm := Vector3(-sgn, -0.35, 0.0).normalized().lerp(forward, push).normalized()
		var wrist := goal - fingers * 0.07 * unit
		# Elbows out to the sides, so the shaping reads from behind too.
		var pole := Vector3(sgn * 1.0, -0.65, -0.45)
		var turned := _ik.reach(pose, side, wrist, pole, w, fingers, palm)
		_ik.curl_fingers(pose, side, turned, [22.0, 28.0, 32.0, 36.0, 8.0], w * (1.0 - push * 0.8))
		_palms[side] = xf * goal
	_palms_valid = true

	# Eyes on the shape, a slight crouch of concentration.
	var pitch := rad_to_deg(asin(clampf(look.y, -1.0, 1.0)))
	pose.add_rotation("Neck", Vector3.RIGHT, -pitch * 0.35 * w)
	pose.add_rotation("Head", Vector3.RIGHT, -pitch * 0.3 * w)
	pose.add_rotation("Spine1", Vector3.RIGHT, 4.0 * w)
	pose.add_crouch(9.0 * w)
