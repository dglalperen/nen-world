class_name HatsuGuide
extends RefCounted
## The in-game guide to a Hatsu: what it does, how each move is cast, what
## it needs, what it costs, where it is weak and what rules bind it, all in
## plain player language (no part ids). Pure logic, no nodes: the Hatsu
## range's guide pane, its readout's cast strip and the journal's guide
## spread draw what build() returns (HatsuGuidePage lays it out in ink).
## Unit-tested in tests/test_hatsu_guide.gd.
##
## Why it exists: a player wore Kite Warden on the range and could not tell
## that both moves need a loose object in the crosshair, that one is a tap
## and the other a hold, or what the struck body would do. The builder shows
## parts; this says how to play them.
##
## Where the words come from:
## - HatsuParts.describe for each move's one sentence, its part names and
##   descriptions, levels, potencies (affinity x conditions x trigger) and the
##   mastery milestones.
## - CARRIER_HOWTO below: how each carrier is used, what it needs, what it
##   costs and its honest weaknesses. One table, so a wrong line is one fix.
##   "{key}" placeholders are filled from _numbers() (the carrier's own
##   tunables and constants, as the carrier scripts compute them).
## - HatsuEffects.duration_of for how long an effect holds.
## - HatsuConditions for the rules, HatsuPresets "idea" and "play" lines.
## - The live inputs (HatsuBar.cast_hint: keys 1/2/3, or on a pad the hatsu
##   button held with strike / kick / step), so a rebind shows at once.

const P = preload("res://scripts/hatsu/compose/hatsu_parts.gd")

## Mirrors of ComposedHatsu (scripts/nen/hatsu/composed.gd) and BtCarrier
## numbers the text quotes. Kept here rather than preloading the technique
## (a pure-logic class shouldn't pull in a whole node script).
const CHARGE_TIME := 1.2
const CHARGE_COST := 6.5
const ARMED_DRAIN := 0.7
const RIPOSTE_REACH := 3.0
const WAIT_RADIUS := 3.5
const FEINT_COST := 2.0
## Settings.Device values (an autoload's enum, mirrored for a pure class).
const KEYBOARD := 0
const PAD := 1

## Carriers whose classic form runs on the body side (BtCarrier): Lying in
## Wait sets them waiting until someone comes within WAIT_RADIUS of you.
const BODY_SIDE: Array[StringName] = [&"body", &"strike", &"one_point", &"cling", &"current", &"puppet_line",
	&"puppet", &"foresight", &"rewind"]

