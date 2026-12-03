class_name ProgressUnlockReveal
extends Control
## The moment a technique is learned: a hanging scroll drops open from its
## rod, an ensō is swept around the centre in one breath of the brush, the
## technique's kanji is brushed inside it, its name settles in beneath with
## a line about what it does, and a red seal is pressed. Then the scroll
## rolls back up and is gone. Unlocks that arrive together queue up.
##
## The kanji is rendered once into a SubViewport (white on transparent) and
## inked by INK_SHADER; the paper is PAPER_SHADER; the ensō and seal are drawn.

signal finished

const SCROLL_SIZE := Vector2(330, 520)
const KANJI_VIEWPORT := Vector2i(300, 300)
const KANJI_RENDER_SIZE := 230
const ENSO_CENTRE := Vector2(165, 196)
const ENSO_RADIUS := 112.0
const INK := Color(0.06, 0.05, 0.06)
const SEAL_RED := Color(0.74, 0.12, 0.09)
const ROD_COLOR := Color(0.2, 0.12, 0.08)

const PAPER_SHADER := """
shader_type canvas_item;
uniform vec2 size = vec2(330.0, 520.0);
uniform float open = 1.0;
uniform float fade = 1.0;
uniform vec4 paper : source_color = vec4(0.95, 0.925, 0.86, 1.0);
uniform vec4 aged : source_color = vec4(0.82, 0.75, 0.62, 1.0);
uniform vec4 mount : source_color = vec4(0.27, 0.3, 0.33, 1.0);
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 p = UV * size;
	// Unrolled down to `open` of the height.
	if (UV.y > open) { discard; }
	// Silk mounting around a paper panel.
	float border = 16.0;
	bool inner = p.x > border && p.x < size.x - border && p.y > border + 10.0 && p.y < size.y - border - 6.0;
	float fibres = noise(vec2(p.x * 0.5, p.y * 0.04)) * 0.5 + noise(vec2(p.x * 0.04, p.y * 0.7)) * 0.5;
	float mottle = noise(p * 0.018);
	vec3 col;
	if (inner) {
		col = paper.rgb * (0.95 + 0.07 * fibres) - 0.035 * mottle;
		float to_edge = min(min(p.x - border, size.x - border - p.x), min(p.y - border - 10.0, size.y - border - 6.0 - p.y));
		col = mix(col, aged.rgb, (1.0 - smoothstep(0.0, 40.0, to_edge)) * 0.4);
	} else {
		// Woven silk: fine cross threads and a soft sheen.
		float weave = sin(p.x * 2.2) * sin(p.y * 2.2) * 0.5 + 0.5;
		col = mount.rgb * (0.88 + 0.12 * weave + 0.06 * fibres);
		col += vec3(0.05) * smoothstep(0.4, 1.0, sin(UV.x * 3.14159));
	}
	// The roll's edge: a soft shadow just above the unrolled bottom.
	float rim = smoothstep(open - 0.04, open, UV.y);
	col *= 1.0 - rim * 0.3;
	COLOR = vec4(col, fade);
}
"""

