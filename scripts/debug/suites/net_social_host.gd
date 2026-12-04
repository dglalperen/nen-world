extends RefCounted
## Two-process test of joining and the social side, host side. Run with
## net_social_client (both windowed: each takes screenshots):
##   godot --path . -- --autotest=<dirA> --suite=net_social_host
##   godot --path . -- --autotest=<dirB> --suite=net_social_client
## The host hosts on 24714 as "Kite"; the client finds it in the LAN list
## and joins from there. Then: pings in the HUD, the time of day and the
## weather following the host, chat (log and bubble), emotes (bow, wave),
## a training spot held by the other player, a bout with Tsumugi seen from
## the client, blows under a simulated bad link (lag compensation), a lost
## connection and the reconnect, removing the client, and a client with
## another version refused with a clear message.

const Common := preload("res://scripts/debug/suites/net_common.gd")
const PORT := 24714

var t
var c
var player: Player


func run(t_) -> void:
	t = t_
	c = Common.new(t)
	c.prefix = "h_"
	player = t.player
	Net.place_on_join = false
	if Net.host(PORT, "Kite") != OK:
		push_error("[net_social_host] could not host")
		return
	t.log_line("hosting on %d, answering LAN searches: %s" % [PORT, Net.discovery.answering])
	if not await c.wait_for_peers(2, 120.0):
		push_error("[net_social_host] nobody joined")
		Net.leave()
		return
	var client_id := _client_id()
	t.log_line("joined: %s slots=%s" % [str(Net.roster), str(Net.slots)])
	player.teleport(Vector3(0, 0, 6), PI)
	player.camera_rig.set_view(0.0, deg_to_rad(-12))
	await _do("place|%s|%.3f" % [var_to_str(Vector3(-1.6, 0, 4.2)), 0.0])
	await t.wait(3.0)
	t.log_line("pings: %s" % str(Net.pings))

	await _environment()
	await _chat()
	await _emotes()
	await _spot()
	await _tsumugi()
	await _lag(client_id)
	await _reconnect(client_id)
	await _kick()
	await t.wait(1.0)
	t.log_line(Net.bandwidth_report())
	Net.leave()
	await t.wait(0.5)


func _client_id() -> int:
	for id: int in Net.roster:
		if id != 1:
			return id
	return 0


func _do(command: String, timeout := 40.0) -> String:
	Net.send_marker("do|" + command)
	var reply: String = await c.wait_for("done|", timeout)
	if reply == "":
		t.log_line("no reply to %s" % command)
	return reply


func _front_of(body: Node3D, distance := 3.2, height := 1.5) -> Transform3D:
	var facing: float = (body as Player).visual.rotation.y if body is Player else 0.0
	var forward := Basis(Vector3.UP, facing) * Vector3(0, 0, 1)
	var eye := body.global_position + forward * distance + Vector3.UP * height
	return Transform3D.IDENTITY.translated(eye).looking_at(body.global_position + Vector3.UP * 1.2, Vector3.UP)


# --- Time and weather ----------------------------------------------------------------------

func _environment() -> void:
	var clock := WorldTime.current
	var sky := WorldWeather.current
	if clock == null or sky == null:
		t.log_line("no clock or weather in this scene")
		return
	clock.drive(true)
	sky.drive(true)
	clock.set_hour(18.4)
	sky.set_state(WorldWeather.State.RAIN, true)
	Net._send_env(0)
	await t.wait(0.6)
	var reply := await _do("env")
	t.log_line("environment: host hour %.2f state %s | client says %s" % [clock.hour,
		WorldWeather.STATE_NAMES[sky.state], reply])
	clock.set_hour(15.5)
	sky.set_state(WorldWeather.State.CLEAR, true)
	Net._send_env(0)
	await t.wait(0.5)
	clock.drive(false)
	sky.drive(false)
	await _do("env_off")


# --- Chat ------------------------------------------------------------------------------------

func _chat() -> void:
	Net.say("Ready when you are.")
	await t.wait(0.3)
	await _do("chat")
	await t.wait(0.4)
	var avatar: RemotePlayer = Net.avatars.get(_client_id())
	if avatar:
		# The client's line in our log, and over its head.
		var xf := _front_of(avatar.player, 3.4, 1.7)
		await c.snap_from("c01_chat", xf)
	Net.hud().open_chat()
	await t.wait(0.2)
	await t.shot("h_c02_chat_typing")
	Net.hud().close_chat()


# --- Emotes and name tags --------------------------------------------------------------------

func _emotes() -> void:
	player.teleport(Vector3(0, 0, 6), PI)
	await t.wait(0.4)
	Net.emote(NetEmote.Kind.BOW)
	await t.wait(1.0)
	await c.snap_from("e01_bow", _front_of(player))
	await t.wait(1.6)
	await _do("wave")
	await t.wait(0.5)
	Net.emote(NetEmote.Kind.WAVE)
	await t.wait(1.0)
	await c.snap_from("e03_host_wave", _front_of(player))
	await t.wait(1.5)
	# Name tags and the player list: both bodies from behind the host.
	player.camera_rig.set_view(PI * 0.15, deg_to_rad(-14))
	await t.wait(0.5)
	await t.shot("h_n01_name_tags_and_list")


# --- Training spots ---------------------------------------------------------------------------

