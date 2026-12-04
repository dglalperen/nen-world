extends RefCounted
## Playtest of the Emission and Conjuration carriers of composed Hatsu: each
## as a one-move design (impact) applied through NenController.apply_design,
## used on the training dummies, screenshotted through wind-up, travel and
## contact; then a few properties. Run with
##   godot --path . -- --autotest=<dir> --suite=carriers_ec
## Optional: --only=shot,beam,... to run a subset (carrier ids, or "props").

const T := NenType.Type

var t
var player: Player
var nen: NenController
var rig: CameraRig
var _contacts: Array[String] = []


func run(t_) -> void:
	t = t_
	player = t.player
	nen = player.nen
	rig = player.camera_rig
	nen.read_input = false
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.get_slice("=", 1)
	var cases := [["shot", _shot], ["seeker", _seeker], ["mine", _mine], ["beam", _beam], ["field", _field],
		["slab", _slab], ["bulwark", _bulwark], ["pillar", _pillar], ["tether", _tether], ["weapon", _weapon],
		["props", _properties]]
	for c: Array in cases:
		if only == "" or (c[0] as String) in only.split(","):
			t.log_line("--- %s ---" % c[0])
			await (c[1] as Callable).call()
			await _settle()
	if only == "" or "fps" in only.split(","):
		await _fps_probe()
	nen.apply_design(null)
	nen.set_nen_type(T.ENHANCER)
	nen.read_input = true
	await t.wait(0.3)
	t.log_line("carriers_ec contacts: %d" % _contacts.size())


# --- Designs -----------------------------------------------------------------------

func _move(carrier: StringName, property := &"plain", params := {}, trigger := &"press") -> Dictionary:
	return {"name": String(carrier).capitalize(), "carrier": carrier, "property": property,
		"effects": [{"id": &"impact", "level": 0}], "trigger": trigger, "params": {&"carrier": params}}


func _apply(carrier: StringName, property := &"plain", params := {}, trigger := &"press") -> HatsuCarrier:
	var category: int = HatsuParts.CARRIERS[carrier]
	nen.set_nen_type(category)
	var d := HatsuDesign.composed("%s %s" % [String(property).capitalize(), String(carrier).capitalize()],
		[_move(carrier, property, params, trigger)])
	d.sealed_at = int(Time.get_unix_time_from_system())
	nen.apply_design(d)
	_refill()
	await t.wait(0.1)
	var h := nen.hatsu
	if h and h.has_signal(&"contact_made") and not h.is_connected(&"contact_made", _on_contact):
		h.connect(&"contact_made", _on_contact)
	var c: HatsuCarrier = h.call(&"carrier_of_move", 0) if h and h.has_method(&"carrier_of_move") else null
	t.log_line("applied %s/%s: technique %s, carrier %s, potency %.2f" % [carrier, property,
		h.get_script().resource_path.get_file() if h else "none", c.name if c else "none", c.potency if c else 0.0])
	return c


func _carrier() -> HatsuCarrier:
	var h := nen.hatsu
	return h.call(&"carrier_of_move", 0) if h and h.has_method(&"carrier_of_move") else null


func _on_contact(contact: HatsuContact, _index: int) -> void:
	var line := "contact: %s strength %.2f dwell %.2f first %s at (%.1f, %.1f, %.1f)" % [
		contact.target.name if is_instance_valid(contact.target) else "?", contact.strength, contact.dwell,
		contact.first, contact.point.x, contact.point.y, contact.point.z]
	_contacts.append(line)
	# Lasting carriers pulse: log the first and then every fifth.
	if contact.first or _contacts.size() % 5 == 0:
		t.log_line(line)


func _status(label: String) -> void:
	var c := _carrier()
	t.log_line("%s: '%s' active=%s AP=%.0f drain=%.1f fps=%d" % [label, nen.hatsu.status_text() if nen.hatsu else "",
		c.is_active() if c else false, nen.aura.reserve, nen.hatsu.drain_per_second() if nen.hatsu else 0.0,
		Engine.get_frames_per_second()])


