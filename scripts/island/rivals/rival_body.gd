class_name RivalBody
extends Wanderer
## The body of an AI rival hunter on Fudajima: a Wanderer (Tsumugi's body,
## brain and bout rules, the wanderer's look, voice and composed Hatsu) with
## no valley life of its own. Its RivalHunter decides; this node carries it
## out where the player can see it:
##
## - travel(): runs a route between places (the run blend, not the stroll).
## - Working a slip, visibly, through its own aura: look_with_gyo() (the eyes
##   light, as any Gyo), spread_en() (the En sphere, RivalEnField), and
##   strike_seal() (Ko gathered into the fist, then a heavy into the seal).
## - Bouts with the player are the wanderer's (bow in, the bout HUD, the
##   card). Bouts with another rival use the same bout code; a
##   RivalCombatProxy stands in for the player's combat, lent only for the
##   striker's own step (_get), and the bout HUD, card and the player's bow
##   stay out of it.
## - Ambushes (RivalHunter's hostile side): ambush_tell() shows the tell (the
##   stance shift with a Ren flare, or an Adept's aura snuffed into Zetsu),
##   chase() runs at the visitor, and ambush() opens a real bout at once,
##   with no bow: the bout HUD and card as for a challenge, the 襲 banner.
## - The island's stakes (RivalStakes): it yields at its own yield point;
##   a hard clean blow that takes it to 0 health kills it (outside grace):
##   it falls, its aura goes out, it dissolves and is gone. One blow, one
##   verdict: the partner's own yield is held back while take_strike judges
##   the blow, so a killing blow never shows a yield first. Mercy: once it
##   has yielded, the bout is over for it; no blow kills it until that bout
##   has ended (a fresh attack after it, under the ordinary rule, can).
## - Beasts (group "slip_beast": hit(damage, by_visitor)) are fought in a
##   drill stance: the hunter throws, the blows land through hit().
## - Gyo on it reads its type and moves (the wanderer's reading) and, on the
##   island, how heavy its slip case is (RivalLines.case_read).

signal reached
## Ko struck into a seal: the Ko charge it carried at the blow.
signal seal_struck(charge: float)
signal died_on_island

## The controller (RivalHunter; loosely typed to keep the classes apart).
var hunter: Node
var visitor_id := ""
var travel_speed := RivalBrain.RUN_SPEED
var dead := false
var proxy: RivalCombatProxy
## Scanning the ground while it works a place (Gyo): the head and body turn.
var scanning := false
var _expose := 0
var _scan_yaw := 0.0
var _en_left := 0.0
var _en_field: RivalEnField
var _seal_ghost: Node3D
var _seal_charge := -1.0
var _rival_bout := false
var _lean_left := 0.0
var _zetsu_left := 0.0
## It yielded this bout: spared until the bout is over (see take_strike).
var _yielded_bout := false
## take_strike is judging a blow: the partner's _yield waits for the verdict.
var _judging := false
var _yield_held := false


func _init() -> void:
	super()
	auto_life = false


func _ready() -> void:
	super()
	add_to_group(&"island_rival")
	proxy = RivalCombatProxy.new(self)
	_en_field = RivalEnField.new()
	_en_field.name = "En"
	_en_field.flow = flow
	_en_field.noise = aura_view.noise if aura_view else null
	add_child(_en_field)
	bout_started.connect(func() -> void:
		if hunter and hunter.has_method(&"on_bout_started"):
			hunter.call(&"on_bout_started"))
	strike_resolved.connect(_on_strike_resolved)
	# Spoken lines as screen-space plates, like the ferryman's (readable at
	# any camera distance, clear of the island strip).
	if barks:
		barks.voice = IslandPrompt.voice(self, OpponentBarks.HEIGHT)


## Its yield point is its temperament's (RivalIdentity.yield_share).
func _make_profile(for_level: int) -> OpponentTier.Profile:
	var p := super(for_level)
	if identity is RivalIdentity:
		p.yield_at = (identity as RivalIdentity).yield_share
	return p


func set_level(new_level: int) -> void:
	super(new_level)
	if _en_field:
		_en_field.flow = flow


