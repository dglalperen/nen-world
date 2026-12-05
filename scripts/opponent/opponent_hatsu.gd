class_name OpponentHatsu
extends Node3D
## Tsumugi's Hatsu: 生糸 Raw Silk (Transmutation).
##
## Why it is hers: 紬 (tsumugi) is the hand-spun silk cloth of the river
## village she comes from; she was named for it, and every spring of her
## childhood she reeled filament off cocoons in hot water. When her nodes
## opened, the aura coming off her skin felt to her like a filament pulled
## off a cocoon, so she trained it to be one: her aura takes on the nature
## of raw silk, fine and strong and gummy with sericin until it dries.
## Water divination showed it as a Transmuter's change of taste.
##
## Her limitation: a move only answers once its name has been spoken in full
## (the Spoken Name condition), and the filament has to be drawn off her
## hand wraps while she says it. That is her tell: a pinch at the right
## wrist, the left hand drawing away, a white strand lengthening between
## them, the name in the air. Steady speaks it slowly (1.2 s), Adept briskly
## (0.6 s). The slower chant also makes the thread stronger.
##
## Moves (composed from the same parts and carriers as the player's):
## - Spindle Line (Steady and Adept): a tether of sticky silk thrown from the
##   right hand. It latches, reels the body in and holds it (pull, bind).
##   Aura on the forearms (a raised guard, Ryu) or Ken takes the gum: held
##   weaker, for less.
## - Cocoon (Adept): spoken and left lying under the skin (Riposte, on_hit).
##   The instant she is struck, the silk bursts out round her as a sticky
##   pool that drags at whoever stands in it (field: slow).
## Novice has no Hatsu yet.
##
## This node drives real HatsuCarriers (tether, field) for her the way
## ComposedHatsu does for the player: SparringPartner exposes what carriers
## read (animator.pose, aim_yaw, camera_rig, hatsu_aim()), and `nen` here is
## a small link holding her AuraState. Contacts go through HatsuEffects.

signal move_fired(index: int)
signal contact_made(contact: HatsuContact, index: int)
## A press move let go of / a carrier finished.
signal move_finished(index: int)
signal armed_changed(index: int, on: bool)

const ABILITY := "Raw Silk"
const KANJI := "生糸"
const NEN_TYPE := NenType.Type.TRANSMUTER
const REASON := "Tsumugi grew up reeling silk off cocoons. Her aura came off her like a filament, so she made it one: raw silk, fine, strong and sticky."
const LINE := &"line"
const COCOON := &"cocoon"
## A move used up close (a field round the body): none of hers, a wanderer's.
const CLOSE := &"close"
const MOVE_IDS := {LINE: "Spindle Line", COCOON: "Cocoon"}
const L := OpponentTier.Level
## Seconds of the spoken name per tier (the Spoken Name condition's level).
const CHANT := {L.STEADY: 1.2, L.ADEPT: 0.6}
const CHANT_LEVEL := {L.STEADY: 1, L.ADEPT: 0}
## How well she has her ability in hand (multiplies every potency).
const SKILL := {L.STEADY: 0.8, L.ADEPT: 1.0}
## Reserve share a move needs before she starts it (she never empties herself).
const RESERVE_FLOOR := {LINE: 0.32, COCOON: 0.4}
## Seconds before a move can be used again after it ends.
const COOLDOWN := {LINE: 5.0, COCOON: 7.0}
## AP per second while Cocoon lies armed.
const ARMED_DRAIN := 0.9
## Seconds she keeps hold of a latched line before letting go.
const LINE_HOLD := 0.8
## Most she waits for a thrown line to land (s).
const LINE_FLIGHT := 0.9
## Defence against her silk: a guard facing it, Ken, a body in Zetsu.
const GUARD_RESIST := 0.55
const KEN_RESIST := 0.6
const ZETSU_BARE := 1.2


## What carriers read as `nen`: her AuraState (spend, reserve) and this node.
class NenLink:
	extends RefCounted
	var aura: AuraState
	var hatsu: Object
	var nen_type: int = NEN_TYPE
	var techniques_available: bool:
		get: return aura != null and not aura.is_exhausted and aura.mode != AuraState.Mode.ZETSU


