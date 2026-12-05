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
	await _test_knowledge_on_the_player()
	await _test_counter_window()
	await _test_false_tell_and_cloak()
	await _test_master_heavy_leaves_it_open()
	await _test_master_predicted_parry()
	await _test_master_punishes_a_whiff()
	await _test_master_bites_a_feint()
	await _test_master_breaks_a_held_guard()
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


## A stand-in for the local player in the knowledge tests: in group
## "player", with a step that can be put mid-dodge (PlayerMoves duck-typed).
class Fake extends CharacterBody3D:
	var moves := FakeMoves.new()
	func _ready() -> void:
		add_to_group(&"player")


class FakeMoves extends RefCounted:
	var state := 0
	var invuln := false
	func invulnerable() -> bool:
		return invuln


func _knowing_partner() -> Array:
	var p := await _partner(2)
	var who := Fake.new()
	_world.add_child(who)
	who.global_position = Vector3(0, 0, 2.0)
	p.set(&"opponent", who)
	var watch: RefCounted = p.get(&"watch")
	watch.set(&"book", HatsuKnowledge.Book.new()) # never the player's file
	watch.begin(who)
	return [p, who, watch]


## KnowledgeWatch on her silk landing on the player: an unknown move in full,
## a known one braced, a dodge step clear of it only once it is known, an
## armed Cocoon they never saw laid +15 %, and a bout counted in the book.
func _test_knowledge_on_the_player() -> void:
	var got: Array = await _knowing_partner()
	var p: Node3D = got[0]
	var who: Fake = got[1]
	var watch: RefCounted = got[2]
	var hatsu: OpponentHatsu = p.get(&"hatsu")
	_check(watch.active and watch.you.bouts == 1 and watch.mine.bouts == 1, "a bout begins both records (you of her, her of you)")
	_check((p.get(&"brain") as OpponentBrain).knowledge == watch.mine, "her brain reads her record of your Hatsu")
	var line_i := hatsu.index_of(OpponentHatsu.LINE)
	var contact := HatsuContact.new()
	contact.target = who
	contact.caster = p
	contact.move = hatsu.design.moves[line_i]
	var unknown := float(p.call(&"hatsu_factor_on", contact, line_i))
	_check(unknown > 0.98, "Spindle Line unknown: it lands all but in full (only a first bout's familiarity: %.3f)" % unknown)
	who.moves.state = 1
	watch.step(DT)
	_check(float(p.call(&"hatsu_factor_on", contact, line_i)) > 0.0, "a dodge step outside its i-frames doesn't beat an unknown move")
	who.moves.state = 0
	watch.step(0.3) # Past the step's grace.
	watch.you.gyo_read(contact.move, 3.0, 1.0)
	var braced := float(p.call(&"hatsu_factor_on", contact, line_i))
	_check(braced < 0.85 and braced >= 0.79, "read in full: braced against it (%.2f)" % braced)
	who.moves.state = 1
	watch.step(DT)
	_check(float(p.call(&"hatsu_factor_on", contact, line_i)) == 0.0 and watch.read_dodges == 1, "known: the whole step is clear of it (wider i-frames)")
	who.moves.state = 0
	watch.step(0.3)
	var cocoon_i := hatsu.index_of(OpponentHatsu.COCOON)
	var aura: AuraState = p.get(&"aura")
	aura.reserve = aura.stats.reserve_max
	_check(hatsu.use(OpponentHatsu.COCOON), "Cocoon is armed")
	var trap := hatsu.trap_ids[cocoon_i]
	_check(trap != 0 and watch.you.traps.has(trap) and watch.you.trap_known(trap), "armed in plain sight: the player knows it lies there")
	var c2 := HatsuContact.new()
	c2.target = who
	c2.caster = p
	c2.move = hatsu.design.moves[cocoon_i]
	var open := float(p.call(&"hatsu_factor_on", c2, cocoon_i))
	_check(open > 0.97 and open <= 1.0, "a Cocoon they saw armed lands plain (%.2f)" % open)
	hatsu.disarm(OpponentHatsu.COCOON)
	await _frames(1)
	hatsu.cloak = 0.9
	(hatsu._cooldown as Array)[cocoon_i] = 0.0
	_check(hatsu.use(OpponentHatsu.COCOON), "armed again, under In")
	var hidden_trap := hatsu.trap_ids[cocoon_i]
	_check(hidden_trap != trap and not watch.you.trap_known(hidden_trap), "laid under In: a fresh trap the player doesn't know")
	var sprung := float(p.call(&"hatsu_factor_on", c2, cocoon_i))
	_check(sprung > open * 1.1, "springs on someone who never saw it: +15 %% (%.2f)" % sprung)
	hatsu.cloak = 0.0
	hatsu.cancel()
	p.call(&"reset_to", Vector3.ZERO, 0.0)
	_check(not watch.active, "the bout's end closes the watch")
	who.queue_free()
	p.queue_free()
	await _frames(2)


