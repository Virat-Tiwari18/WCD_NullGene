shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx, shadows_disabled;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/island/clay.gdshaderinc"
#include "res://tests/look_next/study.gdshaderinc"
// Look study: the sea. Poured like resin: clear at the shore, deep blue outside, foam rolled out of white clay.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D mirror_tex : repeat_disable, filter_linear;
uniform float mirror_amt = 0.0;
uniform float mirror_max = 0.6;
uniform vec3 shallow_c : source_color = vec3(0.45, 0.80, 0.74);
uniform vec3 mid_c : source_color = vec3(0.10, 0.52, 0.60);
uniform vec3 deep_c : source_color = vec3(0.04, 0.24, 0.40);
uniform vec3 foam_c : source_color = vec3(0.98, 0.95, 0.89);
uniform vec3 sky_c = vec3(0.80, 0.88, 0.95);
uniform float clear = 1.0;                 // how far one sees into it
uniform float foam_amt = 1.0;
varying vec3 wp;
varying float froth;

float ripple(vec2 p, float t) {
	float a = vnoise(p * vec2(1.3, 2.1) + vec2(t * 0.35, t * 0.22));
	float b = vnoise(p * vec2(2.9, 2.2) * 1.2 - vec2(t * 0.28, t * 0.41) + 7.0);
	return a * 0.6 + b * 0.4;
}