# --- Moving -------------------------------------------------------------------------

## Runs along `points` (world, ground level); `reached` fires at the end.
func travel(points: Array, speed := RivalBrain.RUN_SPEED) -> void:
	if in_bout or dead:
		return
	_stop_activity()
	_walk_path = points.duplicate()
	travel_speed = speed
	life = Life.WANDER
	phase = Phase.WALKING
	_stuck = 0.0
	_detours = 0
	_walk_time = 0.0
	_leave_fight_mode()
	_set_goal({"post": 0.0, "seiza": 0.0, "bow": 0.0})


## Stops where it is and waits.
func halt() -> void:
	if in_bout or dead:
		return
	_walk_path.clear()
	_wish = Vector3.ZERO
	if phase == Phase.WALKING:
		phase = Phase.WAITING
	life = Life.PAUSE
	life_left = 1e9


## Sits in seiza where it is (resting, or waiting out its pace).
func rest(seconds: float) -> void:
	if in_bout or dead:
		return
	_walk_path.clear()
	begin_life(Life.MEDITATE, seconds)


func _arrived() -> void:
	_walk_path.clear()
	_wish = Vector3.ZERO
	phase = Phase.WAITING
	life = Life.PAUSE
	life_left = 1e9
	reached.emit()


## The wanderer's walk, at a hunter's run, stepping round what's in the way.
func _step_walk(delta: float) -> void:
	if _walk_path.is_empty():
		_arrived()
		return
	_walk_time += delta
	var target: Vector3 = _walk_path[0]
	var to := target - global_position
	to.y = 0.0
	if to.length() < 0.5:
		_walk_path.pop_front()
		_detours = 0
		if _walk_path.is_empty():
			_arrived()
		return
	var slow := clampf(to.length() / 1.2, 0.35, 1.0) if _walk_path.size() == 1 else 1.0
	_wish = to.normalized() * travel_speed * slow
	var speed := Vector2(velocity.x, velocity.z).length()
	_stuck = _stuck + delta if speed < 0.3 else maxf(0.0, _stuck - delta)
	if _stuck > 1.0:
		_stuck = 0.0
		_detours += 1
		if _detours > 5:
			_walk_path.pop_front()
			_detours = 0
			if _walk_path.is_empty():
				_arrived()
			return
		var side := Vector3(to.z, 0.0, -to.x).normalized() * (2.4 if _detours % 2 == 1 else -2.4)
		_walk_path.push_front(global_position + side - to.normalized() * 0.6)


func _step_waiting(delta: float) -> void:
	super(delta)
	if scanning and not talking:
		_face_target_yaw_raw(_scan_yaw + sin(_time * 0.6) * 1.1)


func _step_down(delta: float) -> void:
	# The dead stay down.
	if dead and _down_t >= DOWN_FALL + 0.4:
		_down_t = DOWN_FALL + 0.4
		_wish = Vector3.ZERO
		return
	super(delta)


# --- Working a slip, visibly ------------------------------------------------------

## Gyo for `seconds`: aura into the eyes (they glow), the head sweeping the
## ground. False if it can't (spent, sealed, or Gyo not yet learnt).
func look_with_gyo(seconds: float) -> bool:
	if dead or aura.reserve < stats.reserve_max * 0.15 or _sealed():
		return false
	if not flow.gyo:
		NenSfx.play(&"gyo_on", self, -6.0)
	flow.gyo = true
	_gyo_left = maxf(_gyo_left, seconds)
	scanning = true
	_scan_yaw = facing
	return true


## En for `seconds`: the shroud spread into a sphere (RivalEnField shows it).
func spread_en(seconds: float) -> bool:
	if dead or aura.reserve < stats.reserve_max * 0.2 or _sealed():
		return false
	if not flow.en_held:
		NenSfx.play(&"en_open", self, -6.0)
	flow.en_held = true
	_en_left = maxf(_en_left, seconds)
	return true


## Ren for `seconds` (a trial that wants the aura pushed out).
func flare_ren(seconds: float) -> void:
	if dead or aura.is_exhausted:
		return
	if aura.set_mode(AuraState.Mode.REN):
		aura.ren_drive = 0.7
		_ren_left = maxf(_ren_left, seconds)
		aura_view.burst(0.35)


