extends RefCounted
## Two-process test of joining and the social side, client side (see
## net_social_host). Finds the host in the pause menu's LAN list, joins from
## there, then does what the host asks ("do|...", answering "done|...") and
## photographs the host's matched moments (c_*). At the end: removed by the
## host, refused when it tries again, and refused as an older version.

const Common := preload("res://scripts/debug/suites/net_common.gd")
const PORT := 24714

var t
var c
var player: Player
var _sitting: TrainingSpot
## Added to the next "done|" reply.
var _extra := ""


func run(t_) -> void:
	t = t_
	c = Common.new(t)
	c.prefix = "c_"
	player = t.player
	Net.place_on_join = false
	if not await _join_from_list():
		push_error("[net_social_client] could not join from the LAN list")
		return
	t.log_line("joined as %d: %s" % [Net.my_id(), str(Net.roster)])
	var health_log := func(r: DamageModel.Result) -> void:
		t.log_line("took a blow: %.1f damage, rewound %.0f ms" % [r.damage, Net.pvp_link.last_rewind_ms])
	player.combat.hurt.connect(health_log)
	while true:
		var marker: String = await c.wait_for("", 120.0)
		if marker == "" or marker == "bye":
			break
		if marker.begins_with("do|"):
			var command := marker.substr(3)
			if command == "drop":
				await _drop()
				continue
			_extra = ""
			await _command(command)
			Net.send_marker("done|" + command.get_slice("|", 0) + _extra)
		elif marker == "expect_kick":
			await _kicked_and_refused()
			break
	c.release_camera()
	Net.leave()
	await t.wait(0.3)


## The pause menu's Multiplayer page: wait for the host in the list, join it.
func _join_from_list() -> bool:
	var menu: CanvasLayer = t.get_node("/root/SettingsMenu")
	menu.open()
	menu._show_page(menu.PAGES.find("Multiplayer"))
	var panel := menu.find_children("*", "NetPanel", true, false)[0] as NetPanel
	panel._name.text = "Haru"
	var game := {}
	var waited := 0.0
	while waited < 60.0:
		await t.wait(0.25)
		waited += 0.25
		for g: Dictionary in Net.discovery.list():
			if int(g.port) == PORT:
				game = g
		if not game.is_empty():
			break
	t.log_line("LAN list after %.1f s: %s" % [waited, str(Net.discovery.list())])
	if game.is_empty():
		menu.close()
		return false
	await t.wait(0.6)
	await t.shot("c_l01_lan_list")
	panel._on_join_game(game)
	waited = 0.0
	while Net.state != Net.State.CONNECTED and waited < 15.0:
		await t.wait(0.1)
		waited += 0.1
	await t.wait(0.4)
	await t.shot("c_l02_joined_menu")
	menu.close()
	await t.wait(0.3)
	return Net.state == Net.State.CONNECTED


