shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "clay_lib.gdshaderinc"
#include "clay_surface.gdshaderinc"
// Legs, antennae, eye stalks, fin roots and the stretching neck. All in body space, node transform = identity.
// Mesh: tube grid, UV.x = angle 0..1, UV.y = 0..1 along, with 3 rings of half ball at each end (UV2.x = tilt -1..1).
instance uniform vec4 p0 = vec4(0.0, 0.0, 0.0, 0.1);     // xyz, radius
instance uniform vec4 p1 = vec4(0.0, -0.2, 0.0, 0.1);
instance uniform vec4 p2 = vec4(0.0, -0.4, 0.0, 0.1);
instance uniform vec4 how = vec4(0.13, 0.0, 0.0, 0.0);   // x fuse distance, y taffy 0..1, z from t, w to t (cut ends after the snap; 0,0 = whole)
varying vec3 rest;
varying vec3 rest_n;
varying vec3 at_skin;        // where it is on the animal, for the marking that runs on over the root
varying float joined;        // 1 on the skin, 0 from the fuse distance on

void vertex() {
	float t = UV.y;
	if (how.w > 0.0) t = mix(how.z, how.w, t);
	float s = 1.0 - t;
	vec3 c = p0.xyz * s * s + p1.xyz * 2.0 * t * s + p2.xyz * t * t;
	vec3 d = normalize((p1.xyz - p0.xyz) * s + (p2.xyz - p1.xyz) * t + vec3(0.0, 1e-5, 0.0));
	float r = p0.w * s * s + p1.w * 2.0 * t * s + p2.w * t * t;
	float a = max(0.0, 1.0 - t / 0.45);
	float b = max(0.0, 1.0 - s / 0.45);
	float thin = p1.w + (p0.w - p1.w) * a * a + (p2.w - p1.w) * b * b;
	r = mix(r, thin, how.y);
	vec3 x = normalize(cross(d, vec3(0.0, 0.0, 1.0) + vec3(1e-4, 0.0, 0.0)));
	vec3 y = cross(x, d);
	float g = UV.x * TAU;
	float tilt = UV2.x * PI * 0.5;
	vec3 n = normalize((x * cos(g) + y * sin(g)) * cos(tilt) + d * sin(tilt));
	vec3 p = c + n * r;
	// melt into the body: flare outwards and take over the body's own normal
	joined = 0.0;
	if (how.x > 0.0) {
		float dist = body_sdf(p);
		float w = clamp(1.0 - max(dist, 0.0) / how.x, 0.0, 1.0);
		w *= mix(1.0 - smoothstep(0.40, 0.85, t), 1.0, how.y);      // only the root melts: under a low belly a short leg would melt down to the foot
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
	rest = vec3(UV.x * 0.6, t * 0.8, p0.x) + p0.xyz;
	rest_n = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float h = clay_height(rest * 0.8, rest_n);
	NORMAL = dented(VERTEX, normalize(NORMAL), h, dent * 0.05);
	// the marking of the body runs on over the root and fades out along the part, so there is no line of colour where they meet
	vec3 c = joined > 0.0 ? mix(base_colour, second_colour, pattern_at(at_skin) * smoothstep(0.15, 0.95, joined)) : base_colour;
	ALBEDO = c * tint.rgb * mix(0.92, 1.06, h);
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
	RIM = 0.25;
	RIM_TINT = 0.6;
	EMISSION = glow.rgb * glow.a;
}
