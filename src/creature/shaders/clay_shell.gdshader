shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "clay_lib.gdshaderinc"
#include "clay_surface.gdshaderinc"
// Shell: a cap grown from the body's own skin, so it always fits. Mesh: polar grid, UV.x = angle, UV.y = 0 top .. 1 rim.
uniform vec3 axis = vec3(0.0, 0.9, 0.4);
uniform float reach = 1.3;             // how far the cap comes down, radians
uniform float lift = 0.155;            // thickness
uniform int style = 0;                 // 0 dome, 1 bands, 2 snail, 3 plates
varying vec3 rest;
varying vec3 rest_n;

float seams(vec3 q) {
	float best = 9.0;
	float second = 9.0;
	for (int i = 0; i < 26; i++) {
		float y = 1.0 - (float(i) + 0.5) / 13.0;
		float r = sqrt(1.0 - y * y);
		float d = distance(q, vec3(cos(2.39996 * float(i)) * r, y, sin(2.39996 * float(i)) * r));
		if (d < best) { second = best; best = d; } else if (d < second) second = d;
	}
	return 1.0 - smoothstep(0.02, 0.10, second - best);
}

float cap(vec3 q) {
	float ca = cos(reach);
	float c = dot(q, normalize(axis));
	float t = smoothstep(ca, ca + 0.07, c);
	float rim = exp(-pow((c - ca - 0.09) / 0.055, 2.0)) * 0.045;
	float cutin = 0.0;
	if (style == 1) cutin = 0.030 * pow(abs(cos(q.z * 8.5 + q.y * 2.0)), 14.0);
	if (style == 2) { vec2 s = vec2(q.y - 0.15, q.z - 0.1); cutin = 0.035 * pow(abs(cos(atan(s.y, s.x) * 0.5 + length(s) * 8.0)), 10.0); }
	if (style == 3) cutin = 0.032 * seams(q);
	return -0.07 + t * (lift - cutin) + rim;
}

vec3 at(vec3 q) { return skin(q, cap(q)); }

void vertex() {
	vec3 ax = normalize(axis);
	vec3 u = normalize(cross(ax, vec3(1.0, 0.0, 0.0)));
	vec3 v = cross(ax, u);
	float th = (reach + 0.02) * (1.0 - pow(1.0 - UV.y, 1.35));
	float g = UV.x * TAU;
	vec3 q = ax * cos(th) + (u * cos(g) + v * sin(g)) * sin(th);
	vec3 a = side_of(q);
	vec3 b = cross(q, a);
	vec3 p = at(q);
	vec3 n = normalize(cross(at(normalize(q + b * 0.02)) - p, at(normalize(q + a * 0.02)) - p));
	vec3 from;
	vec3 way;
	home(q, from, way);
	NORMAL = dot(n, way) > 0.0 ? n : -n;
	VERTEX = p;
	rest = p;
	rest_n = NORMAL;
}

void fragment() {
	float h = clay_height(rest * 0.6, rest_n);
	NORMAL = dented(VERTEX, normalize(NORMAL), h, dent * 0.06);
	ALBEDO = second_colour * tint.rgb * mix(0.90, 1.06, h);
	ROUGHNESS = 0.58;
	SPECULAR = 0.38;
	EMISSION = glow.rgb * glow.a;
}
