class_name AuraShot
extends Node3D
## One ball of emitted aura, from the first wisp gathering between the palms to
## the smoke it leaves where it lands.
##
## HELD: the technique moves it to the palms every frame and feeds it charge.
## Wisps of aura stream inward from around the hands, the ball swells and
## churns faster as it fills, and a soft light grows on the body.
## FLYING: thrown along the aim, it moves as a swept sphere (it cannot tunnel
## through a thin target). Away from the body it frays: the core shrinks and
## dims, the haze loosens and a smoke trail streams behind it. Its density
## follows AuraShotModel.retention over the distance flown.
## ARMED (a mine): it struck a surface and stuck there, small and breathing,
## until something comes close or the technique sets it off (detonate()).
## SPENT: it hit something or came apart; the trail drifts off, then the node
## frees itself.
##
## A design's form tunes it before fire(): density and reach scales, a
## seeker's turn toward the nearest target and its life counted in seconds
## rather than metres, a mine's blast.
##
## Composed carriers (shot, seeker, mine) set `deliver`: the ball then deals
## nothing itself and emits `reached` for whatever it reaches (the move's
## effects do the rest); with `stick` (an adhesive aura) it clings to what it
## hits for a moment, and on a bare surface it stays as a small sticky trap.
##
## Lives in the scene, not under the player, so it keeps flying while the
## player moves. Interpolation is off and it moves in _process: it follows
## rendered bone positions while held and stays smooth at any frame rate.

signal landed(result: DamageModel.Result)
## A mine went off (its blast already dealt).
signal detonated
## `deliver` only: the ball (or a mine's blast) reached `target` (a strike
## target or a loose rigid body). `strength` 0..1 is what arrived.
signal reached(target: Node3D, point: Vector3, normal: Vector3, direction: Vector3, strength: float,
		collider: Object, shape: int)

enum Phase { HELD, FLYING, SPENT, ARMED, STUCK }

const ORB_SHADER := preload("res://shaders/hatsu_emission_orb.gdshader")
const GLOW_SHADER := preload("res://shaders/glow_point.gdshader")
const TRAIL_SHADER := preload("res://shaders/hatsu_emission_trail.gdshader")
## Seconds a point of the smoke stream lives.
const TRAIL_LIFE := 0.34
## Emission's accent: white aura with the faintest cool cast (the house
## look of a ball nobody coloured; see `tint`).
const TINT := Color(0.86, 0.94, 1.0)
## The haze shell's size relative to the core.
const HAZE_SCALE := 1.55
## How far the ball stretches along its flight at full speed.
const FLIGHT_STRETCH := 0.45
## Seconds the trail lingers after the ball is gone.
const LINGER := 1.0
## Fraction of the radius used for the collision sphere (the haze is soft).
const HIT_RADIUS_SHARE := 0.75
const MAX_QUERY_RESULTS := 8

var phase := Phase.HELD
## The ball's colour (HatsuTint). Left AUTO, it takes its shooter's Hatsu
## colour when it enters the tree (the classic Aura Shot: the design's colour,
## else Emission's bright shade); a composed carrier sets aura_tint() after
## create(). The inner core burns near white, the haze shell, glow, inflow
## and trail carry the colour, the light and loose smoke are paler.
var tint := HatsuTint.AUTO:
	set(value):
		tint = value
		if is_node_ready():
			_apply_tint()
var charge := 0.0
var power := 1.0
var shooter: Node3D
## Bodies the ball passes through and never sets off or strikes, besides the
## shooter (a host's other players, a watcher kept out of a bout). Set any
## time; a shooter with `hatsu_exclude_rids() -> Array[RID]` adds its own at
## creation (AuraShot.create).
var exclude: Array[RID] = []:
	set(value):
		exclude = value
		if _query:
			_query.exclude = _excluded()
## Distance flown so far (m).
var travelled := 0.0

var _direction := Vector3.FORWARD
var _speed := 0.0
var _launch_charge := 0.0
var _shown_radius := 0.0
var _age := 0.0
var _spent_age := 0.0
var _fade := 1.0
var _core: MeshInstance3D
var _haze: MeshInstance3D
var _glow: MeshInstance3D
var _core_mat: ShaderMaterial
var _haze_mat: ShaderMaterial
var _glow_mat: ShaderMaterial
var _inflow: GPUParticles3D
var _inflow_mat: ParticleProcessMaterial
var _smoke: GPUParticles3D
var _smoke_mat: ParticleProcessMaterial
var _light: OmniLight3D
## 0..1 how much of it an onlooker sees (In, a mist property): its shells,
## smoke and trail write their own alpha, so instance transparency alone
## would not fade them.
var visibility := 1.0
var _trail: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _trail_points := PackedVector3Array()
var _trail_times := PackedFloat32Array()
var _query: PhysicsShapeQueryParameters3D
var _sphere: SphereShape3D

