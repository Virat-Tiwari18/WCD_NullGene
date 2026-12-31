shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
// The goal nest (and the pebble and the bits of shell): clay whose colour is in the vertex colours (linear), with the
// shade of the creases already in it, the fingerprint dents, and a little warmth of its own so that it says "here".
#include "res://src/look/shaders/look.gdshaderinc"

uniform float warm = 0.06;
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
	vec3 nn = pressed(n, prints(rest, n, 0.55), 0.035);
	NORMAL = normalize((VIEW_MATRIX * vec4(planet_turn((MODEL_MATRIX * vec4(nn, 0.0)).xyz, (MODEL_MATRIX * vec4(rest, 1.0)).xyz), 0.0)).xyz);
	vec3 c = in_season(COLOR.rgb, 0.3);
	damp = weather(c, normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz).y, 0.5);
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION = c * (fres * 0.10 + warm);
	ALBEDO = c;
	ROUGHNESS = 0.70;
	SPECULAR = 0.12;
}
#include "res://src/look/shaders/light.gdshaderinc"
