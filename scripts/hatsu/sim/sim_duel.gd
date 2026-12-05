extends RefCounted
## Mirrors ComposedHatsu.CHARGE_COST (composed.gd names autoloads, so a -s
## run can't read it): AP per second while a charge gathers.
const CHARGE_COST := 6.5
## One headless duel: a user with a composed Hatsu (or none) against a
## scripted opponent, on a line, stepped at SimDuel.DT. Run by duel_sim.gd.
##
## What is real and what is modelled:
## - Real: every effect (HatsuEffects.apply, HatsuProperty.apply_contact on
##   SimBody fighters through NenTarget), every lasting effect and its
##   diminishing returns (NenEffects, stepped here), aura (AuraState: Ten
##   upkeep, regen, lump costs, exhaustion into Zetsu), blows (DamageModel),
##   potencies and capacity (HatsuParts, HatsuDesign: affinity, levels,
##   conditions).
## - Modelled: how a carrier delivers. Each carrier is a profile (_profile)
##   of its reach, windup, flight, chance to land, AP and upkeep, how long it
##   lasts and how often it touches, taken from the carrier scripts' own
##   numbers and tunables (carriers/<id>.gd: the lerps there are copied
##   here). Change a carrier's timing or cost there and here together.
## - The fighters' brains are simple and the same for every design: walk to
##   the range the moves want, use the first move that fits the moment, box
##   when close. Conditions are weighed (their strength) but not enacted
##   (a chant's delay or a vow's penalty is not simulated): designs with
##   conditions read a little stronger than they play.
##
## Opponents (OPPONENTS): a brawler (walks in, guards a third of blows,
## jabs and crosses), a skirmisher (keeps 5 m off, darts in for two blows,
## guards more), and Tsumugi (the brawler's footwork with Raw Silk at Adept:
## her real Spindle Line and Cocoon moves, applied through the same effects).

const P = preload("res://scripts/hatsu/compose/hatsu_parts.gd")
const SimBody = preload("res://scripts/hatsu/sim/sim_body.gd")

const DT := 1.0 / 30.0
const MAX_TIME := 90.0
const MELEE_REACH := 1.25
## Range a fighter closes to for blows. With 1.0 and footwork's 0.3 m dead
## zone both could stop at 1.3 m, just out of reach, and stand there for the
## rest of the duel (a Current user and the brawler did, 0 damage each).
const MELEE_WANT := 0.9
const BLOW_EVERY := 0.72
const BLOW_LAND := 0.85
## Moves are not started below this share of the reserve.
const AP_FLOOR := 0.18
const OPPONENTS: Array[StringName] = [&"brawler", &"skirmisher", &"tsumugi"]
const OPP_HEALTH := 140.0
const USER_HEALTH := 100.0
const USER_SPEED := 4.0
const BACKPEDAL := 3.0
const OPP_SPEED := 3.4
## Push velocity decay (1/s), like the partner's footing.
const FOOTING := 6.0

var rng := RandomNumberGenerator.new()
var root: Node
var user: SimBody
var opp: SimBody
var design: HatsuDesign
var nen_type := NenType.Type.ENHANCER
var opponent: StringName = &"brawler"
var t := 0.0
## Mastery every move is performed at (-1: as written).
var mastery := -1.0

var _moves: Array[Dictionary] = []
var _pending: Array[Dictionary] = []
var _user_blow := 0.0
var _opp_blow := 0.5
var _user_busy := 0.0
var _blow_parity := 0
var _opp_parity := 0
var _skirmish_in := 0.0
var _silk := {}
var _silk_design: HatsuDesign
var _last_user_hp := USER_HEALTH
var _hp_track: Array[Vector2] = []

## Results.
var m := {
	"win": false, "time": MAX_TIME, "died": false, "hatsu_damage": 0.0, "melee_damage": 0.0,
	"ap_hatsu": 0.0, "held": 0.0, "stretch": 0.0, "longest": 0.0, "sealed": 0.0, "slowed": 0.0, "healed": 0.0, "drained": 0.0,
	"user_hp": USER_HEALTH, "uses": 0, "contacts": 0, "broke_free": 0,
}


func setup(parent: Node, user_design: HatsuDesign, user_type: int, opponent_kind: StringName, seed_value: int) -> void:
	root = parent
	design = user_design
	nen_type = user_type
	opponent = opponent_kind
	rng.seed = seed_value
	seed(seed_value) # HatsuProperty's electric jolt rolls the global die.
	user = SimBody.new(user_type, USER_HEALTH)
	opp = SimBody.new(NenType.Type.TRANSMUTER if opponent == &"tsumugi" else NenType.Type.ENHANCER, OPP_HEALTH)
	user.rng = rng
	opp.rng = rng
	user.name = "SimUser"
	opp.name = "SimOpponent"
	root.add_child(user)
	root.add_child(opp)
	user.global_position = Vector3.ZERO
	opp.global_position = Vector3(12.0, 0.0, 0.0)
	NenEffects.of(opp).broke_free.connect(func(_g: StringName) -> void: m.broke_free += 1)
	if design:
		for move in design.moves:
			_moves.append(_runtime(move))
	if opponent == &"tsumugi":
		_silk_design = OpponentHatsu.design_for(OpponentTier.Level.ADEPT)
		_silk = {"line_cd": 2.0, "cocoon_cd": 0.0, "cocoon_armed": false, "chant": -1.0}


