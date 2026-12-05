extends EcCarrier
## Weapon (Conjuration): a weapon of condensed aura drawn out of the hand: a
## blade, a staff or a maul (`form`). The right hand comes up before the
## chest, the left passes over it as if drawing the shape out of the palm;
## smoke spirals into the fist and the weapon condenses from the grip
## outward, setting with a flash. It rides in the right fist like a stave
## (HeldObjectHands): the strike button swings it (a chop, then a cut back
## across), the throw throws it. Every blow it lands, swung or thrown,
## reaches its target. It lasts its duration (AP per second while it
## exists), and dissolves back into smoke when the time is up, when it is
## set down or a while after it is thrown; using the move again dismisses it.
##
## The swing's own blow comes from PlayerCombat (as with any held stave), at
## a modest damage_scale; the move's effects ride on top through the contact.

enum State { IDLE, SUMMON, WIELD, LOOSE, VANISH }

const SUMMON_TIME := 0.55
## When in the summon the weapon starts condensing in the fist.
const FORM_AT := 0.14
const CONDENSE_TIME := 0.38
const VANISH_TIME := 0.35
## Seconds a thrown or dropped weapon lasts before it dissolves.
const LOOSE_TIME := 1.6
const SUMMON_COST := 10.0

var _state := State.IDLE
var _t := 0.0
var _life := 0.0
var _weapon: ConjuredWeapon
var _used := false
var _done := false
var _w := 0.0
var _inflow: GPUParticles3D
var _inflow_mat: ParticleProcessMaterial
var _light: OmniLight3D
var _combat_bound := false
var _solid := false


static func part_params() -> Array[Dictionary]:
	return [
		{"id": &"form", "label": "Form", "description": "Low: a blade. Middle: a long staff. High: a heavy maul.", "cost": 4.0, "default": 0.2},
		{"id": &"size", "label": "Size", "description": "How long and heavy it is made.", "cost": 8.0, "default": 0.5},
		{"id": &"duration", "label": "Duration", "description": "How long it holds before it dissolves.", "cost": 10.0, "default": 0.5},
	]


func _ready() -> void:
	_build()


func _shape() -> int:
	var f := param(&"form")
	return ConjuredWeapon.Shape.BLADE if f < 0.34 else (ConjuredWeapon.Shape.STAFF if f < 0.67 else ConjuredWeapon.Shape.HAMMER)


func _duration() -> float:
	return lerpf(6.0, 20.0, param(&"duration")) * clampf(potency, 0.5, 1.4)


# --- Use ------------------------------------------------------------------------

func begin(_charge: float) -> void:
	if _state == State.WIELD or _state == State.LOOSE:
		_vanish()
		return
	if _state != State.IDLE:
		return
	if player.combat == null or player.combat.hands == null:
		return
	_used = true
	_state = State.SUMMON
	_t = 0.0
	_life = 0.0
	_solid = false
	nen.aura.spend(SUMMON_COST * lerpf(0.8, 1.3, param(&"size")))
	_inflow.emitting = true
	_light.visible = true
	# The tell: the fist flashes in the weapon's colour as aura pours into it.
	cast_flash(_hand_world(), 0.45)
	HatsuSfx.play(&"charge_in", player, -2.0, 1.1)
	set_overlay(true)
	_bind_combat(true)


func tick(delta: float) -> void:
	_t += delta
	keep_faded(delta)
	_inflow.global_position = _hand_world()
	_light.global_position = _inflow.global_position
	match _state:
		State.SUMMON:
			if _t >= FORM_AT and _weapon == null:
				_form()
			if is_instance_valid(_weapon):
				var c := clampf((_t - FORM_AT) / CONDENSE_TIME, 0.0, 1.0)
				_weapon.condense = c
				_weapon.grow = 1.0 - pow(1.0 - c, 3.0)
				_light.light_energy = 1.6 * sin(PI * c)
				if c >= 1.0 and not _solid:
					_solid = true
					_set_solid()
			if _t >= SUMMON_TIME:
				_state = State.WIELD
				_t = 0.0
				_inflow.emitting = false
				_light.visible = false
		State.WIELD:
			_life += delta
			if is_instance_valid(_weapon):
				HatsuSfx.carrier_loop(self, 0.8, 1.0, _weapon)
			var hands: HeldObjectHands = player.combat.hands
			if not is_instance_valid(_weapon):
				_finish_now()
			elif hands.held != _weapon:
				# Set down or thrown: it lasts a moment loose, then dissolves.
				_state = State.LOOSE
				_t = 0.0
			elif _life >= _duration() or nen.aura.reserve <= 0.5:
				_vanish()
		State.LOOSE:
			if _t >= LOOSE_TIME or not is_instance_valid(_weapon):
				_vanish()
		State.VANISH:
			if is_instance_valid(_weapon):
				_weapon.condense = 1.0 - clampf(_t / VANISH_TIME, 0.0, 1.0)
				_weapon.grow = 1.0 - 0.35 * smoothstep(0.0, 1.0, _t / VANISH_TIME)
			if _t >= VANISH_TIME:
				_finish_now()
	if _state == State.IDLE and _w < 0.01:
		set_overlay(false)
		if _used and not _done:
			_done = true
			finished.emit()


