extends HatsuTechnique
## Conjuration: Condensed Slab. Aura is pressed together until it stops being
## aura and becomes a thing: a slab of pale, faintly glowing solid that you
## can stand on, climb with or hide behind.
##
## - Hold V to shape it: a ghost of the slab appears where the camera aims
##   (within 6 m) and snaps to what it touches. On the ground it is a step
##   block, on a wall a shelf jutting out of it, in open air a wall facing you
##   (standing on the ground if there is ground below). The hands work the
##   shape in front of the chest and a thin stream of aura runs from the palms
##   into it; the body turns to face it and walks slowly while concentrating.
## - Release V to make it: a lump of aura (AP) is spent and smoke gathers and
##   condenses into the solid (ConjuredSlab), rising out of the ground or
##   sliding out of the wall. It pushes loose objects as it forms.
## - It lasts about 8 s (less at low power), falters, then dissolves back into
##   smoke. At most two stand at once; making a third dissolves the oldest.
## - Size and lifetime follow power(); with no room (it would trap you) the
##   ghost stutters and releasing V lets it go without cost.

const SLAB_SIZES := {
	ConjuredSlab.Kind.STEP: Vector3(1.2, 0.85, 1.2),
	ConjuredSlab.Kind.SHELF: Vector3(1.4, 0.24, 0.95),
	ConjuredSlab.Kind.WALL: Vector3(1.7, 1.9, 0.26),
}
const PREVIEW_SHADER := preload("res://shaders/hatsu_conjuration_preview.gdshader")
const STREAM_SHADER := preload("res://shaders/hatsu_conjuration_stream.gdshader")

@export_group("Shaping")
## Farthest a slab can be placed from the chest (m).
@export var max_range := 6.0
## Distance (m) of a free-standing wall when the aim finds nothing nearer.
@export var open_air_distance := 3.2
## Seconds of holding before the shape is clear enough to make.
@export var min_shape_time := 0.18
## Walking speed while concentrating on the shape.
@export var shaping_speed := 0.55
@export_group("Slab")
@export var max_slabs := 2
@export var lifetime := 8.0
## AP spent to make one.
@export var cost := 12.0
## AP per second while holding the shape.
@export var shaping_drain := 0.8
@export var tint := Color(0.88, 0.93, 1.0)
@export_group("Look")
@export var pose_rate := 10.0
## Seconds of the push that sets the slab after release.
@export var set_time := 0.45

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


func _ready() -> void:
	_overlay = _pose_layer
	_preview_material = ShaderMaterial.new()
	_preview_material.shader = PREVIEW_SHADER
	_preview_material.set_shader_parameter("tint", tint)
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


func technique_name() -> String:
	return "Condensed Slab"


func status_text() -> String:
	var standing := _live_slabs()
	if _shaping:
		if not _plan.get("valid", false):
			return "No room there: aim elsewhere"
		if nen.aura.reserve < cost:
			return "Not enough aura to condense it (%d AP)" % int(cost)
		return "Shaping a %s: release to condense (%d AP)" % [_kind_name(_plan.kind), int(cost)]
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
	if not _plan.get("valid", false) or _shape_time < min_shape_time:
		_last_result = ""
		return
	if nen.aura.reserve < cost:
		_last_result = " (not enough aura)"
		return
	nen.aura.spend(cost)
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


func is_shaping() -> bool:
	return _shaping


## What would be made if V were released now: {kind, size, xform, offset, valid}.
func plan() -> Dictionary:
	return _plan


# --- Placement -------------------------------------------------------------------

## Size scales with power: a weak conjurer makes smaller things.
func _scale() -> float:
	return 0.55 + 0.45 * power()


func _plan_slab() -> Dictionary:
	var chest := player.global_position + Vector3.UP * CHEST_HEIGHT
	var origin := chest
	var aim := player.visual.global_basis.z
	var camera := get_viewport().get_camera_3d()
	if camera:
		var centre := get_viewport().get_visible_rect().size * 0.5
		origin = camera.project_ray_origin(centre)
		aim = camera.project_ray_normal(centre)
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
	var slab := ConjuredSlab.new()
	slab.tint = tint
	slab.setup(p.kind, p.size, p.xform, p.offset, lifetime * (0.6 + 0.4 * power()))
	get_tree().current_scene.add_child(slab)
	_slabs.append(slab)
	var live := slabs()
	while live.size() > max_slabs:
		live.pop_front().dissolve()
	player.camera_rig.add_trauma(0.08)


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
		var can_make: bool = _plan.valid and nen.aura.reserve >= cost
		_preview_material.set_shader_parameter("valid", 1.0 if can_make else 0.0)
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
