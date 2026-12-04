class_name NetWorld
extends RefCounted
## The shared valley, kept simple (Net owns one while online): the host
## simulates the training dummies and the loose props; clients show them.
##
## Bodies are named by index in lists sorted by scene path, built once per
## session from the same scene on every machine (props made later, debris
## and conjured things, stay local).
##
## Dummies: a client's dummies are puppets (TrainingDummy.net_puppet). The
## host sends each one's state ~10 Hz (health, guarded region, down, the
## sparring phase and arm, the rest pose) and every blow it takes
## (`_dummy_struck`: damage number, spark, jolt). Each machine runs the spring
## itself from those jolts, so a hit wobbles at once and the same way
## everywhere. A client's own blow on a dummy is predicted (number and jolt
## at once) and sent to the host (`_dummy_hit`), who resolves it. Sparring
## started on a client starts on the host's dummy with that client's puppet
## as the partner; its counters go to that client like any blow.
##
## Wanderers (WandererSpawner): the host's are the real ones; with the
## state it sends each wanderer's seed and net_state() (`_wanderers`), and a
## client's spawner shows puppets made from the same seed.
##
## Props: on a client they don't simulate (custom integrator, no gravity,
## held in place) and follow the host's transforms (~10 Hz, only the ones
## that moved, eased between updates). They stay unfrozen rigid bodies so
## fists and every Hatsu carrier still reach them. A client's blow, its
## Hatsu and the push of its body walking into one are sent to the host, who
## moves the prop.

const SEND_HZ := 10.0
## Every prop is sent at least this often, moving or not (s).
const REFRESH := 2.0
## A prop counts as moved past this (m / radians).
const MOVED := 0.004
const TURNED := 0.01
## A client sends the pushes its props took at most this often.
const PUSH_HZ := 12.0

## Peer whose forwarded blow or effect the host is resolving (0 = none),
## and whether that peer already showed it (its own predicted blow).
var forwarding := 0
var forward_shown := false
## Bytes of the last world message, and counters.
var last_size := 0
## Size of the last `_wanderers` packet (logs).
var wanderers_size := 0
var _wanderers_sent: Variant = null
var _wanderers_count := -1
var sent := 0
var received := 0
var dummy_hits_sent := 0
var dummy_hits_resolved := 0
var prop_pushes_sent := 0

## Tsumugi and the wanderers' bouts (host-only partners, seen by all).
var partners := NetPartners.new()
var dummies: Array[TrainingDummy] = []
var props: Array[RigidBody3D] = []
var _scene: Node
var _clock := 0.0
var _refresh := 0.0
var _sent_xf := {}
## Client: per prop index its own settings, given back after the session.
var _freeze := {}
## Client: per prop index [from Transform3D, to Transform3D, t 0..1].
var _ease := {}
## Client: per prop index where the host last put it.
var _held_xf := {}
## Client: momentum our own body gave props here (walking into one), per
## index, sent to the host a few times a second; and the props it touched
## lately (seconds left). Only those count: props eased into each other here
## get pushed apart by the solver, and that must not go back to the host.
var _pushes := {}
var _touched := {}
var _push_clock := 0.0
var _strike_seen: Strike
var _hit_listeners := {}


func install() -> void:
	TrainingDummy.net_strike_hook = _on_dummy_strike
	TrainingDummy.net_spar_hook = _on_dummy_spar
	PlayerCombat.prop_push_hook = _on_prop_push


func uninstall() -> void:
	TrainingDummy.net_strike_hook = Callable()
	TrainingDummy.net_spar_hook = Callable()
	PlayerCombat.prop_push_hook = Callable()
	_release()


