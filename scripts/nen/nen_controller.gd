class_name NenController
extends Node
## Connects a character to its aura: reads Nen input, steps the AuraState and
## AuraFlow, and turns shroud intensity into physical effects (strength, jump,
## speed) and a Ren burst that shoves light objects away.
##
## Controls: hold Ren (R / right trigger) to push aura out, toggle Zetsu (C / B),
## toggle Ten off and on (T / Y) to feel what leaking aura is like, toggle Gyo
## (G / d-pad up), hold En (E / d-pad down) to spread it, hold Ko (Q / left
## shoulder) to gather everything into the right fist.
##
## Ko gathers into the core once learned (AuraFlow.ko_gather_region = TORSO;
## an apprentice still gathers it in the right fist) and PlayerCombat sends
## it into whichever limb strikes next: a punch's fist, a kick's leg.
##
## Ren in battle (the anti-pressure burst and the stance):
## - Ren flare: the moment Ren is raised with a fighter close (FLARE_ENGAGE
##   m), the aura bursts outward. Everyone within FLARE_RADIUS is shoved off
##   and their windup broken (`on_ren_flare(from, strength)` on dummies,
##   partners, wanderers; a remote player's own machine through
##   PlayerCombat.remote_flare_hook / NetPvp), scaled by the Ren output the
##   body has trained and by Ren skill, falling off with distance. It costs
##   FLARE_COST AP and then rests FLARE_COOLDOWN s: inside that, Ren rises
##   without a flare. `ren_flare` tells HUD, sound and tips.
## - Held: intensity thickens every region, so strikes land harder and the
##   body takes less (DamageModel on the densities); PlayerCombat adds the
##   extra knockback and the armour (light blows don't flinch). Holding it
##   past REN_FATIGUE_START s tires it: the push sags (`ren_fatigue`) until
##   it is let down. `ren_effect()` is the live readout the HUD shows.
##
## Other systems request Ryu through `flow.set_ryu(region, amount)` (a strike
## pulls aura to the fist, a guard to the forearms) and read `flow.density()`.
##
## Ken, In and Shu each have a key of their own (Ken B, In H, Shu Y) and a
## modifier form on guard, so a controller needs no extra buttons: each is
## its base principle done with the guard held.
## - Ken: guard + Ren (either order). Latched: it holds until Ren is tapped
##   again, the Ken key, Zetsu, or the endurance runs out (AuraState.ken).
## - In: guard + Zetsu toggles it instead of closing the nodes (InVeil).
##   While held, the Hatsu techniques get `concealment` and the shroud and En
##   are drawn hidden; others read `in_strength` / `visibility_to(gyo)`.
## - Shu: guard + Ten toggles it instead of releasing Ten. A held object
##   (HeldObjectHands) is coated while it is on.
## - Ryu split (AuraFlow.set_bias): with guard held, the mouse wheel
##   (ryu_bias_up / ryu_bias_down) or the Gyo / En inputs (d-pad up / down on
##   a pad, G / E on keys) step the offence / defence lean by one 10% snap
##   point; Gyo and En don't fire for those presses. `ryu_bias_changed`
##   tells the HUD and sounds. Using the lean well trains Ryu: landing on a
##   thin spot in offence, taking a blow in defence.
## A modifier form of a technique not yet learned falls through to the plain
## principle, so nothing changes for someone who doesn't know it.
##
## Hatsu: each Nen category has a basic technique (HatsuTechnique subclasses
## in res://scripts/nen/hatsu/). The selected one is used with V / d-pad left.
## It starts as the user's own category; keys 1-6 let the sandbox try the
## others at the user's affinity for them. F2 cycles the user's own type
## (a debug stand-in until onboarding decides it).
##
## Direct casting (a composed Hatsu, ComposedHatsu.cast_press): every move
## has its own input, so using one is a single press.
## - Keyboard: 1 / 2 / 3 cast moves 1-3 (tap = a press, held = charge, aim
##   or hold, per the move's trigger); V uses the last move used.
## - Pad, with two or more moves: d-pad left held is the Hatsu modifier;
##   with it held, the strike / kick / step buttons (X / Y / B) cast moves
##   1 / 2 / 3 (and are swallowed: no blow, no step). A tap of d-pad left
##   alone uses the last move; held past PAD_HOLD with no face button it
##   becomes that move held (a charge). One move: d-pad left is as before.
## Only one Hatsu input is held at a time: a new one lets go of the last.
## Stunned, the press waits (ComposedHatsu buffers it) instead of vanishing.
##
## En feels traps: while En is spread, other users' trap carriers within
## it (HatsuCarrier.TRAP_GROUP, mines and anything lying in wait) are in
## `en_traps`, and `en_traps_changed` tells the HUD (a ping on new ones).
## En feels aura, so In doesn't hide them from it.
##
## Progression: the techniques and live stats come from `progress` (the
## Progress autoload's NenProgress, re-read when it is replaced). Live stats
## are `progress.derive_stats(base)` copied into the shared NenStats in place,
## recomputed only when something grows. A technique that isn't learned does
## nothing but a small refusal (`technique_refused`, shown by the HUD); before
## the nodes open there is no Nen input at all and the body sits DORMANT.
## Training is observed here and reported to `progress` (see _report_training).
## Sandbox progress (the default, and every autotest) unlocks everything at the
## base stats: the controller behaves exactly as it did before progression.

const T := NenProgress.Technique
const Q := NenProgress.Quality

signal ren_burst(strength: float)
signal hatsu_changed(technique: HatsuTechnique)
signal type_changed(nen_type: int)
## Water divination (or a debug switch) revealed the user's type.
signal type_revealed(nen_type: int)
## The live stats were recomputed from progress (a quality or skill grew).
signal stats_changed
## A technique was tried that hasn't been learned (NenProgress.Technique).
signal technique_refused(technique: int)
## The NenProgress in use changed (a new apprenticeship, free training, load).
signal progress_changed(progress: NenProgress)
## The nodes just opened (NenProgress.Awakening path).
signal awakened(path: int)
## The user's own Hatsu was made, changed or cleared (null).
signal design_changed(design: HatsuDesign)
## En now feels this many traps of others (positions in `en_traps`).
signal en_traps_changed(count: int)
signal ken_changed(on: bool)
## Ken's endurance ran out and it fell back to Ten.
signal ken_broke
signal in_changed(on: bool)
signal shu_changed(on: bool)
## The chosen Ryu split moved (AuraFlow.target_bias, -1 defence .. +1 offence).
signal ryu_bias_changed(value: float)
## Raising Ren burst outward in a fight (see the header): `strength` 0..~1.3
## at the body, `shoved` how many fighters it reached.
signal ren_flare(strength: float, shoved: int)

## Ren flare tuning (see the header).
const FLARE_RADIUS := 2.5
## A fighter this close makes raising Ren a flare (in battle); further off
## Ren just rises, for free.
const FLARE_ENGAGE := 4.5
const FLARE_COOLDOWN := 6.0
const FLARE_COST := 8.0
## Groups a flare reaches (anyone with on_ren_flare).
const FLARE_GROUPS := [&"training_dummy", &"sparring_partner", &"mentor_fighter", &"wanderer", &"remote_player"]
## Ren held this long (s) starts to tire; at REN_FATIGUE_FULL the push has
## sagged by REN_FATIGUE_SAG.
const REN_FATIGUE_START := 4.0
const REN_FATIGUE_FULL := 12.0
const REN_FATIGUE_SAG := 0.35

