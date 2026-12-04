extends RefCounted
## Two-process test of sparring between players, Hatsu sync and the shared
## world, host side. Run together with net_spar_client:
##   godot --path . -- --autotest=<dirA> --suite=net_spar_host
##   godot --path . -- --autotest=<dirB> --suite=net_spar_client
## The host directs: it sends the client commands ("do|...") and both take
## matched screenshots of each moment (h_* here, c_* there, the same camera).
##
## 1 blows both ways: a jab, a jab into a guard, the client's jab back, a Ko
##   that takes the client's last health: a yield;
## 2 the host's composed Hatsu on the client: a shot, a beam, a chain that
##   binds and drains; the client's field and a sealing shot on the host;
## 3 the classic Emitter shot on the client; the client's Enhancer surge;
## 4 the client strikes a dummy and spars with it (the host's dummy counters);
## 5 props: the client's jab and walk move crates (the host simulates
##   them), the host's the same, seen on both.

const Common := preload("res://scripts/debug/suites/net_common.gd")

## Where the two stand for blows (1 m apart, a jab's reach) and for Hatsu
## (6 m apart; 2.5 m for the client's field around itself).
const HOST_SPOT := Vector3(-4, 0, 13)
const CLIENT_SPOT := Vector3(-4, 0, 14.0)
const CLIENT_NEAR := Vector3(-4, 0, 12.0)
const HOST_FAR := Vector3(-4, 0, 9.5)
const CLIENT_FAR := Vector3(-4, 0, 15.5)

var t
var c
var player: Player


func run(t_) -> void:
	t = t_
	c = Common.new(t)
	c.prefix = "h_"
	player = t.player
	if Net.host(Common.PORT, "Host") != OK:
		push_error("[net_spar_host] could not host")
		return
	if not await c.wait_for_peers(2, 90.0):
		push_error("[net_spar_host] no client joined")
		Net.leave()
		return
	t.log_line("client joined: %s pvp=%s" % [str(Net.roster), Net.pvp])
	await t.wait(1.0)

	await _blows()
	await _hatsu()
	await _classic()
	await _dummy()
	await _props()

	_log_counters()
	Net.send_marker("bye")
	await t.wait(1.5)
	Net.leave()
	await t.wait(0.3)


# --- 1 Blows ----------------------------------------------------------------------------

func _blows() -> void:
	await _stand_off(HOST_SPOT, CLIENT_SPOT)
	_side_view()
	await t.wait(0.3)
	await c.snap("p00_stand_off")
	var start := _client_health()
	await c.tap("attack")
	await t.wait(0.1)
	await c.snap("p01_jab")
	await t.wait(0.8)
	t.log_line("jab: client health %.1f -> %.1f (as replicated)" % [start, _client_health()])

	await _do("guard_on")
	await t.wait(0.5)
	var before := _client_health()
	await c.tap("attack")
	await t.wait(0.1)
	await c.snap("p02_jab_into_guard")
	await t.wait(0.8)
	t.log_line("guarded jab: client health %.1f -> %.1f" % [before, _client_health()])
	await _do("guard_off")

	# The other way: the client jabs us.
	await _stand_off(HOST_SPOT, CLIENT_SPOT)
	_side_view()
	var mine := player.combat.health
	await _do("jab")
	await t.wait(0.6)
	t.log_line("client's jab: host health %.1f -> %.1f" % [mine, player.combat.health])

	# A Ko: more than the client has left, so the client yields.
	await _stand_off(HOST_SPOT, CLIENT_SPOT)
	_side_view()
	Input.action_press("ko")
	await t.wait(1.1)
	await c.snap("p03_ko_charged")
	before = _client_health()
	await c.tap("attack")
	await t.wait(0.18)
	await c.snap("p04_ko_lands")
	Input.action_release("ko")
	await t.wait(1.0)
	t.log_line("Ko: client health %.1f -> %.1f" % [before, _client_health()])
	await t.wait(0.4)
	await c.snap("p05_client_yields")
	await t.wait(3.4)
	await c.snap("p06_client_stood_up")
	t.log_line("after the yield: client health %.1f" % _client_health())


# --- 2 Composed Hatsu ----------------------------------------------------------------------