func run() -> Dictionary:
	while t < MAX_TIME:
		_step()
		if opp.health <= 0.0:
			m.win = true
			m.time = t
			break
		if user.health <= 0.0:
			m.died = true
			m.time = t
			break
	m.user_hp = user.health
	m.drained = NenEffects.of(opp).drained_total
	return m


## Takes the fighters out of the world and hands them back to be freed a
## moment later (an elastic rebound's timer may still hold them).
func cleanup() -> Array[Node]:
	var out: Array[Node] = []
	for body: Node in [user, opp]:
		if is_instance_valid(body):
			body.get_parent().remove_child(body)
			out.append(body)
	return out


# --- The step -----------------------------------------------------------------------

func _step() -> void:
	t += DT
	var d := _distance()
	_user_brain(d)
	_opp_brain(d)
	_resolve_pending()
	_tick_moves()
	_move_bodies()
	for body: SimBody in [user, opp]:
		var fx := NenEffects.find(body)
		if fx:
			fx.step(DT)
		body.aura.technique_drain = _upkeep() if body == user else 0.0
		body.aura.step(DT)
	m.ap_hatsu += _upkeep() * DT
	var ofx := NenEffects.find(opp)
	if ofx:
		if not ofx.can_act():
			m.held += DT
			m.stretch += DT
			m.longest = maxf(m.longest, m.stretch)
		else:
			m.stretch = 0.0
		if ofx.has(&"seal"):
			m.sealed += DT
		if ofx.has(&"slow"):
			m.slowed += DT
	_hp_track.append(Vector2(t, user.health))
	if _hp_track.size() > 400:
		_hp_track.pop_front()


func _distance() -> float:
	return absf(opp.global_position.x - user.global_position.x)


func _move_bodies() -> void:
	for body: SimBody in [user, opp]:
		var fx := NenEffects.find(body)
		var extra := fx.compel_velocity() if fx else Vector3.ZERO
		body.global_position.x += (body.velocity.x + extra.x) * DT
		body.velocity *= exp(-FOOTING * DT)
	# They can't pass through each other.
	if opp.global_position.x < user.global_position.x + 0.5:
		opp.global_position.x = user.global_position.x + 0.5


func _walk(body: SimBody, toward: float, speed: float) -> void:
	var fx := NenEffects.find(body)
	var scale := fx.speed_scale() if fx else 1.0
	body.global_position.x += signf(toward) * speed * scale * DT


func _can_act(body: SimBody) -> bool:
	var fx := NenEffects.find(body)
	return fx == null or fx.can_act()


# --- The user ----------------------------------------------------------------------

func _user_brain(d: float) -> void:
	_user_blow -= DT
	_user_busy -= DT
	var act := _can_act(user) and not user.aura.is_exhausted
	user.guarding = false
	# Moves first: the one worth most per AP that fits the moment.
	if act and _user_busy <= 0.0:
		var best := -1
		var best_value := 0.0
		for i in _moves.size():
			if not _want(i, d):
				continue
			var value := _value(i, d)
			if value > best_value:
				best = i
				best_value = value
		if best >= 0:
			_use(best, d)
	# Footwork: hold the range a ready ranged move wants, else close in
	# (MELEE_WANT: the dead zone round it stays inside a blow's reach).
	var want := MELEE_WANT
	for rt in _moves:
		if rt.ready_ranged and rt.cooldown <= 0.0 and not rt.out:
			want = maxf(want, minf(float(rt.prof.max_range) * 0.55, 7.0))
	var speed := USER_SPEED if d > want else BACKPEDAL
	if absf(d - want) > 0.3:
		_walk(user, -1.0 if d < want else 1.0, speed * (0.6 if _user_busy > 0.0 else 1.0))
	# Blows.
	if act and _user_busy <= 0.0 and d <= _reach() and _user_blow <= 0.0:
		_user_blow = BLOW_EVERY
		_blow(user, opp)


func _reach() -> float:
	for rt in _moves:
		if rt.prof.kind == &"weapon" and rt.out:
			return MELEE_REACH + 0.5
	return MELEE_REACH


## A blow of `from` on `to` (jab and cross alternating).
func _blow(from: SimBody, to: SimBody) -> void:
	var parity := _blow_parity if from == user else _opp_parity
	if from == user:
		_blow_parity += 1
	else:
		_opp_parity += 1
	var held := not _can_act(to)
	if not held and rng.randf() > BLOW_LAND:
		return
	var base := 6.0 if parity % 2 == 0 else 10.0
	var density := from.density() * (1.6 if from == opp and opponent == &"tsumugi" else 1.0)
	var strike := Strike.new()
	strike.attacker = from
	strike.base_damage = base
	strike.attacker_density = density
	strike.strength = 1.0
	strike.direction = Vector3.RIGHT if from == user else Vector3.LEFT
	strike.point = to.global_position + Vector3.UP * 1.2
	to.guarding = not held and to == opp and rng.randf() < (0.45 if opponent == &"skirmisher" else 0.3)
	to.hit_kind = &"melee"
	var before := to.health
	to.take_strike(strike)
	to.guarding = false
	if from == user:
		m.melee_damage += before - to.health
		_on_user_blow_landed()
		if opponent == &"tsumugi" and _silk.get("cocoon_armed", false):
			_silk.cocoon_armed = false
			_silk.cocoon_cd = 7.0
			_silk_contact(1, 1.0)
	else:
		_on_user_struck()


