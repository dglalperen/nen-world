class_name HatsuCapacityPanel
extends Control
## The builder's dark side panel, an inkstone beside the washi: how much of
## the mind the design takes, and how strong it will be.
##
## - Memory capacity: a glass vessel filling with white aura smoke as the
##   design grows. Past the brim it boils over in red, the vessel shakes and
##   the count turns red. Capacity lost to a forgotten ability (story mode)
##   is a scarred band at the top that nothing can fill.
## - Strength: the affinity for the category times the conditions'
##   multiplier, the product large, then what the form's effects come to
##   where HatsuForms gives numbers.
##
## The builder sets the public fields every frame; the panel eases toward them.

const SIZE := Vector2(370, 800)
const VESSEL_RECT := Rect2(40, 150, 86, 330)
## Share of the vessel rect above the brim, where an over-full design spills.
const HEADROOM := 0.16

const VESSEL_SHADER := """
shader_type canvas_item;
// 0..1.3: the smoke's level as a share of the vessel (1 = the brim).
uniform float fill = 0.0;
// 0..1 from the top: capacity scarred away (and about to be).
uniform float scar = 0.0;
uniform float pending = 0.0;
// 0..1: how far past the brim (the smoke reddens and boils).
uniform float over = 0.0;
uniform float headroom = 0.16;
uniform float time_s = 0.0;
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.1 + 3.7) * 0.3 + noise(p * 4.3 + 1.1) * 0.15; }
void fragment() {
	// y: 0 at the vessel's floor, 1 at its brim, above 1 the headroom.
	float y = (1.0 - UV.y) * (1.0 + headroom);
	float x = UV.x;
	bool inside = y <= 1.0;
	// The glass: a round-bottomed tube.
	float half_w = 0.5;
	float bottom = 0.08;
	float r = abs(x - 0.5) / half_w;
	float floor_y = bottom * (1.0 - sqrt(max(0.0, 1.0 - r * r)));
	float walls = smoothstep(0.88, 0.97, r);
	// The smoke: a slow, rising churn under a breathing surface.
	float level = min(fill, 1.0 + over * headroom * 0.85);
	float boil = over * 0.05;
	float surface = level + sin(x * 9.0 + time_s * 2.1) * (0.006 + boil) + (noise(vec2(x * 6.0, time_s * 0.8)) - 0.5) * (0.02 + boil * 2.0);
	float churn = fbm(vec2(x * 3.2, y * 5.0 - time_s * 0.35)) * 0.7 + fbm(vec2(x * 7.0 + time_s * 0.1, y * 11.0 - time_s * 0.9)) * 0.3;
	float body = smoothstep(surface + 0.012, surface - 0.012, y) * smoothstep(floor_y - 0.005, floor_y + 0.01, y);
	// Above the brim only a dome in the middle spills over.
	if (!inside) { body *= smoothstep(0.62, 0.3, abs(x - 0.5) + (y - 1.0) * 1.5); }
	// Wisps rising off the surface.
	float wisps = fbm(vec2(x * 4.0, y * 6.0 - time_s * 0.6)) * exp(-max(y - surface, 0.0) * 14.0) * (1.0 - body);
	wisps *= smoothstep(1.0, 0.85, r) * step(0.01, fill);
	vec3 aura = vec3(0.86, 0.93, 1.0);
	vec3 hot = vec3(0.95, 0.32, 0.24);
	vec3 col = aura * (0.62 + 0.5 * churn);
	col = mix(col, hot * (0.7 + 0.5 * churn), over * smoothstep(0.2, 1.0, y));
	float alpha = body * (0.55 + 0.4 * churn) * (1.0 - walls * 0.5) + wisps * 0.35;
	// Scarred capacity: dark red hatching across the top that nothing fills.
	float scar_from = 1.0 - scar - pending;
	if (inside && y > scar_from) {
		float hatch = step(0.5, fract((x * 2.6 + y * 4.5) * 6.0));
		bool is_pending = y < 1.0 - scar;
		vec3 scar_col = is_pending ? vec3(0.55, 0.12, 0.08) : vec3(0.3, 0.06, 0.05);
		float scar_a = (0.35 + 0.35 * hatch) * (is_pending ? 0.6 + 0.4 * sin(time_s * 4.0) : 1.0);
		col = mix(col, scar_col, scar_a);
		alpha = max(alpha, scar_a);
	}
	// The glass itself: faint walls with a highlight down one side.
	float glass = inside ? walls * 0.35 + exp(-pow((x - 0.24) * 22.0, 2.0)) * 0.08 : 0.0;
	col = mix(col, vec3(0.8, 0.85, 0.95), glass / max(alpha + glass, 0.001));
	COLOR = vec4(col, clamp(alpha + glass, 0.0, 1.0));
}
"""

