extends SceneTree
## Unit tests for round 6 combat depth: Ko released into any limb (AuraFlow
## release_ko, the snap per skill, Ko kick damage), the input buffer and
## hit-confirm chains (StrikeSequencer), momentum context, frame data
## anticipation, juggle scaling, Ren's live readout and flare, and on a real
## Player body: a Ko kick going into the leg, Ren armour, counter-hits,
## launches and the tech, a charged heavy, a step-cancel's cost, a Ren flare
## received and given, a wall splat; plus the snapshot's combat poses. Run:
##   godot --headless --path . --script res://tests/test_combat_depth.gd

const DT := 1.0 / 60.0
const R := AuraFlow.Region
const K := StrikeMove.Kind
const P := StrikeSequencer.Press

var _failures := 0
var _checks := 0
## Scripts that name autoloads (through Player), loaded once they exist.
var PC
var AH
var NC


func _initialize() -> void:
	await process_frame
	var settings: Node = root.get_node("Settings")
	settings.autotest = true
	PC = load("res://scripts/combat/player_combat.gd")
	AH = load("res://scripts/ui/aura_hud.gd")
	NC = load("res://scripts/nen/nen_controller.gd")
	_test_ko_release_snap()
	_test_ko_kick_damage_table()
	_test_buffer_and_hit_confirm()
	_test_momentum_context()
	_test_frame_data_anticipation()
	_test_juggle_scaling()
	_test_captions()
	_test_snapshot_combat_poses()
	await _test_on_body()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	_stop_audio(root)
	await create_timer(0.3).timeout # Let the mixer drop the playbacks.
	quit(1 if _failures > 0 else 0)


## The flare and Ren sounds (and the ambience) may still be playing: a
## playback alive at quit is reported as a leak.
func _stop_audio(node: Node) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer3D:
		node.stop()
		node.stream = null
	for c in node.get_children():
		_stop_audio(c)


## A gathered Ko held at `charge` in `stats`' flow, gathered at the core.
func _gathered(stats: NenStats, frames := 400) -> AuraFlow:
	var flow := AuraFlow.new(stats)
	flow.ko_gather_region = R.TORSO
	flow.ko_held = true
	for i in frames:
		flow.step(DT, 1.0, true)
	return flow


func _novice() -> NenStats:
	var n := NenStats.new()
	n.ryu_flow_rate = 2.1
	n.ko_spill = 0.85
	return n


func _master() -> NenStats:
	var m := NenStats.new()
	m.ryu_flow_rate = 10.5
	return m


## Ko arrival in `region` after `seconds` of snapping from the core.
func _arrival_after(stats: NenStats, region: int, seconds: float) -> Array:
	var flow := _gathered(stats)
	var charge := flow.ko_charge
	flow.ko_held = false # The button let go as the kick goes: the charge holds.
	flow.release_ko(region)
	var t := 0.0
	while t < seconds:
		flow.step(DT, 1.0, true)
		t += DT
	return [flow.ko_arrival(region), flow.density(region), flow.ko_charge, charge]


