extends SceneTree
## Unit tests for the protocol 2 messages: blows between players (NetHit),
## Hatsu contacts (NetEffect), the shared world (NetWorldState) and the
## snapshot's aim point. Run headless:
##   godot --headless --path . -s tests/test_net_sync.gd
## Exits with code 1 if any check fails.

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_hit_round_trip()
	_test_hit_frame()
	_test_hit_round6_fields()
	_test_hit_rejects_garbage()
	_test_result_round_trip()
	_test_effect_round_trip()
	_test_effect_potencies()
	_test_effect_rejects_garbage()
	_test_world_round_trip()
	_test_world_rejects_garbage()
	_test_snapshot_aim()
	_test_design_key()
	_test_budget()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _strike() -> Strike:
	var s := Strike.new()
	s.base_damage = 9.5
	s.attacker_density = 3.75
	s.strength = 1.44
	s.ko_charge = 0.6
	s.impulse = 85.0
	s.point = Vector3(10.2, 1.62, -4.1)
	s.direction = Vector3(0.6, 0.1, -0.79).normalized()
	s.caption = "AURA SHOT"
	return s


func _test_hit_round_trip() -> void:
	var frame := NetHit.frame_of(Vector3(10.0, 0.0, -4.0), 0.0)
	var hit := NetHit.from_strike(_strike(), frame)
	var bytes := hit.encode()
	_check(bytes.size() == NetHit.HIT_SIZE, "hit encodes to HIT_SIZE (%d)" % bytes.size())
	var back := NetHit.decode(bytes, "AURA SHOT")
	_check(back != null, "hit decodes")
	if back == null:
		return
	_near(back.base_damage, 9.5, 1e-4, "base damage")
	_near(back.attacker_density, 3.75, 1e-4, "attacker density")
	_near(back.strength, 1.44, 1e-4, "strength")
	_near(back.ko_charge, 0.6, 0.005, "ko charge")
	_near(back.impulse, 85.0, 1e-3, "impulse")
	_check(back.point.distance_to(hit.point) < 0.002, "point within 2 mm")
	_check(back.direction.distance_to(hit.direction) < 0.02, "direction kept")
	_check(back.caption == "AURA SHOT", "caption kept")
	var strike := back.to_strike(frame, null)
	_check(strike.point.distance_to(_strike().point) < 0.003, "strike point back in the world")
	_check(strike.caption == "AURA SHOT", "strike caption")


## The point travels in the body's frame: the same spot on the body even
## though the defender has moved and turned since the attacker saw it.
func _test_hit_frame() -> void:
	var seen := NetHit.frame_of(Vector3(10.0, 0.0, -4.0), 0.3)
	var hit := NetHit.from_strike(_strike(), seen)
	var now := NetHit.frame_of(Vector3(11.0, 0.0, -3.0), 1.2) # Moved and turned meanwhile.
	var back := NetHit.decode(hit.encode()).to_strike(now, null)
	var local_seen := seen.affine_inverse() * _strike().point
	var local_now := now.affine_inverse() * back.point
	_check(local_seen.distance_to(local_now) < 0.003, "same spot on the body in its new frame")
	_near(back.point.y, 1.62, 0.003, "height on the body kept (head region)")
	var dir_seen := seen.basis.inverse() * _strike().direction
	var dir_now := now.basis.inverse() * back.direction
	_check(dir_seen.distance_to(dir_now) < 0.02, "direction relative to the facing kept (guard check)")


## Format 2: what the attacker decided rides along (round 6 combat).
func _test_hit_round6_fields() -> void:
	var st := _strike()
	st.guard_wear = Strike.GUARD_BREAK_WEAR
	st.knockback = Vector3(0.0, 6.0, 2.0)
	st.launch = true
	st.counter_hit = true
	st.counter = true
	st.flying = true
	st.juggle_count = 2
	st.ren = 0.6
	st.charge = 1.0
	var frame := NetHit.frame_of(Vector3(1.0, 0.0, 2.0), 0.7)
	var back := NetHit.decode(NetHit.from_strike(st, frame).encode()).to_strike(frame, null)
	_check(absf(back.guard_wear - Strike.GUARD_BREAK_WEAR) < 0.03, "guard wear rides along (%.2f)" % back.guard_wear)
	_check(back.knockback.distance_to(st.knockback) < 0.03, "knockback rides along in the body frame (%s)" % back.knockback)
	_check(back.launch and back.counter_hit and back.counter and back.flying, "launch / counter / counter-hit / flying flags")
	_check(back.juggle_count == 2 and absf(back.ren - 0.6) < 0.01 and absf(back.charge - 1.0) < 0.01, "juggle count, Ren, charge")