var partner: Node3D
var aura: AuraState
var level := 0
var design: HatsuDesign
var nen := NenLink.new()
## Uses per move id this bout, and contacts made (tests, the post-bout card).
var uses := {}
var contacts := 0
## How much the last contact on the opponent was resisted (1 = not at all).
var last_resist := 1.0
## The last contact's target and when (ms), for "did the line land".
var last_contact_target: Node3D
var last_contact_msec := -100000
## Draw the filament between the hands while the name is said (her silk).
var draw_thread := true
## 0..1 how hidden by In its carriers are (a cast under In, SparringPartner
## sets it per cast; OboroHatsu per phase). Gyo reads through it as through
## the player's In (HatsuCarrier.concealment).
var cloak := 0.0:
	set(value):
		cloak = clampf(value, 0.0, 1.0)
		_apply_cloak()
## A trap id per move (a Riposte armed, a mine laid): fresh for every laying,
## so KnowledgeWatch can tell whether the opponent knows *this* one is there.
var trap_ids: Array[int] = []
var _trap_seq := 0

var _ids: Array[StringName] = []
var _carriers: Array = []
var _armed: Array[bool] = []
var _held: Array[bool] = []
var _hold_left: Array[float] = []
var _flight: Array[float] = []
var _cooldown: Array[float] = []
var _was_active: Array[bool] = []

# The spinning tell and the armed wisps.
var _thread: MeshInstance3D
var _thread_mat: StandardMaterial3D
var _wisps: Array[CPUParticles3D] = []
var _spin := 0.0
var _armed_glow := 0.0


func _ready() -> void:
	pass # The filament and wisps are made the first time she spins or arms.


## The design for a tier (null at Novice: she hasn't got one yet).
static func design_for(tier: int) -> HatsuDesign:
	if tier < L.STEADY:
		return null
	var moves: Array = [line_move()]
	if tier >= L.ADEPT:
		moves.append(cocoon_move())
	var d := HatsuDesign.composed(ABILITY, moves)
	d.conditions.append({"id": &"chant", "level": CHANT_LEVEL[mini(tier, L.ADEPT)]})
	return d


static func line_move() -> Dictionary:
	return HatsuParts.make_move(MOVE_IDS[LINE], &"tether", [&"pull", {"id": &"bind", "level": 1}], &"adhesive", &"press",
		{&"carrier": {&"reach": 0.25, &"reel": 0.55, &"strength": 0.35}, &"bind": {&"grip": 0.6, &"duration": 0.0},
		&"pull": {&"reach": 0.9}})


static func cocoon_move() -> Dictionary:
	return HatsuParts.make_move(MOVE_IDS[COCOON], &"field", [{"id": &"slow", "level": 1}],
		&"adhesive", &"on_hit", {&"carrier": {&"radius": 0.1, &"duration": 0.15, &"anchor": 0.0},
		&"slow": {&"drag": 0.6, &"duration": 0.3}})


## Move ids a tier knows, in order.
static func ids_for(tier: int) -> Array[StringName]:
	var out: Array[StringName] = []
	if tier >= L.STEADY:
		out.append(LINE)
	if tier >= L.ADEPT:
		out.append(COCOON)
	return out


static func chant_for(tier: int) -> float:
	return CHANT.get(clampi(tier, L.STEADY, L.ADEPT), 1.2)


## Builds the moves for `tier` (and drops whatever was out).
func setup(partner_: Node3D, aura_: AuraState, tier: int) -> void:
	partner = partner_
	aura = aura_
	level = tier
	NenFx.aura_voice(partner_) # Her aura heard on her body (positional loops).
	nen.aura = aura
	nen.hatsu = self
	cancel()
	for c: Variant in _carriers:
		if is_instance_valid(c):
			(c as Node).queue_free()
	_carriers.clear()
	_ids = ids_for(tier)
	design = design_for(tier)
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


## The ability's name and kanji, a move's spoken name, the id of move `i`.
func ability_name() -> String:
	return ABILITY


func ability_kanji() -> String:
	return KANJI


func move_name(id: StringName) -> String:
	return MOVE_IDS.get(id, "")


func id_at(i: int) -> StringName:
	return _ids[i] if i >= 0 and i < _ids.size() else &""


func has_moves() -> bool:
	return not _ids.is_empty()


