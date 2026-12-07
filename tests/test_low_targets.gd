extends SceneTree
## Real blows on low targets, on a real Player body: the strike assist sees a
## target's own height (its colliders, or an aim_point()), so a jab, a kick or
## a Ko blow thrown at a 0.5 m sealed chest or a low conjured beast aims down
## at it (CombatPose bends the body over a downward punch, the kick drops to
## the shin line) and the swept fist or shin actually meets it. Standing
## targets (a training post, Tsumugi) are aimed at exactly as before. Run:
##   godot --headless --path . --script res://tests/test_low_targets.gd

const R := AuraFlow.Region
const K := StrikeMove.Kind
const HOME := Vector3(0, 0, 0)

var _failures := 0
var _checks := 0
var world: Node3D
var player
var combat
var flow: AuraFlow
var island: Node
## Scripts that name autoloads, loaded once they exist.
var Dressing: GDScript
var Source: GDScript
var Beast: GDScript


func _initialize() -> void:
	await process_frame
	root.get_node("Settings").autotest = true
	Dressing = load("res://scripts/island/slips/slip_dressing.gd")
	Source = load("res://scripts/island/slips/slip_source.gd")
	Beast = load("res://scripts/island/slips/slip_beast.gd")
	island = root.get_node("Island")
	island.change_scenes = false
	island.go_to_island("")
	island.request_arrive("you", "Haru")
	island.state.step(IslandRules.ARRIVAL_GRACE + 1.0)
	world = Node3D.new()
	world.name = "World"
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0, -0.5, 0)
	world.add_child(floor_body)
	player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	world.add_child(player)
	for i in 12:
		await physics_frame
	combat = player.combat
	flow = player.nen.flow
	player.nen.read_input = false

	await _test_chest()
	await _test_real_sealed_chest()
	await _test_jab_from_standing_range()
	await _test_beast()
	await _test_stave()
	await _test_board_stand()
	await _test_dummy()
	await _test_partner()
	_test_aim_reads_height()

	print("%d/%d checks passed" % [_checks - _failures, _checks])
	world.queue_free()
	_stop_audio(root)
	await create_timer(1.5).timeout
	quit(1 if _failures > 0 else 0)


## A jab thrown from where it reaches a standing body (1.25 m) still reaches
## the chest: the step-in closes the reach the downward bend spends (the
## windowed playtest's plain jab fell short from there).
func _test_jab_from_standing_range() -> void:
	var chest := Recorder.new()
	chest.add_child(Dressing.chest())
	world.add_child(chest)
	chest.add_to_group(&"strike_target")
	var got := await _swing(K.JAB, chest, 1.25)
	var s: Strike = got.strike
	_check(s != null and s.move.kind == K.JAB, "chest: a jab from 1.25 m steps in and lands (point y %s)" % _y(s))
	chest.queue_free()
	await process_frame


# --- Low targets ---------------------------------------------------------------

## The chest's own collider (SlipDressing.chest, 0.52 m) under a stand-in that
## records the blows like any strike target.
func _test_chest() -> void:
	var chest := Recorder.new()
	chest.add_child(Dressing.chest())
	world.add_child(chest)
	chest.add_to_group(&"strike_target")
	for kind: int in [K.JAB, K.CROSS, K.HEAVY, K.LOW_KICK, K.ROUNDHOUSE, K.AXE_KICK]:
		var got := await _swing(kind, chest, _range(kind))
		var s: Strike = got.strike
		_check(s != null and s.move.kind == kind and s.point.y < 0.75,
			"chest: a %s lands on the 0.52 m chest (point y %s, limb low %.2f m)" % [_name(kind), _y(s), got.low])
		if s:
			_check(s.base_damage >= s.move.damage * 0.95 and s.move.region == _limb_region(kind),
				"  with the move's full damage (%.1f of %.1f) from its own limb" % [s.base_damage, s.move.damage])
	var ko := await _swing(K.KO, chest, 1.25, 0.9)
	var ks: Strike = ko.strike
	_check(ks != null and ks.ko_charge > 0.8 and ks.caption.contains("KO") and ks.point.y < 0.75,
		"chest: a Ko blow lands on it carrying the charge (%s, point y %s)" % [ks.caption if ks else "-", _y(ks)])
	var kok := await _swing(K.ROUNDHOUSE, chest, 1.25, 0.9)
	var kks: Strike = kok.strike
	_check(kks != null and kks.ko_charge > 0.8 and kks.point.y < 0.75,
		"chest: a Ko kick lands on it carrying the charge (point y %s)" % _y(kks))
	chest.queue_free()
	await physics_frame