## Tuning, set before fire() (1 and off for the plain shot).
## Density and knock-back, distance before it frays, flight speed.
var density_scale := 1.0
var reach_scale := 1.0
var speed_scale := 1.0
## Seeker: turn rate (rad/s) toward the nearest target in front, and seconds
## for its density to halve (0 = it frays with distance, as a shot).
var seek_rate := 0.0
var half_life := 0.0
## Mine: sticks to the first surface it meets and arms instead of bursting.
var mine := false
var blast_radius := 2.6
var blast_damage := 10.5
var mine_life := 30.0
## Share of the blast radius that sets an armed mine off.
var trigger_share := TRIGGER_SHARE
## Name on the strike's damage caption.
var caption := "AURA SHOT"
## Composed: emit `reached` instead of striking (see the class notes).
var deliver := false
## Composed, adhesive: cling to what it hits; arm as a small trap on a surface.
var stick := false
## Seconds a sticking ball clings to what it hit.
const CLING_TIME := 2.4
var _stuck_to: Node3D
var _stuck_offset := Vector3.ZERO
var _stuck_time := 0.0
var _flight_time := 0.0
var _seek_target: Node3D
var _seek_scan := 0.0
var _armed_time := 0.0
var _armed_normal := Vector3.UP
var _near := 0.0

## Seconds after landing before a mine can be set off by something near it,
## and the share of its blast radius that sets it off.
const ARM_DELAY := 0.6
const TRIGGER_SHARE := 0.55
## How far (m) and how wide (degrees off the flight) a seeker looks.
const SEEK_RANGE := 26.0
const SEEK_CONE := 75.0


## Creates a held ball in `parent` (the current scene) for `player`.
static func create(parent: Node, player: Node3D, power_: float) -> AuraShot:
	var shot := AuraShot.new()
	shot.shooter = player
	shot.power = power_
	if player and player.has_method(&"hatsu_exclude_rids"):
		var extra: Array = player.call(&"hatsu_exclude_rids")
		for rid: Variant in extra:
			if rid is RID:
				shot.exclude.append(rid)
	parent.add_child(shot)
	return shot


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var noise := _shared_noise()
	_core_mat = _orb_material(noise, 0.0)
	_haze_mat = _orb_material(noise, 1.0)
	_core = _sphere_mesh(_core_mat, 0)
	_haze = _sphere_mesh(_haze_mat, 1)

	_glow_mat = ShaderMaterial.new()
	_glow_mat.shader = GLOW_SHADER
	_glow_mat.set_shader_parameter("color", TINT)
	_glow_mat.set_shader_parameter("noise_tex", noise)
	_glow_mat.set_shader_parameter("energy", 2.2)
	_glow_mat.set_shader_parameter("core", 0.16)
	_glow_mat.set_shader_parameter("halo", 0.4)
	_glow_mat.set_shader_parameter("roil", 0.5)
	_glow_mat.render_priority = 3
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.0
	_glow = MeshInstance3D.new()
	_glow.mesh = quad
	_glow.material_override = _glow_mat
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glow)

	_build_inflow()
	_build_smoke()
	_build_trail(noise)

	_light = OmniLight3D.new()
	_light.light_color = TINT
	_light.omni_range = 2.5
	_light.omni_attenuation = 1.4
	_light.light_energy = 0.0
	add_child(_light)

	_sphere = SphereShape3D.new()
	_query = PhysicsShapeQueryParameters3D.new()
	_query.shape = _sphere
	_query.exclude = _excluded()
	_apply_size(0.0)
	if tint.a <= 0.0:
		tint = HatsuTint.of_user(shooter) if shooter else TINT
	_apply_tint()


## Every colour of the ball from `tint` (HatsuTint's core / haze for the
## inner core and the soft smoke).
func _apply_tint() -> void:
	var c := Color(tint.r, tint.g, tint.b) if tint.a > 0.0 else TINT
	if _core_mat == null:
		return
	_core_mat.set_shader_parameter("color", HatsuTint.core(c))
	_haze_mat.set_shader_parameter("color", c)
	_glow_mat.set_shader_parameter("color", c)
	_light.light_color = HatsuTint.haze(c)
	_inflow_mat.color = Color(c, _inflow_mat.color.a)
	_smoke_mat.color = Color(HatsuTint.haze(c), _smoke_mat.color.a)
	(_trail.material_override as ShaderMaterial).set_shader_parameter("color", c)


