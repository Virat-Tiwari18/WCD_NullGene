shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// An island on the model of the planet. The mesh holds the finished island; `grown` 0..1 lifts it out of the ball and lets
// the colours flood in from the middle. COLOR.rgb: the land's own colour, COLOR.a: how far in from the coast (1 middle).
#include "res://src/island/clay.gdshaderinc"

uniform sampler2D tex_clay : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec3 blank : source_color = vec3(0.76, 0.765, 0.65);
uniform vec3 own : source_color = vec3(0.8, 0.5, 0.4);      // the colour the finished island takes
uniform float own_amt = 0.0;
uniform float grown = 1.0;
varying vec3 at;
varying vec3 at_n;

void vertex() {
	float r = length(VERTEX);
	vec3 dir = VERTEX / r;
	// a little past its height and back
	float g = smoothstep(0.0, 1.0, grown);
	float h = g + 0.18 * sin(PI * g);
	at = VERTEX;
	VERTEX = dir * mix(0.992, r, h);
	NORMAL = normalize(mix(dir, NORMAL, g));
	at_n = NORMAL;
}

void fragment() {
	vec3 n = normalize(at_n);
	float patchy = smoothstep(0.35, 0.65, fbm(at.zy * 3.0 + at.x * 4.0));
	vec3 nn = dent(n, tri_grad(tex_clay, at, n, 1.6, 2.0), 0.02 + 0.015 * patchy);
	NORMAL = normalize((VIEW_MATRIX * (MODEL_MATRIX * vec4(nn, 0.0))).xyz);
	float big = fbm(at.xz * 9.0 + at.y * 7.0);
	vec3 land = mix(COLOR.rgb, own * (0.55 + 0.9 * dot(COLOR.rgb, vec3(0.3, 0.55, 0.15))), own_amt);
	float flood = smoothstep(0.0, 0.25, grown * 1.6 - (1.0 - COLOR.a) * 0.9 + 0.15 * (big - 0.5));
	vec3 c = mix(blank, land * mix(0.90, 1.08, big), flood);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = c * fres * 0.06;
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.14;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.5) / 1.5, 0.0, 1.0);
	vec3 warm = mix(vec3(1.0, 0.80, 0.66), vec3(1.0), clamp(nl * 1.5, 0.0, 1.0));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * wrap * warm / PI;
	DIFFUSE_LIGHT += LIGHT_COLOR * (1.0 - ATTENUATION) * 0.10 * clamp((nl + 0.3) / 1.3, 0.0, 1.0) * vec3(1.0, 0.78, 0.62) / PI;
}