const INK_SHADER := """
shader_type canvas_item;
// 0..1: how much of the character the brush has written.
uniform float progress = 0.0;
uniform float fade = 1.0;
uniform vec4 ink : source_color = vec4(0.06, 0.05, 0.06, 1.0);
float hash(vec2 p) { p = fract(p * vec2(234.34, 435.345)); p += dot(p, p + 34.23); return fract(p.x * p.y); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	float n1 = noise(UV * 38.0);
	float n2 = noise(UV * 70.0);
	// Ink bleeding into the fibres: a ragged, slightly swollen edge.
	vec2 jitter = (vec2(n1, n2) - 0.5) * px * 4.0;
	float a = texture(TEXTURE, UV + jitter).a;
	float soak = 0.0;
	for (int i = 0; i < 4; i++) {
		float ang = float(i) * 1.5708 + n1;
		soak += texture(TEXTURE, UV + vec2(cos(ang), sin(ang)) * px * 3.5).a;
	}
	soak *= 0.25;
	float body = smoothstep(0.25, 0.55, a * 0.6 + soak * 0.4 + (n2 - 0.5) * 0.12);
	// Written top-left to bottom-right behind a wet, ragged front.
	float order = UV.y * 0.7 + UV.x * 0.3 + (n1 - 0.5) * 0.18;
	float front = progress * 1.25 - 0.1;
	float written = smoothstep(order, order + 0.04, front);
	float wet = 1.0 - smoothstep(0.0, 0.3, front - order);
	// Dry-brush: streaks along the stroke where it thins out.
	float streak = noise(vec2(UV.x * 7.0 + UV.y * 2.0, UV.y * 90.0 - UV.x * 20.0));
	float edge = 1.0 - smoothstep(0.3, 0.7, soak);
	float dry = smoothstep(0.6, 0.9, streak) * edge;
	vec3 col = mix(ink.rgb * 1.8 + 0.05, ink.rgb, smoothstep(0.3, 0.9, soak));
	col = mix(col, ink.rgb * 0.5, wet * 0.6);
	COLOR = vec4(col, body * written * (1.0 - dry * 0.8) * fade);
}
"""

@export_group("Timing (s)")
@export var unroll_time := 0.55
@export var enso_delay := 0.35
@export var enso_time := 0.75
@export var brush_time := 0.9
@export var hold_time := 2.2
@export var roll_up_time := 0.5

var _queue: Array[int] = []
var _time := -1.0
var _technique := 0
var _paper: ColorRect
var _paper_material: ShaderMaterial
var _ink: TextureRect
var _ink_material: ShaderMaterial
var _viewport: SubViewport
var _kanji_label: Label
var _overlay: Control
var _kanji_font := SystemFont.new()
var _serif := SystemFont.new()
var _serif_italic := SystemFont.new()
var _rng := RandomNumberGenerator.new()
## Per-reveal brush character: bristle offsets and ink per bristle.
var _bristles: Array[Vector2] = []
var _enso_start := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = SCROLL_SIZE
	pivot_offset = SCROLL_SIZE * 0.5
	_kanji_font.font_names = PackedStringArray(["Hiragino Mincho ProN", "Yu Mincho", "Noto Serif CJK JP", "MS Mincho"])
	_kanji_font.font_weight = 700
	_serif.font_names = PackedStringArray(["Baskerville", "Palatino", "Georgia", "Times New Roman"])
	_serif.multichannel_signed_distance_field = true
	_serif_italic.font_names = _serif.font_names
	_serif_italic.font_italic = true
	_serif_italic.multichannel_signed_distance_field = true

	_viewport = SubViewport.new()
	_viewport.size = KANJI_VIEWPORT
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_kanji_label = Label.new()
	_kanji_label.add_theme_font_override("font", _kanji_font)
	_kanji_label.add_theme_font_size_override("font_size", KANJI_RENDER_SIZE)
	_kanji_label.add_theme_color_override("font_color", Color.WHITE)
	_kanji_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kanji_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_kanji_label.size = Vector2(KANJI_VIEWPORT)
	_viewport.add_child(_kanji_label)

	_paper = ColorRect.new()
	_paper.size = SCROLL_SIZE
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_material = ShaderMaterial.new()
	_paper_material.shader = _shader(PAPER_SHADER)
	_paper_material.set_shader_parameter("size", SCROLL_SIZE)
	_paper.material = _paper_material
	add_child(_paper)

	# Everything drawn by hand on the paper (ensō, text, seal) sits on this,
	# between the paper and the ink of the kanji.
	_overlay = Control.new()
	_overlay.size = SCROLL_SIZE
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

	_ink = TextureRect.new()
	_ink.texture = _viewport.get_texture()
	_ink.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ink.stretch_mode = TextureRect.STRETCH_SCALE
	_ink.size = Vector2(KANJI_VIEWPORT) * 0.62
	_ink.position = ENSO_CENTRE - _ink.size * 0.5 + Vector2(0, 4)
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink_material = ShaderMaterial.new()
	_ink_material.shader = _shader(INK_SHADER)
	_ink_material.set_shader_parameter("ink", INK)
	_ink.material = _ink_material
	add_child(_ink)
	visible = false


