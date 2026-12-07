extends SceneTree
## Unit tests for the island's AI rival hunters (scripts/island/rivals/):
## spawn ids and determinism per island seed (barred ids replaced), the
## planner's choice of place given missing slips, skills and danger, a
## rival taking from a fake slip source with the right technique (and not
## without it), pocketing (and a greedy one's delay), yield against death
## (the rule, the island's reports, and a real body killed by a hard clean
## blow), arrival grace, off-screen fights, workings, the pace (a simulated
## uninterrupted hunt finishes in roughly an hour to an hour and a half),
## every temperament's voice, and the hostile side: the ambush decision table
## per temperament with its gates, the chase and giving up, and a real body
## that tells, closes in and opens a bout without a bow, lets a runaway go,
## and lifts from a beaten visitor. Run headless:
##   godot --headless --path . -s tests/test_island_rivals.gd
## Exits with code 1 if any check fails.
##
## A -s script compiles before the autoloads exist, so the classes that
## name them (the hunter, its body, the spawner, the session) are loaded at
## run time and used untyped.

const DT := 1.0 / 60.0

var _failures := 0
var _checks := 0
var _world: Node3D
var _hunter_script: GDScript
var _spawner_script: GDScript
var _body_script: GDScript
var _session_script: GDScript
var _fake_source: GDScript
var _task := {}

const FAKE_SOURCE := """
extends Node3D
## A stand-in SlipSource: hidden wants Gyo, felt En, sealed Ko, trial Ren,
## the rest only some Nen. Records what it was offered.
var slip_id: StringName = &\"\"
var source: StringName = &\"hidden\"
var place: StringName = &\"\"
var island = null
var offered: Array = []
var taken_by := \"\"
func _ready() -> void:
	add_to_group(&\"slip_source\")
func available() -> bool:
	return slip_id != &\"\"
func can_take(skills: Dictionary) -> bool:
	offered.append(skills.duplicate())
	if not available():
		return false
	match source:
		&\"hidden\": return bool(skills.get(\"gyo\", false))
		&\"felt\": return bool(skills.get(\"en\", false))
		&\"sealed\": return bool(skills.get(\"ko\", false))
		&\"trial\": return bool(skills.get(\"ren\", false))
	return float(skills.get(\"power\", 0.0)) >= 0.3
func take(visitor: String, skills: Dictionary) -> bool:
	if not can_take(skills):
		return false
	if not island.request_grant(visitor, slip_id, source):
		return false
	taken_by = visitor
	slip_id = &\"\"
	return true
"""


func _initialize() -> void:
	await process_frame
	root.get_node("Settings").autotest = true
	_world = Node3D.new()
	_world.name = "World"
	root.add_child(_world)
	current_scene = _world
	_hunter_script = load("res://scripts/island/rivals/rival_hunter.gd")
	_spawner_script = load("res://scripts/island/rivals/rival_spawner.gd")
	_body_script = load("res://scripts/island/rivals/rival_body.gd")
	_session_script = load("res://scripts/island/island_session.gd")
	_task = _hunter_script.get_script_constant_map()["Task"]
	_fake_source = GDScript.new()
	_fake_source.source_code = FAKE_SOURCE
	_fake_source.reload()
	_test_identity_determinism()
	_test_spawn_ids()
	_test_spawn_skips_barred()
	_test_landing_framing()
	_test_planner()
	_test_take_with_right_skills()
	_test_pocketing()
	_test_stakes_rule()
	_test_yield_and_death_reports()
	_test_grace()
	_test_offscreen_fight()
	_test_workings()
	_test_pace()
	_test_lines()
	_test_ambush_table()
	_test_ambush_context()
	_test_ambush_announced_once()
	_test_player_yield_mercy()
	await _test_real_body()
	await _test_real_rival_bout()
	await _test_yield_mercy()
	await _test_one_blow_one_verdict()
	await _test_real_beast()
	_test_real_sources()
	await _test_real_ambush()
	await _test_real_ambush_lift()
	await _test_real_ambush_run()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	_world.queue_free()
	await process_frame
	await process_frame
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s  %s%s" % ["ok   " if ok else "FAIL ", label, "" if ok else "  (%s)" % detail])


## A session node (not the autoload) on a fresh island; no scene changes,
## no saves (autotest on the default folder).
func _session(seed_ := 1234) -> Node:
	var s: Node = _session_script.new()
	s.name = "TestIsland%d" % seed_
	s.change_scenes = false
	_world.add_child(s)
	s._bind(IslandState.create("test_%d" % seed_, seed_))
	s.active = true
	return s


func _clear_world() -> void:
	for child in _world.get_children():
		child.free()


## A body-less hunter for `id` on `session`, arrived, at `at`.
func _hunter(session: Node, id: RivalIdentity, at: Vector3) -> Node:
	session.request_arrive(id.visitor_id, id.island_name)
	var h: Node = _hunter_script.new()
	h.auto = false
	h.setup(session, id, at, null)
	_world.add_child(h)
	return h


func _source(session: Node, place: StringName, kind: StringName, slip: StringName, at: Vector3) -> Node3D:
	var s: Node3D = _fake_source.new()
	s.place = place
	s.source = kind
	s.slip_id = slip
	s.island = session
	_world.add_child(s)
	s.global_position = at
	return s


