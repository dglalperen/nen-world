class_name NetSimPeer
extends MultiplayerPeerExtension
## The session's MultiplayerPeer: a thin wrapper round the real ENet peer
## that can make this machine's connection worse on purpose, for testing
## (the net panel's debug toggle: +100 ms and 5 % loss).
##
## Off, every call passes straight through. On, each packet that arrives is
## held for `latency_ms` (so the round trip grows by that much) and an
## unreliable one is dropped with chance `loss`. A reliable packet is never
## lost (ENet would resend it): with the same chance it comes late instead,
## by about one more round trip, and everything after it on its channel waits
## behind it, as with a real resend. Only incoming traffic is touched, so two
## machines with the toggle on add up.

var inner: ENetMultiplayerPeer
var latency_ms := 0.0
var loss := 0.0
## Packets dropped / held back by the simulation (logs, tests).
var dropped := 0
var delayed := 0

var _queue: Array = [] # [release_usec, peer, channel, mode, bytes]
var _channel_release := {}
var _rng := RandomNumberGenerator.new()
## Payload bytes (+8 a packet for ENet's command header) sent per channel,
## for the traffic breakdown in the log (Net pops it once a second).
var sent_by_channel := {}
var _target := 0
var _polling := false
## Peers lost during the inner poll, passed on after it.
var _gone: Array[int] = []
## Peers the ENet peer has connected and not yet lost.
var _connected := {}


static func wrap(peer: ENetMultiplayerPeer) -> NetSimPeer:
	var sim := NetSimPeer.new()
	sim.inner = peer
	sim._rng.randomize()
	peer.peer_connected.connect(sim._on_connected)
	peer.peer_disconnected.connect(sim._on_disconnected)
	return sim


var simulating: bool:
	get: return latency_ms > 0.0 or loss > 0.0


func _on_connected(id: int) -> void:
	_connected[id] = true
	peer_connected.emit(id)


func _on_disconnected(id: int) -> void:
	# Packets still held from a peer that is gone would reach the API after
	# it forgot the peer.
	for i in range(_queue.size() - 1, -1, -1):
		if _queue[i][1] == id:
			_queue.remove_at(i)
	_connected.erase(id)
	if _polling:
		# ENet tells of a lost peer before it lets go of it: anything sent to
		# everyone in answer (the API's and our own goodbyes) would still be
		# addressed to it. Passed on once the poll is done.
		_gone.append(id)
	else:
		peer_disconnected.emit(id)


func _poll() -> void:
	_polling = true
	inner.poll()
	_polling = false
	while not _gone.is_empty():
		peer_disconnected.emit(_gone.pop_front())
	if not simulating and _queue.is_empty():
		return
	var now := Time.get_ticks_usec()
	while inner.get_available_packet_count() > 0:
		var peer := inner.get_packet_peer()
		var channel := inner.get_packet_channel()
		var mode := inner.get_packet_mode()
		var bytes := inner.get_packet()
		var release := now + int(latency_ms * 1000.0)
		var unlucky := loss > 0.0 and _rng.randf() < loss
		if mode == TRANSFER_MODE_RELIABLE:
			if unlucky:
				release += int((latency_ms * 2.0 + 60.0) * 1000.0)
				delayed += 1
			var key := "%d:%d" % [peer, channel]
			release = maxi(release, int(_channel_release.get(key, 0)))
			_channel_release[key] = release
		elif unlucky:
			dropped += 1
			continue
		_queue.append([release, peer, channel, mode, bytes])


func _ready_count() -> int:
	var now := Time.get_ticks_usec()
	var n := 0
	for entry: Array in _queue:
		if entry[0] > now:
			break
		n += 1
	return n


func _get_available_packet_count() -> int:
	if not simulating and _queue.is_empty():
		return inner.get_available_packet_count()
	# Released in arrival order (a held reliable packet holds back what came
	# after it, which keeps every channel in order).
	return _ready_count()


func _get_packet_script() -> PackedByteArray:
	if not _queue.is_empty():
		return (_queue.pop_front() as Array)[4]
	return inner.get_packet()


func _get_packet_peer() -> int:
	return _queue[0][1] if not _queue.is_empty() else inner.get_packet_peer()


func _get_packet_channel() -> int:
	return _queue[0][2] if not _queue.is_empty() else inner.get_packet_channel()


func _get_packet_mode() -> TransferMode:
	return _queue[0][3] if not _queue.is_empty() else inner.get_packet_mode()


func _put_packet_script(buffer: PackedByteArray) -> Error:
	var target := _target
	if target > 0 and not _connected.has(target):
		return OK # Gone in this same poll: the API hasn't heard yet.
	var copies := _connected.size() if target == 0 else (maxi(0, _connected.size() - 1) if target < 0 else 1)
	var channel := inner.transfer_channel
	sent_by_channel[channel] = int(sent_by_channel.get(channel, 0)) + (buffer.size() + 8) * copies
	return inner.put_packet(buffer)


func _get_max_packet_size() -> int:
	return 1 << 24


func _set_transfer_channel(channel: int) -> void:
	inner.transfer_channel = channel


func _get_transfer_channel() -> int:
	return inner.transfer_channel


func _set_transfer_mode(mode: TransferMode) -> void:
	inner.transfer_mode = mode


func _get_transfer_mode() -> TransferMode:
	return inner.transfer_mode


func _set_target_peer(peer: int) -> void:
	_target = peer
	inner.set_target_peer(peer)


func _is_server() -> bool:
	return inner.get_unique_id() == 1


func _close() -> void:
	_queue.clear()
	_connected.clear()
	_gone.clear()
	inner.close()


## Whether `peer` is still connected (a peer already gone is not
## disconnected again: ENet would complain).
func has_peer(peer: int) -> bool:
	return _connected.has(peer)


func _disconnect_peer(peer: int, force: bool) -> void:
	if _connected.has(peer):
		inner.disconnect_peer(peer, force)


func _get_unique_id() -> int:
	return inner.get_unique_id()


func _set_refuse_new_connections(enable: bool) -> void:
	inner.refuse_new_connections = enable


func _is_refusing_new_connections() -> bool:
	return inner.refuse_new_connections


func _is_server_relay_supported() -> bool:
	return true


func _get_connection_status() -> ConnectionStatus:
	return inner.get_connection_status()