## The ball's colour as a Color (the house white while unset).
func shown_tint() -> Color:
	return Color(tint.r, tint.g, tint.b) if tint.a > 0.0 else TINT


## Held: called every frame by the technique with the palms' point and charge.
func hold_at(point: Vector3, charge_: float) -> void:
	if phase != Phase.HELD:
		return
	global_position = point
	charge = charge_


## Throws the ball along `direction`. Its density is fixed at this charge.
func fire(direction: Vector3) -> void:
	if phase != Phase.HELD:
		return
	phase = Phase.FLYING
	_direction = direction.normalized()
	_launch_charge = charge
	_speed = AuraShotModel.speed(charge) * speed_scale
	_inflow.emitting = false
	# Loose puffs torn off the ball around the ribbon trail: scattered over the
	# ball's volume and thrown every way, so they don't line up frame by frame.
	_smoke_mat.emission_sphere_radius = AuraShotModel.radius(charge)
	_smoke_mat.spread = 180.0
	_smoke_mat.initial_velocity_min = 0.4
	_smoke_mat.initial_velocity_max = 1.4
	_smoke_mat.gravity = Vector3(0, 0.6, 0)
	_smoke_mat.color = Color(HatsuTint.haze(shown_tint()), 0.28)
	_smoke.lifetime = 0.6


## Falls apart where it is: a puff of smoke, no blow (released too early,
## cancelled, or flown out of range).
func dissipate() -> void:
	if phase == Phase.SPENT:
		return
	AuraShotBurst.spawn(get_parent(), global_position, -_direction, maxf(_shown_radius, 0.05),
		AuraShotBurst.Kind.FIZZLE, 0.4 * _fade, shown_tint())
	NenSfx.play(&"shot_fizzle", global_position, NenSfx.strength_db(_fade, 8.0))
	_spend()


## Removes it at once, effects and all (the technique was deselected).
func discard() -> void:
	queue_free()


func _process(delta: float) -> void:
	_age += delta
	match phase:
		Phase.HELD:
			_apply_size(delta)
			_light.light_energy = 0.3 + 1.4 * charge
		Phase.FLYING:
			_fly(delta)
		Phase.ARMED:
			_step_armed(delta)
		Phase.STUCK:
			_step_stuck(delta)
		Phase.SPENT:
			_spent_age += delta
			if _spent_age > LINGER:
				queue_free()
	_update_trail()


func _fly(delta: float) -> void:
	_flight_time += delta
	if seek_rate > 0.0:
		_steer(delta)
	var step := _direction * _speed * delta
	var hit := _sweep(step)
	if hit.is_empty():
		global_position += step
		travelled += step.length()
	else:
		global_position = hit.position
		travelled += step.length() * float(hit.fraction)
	_fade = _retention()
	_apply_size(delta)
	_light.light_energy = (0.4 + 1.4 * _launch_charge) * _fade
	if not hit.is_empty():
		_impact(hit)
	elif _fade <= AuraShotModel.FIZZLE_BELOW:
		dissipate()


## Sphere sweep over this frame's motion. Returns {} or {position, fraction,
## point, normal, collider, shape} for the first contact.
func _sweep(motion: Vector3) -> Dictionary:
	_sphere.radius = maxf(_shown_radius * HIT_RADIUS_SHARE, 0.03)
	_query.transform = Transform3D(Basis.IDENTITY, global_position)
	_query.motion = motion
	var space := get_world_3d().direct_space_state
	var fractions := space.cast_motion(_query)
	if fractions.is_empty() or fractions[1] >= 1.0:
		return {}
	var at := global_position + motion * fractions[1]
	_query.transform = Transform3D(Basis.IDENTITY, at)
	_query.motion = Vector3.ZERO
	var info := space.get_rest_info(_query)
	var result := {"position": global_position + motion * fractions[0], "fraction": fractions[0]}
	if info.is_empty():
		# Grazing contact: find what we overlap instead.
		var hits := space.intersect_shape(_query, MAX_QUERY_RESULTS)
		if hits.is_empty():
			return {}
		result.point = at + _direction * _sphere.radius
		result.normal = -_direction
		result.collider = hits[0].collider
		result.shape = hits[0].shape
	else:
		result.point = info.point
		result.normal = info.normal
		result.collider = instance_from_id(info.collider_id)
		result.shape = info.shape
	return result


