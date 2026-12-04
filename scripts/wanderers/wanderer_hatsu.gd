class_name WandererHatsu
extends OpponentHatsu
## A wanderer's composed Hatsu, driven through the same adapter as Tsumugi's
## Raw Silk: real carriers (tether, shot, seeker, field) made for the
## wanderer, contacts through HatsuEffects, potencies from their own type's
## affinity × their skill. Each move has a role the brain understands
## (OpponentHatsu.LINE from range, COCOON a field set off by being struck,
## CLOSE a field opened round the body up close).
##
## A tether is thrown and held like Spindle Line (reeled, then let go); any
## other move is set off at once when the spoken name ends (a shot snaps out
## of the palms as full as the name made it, a field blooms).

var custom_design: HatsuDesign
var roles: Array[StringName] = []
var nen_type_id := 0
var ability := ""
var ability_kanji_text := "技"
var chant := 1.0
var skill := 0.9


func configure(identity: WandererIdentity) -> void:
	custom_design = identity.design
	roles = identity.roles.duplicate()
	nen_type_id = identity.nen_type
	ability = identity.design.ability_name if identity.design else ""
	ability_kanji_text = identity.ability_kanji
	chant = identity.chant
	skill = identity.skill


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
	for i in _ids.size():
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


func _potencies(i: int) -> Dictionary:
	var out := HatsuParts.move_potencies(design, design.moves[i], nen_type_id)
	for key: Variant in out:
		out[key] = float(out[key]) * skill
	return out


## Move `id` is a field thrown down where they aim.
func is_thrown(id: StringName) -> bool:
	var i := index_of(id)
	return i >= 0 and WandererIdentity.thrown(design.moves[i])


func _uses_hold(i: int) -> bool:
	return HatsuParts.carrier_of(design.moves[i]) == &"tether"


func use(id: StringName) -> bool:
	var i := index_of(id)
	if i < 0 or _uses_hold(i) or HatsuParts.trigger_of(design.moves[i]) == &"on_hit":
		return super(id)
	if not ready_to(id):
		return false
	var c := _carrier(i)
	if c == null:
		return false
	uses[id] = int(uses.get(id, 0)) + 1
	c.potency = _potencies(i).get(&"carrier", 1.0)
	# Set off at once: the spoken name was the gathering.
	c.begin(1.0)
	c.release()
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

