shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never, depth_test_disabled, blend_mix;
#include "res://src/planet/planet.gdshaderinc"
// The bird's shadow, laid on whatever is under it (land, bog, props, animals): the mesh is a box round the spot, and every
// pixel behind it is put back into the world from the depth buffer. So the rim falls on the ground at exactly its radius.
// Inside: a disc of the full reach that darkens, a darker bird that grows until its wings, beak and tail touch the rim,
// and the rim itself, dark with a pale line outside it so it reads on sand, amber, green and crimson.
uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D heights : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D biome : filter_linear, repeat_disable, hint_default_black;      // a = bog depth
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec2 grid = vec2(45.0, 33.0);
uniform vec2 hf_size = vec2(177.0, 129.0);
uniform float blank_y = 0.8;
uniform float bog_y = 0.6;

uniform vec2 centre = vec2(0.0);        // world xz
uniform float reach = 2.2;              // radius of the rim and the faint disc
uniform float radius = 2.2;             // radius of the bird shape, never more than reach
uniform float angle = 0.0;              // where the beak points, as atan2(z, x)
uniform float dark = 0.0;               // the bird
uniform float zone = 0.0;               // the disc
uniform float rim = 0.0;
uniform float rim_w = 1.0;              // how thick its two lines are
uniform float soft = 0.02;              // metres of blur at the edge of the bird
uniform float span = 1.0;               // wing beat: how far out the wings are
uniform float puff = 1.0;               // 0..1: a ring of dust running out after the hit
uniform vec3 ink : source_color = vec3(0.09, 0.02, 0.09);
uniform vec3 pale : source_color = vec3(1.0, 0.93, 0.80);

float smin(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}

// a line from a to b with a round end of radius ra and rb
float limb(vec2 p, vec2 a, vec2 b, float ra, float rb) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h) - mix(ra, rb, h);
}

// the bird from above, beak towards +y, everything inside a circle of radius 1
float bird(vec2 p) {
	p.x = abs(p.x);
	float body = (length((p - vec2(0.0, -0.06)) / vec2(0.29, 0.47)) - 1.0) * 0.29;
	float d = smin(body, length(p - vec2(0.0, 0.47)) - 0.22, 0.10);
	d = min(d, limb(p, vec2(0.0, 0.60), vec2(0.0, 0.975), 0.13, 0.015));      // beak
	d = smin(d, limb(p, vec2(0.0, -0.38), vec2(0.17, -0.87), 0.09, 0.10), 0.06);   // tail fan
	d = min(d, limb(p, vec2(0.0, -0.40), vec2(0.0, -0.89), 0.10, 0.09));
	float s = span;
	float back = (1.0 - span) * 0.55;      // wings swing back as they beat
	float wing = limb(p, vec2(0.12, 0.04), vec2(0.60 * s, 0.07 - back), 0.25, 0.20);
	wing = min(wing, limb(p, vec2(0.55 * s, 0.14 - back), vec2(0.925 * s, 0.17 - back * 1.5), 0.10, 0.065));
	wing = min(wing, limb(p, vec2(0.55 * s, 0.02 - back), vec2(0.93 * s, -0.08 - back * 1.5), 0.10, 0.065));
	wing = min(wing, limb(p, vec2(0.48 * s, -0.09 - back), vec2(0.82 * s, -0.32 - back * 1.5), 0.10, 0.065));
	return smin(d, wing, 0.05);
}

void vertex() {
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	float z = texture(depth_tex, SCREEN_UV).x;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	v.xyz /= v.w;
	vec3 w = planet_flat((INV_VIEW_MATRIX * vec4(v.xyz, 1.0)).xyz);
	vec2 o = w.xz - centre;
	float len = length(o);
	if (len > reach + 0.75) discard;

	// only what lies near the ground here: not the table far below, not what flies above
	float s = textureLod(seen, (w.xz + (grid - 1.0) * 0.5 + 0.5) / grid, 0.0).r;
	vec2 huv = ((w.xz + vec2(22.0, 16.0)) * 4.0 + 0.5) / hf_size;
	float h = mix(blank_y, textureLod(heights, huv, 0.0).r, smoothstep(0.0, 1.0, s));
	if (textureLod(biome, huv, 0.0).a > 0.05) h = max(h, bog_y);      // the amber lies over the clay
	float up = w.y - h;
	float near = smoothstep(-1.1, -0.7, up) * (1.0 - smoothstep(1.3, 1.9, up));
	if (near <= 0.0) discard;

	float aa = max(-v.z * 0.0008, 0.004);
	vec2 f = vec2(cos(angle), sin(angle));
	vec2 q = vec2(dot(o, vec2(-f.y, f.x)), dot(o, f)) / max(radius, 0.01);
	float shape = bird(q) * radius;
	float edge = max(soft, aa);
	float inside = 1.0 - smoothstep(-aa, aa, len - radius - edge);
	float a_bird = (1.0 - smoothstep(-edge, edge, shape)) * inside * dark;
	float a_zone = (1.0 - smoothstep(-aa, aa, len - reach)) * zone;
	float a = 1.0 - (1.0 - a_bird) * (1.0 - a_zone);
	vec3 col = ink;

	// the rim: a dark line just inside the reach, a pale one just outside. It and the dust stay on the ground.
	float low = 1.0 - smoothstep(0.35, 0.65, up);
	float line_in = smoothstep(-aa, aa, len - (reach - 0.13 * rim_w)) * (1.0 - smoothstep(-aa, aa, len - reach)) * rim * 0.92 * low;
	float line_out = smoothstep(-aa, aa, len - reach) * (1.0 - smoothstep(-aa, aa, len - (reach + 0.09 * rim_w))) * rim * 0.85 * low;
	a = mix(a, 1.0, line_in);
	col = mix(col, pale, step(0.0005, line_out));
	a = max(a, line_out);

	if (puff < 1.0) {
		float r = mix(0.5, reach + 0.4, 1.0 - (1.0 - puff) * (1.0 - puff));
		float ring = exp(-pow((len - r) / (0.08 + 0.22 * puff), 2.0)) * (1.0 - puff) * 0.75 * low;
		col = mix(col, pale, ring / max(ring + a, 0.001));
		a = max(a, ring);
	}
	ALBEDO = col;
	ALPHA = clamp(a * near, 0.0, 1.0);
}
