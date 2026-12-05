extends SceneTree
## Unit tests for what composed abilities do to things: NenEffects (timing,
## stacking, speed / action / defence / marks, compel steering, seal and
## drain on an aura), HatsuProperty's numbers, the effect tunables declared
## for every effect, and HatsuEffects.apply() on a stand-in target (blows
## through its receive path, dwell ticks, heal, nothing on oneself). Run:
##   godot --headless --path . --script res://tests/test_hatsu_effects.gd
## Exits with code 1 if any check fails.

const DT := 1.0 / 60.0

var _failures := 0
var _checks := 0


## A stand-in body: health, an aura, and a receive path that records blows.
class Fake:
	extends Node3D
	var health := 100.0
	var max_health := 100.0
	var aura := AuraState.new(NenStats.new())
	var strikes: Array[Strike] = []

	func _init() -> void:
		aura.reserve = aura.stats.reserve_max

	func get_aura_state() -> AuraState:
		return aura

	func take_strike(strike: Strike) -> DamageModel.Result:
		strikes.append(strike)
		var result := DamageModel.resolve(strike.base_damage, strike.attacker_density, 1.0, strike.strength)
		health = maxf(0.0, health - result.damage)
		return result


func _initialize() -> void:
	await process_frame
	_test_timing()
	_test_stacking()
	_test_speed_and_action()
	_test_marks()
	_test_shield()
	_test_compel()
	_test_seal()
	_test_drain()
	_test_property_math()
	_test_params_declared()
	_test_apply_impact_and_lasting()
	_test_apply_dwell_ticks()
	_test_apply_heal_and_self()
	_test_strength_rules()
	_test_in_and_hosts()
	await _test_reveal_release()
	_sweep()
	await create_timer(1.2).timeout # Let the last hit sounds finish in the Sfx pool.
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


## Effects act on bodies in the world: the stand-ins join the tree.
func _add(node: Node3D) -> Node3D:
	root.add_child(node)
	return node


func _step(fx: NenEffects, seconds: float) -> void:
	var t := 0.0
	while t < seconds - 1e-6:
		fx.step(DT)
		t += DT


func _contact(target: Node3D, caster: Node3D, effects: Array, extra := {}) -> HatsuContact:
	var c := HatsuContact.new()
	c.target = target
	c.caster = caster
	c.point = target.global_position + Vector3.UP
	c.direction = Vector3.FORWARD
	var list: Array = []
	for e: Variant in effects:
		list.append(e if e is Dictionary else {"id": e, "level": HatsuParts.DEFAULT_LEVEL})
	c.move = {"name": "Test", "carrier": extra.get("carrier", &"shot"), "property": extra.get("property", &"plain"), "effects": list,
		"trigger": &"press", "params": extra.get("params", {})}
	return c


func _test_timing() -> void:
	var body := Node3D.new()
	var fx := NenEffects.of(body)
	_check(NenEffects.of(body) == fx and NenEffects.find(body) == fx, "of() makes one NenEffects and reuses it")
	var ended := []
	fx.ended.connect(func(e: StringName) -> void: ended.append(e))
	fx.apply(&"bind", 0.8, 1.0, null)
	_check(fx.has(&"bind"), "a bind is on once applied")
	_step(fx, 0.5)
	_check(fx.has(&"bind") and absf(fx.time_left(&"bind") - 0.5) < 0.05, "half a second in, half a second left (%.2f)" % fx.time_left(&"bind"))
	_step(fx, 0.6)
	_check(not fx.has(&"bind") and ended == [&"bind"], "it ends on time and says so")
	fx.apply(&"impact", 1.0, 5.0, null)
	_check(not fx.has(&"impact"), "one-off effects never become lasting")
	body.free()


func _test_stacking() -> void:
	var body := Node3D.new()
	var fx := NenEffects.of(body)
	fx.apply(&"slow", 0.3, 2.0, null)
	fx.apply(&"slow", 0.6, 1.0, null)
	_check(is_equal_approx(fx.strength_of(&"slow"), 0.6) and is_equal_approx(fx.time_left(&"slow"), 2.0), "stronger wins the strength, longer keeps the time")
	fx.apply(&"slow", 0.2, 5.0, null)
	_check(is_equal_approx(fx.strength_of(&"slow"), 0.6) and is_equal_approx(fx.time_left(&"slow"), 5.0), "a weaker, longer one only extends it")
	body.free()


