class_name NetSnapshot
extends RefCounted
## One moment of a player, as sent over the network: everything that decides
## how the body and its aura look, quantized into ~80 bytes.
##
## The body: position, velocity, facing, the lean and model offset (landing
## dip, step smoothing, a technique's body pose), floor contact, ledge state.
## The pose: the ProceduralPose targets exactly as the sender's Player and
## PlayerCombat set them (Ren stance, Zetsu, hang, fight, guard, Ko, En, Gyo)
## and the strike being thrown (kind, seconds into it, aim height). The aura:
## mode, intensity, Ren power, Ken (and how spent), exhaustion, reserve, the
## Ryu shares of every region (Gyo's eyes included), En radius, Ko charge,
## In strength. And where the player aims (the camera's centre ray), which a
## puppet's Hatsu carriers fly, sweep and open toward (format 2). The
## movement poses (ProceduralPose.NET_KEYS: landing, dodge and its
## direction, air dash, roll, knockdown fall and rise, sprint) and every
## strike kind, hook, heavy and uppercut included (format 3). The Ryu split
## (AuraFlow.bias, -1 defence .. +1 offence) as one signed byte at the end,
## so other players' Gyo can read the lean (its own delta group). Round 6:
## the combat poses (COMBAT_KEYS: charged heavy, launch tumble, tech, wall
## splat) as four 4-bit values in two bytes at the end (their own delta group; the pose smooths them, so 1/15 steps
## don't show), and F_FLYING for a sprint's flying kick. FORMAT is bumped
## with the network version at integration.
##
## Pure data (no scene types, so it tests headless): RemotePlayer.capture
## reads one from a Player, `encode` / `decode` pack it, `blend` blends two
## (SnapshotBuffer), and RemotePlayer writes one into a puppet.

## Bumped whenever the layout below changes (decode refuses other formats).
const FORMAT := 5
const SIZE := 95
const POSE_KEYS := ["ren", "tremble", "zetsu", "exhausted", "hang", "stationary",
	"fight", "guard", "ko", "ko_charge", "en", "en_open", "gyo",
	# ProceduralPose.NET_KEYS (the movement poses, all 0..1):
	"land", "dodge", "dodge_dir", "air_dash", "roll", "fall", "rise", "sprint"]
## How many POSE_KEYS come before the movement poses (their own delta group).
const BASE_POSE_KEYS := 13
## ProceduralPose combat fields carried as 4-bit values (round 6). The
## puppet derives `airborne` (a strike in the air), `flying` (the flag),
## `strike_ko` (the Ko charge riding its strike) and `ren_flare` (the event).
const COMBAT_KEYS := ["heavy_charge", "tumble", "tech", "wall_splat"]
const REGIONS := 7

const F_FLOOR := 1
const F_LEDGE_SHIFT := 1 # two bits: LedgeClimber.State
const F_OVERRIDE := 1 << 3
const F_GUARD := 1 << 4
const F_KEN := 1 << 5
const F_EXHAUSTED := 1 << 6
const F_GYO := 1 << 7
const F_EN := 1 << 8
const F_KO := 1 << 9
const F_IN := 1 << 10
const F_AVAILABLE := 1 << 11
const F_FLYING := 1 << 12

## Strike kind on the wire: 0 = none, else StrikeMove.Kind + 1.
const NO_STRIKE := -1

# --- On the wire (protocol 3) ----------------------------------------------------------
# A snapshot travels as a raw packet (SceneMultiplayer.send_bytes), not an
# RPC: [kind, sender slot, key id, ...]. Every KEY_EVERY-th one is a key
# (reliable, the whole encode() body); the others are deltas against the
# latest key (unreliable): a 16-bit mask of the groups below whose bytes
# differ from the key's, then the always-sent part (seq, time, position) and
# the changed groups. Compared on the quantized bytes, so a delta decodes to
# exactly what a full snapshot would. Deltas need only their key, never the
# delta before them: a lost one costs nothing, and keys are never lost.

