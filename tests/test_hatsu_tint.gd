extends SceneTree
## Unit tests for a Hatsu's colour (HatsuTint): the derived defaults by
## property and type, the luminous-smoke rule (saturation cap, lightness
## floor), the builder's palette and fine-tune, saving/parsing, resolution
## from designs, moves, carriers and contacts, the colours of our cast
## (Tsumugi, Oboro, wanderers), and the aura's cast pulse and easing.
## Run headless:
##   godot --headless --path . -s tests/test_hatsu_tint.gd
## Exits with code 1 if any check fails.

const EPS := 1e-4

var _failures := 0
var _checks := 0


func _initialize() -> void:
	await process_frame # Autoloads are ready after one frame.
	var settings: Node = root.get_node_or_null("Settings")
	if settings:
		settings.autotest = true
	_test_luminous()
	_test_property_defaults()
	_test_type_shades()
	_test_palette()
	_test_tune()
	_test_shaping()
	_test_parse()
	_test_resolution()
	_test_cast()
	await _test_carrier_and_contact()
	_test_aura_flame_easing()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _is_luminous(c: Color) -> bool:
	return HatsuTint.luma(c) >= HatsuTint.MIN_LUMA - EPS and c.s <= HatsuTint.MAX_SAT + EPS


func _test_luminous() -> void:
	var dark := HatsuTint.luminous(Color(0.2, 0.0, 0.3))
	_check(_is_luminous(dark), "a dark colour is lifted to luminous smoke (luma %.2f)" % HatsuTint.luma(dark))
	var neon := HatsuTint.luminous(Color(1.0, 0.0, 1.0))
	_check(neon.s <= HatsuTint.MAX_SAT + EPS, "neon is softened (sat %.2f)" % neon.s)
	_check(neon.r > neon.g and neon.b > neon.g, "softened neon keeps its hue")
	var deep_blue := HatsuTint.luminous(Color(0.0, 0.0, 1.0))
	_check(HatsuTint.luma(deep_blue) >= HatsuTint.MIN_LUMA - EPS, "a deep blue still reads at night (luma %.2f)" % HatsuTint.luma(deep_blue))
	_check(HatsuTint.luminous(dark).is_equal_approx(dark), "luminous is idempotent")
	_check(is_equal_approx(HatsuTint.luminous(Color(0.3, 0.6, 0.9, 0.4)).a, 0.4), "luminous keeps alpha")
	var white := HatsuTint.luminous(NenFx.AURA_WHITE)
	_check(white.is_equal_approx(NenFx.AURA_WHITE), "the house white is already luminous")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var all_ok := true
	for i in 200:
		var c := HatsuTint.luminous(Color(rng.randf(), rng.randf(), rng.randf()))
		all_ok = all_ok and _is_luminous(c) and c.v >= HatsuTint.MIN_VALUE - 0.02
	_check(all_ok, "any colour comes out luminous (200 random)")


func _hue_in(c: Color, lo: float, hi: float) -> bool:
	return c.h >= lo and c.h <= hi if lo <= hi else (c.h >= lo or c.h <= hi)