func _impact(hit: Dictionary) -> void:
	var point: Vector3 = hit.point
	var normal: Vector3 = hit.normal
	var collider: Object = hit.collider
	var target := _find_target(collider)
	var rigid := collider as RigidBody3D
	if mine:
		if target == null and rigid == null:
			_arm(point, normal)
		else:
			detonate()
		return
	if deliver:
		_deliver_impact(hit, target as Node3D, rigid)
		return
	var density := AuraShotModel.launch_density(_launch_charge, power) * _fade * density_scale
	var impulse := AuraShotModel.impulse_at(_launch_charge, power, 0.0) * _fade * density_scale
	var size := clampf(_shown_radius / AuraShotModel.RADIUS_MAX, 0.3, 1.0)
	var result: DamageModel.Result = null
	if target:
		var strike := Strike.new()
		strike.attacker = shooter
		strike.base_damage = AuraShotModel.BASE_DAMAGE
		strike.attacker_density = density
		strike.strength = 1.0 # Aura alone: no muscle behind a shot.
		strike.impulse = impulse
		strike.direction = _direction
		strike.point = point
		strike.collider = collider
		strike.shape = hit.shape
		strike.caption = caption
		result = target.take_strike(strike)
		if shooter and shooter.get(&"combat") != null:
			shooter.combat.struck.emit(target, result)
			shooter.combat.hit_stop(lerpf(0.035, 0.075, size))
		AuraShotBurst.spawn(get_parent(), point, normal, size, AuraShotBurst.Kind.TARGET, _fade, shown_tint())
	elif rigid:
		rigid.apply_impulse(_direction * impulse, point - rigid.global_position)
		if shooter and shooter.get(&"combat") != null:
			shooter.combat.struck.emit(rigid, null)
		AuraShotBurst.spawn(get_parent(), point, normal, size, AuraShotBurst.Kind.TARGET, _fade, shown_tint())
	else:
		AuraShotBurst.spawn(get_parent(), point, normal, size, AuraShotBurst.Kind.SURFACE, _fade, shown_tint())
	_camera_feedback(point, size)
	NenSfx.shot_landed(point, size * _fade, target != null or rigid != null)
	landed.emit(result)
	_spend()


## Composed: the ball arrived. It reaches what it hit (or clings to it, or
## stays stuck on a bare surface as a small trap) and spends itself.
func _deliver_impact(hit: Dictionary, target: Node3D, rigid: RigidBody3D) -> void:
	var point: Vector3 = hit.point
	var normal: Vector3 = hit.normal
	var who: Node3D = target if target else rigid
	var size := clampf(_shown_radius / AuraShotModel.RADIUS_MAX, 0.3, 1.0)
	if who == null and stick:
		mine = true
		blast_radius = 1.4
		_arm(point, normal)
		return
	if who:
		AuraShotBurst.spawn(get_parent(), point, normal, size * (0.6 if stick else 1.0), AuraShotBurst.Kind.TARGET, _fade, shown_tint())
		if shooter and shooter.get(&"combat") != null:
			shooter.combat.hit_stop(lerpf(0.035, 0.075, size))
	else:
		AuraShotBurst.spawn(get_parent(), point, normal, size, AuraShotBurst.Kind.SURFACE, _fade, shown_tint())
	_camera_feedback(point, size)
	NenSfx.shot_landed(point, size * _fade, who != null)
	if who:
		reached.emit(who, point, normal, _direction, _fade, hit.collider, hit.shape)
	landed.emit(null)
	if who and stick and is_instance_valid(who):
		# Adhesive: it splats onto them and clings, then frays away.
		phase = Phase.STUCK
		_stuck_to = who
		_stuck_offset = who.global_transform.affine_inverse() * (point + normal * _shown_radius * 0.3)
		_stuck_time = 0.0
		_smoke.emitting = false
		_trail_points.clear()
		_trail_times.clear()
		return
	_spend()


func _step_stuck(delta: float) -> void:
	_stuck_time += delta
	if not is_instance_valid(_stuck_to) or _stuck_time > CLING_TIME:
		dissipate()
		return
	global_position = _stuck_to.global_transform * _stuck_offset
	_apply_size(delta)
	_light.light_energy = (0.2 + 0.4 * _launch_charge) * (1.0 - _stuck_time / CLING_TIME)


