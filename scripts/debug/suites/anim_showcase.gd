extends RefCounted
## Animation showcase: photographs every strike and reaction of the shared
## procedural animation (ProceduralPose / CombatPose / ReactionPoses) on
## Tsumugi's body, posed directly so each key frame is exact:
## 1. every StrikeMove.Kind at load (end of anticipation), impact and
##    follow-through, from the side and three-quarters front;
## 2. the round-6 variants: charged heavy (coil and release), a Ko-kick, a
##    leaping kick out of a sprint, an air strike with the legs tucked;
## 3. a strike played in real time and frozen mid-snap, for the white strike
##    trail (a cross, a roundhouse, a Ko-kick);
## 4. reactions: Ren flare, stagger steps, roundhouse spin, low-kick buckle,
##    guard pushed back by a heavy, launched tumble (four points), the tech
##    roll, wall splat (impact, slump, push-off), and the three get-ups
##    (stand, kip-up, roll-away).
## The player is hidden and frozen; the camera rig frames Tsumugi.
##   godot --path . -- --autotest=<dir> --suite=anim_showcase

var t
var player: Player
var rig: CameraRig
var partner: SparringPartner
var pose: ProceduralPose
var _facing := PI

const SIDE := PI * 0.5
const FRONT := -0.6


func run(t_) -> void:
	t = t_
	player = t.player
	rig = player.camera_rig
	partner = player.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	if partner == null or partner.pose == null:
		t.log_line("FAIL no sparring partner to pose")
		return
	await _setup()
	await _strikes()
	await _variants()
	await _trails()
	await _reactions()
	_teardown()


