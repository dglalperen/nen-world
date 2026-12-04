class_name NenEffects
extends Node
## Lasting Nen effects on one body: bound, slowed, stunned, marked, drained,
## nodes sealed, compelled, shielded... Any target can carry one (training
## dummies, the sparring partner, the player, loose props); it lives as a
## child named "NenEffects" and is made on demand by NenEffects.of(node).
##
## Targets read it to behave accordingly (a bound dummy can't swing, a slowed
## partner steps short, a sealed player can't leave Zetsu); the effect
## visuals (strands, crackle, sigil...) hang off it too.
##
## CONTRACT (main agent). The effects agent implements it; targets call only
## what is declared here.
##
## Rules:
## - Stacking: applying an effect that is already on keeps the stronger
##   strength and the longer time left (never shortens or weakens it).
## - Marks are kept per source (several users can mark the same body); the
##   strongest is also in `active`.
## - Seal forces the body's own AuraState into Zetsu while it lasts and gives
##   the mode it had back when it ends (unless it ran dry meanwhile).
## - Drain moves aura from this body's reserve into the source's, DRAIN_RATE
##   AP per second at strength 1 (DRAIN_YIELD of it arrives).
## - Compel: a puppet carrier steers the body with set_compel() every frame;
##   the body moves at compel_velocity() and its own legs count for less.
## - Loose props (RigidBody3D): bind holds them still, slow drags them,
##   compel drives them.
## - Everything is stepped in step(delta) (its own _physics_process), so it
##   follows game time, and is cleaned up when the body is freed.

signal applied(effect: StringName, strength: float)
signal ended(effect: StringName)

## Multiplayer hooks (set by scripts/net/net_hatsu.gd, unset offline).
## Mirror: `func(effects: NenEffects, effect: StringName, entry: Dictionary)`
## after an effect starts or strengthens, and with an empty entry when it is
## cleared, so other machines show it on this body's puppet.
static var net_mirror_hook: Callable
## Steering a body another machine owns: `func(effects, direction, strength,
## source, hold) -> bool`; true takes the set_compel() call over.
static var net_compel_hook: Callable

## Effect ids that last (the rest of HatsuParts.EFFECTS are one-offs).
const LASTING: Array[StringName] = [&"shield", &"compel", &"mark", &"bind", &"seal", &"slow", &"stun", &"drain"]
## Bind and compel at or above this hold the body completely (it can't act).
const FULL_HOLD := 0.6
## Slow at strength 1 leaves this share of the body's speed.
const SLOW_FLOOR := 0.25
## A stunned body still sways and stumbles a little.
const STUN_SPEED := 0.1
## Defence multiplier gained per unit of shield strength.
const SHIELD_GAIN := 1.5
## m/s a fully compelled body is walked at.
const COMPEL_SPEED := 3.4
## AP per second taken at drain strength 1, and the share that arrives.
const DRAIN_RATE := 14.0
const DRAIN_YIELD := 0.8

const VISUALS := {
	&"bind": preload("res://scripts/hatsu/compose/effects/bind_visual.gd"),
	&"slow": preload("res://scripts/hatsu/compose/effects/slow_visual.gd"),
	&"stun": preload("res://scripts/hatsu/compose/effects/stun_visual.gd"),
	&"seal": preload("res://scripts/hatsu/compose/effects/seal_visual.gd"),
	&"shield": preload("res://scripts/hatsu/compose/effects/shield_visual.gd"),
	&"drain": preload("res://scripts/hatsu/compose/effects/drain_visual.gd"),
	&"compel": preload("res://scripts/hatsu/compose/effects/compel_visual.gd"),
	&"mark": preload("res://scripts/hatsu/compose/effects/mark_visual.gd"),
}

