extends RefCounted
## Fudajima playtest, the interface: the HUD strip, toasts, the case panel,
## every working's chooser and result, the win banner, the death card and
## the trip home, played with real input events.
##
##  1. The strip: the register count and ticks, loose slips with timers
##     (fresh, warning under 30 s, pulsing under 10 s), toasts; a tap of the
##     case key pockets the slip nearest to dissolving; a dissolve toast.
##  2. The case (hold I): the pockets page, the register page with "found"
##     lines, Esc closes it (Settings stays shut), the game pauses and
##     resumes.
##  3. Workings, each through the chooser: ferry (visited places), recall,
##     trace (edge arrow, then the marker), glance (card), census (card),
##     latch, mirror, lift on a rival held close by; a disabled row when
##     nobody is in reach.
##  4. Sizes: Retina (window doubled, UI scale 2) and 1280×720, the panel
##     inside the screen, the strip clear of the other HUD.
##  5. The win: the register forced whole, the banner; Esc stays.
##  6. Death: a lethal Ko blow at 0 health after the grace, the card, the
##     return to the valley, the ferryman's "died" line, the barred line
##     and the fresh island he offers.
##
## Run (windowed; island saves go to the out dir):
##   godot --path . -- --autotest=$(mktemp -d) --suite=island_ui

var C = load("res://scripts/debug/suites/island_common.gd")
var t
var player: Player
var hud: IslandHud
var panel: IslandCasePanel
var _results: Array = []


func run(t_) -> void:
	t = t_
	await C.ensure_island(t)
	player = t.player
	hud = C.hud(t)
	panel = hud.panel
	C.set_hour(12.5)
	C.end_grace("you")
	Island.working_used.connect(func(user: String, slip: StringName, target: String, result: Dictionary) -> void:
		if user == Island.local_id or str(result.get("by", "")) == Island.local_id:
			_results.append({"slip": slip, "target": target, "result": result}))
	_freeze_rivals()
	await C.stand(t, Vector3(4, 0, 118), 0.3, -10.0, 4.2)
	await t.wait(0.5)
	await _strip()
	await _case_panel()
	await _workings()
	await _sizes()
	await _win()
	await _death()


## Setup: the rivals stand still while the interface is read (a ruthless
## one would otherwise turn on the player mid-check; island_rivals covers
## that). Each is placed out of the way where it stands.
func _freeze_rivals() -> void:
	var rs: RivalSpawner = C.rival_spawner(t)
	if rs == null:
		return
	for h: RivalHunter in rs.hunters:
		if is_instance_valid(h) and h.alive():
			h.auto = false
			if h.body and h.near:
				h.body.halt()


func _case() -> SlipCase:
	return C.local_case()


## Pockets every loose slip (a known start).
func _pocket_all() -> void:
	var c := _case()
	while not c.loose.is_empty() and c.free_pockets() > 0:
		if not Island.request_pocket("you", 0):
			break


# --- 1. The strip ------------------------------------------------------------------------------

func _strip() -> void:
	_pocket_all()
	await t.wait(0.4)
	await C.snap(t, "u01_strip_plain")
	var c := _case()
	var granted: Array[StringName] = []
	for id: StringName in [&"lantern_moth", &"salt_needle", &"ember_seed", &"knotted_road"]:
		if C.grant(id):
			granted.append(id)
	await t.wait(0.6)
	C.check(t, "strip: loose slips listed, toasts shown", c.loose.size() >= 3 and hud.toasts().size() >= 3,
		"%d loose, %d toasts" % [c.loose.size(), hud.toasts().size()])
	# Timers: one in warning (< 30 s), one pulsing (< 10 s).
	c.loose[0].left = 24.0
	c.loose[1].left = 7.0
	await t.wait(0.3)
	await C.snap(t, "u02_strip_loose_timers_toasts")
	await t.wait(0.25)
	await C.snap(t, "u02b_strip_pulse_phase")
	# A tap pockets the one nearest to dissolving.
	var loose_before := c.loose.size()
	var pocketed_before := c.pocketed_ids().size()
	var nearest: StringName = c.loose[1].id
	await C.tap(t, &"island_case")
	await t.wait(0.4)
	C.check(t, "tap: the slip nearest to dissolving is pocketed", c.loose.size() == loose_before - 1 and c.pocketed_ids().size() == pocketed_before + 1
		and nearest in c.pocketed_ids(), "%s; loose %d->%d" % [nearest, loose_before, c.loose.size()])
	C.check(t, "tap: the panel stays shut", not panel.is_open())
	await C.snap(t, "u03_tap_pocketed")
	# A dissolve.
	var gone: StringName = c.loose[0].id
	var copies := int(C.state().copies_out.get(gone, 0))
	c.loose[0].left = 0.6
	await t.wait(1.2)
	C.check(t, "dissolve: the loose slip goes and frees its copy", int(C.state().copies_out.get(gone, 0)) == copies - 1
		and hud.toasts().any(func(x: Dictionary) -> bool: return x.title == "Dissolved"), "%s copies %d->%d" % [gone, copies, int(C.state().copies_out.get(gone, 0))])
	await C.snap(t, "u04_dissolved_toast")
	await t.wait(3.0)


