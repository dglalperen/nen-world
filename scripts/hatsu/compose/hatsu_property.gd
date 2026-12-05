class_name HatsuProperty
extends RefCounted
## What the aura is like, for carriers to read (HatsuParts.PROPERTIES):
## elastic stretches and snaps back, adhesive sticks where it lands, edged
## cuts, electric crackles and jolts, heavy hits hard and travels slow, mist
## is hard to see, barbed hooks in and stings on (round 3). Carriers ask these helpers how to move and how to look;
## the property also adds its own touch to every contact (apply_contact).
##
## CONTRACT (main agent). The effects agent implements it.
##
## Everything stays smoke: the ability's colour comes from HatsuTint (the
## user's choice, else derived from the property: elastic and adhesive a
## violet-pink gum, electric pale blue, heavy amber, mist grey-teal, barbed
## crimson, edged steel white-cyan). A property gives its own temper to the
## smoke (dress()) and its own living detail (make_detail).

## Per property: travel speed, contact strength, visibility (colours: HatsuTint).
const TABLE := {
	&"plain": {"speed": 1.0, "impact": 1.0, "visibility": 1.0},
	&"elastic": {"speed": 1.2, "impact": 0.95, "visibility": 1.0},
	&"adhesive": {"speed": 0.88, "impact": 0.85, "visibility": 1.0},
	&"edged": {"speed": 1.1, "impact": 1.3, "visibility": 1.0},
	&"electric": {"speed": 1.35, "impact": 1.05, "visibility": 1.0},
	&"heavy": {"speed": 0.65, "impact": 1.45, "visibility": 1.0},
	&"mist": {"speed": 0.95, "impact": 0.8, "visibility": 0.28},
	&"barbed": {"speed": 1.0, "impact": 1.05, "visibility": 1.0},
}

## Electric: chance per contact (at potency 1) to jolt the target still.
const ELECTRIC_STUN_CHANCE := 0.3
const ELECTRIC_STUN_TIME := 0.35
## Adhesive: a brief slow on contact.
const ADHESIVE_SLOW := 0.4
const ADHESIVE_SLOW_TIME := 1.2
## Heavy: extra shove (N·s per unit of potency × contact strength).
const HEAVY_SHOVE := 45.0
## Elastic: the rebound draws the target back toward the user (N·s).
const ELASTIC_REBOUND := 30.0
## Edged: a shallow cut when the move has no impact of its own.
const EDGED_CUT := 3.0
## Barbed (round 3): hooks left in the body sting on for BARB_TIME s
## (NenEffects &"barb", BARB_DPS a second at strength 1), and the holds a
## barbed move lays (bind, stun, seal, compel, slow) last BARBED_HOLD longer:
## the hooks keep the grip in. Tuned in the duel sim to sit with edged:
## edged hits harder at once (impact 1.3), barbed less (1.05) but leaves
## about as much again over the next seconds and lengthens control, so a
## control move wants barbs and a finisher wants an edge.
const BARB_TIME := 3.0
const BARB_DPS := 2.2
const BARBED_HOLD := 1.25
## A lasting contact gets the property's touch at most this often (s).
const TOUCH_INTERVAL := 0.75


static func _row(property: StringName) -> Dictionary:
	return TABLE.get(property, TABLE[&"plain"])


## Multiplier on a carrier's travel speed (heavy < 1, elastic > 1).
static func speed_scale(property: StringName) -> float:
	return _row(property).speed


## Multiplier on contact damage/strength (edged and heavy > 1).
static func impact_scale(property: StringName) -> float:
	return _row(property).impact


## True if the carrier should stick where it lands instead of fading.
static func sticks(property: StringName) -> bool:
	return property == &"adhesive"


## Visibility to the naked eye (mist < 1), on top of In.
static func visibility(property: StringName) -> float:
	return _row(property).visibility


## The property's default colour (HatsuTint.default_for, no type lean).
## Prefer HatsuTint.of(carrier / design / contact): those honour the user's
## chosen colour. Plain: the house white.
static func tint(property: StringName) -> Color:
	return HatsuTint.default_for(-1, property)