## Builds the lists for the current scene (again if it changed).
func ensure() -> void:
	var scene := Net.get_tree().current_scene
	if scene == _scene and scene != null:
		return
	_release()
	_scene = scene
	if scene == null:
		return
	var found_dummies: Array[Node] = Net.get_tree().get_nodes_in_group(&"training_dummy")
	found_dummies.sort_custom(func(a: Node, b: Node) -> bool: return str(a.get_path()) < str(b.get_path()))
	for node in found_dummies:
		if node is TrainingDummy:
			dummies.append(node)
	var found_props: Array[Node] = scene.find_children("*", "RigidBody3D", true, false)
	found_props.sort_custom(func(a: Node, b: Node) -> bool: return str(a.get_path()) < str(b.get_path()))
	for node in found_props:
		var rigid := node as RigidBody3D
		if rigid.freeze or rigid is HeldObject or _under_player(rigid):
			continue
		props.append(rigid)
		if props.size() >= 255:
			break
	if not Net.is_host:
		for dummy in dummies:
			dummy.net_puppet = true
		for i in props.size():
			var rigid := props[i]
			_freeze[i] = [rigid.custom_integrator, rigid.gravity_scale]
			rigid.custom_integrator = true
			rigid.gravity_scale = 0.0
			PhysicsServer3D.body_set_force_integration_callback(rigid.get_rid(), _on_prop_integrate, i)
			_held_xf[i] = rigid.global_transform
	else:
		for dummy in dummies:
			var listener := _on_host_dummy_hit.bind(dummy)
			dummy.hit_taken.connect(listener)
			_hit_listeners[dummy] = listener
	partners.collect(scene)
	if Net.verbose:
		print("[net] world: %d dummies, %d props, %d partners (%s)" % [dummies.size(), props.size(),
			partners.tsumugis.size(), "host" if Net.is_host else "client"])


static func _under_player(node: Node) -> bool:
	var n := node.get_parent()
	while n:
		if n is Player or n.name == &"NetAvatars":
			return true
		n = n.get_parent()
	return false


## Hands everything back (session over).
func _release() -> void:
	partners.release()
	var spawner := _wanderer_spawner() if Net.is_inside_tree() else null
	if spawner and spawner.has_method(&"net_clear"):
		spawner.call(&"net_clear")
	for dummy in dummies:
		if is_instance_valid(dummy):
			dummy.net_puppet = false
			var listener: Variant = _hit_listeners.get(dummy)
			if listener is Callable and dummy.hit_taken.is_connected(listener):
				dummy.hit_taken.disconnect(listener)
	_hit_listeners.clear()
	for i: int in _freeze:
		if i < props.size() and is_instance_valid(props[i]):
			PhysicsServer3D.body_set_force_integration_callback(props[i].get_rid(), Callable())
			props[i].custom_integrator = _freeze[i][0]
			props[i].gravity_scale = _freeze[i][1]
	dummies.clear()
	props.clear()
	_freeze.clear()
	_ease.clear()
	_held_xf.clear()
	_pushes.clear()
	_touched.clear()
	_sent_xf.clear()
	_scene = null


func index_of_dummy(node: Node) -> int:
	return dummies.find(node as TrainingDummy) if node is TrainingDummy else -1


func index_of_prop(node: Node) -> int:
	return props.find(node as RigidBody3D) if node is RigidBody3D else -1


func dummy(index: int) -> TrainingDummy:
	return dummies[index] if index >= 0 and index < dummies.size() and is_instance_valid(dummies[index]) else null


func prop(index: int) -> RigidBody3D:
	return props[index] if index >= 0 and index < props.size() and is_instance_valid(props[index]) else null


# --- Every tick -----------------------------------------------------------------------

func tick(delta: float) -> void:
	ensure()
	partners.tick(delta)
	if Net.is_host:
		_clock += delta
		_refresh += delta
		if _clock >= 1.0 / SEND_HZ and Net.roster.size() > 1:
			_clock = 0.0
			_send_state(_refresh >= REFRESH)
			_send_wanderers()
			partners.send()
			if _refresh >= REFRESH:
				_refresh = 0.0
	else:
		_note_touched(delta)
		_ease_props(delta)
		_flush_pushes(delta)