## The real sealed SlipSource: a plain jab rings off its seal, a Ko jab
## tears it (the bug: neither ever reached the chest).
func _test_real_sealed_chest() -> void:
	var sealed: Node3D = Source.new()
	sealed.source = &"sealed"
	sealed.set_slip(&"hollow_mask")
	world.add_child(sealed)
	await physics_frame
	var plain := await _swing(K.JAB, sealed, _range(K.JAB))
	var ps: Strike = plain.strike
	_check(ps != null and sealed.sealed, "sealed chest: a plain jab reaches it and rings off the seal (point y %s)" % _y(ps))
	var need: float = sealed.ko_needed()
	var ko := await _swing(K.KO, sealed, 1.25, 0.95)
	var ks: Strike = ko.strike
	_check(ks != null and not sealed.sealed,
		"sealed chest: a Ko jab tears the seal (charge %.2f, needs %.2f)" % [ks.ko_charge if ks else 0.0, need])
	sealed.queue_free()
	await physics_frame


## A SlipBeast hovering at its own height, held still (no wandering, no
## lunges) so the blows are the only thing tested.
func _test_beast() -> void:
	var beast: Node3D = Beast.new()
	beast.carried = &"ember_seed"
	world.add_child(beast)
	await physics_frame
	beast.set_physics_process(false)
	beast.global_position = HOME + Vector3(0, Beast.HOVER, 0) + _ahead() * 1.35
	for kind: int in [K.JAB, K.CROSS, K.LOW_KICK, K.ROUNDHOUSE]:
		var before: float = beast.health
		var got := await _swing(kind, beast, _range(kind) + 0.1)
		var s: Strike = got.strike
		_check(s != null and s.move.kind == kind and beast.health < before,
			"beast: a %s lands on it (point y %s, health %.0f -> %.0f)" % [_name(kind), _y(s), before, beast.health])
		beast.health = beast.max_health
	var ko := await _swing(K.KO, beast, 1.35, 0.9)
	var ks: Strike = ko.strike
	_check(ks != null and ks.ko_charge > 0.8, "beast: a Ko blow lands on it (point y %s)" % _y(ks))
	beast.queue_free()
	await physics_frame


## A stave in hand: its chop and cut (the jab and cross while holding it) are
## swept along the stave; aimed low, the body bends and the stave comes down
## onto the chest. Shu-coated, the blow says SHU.
func _test_stave() -> void:
	var chest := Recorder.new()
	chest.add_child(Dressing.chest())
	world.add_child(chest)
	chest.add_to_group(&"strike_target")
	chest.global_position = HOME + _ahead() * 1.4
	for kind: int in [K.JAB, K.CROSS]:
		var stave: Variant = await _fresh_stave()
		_check(combat.hands.holding, "a stave is in hand")
		var move: StrikeMove = combat.hands.swing_chop if kind == K.JAB else combat.hands.swing_cut
		var got := await _swing_move(move, chest, 1.4)
		var s: Strike = got.strike
		_check(s != null and s.point.y < 0.8, "stave: the %s lands on the chest (point y %s)" % ["chop" if kind == K.JAB else "cut", _y(s)])
		await _drop(stave)
	# Shu: the coat spreads over the stave, and the coated chop says so.
	var coated_stave: Variant = await _fresh_stave()
	player.nen.shu_on = true
	for i in 120:
		await physics_frame
	var coat: float = combat.hands.coat
	var coated := await _swing_move(combat.hands.swing_chop, chest, 1.4)
	var cs: Strike = coated.strike
	_check(cs != null and cs.caption.contains("SHU") and cs.point.y < 0.8,
		"stave: a Shu-coated chop lands on it as SHU (coat %.2f, %s, point y %s)" % [coat, cs.caption if cs else "none", _y(cs)])
	player.nen.shu_on = false
	await _drop(coated_stave)
	chest.queue_free()
	await physics_frame


## A new stave put in the player's hand (a bare one may snap on a blow).
func _fresh_stave() -> Node3D:
	var stave: Node3D = load("res://scripts/combat/held_object.gd").new()
	stave.kind = 0 # HeldObject.Kind.STICK
	world.add_child(stave)
	stave.global_position = HOME + Vector3(0.6, 0.3, 0)
	await physics_frame
	combat.hands.pick_up(stave)
	for i in 10:
		await physics_frame
	return stave


func _drop(stave: Variant) -> void:
	if combat.hands.holding:
		combat.hands.drop()
	# A snapped stave is let go of on the hands' next frame (the jab and
	# cross come back then): only free it after that.
	await physics_frame
	await physics_frame
	if is_instance_valid(stave):
		stave.queue_free()


