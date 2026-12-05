class_name WandererHatsu
extends OpponentHatsu
## A wanderer's composed Hatsu, driven through the same adapter as Tsumugi's
## Raw Silk: real carriers (tether, shot, seeker, field) made for the
## wanderer, contacts through HatsuEffects, potencies from their own type's
## affinity and their mastery of that move. Each move has a role the brain understands
## (OpponentHatsu.LINE from range, COCOON a field set off by being struck,
## CLOSE a field opened round the body up close).
##
## A tether is thrown and held like Spindle Line (reeled, then let go); any
## other move is set off at once when the spoken name ends (a shot snaps out
## of the palms as full as the name made it, a field blooms).
##
## Mastery works per move through the player's own hooks (as ComposedHatsu):
## HatsuParts.move_potencies(.., mastery) for strength and duration, a
## refined copy of the move for its carrier past "skilled", the AP a call
## spends at once scaled by mastery_factor(m, &"cost") (_meter_since), and the
## upkeep the same. So their signature move hits clean and cheap, and the
## move they added last season costs them dearly and lands soft.

var custom_design: HatsuDesign
var roles: Array[StringName] = []
var nen_type_id := 0
var ability := ""
var ability_kanji_text := "技"
var chant := 1.0
## One flat strength for a Hatsu made without an identity (OboroHatsu sets
## it in _init and has no per-move mastery). Ignored once `mastery` is set.
var skill := 1.0
## Mastery of each move (by index), copied from the identity's NenProgress.
var mastery: Array[float] = []
## Index of the move their Hatsu was built round (WandererIdentity.signature):
## the one a cunning wanderer saves for when you have committed.
var signature := 0


func configure(identity: WandererIdentity) -> void:
	custom_design = identity.design
	roles = identity.roles.duplicate()
	nen_type_id = identity.nen_type
	ability = identity.design.ability_name if identity.design else ""
	ability_kanji_text = identity.ability_kanji
	chant = identity.chant
	signature = identity.signature
	mastery.clear()
	if identity.design:
		for i in identity.design.moves.size():
			mastery.append(identity.mastery_of(i))


func setup(partner_: Node3D, aura_: AuraState, tier: int) -> void:
	partner = partner_
	aura = aura_
	level = tier
	nen.aura = aura
	nen.hatsu = self
	nen.nen_type = nen_type_id
	cancel()
	for c: Variant in _carriers:
		if is_instance_valid(c):
			(c as Node).queue_free()
	_carriers.clear()
	_ids.clear()
	design = custom_design
	if design:
		for i in mini(roles.size(), design.moves.size()):
			_ids.append(roles[i])
	draw_thread = not _ids.is_empty() and design and HatsuParts.carrier_of(design.moves[0]) == &"tether"
	_armed.clear()
	_held.clear()
	_hold_left.clear()
	_flight.clear()
	_cooldown.clear()
	_was_active.clear()
	uses.clear()
	contacts = 0
	trap_ids.clear()
	for i in _ids.size():
		trap_ids.append(0)
		_carriers.append(null)
		_armed.append(false)
		_held.append(false)
		_hold_left.append(0.0)
		_flight.append(0.0)
		_cooldown.append(0.0)
		_was_active.append(false)


func ability_name() -> String:
	return ability


func ability_kanji() -> String:
	return ability_kanji_text


func move_name(id: StringName) -> String:
	var i := index_of(id)
	return HatsuParts.move_name(design.moves[i]) if i >= 0 and design else ""


func chant_time() -> float:
	return chant


## Their signature move (the one drilled longest).
func strongest() -> StringName:
	return _ids[signature] if signature >= 0 and signature < _ids.size() else super()


## How well they know move `i` (MASTERY_BASE, "as written", if unknown).
func mastery_of(i: int) -> float:
	return mastery[i] if i >= 0 and i < mastery.size() else HatsuParts.MASTERY_BASE


## Their type's affinity and their mastery of the move, as the player's.
func _potencies(i: int) -> Dictionary:
	var out := HatsuParts.move_potencies(design, design.moves[i], nen_type_id, mastery_of(i))
	if mastery.is_empty() and not is_equal_approx(skill, 1.0):
		for key: Variant in out:
			out[key] = float(out[key]) * skill
	return out