## Script per category, created the first time the category is selected.
const HATSU_SCRIPTS := {
	NenType.Type.ENHANCER: "res://scripts/nen/hatsu/enhancement.gd",
	NenType.Type.TRANSMUTER: "res://scripts/nen/hatsu/transmutation.gd",
	NenType.Type.CONJURER: "res://scripts/nen/hatsu/conjuration.gd",
	NenType.Type.SPECIALIST: "res://scripts/nen/hatsu/specialization.gd",
	NenType.Type.MANIPULATOR: "res://scripts/nen/hatsu/manipulation.gd",
	NenType.Type.EMITTER: "res://scripts/nen/hatsu/emission.gd",
}
## The technique for a design composed from parts (HatsuParts), whatever its category.
const COMPOSED_SCRIPT := "res://scripts/nen/hatsu/composed.gd"
## Pad: d-pad left held this long (s) with no face button uses the last move held.
const PAD_HOLD := 0.3
## Pad: the actions whose pad buttons cast moves 1..3 while the modifier is held.
const PAD_CAST_ACTIONS: Array[StringName] = [&"attack", &"kick", &"dodge"]
## Seconds between En's looks for traps.
const EN_TRAP_EVERY := 0.15

@export var stats: NenStats
@export_group("Ren burst")
## Radius (m) in which a Ren burst pushes loose objects.
@export var burst_radius := 4.5
## Impulse (N·s) on an object right next to the body at full strength.
@export var burst_impulse := 30.0

var aura: AuraState
var flow: AuraFlow
## The user's own Hatsu (null until one is sealed). Lives on its category's
## technique; saved in progress.hatsu_design.
var design: HatsuDesign
## The selected Hatsu (null if its category has no technique yet).
var hatsu: HatsuTechnique
var hatsu_category: int = NenType.Type.ENHANCER
## False until water divination has shown the user what they are.
var type_known := false
var _techniques := {}
var _hatsu_held := false
## Which move the held Hatsu input drives (-1: the hatsu input, the last move).
var _held_cast := -1
## Pad modifier (see the header): d-pad left is down as a modifier, since
## when (s), whether a face button cast with it, and face casts queued by
## _input for the next physics frame ([index, pressed]).
var hatsu_pad_modifier := false
var _pad_mod_for := 0.0
var _pad_mod_used := false
var _pad_casts: Array[Array] = []
## A pad face button that is casting (its release ends the cast): action -> move.
var _pad_cast_held := {}
## Traps of others En feels now (world positions), and the look's clock.
var en_traps := PackedVector3Array()
var _en_trap_clock := 0.0
## Turn off to drive the techniques from code (tests, AI).
var read_input := true
var _body: CharacterBody3D

## What this user has learned (the Progress autoload's data for the player).
var progress: NenProgress
## The stats before any training: the scene's NenStats as authored.
var _base_stats: NenStats
var _stats_dirty := false
## Training bookkeeping.
var _ren_held_for := 0.0
## Set by exhaustion; recovering from it in Zetsu trains the reserve hard.
var _exhaust_debt := 0.0
var _ko_spent_frame := -1
var _ko_spent_charge := 0.0
var _gyo_reading := 0.0
var _gyo_reading_strain := 0.0
## Things En feels right now (set by EnSense).
var en_contacts := 0
var _combat_bound := false
var _guard_for := 0.0

## In: the hold that hides the aura (see InVeil).
var veil: InVeil
## Shu switched on: a held object is coated (HeldObjectHands reads it).
var shu_on := false
## AP per second the Shu coat costs right now (set by HeldObjectHands).
var shu_drain := 0.0
## 0..1 how fully the held object is coated right now (set by HeldObjectHands).
var shu_coat := 0.0
## Ren input is ignored until released (it just started or ended Ken).
var _ren_latch := false
var _concealment_sent := 0.0
var _shu_trained := 0.0
## An En press that stepped the Ryu split (guard held): En stays shut until
## the button is let go.
var _en_by_guard := false
## Ryu split wheel steps from _unhandled_input, applied in _read_input.
var _bias_steps := 0
## Game clock (s) and when the next Ren flare is ready.
var _clock := 0.0
var flare_ready_at := 0.0
## 0..1: how tired a long-held Ren is (its push sags by REN_FATIGUE_SAG).
var ren_fatigue := 0.0
## Seconds Ren has been held without a break (combat fatigue).
var _ren_streak := 0.0


## Ken is being held.
var ken_active: bool:
	get: return aura.ken and aura.mode == AuraState.Mode.REN

## 0..1 how much In hides right now (0 when In is off).
var in_strength: float:
	get: return veil.strength if veil else 0.0

var in_active: bool:
	get: return veil != null and veil.held

## 0..1 how hidden the En sphere is from someone without Gyo.
var en_concealment: float:
	get: return in_strength if flow.en_radius > 0.01 else 0.0


## How much of this user's aura and techniques an observer sees whose eyes
## hold `gyo` (0..1, their Gyo strength times clarity): 1 = plainly.
func visibility_to(gyo: float) -> float:
	return InVeil.visibility(in_strength, gyo)


func _ready() -> void:
	_body = get_parent() as CharacterBody3D
	_base_stats = (stats if stats else NenStats.new()).duplicate() as NenStats
	aura = AuraState.new(stats)
	aura.ren_burst.connect(_on_ren_burst)
	aura.exhausted.connect(func() -> void: _exhaust_debt = 30.0)
	flow = AuraFlow.new(aura.stats)
	flow.ko_spent.connect(_on_ko_spent)
	veil = InVeil.new(aura.stats)
	aura.ken_changed.connect(func(on: bool) -> void: ken_changed.emit(on))
	aura.ken_broke.connect(func() -> void: ken_broke.emit())
	var store := get_node_or_null(^"/root/Progress")
	if store:
		store.replaced.connect(set_progress)
		set_progress(store.data)
	else:
		set_progress(NenProgress.new())
	select_hatsu.call_deferred(nen_type)
	_spawn_progress_ui.call_deferred()


## The Ryu split steps arrive as events (the wheel sends press and release
## in one go, which polling in a physics frame can miss); counted here and
## applied with the rest of the input. Only with guard held: otherwise the
## wheel is the camera's zoom.
func _unhandled_input(event: InputEvent) -> void:
	if not read_input or not Input.is_action_pressed(&"guard"):
		return
	if event.is_action_pressed(&"ryu_bias_up", false):
		_bias_steps += 1
	elif event.is_action_pressed(&"ryu_bias_down", false):
		_bias_steps -= 1