## Codes for the awakening moment (queued like a technique).
const AWAKENED_SLOW := -1
const AWAKENED_FORCED := -2


## Queues the reveal of `technique` (NenProgress.Technique), or of the nodes
## opening (AWAKENED_SLOW / AWAKENED_FORCED).
func play(technique: int) -> void:
	_queue.append(technique)
	if _time < 0.0:
		_next()


func is_playing() -> bool:
	return _time >= 0.0


## Seconds one reveal takes from start to gone.
func duration() -> float:
	return _brush_end() + 1.1 + hold_time + roll_up_time


func _brush_end() -> float:
	return unroll_time + enso_delay + enso_time * 0.6 + brush_time


func _next() -> void:
	if _queue.is_empty():
		_time = -1.0
		visible = false
		finished.emit()
		return
	_technique = _queue.pop_front()
	_kanji_label.text = _kanji()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_rng.seed = 1931 + _technique * 77
	_bristles.clear()
	for i in 9:
		_bristles.append(Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.55, 1.0)))
	_enso_start = _rng.randf_range(-2.2, -1.6)
	_time = 0.0
	visible = true
	_apply()


func _process(delta: float) -> void:
	if _time < 0.0:
		return
	_time += delta
	_apply()
	if _time >= duration():
		_next()


func _apply() -> void:
	var t := _time
	var roll_start := duration() - roll_up_time
	var open := _ease_out(_window(t, 0.0, unroll_time))
	var closing := _window(t, roll_start, duration())
	open *= 1.0 - _ease_in(closing)
	var fade := 1.0 - smoothstep(0.6, 1.0, closing)
	_paper_material.set_shader_parameter("open", maxf(open, 0.001))
	_paper_material.set_shader_parameter("fade", fade)
	var brush := _window(t, unroll_time + enso_delay + enso_time * 0.6, _brush_end())
	_ink_material.set_shader_parameter("progress", _ease_in_out(brush))
	_ink_material.set_shader_parameter("fade", fade * _covered(_ink.position.y + _ink.size.y * 0.5, open))
	# The whole scroll drops in a touch and sways once as it opens.
	var sway := sin(clampf(t / 1.2, 0.0, 1.0) * PI * 2.0) * (1.0 - clampf(t / 1.2, 0.0, 1.0)) * 0.012
	rotation = sway
	position.y = _base_y - 14.0 * (1.0 - _ease_out(_window(t, 0.0, 0.4)))
	_overlay.queue_redraw()
	queue_redraw()


var _base_y := 0.0


## Where the scroll hangs (its top-left), set by the owner.
func place(at: Vector2) -> void:
	position = at
	_base_y = at.y


## 1 once the unrolled paper reaches `y`, fading in as it passes.
func _covered(y: float, open: float) -> float:
	return smoothstep(y - 30.0, y + 10.0, open * SCROLL_SIZE.y)


func _draw() -> void:
	if _time < 0.0:
		return
	var open := _paper_material.get_shader_parameter("open") as float
	var fade := _paper_material.get_shader_parameter("fade") as float
	# Shadow behind the hanging scroll.
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color(0, 0, 0, 0)
	shadow.shadow_color = Color(0, 0, 0, 0.4 * fade)
	shadow.shadow_size = 20
	shadow.shadow_offset = Vector2(6, 10)
	draw_style_box(shadow, Rect2(Vector2(10, 8), Vector2(SCROLL_SIZE.x - 20, maxf(SCROLL_SIZE.y * open - 12, 4))))


