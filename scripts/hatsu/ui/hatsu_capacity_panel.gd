class_name HatsuCapacityPanel
extends Control
## The builder's dark side panel, an inkstone beside the washi: how much of
## the mind the design takes, what each part of it costs, and how strong
## each part comes out.
##
## - Memory capacity: a glass vessel filling with white aura smoke as the
##   design grows. Past the brim it boils over in red, the vessel shakes and
##   the count turns red. Capacity lost to a forgotten ability (story mode)
##   is a scarred band at the top that nothing can fill. Beside it, `totals`:
##   what each move takes, the tax of holding several, the scars.
## - Below, `rows`: the parts of the move being written (or the moves of the
##   whole ability), each with its strength and the memory it takes; the
##   dearest is marked and says why ("far from your type ×1.80").
##
## The builder sets the public fields every frame; the panel eases toward them.
## The smoke in the vessel and the line between the halves take the
## ability's colour (`aura_color`, HatsuTint); the text stays the panel's
## pale aura white so it reads the same whatever colour is chosen.

const SIZE := Vector2(370, 800)
const VESSEL_RECT := Rect2(38, 116, 78, 262)
## Share of the vessel rect above the brim, where an over-full design spills.
const HEADROOM := 0.16
const ROWS_TOP := 494.0
const ROW_H := 46.0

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
// The ability's colour (HatsuTint): the smoke's hue; its churn whitens it.
uniform vec3 aura = vec3(0.86, 0.93, 1.0);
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
	vec3 hot = vec3(0.95, 0.32, 0.24);
	// Dense churn runs toward white (aura is light), the thin smoke keeps the hue.
	vec3 col = mix(aura, vec3(1.0), churn * 0.35) * (0.62 + 0.5 * churn);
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
## Beside the vessel: Array of [label, value text] (a third element true
## marks the line).
var totals: Array = []
## The lower half's heading and the line under it.
var section_title := ""
var section_line := ""
## The lower half: Array of {name, strength (float, <0 = none), memory
## (float, <0 = none), why, heaviest, bad, value (text instead of numbers)}.
var rows: Array = []
## Shown when there are no rows.
var empty_line := ""
## The ability's colour (HatsuTint.of_design): the vessel's smoke. Eased.
var aura_color := HatsuInk.AURA

var ink: HatsuInk
var _vessel: ColorRect
var _vessel_material: ShaderMaterial
var _shown_used := 0.0
var _shake := 0.0
var _was_over := false
var _time := 0.0
## Eased widths of the rows' cost bars.
var _bars := {}
var _shown_color := HatsuInk.AURA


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
	_bars.clear()
	_was_over = capacity_used > capacity_total


func is_over() -> bool:
	return capacity_used > capacity_total + 0.001


func _process(delta: float) -> void:
	_time += delta
	_shown_used = lerpf(_shown_used, capacity_used, 1.0 - exp(-7.0 * delta))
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
	_shown_color = _shown_color.lerp(aura_color, 1.0 - exp(-6.0 * delta))
	_vessel_material.set_shader_parameter("aura", Vector3(_shown_color.r, _shown_color.g, _shown_color.b))
	var most := 0.01
	for row: Dictionary in rows:
		most = maxf(most, float(row.get("memory", 0.0)))
	for i in rows.size():
		var target := maxf(float(rows[i].get("memory", 0.0)), 0.0) / most
		_bars[i] = lerpf(float(_bars.get(i, 0.0)), target, 1.0 - exp(-9.0 * delta))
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
	_draw_rows()


func _draw_capacity(over: bool, jolt: Vector2) -> void:
	var aura := HatsuInk.AURA
	var dim := HatsuInk.AURA_DIM
	draw_string(ink.kanji, Vector2(28, 64), "記憶", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color(aura, 0.9))
	ink.spaced(self, ink.serif, "MEMORY CAPACITY", Vector2(110, 44), 14, 2.5, Color(dim, 0.95))
	draw_string(ink.italic, Vector2(110, 67), "What the mind can hold at once", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(dim, 0.8))
	# The vessel's marks: a tick every quarter, the brim heavier.
	var v := Rect2(VESSEL_RECT.position + jolt, VESSEL_RECT.size)
	var cap := HatsuDesign.CAPACITY
	for i in 5:
		var y := v.end.y - v.size.y * i / 4.0
		var long := i == 4
		draw_line(Vector2(v.end.x + 4, y), Vector2(v.end.x + (14.0 if long else 8.0), y), Color(aura, 0.55 if long else 0.25), 1.4 if long else 1.0, true)
	# The brim, and where the scar starts.
	draw_line(Vector2(v.position.x - 6, v.position.y), Vector2(v.end.x + 4, v.position.y), Color(aura, 0.5), 1.5, true)
	if scar + scar_pending > 0.0:
		var scar_y := v.position.y + v.size.y * (scar + scar_pending) / cap
		draw_line(Vector2(v.position.x - 6, scar_y), Vector2(v.end.x + 4, scar_y), Color(0.85, 0.3, 0.25, 0.7), 1.2, true)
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
	var x := 150.0
	var used_text := "%d" % ceili(_shown_used - 0.05)
	var count_color := Color(0.97, 0.45, 0.38) if over else aura
	draw_string(ink.serif, Vector2(x, 168) + jolt * 0.6, used_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 58, count_color)
	var of_x := x + ink.width(ink.serif, used_text, 58) + 10.0
	draw_string(ink.italic, Vector2(of_x, 166), "of %d" % roundi(capacity_total), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(dim, 0.9))
	var state := "room to spare"
	if over:
		state = "too much to hold"
	elif capacity_used > capacity_total * 0.85:
		state = "close to the brim"
	elif capacity_used <= 0.0:
		state = "empty"
	draw_string(ink.italic, Vector2(x + 2, 194), state, HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
		Color(0.97, 0.5, 0.42) if over else Color(dim, 0.85))
	var y := 232.0
	for line: Array in totals:
		if y > VESSEL_RECT.end.y + 10.0:
			break
		var marked := line.size() > 2 and bool(line[2])
		draw_string(ink.serif, Vector2(x, y), String(line[0]), HORIZONTAL_ALIGNMENT_LEFT, SIZE.x - x - 70, 15,
			Color(aura, 0.95) if marked else Color(dim, 0.9))
		draw_string(ink.serif, Vector2(x, y), String(line[1]), HORIZONTAL_ALIGNMENT_RIGHT, SIZE.x - x - 24, 16, Color(aura, 0.95))
		if marked:
			draw_line(Vector2(x - 10, y - 5), Vector2(x - 4, y - 5), Color(0.95, 0.55, 0.45, 0.9), 2.0, true)
		y += 25.0


