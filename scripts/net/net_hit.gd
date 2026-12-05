class_name NetHit
extends RefCounted
## A blow crossing the network, and what came of it. Pure data (tests run
## headless): encode/decode pack it into a few dozen bytes.
##
## Points and directions travel in the struck body's own frame (its feet and
## facing): the attacker saw the defender ~100 ms in the past, so the spot it
## hit on the body (head, guarded forearm, leg) and the side it came from are
## what count, not where in the world the body has moved since.
##
## Hit (attacker -> defender): what Strike carries (damage at Ten vs Ten, the
## fist's density, strength, Ko charge, impulse, point, direction, the move).
## Result (defender -> everyone): damage, verdict, blocked, region, point.
##
## Format 2 (round 6) adds what the attacker's machine decided about the
## blow that the move alone can't say: its guard wear (a charged heavy
## breaks guards), its knockback (Ko, Ren, charge, momentum, launches and
## juggle pops all change it; body frame), and flags: launch, counter (after
## a parry), counter-hit (into a windup), flying; the juggle count, Ren
## power and heavy charge.

const FORMAT := 2
const RESULT_FORMAT := 2
const HIT_SIZE := 39
const F_LAUNCH := 1
const F_COUNTER := 2
const F_COUNTER_HIT := 4
const F_FLYING := 8
const RESULT_SIZE := 18

var base_damage := 0.0
var attacker_density := 1.0
var strength := 1.0
var ko_charge := 0.0
var impulse := 0.0
## In the struck body's frame (see the header).
var point := Vector3.ZERO
var direction := Vector3.FORWARD
## StrikeMove.Kind, or -1 for blows that aren't a strike move (shots, counters).
var move_kind := -1
## Caption under the damage number ("AURA SHOT", "COUNTER"; may be empty).
var caption := ""
## Format 2: Strike.guard_wear, Strike.knockback (body frame), the flags
## above, Strike.juggle_count, Strike.ren, Strike.charge.
var guard_wear := 0.15
var knockback := Vector3.ZERO
var launch := false
var counter := false
var counter_hit := false
var flying := false
var juggle_count := 0
var ren := 0.0
var charge := 0.0


## The body frame of a player: feet and facing (the model faces +Z).
static func frame_of(position: Vector3, facing: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, facing), position)


static func from_strike(strike: Strike, frame: Transform3D) -> NetHit:
	var h := NetHit.new()
	h.base_damage = strike.base_damage
	h.attacker_density = strike.attacker_density
	h.strength = strike.strength
	h.ko_charge = strike.ko_charge
	h.impulse = strike.impulse
	h.point = frame.affine_inverse() * strike.point
	var d := frame.basis.inverse() * strike.direction
	h.direction = d.normalized() if d.length_squared() > 1e-6 else Vector3.FORWARD
	h.move_kind = strike.move.kind if strike.move else -1
	h.caption = strike.caption
	h.guard_wear = strike.guard_wear
	h.knockback = frame.basis.inverse() * strike.knockback
	h.launch = strike.launch
	h.counter = strike.counter
	h.counter_hit = strike.counter_hit
	h.flying = strike.flying
	h.juggle_count = strike.juggle_count
	h.ren = strike.ren
	h.charge = strike.charge
	return h


## The blow as a Strike on the body whose frame is `frame`.
func to_strike(frame: Transform3D, attacker: Node3D) -> Strike:
	var s := Strike.new()
	s.attacker = attacker
	s.base_damage = base_damage
	s.attacker_density = attacker_density
	s.strength = strength
	s.ko_charge = ko_charge
	s.impulse = impulse
	s.point = frame * point
	s.direction = (frame.basis * direction).normalized()
	s.caption = caption if caption != "" or ko_charge <= 0.0 else "KO"
	s.guard_wear = guard_wear
	s.knockback = frame.basis * knockback
	s.launch = launch
	s.counter = counter
	s.counter_hit = counter_hit
	s.flying = flying
	s.juggle_count = juggle_count
	s.ren = ren
	s.charge = charge
	return s


