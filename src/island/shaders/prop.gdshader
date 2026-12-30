shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
// Rocks, plants, berries, the nest, the missing piece and the stalker. With pop on, a prop pushes up out of the
// clay when the land under it is seen (a little overshoot) and follows the drawn ground. Plants lean in the wind.
#include "res://src/island/clay.gdshaderinc"

uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D tex_clay : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec2 grid = vec2(45.0, 33.0);
uniform bool pop = true;
uniform float blank_y = 0.8;
uniform vec3 base_c : source_color = vec3(0.6, 0.5, 0.4);
uniform vec3 second_c : source_color = vec3(0.8, 0.7, 0.6);
uniform sampler2D biome : filter_linear, repeat_disable, hint_default_black;
uniform vec3 tint_wind = vec3(1.0);
uniform vec3 tint_bog = vec3(1.0);
uniform vec3 tint_ash = vec3(1.0);
uniform float bend = 0.0;               // 0 for rocks, 1 for plants
uniform vec2 wind_dir = vec2(0.0, 1.0);
uniform float gust = 0.0;
uniform float rough = 0.72;
uniform float dent_amt = 0.05;
uniform float emit = 0.0;
uniform vec3 foot_c : source_color = vec3(0.4, 0.1, 0.16);
uniform float foot_h = 0.0;     // above 0: the foot melts into this colour
varying vec3 rest;
varying vec3 wn;
varying vec3 wpos;
varying vec3 bio_tint;
varying vec3 vary;

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float k = 1.0;
	float lift = 0.0;
	if (pop) {
		float s = textureLod(seen, (o.xz + (grid - 1.0) * 0.5 + 0.5) / grid, 0.0).r;
		float ss = smoothstep(0.0, 1.0, s);
		float hs = ss + 0.12 * sin(PI * ss);
		lift = (mix(blank_y, o.y, hs) - o.y);
		k = smoothstep(0.50, 0.95, s);
		k = k * (1.0 + 0.30 * sin(k * PI));
	}
	rest = VERTEX;
	vec3 v = VERTEX * k;
	vec3 w = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
	float up = max(v.y, 0.0);
	vary = vec3(INSTANCE_CUSTOM.x, fract(INSTANCE_CUSTOM.x * 7.0), fract(INSTANCE_CUSTOM.x * 13.0));
	float ph = INSTANCE_CUSTOM.x * 6.283;
	float lean = INSTANCE_CUSTOM.z;
	float sway = bend * up * up * (0.07 * sin(TIME * 1.6 + ph + o.x * 0.7) + lean * (0.28 + gust * 1.1 + 0.18 * gust * sin(TIME * 9.0 + ph + o.x * 2.0)));
	w.xz += wind_dir * sway;
	w.y -= bend * sway * sway * 0.5;
	w.y += lift;
	wpos = w;
	vec3 nw = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wn = nw;
	vec3 bio = textureLod(biome, (o.xz + (grid - 1.0) * 0.5 + 0.5) / grid, 0.0).rgb;
	bio_tint = mix(mix(mix(vec3(1.0), tint_wind, bio.r), tint_bog, bio.g), tint_ash, bio.b);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 p = wpos;
	float lo = 0.5;
	vec3 g = tri_grad(tex_clay, p, n, 0.35, 3.0);
	vec3 nn = dent(n, g, dent_amt * 0.25);
	NORMAL = normalize((VIEW_MATRIX * vec4(planet_turn(nn, wpos), 0.0)).xyz);
	vec3 base = base_c * bio_tint * mix(vec3(0.88), vec3(1.12), vary);
	float m = clamp(COLOR.r, 0.0, 1.0);
	vec3 c = mix(base, second_c, m);
	if (foot_h > 0.0) c = mix(foot_c, c, smoothstep(0.0, foot_h, rest.y));
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION = c * fres * 0.08 + c * emit;
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.10;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.5) / 1.5, 0.0, 1.0);
	vec3 warm = mix(vec3(1.0, 0.80, 0.66), vec3(1.0), clamp(nl * 1.5, 0.0, 1.0));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * wrap * warm / PI;
	DIFFUSE_LIGHT += LIGHT_COLOR * (1.0 - ATTENUATION) * 0.10 * clamp((nl + 0.3) / 1.3, 0.0, 1.0) * vec3(1.0, 0.78, 0.62) / PI;
	vec3 h = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * pow(max(dot(NORMAL, h), 0.0), 8.0) * 0.012 * clamp(nl * 2.0, 0.0, 1.0);
}
