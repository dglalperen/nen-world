extends RefCounted
## Playtest for the body-side carriers of composed Hatsu (Enhancement,
## Transmutation, Manipulation, Specialization): each applied as a one-move
## design through NenController.apply_design() and used through the
## controller's code controls, with screenshots of the wind-up, the active
## state and the contact, and every contact logged.
##
## - Whole Body (heal, twice): the gather into the cupped hands, the pulse.
## - Laden Blows (electric): the fists meeting and torn apart, armed, landing.
## - One Point (heavy), Current, Tacky Grip (on a wall, then on a crate).
## - Puppet Line and Sentinel on crates, into dummies.
## - Possession: a dummy struck then taken and steered, the sparring partner
##   fighting it with its Ten, a crate carried, and nothing to take (fizzle).
## - Foresight and Rewind (heal on the user).
## - Laden Blows under In, then seen with Gyo; and a mist property.

const T := NenType.Type

var t
var player: Player
var nen: NenController
var rig: CameraRig
var _counts := {}
var _logged := {}
var _struck := 0


func run(t_) -> void:
	t = t_
	player = t.player
	nen = player.nen
	rig = player.camera_rig
	for dummy: TrainingDummy in _dummies():
		dummy.hit_taken.connect(func(r: DamageModel.Result) -> void:
			t.log_line("  %s hit: %.1f dmg (attacker %.2f)" % [dummy.name, r.damage, r.attacker_density]))
	player.combat.struck.connect(func(_target: Object, _r: DamageModel.Result) -> void: _struck += 1)
	await _body()
	await _strike()
	await _one_point()
	await _current()
	await _cling()
	await _puppet_line()
	await _sentinel()
	await _puppet()
	await _foresight()
	await _rewind()
	await _concealed()
	_release_inputs()
	nen.apply_design(null)
	nen.set_nen_type(T.ENHANCER)
	await t.wait(0.3)
	t.log_line("contacts per carrier: %s" % [_counts])
	t.log_line("fps at the end: %d" % Engine.get_frames_per_second())


# --- Enhancement ---------------------------------------------------------------------

func _body() -> void:
	var c := await _use(&"body", &"plain", {&"pulses": 0.34, &"gather": 0.3}, [{"id": &"heal", "level": 1}])
	player.teleport(Vector3(0, 0, 6), PI)
	rig.set_view(deg_to_rad(150), deg_to_rad(-6))
	rig.distance = 3.2
	player.combat.health = 55.0
	await t.wait(0.8)
	await t.shot("b00_body_idle")
	nen.hatsu_press()
	await t.wait(0.05)
	nen.hatsu_release()
	await t.wait(0.3)
	_status("body gathering")
	await t.shot("b01_body_gathering")
	await t.wait(0.18)
	await t.shot("b01b_body_gathered")
	await t.wait_until(func() -> bool: return int(c.get("_phase")) == 2, 2.0)
	await t.wait(0.03)
	await t.shot("b02_body_pulse")
	await t.wait(0.12)
	await t.shot("b03_body_pulse_through")
	rig.set_view(deg_to_rad(100), deg_to_rad(-4))
	await t.wait_until(func() -> bool: return int(c.get("_phase")) == 1, 2.0)
	await t.wait(0.25)
	await t.shot("b04_body_regather_side")
	await t.wait_until(func() -> bool: return not c.is_active(), 4.0)
	_status("body done")
	await t.shot("b05_body_settled")
	# Heavy, four pulses, a quick gather: logged only.
	c = await _use(&"body", &"heavy", {&"pulses": 1.0, &"gather": 1.0}, [{"id": &"shield", "level": 1}])
	nen.hatsu_press()
	nen.hatsu_release()
	await t.wait(0.5)
	await t.shot("b06_body_heavy")
	await t.wait_until(func() -> bool: return not c.is_active(), 6.0)
	_status("body heavy x4")
	# The shield it left would hide the next carrier's look.
	NenEffects.of(player).clear_all()