## A clean light blow breaks a tell the player knows (the counter window);
## an unknown tell needs a real hit to break.
func _test_counter_window() -> void:
	var got: Array = await _knowing_partner()
	var p: Node3D = got[0]
	var who: Fake = got[1]
	var watch: RefCounted = got[2]
	var hatsu: OpponentHatsu = p.get(&"hatsu")
	var light := _strike(4.0, Vector3(0, 0, -1))
	light.attacker = who
	_check(bool(p.call(&"use_hatsu", OpponentHatsu.LINE)), "she begins the name")
	await _frames(2)
	p.call(&"take_strike", light)
	_check(int(p.get(&"act")) == _act.HATSU_TELL, "unknown: a light blow doesn't break her tell")
	p.call(&"_cancel_move")
	await _frames(30)
	watch.you.gyo_read(hatsu.move_of(OpponentHatsu.LINE), 3.0, 1.0)
	(hatsu._cooldown as Array)[hatsu.index_of(OpponentHatsu.LINE)] = 0.0
	_check(bool(p.call(&"use_hatsu", OpponentHatsu.LINE)), "she begins it again")
	await _frames(2)
	_check(float(p.call(&"hatsu_tell_progress")) >= 0.0 and not (p.call(&"telling_move") as Dictionary).is_empty(), "the tell is exposed for the glyph")
	var light2 := _strike(4.0, Vector3(0, 0, -1))
	light2.attacker = who
	p.call(&"take_strike", light2)
	_check(int(p.get(&"act")) == _act.STAGGER, "known: the same light blow breaks the tell (the counter window)")
	_check(int(hatsu.uses.get(OpponentHatsu.LINE, 0)) == 0, "and the line never goes out")
	p.call(&"reset_to", Vector3.ZERO, 0.0)
	who.queue_free()
	p.queue_free()
	await _frames(2)


## A false tell: the name begun and broken off, no move spent. A cast under
## In teaches the player nothing of what it is, but her spoken name still
## gives away the rule (Spoken Name).
func _test_false_tell_and_cloak() -> void:
	var got: Array = await _knowing_partner()
	var p: Node3D = got[0]
	var who: Fake = got[1]
	var watch: RefCounted = got[2]
	var hatsu: OpponentHatsu = p.get(&"hatsu")
	_check(bool(p.call(&"_start_hatsu", OpponentHatsu.LINE, true, false)), "a false tell begins")
	var broke := false
	for i in 90:
		await physics_frame
		if int(p.get(&"act")) != _act.HATSU_TELL:
			broke = true
			break
	_check(broke and int(hatsu.uses.get(OpponentHatsu.LINE, 0)) == 0, "it is broken off before the name ends; nothing goes out")
	_check(watch.you.tells == 1 and watch.you.feints == 1, "the player saw a tell come to nothing")
	p.call(&"_cancel_move")
	await _frames(40)
	(hatsu._cooldown as Array)[hatsu.index_of(OpponentHatsu.LINE)] = 0.0
	(p.get(&"aura") as AuraState).reserve = (p.get(&"aura") as AuraState).stats.reserve_max
	_check(bool(p.call(&"_start_hatsu", OpponentHatsu.LINE, false, true)), "a cast under In begins")
	_check(hatsu.cloak > 0.3, "the cast is cloaked (%.2f)" % hatsu.cloak)
	var fired := false
	for i in 120:
		await physics_frame
		if int(hatsu.uses.get(OpponentHatsu.LINE, 0)) > 0:
			fired = true
			break
	var line := hatsu.move_of(OpponentHatsu.LINE)
	_check(fired, "the cloaked line goes out")
	_check(watch.you.facet(line, HatsuKnowledge.Facet.CARRIER) == 0.0, "eyes without Gyo learn nothing of what it is")
	_check(watch.you.facet(line, HatsuKnowledge.Facet.CONDITIONS) > 0.0, "but her spoken name gives the rule away (In hides aura, not a voice)")
	p.call(&"reset_to", Vector3.ZERO, 0.0)
	who.queue_free()
	p.queue_free()
	await _frames(2)


