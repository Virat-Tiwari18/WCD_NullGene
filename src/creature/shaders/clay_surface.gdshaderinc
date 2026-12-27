// How clay looks. Included by every clay shader after clay_lib or on its own.
uniform sampler2D tex_clay : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec3 base_colour : source_color = vec3(0.10, 0.52, 0.52);
uniform vec3 second_colour : source_color = vec3(0.14, 0.60, 0.60);
uniform float pattern = 0.0;          // 0 none, 1 spots, 2 stripes, 3 belly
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
	return smoothstep(0.02, -0.12, p.y);
}
