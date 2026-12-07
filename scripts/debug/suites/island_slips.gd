extends RefCounted
## Fudajima playtest, the slips: every way a slip comes into a case, played
## with the real keys and checked against Island (the case and the copies).
##
##  1. hidden: plain sight passes over it; Gyo condenses it out of the air;
##     interact takes it and it flies to the hand.
##  2. felt: the turned earth; En spreads over it and a ring pulses; interact
##     digs it up while the reading is fresh.
##  3. sealed: a plain blow rings off ("SEALED · KO"); a Ko blow burns the
##     seal, the lid jumps, the slip is taken.
##  4. market: a working in hand, the stall offers the swap, interact trades
##     (the working is spent, the stall's slip made).
##  5. task: read a notice (accepted, rumours, the HUD note); a notice that
##     completes at once (visits / a slip held) and one that must be done
##     away from the board (Ren at the end of the pier).
##  6. trial: Ren inside a girded stone's circle; the circle fills.
##  7. drift: a slip on the wind settles and is caught.
##  8. beast: prowling, noticing, the tell, the fight, the unravel and its
##     slip flying to the hand.
## SlipFx builds its shaders from code strings: the log is checked for
## shader compile errors afterwards (by the run's reader; nothing here can
## see them).
##
## Run (windowed):
##   godot --path . -- --autotest=$(mktemp -d) --suite=island_slips

var C = load("res://scripts/debug/suites/island_common.gd")
var t
var player: Player
var flow: AuraFlow
## Every landed player blow: [target, result].
var _struck: Array = []


func run(t_) -> void:
	t = t_
	await C.ensure_island(t)
	player = t.player
	flow = player.nen.flow
	player.nen.read_input = true
	player.combat.struck.connect(func(target: Object, result: DamageModel.Result) -> void:
		_struck.append([target, result])
		var st: Strike = player.combat.last_strike
		t.log_line("  struck %s: %s (ko %.2f strength %.2f move %s)" % [(target as Node).name if target is Node else str(target),
			"%.1f dmg blocked=%s" % [result.damage, result.blocked] if result else "-", st.ko_charge if st else 0.0,
			st.strength if st else 0.0, st.move.id if st and st.move else &"-"]))
	C.set_hour(12.5)
	C.end_grace("you")
	_refill_ap()
	_rivals_auto(false)
	await _hidden()
	await _felt()
	await _sealed()
	await _market()
	await _task()
	await _trial()
	await _drift()
	await _beast()
	_rivals_auto(true)
	var c: SlipCase = C.local_case()
	t.log_line("case after the slips suite: pockets=%s loose=%s copies_out=%s" % [c.pocketed_ids(), c.loose.map(func(l: Dictionary) -> StringName: return l.id), C.state().copies_out])


## Setup: the rival hunters stand still while the slips are worked (a
## rival that ambushes the player at the sealed chest, or earns the shrine's
## trials first, says nothing about the slips; island_rivals covers them).
func _rivals_auto(on: bool) -> void:
	var rs: RivalSpawner = C.rival_spawner(t)
	if rs == null:
		return
	for h: RivalHunter in rs.hunters:
		if not is_instance_valid(h) or not h.alive():
			continue
		h.auto = on
		if not on and h.body and h.near and not h.body.dead:
			if h.body.in_bout:
				h.body.end_bout("stopped")
			h.body.halt()


func _refill_ap() -> void:
	player.nen.aura.reserve = player.nen.aura.stats.reserve_max
	player.combat.health = player.combat.max_health


## Snapshot of what the island knows about `id` for the local player.
func _counts(id: StringName) -> Array:
	return [int(C.state().copies_out.get(id, 0)), C.state().held_by("you", id)]


func _took(label: String, id: StringName, before: Array) -> void:
	var after := _counts(id)
	C.check(t, "%s: the slip is in the case and its copy counted" % label, after[1] == before[1] + 1 and after[0] == before[0] + 1,
		"%s copies %d->%d held %d->%d" % [id, before[0], after[0], before[1], after[1]])


