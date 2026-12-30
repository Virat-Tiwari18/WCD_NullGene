shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_back, shadows_disabled;
#include "res://src/planet/planet.gdshaderinc"
// Warmth sight: a second pass that burns orange to white and shows through hills.

void vertex() {
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	float f = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = mix(vec3(0.95, 0.22, 0.03), vec3(1.0, 0.93, 0.70), pow(f, 2.5));
	ALPHA = 0.93;
}
