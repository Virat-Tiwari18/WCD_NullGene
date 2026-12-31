shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/look/shaders/look.gdshaderinc"
#include "res://src/look/shaders/solid.gdshaderinc"
// A skin laid on the land over a barrier. CUSTOM0: real height, x, z, metres across the barrier. It rises with the reveal like the slab.
// mode 0 cliff (strata and chalk), 1 glaze (a wet ceramic glaze with runny edges), 2 canyon (dark warm walls).
uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D coast_r : filter_linear, repeat_enable, hint_default_black;
uniform sampler2D heights : filter_linear, repeat_disable, hint_default_black;
uniform vec2 hf_size = vec2(177.0, 129.0);
uniform vec2 grid = vec2(45.0, 33.0);
uniform int mode = 0;
varying vec3 wpos;
varying vec3 wn;
varying float risen;
varying float across;
varying vec2 damp;

float rnd(float a, float b) { return texelFetch(look_grit, ivec2(int(mod(a, 16.0)) * 32 + 16, int(mod(b, 16.0)) * 32 + 16), 0).g; }

void vertex() {
	vec4 cu = CUSTOM0;
	float s = textureLod(seen, (cu.yz + (grid - 1.0) * 0.5 + 0.5) / grid, 0.0).r;
	float ss = smoothstep(0.0, 1.0, s);
	float hs = ss + 0.12 * sin(PI * ss);
	VERTEX.y = mix(blank_at(beyond(coast_r, cu.yz)), cu.x, hs) + 0.006;
	wpos = VERTEX;
	wn = NORMAL;
	risen = ss;
	across = cu.w;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
	// it is cut out of the slab's own triangles: a hair towards the eye is enough, and more would hide the legs of whoever climbs
	VERTEX += normalize(CAMERA_POSITION_WORLD - VERTEX) * 0.012;
	if (MIRRORED) VERTEX.y = max(VERTEX.y, SEA_Y);
}

float land_y(vec2 p) {
	return textureLod(heights, ((p + (grid - 1.0) * 0.5) * 4.0 + 0.5) / hf_size, 0.0).r;
}

// the same stone as the boulders, walked round like the belt of one big ball, so that it never ends and never folds: r height, g dark, b tone, a crack
vec4 stone(vec2 at) { return rock_at(vec3(cos(at.x * 2.4), at.y * 2.4 - 0.8, sin(at.x * 2.4))); }