func _strike() -> void:
	var c := await _use(&"strike", &"electric", {&"blows": 0.5})
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 1.15)
	await t.wait(0.6)
	nen.hatsu_press()
	await t.wait(0.16)
	await _frozen_shot("s01_strike_fists_meet", facing + deg_to_rad(35), -6.0, 2.6)
	await t.wait(0.1)
	await _frozen_shot("s02_strike_torn_apart", facing + deg_to_rad(35), -6.0, 2.6)
	nen.hatsu_release()
	await t.wait(0.35)
	_status("strike armed")
	await _frozen_shot("s03_strike_armed", facing + deg_to_rad(30), -8.0, 2.4)
	await _frozen_shot("s03b_strike_armed_side", facing + deg_to_rad(95), -4.0, 2.6)
	var before := _struck
	t.press_once("attack")
	await t.wait_until(func() -> bool: return _struck > before, 1.0)
	await t.wait(0.02)
	await _frozen_shot("s04_strike_jab_lands", facing + deg_to_rad(60), -6.0, 3.0)
	# The dummy rocks back from each charged blow: let it come upright.
	await t.wait(0.9)
	t.press_once("attack")
	await t.wait_until(func() -> bool: return _struck > before + 1, 1.0)
	await t.wait(0.05)
	await t.shot("s05_strike_cross_lands")
	await t.wait(0.4)
	_status("strike after two")
	await t.wait(0.5)
	t.press_once("attack")
	await t.wait(0.8)
	_status("strike after three")
	await t.wait(0.6)
	await t.shot("s06_strike_spent")
	t.log_line("strike active after spending: %s" % c.is_active())


func _one_point() -> void:
	await _use(&"one_point", &"heavy", {&"concentration": 0.8})
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 1.15)
	await t.wait(0.6)
	nen.hatsu_press()
	await t.wait(1.0)
	_status("one point gathered")
	await _frozen_shot("o01_one_point_gathered", facing + deg_to_rad(40), -8.0, 2.6)
	var landed := _struck
	t.press_once("attack")
	await t.wait(0.6)
	t.press_once("attack")
	await t.wait_until(func() -> bool: return player.combat.striking and player.combat.seq.current.side == 1, 1.0)
	await t.wait(0.12)
	await _frozen_shot("o02_one_point_cross", facing + deg_to_rad(70), -6.0, 3.2)
	await t.wait(0.4)
	t.log_line("one point: %d blows landed, %d contacts" % [_struck - landed, int(_counts.get(&"one_point", 0))])
	nen.hatsu_release()
	await t.wait(0.5)


# --- Transmutation -------------------------------------------------------------------

func _current() -> void:
	await _use(&"current", &"plain", {&"arc": 0.8})
	var dummy := _dummies()[1]
	var facing := _stand_before(dummy, 1.15)
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.6)
	await _frozen_shot("u01_current_charged", facing + deg_to_rad(40), -8.0, 2.4)
	var before := _struck
	t.press_once("attack")
	await t.wait(0.32)
	t.press_once("attack")
	await t.wait_until(func() -> bool: return _struck > before, 1.2)
	await _frozen_shot("u02_current_discharge", facing + deg_to_rad(65), -6.0, 3.2)
	await t.wait(0.4)
	nen.hatsu_release()
	await t.wait(0.5)


func _cling() -> void:
	var c := await _use(&"cling", &"adhesive")
	# A wall of the ledge course (front face at z = -22).
	player.teleport(Vector3(0.2, 0, -21.0), PI)
	rig.set_view(deg_to_rad(-30), deg_to_rad(-12))
	rig.distance = 4.0
	await t.wait(0.4)
	nen.hatsu_press()
	Input.action_press("move_forward")
	await t.wait(1.2)
	Input.action_release("move_forward")
	_status("cling wall")
	await t.shot("g01_cling_wall")
	nen.hatsu_release()
	await t.wait(0.6)
	# The heavy block: a loose body, so what the palms hold is reached.
	var block := _heaviest_crate()
	if block == null:
		t.log_line("cling: no heavy block in the scene")
		return
	var to := block.global_position - player.global_position
	var front := Vector3(to.x, 0, to.z).normalized()
	var spot := block.global_position - front * 1.25
	spot.y = 0.0
	var facing := atan2(front.x, front.z)
	player.teleport(spot, facing)
	rig.set_view(facing + PI + deg_to_rad(40), deg_to_rad(-12))
	rig.distance = 3.6
	await t.wait(0.4)
	var before := int(_counts.get(&"cling", 0))
	nen.hatsu_press()
	Input.action_press("move_forward")
	await t.wait_until(func() -> bool: return c.get("technique").call(&"is_clinging"), 1.2)
	await t.wait(0.15)
	Input.action_release("move_forward")
	await t.wait(1.0)
	_status("cling block")
	await t.shot("g02_cling_block")
	t.log_line("cling on the block: %d contacts, clinging %s" % [int(_counts.get(&"cling", 0)) - before,
		c.get("technique").call(&"is_clinging")])
	nen.hatsu_release()
	await t.wait(0.5)