func _test_speed_and_action() -> void:
	var body := Node3D.new()
	var fx := NenEffects.of(body)
	_check(is_equal_approx(fx.speed_scale(), 1.0) and fx.can_act(), "nothing on: free")
	var bare := Node3D.new()
	_check(is_equal_approx(NenEffects.speed_of(bare), 1.0) and NenEffects.can_act_of(bare), "a body without effects is free")
	bare.free()
	fx.apply(&"slow", 1.0, 3.0, null)
	_check(is_equal_approx(fx.speed_scale(), NenEffects.SLOW_FLOOR), "a full slow leaves %.2f of the speed" % NenEffects.SLOW_FLOOR)
	_check(fx.can_act(), "slowed can still strike")
	fx.clear(&"slow")
	fx.apply(&"bind", 0.3, 3.0, null)
	_check(fx.speed_scale() > 0.0 and fx.speed_scale() < 1.0 and fx.can_act(), "a loose bind drags but lets it act (%.2f)" % fx.speed_scale())
	fx.apply(&"bind", 0.9, 3.0, null)
	_check(is_equal_approx(fx.speed_scale(), 0.0) and not fx.can_act(), "a full bind holds it still and stops its blows")
	fx.clear(&"bind")
	fx.apply(&"stun", 0.5, 0.5, null)
	_check(not fx.can_act() and fx.speed_scale() <= NenEffects.STUN_SPEED + 1e-4, "stunned: can't act, barely moves")
	_step(fx, 0.6)
	_check(fx.can_act(), "and acts again after")
	body.free()


func _test_marks() -> void:
	var body := Node3D.new()
	var a := Node3D.new()
	var b := Node3D.new()
	var fx := NenEffects.of(body)
	fx.apply(&"mark", 1.0, 2.0, a)
	_check(fx.is_marked_by(a) and not fx.is_marked_by(b), "marked by its maker only")
	fx.apply(&"mark", 0.5, 4.0, b)
	_check(fx.is_marked_by(a) and fx.is_marked_by(b) and fx.marked_by().size() == 2, "two users can mark the same body")
	_step(fx, 2.2)
	_check(not fx.is_marked_by(a) and fx.is_marked_by(b), "each mark keeps its own time")
	_step(fx, 2.0)
	_check(not fx.is_marked_by(b) and not fx.has(&"mark"), "and all of them fade")
	for n in [body, a, b]:
		n.free()


func _test_shield() -> void:
	var body := Node3D.new()
	var fx := NenEffects.of(body)
	_check(is_equal_approx(fx.defence_scale(), 1.0), "no shield, no extra defence")
	fx.apply(&"shield", 0.5, 3.0, null)
	_check(is_equal_approx(fx.defence_scale(), 1.0 + NenEffects.SHIELD_GAIN * 0.5), "a shield multiplies the defence (%.2f)" % fx.defence_scale())
	var plain := DamageModel.resolve(10.0, 3.0, 1.0)
	var shielded := DamageModel.resolve(10.0, 3.0, 1.0 * fx.defence_scale())
	_check(shielded.damage < plain.damage * 0.8, "a blow on the shield hurts less (%.1f vs %.1f)" % [shielded.damage, plain.damage])
	body.free()


func _test_compel() -> void:
	var body := Node3D.new()
	var fx := NenEffects.of(body)
	fx.set_compel(Vector3(3, 2, 0), 0.5)
	_check(fx.compel_velocity().is_equal_approx(Vector3.RIGHT * NenEffects.COMPEL_SPEED * 0.5), "steered along the ground at half speed (%s)" % fx.compel_velocity())
	_check(fx.can_act() and fx.speed_scale() < 1.0, "a light compel weakens its own legs, it can still act")
	fx.set_compel(Vector3.BACK, 1.0)
	_check(not fx.can_act() and fx.speed_scale() < 0.15, "a full compel takes the body over")
	_step(fx, 0.4)
	_check(fx.compel_strength() == 0.0 and fx.compel_velocity() == Vector3.ZERO and not fx.has(&"compel"), "steering lapses when the puppet stops calling")
	fx.apply(&"compel", 0.7, 2.0, null)
	fx.set_compel(Vector3.LEFT, 0.7, null, 0.1)
	_step(fx, 1.0)
	_check(fx.compel_strength() > 0.6 and fx.compel_direction().is_equal_approx(Vector3.LEFT), "a compel effect keeps the last steering for its duration")
	_step(fx, 1.2)
	_check(fx.compel_strength() == 0.0, "and lets go at its end")
	fx.set_compel(Vector3.ZERO, 1.0)
	_check(fx.compel_velocity() == Vector3.ZERO and fx.speed_scale() < 0.15, "steering with no direction holds it in place")
	fx.release_compel()
	_check(fx.compel_strength() == 0.0 and fx.can_act(), "release_compel lets go at once")
	body.free()


