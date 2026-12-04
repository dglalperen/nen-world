class_name DuskGust
extends Node3D
## A gust across the graduation bout at a phase change: dry leaves and grass
## seed blown through the arena, dust low over the ground, the grass laid
## flat, and the wind rising and falling (ambience/wind). Frees itself.
##
##   DuskGust.blow(director, centre, direction, seconds, strength)

const WIND := "res://assets/audio/ambience/wind/wind_high.ogg"

var direction := Vector3(-1, 0, 0.3)
var seconds := 4.0
var strength := 1.0
var _t := 0.0
var _leaves: CPUParticles3D
var _dust: CPUParticles3D
var _audio: AudioStreamPlayer


static func blow(d: StoryDirector, centre: Vector3, dir: Vector3, length := 4.0, power := 1.0) -> DuskGust:
	var g := DuskGust.new()
	g.name = "DuskGust"
	g.direction = Vector3(dir.x, 0.0, dir.z).normalized()
	g.seconds = length
	g.strength = power
	d.add_prop(g)
	g.global_position = centre
	d.grass_burst(centre - g.direction * 3.0, clampf(0.55 * power, 0.3, 1.0))
	return g


func _ready() -> void:
	var side := direction.cross(Vector3.UP)
	# Leaves: small, dry, tumbling; dust: soft low puffs of seed and grit.
	_leaves = _particles(40, 2.6, Color(0.42, 0.31, 0.19, 0.95), Vector2(0.06, 0.03), 0.9)
	_dust = _particles(28, 1.8, Color(0.9, 0.86, 0.78, 0.07), Vector2(0.3, 0.3), 0.3)
	for p: CPUParticles3D in [_leaves, _dust]:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		# Wide across the wind, thin along it (local x = across, z = with the wind).
		p.emission_box_extents = Vector3(7.0, 0.7 if p == _leaves else 0.2, 0.6)
		# The box stands across the wind, upwind of the centre.
		p.basis = Basis(side, Vector3.UP, direction).orthonormalized()
		p.position = -direction * 7.0 + Vector3.UP * (1.2 if p == _leaves else 0.3)
		p.direction = Vector3(0, 0.12, 1)
		p.spread = 12.0
		p.initial_velocity_min = 6.0 * strength
		p.initial_velocity_max = 10.0 * strength
		p.local_coords = false
		p.emitting = true
	_leaves.angular_velocity_min = -540.0
	_leaves.angular_velocity_max = 540.0
	_leaves.gravity = Vector3(0, -1.2, 0)
	_dust.gravity = Vector3(0, 0.15, 0)
	var stream := load(WIND) as AudioStream
	if stream:
		_audio = AudioStreamPlayer.new()
		_audio.stream = stream
		_audio.bus = &"Ambience"
		_audio.volume_db = -40.0
		add_child(_audio)
		_audio.play()


func _particles(amount: int, life: float, color: Color, size: Vector2, flutter: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.randomness = 0.5
	var quad := QuadMesh.new()
	quad.size = size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if flutter < 0.5 else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = _soft_dot()
	quad.material = mat
	p.mesh = quad
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color, 0.0))
	ramp.set_color(1, Color(color, 0.0))
	ramp.add_point(0.15, color)
	ramp.add_point(0.8, color)
	p.color_ramp = ramp
	p.damping_min = 0.4
	p.damping_max = 1.2
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


var _dot: GradientTexture2D


## A soft round dot (no hard quad edges), shared by both emitters.
func _soft_dot() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.75))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		_dot.width = 32
		_dot.height = 32
	return _dot


func _process(delta: float) -> void:
	_t += delta
	var swell := sin(PI * clampf(_t / seconds, 0.0, 1.0))
	if _audio:
		_audio.volume_db = linear_to_db(maxf(swell * 0.7 * strength, 0.0001))
	if _t > seconds:
		_leaves.emitting = false
		_dust.emitting = false
	if _t > seconds + 3.0:
		queue_free()
