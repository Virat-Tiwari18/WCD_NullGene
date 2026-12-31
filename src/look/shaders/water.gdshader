shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx, shadows_disabled;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/look/shaders/look.gdshaderinc"
// The sea. Poured like resin: clear at the shore, deep blue outside, foam rolled out of white clay. See SeaView.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D mirror_tex : repeat_disable, filter_linear;
uniform sampler2D coast_r : filter_linear, repeat_enable, hint_default_black;
uniform float mirror_amt = 1.0;            // 0 on the ball and on weak machines
uniform float mirror_max = 0.34;
uniform vec3 shallow_c : source_color = vec3(0.38, 0.80, 0.72);
uniform vec3 mid_c : source_color = vec3(0.06, 0.52, 0.62);
uniform vec3 deep_c : source_color = vec3(0.02, 0.26, 0.48);
uniform vec3 foam_c : source_color = vec3(0.98, 0.95, 0.89);
uniform float clear = 1.35;                // how far one sees into it
uniform int ring_n = 0;
uniform vec4 rings[16];                    // x, z, seconds old, strength
uniform int body_n = 0;
uniform vec4 bodies[8];                    // x, z, radius, metres a second
uniform vec4 ways[8];                      // the way it swims: x, z
uniform vec4 fish = vec4(0.0);             // the big one under the water: x, z, heading, how well it shows
varying vec3 wp;
varying float froth;

float ripple(vec2 p) {
	return lump(p * vec2(1.3, 2.1) + vec2(look_t * 0.35, look_t * 0.22)) * 0.6 + lump(p * vec2(3.48, 2.64) - vec2(look_t * 0.28, look_t * 0.41) + 7.0) * 0.4;
}

// the same sum as SeaView.level()
float swell(vec2 p, float sd) {
	float h = 0.034 * sin(p.x * 0.55 + p.y * 0.30 + look_t * 0.9) + 0.026 * sin(p.y * 0.71 - p.x * 0.42 + look_t * 0.7 + 1.0);
	return h * (0.25 + 1.75 * smoothstep(0.0, 12.0, sd)) + 0.007 * sin(p.x * 1.7 - p.y * 1.2 + look_t * 1.4);
}

