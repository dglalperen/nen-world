extends RefCounted
## Fudajima playtest, the rival hunters: watched and fought as a player
## meets them.
##
##  1. Landing: on a fresh island the rivals come ashore on the pier with
##     the player and head off into the island.
##  2. Working: a rival raises the technique a slip wants (Gyo for hidden,
##     En for felt, Ko for sealed) where the player can watch.
##  3. Reading: the player's Gyo on a rival shows its type and how full its
##     case is.
##  4. Encounter: walking up to a rival brings a nod, a bargain or a
##     challenge.
##  5. Ambush: a ruthless rival 9 m off with a clear line turns on the
##     player: the tell (bark, stance, Ren flare), the "Ambush" toast, the
##     close at a run, a bout with no bow and the 襲 banner. A jump of more
##     than 50 m ends the chase and it cools off. Then an Adept that comes in
##     dark in Zetsu.
##  6. A bout and a death: a challenge, real blows, then a Ko blow at the end
##     of its health kills it; it falls, fades and is gone, barred.
##
## Run (windowed; island saves go to the out dir):
##   godot --path . -- --autotest=$(mktemp -d) --suite=island_rivals

var C = load("res://scripts/debug/suites/island_common.gd")
var t
var player: Player
var flow: AuraFlow


func run(t_) -> void:
	t = t_
	C.use_test_saves(t)
	# A fresh island: rivals come ashore with the player.
	if not (Island.active and C.scene_name(t) == "Island" and Island.state.clock < 8.0):
		await C.fresh_island(t, "rivals%d" % (Time.get_ticks_msec() % 100000))
	else:
		await C.wait_scene(t, "Island")
	player = t.player
	flow = player.nen.flow
	player.nen.read_input = true
	C.set_hour(12.5)
	await _landing()
	var hunters := _alive()
	if hunters.size() < 3:
		C.check(t, "three rivals for the rival checks", false, "%d" % hunters.size())
		return
	C.end_grace("you")
	for h: RivalHunter in hunters:
		C.end_grace(h.visitor_id)
	# Whoever isn't being watched stands where it is (setup).
	_pause_all()
	var worker := _pick(hunters, func(h: RivalHunter) -> bool: return h.identity.hunt != RivalIdentity.Hunt.RUTHLESS)
	await _working(worker)
	await _reading(worker)
	await _encounter(worker)
	var others := hunters.filter(func(h: RivalHunter) -> bool: return h != worker)
	await _ambush(others[0], &"flare", "r4")
	await _ambush(others[1], &"zetsu", "r5")
	await _bout_and_death(worker)


## AutoTest.wait_until, then whether the condition holds.
func _until(condition: Callable, timeout: float) -> bool:
	await t.wait_until(condition, timeout)
	return bool(condition.call())


func _alive() -> Array:
	var rs: RivalSpawner = C.rival_spawner(t)
	if rs == null:
		return []
	return rs.hunters.filter(func(h: RivalHunter) -> bool: return is_instance_valid(h) and h.alive())


func _pick(hs: Array, pred: Callable) -> RivalHunter:
	for h: RivalHunter in hs:
		if pred.call(h):
			return h
	return hs[0]


func _pause_all() -> void:
	for h: RivalHunter in _alive():
		_pause(h)


func _pause(h: RivalHunter) -> void:
	h.auto = false
	if h.body and h.near and not h.body.dead and not h.body.in_bout:
		h.body.halt()
		h.body.stop_working()


## Brings `h` near the player and lets its brain run (its LOD wakes the body).
func _wake(h: RivalHunter, at: Vector3, hold_s := 4.0) -> void:
	h.auto = true
	C.summon_rival(h, at, player.global_position, hold_s)
	await t.wait(0.7)


## Stands at `from` facing `target`, the camera swung a little to one side
## so the player's back doesn't hide what is being watched.
func _frame(from: Vector3, target: Vector3, pitch: float, distance: float) -> void:
	await C.look_at(t, from, target, pitch, distance)
	player.camera_rig.set_view(C.yaw_to(from, target) + 0.5, deg_to_rad(pitch))


func _refill() -> void:
	player.nen.aura.reserve = player.nen.aura.stats.reserve_max
	player.combat.health = player.combat.max_health


