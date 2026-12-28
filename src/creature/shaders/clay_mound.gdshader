shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, skip_vertex_transform, depth_prepass_alpha;
#include "clay_surface.gdshaderinc"
// Where an animal fell: its own clay, melted into a low soft drop. One multimesh per run.
// INSTANCE_CUSTOM bends each drop to the ground it lies on: dy = x * a + z * b + x * x * c + z * d, x and z being metres from its centre (world axes).
// COLOR (the instance colour) is a tint: 1 normally, dark for the ones that looked at the gaze. Its alpha is 1 for a drop and 0 for a stain,
// which is thin and fades out towards its rim.
uniform float lift = 0.0;             // a little light of its own, for the small balls that roll home
varying vec3 rest;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 o = w - MODEL_MATRIX[3].xyz;
	vec4 k = INSTANCE_CUSTOM;
	w.y += k.x * o.x + k.y * o.z + k.z * o.x * o.x + k.w * o.z * o.z;
	vec3 n = normalize((MODEL_NORMAL_MATRIX * NORMAL));
	n.xz -= vec2(k.x + 2.0 * k.z * o.x, k.y + 2.0 * k.w * o.z) * n.y;
	rest = VERTEX * 3.5;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void fragment() {
	float h = clay_height(rest, vec3(0.0, 1.0, 0.0));
	NORMAL = dented(VERTEX, normalize(NORMAL), h, dent * 0.008);
	float spot = pattern_at(rest) * 0.9;
	ALBEDO = mix(base_colour, second_colour, spot) * COLOR.rgb * mix(0.92, 1.06, h);
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
	RIM = 0.25;
	RIM_TINT = 0.6;
	EMISSION = ALBEDO * lift;
	ALPHA = mix(0.8 * (1.0 - smoothstep(0.55, 1.15, length(rest.xz) / 1.225)), 1.0, COLOR.a);
}
