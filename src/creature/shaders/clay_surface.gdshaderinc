// How clay looks. Included by every clay shader after clay_lib or on its own.
uniform sampler2D tex_clay : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec3 base_colour : source_color = vec3(0.10, 0.52, 0.52);
uniform vec3 second_colour : source_color = vec3(0.14, 0.60, 0.60);
uniform float pattern = 0.0;          // 0 none, 1 spots, 2 stripes, 3 belly, then the old skins: 4 rings, 5 cracks, 6 dipped, 7 zigzag, 8 swirls
uniform float dent = 0.9;
uniform float tex_lod = 3.6;          // the grain of the texture is fine: blur it so thumbprints read and the sparkle does not
instance uniform vec4 tint : source_color = vec4(1.0);     // small per-creature colour shift
instance uniform vec4 glow : source_color = vec4(0.0);     // rgb = shine colour, a = amount

float clay_height(vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	float BIAS = tex_lod;
	return textureLod(tex_clay, p.zy, 0.0 + BIAS + 0.0).r * w.x + textureLod(tex_clay, p.xz, BIAS).r * w.y + textureLod(tex_clay, p.xy, BIAS).r * w.z;
}

// bend a view-space normal by the slope of a height, using screen derivatives (no tangents needed)
vec3 dented(vec3 view_pos, vec3 n, float h, float amount) {
	vec3 dx = dFdx(view_pos);
	vec3 dy = dFdy(view_pos);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	return normalize(abs(det) * n - amount * g);
}

vec3 cell_point(vec3 q) {
	return q + 0.2 + 0.6 * fract(sin(vec3(dot(q, vec3(127.1, 311.7, 74.7)), dot(q, vec3(269.5, 183.3, 246.1)), dot(q, vec3(113.5, 271.9, 124.6)))) * 43758.5453);
}

// distance to the nearest and the second nearest of the scattered points
vec2 cells(vec3 p) {
	vec3 c = floor(p);
	vec2 d = vec2(9.0);
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		float e = distance(p, cell_point(c + vec3(float(x), float(y), float(z))));
		if (e < d.x) d = vec2(e, d.x); else d.y = min(d.y, e);
	}
	return d;
}

float spots(vec3 p) {
	vec3 c = floor(p);
	float best = 1.0;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 q = c + vec3(float(x), float(y), float(z));
		vec3 o = fract(sin(vec3(dot(q, vec3(127.1, 311.7, 74.7)), dot(q, vec3(269.5, 183.3, 246.1)), dot(q, vec3(113.5, 271.9, 124.6)))) * 43758.5453);
		best = min(best, distance(p, q + 0.2 + 0.6 * o) / (0.25 + 0.25 * o.x));
	}
	return 1.0 - smoothstep(0.75, 1.0, best);
}

float pattern_at(vec3 p) {
	if (pattern < 0.5) return 0.0;
	if (pattern < 1.5) return spots(p * 3.6);
	if (pattern < 2.5) return smoothstep(0.35, 0.55, sin(p.z * 13.0 + 1.4 * sin(p.y * 5.0)));
	if (pattern < 3.5) return smoothstep(0.02, -0.12, p.y);
	if (pattern < 4.5) {
		float d = cells(p * 2.7).x;
		return max(1.0 - smoothstep(0.06, 0.12, abs(d - 0.34)), 1.0 - smoothstep(0.08, 0.13, d));
	}
	if (pattern < 5.5) {
		vec2 d = cells(p * 2.5);
		return 1.0 - smoothstep(0.08, 0.17, d.y - d.x);
	}
	if (pattern < 6.5) {
		float wave = 0.05 * sin(atan(p.x, p.y) * 6.0);
		return max(smoothstep(-0.20, -0.26, p.z + wave), smoothstep(0.50, 0.56, p.z + wave));
	}
	if (pattern < 7.5) {
		float a = abs(atan(p.x, p.y)) * 1.6;
		return smoothstep(0.02, 0.24, sin(p.z * 12.0 + 3.6 * abs(fract(a) - 0.5) * 2.0));
	}
	vec3 q = p * 2.4 + 0.75 * sin(p.yzx * 4.1 + vec3(0.0, 1.7, 3.1));
	q += 0.45 * sin(q.zxy * 2.3 + 1.0);
	return smoothstep(0.10, 0.34, sin((q.x + q.y + q.z) * 3.2));
}