## A blow landed on `node` since `_struck` held `n` entries.
func _hit_since(n: int, node: Object) -> bool:
	for i in range(n, _struck.size()):
		if _struck[i][0] == node:
			return true
	return false


func _prompt_text(s: SlipSource) -> String:
	return s._prompt.text if s._prompt and s._prompt.visible else ""


# --- 1. Hidden (Gyo) ----------------------------------------------------------------------

func _hidden() -> void:
	var list: Array[SlipSource] = C.sources(t, &"hidden")
	if not C.check(t, "a hidden slip waits somewhere", not list.is_empty()):
		return
	var s: SlipSource = list[0]
	var id := s.slip_id
	var before := _counts(id)
	var spot: Vector3 = C.walkable_near(s.global_position, Vector3(0, 0, 130), 1.7)
	await C.look_at(t, spot, s.global_position, -22.0, 3.2)
	flow.gyo = false
	await t.wait(1.2)
	C.check(t, "hidden: invisible without Gyo", s._veil != null and s._veil.reveal < 0.05 and _prompt_text(s) == "",
		"reveal %.2f at %s (%s)" % [s._veil.reveal if s._veil else -1.0, s.global_position, s.place])
	await C.snap(t, "s01_hidden_plain_sight")
	await t.press_once("gyo")
	await t.wait(0.45)
	await C.snap(t, "s02_hidden_condensing")
	await t.wait(1.4)
	C.check(t, "hidden: Gyo condenses it and offers the take", s._veil.reveal >= SlipSource.SEEN_REVEAL and "take" in _prompt_text(s),
		"reveal %.2f gyo %.2f prompt '%s'" % [s._veil.reveal, flow.gyo_strength, _prompt_text(s)])
	C.check(t, "hidden: the guide learns where it is found", IslandGuide.is_seen(id))
	await C.snap(t, "s03_hidden_revealed")
	await C.tap(t, &"interact")
	await t.wait(0.12)
	await C.snap(t, "s04_hidden_flies_to_hand")
	await t.wait(0.8)
	_took("hidden", id, before)
	C.check(t, "hidden: the source is empty now", not s.available())
	await t.press_once("gyo")
	await t.wait(0.6)


# --- 2. Felt (En) --------------------------------------------------------------------------

func _felt() -> void:
	var list: Array[SlipSource] = C.sources(t, &"felt")
	if not C.check(t, "a felt slip is buried somewhere", not list.is_empty()):
		return
	var s: SlipSource = list[0]
	var id := s.slip_id
	var before := _counts(id)
	var spot: Vector3 = C.walkable_near(s.global_position, Vector3(0, 0, 130), 1.8)
	await C.look_at(t, spot, s.global_position, -24.0, 3.6)
	await t.wait(1.0)
	C.check(t, "felt: no dig offered before En", "dig" not in _prompt_text(s), _prompt_text(s))
	await C.snap(t, "s05_felt_turned_earth")
	Input.action_press("en")
	await t.wait_until(func() -> bool: return s._ring_strength > 0.9, 5.0)
	await t.wait(0.5)
	C.check(t, "felt: En over it answers with the ring", s._ring_strength > 0.5 and s._ring.visible,
		"ring %.2f en radius %.2f dist %.2f" % [s._ring_strength, flow.en_radius, player.global_position.distance_to(s.global_position)])
	await C.snap(t, "s06_felt_en_ring")
	Input.action_release("en")
	await t.wait(0.8)
	C.check(t, "felt: the reading stays fresh after En drops", "dig" in _prompt_text(s), _prompt_text(s))
	await C.snap(t, "s07_felt_ring_fading_dig_offer")
	await C.tap(t, &"interact")
	await t.wait(0.6)
	await C.snap(t, "s08_felt_digging")
	await t.wait(1.2)
	await C.snap(t, "s09_felt_dug_up")
	_took("felt", id, before)