func _draw_rows() -> void:
	var aura := HatsuInk.AURA
	var dim := HatsuInk.AURA_DIM
	var top := 410.0
	# A thin aura line between the halves.
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 31:
		var k := i / 30.0
		points.append(Vector2(26 + (SIZE.x - 52) * k, top + sin(k * 6.0 + _time * 0.6) * 0.8))
		colors.append(Color(_shown_color, 0.4 * sin(k * PI)))
	draw_polyline_colors(points, colors, 1.4, true)
	var title_size := 19
	while title_size > 14 and ink.width(ink.bold, section_title, title_size) > SIZE.x - 60:
		title_size -= 1
	draw_string(ink.bold, Vector2(28, top + 36), section_title, HORIZONTAL_ALIGNMENT_LEFT, SIZE.x - 56, title_size, Color(aura, 0.95))
	draw_string(ink.italic, Vector2(28, top + 60), section_line, HORIZONTAL_ALIGNMENT_LEFT, SIZE.x - 56, 15, Color(dim, 0.85))
	if rows.is_empty():
		ink.wrapped(self, ink.italic, empty_line, Vector2(28, ROWS_TOP + 10), SIZE.x - 56, 15, Color(dim, 0.85), 5)
		return
	var x0 := 28.0
	var strength_x := 236.0
	var memory_x := SIZE.x - 26.0
	draw_string(ink.serif, Vector2(x0, ROWS_TOP - 4), "part", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(dim, 0.7))
	draw_string(ink.serif, Vector2(strength_x - 90, ROWS_TOP - 4), "strength", HORIZONTAL_ALIGNMENT_RIGHT, 90, 14, Color(dim, 0.7))
	draw_string(ink.serif, Vector2(memory_x - 90, ROWS_TOP - 4), "memory", HORIZONTAL_ALIGNMENT_RIGHT, 90, 14, Color(dim, 0.7))
	var y := ROWS_TOP + 6.0
	for i in rows.size():
		if y + ROW_H > SIZE.y - 6.0:
			break
		var row: Dictionary = rows[i]
		var heavy := bool(row.get("heaviest", false))
		var bad := bool(row.get("bad", false))
		var warm := Color(0.97, 0.58, 0.46)
		# The cost bar under the row, as long as its share of the dearest.
		var bar_w := (memory_x - x0) * float(_bars.get(i, 0.0))
		draw_rect(Rect2(x0, y + 26, bar_w, 3), Color(warm, 0.55) if heavy else Color(aura, 0.16))
		var name_text := String(row.get("name", ""))
		var name_size := 17
		while name_size > 13 and ink.width(ink.serif, name_text, name_size) > strength_x - x0 - 70:
			name_size -= 1
		draw_string(ink.serif, Vector2(x0, y + 20), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size,
			Color(0.97, 0.45, 0.38) if bad else Color(aura, 0.95))
		if row.has("value"):
			draw_string(ink.serif, Vector2(x0, y + 20), String(row.value), HORIZONTAL_ALIGNMENT_RIGHT, memory_x - x0, 17, Color(aura, 0.95))
		else:
			var strength := float(row.get("strength", -1.0))
			if strength >= 0.0:
				var s_color := Color(0.97, 0.45, 0.38) if strength <= 0.0 else (Color(aura, 0.95) if strength >= 0.95 else Color(dim, 0.95))
				draw_string(ink.serif, Vector2(strength_x - 90, y + 20), "%d%%" % roundi(strength * 100.0), HORIZONTAL_ALIGNMENT_RIGHT, 90, 17, s_color)
			var memory := float(row.get("memory", -1.0))
			if memory >= 0.0:
				draw_string(ink.serif, Vector2(memory_x - 90, y + 20), "%.1f" % memory, HORIZONTAL_ALIGNMENT_RIGHT, 90, 17,
					warm if heavy else Color(aura, 0.95))
		var why := String(row.get("why", ""))
		if heavy and not why.is_empty():
			why = "dearest: " + why
		elif heavy:
			why = "the dearest part"
		if not why.is_empty():
			draw_string(ink.italic, Vector2(x0, y + 44), why, HORIZONTAL_ALIGNMENT_LEFT, memory_x - x0, 14,
				Color(warm, 0.95) if heavy else Color(dim, 0.85))
		y += ROW_H
