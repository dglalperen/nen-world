// Pause menu backdrop: the frozen game, blurred and darkened behind the panel.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_lod = 3.0;
uniform float darken = 0.42;
uniform vec3 tint : source_color = vec3(0.02, 0.03, 0.05);
// 0..1, eased by the menu when it opens.
uniform float fade = 1.0;

void fragment() {
	vec3 sharp = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	vec3 blurred = textureLod(screen_tex, SCREEN_UV, blur_lod * fade).rgb;
	vec2 d = SCREEN_UV - 0.5;
	float vignette = 1.0 - dot(d, d) * 0.9;
	vec3 dimmed = blurred * darken * vignette + tint;
	COLOR = vec4(mix(sharp, dimmed, fade), 1.0);
}