func cancel() -> void:
	_bind_combat(false)
	if is_instance_valid(_weapon):
		var hands: HeldObjectHands = player.combat.hands if player and player.combat else null
		if hands and hands.held == _weapon:
			hands.drop()
		_weapon.queue_free()
	_weapon = null
	_state = State.IDLE
	if _inflow:
		_inflow.emitting = false
		_light.visible = false
	set_overlay(false)
	_w = 0.0


func is_active() -> bool:
	return _state != State.IDLE


func drain_per_second() -> float:
	if _state != State.WIELD and _state != State.LOOSE:
		return 0.0
	return lerpf(0.8, 1.8, param(&"size")) / clampf(potency, 0.5, 1.2)


func status_text() -> String:
	match _state:
		State.SUMMON:
			return "Drawing the weapon out"
		State.WIELD:
			return "%s · %.0f s" % [_noun().capitalize(), maxf(0.0, _duration() - _life)]
		State.LOOSE:
			return "%s loose" % _noun().capitalize()
	return ""


## The conjured weapon (null when there is none).
func weapon() -> ConjuredWeapon:
	return _weapon if is_instance_valid(_weapon) else null


func _noun() -> String:
	match _shape():
		ConjuredWeapon.Shape.STAFF: return "staff"
		ConjuredWeapon.Shape.HAMMER: return "maul"
	return "blade"


func _is_own(node: Node) -> bool:
	return node == _weapon


func _concealable() -> Array[Node]:
	return [_weapon] if is_instance_valid(_weapon) else []


# --- The weapon ----------------------------------------------------------------------

func _form() -> void:
	_weapon = ConjuredWeapon.new()
	_weapon.shape = _shape()
	_weapon.size_scale = lerpf(0.85, 1.2, param(&"size"))
	_weapon.property = property
	_weapon.tint = aura_tint()
	_weapon.condense = 0.0
	_weapon.grow = 0.0
	_weapon.name = "ConjuredWeapon"
	scene_root().add_child(_weapon)
	_weapon.global_position = _hand_world()
	_weapon.thrown_hit.connect(_on_thrown_hit)
	var hands: HeldObjectHands = player.combat.hands
	hands.give(_weapon)
	HatsuSfx.carrier(self, &"form")
	refresh_visibility()


func _set_solid() -> void:
	_weapon.flash = 1.0
	HatsuSfx.carrier(self, &"set")
	player.camera_rig.add_trauma(0.06)
	player.camera_rig.kick_fov(1.2)


func _vanish() -> void:
	if _state == State.VANISH or _state == State.IDLE:
		return
	_state = State.VANISH
	_t = 0.0
	_inflow.emitting = false
	_light.visible = false
	if is_instance_valid(_weapon):
		var hands: HeldObjectHands = player.combat.hands
		if hands.held == _weapon:
			hands.drop()
		_weapon.freeze = true
		_weapon.collision_layer = 0
		_weapon.collision_mask = 0
		seen_puff(scene_root(), _weapon.point_along(0.5), _weapon.length * 0.35, 18, 1.0, 0.6, 0.35, HatsuTint.haze(aura_tint()))
		HatsuSfx.carrier(self, &"end", _weapon.point_along(0.5))


func _finish_now() -> void:
	if is_instance_valid(_weapon):
		_weapon.queue_free()
	_weapon = null
	_state = State.IDLE
	_bind_combat(false)


func _bind_combat(on: bool) -> void:
	if player == null or player.combat == null or on == _combat_bound:
		return
	_combat_bound = on
	if on:
		player.combat.struck.connect(_on_struck)
	else:
		player.combat.struck.disconnect(_on_struck)


## A swing that landed while the weapon was in hand reaches what it struck.
func _on_struck(target: Object, _result: DamageModel.Result) -> void:
	if not is_instance_valid(_weapon) or player.combat.hands.held != _weapon or not player.combat.striking:
		return
	var node := target as Node3D
	if node == null or node == player:
		return
	var facing: Vector3 = player.visual.global_basis.z
	var tip := _weapon.point_along(0.85)
	var at := aim_point_of(node)
	var point := tip if tip.distance_to(at) < 1.2 else at
	_weapon.flash = 0.7
	HatsuSfx.carrier(self, &"contact", point)
	reach_full(node, point, -facing, facing, 1.0)