func _test_property_defaults() -> void:
	var T := NenType.Type
	for p: StringName in HatsuParts.PROPERTIES:
		for cat in [-1, T.ENHANCER, T.TRANSMUTER, T.CONJURER, T.SPECIALIST, T.MANIPULATOR, T.EMITTER]:
			if not _is_luminous(HatsuTint.default_for(cat, p)):
				_check(false, "%s in %d is luminous" % [p, cat])
	_check(true, "every property in every type is luminous")
	var elastic := HatsuTint.default_for(-1, &"elastic")
	var adhesive := HatsuTint.default_for(-1, &"adhesive")
	_check(_hue_in(elastic, 0.75, 0.95) and elastic.s > 0.25, "elastic is violet-pink (h %.2f s %.2f)" % [elastic.h, elastic.s])
	_check(_hue_in(adhesive, 0.8, 0.97) and adhesive.s > 0.25, "adhesive is a pinker gum (h %.2f)" % adhesive.h)
	var electric := HatsuTint.default_for(-1, &"electric")
	_check(_hue_in(electric, 0.53, 0.62) and electric.s > 0.25, "electric is pale electric blue (h %.2f)" % electric.h)
	var heavy := HatsuTint.default_for(-1, &"heavy")
	_check(_hue_in(heavy, 0.06, 0.13) and heavy.s > 0.45, "heavy is deep amber (h %.2f s %.2f)" % [heavy.h, heavy.s])
	var mist := HatsuTint.default_for(-1, &"mist")
	_check(_hue_in(mist, 0.42, 0.52) and mist.s < 0.4, "mist is grey-teal (h %.2f s %.2f)" % [mist.h, mist.s])
	var barbed := HatsuTint.default_for(-1, &"barbed")
	_check(_hue_in(barbed, 0.94, 0.02) and barbed.s > 0.45, "barbed is crimson (h %.2f)" % barbed.h)
	var edged := HatsuTint.default_for(-1, &"edged")
	_check(_hue_in(edged, 0.5, 0.58) and edged.s < 0.3, "edged is steel white-cyan (h %.2f s %.2f)" % [edged.h, edged.s])
	_check(HatsuTint.default_for(-1, &"plain").is_equal_approx(NenFx.AURA_WHITE), "plain with no type is the house white")
	# A type leans a property only a little.
	var lean := HatsuTint.default_for(T.ENHANCER, &"electric")
	_check(absf(lean.h - electric.h) < 0.06, "a type leans a property's colour, it doesn't replace it")
	_check(HatsuProperty.tint(&"barbed").is_equal_approx(barbed), "HatsuProperty.tint is the property default")


func _test_type_shades() -> void:
	var T := NenType.Type
	var all_soft := true
	for cat: int in HatsuTint.TYPE_COLORS:
		var c: Color = HatsuTint.TYPE_COLORS[cat]
		all_soft = all_soft and c.s < 0.22 and _is_luminous(c)
	_check(all_soft, "type shades are subtle (sat < 0.22) and luminous")
	var enh: Color = HatsuTint.TYPE_COLORS[T.ENHANCER]
	var man: Color = HatsuTint.TYPE_COLORS[T.MANIPULATOR]
	var emi: Color = HatsuTint.TYPE_COLORS[T.EMITTER]
	var con: Color = HatsuTint.TYPE_COLORS[T.CONJURER]
	_check(enh.r > enh.b, "Enhancement is warm white")
	_check(man.b > man.r + 0.1, "Manipulation is cool")
	_check(emi.v >= con.v and HatsuTint.luma(emi) > HatsuTint.luma(con), "Emission is brighter than solid Conjuration")
	_check(HatsuTint.iridescent(T.SPECIALIST) and not HatsuTint.iridescent(T.EMITTER), "only Specialization is iridescent")
	var spec: Color = HatsuTint.TYPE_COLORS[T.SPECIALIST]
	var a := HatsuTint.shimmer(spec, 0.0)
	var b := HatsuTint.shimmer(spec, 2.0)
	_check(not a.is_equal_approx(b) and _is_luminous(a) and _is_luminous(b), "Specialization's colour shimmers over time and stays luminous")
	var plain_move := HatsuParts.make_move("Wave", &"field", [&"slow"], &"plain")
	_check(HatsuTint.default_for_move(plain_move).is_equal_approx(HatsuTint.luminous(HatsuTint.type_color(HatsuParts.CARRIERS[&"field"]))),
		"a plain move takes its carrier's type shade")


func _test_palette() -> void:
	_check(HatsuTint.PALETTE.size() >= 10 and HatsuTint.PALETTE.size() <= 14, "about a dozen swatches (%d)" % HatsuTint.PALETTE.size())
	var names := {}
	var ok := true
	for i in HatsuTint.PALETTE.size():
		var e: Dictionary = HatsuTint.PALETTE[i]
		var c: Color = e.color
		ok = ok and _is_luminous(c) and not str(e.name).is_empty() and not names.has(e.name)
		names[e.name] = true
		for j in i:
			var o: Color = HatsuTint.PALETTE[j].color
			ok = ok and Vector3(c.r - o.r, c.g - o.g, c.b - o.b).length() > 0.08
	_check(ok, "swatches are luminous, named, unique and distinct")
	_check(HatsuTint.is_white(HatsuTint.PALETTE[0].color), "the first swatch is the house white")