## The pad's Hatsu modifier (see the header) reads events: whether the hatsu
## press came from a pad, and the face buttons pressed while it is held.
## Those are released from the InputMap at once (Input.action_release), so
## no strike, kick or step reads them; the release of the button ends the cast.
func _input(event: InputEvent) -> void:
	if not read_input or not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if event.is_echo():
		return
	if event.is_action(&"hatsu"):
		if event.is_pressed() and _pad_modifier_applies():
			hatsu_pad_modifier = true
			_pad_mod_for = 0.0
			_pad_mod_used = false
		return
	for i in PAD_CAST_ACTIONS.size():
		var action := PAD_CAST_ACTIONS[i]
		if not event.is_action(action):
			continue
		if event.is_pressed() and hatsu_pad_modifier and not _pad_cast_held.has(action):
			Input.action_release(action)
			_pad_cast_held[action] = i
			_pad_mod_used = true
			_pad_casts.append([i, true])
			_swallow_face(action)
		elif not event.is_pressed() and _pad_cast_held.has(action):
			_pad_cast_held.erase(action)
			_pad_casts.append([i, false])
		return


## True while `action`'s pad button belongs to the Hatsu chord (the modifier
## is held, or the button is still casting): PlayerCombat throws no blow for it.
func pad_swallows(action: StringName) -> bool:
	return hatsu_pad_modifier or _pad_cast_held.has(action)


## Whatever the face button already reached before the chord took it is
## undone: a strike press waiting in the sequencer's buffer, the step key's
## tap or hold (no step, no sprint).
func _swallow_face(action: StringName) -> void:
	var body := _body as Player
	if body == null:
		return
	if body.combat and body.combat.seq.current == null:
		body.combat.seq.cancel()
	if action == &"dodge" and body.moves:
		body.moves.step_key.consume()


## The modifier only means something with a composed Hatsu of two moves or more.
func _pad_modifier_applies() -> bool:
	return hatsu != null and is_instance_valid(hatsu) and hatsu.has_method(&"cast_press") \
		and hatsu.call(&"move_count") > 1 and knows(T.HATSU)


func _physics_process(delta: float) -> void:
	_clock += delta
	if _stats_dirty:
		_recompute_stats()
	if not _combat_bound:
		_bind_combat()
	if read_input:
		_read_input()
	var can_use := techniques_available
	flow.step(delta, aura.intensity, can_use)
	_step_hatsu(delta)
	_step_in(delta, can_use)
	aura.technique_drain = flow.drain_per_second() + (hatsu.drain_per_second() if hatsu else 0.0) \
		+ veil.drain_per_second() + (shu_drain if can_use else 0.0)
	aura.step(delta)
	aura.strain = move_toward(aura.strain, 0.0, delta * 0.7)
	_step_ren_fatigue(delta)
	_report_training(delta)
	_sense_traps(delta)


## Nodes open and held (Ten or Ren), not exhausted: advanced techniques work.
var techniques_available: bool:
	get: return (aura.mode == AuraState.Mode.TEN or aura.mode == AuraState.Mode.REN) and not aura.is_exhausted

## The user's own category.
var nen_type: int:
	get: return aura.stats.nen_type


## Makes `category`'s technique the one V uses. Cancels the previous one.
func select_hatsu(category: int) -> void:
	if hatsu and hatsu.category == category and is_instance_valid(hatsu):
		return
	if hatsu:
		if _hatsu_held:
			hatsu.release()
			_hatsu_held = false
		hatsu.cancel()
	hatsu_category = category
	hatsu = _technique(category)
	hatsu_changed.emit(hatsu)


## Makes `new_design` the user's own Hatsu (null clears it): its category's
## technique takes it, that technique is selected, and progress keeps it.
## With `persist` false the design is only worn for now (the builder's "Try
## it"): progress and the save file keep the one the user really has.
func apply_design(new_design: HatsuDesign, persist := true) -> void:
	if persist and progress:
		# A rewrite keeps what survives of each move's mastery (NenProgress.carry_mastery).
		var old_moves: Array = HatsuDesign.from_dict(progress.hatsu_design).moves if not progress.hatsu_design.is_empty() else []
		progress.carry_mastery(old_moves, new_design.moves if new_design else [])
	design = new_design
	if persist:
		progress.hatsu_design = new_design.to_dict() if new_design else {}
	_hand_out_design()
	if new_design:
		select_hatsu(new_design.category)
	var store := get_node_or_null(^"/root/Progress")
	if persist and store and store.data == progress:
		store.save_progress()
	design_changed.emit(new_design)


## Gives the design to its category's technique and takes it from the rest.
func _hand_out_design() -> void:
	# A composed design needs the composed technique in its category (and a
	# classic one the category's own script): swap whichever no longer fits.
	for category: int in _techniques.keys():
		var technique: HatsuTechnique = _techniques[category]
		if (technique.get_script().resource_path == COMPOSED_SCRIPT) == _composed_here(category):
			continue
		var was_selected := hatsu == technique
		if was_selected:
			if _hatsu_held:
				technique.release()
				_hatsu_held = false
			hatsu = null
		technique.cancel()
		technique.queue_free()
		_techniques.erase(category)
		if was_selected:
			hatsu = _technique(category)
			hatsu_changed.emit(hatsu)
	for category: int in _techniques:
		var technique: HatsuTechnique = _techniques[category]
		technique.design = design if design and design.category == category else null
		technique.on_design_changed()


## True if `category`'s technique should be the composed one (the user's
## own design is built from parts and lives in this category).
func _composed_here(category: int) -> bool:
	return design != null and design.category == category and design.is_composed()


## Changes the user's own type (debug / onboarding) and selects its technique.
func set_nen_type(new_type: int) -> void:
	aura.stats.nen_type = new_type as NenType.Type
	type_changed.emit(new_type)
	select_hatsu(new_type)


## Marks the type as known: water divination calls this when it shows it.
func reveal_type() -> void:
	if type_known:
		return
	type_known = true
	type_revealed.emit(nen_type)


## Input-independent Hatsu controls, for tests and scripted sequences.
## The hatsu input: the selected (last used) move.
func hatsu_press() -> void:
	_hatsu_down(-1)


func hatsu_release() -> void:
	if hatsu and _hatsu_held:
		_hatsu_held = false
		_held_cast = -1
		hatsu.release()


## Direct cast of move `index` of a composed Hatsu (keys 1..3, the pad's
## chord, AI and tests). Lets go of any other held Hatsu input first.
func hatsu_cast(index: int) -> void:
	_hatsu_down(index)


## The input of move `index` came up (only if it is the one held).
func hatsu_cast_release(index: int) -> void:
	if _hatsu_held and _held_cast == index:
		hatsu_release()


## True while move `index`'s own input (or, with -1, the hatsu input) is held.
func hatsu_input_held(index := -1) -> bool:
	return _hatsu_held and _held_cast == index


func _hatsu_down(index: int) -> void:
	if not knows(T.HATSU):
		refuse(T.HATSU)
		return
	if hatsu == null or not hatsu.available():
		return
	if _hatsu_held:
		if _held_cast == index:
			return
		hatsu_release()
	_hatsu_held = true
	_held_cast = index
	if index >= 0 and hatsu.has_method(&"cast_press"):
		hatsu.call(&"cast_press", index)
	else:
		hatsu.press()


func _step_hatsu(delta: float) -> void:
	if hatsu == null:
		return
	if _hatsu_held:
		if hatsu.available():
			hatsu.hold(delta)
		else:
			hatsu_release()
	hatsu.tick(delta)


