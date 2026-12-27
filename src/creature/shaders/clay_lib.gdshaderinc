// The body as a function. Mirrors body_field.gd line for line: change both or neither.
uniform vec4 ball[4];                 // tail to head: x height, y along (+ tail), z radius, w width
uniform vec4 joint[12];               // collars: xyz centre, w radius, 0 = off
uniform vec4 bump_a[6];               // pulled-out clay, right side: root xyz + radius, 0 = off
uniform vec4 bump_b[6];               // and its tip xyz + radius. Seen mirrored left and right
uniform float lump = 0.028;
uniform vec3 phase = vec3(1.0, 2.0, 3.0);

const float K_LINK = 0.26;
const float K_JOINT = 0.17;
const float K_BUMP = 0.18;
const int STEPS = 24;

float smin(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}

float link(vec3 p, vec4 a, vec4 b) {
	vec2 ab = b.xy - a.xy;
	float len2 = max(dot(ab, ab), 1e-5);
	float h = clamp(dot(p.yz - a.xy, ab) / len2, 0.0, 1.0);
	float thin = clamp(sqrt(len2) / (a.z + b.z) - 0.55, 0.0, 0.8) * 0.55;
	float r = mix(a.z, b.z, h) * (1.0 - thin * 4.0 * h * (1.0 - h));
	float w = mix(a.w, b.w, h);
	return (length(vec3(p.x / w, p.yz - a.xy - ab * h)) - r) * min(w, 1.0);
}

float capsule(vec3 p, vec4 a, vec4 b) {
	vec3 pa = p - a.xyz;
	vec3 ba = b.xyz - a.xyz;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
	return length(pa - ba * h) - mix(a.w, b.w, h);
}

float body_sdf(vec3 p) {
	float d = smin(smin(link(p, ball[0], ball[1]), link(p, ball[1], ball[2]), K_LINK), link(p, ball[2], ball[3]), K_LINK);
	vec3 q = vec3(abs(p.x), p.yz);
	for (int i = 0; i < 6; i++) {
		if (bump_a[i].w > 0.0) d = smin(d, capsule(q, bump_a[i], bump_b[i]), K_BUMP);
	}
	for (int i = 0; i < 12; i++) {
		if (joint[i].w > 0.0) d = smin(d, distance(p, joint[i].xyz) - joint[i].w, K_JOINT);
	}
	return d;
}

vec3 body_grad(vec3 p) {
	const vec2 e = vec2(0.01, -0.01);
	return normalize(e.xyy * body_sdf(p + e.xyy) + e.yyx * body_sdf(p + e.yyx) + e.yxy * body_sdf(p + e.yxy) + e.xxx * body_sdf(p + e.xxx));
}

float bumps(vec3 n) {
	vec3 q = n * 2.3 + phase;
	return (sin(q.x + 1.7 * sin(q.y)) * sin(q.y + 1.3 * sin(q.z)) + 0.6 * sin(q.z * 1.9 + q.x * 1.3)) * lump;
}

// where unit direction n lives: a point on the spine (from) and the way out from it (dir)
void home(vec3 n, out vec3 from, out vec3 dir) {
	float u = (1.0 - n.z) * 1.5;
	int i = clamp(int(u), 0, 2);
	float t = u - float(i);
	vec2 b = ball[i].xy;
	vec2 c = ball[i + 1].xy;
	vec2 a = i > 0 ? ball[max(i - 1, 0)].xy : b * 2.0 - c;
	vec2 d = i < 2 ? ball[min(i + 2, 3)].xy : c * 2.0 - b;
	vec2 m0 = (c - a) * 0.5;
	vec2 m1 = (d - b) * 0.5;
	float t2 = t * t;
	float t3 = t2 * t;
	vec2 p = b * (2.0 * t3 - 3.0 * t2 + 1.0) + m0 * (t3 - 2.0 * t2 + t) + c * (3.0 * t2 - 2.0 * t3) + m1 * (t3 - t2);
	vec2 v = b * (6.0 * t2 - 6.0 * t) + m0 * (3.0 * t2 - 4.0 * t + 1.0) + c * (6.0 * t - 6.0 * t2) + m1 * (3.0 * t2 - 2.0 * t);
	vec2 ax = normalize(vec2(0.0, 0.10) - v);
	from = vec3(0.0, p);
	dir = vec3(n.x, n.y * ax.y + n.z * ax.x, n.z * ax.y - n.y * ax.x);
}

// point of the skin for unit direction n, extra metres above it
vec3 skin(vec3 n, float extra) {
	vec3 o;
	vec3 d;
	home(n, o, d);
	float t = 0.12;
	for (int i = 0; i < STEPS; i++) t = max(t - body_sdf(o + d * t) * 0.92, 0.02);
	return o + d * (t + bumps(n) + extra);
}

vec3 side_of(vec3 n) {
	return normalize(cross(n, abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
}
