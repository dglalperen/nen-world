extends Node
## Autoload "Net": playing together in the same valley over LAN or the
## internet (Godot's high-level multiplayer on ENet).
##
## One player hosts (a port), up to three join (IP + port). Every player keeps
## full control of their own body: each sends snapshots of themselves
## (NetSnapshot, 30 Hz, unreliable-ordered) and reliable time-stamped events
## (Ren burst, strike, Ko release, Ken giving out, Hatsu use); the host
## relays them to the others. Everyone else is a puppet (RemotePlayer) played
## back ~100 ms in the past. A co-op / sparring sandbox, not a competitive
## game: nothing is validated beyond the protocol version.
##
## Sparring between players (host setting `pvp`, on by default): blows and
## Hatsu reach other players. The attacker's machine finds the hit, the
## defender's machine resolves it against the real aura and guard, everyone
## sees the result (NetPvp). Hatsu: designs travel in the profile, use is
## replayed on puppets, contacts are decided by the caster and applied by the
## one they reach, lasting effects are mirrored (NetHatsu). Training dummies
## and loose props are the host's; clients show them (NetWorld).
##
## Free training only: the apprenticeship is single-player, so starting one
## ends the session (Progress.replaced) and the entry points refuse while
## Progress.data isn't the sandbox.
##
## Protocol (PROTOCOL): client -> host `_hello(protocol, name)`; host -> all
## `_roster({id: name})` on every join and leave (or `_refuse(reason)`); every
## peer -> all `_snapshot(bytes)`, `_event(kind, time_ms, data)` and
## `_profile({name, stats, design, design_key, hatsu_category, look})` (on join and
## whenever they change). Protocol 2 adds: host -> all `_rules({pvp})`;
## `_hit` / `_hit_result` (NetPvp); `_effect`, `_compel`, `_fx` (NetHatsu);
## `_world`, `_wanderers`, `_dummy_hit`, `_dummy_struck`, `_dummy_spar`, `_prop_push`
## (NetWorld); `_notice_all(text)`.
##
## Offline costs nothing: no processing until a session starts.

signal state_changed(state: int)
signal roster_changed
signal peer_joined(id: int, player_name: String)
signal peer_left(id: int, player_name: String)
## A short message for the player (NetHud shows it as a toast).
signal notice(text: String)
## Test synchronisation (autotest suites): `label` sent by peer `id`.
signal marker_received(id: int, label: String)
## The host's rules changed (sparring between players on or off).
signal rules_changed

enum State { OFFLINE, HOSTING, CONNECTING, CONNECTED }

const PROTOCOL := 2
const DEFAULT_PORT := 24680
const MAX_PLAYERS := 4
const SNAPSHOT_HZ := 30.0
const CONFIG_PATH := "user://net.cfg"
const NAME_LENGTH := 20
const HELLO_TIMEOUT := 6.0
## ENet channels (in the @rpc lines): 1 snapshots and the world, 2 everything
## reliable, 3 steering (compel).

var state := State.OFFLINE
var player_name := ""
var last_ip := "127.0.0.1"
var last_port := DEFAULT_PORT
## Peer id -> display name, everyone in the session (self included).
var roster := {}
## Peer id -> RemotePlayer.
var avatars := {}
## A joining player appears beside the host (off for scripted tests).
var place_on_join := true
## Prints bandwidth every second (autotest runs, or --net-log).
var verbose := false
## Bytes per second over the last full second (ENet totals, headers included).
var bytes_up := 0
var bytes_down := 0
## Snapshot payload size (bytes) of the last one sent.
var snapshot_size := 0
## Sparring between players: blows and Hatsu reach other players. The host
## decides (set_pvp); everyone follows its `_rules`.
var pvp := true
## The session's helpers (made by _begin, dropped by leave).
var pvp_link: NetPvp
var hatsu_link: NetHatsu
var world: NetWorld
## Reliable events sent in the last second (bandwidth log).
var _events_sent := 0
var _events_second := 0

