extends RefCounted
## Playtest for Hatsu composed from parts (HatsuParts / HatsuPresets): presets
## applied through NenController.apply_design(), moves switched (select_move,
## the guard + hatsu gesture), each trigger used (press, charge, after_strike,
## on_hit, proximity, delay) against the training dummies, contacts and the
## lasting effects they left logged, a vow kept through a chant, In over a
## composed design. Carriers and effects that aren't built yet are logged as
## such, never fatal.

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
	for dummy: TrainingDummy in _dummies():
		dummy.hit_taken.connect(func(r: DamageModel.Result) -> void:
			t.log_line("dummy %s hit: %.1f dmg" % [dummy.name, r.damage]))
	await _grey_tide()
	await _rubber_snare()
	await _mending_knuckle()
	await _tally_blade()
	await _hollow_crown()
	await _changeling_step()
	await _lantern_volley()
	await _stone_bell_and_fuse()
	await _chanted()
	await _concealed()
	nen.apply_design(null)
	nen.set_nen_type(T.ENHANCER)
	_release_inputs()
	await t.wait(0.4)
	t.log_line("compose: %d contacts in all" % _contacts.size())


# --- Presets ------------------------------------------------------------------------

func _apply(id: StringName, conditions := []) -> bool:
	var entry := HatsuPresets.entry(id)
	var d := HatsuPresets.design(id)
	for c: Dictionary in conditions:
		d.conditions.append(c)
	d.sealed_at = int(Time.get_unix_time_from_system())
	nen.set_nen_type(entry.type)
	t.log_line("design '%s' (%s): capacity %.0f/%d, x%.2f, problems %s" % [d.ability_name, NenType.USER_NAMES[entry.type],
		d.capacity_used(entry.type), int(HatsuDesign.CAPACITY), d.condition_multiplier(), d.validate(entry.type)])
	nen.apply_design(d)
	_refill()
	await t.wait(0.25)
	var h = _hatsu()
	if h == null:
		t.log_line("  NO COMPOSED TECHNIQUE for '%s' (hatsu %s)" % [d.ability_name, nen.hatsu])
		return false
	if not h.contact_made.is_connected(_on_contact):
		h.contact_made.connect(_on_contact)
		h.move_fired.connect(func(i: int) -> void:
			t.log_line("fired: move %d '%s'" % [i + 1, HatsuParts.move_name(_hatsu().moves()[i]) if _hatsu() else "?"]))
	for i in h.move_count():
		var c: HatsuCarrier = h.carrier_of_move(i)
		t.log_line("  move %d '%s': carrier %s%s" % [i + 1, HatsuParts.move_name(h.moves()[i]),
			c.get_script().resource_path.get_file() if c else "-",
			"" if h.missing_reason(i).is_empty() else " (" + h.missing_reason(i) + ")"])
	return true


func _on_contact(contact: HatsuContact, index: int) -> void:
	var what: String = String(contact.target.name) if contact.target and is_instance_valid(contact.target) else "nothing"
	var line := "contact: move %d '%s' reached %s (strength %.2f, dwell %.1f)" % [index + 1,
		HatsuParts.move_name(contact.move), what, contact.strength, contact.dwell]
	_contacts.append(line)
	# Lasting carriers pulse: log the first touch of each only.
	if contact.first:
		t.log_line(line)


## The composed technique in use (null if the selected one isn't).
func _hatsu():
	var h = nen.hatsu
	if h == null or not is_instance_valid(h) or not h.has_method(&"select_move"):
		return null
	return h


func _effects_on(node: Node, label: String) -> void:
	if node == null or not is_instance_valid(node):
		return
	var effects := NenEffects.find(node)
	var listed := []
	if effects:
		for id: StringName in effects.active:
			listed.append("%s %.2f/%.1fs" % [id, float(effects.active[id].strength), float(effects.active[id].left)])
	t.log_line("%s: effects on %s %s" % [label, node.name, listed])


func _status(label: String) -> void:
	var h := nen.hatsu
	t.log_line("%s: '%s' AP=%.0f hp=%.0f" % [label, h.status_text() if h and is_instance_valid(h) else "-",
		nen.aura.reserve, player.combat.health])


