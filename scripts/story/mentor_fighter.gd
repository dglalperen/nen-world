class_name MentorFighter
extends SparringPartner
## Oboro, fighting for real: the graduation bout's body (StoryChapterGraduation
## swaps it in for the StoryMentor and back). Built on Tsumugi's body and
## brain like the wanderers (SparringPartner, OpponentBrain, a composed Hatsu
## through the same carrier adapter), with Oboro's clothes
## (StoryMentor.dress_body), Oboro's habits per phase (MentorProfile) and
## Oboro's Hatsu (OboroHatsu, Veiled Moon).
##
## Phases (MentorProfile.Phase), moved on by Oboro's health share and never
## back; `phase_changed` lets the chapter stage each change:
##   TEST  honest blows into your Ken and Ryu, no Hatsu, no In.
##   VEIL  In over everything; every few seconds a Moon in the Well lobbed by
##         your path under In (Gyo shows it), lanterns and a Ripple from the
##         brain, hidden too.
##   LAST  the exchange (begin_exchange): Oboro stands off, drifts a lantern
##         in openly from the side and gathers a Ko in the open; walks in and
##         throws it on a long, readable tell. A Ko of yours that lands
##         (`ko_landed`) ends the bout; anything else is shrugged off down to
##         a floor. Oboro's own blow, landed or not, resets the exchange.
## Oboro never yields on health and never offers a bout (the chapter starts
## it); concede() is the bow at the end.
##
## Free rematch (`free_rematch`, the challenge board in free training): the
## same bout body with no chapter around it. The fighter stages itself: a
## banner at each phase, the last exchange begun on its own, a whiffed Ko
## punished, a landed Ko conceded. Its habits come from MentorProfile.rematch
## at `rematch_level`. The graduation chapter never sets it, so its flow is
## exactly as it was.

signal phase_changed(phase: int)
## A Ko of the opponent's landed on Oboro (charge spent in it).
signal ko_landed(charge: float)
## Oboro's own Ko in the exchange finished (null = it missed).
signal exchange_blow(result: DamageModel.Result)

const BoutPhase := MentorProfile.Phase
## A Ko blow counts in the exchange from this much charge.
const KO_COUNTS := 0.22
## Seconds between wells in VEIL.
const WELL_EVERY := Vector2(5.5, 8.0)
## The exchange: distance Oboro stands off at, and how long the gather takes.
const STANDOFF := 3.1
const GATHER_TIME := 2.2

enum Exchange { OFF, STANDOFF, ADVANCE, STRIKE, RESET }

var bout_phase := BoutPhase.TEST
var exchange := Exchange.OFF
## Exchanges thrown, Ko blows of theirs that landed, wells set and sprung.
var exchanges := 0
var ko_hits := 0
var wells_set := 0
var wells_sprung := 0
var lanterns := 0
## Off: no phase moves on by itself (set pieces, tests).
var phases_auto := true

var _well_clock := 3.0
var _exchange_t := 0.0
var _lantern_side := 1.0
var _phase_rng := RandomNumberGenerator.new()
## The challenge board's free rematch (see the class comment).
var free_rematch := false
var rematch_level := OpponentTier.Level.ADEPT
var _ko_pending := false
var _ko_hits_before := 0
var _exchange_wait := -1.0


func _init() -> void:
	joins_partner_group = false
	display_name = StoryMentor.NAME
	display_kanji = StoryMentor.KANJI
	pronoun = "he"
	level = OpponentTier.Level.ADEPT
	round_seconds = 0.0


func _ready() -> void:
	super()
	add_to_group(&"mentor_fighter")
	_phase_rng.randomize()
	barks.lines = MentorBarks.LINES
	hatsu.move_fired.connect(_on_move_fired)
	hatsu.contact_made.connect(_on_contact)


# --- Who Oboro is (SparringPartner hooks) ----------------------------------------------

func _make_profile(_for_level: int) -> OpponentTier.Profile:
	return _phase_profile(bout_phase)


## Oboro's habits for phase `p`: the graduation bout's, or a rematch's at its level.
func _phase_profile(p: int) -> OpponentTier.Profile:
	return _cunning(MentorProfile.rematch(p, rematch_level) if free_rematch else MentorProfile.profile(p))


