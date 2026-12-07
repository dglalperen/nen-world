class_name IslandPrompt
extends Node3D
## A line of text tied to a point in the world but drawn on the screen, in
## the HUD's own style: an interact prompt ("[E] take the slip") or a spoken
## line (the ferryman's voice). It replaces the Label3Ds the island used,
## which grew huge and ran off the screen with the camera close (a prompt
## read "oss to Fudajima"), and shrank to a smudge a few metres off.
##
## Drawn by one shared overlay (Overlay, a CanvasLayer under the island HUD)
## at the point's projection, in logical px scaled by Settings.hud_scale like
## the combat tips, on a UiStyle glass plate, so it reads the same on a
## Retina MacBook and at 1280. It never clips (kept inside the screen), keeps
## clear of the register strip (IslandHud.strip_rect), sits a spoken line
## above its owner's prompt, and fades in and out (UiStyle.FADE_TIME).
##
## Use it like the Label3D it replaced: add it as a child, place it at the
## height the text belongs, set `text` (and `key` for a key cap), and toggle
## `visible`: visible is what is wanted; the drawn alpha follows it. Nothing
## here scales with quality: it is a few plates of 2D, the same on Low.

enum Kind { PROMPT, VOICE }

const GROUP := &"island_prompt"
## Most a spoken line wraps to (lines) and how wide it may grow (HUD px).
const VOICE_LINES := 4
const VOICE_WIDTH := 330.0
## Seconds a spoken line takes to fade in (prompts use UiStyle.FADE_TIME).
const VOICE_IN := 0.2
## Beyond this camera distance a line fades out (m): a voice left behind.
const FAR_FADE := Vector2(16.0, 24.0)

var kind := Kind.PROMPT
## What it says: the prompt's verb or hint, or the spoken line.
var text := ""
## A key cap drawn before a prompt's text ("" = none, a plain hint).
var key := ""
## The drawn opacity 0..1 (follows `visible`).
var alpha := 0.0


## A prompt under `parent`, `height` m above it.
static func prompt(parent: Node3D, height: float) -> IslandPrompt:
	return _make(parent, height, Kind.PROMPT)


## A spoken line under `parent`, `height` m above it.
static func voice(parent: Node3D, height: float) -> IslandPrompt:
	return _make(parent, height, Kind.VOICE)


static func _make(parent: Node3D, height: float, k: Kind) -> IslandPrompt:
	var p := IslandPrompt.new()
	p.name = "Prompt" if k == Kind.PROMPT else "Voice"
	p.kind = k
	p.position = Vector3(0, height, 0)
	p.visible = false
	if parent:
		parent.add_child(p)
	return p


## Sets a prompt's key and text in one go ("" key for a plain hint).
func offer(key_label: String, what: String) -> void:
	key = key_label
	text = what


func _enter_tree() -> void:
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	var want := 1.0 if is_visible_in_tree() and not text.is_empty() else 0.0
	var rate := 1.0 / (VOICE_IN if kind == Kind.VOICE and want > alpha else UiStyle.FADE_TIME)
	alpha = move_toward(alpha, want, delta * rate)
	if alpha > 0.0:
		Overlay.ensure(self)


# --- The overlay -------------------------------------------------------------------------------