const PACKET_KEY := 1
const PACKET_DELTA := 2
const KEY_EVERY := 10
const HEADER := 3
## Bytes of encode() always in a delta: seq, time, position.
const ALWAYS_FROM := 1
const ALWAYS_TO := 12
## [first, last] byte of each optional group in encode()'s layout: velocity,
## facing + lean, model offset, flags + mode, aura scalars, Ryu shares,
## Gyo / En / Ko / In / health, strike, pose, movement poses, aim, Ryu split.
const GROUPS := [[13, 18], [19, 22], [23, 28], [29, 31], [32, 39], [40, 53], [54, 60], [61, 64], [65, 77], [78, 85],
	[86, 91], [92, 92], [93, 94]]

var seq := 0
## Sender clock (Time.get_ticks_msec) when this was taken.
var time_ms := 0.0

# Body
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var facing := 0.0
var lean := Vector2.ZERO # LeanPivot rotation x (forward) and z (side)
var visual_offset := Vector3.ZERO
var on_floor := true
var ledge := 0 # LedgeClimber.State
var movement_override := false
var guarding := false

# Aura
var mode := AuraState.Mode.TEN
var intensity := 1.0
var ren_power := 0.0
var reserve := 1.0 # 0..1 of the reserve
var ken := false
var ken_fatigue := 0.0
var exhausted := false
var strain := 0.0
var technique_drain := 0.0
var available := true
var shares := PackedFloat32Array()
var gyo := false
var gyo_ramp := 0.0
var en_held := false
var en_radius := 0.0
var ko_held := false
var ko_charge := 0.0
var ko_region := AuraFlow.Region.RIGHT_ARM
var in_held := false
var in_strength := 0.0
## Ryu split (AuraFlow.bias): -1 all defence .. +1 all offence.
var bias := 0.0
var health := 1.0 # 0..1
## World point the player aims at (the screen centre's ray: what it hits, or
## far along it), sent relative to the body (+-327 m).
var aim := Vector3.ZERO

# Pose
var strike_kind := NO_STRIKE
var strike_time := 0.0
var strike_aim := 4.0
var pose := PackedFloat32Array()
## COMBAT_KEYS values (0..1) and the flying kick.
var combat_pose := PackedFloat32Array()
var flying := false


func _init() -> void:
	shares.resize(REGIONS)
	for region in REGIONS:
		shares[region] = AuraFlow.BASE_SHARE[region]
	pose.resize(POSE_KEYS.size())
	combat_pose.resize(COMBAT_KEYS.size())


func encode() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(FORMAT)
	b.put_u16(seq & 0xFFFF)
	b.put_u32(int(time_ms) & 0xFFFFFFFF)
	for i in 3:
		b.put_16(_q(position[i], 100.0))
	for i in 3:
		b.put_16(_q(velocity[i], 100.0))
	b.put_u16(int(roundf(wrapf(facing, 0.0, TAU) / TAU * 65536.0)) & 0xFFFF)
	b.put_8(clampi(roundi(lean.x * 127.0), -127, 127))
	b.put_8(clampi(roundi(lean.y * 127.0), -127, 127))
	for i in 3:
		b.put_16(_q(visual_offset[i], 1000.0))
	b.put_u16(_flags())
	b.put_u8(mode)
	b.put_u16(clampi(roundi(intensity * 1000.0), 0, 65535))
	b.put_u8(_u8(ren_power))
	b.put_u8(_u8(reserve))
	b.put_u8(_u8(ken_fatigue))
	b.put_u8(_u8(strain))
	b.put_u16(clampi(roundi(technique_drain * 100.0), 0, 65535))
	for region in REGIONS:
		b.put_u16(clampi(roundi(shares[region] * 65535.0), 0, 65535))
	b.put_u8(_u8(gyo_ramp))
	b.put_u16(clampi(roundi(en_radius * 100.0), 0, 65535))
	b.put_u8(_u8(ko_charge))
	b.put_u8(clampi(ko_region, 0, 255))
	b.put_u8(_u8(in_strength))
	b.put_u8(_u8(health))
	b.put_u8(0 if strike_kind == NO_STRIKE else strike_kind + 1)
	b.put_u16(clampi(roundi(strike_time * 1000.0), 0, 65535))
	b.put_8(clampi(roundi(strike_aim), -127, 127))
	for i in POSE_KEYS.size():
		b.put_u8(_u8(pose[i]))
	for i in 3:
		b.put_16(_q(aim[i] - position[i], 100.0))
	b.put_8(clampi(roundi(bias * 127.0), -127, 127))
	for i in range(0, COMBAT_KEYS.size(), 2):
		b.put_u8(_nib(combat_pose[i]) | (_nib(combat_pose[i + 1]) << 4))
	return b.data_array


