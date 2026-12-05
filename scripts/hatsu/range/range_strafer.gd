class_name HatsuRangeStrafer
extends TrainingDummy
## The Hatsu range's moving target: a training dummy bolted to a low timber
## sled that runs back and forth along a rail track (HatsuRangeGrounds lays
## the rails), so aim, seekers, beams and anything lying in wait have
## something that won't hold still. Everything a TrainingDummy does still
## holds (regions, Ryu habit read by Gyo, damage numbers, Nen effects).
##
## - It eases into each end of the track and back out, and the post rocks on
##   its coil as the sled turns (inertia, not a snap).
## - Nen holds the sled as they hold a body: bound it stops dead, stunned it
##   coasts to a halt, slowed it crawls (NenEffects.speed_scale), commanded
##   it is driven off its line the way the user steers.
## - A shove (knockback, a pull, a heavy blow) slides the sled off the rail
##   line against a spring tether and it settles back: `knockback_offset()`
##   is how far off its line it is, which the range's readout reports as the
##   knockback distance (a bolted dummy only rocks).
## - No sparring prompt: it is for Hatsu, not for slow drills.

## Rail ends (world positions); set before it enters the tree.
var track_from := Vector3.ZERO
var track_to := Vector3(0, 0, 6)
## Where it faces (the range's stand).
var face_point := Vector3.ZERO
## Top speed along the track (m/s) and how hard the sled speeds up and brakes.
var speed := 2.1
const ACCEL := 4.2
## How much the sled's acceleration rocks the post (N·s per m/s²·s).
const LEAN_GAIN := 22.0
## The sled and its tether: mass a shove moves, spring and damping that pull
## it back to the rail line, and how far the tether lets it go (m).
const SLED_MASS := 48.0
const TETHER_K := 9.0
const TETHER_DAMP := 5.5
const TETHER_MAX := 3.2
## The post stands on the sled this high off the rails (m).
const SLED_HEIGHT := 0.07

var _along := 0.0
var _v := 0.0
var _dir := 1.0
var _off := Vector3.ZERO
var _off_vel := Vector3.ZERO
var _sled: MeshInstance3D


func _ready() -> void:
	super()
	_along = track_length() * 0.5
	_place()
	_build_sled()


func track_length() -> float:
	return track_from.distance_to(track_to)


func _axis() -> Vector3:
	var d := track_to - track_from
	return d / d.length() if d.length_squared() > 1e-6 else Vector3.RIGHT


## How far the sled is pushed off its rail line now (m).
func knockback_offset() -> float:
	return Vector2(_off.x, _off.z).length()


## Where on the track it is (0..1), for tests.
func track_t() -> float:
	var length := track_length()
	return _along / length if length > 0.0 else 0.0


func _physics_process(delta: float) -> void:
	super(delta)
	if delta > 0.0 and not net_puppet:
		_step_track(delta)


func _step_track(delta: float) -> void:
	var length := track_length()
	var fx := NenEffects.find(self)
	var pace := speed * (fx.speed_scale() if fx else 1.0)
	if is_down or (fx and not fx.can_act()):
		pace = 0.0
	pace *= 1.0 - _bound()
	# Brake so as to stop exactly at the end, then turn.
	var to_end := (length - _along) if _dir > 0.0 else _along
	var allowed := sqrt(2.0 * ACCEL * maxf(to_end, 0.0))
	var before := _v
	_v = move_toward(_v, _dir * minf(pace, allowed), ACCEL * delta)
	_along = clampf(_along + _v * delta, 0.0, length)
	if to_end <= 0.03 and absf(_v) < 0.05:
		_dir = -_dir
	# The post rocks on its coil against the sled's acceleration.
	var acc := (_v - before) / delta
	if absf(acc) > 0.01:
		super.apply_impulse(global_position + Vector3.UP * 1.3, -_axis() * acc * LEAN_GAIN * delta, R.TORSO)
	# Off the rail line: the tether pulls it back; a Command drives it.
	var steer := fx.compel_velocity() if fx else Vector3.ZERO
	if steer.length_squared() > 1e-4:
		_off_vel = _off_vel.lerp(Vector3(steer.x, 0.0, steer.z), minf(1.0, 6.0 * delta))
	else:
		_off_vel += (-TETHER_K * _off - TETHER_DAMP * _off_vel) * delta
	_off += _off_vel * delta
	if _off.length() > TETHER_MAX:
		_off = _off.normalized() * TETHER_MAX
		_off_vel *= 0.5
	_place()


func _place() -> void:
	global_position = track_from + _axis() * _along + Vector3(_off.x, SLED_HEIGHT, _off.z)
	var to := face_point - global_position
	if Vector2(to.x, to.z).length() > 0.1:
		rotation.y = atan2(to.x, to.z)


## A shove slides the sled off its line too (see the header), less while bound.
func apply_impulse(point: Vector3, impulse: Vector3, region: int = -1) -> void:
	super(point, impulse, region)
	if is_inside_tree():
		_off_vel += Vector3(impulse.x, 0.0, impulse.z) / SLED_MASS * (1.0 - 0.75 * _bound())


## No sparring on a moving sled.
func _update_spar_prompt() -> void:
	pass


func _unhandled_input(_event: InputEvent) -> void:
	pass


## A low timber sled under the iron base, with runners (it moves with it).
func _build_sled() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.29, 0.18)
	wood.roughness = 0.85
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 0.05, 0.9)
	_sled = MeshInstance3D.new()
	_sled.name = "Sled"
	_sled.mesh = box
	_sled.material_override = wood
	_sled.position = Vector3(0, -0.025, 0)
	add_child(_sled)
	# Runners along the track (it runs across the post's facing, local X).
	var runner := BoxMesh.new()
	runner.size = Vector3(1.0, 0.035, 0.08)
	for z: float in [-0.34, 0.34]:
		var r := MeshInstance3D.new()
		r.mesh = runner
		r.material_override = wood
		r.position = Vector3(0, -0.04, z)
		_sled.add_child(r)