## The one CanvasLayer that draws every IslandPrompt in its scene. Made on
## demand under the current scene (so it goes with it), found by group.
class Overlay extends CanvasLayer:
	const LAYER_GROUP := &"island_prompt_overlay"
	var canvas: Control

	## The scene's overlay, made if missing.
	static func ensure(from: Node) -> void:
		var tree := from.get_tree()
		if tree == null or tree.get_first_node_in_group(LAYER_GROUP) != null:
			return
		var scene := tree.current_scene
		if scene == null:
			return
		var layer := Overlay.new()
		layer.name = "IslandPromptOverlay"
		layer.add_to_group(LAYER_GROUP)
		# Called from a prompt's _process, never while the scene sets up.
		scene.add_child(layer)

	func _ready() -> void:
		# Under the island HUD (6) and its case panel, over the game HUD.
		layer = 5
		process_mode = Node.PROCESS_MODE_ALWAYS
		canvas = Control.new()
		canvas.name = "Prompts"
		canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		canvas.draw.connect(_draw_prompts)
		add_child(canvas)

	func _process(_delta: float) -> void:
		canvas.size = canvas.get_viewport_rect().size
		canvas.queue_redraw()

	func _draw_prompts() -> void:
		var camera := canvas.get_viewport().get_camera_3d()
		if camera == null:
			return
		var view := canvas.size
		var scale_ := _scale(view)
		var font := canvas.get_theme_default_font()
		var avoid := _strip_rect()
		# Prompts first: a spoken line goes up over its owner's prompt.
		var tops := {}
		var voices: Array[IslandPrompt] = []
		for node in canvas.get_tree().get_nodes_in_group(GROUP):
			var p := node as IslandPrompt
			if p == null or p.alpha <= 0.0 or p.text.is_empty():
				continue
			if p.kind == Kind.VOICE:
				voices.append(p)
				continue
			var rect := _draw_prompt(p, camera, view, scale_, font, avoid, -1.0)
			if rect.size.y > 0.0:
				tops[p.get_parent()] = rect.position.y
		for p in voices:
			_draw_prompt(p, camera, view, scale_, font, avoid, float(tops.get(p.get_parent(), -1.0)))

	## HUD px scale: the player's HUD scale, shrunk on a narrow window.
	static func _scale(view: Vector2) -> float:
		var s := 1.0
		var tree := Engine.get_main_loop() as SceneTree
		var settings := tree.root.get_node_or_null(^"Settings") if tree else null
		if settings:
			s = float(settings.get(&"hud_scale"))
		return clampf(s, 0.75, maxf(0.75, view.x / 900.0))

	func _strip_rect() -> Rect2:
		var hud := canvas.get_tree().get_first_node_in_group(&"island_hud")
		if hud and hud.has_method(&"strip_rect"):
			var r: Rect2 = hud.call(&"strip_rect")
			if r.size.y > 0.0:
				return r.grow(8.0)
		return Rect2()

	## Draws one prompt or spoken line; returns its plate (empty if skipped).
	## `above` > 0: the top of the owner's prompt, which a line sits over.
	func _draw_prompt(p: IslandPrompt, camera: Camera3D, view: Vector2, s: float, font: Font, avoid: Rect2, above: float) -> Rect2:
		var world := p.global_position
		if camera.is_position_behind(world):
			return Rect2()
		var dist := camera.global_position.distance_to(world)
		var a := UiStyle.smooth(p.alpha) * (1.0 - smoothstep(FAR_FADE.x, FAR_FADE.y, dist))
		if a <= 0.005:
			return Rect2()
		var anchor := camera.unproject_position(world)
		var size_ := int(round(UiStyle.SIZE_BODY * s))
		var pad := Vector2(11.0, 7.0) * s
		var rise := (1.0 - UiStyle.smooth(p.alpha)) * 6.0 * s
		var lines := PackedStringArray()
		var key_w := 0.0
		var content := Vector2.ZERO
		if p.kind == Kind.VOICE:
			lines = UiStyle.wrap(font, p.text, size_, VOICE_WIDTH * s, VOICE_LINES)
			for line in lines:
				content.x = maxf(content.x, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x)
			content.y = lines.size() * size_ * 1.35
		else:
			if not p.key.is_empty():
				key_w = UiStyle.key_cap_width(font, p.key, size_) + 8.0 * s
			var fitted := UiStyle.fit(font, p.text, size_, view.x * 0.6)
			lines = PackedStringArray([fitted])
			content = Vector2(key_w + font.get_string_size(fitted, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x, size_ * 1.55)
		var box := content + pad * 2.0
		var bottom := anchor.y + rise
		if above > 0.0:
			bottom = minf(bottom, above - 8.0 * s)
		var tail := 7.0 * s if p.kind == Kind.VOICE else 0.0
		var rect := Rect2(anchor.x - box.x * 0.5, bottom - tail - box.y, box.x, box.y)
		# Inside the screen, whatever the camera does.
		var margin := 12.0 * s
		rect.position.x = clampf(rect.position.x, margin, maxf(margin, view.x - margin - rect.size.x))
		rect.position.y = clampf(rect.position.y, margin, maxf(margin, view.y - margin - rect.size.y))
		# Never over the register strip: below it instead.
		if avoid.size.y > 0.0 and rect.intersects(avoid):
			rect.position.y = avoid.end.y
		var plate := UiStyle.panel(Color(UiStyle.COLOR_PANEL, UiStyle.COLOR_PANEL.a * a), int(8 * s),
			Color(UiStyle.COLOR_BORDER, UiStyle.COLOR_BORDER.a * a))
		canvas.draw_style_box(plate, rect)
		if tail > 0.0:
			# A small tail toward the speaker, when it is right below.
			var tx := clampf(anchor.x, rect.position.x + 14.0 * s, rect.end.x - 14.0 * s)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(tx - tail, rect.end.y), Vector2(tx + tail, rect.end.y),
				Vector2(tx, rect.end.y + tail)]), Color(UiStyle.COLOR_PANEL, UiStyle.COLOR_PANEL.a * a))
		var x := rect.position.x + pad.x
		var y := rect.position.y + pad.y
		if p.kind == Kind.VOICE:
			for i in lines.size():
				canvas.draw_string(font, Vector2(x, y + size_ * (1.0 + 1.35 * i)), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size_,
					Color(UiStyle.COLOR_TEXT, a))
		else:
			var baseline := y + size_ * 1.15
			if key_w > 0.0:
				UiStyle.draw_key_cap(canvas, font, Vector2(x, baseline), p.key, size_, a)
			canvas.draw_string(font, Vector2(x + key_w, baseline), lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size_,
				Color(UiStyle.COLOR_TEXT, a))
		return rect
