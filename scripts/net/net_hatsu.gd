class_name NetHatsu
extends RefCounted
## Hatsu between players (Net owns one while online).
##
## Design: each player's Hatsu design travels in their profile
## (HatsuDesign.to_dict, with a key over its moves); puppets build the same
## technique, so the same carriers exist on them.
##
## Use, not physics: the owner's composed technique reports every use
## (ComposedHatsu.net_used: a move selected, pressed, released with its
## charge, a carrier set off with its amount and trigger target) and Net
## sends each as a reliable, time-stamped HATSU event. The puppet replays it
## on the delayed clock (ComposedHatsu.remote_drive) with the owner's aim
## (the snapshot's aim point, RemotePlayer.with_aim), so the same shot
## flies, the beam sweeps where the owner looks, the field opens where it
## was thrown. Classic (form) techniques are replayed from press / hold /
## release (the Emitter's shot, the Enhancer's surge; the others best-effort).
##
## Contacts are decided on the caster's machine. A puppet's carriers only
## show (their contacts are dropped). The caster's carriers reaching another
## player's puppet send `_effect` (move, per-part potencies, the contact in
## the target's frame); the struck player's machine applies the move's
## effects to the real body (HatsuEffects: damage through receive_strike,
## binds, slows, seals, drains, compels...). A client's contact on a dummy or
## prop goes to the host, who simulates those. A puppet carrier steering
## someone (compel) sends the steering at ~15 Hz while it holds.
##
## Lasting NenEffects on a player's own body (and, from the host, on dummies
## and props) are mirrored to everyone (`_fx`), so binds, seals, shields and
## marks show on the puppets too.

const Composed := preload("res://scripts/nen/hatsu/composed.gd")

## Event kinds in HATSU events (RemotePlayer.Event.HATSU data[0]). New kinds
## go at the end only: an older peer drops an index it doesn't know
## (RemotePlayer._fire_hatsu), so "feint" needs no protocol bump.
const KINDS: Array[StringName] = [&"press", &"release", &"go", &"select", &"cancel", &"feint"]
## Steering updates per second sent while a compel holds.
const COMPEL_HZ := 15.0

## Counters for logs and tests.
var events_sent := 0
var effects_sent := 0
var effects_applied := 0
var effects_refused := 0
var fx_sent := 0
var fx_received := 0
var compels_sent := 0
var compels_received := 0

var _technique: HatsuTechnique
var _classic_held := false
var _classic_charge := 0.0
var _compel_clock := {}
var _applying_mirror := false
var _design_key := 0



func install() -> void:
	Composed.net_contact_hook = _on_contact
	NenEffects.net_mirror_hook = _on_mirror
	NenEffects.net_compel_hook = _on_compel


func uninstall() -> void:
	Composed.net_contact_hook = Callable()
	NenEffects.net_mirror_hook = Callable()
	NenEffects.net_compel_hook = Callable()
	_unbind_technique()
	_compel_clock.clear()


# --- Profile ----------------------------------------------------------------------------

## Adds the design, its key and the selected category to a profile.
func add_to_profile(profile: Dictionary, nen: NenController) -> void:
	var data: Dictionary = nen.design.to_dict() if nen.design else {}
	_design_key = NetEffect.design_key_of(data)
	profile["design"] = data
	profile["design_key"] = _design_key
	profile["hatsu_category"] = nen.hatsu_category


# --- The owner: reporting use --------------------------------------------------------

## Follows the local player's selected technique (Net calls it on bind and
## whenever the technique changes).
func bind_technique(technique: HatsuTechnique) -> void:
	if technique == _technique:
		return
	if _classic_held:
		_send(&"release", -1, _classic_charge, null)
	_unbind_technique()
	_technique = technique
	_classic_held = false
	if technique and technique.has_signal(&"net_used"):
		technique.connect(&"net_used", _on_net_used)


func _unbind_technique() -> void:
	if _technique and is_instance_valid(_technique) and _technique.has_signal(&"net_used") \
			and _technique.is_connected(&"net_used", _on_net_used):
		_technique.disconnect(&"net_used", _on_net_used)
	_technique = null


func _on_net_used(kind: StringName, index: int, amount: float, target: Node3D) -> void:
	_send(kind, index, amount, target)


