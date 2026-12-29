shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "clay_lib.gdshaderinc"
#include "clay_surface.gdshaderinc"
// A Blender part that melts into the body where it touches: fins, and anything else set straight on the skin.
// Drawn in body space with an identity node transform; where it sits comes in as instance uniforms.
instance uniform vec4 at = vec4(0.0, 0.0, 0.0, 1.0);   // xyz origin, w scale
instance uniform vec4 ax = vec4(1.0, 0.0, 0.0, 0.13);  // x axis, w fuse distance (0 = off)
instance uniform vec4 ay = vec4(0.0, 1.0, 0.0, 0.0);   // y axis, w thickness against the cross of the two axes (0 = 1)
varying vec3 rest;
varying vec3 rest_n;
varying vec3 at_skin;
varying float joined;

void vertex() {
	rest = VERTEX;
	rest_n = NORMAL;
	mat3 m = mat3(ax.xyz, ay.xyz, cross(ax.xyz, ay.xyz) * (ay.w > 0.0 ? ay.w : 1.0));
	vec3 p = at.xyz + m * VERTEX * at.w;
	vec3 n = normalize(m * NORMAL);
	joined = 0.0;
	if (ax.w > 0.0) {
		float w = clamp(1.0 - max(body_sdf(p), 0.0) / ax.w, 0.0, 1.0);
		joined = w;
		if (w > 0.0) {
			vec3 q = body_grad(p);
			p += (n - q * dot(n, q)) * w * w * 0.055;
			n = normalize(mix(n, q, w * w * (3.0 - 2.0 * w)));
		}
	}
	VERTEX = p;
	at_skin = p;
	NORMAL = n;
}

void fragment() {
	float h = clay_height(rest * 0.8, normalize(rest_n));
	NORMAL = dented(VERTEX, normalize(NORMAL), h, dent * 0.05);
	float mark = COLOR.r;
	if (joined > 0.0) mark = mix(mark, pattern_at(at_skin), smoothstep(0.15, 0.95, joined));      // see clay_tube
	ALBEDO = mix(base_colour, second_colour, mark) * tint.rgb * mix(0.92, 1.06, h) * (1.0 - 0.35 * COLOR.g);
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
	RIM = 0.25;
	RIM_TINT = 0.6;
	EMISSION = glow.rgb * glow.a;
}