func _test_tune() -> void:
	var base: Color = HatsuTint.PALETTE[4].color
	_check(HatsuTint.tune(base, 0.0, 0.0).is_equal_approx(HatsuTint.luminous(base)), "no fine-tune leaves the swatch")
	var lighter := HatsuTint.tune(base, 0.0, 0.8)
	_check(lighter.s < base.s and HatsuTint.luma(lighter) > HatsuTint.luma(base), "brightness up goes toward white")
	var deeper := HatsuTint.tune(base, 0.0, -0.8)
	_check(deeper.s >= base.s - EPS, "brightness down deepens the colour")
	var turned := HatsuTint.tune(base, 0.25, 0.0)
	_check(absf(fposmod(turned.h - base.h, 1.0) - 0.25) < 0.03, "hue shift turns the hue")
	var ok := true
	for h in [-0.5, -0.2, 0.0, 0.3, 0.5]:
		for v in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			for e: Dictionary in HatsuTint.PALETTE:
				ok = ok and _is_luminous(HatsuTint.tune(e.color, h, v))
	_check(ok, "every fine-tune stays luminous")


func _test_shaping() -> void:
	var c := HatsuTint.default_for(-1, &"elastic")
	_check(HatsuTint.core(c).s < c.s and HatsuTint.luma(HatsuTint.core(c)) > HatsuTint.luma(c), "the core is whiter than the colour")
	_check(HatsuTint.rim(c).s >= c.s - EPS, "the rim carries the colour")
	_check(HatsuTint.haze(c).s < c.s, "the haze is paler")
	var g := HatsuTint.gradient(c, 0.5)
	_check(g.get_color(g.get_point_count() - 1).a == 0.0 and g.get_color(0).a == 0.5, "the gradient fades to clear")
	var re := HatsuTint.recolor(Color(0.9, 0.95, 1.0, 0.3), c)
	_check(absf(maxf(re.r, maxf(re.g, re.b)) - 1.0) < 0.01 and is_equal_approx(re.a, 0.3), "recolor keeps a white material's brightness and alpha")
	var twice := HatsuTint.recolor(re, c)
	_check(twice.is_equal_approx(re), "recolor twice is the same (dressing a dressed material)")


func _test_parse() -> void:
	_check(HatsuTint.parse("#ff0000").is_equal_approx(Color(1, 0, 0)), "parses #rrggbb")
	_check(HatsuTint.parse("00ff00").is_equal_approx(Color(0, 1, 0)), "parses rrggbb")
	_check(HatsuTint.parse("").a == 0.0 and HatsuTint.parse("nope").a == 0.0 and HatsuTint.parse(null).a == 0.0, "junk is AUTO")
	_check(HatsuTint.parse([1, 0.5, 0]).is_equal_approx(Color(1, 0.5, 0)), "parses [r, g, b]")
	_check(HatsuTint.to_hex(HatsuTint.AUTO) == "", "AUTO saves as empty")
	var c := Color(0.62, 0.84, 1.0)
	_check(HatsuTint.parse(HatsuTint.to_hex(c)).is_equal_approx(Color(c.to_html(false))), "hex round-trips")