# --- 2. The case panel ---------------------------------------------------------------------------

func _case_panel() -> void:
	await C.hold(t, &"island_case", 0.5)
	await t.wait(0.4)
	C.check(t, "hold: the case opens and the game pauses", panel.is_open() and t.get_tree().paused, "page %d" % panel.page)
	await C.snap(t, "u05_case_pockets")
	# Move the cursor with the keys, onto a pocketed slip.
	await C.tap(t, &"ui_up")
	await t.wait(0.2)
	await C.snap(t, "u05b_case_cursor_moved")
	await C.key(t, KEY_E)
	await t.wait(0.4)
	C.check(t, "E turns to the register page", panel.page == IslandCasePanel.Page.REGISTER)
	var seen := 0
	for id in SlipCatalog.register():
		seen += 1 if IslandGuide.is_seen(id) else 0
	t.log_line("  register: %d found lines known" % seen)
	await C.snap(t, "u06_case_register")
	await C.tap(t, &"ui_right")
	await C.tap(t, &"ui_down")
	await t.wait(0.2)
	await C.snap(t, "u06b_case_register_cursor")
	await C.key(t, KEY_Q)
	await t.wait(0.3)
	C.check(t, "Q turns back to the pockets", panel.page == IslandCasePanel.Page.POCKETS)
	await C.key(t, KEY_ESCAPE)
	await t.wait(0.5)
	var menu: Node = t.get_node(^"/root/SettingsMenu")
	C.check(t, "Esc closes the case, not opening Settings", not panel.is_open() and not menu.is_open(), "settings open=%s" % menu.is_open())
	C.check(t, "the game resumes", not t.get_tree().paused)
	if menu.is_open():
		menu.close()
	await C.snap(t, "u07_case_closed_by_esc")
	# With nothing loose, a tap opens the case.
	_pocket_all()
	await C.tap(t, &"island_case")
	await t.wait(0.4)
	C.check(t, "a tap with nothing loose opens the case", panel.is_open())
	await C.tap(t, &"island_case")
	await t.wait(0.4)
	C.check(t, "the case key closes it", not panel.is_open())


# --- 3. Workings -----------------------------------------------------------------------------------

## A rival standing still near `at` for the UI checks (setup: its brain is
## paused while it stands, so it doesn't walk off or challenge).
func _hold_rival(h: RivalHunter, at: Vector3) -> void:
	h.auto = true
	C.summon_rival(h, at, player.global_position, 300.0)
	await t.wait(0.8)
	h.auto = false
	if h.body and h.near:
		h.body.halt()
	C.end_grace(h.visitor_id)


func _open_on(id: StringName) -> bool:
	if not panel.is_open():
		await C.hold(t, &"island_case", 0.5)
		await t.wait(0.3)
	var i: int = C.pocket_index(id)
	if i < 0:
		return false
	panel._cursor = i
	await t.wait(0.1)
	await C.tap(t, &"ui_accept")
	await t.wait(0.3)
	return panel._choosing == id


## Picks chooser row `row` (by ui_down presses) and confirms it.
func _choose(row: int) -> Dictionary:
	var n := _results.size()
	for i in row:
		await C.tap(t, &"ui_down")
	await C.tap(t, &"ui_accept")
	await t.wait(0.15)
	return _results[n].result if _results.size() > n else {}


func _row_of(label: String) -> int:
	for i in panel._choices.size():
		if label in str(panel._choices[i].get("label", "")):
			return i
	return -1


