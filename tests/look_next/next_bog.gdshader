shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/island/clay.gdshaderinc"
#include "res://tests/look_next/study.gdshaderinc"
// Look study: the bog as thick honey. Deep amber, light caught inside, a slow skin on top.
uniform sampler2D biome : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform vec2 grid = vec2(45.0, 33.0);
uniform vec3 shallow : source_color = vec3(0.98, 0.66, 0.12);
uniform vec3 deep : source_color = vec3(0.52, 0.20, 0.03);
uniform float calm = 0.0;
varying vec3 wp;
vec2 to_uv(vec2 xz) { return (xz + (grid - 1.0) * 0.5 + 0.5) / grid; }
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * (1.0 - calm);
	VERTEX.y += 0.025 * sin(w.x * 0.8 + t * 0.7) * sin(w.z * 0.9 - t * 0.5) + 0.012 * sin(w.x * 1.9 + w.z * 1.3 + t * 1.1);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}
void fragment() {
	float d = texture(biome, to_uv(wp.xz)).a;
	if (d < 0.015) discard;
	float t = TIME * 0.10 * (1.0 - calm);
	vec2 p = wp.xz;
	vec2 q = p + 0.8 * vec2(fbm(p * 0.35 + t), fbm(p.yx * 0.35 - t + 4.0));
	float swirl = 0.5 + 0.5 * sin(q.x * 2.1 + 3.0 * fbm(q * 0.6) * 3.0 + t * 2.0);
	float dm = clamp(smoothstep(0.10, 0.95, d) * 0.85 + (swirl - 0.5) * 0.30, 0.0, 1.0);
	vec3 c = mix(shallow, deep, dm);
	float edge = 1.0 - smoothstep(0.03, 0.12, d);
	c = mix(c, shallow * 1.15, edge * 0.8);
	float h = 0.05 * fbm(q * 0.9) + 0.012 * fbm(q * 3.1 + t * 2.0);
	NORMAL = bumped(VERTEX, normalize(NORMAL), h);
	float fr = pow(1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0), 4.0);
	ALBEDO = c;
	EMISSION = c * vec3(1.0, 0.72, 0.35) * 0.16 + vec3(0.95, 0.80, 0.55) * fr * (look == 2 ? 0.0 : 0.30);
	ROUGHNESS = 0.5;
	SPECULAR = 0.0;
}
void light() {
	float lit = ATTENUATION * gobo(wp, TIME);
	float nl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += clay_light(nl, lit, LIGHT_COLOR, look);
	vec3 h = normalize(LIGHT + VIEW);
	float nh = max(dot(NORMAL, h), 0.0);
	if (look == 2) SPECULAR_LIGHT += LIGHT_COLOR * lit * step(0.985, nh) * 0.5;
	else SPECULAR_LIGHT += LIGHT_COLOR * lit * (ggx(nh, 0.17) * 0.05 + ggx(nh, 0.40) * 0.03);
}