func _technique(category: int) -> HatsuTechnique:
	if _techniques.has(category):
		return _techniques[category]
	var path: String = COMPOSED_SCRIPT if _composed_here(category) else HATSU_SCRIPTS[category]
	if not ResourceLoader.exists(path):
		return null
	var technique: HatsuTechnique = load(path).new()
	technique.player = _body as Player
	technique.nen = self
	technique.category = category
	technique.design = design if design and design.category == category else null
	technique.concealment = _concealment_sent
	_body.add_child(technique)
	_techniques[category] = technique
	if _concealment_sent > 0.0:
		technique.on_concealment_changed()
	return technique


# --- Ken / In / Shu --------------------------------------------------------------

## Starts or ends Ken from code (tests, AI, trials). Returns true if Ken is
## held afterwards. Not gated: callers check knows(T.KEN) themselves.
func set_ken(on: bool) -> bool:
	if on:
		return aura.begin_ken()
	aura.end_ken()
	return false


## Holds or lets go of In from code. Not gated (see set_ken).
func set_in(on: bool) -> void:
	if on and not techniques_available:
		on = false
	if on == veil.held:
		return
	veil.held = on
	in_changed.emit(on)


## Sets the Ryu split from code (AI, tests, the HUD's own reset) and tells
## listeners. Not gated (see set_ken).
func set_ryu_bias(value: float) -> void:
	var before := flow.target_bias
	flow.set_bias(value)
	if not is_equal_approx(before, flow.target_bias):
		ryu_bias_changed.emit(flow.target_bias)


## One snap point of the Ryu split toward offence (+1) or defence (-1), as
## the input does: refused while Ryu is unknown.
func step_ryu_bias(direction: int) -> void:
	if not _allowed(T.RYU):
		return
	var before := flow.target_bias
	flow.step_bias(direction)
	if not is_equal_approx(before, flow.target_bias):
		ryu_bias_changed.emit(flow.target_bias)


func set_shu(on: bool) -> void:
	if on == shu_on:
		return
	shu_on = on
	shu_changed.emit(on)


func _step_in(delta: float, can_use: bool) -> void:
	var was := veil.held
	var push := aura.ren_power if aura.mode == AuraState.Mode.REN else 0.0
	if ken_active:
		push = maxf(push, 0.45)
	var moving := 0.0
	if _body:
		moving = clampf((Vector2(_body.velocity.x, _body.velocity.z).length() - 2.0) / 5.0, 0.0, 1.0)
	veil.step(delta, can_use, push, moving)
	if was and not veil.held:
		in_changed.emit(false)
	# Hand the concealment to every Hatsu technique when it moves enough.
	var c := veil.strength
	if absf(c - _concealment_sent) > 0.01 or (c == 0.0 and _concealment_sent != 0.0):
		_concealment_sent = c
		for category: int in _techniques:
			var technique: HatsuTechnique = _techniques[category]
			if is_instance_valid(technique):
				technique.concealment = c
				technique.on_concealment_changed()


## Ken, In and Shu from input. Returns the actions the modifier forms took
## over this frame (so the plain principles don't also fire).
func _read_advanced_input() -> Dictionary:
	var taken := {}
	var guard := Input.is_action_pressed("guard")
	var guard_down := Input.is_action_just_pressed("guard")
	var ren_down := Input.is_action_just_pressed("ren")

	# Ken: its key, or guard and Ren held together (the second one pressed starts it).
	var ken_key := Input.is_action_just_pressed("ken")
	var ken_combo := knows(T.KEN) and guard and Input.is_action_pressed("ren") and (ren_down or guard_down)
	if ken_key and not _allowed(T.KEN):
		ken_key = false
	if aura.ken and (ken_key or (ren_down and not guard)):
		aura.end_ken()
		_ren_latch = true
		taken["ren"] = true
	elif not aura.ken and (ken_key or ken_combo):
		if aura.begin_ken():
			_ren_latch = true
		taken["ren"] = true
	if aura.ken:
		taken["ren"] = true

	# In: its key, or guard + Zetsu.
	var in_key := Input.is_action_just_pressed("in")
	var in_combo := knows(T.IN) and guard and Input.is_action_just_pressed("zetsu")
	if in_key and not _allowed(T.IN):
		in_key = false
	if in_key or in_combo:
		set_in(not veil.held and techniques_available)
		if in_combo:
			taken["zetsu"] = true

	# Shu: its key, or guard + Ten.
	var shu_key := Input.is_action_just_pressed("shu")
	var shu_combo := knows(T.SHU) and guard and Input.is_action_just_pressed("ten_toggle")
	if shu_key and not _allowed(T.SHU):
		shu_key = false
	if shu_key or shu_combo:
		set_shu(not shu_on)
		if shu_combo:
			taken["ten_toggle"] = true
	return taken


## Aura density of a body region (1 = steady Ten). See AuraFlow.density().
func density(region: int) -> float:
	return flow.density(region)


## Multiplier for pushing and striking force.
var strength_multiplier: float:
	get: return aura.physical_multiplier * aura.physical_multiplier * (hatsu.strength_multiplier() if hatsu else 1.0)

## Multiplier for jump height.
var jump_multiplier: float:
	get: return sqrt(aura.physical_multiplier) * (hatsu.jump_multiplier() if hatsu else 1.0)

## Multiplier for movement speed. Exhaustion leaves the body sluggish.
var speed_multiplier: float:
	get:
		var boost := 1.0 + (aura.physical_multiplier - 1.0) * 0.15
		return boost * (0.7 if aura.is_exhausted else 1.0) * (hatsu.speed_multiplier() if hatsu else 1.0)