# --- The opponent ------------------------------------------------------------------

func _opp_brain(d: float) -> void:
	_opp_blow -= DT
	var act := _can_act(opp) and not opp.aura.is_exhausted
	var want := MELEE_WANT
	var speed := OPP_SPEED
	if opponent == &"skirmisher":
		_skirmish_in -= DT
		if _skirmish_in <= 0.0:
			want = 5.0
			if _opp_blow <= -1.5:
				_skirmish_in = 1.8 # Dart in for a pair of blows.
		else:
			speed = 5.2
	if opponent == &"tsumugi":
		_tsumugi(d, act)
	if not act:
		return
	if absf(d - want) > 0.3:
		_walk(opp, -1.0 if d > want else 1.0, speed)
	if d <= MELEE_REACH and _opp_blow <= 0.0:
		_opp_blow = BLOW_EVERY * (1.1 if opponent == &"brawler" else 1.0)
		_blow(opp, user)


## Tsumugi's Raw Silk (Adept): her real moves through the real effects.
func _tsumugi(d: float, act: bool) -> void:
	_silk.line_cd -= DT
	_silk.cocoon_cd -= DT
	var usable := act and opp.density() > 0.0
	if _silk.chant >= 0.0:
		_silk.chant -= DT
		if _silk.chant < 0.0 and usable and d <= 12.0 and rng.randf() < 0.75:
			_silk_contact(0, 1.0)
		return
	if usable and _silk.line_cd <= 0.0 and d > 2.5 and d < 12.0 and opp.aura.reserve_ratio > 0.32:
		_silk.chant = 0.6
		_silk.line_cd = 5.0
		opp.aura.spend(7.0)
	if usable and not _silk.cocoon_armed and _silk.cocoon_cd <= 0.0 and d < 4.0:
		_silk.cocoon_armed = true


func _silk_contact(index: int, strength: float) -> void:
	var move: Dictionary = _silk_design.moves[mini(index, _silk_design.moves.size() - 1)]
	var c := HatsuContact.new()
	c.target = user
	c.caster = opp
	c.point = user.global_position + Vector3.UP
	c.direction = Vector3.LEFT
	c.strength = strength
	c.move = move
	var pots := P.move_potencies(_silk_design, move, NenType.Type.TRANSMUTER)
	for key: Variant in pots:
		pots[key] = float(pots[key]) * 1.0 # Adept skill.
	HatsuEffects.apply(c, pots)
	if P.property_of(move) != &"plain":
		HatsuProperty.apply_contact(c, pots.get(&"property", 1.0))


# --- Moves ------------------------------------------------------------------------

func _runtime(move: Dictionary) -> Dictionary:
	var pots := P.move_potencies(design, move, nen_type, mastery)
	var prof := _profile(move, float(pots.get(&"carrier", 1.0)))
	var cost_scale := P.mastery_factor(mastery, &"cost") if mastery >= 0.0 else 1.0
	prof.cost *= cost_scale
	prof.drain *= cost_scale
	var ranged: bool = prof.reach_kind == P.Reach.RANGED or prof.kind in [&"pillar", &"relay", &"puppet_line"]
	return {
		"move": move, "pots": pots, "prof": prof, "trigger": P.trigger_of(move),
		"cooldown": 0.0, "out": false, "left": 0.0, "armed": false, "fuse": -1.0,
		"charges": 0, "placed": NAN, "pulse": 0.0, "dwell": 0.0, "ready_ranged": ranged,
		"amount": 1.0, "first": true, "upkeep": 0.0,
	}


## True if move `i` should be used now.
func _want(i: int, d: float) -> bool:
	var rt: Dictionary = _moves[i]
	var prof: Dictionary = rt.prof
	if rt.cooldown > 0.0 or rt.out or rt.armed or rt.fuse >= 0.0:
		return false
	if user.aura.reserve - prof.cost < user.aura.stats.reserve_max * AP_FLOOR:
		return false
	var trig: StringName = rt.trigger
	if prof.reach_kind == P.Reach.SELF and P.has_effect(rt.move, &"swap") and P.effects_of(rt.move).size() == 1 \
			and not NenEffects.of(opp).is_marked_by(user):
		return false # An Exchange with nothing marked goes nowhere.
	if trig == &"after_strike" or trig == &"on_hit":
		return d < 6.0
	if prof.needs_mark and not NenEffects.of(opp).is_marked_by(user) and trig != &"after_strike" and trig != &"on_hit":
		return false
	match prof.reach_kind:
		P.Reach.SELF:
			return _self_wanted(rt, d)
		P.Reach.TOUCH:
			return d < 4.0
		P.Reach.AREA:
			return d <= prof.max_range
		P.Reach.TRAP:
			return d <= prof.max_range and d >= prof.min_range
		P.Reach.CONSTRUCT:
			return d <= prof.max_range
		_:
			return d <= prof.max_range and d >= prof.min_range


