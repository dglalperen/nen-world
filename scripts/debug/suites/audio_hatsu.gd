extends RefCounted
## Composed Hatsu audio. Master is muted in scripted runs, so this checks what
## *would* be heard: every one-shot goes through NenSfx's history (printed as
## "[nen_audio] ... hatsu/<event> db=.. pitch=.."), loops are logged when they
## start and end ("loop/<id>/on|off") and sampled from the HatsuLoopBank.
##
## 1. Every carrier, used on a training dummy with a few properties: its form
##    / contact / end sounds and its sustained loops (beam, field, tether,
##    weapon, mine, seeker, puppet threads...) are heard, with the property's
##    layer and texture.
## 2. Every effect laid on a body: its onset, its loop while it holds (a mark
##    only under Gyo), its release.
## 3. The charge trigger's gather loop and an armed move's breath.
## 4. A remote player's puppet hums with its own aura in 3D (NenAudio's
##    positional mode), and Tsumugi's aura voice exists on her body.
## 5. A crowded moment (three users' worth of layers at once): the pool and
##    the loop bank stay under budget, the duck engages and lets go, the
##    glue compressors and limiters are in place.
## Ends with "[audio_hatsu] RESULT ..." and a FAIL list. Run with
##   godot --path . -- --autotest=<dir> --suite=audio_hatsu [--only=beam,effects,remote,...]
## 6. Round 3: Relay Burst (send, a spark fizzing to each mark, the burst),
##    the echo trigger's answer, Barbed's layers and stings, a Covenant's
##    cord and its break (the break heard instead of the lapse).
## (--only: carrier ids, "carriers", "effects", "gather", "round3", "remote", "tsumugi", "crowd", "ui").

const CARRIER_CASES := [
	# carrier, property, effects, hold (s), after (s), stand-off (m)
	[&"body", &"heavy", [&"heal"], 0.2, 2.6, 3.0],
	[&"strike", &"edged", [&"impact"], 0.2, 2.0, 1.1],
	[&"one_point", &"plain", [&"impact"], 1.2, 1.6, 1.1],
	[&"cling", &"adhesive", [&"slow"], 0.8, 1.0, 1.2],
	[&"current", &"electric", [&"stun"], 1.0, 1.6, 1.1],
	[&"shot", &"elastic", [&"knockback"], 0.9, 1.6, 6.0],
	[&"seeker", &"mist", [&"mark"], 0.9, 2.4, 7.0],
	[&"mine", &"heavy", [&"impact"], 0.9, 2.2, 4.0],
	[&"beam", &"electric", [&"impact"], 1.8, 1.4, 6.0],
	[&"field", &"adhesive", [&"slow"], 0.2, 3.4, 2.0],
	[&"slab", &"plain", [&"impact"], 0.6, 1.0, 4.0],
	[&"bulwark", &"heavy", [&"shield"], 0.6, 1.2, 4.0],
	[&"pillar", &"edged", [&"impact"], 0.6, 1.4, 4.0],
	[&"tether", &"elastic", [&"pull", &"bind"], 1.8, 1.4, 5.0],
	[&"weapon", &"edged", [&"impact"], 0.2, 2.4, 1.4],
	[&"puppet_line", &"plain", [&"impact"], 1.4, 1.2, 4.0],
	[&"sentinel", &"electric", [&"impact"], 0.6, 2.6, 3.0],
	[&"puppet", &"plain", [&"compel"], 0.4, 3.0, 4.0],
	[&"foresight", &"mist", [&"reveal"], 0.8, 1.6, 3.0],
	[&"rewind", &"plain", [&"heal"], 1.6, 1.6, 3.0],
]
## Carriers with a sustained loop of their own that must be heard.
const LOOPED := {&"beam": &"beam_loop", &"field": &"field_loop", &"tether": &"tether_fly", &"weapon": &"weapon_loop",
	&"mine": &"mine_loop", &"seeker": &"seeker_loop"}
