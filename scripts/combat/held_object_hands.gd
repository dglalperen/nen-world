class_name HeldObjectHands
extends Node
## Picking up, carrying, swinging and throwing loose props (HeldObject), and
## Shu over whatever is in hand. Created and stepped by PlayerCombat.
##
## - interact (X / d-pad right) picks up the nearest prop within reach, or
##   sets down what is in hand. Interact is shared: a sparring dummy whose
##   prompt is up (TrainingDummy.SPAR_TALK_RANGE) and the mentor in talking
##   range come first; props only answer when neither does, and only then
##   show their prompt. So the three never fight over one press.
## - The object rides in the right fist (a BoneAttachment3D on the hand, the
##   fingers closed by HeldObjectGrip). Carried, the elbow bends a little
##   and the stave points forward and up.
## - Strikes swing it: while holding, both strikes of the string are
##   right-handed swings (a chop, then a cut back across), with the object's
##   reach; PlayerCombat sweeps along it instead of the fist.
## - throw (K / middle mouse, or guard + strike) throws it: a short overhand
##   motion, released toward a target in front if there is one, else where
##   the camera looks.
## - Shu (NenController.shu_on): the coat spreads over the object over
##   stats.shu_coat_time and costs stats.shu_cost a second. A coated object
##   hits with the arm's aura (DamageModel.object_density) and doesn't break.

signal picked_up(object: HeldObject)
signal released(object: HeldObject, thrown: bool)

const GRAB_RANGE := 1.5
## A dummy's interact range (TrainingDummy.SPAR_TALK_RANGE) and the mentor's.
const SPAR_RANGE := 2.6
const MENTOR_RANGE := 3.2
## Centre of the closed right fist in the hand bone's frame (skeleton units, cm).
const GRIP_ORIGIN := Vector3(-8.2, -2.6, -0.4)
## Throw timing (s): wind back, release, follow through.
const THROW_RELEASE := 0.2
const THROW_END := 0.5
const THROW_SPEED := 14.0
## Targets within this range and cone of the aim pull a throw toward them.
const THROW_ASSIST_RANGE := 14.0
const THROW_ASSIST_DEGREES := 18.0
## The carried stave's direction (skeleton space): forward, up a little,
## a touch across the body.
const CARRY_AIM := Vector3(0.15, 0.5, 1.0)

var player: Player
var nen: NenController
var held: HeldObject
## 0..1 how far the Shu coat has spread over the held object.
var coat := 0.0
## The two swings that replace jab and cross while holding a stave.
var swing_chop := _swing(false)
var swing_cut := _swing(true)

var _attachment: BoneAttachment3D
var _grip: Node3D
var _modifier: HeldObjectGrip
var _prompt: Label3D
var _focus: HeldObject
var _throw_t := -1.0
var _throw_dir := Vector3.FORWARD
var _plain_jab: StrikeMove
var _plain_cross: StrikeMove
var _carry := 0.0
var _overlay := Callable(self, "_pose_layer")
var _coat_sounded := false
var _time := 0.0


func _ready() -> void:
	var combat := get_parent() as PlayerCombat
	player = combat.get_parent() as Player
	nen = player.nen
	_plain_jab = combat.seq.jab
	_plain_cross = combat.seq.cross
	_setup.call_deferred()


func _setup() -> void:
	var pose := player.animator.pose
	var skeleton := pose.get_skeleton()
	_attachment = BoneAttachment3D.new()
	_attachment.name = "RightHandGrip"
	_attachment.bone_name = "mixamorig_RightHand"
	skeleton.add_child(_attachment)
	_grip = Node3D.new()
	_grip.name = "Grip"
	# The object's +Y (its grip axis) leaves the fist along the knuckle line
	# toward the thumb (+Z), its +X along the palm (-Y). The armature is in
	# centimetres: undo its scale so objects keep their size.
	var b := Basis(Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0))
	var scale := 1.0 / maxf(skeleton.global_basis.get_scale().x, 0.0001)
	_grip.transform = Transform3D(b.scaled(Vector3.ONE * scale), GRIP_ORIGIN)
	_attachment.add_child(_grip)
	_modifier = HeldObjectGrip.new()
	_modifier.name = "HeldObjectGrip"
	_modifier.hands = self
	skeleton.add_child(_modifier)
	pose.add_overlay(_overlay)
	_prompt = Label3D.new()
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.font_size = 30
	_prompt.pixel_size = 0.0025
	_prompt.outline_size = 8
	_prompt.modulate = Color(0.92, 0.95, 1.0, 0.9)
	_prompt.top_level = true
	_prompt.visible = false
	add_child(_prompt)
	HeldObjectRack.ensure(get_tree().current_scene)


# --- State ----------------------------------------------------------------------

var holding: bool:
	get: return held != null and is_instance_valid(held) and not held.broken

