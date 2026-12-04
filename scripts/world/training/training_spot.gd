class_name TrainingSpot
extends Node3D
## A place in the valley to practise on your own (see TrainingSpots). Walk up,
## press interact (X) when its prompt shows, and the spot takes over: it
## places the body (TrainingSpot holds locomotion, adds a pose layer), shows
## its gauge (TrainingHud) and reports the practice to NenProgress.train()
## with a strain that says how close to the limit it was. Stand up with
## interact again (where it doesn't use the key itself), a movement key or jump.
##
## Interact follows the shared nearest-target rule: a dummy in sparring
## range, Oboro in talking range, the sparring partner offering a bout or
## another spot nearer than this one take the key first.
##
## Others (wandering Nen users) use a spot through occupy() / release() and
## seat(); while someone occupies it the player's prompt says so.

signal session_started(who: Node)
signal session_ended(who: Node)

const T := NenProgress.Technique
const Q := NenProgress.Quality
const SPAR_RANGE := 2.6
const MENTOR_RANGE := 3.2

## TrainingSpots.KIND_*.
var kind: StringName
var title := ""
var kanji := ""
## Prompt verb ("sit", "stand under the falls").
var verb := "train"
## One line for the HUD while training.
var instruction := ""
## Interact reach (m, on the ground plane) from interact_point().
var reach := 1.8
## True if interact also stands up (false where the key is used to train).
var interact_ends := true
## Whoever trains here (the local player, or another Nen user), or null.
var occupant: Node
## The local player while they train here.
var player: Player
var session_time := 0.0
## Experience gained this session, per quality (shown in the HUD).
var gained := {Q.QUANTITY: 0.0, Q.OUTPUT: 0.0, Q.CONTROL: 0.0}
## 0..1 how well the practice is going right now (the HUD's quality readout).
var focus := 0.0
## Last strain reported (for suites).
var strain := 0.0

var _prompt: Label3D
var _mover := Callable(self, "_move_player")
var _overlay := Callable(self, "_pose_layer")
var _move_held := 0.0
var _entered := false
var _release_seen := false


func _ready() -> void:
	add_to_group(&"training_spot")
	_build()
	_prompt = Label3D.new()
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.font_size = 34
	_prompt.pixel_size = 0.0025
	_prompt.outline_size = 8
	_prompt.modulate = Color(0.92, 0.95, 1.0, 0.9)
	_prompt.visible = false
	add_child(_prompt)


# --- To override ------------------------------------------------------------------------

func _build() -> void:
	pass


## Where the trainee goes (world), and the yaw they face (model faces +Z).
func seat() -> Transform3D:
	return Transform3D(Basis.IDENTITY, global_position)


## Where the prompt is measured from (world).
func interact_point() -> Vector3:
	return seat().origin


## How another Nen user should hold themselves here: "seiza" (meditation
## stone, candle shrine), "palms" (standing under the falls), "lift" (boulders).
func pose_hint() -> StringName:
	return &"stand"


## For visitors that aren't the player (wanderers, the mentor): layers this
## spot's training pose onto `pose`, faded in by `w` (0..1), `t` seconds into
## their visit (drives breathing, the lift cycle). Call it from the visitor's
## ProceduralPose overlay while it occupies the spot (`occupy` / `release`),
## standing at `seat()`. Seated poses also want the body lowered by
## `visitor_drop(w)` (metres, add to the visual's y).
func visitor_pose(pose: ProceduralPose, w: float, t: float) -> void:
	if pose_hint() == &"seiza":
		StoryPoses.seiza(pose, w, sin(t * TAU / 7.0))


## How far a seated visitor's body sinks (metres, negative), for `visitor_pose`.
func visitor_drop(w: float) -> float:
	return -StoryPoses.SEIZA_DROP * w if pose_hint() == &"seiza" else 0.0


func _begin_session() -> void:
	pass


func _end_session() -> void:
	pass


func _session_step(_delta: float) -> void:
	pass


func _pose_layer(_pose: ProceduralPose, _delta: float) -> void:
	pass


## Draws the spot's gauge into `rect` of the HUD.
func draw_gauge(_canvas: Control, _rect: Rect2, _font: Font) -> void:
	pass


## The world position the prompt floats at.
func prompt_point() -> Vector3:
	return interact_point() + Vector3.UP * 1.9


# --- Occupancy (other Nen users) ------------------------------------------------------

func is_free() -> bool:
	return occupant == null or not is_instance_valid(occupant)


## Claims the spot for `who`. False if someone else has it.
func occupy(who: Node) -> bool:
	if not is_free() and occupant != who:
		return false
	occupant = who
	return true


func release(who: Node) -> void:
	if occupant == who:
		occupant = null


# --- Player sessions --------------------------------------------------------------------

var in_session: bool:
	get: return player != null


## Starts training here (the interact key, or a suite).
func begin(p: Player) -> bool:
	if in_session or not occupy(p):
		return false
	player = p
	session_time = 0.0
	focus = 0.0
	strain = 0.0
	for q: int in gained:
		gained[q] = 0.0
	_move_held = 0.0
	_entered = true
	_release_seen = not Input.is_action_pressed(&"interact")
	if p.combat:
		p.combat.cancel()
	p.take_movement(_mover)
	p.animator.pose.add_overlay(_overlay)
	_begin_session()
	TrainingHud.show_for(self)
	session_started.emit(p)
	return true


