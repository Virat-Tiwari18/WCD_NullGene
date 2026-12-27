shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
// A soft dark halo on the table round the foot of the slab. COLOR.a is the strength.
uniform vec3 tone : source_color = vec3(0.28, 0.24, 0.20);
uniform float gain = 0.55;
void fragment() {
	float a = COLOR.a;
	ALBEDO = tone;
	ALPHA = a * a * gain;
}