## Oboro in the information war: thirty years of reading people. Learns your
## Hatsu fastest of anyone and answers what it knows in full; looks with Gyo
## the moment you go quiet; in the VEIL phase fakes a tell you have learnt.
## No probing (the TEST phase is the probe) and no per-cast cloak (the
## phase's veil hides everything, OboroHatsu.hide).
static func _cunning(p: OpponentTier.Profile) -> OpponentTier.Profile:
	p.probe_time = 0.0
	p.cloak_chance = 0.0
	p.learns = 1.4
	p.counters_known = 1.0
	p.gyo_quiet = 0.7
	p.save_best = 0.6
	p.prefers_unseen = 0.6
	p.hatsu_feint = 0.3 if p.hatsu_chance > 0.0 else 0.0
	return p


func knowledge_id() -> String:
	return "oboro"


func knowledge_kind() -> StringName:
	return &"mentor"


func _base_cloak() -> float:
	var veil := hatsu as OboroHatsu
	return veil.hide if veil else 0.0


func _make_hatsu() -> OpponentHatsu:
	return OboroHatsu.new()


func _dress() -> void:
	StoryMentor.dress_body(model, skeleton)


func _hatsu_tell_pose(id: StringName) -> StringName:
	# Two fingers raised, the hands drawing in: the gather pose for all of them.
	return &"cocoon" if id != OboroHatsu.LANTERN else &""


## No training up: Oboro is who he is.
func _on_yielded(card: Dictionary) -> void:
	card["tier"] = []
	card["unlocked"] = []


## After the bout Oboro stays where he stands (the chapter walks him off).
func _walk_home() -> void:
	_leave_fight_mode()
	_walk_path.clear()
	phase = Phase.WAITING


## Never offers a bout through the interact key.
func _can_offer() -> bool:
	return false


func make_card(outcome: String) -> Dictionary:
	var card := super(outcome)
	match outcome:
		"yielded":
			card["kanji"] = "卒"
			card["title"] = "Oboro bows: you have graduated"
		"stopped":
			card["title"] = "Oboro stops it: you are spent"
	return card


# --- Phases ---------------------------------------------------------------------------

## Moves the bout to `p` (MentorProfile.Phase): the habits, In, the Hatsu's veil.
func set_bout_phase(p: int) -> void:
	if p == bout_phase and profile != null:
		return
	bout_phase = p as MentorProfile.Phase
	var max_h := profile.max_health if profile else 240.0
	profile = _phase_profile(bout_phase)
	profile.max_health = max_h
	brain.profile = profile
	notebook.she_used_in = notebook.she_used_in or profile.uses_in
	var veil := hatsu as OboroHatsu
	if veil:
		veil.hide = 0.85 if bout_phase == BoutPhase.VEIL else 0.0
	_well_clock = 2.5
	print("[oboro] phase %s (health %.0f/%.0f)" % [MentorProfile.PHASE_NAMES[bout_phase], health, profile.max_health])
	if free_rematch and in_bout:
		# No chapter to stage it: the banner, and the exchange after a breath.
		match bout_phase:
			BoutPhase.VEIL: hud.banner("隠", "In")
			BoutPhase.LAST:
				hud.banner("一合", "one exchange")
				_exchange_wait = 1.6
	phase_changed.emit(bout_phase)


func start_bout(who: Node3D) -> void:
	exchange = Exchange.OFF
	exchanges = 0
	ko_hits = 0
	wells_set = 0
	wells_sprung = 0
	lanterns = 0
	bout_phase = BoutPhase.TEST
	_ko_pending = false
	_exchange_wait = -1.0
	profile = _phase_profile(bout_phase)
	brain.profile = profile
	(hatsu as OboroHatsu).hide = 0.0
	super(who)


## The bow at the end of a bout he has lost.
func concede() -> void:
	if phase != Phase.FIGHTING:
		return
	exchange = Exchange.OFF
	_yield()


## Stops everything at once and stands still (set pieces); `on` false lets go.
func hold_still(on: bool) -> void:
	autonomous = not on
	if on:
		_cancel_move()
		if hatsu:
			hatsu.cancel()
		_wish = Vector3.ZERO
		_plan = null


## A whiffed Ko in the last exchange: the open side is answered at once
## with a quick blow (the exchange then starts over).
func punish() -> void:
	if phase != Phase.FIGHTING or opponent == null or not NenEffects.can_act_of(self):
		return
	if act != Act.NONE and act != Act.GUARD:
		return
	if _flat_distance(opponent.global_position) > profile.reach + 1.2:
		return
	_tell_scale_override = 0.22
	_start_move(Move.JAB, R.TORSO, false)
	_tell_scale_override = -1.0


