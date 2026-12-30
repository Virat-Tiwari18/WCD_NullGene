shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/creature/shaders/clay_surface.gdshaderinc"
// A baked body (see flesh_baker.gd). COLOR: r second colour (shell, fins), g pale clay (belly, jaw, claws, studs), b inside of the mouth, a paws.
// CUSTOM0: where the skin rests, w = 1 on hard pieces. CUSTOM1: which way it faces at rest. So thumbprints and markings stay put while it moves.
uniform vec3 pale_colour : source_color = vec3(0.86, 0.80, 0.68);
uniform vec3 paw_colour : source_color = vec3(0.45, 0.45, 0.42);
uniform vec3 gland_colour : source_color = vec3(0.90, 0.16, 0.52);
uniform float gland_glow = 0.0;
uniform float pattern_scale = 0.75;
uniform float tools = 0.5;                 // marks of a modelling tool
instance uniform float hurt = 0.0;
instance uniform float dark = 0.0;         // hidden or asleep
varying vec3 rest;
varying vec3 rest_n;
varying float hard;

void vertex() {
	rest = CUSTOM0.xyz;
	hard = CUSTOM0.w;
	rest_n = CUSTOM1.xyz * 2.0 - 1.0;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	vec3 rn = normalize(rest_n);
	float h = clay_height(rest * 0.62, rn);
	float fine = clay_height(rest * 2.1 + 0.37, rn);
	// long shallow strokes, as if a thumb had been drawn along the body
	float stroke = sin(rest.z * 17.0 + 3.0 * sin(rest.y * 7.0 + rest.x * 5.0)) * sin(rest.y * 11.0 - rest.z * 4.0);
	float relief = h + fine * 0.22 + stroke * 0.10 * tools;
	NORMAL = dented(VERTEX, normalize(NORMAL), relief, dent * mix(0.055, 0.020, min(hard, 1.0)));
	float mark = pattern_at(rest * pattern_scale) * (1.0 - COLOR.g) * (1.0 - COLOR.a * 0.8) * (1.0 - min(hard, 1.0));
	float gland = step(1.5, hard);
	vec3 body = base_colour * tint.rgb;
	vec3 c = mix(body, second_colour * tint.rgb, max(COLOR.r, mark));
	c = mix(c, paw_colour, COLOR.a * 0.85 * (1.0 - COLOR.r));
	c = mix(c, pale_colour, COLOR.g);
	vec3 gum = mix(vec3(0.80, 0.27, 0.26), vec3(0.19, 0.045, 0.05), smoothstep(0.45, 0.95, COLOR.b));
	c = mix(c, gum, smoothstep(0.05, 0.40, COLOR.b));
	c = mix(c, gland_colour, gland);
	c *= mix(0.90, 1.07, clamp(h * 0.8 + fine * 0.2, 0.0, 1.0));
	c = mix(c, vec3(0.95, 0.35, 0.28), hurt * 0.6);
	ALBEDO = c * (1.0 - 0.45 * dark);
	ROUGHNESS = mix(mix(0.64, 0.50, min(hard, 1.0)), 0.28, gland);
	SPECULAR = 0.34;
	RIM = 0.25 * (1.0 - COLOR.b);
	RIM_TINT = 0.6;
	EMISSION = glow.rgb * glow.a + gland_colour * gland * gland_glow;
}