float swell(vec2 p, float t, float sd) {
	float off = smoothstep(0.0, 12.0, sd);
	float h = 0.034 * sin(p.x * 0.55 + p.y * 0.30 + t * 0.9) + 0.026 * sin(p.y * 0.71 - p.x * 0.42 + t * 0.7 + 1.0);
	return h * (0.25 + 1.75 * off) + 0.007 * sin(p.x * 1.7 - p.y * 1.2 + t * 1.4);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += swell(w.xz, TIME, shore_at(w.xz));
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

vec3 view_at(vec2 uv, mat4 inv_p) {
	float z = textureLod(depth_tex, uv, 0.0).r;
	vec4 q = inv_p * vec4(uv * 2.0 - 1.0, z, 1.0);
	return q.xyz / q.w;
}

void fragment() {
	vec2 p = wp.xz;
	float t = TIME;
	float far = length(VERTEX);
	float sd = shore_at(p);
	float near = exp(-far * 0.045);
	float e = 0.05 + far * 0.004;
	float h0 = swell(p, t, sd) + ripple(p, t) * 0.045 * near;
	float hx = swell(p + vec2(e, 0.0), t, sd) + ripple(p + vec2(e, 0.0), t) * 0.045 * near;
	float hz = swell(p + vec2(0.0, e), t, sd) + ripple(p + vec2(0.0, e), t) * 0.045 * near;
	vec3 n = normalize(vec3((h0 - hx) / e, 1.0, (h0 - hz) / e));

	// what lies under it, bent a little
	vec3 straight = view_at(SCREEN_UV, INV_PROJECTION_MATRIX);
	float thick = max(length(straight) - far, 0.0);
	vec2 bend_uv = (VIEW_MATRIX * vec4(planet_turn(vec3(n.x, 0.0, n.z), wp), 0.0)).xy * 0.10 * clamp(thick, 0.0, 1.0) / (1.0 + far * 0.25);
	vec2 uv = SCREEN_UV + bend_uv;
	vec3 hit = view_at(uv, INV_PROJECTION_MATRIX);
	if (length(hit) < far) { uv = SCREEN_UV; hit = straight; }
	thick = max(length(hit) - far, 0.0);
	vec3 floor_w = planet_flat((INV_VIEW_MATRIX * vec4(hit, 1.0)).xyz);
	vec3 floor_s = planet_flat((INV_VIEW_MATRIX * vec4(straight, 1.0)).xyz);
	float dep = clamp(wp.y - floor_w.y, 0.0, 6.0);
	float dep0 = clamp(wp.y - floor_s.y, 0.0, 6.0);
	if (floor_s.y > wp.y + 0.6) dep0 = 6.0;           // open sky behind it, or the clay ball, which writes no depth
	if (floor_w.y > wp.y + 0.6) dep = 6.0;
	vec3 under = textureLod(screen_tex, uv, 0.0).rgb;

	float wob = fbm(p * 0.35 + 3.0) - 0.5;
	vec3 body;
	float solid;
	float foam = 0.0;
	if (look == 2) {
		float s2 = sd + wob * 2.2;
		body = mix(shallow_c, mid_c, smoothstep(1.55, 1.62, s2));
		body = mix(body, deep_c, smoothstep(5.0, 5.08, s2 + wob * 2.0));
		solid = mix(0.50, 1.0, smoothstep(1.55, 1.62, s2));
		float l = fract(sd * 0.62 - t * 0.0 + 0.10 * sin(t * 0.6) + wob * 0.7);
		float line = step(l, 0.085) * step(sd, 3.6) * step(0.36, vnoise(p * 1.1 + floor(sd * 0.62) * 9.0));
		foam = max(step(dep0, 0.045 + 0.03 * wob), line);
	} else {
		body = mix(shallow_c, mid_c, smoothstep(0.10, 1.1, dep));
		body = mix(body, deep_c, smoothstep(2.2, 13.0, sd + wob * 5.0));
		solid = 1.0 - exp(-(thick * 0.75 + dep * 0.9) / clear);
		solid = max(solid, smoothstep(5.0, 10.0, sd));
		// lines that roll in and break up
		float w1 = fbm(p * 0.9 + vec2(t * 0.05, 0.0));
		float ph = sd * 0.55 + t * 0.085 + (w1 - 0.5) * 0.9;
		float l = fract(ph);
		float mask = smoothstep(3.6, 0.3, sd) * smoothstep(-0.6, 0.0, sd + 0.4);
		float wide = 0.13 * mask * smoothstep(0.30, 0.55, vnoise(p * 1.5 + floor(ph) * 7.0));
		float roll = smoothstep(wide, wide * 0.55, abs(l - 0.5)) * step(0.004, wide);
		float lace = fbm(p * 4.5 + vec2(t * 0.10, -t * 0.07));
		roll *= smoothstep(0.40, 0.50, lace + 0.10 * smoothstep(wide * 0.5, 0.0, abs(l - 0.5)));
		float edge = 1.0 - smoothstep(0.018, 0.040, dep0 - 0.045 * (lace - 0.40) - 0.012 * sin(t * 0.8 + p.x));
		foam = clamp(max(roll * 0.95, edge), 0.0, 1.0) * foam_amt;
	}

	vec3 nw = planet_turn(n, wp);
	vec3 nv = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	nv = bumped(VERTEX, nv, foam * 0.010 * near);
	float ndv = clamp(dot(nv, normalize(VIEW)), 0.0, 1.0);
	float fr = 0.03 + 0.97 * pow(1.0 - ndv, 5.0);
	fr = min(fr, mirror_max) * (1.0 - foam);
	vec3 mir = sky_c;
	if (mirror_amt > 0.0) {
		vec2 muv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + vec2(bend_uv.x, -bend_uv.y) * 0.0 + vec2(n.x, n.z) * vec2(0.10, 0.16) * (0.35 + near);
		muv.y -= 0.10 * smoothstep(12.0, 110.0, far);        // rough water far off mirrors the higher, bluer sky
		mir = mix(sky_c, texture(mirror_tex, clamp(muv, vec2(0.002), vec2(0.998))).rgb, mirror_amt);
	}
	if (look == 2) fr = 0.0;
	vec3 tinted = under * mix(vec3(1.0), shallow_c * 1.25, clamp(thick * 1.6, 0.0, 1.0));
	froth = foam;
	ALBEDO = mix(body * solid * (1.0 - fr), foam_c, foam);
	EMISSION = (tinted * (1.0 - solid) * (1.0 - fr) + mir * fr) * (1.0 - foam);
	NORMAL = nv;
	ROUGHNESS = 0.5;
	SPECULAR = 0.0;
	ALPHA = 1.0;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float lit = mix(1.0, gobo(wp, TIME), 0.8);
	DIFFUSE_LIGHT += LIGHT_COLOR * lit * clamp((nl + 0.35) / 1.35, 0.0, 1.0) / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float nh = max(dot(NORMAL, h), 0.0);
	if (look == 2) SPECULAR_LIGHT += LIGHT_COLOR * step(0.992, nh) * 0.5 * (1.0 - froth);
	else SPECULAR_LIGHT += LIGHT_COLOR * lit * (ggx(nh, 0.13) * 0.030 + ggx(nh, 0.30) * 0.020) * (1.0 - froth);
}