func _check(ok: bool, label: String, detail := "") -> void:
	t.log_line("%s %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])


func _setup() -> void:
	var spot := Vector3(2.0, 0.0, 11.0)
	player.teleport(spot + Vector3(0, 0, 0.0), _facing)
	await t.wait(0.3)
	player.set_physics_process(false)
	player.visual.visible = false
	partner.set_physics_process(false)
	partner.global_position = spot
	partner.facing = _facing
	partner.visual.rotation.y = _facing
	for key: String in partner._w:
		partner._w[key] = 0.0
	partner.legs.weights = [0.0, 0.0]
	partner.legs.hip_shift = Vector3.ZERO
	partner.tree.set(SparringPartner.P_LOCOMOTION, 0.0)
	pose = partner.pose
	_reset_pose()
	rig.distance = 3.0
	_view(SIDE)
	await t.wait(1.2)


func _teardown() -> void:
	_reset_pose()
	partner.set_physics_process(true)
	player.visual.visible = true
	player.set_physics_process(true)


func _reset_pose() -> void:
	pose.fight = 1.0
	pose.guard = 0.0
	pose.stationary = 1.0
	pose.ko = 0.0
	pose.ko_charge = 0.0
	pose.ren = 0.0
	pose.tremble = 0.0
	pose.strike_move = null
	pose.strike_time = 0.0
	pose.strike_aim = 4.0
	pose.strike_ko = 0.0
	pose.heavy_charge = 0.0
	pose.flying = false
	pose.airborne = 0.0
	pose.ren_flare = 0.0
	pose.tumble = 0.0
	pose.tech = 0.0
	pose.wall_splat = 0.0
	pose.fall = 0.0
	pose.rise = 0.0
	pose.rise_style = 0


## Camera at `rel` yaw from straight behind the posed body.
func _view(rel: float) -> void:
	var f := Vector3(sin(_facing), 0.0, cos(_facing))
	rig.set_view(wrapf(atan2(-f.x, -f.z) + rel, -PI, PI), deg_to_rad(-6))


func _freeze_shot(label: String) -> void:
	await player.get_tree().process_frame
	await player.get_tree().process_frame
	TimeScaleCoordinator.request(&"autotest_freeze", 0.0001)
	await t.shot(label)
	await player.get_tree().process_frame
	TimeScaleCoordinator.release(&"autotest_freeze")


func _hold(move: StrikeMove, time: float) -> void:
	pose.strike_move = move
	pose.strike_time = time
	await player.get_tree().process_frame


func _moves() -> Array:
	var seq := StrikeSequencer.new()
	return [seq.jab, seq.cross, seq.hook, seq.heavy, seq.uppercut, seq.ko, seq.low_kick, seq.roundhouse,
		seq.axe_kick, seq.dash_strike, seq.air_strike, seq.air_stomp, seq.grab, seq.throw_move]


func _strikes() -> void:
	var n := 0
	for m: StrikeMove in _moves():
		n += 1
		pose.ko_charge = 0.8 if m.kind == StrikeMove.Kind.KO else 0.0
		var keys := [["load", m.windup * 0.95], ["impact", m.windup + m.extend], ["follow", m.recover_start + m.recover * 0.3]]
		for view: Array in [["side", SIDE], ["front", FRONT]]:
			_view(view[1])
			await _hold(m, 0.0)
			await t.wait(0.25)
			for key: Array in keys:
				await _hold(m, key[1])
				await _freeze_shot("a%02d_%s_%s_%s" % [n, m.id, key[0], view[0]])
		pose.strike_move = null
		await t.wait(0.2)
	_check(true, "every strike photographed", "%d moves" % n)


func _variants() -> void:
	var seq := StrikeSequencer.new()
	# Charged heavy: the coil building, full, then the release.
	_view(SIDE)
	pose.strike_move = null
	for c: float in [0.4, 1.0]:
		pose.heavy_charge = c
		await t.wait(0.8)
		await _freeze_shot("b01_heavy_charge_%d" % int(c * 100))
	_view(FRONT)
	await _freeze_shot("b02_heavy_charge_front")
	_view(SIDE)
	await _hold(seq.heavy, seq.heavy.windup + seq.heavy.extend)
	pose.heavy_charge = 0.0
	await _freeze_shot("b03_heavy_charged_release")
	pose.strike_move = null
	await t.wait(0.5)
	# Ko-kick: a roundhouse with Ko in the leg, beside a plain one.
	var rh := seq.roundhouse
	for ko: float in [0.0, 1.0]:
		pose.strike_ko = ko
		await _hold(rh, 0.0)
		await t.wait(0.3)
		await _hold(rh, rh.windup * 0.95)
		await _freeze_shot("b04_roundhouse_ko%d_chamber" % int(ko))
		await _hold(rh, rh.windup + rh.extend)
		await _freeze_shot("b05_roundhouse_ko%d_impact" % int(ko))
	pose.strike_ko = 0.0
	# Leaping kick out of a sprint.
	pose.flying = true
	await _hold(rh, 0.0)
	await t.wait(0.3)
	for key: Array in [["takeoff", rh.windup * 0.6], ["air", rh.windup + rh.extend], ["land", rh.recover_start + rh.recover * 0.5]]:
		await _hold(rh, key[1])
		await _freeze_shot("b06_flying_kick_%s" % key[0])
	pose.flying = false
	# Air strike with the legs tucked (a juggle follow-up).
	pose.airborne = 1.0
	await _hold(seq.cross, 0.0)
	await t.wait(0.4)
	await _hold(seq.cross, seq.cross.windup + seq.cross.extend)
	await _freeze_shot("b07_air_cross_tucked")
	pose.airborne = 0.0
	pose.strike_move = null
	await t.wait(0.4)


## Plays `move` in real time and freezes mid-snap: the trail behind the limb.
func _play_and_freeze(move: StrikeMove, label: String) -> void:
	await _hold(move, 0.0)
	await t.wait(0.3)
	var snap := move.windup + move.extend * 0.85
	var time := 0.0
	while time < snap:
		var dt := 1.0 / 60.0
		time += dt
		pose.strike_move = move
		pose.strike_time = time
		await player.get_tree().process_frame
	TimeScaleCoordinator.request(&"autotest_freeze", 0.0001)
	var trail := pose.trail
	var samples := 0
	if trail:
		for limb in 4:
			samples += trail.sample_count(limb)
	await t.shot(label)
	await player.get_tree().process_frame
	TimeScaleCoordinator.release(&"autotest_freeze")
	_check(trail == null or samples > 0, "%s leaves a trail" % move.id, "%d samples" % samples)
	pose.strike_move = null
	await t.wait(0.4)


func _trails() -> void:
	var seq := StrikeSequencer.new()
	_view(FRONT)
	await _play_and_freeze(seq.jab, "c01_trail_jab")
	await _play_and_freeze(seq.cross, "c02_trail_cross")
	await _play_and_freeze(seq.roundhouse, "c03_trail_roundhouse")
	pose.strike_ko = 1.0
	await _play_and_freeze(seq.roundhouse, "c04_trail_ko_kick")
	pose.strike_ko = 0.0
	pose.ko_charge = 1.0
	await _play_and_freeze(seq.ko, "c05_trail_ko_punch")
	pose.ko_charge = 0.0


func _reactions() -> void:
	_view(SIDE)
	_reset_pose()
	await t.wait(0.5)
	# Ren flare.
	pose.ren_flare = 1.0
	await t.wait(0.25)
	await _freeze_shot("d01_ren_flare_side")
	_view(FRONT)
	await _freeze_shot("d02_ren_flare_front")
	pose.ren_flare = 0.0
	await t.wait(1.0)
	_view(SIDE)
	# Stagger steps (a heavy to the chest from the front).
	pose.take_hit(Vector3(0, 0, -1), 1.2, AuraFlow.Region.TORSO, StrikeMove.Kind.HEAVY)
	for i in 3:
		await t.wait(0.12)
		await _freeze_shot("d03_stagger_%d" % i)
	await t.wait(0.6)
	# Roundhouse spin.
	_view(FRONT)
	pose.take_hit(Vector3(-1, 0, -0.2), 1.0, AuraFlow.Region.HEAD, StrikeMove.Kind.ROUNDHOUSE)
	await t.wait(0.12)
	await _freeze_shot("d04_spin")
	await t.wait(0.8)
	# Low-kick buckle.
	pose.take_hit(Vector3(-0.6, 0, -0.8), 0.8, AuraFlow.Region.LEFT_LEG, StrikeMove.Kind.LOW_KICK)
	await t.wait(0.1)
	await _freeze_shot("d05_buckle")
	await t.wait(0.8)
	# Guard pushed back by a heavy.
	_view(SIDE)
	pose.guard = 1.0
	await t.wait(0.5)
	pose.take_hit(Vector3(0, 0, -1), 0.8, AuraFlow.Region.LEFT_ARM, StrikeMove.Kind.HEAVY, true)
	await t.wait(0.09)
	await _freeze_shot("d06_guard_pushed")
	pose.guard = 0.0
	await t.wait(0.6)
	# Launched tumble, frozen at four points, then the tech roll.
	for p: float in [0.1, 0.35, 0.6, 0.9]:
		pose.tumble = p
		await t.wait(0.1)
		await _freeze_shot("d07_tumble_%02d" % int(p * 100))
	pose.tumble = 0.0
	for p: float in [0.25, 0.5, 0.8]:
		pose.fall = 0.0
		pose.tech = p
		await t.wait(0.06)
		await _freeze_shot("d08_tech_%02d" % int(p * 100))
	pose.tech = 0.0
	await t.wait(0.5)
	# Wall splat.
	for p: float in [0.1, 0.5, 0.8]:
		pose.wall_splat = p
		await t.wait(0.06)
		await _freeze_shot("d09_splat_%02d" % int(p * 100))
	pose.wall_splat = 0.0
	await t.wait(0.5)
	# The three get-ups.
	for style in 3:
		pose.rise_style = style
		pose.fall = 1.0
		pose.rise = 0.0
		await t.wait(0.4)
		for r: float in [0.3, 0.55, 0.8]:
			pose.rise = r
			await t.wait(0.05)
			await _freeze_shot("d10_getup%d_%02d" % [style, int(r * 100)])
		pose.rise = 1.0
		await t.wait(0.3)
		pose.fall = 0.0
		pose.rise = 0.0
	_reset_pose()
	_check(true, "every reaction photographed")
