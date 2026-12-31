shader_type spatial;
render_mode diffuse_burley, specular_disabled;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/look/shaders/look.gdshaderinc"
// The sand under the sea. Not on a layer the mirrored camera sees.
uniform sampler2D coast_r : filter_linear, repeat_enable, hint_default_black;
uniform vec3 beach_c : source_color = vec3(0.86, 0.71, 0.51);
uniform vec3 deep_c : source_color = vec3(0.10, 0.36, 0.42);
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}
void fragment() {
	vec2 p = wp.xz;
	float sd = beyond(coast_r, p);
	float nz = soft(p * 0.55 + 7.0);
	float mid = soft(p * 1.7 + 13.0);
	float near = 1.0 - smoothstep(5.0, 16.0, length(VERTEX));
	float rip = 0.5 + 0.5 * sin(sd * 15.0 + 3.5 * mid + 2.0 * nz);
	vec3 c = beach_c * mix(0.92, 1.07, soft(p * 7.0 + 3.0)) * mix(0.93, 1.04, rip);
	vec2 g = grains(p * 3.1 + 5.0, 0.35);
	c = mix(c, c * mix(0.45, 1.1, g.y), smoothstep(0.02, 0.10, g.x));
	c = mix(c, c * vec3(0.66, 0.60, 0.56), (1.0 - smoothstep(SEA_Y - 0.01, SEA_Y + 0.05, wp.y)) * 0.75);
	c = mix(c, deep_c, smoothstep(1.5, 8.0, sd + 2.0 * (nz - 0.5)));
	NORMAL = bumped(VERTEX, normalize(NORMAL), (rip * 0.012 + g.x * 0.05) * near);
	float d = max(SEA_Y - wp.y, 0.0);
	EMISSION = c * vec3(0.85, 1.0, 0.92) * web(p) * exp(-d * 0.9) * smoothstep(0.0, 0.10, d);
	ALBEDO = c;
	ROUGHNESS = 0.8;
}
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * clay_tone(dot(NORMAL, LIGHT), ATTENUATION * sun_on(wp));
}
