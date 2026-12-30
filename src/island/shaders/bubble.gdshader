shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
// Lazy amber bubbles: swell up out of the bog, hang, and pop away.
uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform vec2 grid = vec2(45.0, 33.0);
uniform vec3 c0 : source_color = vec3(0.95, 0.66, 0.18);
void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = textureLod(seen, (o.xz + (grid - 1.0) * 0.5 + 0.5) / grid, 0.0).r;
	float t = fract(TIME * 0.11 + INSTANCE_CUSTOM.x);
	float grow = smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(0.86, 0.92, t));
	float pop = smoothstep(0.88, 0.9, t) * (1.0 - smoothstep(0.9, 0.93, t));
	float k = (grow + pop * 0.3) * smoothstep(0.85, 1.0, s);
	VERTEX *= k;
	VERTEX.y += 0.05 * k;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}
void fragment() {
	ALBEDO = c0;
	ROUGHNESS = 0.1;
	SPECULAR = 0.8;
	CLEARCOAT = 0.8;
	CLEARCOAT_ROUGHNESS = 0.08;
	EMISSION = c0 * 0.10;
}