## How each carrier is used. Keys:
##   short  the cast strip's few words ("lift and hurl a loose object")
##   aim    what the strip adds about aiming ("" for none)
##   input  how a plain press is worked: &"tap", &"hold" (held while it acts)
##          or &"hold_release" (hold, then let go to send it)
##   press  the press-trigger cast, after the key ("Tap: ...")
##   fired  what happens when a trigger (fuse, a blow, a charge) sets it off
##   needs  what it needs to do anything
##   cost   AP, upkeep, cooldown where known
##   watch  honest weaknesses and counters
const CARRIER_HOWTO := {
	&"body": {
		"short": "pulse through your own body", "aim": "", "input": &"tap",
		"press": "Tap: the aura gathers at your chest, then pulses through your own body {pulses}.",
		"fired": "the aura pulses through your own body {pulses}.",
		"needs": ["Nothing to aim at: it works on your own body."],
		"cost": "About 6 AP a pulse.",
		"watch": ["You stand and gather for a moment before each pulse: easy to punish up close."],
	},
	&"strike": {
		"short": "charge your next blows", "aim": "", "input": &"tap",
		"press": "Tap: both fists light up. Your next {blows} blows that land (within {linger} s) each carry the move.",
		"fired": "both fists light up, and your next {blows} blows that land (within {linger} s) each carry the move.",
		"needs": ["Your own blows: strike ({attack}) or kick ({kick}) someone while your fists are lit."],
		"cost": "About 3 AP for each blow that lands; nothing for a miss.",
		"watch": ["Useless at range: you have to land the blows yourself.", "The light fades after {linger} s whether you hit or not."],
	},
	&"one_point": {
		"short": "pool everything in your right fist", "aim": "", "input": &"hold",
		"press": "Hold: all your aura pools in your right fist (the rest of you thins and slows). The next blow that fist lands carries all of it.",
		"fired": "all your aura pools in your right fist for up to {latch} s; the next blow it lands carries all of it.",
		"needs": ["A punch from the right fist that lands, while it is gathered."],
		"cost": "A steady upkeep while the fist is gathered.",
		"watch": ["While the fist is full the rest of your body is thin: a blow taken then hurts more.", "One blow spends it all: a miss wastes the gather's time."],
	},
	&"cling": {
		"short": "tacky palms and soles", "aim": "", "input": &"hold",
		"press": "Hold: your palms and soles turn tacky. Press into a wall or a body to stick to it and crawl; let go to drop. Whatever you hang on, or strike with tacky hands, is reached again and again.",
		"fired": "your palms and soles turn tacky for a moment; whatever you hold on to is reached.",
		"needs": ["Something to take hold of: a wall, a crate, or a body you grab or strike."],
		"cost": "A steady trickle of AP while you cling, more while you crawl.",
		"watch": ["You must be touching them: no reach at all.", "A weak grip (far from your type) slides down steep walls."],
	},
	&"current": {
		"short": "electric fists", "aim": "", "input": &"hold",
		"press": "Hold: the aura on your fists turns to a live current. Every blow that lands while they crackle discharges into the target and arcs on to someone near it.",
		"fired": "your fists stay charged for up to {latch} s; the next blow that lands discharges into the target and arcs on.",
		"needs": ["Your own blows, landed while the fists are charged."],
		"cost": "A steady upkeep while the fists crackle.",
		"watch": ["Useless at range: you must land the blow."],
	},
	&"shot": {
		"short": "throw a ball of aura", "aim": "aim at them", "input": &"hold_release",
		"press": "Hold to gather a ball between your palms, let go to throw it along your aim. The longer you hold, the fuller it flies; let go too soon and it falls apart.",
		"fired": "a ball snaps out of your palms along your aim.",
		"needs": ["A target in your aim: lock-on helps, and without it the throw bends a little toward a body near the crosshair."],
		"cost": "About 4 AP for a quick ball, up to about 8 AP for a full one.",
		"watch": ["It thins with every metre it flies: far targets are hit softly (much less so for an Emitter).", "A sidestep takes it: it flies straight."],
	},
	&"seeker": {
		"short": "a slow orb that turns after them", "aim": "throw it ahead of them", "input": &"hold_release",
		"press": "Hold to gather the orb, let go to send it. It drifts slowly, turns after the nearest body ahead of you and curls onto one your aim missed.",
		"fired": "a slow orb leaves your palms and turns after the nearest body ahead.",
		"needs": ["Someone ahead of you: it picks the nearest, not the one you meant."],
		"cost": "About the same as an aura shot.",
		"watch": ["It is slow: a quick runner outpaces it.", "It turns after the nearest body ahead, marked or not."],
	},
	&"mine": {
		"short": "lay a mine", "aim": "aim at the ground", "input": &"hold_release",
		"press": "Hold to gather it, let go to lob it where you aim. It sticks, arms, and bursts when someone comes close ({blast} m blast), or when you use the move again.",
		"fired": "a mine is lobbed where you aim, sticks and lies armed until someone comes close ({blast} m blast).",
		"needs": ["A place they will walk through. One mine lies armed at a time; it comes apart after about {life} s."],
		"cost": "About the price of an aura shot, paid when it is lobbed.",
		"watch": ["Gyo shows an armed mine for what it is, and En senses it.", "Someone who saw you lay it can walk round it."],
	},
	&"beam": {
		"short": "a held ray", "aim": "keep it on them", "input": &"hold",
		"press": "Hold: a ray pours from your palm along your aim for as long as you hold (up to {beam} s). It bites the longer it rests on someone. A tap fires a short burst.",
		"fired": "a short burst of the ray runs out along your aim.",
		"needs": ["Your aim kept on them: it follows the crosshair, heavier aura more slowly."],
		"cost": "6 AP to open it, then about 5.5 AP a second while it flows.",
		"watch": ["It frays with distance: far off it only grazes.", "You stand braced while it flows: an easy target."],
	},
	&"field": {
		"short": "spread a zone of aura", "aim": "", "input": &"tap",
		"press": "Tap: the aura spreads into a zone {where} ({radius} m across the middle). Whoever stands inside is steeped in it for about {duration} s; use the move again to close it early.",
		"fired": "a zone of aura spreads {where} ({radius} m) and stands for about {duration} s.",
		"sprung": "a zone of aura ({radius} m) {sprung_where} and stands for about {duration} s.",
		"needs": ["People inside it. It reaches everyone there, more strongly toward the middle."],
		"cost": "A lump to open it (bigger is dearer), then an upkeep each second it stands.",
		"watch": ["Anyone can step out of it.", "It costs every second it stands, empty or not."],
	},
	&"relay": {
		"short": "a spark to every mark", "aim": "", "input": &"tap",
		"press": "Tap: a spark runs down the thread to every body you have marked within {reach} m (up to three, nearest first) and bursts on each ({burst} m), even round corners and behind cover.",
		"fired": "a spark runs to every body you have marked within {reach} m and bursts on it.",
		"needs": ["A mark on someone first: a move with Brand has to land before this does anything."],
		"cost": "About 3.5 AP to send plus 3.5 AP for each mark it reaches; a send with no mark costs a little.",
		"watch": ["No mark, nothing: it fizzles in your palm.", "The spark takes a moment to arrive: a marked body that sees it coming can move."],
	},
	&"slab": {
		"short": "set a slab where you aim", "aim": "aim at the ground or a wall", "input": &"hold_release",
		"press": "Hold: a ghost of the slab shows where your aim falls (a step on the ground, a shelf on a wall, a wall in the air). Let go and it condenses there, solid. Whoever touches it or is shoved as it forms is reached.",
		"fired": "a slab condenses where your aim falls at once.",
		"sprung": "a slab condenses on the spot at once, shoving whoever stands there.",
		"needs": ["Someone against it, on it, or where it forms."],
		"cost": "A lump to shape it.",
		"watch": ["It reaches only who touches it: it is cover and footing first."],
	},
	&"bulwark": {
		"short": "raise a rampart round you", "aim": "face the threat", "input": &"hold_release",
		"press": "Hold and let go: a curved rampart rises round you, facing your aim. It stops what is thrown, and whoever presses against it is reached.",
		"fired": "a curved rampart rises round you at once, facing your aim.",
		"sprung": "a curved rampart rises round you at once, facing them.",
		"needs": ["Someone pressing against it or striking into it."],
		"cost": "A lump to raise it.",
		"watch": ["It faces one way: the open side stays open."],
	},
	&"pillar": {
		"short": "a pillar under them", "aim": "aim at their feet", "input": &"hold_release",
		"press": "Hold and let go: a column bursts up from the ground where your aim falls and throws up whoever stands there.",
		"fired": "a column bursts up at once from the ground where your aim falls.",
		"sprung": "a column bursts up under them and throws them.",
		"needs": ["Someone standing where you aim, when it rises."],
		"cost": "A lump to raise it.",
		"watch": ["It rises where you aim, not where they will be: a moving target steps off the spot."],
		"watch_set": ["It rises under whoever comes near first, and only within its reach of you."],
	},
	&"tether": {
		"short": "throw a chain and hold", "aim": "aim at them", "input": &"hold",
		"press": "Hold: a chain flies out along your aim (up to {reach} m) and latches onto the first body or surface it strikes. Keep holding to keep hold; it reels them in if it can. Let go and it dissolves; press again while it holds for one hard yank. A tap holds only a moment.",
		"fired": "a chain flies out along your aim and holds what it latches onto for about 1.6 s.",
		"sprung": "a chain flies from your hand at them and holds them for about 1.6 s.",
		"needs": ["A body or wall in your aim within {reach} m."],
		"cost": "7 AP to throw it, then about 1.5 to 4 AP a second while it holds.",
		"watch": ["Strained too far (they run, or are thrown off) it snaps.", "A miss leaves you open while it flies out."],
	},
	&"weapon": {
		"short": "a weapon in your hand", "aim": "", "input": &"tap",
		"press": "Tap: a weapon of solid aura forms in your hand for about {weapon} s. Swing it with strike ({attack}); throw it to hurl it. Every blow it lands carries the move. Press again to dismiss it.",
		"fired": "a weapon of solid aura forms in your hand for about {weapon} s.",
		"needs": ["Your own swings, landed: stand within its reach."],
		"cost": "About 10 AP to form, then a small upkeep each second.",
		"watch": ["Close range only, unless thrown (then it dissolves soon after)."],
	},
	&"puppet_line": {
		"short": "lift and hurl a loose object", "aim": "aim at a crate, stave or stone", "input": &"hold_release",
		"press": "Aim at a loose object (crate, stave, stone) and hold: a thread reaches it and soaks it (about a second), then it lifts and follows your aim. Let go to hurl it along the crosshair. Whatever it slams into is reached, harder the faster and heavier it flew.",
		"fired": "a thread reaches the loose object in your crosshair, and it is hurled.",
		"needs": ["A loose object (crate, stave, stone) in your crosshair within about {reach} m; you can lift up to about {lift} kg."],
		"cost": "About 1.5 to 5 AP a second while it soaks and while you hold it (heavier is dearer).",
		"watch": ["Useless without loose objects nearby: in open ground it does nothing.", "Let go before it has lifted and it simply drops.", "Too heavy (past what you can lift) and it only scrapes along."],
	},
	&"sentinel": {
		"short": "a loose object guards you", "aim": "aim at a crate, stave or stone", "input": &"tap",
		"press": "Aim at a loose object (crate, stave, stone) and tap: a thread soaks it with an order (about a second). Then it hovers at your shoulder and, on its own, rams anyone within about {watch} m, about every {interval} s, for around {order} s. Tap again to call it off.",
		"fired": "the loose object in your crosshair is soaked with an order and guards you, ramming anyone within {watch} m for around {order} s.",
		"needs": ["A loose object (crate, stave, stone) in your crosshair within about {reach} m, at the moment you tap."],
		"cost": "About 1.5 to 5 AP a second while the order runs (heavier is dearer).",
		"watch": ["Useless without loose objects nearby: in open ground it does nothing.", "It rams whoever is nearest, not the one you mean.", "The order runs out after {order} s: it drops where it hovers."],
	},
	&"puppet": {
		"short": "take over a body", "aim": "look at the marked body", "input": &"hold",
		"press": "Hold, looking at a body you have marked or struck in the last 5 s (within {reach} m): threads take it over. While you hold, it walks where you steer it with your movement keys, and you stand still. Up to {hold} s; let go to release it.",
		"fired": "threads take over the body (the one you struck, or that struck you) for up to {hold} s; steer it with your movement keys.",
		"needs": ["A medium: a body you have marked, or one you struck in the last 5 s, within {reach} m."],
		"cost": "About 3 to 4 AP a second while you hold it, more while it fights back.",
		"watch": ["No mark and no fresh blow: the threads fall slack.", "A strong Nen user fights it with Ten or Ren and can snap the threads.", "You stand still while you steer: open to anyone else."],
	},
	&"foresight": {
		"short": "slow the world", "aim": "", "input": &"hold",
		"press": "Hold: the world slows around you while you keep near your own pace, and other users' next guard shows before they take it. It ends by itself and needs a rest after.",
		"fired": "the world slows around you for a few seconds.",
		"needs": ["Nothing to aim at: it works on your own body."],
		"cost": "It burns AP fast while it lasts, then needs a rest.",
		"watch": ["Short, and a rest follows: save it for the moment that matters."],
	},
	&"rewind": {
		"short": "wind your body back", "aim": "", "input": &"hold_release",
		"press": "Hold to see the path your body took (a ribbon of smoke back along it), let go to be pulled back along it with the harm taken since undone.",
		"fired": "your body is pulled back along its recent path, the harm since undone.",
		"needs": ["A few seconds of path behind you: it only goes back as far as it kept."],
		"cost": "A lump to wind back, a little while the path shows, and a rest after.",
		"watch": ["You arrive where you were, which may be where the trouble started."],
	},
}