## Null if `bytes` isn't a snapshot of this format.
static func decode(bytes: PackedByteArray) -> NetSnapshot:
	if bytes.size() != SIZE or bytes[0] != FORMAT:
		return null
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	b.seek(1)
	var s := NetSnapshot.new()
	s.seq = b.get_u16()
	s.time_ms = float(b.get_u32())
	s.position = Vector3(b.get_16(), b.get_16(), b.get_16()) / 100.0
	s.velocity = Vector3(b.get_16(), b.get_16(), b.get_16()) / 100.0
	s.facing = wrapf(b.get_u16() / 65536.0 * TAU, -PI, PI)
	s.lean = Vector2(b.get_8(), b.get_8()) / 127.0
	s.visual_offset = Vector3(b.get_16(), b.get_16(), b.get_16()) / 1000.0
	s._set_flags(b.get_u16())
	var mode_byte := b.get_u8()
	s.mode = (mode_byte if mode_byte <= AuraState.Mode.DORMANT else AuraState.Mode.TEN) as AuraState.Mode
	s.intensity = b.get_u16() / 1000.0
	s.ren_power = b.get_u8() / 255.0
	s.reserve = b.get_u8() / 255.0
	s.ken_fatigue = b.get_u8() / 255.0
	s.strain = b.get_u8() / 255.0
	s.technique_drain = b.get_u16() / 100.0
	for region in REGIONS:
		s.shares[region] = b.get_u16() / 65535.0
	s.gyo_ramp = b.get_u8() / 255.0
	s.en_radius = b.get_u16() / 100.0
	s.ko_charge = b.get_u8() / 255.0
	s.ko_region = mini(b.get_u8(), REGIONS - 1) as AuraFlow.Region
	s.in_strength = b.get_u8() / 255.0
	s.health = b.get_u8() / 255.0
	var kind := b.get_u8()
	s.strike_kind = NO_STRIKE if kind == 0 or kind > StrikeMove.Kind.size() else kind - 1
	s.strike_time = b.get_u16() / 1000.0
	s.strike_aim = float(b.get_8())
	for i in POSE_KEYS.size():
		s.pose[i] = b.get_u8() / 255.0
	s.aim = s.position + Vector3(b.get_16(), b.get_16(), b.get_16()) / 100.0
	s.bias = clampf(b.get_8() / 127.0, -1.0, 1.0)
	for i in range(0, COMBAT_KEYS.size(), 2):
		var byte := b.get_u8()
		s.combat_pose[i] = (byte & 15) / 15.0
		s.combat_pose[i + 1] = (byte >> 4) / 15.0
	return s


## A key packet: the whole body.
static func pack_key(body: PackedByteArray, slot: int, key_id: int) -> PackedByteArray:
	var out := PackedByteArray([PACKET_KEY, slot & 0xFF, key_id & 0xFF])
	out.append_array(body)
	return out


## A delta packet of `body` against `key` (both encode() bodies).
static func pack_delta(body: PackedByteArray, key: PackedByteArray, slot: int, key_id: int) -> PackedByteArray:
	var mask := 0
	var parts := PackedByteArray()
	for g in GROUPS.size():
		var from: int = GROUPS[g][0]
		var to: int = GROUPS[g][1] + 1
		if body.slice(from, to) != key.slice(from, to):
			mask |= 1 << g
			parts.append_array(body.slice(from, to))
	var out := PackedByteArray([PACKET_DELTA, slot & 0xFF, key_id & 0xFF, mask & 0xFF, (mask >> 8) & 0xFF])
	out.append_array(body.slice(ALWAYS_FROM, ALWAYS_TO + 1))
	out.append_array(parts)
	return out