func _test_seal() -> void:
	var body := Fake.new()
	var fx := NenEffects.of(body)
	_check(body.aura.mode == AuraState.Mode.TEN, "the stand-in starts in Ten")
	fx.apply(&"seal", 1.0, 1.0, null)
	_check(body.aura.mode == AuraState.Mode.ZETSU, "sealed: nodes forced shut at once")
	body.aura.set_mode(AuraState.Mode.REN)
	fx.step(DT)
	_check(body.aura.mode == AuraState.Mode.ZETSU, "it can't open them while sealed")
	_step(fx, 1.1)
	_check(body.aura.mode == AuraState.Mode.TEN and not fx.has(&"seal"), "the seal ends and Ten comes back")
	body.free()


func _test_drain() -> void:
	var body := Fake.new()
	var caster := Fake.new()
	caster.aura.reserve = 20.0
	var fx := NenEffects.of(body)
	var before := body.aura.reserve
	fx.apply(&"drain", 1.0, 1.0, caster)
	_step(fx, 1.0)
	var taken := before - body.aura.reserve
	_check(absf(taken - NenEffects.DRAIN_RATE) < 0.5, "a full drain takes %.0f AP a second (%.1f)" % [NenEffects.DRAIN_RATE, taken])
	_check(absf(caster.aura.reserve - (20.0 + taken * NenEffects.DRAIN_YIELD)) < 0.5, "most of it arrives in the caster (%.1f)" % caster.aura.reserve)
	_check(absf(fx.drained_total - taken) < 0.01, "drained_total counts it")
	body.aura.reserve = 2.0
	fx.apply(&"drain", 1.0, 1.0, caster)
	_step(fx, 0.5)
	_check(body.aura.reserve == 0.0 and body.aura.is_exhausted, "drained dry, its nodes slam shut")
	body.free()
	caster.free()


func _test_property_math() -> void:
	var P := HatsuProperty
	_check(P.speed_scale(&"heavy") < 1.0 and P.speed_scale(&"elastic") > 1.0 and P.speed_scale(&"electric") > 1.0, "heavy travels slow, elastic and electric fast")
	_check(P.impact_scale(&"edged") > 1.0 and P.impact_scale(&"heavy") > P.impact_scale(&"edged"), "edged cuts deeper, heavy hits hardest")
	_check(is_equal_approx(P.speed_scale(&"plain"), 1.0) and is_equal_approx(P.impact_scale(&"plain"), 1.0) and P.visibility(&"plain") == 1.0, "plain changes nothing")
	_check(P.sticks(&"adhesive") and not P.sticks(&"plain") and not P.sticks(&"edged"), "only adhesive sticks")
	_check(P.visibility(&"mist") < 0.5, "mist is hard to see")
	_check(is_equal_approx(P.speed_scale(&"nonsense"), 1.0), "an unknown property acts as plain")
	# Rule changed on purpose (per-Hatsu colour, HatsuTint): a property now
	# gives the ability a real colour (elastic violet-pink, heavy amber...),
	# but always luminous smoke, never a dark stain or neon. The plain aura
	# itself stays the house white.
	var all_luminous := true
	for id: StringName in HatsuParts.PROPERTIES:
		var c := P.tint(id)
		all_luminous = all_luminous and HatsuTint.luma(c) >= HatsuTint.MIN_LUMA - 1e-4 and c.s <= HatsuTint.MAX_SAT + 1e-4
	_check(all_luminous, "every property's colour stays luminous smoke")
	_check(P.tint(&"plain").is_equal_approx(NenFx.AURA_WHITE), "plain keeps the house white")
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1, 1)
	P.dress(m, &"mist")
	_check(m.albedo_color.a < 0.5 and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED, "dress fades a mist material")
	var s := ShaderMaterial.new()
	s.shader = NenFx.shader(&"strand")
	P.dress(s, &"electric")
	var t: Variant = s.get_shader_parameter(&"tint")
	_check(t is Color and (t as Color).b > (t as Color).r, "dress tints a shader's aura colour")
	var holder := Node3D.new()
	_check(P.make_detail(null, &"electric", 0.3) == null and P.make_detail(holder, &"plain", 0.3) == null, "no detail for plain or without a parent")
	var detail := P.make_detail(holder, &"electric", 0.3)
	_check(detail is HatsuPropertyDetail and detail.get_parent() == holder, "electric gets its living detail")
	holder.free()