func _test_hit_rejects_garbage() -> void:
	_check(NetHit.decode(PackedByteArray()) == null, "empty hit rejected")
	var bytes := NetHit.from_strike(_strike(), Transform3D.IDENTITY).encode()
	bytes[0] = 99
	_check(NetHit.decode(bytes) == null, "wrong format rejected")
	var short := NetHit.from_strike(_strike(), Transform3D.IDENTITY).encode().slice(0, 10)
	_check(NetHit.decode(short) == null, "short hit rejected")
	# Non-finite floats are clamped, not passed on.
	var b := StreamPeerBuffer.new()
	b.put_u8(NetHit.FORMAT)
	b.put_float(NAN)
	b.put_float(INF)
	b.put_float(-5.0)
	b.put_u8(0)
	b.put_float(1e9)
	for i in 6:
		b.put_u8(0)
	for i in 3:
		b.put_u8(0)
	b.put_u8(0)
	for i in 11: # Format 2: wear, knockback, flags, juggle, Ren, charge.
		b.put_u8(0)
	var odd := NetHit.decode(b.data_array)
	_check(odd != null and is_finite(odd.base_damage) and odd.base_damage == 0.0, "NaN damage clamped to 0")
	_check(odd != null and odd.attacker_density <= 100.0 and odd.impulse <= 5000.0, "huge values clamped")


func _test_result_round_trip() -> void:
	var r := DamageModel.resolve(9.0, 4.0, 0.5, 1.2, true)
	r.region = AuraFlow.Region.LEFT_ARM
	var bytes := NetHit.encode_result(r, Vector3(0.2, 1.3, 0.1), true)
	_check(bytes.size() == NetHit.RESULT_SIZE, "result encodes to RESULT_SIZE (%d)" % bytes.size())
	var back := NetHit.decode_result(bytes)
	_check(back.size() == 3, "result decodes")
	if back.size() != 3:
		return
	var rr: DamageModel.Result = back[0]
	_near(rr.damage, r.damage, 1e-4, "damage")
	_near(rr.ratio, r.ratio, 1e-4, "ratio")
	_check(rr.verdict == r.verdict, "verdict")
	_check(rr.blocked, "blocked")
	_check(rr.region == AuraFlow.Region.LEFT_ARM, "region")
	_check((back[1] as Vector3).distance_to(Vector3(0.2, 1.3, 0.1)) < 0.002, "point")
	_check(back[2] == true, "ko flag")
	_check(NetHit.decode_result(PackedByteArray([1, 2, 3])).is_empty(), "garbage result rejected")


func _move() -> Dictionary:
	return HatsuParts.make_move("Snap Back", &"tether", [&"pull", {"id": &"bind", "level": 2}, &"drain"], &"elastic")


func _test_effect_round_trip() -> void:
	var move := _move()
	var contact := HatsuContact.new()
	contact.point = Vector3(3.2, 1.4, 7.9)
	contact.direction = Vector3(-1, 0, 0.2).normalized()
	contact.normal = Vector3(1, 0.1, 0).normalized()
	contact.strength = 1.25
	contact.dwell = 1.6
	contact.first = false
	contact.move = move
	var potencies := {&"carrier": 0.8, &"property": 0.6, &"trigger": 1.0, &"pull": 0.8, &"bind": 0.7, &"drain": 0.45}
	var frame := NetHit.frame_of(Vector3(3.0, 0.0, 8.0), 2.0)
	var e := NetEffect.from_contact(contact, 1, 123456789, frame, potencies)
	var bytes := e.encode()
	_check(bytes.size() == NetEffect.HEADER_SIZE + 6 * 2, "effect size: header + 2 bytes per potency (%d)" % bytes.size())
	var back := NetEffect.decode(bytes)
	_check(back != null, "effect decodes")
	if back == null:
		return
	_check(back.move_index == 1 and back.design_key == 123456789, "move index and design key")
	_near(back.strength, 1.25, 0.01, "strength (up to 1.5)")
	_near(back.dwell, 1.6, 0.001, "dwell")
	_check(not back.first, "first flag")
	var c := back.to_contact(null, null, frame, move)
	_check(c.point.distance_to(contact.point) < 0.003, "point back in the world")
	_check(c.direction.distance_to(contact.direction) < 0.02, "direction back")
	_check(c.normal.distance_to(contact.normal) < 0.02, "normal back")
	_check(c.move == move and c.dwell > 1.5, "move and dwell on the contact")


func _test_effect_potencies() -> void:
	var move := _move()
	var potencies := {&"carrier": 0.8, &"property": 0.6, &"trigger": 1.0, &"pull": 0.8, &"bind": 0.7, &"drain": 0.45}
	var list := NetEffect.pack_potencies(move, potencies)
	_check(list.size() == 6, "carrier, property, trigger + one per effect")
	var back := NetEffect.unpack_potencies(move, list)
	for key: StringName in potencies:
		_near(float(back.get(key, -1.0)), float(potencies[key]), 1e-6, "potency %s" % key)
	# Through the wire (0.0001 steps).
	var e := NetEffect.new()
	e.potencies = list
	var wired := NetEffect.unpack_potencies(move, NetEffect.decode(e.encode()).potencies)
	_near(float(wired[&"drain"]), 0.45, 1e-4, "potency through encode")


