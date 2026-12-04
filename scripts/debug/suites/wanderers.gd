extends RefCounted
## The wandering Nen users (Wanderer, WandererSpawner):
## - arrive: someone walks in from the tree line toward an open spot.
## - meditate / train: a hermit in seiza, a rival shadow-boxing (blows that
##   never land, aura running into each limb).
## - spots: a pilgrim walks to the meditation stone and sits before it (the
##   spot is theirs until they go), a traveller stands at the boulders.
## - greet: interact near them: the dialogue box says who they are; the log
##   remembers them; the prompt turns to "challenge".
## - gyo: Gyo on them: the type, then a hint of a move, in the log.
## - bout: bow in by interact; they use their composed Hatsu (it reaches the
##   player), yield at low health, the post-bout card, the win in the log.
## - watcher: the old woman talks, never bows in.
## - journal: the Encountered page.
## - schedule: the spawner keeps to two at most and sends them away.
## - net: a puppet made from net_list() stands where the host's one is.
## WANDER_ONLY=<parts> (comma list) limits it.

const A := WandererIdentity.Archetype
const LV := OpponentTier.Level

var t
var player: Player
var rig: CameraRig
var spawner: WandererSpawner
var record: WandererLog
var _contacts: Array[String] = []


func run(t_) -> void:
	t = t_
	player = t.player
	rig = player.camera_rig
	spawner = t.get_tree().get_first_node_in_group(&"wanderer_spawner") as WandererSpawner
	if spawner == null:
		push_error("[wanderers] no WandererSpawner in the scene")
		return
	record = WandererLog.shared()
	record.clear()
	spawner.auto = false
	var only := OS.get_environment("WANDER_ONLY").to_lower()
	for part in ["arrive", "meditate", "train", "spots", "greet", "gyo", "bout", "watcher", "journal", "schedule", "net"]:
		if only == "" or part in only:
			t.log_line("--- %s" % part)
			await call("_" + part)
	spawner.clear_all(true)
	await t.wait(0.3)
	t.log_line("fps=%d" % Engine.get_frames_per_second())


