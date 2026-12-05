class_name HatsuTint
extends RefCounted
## The colour of a Hatsu's manifestation: one central answer to "what colour
## is this ability?" for every carrier, effect, classic visual, the builder
## and the caster's aura while a move runs.
##
## The plain aura stays white smoke (the house look). Only what an ability
## *makes* takes its colour: the shot, the chain, the field, the hooks and the
## caster's flame while the move is gathered or out. The colour is the user's
## own choice (HatsuDesign.color, per move "tint"), or derived from what the
## aura is like: its property first (elastic and adhesive a violet-pink gum,
## electric a pale electric blue, heavy a deep amber, mist a grey-teal,
## barbed crimson, edged a steel white-cyan), then a faint lean toward its
## type (Enhancement warm white, Emission bright, Conjuration solid,
## Manipulation cool, Specialization iridescent).
##
## Every colour goes through luminous(): saturation capped and lightness
## floored, so it reads as coloured smoke rather than neon plastic and stays
## visible at night (the shaders add energy on top, so a pale colour blooms
## toward white at the core and keeps its hue in the thin edges).
##
## API (other agents may call any of these):
## - HatsuTint.of(source) -> Color: a HatsuDesign, a move Dictionary, a
##   HatsuCarrier, a HatsuContact, a HatsuTechnique, or a user Node (its
##   nen.hatsu). Unknown -> NenFx.AURA_WHITE.
## - core(c) / rim(c) / haze(c) / flash(c): the hot near-white centre, the
##   coloured edge, the soft outer smoke and the bright cast tell.
## - gradient(c) / ramp(c): core -> rim -> clear, for particle colour ramps.
## - recolor(base, c): `base`'s brightness in `c`'s hue (re-dresses a white
##   material without losing how bright its author made it).
## - note_cast(user, c, seconds) / cast_glow(user): a short pulse the
##   caster's aura reads to flare toward the colour as a move begins.

## Lowest perceived lightness (Rec. 709 luma) a Hatsu colour may have: below
## it a colour reads as a dark stain at night instead of light.
const MIN_LUMA := 0.5
## Lowest HSV value: the colour of light, never of paint.
const MIN_VALUE := 0.86
## Most HSV saturation: coloured smoke, not neon plastic.
const MAX_SAT := 0.62
## How far a property's colour leans toward its type's shade.
const TYPE_LEAN := 0.2
## How far a wanderer's (or any unchosen) colour is nudged by its name, so
## two wanderers with the same parts still differ a little (hue turns).
const NAME_JITTER := 0.035

## A property's own colour (HatsuParts.PROPERTIES). Plain has none: its
## ability takes its type's shade.
const PROPERTY_COLORS := {
	&"elastic": Color(0.93, 0.62, 0.96),   # violet-pink, stretched gum
	&"adhesive": Color(0.97, 0.6, 0.86),   # pinker gum, it clings
	&"electric": Color(0.62, 0.84, 1.0),   # pale electric blue
	&"heavy": Color(1.0, 0.72, 0.38),      # deep amber
	&"mist": Color(0.64, 0.84, 0.82),      # grey-teal
	&"barbed": Color(0.98, 0.44, 0.52),    # crimson
	&"edged": Color(0.8, 0.95, 1.0),       # steel white-cyan
}

## The faint shade of each type (NenType.Type). Subtle: these are the plain
## aura with a lean, not colours of their own.
const TYPE_COLORS := {
	NenType.Type.ENHANCER: Color(1.0, 0.94, 0.84),     # warm white
	NenType.Type.TRANSMUTER: Color(0.96, 0.92, 1.0),   # pearl, a breath of lilac
	NenType.Type.EMITTER: Color(0.9, 0.97, 1.0),       # bright, clean
	NenType.Type.CONJURER: Color(0.86, 0.9, 0.98),     # solid, a denser blue-white
	NenType.Type.MANIPULATOR: Color(0.8, 0.9, 1.0),    # cool
	NenType.Type.SPECIALIST: Color(0.93, 0.89, 1.0),   # opal (shimmers: iridescent())
}

