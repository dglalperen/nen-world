class_name HudFader
extends Node
## Lets the game HUD fade instead of popping. Whoever hides or shows the HUD
## keeps doing it the plain way (`visible`); this node, a child of the HUD
## layer that runs after everyone else each frame, turns those switches into
## fades:
## - The layer: the story director writes `HUD.visible` every frame while a
##   story runs (cinematics, dialogue, lesson gauges hide it). The fader reads
##   that wish, puts the layer back to visible and fades its children instead.
## - Its children (the panels, the control hints): one set hidden is kept
##   drawn while it fades out, then hidden for real; one shown again fades in.
##
## Added to the scene's HUD by Settings (see Settings._apply_scene).

const FADE_IN := 0.35
const FADE_OUT := 0.22

var _layer: CanvasLayer
var _layer_alpha := 1.0
## Per child: {alpha, want, parked} (parked = hidden by us after a fade-out).
var _children := {}


## Adds a fader to `layer` once.
static func attach(layer: CanvasLayer) -> void:
	if layer == null or layer.get_node_or_null(^"HudFader") != null:
		return
	var fader := HudFader.new()
	fader.name = "HudFader"
	layer.add_child(fader)


func _ready() -> void:
	_layer = get_parent() as CanvasLayer
	# After the story director (default priority) has written its wish.
	process_priority = 1000


func _process(delta: float) -> void:
	if _layer == null:
		return
	var layer_want := _layer.visible
	_layer.visible = true
	_layer_alpha = _approach(_layer_alpha, layer_want, delta)
	var layer_eased := UiStyle.smooth(_layer_alpha)
	for child in _layer.get_children():
		var item := child as CanvasItem
		if item == null:
			continue
		var entry: Dictionary = _children.get(item, {})
		if entry.is_empty():
			entry = {"alpha": 1.0 if item.visible else 0.0, "want": item.visible, "parked": not item.visible}
			_children[item] = entry
		if entry.parked:
			if item.visible:
				# Shown again by its owner: fade in from nothing.
				entry.parked = false
				entry.want = true
		elif not item.visible:
			# Hidden by its owner: keep drawing it while it fades out.
			entry.want = false
			item.visible = true
		entry.alpha = _approach(entry.alpha, entry.want, delta)
		if not entry.want and entry.alpha <= 0.0:
			item.visible = false
			entry.parked = true
		item.modulate.a = UiStyle.smooth(entry.alpha) * layer_eased


static func _approach(value: float, up: bool, delta: float) -> float:
	return move_toward(value, 1.0 if up else 0.0, delta / (FADE_IN if up else FADE_OUT))