func _register_of(kind: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for id in SlipCatalog.register():
		if SlipCatalog.entry(id).source == kind:
			out.append(id)
	return out


# --- Identity and spawning ---------------------------------------------------------------

func _test_identity_determinism() -> void:
	var a := RivalIdentity.make(777, 0, 1)
	var b := RivalIdentity.make(777, 0, 1)
	_check("same island and index, same hunter", a.given == b.given and a.hunt == b.hunt and a.level == b.level
		and a.nen_type == b.nen_type and a.move_names() == b.move_names(), "%s / %s" % [a.island_name, b.island_name])
	var hunts := {}
	var names := {}
	for i in 3:
		var id := RivalIdentity.make(777, i, 1, names.keys())
		hunts[id.hunt] = true
		names[id.given] = true
		_check("rival %d id" % i, id.visitor_id == "rival:%d" % i, id.visitor_id)
		_check("rival %d fights, has a Hatsu that validates" % i, id.fights and id.design != null
			and id.design.validate(id.nen_type).is_empty())
		_check("rival %d tier near the player's" % i, absi(id.level - 1) <= 1 and id.level <= OpponentTier.Level.ADEPT)
		_check("rival %d has an original name" % i, WandererIdentity.allowed_name(id.given), id.given)
	_check("three different temperaments", hunts.size() == 3, str(hunts.keys()))
	_check("three different names", names.size() == 3, str(names.keys()))
	var c := RivalIdentity.make(778, 0, 1)
	_check("another island, another hunter", c.given != a.given or c.hunt != a.hunt)
	var novice := RivalIdentity.make(777, 0, 0)
	_check("tier follows the player (novice player -> novice..steady)", novice.level <= OpponentTier.Level.STEADY)
	_check("a novice can't break seals or spread En", not RivalIdentity.techniques_for(0).ko and not RivalIdentity.techniques_for(0).en)
	_check("seeds are stable", RivalIdentity.seed_for(42, 1) == RivalIdentity.seed_for(42, 1) and RivalIdentity.seed_for(42, 1) != RivalIdentity.seed_for(42, 2))


func _test_spawn_ids() -> void:
	_clear_world()
	var names := []
	for run in 2:
		var session := _session(4242)
		var sp: Node3D = _spawner_script.new()
		sp.island = session
		sp.with_bodies = false
		sp.player_level = 1
		_world.add_child(sp)
		var ids := []
		var got := []
		for h in sp.hunters:
			ids.append(h.visitor_id)
			got.append("%s/%d/%d" % [h.identity.given, h.identity.hunt, h.identity.level])
		_check("run %d: three rivals rival:0..2" % run, ids == ["rival:0", "rival:1", "rival:2"], str(ids))
		_check("run %d: all arrived on the island" % run, session.state.is_present("rival:0") and session.state.is_present("rival:2"))
		names.append(got)
		_clear_world()
	_check("the same island seed lands the same rivals", names[0] == names[1], str(names))


func _test_spawn_skips_barred() -> void:
	_clear_world()
	var session := _session(99)
	session.state.arrive("rival:1", "x")
	session.state.clock = 100.0
	session.state.died("rival:1")
	var sp: Node3D = _spawner_script.new()
	sp.island = session
	sp.with_bodies = false
	sp.player_level = 1
	_world.add_child(sp)
	var ids := []
	for h in sp.hunters:
		ids.append(h.visitor_id)
	_check("a dead rival's id is skipped and a newcomer lands", ids == ["rival:0", "rival:2", "rival:3"], str(ids))
	_clear_world()
	# A resumed island: rival:0 was here, holds a pocketed slip, starts at a place it visited.
	var s2 := _session(100)
	s2.state.arrive("rival:0", "x")
	s2.state.visit("rival:0", &"marsh")
	var slip: StringName = SlipCatalog.register()[0]
	s2.state.grant("rival:0", slip, &"test")
	s2.state.pocket("rival:0", 0)
	s2.state.leave("rival:0")
	var sp2: Node3D = _spawner_script.new()
	sp2.island = s2
	sp2.with_bodies = false
	sp2.player_level = 1
	_world.add_child(sp2)
	var h0: Node = sp2.hunters[0]
	_check("a survivor comes back with its kept case", h0.visitor_id == "rival:0" and s2.state.case_of("rival:0").count(slip, true) == 1)
	_check("a survivor starts where it had been", RivalHunter_flat(h0.sim_pos, IslandLayout.place_point(&"marsh")) < 30.0, str(h0.sim_pos))
	_clear_world()


## A fresh landing: the rivals step off ahead of and beside the player (who
## lands at ARRIVAL facing the town, -z, the camera behind at +z), never on
## the camera's line to the player, and still one after another.
func _test_landing_framing() -> void:
	_clear_world()
	var me := IslandLayout.ARRIVAL
	var forward := Vector3(0, 0, -1) # Facing PI, as IslandWorld places the player.
	var points: Array[Vector3] = []
	for order in 3:
		var at: Vector3 = _spawner_script.landing_point(order)
		points.append(at)
		_check("landing %d is walkable deck or quay at deck height" % order, IslandLayout.is_walkable(at.x, at.z)
			and absf(at.y - IslandLayout.PIER_Y) < 0.3, str(at))
		_check("landing %d is ahead of the player, not behind" % order, (at - me).dot(forward) > 1.0, str(at - me))
		var clear := INF
		for dist in [3.0, 4.4, 6.0, 8.0]:
			for side in [-0.6, 0.0, 0.6]: # The camera a little to either side, too.
				var cam: Vector3 = me - forward * float(dist) + Vector3(float(side), 0, 0)
				clear = minf(clear, _seg_dist(Vector2(at.x, at.z), Vector2(cam.x, cam.z), Vector2(me.x, me.z)))
		_check("landing %d is off the camera's line to the player" % order, clear > 1.0, "%.2f m" % clear)
	var apart := INF
	for i in 3:
		for j in range(i + 1, 3):
			apart = minf(apart, _flat_d(points[i], points[j]))
	_check("the landings don't overlap", apart > 1.0, "%.2f m" % apart)
	var session := _session(4343)
	var sp: Node3D = _spawner_script.new()
	sp.island = session
	sp.with_bodies = false
	sp.player_level = 1
	_world.add_child(sp)
	var at_spots := true
	var lefts := []
	for i in sp.hunters.size():
		var h: Node = sp.hunters[i]
		at_spots = at_spots and _flat_d(h.sim_pos, points[i]) < 0.01
		lefts.append(snappedf(h.task_left, 0.1))
	_check("a fresh island lands its rivals on those spots", at_spots and sp.hunters.size() == 3)
	_check("...and they still step off one after another", lefts.size() == 3 and lefts[0] < lefts[1] and lefts[1] < lefts[2], str(lefts))
	_clear_world()


## Distance from `p` to the segment a..b.
static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func TASK_NAME(h: Node) -> String:
	return str(h.TASK_NAMES[h.task])


static func RivalHunter_flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- The planner ---------------------------------------------------------------------------

func _test_planner() -> void:
	var id := RivalIdentity.make(5, 0, 1)
	var brain := RivalBrain.for_identity(id)
	brain.can = RivalIdentity.techniques_for(OpponentTier.Level.NOVICE)
	var reg := SlipCatalog.register()
	var want: StringName = reg[0]
	var other: StringName = reg[1]
	var ctx := {"at": IslandLayout.place_point(&"meadow"), "missing": [want, other], "missing_kinds": {&"hidden": 1, &"sealed": 1},
		"sources": [{"place": &"watchtower", "source": &"hidden", "slip": want, "available": true},
			{"place": &"marsh", "source": &"sealed", "slip": other, "available": true}],
		"hour": 12.0, "health": 1.0, "visited": []}
	_check("goes where a missing slip waits under Gyo (no Ko for the seal)", brain.choose_place(ctx) == &"watchtower", str(brain.last_scores))
	brain.can = RivalIdentity.techniques_for(OpponentTier.Level.STEADY)
	ctx.sources = [{"place": &"marsh", "source": &"sealed", "slip": other, "available": true},
		{"place": &"watchtower", "source": &"hidden", "slip": &"", "available": false}]
	_check("with Ko, the sealed missing slip wins over an empty source", brain.choose_place(ctx) == &"marsh", str(brain.last_scores))
	ctx.sources = [{"place": &"forest_shrine", "source": &"hidden", "slip": want, "available": true},
		{"place": &"watchtower", "source": &"hidden", "slip": want, "available": true}]
	ctx.at = Vector3(50, 0, -50)
	var cautious := RivalBrain.new(9)
	cautious.weights = RivalIdentity.WEIGHTS[RivalIdentity.Hunt.CAUTIOUS].duplicate()
	cautious.hunt = RivalIdentity.Hunt.CAUTIOUS
	ctx.hour = 23.0
	_check("at night a cautious hunter keeps out of the forest", cautious.choose_place(ctx) == &"watchtower", str(cautious.last_scores))
	ctx.sources = []
	ctx.visited = [&"meadow", &"town_square", &"market", &"inn", &"forest_edge", &"forest_shrine", &"watchtower"]
	ctx.at = IslandLayout.place_point(&"meadow")
	ctx.hour = 12.0
	_check("knowing no sources, it explores somewhere new", brain.choose_place(ctx) == &"marsh", str(brain.last_scores))
	var again := RivalBrain.for_identity(id)
	var again2 := RivalBrain.for_identity(id)
	ctx.sources = [{"place": &"marsh", "source": &"drift", "slip": &"", "available": true}]
	_check("deterministic per seed", again.choose_place(ctx) == again2.choose_place(ctx))


# --- Taking and pocketing -----------------------------------------------------------------

func _work(h: Node, session: Node, seconds: float, step := 0.25) -> void:
	var t := 0.0
	while t < seconds:
		h.think(step)
		session.state.step(step)
		t += step


func _test_take_with_right_skills() -> void:
	_clear_world()
	var session := _session(31)
	session.state.clock = 100.0
	var hidden: StringName = _register_of(&"hidden")[0]
	var sealed: StringName = _register_of(&"sealed")[0]
	var steady := RivalIdentity.make(31, 0, 1)
	steady.level = OpponentTier.Level.STEADY
	steady.can = RivalIdentity.techniques_for(steady.level)
	var at := IslandLayout.place_point(&"watchtower")
	var src := _source(session, &"watchtower", &"hidden", hidden, at + Vector3(3, 0, 0))
	var seal := _source(session, &"watchtower", &"sealed", sealed, at + Vector3(-3, 0, 1))
	var h := _hunter(session, steady, at)
	h.hunting_for = 1e6 # Well behind its pace: no lingering.
	h.place = &"watchtower"
	h._arrive_place()
	_check("arriving reports the place to the island", session.state.has_visited(steady.visitor_id, &"watchtower"))
	_work(h, session, 12.0)
	_check("took the hidden slip", src.taken_by == steady.visitor_id, "offered %s" % str(src.offered))
	_check("...offering Gyo, as the source expects", not src.offered.is_empty() and bool(src.offered.back().gyo))
	_check("broke the seal with Ko and took it", seal.taken_by == steady.visitor_id and bool(seal.offered.back().ko), str(seal.offered))
	_check("the skills dict has the source's shape", src.offered.back().has("power") and src.offered.back().has("visitor") and src.offered.back().has("en"))
	_check("both slips are in its case", session.state.held_by(steady.visitor_id, hidden) == 1 and session.state.held_by(steady.visitor_id, sealed) == 1)
	# A novice has no Ko: the seal stays shut.
	var novice := RivalIdentity.make(32, 1, 0)
	novice.level = OpponentTier.Level.NOVICE
	novice.can = RivalIdentity.techniques_for(novice.level)
	var at2 := IslandLayout.place_point(&"marsh")
	var seal2 := _source(session, &"marsh", &"sealed", sealed, at2 + Vector3(2, 0, 0))
	var h2 := _hunter(session, novice, at2)
	h2.hunting_for = 1e6
	h2.place = &"marsh"
	h2._arrive_place()
	_work(h2, session, 8.0)
	_check("without Ko a seal can't be taken", seal2.taken_by == "" and seal2.available())
	_clear_world()


func _test_pocketing() -> void:
	_clear_world()
	var session := _session(41)
	session.state.clock = 100.0
	var hidden: Array[StringName] = _register_of(&"hidden")
	var id := RivalIdentity.make(41, 0, 1)
	id.hunt = RivalIdentity.Hunt.CAUTIOUS
	var at := IslandLayout.place_point(&"meadow")
	_source(session, &"meadow", &"hidden", hidden[0], at + Vector3(2, 0, 0))
	var h := _hunter(session, id, at)
	h.brain.hunt = RivalIdentity.Hunt.CAUTIOUS
	h.place = &"meadow"
	h._arrive_place()
	_work(h, session, 6.0)
	var c: SlipCase = session.state.case_of(id.visitor_id)
	_check("pocketed promptly", c.loose.is_empty() and c.count(hidden[0], true) == 1, "loose %s" % str(c.loose))
	_check("a pocketed register slip counts", h.register_have() == 1 and h.register_fraction() > 0.0)
	# A greedy one holding a slip loose a while.
	var greedy := RivalBrain.new(1)
	greedy.hunt = RivalIdentity.Hunt.GREEDY
	var delays := 0
	for i in 40:
		if greedy.pocket_delay() > 0.0:
			delays += 1
	_check("a greedy hunter sometimes delays pocketing", delays > 3 and delays < 30, str(delays))
	session.state.grant(id.visitor_id, hidden[1] if hidden.size() > 1 else hidden[0], &"test")
	h._pocket_wait = 5.0
	h.think(1.0)
	_check("...and while it waits the slip stays loose", c.loose.size() == 1)
	_work(h, session, 6.0, 1.0)
	_check("...then pockets it", c.loose.is_empty())
	_clear_world()


# --- Stakes --------------------------------------------------------------------------------

func _strike(heavy: bool, ko := 0.0) -> Strike:
	var s := Strike.new()
	s.move = StrikeMove.new()
	s.move.heavy = heavy
	s.ko_charge = ko
	return s


func _result(damage: float, blocked := false) -> DamageModel.Result:
	var r := DamageModel.Result.new()
	r.damage = damage
	r.blocked = blocked
	return r


func _test_stakes_rule() -> void:
	_check("a heavy is lethal", RivalStakes.is_hard_clean(_strike(true), _result(20.0)))
	_check("a Ko is lethal", RivalStakes.is_hard_clean(_strike(false, 0.5), _result(12.0)))
	_check("a jab is not", not RivalStakes.is_hard_clean(_strike(false), _result(20.0)))
	_check("a blocked heavy is not", not RivalStakes.is_hard_clean(_strike(true), _result(20.0, true)))
	_check("0 health + lethal -> dies", RivalStakes.verdict(0.0, 150.0, 20.0, true, false, 0.2) == &"die")
	_check("0 health + soft blow -> yields", RivalStakes.verdict(0.0, 150.0, 8.0, false, false, 0.2) == &"yield")
	_check("in grace a lethal blow only yields", RivalStakes.verdict(0.0, 150.0, 20.0, true, true, 0.2) == &"yield")
	_check("below its yield point -> yields", RivalStakes.verdict(20.0, 150.0, 8.0, false, false, 0.2) == &"yield")
	_check("healthy -> fights on", RivalStakes.verdict(100.0, 150.0, 8.0, true, false, 0.2) == &"")


func _test_yield_and_death_reports() -> void:
	_clear_world()
	var session := _session(51)
	var id := RivalIdentity.make(51, 0, 1)
	var h := _hunter(session, id, IslandLayout.place_point(&"meadow"))
	session.state.clock = 100.0
	var hidden: StringName = _register_of(&"hidden")[0]
	var pocketed: StringName = _register_of(&"felt")[0]
	session.state.grant(id.visitor_id, pocketed, &"test")
	session.state.pocket(id.visitor_id, 0)
	session.state.grant(id.visitor_id, hidden, &"test")
	h._report_yield()
	var c: SlipCase = session.state.case_of(id.visitor_id)
	_check("a yield dissolves the loose slips", c.count(hidden) == 0)
	_check("...and keeps the pocketed ones", c.count(pocketed, true) == 1)
	_check("...and it is still on the island", session.state.is_present(id.visitor_id) and h.alive())
	var gone := []
	h.gone.connect(func(x: Node) -> void: gone.append(x))
	h._die_offscreen()
	_check("a death dissolves the case and bars it", session.state.is_barred(id.visitor_id) and c.count(pocketed) == 0)
	_check("...and the hunter is gone for good", not h.alive() and gone.size() == 1)
	_clear_world()


func _test_grace() -> void:
	_clear_world()
	var session := _session(61)
	var a := _hunter(session, RivalIdentity.make(61, 0, 1), IslandLayout.place_point(&"meadow"))
	session.state.clock = 100.0
	var b := _hunter(session, RivalIdentity.make(61, 1, 1), IslandLayout.place_point(&"meadow") + Vector3(2, 0, 0))
	_check("the newcomer is in grace", b.in_grace() and not a.in_grace())
	a.brain.weights.fight = 50.0
	var kind: StringName = a.meet_rival(b)
	_check("no fight with a newcomer in grace, however bold", kind != &"challenge", str(kind))
	_check("...both are untouched", a.alive() and b.alive() and a.health_share() > 0.99 and b.health_share() > 0.99)
	var brain := RivalBrain.new(3)
	brain.weights.steal = 10.0
	var choice := brain.choose_working({"held": {&"lift": &"light_fingers"},
		"near": [{"id": "you", "dist": 1.0, "grace": true, "known": 5}]})
	_check("no lift on someone in grace", choice.is_empty(), str(choice))
	session.state.clock = 200.0
	_check("grace ends after ARRIVAL_GRACE", not b.in_grace())
	_clear_world()


func _test_offscreen_fight() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_check("stronger and healthier wins more often", RivalStakes.win_chance(0.85, 1.0, 0.35, 1.0) > 0.8)
	_check("an even fight is a coin toss", absf(RivalStakes.win_chance(0.6, 1.0, 0.6, 1.0) - 0.5) < 0.01)
	var r1 := RivalStakes.resolve(0.6, 1.0, 0.6, 1.0, rng)
	rng.seed = 7
	var r2 := RivalStakes.resolve(0.6, 1.0, 0.6, 1.0, rng)
	_check("resolution is deterministic per seed", r1.hash() == r2.hash())
	var deaths := 0
	rng.seed = 11
	for i in 400:
		if RivalStakes.resolve(0.6, 0.4, 0.6, 0.4, rng, false, false).loser_dies:
			deaths += 1
	_check("only a ruthless winner kills off-screen", deaths == 0)
	_clear_world()
	var session := _session(71)
	var a := _hunter(session, RivalIdentity.make(71, 0, 1), IslandLayout.place_point(&"meadow"))
	var b := _hunter(session, RivalIdentity.make(71, 1, 1), IslandLayout.place_point(&"meadow") + Vector3(3, 0, 0))
	session.state.clock = 100.0
	var loose_a: StringName = _register_of(&"hidden")[0]
	var loose_b: StringName = _register_of(&"hidden")[1]
	session.state.grant(a.visitor_id, loose_a, &"test")
	session.state.grant(b.visitor_id, loose_b, &"test")
	a.brain.weights.fight = 50.0
	var kind: StringName = a.meet_rival(b)
	_check("far from the player a challenge is settled off-screen", kind == &"challenge")
	var a_lost: bool = session.state.held_by(a.visitor_id, loose_a) == 0
	var b_lost: bool = session.state.held_by(b.visitor_id, loose_b) == 0
	_check("exactly one yielded and lost its loose slip", a_lost != b_lost, "a %s b %s" % [a_lost, b_lost])
	_check("both stand there for the bout", a.task == _task.REST and b.task == _task.REST)
	var loser: Node = a if a_lost else b
	_check("the loser is hurt", loser.health_share() < 0.5)
	_clear_world()


# --- Workings ------------------------------------------------------------------------------

func _test_workings() -> void:
	var b := RivalBrain.new(5)
	_check("recall when losing badly in a bout", b.choose_working({"held": {&"recall": &"homeward_tide"}, "in_bout": true,
		"health": 0.2, "opp_health": 0.8}).get("effect") == &"recall")
	_check("latch once carrying half the register", b.choose_working({"held": {&"latch": &"iron_clasp"}, "progress": 0.6}).get("effect") == &"latch")
	_check("no latch while one is up", b.choose_working({"held": {&"latch": &"iron_clasp"}, "progress": 0.6, "latched": true}).is_empty())
	_check("ferry for a long trip to a known place", b.choose_working({"held": {&"ferry": &"ferry_fold"}, "trip": 200.0, "trip_visited": true}).get("effect") == &"ferry")
	_check("no ferry for a short one", b.choose_working({"held": {&"ferry": &"ferry_fold"}, "trip": 40.0, "trip_visited": true}).is_empty())
	b.weights.steal = 5.0
	var lift := b.choose_working({"held": {&"lift": &"light_fingers"}, "near": [{"id": "you", "dist": 2.0, "grace": false, "known": -1}]})
	_check("lift when close to someone with pockets", lift.get("effect") == &"lift" and lift.get("target") == "you", str(lift))
	var glance := b.choose_working({"held": {&"glance": &"paper_eye"}, "leader": "rival:2",
		"near": [{"id": "you", "dist": 8.0, "grace": false, "known": -1}, {"id": "rival:2", "dist": 9.0, "grace": false, "known": -1}]})
	_check("glance at the one thought to lead", glance.get("target") == "rival:2", str(glance))
	var trace := b.choose_working({"held": {&"trace": &"red_thread", &"lift": &"light_fingers"}, "leader": "rival:1",
		"leader_count": 9, "mine": 3, "near": []})
	_check("trace the leader to go and lift from them", trace.get("effect") == &"trace" and trace.get("target") == "rival:1", str(trace))
	# Through the real session: a working id maps to its effect and is spent.
	_clear_world()
	var session := _session(81)
	var id := RivalIdentity.make(81, 0, 1)
	var h := _hunter(session, id, IslandLayout.place_point(&"meadow"))
	session.state.clock = 100.0
	var latch := SlipCatalog.working_for(&"latch")
	session.state.grant(id.visitor_id, latch, &"test")
	_check("its case's workings are read by effect", h.held_workings().get(&"latch") == latch)
	var res: Dictionary = h._use(&"latch", "")
	_check("a working goes through Island.request_working and is spent", res.get("ok", false) and session.state.held_by(id.visitor_id, latch) == 0, str(res))
	_clear_world()


# --- Pace ----------------------------------------------------------------------------------

## An uninterrupted hunt, simulated off-screen at one-second ticks: every
## register slip has a source on the island that refills a minute after a
## take (beast slips stand in as hidden ones: no beasts here).
func _test_pace() -> void:
	var b := RivalBrain.new(1)
	b.pace = 1.0
	_check("pace: 75 minutes over 20 slips is 225 s a slip", is_equal_approx(b.gap_seconds(20), 225.0))
	_check("ahead of pace it rests", not b.pace_allows(300.0, 3, 20) and b.pace_allows(700.0, 3, 20))
	_clear_world()
	var s0 := _session(92)
	s0.state.clock = 100.0
	var early := _hunter(s0, RivalIdentity.make(92, 0, 1), IslandLayout.place_point(&"meadow"))
	var slip: StringName = _register_of(&"hidden")[0]
	var src := _source(s0, &"meadow", &"hidden", slip, IslandLayout.place_point(&"meadow") + Vector3(2, 0, 0))
	s0.state.grant(early.visitor_id, _register_of(&"felt")[0], &"test")
	s0.state.pocket(early.visitor_id, 0)
	early.have_at_arrival = 0
	early.place = &"meadow"
	early._arrive_place()
	_work(early, s0, 5.0)
	_check("ahead of its pace it lingers by a slip instead of taking it", src.available() and early.task == _task.REST, TASK_NAME(early))
	_clear_world()
	var session := _session(91)
	var id := RivalIdentity.make(91, 0, 1)
	id.level = OpponentTier.Level.STEADY
	id.can = RivalIdentity.techniques_for(id.level)
	id.power = RivalIdentity.POWER[id.level]
	var places := IslandLayout.PLACES.keys()
	var sources := []
	var reg := SlipCatalog.register()
	for i in reg.size():
		var e := SlipCatalog.entry(reg[i])
		var kind: StringName = e.source if e.source != &"beast" else &"hidden"
		var p: StringName = places[1 + i % (places.size() - 1)]
		var at := IslandLayout.random_walkable(RandomNumberGenerator.new(), IslandLayout.place_point(p), 4.0)
		sources.append({"node": _source(session, p, kind, reg[i], at), "slip": reg[i], "empty_for": 0.0})
	var won := []
	session.island_won.connect(func(v: String) -> void: won.append([v, session.state.clock]))
	var h := _hunter(session, id, IslandLayout.place_point(&"pier"))
	var t := 0.0
	while t < 2.5 * 3600.0 and won.is_empty():
		h.think(1.0)
		session.state.step(1.0)
		for s: Dictionary in sources:
			var node: Node3D = s.node
			if node.slip_id == &"":
				s.empty_for += 1.0
				if s.empty_for >= 60.0 and session.state.held_by(id.visitor_id, s.slip) == 0:
					node.slip_id = s.slip
					s.empty_for = 0.0
		t += 1.0
	var minutes := t / 60.0
	print("      (pace: %s, %s, finished in %.1f min, %d takes)" % [id.hunt_name, id.island_name, minutes, h.takes.size()])
	_check("an uninterrupted rival wins the island", not won.is_empty() and won[0][0] == id.visitor_id)
	var lo := RivalBrain.PACE_MINUTES * id.pace * 0.85
	var hi := RivalBrain.PACE_MINUTES * id.pace * 1.3
	_check("...in about its pace (%.0f..%.0f min)" % [lo, hi], minutes >= lo and minutes <= hi, "%.1f min" % minutes)
	h._on_won(id.visitor_id)
	_check("winning ends its hunt", h.task == _task.WON)
	_clear_world()


func _test_lines() -> void:
	var missing := []
	for hunt in RivalIdentity.Hunt.size():
		var lines := RivalLines.lines_for(hunt)
		for key in RivalLines.KEYS:
			if not lines.has(key) or (lines[key] as Array).is_empty():
				missing.append("%s:%s" % [RivalIdentity.HUNT_NAMES[hunt], key])
	_check("every temperament has a line for every island moment", missing.is_empty(), str(missing))
	var id := RivalIdentity.make(5, 1, 1)
	var merged := id.lines()
	_check("their barks keep the bout lines too", merged.has(&"bow_in") and merged.has(&"took_slip") and merged.has(&"yield"))
	_check("a greeting in two lines", id.greeting().size() == 2 and not id.greeting()[1].is_empty())
	_check("Gyo reads a case vaguely", RivalLines.case_read(0.0) != RivalLines.case_read(0.9))


# --- A real body ---------------------------------------------------------------------------

func _floor() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	body.add_child(shape)
	_world.add_child(body)
	body.global_position = Vector3(0, -0.5, 40)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _test_real_body() -> void:
	_clear_world()
	_floor()
	var session := _session(111)
	var id := RivalIdentity.make(111, 0, 1)
	session.request_arrive(id.visitor_id, id.island_name)
	var body: Node = _body_script.new()
	body.setup_identity(id, Vector3(0, 0.05, 40))
	_world.add_child(body)
	var h: Node = _hunter_script.new()
	h.auto = false
	h.setup(session, id, Vector3(0, 0.05, 40), body)
	_world.add_child(h)
	session.register_body(id.visitor_id, body)
	_check("far from any player the body is hidden and frozen", not body.visible and body.process_mode == Node.PROCESS_MODE_DISABLED)
	h._set_near(true)
	_check("near, it is shown and live", body.visible and body.process_mode != Node.PROCESS_MODE_DISABLED)
	_check("Gyo is really raised", body.look_with_gyo(3.0) and body.flow.gyo)
	await _frames(45)
	var skills: Dictionary = body.skills_now()
	_check("...and SlipSource sees it (the eyes have the aura)", bool(skills.gyo), "gyo_strength %.2f" % body.flow.gyo_strength)
	if id.can.en:
		body.spread_en(2.0)
		await _frames(30)
		_check("En spreads into a sphere", body.flow.en_radius > 0.6 and bool(body.skills_now().en), "radius %.2f" % body.flow.en_radius)
	body.stop_working()
	# Out of grace, at 1 health, a heavy lands clean: it dies.
	session.state.clock = 100.0
	var hidden: StringName = _register_of(&"hidden")[0]
	session.state.grant(id.visitor_id, hidden, &"test")
	session.state.pocket(id.visitor_id, 0)
	body.health = 1.0
	var s := _strike(true)
	s.base_damage = 40.0
	s.attacker_density = 2.0
	s.point = body.global_position + Vector3.UP * 1.2
	s.direction = Vector3.FORWARD
	body.take_strike(s)
	_check("a hard clean blow at the end kills it", body.dead and not h.alive())
	_check("...the island has it barred and its case gone", session.state.is_barred(id.visitor_id)
		and session.state.case_of(id.visitor_id).count(hidden) == 0)
	await _frames(20)
	_check("...it lies where it fell (no rising)", body.is_floored)
	_clear_world()


const FAKE_BEAST := """
extends Node3D
signal defeated(by: String)
var health := 60.0
var hits := []
func _ready() -> void:
	add_to_group(&\"slip_beast\")
func hit(damage: float, by_visitor: String) -> void:
	if health <= 0.0:
		return
	hits.append([damage, by_visitor])
	health -= damage
	if health <= 0.0:
		defeated.emit(by_visitor)
"""


## Two rival bodies near a (stand-in) player: a real bout by the partner's
## own rules, the loser yields through the island, the winner stops.
func _bodied(session: Node, id: RivalIdentity, at: Vector3) -> Node:
	session.request_arrive(id.visitor_id, id.island_name)
	var body: Node = _body_script.new()
	body.setup_identity(id, at)
	_world.add_child(body)
	var h: Node = _hunter_script.new()
	h.setup(session, id, at, body)
	_world.add_child(h)
	session.register_body(id.visitor_id, body)
	return h


func _test_real_rival_bout() -> void:
	_clear_world()
	_floor()
	var watcher := Node3D.new()
	watcher.add_to_group(&"player")
	_world.add_child(watcher)
	watcher.global_position = Vector3(0, 0, 60)
	var session := _session(121)
	session.state.clock = 100.0
	var a := _bodied(session, RivalIdentity.make(121, 0, 1), Vector3(-1.2, 0.05, 40))
	var b := _bodied(session, RivalIdentity.make(121, 1, 1), Vector3(1.2, 0.05, 40))
	session.state.clock = 200.0
	a.hunting_for = 1e6
	b.hunting_for = 1e6
	await _frames(40)
	_check("near the player both bodies are shown", a.near and b.near)
	var la: StringName = _register_of(&"hidden")[0]
	var lb: StringName = _register_of(&"hidden")[1]
	session.state.grant(a.visitor_id, la, &"test")
	session.state.grant(b.visitor_id, lb, &"test")
	a._pocket_wait = 1e9
	b._pocket_wait = 1e9
	a._start_rival_bout(b)
	await _frames(5)
	_check("a real bout between the two bodies", a.body.in_bout and b.body.in_bout and a.body.opponent == b.body)
	_check("...the bout HUD stays off the player's screen", not a.body.hud.visible and not b.body.hud.visible)
	Engine.time_scale = 3.0
	var t := 0
	while t < 60 * 60 and (a.body.in_bout or b.body.in_bout):
		await physics_frame
		t += 1
	Engine.time_scale = 1.0
	var a_lost: bool = session.state.held_by(a.visitor_id, la) == 0
	var b_lost: bool = session.state.held_by(b.visitor_id, lb) == 0
	print("      (bout over after %.0f s: %s lost=%s, %s lost=%s, health %.0f / %.0f)" % [t / 60.0 * 3.0,
		a.identity.given, a_lost, b.identity.given, b_lost, a.body.health, b.body.health])
	_check("the bout ended", not a.body.in_bout and not b.body.in_bout)
	_check("one side yielded (or fell) and lost its loose slip", a_lost != b_lost or not a.alive() or not b.alive())
	await _frames(240)
	_check("the bout HUD is free again for the player's own bouts", (not is_instance_valid(a.body) or not a.body._rival_bout)
		and (not is_instance_valid(b.body) or not b.body._rival_bout))
	_clear_world()


## A clean blow on a rival body (`heavy`: hard enough to kill at 0; light
## enough never to floor it, so a yield is immediate).
func _blow(body: Node, heavy: bool, damage := 8.0) -> void:
	var s := _strike(heavy)
	s.base_damage = damage
	s.attacker_density = 1.0
	s.strength = 1.0
	s.point = body.global_position + Vector3.UP * 1.2
	s.direction = Vector3.FORWARD
	body.take_strike(s)


## Two rival bodies in a real bout near a stand-in player, past grace.
func _real_pair(seed_: int) -> Array:
	_clear_world()
	_floor()
	var watcher := Node3D.new()
	watcher.add_to_group(&"player")
	_world.add_child(watcher)
	watcher.global_position = Vector3(0, 0, 60)
	var session := _session(seed_)
	session.state.clock = 100.0
	var a := _bodied(session, RivalIdentity.make(seed_, 0, 1), Vector3(-1.2, 0.05, 40))
	var b := _bodied(session, RivalIdentity.make(seed_, 1, 1), Vector3(1.2, 0.05, 40))
	session.state.clock = 200.0
	a.hunting_for = 1e6
	b.hunting_for = 1e6
	await _frames(40)
	a._start_rival_bout(b)
	await _until(func() -> bool: return a.body.phase == 2 and b.body.phase == 2, 60 * 6) # Phase.FIGHTING
	return [session, a, b]


## Mercy (the r62 bug): a yielded rival read in_bout and FIGHTING for the
## beat after its bout ended, and the next blow killed it. Now: a yield ends
## the fight; no blow kills it until that bout is over; then a fresh one can.
func _test_yield_mercy() -> void:
	var got: Array = await _real_pair(181)
	var a: Node = got[1]
	_check("a real bout is on", a.body.in_bout and a.body.phase == 2, "phase %d" % a.body.phase)
	a.body.health = 0.5
	_blow(a.body, false)
	_check("a soft blow to 0 makes it yield", a.body.phase == 3 and not a.body.dead and a.body.yielded_now(), # Phase.YIELDING
		"phase %d health %.1f" % [a.body.phase, a.body.health])
	_blow(a.body, true)
	_check("a heavy while it yields does not kill", not a.body.dead and a.alive())
	var ended := [""]
	a.body.bout_ended.connect(func(o: String) -> void: ended[0] = o, CONNECT_ONE_SHOT)
	Engine.time_scale = 3.0
	await _until(func() -> bool: return ended[0] != "", 60 * 4)
	Engine.time_scale = 1.0
	_check("its bout ends as a yield", ended[0] == "yielded", ended[0])
	_check("...and it no longer reads as fighting in the beat after", a.body.phase != 2 and a.body.yielded_now(),
		"phase %d in_bout %s" % [a.body.phase, a.body.in_bout])
	_blow(a.body, true)
	_check("a heavy in the bout-end beat does not kill", not a.body.dead and a.alive())
	_check("...nor make it yield again", a.body.phase != 3, "phase %d" % a.body.phase)
	await _until(func() -> bool: return not a.body.in_bout, 60 * 4)
	_check("the bout is over", not a.body.in_bout and not a.body.yielded_now())
	a.body.health = 1.0
	_blow(a.body, true)
	_check("a fresh heavy after the bout kills by the ordinary rule", a.body.dead and not a.alive())
	_clear_world()


## One blow, one verdict: a hard clean blow that takes a fighting rival to 0
## kills it without a yield first (the YIELDS card under the 死 banner); a
## soft one still yields.
func _test_one_blow_one_verdict() -> void:
	var got: Array = await _real_pair(191)
	var a: Node = got[1]
	a.body.health = 0.5
	a.body.barks.last_key = &""
	_blow(a.body, true)
	_check("a heavy that takes it to 0 kills it", a.body.dead and not a.alive())
	_check("...with no yield shown first", a.body.barks.last_key != &"yield" and a.body.phase != 3 and not a.body._yielded_bout,
		"bark %s phase %d" % [a.body.barks.last_key, a.body.phase])
	_clear_world()


func _test_real_beast() -> void:
	_clear_world()
	_floor()
	var watcher := Node3D.new()
	watcher.add_to_group(&"player")
	_world.add_child(watcher)
	watcher.global_position = Vector3(0, 0, 60)
	var session := _session(131)
	var id := RivalIdentity.make(131, 2, 1)
	id.weights.fight = 1.0
	var h := _bodied(session, id, Vector3(0, 0.05, 40))
	h.brain.weights.fight = 1.0
	await _frames(40)
	var beast_script := GDScript.new()
	beast_script.source_code = FAKE_BEAST
	beast_script.reload()
	var beast: Node3D = beast_script.new()
	_world.add_child(beast)
	beast.global_position = Vector3(3, 0, 40)
	h._set_task(_task.SEARCH, 10.0)
	h.think(0.2)
	_check("a hunter in reach of a beast takes it on", h.task == _task.BEAST, TASK_NAME(h))
	Engine.time_scale = 3.0
	var t := 0
	while t < 60 * 20 and beast.health > 0.0:
		await physics_frame
		t += 1
	Engine.time_scale = 1.0
	_check("its blows land through the beast's hit()", not beast.hits.is_empty() and beast.hits[0][1] == id.visitor_id, str(beast.hits.size()))
	_check("...until the beast is beaten", beast.health <= 0.0 and h.task != _task.BEAST, "beast %.0f, %s" % [beast.health, TASK_NAME(h)])
	_clear_world()


## The slips agent's real sources: a Ren trial (reported each tick until it
## grants), a sealed chest (Ko with enough power), a market stall (a spare
## offered in trade).
func _real_source(session: Node, kind: StringName, slip: StringName, place: StringName, at: Vector3) -> Node3D:
	var s: Node3D = load("res://scripts/island/slips/slip_source.gd").new()
	s.source = kind
	s.place = place
	s.session = session
	_world.add_child(s)
	s.global_position = at
	s.set_slip(slip)
	return s


func _test_real_sources() -> void:
	_clear_world()
	var session := _session(141)
	session.state.clock = 100.0
	var id := RivalIdentity.make(141, 0, 2)
	id.level = OpponentTier.Level.STEADY
	id.can = RivalIdentity.techniques_for(id.level)
	id.power = RivalIdentity.POWER[id.level]
	var trial_slip := StringName()
	for r in SlipCatalog.register():
		if SlipCatalog.entry(r).source == &"trial" and SlipSourceTrial(r) == &"ren":
			trial_slip = r
			break
	if trial_slip == &"":
		_check("a Ren trial slip exists in the catalog", false)
		return
	var at := IslandLayout.place_point(&"forest_shrine")
	var stone := _real_source(session, &"trial", trial_slip, &"forest_shrine", at + Vector3(2, 0, 0))
	var h := _hunter(session, id, at)
	h.hunting_for = 1e6
	h.place = &"forest_shrine"
	h._arrive_place()
	_work(h, session, float(stone.need()) * 2.0 + 10.0, 0.5)
	_check("a Ren trial: held in the circle, reported, granted", session.state.held_by(id.visitor_id, trial_slip) == 1,
		"progress %.2f, task %s" % [stone.progress_of(id.visitor_id), TASK_NAME(h)])
	var sealed_slip: StringName = _register_of(&"sealed")[0]
	var at2 := IslandLayout.place_point(&"watchtower")
	var chest := _real_source(session, &"sealed", sealed_slip, &"watchtower", at2 + Vector3(2, 0, 0))
	var h2 := _hunter(session, RivalIdentity.make(141, 1, 1), at2)
	h2.identity.can = RivalIdentity.techniques_for(OpponentTier.Level.STEADY)
	h2.identity.power = 0.6
	h2.hunting_for = 1e6
	h2.place = &"watchtower"
	h2._arrive_place()
	_work(h2, session, 10.0, 0.5)
	var needs: float = chest.seal_power()
	_check("a sealed chest opens to Ko with the power it asks (%.1f)" % needs,
		session.state.held_by(h2.visitor_id, sealed_slip) == (1 if 0.6 >= needs else 0))
	_clear_world()


func SlipSourceTrial(id: StringName) -> StringName:
	return load("res://scripts/island/slips/slip_source.gd").trial_for(SlipCatalog.entry(id))


# --- The hostile side: ambushes -------------------------------------------------------------

const H := RivalIdentity.Hunt


## A neutral meeting: both healthy, the same slips, nobody far ahead, in
## range with a clear line. Overrides on top.
func _odds(over := {}) -> Dictionary:
	var ctx := {"health": 1.0, "their_health": 1.0, "their_ap": 1.0, "their_power": 0.6, "their_slips": 3,
		"mine": 3, "best_other": 3, "grace": false, "cooldown": false, "mercy": false, "busy": false,
		"dist": 8.0, "sight": true, "zetsu": false}
	for k in over:
		ctx[k] = over[k]
	return ctx


func _brain_of(hunt: int, power := 0.6, level := 1, can_in := false) -> RivalBrain:
	var b := RivalBrain.new(hunt * 7 + 1)
	b.hunt = hunt
	b.power = power
	b.level = level
	b.can = RivalIdentity.techniques_for(3 if can_in else level)
	return b


func _test_ambush_table() -> void:
	var neutral := _odds()
	var richer := _odds({"their_slips": 6})
	var weak := _odds({"their_health": 0.35})
	var spent := _odds({"their_ap": 0.2})
	var behind := _odds({"best_other": 7})
	var expect := {
		H.RUTHLESS: [&"on_sight", &"on_sight", &"on_sight", &"on_sight", &"on_sight"],
		H.GREEDY: [&"", &"richer", &"weak", &"weak", &"behind"],
		H.SLY: [&"", &"richer", &"weak", &"weak", &"behind"],
		H.CAUTIOUS: [&"", &"", &"", &"", &""],
		H.SCHOLAR: [&"", &"", &"", &"", &""],
	}
	for hunt: int in expect:
		var b := _brain_of(hunt)
		var got := []
		for ctx in [neutral, richer, weak, spent, behind]:
			got.append(b.should_ambush(ctx))
		_check("%s: who it turns on at even power (neutral, richer, weak, spent, behind)" % RivalIdentity.HUNT_NAMES[hunt],
			got == expect[hunt], str(got))
	# Cautious and scholar: only the weak, and only when stronger.
	for hunt: int in [H.CAUTIOUS, H.SCHOLAR]:
		var strong := _brain_of(hunt, 0.85)
		_check("%s stronger: turns on the weak" % RivalIdentity.HUNT_NAMES[hunt], strong.should_ambush(weak) == &"weak")
		_check("...and the spent", strong.should_ambush(spent) == &"weak")
		_check("...never on the rich or the leader", strong.should_ambush(richer) == &"" and strong.should_ambush(behind) == &"")
		_check("...not on a weak one it can't read and isn't above", _brain_of(hunt, 0.6).should_ambush(_odds({"their_health": 0.35, "their_power": -1.0})) == &"")
	# The Fox weighs who it picks; the Magpie doesn't.
	var outmatched := _odds({"their_slips": 6, "their_power": 1.0})
	_check("sly: not a richer visitor far above it", _brain_of(H.SLY, 0.6).should_ambush(outmatched) == &"")
	_check("...unless they're weak", _brain_of(H.SLY, 0.6).should_ambush(_odds({"their_power": 1.0, "their_health": 0.3})) == &"weak")
	_check("greedy: a richer visitor whatever their power", _brain_of(H.GREEDY, 0.35).should_ambush(outmatched) == &"richer")
	_check("an unread case is not 'richer'", _brain_of(H.GREEDY).should_ambush(_odds({"their_slips": -1, "best_other": -1})) == &"")
	# The gates hold for everyone, the Hook included.
	var hook := _brain_of(H.RUTHLESS)
	var greedy := _brain_of(H.GREEDY)
	_check("no ambush in arrival grace", hook.should_ambush(_odds({"grace": true})) == &"")
	_check("no ambush on cooldown after a fight", hook.should_ambush(_odds({"cooldown": true})) == &"")
	_check("no ambush moments after they yielded", hook.should_ambush(_odds({"mercy": true})) == &"")
	_check("no ambush while they're in a bout or a talk", hook.should_ambush(_odds({"busy": true})) == &"")
	_check("nobody finishes off the downed", greedy.should_ambush(_odds({"their_health": 0.2})) == &""
		and hook.should_ambush(_odds({"their_health": 0.2})) == &"")
	_check("a hurt rival holds back", greedy.should_ambush(_odds({"their_slips": 6, "health": 0.45})) == &"")
	_check("...the Hook goes in hurt, but not half dead", hook.should_ambush(_odds({"health": 0.45})) == &"on_sight"
		and hook.should_ambush(_odds({"health": 0.3})) == &"")
	_check("no line of sight, no ambush", hook.should_ambush(_odds({"sight": false})) == &"")
	_check("aggro range 12..15 m by temperament", is_equal_approx(hook.aggro_range(), 15.0)
		and is_equal_approx(greedy.aggro_range(), 13.0) and is_equal_approx(_brain_of(H.CAUTIOUS).aggro_range(), 12.0))
	_check("out of range, no ambush", hook.should_ambush(_odds({"dist": 16.0})) == &""
		and greedy.should_ambush(_odds({"dist": 14.0, "their_slips": 6})) == &"")
	_check("Zetsu hides you: only the eyes find you, at half the range", hook.should_ambush(_odds({"dist": 9.0, "zetsu": true})) == &""
		and hook.should_ambush(_odds({"dist": 7.0, "zetsu": true})) == &"on_sight")
	_check("is it hostile at all (range ignored)", hook.should_ambush(_odds({"dist": 90.0, "sight": false}), true) == &"on_sight"
		and greedy.should_ambush(_odds({"dist": 90.0}), true) == &"")
	# Deterministic: no dice, the same odds the same answer, whatever the seed.
	var same := true
	for i in 40:
		var b := RivalBrain.new(i * 977)
		b.hunt = H.SLY
		same = same and b.should_ambush(richer) == &"richer" and b.should_ambush(neutral) == &""
	_check("the decision is deterministic (no dice, any seed)", same)
	# The tell and the chase.
	var tells := []
	for level in 4:
		tells.append(_brain_of(H.GREEDY, 0.6, level).tell_seconds())
	_check("a short tell before it commits (0.6..1.0 s, quicker by tier)", tells.min() >= 0.6 and tells.max() <= 1.0
		and tells[0] > tells[2], str(tells))
	_check("Adepts sneak in Zetsu; the Lantern and Ledger never sneak; others flare",
		_brain_of(H.SLY, 0.85, 2, true).tell_style() == &"zetsu" and _brain_of(H.RUTHLESS, 0.85, 2, true).tell_style() == &"zetsu"
		and _brain_of(H.CAUTIOUS, 0.85, 2, true).tell_style() == &"flare" and _brain_of(H.RUTHLESS, 0.6, 1).tell_style() == &"flare")
	_check("it keeps chasing while you're close", greedy.keeps_chasing(10.0, 0.0, 5.0))
	_check("past 25 m most give up after a few seconds", not greedy.keeps_chasing(30.0, 6.0, 12.0)
		and not _brain_of(H.CAUTIOUS).keeps_chasing(30.0, 3.0, 8.0))
	_check("...the Hook keeps on longer", hook.keeps_chasing(30.0, 6.0, 12.0) and not hook.keeps_chasing(30.0, 10.0, 15.0))
	_check("a recall or ferry (far away at once) ends the chase", not hook.keeps_chasing(RivalBrain.LOST_RANGE + 1.0, 0.0, 1.0))
	_check("no endless chases", not greedy.keeps_chasing(10.0, 0.0, RivalBrain.PURSUIT_MAX + 1.0)
		and hook.keeps_chasing(10.0, 0.0, RivalBrain.PURSUIT_MAX + 1.0) and not hook.keeps_chasing(10.0, 0.0, RivalBrain.PURSUIT_MAX_RUTHLESS + 1.0))
	_check("every reason has its bark", RivalLines.ambush_key(&"richer") == &"ambush_rich" and RivalLines.ambush_key(&"weak") == &"ambush_weak"
		and RivalLines.ambush_key(&"behind") == &"ambush_behind" and RivalLines.ambush_key(&"on_sight") == &"ambush_sight")


const STANDIN := """
extends Node3D
## The player as a rival sees it: a body in group player with health (and,
## when set, a combat that takes blows without feeling them).
var health := 100.0
var max_health := 100.0
var aura: AuraState = null
var combat = null
func _ready() -> void:
	add_to_group(&\"player\")
"""

const STANDIN_COMBAT := """
extends RefCounted
var health := 100.0
var max_health := 100.0
var hits := 0
var striking := false
var guarding := false
var guard_broken_now := false
var seq = null
func hit_stop(_s: float) -> void:
	pass
func cancel() -> void:
	pass
func receive_strike(_strike) -> DamageModel.Result:
	hits += 1
	return DamageModel.Result.new()
"""


func _standin(session: Node, at: Vector3) -> Node3D:
	var script := GDScript.new()
	script.source_code = STANDIN
	script.reload()
	var p: Node3D = script.new()
	p.name = "Player"
	_world.add_child(p)
	p.global_position = at
	session.request_arrive("you", "You")
	session.register_body("you", p)
	return p


## An identity of temperament `hunt` (searching seeds: index 0's temperament
## is the island seed's rotation).
func _rival_with(hunt: int, player_level := 0) -> RivalIdentity:
	for s in range(1, 400):
		var id := RivalIdentity.make(s, 0, player_level)
		if id.hunt == hunt and id.level < OpponentTier.Level.ADEPT:
			return id
	return null


## The hunter reads the odds off the island and the player's body.
func _test_ambush_context() -> void:
	_clear_world()
	var session := _session(141)
	var p := _standin(session, Vector3(0, 0, 8))
	var id := _rival_with(H.GREEDY)
	var h := _hunter(session, id, Vector3.ZERO)
	session.state.clock = 100.0
	p.health = 30.0
	var aura := AuraState.new()
	aura.reserve = aura.reserve * 0.5
	p.aura = aura
	var reg := _register_of(&"hidden")
	session.state.grant("you", reg[0], &"test")
	session.state.grant("you", reg[1], &"test")
	var ctx: Dictionary = h.ambush_context(p)
	_check("it reads your health", is_equal_approx(float(ctx.their_health), 0.3), str(ctx.their_health))
	_check("...your AP", absf(float(ctx.their_ap) - aura.reserve_ratio) < 0.01, str(ctx.their_ap))
	_check("...and weighs your case with Gyo (loose slips too)", int(ctx.their_slips) == 2 and int(ctx.mine) == 0, str(ctx.their_slips))
	_check("...and the distance", absf(float(ctx.dist) - 8.0) < 0.01)
	aura.set_mode(AuraState.Mode.ZETSU)
	ctx = h.ambush_context(p)
	_check("in Zetsu your case can't be weighed", int(ctx.their_slips) == -1 and bool(ctx.zetsu))
	aura.set_mode(AuraState.Mode.TEN)
	h.knowledge["you"] = {"count": 5, "t": 0.0}
	_check("a glance's count beats a guess", int(h.ambush_context(p).their_slips) == 5)
	h.knowledge.clear()
	_check("weak and richer: the Magpie is hostile", h.is_hostile())
	session.state.clock = 0.0
	_check("...not while you're in arrival grace", not h.is_hostile() and not h.try_ambush(p))
	session.state.clock = 100.0
	var fired := []
	h.ambush_started.connect(func(t: String) -> void: fired.append(t))
	_check("it turns on you", h.try_ambush(p) and fired == ["you"] and h.attack_state == &"tell"
		and h.task == _task.AMBUSH and h.ambush_reason == &"richer", "%s %s" % [fired, h.attack_state])
	h.think(0.2) # Body-less: nothing to close with; it lets go.
	_check("...without a body to fight with it gives up, and cools off", h.attack_state == &"cooldown"
		and h.task != _task.AMBUSH and not h.is_hostile())
	_check("...and won't turn on you again for a while", not h.try_ambush(p))
	_clear_world()


const FAKE_HUD := """
extends Node
var toasts: Array = []
func _ready() -> void:
	add_to_group(&\"island_hud\")
func toast(slip_id: StringName, title: String, detail := \"\", warn := false) -> void:
	toasts.append([title, detail])
"""


## One ambush is announced once: something taking its task mid-tell (a hold,
## a rest) and the next look at you puts it back where it was, with no second
## ambush_started and no second "Ambush" toast.
func _test_ambush_announced_once() -> void:
	_clear_world()
	var hud_script := GDScript.new()
	hud_script.source_code = FAKE_HUD
	hud_script.reload()
	var hud: Node = hud_script.new()
	_world.add_child(hud)
	var session := _session(145)
	var p := _standin(session, Vector3(0, 0, 8))
	var h := _hunter(session, _rival_with(H.RUTHLESS), Vector3.ZERO)
	session.state.clock = 100.0
	var fired := []
	h.ambush_started.connect(func(t: String) -> void: fired.append(t))
	_check("the Hook turns on you", h.try_ambush(p) and fired == ["you"] and h.attack_state == &"tell", "%s %s" % [fired, h.attack_state])
	var tell: float = h.task_left
	h._clock += 0.3
	h.hold_for(30.0) # Its task taken mid-tell.
	_check("...its task taken from it mid-tell", h.task != _task.AMBUSH and h.attack_state == &"tell")
	var again: bool = h.try_ambush(p)
	_check("the next look puts it back in the same ambush", again and h.task == _task.AMBUSH and h.attack_state == &"tell"
		and h.task_left <= tell - 0.29 and h.task_left > 0.0, "task %s left %.2f of %.2f" % [TASK_NAME(h), h.task_left, tell])
	h.begin_ambush(p, &"on_sight")
	_check("...announced once (one ambush_started)", fired == ["you"], str(fired))
	_check("...and one Ambush toast", hud.toasts.size() == 1, str(hud.toasts))
	_clear_world()


## The player's side of mercy (Island.local_struck): a yield, however it
## came, ends the fight; for YIELD_BEAT no blow kills, then a fresh one can.
func _test_player_yield_mercy() -> void:
	_clear_world()
	var session := _session(146)
	session.death_beat = 0.0
	session.request_arrive("you", "You")
	session.state.clock = IslandRules.ARRIVAL_GRACE + 10.0
	var died := []
	var yielded := []
	session.visitor_died.connect(func(v: String) -> void: died.append(v))
	session.visitor_yielded.connect(func(v: String) -> void: yielded.append(v))
	var jab := _strike(false)
	var heavy := _strike(true)
	var res := _result(9.0)
	session.local_struck(0.0, 100.0, jab, res)
	_check("a soft blow to 0 yields", yielded == ["you"] and died.is_empty() and session.in_yield_beat())
	session.local_struck(0.0, 100.0, heavy, res)
	_check("a heavy right after the yield does not kill", died.is_empty() and session.state.is_present("you"), str(died))
	session._process(session.YIELD_BEAT + 0.1)
	_check("the beat ends", not session.in_yield_beat())
	session.local_struck(0.0, 100.0, heavy, res)
	_check("a fresh heavy after the beat kills by the ordinary rule", died == ["you"], str(died))
	# A yield a rival reported (it stopped the bout) starts the beat too.
	var s2 := _session(147)
	s2.death_beat = 0.0
	s2.request_arrive("you", "You")
	s2.state.clock = IslandRules.ARRIVAL_GRACE + 10.0
	var died2 := []
	s2.visitor_died.connect(func(v: String) -> void: died2.append(v))
	s2.report_yield("you")
	s2.local_struck(0.0, 100.0, heavy, res)
	_check("beaten by a rival: a blow still in flight can't kill", died2.is_empty() and s2.in_yield_beat())
	_clear_world()


## Frames until `cond` holds (or `limit` frames pass); returns frames waited.
func _until(cond: Callable, limit: int) -> int:
	var n := 0
	while n < limit and not cond.call():
		await physics_frame
		n += 1
	return n


## A real ruthless body: it notices you at ~10 m, tells (bark, stance, Ren),
## runs in, opens the bout with no bow; you get away (a recall-sized jump),
## it lets you go and cools off.
func _test_real_ambush() -> void:
	_clear_world()
	_floor()
	var session := _session(151)
	var p := _standin(session, Vector3(0, 0, 50))
	var id := _rival_with(H.RUTHLESS)
	var h := _bodied(session, id, Vector3(0, 0.05, 39))
	session.state.clock = 100.0
	h.hunting_for = 1e6
	h.hold_for(1e6) # Standing about: free to notice you.
	var fired := []
	h.ambush_started.connect(func(t: String) -> void: fired.append(t))
	await _until(func() -> bool: return not fired.is_empty(), 120)
	_check("the Hook turns on you on sight (~11 m)", fired == ["you"] and h.attack_state == &"tell", "%s %s" % [fired, h.attack_state])
	_check("...with a bark and its stance", h.body.barks.last_key == &"ambush_sight" and h.body._goal.fight > 0.5,
		"%s fight %.2f" % [h.body.barks.last_key, h.body._goal.fight])
	_check("...and a Ren flare", h.body.aura.mode == AuraState.Mode.REN, str(h.body.aura.mode))
	_check("...no bow-in offered meanwhile", not h.accepts_player())
	var tell_frames := await _until(func() -> bool: return h.attack_state != &"tell", 120)
	_check("the tell lasts about a second", tell_frames >= 30 and tell_frames <= 75, "%d frames" % tell_frames)
	_check("then it closes in", h.attack_state == &"closing")
	await _until(func() -> bool: return h.attack_state == &"fighting", 600)
	_check("in reach it strikes: a real bout", h.attack_state == &"fighting" and h.body.in_bout and h.body.opponent == p)
	await _frames(3)
	_check("...with no bow (straight to fighting)", h.body.phase == 2, str(h.body.phase)) # Phase.FIGHTING (SparringPartner names an autoload)
	_check("...the bout HUD on your screen, the ambush banner up", h.body.hud.visible and h.body.hud._banner_kanji == "襲")
	_check("it is hostile", h.is_hostile())
	# A recall: you're suddenly far away. The bout lapses, and it lets you go.
	p.global_position = h.body.global_position + Vector3(0, 0, RivalBrain.LOST_RANGE + 6.0)
	Engine.time_scale = 3.0
	await _until(func() -> bool: return h.attack_state == &"cooldown", 60 * 12)
	Engine.time_scale = 1.0
	_check("out of reach, it gives you up", h.attack_state == &"cooldown" and not h.body.in_bout, h.attack_state)
	_check("...with a parting word", h.body.barks.last_key == &"ambush_give_up", str(h.body.barks.last_key))
	_check("...and leaves you alone for a while", not h.is_hostile() and not h.try_ambush(p))
	_clear_world()


## Beaten in an ambush, you yield your loose slips; a hostile rival with a
## lift working in reach takes a pocketed one too. Nobody finishes you off.
func _test_real_ambush_lift() -> void:
	_clear_world()
	_floor()
	var session := _session(161)
	var p := _standin(session, Vector3(0, 0, 41.5))
	var combat_script := GDScript.new()
	combat_script.source_code = STANDIN_COMBAT
	combat_script.reload()
	p.combat = combat_script.new()
	var id := _rival_with(H.GREEDY)
	var h := _bodied(session, id, Vector3(0, 0.05, 39))
	session.state.clock = 100.0
	h.hunting_for = 1e6
	h.hold_for(1e6)
	var reg := _register_of(&"hidden")
	session.state.grant("you", reg[0], &"test")
	session.state.pocket("you", 0)
	session.state.grant("you", reg[1], &"test") # Loose.
	var lift := SlipCatalog.working_for(&"lift")
	session.state.grant(id.visitor_id, lift, &"test")
	session.state.pocket(id.visitor_id, 0)
	h._pocket_wait = 1e9
	await _until(func() -> bool: return h.attack_state == &"fighting", 300)
	_check("richer than it: the Magpie ambushes", h.attack_state == &"fighting" and h.ambush_reason == &"richer",
		"%s %s" % [h.attack_state, h.ambush_reason])
	await _frames(30)
	p.combat.health = 10.0 # Spent: the bout stops.
	p.health = 10.0
	Engine.time_scale = 3.0
	await _until(func() -> bool: return not h.body.in_bout, 60 * 6)
	await _frames(10)
	Engine.time_scale = 1.0
	_check("the bout stops at your yield point", not h.body.in_bout)
	_check("you yield: the loose slip dissolves", session.state.held_by("you", reg[1]) == 0)
	_check("it lifts your pocketed slip", session.state.held_by("you", reg[0]) == 0 and session.state.held_by(id.visitor_id, reg[0]) == 1
		and session.state.held_by(id.visitor_id, lift) == 0)
	_check("...and stops there (no blow on the downed, no second ambush)", h.attack_state == &"cooldown" and not h.try_ambush(p))
	_clear_world()


## You see it coming and run: it chases at its closing speed, you outrun it
## at a run, and past 25 m it gives up after a few seconds.
func _test_real_ambush_run() -> void:
	_clear_world()
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 220)
	shape.shape = box
	ground.add_child(shape)
	_world.add_child(ground)
	ground.global_position = Vector3(0, -0.5, 40)
	var session := _session(171)
	var p := _standin(session, Vector3(0, 0, -29))
	var id := _rival_with(H.GREEDY)
	var h := _bodied(session, id, Vector3(0, 0.05, -40))
	session.state.clock = 100.0
	h.hunting_for = 1e6
	h.hold_for(1e6)
	session.state.grant("you", _register_of(&"hidden")[0], &"test")
	await _until(func() -> bool: return h.attack_state == &"closing", 240)
	_check("it comes for you", h.attack_state == &"closing", h.attack_state)
	var frames := 0
	var ran_from := p.global_position.z
	var closest := INF
	while frames < 60 * 45 and h.attack_state == &"closing":
		await physics_frame
		frames += 1
		p.global_position.z += 4.5 / 60.0 # The player's run.
		closest = minf(closest, _flat_d(p.global_position, h.body.global_position))
	var gap := _flat_d(p.global_position, h.body.global_position)
	print("      (ran %.0f m in %.1f s; gap %.1f m when it stopped, closest %.1f m)" % [p.global_position.z - ran_from,
		frames / 60.0, gap, closest])
	_check("you outrun it at a run and it gives up past 25 m", h.attack_state == &"cooldown" and gap > RivalBrain.GIVE_UP_RANGE
		and not h.body.in_bout, "%s gap %.1f" % [h.attack_state, gap])
	_check("...it never caught you", closest > RivalBrain.STRIKE_RANGE, "%.1f" % closest)
	_check("...and it goes back to the hunt", h.task != _task.AMBUSH)
	_clear_world()


static func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