func _read_input() -> void:
	# Closed nodes: nothing to control yet.
	if not progress.awakened:
		return
	# Nen effects on this body (NenEffects): sealed, the nodes are forced shut
	# and nothing opens them; held (stunned, bound, taken over), no Hatsu.
	var effects := NenEffects.find(_body)
	if effects and effects.has(&"seal"):
		flow.en_held = false
		flow.ko_held = false
		flow.gyo = false
		return
	# Stunned: a composed Hatsu keeps the press in its buffer (it starts if
	# the body is free again in time); a classic one just doesn't hear it.
	var composed: bool = hatsu != null and is_instance_valid(hatsu) and hatsu.has_method(&"cast_press")
	if effects and not effects.can_act() and Input.is_action_just_pressed("hatsu") and not composed:
		return
	var taken := _read_advanced_input()
	if Input.is_action_just_pressed("zetsu") and not taken.has("zetsu") and _allowed(T.ZETSU):
		aura.set_mode(_open_mode() if aura.mode == AuraState.Mode.ZETSU else AuraState.Mode.ZETSU)
	if Input.is_action_just_pressed("ten_toggle") and not taken.has("ten_toggle") and _allowed(T.TEN):
		match aura.mode:
			AuraState.Mode.TEN: aura.set_mode(AuraState.Mode.LEAK)
			AuraState.Mode.LEAK: aura.set_mode(AuraState.Mode.TEN)

	# With a composed Hatsu selected, 1-3 cast its moves directly (see the
	# header); 4-6 still switch category in free training, and 1-6 do with
	# a classic technique.
	for i in NenType.LIST_ORDER.size():
		var action := "hatsu_select_%d" % (i + 1)
		if composed and i < HatsuParts.MAX_MOVES:
			if Input.is_action_just_pressed(action) and i < hatsu.call(&"move_count"):
				hatsu_cast(i)
			elif Input.is_action_just_released(action):
				hatsu_cast_release(i)
			continue
		if Input.is_action_just_pressed(action) and _allowed(T.HATSU):
			select_hatsu(NenType.LIST_ORDER[i])
	# Debug type switch: free training only.
	if Input.is_action_just_pressed("nen_type_cycle") and progress.sandbox:
		var index := NenType.LIST_ORDER.find(nen_type)
		set_nen_type(NenType.LIST_ORDER[(index + 1) % NenType.LIST_ORDER.size()])
		reveal_type()
	_read_hatsu_input()

	# Ryu split: guard + Gyo / En (the d-pad on a pad) or guard + wheel.
	var split := Input.is_action_pressed("guard") and knows(T.RYU)
	var steps := _bias_steps
	_bias_steps = 0
	var gyo_down := Input.is_action_just_pressed("gyo")
	var en_down := Input.is_action_just_pressed("en")
	if split and gyo_down:
		steps += 1
		gyo_down = false
	if split and en_down:
		steps -= 1
		en_down = false
		_en_by_guard = true
	if not Input.is_action_pressed("en"):
		_en_by_guard = false
	if steps != 0:
		step_ryu_bias(signi(steps))
	if gyo_down and _allowed(T.GYO):
		flow.gyo = not flow.gyo
	if en_down:
		_allowed(T.EN)
	if Input.is_action_just_pressed("ko"):
		_allowed(T.KO)
	flow.en_held = Input.is_action_pressed("en") and knows(T.EN) and not _en_by_guard
	flow.ko_held = Input.is_action_pressed("ko") and knows(T.KO)

	var ren := Input.get_action_strength("ren")
	if Input.is_action_just_pressed("ren") and not taken.has("ren"):
		_allowed(T.REN)
	if not knows(T.REN):
		ren = 0.0
	if _ren_latch:
		# Ren that just started or ended Ken counts once it is let go.
		if ren <= 0.05:
			_ren_latch = false
		ren = 0.0
	if aura.ken:
		return
	if ren > 0.05 and aura.mode != AuraState.Mode.REN:
		aura.set_mode(AuraState.Mode.REN)
	if aura.mode == AuraState.Mode.REN:
		if ren > 0.05:
			# A long-held Ren tires: the push sags (see the header).
			aura.ren_drive = ren * (1.0 - REN_FATIGUE_SAG * ren_fatigue)
		else:
			aura.set_mode(AuraState.Mode.TEN)


## The hatsu input and the pad's modifier chord (see the header).
func _read_hatsu_input() -> void:
	var delta := get_physics_process_delta_time()
	# Face buttons pressed with the modifier: cast (or let go of) their move.
	var casts := _pad_casts.duplicate()
	_pad_casts.clear()
	for entry: Array in casts:
		var index: int = entry[0]
		if entry[1]:
			if hatsu and is_instance_valid(hatsu) and hatsu.has_method(&"cast_press") and index < int(hatsu.call(&"move_count")):
				hatsu_cast(index)
		else:
			hatsu_cast_release(index)
	if hatsu_pad_modifier:
		if not _pad_modifier_applies():
			hatsu_pad_modifier = false
			return
		_pad_mod_for += delta
		if Input.is_action_just_released("hatsu") or not Input.is_action_pressed("hatsu"):
			hatsu_pad_modifier = false
			if hatsu_input_held(-1):
				hatsu_release() # The held last move (PAD_HOLD) ends.
			elif not _pad_mod_used and _pad_mod_for < PAD_HOLD:
				# A tap alone: the last move, at once.
				hatsu_press()
				hatsu_release()
			return
		if not _pad_mod_used and _pad_mod_for >= PAD_HOLD and not _hatsu_held:
			# Held with no face button: the last move, held (a charge).
			_pad_mod_used = true
			hatsu_press()
		return
	if Input.is_action_just_pressed("hatsu"):
		hatsu_press()
	elif Input.is_action_just_released("hatsu"):
		if hatsu_input_held(-1):
			hatsu_release()


## En's look for traps (see the header): other users' trap carriers within
## the sphere. A new one pings quietly.
func _sense_traps(delta: float) -> void:
	_en_trap_clock -= delta
	if _en_trap_clock > 0.0:
		return
	_en_trap_clock = EN_TRAP_EVERY
	var found := PackedVector3Array()
	var radius := flow.en_radius
	if radius > 0.5 and _body and _body.is_inside_tree():
		var centre := _body.global_position + Vector3.UP
		for node in _body.get_tree().get_nodes_in_group(HatsuCarrier.TRAP_GROUP):
			var c := node as HatsuCarrier
			if c == null or c.player == _body:
				continue
			for point in c.trap_points():
				if point.distance_to(centre) <= radius:
					found.append(point)
	if found.size() == en_traps.size():
		en_traps = found
		return
	var more := found.size() > en_traps.size()
	en_traps = found
	en_traps_changed.emit(found.size())
	if more and _body is Player and not (_body as Player).remote:
		NenSfx.play(&"en_ping_nen", _body, -4.0, 0.8)


# --- Progression ----------------------------------------------------------------

## True if this user has learned `technique` (NenProgress.Technique).
func knows(technique: int) -> bool:
	return progress.is_unlocked(technique)


## 0..1 skill with `technique` (1 in free training).
func skill(technique: int) -> float:
	return progress.skill(technique)


## Signals a refused technique (the HUD shows a small "not learned" flicker).
func refuse(technique: int) -> void:
	technique_refused.emit(technique)


func _allowed(technique: int) -> bool:
	if knows(technique):
		return true
	refuse(technique)
	return false


## The mode an open body rests in: Ten once learned, otherwise leaking.
func _open_mode() -> AuraState.Mode:
	return AuraState.Mode.TEN if knows(T.TEN) else AuraState.Mode.LEAK


## Uses `data` from now on: live stats, gates and mode follow it.
func set_progress(data: NenProgress) -> void:
	if progress == data:
		return
	if progress:
		progress.technique_unlocked.disconnect(_on_technique_unlocked)
		progress.proficiency_changed.disconnect(_on_proficiency_changed)
		progress.quality_grew.disconnect(_on_quality_grew)
		progress.awakened_changed.disconnect(_on_awakened_changed)
		if progress.move_milestone.is_connected(_on_move_milestone):
			progress.move_milestone.disconnect(_on_move_milestone)
	progress = data
	var saved := HatsuDesign.from_dict(data.hatsu_design) if not data.hatsu_design.is_empty() else null
	if saved != design:
		design = saved
		_hand_out_design()
		design_changed.emit.call_deferred(saved)
	progress.technique_unlocked.connect(_on_technique_unlocked)
	progress.proficiency_changed.connect(_on_proficiency_changed)
	progress.quality_grew.connect(_on_quality_grew)
	progress.awakened_changed.connect(_on_awakened_changed)
	progress.move_milestone.connect(_on_move_milestone)
	_recompute_stats()
	aura.reserve = aura.stats.reserve_max
	_apply_gates(true)
	progress_changed.emit(progress)


## Copies the stats derived from progress into the live (shared) NenStats.
func _recompute_stats() -> void:
	_stats_dirty = false
	aura.stats.assign(progress.derive_stats(_base_stats))
	aura.reserve = minf(aura.reserve, aura.stats.reserve_max)
	stats_changed.emit()


