class_name RivalSpawner
extends Node3D
## Brings the island's AI rival hunters ashore (added by the island scene
## after the world and the SlipSpawner). On an active island it lands
## IslandRules.RIVALS hunters, "rival:0" upward, each a RivalIdentity made
## from Island.state.island_seed and its index (the same island, the same
## rivals), at a tier around the player's, each arriving through
## Island.request_arrive and registering its body with Island.register_body.
##
## A rival who died here is barred for good: its id is refused, and the next
## id lands instead (a new hunter heard there was room), up to
## MAX_REPLACEMENTS past the first three. On a resumed island survivors come
## back with the cases the island kept for them; they were somewhere on the
## island meanwhile, so they start at a place they had visited.
##
## It also watches the rivals for each other (PAIR_CHECK): two that come
## close meet (RivalHunter.meet_rival), and fights happen away from the
## player too.

signal rival_arrived(hunter: RivalHunter)
signal rival_gone(hunter: RivalHunter)

## Ids tried past the first RIVALS when some are barred.
const MAX_REPLACEMENTS := 6
## Seconds between checks for rivals meeting each other, and how close.
const PAIR_CHECK := 1.0
const PAIR_RANGE := 10.0
## A fresh landing: how far round the pier a fallback spot may be, and how
## they stagger out (seconds before the first, then between each).
const PIER_SPREAD := 6.0
const STAGGER := Vector2(3.0, 6.0)
## A fresh landing: where each rival (in landing order) steps off, as offsets
## from IslandLayout.ARRIVAL. The player lands there facing the town (-z)
## with the camera behind them (+z), so these all lie ahead (-z) and to
## either side, never on the camera's line to the player: someone already
## on the deck as you arrive stands where you can see them and yourself.
## Ahead also means they walk off toward town without crossing that line.
const LANDING := [Vector3(-1.15, 0.0, -2.2), Vector3(1.15, 0.0, -3.6), Vector3(-0.9, 0.0, -5.4)]

## The island session (the Island autoload unless a test sets one first).
var island = null
## Build bodies (off: body-less simulated hunters, for tests).
var with_bodies := true
## The player's level for the rivals' tiers (-1: read it from Progress).
var player_level := -1
var hunters: Array[RivalHunter] = []
var _pair_acc := 0.0


func _ready() -> void:
	add_to_group(&"rival_spawner")
	if island == null:
		island = get_node_or_null(^"/root/Island")
	if island == null or not bool(island.get(&"active")) or island.get(&"state") == null:
		return
	spawn_all()


## Lands the island's rivals (skipping the barred, refilling up to RIVALS).
func spawn_all() -> void:
	var state = island.state
	var level := player_level if player_level >= 0 else _player_level()
	var taken: Array = []
	var index := 0
	var landed := 0
	while landed < IslandRules.RIVALS and index < IslandRules.RIVALS + MAX_REPLACEMENTS:
		var id := RivalIdentity.make(int(state.island_seed), index, level, taken)
		index += 1
		var barred: bool = bool(island.is_barred(id.visitor_id)) if island.has_method(&"is_barred") else false
		if barred:
			continue
		var resumed: bool = state.visitors.has(id.visitor_id)
		if not island.request_arrive(id.visitor_id, id.island_name):
			continue
		taken.append(id.given)
		spawn(id, resumed, landed)
		landed += 1


