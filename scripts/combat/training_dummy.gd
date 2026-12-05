class_name TrainingDummy
extends Node3D
## A sparring mannequin for Nen practice: a padded wood-and-canvas figure on a
## steel coil spring, bolted to a heavy iron base. Original design.
##
## - Body regions (head, torso, arms, legs) are separate collision shapes
##   tagged with their AuraFlow.Region, so a strike knows where it landed.
## - It holds Ten with its own AuraState + AuraFlow, stepped here. Every few
##   seconds it shifts Ryu into one region to guard it; a short shiver and a
##   slight change of posture give it away to an attentive eye.
## - Its Ryu is hidden as if with In: the shroud looks even until someone
##   looks with Gyo (set_gyo_reveal), which shows the guarded region glowing
##   and the rest left thin. Hitting the thin spots is the point.
## - Hits jolt it on the spring: a damped angular spring (with gravity working
##   against it, like a real inverted pendulum on a coil) plus looser springs
##   on head and arms for follow-through. A bumper stops it at max_tilt.
## - Floating damage numbers; health regenerates. At zero its nodes slam shut
##   (Zetsu) for a few seconds before it rights itself.
## - Its habit is decided a full cycle ahead: `next_region` is where the next
##   shift will go. Foresight (Specialization) reads it through
##   set_foresight(t), which shows a ghost of the dummy already standing in
##   that guard, the foreseen region lit, firming up as the shift draws near.
## - Nen effects (NenEffects, from composed Hatsu) hold it like anyone else:
##   bound, the coil locks and it can't swing its counters; stunned, it
##   shudders and drops its wind-up; slowed, its counters come slower;
##   compelled, it leans hard the way it is steered (it is bolted down);
##   sealed (forced Zetsu) its shroud goes dark; drained, its reserve really
##   empties (its nodes slam shut when it runs dry); a shield hardens its
##   defence.

signal hit_taken(result: DamageModel.Result)
## Sparring: a counter-strike of this dummy landed on (or missed) its partner.
signal spar_strike(result: DamageModel.Result, high: bool)
signal sparring_changed(on: bool)

const R := AuraFlow.Region
const GUARDABLE := [R.HEAD, R.TORSO, R.LEFT_ARM, R.RIGHT_ARM, R.LEFT_LEG, R.RIGHT_LEG]
## Height of the spring's base above the root: the body rocks around this point.
const PIVOT_Y := 0.12
## Where each region sits (root frame, upright), for focus wisps and labels.
const REGION_CENTERS := {
	R.HEAD: Vector3(0, 1.57, 0), R.TORSO: Vector3(0, 1.15, 0),
	R.LEFT_ARM: Vector3(0.36, 1.15, 0.14), R.RIGHT_ARM: Vector3(-0.36, 1.15, 0.14),
	R.LEFT_LEG: Vector3(0.14, 0.36, 0), R.RIGHT_LEG: Vector3(-0.14, 0.36, 0),
}
## Posture while guarding a region: rest tilt (rotation vector) and twist (rad).
const GUARD_LEAN := {
	R.HEAD: [Vector3(-0.05, 0, 0), 0.0], R.TORSO: [Vector3(0.05, 0, 0), 0.0],
	R.LEFT_ARM: [Vector3.ZERO, -0.14], R.RIGHT_ARM: [Vector3.ZERO, 0.14],
	R.LEFT_LEG: [Vector3(0, 0, -0.045), 0.0], R.RIGHT_LEG: [Vector3(0, 0, 0.045), 0.0],
}

const FORESIGHT_GHOST_SHADER := "res://shaders/hatsu_specialization_ghost.gdshader"

const SHROUD_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
uniform float density = 1.0;
uniform float glow = 0.0;
uniform float push = 0.025;
uniform float seed = 0.0;
varying vec3 wpos;
float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		s += a * vnoise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return s;
}
void vertex() {
	float d = clamp(density, 0.0, 4.0);
	VERTEX += NORMAL * push * (0.45 + 0.35 * d + 0.8 * glow);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.4);
	vec3 p = wpos * 6.0 + vec3(seed, -TIME * 1.2, seed * 0.7);
	float smoke = smoothstep(0.28, 0.8, fbm(p));
	float body = clamp(density, 0.0, 3.0);
	// Ten shows as a rim; revealed Ryu fills the whole surface with light.
	float cover = mix(fres, 1.0, 0.28 * glow);
	float a = cover * (0.2 + 0.8 * smoke) * (0.2 * body + 0.6 * glow);
	ALBEDO = vec3(0.92, 0.95, 1.0) * (1.0 + 1.6 * glow);
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