## Drops whatever the user can't do and puts the body in a mode it can hold.
## `settle` also moves an open body into Ten once Ten is known (a new
## apprenticeship, an awakening, learning Ten).
func _apply_gates(settle: bool) -> void:
	var mode := aura.mode
	flow.ryu_enabled = knows(T.RYU)
	if not knows(T.RYU) and flow.target_bias != 0.0:
		set_ryu_bias(0.0)
	if not knows(T.KEN):
		aura.end_ken()
	if not knows(T.IN):
		set_in(false)
	if not knows(T.SHU):
		set_shu(false)
	if not knows(T.GYO):
		flow.gyo = false
	if not knows(T.EN):
		flow.en_held = false
	if not knows(T.KO):
		flow.ko_held = false
	# An apprentice gathers Ko in the fist; once learned it gathers at the
	# core and goes into whichever limb strikes (PlayerCombat).
	flow.ko_gather_region = AuraFlow.Region.TORSO if knows(T.KO) else AuraFlow.Region.RIGHT_ARM
	if not progress.awakened:
		aura.rest_mode = AuraState.Mode.DORMANT
		aura.force_mode(AuraState.Mode.DORMANT)
		flow.gyo = false
		flow.en_held = false
		flow.ko_held = false
		if _hatsu_held:
			hatsu_release()
		return
	aura.rest_mode = _open_mode()
	if aura.is_exhausted:
		return
	var wrong := mode == AuraState.Mode.DORMANT \
		or (mode == AuraState.Mode.TEN and not knows(T.TEN)) \
		or (mode == AuraState.Mode.REN and not knows(T.REN)) \
		or (mode == AuraState.Mode.ZETSU and not knows(T.ZETSU))
	if wrong or (settle and mode == AuraState.Mode.LEAK and knows(T.TEN)):
		aura.force_mode(_open_mode())


func _on_technique_unlocked(technique: int) -> void:
	_recompute_stats()
	_apply_gates(technique == T.TEN)


func _on_proficiency_changed(_technique: int, _value: float) -> void:
	_stats_dirty = true


func _on_quality_grew(_quality: int, _value: float) -> void:
	_stats_dirty = true


func _on_awakened_changed(is_awake: bool) -> void:
	_recompute_stats()
	if is_awake:
		aura.reserve = aura.stats.reserve_max * maxf(aura.reserve_ratio, 0.6)
	_apply_gates(true)
	if is_awake and not progress.sandbox:
		awakened.emit(progress.awakening)


## Creates the progression UI once, under the root: the toasts and unlock
## moments, and the training journal.
func _spawn_progress_ui() -> void:
	if not _body or not _body.is_in_group("player"):
		return
	var root := get_tree().root
	if not root.has_node(^"NenProgressUi"):
		var ui := ProgressUi.new()
		ui.name = "NenProgressUi"
		root.add_child(ui)
	if not root.has_node(^"NenJournal"):
		var journal := Journal.new()
		journal.name = "NenJournal"
		root.add_child(journal)
	if not root.has_node(^"RyuSplitRead"):
		var read := RyuSplitRead.new()
		read.name = "RyuSplitRead"
		root.add_child(read)
	# What the player reads of a target (agent B's TargetRead), present for
	# any fight, not only once a sparring partner has spawned.
	TargetRead.ensure(get_tree())
	# Free training's Hatsu range (F3); it refuses itself outside the sandbox.
	HatsuRange.ensure(get_tree())


# --- Training: what gameplay teaches --------------------------------------------

func _bind_combat() -> void:
	var player := _body as Player
	if player == null:
		_combat_bound = true
		return
	if player.combat == null:
		return
	_combat_bound = true
	player.combat.struck.connect(_on_struck)
	player.combat.hurt.connect(_on_hurt)
	# Throwing a strike pushes aura into the fist: it shows through In.
	player.combat.strike_started.connect(func(_move: StrikeMove) -> void: veil.disturb(0.3))


func _on_ko_spent(charge: float) -> void:
	aura.spend(aura.stats.ko_strike_cost * charge)
	_ko_spent_frame = Engine.get_physics_frames()
	_ko_spent_charge = charge


## A strike of ours landed. Ko hits train Ko; a Ryu strike that arrived with
## the aura already in the fist, on a spot the defender left thin, trains Ryu.
func _on_struck(_target: Object, result: DamageModel.Result) -> void:
	if result == null or progress.sandbox:
		return
	if _ko_spent_frame == Engine.get_physics_frames() and _ko_spent_charge > 0.0:
		var full := _ko_spent_charge / maxf(flow.ko_limit, 0.01)
		progress.train(T.KO, Q.CONTROL, full, 1.5)
		return
	if not knows(T.RYU):
		return
	# How much of what this user's Ryu could have put in the fist had arrived
	# when it landed: a patient, well-timed strike reaches it, a rushed one not.
	var requested := flow.stats.ryu_max_focus
	var combat := (_body as Player).combat if _body is Player else null
	if combat and combat.seq.current:
		requested = minf(combat.seq.current.ryu, flow.stats.ryu_max_focus)
	var region := AuraFlow.Region.RIGHT_ARM
	if combat and combat.seq.current:
		region = combat.seq.current.region
	var arrival := _ryu_arrival(region, result.attacker_density, requested)
	var focus := 0.55 + 0.45 * arrival
	var accuracy := 1.0
	match result.verdict:
		DamageModel.Verdict.WEAK_SPOT: accuracy = 1.0
		DamageModel.Verdict.REINFORCED: accuracy = 0.5
		_: accuracy = 0.85
	progress.train(T.RYU, Q.CONTROL, focus * accuracy, 2.0)
	# Leaning into offence and finding the spot they left thin: the split
	# read and used, the heart of Ryu.
	var lean := flow.bias_applied
	if lean > 0.1 and result.verdict == DamageModel.Verdict.WEAK_SPOT:
		progress.train(T.RYU, Q.CONTROL, 0.6 + 0.4 * lean / maxf(flow.bias_limit, 0.01), 1.5)


## 0..1: how much of a Ryu shift of `amount` into `region` had arrived, given
## the region's `density` now (1 = none of it, at the current intensity).
func _ryu_arrival(region: int, density: float, amount: float) -> float:
	var base: float = AuraFlow.BASE_SHARE.get(region, 0.09)
	var potential := (base * (1.0 - amount) + amount) / base
	var ten := maxf(aura.intensity, 0.2)
	return clampf((density / ten - 1.0) / maxf(potential - 1.0, 0.01), 0.0, 1.0)


## A blow landed on us. It strains the shroud; one caught on a guard that the
## aura had already reached trains Ryu.
func _on_hurt(result: DamageModel.Result) -> void:
	if result == null:
		return
	aura.strain = maxf(aura.strain, clampf(0.4 + result.damage / 30.0, 0.0, 1.0))
	# Every blow Ken takes costs some of its endurance; any blow flares In.
	if ken_active:
		aura.ken_time += 0.25 + result.damage * 0.05
	veil.disturb(0.55)
	if result.blocked and not progress.sandbox:
		var ten := maxf(aura.intensity, 0.2)
		progress.train(T.RYU, Q.CONTROL, clampf((result.defender_density / ten - 1.0) / 2.5, 0.0, 1.0), 1.0)
	# A blow taken while leaning into defence: the split held where it was hit.
	var lean := flow.bias_applied
	if lean < -0.1 and not progress.sandbox and not result.has_meta(&"evaded") \
			and (result.blocked or result.region == AuraFlow.Region.TORSO or result.region == AuraFlow.Region.HEAD):
		progress.train(T.RYU, Q.CONTROL, 0.55 + 0.45 * -lean / maxf(flow.bias_limit, 0.01), 1.0)