## What each trigger asks of the player, in the cast strip's few words.
const TRIGGER_VERB := {
	&"charge": "hold, let go", &"after_strike": "tap, then land a blow", &"on_hit": "tap, then take a blow",
	&"proximity": "tap, it waits", &"delay": "tap, fuse", &"echo": "tap, it answers twice",
}
const INPUT_VERB := {&"tap": "tap", &"hold": "hold", &"hold_release": "hold, let go"}
## Effects whose hold the guide times ("holds about N s").
const LASTING: Array[StringName] = [&"shield", &"compel", &"mark", &"bind", &"seal", &"slow", &"stun", &"drain", &"reveal", &"pact"]
## Effects that need a living body with aura (props shrug them off).
const NEEDS_AURA: Array[StringName] = [&"seal", &"drain", &"stun"]
const MOVE_KANJI: Array[String] = ["一", "二", "三"]
## What an effect does in play, where its builder description is vaguer
## than the game (HatsuEffects): said after the description.
const EFFECT_HERE := {
	&"compel": "In play the body is made to walk toward you (or stand once it is close), and past half grip it can't act on its own.",
	&"pull": "In play it drags them a few metres toward you.",
	&"mark": "Only Gyo sees the mark; Relay Burst, Possession and an Exchange from your body find it.",
	&"pact": "If they strike you while it holds, the blow comes back on them and holds them still.",
}


# --- Building -------------------------------------------------------------------------