# --- Manipulation --------------------------------------------------------------------

func _puppet_line() -> void:
	var c := await _use(&"puppet_line", &"edged")
	var dummy := _dummies()[0]
	var crate := _crate_near(dummy.global_position)
	if crate == null:
		t.log_line("puppet line: no loose object")
		return
	_place_before(crate, dummy, 4.0)
	await t.wait(0.5)
	var to_crate := crate.global_position - dummy.global_position
	to_crate.y = 0.0
	var spot := crate.global_position - to_crate.normalized() * 3.0
	spot.y = 0.0
	var facing := atan2(to_crate.x, to_crate.z)
	player.teleport(spot, facing)
	var technique: Object = c.get("technique")
	technique.set("aim_override", crate.global_position)
	rig.set_view(facing + PI, deg_to_rad(-10))
	rig.distance = 3.5
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(1.0)
	_status("puppet line holding")
	await _frozen_shot("l01_line_holding", facing + PI + deg_to_rad(50), -10.0, 4.5)
	technique.set("aim_override", dummy.global_position + Vector3.UP * 1.1)
	await t.wait(0.3)
	var before := int(_counts.get(&"puppet_line", 0))
	nen.hatsu_release()
	await t.wait(0.12)
	_watch(facing + deg_to_rad(80), -8.0, 6.0)
	await t.shot("l02_line_thrown")
	await t.wait_until(func() -> bool: return int(_counts.get(&"puppet_line", 0)) > before, 2.0)
	await t.shot("l03_line_hit")
	technique.set("aim_override", Vector3.INF)
	await t.wait(1.5)


func _sentinel() -> void:
	var c := await _use(&"sentinel", &"electric", {&"vigilance": 0.8})
	var dummy := _dummies()[1]
	var crate := _crate_near(dummy.global_position)
	if crate == null:
		t.log_line("sentinel: no loose object")
		return
	var to_crate := crate.global_position - dummy.global_position
	to_crate.y = 0.0
	var spot := crate.global_position - to_crate.normalized() * 3.0
	spot.y = 0.0
	var facing := atan2(to_crate.x, to_crate.z)
	player.teleport(spot, facing)
	var technique: Object = c.get("technique")
	technique.set("aim_override", crate.global_position)
	rig.set_view(facing + PI, deg_to_rad(-10))
	rig.distance = 3.5
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(1.2)
	nen.hatsu_release()
	technique.set("aim_override", Vector3.INF)
	_status("sentinel")
	_watch(facing + PI + deg_to_rad(60), -16.0, 5.0)
	await t.wait(0.05)
	await t.shot("n01_sentinel_hovering")
	var near := dummy.global_position + (spot - dummy.global_position).normalized() * 4.0
	near.y = player.global_position.y
	player.global_position = near
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	rig.snap_to_target()
	var toward := atan2(dummy.global_position.x - near.x, dummy.global_position.z - near.z)
	_watch(toward + PI + deg_to_rad(55), -12.0, 6.5)
	var before := int(_counts.get(&"sentinel", 0))
	await t.wait_until(func() -> bool: return int(_counts.get(&"sentinel", 0)) > before, 5.0)
	await t.shot("n02_sentinel_rammed")
	_status("sentinel after")
	# Called off with a second press.
	nen.hatsu_press()
	nen.hatsu_release()
	await t.wait(0.6)
	t.log_line("sentinel after calling off: active %s" % c.is_active())


