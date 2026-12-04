class_name RyuSplitRead
extends CanvasLayer
## What the player's Gyo reads of a locked-on opponent's Ryu split: a quiet
## "≈ 70 / 30" over their head, with a hairline balance mark under it.
##
## Only with Gyo (the aura in the eyes, GyoReading's falloff with distance
## and clarity): the split is read with AuraFlow.read_bias, so a target
## hiding with In that the Gyo doesn't see through reads blurred, and the
## number wanders. Without Gyo nothing is written; the opponent's aura only
## brightens a little with a strong lean (OpponentAura).
##
## Targets: anything locked on (PlayerCombat.lock_target) whose aura flow can
## be found: `get_aura_flow()` (sparring partner, wanderers, dummy) or a
## remote player's `nen.flow`. Created once under the root by the player's
## NenController.

## Below this Gyo reading the label fades away.
const MIN_READ := 0.2
const HEAD_HEIGHT := 2.2

var _player: Player
var _canvas: Control
var _alpha := 0.0
var _shown_bias := 0.0
var _target: Node3D


func _ready() -> void:
	layer = 5
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_read)
	add_child(_canvas)


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player == null:
			return
	if _player.nen == null or _player.combat == null:
		return
	var flow := _player.nen.flow
	var target := _player.combat.lock_target()
	var other := flow_of(target)
	var read := 0.0
	if other != null and flow.gyo:
		var distance := _player.global_position.distance_to(target.global_position)
		read = GyoReading.at(flow.gyo_strength, _player.nen.aura.stats.gyo_clarity, distance)
	var want := 1.0 if read > MIN_READ else 0.0
	_alpha = lerpf(_alpha, want, 1.0 - exp(-(6.0 if want > _alpha else 4.0) * delta))
	if want > 0.0:
		_target = target
		var seen := AuraFlow.read_bias(other, true, hidden_from_gyo(target, read))
		_shown_bias = lerpf(_shown_bias, seen, 1.0 - exp(-8.0 * delta))
	if _alpha < 0.005 and want == 0.0:
		_alpha = 0.0
	visible = _alpha > 0.0
	if visible:
		_canvas.queue_redraw()


## The aura flow of `node` if it has one the player could read.
static func flow_of(node: Node) -> AuraFlow:
	if node == null or not is_instance_valid(node):
		return null
	if node.has_method(&"get_aura_flow"):
		return node.call(&"get_aura_flow") as AuraFlow
	var nen: Variant = node.get(&"nen")
	if nen is NenController:
		return (nen as NenController).flow
	return null


## True if `node` hides with In and a Gyo reading of `read` doesn't see
## through it (InVeil.visibility for a player; the partner's own veil).
static func hidden_from_gyo(node: Node, read: float) -> bool:
	var nen: Variant = node.get(&"nen")
	if nen is NenController:
		var controller := nen as NenController
		return controller.in_active and controller.visibility_to(read) < 0.5
	var view: Variant = node.get(&"aura_view")
	if view is OpponentAura:
		var aura := view as OpponentAura
		return aura.in_hidden > 0.3 and InVeil.visibility(aura.in_hidden, read) < 0.5
	return false


func _draw_read() -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var head := _target.global_position + Vector3.UP * HEAD_HEIGHT
	if camera.is_position_behind(head):
		return
	var at := camera.unproject_position(head)
	var a := UiStyle.smooth(_alpha)
	var font := ThemeDB.fallback_font
	var split := AuraFlow.split_percent(_shown_bias)
	var text := "≈ %d / %d" % [split.x, split.y]
	var size := UiStyle.SIZE_BODY
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var rect := Rect2(at + Vector2(-w * 0.5 - 9.0, -24.0), Vector2(w + 18.0, 26.0))
	_canvas.draw_style_box(UiStyle.panel(Color(UiStyle.COLOR_PANEL, 0.55 * a), 6,
		Color(UiStyle.COLOR_BORDER, UiStyle.COLOR_BORDER.a * a)), rect)
	_canvas.draw_string(font, Vector2(rect.position.x + 9.0, rect.position.y + 16.0), text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, size, Color(UiStyle.COLOR_TEXT, 0.92 * a))
	# Hairline balance: fill from the centre toward the side they lean to.
	var y := rect.end.y - 4.0
	var half := (rect.size.x - 16.0) * 0.5
	var centre := rect.get_center().x
	_canvas.draw_line(Vector2(centre - half, y), Vector2(centre + half, y), Color(UiStyle.COLOR_TRACK, 0.15 * a), 1.0)
	var lean := centre - _shown_bias * half
	if absf(lean - centre) > 0.5:
		_canvas.draw_line(Vector2(centre, y), Vector2(lean, y), Color(UiStyle.COLOR_AURA, 0.85 * a), 1.5, true)