## Set by the builder.
var capacity_used := 0.0
## What the mind holds now: HatsuDesign.CAPACITY less any scars.
var capacity_total := HatsuDesign.CAPACITY
var scar := 0.0
## Scar a rewrite would add (shown pulsing).
var scar_pending := 0.0
## Breakdown lines: Array of [label, value text].
var breakdown: Array = []
var affinity := 1.0
var multiplier := 1.0
## [label, value] pairs of the form's effects at this strength.
var effects: Array = []
var category := -1
var own_type := 0

var ink: HatsuInk
var _vessel: ColorRect
var _vessel_material: ShaderMaterial
var _shown_used := 0.0
var _shown_strength := 1.0
var _shake := 0.0
var _was_over := false
var _time := 0.0


func _ready() -> void:
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vessel = ColorRect.new()
	_vessel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vessel.position = VESSEL_RECT.position - Vector2(0, VESSEL_RECT.size.y * HEADROOM)
	_vessel.size = Vector2(VESSEL_RECT.size.x, VESSEL_RECT.size.y * (1.0 + HEADROOM))
	_vessel_material = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = VESSEL_SHADER
	_vessel_material.shader = shader
	_vessel_material.set_shader_parameter("headroom", HEADROOM)
	_vessel.material = _vessel_material
	add_child(_vessel)


## Starts the gauge from empty (opening the builder).
func reset() -> void:
	_shown_used = 0.0
	_shown_strength = 1.0
	_was_over = capacity_used > capacity_total


func is_over() -> bool:
	return capacity_used > capacity_total + 0.001


func _process(delta: float) -> void:
	_time += delta
	_shown_used = lerpf(_shown_used, capacity_used, 1.0 - exp(-7.0 * delta))
	_shown_strength = lerpf(_shown_strength, affinity * multiplier, 1.0 - exp(-8.0 * delta))
	var over := is_over()
	if over and not _was_over:
		# Over the brim: a crack of strain.
		_shake = 1.0
		NenSfx.play(&"slab_falter", null, 4.0, 0.8)
	_was_over = over
	_shake = maxf(_shake - delta * 1.6, 0.22 if over else 0.0)
	var jolt := Vector2.ZERO
	if _shake > 0.0:
		jolt = Vector2(sin(_time * 53.0) + sin(_time * 31.0) * 0.6, sin(_time * 47.0 + 1.3) * 0.7) * 3.2 * _shake
	_vessel.position = VESSEL_RECT.position - Vector2(0, VESSEL_RECT.size.y * HEADROOM) + jolt
	var cap := HatsuDesign.CAPACITY
	_vessel_material.set_shader_parameter("fill", _shown_used / cap)
	_vessel_material.set_shader_parameter("over", clampf((_shown_used - capacity_total) / (cap * 0.25), 0.0, 1.0))
	_vessel_material.set_shader_parameter("scar", scar / cap)
	_vessel_material.set_shader_parameter("pending", scar_pending / cap)
	_vessel_material.set_shader_parameter("time_s", _time)
	queue_redraw()