## Carriers whose own form/phase sounds must play at least once.
const VOICED := {&"body": &"body_form", &"strike": &"strike_form", &"one_point": &"one_point_form",
	&"current": &"current_form", &"beam": &"beam_open", &"field": &"field_bloom", &"bulwark": &"bulwark_set",
	&"pillar": &"pillar_erupt", &"tether": &"tether_throw", &"weapon": &"weapon_set", &"sentinel": &"sentinel_form",
	&"rewind": &"rewind_form", &"mine": &"mine_set"}
const LASTING := [&"shield", &"compel", &"mark", &"bind", &"seal", &"slow", &"stun", &"drain"]
const ONE_OFF := [&"heal", &"knockback", &"pull", &"swap", &"reveal"]
const POOL_BUDGET := 56
const LOOP_BUDGET := HatsuLoopBank.MAX_LOOPS

var t
var player: Player
var nen: NenController
var rig: CameraRig
var fails: Array[String] = []
var checks := 0
var _loops_seen := {}


func run(t_) -> void:
	t = t_
	player = t.player
	nen = player.nen
	rig = player.camera_rig
	nen.read_input = false
	_check(HatsuSfx.missing_assets().is_empty(), "every Hatsu sound exists " + str(HatsuSfx.missing_assets()))
	_check(NenBuses.has_limiter() and NenBuses.has_master_limiter(), "limiters on SFX and Master")
	var only: PackedStringArray = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.get_slice("=", 1).split(",")
	for case: Array in CARRIER_CASES:
		if only.is_empty() or "carriers" in only or String(case[0]) in only:
			await _carrier_case(case)
	nen.apply_design(null)
	if only.is_empty() or "effects" in only:
		await _effects()
	if only.is_empty() or "gather" in only:
		await _gather()
	if only.is_empty() or "round3" in only:
		await _round3()
	if only.is_empty() or "remote" in only:
		await _remote_puppet()
	if only.is_empty() or "tsumugi" in only:
		await _tsumugi()
	if only.is_empty() or "crowd" in only:
		await _crowd()
	if only.is_empty() or "ui" in only:
		await _ui_root()
	nen.read_input = true
	_summary()
	# The crowd deliberately stacks voices; let the next suite count its own,
	# after the bank's loops have faded out.
	await t.wait(1.5)
	var audio := player.get_node_or_null(^"NenAudio")
	if audio:
		audio.set(&"max_voices", 0)


# --- Carriers -----------------------------------------------------------------------

func _carrier_case(case: Array) -> void:
	var carrier: StringName = case[0]
	var property: StringName = case[1]
	t.log_line("--- %s / %s ---" % [carrier, property])
	var mark := Time.get_ticks_msec()
	var c := await _use(carrier, property, case[2])
	if c == null:
		_check(false, "%s formed" % carrier)
		return
	var dummy := _dummies()[0]
	_stand_before(dummy, case[5])
	if carrier == &"mine":
		rig.set_view(rig.yaw, deg_to_rad(-26)) # Into the ground before the dummy: it lies there armed.
	await t.wait(0.3)
	nen.hatsu_press()
	var hold: float = case[3]
	var left := hold
	while left > 0.0:
		await t.wait(0.1)
		left -= 0.1
		_sample_loops()
		if carrier in [&"strike", &"one_point", &"current", &"weapon"] and left < hold - 0.15:
			t.press_once("attack")
	nen.hatsu_release()
	var after: float = case[4]
	left = after
	while left > 0.0:
		await t.wait(0.1)
		left -= 0.1
		_sample_loops()
		if carrier in [&"strike", &"weapon", &"current"] and int(left * 10.0) % 5 == 0:
			t.press_once("attack")
		if carrier == &"mine" and left < after * 0.4 and is_instance_valid(c) and c.call(&"_armed_mine") != null:
			nen.hatsu_press()
			nen.hatsu_release()
	var heard := _events_since(mark)
	t.log_line("%s/%s heard: %s" % [carrier, property, heard])
	if VOICED.has(carrier):
		_check(heard.has("hatsu/" + String(VOICED[carrier])), "%s: %s heard" % [carrier, VOICED[carrier]])
	if LOOPED.has(carrier):
		_check(_loops_seen.has(LOOPED[carrier]), "%s: %s hums" % [carrier, LOOPED[carrier]])
	if property != &"plain":
		var layered := false
		for id: String in heard:
			layered = layered or id.begins_with("hatsu/prop_%s" % property)
		_check(layered or carrier in [&"cling", &"foresight", &"puppet_line", &"puppet", &"slab"],
			"%s: the %s layer is heard" % [carrier, property])
	nen.hatsu_release()
	if nen.hatsu:
		nen.hatsu.cancel()
	await t.wait(0.5)
	_loops_seen.clear()