var _peer: ENetMultiplayerPeer
var _local: Player
var _seq := 0
var _hud: NetHud
var _container: Node3D
var _waiting_hello := {}
var _placed := false
var _second := 0.0
var _sent_snapshots := 0
var _join_target := ""
var _tick_clock := 0.0
var _tick_real_ms := -1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Runs after the players (default priority) so a snapshot holds this tick.
	process_physics_priority = 100
	set_physics_process(false)
	set_process(false)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--autotest=") or arg == "--net-log":
			verbose = true
	_load_config()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	notice.connect(_on_notice)
	var store := get_node_or_null(^"/root/Progress")
	if store:
		store.replaced.connect(_on_progress_replaced)
	AppearanceStore.hub().changed.connect(func(_look: Appearance) -> void: _send_profile())


var online: bool:
	get: return state == State.HOSTING or state == State.CONNECTED

var is_host: bool:
	get: return state == State.HOSTING


## Multiplayer is for free training only.
func can_play() -> bool:
	var store := get_node_or_null(^"/root/Progress")
	return store == null or store.data.sandbox


func my_id() -> int:
	return multiplayer.get_unique_id() if state != State.OFFLINE else 1


# --- Session ------------------------------------------------------------------

func host(port: int = DEFAULT_PORT, name_: String = "") -> Error:
	leave(true)
	if not can_play():
		notice.emit("Multiplayer is open in Free training only")
		return ERR_UNAVAILABLE
	_set_name(name_)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		notice.emit("Could not host on port %d (%s)" % [port, error_string(err)])
		return err
	_peer = peer
	multiplayer.multiplayer_peer = peer
	last_port = port
	_save_config()
	roster = {1: player_name}
	_begin(State.HOSTING)
	var addresses := local_addresses()
	notice.emit("Hosting on port %d%s" % [port, ("  ·  " + ", ".join(addresses)) if not addresses.is_empty() else ""])
	roster_changed.emit()
	return OK


func join(address: String, port: int = DEFAULT_PORT, name_: String = "") -> Error:
	leave(true)
	if not can_play():
		notice.emit("Multiplayer is open in Free training only")
		return ERR_UNAVAILABLE
	_set_name(name_)
	address = address.strip_edges()
	if address.is_empty():
		address = "127.0.0.1"
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		notice.emit("Could not connect to %s:%d (%s)" % [address, port, error_string(err)])
		return err
	_peer = peer
	multiplayer.multiplayer_peer = peer
	last_ip = address
	last_port = port
	_save_config()
	_join_target = "%s:%d" % [address, port]
	_begin(State.CONNECTING)
	notice.emit("Connecting to %s…" % _join_target)
	return OK


## Ends the session (quietly with `silent`).
func leave(silent := false) -> void:
	if state == State.OFFLINE and _peer == null:
		return
	var was := state
	_unbind_local()
	for id: int in avatars.keys():
		_despawn(id)
	roster.clear()
	_waiting_hello.clear()
	if _peer:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	state = State.OFFLINE
	_uninstall()
	set_physics_process(false)
	set_process(false)
	if _container and is_instance_valid(_container):
		_container.queue_free()
	_container = null
	if not silent and was != State.OFFLINE:
		notice.emit("Left the session")
	state_changed.emit(state)
	roster_changed.emit()


func _begin(new_state: State) -> void:
	state = new_state
	_seq = 0
	_placed = not place_on_join or new_state == State.HOSTING
	_ensure_hud()
	_install()
	set_physics_process(true)
	set_process(true)
	state_changed.emit(state)


## The helpers and their hooks into combat, Hatsu and the dummies.
func _install() -> void:
	if pvp_link == null:
		pvp_link = NetPvp.new()
		hatsu_link = NetHatsu.new()
		world = NetWorld.new()
	pvp_link.install()
	hatsu_link.install()
	world.install()


func _uninstall() -> void:
	if pvp_link:
		pvp_link.uninstall()
		hatsu_link.uninstall()
		world.uninstall()
	pvp_link = null
	hatsu_link = null
	world = null


## The clock snapshots and events are stamped with, and remote playback runs
## on: physics ticks, in ms. Unlike the wall clock it advances exactly one
## step per tick, so a body's position always matches its time stamp even
## when a slow frame runs several ticks back to back.
static func clock_ms() -> float:
	return Engine.get_physics_frames() * 1000.0 / Engine.physics_ticks_per_second


