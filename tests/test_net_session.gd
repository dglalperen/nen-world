extends SceneTree
## Unit tests for protocol 3: snapshot keys and deltas, send rates by
## distance, the handshake's verdicts, LAN beacons, lag compensation's
## bounds and the adaptive jitter buffer. Run headless:
##   godot --headless --path . -s tests/test_net_session.gd
## Exits with code 1 if any check fails.

var _failures := 0
## Scripts that name the Net autoload are loaded at run time (when this test
## is compiled the autoload's name isn't known yet).
var NetScript
var Discovery
var Pvp
var PanelScript
var Partners
var _checks := 0


func _initialize() -> void:
	NetScript = load("res://scripts/net/net.gd")
	Discovery = load("res://scripts/net/net_discovery.gd")
	Pvp = load("res://scripts/net/net_pvp.gd")
	PanelScript = load("res://scripts/net/net_panel.gd")
	Partners = load("res://scripts/net/net_partners.gd")
	_test_key_and_delta()
	_test_delta_rejects()
	_test_delta_sizes()
	_test_send_rates()
	_test_admit()
	_test_beacon()
	_test_lag_compensation()
	_test_jitter_buffer()
	_test_partner_state()
	_test_format_3()
	await _test_graduation_cord_travels()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _snapshot(t: float, x: float) -> NetSnapshot:
	var s := NetSnapshot.new()
	s.seq = int(t / 33.3)
	s.time_ms = t
	s.position = Vector3(x, 0.0, 2.0)
	s.velocity = Vector3(4.5, 0.0, 0.0)
	s.facing = 1.2
	s.mode = AuraState.Mode.TEN
	s.aim = s.position + Vector3(0, 1.4, 20)
	return s


func _test_key_and_delta() -> void:
	var key := _snapshot(1000.0, 1.0)
	var key_body := key.encode()
	var packet := NetSnapshot.pack_key(key_body, 3, 7)
	_check(NetSnapshot.packet_slot(packet) == 3, "a key carries the sender's slot")
	var keys := {}
	_check(NetSnapshot.unpack(packet, keys) == key_body, "a key unpacks to its body")
	keys[7] = key_body
	var later := _snapshot(1100.0, 1.45)
	later.mode = AuraState.Mode.REN
	later.ren_power = 0.7
	later.strike_kind = StrikeMove.Kind.JAB
	later.strike_time = 0.05
	var body := later.encode()
	var delta := NetSnapshot.pack_delta(body, key_body, 3, 7)
	_check(delta.size() < body.size(), "a delta is smaller than the snapshot (%d < %d)" % [delta.size(), body.size()])
	var back := NetSnapshot.unpack(delta, keys)
	_check(back == body, "a delta laid over its key gives exactly the snapshot's bytes")
	var decoded := NetSnapshot.decode(back)
	_check(decoded != null and decoded.mode == AuraState.Mode.REN and decoded.strike_kind == StrikeMove.Kind.JAB,
		"and decodes to the later state")
	_near(NetSnapshot.position_of(body).x, 1.45, 0.006, "position read straight from the body")


func _test_delta_rejects() -> void:
	var key_body := _snapshot(1000.0, 1.0).encode()
	var body := _snapshot(1033.0, 1.2).encode()
	var delta := NetSnapshot.pack_delta(body, key_body, 1, 9)
	_check(NetSnapshot.unpack(delta, {}).is_empty(), "a delta whose key hasn't arrived is set aside")
	_check(NetSnapshot.unpack(delta, {8: key_body}).is_empty(), "a delta against another key is set aside")
	var cut := delta.slice(0, delta.size() - 1)
	_check(NetSnapshot.unpack(cut, {9: key_body}).is_empty(), "a truncated delta is refused")
	var longer := delta.duplicate()
	longer.append(0)
	_check(NetSnapshot.unpack(longer, {9: key_body}).is_empty(), "a delta with trailing bytes is refused")
	_check(NetSnapshot.packet_slot(PackedByteArray([9, 1, 1])) == -1, "other packets aren't snapshots")
	var bad_key := NetSnapshot.pack_key(PackedByteArray([1, 2, 3]), 1, 1)
	_check(NetSnapshot.unpack(bad_key, {}).is_empty(), "a key of the wrong size is refused")


