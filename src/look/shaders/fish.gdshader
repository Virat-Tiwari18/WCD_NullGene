shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/look/shaders/look.gdshaderinc"
// The big fish: painted clay, always wet. COLOR is the paint, UV.x above 0 glows (the lamp). Thumbprints stay put on the body.
uniform float swim_t = 0.0;
uniform float sway = 0.0;        // metres the tail goes to either side
uniform float lamp = 1.0;
varying vec3 rest;
varying vec3 rest_n;
varying vec3 wpos;
varying vec2 damp;

void vertex() {
	rest = VERTEX;
	rest_n = NORMAL;
	float back = smoothstep(0.0, 2.3, VERTEX.z);
	VERTEX.x += sway * back * back * sin(swim_t * 3.2 - VERTEX.z * 1.9);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	vec3 n = normalize(rest_n);
	vec3 nn = pressed(n, prints(rest, n, 0.55), 0.05);
	NORMAL = normalize((VIEW_MATRIX * vec4(planet_turn(normalize((MODEL_MATRIX * vec4(nn, 0.0)).xyz), wpos), 0.0)).xyz);
	float up = normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz).y;
	vec3 c = COLOR.rgb * mix(0.88, 1.08, soft(rest.xz * 1.3 + rest.y));
	c = mix(c * vec3(0.72, 0.74, 0.88), c * vec3(1.10, 1.08, 1.02), smoothstep(-0.4, 0.8, up));
	damp = vec2(0.9, 0.0);
	ALBEDO = c;
	ROUGHNESS = 0.6;
	SPECULAR = 0.2;
	float fr = 1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	EMISSION = c * fr * fr * fr * 0.12 + look_sky * fr * fr * fr * fr * 0.30 + COLOR.rgb * UV.x * lamp * 2.4;
}
#include "res://src/look/shaders/light.gdshaderinc"