## When a packet arrives, on the tick clock: the last tick's time plus the
## real time since it. (Arrivals are handled between frames; after a slow
## frame the tick clock lags until its catch-up ticks run, so it alone would
## make packets look early.)
func arrival_ms() -> float:
	if _tick_real_ms < 0.0:
		return clock_ms()
	return _tick_clock + (Time.get_ticks_usec() / 1000.0 - _tick_real_ms)


func local_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for address in IP.get_local_addresses():
		if address.contains(":") or address.begins_with("127.") or address.begins_with("169.254."):
			continue
		out.append(address)
	return out


## Round-trip time (ms) to `id` (from the host), or to the host (from a client).
func ping_ms(id: int) -> int:
	if _peer == null:
		return -1
	var target := id if is_host else 1
	if target == my_id():
		return 0
	var packet := _peer.get_peer(target)
	if packet == null:
		return -1
	return int(packet.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


## Test synchronisation: tells every other peer `label` (reliable).
func send_marker(label: String) -> void:
	if online:
		_marker.rpc(label)


# --- Multiplayer callbacks ------------------------------------------------------

func _on_peer_connected(id: int) -> void:
	if is_host:
		_waiting_hello[id] = HELLO_TIMEOUT
		_steady(id)


## ENet thins out unreliable packets when the round-trip time wobbles (its
## packet throttle). Snapshots are tiny and a hitch (loading, a slow frame)
## shouldn't cost them, so the throttle is held fully open.
func _steady(id: int) -> void:
	var packet := _peer.get_peer(id) if _peer else null
	if packet:
		packet.throttle_configure(5000, 32, 0)


func _on_peer_disconnected(id: int) -> void:
	_waiting_hello.erase(id)
	if is_host and roster.has(id):
		var old := roster.duplicate()
		roster.erase(id)
		_roster.rpc(roster)
		_apply_roster(old, roster)
	elif avatars.has(id):
		_despawn(id)


func _on_connected_to_server() -> void:
	_steady(1)
	_hello.rpc_id(1, PROTOCOL, player_name)


func _on_connection_failed() -> void:
	var target := _join_target
	leave(true)
	notice.emit("Could not reach %s" % target)


func _on_server_disconnected() -> void:
	leave(true)
	notice.emit("The host ended the session")


func _on_progress_replaced(data: NenProgress) -> void:
	if state != State.OFFLINE and not data.sandbox:
		leave(true)
		notice.emit("The apprenticeship is single-player: left the session")


# --- RPCs --------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable", 2)
func _hello(protocol: int, name_: String) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	_waiting_hello.erase(id)
	if protocol != PROTOCOL:
		_refuse.rpc_id(id, "Different game versions: this valley speaks network version %d, your game %d. Update both to the same version." % [PROTOCOL, protocol])
		_kick_later(id)
		return
	if roster.size() >= MAX_PLAYERS:
		_refuse.rpc_id(id, "The valley is full (%d players)" % MAX_PLAYERS)
		_kick_later(id)
		return
	var old := roster.duplicate()
	roster[id] = _unique_name(_clean_name(name_), id)
	_roster.rpc(roster)
	_apply_roster(old, roster)


@rpc("authority", "call_remote", "reliable", 2)
func _roster(new_roster: Dictionary) -> void:
	var clean := {}
	for id: Variant in new_roster:
		if typeof(id) == TYPE_INT:
			clean[id] = _clean_name(str(new_roster[id]))
	var old := roster.duplicate()
	roster = clean
	if state == State.CONNECTING and roster.has(my_id()):
		state = State.CONNECTED
		player_name = roster[my_id()]
		notice.emit("Joined %s's valley" % roster.get(1, "the host"))
		state_changed.emit(state)
	_apply_roster(old, roster)


@rpc("authority", "call_remote", "reliable", 2)
func _refuse(reason: String) -> void:
	leave(true)
	notice.emit("Refused: " + reason)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _snapshot(bytes: PackedByteArray) -> void:
	var avatar: RemotePlayer = avatars.get(multiplayer.get_remote_sender_id())
	if avatar:
		avatar.push_snapshot(bytes)
		if not _placed and multiplayer.get_remote_sender_id() == 1:
			_place_beside(avatar)


@rpc("any_peer", "call_remote", "reliable", 2)
func _event(kind: int, time_ms: float, data: Array) -> void:
	var avatar: RemotePlayer = avatars.get(multiplayer.get_remote_sender_id())
	if avatar and kind >= 0 and kind < RemotePlayer.Event.size():
		avatar.push_event(time_ms, kind, data)


@rpc("any_peer", "call_remote", "reliable", 2)
func _profile(profile: Dictionary) -> void:
	var avatar: RemotePlayer = avatars.get(multiplayer.get_remote_sender_id())
	if avatar:
		avatar.apply_profile(profile)


@rpc("any_peer", "call_remote", "reliable", 2)
func _marker(label: String) -> void:
	marker_received.emit(multiplayer.get_remote_sender_id(), label)


@rpc("authority", "call_remote", "reliable", 2)
func _rules(rules: Dictionary) -> void:
	_apply_rules(bool(rules.get("pvp", true)))


@rpc("any_peer", "call_remote", "reliable", 2)
func _notice_all(text: String) -> void:
	var clean := ""
	for c in text.substr(0, 80):
		if c.unicode_at(0) >= 32:
			clean += c
	notice.emit(clean)


# Blows between players (NetPvp) ------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable", 2)
func _hit(attacker_type: int, attacker_id: int, data: PackedByteArray, caption: String) -> void:
	if pvp_link and _sender_may_be(attacker_type, attacker_id):
		pvp_link.on_hit(attacker_type, attacker_id, data, caption)


@rpc("any_peer", "call_remote", "reliable", 2)
func _hit_result(attacker_type: int, attacker_id: int, data: PackedByteArray, caption: String) -> void:
	if pvp_link:
		pvp_link.on_hit_result(multiplayer.get_remote_sender_id(), attacker_type, attacker_id, data, caption)


# Hatsu between players (NetHatsu) ------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable", 2)
func _effect(target_type: int, target_id: int, data: PackedByteArray) -> void:
	if hatsu_link:
		hatsu_link.on_effect(multiplayer.get_remote_sender_id(), target_type, target_id, data)


@rpc("any_peer", "call_remote", "unreliable_ordered", 3)
func _compel(target_type: int, target_id: int, direction: Vector3, strength: float, hold: float) -> void:
	if hatsu_link:
		hatsu_link.on_compel(multiplayer.get_remote_sender_id(), target_type, target_id, direction, strength, hold)


@rpc("any_peer", "call_remote", "reliable", 2)
func _fx(target_type: int, target_id: int, effect: StringName, strength: float, left: float,
		source_type: int, source_id: int, tint: Color) -> void:
	if hatsu_link:
		hatsu_link.on_fx(multiplayer.get_remote_sender_id(), target_type, target_id, effect, strength, left,
			source_type, source_id, tint)


# The shared world (NetWorld) ------------------------------------------------------------

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _world(data: PackedByteArray) -> void:
	if world:
		world.on_state(data)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _wanderers(data: PackedByteArray) -> void:
	if world:
		world.on_wanderers(data)


@rpc("any_peer", "call_remote", "reliable", 2)
func _dummy_hit(index: int, region: int, data: PackedByteArray, caption: String) -> void:
	if world and is_host:
		world.on_dummy_hit(multiplayer.get_remote_sender_id(), index, region, data, caption)


@rpc("authority", "call_remote", "reliable", 2)
func _dummy_struck(index: int, hit_data: PackedByteArray, result_data: PackedByteArray, caption: String) -> void:
	if world:
		world.on_dummy_struck(index, hit_data, result_data, caption)


@rpc("any_peer", "call_remote", "reliable", 2)
func _dummy_spar(index: int, on: bool) -> void:
	if world and is_host:
		world.on_dummy_spar(multiplayer.get_remote_sender_id(), index, on)


@rpc("any_peer", "call_remote", "reliable", 2)
func _prop_push(index: int, impulse: Vector3, point: Vector3) -> void:
	if world and is_host:
		world.on_prop_push(index, impulse, point)


## A blow from a player must come from that player; dummies only from the host.
func _sender_may_be(kind: int, id: int) -> bool:
	var sender := multiplayer.get_remote_sender_id()
	match kind:
		NetRef.PLAYER: return id == sender
		NetRef.DUMMY: return sender == 1
	return false


# --- Rules, names of bodies ------------------------------------------------------------

## Host: turns sparring between players on or off for everyone.
func set_pvp(on: bool) -> void:
	if state != State.OFFLINE and not is_host:
		return
	_apply_rules(on)
	if is_host and roster.size() > 1:
		_rules.rpc({"pvp": pvp})


func _apply_rules(on: bool) -> void:
	var changed := on != pvp
	pvp = on
	for id: int in avatars:
		var avatar: RemotePlayer = avatars[id]
		if avatar and avatar.hurtbox:
			avatar.hurtbox.set_enabled(pvp)
	if changed:
		if state != State.OFFLINE:
			notice.emit("Sparring between players is %s" % ("on" if pvp else "off"))
		rules_changed.emit()


## The local player (null until there is one).
func local_player() -> Player:
	return _local if _bind_local() else null


## How the network names `node` (NetRef): [kind, id].
func ref_of(node: Node) -> Array:
	if node == null or not is_instance_valid(node):
		return [NetRef.NONE, 0]
	if node == _local:
		return [NetRef.PLAYER, my_id()]
	if node is NetHurtbox:
		return [NetRef.PLAYER, (node as NetHurtbox).peer_id]
	if node is Player and (node as Player).remote:
		var driver := node.get_node_or_null(^"Net") as RemotePlayer
		return [NetRef.PLAYER, driver.peer_id] if driver else [NetRef.NONE, 0]
	if world:
		var index := world.index_of_dummy(node)
		if index >= 0:
			return [NetRef.DUMMY, index]
		index = world.index_of_prop(node)
		if index >= 0:
			return [NetRef.PROP, index]
	return [NetRef.NONE, 0]


## The body `kind`/`id` names here (null if none): our own player, another's
## puppet, a dummy, a prop.
func node_of(kind: int, id: int) -> Node3D:
	match kind:
		NetRef.PLAYER:
			if id == my_id():
				return local_player()
			var avatar: RemotePlayer = avatars.get(id)
			return avatar.player if avatar and is_instance_valid(avatar.player) else null
		NetRef.DUMMY:
			return world.dummy(id) if world else null
		NetRef.PROP:
			return world.prop(id) if world else null
	return null


## Tells everyone else a short line (their toast).
func send_notice(text: String) -> void:
	if online and roster.size() > 1:
		_notice_all.rpc(text)


# --- Roster and avatars --------------------------------------------------------------

func _apply_roster(old: Dictionary, now: Dictionary) -> void:
	var me := my_id()
	for id: int in now:
		if id == me:
			continue
		if not avatars.has(id):
			_spawn(id, now[id])
			_profile.rpc_id(id, _my_profile())
			if is_host:
				_rules.rpc_id(id, {"pvp": pvp})
			if old.has(me) or is_host:
				notice.emit("%s joined" % now[id])
			peer_joined.emit(id, now[id])
		elif avatars[id].display_name != now[id]:
			avatars[id].set_display_name(now[id])
	for id: int in old:
		if not now.has(id) and id != me:
			_despawn(id)
			notice.emit("%s left" % old[id])
			peer_left.emit(id, old[id])
	roster_changed.emit()


func _spawn(id: int, display_name: String) -> void:
	if _container == null or not is_instance_valid(_container):
		_container = Node3D.new()
		_container.name = "NetAvatars"
		_container.process_mode = Node.PROCESS_MODE_ALWAYS
		var scene := get_tree().current_scene
		(scene if scene else get_tree().root).add_child(_container)
	avatars[id] = RemotePlayer.spawn(_container, id, display_name)


func _despawn(id: int) -> void:
	var avatar: RemotePlayer = avatars.get(id)
	avatars.erase(id)
	if avatar and is_instance_valid(avatar) and is_instance_valid(avatar.player):
		avatar.player.queue_free()


## A joining player appears beside the host, on a free spot.
func _place_beside(avatar: RemotePlayer) -> void:
	var host_state := avatar.buffer.newest()
	if host_state == null or not _bind_local():
		return
	_placed = true
	var ids := roster.keys()
	ids.sort()
	var slot := maxi(1, ids.find(my_id()))
	var basis := Basis(Vector3.UP, host_state.facing)
	var right := basis * Vector3.LEFT # The model faces +Z: its right is -X.
	var candidates: Array[Vector3] = []
	for d: Vector3 in [right, -right, -basis.z, basis.z]:
		candidates.append(host_state.position + d * (1.4 * slot))
	for spot in candidates:
		if _fits(spot):
			_local.teleport(spot, host_state.facing)
			_local.camera_rig.set_view(host_state.facing + PI, deg_to_rad(-12))
			return


func _fits(feet: Vector3) -> bool:
	var collision := _local.get_node_or_null(^"Collision") as CollisionShape3D
	if collision == null:
		return true
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collision.shape
	query.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * (collision.position.y + 0.05))
	query.collision_mask = _local.collision_mask
	query.exclude = [_local.get_rid()]
	return _local.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