const BAR_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled;
uniform float fill = 1.0;
uniform float trail = 1.0;
uniform float alpha = 1.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float edge = step(UV.x, 0.012) + step(0.988, UV.x) + step(UV.y, 0.14) + step(0.86, UV.y);
	vec3 c = vec3(0.1);
	float a = 0.5;
	if (UV.x < trail) { c = vec3(0.55, 0.5, 0.45); a = 0.8; }
	if (UV.x < fill) { c = vec3(0.94, 0.93, 0.9); a = 0.92; }
	c = mix(c, vec3(0.02), clamp(edge, 0.0, 1.0));
	ALBEDO = c;
	ALPHA = alpha * a;
}
"""

@export_group("Health")
@export var max_health := 300.0
## Mass (kg) a clean hit's strike.knockback (m/s) is applied as, on top of the impulse.
const KNOCKBACK_MASS := 18.0
@export var regen_per_second := 10.0
@export var regen_delay := 2.5
## Seconds the nodes stay shut after being knocked down.
@export var down_time := 3.0
@export_group("Ryu habit")
## Share of its aura it moves into the guarded region.
@export var ryu_amount := 0.45
## Seconds between shifts (random in range).
@export var ryu_interval := Vector2(3.5, 6.0)
## Chance a shift leaves it in plain, even Ten.
@export var even_ten_chance := 0.15
## The shiver before a shift (s).
@export var tell_time := 0.45
@export_group("Sparring")
## Seconds between counter-strikes while sparring (random in the range).
@export var spar_interval := Vector2(2.0, 3.4)
## Seconds the strike is drawn back before it flies: the window to read it
## (the arm pulls back and, under Gyo, aura floods the striking arm).
@export var spar_windup := 0.75
## Damage at Ten vs Ten (DamageModel base).
@export var spar_damage := 4.0
## Reach from the post (m, horizontal) and the cone it can strike in.
@export var spar_reach := 1.75
@export var spar_cone_degrees := 70.0
## Aura moved into the striking arm during the wind-up.
@export var spar_ryu := 0.6

@export_group("Foresight preview")
## Tint of the foreseen guard (Specialization's accent), and of the ghost body.
@export var foresight_tint := Color(0.74, 0.62, 1.0)
## The ghost leans this much further than the real guard, so it reads at a glance.
@export var foresight_lean_gain := 2.2
@export_group("Spring")
## Mass and moment of inertia of the upper body about the spring base.
@export var body_mass := 45.0
@export var inertia := 22.0
@export var com_height := 0.65
## Spring torque (N·m per rad) and damping (N·m·s per rad).
@export var stiffness := 1500.0
@export var damping := 30.0
@export var twist_inertia := 2.5
@export var twist_stiffness := 90.0
@export var twist_damping := 2.4
## Tilt (rad) where the rubber bumper stops it.
@export var max_tilt := 0.6
## Share of a strike's impulse that reaches the frame; the stuffing eats the rest.
@export var impact_transfer := 0.4

var aura: AuraState
var flow: AuraFlow
var health := 300.0
var guarded_region := -1
## Where the next Ryu shift will go (-1 = back to even Ten). Chosen right after
## each shift, so it is known a whole interval before it happens.
var next_region := -1
var is_down := false
var last_result: DamageModel.Result

var _rng := RandomNumberGenerator.new()
var _gyo_reveal := 0.0
var _gyo_called_msec := -100000
var _foresight := 0.0
var _foresight_called_msec := -100000
var _foresight_shown := 0.0
## Ghost preview: root, head and arm pivots, one material per region.
var _ghost: Node3D
var _ghost_head: Node3D
var _ghost_arms: Array[Node3D] = []
var _ghost_materials := {}
var _ghost_wisps: GPUParticles3D
## A soft violet bloom on the foreseen region, so it reads from across the mat.
var _ghost_glow: MeshInstance3D
var _ghost_glow_material: StandardMaterial3D
## Parts recorded while building: [mesh, transform, region, parent slot].
var _ghost_parts: Array = []
var _ghost_region := -2
var _ghost_swap := 0.0
var _next_shift := 2.0
var _pending_region := -1
var _tell := 0.0
var _regen_wait := 0.0
var _down_left := 0.0
var _shown_health := 300.0
var _health_flash := 0.0
## Recent damage numbers, so a flurry stacks instead of overlapping.
var _number_stack := 0
var _number_stack_time := 0.0

var _tilt := Vector3.ZERO
var _tilt_vel := Vector3.ZERO
var _twist := 0.0
var _twist_vel := 0.0
var _rest_tilt := Vector3.ZERO
var _rest_twist := 0.0
var _head_off := Vector3.ZERO
var _head_vel := Vector3.ZERO
var _arm_off: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _arm_vel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _arm_raise := [0.0, 0.0]
var _prev_ang_vel := Vector3.ZERO

var _body: AnimatableBody3D
var _head_pivot: Node3D
var _arm_pivots: Array[Node3D] = []
var _spring_mesh: ImmediateMesh
var _spring_drawn_tilt := Vector3(INF, 0, 0)
var _shroud_materials := {}
var _flare := {}
var _focus_wisps: GPUParticles3D
var _bar: MeshInstance3D
var _bar_material: ShaderMaterial
var _materials := {}

enum Spar { OFF, IDLE, WINDUP, SWING, RECOVER }
const SPAR_SWING := 0.14
const SPAR_RECOVER := 0.45
## Interact range to start or stop sparring.
const SPAR_TALK_RANGE := 2.6
var sparring: bool:
	get: return _spar != Spar.OFF
var _spar := Spar.OFF
var _spar_partner: Node3D
var _spar_timer := 0.0
var _spar_arm := 1
var _spar_high := false
var _spar_resolved := false
var _arm_swing := [0.0, 0.0]
var _spar_prompt: Label3D

# Multiplayer (scripts/net/net_world.gd): the host simulates every dummy; on
# a client each is a puppet of the host's (net_puppet), showing the state the
# host sends (net_apply) and stepping only its aura and spring.
## Every strike first: `func(dummy, strike) -> DamageModel.Result`; a result
## takes it over (sent to the host, or a remote puppet's blow only shown).
static var net_strike_hook: Callable
## Starting / stopping sparring on a client: `func(dummy, partner, on: bool)`.
static var net_spar_hook: Callable
var net_puppet := false


func _ready() -> void:
	add_to_group("in_hidden")
	add_to_group("nen_user")
	add_to_group("strike_target")
	add_to_group("training_dummy")
	set_meta("surface", "wood")
	_rng.randomize()
	var stats := NenStats.new()
	stats.ryu_flow_rate = 4.0
	aura = AuraState.new(stats)
	flow = AuraFlow.new(stats)
	health = max_health
	_shown_health = max_health
	for region: int in GUARDABLE:
		_flare[region] = 0.0
	_build()
	DummyAudio.attach(self)
	_next_shift = _rng.randf_range(1.0, 2.5)
	_schedule_next()


# --- Contract with Gyo / En / HUD ---------------------------------------------

## 0 = nobody looking with Gyo, 1 = full Gyo. Called every frame by GyoVision.
func set_gyo_reveal(t: float) -> void:
	_gyo_reveal = clampf(t, 0.0, 1.0)
	_gyo_called_msec = Time.get_ticks_msec()


func get_aura_flow() -> AuraFlow:
	return flow


func get_aura_state() -> AuraState:
	return aura


## 0 = nobody foreseeing, 1 = full Foresight. Call every frame while it lasts;
## the preview fades out on its own once the calls stop.
func set_foresight(t: float) -> void:
	_foresight = clampf(t, 0.0, 1.0)
	_foresight_called_msec = Time.get_ticks_msec()


## Seconds (game time) until the next Ryu shift lands.
var seconds_to_shift: float:
	get: return maxf(maxf(_next_shift, _tell), 0.0)


# --- Strikes ------------------------------------------------------------------

## Resolves a strike against the region it touched and reacts to it.
func take_strike(strike: Strike) -> DamageModel.Result:
	if net_strike_hook.is_valid(): # Multiplayer (see net_strike_hook).
		var taken: Variant = net_strike_hook.call(self, strike)
		if taken != null:
			return taken
	var region := region_of(strike.collider, strike.shape)
	var fx := NenEffects.find(self)
	var defence := flow.density(region) * (fx.defence_scale() if fx else 1.0)
	var result := DamageModel.resolve(strike.base_damage, strike.attacker_density, defence, strike.strength)
	result.region = region
	last_result = result
	if fx:
		fx.notify_struck(strike)
	if not is_down:
		health = maxf(0.0, health - result.damage)
	_regen_wait = regen_delay
	_health_flash = 1.0
	_flare[region] = 1.0
	apply_impulse(strike.point, strike.direction * strike.impulse, region)
	# A clean hit's launch (kicks, launchers, throws) rocks the post further,
	# as if a body of KNOCKBACK_MASS took it.
	if strike.knockback.length_squared() > 0.01:
		apply_impulse(strike.point, strike.knockback * KNOCKBACK_MASS, region)
	var extra := strike.caption
	if extra == "" and strike.ko_charge > 0.0:
		extra = "KO"
	var now := Time.get_ticks_msec() * 0.001
	_number_stack = _number_stack + 1 if now - _number_stack_time < 0.6 else 0
	_number_stack_time = now
	var side := global_basis.x * (0.14 if _number_stack % 2 == 1 else -0.14) * signf(float(_number_stack))
	var lift := Vector3.UP * 0.13 * (_number_stack % 4)
	DamageNumber.spawn(get_tree().current_scene, strike.point + side + lift, result, extra)
	if health <= 0.0 and not is_down:
		_go_down()
	hit_taken.emit(result)
	return result


## A Ren flare reached the post (NenController.try_flare): the burst rocks
## it back on its spring like a shove to the chest, harder the stronger and
## closer, less if its own aura is up in Ren; a sparring counter that is
## still winding up is broken (the arm drops, it recovers). Every region's
## shroud flares with the burst.
func on_ren_flare(from: Node3D, strength: float) -> void:
	if from == null or not is_instance_valid(from) or net_puppet:
		return
	var away := global_position - from.global_position
	away.y = 0.0
	away = away.normalized() if away.length_squared() > 1e-4 else -global_basis.z
	var resist := 1.0 - (0.4 * aura.ren_power if aura.mode == AuraState.Mode.REN else 0.0)
	var s := clampf(strength, 0.0, 1.5) * resist
	apply_impulse(global_position + Vector3.UP * 1.25, away * (60.0 + 90.0 * s), R.TORSO)
	for region: int in GUARDABLE:
		_flare[region] = maxf(float(_flare.get(region, 0.0)), 0.6 * s)
	if _spar == Spar.WINDUP and s > 0.2:
		_spar = Spar.RECOVER
		_spar_timer = SPAR_RECOVER + 0.3 * s
		_arm_swing = [0.0, 0.0]
		_rest_tilt = Vector3.ZERO
		flow.clear_ryu()
		if guarded_region >= 0:
			flow.set_ryu(guarded_region, ryu_amount)
		spar_strike.emit(null, _spar_high)


## Region of a collider shape hit by a query (TORSO if it isn't tagged).
func region_of(collider: Object, shape_index: int) -> int:
	var body := collider as CollisionObject3D
	if body == null or shape_index < 0:
		return R.TORSO
	var node := body.shape_owner_get_owner(body.shape_find_owner(shape_index)) as Node
	if node and node.has_meta("region"):
		return node.get_meta("region")
	return R.TORSO


## Jolts the body on its spring: angular impulse = r × J about the spring base.
func apply_impulse(point: Vector3, impulse: Vector3, region: int = -1) -> void:
	var inv := global_basis.inverse()
	var r := to_local(point) - Vector3(0, PIVOT_Y, 0)
	# Bound, the coil is locked: little of the blow reaches the frame.
	var j := inv * impulse * impact_transfer * (1.0 - 0.75 * _bound())
	var l := r.cross(j)
	_tilt_vel += Vector3(l.x, 0.0, l.z) / inertia
	_twist_vel += l.y / twist_inertia
	# Loose parts take an extra kick of their own when hit directly.
	var kick := Vector3(j.z, 0.0, -j.x) * 0.12
	if region == R.HEAD:
		_head_vel += kick
	elif region == R.LEFT_ARM or region == R.RIGHT_ARM:
		_arm_vel[0 if region == R.LEFT_ARM else 1] += kick * 1.5


# --- Simulation -----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if net_puppet: # Multiplayer: the host simulates it (see net_puppet).
		_net_step(delta)
		return
	_step_aura(delta)
	if _spar == Spar.OFF or _spar == Spar.IDLE:
		_step_habit(delta)
	_step_sparring(delta)
	_step_nen_effects(delta)
	_step_spring(delta)


## 0..1 how firmly a bind holds it (1 = the coil is locked).
func _bound() -> float:
	var fx := NenEffects.find(self)
	return clampf(fx.strength_of(&"bind") / NenEffects.FULL_HOLD, 0.0, 1.0) if fx else 0.0


## What lasting Nen effects do to the post itself (see the header).
func _step_nen_effects(delta: float) -> void:
	var fx := NenEffects.find(self)
	if fx == null or fx.active.is_empty():
		return
	if fx.has(&"stun"):
		# A shudder through the coil, as if the frame had been rung.
		var t := Time.get_ticks_msec() * 0.001
		_twist_vel += sin(t * 47.0) * 6.0 * delta
		_tilt_vel += Vector3(sin(t * 39.0), 0.0, cos(t * 43.0)) * 2.2 * delta
	var steer := fx.compel_velocity()
	if steer.length_squared() > 1e-4:
		# Bolted down: it can only lean hard the way it is driven.
		var local := global_basis.inverse() * steer / NenEffects.COMPEL_SPEED
		var lean := Vector3(local.z, 0.0, -local.x) * 0.45
		_tilt_vel += (lean - (_tilt - _rest_tilt)) * 30.0 * delta


func _step_aura(delta: float) -> void:
	if is_down:
		_down_left -= delta
		if _down_left <= 0.0:
			is_down = false
			aura.set_mode(AuraState.Mode.TEN)
			_next_shift = 0.6
	var usable := aura.mode == AuraState.Mode.TEN or aura.mode == AuraState.Mode.REN
	if usable and guarded_region >= 0:
		flow.set_ryu(guarded_region, ryu_amount)
	flow.step(delta, aura.intensity, usable)
	aura.technique_drain = flow.drain_per_second()
	aura.step(delta)
	var fx := NenEffects.find(self)
	if fx == null or not fx.has(&"drain"):
		aura.reserve = aura.stats.reserve_max # A training post never runs dry (unless drained).

	_regen_wait = maxf(0.0, _regen_wait - delta)
	if _regen_wait <= 0.0:
		var rate := regen_per_second * (6.0 if is_down or health <= 0.0 else 1.0)
		health = minf(max_health, health + rate * delta)


## Every few seconds: shiver (the tell), then move Ryu somewhere new.
func _step_habit(delta: float) -> void:
	if is_down:
		return
	_next_shift -= delta
	if _tell <= 0.0 and _next_shift <= tell_time:
		_tell = tell_time
		_pending_region = next_region
	if _tell > 0.0:
		_tell -= delta
		var s := sin((tell_time - _tell) * 38.0) * 0.9
		_twist_vel += s * delta * 3.0
		_tilt_vel += Vector3(0.0, 0.0, s) * delta * 0.8
		if _tell <= 0.0:
			_shift_to(_pending_region)
			_next_shift = _rng.randf_range(ryu_interval.x, ryu_interval.y)
			_schedule_next()


## Decides the shift after the current one (see `next_region`).
func _schedule_next() -> void:
	next_region = -1 if _rng.randf() < even_ten_chance else _pick_region()


func _pick_region() -> int:
	var choice: int = GUARDABLE[_rng.randi() % GUARDABLE.size()]
	while choice == guarded_region:
		choice = GUARDABLE[_rng.randi() % GUARDABLE.size()]
	return choice


func _shift_to(region: int) -> void:
	guarded_region = region
	if region < 0:
		flow.clear_ryu()
		_rest_tilt = Vector3.ZERO
		_rest_twist = 0.0
	else:
		flow.set_ryu(region, ryu_amount)
		var lean: Array = GUARD_LEAN[region]
		_rest_tilt = lean[0]
		_rest_twist = lean[1]
	_arm_raise = [1.0 if region == R.LEFT_ARM else 0.0, 1.0 if region == R.RIGHT_ARM else 0.0]


# --- Sparring --------------------------------------------------------------------
# Slow sparring, the canon drill for Ryu: the dummy throws telegraphed blows
# at its partner, high (head) or to the body. Reading the wind-up (better:
# seeing with Gyo where its aura gathers) and guarding in time is the skill.
# Blows go through PlayerCombat.receive_strike, so a guard blocks them and
# the progression system counts it as Ryu training.

func start_sparring(partner: Node3D) -> void:
	if net_puppet and net_spar_hook.is_valid(): # Multiplayer: the host's dummy spars.
		net_spar_hook.call(self, partner, true)
		return
	if partner == null or is_down:
		return
	_spar_partner = partner
	_spar = Spar.IDLE
	_spar_timer = _rng.randf_range(1.2, 1.8)
	sparring_changed.emit(true)


func stop_sparring() -> void:
	if net_puppet and net_spar_hook.is_valid(): # Multiplayer: the host's dummy spars.
		net_spar_hook.call(self, null, false)
		return
	if _spar == Spar.OFF:
		return
	_spar = Spar.OFF
	_spar_partner = null
	_arm_swing = [0.0, 0.0]
	_rest_twist = 0.0
	flow.clear_ryu()
	_shift_to(guarded_region)
	sparring_changed.emit(false)


func _step_sparring(delta: float) -> void:
	_update_spar_prompt()
	if _spar == Spar.OFF:
		return
	var partner := _spar_partner
	if partner == null or not is_instance_valid(partner) or _flat_distance(partner) > spar_reach + 4.0:
		stop_sparring()
		return
	if is_down:
		_spar = Spar.IDLE
		_spar_timer = 1.5
		_arm_swing = [0.0, 0.0]
		return
	# Held by Nen (bound, stunned): it can't throw; a wind-up is dropped.
	var fx := NenEffects.find(self)
	if fx and not fx.can_act():
		if _spar == Spar.WINDUP or _spar == Spar.SWING:
			_spar = Spar.RECOVER
			_spar_timer = SPAR_RECOVER
			_arm_swing = [0.0, 0.0]
			_rest_tilt = Vector3.ZERO
			flow.clear_ryu()
			if guarded_region >= 0:
				flow.set_ryu(guarded_region, ryu_amount)
		elif _spar == Spar.IDLE:
			_spar_timer = maxf(_spar_timer, 0.6)
		return
	# Slowed: its counters wind up and come round slower.
	if fx:
		delta *= lerpf(1.0, fx.speed_scale(), 0.7)
	# Turn on the spring toward the partner (as far as the coil lets it).
	var local := global_transform.affine_inverse() * partner.global_position
	_rest_twist = lerpf(_rest_twist, clampf(atan2(local.x, local.z), -0.9, 0.9), 1.0 - exp(-4.0 * delta))
	_spar_timer -= delta
	match _spar:
		Spar.IDLE:
			if _spar_timer <= 0.0:
				_begin_windup(local)
		Spar.WINDUP:
			# Arm drawn back and up, body coiling away; aura floods the arm.
			var u := 1.0 - _spar_timer / spar_windup
			_arm_swing[_spar_arm] = 0.55 * smoothstep(0.0, 0.6, u)
			_rest_tilt = Vector3(-0.06 * u, 0, 0)
			if _spar_timer <= 0.0:
				_spar = Spar.SWING
				_spar_timer = SPAR_SWING
				_spar_resolved = false
				_arm_swing[_spar_arm] = -1.25 if _spar_high else -0.95
				_arm_vel[_spar_arm] += Vector3(-9.0, 0, 0)
				_tilt_vel += Vector3(1.6, 0, 0)
				_rest_tilt = Vector3(0.12, 0, 0)
				NenSfx.play(&"swish_cross", global_position + Vector3.UP * 1.3, -2.0, 0.85)
		Spar.SWING:
			if not _spar_resolved and _spar_timer <= SPAR_SWING * 0.4:
				_spar_resolved = true
				_resolve_spar_strike()
			if _spar_timer <= 0.0:
				_spar = Spar.RECOVER
				_spar_timer = SPAR_RECOVER
				_arm_swing = [0.0, 0.0]
				_rest_tilt = Vector3.ZERO
				flow.clear_ryu()
				if guarded_region >= 0:
					flow.set_ryu(guarded_region, ryu_amount)
		Spar.RECOVER:
			if _spar_timer <= 0.0:
				_spar = Spar.IDLE
				_spar_timer = _rng.randf_range(spar_interval.x, spar_interval.y)


func _begin_windup(local: Vector3) -> void:
	_spar = Spar.WINDUP
	_spar_timer = spar_windup
	_spar_high = _rng.randf() < 0.5
	# The arm on the partner's side throws: a hook from that side.
	_spar_arm = 0 if local.x > 0.0 else 1
	var region: int = R.LEFT_ARM if _spar_arm == 0 else R.RIGHT_ARM
	flow.set_ryu(region, spar_ryu)
	NenSfx.play(&"dummy_shift", global_position + Vector3.UP * 1.2, -4.0)


func _resolve_spar_strike() -> void:
	var partner := _spar_partner
	var combat: Object = partner.get(&"combat") if partner else null
	var to_partner := partner.global_position - global_position
	to_partner.y = 0.0
	var forward := global_basis.z
	forward.y = 0.0
	var turned := forward.normalized().rotated(Vector3.UP, _twist)
	var in_cone := to_partner.length() > 0.01 and rad_to_deg(turned.angle_to(to_partner)) <= spar_cone_degrees
	if combat == null or not combat.has_method(&"receive_strike") or to_partner.length() > spar_reach or not in_cone:
		spar_strike.emit(null, _spar_high) # Fell short: the partner stepped out.
		return
	var region: int = R.LEFT_ARM if _spar_arm == 0 else R.RIGHT_ARM
	var strike := Strike.new()
	strike.attacker = self
	strike.base_damage = spar_damage
	strike.attacker_density = flow.density(region)
	strike.strength = 1.0
	strike.impulse = 22.0
	strike.direction = to_partner.normalized()
	strike.point = partner.global_position + Vector3.UP * (1.62 if _spar_high else 1.15) - strike.direction * 0.2
	strike.caption = "COUNTER"
	var result: DamageModel.Result = combat.receive_strike(strike)
	spar_strike.emit(result, _spar_high)


func _flat_distance(node: Node3D) -> float:
	var d := node.global_position - global_position
	return Vector2(d.x, d.z).length()


## "[X] Spar" over the nearest dummy within reach of the player.
func _update_spar_prompt() -> void:
	var player := _player_near()
	var show := player != null and not is_down and _is_nearest_dummy(player)
	if show and _spar_prompt == null:
		_spar_prompt = Label3D.new()
		_spar_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_spar_prompt.no_depth_test = true
		_spar_prompt.font_size = 34
		_spar_prompt.pixel_size = 0.0025
		_spar_prompt.outline_size = 8
		_spar_prompt.modulate = Color(0.92, 0.95, 1.0, 0.9)
		_spar_prompt.position = Vector3(0, 2.05, 0)
		add_child(_spar_prompt)
	if _spar_prompt:
		_spar_prompt.visible = show
		if show:
			_spar_prompt.text = "%s  %s" % [Settings.hint(&"interact"), "stop sparring" if sparring else "spar"]


func _player_near() -> Node3D:
	var scene := get_tree().current_scene
	var player := scene.get_node_or_null(^"Player") as Node3D if scene else null
	if player == null or _flat_distance(player) > SPAR_TALK_RANGE:
		return null
	return player


func _is_nearest_dummy(player: Node3D) -> bool:
	var mine := _flat_distance(player)
	for other in get_tree().get_nodes_in_group(&"training_dummy"):
		if other != self and other is Node3D and other._flat_distance(player) < mine:
			return false
	# A sparring partner offering a bout (or in one with this player) takes interact.
	for partner in get_tree().get_nodes_in_group(&"sparring_partner"):
		if partner.has_method("takes_interact") and partner.takes_interact(player):
			return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"interact") or event.is_echo():
		return
	var player := _player_near()
	if player == null or is_down or not _is_nearest_dummy(player):
		return
	if sparring:
		stop_sparring()
	else:
		start_sparring(player)
	get_viewport().set_input_as_handled()


func _go_down() -> void:
	is_down = true
	_arm_swing = [0.0, 0.0]
	_down_left = down_time
	_shift_to(-1)
	aura.set_mode(AuraState.Mode.ZETSU)


func _step_spring(delta: float) -> void:
	var substeps := 2
	var h := delta / substeps
	var k_eff := stiffness - body_mass * 9.81 * com_height # gravity tips it over, the coil rights it
	var ang_before := Vector3(_tilt_vel.x, _twist_vel, _tilt_vel.z)
	for i in substeps:
		var off := _tilt - _rest_tilt
		var torque := -k_eff * off - damping * _tilt_vel
		var amount := _tilt.length()
		if amount > max_tilt:
			# Rubber bumper at the end of the coil's travel.
			torque -= _tilt.normalized() * (amount - max_tilt) * stiffness * 8.0
			torque -= _tilt_vel.project(_tilt.normalized()) * damping * 4.0
		_tilt_vel += torque / inertia * h
		_tilt += _tilt_vel * h
		var twist_torque := -twist_stiffness * (_twist - _rest_twist) - twist_damping * _twist_vel
		_twist_vel += twist_torque / twist_inertia * h
		_twist += _twist_vel * h
	_tilt.y = 0.0
	_tilt_vel.y = 0.0
	var lock := _bound()
	if lock > 0.0:
		# Bound: the strands hold the frame; it barely moves on the coil.
		var hold := exp(-lock * 25.0 * delta)
		_tilt_vel *= hold
		_twist_vel *= hold
		_tilt = _rest_tilt + (_tilt - _rest_tilt) * exp(-lock * 4.0 * delta)

	# Secondary parts lag behind the body's angular acceleration.
	var ang_vel := Vector3(_tilt_vel.x, _twist_vel, _tilt_vel.z)
	var ang_acc := (ang_vel - ang_before) / maxf(delta, 0.0001)
	_head_vel += (-260.0 * _head_off - 5.0 * _head_vel - ang_acc * 0.35) * delta
	_head_off += _head_vel * delta
	for i in 2:
		var raise := Vector3(-0.32 * float(_arm_raise[i]) + float(_arm_swing[i]), 0, 0)
		_arm_vel[i] += (-140.0 * (_arm_off[i] - raise) - 3.5 * _arm_vel[i] - ang_acc * 0.5) * delta
		_arm_off[i] += _arm_vel[i] * delta

	var tilt_basis := Basis.IDENTITY
	if _tilt.length_squared() > 1e-10:
		tilt_basis = Basis(_tilt.normalized(), _tilt.length())
	_body.transform = Transform3D(tilt_basis * Basis(Vector3.UP, _twist), Vector3(0, PIVOT_Y, 0))
	_head_pivot.basis = _rot(_head_off)
	for i in 2:
		_arm_pivots[i].basis = _rot(_arm_off[i])


# --- Multiplayer (scripts/net/net_world.gd) ---------------------------------------

## What a client's copy needs to look the same: health, the guarded region,
## down, the sparring phase and arm, the arm swings and the rest pose.
func net_state() -> PackedFloat32Array:
	return PackedFloat32Array([health / maxf(max_health, 1.0), guarded_region, 1.0 if is_down else 0.0,
		_spar, _spar_arm, _arm_swing[0], _arm_swing[1], _rest_tilt.x, _rest_tilt.z, _rest_twist])


## Shows the host's state (net_puppet only).
func net_apply(state: PackedFloat32Array) -> void:
	if state.size() < 10:
		return
	var new_health := state[0] * max_health
	if new_health < health - 0.5:
		_health_flash = 1.0
	health = new_health
	var region := int(state[1])
	if region != guarded_region:
		_shift_to(region)
	var down := state[2] > 0.5
	if down != is_down:
		is_down = down
		aura.set_mode(AuraState.Mode.ZETSU if down else AuraState.Mode.TEN)
	var spar := clampi(int(state[3]), 0, Spar.RECOVER)
	if spar != _spar:
		if spar == Spar.SWING:
			NenSfx.play(&"swish_cross", global_position + Vector3.UP * 1.3, -2.0, 0.85)
			_tilt_vel += Vector3(1.6, 0, 0)
		var was_on := _spar != Spar.OFF
		_spar = spar as Spar
		if was_on != (spar != Spar.OFF):
			sparring_changed.emit(spar != Spar.OFF)
	_spar_arm = clampi(int(state[4]), 0, 1)
	_arm_swing = [state[5], state[6]]
	_rest_tilt = Vector3(state[7], 0.0, state[8])
	_rest_twist = state[9]


func _net_step(delta: float) -> void:
	_update_spar_prompt()
	var usable := aura.mode == AuraState.Mode.TEN or aura.mode == AuraState.Mode.REN
	flow.step(delta, aura.intensity, usable)
	aura.technique_drain = flow.drain_per_second()
	aura.step(delta)
	aura.reserve = aura.stats.reserve_max
	_step_nen_effects(delta)
	_step_spring(delta)


func _rot(v: Vector3) -> Basis:
	return Basis(v.normalized(), v.length()) if v.length_squared() > 1e-10 else Basis.IDENTITY


# --- Visuals ------------------------------------------------------------------

func _process(delta: float) -> void:
	var reveal := _gyo_reveal
	if Time.get_ticks_msec() - _gyo_called_msec > 500:
		reveal = _fallback_reveal()
	var ten := aura.intensity
	for region: int in _shroud_materials:
		var density := flow.density(region)
		_flare[region] = maxf(0.0, _flare[region] - delta * 4.0)
		# In hides the distribution: without Gyo every region shows the same Ten.
		var flare: float = _flare[region]
		var shown := lerpf(ten, density, reveal) + flare * 0.8
		var glow := clampf((density - 1.3) / 4.0, 0.0, 1.0) * reveal
		for mat: ShaderMaterial in _shroud_materials[region]:
			mat.set_shader_parameter("density", shown)
			mat.set_shader_parameter("glow", glow + flare * 0.25)
	if guarded_region >= 0 and reveal > 0.05:
		_focus_wisps.emitting = true
		_focus_wisps.position = REGION_CENTERS[guarded_region] - Vector3(0, PIVOT_Y, 0)
		_focus_wisps.amount_ratio = reveal
	else:
		_focus_wisps.emitting = false
	if _spring_drawn_tilt.distance_squared_to(_tilt) > 1e-6:
		_draw_spring()
	_update_bar(delta)
	_update_foresight(delta)


## The ghost of the coming guard. Real-time smoothing: it is seen from inside
## slowed time, so it must not crawl when the world does.
func _update_foresight(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.01)
	var target := _foresight if Time.get_ticks_msec() - _foresight_called_msec < 250 else 0.0
	var rate := 6.0 if target > _foresight_shown else 4.0
	_foresight_shown = lerpf(_foresight_shown, target, 1.0 - exp(-rate * real_delta))
	if _foresight_shown < 0.01:
		if _ghost.visible:
			_ghost.visible = false
			_ghost_wisps.emitting = false
			_ghost_region = -2
		return
	_ghost.visible = true
	var region := next_region
	_ghost_wisps.emitting = region >= 0 and _foresight_shown > 0.3
	_ghost_glow.visible = region >= 0
	if region >= 0:
		_ghost_wisps.position = REGION_CENTERS[region] - Vector3(0, PIVOT_Y, 0)
		_ghost_glow.position = _ghost_wisps.position
	if region != _ghost_region:
		# A new vision: the old one blinks out and the new one forms.
		_ghost_swap = 1.0 if _ghost_region != -2 else 0.0
		_ghost_region = region
	_ghost_swap = maxf(0.0, _ghost_swap - real_delta * 2.5)
	var lean := Vector3.ZERO
	var twist := 0.0
	if region >= 0:
		var pose: Array = GUARD_LEAN[region]
		lean = pose[0] * foresight_lean_gain
		twist = pose[1] * foresight_lean_gain
	var tilt_basis := Basis(lean.normalized(), lean.length()) if lean.length_squared() > 1e-8 else Basis.IDENTITY
	_ghost.transform = Transform3D(tilt_basis * Basis(Vector3.UP, twist), Vector3(0, PIVOT_Y, 0))
	for i in 2:
		var raised := region == (R.LEFT_ARM if i == 0 else R.RIGHT_ARM)
		_ghost_arms[i].basis = Basis(Vector3.RIGHT, -0.5 if raised else 0.0)
	# Firms up as the shift nears; pulses faster too, like a held breath.
	var near := 1.0 - clampf(seconds_to_shift / ryu_interval.y, 0.0, 1.0)
	var alpha := _foresight_shown * lerpf(0.45, 1.0, near) * (1.0 - 0.85 * _ghost_swap)
	var pulse_rate := lerpf(1.2, 4.5, near * near)
	for r: int in _ghost_materials:
		var mat: ShaderMaterial = _ghost_materials[r]
		mat.set_shader_parameter("alpha", alpha)
		mat.set_shader_parameter("focus", 1.0 if r == region else 0.0)
		mat.set_shader_parameter("pulse_rate", pulse_rate)
	var beat := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.001 * TAU * pulse_rate)
	_ghost_glow_material.albedo_color = Color(foresight_tint.r * 1.3, foresight_tint.g * 1.3, foresight_tint.b * 1.4, 0.85 * alpha * beat)


## Until a GyoVision drives set_gyo_reveal, follow the local player's own Gyo.
func _fallback_reveal() -> float:
	var player := get_tree().get_first_node_in_group("player")
	if player and player.has_node("Nen"):
		return (player.get_node("Nen") as NenController).flow.gyo_strength
	return 0.0


func _update_bar(delta: float) -> void:
	_shown_health = lerpf(_shown_health, health, 1.0 - exp(-3.0 * delta))
	_health_flash = maxf(0.0, _health_flash - delta * 1.5)
	var damaged := health < max_health - 0.5 or _shown_health < max_health - 0.5
	var a: float = _bar_material.get_shader_parameter("alpha")
	a = move_toward(a, 1.0 if damaged else 0.0, delta * (4.0 if damaged else 1.0))
	_bar_material.set_shader_parameter("alpha", a)
	_bar_material.set_shader_parameter("fill", health / max_health)
	_bar_material.set_shader_parameter("trail", _shown_health / max_health)
	_bar.visible = a > 0.01


func _build() -> void:
	var wood := _mat("wood", Color(0.50, 0.34, 0.2), 0.75)
	var cloth := _mat("cloth", Color(0.80, 0.76, 0.67), 0.95)
	var rope := _mat("rope", Color(0.40, 0.31, 0.21), 0.9)
	var iron := _mat("iron", Color(0.15, 0.15, 0.17), 0.45, 0.75)
	var steel := _mat("steel", Color(0.62, 0.62, 0.64), 0.3, 0.9)

	# Heavy base: a stepped iron disc with bolt heads, static.
	var base := StaticBody3D.new()
	base.name = "Base"
	add_child(base)
	_part(base, _cyl(0.42, 0.42, 0.07), iron, Vector3(0, 0.035, 0))
	_part(base, _cyl(0.24, 0.3, 0.05), iron, Vector3(0, 0.095, 0))
	for i in 6:
		var a := TAU * i / 6.0
		_part(base, _cyl(0.022, 0.022, 0.025), steel, Vector3(cos(a) * 0.35, 0.08, sin(a) * 0.35))
	# The collider rises past the coil so nobody steps up onto the base.
	var base_shape := CylinderShape3D.new()
	base_shape.radius = 0.42
	base_shape.height = 0.5
	_shape(base, base_shape, Vector3(0, 0.25, 0), -1)

	# The coil, redrawn as the body rocks.
	_spring_mesh = ImmediateMesh.new()
	var spring := MeshInstance3D.new()
	spring.mesh = _spring_mesh
	spring.material_override = steel
	add_child(spring)

	# Upper body: everything above the coil moves as one.
	_body = AnimatableBody3D.new()
	_body.name = "Body"
	_body.sync_to_physics = false
	_body.position = Vector3(0, PIVOT_Y, 0)
	add_child(_body)
	var y0 := -PIVOT_Y

	# Hip block and the padded legs hanging either side of the coil.
	_part(_body, _box(Vector3(0.34, 0.12, 0.2)), wood, Vector3(0, y0 + 0.49, 0), R.TORSO)
	for side in 2:
		var out := 1.0 if side == 0 else -1.0
		var region: int = R.LEFT_LEG if side == 0 else R.RIGHT_LEG
		var leg_xf := Transform3D(Basis(Vector3.BACK, 0.07 * out), Vector3(0.145 * out, y0 + 0.36, 0))
		_part_xf(_body, _capsule(0.07, 0.42), cloth, leg_xf, region)
		_part_xf(_body, _cyl(0.074, 0.074, 0.025), rope, leg_xf.translated_local(Vector3(0, 0.08, 0)))
		_part_xf(_body, _cyl(0.074, 0.074, 0.025), rope, leg_xf.translated_local(Vector3(0, -0.1, 0)))
		var leg_shape := CapsuleShape3D.new()
		leg_shape.radius = 0.075
		leg_shape.height = 0.42
		_shape_xf(_body, leg_shape, leg_xf, region)

	# Post and torso: canvas stuffed around the post, bound with rope.
	_part(_body, _cyl(0.045, 0.045, 0.42), wood, Vector3(0, y0 + 0.75, 0))
	var torso_xf := Transform3D(Basis.IDENTITY.scaled(Vector3(1, 1, 0.74)), Vector3(0, y0 + 1.15, 0))
	_part_xf(_body, _cyl(0.2, 0.16, 0.5), cloth, torso_xf, R.TORSO)
	for band_y in [0.99, 1.27]:
		var r: float = lerpf(0.16, 0.2, (band_y - 0.9) / 0.5) + 0.006
		_part_xf(_body, _cyl(r, r, 0.03), rope, Transform3D(torso_xf.basis, Vector3(0, y0 + band_y, 0)))
	var torso_shape := BoxShape3D.new()
	torso_shape.size = Vector3(0.38, 0.5, 0.28)
	_shape(_body, torso_shape, Vector3(0, y0 + 1.15, 0), R.TORSO)
	_part(_body, _box(Vector3(0.62, 0.07, 0.09)), wood, Vector3(0, y0 + 1.375, 0))

	# Arms: padded, angled forward like a loose guard, on pegs at the yoke ends.
	for side in 2:
		var out := 1.0 if side == 0 else -1.0
		var region: int = R.LEFT_ARM if side == 0 else R.RIGHT_ARM
		var pivot := Node3D.new()
		pivot.position = Vector3(0.31 * out, y0 + 1.37, 0)
		_body.add_child(pivot)
		_arm_pivots.append(pivot)
		_part(pivot, _sphere(0.05), wood, Vector3.ZERO)
		var dir := Vector3(0.14 * out, -0.78, 0.6).normalized()
		var arm_basis := _basis_along(dir)
		var arm_xf := Transform3D(arm_basis, dir * 0.27)
		_part_xf(pivot, _capsule(0.06, 0.5), cloth, arm_xf, region)
		_part_xf(pivot, _cyl(0.064, 0.064, 0.025), rope, arm_xf.translated_local(Vector3(0, -0.12, 0)))
		var arm_shape := CapsuleShape3D.new()
		arm_shape.radius = 0.065
		arm_shape.height = 0.5
		_shape_xf(_body, arm_shape, Transform3D(arm_basis, pivot.position + dir * 0.27), region)

	# Neck peg and the canvas head with a rope band and a stitched seam.
	_part(_body, _cyl(0.04, 0.045, 0.1), wood, Vector3(0, y0 + 1.44, 0))
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0, y0 + 1.45, 0)
	_body.add_child(_head_pivot)
	var head_xf := Transform3D(Basis.IDENTITY.scaled(Vector3(1, 1.15, 1)), Vector3(0, 0.12, 0))
	_part_xf(_head_pivot, _sphere(0.11), cloth, head_xf, R.HEAD)
	_part(_head_pivot, _cyl(0.108, 0.108, 0.022), rope, Vector3(0, 0.15, 0))
	_part(_head_pivot, _box(Vector3(0.012, 0.2, 0.012)), rope, Vector3(0, 0.12, 0.104))
	var head_shape := SphereShape3D.new()
	head_shape.radius = 0.125
	_shape(_body, head_shape, Vector3(0, y0 + 1.57, 0), R.HEAD)

	_build_wisps()
	_build_bar()
	_build_ghost()
	_draw_spring()


## Which body part a builder parent is: 0 body, 1 head, 2/3 left/right arm.
func _ghost_slot(parent: Node3D) -> int:
	if parent == _head_pivot:
		return 1
	var arm := _arm_pivots.find(parent)
	return 2 + arm if arm >= 0 else 0


## A translucent copy of the padded figure, posed in the coming guard.
func _build_ghost() -> void:
	_ghost = Node3D.new()
	_ghost.position = Vector3(0, PIVOT_Y, 0)
	_ghost.visible = false
	add_child(_ghost)
	_ghost_head = Node3D.new()
	_ghost_head.position = _head_pivot.position
	_ghost.add_child(_ghost_head)
	for pivot in _arm_pivots:
		var ghost_arm := Node3D.new()
		ghost_arm.position = pivot.position
		_ghost.add_child(ghost_arm)
		_ghost_arms.append(ghost_arm)
	var shader: Shader = load(FORESIGHT_GHOST_SHADER)
	for region: int in GUARDABLE:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("tint", foresight_tint)
		mat.set_shader_parameter("seed", float(region) * 2.3)
		_ghost_materials[region] = mat
	var parents: Array[Node3D] = [_ghost, _ghost_head, _ghost_arms[0], _ghost_arms[1]]
	for part: Array in _ghost_parts:
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.transform = part[1]
		mi.material_override = _ghost_materials[part[2]]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parents[part[3]].add_child(mi)
	_ghost_parts.clear()
	_ghost_wisps = _make_wisps(foresight_tint)
	_ghost.add_child(_ghost_wisps)
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.2, Color(1, 1, 1, 0.55))
	gradient.add_point(0.5, Color(1, 1, 1, 0.12))
	var soft := GradientTexture2D.new()
	soft.gradient = gradient
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	_ghost_glow_material = StandardMaterial3D.new()
	_ghost_glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_glow_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ghost_glow_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_ghost_glow_material.albedo_texture = soft
	_ghost_glow_material.no_depth_test = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.8
	_ghost_glow = MeshInstance3D.new()
	_ghost_glow.mesh = quad
	_ghost_glow.material_override = _ghost_glow_material
	_ghost_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.add_child(_ghost_glow)


func _build_wisps() -> void:
	_focus_wisps = _make_wisps(Color(0.95, 0.97, 1.0))
	_body.add_child(_focus_wisps)


## Wisps rising off one region (a revealed guard, a foreseen one), tinted.
func _make_wisps(tint: Color) -> GPUParticles3D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.16
	process.direction = Vector3.UP
	process.spread = 25.0
	process.initial_velocity_min = 0.1
	process.initial_velocity_max = 0.3
	process.gravity = Vector3(0, 0.6, 0)
	process.damping_min = 0.5
	process.damping_max = 1.0
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.add_point(0.25, Color(tint, 0.35))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0.0))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	process.color_ramp = fade_tex
	process.scale_min = 0.6
	process.scale_max = 1.4
	var wisps := GPUParticles3D.new()
	wisps.amount = 28
	wisps.lifetime = 1.2
	wisps.local_coords = false
	wisps.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.16
	quad.material = mat
	wisps.draw_pass_1 = quad
	wisps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wisps.emitting = false
	return wisps


func _build_bar() -> void:
	var shader := Shader.new()
	shader.code = BAR_SHADER
	_bar_material = ShaderMaterial.new()
	_bar_material.shader = shader
	_bar_material.set_shader_parameter("alpha", 0.0)
	_bar_material.render_priority = 5
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.045)
	_bar = MeshInstance3D.new()
	_bar.mesh = quad
	_bar.material_override = _bar_material
	_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar.position = Vector3(0, 1.95, 0)
	_bar.visible = false
	add_child(_bar)


## Helix tube from the base to the hip block, bent along the body's tilt.
func _draw_spring() -> void:
	_spring_drawn_tilt = _tilt
	const TURNS := 6.0
	const PER_TURN := 18
	const SIDES := 6
	const COIL_R := 0.068
	const WIRE_R := 0.011
	var length := 0.43 - PIVOT_Y
	var top := Basis.IDENTITY
	if _tilt.length_squared() > 1e-10:
		top = Basis(_tilt.normalized(), _tilt.length())
	var top_q := top.get_rotation_quaternion()
	var count := int(TURNS * PER_TURN) + 1
	var points := PackedVector3Array()
	var centers := PackedVector3Array()
	for i in count:
		var s := float(i) / (count - 1)
		var q := Quaternion.IDENTITY.slerp(top_q, s)
		# Quadratic curve: leaves the base vertically, arrives along the body axis.
		var p1 := Vector3(0, length * 0.5, 0)
		var p2 := top * Vector3(0, length, 0)
		var center := p1 * 2.0 * s * (1.0 - s) + p2 * s * s
		var phi := s * TURNS * TAU
		centers.append(center + Vector3(0, PIVOT_Y, 0))
		points.append(center + Vector3(0, PIVOT_Y, 0) + Basis(q) * Vector3(cos(phi), 0, sin(phi)) * COIL_R)
	_spring_mesh.clear_surfaces()
	_spring_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# (Perf: rings flattened to ring * SIDES + side, and each quad's six corners
	# written out directly: no arrays built per corner. Same triangles.)
	var cos_a: Array[float] = []
	var sin_a: Array[float] = []
	for k in SIDES:
		var a := TAU * k / SIDES
		cos_a.append(cos(a))
		sin_a.append(sin(a))
	var rings := PackedVector3Array()
	rings.resize(count * SIDES)
	var normals := PackedVector3Array()
	normals.resize(count * SIDES)
	for i in count:
		var tangent := (points[mini(i + 1, count - 1)] - points[maxi(i - 1, 0)]).normalized()
		var radial := (points[i] - centers[i]).normalized()
		var n := (radial - tangent * radial.dot(tangent)).normalized()
		var b := tangent.cross(n)
		for k in SIDES:
			var dir := n * cos_a[k] + b * sin_a[k]
			rings[i * SIDES + k] = points[i] + dir * WIRE_R
			normals[i * SIDES + k] = dir
	for i in count - 1:
		var r0 := i * SIDES
		var r1 := r0 + SIDES
		for k in SIDES:
			var k2 := (k + 1) % SIDES
			_spring_mesh.surface_set_normal(normals[r0 + k])
			_spring_mesh.surface_add_vertex(rings[r0 + k])
			_spring_mesh.surface_set_normal(normals[r1 + k])
			_spring_mesh.surface_add_vertex(rings[r1 + k])
			_spring_mesh.surface_set_normal(normals[r1 + k2])
			_spring_mesh.surface_add_vertex(rings[r1 + k2])
			_spring_mesh.surface_set_normal(normals[r0 + k])
			_spring_mesh.surface_add_vertex(rings[r0 + k])
			_spring_mesh.surface_set_normal(normals[r1 + k2])
			_spring_mesh.surface_add_vertex(rings[r1 + k2])
			_spring_mesh.surface_set_normal(normals[r0 + k2])
			_spring_mesh.surface_add_vertex(rings[r0 + k2])
	_spring_mesh.surface_end()


# --- Building helpers -----------------------------------------------------------

func _part(parent: Node3D, mesh: Mesh, material: Material, pos: Vector3, region: int = -1) -> MeshInstance3D:
	return _part_xf(parent, mesh, material, Transform3D(Basis.IDENTITY, pos), region)


## A visible piece; with a region it also gets the Ten shroud shells.
func _part_xf(parent: Node3D, mesh: Mesh, material: Material, xf: Transform3D, region: int = -1) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.transform = xf
	parent.add_child(mi)
	if region >= 0:
		_ghost_parts.append([mesh, xf, region, _ghost_slot(parent)])
		if not _shroud_materials.has(region):
			_shroud_materials[region] = [_shroud_material(0.025, region), _shroud_material(0.06, region + 10)]
		for mat: ShaderMaterial in _shroud_materials[region]:
			var shell := MeshInstance3D.new()
			shell.mesh = mesh
			shell.material_override = mat
			shell.transform = xf
			shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(shell)
	return mi


func _shape(body: CollisionObject3D, shape: Shape3D, pos: Vector3, region: int) -> void:
	_shape_xf(body, shape, Transform3D(Basis.IDENTITY, pos), region)


func _shape_xf(body: CollisionObject3D, shape: Shape3D, xf: Transform3D, region: int) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = xf
	if region >= 0:
		cs.set_meta("region", region)
	body.add_child(cs)


func _shroud_material(push: float, seed: int) -> ShaderMaterial:
	if not _materials.has("shroud_shader"):
		var shader := Shader.new()
		shader.code = SHROUD_SHADER
		_materials["shroud_shader"] = shader
	var mat := ShaderMaterial.new()
	mat.shader = _materials["shroud_shader"]
	mat.set_shader_parameter("push", push)
	mat.set_shader_parameter("seed", float(seed) * 3.7 + _rng.randf() * 10.0)
	return mat


func _mat(key: String, color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = roughness
		m.metallic = metallic
		_materials[key] = m
	return _materials[key]


func _basis_along(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var x := Vector3.FORWARD.cross(y) if absf(y.z) < 0.95 else Vector3.RIGHT
	x = x.normalized()
	return Basis(x, y, x.cross(y)).orthonormalized()


func _cyl(top: float, bottom: float, height: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = 24
	return m


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	return m


func _sphere(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m
