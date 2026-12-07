class_name SparringPartner
extends CharacterBody3D
## Tsumugi, Oboro's other apprentice: a sparring partner who fights with Nen
## by the same rules as the player. Original character on the X Bot rig: a
## persimmon-dyed training top with the sleeves rolled to the elbow, charcoal
## trousers and sash, white hand wraps, a white headband whose tails stream
## behind, and a short tied-back tail of hair.
##
## Nen: its own AuraState / AuraFlow / NenStats, derived from an
## OpponentTier's NenProgress exactly as the player's are. It holds Ten,
## moves aura with Ryu into the limb that strikes and into the forearms when
## it guards, flares Ren when it commits to a heavy blow, can hide its Ryu
## with In and look with Gyo (adept), and throws a true Ko when it trusts it.
## Blows on it resolve through DamageModel against its live densities; its
## blows go through PlayerCombat.receive_strike.
##
## Body: the mentor's pipeline (AnimationTree over idle / walk / run, a
## ProceduralPose overlay for StoryPoses and OpponentPoses), with the player's
## CombatPose stance, guard, punches and Ko coil driven through the same
## ProceduralPose fields, and an OpponentLegIK after it that plants the feet
## where OpponentFootwork puts them. The brain (OpponentBrain) decides; this
## node carries it out and keeps it honest (telegraphs, reaction time).
##
## Bouts: in free training it waits at its spot holding a standing post; walk
## up and press interact to bow in. It yields at low health (steps back,
## kneels, bows). Trials drive it with begin_drill() / throw(). Each win
## trains her up a level; her level and a record of your bouts are saved
## (PartnerProgress, free training and the story apart), and three free
## wins at Adept earn her real bouts, at Master, from then on.
##
## Her Hatsu (OpponentHatsu, Raw Silk: Steady gets Spindle Line, Adept also
## Cocoon) runs the same carriers the player's composed Hatsu does: for them
## she exposes `animator.pose`, `aim_yaw`, `camera_rig` and hatsu_aim(). Its
## tell is the move's name spoken in full (her limitation) while she draws a
## filament off her wraps. OpponentNotebook keeps what she notices about your
## fighting; the brain turns it against you and the post-bout card says it.
## OpponentBarks gives her a few short lines (rarely).
##
## The information war (KnowledgeWatch, HatsuKnowledge): both of you learn
## each other's Hatsu as the bouts go (seen, felt, read with Gyo, a name
## heard), and it is remembered between bouts and sessions. What you know of
## her moves braces you against them, highlights their tells (TargetRead)
## and opens a counter window: a known move's tell is broken by any clean
## blow. What she knows of yours, she answers: she steps off a known tell,
## breaks a known hold sooner, takes known blows braced. An adept casts
## under In while a move matters (OpponentHatsu.cloak), probes before
## showing her own, saves her strongest, and fakes a tell you have learnt
## (begins the name, breaks it off at FEINT_AT, and hits the dodge).
##
## Defence as a skill (GuardState, the same rules as the player's): its guard
## wears with every blow it blocks (less with dense Ryu forearms) and breaks
## when worn out, the aura bursting off the forearms; timed to land with a
## blow it parries (by skill: a novice rarely, an adept sometimes, Oboro
## often but with a readable tell). The player's parry of its blow
## (on_parried) leaves it reeling: the counter window. It grabs a turtling
## opponent and throws them, and can be grabbed and thrown (breaking out if
## it reacts in time); clean hits launch it by `strike.knockback`, and each
## region and kind of blow has its own reaction (a head snap, a body fold, a
## leg buckle, the spin of a roundhouse, the lift of an uppercut). It kicks
## high, low and at the thigh (OpponentMoves holds the numbers), punishes
## the opponent's whiffed heavies and kicks, and leans its Ryu split
## (AuraFlow.set_bias) with the moment (OpponentBrain.choose_bias).
##
## Nen effects (NenEffects, from composed Hatsu) act on it as on the player:
## slowed it steps short and its moves come slower; bound it stands fast and
## strains; stunned it reels and drops what it was doing; compelled it is
## walked where it is steered; sealed its nodes are shut (Zetsu: no Ten, no
## Ren, no Gyo); a shield hardens its defence. With no effects on, nothing
## here changes. Steady and Adept fight a hold: they lean and thrash against
## a compel, and break a bind or compel weaker than they are with a Ren
## flare that costs a share of the reserve.

signal bout_started
## "yielded" (it gave the bout), "stopped" (the player was spent), "time"
## (the round clock ran out), "abandoned".
signal bout_ended(outcome: String)
## One of its blows finished: the result (null = missed), the zone aimed at, the move.
signal strike_resolved(result: DamageModel.Result, target: int, move: int)
signal hit_taken(result: DamageModel.Result)

const NAME := "Tsumugi"
const KANJI := "紬"
const MODEL := preload("res://assets/characters/xbot/xbot.glb")
const GI_SHADER := preload("res://assets/story/shaders/mentor_gi.gdshader")
const FOLEY := "res://assets/audio/foley/"
const R := AuraFlow.Region
const Move := OpponentBrain.Move
const Action := OpponentBrain.Action

enum Phase { WAITING, BOWING_IN, FIGHTING, YIELDING, BOWING_OUT, WALKING, DRILL }
enum Act { NONE, TELL, STRIKE, RECOVER, GUARD, STAGGER, SLIP, FEINT_BACK, HATSU_TELL, HATSU,
	PARRIED, HELD, GRAB_HOLD, CHECK }
const PHASE_NAMES := ["waiting", "bowing in", "fighting", "yielding", "bowing out", "walking", "drill"]
const ACT_NAMES := ["none", "tell", "strike", "recover", "guard", "stagger", "slip", "feint back", "hatsu tell", "hatsu",
	"parried", "held", "grab hold", "check"]
const LINE := OpponentHatsu.LINE
const COCOON := OpponentHatsu.COCOON
## Share of the reserve a Ren flare that breaks a hold costs.
const BREAK_COST := 0.12

## The blows as data (OpponentMoves): tells, damage, push, guard wear, kinds.
const TELL := OpponentMoves.TELL
const DAMAGE := OpponentMoves.DAMAGE
const IMPULSE := OpponentMoves.IMPULSE
## The thigh kick's timeline (s): chamber, extend, hold, retract (others in
## OpponentMoves.KICK_TIMES).
const KICK_TIMES: Array = OpponentMoves.KICK_TIMES[OpponentBrain.Move.KICK]
## Horizontal speed (m/s) a blow can shove the body at most, and seconds a
## broken guard leaves it reeling.
const MAX_SHOVE := 6.0
const GUARD_BREAK_REEL := 0.8
## Where on the target body a zone is (height above the feet, m).
const ZONE_HEIGHT := {R.HEAD: 1.62, R.TORSO: 1.18, R.LEFT_LEG: 0.52, R.RIGHT_LEG: 0.52}
const BODY_MASS := 70.0
const TALK_RANGE := 2.2
## Player health share below which the partner stops the bout.
const PLAYER_SPENT := 0.18

@export var level := OpponentTier.Level.NOVICE
## The highest level set_level allows. Tsumugi trains up to Adept through
## wins; past it only two ways: the challenge board (ChallengeBout) lifts the
## cap to MASTER for one bout and puts it back after, and in free training
## she earns it for good (PartnerProgress: three Adept wins).
var max_level := OpponentTier.Level.ADEPT
## Off for a challenge-board bout: a win there doesn't train her up (the
## board restores her own level afterwards).
var trains_up := true
## Her saved training (PartnerProgress: level, record, the earned Master),
## handed over by the PartnerSpawner before she enters the tree. Null for
## wanderers, Oboro and tests: then she levels as before, for the session.
## Kept per mode (free training / the story); bouts with trains_up off (the
## challenge board) and bouts with anyone but the local player never count.
var training: PartnerProgress
## Pins record_mode() (PartnerProgress.FREE / STORY) for tests; "" reads Progress.
var record_mode_override := ""
## What `training` made of the bout ending now (PartnerProgress.note_bout), for
## _on_yielded; {} otherwise.
var _noted := {}
## Seconds a bout lasts (0: no clock). When it runs out the bout ends on points.
@export var round_seconds := 0.0
## Where it waits between bouts, and the way it faces there.
@export var home := Vector3(16.6, 0, 13.2)
@export var home_yaw := deg_to_rad(-90.0)

## Where bouts gravitate to: a step out from the waiting spot.
var arena: Vector3:
	get: return home + Vector3(sin(home_yaw), 0.0, cos(home_yaw)) * 1.3

var profile: OpponentTier.Profile
var brain: OpponentBrain
var aura: AuraState
var flow: AuraFlow
var stats: NenStats
var health := 140.0
var phase := Phase.WAITING
var act := Act.NONE
var opponent: Node3D
var footwork := OpponentFootwork.new()
## The last of its own blows to land, and the last blow it took.
var last_result: DamageModel.Result
var last_taken: DamageModel.Result
## Wins of the player since the scene started (the partner levels up on a loss).
var bouts_lost := 0
## Off: in a bout it keeps its footwork and reflexes but decides nothing
## itself (scripted tests drive it with throw()).
var autonomous := true
## Her Hatsu (Raw Silk; no moves at Novice), what she notices about you, her voice.
var hatsu: OpponentHatsu
var notebook := OpponentNotebook.new()
## The information war of each bout, both ways (see the class comment).
var watch := KnowledgeWatch.new()
var barks: OpponentBarks
var round_left := 0.0
var bout_time := 0.0
## The card shown after the last bout ({} before any).
var last_card := {}
## What carriers read off their user (HatsuCarrier): her pose, the turn
## toward the aim, and a camera to jolt (hers reaches the player's view
## faintly when close). Deliberately no `combat`: NenTarget tells the player
## apart by camera_rig + combat.
var animator := _Body.new()
var camera_rig := _Rig.new()
var aim_yaw := NAN


class _Body:
	var pose: ProceduralPose


class _Rig:
	var user: Node3D
	var camera: Camera3D:
		get: return user.get_viewport().get_camera_3d() if user and user.is_inside_tree() else null

	func add_trauma(amount: float) -> void:
		if user:
			user.call(&"_forward_trauma", amount)

	func kick_fov(_amount: float) -> void:
		pass

var visual: Node3D
var model: Node3D
var skeleton: Skeleton3D
var pose: ProceduralPose
var legs: OpponentLegIK
var aura_view: OpponentAura
var tree: AnimationTree
var hud: BoutHud
var facing := 0.0

var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _plan: OpponentBrain.Plan
var _think := 0.0
var _since_attack := 10.0
var _circle := 1.0
var _wish := Vector3.ZERO
# The move in progress.
var _move := Move.JAB
var _target := R.HEAD
var _ko := false
var _tell := 0.5
var _act_time := 0.0
var _strike: StrikeMove
var _limb := R.LEFT_ARM
var _resolved := false
var _prev_point := Vector3.ZERO
var _prev_valid := false
var _feint_follow := false
var _feint_grab := false
var _drill := false
var _drill_spot := Vector3.ZERO
var _drill_distance := 1.3
var _tell_scale_override := -1.0
# Reflexes.
var _reflex_in := -1.0
var _reflex_heavy := false
var _guard_left := 0.0
# Nen.
var _ren_left := 0.0
var _gyo_left := 0.0
var _gyo_reveal := 0.0
var _gyo_called_msec := -100000
var _regen_wait := 0.0
# Look and feel (smoothed weights 0..1).
var _w := {"post": 1.0, "bow": 0.0, "seiza": 0.0, "fight": 0.0, "guard": 0.0, "coil": 0.0,
	"tell_jab": 0.0, "tell_heavy": 0.0, "tell_kick": 0.0, "kick": 0.0, "check": 0.0, "ik": 0.0,
	"spin": 0.0, "cocoon": 0.0, "parried": 0.0, "broken": 0.0, "held": 0.0, "clinch": 0.0,
	"cue": 0.0, "tell_grab": 0.0}
var _goal := {"post": 1.0, "bow": 0.0, "seiza": 0.0, "fight": 0.0, "guard": 0.0, "coil": 0.0,
	"tell_jab": 0.0, "tell_heavy": 0.0, "tell_kick": 0.0, "kick": 0.0, "check": 0.0, "ik": 0.0,
	"spin": 0.0, "cocoon": 0.0, "parried": 0.0, "broken": 0.0, "held": 0.0, "clinch": 0.0,
	"cue": 0.0, "tell_grab": 0.0}
var _tell_u := 0.0
var _coil := 0.0
var _kick_chamber := 0.0
var _kick_extend := 0.0
var _flinch := Vector3.ZERO
var _flinch_vel := Vector3.ZERO
var _head_snap := 0.0
var _head_snap_vel := 0.0
var _hip_push := Vector3.ZERO
var _locomotion := 0.0
var _walk_path: Array = []
var _sequence := 0
var _prompt: Label3D
var _tails: Array[Node3D] = []
var _tail_lift := 0.3
var _prev_head := Vector3.ZERO
var _away := 0.0
var _number_stack := 0
# Hatsu in progress, combinations, holds.
var _hatsu_id: StringName = &""
var _since_hatsu := 99.0
var _line_landed := false
var _combo: Array[int] = []
var _rhythm: Array[float] = []
var _combo_wait := -1.0
var _combo_target := R.HEAD
var _hold_time := 0.0
var _hold_tried := false
var _burst_free := 0.0
var _struggle_w := 0.0
var _struggle_local := Vector3.ZERO
# Reading the opponent over the bout.
var _their_striking := false
var _since_their_strike := 99.0
var _since_their_end := 99.0
var _after_pending := false
var _their_guard_seen := false
var _end_distance := 9.0
var _dist_slow := 3.0
var _their_ko_time := 0.0
var _their_ko_noted := false
var _their_in := false
var _their_gyo := false
var _watched_hatsu: Object
var _field_away := Vector3.ZERO
## A false tell (the name begun and broken off) and a cast under In.
var _hatsu_feint := false
var _tell_reflex_in := -1.0
## Share of a false tell spoken before it is broken off.
const FEINT_AT := 0.55
## Seconds the stagger lasts when a known tell is broken by a light blow.
const READ_BREAK := 0.45
## Who it is, for the HUD, the card and the banners. Wanderers (Wanderer, a
## subclass) set their own before entering the tree; Tsumugi keeps hers.
var display_name := NAME
var display_kanji := KANJI
var pronoun := "she"
## Joins "sparring_partner" (the trials and the dummies look for Tsumugi there).
var joins_partner_group := true

const P_LOCOMOTION := &"parameters/locomotion/blend_position"


func _ready() -> void:
	if joins_partner_group:
		add_to_group("sparring_partner")
	add_to_group("strike_target")
	add_to_group("nen_user")
	add_to_group("in_hidden")
	set_meta("surface", "cloth")
	_rng.randomize()
	collision_layer = 1
	collision_mask = 1
	var shape := CylinderShape3D.new()
	shape.radius = 0.3
	shape.height = 1.8
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3.UP * 0.9
	add_child(collision)

	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	model = MODEL.instantiate()
	model.name = "Model"
	visual.add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_build_animation()
	pose = ProceduralPose.new()
	pose.name = "ProceduralPose"
	skeleton.add_child(pose)
	pose.add_overlay(_overlay)
	legs = OpponentLegIK.new()
	legs.name = "LegIK"
	skeleton.add_child(legs)
	animator.pose = pose
	camera_rig.user = self
	_dress()
	hatsu = _make_hatsu()
	hatsu.name = "Hatsu"
	add_child(hatsu)
	hatsu.contact_made.connect(_on_silk_contact)
	barks = OpponentBarks.new()
	barks.name = "Barks"
	add_child(barks)
	watch.bind(self)
	watch.read_happened.connect(_on_read)
	TargetRead.ensure(get_tree())
	set_level(level)
	if training:
		_apply_record()
		var store := get_node_or_null(^"/root/Progress")
		if store and store.has_signal(&"replaced"):
			store.connect(&"replaced", _on_progress_replaced)
	aura_view = OpponentAura.new()
	aura_view.name = "Aura"
	add_child(aura_view)
	aura_view.flow = flow
	aura_view.setup(model)
	aura_view.sight = 1.0
	hud = BoutHud.new()
	hud.name = "BoutHud"
	hud.partner = self
	add_child(hud)
	footwork.planted.connect(_on_planted)
	place(home if home != Vector3.ZERO else global_position, home_yaw)


## Its fighting habits for a level (a subclass may season them).
func _make_profile(for_level: int) -> OpponentTier.Profile:
	return OpponentTier.profile(for_level)


## Its Hatsu driver (Tsumugi's Raw Silk; a subclass brings its own design).
func _make_hatsu() -> OpponentHatsu:
	return OpponentHatsu.new()


## Sets the partner's training (OpponentTier.Level) and resets its aura.
func set_level(new_level: int) -> void:
	level = clampi(new_level, 0, maxi(max_level, 0)) as OpponentTier.Level
	profile = _make_profile(level)
	brain = OpponentBrain.new(profile)
	stats = profile.stats
	aura = AuraState.new(stats)
	flow = AuraFlow.new(stats)
	flow.ko_spent.connect(func(charge: float) -> void: aura.spend(stats.ko_strike_cost * charge))
	health = profile.max_health
	brain.notebook = notebook
	if hatsu:
		hatsu.setup(self, aura, level)
	if aura_view:
		aura_view.flow = flow
		aura_view.ren_ceiling = stats.ren_ceiling


## Which of her saved records counts now: the story's in the
## apprenticeship, the free one otherwise (and with no Progress at all).
func record_mode() -> String:
	if not record_mode_override.is_empty():
		return record_mode_override
	var store := get_node_or_null(^"/root/Progress") if is_inside_tree() else null
	var data: Variant = store.get(&"data") if store else null
	if data is NenProgress and not (data as NenProgress).sandbox:
		return PartnerProgress.STORY
	return PartnerProgress.FREE


## Takes up her saved level for the mode in play (and the Master cap, once
## earned). Not mid-bout, mid-drill or while the challenge board has her.
func _apply_record() -> void:
	if training == null or in_bout or drilling or not trains_up:
		return
	var mode := record_mode()
	max_level = training.max_level_of(mode) as OpponentTier.Level
	var saved := training.level_of(mode)
	if saved != level:
		set_level(saved)


## A new apprenticeship or free training started (Progress.replaced): a new
## apprenticeship's Tsumugi starts over; either way she takes up that mode's level.
func _on_progress_replaced(data: NenProgress) -> void:
	if training and data and not data.sandbox:
		training.reset(PartnerProgress.STORY)
	_apply_record()


## Writes the bout that just ended into her saved record, when it counts
## (her own bout with the local player, not a board loan). Returns
## PartnerProgress.note_bout's answer ({} when it doesn't count).
func _note_bout(outcome: String) -> Dictionary:
	if training == null or not trains_up:
		return {}
	if opponent == null or not is_instance_valid(opponent) or not opponent.is_in_group(&"player"):
		return {}
	var noted := training.note_bout(record_mode(), level, outcome)
	return noted if bool(noted.get("counted", false)) else {}


var max_health: float:
	get: return profile.max_health

var in_bout: bool:
	get: return phase in [Phase.BOWING_IN, Phase.FIGHTING, Phase.YIELDING, Phase.BOWING_OUT]

## True while the partner is busy with a trial drill.
var drilling: bool:
	get: return phase == Phase.DRILL


## Drops whatever it is doing (bout, drill, walk) and stands at `at`, waiting.
func reset_to(at: Vector3, yaw: float) -> void:
	_sequence += 1
	_cancel_move()
	if hatsu:
		hatsu.cancel()
	_connect_opponent(false)
	_hold_player(false)
	watch.end()
	if hud:
		hud.show_bout(false)
	opponent = null
	phase = Phase.WAITING
	_tell_scale_override = -1.0
	_leave_fight_mode()
	_set_goal({"post": 1.0, "bow": 0.0, "seiza": 0.0})
	place(at, yaw)


## Places the partner at once.
func place(at: Vector3, yaw: float) -> void:
	global_position = at
	facing = yaw
	visual.rotation.y = yaw
	velocity = Vector3.ZERO
	_walk_path.clear()
	footwork.reset(at, yaw)
	reset_physics_interpolation()


# --- Contract with GyoVision / HUD ------------------------------------------------

## 0 = nobody looking with Gyo, 1 = full Gyo (GyoVision, every frame).
func set_gyo_reveal(t: float) -> void:
	_gyo_reveal = clampf(t, 0.0, 1.0)
	_gyo_called_msec = Time.get_ticks_msec()


func get_aura_flow() -> AuraFlow:
	return flow


func get_aura_state() -> AuraState:
	return aura


## How much of the partner's aura the player sees through its In right now.
var gyo_seen: float:
	get: return _gyo_reveal if Time.get_ticks_msec() - _gyo_called_msec < 250 else 0.0


# --- Bouts ---------------------------------------------------------------------

