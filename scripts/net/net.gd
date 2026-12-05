extends Node
## Autoload "Net": playing together in the same valley over LAN or the
## internet (Godot's high-level multiplayer on ENet).
##
## One player hosts (a port, a player cap: 4 by default), the others join
## from the list of games found on the LAN (NetDiscovery) or by address.
## Every player keeps full control of their own body: each sends snapshots of
## themselves (30 Hz) and reliable time-stamped events (Ren burst, strike,
## Ko release, Ken giving out, Hatsu use, emotes, training spots); everyone
## else is a puppet (RemotePlayer) played back a little in the past. A co-op
## / sparring sandbox, not a competitive game: little is validated beyond
## the protocol version and the bounds of lag compensation.
##
## Sparring between players (host setting `pvp`, on by default): blows and
## Hatsu reach other players. The attacker's machine finds the hit, the
## defender's machine resolves it (rewound to what the attacker saw, within
## bounds), everyone sees the result (NetPvp). Hatsu: designs travel in the
## profile, use is replayed on puppets, contacts are decided by the caster
## and applied by the one they reach, lasting effects are mirrored
## (NetHatsu). Training dummies, loose props, the wanderers and Tsumugi are
## the host's; clients show them (NetWorld, NetPartners). The time of day and
## the weather follow the host's.
##
## Free training only: the apprenticeship is single-player, so starting one
## ends the session (Progress.replaced) and the entry points refuse while
## Progress.data isn't the sandbox.
##
## Joining (protocol 3): the handshake runs in SceneMultiplayer's
## authentication step, before any RPC, so a version mismatch is always
## caught with a clear message (both ways): the client sends {game,
## protocol, name, token}; the host answers {ok} or {refuse: reason} (full,
## other version, removed). The token is this game's for this run: a client
## that lost its connection reconnects on its own for RECONNECT_FOR seconds
## and the host gives it back its name. The host says goodbye (`_bye`) when
## it closes, a client when it leaves (`_leaving`), so a lost connection is
## told apart from a goodbye. The host can remove a player (kick).
##
## Snapshots travel as raw packets (send_bytes), as keys and deltas
## (NetSnapshot.pack_key / pack_delta): every client sends its own to the
## host, which forwards them to each other player at a rate set by how far
## apart the two are (and whether the sender is fighting): RATE_TIERS. Keys
## are reliable (channel 4), deltas unreliable (channel 1).
##
## RPCs (channels: 1 unreliable world state, 2 reliable, 3 steering, 5 time):
## every peer -> all `_event(kind, time_ms, data)`, `_profile(dict)`;
## host -> all `_roster(roster, slots)`, `_rules`, `_pings`, `_env`, `_bye`,
## `_chat_line`; client -> host `_leaving`, `_chat_up`, `_time_ping`;
## `_hit` / `_hit_result` (NetPvp); `_effect`, `_compel`, `_fx` (NetHatsu);
## `_world`, `_wanderers`, `_partners`, `_partner_event`, `_dummy_*`,
## `_prop_push` (NetWorld); `_notice_all(text)`; `_kicked(reason)`.
##
## Testing a bad link: `set_simulation(true)` (the net panel's debug toggle)
## adds 100 ms and 5 % loss to this machine's incoming traffic (NetSimPeer).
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
## A chat line from `id` (`player_name` at the time), shown by NetHud.
signal chat_received(id: int, player_name: String, text: String)
## The pings to the host changed (every PING_EVERY seconds).
signal pings_changed

enum State { OFFLINE, HOSTING, CONNECTING, CONNECTED, RECONNECTING }

const PROTOCOL := 5
const GAME := "nen-world"
const DEFAULT_PORT := 24680
## The default player cap; the host may set 2..8 (max_players).
const MAX_PLAYERS := 4
const CAP_MIN := 2
const CAP_MAX := 8
const SNAPSHOT_HZ := 30.0
const CONFIG_PATH := "user://net.cfg"
const NAME_LENGTH := 20
const CHAT_LENGTH := 120
const MODE_NAME := "Free training"
## Seconds before a join attempt that hears nothing gives up.
const CONNECT_TIMEOUT := 8.0
## A client that lost its host tries again for this long, this often.
const RECONNECT_FOR := 20.0
const RECONNECT_EVERY := 2.5
## How long the host keeps a dropped player's name for them.
const REMEMBER_DROPPED := 120.0
const PING_EVERY := 2.0
const SYNC_EVERY := 2.0
const ENV_EVERY := 4.0
## Snapshot forwarding: [up to this distance (m), every n-th snapshot].
const RATE_TIERS := [[25.0, 1], [60.0, 2], [INF, 3]]
## The debug toggle's bad network.
const SIM_LATENCY_MS := 100.0
const SIM_LOSS := 0.05
## ENet channels.
const CH_SNAPSHOT := 1
const CH_KEY := 4

var state := State.OFFLINE
var player_name := ""
var last_ip := "127.0.0.1"
var last_port := DEFAULT_PORT
## Host setting: players allowed in the valley (host included).
var max_players := MAX_PLAYERS
## Peer id -> display name, everyone in the session (self included).
var roster := {}
## Peer id -> snapshot slot (host 0); the host hands them out.
var slots := {}
## Peer id -> round trip to the host (ms), from the host (`_pings`).
var pings := {}
## Peer id -> RemotePlayer.
var avatars := {}
## A joining player appears beside the host (off for scripted tests).
var place_on_join := true
## Prints bandwidth every second (autotest runs, or --net-log).
var verbose := false
## Bytes per second over the last full second (ENet totals, headers included).
var bytes_up := 0
var bytes_down := 0
## Size (bytes) of the last snapshot packet sent.
var snapshot_size := 0
## Sparring between players: blows and Hatsu reach other players. The host
## decides (set_pvp); everyone follows its `_rules`.
var pvp := true
## The session's helpers (made by _begin, dropped by leave).
var pvp_link: NetPvp
var hatsu_link: NetHatsu
var world: NetWorld
var discovery: NetDiscovery
## Clock sync: the host's clock minus ours (ms), and the round trip (ms).
var clock_offset_ms := 0.0
var rtt_ms := 0.0
## Bad-network simulation (debug): on for the next sessions too.
var simulate := false
## Why the last join ended, for the panel ("" while fine).
var last_error := ""
## The version this game says it speaks (tests set an old one to see the
## refusal); PROTOCOL otherwise.
var hello_protocol := PROTOCOL
## Counters for the bandwidth report (whole session).
var stats := {}

