shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
#include "res://src/planet/planet.gdshaderinc"
// Thin pale ribbons of clay dust that run over the ground the way the wind blows, only where it is strong.
// INSTANCE_CUSTOM: x = phase, y = speed, z = local strength (gale), w = height wobble.
uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D heights : filter_linear, repeat_disable, hint_default_black;   // real clay height, metres
uniform vec2 grid = vec2(45.0, 33.0);
uniform vec2 hf_size = vec2(177.0, 129.0);
uniform float blank_y = 0.8;
uniform float strength = 0.0;
uniform float clock = 0.0;           // runs faster in a gust; summed up on the CPU so a change of speed never makes the ribbons jump
uniform vec2 wind_dir = vec2(0.0, 1.0);
uniform vec3 paint : source_color = vec3(1.0, 0.99, 0.96);
varying float along;
varying float fade;
varying float amt;

float ground_at(vec2 q) {
	vec2 huv = ((q + vec2(22.0, 16.0)) * 4.0 + 0.5) / hf_size;
	float s = textureLod(seen, (q + (grid - 1.0) * 0.5 + 0.5) / grid, 0.0).r;
	return mix(blank_y, textureLod(heights, huv, 0.0).r, smoothstep(0.0, 1.0, s));
}

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = fract(clock * INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x);
	vec2 dir = normalize(wind_dir);
	vec2 side = vec2(-dir.y, dir.x);
	float reach = 12.0;
	vec2 c = o.xz + dir * ((t - 0.5) * reach);
	// a gentle bend, the same for the whole ribbon
	float bend = 0.35 * sin(VERTEX.x * 0.35 + INSTANCE_CUSTOM.x * 20.0);
	vec2 p = c + dir * VERTEX.x + side * (VERTEX.z + bend);
	// one height for the whole streak: the highest clay round its middle, so it floats and never kinks
	float g = ground_at(c);
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7854;
		g = max(g, ground_at(c + vec2(cos(a), sin(a)) * 2.5));
	}
	float y = g + 0.6 + 0.3 * INSTANCE_CUSTOM.w + 0.12 * sin(VERTEX.x * 0.4 + INSTANCE_CUSTOM.x * 9.0);
	along = UV.x;
	fade = smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.8, 1.0, t));
	amt = INSTANCE_CUSTOM.z * smoothstep(0.55, 1.0, textureLod(seen, (c + (grid - 1.0) * 0.5 + 0.5) / grid, 0.0).r);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(planet_point(vec3(p.x, y, p.y)), 1.0);
}

void fragment() {
	float e = pow(max(sin(along * PI), 0.0), 1.5);   // sin(PI) lands just under 0 and pow of that is a black pixel
	float w = max(sin(UV.y * PI), 0.0);
	ALPHA = clamp(e * w * fade * amt * mix(0.22, 0.95, strength), 0.0, 1.0);
	ALBEDO = paint * 1.5;   // lifted like the backdrop, so the tone mapper lands it on white
}