func _command(command: String) -> void:
	var args := command.split("|")
	match args[0]:
		"place":
			var at: Variant = str_to_var(args[1])
			var facing := float(args[2])
			player.teleport(at as Vector3, facing)
			player.camera_rig.set_view(facing + PI, deg_to_rad(-12))
			await t.wait(0.3)
		"env":
			await t.wait(0.4)
			var clock := WorldTime.current
			var sky := WorldWeather.current
			if clock and sky:
				clock.drive(true)
				sky.drive(true)
				# drive() resets the weather here: the host's next word (every
				# few seconds) sets it again.
				await t.wait(4.6)
				t.log_line("environment: client hour %.2f state %s following=%s/%s" % [clock.hour,
					WorldWeather.STATE_NAMES[sky.state], clock.net_following, sky.net_following])
				await t.shot("c_w01_weather_follows")
				_extra = "|%.2f|%s" % [clock.hour, WorldWeather.STATE_NAMES[sky.state]]
		"env_off":
			if WorldTime.current:
				WorldTime.current.drive(false)
			if WorldWeather.current:
				WorldWeather.current.drive(false)
		"chat":
			Net.say("Hello from the other side of the valley!")
			await t.wait(0.5)
			await t.shot("c_c00_chat_log")
		"wave":
			Net.emote(NetEmote.Kind.WAVE)
			await t.wait(1.0)
			var host_front := _front_of(player)
			await c.snap_from("e02_client_wave", host_front)
			await t.wait(1.4)
		"sit":
			var stone := TrainingSpots.get_spot(TrainingSpots.KIND_MEDITATION)
			if stone:
				player.teleport(stone.seat().origin, 0.0)
				await t.wait(0.3)
				_sitting = stone if stone.begin(player) else null
				t.log_line("sitting at the stone: %s" % (_sitting != null))
				await t.wait(1.5)
		"stand":
			if _sitting:
				_sitting.end()
				_sitting = null
			await t.wait(0.5)
		"log_partner":
			var partners := Net.world.partners if Net.world else null
			if partners:
				var p := partners.node_of(0)
				t.log_line("Tsumugi here: puppet=%s states=%d events=%d act=%s phase=%s health=%.0f" % [
					p.has_meta(&"net_puppet") if p else false, partners.received, partners.events_received,
					SparringPartner.ACT_NAMES[p.act] if p else "-", SparringPartner.PHASE_NAMES[p.phase] if p else "-",
					p.health if p else -1.0])
		"sim_on":
			Net.set_simulation(true)
		"sim_off":
			Net.set_simulation(false)
		"run_away":
			Input.action_press("move_back")
			await t.wait(0.5)
			Input.action_release("move_back")
		"log_lag":
			await t.wait(0.6)
			var pvp := Net.pvp_link
			t.log_line("lag: blows taken %d, refused late %d far %d, last rewind %.0f ms, rtt %.0f ms" % [
				pvp.hits_taken, pvp.refused_late, pvp.refused_far, pvp.last_rewind_ms, Net.rtt_ms])
		_:
			t.log_line("unknown command " + command)


func _front_of(body: Node3D) -> Transform3D:
	var facing: float = (body as Player).visual.rotation.y
	var forward := Basis(Vector3.UP, facing) * Vector3(0, 0, 1)
	var eye := body.global_position + forward * 3.2 + Vector3.UP * 1.5
	return Transform3D.IDENTITY.translated(eye).looking_at(body.global_position + Vector3.UP * 1.2, Vector3.UP)


## Drops the connection as a network fault would, then waits for the
## reconnect (the host notices on its side).
func _drop() -> void:
	var name_before := Net.player_name
	Net.simulate_drop()
	t.log_line("dropped: state %s" % Net.State.keys()[Net.state])
	await t.wait(0.4)
	await t.shot("c_r00_reconnecting")
	var waited := 0.0
	while Net.state != Net.State.CONNECTED and waited < 30.0:
		await t.wait(0.1)
		waited += 0.1
	t.log_line("reconnected after %.1f s as %d, name %s -> %s" % [waited, Net.my_id(), name_before, Net.player_name])


## Removed by the host; trying again is refused; an old version is refused.
func _kicked_and_refused() -> void:
	var waited := 0.0
	while Net.state != Net.State.OFFLINE and waited < 10.0:
		await t.wait(0.1)
		waited += 0.1
	t.log_line("removed: state %s, message '%s'" % [Net.State.keys()[Net.state], Net.last_error])
	await t.shot("c_k01_removed")
	Net.join("127.0.0.1", PORT, "Haru")
	waited = 0.0
	while Net.state != Net.State.OFFLINE and waited < 10.0:
		await t.wait(0.1)
		waited += 0.1
	t.log_line("rejoin: '%s'" % Net.last_error)
	Net.hello_protocol = Net.PROTOCOL - 1
	Net._token = "old-game"
	Net.join("127.0.0.1", PORT, "Old")
	waited = 0.0
	while Net.state != Net.State.OFFLINE and waited < 10.0:
		await t.wait(0.1)
		waited += 0.1
	t.log_line("older version: '%s'" % Net.last_error)
	var menu: CanvasLayer = t.get_node("/root/SettingsMenu")
	menu.open()
	menu._show_page(menu.PAGES.find("Multiplayer"))
	await t.wait(0.5)
	await t.shot("c_k02_version_refused")
	menu.close()
	Net.hello_protocol = Net.PROTOCOL