## Zetsu for `seconds`: the nodes shut, the aura goes out (a task asks it).
func hold_zetsu(seconds: float) -> void:
	if dead:
		return
	if aura.mode != AuraState.Mode.ZETSU:
		aura.set_mode(AuraState.Mode.ZETSU)
	_zetsu_left = maxf(_zetsu_left, seconds)


## A Ryu lean for `seconds` (a trial asks a 70 / 30 split): the aura sits
## heavier on one side, which Gyo shows.
func hold_lean(seconds: float) -> void:
	if not dead:
		_lean_left = maxf(_lean_left, seconds)


# --- Ambush ---------------------------------------------------------------------------

## The tell before an ambush, held for `seconds`: it squares up into its
## fighting stance where it stands and either flares Ren (`style` &"flare":
## the aura bursts outward, plain to anyone looking) or snuffs its aura out
## (&"zetsu": an Adept going dark to come in unseen; the vanishing is the
## tell, and En still feels the body).
func ambush_tell(style: StringName, seconds: float) -> void:
	if dead or in_bout:
		return
	halt()
	_stop_activity()
	stop_working()
	_enter_fight_mode()
	if style == &"zetsu":
		NenSfx.play(&"zetsu_close", self, -4.0)
		hold_zetsu(seconds + 0.6)
	else:
		NenSfx.play(&"ren_burst", self, -5.0, 1.08)
		flare_ren(seconds + 0.3)
		if aura_view:
			aura_view.burst(0.55)


## Runs at `point` (re-aimed every think as the quarry moves) without
## restarting the walk each time, so stepping round obstacles holds. Also
## cuts short the bow-out of a bout the quarry ran from.
func chase(point: Vector3, speed := RivalBrain.CLOSE_SPEED) -> void:
	if dead or drilling:
		return
	if in_bout:
		if phase != Phase.BOWING_OUT:
			return
		_sequence += 1 # No bow to someone running away, no walk home.
		_goal.bow = 0.0
		opponent = null
		phase = Phase.WAITING
		_leave_fight_mode()
	if phase == Phase.WALKING and not _walk_path.is_empty():
		_walk_path[_walk_path.size() - 1] = point
		travel_speed = speed
		return
	travel([point], speed)


## Opens a bout with `who` at once: the challenge's bookkeeping and HUD, but
## no bow-in and no hold on the player; it keeps the health and aura it has
## (an ambusher doesn't get to heal first) and goes straight for a blow.
func ambush(who: Node3D) -> void:
	if dead or who == null or in_bout:
		return
	var keep_health := health
	var keep_reserve := aura.reserve
	challenge(who) # RivalBody's: refuses in grace.
	if not in_bout or phase != Phase.BOWING_IN:
		return
	_sequence += 1 # Cuts the bow-in coroutine at its first wait.
	health = keep_health
	aura.reserve = keep_reserve
	_hold_player(false)
	_goal.bow = 0.0
	_enter_fight_mode()
	hud.banner("襲", "ambush")
	phase = Phase.FIGHTING
	_think = 0.0
	_since_attack = 10.0
	bout_started.emit()
	# The opening blow, with its own tell (the wind-up of a heavy; Ko in it
	# when it has Ko).
	if _flat_distance(who.global_position) < profile.reach + 1.2:
		_start_move(Move.HEAVY, R.TORSO, identity is RivalIdentity and bool((identity as RivalIdentity).can.get("ko", false)))


func stop_working() -> void:
	scanning = false
	flow.en_held = false
	_en_left = 0.0
	_lean_left = 0.0
	if _zetsu_left > 0.0:
		_zetsu_left = 0.0
		aura.set_mode(AuraState.Mode.TEN)


func _step_guard(delta: float) -> void:
	super(delta)
	if _lean_left > 0.0 and not in_bout:
		_lean_left -= delta
		flow.set_bias(0.6)