## What using move `i` now is worth, per AP (a player's sense of the moment:
## no binding a body already held, no marking a marked one, mending only
## when hurt).
func _value(i: int, d: float) -> float:
	var rt: Dictionary = _moves[i]
	var fx := NenEffects.of(opp)
	var held := not fx.can_act()
	var value := 0.5
	for e in P.effects_of(rt.move):
		match StringName(e.id):
			&"impact": value += 3.0
			&"bind", &"stun", &"compel": value += 0.3 if held or fx.dr_scale(StringName(e.id)) < 0.5 else 2.5
			&"seal": value += 0.2 if fx.has(&"seal") or fx.resists(&"seal") else 3.0
			&"slow": value += 0.2 if fx.has(&"slow") else 1.2
			&"mark": value += 0.1 if fx.is_marked_by(user) else 2.0
			&"drain": value += 2.0 if user.aura.reserve_ratio < 0.7 else 0.8
			&"heal": value += 3.0 if user.health < USER_HEALTH * 0.7 else 0.2
			&"shield": value += 0.2 if NenEffects.of(user).has(&"shield") else 1.5
			&"pull": value += 1.5 if d > 2.5 else 0.1
			&"knockback": value += 0.8
			&"pact": value += 0.2 if fx.has(&"pact") else 2.2
			_: value += 0.3
	if rt.prof.kind in [&"foresight", &"rewind"]:
		value += 2.0
	return value / (float(rt.prof.cost) + 4.0)


func _self_wanted(rt: Dictionary, d: float) -> bool:
	var move: Dictionary = rt.move
	var hurt := user.health < USER_HEALTH * 0.7
	if rt.prof.kind == &"rewind":
		return _recent_loss() > 22.0
	if P.has_effect(move, &"heal") and hurt:
		return true
	if P.has_effect(move, &"shield") and d < 4.0 and not NenEffects.of(user).has(&"shield"):
		return true
	if rt.prof.kind == &"foresight" and d < 3.0:
		return true
	return false


func _recent_loss() -> float:
	for sample in _hp_track:
		if t - sample.x <= 3.0:
			return maxf(0.0, sample.y - user.health)
	return 0.0


## Uses move `i` (pays, then sets it off or arms it).
func _use(i: int, d: float) -> void:
	var rt: Dictionary = _moves[i]
	var prof: Dictionary = rt.prof
	m.uses += 1
	match rt.trigger:
		&"after_strike", &"on_hit":
			rt.armed = true
			return
		&"delay":
			rt.fuse = P.delay_seconds(rt.move)
			rt.placed = opp.global_position.x if prof.reach_kind in [P.Reach.TRAP, P.Reach.AREA] else NAN
			return
		&"charge":
			var rate := lerpf(0.6, 1.5, P.param_value(rt.move, P.KIND_TRIGGER, &"gather")) \
				* lerpf(0.55, 1.0, clampf(float(rt.pots.carrier), 0.0, 1.0))
			if mastery >= 0.0:
				rate *= P.mastery_factor(mastery, &"form")
			var hold := minf(1.2 / rate, 1.6)
			_user_busy = hold
			_spend(CHARGE_COST * hold * (P.mastery_factor(mastery, &"cost") if mastery >= 0.0 else 1.0))
			rt.amount = 1.0 - pow(1.0 - minf(1.0, hold * rate / 1.2), 2.0)
			_pending.append({"at": t + hold, "go": i})
			rt.out = true
			return
		&"proximity":
			_set_off(i, d, true)
			return
	_set_off(i, d, false)


## The carrier goes out: costs, then what it does over time is _tick_moves'.
func _set_off(i: int, d: float, waiting: bool) -> void:
	var rt: Dictionary = _moves[i]
	var prof: Dictionary = rt.prof
	_spend(prof.cost)
	rt.out = true
	rt.first = true
	rt.dwell = 0.0
	rt.left = prof.lasting
	rt.charges = int(prof.charges)
	_user_busy = maxf(_user_busy, prof.windup * 0.6)
	if waiting or prof.kind == &"mine":
		rt.placed = clampf(opp.global_position.x - 0.8, user.global_position.x, INF) if prof.reach_kind != P.Reach.SELF else user.global_position.x
		rt.left = maxf(prof.life, 0.5)
		rt["waiting"] = true
		return
	rt["waiting"] = false
	if rt.trigger == &"echo" and prof.mode in [&"projectile", &"instant"]:
		# The echo: the same carrier again after the lag, at fidelity of its
		# strength and AP, aimed where the first went (_resolve_pending).
		_pending.append({"at": t + P.echo_lag(rt.move), "echo": i, "dist": d})
	match prof.mode:
		&"projectile":
			var flight := d / maxf(prof.speed, 1.0)
			_pending.append({"at": t + prof.windup + flight, "hit": i, "dist": d, "flight": flight})
			rt.left = prof.windup + flight + 0.05
		&"instant":
			_pending.append({"at": t + prof.windup, "hit": i, "dist": d, "flight": 0.0})
			rt.left = prof.windup + 0.05
		&"lasting":
			rt.pulse = prof.windup
			rt.placed = opp.global_position.x if prof.get("thrown", false) else NAN
		&"blows":
			rt.left = prof.lasting
		&"self":
			_pending.append({"at": t + prof.windup, "self": i})
			rt.left = prof.windup + prof.lasting


func _spend(amount: float) -> void:
	if amount <= 0.0:
		return
	user.aura.spend(minf(amount, user.aura.reserve))
	m.ap_hatsu += amount