## Composed: the property's temper on the ball (its pace, mist's faintness)
## and its living detail, in the ball's colour (set `tint` first).
func dress(property: StringName) -> void:
	if property == &"plain":
		return
	HatsuProperty.dress(_core_mat, property, shown_tint())
	HatsuProperty.dress(_haze_mat, property, shown_tint())
	_apply_tint() # dress() coloured both alike; the core leans white again.
	HatsuProperty.make_detail(self, property, AuraShotModel.RADIUS_MAX, shown_tint())


## Share of the launch density left: over distance for a shot (stretched by
## reach_scale), over time for a seeker.
func _retention() -> float:
	if half_life > 0.0:
		return pow(0.5, _flight_time / half_life)
	return AuraShotModel.retention(travelled / maxf(reach_scale, 0.01), power)


## Seeker: turns after the nearest target ahead, re-chosen a few times a second.
func _steer(delta: float) -> void:
	_seek_scan -= delta
	if _seek_scan <= 0.0 or not is_instance_valid(_seek_target):
		_seek_scan = 0.25
		_seek_target = _find_seek_target()
	if _seek_target == null:
		return
	# Strike.aim_point: a body's chest, or down at a low target (a chest, a
	# hovering beast) instead of the air over it.
	var aim := Strike.aim_point(_seek_target)
	var want := (aim - global_position).normalized()
	var angle := _direction.angle_to(want)
	if angle < 0.0001:
		return
	var turn := minf(1.0, seek_rate * delta / angle)
	_direction = _direction.slerp(want, turn).normalized()


func _find_seek_target() -> Node3D:
	var space := get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = SEEK_RANGE
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.exclude = _excluded()
	var best: Node3D = null
	var best_score := INF
	var seen := {}
	for hit in space.intersect_shape(query, 48):
		var target := _find_target(hit.collider) as Node3D
		if target == null or target == shooter or seen.has(target):
			continue
		seen[target] = true
		var to := Strike.aim_point(target) - global_position
		var angle := rad_to_deg(_direction.angle_to(to))
		if angle > SEEK_CONE:
			continue
		var score := to.length() * (1.0 + angle / 45.0)
		if score < best_score:
			best_score = score
			best = target
	return best


## Mine: stuck to the surface at `point`, armed after a moment.
func _arm(point: Vector3, normal: Vector3) -> void:
	phase = Phase.ARMED
	_armed_time = 0.0
	_armed_normal = normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	global_position = point + _armed_normal * _shown_radius * 0.6
	_smoke.emitting = false
	_trail_points.clear()
	_trail_times.clear()
	NenSfx.play(&"shot_fizzle", point, -6.0, 0.7)
	AuraShotBurst.spawn(get_parent(), point, _armed_normal, 0.35, AuraShotBurst.Kind.FIZZLE, 0.3, shown_tint())


func _step_armed(delta: float) -> void:
	_armed_time += delta
	_near = maxf(0.0, _near - delta * 2.0)
	if _armed_time > ARM_DELAY and _intruder():
		detonate()
		return
	if _armed_time > mine_life:
		dissipate()
		return
	_apply_size(delta)
	var beat := 0.5 + 0.5 * sin(_armed_time * lerpf(3.0, 14.0, _near))
	_light.light_energy = (0.15 + 0.5 * beat) * (0.6 + 0.4 * _launch_charge)


## Something that can be hurt (or a moving loose body) inside the trigger.
func _intruder() -> bool:
	var sphere := SphereShape3D.new()
	sphere.radius = blast_radius * trigger_share
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.exclude = _excluded()
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 16):
		var target := _find_target(hit.collider)
		if target and target != shooter:
			return true
		var rigid := hit.collider as RigidBody3D
		if rigid and rigid.linear_velocity.length() > 1.5:
			return true
	# Close but not yet in: it quickens.
	_near = minf(1.0, _near + 0.1)
	return false