func _test_ko_release_snap() -> void:
	var flow := _gathered(NenStats.new())
	_check(flow.ko_region == R.TORSO and flow.density(R.TORSO) > 2.0, "Ko gathers at the core once learned (torso %.2f)" % flow.density(R.TORSO))
	_check(flow.density(R.HEAD) < 0.15 and flow.density(R.RIGHT_LEG) < 0.15, "the rest goes bare while it gathers")
	var app := AuraFlow.new(NenStats.new())
	app.ko_held = true
	for i in 200:
		app.step(DT, 1.0, true)
	_check(app.ko_region == R.RIGHT_ARM and app.density(R.RIGHT_ARM) > 6.0, "an apprentice's Ko still gathers in the right fist")
	var charge := flow.ko_charge
	flow.ko_held = false
	flow.release_ko(R.RIGHT_LEG)
	for i in 30:
		flow.step(DT, 1.0, true)
	_check(flow.ko_locked and is_equal_approx(flow.ko_charge, charge), "a released Ko holds its charge while it travels")
	_check(flow.ko_region == R.RIGHT_LEG and flow.density(R.RIGHT_LEG) > 4.0, "and lands in the kicking leg (%.2f)" % flow.density(R.RIGHT_LEG))
	_check(flow.density(R.TORSO) < 0.3, "leaving the core bare behind it (%.2f)" % flow.density(R.TORSO))
	var spent := flow.consume_ko()
	_check(is_equal_approx(spent, charge) and not flow.ko_locked and flow.ko_charge == 0.0, "consume_ko ends the release")
	var roundhouse := StrikeMove.roundhouse()
	var master: Array = _arrival_after(_master(), R.RIGHT_LEG, roundhouse.active_start)
	var novice: Array = _arrival_after(_novice(), R.RIGHT_LEG, roundhouse.active_start)
	_check(master[0] > 0.97, "a master's Ko roundhouse arrives full (%.0f%%)" % (master[0] * 100.0))
	_check(novice[0] < 0.85 and novice[0] > 0.5, "a novice's loses some on the way (%.0f%%)" % (novice[0] * 100.0))
	var low := StrikeMove.low_kick()
	var nl: Array = _arrival_after(_novice(), R.RIGHT_LEG, low.active_start)
	_check(nl[0] < novice[0], "and more on a quick low kick (%.0f%%)" % (nl[0] * 100.0))


## The Ko kick damage per skill on a Ten torso, as PlayerCombat builds it
## (KO_LIMB_GAIN on the move's base, the leg's density at contact), printed
## for the report and checked for its shape.
func _test_ko_kick_damage_table() -> void:
	var rows := {}
	for entry: Array in [["master", _master()], ["sandbox", NenStats.new()], ["novice", _novice()]]:
		var stats: NenStats = entry[1]
		var line := []
		for m: StrikeMove in [StrikeMove.low_kick(), StrikeMove.roundhouse(), StrikeMove.axe_kick(), StrikeMove.ko()]:
			var a: Array = _arrival_after(stats, m.region, m.active_start)
			var charge: float = a[3]
			var gain := (0.35 + 0.65 * charge) if m.kind == K.KO else 1.0 + float(PC.KO_LIMB_GAIN[m.limb]) * charge
			var dmg := DamageModel.resolve(m.damage * gain, a[1], 1.0).damage
			var plain := DamageModel.resolve(m.damage, 1.0 + 2.5 * 0.55, 1.0).damage
			line.append("%s %.0f" % [m.id, dmg])
			rows["%s_%s" % [entry[0], m.id]] = dmg
			rows["plain_%s" % m.id] = plain
		print("ko damage on Ten torso, %s: %s" % [entry[0], ", ".join(line)])
	_check(rows.master_roundhouse > rows.novice_roundhouse * 1.15, "skill decides a Ko kick (master %.0f vs novice %.0f)" % [
		rows.master_roundhouse, rows.novice_roundhouse])
	_check(rows.master_roundhouse > 28.0 and rows.master_roundhouse < 45.0, "a master's Ko roundhouse ~a Ko straight (%.0f vs %.0f)" % [
		rows.master_roundhouse, rows.master_ko])
	_check(rows.master_axe_kick < 70.0, "a Ko axe kick stays inside a health bar (%.0f)" % rows.master_axe_kick)