## Bows in with `who` and starts a bout.
func start_bout(who: Node3D) -> void:
	if who == null or drilling or (in_bout and phase != Phase.BOWING_OUT):
		return
	if phase == Phase.BOWING_OUT:
		hud.show_bout(false)
	opponent = who
	_sequence += 1
	var id := _sequence
	phase = Phase.BOWING_IN
	act = Act.NONE
	health = profile.max_health
	aura.force_mode(AuraState.Mode.TEN)
	aura.reserve = stats.reserve_max
	guard.reset()
	_whiff_left = 0.0
	_whiff_at = -10.0
	_their_guard_time = 0.0
	_their_guard_broken_left = 0.0
	_predict_at = -1.0
	winded = false
	_connect_opponent(true)
	hud.show_bout(true)
	hud.hide_card()
	hud.banner("礼", "bow")
	notebook.reset()
	notebook.she_used_in = profile.uses_in
	barks.reset()
	hatsu.cloak = _base_cloak()
	_tell_reflex_in = -1.0
	if who.is_in_group(&"player"):
		watch.begin(who)
		if watch.mine and watch.mine.known_any():
			barks.say(&"remember_you", true)
	bout_time = 0.0
	round_left = round_seconds
	_since_hatsu = 99.0
	_combo.clear()
	_their_striking = false
	_after_pending = false
	_hold_player(true)
	_face_now(who.global_position)
	_set_goal({"post": 0.0, "bow": 0.0, "fight": 0.0, "ik": 0.0})
	await _wait(0.35)
	if id != _sequence:
		return
	_goal.bow = 1.0
	Sfx.play_at(FOLEY + "cloth/light", global_position + Vector3.UP * 1.2, &"Body", -12.0)
	await _wait(1.0)
	if id != _sequence:
		return
	# Her own Master bouts (earned, not the board's loan) open on their own line.
	barks.say(&"bow_in_real" if training and trains_up and level == OpponentTier.Level.MASTER \
		and barks.can_say(&"bow_in_real", true) else &"bow_in", true)
	if id != _sequence:
		return
	_goal.bow = 0.0
	await _wait(0.45)
	if id != _sequence:
		return
	_hold_player(false)
	# Step back out to distance and come up into the stance.
	_enter_fight_mode()
	hud.banner("始め", "begin")
	phase = Phase.FIGHTING
	_think = 0.6
	_since_attack = 0.0
	bout_started.emit()


## Ends the bout. `outcome` as in bout_ended.
func end_bout(outcome: String) -> void:
	if not in_bout:
		return
	_sequence += 1
	var id := _sequence
	_cancel_move()
	hatsu.cancel()
	hatsu.cloak = _base_cloak()
	_connect_opponent(false)
	_hold_player(false)
	var card := make_card(outcome)
	_noted = _note_bout(outcome)
	watch.end()
	if outcome != "yielded":
		phase = Phase.BOWING_OUT
		_leave_fight_mode()
		match outcome:
			"stopped": hud.banner("止め", "enough")
			"time": hud.banner("時間", "time")
			_: hud.banner("止め", "bout over")
		if outcome == "stopped":
			barks.say(&"won", true)
		await _wait(0.6)
		if id != _sequence:
			return
		if opponent and is_instance_valid(opponent):
			_face_target_yaw(opponent.global_position)
		_goal.bow = 1.0
		await _wait(0.9)
		_goal.bow = 0.0
		if id != _sequence:
			return
	else:
		# The yield was its bow: the bout is over, and the beat until it walks
		# off is the bow-out. (_yield set FIGHTING only so this sees a bout;
		# left there, the yielded body fought on for the beat and the next
		# blow yielded it again, or on the island killed it.)
		phase = Phase.BOWING_OUT
		bouts_lost += 1
	hud.show_bout(false)
	if outcome == "yielded":
		_on_yielded(card)
	_noted = {}
	last_card = card
	if outcome != "abandoned":
		hud.show_card(card)
	bout_ended.emit(outcome)
	print("[partner] bout ended: %s (level %s, health %.0f)" % [outcome, OpponentTier.NAMES[level], health])
	await _wait(1.2)
	if id != _sequence:
		return
	opponent = null
	_walk_home()


## It gave the bout: Tsumugi trains up a level (and her Hatsu may grow).
## With saved training, what it noted of this bout (`_noted`, from
## PartnerProgress.note_bout) decides: up to Adept as always, and on the
## earned third Adept win she asks for a real bout and goes to Master.
## Without one, she climbs to Adept for the session.
func _on_yielded(card: Dictionary) -> void:
	if not trains_up:
		return
	var to := level + 1 if level < OpponentTier.Level.ADEPT else level
	var asked := false
	if not _noted.is_empty():
		to = int(_noted.level)
		asked = bool(_noted.asked)
	if to == level:
		return
	if asked:
		max_level = OpponentTier.Level.MASTER
	var before := level
	set_level(to)
	health = 1.0 # Climbs back up as it recovers.
	card["tier"] = [before, level]
	var learnt: Array[String] = []
	for move_id in OpponentHatsu.ids_for(level):
		if not move_id in OpponentHatsu.ids_for(before):
			learnt.append(OpponentHatsu.MOVE_IDS[move_id])
	card["unlocked"] = learnt
	barks.say(&"ask_real" if asked else &"tier_up", true)


## Trials: holds the partner at `spot`, squared up to `who`, in its stance,
## with no will of its own: it only throws what throw() asks for.
func begin_drill(who: Node3D, spot: Vector3, distance := 1.3) -> void:
	_sequence += 1
	if in_bout:
		_connect_opponent(false)
		hud.show_bout(false)
	opponent = who
	_drill_spot = spot
	_drill_distance = distance
	phase = Phase.DRILL
	act = Act.NONE
	health = profile.max_health
	aura.force_mode(AuraState.Mode.TEN)
	aura.reserve = stats.reserve_max
	_walk_path.clear()
	_enter_fight_mode()


## Ends a drill and walks back to the waiting spot.
func end_drill() -> void:
	if phase != Phase.DRILL:
		return
	_cancel_move()
	_leave_fight_mode()
	_tell_scale_override = -1.0
	opponent = null
	_walk_home()


## Trials: throws `move` at `target` (a zone: HEAD, TORSO or LEFT_LEG) with a
## tell of `tell` seconds (< 0 = the tier's own). strike_resolved fires when
## it has landed or missed.
func throw(move: int, target: int, tell := -1.0) -> void:
	if act != Act.NONE and act != Act.GUARD:
		_cancel_move()
	_tell_scale_override = tell
	_start_move(move, target, false)


## Walks to a point (trials: where Oboro wants it), dropping any bout or drill.
func walk_to(point: Vector3) -> void:
	if in_bout:
		_connect_opponent(false)
		_hold_player(false)
		hud.show_bout(false)
	_sequence += 1
	_cancel_move()
	opponent = null
	phase = Phase.WALKING
	_walk_path = [point]
	_leave_fight_mode()


func is_walking() -> bool:
	return not _walk_path.is_empty()


# --- Frame -------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return
	_time += delta
	_step_nen(delta)
	_step_guard(delta)
	var fx := NenEffects.find(self)
	if _down_t >= 0.0:
		_step_down(delta)
	else:
		_step_phase(delta)
	_step_held(fx, delta)
	# Slowed: tells and blows come slower too, not only the feet.
	_step_act(delta * (lerpf(1.0, fx.speed_scale(), 0.6) if fx and fx.can_act() else 1.0))
	hatsu.tick(delta)
	_step_air_and_wall(delta)
	_move_body(delta)
	_step_body(delta)
	_update_prompt()


func _step_phase(delta: float) -> void:
	match phase:
		Phase.WAITING:
			_step_waiting(delta)
		Phase.FIGHTING:
			_step_fight(delta)
		Phase.DRILL:
			_step_drill(delta)
		Phase.WALKING:
			_step_walk(delta)
		Phase.YIELDING:
			pass # Its own steps (see _yield).
		_:
			_wish = Vector3.ZERO


## While Nen holds it (stunned, fully bound, taken over): no blows, no
## guard, no reflexes. Stunned, it reels.
func _step_held(fx: NenEffects, delta: float) -> void:
	if fx == null or fx.can_act():
		return
	if act == Act.TELL or act == Act.STRIKE or act == Act.GUARD or act == Act.FEINT_BACK:
		if act == Act.GUARD:
			_drop_guard_quiet()
		else:
			_cancel_move()
	_reflex_in = -1.0
	if fx.has(&"stun"):
		if act != Act.STAGGER:
			act = Act.STAGGER
			_act_time = 0.0
		_stagger_time = maxf(_stagger_time, _act_time + fx.time_left(&"stun"))
		var t := _time
		_flinch_vel += Vector3(sin(t * 23.0) * 40.0, sin(t * 17.0) * 30.0, cos(t * 19.0) * 25.0) * delta * 6.0
		_head_snap_vel += sin(t * 29.0) * 120.0 * delta


## NenEffects hook: a stun lands.
func on_nen_stun() -> void:
	if act == Act.STRIKE and OpponentMoves.is_kick(_move):
		_plant_kick()
	_cancel_move()
	act = Act.STAGGER
	_act_time = 0.0
	_stagger_time = 0.3
	_head_snap_vel += 180.0


## A Nen shove (knockback, pull, a heavy aura's weight): moves the body and
## jolts it the way the push went.
func nen_push(impulse: Vector3) -> void:
	var push := impulse / BODY_MASS
	velocity += Vector3(push.x, 0.0, push.z)
	var local := visual.global_basis.inverse() * impulse.normalized() if impulse.length_squared() > 1e-6 else Vector3.ZERO
	var force := clampf(impulse.length() / 120.0, 0.1, 1.4)
	_flinch_vel += Vector3(-local.z * 160.0, local.x * 120.0, -local.x * 90.0) * force
	footwork.urgency = 2.0


func _drop_guard_quiet() -> void:
	act = Act.NONE
	flow.clear_ryu()


func _sealed() -> bool:
	var fx := NenEffects.find(self)
	return fx != null and fx.has(&"seal")


func _step_nen(delta: float) -> void:
	var usable := (aura.mode == AuraState.Mode.TEN or aura.mode == AuraState.Mode.REN) and not aura.is_exhausted
	_flare_pose = maxf(0.0, _flare_pose - delta)
	if _armour_left > 0.0:
		# Ren held as armour (or as the brace against theirs): kept up while
		# it lasts and the AP allows.
		_armour_left -= delta
		if aura.is_exhausted or aura.reserve < stats.reserve_max * 0.12 or _sealed() or not in_bout or winded:
			_armour_left = 0.0
		elif aura.mode != AuraState.Mode.REN:
			if aura.set_mode(AuraState.Mode.REN):
				aura.ren_drive = 0.6
		_ren_left = maxf(_ren_left, minf(_armour_left, 0.3))
	if _ren_left > 0.0:
		_ren_left -= delta
		if _ren_left <= 0.0 and aura.mode == AuraState.Mode.REN:
			aura.set_mode(AuraState.Mode.TEN)
	if _gyo_left > 0.0:
		_gyo_left -= delta
		if _gyo_left <= 0.0:
			flow.gyo = false
	flow.step(delta, aura.intensity, usable)
	aura.technique_drain = flow.drain_per_second() + (hatsu.drain_per_second() if hatsu else 0.0)
	aura.step(delta)
	aura.strain = move_toward(aura.strain, 0.0, delta * 0.7)
	if not in_bout and phase != Phase.DRILL:
		# Between bouts it rests: Ten, recovering.
		aura.reserve = minf(stats.reserve_max, aura.reserve + stats.regen * 3.0 * delta)
	_regen_wait = maxf(0.0, _regen_wait - delta)
	if _regen_wait <= 0.0 and phase != Phase.YIELDING:
		var rate := 2.0 if in_bout else 25.0
		health = minf(profile.max_health, health + rate * delta)
	aura_view.intensity = aura.intensity
	aura_view.in_hidden = 1.0 if profile.uses_in and in_bout else 0.0
	aura_view.gyo_reveal = gyo_seen
	aura_view.eyes = flow.gyo_strength
	aura_view.sight = _sight()


## GuardState follows the act (the guard is up exactly while act is GUARD);
## a parry it has decided on raises the guard fresh at the planned moment,
## so the blow lands inside the window. Also the timers of what it reads in
## the opponent (a whiff, a broken guard) and the Ryu split it leans into.
func _step_guard(delta: float) -> void:
	if _predict_at >= 0.0 and _time >= _predict_at:
		_predict_at = -1.0
		if (act == Act.NONE or act == Act.GUARD or (act == Act.RECOVER and not heavy_open())) and phase == Phase.FIGHTING:
			guard.set_guarding(false, _time)
			_raise_guard(0.4)
			if profile.reflex_cost > 0.0:
				aura.spend(profile.reflex_cost)
	if _parry_at >= 0.0 and _time >= _parry_at:
		_parry_at = -1.0
		if act == Act.NONE or act == Act.GUARD or act == Act.RECOVER:
			guard.set_guarding(false, _time)
			_raise_guard(0.45)
	guard.set_guarding(act == Act.GUARD, _time)
	guard.step(delta, _time)
	if act == Act.GUARD and guard.is_broken(_time):
		_drop_guard_quiet()
	_whiff_left = maxf(0.0, _whiff_left - delta)
	_their_guard_broken_left = maxf(0.0, _their_guard_broken_left - delta)
	# The Ryu split: the plan's lean, braced while guarding, let go while
	# reeling or held (no will in it then).
	var lean := _bias_want if in_bout and phase == Phase.FIGHTING else 0.0
	if act == Act.GUARD or act == Act.CHECK:
		lean = minf(lean, -0.55 * profile.bias_skill)
	elif act == Act.PARRIED or act == Act.HELD or _down_t >= 0.0:
		lean = 0.0
	elif act == Act.TELL or act == Act.STRIKE:
		lean = maxf(lean, 0.3 * profile.bias_skill)
	if flow.has_method(&"set_bias"):
		flow.call(&"set_bias", lean)


## How much of its aura the player can see at all (nodes open).
func _sight() -> float:
	var player := _player()
	if player == null or not ("nen" in player):
		return 1.0
	var progress: NenProgress = player.nen.progress
	return 1.0 if progress == null or progress.awakened else 0.0


func _step_waiting(_delta: float) -> void:
	_wish = Vector3.ZERO
	_set_goal({"post": 1.0, "fight": 0.0, "guard": 0.0, "ik": 0.0, "bow": _goal.bow})
	_face_target_yaw_raw(home_yaw)


func _step_walk(_delta: float) -> void:
	if _walk_path.is_empty():
		phase = Phase.WAITING if global_position.distance_to(home) < 0.6 else phase
		_wish = Vector3.ZERO
		return
	var target: Vector3 = _walk_path[0]
	var to := target - global_position
	to.y = 0.0
	if to.length() < 0.15:
		_walk_path.pop_front()
		if _walk_path.is_empty():
			_wish = Vector3.ZERO
			if target.distance_to(home) < 0.3:
				phase = Phase.WAITING
		return
	var slow := clampf(to.length() / 0.8, 0.35, 1.0)
	_wish = to.normalized() * 1.45 * slow


func _step_fight(delta: float) -> void:
	var player := opponent
	if player == null or not is_instance_valid(player):
		end_bout("abandoned")
		return
	var distance := _flat_distance(player.global_position)
	_away = _away + delta if distance > 9.0 else 0.0
	if _away > 2.0:
		end_bout("abandoned")
		return
	var combat: Object = player.get(&"combat")
	if combat and combat.get(&"health") != null and combat.health / maxf(combat.max_health, 1.0) < PLAYER_SPENT:
		end_bout("stopped")
		return
	bout_time += delta
	_since_hatsu += delta
	_step_winded()
	if round_seconds > 0.0:
		round_left -= delta
		if round_left <= 0.0:
			round_left = 0.0
			end_bout("time")
			return
	if (act == Act.HATSU_TELL or act == Act.HATSU) and not is_nan(aim_yaw):
		_face_target_yaw_raw(aim_yaw)
	else:
		_face_target_yaw(player.global_position)
	_since_attack += delta
	_read_opponent(player, distance, delta)
	watch.step(delta)
	_step_hold(delta)
	if _tell_reflex_in >= 0.0:
		_tell_reflex_in -= delta
		if _tell_reflex_in < 0.0:
			_answer_their_tell()
	if _reflex_in >= 0.0:
		_reflex_in -= delta
		if _reflex_in < 0.0:
			_do_reflex()
	if act != Act.NONE and act != Act.GUARD:
		_wish = _act_wish(distance)
		return
	if not NenEffects.can_act_of(self):
		_wish = Vector3.ZERO
		return
	# The next blow of a combination, on its beat.
	if _combo_wait >= 0.0 and act == Act.NONE:
		_combo_wait -= delta
		if _combo_wait < 0.0 and not _combo.is_empty():
			if distance < profile.reach + 0.8:
				_start_move(_combo.pop_front(), _combo_target, false, true)
				_tell *= 0.5
				_wish = _act_wish(distance)
				return
			_combo.clear()
			_rhythm.clear()
	_think -= delta
	if autonomous and (_think <= 0.0 or _plan == null):
		_think = profile.think * _rng.randf_range(0.8, 1.25) * (1.4 if winded else 1.0)
		_plan = brain.decide(_seen(), _own())
		_circle = _plan.circle
		_bias_want = _plan.bias
		match _plan.action:
			Action.ATTACK:
				if act != Act.GUARD or _guard_left < 0.15:
					_start_move(_plan.move, _plan.target, _plan.ko, false, _plan.charge)
					_combo = _plan.combo.duplicate()
					_rhythm = _plan.rhythm.duplicate()
					_combo_target = _plan.target
					if _plan.reason == "ko is bare" and brain.habit(&"ko_tell") > 0.5:
						barks.say(&"counter_ko")
			Action.GYO:
				_look_with_gyo()
				if brain.habit(&"in_user") > 0.5:
					barks.say(&"counter_in")
			Action.HATSU:
				if act == Act.NONE:
					_start_hatsu(_plan.hatsu, _plan.feint_hatsu, _plan.cloak)
			Action.RETREAT:
				if _plan.reason == "out of the field":
					barks.say(&"counter_field")
			Action.FLARE:
				if act == Act.NONE or act == Act.GUARD:
					_do_flare()
		if _plan.armour:
			_armour_left = maxf(_armour_left, ARMOUR_TIME)
		if _plan.guard and act == Act.NONE:
			_raise_guard(0.7)
			if brain.habit(&"ranged") > 0.5:
				barks.say(&"counter_ranged")
	_wish = _neutral_wish(distance) if autonomous else Vector3.ZERO


## MASTER: below profile.winded_at of its reserve it fights winded (slower
## eyes and decisions, no flares, no Ken, no Ko) until it has breathed back
## above it with a margin. It shows: the aura sags and a word comes up once.
func _step_winded() -> void:
	if profile.winded_at <= 0.0:
		winded = false
		return
	var ratio := aura.reserve_ratio
	if not winded and ratio < profile.winded_at:
		winded = true
		notebook.winded += 1
		NenEffectCaption.spawn(self, global_position + Vector3.UP * 2.05, "WINDED", Color(0.8, 0.86, 0.95))
		if aura_view:
			aura_view.burst(0.12)
	elif winded and ratio > profile.winded_at + 0.12:
		winded = false


func _step_drill(_delta: float) -> void:
	var player := opponent
	if player == null or not is_instance_valid(player):
		end_drill()
		return
	_face_target_yaw(player.global_position)
	if act == Act.TELL or act == Act.STRIKE:
		_wish = _act_wish(_flat_distance(player.global_position))
		return
	# Hold the drill spot.
	var to := _drill_spot - global_position
	to.y = 0.0
	_wish = to.limit_length(0.6) * 3.0 if to.length() > 0.05 else Vector3.ZERO


## Footwork in neutral: keep the distance, circle, step in or out.
func _neutral_wish(distance: float) -> Vector3:
	var to := opponent.global_position - global_position
	to.y = 0.0
	var toward := to.normalized() if to.length() > 0.01 else Vector3.FORWARD
	var side := toward.cross(Vector3.UP) * _circle
	var speed := profile.speed
	var want := profile.outside
	var action := _plan.action if _plan else Action.HOLD
	match action:
		Action.APPROACH:
			want = profile.outside - 0.3
		Action.RETREAT:
			want = profile.outside + 0.8
	var radial := clampf((distance - want) * 2.2, -1.0, 1.0)
	var off := arena - global_position
	off.y = 0.0
	# Out of their field: away from its middle, not only from them, and round
	# it toward the open mat (straight out may be into a wall). Never drawn
	# back in toward them while doing it.
	var escaping := _plan != null and _plan.reason == "out of the field" and _field_away.length_squared() > 0.0
	if escaping:
		radial = minf(radial, 0.0)
	var wish := toward * radial * speed
	if escaping:
		var around := _field_away.cross(Vector3.UP)
		if around.dot(off) < 0.0:
			around = -around
		wish += (_field_away + around * 0.7) * speed
	if action == Action.CIRCLE or action == Action.GYO:
		wish += side * speed * 0.55
	# Keep the bout on the open corner of the mat: drift back toward it
	# (not while getting out of a field: that pull would hold her in it).
	if off.length() > 1.6 and not escaping:
		wish += off.normalized() * minf(off.length() - 1.6, 1.0) * speed * 0.6
	if act == Act.GUARD:
		wish *= 0.4
	return wish