## The builder's curated palette (about a dozen), each a luminous smoke colour.
## Names are our own.
const PALETTE: Array[Dictionary] = [
	{"name": "Bone White", "color": Color(0.92, 0.96, 1.0)},
	{"name": "Ember", "color": Color(1.0, 0.72, 0.38)},
	{"name": "Peach Smoke", "color": Color(1.0, 0.76, 0.62)},
	{"name": "Crimson", "color": Color(0.98, 0.44, 0.52)},
	{"name": "Gum Bloom", "color": Color(0.97, 0.6, 0.86)},
	{"name": "Violet Taffy", "color": Color(0.86, 0.62, 1.0)},
	{"name": "Dusk Water", "color": Color(0.66, 0.72, 1.0)},
	{"name": "Static Blue", "color": Color(0.62, 0.84, 1.0)},
	{"name": "Steel Frost", "color": Color(0.8, 0.95, 1.0)},
	{"name": "Tide Teal", "color": Color(0.56, 0.92, 0.86)},
	{"name": "Moss Light", "color": Color(0.72, 0.96, 0.64)},
	{"name": "Moon Gold", "color": Color(1.0, 0.93, 0.66)},
]

## A few named abilities of our own cast get a colour that tells their story
## (ability name -> {move name -> colour, "" for the whole ability}). A chosen
## colour on the design still wins. Strings, not OboroHatsu constants, so this
## file stays free of story scripts.
const SIGNATURES := {
	# Oboro's Veiled Moon: a hazy moon, a paper lantern, dusk water.
	"Veiled Moon": {
		"": Color(0.98, 0.94, 0.76),
		"Paper Lantern": Color(1.0, 0.84, 0.6),
		"Moon in the Well": Color(0.96, 0.95, 0.8),
		"Ripple": Color(0.68, 0.74, 1.0),
	},
}

## Colour meaning "not chosen, derive it" (alpha 0).
const AUTO := Color(0, 0, 0, 0)


# --- Resolving --------------------------------------------------------------------

## The colour of whatever `source` is (see the class comment).
static func of(source: Variant) -> Color:
	if source == null:
		return NenFx.AURA_WHITE
	if source is Color:
		return luminous(source)
	if source is Dictionary:
		return of_move(source)
	if not (source is Object) or not is_instance_valid(source):
		return NenFx.AURA_WHITE
	if source is HatsuDesign:
		return of_design(source)
	if source is HatsuContact:
		return of_contact(source)
	# Carriers and techniques are duck-typed, never named: naming them would
	# chain HatsuDesign -> HatsuTint -> HatsuTechnique -> Player -> autoloads
	# into pure-logic `-s` tests (compile errors before autoloads exist).
	if (source as Object).has_method(&"aura_tint"):
		return (source as Object).call(&"aura_tint")
	if (source as Object).has_method(&"on_design_changed"):
		return of_technique(source)
	return of_user(source)


## A design's colour: the one chosen in the builder, else derived from its
## moves (the first move speaks for the ability).
static func of_design(design: HatsuDesign) -> Color:
	if design == null:
		return NenFx.AURA_WHITE
	if design.color.a > 0.0:
		return luminous(design.color)
	return default_for_design(design)


## A move's colour inside `design` (null: the move alone): its own override
## ("tint"), else its design's chosen colour, else derived from the move.
static func of_move(move: Dictionary, design: HatsuDesign = null) -> Color:
	var own := parse(move.get("tint", null))
	if own.a > 0.0:
		return luminous(own)
	if design != null:
		var signature := _signature(design.ability_name, str(move.get("name", "")))
		if design.color.a > 0.0:
			return luminous(design.color)
		if signature.a > 0.0:
			return luminous(signature)
		return _jitter(default_for_move(move), design.ability_name)
	return default_for_move(move)


## The colour of the move a contact carries: stamped by its carrier when it
## was made (HatsuCarrier.reach), else the caster's design, else the move.
static func of_contact(contact: HatsuContact) -> Color:
	if contact == null:
		return NenFx.AURA_WHITE
	if contact.has_meta(&"hatsu_tint"):
		var stamped: Variant = contact.get_meta(&"hatsu_tint")
		if stamped is Color:
			return stamped
	var design := design_of_user(contact.caster)
	return of_move(contact.move, design)