func _test_buffer_and_hit_confirm() -> void:
	var seq := StrikeSequencer.new()
	seq.press()
	var jab := seq.step(DT, 0.0)
	_check(jab == seq.jab, "a strike from neutral is the jab")
	seq.press() # Far too early: the buffer forgets it before the chain point.
	var started: StrikeMove = null
	var t := 0.0
	while t < jab.duration + 0.1 and started == null:
		started = seq.step(DT, 0.0)
		t += DT
	_check(started == null, "a press %.2f s before the chain point is dropped (buffer %.2f s)" % [
		jab.recover_start + jab.recover * StrikeSequencer.CHAIN_AT, StrikeSequencer.BUFFER_TIME])
	# Hit-confirm: landed, a kick press cuts in at the end of the active frames.
	var hit := StrikeSequencer.new()
	hit.press()
	hit.step(DT, 0.0)
	while hit.time < hit.jab.active_end:
		hit.step(DT, 0.0)
	hit.mark_landed()
	hit.press_kick()
	var next := hit.step(DT, 0.0)
	_check(next == hit.roundhouse, "a landed jab cancels straight into the kick (at %.2f s)" % hit.jab.active_end)
	var miss := StrikeSequencer.new()
	miss.press()
	miss.step(DT, 0.0)
	while miss.time < miss.jab.active_end:
		miss.step(DT, 0.0)
	miss.press_kick()
	_check(miss.step(DT, 0.0) == null, "a whiffed jab can't: it waits for its recovery")
	_check(StrikeSequencer.chains_up(hit.jab, P.HEAVY) and StrikeSequencer.chains_up(hit.roundhouse, P.HEAVY_KICK),
		"light -> heavy and kick -> axe go up the chain")
	_check(not StrikeSequencer.chains_up(hit.roundhouse, P.STRIKE) and not StrikeSequencer.chains_up(hit.heavy, P.STRIKE),
		"kick -> jab and heavy -> anything don't cut in")
	_check(not StrikeSequencer.chains_up(hit.grab, P.STRIKE), "grabs never chain")


func _test_momentum_context() -> void:
	var seq := StrikeSequencer.new()
	seq.press()
	_check(seq.step(DT, 0.0, false, false, false, true) == seq.dash_strike, "a strike at a sprint is the dash-in straight")
	seq.cancel()
	seq.press_kick()
	var fly := seq.step(DT, 0.0, false, false, false, true)
	_check(fly == seq.air_strike and seq.flying, "a kick at a sprint is the flying kick (air strike, flying)")
	seq.cancel()
	_check(not seq.flying, "cancel clears flying")
	seq = StrikeSequencer.new() # Fresh: after the kick a heavy would chain into the uppercut.
	seq.press(true)
	_check(seq.step(DT, 0.0, false, false, false, true) == seq.heavy, "a heavy at a sprint stays the heavy (carrying the run)")


func _test_frame_data_anticipation() -> void:
	var seq := StrikeSequencer.new()
	var ok := true
	var table := []
	for m in seq.all_moves():
		ok = ok and m.windup >= 0.07 and m.active_start > m.windup and m.active_end > m.active_start and m.recover > 0.0
		table.append("%s %d/%d/%d" % [m.id, roundi(m.active_start * 60.0), roundi((m.active_end - m.active_start) * 60.0),
			roundi((m.duration - m.active_end) * 60.0)])
	print("frame data (startup/active/recovery at 60 fps): " + ", ".join(table))
	_check(ok, "every move has at least 0.07 s of visible anticipation before it is live")
	_check(seq.uppercut.launch_up > 4.0 and seq.throw_move.launch_up > 0.0, "the uppercut and the throw launch")
	_check(seq.heavy.chargeable and seq.uppercut.chargeable and not seq.jab.chargeable, "heavies charge, lights don't")


func _test_juggle_scaling() -> void:
	var last := 1.0
	var ok := true
	for n in range(1, Strike.JUGGLE_CAP + 2):
		var s := Strike.juggle_damage_scale(n)
		ok = ok and s < last
		last = s
	_check(ok and Strike.juggle_damage_scale(0) == 1.0, "each juggle hit is worth less (%.2f at the cap)" % Strike.juggle_damage_scale(Strike.JUGGLE_CAP))
	_check(Strike.juggle_gravity_scale(3) > Strike.juggle_gravity_scale(1), "and falls faster")


func _test_captions() -> void:
	var s := Strike.new()
	s.counter_hit = true
	s.counter = true
	s.ko_charge = 0.8
	s.ren = 0.6
	_check(PC.caption_for(s) == "COUNTER-HIT · KO · REN", "caption: %s" % PC.caption_for(s))
	var r := Strike.new()
	r.ren = 0.5
	_check(PC.caption_for(r) == "REN", "a plain blow in Ren says REN")
	var j := Strike.new()
	j.juggle_count = 2
	_check(PC.caption_for(j) == "AIR 2", "a juggle hit counts itself")


