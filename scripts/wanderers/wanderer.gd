class_name Wanderer
extends SparringPartner
## A Nen user passing through the valley (WandererIdentity: name, story,
## temperament, type, tier, composed Hatsu, look). Built on Tsumugi's own
## body and fighting brain (SparringPartner, OpponentBrain, a WandererHatsu
## through the same carrier adapter): in a bout they fight exactly by her
## rules, only their profile, Hatsu, voice and clothes are their own.
##
## Out of a bout they live a little (Life): they arrive at the tree line and
## walk in, wander between open spots, stop and look about, meditate in
## seiza with their Ten breathing, shadow-box at a spot (a drill against a
## ghost they never touch: the aura runs into each limb as it moves, which
## Gyo shows), stand and watch whoever is training, and after a while walk
## back out of the valley. Now and then they use one of the valley's training
## spots (TrainingSpots: occupy / seat / pose_hint): seiza by the meditation
## stone or the candle shrine, standing under the falls or at the boulders
## with the aura swelling, and the spot is theirs (occupied) until they go.
##
## Interact (the nearest-target rule of the dummies, Tsumugi and Oboro):
## the first time you greet them (the story's dialogue box: who they are),
## then they can be challenged (bow in, yield at low health, the post-bout
## card) - except the old watcher, who only talks. Look at them with Gyo to
## read them: their type first, then a hint of a move (and a second for the
## strong ones). WandererLog keeps who you met, what Gyo showed, and how the
## bouts went (the journal's Encountered page). Winning (or Gyo reading a
## move) grants a little experience through NenProgress.train().
##
## Multiplayer: the host's wanderers are the real ones; a client shows
## puppets (net_puppet) that follow the host's net_state (position, facing,
## pose weights, aura). A wanderer bouts one player at a time: the host's.

signal departed(w: Wanderer)
## Gyo read something of them: &"type" or &"move".
signal read_by_gyo(w: Wanderer, what: StringName)
## Done talking (the greeting or another word).
signal talked(w: Wanderer)

enum Life { ARRIVE, WANDER, PAUSE, MEDITATE, TRAIN, WATCH, TALK, LEAVE }
const LIFE_NAMES := ["arrive", "wander", "pause", "meditate", "train", "watch", "talk", "leave"]
const T := NenProgress.Technique
const Q := NenProgress.Quality
const W_TALK_RANGE := 2.6
## Seconds of Gyo (× its strength) to read the type, then each move hint.
const READ_TYPE_AT := 1.4
const READ_MOVE_AT := 3.8
const OBSERVE_RANGE := 16.0
const WALK_SPEED := 1.35
## How often a wish to meditate or train takes them to a training spot.
const SPOT_CHANCE := 0.5

var identity: WandererIdentity
var life := Life.PAUSE
var life_left := 0.0
var stay_left := 240.0
var greeted := false
var talking := false
## Seconds of Gyo spent reading them (weighted by how much was seen).
var observed := 0.0
var type_read := false
var hints_read := 0
## The record they write to (WandererLog.shared() unless a test gives one).
var record: WandererLog
## Off: the life loop is paused (tests drive them with begin_life()).
var auto_life := true
## A client's copy of the host's wanderer: no will, follows net_apply().
var net_puppet := false
var net_id := 0
## Bouts fought this visit.
var bouts := 0

var _then := Life.PAUSE
var _ghost: Node3D
var _train_clock := 0.0
var _breath_clock := 0.0
var _stuck := 0.0
var _detours := 0
var _walk_time := 0.0
var _activity_yaw := 0.0
var _reading: WandererReading
var _life_rng := RandomNumberGenerator.new()
var _gyo_noticed := false
var _dialogue_owned: CanvasLayer
var _net_pos := Vector3.INF
var _net_yaw := 0.0
var _net_state := PackedFloat32Array()
## The training spot they are using or walking to (TrainingSpot), and how.
var _spot: Node
var _spot_yaw := 0.0
var _spot_stand := false


func _init() -> void:
	joins_partner_group = false


## Sets who they are (before entering the tree) and where they start.
func setup_identity(id: WandererIdentity, at: Vector3, yaw := 0.0) -> void:
	identity = id
	display_name = id.given
	display_kanji = id.kanji
	pronoun = id.pronoun
	level = id.level as OpponentTier.Level
	home = at
	home_yaw = yaw
	stay_left = id.stay
	_life_rng.seed = id.seed ^ 0x5bd1e995
	name = "Wanderer_%s" % id.given