var _peer: NetSimPeer
## slot -> deltas that arrived before their key (see _on_peer_packet).
var _waiting := {}
var _enet: ENetMultiplayerPeer
var _local: Player
var _seq := 0
var _hud: NetHud
var _container: Node3D
var _placed := false
var _second := 0.0
var _sent_snapshots := 0
var _events_sent := 0
var _join_target := ""
var _tick_clock := 0.0
var _tick_real_ms := -1.0
var _token := ""
# Host bookkeeping.
var _pending := {} # id -> {name, token}
var _tokens := {} # id -> token
var _dropped := {} # token -> [name, seconds left]
var _banned := {}
var _graceful := {} # ids that said goodbye
var _chat_times := {} # id -> recent chat times (s)
var _last_event_ms := {} # id -> clock of its last event
var _ping_clock := 0.0
var _env_clock := 0.0
# Client bookkeeping.
var _connect_clock := 0.0
var _reconnecting := false
var _reconnect_left := 0.0
var _retry_in := 0.0
var _host_said_bye := false
var _removed := false
var _sync_clock := 0.0
var _sync_samples: Array = [] # [rtt, offset]
# Snapshots.
var _key_id := 0
var _key_body := PackedByteArray()
var _since_key := 0
var _keys := {} # slot -> {key id: body}
var _spot := -1
var _hooked_weather: WorldWeather


func _init() -> void:
	# Made before any autoload's _ready: the pause menu's NetPanel (built by
	# SettingsMenu, which loads first) listens to it.
	discovery = NetDiscovery.new()
	discovery.name = "Discovery"
	add_child(discovery)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Runs after the players (default priority) so a snapshot holds this tick.
	process_physics_priority = 100
	set_physics_process(false)
	set_process(false)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--autotest=") or arg == "--net-log":
			verbose = true
	_token = "%08x%08x" % [randi(), Time.get_ticks_usec() & 0x7fffffff]
	_load_config()
	_reset_stats()
	_add_actions()
	var api := multiplayer as SceneMultiplayer
	api.peer_connected.connect(_on_peer_connected)
	api.peer_disconnected.connect(_on_peer_disconnected)
	api.connected_to_server.connect(_on_connected_to_server)
	api.connection_failed.connect(_on_connection_failed)
	api.server_disconnected.connect(_on_server_disconnected)
	api.peer_authenticating.connect(_on_peer_authenticating)
	api.peer_authentication_failed.connect(_on_authentication_failed)
	api.peer_packet.connect(_on_peer_packet)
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
	return multiplayer.get_unique_id() if _peer != null else 1


func my_slot() -> int:
	return int(slots.get(my_id(), 0))


# --- Session ------------------------------------------------------------------

func host(port: int = DEFAULT_PORT, name_: String = "", cap := -1) -> Error:
	leave(true)
	if not can_play():
		notice.emit("Multiplayer is open in Free training only")
		return ERR_UNAVAILABLE
	_set_name(name_)
	_reset_stats()
	if cap > 0:
		max_players = clampi(cap, CAP_MIN, CAP_MAX)
	var enet := ENetMultiplayerPeer.new()
	var err := enet.create_server(port, CAP_MAX - 1)
	if err != OK:
		last_error = "Could not host on port %d (%s). Is another game using it?" % [port, error_string(err)]
		notice.emit(last_error)
		return err
	_use_peer(enet)
	last_port = port
	last_error = ""
	_save_config()
	roster = {1: player_name}
	slots = {1: 0}
	pings = {1: 0}
	_begin(State.HOSTING)
	discovery.answer(true)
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
	last_ip = address
	last_port = port
	_save_config()
	_reconnecting = false
	_reset_stats()
	var err := _connect()
	if err == OK:
		notice.emit("Connecting to %s…" % _join_target)
	return err


## Opens the connection to last_ip:last_port (a join or a reconnect try).
func _connect() -> Error:
	var enet := ENetMultiplayerPeer.new()
	var err := enet.create_client(last_ip, last_port)
	_join_target = "%s:%d" % [last_ip, last_port]
	if err != OK:
		last_error = "Could not connect to %s (%s)" % [_join_target, error_string(err)]
		notice.emit(last_error)
		return err
	_use_peer(enet)
	_host_said_bye = false
	_removed = false
	_connect_clock = 0.0
	last_error = ""
	_begin(State.CONNECTING)
	return OK


func _use_peer(enet: ENetMultiplayerPeer) -> void:
	_enet = enet
	_peer = NetSimPeer.wrap(enet)
	_apply_simulation()
	var api := multiplayer as SceneMultiplayer
	api.auth_callback = _on_auth
	api.auth_timeout = 5.0
	multiplayer.multiplayer_peer = _peer


## Ends the session (quietly with `silent`).
func leave(silent := false) -> void:
	_reconnecting = false
	if state == State.OFFLINE and _peer == null:
		return
	var was := state
	_say_goodbye()
	_teardown()
	if not silent and was != State.OFFLINE:
		notice.emit("Left the session")
	state_changed.emit(state)
	roster_changed.emit()


