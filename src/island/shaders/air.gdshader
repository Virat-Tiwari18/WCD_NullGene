shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;
#include "res://src/planet/planet.gdshaderinc"
// A faint warm haze in the air along the gaze: from the eye down to the far end on the ground.
uniform vec3 warm : source_color = vec3(1.0, 0.62, 0.24);
uniform float lock_amt = 0.0;
void vertex() {
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	float t = UV.y;     // 0 at the eye, 1 at the far end
	float edge = sin(clamp(UV.x, 0.0, 1.0) * PI);
	float a = (1.0 - t) * 0.5 + 0.1;
	ALBEDO = warm * a * (0.03 + 0.035 * lock_amt) * (0.1 + 0.9 * edge * edge);
	ALPHA = 1.0;
}