var throwing: bool:
	get: return _throw_t >= 0.0


## Called by PlayerCombat every physics frame, before it reads strikes.
func physics_update(delta: float) -> void:
	_time += delta
	# A snapped stave frees itself (HeldObject.shatter), and a freed `held`
	# reads as false: checking `held` alone left the stave's chop and cut
	# standing in for the jab and cross after it broke.
	var swings_left := player.combat.seq.jab == swing_chop or player.combat.seq.cross == swing_cut
	if not holding and (held != null or swings_left):
		_forget()
	if holding and player.ledge.is_busy():
		drop()
	_update_coat(delta)
	_update_focus()
	_read_interact()
	if _throw_t >= 0.0:
		_step_throw(delta)
	elif holding and _wants_throw():
		_begin_throw()
	_carry = lerpf(_carry, 1.0 if holding else 0.0, 1.0 - exp(-8.0 * delta))


## True while attack should throw instead of strike (guard + strike in hand).
func _wants_throw() -> bool:
	if player.has_movement_override() or player.combat.striking:
		return false
	if Input.is_action_just_pressed(&"throw"):
		return true
	return Input.is_action_pressed(&"guard") and Input.is_action_just_pressed(&"attack")


## PlayerCombat: an attack press this frame is taken by a throw.
func takes_attack() -> bool:
	return holding and (throwing or Input.is_action_pressed(&"guard"))


# --- Shu -------------------------------------------------------------------------

func _update_coat(delta: float) -> void:
	var on := holding and nen.shu_on and nen.techniques_available
	var stats := nen.aura.stats
	var rate := 1.0 / maxf(stats.shu_coat_time, 0.05)
	coat = move_toward(coat, 1.0 if on else 0.0, delta * (rate if on else rate * 2.5))
	if not holding:
		coat = 0.0
	nen.shu_coat = coat
	var size := 1.0 if holding and held.kind == HeldObject.Kind.STICK else 0.6
	nen.shu_drain = stats.shu_cost * size if coat > 0.01 else 0.0
	if holding:
		held.coat = coat
		held.coat_density = stats.shu_density * clampf(nen.density(AuraFlow.Region.RIGHT_ARM), 0.3, 6.0)
		if held.shu_coat:
			held.shu_coat.visibility = (player.get_node(^"AuraVisual") as AuraVisual).in_visibility
	if coat > 0.05 and not _coat_sounded:
		_coat_sounded = true
		NenSfx.play(&"slab_condense", player, -13.0, 1.7)
	elif coat <= 0.01 and _coat_sounded:
		_coat_sounded = false
		if holding:
			NenSfx.play(&"slab_dissolve_fast", player, -14.0, 1.5)


## The strike density of the held object right now, for an arm at `arm_density`.
func strike_density(arm_density: float) -> float:
	return DamageModel.object_density(held.hardness, coat, nen.aura.stats.shu_density, arm_density)


# --- Picking up and letting go -----------------------------------------------------

## Interact is polled (like the mentor's prompt), so it works the same
## for real presses and scripted ones; it only acts when nobody else claims it.
func _read_interact() -> void:
	if not Input.is_action_just_pressed(&"interact"):
		return
	if _claimed_elsewhere() or player.has_movement_override():
		return
	if holding:
		drop()
	elif _focus:
		pick_up(_focus)


## Interact belongs to someone else right now: a dummy's sparring prompt, or
## the mentor (in talking range, or mid-dialogue).
func _claimed_elsewhere() -> bool:
	var at := player.global_position
	for dummy in get_tree().get_nodes_in_group(&"training_dummy"):
		var d := dummy as Node3D
		if d and _flat(d.global_position - at) <= SPAR_RANGE and not d.get(&"is_down"):
			return true
	var story := get_tree().current_scene.get_node_or_null(^"Story") if get_tree().current_scene else null
	if story and story.get(&"active"):
		if story.ui and story.ui.dialogue.showing:
			return true
		var mentor := story.get(&"mentor") as Node3D
		if mentor and mentor.visible and _flat(mentor.global_position - at) <= MENTOR_RANGE:
			return true
	return false


func pick_up(object: HeldObject) -> void:
	if object == null or holding or object.held or object.broken or _grip == null:
		return
	held = object
	object.pick_up(_grip)
	coat = 0.0
	_focus = null
	_prompt.visible = false
	var seq := player.combat.seq
	if object.kind == HeldObject.Kind.STICK:
		seq.jab = swing_chop
		seq.cross = swing_cut
	NenSfx.play(&"guard_up", player, -6.0, 0.8)
	Sfx.play_at("res://assets/audio/foley/props/%s" % ("wood_light" if object.kind == HeldObject.Kind.STICK else "stone_light"),
		object.model.global_position, &"Foley", -16.0, 1.3, 0.05, 3.0, 20.0)
	picked_up.emit(object)