// slope of the rings of rain
vec2 drops(vec2 p) {
	vec2 g = vec2(0.0);
	for (int k = 0; k < 2; k++) {
		vec2 q = p * (k == 0 ? 3.1 : 4.7) + float(k) * 5.3;
		vec2 c = floor(q);
		vec2 r = texelFetch(look_grit, ivec2(mod(c, 16.0)) * 32 + 16, 0).gb;
		float a = fract(look_t * (0.8 + 0.5 * r.y) + r.x);
		vec2 e = q - c - 0.3 - 0.4 * vec2(r.y, fract(r.x * 7.0));
		float d = length(e) + 0.001;
		float x = (d - a * 0.28) / 0.045;
		g += e / d * x * exp(-x * x) * (1.0 - a) * step(r.y, wet);
	}
	return g;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += swell(w.xz, beyond(coast_r, w.xz)) * (1.0 - planet_k);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

vec3 view_at(vec2 uv, mat4 inv_p) {
	vec4 q = inv_p * vec4(uv * 2.0 - 1.0, textureLod(depth_tex, uv, 0.0).r, 1.0);
	return q.xyz / q.w;
}

void fragment() {
	vec2 p = wp.xz;
	float far = length(VERTEX);
	float sd = beyond(coast_r, p);
	float near = exp(-far * 0.045);
	float e = 0.05 + far * 0.004;
	float h0 = swell(p, sd) + ripple(p) * 0.045 * near;
	vec2 g = vec2(swell(p + vec2(e, 0.0), sd) + ripple(p + vec2(e, 0.0)) * 0.045 * near, swell(p + vec2(0.0, e), sd) + ripple(p + vec2(0.0, e)) * 0.045 * near) - h0;
	g /= e;

	// everybody who stands or swims in it, and what they splash up
	float stir = 0.0;                         // how much foam there wants to be; the lace below decides where
	if (far < 22.0) {
		for (int i = 0; i < ring_n; i++) {
			vec4 q = rings[i];
			vec2 v = p - q.xy;
			float d = length(v) + 0.001;
			float x = (d - 0.06 - q.z * 0.55) / (0.030 + q.z * 0.05);
			if (abs(x) > 3.0) continue;
			float amp = q.w * exp(-q.z * 1.7 - x * x);
			g += v / d * x * amp * 0.45;
			stir = max(stir, amp * (1.0 - smoothstep(0.10, 0.60, q.z)) * 0.85);
		}
		for (int i = 0; i < body_n; i++) {
			vec4 b = bodies[i];
			vec2 v = p - b.xy;
			float d = length(v) + 0.001;
			if (d > b.z + 2.6) continue;
			float off = d - b.z;
			float go = clamp(b.w, 0.0, 1.5);
			// little waves that run off the body, a soft ring of foam, and behind a swimmer two arms and a churned middle
			g += v / d * cos(off * 24.0 - look_t * 6.0) * exp(-max(off, 0.0) * 3.2) * (0.05 + 0.12 * go);
			stir = max(stir, exp(-off * off / (0.0016 + 0.0020 * go)) * (0.62 + 0.25 * go));
			vec2 across = vec2(-ways[i].y, ways[i].x);
			float back = -dot(v, ways[i].xy);
			float side = dot(v, across);
			float fade = exp(-max(back, 0.0) * 1.2 / max(go, 0.05)) * smoothstep(0.05, 0.4, go) * smoothstep(0.0, b.z * 1.5, back);
			float arm = (abs(side) - b.z * 0.8 - back * 0.30) / (0.030 + 0.07 * max(back, 0.0));
			stir = max(stir, exp(-arm * arm) * fade * 0.80);
			stir = max(stir, (1.0 - smoothstep(0.0, b.z * 0.9, abs(side))) * fade * 0.60);
			g += across * sign(side) * arm * exp(-arm * arm) * fade * 0.5;
		}
		if (wet > 0.01) g += drops(p) * 0.22 * (1.0 - smoothstep(6.0, 18.0, far));
	}
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));

	// what lies under it, bent a little
	vec3 straight = view_at(SCREEN_UV, INV_PROJECTION_MATRIX);
	float thick = max(length(straight) - far, 0.0);
	vec2 uv = SCREEN_UV + (VIEW_MATRIX * vec4(planet_turn(vec3(n.x, 0.0, n.z), wp), 0.0)).xy * 0.10 * clamp(thick, 0.0, 1.0) / (1.0 + far * 0.25);
	vec3 hit = view_at(uv, INV_PROJECTION_MATRIX);
	if (length(hit) < far) { uv = SCREEN_UV; hit = straight; }
	thick = max(length(hit) - far, 0.0);
	float floor_y = planet_flat((INV_VIEW_MATRIX * vec4(hit, 1.0)).xyz).y;
	float floor_0 = planet_flat((INV_VIEW_MATRIX * vec4(straight, 1.0)).xyz).y;
	float dep = floor_y > wp.y + 0.6 ? 6.0 : clamp(wp.y - floor_y, 0.0, 6.0);         // open sky behind it, or the clay ball, which writes no depth
	float dep0 = floor_0 > wp.y + 0.6 ? 6.0 : clamp(wp.y - floor_0, 0.0, 6.0);
	vec3 under = textureLod(screen_tex, uv, 0.0).rgb;

	float wob = soft(p * 0.35 + 3.0) - 0.5;
	vec3 body = mix(shallow_c, mid_c, smoothstep(0.10, 1.1, dep));
	body = mix(body, deep_c, smoothstep(2.2, 13.0, sd + wob * 5.0));
	float solid = max(1.0 - exp(-(thick * 0.75 + dep * 0.9) / clear), smoothstep(5.0, 10.0, sd));
	if (fish.w > 0.0) {                       // a long dark shape, deeper than one can see
		vec2 v = p - fish.xy;
		vec2 f = vec2(cos(fish.z), sin(fish.z));
		float x = dot(v, f);
		float y = dot(v, vec2(-f.y, f.x)) + 0.22 * sin(x * 1.1 + look_t * 2.2) * smoothstep(0.8, -2.4, x);
		float wide = 0.62 * sqrt(max(1.0 - pow(abs(x - 0.3) / 2.1, 2.0), 0.0)) + 0.55 * smoothstep(-1.7, -2.5, x) * step(-2.6, x);
		float in_it = 1.0 - smoothstep(wide * 0.55, wide + 0.35, abs(y));
		body *= 1.0 - 0.62 * in_it * fish.w * step(0.01, wide);
	}
	// lines that roll in and break up
	float lace = soft(p * 4.5 + vec2(look_t * 0.10, -look_t * 0.07));
	float ph = sd * 0.55 + look_t * 0.085 + (soft(p * 0.9 + vec2(look_t * 0.05, 0.0)) - 0.5) * 0.9;
	float l = abs(fract(ph) - 0.5);
	float width = 0.13 * smoothstep(3.6, 0.3, sd) * smoothstep(-0.6, 0.0, sd + 0.4) * smoothstep(0.30, 0.55, lump(p * 1.5 + floor(ph) * 7.0));
	float foam = smoothstep(width, width * 0.55, l) * step(0.004, width) * smoothstep(0.40, 0.50, lace + 0.10 * smoothstep(width * 0.5, 0.0, l)) * 0.95;
	foam = max(foam, 1.0 - smoothstep(0.018, 0.040, dep0 - 0.045 * (lace - 0.40) - 0.012 * sin(look_t * 0.8 + p.x)));
	if (stir > 0.02) {
		float holes = soft(p * 11.0 + vec2(-look_t * 0.25, look_t * 0.20)) * 0.6 + lace * 0.4;
		foam = max(foam, smoothstep(0.0, 0.22, stir - smoothstep(0.30, 0.72, holes)) * 0.92);
	}
	foam *= 1.0 - planet_k * 0.4;

	vec3 nv = normalize((VIEW_MATRIX * vec4(planet_turn(n, wp), 0.0)).xyz);
	nv = bumped(VERTEX, nv, foam * 0.010 * near);
	float fr = 1.0 - clamp(dot(nv, normalize(VIEW)), 0.0, 1.0);
	fr = min(0.03 + 0.97 * fr * fr * fr * fr * fr, mirror_max) * (1.0 - foam);
	vec3 mir = look_sky;
	if (mirror_amt > 0.0) {
		vec2 muv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + n.xz * vec2(0.10, 0.16) * (0.35 + near);
		muv.y -= 0.10 * smoothstep(12.0, 110.0, far);        // rough water far off mirrors the higher, bluer sky
		mir = mix(look_sky, texture(mirror_tex, clamp(muv, vec2(0.002), vec2(0.998))).rgb, mirror_amt);
	}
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
	float lit = mix(1.0, sun_on(wp), 0.8);
	DIFFUSE_LIGHT += LIGHT_COLOR * lit * clamp((dot(NORMAL, LIGHT) + 0.35) / 1.35, 0.0, 1.0) / PI;
	float nh = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
	SPECULAR_LIGHT += LIGHT_COLOR * lit * (ggx(nh, 0.13) * 0.030 + ggx(nh, 0.30) * 0.020) * (1.0 - froth);
}