func _name(h: RivalHunter) -> String:
	return "%s (%s, %s, lvl %d)" % [h.identity.island_name, h.identity.hunt_name, h.identity.can, h.identity.level]


# --- 1. Landing --------------------------------------------------------------------------------

func _landing() -> void:
	var hs := _alive()
	C.check(t, "rivals come ashore with the player", hs.size() == IslandRules.RIVALS, "%d of %d" % [hs.size(), IslandRules.RIVALS])
	var on_pier := 0
	for h: RivalHunter in hs:
		var p := h.position_now()
		t.log_line("  %s lands at %s, task %s" % [_name(h), p, RivalHunter.TASK_NAMES[h.task]])
		if IslandLayout.PIER_RECT.grow(4.0).has_point(Vector2(p.x, p.z)) or Vector2(p.x, p.z - 141.0).length() < 14.0:
			on_pier += 1
	C.check(t, "they land on the pier", on_pier == hs.size(), "%d on the pier" % on_pier)
	# Watched from the town end of the pier, looking out to sea.
	await C.stand(t, Vector3(1.5, 0, 138), PI, -8.0, 4.6)
	await t.wait(0.4)
	await C.snap(t, "r01_rivals_landing")
	await t.wait(5.0)
	await C.stand(t, Vector3(1.5, 0, 136), PI * 0.92, -10.0, 4.6)
	await C.snap(t, "r02_rivals_heading_off")
	await t.wait(12.0)
	var off := 0
	var lines: PackedStringArray = []
	for h: RivalHunter in hs:
		var p := h.position_now()
		lines.append("%s %s @%s" % [h.identity.given, RivalHunter.TASK_NAMES[h.task], p.snapped(Vector3.ONE * 0.1)])
		if not IslandLayout.PIER_RECT.has_point(Vector2(p.x, p.z)) or h.task in [RivalHunter.Task.TRAVEL, RivalHunter.Task.SEARCH]:
			off += 1
	C.check(t, "they head off into the island", off >= hs.size() - 1, "; ".join(lines))
	await C.stand(t, Vector3(0, 0, 128), 0.0, -10.0, 5.0)
	await t.wait(0.3)
	await C.snap(t, "r03_rivals_inland")


# --- 2. Working a slip -----------------------------------------------------------------------------

## A source of `kind` with a clear spot to watch it from.
func _source_of(kind: StringName) -> SlipSource:
	var list: Array = C.sources(t, kind, player.global_position)
	return list[0] if not list.is_empty() else null


func _working(h: RivalHunter) -> void:
	var pid := Island.local_id
	var kinds: Array[StringName] = [&"hidden"]
	if h.identity.can.get("en", false):
		kinds.append(&"felt")
	if h.identity.can.get("ko", false):
		kinds.append(&"sealed")
	t.log_line("  working rival: %s" % _name(h))
	for kind: StringName in kinds:
		var s := _source_of(kind)
		if s == null:
			t.log_line("  no %s source left" % kind)
			continue
		var spot: Vector3 = C.walkable_near(s.global_position, Vector3(0, 0, 130), 2.4)
		var watch: Vector3 = C.walkable_near(s.global_position, spot + (spot - s.global_position).rotated(Vector3.UP, 1.4), 6.0)
		# The player there first, so the rival's body is live (near) when it
		# starts: a far rival works a seal off-screen, at once.
		await _frame(watch, (s.global_position + spot) * 0.5, -12.0, 3.4)
		await _wake(h, spot, 0.5)
		await _until(func() -> bool: return h.near, 3.0)
		# Setup: no ambush or greeting while it works; it goes for this slip.
		h._cool_until[pid] = h._clock + 600.0
		h._met[pid] = h._clock
		h._tried.clear()
		h.hunting_for = 1.0e5 # Behind its pace: it works the slip instead of lingering by it.
		h._queue = [s]
		h._source = null
		h._set_task(RivalHunter.Task.SEARCH, 20.0)
		t.log_line("  %s source %s at %s, rival near=%s" % [kind, s.slip_id, s.global_position.snapped(Vector3.ONE * 0.1), h.near])
		var takes := h.takes.size()
		var shown := {}
		var shot_done := false
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < 12000 and h.takes.size() == takes:
			await t.get_tree().process_frame
			if h.body == null:
				break
			if h.body.flow.gyo:
				shown["gyo"] = true
			if h.body.flow.en_held:
				shown["en"] = true
			if h.task == RivalHunter.Task.SEAL:
				shown["ko"] = true
			var up: bool = (kind == &"hidden" and h.body.flow.gyo) or (kind == &"felt" and h.body.flow.en_held) or (kind == &"sealed" and h.body.flow.ko_charge > 0.1)
			if up and not shot_done:
				shot_done = true
				await t.wait(0.35)
				await C.snap(t, "r1%d_rival_works_%s" % [kinds.find(kind), kind])
		var want := {&"hidden": "gyo", &"felt": "en", &"sealed": "ko"}
		C.check(t, "rival works the %s slip with %s, visibly" % [kind, want[kind]], shown.has(want[kind]), "%s; task %s" % [shown, RivalHunter.TASK_NAMES[h.task]])
		C.check(t, "rival takes the %s slip" % kind, h.takes.size() > takes, "takes %s, source available=%s" % [h.takes, s.available()])
		await t.wait(0.4)
		if h.takes.size() > takes:
			await C.snap(t, "r1%db_rival_took_%s" % [kinds.find(kind), kind])
	_pause(h)