## Footwork while a move runs: step in to range during the tell and the blow.
func _act_wish(distance: float) -> Vector3:
	var to := opponent.global_position - global_position
	to.y = 0.0
	var toward := to.normalized() if to.length() > 0.01 else Vector3.FORWARD
	match act:
		Act.TELL:
			var want: float = profile.reach + OpponentMoves.STANCE_OFFSET.get(_move, 0.0)
			if _move == Move.GRAB:
				want = OpponentMoves.GRAB_REACH - 0.35
			return toward * clampf((distance - want) * 3.0, -1.0, 1.0) * profile.speed * 0.9
		Act.STRIKE:
			if OpponentMoves.is_kick(_move):
				var stand: float = profile.reach + minf(0.0, OpponentMoves.STANCE_OFFSET.get(_move, 0.0))
				return toward * clampf((distance - stand) * 2.0, -0.5, 1.2 if _move == Move.HIGH_KICK else 0.5)
			if _move == Move.GRAB:
				return toward * clampf((distance - 0.6) * 4.0, -0.5, 2.2)
			return toward * _lunge() + toward * clampf((distance - profile.reach + 0.1) * 2.0, -0.4, 0.6)
		Act.RECOVER, Act.FEINT_BACK:
			return -toward * 1.4
		Act.SLIP:
			return -toward * 3.4 * (1.0 - clampf(_act_time / 0.3, 0.0, 1.0)) + toward.cross(Vector3.UP) * _circle * 0.8
		Act.STAGGER, Act.PARRIED, Act.CHECK:
			return Vector3.ZERO
		Act.HELD:
			# Pulled in front of whoever holds it.
			if _held_by and is_instance_valid(_held_by):
				var spot := _held_by.global_position + _forward_of(_held_by) * 0.72
				var to_spot := spot - global_position
				to_spot.y = 0.0
				return to_spot.limit_length(1.0) * 6.0
			return Vector3.ZERO
		Act.GRAB_HOLD:
			return Vector3.ZERO
		Act.HATSU_TELL:
			# Saying the name she gives a little ground, never steps in.
			return -toward * (0.5 if distance < profile.reach + 1.0 else 0.0)
	return Vector3.ZERO


func _lunge() -> float:
	if _strike == null:
		return 0.0
	var t := _act_time
	var u := (t - _strike.windup * 0.6) / (_strike.windup * 0.4 + _strike.extend)
	if u <= 0.0 or u >= 1.0:
		return 0.0
	return _strike.lunge_speed * sin(u * PI)


func _move_body(delta: float) -> void:
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	var fighting := phase == Phase.FIGHTING or phase == Phase.DRILL
	var accel := 9.0 if fighting else 6.0
	if act == Act.STAGGER or act == Act.SLIP:
		accel = 5.0
	if _down_t >= 0.0:
		accel = 6.0 if _down_t > DOWN_FALL else 3.5 # A slide on the back.
	var wish := _wish
	var fx := NenEffects.find(self)
	if fx:
		# Its own legs, slowed or held; a puppet's steering on top, which a
		# trained body fights off in part (it digs its heels in).
		var steer := fx.compel_velocity()
		var resist := profile.compel_resist if fx.compel_strength() > 0.0 else 0.0
		wish = wish * fx.speed_scale() + steer * (1.0 - resist)
		if steer.length_squared() > 1e-4:
			accel = maxf(accel, 12.0)
		elif fx.speed_scale() < 0.05:
			accel = maxf(accel, 14.0) # Bound: it stops where it stands.
	if _airborne:
		accel = 1.5 # In the air: the launch carries it, the feet don't.
	planar = planar.move_toward(wish, accel * delta)
	# A launch (strike.knockback with lift) keeps its rising speed for the
	# frame it leaves the floor; otherwise the floor pins it.
	var rising := velocity.y > 0.05
	var gravity := 20.0
	if _launched:
		gravity = LAUNCH_GRAVITY * Strike.juggle_gravity_scale(_juggled)
	velocity = Vector3(planar.x, velocity.y - gravity * delta if (not is_on_floor() or rising) else -0.5, planar.z)
	move_and_slide()
	if _airborne and is_on_floor() and velocity.y <= 0.0:
		_airborne = false
		_on_landed_from_launch()
	if not fighting:
		var speed := Vector3(velocity.x, 0, velocity.z).length()
		if speed > 0.2:
			facing = lerp_angle(facing, atan2(planar.x, planar.z), 1.0 - exp(-6.0 * delta))
	visual.rotation.y = facing


# --- Moves -----------------------------------------------------------------------------

func _start_move(move: int, target: int, ko: bool, from_combo := false, charge := false) -> void:
	if not from_combo:
		_combo.clear()
		_rhythm.clear()
		_combo_wait = -1.0
	_move = move
	_target = target
	# Ko goes into whichever limb throws it: the fist of a heavy, or the
	# kicking leg (a Ko-kick).
	_ko = ko and (move == Move.HEAVY or OpponentMoves.is_kick(move))
	_charge = charge and move == Move.HEAVY and not _ko
	act = Act.TELL
	_act_time = 0.0
	_resolved = false
	_missed = false
	_prev_valid = false
	_guard_left = 0.0
	var scale := profile.tell_scale
	_tell = TELL[move] * scale if _tell_scale_override < 0.0 else _tell_scale_override
	_feint_follow = false
	match move:
		Move.JAB:
			_limb = R.LEFT_ARM
			_strike = _jab_move()
		Move.HEAVY:
			_limb = R.RIGHT_ARM
			_strike = _heavy_move(_ko, _charge)
			if _charge:
				# Held long and coiled: the wind-up is the tell.
				_tell = TELL[Move.HEAVY] * scale * 1.9
		Move.KICK, Move.LOW_KICK, Move.HIGH_KICK:
			_limb = R.RIGHT_LEG
			_strike = _kick_move(move)
			if _ko:
				_tell *= 1.35 # Gathering the Ko into the leg shows.
		Move.LAUNCH:
			_limb = R.RIGHT_ARM
			_strike = _launch_move()
		Move.AIR:
			_limb = R.RIGHT_ARM
			_strike = _air_move()
		Move.GRAB:
			_limb = R.LEFT_ARM
			_strike = null
		Move.FEINT:
			_limb = R.RIGHT_ARM
			_strike = null
			_tell = TELL[Move.HEAVY] * scale * 0.55
	# Aura leads the body: it starts flowing into the limb with the tell. A feint
	# moves the body only, which is how Gyo catches it.
	if move != Move.FEINT:
		if _ko:
			flow.clear_ryu()
			flow.ko_region = _limb
			flow.ko_held = true
		elif move == Move.GRAB:
			flow.set_ryu_split({R.LEFT_ARM: profile.strike_ryu * 0.5, R.RIGHT_ARM: profile.strike_ryu * 0.5})
		else:
			flow.set_ryu(_limb, profile.strike_ryu)
		NenSfx.play(&"ryu_whoosh", self, -2.0, 0.9 if move == Move.HEAVY else 1.05)
	Sfx.play_at(FOLEY + "scuff/tatami", global_position, &"Body", -16.0)


func _jab_move() -> StrikeMove:
	var m := StrikeMove.jab()
	m.windup = 0.09
	m.extend = 0.085
	m.hold = 0.07
	m.recover = 0.24
	m.lunge_speed = 1.6
	m.damage = DAMAGE[Move.JAB]
	m.impulse = IMPULSE[Move.JAB]
	return m


## The heavy's timing (built on the Ko's). Only a charged one (`ko`) keeps
## the Ko's knockdown; a plain heavy floors the player only as hard as any
## blow would (PlayerCombat.knockdown_damage), or every clean one would.
func _heavy_move(ko := false, charged := false) -> StrikeMove:
	if charged:
		# A charged heavy is a power straight released from the coil (the
		# pose reads ProceduralPose.heavy_charge for its start).
		var c := StrikeMove.heavy_straight()
		c.windup = 0.12
		c.damage = DAMAGE[Move.HEAVY] * 1.35
		c.impulse = IMPULSE[Move.HEAVY] * 1.3
		c.knockdown_damage = 0.0
		return c
	var m := StrikeMove.ko()
	m.windup = 0.1
	m.extend = 0.12
	m.hold = 0.14
	m.recover = 0.42
	m.lunge_speed = 2.4
	m.damage = DAMAGE[Move.HEAVY]
	m.impulse = IMPULSE[Move.HEAVY]
	if not ko:
		m.knockdown_damage = 0.0
	return m


## The launcher: a rising rear uppercut that lifts a clean hit off its feet.
func _launch_move() -> StrikeMove:
	var m := StrikeMove.uppercut()
	m.windup = 0.12
	m.damage = DAMAGE[Move.LAUNCH]
	m.impulse = IMPULSE[Move.LAUNCH]
	m.knockdown_damage = 0.0
	return m


## The air follow-up: hopped up after the launched body, a rising rear
## straight thrown on the way up (ProceduralPose.airborne tucks the legs).
func _air_move() -> StrikeMove:
	var m := StrikeMove.cross()
	m.windup = 0.14
	m.extend = 0.09
	m.hold = 0.08
	m.recover = 0.3
	m.lunge_speed = 1.2
	m.damage = DAMAGE[Move.AIR]
	m.impulse = IMPULSE[Move.AIR]
	return m


## A kick as a StrikeMove when the player's moves know it (agent A's
## StrikeMove factories: low_kick, roundhouse), so receivers read its id and
## kind; null otherwise (receivers then go by Strike.kind).
func _kick_move(move: int) -> StrikeMove:
	var id: StringName = OpponentMoves.ID.get(move, &"kick")
	var probe := StrikeMove.new()
	if not probe.has_method(id):
		return null
	var m: Variant = probe.call(id)
	if not (m is StrikeMove):
		return null
	var k := m as StrikeMove
	k.damage = DAMAGE[move]
	k.impulse = IMPULSE[move]
	k.knockdown_damage = 0.0
	return k


## The current kick's timeline: chamber, extend, hold, retract (s).
func _kick_times() -> Array:
	return OpponentMoves.KICK_TIMES.get(_move, KICK_TIMES)


func _kick_duration() -> float:
	var total := 0.0
	for t: float in _kick_times():
		total += t
	return total


func _step_act(delta: float) -> void:
	_act_time += delta
	match act:
		Act.TELL:
			_tell_u = clampf(_act_time / maxf(_tell, 0.05), 0.0, 1.0)
			if _move == Move.FEINT and _tell_u >= 1.0:
				_feint_abort()
			elif _tell_u >= 1.0:
				_commit()
		Act.STRIKE:
			_step_strike()
		Act.RECOVER:
			if _act_time > _recover_time:
				_end_move()
		Act.FEINT_BACK:
			if _act_time > (0.16 if _feint_grab else 0.28):
				var follow := _feint_follow and opponent != null
				var grab := _feint_grab
				_feint_grab = false
				_end_move()
				if follow:
					_start_move(Move.GRAB if grab else Move.JAB, R.TORSO if grab else R.HEAD, false)
					_tell *= 0.4
		Act.GUARD:
			_guard_left -= delta
			if _guard_left <= 0.0:
				_drop_guard()
		Act.STAGGER, Act.SLIP, Act.PARRIED:
			if _act_time > _stagger_time:
				act = Act.NONE
				_release_ryu()
		Act.CHECK:
			if _act_time > 0.5:
				act = Act.NONE
		Act.HELD:
			_held_t += delta
			# Nobody throws: it slips loose.
			if _held_t > 1.5 or _held_by == null or not is_instance_valid(_held_by):
				_release_held()
		Act.GRAB_HOLD:
			_step_grab_hold(delta)
		Act.HATSU_TELL:
			_tell_u = clampf(_act_time / maxf(_tell, 0.05), 0.0, 1.0)
			hatsu.set_spin(_tell_u if _hatsu_id == LINE else 0.0)
			barks.call_name(hatsu.move_name(_hatsu_id), _tell_u)
			if _hatsu_feint and _tell_u >= FEINT_AT:
				_break_off_feint()
			elif _tell_u >= 1.0:
				_hatsu_go()
		Act.HATSU:
			if not hatsu.is_out(_hatsu_id) or _act_time > 3.5:
				_hatsu_done()
		Act.NONE:
			pass


var _stagger_time := 0.3
# Defence (GuardState) and the opponent's blows as it reads them.
var guard := GuardState.new()
var _parry_at := -1.0
var _parried_at := -10.0
var _their_move_id: StringName = &""
var _their_active_at := 0.0
var _their_hit := false
var _whiff_left := 0.0
var _their_guard_time := 0.0
var _their_guard_broken_left := 0.0
var _bias_want := 0.0
## MASTER habits (OpponentTier.master_habits): when it raises a guard timed
## into the beat it has read (-1 none), how long its current recovery lasts
## (its own heavy leaves it open longer), whether its last blow missed, when
## it last landed one, and whether it is fighting winded right now.
var _predict_at := -1.0
var _recover_time := 0.25
var _missed := false
var _landed_at := -10.0
var _whiff_at := -10.0
var winded := false
# Grabs: who holds it, its own hold on them, and the throw.
var _held_by: Node3D
var _held_t := 0.0
var _grab_t := 0.0
var _grab_victim: Node3D
var _grab_broken := false
var _thrown := false
var _airborne := false
# Reaction springs on top of the flinch: a whole-body spin, a leg buckle.
var _spin := 0.0
var _spin_vel := 0.0
var _buckle := 0.0
var _buckle_vel := 0.0
var _buckle_side := 0

# --- Ren in the fight, charged heavies, launches, juggles, wall splats -------------
# (round 6: the same mechanics the player has, see OpponentBrain's header)

## Ren flare: AP spent, seconds before the next, reach (m), and how long the
## open-chest flare pose shows.
const FLARE_COST := 8.0
const FLARE_COOLDOWN := 6.5
const FLARE_RADIUS := 2.5
const FLARE_POSE_TIME := 0.45
## Ren held as armour (s) when the plan asks for it.
const ARMOUR_TIME := 2.2
## A blow below this (damage) is a light one: Ren armour doesn't flinch.
const ARMOUR_LIGHT := 9.0
## Gravity on a launched body (m/s^2, before Strike.juggle_gravity_scale):
## lighter than the run's 20 so a juggle has air time to read.
const LAUNCH_GRAVITY := 11.0
## The roll up after landing from a launch, untouchable (s).
const TECH_TIME := 0.5
## Wall splat: how long it takes (s), and how fast a body must be flying to
## splat rather than bump.
const SPLAT_TIME := 1.25
const SPLAT_SPEED := 3.4
var _flare_ready_at := -10.0
var _flare_pose := 0.0
var _armour_left := 0.0
## The heavy in progress is a charged heavy (held long, coiled).
var _charge := false
## Launched: in the air off a launch, the tumble's clock (see _tumble_progress).
var _launched := false
var _tumble_t := 0.0
var _tumble_p0 := 0.0
var _tumble_t0 := 0.0
var _tumble_len := 0.6
var _tumble_finish := -1.0
## Air blows taken on this launch.
var _juggled := 0
var _tech_t := -1.0
var _splat_t := -1.0
var _splat_watch := 0.0
## Seconds since its own launch sent the opponent up, and its air blows on them.
var _their_launch_t := 99.0
var _juggle_hits := 0
## Get-up time for the current knockdown (by style).
var _rise_time := 0.85

# --- Knockdown (shared look: ReactionPoses via ProceduralPose.fall / rise) ----------

## Falling, lying and getting up (s).
const DOWN_FALL := 0.55
const DOWN_LIE := 1.1
const DOWN_RISE := 0.85
## Seconds since a knockdown (-1 = on her feet).
var _down_t := -1.0
var _down_thud := false
var _down_dust := 0.0

var is_floored: bool:
	get: return _down_t >= 0.0


## Floored by a heavy blow: everything stops, she falls away from it, slides,
## lies a moment and gets up into her stance.
func _knock_down(push: Vector3) -> void:
	if _down_t >= 0.0:
		return
	if act == Act.STRIKE and OpponentMoves.is_kick(_move):
		_plant_kick()
	_cancel_move()
	act = Act.STAGGER
	_act_time = 0.0
	_choose_rise()
	_stagger_time = DOWN_FALL + DOWN_LIE + _rise_time
	_down_t = 0.0
	_down_thud = false
	var flat := Vector3(push.x, 0.0, push.z).limit_length(5.0)
	if flat.length_squared() > 0.01:
		facing = atan2(-flat.x, -flat.z)
		visual.rotation.y = facing
	velocity = Vector3(flat.x, velocity.y, flat.z)


func _step_down(delta: float) -> void:
	_down_t += delta
	_wish = Vector3.ZERO
	var fall := clampf(_down_t / DOWN_FALL, 0.0, 1.0)
	if fall >= 0.72 and not _down_thud:
		_down_thud = true
		FeelFx.dust(get_tree().current_scene, global_position - visual.global_basis.z * 0.6, velocity, 1.0)
		Sfx.play_at(FOLEY + "body/thump", global_position, &"Body", -4.0)
		if _thrown:
			_thrown = false
			NenSfx.play(&"throw_land", global_position, 0.0)
	var slide := Vector3(velocity.x, 0.0, velocity.z)
	_down_dust -= delta
	if slide.length() > 2.0 and _down_dust <= 0.0 and fall > 0.4:
		_down_dust = 0.08
		FeelFx.dust(get_tree().current_scene, global_position, slide, clampf(slide.length() / 8.0, 0.2, 0.6))
	if _down_t >= DOWN_FALL + DOWN_LIE + _rise_time:
		_down_t = -1.0
		act = Act.NONE
		_act_time = 0.0
		_release_ryu()
		if in_bout and phase == Phase.FIGHTING and health <= profile.max_health * profile.yield_at:
			_yield()


## [fall, rise] of the knockdown right now, for the pose.
func _down_pose() -> Vector2:
	if _down_t < 0.0:
		return Vector2.ZERO
	var fall := clampf(_down_t / DOWN_FALL, 0.0, 1.0)
	var rise := clampf((_down_t - DOWN_FALL - DOWN_LIE) / _rise_time, 0.0, 1.0)
	return Vector2(fall, rise)


## How it will get up this time (ProceduralPose.rise_style): a skilled
## fighter often kips up (quick), some roll away over the shoulder, the rest
## sit up and stand. Also how long that takes.
func _choose_rise() -> void:
	var r := _rng.randf()
	var style := 0
	if r < profile.kip_up:
		style = 1
	elif r < profile.kip_up + profile.roll_away:
		style = 2
	_rise_time = [DOWN_RISE, 0.62, 0.75][style]
	if pose:
		pose.rise_style = style


func _commit() -> void:
	act = Act.STRIKE
	_act_time = 0.0
	_prev_valid = false
	var at := global_position + Vector3.UP * 1.3
	match _move:
		Move.JAB:
			_act_time = _strike.windup # The tell already was the wind-up.
			NenSfx.play(&"swish_jab", at, 0.0, 0.95)
		Move.LAUNCH:
			_act_time = _strike.windup * 0.5 # The dip was the tell.
			NenSfx.play(&"swish_cross", at, 0.0, 0.9)
			if level >= OpponentTier.Level.STEADY:
				_flare_ren(0.5)
		Move.AIR:
			# Up after them: a hop timed so the blow meets the body on its way up.
			if is_on_floor():
				velocity.y = OpponentMoves.AIR_HOP
			NenSfx.play(&"swish_jab", at, 0.0, 1.05)
		Move.HEAVY:
			# Commit: Ren flares behind it.
			_flare_ren(0.75 if not _charge else 0.95)
			NenSfx.play(&"swish_ko" if _ko or _charge else &"swish_cross", at)
		Move.KICK, Move.LOW_KICK, Move.HIGH_KICK:
			footwork.lock(OpponentFootwork.RIGHT)
			var height: float = OpponentMoves.KICK_HEIGHT.get(_move, 0.0)
			NenSfx.play(&"swish_kick", at, -1.0 + 1.5 * height, 1.0 - 0.1 * height)
			if level >= OpponentTier.Level.STEADY:
				_flare_ren(0.45 if _move != Move.HIGH_KICK else 0.7)
		Move.GRAB:
			NenSfx.play(&"grab", at, -6.0, 1.1)
	Sfx.play_at(FOLEY + "cloth/swish", at, &"Body", -9.0, 1.0)


func _flare_ren(drive: float) -> void:
	if aura.is_exhausted or aura.reserve < stats.reserve_max * 0.15 or _sealed():
		return
	if aura.set_mode(AuraState.Mode.REN):
		aura.ren_drive = drive
		_ren_left = 0.6
		aura_view.burst(0.35 * drive)
		NenSfx.play(&"ren_burst", self, -10.0, 1.15)


