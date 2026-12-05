extends SceneTree
## Hatsu in a fight: direct casting (keys 1-3, the pad's hatsu + face button
## chord, V for the last move), the cast buffer, strikes and Hatsu chaining
## by the strike's rules (cancel on a landed strike, follow-through ended on
## hit), the cast tell, In-hidden casts and their price, the fundamentals
## feeding the Hatsu (Ryu split, Shu, mastery), aim at the lock-on target,
## En feeling traps, and the HUD's Hatsu bar. Run headless:
##   godot --headless --path . -s tests/test_hatsu_combat.gd
## Never touches saved files (Settings.autotest).

const P = preload("res://scripts/hatsu/compose/hatsu_parts.gd")

var _failures := 0
var _checks := 0
var settings: Node


## Scripts that name autoloads are loaded at run time (a -s script compiles
## before the autoloads exist).
var Carrier: GDScript
var Bar: GDScript
var Dummy: GDScript
var Lock: GDScript

## A trap of someone else's lying at its own position (for En), built at run time.
const FAKE_TRAP := """extends HatsuCarrier
func is_active() -> bool:
	return true
func trap_points() -> PackedVector3Array:
	return PackedVector3Array([global_position])
"""


func _initialize() -> void:
	await process_frame
	settings = root.get_node("Settings")
	settings.autotest = true
	root.get_node("Progress").set(&"autotest", true)
	Carrier = load("res://scripts/hatsu/compose/hatsu_carrier.gd")
	Bar = load("res://scripts/ui/hatsu_bar.gd")
	Dummy = load("res://scripts/combat/training_dummy.gd")
	Lock = load("res://scripts/combat/lock_on.gd")
	_test_numbers()
	_test_take_highlight_rules()
	await _test_on_body()
	await _test_set_traps()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


# --- The rules as numbers ---------------------------------------------------------

func _test_numbers() -> void:
	_check(is_equal_approx(P.carrier_tempo(P.MASTERY_BASE), 1.0), "a move as written forms at its written tempo")
	_check(P.carrier_tempo(1.0) > 1.3 and P.carrier_tempo(0.0) < 0.85, "a master's windup runs faster, a novice's slower (%.2f / %.2f)" % [P.carrier_tempo(1.0), P.carrier_tempo(0.0)])
	_check(P.cast_tell(0.0) > 2.5 * P.cast_tell(1.0), "a novice's tell is broad, a master's a blink (%.2f / %.2f s)" % [P.cast_tell(0.0), P.cast_tell(1.0)])
	_check(P.cast_recovery(0.0) > P.cast_recovery(1.0) and P.cast_recovery(1.0) <= 0.1, "follow-through shortens with mastery")
	_check(P.snap_charge(0.2) == 0.0 and P.snap_charge(1.0) > 0.35 and P.snap_charge(P.MASTERY_BASE) > 0.1,
		"a tapped charge: a novice fizzles, the written move snaps light, a master snaps a real share")
	_check(is_equal_approx(P.ryu_gain(&"impact", 0.0, 1.0), 1.0), "no Ryu lean changes nothing")
	_check(is_equal_approx(P.ryu_gain(&"impact", 1.0, 1.0), 1.2) and is_equal_approx(P.ryu_gain(&"shield", 1.0, 1.0), 0.8),
		"an offence lean: strikes +20%, shields -20%")
	_check(is_equal_approx(P.ryu_gain(&"bind", -1.0, 1.0), 1.2) and is_equal_approx(P.ryu_gain(&"impact", -1.0, 0.5), 0.9),
		"a defence lean powers holds; half Ryu skill, half the swing")
	_check(is_equal_approx(P.ryu_gain(&"mark", 1.0, 1.0), 1.0), "effects of neither side are untouched by the lean")
	_check(is_equal_approx(P.shu_gain(&"weapon", 1.0), 1.2) and is_equal_approx(P.shu_gain(&"beam", 1.0), 1.0)
		and is_equal_approx(P.shu_gain(&"slab", 0.0), 1.0), "Shu strengthens conjured things only, by skill")
	_check(P.in_cast_cost(0.0) > P.in_cast_cost(1.0) and P.in_cast_cost(1.0) > 0.0, "a hidden cast costs extra, less with In skill")
	_check(P.is_trap(P.make_move("M", &"mine", [&"impact"])) and P.is_trap(P.make_move("B", &"body", [&"heal"], &"plain", &"proximity"))
		and not P.is_trap(P.make_move("S", &"shot", [&"impact"])), "mines and anything lying in wait are traps")
	_check(P.aim_assist(1.0).x > P.aim_assist(0.0).x and P.aim_assist(1.0).y > P.aim_assist(0.0).y, "aim assist widens and firms with mastery")


