extends SceneTree
## Unit tests for the multiplayer snapshot format (NetSnapshot) and the
## playback buffer (SnapshotBuffer). Run headless:
##   godot --headless --path . -s tests/test_net.gd
## Exits with code 1 if any check fails.

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_round_trip()
	_test_quantization_limits()
	_test_rejects_garbage()
	_test_blend()
	_test_buffer_interpolates()
	_test_buffer_extrapolates_briefly()
	_test_buffer_drops_stale()
	_test_clock_offset()
	_test_strike_timeline()
	_test_teleport_not_blended()
	_test_bandwidth_budget()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _sample_snapshot() -> NetSnapshot:
	var s := NetSnapshot.new()
	s.seq = 4321
	s.time_ms = 123456.0
	s.position = Vector3(12.345, 3.21, -40.5)
	s.velocity = Vector3(4.5, -7.25, 0.33)
	s.facing = -2.5
	s.lean = Vector2(0.21, -0.13)
	s.visual_offset = Vector3(0.0, -0.123, 0.04)
	s.on_floor = false
	s.ledge = 1 # LedgeClimber.State.HANGING
	s.movement_override = true
	s.guarding = true
	s.mode = AuraState.Mode.REN
	s.intensity = 3.456
	s.ren_power = 0.8
	s.reserve = 0.42
	s.ken = true
	s.ken_fatigue = 0.3
	s.exhausted = false
	s.strain = 0.25
	s.technique_drain = 12.5
	s.available = true
	s.shares = PackedFloat32Array([0.1, 0.25, 0.2, 0.05, 0.3, 0.05, 0.05])
	s.gyo = true
	s.gyo_ramp = 0.6
	s.en_held = true
	s.en_radius = 7.35
	s.ko_held = true
	s.ko_charge = 0.55
	s.ko_region = AuraFlow.Region.LEFT_ARM
	s.in_held = true
	s.in_strength = 0.7
	s.health = 0.66
	s.strike_kind = StrikeMove.Kind.CROSS
	s.strike_time = 0.123
	s.strike_aim = -12.0
	for i in s.pose.size():
		s.pose[i] = float(i) / s.pose.size()
	return s


func _test_round_trip() -> void:
	var s := _sample_snapshot()
	var bytes := s.encode()
	_check(bytes.size() == NetSnapshot.SIZE, "encoded size is SIZE (%d, got %d)" % [NetSnapshot.SIZE, bytes.size()])
	var d := NetSnapshot.decode(bytes)
	_check(d != null, "decodes")
	if d == null:
		return
	_check(d.seq == s.seq and d.time_ms == s.time_ms, "seq and time survive")
	_check(d.position.distance_to(s.position) <= 0.01, "position within 1 cm")
	_check(d.velocity.distance_to(s.velocity) <= 0.01, "velocity within 1 cm/s")
	_check(absf(angle_difference(d.facing, s.facing)) < 0.001, "facing within 0.06°")
	_check(d.lean.distance_to(s.lean) < 0.01, "lean")
	_check(d.visual_offset.distance_to(s.visual_offset) <= 0.002, "visual offset within 2 mm")
	_check(d.on_floor == s.on_floor and d.ledge == s.ledge and d.movement_override and d.guarding, "body flags")
	_check(d.mode == s.mode and d.ken and not d.exhausted and d.available, "aura mode and flags")
	_check(absf(d.intensity - s.intensity) < 0.001, "intensity")
	_check(absf(d.ren_power - s.ren_power) < 0.005 and absf(d.reserve - s.reserve) < 0.005, "ren power, reserve")
	_check(absf(d.ken_fatigue - s.ken_fatigue) < 0.005 and absf(d.strain - s.strain) < 0.005, "ken fatigue, strain")
	_check(absf(d.technique_drain - s.technique_drain) < 0.01, "technique drain")
	var shares_ok := true
	for region in NetSnapshot.REGIONS:
		shares_ok = shares_ok and absf(d.shares[region] - s.shares[region]) < 0.0001
	_check(shares_ok, "Ryu shares per region")
	_check(d.gyo and d.en_held and d.ko_held and d.in_held, "technique flags")
	_check(absf(d.gyo_ramp - 0.6) < 0.005 and absf(d.en_radius - 7.35) < 0.01, "gyo ramp, en radius")
	_check(absf(d.ko_charge - 0.55) < 0.005 and d.ko_region == AuraFlow.Region.LEFT_ARM, "ko")
	_check(absf(d.in_strength - 0.7) < 0.005 and absf(d.health - 0.66) < 0.005, "in, health")
	_check(d.strike_kind == StrikeMove.Kind.CROSS and absf(d.strike_time - 0.123) < 0.001
		and d.strike_aim == -12.0, "strike")
	var pose_ok := true
	for i in s.pose.size():
		pose_ok = pose_ok and absf(d.pose[i] - s.pose[i]) < 0.005
	_check(pose_ok, "pose targets")
	var none := NetSnapshot.new()
	var none_d := NetSnapshot.decode(none.encode())
	_check(none_d.strike_kind == NetSnapshot.NO_STRIKE and none_d.mode == AuraState.Mode.TEN, "defaults: no strike, Ten")


