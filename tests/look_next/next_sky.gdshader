shader_type sky;
// Look study: a backdrop painted on a wall behind the set. Broad strokes, warm at the horizon.
uniform vec3 top_c : source_color = vec3(0.36, 0.60, 0.80);
uniform vec3 mid_c : source_color = vec3(0.66, 0.82, 0.87);
uniform vec3 hor_c : source_color = vec3(0.98, 0.91, 0.79);
uniform vec3 low_c : source_color = vec3(0.55, 0.52, 0.42);
uniform vec3 sun_c : source_color = vec3(1.0, 0.92, 0.74);
uniform vec3 sun_way = vec3(0.68, -0.72, -0.14);
uniform float strokes = 1.0;
uniform float flat_steps = 0.0;
uniform float gain = 1.0;
uniform float stars = 0.0;
uniform float round = 0.0;                 // 1: the planet hangs in front of it, no horizon
float h21(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void sky() {
	float y = EYEDIR.y;
	float a = atan(EYEDIR.x, EYEDIR.z);
	float s = 0.0;
	if (strokes > 0.0 && !AT_CUBEMAP_PASS) {
		float el = asin(clamp(y, -1.0, 1.0));
		// two halves laid over each other, so that no seam shows where the angle starts again
		float a2 = atan(-EYEDIR.x, -EYEDIR.z);
		float m = smoothstep(0.9, 1.3, abs(a));
		vec2 pa = vec2(a * 5.0 + 3.0 * vn(vec2(a * 2.0, el * 6.0)), el * 34.0);
		vec2 pb = vec2(a2 * 5.0 + 3.0 * vn(vec2(a2 * 2.0 + 40.0, el * 6.0)) + 70.0, el * 34.0);
		s = (mix(vn(pa), vn(pb), m) - 0.5) * 0.10 + (mix(vn(vec2(a * 16.0, el * 90.0)), vn(vec2(a2 * 16.0 + 90.0, el * 90.0)), m) - 0.5) * 0.045;
		s *= strokes * smoothstep(-0.02, 0.10, y);
	}
	float v = y + s;
	if (flat_steps > 0.0) v = floor(v * 9.0 + 0.5) / 9.0;
	vec3 c = mix(hor_c, mid_c, smoothstep(0.0, 0.24, v));
	c = mix(c, top_c, smoothstep(0.16, 0.85, v));
	c = mix(c, low_c, smoothstep(0.0, -0.06, y));
	if (round > 0.0 && !AT_CUBEMAP_PASS) {
		float k = length(SCREEN_UV - vec2(0.5, 0.52)) * 1.35 + s * 0.5;
		c = mix(mix(hor_c, mid_c, smoothstep(0.15, 0.55, k)), top_c, smoothstep(0.45, 1.05, k));
	}
	float d = max(dot(EYEDIR, normalize(-sun_way)), 0.0);
	c += sun_c * (pow(d, 6.0) * 0.16 + pow(d, 60.0) * 0.25);
	if (stars > 0.0 && y > 0.0) {
		vec2 g = EYEDIR.xz / (0.35 + y) * 34.0;
		vec2 q = floor(g);
		float hh = h21(q);
		vec2 o = vec2(h21(q + 5.0), h21(q + 9.0)) * 0.6 + 0.2;
		float st = step(0.80, hh) * smoothstep(0.10, 0.02, length(fract(g) - o)) * mix(0.25, 1.0, h21(q + 21.0));
		c += vec3(1.0, 0.95, 0.82) * st * stars * smoothstep(0.02, 0.2, y);
	}
	COLOR = c * gain;
}