func _draw_overlay() -> void:
	if _time < 0.0:
		return
	var t := _time
	var open := _paper_material.get_shader_parameter("open") as float
	var fade := _paper_material.get_shader_parameter("fade") as float
	var bottom := open * SCROLL_SIZE.y

	_draw_enso(_window(t, unroll_time + enso_delay, unroll_time + enso_delay + enso_time), fade * _covered(ENSO_CENTRE.y + ENSO_RADIUS, open))

	# Name and line, once the kanji is written.
	var end := _brush_end()
	var name_in := _ease_out(_window(t, end, end + 0.6))
	var name := _title()
	var spacing := lerpf(14.0, 7.0, name_in)
	var text_alpha := name_in * fade * _covered(360, open)
	_draw_spaced(name, Vector2(SCROLL_SIZE.x * 0.5, 352 + (1.0 - name_in) * 6.0), 30, spacing, Color(INK, text_alpha))
	var line_in := _ease_out(_window(t, end + 0.35, end + 1.0))
	var learned_alpha := line_in * fade * _covered(380, open)
	_overlay.draw_string(_serif, Vector2(0, 378), "— nodes opened —" if _technique < 0 else "— technique learned —",
		HORIZONTAL_ALIGNMENT_CENTER, SCROLL_SIZE.x, 13, Color(0.45, 0.16, 0.1, learned_alpha))
	_draw_wrapped(_line(), Vector2(42, 410), SCROLL_SIZE.x - 84, 15,
		Color(0.25, 0.21, 0.18, line_in * fade * _covered(430, open)))

	# The seal is pressed in the lower corner: drops in large, lands, settles.
	var seal_t := _window(t, end + 0.75, end + 0.98)
	if seal_t > 0.0:
		var land := clampf((t - end - 0.98) * 16.0, 0.0, PI)
		var scale_now := lerpf(1.7, 1.0, _ease_out(seal_t)) * (1.0 + 0.07 * sin(land))
		var seal_alpha := minf(seal_t * 3.0, 1.0) * fade * _covered(470, open)
		_draw_seal(Vector2(SCROLL_SIZE.x - 66, 452), 36.0 * scale_now, seal_alpha)

	# Rods: one fixed at the top, one riding the unrolled bottom.
	_draw_rod(Vector2(SCROLL_SIZE.x * 0.5, 6), fade, true)
	_draw_rod(Vector2(SCROLL_SIZE.x * 0.5, bottom), fade, false)


## One sweep of a loaded brush round the centre: thick where it lands, thinning
## and breaking into dry bristle streaks toward the tail, a gap left open.
func _draw_enso(progress: float, alpha: float) -> void:
	if progress <= 0.0 or alpha <= 0.0:
		return
	var sweep := TAU * 0.9 * _ease_out(progress)
	var steps := int(110.0 * sweep / TAU) + 2
	for b in _bristles.size():
		var bristle := _bristles[b]
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for i in steps:
			var k := float(i) / (steps - 1)
			var angle := _enso_start + sweep * k
			var along := sweep * k / (TAU * 0.9)
			# Pressure: lands heavy, lifts at the tail.
			var width := lerpf(13.0, 3.0, pow(along, 1.4))
			var wobble := sin(angle * 3.0 + _technique) * 3.0 + sin(angle * 7.0) * 1.2
			var r := ENSO_RADIUS + wobble + bristle.x * width * 0.5
			points.append(ENSO_CENTRE + Vector2(cos(angle), sin(angle)) * r)
			# Each bristle runs dry at its own point along the stroke.
			var dry := smoothstep(bristle.y - 0.25, bristle.y, along)
			colors.append(Color(INK, alpha * (1.0 - dry) * lerpf(0.75, 0.95, bristle.y)))
		_overlay.draw_polyline_colors(points, colors, 2.4, true)