func _send_state(everything: bool) -> void:
	var w := NetWorldState.new()
	w.time_ms = Net.clock_ms()
	for i in dummies.size():
		if is_instance_valid(dummies[i]):
			w.add_dummy(i, dummies[i].net_state())
	for i in props.size():
		var rigid := props[i]
		if not is_instance_valid(rigid):
			continue
		var xf := rigid.global_transform
		var last: Variant = _sent_xf.get(i)
		if not everything and last is Transform3D:
			var before: Transform3D = last
			var moved := before.origin.distance_to(xf.origin) > MOVED
			var turned := before.basis.get_rotation_quaternion().angle_to(xf.basis.get_rotation_quaternion()) > TURNED
			if not moved and not turned:
				continue
		_sent_xf[i] = xf
		w.add_prop(i, xf.origin, xf.basis.get_rotation_quaternion())
	var bytes := w.encode()
	last_size = bytes.size()
	sent += 1
	Net._world.rpc(bytes)


## Host: every wanderer's seed and state to the clients.
func _send_wanderers() -> void:
	var spawner := _wanderer_spawner()
	if spawner == null:
		return
	# [net id, seed, archetype, packed state] each; the whole list (a wanderer
	# missing from it is gone), sent when anything in it changed or every
	# NetPartners.RESEND s.
	var list: Array = spawner.call(&"net_list")
	var packed := PackedByteArray()
	for entry: Array in list:
		entry[3] = NetPartners.pack(entry[3])
		packed.append_array(PackedByteArray([int(entry[0]) & 0xFF]))
		packed.append_array(entry[3])
	var now := Time.get_ticks_msec() / 1000.0
	if not NetPartners.changed(_wanderers_sent, packed, now, 1) and list.size() == _wanderers_count:
		return
	_wanderers_sent = [packed, now]
	_wanderers_count = list.size()
	var bytes := var_to_bytes(list)
	wanderers_size = bytes.size()
	Net._wanderers.rpc(bytes)


## `_wanderers` (client): the host's wanderers, shown as puppets.
func on_wanderers(bytes: PackedByteArray) -> void:
	var spawner := _wanderer_spawner()
	var list: Variant = bytes_to_var(bytes)
	if spawner == null or not (list is Array):
		return
	for entry: Variant in list:
		if entry is Array and (entry as Array).size() >= 4 and entry[3] is PackedByteArray:
			entry[3] = NetPartners.unpack(entry[3])
	spawner.call(&"net_apply", list)


func _wanderer_spawner() -> Node:
	return Net.get_tree().get_first_node_in_group(&"wanderer_spawner")


## `_world` (client): the host's dummies and props.
func on_state(bytes: PackedByteArray) -> void:
	var w := NetWorldState.decode(bytes)
	if w == null:
		return
	ensure()
	received += 1
	for entry: Array in w.dummies:
		var d := dummy(entry[0])
		if d:
			d.net_apply(entry[1])
	for entry: Array in w.props:
		var rigid := prop(entry[0])
		if rigid == null:
			continue
		var to := Transform3D(Basis(entry[2] as Quaternion), entry[1])
		var from := rigid.global_transform
		if from.origin.distance_to(to.origin) > 3.0:
			from = to # Far off (just joined): no easing through the yard.
		_ease[entry[0]] = [from, to, 0.0]
		_held_xf[entry[0]] = to


## Eases each prop from where it was shown to the host's latest transform
## over one send interval; the rest stay where the host put them (a local
## shove or a bump only shows until the host's answer).
func _ease_props(delta: float) -> void:
	for i: int in _held_xf:
		var held := prop(i)
		if held == null:
			continue
		if not _ease.has(i):
			var at: Transform3D = _held_xf[i]
			if held.global_position.distance_squared_to(at.origin) > 1e-4:
				_ease[i] = [held.global_transform, at, 0.0]
	for i: int in _ease.keys():
		var rigid := prop(i)
		if rigid == null:
			_ease.erase(i)
			continue
		var e: Array = _ease[i]
		e[2] = minf(1.0, float(e[2]) + delta * SEND_HZ)
		var from: Transform3D = e[0]
		var to: Transform3D = e[1]
		var q := from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), e[2])
		rigid.global_transform = Transform3D(Basis(q), from.origin.lerp(to.origin, e[2]))
		if e[2] >= 1.0:
			_ease.erase(i)