## Ko into the right fist and a heavy into the seal at `point`;
## `seal_struck(charge)` fires when the blow lands.
func strike_seal(point: Vector3, source: Node = null) -> void:
	if dead or in_bout:
		seal_struck.emit(0.0)
		return
	_stop_activity()
	if is_instance_valid(_seal_ghost):
		_seal_ghost.queue_free()
	_seal_ghost = Node3D.new()
	_seal_ghost.name = "%s_Seal" % display_name
	_seal_ghost.set_meta(&"rival_ghost", true)
	if source:
		_seal_ghost.set_meta(&"rival_seal_source", source)
	get_parent().add_child(_seal_ghost)
	_seal_ghost.global_position = Vector3(point.x, global_position.y, point.z)
	var back := global_position - _seal_ghost.global_position
	back.y = 0.0
	var spot := _seal_ghost.global_position + (back.normalized() if back.length() > 0.1 else Vector3.BACK) * 1.25
	begin_drill(_seal_ghost, spot, 1.25)
	_seal_charge = 0.0
	_tell_scale_override = 1.1 # A slow, deliberate gather: the Ko shows.
	_start_move(Move.HEAVY, R.TORSO, true)


func _on_strike_resolved(_result: DamageModel.Result, _target: int, _move_id: int) -> void:
	if _seal_charge < 0.0:
		return
	var charge := _seal_charge
	_seal_charge = -1.0
	_tell_scale_override = -1.0
	end_drill()
	if is_instance_valid(_seal_ghost):
		_seal_ghost.queue_free()
	_seal_ghost = null
	seal_struck.emit(charge)


func _physics_process(delta: float) -> void:
	super(delta)
	if _seal_charge >= 0.0:
		_seal_charge = maxf(_seal_charge, flow.ko_charge)
	if _en_left > 0.0:
		_en_left -= delta
		if _en_left <= 0.0:
			flow.en_held = false
	if _zetsu_left > 0.0:
		_zetsu_left -= delta
		if _zetsu_left <= 0.0 and aura.mode == AuraState.Mode.ZETSU and not dead:
			aura.set_mode(AuraState.Mode.TEN)
	if scanning and not flow.gyo:
		scanning = false
	if _rival_bout and hud.visible:
		hud.visible = false


## What it is doing with its aura now, in the shape SlipSource reads (the
## same keys IslandSkills gives the player). Built from the live AuraFlow /
## AuraState: a technique counts only when it is really up.
func skills_now() -> Dictionary:
	var out := {"gyo": flow.gyo and flow.gyo_strength >= 0.15, "en": flow.en_radius >= 0.6,
		"ko": flow.ko_charge >= 0.15 or _seal_charge >= 0.15, "ren": aura.mode == AuraState.Mode.REN,
		"zetsu": aura.mode == AuraState.Mode.ZETSU, "in": profile.uses_in and hatsu != null and hatsu.cloak > 0.0,
		"power": (identity as RivalIdentity).power if identity is RivalIdentity else 0.5,
		"ko_charge": maxf(flow.ko_charge, _seal_charge), "en_radius": flow.en_radius,
		"gyo_strength": flow.gyo_strength, "ryu_bias": flow.bias_applied, "shu": 0.0,
		"visitor": visitor_id, "offer": &"", "hatsu": false}
	return out


# --- Bouts ----------------------------------------------------------------------------

func _is_player(node: Node) -> bool:
	return node != null and is_instance_valid(node) and node.is_in_group(&"player")


## A bout with another rival keeps the player's screen out of it: no bout
## HUD, no card, no bow imposed on the player.
func start_bout(who: Node3D) -> void:
	if dead:
		return
	_rival_bout = who is RivalBody
	_yielded_bout = false
	stop_working()
	super(who)
	hud.visible = not _rival_bout # show_bout(true) just raised it.


func end_bout(outcome: String) -> void:
	if not _rival_bout:
		super(outcome)
		return
	await super(outcome) # The card and banners stay hidden until it is all over.
	if not dead and is_inside_tree():
		if is_instance_valid(hud):
			hud.hide_card() # BoutHud hides itself between bouts; show_bout raises it.
		_rival_bout = false


func _hold_player(on: bool) -> void:
	if on and (opponent == null or not _is_player(opponent)):
		return
	super(on)