## Sets the mine (or a mine-ball that struck someone) off: everything inside
## the blast takes a blow that weakens toward the edge, loose things are
## thrown out from it.
func detonate() -> void:
	if phase == Phase.SPENT:
		return
	var at := global_position
	var space := get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = blast_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, at)
	query.exclude = _excluded()
	var density := AuraShotModel.launch_density(_launch_charge, power) * density_scale
	var struck := {}
	for hit in space.intersect_shape(query, 32):
		var collider: Object = hit.collider
		var target := _find_target(collider)
		var body := collider as Node3D
		if deliver and target and target != shooter and not struck.has(target):
			struck[target] = true
			var reach_to := (target as Node3D).global_position + Vector3.UP - at
			var share := 1.0 - clampf(reach_to.length() / blast_radius, 0.0, 1.0) * 0.7
			var out := reach_to.normalized() if reach_to.length_squared() > 0.001 else Vector3.UP
			reached.emit(target as Node3D, at + out * minf(reach_to.length(), 0.5), -out, out, share,
				collider, hit.shape)
		elif target and target != shooter and not struck.has(target):
			struck[target] = true
			var to := (target as Node3D).global_position + Vector3.UP - at
			var falloff := 1.0 - clampf(to.length() / blast_radius, 0.0, 1.0) * 0.7
			var strike := Strike.new()
			strike.attacker = shooter
			strike.base_damage = blast_damage * falloff
			strike.attacker_density = density * falloff
			strike.strength = 1.0
			strike.impulse = AuraShotModel.BASE_IMPULSE * 1.5 * falloff * density_scale
			strike.direction = to.normalized() if to.length_squared() > 0.001 else Vector3.UP
			strike.point = at + strike.direction * minf(to.length(), 0.5)
			strike.collider = collider
			strike.shape = hit.shape
			strike.caption = caption
			var result: DamageModel.Result = target.take_strike(strike)
			if shooter and shooter.get(&"combat") != null:
				shooter.combat.struck.emit(target, result)
		elif body is RigidBody3D and not struck.has(body):
			struck[body] = true
			var rigid := body as RigidBody3D
			var offset := rigid.global_position - at
			var falloff := 1.0 - clampf(offset.length() / blast_radius, 0.0, 1.0)
			var out := (offset.normalized() + Vector3.UP * 0.6).normalized()
			rigid.apply_central_impulse(out * AuraShotModel.BASE_IMPULSE * 1.2 * falloff * density_scale)
			if deliver:
				reached.emit(rigid, rigid.global_position, -out, out, falloff, collider, hit.shape)
	var size := clampf(blast_radius / 3.0, 0.5, 1.0)
	AuraShotBurst.spawn(get_parent(), at, _armed_normal, size, AuraShotBurst.Kind.TARGET, 1.0, shown_tint())
	AuraShotBurst.spawn(get_parent(), at, _armed_normal, size, AuraShotBurst.Kind.SURFACE, 0.9, shown_tint())
	if shooter:
		# Duck-typed: a Player has a camera rig and combat; a wanderer or Tsumugi may not.
		var rig: Variant = shooter.get(&"camera_rig")
		if rig != null:
			var dist: float = rig.camera.global_position.distance_to(at)
			rig.add_trauma(clampf(0.55 - dist / 40.0, 0.12, 0.5))
		var combat: Variant = shooter.get(&"combat")
		if combat != null and not struck.is_empty():
			combat.hit_stop(0.06)
	NenSfx.shot_landed(at, 1.0, not struck.is_empty())
	NenSfx.play(&"surge_land", at, -3.0, 1.15)
	detonated.emit()
	_spend()


func is_armed() -> bool:
	return phase == Phase.ARMED


## A landing near the camera shakes it; one far away barely registers.
func _camera_feedback(point: Vector3, size: float) -> void:
	if shooter == null:
		return
	var rig: Variant = shooter.get(&"camera_rig")
	if rig == null:
		return
	var dist: float = rig.camera.global_position.distance_to(point)
	var near := clampf(1.0 - (dist - 3.0) / 25.0, 0.15, 1.0)
	rig.add_trauma((0.12 + 0.3 * size) * near * _fade)


## The shooter and `exclude`, for every query the ball makes.
func _excluded() -> Array[RID]:
	var out: Array[RID] = exclude.duplicate()
	if shooter and is_instance_valid(shooter) and shooter is CollisionObject3D:
		out.append((shooter as CollisionObject3D).get_rid())
	return out


func _find_target(collider: Object) -> Node:
	var node := collider as Node
	while node:
		if node.has_method("take_strike"):
			return node
		node = node.get_parent()
	return null


## The ball is gone; the trail drifts off on its own.
func _spend() -> void:
	phase = Phase.SPENT
	_core.visible = false
	_haze.visible = false
	_glow.visible = false
	_light.visible = false
	_inflow.emitting = false
	_smoke.emitting = false