# --- 3. Sealed (Ko) -------------------------------------------------------------------------

func _sealed() -> void:
	var list: Array[SlipSource] = C.sources(t, &"sealed")
	if not C.check(t, "a sealed chest waits somewhere", not list.is_empty()):
		return
	var s: SlipSource = list[0]
	var id := s.slip_id
	var before := _counts(id)
	var spot: Vector3 = C.walkable_near(s.global_position, Vector3(0, 0, 130), 1.25)
	await C.look_at(t, spot, s.global_position, -14.0, 3.4)
	await t.wait(0.9)
	C.check(t, "sealed: the chest says a Ko tears it", "Ko" in _prompt_text(s), _prompt_text(s))
	await C.snap(t, "s10_sealed_chest")
	# Aim at the chest as a player would: with the camera turned well off it
	# the strike assist picks the nearest target that way instead (the
	# shrine's trial stone), which is right, but then the jab never goes at
	# the chest. A slight turn keeps the side view for the shot.
	player.camera_rig.set_view(C.yaw_to(spot, s.global_position) + 0.25, deg_to_rad(-12))
	# A plain jab: the chest is low (0.52 m); does the fist reach it?
	var n := _struck.size()
	await t.press_once("attack")
	var pc: Node = player.combat
	t.log_line("  jab: striking %s move %s target_d %.2f aim %.0f floor %s" % [pc.striking, str(pc.seq.current.kind) if pc.seq.current else "-",
		pc._target_distance, pc._aim_height, player.is_on_floor()])
	await t.wait(0.28)
	await C.snap(t, "s11_sealed_plain_jab")
	t.log_line("  jab after: last_strike %s" % (str(pc.last_strike.point) if pc.last_strike else "none"))
	await t.wait(0.5)
	C.check(t, "sealed: a plain jab reaches the low chest", _hit_since(n, s), "%d blows landed" % (_struck.size() - n))
	# A plain roundhouse (a strike, then the kick key) does reach it.
	await C.look_at(t, spot, s.global_position, -12.0, 3.4)
	player.camera_rig.set_view(C.yaw_to(spot, s.global_position) + 0.9, deg_to_rad(-12))
	n = _struck.size()
	await t.press_once("attack")
	await t.wait(0.18)
	await t.press_once("kick")
	await t.wait(0.35)
	await C.snap(t, "s11b_sealed_plain_kick_refused")
	await t.wait(0.5)
	C.check(t, "sealed: a plain blow lands and rings off (SEALED · KO)", _hit_since(n, s) and s.sealed and s.available(),
		"landed=%s sealed=%s" % [_hit_since(n, s), s.sealed])
	# Ko: gather fully, then the same strike-and-kick.
	for attempt: String in ["jab", "roundhouse"]:
		if not s.sealed:
			break
		await C.look_at(t, spot, s.global_position, -12.0, 3.4)
		player.camera_rig.set_view(C.yaw_to(spot, s.global_position) + 0.9, deg_to_rad(-12))
		await t.wait(0.4)
		_refill_ap()
		Input.action_press("ko")
		await t.wait_until(func() -> bool: return flow.ko_charge >= flow.ko_limit * 0.95, 5.0)
		t.log_line("  ko charge %.2f (needs %.2f, limit %.2f) for a Ko %s" % [flow.ko_charge, s.ko_needed(), flow.ko_limit, attempt])
		if attempt == "jab":
			await C.snap(t, "s12_ko_gathered")
		n = _struck.size()
		await t.press_once("attack")
		if attempt == "roundhouse":
			await t.wait(0.18)
			await t.press_once("kick")
		Input.action_release("ko")
		await t.wait(0.3)
		await C.snap(t, "s13_ko_%s_on_seal" % attempt)
		await t.wait(0.9)
		C.check(t, "sealed: a Ko %s breaks the seal" % attempt, not s.sealed, "landed=%s sealed=%s" % [_hit_since(n, s), s.sealed])
	if s.sealed:
		return
	await C.look_at(t, spot, s.global_position, -20.0, 3.0)
	await t.wait(0.3)
	await C.snap(t, "s14_chest_open")
	await C.tap(t, &"interact")
	await t.wait(0.9)
	_took("sealed", id, before)


