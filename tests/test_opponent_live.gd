extends SceneTree
## Round-6 reactions on a real sparring partner body (headless, in a tiny
## world): a Ren flare shoves it and breaks its windup (less through its own
## Ren), Ren armour shrugs off a light blow but not a heavy, a launch sends it
## tumbling until it lands and techs or lies, juggle blows re-lift it, a body
## knocked into a wall splats, and the flare it raises itself reaches a body
## in front of it. Run headless:
##   godot --headless --path . --script res://tests/test_opponent_live.gd

const DT := 1.0 / 60.0

var _failures := 0
var _checks := 0
var _world: Node3D
## SparringPartner.Act, read at run time (a -s script compiles before the
## autoloads the partner names exist, so it can't name the class).
var _act := {}


func _initialize() -> void:
	await process_frame
	root.get_node("Settings").autotest = true
	_world = Node3D.new()
	_world.name = "World"
	root.add_child(_world)
	current_scene = _world
	_box(Vector3(0, -0.5, 0), Vector3(40, 1, 40))
	_act = (load("res://scripts/opponent/sparring_partner.gd") as GDScript).get_script_constant_map()["Act"]
	await _test_flare_received()
	await _test_armour()
	await _test_launch_and_tumble()
	await _test_wall_splat()
	await _test_own_flare()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	_world.queue_free()
	await process_frame
	await process_frame
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	_world.add_child(body)
	return body


func _partner(level := 2) -> Node3D:
	var p: Node3D = (load("res://scripts/opponent/sparring_partner.gd") as GDScript).new()
	p.set(&"level", level)
	p.set(&"home", Vector3.ZERO)
	_world.add_child(p)
	p.call(&"place", Vector3.ZERO, 0.0)
	for i in 20:
		await physics_frame
	return p


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _strike(damage: float, direction: Vector3, knockback := Vector3.ZERO, launch := false) -> Strike:
	var s := Strike.new()
	s.base_damage = damage
	s.attacker_density = 1.0
	s.strength = 1.0
	s.impulse = 10.0
	s.direction = direction.normalized()
	s.point = Vector3(0, 1.15, 0) - s.direction * 0.2
	s.knockback = knockback
	if "launch" in s:
		s.set(&"launch", launch)
	return s


func _test_flare_received() -> void:
	var p := await _partner()
	var from := Node3D.new()
	_world.add_child(from)
	from.global_position = Vector3(0, 0, -1.2)
	p.velocity = Vector3.ZERO
	p.call(&"on_ren_flare", from, 1.0)
	var pushed: float = p.velocity.z
	_check(pushed > 3.0, "a Ren flare shoves the partner off (%.1f m/s)" % pushed)
	await _frames(40)
	p.call(&"_start_move", OpponentBrain.Move.HEAVY, AuraFlow.Region.TORSO, false)
	_check(int(p.get(&"act")) == _act.TELL, "winding up a heavy")
	p.call(&"on_ren_flare", from, 0.9)
	_check(int(p.get(&"act")) == _act.STAGGER, "the flare breaks the windup: it staggers back")
	await _frames(60)
	# Its own Ren braces against a flare.
	var aura: AuraState = p.get(&"aura")
	aura.set_mode(AuraState.Mode.REN)
	aura.ren_drive = 1.0
	aura.ren_power = 1.0
	p.velocity = Vector3.ZERO
	p.call(&"on_ren_flare", from, 1.0)
	var braced: float = p.velocity.z
	_check(braced < pushed * 0.75, "its own Ren meets the flare: shoved less (%.1f vs %.1f)" % [braced, pushed])
	aura.set_mode(AuraState.Mode.TEN)
	from.queue_free()
	p.queue_free()
	await _frames(2)


func _test_armour() -> void:
	var p := await _partner()
	var aura: AuraState = p.get(&"aura")
	aura.set_mode(AuraState.Mode.REN)
	aura.ren_drive = 1.0
	aura.ren_power = 0.9
	p.call(&"take_strike", _strike(6.0, Vector3(0, 0, 1)))
	_check(int(p.get(&"act")) != _act.STAGGER, "in Ren a light blow doesn't flinch it (armour)")
	await _frames(30)
	var heavy := _strike(16.0, Vector3(0, 0, 1))
	heavy.move = StrikeMove.heavy_straight()
	var hr: DamageModel.Result = p.call(&"take_strike", heavy)
	_check(int(p.get(&"act")) == _act.STAGGER, "a heavy still staggers it through Ren (%.1f dmg)" % hr.damage)
	aura.set_mode(AuraState.Mode.TEN)
	p.queue_free()
	await _frames(2)