func _hatsu() -> void:
	player.nen.apply_design(Common.test_design("host"))
	await t.wait(0.8)
	await _stand_off(HOST_FAR, CLIENT_FAR)
	await c.aim_camera_at(player, CLIENT_FAR + Vector3.UP * 1.1)
	var composed: HatsuTechnique = player.nen.hatsu
	t.log_line("host Hatsu: %s moves=%d" % [composed.display_name(), composed.call(&"move_count")])
	var start := _client_health()

	# Bolt: a shot, gathered and thrown.
	composed.call(&"select_move", 0)
	Input.action_press("hatsu")
	await t.wait(0.7)
	await c.snap_from("h01_shot_gathered", Common.side_xf(HOST_FAR, CLIENT_FAR))
	Input.action_release("hatsu")
	await t.wait(0.12)
	await c.snap_from("h02_shot_flying", Common.side_xf(HOST_FAR, CLIENT_FAR))
	await t.wait(1.2)
	t.log_line("shot: client health %.1f -> %.1f contacts=%d" % [start, _client_health(), composed.get(&"contacts_made")])

	# Ray: a held beam pushing the client back.
	await _stand_off(HOST_FAR, CLIENT_FAR)
	await c.aim_camera_at(player, CLIENT_FAR + Vector3.UP * 1.1)
	composed.call(&"select_move", 1)
	Input.action_press("hatsu")
	await t.wait(0.9)
	await c.snap_from("h03_beam", Common.side_xf(HOST_FAR, CLIENT_FAR))
	await t.wait(0.5)
	Input.action_release("hatsu")
	await t.wait(1.0)
	t.log_line("beam: client at %s" % str(_client_pos()))

	# Chain: thrown, latched, held: the client bound and drained.
	await _stand_off(HOST_FAR, CLIENT_FAR)
	await c.aim_camera_at(player, CLIENT_FAR + Vector3.UP * 1.1)
	composed.call(&"select_move", 2)
	var ap := player.nen.aura.reserve
	Input.action_press("hatsu")
	await t.wait(0.9)
	await c.snap_from("h04_chain_latched", Common.side_xf(HOST_FAR, CLIENT_FAR))
	await t.wait(0.9)
	await c.snap_from("h05_client_bound", Common.side_xf(HOST_FAR, CLIENT_FAR))
	t.log_line("chain: client effects (mirrored) %s, host AP %.0f -> %.0f" % [str(_client_effects()), ap, player.nen.aura.reserve])
	Input.action_release("hatsu")
	await t.wait(1.2)

	# The client's turn: a field over us, then a sealing shot.
	await _stand_off(HOST_FAR, CLIENT_NEAR)
	_side_view()
	await _do("design|client")
	await _do("field")
	t.log_line("field: host effects %s speed x%.2f" % [str(_my_effects()), NenEffects.speed_of(player)])
	await _do("seal_shot")
	t.log_line("seal shot: host effects %s mode=%s" % [str(_my_effects()), AuraState.MODE_NAMES[player.nen.aura.mode]])
	await t.wait(1.0)


# --- 3 Classic techniques -----------------------------------------------------------------

func _classic() -> void:
	var fx := NenEffects.find(player)
	if fx:
		fx.clear_all()
	player.nen.apply_design(null)
	player.nen.set_nen_type(NenType.Type.EMITTER)
	await t.wait(1.0)
	await _stand_off(HOST_FAR, CLIENT_FAR)
	await c.aim_camera_at(player, CLIENT_FAR + Vector3.UP * 1.1)
	var start := _client_health()
	Input.action_press("hatsu")
	await t.wait(1.0)
	await c.snap_from("h06_aura_shot_gathered", Common.side_xf(HOST_FAR, CLIENT_FAR))
	Input.action_release("hatsu")
	await t.wait(0.15)
	await c.snap_from("h07_aura_shot_flying", Common.side_xf(HOST_FAR, CLIENT_FAR))
	await t.wait(1.2)
	t.log_line("Aura Shot: client health %.1f -> %.1f" % [start, _client_health()])
	await _do("surge")


# --- 4 Dummies -------------------------------------------------------------------------------

func _dummy() -> void:
	var dummy := Net.world.dummy(0) if Net.world else null
	if dummy == null:
		t.log_line("no dummy")
		return
	# Watch from the side.
	player.teleport(dummy.global_position + Vector3(3.0, 0, -2.5), 0.0)
	await t.wait(0.5)
	var start := dummy.health
	await _do("dummy_jab")
	t.log_line("client's blows on the dummy: host dummy health %.1f -> %.1f" % [start, dummy.health])
	var sent := Net.pvp_link.hits_sent
	await _do("dummy_spar")
	t.log_line("the host's dummy sparred with the client: counters sent %d, sparring now %s" % [
		Net.pvp_link.hits_sent - sent, dummy.sparring])


# --- 5 Props ---------------------------------------------------------------------------------

