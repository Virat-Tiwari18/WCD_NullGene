shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://src/planet/planet.gdshaderinc"
// Soft warm light with no lamp: a ring on the ground round a nest or a find (UV.x from the inner edge to the outer one),
// or, with `disc`, a glow that faces the camera behind the part that comes out of the egg.
uniform vec3 colour : source_color = vec3(1.0, 0.88, 0.52);
uniform float strength = 1.0;
uniform bool disc = false;
uniform float pull = 0.0;             // metres towards the camera (negative: away), so uneven ground does not cut a ring

void vertex() {
	vec4 v = VIEW_MATRIX * vec4(planet_point((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz), 1.0);
	if (disc) {
		float s = length(MODEL_MATRIX[0].xyz);
		v = VIEW_MATRIX * vec4(planet_point(MODEL_MATRIX[3].xyz), 1.0) + vec4(VERTEX.xy * s, 0.0, 0.0);
	}
	v.z += pull;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	float a;
	if (disc) {
		float d = length(UV * 2.0 - 1.0);
		float rays = 0.93 + 0.07 * sin(atan(UV.y - 0.5, UV.x - 0.5) * 9.0 + TIME * 0.35);
		a = pow(max(1.0 - d, 0.0), 1.5) * rays + 0.2 * max(1.0 - d * 1.7, 0.0);
	} else {
		a = smoothstep(0.0, 0.18, UV.x) * pow(1.0 - smoothstep(0.18, 1.0, UV.x), 2.0);
	}
	ALBEDO = colour;
	ALPHA = clamp(a * strength, 0.0, 1.0);
}