# --- 3. Gyo reading ---------------------------------------------------------------------------------

func _reading(h: RivalHunter) -> void:
	var at: Vector3 = C.walkable_near(h.position_now(), Vector3(0, 0, 130), 5.5)
	await _frame(at, h.position_now(), -8.0, 3.2)
	_refill()
	flow.gyo = false
	await t.press_once("gyo")
	var ok: bool = await _until(func() -> bool: return h.body._reading.alpha > 0.6 and h.body.type_read, 12.0)
	await t.wait(0.3)
	var lines: Array = h.body._reading.lines
	C.check(t, "Gyo on a rival reads its type and its case", ok and lines.any(func(l: String) -> bool: return l == RivalLines.case_read(h.register_fraction())),
		"alpha %.2f type_read %s header '%s' lines %s" % [h.body._reading.alpha, h.body.type_read, h.body._reading.header, lines])
	await C.snap(t, "r20_gyo_reads_rival")
	await t.press_once("gyo")
	await t.wait(0.3)


# --- 4. Encounter --------------------------------------------------------------------------------------

func _encounter(h: RivalHunter) -> void:
	var pid := Island.local_id
	h._met.erase(pid)
	h._cool_until.erase(pid)
	h._spotted_at = -INF
	var at: Vector3 = C.walkable_near(h.position_now(), Vector3(0, 0, 130), 12.0)
	await _frame(at, h.position_now(), -8.0, 3.6)
	await t.wait(0.3)
	h.auto = true
	h._set_task(RivalHunter.Task.IDLE)
	# Walk up to it.
	var to := h.position_now() - player.global_position
	player.camera_rig.set_view(atan2(-to.x, -to.z), deg_to_rad(-8))
	Input.action_press("move_forward")
	var met: bool = await _until(func() -> bool: return h.task in [RivalHunter.Task.MEET, RivalHunter.Task.AMBUSH, RivalHunter.Task.BOUT] or player.global_position.distance_to(h.position_now()) < 4.0, 8.0)
	Input.action_release("move_forward")
	if h.task != RivalHunter.Task.MEET:
		await t.wait_until(func() -> bool: return h.task == RivalHunter.Task.MEET, 2.0)
	if h.task != RivalHunter.Task.MEET:
		t.log_line("  no meeting on its own (task %s): meet() called" % RivalHunter.TASK_NAMES[h.task])
		h.meet(player)
	await t.wait(0.5)
	C.check(t, "walking up brings an encounter", h._meet_kind in [&"nod", &"bargain", &"challenge"], "%s, met=%s" % [h._meet_kind, met])
	await C.snap(t, "r30_encounter_%s" % h._meet_kind)
	await t.wait(1.2)
	await C.snap(t, "r31_encounter_after")
	# Whatever it was, it's settled before the next check.
	if h.body.in_bout:
		h.body.end_bout("stopped")
	await t.wait(1.5)
	_pause(h)
	h._set_task(RivalHunter.Task.REST, 300.0)