func _workings() -> void:
	_pocket_all()
	for id: StringName in [&"ferry_fold", &"homeward_tide", &"red_thread", &"paper_eye", &"island_tally", &"iron_clasp", &"turning_water", &"light_fingers"]:
		if not C.grant_pocketed(id):
			t.log_line("  could not grant %s (copies %d)" % [id, int(C.state().copies_out.get(id, 0))])
	await t.wait(0.3)
	var rs: RivalSpawner = C.rival_spawner(t)
	var hunters: Array = rs.hunters.filter(func(h: RivalHunter) -> bool: return is_instance_valid(h) and h.alive())
	C.check(t, "rivals are on the island for the workings", hunters.size() >= 2, "%d" % hunters.size())

	# A glance with nobody in reach: the row is disabled.
	await C.stand(t, Vector3(0, 0, 60), 0.0, -10.0, 4.2)
	for h: RivalHunter in hunters:
		if h.position_now().distance_to(player.global_position) < 25.0:
			C.summon_rival(h, Vector3(-30, 0, 20), Vector3.ZERO, 5.0)
	await t.wait(0.3)
	if await _open_on(&"paper_eye"):
		C.check(t, "glance: nobody in reach shows a disabled row", panel._choices.size() == 1 and not panel._choices[0].enabled, str(panel._choices[0].label))
		await C.snap(t, "u10_glance_nobody_in_reach")
		await C.tap(t, &"ui_cancel")
		await C.tap(t, &"ui_cancel")
		await t.wait(0.3)

	# Ferry: to the market (walked there first, as a player would have).
	Island.request_visit("you", &"market")
	await C.stand(t, Vector3(0, 0, 160), 0.0, -10.0, 4.2)
	await t.wait(0.3)
	if await _open_on(&"ferry_fold"):
		await C.snap(t, "u11_ferry_chooser")
		var row := _row_of("Market")
		if row < 0:
			row = 0
		var res := await _choose(row)
		await t.wait(0.05)
		await C.snap(t, "u12_ferry_wash")
		var at := IslandLayout.place_point(&"market")
		C.check(t, "ferry: carried to the market", res.get("ok", false) and Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length() < 3.0,
			"%s at %s" % [res, player.global_position])
		await t.wait(1.2)
		await C.snap(t, "u13_ferry_arrived")
	# Recall: home to the pier.
	if await _open_on(&"homeward_tide"):
		await C.snap(t, "u14_recall_chooser")
		var res := await _choose(0)
		await t.wait(0.2)
		await C.snap(t, "u15_recall_wash")
		var pier := IslandLayout.place_point(&"pier")
		C.check(t, "recall: back at the pier", res.get("ok", false) and Vector2(player.global_position.x - pier.x, player.global_position.z - pier.z).length() < 3.0,
			"at %s" % player.global_position)
		await t.wait(1.0)
	await C.stand(t, Vector3(4, 0, 118), 0.3, -10.0, 4.2)
	await t.wait(0.3)
	# Trace: the far rival; first looking away (the edge arrow), then toward it.
	var far: RivalHunter = hunters[1]
	C.summon_rival(far, Vector3(30, 0, 60), player.global_position, 5.0)
	await t.wait(0.2)
	if await _open_on(&"red_thread"):
		await C.snap(t, "u16_trace_chooser")
		var row := _row_of(Island.state.visitors[far.visitor_id].name)
		var res := await _choose(maxi(row, 0))
		C.check(t, "trace: the marker starts", res.get("ok", false) and not hud._trace.is_empty(), str(res.get("on", "")))
		var to_far := far.position_now() - player.global_position
		player.camera_rig.set_view(atan2(to_far.x, to_far.z), deg_to_rad(-10))
		await t.wait(0.5)
		await C.snap(t, "u17_trace_edge_arrow")
		player.camera_rig.set_view(atan2(-to_far.x, -to_far.z), deg_to_rad(-6))
		await t.wait(0.5)
		await C.snap(t, "u18_trace_marker_on_screen")
	# Glance and lift on a rival held close by.
	var near: RivalHunter = hunters[0]
	await _hold_rival(near, player.global_position + Vector3(2.5, 0, -3.0))
	for id: StringName in [&"lantern_moth", &"rain_ledger", &"crows_wage"]:
		C.grant_pocketed(id, near.visitor_id)
	await t.wait(0.3)
	var near_name: String = Island.state.visitors[near.visitor_id].name
	if await _open_on(&"paper_eye"):
		await C.snap(t, "u19_glance_chooser")
		var res := await _choose(maxi(_row_of(near_name), 0))
		await t.wait(0.6)
		C.check(t, "glance: the card reads their pockets", res.get("ok", false) and hud.card().get("kind", &"") == &"glance",
			"%s" % res.get("slips", {}))
		await C.snap(t, "u20_glance_card")
	if await _open_on(&"island_tally"):
		await C.snap(t, "u21_census_chooser")
		var res := await _choose(0)
		await t.wait(0.6)
		C.check(t, "census: the tally card", res.get("ok", false) and hud.card().get("kind", &"") == &"census", "%d slips" % (res.get("slips", {}) as Dictionary).size())
		await C.snap(t, "u22_census_card")
	if await _open_on(&"iron_clasp"):
		var res := await _choose(0)
		await t.wait(0.5)
		C.check(t, "latch: the case clasps", res.get("ok", false) and hud.toasts().any(func(x: Dictionary) -> bool: return x.title == "Case clasped"))
		await C.snap(t, "u23_latch_toast")
	if await _open_on(&"turning_water"):
		var res := await _choose(0)
		await t.wait(0.5)
		C.check(t, "mirror: armed", res.get("ok", false) and hud.toasts().any(func(x: Dictionary) -> bool: return x.title == "Turning Water"))
		await C.snap(t, "u24_mirror_toast")
	var their_before: int = C.state().case_of(near.visitor_id).pocketed_ids().size()
	if await _open_on(&"light_fingers"):
		await C.snap(t, "u25_lift_chooser")
		var res := await _choose(maxi(_row_of(near_name), 0))
		await t.wait(0.6)
		C.check(t, "lift: a pocketed slip comes over", res.get("ok", false) and res.has("taken")
			and C.state().case_of(near.visitor_id).pocketed_ids().size() == their_before - 1, "%s" % res)
		await C.snap(t, "u26_lift_toast")
	if panel.is_open():
		panel.close()
	near.auto = true
	await t.wait(0.5)