func _settle() -> void:
	nen.hatsu_release()
	await t.wait(0.2)
	if nen.hatsu:
		nen.hatsu.cancel()
	await t.wait(0.4)


# --- Emission -------------------------------------------------------------------------

func _shot() -> void:
	await _apply(&"shot")
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 7.0)
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.5)
	await _frozen_shot("e01_shot_gather", facing + deg_to_rad(40), -8.0, 2.6)
	await t.wait_until(func() -> bool: return _carrier() == null or _carrier().get(&"charge") >= 1.0, 3.0)
	_status("shot gathered")
	nen.hatsu_release()
	await t.wait(0.12)
	await _frozen_shot("e02_shot_thrust", facing + deg_to_rad(75), -6.0, 3.6)
	await t.wait(0.1)
	await _frozen_shot("e03_shot_flight", facing + PI * 0.5 + 0.3, -8.0, 6.0)
	await t.wait(0.4)
	await t.shot("e04_shot_landed")
	_status("shot after")
	# A tap: the ball falls apart in the palms.
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(0.06)
	nen.hatsu_release()
	await t.wait(0.3)
	_status("shot tapped")


func _seeker() -> void:
	await _apply(&"seeker", &"plain", {&"tracking": 0.8})
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 7.0)
	rig.set_view(facing + PI + deg_to_rad(28), deg_to_rad(-3))
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait_until(func() -> bool: return _carrier() == null or _carrier().get(&"charge") >= 1.0, 3.0)
	nen.hatsu_release()
	await t.wait(0.35)
	_watch(facing + PI - deg_to_rad(40), -16.0, 6.5)
	await t.wait(0.25)
	await t.shot("e05_seeker_turning")
	await t.wait(0.5)
	await t.shot("e06_seeker_closing")
	await t.wait(1.0)
	_status("seeker after")


func _mine() -> void:
	await _apply(&"mine", &"plain", {&"blast": 0.6})
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 4.2)
	rig.set_view(facing + PI, deg_to_rad(-24))
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait_until(func() -> bool: return _carrier() == null or _carrier().get(&"charge") >= 1.0, 3.0)
	nen.hatsu_release()
	await t.wait(0.6)
	_status("mine")
	_watch(facing + PI + deg_to_rad(45), -22.0, 5.5)
	await t.wait(0.1)
	await t.shot("e07_mine_armed")
	if _carrier() and _carrier().is_active():
		nen.hatsu_press()
		nen.hatsu_release()
	await t.wait(0.06)
	await t.shot("e08_mine_blast")
	await t.wait(0.8)
	_status("mine after")


func _beam() -> void:
	await _apply(&"beam", &"plain", {&"width": 0.5})
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 6.0)
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.18)
	await _frozen_shot("e09_beam_windup", facing + deg_to_rad(60), -6.0, 3.0)
	await t.wait(0.4)
	_status("beam firing")
	await _frozen_shot("e10_beam_fire_side", facing + PI * 0.5 + 0.25, -6.0, 5.5)
	await _frozen_shot("e11_beam_fire_front", facing + deg_to_rad(35), -10.0, 3.2)
	# Sweep the ray across to the second dummy.
	var other := _dummies()[1]
	var to := other.global_position - player.global_position
	var yaw_to := atan2(-to.x, -to.z)
	var yaw_from := rig.yaw
	for i in 20:
		rig.set_view(lerp_angle(yaw_from, yaw_to + PI, float(i + 1) / 20.0), deg_to_rad(-4))
		await t.wait(0.04)
	await t.wait(0.3)
	await t.shot("e12_beam_swept")
	_status("beam swept")
	nen.hatsu_release()
	await t.wait(0.12)
	await t.shot("e13_beam_release")
	await t.wait(0.6)
	_status("beam after")