# --- 4. Market (trade) -----------------------------------------------------------------------

func _market() -> void:
	C.grant(&"homeward_tide")
	# The stall takes the commonest spare (loose first), not always this one.
	var give: StringName = SlipSource.offer_for(C.local_case())
	var list: Array = C.sources(t, &"market").filter(func(x: SlipSource) -> bool: return x.slip_id != give)
	if not C.check(t, "a market stall has a slip", not list.is_empty()):
		return
	var s: SlipSource = list[0]
	var id := s.slip_id
	var give_before := _counts(give)
	var before := _counts(id)
	var spot: Vector3 = C.walkable_near(s.global_position, IslandLayout.place_point(&"market"), 1.6)
	await C.look_at(t, spot, s.global_position + Vector3.UP, -10.0, 3.4)
	await t.wait(0.9)
	C.check(t, "market: the stall offers the swap", "trade" in _prompt_text(s), _prompt_text(s))
	await C.snap(t, "s15_market_offer")
	await C.tap(t, &"interact")
	await t.wait(0.9)
	await C.snap(t, "s16_market_traded")
	_took("market", id, before)
	var give_after := _counts(give)
	C.check(t, "market: the working given is spent (copy freed)", give_after[1] == give_before[1] - 1 and give_after[0] == give_before[0] - 1,
		"%s copies %d->%d held %d->%d" % [give, give_before[0], give_after[0], give_before[1], give_after[1]])


# --- 5. Tasks -------------------------------------------------------------------------------

func _task() -> void:
	var list: Array = C.sources(t, &"task", IslandLayout.NOTICE_BOARD).filter(func(x: SlipSource) -> bool: return x.task.get("id", &"") != &"all_errands")
	if not C.check(t, "the notice board posts a task", list.size() >= 1, "%d task sources" % list.size()):
		return
	# A notice as the board drew it.
	var s: SlipSource = list[0]
	var id := s.slip_id
	var before := _counts(id)
	t.log_line("  notice: '%s' (%s) for %s" % [s.goal_text(), s.task.get("kind", &""), id])
	var spot: Vector3 = _before_notice(s)
	await C.look_at(t, spot, s.global_position + Vector3.UP * 0.6, -6.0, 3.0)
	await t.wait(0.9)
	C.check(t, "task: the notice offers to be read", "read" in _prompt_text(s), _prompt_text(s))
	await C.snap(t, "s17_task_notice")
	var known := 0
	for rid in SlipCatalog.register():
		known += 1 if IslandGuide.is_seen(rid) else 0
	await C.tap(t, &"interact")
	await t.wait(0.7)
	var known_after := 0
	for rid in SlipCatalog.register():
		known_after += 1 if IslandGuide.is_seen(rid) else 0
	C.check(t, "task: reading accepts it and teaches rumours", s.accepted("you") or not s.available(), "rumours %d -> %d" % [known, known_after])
	C.check(t, "task: the HUD shows the notice", C.hud(t).toasts().any(func(x: Dictionary) -> bool: return x.get("note", false)))
	await t.wait(0.6)
	await C.snap(t, "s18_task_accepted_note")
	var kind: StringName = s.task.get("kind", &"")
	var due: bool = kind == &"visits" and C.state().visitors["you"].visited.size() >= int(s.need()) \
		or kind == &"hold_source" and s._holds_from("you", s.task.get("source", &""))
	t.log_line("  this notice should complete at once: %s" % due)
	if due:
		await t.wait(0.5)
		_took("task (%s)" % kind, id, before)
	# A notice that has to be done away from the board: Ren at the end of the
	# pier, 50 m from it. (Setup: this board slot is given that notice.)
	var far: SlipSource = null
	for x in list:
		if x != s and x.available():
			far = x
			break
	if far == null:
		t.log_line("  no second notice to try the far task on")
		return
	far.task = SlipSource.TASKS.filter(func(row: Dictionary) -> bool: return row.id == &"pier_watch")[0]
	var fid := far.slip_id
	var fbefore := _counts(fid)
	spot = _before_notice(far)
	await C.look_at(t, spot, far.global_position + Vector3.UP * 0.6, -6.0, 3.0)
	await t.wait(0.8)
	await C.tap(t, &"interact")
	await t.wait(0.4)
	C.check(t, "far task: accepted at the board", far.accepted("you"), far.goal_text())
	_refill_ap()
	await C.stand(t, Vector3(0, 0, 169), 0.0, -8.0, 4.6)
	await t.wait(0.5)
	Input.action_press("ren")
	await t.wait(6.0)
	t.log_line("  far task after 6 s of Ren at the pier's end: %.0f%% (AP %.0f)" % [far.progress_of("you") * 100.0, player.nen.aura.reserve])
	await C.snap(t, "s19_far_task_ren_pier_end")
	player.nen.aura.reserve = player.nen.aura.stats.reserve_max
	await t.wait(7.5)
	Input.action_release("ren")
	await t.wait(0.5)
	C.check(t, "far task: Ren at the end of the pier completes it", not far.available() and C.state().held_by("you", fid) > fbefore[1],
		"progress %.0f%%, available=%s" % [far.progress_of("you") * 100.0, far.available()])
	await C.snap(t, "s20_far_task_done")
	_refill_ap()