# --- 4. Sizes ----------------------------------------------------------------------------------------

func _sheet_inside() -> bool:
	var view: Vector2 = panel._sheet.get_viewport_rect().size
	var r := Rect2(panel._sheet.position, IslandCasePanel.BASE * panel._sheet.scale)
	t.log_line("  panel %s in view %s (scale %.2f), hud scale %.2f" % [r, view, panel._sheet.scale.x, hud._scale])
	return Rect2(Vector2.ZERO, view).grow(1.0).encloses(r)


func _sizes() -> void:
	await C.stand(t, Vector3(4, 0, 118), 0.3, -10.0, 4.2)
	for id: StringName in [&"salt_needle", &"ember_seed"]:
		C.grant(id)
	var root: Window = t.get_tree().root
	var before := DisplayServer.window_get_size()
	# Retina: the window at twice its pixels and the UI scaled by 2.
	DisplayServer.window_set_size(before * 2)
	root.content_scale_factor = 2.0
	await t.wait(0.6)
	t.log_line("  retina window=%s visible=%s" % [DisplayServer.window_get_size(), root.get_visible_rect().size])
	await C.snap(t, "u30_retina_hud")
	await C.hold(t, &"island_case", 0.5)
	await t.wait(0.5)
	C.check(t, "retina: the case sheet fits the screen", _sheet_inside())
	await C.snap(t, "u31_retina_case")
	await C.key(t, KEY_E)
	await t.wait(0.3)
	await C.snap(t, "u32_retina_register")
	await C.key(t, KEY_ESCAPE)
	await t.wait(0.4)
	root.content_scale_factor = 1.0
	# 1280×720.
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await t.wait(0.6)
	t.log_line("  small window=%s visible=%s" % [DisplayServer.window_get_size(), root.get_visible_rect().size])
	await C.snap(t, "u33_1280_hud")
	await C.hold(t, &"island_case", 0.5)
	await t.wait(0.5)
	C.check(t, "1280x720: the case sheet fits the screen", _sheet_inside())
	await C.snap(t, "u34_1280_case")
	await C.key(t, KEY_ESCAPE)
	await t.wait(0.3)
	DisplayServer.window_set_size(before)
	await t.wait(0.6)


# --- 5. The win ---------------------------------------------------------------------------------------