## GyoVision: hidden aura is being read this frame. `strength` 0..1 is how
## much of it shows, `difficulty` 0..1 how hard it is to read (distance).
func report_gyo_reading(strength: float, difficulty: float) -> void:
	_gyo_reading = maxf(_gyo_reading, strength)
	_gyo_reading_strain = maxf(_gyo_reading_strain, difficulty)


## HeldObjectHands: a coated object struck or was thrown. `strength` 0..1 is
## how hard it was used; the coat holding up under it is the practice.
func report_shu_use(strength: float) -> void:
	_shu_trained = maxf(_shu_trained, 0.3 * clampf(strength, 0.0, 1.0))


## EnSense: something new was felt.
func report_en_contact(_node: Node3D) -> void:
	if progress.sandbox or flow.en_radius <= 0.0:
		return
	progress.train(T.EN, Q.CONTROL, flow.en_radius / maxf(aura.stats.en_max_radius, 0.1), 0.4)


## Observes what the body is doing and reports the strain to progress. Every
## side of one effort trains, but the body tires once, from the hardest.
func _report_training(delta: float) -> void:
	var gyo_reading := _gyo_reading
	var gyo_strain := _gyo_reading_strain
	_gyo_reading = 0.0
	_gyo_reading_strain = 0.0
	if progress.sandbox or not progress.awakened:
		return
	var p := progress
	var mode := aura.mode
	var held := (mode == AuraState.Mode.TEN or mode == AuraState.Mode.REN) and not aura.is_exhausted
	var effort := 0.0
	_exhaust_debt = maxf(0.0, _exhaust_debt - delta)

	if ken_active and held:
		# Ken: holding at the limit of endurance trains the reserve and the
		# output that keeps it up.
		var hold := 0.4 + 0.6 * aura.ken_fatigue
		p.train(T.KEN, Q.QUANTITY, hold, delta, false)
		p.train(-1, Q.OUTPUT, hold * 0.85, delta, false)
		effort = maxf(effort, hold)
		_ren_held_for = 0.0
	elif mode == AuraState.Mode.REN and held:
		_ren_held_for += delta
		var push := aura.ren_power
		p.train(T.REN, Q.OUTPUT, push, delta, false)
		if _ren_held_for > 2.5:
			p.train(T.KEN, -1, push, delta, false)
		effort = maxf(effort, push)
	else:
		_ren_held_for = 0.0
	if held:
		var shroud := aura.shroud_strain
		p.train(T.TEN, -1, shroud, delta, false)
		effort = maxf(effort, shroud * 0.8)
	# Running the reserve down near empty.
	if aura.net_flow < 0.0 and mode != AuraState.Mode.ZETSU:
		var drained := 1.0 - aura.reserve_ratio
		p.train(-1, Q.QUANTITY, drained, delta, false)
		effort = maxf(effort, drained)

	if held and gyo_reading > 0.05 and flow.gyo:
		var read := clampf(0.55 + 0.45 * gyo_strain, 0.0, 1.0) * smoothstep(0.0, 0.4, gyo_reading)
		p.train(T.GYO, Q.CONTROL, read, delta, false)
		effort = maxf(effort, read * 0.7)
	if held and flow.en_radius > 0.3:
		var reach := flow.en_radius / maxf(aura.stats.en_max_radius, 0.1)
		var en := reach * (1.0 if en_contacts > 0 else 0.75)
		p.train(T.EN, Q.CONTROL, en, delta, false)
		effort = maxf(effort, en)
	# Raising a guard is a Ryu shift: the faster the aura reaches the forearm,
	# the harder the practice. Only the shift trains, not holding it.
	var combat := (_body as Player).combat if _body is Player else null
	if held and combat and combat.guarding and not combat.striking and knows(T.RYU):
		_guard_for += delta
		if _guard_for < 1.2:
			var lead := 0.55 * flow.stats.ryu_max_focus
			var arrival := _ryu_arrival(PlayerCombat.GUARD_REGION, flow.density(PlayerCombat.GUARD_REGION), lead)
			var shift := 0.45 + 0.5 * arrival * (1.0 - _guard_for / 1.2)
			p.train(T.RYU, Q.CONTROL, shift, delta, false)
			effort = maxf(effort, shift)
	else:
		_guard_for = 0.0
	if held and flow.ko_charge > 0.05:
		effort = maxf(effort, flow.ko_charge * 0.6)
	# In: a deep, settled hold trains; hiding something that works trains more.
	if held and veil.held:
		var busy := ken_active or flow.en_radius > 0.3 or (hatsu != null and is_instance_valid(hatsu) and hatsu.is_active())
		var depth := 0.35 + 0.45 * veil.settle + (0.2 if busy else 0.0)
		p.train(T.IN, Q.CONTROL, depth, delta, false)
		effort = maxf(effort, depth * 0.8)
	# Shu: keeping an object coated; using it hard trains more (report_shu_use).
	if held and shu_coat > 0.05:
		var coat := 0.4 + 0.3 * shu_coat + _shu_trained
		p.train(T.SHU, Q.CONTROL, coat, delta, false)
		effort = maxf(effort, coat * 0.8)
	_shu_trained = maxf(0.0, _shu_trained - delta * 0.5)
	if hatsu and is_instance_valid(hatsu) and hatsu.is_active():
		p.train(T.HATSU, Q.OUTPUT, 0.75, delta, false)
		effort = maxf(effort, 0.75)

	if mode == AuraState.Mode.ZETSU:
		var still := _body == null or Vector2(_body.velocity.x, _body.velocity.z).length() < 0.6
		if aura.is_exhausted:
			# Nodes slammed shut: the body recovers, nothing is practised.
			p.rest(delta, 0.5)
		else:
			# Meditation: rest deeply; recovering from exhaustion builds the reserve.
			p.rest(delta, 1.0 if still else 0.4)
			var recovering := 1.0 - aura.reserve_ratio
			if _exhaust_debt > 0.0:
				recovering = maxf(recovering, 0.9)
			p.train(T.ZETSU, Q.QUANTITY, recovering, delta)
			if aura.reserve_ratio > 0.97:
				_exhaust_debt = 0.0
	elif effort > 0.0:
		p.tire(effort, delta)
	if effort < NenProgress.STRAIN_FLOOR and mode != AuraState.Mode.ZETSU:
		p.rest(delta, 0.1)


# --- Hatsu move mastery (round 3) ---------------------------------------------------

## A move of the user's own Hatsu reached something that mattered (reported by
## ComposedHatsu): `strain` 0..1 how much (pressure, the limit), `seconds` how
## long. Trains the move's mastery and Hatsu itself, and tires the body once.
func report_hatsu_move(move: Dictionary, strain: float, seconds: float) -> void:
	if progress == null or not progress.awakened:
		return
	progress.train_move(move, strain, seconds)
	if progress.sandbox:
		return # Free training refines moves but teaches and tires nothing else.
	progress.train(T.HATSU, Q.OUTPUT, strain, seconds, false)
	progress.tire(strain, seconds * 0.5)


