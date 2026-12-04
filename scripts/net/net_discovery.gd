class_name NetDiscovery
extends Node
## Finding games on the local network (LAN), owned by Net.
##
## A host answers on UDP port DISCOVERY_PORT. Someone looking for games (the
## join list, while it is open) sends a small question there as a broadcast
## to the whole subnet (and to this computer itself) every LOOK_EVERY
## seconds; each host replies straight to the asker with a beacon: its name,
## the game port, players in and the cap, the mode and its network version.
## Asking instead of hosts shouting means any number of players on one
## computer can look at once (only the host holds the port).
##
## Beacons are plain bytes: MAGIC, then var_to_bytes of a Dictionary (no
## objects). Anything else on the port is ignored.

## A game found on the LAN (or its details changed).
signal games_changed

const DISCOVERY_PORT := 24681
const MAGIC_ASK := "NENW?"
const MAGIC_BEACON := "NENW!"
const LOOK_EVERY := 1.5
## A game not heard from for this long drops off the list (s).
const FORGET := 4.5

## Found games: key "<instance>" -> {name, address, port, players, max,
## mode, protocol, pvp, seen (s ago)}.
var games := {}
var looking := false
## Hosts: the random id that tells two answers from the same game apart
## (it may answer on the loopback and the LAN address).
var instance := randi()

var _ask: PacketPeerUDP
var _answer: PacketPeerUDP
var _clock := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Starts or stops asking for games (the join list while it is visible).
func look(on: bool) -> void:
	if on == looking:
		return
	looking = on
	if on:
		_ask = PacketPeerUDP.new()
		_ask.set_broadcast_enabled(true)
		if _ask.bind(0) != OK:
			_ask = null
			looking = false
			return
		_clock = LOOK_EVERY
	else:
		if _ask:
			_ask.close()
		_ask = null
		games.clear()
		games_changed.emit()


## Host side: answers questions while hosting.
func answer(on: bool) -> void:
	if on and _answer == null:
		_answer = PacketPeerUDP.new()
		if _answer.bind(DISCOVERY_PORT) != OK:
			# Another game on this computer already answers; this one can
			# still be joined by address.
			_answer = null
	elif not on and _answer:
		_answer.close()
		_answer = null


var answering: bool:
	get: return _answer != null


func _process(delta: float) -> void:
	if _answer:
		_serve()
	if _ask:
		_clock += delta
		if _clock >= LOOK_EVERY:
			_clock = 0.0
			_send_question()
		_read_beacons()
		_age(delta)


func _send_question() -> void:
	var question := MAGIC_ASK.to_utf8_buffer()
	for target in ["255.255.255.255", "127.0.0.1"]:
		_ask.set_dest_address(target, DISCOVERY_PORT)
		_ask.put_packet(question)


func _serve() -> void:
	while _answer.get_available_packet_count() > 0:
		var packet := _answer.get_packet()
		var ip := _answer.get_packet_ip()
		var port := _answer.get_packet_port()
		if packet.get_string_from_utf8() != MAGIC_ASK or ip.is_empty():
			continue
		_answer.set_dest_address(ip, port)
		_answer.put_packet(make_beacon(Net.beacon_info(instance)))


func _read_beacons() -> void:
	var changed := false
	while _ask.get_available_packet_count() > 0:
		var packet := _ask.get_packet()
		var ip := _ask.get_packet_ip()
		var info := parse_beacon(packet)
		if info.is_empty():
			continue
		var key := str(info.get("instance", ip))
		var entry: Dictionary = games.get(key, {})
		# Same game heard on two addresses: keep the first, it works.
		var address: String = entry.get("address", ip)
		info["address"] = address
		info["seen"] = 0.0
		if entry.is_empty() or _differs(entry, info):
			changed = true
		games[key] = info
	if changed:
		games_changed.emit()


func _age(delta: float) -> void:
	var gone := false
	for key: String in games.keys():
		games[key].seen = float(games[key].seen) + delta
		if games[key].seen > FORGET:
			games.erase(key)
			gone = true
	if gone:
		games_changed.emit()


static func _differs(a: Dictionary, b: Dictionary) -> bool:
	for k in ["name", "players", "max", "mode", "protocol", "pvp", "port"]:
		if a.get(k) != b.get(k):
			return true
	return false


## The beacon's dictionary, or {} if `packet` isn't one (pure: tested).
static func parse_beacon(packet: PackedByteArray) -> Dictionary:
	var head := MAGIC_BEACON.to_utf8_buffer()
	if packet.size() <= head.size() or packet.size() > 1024 or packet.slice(0, head.size()) != head:
		return {}
	var data: Variant = bytes_to_var(packet.slice(head.size()))
	if not (data is Dictionary):
		return {}
	var d: Dictionary = data
	var out := {
		"instance": int(d.get("instance", 0)),
		"name": Net.clean_text(str(d.get("name", "?")), Net.NAME_LENGTH),
		"port": clampi(int(d.get("port", Net.DEFAULT_PORT)), 1, 65535),
		"players": clampi(int(d.get("players", 0)), 0, 64),
		"max": clampi(int(d.get("max", 0)), 0, 64),
		"mode": Net.clean_text(str(d.get("mode", "")), 32),
		"protocol": int(d.get("protocol", 0)),
		"pvp": bool(d.get("pvp", true)),
	}
	return out


## The beacon bytes for `info` (Net.beacon_info).
static func make_beacon(info: Dictionary) -> PackedByteArray:
	var reply := MAGIC_BEACON.to_utf8_buffer()
	reply.append_array(var_to_bytes(info))
	return reply


## Found games, sorted by name, as an Array of dictionaries.
func list() -> Array:
	var out: Array = games.values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.name) < str(b.name))
	return out