func _draw_seal(centre: Vector2, side: float, alpha: float) -> void:
	var rect := Rect2(centre - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(SEAL_RED, alpha * 0.92)
	box.set_corner_radius_all(4)
	_overlay.draw_style_box(box, rect)
	_overlay.draw_rect(rect.grow(-3), Color(0.98, 0.9, 0.85, 0.8 * alpha), false, 1.3)
	_overlay.draw_string(_kanji_font, Vector2(rect.position.x, rect.position.y + side * 0.76), "得",
		HORIZONTAL_ALIGNMENT_CENTER, side, int(side * 0.66), Color(0.99, 0.93, 0.88, alpha))


func _draw_rod(centre: Vector2, alpha: float, top: bool) -> void:
	var width := SCROLL_SIZE.x + 16.0
	var rect := Rect2(centre.x - width * 0.5, centre.y - 6.0, width, 12.0)
	var rod := StyleBoxFlat.new()
	rod.bg_color = Color(ROD_COLOR, alpha)
	rod.set_corner_radius_all(6)
	_overlay.draw_style_box(rod, rect)
	_overlay.draw_line(rect.position + Vector2(6, 3), Vector2(rect.end.x - 6, rect.position.y + 3), Color(1, 0.85, 0.7, 0.18 * alpha), 1.5)
	for side: float in [-1.0, 1.0]:
		_overlay.draw_circle(Vector2(centre.x + side * (width * 0.5 + 3.0), centre.y), 7.0, Color(0.12, 0.07, 0.05, alpha), true, -1.0, true)
	if top:
		# The cord it hangs from.
		_overlay.draw_line(Vector2(centre.x - 40, centre.y - 4), Vector2(centre.x, centre.y - 26), Color(0.4, 0.3, 0.2, alpha), 1.5, true)
		_overlay.draw_line(Vector2(centre.x + 40, centre.y - 4), Vector2(centre.x, centre.y - 26), Color(0.4, 0.3, 0.2, alpha), 1.5, true)


## Letter-spaced, centred text (the name settles from wide to its spacing).
func _draw_spaced(text: String, centre: Vector2, font_size: int, spacing: float, color: Color) -> void:
	if color.a <= 0.0:
		return
	var widths: Array[float] = []
	var total := 0.0
	for ch in text:
		var w := _serif.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		widths.append(w)
		total += w + spacing
	total -= spacing
	var x := centre.x - total * 0.5
	for i in text.length():
		_overlay.draw_string(_serif, Vector2(x, centre.y), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		x += widths[i] + spacing


func _draw_wrapped(text: String, at: Vector2, width: float, font_size: int, color: Color) -> void:
	if color.a <= 0.0:
		return
	var words := text.split(" ")
	var line := ""
	var y := at.y
	for word in words:
		var attempt := word if line.is_empty() else line + " " + word
		if _serif_italic.get_string_size(attempt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width and not line.is_empty():
			_overlay.draw_string(_serif_italic, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)
			y += font_size + 4
			line = word
		else:
			line = attempt
	if not line.is_empty():
		_overlay.draw_string(_serif_italic, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)


func _kanji() -> String:
	return "念" if _technique < 0 else NenProgress.TECHNIQUE_KANJI[_technique]


func _title() -> String:
	return "AWAKENED" if _technique < 0 else (NenProgress.TECHNIQUE_NAMES[_technique] as String).to_upper()


func _line() -> String:
	match _technique:
		AWAKENED_SLOW: return "Slowly, like a breath let out, the aura began to flow."
		AWAKENED_FORCED: return "Forced open, the aura pours out like steam. Hold it, or it runs dry."
	return NenProgress.TECHNIQUE_LINES[_technique]


static func _shader(code: String) -> Shader:
	var shader := Shader.new()
	shader.code = code
	return shader


static func _window(t: float, from: float, to: float) -> float:
	return clampf((t - from) / maxf(to - from, 0.0001), 0.0, 1.0)


static func _ease_out(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


static func _ease_in(x: float) -> float:
	return x * x * x


static func _ease_in_out(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)