func _draw() -> void:
	if ink == null:
		return
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.045, 0.05, 0.068, 0.97)
	box.set_corner_radius_all(12)
	box.border_color = Color(HatsuInk.AURA, 0.14)
	box.set_border_width_all(1)
	box.shadow_color = Color(0, 0, 0, 0.45)
	box.shadow_size = 18
	box.shadow_offset = Vector2(0, 8)
	draw_style_box(box, Rect2(Vector2.ZERO, SIZE))
	var over := is_over()
	var jolt := _vessel.position - (VESSEL_RECT.position - Vector2(0, VESSEL_RECT.size.y * HEADROOM))
	_draw_capacity(over, jolt)
	_draw_strength()


func _draw_capacity(over: bool, jolt: Vector2) -> void:
	var aura := HatsuInk.AURA
	var dim := HatsuInk.AURA_DIM
	draw_string(ink.kanji, Vector2(30, 70), "記憶", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(aura, 0.9))
	ink.spaced(self, ink.serif, "MEMORY CAPACITY", Vector2(124, 50), 12, 2.5, Color(dim, 0.95))
	draw_string(ink.italic, Vector2(124, 72), "What the mind can hold at once", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(dim, 0.75))
	# The vessel's marks: a tick every quarter, the brim heavier.
	var v := Rect2(VESSEL_RECT.position + jolt, VESSEL_RECT.size)
	var cap := HatsuDesign.CAPACITY
	for i in 5:
		var y := v.end.y - v.size.y * i / 4.0
		var long := i == 4
		draw_line(Vector2(v.end.x + 4, y), Vector2(v.end.x + (16.0 if long else 9.0), y), Color(aura, 0.55 if long else 0.25), 1.4 if long else 1.0, true)
		if i > 0:
			draw_string(ink.serif, Vector2(v.end.x + 20, y + 4), "%d" % roundi(cap * i / 4.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
				Color(dim, 0.55 if not long else 0.85))
	# The brim, and where the scar starts.
	draw_line(Vector2(v.position.x - 6, v.position.y), Vector2(v.end.x + 4, v.position.y), Color(aura, 0.5), 1.5, true)
	if scar + scar_pending > 0.0:
		var scar_y := v.position.y + v.size.y * (scar + scar_pending) / cap
		draw_line(Vector2(v.position.x - 6, scar_y), Vector2(v.end.x + 4, scar_y), Color(0.85, 0.3, 0.25, 0.7), 1.2, true)
		draw_string(ink.italic, Vector2(v.position.x - 4, v.position.y - 8), "scarred", HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			Color(0.9, 0.42, 0.36, 0.85))
	# Boiling over: red smoke runs down the outside of the glass.
	if over:
		var spill := clampf((capacity_used - capacity_total) / (cap * 0.3), 0.15, 1.0)
		for side: float in [-1.0, 1.0]:
			var x0 := v.get_center().x + side * v.size.x * 0.5
			var points := PackedVector2Array()
			var colors := PackedColorArray()
			for i in 13:
				var k := i / 12.0
				points.append(Vector2(x0 + side * (2.0 + sin(k * 7.0 + _time * 3.0 + side) * 2.0), v.position.y + k * v.size.y * spill * 0.7))
				colors.append(Color(0.95, 0.4, 0.32, 0.65 * (1.0 - k)))
			draw_polyline_colors(points, colors, 2.4, true)
	# The count.
	var x := 196.0
	var used_text := "%d" % ceili(_shown_used - 0.05)
	var count_color := Color(0.97, 0.45, 0.38) if over else aura
	var shake := jolt * 0.6
	draw_string(ink.serif, Vector2(x, 236) + shake, used_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64, count_color)
	draw_string(ink.italic, Vector2(x + 2, 262), "of %d" % roundi(capacity_total), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(dim, 0.9))
	var state := "room to spare"
	if over:
		state = "too much to hold"
	elif capacity_used > capacity_total * 0.85:
		state = "close to the brim"
	elif capacity_used <= 0.0:
		state = "empty"
	draw_string(ink.italic, Vector2(x + 2, 284), state, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
		Color(0.97, 0.5, 0.42) if over else Color(dim, 0.8))
	var y := 330.0
	for line: Array in breakdown:
		draw_string(ink.serif, Vector2(x, y), String(line[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(dim, 0.85))
		draw_string(ink.serif, Vector2(x, y), String(line[1]), HORIZONTAL_ALIGNMENT_RIGHT, SIZE.x - x - 26, 13, Color(aura, 0.9))
		y += 22.0


func _draw_strength() -> void:
	var aura := HatsuInk.AURA
	var dim := HatsuInk.AURA_DIM
	var top := 512.0
	# A thin aura line between the halves.
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 31:
		var k := i / 30.0
		points.append(Vector2(26 + (SIZE.x - 52) * k, top + sin(k * 6.0 + _time * 0.6) * 0.8))
		colors.append(Color(aura, 0.3 * sin(k * PI)))
	draw_polyline_colors(points, colors, 1.4, true)
	draw_string(ink.kanji, Vector2(30, top + 52), "威力", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(aura, 0.9))
	ink.spaced(self, ink.serif, "STRENGTH", Vector2(124, top + 32), 12, 2.5, Color(dim, 0.95))
	if category < 0:
		draw_string(ink.italic, Vector2(124, top + 54), "Choose a category first.", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(dim, 0.75))
		return
	draw_string(ink.italic, Vector2(124, top + 54), "of the basic technique", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(dim, 0.75))
	# The product, large, with what it is made of beside it.
	var product := "×%.2f" % _shown_strength
	draw_string(ink.serif, Vector2(30, top + 128), product, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, aura)
	var fx := 210.0
	draw_string(ink.serif, Vector2(fx, top + 94), "affinity", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(dim, 0.85))
	draw_string(ink.serif, Vector2(fx, top + 94), "%d%%" % roundi(affinity * 100.0), HORIZONTAL_ALIGNMENT_RIGHT, SIZE.x - fx - 26, 13,
		Color(aura, 0.9) if affinity > 0.0 else Color(0.97, 0.45, 0.38))
	draw_string(ink.serif, Vector2(fx, top + 116), "conditions", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(dim, 0.85))
	draw_string(ink.serif, Vector2(fx, top + 116), "×%.2f" % multiplier, HORIZONTAL_ALIGNMENT_RIGHT, SIZE.x - fx - 26, 13, Color(aura, 0.9))
	# Two meters: the affinity cap and the conditions' gain toward its limit.
	var meter := Rect2(30, top + 146, SIZE.x - 60, 5)
	draw_rect(meter, Color(aura, 0.08))
	draw_rect(Rect2(meter.position, Vector2(meter.size.x * clampf(affinity, 0.0, 1.0), meter.size.y)), Color(aura, 0.55))
	var gain := (multiplier - 1.0) / HatsuDesign.MAX_CONDITION_GAIN
	var meter2 := Rect2(30, top + 156, SIZE.x - 60, 3)
	draw_rect(meter2, Color(aura, 0.06))
	draw_rect(Rect2(meter2.position, Vector2(meter2.size.x * clampf(gain, 0.0, 1.0), meter2.size.y)), Color(0.95, 0.62, 0.5, 0.7))
	var y := top + 186.0
	if effects.is_empty():
		var line := "Your own category: full strength." if affinity >= 1.0 else \
			"Far from your type, it reaches only %d%% of what it could." % roundi(affinity * 100.0)
		if affinity <= 0.0:
			line = "Beyond your reach entirely."
		ink.wrapped(self, ink.italic, line, Vector2(30, y), SIZE.x - 60, 13, Color(dim, 0.85), 3)
		return
	for effect: Array in effects:
		if y > SIZE.y - 18:
			break
		draw_string(ink.serif, Vector2(30, y), String(effect[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(dim, 0.85))
		draw_string(ink.serif, Vector2(30, y), String(effect[1]), HORIZONTAL_ALIGNMENT_RIGHT, SIZE.x - 56, 13, Color(aura, 0.95))
		y += 21.0
