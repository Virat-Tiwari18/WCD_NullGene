shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
// A dashed line lying on the table. UV.x is the distance along the line in metres, UV.y runs across it.
// `period` is chosen so that an exact number of dashes fits a closed loop. `speed` > 0 makes the dashes creep.
uniform vec3 ink : source_color = vec3(0.17, 0.17, 0.18);
uniform float period = 0.17;
uniform float duty = 0.58;
uniform float speed = 0.0;
uniform float strength = 1.0;
varying float s;

void vertex() {
	s = UV.x;
}

void fragment() {
	float f = fract(s / period - TIME * speed);
	float d = smoothstep(0.0, 0.07, f) * (1.0 - smoothstep(duty - 0.07, duty, f));
	float across = 1.0 - smoothstep(0.55, 1.0, abs(UV.y * 2.0 - 1.0));
	ALBEDO = ink;
	ALPHA = d * across * strength;
}
