extends RefCounted
## Two-process test of sparring between players, client side (see
## net_spar_host). Joins 127.0.0.1, then does what the host asks ("do|...",
## answering "done|...") and photographs every moment the host marks (c_*),
## with the host's camera, once the host's puppet shows that moment.

const Common := preload("res://scripts/debug/suites/net_common.gd")

var t
var c
var player: Player


func run(t_) -> void:
	t = t_
	c = Common.new(t)
	c.prefix = "c_"
	player = t.player
	Net.place_on_join = false
	var joined := false
	for attempt in 8:
		Net.join("127.0.0.1", Common.PORT, "Client")
		var waited := 0.0
		while Net.state == Net.State.CONNECTING and waited < 6.0:
			await t.wait(0.1)
			waited += 0.1
		if Net.state == Net.State.CONNECTED:
			joined = true
			break
		await t.wait(1.5)
	if not joined:
		push_error("[net_spar_client] could not join")
		return
	t.log_line("joined as %d: %s pvp=%s" % [Net.my_id(), str(Net.roster), Net.pvp])
	var health_log := func(r: DamageModel.Result) -> void:
		t.log_line("took a blow: %.1f damage (%s%s) health now %.1f" % [r.damage,
			DamageModel.VERDICT_LABELS[r.verdict], " blocked" if r.blocked else "", player.combat.health])
	player.combat.hurt.connect(health_log)

	while Net.online:
		var marker: String = await c.wait_for("", 90.0)
		if marker == "" or marker == "bye":
			break
		if marker.begins_with("do|"):
			var command := marker.substr(3)
			await _command(command)
			Net.send_marker("done|" + command.get_slice("|", 0))
		elif marker.begins_with("log_props|"):
			_log_props(marker)
	_log_counters()
	c.release_camera()
	Net.leave()
	await t.wait(0.3)


func _command(command: String) -> void:
	var args := command.split("|")
	match args[0]:
		"place":
			var at: Variant = str_to_var(args[1])
			var facing := float(args[2])
			var fx := NenEffects.find(player)
			if fx:
				fx.clear_all()
			player.teleport(at as Vector3, facing)
			player.camera_rig.set_view(facing + PI, deg_to_rad(-14))
		"guard_on":
			Input.action_press("guard")
		"guard_off":
			Input.action_release("guard")
		"jab":
			await c.tap("attack")
			await t.wait(0.1)
			await c.snap("p07_client_jabs")
			await t.wait(0.4)
		"hp":
			player.combat.health = float(args[1])
		"design":
			player.nen.apply_design(Common.test_design(args[1]))
			await t.wait(0.8)
		"field":
			await _field()
		"seal_shot":
			await _seal_shot()
		"surge":
			await _surge()
		"dummy_jab":
			await _dummy_jab()
		"dummy_spar":
			await _dummy_spar()
		"crate_jab":
			await _crate_jab()
		"crate_walk":
			await _crate_walk()
		_:
			t.log_line("unknown command " + command)


func _host_spot() -> Vector3:
	var avatar: RemotePlayer = c.remote_avatar()
	return avatar.player.global_position if avatar else Vector3.ZERO


func _field() -> void:
	var composed: HatsuTechnique = player.nen.hatsu
	await c.aim_camera_at(player, _host_spot())
	composed.call(&"select_move", 0)
	await c.tap("hatsu")
	await t.wait(1.6)
	await c.snap_from("c09_field_on_host", Common.side_xf(player.global_position, _host_spot()))
	_probe_field()
	await t.wait(1.2)
	await c.snap_from("c10_field_held", Common.side_xf(player.global_position, _host_spot()))


## What a field around us reaches: everything inside 4.5 m, and where the
## host's body comes in that list (a carrier looks at the first 32).
func _probe_field() -> void:
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 4.5
	cylinder.height = 3.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = cylinder
	query.transform = Transform3D(Basis.IDENTITY, player.global_position + Vector3.UP * 1.5)
	query.exclude = [player.get_rid()]
	var hits := player.get_world_3d().direct_space_state.intersect_shape(query, 256)
	var at := -1
	var kinds := {}
	for i in hits.size():
		var body: Object = hits[i].collider
		if body is NetHurtbox:
			at = i
		var kind := "%s/%s" % [body.get_class(), (body as Node).get_parent().name if body is Node and (body as Node).get_parent() else "?"]
		kinds[kind] = int(kinds.get(kind, 0)) + 1
	t.log_line("field probe: %d bodies inside, the host's hurtbox at %d: %s" % [hits.size(), at, str(kinds)])


func _seal_shot() -> void:
	var composed: HatsuTechnique = player.nen.hatsu
	composed.call(&"select_move", 0)
	await c.tap("hatsu") # Closes the field.
	await t.wait(0.6)
	await c.aim_camera_at(player, _host_spot() + Vector3.UP * 1.1)
	composed.call(&"select_move", 1)
	Input.action_press("hatsu")
	await t.wait(0.6)
	Input.action_release("hatsu")
	await t.wait(0.9)
	await c.snap_from("c11_host_sealed", Common.side_xf(player.global_position, _host_spot()))