func _ready() -> void:
	if identity == null:
		setup_identity(WandererIdentity.generate(randi()), global_position)
	if record == null:
		record = WandererLog.shared()
	super()
	add_to_group("wanderer")
	barks.lines = identity.lines()
	bout_ended.connect(_on_bout_over)
	hatsu.move_fired.connect(func(_i: int) -> void:
		if in_bout and opponent == _player():
			record.saw_ability(identity))
	if net_puppet:
		remove_from_group("strike_target")
		autonomous = false
	_reading = WandererReading.new()
	_reading.name = "GyoReading"
	_reading.wanderer = self
	add_child(_reading)


func _exit_tree() -> void:
	_release_spot()
	if is_instance_valid(_ghost):
		_ghost.queue_free()
	if is_instance_valid(_dialogue_owned):
		_dialogue_owned.queue_free()


# --- Who they are (SparringPartner hooks) -------------------------------------------

func _make_profile(for_level: int) -> OpponentTier.Profile:
	var p := OpponentTier.profile(for_level)
	return WandererIdentity.season(p, identity, for_level) if identity else p


func _make_hatsu() -> OpponentHatsu:
	var h := WandererHatsu.new()
	if identity:
		h.configure(identity)
	return h


func _dress() -> void:
	_tails = WandererLook.dress(self, identity.look, identity)


## The tell: a thrown move draws the aura out between the hands; a field
## gathers inward first.
func _hatsu_tell_pose(id: StringName) -> StringName:
	if id == OpponentHatsu.LINE:
		return &"spin"
	if id == OpponentHatsu.COCOON or id == OpponentHatsu.CLOSE:
		return &"cocoon"
	return &""


## No training up on a loss: they are who they are.
func _on_yielded(card: Dictionary) -> void:
	card["tier"] = []
	card["unlocked"] = []


func make_card(outcome: String) -> Dictionary:
	var card := super(outcome)
	var notes: Array[String] = []
	for n: String in card.get("notes", []):
		if n.contains("thread") or n.contains("Cocoon") or n.contains("my line") or n.contains("Same time tomorrow"):
			continue
		if notes.size() < 2:
			notes.append(n)
	notes.append(_parting_note(outcome))
	card["notes"] = notes
	card["encounter"] = identity.full_name
	return card


func _parting_note(outcome: String) -> String:
	var won := outcome == "yielded"
	match identity.temper:
		WandererIdentity.Temper.PROUD:
			return "You got lucky. I'll remember your face." if won else "Train harder. This valley is too gentle with you."
		WandererIdentity.Temper.PLAYFUL:
			return "That was fun! Again some day." if won else "Ha! Come find me on the road when you're faster."
		WandererIdentity.Temper.GRUFF:
			return "...Not bad." if won else "Your feet are lazy. Fix them."
		WandererIdentity.Temper.WEARY:
			return "Good. Now let an old traveller sit." if won else "Rest. It's what I'm about to do."
		WandererIdentity.Temper.CURIOUS:
			return "Your teacher knows what they're doing." if won else "I learned more about you than you about me. Use Gyo next time."
	return "A good bout. Walk well." if won else "Breathe, then train. That's all there is."


func _prompt_text() -> String:
	var key := Settings.hint(&"interact")
	if not greeted:
		return "%s  greet · %s" % [key, identity.given]
	if not identity.fights:
		return "%s  talk · %s" % [key, identity.given]
	return "%s  challenge · %s (%s)" % [key, identity.given, OpponentTier.NAMES[level]]


# --- Life in the valley -------------------------------------------------------------

## Starts walking in from `entrance` to `spot` (the spawner's choice).
func arrive(entrance: Vector3, spot: Vector3) -> void:
	var d := spot - entrance
	place(entrance, atan2(d.x, d.z))
	_go(spot, Life.PAUSE, Life.ARRIVE)


## Puts them straight into an activity at their current spot (tests, arrival).
func begin_life(what: int, seconds := -1.0) -> void:
	_stop_activity()
	life = what as Life
	life_left = seconds if seconds > 0.0 else _duration(what)
	_activity_yaw = facing
	match what:
		Life.TRAIN:
			_start_training()
		Life.WANDER, Life.ARRIVE, Life.LEAVE:
			_next()
		_:
			phase = Phase.WAITING