func _test_resolution() -> void:
	var d := HatsuDesign.composed("Haru's Gum", [HatsuParts.make_move("Stick", &"shot", [&"impact"], &"plain"),
		HatsuParts.make_move("Stretch", &"tether", [&"pull"], &"elastic")])
	var derived := HatsuTint.of(d)
	_check(_hue_in(derived, 0.72, 0.97), "a design's first property speaks for it (elastic second move -> violet-pink, h %.2f)" % derived.h)
	_check(HatsuTint.of(d).is_equal_approx(d.aura_color()), "aura_color() is HatsuTint.of(design)")
	_check(HatsuTint.of(d).is_equal_approx(HatsuTint.of(d)), "derived colours are stable")
	var twin := HatsuDesign.composed("Mio's Gum", [HatsuParts.make_move("Stick", &"shot", [&"impact"], &"plain"),
		HatsuParts.make_move("Stretch", &"tether", [&"pull"], &"elastic")])
	var t := HatsuTint.of(twin)
	_check(absf(t.h - derived.h) <= HatsuTint.NAME_JITTER * 2.0 + 0.01, "the name nudges the hue only a little")
	d.color = Color(1.0, 0.72, 0.38)
	_check(HatsuTint.of(d).is_equal_approx(HatsuTint.luminous(Color(1.0, 0.72, 0.38))), "a chosen colour wins")
	_check(HatsuTint.of_move(d.moves[0], d).is_equal_approx(HatsuTint.of(d)), "moves take the design's chosen colour")
	_check(HatsuTint.of(null) == NenFx.AURA_WHITE and HatsuTint.of(3) == NenFx.AURA_WHITE, "unknown sources are the house white")
	var classic := HatsuDesign.new()
	classic.category = NenType.Type.MANIPULATOR
	_check(HatsuTint.of(classic).is_equal_approx(HatsuTint.luminous(HatsuTint.type_color(NenType.Type.MANIPULATOR))),
		"a classic design takes its type's shade")
	# Our cast. Loaded at run time: these name autoloads.
	var opponent: Script = load("res://scripts/opponent/opponent_hatsu.gd")
	var tsumugi: HatsuDesign = opponent.call(&"design_for", 1)
	if tsumugi == null:
		tsumugi = opponent.call(&"design_for", 2)
	if tsumugi:
		var tc := HatsuTint.of(tsumugi)
		_check(_hue_in(tc, 0.78, 0.97) and tc.s > 0.25, "Tsumugi's adhesive silk shows a violet-pink gum (h %.2f)" % tc.h)
	else:
		_check(false, "Tsumugi has a design to colour")
	var oboro: Script = load("res://scripts/story/oboro_hatsu.gd")
	var od: HatsuDesign = oboro.call(&"oboro_design")
	var moon := HatsuTint.of(od)
	_check(_hue_in(moon, 0.1, 0.18), "Oboro's Veiled Moon is a hazy moonlight (h %.2f)" % moon.h)
	var ripple := {}
	for m in od.moves:
		if str(m.get("name", "")) == "Ripple":
			ripple = m
	_check(not ripple.is_empty() and _hue_in(HatsuTint.of_move(ripple, od), 0.6, 0.7), "Oboro's Ripple is dusk water")
	var identity: Script = load("res://scripts/wanderers/wanderer_identity.gd")
	var a: Object = identity.call(&"generate", 4242)
	var b: Object = identity.call(&"generate", 4242)
	var da: HatsuDesign = a.get(&"design")
	var db: HatsuDesign = b.get(&"design")
	if da and db:
		_check(HatsuTint.of(da).is_equal_approx(HatsuTint.of(db)), "a wanderer's colour is deterministic from their identity")
		_check(_is_luminous(HatsuTint.of(da)), "a wanderer's colour is luminous")
		var seen := {}
		for s in 12:
			var w: Object = identity.call(&"generate", 9000 + s)
			var wd: HatsuDesign = w.get(&"design")
			if wd:
				seen[HatsuTint.to_hex(HatsuTint.of(wd))] = true
		_check(seen.size() >= 3, "wanderers differ in colour (%d colours in 12)" % seen.size())
	else:
		_check(false, "wanderer identities have designs")
	# Old/foreign data and the dictionary path net_hatsu sends.
	var sent := HatsuDesign.from_dict(d.to_dict())
	var sc := HatsuTint.of(sent)
	var dc := HatsuTint.of(d)
	_check(Vector3(sc.r - dc.r, sc.g - dc.g, sc.b - dc.b).length() < 0.01, "the design dictionary (net profiles) carries the colour")


func _test_cast() -> void:
	var user := Node.new()
	var none := HatsuTint.cast_glow(user)
	_check(float(none.strength) == 0.0, "no cast, no pulse")
	HatsuTint.note_cast(user, Color(0.98, 0.44, 0.52), 0.5)
	var pulse := HatsuTint.cast_glow(user)
	_check(float(pulse.strength) > 0.5 and (pulse.color as Color).is_equal_approx(Color(0.98, 0.44, 0.52)), "a cast pulses the user's aura in its colour")
	var act := HatsuTint.activity(user)
	_check(float(act.amount) > 0.5 and (act.color as Color).is_equal_approx(Color(0.98, 0.44, 0.52)), "activity reports the cast flare")
	user.free()