## Press, hold `seconds`, release.
func _use(seconds := 0.15) -> void:
	nen.hatsu_press()
	await t.wait(seconds)
	nen.hatsu_release()


## Holds until the charge is full (or `timeout`), then lets go.
func _charge_and_release(timeout := 3.0) -> void:
	nen.hatsu_press()
	await t.wait_until(func() -> bool: return _hatsu() == null or _hatsu().charge >= 1.0, timeout)
	if _hatsu():
		t.log_line("charged to %.2f" % _hatsu().charge)
	nen.hatsu_release()


func _select(index: int) -> void:
	var h = _hatsu()
	if h:
		h.select_move(index)
		t.log_line("selected move %d: '%s'" % [h.move_index + 1, HatsuParts.move_name(h.current_move())])


## A blow taken (for Riposte triggers): the hurt signal as combat sends it.
func _take_blow(damage := 6.0) -> void:
	var r := DamageModel.resolve(damage, 1.0, nen.density(AuraFlow.Region.TORSO) if nen else 1.0)
	player.combat.health = maxf(1.0, player.combat.health - r.damage)
	player.combat.hurt.emit(r)


# --- Emission: Grey Tide (mist field, then a seeker) ------------------------------------

func _grey_tide() -> void:
	if not await _apply(&"grey_tide"):
		return
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 2.6)
	await t.wait(0.4)
	await _use(0.9)
	await t.wait(0.5)
	_status("fog bank")
	_watch(facing + PI + deg_to_rad(40), -18.0, 6.0)
	await t.wait(0.3)
	await t.shot("c01_fog_bank")
	await t.wait(1.2)
	_effects_on(dummy, "fog bank")
	_select(1)
	await t.wait(0.12)
	await t.shot("c02_move_banner")
	_stand_before(dummy, 7.0)
	rig.set_view(facing + PI + deg_to_rad(25), deg_to_rad(-3))
	await t.wait(0.3)
	nen.hatsu_press()
	await t.wait(0.5)
	await t.shot("c03_charging_hands")
	await t.wait_until(func() -> bool: return _hatsu() == null or _hatsu().charge >= 1.0, 3.0)
	await t.shot("c04_charged")
	nen.hatsu_release()
	await t.wait(0.4)
	_watch(facing + PI - deg_to_rad(40), -14.0, 6.5)
	await t.shot("c05_seeker_out")
	await t.wait(2.0)
	_status("lamplighter")
	_effects_on(dummy, "after the seeker")


# --- Transmutation: Rubber Snare (elastic tether, riposte current) ------------------------

func _rubber_snare() -> void:
	if not await _apply(&"rubber_snare"):
		return
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 5.0)
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(0.35)
	await t.shot("c06_tether_thrown")
	await t.wait(0.4)
	nen.hatsu_release()
	await t.wait(0.3)
	_watch(facing + PI + deg_to_rad(70), -10.0, 5.5)
	await t.shot("c07_tether_latched")
	await t.wait(1.0)
	_effects_on(dummy, "snap back")
	_status("snap back")
	_select(1)
	# (A teleport cancels what is armed: stand first, then arm.)
	_stand_before(dummy, 1.2)
	await t.wait(0.3)
	await _use()
	await t.wait(0.3)
	_status("live wire armed")
	await t.shot("c08_armed_hands")
	_take_blow()
	await t.wait(0.4)
	_status("live wire after a blow")
	_effects_on(dummy, "live wire")


# --- Enhancement: Mending Knuckle (healing blows, plate on a blow) -------------------------