func _sample_loops() -> void:
	var bank := HatsuLoopBank.get_bank()
	if bank == null:
		return
	for id: StringName in bank.levels():
		if float(bank.levels()[id]) > 0.05:
			_loops_seen[id] = true


# --- Effects ---------------------------------------------------------------------------

func _effects() -> void:
	t.log_line("--- effects ---")
	var body: Node3D = player.get_tree().get_first_node_in_group("sparring_partner")
	var target: Node3D = body if body else _dummies()[0]
	player.teleport(target.global_position + Vector3(0, 0, 3.0), 0.0)
	await t.wait(0.3)
	for id: StringName in LASTING:
		var mark := Time.get_ticks_msec()
		_contact(target, id)
		var peak := 0.0
		for i in 12:
			await t.wait(0.1)
			peak = maxf(peak, _effect_gain(id))
		var loop_id: StringName = HatsuSfx.EFFECTS[id].get(&"loop", &"")
		if id == &"mark":
			t.log_line("mark loop without Gyo: %.2f" % peak)
			_check(peak < 0.05, "mark: silent to the naked ear")
			nen.read_input = true
			t.press_once("gyo")
			for i in 15:
				await t.wait(0.1)
				peak = maxf(peak, _effect_gain(id))
			t.press_once("gyo")
			await t.wait(0.2)
			nen.read_input = false
		var fx := NenEffects.find(target)
		if fx and fx.has(id):
			fx.clear(id)
		await t.wait(0.7)
		var heard := _events_since(mark)
		t.log_line("effect %s: heard %s, loop %s peak %.2f" % [id, heard, loop_id, peak])
		var on: StringName = HatsuSfx.EFFECTS[id][&"on"]
		var applies := fx != null and (heard.has("hatsu/" + String(on)))
		_check(applies or not _takes(target, id), "%s: onset heard" % id)
		if loop_id != &"" and _takes(target, id):
			_check(peak > 0.1, "%s: %s holds while it lasts (peak %.2f)" % [id, loop_id, peak])
	for id: StringName in ONE_OFF:
		var mark := Time.get_ticks_msec()
		_contact(target, id)
		await t.wait(0.6)
		var heard := _events_since(mark)
		t.log_line("effect %s: heard %s" % [id, heard])
		_check(heard.has("hatsu/" + String(HatsuSfx.EFFECTS[id][&"on"])), "%s: heard" % id)
		_refill()
	var fx := NenEffects.find(target)
	if fx:
		fx.clear_all()
	await t.wait(0.5)


func _takes(target: Node3D, id: StringName) -> bool:
	if id in [&"seal", &"drain"]:
		return NenTarget.aura_state(target) != null
	if id == &"stun":
		return NenTarget.is_person(target)
	return true


func _contact(target: Node3D, id: StringName) -> void:
	var c := HatsuContact.new()
	c.target = target
	c.caster = player
	c.point = NenTarget.center(target)
	c.normal = (player.global_position - target.global_position).normalized()
	c.direction = -c.normal
	c.strength = 1.0
	c.move = HatsuParts.make_move("Test " + String(id), &"shot", [{"id": id, "level": 1}], &"plain", &"press")
	HatsuEffects.apply(c, {id: 1.0})


func _effect_gain(id: StringName) -> float:
	var bank := HatsuLoopBank.get_bank()
	var loop_id: StringName = HatsuSfx.EFFECTS[id].get(&"loop", &"")
	return float(bank.levels().get(loop_id, 0.0)) if bank and loop_id != &"" else 0.0


# --- Round 3: relay, echo, barbed, covenant ---------------------------------------------