## Brings one rival in (`resumed`: it was on this island before).
func spawn(id: RivalIdentity, resumed := false, order := 0) -> RivalHunter:
	var rng := RandomNumberGenerator.new()
	rng.seed = id.seed ^ 0x1b873593
	var start := _start_point(id, resumed, rng, order)
	var hunter := RivalHunter.new()
	var body: RivalBody = null
	if with_bodies:
		body = RivalBody.new()
		var yaw := rng.randf() * TAU
		body.setup_identity(id, start, yaw if resumed else PI) # Fresh off the boat: facing the town, as the player does.
		body.name = "Rival_%s" % id.given
	if body:
		add_child(body)
	hunter.setup(island, id, start, body)
	add_child(hunter)
	if body and island.has_method(&"register_body"):
		island.register_body(id.visitor_id, body)
	hunters.append(hunter)
	hunter.gone.connect(_on_gone)
	if not resumed:
		# Stepping off the boat, one after another.
		hunter.hold_for(STAGGER.x + STAGGER.y * order)
	print("[rival] %s lands (%s %s, %s, %s; Hatsu %s: %s)%s" % [id.island_name, OpponentTier.NAMES[id.level],
		id.type_name, id.hunt_name, id.full_name, id.design.ability_name if id.design else "-",
		", ".join(id.move_names()), " - back with a kept case" if resumed else ""])
	rival_arrived.emit(hunter)
	return hunter


func _start_point(id: RivalIdentity, resumed: bool, rng: RandomNumberGenerator, order := 0) -> Vector3:
	if resumed:
		var seen: Array = island.state.visitors[id.visitor_id].get("visited", [])
		var options: Array = seen.filter(func(p: StringName) -> bool: return IslandLayout.PLACES.has(p) and p != &"pier")
		if not options.is_empty():
			var p: StringName = options[rng.randi() % options.size()]
			return IslandLayout.random_walkable(rng, IslandLayout.place_point(p), float(IslandLayout.place(p).radius) * 0.5)
	# Off the same boat as the player, a step ahead of them (LANDING).
	var at := landing_point(order)
	if IslandLayout.is_walkable(at.x, at.z):
		return at
	return IslandLayout.random_walkable(rng, IslandLayout.place_point(&"pier"), PIER_SPREAD)


## Where the `order`-th rival of a fresh landing steps off (LANDING), at
## standing height. Public for tests.
static func landing_point(order: int) -> Vector3:
	var at: Vector3 = IslandLayout.ARRIVAL + LANDING[posmod(order, LANDING.size())]
	return Vector3(at.x, IslandLayout.height_at(at.x, at.z), at.z)


## The player's tier (OpponentTier.Level) from their Nen: free training
## counts as Steady; in the story, the mean of the three qualities.
func _player_level() -> int:
	var store := get_node_or_null(^"/root/Progress")
	var data: Variant = store.get(&"data") if store else null
	if not (data is NenProgress):
		return OpponentTier.Level.STEADY
	var p := data as NenProgress
	if p.sandbox:
		return OpponentTier.Level.STEADY
	var q := NenProgress.Quality
	var mean := (p.level(q.QUANTITY) + p.level(q.OUTPUT) + p.level(q.CONTROL)) / 3.0
	return OpponentTier.Level.NOVICE if mean < 0.3 else (OpponentTier.Level.STEADY if mean < 0.6 else OpponentTier.Level.ADEPT)


func _physics_process(delta: float) -> void:
	_pair_acc += delta
	if _pair_acc < PAIR_CHECK:
		return
	_pair_acc = 0.0
	check_pairs()


## Rivals that have come close meet each other.
func check_pairs() -> void:
	for i in hunters.size():
		var a := hunters[i]
		if not _free(a):
			continue
		for j in range(i + 1, hunters.size()):
			var b := hunters[j]
			if not _free(b) or not _free(a):
				continue
			if RivalHunter._flat(a.position_now(), b.position_now()) > PAIR_RANGE:
				continue
			if a._clock - float(a._met.get(b.visitor_id, -INF)) < RivalBrain.ENCOUNTER_COOLDOWN:
				continue
			# The bolder of the two speaks first.
			var first := a if float(a.brain.weights.fight) >= float(b.brain.weights.fight) else b
			first.meet_rival(b if first == a else a)


static func _free(h: RivalHunter) -> bool:
	return is_instance_valid(h) and h.task in [RivalHunter.Task.IDLE, RivalHunter.Task.TRAVEL,
		RivalHunter.Task.SEARCH, RivalHunter.Task.REST]


func _on_gone(h: RivalHunter) -> void:
	rival_gone.emit(h)