func _step_strike() -> void:
	var t := _act_time
	var active := false
	var duration := 0.0
	var live_end := 0.0
	if OpponentMoves.is_kick(_move):
		var k: Array = _kick_times()
		duration = _kick_duration()
		live_end = k[0] + k[1] + k[2]
		active = t >= k[0] + k[1] * 0.4 and t <= live_end
	elif _move == Move.GRAB:
		# The hands shoot out and close: live for a short reach.
		duration = 0.5
		live_end = 0.16
		active = t <= live_end
	else:
		duration = _strike.duration
		live_end = _strike.active_end
		active = _strike.is_active(t)
	if active and not _resolved:
		_sweep()
	if act != Act.STRIKE:
		return # The grab closed (GRAB_HOLD) or the blow was parried.
	if not _resolved and t > live_end:
		_resolved = true
		_whiff()
	if t >= duration:
		if OpponentMoves.is_kick(_move):
			_plant_kick()
		if not _combo.is_empty():
			_end_move() # Straight on into the next blow of the combination.
			return
		act = Act.RECOVER
		_act_time = 0.0
		# Its own heavy commits the body (MASTER: open for heavy_recover, and
		# longer on a miss); every other blow is back in a quarter second.
		_recover_time = 0.25
		if _move == Move.HEAVY or _move == Move.LAUNCH:
			_recover_time = maxf(0.25, profile.heavy_recover + (profile.whiff_recover if _missed else 0.0))
		_release_ryu()


## True while its own heavy has left it open (MASTER's recovery window): no
## reflex gets it out of that.
func heavy_open() -> bool:
	return act == Act.RECOVER and _recover_time > 0.3


## Did the fist (or the foot, or the hands of a grab) reach the target's body this frame?
func _sweep() -> void:
	var player := opponent
	if player == null or not is_instance_valid(player):
		return
	if _move == Move.GRAB:
		var to := player.global_position - global_position
		to.y = 0.0
		if to.length() < OpponentMoves.GRAB_REACH and _forward_of(self).dot(to.normalized()) > 0.5:
			_grab_land()
		return
	var point := _limb_point()
	var from := _prev_point if _prev_valid else point
	_prev_point = point
	_prev_valid = true
	var base := player.global_position
	var radius := 0.3 + (0.2 if OpponentMoves.is_kick(_move) else 0.17)
	for i in 3:
		var at := from.lerp(point, (i + 1) / 3.0)
		var flat := Vector2(at.x - base.x, at.z - base.z).length()
		if flat < radius and at.y > base.y - 0.1 and at.y < base.y + 1.95:
			_land(at)
			return


func _limb_point() -> Vector3:
	match _move:
		Move.JAB:
			return legs.world_point("LeftHandMiddle1")
		Move.KICK, Move.LOW_KICK, Move.HIGH_KICK:
			return legs.world_point("RightLeg").lerp(legs.world_point("RightFoot"), 0.75)
	return legs.world_point("RightHandMiddle1")


func _land(contact: Vector3) -> void:
	_resolved = true
	var player := opponent
	var combat: Object = player.get(&"combat")
	var direction := player.global_position - global_position
	direction.y = 0.0
	direction = direction.normalized() if direction.length() > 0.01 else Vector3.FORWARD
	var strike := Strike.new()
	strike.attacker = self
	strike.move = _strike
	var charge := 0.0
	if _ko:
		charge = flow.ko_charge
	strike.attacker_density = flow.density(_limb)
	if _ko:
		flow.consume_ko()
		strike.ko_charge = charge
	strike.base_damage = DAMAGE[_move] * ((0.6 + 0.8 * charge) if _ko else 1.0) * (1.35 if _charge and _move == Move.HEAVY else 1.0)
	strike.strength = aura.physical_multiplier * aura.physical_multiplier
	strike.impulse = minf(DamageModel.impulse(IMPULSE[_move], strike.attacker_density, strike.strength), BODY_MASS * MAX_SHOVE)
	strike.direction = (direction + Vector3.UP * 0.1).normalized()
	strike.point = _zone_point(player, _target, direction)
	_fill_strike(strike, _move, direction)
	_fill_round6(strike, player)
	var result: DamageModel.Result = null
	# Landed into their whiff (its tell and swing may outlast the window).
	var into_whiff := _whiff_left > 0.0 or _time - _whiff_at < 1.0
	if combat and combat.has_method(&"receive_strike"):
		result = combat.receive_strike(strike)
	_landed_at = _time
	if phase == Phase.FIGHTING and into_whiff and result and not result.blocked and result.damage > 0.0:
		notebook.punished += 1
	if _move == Move.LAUNCH and result and not result.blocked and result.damage > 0.0:
		_their_launch_t = 0.0
		_juggle_hits = 0
		_think = minf(_think, 0.08) # Straight into the follow-up.
	elif _move == Move.AIR and result and result.damage > 0.0:
		_juggle_hits += 1
		_think = minf(_think, 0.12)
	var outcome: int = result.outcome if result else GuardState.Outcome.HIT
	if result and result.has_meta(&"evaded"):
		outcome = -1
	var power := clampf((result.damage if result else 4.0) / 25.0, 0.0, 1.0)
	if outcome == GuardState.Outcome.PARRY:
		# Turned aside: no impact, no number; it reels (if the receiver
		# hasn't already told it so through on_parried).
		on_parried(player)
	elif outcome != -1:
		var heavy := _move == Move.HEAVY or _move == Move.HIGH_KICK
		HitEffect.spawn(get_tree().current_scene, strike.point, -strike.direction, 0.45 + 0.5 * power, heavy and power > 0.4)
		NenSfx.strike_landed(strike, result, power)
		if OpponentMoves.is_kick(_move) and result and not result.blocked:
			NenSfx.play(&"kick_land", strike.point, -4.0 + 5.0 * power, 1.05 - 0.1 * power)
		NenSfx.play(&"hit_taken", strike.point, -6.0 + 6.0 * power)
		if result:
			DamageNumber.spawn(get_tree().current_scene, strike.point + Vector3.UP * 0.1, result)
		if combat and combat.has_method(&"hit_stop"):
			var base_stop := 0.05 if _move == Move.JAB else (0.075 if heavy else 0.065)
			combat.hit_stop(FeelFx.impact_stop(base_stop, result.damage if result else 0.0, outcome, heavy))
		if outcome == GuardState.Outcome.BREAK:
			_their_guard_broken_left = GuardState.BROKEN_TIME
	last_result = result
	if phase == Phase.FIGHTING:
		notebook.her_blow(result != null and result.blocked)
	strike_resolved.emit(result, _target, _move)


## The round-6 Strike fields (guarded: Strike gains them with the mechanics):
## a launch off the launcher, the juggle count and its shrinking lift for an
## air blow on a body it launched, the charge of a charged heavy (full charge
## wears a guard through), its Ren at contact.
func _fill_round6(strike: Strike, player: Node3D) -> void:
	if "ren" in strike:
		strike.set(&"ren", aura.ren_power if aura.mode == AuraState.Mode.REN else 0.0)
	if _move == Move.LAUNCH and "launch" in strike:
		strike.set(&"launch", true)
	if _move == Move.AIR and "juggle_count" in strike and _their_launch_t < 2.0 \
			and player is CharacterBody3D and not (player as CharacterBody3D).is_on_floor():
		var count := _juggle_hits + 1
		strike.set(&"juggle_count", count)
		strike.base_damage *= Strike.juggle_damage_scale(count)
		strike.knockback = Vector3(strike.knockback.x, OpponentMoves.juggle_lift(count), strike.knockback.z)
	if _charge and _move == Move.HEAVY:
		if "charge" in strike:
			strike.set(&"charge", 1.0)
		strike.guard_wear = maxf(strike.guard_wear, Strike.GUARD_BREAK_WEAR)
		strike.caption = "CHARGED" if strike.caption == "" else strike.caption


func _whiff() -> void:
	_missed = true
	if _ko:
		flow.consume_ko()
	strike_resolved.emit(null, _target, _move)


## The kind, id, guard wear, reach past a guard and launch of a blow of
## `move` thrown along `direction` (Strike fields the receivers read).
func _fill_strike(strike: Strike, move: int, direction: Vector3, throw := false) -> void:
	strike.kind = OpponentMoves.KIND.get(move, &"punch")
	strike.guard_wear = OpponentMoves.GUARD_WEAR.get(move, 0.15)
	strike.unblockable = move == Move.GRAB
	strike.knockback = OpponentMoves.knockback(move, direction, throw)
	if strike.move:
		var id: StringName = &"throw" if throw else OpponentMoves.ID.get(move, &"")
		if &"id" in strike.move:
			strike.move.set(&"id", id)


# --- Grabs ----------------------------------------------------------------------------------

## The hands closed on them: a grab strike (unblockable: a guard doesn't
## stop hands). If they break it (their receiver marks the result
## `grab_broken`, or they slip out with the window below) it is pushed off;
## otherwise it holds them for GRAB_HOLD and throws.
func _grab_land() -> void:
	_resolved = true
	var player := opponent
	var combat: Object = player.get(&"combat")
	var direction := _forward_of(self)
	var strike := Strike.new()
	strike.attacker = self
	strike.attacker_density = flow.density(R.LEFT_ARM)
	strike.base_damage = DAMAGE[Move.GRAB]
	strike.strength = aura.physical_multiplier * aura.physical_multiplier
	strike.direction = direction
	strike.point = player.global_position + Vector3.UP * 1.2 - direction * 0.2
	strike.move = _shared_move(&"grab")
	_fill_strike(strike, Move.GRAB, direction)
	var result: DamageModel.Result = null
	if combat and combat.has_method(&"receive_strike"):
		result = combat.receive_strike(strike)
	if result == null or broke_free(result) or result.has_meta(&"evaded"):
		_grab_was_broken()
		strike_resolved.emit(null, _target, _move)
		return
	act = Act.GRAB_HOLD
	_act_time = 0.0
	_grab_t = 0.0
	_grab_broken = false
	_grab_victim = player
	NenSfx.play(&"grab", strike.point, 0.0, 0.95)
	Sfx.play_at(FOLEY + "cloth/swish", strike.point, &"Body", -6.0, 0.8)
	if player is Player:
		(player as Player).take_movement(_held_grabbed)


## Holding them: they are pulled in front; a guard or strike pressed inside
## GRAB_BREAK_WINDOW breaks it (the player's answer: a grab is beaten by
## reacting, not by guarding beforehand); then the throw.
func _step_grab_hold(delta: float) -> void:
	_grab_t += delta
	var victim := _grab_victim
	if victim == null or not is_instance_valid(victim):
		_end_grab_hold()
		act = Act.RECOVER
		_act_time = 0.0
		return
	if _grab_broken:
		_end_grab_hold()
		_grab_was_broken()
		return
	if _grab_t >= OpponentMoves.GRAB_HOLD:
		_throw(victim)


## The held player's movement while it holds them (Player.take_movement).
func _held_grabbed(delta: float) -> void:
	var p := _grab_victim as Player
	if p == null or not is_instance_valid(p):
		return
	if _grab_t <= OpponentMoves.GRAB_BREAK_WINDOW and not _grab_broken \
			and (Input.is_action_just_pressed(&"guard") or Input.is_action_just_pressed(&"attack")):
		_grab_broken = true
	var spot := global_position + _forward_of(self) * 0.75
	var to := spot - p.global_position
	to.y = 0.0
	p.velocity = Vector3(to.x * 10.0, -0.5 if p.is_on_floor() else p.velocity.y - 20.0 * delta, to.z * 10.0)
	p.move_and_slide()
	var d := global_position - p.global_position
	p.face(lerp_angle(p.visual.rotation.y, atan2(d.x, d.z), 1.0 - exp(-10.0 * delta)))


func _end_grab_hold() -> void:
	var p := _grab_victim as Player
	if p and is_instance_valid(p):
		p.release_movement(_held_grabbed)
	_grab_victim = null


## The throw: a turn of the hips and they go over and down, launched by
## THROW_KNOCKBACK (their receiver floors them on it).
func _throw(victim: Node3D) -> void:
	_end_grab_hold()
	var combat: Object = victim.get(&"combat")
	var direction := _forward_of(self)
	var strike := Strike.new()
	strike.attacker = self
	strike.attacker_density = flow.density(R.RIGHT_ARM)
	strike.base_damage = OpponentMoves.THROW_DAMAGE
	strike.strength = aura.physical_multiplier * aura.physical_multiplier
	strike.impulse = 0.0
	strike.direction = direction
	strike.point = victim.global_position + Vector3.UP * 1.0
	strike.caption = "THROW"
	# PlayerCombat tells a throw from a fresh grab by its move (Kind.THROW).
	strike.move = _shared_move(&"throw_move")
	_fill_strike(strike, Move.GRAB, direction, true)
	var result: DamageModel.Result = null
	if combat and combat.has_method(&"receive_strike"):
		result = combat.receive_strike(strike)
	if result and broke_free(result):
		# Their Grapple refused it: they broke the hold a moment ago.
		strike_resolved.emit(null, _target, _move)
		_grab_was_broken()
		return
	NenSfx.play(&"grab_throw", strike.point, 0.0)
	if result:
		DamageNumber.spawn(get_tree().current_scene, strike.point + Vector3.UP * 0.2, result, "THROW")
		notebook.throw_landed()
		# The landing, a beat later where they come down.
		var land := victim.global_position + direction * 1.6
		get_tree().create_timer(0.42, false).timeout.connect(func() -> void:
			NenSfx.play(&"throw_land", land, 0.0)
			if is_inside_tree():
				FeelFx.dust(get_tree().current_scene, land, direction, 1.0))
	_forward_trauma(0.9)
	strike_resolved.emit(result, _target, _move)
	act = Act.RECOVER
	_act_time = 0.0
	_release_ryu()


## Its grab was broken: shoved off, a beat off balance.
func _grab_was_broken() -> void:
	act = Act.STAGGER
	_act_time = 0.0
	_stagger_time = 0.45
	velocity -= _forward_of(self) * 2.5
	_flinch_vel.x += 120.0
	NenSfx.play(&"grab_break", global_position + Vector3.UP * 1.2, -2.0)
	NenEffectCaption.spawn(self, global_position + Vector3.UP * 2.0, "BROKEN", Color(1, 1, 1), false)


## Grabbed by someone (their grab strike landed): it breaks out if it reacts
## inside the window and has the skill (OpponentBrain.breaks_grab), else it
## is held, pulled in front of them, until the throw (or until they let go).
func _take_grab(strike: Strike) -> DamageModel.Result:
	var result := DamageModel.Result.new()
	result.damage = 0.0
	result.region = R.TORSO
	result.outcome = GuardState.Outcome.HIT
	var reaction := profile.reaction * _rng.randf_range(0.8, 1.2)
	if act == Act.STRIKE or act == Act.TELL:
		reaction += 0.15 # Mid-swing: harder to answer.
	if act == Act.STAGGER or act == Act.PARRIED or not NenEffects.can_act_of(self):
		reaction = INF
	if phase == Phase.FIGHTING or phase == Phase.DRILL:
		if brain.breaks_grab(reaction):
			# Both spellings: PlayerCombat reads grab_break (and answers with
			# its own on_grab_broken), older receivers grab_broken.
			result.set_meta(&"grab_break", true)
			result.set_meta(&"grab_broken", true)
			_cancel_move()
			act = Act.SLIP
			_act_time = 0.0
			_stagger_time = 0.3
			_burst_free = 1.0
			aura_view.burst(0.35)
			NenSfx.play(&"grab_break", global_position + Vector3.UP * 1.2, 0.0)
			NenEffectCaption.spawn(self, global_position + Vector3.UP * 2.0, "BROKE FREE", Color(1, 1, 1), true)
			var attacker := strike.attacker as Node3D
			if attacker and not (attacker is Player):
				_call_on(attacker, &"on_grab_broken", self)
			hit_taken.emit(result)
			return result
	_cancel_move()
	act = Act.HELD
	_act_time = 0.0
	_held_t = 0.0
	_held_by = strike.attacker as Node3D
	NenSfx.play(&"grab", global_position + Vector3.UP * 1.2, -2.0)
	hit_taken.emit(result)
	return result


## Its own grab was broken from the other side (the contract call): the
## hold ends at the next step and it is shoved off.
func on_grab_broken(_by: Node3D = null) -> void:
	if act == Act.GRAB_HOLD:
		_grab_broken = true


## True if a receiver marked `result` as a grab it got out of.
static func broke_free(result: DamageModel.Result) -> bool:
	return result != null and (result.has_meta(&"grab_break") or result.has_meta(&"grab_broken"))


## A's StrikeMove factory `name` when it exists (grab, throw_move), else null:
## receivers read the move's kind and id from it.
static func _shared_move(factory: StringName) -> StrikeMove:
	var probe := StrikeMove.new()
	if probe.has_method(factory):
		return probe.call(factory) as StrikeMove
	return null


func _release_held() -> void:
	_held_by = null
	if act == Act.HELD:
		act = Act.NONE
		_act_time = 0.0


## The player's parry of its blow (PlayerCombat calls it, as the contract
## says; its own _land calls it too when a result comes back PARRY, so it is
## idempotent for a beat): the blow turned aside, the arm flung wide, the
## aura scattered off it. It reels for profile.parried_time: the counter window.
func on_parried(by: Node3D) -> void:
	if _time - _parried_at < 0.3:
		return
	_parried_at = _time
	if act == Act.STRIKE and OpponentMoves.is_kick(_move):
		_plant_kick()
	if act == Act.GRAB_HOLD:
		_end_grab_hold()
	_cancel_move()
	act = Act.PARRIED
	_act_time = 0.0
	_stagger_time = profile.parried_time
	_reflex_in = -1.0
	_parry_at = -1.0
	flow.clear_ryu()
	_flinch_vel += Vector3(150.0, 0.0, 0.0)
	_head_snap_vel += 120.0
	velocity -= _forward_of(self) * 1.2
	# No aura_view.burst here: that is a Ren pressure wave (a shell sphere
	# and a ground ring metres wide), not aura knocked off an arm.
	if phase == Phase.FIGHTING:
		notebook.parry_seen(true)
	if by and in_bout:
		barks.say(&"hit_hard")


## Calls `method(arg)` on `node`, or on its `combat` (the player keeps its
## fighting in PlayerCombat), whichever has it.
static func _call_on(node: Node3D, method: StringName, arg: Variant) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.has_method(method):
		node.call(method, arg)
		return
	var combat: Variant = node.get(&"combat")
	if combat is Object and (combat as Object).has_method(method):
		(combat as Object).call(method, arg)


static func _forward_of(node: Node3D) -> Vector3:
	var body := node.get(&"visual") as Node3D
	var f := (body.global_basis.z if body else node.global_basis.z)
	f.y = 0.0
	return f.normalized() if f.length_squared() > 1e-6 else Vector3.FORWARD


## The point on the target body a zone aims at (the lead leg for the legs).
func _zone_point(player: Node3D, zone: int, direction: Vector3) -> Vector3:
	var height: float = ZONE_HEIGHT.get(zone, 1.18)
	var point := player.global_position + Vector3.UP * height - direction * 0.22
	if zone == R.LEFT_LEG or zone == R.RIGHT_LEG:
		var basis := player.global_basis
		var body := player.get(&"visual") as Node3D
		if body:
			basis = body.global_basis
		point += basis.x * (0.13 if zone == R.LEFT_LEG else -0.13)
	return point


func _plant_kick() -> void:
	var yaw := facing
	var at := footwork.home(OpponentFootwork.RIGHT, global_position, yaw)
	footwork.unlock(OpponentFootwork.RIGHT, at, footwork.home_yaw(OpponentFootwork.RIGHT, yaw))


## The feint pulled back. If their guard came up for it (a parry bait
## taken), it goes in at once while the guard can't open a new parry window
## (GuardState.PARRY_REARM): a grab if close, a quick jab otherwise.
func _feint_abort() -> void:
	act = Act.FEINT_BACK
	_act_time = 0.0
	var combat: Object = opponent.get(&"combat") if opponent and is_instance_valid(opponent) else null
	var bitten := combat != null and bool(combat.get(&"guarding"))
	_feint_follow = bitten or _rng.randf() < 0.5
	_feint_grab = bitten and profile.grab_chance > 0.1 and opponent \
		and _flat_distance(opponent.global_position) < OpponentMoves.GRAB_REACH + 0.4
	Sfx.play_at(FOLEY + "scuff/tatami", global_position, &"Body", -10.0)


func _end_move() -> void:
	act = Act.NONE
	_act_time = 0.0
	_since_attack = 0.0
	_tell_u = 0.0
	_strike = null
	_release_ryu()
	_think = minf(_think, 0.25)
	if not _combo.is_empty():
		_combo_wait = _rhythm.pop_front() if not _rhythm.is_empty() else 0.05


func _cancel_move() -> void:
	_combo.clear()
	_rhythm.clear()
	_combo_wait = -1.0
	if act == Act.HATSU_TELL:
		watch.partner_tell_ended(false, _tell_u)
		_hatsu_feint = false
	if act == Act.HATSU_TELL or act == Act.HATSU:
		# The name broken off (or the line dropped): the thread falls apart.
		if hatsu:
			hatsu.set_spin(0.0)
			if act == Act.HATSU:
				hatsu.let_go(_hatsu_id)
		if barks:
			barks.call_name("", -1.0)
		aim_yaw = NAN
	if act == Act.STRIKE and OpponentMoves.is_kick(_move):
		_plant_kick()
	if act == Act.GRAB_HOLD:
		_end_grab_hold()
	if act == Act.HELD:
		_held_by = null
	if flow.ko_held or flow.ko_charge > 0.0:
		flow.ko_held = false
		flow.ko_charge = 0.0
	act = Act.NONE
	_strike = null
	_tell_u = 0.0
	_release_ryu()