func _on_thrown_hit(target: Node3D, point: Vector3, direction: Vector3) -> void:
	if is_instance_valid(target) and target != player:
		HatsuSfx.carrier(self, &"contact", point, 0.85)
		reach_full(target, point, -direction, direction, 0.85)


func _hand_world() -> Vector3:
	var pose: ProceduralPose = player.animator.pose
	var skeleton := pose.get_skeleton()
	if skeleton == null or not pose.fists_ready:
		return player.global_position + Vector3.UP * 1.2 + player.visual.global_basis.z * 0.35
	return skeleton.get_global_transform_interpolated() * pose.fists[1]


func _exit_tree() -> void:
	_bind_combat(false)
	super()


# --- Look ---------------------------------------------------------------------------

## Colours (HatsuTint): the aura pouring into the fist carries the move's
## colour, the light it throws is paler (haze).
func _build() -> void:
	_inflow_mat = ParticleProcessMaterial.new()
	_inflow_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	_inflow_mat.emission_sphere_radius = 0.38
	_inflow_mat.direction = Vector3.UP
	_inflow_mat.spread = 180.0
	_inflow_mat.initial_velocity_min = 0.0
	_inflow_mat.initial_velocity_max = 0.1
	_inflow_mat.radial_velocity_min = -1.2
	_inflow_mat.radial_velocity_max = -0.8
	_inflow_mat.orbit_velocity_min = 0.4
	_inflow_mat.orbit_velocity_max = 0.8
	_inflow_mat.gravity = Vector3.ZERO
	_inflow_mat.scale_min = 0.5
	_inflow_mat.scale_max = 1.1
	_inflow_mat.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.3), Vector2(0.4, 1.0), Vector2(1, 0.2)])
	_inflow_mat.color = Color(aura_tint(), 0.55)
	_inflow_mat.color_ramp = AuraVisual.fade_ramp()
	_inflow = GPUParticles3D.new()
	_inflow.amount = 56
	_inflow.lifetime = 0.4
	_inflow.local_coords = false
	_inflow.emitting = false
	_inflow.process_material = _inflow_mat
	_inflow.draw_pass_1 = AuraVisual.particle_quad(0.09, 1.7)
	_inflow.visibility_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	_inflow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_inflow.top_level = true
	add_child(_inflow)
	_light = OmniLight3D.new()
	_light.light_color = HatsuTint.haze(aura_tint())
	_light.omni_range = 2.0
	_light.omni_attenuation = 1.4
	_light.top_level = true
	_light.visible = false
	add_child(_light)


# --- Pose ------------------------------------------------------------------------------

## Summon: the right hand comes up before the chest, fist half open, palm
## in; the left hand sweeps over it and away along where the weapon will
## lie, as if drawing it out; then both settle as the right closes on it.
func _pose_layer(pose: ProceduralPose, delta: float) -> void:
	var on := _state == State.SUMMON
	_w = lerpf(_w, 1.0 if on else 0.0, 1.0 - exp(-(14.0 if on else 6.0) * delta))
	if _w < 0.002:
		return
	var limb := ik(pose)
	if limb == null:
		return
	var unit := skeleton_unit(limb)
	var w := smoothstep(0.0, 1.0, _w)
	var u := clampf(_t / SUMMON_TIME, 0.0, 1.0) if on else 1.0
	var r_root := limb.root_position(LimbIK.Limb.RIGHT_ARM)
	var l_root := limb.root_position(LimbIK.Limb.LEFT_ARM)
	var chest := (r_root + l_root) * 0.5
	var r_goal := chest + Vector3(-0.06, -0.12, 0.3) * unit
	arm_to(pose, 1, r_goal, Vector3(-1.0, -0.5, -0.4), w, Vector3(0.2, 0.9, 0.3).normalized(),
		Vector3(1, 0, 0), lerpf(25.0, 80.0, smoothstep(0.3, 0.7, u)))
	# The left palm passes over the right fist and away along the weapon.
	var draw := smoothstep(0.1, 0.75, u)
	var l_start := chest + Vector3(0.02, -0.08, 0.34) * unit
	var l_end := chest + Vector3(-0.05, 0.42, 0.38) * unit
	var l_goal := l_start.lerp(l_end, draw)
	arm_to(pose, 0, l_goal, Vector3(1.0, -0.6, -0.3), w * (1.0 - smoothstep(0.8, 1.0, u)),
		Vector3(-0.6, 0.6, 0.4).normalized(), Vector3(-1, -0.3, 0).normalized(), -6.0)
	pose.add_rotation("Neck", Vector3.RIGHT, 10.0 * w * (1.0 - draw * 0.6))
	pose.add_rotation("Spine1", Vector3.UP, -8.0 * w)
	pose.add_crouch(5.0 * w)