func _round3() -> void:
	t.log_line("--- relay / barbed ---")
	var dummy := _dummies()[0]
	_contact(dummy, &"mark")
	var c := await _use(&"relay", &"barbed", [&"impact"])
	_stand_before(dummy, 8.0)
	await t.wait(0.3)
	var mark := Time.get_ticks_msec()
	nen.hatsu_press()
	nen.hatsu_release()
	for i in 25:
		await t.wait(0.1)
		_sample_loops()
	var heard := _events_since(mark)
	t.log_line("relay/barbed heard: %s" % heard)
	_check(heard.has("hatsu/relay_send"), "relay: the palm sends")
	_check(_loops_seen.has(&"relay_spark"), "relay: the spark fizzes down the thread")
	_check(heard.has("hatsu/relay_burst"), "relay: it bursts at the mark")
	_check(heard.has("hatsu/prop_barbed_form") and heard.has("hatsu/prop_barbed_contact"), "barbed: hooks unfold and catch")
	_check(heard.has("hatsu/barb_sting"), "barbed: the hooks sting on")
	_loops_seen.clear()
	var fx := NenEffects.find(dummy)
	if fx:
		fx.clear_all()

	t.log_line("--- echo ---")
	await _use(&"shot", &"plain", [&"impact"], &"echo")
	_stand_before(dummy, 6.0)
	await t.wait(0.3)
	mark = Time.get_ticks_msec()
	nen.hatsu_press()
	nen.hatsu_release()
	await t.wait(2.6)
	heard = _events_since(mark)
	t.log_line("echo heard: %s" % heard)
	_check(heard.has("hatsu/echo_return"), "echo: the second casting answers")
	var echo_db := 0.0
	for e in NenSfx.history:
		if e.msec >= mark and e.played and String(e.id) == "hatsu/echo_return":
			echo_db = e.db
	_check(echo_db < float(HatsuSfx.EVENTS[&"echo_return"][1]), "echo: fainter than full (%.1f dB)" % echo_db)

	t.log_line("--- covenant ---")
	var partner: Node3D = player.get_tree().get_first_node_in_group("sparring_partner")
	var target: Node3D = partner if partner else dummy
	player.teleport(target.global_position + Vector3(0, 0, 3.0), 0.0)
	await t.wait(0.3)
	mark = Time.get_ticks_msec()
	_contact(target, &"pact")
	var peak := 0.0
	for i in 10:
		await t.wait(0.1)
		peak = maxf(peak, _effect_gain(&"pact"))
	var pact_fx := NenEffects.find(target)
	var sworn := pact_fx != null and pact_fx.has(&"pact")
	if sworn:
		pact_fx.break_pact()
	await t.wait(0.8)
	heard = _events_since(mark)
	t.log_line("covenant heard: %s, cord peak %.2f" % [heard, peak])
	if sworn:
		_check(heard.has("hatsu/pact_on") and peak > 0.1, "covenant: sworn, the cord thrums (%.2f)" % peak)
		_check(heard.has("hatsu/pact_break") and not heard.has("hatsu/pact_off"), "covenant: the break is heard, not a lapse")
	else:
		t.log_line("covenant did not take on %s" % target.name)
	nen.apply_design(null)
	_refill()
	await t.wait(1.0)


# --- Triggers ----------------------------------------------------------------------------

func _gather() -> void:
	t.log_line("--- charge and armed ---")
	await _use(&"shot", &"electric", [&"impact"], &"charge")
	var mark := Time.get_ticks_msec()
	nen.hatsu_press()
	var peak := 0.0
	for i in 22:
		await t.wait(0.1)
		var levels: Dictionary = HatsuLoopBank.get_bank().levels()
		peak = maxf(peak, float(levels.get(&"charge_loop", 0.0)))
	nen.hatsu_release()
	await t.wait(1.0)
	t.log_line("charge: peak %.2f heard %s" % [peak, _events_since(mark)])
	_check(_events_since(mark).has("hatsu/charge_in") and peak > 0.4, "charge: gathers between the hands")
	await _use(&"strike", &"plain", [&"impact"], &"after_strike")
	nen.hatsu_press()
	nen.hatsu_release()
	var armed := 0.0
	for i in 15:
		await t.wait(0.1)
		armed = maxf(armed, float(HatsuLoopBank.get_bank().levels().get(&"armed_loop", 0.0)))
	t.log_line("armed breath peak %.2f" % armed)
	_check(armed > 0.3, "armed: a held breath while it waits")
	if nen.hatsu:
		nen.hatsu.cancel()
	nen.apply_design(null)
	await t.wait(1.6)


