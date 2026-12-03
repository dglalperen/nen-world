class_name GyoVision
extends CanvasLayer
## What Gyo does to the player's sight.
##
## - A full-screen pass (shaders/gyo_vision.gdshader) over the 3D view: the
##   periphery cools, greys, softens and darkens slightly, with faint smoke at
##   the rim. It eases in with `flow.gyo_strength`, i.e. with how much aura has
##   actually reached the eyes, so it builds and fades with the technique.
## - A short focusing ripple when Gyo starts.
## - Revealing In: every frame Gyo is up, each node in group "in_hidden" gets
##   `set_gyo_reveal(t)`, t = gyo strength with a falloff over distance (aura in
##   the eyes is sharpest up close). When Gyo is gone they get one last 0.
##
## Sits on a canvas layer below the HUD so the HUD is never treated.

const SHADER := preload("res://shaders/gyo_vision.gdshader")
const HIDDEN_GROUP := &"in_hidden"

## Distance (m) up to which hidden aura is fully revealed.
@export var reveal_near := 26.0
## Distance (m) beyond which hidden aura stays unseen.
@export var reveal_far := 42.0
## Seconds the focusing ripple takes to cross the screen.
@export var pulse_time := 0.7
## Below this strength the screen pass is switched off entirely.
@export var min_strength := 0.004
## Below this, Gyo counts as off for revealing. The aura drains out of the
## eyes asymptotically, so without a floor hidden things would get a vanishing
## but nonzero reveal for many seconds after Gyo ends.
@export var reveal_floor := 0.01

var _player: Player
var _rect: ColorRect
var _material: ShaderMaterial
var _was_revealing := false
var _was_gyo := false
var _pulse := 1.0


func _ready() -> void:
	layer = 0
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_rect = ColorRect.new()
	_rect.name = "Screen"
	_rect.material = _material
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.visible = false
	add_child(_rect)


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player == null or _player.nen == null or _player.nen.flow == null:
			_player = null
			return
	var flow := _player.nen.flow
	var strength := flow.gyo_strength

	if flow.gyo and not _was_gyo:
		_pulse = 0.0
	_was_gyo = flow.gyo
	_pulse = minf(1.0, _pulse + delta / pulse_time)

	var clarity := _player.nen.aura.stats.gyo_clarity
	var shown := strength > min_strength
	_rect.visible = shown
	if shown:
		var view := get_viewport().get_visible_rect().size
		var sight := smoothstep(0.0, 1.0, strength)
		if clarity < 1.0:
			# A novice's sight swims: the treatment breathes unevenly.
			var t := Time.get_ticks_msec() * 0.001
			sight *= 1.0 - (1.0 - clarity) * 0.35 * (0.5 + 0.5 * sin(t * 5.3) * sin(t * 2.1 + 1.0))
		_material.set_shader_parameter("strength", sight)
		_material.set_shader_parameter("pulse", _pulse)
		_material.set_shader_parameter("aspect", view.x / maxf(view.y, 1.0))

	if strength > reveal_floor:
		_reveal_hidden(strength, clarity)
		_was_revealing = true
	elif _was_revealing:
		_reveal_hidden(0.0)
		_was_revealing = false


## Tells every In-hidden node how much of it the player can see. A novice
## (clarity < 1) sees it fainter and only closer in. The best reading in view
## is reported for training: farther and fainter is harder.
func _reveal_hidden(strength: float, clarity := 1.0) -> void:
	var eye := _player.global_position + Vector3.UP * 1.6
	var near := reveal_near * lerpf(0.35, 1.0, clarity)
	var far := reveal_far * lerpf(0.5, 1.0, clarity)
	var camera := get_viewport().get_camera_3d()
	var best := 0.0
	var best_difficulty := 0.0
	for node in get_tree().get_nodes_in_group(HIDDEN_GROUP):
		if not node.has_method("set_gyo_reveal"):
			continue
		var t := strength
		if t > 0.0 and node is Node3D:
			var at := (node as Node3D).global_position
			var distance := eye.distance_to(at)
			t *= 1.0 - smoothstep(near, far, distance)
			t *= clarity
			if t > best and camera and camera.is_position_in_frustum(at):
				best = t
				best_difficulty = clampf(distance / far, 0.0, 1.0)
		node.set_gyo_reveal(t)
	if best > 0.0 and _player.nen.has_method("report_gyo_reading"):
		_player.nen.report_gyo_reading(best, best_difficulty)