## A player running in Ten: only the always-sent part and what moves.
func _test_delta_sizes() -> void:
	var key_body := _snapshot(1000.0, 1.0).encode()
	var still := _snapshot(1033.0, 1.0)
	still.velocity = Vector3(4.5, 0.0, 0.0)
	var idle := NetSnapshot.pack_delta(still.encode(), key_body, 1, 1)
	_check(idle.size() <= NetSnapshot.HEADER + 2 + NetSnapshot.ALWAYS_TO + 6, "standing still: a delta is ~20 bytes (%d)" % idle.size())
	var total := 0
	var count := 0
	for i in range(1, NetSnapshot.KEY_EVERY):
		var s := _snapshot(1000.0 + i * 33.3, 1.0 + i * 0.15)
		s.facing = 1.2 + i * 0.02
		s.lean = Vector2(0.05, 0.01 * i)
		s.pose[0] = 0.1 * i
		total += NetSnapshot.pack_delta(s.encode(), key_body, 1, 1).size()
		count += 1
	var key_size := NetSnapshot.pack_key(key_body, 1, 1).size()
	var average := float(total + key_size) / (count + 1)
	_check(average < 50.0, "running and turning: %.1f bytes a snapshot on average (was %d)" % [average, NetSnapshot.SIZE])


func _test_send_rates() -> void:
	_check(NetScript.send_every(3.0, false) == 1, "near: every snapshot")
	_check(NetScript.send_every(40.0, false) == 2, "mid range: every 2nd")
	_check(NetScript.send_every(120.0, false) == 3, "far: every 3rd")
	_check(NetScript.send_every(40.0, true) == 1, "fighting at mid range: every snapshot")
	_check(NetScript.send_every(120.0, true) == 2, "fighting far off: every 2nd")


func _test_admit() -> void:
	var hello := {"game": "nen-world", "protocol": NetScript.PROTOCOL, "name": "Haru", "token": "abc"}
	_check(NetScript.admit(hello, 1, 4, {}) == "", "a matching game with room gets in")
	var old := hello.duplicate()
	old.protocol = NetScript.PROTOCOL - 1
	var verdict: String = NetScript.admit(old, 1, 4, {})
	_check(verdict.begins_with("Version mismatch") and verdict.contains(str(NetScript.PROTOCOL)) and verdict.contains(str(NetScript.PROTOCOL - 1)),
		"another version is refused, naming both versions (%s)" % verdict)
	_check(NetScript.admit(hello, 4, 4, {}).begins_with("The valley is full"), "a full valley refuses")
	_check(NetScript.admit(hello, 4, 6, {}) == "", "a bigger cap lets the fifth in")
	_check(NetScript.admit(hello, 1, 4, {"abc": true}).contains("removed"), "a removed player can't come back")
	_check(NetScript.admit({"protocol": NetScript.PROTOCOL}, 1, 4, {}) != "", "something that isn't the game is refused")
	_check(NetScript.version_message(-1, 3).contains("didn't say"), "an unknown version reads clearly")


func _test_beacon() -> void:
	var info := {"instance": 42, "name": "Kite", "port": 24680, "players": 2, "max": 4, "mode": "Free training",
		"protocol": NetScript.PROTOCOL, "pvp": false}
	var back: Dictionary = Discovery.parse_beacon(Discovery.make_beacon(info))
	_check(back.get("name") == "Kite" and back.get("players") == 2 and back.get("max") == 4 and back.get("port") == 24680,
		"a beacon round-trips")
	_check(back.get("pvp") == false and back.get("protocol") == NetScript.PROTOCOL and back.get("mode") == "Free training",
		"with its mode, rules and version")
	_check(Discovery.parse_beacon("hello".to_utf8_buffer()).is_empty(), "other packets are ignored")
	var nasty: PackedByteArray = Discovery.MAGIC_BEACON.to_utf8_buffer()
	nasty.append_array(var_to_bytes(["not", "a", "dict"]))
	_check(Discovery.parse_beacon(nasty).is_empty(), "a beacon that isn't a dictionary is ignored")
	var long_name := info.duplicate()
	long_name.name = "A very long name that goes on and on\n"
	_check(str(Discovery.parse_beacon(Discovery.make_beacon(long_name)).name).length() <= NetScript.NAME_LENGTH,
		"names are cleaned and cut")
	_check(PanelScript.join_blocker(back) == "", "a listed game with room can be joined")
	var full := back.duplicate()
	full.players = 4
	_check(PanelScript.join_blocker(full) == "Full", "a full one says so")
	var other := back.duplicate()
	other.protocol = 2
	_check(PanelScript.join_blocker(other) == "Other version", "another version says so")