func _test_quantization_limits() -> void:
	var s := NetSnapshot.new()
	s.position = Vector3(1000.0, -1000.0, 0.0)
	s.intensity = 200.0
	s.ren_power = 3.0
	s.lean = Vector2(5.0, -5.0)
	var d := NetSnapshot.decode(s.encode())
	_check(d.position.x > 300.0 and d.position.y < -300.0, "out-of-range position clamps, doesn't wrap")
	_check(d.intensity > 60.0 and d.ren_power == 1.0, "out-of-range values clamp")
	_check(d.lean.x == 1.0 and d.lean.y == -1.0, "lean clamps to ±1 rad")


func _test_rejects_garbage() -> void:
	_check(NetSnapshot.decode(PackedByteArray()) == null, "empty bytes rejected")
	var bytes := NetSnapshot.new().encode()
	bytes[0] = 99
	_check(NetSnapshot.decode(bytes) == null, "wrong format rejected")
	bytes = NetSnapshot.new().encode()
	bytes.resize(bytes.size() - 1)
	_check(NetSnapshot.decode(bytes) == null, "short packet rejected")
	bytes = NetSnapshot.new().encode()
	bytes[31] = 250 # the mode byte, out of range
	var odd := NetSnapshot.decode(bytes)
	_check(odd != null and odd.mode == AuraState.Mode.TEN, "an unknown mode decodes as Ten")


func _test_blend() -> void:
	var a := NetSnapshot.new()
	var b := NetSnapshot.new()
	a.time_ms = 1000.0
	b.time_ms = 1100.0
	a.position = Vector3(0, 0, 0)
	b.position = Vector3(2, 0, 0)
	a.facing = PI - 0.1
	b.facing = -PI + 0.1
	a.mode = AuraState.Mode.TEN
	b.mode = AuraState.Mode.REN
	a.intensity = 1.0
	b.intensity = 3.0
	var mid := NetSnapshot.blend(a, b, 0.25)
	_check(mid.position.is_equal_approx(Vector3(0.5, 0, 0)), "position lerps")
	_check(absf(angle_difference(mid.facing, PI - 0.05)) < 0.001, "facing takes the short way across ±PI")
	_check(mid.mode == AuraState.Mode.TEN, "states come from the nearer snapshot (a)")
	_check(NetSnapshot.blend(a, b, 0.75).mode == AuraState.Mode.REN, "states come from the nearer snapshot (b)")
	_check(is_equal_approx(mid.intensity, 1.5), "intensity lerps")
	_check(mid != a and mid.shares != null, "blend makes a new snapshot")


func _moving(time_ms: float, x: float, vx := 3.0) -> NetSnapshot:
	var s := NetSnapshot.new()
	s.time_ms = time_ms
	s.position = Vector3(x, 0, 0)
	s.velocity = Vector3(vx, 0, 0)
	return s


