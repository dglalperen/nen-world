class_name HatsuEffects
extends RefCounted
## What a composed ability does to whatever it reaches. ComposedHatsu calls
## apply() for every HatsuContact a carrier emits; one-off effects (impact,
## knockback, pull, swap, heal) happen at once, lasting ones go into the
## target's NenEffects. Works on any target: training dummies, the sparring
## partner, loose props, the user (body carrier).
##
## CONTRACT (main agent). The effects agent implements it.
##
## How strong: every effect's strength is
##   potency (the user's affinity for the effect's category × conditions)
##   × HatsuParts.level_strength(move.effects[i].level) (Light 0.7, Firm 1,
##     Deep 1.35; potencies never include it, so it is applied only here)
##   × contact.strength (how fully the carrier arrived)
## and its own tunables (effect_params, 0..1 in move.params[effect id]).
## Durations grow more gently with potency and level (dur_scale).
##
## Lasting carriers (beam, field, tether, slab, puppet) repeat a contact every
## ~0.2 s with `dwell` set: the first one acts in full; after that one-off
## effects act per second of dwell (NenEffects.dwell_step: the time since the
## last pulse, so damage and healing are per second however often it pulses,
## landing in ticks), lasting effects are kept topped up.
##
## The property: HatsuProperty.impact_scale is applied once, here (impact);
## its own touch (HatsuProperty.apply_contact) is ComposedHatsu's call.
## In: inside apply() NenFx.hidden / NenFx.see hold the caster's concealment;
## captions, bursts and hit flashes hide, lasting visuals join "in_hidden".
##
## Effects that make no sense on oneself (impact, bind, drain...) do nothing
## when the target is the caster; heal, shield, mark and reveal work on self.
## Seal, drain and stun need a Nen user / a body; props shrug them off.

## Impact: base damage (DamageModel units, like a strong blow) and how much
## aura density the ability carries per unit of strength.
const IMPACT_BASE := 8.0
const IMPACT_DENSITY := 4.0
const IMPACT_IMPULSE := 40.0
## Share of the one-off impact a lasting carrier deals per second of dwell.
const DWELL_SHARE := 0.35
## Heal: health restored at param 0 and 1 (× strength). 8..38 -> 5..22:
## once Mending on one's own blows healed the user instead of the body
## struck, it became the strongest Enhancement pick in the duel sim (+0.73
## lift; a Whole Body that only mends won most fights on bare fists).
const HEAL_RANGE := Vector2(5.0, 22.0)
## Knockback impulse range (N·s).
const KNOCKBACK_RANGE := Vector2(40.0, 200.0)
## The aura that throws a body strikes it as it goes: base damage at force 0
## and 1 (DamageModel units, × strength), carried at a light density
## (KNOCKBACK_DENSITY per unit of strength). About 60 % of an Impact at the
## defaults. Before, Repulsion did no harm at all, and as Emission's own
## effect it left the Emitter's random designs the weakest of the six in the
## duel sim (effect:knockback -0.34, the type 0.24 below the field).
const KNOCKBACK_DAMAGE := Vector2(3.0, 8.0)
const KNOCKBACK_DENSITY := 2.0
## Pull: how far (m) it draws the body in, at param 0 and 1.
const PULL_RANGE := Vector2(1.0, 4.0)
## How close (m) a pull brings a body at most.
const PULL_STOP := 1.1

## Plain-word captions shown over the body when an effect takes hold.
const WORDS := {
	&"shield": "SHIELDED", &"knockback": "THROWN", &"pull": "PULLED", &"compel": "COMPELLED",
	&"mark": "MARKED", &"bind": "BOUND", &"seal": "SEALED", &"slow": "SLOWED", &"stun": "STUNNED",
	&"drain": "DRAINED", &"swap": "SWAPPED", &"reveal": "REVEALED", &"pact": "COVENANT",
}
## Effects that only make sense on someone else.
const NOT_ON_SELF: Array[StringName] = [&"impact", &"knockback", &"pull", &"compel", &"bind", &"seal",
	&"slow", &"stun", &"drain", &"swap", &"pact"]

