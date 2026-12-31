shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
// Look study: rocks with cracks and hewn faces, plants that let the light through.
#include "res://src/island/clay.gdshaderinc"
#include "res://tests/look_next/study.gdshaderinc"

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
uniform float bend = 0.0;
uniform vec2 wind_dir = vec2(0.0, 1.0);
uniform float gust = 0.0;
uniform float rough = 0.72;
uniform float dent_amt = 0.05;
uniform float emit = 0.0;
uniform vec3 foot_c : source_color = vec3(0.4, 0.1, 0.16);
uniform float foot_h = 0.0;
uniform float rocky = 0.0;                // 1: a rock
uniform float thin = 0.0;                 // 1: leaves, light comes through
uniform float lift_c = 1.0;
varying vec3 rest;
varying vec3 wn;
varying vec3 wpos;
varying vec3 bio_tint;
varying vec3 vary;
varying vec3 own;
varying float inst;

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
	inst = INSTANCE_CUSTOM.x;
	float ph = INSTANCE_CUSTOM.x * 6.283;
	float lean = INSTANCE_CUSTOM.z;
	float sway = bend * up * up * (0.07 * sin(TIME * 1.6 + ph + o.x * 0.7) + lean * (0.28 + gust * 1.1 + 0.18 * gust * sin(TIME * 9.0 + ph + o.x * 2.0)));
	w.xz += wind_dir * sway;
	w.y -= bend * sway * sway * 0.5;
	w.y += lift;
	wpos = w;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 bio = textureLod(biome, (o.xz + (grid - 1.0) * 0.5 + 0.5) / grid, 0.0).rgb;
	bio_tint = mix(mix(mix(vec3(1.0), tint_wind, bio.r), tint_bog, bio.g), tint_ash, bio.b);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	if ((CAMERA_VISIBLE_LAYERS & MIRROR) != 0u && wpos.y < SEA_Y - 0.02) discard;
	vec3 n = normalize(wn);
	vec3 p = wpos;
	float far = length(VERTEX);
	float near = 1.0 - smoothstep(5.0, 18.0, far);
	vec3 g = tri_grad(tex_clay, p, n, 0.42, 2.0);
	vec3 nn = dent(n, g, (look == 2 ? 0.0 : 0.03) * near);
	vec3 nv = normalize((VIEW_MATRIX * vec4(planet_turn(nn, wpos), 0.0)).xyz);
	vec3 base = base_c * bio_tint * mix(vec3(0.88), vec3(1.12), vary);
	float m = clamp(COLOR.r, 0.0, 1.0);
	vec3 c = mix(base, second_c, m);
	float ao = 1.0;
	if (rocky > 0.0) {
		vec3 q = rest * 1.55 + inst * 17.0;
		q += 0.22 * vec3(vnoise3(rest * 3.1), vnoise3(rest * 3.1 + 9.0), vnoise3(rest * 3.1 + 21.0));
		vec3 d = cells3(q);
		float some = smoothstep(0.30, 0.55, vnoise3(rest * 1.3 + inst * 9.0));
		float crack = (1.0 - smoothstep(0.0, 0.10, d.y - d.x)) * some;
		vec3 d2 = cells3(q * 2.7 + 4.0);
		float hair = (1.0 - smoothstep(0.0, 0.07, d2.y - d2.x)) * smoothstep(0.52, 0.66, vnoise3(rest * 2.1 + 5.0)) * 0.6;
		float face = (d.z - 0.5) * dot(fract(q) - 0.5, vec3(0.6, 0.3, 0.7));
		float rough_h = vnoise3(rest * 9.0) * 0.5 + vnoise3(rest * 21.0) * 0.25;
		float hh = -0.075 * crack - 0.03 * hair + 0.05 * face + 0.018 * rough_h;
		nv = bumped(VERTEX, nv, hh * near * (look == 2 ? 0.7 : 1.0));
		float top = smoothstep(-0.2, 0.9, n.y);
		c = mix(c * vec3(0.72, 0.68, 0.78), c * vec3(1.16, 1.12, 1.02), top);          // painted: light crown, cool foot
		c *= mix(0.86, 1.12, d.z) * mix(0.9, 1.1, rough_h);
		c *= 1.0 - 0.62 * max(crack, hair * 0.8);
		ao = 1.0 - 0.6 * crack;
		// moss of the land it stands in, on top
		vec3 land = bio_tint;
		float moss = smoothstep(0.55, 0.85, n.y + 0.5 * (vnoise3(rest * 2.6 + 3.0) - 0.5)) * 0.0;
		c = mix(c, land, moss);
	} else if (thin > 0.0) {
		c = mix(c * vec3(0.62, 0.70, 0.78), c * 1.12, smoothstep(0.0, 0.55, rest.y));
	}
	if (foot_h > 0.0) c = mix(foot_c, c, smoothstep(0.0, foot_h, rest.y));
	c *= lift_c;
	NORMAL = nv;
	vec3 e = c * emit;
	if (wpos.y < SEA_Y) {
		float d = SEA_Y - wpos.y;
		vec2 q = wpos.xz + n.xz * wpos.y * 0.6;
		c *= vec3(0.82, 0.86, 0.84);
		e += c * vec3(0.85, 1.0, 0.92) * (caustic(q * 0.42, TIME * 0.55 + 20.0) * 0.6 + caustic(q * 0.27 + 0.4, TIME * 0.4) * 0.5) * exp(-d * 0.8) * (0.4 + 0.6 * max(n.y, 0.0));
	}
	float fres = pow(1.0 - clamp(dot(nv, normalize(VIEW)), 0.0, 1.0), 3.0);
	e += c * fres * (look == 2 ? 0.0 : 0.16);
	EMISSION = e;
	ALBEDO = c;
	AO = ao;
	ROUGHNESS = rough;
	SPECULAR = 0.12;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float lit = ATTENUATION * gobo(wpos, TIME);
	DIFFUSE_LIGHT += clay_light(nl, lit, LIGHT_COLOR, look);
	if (thin > 0.0) DIFFUSE_LIGHT += LIGHT_COLOR * mix(lit, 1.0, 0.4) * vec3(1.0, 0.86, 0.40) * clamp(-nl, 0.0, 1.0) * thin * 0.65 / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float nh = max(dot(NORMAL, h), 0.0);
	if (look != 2) SPECULAR_LIGHT += LIGHT_COLOR * lit * ggx(nh, 0.55) * 0.030 * clamp(nl * 3.0, 0.0, 1.0);
}