## Sends them on their way out of the valley now (not during a bout).
func depart() -> void:
	if in_bout or life == Life.LEAVE:
		return
	stay_left = 0.0
	_stop_activity()
	var exit := WandererGround.nearest_exit(global_position, get_world_3d(), [get_rid()])
	_go(exit, Life.LEAVE, Life.LEAVE)


func _duration(what: int) -> float:
	match what:
		Life.MEDITATE: return _life_rng.randf_range(40.0, 90.0)
		Life.TRAIN: return _life_rng.randf_range(25.0, 50.0)
		Life.WATCH: return _life_rng.randf_range(20.0, 45.0)
		Life.PAUSE: return _life_rng.randf_range(4.0, 10.0)
	return 0.0


## Walks to `point` (`then`: what to do on arriving; `as_life`: what this walk is).
func _go(point: Vector3, then: int, as_life := Life.WANDER) -> void:
	_stop_activity()
	var path := WandererGround.route(global_position, point, get_world_3d(), _exclude())
	if path.is_empty():
		path = [point]
	_walk_path = path
	_then = then as Life
	life = as_life as Life
	phase = Phase.WALKING
	_stuck = 0.0
	_detours = 0
	_walk_time = 0.0
	_leave_fight_mode()
	_set_goal({"post": 0.0, "seiza": 0.0, "bow": 0.0})


func _exclude() -> Array[RID]:
	var out: Array[RID] = [get_rid()]
	var player := _player()
	if player is CollisionObject3D:
		out.append((player as CollisionObject3D).get_rid())
	for other in get_tree().get_nodes_in_group(&"wanderer"):
		if other is CollisionObject3D:
			out.append((other as CollisionObject3D).get_rid())
	return out


## The next thing to do, by their habits.
func _next() -> void:
	if not auto_life:
		life = Life.PAUSE
		life_left = 1e9
		phase = Phase.WAITING
		return
	if stay_left <= 0.0:
		depart()
		return
	var keys := ["meditate", "train", "wander", "pause", "watch"]
	var weights: Array = []
	for k: String in keys:
		weights.append(float(identity.habits.get(k, 0.0)))
	# Someone training nearby is worth watching.
	var player := _player()
	if player and _flat_distance(player.global_position) < 14.0:
		weights[4] = float(weights[4]) * 1.8
	var pick: String = keys[WandererIdentity.pick_weighted(_life_rng, weights)]
	if (pick == "meditate" or pick == "train") and _life_rng.randf() < SPOT_CHANCE and _try_spot(pick):
		return
	match pick:
		"meditate", "train", "wander":
			var spot := WandererGround.random_spot(_life_rng, global_position, _others_spots(), get_world_3d(), _exclude())
			if spot == Vector3.INF:
				begin_life(Life.PAUSE)
				return
			var then := Life.PAUSE
			if pick == "meditate":
				then = Life.MEDITATE
			elif pick == "train":
				then = Life.TRAIN
			_go(spot, then)
		"watch":
			begin_life(Life.WATCH)
		_:
			begin_life(Life.PAUSE)


## Goes to a free training spot for `pick` ("meditate" / "train"; `only`: that
## kind). False if there is none (or no TrainingSpots in this world).
func _try_spot(pick: String, only: StringName = &"") -> bool:
	var kinds: Array = [&"meditation", &"candles", &"waterfall"] if pick == "meditate" else [&"boulders", &"waterfall"]
	if only != &"":
		kinds = [only]
	var start := _life_rng.randi() % kinds.size()
	for k in kinds.size():
		var spot := TrainingSpots.nearest(kinds[(start + k) % kinds.size()], global_position)
		if spot == null or not spot.is_free():
			continue
		var seat := spot.seat()
		var ahead := seat.basis.z.normalized()
		var target := seat.origin
		if target.y > 0.3:
			# A raised seat (the stone): sit on the ground before it, facing the same way.
			target = Vector3(target.x, 0.0, target.z) + Vector3(ahead.x, 0.0, ahead.z).normalized() * 1.7
		_go(target, Life.MEDITATE)
		if not spot.occupy(self):
			continue
		_spot = spot
		_spot_yaw = atan2(ahead.x, ahead.z)
		_spot_stand = spot.pose_hint() != &"seiza"
		print("[wanderer] %s goes to the %s" % [identity.given, String(spot.kind)])
		return true
	return false