## The host tells everyone it is closing; a client tells the host it is
## leaving (so neither looks like a lost connection). Flushed before the
## connection closes.
func _say_goodbye() -> void:
	if _enet == null or _enet.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	if state == State.HOSTING and roster.size() > 1:
		_bye.rpc()
	elif state == State.CONNECTED:
		_leaving.rpc_id(1)
	else:
		return
	if _enet.host:
		_enet.host.flush()


## Closes everything (leave, or between reconnect tries).
func _teardown() -> void:
	_unbind_local()
	for id: int in avatars.keys():
		_despawn(id)
	roster.clear()
	slots.clear()
	pings.clear()
	_pending.clear()
	_tokens.clear()
	_graceful.clear()
	_keys.clear()
	_waiting.clear()
	_key_body = PackedByteArray()
	_sync_samples.clear()
	_spot = -1
	if _peer:
		_peer.close()
	_peer = null
	_enet = null
	var api := multiplayer as SceneMultiplayer
	api.auth_callback = Callable()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	discovery.answer(false)
	state = State.OFFLINE
	_uninstall()
	_follow_environment(false)
	set_physics_process(false)
	set_process(_reconnecting)
	if _container and is_instance_valid(_container):
		_container.queue_free()
	_container = null


func _begin(new_state: State) -> void:
	state = new_state
	_seq = 0
	_since_key = 0
	_placed = not place_on_join or new_state == State.HOSTING or _reconnecting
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


## Host: removes a player from the valley (they can't come back this session).
func kick(id: int) -> void:
	if not is_host or id == 1 or not roster.has(id):
		return
	var token: String = _tokens.get(id, "")
	if token != "":
		_banned[token] = true
	_graceful[id] = "removed"
	_kicked.rpc_id(id, "The host removed you from the valley")
	notice.emit("%s was removed from the valley" % roster[id])
	send_notice("%s was removed from the valley" % roster[id])
	_kick_later(id)


## Host: the player cap (2..8). Players already in stay.
func set_max_players(n: int) -> void:
	max_players = clampi(n, CAP_MIN, CAP_MAX)
	_save_config()
	roster_changed.emit()


## Debug: this machine's incoming traffic gets +100 ms and 5 % loss.
func set_simulation(on: bool) -> void:
	simulate = on
	_apply_simulation()
	notice.emit("Simulated bad network %s" % ("on: +%d ms, %d %% loss" % [SIM_LATENCY_MS, roundi(SIM_LOSS * 100.0)] if on else "off"))


func _apply_simulation() -> void:
	if _peer:
		_peer.latency_ms = SIM_LATENCY_MS if simulate else 0.0
		_peer.loss = SIM_LOSS if simulate else 0.0


## The clock snapshots and events are stamped with, and remote playback runs
## on: physics ticks, in ms. Unlike the wall clock it advances exactly one
## step per tick, so a body's position always matches its time stamp even
## when a slow frame runs several ticks back to back.
static func clock_ms() -> float:
	return Engine.get_physics_frames() * 1000.0 / Engine.physics_ticks_per_second


## The host's clock (clock sync; the same on every machine in a session).
func session_ms() -> float:
	return clock_ms() + clock_offset_ms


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


## Round-trip time (ms) between `id` and the host (-1 unknown). The host
## measures every player; clients learn them from `_pings`.
func ping_ms(id: int) -> int:
	if _peer == null:
		return -1
	if id == 1:
		return 0
	if is_host:
		var packet := _enet.get_peer(id) if _enet and _peer.has_peer(id) else null
		return int(packet.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) if packet else -1
	if id == my_id() and rtt_ms > 0.0:
		return roundi(rtt_ms)
	return int(pings.get(id, -1))


## What a LAN beacon says about this game (NetDiscovery).
func beacon_info(instance: int) -> Dictionary:
	return {"instance": instance, "name": player_name, "port": last_port, "players": roster.size(),
		"max": max_players, "mode": MODE_NAME, "protocol": PROTOCOL, "pvp": pvp}


## Test synchronisation: tells every other peer `label` (reliable).
func send_marker(label: String) -> void:
	if online:
		_marker.rpc(label)


# --- Handshake (SceneMultiplayer authentication) -------------------------------------

func _on_peer_authenticating(id: int) -> void:
	if state == State.CONNECTING and id == 1:
		var hello := {"game": GAME, "protocol": hello_protocol, "name": player_name, "token": _token}
		(multiplayer as SceneMultiplayer).send_auth(1, var_to_bytes(hello))


func _on_auth(id: int, data: PackedByteArray) -> void:
	var api := multiplayer as SceneMultiplayer
	var message: Variant = bytes_to_var(data) if data.size() < 4096 else null
	var info: Dictionary = message if message is Dictionary else {}
	if is_host:
		var verdict := admit(info, roster.size() + _pending.size(), max_players, _banned)
		if verdict != "":
			api.send_auth(id, var_to_bytes({"refuse": verdict, "protocol": PROTOCOL}))
			if verbose:
				print("[net] refused %d: %s" % [id, verdict])
			_kick_later(id)
			return
		var token := str(info.get("token", ""))
		var name_ := _clean_name(str(info.get("name", "")))
		var back := false
		if _dropped.has(token):
			name_ = _dropped[token][0]
			_dropped.erase(token)
			back = true
		_pending[id] = {"name": _unique_name(name_, id), "token": token, "back": back}
		api.send_auth(id, var_to_bytes({"ok": true, "protocol": PROTOCOL, "host": player_name}))
		api.complete_auth(id)
	elif id == 1:
		if info.has("refuse"):
			_refuse_join("Refused: " + clean_text(str(info.refuse), 160))
		elif int(info.get("protocol", -1)) != PROTOCOL:
			_refuse_join(version_message(int(info.get("protocol", -1)), PROTOCOL))
		elif info.get("ok", false):
			api.complete_auth(1)


