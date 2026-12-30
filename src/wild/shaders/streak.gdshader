shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://src/planet/planet.gdshaderinc"
// Streaks of clay dust in a gust: thin tapered strips. COLOR.a from the instance is how strong this one is.

void vertex() {
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * sin(clamp(UV.x, 0.0, 1.0) * PI);
}