## Tunables. Their `cost` (all <= 1) is a share of the effect's base cost in
## HatsuParts (× SHARE_COST_SCALE): turning one all the way up costs that much.
const PARAMS := {
	&"impact": [
		{"id": &"power", "label": "Power", "description": "How much aura the blow carries: harder hits, more capacity.", "cost": 0.5, "default": 0.5},
	],
	&"heal": [
		{"id": &"amount", "label": "Amount", "description": "Health restored by one touch (per second while it lasts).", "cost": 0.5, "default": 0.5},
	],
	&"shield": [
		{"id": &"hardness", "label": "Hardness", "description": "How much the hardened layer adds to the aura's defence.", "cost": 0.5, "default": 0.5},
		{"id": &"duration", "label": "Duration", "description": "How long the layer holds (3 to 10 s).", "cost": 0.3, "default": 0.5},
	],
	&"knockback": [
		{"id": &"force", "label": "Force", "description": "How hard the body is thrown away from the contact.", "cost": 0.4, "default": 0.5},
	],
	&"pull": [
		{"id": &"reach", "label": "Reach", "description": "How far the body is drawn in toward the user (1 to 4 m).", "cost": 0.4, "default": 0.5},
	],
	&"compel": [
		{"id": &"grip", "label": "Grip", "description": "How completely the body obeys: past half, it can't act on its own.", "cost": 0.6, "default": 0.5},
		{"id": &"duration", "label": "Duration", "description": "How long it is steered (1 to 4 s).", "cost": 0.4, "default": 0.5},
	],
	&"mark": [
		{"id": &"duration", "label": "Duration", "description": "How long the mark stays on (15 to 90 s). Only Gyo sees it.", "cost": 0.3, "default": 0.5},
	],
	&"bind": [
		{"id": &"grip", "label": "Grip", "description": "How tightly it holds: past half, the body can't move or strike.", "cost": 0.5, "default": 0.5},
		{"id": &"duration", "label": "Duration", "description": "How long it holds (1 to 4 s).", "cost": 0.4, "default": 0.5},
	],
	&"seal": [
		{"id": &"duration", "label": "Duration", "description": "How long the nodes stay forced shut (1 to 4 s).", "cost": 0.6, "default": 0.5},
	],
	&"slow": [
		{"id": &"drag", "label": "Drag", "description": "How much speed the body loses (30% to 80%).", "cost": 0.4, "default": 0.5},
		{"id": &"duration", "label": "Duration", "description": "How long it drags (2 to 6 s).", "cost": 0.3, "default": 0.5},
	],
	&"stun": [
		{"id": &"duration", "label": "Duration", "description": "How long the body can't act (0.4 to 1.6 s).", "cost": 0.6, "default": 0.5},
	],
	&"drain": [
		{"id": &"rate", "label": "Rate", "description": "How fast aura flows out of the body into the user.", "cost": 0.5, "default": 0.5},
		{"id": &"duration", "label": "Duration", "description": "How long the flow lasts (2 to 6 s).", "cost": 0.3, "default": 0.5},
	],
	&"swap": [
		{"id": &"daze", "label": "Daze", "description": "How long the other is left reeling after the exchange (0 to 1 s).", "cost": 0.3, "default": 0.3},
	],
	&"reveal": [
		{"id": &"radius", "label": "Radius", "description": "How far around the contact hidden things show (4 to 16 m).", "cost": 0.4, "default": 0.5},
		{"id": &"duration", "label": "Duration", "description": "How long they stay shown (3 to 12 s).", "cost": 0.3, "default": 0.5},
	],
	&"pact": [
		{"id": &"duration", "label": "Term", "description": "How long the covenant binds (5 to 15 s).", "cost": 0.3, "default": 0.5},
		{"id": &"toll", "label": "Toll", "description": "How hard a broken covenant strikes back, and how long it holds the breaker still.", "cost": 0.5, "default": 0.5},
	],
}