func _surge() -> void:
	var fx := NenEffects.find(player)
	if fx:
		fx.clear_all()
	player.nen.apply_design(null)
	player.nen.set_nen_type(NenType.Type.ENHANCER)
	await t.wait(0.8)
	Input.action_press("hatsu")
	await t.wait(1.3)
	await c.snap_from("c12_client_surge", Common.side_xf(player.global_position, _host_spot()))
	Input.action_release("hatsu")
	await t.wait(0.6)


func _dummy_jab() -> void:
	var dummy := Net.world.dummy(0)
	var face := (Vector3(9.0, 0, 3.0) - dummy.global_position)
	face.y = 0.0
	var spot := dummy.global_position + face.normalized() * 1.05
	var facing := atan2(dummy.global_position.x - spot.x, dummy.global_position.z - spot.z)
	player.teleport(spot, facing)
	player.camera_rig.set_view(facing + PI + 0.5, deg_to_rad(-12))
	await t.wait(0.6)
	var start := dummy.health
	await c.tap("attack")
	await t.wait(0.12)
	await c.snap("c13_client_hits_dummy")
	await t.wait(0.5)
	await c.tap("attack")
	await t.wait(0.9)
	t.log_line("my blows on the dummy: shown health %.1f -> %.1f (host state)" % [start, dummy.health])


func _dummy_spar() -> void:
	var dummy := Net.world.dummy(0)
	var taken := Net.pvp_link.hits_taken
	_interact()
	await t.wait(0.5)
	t.log_line("sparring shown on my dummy: %s" % dummy.sparring)
	Input.action_press("guard")
	var waited := 0.0
	while Net.pvp_link.hits_taken == taken and waited < 8.0:
		await t.wait(0.1)
		waited += 0.1
	await t.wait(0.05)
	await c.snap("c14_dummy_counter")
	Input.action_release("guard")
	t.log_line("dummy counters taken: %d (after %.1f s)" % [Net.pvp_link.hits_taken - taken, waited])
	_interact()
	await t.wait(0.6)
	t.log_line("sparring after stopping: %s" % dummy.sparring)


## Interact goes through _unhandled_input (the dummy's prompt): a real event.
func _interact() -> void:
	var press := InputEventAction.new()
	press.action = &"interact"
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventAction.new()
	release.action = &"interact"
	Input.parse_input_event(release)


func _crate_jab() -> void:
	# A jab on a chest-high crate (the pyramid's third layer): the fist's push
	# goes to the host (PlayerCombat.prop_push_hook).
	var crate := Common.prop_near(Common.PYRAMID_CRATES[0])
	var log_struck := func(target: Object, _r: DamageModel.Result) -> void:
		t.log_line("my fist reached %s (prop %d)" % [str(target), Net.world.index_of_prop(target as Node)])
	player.combat.struck.connect(log_struck)
	var at := crate.global_position
	player.teleport(Vector3(at.x, 0.0, at.z + 0.75), PI)
	player.camera_rig.set_view(0.0, deg_to_rad(-12))
	await t.wait(0.6)
	var pushes := Net.world.prop_pushes_sent
	await c.tap("attack")
	await t.wait(0.12)
	await c.snap("c15_client_jabs_crate")
	await t.wait(0.8)
	player.combat.struck.disconnect(log_struck)
	t.log_line("my jab: crate %s -> %s (pushes sent %d)" % [str(at), str(crate.global_position), Net.world.prop_pushes_sent - pushes])


func _crate_walk() -> void:
	# Walking into a medium crate: the momentum our body gives it goes to the host.
	var crate := Common.medium_crate(0)
	var at := crate.global_position
	player.teleport(Vector3(at.x + 1.3, 0.0, at.z), -PI / 2.0)
	player.camera_rig.set_view(PI / 2.0, deg_to_rad(-18))
	await t.wait(0.6)
	var pushes := Net.world.prop_pushes_sent
	Input.action_press("move_forward")
	await t.wait(1.4)
	await c.snap("c16_client_walks_crate")
	Input.action_release("move_forward")
	await t.wait(0.6)
	t.log_line("my walk: crate %s -> %s (pushes sent %d)" % [str(at), str(crate.global_position), Net.world.prop_pushes_sent - pushes])


## "log_props|i|j...": where those props are here (compare with the host's).
func _log_props(marker: String) -> void:
	var parts := marker.split("|")
	for k in range(1, parts.size()):
		var rigid := Net.world.prop(int(parts[k]))
		if rigid:
			t.log_line("here: prop %s at %s" % [parts[k], str(rigid.global_position)])


func _log_counters() -> void:
	var p: NetPvp = Net.pvp_link
	var h: NetHatsu = Net.hatsu_link
	if p == null:
		return
	t.log_line("client counters: hits sent=%d taken=%d results=%d yields=%d | hatsu events=%d effects sent=%d applied=%d refused=%d fx sent=%d recv=%d compel recv=%d | world recv=%d dummy hits sent=%d" % [
		p.hits_sent, p.hits_taken, p.results_seen, p.yields, h.events_sent, h.effects_sent, h.effects_applied,
		h.effects_refused, h.fx_sent, h.fx_received, h.compels_received, Net.world.received, Net.world.dummy_hits_sent])
	var avatar: RemotePlayer = c.remote_avatar()
	if avatar:
		t.log_line("host puppet: hatsu events replayed=%d snapshots=%d stale=%d" % [avatar.hatsu_events, avatar.received, avatar.stale])
