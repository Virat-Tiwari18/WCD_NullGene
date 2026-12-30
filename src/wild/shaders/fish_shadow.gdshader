shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled;
#include "res://src/planet/planet.gdshaderinc"
// The dark shape under the water, painted over the sea whatever its waves do. What stands out of the water in front of it
// hides it: the depth of the opaque things is read, and the sea is not one of them.
// COLOR.a is the soft edge, UV.x above 0 is the lamp.
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float strength = 0.0;
uniform float lamp = 0.0;
uniform float swim_t = 0.0;
uniform float sway = 0.0;
uniform vec3 dark_c : source_color = vec3(0.015, 0.10, 0.15);
uniform vec3 lamp_c : source_color = vec3(0.55, 1.0, 0.62);

void vertex() {
	float back = smoothstep(0.0, 2.3, VERTEX.z);
	VERTEX.x += sway * back * back * sin(swim_t * 3.2 - VERTEX.z * 1.9);
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	float z = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float there = length(q.xyz / q.w);
	if (there < length(VERTEX) - 0.25) discard;
	if (UV.x > 0.0) {
		float r = length(UV2);
		ALBEDO = lamp_c * 1.3;
		ALPHA = lamp * (smoothstep(1.0, 0.0, r) * 0.55 + smoothstep(0.32, 0.22, r) * 0.45);
	} else {
		ALBEDO = dark_c;
		ALPHA = COLOR.a * strength;
	}
}
