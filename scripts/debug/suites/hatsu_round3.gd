extends RefCounted
## Playtest of the round-3 composed Hatsu parts and of move mastery: the
## Relay Burst lighting two marks (Lamplighter), the Echo (Second Thunder),
## the Covenant laid and broken (Oathkeeper), Barbed hooks (Hook and Thorn);
## then a move crossing a mastery milestone (toast, banner) and the
## journal's Hatsu spread. Screenshots through each. Run with
##   godot --path . -- --autotest=<dir> --suite=hatsu_round3

var t
var player: Player
var nen: NenController
var rig: CameraRig
var _contacts := 0


func run(t_) -> void:
	t = t_
	player = t.player
	nen = player.nen
	rig = player.camera_rig
	nen.read_input = false
	await _relay()
	await _settle()
	await _echo()
	await _settle()
	await _covenant()
	await _settle()
	await _barbed()
	await _settle()
	await _mastery()
	nen.apply_design(null)
	nen.set_nen_type(NenType.Type.ENHANCER)
	nen.read_input = true
	await t.wait(0.3)
	t.log_line("hatsu_round3 contacts: %d" % _contacts)


func _preset(id: StringName) -> void:
	var entry := HatsuPresets.entry(id)
	nen.set_nen_type(int(entry.type))
	var d := HatsuPresets.design(id)
	d.sealed_at = int(Time.get_unix_time_from_system())
	nen.apply_design(d)
	_refill()
	await t.wait(0.15)
	var h := nen.hatsu
	if h and h.has_signal(&"contact_made") and not h.is_connected(&"contact_made", _on_contact):
		h.connect(&"contact_made", _on_contact)
	t.log_line("applied %s (%s)" % [d.ability_name, h.get_script().resource_path.get_file() if h else "none"])


func _on_contact(contact: HatsuContact, index: int) -> void:
	_contacts += 1
	t.log_line("contact: move %d on %s strength %.2f" % [index + 1, contact.target.name if is_instance_valid(contact.target) else "?",
		contact.strength])


func _use(index: int, hold := 0.08) -> void:
	nen.hatsu.call(&"select_move", index)
	await t.wait(0.05)
	nen.hatsu_press()
	await t.wait(hold)
	nen.hatsu_release()


# --- Relay -------------------------------------------------------------------------

func _relay() -> void:
	t.log_line("--- relay ---")
	await _preset(&"lamplighter")
	var dummies := _dummies()
	var facing := _stand_before(dummies[0], 8.0)
	# Brand two dummies (as the Wick would), then light them both.
	for d in dummies.slice(0, 2):
		NenEffects.of(d).apply(&"mark", 1.0, 60.0, player)
	await t.wait(0.3)
	var relay: HatsuCarrier = nen.hatsu.call(&"carrier_of_move", 1)
	t.log_line("relay status: '%s'" % (relay.status_text() if relay else "none"))
	await _use(1)
	await t.wait(0.12)
	await _frozen_shot("r01_relay_sparks", facing + deg_to_rad(60), -14.0, 6.5)
	await t.wait(0.25)
	await _frozen_shot("r02_relay_burst", facing + deg_to_rad(35), -12.0, 7.5)
	await t.wait(0.6)
	await t.shot("r03_relay_after")


# --- Echo ---------------------------------------------------------------------------

func _echo() -> void:
	t.log_line("--- echo ---")
	await _preset(&"second_thunder")
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 7.0)
	await t.wait(0.3)
	await _use(0)
	await t.wait(0.35)
	await _frozen_shot("r04_echo_first", facing + deg_to_rad(70), -6.0, 4.5)
	await t.wait_until(func() -> bool: return nen.hatsu.get_children().any(func(n: Node) -> bool: return String(n.name).ends_with("_echo")), 3.0)
	await t.wait(0.25)
	await _frozen_shot("r05_echo_second", facing + deg_to_rad(80), -6.0, 4.5)
	await t.wait(0.8)


# --- Covenant -------------------------------------------------------------------------