func index_of(id: StringName) -> int:
	return _ids.find(id)


func knows(id: StringName) -> bool:
	return _ids.has(id)


func move_of(id: StringName) -> Dictionary:
	var i := index_of(id)
	return design.moves[i] if i >= 0 and design else {}


func chant_time() -> float:
	return chant_for(level)


## The carrier of move `id` (made on demand; null if it can't be).
func carrier(id: StringName) -> HatsuCarrier:
	var i := index_of(id)
	return _carrier(i) if i >= 0 else null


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
	c.move = move
	c.property = HatsuParts.property_of(move)
	c.potency = _potencies(i).get(&"carrier", 1.0)
	c.name = "Silk%d_%s" % [i + 1, _ids[i]]
	add_child(c)
	if cloak > 0.0:
		c.set_cloak(cloak)
	c.contact.connect(_on_contact.bind(i))
	c.finished.connect(_on_finished.bind(c, i))
	_carriers[i] = c
	return c


## Effect id -> strength for move `i`: her affinity × the chant × her skill.
func _potencies(i: int) -> Dictionary:
	var out := HatsuParts.move_potencies(design, design.moves[i], NEN_TYPE)
	var skill: float = SKILL.get(clampi(level, L.STEADY, L.ADEPT), 1.0)
	for key: Variant in out:
		out[key] = float(out[key]) * skill
	return out


## True if move `id` can start now: known, rested, not out, not armed, the
## aura open and enough of it left.
func ready_to(id: StringName) -> bool:
	var i := index_of(id)
	if i < 0 or aura == null or not nen.techniques_available:
		return false
	if _cooldown[i] > 0.0 or _armed[i] or _held[i]:
		return false
	var c := _carrier(i)
	if c and c.is_active():
		return false
	if partner and partner.has_method(&"hatsu_blocked") and partner.call(&"hatsu_blocked"):
		return false
	return aura.reserve_ratio >= float(RESERVE_FLOOR.get(id, 0.3))


func is_armed(id: StringName) -> bool:
	var i := index_of(id)
	return i >= 0 and _armed[i]


func is_out(id: StringName) -> bool:
	var i := index_of(id)
	if i < 0:
		return false
	var c := carrier_of_index(i)
	return _held[i] or (c != null and c.is_active())


func carrier_of_index(i: int) -> HatsuCarrier:
	return _carriers[i] if i >= 0 and i < _carriers.size() and is_instance_valid(_carriers[i]) else null


## Uses move `id` (after the chant): a press move goes out at once and is
## held for her; a Riposte is armed and waits for a blow. False if it can't.
func use(id: StringName) -> bool:
	if not ready_to(id):
		return false
	var i := index_of(id)
	var c := _carrier(i)
	if c == null:
		return false
	uses[id] = int(uses.get(id, 0)) + 1
	new_trap(i)
	match HatsuParts.trigger_of(design.moves[i]):
		&"on_hit", &"after_strike":
			_armed[i] = true
			armed_changed.emit(i, true)
		_:
			c.potency = _potencies(i).get(&"carrier", 1.0)
			c.begin(1.0)
			_held[i] = true
			_flight[i] = LINE_FLIGHT
			_hold_left[i] = LINE_HOLD
			move_fired.emit(i)
	return true


## Gives a held move one hard yank (the line: haul and let go).
func yank(id: StringName) -> void:
	var c := carrier(id)
	if c and c.has_method(&"is_latched") and c.call(&"is_latched"):
		c.begin(1.0)


## Lets go of a held move now.
func let_go(id: StringName) -> void:
	var i := index_of(id)
	if i < 0 or not _held[i]:
		return
	_held[i] = false
	var c := carrier_of_index(i)
	if c:
		c.release()
	move_finished.emit(i)


func disarm(id: StringName) -> void:
	var i := index_of(id)
	if i >= 0 and _armed[i]:
		_armed[i] = false
		armed_changed.emit(i, false)


