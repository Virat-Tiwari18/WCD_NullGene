shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
// The flat drop of clay where somebody was. COLOR: the dead one's own clay.

void vertex() {
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.55;
	SPECULAR = 0.3;
	RIM = 0.2;
}