func _test_launch_and_tumble() -> void:
	var p := await _partner()
	var pose: ProceduralPose = p.get(&"pose")
	p.call(&"take_strike", _strike(8.0, Vector3(0, 0, 1), Vector3(0, 5.0, 0.5), true))
	await _frames(2)
	_check(bool(p.get(&"_launched")), "a launch sends it into the air")
	var last := 0.0
	var monotonic := true
	var peak := 0.0
	var landed := false
	for i in 120:
		await physics_frame
		var tumble := pose.tumble
		if tumble > 0.0 and tumble + 0.001 < last:
			monotonic = false
		if tumble > 0.0:
			last = tumble
		peak = maxf(peak, p.global_position.y)
		if not bool(p.get(&"_launched")) and i > 5:
			landed = true
			break
	_check(peak > 0.6, "it rises off the floor (%.2f m)" % peak)
	_check(monotonic and last > 0.5, "the tumble turns one way only, through the arc (to %.2f)" % last)
	_check(landed, "and lands")
	await _frames(12)
	var teched: bool = float(p.get(&"_tech_t")) >= 0.0
	var lying: bool = float(p.get(&"_down_t")) >= 0.0
	_check(teched or lying, "then techs up or lies to get up (%s)" % ("tech" if teched else "lying"))
	var untouchable: DamageModel.Result = p.call(&"take_strike", _strike(8.0, Vector3(0, 0, 1)))
	_check(untouchable.damage == 0.0, "untouchable while rolling up or down")
	await _frames(150)
	_check(int(p.get(&"act")) != _act.STAGGER and pose.tech == 0.0 and pose.fall == 0.0,
		"back on its feet afterwards")
	# Juggled: a second lift while still up re-lifts it, and counts.
	p.call(&"take_strike", _strike(8.0, Vector3(0, 0, 1), Vector3(0, 5.0, 0.0), true))
	await _frames(12)
	var juggle := _strike(4.0, Vector3(0, 0, 1), Vector3(0, 3.0, 0.0))
	if "juggle_count" in juggle:
		juggle.set(&"juggle_count", 1)
	p.call(&"take_strike", juggle)
	_check(int(p.get(&"_juggled")) == 1 and p.velocity.y > 1.0, "a juggle blow re-lifts the launched body")
	await _frames(180)
	p.queue_free()
	await _frames(2)


func _test_wall_splat() -> void:
	var p := await _partner()
	var wall := _box(Vector3(0, 1.5, 1.6), Vector3(4, 3, 0.4))
	await _frames(2)
	var s := _strike(14.0, Vector3(0, 0, 1), Vector3(0, 0.0, 6.0))
	s.impulse = 400.0
	p.call(&"take_strike", s)
	var splatted := false
	for i in 40:
		await physics_frame
		if float(p.get(&"_splat_t")) >= 0.0:
			splatted = true
			break
	_check(splatted, "knocked hard into a wall, it splats against it")
	if splatted:
		var pose: ProceduralPose = p.get(&"pose")
		await _frames(30)
		_check(pose.wall_splat > 0.2 and int(p.get(&"act")) == _act.STAGGER, "and slumps there, open")
	await _frames(90)
	wall.queue_free()
	p.queue_free()
	await _frames(2)


## A stand-in for whoever it flares at: records the flare it receives.
class Target extends CharacterBody3D:
	var got := -1.0
	func on_ren_flare(_from: Node3D, strength: float) -> void:
		got = strength


func _test_own_flare() -> void:
	var p := await _partner()
	var target := Target.new()
	_world.add_child(target)
	target.global_position = Vector3(0, 0, 1.3)
	p.set(&"opponent", target)
	_check(bool(p.call(&"flare_ready")), "fresh and rested, a flare is ready")
	_check(bool(p.call(&"_do_flare")), "it raises Ren as a flare")
	_check(target.got > 0.3, "the flare reaches the body in front of it (%.2f)" % target.got)
	var pose: ProceduralPose = p.get(&"pose")
	_check(not bool(p.call(&"flare_ready")), "then it rests (cooldown)")
	await _frames(3)
	_check(pose.ren_flare > 0.5 or float(p.get(&"_flare_pose")) > 0.0, "the open-chest flare pose shows")
	p.set(&"opponent", null)
	target.queue_free()
	p.queue_free()
	await _frames(2)
