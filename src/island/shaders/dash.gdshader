shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
// The dashed outline of the missing piece, drawn on the ground. Local x is the piece's long side.
uniform vec3 ink : source_color = vec3(0.17, 0.17, 0.18);
uniform float dashes = 46.0;
uniform float alpha = 0.9;
varying vec2 lp;

float sd_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float shape(vec2 p) {
	// the plan of goal_piece.glb: a rounded plate, tabs on +x and -z, bites on -x and +z (model x, z)
	float d = sd_box(p, vec2(1.5, 1.1), 0.32);
	d = min(d, length(p - vec2(1.95, 0.15)) - 0.46);
	d = min(d, sd_box(p - vec2(1.62, 0.15), vec2(0.34, 0.30), 0.1));
	d = min(d, length(p - vec2(-0.3, -1.62)) - 0.46);
	d = min(d, sd_box(p - vec2(-0.3, -1.3), vec2(0.30, 0.34), 0.1));
	d = max(d, -(length(p - vec2(-1.5, 0.1)) - 0.48));
	d = max(d, -(length(p - vec2(0.45, 1.1)) - 0.48));
	return d;
}

void vertex() {
	lp = VERTEX.xz;
}

void fragment() {
	float d = shape(lp / 1.3) * 1.3 - 0.20;
	float w = 0.085;
	float line = 1.0 - smoothstep(w * 0.55, w, abs(d));
	vec2 c = lp - vec2(0.15, 0.0);
	float a = atan(c.y, c.x) / TAU + 0.5;
	float dash = smoothstep(0.42, 0.50, abs(fract(a * dashes) - 0.5) * 1.0 + 0.0);
	dash = 1.0 - smoothstep(0.30, 0.38, abs(fract(a * dashes) - 0.5));
	ALBEDO = ink;
	ALPHA = line * dash * alpha;
}