func _release_spot() -> void:
	if is_instance_valid(_spot) and _spot.has_method(&"release"):
		_spot.release(self)
	_spot = null


## The training spot they hold (null: none).
func training_spot() -> Node:
	return _spot if is_instance_valid(_spot) else null


func _others_spots() -> Array:
	var out: Array = []
	for other in get_tree().get_nodes_in_group(&"wanderer"):
		if other != self and other is Node3D:
			out.append((other as Node3D).global_position)
			if not (other as Wanderer)._walk_path.is_empty():
				out.append((other as Wanderer)._walk_path.back())
	for partner in get_tree().get_nodes_in_group(&"sparring_partner"):
		out.append((partner as Node3D).global_position)
	return out


func _arrived() -> void:
	_walk_path.clear()
	_wish = Vector3.ZERO
	if life == Life.LEAVE:
		print("[wanderer] %s leaves the valley" % identity.given)
		departed.emit(self)
		queue_free()
		return
	phase = Phase.WAITING
	var spot := _spot
	_spot = null
	begin_life(_then)
	_spot = spot
	if is_instance_valid(_spot):
		_activity_yaw = _spot_yaw


func _stop_activity() -> void:
	_release_spot()
	if phase == Phase.DRILL:
		_cancel_move()
		_leave_fight_mode()
		opponent = null
		phase = Phase.WAITING
	if is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null
	_set_goal({"seiza": 0.0, "post": 1.0})


## Shadow-boxing: a drill against an empty spot a step and a half ahead.
func _start_training() -> void:
	var ahead := Vector3(sin(facing), 0.0, cos(facing))
	_ghost = Node3D.new()
	_ghost.name = "%s_Shadow" % identity.given
	get_tree().current_scene.add_child(_ghost)
	_ghost.global_position = global_position + ahead * 1.7
	begin_drill(_ghost, global_position, 1.3)
	_train_clock = 0.8


## A shadow's blows never land (there is nobody there).
func _sweep() -> void:
	if phase == Phase.DRILL and life == Life.TRAIN:
		return
	super()


## After a bout: stand a moment, then go on with the visit.
func _walk_home() -> void:
	_leave_fight_mode()
	_walk_path.clear()
	phase = Phase.WAITING
	life = Life.PAUSE
	life_left = _life_rng.randf_range(4.0, 7.0)
	home = global_position


func _step_waiting(delta: float) -> void:
	_wish = Vector3.ZERO
	match life:
		Life.MEDITATE:
			var standing := _spot_stand and is_instance_valid(_spot)
			_set_goal({"post": 1.0 if standing else 0.0, "seiza": 0.0 if standing else 1.0, "fight": 0.0, "guard": 0.0, "ik": 0.0})
			_face_target_yaw_raw(_activity_yaw)
		Life.WATCH:
			_set_goal({"post": 1.0, "seiza": 0.0, "fight": 0.0, "guard": 0.0, "ik": 0.0})
			var player := _player()
			if player and _flat_distance(player.global_position) < 30.0:
				_face_target_yaw(player.global_position)
		Life.TALK:
			_set_goal({"post": 1.0, "seiza": 0.0, "fight": 0.0, "ik": 0.0})
			var player := _player()
			if player:
				_face_target_yaw(player.global_position)
		_:
			_set_goal({"post": 1.0, "seiza": 0.0, "fight": 0.0, "guard": 0.0, "ik": 0.0, "bow": _goal.bow})
	if talking or not auto_life:
		return
	life_left -= delta
	if life_left <= 0.0 and life != Life.TALK:
		_next()