# --- MASTER on a real body --------------------------------------------------------------

## A stand-in boxer for the MASTER checks: the partner reads its `combat`
## (striking, guarding, the strike signals) and hits it through receive_strike.
class Boxer extends CharacterBody3D:
	var combat := BoxerCombat.new()
	func _ready() -> void:
		add_child(combat)


class BoxerCombat extends Node:
	signal strike_started(move: StrikeMove)
	signal struck(target: Object, result: DamageModel.Result)
	signal guard_broken()
	signal hurt(result: DamageModel.Result)
	var guarding := false
	var striking := false
	var health := 100.0
	var max_health := 100.0
	var took := 0
	func receive_strike(_strike: Strike) -> DamageModel.Result:
		var r := DamageModel.Result.new()
		r.blocked = guarding
		r.damage = 0.0 if guarding else 1.0 # Nobody is beaten here.
		took += 1
		return r
	func on_parried(_by: Node3D) -> void:
		striking = false


## A MASTER partner in a bout against a Boxer `distance` in front of it,
## past the bow, its own initiative off (autonomous) until a check wants it.
func _master_bout(distance := 1.3, level := 3) -> Array:
	var p: Node3D = (load("res://scripts/opponent/sparring_partner.gd") as GDScript).new()
	p.set(&"max_level", 3)
	p.set(&"level", level)
	p.set(&"home", Vector3.ZERO)
	_world.add_child(p)
	p.call(&"place", Vector3.ZERO, 0.0)
	var who := Boxer.new()
	_world.add_child(who)
	who.global_position = Vector3(0, 0, distance)
	var profile: OpponentTier.Profile = p.get(&"profile")
	profile.hatsu_gap = 999.0
	p.call(&"start_bout", who)
	var phase: Dictionary = (load("res://scripts/opponent/sparring_partner.gd") as GDScript).get_script_constant_map()["Phase"]
	for i in 600:
		if int(p.get(&"phase")) == phase.FIGHTING:
			break
		await physics_frame
	p.set(&"autonomous", false)
	p.set(&"_think", 99.0)
	p.call(&"_cancel_move")
	p.set(&"act", _act.NONE)
	who.global_position = Vector3(0, 0, distance)
	await _frames(2)
	return [p, who]


func _end_bout(p: Node3D, who: Node3D) -> void:
	p.call(&"reset_to", Vector3.ZERO, 0.0)
	who.queue_free()
	p.queue_free()
	await _frames(2)


## Its weakness: its own heavy, missed, holds it in a long recovery in
## which it raises no defence; an adept's recovery is a blink.
func _test_master_heavy_leaves_it_open() -> void:
	var lengths := []
	for level in [2, 3]:
		var got: Array = await _master_bout(4.0, level)
		var p: Node3D = got[0]
		var who: Boxer = got[1]
		p.call(&"_start_move", OpponentBrain.Move.HEAVY, AuraFlow.Region.TORSO, false)
		var recover := 0.0
		var open := false
		var defended := false
		for i in 240:
			await physics_frame
			var a := int(p.get(&"act"))
			if a == _act.RECOVER:
				if recover == 0.0 and level == 3:
					# A blow of theirs starts while it stands open.
					who.global_position = Vector3(0, 0, 1.2)
					who.combat.strike_started.emit(StrikeMove.jab())
				recover += DT
				open = open or bool(p.call(&"heavy_open"))
			elif recover > 0.0:
				break
			defended = defended or a == _act.GUARD or a == _act.SLIP
		lengths.append(recover)
		if level == 3:
			_check(open and not defended, "a master's missed heavy leaves it open, no defence raised in it")
		await _end_bout(p, who)
	_check(lengths[1] >= 0.75 and lengths[0] <= 0.35, "its recovery after a missed heavy: %.2f s (an adept's %.2f s)" % [lengths[1], lengths[0]])