func _puppet() -> void:
	var c := await _use(&"puppet", &"plain", {&"duration": 0.6}, [{"id": &"drain", "level": 0}])
	# A dummy, struck first (the touch is the medium).
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 1.1)
	await t.wait(0.5)
	var before := _struck
	t.press_once("attack")
	await t.wait_until(func() -> bool: return _struck > before, 1.0)
	t.log_line("puppet: dummy struck %s, touched %s" % [_struck > before, BtTouchLog.of(player).touched(dummy, 5.0)])
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.16)
	_status("puppet latching")
	await _frozen_shot("p01_puppet_latch", facing + deg_to_rad(50), -8.0, 3.0)
	await t.wait(0.4)
	Input.action_press("move_left")
	await t.wait(0.8)
	_status("puppet steering dummy")
	_log_compel(dummy)
	await _frozen_shot("p02_puppet_dummy", facing + deg_to_rad(70), -10.0, 3.6)
	await _frozen_shot("p02b_puppet_hands", facing + deg_to_rad(150), -4.0, 1.9)
	Input.action_release("move_left")
	nen.hatsu_release()
	await t.wait(0.1)
	await t.shot("p03_puppet_let_go")
	await t.wait(0.5)

	# The sparring partner: struck, taken, steered; its Ten fights back.
	var partner := player.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	if partner:
		var forward := Vector3(sin(partner.facing), 0, cos(partner.facing))
		var spot := partner.global_position + forward * 1.2
		spot.y = 0.0
		var face := atan2(-forward.x, -forward.z)
		player.teleport(spot, face)
		_aim_behind(face, -6.0)
		await t.wait(0.5)
		before = _struck
		t.press_once("attack")
		await t.wait_until(func() -> bool: return _struck > before, 1.0)
		t.log_line("partner struck: %s" % (_struck > before))
		await t.wait(0.4)
		var start := partner.global_position
		_refill()
		nen.hatsu_press()
		await t.wait(0.45)
		Input.action_press("move_right")
		await t.wait(1.0)
		_status("puppet steering partner")
		_log_compel(partner)
		await _frozen_shot("p04_puppet_partner", face + deg_to_rad(80), -10.0, 4.0)
		await _frozen_shot("p05_puppet_partner_hands", face + deg_to_rad(160), -6.0, 2.2)
		await t.wait(0.8)
		Input.action_release("move_right")
		t.log_line("partner moved %.2f m while possessed (resist %.2f vs will %.2f, strain %.2f)" % [
			start.distance_to(partner.global_position), float(c.get("_resist")), float(c.get("_will")), float(c.get("_strain"))])
		nen.hatsu_release()
		await t.wait(0.6)
	else:
		t.log_line("puppet: no sparring partner in the scene")

	# A crate, touched (as by a blow) and carried.
	var crate := _crate_near(_dummies()[0].global_position)
	if crate:
		var to := crate.global_position - _dummies()[0].global_position
		to.y = 0.0
		var spot := crate.global_position - to.normalized() * 3.0
		spot.y = 0.0
		var face := atan2(to.x, to.z)
		player.teleport(spot, face)
		_aim_behind(face, -8.0)
		await t.wait(0.4)
		BtTouchLog.of(player).note(crate)
		var start := crate.global_position
		nen.hatsu_press()
		await t.wait(0.4)
		Input.action_press("move_right")
		await t.wait(1.0)
		_status("puppet crate")
		await _frozen_shot("p06_puppet_crate", face + PI + deg_to_rad(40), -14.0, 5.0)
		Input.action_release("move_right")
		t.log_line("crate carried %.2f m, now %.2f m up" % [start.distance_to(crate.global_position), crate.global_position.y - start.y])
		nen.hatsu_release()
		await t.wait(0.6)

	# Nothing of yours in reach: the threads lash out and fall slack.
	player.teleport(Vector3(-8, 0, -6), PI)
	_aim_behind(PI, -6.0)
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.2)
	_status("puppet nothing")
	await _frozen_shot("p07_puppet_fizzle", PI + PI + deg_to_rad(40), -6.0, 3.0)
	nen.hatsu_release()
	await t.wait(0.6)


# --- Specialization ----------------------------------------------------------------------

func _foresight() -> void:
	await _use(&"foresight", &"plain", {}, [{"id": &"shield", "level": 1}])
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 2.5)
	await t.wait(0.5)
	var before := int(_counts.get(&"foresight", 0))
	nen.hatsu_press()
	await t.wait(0.5)
	_status("foresight")
	await t.shot("f01_foresight")
	await t.wait(0.6)
	nen.hatsu_release()
	await t.wait(0.6)
	t.log_line("foresight: %d contacts on the user, shield %.2f" % [int(_counts.get(&"foresight", 0)) - before,
		NenEffects.find(player).strength_of(&"shield") if NenEffects.find(player) else 0.0])
	await t.wait(1.0)


