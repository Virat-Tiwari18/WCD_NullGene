shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back, shadows_disabled;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/creature/shaders/clay_surface.gdshaderinc"
#define dent dent_fn
#include "res://src/island/clay.gdshaderinc"
#undef dent
#include "res://tests/look_next/study.gdshaderinc"
// Look study: one of the thin layers a short coat is made of. level 0..1 from the skin outwards.
uniform float level = 0.5;
uniform float long = 0.055;                // in the animal's own units
uniform vec2 where = vec2(0.42, 0.80);    // how far up the back it begins
instance uniform float hurt = 0.0;
instance uniform float dark = 0.0;
varying vec3 rest;
varying vec3 rest_n;
varying float hair;
varying vec3 wpos;

float where_fur(vec3 r, vec3 n, vec4 col, float w) {
	float up = n.y * 0.5 + 0.5;
	return smoothstep(where.x, where.y, up) * (1.0 - min(w * 3.0, 1.0)) * (1.0 - col.g) * (1.0 - col.a) * (1.0 - smoothstep(0.0, 0.05, col.b));
}

void vertex() {
	rest = CUSTOM0.xyz;
	rest_n = CUSTOM1.xyz * 2.0 - 1.0;
	hair = where_fur(rest, normalize(rest_n), COLOR, CUSTOM0.w);
	vec3 back = (vec4(0.0, -0.25, 0.8, 0.0)).xyz;
	VERTEX += (normalize(NORMAL) + back * level * 0.9) * long * level * hair;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	vec3 rn = normalize(rest_n);
	vec3 d = cells3(rest * 34.0);
	float r = mix(0.62, 0.10, level) * mix(0.75, 1.15, d.z);
	if (hair < 0.05 || d.x > r * smoothstep(0.0, 0.5, hair + 0.1) || level > hair * mix(0.7, 1.1, d.z)) discard;
	float mark = pattern_at(rest * 0.75) * (1.0 - COLOR.g);
	vec3 c = mix(base_colour, second_colour, max(COLOR.r, mark)) * tint.rgb;
	c = min(c * vec3(1.20, 1.12, 0.98) + vec3(0.03, 0.02, 0.0), vec3(1.0));
	c *= mix(0.55, 1.22, level) * mix(0.85, 1.12, d.z);
	ALBEDO = c * (1.0 - 0.45 * dark);
	ROUGHNESS = 0.8;
	SPECULAR = 0.1;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float lit = ATTENUATION * gobo(wpos, TIME);
	DIFFUSE_LIGHT += clay_light(nl, lit, LIGHT_COLOR, look);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	DIFFUSE_LIGHT += LIGHT_COLOR * rim * mix(lit, 1.0, 0.3) * smoothstep(-0.6, 0.3, nl) * vec3(1.0, 0.86, 0.66) * 0.9 / PI;
}