## The position in an encode() body, without decoding the rest.
static func position_of(body: PackedByteArray) -> Vector3:
	if body.size() < 13:
		return Vector3.ZERO
	return Vector3(body.decode_s16(7), body.decode_s16(9), body.decode_s16(11)) / 100.0


## The sender slot of a snapshot packet (-1 if it isn't one).
static func packet_slot(packet: PackedByteArray) -> int:
	if packet.size() < HEADER or (packet[0] != PACKET_KEY and packet[0] != PACKET_DELTA):
		return -1
	return packet[1]


## The encode() body a packet carries: a key's own, or a delta laid over its
## key from `keys` (key id -> body). Empty if the packet is malformed or its
## key hasn't arrived.
static func unpack(packet: PackedByteArray, keys: Dictionary) -> PackedByteArray:
	if packet.size() < HEADER:
		return PackedByteArray()
	if packet[0] == PACKET_KEY:
		var body := packet.slice(HEADER)
		return body if body.size() == SIZE and body[0] == FORMAT else PackedByteArray()
	if packet[0] != PACKET_DELTA or packet.size() < HEADER + 2 + ALWAYS_TO:
		return PackedByteArray()
	var key: Variant = keys.get(packet[2])
	if not (key is PackedByteArray) or (key as PackedByteArray).size() != SIZE:
		return PackedByteArray()
	var body: PackedByteArray = (key as PackedByteArray).duplicate()
	var mask := packet[3] | (packet[4] << 8)
	var at := HEADER + 2
	for i in range(ALWAYS_FROM, ALWAYS_TO + 1):
		body[i] = packet[at]
		at += 1
	for g in GROUPS.size():
		if mask & (1 << g) == 0:
			continue
		var from: int = GROUPS[g][0]
		var to: int = GROUPS[g][1]
		if at + (to - from) >= packet.size():
			return PackedByteArray()
		for i in range(from, to + 1):
			body[i] = packet[at]
			at += 1
	return body if at == packet.size() else PackedByteArray()


## Blend of `a` (t = 0) and `b` (t = 1). Smooth quantities are interpolated,
## states (mode, flags, ledge) come from the nearer one. The strike is left
## to the caller (SnapshotBuffer resolves it on the timeline).
static func blend(a: NetSnapshot, b: NetSnapshot, t: float) -> NetSnapshot:
	var near := a if t < 0.5 else b
	var s := near.copy()
	s.time_ms = lerpf(a.time_ms, b.time_ms, t)
	s.position = a.position.lerp(b.position, t)
	s.velocity = a.velocity.lerp(b.velocity, t)
	s.facing = lerp_angle(a.facing, b.facing, t)
	s.lean = a.lean.lerp(b.lean, t)
	s.visual_offset = a.visual_offset.lerp(b.visual_offset, t)
	s.intensity = lerpf(a.intensity, b.intensity, t)
	s.ren_power = lerpf(a.ren_power, b.ren_power, t)
	s.reserve = lerpf(a.reserve, b.reserve, t)
	s.ken_fatigue = lerpf(a.ken_fatigue, b.ken_fatigue, t)
	s.strain = lerpf(a.strain, b.strain, t)
	s.technique_drain = lerpf(a.technique_drain, b.technique_drain, t)
	for region in REGIONS:
		s.shares[region] = lerpf(a.shares[region], b.shares[region], t)
	s.gyo_ramp = lerpf(a.gyo_ramp, b.gyo_ramp, t)
	s.en_radius = lerpf(a.en_radius, b.en_radius, t)
	s.ko_charge = lerpf(a.ko_charge, b.ko_charge, t)
	s.in_strength = lerpf(a.in_strength, b.in_strength, t)
	s.bias = lerpf(a.bias, b.bias, t)
	s.health = lerpf(a.health, b.health, t)
	s.strike_aim = lerpf(a.strike_aim, b.strike_aim, t)
	for i in POSE_KEYS.size():
		s.pose[i] = lerpf(a.pose[i], b.pose[i], t)
	# The dodge's direction is a fraction of a turn: the short way round.
	var dir := POSE_KEYS.find("dodge_dir")
	s.pose[dir] = fposmod(lerp_angle(a.pose[dir] * TAU, b.pose[dir] * TAU, t) / TAU, 1.0)
	s.aim = a.aim.lerp(b.aim, t)
	for i in COMBAT_KEYS.size():
		s.combat_pose[i] = lerpf(a.combat_pose[i], b.combat_pose[i], t)
	return s