## A move crossed a mastery milestone: a growth slip (ProgressToast, the
## same as a technique's) and the technique's own refinement moment.
func _on_move_milestone(key: String, milestone: int) -> void:
	var move := {}
	if design:
		for m in design.moves:
			if NenProgress.move_key(m) == key:
				move = m
	if move.is_empty():
		return
	var name := HatsuParts.move_name(move)
	var line := HatsuParts.milestone_line(move, milestone)
	var title := "%s %s" % [name, line.trim_suffix(" now").trim_suffix(": mastered")]
	if title.length() > 28:
		title = name
	var toast := get_tree().root.get_node_or_null(^"NenProgressUi/Toasts") if is_inside_tree() else null
	if toast and toast.has_method(&"notify"):
		toast.call(&"notify", "hatsu_move_" + key, "発", title, HatsuParts.MASTERY_GRADES[milestone],
			progress.move_mastery(move))
	if hatsu and is_instance_valid(hatsu) and hatsu.has_method(&"on_move_refined"):
		hatsu.call(&"on_move_refined", move, milestone)


func _on_ren_burst(strength: float) -> void:
	ren_burst.emit(strength)
	try_flare()
	var shape := SphereShape3D.new()
	shape.radius = burst_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, _body.global_position + Vector3.UP)
	query.exclude = [_body.get_rid()]
	var centre := _body.global_position
	for hit in _body.get_world_3d().direct_space_state.intersect_shape(query, 32):
		var rigid := hit.collider as RigidBody3D
		if rigid == null:
			continue
		var offset := rigid.global_position - centre
		var falloff := 1.0 - clampf(offset.length() / burst_radius, 0.0, 1.0)
		var direction := (Vector3(offset.x, 0.0, offset.z).normalized() + Vector3.UP * 0.35).normalized()
		rigid.apply_central_impulse(direction * burst_impulse * strength * falloff * falloff)


# --- Ren in battle ------------------------------------------------------------------

func _step_ren_fatigue(delta: float) -> void:
	if aura.mode == AuraState.Mode.REN and not aura.ken:
		_ren_streak += delta
	else:
		_ren_streak = maxf(0.0, _ren_streak - delta * 2.0)
	var want := smoothstep(REN_FATIGUE_START, REN_FATIGUE_FULL, _ren_streak)
	ren_fatigue = move_toward(ren_fatigue, want, delta * (0.5 if want > ren_fatigue else 0.25))


## True if a flare could go off now (cooldown over, enough AP, nodes open).
func flare_ready() -> bool:
	return _clock >= flare_ready_at and techniques_available and aura.reserve >= FLARE_COST


## Seconds until the next flare (0 when ready).
var flare_cooldown_left: float:
	get: return maxf(0.0, flare_ready_at - _clock)


## How hard this body's Ren flare bursts (0.3..1.3): the Ren output it has
## trained (ren_ceiling), Ren skill, and how full the reserve is.
func flare_power() -> float:
	var output := clampf((aura.stats.ren_ceiling - 1.0) / 2.5, 0.35, 1.3)
	var know := lerpf(0.6, 1.0, skill(T.REN))
	return output * know * lerpf(0.7, 1.0, aura.reserve_ratio)


## The fighters a flare would reach and how hard: [[node, strength], ...]
## (strength falls off with distance inside FLARE_RADIUS). Pure on the
## scene, so tests can ask without firing one.
func flare_targets(power: float) -> Array:
	var out: Array = []
	if _body == null or not _body.is_inside_tree():
		return out
	var seen := {}
	for group: StringName in FLARE_GROUPS:
		for node in _body.get_tree().get_nodes_in_group(group):
			var body := node as Node3D
			if body == null or body == _body or seen.has(body):
				continue
			seen[body] = true
			var d := Vector2(body.global_position.x - _body.global_position.x,
				body.global_position.z - _body.global_position.z).length()
			if d > FLARE_RADIUS or absf(body.global_position.y - _body.global_position.y) > 2.0:
				continue
			var falloff := 1.0 - 0.6 * pow(d / FLARE_RADIUS, 2.0)
			out.append([body, power * falloff])
	return out


## Someone to burst at: a fighter within FLARE_ENGAGE.
func _fighter_near() -> bool:
	if _body == null or not _body.is_inside_tree():
		return false
	for group: StringName in FLARE_GROUPS:
		for node in _body.get_tree().get_nodes_in_group(group):
			var body := node as Node3D
			if body and body != _body and body.global_position.distance_to(_body.global_position) <= FLARE_ENGAGE:
				return true
	return false


## The Ren flare (see the header). Called as Ren is raised; does nothing on
## a puppet, inside the cooldown, without the AP, or with nobody near.
## Returns how many fighters it shoved (-1 if it didn't go off).
func try_flare() -> int:
	var player := _body as Player
	if player == null or player.remote or not flare_ready() or not _fighter_near():
		return -1
	var power := flare_power()
	aura.spend(FLARE_COST)
	flare_ready_at = _clock + FLARE_COOLDOWN
	var shoved := 0
	for pair: Array in flare_targets(power):
		var target: Node3D = pair[0]
		var strength: float = pair[1]
		if target is Player and (target as Player).remote:
			if PlayerCombat.remote_flare_hook.is_valid():
				PlayerCombat.remote_flare_hook.call(target, strength)
				shoved += 1
		elif target.has_method(&"on_ren_flare"):
			target.call(&"on_ren_flare", _body, strength)
			shoved += 1
	if PlayerCombat.remote_flare_hook.is_valid():
		PlayerCombat.remote_flare_hook.call(null, power) # Others see the burst on our puppet.
	FeelFx.ren_flare(_body.get_tree().current_scene, _body.global_position, power, FLARE_RADIUS)
	NenSfx.play(&"ren_flare", _body, NenSfx.strength_db(clampf(power, 0.0, 1.0), 6.0), 1.05 - 0.12 * clampf(power, 0.0, 1.0))
	ren_flare.emit(power, shoved)
	return shoved


## What Ren is doing for this body right now, for the HUD: strikes (how
## much harder a strike lands than at Ten, from the striking arm's density
## and Ren's strength), body (how much less a blow on the torso does),
## ap (AP per second it costs, net), on (Ren held). Computed from the live
## densities, not a table, so Ryu, Ko and fatigue show in it.
func ren_effect() -> Dictionary:
	var on := aura.mode == AuraState.Mode.REN
	var I := maxf(aura.intensity, 0.05)
	var arm := flow.density(AuraFlow.Region.RIGHT_ARM)
	var torso := flow.density(AuraFlow.Region.TORSO)
	var at_ten_arm := arm / I
	var at_ten_torso := torso / I
	var strike := DamageModel.multiplier(arm, 1.0, strength_multiplier) \
		/ maxf(DamageModel.multiplier(at_ten_arm, 1.0, 1.0), 0.001)
	var body := DamageModel.multiplier(1.0, at_ten_torso) / maxf(DamageModel.multiplier(1.0, torso), 0.001)
	return {"on": on, "strikes": strike, "body": body, "ap": -aura.net_flow, "fatigue": ren_fatigue,
		"flare_in": flare_cooldown_left}
