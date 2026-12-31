shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/look/shaders/look.gdshaderinc"
// The flat drop of clay where somebody was. COLOR: the dead one's own clay.
varying vec3 wpos;
varying vec2 damp;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	vec3 c = COLOR.rgb;
	damp = weather(c, 1.0, soft(wpos.xz * 3.0));
	damp.x = max(damp.x, 0.35);
	ALBEDO = c;
	ROUGHNESS = 0.6;
	SPECULAR = 0.2;
}
#include "res://src/look/shaders/light.gdshaderinc"