## Sets what is in hand down in front.
func drop() -> void:
	if not holding:
		return
	var object := held
	var forward := player.visual.global_basis.z
	_forget()
	object.let_go(player.velocity * 0.8 + forward * 0.6 + Vector3.UP * 0.4, Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)))
	released.emit(object, false)


## Puts `object` straight into the hand (a trial handing over a stave).
func give(object: HeldObject) -> void:
	if holding:
		drop()
	pick_up(object)


func _forget() -> void:
	held = null
	coat = 0.0
	_throw_t = -1.0
	var seq := player.combat.seq
	if seq.jab == swing_chop:
		seq.jab = _plain_jab
	if seq.cross == swing_cut:
		seq.cross = _plain_cross


func _update_focus() -> void:
	var best: HeldObject = null
	if not holding and not player.has_movement_override() and not _claimed_elsewhere():
		var at := player.global_position
		var best_d := GRAB_RANGE
		for node in get_tree().get_nodes_in_group(&"holdable"):
			var object := node as HeldObject
			if object == null or object.held or object.broken:
				continue
			var p := object.model.global_position
			var d := _flat(p - at)
			if d < best_d and absf(p.y - at.y - 0.6) < 1.4:
				best_d = d
				best = object
	_focus = best
	if _prompt == null:
		return
	_prompt.visible = best != null
	if best:
		_prompt.global_position = best.model.global_position + Vector3.UP * 0.45
		_prompt.text = "%s  pick up %s" % [Settings.hint(&"interact"), best.noun]


# --- Throwing -------------------------------------------------------------------------

func _begin_throw() -> void:
	_throw_t = 0.0
	_throw_dir = _aim_direction()
	NenSfx.play(&"ryu_whoosh", player, -6.0, 0.8)


func _step_throw(delta: float) -> void:
	var before := _throw_t
	_throw_t += delta
	player.aim_yaw = atan2(_throw_dir.x, _throw_dir.z)
	if before < THROW_RELEASE and _throw_t >= THROW_RELEASE and holding:
		_release_throw()
	if _throw_t >= THROW_END:
		_throw_t = -1.0


func _release_throw() -> void:
	var object := held
	var strength := sqrt(maxf(nen.strength_multiplier, 0.1))
	var speed := clampf(THROW_SPEED * strength, 8.0, 26.0)
	var spin := Vector3.ZERO
	if object.kind == HeldObject.Kind.STICK:
		spin = player.visual.global_basis.x * -14.0
	else:
		spin = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	var direction := _aim_direction(object.model.global_position, speed)
	_forget()
	object.let_go(direction * speed + player.velocity * 0.5, spin, player)
	NenSfx.play(&"swish_cross", player, -2.0, 0.78)
	if object.coat > 0.05:
		nen.report_shu_use(0.8)
	player.camera_rig.add_trauma(0.08)
	released.emit(object, true)


## Where a throw goes: at a target in front if there is one, else where the
## camera looks, a little lifted. Thrown from `origin` at `speed`, aimed high
## enough over a target that the drop brings it onto the chest.
func _aim_direction(origin := Vector3.INF, speed := THROW_SPEED) -> Vector3:
	var camera := player.get_viewport().get_camera_3d()
	var look := -camera.global_basis.z if camera else player.visual.global_basis.z
	if origin == Vector3.INF:
		origin = player.global_position + Vector3.UP * 1.5
	var flat_look := Vector3(look.x, 0, look.z).normalized()
	var best := Vector3.ZERO
	var best_score := INF
	for node in get_tree().get_nodes_in_group(&"strike_target"):
		var target := node as Node3D
		if target == null:
			continue
		var aim_at := target.global_position + Vector3.UP * 1.1
		var to := aim_at - origin
		var flat := Vector3(to.x, 0, to.z)
		var d := flat.length()
		if d > THROW_ASSIST_RANGE or d < 0.5:
			continue
		var off := rad_to_deg(flat_look.angle_to(flat.normalized()))
		if off > THROW_ASSIST_DEGREES:
			continue
		var score := d + off * 0.3
		if score < best_score:
			best_score = score
			# Lifted by the fall over the flight time.
			var flight := d / maxf(speed, 1.0)
			best = (to + Vector3.UP * 0.5 * _gravity() * flight * flight).normalized()
	if best != Vector3.ZERO:
		return best
	return (look + Vector3.UP * 0.12).normalized()


func _gravity() -> float:
	return float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))


# --- Pose -------------------------------------------------------------------------------

