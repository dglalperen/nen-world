class_name NetEffect
extends RefCounted
## A composed Hatsu reaching something another machine owns, as sent over
## the network (NetHatsu): which move of the caster's design, how strong each
## of its parts is for the caster right now, and the contact itself. The
## receiver rebuilds the HatsuContact on its own body and applies the move's
## effects there (HatsuEffects), so damage, binds, drains and the rest land
## on the real thing. Pure data: encode/decode are unit-tested.
##
## Points, directions and normals travel in the target's frame (a player's
## feet and facing; a dummy's or prop's position), like NetHit.
##
## Potencies go as a list in a fixed order: carrier, property, trigger, then
## one per effect of the move in the move's order (HatsuParts.move_potencies).

const FORMAT := 1
const MAX_POTENCIES := 16
const HEADER_SIZE := 23

## Index of the move in the caster's design, and the design's key (the
## caster's profile names it), so a stale design is never applied.
var move_index := 0
var design_key := 0
var point := Vector3.ZERO
var direction := Vector3.FORWARD
var normal := Vector3.UP
var strength := 1.0
var dwell := 0.0
var first := true
var potencies := PackedFloat32Array()


## A design's key: a hash over its moves (what effects index into) and its
## colours, sent in the caster's profile and with every effect. Puppets
## rebuild a design only when the key changes, so a change of colour alone
## must change it too (else other players kept the old colour).
static func design_key_of(design_data: Dictionary) -> int:
	return hash(var_to_str([design_data.get("moves", []), design_data.get("color", ""),
		design_data.get("move_tints", [])])) & 0x7FFFFFFF


## The potencies of `move` from a move_potencies() dictionary, as a list.
static func pack_potencies(move: Dictionary, potencies_: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for key: StringName in [&"carrier", &"property", &"trigger"]:
		out.append(float(potencies_.get(key, 1.0)))
	for e in HatsuParts.effects_of(move):
		if out.size() >= MAX_POTENCIES:
			break
		out.append(float(potencies_.get(StringName(e.get("id", &"")), 1.0)))
	return out


## The list back into a dictionary for `move`.
static func unpack_potencies(move: Dictionary, list: PackedFloat32Array) -> Dictionary:
	var out := {}
	var keys: Array[StringName] = [&"carrier", &"property", &"trigger"]
	for e in HatsuParts.effects_of(move):
		keys.append(StringName(e.get("id", &"")))
	for i in mini(keys.size(), list.size()):
		out[keys[i]] = list[i]
	return out


static func from_contact(contact: HatsuContact, index: int, key: int, frame: Transform3D,
		potencies_: Dictionary) -> NetEffect:
	var e := NetEffect.new()
	e.move_index = index
	e.design_key = key
	var inv := frame.affine_inverse()
	e.point = inv * contact.point
	e.direction = _unit(inv.basis * contact.direction, Vector3.FORWARD)
	e.normal = _unit(inv.basis * contact.normal, Vector3.UP)
	e.strength = contact.strength
	e.dwell = contact.dwell
	e.first = contact.first
	e.potencies = pack_potencies(contact.move, potencies_)
	return e


## The contact on `target` (whose frame is `frame`) from `caster`, for `move`.
func to_contact(target: Node3D, caster: Node3D, frame: Transform3D, move: Dictionary) -> HatsuContact:
	var c := HatsuContact.new()
	c.target = target
	c.caster = caster
	c.point = frame * point
	c.direction = _unit(frame.basis * direction, Vector3.FORWARD)
	c.normal = _unit(frame.basis * normal, Vector3.UP)
	c.strength = strength
	c.dwell = dwell
	c.first = first
	c.move = move
	c.potency = potencies[0] if not potencies.is_empty() else 1.0
	return c


func encode() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(FORMAT)
	b.put_u8(clampi(move_index, 0, 255))
	b.put_u32(design_key & 0xFFFFFFFF)
	for i in 3:
		b.put_16(clampi(roundi(point[i] * 1000.0), -32767, 32767))
	for v: Vector3 in [direction, normal]:
		for i in 3:
			b.put_8(clampi(roundi(v[i] * 127.0), -127, 127))
	b.put_u8(clampi(roundi(strength / 1.5 * 255.0), 0, 255))
	b.put_u16(clampi(roundi(dwell * 1000.0), 0, 65535))
	b.put_u8(1 if first else 0)
	var count := mini(potencies.size(), MAX_POTENCIES)
	b.put_u8(count)
	for i in count:
		b.put_u16(clampi(roundi(potencies[i] * 10000.0), 0, 65535))
	return b.data_array


## Null if `bytes` isn't an effect message.
static func decode(bytes: PackedByteArray) -> NetEffect:
	if bytes.size() < HEADER_SIZE or bytes[0] != FORMAT:
		return null
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	b.seek(1)
	var e := NetEffect.new()
	e.move_index = b.get_u8()
	e.design_key = b.get_u32()
	e.point = Vector3(b.get_16(), b.get_16(), b.get_16()) / 1000.0
	e.direction = _unit(Vector3(b.get_8(), b.get_8(), b.get_8()) / 127.0, Vector3.FORWARD)
	e.normal = _unit(Vector3(b.get_8(), b.get_8(), b.get_8()) / 127.0, Vector3.UP)
	e.strength = b.get_u8() / 255.0 * 1.5
	e.dwell = b.get_u16() / 1000.0
	e.first = b.get_u8() != 0
	var count := b.get_u8()
	if count > MAX_POTENCIES or bytes.size() != HEADER_SIZE + count * 2:
		return null
	for i in count:
		e.potencies.append(b.get_u16() / 10000.0)
	return e


static func _unit(v: Vector3, fallback: Vector3) -> Vector3:
	return v.normalized() if v.length_squared() > 1e-4 else fallback
