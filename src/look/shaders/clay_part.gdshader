shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/creature/shaders/clay_surface.gdshaderinc"
#include "res://src/look/shaders/look.gdshaderinc"
// Every Blender part: feet, fins, lids, tips, spikes, rims, props. COLOR.r = second colour, COLOR.g = crease shade.
varying vec3 rest;
varying vec3 rest_n;
varying vec3 wpos;
varying vec2 damp;

void vertex() {
	rest = VERTEX;
	rest_n = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	float h = clay_height(rest * 0.8, normalize(rest_n));
	NORMAL = dented(VERTEX, normalize(NORMAL), h, dent * 0.05);
	vec3 c = mix(base_colour, second_colour, COLOR.r) * tint.rgb * mix(0.92, 1.06, h) * (1.0 - 0.35 * COLOR.g);
	// painted light: a warm pool on top, a cool one below
	float up = normalize(rest_n).y * 0.5 + 0.5;
	c = mix(c, c * vec3(0.66, 0.66, 0.90), (1.0 - smoothstep(0.10, 0.62, up)) * 0.5);
	c = mix(c, min(c * vec3(1.26, 1.16, 0.98) + vec3(0.035, 0.022, 0.0), vec3(1.0)), smoothstep(0.60, 0.98, up) * 0.6);
	damp = weather(c, up * 2.0 - 1.0, h) * vec2(1.0, 0.5);
	ALBEDO = c;
	ROUGHNESS = 0.6;
	SPECULAR = 0.2;
	float fr = 1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	EMISSION = glow.rgb * glow.a + c * fr * fr * fr * 0.16;
}
#include "res://src/look/shaders/light.gdshaderinc"