## The host's verdict on a hello (pure: tested): "" lets it in, otherwise
## the reason the joining player reads.
static func admit(info: Dictionary, players: int, cap: int, banned: Dictionary) -> String:
	if str(info.get("game", "")) != GAME:
		return "That isn't a Nen World game."
	var protocol := int(info.get("protocol", -1))
	if protocol != PROTOCOL:
		return version_message(PROTOCOL, protocol)
	if banned.has(str(info.get("token", ""))):
		return "The host removed you from this valley."
	if players >= cap:
		return "The valley is full (%d of %d players)." % [players, cap]
	return ""


## The version mismatch line: `host` is the valley's network version.
static func version_message(host_version: int, yours: int) -> String:
	if host_version < 0:
		return "The host didn't say which version it runs: update both games to the same build."
	return "Version mismatch: this valley runs network version %d, your game %d. Update both to the same build." % [
		host_version, yours]


## A join that can't go on: no reconnect, the reason stays on the panel.
func _refuse_join(reason: String) -> void:
	_reconnecting = false
	leave(true)
	last_error = reason
	notice.emit(reason)


func _on_authentication_failed(id: int) -> void:
	if is_host:
		_pending.erase(id)
		if verbose:
			print("[net] %d didn't complete the handshake (an older game?)" % id)
	elif id == 1 and state == State.CONNECTING:
		_join_failed("The game at %s didn't answer the handshake: it may run another version of Nen World." % _join_target)


# --- Multiplayer callbacks ------------------------------------------------------

func _on_peer_connected(id: int) -> void:
	if not is_host:
		return
	_steady(id)
	var pending: Dictionary = _pending.get(id, {})
	_pending.erase(id)
	if pending.is_empty():
		_kick_later(id)
		return
	var old := roster.duplicate()
	roster[id] = pending.name
	slots[id] = _free_slot()
	_tokens[id] = pending.token
	if pending.back:
		_graceful[id] = "back"
	_roster.rpc(roster, slots)
	_apply_roster(old, roster)
	_send_env(id)


func _free_slot() -> int:
	var used := slots.values()
	for s in range(1, 256):
		if not s in used:
			return s
	return 255


## ENet thins out unreliable packets when the round-trip time wobbles (its
## packet throttle). Snapshots are tiny and a hitch (loading, a slow frame)
## shouldn't cost them, so the throttle is held fully open.
func _steady(id: int) -> void:
	var packet := _enet.get_peer(id) if _enet and _peer and _peer.has_peer(id) else null
	if packet:
		packet.throttle_configure(5000, 32, 0)


func _on_peer_disconnected(id: int) -> void:
	_pending.erase(id)
	if is_host and roster.has(id):
		var old := roster.duplicate()
		if not _graceful.has(id) and _tokens.has(id):
			# Not a goodbye: keep the name for them a while, they may be back.
			_dropped[_tokens[id]] = [roster[id], REMEMBER_DROPPED]
			_graceful[id] = "lost"
		roster.erase(id)
		slots.erase(id)
		pings.erase(id)
		_tokens.erase(id)
		_roster.rpc(roster, slots)
		_apply_roster(old, roster)
		_graceful.erase(id)
	elif avatars.has(id):
		_despawn(id)


func _on_connected_to_server() -> void:
	_steady(1)
	_sync_clock = 0.0


func _on_connection_failed() -> void:
	_join_failed("No answer from %s. Check the address, that the host is running and, over the internet, that UDP port %d is forwarded." % [_join_target, last_port])


func _on_server_disconnected() -> void:
	if _removed:
		return
	var host_name: String = roster.get(1, "The host")
	if _host_said_bye:
		leave(true)
		last_error = "%s ended the session" % host_name
		notice.emit(last_error)
		return
	if state == State.CONNECTED or _reconnecting:
		_start_reconnect("Lost the connection to %s. Reconnecting…" % host_name)
	else:
		_join_failed("The host closed the connection.")


## A join (or a reconnect try) that didn't get through.
func _join_failed(reason: String) -> void:
	if _reconnecting and _reconnect_left > 0.0:
		_teardown()
		state = State.RECONNECTING
		_retry_in = RECONNECT_EVERY
		state_changed.emit(state)
		return
	var was_reconnecting := _reconnecting
	_reconnecting = false
	leave(true)
	last_error = ("Could not reconnect: " + reason) if was_reconnecting else reason
	notice.emit(last_error)


func _start_reconnect(message: String) -> void:
	_reconnecting = true
	_reconnect_left = RECONNECT_FOR
	_retry_in = 0.6
	_teardown()
	state = State.RECONNECTING
	notice.emit(message)
	state_changed.emit(state)
	roster_changed.emit()


## Tests: drops the connection as a network fault would (no goodbye).
func simulate_drop() -> void:
	if state != State.CONNECTED:
		return
	_start_reconnect("Lost the connection (simulated). Reconnecting…")


func _on_progress_replaced(data: NenProgress) -> void:
	if state != State.OFFLINE and not data.sandbox:
		leave(true)
		notice.emit("The apprenticeship is single-player: left the session")


# --- RPCs --------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable", 2)
func _roster(new_roster: Dictionary, new_slots: Dictionary) -> void:
	var clean := {}
	for id: Variant in new_roster:
		if typeof(id) == TYPE_INT:
			clean[id] = _clean_name(str(new_roster[id]))
	var clean_slots := {}
	for id: Variant in new_slots:
		if typeof(id) == TYPE_INT and clean.has(id):
			clean_slots[id] = clampi(int(new_slots[id]), 0, 255)
	var old := roster.duplicate()
	roster = clean
	slots = clean_slots
	if state == State.CONNECTING and roster.has(my_id()):
		state = State.CONNECTED
		player_name = roster[my_id()]
		notice.emit(("Reconnected to %s's valley" if _reconnecting else "Joined %s's valley") % roster.get(1, "the host"))
		_reconnecting = false
		state_changed.emit(state)
	_apply_roster(old, roster)