func _spot() -> void:
	var stone := TrainingSpots.get_spot(TrainingSpots.KIND_MEDITATION)
	if stone == null:
		t.log_line("no meditation stone")
		return
	await _do("sit", 20.0)
	await t.wait(2.5)
	t.log_line("spot: meditation stone free=%s occupant=%s" % [stone.is_free(),
		stone._occupant_name() if not stone.is_free() else "-"])
	var seat := stone.seat()
	var near := seat.origin + seat.basis.z * 1.6 + seat.basis.x * 0.6
	player.teleport(near, atan2(seat.origin.x - near.x, seat.origin.z - near.z))
	await t.wait(0.6)
	var xf := Transform3D.IDENTITY.translated(seat.origin + seat.basis.z * 3.0 + Vector3.UP * 1.6).looking_at(
		seat.origin + Vector3.UP * 0.8, Vector3.UP)
	await c.snap_from("s01_spot_taken", xf)
	t.log_line("host's prompt there: %s" % (stone._prompt.text if stone._prompt.visible else "(hidden)"))
	await _do("stand")
	await t.wait(1.0)
	t.log_line("spot after standing: free=%s" % stone.is_free())


# --- Tsumugi --------------------------------------------------------------------------------

func _tsumugi() -> void:
	var partner := t.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	if partner == null or Net.world == null:
		t.log_line("no Tsumugi here")
		return
	t.log_line("Tsumugi is partner %s" % str(Net.ref_of(partner)))
	var home := partner.global_position
	var spot := home + Basis(Vector3.UP, partner.facing) * Vector3(0, 0, 2.2)
	player.teleport(spot, atan2(home.x - spot.x, home.z - spot.z))
	await _do("place|%s|%.3f" % [var_to_str(spot + Vector3(3.5, 0, 1.5)), 0.0])
	await t.wait(0.5)
	partner.start_bout(player)
	await t.wait(1.0)
	var side := Common.side_xf(player.global_position, partner.global_position)
	await c.snap_from("t01_bow_in", side)
	await t.wait(2.6)
	partner.autonomous = false
	await t.wait(0.4)
	var before := player.combat.health
	partner.throw(OpponentBrain.Move.JAB, AuraFlow.Region.HEAD)
	await t.wait(0.42)
	await c.snap_from("t02_tsumugi_jabs", Common.side_xf(player.global_position, partner.global_position))
	await t.wait(0.8)
	partner.throw(OpponentBrain.Move.HEAVY, AuraFlow.Region.TORSO)
	await t.wait(0.85)
	await c.snap_from("t03_tsumugi_heavy", Common.side_xf(player.global_position, partner.global_position))
	await t.wait(1.0)
	t.log_line("bout: host health %.1f -> %.1f, partner events sent %d" % [before, player.combat.health,
		Net.world.partners.events_sent])
	await _do("log_partner")
	partner.autonomous = true
	partner.end_bout("stopped")
	await t.wait(2.5)


# --- Lag compensation -------------------------------------------------------------------------

func _lag(client_id: int) -> void:
	await _do("sim_on")
	Net.set_simulation(true)
	var me := Vector3(0, 0, 6)
	var them := Vector3(0, 0, 4.9)
	# Face each other (as net_common's stand-off does).
	var facing := atan2(them.x - me.x, them.z - me.z)
	player.teleport(me, facing)
	await _do("place|%s|%.3f" % [var_to_str(them), facing + PI])
	await t.wait(1.2)
	var avatar: RemotePlayer = Net.avatars.get(client_id)
	var sent := Net.pvp_link.hits_sent
	for i in 4:
		player.teleport(me, facing)
		player.camera_rig.set_view(facing + PI, deg_to_rad(-6))
		await t.wait(0.1)
		await c.tap("attack")
		await t.wait(0.7)
	t.log_line("lag: jabs sent %d, puppet delay %.0f ms jitter %.0f ms, rtt %d ms" % [Net.pvp_link.hits_sent - sent,
		avatar.buffer.delay_ms if avatar else -1.0, avatar.buffer.jitter_ms if avatar else -1.0, Net.ping_ms(client_id)])
	# The client runs while we jab: blows on where we saw it.
	await _do("run_away")
	await t.wait(0.2)
	await c.tap("attack")
	await t.wait(1.0)
	await _do("log_lag")
	Net.set_simulation(false)
	await _do("sim_off")


# --- Losing the connection -----------------------------------------------------------------

func _reconnect(client_id: int) -> void:
	var name_before: String = Net.roster.get(client_id, "")
	Net.send_marker("do|drop")
	var waited := 0.0
	while Net.roster.size() > 1 and waited < 20.0:
		await t.wait(0.1)
		waited += 0.1
	t.log_line("reconnect: dropped after %.1f s" % waited)
	waited = 0.0
	while Net.roster.size() < 2 and waited < 30.0:
		await t.wait(0.1)
		waited += 0.1
	var now_id := _client_id()
	t.log_line("reconnect: back after %.1f s as %d (was %d), name %s -> %s" % [waited, now_id, client_id, name_before,
		Net.roster.get(now_id, "-")])
	await t.wait(2.0)
	await t.shot("h_r01_back")


# --- Removing a player, and an old game ------------------------------------------------------

func _kick() -> void:
	var id := _client_id()
	Net.send_marker("expect_kick")
	await t.wait(0.5)
	Net.kick(id)
	await t.wait(1.0)
	t.log_line("after kick: roster %s" % str(Net.roster))
	# The client tries again (refused: removed), then as an old version.
	var waited := 0.0
	while waited < 20.0:
		await t.wait(0.5)
		waited += 0.5
	await t.shot("h_k01_after_kick")
	t.log_line("after the client's attempts: roster %s" % str(Net.roster))