## Where to stand to read one notice (the board's three are 0.6 m apart:
## the prompt and the interact key go to the nearest).
func _before_notice(s: SlipSource) -> Vector3:
	if s.place == &"town_square":
		return s.global_position + Vector3(0, 0, 1.1)
	return C.walkable_near(s.global_position, IslandLayout.place_point(&"inn") + Vector3(0, 0, -6), 1.2)


# --- 6. Trial ---------------------------------------------------------------------------------

func _trial() -> void:
	var list: Array[SlipSource] = C.sources(t, &"trial", IslandLayout.place_point(&"forest_shrine"))
	if not C.check(t, "a girded stone waits at the shrine", not list.is_empty()):
		return
	var s: SlipSource = list[0]
	for x in list:
		if x.trial == &"ren":
			s = x
			break
	t.log_line("  trials: %s" % ", ".join(list.map(func(x: SlipSource) -> String: return "%s(%s)" % [x.slip_id, x.trial])))
	if s.trial != &"ren":
		t.log_line("  no Ren trial among them: this stone (%s) is set to Ren for the test" % s.trial)
		s.trial = &"ren"
	var id := s.slip_id
	var before := _counts(id)
	var need := s.need()
	var spot: Vector3 = C.walkable_near(s.global_position, IslandLayout.place_point(&"forest_shrine"), 1.4)
	await C.look_at(t, spot, s.global_position + Vector3.UP * 0.5, -22.0, 4.2)
	_refill_ap()
	await t.wait(0.8)
	C.check(t, "trial: the stone says what it asks", "Ren" in _prompt_text(s), _prompt_text(s))
	await C.snap(t, "s21_trial_stone")
	Input.action_press("ren")
	var start := Time.get_ticks_msec()
	var exhausted_at := -1.0
	while (Time.get_ticks_msec() - start) / 1000.0 < need + 4.0 and s.available():
		await t.wait(0.25)
		if exhausted_at < 0.0 and player.nen.aura.is_exhausted:
			exhausted_at = (Time.get_ticks_msec() - start) / 1000.0
		if (Time.get_ticks_msec() - start) / 1000.0 > need * 0.45 and (Time.get_ticks_msec() - start) / 1000.0 < need * 0.45 + 0.3:
			await C.snap(t, "s22_trial_filling")
			t.log_line("  trial at %.1f s: %.0f%% AP %.0f" % [(Time.get_ticks_msec() - start) / 1000.0, s.progress_of("you") * 100.0, player.nen.aura.reserve])
	Input.action_release("ren")
	C.check(t, "trial: holding Ren from a full reserve passes it (need %.0f s)" % need, not s.available(),
		"progress %.0f%%, Ren ran out at %s s" % [s.progress_of("you") * 100.0, "%.1f" % exhausted_at if exhausted_at >= 0.0 else "-"])
	if s.available():
		# Finish with a topped-up reserve so the rest of the suite carries on.
		await t.wait_until(func() -> bool: return not player.nen.aura.is_exhausted, 10.0)
		while s.available() and s.progress_of("you") < 1.0:
			_refill_ap()
			Input.action_press("ren")
			await t.wait(1.0)
		Input.action_release("ren")
	await t.wait(0.4)
	await C.snap(t, "s23_trial_passed")
	_took("trial", id, before)
	_refill_ap()