## She was struck: armed Ripostes answer (the attacker is the trigger target).
func on_struck(attacker: Node3D) -> bool:
	var fired := false
	for i in _ids.size():
		if not _armed[i]:
			continue
		_armed[i] = false
		armed_changed.emit(i, false)
		if not nen.techniques_available:
			continue
		var c := _carrier(i)
		if c == null:
			continue
		c.potency = _potencies(i).get(&"carrier", 1.0)
		if attacker and is_instance_valid(attacker):
			c.set_meta(&"trigger_target", attacker)
		c.begin(1.0)
		c.release()
		move_fired.emit(i)
		fired = true
	return fired


## The line holds someone (its target), else null.
func line_holds() -> Node3D:
	var c := carrier(LINE) if knows(LINE) else null
	if c and c.has_method(&"held_target"):
		return c.call(&"held_target") as Node3D
	return null


func line_latched() -> bool:
	var c := carrier_of_index(index_of(LINE))
	return c != null and c.has_method(&"is_latched") and bool(c.call(&"is_latched"))


func busy() -> bool:
	for i in _ids.size():
		if _held[i]:
			return true
	return false


func tick(delta: float) -> void:
	for i in _ids.size():
		_cooldown[i] = maxf(0.0, _cooldown[i] - delta)
		var c := carrier_of_index(i)
		if _held[i] and c:
			c.hold(delta)
			var latched := c.has_method(&"is_latched") and bool(c.call(&"is_latched"))
			if latched:
				_hold_left[i] -= delta
				if _hold_left[i] <= 0.0:
					# Reeled in hand over hand, then one sharp yank as she lets go.
					if line_holds() != null:
						c.begin(1.0)
					let_go(_ids[i])
			else:
				_flight[i] -= delta
				if _flight[i] <= 0.0 or not c.is_active():
					let_go(_ids[i])
		if c:
			c.tick(delta)
		var active := c != null and c.is_active()
		if _was_active[i] and not active:
			_cooldown[i] = COOLDOWN.get(_ids[i], 5.0)
		elif _held[i] or _armed[i]:
			_cooldown[i] = maxf(_cooldown[i], 0.5)
		_was_active[i] = active
	_step_look(delta)


func drain_per_second() -> float:
	var total := 0.0
	for i in _ids.size():
		var c := carrier_of_index(i)
		if c:
			total += c.drain_per_second()
		if _armed[i]:
			total += ARMED_DRAIN
	return total


func cancel() -> void:
	for i in _ids.size():
		_armed[i] = false
		_held[i] = false
		var c := carrier_of_index(i)
		if c:
			c.cancel()
	_spin = 0.0


func cooldown_left(id: StringName) -> float:
	var i := index_of(id)
	return _cooldown[i] if i >= 0 else INF


# --- What the opponent can know (KnowledgeWatch) ------------------------------------

## True if the move's name is said aloud in its tell (a Spoken Name: Tsumugi,
## the wanderers). In hides aura, not a voice, so a cloaked cast still gives
## its name away. Oboro's tell is silent (OboroHatsu).
func voiced() -> bool:
	return true


## The move it trusts most (saved for when the opponent has committed):
## Tsumugi's line, a wanderer's signature, Oboro's lantern.
func strongest() -> StringName:
	return _ids[0] if not _ids.is_empty() else &""


## True if move `i` is a setup left lying: a Riposte armed under the skin, a
## mine, anything set off by nearness or a fuse.
func is_trap(i: int) -> bool:
	if design == null or i < 0 or i >= design.moves.size():
		return false
	var move: Dictionary = design.moves[i]
	var trigger := HatsuParts.trigger_of(move)
	return trigger in [&"on_hit", &"after_strike", &"proximity", &"delay"] \
		or HatsuParts.reach(HatsuParts.carrier_of(move)) == HatsuParts.Reach.TRAP


## A fresh trap id for move `i` (every laying is a new trap to know about).
func new_trap(i: int) -> int:
	if i < 0 or i >= trap_ids.size() or not is_trap(i):
		return 0
	_trap_seq += 1
	trap_ids[i] = (get_instance_id() % 100000) * 1000 + _trap_seq
	return trap_ids[i]


## Move `i` lies in wait right now (armed, or its trap carrier still out).
func trap_live(i: int) -> bool:
	if not is_trap(i):
		return false
	if i < _armed.size() and _armed[i]:
		return true
	var c := carrier_of_index(i)
	return c != null and c.is_active()