func _field() -> void:
	await _apply(&"field", &"plain", {&"radius": 0.4, &"anchor": 0.1})
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 2.0)
	_watch(facing + deg_to_rad(70), -14.0, 5.5)
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.16)
	await t.shot("e14_field_raise")
	await t.wait(0.12)
	await t.shot("e15_field_slam")
	nen.hatsu_release()
	await t.wait(0.4)
	await t.shot("e16_field_open")
	await t.wait(1.2)
	_watch(facing + deg_to_rad(110), -24.0, 8.0)
	await t.wait(0.1)
	await t.shot("e17_field_held")
	_status("field")
	await t.wait(1.0)
	# Thrown down on the next dummy.
	await _settle()
	await _apply(&"field", &"plain", {&"radius": 0.3, &"anchor": 0.9})
	var far := _dummies()[1]
	facing = _stand_before(far, 6.0)
	rig.set_view(facing + PI, -atan(1.5 / 6.0))
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(0.3)
	await _frozen_shot("e18_field_throw", facing + deg_to_rad(70), -8.0, 3.4)
	nen.hatsu_release()
	await t.wait(0.3)
	_watch(facing + deg_to_rad(140), -20.0, 9.0)
	await t.wait(0.4)
	await t.shot("e19_field_thrown_open")
	await t.wait(1.0)
	_status("field thrown")


# --- Conjuration ------------------------------------------------------------------------

func _slab() -> void:
	await _apply(&"slab")
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 3.0)
	# Aim at the ground just in front of the dummy: a step against it.
	rig.set_view(facing + PI, -atan(1.5 / 2.3))
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.5)
	await t.shot("c01_slab_shaping")
	nen.hatsu_release()
	await t.wait(0.3)
	_watch(facing + deg_to_rad(60), -12.0, 5.0)
	await t.wait(0.7)
	await t.shot("c02_slab_standing")
	_status("slab")
	await t.wait(1.0)


func _bulwark() -> void:
	await _apply(&"bulwark", &"plain", {&"breadth": 0.8})
	player.teleport(Vector3(-6, 0, 10), 0.0)
	rig.set_view(PI, deg_to_rad(-12))
	rig.distance = 3.5
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.5)
	await t.shot("c03_bulwark_shaping")
	nen.hatsu_release()
	await t.wait(0.5)
	_watch(deg_to_rad(200), -28.0, 6.0)
	await t.wait(0.6)
	await t.shot("c04_bulwark_standing")
	_status("bulwark")


func _pillar() -> void:
	await _apply(&"pillar", &"plain", {&"force": 0.8, &"height": 0.7})
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 4.5)
	rig.set_view(facing + PI, -atan(1.5 / 4.5))
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.5)
	await t.shot("c05_pillar_shaping")
	nen.hatsu_release()
	_watch(facing + PI + deg_to_rad(50), -10.0, 6.0)
	await t.wait(0.1)
	await t.shot("c06_pillar_erupting")
	await t.wait(0.3)
	await t.shot("c07_pillar_standing")
	_status("pillar")
	await t.wait(0.5)