## A beat it has read: the guard comes up fresh just before the next blow
## would land, so that blow lands in the parry window.
func _test_master_predicted_parry() -> void:
	var got: Array = await _master_bout(1.2)
	var p: Node3D = got[0]
	var who: Boxer = got[1]
	var nb: OpponentNotebook = p.get(&"notebook")
	p.set(&"bout_time", 10.0) # Room for a history of blows before now.
	var now := 10.0
	for i in 6:
		nb.strike_started(&"jab", now - 3.0 + i * 0.5)
	(p.get(&"profile") as OpponentTier.Profile).anticipate = 1.0
	var jab := StrikeMove.jab()
	who.combat.strike_started.emit(jab)
	var predict: float = p.get(&"_predict_at")
	var t0: float = p.get(&"_time")
	_check(predict > t0 + 0.4 and predict < t0 + 0.65, "on a 0.5 s beat it times a guard for the next blow (in %.2f s)" % (predict - t0))
	var raised_ok := false
	for i in 60:
		await physics_frame
		var t: float = p.get(&"_time")
		if int(p.get(&"act")) == _act.GUARD:
			var guard: GuardState = p.get(&"guard")
			# The next blow, on the beat, arrives 0.05 s after the guard rises.
			raised_ok = guard.in_parry_window(t + 0.04)
			break
	_check(raised_ok, "the guard is up in time: the next blow on the beat meets the parry window")
	await _end_bout(p, who)


## A heavy whiffed in reach is punished at once, from further than an adept.
func _test_master_punishes_a_whiff() -> void:
	var results := []
	for level in [2, 3]:
		var got: Array = await _master_bout(2.35, level)
		var p: Node3D = got[0]
		var who: Boxer = got[1]
		who.combat.striking = true
		who.combat.strike_started.emit(StrikeMove.heavy_straight())
		await _frames(30)
		p.set(&"autonomous", true)
		p.set(&"_think", 99.0)
		if int(p.get(&"act")) != _act.NONE:
			p.call(&"_cancel_move")
			p.set(&"act", _act.NONE)
		who.combat.striking = false
		await _frames(2)
		var a := int(p.get(&"act"))
		var move := int(p.get(&"_move"))
		results.append((a == _act.TELL or a == _act.STRIKE) and move in [OpponentBrain.Move.HEAVY, OpponentBrain.Move.HIGH_KICK])
		await _end_bout(p, who)
	_check(results[1] and not results[0], "a heavy whiffed 2.35 m off: a master steps in and punishes it, an adept can't reach")


## It believes the tells it reads: a blow broken off while its defence was
## committed leaves it reeling ("FOOLED").
func _test_master_bites_a_feint() -> void:
	var got: Array = await _master_bout(1.2)
	var p: Node3D = got[0]
	var who: Boxer = got[1]
	(p.get(&"profile") as OpponentTier.Profile).bites = 1.0
	who.combat.striking = true
	who.combat.strike_started.emit(StrikeMove.heavy_straight())
	await _frames(3)
	who.combat.striking = false
	await _frames(2)
	_check(int(p.get(&"act")) == _act.STAGGER, "a feinted heavy, broken off in the windup: it bites and reels")
	_check((p.get(&"notebook") as OpponentNotebook).bitten == 1, "the bite is counted (for the debrief)")
	await _end_bout(p, who)


## A guard held on and on in front of it gets a charged heavy or the hands.
func _test_master_breaks_a_held_guard() -> void:
	var got: Array = await _master_bout(1.25)
	var p: Node3D = got[0]
	var who: Boxer = got[1]
	who.combat.guarding = true
	p.set(&"autonomous", true)
	p.set(&"_think", 0.1)
	var answer := ""
	for i in 180:
		await physics_frame
		who.global_position = Vector3(0, 0, p.global_position.z + 1.25)
		var a := int(p.get(&"act"))
		if a == _act.TELL or a == _act.STRIKE:
			var move := int(p.get(&"_move"))
			if move == OpponentBrain.Move.GRAB:
				answer = "grab"
			elif move == OpponentBrain.Move.HEAVY and bool(p.get(&"_charge")):
				answer = "charge"
			if answer != "":
				break
	_check(answer != "", "a guard held three seconds in front of a master gets broken (%s)" % (answer if answer != "" else "nothing"))
	who.combat.guarding = false
	await _end_bout(p, who)

