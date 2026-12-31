shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled;
#include "res://src/planet/planet.gdshaderinc"
// Look study: a line round an animal, the back of it blown up by a pixel or two, in a dark tone of its own clay.
uniform vec3 line_c : source_color = vec3(0.10, 0.07, 0.10);
uniform float px = 2.0;
varying float sheet;
void vertex() {
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float metre = 2.0 * max(-v.z, 0.05) / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	sheet = 1.0 - smoothstep(0.05, 0.35, abs(CUSTOM0.w - 0.5));       // fins and wings are too thin to have an inside
	bool lamp = PROJECTION_MATRIX[3][3] > 0.5;                                 // the shadow map: no line there
	VERTEX += normalize(NORMAL) * (lamp ? 0.0 : metre * px * (1.0 - sheet)) / length(MODEL_MATRIX[0].xyz);

	planet(VERTEX, NORMAL, MODEL_MATRIX);
}
void fragment() {
	if (sheet > 0.4) discard;
	ALBEDO = line_c;
}