## Covenant (round 3, Manipulation): the price of breaking it, at toll 0 and
## 1 (× strength): a blow of aura on the breaker (DamageModel units) and the
## seconds it is held still (a stun: diminishing returns apply). Tuned in the
## duel sim so a broken covenant costs the breaker about what two of its own
## clean blows would cost the user, and buys the user a free exchange.
## First pass (9..22) made it the strongest effect in random designs (lift
## +0.93, second only to impact, which every damage build carries): the
## opponent always swings, so the toll always paid. Trimmed to 7..17 and the
## part made dearer (7 -> 8) so it stays a strong Manipulator pick, not a must.
const PACT_TOLL_DAMAGE := Vector2(7.0, 17.0)
const PACT_TOLL_STILL := Vector2(0.5, 1.3)


## Applies every effect of `contact.move` to `contact.target`. `potencies`
## maps effect id -> strength of that effect for this user (HatsuParts.potency_of).
## The property's own touch uses potencies[&"property"] (or [property id]).
static func apply(contact: HatsuContact, potencies: Dictionary) -> void:
	if contact == null or not NenTarget.alive(contact.target):
		return
	var move := contact.move
	var property := StringName(str(move.get("property", &"plain")))
	if property == &"":
		property = &"plain"
	var shade := HatsuTint.of_contact(contact) # The ability's colour (stamped by its carrier).
	var target := contact.target
	var fx := NenEffects.of(target)
	NenFx.begin_contact(contact)
	var dwell_dt := fx.dwell_step(contact)
	var lasting := not (contact.first and contact.dwell <= 0.0)
	# The property's own voice on what it reached (HatsuSfx), at most every TOUCH_INTERVAL.
	if property != &"plain" and fx.touch_due(contact, &"property_sound", HatsuProperty.TOUCH_INTERVAL):
		NenFx.hatsu(&"property_layer", [property, &"contact", contact.point, clampf(contact.strength, 0.3, 1.0), 1.0, -14.0 * NenFx.hidden])
	# Mastery (HatsuParts.move_potencies hands it on): holds last longer.
	var dur_gain := HatsuParts.mastery_factor(float(potencies[&"mastery"]), &"duration") if potencies.has(&"mastery") else 1.0
	var hold_gain := HatsuProperty.hold_scale(property) # Barbed: the hooks keep the grip in.
	var words: Array[String] = []
	var big := false
	# Mending carried on one's own blows or hands lands on the user, not on
	# what they strike (HatsuParts.mends_user): a fist of Mending knits its
	# owner's wounds. Before, it healed the body it struck, so Mending
	# Knuckle's every blow handed its opponent back more than it took.
	var carrier := HatsuParts.carrier_of(move)
	var mending: Array[Dictionary] = []
	var redirect := target != contact.caster and NenTarget.alive(contact.caster)
	for e: Variant in move.get("effects", []):
		var id: StringName
		var level := HatsuParts.DEFAULT_LEVEL
		if e is Dictionary:
			id = StringName(str(e.get("id", "")))
			level = int(e.get("level", HatsuParts.DEFAULT_LEVEL))
		else:
			id = StringName(str(e))
		if not HatsuParts.EFFECTS.has(id):
			continue
		if target == contact.caster and id in NOT_ON_SELF:
			continue
		if redirect and HatsuParts.mends_user(carrier, id):
			mending.append({"id": id, "level": level})
			continue
		var potency := float(potencies.get(id, 1.0))
		var was_on := fx.has(id)
		var gain := dur_gain * (hold_gain if id in CONTROL_EFFECTS or id == &"slow" else 1.0)
		var word := _apply_one(id, contact, fx, potency, level, shade, lasting, dwell_dt, gain)
		if word != "" and (not lasting or not was_on):
			words.append(word)
			big = big or id == &"swap" or id == &"seal"
	if not words.is_empty():
		var at := NenTarget.center(target) + Vector3.UP * (1.2 if NenTarget.is_person(target) else NenTarget.height_of(target) * 0.5 + 0.35)
		NenEffectCaption.spawn(target, at, " · ".join(words), shade, big)
	NenFx.end_contact()
	if not mending.is_empty():
		_mend_caster(contact, potencies, mending)


