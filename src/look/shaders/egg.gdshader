shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
// An egg of clay, in two halves: cream with warm speckles outside, deeper inside. COLOR.r: 1 inside, 0.5 the broken edge,
// 0 outside. UV.x: round the egg (0.5 the front), UV.y: metres above the crack. `crack` draws the jagged line, from the
// front round to the back; `glow` is the warm light that comes out of it.
#include "res://src/look/shaders/look.gdshaderinc"

uniform vec3 shell_c : source_color = vec3(0.98, 0.91, 0.75);
uniform vec3 inner_c : source_color = vec3(0.93, 0.70, 0.40);
uniform vec3 speck_a : source_color = vec3(0.90, 0.62, 0.20);
uniform vec3 speck_b : source_color = vec3(0.80, 0.45, 0.20);
uniform float cell = 0.19;              // metres between speckles, in the egg's own size
uniform float crack = 0.0;
uniform float glow = 0.0;
uniform float line_ink = 1.0;           // how dark the broken line is drawn
varying vec3 rest;
varying vec3 rest_n;
varying vec3 wpos;
varying vec2 damp;

void vertex() {
	rest = VERTEX;                        // both halves keep the whole egg's own coordinates, so they share the speckles
	rest_n = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

vec4 hash43(vec3 p) {
	vec4 q = fract(vec4(p.xyzx) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	q += dot(q, q.wzxy + 33.33);
	return fract((q.xxyz + q.yzzw) * q.zywx);
}

void fragment() {
	vec3 n = normalize(rest_n);
	vec3 nn = pressed(n, prints(rest, n, 0.6), 0.030);
	NORMAL = normalize((VIEW_MATRIX * vec4(planet_turn((MODEL_MATRIX * vec4(nn, 0.0)).xyz, (MODEL_MATRIX * vec4(rest, 1.0)).xyz), 0.0)).xyz);
	vec3 c = shell_c;
	float inside = step(0.75, COLOR.r);
	float edge = step(0.25, COLOR.r) * (1.0 - inside);
	// speckles: at most one in each cell, of two warm colours and many sizes
	vec3 p = rest / cell;
	vec3 base = floor(p - 0.5);
	float soft = fwidth(length(p)) + 0.02;
	for (int i = 0; i < 8; i++) {
		vec3 at = base + vec3(float(i & 1), float((i >> 1) & 1), float((i >> 2) & 1));
		vec4 h = hash43(at);
		if (h.w > 0.84) {
			continue;
		}
		float d = length(p - at - 0.2 - 0.6 * h.xyz);
		float r = mix(0.14, 0.40, fract(h.w * 7.0) * fract(h.w * 7.0));
		c = mix(c, fract(h.w * 13.0) < 0.6 ? speck_a : speck_b, (1.0 - smoothstep(r - soft, r + soft, d)) * 0.92);
	}
	c = mix(c, inner_c, inside);
	c = mix(c, shell_c * 1.04, edge);
	float d = abs(UV.y);
	float spread = 1.0 - step(crack * 1.02, abs(UV.x - 0.5) * 2.0);
	float line = (1.0 - smoothstep(0.014, 0.022 + fwidth(UV.y), d)) * spread * (1.0 - inside) * step(0.001, crack);
	c = mix(c, vec3(0.07, 0.035, 0.02), line * line_ink);
	damp = weather(c, normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz).y, 0.5) * (1.0 - inside);
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	vec3 light_out = vec3(1.0, 0.55, 0.16) * glow * (exp(-d / 0.07) * spread * (1.0 - line) * 0.9 + inside * 0.45);
	EMISSION = c * (fres * 0.08 + 0.03) + light_out;
	ALBEDO = c;
	ROUGHNESS = 0.55;
	SPECULAR = 0.22;
}
#include "res://src/look/shaders/light.gdshaderinc"