func _rewind() -> void:
	await _use(&"rewind", &"plain", {&"span": 0.6}, [{"id": &"heal", "level": 0}])
	player.teleport(Vector3(-10, 0, 14), PI / 2.0)
	rig.set_view(deg_to_rad(-20), deg_to_rad(-22))
	rig.distance = 6.5
	await t.wait(0.4)
	player.combat.health = 100.0
	Input.action_press("move_right")
	await t.wait(2.0)
	Input.action_release("move_right")
	player.combat.health = 60.0
	await t.wait(0.2)
	nen.hatsu_press()
	await t.wait(0.5)
	await t.shot("r01_rewind_trace")
	nen.hatsu_release()
	await t.wait(0.2)
	await t.shot("r02_rewinding")
	await t.wait(0.6)
	_status("rewound")
	await t.shot("r03_rewound")


# --- In and faint properties ---------------------------------------------------------------

func _concealed() -> void:
	var c := await _use(&"strike", &"plain", {&"linger": 1.0})
	var dummy := _dummies()[1]
	var facing := _stand_before(dummy, 1.6)
	await t.wait(0.4)
	nen.hatsu_press()
	nen.hatsu_release()
	await t.wait(0.7)
	nen.hatsu.concealment = 1.0
	nen.hatsu.on_concealment_changed()
	await t.wait(0.3)
	t.log_line("strike under In: visibility %.2f, in group %s" % [c.call(&"visibility"), c.is_in_group(&"in_hidden")])
	await _frozen_shot("z01_strike_hidden", facing + deg_to_rad(35), -6.0, 2.4)
	t.press_once("gyo")
	await t.wait(0.8)
	t.log_line("through Gyo: visibility %.2f" % c.call(&"visibility"))
	await _frozen_shot("z02_strike_seen_with_gyo", facing + deg_to_rad(35), -6.0, 2.4)
	t.press_once("gyo")
	nen.hatsu.concealment = 0.0
	nen.hatsu.on_concealment_changed()
	await t.wait(0.4)
	# Mist: faint to the naked eye without In.
	c = await _use(&"strike", &"mist")
	await t.wait(0.2)
	nen.hatsu_press()
	nen.hatsu_release()
	await t.wait(0.7)
	t.log_line("mist strike: visibility %.2f" % c.call(&"visibility"))
	await _frozen_shot("z03_strike_mist", facing + deg_to_rad(35), -6.0, 2.4)
	c.cancel()
	await t.wait(0.3)


# --- Helpers ---------------------------------------------------------------------------------

## Applies a one-move design with `carrier` and returns its carrier.
func _use(carrier: StringName, property: StringName = &"plain", params := {}, effects: Array = [{"id": &"impact", "level": 0}],
		trigger: StringName = &"press") -> HatsuCarrier:
	_release_inputs()
	var d := HatsuDesign.new()
	d.ability_name = "Test %s" % String(carrier).capitalize()
	d.category = HatsuParts.CARRIERS[carrier]
	var move := HatsuParts.make_move(String(carrier).capitalize(), carrier, effects, property, trigger,
		{&"carrier": params} if not params.is_empty() else {})
	d.moves = [move]
	d.sealed_at = int(Time.get_unix_time_from_system())
	nen.set_nen_type(d.category)
	nen.apply_design(d)
	_refill()
	await player.get_tree().process_frame
	await player.get_tree().physics_frame
	var c: HatsuCarrier = nen.hatsu.call(&"carrier_of_move", 0) if nen.hatsu.has_method(&"carrier_of_move") else null
	t.log_line("%s (%s): carrier %s, potency %.2f, problems %s" % [carrier, property,
		c.get_script().resource_path.get_file() if c else "MISSING", c.potency if c else 0.0, HatsuParts.move_problems(move)])
	if c and not c.contact.is_connected(_on_contact):
		c.contact.connect(_on_contact.bind(carrier))
	return c