func _test_params_declared() -> void:
	var ok := true
	var bad := []
	for id: StringName in HatsuParts.EFFECTS:
		var params := HatsuEffects.effect_params(id)
		if params.is_empty():
			ok = false
			bad.append(id)
			continue
		for p: Dictionary in params:
			var keys_ok := p.has("id") and p.has("label") and p.has("description") and p.has("cost") and p.has("default")
			if not keys_ok or float(p.default) < 0.0 or float(p.default) > 1.0 or str(p.description) == "":
				ok = false
				bad.append(id)
	_check(ok, "every effect declares its tunables {id,label,description,cost,default} (bad: %s)" % [bad])
	_check(HatsuEffects.effect_params(&"nonsense").is_empty(), "unknown effects declare nothing")
	var move := {"params": {&"bind": {&"duration": 1.0}}}
	_check(HatsuEffects.param(move, &"bind", &"duration") == 1.0 and HatsuEffects.param(move, &"bind", &"grip") == 0.5, "a move's own setting wins, else the default")
	_check(HatsuEffects.duration_of(&"bind", move) > HatsuEffects.duration_of(&"bind", {}), "a longer setting lasts longer")
	_check(HatsuEffects.duration_of(&"bind", {}, 1.0, 2) > HatsuEffects.duration_of(&"bind", {}, 1.0, 0), "levels lengthen it")
	_check(HatsuEffects.duration_of(&"bind", {}, 1.0) > HatsuEffects.duration_of(&"bind", {}, 0.5), "a weak affinity shortens it")


func _test_apply_impact_and_lasting() -> void:
	var target := _add(Fake.new()) as Fake
	var caster := _add(Fake.new()) as Fake
	var contact := _contact(target, caster, [&"impact", &"bind", &"mark", &"seal"])
	HatsuEffects.apply(contact, {&"impact": 1.0, &"bind": 1.0, &"mark": 1.0, &"seal": 1.0})
	_check(target.strikes.size() == 1, "impact lands one blow through the receive path")
	var blow := target.strikes[0] if not target.strikes.is_empty() else Strike.new()
	_check(blow.attacker == caster and blow.caption == "TEST" and blow.attacker_density > 1.0, "the blow is the caster's, captioned with the move, denser than Ten (%.2f)" % blow.attacker_density)
	_check(target.health < 100.0, "and it hurts (%.1f left)" % target.health)
	var fx := NenEffects.find(target)
	_check(fx.has(&"bind") and fx.is_marked_by(caster) and fx.has(&"seal"), "lasting effects go into the target's NenEffects")
	_check(target.aura.mode == AuraState.Mode.ZETSU, "the seal shut its nodes")
	var weak := _add(Fake.new()) as Fake
	HatsuEffects.apply(_contact(weak, caster, [&"impact"]), {&"impact": 0.4})
	_check(weak.strikes[0].attacker_density < blow.attacker_density, "a weak affinity carries less aura into the blow")
	var edged := _add(Fake.new()) as Fake
	HatsuEffects.apply(_contact(edged, caster, [&"impact"], {"property": &"edged"}), {&"impact": 1.0})
	_check(edged.strikes[0].attacker_density > blow.attacker_density, "an edged aura cuts deeper")
	var leveled := _add(Fake.new()) as Fake
	HatsuEffects.apply(_contact(leveled, caster, [{"id": &"impact", "level": 2}]), {&"impact": 1.0})
	_check(leveled.strikes[0].attacker_density > blow.attacker_density, "a higher effect level hits harder")
	for n in [target, caster, weak, edged, leveled]:
		n.free()


