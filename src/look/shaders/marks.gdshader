shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/look/shaders/look.gdshaderinc"
// Small clay things with their own paint: cairns, mussels, foam and drops. COLOR.rgb is the paint and COLOR.a how much of it
// is taken from INSTANCE_CUSTOM.rgb (the hunter's colour on a top stone). With ring on, the mesh is a torus of size 1 and
// INSTANCE_CUSTOM.x, y are its radius and thickness in metres.
uniform bool ring = false;
uniform float shine = 0.0;                 // 1: wet all the time
// rising with the land, as prop.gdshader does it. slab: the mesh lies flat on the land and every vertex goes with it
uniform bool pop = false;
uniform bool slab = false;
uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D coast_r : filter_linear, repeat_enable, hint_default_black;
uniform vec2 grid = vec2(45.0, 33.0);
varying float shown;
varying vec3 rest;
varying vec3 rest_n;
varying vec3 paint;
varying vec3 wpos;
varying vec2 damp;

void vertex() {
	if (ring) {
		float r = INSTANCE_CUSTOM.x;
		float w = INSTANCE_CUSTOM.y;
		// UV.x: the angle round the ring, UV.y: round the tube
		vec3 way = vec3(cos(UV.x), 0.0, sin(UV.x));
		float lumps = 1.0 + 0.45 * sin(UV.x * 7.0 + r * 3.0) * sin(UV.x * 3.0 + 1.0);
		vec3 tube = way * cos(UV.y) + vec3(0.0, 0.55, 0.0) * sin(UV.y);
		VERTEX = way * r + tube * w * lumps;
		NORMAL = normalize(way * cos(UV.y) + vec3(0.0, 1.8, 0.0) * sin(UV.y));
		paint = COLOR.rgb;
	} else {
		paint = mix(COLOR.rgb, INSTANCE_CUSTOM.rgb, COLOR.a);
	}
	rest = VERTEX;
	rest_n = NORMAL;
	shown = 1.0;
	if (pop) {
		vec3 o = (MODEL_MATRIX * vec4(slab ? VERTEX : vec3(0.0), 1.0)).xyz;
		float s = textureLod(seen, (o.xz + (grid - 1.0) * 0.5 + 0.5) / grid, 0.0).r;
		float ss = smoothstep(0.0, 1.0, s);
		float lift = mix(blank_at(beyond(coast_r, o.xz)), o.y, ss + 0.12 * sin(PI * ss)) - o.y;
		float k = 1.0;
		if (slab) {
			shown = s;
		} else {
			k = smoothstep(0.50, 0.95, s);
			k = k * (1.0 + 0.30 * sin(k * PI));
		}
		vec3 w = (MODEL_MATRIX * vec4(VERTEX * k, 1.0)).xyz;
		w.y += lift;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	if (shown < 0.6) discard;
	float h = lump(rest.xz * 9.0 + rest.y * 5.0);
	vec3 c = paint * mix(0.86, 1.10, h);
	float up = normalize(rest_n).y;
	c = mix(c * vec3(0.78, 0.76, 0.88), c * vec3(1.10, 1.07, 1.0), smoothstep(-0.4, 0.8, up));
	damp = weather(c, up, h);
	damp.x = max(damp.x, shine);
	ALBEDO = c;
	float fr = 1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	EMISSION = c * fr * fr * fr * 0.14 + look_sky * fr * fr * fr * fr * damp.x * 0.25;
	ROUGHNESS = 0.7;
	SPECULAR = 0.15;
}
#include "res://src/look/shaders/light.gdshaderinc"