func _upkeep() -> float:
	var total := 0.0
	for rt in _moves:
		if rt.out and (rt.prof.mode == &"lasting" or rt.prof.kind == &"weapon") and not rt.get("waiting", false):
			total += float(rt.prof.drain)
		elif rt.armed:
			total += 0.7
	return total


func _resolve_pending() -> void:
	var i := 0
	while i < _pending.size():
		var p: Dictionary = _pending[i]
		if float(p.at) > t:
			i += 1
			continue
		_pending.remove_at(i)
		if p.has("go"):
			# A charge let loose.
			var rt: Dictionary = _moves[p.go]
			rt.out = false
			_set_off(p.go, _distance(), false)
		elif p.has("hit"):
			_arrive(p.hit, float(p.flight), float(p.get("scale", 1.0)))
		elif p.has("echo"):
			var rt: Dictionary = _moves[p.echo]
			var fidelity := P.echo_fidelity(rt.move)
			_spend(float(rt.prof.cost) * fidelity)
			var flight := float(p.dist) / maxf(float(rt.prof.speed), 1.0) if rt.prof.mode == &"projectile" else 0.0
			# Aimed where the first went: the body has had the lag to move off it.
			_pending.append({"at": t + float(rt.prof.windup) * 0.5 + flight, "hit": p.echo, "dist": p.dist,
				"flight": flight + P.echo_lag(rt.move) * 0.5, "scale": fidelity})
		elif p.has("self"):
			_self_contact(p.self)
		elif p.has("unevade"):
			user.evade = 0.0


## A projectile or instant carrier arrives: does it land?
func _arrive(i: int, flight: float, scale := 1.0) -> void:
	var rt: Dictionary = _moves[i]
	var prof: Dictionary = rt.prof
	var d := _distance()
	if d > prof.max_range + 1.0:
		return
	if rng.randf() > _land_chance(prof, flight):
		return
	var falloff := clampf(1.0 - 0.5 * d / maxf(prof.max_range, 1.0), 0.45, 1.0) if prof.falloff else 1.0
	_contact(i, opp, falloff * float(rt.amount) * scale)
	if prof.kind == &"seeker" or prof.kind == &"shot":
		rt.amount = 1.0


## Chance a thrown carrier lands: the longer it flies, the more a free body
## steps aside; a held or slowed one can't.
func _land_chance(prof: Dictionary, flight: float) -> float:
	var fx := NenEffects.find(opp)
	var mobility := fx.speed_scale() if fx else 1.0
	if fx and not fx.can_act():
		mobility = 0.0
	return clampf(float(prof.hit) - flight * 0.35 * float(prof.dodge) * mobility, 0.1, 0.98)


func _tick_moves() -> void:
	var d := _distance()
	for i in _moves.size():
		var rt: Dictionary = _moves[i]
		var prof: Dictionary = rt.prof
		rt.cooldown = maxf(0.0, rt.cooldown - DT)
		if rt.fuse >= 0.0:
			rt.fuse -= DT
			if rt.fuse < 0.0:
				if not is_nan(rt.placed):
					# Thrown down where they stood: did they stay?
					if absf(opp.global_position.x - rt.placed) <= prof.radius + 0.4:
						_spend(prof.cost)
						_contact(i, opp, 1.0)
					rt.placed = NAN
					rt.cooldown = prof.cooldown
				else:
					_set_off(i, d, false)
		if not rt.out:
			continue
		rt.left -= DT
		if rt.get("waiting", false):
			# Lying in wait: set off when they come close.
			if absf(opp.global_position.x - float(rt.placed)) <= maxf(prof.radius, 1.2) + (1.6 if prof.reach_kind == P.Reach.SELF else 0.0):
				rt["waiting"] = false
				if prof.mode == &"lasting":
					rt.left = prof.lasting
					rt.pulse = 0.0
				else:
					_contact(i, opp, 1.0)
					_end(i)
					continue
			elif rt.left <= 0.0:
				_end(i)
			continue
		if prof.mode == &"lasting":
			rt.pulse -= DT
			if rt.pulse <= 0.0:
				rt.pulse += 0.2
				if _in_lasting_reach(rt, d):
					_contact(i, opp, float(prof.strength), rt.dwell, rt.first)
					rt.first = false
					rt.dwell += 0.2
					if prof.kind == &"puppet":
						NenEffects.of(opp).set_compel(Vector3.ZERO, 1.0, user, 0.3)
				elif prof.kind == &"tether" and not rt.first:
					rt.left = 0.0 # Lost its hold.
				elif prof.kind == &"puppet" and rt.first:
					rt.left = 0.0
		if rt.left <= 0.0 and rt.charges <= 0:
			_end(i)
		elif rt.left <= 0.0:
			rt.charges = 0
			_end(i)


func _in_lasting_reach(rt: Dictionary, d: float) -> bool:
	var prof: Dictionary = rt.prof
	match prof.kind:
		&"tether":
			if rt.first:
				return d <= prof.max_range and rng.randf() < _land_chance(prof, d / 34.0)
			return d <= prof.max_range + 2.0
		&"beam":
			return d <= prof.max_range and rng.randf() < float(prof.keep)
		&"field":
			if not is_nan(rt.placed):
				return absf(opp.global_position.x - float(rt.placed)) <= prof.radius
			return d <= prof.radius
		&"puppet":
			if rt.first:
				return d <= prof.max_range and rng.randf() < float(prof.hit)
			return true
		&"sentinel":
			# A ram, then the drift back (manipulation.gd LUNGE_TIME and the
			# return): one every ~1.4 s while someone is in its watch. (Timed
			# on the dwell before, which only grows on contact: it never rammed.)
			rt["ram"] = float(rt.get("ram", 0.0)) - 0.2
			if d <= prof.radius and float(rt.ram) <= 0.0:
				rt.ram = 1.4
				return true
			return false
	return d <= prof.max_range