## Classic techniques have no signals: their press and release are read off
## NenController each tick (after it ran).
func poll_classic(nen: NenController) -> void:
	var technique := nen.hatsu if nen.hatsu and is_instance_valid(nen.hatsu) else null
	if technique != _technique:
		bind_technique(technique)
	if technique == null or technique.has_method(&"remote_drive"):
		return
	var held: bool = nen._hatsu_held
	if held:
		var c: Variant = technique.get(&"charge")
		if c is float:
			_classic_charge = c
	if held == _classic_held:
		return
	_classic_held = held
	if held:
		_classic_charge = 0.0
		_send(&"press", 0, 0.0, null)
	else:
		_send(&"release", 0, _classic_charge, null)


func _send(kind: StringName, index: int, amount: float, target: Node3D) -> void:
	var category: int = _technique.category if _technique and is_instance_valid(_technique) else -1
	var ref: Array = Net.ref_of(target)
	Net.send_event(RemotePlayer.Event.HATSU, [KINDS.find(kind), category, index, amount, ref[0], ref[1]])
	events_sent += 1


# --- Contacts ----------------------------------------------------------------------------

## ComposedHatsu.net_contact_hook (see the header).
func _on_contact(technique: HatsuTechnique, contact: HatsuContact, index: int, potencies: Dictionary) -> bool:
	if not Net.online or technique.player == null:
		return false
	if technique.player.remote:
		return true # A puppet's carrier: it only shows.
	if technique.player != Net.local_player():
		return false
	var ref: Array = Net.ref_of(contact.target)
	match ref[0]:
		NetRef.PLAYER:
			if ref[1] == Net.my_id():
				return false # On ourselves (the body carrier): here.
			if Net.pvp:
				var body: Node3D = Net.node_of(ref[0], ref[1])
				var frame := NetHit.frame_of(body.global_position, (body as Player).visual.rotation.y)
				_send_effect(ref[1], ref, contact, index, frame, potencies)
				_count(technique, contact, index)
			return true
		NetRef.DUMMY, NetRef.PROP:
			if Net.is_host:
				return false
			var node: Node3D = Net.node_of(ref[0], ref[1])
			_send_effect(1, ref, contact, index, Transform3D(Basis.IDENTITY, node.global_position), potencies)
			_count(technique, contact, index)
			return true
	return false


## The caster's side of a contact resolved elsewhere: counted and announced
## as if it had landed here (trials, logs).
func _count(technique: HatsuTechnique, contact: HatsuContact, index: int) -> void:
	if &"contacts_made" in technique:
		technique.set(&"contacts_made", int(technique.get(&"contacts_made")) + 1)
	if technique.has_signal(&"contact_made"):
		technique.emit_signal(&"contact_made", contact, index)


func _send_effect(peer: int, ref: Array, contact: HatsuContact, index: int, frame: Transform3D, potencies: Dictionary) -> void:
	var e := NetEffect.from_contact(contact, index, _design_key, frame, potencies)
	Net._effect.rpc_id(peer, ref[0], ref[1], e.encode())
	effects_sent += 1


## `_effect`: the caster `sender`'s move reached something of ours.
func on_effect(sender: int, target_type: int, target_id: int, bytes: PackedByteArray) -> void:
	var avatar: RemotePlayer = Net.avatars.get(sender)
	var e := NetEffect.decode(bytes)
	if avatar == null or e == null:
		return
	var design := avatar.player.nen.design
	if design == null or e.design_key != avatar.design_key or e.move_index >= design.moves.size():
		effects_refused += 1
		if Net.verbose:
			print("[net] effect refused: design key %d vs %d" % [e.design_key, avatar.design_key])
		return
	var move: Dictionary = design.moves[e.move_index]
	var target: Node3D
	var frame: Transform3D
	var local: Player = Net.local_player()
	match target_type:
		NetRef.PLAYER:
			if target_id != Net.my_id() or local == null or not Net.pvp or Net.pvp_link.yielding:
				return
			target = local
			frame = NetHit.frame_of(local.global_position, local.visual.rotation.y)
		NetRef.DUMMY, NetRef.PROP:
			if not Net.is_host:
				return
			target = Net.node_of(target_type, target_id)
			if target == null:
				return
			frame = Transform3D(Basis.IDENTITY, target.global_position)
		_:
			return
	var contact := e.to_contact(target, avatar.player, frame, move)
	var potencies := NetEffect.unpack_potencies(move, e.potencies)
	var results: Array = []
	var on_hurt := func(r: DamageModel.Result) -> void: results.append(r)
	if target == local:
		local.combat.hurt.connect(on_hurt)
	Net.world.forwarding = sender
	HatsuEffects.apply(contact, potencies)
	var property := HatsuParts.property_of(move)
	if property != &"plain":
		HatsuProperty.apply_contact(contact, potencies.get(&"property", 1.0))
	Net.world.forwarding = 0
	effects_applied += 1
	if target == local:
		local.combat.hurt.disconnect(on_hurt)
		var caption := str(move.get("name", "")).to_upper()
		for r: DamageModel.Result in results:
			Net._hit_result.rpc(NetRef.PLAYER, sender, NetHit.encode_result(r, e.point, false), caption)
		Net.pvp_link.check_yield()