# --- Sending ----------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_tick_clock = clock_ms()
	_tick_real_ms = Time.get_ticks_usec() / 1000.0
	if not online:
		return
	if world:
		world.tick(delta)
	if hatsu_link and roster.size() > 1 and _bind_local():
		hatsu_link.poll_classic(_local.nen)
	var every := maxi(1, roundi(Engine.physics_ticks_per_second / SNAPSHOT_HZ))
	if roster.size() > 1 and Engine.get_physics_frames() % every == 0 and _bind_local():
		var now := clock_ms()
		_seq += 1
		var bytes := RemotePlayer.capture(_local, _seq, now).encode()
		snapshot_size = bytes.size()
		_sent_snapshots += 1
		_snapshot.rpc(bytes)


func _process(delta: float) -> void:
	for id: int in _waiting_hello.keys():
		_waiting_hello[id] -= delta
		if _waiting_hello[id] <= 0.0:
			_waiting_hello.erase(id)
			if _peer:
				_peer.disconnect_peer(id)
	_second += delta
	if _second >= 1.0 and _peer and _peer.host:
		_second = 0.0
		bytes_up = int(_peer.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA))
		bytes_down = int(_peer.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA))
		_events_second = _events_sent
		if verbose and online:
			print("[net] id=%d peers=%d up=%d B/s down=%d B/s snapshots=%d/s (%d B) events=%d/s world=%d B%s" % [
				my_id(), roster.size(), bytes_up, bytes_down, _sent_snapshots, snapshot_size, _events_second,
				world.last_size if world else 0, "" if pvp else " pvp=off"])
		_sent_snapshots = 0
		_events_sent = 0