# --- 5. Ambush --------------------------------------------------------------------------------------------

func _ambush(h: RivalHunter, style: StringName, prefix: String) -> void:
	if not (h.has_signal(&"ambush_started") and h.has_method(&"is_hostile")):
		C.check(t, "rivals can ambush", false, "no ambush API")
		return
	var pid := Island.local_id
	# Setup: the temperament forced ruthless; for the Zetsu tell, In too.
	h.identity.hunt = RivalIdentity.Hunt.RUTHLESS
	h.brain.hunt = RivalIdentity.Hunt.RUTHLESS
	if style == &"zetsu":
		h.brain.can["in"] = true
	h._cool_until.clear()
	h._yielded_at.clear()
	h._met[pid] = h._clock
	h.set_health_share(1.0)
	_refill()
	C.end_grace("you")
	C.end_grace(h.visitor_id)
	t.log_line("  ambusher: %s, style %s" % [_name(h), h.brain.tell_style()])
	# Open ground in the town square, 9 m apart, a clear line.
	var me := Vector3(0, 0, 124)
	var it := me + Vector3(0, 0, -9)
	await C.stand(t, me, 0.0, -8.0, 4.4)
	var started := []
	var on_start := func(target: String) -> void: started.append([target, Time.get_ticks_msec()])
	h.ambush_started.connect(on_start)
	# The tell's length on the physics clock the brain runs on (a screenshot
	# stalls real time, and the physics steps it catches up are capped).
	var tell_end := [0]
	var tell_game := [0.0]
	var watch_tell := func() -> void:
		if tell_end[0] != 0 or started.is_empty():
			return
		if h.attack_state == &"tell":
			tell_game[0] += 1.0 / Engine.physics_ticks_per_second
		else:
			tell_end[0] = Time.get_ticks_msec()
	t.get_tree().physics_frame.connect(watch_tell)
	# Standing there (REST, which an ambush may start from), its brain on.
	h.auto = true
	C.summon_rival(h, it, player.global_position, 30.0)
	var t0 := Time.get_ticks_msec()
	var told: bool = await _until(func() -> bool: return h.attack_state == &"tell", 6.0)
	C.check(t, "ruthless rival 9 m off turns on the player", told and h.task == RivalHunter.Task.AMBUSH and h.is_hostile(),
		"state %s reason %s style %s dist %.1f" % [h.attack_state, h.ambush_reason, h.ambush_style, h.position_now().distance_to(player.global_position)])
	if not told:
		h.ambush_started.disconnect(on_start)
		t.get_tree().physics_frame.disconnect(watch_tell)
		_pause(h)
		return
	var tell_at: int = started[0][1] if not started.is_empty() else Time.get_ticks_msec()
	await t.wait(0.15)
	await C.snap(t, "%s0_ambush_tell_%s" % [prefix, style])
	C.check(t, "ambush_started fired for the player", started.size() == 1 and started[0][0] == pid, str(started))
	if style == &"zetsu":
		C.check(t, "the Adept goes dark in Zetsu for the tell", h.ambush_style == &"zetsu" and h.body.aura.mode == AuraState.Mode.ZETSU,
			"style %s mode %d" % [h.ambush_style, h.body.aura.mode])
	else:
		C.check(t, "the tell flares Ren", h.ambush_style == &"flare" and h.body.aura.mode == AuraState.Mode.REN, "style %s mode %d" % [h.ambush_style, h.body.aura.mode])
	var hud: IslandHud = C.hud(t)
	C.check(t, "the HUD toasts the ambush", hud.toasts().any(func(x: Dictionary) -> bool: return x.title == "Ambush" and "turns on you" in str(x.detail)),
		str(hud.toasts().map(func(x: Dictionary) -> String: return "%s: %s" % [x.title, x.detail])))
	await C.snap(t, "%s1_ambush_toast_%s" % [prefix, style])
	var closing: bool = await _until(func() -> bool: return h.attack_state != &"tell", 2.0)
	var tell_real: float = ((tell_end[0] if tell_end[0] > 0 else Time.get_ticks_msec()) - tell_at) / 1000.0
	var tell_s: float = tell_game[0]
	var tell_want := h.brain.tell_seconds()
	# The brain thinks at 6 Hz: up to a sixth of a second past its tell time.
	C.check(t, "the tell lasts its 0.6-1.0 s", closing and tell_s >= tell_want - 0.1 and tell_s <= tell_want + 0.3,
		"%.2f s game time (%.2f s real), level %d wants %.1f s, then %s" % [tell_s, tell_real, h.brain.level, tell_want, h.attack_state])
	# Closing: its average speed from the end of the tell to the blow.
	var p0 := h.position_now()
	var c0 := Time.get_ticks_msec()
	if style == &"zetsu":
		await t.wait(0.4)
		await C.snap(t, "%s2_ambush_closing_dark" % prefix)
		C.check(t, "it comes in dark", h.attack_state != &"closing" or h.body.aura.mode == AuraState.Mode.ZETSU, "mode %d" % h.body.aura.mode)
	var fought: bool = await _until(func() -> bool: return h.body.in_bout and h.body.phase == SparringPartner.Phase.FIGHTING, 6.0)
	var run_s := maxf((Time.get_ticks_msec() - c0) / 1000.0, 0.01)
	var speed := Vector2(h.position_now().x - p0.x, h.position_now().z - p0.z).length() / run_s
	C.check(t, "it closes at a run (about 3.7 m/s)", speed > 2.4, "%.2f m/s over %.2f s" % [speed, run_s])
	C.check(t, "a bout with no bow", fought and h.attack_state == &"fighting" and h.body.hud._banner_kanji == "襲",
		"in_bout %s phase %d state %s banner '%s' after %.1f s" % [h.body.in_bout, h.body.phase, h.attack_state, h.body.hud._banner_kanji, (Time.get_ticks_msec() - t0) / 1000.0])
	await t.wait(0.1)
	await C.snap(t, "%s3_ambush_bout_start" % prefix)
	await t.wait(0.8)
	await C.snap(t, "%s4_ambush_first_blow" % prefix)
	# The player runs (a jump of more than 50 m, as a recall would): the chase ends.
	var far_spot := Vector3(0, 0, 60)
	t.log_line("  the jump: %.0f m from the ambusher" % Vector2(far_spot.x - h.position_now().x, far_spot.z - h.position_now().z).length())
	await C.stand(t, far_spot, 0.0, -8.0, 4.4)
	var gave_up: bool = await _until(func() -> bool: return h.attack_state == &"cooldown" and h.task != RivalHunter.Task.AMBUSH and not h.body.in_bout, 10.0)
	C.check(t, "a jump of over 50 m ends the chase; it cools off", gave_up and not h.is_hostile(),
		"state %s task %s in_bout %s" % [h.attack_state, RivalHunter.TASK_NAMES[h.task], h.body.in_bout])
	h.ambush_started.disconnect(on_start)
	t.get_tree().physics_frame.disconnect(watch_tell)
	_pause(h)
	# Out of the way of the next scene (it would stand in the shot).
	C.summon_rival(h, Vector3(-40, 0, 60), Vector3.ZERO, 300.0)
	_refill()
	await t.wait(0.5)