func _test_effect_rejects_garbage() -> void:
	_check(NetEffect.decode(PackedByteArray()) == null, "empty effect rejected")
	var e := NetEffect.new()
	e.potencies = PackedFloat32Array([1, 1, 1])
	var bytes := e.encode()
	bytes.append(7) # Trailing junk.
	_check(NetEffect.decode(bytes) == null, "wrong length rejected")
	var wrong := e.encode()
	wrong[0] = 5
	_check(NetEffect.decode(wrong) == null, "wrong format rejected")


func _test_world_round_trip() -> void:
	var w := NetWorldState.new()
	w.time_ms = 987654.0
	w.add_dummy(0, PackedFloat32Array([0.73, 3, 0, 3, 1, -1.25, 0.2, 0.12, -0.05, 0.4]))
	w.add_dummy(2, PackedFloat32Array([1.0, -1, 1, 0, 0, 0, 0, 0, 0, 0]))
	var q := Quaternion(Vector3(0.3, 1, 0.2).normalized(), 2.4)
	w.add_prop(5, Vector3(-16.25, 0.31, -4.01), q)
	w.add_prop(21, Vector3(-19.0, 1.0, 4.0), Quaternion.IDENTITY)
	var bytes := w.encode()
	_check(bytes.size() == 7 + 2 * NetWorldState.DUMMY_SIZE + 2 * NetWorldState.PROP_SIZE, "world size (%d)" % bytes.size())
	var back := NetWorldState.decode(bytes)
	_check(back != null, "world decodes")
	if back == null:
		return
	_near(back.time_ms, 987654.0, 0.5, "time")
	_check(back.dummies.size() == 2 and back.props.size() == 2, "entry counts")
	var d: PackedFloat32Array = back.dummies[0][1]
	_check(back.dummies[0][0] == 0, "dummy index")
	_near(d[0], 0.73, 0.005, "dummy health")
	_check(int(d[1]) == 3 and d[2] == 0.0 and int(d[3]) == 3 and int(d[4]) == 1, "region, down, spar phase, arm")
	_near(d[5], -1.25, 0.02, "arm swing")
	_near(d[7], 0.12, 0.004, "rest tilt")
	_near(d[9], 0.4, 0.01, "rest twist")
	var d2: PackedFloat32Array = back.dummies[1][1]
	_check(int(d2[1]) == -1 and d2[2] == 1.0, "unguarded and down")
	_check(back.props[0][0] == 5, "prop index")
	_check((back.props[0][1] as Vector3).distance_to(Vector3(-16.25, 0.31, -4.01)) < 0.003, "prop position within 3 mm")
	_check((back.props[0][2] as Quaternion).angle_to(q) < 0.002, "prop rotation")


func _test_world_rejects_garbage() -> void:
	_check(NetWorldState.decode(PackedByteArray([1, 0, 0])) == null, "short world rejected")
	var w := NetWorldState.new()
	w.add_prop(1, Vector3.ONE, Quaternion.IDENTITY)
	var bytes := w.encode()
	bytes.resize(bytes.size() - 1)
	_check(NetWorldState.decode(bytes) == null, "truncated world rejected")


func _test_snapshot_aim() -> void:
	var s := NetSnapshot.new()
	s.position = Vector3(12.0, 0.5, -30.0)
	s.aim = Vector3(40.5, 2.25, -100.75)
	var back := NetSnapshot.decode(s.encode())
	_check(back != null and back.aim.distance_to(s.aim) < 0.01, "aim point within 1 cm")
	var a := NetSnapshot.new()
	var b := NetSnapshot.new()
	a.aim = Vector3(0, 0, 10)
	b.aim = Vector3(10, 0, 10)
	_check(NetSnapshot.blend(a, b, 0.5).aim.distance_to(Vector3(5, 0, 10)) < 1e-4, "aim blends")


func _test_design_key() -> void:
	var design := HatsuPresets.design(&"rubber_snare")
	var data := design.to_dict()
	var key := NetEffect.design_key_of(data)
	_check(key == NetEffect.design_key_of(design.to_dict()), "design key is stable")
	var other := HatsuPresets.design(&"lantern_volley").to_dict()
	_check(key != NetEffect.design_key_of(other), "different moves, different key")
	var rebuilt := HatsuDesign.from_dict(data)
	_check(rebuilt.moves.size() == design.moves.size(), "a design survives the profile")


## Rough per-second costs stay modest for a four-player valley.
func _test_budget() -> void:
	var overhead := 60
	var snapshots := 30 * (NetSnapshot.SIZE + overhead)
	var world := 10 * (7 + 3 * NetWorldState.DUMMY_SIZE + 6 * NetWorldState.PROP_SIZE + overhead)
	var beam := 5 * (NetEffect.HEADER_SIZE + 8 * 2 + overhead)
	print("budget: snapshots %d B/s, world %d B/s, a beam on someone %d B/s" % [snapshots, world, beam])
	_check(snapshots + world + beam < 7000, "one player's stream stays under 7 kB/s")


func _near(a: float, b: float, eps: float, label: String) -> void:
	_check(absf(a - b) <= eps, "%s (%f vs %f)" % [label, a, b])


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL: ", label)