## A technique's colour: a hosted classic form takes its carrier's, a
## composed one its selected move's, a classic one its design's, and the
## plain basic technique its category's shade.
static func of_technique(technique: Object) -> Color:
	if technique == null or not is_instance_valid(technique):
		return NenFx.AURA_WHITE
	var host: Variant = technique.get(&"host")
	if host is Object and is_instance_valid(host) and (host as Object).has_method(&"aura_tint"):
		return (host as Object).call(&"aura_tint")
	var design: Variant = technique.get(&"design")
	if design is HatsuDesign:
		if technique.has_method(&"current_move"):
			var move: Variant = technique.call(&"current_move")
			if move is Dictionary and not (move as Dictionary).is_empty():
				return of_move(move, design)
		return of_design(design)
	var category: Variant = technique.get(&"category")
	return type_color(int(category)) if category != null else NenFx.AURA_WHITE


## A Nen user's colour (a Player, a partner, a puppet): its technique's.
static func of_user(user: Object) -> Color:
	var technique := technique_of_user(user)
	return of_technique(technique) if technique else NenFx.AURA_WHITE


## The HatsuTechnique (or adapter with `design`) a user is driving, duck-typed:
## user.nen.hatsu (Player, a remote puppet), else user.hatsu (a partner).
static func technique_of_user(user: Object) -> Object:
	if user == null or not is_instance_valid(user):
		return null
	var nen: Variant = user.get(&"nen")
	if nen is Object and is_instance_valid(nen):
		var h: Variant = (nen as Object).get(&"hatsu")
		if h is Object and is_instance_valid(h):
			return h
	var own: Variant = user.get(&"hatsu")
	if own is Object and is_instance_valid(own):
		return own
	return null


## The design a user's Hatsu is built from (null if none).
static func design_of_user(user: Object) -> HatsuDesign:
	var technique := technique_of_user(user)
	if technique == null:
		if user and is_instance_valid(user):
			var nen: Variant = user.get(&"nen")
			if nen is Object and is_instance_valid(nen):
				var d: Variant = (nen as Object).get(&"design")
				if d is HatsuDesign:
					return d
		return null
	var design: Variant = technique.get(&"design")
	return design if design is HatsuDesign else null


# --- Defaults ---------------------------------------------------------------------

## A property's colour leaned toward its type's shade (plain: the shade).
static func default_for(category: int, property: StringName) -> Color:
	var shade := type_color(category)
	if not PROPERTY_COLORS.has(property):
		return luminous(shade)
	var own: Color = PROPERTY_COLORS[property]
	return luminous(own.lerp(shade, TYPE_LEAN if category >= 0 else 0.0))


## A move's derived colour: its property in its carrier's type.
static func default_for_move(move: Dictionary) -> Color:
	var carrier := HatsuParts.carrier_of(move)
	var category: int = HatsuParts.CARRIERS.get(carrier, -1)
	return default_for(category, HatsuParts.property_of(move))


## A design's derived colour: its first move with a property speaks for it
## (the ability's material), else its first move, else its category's shade;
## a signature of our cast wins; nudged a touch by the name.
static func default_for_design(design: HatsuDesign) -> Color:
	if design == null:
		return NenFx.AURA_WHITE
	var signature := _signature(design.ability_name, "")
	if signature.a > 0.0:
		return luminous(signature)
	var base := type_color(design.category)
	if design.is_composed():
		base = default_for_move(design.moves[0])
		for move in design.moves:
			if HatsuParts.property_of(move) != &"plain":
				base = default_for_move(move)
				break
	return _jitter(luminous(base), design.ability_name)


## A type's faint shade (white for an unknown one).
static func type_color(category: int) -> Color:
	return TYPE_COLORS.get(category, NenFx.AURA_WHITE)


## Specialization's colour shimmers (shimmer()).
static func iridescent(category: int) -> bool:
	return category == NenType.Type.SPECIALIST


## `c` with its hue drifting slowly over time `t` (s): Specialization's
## iridescence, a gentle opal play rather than a rainbow.
static func shimmer(c: Color, t: float, amount := 0.06) -> Color:
	var h := fposmod(c.h + amount * sin(t * 0.9) + amount * 0.5 * sin(t * 2.3 + 1.7), 1.0)
	return luminous(Color.from_hsv(h, maxf(c.s, 0.18), c.v, c.a))


static func _signature(ability: String, move_name: String) -> Color:
	var entry: Variant = SIGNATURES.get(ability.strip_edges(), null)
	if not entry is Dictionary:
		return AUTO
	var d := entry as Dictionary
	if not move_name.is_empty() and d.has(move_name):
		return d[move_name]
	return d.get("", AUTO)