## Sizes and shades the ball from its charge (held) or what is left of it (flying).
func _apply_size(delta: float) -> void:
	var target := AuraShotModel.radius(charge) * (lerpf(0.7, 1.0, _fade) if phase == Phase.FLYING else 1.0)
	if phase == Phase.STUCK:
		target = AuraShotModel.radius(_launch_charge) * 0.75 * (1.0 - 0.5 * _stuck_time / CLING_TIME)
	elif phase == Phase.ARMED:
		# Settled and drawn in on itself, breathing faster when someone is near.
		target = AuraShotModel.radius(_launch_charge) * (0.62 + 0.08 * sin(_armed_time * lerpf(3.0, 14.0, _near)))
	if charge <= 0.001 and phase == Phase.HELD:
		target = 0.02
	_shown_radius = lerpf(_shown_radius, target, 1.0 - exp(-14.0 * delta)) if delta > 0.0 else target
	var r := _shown_radius
	var fray := 1.0 - _fade
	# Stretch along the flight so speed reads; the core breathes while held.
	var breathe := 1.0 + 0.06 * sin(_age * lerpf(5.0, 13.0, charge)) if phase == Phase.HELD else 1.0
	var stretch := 1.0 + FLIGHT_STRETCH * (_speed / AuraShotModel.SPEED_MAX) if phase == Phase.FLYING else 1.0
	var forward := _direction if phase == Phase.FLYING else Vector3.FORWARD
	var side := forward.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	var axes := Basis(side.normalized(), side.normalized().cross(forward).normalized() * -1.0, forward).orthonormalized()
	_core.basis = axes.scaled_local(Vector3(r, r, r * stretch) * breathe)
	_haze.basis = axes.scaled_local(Vector3(r, r, r * stretch * 1.15) * HAZE_SCALE * (1.0 + 0.35 * fray))
	_glow.scale = Vector3.ONE * r * 1.6
	var churn := lerpf(0.8, 2.6, charge)
	_core_mat.set_shader_parameter("churn", churn)
	_haze_mat.set_shader_parameter("churn", churn * 0.8)
	_core_mat.set_shader_parameter("fray", fray)
	_haze_mat.set_shader_parameter("fray", fray)
	var seen := clampf(visibility, 0.0, 1.0)
	_core_mat.set_shader_parameter("alpha", lerpf(0.75, 1.0, charge) * lerpf(0.35, 1.0, _fade) * seen)
	_haze_mat.set_shader_parameter("alpha", lerpf(0.45, 0.7, charge) * lerpf(0.5, 1.0, _fade) * seen)
	_glow_mat.set_shader_parameter("strength", lerpf(0.3, 0.7, charge) * _fade * seen)
	_glow_mat.set_shader_parameter("roil", lerpf(0.3, 0.9, charge))
	# Aura streaming in from around the hands, faster and wider as it fills.
	_inflow_mat.emission_sphere_radius = lerpf(0.22, 0.42, charge)
	_inflow.amount_ratio = lerpf(0.35, 1.0, charge) * seen
	_smoke.amount_ratio = (lerpf(0.08, 0.25, charge) if phase == Phase.HELD else 0.12) * seen
	_smoke_mat.scale_min = 0.6 + r * 4.0
	_smoke_mat.scale_max = 1.1 + r * 7.0


func _orb_material(noise: Texture3D, layer: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = ORB_SHADER
	mat.set_shader_parameter("noise_tex", noise)
	mat.set_shader_parameter("color", TINT)
	mat.set_shader_parameter("layer", layer)
	mat.set_shader_parameter("energy", 1.55 if layer < 0.5 else 1.15)
	mat.render_priority = 2 if layer < 0.5 else 1
	return mat


func _sphere_mesh(material: ShaderMaterial, priority: int) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 32
	mesh.rings = 16
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.sorting_offset = float(priority) * 0.01
	add_child(mi)
	return mi


func _build_inflow() -> void:
	_inflow_mat = ParticleProcessMaterial.new()
	_inflow_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	_inflow_mat.emission_sphere_radius = 0.3
	_inflow_mat.direction = Vector3.UP
	_inflow_mat.spread = 180.0
	_inflow_mat.initial_velocity_min = 0.0
	_inflow_mat.initial_velocity_max = 0.1
	_inflow_mat.radial_velocity_min = -0.9
	_inflow_mat.radial_velocity_max = -0.55
	_inflow_mat.orbit_velocity_min = 0.25
	_inflow_mat.orbit_velocity_max = 0.6
	_inflow_mat.gravity = Vector3.ZERO
	_inflow_mat.scale_min = 0.4
	_inflow_mat.scale_max = 1.0
	_inflow_mat.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.3), Vector2(0.4, 1.0), Vector2(1, 0.2)])
	_inflow_mat.color = Color(TINT, 0.6)
	_inflow_mat.color_ramp = AuraVisual.fade_ramp()
	_inflow = GPUParticles3D.new()
	_inflow.amount = 48
	_inflow.lifetime = 0.42
	_inflow.local_coords = true
	_inflow.process_material = _inflow_mat
	_inflow.draw_pass_1 = AuraVisual.particle_quad(0.07, 1.8)
	_inflow.visibility_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	_inflow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_inflow)