# --- Dummies --------------------------------------------------------------------------

## TrainingDummy.net_strike_hook. Null lets the dummy resolve the blow itself.
func _on_dummy_strike(d: TrainingDummy, strike: Strike) -> Variant:
	if not Net.online:
		return null
	var attacker := strike.attacker
	if forwarding != 0:
		_strike_seen = strike
		return null # The host resolving a client's blow or Hatsu.
	if attacker is Player and (attacker as Player).remote:
		return predict(d, strike) # A remote player's blow seen here: its owner sends it.
	if Net.is_host:
		_strike_seen = strike
		return null
	# A client's own blow: shown at once, resolved by the host.
	var index := index_of_dummy(d)
	if index < 0:
		return null
	var result := predict(d, strike)
	var region := d.region_of(strike.collider, strike.shape)
	var hit := NetHit.from_strike(strike, Transform3D(d.global_basis, d.global_position))
	Net._dummy_hit.rpc_id(1, index, region, hit.encode(), strike.caption)
	dummy_hits_sent += 1
	d.apply_impulse(strike.point, strike.direction * strike.impulse, region)
	var extra := strike.caption if strike.caption != "" or strike.ko_charge <= 0.0 else "KO"
	DamageNumber.spawn(Net.get_tree().current_scene, strike.point, result, extra)
	return result


## What `strike` does to dummy `d` (no side effects).
static func predict(d: TrainingDummy, strike: Strike) -> DamageModel.Result:
	var region := d.region_of(strike.collider, strike.shape)
	var fx := NenEffects.find(d)
	var result := DamageModel.resolve(strike.base_damage, strike.attacker_density,
		d.flow.density(region) * (fx.defence_scale() if fx else 1.0), strike.strength)
	result.region = region
	return result


## `_dummy_hit` (host): a client's blow on a dummy.
func on_dummy_hit(sender: int, index: int, region: int, bytes: PackedByteArray, caption: String) -> void:
	var d := dummy(index)
	var hit := NetHit.decode(bytes, caption)
	if d == null or hit == null or not Net.is_host:
		return
	var avatar: RemotePlayer = Net.avatars.get(sender)
	var strike := hit.to_strike(Transform3D(d.global_basis, d.global_position), avatar.player if avatar else null)
	_aim_at_region(d, strike, region)
	forwarding = sender
	forward_shown = true
	d.take_strike(strike)
	forwarding = 0
	forward_shown = false
	dummy_hits_resolved += 1


## Points the strike's collider and shape at the dummy's `region` (so its
## own region_of() finds it).
static func _aim_at_region(d: TrainingDummy, strike: Strike, region: int) -> void:
	for child in d.find_children("*", "CollisionObject3D", true, false):
		var body := child as CollisionObject3D
		for owner_id in body.get_shape_owners():
			var node := body.shape_owner_get_owner(owner_id) as Node
			if node and node.has_meta("region") and int(node.get_meta("region")) == region:
				strike.collider = body
				strike.shape = body.shape_owner_get_shape_index(owner_id, 0) if body.shape_owner_get_shape_count(owner_id) > 0 else -1
				return


## The host's dummy took a blow: everyone else sees it (number, spark, jolt).
func _on_host_dummy_hit(result: DamageModel.Result, d: TrainingDummy) -> void:
	var strike := _strike_seen
	_strike_seen = null
	if strike == null or not Net.online or Net.roster.size() < 2:
		return
	var index := index_of_dummy(d)
	var frame := Transform3D(d.global_basis, d.global_position)
	var hit := NetHit.from_strike(strike, frame)
	var data := hit.encode()
	var res := NetHit.encode_result(result, hit.point, strike.ko_charge > 0.0)
	for id: int in Net.roster:
		# The client whose blow it was already showed it.
		if id != Net.my_id() and not (id == forwarding and forward_shown):
			Net._dummy_struck.rpc_id(id, index, data, res, strike.caption)