## Finds the local player and listens to the moments worth sending.
func _bind_local() -> bool:
	if _local and is_instance_valid(_local) and _local.is_inside_tree():
		return true
	_local = get_tree().get_first_node_in_group("player") as Player
	if _local == null or _local.nen == null or _local.nen.aura == null or _local.combat == null:
		_local = null
		return false
	var nen := _local.nen
	nen.ren_burst.connect(_on_local_ren_burst)
	nen.ken_broke.connect(_on_local_ken_broke)
	nen.flow.ko_spent.connect(_on_local_ko_spent)
	nen.stats_changed.connect(_send_profile)
	nen.type_changed.connect(_on_local_type_changed)
	nen.hatsu_changed.connect(_on_local_hatsu_changed)
	nen.design_changed.connect(_on_local_design_changed)
	_local.combat.strike_started.connect(_on_local_strike)
	_send_profile()
	return true


func _unbind_local() -> void:
	if _local and is_instance_valid(_local):
		var nen := _local.nen
		for pair: Array in [[nen.ren_burst, _on_local_ren_burst], [nen.ken_broke, _on_local_ken_broke],
				[nen.flow.ko_spent, _on_local_ko_spent], [nen.stats_changed, _send_profile],
				[nen.type_changed, _on_local_type_changed], [_local.combat.strike_started, _on_local_strike],
				[nen.hatsu_changed, _on_local_hatsu_changed], [nen.design_changed, _on_local_design_changed]]:
			var sig: Signal = pair[0]
			if sig.is_connected(pair[1]):
				sig.disconnect(pair[1])
	_local = null