@rpc("authority", "call_remote", "reliable", 2)
func _bye() -> void:
	_host_said_bye = true


@rpc("any_peer", "call_remote", "reliable", 2)
func _leaving() -> void:
	if is_host:
		_graceful[multiplayer.get_remote_sender_id()] = "left"


@rpc("authority", "call_remote", "reliable", 2)
func _kicked(reason: String) -> void:
	_removed = true
	_reconnecting = false
	leave(true)
	last_error = clean_text(reason, 120)
	notice.emit(last_error)


@rpc("any_peer", "call_remote", "reliable", 2)
func _event(kind: int, time_ms: float, data: Array) -> void:
	var sender := multiplayer.get_remote_sender_id()
	_last_event_ms[sender] = clock_ms()
	var avatar: RemotePlayer = avatars.get(sender)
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
	if rules.has("max"):
		max_players = clampi(int(rules.max), CAP_MIN, CAP_MAX)


@rpc("any_peer", "call_remote", "reliable", 2)
func _notice_all(text: String) -> void:
	notice.emit(clean_text(text, 80))


@rpc("authority", "call_remote", "unreliable", 5)
func _pings(table: Dictionary) -> void:
	var clean := {}
	for id: Variant in table:
		if typeof(id) == TYPE_INT:
			clean[id] = clampi(int(table[id]), -1, 99999)
	pings = clean
	pings_changed.emit()


@rpc("any_peer", "call_remote", "unreliable", 5)
func _time_ping(sent_ms: float) -> void:
	if is_host:
		_time_pong.rpc_id(multiplayer.get_remote_sender_id(), sent_ms, clock_ms())


@rpc("authority", "call_remote", "unreliable", 5)
func _time_pong(sent_ms: float, host_ms: float) -> void:
	var now := arrival_ms()
	var rtt := now - sent_ms
	if rtt < 0.0 or rtt > 5000.0:
		return
	_sync_samples.append([rtt, host_ms + rtt * 0.5 - now])
	if _sync_samples.size() > 8:
		_sync_samples.pop_front()
	var best: Array = _sync_samples[0]
	for sample: Array in _sync_samples:
		if sample[0] < best[0]:
			best = sample
	clock_offset_ms = best[1]
	rtt_ms = lerpf(rtt_ms, rtt, 0.3) if rtt_ms > 0.0 else rtt


@rpc("authority", "call_remote", "reliable", 2)
func _env(data: Dictionary) -> void:
	_apply_env(data)


# Chat --------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable", 2)
func _chat_up(text: String) -> void:
	if is_host:
		_host_chat(multiplayer.get_remote_sender_id(), text)


@rpc("authority", "call_remote", "reliable", 2)
func _chat_line(id: int, text: String) -> void:
	_show_chat(id, clean_text(text, CHAT_LENGTH))


# Blows between players (NetPvp) ------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable", 2)
func _hit(attacker_type: int, attacker_id: int, data: PackedByteArray, caption: String, seen_ms: float,
		seen_at: Vector3) -> void:
	if pvp_link and _sender_may_be(attacker_type, attacker_id):
		pvp_link.on_hit(attacker_type, attacker_id, data, caption, seen_ms, seen_at)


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


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _partners(data: PackedByteArray) -> void:
	if world:
		world.partners.on_state(data)


@rpc("authority", "call_remote", "reliable", 2)
func _partner_event(kind: int, id: int, data: Array) -> void:
	if world:
		world.partners.on_event(kind, id, data)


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


## A blow from a player must come from that player; dummies and partners
## only from the host.
func _sender_may_be(kind: int, id: int) -> bool:
	var sender := multiplayer.get_remote_sender_id()
	match kind:
		NetRef.PLAYER: return id == sender
		NetRef.DUMMY, NetRef.PARTNER: return sender == 1
	return false


# --- Rules, names of bodies ------------------------------------------------------------

## Host: turns sparring between players on or off for everyone.
func set_pvp(on: bool) -> void:
	if state != State.OFFLINE and not is_host:
		return
	_apply_rules(on)
	if is_host and roster.size() > 1:
		_rules.rpc({"pvp": pvp, "max": max_players})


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
		if node is SparringPartner:
			return world.partners.ref_of(node)
	return [NetRef.NONE, 0]


## The body `kind`/`id` names here (null if none): our own player, another's
## puppet, a dummy, a prop, a partner.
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
		NetRef.PARTNER:
			return world.partners.node_of(id) if world else null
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
				_rules.rpc_id(id, {"pvp": pvp, "max": max_players})
			if old.has(me) or is_host:
				var how: String = _graceful.get(id, "")
				notice.emit(("%s is back" if how == "back" else "%s joined") % now[id])
				if how == "back":
					_graceful.erase(id)
			peer_joined.emit(id, now[id])
		elif avatars[id].display_name != now[id]:
			avatars[id].set_display_name(now[id])
	for id: int in old:
		if not now.has(id) and id != me:
			_despawn(id)
			var how: String = _graceful.get(id, "")
			if how == "lost":
				notice.emit("%s lost the connection" % old[id])
			elif how != "removed":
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
	if avatar and is_instance_valid(avatar):
		avatar.set_spot(-1)
		if is_instance_valid(avatar.player):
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