func _props() -> void:
	if Net.world == null or Net.world.props.is_empty():
		t.log_line("no props")
		return
	# The client's jab on a pyramid crate, watched from beside it.
	var crate := Common.prop_near(Common.PYRAMID_CRATES[0])
	var at := crate.global_position
	player.teleport(Vector3(at.x + 2.2, 0.0, at.z + 2.4), -PI * 0.75)
	player.camera_rig.set_view(0.0, deg_to_rad(-12))
	await t.wait(0.4)
	await _do("crate_jab")
	await t.wait(0.6)
	t.log_line("client's jab: pyramid crate %s -> %s" % [str(at), str(crate.global_position)])
	# The client walks a medium crate along.
	var medium := Common.medium_crate(0)
	var start := medium.global_position
	player.teleport(start + Vector3(1.0, -start.y, 3.0), PI)
	await t.wait(0.4)
	await _do("crate_walk")
	await t.wait(0.6)
	t.log_line("client's walk: medium crate %s -> %s" % [str(start), str(medium.global_position)])
	# Our turn: a jab on the other pyramid crate, a walk into the other medium one.
	var other := Common.prop_near(Common.PYRAMID_CRATES[1])
	var before := other.global_position
	player.teleport(Vector3(before.x, 0.0, before.z + 0.75), PI)
	player.camera_rig.set_view(0.0, deg_to_rad(-12))
	await t.wait(0.6)
	await c.tap("attack")
	await t.wait(0.12)
	await c.snap("h08_host_jabs_crate")
	await t.wait(0.8)
	t.log_line("host's jab: pyramid crate %s -> %s" % [str(before), str(other.global_position)])
	var medium_b := Common.medium_crate(1)
	var start_b := medium_b.global_position
	player.teleport(Vector3(start_b.x + 1.3, 0.0, start_b.z), -PI / 2.0)
	player.camera_rig.set_view(PI / 2.0, deg_to_rad(-18))
	await t.wait(0.6)
	Input.action_press("move_forward")
	await t.wait(1.4)
	await c.snap("h09_host_walks_crate")
	Input.action_release("move_forward")
	await t.wait(0.6)
	t.log_line("host's walk: medium crate %s -> %s" % [str(start_b), str(medium_b.global_position)])
	await t.wait(1.0) # Settled, and sent.
	var marker := "log_props"
	for rigid: RigidBody3D in [crate, medium, other, medium_b]:
		var index := Net.world.index_of_prop(rigid)
		marker += "|%d" % index
		t.log_line("host: prop %d at %s" % [index, str(rigid.global_position)])
	Net.send_marker(marker)
	await t.wait(0.5)


# --- Helpers -------------------------------------------------------------------------------

## Both in place, facing each other; our camera behind us.
func _stand_off(mine: Vector3, theirs: Vector3) -> void:
	var to := theirs - mine
	var facing := atan2(to.x, to.z)
	player.teleport(mine, facing)
	player.camera_rig.set_view(facing + PI, deg_to_rad(-14))
	await _do("place|%s|%.4f" % [var_to_str(theirs), facing + PI])
	await t.wait(0.6)


## The camera three-quarters to the side, framing both. (Blows aim where
## the camera looks, helped toward a target within 70 degrees: 50 here.)
func _side_view() -> void:
	player.camera_rig.set_view(player.visual.rotation.y + PI * 0.72, deg_to_rad(-10))


## Tells the client to do something and waits until it has.
func _do(command: String) -> void:
	Net.send_marker("do|" + command)
	var reply: String = await c.wait_for("done|", 40.0)
	if reply == "":
		t.log_line("no reply to %s" % command)


func _client_health() -> float:
	var avatar: RemotePlayer = c.remote_avatar()
	return avatar.player.combat.health if avatar else -1.0


func _client_pos() -> Vector3:
	var avatar: RemotePlayer = c.remote_avatar()
	return avatar.player.global_position if avatar else Vector3.ZERO


func _client_effects() -> Array:
	var avatar: RemotePlayer = c.remote_avatar()
	var fx := NenEffects.find(avatar.player) if avatar else null
	return fx.active.keys() if fx else []


func _my_effects() -> Array:
	var fx := NenEffects.find(player)
	return fx.active.keys() if fx else []


func _log_counters() -> void:
	var p: NetPvp = Net.pvp_link
	var h: NetHatsu = Net.hatsu_link
	var w: NetWorld = Net.world
	t.log_line("host counters: hits sent=%d taken=%d results=%d | hatsu events=%d effects sent=%d applied=%d refused=%d fx sent=%d recv=%d compel sent=%d | world sent=%d (%d B) dummy hits resolved=%d" % [
		p.hits_sent, p.hits_taken, p.results_seen, h.events_sent, h.effects_sent, h.effects_applied,
		h.effects_refused, h.fx_sent, h.fx_received, h.compels_sent, w.sent, w.last_size, w.dummy_hits_resolved])
	var avatar: RemotePlayer = c.remote_avatar()
	if avatar:
		t.log_line("client puppet: hatsu events replayed=%d snapshots=%d stale=%d" % [avatar.hatsu_events, avatar.received, avatar.stale])