func _test_apply_dwell_ticks() -> void:
	var target := _add(Fake.new()) as Fake
	var caster := _add(Fake.new()) as Fake
	var contact := _contact(target, caster, [&"impact", &"slow"])
	HatsuEffects.apply(contact, {})
	_check(target.strikes.size() == 1, "a field's first touch bites once")
	var fx := NenEffects.find(target)
	var dwell := 0.0
	for i in 120:
		dwell += DT
		fx.step(DT)
		var c := _contact(target, caster, [&"impact", &"slow"])
		c.first = false
		c.dwell = dwell
		HatsuEffects.apply(c, {})
	var ticks := target.strikes.size() - 1
	_check(ticks >= 3 and ticks <= 5, "two seconds inside: damage in a few ticks, not every frame (%d)" % ticks)
	var dealt := 0.0
	for k in range(1, target.strikes.size()):
		dealt += target.strikes[k].base_damage
	var expected := HatsuEffects.IMPACT_BASE * HatsuEffects.DWELL_SHARE * 2.0
	_check(dealt > expected * 0.7 and dealt <= expected * 1.05, "per second, not per frame (%.1f of %.1f base)" % [dealt, expected])
	_check(fx.has(&"slow") and fx.time_left(&"slow") > HatsuEffects.duration_of(&"slow", {}) * 0.9, "lasting effects stay topped up while inside")
	target.free()
	caster.free()


func _test_apply_heal_and_self() -> void:
	var body := _add(Fake.new()) as Fake
	body.health = 40.0
	HatsuEffects.apply(_contact(body, body, [&"heal", &"shield", &"impact", &"bind"]), {})
	_check(body.health > 40.0, "a body carrier heals its user (%.0f)" % body.health)
	_check(body.strikes.is_empty(), "and never strikes its own user")
	var fx := NenEffects.find(body)
	_check(fx.has(&"shield") and not fx.has(&"bind"), "a shield on oneself holds; a bind on oneself does nothing")
	body.health = 99.0
	HatsuEffects.apply(_contact(body, body, [&"heal"]), {})
	_check(body.health == body.max_health, "healing stops at full")
	var prop := _add(Node3D.new())
	HatsuEffects.apply(_contact(prop, body, [&"seal", &"drain", &"stun", &"heal"]), {})
	var pfx := NenEffects.find(prop)
	_check(pfx.active.is_empty(), "a thing without aura or body shrugs off seal, drain, stun")
	body.free()
	prop.free()


func _test_strength_rules() -> void:
	_check(is_equal_approx(HatsuEffects.strength_of(1.0, HatsuParts.DEFAULT_LEVEL, 1.0), 1.0), "potency 1, default level (Firm), full contact: strength 1")
	for level in 3:
		_check(is_equal_approx(HatsuEffects.strength_of(1.0, level, 1.0), HatsuParts.level_strength(level)), "level %d scales by HatsuParts.level_strength, once" % level)
	_check(HatsuEffects.strength_of(1.0, 2, 1.0) > HatsuEffects.strength_of(1.0, 1, 1.0), "levels add strength")
	_check(HatsuEffects.strength_of(0.6, 1, 1.0) < 1.0 and HatsuEffects.strength_of(1.0, 1, 0.3) < 0.5, "a weak affinity or a graze is weaker")
	_check(is_equal_approx(HatsuEffects.duration_scale(1.0, HatsuParts.DEFAULT_LEVEL), 1.0), "the default level keeps durations as set")
	var dwell_a := _dwell_damage(0.2)
	var dwell_b := _dwell_damage(0.25)
	_check(dwell_a > 0.0 and absf(dwell_a - dwell_b) / dwell_a < 0.2, "dwell damage is per second, not per pulse (%.1f vs %.1f)" % [dwell_a, dwell_b])
	_check(RevealCheck.new().ok(), "reveal shows near things at once, far ones as it spreads, none past its radius")


## Damage over 4 s of a beam pulsing every `pulse` seconds (after its first touch).
func _dwell_damage(pulse: float) -> float:
	var target := _add(Fake.new()) as Fake
	var caster := _add(Node3D.new())
	var fx := NenEffects.of(target)
	var c := _contact(target, caster, [&"impact"])
	HatsuEffects.apply(c, {&"impact": 1.0})
	var after_first := target.health
	var t := 0.0
	while t < 4.0:
		_step(fx, pulse)
		t += pulse
		var again := _contact(target, caster, [&"impact"])
		again.first = false
		again.dwell = t
		HatsuEffects.apply(again, {&"impact": 1.0})
	var dealt := after_first - target.health
	target.free()
	caster.free()
	return dealt