func _test_lag_compensation() -> void:
	var pvp = Pvp.new()
	for i in 60:
		pvp.record(10000.0 + i * 16.7, Vector3(i * 0.1, 0, 0)) # 6 m/s along x
	var then: Vector3 = pvp.position_at(10000.0 + 30 * 16.7)
	_near(then.x, 3.0, 0.001, "history gives our position at a past moment")
	_near(pvp.position_at(10000.0 + 30.5 * 16.7).x, 3.05, 0.001, "between ticks, interpolated")
	_check(pvp.position_at(5000.0) == Vector3.INF, "before the history: unknown")
	var now := 10000.0 + 59 * 16.7
	var seen := 10000.0 + 45 * 16.7 # ~233 ms ago
	_check(Pvp.judge(now, seen, Vector3(4.5, 0, 0), pvp.position_at(seen)) == "", "a blow on where we were 233 ms ago lands")
	_check(Pvp.judge(now, seen, Vector3(5.9, 0, 0), pvp.position_at(seen)) == "far", "it is checked against where we were then, not now (1.4 m on)")
	_check(Pvp.judge(now, seen, Vector3(4.5 + 2.0, 0, 0), pvp.position_at(seen)) == "far", "a picture 2 m off is refused")
	_check(Pvp.judge(now, now - Pvp.MAX_REWIND_MS - 10.0, Vector3.ZERO, Vector3.ZERO) == "late",
		"a blow seen longer ago than the bound is refused")
	_check(Pvp.judge(now, -1.0, Vector3.ZERO, Vector3.INF) == "", "a dummy's counter isn't rewound")


func _test_jitter_buffer() -> void:
	var calm := SnapshotBuffer.new()
	for i in 120:
		var sent := 1000.0 + i * 33.3
		calm.push(_snapshot(sent, 0.0), sent + 20.0)
	_check(calm.target_delay_ms < 70.0, "a steady link aims for a short delay (%.0f ms)" % calm.target_delay_ms)
	var rough := SnapshotBuffer.new()
	var jitter := [0.0, 60.0, 15.0, 90.0, 30.0, 5.0, 70.0, 45.0]
	for i in 120:
		var sent := 1000.0 + i * 33.3
		rough.push(_snapshot(sent, 0.0), sent + 20.0 + jitter[i % jitter.size()])
	_check(rough.target_delay_ms > 120.0 and rough.target_delay_ms <= rough.max_delay_ms,
		"a jittery link aims for a longer delay, bounded (%.0f ms)" % rough.target_delay_ms)
	var sparse := SnapshotBuffer.new()
	for i in 120:
		var sent := 1000.0 + i * 100.0 # a far player: 10 a second
		sparse.push(_snapshot(sent, 0.0), sent + 20.0)
	_check(sparse.target_delay_ms > 150.0, "fewer snapshots a second: a longer delay (%.0f ms)" % sparse.target_delay_ms)
	# The delay moves toward the target smoothly, not in one step.
	var before := rough.delay_ms
	var r0 := rough.render_time(5000.0)
	var r1 := rough.render_time(5016.7)
	_check(rough.delay_ms > before and rough.delay_ms - before <= 16.7 * 0.06 + 0.01,
		"the delay grows by at most 6 %% of the time passing (%.2f ms)" % (rough.delay_ms - before))
	_check(r1 > r0, "playback still moves forward")


## Format 3: the movement poses and every strike kind ride along.
func _test_format_3() -> void:
	var tail := NetSnapshot.POSE_KEYS.slice(NetSnapshot.BASE_POSE_KEYS)
	_check(tail == ProceduralPose.NET_KEYS, "the movement poses are ProceduralPose.NET_KEYS")
	var s := _snapshot(1000.0, 1.0)
	s.strike_kind = StrikeMove.Kind.UPPERCUT
	s.strike_time = 0.12
	s.pose[NetSnapshot.POSE_KEYS.find("roll")] = 0.4
	s.pose[NetSnapshot.POSE_KEYS.find("dodge_dir")] = 0.75
	var back := NetSnapshot.decode(s.encode())
	_check(back != null and back.strike_kind == StrikeMove.Kind.UPPERCUT, "an uppercut replays on the puppet")
	_near(back.pose_value("roll"), 0.4, 0.003, "a roll's progress travels")
	var a := _snapshot(1000.0, 1.0)
	var b := _snapshot(1033.0, 1.0)
	a.pose[NetSnapshot.POSE_KEYS.find("dodge_dir")] = 0.95
	b.pose[NetSnapshot.POSE_KEYS.find("dodge_dir")] = 0.05
	var mid := NetSnapshot.blend(a, b, 0.5)
	var dir := mid.pose_value("dodge_dir")
	_check(dir < 0.02 or dir > 0.98, "a dodge direction blends the short way round (%.3f)" % dir)
	var key := _snapshot(1000.0, 1.0).encode()
	var rolling := _snapshot(1033.0, 1.0)
	rolling.pose[NetSnapshot.POSE_KEYS.find("roll")] = 0.5
	var delta := NetSnapshot.pack_delta(rolling.encode(), key, 1, 1)
	_check(NetSnapshot.unpack(delta, {1: key}) == rolling.encode(), "a delta carries the movement poses")


