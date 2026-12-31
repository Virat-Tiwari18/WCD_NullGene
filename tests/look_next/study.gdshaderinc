// Look study: what the new ground, animal and sea shaders share.
uniform sampler2D coast_r : filter_linear, repeat_enable, hint_default_black;      // how far the land reaches, by angle, metres
uniform int look = 1;                     // 1 stop-motion set, 2 storybook, 3 painted clay (the mix)
uniform vec3 sun_way = vec3(0.68, -0.72, -0.14);        // the way the light travels
uniform float clouds = 0.0;               // shadows of clouds passing
uniform float leaves = 0.0;               // dappled light
uniform vec3 shade_c = vec3(0.46, 0.44, 0.66);
const float SEA_Y = 0.10;
const uint MIRROR = 524288u;              // the layer only the mirrored camera sees

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x), mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x), mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

// metres beyond the edge of the land; below 0 on it
float shore_at(vec2 p) {
	float th = atan(p.y, p.x) / TAU + 0.5 / 360.0;
	float r = textureLod(coast_r, vec2(th, 0.5), 0.0).r;
	float r2 = textureLod(coast_r, vec2(th + 1.0 / 90.0, 0.5), 0.0).r;
	float slope = (r2 - r) / max(TAU / 90.0 * r, 0.001);
	return (length(p) - r) / sqrt(1.0 + slope * slope);
}

// shadow, middle, light. w: how soft the two steps are
float band3(float x, float w) {
	return 0.5 * smoothstep(0.30 - w, 0.30 + w, x) + 0.5 * smoothstep(0.66 - w, 0.66 + w, x);
}

// bend a normal by a height h (same space and unit as p), from screen derivatives
vec3 bumped(vec3 p, vec3 n, float h) {
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	return normalize(abs(det) * n - g);
}

vec3 rnd3(vec3 q) {
	return fract(sin(vec3(dot(q, vec3(127.1, 311.7, 74.7)), dot(q, vec3(269.5, 183.3, 246.1)), dot(q, vec3(113.5, 271.9, 124.6)))) * 43758.5453);
}

// nearest and second nearest scattered point, and a number for the nearest cell
vec3 cells3(vec3 p) {
	vec3 c = floor(p);
	vec3 d = vec3(9.0, 9.0, 0.0);
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 q = c + vec3(float(x), float(y), float(z));
		vec3 o = rnd3(q);
		float e = distance(p, q + 0.1 + 0.8 * o);
		if (e < d.x) d = vec3(e, d.x, o.x); else d.y = min(d.y, e);
	}
	return d;
}

vec3 cells2(vec2 p) {
	vec2 c = floor(p);
	vec3 d = vec3(9.0, 9.0, 0.0);
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) {
		vec2 q = c + vec2(float(x), float(y));
		vec2 o = vec2(hash12(q + 3.1), hash12(q + 17.7));
		float e = distance(p, q + 0.1 + 0.8 * o);
		if (e < d.x) d = vec3(e, d.x, o.x); else d.y = min(d.y, e);
	}
	return d;
}

// grit pressed into the clay: x its height 0..1 (domed), y a number for the one here
vec2 grit(vec2 p, float many) {
	vec2 c = floor(p);
	vec2 best = vec2(0.0);
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) {
		vec2 q = c + vec2(float(x), float(y));
		if (hash12(q + 41.3) > many) continue;
		float a = hash12(q + 3.7);
		float b = hash12(q + 19.1);
		float r = 0.10 + 0.30 * b * b;
		vec2 e = (p - q - 0.25 - 0.5 * vec2(a, b)) / r;
		float v = max(1.0 - dot(e, e), 0.0);
		v = v * v * (0.4 + r);
		if (v > best.x) best = vec2(v, hash12(q + 77.7));
	}
	return best;
}

// light through moving water, bright veins. Tiles every 1.
float caustic(vec2 uv, float t) {
	vec2 p = mod(uv * TAU, TAU) - 250.0;
	vec2 i = p;
	float c = 1.0;
	for (int n = 0; n < 4; n++) {
		float tt = t * (1.0 - (3.5 / float(n + 1)));
		i = p + vec2(cos(tt - i.x) + sin(tt + i.y), sin(tt - i.y) + cos(tt + i.x));
		c += 1.0 / length(vec2(p.x / (sin(i.x + tt) / 0.005), p.y / (cos(i.y + tt) / 0.005)));
	}
	c /= 4.0;
	c = 1.17 - pow(c, 1.4);
	return pow(abs(c), 8.0);
}

// how much of the lamp comes through: clouds passing, and leaves in some places
float gobo(vec3 w, float t) {
	if (clouds + leaves < 0.001) return 1.0;
	vec2 p = w.xz - sun_way.xz / sun_way.y * w.y;
	float c = 1.0;
	if (clouds > 0.0) c = 1.0 - clouds * smoothstep(0.50, 0.66, fbm(p * 0.075 + vec2(t * 0.02, t * 0.007) + 5.0));
	if (leaves > 0.0) {
		float place = smoothstep(0.52, 0.64, fbm(p * 0.16 + 31.0));
		vec2 q = p + 0.05 * vec2(sin(t * 0.9 + p.y * 2.0), cos(t * 0.7 + p.x * 2.0));
		vec3 d = cells2(q * vec2(3.4, 2.3) + 0.3 * vec2(vnoise(q * 1.7), vnoise(q * 1.7 + 9.0)));
		c *= 1.0 - leaves * place * smoothstep(0.02, 0.22, d.y - d.x) * step(0.22, d.z);
	}
	return c;
}

float ggx(float ndh, float rough) {
	float a = rough * rough;
	float k = ndh * ndh * (a * a - 1.0) + 1.0;
	return a * a / (PI * k * k);
}

// light on clay in the three looks, already over PI. lit: shadow and gobo together
vec3 clay_light(float nl, float lit, vec3 light_c, int lk) {
	if (lk == 1) {
		float wrap = clamp((nl + 0.20) / 1.20, 0.0, 1.0);
		vec3 warm = mix(vec3(1.0, 0.60, 0.40), vec3(1.0), clamp(nl * 2.4 + 0.10, 0.0, 1.0));
		return light_c * lit * wrap * warm / PI;
	}
	float x = clamp(nl * 0.5 + 0.5, 0.0, 1.0) * mix(0.36, 1.0, lit);
	float b = lk == 2 ? band3(x, 0.012) : band3(x, 0.13);
	vec3 tone = mix(shade_c, vec3(1.0), b);
	return light_c * tone * (lk == 2 ? mix(0.30, 0.90, b) : mix(0.13, 0.95, b)) / PI;
}