func _step_walk(delta: float) -> void:
	if _walk_path.is_empty():
		_arrived()
		return
	_walk_time += delta
	var target: Vector3 = _walk_path[0]
	var to := target - global_position
	to.y = 0.0
	if to.length() < 0.35:
		_walk_path.pop_front()
		_detours = 0
		if _walk_path.is_empty():
			_arrived()
		return
	var slow := clampf(to.length() / 0.8, 0.35, 1.0)
	var pace := WALK_SPEED * (0.75 if identity.look.get("hunch", 0.0) > 0.5 else 1.0)
	_wish = to.normalized() * pace * slow
	# Stuck on something (a rock, a trunk, someone in the way): step round it.
	var speed := Vector2(velocity.x, velocity.z).length()
	_stuck = _stuck + delta if speed < 0.25 else maxf(0.0, _stuck - delta)
	if _stuck > 1.0:
		_stuck = 0.0
		_detours += 1
		if _detours > 4 or _walk_time > 90.0:
			_walk_path.pop_front()
			_detours = 0
			if _walk_path.is_empty():
				_arrived()
			return
		var side := Vector3(to.z, 0.0, -to.x).normalized() * (2.2 if _detours % 2 == 1 else -2.2)
		_walk_path.push_front(global_position + side - to.normalized() * 0.6)


func _physics_process(delta: float) -> void:
	if net_puppet:
		_puppet_step(delta)
		return
	super(delta)
	if not in_bout:
		if life != Life.LEAVE and not talking:
			stay_left -= delta
		if phase == Phase.DRILL and life == Life.TRAIN:
			_step_training(delta)
		elif life == Life.MEDITATE and phase == Phase.WAITING:
			# Breathing Ten: the aura swells now and then.
			_breath_clock -= delta
			if _breath_clock <= 0.0:
				var holding := _spot_stand and is_instance_valid(_spot)
				_breath_clock = _life_rng.randf_range(2.5, 5.0) if holding else _life_rng.randf_range(4.0, 8.0)
				aura_view.burst(0.22 if holding else 0.12)
	_step_observe(delta)


func _step_training(delta: float) -> void:
	_train_clock -= delta
	if act == Act.NONE and _train_clock <= 0.0:
		_train_clock = _life_rng.randf_range(0.9, 2.0)
		var moves := [Move.JAB, Move.JAB, Move.HEAVY, Move.KICK, Move.FEINT]
		var zones := [R.HEAD, R.TORSO, R.LEFT_LEG]
		throw(moves[_life_rng.randi() % moves.size()], zones[_life_rng.randi() % zones.size()])
		_tell_scale_override = -1.0
	if not auto_life or talking:
		return
	life_left -= delta
	if life_left <= 0.0 and act == Act.NONE:
		_stop_activity()
		_next()


func _overlay(p: ProceduralPose, delta: float) -> void:
	super(p, delta)
	var hunch: float = identity.look.get("hunch", 0.0) if identity else 0.0
	if hunch > 0.0:
		var h: float = hunch * (1.0 - float(_w.fight)) * (1.0 - float(_w.seiza))
		p.add_rotation("Spine", Vector3.RIGHT, 9.0 * h)
		p.add_rotation("Spine1", Vector3.RIGHT, 9.0 * h)
		p.add_rotation("Spine2", Vector3.RIGHT, 6.0 * h)
		p.add_rotation("Neck", Vector3.RIGHT, -12.0 * h)
		p.add_rotation("Head", Vector3.RIGHT, -6.0 * h)


## A field is thrown at the ground just in front of the opponent's feet
## (so it blooms round them, not on their head); other moves aim as hers do.
func hatsu_aim_ray() -> Dictionary:
	var eyes := global_position + Vector3.UP * 1.55
	var h := hatsu as WandererHatsu
	if h and h.is_thrown(_hatsu_id) and opponent and is_instance_valid(opponent):
		var feet := opponent.global_position
		if level >= OpponentTier.Level.ADEPT and opponent is CharacterBody3D:
			var v := (opponent as CharacterBody3D).velocity
			feet += Vector3(v.x, 0.0, v.z) * 0.5
		var back := global_position - feet
		back.y = 0.0
		var target := feet + (back.normalized() * 0.45 if back.length() > 0.1 else Vector3.ZERO) + Vector3.UP * 0.02
		return {"origin": eyes, "normal": (target - eyes).normalized()}
	return super()


# --- Interact ---------------------------------------------------------------------

func _can_offer() -> bool:
	if net_puppet or talking or identity == null:
		return false
	var free := phase == Phase.WAITING or phase == Phase.WALKING or (phase == Phase.DRILL and life == Life.TRAIN)
	if not free or life == Life.LEAVE:
		return false
	var player := _player()
	if player == null or _flat_distance(player.global_position) > W_TALK_RANGE:
		return false
	if Net.online and not Net.is_host:
		return false
	if not _story_allows() or _player_busy(player):
		return false
	return claims_interact(player)