## 0..1 how much of a cloaked cast the local player sees (1 uncloaked; the
## partner's gyo_seen is the player's Gyo reading of it).
func shown_through_cloak() -> float:
	if cloak <= 0.0:
		return 1.0
	var gyo: Variant = partner.get(&"gyo_seen") if partner else null
	return InVeil.visibility(cloak, float(gyo) if gyo != null else 0.0)


func _apply_cloak() -> void:
	for i in _carriers.size():
		var c := carrier_of_index(i)
		if c:
			c.set_cloak(cloak)


# --- Contacts -----------------------------------------------------------------

## How much of her silk `target` shrugs off: a guard turned to it (Ryu on
## the forearms), Ken, or nothing at all in Zetsu. 1 = takes it all.
static func resistance(target: Node3D, from: Vector3) -> float:
	var r := 1.0
	if target == null:
		return r
	var combat: Variant = target.get(&"combat")
	if combat is Object and bool((combat as Object).get(&"guarding")):
		var body: Variant = target.get(&"visual")
		var forward: Vector3 = (body as Node3D).global_basis.z if body is Node3D else target.global_basis.z
		var to := from - target.global_position
		to.y = 0.0
		if to.length() < 0.01 or forward.dot(to.normalized()) > 0.2:
			r *= GUARD_RESIST
	var their_nen: Variant = target.get(&"nen")
	if their_nen is Object:
		if bool((their_nen as Object).get(&"ken_active")):
			r *= KEN_RESIST
		var their_aura: Variant = (their_nen as Object).get(&"aura")
		if their_aura is AuraState and (their_aura as AuraState).mode == AuraState.Mode.ZETSU:
			r *= ZETSU_BARE
	return r


func _on_contact(contact: HatsuContact, i: int) -> void:
	if contact == null or design == null or i >= design.moves.size():
		return
	if contact.move.is_empty():
		contact.move = design.moves[i]
	var potencies := _potencies(i)
	# What the one it reaches knows of this move (KnowledgeWatch): a known
	# move is braced against or stepped clear of; an unknown trap lands harder.
	if partner and contact.target != partner and partner.has_method(&"hatsu_factor_on"):
		var known := float(partner.call(&"hatsu_factor_on", contact, i))
		if known <= 0.0:
			if contact.first and _held[i]:
				let_go(_ids[i])
			return
		contact.strength = clampf(contact.strength * known, 0.0, 1.5)
	if contact.target != partner and partner:
		var resist := resistance(contact.target, partner.global_position)
		contact.strength = clampf(contact.strength * resist, 0.0, 1.5)
		if contact.first:
			last_resist = resist
			last_contact_target = contact.target
			last_contact_msec = Time.get_ticks_msec()
	HatsuEffects.apply(contact, potencies)
	if HatsuParts.property_of(contact.move) != &"plain":
		HatsuProperty.apply_contact(contact, potencies.get(&"property", 1.0))
	contacts += 1
	if partner and contact.target != partner and partner.has_method(&"after_hatsu_contact"):
		partner.call(&"after_hatsu_contact", contact, i)
	contact_made.emit(contact, i)


func _on_finished(c: HatsuCarrier, i: int) -> void:
	if i < _carriers.size() and _carriers[i] == c:
		_carriers[i] = null
		if _held[i]:
			_held[i] = false
			move_finished.emit(i)
		_cooldown[i] = maxf(_cooldown[i], COOLDOWN.get(_ids[i], 5.0))
		_was_active[i] = false
	if is_instance_valid(c):
		c.queue_free()


# --- The tell: a filament drawn off the wraps --------------------------------

## 0..1 through the spoken name while she draws the thread (0 = not spinning).
func set_spin(u: float) -> void:
	_spin = clampf(u, 0.0, 1.0)


var spin: float:
	get: return _spin