func _on_bout_over(outcome: String) -> void:
	if not _rival_bout:
		super(outcome)
	if hunter and hunter.has_method(&"on_bout_ended"):
		hunter.call(&"on_bout_ended", outcome, opponent)


## Interact: the wanderer's greet / challenge, but never while the island's
## arrival grace covers either of you, and not from the dead.
func _can_offer() -> bool:
	if dead:
		return false
	if hunter and hunter.has_method(&"accepts_player") and not bool(hunter.call(&"accepts_player")):
		return false
	return super()


func challenge(who: Node3D) -> void:
	if dead:
		return
	if hunter and hunter.has_method(&"fight_allowed") and not bool(hunter.call(&"fight_allowed", who)):
		barks.say(&"grace_refuse", true)
		return
	super(who)


# --- Rival bouts: the proxy, lent for one step ------------------------------------------

## `combat` exists only while the other rival's own step reads it.
func _get(property: StringName) -> Variant:
	if property == &"combat" and _expose > 0:
		return proxy
	return null


func _lend(on: bool) -> void:
	if opponent is RivalBody:
		(opponent as RivalBody)._expose += 1 if on else -1


func _step_fight(delta: float) -> void:
	_lend(true)
	super(delta)
	_lend(false)


func _step_act(delta: float) -> void:
	var who := opponent
	if who is RivalBody:
		(who as RivalBody)._expose += 1
	super(delta)
	if who is RivalBody and is_instance_valid(who):
		(who as RivalBody)._expose -= 1


func _connect_opponent(on: bool) -> void:
	_lend(true)
	super(on)
	_lend(false)


func _start_move(move: int, target: int, ko: bool, from_combo := false, charge := false) -> void:
	super(move, target, ko, from_combo, charge)
	if proxy and in_bout:
		proxy.strike_started.emit(_strike)


## Blows on a beast go through its hit(); on a seal (a ghost) they only
## crack the air; on anyone else, the partner's own landing.
func _land(contact: Vector3) -> void:
	var target := opponent
	if target and is_instance_valid(target) and target.is_in_group(&"slip_beast") and target.has_method(&"hit"):
		_resolved = true
		var heavy := _move == Move.HEAVY or _move == Move.HIGH_KICK
		var damage: float = float(DAMAGE[_move]) * aura.physical_multiplier * flow.density(_limb) * (1.6 if _ko else 1.0)
		if _ko:
			flow.consume_ko()
		target.call(&"hit", damage, visitor_id)
		HitEffect.spawn(get_tree().current_scene, contact, (global_position - target.global_position).normalized(), 0.6, heavy)
		NenSfx.play(&"hit_normal", contact, -4.0)
		strike_resolved.emit(null, _target, _move)
		return
	if target and is_instance_valid(target) and target.has_meta(&"rival_ghost"):
		_resolved = true
		# The blow lands on the seal itself (SlipSource.take_strike tears it
		# for a Ko that carries enough).
		var seal: Variant = target.get_meta(&"rival_seal_source", null)
		if seal is Node and is_instance_valid(seal) and (seal as Node).has_method(&"take_strike"):
			var strike := Strike.new()
			strike.attacker = self
			strike.move = _strike
			strike.ko_charge = flow.ko_charge if _ko else 0.0
			strike.base_damage = float(DAMAGE[_move])
			strike.attacker_density = flow.density(_limb)
			strike.strength = aura.physical_multiplier * aura.physical_multiplier
			strike.point = contact
			strike.direction = (target.global_position - global_position).normalized()
			strike.kind = &"punch"
			(seal as Node).call(&"take_strike", strike)
		if _ko:
			flow.consume_ko()
		HitEffect.spawn(get_tree().current_scene, contact, (global_position - target.global_position).normalized(), 0.8, true)
		NenSfx.play(&"ko_impact", contact, -8.0)
		strike_resolved.emit(null, _target, _move)
		return
	super(contact)
	if proxy and last_result:
		proxy.struck.emit(opponent, last_result)


# --- The island's stakes --------------------------------------------------------------