# --- Snapshots ------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_tick_clock = clock_ms()
	_tick_real_ms = Time.get_ticks_usec() / 1000.0
	if not online:
		return
	if world:
		world.tick(delta)
	if roster.size() > 1 and _bind_local():
		if hatsu_link:
			hatsu_link.poll_classic(_local.nen)
		if pvp_link:
			pvp_link.record(clock_ms(), _local.global_position)
		_poll_spot()
	var every := maxi(1, roundi(Engine.physics_ticks_per_second / SNAPSHOT_HZ))
	if roster.size() > 1 and Engine.get_physics_frames() % every == 0 and _bind_local():
		_send_snapshot()


func _send_snapshot() -> void:
	_seq += 1
	var body := RemotePlayer.capture(_local, _seq, clock_ms()).encode()
	var packet: PackedByteArray
	var key := _key_body.is_empty() or _since_key >= NetSnapshot.KEY_EVERY
	if key:
		_key_id = (_key_id + 1) & 0xFF
		_key_body = body
		_since_key = 0
		packet = NetSnapshot.pack_key(body, my_slot(), _key_id)
	else:
		_since_key += 1
		packet = NetSnapshot.pack_delta(body, _key_body, my_slot(), _key_id)
	snapshot_size = packet.size()
	_sent_snapshots += 1
	stats["keys_sent"] += 1 if key else 0
	stats["deltas_sent"] += 0 if key else 1
	stats.snapshot_bytes += packet.size()
	if is_host:
		_forward(1, packet, body)
	else:
		_send_raw(packet, 1, key)


func _send_raw(packet: PackedByteArray, to: int, key: bool) -> void:
	var mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE if key else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	(multiplayer as SceneMultiplayer).send_bytes(packet, to, mode, CH_KEY if key else CH_SNAPSHOT)


## How often a snapshot goes to someone `distance` metres away: every n-th
## (RATE_TIERS). A sender who is fighting is one tier closer.
static func send_every(distance: float, busy: bool) -> int:
	var tier := RATE_TIERS.size() - 1
	for i in RATE_TIERS.size():
		if distance <= RATE_TIERS[i][0]:
			tier = i
			break
	if busy:
		tier = maxi(0, tier - 1)
	return RATE_TIERS[tier][1]


## Host: passes a snapshot from `sender` (ourselves or a client) on to each
## other client, keys always, deltas at the rate their distance allows.
func _forward(sender: int, packet: PackedByteArray, body: PackedByteArray) -> void:
	var key := packet[0] == NetSnapshot.PACKET_KEY
	var at := NetSnapshot.position_of(body)
	var seq := body[1] | (body[2] << 8)
	var busy := body[61] != 0 or clock_ms() - float(_last_event_ms.get(sender, -1e9)) < 1000.0
	for id: int in roster:
		if id == 1 or id == sender:
			continue
		if not key:
			var avatar: RemotePlayer = avatars.get(id)
			var there: Vector3 = avatar.shown.position if avatar and avatar.shown else at
			var n := send_every(at.distance_to(there), busy)
			if seq % n != 0:
				stats.skipped += 1
				continue
		_send_raw(packet, id, key)
		stats.forwarded += 1


func _on_peer_packet(sender: int, packet: PackedByteArray) -> void:
	var slot := NetSnapshot.packet_slot(packet)
	if slot < 0:
		return
	var owner := _slot_owner(slot)
	if owner <= 0 or owner == my_id() or (is_host and owner != sender) or (not is_host and sender != 1):
		return
	var keys: Dictionary = _keys.get(slot, {})
	_keys[slot] = keys
	var is_key := packet[0] == NetSnapshot.PACKET_KEY
	if is_key:
		keys[packet[2]] = packet.slice(NetSnapshot.HEADER)
		if keys.size() > 4:
			keys.erase(keys.keys()[0])
	var body := NetSnapshot.unpack(packet, keys)
	if body.is_empty():
		# Keys travel reliably on their own channel and a delta sent just
		# after one can overtake it: kept a moment for when the key lands.
		var waiting: Array = _waiting.get(slot, [])
		_waiting[slot] = waiting
		if not is_key and waiting.size() < 4:
			waiting.append(packet)
		elif not keys.is_empty(): # (No key yet at all: someone new, expected.)
			stats.unusable += 1
		return
	_take_snapshot(owner, packet, body)
	if is_key and _waiting.has(slot):
		for held: PackedByteArray in _waiting[slot]:
			var later := NetSnapshot.unpack(held, keys)
			if later.is_empty():
				stats.unusable += 1
			else:
				_take_snapshot(owner, held, later)
		_waiting.erase(slot)


func _take_snapshot(owner: int, packet: PackedByteArray, body: PackedByteArray) -> void:
	stats.received += 1
	var avatar: RemotePlayer = avatars.get(owner)
	if avatar:
		avatar.push_snapshot(body)
		if not _placed and owner == 1:
			_place_beside(avatar)
	if is_host:
		_forward(owner, packet, body)


func _slot_owner(slot: int) -> int:
	for id: int in slots:
		if slots[id] == slot:
			return id
	return -1


# --- Every frame: clocks, pings, reconnects, the log ------------------------------------