func takes_interact(player: Node3D) -> bool:
	if in_bout:
		return opponent == player
	return _can_offer()


## The player is already in a bout (or a drill) with someone else.
func _player_busy(player: Node3D) -> bool:
	for group: StringName in [&"wanderer", &"sparring_partner"]:
		for other in get_tree().get_nodes_in_group(group):
			if other != self and other is SparringPartner:
				var sp := other as SparringPartner
				if (sp.in_bout or sp.drilling) and sp.opponent == player:
					return true
	return false


## Nearest wins: Tsumugi and the other wanderers too, besides the dummies and Oboro.
func claims_interact(player: Node3D) -> bool:
	if not super(player):
		return false
	var mine := _flat_distance(player.global_position)
	for group: StringName in [&"wanderer", &"sparring_partner"]:
		for other in get_tree().get_nodes_in_group(group):
			if other == self or not (other is Node3D):
				continue
			var p := (other as Node3D).global_position
			var d := Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()
			if d < mine and d <= W_TALK_RANGE:
				return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"interact") or event.is_echo():
		return
	if not _can_offer():
		return
	get_viewport().set_input_as_handled()
	if not greeted or not identity.fights:
		talk()
	else:
		challenge(_player())


## Bows in with `who` (out of whatever they were doing).
func challenge(who: Node3D) -> void:
	if who == null or in_bout:
		return
	_stop_activity()
	_walk_path.clear()
	phase = Phase.WAITING
	life = Life.PAUSE
	life_left = 1e9
	if not greeted:
		greeted = true
		record.met(identity)
	bouts += 1
	start_bout(who)


## Says hello (the first time: who they are), or a word.
func talk() -> void:
	if talking:
		return
	talking = true
	var was_walking := phase == Phase.WALKING
	var resume := _walk_path.duplicate()
	if phase == Phase.DRILL:
		_stop_activity()
	phase = Phase.WAITING
	var before := life
	life = Life.TALK
	var lines: Array = identity.greeting() if not greeted else [identity.idle_line(_life_rng)]
	var box := _dialogue_box()
	for line: String in lines:
		box.show_line(identity.full_name, identity.kanji, line)
		await box.advanced
		if not is_inside_tree():
			return
	box.hide_box()
	if not greeted:
		greeted = true
		record.met(identity)
	talking = false
	talked.emit(self)
	if was_walking and not resume.is_empty() and before != Life.TALK:
		_go(resume.back(), _then, before)
	else:
		begin_life(Life.PAUSE, 3.0)


## The story's dialogue box (Oboro's), or one of their own outside the story scene.
func _dialogue_box() -> StoryDialogueBox:
	var d := _director()
	if d and d.ui and d.ui.dialogue:
		return d.ui.dialogue
	if not is_instance_valid(_dialogue_owned):
		_dialogue_owned = CanvasLayer.new()
		_dialogue_owned.layer = 40
		var box := StoryDialogueBox.new()
		box.name = "Dialogue"
		_dialogue_owned.add_child(box)
		get_tree().current_scene.add_child(_dialogue_owned)
	return _dialogue_owned.get_node(^"Dialogue") as StoryDialogueBox


# --- Gyo reading -------------------------------------------------------------------

func _step_observe(delta: float) -> void:
	var seen := gyo_seen
	var player := _player()
	var near := player != null and _flat_distance(player.global_position) < OBSERVE_RANGE
	if seen > 0.3 and near and identity:
		observed += delta * seen
		if not type_read and observed >= READ_TYPE_AT:
			type_read = true
			record.read_type(identity)
			read_by_gyo.emit(self, &"type")
		var moves := identity.design.moves.size() if identity.design else 0
		var reads := mini(moves, 1 if level < OpponentTier.Level.ADEPT else 2)
		if hints_read < reads and observed >= READ_MOVE_AT * (1.0 + 1.2 * hints_read):
			record.read_hint(identity, identity.gyo_hint(hints_read))
			hints_read += 1
			read_by_gyo.emit(self, &"move")
			if hints_read == 1:
				Progress.data.train(T.GYO, Q.CONTROL, 0.7, 10.0)
		if not _gyo_noticed and level >= OpponentTier.Level.ADEPT and observed > 2.2 and not in_bout and not talking:
			_gyo_noticed = true
			barks.say(&"gyo_noticed", true)
	_show_reading(seen if near else 0.0, delta)