# --- On a real body ---------------------------------------------------------------

func _test_on_body() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0, -0.5, 0)
	world.add_child(floor_body)
	var player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	world.add_child(player)
	for i in 10:
		await physics_frame
	var nen = player.nen
	var combat = player.combat
	nen.aura.set_mode(AuraState.Mode.TEN)
	var design := HatsuDesign.composed("Haru's Hand", [
		P.make_move("Bolt", &"shot", [&"impact"]),
		P.make_move("Gather", &"shot", [&"impact"], &"plain", &"charge"),
		P.make_move("Snare", &"mine", [&"bind"]),
	])
	nen.apply_design(design, false)
	await _frames(3)
	var h = nen.hatsu
	_check(h != null and h.has_method(&"cast_press") and int(h.call(&"move_count")) == 3, "the composed Hatsu is selected")
	var fired: Array[int] = []
	var pressed: Array[int] = []
	var sent: Array = []
	h.connect(&"move_fired", func(i: int) -> void: fired.append(i))
	h.connect(&"cast_pressed", func(i: int) -> void: pressed.append(i))
	h.connect(&"net_used", func(k: StringName, i: int, _a: float, _t: Node3D) -> void: sent.append([k, i]))
	# The HUD's bar draws through everything below (charge, In, the lean, traps).
	var hud := CanvasLayer.new()
	world.add_child(hud)
	var bar = Bar.new()
	hud.add_child(bar)
	bar.bind(nen)

	# --- Direct casting ---------------------------------------------------------
	nen.hatsu_cast(2)
	_check(fired.has(2) and pressed.has(2), "casting move 3 directly goes off on the press itself (0 frames)")
	_check(int(h.get(&"move_index")) == 2, "and makes it the last used move")
	_check(sent.has([&"press", 2]), "the press reaches the net with its move")
	nen.hatsu_cast_release(2)
	await _frames(3)
	fired.clear()
	Input.action_press("hatsu_select_1")
	await _frames(2)
	_check(fired.has(0) and int(h.get(&"move_index")) == 0, "key 1 casts move 1")
	Input.action_release("hatsu_select_1")
	await _frames(20)
	fired.clear()
	Input.action_press("hatsu_select_2")
	await _frames(2)
	_check(int(h.call(&"charging_move")) == 1, "key 2 held gathers the Charged move")
	await _frames(12)
	Input.action_release("hatsu_select_2")
	await _frames(2)
	_check(fired.has(1), "let go, it goes off")
	await _frames(20)
	fired.clear()
	nen.hatsu_press()
	nen.hatsu_release()
	_check(int(h.get(&"move_index")) == 1, "V uses the last move (still move 2)")
	# A tapped Charged move at the written mastery snaps out light.
	await _frames(2)
	_check(fired.has(1), "a tap of a Charged move snaps out (snap charge %.2f)" % P.snap_charge(h.call(&"mastery_of", 1)))
	await _frames(30)

	# --- The pad chord ----------------------------------------------------------
	settings.active_device = settings.Device.CONTROLLER
	fired.clear()
	_joy(JOY_BUTTON_DPAD_LEFT, true)
	await _frames(2)
	_check(nen.hatsu_pad_modifier and fired.is_empty(), "pad: d-pad left held is a modifier, nothing goes off yet")
	_joy(JOY_BUTTON_X, true)
	await _frames(1)
	_check(not Input.is_action_pressed("attack") and not combat.striking, "pad: X under the modifier throws no strike")
	await _frames(1)
	_check(fired.has(0), "pad: hold d-pad left + X casts move 1")
	_joy(JOY_BUTTON_X, false)
	_joy(JOY_BUTTON_DPAD_LEFT, false)
	await _frames(25)
	fired.clear()
	_joy(JOY_BUTTON_DPAD_LEFT, true)
	await _frames(2)
	_joy(JOY_BUTTON_Y, true)
	await _frames(2)
	_check(int(h.call(&"charging_move")) == 1 and not combat.striking, "pad: d-pad left + Y (held) gathers move 2, no kick")
	_joy(JOY_BUTTON_Y, false)
	_joy(JOY_BUTTON_DPAD_LEFT, false)
	await _frames(25)
	fired.clear()
	_joy(JOY_BUTTON_DPAD_LEFT, true)
	await _frames(3)
	_joy(JOY_BUTTON_DPAD_LEFT, false)
	await _frames(2)
	_check(fired.size() == 1 and not nen.hatsu_pad_modifier, "pad: a tap of d-pad left alone uses the last move")
	settings.active_device = settings.Device.KEYBOARD_MOUSE
	await _frames(25)

	# --- Strikes into Hatsu ------------------------------------------------------
	fired.clear()
	combat.seq.force(StrikeMove.jab())
	combat._begin(combat.seq.current)
	combat.seq.time = 0.02
	nen.hatsu_cast(0)
	nen.hatsu_cast_release(0)
	_check(fired.is_empty() and int(h.call(&"buffered_move")) == 0, "mid-windup a cast waits in the buffer")
	combat._landed = true
	combat.seq.time = combat.seq.current.active_end
	await _frames(2)
	_check(fired.has(0) and not combat.striking, "a landed strike past its active frames is cut into the cast")
	_check(combat.hatsu_recovery > 0.0, "the cast leaves a follow-through (%.2f s)" % combat.hatsu_recovery)
	# Follow-through: a strike press waits; a cast that reaches someone ends it.
	combat.seq.press()
	await _frames(1)
	_check(not combat.striking, "a strike pressed in the follow-through waits")
	var dummy: Node3D = Dummy.new()
	world.add_child(dummy)
	dummy.global_position = player.global_position + player.forward() * 2.0
	await _frames(1)
	var contact := HatsuContact.new()
	contact.target = dummy
	contact.caster = player
	h.call(&"_confirm_hit", contact)
	await _frames(2)
	_check(combat.hatsu_recovery == 0.0 and combat.striking, "on hit it ends at once and the strike comes out (Hatsu into a strike)")
	combat.cancel()
	await _frames(20)
	# Stunned: the press waits, then drops after the buffer.
	fired.clear()
	NenEffects.of(player).apply(&"stun", 1.0, 1.0, null)
	nen.hatsu_cast(0)
	nen.hatsu_cast_release(0)
	await _frames(15)
	_check(fired.is_empty() and int(h.call(&"buffered_move")) < 0, "stunned, a tapped press is dropped after %.2f s" % P.CAST_BUFFER)
	NenEffects.of(player).clear(&"stun")
	await _frames(25)

	# --- The tell, and In -----------------------------------------------------------
	nen.hatsu_cast(0)
	nen.hatsu_cast_release(0)
	_check(float(h.get(&"_tell_left")) > 0.0, "a cast has a tell (%.2f s)" % float(h.get(&"_tell_left")))
	var plain_cost: float = (h.get(&"last_cost") as Array)[0]
	await _frames(30)
	nen.set_in(true)
	for i in 120:
		await physics_frame
		if nen.in_strength > 0.6:
			break
	nen.hatsu_cast(0)
	nen.hatsu_cast_release(0)
	var hidden_cost: float = (h.get(&"last_cost") as Array)[0]
	_check(float(h.get(&"last_cast_hidden")) > 0.5 and float(h.visibility()) < 0.5, "under In the cast (and its tell) is hidden (In %.2f, seen %.2f)" % [nen.in_strength, h.visibility()])
	_check(hidden_cost > plain_cost + 0.5, "and costs more (%.1f vs %.1f AP)" % [hidden_cost, plain_cost])
	var c0 = h.call(&"carrier_of_move", 0)
	_check(c0 != null and c0.concealment > 0.5 and c0.is_in_group(&"in_hidden"), "its carrier is cloaked for Gyo to read")
	nen.set_in(false)
	await _frames(30)

	# --- Tells and feints ---------------------------------------------------------------
	var tells: Array = []
	h.connect(&"tell_started", func(i: int, sec: float, f: bool) -> void: tells.append([i, sec, f]))
	_check(&"concealment" in h, "the technique's concealment stays readable (KnowledgeWatch reads In casts through it)")
	fired.clear()
	nen.hatsu_cast(0)
	nen.hatsu_cast_release(0)
	_check(tells.size() == 1 and int(tells[0][0]) == 0 and float(tells[0][1]) > 0.0 and not bool(tells[0][2]), "a cast starts its tell (tell_started, %.2f s, not a feint)" % (float(tells[0][1]) if tells.size() > 0 else -1.0))
	await _frames(40)
	tells.clear()
	fired.clear()
	sent.clear()
	var was := int(h.get(&"move_index"))
	var ap_before: float = nen.aura.reserve
	Input.action_press("guard")
	await _frames(2)
	Input.action_press("hatsu_select_2")
	await _frames(2)
	_check(tells.size() == 1 and int(tells[0][0]) == 1 and bool(tells[0][2]), "guard + key 2 feints move 2 (tell_started, feint)")
	_check(fired.is_empty() and int(h.call(&"charging_move")) == -1 and float(h.get(&"since_cast")) > 0.3, "a feint sends out no carrier and gathers nothing")
	_check(int(h.get(&"move_index")) == was, "and leaves the last used move alone")
	_check(ap_before - nen.aura.reserve >= h.FEINT_COST * 0.9, "it costs a little aura (%.1f AP)" % (ap_before - nen.aura.reserve))
	_check(sent.has([&"feint", 1]), "the feint reaches the net, so other screens see the tell")
	Input.action_release("hatsu_select_2")
	await _frames(2)
	_check(fired.is_empty(), "its release reaches nothing")
	var feints_now := int(h.get(&"feints"))
	Input.action_press("hatsu_select_2")
	await _frames(1)
	_check(int(h.get(&"feints")) == feints_now, "no new feint while its tell still plays")
	Input.action_release("hatsu_select_2")
	await _frames(40)
	# Guard + the plain Hatsu input still steps to the next move.
	fired.clear()
	nen.hatsu_press()
	nen.hatsu_release()
	_check(fired.is_empty() and int(h.get(&"move_index")) == (was + 1) % 3, "guard + V still steps to the next move without casting")
	# Pad: guard + hatsu held + a face button.
	settings.active_device = settings.Device.CONTROLLER
	tells.clear()
	_joy(JOY_BUTTON_DPAD_LEFT, true)
	await _frames(2)
	_joy(JOY_BUTTON_X, true)
	await _frames(2)
	_check(tells.size() == 1 and int(tells[0][0]) == 0 and bool(tells[0][2]) and fired.is_empty() and not combat.striking, "pad: guard + d-pad left + X feints move 1, no strike")
	_joy(JOY_BUTTON_X, false)
	_joy(JOY_BUTTON_DPAD_LEFT, false)
	await _frames(3)
	_check(fired.is_empty(), "pad: letting go of the feint casts nothing")
	settings.active_device = settings.Device.KEYBOARD_MOUSE
	Input.action_release("guard")
	await _frames(30)

	# --- The fundamentals -------------------------------------------------------------
	var plain: float = (h.call(&"_potencies", 0) as Dictionary)[&"impact"]
	nen.flow.bias = 1.0
	var lean: float = (h.call(&"_potencies", 0) as Dictionary)[&"impact"]
	var ryu_skill: float = nen.skill(NenProgress.Technique.RYU)
	_check(lean > plain * 1.1, "an offence lean powers the Hatsu's impact (%.2f -> %.2f, Ryu skill %.2f)" % [plain, lean, ryu_skill])
	_check(float(h.call(&"ryu_lean")) > 0.1, "the HUD reads the lean (+%d%%)" % roundi(float(h.call(&"ryu_lean")) * 100.0))
	nen.flow.bias = 0.0
	var c2 = h.call(&"carrier_of_move", 2)
	_check(c2 != null and c2.is_in_group(Carrier.TRAP_GROUP) and c2.concealment >= P.TRAP_CONCEALMENT - 0.01,
		"a mine is a trap: thin aura even without In (%.2f)" % (c2.concealment if c2 else -1.0))
	nen.hatsu_cast(0)
	nen.hatsu_cast_release(0)
	var c_now = h.call(&"carrier_of_move", 0)
	_check(c_now != null and is_equal_approx(c_now.tempo, P.carrier_tempo(h.call(&"mastery_of", 0))),
		"the carrier forms at the user's tempo (%.2f)" % (c_now.tempo if c_now else -1.0))
	await _frames(30)

	# --- Aim ---------------------------------------------------------------------------
	dummy.global_position = player.global_position + Vector3(4.0, 0.0, 1.0)
	combat.lock.target = dummy
	var from: Vector3 = player.global_position + Vector3.UP * 1.4
	var aim: Vector3 = Carrier.user_aim(player, from)
	var want: Vector3 = (Lock.point_of(dummy) - from).normalized()
	_check(aim.dot(want) > 0.99, "casts aim at the lock-on target (dot %.3f)" % aim.dot(want))
	combat.lock.target = null

	# --- En feels traps ------------------------------------------------------------------
	var other := Node3D.new()
	world.add_child(other)
	var fake := GDScript.new()
	fake.source_code = FAKE_TRAP
	fake.reload()
	var trap = fake.new()
	trap.player = other
	trap.move = P.make_move("Lurk", &"mine", [&"impact"])
	world.add_child(trap)
	trap.global_position = player.global_position + Vector3(2.0, 0.5, 0.0)
	var heard := [0]
	nen.en_traps_changed.connect(func(n: int) -> void: heard[0] = n)
	nen.read_input = false
	nen.flow.en_held = true
	for i in 90:
		await physics_frame
		if not nen.en_traps.is_empty():
			break
	_check(nen.en_traps.size() == 1 and heard[0] == 1, "En feels another user's trap within it (radius %.1f m)" % nen.flow.en_radius)
	nen.flow.bias = -1.0
	await create_timer(0.3).timeout
	nen.flow.bias = 0.0
	nen.flow.en_held = false
	for i in 90:
		await physics_frame
		if nen.en_traps.is_empty():
			break
	_check(nen.en_traps.is_empty(), "and lets it go when En closes")
	nen.read_input = true

	# --- The Hatsu bar --------------------------------------------------------------------
	await create_timer(0.3).timeout
	_check(Bar.cast_hint(0, settings.Device.KEYBOARD_MOUSE) == "1" and Bar.cast_hint(2, settings.Device.KEYBOARD_MOUSE) == "3",
		"bar: keys 1 and 3 on the slots")
	settings.glyphs = 0
	_check(Bar.cast_hint(0, settings.Device.CONTROLLER) == "D-pad ←+X" and Bar.cast_hint(2, settings.Device.CONTROLLER) == "D-pad ←+B",
		"bar: the pad chord on the slots [%s]" % Bar.cast_hint(0, settings.Device.CONTROLLER))
	nen.hatsu_cast(0)
	nen.hatsu_cast_release(0)
	await process_frame
	_check(bar.flash_of(0) > 0.5 and bar.visible, "bar: a pressed slot flashes")
	_check(bar.drawn > 20, "bar: drawn through the fight without an error (%d frames)" % bar.drawn)
	bar.queue_free()
	trap.queue_free()
	other.queue_free()
	dummy.queue_free()
	await _test_take_highlight_live(world, player, nen)
	nen.apply_design(null, false)
	world.queue_free()
	await create_timer(1.0).timeout


