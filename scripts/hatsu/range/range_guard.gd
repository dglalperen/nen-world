class_name HatsuRangeGuard
extends TrainingDummy
## The Hatsu range's guarding target: a training dummy that keeps both arms
## up in a cross guard with Ryu held in the forearms, and turns on its base to
## keep facing the player. It shows what a Hatsu does to a guard: a blow that
## meets the front of it is blocked (BLOCK_FACTOR of the damage, through the
## forearms' density) and wears the guard (GuardState, the same rules every
## fighter's guard follows: wear divided by the guard's aura density); worn
## to nothing it breaks, the arms drop and the Ryu scatters for
## GuardState.BROKEN_TIME, and every blow lands clean until it is raised again.
## Blows from the side or behind, and low ones, go round the guard.
##
## A slim bar over its head is the guard meter (white, flashing warm as it
## breaks). Gyo shows the Ryu in the forearms like any dummy's.
## No sparring prompt and no Ryu shifting habit: it only guards.

## Share of the aura held in each forearm.
const GUARD_RYU := 0.3
## Radians per second it turns on its base to face the player.
const TURN_RATE := 2.0
## Facing within this (dot of its front and the blow's reverse) is "in front".
const FRONT := 0.3
const GUARD_BAR_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled;
uniform float fill = 1.0;
uniform float alpha = 1.0;
uniform float broken = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float edge = step(UV.x, 0.015) + step(0.985, UV.x) + step(UV.y, 0.18) + step(0.82, UV.y);
	vec3 c = vec3(0.12);
	float a = 0.45;
	if (UV.x < fill) { c = mix(vec3(0.82, 0.9, 1.0), vec3(1.0, 0.62, 0.45), broken); a = 0.9; }
	c = mix(c, vec3(0.02), clamp(edge, 0.0, 1.0));
	ALBEDO = c;
	ALPHA = alpha * a;
}
"""

var guard := GuardState.new()
var _clock := 0.0
var _guard_bar: MeshInstance3D
var _guard_mat: ShaderMaterial
var _shown_meter := 1.0
var _break_glow := 0.0


func _ready() -> void:
	super()
	_raise()
	_build_guard_bar()


## Arms up, Ryu into both forearms; no parry window (a post doesn't time it).
func _raise() -> void:
	guard.set_guarding(true, _clock)
	guard.raised_at = -INF
	guarded_region = R.LEFT_ARM
	flow.set_ryu_split({R.LEFT_ARM: GUARD_RYU, R.RIGHT_ARM: GUARD_RYU})
	_arm_raise = [1.6, 1.6]
	_rest_tilt = Vector3(0.04, 0, 0)
	_rest_twist = 0.0


## Replaces the dummy's Ryu-shifting habit: it holds the guard instead.
func _step_habit(delta: float) -> void:
	_clock += delta
	if is_down:
		return
	if guard.is_broken(_clock):
		if guarded_region >= 0:
			guarded_region = -1
			flow.clear_ryu()
			_arm_raise = [0.0, 0.0]
			_rest_tilt = Vector3(-0.09, 0, 0)
	elif not guard.guarding or guarded_region < 0:
		_raise()
	guard.step(delta, _clock)
	_face_player(delta)


func _face_player(delta: float) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null:
		return
	var to := player.global_position - global_position
	if Vector2(to.x, to.z).length() < 0.3:
		return
	var want := atan2(to.x, to.z)
	rotation.y = rotate_toward(rotation.y, want, TURN_RATE * delta)


## A blow that meets the front of the raised guard is blocked or breaks it.
func take_strike(strike: Strike) -> DamageModel.Result:
	var region := region_of(strike.collider, strike.shape)
	var low := region == R.LEFT_LEG or region == R.RIGHT_LEG
	var front := global_basis.z.dot(-strike.direction) > FRONT
	var outcome := GuardState.Outcome.HIT
	if front and not low and not is_down:
		outcome = guard.resolve(strike.guard_wear, _clock, flow.density(R.LEFT_ARM), strike.unblockable) as GuardState.Outcome
		if outcome == GuardState.Outcome.PARRY:
			outcome = GuardState.Outcome.BLOCK
	if outcome == GuardState.Outcome.BLOCK:
		return _blocked(strike)
	if outcome == GuardState.Outcome.BREAK:
		var scene := get_tree().current_scene
		if scene:
			FeelFx.guard_shatter(scene, strike.point)
		NenSfx.play(&"guard_break", strike.point, 0.0)
		_break_glow = 1.0
		if strike.caption == "":
			strike.caption = "GUARD BROKEN"
		else:
			strike.caption = "%s · GUARD BROKEN" % strike.caption
	var result := super(strike)
	result.outcome = outcome
	return result


## Caught on the forearms: half the force, through the guard's density.
func _blocked(strike: Strike) -> DamageModel.Result:
	var fx := NenEffects.find(self)
	var density := flow.density(R.LEFT_ARM)
	var result := DamageModel.resolve(strike.base_damage, strike.attacker_density, density * (fx.defence_scale() if fx else 1.0),
		strike.strength, true)
	result.region = R.LEFT_ARM
	result.outcome = GuardState.Outcome.BLOCK
	last_result = result
	if fx:
		fx.notify_struck(strike)
	health = maxf(1.0, health - result.damage)
	_regen_wait = regen_delay
	_health_flash = 1.0
	_flare[R.LEFT_ARM] = 1.0
	_flare[R.RIGHT_ARM] = 1.0
	super.apply_impulse(strike.point, strike.direction * strike.impulse * 0.35, R.LEFT_ARM)
	var scene := get_tree().current_scene
	if scene:
		FeelFx.guard_sparks(scene, strike.point, -strike.direction, density)
		DamageNumber.spawn(scene, strike.point, result, "BLOCKED")
	NenSfx.play(&"hit_blocked", strike.point, -2.0)
	hit_taken.emit(result)
	return result


func _process(delta: float) -> void:
	super(delta)
	_shown_meter = lerpf(_shown_meter, guard.meter, 1.0 - exp(-10.0 * delta))
	_break_glow = maxf(0.0, _break_glow - delta * 0.8)
	if _guard_mat:
		var broken := guard.is_broken(_clock)
		_guard_mat.set_shader_parameter("fill", 0.0 if broken else _shown_meter)
		_guard_mat.set_shader_parameter("broken", maxf(_break_glow, 1.0 if broken else 0.0))
		_guard_mat.set_shader_parameter("alpha", 0.95 if guard.meter < 0.995 or broken else 0.55)


func _build_guard_bar() -> void:
	var shader := Shader.new()
	shader.code = GUARD_BAR_SHADER
	_guard_mat = ShaderMaterial.new()
	_guard_mat.shader = shader
	_guard_mat.render_priority = 5
	var quad := QuadMesh.new()
	quad.size = Vector2(0.42, 0.035)
	_guard_bar = MeshInstance3D.new()
	_guard_bar.name = "GuardBar"
	_guard_bar.mesh = quad
	_guard_bar.material_override = _guard_mat
	_guard_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_guard_bar.position = Vector3(0, 2.04, 0)
	add_child(_guard_bar)


## No sparring: it only guards.
func _update_spar_prompt() -> void:
	pass


func _unhandled_input(_event: InputEvent) -> void:
	pass
