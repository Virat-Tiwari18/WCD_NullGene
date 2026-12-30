shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_back, shadows_disabled;
#include "res://src/planet/planet.gdshaderinc"
// Echo and nose: what hides shows as a pale outline through hills and mist.
uniform float strength = 0.9;

void vertex() {
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	float f = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = vec3(1.0, 0.98, 0.90);
	ALPHA = smoothstep(0.35, 0.75, f) * strength;
}