func _mending_knuckle() -> void:
	if not await _apply(&"mending_knuckle"):
		return
	var dummy := _dummies()[1] if _dummies().size() > 1 else _dummies()[0]
	var facing := _stand_before(dummy, 1.15)
	player.combat.health = player.combat.max_health * 0.5
	await t.wait(0.4)
	await _use()
	await t.wait(0.2)
	_status("knit")
	var before := player.combat.health
	t.press_once("attack")
	await t.wait(0.32)
	t.press_once("attack")
	await t.wait(0.15)
	await _frozen_shot("c09_knit_blow", facing + deg_to_rad(60), -6.0, 3.0)
	await t.wait(0.6)
	t.log_line("knit: health %.1f -> %.1f" % [before, player.combat.health])
	_status("after the blows")
	_select(1)
	await _use()
	await t.wait(0.2)
	_status("plate armed")
	_take_blow(8.0)
	await t.wait(1.4)
	_status("plate after a blow")
	_effects_on(player, "plate")
	await t.shot("c10_plate")


# --- Conjuration: Tally Blade (edged weapon that marks, seeker that collects) ---------------

func _tally_blade() -> void:
	if not await _apply(&"tally_blade"):
		return
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 1.3)
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(0.6)
	await _frozen_shot("c11_weapon_made", facing + deg_to_rad(50), -6.0, 3.0)
	t.press_once("attack")
	await t.wait(0.45)
	t.press_once("attack")
	await t.wait(0.5)
	nen.hatsu_release()
	await t.wait(0.3)
	_effects_on(dummy, "notch")
	_status("notch")
	# Guard + hatsu: the gesture that cycles moves on any device.
	Input.action_press("guard")
	await t.wait(0.05)
	var was: int = _hatsu().move_index if _hatsu() else -1
	nen.hatsu_press()
	await t.wait(0.05)
	nen.hatsu_release()
	Input.action_release("guard")
	t.log_line("guard + hatsu: move %d -> %d" % [was + 1, (_hatsu().move_index + 1) if _hatsu() else -1])
	_stand_before(dummy, 8.0)
	rig.set_view(facing + PI - deg_to_rad(35), deg_to_rad(-3))
	await t.wait(0.3)
	await _use(1.0)
	await t.wait(0.5)
	_watch(facing + PI + deg_to_rad(40), -14.0, 7.0)
	await t.shot("c12_collection_homing")
	await t.wait(2.0)
	_status("collection")


# --- Manipulation: Hollow Crown (a branding shot, then possession) --------------------------

func _hollow_crown() -> void:
	if not await _apply(&"hollow_crown"):
		return
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 6.0)
	await t.wait(0.4)
	await _use(1.0)
	await t.wait(1.0)
	_effects_on(dummy, "brand")
	_select(1)
	await _use(0.6)
	await t.wait(0.5)
	_watch(facing + PI + deg_to_rad(45), -12.0, 6.0)
	await t.shot("c13_crown")
	_status("crown")
	await t.wait(1.0)
	_effects_on(dummy, "crown")
	var h = _hatsu()
	if h:
		h.cancel()


# --- Specialization: Changeling Step (mark far off, trade places when struck) --------------

func _changeling_step() -> void:
	if not await _apply(&"changeling_step"):
		return
	var dummies := _dummies()
	var far := dummies[1] if dummies.size() > 1 else dummies[0]
	_stand_before(far, 7.0)
	await t.wait(0.4)
	await _use(1.0)
	await t.wait(1.2)
	_effects_on(far, "pin")
	_select(1)
	var near := dummies[0]
	_stand_before(near, 1.2)
	await t.wait(0.3)
	await _use()
	await t.wait(0.2)
	_status("changeling armed")
	var from := player.global_position
	_take_blow()
	await t.wait(1.4)
	_status("changeling after a blow")
	t.log_line("changeling: moved %.1f m (%s -> %s)" % [from.distance_to(player.global_position), from, player.global_position])
	await t.shot("c14_changeling")


# --- Emission: Lantern Volley (three moves: ray, charged ball, mine) ------------------------

func _lantern_volley() -> void:
	if not await _apply(&"lantern_volley"):
		return
	var dummy := _dummies()[0]
	var facing := _stand_before(dummy, 5.0)
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(0.6)
	await _frozen_shot("c15_ray", facing + deg_to_rad(70), -8.0, 4.5)
	await t.wait(0.6)
	nen.hatsu_release()
	_effects_on(dummy, "ray")
	_select(1)
	await _charge_and_release()
	await t.wait(0.8)
	_select(2)
	_stand_before(dummy, 4.0)
	rig.set_view(facing + PI, deg_to_rad(-25))
	await t.wait(0.3)
	await _use()
	await t.wait(1.2)
	_watch(facing + PI + deg_to_rad(50), -20.0, 6.0)
	await t.shot("c16_mine_waiting")
	_status("mine")
	await t.wait(1.5)
	_status("volley done")