func _process(delta: float) -> void:
	if state == State.RECONNECTING or (state == State.CONNECTING and _reconnecting):
		_reconnect_left -= delta
	if state == State.RECONNECTING:
		_retry_in -= delta
		if _reconnect_left <= 0.0:
			_reconnecting = false
			leave(true)
			last_error = "Could not reconnect to %s" % _join_target
			notice.emit(last_error)
			return
		if _retry_in <= 0.0:
			_connect()
		return
	if state == State.CONNECTING:
		_connect_clock += delta
		if _connect_clock > CONNECT_TIMEOUT:
			_join_failed("No answer from %s (timed out). Check the address, that the host is running and, over the internet, that UDP port %d is forwarded." % [_join_target, last_port])
			return
	for token: String in _dropped.keys():
		_dropped[token][1] -= delta
		if _dropped[token][1] <= 0.0:
			_dropped.erase(token)
	if state == State.CONNECTED:
		_sync_clock -= delta
		if _sync_clock <= 0.0:
			_sync_clock = SYNC_EVERY if _sync_samples.size() >= 4 else 0.25
			_time_ping.rpc_id(1, clock_ms())
	if is_host and roster.size() > 1:
		_ping_clock -= delta
		if _ping_clock <= 0.0:
			_ping_clock = PING_EVERY
			var table := {}
			for id: int in roster:
				table[id] = ping_ms(id)
			pings = table
			_pings.rpc(table)
			pings_changed.emit()
		_env_clock -= delta
		if _env_clock <= 0.0:
			_env_clock = ENV_EVERY
			_send_env(0)
	_second += delta
	if _second >= 1.0 and _enet and _enet.host:
		_second = 0.0
		bytes_up = int(_enet.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA))
		bytes_down = int(_enet.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA))
		if online and roster.size() > 1:
			stats.seconds += 1
			stats.up += bytes_up
			stats.down += bytes_down
		if verbose and online:
			print("[net] id=%d peers=%d up=%d B/s down=%d B/s snapshots=%d/s (%d B) events=%d/s world=%d B rtt=%.0f%s%s" % [
				my_id(), roster.size(), bytes_up, bytes_down, _sent_snapshots, snapshot_size, _events_sent,
				world.last_size if world else 0, rtt_ms, _jitter_note(), "" if pvp else " pvp=off"])
		if verbose and online and _peer and not _peer.sent_by_channel.is_empty():
			print("[net]   sent by channel %s | partners %d B wanderers %d B" % [str(_peer.sent_by_channel),
				world.partners.last_size if world else 0, world.wanderers_size if world else 0])
		if _peer:
			_peer.sent_by_channel.clear()
		_sent_snapshots = 0
		_events_sent = 0


func _jitter_note() -> String:
	var parts := PackedStringArray()
	for id: int in avatars:
		var b: SnapshotBuffer = avatars[id].buffer
		parts.append("%d:%.0f/%.0f" % [id % 1000, b.delay_ms, b.jitter_ms])
	var sim := ""
	if _peer and _peer.simulating:
		sim = " sim(drop=%d late=%d)" % [_peer.dropped, _peer.delayed]
	return (" delay/jitter " + " ".join(parts) if not parts.is_empty() else "") + sim


func _reset_stats() -> void:
	stats = {"seconds": 0, "up": 0, "down": 0, "keys_sent": 0, "deltas_sent": 0, "snapshot_bytes": 0,
		"forwarded": 0, "skipped": 0, "received": 0, "unusable": 0}


## One line about the session's traffic (logs, the 4-player test).
func bandwidth_report() -> String:
	var n := maxi(1, int(stats.seconds))
	var sent := maxi(1, int(stats.keys_sent) + int(stats.deltas_sent))
	return "net report: avg up=%d B/s down=%d B/s over %d s | snapshots sent keys=%d deltas=%d avg=%.1f B | forwarded=%d skipped by distance=%d | received=%d unusable=%d" % [
		int(stats.up) / n, int(stats.down) / n, n, stats.keys_sent, stats.deltas_sent, float(stats.snapshot_bytes) / sent,
		stats.forwarded, stats.skipped, stats.received, stats.unusable]


# --- Local player: binding, events -------------------------------------------------------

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
		_last_event_ms[my_id()] = clock_ms()


func _on_local_ren_burst(strength: float) -> void:
	send_event(RemotePlayer.Event.REN_BURST, [strength])


func _on_local_ken_broke() -> void:
	send_event(RemotePlayer.Event.KEN_BROKE, [])


func _on_local_ko_spent(charge: float) -> void:
	send_event(RemotePlayer.Event.KO_SPENT, [charge])


func _on_local_strike(move: StrikeMove) -> void:
	send_event(RemotePlayer.Event.STRIKE, [move.kind])


func _on_local_type_changed(_type: int) -> void:
	_send_profile()


func _on_local_hatsu_changed(technique: HatsuTechnique) -> void:
	_send_profile()
	if hatsu_link:
		hatsu_link.bind_technique(technique)


func _on_local_design_changed(_design: HatsuDesign) -> void:
	_send_profile()


## The training spot our player uses (TrainingSpots.KINDS index, -1 none):
## sent when it changes, so the others see the spot taken.
func _poll_spot() -> void:
	var now := -1
	for spot in TrainingSpots.all():
		if spot.player == _local:
			now = TrainingSpots.KINDS.find(spot.kind)
			break
	if now != _spot:
		_spot = now
		send_event(RemotePlayer.Event.SPOT, [now])


func _send_profile() -> void:
	if online and roster.size() > 1:
		_profile.rpc(_my_profile())


func _my_profile() -> Dictionary:
	var profile := {"name": player_name, "spot": _spot}
	# How the player looks (Appearance.to_dict).
	profile["look"] = AppearanceStore.current().to_dict()
	if _bind_local():
		var stats_ := {}
		var source := _local.nen.aura.stats
		for property in source.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				stats_[property.name] = source.get(property.name)
		profile["stats"] = stats_
		# A graduate's cord (GraduationCord) is part of how they look.
		profile["cord"] = GraduationCord.worn(_local)
		if hatsu_link:
			hatsu_link.add_to_profile(profile, _local.nen)
	return profile


# --- Emotes and chat ---------------------------------------------------------------------

## Bow or wave (NetEmote.Kind), shown to everyone.
func emote(kind: int) -> void:
	if not _bind_local() or _local.has_movement_override():
		return
	NetEmote.play(_local, kind)
	send_event(RemotePlayer.Event.EMOTE, [kind])


