shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, blend_mix, depth_draw_never, cull_disabled;
#include "res://src/planet/planet.gdshaderinc"
// Slow rings on the wide lake of a water barrier. COLOR.a: fades at the banks.
uniform float calm = 0.0;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	float t = TIME * (calm > 0.5 ? 0.5 : 1.0);
	float rings = 0.0;
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		vec2 cell = vec2(2.1 + fi * 0.3, 2.6 - fi * 0.25);
		vec2 q = wp.xz + vec2(fi * 1.3, fi * 2.1);
		vec2 id = floor(q / cell);
		vec2 f = (fract(q / cell) - 0.5) * cell;
		float r = fract(sin(dot(id, vec2(12.9, 78.2))) * 43758.5);
		float age = fract(t * 0.16 + r);
		float d = length(f - vec2(r - 0.5, fract(r * 7.0) - 0.5));
		rings = max(rings, (1.0 - smoothstep(0.02, 0.07, abs(d - age * 0.95))) * (1.0 - age));
	}
	ALBEDO = mix(vec3(0.0, 0.25, 0.36), vec3(0.62, 0.84, 0.86), rings);
	ALPHA = COLOR.a * clamp(0.95 + rings * 0.05, 0.0, 1.0);
	ROUGHNESS = 0.35;
	SPECULAR = 0.05;
}
