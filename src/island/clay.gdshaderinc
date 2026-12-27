// Shared helpers: noise, and a triplanar dent from the fingerprint height map.
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.7);
		a *= 0.5;
	}
	return s / 0.9375;
}

// slope of the height map in world space, from three projections, read blurred (lod) so only the large soft prints stay
vec3 tri_grad(sampler2D t, vec3 p, vec3 n, float scale, float lod) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	float e = exp2(lod) / 512.0;
	vec2 a = p.xz * scale;
	vec2 b = p.zy * scale;
	vec2 c = p.xy * scale;
	float ha = textureLod(t, a, lod).r;
	float hb = textureLod(t, b, lod).r;
	float hc = textureLod(t, c, lod).r;
	vec3 g = w.y * vec3(textureLod(t, a + vec2(e, 0.0), lod).r - ha, 0.0, textureLod(t, a + vec2(0.0, e), lod).r - ha);
	g += w.x * vec3(0.0, textureLod(t, b + vec2(0.0, e), lod).r - hb, textureLod(t, b + vec2(e, 0.0), lod).r - hb);
	g += w.z * vec3(textureLod(t, c + vec2(e, 0.0), lod).r - hc, textureLod(t, c + vec2(0.0, e), lod).r - hc, 0.0);
	return g * (scale / e);
}

float tri_height(sampler2D t, vec3 p, vec3 n, float scale) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	return w.y * texture(t, p.xz * scale).r + w.x * texture(t, p.zy * scale).r + w.z * texture(t, p.xy * scale).r;
}

vec3 dent(vec3 n, vec3 g, float amount) {
	return normalize(n - amount * (g - n * dot(g, n)));
}