## Sends a reliable event stamped with our clock (RemotePlayer.Event).
func send_event(kind: int, data: Array) -> void:
	if online and roster.size() > 1:
		_event.rpc(kind, clock_ms(), data)
		_events_sent += 1


func _send_event(kind: int, data: Array) -> void:
	send_event(kind, data)


func _on_local_ren_burst(strength: float) -> void:
	_send_event(RemotePlayer.Event.REN_BURST, [strength])


func _on_local_ken_broke() -> void:
	_send_event(RemotePlayer.Event.KEN_BROKE, [])


func _on_local_ko_spent(charge: float) -> void:
	_send_event(RemotePlayer.Event.KO_SPENT, [charge])


func _on_local_strike(move: StrikeMove) -> void:
	_send_event(RemotePlayer.Event.STRIKE, [move.kind])


func _on_local_type_changed(_type: int) -> void:
	_send_profile()


func _on_local_hatsu_changed(technique: HatsuTechnique) -> void:
	_send_profile()
	if hatsu_link:
		hatsu_link.bind_technique(technique)


func _on_local_design_changed(_design: HatsuDesign) -> void:
	_send_profile()


func _send_profile() -> void:
	if online and roster.size() > 1:
		_profile.rpc(_my_profile())


func _my_profile() -> Dictionary:
	var profile := {"name": player_name}
	# How the player looks (Appearance.to_dict); older peers ignore the key.
	profile["look"] = AppearanceStore.current().to_dict()
	if _bind_local():
		var stats := {}
		var source := _local.nen.aura.stats
		for property in source.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				stats[property.name] = source.get(property.name)
		profile["stats"] = stats
		if hatsu_link:
			hatsu_link.add_to_profile(profile, _local.nen)
	return profile