func _build_look() -> void:
	_thread_mat = StandardMaterial3D.new()
	_thread_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_thread_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# The filament in the Hatsu's own colour (HatsuTint; Raw Silk's adhesive
	# reads as a pale gum), hot near-white at the core.
	var tint := HatsuTint.of_design(design) if design else NenFx.AURA_WHITE
	_thread_mat.albedo_color = Color(HatsuTint.core(tint), 0.85)
	_thread_mat.emission_enabled = true
	_thread_mat.emission = HatsuTint.rim(tint)
	_thread_mat.emission_energy_multiplier = 2.2
	_thread_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.006
	mesh.bottom_radius = 0.006
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.rings = 1
	_thread = MeshInstance3D.new()
	_thread.name = "Filament"
	_thread.mesh = mesh
	_thread.material_override = _thread_mat
	_thread.top_level = true
	_thread.visible = false
	_thread.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_thread)
	# CPU particles: a handful of wisps per hand needs no particle shader.
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.set_color(1, Color(1, 1, 1, 0))
	ramp.add_point(0.25, Color(1, 1, 1, 0.9))
	ramp.add_point(0.7, Color(1, 1, 1, 0.45))
	for side in 2:
		var w := CPUParticles3D.new()
		w.name = "Wisps%d" % side
		w.amount = 28
		w.lifetime = 0.7
		w.local_coords = false
		w.top_level = true
		w.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		w.emission_sphere_radius = 0.06
		w.direction = Vector3.UP
		w.spread = 50.0
		w.initial_velocity_min = 0.05
		w.initial_velocity_max = 0.25
		w.gravity = Vector3(0, 0.35, 0)
		w.damping_min = 0.6
		w.damping_max = 1.4
		w.scale_amount_min = 0.5
		w.scale_amount_max = 1.0
		w.color = Color(HatsuTint.haze(tint), 0.5)
		w.color_ramp = ramp
		w.mesh = _wisp_quad(0.07)
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.emitting = false
		add_child(w)
		_wisps.append(w)


## A soft round smoke puff, billboarded (the aura's own wisp shader).
static func _wisp_quad(size: float) -> QuadMesh:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/aura_wisp.gdshader")
	mat.set_shader_parameter("energy", 1.3)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = mat
	return quad


func _hands() -> Array[Vector3]:
	var out: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var base := partner.global_position + Vector3.UP * 1.15 if partner else global_position
	out[0] = base
	out[1] = base
	if partner == null:
		return out
	var pose: ProceduralPose = partner.get(&"pose")
	if pose == null or not pose.fists_ready or pose.get_skeleton() == null:
		return out
	var xf := pose.get_skeleton().get_global_transform_interpolated()
	out[0] = xf * pose.fists[0]
	out[1] = xf * pose.fists[1]
	return out


func _step_look(delta: float) -> void:
	var armed := false
	for a in _armed:
		armed = armed or a
	# Under In the gather and the wisps are cloaked like the carriers: only
	# the player's Gyo (the partner's gyo_seen) shows them.
	var shown := shown_through_cloak()
	if partner: # The silk drawn off her wrist while she speaks the name; Cocoon lying in wait.
		var open := shown >= HatsuKnowledge.HIDDEN_BELOW
		NenFx.hatsu(&"gather", [self, partner, _spin if _spin > 0.01 and open else -1.0, armed and open, &"adhesive"])
	_armed_glow = move_toward(_armed_glow, 1.0 if armed else 0.0, delta * 3.0)
	var spinning := _spin > 0.01
	var any := spinning or _armed_glow > 0.01
	if _thread == null:
		if not any:
			return
		_build_look()
	for w in _wisps:
		w.emitting = any
	if not any:
		_thread.visible = false
		return
	var hands := _hands()
	for side in 2:
		_wisps[side].global_position = hands[side]
		_wisps[side].color.a = 0.5 * clampf(0.35 + 0.65 * maxf(_spin, _armed_glow), 0.0, 1.0) * shown
	_thread.visible = spinning and draw_thread and shown >= 0.5
	if not _thread.visible:
		return
	# Drawn from the right wrist toward the left hand, lengthening with the name.
	var a := hands[1]
	var b := hands[1].lerp(hands[0], clampf(_spin * 1.15, 0.05, 1.0))
	b += Vector3.UP * sin(Time.get_ticks_msec() * 0.02) * 0.01
	var d := b - a
	var length := maxf(d.length(), 0.01)
	var up := d / length
	var side := up.cross(Vector3.FORWARD)
	if side.length_squared() < 1e-4:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	var fwd := side.cross(up).normalized()
	_thread.global_transform = Transform3D(Basis(side, up * length, fwd), (a + b) * 0.5)
	_thread_mat.albedo_color.a = 0.5 + 0.45 * _spin
