shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/island/clay.gdshaderinc"
#include "res://tests/look_next/study.gdshaderinc"
// Look study: the sand under the sea round the island.
uniform vec3 beach_c : source_color = vec3(0.86, 0.71, 0.51);
uniform vec3 deep_c : source_color = vec3(0.10, 0.36, 0.42);
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}
void fragment() {
	if ((CAMERA_VISIBLE_LAYERS & MIRROR) != 0u) discard;
	vec2 p = wp.xz;
	float sd = shore_at(p);
	float nz = fbm(p * 0.55 + 7.0);
	float mid = fbm(p * 1.7 + 13.0);
	float far = length(VERTEX);
	float near = 1.0 - smoothstep(5.0, 16.0, far);
	float rip = 0.5 + 0.5 * sin(sd * 15.0 + 3.5 * mid + 2.0 * nz);
	vec3 c = beach_c * mix(0.92, 1.07, fbm(p * 7.0 + 3.0)) * mix(0.93, 1.04, rip);
	vec2 g = grit(p * 3.1 + 5.0, 0.35);
	c = mix(c, c * mix(0.45, 1.1, g.y), smoothstep(0.02, 0.10, g.x));
	float wet = 1.0 - smoothstep(SEA_Y - 0.01, SEA_Y + 0.05, wp.y);
	c = mix(c, c * vec3(0.66, 0.60, 0.56), wet * 0.75);
	c = mix(c, deep_c, smoothstep(1.5, 8.0, sd + 2.0 * (nz - 0.5)));
	NORMAL = bumped(VERTEX, normalize(NORMAL), (rip * 0.012 + g.x * 0.05) * near);
	float d = max(SEA_Y - wp.y, 0.0);
	float ca = caustic(p * 0.42, TIME * 0.55 + 20.0) * 0.6 + caustic(p * 0.27 + 0.4, TIME * 0.4) * 0.5;
	EMISSION = c * vec3(0.85, 1.0, 0.92) * ca * exp(-d * 0.9) * smoothstep(0.0, 0.10, d) * (look == 2 ? 0.45 : 1.0);
	ALBEDO = c;
	ROUGHNESS = 0.8;
	SPECULAR = 0.1;
}
void light() {
	DIFFUSE_LIGHT += clay_light(dot(NORMAL, LIGHT), ATTENUATION * gobo(wp, TIME), LIGHT_COLOR, look);
}
