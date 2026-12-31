shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// An island on the model of the planet. The mesh holds the finished island; `grown` 0..1 lifts it out of the ball and lets
// the colours flood in from the middle. COLOR.rgb: the land's own colour, COLOR.a: how far in from the coast (1 middle).
#include "res://src/look/shaders/look.gdshaderinc"
#include "res://src/look/shaders/solid.gdshaderinc"

uniform vec3 blank : source_color = vec3(0.93, 0.88, 0.79);
uniform vec3 own : source_color = vec3(0.8, 0.5, 0.4);      // the colour the finished island takes
uniform float own_amt = 0.0;
uniform float grown = 1.0;
varying vec3 at;
varying vec3 at_n;
varying vec3 wpos;
varying vec2 damp;

void vertex() {
	float r = length(VERTEX);
	vec3 dir = VERTEX / r;
	// a little past its height and back
	float g = smoothstep(0.0, 1.0, grown);
	float h = g + 0.18 * sin(PI * g);
	at = VERTEX;
	VERTEX = dir * mix(0.992, r, h);
	NORMAL = normalize(mix(dir, NORMAL, g));
	at_n = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(at_n);
	float big = lump3(at * 11.0);
	float mid = lump3(at * 34.0 + 5.0);
	NORMAL = bumped(VERTEX, normalize((VIEW_MATRIX * (MODEL_MATRIX * vec4(n, 0.0))).xyz), (big * 0.010 + mid * 0.0035) * length(MODEL_MATRIX[0].xyz));
	vec3 land = mix(COLOR.rgb, own * (0.55 + 0.9 * dot(COLOR.rgb, vec3(0.3, 0.55, 0.15))), own_amt);
	// painted: dark in the hollows, light on the crowns, a rim of sand
	float crown = clamp((length(at) - 1.055) * 14.0 + (big - 0.5) * 0.8, 0.0, 1.0);
	land *= mix(vec3(0.74, 0.70, 0.80), vec3(1.18, 1.12, 1.0), crown);
	land = mix(land, vec3(0.72, 0.47, 0.22), (1.0 - smoothstep(1.030, 1.046, length(at) + (mid - 0.5) * 0.012)) * 0.9);
	float flood = smoothstep(0.0, 0.25, grown * 1.6 - (1.0 - COLOR.a) * 0.9 + 0.15 * (big - 0.5));
	vec3 c = mix(blank, in_season(land, 0.6) * mix(0.90, 1.08, mid), flood);
	damp = vec2(0.0);
	float fres = pow(1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION = c * fres * 0.12;
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.14;
}

#include "res://src/look/shaders/light.gdshaderinc"