void fragment() {
	if (risen < 0.55) discard;
	vec3 n = normalize(wn);
	float near = 1.0 - smoothstep(6.0, 20.0, length(VERTEX));
	float mid = soft(wpos.xz * 1.6);
	vec3 col;
	float h = 0.0;
	float gloss = 0.0;
	if (mode == 0) {
		// from the height map, not from the corners: those lie too far apart for a clean upper edge
		vec2 rise = vec2(land_y(wpos.xz + vec2(0.15, 0.0)) - land_y(wpos.xz - vec2(0.15, 0.0)), land_y(wpos.xz + vec2(0.0, 0.15)) - land_y(wpos.xz - vec2(0.0, 0.15))) / 0.3;
		if (1.0 - 1.0 / sqrt(1.0 + dot(rise, rise)) < 0.16 || wpos.y < 1.02) discard;
		// four or five thick beds, each with a lip that stands out and throws a shadow on the one below
		float wob = 0.20 * sin(wpos.z * 0.60 + 1.0) + 0.09 * sin(wpos.z * 1.9 + wpos.x * 1.1) + (mid - 0.5) * 0.20;
		float lay = (wpos.y + wob) * 1.75;
		float li = floor(lay);
		float lf = fract(lay);
		float kind = rnd(li, 2.0);
		col = mix(vec3(0.56, 0.29, 0.18), vec3(0.79, 0.55, 0.33), kind);
		col = mix(col, vec3(0.62, 0.32, 0.26), step(0.62, rnd(li, 8.0)));
		vec4 r = stone(vec2(wpos.z * 0.17 + li * 0.37, wpos.y * 0.21 + wpos.x * 0.06));
		col *= (0.66 + 0.66 * r.b) * (1.0 - 0.55 * r.g);
		col = mix(col, min(col * vec3(1.32, 1.24, 1.10), vec3(1.0)), 1.0 - smoothstep(0.02, 0.13, lf));
		col *= mix(vec3(1.0), vec3(0.50, 0.46, 0.58), smoothstep(0.70, 0.97, lf));
		// it bulges and steps back along its length: broad light and shade
		float bulge = soft(vec2(wpos.z * 0.42, 3.0));
		n = normalize(n + vec3(0.0, 0.0, (soft(vec2(wpos.z * 0.42 - 0.12, 3.0)) - soft(vec2(wpos.z * 0.42 + 0.12, 3.0))) * 5.0));
		col *= mix(vec3(0.72, 0.68, 0.80), vec3(1.10, 1.07, 1.0), smoothstep(0.30, 0.68, bulge));
		h = r.r * 0.13 + smoothstep(0.0, 0.10, lf) * (1.0 - smoothstep(0.80, 1.0, lf)) * 0.05;
		// cool and dark at the foot, a chalk lip along the top: it reads as a wall from far off
		col *= mix(vec3(0.62, 0.56, 0.68), vec3(1.0), smoothstep(1.0, 2.6, wpos.y));
		col = mix(col, vec3(0.97, 0.93, 0.83), smoothstep(3.50, 3.72, wpos.y + wob * 0.6));
		// whoever tried before left three short scratches
		vec2 g = vec2(wpos.z * 0.75, wpos.y * 1.1);
		vec2 cell = floor(g);
		float who = rnd(cell.x + 4.0, cell.y + 7.0);
		vec2 q = fract(g) - 0.5;
		q.x += q.y * (who - 0.5) * 0.9;
		float line = min(min(abs(q.x), abs(q.x - 0.10)), abs(q.x + 0.10));
		col = mix(col, vec3(0.97, 0.94, 0.86), step(0.66, who) * (1.0 - smoothstep(0.006, 0.020, line)) * (1.0 - smoothstep(0.16, 0.30, abs(q.y))) * 0.75 * near);
		col = in_season(col, 0.35);
	} else if (mode == 1) {
		// runny edges at the bottom: long drops reaching down the slope
		float z = wpos.z * 2.4;
		float wide = (fract(z) - 0.5) / 0.36;
		float drop = (0.15 + rnd(floor(z), 5.0) * 0.45) * sqrt(max(0.0, 1.0 - wide * wide * wide * wide));
		float edge = 1.20 - drop + 0.05 * sin(wpos.z * 7.0);
		if (wpos.y < edge || across > 2.6 + 0.3 * sin(wpos.z * 3.0)) discard;
		float pool = smoothstep(0.0, 0.18, wpos.y - edge);
		col = mix(vec3(0.03, 0.26, 0.36), vec3(0.07, 0.52, 0.55), smoothstep(1.2, 2.9, wpos.y));
		col = mix(col, vec3(0.30, 0.72, 0.68), smoothstep(0.55, 0.8, soft(wpos.xz * 0.9 + 3.0)) * 0.8);
		col = mix(vec3(0.02, 0.14, 0.20), col, pool);
		col = mix(col, vec3(0.85, 0.80, 0.66), smoothstep(2.72, 2.95, wpos.y + 0.1 * sin(wpos.z * 2.0)) * 0.35);
		h = pool * 0.035 + soft(wpos.xz * 1.9) * 0.05;
		gloss = 1.0;
	} else {
		if (wpos.y > 1.12) discard;
		float deep = clamp((1.12 - wpos.y) / 2.3, 0.0, 1.0);
		vec4 r = stone(vec2(wpos.z * 0.19, wpos.y * 0.23 + wpos.x * 0.05));
		float lay = (wpos.y + 0.1 * sin(wpos.z * 1.3) + 0.08 * (mid - 0.5)) * 1.6;
		col = mix(vec3(0.40, 0.15, 0.09), vec3(0.03, 0.01, 0.015), smoothstep(0.0, 0.75, deep));
		col *= mix(0.78, 1.20, rnd(floor(lay), 1.0)) * (0.60 + 0.80 * r.b) * (1.0 - 0.60 * r.g);
		col = mix(vec3(0.66, 0.37, 0.22), col, smoothstep(0.0, 0.05, deep));
		h = r.r * 0.13;
	}
	damp = weather(col, n.y, mid);
	NORMAL = bumped(VERTEX, normalize((VIEW_MATRIX * vec4(planet_turn(n, wpos), 0.0)).xyz), h * near);
	float fr = 1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	fr = fr * fr * fr;
	EMISSION = look_sky * fr * (fr * damp.x * 0.3 + gloss * (0.04 + 0.45 * fr));
	damp.x = max(damp.x, gloss * 1.3);
	ALBEDO = col;
	ROUGHNESS = 0.8;
	SPECULAR = 0.1;
}
#include "res://src/look/shaders/light.gdshaderinc"