## Effect ids (HatsuParts.EFFECTS) that last; one-off effects (impact,
## knockback, pull, swap, heal) never appear here.
## effect id -> {"strength": 0..1+, "left": seconds, "source": Node3D}
## (also "duration": the longest it was set for, and "tint").
var active := {}
## Aura taken by drains on this body so far (AP), for HUDs and tests.
var drained_total := 0.0
## Tint of the property that last touched it (visuals take it).
var tint := NenFx.AURA_WHITE
## Set while the compel comes from a carrier that draws its own threads (the
## puppet): the compel visual then leaves out its own strings from above.
var compel_hosted := false

var _visuals := {}
## source instance id -> {"source": Node3D, "left": float, "strength": float}
var _marks := {}
var _compel_direction := Vector3.ZERO
var _compel_strength := 0.0
var _compel_hold := 0.0
var _seal_previous := -1
var _shove := Vector3.ZERO
## Game seconds this has been stepping (for touch timing).
var _clock := 0.0
var _touch := {}
var _dwell := {}
var _pending := {}


## The NenEffects of `node`, made if it has none.
static func of(node: Node) -> NenEffects:
	var existing := node.get_node_or_null(^"NenEffects") as NenEffects
	if existing:
		return existing
	var effects := NenEffects.new()
	effects.name = "NenEffects"
	node.add_child(effects)
	return effects


## The NenEffects of `node`, or null if nothing was ever applied to it.
static func find(node: Node) -> NenEffects:
	return node.get_node_or_null(^"NenEffects") as NenEffects if node else null


## Speed multiplier of `node` (1 if it carries no effects).
static func speed_of(node: Node) -> float:
	var fx := find(node)
	return fx.speed_scale() if fx else 1.0


## Whether `node` may act (true if it carries no effects).
static func can_act_of(node: Node) -> bool:
	var fx := find(node)
	return fx.can_act() if fx else true


var body: Node:
	get: return get_parent()


func _ready() -> void:
	process_physics_priority = -10 # Before the body reads it.


func _physics_process(delta: float) -> void:
	if delta > 0.0:
		step(delta)


## Adds or refreshes a lasting effect (the stronger and longer one wins).
## Applied inside a concealed ability's contact (NenFx.hidden), its visual is
## hidden by In too, until a plain application of the same effect.
func apply(effect: StringName, strength: float, duration: float, source: Node3D, shade := Color(0, 0, 0, 0)) -> void:
	if not effect in LASTING or duration <= 0.0 or strength <= 0.0:
		return
	if shade.a > 0.0:
		tint = Color(shade.r, shade.g, shade.b)
	var fresh := not active.has(effect)
	var entry: Dictionary = active.get(effect, {"strength": 0.0, "left": 0.0, "duration": 0.0, "source": null,
		"concealment": NenFx.hidden})
	# Laid by an ability hidden by In: as hidden as the plainest application.
	entry.concealment = minf(float(entry.concealment), NenFx.hidden)
	var old_strength: float = entry.strength
	var old_left: float = entry.left
	if strength >= old_strength or not is_instance_valid(entry.source):
		entry.source = source
	entry.strength = maxf(old_strength, strength)
	entry.left = maxf(old_left, duration)
	entry.duration = maxf(float(entry.duration), duration)
	active[effect] = entry
	if effect == &"mark" and source:
		var id := source.get_instance_id()
		var mark: Dictionary = _marks.get(id, {"source": source, "left": 0.0, "strength": 0.0})
		mark.left = maxf(mark.left, duration)
		mark.strength = maxf(mark.strength, strength)
		_marks[id] = mark
	if fresh:
		_on_start(effect, entry)
	var visual := _visuals.get(effect) as NenEffectVisual
	if visual == null or not is_instance_valid(visual):
		_make_visual(effect, entry)
	else:
		if visual.concealment > entry.concealment:
			visual.set_concealment(entry.concealment)
		if fresh or strength > old_strength + 0.05 or old_left < duration * 0.25:
			visual.refresh(entry.strength)
	if fresh or strength > old_strength + 0.05:
		applied.emit(effect, entry.strength)
		if net_mirror_hook.is_valid(): # Multiplayer (see net_mirror_hook).
			net_mirror_hook.call(self, effect, entry)


