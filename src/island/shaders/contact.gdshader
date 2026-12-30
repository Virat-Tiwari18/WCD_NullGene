shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
#include "res://src/planet/planet.gdshaderinc"
// A soft dark halo on the table round the foot of the slab. COLOR.a is the strength.
uniform vec3 tone : source_color = vec3(0.28, 0.24, 0.20);
uniform float gain = 0.55;
void vertex() {
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	float a = COLOR.a;
	ALBEDO = tone;
	ALPHA = a * a * gain * (1.0 - smoothstep(0.0, 0.03, planet_k));      // no table under a ball
}
