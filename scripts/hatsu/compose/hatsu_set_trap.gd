class_name HatsuSetTrap
extends EcCarrier
## Lying in Wait for a shape that does not wait by itself (HatsuParts
## .SET_TRAPS: a pillar, slab, field, cord or rampart): the stand-in that
## holds the cast. ComposedHatsu lays one when such a move is tapped. It
## lies as a small, faint mark of aura in the move's colour (on the ground
## at the aim, or at the user's feet when the shape lies round them), thin
## to the eye like every trap: at least TRAP_CONCEALMENT without In, fully
## hidden under it, plain to Gyo ("in_hidden"), felt by En (TRAP_GROUP,
## through HatsuCarrier._notification: its move is a trap).
##
## It decides nothing by itself. ComposedHatsu steps it each tick, asks
## intruder() and expired(), and when someone steps in sets the real carrier
## off (begin(1), release()) with the aim on them or on `point`, then frees
## this. One per move; a second tap stands it down.

## Where it lies (the user's feet, kept up to date, when `on_user`).
var point := Vector3.ZERO
## Lies round the user and moves with them (HatsuParts.set_trap_on_user).
var on_user := false
## Someone within this many metres of `point` sets it off.
var radius := 2.0
## Seconds it lies before the aura in it thins away, and seconds so far.
var life := HatsuParts.SET_TRAP_LIFE
var age := 0.0

## The mark: a thin ring on the ground and a small mote of smoke over it.
const MARK_RADIUS := 0.42
const RING_SHADER := preload("res://shaders/ground_ring.gdshader")
const GLOW_SHADER := preload("res://shaders/glow_point.gdshader")
## The ring shader draws its band at `progress` of the plane's half-size.
const RING_AT := 0.7
## Seconds it takes to settle into view when set, and to thin at the end.
const SETTLE := 0.6
const THIN := 3.0

var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _mote: MeshInstance3D
var _mote_mat: ShaderMaterial


func _ready() -> void:
	top_level = true
	_build()
	_place()
	refresh_visibility()
	# A breath of smoke where it is laid (only as much as an onlooker sees).
	seen_puff(scene_root() if is_inside_tree() and scene_root() else self, point + Vector3.UP * 0.15, 0.18, 6, 0.9, 0.3, 0.3, HatsuTint.haze(aura_tint()))


## Every tick (ComposedHatsu): follow the user if it lies round them,
## breathe, settle in and thin out at the end, and keep In's fade on it.
func step(delta: float) -> void:
	age += delta
	_place()
	keep_faded(delta)
	var settle := clampf(age / SETTLE, 0.0, 1.0)
	var thin := clampf((life - age) / THIN, 0.0, 1.0)
	var breath := 0.78 + 0.22 * sin(age * 2.1)
	var w := settle * thin * breath
	if _ring_mat:
		_ring_mat.set_shader_parameter("energy", 1.5 * w)
	if _mote_mat:
		_mote_mat.set_shader_parameter("energy", 1.1 * w)
		_mote.position = Vector3.UP * (0.14 + 0.03 * sin(age * 1.3))


## The nearest body other than the user within `radius` (null if none):
## anything that can be struck (the "strike_target" group), as the
## body-side carriers' lying in wait (BtCarrier.someone_near).
func intruder() -> Node3D:
	if not is_inside_tree():
		return null
	var best: Node3D = null
	var best_d := radius
	for node in get_tree().get_nodes_in_group(&"strike_target"):
		var body := node as Node3D
		if body == null or body == player or not body.is_visible_in_tree():
			continue
		var off := body.global_position - point
		if absf(off.y) > 2.5:
			continue # A floor above or below is not "near".
		var d := Vector2(off.x, off.z).length()
		if d < best_d:
			best_d = d
			best = body
	return best


func expired() -> bool:
	return age >= life


## Lifted without going off (stood down, thinned away): a last breath of
## smoke, then gone.
func lift() -> void:
	if is_inside_tree():
		seen_puff(scene_root() if scene_root() else get_parent(), global_position + Vector3.UP * 0.1, 0.22, 5, 0.8, 0.4, 0.25, HatsuTint.haze(aura_tint()))
	queue_free()


func is_active() -> bool:
	return true


func trap_points() -> PackedVector3Array:
	return PackedVector3Array([global_position]) if is_inside_tree() else PackedVector3Array()


func status_text() -> String:
	return "Lying in wait · %d s" % ceili(maxf(life - age, 0.0))


func _place() -> void:
	if on_user and player and is_instance_valid(player):
		point = player.global_position
	if is_inside_tree():
		global_position = point + Vector3.UP * 0.03


func _build() -> void:
	var tint := aura_tint()
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = RING_SHADER
	_ring_mat.set_shader_parameter("color", HatsuTint.rim(tint))
	_ring_mat.set_shader_parameter("progress", RING_AT)
	_ring_mat.set_shader_parameter("width", 0.09)
	_ring_mat.set_shader_parameter("energy", 0.0)
	var plane := PlaneMesh.new()
	var mark := MARK_RADIUS * (1.35 if on_user else 1.0)
	plane.size = Vector2.ONE * 2.0 * mark / RING_AT
	_ring = MeshInstance3D.new()
	_ring.mesh = plane
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	if GraphicsQuality.level(&"effects") <= GraphicsQuality.LOW:
		return # Low: the ring alone.
	_mote_mat = ShaderMaterial.new()
	_mote_mat.shader = GLOW_SHADER
	_mote_mat.set_shader_parameter("color", HatsuTint.core(tint))
	_mote_mat.set_shader_parameter("noise_tex", _noise())
	_mote_mat.set_shader_parameter("energy", 0.0)
	_mote_mat.set_shader_parameter("core", 0.1)
	_mote_mat.set_shader_parameter("halo", 0.5)
	_mote_mat.set_shader_parameter("roil", 1.0)
	_mote_mat.set_shader_parameter("roil_speed", 0.8)
	_mote_mat.set_shader_parameter("lift", 0.6)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.0
	_mote = MeshInstance3D.new()
	_mote.mesh = quad
	_mote.material_override = _mote_mat
	_mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mote.scale = Vector3.ONE * 0.14
	_mote.position = Vector3.UP * 0.14
	add_child(_mote)


## The user's aura noise (the smoke's own), or a small one of its own.
func _noise() -> Texture3D:
	var visual := player.get_node_or_null(^"AuraVisual") as AuraVisual if player else null
	if visual and visual.noise:
		return visual.noise
	var fallback := NoiseTexture3D.new()
	fallback.width = 32
	fallback.height = 32
	fallback.depth = 32
	fallback.seamless = true
	fallback.noise = FastNoiseLite.new()
	return fallback