func _win() -> void:
	var st: IslandState = C.state()
	var missing: Array = _case().register_progress().missing
	var refused: Array = []
	for id: StringName in missing:
		_pocket_all()
		if not C.grant_pocketed(id):
			refused.append(id)
	_pocket_all()
	await t.wait(0.3)
	if st.winner == "":
		# Setup: a copy held elsewhere kept the register from closing; the
		# state is told the player won (the banner is what is checked here).
		t.log_line("  register refused %s (held elsewhere): forcing the win" % [refused])
		st.winner = "you"
		st.island_won.emit("you")
	await t.wait(1.2)
	C.check(t, "win: the banner is up and the game paused", not hud._win.is_empty() and hud._win.mine and t.get_tree().paused, "winner %s" % st.winner)
	await C.snap(t, "u40_win_banner")
	await C.tap(t, &"ui_cancel")
	await t.wait(0.5)
	C.check(t, "win: Esc stays on the island", Island.active and not t.get_tree().paused and not hud._win.get("modal", true))
	await C.snap(t, "u41_win_stayed")
	await t.wait(1.0)


# --- 6. Death -----------------------------------------------------------------------------------------

func _death() -> void:
	var old_id := Island.current_island_id()
	C.end_grace("you")
	await C.stand(t, Vector3(4, 0, 118), 0.3, -10.0, 4.2)
	await t.wait(0.3)
	# A lethal blow: a clean Ko hit at the end of the player's health.
	player.combat.health = 1.0
	var by: Node3D = null
	for h: RivalHunter in C.rival_spawner(t).hunters:
		if is_instance_valid(h) and h.body:
			by = h.body
	var strike := Strike.new()
	strike.attacker = by
	strike.base_damage = 30.0
	strike.attacker_density = 1.4
	strike.strength = 1.0
	strike.ko_charge = 0.8
	strike.direction = Vector3(0, 0.1, -1).normalized()
	strike.point = player.global_position + Vector3.UP * 1.2
	strike.impulse = 120.0
	strike.kind = &"punch"
	var result := NenTarget.receive(player, strike)
	t.log_line("  lethal blow: %s" % ("%.1f dmg blocked=%s" % [result.damage, result.blocked] if result else "-"))
	await t.wait(1.6)
	C.check(t, "death: barred, the card is up", Island.is_barred("you") and not hud._death.is_empty())
	await C.snap(t, "u50_death_card")
	var took: float = await C.wait_scene(t, "Sandbox", 15.0)
	C.check(t, "death: home to the valley after the beat", took >= 0.0 and Island.last_outcome == IslandRules.Outcome.DIED, Island.last_reason)
	var vp := t.get_tree().get_first_node_in_group(&"valley_pier") as ValleyPier
	if vp == null:
		C.check(t, "the valley has a landing stage", false)
		return
	await t.wait_until(func() -> bool: return is_instance_valid(vp.ferryman) and vp.ferryman.is_speaking(), 6.0)
	await t.wait(0.4)
	C.check(t, "death: the ferryman meets you with the 'died' line", vp.ferryman.is_speaking() and vp.ferryman._voice.text in ValleyPier.LINES[&"died"],
		vp.ferryman._voice.text)
	await C.snap(t, "u51_valley_after_death")
	await C.ensure_free_training(t)
	var at := ValleyPier.arrival().origin
	var to_f := vp.ferryman.global_position - at
	t.player.teleport(at + Vector3.UP * 0.05, ValleyPier.arrival().basis.get_euler().y)
	t.player.camera_rig.set_view(atan2(-to_f.x, -to_f.z) + 0.5, deg_to_rad(-10))
	t.player.camera_rig.distance = 4.0
	await t.wait(1.0)
	t.log_line("  ferryman prompt before asking: %s" % vp.ferryman.prompt)
	await C.tap(t, &"interact")
	await t.wait(0.6)
	C.check(t, "barred: he says the island won't open and offers a new one", vp._barred_offer and vp.ferryman.prompt == "take the new island",
		vp.ferryman._voice.text)
	await C.snap(t, "u52_barred_line")
	await C.tap(t, &"interact")
	var took2: float = await C.wait_scene(t, "Island", 60.0)
	await C.wait_spawned(t)
	C.check(t, "a fresh island: new id, not barred", took2 >= 0.0 and Island.current_island_id() != old_id and not Island.is_barred("you"),
		"%s -> %s" % [old_id, Island.current_island_id()])
	await t.wait(2.0)
	await C.snap(t, "u53_fresh_island")