func _build_smoke() -> void:
	_smoke_mat = ParticleProcessMaterial.new()
	_smoke_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_smoke_mat.emission_sphere_radius = 0.05
	_smoke_mat.direction = Vector3.UP
	_smoke_mat.spread = 40.0
	_smoke_mat.initial_velocity_min = 0.05
	_smoke_mat.initial_velocity_max = 0.3
	_smoke_mat.gravity = Vector3(0, 0.45, 0)
	_smoke_mat.damping_min = 1.0
	_smoke_mat.damping_max = 2.0
	_smoke_mat.scale_min = 0.8
	_smoke_mat.scale_max = 1.5
	_smoke_mat.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.4), Vector2(0.3, 1.0), Vector2(1, 1.4)])
	_smoke_mat.color = Color(TINT, 0.42)
	_smoke_mat.color_ramp = AuraVisual.fade_ramp()
	_smoke_mat.turbulence_enabled = true
	_smoke_mat.turbulence_noise_strength = 1.2
	_smoke_mat.turbulence_noise_scale = 2.0
	_smoke_mat.turbulence_influence_min = 0.05
	_smoke_mat.turbulence_influence_max = 0.15
	_smoke = GPUParticles3D.new()
	_smoke.amount = 200
	_smoke.lifetime = 0.9
	_smoke.local_coords = false
	_smoke.process_material = _smoke_mat
	_smoke.fixed_fps = 0 # Emit every frame: at 30 fps a fast ball leaves beads.
	_smoke.draw_pass_1 = AuraVisual.particle_quad(0.12, 1.4)
	_smoke.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 20, 60))
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_smoke)


func _build_trail(noise: Texture3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = TRAIL_SHADER
	mat.set_shader_parameter("noise_tex", noise)
	mat.set_shader_parameter("color", TINT)
	_trail_mesh = ImmediateMesh.new()
	_trail = MeshInstance3D.new()
	_trail.mesh = _trail_mesh
	_trail.material_override = mat
	_trail.top_level = true
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.extra_cull_margin = 40.0
	add_child(_trail)


## The smoke stream: a ribbon through the ball's recent positions, facing the
## camera, narrow at the ball and spreading and thinning toward the tail.
func _update_trail() -> void:
	if phase == Phase.FLYING:
		_trail_points.append(global_position)
		_trail_times.append(_age)
	while not _trail_times.is_empty() and _age - _trail_times[0] > TRAIL_LIFE:
		_trail_points.remove_at(0)
		_trail_times.remove_at(0)
	_trail_mesh.clear_surfaces()
	var count := _trail_points.size()
	var camera := get_viewport().get_camera_3d()
	if count < 2 or camera == null:
		return
	var base := AuraShotModel.radius(_launch_charge)
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for k in count:
		var i := count - 1 - k # head first
		var p := _trail_points[i]
		var tangent := _trail_points[mini(i + 1, count - 1)] - _trail_points[maxi(i - 1, 0)]
		var side := tangent.cross(camera.global_position - p)
		if side.length_squared() < 1e-8:
			side = Vector3.UP
		side = side.normalized()
		var a := clampf((_age - _trail_times[i]) / TRAIL_LIFE, 0.0, 1.0)
		var width := base * (0.8 + 2.2 * a)
		var alpha := 0.75 * pow(1.0 - a, 1.4) * (_fade if phase == Phase.FLYING else 1.0) * visibility
		for edge in 2:
			_trail_mesh.surface_set_color(Color(1, 1, 1, alpha))
			_trail_mesh.surface_set_uv(Vector2(a, float(edge)))
			_trail_mesh.surface_add_vertex(p + side * width * (float(edge) * 2.0 - 1.0))
	_trail_mesh.surface_end()


## The aura noise volume shared with the player's shroud (a fresh one if
## there is no AuraVisual, e.g. in a bare test scene).
func _shared_noise() -> Texture3D:
	if shooter:
		var visual := shooter.get_node_or_null("AuraVisual") as AuraVisual
		if visual and visual.noise:
			return visual.noise
	var fallback := NoiseTexture3D.new()
	fallback.width = 32
	fallback.height = 32
	fallback.depth = 32
	fallback.seamless = true
	fallback.noise = FastNoiseLite.new()
	return fallback