func _tether() -> void:
	await _apply(&"tether", &"plain", {&"reel": 0.0})
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 7.0)
	await t.wait(0.5)
	nen.hatsu_press()
	await t.wait(0.1)
	await _frozen_shot("c08_tether_cock", facing + deg_to_rad(60), -6.0, 3.0)
	await t.wait(0.14)
	await _frozen_shot("c09_tether_flight", facing + PI * 0.5 + 0.3, -8.0, 6.5)
	await t.wait(0.4)
	_status("tether latched")
	await _frozen_shot("c10_tether_held_side", facing + PI * 0.5 + 0.35, -8.0, 6.5)
	await _frozen_shot("c11_tether_held_back", facing + PI + 0.35, -10.0, 3.4)
	await t.wait(1.0)
	_status("tether held")
	nen.hatsu_release()
	await t.wait(0.18)
	await t.shot("c12_tether_slack")
	await t.wait(0.6)
	# Reeling a crate in.
	await _settle()
	await _apply(&"tether", &"plain", {&"reel": 0.8})
	var crate := _crate_near(Vector3(-16, 0, -4))
	if crate:
		var from := crate.global_position + Vector3(0, 0, 8.0)
		from.y = 0.0
		player.teleport(from, PI)
		rig.set_view(0.0, -atan((1.5 - crate.global_position.y) / 8.0))
		rig.distance = 3.4
		await t.wait(0.5)
		var start := crate.global_position
		nen.hatsu_press()
		await t.wait(0.6)
		_watch(deg_to_rad(80), -12.0, 7.0)
		await t.wait(0.4)
		var tether = _carrier()
		var held: Node3D = tether.held_target() if tether else null
		var held_from: Vector3 = held.global_position if held else Vector3.ZERO
		await t.shot("c13_tether_reel")
		await t.wait(0.6)
		t.log_line("crate hauled %.2f m; latched on %s, hauled %.2f m" % [start.distance_to(crate.global_position),
			held.name if held else "nothing", held_from.distance_to(held.global_position) if held else 0.0])
		nen.hatsu_release()
		await t.wait(0.5)


func _weapon() -> void:
	for form: float in [0.1, 0.5, 0.9]:
		await _apply(&"weapon", &"plain", {&"form": form})
		var dummy := _dummies()[0]
		var facing := _stand_before(dummy, 1.5)
		await t.wait(0.5)
		nen.hatsu_press()
		nen.hatsu_release()
		await t.wait(0.22)
		var tag := "blade" if form < 0.34 else ("staff" if form < 0.67 else "maul")
		await _frozen_shot("c14_weapon_%s_forming" % tag, facing + deg_to_rad(45), -6.0, 2.4)
		await t.wait(0.5)
		await _frozen_shot("c15_weapon_%s_held" % tag, facing + deg_to_rad(60), -6.0, 2.6)
		_status("weapon %s" % tag)
		t.press_once("attack")
		await t.wait(0.17)
		await _frozen_shot("c16_weapon_%s_swing" % tag, facing + deg_to_rad(70), -6.0, 3.0)
		await t.wait(0.4)
		t.press_once("attack")
		await t.wait(0.6)
		_status("weapon %s after swings" % tag)
		# Dismissed by using the move again.
		nen.hatsu_press()
		nen.hatsu_release()
		await t.wait(0.15)
		await t.shot("c17_weapon_%s_dismissed" % tag)
		await t.wait(0.5)
		await _settle()


# --- Properties -------------------------------------------------------------------------