# --- What Manipulation can take (TakeHighlight) ------------------------------------

## The choice as a pure function: the take's own rules (manipulation.gd's
## _find_target) and the wider ring that gets the faint skin.
func _test_take_highlight_rules() -> void:
	var TH: GDScript = load("res://scripts/hatsu/take_highlight.gd")
	var found: Array = TH.take_moves([P.make_move("Line", &"puppet_line", [&"impact"]), P.make_move("Watch", &"sentinel", [&"impact"]),
		P.make_move("Bolt", &"shot", [&"impact"])])
	_check(found == [0, 1], "take moves: Puppet Line and Sentinel, not a shot (%s)" % str(found))
	var manip: Node = (load("res://scripts/nen/hatsu/manipulation.gd") as GDScript).new()
	var tol := float(manip.get(&"aim_tolerance"))
	_check(is_equal_approx(float(manip.get(&"max_range")), TH.DEFAULT_REACH) and is_equal_approx(tol, TH.DEFAULT_TOLERANCE),
		"its fallback reach and tolerance are Manipulation's own (%.0f m, %.0f°)" % [TH.DEFAULT_REACH, tol])
	manip.free()
	_check(is_equal_approx(TH.allowance(5.0, 3.0), rad_to_deg(atan(0.4 / 5.0)) + 3.0) and is_equal_approx(TH.allowance(0.1, 3.0), TH.allowance(0.5, 3.0)),
		"the allowance is the take's: apparent size + tolerance, floored at 0.5 m")
	var origin := Vector3(0, 1.6, 0)
	var ahead := Vector3(0, 0, -1)
	var chest := Vector3(0, 1.3, 0)
	var c := [
		{"pos": Vector3(0.3, 1.5, -5.0), "frozen": false, "sight": true}, # 0: just off the aim
		{"pos": Vector3(0.0, 1.6, -4.0), "frozen": false, "sight": true}, # 1: dead on the aim
		{"pos": Vector3(0.0, 1.6, -12.0), "frozen": false, "sight": true}, # 2: past the reach
		{"pos": Vector3(0.0, 1.6, -3.0), "frozen": true, "sight": true}, # 3: frozen (held, pinned)
		{"pos": Vector3(1.34, 1.6, -5.0), "frozen": false, "sight": true}, # 4: ~15° off: near, not takeable
		{"pos": Vector3(0.0, 1.6, -6.0), "frozen": false, "sight": false}, # 5: behind a wall
		{"pos": Vector3(5.0, 1.6, -1.0), "frozen": false, "sight": true}, # 6: way off to the side
	]
	var r: Dictionary = TH.choose(c, origin, ahead, chest, 10.0, 3.0)
	_check(int(r.pick) == 1, "a tap takes the body nearest the aim (%d)" % int(r.pick))
	_check(r.near == [1, 0, 4], "the faint ring: takeable and nearly-aimed bodies, nearest the aim first (%s)" % str(r.near))
	r = TH.choose(c, origin, ahead, chest, 10.0, 3.0, 0)
	_check(int(r.pick) == 0 and int(r.near[0]) == 0, "what the aim ray hits directly wins")
	r = TH.choose(c, origin, ahead, chest, 10.0, 3.0, 3)
	_check(int(r.pick) == 1 and not 3 in r.near, "a frozen body is never taken, even hit directly")
	r = TH.choose(c, origin, ahead, chest, 3.5, 3.0)
	_check(int(r.pick) == -1 and r.near.is_empty(), "a shorter reach (a design's tunable) leaves them all out")
	r = TH.choose([c[4]], origin, ahead, chest, 10.0, 3.0)
	_check(int(r.pick) == -1 and r.near == [0], "aimed near but not on: skinned faintly, nothing to take")
	var many: Array = []
	for i in 12:
		many.append({"pos": Vector3(0.05 * i, 1.6, -4.0), "frozen": false, "sight": true})
	r = TH.choose(many, origin, ahead, chest, 10.0, 3.0)
	_check(r.near.size() <= TH.MAX_SHOWN and int(r.pick) in r.near, "at most %d skinned, the pick always among them" % TH.MAX_SHOWN)


