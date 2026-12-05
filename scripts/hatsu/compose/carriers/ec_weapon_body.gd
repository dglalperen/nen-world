class_name ConjuredWeapon
extends HeldObject
## A weapon of condensed aura for the weapon carrier: a blade, a staff or a
## hammer-like maul. It is a HeldObject, so the hands carry it in the right
## fist and PlayerCombat swings it like a stave (its reach, its sweep); a
## throw throws it. Conjured, it never snaps, and it condenses out of smoke
## in the hand (`condense` 0 -> 1) and dissolves back the same way.

## A thrown weapon struck `target` (the carrier reaches it).
signal thrown_hit(target: Node3D, point: Vector3, direction: Vector3)

enum Shape { BLADE, STAFF, HAMMER }

const SHADER := preload("res://shaders/hatsu_conjuration_slab.gdshader")

var shape := Shape.BLADE
## Overall size (length scale).
var size_scale := 1.0
## The weapon's colour (HatsuTint): set by the weapon carrier before it is
## added (its aura_tint()); every part condenses in it.
var tint := Color(0.88, 0.93, 1.0)
var property: StringName = &"plain"
## 0..1 how solid it is (drives every part's material).
var condense := 0.0:
	set(value):
		condense = clampf(value, 0.0, 1.0)
		for m in _materials:
			m.set_shader_parameter("condense", condense)
## 0..1 how far it has grown out of the fist: it extends from the grip
## (the blade or shaft running out of the hand), not from its tip.
var grow := 1.0:
	set(value):
		grow = clampf(value, 0.0, 1.0)
		_apply_grow()
var flash := 0.0:
	set(value):
		flash = clampf(value, 0.0, 1.0)
		for m in _materials:
			m.set_shader_parameter("flash", flash)

var _materials: Array[ShaderMaterial] = []
## The parts, under the model, so they can grow about the grip.
var _form: Node3D


func _build() -> void:
	kind = Kind.STICK
	model = Node3D.new()
	model.name = "Model"
	add_child(model)
	_form = Node3D.new()
	_form.name = "Form"
	model.add_child(_form)
	var s := size_scale
	var collision := CollisionShape3D.new()
	var capsule := CylinderShape3D.new()
	match shape:
		Shape.BLADE:
			length = 1.0 * s
			radius = 0.026
			mass = 0.9
			hardness = 1.6
			toughness = 99.0
			damage_scale = 0.55
			grip_point = Vector3(0, 0.1 * s, 0)
			_blade(s)
		Shape.STAFF:
			length = 1.75 * s
			radius = 0.022
			mass = 1.1
			hardness = 1.3
			toughness = 99.0
			damage_scale = 0.5
			grip_point = Vector3(0, 0.55 * s, 0)
			_staff(s)
		Shape.HAMMER:
			length = 1.05 * s
			radius = 0.05
			mass = 2.4
			hardness = 2.0
			toughness = 99.0
			damage_scale = 0.7
			grip_point = Vector3(0, 0.12 * s, 0)
			_hammer(s)
	grip_axis = Vector3.UP
	set_meta(&"surface", "stone")
	capsule.radius = maxf(radius, 0.03)
	capsule.height = length
	collision.shape = capsule
	collision.position = Vector3.UP * length * 0.5
	add_child(collision)
	angular_damp = 0.8
	if property != &"plain":
		for m in _materials:
			HatsuProperty.dress(m, property, tint)
		HatsuProperty.make_detail(_form, property, length * 0.4, tint)
	_apply_grow()


func _apply_grow() -> void:
	if _form == null:
		return
	var k := maxf(grow, 0.02)
	var w := lerpf(0.55, 1.0, sqrt(k))
	var stretch := Basis.from_scale(Vector3(w, k, w))
	_form.transform = Transform3D(stretch, grip_point - stretch * grip_point)


## Conjured: it never breaks; a blow that would snap a stave only flares it.
func take_impact(_target_hardness: float, _force: float, _at: Vector3, _direction: Vector3) -> bool:
	flash = 1.0
	return false


func _on_body_entered(body: Node) -> void:
	var thrown := _thrown and not held
	var flight := _flight_velocity if _flight_velocity.length() > linear_velocity.length() else linear_velocity
	var key := body.get_instance_id()
	var fresh := not _hit_ids.has(key)
	super(body)
	if thrown and fresh and flight.length() >= 3.0:
		var target := _target_of(body) as Node3D
		if target == null and body is RigidBody3D:
			target = body as Node3D
		if target:
			thrown_hit.emit(target, global_position, flight.normalized())


func _physics_process(delta: float) -> void:
	super(delta)
	if flash > 0.0:
		flash = maxf(0.0, flash - delta * 3.0)


func _part(mesh: Mesh, at: Vector3, box: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("size", box)
	material.set_shader_parameter("tint", tint)
	material.set_shader_parameter("condense", condense)
	material.set_shader_parameter("glow", 0.8)
	material.set_shader_parameter("seed", randf() * 10.0)
	_materials.append(material)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	mi.rotation_degrees = rot
	_form.add_child(mi)
	return mi


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _rod(r_top: float, r_bottom: float, height: float, segments := 10) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_top
	mesh.bottom_radius = r_bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return mesh


## A straight single-edged blade: a wrapped grip, a squared guard, a long
## flat blade that narrows to an angled point.
func _blade(s: float) -> void:
	var grip_len := 0.2 * s
	_part(_rod(0.016, 0.018, grip_len), Vector3.UP * grip_len * 0.5, Vector3(0.04, grip_len, 0.04))
	_part(_box(Vector3(0.12, 0.022, 0.04) * Vector3(s, 1, 1)), Vector3.UP * (grip_len + 0.011), Vector3(0.12 * s, 0.022, 0.04))
	var blade_len := 0.66 * s
	var blade := Vector3(0.052 * s, blade_len, 0.009)
	_part(_box(blade), Vector3.UP * (grip_len + 0.022 + blade_len * 0.5), blade)
	var tip := PrismMesh.new()
	tip.size = Vector3(0.052 * s, 0.12 * s, 0.009)
	tip.left_to_right = 0.0
	_part(tip, Vector3.UP * (grip_len + 0.022 + blade_len + 0.06 * s), Vector3(0.052 * s, 0.12 * s, 0.009))
	_part(_rod(0.02, 0.02, 0.03), Vector3.ZERO, Vector3(0.04, 0.03, 0.04))


## A plain long staff, banded near both ends.
func _staff(s: float) -> void:
	var len := 1.75 * s
	_part(_rod(0.019, 0.021, len, 12), Vector3.UP * len * 0.5, Vector3(0.042, len, 0.042))
	for y: float in [0.05, 0.12, len - 0.12, len - 0.05]:
		_part(_rod(0.026, 0.026, 0.025, 12), Vector3.UP * y, Vector3(0.052, 0.025, 0.052))


## A maul: a long handle and a heavy squared head.
func _hammer(s: float) -> void:
	var handle := 0.86 * s
	_part(_rod(0.02, 0.023, handle), Vector3.UP * handle * 0.5, Vector3(0.046, handle, 0.046))
	var head := Vector3(0.3, 0.14, 0.14) * s
	_part(_box(head), Vector3.UP * (handle + head.y * 0.5 - 0.02), head)
	_part(_rod(0.03, 0.03, 0.04), Vector3.UP * 0.02, Vector3(0.06, 0.04, 0.06))