# --- Names and config -----------------------------------------------------------------

func _set_name(name_: String) -> void:
	var clean := _clean_name(name_)
	if not clean.is_empty():
		player_name = clean
	if player_name.is_empty():
		player_name = "Hunter %d" % (randi() % 900 + 100)


static func _clean_name(text: String) -> String:
	var out := ""
	for c in text.strip_edges():
		if c.unicode_at(0) >= 32:
			out += c
	return out.substr(0, NAME_LENGTH).strip_edges()


func _unique_name(name_: String, id: int) -> String:
	if name_.is_empty():
		name_ = "Hunter %d" % (id % 1000)
	var taken := roster.values()
	var candidate := name_
	var n := 2
	while candidate in taken:
		candidate = "%s %d" % [name_, n]
		n += 1
	return candidate


func _kick_later(id: int) -> void:
	await get_tree().create_timer(0.5, true, false, true).timeout
	if _peer and is_host:
		_peer.disconnect_peer(id)


func _on_notice(text: String) -> void:
	_ensure_hud()
	_hud.toast(text)
	if verbose:
		print("[net] notice: ", text)


func _ensure_hud() -> void:
	if _hud == null or not is_instance_valid(_hud):
		_hud = NetHud.new()
		_hud.name = "NetHud"
		add_child(_hud)


func _load_config() -> void:
	var file := ConfigFile.new()
	if file.load(CONFIG_PATH) == OK:
		player_name = _clean_name(str(file.get_value("net", "name", "")))
		last_ip = str(file.get_value("net", "ip", last_ip))
		last_port = int(file.get_value("net", "port", DEFAULT_PORT))


func _save_config() -> void:
	if verbose:
		return # Scripted runs leave the player's settings alone.
	var file := ConfigFile.new()
	file.set_value("net", "name", player_name)
	file.set_value("net", "ip", last_ip)
	file.set_value("net", "port", last_port)
	file.save(CONFIG_PATH)


func _exit_tree() -> void:
	leave(true)