## The guide for `source` (a HatsuDesign, or a HatsuPresets entry) as used by
## a user of `nen_type`. `options` (all optional):
##   "mastery"   0..1 every move is read at (default: "progress", else as written)
##   "progress"  a NenProgress to read each move's mastery from
##   "device"    Settings.Device for the input glyphs (default: the active one)
## Returns {"name", "idea", "play", "facts": [String], "moves": [move],
## "rules": [rule], "general": [String], "combo": String}. A move:
## {"name", "glyph", "kanji", "sentence", "strip", "sections": [{"lead",
## "lines": [String]}]}; a rule: {"name", "kind", "lines": [String]}.
static func build(source: Variant, nen_type: int, options := {}) -> Dictionary:
	var design: HatsuDesign = null
	var preset := {}
	if source is HatsuDesign:
		design = source
		preset = preset_for(design)
	elif source is Dictionary and not (source as Dictionary).is_empty():
		preset = source
		design = HatsuPresets.design(StringName(preset.get("id", &"")))
		if design == null:
			design = HatsuDesign.composed(String(preset.get("name", "")), (preset.get("moves", []) as Array).duplicate(true))
	if design == null or not design.is_composed():
		return {"name": design.ability_name if design else "", "idea": "", "play": "", "facts": ["Nothing composed to read yet."],
			"moves": [], "rules": [], "general": general_rules(design, nen_type, options), "combo": ""}
	var out := {
		"name": design.ability_name,
		"idea": String(preset.get("idea", "")),
		"play": String(preset.get("play", "")),
		"facts": _facts(design, nen_type),
		"moves": [],
		"rules": rules(design),
		"general": general_rules(design, nen_type, options),
		"combo": "",
	}
	for i in design.moves.size():
		(out.moves as Array).append(_move(design, i, nen_type, options))
	out.combo = _combo(design) if String(out.play).is_empty() else ""
	return out


## The HatsuPresets entry `design` was made from ({} if none): same name,
## same carriers in the same order (so a renamed or rebuilt one isn't read
## as the preset).
static func preset_for(design: HatsuDesign) -> Dictionary:
	if design == null:
		return {}
	for p: Dictionary in HatsuPresets.all():
		if String(p.name) != design.ability_name or (p.moves as Array).size() != design.moves.size():
			continue
		var same := true
		for i in design.moves.size():
			same = same and P.carrier_of(p.moves[i]) == P.carrier_of(design.moves[i])
		if same:
			return p
	return {}