## On the real body: no node without a take move; with one, the crate in the
## crosshair is the pick and gets the skin; gone again with the move.
func _test_take_highlight_live(world: Node3D, player: Node3D, nen: Object) -> void:
	_check(nen.hatsu.get_node_or_null(^"TakeHighlight") == null, "highlight: nothing exists without a take move")
	nen.apply_design(HatsuDesign.composed("Haru's Strings", [
		P.make_move("Line", &"puppet_line", [&"impact"]),
		P.make_move("Bolt", &"shot", [&"impact"]),
	]), false)
	await _frames(3)
	var hl: Node = nen.hatsu.get_node_or_null(^"TakeHighlight")
	_check(hl != null and hl.get(&"moves") == [0], "highlight: made for the Puppet Line move")
	var camera := player.get_viewport().get_camera_3d()
	if camera == null or hl == null:
		_check(false, "highlight: a camera to aim with")
		return
	var centre := player.get_viewport().get_visible_rect().size * 0.5
	var crate := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 0.5, 0.5)
	shape.shape = box
	crate.add_child(shape)
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = box.size
	mesh.mesh = cube
	crate.add_child(mesh)
	crate.gravity_scale = 0.0
	world.add_child(crate)
	var chest: Vector3 = player.global_position + Vector3.UP * 1.3
	var origin := camera.project_ray_origin(centre)
	var normal := camera.project_ray_normal(centre)
	# On the crosshair, a few metres past the chest (within any reach).
	crate.global_position = origin + normal * (origin.distance_to(chest) + 3.0)
	for i in 20:
		await physics_frame
	_check(hl.get(&"pick") == crate, "highlight: the crate in the crosshair is what a tap would take")
	var shells := 0
	for child in mesh.get_children():
		if child.has_meta(&"take_shell"):
			shells += 1
	_check(shells >= 1, "highlight: it wears the aura skin (%d shells)" % shells)
	nen.apply_design(HatsuDesign.composed("Haru's Hand", [P.make_move("Bolt", &"shot", [&"impact"])]), false)
	await _frames(3)
	_check(nen.hatsu.get_node_or_null(^"TakeHighlight") == null and not is_instance_valid(hl), "highlight: gone with the take move")
	var left := 0
	for child in mesh.get_children():
		if child.has_meta(&"take_shell") and not child.is_queued_for_deletion():
			left += 1
	_check(left == 0, "highlight: and its skins with it")
	crate.queue_free()