# --- Others' aura ------------------------------------------------------------------------

func _remote_puppet() -> void:
	t.log_line("--- remote puppet ---")
	var container := Node3D.new()
	container.name = "AudioAvatars"
	t.get_tree().current_scene.add_child(container)
	var driver := RemotePlayer.spawn(container, 98, "Echo")
	var feed := func() -> void:
		var s := RemotePlayer.capture(player, Engine.get_physics_frames(), Net.clock_ms())
		s.position += Vector3(-2.0, 0, 0)
		driver.push_snapshot(s.encode())
	t.get_tree().physics_frame.connect(feed)
	var audio := driver.player.get_node_or_null(^"NenAudio")
	_check(audio != null and bool(audio.get(&"positional")), "puppet keeps NenAudio, positional")
	await t.wait(1.5)
	nen.read_input = true
	Input.action_press("ren")
	await t.wait(1.6)
	var levels: Dictionary = audio.loop_levels() if audio else {}
	var ten_3d := false
	for child in audio.find_children("*", "AudioStreamPlayer3D", true, false) if audio else []:
		ten_3d = true
	Input.action_release("ren")
	await t.wait(0.2)
	nen.read_input = false
	t.log_line("puppet loops in Ren: %s (3D players %s)" % [levels, ten_3d])
	_check(ten_3d and float(levels.get("ren_low", 0.0)) > 0.1, "puppet: Ren rumbles on its body in 3D")
	_check(NenBuses.foresight_depth() == 0.0, "puppet doesn't touch the buses")
	await t.wait(1.0)
	t.get_tree().physics_frame.disconnect(feed)
	container.queue_free()
	# Let the freed puppet's streams be released by the mixer before anything
	# else (a quit right after a puppet leaves reports its playbacks leaked).
	await t.wait(1.5)


func _tsumugi() -> void:
	var partner: Node3D = player.get_tree().get_first_node_in_group("sparring_partner")
	if partner == null:
		t.log_line("no Tsumugi in this scene")
		return
	await t.wait(0.5)
	var voice := partner.get_node_or_null(^"AuraVoice")
	t.log_line("Tsumugi's aura voice: %s" % (voice.call(&"levels") if voice else "none"))
	_check(voice != null, "Tsumugi's aura hums on her body")


# --- UI sounds outlive no menu ---------------------------------------------------------

func _ui_root() -> void:
	var root := Control.new()
	t.get_tree().root.add_child(root)
	UiSounds.attach(root)
	var early := Button.new()
	root.add_child(early)
	await t.get_tree().process_frame
	_check(early.has_meta(&"ui_sounds"), "ui: a control added later is wired")
	var tree: SceneTree = t.get_tree()
	root.queue_free()
	await tree.process_frame
	# Nodes keep being added after the menu is gone: nothing may call back into it.
	var after := Button.new()
	tree.root.add_child(after)
	await tree.process_frame
	_check(not after.has_meta(&"ui_sounds"), "ui: the watch ends with its menu")
	after.queue_free()


# --- A crowded moment ---------------------------------------------------------------------