## Tsumugi's and the wanderers' state on the wire.
func _test_partner_state() -> void:
	var state := PackedFloat32Array([12.25, 0.31, -40.5, -2.4, 3, 1, 0.0, 0.2, 1.0, 0.65, 0.0,
		2, 0.85, 0.62, 3, 0.4, 1, 2, 0.37, 0.9, -1, 0, 0.55, 1])
	var packed: PackedByteArray = Partners.pack(state)
	_check(packed.size() == Partners.wire_size() and packed.size() < 50,
		"a partner state packs to %d bytes (floats: %d)" % [packed.size(), state.size() * 4])
	var back: PackedFloat32Array = Partners.unpack(packed)
	var worst := 0.0
	for i in state.size():
		var off := absf(angle_difference(back[i], state[i])) if i == 3 else absf(back[i] - state[i])
		worst = maxf(worst, off)
	_check(back.size() == state.size() and worst < 0.002, "and unpacks to the same values (worst %.4f)" % worst)
	_check(Partners.unpack(packed.slice(1)).is_empty(), "a cut state is refused")
	var later := state.duplicate()
	later[18] = 0.52 # only the act's clock moved: the puppet runs it itself
	_check(not Partners.changed([packed, 10.0], Partners.pack(later), 10.1), "a still partner isn't sent again")
	_check(Partners.changed([packed, 10.0], Partners.pack(later), 11.2), "but is refreshed every second")
	later[0] = 12.6
	_check(Partners.changed([packed, 10.0], Partners.pack(later), 10.1), "a move is sent")
	var two := PackedByteArray([7])
	two.append_array(packed)
	var two_later := PackedByteArray([7])
	later[0] = state[0]
	two_later.append_array(Partners.pack(later))
	_check(not Partners.changed([two, 10.0], two_later, 10.1, 1), "in a list too")


## A graduate's cord is part of their look: it rides their profile and is
## tied on (or taken off) their puppet elsewhere (GraduationCord header).
func _test_graduation_cord_travels() -> void:
	await process_frame
	root.get_node("Settings").autotest = true
	root.get_node("Progress").autotest = true
	var world := Node3D.new()
	world.name = "CordWorld"
	root.add_child(world)
	var local: Node3D = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	world.add_child(local)
	await process_frame
	var net: Node = root.get_node("Net")
	_check(net.call(&"_my_profile").get("cord") == false, "a profile says when no cord is worn")
	GraduationCord.attach(local)
	_check(net.call(&"_my_profile").get("cord") == true, "a graduate's profile carries the cord")
	var driver: Node = load("res://scripts/net/remote_player.gd").spawn(world, 2, "Haru")
	var puppet: Node = driver.get(&"player")
	driver.call(&"apply_profile", {"cord": true})
	_check(GraduationCord.worn(puppet), "their puppet wears it here")
	driver.call(&"apply_profile", {"cord": true})
	_check(puppet.find_children(GraduationCord.NODE_NAME, "", true, false).size() == 1,
		"a profile sent again ties no second cord")
	driver.call(&"apply_profile", {"cord": false})
	await process_frame
	_check(not GraduationCord.worn(puppet), "a profile without it takes it off")
	var mentor: GDScript = load("res://scripts/story/mentor.gd")
	_check(GraduationCord.KANJI == mentor.get_script_constant_map().get("KANJI"), "the token bears Oboro's own mark")
	world.queue_free()
	await process_frame
	await process_frame


func _near(a: float, b: float, tolerance: float, label: String) -> void:
	_check(absf(a - b) <= tolerance, "%s (%.4f vs %.4f)" % [label, a, b])


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL: ", label)