func _end(i: int) -> void:
	var rt: Dictionary = _moves[i]
	rt.out = false
	rt.armed = false
	rt.cooldown = rt.prof.cooldown
	rt.placed = NAN
	rt["waiting"] = false
	if rt.prof.kind == &"puppet":
		NenEffects.of(opp).release_compel()


## The user's blow landed: touch carriers deliver, Follow-through goes off.
func _on_user_blow_landed() -> void:
	var d := _distance()
	for i in _moves.size():
		var rt: Dictionary = _moves[i]
		if rt.out and rt.prof.mode == &"blows" and rt.charges > 0:
			rt.charges -= 1
			_contact(i, opp, float(rt.prof.strength))
			if rt.charges <= 0:
				_end(i)
		elif rt.armed and rt.trigger == &"after_strike":
			rt.armed = false
			_set_off(i, d, false)
			if rt.prof.mode == &"blows":
				rt.charges -= 1
				_contact(i, opp, 1.0)


## The user was struck: Riposte moves answer.
func _on_user_struck() -> void:
	var d := _distance()
	for i in _moves.size():
		var rt: Dictionary = _moves[i]
		if rt.armed and rt.trigger == &"on_hit":
			rt.armed = false
			_set_off(i, d, false)
	# Tsumugi's Cocoon answers the user's blows, not hers: see _blow.


func _self_contact(i: int) -> void:
	var rt: Dictionary = _moves[i]
	if rt.prof.kind == &"foresight":
		user.evade = 0.4 * clampf(float(rt.pots.carrier), 0.3, 1.3)
		_pending.append({"at": t + float(rt.prof.lasting), "unevade": true})
	if rt.prof.kind == &"rewind":
		var restore := _recent_loss() * lerpf(0.4, 1.0, P.param_value(rt.move, P.KIND_CARRIER, &"restore")) * clampf(float(rt.pots.carrier), 0.3, 1.2)
		user.health = minf(USER_HEALTH, user.health + restore)
		m.healed += restore
	_contact(i, user, 1.0)


## A contact of move `i` on `target`: the real effects.
func _contact(i: int, target: SimBody, strength: float, dwell := 0.0, first := true) -> void:
	var rt: Dictionary = _moves[i]
	if target == opp and P.reach(P.carrier_of(rt.move)) == P.Reach.SELF:
		target = user
	var c := HatsuContact.new()
	c.target = target
	c.caster = user
	c.point = target.global_position + Vector3.UP
	c.normal = Vector3.LEFT
	c.direction = Vector3.RIGHT
	c.strength = clampf(strength, 0.0, 1.0)
	c.dwell = dwell
	c.first = first
	c.move = rt.move
	c.potency = float(rt.pots.carrier)
	var hp_before := user.health
	var opp_before := opp.health
	if target == user and P.has_effect(rt.move, &"swap"):
		_swap_with_mark(c, rt.pots)
	HatsuEffects.apply(c, rt.pots)
	if P.property_of(rt.move) != &"plain":
		HatsuProperty.apply_contact(c, float(rt.pots.get(&"property", 1.0)))
	# Mending on one's own blows lands on the user: HatsuEffects.apply sends
	# it there itself (HatsuParts.mends_user), as in the game. A zone's
	# mending reaches whoever stands in it, not its maker (the field never
	# touches its own user), so the sim no longer mends the user from one.
	m.healed += maxf(0.0, user.health - hp_before)
	m.hatsu_damage += maxf(0.0, opp_before - opp.health)
	m.contacts += 1
	# Tsumugi's Cocoon answers a blow.
	if opponent == &"tsumugi" and target == opp and _silk.get("cocoon_armed", false) and opp_before > opp.health:
		_silk.cocoon_armed = false
		_silk.cocoon_cd = 7.0
		if _distance() < 3.5:
			_silk_contact(1, 1.0)


## An Exchange from the user's own body trades places with the body they
## have marked (ComposedHatsu._redirect_swap): the swap becomes its own
## contact on the marked opponent and the rest of the move stays on the user.
## On the sim's line two bodies trading places keep the same gap, so they are
## put back in order afterwards: what counts is the daze the exchange leaves.
func _swap_with_mark(c: HatsuContact, pots: Dictionary) -> void:
	var swap_effects: Array[Dictionary] = []
	var rest: Array[Dictionary] = []
	for e in P.effects_of(c.move):
		(swap_effects if StringName(e.get("id", &"")) == &"swap" else rest).append(e)
	if NenEffects.of(opp).is_marked_by(user):
		var swap := HatsuContact.new()
		swap.target = opp
		swap.caster = user
		swap.point = opp.global_position
		swap.direction = Vector3.RIGHT
		swap.strength = c.strength
		swap.move = c.move.duplicate()
		swap.move["effects"] = swap_effects
		swap.potency = c.potency
		var at_user := user.global_position.x
		var at_opp := opp.global_position.x
		HatsuEffects.apply(swap, pots)
		user.global_position.x = minf(at_user, at_opp)
		opp.global_position.x = maxf(at_user, at_opp)
		m.contacts += 1
	c.move = c.move.duplicate()
	c.move["effects"] = rest