## `_dummy_struck` (client): a blow the host's dummy took.
func on_dummy_struck(index: int, hit_bytes: PackedByteArray, result_bytes: PackedByteArray, caption: String) -> void:
	var d := dummy(index)
	var hit := NetHit.decode(hit_bytes, caption)
	var decoded := NetHit.decode_result(result_bytes)
	if d == null or hit == null or decoded.is_empty():
		return
	var strike := hit.to_strike(Transform3D(d.global_basis, d.global_position), null)
	var result: DamageModel.Result = decoded[0]
	d.apply_impulse(strike.point, strike.direction * strike.impulse, result.region)
	var root := Net.get_tree().current_scene
	var extra := caption if caption != "" or hit.ko_charge <= 0.0 else "KO"
	DamageNumber.spawn(root, strike.point, result, extra)
	var power := clampf(result.damage / 60.0, 0.0, 1.0)
	HitEffect.spawn(root, strike.point, -strike.direction, clampf(0.5 + power * 0.8, 0.5, 1.3), hit.ko_charge > 0.3)
	NenSfx.strike_landed(strike, result, power)


## TrainingDummy.net_spar_hook (client): sparring is the host's dummy's.
func _on_dummy_spar(d: TrainingDummy, _partner: Node3D, on: bool) -> void:
	var index := index_of_dummy(d)
	if index >= 0:
		Net._dummy_spar.rpc_id(1, index, on)


## `_dummy_spar` (host): a client starts or stops sparring with a dummy.
func on_dummy_spar(sender: int, index: int, on: bool) -> void:
	var d := dummy(index)
	var avatar: RemotePlayer = Net.avatars.get(sender)
	if d == null or avatar == null:
		return
	if on:
		d.start_sparring(avatar.player)
	else:
		d.stop_sparring()


# --- Props ------------------------------------------------------------------------------

## PlayerCombat.prop_push_hook (client): the host moves props.
func _on_prop_push(rigid: RigidBody3D, impulse: Vector3, point: Vector3) -> bool:
	if not Net.online or Net.is_host:
		return false
	var index := index_of_prop(rigid)
	if index < 0:
		return false
	Net._prop_push.rpc_id(1, index, impulse, point)
	prop_pushes_sent += 1
	return true


## The props our body is up against (client).
func _note_touched(delta: float) -> void:
	for i: int in _touched.keys():
		_touched[i] -= delta
		if _touched[i] <= 0.0:
			_touched.erase(i)
	var me: Player = Net.local_player()
	if me == null:
		return
	for k in me.get_slide_collision_count():
		var index := index_of_prop(me.get_slide_collision(k).get_collider() as Node)
		if index >= 0:
			_touched[index] = 0.25


## A client prop's step (its custom integrator). It never moves here on its
## own; the speed our body gave it walking into it is a push for the host.
func _on_prop_integrate(state: PhysicsDirectBodyState3D, index: int) -> void:
	var v := state.linear_velocity
	if v.length_squared() > 0.0025 and _touched.has(index):
		var rigid := prop(index)
		if rigid:
			_pushes[index] = (_pushes.get(index, Vector3.ZERO) as Vector3) + v * rigid.mass
	state.linear_velocity = Vector3.ZERO
	state.angular_velocity = Vector3.ZERO


## Sends the momentum props took here since last time (client).
func _flush_pushes(delta: float) -> void:
	_push_clock += delta
	if _push_clock < 1.0 / PUSH_HZ or _pushes.is_empty():
		return
	_push_clock = 0.0
	for i: int in _pushes:
		var rigid := prop(i)
		if rigid:
			Net._prop_push.rpc_id(1, i, _pushes[i] as Vector3, rigid.global_position)
			prop_pushes_sent += 1
	_pushes.clear()


## `_prop_push` (host).
func on_prop_push(index: int, impulse: Vector3, point: Vector3) -> void:
	var rigid := prop(index)
	if rigid == null or not Net.is_host or impulse.length() > 5000.0:
		return
	rigid.sleeping = false
	rigid.apply_impulse(impulse, point - rigid.global_position)
