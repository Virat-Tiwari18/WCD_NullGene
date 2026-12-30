shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://src/planet/planet.gdshaderinc"
// The dashed ring of a place for a nest, lying on the ground. COLOR carries ink or the pale underlay.

void vertex() {
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a;
}
