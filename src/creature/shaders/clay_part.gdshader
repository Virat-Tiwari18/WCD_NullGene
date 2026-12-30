shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "clay_surface.gdshaderinc"
// Every Blender part: feet, fins, lids, tips, spikes, rims, props. COLOR.r = second colour, COLOR.g = crease shade.
varying vec3 rest;
varying vec3 rest_n;

void vertex() {
	rest = VERTEX;
	rest_n = NORMAL;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	float h = clay_height(rest * 0.8, normalize(rest_n));
	NORMAL = dented(VERTEX, normalize(NORMAL), h, dent * 0.05);
	ALBEDO = mix(base_colour, second_colour, COLOR.r) * tint.rgb * mix(0.92, 1.06, h) * (1.0 - 0.35 * COLOR.g);
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
	RIM = 0.25;
	RIM_TINT = 0.6;
	EMISSION = glow.rgb * glow.a;
}