## As OpponentHatsu's, but the carrier runs the refined move (past "skilled"
## a signature reels faster, flies faster, spreads wider).
func _carrier(i: int) -> HatsuCarrier:
	if i < 0 or i >= _carriers.size():
		return null
	if is_instance_valid(_carriers[i]):
		return _carriers[i]
	var move: Dictionary = design.moves[i]
	var script := load(HatsuParts.carrier_script_path(HatsuParts.carrier_of(move))) as Script
	if script == null:
		return null
	var c := script.new() as HatsuCarrier
	c.player = partner
	c.nen = nen
	c.move = HatsuParts.refined_move(move, mastery_of(i))
	c.property = HatsuParts.property_of(move)
	c.potency = _potencies(i).get(&"carrier", 1.0)
	c.name = "Move%d_%s" % [i + 1, _ids[i]]
	add_child(c)
	if cloak > 0.0:
		c.set_cloak(cloak)
	c.contact.connect(_on_contact.bind(i))
	c.finished.connect(_on_finished.bind(c, i))
	_carriers[i] = c
	return c


## Scales the aura spent since the reserve stood at `before` by the mastery
## cost factor of `weight` (index -> share), as ComposedHatsu._metered does
## around one carrier call: a clumsy move pays more, a mastered one less.
## (Taken as a before-reserve rather than a callable so super calls can be
## metered too.)
func _meter_since(before: float, weight: Dictionary) -> void:
	if aura == null or weight.is_empty():
		return
	var spent := before - aura.reserve
	if spent <= 0.001:
		return
	var scale := 0.0
	var total := 0.0
	for i: int in weight:
		scale += HatsuParts.mastery_factor(mastery_of(i), &"cost") * float(weight[i])
		total += float(weight[i])
	scale /= maxf(total, 0.001)
	aura.reserve = clampf(aura.reserve - spent * (scale - 1.0), 0.0, aura.stats.reserve_max)


func _reserve() -> float:
	return aura.reserve if aura else 0.0


## Every move currently doing something (held, out or armed), equally weighted.
func _busy_moves() -> Dictionary:
	var out := {}
	for i in _ids.size():
		var c := carrier_of_index(i)
		if _held[i] or _armed[i] or (c != null and c.is_active()):
			out[i] = 1.0
	return out


func tick(delta: float) -> void:
	var before := _reserve()
	var busy := _busy_moves()
	super(delta)
	_meter_since(before, busy)


func on_struck(attacker: Node3D) -> bool:
	var armed := {}
	for i in _ids.size():
		if _armed[i]:
			armed[i] = 1.0
	var before := _reserve()
	var fired := super(attacker)
	_meter_since(before, armed)
	return fired


## Upkeep of what is out, each at its own mastery's cost.
func drain_per_second() -> float:
	var total := 0.0
	for i in _ids.size():
		var each := 0.0
		var c := carrier_of_index(i)
		if c:
			each += c.drain_per_second()
		if _armed[i]:
			each += ARMED_DRAIN
		total += each * HatsuParts.mastery_factor(mastery_of(i), &"cost")
	return total


## Move `id` is a field thrown down where they aim.
func is_thrown(id: StringName) -> bool:
	var i := index_of(id)
	return i >= 0 and WandererIdentity.thrown(design.moves[i])


func _uses_hold(i: int) -> bool:
	return HatsuParts.carrier_of(design.moves[i]) == &"tether"


func use(id: StringName) -> bool:
	var i := index_of(id)
	if i < 0 or _uses_hold(i) or HatsuParts.trigger_of(design.moves[i]) == &"on_hit":
		var before := _reserve()
		var went := super(id)
		_meter_since(before, {i: 1.0} if i >= 0 else {})
		return went
	if not ready_to(id):
		return false
	var c := _carrier(i)
	if c == null:
		return false
	uses[id] = int(uses.get(id, 0)) + 1
	new_trap(i)
	c.potency = _potencies(i).get(&"carrier", 1.0)
	# Set off at once: the spoken name was the gathering.
	var spent_from := _reserve()
	c.begin(1.0)
	c.release()
	_meter_since(spent_from, {i: 1.0})
	_cooldown[i] = maxf(_cooldown[i], 0.5)
	move_fired.emit(i)
	return true


## Only a held tether keeps the body busy; a shot in flight or a field
## standing doesn't.
func is_out(id: StringName) -> bool:
	var i := index_of(id)
	if i < 0:
		return false
	if _uses_hold(i):
		return super(id)
	return _held[i]