func _test_buffer_interpolates() -> void:
	var buffer := SnapshotBuffer.new()
	for i in 5:
		buffer.push(_moving(1000.0 + i * 33.3, i * 0.1), 5000.0 + i * 33.3)
	var s := buffer.sample(1050.0)
	_check(s != null and absf(s.position.x - (1050.0 - 1000.0) / 33.3 * 0.1) < 0.0015, "interpolates between the pair around t")
	_check(buffer.last_extrapolated_ms == 0.0, "no extrapolation inside the buffer")
	s = buffer.sample(500.0)
	_check(s.position.x == 0.0, "before the first snapshot: holds the first")
	# Smoothness: equal steps in time give equal steps in space.
	var steps := PackedFloat32Array()
	var prev := buffer.sample(1000.0).position.x
	for k in range(1, 12):
		var x := buffer.sample(1000.0 + k * 10.0).position.x
		steps.append(x - prev)
		prev = x
	var even := true
	for step in steps:
		even = even and absf(step - 0.1 / 33.3 * 10.0) < 0.0005
	_check(even, "constant velocity plays back at constant speed")


func _test_buffer_extrapolates_briefly() -> void:
	var buffer := SnapshotBuffer.new()
	buffer.push(_moving(1000.0, 0.0), 2000.0)
	buffer.push(_moving(1033.0, 0.1), 2033.0)
	var s := buffer.sample(1133.0)
	_check(absf(s.position.x - (0.1 + 3.0 * 0.1)) < 0.001, "extrapolates along velocity (100 ms)")
	_check(is_equal_approx(buffer.last_extrapolated_ms, 100.0), "reports how far it extrapolated")
	s = buffer.sample(3033.0)
	_check(absf(s.position.x - (0.1 + 3.0 * buffer.max_extrapolate_ms / 1000.0)) < 0.001, "then holds (capped)")
	var falling := _moving(1066.0, 0.2)
	falling.on_floor = false
	falling.velocity = Vector3(0, -4.0, 0)
	falling.position = Vector3(0, 5, 0)
	buffer.push(falling, 2066.0)
	s = buffer.sample(1116.0)
	_check(absf(s.position.y - (5.0 - 4.0 * 0.05)) < 0.001, "airborne extrapolation uses vertical speed")


func _test_buffer_drops_stale() -> void:
	var buffer := SnapshotBuffer.new()
	_check(buffer.push(_moving(1000.0, 0.0), 0.0), "first accepted")
	_check(buffer.push(_moving(1033.0, 0.1), 33.0), "newer accepted")
	_check(not buffer.push(_moving(1010.0, 9.0), 40.0), "older rejected")
	_check(not buffer.push(_moving(1033.0, 9.0), 41.0), "duplicate rejected")
	for i in 200:
		buffer.push(_moving(1100.0 + i * 33.0, 0.0), 100.0 + i * 33.0)
	_check(buffer.size() <= SnapshotBuffer.MAX_SNAPSHOTS, "buffer stays bounded")
	_check(buffer.newest().time_ms == 1100.0 + 199 * 33.0, "keeps the newest")