func _release_ryu() -> void:
	flow.ko_held = false
	if act != Act.GUARD:
		flow.clear_ryu()


# --- Reading the opponent ---------------------------------------------------------------

func _connect_opponent(on: bool) -> void:
	var combat: Object = opponent.get(&"combat") if opponent and is_instance_valid(opponent) else null
	if combat == null:
		return
	# strike_started (always), struck (did their blow find anything), and
	# agent A's guard_broken (their guard gave: open) when it exists.
	var hooks := {&"strike_started": _on_opponent_strike, &"struck": _on_opponent_struck,
		&"guard_broken": _on_opponent_guard_broken}
	for sig: StringName in hooks:
		if not combat.has_signal(sig):
			continue
		var callable: Callable = hooks[sig]
		if on and not combat.is_connected(sig, callable):
			combat.connect(sig, callable)
		elif not on and combat.is_connected(sig, callable):
			combat.disconnect(sig, callable)


func _on_opponent_strike(move: StrikeMove) -> void:
	_their_move_id = move_id_of(move)
	_their_active_at = _time + (move.active_start if move else 0.15)
	_their_hit = false
	if phase != Phase.FIGHTING:
		return
	notebook.strike_started(_their_move_id, bout_time)
	# Walked straight in from outside and swung first.
	if opponent and _dist_slow > profile.outside - 0.2 and _flat_distance(opponent.global_position) < profile.reach + 0.9:
		notebook.rush_seen()
	# It needs time to see it: the reflex fires after its reaction time
	# (winded, a master is slower: the aura it spent is gone from its eyes too).
	_reflex_in = profile.reaction * _rng.randf_range(profile.reaction_jitter.x, profile.reaction_jitter.y) \
		* (1.5 if winded else 1.0)
	_reflex_heavy = (move != null and move.heavy) or _their_move_id in OpponentBrain.THEIR_HEAVY
	# A beat it has read (MASTER): it times a fresh guard into the *next*
	# blow, so it lands in the parry window if they keep the beat. It lets
	# this blow be (raising for it would leave no new window, PARRY_REARM).
	var beat := notebook.beat()
	if beat > 0.0 and not winded and brain.anticipates():
		_predict_at = _time + beat + (move.active_start if move else 0.12) - 0.05
		_reflex_in = -1.0


func _on_opponent_struck(_target: Object, _result: Variant) -> void:
	_their_hit = true


func _on_opponent_guard_broken() -> void:
	_their_guard_broken_left = GuardState.BROKEN_TIME


## A blow's id as the receivers read it: StrikeMove.id when the move has one
## (agent A's moves), else the name of its kind.
static func move_id_of(move: StrikeMove) -> StringName:
	if move == null:
		return &""
	if &"id" in move:
		var id: Variant = move.get(&"id")
		if id is StringName and id != &"":
			return id
		if id is String and id != "":
			return StringName(id)
	return [&"jab", &"cross", &"ko", &"hook", &"heavy", &"uppercut"][move.kind] if move.kind >= 0 and move.kind < 6 else &""


## The id of the blow a strike carries (its move's, or its kind for kicks
## and grabs without a StrikeMove).
static func strike_id(strike: Strike) -> StringName:
	var id := move_id_of(strike.move)
	if id == &"" or (strike.kind == &"grab" and id != &"throw"):
		return strike.kind if strike.kind != &"punch" else id
	return id


func _do_reflex() -> void:
	if act == Act.STRIKE or act == Act.STAGGER or opponent == null or not NenEffects.can_act_of(self):
		return
	# The name once begun is finished (her limitation): no bailing out of it.
	if act == Act.HATSU_TELL or act == Act.HATSU:
		return
	if act == Act.PARRIED or act == Act.HELD or act == Act.GRAB_HOLD:
		return
	if heavy_open():
		return # Its own heavy committed it: the opening a learner looks for.
	var seen := _seen()
	seen.striking = true
	seen.strike_heavy = _reflex_heavy
	var in_reach := seen.distance < 1.95
	var reflex := brain.reflex(seen, in_reach, not guard.is_broken(_time), flare_ready())
	if act == Act.TELL:
		# Mid-tell: a trained partner bails out to defend; a novice trades.
		if level == OpponentTier.Level.NOVICE or reflex == OpponentBrain.Reflex.NONE:
			return
		_cancel_move()
	# Every defence a master makes is paid for: Ryu snapped into the forearm.
	if reflex != OpponentBrain.Reflex.NONE and profile.reflex_cost > 0.0:
		aura.spend(profile.reflex_cost)
	match reflex:
		OpponentBrain.Reflex.GUARD:
			_raise_guard(0.55 + (0.25 if _reflex_heavy else 0.0))
		OpponentBrain.Reflex.PARRY:
			# Time the guard to arrive with the blow: raised fresh just before
			# it lands, so it lands inside the parry window. Too late to time
			# it: a plain guard (a block, if that).
			var at := _their_active_at - 0.05
			if at > _time + 0.02:
				_parry_at = at
				if act == Act.GUARD:
					_drop_guard_quiet()
			else:
				_raise_guard(0.55)
		OpponentBrain.Reflex.CHECK:
			act = Act.CHECK
			_act_time = 0.0
		OpponentBrain.Reflex.SLIP:
			act = Act.SLIP
			_act_time = 0.0
			_stagger_time = 0.32
			Sfx.play_at(FOLEY + "scuff/tatami", global_position, &"Body", -8.0)
		OpponentBrain.Reflex.FLARE:
			_do_flare()


## Raises the guard for `seconds`, aura into both forearms (Ryu), the way the
## player's guard does.
func _raise_guard(seconds: float) -> void:
	if guard.is_broken(_time):
		return # A broken guard can't come up yet.
	if act != Act.GUARD:
		NenSfx.play(&"guard_up", self, -3.0)
		guard.set_guarding(true, _time)
	act = Act.GUARD
	_act_time = 0.0
	_guard_left = seconds
	flow.set_ryu_split({R.LEFT_ARM: profile.guard_ryu * 0.55, R.RIGHT_ARM: profile.guard_ryu * 0.45})


func _drop_guard() -> void:
	act = Act.NONE
	flow.clear_ryu()
	# A trained partner answers a block.
	if level >= OpponentTier.Level.STEADY and phase == Phase.FIGHTING and _rng.randf() < 0.35 \
			and opponent and _flat_distance(opponent.global_position) < profile.reach + 0.5:
		_start_move(Move.JAB, R.HEAD, false)
		_tell *= 0.5


func _look_with_gyo() -> void:
	if flow.gyo or aura.reserve < stats.reserve_max * 0.2 or _sealed():
		return
	flow.gyo = true
	_gyo_left = profile.gyo_hold
	NenSfx.play(&"gyo_on", self, -4.0)


## What it can see of its opponent (its eyes, and its Gyo against their In).
func _seen() -> OpponentBrain.Seen:
	var seen := OpponentBrain.Seen.new()
	var player := opponent
	if player == null or not is_instance_valid(player):
		return seen
	seen.distance = _flat_distance(player.global_position)
	seen.recovering = _since_their_end < 0.5
	seen.pressing = _since_their_strike < 2.0
	seen.kiting = seen.distance > profile.outside + 1.4
	# Her own silk on them.
	var their_fx := NenEffects.find(player)
	if their_fx:
		if their_fx.has(&"bind") and their_fx.source_of(&"bind") == self:
			seen.bound = their_fx.strength_of(&"bind")
		seen.slowed = their_fx.has(&"slow") and their_fx.source_of(&"slow") == self
	var combat: Object = player.get(&"combat")
	seen.guard_time = _their_guard_time
	seen.turtling = _their_guard_time > profile.turtle_read
	seen.guard_broken = _their_guard_broken_left > 0.0
	seen.whiffed = _whiff_left > 0.0
	seen.their_move = _their_move_id if _since_their_strike < 0.05 else &""
	seen.airborne = _their_launch_t < 1.6 and player is CharacterBody3D and not (player as CharacterBody3D).is_on_floor()
	if combat:
		seen.guarding = bool(combat.get(&"guarding"))
		seen.striking = bool(combat.get(&"striking"))
		var broken: Variant = combat.get(&"guard_broken_now")
		if broken == true:
			seen.guard_broken = true
		var max_h: float = combat.get(&"max_health") if combat.get(&"max_health") != null else 100.0
		seen.health = float(combat.get(&"health")) / maxf(max_h, 1.0)
	watch.fill_seen(seen)
	var nen: Object = player.get(&"nen")
	if nen == null:
		return seen
	var in_strength: Variant = nen.get(&"in_strength")
	seen.in_strength = float(in_strength) if in_strength != null else 0.0
	var ken: Variant = nen.get(&"ken_active")
	seen.ken = ken == true
	var eyes := flow.gyo_strength * stats.gyo_clarity
	var visible := 1.0 - seen.in_strength
	if nen.has_method(&"visibility_to"):
		visible = nen.visibility_to(eyes)
	elif eyes > 0.3:
		visible = 1.0
	var their_aura: AuraState = nen.aura
	var their_flow: AuraFlow = nen.flow
	seen.exhausted = their_aura.is_exhausted
	_read_their_hatsu(nen, seen)
	# Ren is pressure on the skin: felt even when it can't be seen.
	seen.ren = (their_aura.ren_power if their_aura.mode == AuraState.Mode.REN else 0.0) * maxf(visible, 0.6)
	seen.ko = their_flow.ko_charge * visible
	# Their Ryu split, as far as its eyes read it (AuraFlow.read_bias).
	if their_flow.has_method(&"bias_profile") or "bias" in their_flow:
		var hidden := seen.in_strength > 0.3 and eyes < 0.3
		seen.bias = AuraFlow.read_bias(their_flow, eyes > 0.3, hidden)
	if visible > 0.5:
		for region: int in [R.HEAD, R.TORSO, R.LEFT_ARM, R.RIGHT_ARM, R.LEFT_LEG, R.RIGHT_LEG]:
			seen.densities[region] = their_flow.density(region)
	return seen


func _own() -> OpponentBrain.Own:
	var own := OpponentBrain.Own.new()
	own.health = health / profile.max_health
	own.reserve = aura.reserve_ratio
	own.gyo = flow.gyo_strength > 0.4
	own.since_attack = _since_attack
	own.circle = _circle
	own.since_hatsu = _since_hatsu
	own.bout_time = bout_time
	own.flare_ready = flare_ready()
	own.juggle = _juggle_hits
	if hatsu:
		for id: StringName in [LINE, COCOON, OpponentHatsu.CLOSE]:
			if hatsu.ready_to(id):
				own.hatsu_ready.append(id)
		own.cocoon_armed = hatsu.is_armed(COCOON)
		watch.fill_own(own)
		var line := hatsu.carrier(LINE) if hatsu.knows(LINE) else null
		if line and line.has_method(&"_max_length"):
			own.line_range = float(line.call(&"_max_length")) * 0.85
	return own


# --- Her Hatsu ----------------------------------------------------------------------------

## Starts move `id` of her Hatsu: the name spoken while the thread is drawn
## (`chant` s, < 0 = her tier's own). False if it isn't ready.
func use_hatsu(id: StringName, chant := -1.0) -> bool:
	if act != Act.NONE and act != Act.GUARD:
		_cancel_move()
	if act == Act.GUARD:
		_drop_guard_quiet()
	var saved := _tell_scale_override
	_tell_scale_override = chant
	var ok := _start_hatsu(id)
	_tell_scale_override = saved
	return ok


func _start_hatsu(id: StringName, feint := false, cloaked := false) -> bool:
	if hatsu == null or not hatsu.ready_to(id):
		return false
	_combo.clear()
	_hatsu_id = id
	_hatsu_feint = feint
	# Cast under In: the gather, the thread and the carrier hidden from eyes
	# without Gyo, as deep as its In goes (the name, if spoken, still heard).
	hatsu.cloak = clampf(stats.in_strength_max, 0.5, 0.95) if cloaked else _base_cloak()
	watch.partner_tell_started(id, hatsu.cloak > 0.3)
	act = Act.HATSU_TELL
	_act_time = 0.0
	_tell_u = 0.0
	_tell = hatsu.chant_time() if _tell_scale_override < 0.0 else _tell_scale_override
	aim_yaw = NAN
	# The aura gathers in the wrapped hands, where the thread comes from.
	flow.set_ryu_split({R.LEFT_ARM: profile.strike_ryu * 0.5, R.RIGHT_ARM: profile.strike_ryu * 0.5})
	NenSfx.play(&"leak_gather", self, -6.0, 1.2)
	return true


func _hatsu_go() -> void:
	if phase == Phase.FIGHTING and hatsu.cloak > 0.3:
		notebook.hidden_casts += 1
		if watch.active and watch.vis_of_partner() < HatsuKnowledge.HIDDEN_BELOW:
			notebook.hidden_missed += 1
	watch.partner_tell_ended(true, 1.0)
	hatsu.set_spin(0.0)
	barks.call_name("", -1.0)
	_since_hatsu = 0.0
	flow.clear_ryu()
	if not hatsu.use(_hatsu_id):
		_hatsu_done()
		return
	if hatsu.is_armed(_hatsu_id):
		# Cocoon lies in wait under the skin.
		act = Act.NONE
		_act_time = 0.0
		_tell_u = 0.0
		_think = minf(_think, 0.2)
		return
	act = Act.HATSU
	_act_time = 0.0
	_line_landed = false


func _hatsu_done() -> void:
	var was_line := _hatsu_id == LINE and act == Act.HATSU
	if act == Act.HATSU:
		hatsu.let_go(_hatsu_id)
	act = Act.NONE
	_act_time = 0.0
	_tell_u = 0.0
	aim_yaw = NAN
	_since_attack = 0.0
	_think = 0.0 # Decide at once: a held body is there to be hit.
	if was_line and not _line_landed and phase == Phase.FIGHTING:
		notebook.line_result(&"dodged")
		barks.say(&"line_dodged")


func _on_silk_contact(contact: HatsuContact, index: int) -> void:
	if contact == null or contact.target != opponent or not contact.first:
		return
	var id: StringName = hatsu.id_at(index)
	if id == LINE and act == Act.HATSU and not _line_landed:
		_line_landed = true
		var guarded := hatsu.last_resist < 0.9
		notebook.line_result(&"guarded" if guarded else &"caught")
		barks.say(&"line_guarded" if guarded else &"line_caught")
	elif id == COCOON:
		notebook.cocoon_hits += 1
		barks.say(&"cocoon")


# --- The information war (KnowledgeWatch) ------------------------------------------------

## Who she is in the knowledge book (a wanderer by seed, Oboro by name).
func knowledge_id() -> String:
	return "tsumugi"


func knowledge_kind() -> StringName:
	return &"partner"


## Her Hatsu's cloak when she isn't hiding a cast on purpose (Oboro: his phase's veil).
func _base_cloak() -> float:
	return 0.0


## OpponentHatsu asks before a contact applies: the strength it lands with on
## its target (0 = stepped clear of it), from what that target knows.
func hatsu_factor_on(contact: HatsuContact, index: int) -> float:
	return watch.factor_on_player(contact, index) if contact and contact.target == opponent else 1.0


func after_hatsu_contact(contact: HatsuContact, index: int) -> void:
	if contact and contact.target == opponent:
		watch.after_contact_on_player(contact, index)


## 0..1 through her Hatsu tell (-1 when not winding one up), for the aura's
## colour and the tell glyph.
func hatsu_tell_progress() -> float:
	return _tell_u if act == Act.HATSU_TELL else -1.0


## The move she is winding up ({} none).
func telling_move() -> Dictionary:
	return hatsu.move_of(_hatsu_id) if act == Act.HATSU_TELL and hatsu else {}


## The false tell's moment: the name broken off, and the blow into whatever
## the opponent did about it (a dodge, a guard raised for nothing).
func _break_off_feint() -> void:
	watch.partner_tell_ended(false, _tell_u)
	_hatsu_feint = false
	hatsu.set_spin(0.0)
	barks.call_name("", -1.0)
	flow.clear_ryu()
	act = Act.NONE
	_act_time = 0.0
	_tell_u = 0.0
	aim_yaw = NAN
	_since_hatsu = maxf(0.0, _since_hatsu - 2.0)
	if opponent and _flat_distance(opponent.global_position) < profile.reach + 1.6:
		_start_move(Move.HEAVY if _rng.randf() < 0.5 else Move.JAB, R.TORSO, false)
		_tell *= 0.5
	else:
		_think = 0.0


## A tell of the opponent's Hatsu began (KnowledgeWatch): answer it after
## its reaction time, if it knows the move.
func on_their_tell(_index: int) -> void:
	if phase != Phase.FIGHTING or not autonomous:
		return
	_tell_reflex_in = profile.reaction * _rng.randf_range(0.85, 1.15)


func _answer_their_tell() -> void:
	if act != Act.NONE and act != Act.GUARD:
		return
	if not NenEffects.can_act_of(self) or opponent == null:
		return
	var seen := _seen()
	match brain.tell_reflex(seen, flare_ready()):
		OpponentBrain.Reflex.SLIP:
			act = Act.SLIP
			_act_time = 0.0
			_stagger_time = 0.38
			_circle = -_circle
			footwork.urgency = 2.0
			Sfx.play_at(FOLEY + "scuff/tatami", global_position, &"Body", -8.0)
		OpponentBrain.Reflex.GUARD:
			_raise_guard(0.8)
		OpponentBrain.Reflex.FLARE:
			_armour_left = maxf(_armour_left, 1.2)
			_do_flare()
		_:
			return
	watch.answered += 1
	_on_read(true)


## Someone was read: she answered a move of yours she knew (`by_partner`),
## or you learnt something of hers. Her bark, and Oboro's word the first time.
func _on_read(by_partner: bool) -> void:
	if not by_partner or phase != Phase.FIGHTING:
		return
	barks.say(&"read_you")
	TargetRead.mentor_remark_once(MentorBarks.READ_REMARK)


## Carriers aim with her eyes: from `from` at the opponent's chest, an Adept
## leading a moving target by half of where it is going (a change of
## direction while she says the name still beats it).
func hatsu_aim(from: Vector3) -> Vector3:
	var target := opponent if opponent and is_instance_valid(opponent) else null
	if target == null:
		return visual.global_basis.z
	var aim := target.global_position + Vector3.UP * 1.1
	if level >= OpponentTier.Level.ADEPT and target is CharacterBody3D:
		var v := (target as CharacterBody3D).velocity
		v.y = 0.0
		aim += v * (from.distance_to(aim) / 34.0) * 0.5
	var d := aim - from
	return d.normalized() if d.length() > 0.05 else visual.global_basis.z


func hatsu_aim_ray() -> Dictionary:
	var eyes := global_position + Vector3.UP * 1.55
	return {"origin": eyes, "normal": hatsu_aim(eyes)}


## Her nodes can't make anything right now (sealed, spent).
func hatsu_blocked() -> bool:
	return _sealed() or aura.is_exhausted


## A carrier of hers jolts "its user's camera": the player's view feels it a
## little when close.
func _forward_trauma(amount: float) -> void:
	var player := _player()
	if player == null or not ("camera_rig" in player):
		return
	var d := _flat_distance(player.global_position)
	if d < 7.0 and player.camera_rig:
		player.camera_rig.add_trauma(amount * 0.35 * (1.0 - d / 7.0))


## What she reads of the opponent's own Hatsu: a ranged move gathering or
## flying, a field (its edge, and the way out of it).
func _read_their_hatsu(nen: Object, seen: OpponentBrain.Seen) -> void:
	_field_away = Vector3.ZERO
	var h: Variant = nen.get(&"hatsu")
	if not (h is Object) or not is_instance_valid(h) or not (h as Object).has_method(&"carrier_of_move"):
		return
	var list: Array = (h as Object).call(&"moves")
	for i in list.size():
		var reach := HatsuParts.reach(HatsuParts.carrier_of(list[i]))
		var c: Variant = (h as Object).call(&"carrier_of_move", i)
		var current := int((h as Object).get(&"move_index")) == i
		var gathering := current and float((h as Object).get(&"charge")) > 0.05
		if reach == HatsuParts.Reach.RANGED and (gathering or (c is HatsuCarrier and (c as HatsuCarrier).is_active())):
			seen.their_ranged = true
		if not (c is HatsuCarrier) or not (c as HatsuCarrier).is_active():
			continue
		var centre: Variant = (c as Object).get(&"_centre")
		var radius: Variant = (c as Object).get(&"_radius")
		if centre is Vector3 and (radius is float) and float(radius) > 0.3:
			var edge := _flat_distance(centre) - float(radius)
			if edge < seen.their_field:
				seen.their_field = edge
				var away: Vector3 = global_position - (centre as Vector3)
				away.y = 0.0
				_field_away = away.normalized() if away.length() > 0.05 else -visual.global_basis.z


