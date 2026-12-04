class_name NetWorldState
extends RefCounted
## The shared world as the host sends it (NetWorld, ~10 Hz, unreliable):
## the training dummies' state (health, guarded region, down, sparring phase
## and arm, arm swings, rest pose; TrainingDummy.net_state) and the loose
## props that moved (position and rotation). Pure data: encode/decode are
## unit-tested. Dummies and props are named by their index in the scene's
## sorted lists (NetWorld), the same on every machine.

const FORMAT := 1
const DUMMY_SIZE := 9
const PROP_SIZE := 15
## Positions: 5 mm steps, +-163 m.
const POS_SCALE := 200.0

## Host clock (Net.clock_ms) when taken.
var time_ms := 0.0
## [index, PackedFloat32Array (TrainingDummy.net_state layout)]
var dummies: Array = []
## [index, Vector3 position, Quaternion rotation]
var props: Array = []


func add_dummy(index: int, state: PackedFloat32Array) -> void:
	dummies.append([index, state])


func add_prop(index: int, position: Vector3, rotation: Quaternion) -> void:
	props.append([index, position, rotation])


func encode() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(FORMAT)
	b.put_u32(int(time_ms) & 0xFFFFFFFF)
	b.put_u8(mini(dummies.size(), 255))
	for i in mini(dummies.size(), 255):
		var entry: Array = dummies[i]
		var s: PackedFloat32Array = entry[1]
		b.put_u8(clampi(entry[0], 0, 255))
		b.put_u8(clampi(roundi(s[0] * 255.0), 0, 255))
		b.put_8(clampi(roundi(s[1]), -1, 126))
		var flags := (1 if s[2] > 0.5 else 0) | (clampi(roundi(s[3]), 0, 7) << 1) | (clampi(roundi(s[4]), 0, 1) << 4)
		b.put_u8(flags)
		b.put_8(_q8(s[5], 50.0))
		b.put_8(_q8(s[6], 50.0))
		b.put_8(_q8(s[7], 300.0))
		b.put_8(_q8(s[8], 300.0))
		b.put_8(_q8(s[9], 120.0))
	b.put_u8(mini(props.size(), 255))
	for i in mini(props.size(), 255):
		var entry: Array = props[i]
		var p: Vector3 = entry[1]
		var q: Quaternion = (entry[2] as Quaternion).normalized()
		if q.w < 0.0:
			q = -q # Same rotation; keeps w positive.
		b.put_u8(clampi(entry[0], 0, 255))
		for k in 3:
			b.put_16(clampi(roundi(p[k] * POS_SCALE), -32767, 32767))
		for v: float in [q.x, q.y, q.z, q.w]:
			b.put_16(clampi(roundi(v * 32767.0), -32767, 32767))
	return b.data_array


## Null if `bytes` isn't a world state of this format.
static func decode(bytes: PackedByteArray) -> NetWorldState:
	if bytes.size() < 7 or bytes[0] != FORMAT:
		return null
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	b.seek(1)
	var w := NetWorldState.new()
	w.time_ms = float(b.get_u32())
	var dummy_count := b.get_u8()
	if bytes.size() < 7 + dummy_count * DUMMY_SIZE:
		return null
	for i in dummy_count:
		var index := b.get_u8()
		var s := PackedFloat32Array()
		s.resize(10)
		s[0] = b.get_u8() / 255.0
		s[1] = b.get_8()
		var flags := b.get_u8()
		s[2] = 1.0 if flags & 1 else 0.0
		s[3] = (flags >> 1) & 7
		s[4] = (flags >> 4) & 1
		s[5] = b.get_8() / 50.0
		s[6] = b.get_8() / 50.0
		s[7] = b.get_8() / 300.0
		s[8] = b.get_8() / 300.0
		s[9] = b.get_8() / 120.0
		w.dummies.append([index, s])
	var prop_count := b.get_u8()
	if bytes.size() != 7 + dummy_count * DUMMY_SIZE + prop_count * PROP_SIZE:
		return null
	for i in prop_count:
		var index := b.get_u8()
		var p := Vector3(b.get_16(), b.get_16(), b.get_16()) / POS_SCALE
		var q := Quaternion(b.get_16() / 32767.0, b.get_16() / 32767.0, b.get_16() / 32767.0, b.get_16() / 32767.0)
		w.props.append([index, p, q.normalized() if q.length_squared() > 0.01 else Quaternion.IDENTITY])
	return w


static func _q8(v: float, scale: float) -> int:
	return clampi(roundi(v * scale), -127, 127)
