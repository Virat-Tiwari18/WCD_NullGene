shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;
#include "res://src/planet/planet.gdshaderinc"
// The shriek's echo: a ring of light that runs over the land once. The mesh is a flat sheet, riding the drawn ground in the vertex shader.
uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D heights : filter_linear, repeat_disable, hint_default_black;
uniform vec2 grid = vec2(45.0, 33.0);
uniform vec2 hf_size = vec2(177.0, 129.0);
uniform float blank_y = 0.8;
uniform float radius = 0.0;
uniform float strength = 1.0;
varying float dist;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 huv = ((w.xz + vec2(22.0, 16.0)) * 4.0 + 0.5) / hf_size;
	float s = textureLod(seen, (w.xz + (grid - 1.0) * 0.5 + 0.5) / grid, 0.0).r;
	float gy = mix(blank_y, textureLod(heights, huv, 0.0).r, smoothstep(0.0, 1.0, s));
	dist = length(VERTEX.xz);
	VERTEX.y = gy + 0.06 - (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).y;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	float band = exp(-pow((dist - radius) / 0.35, 2.0)) + 0.35 * exp(-pow((dist - radius + 0.9) / 0.5, 2.0));
	ALBEDO = vec3(1.0, 0.97, 0.85);
	ALPHA = clamp(band * strength, 0.0, 0.85);
}