## Everything she keeps track of in the opponent over a bout (OpponentNotebook).
func _read_opponent(player: Node3D, distance: float, delta: float) -> void:
	_dist_slow = lerpf(_dist_slow, distance, 1.0 - exp(-2.5 * delta))
	var combat: Object = player.get(&"combat")
	var striking := combat != null and bool(combat.get(&"striking"))
	var guarding := combat != null and bool(combat.get(&"guarding"))
	_since_their_strike = 0.0 if striking else _since_their_strike + delta
	_since_their_end += delta
	# Their guard held without a blow: turtling (a grab's cue).
	if guarding and not striking:
		_their_guard_time += delta
		if _their_guard_time > 0.6:
			notebook.turtled(delta)
	else:
		_their_guard_time = 0.0
	if _their_striking and not striking:
		# Broken off before its active frame: a feint, not a whiff. A master
		# knows the difference (the feinter is not stuck in a recovery).
		var feinted := profile.bites > 0.0 and _time < _their_active_at - 0.01
		_on_their_blow_ended()
		_since_their_end = 0.0
		_their_guard_seen = guarding
		_after_pending = true
		_end_distance = distance
		# A big blow that found nothing: their recovery is the window.
		if not _their_hit and not feinted and _their_move_id in OpponentBrain.THEIR_COMMITTED and distance < profile.reach + 1.6:
			_whiff_left = 0.55
			_whiff_at = _time
			notebook.whiff_seen()
			if autonomous and act == Act.NONE and NenEffects.can_act_of(self) and distance < profile.reach + profile.punish_reach - 0.1 \
					and _rng.randf() < profile.punish_chance:
				var high := level >= OpponentTier.Level.STEADY and _rng.randf() < profile.high_low * 0.35
				_start_move(Move.HIGH_KICK if high else Move.HEAVY, R.HEAD if high else R.TORSO, false)
				_tell *= 0.45
				_bias_want = 0.6 * profile.bias_skill
		# Their guard keeps dropping after they swing: be there when it does.
		if autonomous and act == Act.NONE and NenEffects.can_act_of(self) and brain.counter_after_strike(_seen()):
			_start_move(Move.JAB, R.HEAD, false)
			_tell *= 0.45
			if brain.habit(&"drops_guard") > 0.5:
				barks.say(&"counter_guard")
	_their_striking = striking
	if _after_pending:
		_their_guard_seen = _their_guard_seen or guarding
		if _since_their_end >= 0.45:
			_after_pending = false
			if _end_distance < profile.reach + 1.0:
				notebook.after_strike(_their_guard_seen)
	var nen: Object = player.get(&"nen")
	var ren := false
	if nen:
		var their_aura: AuraState = nen.get(&"aura")
		var their_flow: AuraFlow = nen.get(&"flow")
		ren = their_aura != null and their_aura.mode == AuraState.Mode.REN
		if their_flow:
			if their_flow.ko_charge > 0.12:
				_their_ko_time += delta
				if _their_ko_time > 0.5 and not _their_ko_noted:
					_their_ko_noted = true
					notebook.ko_seen()
			elif their_flow.ko_charge < 0.05:
				_their_ko_time = 0.0
				_their_ko_noted = false
			if their_flow.gyo and not _their_gyo:
				notebook.gyo_seen()
			_their_gyo = their_flow.gyo
		var in_s: Variant = nen.get(&"in_strength")
		var hiding := in_s != null and float(in_s) > 0.3
		if hiding and not _their_in:
			notebook.in_seen()
		_their_in = hiding
		_watch_their_hatsu(nen.get(&"hatsu"))
	notebook.observe(delta, ren, distance > profile.outside + 1.4)


## Their blow just stopped: was it broken off before it could land (a feint,
## not cut short by a blow of its own)? A master that had committed a defence
## to it (a reflex pending, a guard or a timed parry) may bite: it reels.
func _on_their_blow_ended() -> void:
	if phase != Phase.FIGHTING or _their_hit or _time >= _their_active_at - 0.01 or _time - _landed_at < 0.2:
		return
	if act == Act.STRIKE or act == Act.STAGGER or act == Act.PARRIED:
		return
	var committed := _reflex_in >= 0.0 or _parry_at >= 0.0 or act == Act.GUARD or act == Act.SLIP or act == Act.CHECK
	var bit := committed and brain.bites_on_feint()
	notebook.feint_seen(bit)
	if not bit:
		return
	_reflex_in = -1.0
	_parry_at = -1.0
	_predict_at = -1.0
	if act == Act.GUARD:
		_drop_guard_quiet()
	elif act != Act.NONE:
		_cancel_move()
	act = Act.STAGGER
	_act_time = 0.0
	_stagger_time = profile.bite_reel
	_flinch_vel += Vector3(-60.0, 0.0, 30.0)
	_head_snap_vel += 60.0
	NenEffectCaption.spawn(self, global_position + Vector3.UP * 2.05, "FOOLED", Color(0.95, 0.97, 1.0))


func _watch_their_hatsu(h: Variant) -> void:
	var current: Object = h as Object if h is Object and is_instance_valid(h) else null
	if current == _watched_hatsu:
		return
	if _watched_hatsu and is_instance_valid(_watched_hatsu) and _watched_hatsu.has_signal(&"move_fired") \
			and _watched_hatsu.is_connected(&"move_fired", _on_their_hatsu):
		_watched_hatsu.disconnect(&"move_fired", _on_their_hatsu)
	_watched_hatsu = current
	if current and current.has_signal(&"move_fired"):
		current.connect(&"move_fired", _on_their_hatsu)


func _on_their_hatsu(index: int) -> void:
	if phase != Phase.FIGHTING or _watched_hatsu == null or not _watched_hatsu.has_method(&"moves"):
		return
	var list: Array = _watched_hatsu.call(&"moves")
	if index < list.size():
		notebook.hatsu_seen(HatsuParts.reach(HatsuParts.carrier_of(list[index])))


## Held by someone's Nen (a bind, a compel): she fights it where it shows,
## and once it has had her a moment, a Steady or Adept partner tries to
## break one weaker than she is with a Ren flare (a share of her reserve).
func _step_hold(delta: float) -> void:
	var fx := NenEffects.find(self)
	var held := 0.0
	var kind := &""
	var pull := Vector3.ZERO
	if fx:
		if fx.has(&"bind"):
			held = fx.strength_of(&"bind")
			kind = &"bind"
			var src := fx.source_of(&"bind")
			if src:
				pull = src.global_position - global_position
		if fx.compel_strength() > maxf(held, 0.05):
			held = fx.compel_strength()
			kind = &"compel"
			pull = fx.compel_direction()
	if held <= 0.05:
		_hold_time = 0.0
		_hold_tried = false
		watch.hold_known = 0.0
		_struggle_w = move_toward(_struggle_w, 0.0, delta * 3.0)
		return
	_hold_time += delta
	_struggle_w = move_toward(_struggle_w, clampf(held / NenEffects.FULL_HOLD, 0.35, 1.0), delta * 4.0)
	pull.y = 0.0
	if pull.length_squared() > 1e-4:
		_struggle_local = visual.global_basis.inverse() * pull.normalized()
	if kind == &"compel" and _hold_time > 0.3:
		barks.say(&"compelled")
	# A hold it has read is met with the flare ready: tried sooner, surer.
	var known := watch.hold_known if fx.source_of(kind) == opponent or kind == &"compel" else 0.0
	if not _hold_tried and _hold_time > 0.45 / (1.0 + 0.6 * known * profile.counters_known) and phase == Phase.FIGHTING:
		_hold_tried = true
		if brain.break_hold(held, aura.reserve_ratio, known):
			_ren_break(fx, kind)
			if known > 0.3:
				_on_read(true)


func _ren_break(fx: NenEffects, kind: StringName) -> void:
	aura.spend(stats.reserve_max * BREAK_COST)
	if aura.set_mode(AuraState.Mode.REN):
		aura.ren_drive = 1.0
		_ren_left = 0.7
	aura_view.burst(0.9)
	NenSfx.play(&"ren_burst", self, -2.0, 0.95)
	if kind == &"compel":
		fx.release_compel()
	else:
		fx.clear(&"bind")
	_burst_free = 1.0
	_struggle_w = 0.0
	NenEffectCaption.spawn(self, global_position + Vector3.UP * 2.0, "BROKE FREE", Color(1, 1, 1), true)
	barks.say(&"break_bind")


## The post-bout card: how it ended, how long it took, what she noticed.
func make_card(outcome: String) -> Dictionary:
	var you := 1.0
	var player := opponent if opponent and is_instance_valid(opponent) else null
	var combat: Object = player.get(&"combat") if player else null
	if combat:
		you = float(combat.get(&"health")) / maxf(float(combat.get(&"max_health")), 1.0)
	var her := health / maxf(profile.max_health, 1.0)
	var title := ""
	var kanji := ""
	match outcome:
		"yielded":
			kanji = "勝"
			title = "%s yields" % display_name
		"stopped":
			kanji = "止"
			title = "%s stops it: you are spent" % display_name
		"time":
			kanji = "時"
			title = "Time: you led" if you > her else ("Time: %s led" % pronoun if her > you else "Time: even")
		_:
			kanji = "止"
			title = "Bout over"
	return {
		"outcome": outcome, "kanji": kanji, "title": title,
		"time": bout_time, "level": level,
		"notes": notebook.notes(3),
		"ability": hatsu.ability_name() if hatsu and hatsu.has_moves() else "",
		"ability_kanji": hatsu.ability_kanji() if hatsu else "",
		"name": display_name, "pronoun": pronoun,
		"tier": [], "unlocked": [],
	}


# --- Taking blows -----------------------------------------------------------------------

## Resolves a blow against the region it touched, the same rule as the player:
## a raised guard facing the blow catches head and body shots on the forearm,
## through GuardState: parried (nothing lands, the striker reels), blocked
## (BLOCK_FACTOR, the guard wears), or broken (the aura bursts off the
## forearms and the blow lands clean). A raised knee (CHECK) takes a low kick
## on the shin. Grabs go round a guard; a throw of whoever holds it lands.
## The result's `outcome` says which (GuardState.Outcome).
func take_strike(strike: Strike) -> DamageModel.Result:
	if _down_t >= DOWN_FALL * 0.6:
		return DamageModel.Result.new() # Down: nobody hits a body on the floor here.
	if _tech_t >= 0.0 or _tumble_finish >= 0.0:
		return DamageModel.Result.new() # Rolling up out of a launch: untouchable.
	# A Hatsu blow of theirs it knows is taken braced; one from a trap it
	# never saw laid lands harder (KnowledgeWatch).
	var known_factor := watch.factor_on_partner_strike(strike)
	if not is_equal_approx(known_factor, 1.0):
		strike.base_damage *= known_factor
	var id := strike_id(strike)
	var is_throw := id == &"throw" or (strike.kind == &"grab" and act == Act.HELD and strike.knockback.length_squared() > 1.0)
	if strike.kind == &"grab" and not is_throw:
		return _take_grab(strike)
	if is_throw:
		_held_by = null
		if act == Act.HELD:
			act = Act.NONE
	var region := region_at(strike.point)
	var blocked := false
	var outcome := GuardState.Outcome.HIT
	var forward := visual.global_basis.z
	var facing := forward.dot(-strike.direction) > 0.3
	var low := region == R.LEFT_LEG or region == R.RIGHT_LEG
	var guard_density := flow.density(R.LEFT_ARM)
	if act == Act.GUARD and facing and not low and not is_throw:
		outcome = guard.resolve(strike.guard_wear, _time, guard_density, strike.unblockable) as GuardState.Outcome
	elif act == Act.CHECK and facing and low and not strike.unblockable:
		outcome = GuardState.Outcome.BLOCK # Taken on the raised shin.
	if outcome == GuardState.Outcome.PARRY:
		return _parried_their_blow(strike, guard_density)
	if outcome == GuardState.Outcome.BLOCK:
		blocked = true
		region = R.LEFT_ARM if act == Act.GUARD else R.LEFT_LEG
	if phase == Phase.FIGHTING and heavy_open() and not blocked and strike.attacker == opponent:
		notebook.punished_her += 1
	var fx := NenEffects.find(self)
	var defence := flow.density(region) * (fx.defence_scale() if fx else 1.0)
	var result := DamageModel.resolve(strike.base_damage, strike.attacker_density, defence, strike.strength, blocked)
	result.region = region
	result.outcome = outcome
	last_taken = result
	if fx:
		fx.notify_struck(strike)
	if phase != Phase.YIELDING:
		health = maxf(0.0, health - result.damage)
	# Cocoon lying in wait answers the blow.
	var riposte := false
	if hatsu and phase == Phase.FIGHTING:
		var attacker := strike.attacker as Node3D if strike.attacker is Node3D else opponent
		riposte = hatsu.on_struck(attacker)
	if result.damage > 12.0 and phase == Phase.FIGHTING:
		barks.say(&"hit_hard")
	_regen_wait = 3.0
	aura.strain = maxf(aura.strain, clampf(0.4 + result.damage / 30.0, 0.0, 1.0))
	var extra := strike.caption
	if extra == "" and strike.ko_charge > 0.0:
		extra = "KO"
	if outcome == GuardState.Outcome.BREAK:
		_guard_shattered(strike)
		extra = "GUARD BROKEN" if extra == "" else extra
	# The counter window: a move whose tell they know is broken by any clean
	# blow while she winds it up (unknown, only a heavy one breaks it).
	var read_break := act == Act.HATSU_TELL and not blocked and result.damage > 0.0 and strike.attacker == opponent \
		and watch.active and watch.you.counter_open(hatsu.move_of(_hatsu_id))
	if read_break and extra == "":
		extra = "READ"
	DamageNumber.spawn(get_tree().current_scene, strike.point, result, extra)
	if read_break:
		_cancel_move()
		act = Act.STAGGER
		_act_time = 0.0
		_stagger_time = READ_BREAK
	_react(strike, result)
	# A blow that springs her Riposte doesn't floor her: she was braced for
	# it, and the pool blooms round her feet with the striker still in it
	# (floored, she'd slide off and carry it away from them).
	var launched := not blocked and result.damage > 0.0 and \
		(("launch" in strike and bool(strike.get(&"launch"))) or strike.knockback.y > 2.2 or (_launched and strike.knockback.y > 0.3))
	var floored := Strike.floors(strike, result, 24.0) or (is_throw and not launched)
	# A clean low kick hard enough sweeps the legs.
	if low and not blocked and id == &"low_kick" and result.damage >= 9.0:
		floored = true
	if not riposte and launched and (phase == Phase.FIGHTING or phase == Phase.DRILL or phase == Phase.WAITING):
		_thrown = is_throw
		_start_tumble(strike)
	elif not riposte and floored and (phase == Phase.FIGHTING or phase == Phase.DRILL or phase == Phase.WAITING):
		_thrown = is_throw
		_knock_down(strike.direction * maxf(minf(strike.impulse / BODY_MASS, MAX_SHOVE), 3.5) + _flat(strike.knockback))
	# Sent flying: a wall in the way splats it.
	if not blocked and _flat(velocity).length() > SPLAT_SPEED:
		_splat_watch = 0.6
	hit_taken.emit(result)
	if in_bout and phase == Phase.FIGHTING and health <= profile.max_health * profile.yield_at and _down_t < 0.0:
		_yield()
	return result


## Their blow met a guard raised on time: turned aside for nothing, a sharp
## flash, and the striker reels (on_parried, theirs). It answers at once.
func _parried_their_blow(strike: Strike, guard_density: float) -> DamageModel.Result:
	var result := DamageModel.Result.new()
	result.damage = 0.0
	result.blocked = true
	result.region = R.LEFT_ARM
	result.attacker_density = strike.attacker_density
	result.defender_density = guard_density
	result.outcome = GuardState.Outcome.PARRY
	last_taken = result
	var scene := get_tree().current_scene
	FeelFx.parry_flash(scene, strike.point, -strike.direction)
	NenSfx.play(&"parry", strike.point, 0.0, _rng.randf_range(0.97, 1.05))
	_flinch_vel += Vector3(-40.0, 0.0, 0.0)
	if phase == Phase.FIGHTING:
		notebook.parry_seen(false)
	var attacker := strike.attacker as Node3D
	if attacker and attacker != self:
		_call_on(attacker, &"on_parried", self)
	# The counter: guard down and straight in while they reel.
	if phase == Phase.FIGHTING and autonomous:
		_drop_guard_quiet()
		_start_move(Move.HEAVY if level >= OpponentTier.Level.STEADY else Move.JAB, R.TORSO, false)
		_tell *= 0.4
		_bias_want = 0.6 * profile.bias_skill
	hit_taken.emit(result)
	return result


## The guard gave: the aura bursts off the forearms, the arms are knocked
## down and it reels, open, for GUARD_BREAK_REEL.
func _guard_shattered(strike: Strike) -> void:
	var arms := legs.world_point("LeftForeArm") if legs.points_ready else strike.point
	FeelFx.guard_shatter(get_tree().current_scene, arms.lerp(strike.point, 0.5))
	NenSfx.play(&"guard_break", strike.point, 0.0)
	flow.clear_ryu()
	_cancel_move()
	act = Act.STAGGER
	_act_time = 0.0
	_stagger_time = GUARD_BREAK_REEL
	_forward_trauma(0.5)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## Body region nearest a world point (from the posed bones).
func region_at(point: Vector3) -> int:
	if not legs.points_ready:
		var local := visual.global_transform.affine_inverse() * point
		return R.HEAD if local.y > 1.5 else (R.TORSO if local.y > 0.95 else R.LEFT_LEG)
	var segments := [
		[R.HEAD, "Neck", "HeadTop_End"], [R.TORSO, "Hips", "Spine2"], [R.TORSO, "Spine2", "Neck"],
		[R.LEFT_ARM, "LeftArm", "LeftForeArm"], [R.LEFT_ARM, "LeftForeArm", "LeftHandMiddle1"],
		[R.RIGHT_ARM, "RightArm", "RightForeArm"], [R.RIGHT_ARM, "RightForeArm", "RightHandMiddle1"],
		[R.LEFT_LEG, "LeftUpLeg", "LeftLeg"], [R.LEFT_LEG, "LeftLeg", "LeftFoot"],
		[R.RIGHT_LEG, "RightUpLeg", "RightLeg"], [R.RIGHT_LEG, "RightLeg", "RightFoot"],
	]
	var best := R.TORSO
	var nearest := INF
	for s: Array in segments:
		var a := legs.world_point(s[1])
		var b := legs.world_point(s[2])
		var d := point.distance_to(Geometry3D.get_closest_point_to_segment(point, a, b))
		# The trunk is thicker than a limb: favour it a little.
		if s[0] == R.TORSO:
			d -= 0.06
		elif s[0] == R.HEAD:
			d -= 0.03
		if d < nearest:
			nearest = d
			best = s[0]
	return best


## The body's answer to a blow: a directional flinch by region and kind, a
## shove (capped: a Ren blow doesn't fire a body across the mat), the
## launch of a clean hit (`strike.knockback`), and if it was hard enough a
## stagger that breaks off whatever it was winding up.
## - head: the head snaps back; a roundhouse to it spins the body round
## - body: folds forward (a heavy deeper)
## - legs: the knee buckles on the side hit (a low kick deeper)
## - uppercut: the head and chest lift with the launch; axe kick: driven down
func _react(strike: Strike, result: DamageModel.Result) -> void:
	var local := visual.global_basis.inverse() * strike.direction
	var force := clampf(result.damage / 18.0, 0.15, 1.6)
	var id := strike_id(strike)
	if result.blocked:
		force *= 0.45
	# Ren armour: a light blow on a body in Ren doesn't move it.
	var armoured := is_armoured(strike, result)
	if armoured:
		force *= 0.35
	# The shared reaction springs (ProceduralPose.take_hit): spins, buckles,
	# stagger steps, the guard shoved back. Same look on every fighter.
	if pose:
		var kind := strike.move.kind if strike.move else -1
		if id == &"low_kick":
			kind = StrikeMove.Kind.LOW_KICK
		elif id == &"roundhouse":
			kind = StrikeMove.Kind.ROUNDHOUSE
		pose.take_hit(local, force * (1.25 if strike.ko_charge > 0.0 else 1.0), result.region, kind, result.blocked)
	# Pushed from the front: bend back; from a side: bend away from it.
	_flinch_vel += Vector3(-local.z * 160.0, local.x * 120.0, -local.x * 90.0) * force
	match result.region:
		R.HEAD:
			_head_snap_vel += 260.0 * force
		R.TORSO:
			if not result.blocked:
				_flinch_vel.x -= (300.0 if id in [&"heavy", &"cross", &"dash_strike"] else 230.0) * force # A body shot folds it forward.
		R.LEFT_LEG, R.RIGHT_LEG:
			_hip_push.y -= 2.5 * force
	if not result.blocked:
		match id:
			&"uppercut":
				_head_snap_vel += 320.0 * force
				_flinch_vel.x += 140.0 * force
			&"axe_kick", &"air_stomp":
				_head_snap_vel -= 240.0 * force
				_flinch_vel.x -= 160.0 * force
				_hip_push.y -= 4.0 * force
	var push := strike.direction * strike.impulse / BODY_MASS
	push = Vector3(push.x, 0.0, push.z).limit_length(MAX_SHOVE)
	# A guard holds its ground better the denser its forearms (pushback reads).
	velocity += push * (0.6 if result.blocked else 1.0)
	if not result.blocked and result.outcome != GuardState.Outcome.PARRY and strike.knockback.length_squared() > 0.01:
		var k := strike.knockback
		velocity += Vector3(k.x, 0.0, k.z)
		if k.y > 0.3 and is_inside_tree():
			velocity.y = maxf(velocity.y, k.y)
			_airborne = true
	if push.length() > 1.6 and is_inside_tree():
		FeelFx.dust(get_tree().current_scene, global_position, push, clampf(push.length() / 6.0, 0.2, 0.6))
	footwork.urgency = 1.8
	var counter_hit := "counter_hit" in strike and bool(strike.get(&"counter_hit"))
	# A heavy-class blow staggers even when Ren has cut its damage: armour
	# only shrugs off lights, the weight of a heavy still moves the body.
	var heavy_blow := id in OpponentBrain.THEIR_HEAVY and result.damage > 2.0
	if not result.blocked and not armoured and (result.damage > 7.0 or heavy_blow or (strike.counter and result.damage > 0.0)) and act != Act.STAGGER:
		if act == Act.STRIKE and OpponentMoves.is_kick(_move):
			_plant_kick()
		_cancel_move()
		act = Act.STAGGER
		_act_time = 0.0
		_stagger_time = clampf(0.22 + result.damage / 45.0, 0.25, 0.8)
		if counter_hit:
			# Caught winding up its own blow: a sure, longer stun.
			_stagger_time = maxf(_stagger_time, 0.7)
			_head_snap_vel += 120.0
	if result.damage > 10.0:
		Sfx.play_at(FOLEY + "body/thump", strike.point, &"Body", -10.0 + minf(result.damage / 4.0, 8.0))