func _covenant() -> void:
	t.log_line("--- covenant ---")
	await _preset(&"oathkeeper")
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 6.0)
	await t.wait(0.3)
	await _use(0)
	await t.wait_until(func() -> bool: return NenEffects.find(dummy) != null and NenEffects.find(dummy).has(&"pact"), 2.5)
	var fx := NenEffects.find(dummy)
	t.log_line("covenant on dummy: %s" % (fx != null and fx.has(&"pact")))
	if fx == null or not fx.has(&"pact"):
		# The shot missed: lay it directly, as it would have.
		var c := HatsuContact.new()
		c.target = dummy
		c.caster = player
		c.point = NenTarget.center(dummy)
		c.direction = -dummy.global_basis.z
		c.move = HatsuPresets.design(&"oathkeeper").moves[0]
		HatsuEffects.apply(c, {&"pact": 1.0, &"mark": 1.0})
		fx = NenEffects.find(dummy)
	# Step in close so the cord on its chest fills the frame.
	facing = _stand_before(dummy, 2.6)
	await t.wait(0.6)
	await _frozen_shot("r06_covenant_laid", facing + PI + deg_to_rad(18), -9.0, 3.0)
	# The dummy "strikes" the player: the covenant breaks and strikes back.
	var blow := Strike.new()
	blow.attacker = dummy
	blow.base_damage = 4.0
	blow.attacker_density = 1.0
	NenEffects.of(player).notify_struck(blow)
	t.log_line("covenant after the blow: %s, dummy stunned %s" % [fx.has(&"pact"), fx.has(&"stun")])
	await t.wait(0.1)
	await _frozen_shot("r07_covenant_broken", facing + PI + deg_to_rad(18), -9.0, 3.0)
	await t.wait(0.8)


# --- Barbed ------------------------------------------------------------------------------

func _barbed() -> void:
	t.log_line("--- barbed ---")
	await _preset(&"hook_and_thorn")
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 6.0)
	await t.wait(0.3)
	nen.hatsu.call(&"select_move", 0)
	nen.hatsu_press()
	await t.wait(0.5)
	await _frozen_shot("r08_barbed_lash", facing + deg_to_rad(80), -8.0, 4.5)
	nen.hatsu_release()
	await t.wait(0.4)
	var fx := NenEffects.find(dummy)
	if fx == null or not fx.has(&"barb"):
		var c := HatsuContact.new()
		c.target = dummy
		c.caster = player
		c.point = NenTarget.center(dummy)
		c.strength = 1.0
		c.move = HatsuPresets.design(&"hook_and_thorn").moves[0]
		HatsuProperty.apply_contact(c, 1.0)
		fx = NenEffects.find(dummy)
	t.log_line("barbs in the dummy: %s" % fx.has(&"barb"))
	facing = _stand_before(dummy, 2.6)
	await t.wait(0.3)
	await _frozen_shot("r09_barbed_hooks", facing + PI + deg_to_rad(15), -9.0, 3.0)
	await t.wait(0.8)


# --- Mastery --------------------------------------------------------------------------

func _mastery() -> void:
	t.log_line("--- mastery ---")
	await _preset(&"rubber_snare")
	var progress := nen.progress
	var moves := nen.design.moves
	progress.set_move_mastery(moves[0], 0.74)
	progress.set_move_mastery(moves[1], 0.31)
	var milestones := []
	progress.move_milestone.connect(func(k: String, m: int) -> void: milestones.append([k, m]))
	# A hard exchange: the snare crosses "skilled" (toast, banner, refined).
	var steps := 0
	while milestones.is_empty() and steps < 200:
		nen.report_hatsu_move(moves[0], 0.95, 1.2)
		steps += 1
	t.log_line("snare mastery %.2f after %d hard contacts, milestones %s" % [progress.move_mastery(moves[0]), steps, milestones])
	var refined := HatsuParts.refined_move(moves[0], progress.move_mastery(moves[0]))
	t.log_line("reel as written %.2f, refined %.2f" % [HatsuParts.param_value(moves[0], &"carrier", &"reel"),
		HatsuParts.param_value(refined, &"carrier", &"reel")])
	await t.wait(0.25)
	await t.shot("r10_mastery_toast")
	var journal := _journal()
	if journal == null:
		t.log_line("no journal in the scene")
		return
	journal.open()
	journal.show_hatsu(true)
	await t.wait(1.4)
	await t.shot("r11_journal_hatsu")
	journal.close()
	await t.wait(0.3)


func _journal() -> Journal:
	for node in player.get_tree().root.find_children("*", "CanvasLayer", true, false):
		if node is Journal:
			return node as Journal
	return null


# --- Helpers -------------------------------------------------------------------------

func _settle() -> void:
	nen.hatsu_release()
	await t.wait(0.2)
	if nen.hatsu:
		nen.hatsu.cancel()
	for d in _dummies():
		var fx := NenEffects.find(d)
		if fx:
			fx.clear_all()
	await t.wait(0.4)


func _refill() -> void:
	nen.aura.reserve = nen.aura.stats.reserve_max
	player.combat.health = player.combat.max_health


func _dummies() -> Array[TrainingDummy]:
	var list: Array[TrainingDummy] = []
	for node in player.get_tree().get_nodes_in_group("training_dummy"):
		list.append(node as TrainingDummy)
	list.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name) < String(b.name))
	return list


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