# --- Carrier profiles ----------------------------------------------------------------------

## How a carrier delivers, from its script's numbers (see the file comment).
## kind, reach_kind, mode (projectile | instant | lasting | blows | self),
## min_range, max_range, windup, speed (m/s), hit (chance at no flight),
## dodge (how much a free body evades per second of flight), cost (AP lump),
## drain (AP/s while out), lasting (s), charges (blows), radius, life (a trap
## lying armed), cooldown, strength (contact strength per touch), keep (a
## beam staying on), falloff, needs_mark.
func _profile(move: Dictionary, potency: float) -> Dictionary:
	var carrier := P.carrier_of(move)
	var pv := func(id: StringName) -> float: return P.param_value(move, P.KIND_CARRIER, id)
	var prop := P.property_of(move)
	var speed_scale := HatsuProperty.speed_scale(prop)
	var pc := clampf(potency, 0.3, 1.4)
	var power := clampf(NenType.affinity(nen_type, P.category_of(P.KIND_CARRIER, carrier)), 0.1, 1.0)
	var p := {
		"kind": carrier, "reach_kind": P.reach(carrier), "mode": &"instant", "min_range": 0.0, "max_range": 3.0,
		"windup": 0.3, "speed": 0.0, "hit": 0.9, "dodge": 1.0, "cost": 6.0, "drain": 0.0, "lasting": 0.0,
		"charges": 0, "radius": 0.0, "life": 0.0, "cooldown": 0.6, "strength": 1.0, "keep": 1.0, "falloff": false,
		"needs_mark": false,
	}
	match carrier:
		&"body":
			var pulses := 1 + roundi(3.0 * pv.call(&"pulses"))
			p.merge({"mode": &"self", "windup": lerpf(0.8, 0.32, pv.call(&"gather")) + 0.55 * (pulses - 1),
				"cost": 6.0 * lerpf(0.6, 1.6, pv.call(&"focus")) * pulses, "cooldown": 1.0}, true)
		&"strike":
			var blows := 1 + roundi(4.0 * pv.call(&"blows"))
			p.merge({"mode": &"blows", "windup": 0.42, "charges": blows, "lasting": lerpf(4.0, 14.0, pv.call(&"linger")),
				"cost": 3.2 * blows * lerpf(0.6, 1.5, pv.call(&"density")), "strength": clampf(lerpf(0.6, 1.3, pv.call(&"density")), 0.0, 1.0),
				"cooldown": 0.5}, true)
		&"one_point":
			p.merge({"mode": &"blows", "windup": lerpf(0.9, 0.45, pv.call(&"gather")), "charges": 1, "lasting": 4.0,
				"cost": 5.0 + 4.0 * pv.call(&"concentration"), "strength": 1.0, "cooldown": 0.8}, true)
		&"cling":
			p.merge({"mode": &"blows", "windup": 0.2, "charges": 2, "lasting": 6.0, "cost": 4.0, "strength": 0.8, "cooldown": 1.5}, true)
		&"current":
			p.merge({"mode": &"blows", "windup": 0.35, "charges": 4, "lasting": 7.0, "cost": 2.5 * 3.0 + 3.0 * 4,
				"strength": clampf(lerpf(0.6, 1.1, pv.call(&"voltage")), 0.0, 1.0), "cooldown": 1.0}, true)
		&"shot":
			p.merge({"mode": &"projectile", "windup": 0.5 + 0.6 / lerpf(0.7, 1.4, pv.call(&"gather")), "max_range": 11.0 * power * lerpf(0.65, 1.4, pv.call(&"reach")) * 1.6,
				"speed": 20.0 * lerpf(0.8, 1.25, pv.call(&"velocity")) * speed_scale, "hit": 0.92, "dodge": 1.0,
				"cost": 16.0 * 0.6 * 0.5 / 0.6, "cooldown": 0.3, "falloff": true}, true) # carriers/shot.gd BALL_COST
		&"seeker":
			p.merge({"mode": &"projectile", "windup": 0.9, "max_range": 18.0, "speed": 20.0 * 0.36 * lerpf(0.75, 1.5, pv.call(&"velocity")) * speed_scale,
				"hit": 0.95, "dodge": lerpf(0.6, 0.15, pv.call(&"tracking")), "cost": 10.0, "cooldown": 0.6}, true) # shot.gd BALL_COST
		&"mine":
			p.merge({"mode": &"instant", "max_range": 12.0, "radius": lerpf(1.6, 4.0, pv.call(&"blast")) * lerpf(0.35, 0.8, pv.call(&"sensitivity")) + 0.6,
				"life": lerpf(12.0, 45.0, pv.call(&"patience")) * pc, "cost": 11.0, "cooldown": 1.0}, true)
			p.reach_kind = P.Reach.TRAP
		&"beam":
			var width: float = pv.call(&"width")
			p.merge({"mode": &"lasting", "windup": 0.32, "max_range": AuraShotModel.half_distance(power) * lerpf(0.55, 1.3, pv.call(&"reach")) * 1.4,
				"lasting": lerpf(1.5, 5.0, pv.call(&"duration")) * pc, "cost": 6.0 * lerpf(0.8, 1.3, width),
				"drain": 5.5 * lerpf(0.7, 1.5, width) / maxf(sqrt(power), 0.5), "keep": lerpf(0.55, 0.9, width), "cooldown": 1.0,
				"strength": 0.8}, true)
		&"field":
			var r: float = lerpf(2.0, 6.5, pv.call(&"radius")) * clampf(0.6 + 0.4 * potency, 0.5, 1.3)
			var thrown: bool = float(pv.call(&"anchor")) > 0.5
			p.merge({"mode": &"lasting", "windup": 1.0, "radius": r, "max_range": (11.0 if thrown else r), "thrown": thrown,
				"lasting": lerpf(3.0, 10.0, pv.call(&"duration")) * clampf(potency, 0.5, 1.4), "cost": 5.0 + 1.6 * r,
				"drain": (1.2 + 0.45 * r) / clampf(potency, 0.5, 1.2), "cooldown": 1.5, "strength": 0.85, "life": 20.0}, true)
		&"slab":
			p.merge({"mode": &"instant", "max_range": 6.0, "windup": 0.8, "hit": 0.5, "cost": 8.0, "cooldown": 1.5, "radius": 1.0, "life": 8.0}, true)
		&"bulwark":
			p.merge({"mode": &"instant", "max_range": 2.4, "windup": 0.5, "hit": 0.95, "cost": 10.0, "cooldown": 3.0, "radius": 2.4, "life": 6.0}, true)
		&"pillar":
			p.merge({"mode": &"instant", "max_range": 12.0, "windup": 0.55, "hit": 0.78, "cost": 9.0, "cooldown": 1.2, "radius": 1.0, "life": 20.0}, true)
		&"tether":
			p.merge({"mode": &"lasting", "windup": 0.16, "max_range": lerpf(6.0, 18.0, pv.call(&"reach")) * clampf(0.6 + 0.4 * potency, 0.5, 1.3),
				"lasting": clampf(lerpf(2.5, 8.0, pv.call(&"strength")) * clampf(potency, 0.5, 1.4), 0.0, 1.6 + 1.0), "hit": 0.85, "dodge": 1.0,
				"cost": 7.0, "drain": (1.5 + 2.5 * pv.call(&"reel")) / clampf(potency, 0.5, 1.2), "cooldown": 0.8, "strength": 0.85}, true)
		&"weapon":
			# Held, it costs upkeep (weapon.gd drain_per_second); the sim left
			# that out and the arm was nearly free for its whole duration.
			p.merge({"mode": &"blows", "windup": 0.55, "charges": 99, "lasting": lerpf(6.0, 20.0, pv.call(&"duration")) * pc,
				"cost": 10.0 * lerpf(0.8, 1.3, pv.call(&"size")), "strength": 0.85, "cooldown": 1.0,
				"drain": lerpf(0.8, 1.8, pv.call(&"size")) / clampf(potency, 0.5, 1.2)}, true)
		&"puppet_line":
			p.merge({"mode": &"projectile", "windup": 0.6, "max_range": lerpf(6.0, 14.0, pv.call(&"reach")), "speed": 16.0,
				"hit": 0.75, "cost": 6.0, "cooldown": 1.2, "falloff": false}, true)
		&"sentinel":
			p.merge({"mode": &"lasting", "windup": 0.6, "radius": lerpf(2.5, 5.0, pv.call(&"vigilance")), "max_range": 30.0,
				"lasting": lerpf(8.0, 25.0, pv.call(&"duration")) * pc, "cost": 12.0, "drain": 1.0, "cooldown": 2.0, "strength": 0.8}, true)
		&"puppet":
			var will := potency * lerpf(0.6, 1.5, pv.call(&"force"))
			p.merge({"mode": &"lasting", "windup": 0.32, "max_range": lerpf(6.0, 16.0, pv.call(&"reach")),
				"lasting": lerpf(3.0, 9.0, pv.call(&"duration")) * clampf(will, 0.3, 1.0), "hit": 0.85, "cost": 8.0,
				"drain": 3.0 * lerpf(0.7, 1.4, pv.call(&"force")) + 2.0, "cooldown": 2.0, "needs_mark": true}, true)
			if P.trigger_of(move) in [&"after_strike", &"on_hit"]:
				p.max_range = 2.0
		&"foresight":
			p.merge({"mode": &"self", "windup": 0.2, "lasting": lerpf(1.0, 3.0, pv.call(&"duration")) * pc, "cost": 11.0, "cooldown": 3.0}, true)
		&"rewind":
			p.merge({"mode": &"self", "windup": 0.6, "cost": 16.0, "cooldown": 4.0}, true)
		&"relay":
			# carriers/relay.gd: a spark down the mark's thread (it follows the
			# body, so little to dodge), SEND_COST + SPARK_COST, COOLDOWN.
			p.merge({"mode": &"projectile", "windup": 0.2, "max_range": lerpf(10.0, 40.0, pv.call(&"range")) * clampf(0.75 + 0.25 * potency, 0.6, 1.2),
				"radius": lerpf(1.2, 3.5, pv.call(&"radius")), "speed": lerpf(18.0, 45.0, pv.call(&"speed")) * speed_scale,
				"hit": 0.97, "dodge": 0.25, "cost": 7.0, "cooldown": 0.6, "needs_mark": true}, true)
	return p
