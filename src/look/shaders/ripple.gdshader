shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, blend_mix, depth_draw_never, cull_disabled;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/look/shaders/look.gdshaderinc"
// Slow rings on the wide lake of a water barrier. COLOR.a: fades at the banks.
uniform float calm = 0.0;
uniform vec3 deep_c : source_color = vec3(0.02, 0.27, 0.42);
uniform vec3 mid_c : source_color = vec3(0.05, 0.50, 0.58);
uniform vec3 pale_c : source_color = vec3(0.45, 0.80, 0.78);
varying vec3 wpos;
varying vec2 damp;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	float t = TIME * (calm > 0.5 ? 0.5 : 1.0);
	float rings = 0.0;
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		vec2 cell = vec2(2.1 + fi * 0.3, 2.6 - fi * 0.25);
		vec2 q = wpos.xz + vec2(fi * 1.3, fi * 2.1);
		vec2 id = floor(q / cell);
		vec2 f = (fract(q / cell) - 0.5) * cell;
		float r = fract(sin(dot(id, vec2(12.9, 78.2))) * 43758.5);
		float age = fract(t * 0.16 + r);
		float d = length(f - vec2(r - 0.5, fract(r * 7.0) - 0.5));
		rings = max(rings, (1.0 - smoothstep(0.02, 0.07, abs(d - age * 0.95))) * (1.0 - age));
	}
	float a = lump(wpos.xz * vec2(1.3, 2.1) + vec2(look_t * 0.25, look_t * 0.15));
	float b = lump(wpos.xz * vec2(3.4, 2.6) - vec2(look_t * 0.2, look_t * 0.3) + 7.0);
	NORMAL = bumped(VERTEX, normalize(NORMAL), (a * 0.6 + b * 0.4) * 0.022 + rings * 0.008);
	float fr = 1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	fr = 0.03 + fr * fr * fr * fr * fr;
	damp = vec2(1.4, 0.0);
	// painted in long flat strokes: deep in the middle, greener where the bottom comes up, a lighter stroke here and there
	float strokes = soft(wpos.xz * vec2(1.1, 0.34) + vec2(look_t * 0.012, 0.0));
	vec3 c = mix(deep_c, mid_c, smoothstep(0.36, 0.62, strokes));
	c = mix(c, pale_c, smoothstep(0.66, 0.74, strokes) * 0.55);
	c = mix(pale_c, c, smoothstep(0.25, 0.85, COLOR.a));
	ALBEDO = mix(c, pale_c, rings * 0.7);
	// far off it holds the sky, and the sky is never grey in it
	EMISSION = look_sky * vec3(0.42, 0.74, 0.86) * min(fr, 0.55);
	ALPHA = COLOR.a * 0.96;
	ROUGHNESS = 0.35;
	SPECULAR = 0.05;
}
#include "res://src/look/shaders/light.gdshaderinc"