## The mending part of a contact (`mending`: its heal / shield entries), on
## the caster instead of the body it reached, as strong as the contact was.
static func _mend_caster(contact: HatsuContact, potencies: Dictionary, mending: Array[Dictionary]) -> void:
	var own := HatsuContact.new()
	own.target = contact.caster
	own.caster = contact.caster
	own.point = NenTarget.center(contact.caster)
	own.normal = Vector3.UP
	own.direction = contact.direction
	own.strength = contact.strength
	own.dwell = contact.dwell
	own.first = contact.first
	own.potency = contact.potency
	own.move = contact.move.duplicate()
	own.move["effects"] = mending
	apply(own, potencies)


## Tunables of an effect: Array of {id, label, description, cost, default}.
static func effect_params(id: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in PARAMS.get(id, []):
		out.append(p.duplicate())
	return out


## A tunable of an effect in `move` (0..1), its default if the move leaves it unset.
static func param(move: Dictionary, id: StringName, param_id: StringName) -> float:
	var params: Variant = move.get("params", {})
	if params is Dictionary:
		var part: Variant = params.get(id, params.get(String(id)))
		if part is Dictionary:
			var v: Variant = part.get(param_id, part.get(String(param_id)))
			if v != null:
				return clampf(float(v), 0.0, 1.0)
	for p: Dictionary in PARAMS.get(id, []):
		if p.id == param_id:
			return float(p.default)
	return 0.5


## Strength of one effect: potency × level × how fully the contact arrived.
static func strength_of(potency: float, level: int, contact_strength: float) -> float:
	return maxf(potency, 0.0) * HatsuParts.level_strength(level) * clampf(contact_strength, 0.0, 1.5)


## Duration multiplier: grows gently with potency and level (half the level's strength step).
static func duration_scale(potency: float, level: int) -> float:
	return (0.55 + 0.45 * clampf(potency, 0.0, 1.5)) * (1.0 + 0.5 * (HatsuParts.level_strength(level) - 1.0))


## Holds (bind, stun, seal, compel) last steeply with potency instead
## (CONTROL_POTENCY_SLOPE; 1 at potency 1, so as set for the user's own
## type). Round-3 balance: with the gentle curve a Node Seal from three steps
## around the hexagon (potency 0.4) still lasted 82 % as long, and a
## seal's worth is all in how long it lasts, so far-from-type holds lost
## almost nothing while costing 2.4×. Now that seal lasts 58 % as long,
## and a vow's or a master's gain reaches holds as it reaches damage.
const CONTROL_POTENCY_SLOPE := 0.7
const CONTROL_EFFECTS: Array[StringName] = [&"bind", &"stun", &"seal", &"compel"]


static func control_duration_scale(potency: float, level: int) -> float:
	return (1.0 - CONTROL_POTENCY_SLOPE + CONTROL_POTENCY_SLOPE * clampf(potency, 0.0, 1.5)) \
		* (1.0 + 0.5 * (HatsuParts.level_strength(level) - 1.0))


## A Strike of the ability on the contact's target, for its receive path.
static func make_strike(contact: HatsuContact, base_damage: float, density: float, impulse: float) -> Strike:
	var strike := Strike.new()
	strike.attacker = contact.caster
	strike.base_damage = base_damage
	strike.attacker_density = density
	strike.strength = 1.0
	strike.impulse = impulse
	strike.direction = contact.direction
	strike.point = contact.point
	strike.collider = contact.collider
	strike.shape = contact.shape
	var label := str(contact.move.get("name", ""))
	strike.caption = label.to_upper() if label != "" else "HATSU"
	return strike


## Seconds and strengths from the tunables (shared with tests and HUDs).
static func duration_of(id: StringName, move: Dictionary, potency := 1.0, level := HatsuParts.DEFAULT_LEVEL) -> float:
	var d := param(move, id, &"duration")
	var base := 0.0
	match id:
		&"shield": base = lerpf(3.0, 10.0, d)
		&"compel": base = lerpf(1.0, 4.0, d)
		&"mark": base = lerpf(15.0, 90.0, d)
		&"bind": base = lerpf(1.0, 4.0, d)
		# Round 3: 2..7 s -> 1.5..5.5 s. A sealed body takes about three times
		# the damage, so in the duel sim a seal was worth more than any
		# other control (+1.15 lift, the opponent sealed 70 % of a fight).
		# Balance pass: 1.5..5.5 -> 1..4 s. Still the strongest pick
		# (+0.44..+1.0 lift), a third of Conjuration's fights sealed, and
		# the type's random designs first of the six.
		&"seal": base = lerpf(1.0, 4.0, d)
		&"slow": base = lerpf(2.0, 6.0, d)
		&"stun": base = lerpf(0.4, 1.6, d)
		&"drain": base = lerpf(2.0, 6.0, d)
		&"reveal": base = lerpf(3.0, 12.0, d)
		# 0..0.6 -> 0..1 s: torn from where it stood and set down facing
		# empty air, a body takes a moment to find its feet (the Exchange is
		# Specialization's answer to a blow; at 0.2 s it was barely felt).
		&"swap": base = lerpf(0.0, 1.0, param(move, id, &"daze"))
		&"pact": base = lerpf(5.0, 15.0, d)
	if id in CONTROL_EFFECTS:
		return base * control_duration_scale(potency, level)
	return base * duration_scale(potency, level)


static func _apply_one(id: StringName, contact: HatsuContact, fx: NenEffects, potency: float, level: int,
		shade: Color, lasting: bool, dwell_dt: float, dur_gain := 1.0) -> String:
	var move := contact.move
	var target := contact.target
	var caster := contact.caster
	var s := strength_of(potency, level, contact.strength)
	var duration := duration_of(id, move, potency, level) * dur_gain
	if fx.resists(id):
		# Just burst free of this kind of hold (NenEffects diminishing returns).
		return "RESISTED" if not lasting else ""
	match id:
		&"impact":
			_impact(contact, s, lasting, dwell_dt, fx)
			return ""
		&"heal":
			return _heal(contact, s, lasting, dwell_dt, fx, shade)
		&"shield":
			var hard := clampf((0.4 + 0.6 * param(move, id, &"hardness")) * s, 0.1, 1.5)
			if not fx.has(id):
				NenFx.hatsu(&"effect", [id, &"on", target, s])
			fx.apply(id, hard, duration, caster, shade)
			return WORDS[id]
		&"knockback":
			_knockback(contact, s, lasting, dwell_dt, shade)
			return WORDS[id]
		&"pull":
			if not NenTarget.alive(caster):
				return ""
			_pull(contact, s, lasting, dwell_dt, shade)
			return WORDS[id]
		&"compel":
			var grip := clampf(lerpf(0.4, 1.0, param(move, id, &"grip")) * s, 0.1, 1.0)
			if not fx.has(id):
				NenFx.hatsu(&"effect", [id, &"on", target, s])
			if HatsuParts.carrier_of(move) == &"puppet":
				fx.compel_hosted = true # Its finger threads are the strings.
			fx.apply(id, grip, duration, caster, shade)
			# The order is "come": the body walks to its caster (or stands where
			# it is once close), until a puppet steers it. It used to be driven
			# on along the way the ability came, away from the caster, so a
			# Command walked its catch out of reach of everything else the user
			# had (effect:compel the worst Manipulation pick in the duel sim).
			# For as long as the entry kept after diminishing returns: steering
			# re-applies the compel outside them, so handing it the written
			# duration let a repeated Command hold a body its full length every
			# time (a bulwark of Command held the duel sim's opponents ~70 % of
			# a fight in 3 s locks with half-second gaps).
			var kept := fx.time_left(id)
			if kept > 0.0 and fx.compel_strength() < grip:
				fx.set_compel(_toward(caster, target), grip, caster, kept)
			return WORDS[id]
		&"mark":
			if not fx.is_marked_by(caster):
				NenFx.hatsu(&"effect", [id, &"on", target, s])
			fx.apply(id, clampf(s, 0.1, 1.5), duration, caster, shade)
			return WORDS[id]
		&"bind":
			var grip := clampf((0.5 + 0.5 * param(move, id, &"grip")) * s, 0.15, 1.2)
			if not fx.has(id):
				NenFx.hatsu(&"effect", [id, &"on", target, s])
			fx.apply(id, grip, duration, caster, shade)
			return WORDS[id]
		&"seal":
			if NenTarget.aura_state(target) == null:
				return ""
			if not fx.has(id):
				NenFx.hatsu(&"effect", [id, &"on", target, s])
			fx.apply(id, clampf(s, 0.2, 1.5), duration, caster, shade)
			return WORDS[id]
		&"slow":
			var drag := clampf(lerpf(0.3, 0.8, param(move, id, &"drag")) * s, 0.1, 0.95)
			if not fx.has(id):
				NenFx.hatsu(&"effect", [id, &"on", target, s])
			fx.apply(id, drag / (1.0 - NenEffects.SLOW_FLOOR), duration, caster, shade)
			return WORDS[id]
		&"stun":
			if not NenTarget.is_person(target):
				return ""
			if not fx.has(id):
				NenFx.hatsu(&"effect", [id, &"on", target, s])
			fx.apply(id, clampf(s, 0.2, 1.5), duration, caster, shade)
			return WORDS[id]
		&"drain":
			if NenTarget.aura_state(target) == null:
				return ""
			var rate := clampf(lerpf(0.4, 1.5, param(move, id, &"rate")) * s, 0.1, 2.0)
			if not fx.has(id):
				NenFx.hatsu(&"effect", [id, &"on", target, s])
			fx.apply(id, rate, duration, caster, shade)
			return WORDS[id]
		&"swap":
			if lasting or not NenTarget.alive(caster) or caster == target:
				return ""
			swap(caster, target, shade)
			if duration > 0.05 and NenTarget.is_person(target):
				fx.apply(&"stun", 0.5, duration, caster, shade)
			return WORDS[id]
		&"pact":
			if not NenTarget.is_person(target) or not NenTarget.alive(caster):
				return ""
			if not fx.has(id):
				NenFx.hatsu(&"effect", [id, &"on", target, s])
			fx.apply(id, clampf(s, 0.2, 1.5), duration, caster, shade)
			fx.set_pact_toll(param(move, id, &"toll"))
			NenEffects.of(caster) # The protected one hears the breach (NenEffects.notify_struck).
			return WORDS[id]
		&"reveal":
			if lasting and not fx.touch_due(contact, &"reveal", 1.0):
				return ""
			var radius := lerpf(4.0, 16.0, param(move, id, &"radius")) * sqrt(clampf(s, 0.2, 2.0))
			NenRevealField.spawn(target, contact.point, radius, duration, clampf(s, 0.4, 1.0))
			NenEffectBurst.spawn(target, &"reveal", contact.point, shade, radius)
			NenFx.hatsu(&"effect", [id, &"on", contact.point, s])
			return WORDS[id] if not lasting else ""
	return ""


## Flat direction from `target` to `caster`; zero when they already stand
## within COMPEL_ARRIVE metres (a Command then holds the body where it is).
const COMPEL_ARRIVE := 1.6


static func _toward(caster: Node3D, target: Node3D) -> Vector3:
	if not NenTarget.alive(caster) or caster == target:
		return Vector3.ZERO
	var to := caster.global_position - target.global_position
	to.y = 0.0
	return to.normalized() if to.length() > COMPEL_ARRIVE else Vector3.ZERO


static func _impact(contact: HatsuContact, s: float, lasting: bool, dwell_dt: float, fx: NenEffects) -> void:
	var move := contact.move
	var property := StringName(str(move.get("property", &"plain")))
	var mult := s * HatsuProperty.impact_scale(property) * (0.4 + 1.2 * param(move, &"impact", &"power"))
	var density := 1.0 + IMPACT_DENSITY * mult
	var base := IMPACT_BASE
	var impulse := IMPACT_IMPULSE * mult
	if lasting:
		base = fx.accumulate(contact, &"impact", IMPACT_BASE * DWELL_SHARE * dwell_dt, 0.45)
		if base <= 0.0:
			return
		impulse *= 0.15
	var strike := make_strike(contact, base, density, impulse)
	var result := NenTarget.receive(contact.target, strike)
	var power := clampf((result.damage if result else base * density) / 60.0, 0.0, 1.0)
	var root := NenFx.scene_root(contact.target)
	# Hosted threads and sentinels flash their own hits; In hides it.
	var hosted := HatsuParts.carrier_of(move) in [&"puppet_line", &"sentinel"]
	if root and not hosted and NenFx.see >= NenFx.SEE_MIN:
		HitEffect.spawn(root, strike.point, contact.normal, clampf(0.45 + power * 0.9, 0.4, 1.4) * (0.6 if lasting else 1.0), power > 0.5 and not lasting)
	NenFx.strike_sound(strike, result, power * (0.6 if lasting else 1.0))
	if NenTarget.kind(contact.caster) == NenTarget.Kind.PLAYER and not lasting:
		NenTarget.shake(contact.caster, 0.08 + 0.25 * power)


static func _heal(contact: HatsuContact, s: float, lasting: bool, dwell_dt: float, fx: NenEffects, shade: Color) -> String:
	var target := contact.target
	if NenTarget.health_of(target).x < 0.0:
		return ""
	var amount := lerpf(HEAL_RANGE.x, HEAL_RANGE.y, param(contact.move, &"heal", &"amount")) * s
	if lasting:
		amount = fx.accumulate(contact, &"heal", amount * DWELL_SHARE * dwell_dt, 1.0)
		if amount <= 0.0:
			return ""
	var restored := NenTarget.heal(target, amount)
	NenEffectBurst.spawn(target, &"heal", NenTarget.feet(target), shade, NenTarget.height_of(target) / NenTarget.BODY_HEIGHT)
	NenFx.hatsu(&"effect", [&"heal", &"tick" if lasting else &"on", target, s])
	if lasting:
		# Ticks of a lasting heal show as their own small numbers.
		NenEffectCaption.spawn(target, NenTarget.center(target) + Vector3.UP * 0.7, "+%d" % roundi(restored), shade)
		return ""
	return "+%d" % roundi(restored) if restored >= 0.5 else "HEALED"


static func _knockback(contact: HatsuContact, s: float, lasting: bool, dwell_dt: float, shade: Color) -> void:
	var target := contact.target
	var force := lerpf(KNOCKBACK_RANGE.x, KNOCKBACK_RANGE.y, param(contact.move, &"knockback", &"force")) * s
	var dir := Vector3(contact.direction.x, 0.0, contact.direction.z)
	dir = dir.normalized() if dir.length_squared() > 1e-4 else Vector3(-contact.normal.x, 0.0, -contact.normal.z).normalized()
	if dir.length_squared() < 1e-4:
		dir = Vector3.FORWARD
	var impulse := (dir + Vector3.UP * 0.22).normalized() * force
	if lasting:
		NenTarget.push(target, dir * force * 1.2 * dwell_dt, contact.point)
		return
	NenTarget.push(target, impulse, contact.point)
	if NenTarget.is_person(target) and target != contact.caster:
		var bruise := make_strike(contact, lerpf(KNOCKBACK_DAMAGE.x, KNOCKBACK_DAMAGE.y, param(contact.move, &"knockback", &"force")) * clampf(s, 0.0, 1.5),
			1.0 + KNOCKBACK_DENSITY * clampf(s, 0.0, 1.5), 0.0)
		NenTarget.receive(target, bruise)
	NenEffectBurst.spawn(target, &"knockback", contact.point, shade, 0.7 + 0.5 * clampf(s, 0.0, 1.5), dir)
	NenFx.hatsu(&"effect", [&"knockback", &"on", contact.point, s])
	if NenTarget.kind(target) == NenTarget.Kind.PLAYER:
		NenTarget.shake(target, 0.25)


static func _pull(contact: HatsuContact, s: float, lasting: bool, dwell_dt: float, shade: Color) -> void:
	var target := contact.target
	var caster := contact.caster
	var to := caster.global_position - target.global_position
	to.y = 0.0
	var distance := to.length()
	if distance < 0.05:
		return
	var dir := to / distance
	var mass := NenTarget.mass_of(target)
	var kind := NenTarget.kind(target)
	if lasting:
		if distance > PULL_STOP:
			NenTarget.push(target, dir * mass * 6.0 * clampf(s, 0.0, 1.5) * dwell_dt, NenTarget.center(target))
		return
	var travel := minf(lerpf(PULL_RANGE.x, PULL_RANGE.y, param(contact.move, &"pull", &"reach")) * s, maxf(distance - PULL_STOP, 0.0))
	# The speed that carries the body `travel` metres against how it stops.
	var stopping := 9.0
	match kind:
		NenTarget.Kind.PLAYER: stopping = 40.0
		NenTarget.Kind.RIGID: stopping = 5.0
	var speed := sqrt(2.0 * stopping * travel)
	var impulse := dir * speed * mass
	if kind == NenTarget.Kind.DUMMY:
		impulse = dir * 70.0 * clampf(s, 0.2, 1.5) # Bolted down: it only leans in.
	elif kind == NenTarget.Kind.RIGID:
		impulse += Vector3.UP * mass * 1.5
	NenTarget.push(target, impulse, NenTarget.center(target))
	NenEffectBurst.spawn(target, &"pull", contact.point, shade, 1.0, -dir, {"a": target, "b": caster})
	NenFx.hatsu(&"effect", [&"pull", &"on", target, s])


## Caster and target trade places: a column of light at each spot, a thread
## between them; the player's camera turns with them behind a brief flash.
static func swap(caster: Node3D, target: Node3D, shade := NenFx.AURA_WHITE) -> void:
	var a := NenTarget.feet(caster)
	var b := NenTarget.feet(target)
	var a_to_b := b - a
	a_to_b.y = 0.0
	if a_to_b.length_squared() < 0.01:
		return
	var yaw_caster := atan2(-a_to_b.x, -a_to_b.z) # Now at b, facing back toward a.
	var yaw_target := atan2(a_to_b.x, a_to_b.z)
	NenTarget.place(caster, b, yaw_caster)
	NenTarget.place(target, a, yaw_target if NenTarget.kind(target) in [NenTarget.Kind.PLAYER, NenTarget.Kind.PARTNER] else NAN)
	NenEffectBurst.spawn(caster, &"swap", a, shade, 1.0, Vector3.FORWARD, {"point_b": b})
	NenFx.hatsu(&"effect", [&"swap", &"on", a, 1.0])
	NenFx.hatsu(&"effect", [&"swap", &"on", b, 0.8, 1.12])
	for body: Node3D in [caster, target]:
		if NenTarget.kind(body) == NenTarget.Kind.PLAYER:
			var rig: Node = body.get(&"camera_rig")
			if rig:
				# Look back the way it was looking: the other is now behind.
				rig.call(&"set_view", float(rig.get(&"yaw")) + PI, float(rig.get(&"pitch")))
				rig.call(&"snap_to_target")
				rig.call(&"kick_fov", 7.0)
				rig.call(&"add_trauma", 0.12)
			NenEffectBurst.screen_flash(body, 0.4)