func clear(effect: StringName) -> void:
	if not active.has(effect):
		return
	var entry: Dictionary = active[effect]
	active.erase(effect)
	_on_end(effect, entry)
	var visual := _visuals.get(effect) as NenEffectVisual
	if visual and is_instance_valid(visual):
		visual.finish()
	_visuals.erase(effect)
	ended.emit(effect)
	if net_mirror_hook.is_valid(): # Multiplayer (see net_mirror_hook).
		net_mirror_hook.call(self, effect, {})


## Ends everything at once.
func clear_all() -> void:
	for effect: StringName in active.keys():
		clear(effect)
	_marks.clear()


func has(effect: StringName) -> bool:
	return active.has(effect)


func strength_of(effect: StringName) -> float:
	return float(active[effect].strength) if active.has(effect) else 0.0


func time_left(effect: StringName) -> float:
	return float(active[effect].left) if active.has(effect) else 0.0


func source_of(effect: StringName) -> Node3D:
	if not active.has(effect):
		return null
	var s: Variant = active[effect].source
	return s as Node3D if is_instance_valid(s) else null


## Multiplier on the body's movement speed (slow, bind; 1 = free).
func speed_scale() -> float:
	var s := 1.0
	if active.has(&"slow"):
		s *= 1.0 - (1.0 - SLOW_FLOOR) * clampf(strength_of(&"slow"), 0.0, 1.0)
	if active.has(&"bind"):
		s *= 1.0 - clampf(strength_of(&"bind") / FULL_HOLD, 0.0, 1.0)
	if active.has(&"stun"):
		s *= STUN_SPEED
	if _compel_strength > 0.0:
		# A puppet's own legs count for less the harder it is steered.
		s *= 1.0 - 0.9 * clampf(_compel_strength, 0.0, 1.0)
	return clampf(s, 0.0, 1.0)


## False while the body can't attack or act (stunned, fully bound).
func can_act() -> bool:
	if active.has(&"stun"):
		return false
	if strength_of(&"bind") >= FULL_HOLD:
		return false
	if _compel_strength >= FULL_HOLD:
		return false
	return true


## True if `source` has marked this body (its abilities can find it anywhere).
func is_marked_by(source: Node3D) -> bool:
	if source == null:
		return false
	var mark: Variant = _marks.get(source.get_instance_id())
	return mark != null and float(mark.left) > 0.0


## Every source that has a mark on this body.
func marked_by() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for id: int in _marks:
		var s: Variant = _marks[id].source
		if is_instance_valid(s):
			out.append(s as Node3D)
	return out


## Extra defence from a Nen shield (multiplies its aura density).
func defence_scale() -> float:
	return 1.0 + SHIELD_GAIN * strength_of(&"shield")


# --- Compel (the puppet carrier's steering) -------------------------------------

## Steers the body: call every physics frame while steering. `direction` is
## where it should go (flattened to the ground; zero = hold it where it is),
## `strength` 0..1 how hard (1 = walked at COMPEL_SPEED, its own will gone).
## Lapses `hold` seconds after the last call unless a compel effect (applied
## by a contact) keeps it on longer.
func set_compel(direction: Vector3, strength: float, source: Node3D = null, hold := 0.25) -> void:
	if net_compel_hook.is_valid() and net_compel_hook.call(self, direction, strength, source, hold):
		return # Multiplayer: steered on its owner's machine (net_compel_hook).
	var flat := Vector3(direction.x, 0.0, direction.z)
	_compel_direction = flat.normalized() if flat.length_squared() > 1e-6 else Vector3.ZERO
	_compel_strength = clampf(strength, 0.0, 1.0)
	_compel_hold = maxf(_compel_hold, hold)
	if _compel_strength > 0.0:
		apply(&"compel", _compel_strength, hold, source)


## Lets go of the steering at once.
func release_compel() -> void:
	_compel_strength = 0.0
	_compel_direction = Vector3.ZERO
	_compel_hold = 0.0
	clear(&"compel")


func compel_strength() -> float:
	return _compel_strength


