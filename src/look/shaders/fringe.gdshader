shader_type spatial;
render_mode cull_front, shadows_disabled, blend_mix, depth_draw_never, diffuse_burley, specular_disabled;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/look/shaders/look.gdshaderinc"
#include "res://src/look/shaders/solid.gdshaderinc"
#include "res://src/look/shaders/skin.gdshaderinc"
// The short soft hair on the outline of a furry animal. It is the back of the body, blown up by the length of the hair: only what stands out over the
// edge is ever seen, so it costs next to nothing. Darker at the root, light at the tips, bent to the tail.
uniform float long = 0.032;                // in the animal's own units
uniform float tail_z = 0.6;                // where the body ends: the brush of the tail is a little longer
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 glow : source_color = vec4(0.0);
instance uniform float hurt = 0.0;
instance uniform float dark = 0.0;
varying vec3 rest;
varying vec3 rest_n;
varying vec3 rest_v;                       // the view, in the body at rest
varying vec2 reach;                        // x how far it stands out, in its own units, y the same in pixels
varying float sheet;
varying vec3 wpos;

void vertex() {
	rest = CUSTOM0.xyz;
	rest_n = normalize(CUSTOM1.xyz * 2.0 - 1.0);
	sheet = 1.0 - smoothstep(0.05, 0.35, abs(CUSTOM0.w - 0.5));
	vec3 n = normalize(NORMAL);
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	float px = 2.0 * max(-v.z, 0.05) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y) / size;      // one pixel, in its own units (the matrix is upside down in Godot 4)
	float up = rest_n.y * 0.5 + 0.5;
	float grow = smoothstep(0.30, 0.72, up) * (1.0 - min(CUSTOM0.w * 3.0, 1.0)) * (1.0 - COLOR.a) * (1.0 - smoothstep(0.10, 0.45, COLOR.b)) * (1.0 - 0.6 * COLOR.g);
	grow *= 1.0 + 0.6 * smoothstep(tail_z * 0.72, tail_z, rest.z);
	float l;
	l = long * grow * (1.0 - smoothstep(6.0, 9.0, -v.z * 0.4 / size)) * smoothstep(px * 1.5, px * 4.0, long * grow);      // too short to be seen: none
	reach = vec2(l, l / px);
	// the view turned back into the body at rest, by the turn that takes the bent skin to the skin at rest
	vec3 e = normalize((inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz - VERTEX);
	vec3 ax = cross(n, rest_n);
	float co = clamp(dot(n, rest_n), -0.999, 1.0);
	rest_v = e * co + cross(ax, e) + ax * dot(ax, e) / (1.0 + co);
	if (PROJECTION_MATRIX[3][3] > 0.5 || MIRRORED) VERTEX = vec3(0.0);
	else VERTEX += n * l;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	if (sheet > 0.4) discard;
	float nv = dot(normalize(NORMAL), normalize(VIEW));
	float f = nv * nv;
	float inset = f / max(length(vec2(dFdx(f), dFdy(f))), 1e-6);       // pixels from the outer edge of the hair
	float level = clamp(1.0 - inset / max(reach.y, 1.0), 0.0, 1.0);      // 0 at the skin, 1 at the tips
	vec3 rv = normalize(rest_v);
	vec3 rn = normalize(rest_n);
	vec3 side = normalize(rn - rv * dot(rn, rv));
	vec3 lean = COMB - rv * dot(COMB, rv);
	float in_u = (1.0 - level) * reach.x - 0.5 * reach.x * f;       // how far inside the outline the skin under this pixel lies
	vec3 root = rest - rv * dot(rest, rv) + side * in_u - lean * level * reach.x * 1.2;
	float hair = quick3(root * 95.0) * 0.6 + quick3(root * 200.0 + 5.0) * 0.4;
	hair = smoothstep(0.20, 0.78, hair);
	ALPHA = (1.0 - smoothstep(hair - 0.28, hair + 0.12, level)) * smoothstep(1.0, 3.0, reach.y);
	vec3 c = mix(base_colour, second_colour, max(COLOR.r, marks(rest * 0.75) * (1.0 - COLOR.g))) * tint.rgb;
	c = min(c * vec3(1.22, 1.14, 0.98) + vec3(0.03, 0.02, 0.0), vec3(1.0));
	c *= mix(0.80, 1.12, smoothstep(0.0, 0.6, level));
	ALBEDO = c * (1.0 - 0.45 * dark);
	EMISSION = glow.rgb * glow.a;
	NORMAL = normalize(NORMAL);
	ROUGHNESS = 1.0;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float g = sun_on(wpos);
	// hair is thin: light comes through it from every side
	DIFFUSE_LIGHT += LIGHT_COLOR * mix(clay_tone(nl, ATTENUATION * g), vec3(0.62, 0.56, 0.58) * mix(0.5, 1.0, g) / PI, 0.6);
}