# --- Frame ----------------------------------------------------------------------------

func _step_fight(delta: float) -> void:
	super(delta)
	if phase != Phase.FIGHTING or opponent == null or not is_instance_valid(opponent):
		return
	if phases_auto and exchange == Exchange.OFF and autonomous:
		var next := MentorProfile.phase_for(health / maxf(profile.max_health, 1.0), bout_phase)
		if next != bout_phase:
			set_bout_phase(next)
	if bout_phase == BoutPhase.VEIL and autonomous:
		_step_wells(delta)
	if exchange != Exchange.OFF:
		_step_exchange(delta)
	if free_rematch:
		_step_free(delta)


## The free rematch stages itself: the last exchange begins after its banner,
## and a Ko of theirs that found nothing is answered (the chapter's job in
## the graduation bout).
func _step_free(delta: float) -> void:
	if _exchange_wait >= 0.0:
		_exchange_wait -= delta
		if _exchange_wait < 0.0 and exchange == Exchange.OFF and bout_phase == BoutPhase.LAST:
			begin_exchange()
	var combat: Object = opponent.get(&"combat")
	if _ko_pending and combat and not bool(combat.get(&"striking")):
		_ko_pending = false
		if ko_hits == _ko_hits_before and bout_phase == BoutPhase.LAST:
			punish()
			barks.say(&"counter_ko", true)


func _on_opponent_strike(move: StrikeMove) -> void:
	super(move)
	if free_rematch and phase == Phase.FIGHTING and move and move.kind == StrikeMove.Kind.KO:
		_ko_pending = true
		_ko_hits_before = ko_hits


## VEIL: a Moon in the Well by the opponent's path, every few seconds.
func _step_wells(delta: float) -> void:
	_well_clock -= delta
	if _well_clock > 0.0 or act != Act.NONE:
		return
	var distance := _flat_distance(opponent.global_position)
	if distance < 1.6 or distance > 9.0 or not NenEffects.can_act_of(self):
		_well_clock = 0.5
		return
	_well_clock = _phase_rng.randf_range(WELL_EVERY.x, WELL_EVERY.y)
	if use_hatsu(OboroHatsu.WELL, OboroHatsu.TELL):
		wells_set += 1


## LAST: the standoff, the open gather, the walk in and the blow.
func begin_exchange() -> void:
	exchange = Exchange.STANDOFF
	_exchange_t = 0.0
	autonomous = false
	_cancel_move()
	_lantern_side = -_lantern_side
	flow.clear_ryu()
	print("[oboro] exchange %d" % (exchanges + 1))


func _step_exchange(delta: float) -> void:
	_exchange_t += delta
	var to := opponent.global_position - global_position
	to.y = 0.0
	var distance := to.length()
	var toward := to / maxf(distance, 0.01)
	match exchange:
		Exchange.STANDOFF:
			# Off to the standoff distance, the lantern let go from the side,
			# then everything into the right fist, in the open.
			_wish = toward * clampf((distance - STANDOFF) * 2.0, -1.0, 1.0) * profile.speed * 0.7
			if _exchange_t > 0.35 and _exchange_t < 0.5 and act == Act.NONE and hatsu.ready_to(OboroHatsu.LANTERN):
				if use_hatsu(OboroHatsu.LANTERN, 0.35):
					lanterns += 1
			if act == Act.NONE and _exchange_t > 0.9:
				flow.ko_region = R.RIGHT_ARM
				flow.ko_held = true
				_set_goal({"guard": 0.0})
				if _exchange_t > 0.9 + GATHER_TIME:
					exchange = Exchange.ADVANCE
					_exchange_t = 0.0
		Exchange.ADVANCE:
			flow.ko_held = true
			_wish = toward * profile.speed * 0.55
			if distance < profile.reach + 0.55 or _exchange_t > 4.0:
				exchange = Exchange.STRIKE
				_exchange_t = 0.0
				exchanges += 1
				if not strike_resolved.is_connected(_on_exchange_blow):
					strike_resolved.connect(_on_exchange_blow)
				_tell_scale_override = -1.0
				_start_move(Move.HEAVY, R.TORSO, true)
		Exchange.STRIKE:
			if act == Act.NONE and _exchange_t > 0.3:
				# Broken off (staggered) without a blow: start over.
				exchange = Exchange.RESET
				_exchange_t = 0.0
		Exchange.RESET:
			_wish = -toward * profile.speed * 0.6 if distance < STANDOFF else Vector3.ZERO
			if _exchange_t > 1.4:
				begin_exchange()


