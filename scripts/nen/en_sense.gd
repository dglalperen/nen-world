class_name EnSense
extends Node3D
## En: the shroud spread into a sphere, and everything it touches is felt.
##
## Visual: a mostly transparent sphere of radius `flow.en_radius` around the
## body (shaders/en_field.gdshader): faint rising smoke, ripples climbing
## outward, a thin edge, a bright wavefront while it grows, and a soft glow
## where it passes through the ground, walls and objects.
##
## Sensing: every `sense_interval` seconds, physics bodies inside the sphere
## are queried. Each body is resolved to its owner: the nearest ancestor in
## group "nen_user" if there is one, otherwise a moving body (RigidBody3D,
## CharacterBody3D, AnimatableBody3D) itself; static level geometry is not
## reported. A newly felt owner gets a ping (an expanding ring drawn through
## walls) and keeps a faint marker while it stays inside; Nen users get a
## stronger, beating marker.
##
## Read by the HUD: `radius`, `detected`, and the `sensed` signal. The node is
## in group "en_sense".
##
## Proficiency: a novice's sphere (stats.en_steadiness below 1) can't be held
## round. Its edge wavers and breathes, a little lopsided, and it flickers
## at the rim; a master's is still. Contacts are reported to the NenController
## (sensing trains En).

signal sensed(node: Node3D)

const FIELD_SHADER := preload("res://shaders/en_field.gdshader")
const PING_SHADER := preload("res://shaders/en_ping.gdshader")
const NEN_USER_GROUP := "nen_user"

## Set by AuraVisual before add_child.
var visual: AuraVisual

## Current En radius (m); 0 when En is not spread.
var radius := 0.0
## Owners felt inside the sphere right now.
var detected: Array[Node3D] = []

@export var center_height := 0.95
@export var sense_interval := 0.15
## Below this radius nothing is sensed (the shroud hasn't left the body yet).
@export var min_sense_radius := 0.4
@export var max_results := 128
@export_group("Markers")
## Seconds of the first-contact ring for an object / a Nen user.
@export var ping_time := 0.75
@export var nen_user_ping_time := 1.1
## Marker size relative to the owner's bounding radius, and limits (m).
@export var marker_scale := 1.7
@export var marker_size_limits := Vector2(0.55, 2.2)

var _sphere: MeshInstance3D
var _field_material: ShaderMaterial
var _ping_material: ShaderMaterial
var _ping_quad: QuadMesh
var _sense_timer := 0.0
var _last_radius := 0.0
var _growth := 0.0
var _wobble := 0.0
## Static colliders known not to be worth feeling (RID -> true), kept out of
## the query.
var _ignored := {}
const MAX_PASSES := 6
var _query_shape := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()
## Owner instance id -> {node, mesh, center (owner-local), size, kind, ping, presence, inside}.
var _markers := {}
var _pool: Array[MeshInstance3D] = []


func _ready() -> void:
	add_to_group("en_sense")
	_query.shape = _query_shape
	_query.exclude = [visual.player.get_rid()]
	_build()


func _physics_process(delta: float) -> void:
	radius = visual.nen.flow.en_radius
	if radius < min_sense_radius:
		if not detected.is_empty():
			_sense([])
		_sense_timer = 0.0
		return
	_sense_timer -= delta
	if _sense_timer > 0.0:
		return
	_sense_timer = sense_interval
	_query_shape.radius = radius
	_query.transform = Transform3D(Basis.IDENTITY, center())
	var owners: Array[Node3D] = []
	# Static level geometry (ground, trees, walls) is never felt, but a wide
	# sphere touches thousands of it and would crowd everything else out of
	# the results. Each piece found is excluded from later queries; while a
	# query comes back full, it is asked again without what it just found.
	var space := visual.player.get_world_3d().direct_space_state
	for pass_index in MAX_PASSES:
		var hits := space.intersect_shape(_query, max_results)
		var ignored_more := false
		for hit in hits:
			var collider := hit.collider as Node
			var owner_node := _owner_of(collider)
			if owner_node:
				if not owners.has(owner_node):
					owners.append(owner_node)
			elif collider is StaticBody3D and not _ignored.has(hit.rid):
				_ignored[hit.rid] = true
				ignored_more = true
		if ignored_more:
			_query.exclude = [visual.player.get_rid()] + _ignored.keys()
		if hits.size() < max_results or not ignored_more:
			break
	_sense(owners)


func _process(delta: float) -> void:
	var r := visual.nen.flow.en_radius
	var speed := (r - _last_radius) / maxf(delta, 0.0001)
	_last_radius = r
	var expand_rate := visual.nen.aura.stats.en_expand_rate
	_growth = lerpf(_growth, clampf(speed / expand_rate, 0.0, 1.0), 1.0 - exp(-12.0 * delta))

	_sphere.visible = r > 0.05
	if _sphere.visible:
		_sphere.global_position = center()
		_sphere.scale = Vector3.ONE * r
		var unsteady := 1.0 - visual.nen.aura.stats.en_steadiness
		if unsteady > 0.0:
			# A novice's sphere won't stay round: it breathes and leans.
			_wobble += delta
			var w := _wobble
			var breathe := sin(w * 3.1) * 0.6 + sin(w * 7.7 + 1.3) * 0.4
			_sphere.scale = Vector3(
				1.0 + unsteady * 0.07 * sin(w * 2.3 + 0.4),
				1.0 + unsteady * 0.09 * sin(w * 1.7 + 2.0),
				1.0 + unsteady * 0.07 * sin(w * 2.9 + 4.1)) * r * (1.0 + unsteady * 0.05 * breathe)
		# Fade in as it leaves the body; the body's own shroud covers small radii.
		var hold := 1.0 - unsteady * 0.35 * (0.5 + 0.5 * sin(_wobble * 11.0) * sin(_wobble * 4.3))
		# Hidden with In, the sphere shows only as far as Gyo reads it.
		var seen := lerpf(0.12, 1.0, visual.en_visibility)
		_field_material.set_shader_parameter("strength", smoothstep(0.3, 1.6, r) * hold * seen)
		_field_material.set_shader_parameter("growth", _growth)
		_field_material.set_shader_parameter("radius", r)

	_update_markers(delta)


