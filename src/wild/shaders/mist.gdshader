shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://src/planet/planet.gdshaderinc"
// One soft layer of the mist: drifting noise, thin at its edges and near the eye. UV.x along the bank (metres), UV.y 0 foot .. 1 top.
uniform vec3 colour : source_color = vec3(0.93, 0.92, 0.89);
uniform float density = 1.0;
uniform float alpha = 0.6;
uniform float drift = 0.1;
uniform float phase = 0.0;
uniform float flat_layer = 0.0;
varying vec3 wp;

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	float t = TIME * drift + phase;
	vec2 p = mix(vec2(UV.x * 0.75, UV.y * 1.7), wp.xz * 0.55, flat_layer);
	float n = noise(p + vec2(t, 0.0)) * 0.62 + noise(p * 2.3 - vec2(t * 1.7, t * 0.3)) * 0.38;
	float shape = mix(1.0 - smoothstep(0.45, 1.0, UV.y - (n - 0.5) * 0.7), 1.0, flat_layer);
	float edge = mix(1.0, smoothstep(0.0, 0.16, UV.y) * (1.0 - smoothstep(0.84, 1.0, UV.y)), flat_layer);
	float near = smoothstep(0.25, 1.6, -VERTEX.z);
	ALBEDO = colour * (0.94 + 0.12 * n);
	ALPHA = clamp(alpha * density * shape * edge * (0.55 + 0.75 * n), 0.0, 1.0) * near;
}