func _properties() -> void:
	var dummy := _dummies()[0]
	# Electric shot.
	await _apply(&"shot", &"electric")
	var facing := _stand_before(dummy, 6.0)
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(1.0)
	await _frozen_shot("p01_shot_electric_gather", facing + deg_to_rad(40), -8.0, 2.6)
	await t.wait(0.3)
	nen.hatsu_release()
	await t.wait(0.18)
	await _frozen_shot("p02_shot_electric_flight", facing + PI * 0.5 + 0.3, -8.0, 5.5)
	await t.wait(0.6)
	await _settle()
	# Adhesive shot: clings.
	await _apply(&"shot", &"adhesive")
	facing = _stand_before(dummy, 6.0)
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(1.0)
	nen.hatsu_release()
	await t.wait(0.5)
	await _frozen_shot("p03_shot_adhesive_clinging", facing + deg_to_rad(50), -8.0, 4.0)
	await t.wait(0.5)
	await _settle()
	# Edged beam.
	await _apply(&"beam", &"edged")
	facing = _stand_before(dummy, 6.0)
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(0.8)
	await _frozen_shot("p04_beam_edged", facing + PI * 0.5 + 0.25, -6.0, 5.5)
	nen.hatsu_release()
	await t.wait(0.6)
	await _settle()
	# Mist field: hard to see.
	await _apply(&"field", &"mist", {&"anchor": 0.1})
	facing = _stand_before(dummy, 2.0)
	_watch(facing + deg_to_rad(110), -24.0, 8.0)
	await t.wait(0.4)
	nen.hatsu_press()
	nen.hatsu_release()
	await t.wait(1.2)
	await t.shot("p05_field_mist")
	await _settle()
	# Heavy maul.
	await _apply(&"weapon", &"heavy", {&"form": 0.9})
	facing = _stand_before(dummy, 1.5)
	await t.wait(0.4)
	nen.hatsu_press()
	nen.hatsu_release()
	await t.wait(0.8)
	await _frozen_shot("p06_weapon_heavy", facing + deg_to_rad(60), -6.0, 2.6)
	await _settle()
	# Electric tether, and the slab it can make too.
	await _apply(&"tether", &"electric")
	facing = _stand_before(dummy, 6.0)
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(0.6)
	await _frozen_shot("p07_tether_electric", facing + PI * 0.5 + 0.35, -8.0, 6.0)
	nen.hatsu_release()
	await t.wait(0.5)
	await _settle()
	# Concealed with In: a beam hidden, then the naked-eye fade checked.
	await _apply(&"beam")
	facing = _stand_before(dummy, 6.0)
	nen.set_in(true)
	await t.wait(1.2)
	nen.hatsu_press()
	await t.wait(0.8)
	await _frozen_shot("p08_beam_in", facing + PI * 0.5 + 0.25, -6.0, 5.5)
	var hidden = _carrier()
	if hidden:
		t.log_line("beam under In: concealment %.2f visibility %.2f" % [hidden.concealment, hidden.visibility()])
	_status("beam under In")
	nen.hatsu_release()
	nen.set_in(false)
	await t.wait(0.6)


# --- Frame rate --------------------------------------------------------------------------

## Frames per second with each lasting carrier running, measured over a
## second with no screenshots in it.
func _fps_probe() -> void:
	var dummy := _dummies()[0]
	for carrier: StringName in [&"beam", &"field", &"tether", &"weapon"]:
		await _apply(carrier, &"plain", {&"anchor": 0.1} if carrier == &"field" else {})
		_stand_before(dummy, 2.0 if carrier == &"weapon" or carrier == &"field" else 6.0)
		await t.wait(0.4)
		nen.hatsu_press()
		if carrier == &"field" or carrier == &"weapon":
			nen.hatsu_release()
		await t.wait(0.8)
		var frames := Engine.get_frames_drawn()
		var start := Time.get_ticks_usec()
		await t.wait(1.0)
		var seconds := (Time.get_ticks_usec() - start) / 1e6
		t.log_line("fps %s: %.0f" % [carrier, (Engine.get_frames_drawn() - frames) / maxf(seconds, 0.001)])
		nen.hatsu_release()
		await _settle()


# --- Helpers ------------------------------------------------------------------------------

func _refill() -> void:
	nen.aura.reserve = nen.aura.stats.reserve_max
	player.combat.health = player.combat.max_health


func _dummies() -> Array[TrainingDummy]:
	var list: Array[TrainingDummy] = []
	for node in player.get_tree().get_nodes_in_group("training_dummy"):
		list.append(node as TrainingDummy)
	list.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name) < String(b.name))
	return list


func _crate_near(point: Vector3) -> RigidBody3D:
	var best: RigidBody3D = null
	for body: RigidBody3D in t.get_tree().current_scene.find_children("*", "RigidBody3D", true, false):
		if body.freeze or body.mass > 40.0 or body is HeldObject:
			continue
		if best == null or body.global_position.distance_to(point) < best.global_position.distance_to(point):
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
	rig.set_view(facing + PI, deg_to_rad(-4.0))
	rig.distance = 3.4
	return facing


func _watch(yaw: float, pitch_degrees: float, distance: float) -> void:
	rig.set_view(yaw, deg_to_rad(pitch_degrees))
	rig.distance = distance


## Freezes time (never to zero), swings the camera, shoots, swings back.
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