## The breaking stand (boards across two 0.74 m pillars): a Ten cross goes
## down onto the boards and takes some; a stave's chop meets them too.
func _test_board_stand() -> void:
	var stand: Node3D = load("res://scripts/combat/held_object_stack.gd").new()
	stand.auto_restack = false
	world.add_child(stand)
	await physics_frame
	var got := await _swing(K.CROSS, stand, 1.2)
	var s: Strike = got.strike
	_check(s != null and stand.remaining < stand.board_count,
		"board stand: a cross lands on the boards and breaks %d (point y %s)" % [stand.board_count - stand.remaining, _y(s)])
	stand.restack()
	var stave: Variant = await _fresh_stave()
	var chop := await _swing_move(combat.hands.swing_chop, stand, 1.4)
	var cs: Strike = chop.strike
	_check(cs != null and stand.last_force > 0.0, "board stand: a stave chop lands on it (point y %s)" % _y(cs))
	await _drop(stave)
	_check(combat.seq.move_of_kind(K.JAB) == combat.hands._plain_jab and combat.seq.cross == combat.hands._plain_cross,
		"the stave gone (snapped or dropped), the jab and cross are the fists' again")
	stand.queue_free()
	await physics_frame


# --- Standing targets (regression) --------------------------------------------

func _test_dummy() -> void:
	var dummy: Node3D = load("res://scripts/combat/training_dummy.gd").new()
	world.add_child(dummy)
	dummy.global_position = HOME + _ahead() * 1.3
	await physics_frame
	for kind: int in [K.JAB, K.CROSS, K.HEAVY, K.ROUNDHOUSE]:
		dummy.last_result = null
		var got := await _swing(kind, dummy, _range(kind))
		var s: Strike = got.strike
		var r: DamageModel.Result = dummy.last_result
		_check(s != null and r != null and r.damage > 0.0 and s.point.y > 0.9,
			"dummy: a %s lands at body height (point y %s, %s)" % [_name(kind), _y(s), _region(r)])
		if r and kind != K.ROUNDHOUSE:
			_check(r.region == R.TORSO or r.region == R.HEAD, "  on the head or torso (%s)" % _region(r))
	dummy.queue_free()
	await physics_frame


func _test_partner() -> void:
	var partner: Node3D = load("res://scripts/opponent/sparring_partner.gd").new()
	partner.home = HOME + _ahead() * 1.3
	partner.home_yaw = atan2(-_ahead().x, -_ahead().z)
	world.add_child(partner)
	await physics_frame
	partner.set_physics_process(false)
	partner.global_position = partner.home
	for i in 4:
		await physics_frame
	var got := await _swing(K.JAB, partner, 1.3)
	var s: Strike = got.strike
	_check(s != null and s.point.y > 1.0, "Tsumugi: a jab still lands high on a standing body (point y %s)" % _y(s))
	var aim: float = combat._aim_height
	_check(aim > CombatPose.LOW_AIM_FROM, "  aimed as before, not down (%.0f cm)" % aim)
	partner.queue_free()
	await physics_frame


## The aim reads the target's height: low ones get a downward aim past the
## standing clamp, standing ones the old head/body aim.
func _test_aim_reads_height() -> void:
	var chest := Recorder.new()
	chest.add_child(Dressing.chest())
	world.add_child(chest)
	var post := Recorder.new()
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.height = 1.8
	cyl.radius = 0.3
	shape.shape = cyl
	shape.position.y = 0.9
	body.add_child(shape)
	post.add_child(body)
	world.add_child(post)
	var top_chest: float = Strike.body_span(chest).y
	var top_post: float = Strike.body_span(post).y
	_check(absf(top_chest - 0.52) < 0.02, "the chest's top read from its collider (%.2f m)" % top_chest)
	_check(absf(top_post - 1.8) < 0.02, "a standing body's top (%.2f m)" % top_post)
	var low: float = combat._aim_at_target(chest, 1.0)
	var high: float = combat._aim_at_target(post, 1.0)
	_check(low < CombatPose.LOW_AIM_FROM - 30.0, "a chest is aimed well down (%.0f cm)" % low)
	_check(high >= combat.aim_low - 6.0 and high <= combat.aim_high + 10.0, "a standing body as before (%.0f cm)" % high)
	_check(CombatPose.low_of(low) > 0.5 and CombatPose.low_of(high) == 0.0, "the pose bends down only for the low one")
	# Hatsu aim (seekers, carriers' contact points) goes down to a low target
	# too, and stays at a standing body's chest.
	var ec: GDScript = load("res://scripts/hatsu/compose/carriers/ec_carrier.gd")
	var bt: GDScript = load("res://scripts/hatsu/compose/carriers/bt_carrier.gd")
	var on_chest: Vector3 = ec.aim_point_of(chest)
	var on_post: Vector3 = ec.aim_point_of(post)
	_check(on_chest.y > 0.2 and on_chest.y < 0.52, "Hatsu aims into the chest (%.2f m), not over it" % on_chest.y)
	_check(is_equal_approx(on_post.y, post.global_position.y + Strike.CHEST_HEIGHT), "and at a standing body's chest as before (%.2f m)" % on_post.y)
	_check(bt.aim_point(chest).is_equal_approx(on_chest), "body-technique carriers agree")
	var beast: Node3D = Beast.new()
	beast.carried = &"ember_seed"
	world.add_child(beast)
	beast.set_physics_process(false)
	beast.global_position = Vector3(5, Beast.HOVER, 5)
	var span := Strike.body_span(beast)
	var on_beast := Strike.aim_point(beast)
	_check(on_beast.y > span.x and on_beast.y < span.y,
		"a beast is aimed inside its body (%.2f m in %.2f..%.2f), not at a man's chest over it" % [on_beast.y, span.x, span.y])
	beast.queue_free()
	chest.queue_free()
	post.queue_free()