# --- Steering (compel) ------------------------------------------------------------------

## NenEffects.net_compel_hook: steering a body another machine owns.
func _on_compel(fx: NenEffects, direction: Vector3, strength: float, source: Node3D, hold: float) -> bool:
	if not Net.online:
		return false
	var body := fx.body
	var ref: Array = Net.ref_of(body)
	var remote_player: bool = ref[0] == NetRef.PLAYER and ref[1] != Net.my_id()
	var host_thing: bool = (ref[0] == NetRef.DUMMY or ref[0] == NetRef.PROP) and not Net.is_host
	if not (remote_player or host_thing):
		return false
	if source != null and source == Net.local_player() and (Net.pvp or host_thing):
		var key := "%d:%d" % [ref[0], ref[1]]
		var now := Time.get_ticks_msec()
		if now - int(_compel_clock.get(key, -100000)) >= int(1000.0 / COMPEL_HZ):
			_compel_clock[key] = now
			Net._compel.rpc_id(ref[1] if remote_player else 1, ref[0], ref[1], direction, strength, hold)
			compels_sent += 1
	return true


## `_compel`: the caster `sender` steers something of ours.
func on_compel(sender: int, target_type: int, target_id: int, direction: Vector3, strength: float, hold: float) -> void:
	var avatar: RemotePlayer = Net.avatars.get(sender)
	var source: Node3D = avatar.player if avatar else null
	var target: Node3D = null
	if target_type == NetRef.PLAYER and target_id == Net.my_id():
		if not Net.pvp or Net.pvp_link.yielding:
			return
		target = Net.local_player()
	elif Net.is_host and (target_type == NetRef.DUMMY or target_type == NetRef.PROP):
		target = Net.node_of(target_type, target_id)
	if target == null:
		return
	compels_received += 1
	# A little longer than the steering's own refresh: updates come 15 times a second.
	NenEffects.of(target).set_compel(direction, clampf(strength, 0.0, 1.0), source, clampf(hold, 0.15, 0.5) + 0.1)


# --- Mirroring lasting effects ------------------------------------------------------------

## NenEffects.net_mirror_hook: an effect on a body this machine owns started,
## strengthened or ended.
func _on_mirror(fx: NenEffects, effect: StringName, entry: Dictionary) -> void:
	if not Net.online or _applying_mirror or Net.roster.size() < 2:
		return
	var ref: Array = Net.ref_of(fx.body)
	var own: bool = (ref[0] == NetRef.PLAYER and ref[1] == Net.my_id()) \
		or (Net.is_host and (ref[0] == NetRef.DUMMY or ref[0] == NetRef.PROP))
	if not own:
		return
	if entry.is_empty():
		Net._fx.rpc(ref[0], ref[1], effect, 0.0, 0.0, 0, 0, fx.tint)
	else:
		var source: Variant = entry.get("source")
		var src: Array = Net.ref_of(source as Node3D if is_instance_valid(source) else null)
		Net._fx.rpc(ref[0], ref[1], effect, float(entry.strength), float(entry.left), src[0], src[1], fx.tint)
	fx_sent += 1


## `_fx`: a lasting effect on `sender`'s body (or the host's dummy or prop).
func on_fx(sender: int, target_type: int, target_id: int, effect: StringName, strength: float, left: float,
		source_type: int, source_id: int, tint: Color) -> void:
	var node: Node3D = null
	if target_type == NetRef.PLAYER:
		if target_id != sender:
			return # Only the body's own machine speaks for it.
		var avatar: RemotePlayer = Net.avatars.get(sender)
		node = avatar.player if avatar else null
	elif sender == 1:
		node = Net.node_of(target_type, target_id)
	if node == null or not effect in NenEffects.LASTING:
		return
	fx_received += 1
	var fx := NenEffects.of(node)
	_applying_mirror = true
	NenEffects.mirroring = true # The owner already applied diminishing returns.
	if strength <= 0.0:
		fx.clear(effect)
	else:
		fx.apply(effect, strength, left, Net.node_of(source_type, source_id), tint)
	NenEffects.mirroring = false
	_applying_mirror = false