## Back on the floor after a launch: knees take it, a puff of dust.
func _on_landed_from_launch() -> void:
	if not is_inside_tree():
		return
	if _launched:
		_land_from_tumble()
		return
	FeelFx.dust(get_tree().current_scene, global_position, velocity, 0.5)
	Sfx.play_at(FOLEY + "land/tatami", global_position, &"Body", -8.0)
	_hip_push.y -= 4.0


# --- Ren flare, armour, launches, juggles, wall splats ---------------------------------

## A Ren flare could go off now: off cooldown, Ren usable, the AP for it.
func flare_ready() -> bool:
	return _time >= _flare_ready_at and not aura.is_exhausted and not _sealed() and not winded \
		and aura.reserve > stats.reserve_max * 0.2 and aura.reserve >= FLARE_COST


## Its strength (0.3..1.2) from how much Ren it has trained.
func flare_power() -> float:
	if profile == null or profile.progress == null:
		return 0.6
	return clampf(0.45 + 0.6 * profile.progress.skill(NenProgress.Technique.REN), 0.3, 1.2)


## Raises Ren as a flare: the aura bursts out of the whole body (the
## open-chest pose, ProceduralPose.ren_flare), and the opponent within
## FLARE_RADIUS is shoved off and its windup broken: on_ren_flare(self,
## strength) where it has one, else a plain shove and a cancelled windup.
## Ren stays up for a moment after.
func _do_flare() -> bool:
	if not flare_ready():
		return false
	if act == Act.GUARD:
		_drop_guard_quiet()
	elif act == Act.TELL or act == Act.FEINT_BACK:
		_cancel_move()
	var power := flare_power()
	aura.spend(FLARE_COST)
	_flare_ready_at = _time + FLARE_COOLDOWN
	if aura.set_mode(AuraState.Mode.REN):
		aura.ren_drive = 1.0
	_ren_left = maxf(_ren_left, 1.2)
	_flare_pose = FLARE_POSE_TIME
	aura_view.burst(0.9 * power)
	var scene := get_tree().current_scene if is_inside_tree() else null
	if scene and _feel_has(&"ren_flare"):
		(FeelFx as Script).call(&"ren_flare", scene, global_position, power)
	NenSfx.play(&"ren_flare", self, -6.0, 1.08)
	var target := opponent
	if target and is_instance_valid(target):
		var d := _flat_distance(target.global_position)
		if d <= FLARE_RADIUS:
			var strength := power * (1.0 - 0.6 * pow(d / FLARE_RADIUS, 2.0))
			if target.has_method(&"on_ren_flare"):
				target.call(&"on_ren_flare", self, strength)
			else:
				_shove_by_flare(target, strength)
	return true


## A flare on a body without on_ren_flare (the player, until its receiver
## exists): pushed off, a windup in progress cancelled.
func _shove_by_flare(target: Node3D, strength: float) -> void:
	var away := target.global_position - global_position
	away.y = 0.0
	away = away.normalized() if away.length_squared() > 1e-4 else _forward_of(self)
	if target is CharacterBody3D:
		(target as CharacterBody3D).velocity += away * (2.0 + 4.0 * strength)
	var combat: Object = target.get(&"combat")
	if combat and bool(combat.get(&"striking")) and combat.has_method(&"cancel") and strength > 0.25:
		var seq: Object = combat.get(&"seq")
		var current: StrikeMove = seq.get(&"current") if seq else null
		if current == null or float(seq.get(&"time")) < current.active_start:
			combat.call(&"cancel")


## Someone's Ren flare reached it (NenController, another fighter): shoved
## off, harder the closer and the stronger, less if its own Ren meets it (a
## body in Ren is braced, Ren held as armour more so). A windup or a guard
## in progress is broken: it staggers back a beat, open.
func on_ren_flare(from: Node3D, strength: float) -> void:
	if from == null or not is_instance_valid(from) or from == self or _down_t >= 0.0 or _launched:
		return
	var away := global_position - from.global_position
	away.y = 0.0
	away = away.normalized() if away.length_squared() > 1e-4 else -_forward_of(self)
	var resist := 1.0
	if aura.mode == AuraState.Mode.REN:
		resist -= 0.5 * clampf(aura.ren_power, 0.0, 1.0)
	if _armour_left > 0.0:
		resist -= 0.15
	resist = clampf(resist, 0.3, 1.0)
	var s := clampf(strength, 0.0, 1.5) * resist
	velocity += (away * (2.0 + 4.5 * s)).limit_length(MAX_SHOVE)
	var winding := act == Act.TELL or act == Act.HATSU_TELL or act == Act.FEINT_BACK \
		or (act == Act.STRIKE and _strike != null and _act_time < _strike.active_start)
	if (winding or act == Act.GUARD) and s > 0.2:
		if act == Act.GUARD:
			_drop_guard_quiet()
		else:
			if act == Act.STRIKE and OpponentMoves.is_kick(_move):
				_plant_kick()
			_cancel_move()
		act = Act.STAGGER
		_act_time = 0.0
		_stagger_time = 0.2 + 0.4 * s
	var local := visual.global_basis.inverse() * away
	_flinch_vel += Vector3(-local.z * 150.0, local.x * 100.0, 0.0) * s
	_head_snap_vel += 90.0 * s
	if pose:
		pose.take_hit(local, 0.4 + 0.6 * s, R.TORSO)
	footwork.urgency = 2.0
	if is_inside_tree() and s > 0.3:
		FeelFx.dust(get_tree().current_scene, global_position, away, clampf(s * 0.6, 0.2, 0.6))


## True while a light blow wouldn't flinch it: Ren up at some power and the
## blow light, not a counter, not Ko, not charged.
func is_armoured(strike: Strike, result: DamageModel.Result) -> bool:
	if aura.mode != AuraState.Mode.REN or aura.ren_power < 0.3 or result.blocked:
		return false
	if strike.counter or strike.ko_charge > 0.0 or ("charge" in strike and float(strike.get(&"charge")) > 0.2):
		return false
	return result.damage < ARMOUR_LIGHT and not (strike_id(strike) in OpponentBrain.THEIR_HEAVY)


## Launched off its feet: it tumbles through the air (ProceduralPose.tumble)
## until it lands, a juggle blow re-lifting it (each with more gravity,
## Strike.juggle_gravity_scale, so it drops out of reach on its own).
func _start_tumble(strike: Strike) -> void:
	if act == Act.STRIKE and OpponentMoves.is_kick(_move):
		_plant_kick()
	if _launched:
		_juggled += 1
	else:
		_juggled = 0
		_tumble_t = 0.0
		_tumble_p0 = 0.0
		_tumble_t0 = 0.0
	var p_now := _tumble_progress_raw()
	_cancel_move()
	act = Act.STAGGER
	_act_time = 0.0
	_stagger_time = 99.0 # Until it lands.
	_launched = true
	_airborne = true
	_tumble_finish = -1.0
	var lift := maxf(strike.knockback.y, 2.6 if _juggled == 0 else 0.0)
	if "juggle_count" in strike and int(strike.get(&"juggle_count")) >= Strike.JUGGLE_CAP:
		lift = 0.0 # Let fall.
	velocity.y = maxf(velocity.y, lift)
	var flat := _flat(strike.direction)
	if flat.length_squared() > 0.01 and _juggled == 0:
		facing = atan2(-flat.x, -flat.z)
		visual.rotation.y = facing
	# Re-time the tumble so it lands as the body does (never turning back).
	var g := LAUNCH_GRAVITY * Strike.juggle_gravity_scale(_juggled)
	var vy := maxf(velocity.y, 0.0)
	_tumble_p0 = p_now
	_tumble_t0 = _tumble_t
	_tumble_len = maxf((vy + sqrt(vy * vy + 2.0 * g * 0.05)) / g, 0.25)


func _tumble_progress_raw() -> float:
	if not _launched:
		return 0.0
	var u := clampf((_tumble_t - _tumble_t0) / _tumble_len, 0.0, 1.0)
	return lerpf(_tumble_p0, 0.92, u)


## The pose's tumble progress (0 = not launched): runs to 0.92 in the air,
## then finishes to 1 (lying) over a beat after it lands.
func _tumble_progress() -> float:
	if _tumble_finish >= 0.0:
		return lerpf(0.92, 1.0, clampf(_tumble_finish / 0.12, 0.0, 1.0))
	return maxf(_tumble_progress_raw(), 0.001) if _launched else 0.0


## Down from a launch: the tumble finishes onto the back, then it techs (a
## roll straight back up, untouchable) or lies and gets up like a knockdown.
func _land_from_tumble() -> void:
	_launched = false
	_tumble_finish = 0.0
	FeelFx.dust(get_tree().current_scene, global_position, velocity, 0.6)
	Sfx.play_at(FOLEY + "body/thump", global_position, &"Body", -5.0)
	if _thrown:
		_thrown = false
		NenSfx.play(&"throw_land", global_position, 0.0)
	velocity = Vector3(velocity.x * 0.4, 0.0, velocity.z * 0.4)


## Launch tumble, tech and wall splat clocks (each physics frame).
func _step_air_and_wall(delta: float) -> void:
	_their_launch_t += delta
	if opponent is CharacterBody3D and is_instance_valid(opponent) and (opponent as CharacterBody3D).is_on_floor() \
			and _their_launch_t > 0.25:
		_juggle_hits = 0
	if _launched:
		_tumble_t += delta
	if _tumble_finish >= 0.0:
		_tumble_finish += delta
		if _tumble_finish >= 0.12:
			_tumble_finish = -1.0
			var techs := _juggled >= Strike.JUGGLE_CAP - 1 or _rng.randf() < profile.tech_chance
			if techs:
				_tech_t = 0.0
				act = Act.STAGGER
				_act_time = 0.0
				_stagger_time = TECH_TIME
				NenSfx.play(&"guard_up", self, -10.0, 1.2)
			else:
				# Lying already (the tumble ended on the back): straight into
				# the knockdown's lie and get-up.
				_down_t = DOWN_FALL
				_down_thud = true
				_choose_rise()
				act = Act.STAGGER
				_act_time = 0.0
				_stagger_time = DOWN_LIE + _rise_time
	if _tech_t >= 0.0:
		_tech_t += delta
		_wish = Vector3.ZERO
		if _tech_t >= TECH_TIME:
			_tech_t = -1.0
			if act == Act.STAGGER:
				act = Act.NONE
	if _splat_t >= 0.0:
		_splat_t += delta
		_wish = Vector3.ZERO
		velocity = Vector3(velocity.x * 0.8, velocity.y, velocity.z * 0.8)
		if _splat_t >= SPLAT_TIME:
			_splat_t = -1.0
			if act == Act.STAGGER:
				act = Act.NONE
	if _splat_watch > 0.0:
		_splat_watch -= delta
		var hit: Dictionary = Strike.wall_check(self, velocity, 0.45) if is_inside_tree() else {}
		if not hit.is_empty():
			_wall_splat(hit)


## Thrown into a wall: back flat against it, a slump, then up again (the
## whole of SPLAT_TIME open: a guard can't come up off a wall).
func _wall_splat(hit: Dictionary) -> void:
	_splat_watch = 0.0
	var normal: Vector3 = hit.normal
	var speed := _flat(velocity).length()
	_launched = false
	_airborne = false
	_tumble_finish = -1.0
	_cancel_move()
	act = Act.STAGGER
	_act_time = 0.0
	_stagger_time = SPLAT_TIME
	_splat_t = 0.0
	# Back to the wall, facing out of it, bounced off a touch.
	facing = atan2(normal.x, normal.z)
	visual.rotation.y = facing
	velocity = normal * 0.6 + Vector3.DOWN * 0.5
	var scene := get_tree().current_scene
	FeelFx.dust(scene, hit.point, normal, clampf(speed / 8.0, 0.3, 0.8))
	HitEffect.spawn(scene, hit.point + normal * 0.1, normal, 0.5, false)
	Sfx.play_at(FOLEY + "body/thump", hit.point, &"Body", -2.0)
	_forward_trauma(0.35)
	if phase != Phase.YIELDING:
		health = maxf(0.0, health - 2.0 * clampf(speed / 5.0, 0.5, 1.5))


## FeelFx gains effects with the mechanics (ren_flare): call only if present.
static func _feel_has(method: StringName) -> bool:
	for m: Dictionary in (FeelFx as Script).get_script_method_list():
		if StringName(m.name) == method:
			return true
	return false


func _yield() -> void:
	_sequence += 1
	var id := _sequence
	phase = Phase.YIELDING
	_cancel_move()
	aura.set_mode(AuraState.Mode.TEN)
	flow.gyo = false
	_set_goal({"guard": 0.0})
	hatsu.cancel()
	hud.banner("参った", "%s yields" % display_name)
	barks.say(&"yield", true)
	print("[partner] yields at %.0f/%.0f" % [health, profile.max_health])
	# Two steps back, hands coming down.
	var away := global_position - (opponent.global_position if opponent else global_position + visual.global_basis.z)
	away.y = 0.0
	_wish = away.normalized() * 1.0
	await _wait(0.7)
	if id != _sequence:
		return
	_wish = Vector3.ZERO
	_leave_fight_mode()
	_goal.seiza = 1.0
	Sfx.play_at(FOLEY + "land/tatami", global_position, &"Body", -8.0)
	await _wait(1.3)
	if id != _sequence:
		return
	_goal.bow = 1.0
	Sfx.play_at(FOLEY + "cloth/light", global_position + Vector3.UP * 0.8, &"Body", -10.0)
	await _wait(1.3)
	if id != _sequence:
		return
	_goal.bow = 0.0
	await _wait(0.8)
	if id != _sequence:
		return
	_goal.seiza = 0.0
	phase = Phase.FIGHTING # So end_bout sees a bout.
	end_bout("yielded")


# --- Body ----------------------------------------------------------------------------------

func _enter_fight_mode() -> void:
	footwork.stance = 1.0
	footwork.step_distance = 0.12
	footwork.reset(global_position, facing)
	_set_goal({"post": 0.0, "fight": 1.0, "ik": 1.0, "seiza": 0.0, "bow": 0.0})


func _leave_fight_mode() -> void:
	footwork.stance = 0.0
	_set_goal({"fight": 0.0, "guard": 0.0, "ik": 0.0, "coil": 0.0})


func _walk_home() -> void:
	phase = Phase.WALKING
	_walk_path = [home]
	_leave_fight_mode()


func _set_goal(values: Dictionary) -> void:
	for key: String in values:
		_goal[key] = values[key]