## Styles a carrier's visuals: colours/animates `material` (a ShaderMaterial
## or StandardMaterial3D on the carrier's aura geometry) for the ability's
## `color` (HatsuTint; AUTO: the property's default) and the property's
## temper. Call once after building it.
## ShaderMaterials: any of the uniforms tint / aura_color / color take the
## colour at the brightness the material's author gave it (HatsuTint.recolor),
## opacity / alpha / strength are scaled by visibility (mist), noise speeds
## (rise_speed / scroll / flow_speed) follow the property's temper. Safe to
## call twice for the colour (recolor keeps brightness), but tempo and
## visibility multiply: call once per material.
static func dress(material: Material, property: StringName, color := HatsuTint.AUTO) -> void:
	if material == null:
		return
	var row := _row(property)
	var shade: Color = color if color.a > 0.0 else tint(property)
	var seen: float = row.visibility
	var tempo := 1.0
	match property:
		&"electric": tempo = 2.2
		&"elastic": tempo = 1.3
		&"heavy": tempo = 0.5
		&"adhesive": tempo = 0.7
		&"mist": tempo = 0.6
		&"barbed": tempo = 0.9
	if material is ShaderMaterial:
		var m := material as ShaderMaterial
		if m.shader == null:
			return
		var names := {}
		for u: Dictionary in m.shader.get_shader_uniform_list():
			names[StringName(u.name)] = u
		for key: StringName in [&"tint", &"aura_color", &"color"]:
			if names.has(key):
				var current: Variant = m.get_shader_parameter(key)
				var base := current as Color if current is Color else (Color(current.x, current.y, current.z) if current is Vector3 else NenFx.AURA_WHITE)
				var c := HatsuTint.recolor(base, shade)
				m.set_shader_parameter(key, c if names[key].type == TYPE_COLOR else Vector3(c.r, c.g, c.b))
		for key: StringName in [&"opacity", &"alpha", &"strength"]:
			if names.has(key) and seen < 1.0:
				var v: Variant = m.get_shader_parameter(key)
				m.set_shader_parameter(key, (float(v) if v != null else 1.0) * seen)
		if names.has(&"energy") and property == &"heavy":
			var e: Variant = m.get_shader_parameter(&"energy")
			m.set_shader_parameter(&"energy", (float(e) if e != null else 1.0) * 0.85)
		for key: StringName in [&"rise_speed", &"scroll", &"flow_speed", &"roil_speed"]:
			if names.has(key):
				var v: Variant = m.get_shader_parameter(key)
				m.set_shader_parameter(key, (float(v) if v != null else 1.0) * tempo)
	elif material is BaseMaterial3D:
		var m := material as BaseMaterial3D
		var c := m.albedo_color
		var rc := HatsuTint.recolor(c, shade)
		m.albedo_color = Color(rc.r, rc.g, rc.b, c.a * seen)
		if seen < 1.0 and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if m.emission_enabled:
			m.emission = HatsuTint.recolor(m.emission, shade)


## Adds a node to `parent` with the property's living detail (electric
## arcs, edged glints, adhesive strands...) sized `radius`, in `color`
## (AUTO: the property's default); null for plain.
## Set the returned node's `strength` (0..1) to fade it with the carrier.
static func make_detail(parent: Node3D, property: StringName, radius: float, color := HatsuTint.AUTO) -> Node3D:
	if parent == null or property == &"plain" or not TABLE.has(property):
		return null
	var detail := HatsuPropertyDetail.new()
	detail.property = property
	detail.tint = color
	detail.radius = maxf(radius, 0.02)
	parent.add_child(detail)
	detail.name = "PropertyDetail"
	return detail


## How much longer the holds of a move with `property` last (barbed: BARBED_HOLD).
static func hold_scale(property: StringName) -> float:
	return BARBED_HOLD if property == &"barbed" else 1.0