func _show_reading(seen: float, delta: float) -> void:
	var a := smoothstep(0.2, 0.5, seen)
	var target := a if (type_read or observed > 0.05) else 0.0
	_reading.alpha = move_toward(_reading.alpha, target, delta * 3.0)
	if _reading.alpha <= 0.01:
		return
	_reading.progress = observed / READ_TYPE_AT
	if not type_read:
		_reading.header = ""
		return
	_reading.kanji = NenType.KANJI[identity.nen_type]
	_reading.header = "%s  ·  %s" % [identity.type_name, identity.given]
	_reading.lines.clear()
	for i in hints_read:
		_reading.lines.append(identity.gyo_hint(i))


# --- Bouts --------------------------------------------------------------------------

func _on_bout_over(outcome: String) -> void:
	record.bout(identity, outcome)
	var data := Progress.data
	var tier := 1.0 + float(level)
	match outcome:
		"yielded":
			data.train(T.RYU, Q.CONTROL, 0.75, 5.0 * tier, false)
			data.train(-1, Q.OUTPUT, 0.75, 5.0 * tier)
			if identity.temper == WandererIdentity.Temper.PROUD:
				stay_left = minf(stay_left, 25.0) # Off to lick their wounds.
		"stopped":
			data.train(-1, Q.QUANTITY, 0.7, 3.0 * tier)
		"time":
			data.train(-1, Q.CONTROL, 0.7, 3.0 * tier)
	# Oboro may have something to say about a notable bout.
	var d := _director()
	if d and outcome != "abandoned" and d.has_method(&"on_wanderer_bout"):
		d.call(&"on_wanderer_bout", {"name": identity.given, "full_name": identity.full_name,
			"archetype": identity.archetype_name, "level": level, "outcome": outcome,
			"type": identity.nen_type, "ability": identity.design.ability_name if identity.design else ""})


## A client's puppet takes no blows of its own (the host's wanderer is the real one).
func take_strike(strike: Strike) -> DamageModel.Result:
	if net_puppet:
		var result := DamageModel.Result.new()
		_react(strike, result)
		return result
	return super(strike)


# --- Multiplayer ---------------------------------------------------------------------

## What a client needs to show them: position, facing, pose weights, aura.
func net_state() -> PackedFloat32Array:
	var p := global_position
	return PackedFloat32Array([p.x, p.y, p.z, facing, phase, life,
		_goal.post, _goal.seiza, _goal.fight, _goal.guard, _goal.bow,
		aura.mode, aura.intensity, health / maxf(profile.max_health, 1.0), act, _tell_u])


func net_apply(state: PackedFloat32Array) -> void:
	if state.size() < 16:
		return
	_net_state = state
	var at := Vector3(state[0], state[1], state[2])
	if _net_pos == Vector3.INF or at.distance_to(global_position) > 4.0:
		place(at, state[3])
	_net_pos = at
	_net_yaw = state[3]


func _puppet_step(delta: float) -> void:
	_time += delta
	if _net_state.size() < 16:
		return
	var before := global_position
	if _net_pos != Vector3.INF:
		global_position = global_position.lerp(_net_pos, 1.0 - exp(-10.0 * delta))
	var v := (global_position - before) / maxf(delta, 1e-4)
	velocity = Vector3(v.x, 0.0, v.z)
	facing = lerp_angle(facing, _net_yaw, 1.0 - exp(-10.0 * delta))
	visual.rotation.y = facing
	phase = int(_net_state[4]) as Phase
	life = int(_net_state[5]) as Life
	_set_goal({"post": _net_state[6], "seiza": _net_state[7], "fight": _net_state[8], "guard": _net_state[9],
		"bow": _net_state[10], "ik": _net_state[8]})
	var mode := int(_net_state[11])
	if mode != aura.mode:
		aura.force_mode(mode as AuraState.Mode)
	health = _net_state[13] * profile.max_health
	aura.step(delta)
	aura_view.intensity = aura.intensity
	aura_view.gyo_reveal = gyo_seen
	aura_view.sight = _sight()
	_step_body(delta)
	_step_observe(delta)