# --- Helpers ---------------------------------------------------------------------

## Throws `kind` at `target` standing `distance` m ahead from HOME (Ko charge
## `ko` gathered first) and waits it out. Returns {strike (the last blow that
## landed, or null), low (the striking limb's lowest point in its active
## frames, m)}.
func _swing(kind: int, target: Node3D, distance: float, ko := 0.0) -> Dictionary:
	await _stand_before(target, distance)
	combat.seq.combo = 0
	if ko > 0.0:
		flow.ko_charge = ko
		flow.ko_region = R.TORSO
	return await _run_move(combat.seq.move_of_kind(kind), distance)


## As _swing, for a move not in the sequencer's set (a stave's swings).
func _swing_move(move: StrikeMove, target: Node3D, distance: float) -> Dictionary:
	await _stand_before(target, distance)
	return await _run_move(move, distance)


## Puts `target` `distance` m ahead (first, so the player never lands on or
## in it), the player at HOME settled on the floor and facing it, nothing
## running.
func _stand_before(target: Node3D, distance: float) -> void:
	combat.cancel()
	player.moves.cancel()
	var ahead := _ahead()
	var spot := HOME + ahead * distance
	target.global_position = Vector3(spot.x, target.global_position.y, spot.z)
	target.look_at(Vector3(HOME.x, target.global_position.y, HOME.z), Vector3.UP, true)
	for i in 5:
		player.velocity = Vector3.ZERO
		player.global_position = HOME
		await physics_frame
	for i in 40:
		await physics_frame
		if i > 20 and player.is_on_floor():
			break
	player.face(atan2(ahead.x, ahead.z))
	combat.last_strike = null
	combat.seq.cancel()


func _run_move(move: StrikeMove, distance: float) -> Dictionary:
	var kind := move.kind
	combat.seq.force(move)
	combat._begin(move)
	var low := INF
	var frames := 0
	while combat.striking and frames < 120:
		await physics_frame
		frames += 1
		if combat.seq.current == move and move.is_active(combat.seq.time):
			for p: Vector3 in combat._limb_points(move):
				low = minf(low, p.y)
	flow.ko_charge = 0.0
	print("  [%s at %.2f m: aim %.0f cm, limb low %.2f m, feet y %.2f]" % [_name(kind), distance, combat._aim_height, low, player.global_position.y])
	return {"strike": combat.last_strike, "low": low}


## Where a player stands to throw `kind` at something (m, centre to centre):
## the jab and the low kick are short, the rest reach on.
func _range(kind: int) -> float:
	return 1.05 if kind == K.JAB or kind == K.LOW_KICK else 1.25


func _limb_region(kind: int) -> int:
	return combat.seq.move_of_kind(kind).region


## The camera's flat forward: where the strike assist looks with no stick input.
func _ahead() -> Vector3:
	var f: Vector3 = -player.camera_rig.get_planar_basis().z
	f.y = 0.0
	return f.normalized()


func _name(kind: int) -> String:
	return str(StrikeMove.Kind.keys()[kind]).to_lower()


func _y(s: Strike) -> String:
	return "%.2f" % s.point.y if s else "none"


func _region(r: DamageModel.Result) -> String:
	if r == null:
		return "no result"
	return "region %s, %.1f dmg" % [str(R.keys()[r.region]) if r.region >= 0 else "-", r.damage]


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _stop_audio(node: Node) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer3D:
		node.stop()
		node.stream = null
	for c in node.get_children():
		_stop_audio(c)


## A strike target that keeps every blow and answers like a plain body.
class Recorder extends Node3D:
	var strikes: Array[Strike] = []

	func take_strike(s: Strike) -> DamageModel.Result:
		strikes.append(s)
		var r := DamageModel.resolve(s.base_damage, s.attacker_density, 1.0, s.strength)
		r.region = AuraFlow.Region.TORSO
		return r
