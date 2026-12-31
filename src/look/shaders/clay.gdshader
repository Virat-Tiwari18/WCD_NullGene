shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/look/shaders/look.gdshaderinc"
// Clay of one colour with soft prints: the balls on the studio table, the small things on the planet, whatever was a StandardMaterial3D before.
uniform vec3 colour : source_color = vec3(0.8, 0.7, 0.6);
uniform float print_scale = 1.0;           // prints per unit of its own size
uniform float weathered = 1.0;             // 0: indoors
uniform float emit = 0.0;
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
	vec3 n = normalize(rest_n);
	vec3 up = normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz);
	vec3 nn = pressed(n, prints(rest, n, print_scale), 0.02 / print_scale);
	NORMAL = normalize((VIEW_MATRIX * vec4(planet_turn(normalize((MODEL_MATRIX * vec4(nn, 0.0)).xyz), wpos), 0.0)).xyz);
	vec3 c = colour;
	c = mix(c * vec3(0.80, 0.78, 0.88), c * vec3(1.10, 1.07, 1.0), smoothstep(-0.4, 0.8, up.y));
	damp = weather(c, up.y, 0.5) * weathered;
	ALBEDO = c;
	float fr = 1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	EMISSION = c * (fr * fr * fr * 0.16 + emit);
	ROUGHNESS = 0.7;
	SPECULAR = 0.15;
}
#include "res://src/look/shaders/light.gdshaderinc"
