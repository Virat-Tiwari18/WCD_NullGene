shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, depth_test_disabled, blend_mix;
#include "res://src/planet/planet.gdshaderinc"
// The stalker's gaze: one soft warm pool laid over the drawn ground.
// The mesh is a fan in local space (x forward). Vertices ride on the highest clay nearby in the vertex shader.
uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D heights : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D cover : filter_linear, repeat_disable, hint_default_white;   // r = metres of cover / 3
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec2 grid = vec2(45.0, 33.0);
uniform vec2 hf_size = vec2(177.0, 129.0);
uniform float blank_y = 0.8;
uniform float half_angle = 0.17;
uniform float reach = 16.0;
uniform float lock_amt = 0.0;
uniform vec3 warm : source_color = vec3(1.0, 0.74, 0.36);
varying vec2 pol;     // x: angle / half, y: range 0..1
varying vec2 wxz;

float hmax(vec2 huv) {
	vec2 e = vec2(2.0) / hf_size;      // about half a metre
	float h = textureLod(heights, huv, 0.0).r;
	h = max(h, textureLod(heights, huv + vec2(e.x, 0.0), 0.0).r);
	h = max(h, textureLod(heights, huv - vec2(e.x, 0.0), 0.0).r);
	h = max(h, textureLod(heights, huv + vec2(0.0, e.y), 0.0).r);
	h = max(h, textureLod(heights, huv - vec2(0.0, e.y), 0.0).r);
	return h;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 huv = ((w.xz + vec2(22.0, 16.0)) * 4.0 + 0.5) / hf_size;
	float s = textureLod(seen, (w.xz + (grid - 1.0) * 0.5 + 0.5) / grid, 0.0).r;
	// ride on the highest clay within half a metre, so ridges cannot cut the pool into patches
	float gy = mix(blank_y, hmax(huv), smoothstep(0.0, 1.0, s));
	pol = UV;
	wxz = w.xz;
	vec3 on = vec3(w.x, gy + 0.16, w.z);
	if (planet_k >= 0.0005) {          // VERTEX too: the depth test below compares against it
		on = planet_point(on);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(on, 1.0)).xyz;
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(on, 1.0);
}

void fragment() {
	float a = abs(pol.x);
	float r = pol.y;
	// fades in from the eye, rounded far end, soft sides
	float radial = smoothstep(0.20, 0.42, r) * (1.0 - smoothstep(0.66, 1.0, r));
	float across = 1.0 - smoothstep(0.35, 1.25, a);
	float core = exp(-pow((r - 0.58) / 0.32, 2.0)) * (1.0 - smoothstep(0.2, 1.0, a));
	float lit = radial * across * (0.55 + 0.45 * core);
	// ground that a ridge really hides stays faintly lit, never cut off
	float cov = texture(cover, ((wxz + vec2(22.0, 16.0)) * 4.0 + 0.5) / hf_size).r;
	lit *= mix(0.80, 1.0, 1.0 - smoothstep(0.10, 0.60, cov));
	float dz = texture(depth_tex, SCREEN_UV).x;
	vec4 sv = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0);
	float scene_z = -sv.z / sv.w;
	float blocked = smoothstep(0.15, 1.2, (-VERTEX.z) - scene_z);
	lit *= mix(1.0, 0.45, blocked);
	ALBEDO = warm;
	ALPHA = clamp(lit, 0.0, 1.0) * mix(0.62, 0.78, lock_amt);
}