func copy() -> NetSnapshot:
	var s := NetSnapshot.new()
	s.seq = seq
	s.time_ms = time_ms
	s.position = position
	s.velocity = velocity
	s.facing = facing
	s.lean = lean
	s.visual_offset = visual_offset
	s.on_floor = on_floor
	s.ledge = ledge
	s.movement_override = movement_override
	s.guarding = guarding
	s.mode = mode
	s.intensity = intensity
	s.ren_power = ren_power
	s.reserve = reserve
	s.ken = ken
	s.ken_fatigue = ken_fatigue
	s.exhausted = exhausted
	s.strain = strain
	s.technique_drain = technique_drain
	s.available = available
	s.shares = shares.duplicate()
	s.gyo = gyo
	s.gyo_ramp = gyo_ramp
	s.en_held = en_held
	s.en_radius = en_radius
	s.ko_held = ko_held
	s.ko_charge = ko_charge
	s.ko_region = ko_region
	s.in_held = in_held
	s.in_strength = in_strength
	s.bias = bias
	s.health = health
	s.strike_kind = strike_kind
	s.strike_time = strike_time
	s.strike_aim = strike_aim
	s.pose = pose.duplicate()
	s.aim = aim
	s.combat_pose = combat_pose.duplicate()
	s.flying = flying
	return s


## Sender-clock time (ms) the current strike started at (INF when none).
var strike_start_ms: float:
	get: return INF if strike_kind == NO_STRIKE else time_ms - strike_time * 1000.0


func pose_value(key: String) -> float:
	var i := POSE_KEYS.find(key)
	return pose[i] if i >= 0 else 0.0


func _flags() -> int:
	var f := 0
	f |= F_FLOOR if on_floor else 0
	f |= (clampi(ledge, 0, 3) << F_LEDGE_SHIFT)
	f |= F_OVERRIDE if movement_override else 0
	f |= F_GUARD if guarding else 0
	f |= F_KEN if ken else 0
	f |= F_EXHAUSTED if exhausted else 0
	f |= F_GYO if gyo else 0
	f |= F_EN if en_held else 0
	f |= F_KO if ko_held else 0
	f |= F_IN if in_held else 0
	f |= F_AVAILABLE if available else 0
	f |= F_FLYING if flying else 0
	return f


func _set_flags(f: int) -> void:
	on_floor = (f & F_FLOOR) != 0
	ledge = mini((f >> F_LEDGE_SHIFT) & 3, 2) # LedgeClimber.State.CLIMBING
	movement_override = (f & F_OVERRIDE) != 0
	guarding = (f & F_GUARD) != 0
	ken = (f & F_KEN) != 0
	exhausted = (f & F_EXHAUSTED) != 0
	gyo = (f & F_GYO) != 0
	en_held = (f & F_EN) != 0
	ko_held = (f & F_KO) != 0
	in_held = (f & F_IN) != 0
	available = (f & F_AVAILABLE) != 0
	flying = (f & F_FLYING) != 0


static func _q(value: float, scale: float) -> int:
	return clampi(roundi(value * scale), -32767, 32767)


static func _nib(value: float) -> int:
	return clampi(roundi(value * 15.0), 0, 15)


static func _u8(value: float) -> int:
	return clampi(roundi(value * 255.0), 0, 255)