## Where HeldObjectGrip points the stave, in skeleton space (+X the
## character's left, +Y up, +Z forward); ZERO leaves the hand as posed.
## Carried, it rides forward and a little up. The chop cocks it back over
## the right shoulder and brings it down through the front; the cut sweeps
## it from out wide on the right across to the left; a throw lays it back
## over the shoulder and whips it forward.
func stave_aim() -> Vector3:
	if not holding or held.kind != HeldObject.Kind.STICK:
		return Vector3.ZERO
	var combat := player.combat
	if combat.striking and combat.seq.current in [swing_chop, swing_cut]:
		var m := combat.seq.current
		var t := combat.seq.time
		var a := smoothstep(0.0, m.windup, t)
		var e := smoothstep(0.0, 1.0, clampf((t - m.windup) / m.extend, 0.0, 1.0))
		var r := smoothstep(m.recover_start, m.recover_start + m.recover, t)
		var windup: Vector3
		var through: Vector3
		if m == swing_chop:
			windup = Vector3(-0.25, 1.0, -0.45)
			through = Vector3(0.05, -2.1, 1.0)
		else:
			windup = Vector3(-1.0, 0.15, 0.05)
			through = Vector3(0.95, -0.3, 0.55)
		var aim := _turn(CARRY_AIM, windup, a)
		aim = _turn(aim, through, e)
		return _turn(aim, CARRY_AIM, r)
	if _throw_t >= 0.0:
		var back := smoothstep(0.0, THROW_RELEASE * 0.8, _throw_t)
		var fwd := smoothstep(THROW_RELEASE - 0.06, THROW_RELEASE + 0.04, _throw_t)
		return _turn(_turn(CARRY_AIM, Vector3(-0.2, 0.7, -1.0), back), Vector3(0.0, 0.1, 1.0), fwd)
	return CARRY_AIM


## Turns unit-ish direction `from` toward `to` by `w` (0..1), the short way.
static func _turn(from: Vector3, to: Vector3, w: float) -> Vector3:
	var a := from.normalized()
	var b := to.normalized()
	if w <= 0.0:
		return a
	if a.dot(b) < -0.98:
		b = (b + Vector3.UP * 0.2).normalized()
	return a.slerp(b, clampf(w, 0.0, 1.0))


## 0..1 how tight the grip closes (a stone is cupped a little less).
func finger_curl() -> float:
	if holding and held.kind == HeldObject.Kind.STONE:
		return 0.8
	return 1.0


## Overlay before the arm IK: the carrying elbow, and the overhand throw.
## Skeleton space: +X the character's left, +Y up, +Z forward.
func _pose_layer(pose: ProceduralPose, _delta: float) -> void:
	var combat := player.combat
	var carry := _carry * (0.0 if combat.striking or combat.guarding or _throw_t >= 0.0 else 1.0)
	if carry > 0.001:
		pose.add_rotation("RightArm", Vector3.RIGHT, -12.0 * carry)
		pose.add_rotation("RightForeArm", Vector3.RIGHT, -42.0 * carry)
	if _throw_t >= 0.0:
		var t := _throw_t
		var back := smoothstep(0.0, THROW_RELEASE * 0.8, t)
		var fwd := smoothstep(THROW_RELEASE * 0.7, THROW_RELEASE + 0.1, t)
		var settle := smoothstep(THROW_RELEASE + 0.12, THROW_END, t)
		var arm := lerpf(lerpf(0.0, 150.0, back), -70.0, fwd)
		arm = lerpf(arm, 0.0, settle)
		var fore := lerpf(lerpf(0.0, -95.0, back), -10.0, fwd)
		fore = lerpf(fore, 0.0, settle)
		# Wind the trunk away, then drive it through.
		var twist := lerpf(lerpf(0.0, -28.0, back), 22.0, fwd) * (1.0 - settle)
		pose.add_rotation("Spine1", Vector3.UP, twist * 0.5)
		pose.add_rotation("Spine2", Vector3.UP, twist * 0.5)
		pose.add_rotation("Spine", Vector3.RIGHT, (6.0 * fwd - 4.0 * back) * (1.0 - settle))
		pose.add_rotation("RightArm", Vector3.BACK, -40.0 * back * (1.0 - settle))
		pose.add_rotation("RightArm", Vector3.RIGHT, -arm)
		pose.add_rotation("RightForeArm", Vector3.RIGHT, fore)
		pose.add_rotation("LeftArm", Vector3.RIGHT, (-50.0 * back + 30.0 * fwd) * (1.0 - settle))


static func _swing(cut: bool) -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = StrikeMove.Kind.CROSS
	m.side = 1
	m.windup = 0.12 if cut else 0.15
	m.extend = 0.1
	m.hold = 0.07
	m.recover = 0.28
	m.damage = 9.0 if not cut else 8.0
	m.impulse = 30.0
	m.lunge_speed = 1.4
	m.ryu = 0.5
	m.trauma = 0.2
	m.fov_kick = 1.6
	m.hit_stop = 0.06
	return m


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()