func _on_exchange_blow(result: DamageModel.Result, _target_zone: int, move_id: int) -> void:
	if exchange != Exchange.STRIKE or move_id != Move.HEAVY:
		return
	exchange_blow.emit(result)
	exchange = Exchange.RESET
	_exchange_t = 0.0


# --- Taking blows -----------------------------------------------------------------------

func take_strike(strike: Strike) -> DamageModel.Result:
	var before := health
	var result := super(strike)
	if phase != Phase.FIGHTING:
		return result
	var counts := strike.ko_charge >= KO_COUNTS and strike.attacker == opponent
	if bout_phase == BoutPhase.LAST:
		# Only a Ko ends it: everything else is shrugged off down to the floor.
		var floor_health := profile.max_health * MentorProfile.FLOOR
		if not counts:
			health = maxf(health, minf(before, floor_health))
		if counts:
			ko_hits += 1
			print("[oboro] a Ko lands (charge %.2f, %.1f damage)" % [strike.ko_charge, result.damage])
			ko_landed.emit(strike.ko_charge)
			if free_rematch:
				_free_concede()
	else:
		# Before the last exchange the bout can't end on health, nor skip a
		# phase: one big blow moves it on by one at most.
		var next_below := MentorProfile.VEIL_BELOW if bout_phase == BoutPhase.TEST else MentorProfile.LAST_BELOW
		health = maxf(health, profile.max_health * (next_below - 0.03))
	return result


## The free rematch's ending: the Ko lands, a breath, then the bow.
func _free_concede() -> void:
	hold_still(true)
	if aura_view:
		aura_view.burst(0.9)
	await get_tree().create_timer(1.2).timeout
	if not is_inside_tree() or phase != Phase.FIGHTING:
		return
	hold_still(false)
	concede()


# --- Hatsu aim and safety --------------------------------------------------------------

## The well is lobbed at the ground by the opponent's path, a step toward
## Oboro and off to the side (never through them); a lantern is let go
## wide, to come round from the side; everything else as Tsumugi aims.
func hatsu_aim(from: Vector3) -> Vector3:
	if opponent == null or not is_instance_valid(opponent):
		return super(from)
	if _hatsu_id == OboroHatsu.WELL and (act == Act.HATSU_TELL or act == Act.HATSU or act == Act.NONE):
		var to_me := global_position - opponent.global_position
		to_me.y = 0.0
		var along := to_me.normalized() if to_me.length() > 0.1 else Vector3.FORWARD
		var side := along.cross(Vector3.UP) * (1.0 if wells_set % 2 == 0 else -1.0)
		var spot := opponent.global_position + along * 1.15 + side * 0.85 + Vector3.UP * 0.02
		var d := spot - from
		return d.normalized() if d.length() > 0.05 else Vector3.DOWN
	var aim := super(from)
	if _hatsu_id == OboroHatsu.LANTERN:
		return aim.rotated(Vector3.UP, deg_to_rad(38.0) * _lantern_side).normalized()
	return aim


## Oboro's balls pass through everyone but the opponent (Tsumugi watching,
## wanderers): AuraShot.exclude.
func hatsu_exclude_rids() -> Array[RID]:
	var out: Array[RID] = []
	for group: StringName in [&"sparring_partner", &"wanderer"]:
		for node in get_tree().get_nodes_in_group(group):
			if node is CollisionObject3D and node != opponent:
				out.append((node as CollisionObject3D).get_rid())
	return out


func _on_move_fired(index: int) -> void:
	var id := hatsu.id_at(index)
	if id == OboroHatsu.LANTERN and exchange == Exchange.OFF:
		lanterns += 1
	if in_bout and (hatsu as OboroHatsu).hide <= 0.3:
		NenEffectCaption.spawn(self, global_position + Vector3.UP * 2.15, hatsu.move_name(id).to_upper(), Color(0.9, 0.95, 1.0))


func _on_contact(contact: HatsuContact, index: int) -> void:
	if contact == null or contact.target != opponent or not contact.first:
		return
	if hatsu.id_at(index) == OboroHatsu.WELL:
		wells_sprung += 1
		barks.say(&"well")
	elif hatsu.id_at(index) == OboroHatsu.LANTERN:
		barks.say(&"lantern")