func _test_snapshot_combat_poses() -> void:
	var s := NetSnapshot.new()
	s.combat_pose = PackedFloat32Array([1.0, 0.4, 0.0, 0.73])
	s.flying = true
	var bytes := s.encode()
	_check(bytes.size() == NetSnapshot.SIZE and NetSnapshot.SIZE <= 96, "snapshot size %d" % bytes.size())
	var d := NetSnapshot.decode(bytes)
	var ok := d != null and d.flying
	for i in 4:
		ok = ok and absf(d.combat_pose[i] - s.combat_pose[i]) <= 1.0 / 15.0
	_check(ok, "combat poses and the flying kick survive the snapshot")
	var key := s.encode()
	s.combat_pose[0] = 0.0
	var delta := NetSnapshot.pack_delta(s.encode(), key, 1, 1)
	_check(NetSnapshot.unpack(delta, {1: key}) == s.encode(), "a delta carries a combat pose change")


# --- On a real body ------------------------------------------------------------

func _test_on_body() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0, -0.5, 0)
	world.add_child(floor_body)
	var player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	world.add_child(player)
	for i in 10:
		await physics_frame
	var combat = player.combat
	var nen = player.nen
	var flow: AuraFlow = nen.flow

	# Ko kick: gather, then kick: the Ko goes into the right leg.
	flow.ko_charge = 0.9
	flow.ko_region = R.TORSO
	combat.seq.press_kick()
	await physics_frame
	await physics_frame
	_check(combat.striking and combat.seq.current.is_kick, "a kick press with Ko gathered throws the kick")
	_check(flow.ko_locked and flow.ko_region == R.RIGHT_LEG, "and releases the Ko into the kicking leg")
	# Up to the contact frames (past active_end an unspent Ko is lost as a miss).
	for i in 20:
		if combat.seq.time >= combat.seq.current.active_start:
			break
		await physics_frame
	_check(flow.density(R.RIGHT_LEG) > 3.0, "the leg fills (density %.2f)" % flow.density(R.RIGHT_LEG))
	var target := Dummy.new()
	world.add_child(target)
	target.global_position = player.global_position + player.forward() * 0.8
	var st: Strike = combat._make_strike(combat.seq.current, target.global_position + Vector3.UP, player.forward(), null, -1, 1.0, target)
	_check(st.ko_charge > 0.8 and st.caption.contains("KO"), "the kick carries the Ko (charge %.2f, %s)" % [st.ko_charge, st.caption])
	_check(st.base_damage > StrikeMove.low_kick().damage * 1.4, "and its damage (%.1f base)" % st.base_damage)
	_check(not flow.ko_locked and flow.ko_charge == 0.0, "spent on contact")
	combat.cancel()
	for i in 30:
		await physics_frame

	# Ren armour: a jab on a body in Ren is absorbed; a heavy isn't.
	nen.read_input = false # No Ren key held in a test: keep the mode we set.
	nen.aura.set_mode(AuraState.Mode.REN)
	nen.aura.intensity = nen.aura.stats.ren_ceiling
	nen.aura.ren_drive = 1.0
	nen.aura.ren_power = 1.0
	var absorbed := [0]
	combat.ren_absorbed.connect(func(_s: Strike) -> void: absorbed[0] += 1)
	combat._stagger_left = 0.0
	var jab := _blow(player, target, 9.0)
	jab.move = StrikeMove.jab()
	jab.take_contract(jab.move)
	var r: DamageModel.Result = combat.receive_strike(jab)
	_check(r.has_meta(&"absorbed") and absorbed[0] == 1 and combat._stagger_left <= 0.0,
		"in Ren a light blow is absorbed: no stagger (%.1f damage)" % r.damage)
	var heavy := _blow(player, target, 15.0)
	heavy.move = StrikeMove.heavy_straight()
	heavy.take_contract(heavy.move)
	var hr: DamageModel.Result = combat.receive_strike(heavy)
	_check(not hr.has_meta(&"absorbed"), "a heavy still moves a body in Ren")
	var eff: Dictionary = nen.ren_effect()
	print("ren effect at full Ren: strikes x%.2f, body x%.2f, %.1f AP/s" % [eff.strikes, eff.body, eff.ap])
	_check(eff.on and eff.strikes > 1.2 and eff.body > 1.5, "Ren's readout shows harder strikes and a tougher body")
	_check(AH.ren_line(eff).begins_with("strikes ×"), "HUD line: %s" % AH.ren_line(eff))
	var rs: Strike = combat._make_strike(StrikeMove.jab(), target.global_position + Vector3.UP, player.forward(), null, -1, 1.0, target)
	_check(rs.ren > 0.9 and rs.caption.contains("REN"), "strikes in Ren say REN (%s)" % rs.caption)
	nen.aura.set_mode(AuraState.Mode.TEN)
	combat._stagger_left = 0.0
	player.moves.cancel()
	for i in 10:
		await physics_frame

	# Counter-hit on the player: hit in the windup.
	combat.seq.force(StrikeMove.heavy_straight())
	combat._begin(combat.seq.current)
	combat.seq.time = 0.05
	var ch := _blow(player, target, 8.0)
	var chr: DamageModel.Result = combat.receive_strike(ch)
	_check(ch.counter_hit and chr.has_meta(&"counter_hit") and combat._stagger_left >= PC.COUNTER_HIT_STUN - 0.01,
		"caught in a windup: COUNTER-HIT, stunned")
	combat._stagger_left = 0.0
	player.moves.cancel()

	# Counter-hit by the player on a target winding up.
	target.winding = true
	var cs: Strike = combat._make_strike(StrikeMove.cross(), target.global_position + Vector3.UP, player.forward(), null, -1, 1.0, target)
	_check(cs.counter_hit and cs.counter and cs.caption.begins_with("COUNTER-HIT"), "hitting a windup is a counter-hit (%s)" % cs.caption)
	target.winding = false

	# Launch: a launching blow lifts the player; landing techs.
	var up := _blow(player, target, 10.0)
	up.launch = true
	up.knockback = Vector3(0, 6.0, 0)
	combat.receive_strike(up)
	_check(combat.launched and player.velocity.y > 4.0, "a launch lifts the player (vy %.1f)" % player.velocity.y)
	var waited := 0
	while combat.launched and waited < 180:
		await physics_frame
		waited += 1
	_check(not combat.launched and combat._clock < combat._tech_until, "it lands and techs (briefly untouchable)")
	var during: DamageModel.Result = combat.receive_strike(_blow(player, target, 10.0))
	_check(during.has_meta(&"evaded"), "a blow during the tech passes")
	for i in 40:
		await physics_frame

	# Juggles: a launched target in the air takes scaled air hits up to the cap.
	var air := Flyer.new()
	world.add_child(air)
	air.global_position = player.global_position + player.forward() * 1.0 + Vector3.UP * 1.5
	combat._juggles[air.get_instance_id()] = {"count": 0, "until": combat._clock + 1.0, "capped": false}
	var counts := []
	for i in 4:
		var js: Strike = combat._make_strike(StrikeMove.air_strike(), air.global_position, player.forward(), null, -1, 1.0, air)
		counts.append(js.juggle_count)
		combat._note_juggle(air, js)
	_check(counts.slice(0, 3) == [1, 2, 3], "air hits count 1, 2, 3 (%s)" % [counts])
	var capped: Strike = combat._make_strike(StrikeMove.air_strike(), air.global_position, player.forward(), null, -1, 1.0, air)
	_check(capped.knockback.y < 0.0 and not capped.launch, "past the cap the body is let fall")

	# Charged heavy: held, the windup holds and the charge builds.
	Input.action_press("heavy_attack")
	combat.seq.cancel()
	combat.seq.press(true)
	for i in 50:
		await physics_frame
	_check(combat.heavy_charge > 0.9, "holding heavy charges it (%.2f)" % combat.heavy_charge)
	_check(combat.in_windup(), "a charging heavy is still windup (counter-hittable)")
	var full: Strike = combat._make_strike(combat.seq.current, target.global_position + Vector3.UP, player.forward(), null, -1, 1.0, target)
	_check(full.guard_wear >= Strike.GUARD_BREAK_WEAR and full.charge > 0.98 and full.caption.contains("CHARGED"),
		"a full charge breaks guards (wear %.1f)" % full.guard_wear)
	Input.action_release("heavy_attack")
	await physics_frame
	_check(not combat._charging, "letting go fires it")
	combat.cancel()
	for i in 60:
		await physics_frame

	# Step cancel after contact costs AP.
	combat.seq.press()
	await physics_frame
	await physics_frame
	combat._landed = true
	combat.seq.time = combat.seq.current.active_end + 0.01
	var paid := [-1.0]
	combat.step_cancelled.connect(func(c: float) -> void: paid[0] = c)
	_check(combat.can_dodge(), "a landed strike can be stepped out of after its contact")
	var before: float = nen.aura.reserve
	combat.cancel()
	combat._on_stepped(Vector3.FORWARD, 1.0, true)
	_check(is_equal_approx(paid[0], PC.STEP_CANCEL_HIT_COST) and nen.aura.reserve < before,
		"and it costs %.0f AP" % PC.STEP_CANCEL_HIT_COST)

	# Ren flare received: a windup is broken.
	combat.seq.force(StrikeMove.heavy_straight())
	combat._begin(combat.seq.current)
	combat.seq.time = 0.05
	combat.on_ren_flare(target, 1.0)
	_check(not combat.striking and combat._stagger_left > 0.2, "a Ren flare breaks the player's windup")
	combat._stagger_left = 0.0
	player.moves.cancel()

	# Ren flare given: a fighter close is shoved, AP spent, cooldown starts.
	var near := Flared.new()
	near.add_to_group(&"training_dummy")
	world.add_child(near)
	near.global_position = player.global_position + player.forward() * 1.5
	nen.flare_ready_at = 0.0
	var ap: float = nen.aura.reserve
	nen.aura.set_mode(AuraState.Mode.REN)
	_check(near.flared > 0.3, "raising Ren next to a fighter flares at it (strength %.2f)" % near.flared)
	_check(nen.aura.reserve <= ap - NC.FLARE_COST + 0.01 and nen.flare_cooldown_left > 5.0,
		"it costs %.0f AP and rests %.0f s" % [NC.FLARE_COST, NC.FLARE_COOLDOWN])
	near.flared = 0.0
	nen.aura.set_mode(AuraState.Mode.TEN)
	nen.aura.set_mode(AuraState.Mode.REN)
	_check(near.flared == 0.0, "inside the cooldown Ren rises without a flare")
	nen.aura.set_mode(AuraState.Mode.TEN)
	near.queue_free()

	# Wall splat: flung into a wall, bounced off and open.
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(6, 4, 0.4)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	world.add_child(wall)
	wall.global_position = player.global_position + Vector3(0, 2, 0.9)
	await physics_frame
	var hit: Dictionary = Strike.wall_check(player, Vector3(0, 0, 6), 0.6)
	_check(not hit.is_empty() and (hit.normal as Vector3).z < -0.7, "wall_check finds the wall ahead")
	_check(Strike.wall_check(player, Vector3(0, 0, -6), 0.6).is_empty(), "and nothing behind")
	var splatted := [false]
	combat.wall_splatted.connect(func() -> void: splatted[0] = true)
	combat._wall_splat(hit)
	_check(splatted[0] and combat._stagger_left >= PC.WALL_SPLAT_OPEN - 0.01, "a splat leaves the body open")
	world.queue_free()
	await create_timer(1.5).timeout


func _blow(player: Node3D, attacker: Node3D, damage: float) -> Strike:
	var s := Strike.new()
	s.attacker = attacker
	s.base_damage = damage
	s.attacker_density = 1.0
	s.strength = 1.0
	s.impulse = 0.0
	s.direction = -player.forward()
	s.point = player.global_position + Vector3.UP * 1.2 + player.forward() * 0.2
	return s


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


## A stand-in target that can be winding up.
class Dummy extends Node3D:
	var winding := false

	func in_windup() -> bool:
		return winding

	func take_strike(_s: Strike) -> DamageModel.Result:
		return DamageModel.Result.new()


## A target that reports being in the air.
class Flyer extends Dummy:
	func is_airborne() -> bool:
		return true


## A target that records a Ren flare.
class Flared extends Node3D:
	var flared := 0.0

	func on_ren_flare(_from: Node3D, strength: float) -> void:
		flared = strength