func _test_carrier_and_contact() -> void:
	var carrier := HatsuCarrier.new()
	carrier.move = HatsuParts.make_move("Zap", &"shot", [&"impact"], &"electric")
	carrier.property = &"electric"
	var c := carrier.aura_tint()
	_check(c.is_equal_approx(HatsuTint.default_for_move(carrier.move)), "a carrier with no user takes its move's colour")
	carrier.move["tint"] = Color(0.72, 0.96, 0.64)
	_check(carrier.aura_tint().is_equal_approx(c), "the colour is cached")
	carrier.reset_tint()
	_check(carrier.aura_tint().is_equal_approx(HatsuTint.luminous(Color(0.72, 0.96, 0.64))), "a move's own tint wins after reset")
	var got: Array = []
	carrier.contact.connect(func(k: HatsuContact) -> void: got.append(k))
	carrier.reach(null, Vector3.ZERO, Vector3.UP, Vector3.FORWARD)
	_check(got.size() == 1 and HatsuTint.of_contact(got[0]).is_equal_approx(carrier.aura_tint()), "contacts are stamped with the carrier's colour")
	var bare := HatsuContact.new()
	bare.move = HatsuParts.make_move("Hook", &"shot", [&"impact"], &"barbed")
	_check(HatsuTint.of_contact(bare).is_equal_approx(HatsuTint.default_for_move(bare.move)), "an unstamped contact falls back to its move")
	# Cloak: the carrier's concealment, read back by visibility().
	carrier.set_cloak(1.0)
	_check(carrier.cloak() == 1.0 and carrier.visibility() < 0.01, "set_cloak(1) hides it")
	carrier.set_cloak(0.0)
	_check(carrier.visibility() > 0.99, "set_cloak(0) shows it")
	carrier.free()
	# A real EC carrier in the tree joins "in_hidden" when cloaked (Gyo reads it back).
	var shot_script: Script = load("res://scripts/hatsu/compose/carriers/shot.gd")
	var shot: HatsuCarrier = shot_script.new()
	shot.move = HatsuParts.make_move("Shot", &"shot", [&"impact"], &"plain")
	root.add_child(shot)
	shot.set_cloak(1.0)
	_check(shot.is_in_group(&"in_hidden") and shot.visibility() < 0.01, "a cloaked shot carrier joins in_hidden and fades")
	shot.call(&"set_gyo_reveal", 1.0)
	_check(shot.visibility() > 0.99, "Gyo reads a cloaked carrier back")
	shot.set_cloak(0.0)
	_check(not shot.is_in_group(&"in_hidden"), "uncloaked, it leaves in_hidden")
	# Fast casting hooks (agent A's API): cooldowns are reported so the input
	# buffer can hold a press through them, and a hidden carrier shows no burst.
	shot.set(&"_cooldown", 0.2)
	_check(is_equal_approx(shot.ready_in(), 0.2), "a shot reports its cooldown through ready_in()")
	shot.set(&"_cooldown", 0.0)
	shot.set_cloak(1.0)
	_check(not bool(shot.call(&"seen")), "a cloaked carrier's one-off bursts are not seen")
	shot.set_cloak(0.0)
	var relay_script: Script = load("res://scripts/hatsu/compose/carriers/relay.gd")
	var relay: HatsuCarrier = relay_script.new()
	relay.set(&"_cooldown", 0.5)
	_check(is_equal_approx(relay.ready_in(), 0.5), "a relay reports its recharge through ready_in()")
	relay.tempo = 1.35
	_check(relay.windup(0.45) < 0.45 and is_equal_approx(relay.windup(0.45), 0.45 / 1.35), "a master's windup runs faster")
	relay.free()
	shot.queue_free()
	await process_frame


func _test_aura_flame_easing() -> void:
	var flame := AuraFlame.new()
	flame.set_hatsu(Color(0.62, 0.84, 1.0), 2.0)
	_check(flame.hatsu_target == 1.0, "the aura's Hatsu lean is clamped to 1")
	for i in 6:
		flame.update(1.0 / 60.0)
	var after_in := flame.hatsu_shown
	_check(after_in > 0.5 and after_in < 1.0, "the colour flows in fast but smoothly (%.2f after 0.1 s)" % after_in)
	for i in 60:
		flame.update(1.0 / 60.0)
	flame.set_hatsu(Color(0.62, 0.84, 1.0), 0.0)
	for i in 6:
		flame.update(1.0 / 60.0)
	_check(flame.hatsu_shown > 0.6, "it drains back slower than it came (%.2f after 0.1 s)" % flame.hatsu_shown)
	for i in 300:
		flame.update(1.0 / 60.0)
	_check(flame.hatsu_shown == 0.0, "the base aura returns to exactly white")
	flame.free()


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