func take_strike(strike: Strike) -> DamageModel.Result:
	if dead:
		return DamageModel.Result.new()
	# Struck first while it was winding up an ambush: the fight is on, no bow.
	if not in_bout and _is_player(strike.attacker) and hunter and hunter.has_method(&"strike_now") \
			and hunter.has_method(&"ambushing") and bool(hunter.call(&"ambushing")):
		hunter.call(&"strike_now", strike.attacker)
	var spared := yielded_now()
	_judging = true
	_yield_held = false
	var result := super(strike)
	_judging = false
	var held := _yield_held
	_yield_held = false
	if result == null:
		return result
	if not spared:
		var protected := hunter != null and hunter.has_method(&"protected") and bool(hunter.call(&"protected"))
		var lethal := bool(hunter.call(&"is_lethal", strike, result)) if hunter and hunter.has_method(&"is_lethal") \
			else RivalStakes.is_hard_clean(strike, result)
		if RivalStakes.verdict(health, max_health, result.damage, lethal, protected, profile.yield_at) == &"die":
			die_on_island(strike.direction)
			return result
	if held and not dead and in_bout and phase == Phase.FIGHTING:
		_yield() # The blow didn't kill: now it gives the bout.
	if spared:
		return result
	# Struck out of a bout by the player: that's a challenge, answered.
	if not in_bout and result.damage > 0.0 and _is_player(strike.attacker) and not dead \
			and hunter and hunter.has_method(&"fight_allowed") and bool(hunter.call(&"fight_allowed", strike.attacker)):
		challenge(strike.attacker)
	return result


## True from the moment it yields until that bout has ended (the yield
## itself, the card, the beat before it walks off): no blow kills it then.
func yielded_now() -> bool:
	return not dead and (phase == Phase.YIELDING or (_yielded_bout and in_bout))


## The partner's yield, held back while take_strike is still judging the
## blow that brought it (a killing blow is a death, not a yield first).
func _yield() -> void:
	if _judging:
		_yield_held = true
		return
	_yielded_bout = true
	super()


## Death on the island: it falls, the aura goes out, it dissolves and is gone.
func die_on_island(push := Vector3.ZERO) -> void:
	if dead:
		return
	dead = true
	_sequence += 1
	var was_rival_bout := _rival_bout
	_cancel_move()
	if hatsu:
		hatsu.cancel()
	_connect_opponent(false)
	_hold_player(false)
	watch.end()
	stop_working()
	flow.gyo = false
	if hud:
		if not was_rival_bout:
			hud.banner("死", "%s falls" % display_name)
		hud.show_bout(false)
	phase = Phase.WAITING
	life = Life.PAUSE
	for group: StringName in [&"strike_target", &"nen_user", &"in_hidden", &"island_rival"]:
		remove_from_group(group)
	aura.force_mode(AuraState.Mode.ZETSU)
	if _down_t < 0.0:
		var dir := push if push.length() > 0.01 else -visual.global_basis.z
		_knock_down(Vector3(dir.x, 0.0, dir.z).normalized() * 3.5)
	print("[rival] %s dies on the island" % display_name)
	died_on_island.emit()
	await _wait(DOWN_FALL + 1.6)
	if not is_inside_tree():
		return
	_dissolve()


## Fades every surface of the body out while faint paper slips lift away.
func _dissolve() -> void:
	var tween := get_tree().create_tween().set_parallel(true)
	for node in visual.find_children("*", "GeometryInstance3D", true, false):
		tween.tween_property(node, "transparency", 1.0, 2.6).set_trans(Tween.TRANS_SINE)
	tween.tween_property(visual, "position:y", -0.25, 2.6)
	RivalSlipWisps.spawn(get_parent(), global_position, 5)
	tween.chain().tween_callback(queue_free)


# --- Gyo reading ----------------------------------------------------------------------

func _show_reading(seen: float, delta: float) -> void:
	super(seen, delta)
	if type_read and _reading.alpha > 0.01 and hunter and hunter.has_method(&"register_fraction"):
		_reading.lines.append(RivalLines.case_read(float(hunter.call(&"register_fraction"))))
		if hunter.has_method(&"is_hostile") and bool(hunter.call(&"is_hostile")):
			_reading.lines.append(RivalLines.HOSTILE_READ)
