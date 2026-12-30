shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/island/clay.gdshaderinc"
// Small clay things with their own paint: cairns, mussels, foam and drops. COLOR.rgb is the paint and COLOR.a how much of it
// is taken from INSTANCE_CUSTOM.rgb (the hunter's colour on a top stone). With ring on, the mesh is a torus of size 1 and
// INSTANCE_CUSTOM.x, y are its radius and thickness in metres.
uniform sampler2D tex_clay : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform bool ring = false;
uniform float rough = 0.6;
// rising with the land, as prop.gdshader does it. slab: the mesh lies flat on the land and every vertex goes with it
uniform bool pop = false;
uniform bool slab = false;
uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform vec2 grid = vec2(45.0, 33.0);
uniform float blank_y = 0.8;
varying float shown;
varying vec3 rest;
varying vec3 rest_n;
varying vec3 paint;

void vertex() {
	if (ring) {
		float r = INSTANCE_CUSTOM.x;
		float w = INSTANCE_CUSTOM.y;
		// UV.x: the angle round the ring, UV.y: round the tube
		vec3 way = vec3(cos(UV.x), 0.0, sin(UV.x));
		float lump = 1.0 + 0.45 * sin(UV.x * 7.0 + r * 3.0) * sin(UV.x * 3.0 + 1.0);
		vec3 tube = way * cos(UV.y) + vec3(0.0, 0.55, 0.0) * sin(UV.y);
		VERTEX = way * r + tube * w * lump;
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
		float lift = mix(blank_y, o.y, ss + 0.12 * sin(PI * ss)) - o.y;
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
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	if (shown < 0.6) discard;
	float h = tri_height(tex_clay, rest, normalize(rest_n), 1.6);
	vec3 c = paint * mix(0.90, 1.08, h);
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.2;
	EMISSION = c * 0.04;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.5) / 1.5, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * mix(0.12, 1.0, ATTENUATION) * wrap / PI;
	vec3 h = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * pow(max(dot(NORMAL, h), 0.0), 24.0) * 0.05;
}
