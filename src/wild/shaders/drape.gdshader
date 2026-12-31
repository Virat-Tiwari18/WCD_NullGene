shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
// A skin laid on the land over a barrier. CUSTOM0: real height, x, z, metres across the barrier. It rises with the reveal like the slab.
// mode 0 cliff (strata and chalk), 1 glaze (a wet ceramic glaze with runny edges), 2 canyon (dark warm walls).
#include "res://src/island/clay.gdshaderinc"

uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D heights : filter_linear, repeat_disable, hint_default_black;
uniform vec2 hf_size = vec2(177.0, 129.0);
uniform vec2 grid = vec2(45.0, 33.0);
uniform float blank_y = 0.8;
uniform int mode = 0;
varying vec3 wp;
varying vec3 wn;
varying float risen;
varying float across;

void vertex() {
	vec4 cu = CUSTOM0;
	float s = textureLod(seen, (cu.yz + (grid - 1.0) * 0.5 + 0.5) / grid, 0.0).r;
	float ss = smoothstep(0.0, 1.0, s);
	float hs = ss + 0.12 * sin(PI * ss);
	VERTEX.y = mix(blank_y, cu.x, hs) + 0.006;
	wp = VERTEX;
	wn = NORMAL;
	risen = ss;
	across = cu.w;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
	// it is cut out of the slab's own triangles: a hair towards the eye is enough, and more would hide the legs of whoever climbs
	VERTEX += normalize(CAMERA_POSITION_WORLD - VERTEX) * 0.012;
}

float land_y(vec2 p) {
	return textureLod(heights, ((p + (grid - 1.0) * 0.5) * 4.0 + 0.5) / hf_size, 0.0).r;
}

void fragment() {
	if (risen < 0.55) discard;
	vec3 n = normalize(wn);
	vec3 col = vec3(0.6);
	float rough = 0.85;
	float spec = 0.15;
	if (mode == 0) {
		float wob = 0.10 * sin(wp.x * 2.1 + wp.z * 1.3) + 0.06 * sin(wp.z * 5.0) + (fbm(wp.xz * 1.6) - 0.5) * 0.10;
		float lay = (wp.y + wob) * 3.6;
		float li = floor(lay);
		float lf = fract(lay);
		float hv = hash12(vec2(li, 2.0));
		// from the height map, not from the corners: those lie too far apart for a clean upper edge
		vec2 rise = vec2(land_y(wp.xz + vec2(0.15, 0.0)) - land_y(wp.xz - vec2(0.15, 0.0)), land_y(wp.xz + vec2(0.0, 0.15)) - land_y(wp.xz - vec2(0.0, 0.15))) / 0.3;
		if (1.0 - 1.0 / sqrt(1.0 + dot(rise, rise)) < 0.16 || wp.y < 1.02) discard;
		col = mix(vec3(0.48, 0.24, 0.15), vec3(0.80, 0.55, 0.34), hv);
		col = mix(col, vec3(0.62, 0.34, 0.28), step(0.7, hash12(vec2(li, 8.0))));
		col *= mix(0.45, 1.0, smoothstep(0.0, 0.20, lf));
		// dark at the foot, a chalk lip along the top: it reads as a wall from far off
		col *= mix(0.28, 0.68, smoothstep(1.1, 3.5, wp.y));
		col = mix(col, vec3(0.97, 0.93, 0.83), smoothstep(3.55, 3.75, wp.y + wob));
		// chalky scratches: thin short strokes on the slope
		vec2 g = vec2(wp.z * 2.2, wp.y * 3.4);
		vec2 cell = floor(g);
		float h = hash12(cell + 4.0);
		vec2 q = fract(g) - 0.5;
		float line = abs(q.x * 0.9 - q.y * (h - 0.5) * 2.4);
		float chalk = step(0.88, h) * (1.0 - smoothstep(0.015, 0.05, line)) * step(abs(q.y), 0.34);
		col = mix(col, vec3(0.97, 0.94, 0.86), chalk * 0.85);
		rough = 0.9;
	} else if (mode == 1) {
		// runny edges at the bottom: long drops reaching down the slope
		float z = wp.z * 2.4;
		float i = floor(z);
		float f = fract(z) - 0.5;
		float len = hash12(vec2(i, 5.0));
		float wide = f / 0.36;
		float drop = (0.15 + len * 0.45) * sqrt(max(0.0, 1.0 - wide * wide * wide * wide));
		float edge = 1.20 - drop + 0.05 * sin(wp.z * 7.0);
		if (wp.y < edge || across > 2.6 + 0.3 * sin(wp.z * 3.0)) discard;
		float pool = smoothstep(0.0, 0.18, wp.y - edge);
		col = mix(vec3(0.03, 0.26, 0.36), vec3(0.07, 0.52, 0.55), smoothstep(1.2, 2.9, wp.y));
		col = mix(col, vec3(0.30, 0.72, 0.68), smoothstep(0.55, 0.8, fbm(wp.xz * 0.9 + 3.0)) * 0.8);
		col = mix(vec3(0.02, 0.14, 0.20), col, pool);
		col = mix(col, vec3(0.85, 0.80, 0.66), smoothstep(2.72, 2.95, wp.y + 0.1 * sin(wp.z * 2.0)) * 0.35);
		rough = 0.06;
		spec = 0.6;
		vec3 gr = vec3(fbm(wp.xz * 2.5) - 0.5, 0.0, fbm(wp.zx * 2.5 + 9.0) - 0.5);
		n = normalize(n + gr * 0.22);
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.04;
	} else {
		if (wp.y > 1.12) discard;
		float deep = clamp((1.12 - wp.y) / 2.3, 0.0, 1.0);
		float band = hash12(vec2(floor((wp.y + 0.1 * sin(wp.z * 3.0)) * 4.0), 1.0));
		col = mix(vec3(0.17, 0.055, 0.035), vec3(0.025, 0.008, 0.01), smoothstep(0.0, 0.5, deep));
		col *= mix(0.80, 1.12, band);
		col = mix(vec3(0.45, 0.20, 0.11), col, smoothstep(0.0, 0.05, deep));
		rough = 0.92;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