## A concealed caster: an ability hidden by In shows no caption or burst and
## its lasting visual hides until Gyo; a puppet's compel drops its own strings.
func _test_in_and_hosts() -> void:
	var caster := _add(Node3D.new())
	var concealed := HiddenNen.new()
	var holder := _add(Holder.new()) as Holder
	holder.nen = concealed
	_check(NenFx.concealment_of(holder) == Vector2(0.9, 0.1), "the caster's concealment and visibility are read through nen.hatsu")
	_check(NenFx.concealment_of(caster) == Vector2(0.0, 1.0), "no Nen: nothing hidden")
	var captions_before := _count(NenEffectCaption)
	var target := _add(Fake.new()) as Fake
	HatsuEffects.apply(_contact(target, holder, [&"bind"]), {&"bind": 1.0})
	_check(_count(NenEffectCaption) == captions_before, "no caption over a body bound by a hidden ability")
	var fx := NenEffects.find(target)
	var visual := fx._visuals.get(&"bind") as NenEffectVisual
	_check(visual != null and visual.concealment > 0.8 and visual.is_in_group(&"in_hidden"), "its binding strands are hidden by In")
	visual.set_gyo_reveal(1.0)
	_check(is_equal_approx(visual.visibility(), 1.0), "Gyo sees them")
	HatsuEffects.apply(_contact(target, caster, [&"bind"]), {&"bind": 1.0})
	_check(visual.concealment == 0.0 and not visual.is_in_group(&"in_hidden"), "a plain bind on top shows them")
	_check(NenFx.see == 1.0 and NenFx.hidden == 0.0, "the In context ends with the contact")
	var puppet := _add(Fake.new()) as Fake
	HatsuEffects.apply(_contact(puppet, caster, [&"compel"], {"carrier": &"puppet"}), {&"compel": 1.0})
	_check(NenEffects.find(puppet).compel_hosted, "a puppet's compel is drawn by its own threads")
	var plain := _add(Fake.new()) as Fake
	HatsuEffects.apply(_contact(plain, caster, [&"compel"]), {&"compel": 1.0})
	_check(not NenEffects.find(plain).compel_hosted, "any other compel draws its strings from above")
	for n in [caster, holder, target, puppet, plain]:
		n.free()


## Frees what the effects left in the scene (flashes, captions, sounds still playing).
func _sweep() -> void:
	for c in root.get_children():
		if c is NenEffectCaption or c is NenEffectBurst or c is HitEffect or c is AudioStreamPlayer3D or c is NenRevealField:
			c.free()


func _count(type: Variant) -> int:
	var n := 0
	for c in root.get_children():
		if is_instance_of(c, type):
			n += 1
	return n


## A reveal hands its nodes back when it ends, even when one was freed meanwhile.
func _test_reveal_release() -> void:
	var a := _add(Revealable.new()) as Revealable
	var b := _add(Revealable.new()) as Revealable
	var field := NenRevealField.spawn(a, Vector3.ZERO, 8.0, 3.0, 1.0)
	await process_frame
	await process_frame
	field.age = 0.6
	field._process(0.016)
	_check(a.seen > 0.0 and b.seen > 0.0, "a reveal shows hidden things near it")
	b.free()
	field.queue_free()
	await process_frame
	_check(a.seen == 0.0, "and hands them back when it ends, a freed one skipped without error")
	a.free()


class Revealable extends Node3D:
	var seen := 0.0
	func _ready() -> void:
		add_to_group(&"in_hidden")
	func set_gyo_reveal(t: float) -> void:
		seen = t


class HiddenNen extends RefCounted:
	var hatsu := HiddenTechnique.new()


class HiddenTechnique extends RefCounted:
	var concealment := 0.9
	func visibility() -> float:
		return 0.1


class Holder extends Node3D:
	var nen: Variant


class RevealCheck:
	func ok() -> bool:
		var R := NenRevealField
		return R.reveal_at(1.0, 0.6, 8.0, 5.0, 1.0) > 0.9 \
			and R.reveal_at(7.0, 0.05, 8.0, 5.0, 1.0) == 0.0 \
			and R.reveal_at(9.0, 1.0, 8.0, 5.0, 1.0) == 0.0 \
			and R.reveal_at(1.0, 5.5, 8.0, 5.0, 1.0) == 0.0


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL: ", label)