# --- 7. Drift ---------------------------------------------------------------------------------

func _drift() -> void:
	var sp: SlipSpawner = C.spawner(t)
	var s: SlipSource = sp.spawn_drift()
	if not C.check(t, "a drift slip takes to the wind", s != null):
		return
	var id := s.slip_id
	var before := _counts(id)
	await t.wait(0.3)
	var under := s.global_position
	await C.look_at(t, C.walkable_near(under, under + Vector3(0, 0, 6), 5.0), under, 18.0, 4.0)
	await t.wait(1.0)
	await C.snap(t, "s24_drift_on_the_wind")
	# Setup: the wind drops it now instead of after 40-80 s aloft.
	s._drift_left = 0.0
	if s._drift_velocity == Vector3.ZERO:
		s._drift_velocity = Vector3(0.3, 0, 0.3)
	await t.wait_until(func() -> bool: return s.settled, 20.0)
	C.check(t, "drift: the slip settles on the ground", s.settled, "at %s" % s.global_position)
	var at := s.global_position
	await C.look_at(t, C.walkable_near(at, at + Vector3(0, 0, 3), 1.3), at, -26.0, 3.0)
	await t.wait(1.0)
	C.check(t, "drift: a settled slip can be caught", "catch" in _prompt_text(s), _prompt_text(s))
	await C.snap(t, "s25_drift_settled")
	await C.tap(t, &"interact")
	await t.wait(0.9)
	_took("drift", id, before)


# --- 8. Beast ---------------------------------------------------------------------------------