## Says `text` to everyone in the session (chat commands: /bow, /wave).
func say(text: String) -> void:
	text = clean_text(text, CHAT_LENGTH)
	if text.is_empty():
		return
	match text.to_lower():
		"/bow":
			emote(NetEmote.Kind.BOW)
			return
		"/wave":
			emote(NetEmote.Kind.WAVE)
			return
	if not online:
		return
	if is_host:
		_host_chat(1, text)
	else:
		_chat_up.rpc_id(1, text)


## Host: a chat line from `id`, passed on to everyone (a few a second at most).
func _host_chat(id: int, text: String) -> void:
	if not roster.has(id):
		return
	var now := Time.get_ticks_msec() / 1000.0
	var recent: Array = _chat_times.get(id, [])
	while not recent.is_empty() and now - float(recent[0]) > 4.0:
		recent.pop_front()
	if recent.size() >= 5:
		return
	recent.append(now)
	_chat_times[id] = recent
	text = clean_text(text, CHAT_LENGTH)
	if text.is_empty():
		return
	_chat_line.rpc(id, text)
	_show_chat(id, text)


func _show_chat(id: int, text: String) -> void:
	var who: String = roster.get(id, "Someone")
	chat_received.emit(id, who, text)
	var avatar: RemotePlayer = avatars.get(id)
	if avatar:
		avatar.say(text)
	if verbose:
		print("[net] chat %s: %s" % [who, text])


func _add_actions() -> void:
	var keys := {"chat": [KEY_ENTER, KEY_KP_ENTER], "emote_bow": [KEY_J], "emote_wave": [KEY_K]}
	for action: String in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for code: int in keys[action]:
			var event := InputEventKey.new()
			event.physical_keycode = code
			InputMap.action_add_event(action, event)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or event.is_echo() or get_tree().paused:
		return
	if event.is_action_pressed(&"chat") and online:
		_ensure_hud()
		_hud.open_chat()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"emote_bow"):
		emote(NetEmote.Kind.BOW)
	elif event.is_action_pressed(&"emote_wave"):
		emote(NetEmote.Kind.WAVE)


# --- Time of day and weather follow the host -------------------------------------------

## Host: the clock and the sky to `to` (0 = everyone).
func _send_env(to: int) -> void:
	var data := env_state()
	if data.is_empty() or roster.size() < 2:
		return
	if to == 0:
		_env.rpc(data)
	else:
		_env.rpc_id(to, data)


## The host's time of day and weather (WorldTime, WorldWeather); {} if the
## scene has neither.
func env_state() -> Dictionary:
	var data := {"t": clock_ms()}
	var clock := WorldTime.current
	if clock:
		data["hour"] = clock.hour
		data["day"] = clock.day_minutes
		data["run"] = clock.running or WorldTime.is_held()
		data["drive"] = clock.driving
	var sky := WorldWeather.current
	if sky:
		data["w"] = sky.state
		data["sky"] = [sky.cloud, sky.rain, sky.mist, sky.wetness]
		if _hooked_weather != sky:
			_hooked_weather = sky
			sky.state_changed.connect(func(_s: int) -> void:
				if is_host:
					_send_env(0))
	return data if data.size() > 1 else {}


func _apply_env(data: Dictionary) -> void:
	var late := maxf(0.0, session_ms() - float(data.get("t", session_ms()))) / 1000.0
	var clock := WorldTime.current
	if clock and data.has("hour"):
		clock.net_follow(float(data.hour), float(data.get("day", 24.0)), bool(data.get("run", true)), late)
	var sky := WorldWeather.current
	if sky and data.has("w"):
		var values: Array = data.get("sky", [])
		sky.net_follow(int(data.w), values)


func _follow_environment(on: bool) -> void:
	if on:
		return
	if WorldTime.current:
		WorldTime.current.net_follow_end()
	if WorldWeather.current:
		WorldWeather.current.net_follow_end()


# --- Names and config -----------------------------------------------------------------

func _set_name(name_: String) -> void:
	var clean := _clean_name(name_)
	if not clean.is_empty():
		player_name = clean
	if player_name.is_empty():
		player_name = default_name()


## The name to offer: the character's (Appearance), else a random hunter.
static func default_name() -> String:
	var look := AppearanceStore.current()
	var clean := _clean_name(look.name if look else "")
	return clean if not clean.is_empty() else "Hunter %d" % (randi() % 900 + 100)


static func _clean_name(text: String) -> String:
	return clean_text(text, NAME_LENGTH)


## `text` without control characters, at most `length` long.
static func clean_text(text: String, length: int) -> String:
	var out := ""
	for c in text.strip_edges():
		if c.unicode_at(0) >= 32:
			out += c
	return out.substr(0, length).strip_edges()


func _unique_name(name_: String, id: int) -> String:
	if name_.is_empty():
		name_ = "Hunter %d" % (id % 1000)
	var taken := roster.values()
	for p: Dictionary in _pending.values():
		taken.append(p.name)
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


func hud() -> NetHud:
	_ensure_hud()
	return _hud


func _load_config() -> void:
	var file := ConfigFile.new()
	if file.load(CONFIG_PATH) == OK:
		player_name = _clean_name(str(file.get_value("net", "name", "")))
		last_ip = str(file.get_value("net", "ip", last_ip))
		last_port = int(file.get_value("net", "port", DEFAULT_PORT))
		max_players = clampi(int(file.get_value("net", "max_players", MAX_PLAYERS)), CAP_MIN, CAP_MAX)


func _save_config() -> void:
	if verbose:
		return # Scripted runs leave the player's settings alone.
	var file := ConfigFile.new()
	file.set_value("net", "name", player_name)
	file.set_value("net", "ip", last_ip)
	file.set_value("net", "port", last_port)
	file.set_value("net", "max_players", max_players)
	file.save(CONFIG_PATH)


func _exit_tree() -> void:
	leave(true)