func encode() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(FORMAT)
	b.put_float(base_damage)
	b.put_float(attacker_density)
	b.put_float(strength)
	b.put_u8(clampi(roundi(ko_charge * 255.0), 0, 255))
	b.put_float(impulse)
	_put_point(b, point)
	_put_dir(b, direction)
	b.put_8(clampi(move_kind, -1, 126))
	b.put_u8(clampi(roundi(guard_wear * 50.0), 0, 255))
	for i in 3:
		b.put_16(clampi(roundi(knockback[i] * 100.0), -32767, 32767))
	var flags := (F_LAUNCH if launch else 0) | (F_COUNTER if counter else 0) \
		| (F_COUNTER_HIT if counter_hit else 0) | (F_FLYING if flying else 0)
	b.put_u8(flags)
	b.put_u8(clampi(juggle_count, 0, 255))
	b.put_u8(clampi(roundi(ren * 255.0), 0, 255))
	b.put_u8(clampi(roundi(charge * 255.0), 0, 255))
	return b.data_array


## Null if `bytes` isn't a hit.
static func decode(bytes: PackedByteArray, caption_: String = "") -> NetHit:
	if bytes.size() != HIT_SIZE or bytes[0] != FORMAT:
		return null
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	b.seek(1)
	var h := NetHit.new()
	h.base_damage = _finite(b.get_float(), 0.0, 1000.0)
	h.attacker_density = _finite(b.get_float(), 0.0, 100.0)
	h.strength = _finite(b.get_float(), 0.0, 100.0)
	h.ko_charge = b.get_u8() / 255.0
	h.impulse = _finite(b.get_float(), 0.0, 5000.0)
	h.point = _get_point(b)
	h.direction = _get_dir(b)
	h.move_kind = b.get_8()
	h.caption = caption_.substr(0, 32)
	h.guard_wear = b.get_u8() / 50.0
	h.knockback = Vector3(b.get_16(), b.get_16(), b.get_16()) / 100.0
	var flags := b.get_u8()
	h.launch = (flags & F_LAUNCH) != 0
	h.counter = (flags & F_COUNTER) != 0
	h.counter_hit = (flags & F_COUNTER_HIT) != 0
	h.flying = (flags & F_FLYING) != 0
	h.juggle_count = mini(b.get_u8(), 16)
	h.ren = b.get_u8() / 255.0
	h.charge = b.get_u8() / 255.0
	return h


## What a blow did: a DamageModel.Result and where it landed (body frame).
static func encode_result(result: DamageModel.Result, point_: Vector3, ko: bool) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(RESULT_FORMAT)
	b.put_float(result.damage)
	b.put_float(result.ratio)
	b.put_u8(clampi(result.verdict, 0, 255))
	b.put_u8((1 if result.blocked else 0) | (2 if ko else 0))
	b.put_8(clampi(result.region, -1, 126))
	_put_point(b, point_)
	return b.data_array


## [DamageModel.Result, point (body frame), ko] or [] if not a result.
static func decode_result(bytes: PackedByteArray) -> Array:
	if bytes.size() != RESULT_SIZE or bytes[0] != RESULT_FORMAT:
		return []
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	b.seek(1)
	var r := DamageModel.Result.new()
	r.damage = _finite(b.get_float(), 0.0, 10000.0)
	r.ratio = _finite(b.get_float(), 0.0, 1000.0)
	r.verdict = mini(b.get_u8(), DamageModel.Verdict.REINFORCED) as DamageModel.Verdict
	var flags := b.get_u8()
	r.blocked = (flags & 1) != 0
	r.region = b.get_8()
	var p := _get_point(b)
	return [r, p, (flags & 2) != 0]


static func _put_point(b: StreamPeerBuffer, p: Vector3) -> void:
	for i in 3:
		b.put_16(clampi(roundi(p[i] * 1000.0), -32767, 32767))


static func _get_point(b: StreamPeerBuffer) -> Vector3:
	return Vector3(b.get_16(), b.get_16(), b.get_16()) / 1000.0


static func _put_dir(b: StreamPeerBuffer, d: Vector3) -> void:
	for i in 3:
		b.put_8(clampi(roundi(d[i] * 127.0), -127, 127))


static func _get_dir(b: StreamPeerBuffer) -> Vector3:
	var d := Vector3(b.get_8(), b.get_8(), b.get_8()) / 127.0
	return d.normalized() if d.length_squared() > 1e-4 else Vector3.FORWARD


static func _finite(v: float, lo: float, hi: float) -> float:
	return clampf(v, lo, hi) if is_finite(v) else lo
