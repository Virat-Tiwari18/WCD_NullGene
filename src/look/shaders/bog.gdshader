shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/look/shaders/look.gdshaderinc"
// The bog as thick honey. Deep amber, light caught inside, a slow skin on top.
uniform sampler2D biome : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform vec2 grid = vec2(45.0, 33.0);
uniform vec3 shallow : source_color = vec3(0.93, 0.58, 0.15);
uniform vec3 deep : source_color = vec3(0.46, 0.17, 0.05);
varying vec3 wp;
varying vec2 damp;
vec2 to_uv(vec2 xz) { return (xz + (grid - 1.0) * 0.5 + 0.5) / grid; }
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += 0.025 * sin(w.x * 0.8 + TIME * 0.7) * sin(w.z * 0.9 - TIME * 0.5) + 0.012 * sin(w.x * 1.9 + w.z * 1.3 + TIME * 1.1);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}
void fragment() {
	float d = texture(biome, to_uv(wp.xz)).a;
	if (d < 0.015) discard;
	float t = TIME * 0.10;
	vec2 p = wp.xz;
	vec2 q = p + 0.8 * vec2(soft(p * 0.35 + t), soft(p.yx * 0.35 - t + 4.0));
	float swirl = 0.5 + 0.5 * sin(q.x * 2.1 + 9.0 * soft(q * 0.6) + t * 2.0);
	float dm = clamp(smoothstep(0.10, 0.95, d) * 0.85 + (swirl - 0.5) * 0.30, 0.0, 1.0);
	vec3 c = mix(shallow, deep, dm);
	c = mix(c, shallow * 1.06, (1.0 - smoothstep(0.03, 0.12, d)) * 0.55);
	c = in_season(c, 0.25);
	damp = weather(c, 0.75, soft(p * 1.7)) * vec2(0.6, 0.8);
	NORMAL = bumped(VERTEX, normalize(NORMAL), 0.05 * soft(q * 0.9) + 0.012 * soft(q * 3.1 + t * 2.0));
	float fr = 1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	fr *= fr;
	ALBEDO = c;
	EMISSION = c * vec3(1.0, 0.72, 0.35) * 0.16 + mix(vec3(0.95, 0.80, 0.55), look_sky, 0.4) * fr * fr * 0.30 * clamp(grey(look_sky) * 1.4, 0.0, 1.0);
	ROUGHNESS = 0.5;
	SPECULAR = 0.0;
}
void light() {
	float lit = ATTENUATION * sun_on(wp);
	DIFFUSE_LIGHT += LIGHT_COLOR * clay_tone(dot(NORMAL, LIGHT), lit);
	float nh = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
	// a painted gleam with an edge: the mirrored sun itself would burn a hole into the picture
	SPECULAR_LIGHT += LIGHT_COLOR * lit * (min(ggx(nh, 0.20) * 0.006, 0.11) + min(ggx(nh, 0.45) * 0.014, 0.022) + clay_shine(nh, damp) * 0.35);
}