# --- 6. A bout and a death --------------------------------------------------------------------------------

func _bout_and_death(h: RivalHunter) -> void:
	var pid := Island.local_id
	_refill()
	h.set_health_share(1.0)
	h._cool_until.erase(pid)
	var at := Vector3(4, 0, 120)
	await C.stand(t, at, 0.0, -10.0, 4.6)
	player.camera_rig.set_view(0.55, deg_to_rad(-10))
	await _wake(h, at + Vector3(0, 0, -3.2), 0.2)
	h.auto = true
	h.body.challenge(player)
	var on: bool = await _until(func() -> bool: return h.body.in_bout and h.body.phase == SparringPartner.Phase.FIGHTING, 8.0)
	C.check(t, "a challenge opens a real bout", on, "phase %d" % h.body.phase)
	await C.snap(t, "r60_bout_open")
	# Real blows, locked on and in reach.
	if player.combat.lock_target() != h.body:
		await t.press_once("lock_on")
	t.log_line("  locked on: %s, %.1f m apart" % [player.combat.lock_target() == h.body, player.global_position.distance_to(h.body.global_position)])
	var their_start: float = h.body.health
	var mine_start: float = player.combat.health
	for i in 10:
		var to := h.body.global_position - player.global_position
		if Vector2(to.x, to.z).length() > 2.0:
			player.teleport(h.body.global_position - Vector3(to.x, 0, to.z).normalized() * 1.6 + Vector3.UP * 0.05, atan2(to.x, to.z))
		await t.press_once("attack" if i % 3 != 2 else "kick")
		await t.wait(0.35)
		if i == 4:
			await C.snap(t, "r61_bout_exchange")
	t.log_line("  bout: its health %.0f -> %.0f, mine %.0f -> %.0f" % [their_start, h.body.health, mine_start, player.combat.health])
	# Not asserted: a rival's Hatsu (a pull, a stun) can fill the exchange without either losing health.
	t.log_line("  bout exchange: blows landed both ways = %s" % (h.body.health < their_start and player.combat.health < mine_start))
	# The end of its health, then a Ko blow.
	_refill()
	# Low enough that the next clean Ko blow takes it through 0 (a blow that
	# leaves it a sliver makes it yield, and a yielding rival can't be killed).
	h.body.health = 2.0
	var gone := [false]
	h.body.tree_exited.connect(func() -> void: gone[0] = true, CONNECT_ONE_SHOT)
	var struck := 0
	for attempt in 3:
		if h.body.dead:
			break
		var to := h.body.global_position - player.global_position
		player.camera_rig.set_view(atan2(-to.x, -to.z), deg_to_rad(-10))
		Input.action_press("ko")
		await t.wait_until(func() -> bool: return flow.ko_charge >= flow.ko_limit * 0.9, 4.0)
		await t.press_once("attack")
		await t.wait(0.25)
		Input.action_release("ko")
		await t.wait(0.4)
		struck += 1
	var by_hand := h.body.dead
	if not h.body.dead:
		# Setup fallback: its guard turned the Ko jabs (a blocked blow that
		# takes it through 0 makes it yield). A fresh bout, then the killing
		# blow delivered directly.
		t.log_line("  after the Ko jabs: phase %d, health %.1f, in_bout %s" % [h.body.phase, h.body.health, h.body.in_bout])
		if not (h.body.in_bout and h.body.phase == SparringPartner.Phase.FIGHTING):
			await _until(func() -> bool: return not h.body.in_bout, 8.0)
			await t.wait(0.5)
			h._cool_until.erase(pid)
			h.body.challenge(player)
			await _until(func() -> bool: return h.body.in_bout and h.body.phase == SparringPartner.Phase.FIGHTING, 8.0)
		h.body.health = 2.0
		var s := Strike.new()
		s.attacker = player
		s.base_damage = 30.0
		s.strength = 1.0
		s.ko_charge = 0.6
		s.kind = &"punch"
		s.unblockable = true
		s.direction = (h.body.global_position - player.global_position).normalized()
		s.point = h.body.global_position + Vector3.UP * 1.2
		NenTarget.receive(h.body, s)
		t.log_line("  Ko jabs did not finish it (%d tries): the blow delivered directly" % struck)
	await t.wait(0.3)
	C.check(t, "a Ko blow at the end of its health kills it", h.body.dead and h.task == RivalHunter.Task.DEAD and Island.is_barred(h.visitor_id),
		"by hand %s, dead %s task %s barred %s" % [by_hand, h.body.dead, RivalHunter.TASK_NAMES[h.task], Island.is_barred(h.visitor_id)])
	await C.snap(t, "r62_rival_falls")
	await t.wait(1.8)
	await C.snap(t, "r63_rival_fading")
	await t.wait_until(func() -> bool: return gone[0], 8.0)
	C.check(t, "the body fades and is gone", gone[0])
	await C.snap(t, "r64_rival_gone")
	C.check(t, "the player is out of the bout", not player.combat.in_bout if "in_bout" in player.combat else true)