## A small, stable hue turn from a name (two wanderers with one property
## still differ a little). Near-white colours stay white: no hue to turn.
static func _jitter(c: Color, name: String) -> Color:
	var key := name.strip_edges()
	if key.is_empty() or c.s < 0.12:
		return c
	var h := float(absi(hash(key)) % 1000) / 1000.0 * 2.0 - 1.0
	return luminous(Color.from_hsv(fposmod(c.h + h * NAME_JITTER, 1.0), c.s, c.v, c.a))


# --- Shaping a colour ---------------------------------------------------------------

## `c` made luminous smoke: saturation capped (MAX_SAT), value floored
## (MIN_VALUE), and lifted toward white until its luma reaches MIN_LUMA.
## Alpha is kept. Idempotent.
static func luminous(c: Color) -> Color:
	var s := minf(c.s, MAX_SAT)
	var v := maxf(c.v, MIN_VALUE)
	var out := Color.from_hsv(c.h, s, minf(v, 1.0), c.a)
	var l := luma(out)
	if l < MIN_LUMA:
		# Mix toward white just enough: luma is linear in the mix.
		var k := (MIN_LUMA - l) / maxf(1.0 - l, 0.001)
		out = Color(lerpf(out.r, 1.0, k), lerpf(out.g, 1.0, k), lerpf(out.b, 1.0, k), c.a)
	return out


## Perceived lightness (Rec. 709 weights on the stored channels).
static func luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


## The hot centre: near white with a breath of the colour (aura is light).
static func core(c: Color) -> Color:
	return Color(lerpf(c.r, 1.0, 0.6), lerpf(c.g, 1.0, 0.6), lerpf(c.b, 1.0, 0.6), c.a)


## The edge, where smoke thins and its colour shows most.
static func rim(c: Color) -> Color:
	return luminous(Color.from_hsv(c.h, minf(c.s * 1.15, MAX_SAT), c.v, c.a))


## The soft outer smoke: paler, toward the house white.
static func haze(c: Color) -> Color:
	var w := NenFx.AURA_WHITE
	return Color(lerpf(c.r, w.r, 0.35), lerpf(c.g, w.g, 0.35), lerpf(c.b, w.b, 0.35), c.a)


## The cast tell: bright and clearly the colour (rim lifted a touch).
static func flash(c: Color) -> Color:
	var r := rim(c)
	return Color(lerpf(r.r, 1.0, 0.15), lerpf(r.g, 1.0, 0.15), lerpf(r.b, 1.0, 0.15), c.a)


## `base`'s brightness (its brightest channel; 1 for the house white) carried
## into `c`'s hue: re-dresses a material its
## author made white-ish (and as bright as they wanted) in the ability's
## colour. Alpha from `base`.
static func recolor(base: Color, c: Color) -> Color:
	# By the brightest channel (HSV value), not luma: a colour already dressed
	# keeps its brightness when dressed again.
	var k := maxf(base.r, maxf(base.g, base.b)) / maxf(c.v, 0.001)
	return Color(c.r * k, c.g * k, c.b * k, base.a)


## Core -> rim -> clear over a particle's or a ribbon's life.
static func gradient(c: Color, alpha := 1.0) -> Gradient:
	var g := Gradient.new()
	var hot := core(c)
	var edge := rim(c)
	g.set_color(0, Color(hot, alpha))
	g.add_point(0.35, Color(edge, alpha * 0.8))
	g.set_color(g.get_point_count() - 1, Color(haze(c), 0.0))
	return g


## gradient() as a texture for a ParticleProcessMaterial.color_ramp.
static func ramp(c: Color, alpha := 1.0) -> GradientTexture1D:
	var t := GradientTexture1D.new()
	t.gradient = gradient(c, alpha)
	return t


## The builder's fine-tune: `base` turned by `hue_shift` (-0.5..0.5 turns)
## and brightened or deepened by `brightness` (-1..1: toward a deeper
## colour or toward white), always luminous.
static func tune(base: Color, hue_shift: float, brightness: float) -> Color:
	var c := luminous(base)
	var h := fposmod(c.h + hue_shift, 1.0)
	var s := c.s
	var v := c.v
	if brightness >= 0.0:
		s = lerpf(s, 0.0, clampf(brightness, 0.0, 1.0) * 0.85)
		v = lerpf(v, 1.0, clampf(brightness, 0.0, 1.0))
	else:
		s = lerpf(s, MAX_SAT, clampf(-brightness, 0.0, 1.0))
		v = lerpf(v, MIN_VALUE, clampf(-brightness, 0.0, 1.0))
	return luminous(Color.from_hsv(h, s, v, 1.0))