# --- Conjuration: Stone Bell (pillar lying in wait) and Specialization's fuse ------------

func _stone_bell_and_fuse() -> void:
	if await _apply(&"stone_bell"):
		var dummy := _dummies()[0]
		var facing := _stand_before(dummy, 3.5)
		rig.set_view(facing + PI, deg_to_rad(-20))
		await t.wait(0.3)
		await _use()
		await t.wait(1.5)
		_status("bell tower")
		_watch(facing + PI + deg_to_rad(60), -14.0, 6.0)
		await t.shot("c17_bell_tower")
		await t.wait(1.0)
		_effects_on(dummy, "bell tower")
	if await _apply(&"sleepwalker"):
		var dummy := _dummies()[0]
		_stand_before(dummy, 2.5)
		await t.wait(0.3)
		await _use()
		await t.wait(0.4)
		_status("fuse lit")
		var h = _hatsu()
		await t.wait_until(func() -> bool: return _hatsu() == null or _hatsu().fuse_left(0) < 0.0, 6.0)
		await t.wait(0.6)
		_status("fuse burnt")
		await t.shot("c18_night_haze")
		_effects_on(dummy, "night haze")
		if h:
			h.cancel()


# --- A vow over a composed design: the name spoken first -----------------------------------

func _chanted() -> void:
	if not await _apply(&"grey_tide", [{"id": &"chant", "level": 0}, {"id": &"zetsu_after", "level": 0}]):
		return
	var dummy := _dummies()[0]
	_stand_before(dummy, 3.0)
	await t.wait(0.4)
	nen.hatsu_press()
	await t.wait(0.3)
	_status("chanting")
	await t.shot("c19_chant")
	await t.wait_until(func() -> bool: return _hatsu() == null or not _hatsu().vows.is_chanting(), 3.0)
	await t.wait(0.5)
	nen.hatsu_release()
	await t.wait(0.3)
	_status("after the chant")
	t.log_line("forced zetsu: mode %s, %.1f s left" % [AuraState.MODE_NAMES[nen.aura.mode],
		_hatsu().vows.zetsu_left() if _hatsu() else -1.0])
	await t.wait_until(func() -> bool: return _hatsu() == null or _hatsu().vows.zetsu_left() <= 0.0, 6.0)
	await t.wait(0.3)


# --- In over a composed design ------------------------------------------------------------

func _concealed() -> void:
	if not await _apply(&"rubber_snare"):
		return
	var dummy := _dummies()[0]
	_stand_before(dummy, 5.0)
	var h = _hatsu()
	h.concealment = 1.0
	h.on_concealment_changed()
	await t.wait(0.3)
	nen.hatsu_press()
	await t.wait(0.6)
	nen.hatsu_release()
	await t.wait(0.3)
	t.log_line("concealed: visibility %.2f, in group %s" % [h.visibility(), h.is_in_group(&"in_hidden")])
	await t.shot("c20_tether_hidden")
	t.press_once("gyo")
	await t.wait(0.8)
	await t.shot("c21_tether_gyo")
	t.press_once("gyo")
	h.concealment = 0.0
	h.on_concealment_changed()
	h.cancel()
	await t.wait(0.3)


# --- Helpers ----------------------------------------------------------------------------

func _dummies() -> Array[TrainingDummy]:
	var list: Array[TrainingDummy] = []
	for node in player.get_tree().get_nodes_in_group("training_dummy"):
		list.append(node as TrainingDummy)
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


func _watch(yaw: float, pitch_degrees: float, distance: float) -> void:
	rig.set_view(yaw, deg_to_rad(pitch_degrees))
	rig.distance = distance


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
	for action: String in ["guard", "attack", "hatsu", "ren"]:
		Input.action_release(action)