## Unit ground direction it is being steered (zero = held in place).
func compel_direction() -> Vector3:
	return _compel_direction


## Velocity (m/s, on the ground) the steering drives the body at, plus any
## shove still carrying it (bodies that steer their own velocity each frame,
## like the player, follow this instead of losing a shove at once).
func compel_velocity() -> Vector3:
	return _compel_direction * COMPEL_SPEED * _compel_strength + _shove


## A shove (m/s on the ground) that dies away over a fraction of a second.
func add_shove(velocity: Vector3) -> void:
	_shove += Vector3(velocity.x, 0.0, velocity.z)


# --- For HatsuEffects / HatsuProperty --------------------------------------------

## Seconds of dwell since the last contact of this caster's move on this body
## (0 for the first contact). Lasting carriers emit a contact every frame.
func dwell_step(contact: HatsuContact) -> float:
	var key := _key(contact, &"dwell")
	var last: float = 0.0 if contact.first else float(_dwell.get(key, 0.0))
	_dwell[key] = contact.dwell
	return maxf(contact.dwell - last, 0.0)


## True on a first contact, then at most every `interval` seconds of game time.
func touch_due(contact: HatsuContact, what: StringName, interval: float) -> bool:
	var key := _key(contact, what)
	if contact.first and contact.dwell <= 0.0:
		_touch[key] = _clock
		return true
	var last: float = _touch.get(key, -1e9)
	if _clock - last >= interval:
		_touch[key] = _clock
		return true
	return false


## Adds `amount` to a running total for (contact, what); returns the total
## once `interval` seconds have gone by since it started (and resets it),
## else 0. Lasting carriers deal their damage and healing in such ticks.
func accumulate(contact: HatsuContact, what: StringName, amount: float, interval := 0.4) -> float:
	var key := _key(contact, what)
	var entry: Dictionary = _pending.get(key, {"sum": 0.0, "since": _clock})
	entry.sum += amount
	_pending[key] = entry
	if _clock - float(entry.since) >= interval and entry.sum > 0.0:
		var total: float = entry.sum
		_pending.erase(key)
		return total
	return 0.0


## A blow landed on the body while effects hold (the shield lights up).
func notify_struck() -> void:
	var visual := _visuals.get(&"shield") as NenEffectVisual
	if visual and is_instance_valid(visual):
		visual.flash()


func _key(contact: HatsuContact, what: StringName) -> String:
	var caster_id := contact.caster.get_instance_id() if is_instance_valid(contact.caster) else 0
	return "%d|%s|%s|%s" % [caster_id, str(contact.move.get("name", "")), str(contact.move.get("carrier", "")), what]


# --- Stepping ---------------------------------------------------------------------

func step(delta: float) -> void:
	_clock += delta
	_shove *= exp(-5.0 * delta)
	if _shove.length_squared() < 0.0004:
		_shove = Vector3.ZERO
	var target := body
	# Compel set by steering lapses unless kept up.
	if _compel_hold > 0.0:
		_compel_hold -= delta
		if _compel_hold <= 0.0 and time_left(&"compel") <= delta:
			_compel_strength = 0.0
			_compel_direction = Vector3.ZERO
	for id: int in _marks.keys():
		_marks[id].left -= delta
		if _marks[id].left <= 0.0 or not is_instance_valid(_marks[id].source):
			_marks.erase(id)
	for effect: StringName in active.keys():
		var entry: Dictionary = active[effect]
		entry.left -= delta
		match effect:
			&"seal": _hold_seal()
			&"drain": _drain(entry, delta)
		if target is RigidBody3D:
			_steer_prop(target as RigidBody3D, effect, entry, delta)
		if entry.left <= 0.0:
			clear(effect)
	if not active.has(&"compel") and _compel_hold <= 0.0:
		_compel_strength = 0.0


func _on_start(effect: StringName, _entry: Dictionary) -> void:
	match effect:
		&"seal":
			var aura := NenTarget.aura_state(body)
			_seal_previous = aura.mode if aura else -1
			_hold_seal()
		&"stun":
			if body.has_method(&"on_nen_stun"):
				body.on_nen_stun()