func _on_contact(contact: HatsuContact, carrier: StringName) -> void:
	_counts[carrier] = int(_counts.get(carrier, 0)) + 1
	var n := int(_logged.get(carrier, 0))
	if n >= 4:
		return
	_logged[carrier] = n + 1
	t.log_line("  contact %s -> %s strength %.2f dwell %.2f first %s" % [carrier,
		contact.target.name if is_instance_valid(contact.target) else "?", contact.strength, contact.dwell, contact.first])


func _log_compel(body: Node) -> void:
	var fx := NenEffects.find(body)
	if fx == null:
		t.log_line("  %s: no NenEffects" % body.name)
		return
	t.log_line("  %s: compel %.2f dir %s, effects %s" % [body.name, fx.compel_strength(), fx.compel_direction(), fx.active.keys()])


func _status(label: String) -> void:
	t.log_line("%s: '%s' AP=%.0f hp=%.0f fps=%d" % [label, nen.hatsu.status_text(), nen.aura.reserve,
		player.combat.health, Engine.get_frames_per_second()])


func _dummies() -> Array[TrainingDummy]:
	var list: Array[TrainingDummy] = []
	for node in player.get_tree().get_nodes_in_group("training_dummy"):
		list.append(node as TrainingDummy)
	return list


func _crate_near(point: Vector3) -> RigidBody3D:
	var best: RigidBody3D = null
	for body: RigidBody3D in t.get_tree().current_scene.find_children("*", "RigidBody3D", true, false):
		if body.freeze or body.mass > 40.0:
			continue
		if best == null or body.global_position.distance_to(point) < best.global_position.distance_to(point):
			best = body
	return best


## Sets `body` down `dist` m before `dummy`, at rest.
func _place_before(body: RigidBody3D, dummy: Node3D, dist: float) -> void:
	var front := dummy.global_basis.z
	front.y = 0.0
	front = front.normalized()
	var at := dummy.global_position + front * dist
	at.y = 0.6
	body.global_position = at
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.reset_physics_interpolation()


func _heaviest_crate() -> RigidBody3D:
	var best: RigidBody3D = null
	for body: RigidBody3D in t.get_tree().current_scene.find_children("*", "RigidBody3D", true, false):
		if not body.freeze and (best == null or body.mass > best.mass):
			best = body
	return best


func _stand_before(dummy: TrainingDummy, dist: float) -> float:
	var front := dummy.global_basis.z
	front.y = 0.0
	front = front.normalized()
	var pos := dummy.global_position + front * dist
	pos.y = 0.0
	var facing := atan2(-front.x, -front.z)
	player.teleport(pos, facing)
	_aim_behind(facing, -4.0)
	return facing


func _aim_behind(facing: float, pitch_degrees: float) -> void:
	rig.set_view(facing + PI, deg_to_rad(pitch_degrees))
	rig.distance = 3.4


func _watch(yaw: float, pitch_degrees: float, distance: float) -> void:
	rig.set_view(yaw, deg_to_rad(pitch_degrees))
	rig.distance = distance


## Freezes time, swings the camera to `yaw`, shoots, swings back, resumes.
func _frozen_shot(label: String, yaw: float, pitch_degrees: float, distance := -1.0) -> void:
	var keep_yaw := rig.yaw
	var keep_pitch := rig.pitch
	var keep_distance := rig.distance
	TimeScaleCoordinator.request(&"autotest_freeze", TimeScaleCoordinator.MIN_SCALE)
	rig.set_view(yaw, deg_to_rad(pitch_degrees))
	if distance > 0.0:
		rig.distance = distance
		rig.get_node("Yaw/Pitch/SpringArm3D").spring_length = distance
		rig.set("_arm_length", distance)
	await player.get_tree().process_frame
	await player.get_tree().process_frame
	await t.shot(label)
	rig.set_view(keep_yaw, keep_pitch)
	if distance > 0.0:
		rig.distance = keep_distance
		rig.get_node("Yaw/Pitch/SpringArm3D").spring_length = keep_distance
		rig.set("_arm_length", keep_distance)
	await player.get_tree().process_frame
	TimeScaleCoordinator.release(&"autotest_freeze")


func _refill() -> void:
	nen.aura.reserve = nen.aura.stats.reserve_max
	player.combat.health = player.combat.max_health


func _release_inputs() -> void:
	for action: String in ["move_right", "move_left", "move_forward", "move_back", "sprint", "attack"]:
		Input.action_release(action)