# --- Lying in Wait on a shape that doesn't wait by itself ----------------------------

## A proximity pillar / field / slab is SET by a tap (HatsuSetTrap), waits
## until a body comes close, stands down on a second tap, and lies hidden
## from plain sight (Gyo shows it, In hides it fully, En feels it).
func _test_set_traps() -> void:
	var world := Node3D.new()
	world.name = "SetWorld"
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0, -0.5, 0)
	world.add_child(floor_body)
	var player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	world.add_child(player)
	for i in 10:
		await physics_frame
	var nen = player.nen
	nen.aura.set_mode(AuraState.Mode.TEN)
	nen.apply_design(HatsuDesign.composed("Haru's Snare", [
		P.make_move("Bell", &"pillar", [&"impact"], &"plain", &"proximity"),
		P.make_move("Pool", &"field", [&"slow"], &"plain", &"proximity"),
		P.make_move("Step", &"slab", [&"knockback"], &"plain", &"proximity"),
	]), false)
	await _frames(3)
	var h = nen.hatsu
	var sent: Array = []
	h.connect(&"net_used", func(k: StringName, i: int, a: float, _t: Node3D) -> void: sent.append([k, i, a]))
	var dummy: Node3D = Dummy.new()
	world.add_child(dummy)
	var away: Vector3 = player.global_position + Vector3(-25.0, 0.0, -25.0)
	dummy.global_position = away
	_check(P.is_set_trap(P.make_move("x", &"pillar", [&"impact"], &"plain", &"proximity"))
		and not P.is_set_trap(P.make_move("x", &"mine", [&"impact"], &"plain", &"proximity"))
		and not P.is_set_trap(P.make_move("x", &"body", [&"heal"], &"plain", &"proximity")),
		"pillars are set; mines and the body wait by themselves")

	# --- The pillar: set where the aim falls, waits, goes off under whoever steps over it.
	nen.hatsu_cast(0)
	nen.hatsu_cast_release(0)
	await _frames(2)
	var trap = h.call(&"set_trap_of", 0)
	var pillar = h.call(&"carrier_of_move", 0)
	var flat := Vector2.ZERO
	if trap:
		flat = Vector2(trap.point.x - player.global_position.x, trap.point.z - player.global_position.z)
	_check(trap != null and not trap.on_user and flat.length() > 1.0 and flat.length() <= P.set_trap_reach(P.make_move("x", &"pillar", [&"impact"])),
		"a tap sets the pillar where the aim falls (%.1f m off)" % flat.length())
	_check(sent.has([&"press", 0, 0.0]), "the set press reaches the net, as a mine's does")
	await _frames(40)
	_check(bool(h.call(&"is_set", 0)) and pillar != null and not pillar.is_active() and int(h.get(&"contacts_made")) == 0,
		"with nobody near, the pillar waits (it does not rise on the tap)")
	_check(String(h.call(&"_move_state_text", 0)).begins_with("Lying in wait"), "its status says it lies in wait [%s]" % h.call(&"_move_state_text", 0))
	if trap:
		_check(trap.is_in_group(Carrier.TRAP_GROUP) and trap.is_in_group(&"in_hidden") and trap.visibility() <= 1.0 - P.TRAP_CONCEALMENT + 0.01,
			"the set mark is hidden from plain sight (seen %.2f) and is a trap for En" % trap.visibility())
		trap.set_gyo_reveal(1.0)
		_check(trap.visibility() > 0.95, "Gyo shows it plainly (%.2f)" % trap.visibility())
		trap.set_gyo_reveal(0.0)
		h.concealment = 1.0
		h.call(&"on_concealment_changed")
		_check(trap.visibility() < 0.02, "under In it is hidden fully (%.2f)" % trap.visibility())
		h.concealment = 0.0
		h.call(&"on_concealment_changed")
		var points: PackedVector3Array = trap.trap_points()
		_check(points.size() == 1 and points[0].distance_to(trap.point) < 0.2, "En reads where it lies")
		# It walks up to the mark, as a body does (not a teleport: the
		# physics would only see it there a step later).
		await _walk(dummy, trap.point + Vector3(4.0, 0.0, 0.0), trap.point + Vector3(0.5, 0.0, 0.0))
	var fired := false
	for i in 90:
		await physics_frame
		if int(h.get(&"contacts_made")) > 0:
			fired = true
			break
	_check(fired and not bool(h.call(&"is_set", 0)), "a body stepping over it sets it off: the pillar rises under them (%d contacts)" % int(h.get(&"contacts_made")))
	_check(sent.any(func(e: Array) -> bool: return e[0] == &"go" and e[1] == 0), "and the going off reaches the net")
	dummy.global_position = away
	await _frames(20)

	# --- The field round you: set, then stood down by a second tap.
	nen.hatsu_cast(1)
	nen.hatsu_cast_release(1)
	await _frames(2)
	var pool = h.call(&"set_trap_of", 1)
	_check(pool != null and pool.on_user and pool.point.distance_to(player.global_position) < 0.5,
		"a close field is set round you, at your feet")
	await _frames(30)
	var field = h.call(&"carrier_of_move", 1)
	_check(bool(h.call(&"is_set", 1)) and field != null and not field.is_active(), "with nobody near, the field waits too")
	nen.hatsu_cast(1)
	nen.hatsu_cast_release(1)
	await _frames(3)
	_check(not bool(h.call(&"is_set", 1)) and not field.is_active(), "a second tap stands it down: nothing blooms")
	await _frames(20)
	_check(not field.is_active(), "and nothing goes off later either")

	# --- The slab: waits, then forms when someone comes close; one set at a time.
	nen.hatsu_cast(2)
	nen.hatsu_cast_release(2)
	await _frames(30)
	var slab = h.call(&"carrier_of_move", 2)
	var step = h.call(&"set_trap_of", 2)
	_check(step != null and slab != null and not slab.is_active(), "a set slab waits")
	if step:
		await _walk(dummy, step.point + Vector3(4.0, 0.0, 0.0), step.point + Vector3(1.2, 0.0, 0.0))
	var formed := false
	for i in 60:
		await physics_frame
		if slab.is_active():
			formed = true
			break
	_check(formed and not bool(h.call(&"is_set", 2)), "and forms when a body comes close")
	dummy.global_position = away
	await _frames(10)

	# --- Its time runs out; wander off and it comes undone.
	nen.hatsu_cast(1)
	nen.hatsu_cast_release(1)
	await _frames(2)
	sent.clear()
	pool = h.call(&"set_trap_of", 1)
	if pool:
		pool.age = pool.life
	await _frames(2)
	_check(not bool(h.call(&"is_set", 1)) and sent.has([&"press", 1, -1.0]), "it thins away after its time, and the puppets are told")
	await _frames(70)
	nen.hatsu_cast(0)
	nen.hatsu_cast_release(0)
	await _frames(2)
	_check(bool(h.call(&"is_set", 0)), "the pillar can be set again")
	player.global_position += Vector3(30.0, 0.0, 0.0)
	await _frames(3)
	_check(not bool(h.call(&"is_set", 0)), "and comes undone when you go far from it")
	player.global_position -= Vector3(30.0, 0.0, 0.0)
	await _frames(3)
	nen.hatsu_cast(0)
	nen.hatsu_cast_release(0)
	await _frames(2)
	var was_set := bool(h.call(&"is_set", 0))
	h.call(&"on_design_changed")
	await _frames(2)
	_check(was_set and not bool(h.call(&"is_set", 0)), "a design change lifts what lay set")
	nen.apply_design(null, false)
	await _frames(2)

	# --- A puppet mirrors it: laid by the owner's press, lifted by a negative one.
	nen.apply_design(HatsuDesign.composed("Haru's Snare", [
		P.make_move("Bell", &"pillar", [&"impact"], &"plain", &"proximity"),
	]), false)
	await _frames(3)
	h = nen.hatsu
	player.remote = true
	h.call(&"remote_drive", &"press", 0, 0.0, null)
	await _frames(2)
	_check(bool(h.call(&"is_set", 0)), "a puppet lays the owner's set trap on its press")
	h.call(&"remote_drive", &"press", 0, -1.0, null)
	await _frames(2)
	_check(not bool(h.call(&"is_set", 0)), "and lifts it when told it thinned away")
	player.remote = false
	dummy.queue_free()
	nen.apply_design(null, false)
	world.queue_free()
	await create_timer(1.0).timeout


## Walks `body` from `from` to `to` over a few dozen physics steps, or until
## it is somewhere it has set something off.
func _walk(body: Node3D, from: Vector3, to: Vector3) -> void:
	body.global_position = from
	await _frames(3)
	for k in 30:
		body.global_position = from.lerp(to, float(k + 1) / 30.0)
		await physics_frame


func _joy(button: JoyButton, pressed: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = pressed
	e.device = 0
	Input.parse_input_event(e)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