## The property's own touch on a contact (electric: a short stun chance,
## adhesive: a brief slow, edged: a deeper cut...), after the effects.
## Lasting contacts get it once at first touch and then every TOUCH_INTERVAL.
static func apply_contact(contact: HatsuContact, potency: float) -> void:
	if contact == null or not NenTarget.alive(contact.target):
		return
	var property: StringName = contact.move.get("property", &"plain")
	if property == &"plain" or not TABLE.has(property):
		return
	var target := contact.target
	var fx := NenEffects.of(target)
	if not fx.touch_due(contact, &"property", TOUCH_INTERVAL):
		return
	NenFx.begin_contact(contact)
	_touch(contact, property, fx, clampf(potency, 0.0, 2.0) * clampf(contact.strength, 0.0, 1.0))
	NenFx.end_contact()


static func _touch(contact: HatsuContact, property: StringName, fx: NenEffects, p: float) -> void:
	var target := contact.target
	var shade := HatsuTint.of_contact(contact)
	match property:
		&"electric":
			NenEffectBurst.spawn(target, &"jolt", contact.point, shade, 0.8 + 0.4 * p)
			if not NenTarget.is_person(target) or target == contact.caster:
				return
			if randf() < ELECTRIC_STUN_CHANCE * p:
				fx.apply(&"stun", clampf(p, 0.3, 1.0), ELECTRIC_STUN_TIME * (0.7 + 0.6 * p), contact.caster)
				NenEffectCaption.spawn(target, NenTarget.center(target) + Vector3.UP * 0.95, "JOLTED", shade)
		&"adhesive":
			if target == contact.caster:
				return
			fx.apply(&"slow", ADHESIVE_SLOW * clampf(p, 0.3, 1.2), ADHESIVE_SLOW_TIME, contact.caster)
		&"edged":
			NenEffectBurst.spawn(target, &"slash", contact.point, shade, 0.8 + 0.4 * p, contact.direction)
			if not _has_effect(contact.move, &"impact") and target != contact.caster:
				var strike := HatsuEffects.make_strike(contact, EDGED_CUT * maxf(p, 0.2), 1.0 + 1.5 * p, 4.0)
				strike.caption = "CUT"
				NenTarget.receive(target, strike)
		&"heavy":
			if target == contact.caster:
				return
			var push := contact.direction * HEAVY_SHOVE * p
			push.y = maxf(push.y, 0.0)
			NenTarget.push(target, push, contact.point)
			NenEffectBurst.spawn(target, &"thud", NenTarget.feet(target), shade, 0.6 + 0.5 * p)
		&"elastic":
			if target == contact.caster or not NenTarget.alive(contact.caster):
				return
			# Stretched by the hit, it snaps back toward the user a moment later.
			var caster := contact.caster
			var tree := target.get_tree()
			if tree == null:
				return
			tree.create_timer(0.18).timeout.connect(func() -> void:
				if not NenTarget.alive(target) or not NenTarget.alive(caster):
					return
				var back := caster.global_position - target.global_position
				back.y = 0.0
				if back.length_squared() < 0.04:
					return
				NenTarget.push(target, back.normalized() * ELASTIC_REBOUND * p + Vector3.UP * 4.0 * p, NenTarget.center(target))
				NenFx.sound(&"cling_snap", target.global_position + Vector3.UP, -2.0, 1.2))
		&"mist":
			pass # Its touch is its absence: nothing to see.
		&"barbed":
			if target == contact.caster:
				return
			fx.apply(&"barb", clampf(p, 0.2, 1.5), BARB_TIME * (0.8 + 0.4 * clampf(p, 0.0, 1.0)), contact.caster, shade)
			NenEffectBurst.spawn(target, &"slash", contact.point, shade, 0.6 + 0.3 * p, contact.direction)


static func _has_effect(move: Dictionary, id: StringName) -> bool:
	for e: Variant in move.get("effects", []):
		if e is Dictionary and StringName(str(e.get("id", ""))) == id:
			return true
	return false