func _test_clock_offset() -> void:
	var buffer := SnapshotBuffer.new()
	# Sender clock 10 000 ms ahead... behind; transit 20 ms with up to 30 ms jitter.
	var jitter := [0.0, 25.0, 5.0, 30.0, 12.0, 0.0, 18.0, 27.0, 3.0, 9.0]
	for i in 60:
		var sent := 50000.0 + i * 33.3
		buffer.push(_moving(sent, 0.0), sent - 10000.0 + 20.0 + jitter[i % jitter.size()])
	_check(absf(buffer.offset_ms - (-10000.0 + 20.0)) < 10.0, "offset settles near the quickest transit (%.1f)" % buffer.offset_ms)
	var local_now := 50000.0 + 59 * 33.3 - 10000.0 + 20.0
	var render := buffer.render_time(local_now)
	var behind := (50000.0 + 59 * 33.3) - render
	_check(behind > buffer.delay_ms - 5.0 and behind < buffer.delay_ms + 15.0, "plays back ~delay behind the sender (%.1f ms)" % behind)
	# A route change: transit jumps to 80 ms. The offset follows, slowly.
	for i in range(60, 400):
		var sent := 50000.0 + i * 33.3
		buffer.push(_moving(sent, 0.0), sent - 10000.0 + 80.0)
	_check(absf(buffer.offset_ms - (-10000.0 + 80.0)) < 5.0, "adapts to a slower route")
	# The sender drops 300 ms of ticks in a hitch: caught up within a few snapshots.
	var lost := SnapshotBuffer.new()
	for i in 30:
		lost.push(_moving(1000.0 + i * 33.3, 0.0), 1020.0 + i * 33.3)
	for i in range(30, 45): # its clock carries on from where it stopped; ours ran 300 ms on
		lost.push(_moving(1000.0 + i * 33.3, 0.0), 1020.0 + i * 33.3 + 300.0)
	_check(absf(lost.offset_ms - 320.0) <= lost.delay_ms * 0.5, "a sender clock jump is followed to within jitter range in ~15 snapshots (%.0f)" % lost.offset_ms)
	# Playback slews to a new estimate instead of hopping.
	var slew := SnapshotBuffer.new()
	slew.adaptive = false # The offset's own slew, without the jitter buffer moving too.
	slew.push(_moving(1000.0, 0.0), 1020.0)
	var r0 := slew.render_time(2000.0)
	slew.push(_moving(1033.0, 0.0), 1033.0) # 40 ms quicker transit: estimate drops ~20 ms
	var r1 := slew.render_time(2016.7)
	_check(absf((r1 - r0) - 16.7) <= 16.7 * slew.max_slew + 0.01, "render clock advances by at most 8%% extra per tick (%.2f)" % (r1 - r0))


func _test_strike_timeline() -> void:
	var buffer := SnapshotBuffer.new()
	var a := _moving(1000.0, 0.0, 0.0)
	var b := _moving(1033.0, 0.0, 0.0)
	b.strike_kind = StrikeMove.Kind.JAB
	b.strike_time = 0.020 # began at 1013
	var c := _moving(1066.0, 0.0, 0.0)
	c.strike_kind = StrikeMove.Kind.JAB
	c.strike_time = 0.053
	for s in [a, b, c]:
		buffer.push(s, s.time_ms)
	var before := buffer.sample(1010.0)
	_check(before.strike_kind == NetSnapshot.NO_STRIKE, "no strike before it began")
	var started := buffer.sample(1020.0)
	_check(started.strike_kind == StrikeMove.Kind.JAB and absf(started.strike_time - 0.007) < 0.0005,
		"a strike that began between snapshots starts on time")
	var later := buffer.sample(1050.0)
	_check(absf(later.strike_time - 0.037) < 0.0005, "strike time follows the clock")
	var gap := buffer.sample(1200.0)
	_check(gap.strike_kind == StrikeMove.Kind.JAB and absf(gap.strike_time - 0.187) < 0.0005,
		"a strike keeps playing through a gap")
	# A chained cross while the jab is still recovering.
	var d := _moving(1100.0, 0.0, 0.0)
	d.strike_kind = StrikeMove.Kind.CROSS
	d.strike_time = 0.010 # began at 1090
	buffer.push(d, 1100.0)
	_check(buffer.sample(1080.0).strike_kind == StrikeMove.Kind.JAB, "the jab plays until the cross begins")
	_check(buffer.sample(1095.0).strike_kind == StrikeMove.Kind.CROSS, "then the cross")


func _test_teleport_not_blended() -> void:
	var buffer := SnapshotBuffer.new()
	buffer.push(_moving(1000.0, 0.0), 1000.0)
	buffer.push(_moving(1033.0, 30.0), 1033.0)
	var early := buffer.sample(1010.0)
	var late := buffer.sample(1025.0)
	_check(early.position.x == 0.0 and late.position.x == 30.0, "a teleport jumps instead of sliding across")


func _test_bandwidth_budget() -> void:
	# 30 snapshots a second of SIZE bytes, plus generous RPC + ENet/UDP overhead.
	var per_second := 30 * (NetSnapshot.SIZE + 60)
	_check(NetSnapshot.SIZE <= 96, "a snapshot stays under 96 bytes")
	_check(per_second < 6000, "under 6 KB/s per player upstream (%d B/s)" % per_second)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL: ", label)