func _crowd() -> void:
	t.log_line("--- crowd ---")
	var sfx := player.get_node(^"/root/Sfx")
	var centre := player.global_position
	var mark := Time.get_ticks_msec()
	var peak_busy := 0
	var owners: Array[Node3D] = []
	for u in 3:
		var o := Node3D.new()
		t.get_tree().current_scene.add_child(o)
		o.global_position = centre + Vector3(4.0 * (u - 1), 1.0, -3.0)
		owners.append(o)
	for frame in 40:
		for u in 3:
			var o := owners[u]
			var prop: StringName = [&"electric", &"heavy", &"adhesive"][u]
			HatsuSfx.loop(o, &"main", [&"beam_loop", &"field_loop", &"tether_taut"][u], o, 1.0)
			HatsuSfx.loop(o, &"prop", StringName("prop_%s_loop" % prop), o, 0.8)
			HatsuSfx.effect_loop(o, [&"bind", &"drain", &"stun"][u], o, 0.9)
			if frame % 6 == u:
				HatsuSfx.carrier_id([&"beam", &"weapon", &"tether"][u], &"contact", prop, o.global_position + Vector3(randf(), 0, randf()))
				NenSfx.play(&"hit_normal", o.global_position)
		if frame == 5:
			HatsuSfx.play(&"beam_open", owners[0])
		peak_busy = maxi(peak_busy, int(sfx.call(&"busy_3d")))
		await t.get_tree().process_frame
	var bank := HatsuLoopBank.get_bank()
	var duck := NenBuses.duck_db()
	t.log_line("crowd: pool busy peak %d/%d, loops live %d (max %d), duck %.1f dB, events %d" % [peak_busy,
		POOL_BUDGET, bank.live_count(), bank.max_live, duck, _events_since(mark).size()])
	_check(peak_busy <= POOL_BUDGET, "pool within budget")
	_check(bank.max_live <= LOOP_BUDGET, "loops within budget (%d)" % bank.max_live)
	_check(duck < -1.0, "big moment ducks the world (%.1f dB)" % duck)
	for o in owners:
		o.queue_free()
	await t.wait(2.5)
	t.log_line("after: loops live %d, duck %.1f dB" % [bank.live_count(), NenBuses.duck_db()])
	_check(NenBuses.duck_db() > -0.5, "the duck lets go")
	_check(bank.levels().get(&"beam_loop", 0.0) < 0.05, "freed owners' loops fade")


# --- Helpers ---------------------------------------------------------------------------

func _use(carrier: StringName, property: StringName, effects: Array, trigger := &"press") -> HatsuCarrier:
	var list: Array = []
	for e: StringName in effects:
		list.append({"id": e, "level": 1})
	var d := HatsuDesign.new()
	d.ability_name = "Audio %s" % String(carrier).capitalize()
	d.category = HatsuParts.CARRIERS[carrier]
	d.moves = [HatsuParts.make_move(String(carrier).capitalize(), carrier, list, property, trigger, {})]
	d.sealed_at = int(Time.get_unix_time_from_system())
	nen.set_nen_type(d.category)
	nen.apply_design(d)
	_refill()
	await player.get_tree().process_frame
	# Two physics frames: `physics_frame` fires before nodes step, and the vows
	# reset their per-press state the step they first see a new design.
	await player.get_tree().physics_frame
	await player.get_tree().physics_frame
	return nen.hatsu.call(&"carrier_of_move", 0) if nen.hatsu and nen.hatsu.has_method(&"carrier_of_move") else null


## Hatsu events played since `mark` (msec): {id: count}.
func _events_since(mark: int) -> Dictionary:
	var out := {}
	for e in NenSfx.history:
		if e.msec >= mark and e.played:
			out[String(e.id)] = int(out.get(String(e.id), 0)) + 1
	return out


func _dummies() -> Array[TrainingDummy]:
	var list: Array[TrainingDummy] = []
	for node in player.get_tree().get_nodes_in_group("training_dummy"):
		list.append(node as TrainingDummy)
	return list


func _stand_before(dummy: TrainingDummy, dist: float) -> void:
	var front := dummy.global_basis.z
	front.y = 0.0
	front = front.normalized()
	var pos := dummy.global_position + front * dist
	pos.y = 0.0
	var facing := atan2(-front.x, -front.z)
	player.teleport(pos, facing)
	rig.set_view(facing + PI, deg_to_rad(-4))


func _refill() -> void:
	nen.aura.reserve = nen.aura.stats.reserve_max
	player.combat.health = player.combat.max_health


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		fails.append(label)
		t.log_line("FAIL " + label)


func _summary() -> void:
	var counts := {}
	for e in NenSfx.history:
		if String(e.id).begins_with("hatsu/") or String(e.id).begins_with("loop/"):
			counts[e.id] = counts.get(e.id, 0) + 1
	t.log_line("hatsu events (last %d plays): %s" % [NenSfx.history.size(), counts])
	t.log_line("[audio_hatsu] RESULT %d/%d passed%s" % [checks - fails.size(), checks,
		"" if fails.is_empty() else " FAILED: " + ", ".join(fails)])