func _on_end(effect: StringName, _entry: Dictionary) -> void:
	match effect:
		&"seal":
			var aura := NenTarget.aura_state(body)
			if aura and aura.mode == AuraState.Mode.ZETSU and not aura.is_exhausted:
				var back := _seal_previous
				if back < 0 or back == AuraState.Mode.ZETSU or back == AuraState.Mode.DORMANT:
					back = AuraState.Mode.TEN
				aura.set_mode(back as AuraState.Mode)
				NenFx.sound(&"zetsu_open", body if body is Node3D else null, -6.0)
			_seal_previous = -1
		&"compel":
			_compel_strength = 0.0
			_compel_direction = Vector3.ZERO
			_compel_hold = 0.0
			compel_hosted = false


func _hold_seal() -> void:
	var aura := NenTarget.aura_state(body)
	if aura == null or aura.mode == AuraState.Mode.DORMANT:
		return
	if aura.mode != AuraState.Mode.ZETSU:
		if aura.mode == AuraState.Mode.REN:
			aura.end_ken()
		aura.set_mode(AuraState.Mode.ZETSU)


func _drain(entry: Dictionary, delta: float) -> void:
	var aura := NenTarget.aura_state(body)
	if aura == null:
		return
	var want := DRAIN_RATE * float(entry.strength) * delta
	var taken := minf(want, aura.reserve)
	if taken <= 0.0:
		return
	aura.spend(taken)
	drained_total += taken
	var source: Variant = entry.source
	if is_instance_valid(source):
		var theirs := NenTarget.aura_state(source as Node)
		if theirs:
			theirs.reserve = minf(theirs.stats.reserve_max, theirs.reserve + taken * DRAIN_YIELD)


## Props have no legs: bind, slow and compel act on their motion directly.
func _steer_prop(rigid: RigidBody3D, effect: StringName, entry: Dictionary, delta: float) -> void:
	var s := clampf(float(entry.strength), 0.0, 1.5)
	match effect:
		&"bind":
			var k := 1.0 - exp(-12.0 * s * delta)
			rigid.linear_velocity = rigid.linear_velocity.lerp(Vector3(0.0, minf(rigid.linear_velocity.y, 0.0), 0.0), k)
			rigid.angular_velocity = rigid.angular_velocity.lerp(Vector3.ZERO, k)
		&"slow":
			var k := 1.0 - exp(-3.0 * s * delta)
			rigid.linear_velocity = rigid.linear_velocity.lerp(Vector3(0.0, rigid.linear_velocity.y, 0.0), k)
		&"compel":
			var want := compel_velocity()
			var v := rigid.linear_velocity
			var flat := Vector3(v.x, 0.0, v.z).lerp(want, 1.0 - exp(-6.0 * delta))
			rigid.sleeping = false
			rigid.linear_velocity = Vector3(flat.x, v.y, flat.z)


func _make_visual(effect: StringName, entry: Dictionary) -> void:
	var target := body as Node3D
	if target == null or not target.is_inside_tree() or not VISUALS.has(effect):
		return
	var visual := (VISUALS[effect] as GDScript).new() as NenEffectVisual
	visual.setup(target, self, effect, float(entry.strength), tint, entry.source as Node3D if is_instance_valid(entry.source) else null,
		float(entry.get("concealment", 0.0)))
	target.add_child(visual)
	_visuals[effect] = visual


func _exit_tree() -> void:
	# The body is going (or this is being removed): let go of what it holds.
	if active.has(&"seal"):
		var aura := NenTarget.aura_state(body)
		if aura and aura.mode == AuraState.Mode.ZETSU and not aura.is_exhausted and not body.is_queued_for_deletion():
			aura.set_mode(AuraState.Mode.TEN)
	for effect: StringName in _visuals:
		var visual := _visuals[effect] as NenEffectVisual
		if visual and is_instance_valid(visual):
			visual.queue_free()
	_visuals.clear()