func _step_body(delta: float) -> void:
	# Pose goals from the act in progress.
	var telling := act == Act.TELL
	_goal.tell_jab = 1.0 if telling and _move == Move.JAB else 0.0
	_goal.tell_heavy = 1.0 if telling and (_move == Move.HEAVY or _move == Move.FEINT) else 0.0
	_goal.tell_kick = 1.0 if telling and OpponentMoves.is_kick(_move) else 0.0
	_goal.tell_grab = 1.0 if telling and _move == Move.GRAB else 0.0
	_goal.parried = 1.0 if act == Act.PARRIED else 0.0
	_goal.broken = 1.0 if guard.is_broken(_time) and act == Act.STAGGER else 0.0
	_goal.held = 1.0 if act == Act.HELD else 0.0
	_goal.clinch = 1.0 if act == Act.GRAB_HOLD or (act == Act.STRIKE and _move == Move.GRAB) else 0.0
	_goal.check = 1.0 if act == Act.CHECK else 0.0
	# A parry coming shows a beat early (its honesty is profile.parry_tell).
	_goal.cue = profile.parry_tell if _parry_at >= 0.0 else 0.0
	_goal.guard = 1.0 if act == Act.GUARD else 0.0
	var tell_pose := _hatsu_tell_pose(_hatsu_id) if act == Act.HATSU_TELL else &""
	_goal.spin = 1.0 if tell_pose == &"spin" else 0.0
	_goal.cocoon = 1.0 if tell_pose == &"cocoon" else 0.0
	_burst_free = move_toward(_burst_free, 0.0, delta * 2.2)
	var kicking := act == Act.STRIKE and OpponentMoves.is_kick(_move)
	_goal.kick = 1.0 if kicking else 0.0
	# The heavy blow winds up in the Ko coil, its charge rising with the tell
	# (a charged heavy coils its own way: ProceduralPose.heavy_charge).
	var coiling := telling and (_move == Move.HEAVY or _move == Move.FEINT) and not _charge
	_coil = lerpf(_coil, _tell_u if coiling else 0.0, 1.0 - exp(-14.0 * delta))
	if kicking:
		var kt: Array = _kick_times()
		var k0: float = kt[0]
		var k1: float = kt[1]
		var k2: float = kt[2]
		var k3: float = kt[3]
		var t := _act_time
		_kick_chamber = _smooth(t / k0) * (1.0 - _smooth((t - k0 - k1 - k2) / k3))
		_kick_extend = (1.0 - pow(1.0 - clampf((t - k0) / k1, 0.0, 1.0), 3.0)) * (1.0 - _smooth((t - k0 - k1 - k2) / (k3 * 0.6)))
	for key: String in _w:
		var rate := 9.0
		match key:
			"seiza": rate = 2.4
			"bow": rate = 4.0
			"guard": rate = 16.0
			"tell_jab", "tell_heavy", "tell_kick", "kick", "tell_grab": rate = 18.0
			"parried", "broken", "clinch", "cue", "check": rate = 20.0
			"held": rate = 12.0
			"spin", "cocoon": rate = 10.0
			"ik": rate = 7.0
			"post": rate = 3.0
		_w[key] = lerpf(_w[key], _goal[key], 1.0 - exp(-rate * delta))

	# ProceduralPose: the player's own fighting layers.
	pose.fight = _goal.fight
	pose.guard = _goal.guard
	pose.ko = 1.0 if _coil > 0.02 else 0.0
	pose.ko_charge = _coil
	var striking := act == Act.STRIKE and _strike != null
	pose.strike_move = _strike if (striking or (telling and (_move == Move.JAB or _move == Move.LAUNCH))) else null
	if striking:
		pose.strike_time = _act_time
	elif pose.strike_move:
		# The tell stretches the jab's own anticipation keyframe.
		pose.strike_time = _strike.windup * _smooth(_tell_u)
	pose.strike_aim = 6.0 if _target == R.HEAD else -16.0
	if striking and _move == Move.HEAVY:
		pose.ko = 0.0
		pose.ko_charge = 1.0
	# Round 6 pose fields: the charged heavy's coil, a Ko riding a kick, the
	# Ren flare, the air tuck of a juggle blow, launched tumbles, the tech
	# roll and the wall splat.
	var charging := _charge and _move == Move.HEAVY and _strike != null and (telling or (striking and _act_time < _strike.windup))
	pose.heavy_charge = (_tell_u if telling else 1.0) if charging else 0.0
	if _charge and (telling or striking):
		pose.ko = 0.0
		pose.ko_charge = 0.0
	pose.strike_ko = clampf(0.6 + flow.ko_charge, 0.0, 1.0) if _ko and OpponentMoves.is_kick(_move) and (telling or striking) else 0.0
	pose.ren_flare = 1.0 if _flare_pose > 0.0 else 0.0
	pose.airborne = 1.0 if (_move == Move.AIR and (striking or act == Act.RECOVER) and not is_on_floor()) else 0.0
	pose.tumble = _tumble_progress()
	pose.tech = clampf(_tech_t / TECH_TIME, 0.0, 1.0) if _tech_t >= 0.0 else 0.0
	pose.wall_splat = clampf(_splat_t / SPLAT_TIME, 0.0, 1.0) if _splat_t >= 0.0 else 0.0
	var in_ren := aura.mode == AuraState.Mode.REN
	pose.ren = clampf(aura.ren_power * 0.8, 0.0, 0.6) if in_ren else 0.0
	pose.tremble = 0.0
	var held := NenEffects.find(self)
	if held and held.has(&"bind"):
		pose.tremble = 0.55 * clampf(held.strength_of(&"bind") / NenEffects.FULL_HOLD, 0.0, 1.0) # Straining against it.
	pose.tremble = maxf(pose.tremble, 0.4 * _struggle_w)
	# A worn guard shakes: the forearms are close to giving.
	if act == Act.GUARD:
		pose.tremble = maxf(pose.tremble, 0.45 * clampf(1.0 - guard.meter / 0.6, 0.0, 1.0))
	if act == Act.PARRIED or act == Act.HELD or _goal.broken > 0.5:
		pose.guard = 0.0
	pose.gyo = flow.gyo_strength
	pose.exhausted = 1.0 if aura.is_exhausted else 0.0
	pose.zetsu = 1.0 if aura.mode == AuraState.Mode.ZETSU and not aura.is_exhausted else 0.0
	var speed := Vector3(velocity.x, 0, velocity.z).length()
	var fight_mode: bool = _goal.ik > 0.5
	pose.stationary = 1.0 if fight_mode else clampf(1.0 - speed / 1.2, 0.0, 1.0)
	_locomotion = lerpf(_locomotion, 0.0 if fight_mode else minf(speed, 3.68), 1.0 - exp(-10.0 * delta))
	tree.set(P_LOCOMOTION, _locomotion)

	# Feet.
	footwork.urgency = move_toward(footwork.urgency, 1.0, delta * 2.0)
	footwork.update(delta, global_position, facing, velocity)
	for side in 2:
		var f: OpponentFootwork.Foot = footwork.feet[side]
		legs.targets[side] = f.position
		legs.yaws[side] = f.current_yaw
		legs.heels[side] = f.heel
		var w: float = _w.ik
		if side == OpponentFootwork.RIGHT:
			w *= 1.0 - _w.kick
		if f.locked and not kicking:
			w *= 0.5
		legs.weights[side] = w
	legs.body_yaw = facing

	# Hips: weight over the planted foot, a boxer's bounce, a shove from hits,
	# the coil sinking back over the rear leg.
	var bias := footwork.weight_bias()
	var bounce: float = sin(_time * TAU * 1.7) * 0.7 * _w.fight * (1.0 - _w.guard * 0.6) * (0.0 if act == Act.TELL else 1.0)
	# A fighter stands sunk on bent knees: the slack lets the feet step wide.
	var shift: Vector3 = Vector3(bias * 4.0, footwork.bob() * 1.6 + bounce - 7.0, bias * 2.0) * _w.ik
	shift += Vector3(0, 0, -4.0 * _coil) + Vector3(2.5, 0, 2.0) * _w.tell_kick
	_hip_push = _hip_push.lerp(Vector3.ZERO, 1.0 - exp(-6.0 * delta))
	legs.hip_shift = shift + _hip_push
	# Floored: the reaction layers own the body; feet and stance let go.
	var down := _down_pose()
	pose.fall = down.x
	pose.rise = down.y
	if down.x > 0.0:
		var keep := 1.0 - ReactionPoses.takeover(0.0, down.x, down.y)
		legs.weights[0] *= keep
		legs.weights[1] *= keep
		legs.hip_shift *= keep
		pose.fight *= keep
		pose.guard *= keep
		pose.strike_move = null
		pose.ko = 0.0

	# Flinch springs (degrees).
	var k := 260.0
	var c := 2.0 * sqrt(k) * 0.55
	_flinch_vel += (-k * _flinch - c * _flinch_vel) * delta
	_flinch += _flinch_vel * delta
	_head_snap_vel += (-320.0 * _head_snap - 2.0 * sqrt(320.0) * 0.5 * _head_snap_vel) * delta
	_head_snap += _head_snap_vel * delta
	# The spin of a roundhouse rings out slower (a whole body turning back).
	_spin_vel += (-90.0 * _spin - 2.0 * sqrt(90.0) * 0.6 * _spin_vel) * delta
	_spin += _spin_vel * delta
	_buckle_vel += (-140.0 * _buckle - 2.0 * sqrt(140.0) * 0.7 * _buckle_vel) * delta
	_buckle += _buckle_vel * delta

	# Kneeling lowers the whole body onto the heels, as for the mentor.
	model.position.y = -StoryPoses.SEIZA_DROP * _smooth(_w.seiza)
	_update_tails(delta)


## The body's tell while a move's name is said: &"spin" (a filament drawn
## between the hands), &"cocoon" (wraps crossed, gathering in) or &"" (none).
func _hatsu_tell_pose(id: StringName) -> StringName:
	if id == LINE:
		return &"spin"
	if id == COCOON:
		return &"cocoon"
	return &""


func _overlay(p: ProceduralPose, _delta: float) -> void:
	var sway := Vector2(sin(_time * 0.37) * 0.4, sin(_time * 0.23 + 1.0) * 0.3)
	StoryPoses.post(p, _smooth(_w.post), sway)
	StoryPoses.seiza(p, _smooth(_w.seiza), sin(_time * 1.1))
	StoryPoses.bow(p, _smooth(_w.bow) * (1.6 if _w.seiza > 0.5 else 1.0))
	OpponentPoses.tell_jab(p, _w.tell_jab, _tell_u)
	OpponentPoses.tell_heavy(p, _w.tell_heavy, _tell_u)
	OpponentPoses.tell_kick(p, _w.tell_kick, _tell_u)
	OpponentPoses.kick(p, _w.kick, _kick_chamber, _kick_extend, OpponentMoves.KICK_HEIGHT.get(_move, 0.0))
	OpponentPoses.tell_grab(p, _w.tell_grab, _tell_u)
	OpponentPoses.clinch(p, _w.clinch)
	OpponentPoses.check(p, _w.check)
	OpponentPoses.parry_cue(p, _w.cue)
	ReactionPoses.parried(p, _w.parried)
	ReactionPoses.guard_broken(p, _w.broken)
	ReactionPoses.held(p, _w.held, _time)
	OpponentPoses.spin_tell(p, _w.spin, _tell_u, _time)
	OpponentPoses.cocoon_tell(p, _w.cocoon, _tell_u)
	OpponentPoses.struggle(p, _struggle_w, _struggle_local, _time)
	OpponentPoses.burst_free(p, sin(PI * _burst_free))
	OpponentPoses.flinch(p, _flinch.x, _flinch.y, _flinch.z, _head_snap)
	if phase == Phase.WAITING or phase == Phase.WALKING:
		var player := _player()
		if player and _flat_distance(player.global_position) < 6.0:
			var head := player.global_position + Vector3.UP * 1.55
			StoryPoses.look(p, 0.8 * (1.0 - _w.bow), _bearing(head), _elevation(head))


func _face_target_yaw(point: Vector3) -> void:
	var d := point - global_position
	if Vector2(d.x, d.z).length() < 0.05:
		return
	_face_target_yaw_raw(atan2(d.x, d.z))


func _face_target_yaw_raw(yaw: float) -> void:
	var rate := 9.0 if act != Act.STAGGER else 3.0
	facing = lerp_angle(facing, yaw, 1.0 - exp(-rate * get_physics_process_delta_time()))


func _face_now(point: Vector3) -> void:
	var d := point - global_position
	facing = atan2(d.x, d.z)
	visual.rotation.y = facing


func _bearing(point: Vector3) -> float:
	var d := point - global_position
	return wrapf(atan2(d.x, d.z) - facing, -PI, PI)


func _elevation(point: Vector3) -> float:
	var d := point - (global_position + Vector3.UP * 1.5)
	return atan2(d.y, Vector2(d.x, d.z).length())


func _flat_distance(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


static func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _on_planted(side: int, at: Vector3, hard: bool) -> void:
	if not is_inside_tree() or _w.ik < 0.5:
		return # Walking: the feet are the animation's, not the planner's.
	var surface := _surface_under(at)
	var db := -14.0 if not hard else -9.0
	if act == Act.STAGGER:
		db += 3.0
	Sfx.play_at(FOLEY + "steps/%s_walk" % surface, at, &"Body", db, 1.0, 0.05, 2.5, 30.0)
	if side == OpponentFootwork.RIGHT and act == Act.RECOVER and OpponentMoves.is_kick(_move):
		Sfx.play_at(FOLEY + "scuff/%s" % surface, at, &"Body", -10.0)


func _surface_under(at: Vector3) -> String:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 0.3, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit.collider is Object and (hit.collider as Object).has_meta("surface"):
		var surface: Variant = (hit.collider as Object).get_meta("surface")
		if surface is String and surface in ["tatami", "wood", "stone", "earth", "grass", "gravel", "rock"]:
			return surface
	return "tatami"


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


func _player() -> Node3D:
	var scene := get_tree().current_scene
	var player := scene.get_node_or_null(^"Player") as Node3D if scene else null
	if player == null:
		player = get_tree().get_first_node_in_group("player") as Node3D
	return player


## The player bows in place while the partner does.
var _bow_overlay_on := false
var _player_bow := 0.0
func _hold_player(on: bool) -> void:
	var player := _player() as Player
	if player == null:
		return
	if on:
		player.take_movement(_held_player)
		if not _bow_overlay_on:
			player.animator.pose.add_overlay(_player_bow_overlay)
			_bow_overlay_on = true
	else:
		player.release_movement(_held_player)


func _held_player(delta: float) -> void:
	var p := _player() as Player
	if p == null:
		return
	p.velocity = Vector3(0, -0.5 if p.is_on_floor() else p.velocity.y - 20.0 * delta, 0)
	p.move_and_slide()
	var d := global_position - p.global_position
	p.face(lerp_angle(p.visual.rotation.y, atan2(d.x, d.z), 1.0 - exp(-8.0 * delta)))


func _player_bow_overlay(p: ProceduralPose, delta: float) -> void:
	var want := 1.0 if phase == Phase.BOWING_IN and _goal.bow > 0.5 else 0.0
	_player_bow = lerpf(_player_bow, want, 1.0 - exp(-4.0 * delta))
	StoryPoses.bow(p, _smooth(_player_bow))


# --- Interact prompt -----------------------------------------------------------------------

## "[X] bow in" over the partner while it waits and the player is near.
func _update_prompt() -> void:
	var show := _can_offer()
	if show and _prompt == null:
		_prompt = Label3D.new()
		_prompt.name = "Prompt"
		_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_prompt.no_depth_test = true
		_prompt.font_size = 34
		_prompt.pixel_size = 0.0025
		_prompt.outline_size = 8
		_prompt.modulate = Color(0.92, 0.95, 1.0, 0.9)
		_prompt.position = Vector3(0, 2.1, 0)
		add_child(_prompt)
	if _prompt:
		_prompt.visible = show
		if show:
			_prompt.text = _prompt_text()
	# A parting line still showing goes up over the prompt, not through it.
	if barks:
		barks.lift = 0.26 if show else 0.0


func _prompt_text() -> String:
	var text := "%s  bow in · %s (%s)" % [Settings.hint(&"interact"), display_name, OpponentTier.NAMES[level]]
	var tally := PartnerProgress.summary(training.entry(record_mode())) if training and trains_up else ""
	return text + ("  ·  " + tally if not tally.is_empty() else "")


func _can_offer() -> bool:
	if phase != Phase.WAITING:
		return false
	var player := _player()
	if player == null or _flat_distance(player.global_position) > TALK_RANGE:
		return false
	if not _story_allows():
		return false
	return claims_interact(player)


## For the other interact prompts (training dummies): true while the partner
## owns the interact key near `player`, offering a bout or in one (or a drill).
func takes_interact(player: Node3D) -> bool:
	if in_bout or drilling:
		return opponent == player
	return _can_offer()


## True if the partner is the nearest thing the player can interact with
## (training dummies within their spar range, the mentor within talk range).
func claims_interact(player: Node3D) -> bool:
	var mine := _flat_distance(player.global_position)
	for dummy in get_tree().get_nodes_in_group(&"training_dummy"):
		if dummy is Node3D:
			var d := Vector2(dummy.global_position.x - player.global_position.x, dummy.global_position.z - player.global_position.z).length()
			if d < mine and d <= TrainingDummy.SPAR_TALK_RANGE:
				return false
	var director := _director()
	if director and director.active and director.mentor and is_instance_valid(director.mentor):
		var m := director.mentor.global_position
		var d := Vector2(m.x - player.global_position.x, m.z - player.global_position.z).length()
		if d < mine and d <= 2.6:
			return false
	return true


func _director() -> StoryDirector:
	var scene := get_tree().current_scene
	return scene.get_node_or_null(^"Story") as StoryDirector if scene else null


## In the apprenticeship, bouts open once the basics are done (the trials),
## and never while Oboro is in the middle of something.
func _story_allows() -> bool:
	var d := _director()
	if d == null or not d.active:
		return true
	if d.beat != StoryDirector.Beat.TRIALS or d.has_meta("lesson") or d.is_locked():
		return false
	return not d.ui.dialogue.showing


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"interact") or event.is_echo():
		return
	if not _can_offer():
		return
	start_bout(_player())
	get_viewport().set_input_as_handled()


# --- Construction ----------------------------------------------------------------------------

func _build_animation() -> void:
	var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	for clip: String in ["idle", "walk", "run"]:
		if player.has_animation(clip):
			player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var locomotion := AnimationNodeBlendSpace1D.new()
	locomotion.add_blend_point(_clip("idle"), 0.0, -1, &"idle")
	locomotion.add_blend_point(_clip("walk"), 1.67, -1, &"walk")
	locomotion.add_blend_point(_clip("run"), 3.68, -1, &"run")
	locomotion.min_space = 0.0
	locomotion.max_space = 3.68
	var root := AnimationNodeBlendTree.new()
	root.add_node(&"locomotion", locomotion, Vector2(0, 0))
	root.connect_node(&"output", 0, &"locomotion")
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	tree.tree_root = root
	player.get_parent().add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.active = true


func _clip(clip_name: String) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = clip_name
	return node


## Clothes and hair: the mentor's gi shader in other colours (persimmon top,
## charcoal trousers, bare forearms, white hand wraps), a charcoal sash, a
## white headband with two tails, and a short tied-back tail of hair.
func _dress() -> void:
	var weave := NoiseTexture2D.new()
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.09
	weave.noise = noise
	weave.seamless = true
	weave.width = 256
	weave.height = 256
	weave.generate_mipmaps = true
	for source: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var parts := PackedInt32Array()
		parts.resize(128)
		for b in mini(source.skin.get_bind_count(), 128):
			var bone := source.skin.get_bind_bone(b)
			var bone_name := source.skin.get_bind_name(b)
			if bone >= 0:
				bone_name = skeleton.get_bone_name(bone)
			parts[b] = _part_for(bone_name)
		var material := ShaderMaterial.new()
		material.shader = GI_SHADER
		material.set_shader_parameter("bind_part", parts)
		material.set_shader_parameter("weave", weave)
		material.set_shader_parameter("top_color", Color(0.5, 0.23, 0.1))
		material.set_shader_parameter("trouser_color", Color(0.1, 0.1, 0.11))
		material.set_shader_parameter("skin_color", Color(0.66, 0.5, 0.4))
		material.set_shader_parameter("joint_color", Color(0.86, 0.84, 0.78))
		source.material_override = material

	var sash := StandardMaterial3D.new()
	sash.albedo_color = Color(0.13, 0.12, 0.12)
	sash.roughness = 0.9
	var hips := _attachment("mixamorig_Hips")
	var band := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.135
	torus.outer_radius = 0.172
	torus.rings = 24
	torus.ring_segments = 8
	band.mesh = torus
	band.material_override = sash
	band.scale = Vector3(1.0, 1.15, 0.78) / 0.01
	band.position = Vector3(0, 7.5, 1.2)
	hips.add_child(band)
	# Knot at the left hip, tails hanging.
	var knot := MeshInstance3D.new()
	var knot_mesh := SphereMesh.new()
	knot_mesh.radius = 0.028
	knot_mesh.height = 0.045
	knot.mesh = knot_mesh
	knot.material_override = sash
	knot.scale = Vector3.ONE / 0.01
	knot.position = Vector3(12.5, 7.0, 8.5)
	hips.add_child(knot)
	for i in 2:
		var tail := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.04, 0.17, 0.01)
		tail.mesh = box
		tail.material_override = sash
		tail.scale = Vector3.ONE / 0.01
		tail.position = Vector3(12.5 + i * 2.0, -2.0, 8.5 + i)
		tail.rotation = Vector3(0.1, 0.3, 0.12 + i * 0.1)
		hips.add_child(tail)

	var hair := StandardMaterial3D.new()
	hair.albedo_color = Color(0.07, 0.05, 0.045)
	hair.roughness = 0.6
	var head := _attachment("mixamorig_Head")
	var cap := MeshInstance3D.new()
	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = 0.108
	cap_mesh.height = 0.2
	cap_mesh.is_hemisphere = true
	cap.mesh = cap_mesh
	cap.material_override = hair
	cap.scale = Vector3(1.0, 1.08, 1.1) / 0.01
	cap.position = Vector3(0, 8.2, -1.8)
	cap.rotation.x = -0.3
	head.add_child(cap)
	var tail_hair := MeshInstance3D.new()
	var tail_mesh := CapsuleMesh.new()
	tail_mesh.radius = 0.024
	tail_mesh.height = 0.13
	tail_hair.mesh = tail_mesh
	tail_hair.material_override = hair
	tail_hair.scale = Vector3.ONE / 0.01
	tail_hair.position = Vector3(0, 6.0, -11.5)
	tail_hair.rotation.x = 0.6
	head.add_child(tail_hair)

	# Headband: a white band round the brow, tied at the back, tails streaming.
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.9, 0.88, 0.83)
	cloth.roughness = 0.92
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var headband := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.1
	ring.outer_radius = 0.115
	ring.rings = 28
	ring.ring_segments = 6
	headband.mesh = ring
	headband.material_override = cloth
	headband.scale = Vector3(0.98, 1.6, 1.08) / 0.01
	headband.position = Vector3(0, 9.5, 0.6)
	headband.rotation.x = -0.14
	head.add_child(headband)
	var tie := MeshInstance3D.new()
	var tie_mesh := SphereMesh.new()
	tie_mesh.radius = 0.02
	tie_mesh.height = 0.03
	tie.mesh = tie_mesh
	tie.material_override = cloth
	tie.scale = Vector3.ONE / 0.01
	tie.position = Vector3(0, 10.5, -11.2)
	head.add_child(tie)
	for i in 2:
		var pivot := Node3D.new()
		pivot.position = Vector3((i - 0.5) * 2.4, 10.4, -11.4)
		head.add_child(pivot)
		var strip := MeshInstance3D.new()
		var plane := BoxMesh.new()
		plane.size = Vector3(0.032, 0.24, 0.004)
		strip.mesh = plane
		strip.material_override = cloth
		strip.scale = Vector3.ONE / 0.01
		strip.position = Vector3(0, -12.0, 0)
		pivot.add_child(strip)
		_tails.append(pivot)


## The headband tails swing back with the head's speed and flutter.
func _update_tails(delta: float) -> void:
	if _tails.is_empty():
		return
	var head := legs.world_point("Head") if legs.points_ready else global_position + Vector3.UP * 1.6
	var speed := head.distance_to(_prev_head) / maxf(delta, 0.001)
	_prev_head = head
	_tail_lift = lerpf(_tail_lift, clampf(0.25 + speed * 0.35, 0.25, 1.25), 1.0 - exp(-4.0 * delta))
	for i in _tails.size():
		var flutter := sin(_time * (9.0 + i * 2.3) + i) * (0.06 + 0.1 * _tail_lift)
		_tails[i].rotation = Vector3(-_tail_lift - flutter, 0.0, (i - 0.5) * 0.3 + flutter * 0.6)


func _attachment(bone_name: String) -> BoneAttachment3D:
	var attach := BoneAttachment3D.new()
	attach.bone_name = bone_name
	skeleton.add_child(attach)
	return attach


static func _part_for(bone_name: String) -> int:
	var n := bone_name.trim_prefix("mixamorig_")
	if n.begins_with("Head") or n.ends_with("Eye") or n == "Neck":
		return 2
	if n.contains("Hand"):
		return 3 # Wrapped.
	if n.contains("ForeArm"):
		return 2 # Sleeves rolled to the elbow.
	if n.contains("Leg") or n.contains("Foot") or n.contains("Toe") or n == "Hips":
		return 1
	return 0