## Stands up and gives the body back.
func end() -> void:
	if not in_session:
		return
	var p := player
	_end_session()
	player = null
	release(p)
	if is_instance_valid(p):
		p.release_movement(_mover)
		if p.animator and p.animator.pose:
			p.animator.pose.remove_overlay(_overlay)
		p.set_body_pose(0.0, Vector3.ZERO)
	TrainingHud.hide_for(self)
	session_ended.emit(p)


func _exit_tree() -> void:
	end()


func _physics_process(delta: float) -> void:
	if not in_session:
		return
	if not is_instance_valid(player) or not player.has_movement_override():
		# Someone else took the body (a teleport, a story beat).
		end()
		return
	session_time += delta
	# No strikes while training (attack would throw one).
	if player.combat:
		player.combat.set(&"_suppress_until_msec", Time.get_ticks_msec() + 200)
	var moving := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back").length() > 0.5
	_move_held = _move_held + delta if moving and session_time > 0.6 else 0.0
	if _move_held > 0.15 or (Input.is_action_just_pressed(&"jump") and session_time > 0.6):
		end()
		return
	if not Input.is_action_pressed(&"interact"):
		_release_seen = true
	_session_step(delta)


## The default mover: eases the body onto the seat and holds it there.
func _move_player(delta: float) -> void:
	var s := seat()
	var target := s.origin
	var p := player.global_position
	player.velocity = Vector3.ZERO
	player.global_position = p.lerp(target, 1.0 - exp(-6.0 * delta))
	var forward := s.basis.z
	player.face(lerp_angle(player.visual.rotation.y, atan2(forward.x, forward.z), 1.0 - exp(-6.0 * delta)))


## True once the key that started the session has been let go (so holding
## it can mean something else).
func interact_fresh() -> bool:
	return _release_seen


# --- Reports ------------------------------------------------------------------------------

## Reports practice to the player's NenProgress (see NenProgress.train).
## Returns the experience gained.
func report(technique: int, quality: int, s: float, delta: float, tiring := false) -> float:
	strain = maxf(strain, s) if tiring else s
	if not in_session or player.nen == null or player.nen.progress == null:
		return 0.0
	var progress: NenProgress = player.nen.progress
	if technique >= 0 and not progress.is_unlocked(technique):
		technique = -1
	var gain := progress.train(technique, quality, s, delta, tiring)
	if quality >= 0:
		gained[quality] = float(gained.get(quality, 0.0)) + gain
	return gain


func rest(delta: float, depth: float) -> void:
	if in_session and player.nen and player.nen.progress:
		player.nen.progress.rest(delta, depth)


func tire(s: float, delta: float) -> void:
	if in_session and player.nen and player.nen.progress:
		player.nen.progress.tire(s, delta)


var sandbox: bool:
	get: return not in_session or player.nen == null or player.nen.progress == null or player.nen.progress.sandbox


func knows(technique: int) -> bool:
	return in_session and player.nen and player.nen.knows(technique)


# --- Prompt and interact --------------------------------------------------------------

func _process(_delta: float) -> void:
	var p := _local_player()
	var show := false
	if p and not in_session:
		show = claims(p)
	_prompt.visible = show
	if show:
		_prompt.global_position = prompt_point()
		if not is_free():
			_prompt.text = "%s is training here" % _occupant_name()
		else:
			_prompt.text = "%s  %s" % [Settings.hint(&"interact"), verb]


func _occupant_name() -> String:
	if occupant and "display_name" in occupant:
		return str(occupant.display_name)
	return "Someone"


func _local_player() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


## Flat distance from the player to this spot's interact point.
func distance_to_player(p: Node3D) -> float:
	var a := interact_point()
	var b := p.global_position
	return Vector2(a.x - b.x, a.z - b.z).length()


## True if this spot is the thing the player's interact would go to.
func claims(p: Player) -> bool:
	var mine := distance_to_player(p)
	if mine > reach or absf(p.global_position.y - interact_point().y) > 1.2:
		return false
	if p.has_movement_override():
		return false
	# Something in hand, or a prop within grabbing reach: interact is the hands'.
	var hands = p.combat.hands if p.combat else null
	if hands and (hands.holding or hands.get(&"_focus") != null):
		return false
	for other in get_tree().get_nodes_in_group(&"training_spot"):
		if other != self and other.in_session:
			return false
		if other != self and other.distance_to_player(p) < mine and other.distance_to_player(p) <= other.reach:
			return false
	var at := p.global_position
	for dummy in get_tree().get_nodes_in_group(&"training_dummy"):
		var d := dummy as Node3D
		if d and Vector2(d.global_position.x - at.x, d.global_position.z - at.z).length() <= SPAR_RANGE and not d.get(&"is_down"):
			return false
	for partner in get_tree().get_nodes_in_group(&"sparring_partner"):
		if partner.has_method(&"takes_interact") and partner.takes_interact(p):
			return false
	var scene := get_tree().current_scene
	var story := scene.get_node_or_null(^"Story") if scene else null
	if story and story.get(&"active"):
		if story.has_method(&"is_locked") and story.is_locked():
			return false
		if story.get(&"ui") and story.ui.dialogue.showing:
			return false
		var mentor := story.get(&"mentor") as Node3D
		if mentor and mentor.visible and Vector2(mentor.global_position.x - at.x, mentor.global_position.z - at.z).length() <= MENTOR_RANGE:
			return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"interact") or event.is_echo():
		return
	if in_session:
		if interact_ends and session_time > 0.4:
			end()
			get_viewport().set_input_as_handled()
		return
	var p := _local_player()
	if p and claims(p) and is_free():
		begin(p)
		get_viewport().set_input_as_handled()


static func smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
