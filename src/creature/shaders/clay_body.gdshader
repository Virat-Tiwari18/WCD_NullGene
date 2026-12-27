shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "clay_lib.gdshaderinc"
#include "clay_surface.gdshaderinc"
// Mesh: unit icosphere (level 3 for the herd, 5 in the creator). Every vertex slides out to the skin.
instance uniform float asleep = 0.0;   // 1 = no eyes: two shut lids pressed into the front, so a bare body still has a face
varying vec3 rest;
varying vec3 rest_n;

void vertex() {
	vec3 n = normalize(VERTEX);
	vec3 a = side_of(n);
	vec3 b = cross(n, a);
	vec3 p = skin(n, 0.0);
	vec3 from;
	vec3 way;
	home(n, from, way);
	vec3 m = normalize(cross(skin(normalize(n + b * 0.03), 0.0) - p, skin(normalize(n + a * 0.03), 0.0) - p));
	NORMAL = dot(m, way) > 0.0 ? m : -m;
	VERTEX = p;
	rest = p;
	rest_n = NORMAL;
}

// two shut eyes: the lower half of a small ring, left and right of the front
float lids(vec3 p) {
	vec3 d = normalize(p - vec3(0.0, ball[3].xy));
	vec2 q = vec2(abs(atan(d.x, -d.z)) - 0.42, asin(clamp(d.y, -1.0, 1.0)) - 0.36);
	const float R = 0.17;
	float line = q.y < 0.0 ? abs(length(q) - R) : length(vec2(abs(q.x) - R, q.y));
	return 1.0 - smoothstep(0.024, 0.044, line);
}

void fragment() {
	float shut = asleep > 0.5 ? lids(rest) : 0.0;
	float h = clay_height(rest * 0.55, rest_n) - shut * 0.6;
	NORMAL = dented(VERTEX, normalize(NORMAL), h, dent * 0.06);
	vec3 c = mix(base_colour, second_colour, pattern_at(rest)) * tint.rgb;
	ALBEDO = c * mix(0.92, 1.06, max(h, 0.0)) * mix(1.0, 0.30, shut);
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
	RIM = 0.25;
	RIM_TINT = 0.6;
	EMISSION = glow.rgb * glow.a;
}