## Centre of the sphere: the body's middle.
func center() -> Vector3:
	return visual.player.global_position + Vector3.UP * center_height


## The thing a collider belongs to, or null if it isn't worth sensing.
func _owner_of(collider: Node) -> Node3D:
	if collider == null or collider == visual.player or visual.player.is_ancestor_of(collider):
		return null
	var node := collider
	while node:
		if node.is_in_group(NEN_USER_GROUP) and node is Node3D:
			return node
		node = node.get_parent()
	if collider is RigidBody3D or collider is CharacterBody3D or collider is AnimatableBody3D:
		return collider
	return null


## Updates `detected` from this tick's owners; pings the new ones.
func _sense(owners: Array[Node3D]) -> void:
	for node in owners:
		var key := node.get_instance_id()
		var marker: Dictionary = _markers.get(key, {})
		var is_new := not detected.has(node)
		if marker.is_empty():
			marker = _new_marker(node)
			_markers[key] = marker
		marker.inside = true
		if is_new:
			marker.ping = 0.0
			sensed.emit(node)
			if visual.nen.has_method("report_en_contact"):
				visual.nen.report_en_contact(node)
	for node in detected:
		if not is_instance_valid(node) or not owners.has(node):
			var key := node.get_instance_id() if is_instance_valid(node) else -1
			if _markers.has(key):
				_markers[key].inside = false
	detected = owners
	visual.nen.en_contacts = owners.size()


func _update_markers(delta: float) -> void:
	for key: int in _markers.keys():
		var marker: Dictionary = _markers[key]
		var node: Node3D = marker.node
		if not is_instance_valid(node):
			_release_marker(key)
			continue
		var duration: float = nen_user_ping_time if marker.kind > 0.5 else ping_time
		marker.ping = minf(1.0, marker.ping + delta / duration)
		var target := 1.0 if marker.inside else 0.0
		marker.presence = move_toward(marker.presence, target, delta * (3.0 if marker.inside else 2.0))
		if not marker.inside and marker.presence <= 0.0 and marker.ping >= 1.0:
			_release_marker(key)
			continue
		var mesh: MeshInstance3D = marker.mesh
		mesh.global_position = node.global_transform * (marker.center as Vector3)
		mesh.scale = Vector3.ONE * float(marker.size)
		mesh.set_instance_shader_parameter("ping", marker.ping)
		mesh.set_instance_shader_parameter("presence", marker.presence)
		mesh.set_instance_shader_parameter("kind", marker.kind)


func _new_marker(node: Node3D) -> Dictionary:
	var bounds := _bounds_of(node)
	var kind := 1.0 if node.is_in_group(NEN_USER_GROUP) else 0.0
	var size := clampf(bounds.size.length() * 0.5 * marker_scale, marker_size_limits.x, marker_size_limits.y)
	if kind > 0.5:
		size = clampf(size * 1.25, marker_size_limits.x * 1.4, marker_size_limits.y)
	var mesh: MeshInstance3D = _pool.pop_back() if not _pool.is_empty() else _make_marker_mesh()
	mesh.visible = true
	return {
		"node": node, "mesh": mesh, "kind": kind, "size": size,
		"center": node.global_transform.affine_inverse() * bounds.get_center(),
		"ping": 0.0, "presence": 0.0, "inside": true,
	}


func _release_marker(key: int) -> void:
	var mesh: MeshInstance3D = _markers[key].mesh
	mesh.visible = false
	_pool.append(mesh)
	_markers.erase(key)


## World-space bounds of everything visible under `node` (falls back to a
## half-metre box at its origin).
func _bounds_of(node: Node3D) -> AABB:
	var bounds := AABB()
	var found := false
	var items: Array = node.find_children("*", "VisualInstance3D", true, false)
	if node is VisualInstance3D:
		items.append(node)
	for item: VisualInstance3D in items:
		var box := item.global_transform * item.get_aabb()
		bounds = box if not found else bounds.merge(box)
		found = true
	if not found:
		return AABB(node.global_position - Vector3.ONE * 0.25, Vector3.ONE * 0.5)
	return bounds


# --- Construction -----------------------------------------------------------

func _build() -> void:
	_field_material = ShaderMaterial.new()
	_field_material.shader = FIELD_SHADER
	_field_material.set_shader_parameter("color", visual.aura_color)
	_field_material.set_shader_parameter("noise_tex", visual.noise)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 96
	sphere.rings = 48
	_sphere = MeshInstance3D.new()
	_sphere.name = "EnField"
	_sphere.mesh = sphere
	_sphere.material_override = _field_material
	_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sphere.top_level = true
	_sphere.visible = false
	add_child(_sphere)

	_ping_material = ShaderMaterial.new()
	_ping_material.shader = PING_SHADER
	_ping_material.set_shader_parameter("color", visual.aura_color)
	# Markers are drawn after (on top of) every other transparent surface.
	_ping_material.render_priority = 10
	_ping_quad = QuadMesh.new()
	_ping_quad.size = Vector2.ONE


func _make_marker_mesh() -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = _ping_quad
	mesh.material_override = _ping_material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.top_level = true
	add_child(mesh)
	return mesh
