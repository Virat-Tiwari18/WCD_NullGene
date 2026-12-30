shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://src/planet/planet.gdshaderinc"
// Thick glossy amber over the bog, with a slow swell. The clay hides it where the ground is higher.
#include "res://src/island/clay.gdshaderinc"
uniform sampler2D biome : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D tex_bog : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec2 grid = vec2(45.0, 33.0);
uniform vec3 shallow : source_color = vec3(0.97, 0.66, 0.12);
uniform vec3 deep : source_color = vec3(0.70, 0.35, 0.05);
uniform float calm = 0.0;
varying vec3 wp;

vec2 to_uv(vec2 xz) {
	return (xz + (grid - 1.0) * 0.5 + 0.5) / grid;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * (1.0 - calm);
	VERTEX.y += 0.025 * sin(w.x * 0.8 + t * 0.7) * sin(w.z * 0.9 - t * 0.5) + 0.012 * sin(w.x * 1.9 + w.z * 1.3 + t * 1.1);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	vec2 uv = to_uv(wp.xz);
	float d = texture(biome, uv).a;
	if (d < 0.015) discard;
	float t = TIME * 0.10 * (1.0 - calm);
	vec2 p = wp.xz;
	float a = sin(p.x * 1.1 + t * 3.0 + 1.6 * sin(p.y * 0.8 - t)) * sin(p.y * 1.3 - t * 2.0 + 1.2 * sin(p.x * 0.6));
	vec3 tex = texture(tex_bog, p * 0.09 + 0.02 * vec2(sin(t), cos(t))).rgb;
	float depthmix = clamp(smoothstep(0.15, 1.0, d) * 0.8 + 0.10 * a + (fbm(p * 0.4 + t) - 0.5) * 0.3, 0.0, 1.0);
	vec3 c = mix(shallow, deep, depthmix) * mix(vec3(1.0), tex * 1.35, 0.35);
	vec3 n = normalize(NORMAL + 0.10 * vec3(dFdx(a) * 6.0, 0.0, dFdy(a) * 6.0));
	NORMAL = n;
	ALBEDO = c;
	ROUGHNESS = 0.14;
	SPECULAR = 0.65;
	CLEARCOAT = 0.7;
	CLEARCOAT_ROUGHNESS = 0.12;
	EMISSION = c * 0.06;
}