## The cast strip for the worn design: one entry per move, {"glyph": "1",
## "text": "tap: a loose object guards you (aim at a crate, stave or stone)"}.
static func cast_strip(design: HatsuDesign, device := -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if design == null or not design.is_composed():
		return out
	for i in design.moves.size():
		out.append({"glyph": cast_glyph(i, device), "text": strip_text(design.moves[i])})
	return out


## "hold, let go: lift and hurl a loose object (aim at a crate, stave or stone)".
static func strip_text(move: Dictionary) -> String:
	var carrier := P.carrier_of(move)
	var how: Dictionary = CARRIER_HOWTO.get(carrier, {})
	var trigger := P.trigger_of(move)
	var verb: String = INPUT_VERB.get(how.get("input", &"tap"), "tap") if trigger == &"press" else TRIGGER_VERB.get(trigger, "tap")
	if trigger == &"proximity" and (carrier == &"sentinel" or carrier == &"mine"):
		verb = "tap" # It goes out at once and does its own waiting (see _cast_lines).
	if trigger == &"delay":
		verb = "tap, fuse %s s" % _n(P.delay_seconds(move))
	var text := "%s: %s" % [verb, String(how.get("short", P.part_name(P.KIND_CARRIER, carrier)).to_lower())]
	# Set off by a blow, it goes at whoever the blow was: no aiming to say.
	var aim := String(how.get("aim", "")) if not trigger in [&"after_strike", &"on_hit"] else ""
	if P.is_set_trap(move):
		# Set, it goes off at whoever steps near: aim where they will come.
		aim = "" if P.set_trap_on_user(move) else "aim where they will come"
	return text + (" (%s)" % aim if not aim.is_empty() else "")


## The input that casts move `index` on `device` (-1: the device in use),
## following the player's bindings (HatsuBar.cast_hint).
static func cast_glyph(index: int, device := -1) -> String:
	var settings := _settings()
	var d := device
	if d < 0:
		d = int(settings.get(&"active_device")) if settings else 0
	return HatsuBar.cast_hint(index, d)


## Plain text of a whole guide (tests, and the report a player could copy).
static func to_text(guide: Dictionary) -> String:
	var lines: Array[String] = [String(guide.get("name", ""))]
	if not String(guide.get("idea", "")).is_empty():
		lines.append(String(guide.idea))
	if not String(guide.get("play", "")).is_empty():
		lines.append("How to play it: " + String(guide.play))
	for f: String in guide.get("facts", []):
		lines.append(f)
	for move: Dictionary in guide.get("moves", []):
		lines.append("")
		lines.append("%s %s  [%s]" % [move.kanji, move.name, move.glyph])
		lines.append(String(move.sentence))
		for section: Dictionary in move.sections:
			lines.append("  %s" % section.lead)
			for l: String in section.lines:
				lines.append("    · " + l)
	if not String(guide.get("combo", "")).is_empty():
		lines.append("")
		lines.append("Together: " + String(guide.combo))
	lines.append("")
	lines.append("Rules")
	for rule: Dictionary in guide.get("rules", []):
		lines.append("  %s (%s)" % [rule.name, rule.kind])
		for l: String in rule.lines:
			lines.append("    · " + l)
	for l: String in guide.get("general", []):
		lines.append("  · " + l)
	return "\n".join(lines)


# --- Overview ---------------------------------------------------------------------------

static func _facts(design: HatsuDesign, nen_type: int) -> Array[String]:
	var out: Array[String] = []
	var category: String = NenType.CATEGORY_NAMES.get(design.category, "")
	out.append("%s  ·  %d move%s" % [category, design.moves.size(), "" if design.moves.size() == 1 else "s"])
	var fit := NenType.affinity(nen_type, design.category)
	var user: String = NenType.USER_NAMES.get(nen_type, "")
	var as_user := "%s %s" % [P._article(user), user]
	if fit <= 0.0:
		out.append("Your fit: none. Specialization answers only a Specialist; as %s it won't form." % as_user)
	elif fit >= 0.999:
		out.append("Your fit: 100%% as %s (your own type)." % as_user)
	else:
		var steps := NenType.distance(nen_type, design.category)
		out.append("Your fit: %d%% as %s (%d step%s round from your type: weaker, and dearer to hold)." % [
			roundi(fit * 100.0), as_user, steps, "" if steps == 1 else "s"])
	out.append("Memory: takes %d of %d capacity." % [ceili(design.capacity_used(nen_type)), roundi(HatsuDesign.CAPACITY)])
	return out


## A line on how the moves work together, for designs without a written
## "play" line: a mark and what reads it, a hold and what hurts.
static func _combo(design: HatsuDesign) -> String:
	var markers: Array[String] = []
	var readers: Array[String] = []
	var holders: Array[String] = []
	var hitters: Array[String] = []
	for move in design.moves:
		var name := P.move_name(move)
		if P.has_effect(move, &"mark"):
			markers.append(name)
		if HatsuPresets.marks_read_by(move):
			readers.append(name)
		if P.has_effect(move, &"bind") or P.has_effect(move, &"stun") or P.has_effect(move, &"slow") or P.has_effect(move, &"pull"):
			holders.append(name)
		if P.has_effect(move, &"impact"):
			hitters.append(name)
	if not markers.is_empty() and not readers.is_empty():
		return "Land %s first to leave a mark; %s then finds whoever carries it." % [P._join(markers), P._join(readers)]
	for h in holders:
		for x in hitters:
			if h != x:
				return "Catch them with %s, then hit them with %s while they can't get away." % [h, x]
	return ""


# --- One move -------------------------------------------------------------------------

static func _move(design: HatsuDesign, index: int, nen_type: int, options: Dictionary) -> Dictionary:
	var move: Dictionary = design.moves[index]
	var mastery := _mastery_of(move, options)
	var glyph := cast_glyph(index, int(options.get("device", -1)))
	var sections: Array[Dictionary] = []
	sections.append({"lead": "How to cast it", "lines": _cast_lines(design, move, index, nen_type, options)})
	sections.append({"lead": "What it needs", "lines": _needs_lines(design, move, nen_type)})
	sections.append({"lead": "What it does", "lines": _does_lines(design, move, nen_type, mastery)})
	sections.append({"lead": "Strength and cost", "lines": _strength_lines(design, move, nen_type, mastery)})
	sections.append({"lead": "Watch out", "lines": _watch_lines(design, move, nen_type)})
	return {
		"name": P.move_name(move),
		"glyph": glyph,
		"kanji": MOVE_KANJI[mini(index, MOVE_KANJI.size() - 1)],
		"sentence": P.describe(move),
		"strip": strip_text(move),
		"sections": sections,
	}


static func _mastery_of(move: Dictionary, options: Dictionary) -> float:
	var m := float(options.get("mastery", -1.0))
	if m >= 0.0:
		return clampf(m, 0.0, 1.0)
	var progress: Variant = options.get("progress", null)
	if progress is NenProgress:
		return (progress as NenProgress).move_mastery(move)
	return P.MASTERY_BASE


## The carrier's own numbers the text quotes, as the carrier scripts work
## them out from the move's tunables (rounded for reading).
static func _numbers(move: Dictionary, potency: float) -> Dictionary:
	var c := P.carrier_of(move)
	var v := func(id: StringName) -> float: return P.param_value(move, P.KIND_CARRIER, id)
	var n := {"latch": "6"}
	match c:
		&"body":
			var pulses := 1 + roundi(v.call(&"pulses") * 3.0)
			n["pulses"] = ["once", "twice", "three times", "four times"][clampi(pulses - 1, 0, 3)]
		&"strike":
			n["blows"] = str(1 + roundi(v.call(&"blows") * 4.0))
			n["linger"] = _n(lerpf(4.0, 14.0, v.call(&"linger")))
		&"mine":
			n["blast"] = _n(lerpf(1.6, 4.0, v.call(&"blast")))
			n["life"] = _n(lerpf(12.0, 45.0, v.call(&"patience")) * clampf(potency, 0.4, 1.4))
		&"beam":
			n["beam"] = _n(lerpf(1.5, 5.0, v.call(&"duration")) * clampf(potency, 0.5, 1.4))
		&"field":
			n["radius"] = _n(lerpf(2.0, 6.5, v.call(&"radius")) * clampf(0.6 + 0.4 * potency, 0.5, 1.3))
			n["duration"] = _n(lerpf(3.0, 10.0, v.call(&"duration")) * clampf(potency, 0.5, 1.4))
			n["where"] = "where you aim (up to 11 m off)" if v.call(&"anchor") >= 0.5 else "round you, moving with you"
			n["sprung_where"] = "is thrown down on them" if v.call(&"anchor") >= 0.5 else "spreads round you (moving with you)"
		&"relay":
			var strength := clampf(potency, 0.0, 1.5)
			n["reach"] = _n(lerpf(10.0, 40.0, v.call(&"range")) * clampf(0.75 + 0.25 * strength, 0.6, 1.2))
			n["burst"] = _n(lerpf(1.2, 3.5, v.call(&"radius")) * clampf(0.8 + 0.2 * strength, 0.7, 1.15))
		&"tether":
			n["reach"] = _n(lerpf(6.0, 18.0, v.call(&"reach")) * clampf(0.6 + 0.4 * potency, 0.5, 1.3))
		&"weapon":
			n["weapon"] = _n(lerpf(6.0, 20.0, v.call(&"duration")) * clampf(potency, 0.5, 1.4))
		&"puppet_line":
			n["reach"] = _n(lerpf(7.0, 13.0, v.call(&"reach")))
			n["lift"] = _n(lerpf(35.0, 75.0, v.call(&"lift")) * minf(potency, 1.5))
		&"sentinel":
			# manipulation.gd on_design_changed: the sentinel has no reach of
			# its own, so it takes the middle of the line's (10 m).
			n["reach"] = _n(lerpf(7.0, 13.0, v.call(&"reach")))
			n["watch"] = _n(lerpf(5.0, 11.0, v.call(&"vigilance")))
			n["interval"] = _n(lerpf(2.2, 0.9, v.call(&"vigilance")))
			n["order"] = _n(lerpf(8.0, 24.0, v.call(&"duration")) * sqrt(clampf(potency, 0.0, 2.0)))
		&"puppet":
			n["reach"] = _n(lerpf(6.0, 16.0, v.call(&"reach")))
			n["hold"] = _n(lerpf(3.0, 9.0, v.call(&"duration")))
	var settings := _settings()
	n["attack"] = settings.call(&"hint", &"attack", "strike") if settings else "strike"
	n["kick"] = settings.call(&"hint", &"kick", "kick") if settings else "kick"
	return n


static func _how(move: Dictionary, key: String, potency: float) -> String:
	var how: Dictionary = CARRIER_HOWTO.get(P.carrier_of(move), {})
	var raw: Variant = how.get(key, "")
	return String(raw).format(_numbers(move, potency))


static func _how_list(move: Dictionary, key: String, potency: float) -> Array[String]:
	var how: Dictionary = CARRIER_HOWTO.get(P.carrier_of(move), {})
	var out: Array[String] = []
	var numbers := _numbers(move, potency)
	for line: String in how.get(key, []):
		out.append(line.format(numbers))
	return out


static func _carrier_potency(design: HatsuDesign, move: Dictionary, nen_type: int) -> float:
	return P.potency_of(design, P.KIND_CARRIER, P.carrier_of(move), nen_type)


## How to cast it: the real input, what the trigger asks, standing it down.
static func _cast_lines(design: HatsuDesign, move: Dictionary, index: int, nen_type: int, options: Dictionary) -> Array[String]:
	var device := int(options.get("device", -1))
	var glyph := cast_glyph(index, device)
	var other := _other_glyph(index, device)
	var potency := _carrier_potency(design, move, nen_type)
	var carrier := P.carrier_of(move)
	var fired := _how(move, "fired", potency)
	var out: Array[String] = []
	var key_line := "Its input: %s%s." % [glyph, (" (%s)" % other) if not other.is_empty() else ""]
	out.append(key_line)
	match P.trigger_of(move):
		&"press":
			out.append(_how(move, "press", potency))
		&"charge":
			out.append("Hold %s to gather it in your hands (you can walk, more slowly), then let go: %s" % [glyph, fired])
			out.append("A full gather takes about %s s and hits up to a third harder; a tap fizzles until you know the move well." % _n(_charge_seconds(move, potency)))
		&"after_strike":
			out.append("Tap %s to arm it: a little aura waits in your fists. The next blow of yours that lands sets it off on whoever you hit: %s" % [glyph, fired])
			out.append("Tap again to stand it down.")
		&"on_hit":
			out.append("Tap %s to arm it: it waits under your skin. The next blow you take sets it off, aimed at whoever struck you (within %s m in front of you): %s" % [
				glyph, _n(RIPOSTE_REACH), fired])
			out.append("Tap again to stand it down.")
		&"proximity":
			if carrier == &"sentinel":
				out.append(_how(move, "press", potency))
				out.append("Lying in Wait is the order itself: it watches and rams by itself once it is soaked.")
			elif carrier == &"mine":
				out.append("Tap %s: %s" % [glyph, fired])
			elif carrier in BODY_SIDE:
				out.append("Tap %s to set it waiting. When anyone comes within %s m of you it goes off by itself: %s" % [glyph, _n(WAIT_RADIUS), fired])
				out.append("Tap again to stand it down.")
			elif P.is_set_trap(move):
				var sprung := _how(move, "sprung", potency)
				if P.set_trap_on_user(move):
					out.append("Tap %s to set it round you: a faint ring of aura at your feet that moves with you. When anyone comes within %s m of you it goes off by itself: %s" % [
						glyph, _n(P.set_trap_radius(move)), sprung])
					out.append("Tap again to stand it down. It lies about %s s." % _n(P.SET_TRAP_LIFE))
				else:
					out.append("Tap %s to set it where you aim (up to %s m off): a faint ring of aura lies on the ground there. When anyone steps within %s m of it, it goes off by itself: %s" % [
						glyph, _n(P.set_trap_reach(move) - 0.5), _n(P.set_trap_radius(move)), sprung])
					out.append("Tap again to stand it down. It lies about %s s, and comes undone if you go more than %s m from it." % [
						_n(P.SET_TRAP_LIFE), _n(P.set_trap_reach(move) + 1.0)])
			else:
				out.append("Tap %s: %s" % [glyph, fired])
		&"delay":
			out.append("Tap %s to light the fuse; %s s later it goes off by itself: %s" % [glyph, _n(P.delay_seconds(move)), fired])
			out.append("Tap again to put the fuse out.")
		&"echo":
			out.append("Tap %s: %s" % [glyph, fired])
			out.append("%s s later a fainter copy (%d%% as strong, harder to see) follows from where the first was cast." % [
				_n(P.echo_lag(move)), roundi(P.echo_fidelity(move) * 100.0)])
	return out


static func _other_glyph(index: int, device: int) -> String:
	var settings := _settings()
	if settings == null:
		return ""
	var now := device if device >= 0 else int(settings.get(&"active_device"))
	var other := KEYBOARD if now == PAD else PAD
	return ("on a pad: %s" if other == PAD else "keys: %s") % HatsuBar.cast_hint(index, other)


static func _charge_seconds(move: Dictionary, potency: float) -> float:
	var rate := lerpf(0.6, 1.5, P.param_value(move, P.KIND_TRIGGER, &"gather")) * lerpf(0.55, 1.0, clampf(potency, 0.0, 1.0))
	return CHARGE_TIME / maxf(rate, 0.05)


static func _needs_lines(design: HatsuDesign, move: Dictionary, nen_type: int) -> Array[String]:
	var potency := _carrier_potency(design, move, nen_type)
	var out := _how_list(move, "needs", potency)
	if P.is_set_trap(move):
		# Set, it needs no aim when it goes off: only someone coming near.
		out.assign(["Someone coming within %s m of %s." % [_n(P.set_trap_radius(move)), "you" if P.set_trap_on_user(move) else "where it lies"]])
	var carrier := P.carrier_of(move)
	if carrier == &"relay" or (carrier == &"puppet" and P.trigger_of(move) == &"press"):
		var markers := _markers(design, move)
		if markers.is_empty():
			out.append("Nothing in this Hatsu leaves a mark: it has to come from elsewhere.")
		else:
			out.append("Your marking move%s: %s." % ["" if markers.size() == 1 else "s", P._join(markers)])
	match P.reach(carrier):
		P.Reach.RANGED, P.Reach.TRAP:
			if not carrier in [&"relay", &"puppet_line"] and not P.is_set_trap(move):
				out.append("Lands where you aim: lock on ({lock}) to aim at someone without the crosshair.".format({"lock": _hint(&"lock_on", "lock-on")}))
	return out


static func _markers(design: HatsuDesign, except: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for m in design.moves:
		if m != except and P.has_effect(m, &"mark"):
			out.append(P.move_name(m))
	return out


static func _does_lines(design: HatsuDesign, move: Dictionary, nen_type: int, mastery: float) -> Array[String]:
	var out: Array[String] = []
	var potencies := P.move_potencies(design, move, nen_type, mastery)
	var stretch := P.mastery_factor(mastery, &"duration")
	for e in P.effects_of(move):
		var id := StringName(e.get("id", &""))
		var level := clampi(int(e.get("level", P.DEFAULT_LEVEL)), 0, P.LEVEL_NAMES.size() - 1)
		var info := P.part(P.KIND_EFFECT, id)
		var line := "%s (%s): %s" % [info.get("name", "?"), P.LEVEL_NAMES[level], info.get("description", "")]
		var potency := float(potencies.get(id, 1.0))
		if EFFECT_HERE.has(id):
			line += " " + String(EFFECT_HERE[id])
		if id in LASTING:
			line += " Holds about %s s." % _n(HatsuEffects.duration_of(id, move, potency, level) * stretch)
		elif id == &"swap":
			var daze := HatsuEffects.duration_of(id, move, potency, level) * stretch
			if daze > 0.05:
				line += " Leaves them reeling about %s s." % _n(daze)
		out.append(line)
	var property := P.property_of(move)
	if property != &"plain":
		var p := P.part(P.KIND_PROPERTY, property)
		out.append("Its aura is %s: %s" % [String(p.get("name", "")).to_lower(), p.get("description", "")])
	return out


static func _strength_lines(design: HatsuDesign, move: Dictionary, nen_type: int, mastery: float) -> Array[String]:
	var out: Array[String] = []
	var carrier := P.carrier_of(move)
	var parts: Array[String] = ["%s %d%%" % [P.part_name(P.KIND_CARRIER, carrier), roundi(P.potency_of(design, P.KIND_CARRIER, carrier, nen_type) * 100.0)]]
	for e in P.effects_of(move):
		var id := StringName(e.get("id", &""))
		parts.append("%s %d%%" % [P.part_name(P.KIND_EFFECT, id), roundi(P.potency_of(design, P.KIND_EFFECT, id, nen_type) * 100.0)])
	var user: String = NenType.USER_NAMES.get(nen_type, "?")
	out.append("Strength for you, as %s %s: %s." % [P._article(user), user, "  ·  ".join(parts)])
	var gain := float(P.TRIGGER_INFO.get(P.trigger_of(move), {}).get("gain", 1.0))
	if absf(gain - 1.0) > 0.001:
		out.append("Its trigger makes it %d%% stronger." % roundi((gain - 1.0) * 100.0))
	out.append(_how(move, "cost", P.potency_of(design, P.KIND_CARRIER, carrier, nen_type)))
	match P.trigger_of(move):
		&"charge":
			out.append("Gathering costs about %s AP a second." % _n(CHARGE_COST))
		&"after_strike", &"on_hit":
			out.append("Armed, it costs %s AP a second while it waits." % _n(ARMED_DRAIN))
		&"echo":
			out.append("The echo costs its share of the first (%d%%)." % roundi(P.echo_fidelity(move) * 100.0))
	var grade := P.mastery_grade(mastery)
	var cost := P.mastery_factor(mastery, &"cost")
	var bite := P.mastery_factor(mastery, &"potency")
	out.append("Mastery: %s, %d%%  (strength %+d%%, aura %+d%%)." % [grade, floori(mastery * 100.0 + 0.0001),
		roundi((bite - 1.0) * 100.0), roundi((cost - 1.0) * 100.0)])
	var next := P.next_milestone(mastery)
	if next >= 0.0:
		var i := P.MASTERY_MILESTONES.find(next)
		out.append("Next: %s at %d%%: it %s." % [P.MASTERY_GRADES[i], roundi(next * 100.0), P.milestone_line(move, i)])
	else:
		out.append("Mastered: nothing left to learn but its use.")
	return out


static func _watch_lines(design: HatsuDesign, move: Dictionary, nen_type: int) -> Array[String]:
	var potency := _carrier_potency(design, move, nen_type)
	var set_trap := P.is_set_trap(move)
	var out := _how_list(move, "watch_set" if set_trap and CARRIER_HOWTO.get(P.carrier_of(move), {}).has("watch_set") else "watch", potency)
	var carrier := P.carrier_of(move)
	var trigger := P.trigger_of(move)
	if (carrier == &"relay" or (carrier == &"puppet" and trigger == &"press")) and not out.has("A mark must land first."):
		out.push_front("A mark must land first.")
	if P.is_trap(move) and carrier != &"mine" and (carrier in BODY_SIDE or carrier == &"sentinel" or set_trap):
		out.append("Gyo reveals it lying in wait, and En senses it.")
	if set_trap:
		out.append("One set at a time: while the last one it made still stands, it waits for that to go.")
	if trigger == &"on_hit":
		out.append("It only answers a blow that lands on you: a careful opponent who never hits you never sets it off.")
	elif trigger == &"after_strike":
		out.append("It waits on a blow that lands: a guard or a dodge leaves it armed and costing.")
	elif trigger == &"charge":
		out.append("The gather in your hands is a plain tell: a reader sees it coming.")
	var shrugged: Array[String] = []
	for e in P.effects_of(move):
		var id := StringName(e.get("id", &""))
		if id in NEEDS_AURA:
			shrugged.append(P.part_name(P.KIND_EFFECT, id))
	if not shrugged.is_empty():
		out.append("%s do%s nothing to loose objects or bodies without aura." % [P._join(shrugged), "es" if shrugged.size() == 1 else ""])
	if P.has_effect(move, &"reveal"):
		out.append("Unveiling only matters against someone hiding things with In.")
	if potency <= 0.0:
		out.push_front("Only a Specialist can use this: it won't form for you.")
	else:
		var weak: Array[String] = []
		if potency < 0.999:
			weak.append("%s at %d%%" % [P.part_name(P.KIND_CARRIER, carrier), roundi(potency * 100.0)])
		for e in P.effects_of(move):
			var id := StringName(e.get("id", &""))
			var a := NenType.affinity(nen_type, P.category_of(P.KIND_EFFECT, id))
			if a < 0.999:
				weak.append("%s at %d%%" % [P.part_name(P.KIND_EFFECT, id), roundi(a * 100.0)])
		if not weak.is_empty():
			out.append("Far from your type, part of it works weaker: %s." % ", ".join(weak))
	out.append("Someone who has read this move takes it softer and sees it coming.")
	return out


# --- Rules -----------------------------------------------------------------------------

## Every condition and vow on `design`: what it asks, what breaks it, the
## penalty sworn and what it is worth.
static func rules(design: HatsuDesign) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if design == null:
		return out
	for c in design.conditions:
		var id := StringName(c.get("id", &""))
		if not HatsuConditions.has(id):
			continue
		var index := int(c.get("level", 0))
		var level := HatsuConditions.level(id, index)
		var kind := HatsuConditions.kind(id)
		var lines: Array[String] = [String(HatsuConditions.CATALOG[id].description)]
		match kind:
			HatsuConditions.Kind.PRECONDITION:
				lines.append("Here: %s." % String(level.get("label", "")).to_lower())
				var why := HatsuConditions.refusal(id, index, _unmet_state(id))
				lines.append("If it doesn't hold, the move won't start%s." % ((" (\"%s\")" % why) if not why.is_empty() else ""))
				if HatsuConditions.ends_when_unmet(id, index):
					lines.append("Moving while it is out ends it.")
			HatsuConditions.Kind.COST:
				lines.append("Paid on every use: %s." % String(level.get("label", "")).to_lower())
			HatsuConditions.Kind.VOW:
				lines.append("Breaks it: %s" % _breaks(id))
				lines.append("Penalty sworn: %s." % String(level.get("label", "")))
		var worth := HatsuDesign.multiplier_for(HatsuConditions.weight(id, index)) - 1.0
		lines.append("Adds about %d%% strength on its own." % roundi(worth * 100.0))
		out.append({"name": HatsuConditions.condition_name(id), "kind": HatsuConditions.KIND_NAMES[kind], "lines": lines})
	return out


static func _breaks(id: StringName) -> String:
	match id:
		&"vow_no_gyo": return "using Gyo while any of its moves is out."
		&"vow_no_ren": return "going into Ren while any of its moves is out."
		&"vow_unmoving": return "walking or running while any of its moves is out (a slow shuffle is allowed)."
		&"vow_retaliate": return "using it when no one has struck you in the last %s s." % _n(HatsuConditions.RETALIATE_WINDOW)
	return "doing what it forbids."


## A state in which precondition `id` does not hold (for its refusal words).
static func _unmet_state(id: StringName) -> Dictionary:
	match id:
		&"stillness": return {"planar_speed": 5.0}
		&"low_aura": return {"aura_ratio": 1.0}
		&"blood_price": return {"health": 0.0}
		&"session_uses": return {"uses": 999}
	return {}


## The rules every Hatsu lives by, with this design's numbers.
static func general_rules(design: HatsuDesign, nen_type: int, _options := {}) -> Array[String]:
	var out: Array[String] = []
	if design and not design.conditions.is_empty():
		out.append("Together its limits make every move %d%% stronger." % roundi((design.condition_multiplier() - 1.0) * 100.0))
	elif design:
		out.append("It carries no limits or vows: nothing to break, and nothing gained from them.")
	out.append("Distance from your type: each part works at your affinity for its category: 100% for your own, 80% next door, 60% two steps round, 40% opposite. Specialization answers only a Specialist.")
	var used := ceili(design.capacity_used(nen_type)) if design else 0
	out.append("Memory: a mind holds %d capacity; this takes %d. Parts far from your type take more of it (x1.35, x1.8, x2.4), so three moves fit only close to your nature." % [
		roundi(HatsuDesign.CAPACITY), used])
	out.append("Mastery: a move grows by being used where it matters: on someone, under pressure, near the end of your aura. Known well it forms faster, costs less, holds longer and hits harder; at skilled (75%) and mastered (95%) it reaches past what was written.")
	out.append("Being read: someone who has seen a move, been hit by it or read it with Gyo takes its effects up to a fifth softer and sees its tell coming. One they have never seen lands in full.")
	out.append("Inputs: %s repeats the last move; guard + a move's input feints it (only the tell, %s AP). Cast under In, a move is hidden from all but Gyo, for extra AP." % [
		_hint(&"hatsu", "the Hatsu key"), _n(FEINT_COST)])
	return out


# --- Helpers ----------------------------------------------------------------------------

static func _settings() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"Settings") if tree and tree.root else null


static func _hint(action: StringName, fallback: String) -> String:
	var settings := _settings()
	return String(settings.call(&"hint", action, fallback)) if settings else fallback


## A number for reading: "16", "1.5", "0.8".
static func _n(x: float) -> String:
	if absf(x) >= 10.0:
		return str(roundi(x))
	return ("%.1f" % x).trim_suffix(".0")