func _check(label: String, ok: bool, detail := "") -> void:
	t.log_line("%s %s  %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		push_error("[wanderers] check failed: " + label)


func _interact() -> void:
	var down := InputEventAction.new()
	down.action = &"interact"
	down.pressed = true
	Input.parse_input_event(down)
	await t.get_tree().physics_frame
	await t.get_tree().physics_frame
	var up := InputEventAction.new()
	up.action = &"interact"
	up.pressed = false
	Input.parse_input_event(up)
	await t.get_tree().physics_frame


## The camera looking at `w` from beside the player.
func _frame(w: Node3D, side_deg := 25.0, distance := 4.5, pitch := -8.0) -> void:
	var d := w.global_position - player.global_position
	rig.set_view(atan2(-d.x, -d.z) + deg_to_rad(side_deg), deg_to_rad(pitch))
	rig.distance = distance


## The player `gap` m in front of `w`, facing it.
func _face(w: Node3D, gap: float) -> void:
	var toward := Vector3(sin(w.get(&"facing")), 0, cos(w.get(&"facing")))
	var spot := w.global_position + toward * gap
	player.teleport(spot, atan2(-toward.x, -toward.z))


## A seed whose wanderer has a Hatsu whose first move is `carrier`, at `level`+.
## A seed whose wanderer has a Hatsu whose first move is `carrier`, at `level`+
## (each archetype from its own run of seeds, so they are different people).
func _seed_with(archetype: int, carrier: StringName, min_level := LV.STEADY) -> int:
	for s in 3000:
		var seed_ := 1000 * (archetype + 1) + s * 7 + 11
		var id := WandererIdentity.generate(seed_, archetype)
		if id.level >= min_level and id.design and HatsuParts.carrier_of(id.design.moves[0]) == carrier \
				and id.roles[0] == OpponentHatsu.LINE and (min_level < LV.ADEPT or id.design.moves.size() >= 2):
			return seed_
	return 1


## Open floor near `near` with nothing standing there and room to stand back.
func _open_spot(near: Vector3) -> Vector3:
	var world := player.get_world_3d()
	for ring in range(0, 10):
		for k in 12:
			var a := TAU * k / 12.0
			var p := near + Vector3(cos(a), 0, sin(a)) * ring * 1.5
			if WandererGround.open(p.x, p.z, 3.5) and WandererGround.standing_clear(world, p, [player.get_rid()]) \
					and WandererGround.standing_clear(world, p + Vector3(0, 0, 4), [player.get_rid()]):
				return p
	return near


# --- Arrive ------------------------------------------------------------------

func _arrive() -> void:
	var w := spawner.spawn(_seed_with(A.TRAVELLER, &"field", LV.NOVICE), A.TRAVELLER)
	var start := w.global_position
	_check("they arrive at the tree line", start.length() > 30.0, "%.1f m out" % start.length())
	_check("walking in", w.life == Wanderer.Life.ARRIVE and w.phase == SparringPartner.Phase.WALKING)
	var target: Vector3 = w._walk_path.back()
	player.teleport(start.lerp(target, 0.55) + Vector3(2.5, 0, 0), 0.0)
	await t.wait(3.0)
	_frame(w, 30.0, 5.5, -6.0)
	await t.wait(0.4)
	await t.shot("w01_arriving")
	var moved := Vector2(w.global_position.x - start.x, w.global_position.z - start.z).length()
	_check("they walk in", moved > 2.5, "%.1f m" % moved)
	await t.wait_until(func() -> bool: return w.life != Wanderer.Life.ARRIVE, 60.0)
	_check("and arrive at an open spot", w.life != Wanderer.Life.ARRIVE and not WorldLayout.blocked(w.global_position.x, w.global_position.z, 1.0),
		"%s at %s, from %s to %s, path %s" % [Wanderer.LIFE_NAMES[w.life], w.global_position, start, target, w._walk_path])
	w.queue_free()
	await t.wait(0.2)


# --- Meditate, train --------------------------------------------------------------

func _meditate() -> void:
	var spot := _open_spot(Vector3(0, 0, 14))
	var w := spawner.spawn(_seed_with(A.HERMIT, &"tether"), A.HERMIT, spot, false)
	w.begin_life(Wanderer.Life.MEDITATE, 60.0)
	_face(w, 3.0)
	_frame(w, 55.0, 3.2, -10.0)
	await t.wait(2.6)
	await t.shot("w02_meditating")
	_check("a hermit sits in seiza", float(w._w.seiza) > 0.8, "seiza %.2f" % float(w._w.seiza))
	_check("in Ten", w.aura.mode == AuraState.Mode.TEN)
	w.queue_free()
	await t.wait(0.2)


func _train() -> void:
	var spot := _open_spot(Vector3(-10, 0, 16))
	var w := spawner.spawn(_seed_with(A.RIVAL, &"tether"), A.RIVAL, spot, false)
	var thrown := [0]
	var landed := [0]
	w.strike_resolved.connect(func(result: DamageModel.Result, _t: int, _m: int) -> void:
		thrown[0] += 1
		if result != null:
			landed[0] += 1)
	w.begin_life(Wanderer.Life.TRAIN, 60.0)
	player.teleport(w.global_position + Vector3(3.5, 0, 1.5), 0.0)
	await t.wait(2.2)
	_frame(w, 60.0, 4.6, -8.0)
	await t.wait_until(func() -> bool: return w.act == SparringPartner.Act.TELL or w.act == SparringPartner.Act.STRIKE, 4.0)
	await t.wait(0.12)
	await t.shot("w03_training")
	await t.wait(4.0)
	_check("a rival shadow-boxes", thrown[0] >= 2 and w.phase == SparringPartner.Phase.DRILL, "%d blows" % thrown[0])
	_check("at nobody", landed[0] == 0)
	w.queue_free()
	await t.wait(0.2)


func _spots() -> void:
	if TrainingSpots.all().is_empty():
		t.log_line("no TrainingSpots in this world: skipped")
		return
	var stone := TrainingSpots.get_spot(&"meditation")
	var start := _open_spot(WorldSites.MEDITATION + Vector3(7.0, 0, -5.0))
	var w := spawner.spawn(_seed_with(A.PILGRIM, &"tether", LV.NOVICE), A.PILGRIM, start, false)
	_check("a pilgrim heads for the stone", w._try_spot("meditate", &"meditation") and w.training_spot() == stone)
	_check("the stone is taken", not stone.is_free() and stone.occupant == w)
	player.teleport(WorldSites.MEDITATION + Vector3(4.5, 0, 6.0), 0.0)
	await t.wait_until(func() -> bool: return w.life == Wanderer.Life.MEDITATE, 30.0)
	await t.wait(2.6)
	_face(w, 3.4)
	_frame(w, 35.0, 3.6, -10.0)
	await t.wait(0.4)
	await t.shot("w02b_at_the_stone")
	_check("sits by the stone in seiza", w.life == Wanderer.Life.MEDITATE and float(w._w.seiza) > 0.8
		and w.global_position.distance_to(WorldSites.MEDITATION) < 4.0, "%s, %.1f m" % [Wanderer.LIFE_NAMES[w.life],
		w.global_position.distance_to(WorldSites.MEDITATION)])
	w.queue_free()
	await t.wait(0.2)
	_check("free again when they go", stone.is_free())
	var yard := TrainingSpots.get_spot(&"boulders")
	var w2 := spawner.spawn(_seed_with(A.TRAVELLER, &"tether", LV.NOVICE) + 14, A.TRAVELLER,
		_open_spot(WorldSites.BOULDERS + Vector3(-8.0, 0, 4.0)), false)
	_check("a traveller heads for the boulders", w2._try_spot("train", &"boulders") and w2.training_spot() == yard)
	player.teleport(WorldSites.BOULDERS + Vector3(-6.0, 0, 5.0), 0.0)
	await t.wait_until(func() -> bool: return w2.life == Wanderer.Life.MEDITATE, 30.0)
	await t.wait(2.0)
	_frame(w2, 30.0, 5.0, -8.0)
	await t.wait(0.3)
	await t.shot("w02c_at_the_boulders")
	_check("stands at the boulders", w2.life == Wanderer.Life.MEDITATE and float(w2._w.seiza) < 0.2, Wanderer.LIFE_NAMES[w2.life])
	w2.queue_free()
	await t.wait(0.2)


# --- Greet, Gyo ---------------------------------------------------------------------

var _greeter: Wanderer

func _greet() -> void:
	var spot := _open_spot(Vector3(-6, 0, 18))
	var w := spawner.spawn(_seed_with(A.PILGRIM, &"tether", LV.NOVICE), A.PILGRIM, spot, false)
	_greeter = w
	w.begin_life(Wanderer.Life.PAUSE, 1e9)
	_face(w, 1.8)
	await t.wait(0.6)
	_check("the prompt offers a greeting", w._prompt and w._prompt.visible and w._prompt.text.contains("greet"),
		w._prompt.text if w._prompt else "none")
	var box := w._dialogue_box()
	box.auto_advance = 0.9
	box.type_speed = 3.0
	await _interact()
	await t.wait(0.5)
	_frame(w, 20.0, 3.2, -6.0)
	await t.wait(0.4)
	await t.shot("w04_greeting")
	_check("they say who they are", box.showing and w.talking)
	await t.wait_until(func() -> bool: return not w.talking, 12.0)
	box.auto_advance = -1.0
	_check("greeted, and remembered", w.greeted and record.knows(w.identity.seed))
	await t.wait(0.3)
	_check("now the prompt offers a bout", w._prompt.visible and w._prompt.text.contains("challenge"), w._prompt.text)


func _gyo() -> void:
	var w := _greeter
	if w == null:
		return
	_face(w, 4.0)
	_frame(w, 30.0, 2.8, -4.0)
	player.nen.flow.gyo = true
	await t.wait(1.0)
	await t.shot("w05a_gyo_reading")
	await t.wait_until(func() -> bool: return w.hints_read >= 1, 10.0)
	await t.wait(0.5)
	await t.shot("w05b_gyo_read")
	var e := record.entry(w.identity.seed)
	_check("Gyo reads their type", w.type_read and int(e.get("type", -1)) == w.identity.nen_type, w.identity.type_name)
	_check("and a hint of a move", (e.get("hints", []) as Array).size() >= 1, str(e.get("hints", [])))
	player.nen.flow.gyo = false
	await t.wait(0.3)
	w.queue_free()
	_greeter = null
	await t.wait(0.2)


# --- A bout ---------------------------------------------------------------------------

func _bout() -> void:
	var spot := _open_spot(Vector3(-14, 0, -27))
	var w := spawner.spawn(_seed_with(A.BOUNTY, &"field", LV.ADEPT), A.BOUNTY, spot, false)
	w.greeted = true
	w.begin_life(Wanderer.Life.PAUSE, 1e9)
	player.combat.health = player.combat.max_health
	player.nen.aura.reserve = player.nen.aura.stats.reserve_max
	t.log_line("bout with %s: %s %s, Hatsu %s %s roles %s" % [w.identity.full_name, OpponentTier.NAMES[w.level],
		w.identity.type_name, w.identity.design.ability_name, w.identity.move_names(), w.identity.roles])
	_contacts.clear()
	w.hatsu.contact_made.connect(func(c: HatsuContact, i: int) -> void:
		_contacts.append("%s->%s" % [w.hatsu.id_at(i), c.target.name]))
	_face(w, 1.8)
	await t.wait(0.4)
	await _interact()
	await t.wait_until(func() -> bool: return w.phase == SparringPartner.Phase.BOWING_IN, 1.0)
	_check("interact bows in", w.in_bout and w.opponent == player)
	await t.wait_until(func() -> bool: return w.phase == SparringPartner.Phase.FIGHTING, 6.0)
	w.autonomous = false
	await t.wait(0.4)
	_face(w, 6.0)
	await t.wait(0.3)
	_frame(w, 70.0, 6.0, -8.0)
	var line := OpponentHatsu.LINE
	_check("they can use their Hatsu", w.use_hatsu(line), w.hatsu.move_name(line))
	await t.wait(w.hatsu.chant_time() * 0.6)
	await t.shot("w06_bout_hatsu_tell")
	await t.wait_until(func() -> bool: return w.act != SparringPartner.Act.HATSU_TELL, 3.0)
	await t.wait(0.18)
	await t.shot("w07_bout_hatsu_out")
	await t.wait_until(func() -> bool: return not _contacts.is_empty(), 3.0)
	_check("their Hatsu reaches the player", _contacts.size() > 0, str(_contacts))
	_check("the log knows the ability now", String(record.entry(w.identity.seed).get("ability", "")) == w.identity.design.ability_name)
	await t.wait(1.0)
	var fx := NenEffects.find(player)
	if fx:
		fx.clear_all()
	w.autonomous = true
	await t.wait(3.0)
	await t.shot("w08_bout_free")
	# Down to the yield point, then one more blow.
	_face(w, 1.2)
	w.health = w.profile.max_health * w.profile.yield_at + 0.5
	var strike := Strike.new()
	strike.attacker = player
	strike.base_damage = 8.0
	strike.attacker_density = 1.0
	strike.strength = 1.0
	strike.direction = (w.global_position - player.global_position).normalized()
	strike.point = w.global_position + Vector3.UP * 1.2
	strike.impulse = 10.0
	w.take_strike(strike)
	_check("they yield at low health", w.phase == SparringPartner.Phase.YIELDING)
	await t.wait_until(func() -> bool: return w.hud.card_showing, 8.0)
	await t.wait(1.2)
	_frame(w, 30.0, 4.0, -6.0)
	await t.shot("w09_post_bout_card")
	var card := w.last_card
	_check("the card names them", String(card.get("title", "")).contains(w.identity.given) and card.get("tier", [1]).is_empty(),
		str(card.get("title")))
	_check("the card speaks in their voice", (card.get("notes", []) as Array).size() >= 1, str(card.get("notes")))
	_check("the win is in the log", int(record.entry(w.identity.seed).get("wins", 0)) == 1)
	await t.wait(1.5)
	_check("after the bout they go on with their visit", not w.in_bout and w.phase == SparringPartner.Phase.WAITING)
	w.queue_free()
	await t.wait(0.3)


func _watcher() -> void:
	var spot := _open_spot(Vector3(-16, 0, 20))
	var w := spawner.spawn(77, A.WATCHER, spot, false)
	w.begin_life(Wanderer.Life.WATCH, 1e9)
	_face(w, 1.8)
	await t.wait(0.5)
	var box := w._dialogue_box()
	box.auto_advance = 0.6
	box.type_speed = 3.0
	await _interact()
	await t.wait(0.4)
	_frame(w, 35.0, 3.4, -6.0)
	await t.wait(0.3)
	await t.shot("w10_watcher")
	await t.wait_until(func() -> bool: return not w.talking, 12.0)
	await t.wait(0.3)
	_check("the watcher offers talk, not a bout", w._prompt.visible and w._prompt.text.contains("talk"), w._prompt.text)
	await _interact()
	await t.wait(0.5)
	_check("and never bows in", not w.in_bout and w.talking)
	await t.wait_until(func() -> bool: return not w.talking, 8.0)
	box.auto_advance = -1.0
	w.queue_free()
	await t.wait(0.2)


func _journal() -> void:
	var journal := t.get_tree().root.get_node_or_null(^"NenJournal") as Journal
	if journal == null:
		t.log_line("no journal")
		return
	journal.open()
	journal.show_encounters(true)
	await t.wait(1.6)
	await t.shot("w11_journal_encountered")
	_check("the Encountered page lists who was met", record.list().size() >= 3, str(record.list().size()))
	journal.show_encounters(false)
	journal.close()
	await t.wait(0.4)


func _schedule() -> void:
	spawner.auto = true
	spawner.target = 2
	for i in 3:
		spawner._next = 0.0
		await t.wait(0.3)
	_check("never more than two", spawner.present() <= 2 and spawner.present() >= 1, str(spawner.present()))
	spawner.auto = false
	var w := spawner.wanderers[0]
	w.depart()
	_check("sent away, they walk out", w.life == Wanderer.Life.LEAVE)
	spawner.clear_all(true)
	await t.wait(0.3)
	_check("gone", spawner.present() == 0)


func _net() -> void:
	var spot := _open_spot(Vector3(4, 0, -28))
	var w := spawner.spawn(_seed_with(A.TRAVELLER, &"tether", LV.NOVICE), -1, spot, false)
	w.begin_life(Wanderer.Life.MEDITATE, 1e9)
	await t.wait(1.0)
	var list := spawner.net_list()
	var bytes := var_to_bytes(list)
	spawner.net_apply(bytes_to_var(bytes))
	await t.wait(0.6)
	spawner.net_apply(spawner.net_list().filter(func(e: Array) -> bool: return e[0] == w.net_id))
	await t.wait(0.4)
	var puppet: Wanderer = spawner._puppets.get(w.net_id)
	_check("a client puppet from the same seed", puppet != null and puppet.identity.full_name == w.identity.full_name)
	if puppet:
		_check("where the host's is, sitting too", puppet.global_position.distance_to(w.global_position) < 1.0 and float(puppet._w.seiza) > 0.5,
			"%.2f m seiza %.2f" % [puppet.global_position.distance_to(w.global_position), float(puppet._w.seiza)])
		_check("a puppet takes no blows", not puppet.is_in_group(&"strike_target"))
	spawner.net_clear()
	w.queue_free()
	await t.wait(0.3)
	_check("puppets cleared", spawner._puppets.is_empty())