## True for a colour that is the plain white aura (no hue worth showing).
static func is_white(c: Color) -> bool:
	return c.s < 0.1


# --- Saving -------------------------------------------------------------------------

## "#rrggbb" for saving (AUTO -> "").
static func to_hex(c: Color) -> String:
	return "" if c.a <= 0.0 else "#" + c.to_html(false)


## A colour from saved data ("#rrggbb", "rrggbb", a Color, [r, g, b]);
## AUTO for anything else, so old or foreign data falls back to derived.
static func parse(value: Variant) -> Color:
	if value is Color:
		return value
	if value is String or value is StringName:
		var s := String(value).strip_edges()
		if s.is_empty() or not Color.html_is_valid(s):
			return AUTO
		var c := Color.html(s)
		return Color(c.r, c.g, c.b, 1.0)
	if value is Array and (value as Array).size() >= 3:
		var a := value as Array
		return Color(clampf(float(a[0]), 0.0, 1.0), clampf(float(a[1]), 0.0, 1.0), clampf(float(a[2]), 0.0, 1.0), 1.0)
	return AUTO


# --- The caster's aura while a move runs ----------------------------------------------

## user instance id -> {"color": Color, "until": msec, "length": msec}.
static var _casts := {}


## A move of `user` just began (its carrier's cast flash): the user's aura
## flares toward `c` for `seconds`, fading out.
static func note_cast(user: Object, c: Color, seconds := 0.6) -> void:
	if user == null or not is_instance_valid(user):
		return
	var now := Time.get_ticks_msec()
	_casts[user.get_instance_id()] = {"color": c, "until": now + int(seconds * 1000.0), "length": maxi(1, int(seconds * 1000.0))}


## (colour, 0..1 strength) of `user`'s cast pulse right now (strength 0 if none).
static func cast_glow(user: Object) -> Dictionary:
	if user == null:
		return {"color": NenFx.AURA_WHITE, "strength": 0.0}
	var id := user.get_instance_id()
	if not _casts.has(id):
		return {"color": NenFx.AURA_WHITE, "strength": 0.0}
	var e: Dictionary = _casts[id]
	var left := int(e.until) - Time.get_ticks_msec()
	if left <= 0:
		_casts.erase(id)
		return {"color": e.color, "strength": 0.0}
	return {"color": e.color, "strength": clampf(float(left) / float(e.length), 0.0, 1.0)}


## How much a user's aura should lean toward its Hatsu colour now (0..1),
## and the colour: charging builds it with the charge, a move out holds it,
## a move armed and waiting only breathes it faintly, the cast pulse flares.
## Duck-typed over HatsuTechnique / ComposedHatsu / OpponentHatsu.
static func activity(user: Object) -> Dictionary:
	var technique := technique_of_user(user)
	var amount := 0.0
	var c := NenFx.AURA_WHITE
	if technique != null:
		c = of_technique(technique)
		var charge: Variant = technique.get(&"charge")
		if (charge is float or charge is int) and float(charge) > 0.0:
			amount = maxf(amount, 0.35 + 0.5 * clampf(float(charge), 0.0, 1.0))
		var carriers: Variant = technique.get(&"_carriers")
		var carrier_out := false
		if carriers is Array:
			for k: Variant in carriers:
				if k is Object and is_instance_valid(k) and (k as Object).has_method(&"aura_tint") \
						and bool((k as Object).call(&"is_active")):
					carrier_out = true
					c = (k as Object).call(&"aura_tint")
					break
		if carrier_out:
			amount = maxf(amount, 0.6)
		elif technique.has_method(&"is_active") and bool(technique.call(&"is_active")):
			# Armed and waiting (a trap set, a riposte held) or a classic form held.
			amount = maxf(amount, 0.6 if carriers == null else 0.25)
	var pulse := cast_glow(user)
	if float(pulse.strength) > 0.0:
		amount = maxf(amount, 0.45 + 0.55 * float(pulse.strength))
		if amount <= 0.45 + 0.55 * float(pulse.strength) + 0.001:
			c = pulse.color
	return {"color": c, "amount": clampf(amount, 0.0, 1.0)}