func _beast() -> void:
	var sp: SlipSpawner = C.spawner(t)
	var beasts := sp.beasts.filter(func(b: SlipBeast) -> bool: return is_instance_valid(b) and b.mode != SlipBeast.Mode.GONE)
	if not C.check(t, "a beast prowls somewhere", not beasts.is_empty()):
		return
	beasts.sort_custom(func(a: SlipBeast, b: SlipBeast) -> bool: return a.global_position.z > b.global_position.z)
	var b: SlipBeast = beasts[0]
	var id := b.carried
	var before := _counts(id)
	t.log_line("  beast carrying %s (rarity %d, health %.0f) at %s" % [id, b.rarity, b.health, b.global_position])
	# Watch it prowl from beyond its notice.
	var far: Vector3 = C.walkable_near(b.global_position, b.global_position + Vector3(0, 0, 16), 15.0)
	await C.look_at(t, far, b.global_position, -8.0, 3.0)
	await t.wait(2.0)
	C.check(t, "beast: prowls while nobody is near", b.mode == SlipBeast.Mode.PROWL, SlipBeast.Mode.keys()[b.mode])
	await C.snap(t, "s26_beast_prowling")
	# Closer: it notices, sidles in, crouches into the tell.
	var near: Vector3 = C.walkable_near(b.global_position, player.global_position, 4.2)
	await C.look_at(t, near, b.global_position, -8.0, 3.6)
	player.combat.health = player.combat.max_health
	await t.wait_until(func() -> bool: return b.mode != SlipBeast.Mode.PROWL, 6.0)
	C.check(t, "beast: notices a visitor close by", b.mode != SlipBeast.Mode.PROWL, SlipBeast.Mode.keys()[b.mode])
	await C.snap(t, "s27_beast_notices")
	await t.wait_until(func() -> bool: return b.mode == SlipBeast.Mode.TELL, 6.0)
	if b.mode == SlipBeast.Mode.TELL:
		await C.snap(t, "s28_beast_tell")
	# The fight: lock on and strike.
	await t.press_once("lock_on")
	await t.wait(0.2)
	t.log_line("  locked on: %s" % (player.combat.lock.target == b))
	var hits := 0
	var jab_start := 0
	var start_health := b.health
	var fight_shot := false
	for i in 50:
		if not is_instance_valid(b) or b.mode == SlipBeast.Mode.GONE:
			break
		var d := b.global_position - player.global_position
		if Vector2(d.x, d.z).length() > 2.2:
			# Keep in reach (the beast recoils and circles).
			player.teleport(b.global_position - Vector3(d.x, 0, d.z).normalized() * 1.4 + Vector3.UP * 0.05,
				atan2(d.x, d.z))
		player.combat.health = maxf(player.combat.health, player.combat.max_health * 0.6)
		if i == 0:
			jab_start = _struck.size()
		# Six plain jabs first (does a fist reach a low beast?), then
		# strike-and-kick roundhouses.
		await t.press_once("attack" if i < 6 or i % 2 == 0 else "kick")
		await t.wait(0.5)
		hits += 1
		if i == 5:
			C.check(t, "beast: plain jabs reach the low beast", _hit_since(jab_start, b), "%d of 6 landed" % (_struck.size() - jab_start))
		if not fight_shot and b.health < start_health:
			player.camera_rig.set_view(C.yaw_to(player.global_position, b.global_position) + 0.8, deg_to_rad(-10))
			await C.snap(t, "s29_beast_fight")
			fight_shot = true
	t.log_line("  after %d swings: beast health %.0f of %.0f, mode %s" % [hits, b.health if is_instance_valid(b) else 0.0, b.max_health if is_instance_valid(b) else 0.0,
		SlipBeast.Mode.keys()[b.mode] if is_instance_valid(b) else "freed"])
	C.check(t, "beast: the player's blows wear it down", not is_instance_valid(b) or b.health < start_health, "")
	if is_instance_valid(b) and b.mode != SlipBeast.Mode.GONE:
		# Setup: finish it in one more blow (the fight is long by design).
		b.health = 1.0
		for k in 4: # Roundhouses: a jab passes over a low beast (the bug checked above).
			if not is_instance_valid(b) or b.mode == SlipBeast.Mode.GONE:
				break
			var d := b.global_position - player.global_position
			player.teleport(b.global_position - Vector3(d.x, 0, d.z).normalized() * 1.4 + Vector3.UP * 0.05, atan2(d.x, d.z))
			await t.press_once("attack")
			await t.wait(0.18)
			await t.press_once("kick")
			await t.wait(0.6)
	await t.wait(0.1)
	await C.snap(t, "s30_beast_unravels")
	await t.wait(0.5)
	await C.snap(t, "s31_beast_slip_flies")
	await t.wait(1.0)
	C.check(t, "beast: beaten, it is gone", not is_instance_valid(b) or b.mode == SlipBeast.Mode.GONE)
	_took("beast", id, before)
	if player.combat.lock.target:
		await t.press_once("lock_on")
	player.combat.health = player.combat.max_health
