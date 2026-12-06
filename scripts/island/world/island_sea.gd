class_name IslandSea
extends Node3D
## The sea all round the island, in the valley's water look (world_water
## shader, still-water mode: clear and dark, the sky in it, ripples, rain
## rings), soft where it laps the beach: each vertex carries how deep the
## water is there, which the shader fades the edge by. A grid over the
## island's waters (skipping dry land, so nothing is drawn under the hills)
## and a broad ring out to the horizon.
##
## And the island's one hint at what it is: a seam of pale aura standing on
## the horizon all round, very faint, breathing slowly. The island is a
## Hatsu; this is its edge. It fades by day's light and under rain, and on
## Low it is a single band without the drifting noise.

const CELL := 4.0
const NEAR_HALF := 208.0
const FAR := 3800.0
const SEAM_RADIUS := 2600.0
const SEAM_HEIGHT := 150.0

var material: ShaderMaterial
var seam_material: ShaderMaterial


func _ready() -> void:
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/world_water.gdshader")
	material.set_shader_parameter("ripple_normal", ValleyWater._ripple_texture())
	material.set_shader_parameter("still", 1.0)
	material.set_shader_parameter("deep_color", Color(0.012, 0.045, 0.07))
	material.set_shader_parameter("shallow_color", Color(0.07, 0.16, 0.16))
	material.set_shader_parameter("clarity", 0.86)
	material.set_shader_parameter("flow_speed", 0.3)
	material.set_shader_parameter("edge_soft", 0.3)
	var near := MeshInstance3D.new()
	near.name = "Sea"
	near.mesh = _near_mesh()
	near.material_override = material
	near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(near)
	var far := MeshInstance3D.new()
	far.name = "OpenSea"
	far.mesh = _far_mesh()
	far.material_override = material
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(far)
	# The seabed past the height grid: flat and dark, under everything.
	var bed := MeshInstance3D.new()
	bed.name = "Seabed"
	var plane := PlaneMesh.new()
	plane.size = Vector2(FAR * 2.0, FAR * 2.0)
	bed.mesh = plane
	var bed_mat := StandardMaterial3D.new()
	bed_mat.albedo_color = Color(0.05, 0.06, 0.05)
	bed_mat.roughness = 1.0
	bed.material_override = bed_mat
	bed.position.y = IslandLayout.SEA_FLOOR - 0.4
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bed)
	_build_seam()


## The grid over the island's waters: a quad wherever any corner is below
## the waterline (plus a margin), each vertex's red = how deep it is.
func _near_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int(NEAR_HALF * 2.0 / CELL)
	var depth := PackedFloat32Array()
	depth.resize((n + 1) * (n + 1))
	for j in n + 1:
		for i in n + 1:
			var x := -NEAR_HALF + i * CELL
			var z := -NEAR_HALF + j * CELL
			depth[j * (n + 1) + i] = -IslandLayout.land_height(x, z)
	for j in n:
		for i in n:
			var k := j * (n + 1) + i
			var corners := [k, k + 1, k + n + 2, k + n + 1]
			var wet := false
			for c: int in corners:
				if depth[c] > -0.6:
					wet = true
			if not wet:
				continue
			var pts := [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]
			for idx: int in [0, 1, 2, 0, 2, 3]:
				var p: Vector2 = pts[idx]
				var d: float = depth[corners[idx]]
				st.set_color(Color(clampf(d / 1.4, 0.0, 1.0), 0, 0))
				st.set_normal(Vector3.UP)
				var w := Vector3(-NEAR_HALF + p.x * CELL, 0.0, -NEAR_HALF + p.y * CELL)
				st.set_uv(Vector2(w.x, w.z))
				st.add_vertex(w)
	st.index()
	return st.commit()


## A square ring from the grid's edge out to FAR, all deep water.
func _far_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := NEAR_HALF
	var b := FAR
	var rects := [Rect2(-b, -b, 2.0 * b, b - a), Rect2(-b, a, 2.0 * b, b - a), Rect2(-b, -a, b - a, 2.0 * a), Rect2(a, -a, b - a, 2.0 * a)]
	for r: Rect2 in rects:
		var q := [Vector3(r.position.x, 0, r.position.y), Vector3(r.end.x, 0, r.position.y), Vector3(r.end.x, 0, r.end.y), Vector3(r.position.x, 0, r.end.y)]
		for idx: int in [0, 1, 2, 0, 2, 3]:
			var v: Vector3 = q[idx]
			st.set_color(Color(1, 0, 0))
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v.x, v.z))
			st.add_vertex(v)
	return st.commit()


# --- The seam on the horizon ----------------------------------------------------------------

const SEAM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float strength = 0.0;
uniform float detail = 1.0;
uniform vec3 tint : source_color = vec3(0.86, 0.92, 1.0);

void fragment() {
	// UV.x runs round the ring (0..1), UV.y up it (0 at the sea).
	float band = exp(-pow((UV.y - 0.06) / 0.05, 2.0)) * 0.8 + exp(-pow(UV.y / 0.3, 2.0)) * 0.25;
	float drift = texture(noise_tex, vec2(UV.x * 18.0 + TIME * 0.002, UV.y * 2.0 - TIME * 0.01)).r;
	float shimmer = mix(1.0, 0.35 + 1.1 * drift, detail);
	float breathe = 0.82 + 0.18 * sin(TIME * 0.21 + UV.x * 40.0);
	ALBEDO = tint * band * shimmer * breathe * strength;
}
"""

func _build_seam() -> void:
	var shader := Shader.new()
	shader.code = SEAM_SHADER
	seam_material = ShaderMaterial.new()
	seam_material.shader = shader
	var noise := NoiseTexture2D.new()
	noise.width = 256
	noise.height = 64
	noise.seamless = true
	noise.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.seed = 404
	fn.frequency = 0.03
	fn.fractal_octaves = 3
	noise.noise = fn
	seam_material.set_shader_parameter("noise_tex", noise)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 128
	for s in segments:
		var a0 := TAU * s / segments
		var a1 := TAU * (s + 1) / segments
		var p0 := Vector3(cos(a0), 0, sin(a0)) * SEAM_RADIUS
		var p1 := Vector3(cos(a1), 0, sin(a1)) * SEAM_RADIUS
		var q := [[p0, Vector2(float(s) / segments, 0)], [p1, Vector2(float(s + 1) / segments, 0)],
			[p1 + Vector3.UP * SEAM_HEIGHT, Vector2(float(s + 1) / segments, 1)], [p0 + Vector3.UP * SEAM_HEIGHT, Vector2(float(s) / segments, 1)]]
		for idx: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(q[idx][1])
			st.add_vertex(q[idx][0] + Vector3.DOWN * 4.0)
	var seam := MeshInstance3D.new()
	seam.name = "Seam"
	seam.mesh = st.commit()
	seam.material_override = seam_material
	seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	seam.extra_cull_margin = 100.0
	add_child(seam)
	_apply_quality()
	var settings := get_node_or_null(^"/root/Settings")
	if settings and settings.has_signal(&"changed"):
		settings.changed.connect(_apply_quality)


func _apply_quality() -> void:
	seam_material.set_shader_parameter("detail", 0.0 if GraphicsQuality.level(&"effects") == GraphicsQuality.LOW else 1.0)


func _process(_delta: float) -> void:
	# Faint by day, a little clearer at dusk and night; rain hides it.
	var night := WorldTime.night_now() if WorldTime.current else 0.0
	var rain := WorldWeather.sky_state().x if WorldWeather.current else 0.0
	seam_material.set_shader_parameter("strength", lerpf(0.05, 0.16, night) * (1.0 - 0.7 * rain))
