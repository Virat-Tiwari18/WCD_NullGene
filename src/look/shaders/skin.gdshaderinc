// Colours and markings of a species, for its skin and its fringe. Include after solid.gdshaderinc.
uniform vec3 base_colour : source_color = vec3(0.10, 0.52, 0.52);
uniform vec3 second_colour : source_color = vec3(0.14, 0.60, 0.60);
uniform float pattern = 0.0;               // 0 plain, 1 spots, 2 stripes, 3 pale belly
uniform float fuzz = 0.0;                  // 1: a furry species
const vec3 COMB = vec3(0.0, -0.3714, 0.9285);              // the way the fur is combed: to the tail and a little down

// of the 27 cells round a point only the 8 on its nearer side can hold a spot that reaches it
float spots(vec3 p) {
	vec3 c = floor(p - 0.5);
	float best = 1.0;
	for (int i = 0; i < 8; i++) {
		vec3 q = c + vec3(float(i & 1), float((i >> 1) & 1), float(i >> 2));
		vec3 o = fract(sin(vec3(dot(q, vec3(127.1, 311.7, 74.7)), dot(q, vec3(269.5, 183.3, 246.1)), dot(q, vec3(113.5, 271.9, 124.6)))) * 43758.5453);
		best = min(best, distance(p, q + 0.2 + 0.6 * o) / (0.25 + 0.25 * o.x));
	}
	return 1.0 - smoothstep(0.75, 1.0, best);
}

float marks(vec3 p) {
	if (pattern < 0.5) return 0.0;
	if (pattern < 1.5) return spots(p * 3.6);
	if (pattern < 2.5) return smoothstep(0.35, 0.55, sin(p.z * 13.0 + 1.4 * sin(p.y * 5.0)));
	return smoothstep(0.02, -0.12, p.y);
}
